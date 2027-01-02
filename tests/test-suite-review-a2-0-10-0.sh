#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for other processes
# core-suite-speed, what the second look at review A found:
#   1. A list of scripts that is cut short is never a pass: shellcheck is not ok, exit 1, nothing is recorded.
#   2. A link that leads nowhere is listed, so shellcheck fails on it; a pattern that matches nothing isn't listed.
#   3. The fingerprint changes with each executable bit on its own (R3).
#
# The shell makes the list itself, so the fault in 1 is an exported function named printf that fails for one name.
# Every run has its own CORE_TESTS_DIR, so the real shared directory is never used, and a time limit.
# Points 1 and 2 need T2's patch on tests/run.sh. Synthetic data only; no git history needed. KEEP=1 keeps the trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE TMPDIR
unset TS_DIR TS_WHY TS_FP TS_REC_VERSION TS_REC_WHEN TS_REC_FILES TS_ORDER TS_TIMES TS_SHARED TS_SLOTS
unset TS_TIMES_LINE TS_WAIT_NOTE TS_WAIT_MAX TS_INNER
umask 022
exec < /dev/null

LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 60); fi
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
trap 'if [[ -z "${KEEP:-}" ]]; then rm -rf "$WORK"; fi' EXIT

# A shellcheck that notes each file it is given, and fails for one that isn't there.
mkdir -p "$WORK/stub" "$WORK/c" || quit "the scratch directories"
cat > "$WORK/stub/shellcheck" <<'EOF'
#!/bin/sh
case "$*" in *--version*) echo "synthetic shellcheck 1.0"; exit 0 ;; esac
rc=0
for a in "$@"; do
  case $a in -x|-S|style) continue ;; esac
  echo "$a" >> "$SEEN"
  [ -e "$a" ] || { echo "no such file: $a"; rc=1; }
done
exit "$rc"
EOF
chmod 755 "$WORK/stub/shellcheck"

N=0 P="" K="" D=""
mk() {  # mk: a released core of one test file and two scripts, with its own shared directory
  N=$((N + 1)); P="$WORK/c/$N" K="$WORK/c/$N/core"; D="$P/shared/core-tests-$(id -u)"
  if ! { mkdir -p "$K/tests" "$K/tools" "$K/lib" "$K/bin" "$P/bin" && mkdir -m 700 "$P/shared" "$P/tmp"; }; then quit "a fixture"; fi
  if ! { cp "$CORE/tests/run.sh" "$CORE/tests/suite.sh" "$K/tests/" && cp "$CORE/tools/core-check.sh" "$K/tools/"; }; then quit "the files under test"; fi
  printf '9.9.9\n' > "$K/VERSION"; printf ':\n' > "$K/bin/tool"; printf ':\n' > "$K/lib/late.sh"
  printf '#!/bin/sh\necho "# tests 1"\n' > "$K/tests/test-a.sh"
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
ALL="bin/tool lib/late.sh tests/run.sh tests/suite.sh tests/test-a.sh tools/core-check.sh "
refused() {  # refused <name>
  code "$1: exit 1" 1
  has "$1: shellcheck is not ok" '^not ok - shellcheck'
  hasnt "$1: shellcheck is not said to pass" '^ok - shellcheck'
  eq "$1: nothing is recorded" "$(records)" 0
}

# ================ 1. a list cut short
mk; go; code "setup: a whole list: exit 0" 0
eq "a whole list: every script, and no pattern that matched nothing" "$(given)" "$ALL"
eq "setup: a whole list: recorded" "$(records)" 1

mk; go 'BASH_FUNC_printf%%=() { [[ "$#:${2-}" != 2:lib/late.sh ]] || return 1; builtin printf "$@"; }'
eq "setup: the listing stopped partway" "$(given)" "bin/tool "
refused "a name can't be written"

mk
real=$(command -v sort) || quit "there is no sort"
printf '#!/bin/sh\n[ "$*" = -u ] || exec "%s" "$@"\n"%s" -u | head -n 1\nexit 1\n' "$real" "$real" > "$P/bin/sort"
chmod 755 "$P/bin/sort"
go
eq "setup: sort gave one name" "$(given)" "bin/tool "
refused "sort fails partway"

# ================ 2. a link that leads nowhere
mk; rm "$K/MANIFEST"
ln -s nowhere "$K/lib/gone.sh" || quit "a link"
go
eq "a dangling link is given to shellcheck" "$(given)" "bin/tool lib/gone.sh ${ALL#bin/tool }"
code "a dangling link: exit 1" 1
has "a dangling link: shellcheck is not ok" '^not ok - shellcheck'

# ================ 3. the executable bits
V="$WORK/v"
if ! { mkdir -p "$V" && printf 'synthetic\n' > "$V/tool"; }; then quit "a copy"; fi
fp() {  # fp <mode>: the fingerprint of the copy with its one file in that mode
  chmod "$1" "$V/tool" || quit "chmod"
  env PATH="$WORK/stub:$PATH" "$BASH" -c '. "$1" && ts_fingerprint "$2" && printf "%s" "$TS_FP"' fp "$CORE/tests/suite.sh" "$V" 2>&1
}
differ() {  # differ <whose bit> <mode with it>
  local a b; a=$(fp 644) b=$(fp "$2")
  out="644: $a"$'\n'"$2: $b"
  if [[ "$a" =~ ^[0-9a-f]{64}$ && "$b" =~ ^[0-9a-f]{64}$ && "$a" != "$b" ]]; then ok; else bad "the bit of $1 alone changes the fingerprint"; fi
}
eq "setup: the same mode, the same fingerprint" "$(fp 644)" "$(fp 644)"
differ "the owner" 744
differ "the group" 654
differ "others" 645
finish
