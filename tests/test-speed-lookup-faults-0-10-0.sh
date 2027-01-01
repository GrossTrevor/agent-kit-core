#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown, jq and bash for other files
# core-suite-speed T3.4 (R12, R13, R26): faults that test-speed-same-lookups-0-10-0.sh lets through. Green before and after
# T3.4. Each copy of the spec holds a word of its own (MAIN, SHIP, ...), so a view says which copy it was read from.
#
# 1. ship/<slug> lags main and one merge-base fails: at most the one answer that failed comes from the stale branch.
#    Fault: spec_where keeps an "elsewhere" that a failed git gave.
# 2. A merged stage's branch lingers and one jq that reads the status file fails: the same, for the stage's branch.
#    Fault: spec_where ignores spec_branch's status 2.
# 3. The caller exports view_json's own variables: nothing believes them. Fault: they aren't emptied when the file loads.
# 4. A linked worktree without the marker, and its main checkout with or without one. Fault: main isn't asked.
#
# How often git and jq are called isn't checked: each call of the kind is failed in turn, however many there are.
# Synthetic data only; no git history needed. KEEP=1 keeps the scratch trees.
set -uo pipefail
unset TEST_JOBS TEST_JOBS_MACHINE CORE_TESTS_DIR CORE_TESTS_FORCE KIT_ADAPTER HAWTHORNE_RUN
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_FROM_HAWTHORNE
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX _vj_slug _vj_branch _vj_else _vj_unsure
SETUP=2026-11-10T09:00:00Z
export KIT_STATUS_NOW=2026-11-20T09:00:00Z GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
bail() { echo "Bail out! $*" >&2; rm -rf "$WORK"; exit 2; }
if ! { REAL_GIT=$(command -v git) && REAL_JQ=$(command -v jq); }; then bail "no git or no jq"; fi
export REAL_GIT REAL_JQ
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
DS=docs/specs

# A copy's number is the task ticked in its tasks.md and, plus 10, the day it was committed.
declare -A IX=([MAIN]=1 [SHIP]=2 [STAGE]=5 [OLD]=6 [DECOY]=7)
copy() {  # copy <repo> <WORD>: that copy of demo, committed on the branch checked out
  local r=$1 w=$2 n=${IX[$2]} d="$1/$DS/demo" i s day
  mkdir -p "$d" || return 1
  printf '%s\n' "# Reader $w" > "$d/requirements.md"
  printf '%s\n' "# Design $w" > "$d/design.md"
  printf '%s\n' "# Plan $w" > "$d/plan.md"
  { echo '# Tasks'; echo; for i in 1 2 3 4 5 6 7; do s=' '; (( i != n )) || s=x; echo "- [$s] T$i $w box"; done; } > "$d/tasks.md"
  printf '%s\n' '# Decisions' '' "### D-1: which $w answer?  [blocks: T7]  [reversible: yes]" \
    '**Status:** open · **Raised:** 2026-11-10' '**Context:** synthetic.' > "$d/decisions.md"
  day="2026-11-1${n}T09:00:00Z"
  git -C "$r" add -- "$DS" && GIT_AUTHOR_DATE=$day GIT_COMMITTER_DATE=$day git -C "$r" commit -qm "docs: $w"
}
place() {  # place <repo> <phase> [<owner branch>]: the kit on, demo's status, and branch `empty` from before any spec
  new_git "$1" && mkdir -p "$1/.kit" "$1/.agent/status" && printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf" \
    && printf '.agent/\n' >> "$1/.git/info/exclude" && git -C "$1" add .kit && git -C "$1" commit -qm kit && git -C "$1" branch empty \
    && jq -n --arg phase "$2" --arg b "${3:-}" '"2026-11-10T09:00:00Z" as $t | {schema: 1, slug: "demo", title: "", phase: $phase,
      created: $t, updated: $t, milestones: [], stages: [], deployed: {},
      tasks: [range(1; 8) | {id: "T\(.)", size: "S", deps: [], milestones: [], goal: "goal \(.)", status: "pending", reason: null,
        owner: null, branch: null, started: null, finished: null}],
      links: {decisions_open: ["D-1"], review: null, evidence: null}, history: [{at: $t, by: "init", what: "phase", to: "drafting"}]}
      + (if $b == "" then {} else {owner: {mode: "moab", run: "20261118T200000Z", campaign: "c", stage: "S2", branch: $b, since: $t}} end)' \
      > "$1/.agent/status/demo.json"
}
on_branch() {  # on_branch <repo> <branch> <from> <WORD>: the copy on a new branch; main is checked out after
  git -C "$1" checkout -q -b "$2" "$3" && copy "$1" "$4" && git -C "$1" checkout -q main
}
ks() { (cd "$1" && shift && "$CORE/bin/kit-status" "$@"); }  # ks <dir> <args...>
# What a view shows that depends on where the spec is: the decision, the ticked tasks, the last activity.
FACTS='[.decisions[0].question, ([.tasks[] | select(.ticked) | .id] | join(" ")), .last_activity]'
facts() { jq -c "$FACTS" "$1" 2>&1; }

# ---- A git or jq that fails once ----------------------------------------------------------------------------------
# Call number STUB_NTH of those matching STUB_MATCH fails as the tool does; every other call is the real one's.
for t in git jq; do
  n=128; [[ $t == git ]] || n=5
  mkdir -p "$WORK/stub/$t"
  printf '%s\n' '#!/usr/bin/env bash' 'if [[ "$*" =~ $STUB_MATCH ]]; then' '  echo x >> "$STUB_LOG"; mapfile -t calls < "$STUB_LOG"' \
    "  if (( \${#calls[@]} == STUB_NTH )); then echo 'synthetic failure' >&2; exit $n; fi" 'fi' \
    "exec \"\$REAL_${t^^}\" \"\$@\"" > "$WORK/stub/$t/$t"
  chmod +x "$WORK/stub/$t/$t"
done
# one_failure <label> <repo> <tool> <which calls> <facts when nothing fails>
one_failure() {
  local l=$1 r=$2 tool=$3 match=$4 want=$5 n=0 seen=0 first="" many="" count log="$WORK/stub/log"
  ks "$r" demo --json > "$WORK/clean" 2>&1; eq "$l: control: the view when nothing fails" "$(facts "$WORK/clean")" "$want"
  while (( ++n <= 60 )); do
    : > "$log"
    (export STUB_MATCH=$match STUB_NTH=$n STUB_LOG=$log PATH="$WORK/stub/$tool:$PATH"; ks "$r" demo --json) > "$WORK/view" 2> "$WORK/err"
    rc=$?
    (( $(wc -l < "$log") >= n )) || break
    # A view that refuses shows nothing wrong. Only a jq that can't load the status file may do that.
    if (( rc != 0 )); then [[ $tool == jq && ! -s "$WORK/view" ]] || many+="call $n: exit $rc, $(head -n 2 "$WORK/err")"$'\n'; continue; fi
    seen=$((seen + 1))
    count=$(jq -n --argjson w "$want" --slurpfile v "$WORK/view" "(\$v[0] | $FACTS) as \$g | [range(\$w | length) | select(\$w[.] != \$g[.])] | length" 2>&1)
    [[ "$count" =~ ^[01]$ ]] || { many+="call $n: $count wrong, $(facts "$WORK/view")"$'\n'; (( n > 1 )) || first=$many; }
  done
  out="$seen views in $n runs"; if (( seen >= 1 && n <= 60 )); then ok; else bad "$l: control: a call was failed and the view still came"; fi
  eq "$l: the first one fails: at most that answer is wrong" "$first" ''
  eq "$l: any one fails: at most that answer is wrong" "$many" ''
}

# ---- 1. ship/demo lags main ---------------------------------------------------------------------------------------
r="$WORK/behind"
{ place "$r" in-progress && copy "$r" OLD && git -C "$r" branch ship/demo && copy "$r" MAIN; } > "$WORK/log" 2>&1 || bail "can't build $r: $(cat "$WORK/log")"
one_failure "ship/demo behind main, merge-base" "$r" git '(^| )merge-base ' '["which MAIN answer?","T1","4 days ago"]'

# ---- 2. A merged stage whose branch lingers -----------------------------------------------------------------------
r="$WORK/merged"
{ place "$r" merged ship/c-s2-demo && copy "$r" MAIN && on_branch "$r" ship/c-s2-demo empty STAGE; } > "$WORK/log" 2>&1 || bail "can't build $r: $(cat "$WORK/log")"
one_failure "a merged stage, jq on the status file" "$r" jq 'status/demo\.json' '["which MAIN answer?","T1","10 days ago"]'

# ---- 3. The caller's variables ------------------------------------------------------------------------------------
r="$WORK/env"
{ place "$r" in-progress && copy "$r" MAIN && on_branch "$r" ship/demo main SHIP && on_branch "$r" ship/decoy main DECOY; } > "$WORK/log" 2>&1 \
  || bail "can't build $r: $(cat "$WORK/log")"
printf '%s\n' '### D-0: which new answer?  [blocks: T6]  [reversible: yes]' \
  '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
  '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
  '**Recommendation:** A because it is cheaper. Confidence: high.' \
  '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
  '**Timeline impact:** none.' > "$WORK/brief.md"
theirs() { env _vj_slug=demo _vj_branch=ship/decoy _vj_else="$1" "${@:2}"; }  # theirs <_vj_else> <command...>
cd "$r" || bail "no $r"
run "$CORE/bin/kit-status" demo --line; plain=$out; code "control: --line" 0
run theirs 0 "$CORE/bin/kit-status" decision list demo
code "the caller's variables, decision list: exit 0" 0
has "the caller's variables, decision list: the ship branch's copy" 'which SHIP answer'; hasnt "the caller's variables, decision list: no other copy" 'MAIN|DECOY'
run theirs 0 "$CORE/bin/kit-status" demo --line
code "the caller's variables, --line: exit 0" 0; eq "the caller's variables, --line: the same line" "$out" "$plain"
run theirs 0 "$CORE/bin/kit-status" demo --json
code "the caller's variables, --json: exit 0" 0
eq "the caller's variables, --json: the ship branch's copy" "$(jq -c "$FACTS" <<<"$out" 2>&1)" '["which SHIP answer?","T2","8 days ago"]'
# "Not elsewhere" believed would fork the log: main's older copy would take the entry.
was=$(cat "$DS/demo/decisions.md")
run theirs 1 "$CORE/bin/kit-status" decision add demo --file "$WORK/brief.md" --by tester
code "the caller's variables, decision add: exit 2" 2; has "the caller's variables, decision add: says where the log is" 'ship/demo has the live decisions.md'
eq "the caller's variables, decision add: writes nothing" "$(cat "$DS/demo/decisions.md")" "$was"

# ---- 4. Whose marker counts ---------------------------------------------------------------------------------------
printf '%s\n' 'set -uo pipefail' 'CORE_HOME=$1' '. "$1/lib/adapter.sh"; . "$1/lib/common.sh"; ka_load' 'kc_find_root "$2"' > "$WORK/find.sh"
# root_of <label> <dir> <exit> <root>: the function, and the command that prints its answer
root_of() {
  local said
  said=$(bash "$WORK/find.sh" "$CORE" "$2" 2>&1); rc=$?; out=$said
  code "$1: kc_find_root: exit $3" "$3"; eq "$1: kc_find_root: the root" "$said" "$4"
  said=$(cd "$2" && "$CORE/bin/kit-info" root 2>/dev/null); rc=$?; out=$said
  if (( $3 == 0 )); then code "$1: kit-info root: exit 0" 0; else code "$1: kit-info root: exit 2" 2; fi
  eq "$1: kit-info root: the root" "$said" "$4"
}
for t in main none tree both; do  # who has the marker: the main checkout, neither, the linked worktree, both
  r="$WORK/mark-$t"
  # Never committed, so a worktree doesn't get it from git.
  { new_git "$r" && git -C "$r" worktree add -q -b task/T1 "$r-wt" && mkdir -p "$r/.kit" "$r-wt/.kit" "$r/sub" "$r-wt/sub"; } > "$WORK/log" 2>&1 \
    || bail "can't build $r: $(cat "$WORK/log")"
  case $t in main|both) printf 'BASE_BRANCH=main\n' > "$r/.kit/mock.conf" ;; esac
  case $t in tree|both) printf 'BASE_BRANCH=main\n' > "$r-wt/.kit/mock.conf" ;; esac
done
root_of "only main has the marker, asked in the worktree" "$WORK/mark-main-wt" 0 "$WORK/mark-main-wt"
root_of "only main has the marker, asked below the worktree's root" "$WORK/mark-main-wt/sub" 0 "$WORK/mark-main-wt"
root_of "only main has the marker, asked in main" "$WORK/mark-main/sub" 0 "$WORK/mark-main"
root_of "no marker, asked in the worktree" "$WORK/mark-none-wt" 1 ''
root_of "no marker, asked in main" "$WORK/mark-none" 1 ''
root_of "only the worktree has the marker, asked there" "$WORK/mark-tree-wt" 0 "$WORK/mark-tree-wt"
root_of "only the worktree has the marker, asked in main" "$WORK/mark-tree" 1 ''
root_of "both have the marker, asked in the worktree" "$WORK/mark-both-wt" 0 "$WORK/mark-both-wt"
finish
