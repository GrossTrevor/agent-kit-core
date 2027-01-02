#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the child bash expands these, not this shell
# core-suite-speed, review B's findings 1-3.
#   1. kit-status asks adapter.sh again once it knows the repo's root (R13, R26): a kit_config_file defined from
#      something under $KIT_ROOT is asked in a subdirectory too.
#   2. release-check's suite and an ordinary one share the machine when /tmp/claude-<uid> doesn't exist (R14, R20).
#   3. A folder with a rule's name stops the install at step 4, with the message and the files main gave.
# In part 2 a literal /tmp in the copies is a stand-in, so the real /tmp/claude-<uid> is neither read nor written.
# Synthetic data only. Needs no git history.
set -uo pipefail
unset CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE KIT_ADAPTER HAWTHORNE_RUN KEEP
unset KIT_ROOT MAIN KIT_DIR CORE_HOME IF_INSTALLER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
WORK=$(cd -P -- "$WORK" && pwd -P) || exit 1
umask 022

# ---- 1. which adapter.sh answer kit-status keeps ------------------------------------------------------------------------
k="$WORK/trust-kit" r="$WORK/trust-repo"
mkdir -p "$k/kit" "$r/.kit" "$r/sub" "$r/docs/specs/from-default" "$r/elsewhere/from-config"
printf 'KIT_NAME=scratch-kit\nENABLE_MARKER=.kit/mock.conf\nREPO_CONFIG=.kit/mock.conf\n' > "$k/kit/adapter.conf"
ln -s "$CORE" "$k/core"
cat > "$k/kit/adapter.sh" <<'EOF'
if [[ -f "$KIT_ROOT/.kit/approvals" ]]; then
  # 3: the file itself is approved. 1: nothing is, so no config file is read.
  kit_config_file() { if [[ -f "$KIT_ROOT/.kit/approved" ]]; then return 3; fi; return 1; }
fi
EOF
: > "$r/.kit/approvals"
printf 'SPECS_DIR=elsewhere\n' > "$r/.kit/mock.conf"
git init -q "$r"
for at in root sub; do
  d=$r
  [[ $at == root ]] || d=$r/sub
  for state in unapproved approved; do
    want=from-default other=from-config
    rm -f "$r/.kit/approved"
    if [[ $state == approved ]]; then : > "$r/.kit/approved"; want=from-config other=from-default; fi
    run env KIT_ADAPTER="$k/kit/adapter.conf" bash -c 'cd "$1" && exec "$2"' _ "$d" "$CORE/bin/kit-status"
    code "$at, $state config: kit-status runs" 0
    has "$at, $state config: lists $want" "$want"
    hasnt "$at, $state config: doesn't list $other" "$other"
  done
done

# ---- 2. one shared directory for release-check's suite and any other ----------------------------------------------------
fake="$WORK/fake" rel="$WORK/release" seen="$WORK/seen"
mkdir -p "$fake" "$rel/tools" "$rel/tests/mocks/web/kit" "$WORK/own-tmp" "$WORK/mine"
chmod 700 "$WORK/own-tmp" "$WORK/mine"
for f in tools/release-check.sh tests/suite.sh; do
  sed -E "s#(^|[^S])/tmp([^a-zA-Z]|\$)#\1$fake\2#g" "$CORE/$f" > "$rel/$f"
done
out=""
if grep -qF "$fake/claude-" "$rel/tests/suite.sh"; then ok; else bad "the stand-in for /tmp is in suite.sh's copy"; finish; exit 1; fi
printf '9.9.9\n' > "$rel/VERSION"
printf 'KIT_NAME=scratch-kit\n' > "$rel/tests/mocks/web/kit/adapter.conf"
cat > "$rel/tools/make-release.sh" <<'STUB'
#!/usr/bin/env bash
d=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/dist
mkdir -p "$d" && : > "$d/agent-kit-core-9.9.9.tar.gz" && : > "$d/agent-kit-core-9.9.9.tar.gz.sha256"
STUB
# In place of the vendored suite: where it would share the machine, and what it was handed.
cat > "$rel/tools/sync-core.sh" <<STUB
#!/usr/bin/env bash
. '$rel/tests/suite.sh'
ts_dir
{ printf '%s\n' "\$TS_DIR"; printenv CORE_TESTS_DIR || echo unset; } > '$seen'
exit 1
STUB
chmod 755 "$rel/tools/"*.sh
new_git "$rel"

shared() {  # shared <case> <directory wanted> <CORE_TESTS_DIR wanted in the suite> <env arguments...>
  local name=$1 want=$2 handed=$3; shift 3
  rm -f "$seen"
  run env "$@" "$rel/tools/release-check.sh"
  code "$name: release-check ends at the stub" 1
  eq "$name: release-check's suite shares" "$(sed -n 1p "$seen" 2>/dev/null)" "$want"
  eq "$name: CORE_TESTS_DIR in that suite" "$(sed -n 2p "$seen" 2>/dev/null)" "$handed"
  run env "$@" bash -c '. "$1"; ts_dir; echo "$TS_DIR"' _ "$rel/tests/suite.sh"
  eq "$name: an ordinary suite shares the same" "$out" "$want"
}
u=core-tests-$EUID
shared "no claude directory, no TMPDIR" "$fake/$u" "$fake" -u TMPDIR
shared "no claude directory, a TMPDIR" "$WORK/own-tmp/$u" "$WORK/own-tmp" TMPDIR="$WORK/own-tmp"
shared "no claude directory, a caller's CORE_TESTS_DIR" "$WORK/mine/$u" "$WORK/mine" CORE_TESTS_DIR="$WORK/mine" TMPDIR="$WORK/own-tmp"
mkdir -m 700 "$fake/claude-$EUID"
shared "a claude directory" "$fake/claude-$EUID/$u" unset TMPDIR="$WORK/own-tmp"
shared "a claude directory, a caller's CORE_TESTS_DIR" "$WORK/mine/$u" "$WORK/mine" CORE_TESTS_DIR="$WORK/mine" TMPDIR="$WORK/own-tmp"

# ---- 3. a folder with a rule's name -------------------------------------------------------------------------------------
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }
kit="$WORK/kit"
if ! if_kit "$kit" web "TOOLS_CHECK_CMD=@KIT@/kit/check-tools"; then out=""; bad "the scratch kit is built"; finish; exit 1; fi
# The two rules are the first and the last, so nothing and one rule are already placed when the install stops.
for rule in CORE-RULES.md WORKFLOW-RULES.md; do
  rm -rf "$kit/rules"
  mkdir -p "$kit/rules/$rule"
  if_home "rule-$rule"
  [[ $HOME == "$WORK"/homes/* && $(command -v sudo) == "$IF_STUBS/sudo" ]] || { out=""; bad "a throwaway HOME and stubs"; finish; exit 1; }
  if_install "$kit"
  ih="$HOME/.local/share/mock-web-kit"
  code "$rule is a folder: the install fails" 1
  # kit-info's line number moves with any edit of it.
  eq "$rule is a folder: the message" "$(grep 'step [0-9]' <<<"$IF_ERR" | sed -E 's/: line [0-9]+: /: line N: /')" \
    "error: step 4: rendering $ih/core/rules/$rule failed: $ih/core/bin/kit-info: line N: $ih/rules/$rule: Is a directory"
  # core/ is the installed copy of the code under test, so its files aren't listed. The rule before the folder is placed.
  want=$({
    printf './.config/mock-web-kit/%s\n' allow-commands deny-commands
    for f in "$CORE"/bin/* mw-guard; do printf './.local/bin/%s\n' "${f##*/}"; done
    (cd "$kit" && find kit ! -type d) | sed 's|^|./.local/share/mock-web-kit/|'
    [[ $rule != WORKFLOW-RULES.md ]] || echo ./.local/share/mock-web-kit/rules/CORE-RULES.md
  } | LC_ALL=C sort)
  got=$(cd "$HOME" && find . ! -path './.local/share/mock-web-kit/core/*' ! -type d | LC_ALL=C sort)
  eq "$rule is a folder: the files on disk" "$got" "$want"
  if [[ -d $ih/rules/$rule ]]; then ok; else bad "$rule is a folder: it is still one"; fi
  eq "$rule is a folder: nothing is put in it" "$(find "$ih/rules/$rule" -mindepth 1)" ""
done

finish
