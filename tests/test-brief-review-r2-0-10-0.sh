#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plans hold literal backticks
# core-0-10-0-briefs T2: the three findings of review r2.
#   1. a locked sum file whose path holds a tab says the check didn't run, never nothing.
#   2. one whose name holds a newline says the same, never a flag read out of its own name.
#   3. the base's listing gives a glob no path that isn't on the base.
# Both mock kits. Synthetic data only; none of this repo's git history; no timing.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME BASH_ENV CLAUDE_PROJECT_DIR
unset BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_NAME
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-01-01T00:00:00Z
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
SLUG=review-demo
UNRUN_RE='([Dd]idn.{1,3}t|[Dd]id not) run'
TAB=$'\t' NL=$'\n'
bail() { echo "Bail out! $*"; exit 2; }
g() { git -C "$1" "${@:2}" >/dev/null 2>&1 || bail "git ${*:2} in $1"; }
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-x}" > "$1" || bail "can't write $1"; }
printf -v SUM '%064d' 0

base_files() {  # base_files <repo>
  put "$1/docs/a.md"
  put "$1/tests/fixtures/sums.sha256" "$SUM  web/docs/a.md$NL$SUM  web//0"
  g "$1" add -- docs tests; g "$1" commit -q -m "the base's files"
}
plan() {  # plan <owned path>: T1 owns it, under each repo's prefix
  local p s=""
  for p in "${PRES[@]}"; do s+="\`$p$1\`, "; done
  { printf '# Plan\n\n## Tasks\n\n### T1: part\n- owns: %s\n' "${s%, }"
    printf -- '- verify: `true`\n\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | part |\n'
  } > "$P/$SD/$SLUG/plan.md"
}
start_spec() {
  put "$P/$SD/$SLUG/requirements.md" '# Review'; plan docs/a.md
  (cd "$P" && "$KST" init "$SLUG" && "$KST" sync "$SLUG" && "$KST" set "$SLUG" phase approved) >/dev/null 2>&1 || bail "kit-status in $P"
}
make_web() {
  SD=docs/specs PRES=("") P="$WORK/web" REPO="$WORK/web"
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  new_git "$P" trunk; put "$P/.kit/mock.conf" BASE_BRANCH=trunk
  printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
  g "$P" add .kit; g "$P" commit -q -m kit; base_files "$P"; start_spec
}
make_workspace() {
  local r
  SD=specs PRES=(src/pkga/ src/pkgb/) P="$WORK/ws" REPO="$WORK/ws/src/pkga"
  mkdir -p "$WORK/kits/ws-on"; cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-on/" || bail "can't copy the workspace mock"
  printf 'CHECK_WORKSPACE_REPOS=on\n' >> "$WORK/kits/ws-on/kit/adapter.conf"
  export KIT_ADAPTER="$WORK/kits/ws-on/kit/adapter.conf"
  put "$P/.wskit/kit.conf" BASE_BRANCH=trunk
  ! git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1 || bail "$P is inside a git repo on this machine"
  for r in pkga pkgb; do new_git "$P/src/$r" trunk; base_files "$P/src/$r"; done
  start_spec
}
cmd() {  # cmd <command...>: run in $P
  out=$(cd "$P" && "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
}
add_file() {  # add_file <path in $REPO> <text>: onto the base
  put "$REPO/$1" "$2"; g "$REPO" add -- "$1"; g "$REPO" commit -q -m add
}
drop_file() { g "$REPO" rm -q -- "$1"; g "$REPO" commit -q -m drop; }

unrun() {  # unrun <label> <locked file> <owned path>: with that file on the base, both commands say the check didn't run
  local want
  plan "$3"
  cmd "$KST" --check "$SLUG"; want=$rc
  add_file "$2" "$SUM  web/docs/a.md"
  cmd "$HW" questions "$SLUG"
  code "$1: questions exits 0" 0
  has "$1: questions says the check didn't run" "$UNRUN_RE"
  hasnt "$1: questions flags nothing" ', sum in '
  cmd "$KST" --check "$SLUG"
  code "$1: --check's exit code stays" "$want"
  has "$1: --check says the check didn't run" "^note      $SLUG: .*$UNRUN_RE"
  hasnt "$1: --check flags nothing" ', whose sum in '
  drop_file "$2"
}

flagged() {  # flagged <label>: docs/a.md is flagged as usual and the check ran
  local p
  plan docs/a.md
  cmd "$HW" questions "$SLUG"
  for p in "${PRES[@]}"; do has "$1: questions flags ${p}docs/a.md" "T1: ${p}docs/a\.md, sum in "; done
  hasnt "$1: questions doesn't say it didn't run" "$UNRUN_RE"
  cmd "$KST" --check "$SLUG"
  for p in "${PRES[@]}"; do has "$1: --check flags ${p}docs/a.md" "T1 owns ${p}docs/a\.md, whose sum in "; done
  hasnt "$1: --check doesn't say it didn't run" "$UNRUN_RE"
}

suite() {  # suite <mock>
  local m=$1
  flagged "control ($m)"

  unrun "1 ($m), a path that starts with a tab" "${TAB}foo/tests/sums" docs/a.md
  unrun "1 ($m), a tab inside the name" "tests/a${TAB}b" docs/a.md
  unrun "2 ($m), a newline in the name" "tests/n${NL}l" tests/n

  # Only a locked file that holds a sum line counts.
  add_file "${TAB}foo/notes/list" "$SUM  web/docs/a.md"
  add_file "notes/n${NL}l" "$SUM  web/docs/a.md"
  add_file "tests/no${TAB}sum${NL}here" "no sum line"
  flagged "a file that isn't locked, or holds no sum line ($m)"
  drop_file "${TAB}foo/notes/list"; drop_file "notes/n${NL}l"; drop_file "tests/no${TAB}sum${NL}here"

  # 3
  plan '*/0'
  cmd "$HW" questions "$SLUG"
  code "3 ($m): questions exits 0" 0
  hasnt "3 ($m): questions flags no path that isn't on the base" ', sum in '
  hasnt "3 ($m): and the check ran" "$UNRUN_RE"
  cmd "$KST" --check "$SLUG"
  hasnt "3 ($m): --check flags no path that isn't on the base" ', whose sum in '
  hasnt "3 ($m): and --check ran it" "$UNRUN_RE"
}
for m in web workspace; do
  "make_$m"; suite "$m"
done

cd "$CORE" || exit 2
finish
