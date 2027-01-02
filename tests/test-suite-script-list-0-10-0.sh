#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-suite-speed, review B's finding 4 (R4): a list of scripts that a glob cuts short is never a pass.
#   1. On a whole tree, find and the globs name the same files: the suite passes and is recorded.
#   2. GLOBIGNORE from the caller's BASH_ENV, a folder that can't be listed for a moment, a find that fails, and a find
#      that misses a name: shellcheck is not ok, exit 1, nothing is recorded, and the next healthy run doesn't skip.
# Every run has its own CORE_TESTS_DIR, so the real shared directory is never used, and a time limit. Needs
# run.sh-r1.patch on tests/run.sh. Synthetic data only; no git history needed. KEEP=1 keeps the trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE TMPDIR BASH_ENV GLOBIGNORE
umask 022
exec < /dev/null

LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 60); fi
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
trap 'if [[ -z "${KEEP:-}" ]]; then chmod -R u+rwx "$WORK"; rm -rf "$WORK"; fi' EXIT

# A shellcheck that notes each file it is given and passes. It first opens the folder that the fixture's test closed.
mkdir -p "$WORK/stub" "$WORK/c" || quit "the scratch directories"
cat > "$WORK/stub/shellcheck" <<'EOF'
#!/bin/sh
case "$*" in *--version*) echo "synthetic shellcheck 1.0"; exit 0 ;; esac
[ -z "${CLOSED:-}" ] || chmod 755 "$CLOSED"
for a in "$@"; do case $a in -x|-S|style) ;; *) echo "$a" >> "$SEEN" ;; esac; done
EOF
chmod 755 "$WORK/stub/shellcheck"

N=0 P="" K="" D=""
mk() {  # mk: a released core with a script in every place that is listed, and some in places that aren't
  local f
  N=$((N + 1)); P="$WORK/c/$N" K="$WORK/c/$N/core"; D="$P/shared/core-tests-$(id -u)"
  mkdir -p "$K/tests/mocks/web/kit" "$K/tests/mocks/web/bin" "$K/tests/fixtures" "$K/tools" "$K/hooks" "$K/lib/sub/deep" "$K/bin" "$P/bin" || quit "a fixture"
  mkdir -m 700 "$P/shared" "$P/tmp" || quit "its own directories"
  if ! { cp "$CORE/tests/run.sh" "$CORE/tests/suite.sh" "$K/tests/" && cp "$CORE/tools/core-check.sh" "$K/tools/"; }; then quit "the files under test"; fi
  for f in bin/tool lib/a.sh lib/sub/b.sh hooks/h.sh tests/mocks/web/kit/k.sh tests/mocks/web/bin/stub \
    lib/sub/deep/no.sh lib/.hidden.sh lib/no.txt tests/fixtures/no.sh tests/mocks/web/no.sh; do printf ':\n' > "$K/$f"; done
  printf '9.9.9\n' > "$K/VERSION"
  # shellcheck disable=SC2016  # the fixture's own code
  printf '#!/bin/sh\n[ -z "${CLOSED:-}" ] || chmod 311 "$CLOSED"\necho "# tests 1"\n' > "$K/tests/test-a.sh"
  chmod 755 "$K/tests/test-a.sh"
  ( cd "$K" && find . -type f | sed 's|^\./||' | sort | xargs sha256sum > "$P/m" && mv "$P/m" MANIFEST ) || quit "a MANIFEST"
}
go() {  # go [VAR=value...]: runs the fixture's suite
  : > "$P/seen"
  run ${LIM[@]+"${LIM[@]}"} env CORE_TESTS_DIR="$P/shared" TMPDIR="$P/tmp" PATH="$P/bin:$WORK/stub:$PATH" SEEN="$P/seen" \
    TEST_JOBS=2 TEST_JOBS_MACHINE=4 "$@" "$K/tests/run.sh"
}
records() { if [[ -d "$D/pass" ]]; then find "$D/pass" ! -type d | grep -c .; else echo 0; fi; }
given() { sort "$P/seen" | tr '\n' ' '; }  # what shellcheck was given
ALL="bin/tool hooks/h.sh lib/a.sh lib/sub/b.sh tests/mocks/web/bin/stub tests/mocks/web/kit/k.sh tests/run.sh tests/suite.sh tests/test-a.sh tools/core-check.sh "
refused() {  # refused <name>: after a run whose list was wrong; then a healthy one
  code "$1: exit 1" 1
  has "$1: shellcheck is not ok" '^not ok - shellcheck'
  has "$1: it says why" "the list of scripts couldn't be made"
  hasnt "$1: shellcheck is not said to pass" '^ok - shellcheck'
  eq "$1: nothing is recorded" "$(records)" 0
  rm -f "$P/bin/find"
  go
  hasnt "$1: the next healthy run doesn't skip" '^# SKIPPED'
  code "$1: the next healthy run: exit 0" 0
  eq "$1: the next healthy run checks every script" "$(given)" "$ALL"
}

# ================ 1. a whole list
mk; go; code "a whole list: exit 0" 0
has "a whole list: shellcheck passes" '^ok - shellcheck \(10 files\)$'
eq "a whole list: every script in a listed place, and no other" "$(given)" "$ALL"
eq "a whole list: recorded" "$(records)" 1
go; has "a whole list: the next run skips" '^# SKIPPED'

mk; rm -rf "$K/hooks" "$K/tests/mocks" "$K/MANIFEST"; go
code "folders that aren't there are no fault: exit 0" 0

# ================ 2. a list cut short
mk; printf "GLOBIGNORE='lib/*.sh'\n" > "$P/env"; go BASH_ENV="$P/env"
hasnt "setup: GLOBIGNORE kept lib/a.sh from shellcheck" '^# SKIPPED'
eq "setup: GLOBIGNORE: what shellcheck was given" "$(grep -c '^lib/a\.sh$' "$P/seen")" 0
refused "GLOBIGNORE"

if ! { mkdir "$WORK/closed" && : > "$WORK/closed/x" && chmod 311 "$WORK/closed"; }; then quit "a closed folder"; fi
shut=1; if ls "$WORK/closed" >/dev/null 2>&1; then shut=0; fi
chmod 755 "$WORK/closed"
if (( ! shut )); then echo "# a folder can't be closed to this user (root?): that case is NOT RUN"
else
  mk; go CLOSED="$K/lib"
  eq "setup: lib/ was closed while the list was made" "$(grep -c '^lib/a\.sh$' "$P/seen")" 0
  refused "a folder that can't be listed for a moment"
fi

real=$(command -v find) || quit "there is no find"
# Only the listing's call is changed: it is the one whose arguments are a folder's name, !, -type and d.
stub_find() {  # stub_find <what the listing's find does instead>
  printf '#!/bin/sh\n[ "$*" = "lib ! -type d" ] || exec "%s" "$@"\n%s\n' "$real" "$1" > "$P/bin/find"
  chmod 755 "$P/bin/find"
}
mk; stub_find "\"$real\" \"\$@\"; exit 1"; go; refused "a find that fails"
mk; stub_find "\"$real\" \"\$@\" | grep -v '^lib/a[.]sh\$'"; go; refused "a find that misses a name"
finish
