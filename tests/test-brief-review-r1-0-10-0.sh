#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plans and briefs hold literal backticks
# core-0-10-0-briefs T2: the six findings of review r1.
#   1. a failed listing of the base's paths, for an owned glob, says the check didn't run, never nothing (R13).
#   2. git's process count doesn't grow with the sum lines an owned glob matches.
#   3. a sum line's name keeps a trailing tab, as the test guard reads it (R12).
#   4. an indented placeholder is still the template's (R3).
#   5. a form feed or a vertical tab alone is blank (R3).
#   6. a file name's control characters don't reach stderr.
# Both mock kits. Synthetic data only; none of this repo's git history; no timing.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME BASH_ENV CLAUDE_PROJECT_DIR
unset BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_NAME
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-01-01T00:00:00Z
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
SLUG=review-demo
UNRUN_RE='([Dd]idn.{1,3}t|[Dd]id not) run'
FLAG=', whose sum in '
TAB=$'\t'
bail() { echo "Bail out! $*"; exit 2; }
eval "lib_$(declare -f eq)"
eq() { local keep=$out; lib_eq "$@"; out=$keep; }  # lib.sh's leaves the failure's text in $out, where later checks read
g() { git -C "$1" "${@:2}" >/dev/null 2>&1 || bail "git ${*:2} in $1"; }
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-$1}" > "$1" || bail "can't write $1"; }
sum() { local s; printf -v s '%064d' 0; printf '%s' "${s//0/$1}"; }

# A git that notes each call, and can fail the two calls that ask whether the base holds a path.
REAL_GIT=$(command -v git) || exit 2
mkdir -p "$WORK/stub"
{ printf '#!/usr/bin/env bash\nreal=%q\n' "$REAL_GIT"
  printf '%s\n' 'a=("$@") i=0' \
    'while (( i < $# )); do case ${a[i]} in -C|-c|--git-dir|--work-tree) i=$((i + 2)) ;; -*) i=$((i + 1)) ;; *) break ;; esac; done' \
    'echo "${a[i]-} ${a[i+1]-}" >> "$STUB_LOG"' \
    'case "${STUB_FAIL:-}:${a[i]-}:${a[i+1]-}" in' \
    '  catfile:cat-file:-e) exit 128 ;;' \
    '  lstree:ls-tree:*) exit 128 ;;' \
    '  partial:ls-tree:*) "$real" "$@"; exit 1 ;;' \
    'esac' \
    'exec "$real" "$@"'
} > "$WORK/stub/git"
chmod 755 "$WORK/stub/git"

# ---- The places ------------------------------------------------------------------------------------------------------
base_files() {  # base_files <repo>
  local i lines=""
  put "$1/agents/planner.md"; put "$1/docs/api.md"
  lines+="$(sum 1)  web/agents/planner.md$TAB"$'\n'"$(sum 2)  web/docs/api.md"$'\n'
  for i in 1 2; do put "$1/docs/few/f$i.md"; lines+="$(sum 3)  web/docs/few/f$i.md"$'\n'; done
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do put "$1/docs/many/f$i.md"; lines+="$(sum 4)  web/docs/many/f$i.md"$'\n'; done
  lines+="$(sum 5)  web/docs/few/ghost.md"
  put "$1/tests/fixtures/sums.sha256" "$lines"
  g "$1" add -- agents docs tests; g "$1" commit -q -m "the base's files"
}
plan() {  # plan <owned path>...: T1 owns them, under each repo's prefix
  local f p s=""
  for p in "${PRES[@]}"; do for f in "$@"; do s+="\`$p$f\`, "; done; done
  { printf '# Plan\n\n## Tasks\n\n### T1: part\n'
    [[ -z "$s" ]] || printf -- '- owns: %s\n' "${s%, }"
    printf -- '- verify: `true`\n\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | part |\n'
  } > "$P/$SD/$SLUG/plan.md"
}
start_spec() {
  put "$P/$SD/$SLUG/requirements.md" '# Review'; plan docs/api.md
  (cd "$P" && "$KST" init "$SLUG" && "$KST" sync "$SLUG" && "$KST" set "$SLUG" phase approved) >/dev/null 2>&1 || bail "kit-status in $P"
}
make_web() {
  SD=docs/specs PRES=("") P="$WORK/web"
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  new_git "$P" trunk; put "$P/.kit/mock.conf" BASE_BRANCH=trunk
  printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
  g "$P" add .kit; g "$P" commit -q -m kit; base_files "$P"; start_spec
}
make_workspace() {
  local r
  SD=specs PRES=(src/pkga/ src/pkgb/) P="$WORK/ws"
  mkdir -p "$WORK/kits/ws-on"; cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-on/" || bail "can't copy the workspace mock"
  printf 'CHECK_WORKSPACE_REPOS=on\n' >> "$WORK/kits/ws-on/kit/adapter.conf"
  export KIT_ADAPTER="$WORK/kits/ws-on/kit/adapter.conf"
  put "$P/.wskit/kit.conf" BASE_BRANCH=trunk
  ! git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1 || bail "$P is inside a git repo on this machine"
  for r in pkga pkgb; do new_git "$P/src/$r" trunk; base_files "$P/src/$r"; done
  start_spec
}

LOG="$WORK/git.log"
cmd() {  # cmd <mode> <command...>: run in $P through the stub
  : > "$LOG"
  out=$(cd "$P" && env "PATH=$WORK/stub:$PATH" "STUB_LOG=$LOG" "STUB_FAIL=$1" "${@:2}" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s\n%s\nexit %s\n' "${*:2}" "$out" "$rc"; fi
}
calls() { grep -c -- "$1" "$LOG"; }

suite() {  # suite <mock>
  local m=$1 mode few many base p n=${#PRES[@]}

  # 1
  plan 'docs/few/*.md'
  cmd "" "$HW" questions "$SLUG"
  for p in "${PRES[@]}"; do
    has "1 ($m): an owned glob is flagged for a path the base holds" "${p}docs/few/f1\.md"
  done
  hasnt "1 ($m): and not for one it doesn't" 'ghost'
  cmd catfile "$HW" questions "$SLUG"
  has "1 ($m), cat-file -e fails: questions flags the path or says the check didn't run" "docs/few/f1\.md|$UNRUN_RE"
  cmd catfile "$KST" --check "$SLUG"
  has "1 ($m), cat-file -e fails: --check flags the path or says the check didn't run" "docs/few/f1\.md|$UNRUN_RE"
  for mode in lstree partial; do
    cmd "$mode" "$HW" questions "$SLUG"
    code "1 ($m), $mode: questions exits 0" 0
    has "1 ($m), $mode: questions says the check didn't run" "$UNRUN_RE"
    cmd "$mode" "$KST" --check "$SLUG"
    has "1 ($m), $mode: --check says the check didn't run" "^note      $SLUG: .*$UNRUN_RE"
  done

  # 2
  cmd "" "$HW" questions "$SLUG"; few=$(calls '')
  eq "2 ($m): one listing for each repo" "$(calls '^ls-tree ')" "$n"
  eq "2 ($m): one git grep for each repo" "$(calls '^grep ')" "$n"
  plan 'docs/many/*.md'
  cmd "" "$HW" questions "$SLUG"; many=$(calls '')
  has "2 ($m): the last of many is flagged" 'docs/many/f12\.md'
  eq "2 ($m): as many git processes for twelve matching lines as for two" "$many" "$few"
  plan docs/api.md
  cmd "" "$HW" questions "$SLUG"
  eq "2 ($m): no listing when no glob is owned" "$(calls '^ls-tree ')" 0
  plan
  cmd "" "$HW" questions "$SLUG"
  eq "2 ($m): no listing when no path is owned" "$(calls '^ls-tree ')" 0

  # 3
  for base in agents/planner.md 'agents/plan*.md'; do
    plan "$base" docs/api.md
    cmd "" "$HW" questions "$SLUG"
    has "3 ($m), owns $base: the line with no tab is flagged" 'docs/api\.md'
    hasnt "3 ($m), owns $base: questions reads no name from a line that ends in a tab" 'agents/planner\.md'
    cmd "" "$KST" --check "$SLUG"
    has "3 ($m), owns $base: --check flags the other line" "docs/api\.md$FLAG"
    hasnt "3 ($m), owns $base: --check doesn't flag the tab line" "agents/planner\.md$FLAG"
  done
}
for m in web workspace; do
  "make_$m"; suite "$m"
done

# ---- The brief -------------------------------------------------------------------------------------------------------
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
D="$WORK/briefs"; mkdir -p "$D"
cd "$D" || exit 2
PARTS=(Objective Read Owns Verify "Stop when" Report)
FENCE='```'
brief() {  # brief <file> <Verify's text>
  local p
  { for p in "${PARTS[@]}"; do
      if [[ "$p" == Verify ]]; then printf '## %s\n%s\n' "$p" "$2"; else printf '## %s\nFilled in.\n' "$p"; fi
    done; } > "$1" || exit 2
}
check() { run "$KI" brief check "$1"; }
probs() {  # probs <label> <Verify's text> <line>
  brief b.md "$2"; check b.md
  code "$1: exits 1" 1
  eq "$1: the one line" "$out" "$3"
}
hold=$("$KI" brief template | awk '/^## /{ on = ($0 == "## Verify"); next } on && /^<.*>$/')
[[ -n "$hold" ]] || bail "the template has no Verify placeholder"

# 4
HELD="Verify: still the template's placeholder"
probs "4: a placeholder after two spaces" "  $hold" "$HELD"
probs "4: a placeholder after a tab" "$TAB$hold" "$HELD"
probs "4: an indented placeholder in a fence" "$FENCE"$'\n'"    $hold"$'\n'"$FENCE" "$HELD"
probs "4: a placeholder between form feeds" $'\f'"$hold"$'\f' "$HELD"
brief b.md "  Run: $hold, then this."; check b.md
code "4: a placeholder inside a longer line passes" 0

# 5
for c in $'\f' $'\v' $' \f\v\t'; do
  q=$(printf '%q' "$c")
  probs "5: only $q" "$c" "Verify: empty"
  probs "5: a fence that holds only $q" "$FENCE"$'\n'"$c"$'\n'"$FENCE" "Verify: empty"
done
brief b.md $'\f''bash tests/example.sh'; check b.md
code "5: text after a form feed passes" 0

# 6
for loc in C C.UTF-8; do
  export LC_ALL=$loc
  check $'evil\033[31m\nx\r\a\x7f.md'
  code "6 ($loc): a missing file exits 2" 2
  eq "6 ($loc): one line" "$(grep -c '' <<<"$out")" 1
  eq "6 ($loc): no control character" "$(tr -d '\n' <<<"$out" | LC_ALL=C tr -dc '\000-\037\177' | wc -c | tr -d ' ')" 0
  has "6 ($loc): the rest of the name is there" 'evil.*31m.*x.*\.md'
  check $'c1\xc2\x9b31m.md'
  hasnt "6 ($loc): no control sequence introducer of two bytes" $'\xc2\x9b'
  : > $'empty\033.md'; check $'empty\033.md'
  hasnt "6 ($loc): an empty file's name is harmless too" $'\033'
  plain='a plain näme — ü.md'
  check "$plain"
  has "6 ($loc): an ordinary name stays as it is" "can't read $plain as a regular file"
done
export LC_ALL=C

cd "$CORE" || exit 2
finish
