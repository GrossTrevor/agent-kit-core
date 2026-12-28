#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and jq programs
# core-0-10-0-owner T2 (R9, R10, R11 [PROPERTY], R19; D-2 A, D-6 A): a mode that takes a spec another mode has is refused
# exactly when that would lose work. On scratch places for both mocks (mocks/web, one repo with prefix ship/;
# mocks/workspace, repos src/pkga, src/pkgb and src/pkgc with prefix feature/). The record itself is in
# test-owner-record-0-10-0.sh.
#
# The internal entry, for `hawthorne init` (T3). Both forms take the same arguments, every one always present, "" for none:
#   KIT_STATUS_FROM_HAWTHORNE=1 kit-status _owner check|claim <mode> <run id> <campaign> <stage> (<slug> <ship> <from>)...
#   <mode>   hawthorne (campaign and stage "") or moab (both needed). <run id> may be "" for check, not for claim.
#   <ship>   the spec's ship branch in this run, whether it exists or not; it goes in the record.
#   <from>   the branch a new ship branch is cut from, or "". In each repo by itself, the start is <ship> if it exists
#            there, else <from> if that does, else the base.
#   check    takes no lock and leaves no file. stdout: a line per reason, naming the spec, the task or run, and what
#            clears it; and for each in-progress task with no work in a worktree a line "note: ...", naming it. Exit 0
#            clear (notes or not), 1 a conflict in some spec, 2 it couldn't tell (the reason is on stdout), or wrong usage
#            (stderr). With both a conflict and a "couldn't tell", either 1 or 2: a caller refuses on anything but 0.
#   claim    checks again under the lock, then records every spec, or none. Exit 0: stdout has the notes and a line
#            "<slug>: ... <ship>" for each spec. Exit 2: refused or a write failed, every status file as it was, the reasons
#            on stderr.
# A spec with no record, or that <mode> has already, is clear without a look at git or a run file.
# `kit-status set <slug> task <id> start` makes the same check for attended, from <prefix><slug> or the base: exit 2 on a
# refusal, with the task not started either.
#
# Red before T2: every refusal below, through `set ... start`, `_owner check` and `_owner claim`; the takers and the notes
# of every neighbour that passes; the property. Its model is written here from requirements.md's R9 and design.md's
# tables, over facts about the scratch branches that this file states and first checks against git.
# PROP_N: the property's cases per mock (default 44); PROP_SEED: its seed. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
# A task started on STARTED; a commit made on OLD is another spec's, one on NEW is the task's.
SETUP=2026-11-10T09:00:00Z OLD=2026-11-12T09:00:00Z STARTED=2026-11-15T00:00:00Z NEW=2026-11-17T09:00:00Z NOW=2026-11-20T09:00:00Z
LATE=2026-11-18T09:00:00Z
export KIT_STATUS_NOW=$NOW GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
RUN=20261118T200000Z OTHER_RUN=20261119T200000Z NEXT_RUN=20261120T200000Z
DEAD_PID=99999999  # above the largest pid a kernel gives

M="" ROOT="" KA="" PREFIX="" SPECS="" B="" S="" WT="" RT1="" RT2="" H="" NCOMMIT=0
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
ks() {  # ks <args...>: kit-status in $ROOT; stdout and stderr in $out, the exit in $rc
  out=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (%s)\n%s\nexit %s\n' "$*" "$ROOT" "$out" "$rc"; fi
  return 0
}
owner_cmd() { local -x KIT_STATUS_FROM_HAWTHORNE=1; ks _owner "$@"; }  # owner_cmd <check|claim> <args...>
st() {  # st <args...>: a kit-status write the setup needs, on SETUP's date
  local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $* in $ROOT: $o"
}
template() {  # template <mock>: a place with the approved spec demo, all tasks pending; place copies it
  local r d
  ROOT="$WORK/template/$1"; KA="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ "$1" == web ]]; then
    SPECS=docs/specs; new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"
  else
    SPECS=specs; mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    for r in pkga pkgb pkgc; do new_git "$ROOT/src/$r"; done
  fi
  d="$ROOT/$SPECS/demo"; mkdir -p "$d"
  printf '# Demo reader\n\nSynthetic.\n' > "$d/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | S | - | - | write the synthetic output |' \
    '| T2.1 | S | - | - | write the synthetic title |' '| T3 | S | - | - | show the synthetic total |' \
    '| T4 | S | - | - | show the synthetic mean |' > "$d/plan.md"
  st init demo --title 'Demo reader'; st sync demo; st mark demo approved
  if [[ "$1" == web ]]; then git -C "$ROOT" add .kit docs; git -C "$ROOT" commit -qm 'docs(demo): spec and plan' || setup_bad "commit the spec"; fi
}
place() {  # place <mock> <name>: a fresh copy of the mock's template; demo has no record yet
  M=$1; ROOT="$WORK/$2/$1"; WT="$WORK/$2/$1-wt"; H="$ROOT/.agent/hawthorne"
  KA="$CORE/tests/mocks/$M/kit/adapter.conf"
  mkdir -p "$WORK/$2" "$WT"; cp -R "$WORK/template/$1" "$ROOT" || setup_bad "copy the $1 template"
  if [[ "$M" == web ]]; then PREFIX=ship/ SPECS=docs/specs RT1=$ROOT RT2=$ROOT
  else PREFIX=feature/ SPECS=specs RT1=$ROOT/src/pkga RT2=$ROOT/src/pkgc; fi
  B="${PREFIX}demo" S="${PREFIX}c-s2-demo"
}
g() { local r=$1; shift; git -C "$r" "$@" >/dev/null 2>&1 || setup_bad "git $* in $r"; }
commit_in() {  # commit_in <dir> <subject> <date>: a commit with a file of its own on whatever <dir> has checked out
  NCOMMIT=$((NCOMMIT + 1)); printf 'work %s\n' "$NCOMMIT" > "$1/work-$NCOMMIT.txt"; g "$1" add "work-$NCOMMIT.txt"
  GIT_AUTHOR_DATE=$3 GIT_COMMITTER_DATE=$3 git -C "$1" commit -qm "$2" || setup_bad "commit '$2' in $1"
}
commit_on() {  # commit_on <repo> <branch> <subject> <date>: a commit on <branch>, cut from main when it doesn't exist
  git -C "$1" rev-parse --verify -q "refs/heads/$2" >/dev/null || g "$1" branch "$2" main
  g "$1" checkout -q "$2"; commit_in "$1" "$3" "$4"; g "$1" checkout -q main
}
wt() { g "$1" worktree add -q "$WT/$2" "$3"; }  # wt <repo> <name> <branch>: a linked worktree on that branch

sfile() { printf '%s\n' "$ROOT/.agent/status/demo.json"; }
edit_status() {  # edit_status <jq args...>: the status file through jq
  jq "$@" "$(sfile)" > "$WORK/edit.json" || setup_bad "edit the status file"
  cp "$WORK/edit.json" "$(sfile)" || setup_bad "write the status file"
}
own() {  # own <mode> [<branch>]: demo's record, in design.md's shape; a run's is $RUN
  edit_status --arg m "$1" --arg b "${2:-$S}" --arg r "$RUN" '.owner = ({mode: $m} + (if $m == "attended" then {} else {run: $r} end)
    + (if $m == "moab" then {campaign: "c", stage: "S2"} else {} end) + {branch: $b, since: "2026-11-14T20:00:00Z"})'
}
task() {  # task <id> <status> [<branch> [<started>]]
  edit_status --arg i "$1" --arg s "$2" --arg b "${3:-}" --arg at "${4:-$STARTED}" '.tasks |= map(if .id != $i then . else
    .status = $s | .branch = (if $b == "" then null else $b end) | .started = (if $s == "pending" then null else $at end)
    | .finished = (if $s == "done" then $at else null end) | .reason = (if $s == "blocked" then "synthetic" else null end) end)'
}
SEG='.segment_started = 1795032000 | .used_seconds = 60'  # a session is going
runfile() {  # runfile <id> <jq edit>: a run as `hawthorne init` writes it, then edited
  mkdir -p "$H"
  jq -n --arg id "$1" --arg b "$S" '{schema: 1, id: $id, created: "2026-11-14T20:00:00Z", base: "main", base_sha: null, refs_sha: null, approved: null,
    campaign: null, budget_seconds: 28800, used_seconds: 0, retries: 3, specs: [{slug: "demo", title: "Demo reader", ship: $b, from: null,
    scoped: false, finished: false}], tasks: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null,
    session: null, restarts: 0, log: [{at: "2026-11-14T20:00:00Z", text: "run created"}]} | '"$2" > "$H/run-$1.json" || setup_bad "write run-$1.json"
}
current() { mkdir -p "$H"; printf '%s\n' "$1" > "$H/current"; }
supervisor() {  # supervisor alive|ticking|dead: this shell's pid; a pid from elsewhere with a fresh tick; neither
  mkdir -p "$H"
  case "$1" in
    alive) printf '%s\n' "$$" > "$H/pid"; touch "$H/alive" ;;
    ticking) printf '%s\n' "$DEAD_PID" > "$H/pid"; touch "$H/alive" ;;
    dead) printf '%s\n' "$DEAD_PID" > "$H/pid"; touch -d "@$(( $(date +%s) - 7200 ))" "$H/alive" ;;
  esac
}
live() { runfile "$RUN" "$SEG"; current "$RUN"; supervisor alive; }

# ---- Taking demo, in each of the three ways ----------------------------------------------------------------------------
snap() { cp "$(sfile)" "$WORK/snap.json" || setup_bad "copy the status file"; }
restore() { cp "$WORK/snap.json" "$(sfile)" || setup_bad "put the status file back"; }
unchanged() { if cmp -s "$WORK/snap.json" "$(sfile)"; then ok; else out=$(diff "$WORK/snap.json" "$(sfile)"); bad "$1: the status file is byte for byte as before"; fi; }
owned_by() { eq "$1: $2 has it, on $3" "$(jq -c '.owner | [.mode, .branch]' "$(sfile)" 2>&1)" "[\"$2\",\"$3\"]"; }
DEMO='(^|[^/A-Za-z-])demo([^A-Za-z-]|$)'  # the spec by itself, not inside a branch's name
says() { local l=$1 re; shift; has "$l: names the spec" "$DEMO"; for re in "$@"; do has "$l: says it" "$re"; done; }
refused() {  # refused <label> <check's exit> <regex>...: all three refuse with those texts, and nothing changes
  local l=$1 want=$2; shift 2; snap
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" ""; code "$l, check: exit $want" "$want"; says "$l, check" "$@"
  unchanged "$l, check"
  owner_cmd claim hawthorne "$NEXT_RUN" "" "" demo "$B" ""; code "$l, claim: exit 2" 2; says "$l, claim" "$@"
  unchanged "$l, claim"
  ks set demo task T4 start; code "$l, start: exit 2" 2; says "$l, start" "$@"
  unchanged "$l, start"
}
passes() {  # passes <label> [<task named in a note>]: all three go through; demo is as it was afterwards
  local l=$1 note=${2:-}; snap
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" ""; code "$l, check: exit 0" 0
  if [[ -n "$note" ]]; then has "$l, check: a note names $note" "^note: (.*[^A-Za-z0-9.])?${note//./\\.}([^A-Za-z0-9.]|\\.?\$|\\. )"
  else eq "$l, check: prints nothing" "$out" ''; fi
  unchanged "$l, check"
  owner_cmd claim hawthorne "$NEXT_RUN" "" "" demo "$B" ""; code "$l, claim: exit 0" 0; owned_by "$l, claim" hawthorne "$B"
  [[ -z "$note" ]] || has "$l, claim: names $note" "${note//./\\.}"
  restore
  ks set demo task T4 start; code "$l, start: exit 0" 0; owned_by "$l, start" attended "$B"
  [[ -z "$note" ]] || has "$l, start: names $note" "${note//./\\.}"
  restore
}
CLEARS_WT='git merge|git worktree remove|task T[0-9.]+ (reset|done)'

template web; template workspace

for MOCK in web workspace; do
  # ==============================================================================================================
  # R9, reason 1: a run that covers the spec is live
  # ==============================================================================================================
  place "$MOCK" live
  L="$M R9 (a live run)"
  own hawthorne; live
  snap; ks set demo task T4 start
  code "$L, attended takes from hawthorne: exit 2" 2; says "$L, attended takes from hawthorne" "$RUN" 'hawthorne stop'
  unchanged "$L, attended takes from hawthorne"
  owner_cmd check moab "$NEXT_RUN" c S3 demo "$S" ""
  code "$L, moab takes from hawthorne: exit 1" 1; says "$L, moab takes from hawthorne" "$RUN" 'hawthorne stop'
  owner_cmd claim moab "$NEXT_RUN" c S3 demo "$S" ""
  code "$L, moab claims from hawthorne: exit 2" 2; unchanged "$L, moab claims from hawthorne"
  own moab
  refused "$L, moab's" 1 "$RUN|c/S2|S2" 'moab stop c'
  for how in ticking dead; do
    supervisor $how
    if [[ $how == ticking ]]; then refused "$L, its supervisor ticks from another pid namespace" 1 'moab stop c'
    else passes "$M D-6 (the supervisor died)"; fi
  done
  supervisor alive
  runfile "$RUN" "$SEG | .segment_started = null | .finished_at = \"2026-11-15T04:00:00Z\" | .stop_reason = \"budget\""
  passes "$M R10 (the run ended)"
  # The same mode takes its own spec again without a check: hawthorne init has its own.
  live; snap
  owner_cmd check moab "$NEXT_RUN" c S3 demo "$S" ""; code "$M (moab again, whatever its run's state): check exits 0" 0
  own attended "$B"; snap
  ks set demo task T4 start; code "$M (attended again): start exits 0" 0
  eq "$M (attended again): the record is as it was" "$(jq -c .owner "$(sfile)")" "$(jq -c .owner "$WORK/snap.json")"

  # ==============================================================================================================
  # A run file that can't be read
  # ==============================================================================================================
  place "$MOCK" badrun
  own moab; current "$RUN"
  for bad_run in 'not json' '[]' '"finished"' '' '{"finished_at": "2026-11-15T04:00:00Z"'; do
    printf '%s' "$bad_run" > "$H/run-$RUN.json"
    refused "$M R11 (the run file holds '$bad_run')" 2 "$RUN"
  done
  runfile "$RUN" '.finished_at = "2026-11-15T04:00:00Z" | .stop_reason = "stopped"'
  passes "$M R11: control: the same file, whole"
  if [[ "$(id -u)" != 0 ]]; then  # root reads a file whatever its mode
    chmod 000 "$H/run-$RUN.json"
    refused "$M R11 (the run file can't be opened)" 2 "$RUN"
    chmod 644 "$H/run-$RUN.json"
  fi
  printf 'not json\n' > "$H/run-$OTHER_RUN.json"
  passes "$M R11: another run's damaged file doesn't matter"

  # ==============================================================================================================
  # R9, reason 2: a done task's branch isn't in the start
  # ==============================================================================================================
  place "$MOCK" 'done'
  own moab; commit_on "$RT2" task/T1 'feat(T1): synthetic' "$NEW"; task T1 'done' task/T1
  refused "$M R9 (T1 is done on an unmerged branch)" 1 '(^|[^A-Za-z0-9])T1([^0-9.]|$)' 'task/T1' 'merge'
  if [[ "$M" == workspace ]]; then
    owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" ""; has "workspace R19: names the repo" 'src/pkgc'
    # Merged in one repo and not in another is still unmerged.
    commit_on "$RT1" task/T1 'feat(T1): synthetic' "$NEW"; g "$RT1" merge -q --no-ff -m 'Merge task/T1' task/T1
    refused "workspace R19 (merged in one of its two repos)" 1 'task/T1' 'src/pkgc'
  fi
  # The start is worked out per repo: ship, else from, else the base.
  g "$RT2" branch cut-from task/T1
  snap
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" cut-from; code "$M R9 (<from> has the branch): check exits 0" 0
  owner_cmd claim hawthorne "$NEXT_RUN" "" "" demo "$B" cut-from; code "$M R9 (<from> has the branch): claim exits 0" 0
  eq "$M R9: the record has <ship>, not <from>" "$(jq -r .owner.branch "$(sfile)")" "$B"
  restore
  g "$RT2" branch "$B" main
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" cut-from; code "$M R9 (<ship> exists without it, so <from> doesn't count): check exits 1" 1
  g "$RT2" branch -f "$B" task/T1
  passes "$M R9 (the ship branch has it)"
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "${PREFIX}elsewhere" ""; code "$M R9 (another ship branch, which doesn't exist): check exits 1" 1
  g "$RT2" branch -qD "$B"
  g "$RT2" merge -q --squash task/T1; GIT_COMMITTER_DATE=$LATE git -C "$RT2" commit -qm 'Synthetic squash (#1)' || setup_bad "commit the squash"
  passes "$M R10 (T1's branch was squash-merged)"
  task T1 'done' task/gone
  passes "$M R10 (T1's branch is gone)"
  task T1 'done'
  passes "$M R10 (T1 is done with no branch recorded)"

  # ==============================================================================================================
  # R9, reason 3: a task in progress, and a linked worktree with its work
  # ==============================================================================================================
  place "$MOCK" recorded
  own moab; commit_on "$RT2" task/T2 'wip: synthetic' "$OLD"; task T2 in_progress task/T2
  L="$M R9 (T2 in progress on a recorded branch"
  T2RE='(^|[^A-Za-z0-9])T2([^0-9.]|$)'
  passes "$L, commits but no worktree)" T2
  # The branch in the main checkout isn't in a linked worktree.
  g "$RT2" checkout -q task/T2; passes "$L, checked out in the main checkout)" T2; g "$RT2" checkout -q main
  wt "$RT2" two task/T2
  refused "$L, a worktree with commits)" 1 "$T2RE" "$CLEARS_WT" "task/T2|$WT/two"
  g "$RT2" branch "$B" task/T2
  passes "$L, the ship branch has its commits)" T2
  printf 'more\n' >> "$WT/two/README.md"
  refused "$L, only a changed file)" 1 "$T2RE" "$CLEARS_WT"
  g "$WT/two" checkout -q -- README.md; printf 'new\n' > "$WT/two/untracked.txt"
  refused "$L, only a new file)" 1 "$T2RE" "$CLEARS_WT"
  g "$WT/two" add untracked.txt
  refused "$L, only a staged file)" 1 "$T2RE" "$CLEARS_WT"
  g "$WT/two" rm -q --cached untracked.txt; rm "$WT/two/untracked.txt"
  passes "$L, clean again)" T2
  # Only a task in progress counts.
  g "$RT2" branch -qD "$B"
  for s in blocked pending; do task T2 $s task/T2; passes "$M R9 (T2 is $s, a worktree with commits)"; done
  task T2 in_progress task/T2
  g "$RT2" merge -q --squash task/T2; GIT_COMMITTER_DATE=$LATE git -C "$RT2" commit -qm 'Synthetic squash (#2)' || setup_bad "commit the squash"
  passes "$L, squash-merged into the base)" T2

  # A deleted worktree directory isn't work, locked in git's list or not.
  place "$MOCK" deleted
  own moab; commit_on "$RT2" task/T2 'wip: synthetic' "$NEW"; task T2 in_progress task/T2; wt "$RT2" two task/T2
  refused "$M R9: control: the worktree is there" 1 "$T2RE"
  g "$RT2" worktree lock "$WT/two"; rm -rf "$WT/two"
  passes "$M R10 (its worktree's directory was deleted, still locked)" T2
  g "$RT2" worktree unlock "$WT/two"
  passes "$M R10 (its worktree's directory was deleted)" T2

  # No branch recorded: a commit named for the task, made after it started.
  place "$MOCK" subject
  own moab; task T2 in_progress
  L="$M R9 (T2 in progress, no branch recorded"
  passes "$L, no worktree)" T2
  commit_on "$RT2" agent-1 'feat(T2): another spec had a T2 too' "$OLD"; wt "$RT2" old agent-1
  passes "$L, an old worktree of another spec)" T2
  # 01:00 in +0900 is the day before STARTED, though its text sorts after it.
  commit_in "$WT/old" 'feat(T2): another spec, another timezone' '2026-11-15T01:00:00+0900'
  passes "$L, an old commit in another timezone)" T2
  commit_in "$WT/old" 'feat(T20): a longer id' "$NEW"; commit_in "$WT/old" 'feat(T2.1): a longer id' "$NEW"
  commit_in "$WT/old" 'chore: reverts feat(T2) of another spec' "$NEW"
  passes "$L, newer commits for other ids)" T2
  g "$RT2" branch agent-2 main; wt "$RT2" new agent-2
  passes "$L, a worktree with no commit)" T2
  commit_in "$WT/new" 'test(T2): the synthetic output' "$NEW"; commit_in "$WT/new" 'chore: a later step' "$LATE"
  refused "$L, a worktree with its commit)" 1 "$T2RE" "$CLEARS_WT" "agent-2|$WT/new"
  g "$WT/new" checkout -q --detach
  g "$RT2" branch -qD agent-2
  refused "$L, that worktree with a detached HEAD)" 1 "$T2RE" "$CLEARS_WT"
  g "$RT2" branch "$B" main; g "$WT/new" branch landed
  g "$RT2" merge -q --no-ff -m 'Merge landed' landed
  passes "$L, its commit is in the base and not in the ship branch)" T2
  # The id is text, not a pattern.
  task T2 pending; task T2.1 in_progress
  g "$RT2" branch agent-3 main; wt "$RT2" dot agent-3; commit_in "$WT/dot" 'feat(T2x1): not the same id' "$LATE"
  g "$RT2" worktree remove --force "$WT/old"
  passes "$M R9 (T2.1 in progress, a commit for T2x1)" T2.1
  commit_in "$WT/dot" 'feat(T2.1): the synthetic title' "$LATE"
  refused "$M R9 (T2.1 in progress, its commit)" 1 '(^|[^A-Za-z0-9])T2\.1([^0-9]|$)' "$CLEARS_WT"

  # Several reasons: each is said. And several specs in one call: any refusal is the call's.
  place "$MOCK" several
  own moab; live
  commit_on "$RT1" task/T1 'feat(T1): synthetic' "$NEW"; task T1 'done' task/T1
  commit_on "$RT2" task/T2 'feat(T2): synthetic' "$NEW"; task T2 in_progress task/T2; wt "$RT2" two task/T2
  task T3 in_progress
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" ""
  code "$M R9 (three reasons): exit 1" 1
  says "$M R9 (three reasons)" 'moab stop c' 'task/T1' "$T2RE"
  eq "$M R9 (three reasons): a line for each task" "$(grep -cE '(^|[^A-Za-z0-9])T[12]([^0-9.]|$)' <<<"$out")" 2
  mkdir -p "$ROOT/$SPECS/other"; cp "$ROOT/$SPECS/demo/plan.md" "$ROOT/$SPECS/demo/requirements.md" "$ROOT/$SPECS/other/" || setup_bad "copy the spec"; st init other --title Other; st sync other
  owner_cmd check hawthorne "$NEXT_RUN" "" "" other "${PREFIX}other" ""; code "$M (other, with no record): exit 0" 0
  eq "$M (other, with no record): prints nothing" "$out" ''
  owner_cmd check hawthorne "$NEXT_RUN" "" "" other "${PREFIX}other" "" demo "$B" ""; code "$M (other, then demo): exit 1" 1
  owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" "" other "${PREFIX}other" ""; code "$M (demo, then other): exit 1" 1

  # check takes no lock and leaves no file, here with every kind of question to ask.
  listing() { (cd "$ROOT" && find . -name .git -prune -o -type f -exec cksum {} + | sort); }
  mkdir -p "$WORK/tmp"; was=$(listing); touch "$ROOT/.agent/status/.lock"
  TMPDIR="$WORK/tmp" owner_cmd check hawthorne "$NEXT_RUN" "" "" demo "$B" ""
  code "$M check (someone holds the lock): exit 1, as without" 1
  if [[ -e "$ROOT/.agent/status/.lock" ]]; then ok; else bad "$M check: the other one's lock is still there"; fi
  rm -f "$ROOT/.agent/status/.lock"
  eq "$M check: no file changed or was left in the place" "$(listing)" "$was"
  eq "$M check: no temporary file is left" "$(find "$WORK/tmp" -mindepth 1)" ''
done

# ================================================================================================================
# R11: git that fails during the check
# ================================================================================================================
# A git that exits 128 for the call number STUB_NTH, or for every call that STUB_GIT_FAIL (a regex) matches, and logs all.
REAL_GIT=$(command -v git) || setup_bad "no git"
mkdir -p "$WORK/stub"
printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "$*" >> "$STUB_GIT_LOG"' \
  'if [[ -n "${STUB_GIT_FAIL:-}" && " $* " =~ $STUB_GIT_FAIL ]] || [[ "${STUB_NTH:-0}" != 0 && "$(wc -l < "$STUB_GIT_LOG")" -eq "$STUB_NTH" ]]; then' \
  '  echo "fatal: synthetic failure" >&2; exit 128' 'fi' "exec '$REAL_GIT' \"\$@\"" > "$WORK/stub/git"
chmod +x "$WORK/stub/git"
export STUB_GIT_LOG="$WORK/stub/calls.log"
SAVED=$PATH

for MOCK in web workspace; do
  place "$MOCK" nolist
  own moab; task T2 in_progress
  passes "$M R11: control: git works" T2
  : > "$STUB_GIT_LOG"
  export PATH="$WORK/stub:$SAVED" STUB_GIT_FAIL=' worktree list '
  refused "$M R11 (git worktree list fails)" 2 "$T2RE|worktree"
  export PATH=$SAVED; unset STUB_GIT_FAIL
  out=$(cat "$STUB_GIT_LOG"); has "$M R11: control: the check listed the worktrees" 'worktree list'
done
# The workspace's repos can't all be listed: one's name holds a newline, which kc_repos refuses to print.
place workspace norepos
own moab; task T2 in_progress
new_git "$ROOT/src/pk"$'\n'"gd"
refused "workspace R11 (a failed repo listing)" 2 'repo'

# Whatever call fails, a take-over that would lose work never reads as clear. Each scenario has exactly one reason, so a
# failure that hides it would let it through. The calls are counted, never named: how the check asks git is its own affair.
scenario() {  # scenario <mock> <kind>: a place where demo has that one reason
  place "$1" "nth-$2"; own moab
  case "$2" in
    done) commit_on "$RT2" task/T1 'feat(T1): synthetic' "$NEW"; task T1 'done' task/T1 ;;
    commits) commit_on "$RT2" task/T2 'wip: synthetic' "$NEW"; task T2 in_progress task/T2; wt "$RT2" two task/T2 ;;
    changes) g "$RT2" branch task/T2 main; task T2 in_progress task/T2; wt "$RT2" two task/T2; printf 'new\n' > "$WT/two/new.txt" ;;
    subject) commit_on "$RT2" agent-2 'feat(T2): synthetic' "$NEW"; task T2 in_progress; wt "$RT2" two agent-2 ;;
  esac
}
nth() {  # nth <n>: the check with git call <n> failing (0: none); its exit in $WORK/nth/<n>.rc. It locks nothing, so several run at once.
  local d="$WORK/nth"
  : > "$d/$1.log"
  (cd "$ROOT" && PATH="$WORK/stub:$SAVED" STUB_NTH=$1 STUB_GIT_LOG="$d/$1.log" KIT_STATUS_FROM_HAWTHORNE=1 KIT_ADAPTER="$KA" \
    "$KS" _owner check hawthorne "$NEXT_RUN" "" "" demo "$B" "") > "$d/$1.out" 2>&1
  echo $? > "$d/$1.rc"
}
for MOCK in web workspace; do
  for kind in 'done' commits changes subject; do
    scenario "$MOCK" "$kind"; snap
    rm -rf "$WORK/nth"; mkdir -p "$WORK/nth"
    nth 0; rc=$(cat "$WORK/nth/0.rc"); out=$(cat "$WORK/nth/0.out")
    code "$M R11 ($kind): control: no failure, exit 1" 1
    calls=$(wc -l < "$WORK/nth/0.log"); out="$calls calls"
    if (( calls > 3 )); then ok; else bad "$M R11 ($kind): control: the check asks git"; fi
    for (( n = 1; n <= calls; n++ )); do nth "$n" & (( n % 6 )) || wait; done
    wait
    clear=""
    for (( n = 1; n <= calls; n++ )); do
      [[ "$(cat "$WORK/nth/$n.rc" 2>/dev/null)" =~ ^[12]$ ]] || clear+="call $n: $(sed -n "${n}p" "$WORK/nth/$n.log")"$'\n'
    done
    out=$clear; if [[ -z "$clear" ]]; then ok; else bad "$M R11 ($kind): no single git failure reads as clear (these do)"; fi
    unchanged "$M R11 ($kind)"
  done
done

# ================================================================================================================
# R11 [PROPERTY]: owner, run state, task states and worktrees
# ================================================================================================================
SEED=${PROP_SEED:-20261227} PROP_N=${PROP_N:-44} R=0
rnd() { SEED=$(( (SEED * 1103515245 + 12345) % 2147483648 )); R=$(( (SEED / 65536) % $1 )); }  # rnd <n>: 0..n-1 in R, no subshell
pick() { rnd $#; shift "$R"; PICK=$1; }  # pick <a>...: one of them in PICK; a repeated one is likelier

# Every row of plan.md's "Run states", what the run file and its directory hold, and the state R9 reads.
declare -A STATE=([init]=prepared [launching]=prepared [session]=live [ticking]=live [between]=live [resumed]=live [resumed-unused]=live
  [stop-asked]=live [next-said-stop]=live [ended-stopped]=stopped [ended-budget]=finished [ended-done]=finished [died]=stopped
  [died-between]=stopped [no-file]=gone [not-current]=gone [begun-not-current]=stopped [damaged]=unknown)
RUN_ROWS=(init launching session ticking between resumed resumed-unused stop-asked next-said-stop ended-stopped ended-budget ended-done
  died died-between no-file not-current begun-not-current damaged)
run_row() {  # run_row <row>: writes it for $RUN
  rm -rf "$H"; current "$RUN"
  local ended='.finished_at = "2026-11-15T04:00:00Z" | .used_seconds = 900 | .stop_reason'
  case "$1" in
    init) runfile "$RUN" . ;;
    launching) runfile "$RUN" '.base_sha = "0000" | .log += [{at: "2026-11-14T21:00:00Z", text: "started"}]'; supervisor alive ;;
    session) runfile "$RUN" "$SEG | .used_seconds = 0"; supervisor alive ;;
    ticking) runfile "$RUN" "$SEG"; supervisor ticking ;;
    between) runfile "$RUN" '.used_seconds = 900'; supervisor alive ;;
    resumed) runfile "$RUN" '.used_seconds = 900 | .restarts = 1'; supervisor alive ;;
    resumed-unused) runfile "$RUN" '.restarts = 1'; supervisor alive ;;
    stop-asked) runfile "$RUN" "$SEG"; supervisor alive; printf 'stopped\n' > "$H/stop" ;;
    next-said-stop) runfile "$RUN" "$SEG | .stop_reason = \"all-done\""; supervisor alive ;;
    ended-stopped) runfile "$RUN" "$ended = \"stopped\""; supervisor dead ;;
    ended-budget) runfile "$RUN" "$ended = \"budget\""; supervisor alive ;;
    ended-done) runfile "$RUN" "$ended = \"all-done\""; supervisor dead ;;
    died) runfile "$RUN" "$SEG"; supervisor dead ;;
    died-between) runfile "$RUN" '.used_seconds = 900'; rm -f "$H/pid" "$H/alive" ;;
    no-file) supervisor alive ;;
    not-current) runfile "$RUN" .; current "$OTHER_RUN"; supervisor alive ;;
    begun-not-current) runfile "$RUN" "$SEG"; current "$OTHER_RUN"; supervisor alive ;;
    damaged) printf '{"id": "%s", "finished_at"\n' "$RUN" > "$H/run-$RUN.json" ;;
  esac
}

# The branches a task can have recorded, and what is true of each: the starts that hold it, and what its worktree has.
# "full" is a start with the unmerged work in it, "old" one cut before anything was merged, "base" main.
# fields: <held by base> <held by full> <held by old> <worktree: none, clean, dirty, deleted>
declare -A FACTS=()
declare -A IN_REPO=()
facts() {  # facts: this mock's table; full and old exist only in $RT1, so elsewhere the start is the base
  FACTS=([task/merged]='1 1 0 none' [task/squashed]='1 1 0 clean' [task/lone]='0 1 0 none' [task/work]='0 1 0 clean' [task/far]='0 1 0 clean'
    [task/dirty]='1 1 1 dirty' [task/idle]='1 1 1 clean' [task/deleted]='0 1 0 deleted')
  IN_REPO=([task/merged]=$RT1 [task/squashed]=$RT1 [task/lone]=$RT1 [task/work]=$RT1 [task/far]=$RT2 [task/dirty]=$RT2 [task/idle]=$RT1 [task/deleted]=$RT1)
  if [[ "$M" == workspace ]]; then FACTS[task/far]='0 0 0 clean' FACTS[task/dirty]='1 1 1 dirty'; fi
}
pool() {  # pool <mock>: the place the property runs in, with those branches and worktrees
  local b
  place "$1" property; facts
  g "$RT1" branch old main
  for b in merged squashed lone work deleted; do commit_on "$RT1" "task/$b" "wip: $b" "$NEW"; done
  commit_on "$RT2" task/far 'wip: far' "$NEW"
  g "$RT2" branch task/dirty main; g "$RT1" branch task/idle main
  g "$RT1" merge -q --no-ff -m 'Merge task/merged' task/merged
  g "$RT1" merge -q --squash task/squashed; GIT_COMMITTER_DATE=$LATE git -C "$RT1" commit -qm 'Synthetic squash (#3)' || setup_bad "commit the squash"
  # Commits named for T1 and T2, in worktrees that no task has recorded: T1's branch is in full, T2's HEAD in no start.
  commit_on "$RT1" side/one 'feat(T1): synthetic' "$NEW"; wt "$RT1" one side/one
  commit_on "$RT2" side/two 'fix(T2): synthetic' "$NEW"; wt "$RT2" two side/two; g "$WT/two" checkout -q --detach
  g "$RT1" branch full main; g "$RT1" checkout -q full
  for b in task/lone task/work task/deleted side/one; do g "$RT1" merge -q --no-ff -m "Merge $b" "$b"; done
  if [[ "$RT1" == "$RT2" ]]; then g "$RT1" merge -q --no-ff -m 'Merge task/far' task/far; fi
  g "$RT1" checkout -q main
  for b in squashed work idle deleted; do wt "$RT1" "$b" "task/$b"; done
  for b in far dirty; do wt "$RT2" "$b" "task/$b"; done
  printf 'new\n' > "$WT/dirty/new.txt"; rm -rf "$WT/deleted"
  # The table's claims, against git: a wrong fact would test the model and not the check.
  local r f start i held want
  for b in "${!FACTS[@]}"; do
    r=${IN_REPO[$b]}; read -r -a f <<<"${FACTS[$b]}"; i=0
    for start in main full old; do
      git -C "$r" rev-parse --verify -q "refs/heads/$start" >/dev/null || start=main
      held=1; [[ "$(git -C "$r" merge-tree --write-tree "$start" "$b" 2>/dev/null)" == "$(git -C "$r" rev-parse "$start^{tree}")" ]] || held=0
      want=${f[i]}; [[ "$start" != main ]] || want=${f[0]}
      eq "$M property: the table is right about $b in $start" "$held" "$want"; i=$((i + 1))
    done
  done
}

WHY=""
model() {  # model <new mode> <start: base, full or old>: R9's reasons, in WHY ("" none). Reads OWNER, ROW, T_ST, T_BR and T_AT
  local new=$1 start=$2 col=0 i id b f s
  WHY=""
  [[ "$OWNER" != none && "$OWNER" != "$new" ]] || return 0
  if [[ "$OWNER" != attended ]]; then
    case "${STATE[$ROW]}" in live) WHY+=" live" ;; unknown) WHY+=" unknown" ;; esac
  fi
  case "$start" in full) col=1 ;; old) col=2 ;; esac
  for i in 0 1 2; do
    id=T$((i + 1)) s=${T_ST[i]} b=${T_BR[i]}
    if [[ "$b" == none ]]; then
      # The commits were made on NEW, which only a task started before then can own.
      [[ "$s" == in_progress && "${T_AT[i]}" == "$STARTED" ]] || continue
      case "$id" in T1) [[ "$start" == full ]] || WHY+=" T1:commit" ;; T2) WHY+=" T2:commit" ;; esac
      continue
    fi
    [[ "$b" != task/gone ]] || continue
    read -r -a f <<<"${FACTS[$b]}"
    case "$s" in
      done) (( f[col] )) || WHY+=" $id:unmerged" ;;
      in_progress)
        case "${f[3]}" in
          dirty) WHY+=" $id:changes" ;;
          clean) (( f[col] )) || WHY+=" $id:commits" ;;
        esac ;;
    esac
  done
}

declare -a T_ST=() T_BR=() T_AT=()
for MOCK in web workspace; do
  pool "$MOCK"; snap; cp "$WORK/snap.json" "$WORK/base.json"
  declare -A seen=(); n_refused=0 n_taken=0
  for (( c = 0; c < PROP_N; c++ )); do
    cp "$WORK/base.json" "$(sfile)"
    # Each run state comes up in turn, the rest by the seed.
    ROW=${RUN_ROWS[c % ${#RUN_ROWS[@]}]}
    pick hawthorne moab hawthorne moab hawthorne moab attended none; OWNER=$PICK
    pick attended hawthorne moab attended; NEWMODE=$PICK
    [[ "$OWNER" == none ]] || own "$OWNER"
    if [[ "$OWNER" == hawthorne || "$OWNER" == moab ]]; then run_row "$ROW"; seen[$ROW]=1; else rm -rf "$H"; fi
    for i in 0 1 2; do
      pick pending pending pending in_progress in_progress in_progress 'done' 'done' blocked; T_ST[i]=$PICK
      pick none none none task/gone task/merged task/squashed task/lone task/work task/far task/dirty task/idle task/deleted; T_BR[i]=$PICK
      pick "$STARTED" "$STARTED" "$LATE"; T_AT[i]=$PICK
      b=${T_BR[i]}; [[ "$b" != none ]] || b=""
      task "T$((i + 1))" "${T_ST[i]}" "$b" "${T_AT[i]}"
    done
    # The start: the ship branch when it exists, else <from> for a run, else the base.
    git -C "$RT1" branch -qD "$B" >/dev/null 2>&1
    pick base full old full; SHIP=$PICK START=$PICK
    [[ "$SHIP" == base ]] || g "$RT1" branch "$B" "$SHIP"
    pick '' full old; FROM=$PICK
    [[ "$NEWMODE" == attended || "$SHIP" != base || -z "$FROM" ]] || START=$FROM
    camp="" stage=""; [[ "$NEWMODE" != moab ]] || { camp=c; stage=S3; }
    model "$NEWMODE" "$START"
    what="$M property $c: $NEWMODE takes from $OWNER (run $ROW), start $START, tasks"
    for i in 0 1 2; do what+=" T$((i + 1))=${T_ST[i]}/${T_BR[i]}/${T_AT[i]:8:2}"; done
    what+=", reasons:${WHY:- none}"
    snap; got=""
    if [[ "$NEWMODE" != attended ]]; then
      owner_cmd check "$NEWMODE" "$NEXT_RUN" "$camp" "$stage" demo "$B" "$FROM"
      case "$rc,$WHY" in
        0,) ;;
        1,?*) [[ "$WHY" != ' unknown' ]] || got+=" check exits 1, not 2;" ;;
        2,*unknown*) ;;
        *) got+=" check exits $rc;" ;;
      esac
      cmp -s "$WORK/snap.json" "$(sfile)" || got+=" check wrote the status file;"
      owner_cmd claim "$NEWMODE" "$NEXT_RUN" "$camp" "$stage" demo "$B" "$FROM"
    else ks set demo task T4 start; fi
    if [[ -n "$WHY" ]]; then
      n_refused=$((n_refused + 1))
      [[ "$rc" == 2 ]] || got+=" the take-over exits $rc, not 2;"
      cmp -s "$WORK/snap.json" "$(sfile)" || got+=" a refusal changed the status file;"
    else
      n_taken=$((n_taken + 1))
      [[ "$rc" == 0 ]] || got+=" the take-over exits $rc, not 0;"
      [[ "$(jq -r .owner.mode "$(sfile)")" == "$NEWMODE" ]] || got+=" $NEWMODE doesn't have it;"
    fi
    for w in $WHY; do seen[${w#*:}]=1; done
    if [[ -z "$got" ]]; then ok; else out="$got"$'\n'"$out"; bad "$what"; fi
  done
  out="refused $n_refused, taken $n_taken; seen: ${!seen[*]}"
  if (( SHOW )); then printf '%s: %s\n' "$M" "$out"; fi
  if (( n_refused >= 8 && n_taken >= 8 )); then ok; else bad "$M property: enough cases of both kinds"; fi
  for w in live unknown unmerged changes commits commit; do
    if [[ -n "${seen[$w]:-}" ]]; then ok; else bad "$M property: some case has the reason '$w'"; fi
  done
done

finish
