#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and jq programs
# core-0-10-0-owner T1 (R12, R13, R17, R19; D-4 A, D-5 A): which branch holds a spec. On scratch places for both mocks
# (mocks/web, one repo with prefix ship/; mocks/workspace with CHECK_WORKSPACE_REPOS=on, repos src/pkga, src/pkgb and
# src/pkgc with prefix feature/), the spec demo and its stage branch <prefix>c-s2-demo. The owner record is written into
# the status file by this test, in design.md's shape, and always last: a later writer of the record can't replace it.
# Red before T1:
# - R12, web: requirements, design, tasks, plan and decisions only on the owner's branch are seen by `demo`, --json,
#   --line, the bare screen, estimate, decision list and show, and --check. Both mocks: the review and evidence paths,
#   the last activity (in a workspace the newest of all its repos, R19) and --check follow the record with no run file.
# - R12, D-5: on main, decision add and answer refuse, name the stage branch and write nothing, when it holds decisions.md.
# - R13: handoff gives the stage branch, with its evidence, from the record and from a run file alone, in each repo that
#   has it and no other; the record wins over a run file and over an existing <prefix>demo; at phase merged too.
# Green before and after:
# - D-5: a stage branch with no decisions.md, or already in HEAD, stops neither command; nor does a workspace's, whose
#   log is one file. <prefix>demo keeps 0.9.1's guard, decisions.md or not.
# - from phase merged on, a stage branch that lingers changes no file that is read, nor what decision add does.
# - D-4: a run file and no record changes nothing but --check and handoff. A record whose branch is gone changes nothing.
# - R17: with no record and no run file, each output is 0.9.1's, held below (SHOW_GOLD=1 prints what this run computes).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset EVIDENCE_DOCUMENTED REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX HANDOFF_TEMPLATE REVIEW_UNIT KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
# The status is written on SETUP, the work is committed after it and read on NOW, so "last activity" tells the two apart.
SETUP=2026-11-10T09:00:00Z NOW=2026-11-20T09:00:00Z EARLY=2026-11-17T09:00:00Z LATE=2026-11-19T09:00:00Z
export KIT_STATUS_NOW=$NOW GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP

# ---- Kits and places ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <line>...: a copy of a mock's kit with the lines added (the last line of a key wins)
  local d="$WORK/kits/$1" m=$1; shift
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
printf '%s\n' 'step: Send {{SHIP}} in {{REPO}} onto {{BASE}}' 'wsctl review create --repo {{REPO}} --branch {{SHIP}} --onto {{BASE}}' \
  '{{?EVIDENCE}}wsctl review attach {{EVIDENCE_Q}}' > "$WORK/ws-handoff.txt"
WEB_KIT=$(mkkit web 'HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt') || exit 2
WS_KIT=$(mkkit workspace CHECK_WORKSPACE_REPOS=on "HANDOFF_TEMPLATE=$WORK/ws-handoff.txt") || exit 2

M="" ROOT="" KA="" PREFIX="" SPECS="" RT1="" RT2="" S="" B="" NCOMMIT=0
declare -a REPOS=()
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
ks() {  # ks <args...>: kit-status in $ROOT; stdout and stderr in $out, the exit in $rc
  out=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (%s)\n%s\nexit %s\n' "$*" "$ROOT" "$out" "$rc"; fi
  return 0
}
st() {  # st <args...>: a kit-status write the setup needs, on SETUP's date
  local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $* in $ROOT: $o"
}
place() {  # place <mock> <name>: a fresh place, with no spec yet
  local r
  M=$1; ROOT="$WORK/$2/$1"
  if [[ "$M" == web ]]; then
    KA=$WEB_KIT PREFIX=ship/ SPECS=docs/specs
    new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"; git -C "$ROOT" add .kit; git -C "$ROOT" commit -qm kit
    REPOS=("$ROOT"); RT1=$ROOT RT2=$ROOT
  else
    KA=$WS_KIT PREFIX=feature/ SPECS=specs
    mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb" "$ROOT/src/pkgc")
    for r in "${REPOS[@]}"; do new_git "$r"; done
    RT1=$ROOT/src/pkga RT2=$ROOT/src/pkgc
  fi
  S="${PREFIX}c-s2-demo" B="${PREFIX}demo"
}
brief() {  # brief <question> <blocks>: a complete decision brief in $WORK/brief.md
  printf '%s\n' "### D-0: $1  [blocks: $2]  [reversible: yes]" \
    '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
    '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
    '**Recommendation:** A because it is cheaper. Confidence: high.' \
    '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
    '**Timeline impact:** none.' > "$WORK/brief.md"
}
spec_files() {  # spec_files: demo's files in the checkout, T1 ticked, with D-1 open; init'ed and synced
  local d="$ROOT/$SPECS/demo" p1=lib/reader.sh p2=lib/writer.sh
  [[ "$M" == web ]] || p1=src/pkga/lib/reader.sh p2=src/pkgc/lib/writer.sh
  mkdir -p "$d"
  printf '# Demo reader\n\nSynthetic.\n' > "$d/requirements.md"; printf '# Design\n\nSynthetic.\n' > "$d/design.md"
  printf '%s\n' '# Tasks' '' '- [x] T1 read the synthetic input' '- [ ] T2 write the synthetic output' > "$d/tasks.md"
  printf '%s\n' '# Plan' '' '### T1: the synthetic reader' "- owns: \`$p1\`" '' '### T2: the synthetic writer' "- owns: \`$p2\`" '' \
    '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | S | T1 | - | write the synthetic output |' > "$d/plan.md"
  st init demo --title 'Demo reader'; st sync demo
  brief 'Which synthetic reader comes first?' merge; st decision add demo --file "$WORK/brief.md" --by test-writer
}
commit_spec() {  # commit_spec <subject>: the specs, on the web checkout's branch; a workspace's are outside every repo
  [[ "$M" == web ]] || return 0
  git -C "$ROOT" add docs || setup_bad "add docs"
  git -C "$ROOT" commit -qm "$1" || setup_bad "commit '$1'"
}
go() { git -C "$1" checkout -q "$2" || setup_bad "checkout $2 in $1"; }
commit_on() {  # commit_on <repo> <branch> <subject> <date>: a commit on <branch>, cut from main when it doesn't exist
  local r=$1 b=$2; NCOMMIT=$((NCOMMIT + 1))
  git -C "$r" rev-parse --verify -q "refs/heads/$b" >/dev/null || git -C "$r" branch "$b" main || setup_bad "branch $b in $r"
  go "$r" "$b"
  mkdir -p "$r/lib"; printf 'work %s\n' "$NCOMMIT" > "$r/lib/work-$NCOMMIT.sh"; git -C "$r" add lib
  GIT_AUTHOR_DATE=$4 GIT_COMMITTER_DATE=$4 git -C "$r" commit -qm "$3" || setup_bad "commit '$3' on $b in $r"
  go "$r" main
}
work_on() {  # work_on <branch>: both tasks' commits, each in its repo; the newest is T2's
  commit_on "$RT1" "$1" 'feat(T1): read the synthetic input' "$EARLY"
  commit_on "$RT2" "$1" 'feat(T2): write the synthetic output' "$LATE"
}
both_done() { st set demo task T1 'done'; st set demo task T2 'done'; }
verdicts() {  # verdicts <branch>: an approving review and READY evidence at that branch's paths
  mkdir -p "$(dirname "$ROOT/.agent/review/$1.md")" "$(dirname "$ROOT/.agent/evidence/$1.md")"
  printf 'approve\n\nSynthetic review.\n' > "$ROOT/.agent/review/$1.md"
  printf 'READY\n\nSynthetic evidence.\n' > "$ROOT/.agent/evidence/$1.md"
}
sfile() { printf '%s\n' "$ROOT/.agent/status/demo.json"; }
edit_status() {  # edit_status <jq args...>: the status file through jq
  local f; f=$(sfile)
  jq "$@" "$f" > "$WORK/own.json" || setup_bad "edit the owner record"
  cp "$WORK/own.json" "$f" || setup_bad "write the owner record"
}
# demo's owner record. Its run has no file (this id is no runfile's), so no run's state can change what is printed.
own() {  # own <mode> <branch>
  edit_status --arg m "$1" --arg b "$2" '.owner = ({mode: $m} + (if $m == "attended" then {} else {run: "20261113T200000Z"} end)
    + (if $m == "moab" then {campaign: "c", stage: "S2"} else {} end) + {branch: $b, since: "2026-11-13T20:00:00Z"})'
}
disown_() { edit_status 'del(.owner)'; }
runfile() {  # runfile <id> <created> <ship>: a finished run that names demo, as hawthorne init writes it
  mkdir -p "$ROOT/.agent/hawthorne"
  jq -n --arg id "$1" --arg at "$2" --arg b "$3" '{schema: 1, id: $id, created: $at, base: "main", base_sha: null, refs_sha: null,
    approved: null, campaign: null, budget_seconds: 28800, used_seconds: 60, retries: 2, specs: [{slug: "demo", title: "Demo reader",
    ship: $b, from: null, scoped: false, finished: false, verify_line: null, evidence: null, level: null, change_report: null,
    partial: false}], tasks: [], decisions: [], stop_reason: "stopped", finished_at: $at, restarts: 0, log: []}' \
    > "$ROOT/.agent/hawthorne/run-$1.json" || setup_bad "write run-$1.json"
}
lit() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }  # lit <label> <text>
nolit() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
json() {  # json <label> <jq program> <wanted>: a value of `kit-status demo --json`
  local got; got=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" demo --json 2>/dev/null | jq -c "$2" 2>&1)
  eq "$1" "$got" "$3"
}
reads() {  # reads: what demo's files give, each command's output and exit, the owner's own key left out
  local c
  printf 'json: '; (cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" demo --json 2>&1) | jq -cS 'del(.owner)' 2>&1
  for c in 'decision list demo' 'decision show demo D-1'; do
    # shellcheck disable=SC2086  # $c is the command's words
    ks $c; printf '%s (exit %s):\n%s\n' "$c" "$rc" "$out"
  done
}
same() { if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3")); bad "$1"; fi; }
log_now() { cat "$ROOT/$SPECS/demo/decisions.md" 2>/dev/null || echo 'no decisions.md'; }
refused() {  # refused <label> <args...>: exit 2, $S named as the branch to switch to, the log and the status as they were
  local l=$1 log0 st0; shift
  log0=$(log_now); st0=$(cat "$(sfile)")
  ks "$@"
  code "$l: exit 2" 2
  lit "$l: the message names $S" "git switch $S"
  same "$l: main's log is unchanged" "$log0" "$(log_now)"
  same "$l: the status file is unchanged" "$st0" "$(cat "$(sfile)")"
}
printf 'A, the first one.\n' > "$WORK/answer.md"
ans() { printf '%s\n' decision answer demo "$1" --status decided --answer-file "$WORK/answer.md"; }
declare -a ANS1=() ADD=(decision add demo --file "$WORK/brief.md" --by test-writer)
mapfile -t ANS1 < <(ans D-1)

# ================================================================================================================
# R12, web: the spec's files are only on the stage branch
# ================================================================================================================
place web files
git -C "$ROOT" checkout -q -b "$S" || setup_bad "checkout -b $S"
spec_files; commit_spec 'docs(demo): spec, plan and D-1'; go "$ROOT" main
work_on "$S"; both_done; verdicts "$S"; st mark demo phase verified; own moab "$S"
[[ ! -e "$ROOT/$SPECS/demo" ]] || setup_bad "demo's files are still in main's checkout"
L="web R12 (files only on $S)"
ks demo
code "$L: demo exits 0" 0
has "$L: demo lists D-1" '^  D-1  open  '
has "$L: demo's review is $S's" "^  review: \.agent/review/$S\.md: approve"
has "$L: demo's evidence is $S's" "^  evidence: \.agent/evidence/$S\.md: READY"
has "$L: demo's last activity is $S's" 'Last activity: yesterday$'
json "$L: --json has the four files" '.files' '{"requirements":true,"design":true,"tasks":true,"plan":true}'
json "$L: --json has the open decision" '.open_decisions | map(.id)' '["D-1"]'
json "$L: --json has tasks.md's tick" '.tasks | map([.id, .ticked, .has_box])' '[["T1",true,true],["T2",false,true]]'
ks demo --line; lit "$L: --line counts the decision" '1 decision waiting on you'
ks; lit "$L: the bare screen names the decision" 'waiting on you: D-1'
ks decision list demo; lit "$L: decision list has D-1" 'Which synthetic reader comes first?'
ks decision list --all --json; eq "$L: decision list --all has it once" "$(jq -c 'map([.spec, .id])' <<<"$out" 2>&1)" '[["demo","D-1"]]'
ks decision show demo D-1; code "$L: decision show finds D-1" 0
ks estimate demo; code "$L: estimate finds the spec" 0
ks --check demo
code "$L: --check demo exits 0" 0
hasnt "$L: --check demo finds no mismatch" '^MISMATCH'
ks --check; code "$L: --check exits 0" 0

brief 'Which synthetic writer comes first?' merge
refused "web D-5 (the log only on $S), add" "${ADD[@]}"
refused "web D-5 (the log only on $S), answer" "${ANS1[@]}"
if [[ ! -e "$ROOT/$SPECS/demo" ]]; then ok; else out=$(find "$ROOT/$SPECS/demo"); bad "web D-5: add made no second log on main"; fi

# The checkout on the stage branch itself: nothing to refuse. A log that add did make on main would stop the checkout.
rm -rf "${ROOT:?}/$SPECS/demo"
go "$ROOT" "$S"
ks "${ADD[@]}"; code "web D-5 (on $S): add goes through" 0
ks "${ANS1[@]}"; code "web D-5 (on $S): answer goes through" 0
out=$(log_now); has "web D-5 (on $S): D-2 is in its log" '^### D-2: Which synthetic writer'

# ================================================================================================================
# D-5, web: main has a copy of the log too
# ================================================================================================================
place web log
spec_files; commit_spec 'docs(demo): spec, plan and D-1'
work_on "$S"; both_done; own moab "$S"
brief 'Which synthetic writer comes first?' merge
refused "web D-5 (both have the log), add" "${ADD[@]}"
refused "web D-5 (both have the log), answer" "${ANS1[@]}"
out=$(git -C "$ROOT" status --porcelain -- docs); eq "web D-5: main's checkout is clean" "$out" ''

# Only a run file names the branch (D-4): main's log is still main's to write.
git -C "$ROOT" checkout -q -- docs; disown_; runfile 20261112T200000Z 2026-11-12T20:00:00Z "$S"
ks "${ADD[@]}"; code "web D-4 (a run file, no record): add goes through on main" 0
ks "${ANS1[@]}"; code "web D-4 (a run file, no record): answer goes through on main" 0
rm -rf "$ROOT/.agent/hawthorne"

# The stage branch is in HEAD.
git -C "$ROOT" checkout -q -- docs; own moab "$S"
git -C "$ROOT" merge -q --no-ff -m "Merge $S" "$S" || setup_bad "merge $S"
ks "${ADD[@]}"; code "web D-5 ($S is in HEAD): add goes through" 0
ks "${ANS1[@]}"; code "web D-5 ($S is in HEAD): answer goes through" 0

# The stage branch exists but holds no decisions.md: main's copy is the only one (tests/test-moab.sh answers there).
place web nolog
work_on "$S"; spec_files; commit_spec 'docs(demo): spec, plan and D-1'; own moab "$S"
ks decision list demo; lit "web D-5 ($S has no log): decision list reads main's" 'Which synthetic reader comes first?'
brief 'Which synthetic writer comes first?' merge
ks "${ADD[@]}"; code "web D-5 ($S has no log): add goes through" 0
ks "${ANS1[@]}"; code "web D-5 ($S has no log): answer goes through" 0
out=$(log_now); has "web D-5 ($S has no log): both are in main's" '^### D-2: Which synthetic writer'
has "web D-5 ($S has no log): the answer is in main's" '^\*\*Answer \(user\):\*\* A, the first one\.'

# <prefix>demo keeps 0.9.1's guard, with no condition on decisions.md.
place web plain
git -C "$ROOT" branch "$B" main; spec_files; commit_spec 'docs(demo): spec, plan and D-1'; work_on "$B"
brief 'Which synthetic writer comes first?' merge
for who in none attended; do
  [[ "$who" == none ]] || own attended "$B"
  for c in add answer; do
    if [[ "$c" == add ]]; then ks "${ADD[@]}"; else ks "${ANS1[@]}"; fi
    code "web R16 ($B, record: $who): $c refuses, as 0.9.1" 2
    eq "web R16 ($B, record: $who): $c's message is 0.9.1's" "$out" \
      "kit-status: $B has the live decisions.md, and this checkout is on main. Switch first: git switch $B"
  done
done

for MOCK in web workspace; do
  # ==============================================================================================================
  # R12, R19: the record alone (no run file, no <prefix>demo) gives the paths, the last activity and --check's branch
  # ==============================================================================================================
  place "$MOCK" record
  spec_files; commit_spec 'docs(demo): spec, plan and D-1'
  work_on "$S"; both_done; verdicts "$S"; st mark demo phase verified; own moab "$S"
  L="$M R12 (the record names $S)"
  json "$L: the review path" '.review | [.path, .first]' "[\".agent/review/$S.md\",\"approve\"]"
  json "$L: the evidence path" '.evidence | [.path, .first]' "[\".agent/evidence/$S.md\",\"READY\"]"
  json "$L: the last activity is the newest commit in any repo" '.last_activity' '"yesterday"'
  ks --check demo
  code "$L: --check demo exits 0" 0
  hasnt "$L: --check demo finds no mismatch" '^MISMATCH'
  nolit "$L: --check doesn't look for $B" "$B "
  if [[ "$M" == workspace ]]; then
    # One log on disk, whatever branches the repos have: there is nothing to fork.
    brief 'Which synthetic writer comes first?' merge
    ks "${ADD[@]}"; code "$L: add goes through" 0
    ks "${ANS1[@]}"; code "$L: answer goes through" 0
    out=$(log_now); has "$L: both are in the one log" '^### D-2: Which synthetic writer'
  fi

  # --check's messages name the recorded branch, and the record wins over a newer run file.
  commit_on "$RT2" "${PREFIX}c-s1-demo" 'chore: an earlier stage' "$EARLY"
  runfile 20261118T200000Z 2026-11-18T20:00:00Z "${PREFIX}c-s1-demo"
  ks --check demo
  code "$L, a newer run names another branch: --check demo exits 0" 0
  st mark demo merged; ks --check demo
  code "$L, merged: --check demo exits 1" 1
  lit "$L, merged: the message names $S" "marked merged, but $S has 2 commits that aren't on the base branch"

  # ==============================================================================================================
  # R13, R19: handoff
  # ==============================================================================================================
  place "$MOCK" handoff
  spec_files; commit_spec 'docs(demo): spec, plan and D-1'
  work_on "$S"; both_done; verdicts "$S"; st mark demo phase handoff; own hawthorne "$S"
  L="$M R13 (the record names $S)"
  ks handoff demo; HAND=$out
  code "$L: handoff exits 0" 0
  nolit "$L: no step names $B" "$B"
  if [[ "$M" == web ]]; then
    has "$L: the step sends $S" "^\*\*Step 1 — Send $S to the mock review queue\*\*"
    has "$L: its command too" "^mock-review submit --branch $S --base main "
    has "$L: $S's evidence is attached" "^mock-review attach --branch $S --file $ROOT/\.agent/evidence/$S\.md\$"
  else
    eq "$L: a group for each repo that has it, no other" "$(grep '^### ' <<<"$out")" $'### src/pkga\n### src/pkgc'
    for r in pkga pkgc; do has "$L: src/$r's command" "^wsctl review create --repo src/$r --branch $S --onto main\$"; done
    out=$HAND; has "$L: $S's evidence is attached" "^wsctl review attach $ROOT/\.agent/evidence/$S\.md\$"
  fi
  st mark demo merged
  ks handoff demo; same "$L, phase merged: the same steps" "$HAND" "$out"
  code "$L, phase merged: handoff exits 0" 0
  st mark demo phase handoff
  runfile 20261118T200000Z 2026-11-18T20:00:00Z "${PREFIX}c-s1-demo"
  commit_on "$RT2" "${PREFIX}c-s1-demo" 'chore: an earlier stage' "$EARLY"
  ks handoff demo; same "$L, a newer run names another branch: the same steps" "$HAND" "$out"
  rm -rf "$ROOT/.agent/hawthorne"

  # No record: the newest run file names the branch.
  disown_
  runfile 20261118T200000Z 2026-11-10T20:00:00Z "${PREFIX}c-s1-demo"
  runfile 20261112T200000Z 2026-11-12T20:00:00Z "$S"
  L="$M R13 (only a run file names $S)"
  ks handoff demo
  code "$L: handoff exits 0" 0
  lit "$L: a step names $S" "$S"
  same "$L: the same steps as from the record" "$HAND" "$out"

  # <prefix>demo exists as well: a run file doesn't displace it, a record does.
  commit_on "$RT1" "$B" 'chore: attended work' "$EARLY"
  ks handoff demo
  code "$M R13 ($B exists, a run names $S): handoff exits 0" 0
  lit "$M R13 ($B exists, a run names $S): the steps are for $B" "$B"
  nolit "$M R13 ($B exists, a run names $S): not for $S" "$S"
  own hawthorne "$S"
  ks handoff demo; same "$M R13 ($B exists, the record names $S): the steps are $S's" "$HAND" "$out"

  # Neither exists.
  rm -rf "$ROOT/.agent/hawthorne"; own hawthorne "${PREFIX}c-s7-demo"
  for r in "${REPOS[@]}"; do git -C "$r" branch -qD "$B" 2>/dev/null; done
  ks handoff demo
  code "$M R13 (the recorded branch is gone, no $B): handoff exits 1" 1
  lit "$M R13 (the recorded branch is gone): the message names $B" "$B"
  hasnt "$M R13 (the recorded branch is gone): no steps" '^\*\*Step '

  # ==============================================================================================================
  # A stage branch that lingers after a squash merge; a recorded branch that is gone; a run file and no record
  # ==============================================================================================================
  place "$MOCK" linger
  spec_files; commit_spec 'docs(demo): spec, plan and D-1'
  if [[ "$M" == web ]]; then
    # The branch's log has an entry main's copy doesn't, so reading the wrong one shows.
    git -C "$ROOT" checkout -q -b "$S" || setup_bad "checkout -b $S"
    brief 'Which synthetic colour comes first?' merge; st decision add demo --file "$WORK/brief.md" --by test-writer
    commit_spec 'docs(demo): D-2 on the stage branch'; go "$ROOT" main; st sync demo
  fi
  work_on "$S"; both_done
  # Links, so the review's and evidence's paths don't depend on the branch: those follow the stage branch at any phase.
  mkdir -p "$ROOT/.agent/linked"; printf 'approve\n' > "$ROOT/.agent/linked/review.md"; printf 'READY\n' > "$ROOT/.agent/linked/evidence.md"
  st set demo link review .agent/linked/review.md; st set demo link evidence .agent/linked/evidence.md
  for ph in merged deployed closed; do
    st mark demo phase "$ph"; want=$(reads); own moab "$S"
    same "$M R17 (phase $ph, $S lingers): the files read are 0.9.1's" "$want" "$(reads)"
    disown_
  done
  if [[ "$M" == web ]]; then
    st mark demo phase merged; own moab "$S"; brief 'Which synthetic shape comes first?' merge
    ks "${ADD[@]}"; code "web R17 (phase merged, $S lingers): add goes through on main" 0
    git -C "$ROOT" checkout -q -- docs; disown_; st sync demo
  fi
  st mark demo phase review; want=$(reads)
  out=$want; nolit "$M: control: with no record, $S's log isn't read" 'synthetic colour'
  lit "$M: control: with no record, the last activity is the status file's" '"last_activity":"10 days ago"'
  own moab "$S"; out=$(reads)
  lit "$M R12 (phase review): $S's commits are the last activity" '"last_activity":"yesterday"'
  if [[ "$M" == web ]]; then lit "web R12 (phase review): $S's log is read, not main's" 'synthetic colour'; fi
  own moab "${PREFIX}c-s7-demo"
  same "$M R12 (the recorded branch is gone): reads as with no record" "$want" "$(reads)"
  own attended "$B"
  same "$M R12 (attended on $B, which doesn't exist): reads as with no record" "$want" "$(reads)"
  disown_
  declare -a bare=(); i=0
  for c in demo 'demo --line' '' --line 'decision list --all'; do
    # shellcheck disable=SC2086
    ks $c; bare+=("$out")
  done
  runfile 20261112T200000Z 2026-11-12T20:00:00Z "$S"
  same "$M D-4 (a run file, no record): the files read are 0.9.1's" "$want" "$(reads)"
  for c in demo 'demo --line' '' --line 'decision list --all'; do
    # shellcheck disable=SC2086
    ks $c; same "$M D-4 (a run file, no record): kit-status $c is 0.9.1's" "${bare[i]}" "$out"; i=$((i + 1))
  done
done

# ================================================================================================================
# R17: no record and no run file. The text below is 0.9.1's.
# ================================================================================================================
# A section is "@@ <mock, or both> <branch, or any> <command>", up to the next: branch none (the spec on main), plain
# (the work and, on web, the spec's files on <prefix>demo). @ROOT@ is the place's path and <P> the mock's branch prefix.
# JSON is one sorted line.
cat > "$WORK/gold.txt" <<'GOLD'
@@ both none demo
demo — Demo reader
Phase: spec drafting    Progress: 1/2 tasks    Last activity: 10 days ago
Next: you — /decide demo (1 open, first D-1)

Tasks, in DAG order:
  done     T1  S  read the synthetic input  [ticked in tasks.md]
  pending  T2  S  write the synthetic output  after T1
Critical path: T2 (1 point left)

Milestones:
  none set
  forecast basis: no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3

Decisions:
  D-1  open  [blocks: merge]  Which synthetic reader comes first?

Files:
  review: .agent/review/<P>demo.md (not written yet)
  evidence: .agent/evidence/<P>demo.md (not written yet)
exit 0
@@ both plain demo
demo — Demo reader
Phase: verified    Progress: 2/2 tasks    Last activity: yesterday
Next: you — /decide demo (1 open, first D-1)

Tasks, in DAG order:
  done     T1  S  read the synthetic input
  done     T2  S  write the synthetic output  after T1

Milestones:
  none set
  forecast basis: no forecast: only 2 tasks finished over 1 days in the last 28 days; it takes 5 over 3

Decisions:
  D-1  open  [blocks: merge]  Which synthetic reader comes first?

Files:
  review: .agent/review/<P>demo.md: approve, 0 confirmed
  evidence: .agent/evidence/<P>demo.md: READY
exit 0
@@ both none demo --json
{"active":true,"counts":{"blocked":0,"done":1,"external":1,"in_progress":0,"pending":1,"total":2,"unmatched_ticked":0},"created":"2026-11-10T09:00:00Z","critical":{"len":1,"path":["T2"]},"decisions":[{"blocks":["merge"],"blocks_text":["merge"],"decided":null,"id":"D-1","num":1,"question":"Which synthetic reader comes first?","raised":"2026-11-10","rank":7,"reversible":"yes","status":"open"}],"deployed":{},"evidence":{"first":"","path":".agent/evidence/<P>demo.md"},"files":{"design":true,"plan":true,"requirements":true,"tasks":true},"history":[{"at":"2026-11-10T09:00:00Z","by":"init","to":"drafting","what":"phase"}],"last_activity":"10 days ago","links":{"decisions_open":["D-1"],"evidence":null,"review":null},"metrics_rows":0,"milestones":[],"next":{"action":"/decide demo (1 open, first D-1)","owner":"you","plain":"Waiting on 1 decision from me."},"next_milestone":null,"open_decisions":[{"blocks":["merge"],"blocks_text":["merge"],"decided":null,"id":"D-1","num":1,"question":"Which synthetic reader comes first?","raised":"2026-11-10","rank":7,"reversible":"yes","status":"open"}],"phase":"drafting","ready":["T2"],"review":{"confirmed":0,"first":"","path":".agent/review/<P>demo.md"},"schema":1,"slug":"demo","stages":[],"tasks":[{"branch":null,"deps":[],"eff":"done","external":true,"finished":null,"goal":"read the synthetic input","has_box":true,"id":"T1","milestones":[],"owner":null,"reason":null,"size":"S","started":null,"status":"pending","ticked":true,"waiting":[]},{"branch":null,"deps":["T1"],"eff":"pending","external":false,"finished":null,"goal":"write the synthetic output","has_box":true,"id":"T2","milestones":[],"owner":null,"reason":null,"size":"S","started":null,"status":"pending","ticked":false,"waiting":[]}],"throughput":{"days":0,"note":"no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3","ok":false,"tasks":0},"title":"Demo reader","updated":"2026-11-10T09:00:00Z"}
exit 0
@@ both plain demo --json
{"active":true,"counts":{"blocked":0,"done":2,"external":0,"in_progress":0,"pending":0,"total":2,"unmatched_ticked":0},"created":"2026-11-10T09:00:00Z","critical":{"len":0,"path":[]},"decisions":[{"blocks":["merge"],"blocks_text":["merge"],"decided":null,"id":"D-1","num":1,"question":"Which synthetic reader comes first?","raised":"2026-11-10","rank":7,"reversible":"yes","status":"open"}],"deployed":{},"evidence":{"first":"READY","path":".agent/evidence/<P>demo.md"},"files":{"design":true,"plan":true,"requirements":true,"tasks":true},"history":[{"at":"2026-11-10T09:00:00Z","by":"init","to":"drafting","what":"phase"},{"action":"done","at":"2026-11-10T09:00:00Z","by":"set","id":"T1","what":"task"},{"action":"done","at":"2026-11-10T09:00:00Z","by":"set","id":"T2","what":"task"},{"at":"2026-11-10T09:00:00Z","by":"mark","correction":true,"to":"verified","what":"phase"}],"last_activity":"yesterday","links":{"decisions_open":["D-1"],"evidence":null,"review":null},"metrics_rows":0,"milestones":[],"next":{"action":"/decide demo (1 open, first D-1)","owner":"you","plain":"Waiting on 1 decision from me."},"next_milestone":null,"open_decisions":[{"blocks":["merge"],"blocks_text":["merge"],"decided":null,"id":"D-1","num":1,"question":"Which synthetic reader comes first?","raised":"2026-11-10","rank":7,"reversible":"yes","status":"open"}],"phase":"verified","ready":[],"review":{"confirmed":0,"first":"approve","path":".agent/review/<P>demo.md"},"schema":1,"slug":"demo","stages":[],"tasks":[{"branch":null,"deps":[],"eff":"done","external":false,"finished":"2026-11-10T09:00:00Z","goal":"read the synthetic input","has_box":true,"id":"T1","milestones":[],"owner":null,"reason":null,"size":"S","started":"2026-11-10T09:00:00Z","status":"done","ticked":true,"waiting":[]},{"branch":null,"deps":["T1"],"eff":"done","external":false,"finished":"2026-11-10T09:00:00Z","goal":"write the synthetic output","has_box":true,"id":"T2","milestones":[],"owner":null,"reason":null,"size":"S","started":"2026-11-10T09:00:00Z","status":"done","ticked":false,"waiting":[]}],"throughput":{"days":1,"note":"no forecast: only 2 tasks finished over 1 days in the last 28 days; it takes 5 over 3","ok":false,"tasks":2},"title":"Demo reader","updated":"2026-11-10T09:00:00Z"}
exit 0
@@ both none demo --line
demo: spec drafting · 1/2 tasks · 1 decision waiting on you · next: you — /decide demo (1 open, first D-1)
exit 0
@@ both plain demo --line
demo: verified · 2/2 tasks · 1 decision waiting on you · next: you — /decide demo (1 open, first D-1)
exit 0
@@ web none (bare)
web · main
1 active spec · 1 decision waiting on you

demo  spec drafting  [#####-----] 1/2 tasks  last activity 10 days ago
  decisions: 1 open, waiting on you: D-1
  next: you — /decide demo (1 open, first D-1)

Forecast basis: no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3
exit 0
@@ web plain (bare)
web · main
1 active spec · 1 decision waiting on you

demo  verified  [##########] 2/2 tasks  last activity yesterday
  decisions: 1 open, waiting on you: D-1
  next: you — /decide demo (1 open, first D-1)

Forecast basis: no forecast: only 2 tasks finished over 1 days in the last 28 days; it takes 5 over 3
exit 0
@@ workspace none (bare)
workspace · workspace
1 active spec · 1 decision waiting on you

demo  spec drafting  [#####-----] 1/2 tasks  last activity 10 days ago
  decisions: 1 open, waiting on you: D-1
  next: you — /decide demo (1 open, first D-1)

Forecast basis: no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3
exit 0
@@ workspace plain (bare)
workspace · workspace
1 active spec · 1 decision waiting on you

demo  verified  [##########] 2/2 tasks  last activity yesterday
  decisions: 1 open, waiting on you: D-1
  next: you — /decide demo (1 open, first D-1)

Forecast basis: no forecast: only 2 tasks finished over 1 days in the last 28 days; it takes 5 over 3
exit 0
@@ both any --line
kit-status: 1 active spec · 1 decision waiting on you · demo next: you — /decide demo (1 open, first D-1)
exit 0
@@ web none --check demo
note      demo: T1 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline
note      repo: no passing mock-verify run in this checkout yet
CHECK: 0 mismatches, 2 notes (1 spec)
exit 0
@@ web none --check
note      demo: T1 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline
note      repo: no passing mock-verify run in this checkout yet
CHECK: 0 mismatches, 2 notes (1 spec)
exit 0
@@ web plain --check demo
note      demo: done but unticked in tasks.md: T2 (normal for pipeline tasks: only Kiro ticks boxes)
note      repo: no passing mock-verify run in this checkout yet
CHECK: 0 mismatches, 2 notes (1 spec)
exit 0
@@ web plain --check
note      demo: done but unticked in tasks.md: T2 (normal for pipeline tasks: only Kiro ticks boxes)
note      repo: no passing mock-verify run in this checkout yet
CHECK: 0 mismatches, 2 notes (1 spec)
exit 0
@@ workspace none --check demo
note      demo: T1 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline
CHECK: 0 mismatches, 1 note (1 spec)
exit 0
@@ workspace none --check
note      demo: T1 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline
CHECK: 0 mismatches, 1 note (1 spec)
exit 0
@@ workspace plain --check demo
note      demo: done but unticked in tasks.md: T2 (normal for pipeline tasks: only Kiro ticks boxes)
CHECK: 0 mismatches, 1 note (1 spec)
exit 0
@@ workspace plain --check
note      demo: done but unticked in tasks.md: T2 (normal for pipeline tasks: only Kiro ticks boxes)
CHECK: 0 mismatches, 1 note (1 spec)
exit 0
@@ both any decision list demo
demo D-1  open  [blocks: merge]  [reversible: yes]  Which synthetic reader comes first?
exit 0
@@ both any decision show demo D-1
### D-1: Which synthetic reader comes first?  [blocks: merge]  [reversible: yes]
**Status:** open · **Raised:** 2026-11-10 by test-writer
**Why it matters now:** a synthetic fixture needs an answer.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. the first option — cheap, nothing ruled out
  B. the second option — dearer, nothing ruled out
**Recommendation:** A because it is cheaper. Confidence: high.
  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.
**Timeline impact:** none.
exit 0
@@ web none handoff demo
kit-status: <P>demo doesn't exist here, so there is nothing to hand off yet
exit 1
@@ workspace none handoff demo
kit-status: <P>demo is in none of the workspace's repos, so there is nothing to hand off yet
exit 1
@@ web plain handoff demo

---

**Step 1 — Send <P>demo to the mock review queue**
The mock review system has no remote branches: it reads the ship branch from this checkout.
```bash
mock-review submit --branch <P>demo --base main --title "Demo reader"
```

---

**Step 2 — Open the PR in the mock review queue**
```bash
mock-review attach --branch <P>demo --file @ROOT@/.agent/evidence/<P>demo.md
```

---
exit 0
@@ workspace plain handoff demo
### src/pkga

---

**Step 1 — Go to src/pkga**
```bash
cd @ROOT@/src/pkga
```

---

**Step 2 — Send <P>demo in src/pkga onto main**
```bash
wsctl review create --repo src/pkga --branch <P>demo --onto main
wsctl review attach @ROOT@/.agent/evidence/<P>demo.md
```

---

### src/pkgc

---

**Step 3 — Go to src/pkgc**
```bash
cd @ROOT@/src/pkgc
```

---

**Step 4 — Send <P>demo in src/pkgc onto main**
```bash
wsctl review create --repo src/pkgc --branch <P>demo --onto main
wsctl review attach @ROOT@/.agent/evidence/<P>demo.md
```

---

**Step 5 — Go back to the workspace root**
```bash
cd @ROOT@
```

---
exit 0
GOLD
gold() {  # gold <branch> <command words>: this run's output against the section
  local b=$1 c=$2 h want="" got k; h="@@ $M $b ${c:-(bare)}"
  # shellcheck disable=SC2086
  ks $c; got=${out//"$ROOT"/@ROOT@}; got=${got//"$PREFIX"/"<P>"}
  for k in "$M $b" "both $b" 'both any'; do
    want=$(H="@@ $k ${c:-(bare)}" awk '/^@@ / { on = ($0 == ENVIRON["H"]); next } on' "$WORK/gold.txt")
    [[ -z "$want" ]] || break
  done
  # A later release may add keys to the JSON: only the ones 0.9.1 has are compared.
  if [[ "$c" == 'demo --json' ]]; then
    if [[ "${SHOW_GOLD:-0}" == 1 ]]; then got=$(jq -cS . <<<"$got")
    else got=$(printf '%s\n%s\n' "${want%%$'\n'*}" "$got" | jq -cS -s '(.[0] // {} | keys) as $k | .[1] | with_entries(select(.key as $x | $k | index($x) != null))' 2>&1); fi
    json "R17 ($M, $b): --json has no owner" 'has("owner")' false
  fi
  got+=$'\n'"exit $rc"
  if [[ "${SHOW_GOLD:-0}" == 1 ]]; then printf '%s\n%s\n' "$h" "$got"; return 0; fi
  if [[ -n "$want" ]]; then ok; else out="no section: $h"; bad "R17: the expected text has the section"; fi
  same "R17 ($M, $b): kit-status ${c:-with no argument} prints 0.9.1's text" "$want" "$got"
}
for MOCK in web workspace; do
  for br in none plain; do
    place "$MOCK" "gold-$br"
    if [[ "$br" == plain && "$M" == web ]]; then git -C "$ROOT" checkout -q -b "$B" || setup_bad "checkout -b $B"; fi
    spec_files; commit_spec 'docs(demo): spec, plan and D-1'
    if [[ "$br" == plain ]]; then
      for r in "${REPOS[@]}"; do go "$r" main; done
      work_on "$B"; both_done; verdicts "$B"; st mark demo phase verified
    fi
    for c in demo 'demo --json' 'demo --line' '' --line '--check demo' --check 'decision list demo' 'decision show demo D-1' 'handoff demo'; do
      gold "$br" "$c"
    done
  done
done

finish
