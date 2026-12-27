#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and jq programs
# core-0-10-0-owner T5 (R7, R8, R17; D-6 A): the next step follows the run that has the spec. One scratch place for each
# mock (mocks/web, one repo with prefix ship/; mocks/workspace, repos under src/ with prefix feature/) holds six specs. On
# 0.9.1 two of them wait on an agent and four on the user:
#   ready  T2 can start        again  in review, no review yet
#   asks   an open decision    stuck  a blocked task       ended  handed off       sent  its PR is open
# One run covers all six, and the test writes its file and each spec's owner record, in design.md's shapes. For every
# state of the run and both modes, `<slug>`, --line and --json must give the same step.
# Red before T5: every step of a live, prepared, stopped, crashed or finished run, but for the four that wait on the user
# when the run isn't live; and the bare --line, the bare screen and --report while a run is live.
# Green before and after: `attended`, a run that is gone or can't be read, and a run file with no record give 0.9.1's step;
# with no record each output is 0.9.1's, byte for byte, held below (SHOW_GOLD=1 prints what this run computes).
# The run id, the campaign, the stage and the command are matched, not the sentences around them.
# Synthetic data only; no git history needed. SHOW=1 prints each step, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z NOW=2026-11-20T09:00:00Z
export KIT_STATUS_NOW=$NOW GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
RUN=20261118T200000Z OTHER_RUN=20261119T200000Z CAMPAIGN=c-night STAGE=S2
DEAD_PID=99999999  # above the largest pid a kernel gives
SLUGS=(again asks ended ready sent stuck) USERS=(asks ended sent stuck) AGENTS=(again ready)

M="" ROOT="" KA="" PREFIX="" SPECS="" SHIP="" REV="" H="" O="$WORK/out"
mkdir -p "$O" "$WORK/base"
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
st() {  # st <args...>: a kit-status write the setup needs, on SETUP's date
  local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $* in $ROOT: $o"
}

# ---- The place ---------------------------------------------------------------------------------------------------------
spec() {  # spec <slug> <jq edit>: a planned spec with T1, and T2 after it; then its status file edited
  local d="$ROOT/$SPECS/$1" f="$ROOT/.agent/status/$1.json"
  mkdir -p "$d"
  printf '# Spec\n\nSynthetic.\n' > "$d/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | S | T1 | - | write the synthetic output |' > "$d/plan.md"
  st init "$1" --title "Spec $1"; st sync "$1"
  if [[ "$1" == asks ]]; then
    printf '%s\n' '### D-0: Which synthetic reader comes first?  [blocks: merge]  [reversible: yes]' \
      '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
      '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
      '**Recommendation:** A because it is cheaper. Confidence: high.' \
      '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
      '**Timeline impact:** none.' > "$WORK/brief.md"
    st decision add asks --file "$WORK/brief.md" --by test-writer
  fi
  jq --arg at "$SETUP" "$DONE $2" "$f" > "$WORK/edit.json" || setup_bad "edit $1's status"
  cp "$WORK/edit.json" "$f" || setup_bad "write $1's status"
}
DONE='def done($ids): .tasks |= map(if .id | IN($ids[]) then .status = "done" | .started = $at | .finished = $at else . end);'
place() {  # place <mock>
  local r
  M=$1 ROOT="$WORK/$1" KA="$CORE/tests/mocks/$1/kit/adapter.conf"; H="$ROOT/.agent/hawthorne"
  if [[ "$M" == web ]]; then
    PREFIX=ship/ SPECS=docs/specs SHIP=mw-ship REV=mw-reviewer
    new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"
  else
    PREFIX=feature/ SPECS=specs SHIP=ws-ship REV=reviewer
    mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$ROOT/src/$r"; done
  fi
  spec ready '.phase = "in-progress" | done(["T1"])'
  spec again '.phase = "review" | done(["T1", "T2"])'
  spec asks '.phase = "planned"'
  spec stuck '.phase = "in-progress" | .tasks[0] |= (.status = "blocked" | .reason = "a synthetic blocker")'
  spec ended '.phase = "handoff" | done(["T1", "T2"])'
  spec sent '.phase = "pr-open" | done(["T1", "T2"])'
  if [[ "$M" == web ]]; then
    git -C "$ROOT" add .kit docs || setup_bad "add the specs"
    git -C "$ROOT" commit -qm 'docs: six specs' || setup_bad "commit the specs"
  fi
  rm -rf "$WORK/base/$M"; cp -R "$ROOT/.agent/status" "$WORK/base/$M" || setup_bad "keep the status files"
}

# ---- The record and the run --------------------------------------------------------------------------------------------
own() {  # own <hawthorne|moab|attended|none>: every spec's record
  local s
  for s in "${SLUGS[@]}"; do
    jq --arg m "$1" --arg p "$PREFIX" --arg r "$RUN" --arg c "$CAMPAIGN" --arg g "$STAGE" 'if $m == "none" then . else
      (if $m == "moab" then $p + $c + "-s2-" + .slug else $p + .slug end) as $b
      | .owner = ({mode: $m} + (if $m == "attended" then {} else {run: $r} end)
        + (if $m == "moab" then {campaign: $c, stage: $g} else {} end) + {branch: $b, since: "2026-11-18T20:00:00Z"}) end' \
      "$WORK/base/$M/$s.json" > "$ROOT/.agent/status/$s.json" || setup_bad "write $s's record"
  done
}
runfile() {  # runfile <id> <mode> <jq edit>: a run over the six specs, as `hawthorne init` writes it, then edited
  jq -n --arg id "$1" --arg m "$2" --arg c "$CAMPAIGN" --arg g "$STAGE" --arg p "$PREFIX" '{schema: 1, id: $id,
    created: "2026-11-18T20:00:00Z", base: "main", base_sha: null, refs_sha: null, approved: null,
    campaign: (if $m == "moab" then {name: $c, stage: $g} else null end), budget_seconds: 28800, used_seconds: 0, retries: 3,
    specs: [$ARGS.positional[] | {slug: ., title: ., ship: ($p + .), from: null, scoped: false, finished: false}],
    tasks: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null, session: null,
    restarts: 0, log: []} | '"$3" --args "${SLUGS[@]}" > "$H/run-$1.json" || setup_bad "write run-$1.json"
}
supervisor() {  # supervisor alive|dead
  if [[ "$1" == alive ]]; then printf '%s\n' "$$" > "$H/pid"; touch "$H/alive"
  else printf '%s\n' "$DEAD_PID" > "$H/pid"; touch -d "@$(( $(date +%s) - 7200 ))" "$H/alive"; fi
}
BEGUN='.segment_started = 1795032000 | .used_seconds = 60'
OVER='.used_seconds = 900 | .finished_at = "2026-11-19T04:00:00Z"'
state() {  # state <name> <mode>: the run's files; ow_run_state's word for each is in the comment
  rm -rf "$H"; mkdir -p "$H"; printf '%s\n' "$RUN" > "$H/current"
  case "$1" in
    live) runfile "$RUN" "$2" "$BEGUN"; supervisor alive ;;                              # live
    prepared) runfile "$RUN" "$2" . ;;                                                   # prepared
    stopped) runfile "$RUN" "$2" "$OVER | .stop_reason = \"stopped\"" ;;                 # stopped
    crashed) runfile "$RUN" "$2" "$BEGUN"; supervisor dead ;;                            # stopped (D-6 A)
    # The morning report prints the step after finished_at is set, by the supervisor that is still going.
    finished) runfile "$RUN" "$2" "$OVER | .stop_reason = \"complete\""; supervisor alive ;;  # finished
    no-file) rm -f "$H/current" ;;                                                       # gone
    replaced) runfile "$RUN" "$2" .; runfile "$OTHER_RUN" "$2" .; printf '%s\n' "$OTHER_RUN" > "$H/current" ;;  # gone
    unreadable) printf '{"schema": 1, "id": "%s", "finished_at": nul' "$RUN" > "$H/run-$RUN.json"; supervisor alive ;;  # unknown
    *) setup_bad "no state called $1" ;;
  esac
}

# ---- Asking kit-status -------------------------------------------------------------------------------------------------
ask() {  # ask <name> <args...>: kit-status in the background; its output and exit go to $O/<name>.out and .rc
  local n=$1; shift
  { (cd "$ROOT" && KIT_ADAPTER="$KA" exec "$KS" "$@") > "$O/$n.out" 2>&1; echo $? > "$O/$n.rc"; } &
}
got() { out=$(cat "$O/$1.out" 2>/dev/null); rc=$(cat "$O/$1.rc" 2>/dev/null); }
look() {  # look: every spec's JSON, and the detail and the line of one that waits on an agent and one that waits on the user
  local s
  rm -f "$O"/*
  for s in "${SLUGS[@]}"; do ask "$s.json" "$s" --json; done
  for s in ready asks; do ask "$s.line" "$s" --line; ask "$s.detail" "$s"; done
  wait
}
step() {  # step <label> <slug>: $out is the JSON's step, "<owner> — <action>"; what else was asked must say the same
  local l="$1, $2" want c
  got "$2.json"; code "$l --json: exit 0" 0
  want=$(jq -r '.next | "\(.owner) — \(.action)"' <<<"$out" 2>&1)
  eq "$l --json: the step's keys" "$(jq -c '.next | [keys, (.plain | type == "string" and . != "" and (test("null") | not))]' <<<"$out" 2>&1)" \
    '[["action","owner","plain"],true]'
  if [[ -e "$O/$2.line.out" ]]; then
    for c in line detail; do got "$2.$c"; code "$l $c: exit 0" 0; done
    eq "$l: the detail's step is the JSON's" "$(sed -n 's/^Next: //p' "$O/$2.detail.out")" "$want"
    eq "$l: the line's step is the JSON's" "$(sed -n 's/^.* · next: //p' "$O/$2.line.out")" "$want"
  fi
  out=$want
  if (( SHOW )); then printf '%s: %s\n' "$l" "$out"; fi
}
old_step() {  # old_step <slug>: 0.9.1's step
  case "$1" in
    again) echo "agent — /$SHIP again (run $REV)" ;;
    asks) echo 'you — /decide asks (1 open, first D-1)' ;;
    ended) echo "you — review .agent/evidence/${PREFIX}ended.md, push and open the PR, then: kit-status mark ended pr-open" ;;
    ready) echo "agent — /$SHIP ready (start T2)" ;;
    sent) echo 'you — merge the PR, then: kit-status mark sent merged' ;;
    stuck) echo 'you — unblock T1: a synthetic blocker' ;;
  esac
}
as_before() {  # as_before <label> <slug>...
  local l=$1 s; shift
  for s in "$@"; do step "$l" "$s"; eq "$l, $s: 0.9.1's step" "$out" "$(old_step "$s")"; done
}
END='([^A-Za-z0-9-]|$)'  # nothing more of a slug, a campaign or a run id
COMMAND='(hawthorne|moab) (start|resume|prep|checkin)|/[a-z-]*ship |kit-status mark|/decide'
follows() {  # follows <label> <mode> <state> <slug>: the step R7 gives a run in that state, when the work is an agent's
  local l=$1 m=$2 s=$4
  step "$l" "$s"
  case "$m $3" in
    *' live')
      has "$l, $s: nobody has a step" '^nobody — '
      hasnt "$l, $s: nothing to start" "$COMMAND"
      if [[ "$m" == hawthorne ]]; then has "$l, $s: names the run" "$RUN$END"
      else has "$l, $s: names the campaign" "$CAMPAIGN$END"; has "$l, $s: names the stage" "(^|[^A-Za-z0-9])$STAGE$END"; fi ;;
    'hawthorne prepared') has "$l, $s: the start command, the user's" "^you — (.*[^/A-Za-z-])?hawthorne start$END" ;;
    'moab prepared')
      has "$l, $s: the start command, the user's" "^you — (.*[^/A-Za-z-])?moab start $CAMPAIGN$END"
      hasnt "$l, $s: not hawthorne's" 'hawthorne start' ;;
    'hawthorne stopped'|'hawthorne crashed')
      has "$l, $s: the resume command, the user's, with the run" "^you — (.*[^/A-Za-z-])?hawthorne resume $RUN$END" ;;
    'moab stopped'|'moab crashed')
      has "$l, $s: the resume command, the user's" "^you — (.*[^/A-Za-z-])?moab resume $CAMPAIGN$END"
      hasnt "$l, $s: not hawthorne's" 'hawthorne resume' ;;
    'hawthorne finished') has "$l, $s: plan the rest" "/hawthorne prep $s$END" ;;
    'moab finished')
      has "$l, $s: the check-in" "/moab checkin $CAMPAIGN$END"
      hasnt "$l, $s: not hawthorne's" '/hawthorne prep' ;;
  esac
  hasnt "$l, $s: not the attended command" "/$SHIP"
}
json_owner() {  # json_owner <label> <wanted>: what --json says of ready's record
  eq "$1: --json has the record" "$(jq -c '.owner | [.mode, .run, .campaign, .stage, .branch]' "$O/ready.json.out" 2>&1)" "$2"
}
gold() {  # gold <what>: 0.9.1's text for this mock, from gold.txt
  awk -v w="@@ $1" '/^@@ / { on = ($0 == w); next } on' "$WORK/gold.txt" | sed "s#<P>#$PREFIX#g; s#<SHIP>#$SHIP#g"
}

# With no record and no run file. Sections: "@@ <command>"; <P> is the branch prefix, <SHIP> the ship skill.
# The JSON is one sorted line.
cat > "$WORK/gold.txt" <<'GOLD'
@@ ready
ready — Spec ready
Phase: tasks in progress    Progress: 1/2 tasks    Last activity: 10 days ago
Next: agent — /<SHIP> ready (start T2)

Tasks, in DAG order:
  done     T1  S  read the synthetic input
  pending  T2  S  write the synthetic output  after T1
Critical path: T2 (1 point left)

Milestones:
  none set
  forecast basis: no forecast: only 7 tasks finished over 1 days in the last 28 days; it takes 5 over 3

Decisions:
  none

Files:
  review: .agent/review/<P>ready.md (not written yet)
  evidence: .agent/evidence/<P>ready.md (not written yet)
@@ ready --line
ready: tasks in progress · 1/2 tasks · next: agent — /<SHIP> ready (start T2)
@@ ready --json
{"active":true,"counts":{"blocked":0,"done":1,"external":0,"in_progress":0,"pending":1,"total":2,"unmatched_ticked":0},"created":"2026-11-10T09:00:00Z","critical":{"len":1,"path":["T2"]},"decisions":[],"deployed":{},"evidence":{"first":"","path":".agent/evidence/<P>ready.md"},"files":{"plan":true,"requirements":true},"history":[{"at":"2026-11-10T09:00:00Z","by":"init","to":"drafting","what":"phase"}],"last_activity":"10 days ago","links":{"decisions_open":[],"evidence":null,"review":null},"metrics_rows":0,"milestones":[],"next":{"action":"/<SHIP> ready (start T2)","owner":"agent","plain":"Continue with write the synthetic output."},"next_milestone":null,"open_decisions":[],"phase":"in-progress","ready":["T2"],"review":{"confirmed":0,"first":"","path":".agent/review/<P>ready.md"},"schema":1,"slug":"ready","stages":[],"tasks":[{"branch":null,"deps":[],"eff":"done","external":false,"finished":"2026-11-10T09:00:00Z","goal":"read the synthetic input","has_box":false,"id":"T1","milestones":[],"owner":null,"reason":null,"size":"S","started":"2026-11-10T09:00:00Z","status":"done","ticked":false,"waiting":[]},{"branch":null,"deps":["T1"],"eff":"pending","external":false,"finished":null,"goal":"write the synthetic output","has_box":false,"id":"T2","milestones":[],"owner":null,"reason":null,"size":"S","started":null,"status":"pending","ticked":false,"waiting":[]}],"throughput":{"days":1,"note":"no forecast: only 7 tasks finished over 1 days in the last 28 days; it takes 5 over 3","ok":false,"tasks":7},"title":"Spec ready","updated":"2026-11-10T09:00:00Z"}
@@ --line
kit-status: 6 active specs · 1 decision waiting on you · asks next: you — /decide asks (1 open, first D-1)
GOLD

for MOCK in web workspace; do
  place "$MOCK"

  # ==============================================================================================================
  # R17: no record. Then a run file and still no record, whatever the run's state.
  # ==============================================================================================================
  own none; look; ask bare --line; wait
  L="$M, no record"
  got ready.json; jq -cS . <<<"$out" > "$O/ready.sorted.out" 2>&1
  for w in 'ready|ready.detail' 'ready --line|ready.line' 'ready --json|ready.sorted' '--line|bare'; do
    if [[ -n "${SHOW_GOLD:-}" ]]; then printf '@@ %s\n%s\n' "${w%%|*}" "$(cat "$O/${w#*|}.out")"; fi
    eq "$L: kit-status ${w%%|*} is 0.9.1's" "$(cat "$O/${w#*|}.out")" "$(gold "${w%%|*}")"
  done
  as_before "$L" "${SLUGS[@]}"
  for s in "${SLUGS[@]}"; do eq "$L: $s --json has no owner key" "$(jq -c 'has("owner")' "$O/$s.json.out" 2>&1)" false; done
  state live hawthorne; look
  as_before "$M, a live run but no record" "${SLUGS[@]}"
  eq "$M, a live run but no record: --json has no owner key" "$(jq -c 'has("owner")' "$O/ready.json.out" 2>&1)" false

  # ==============================================================================================================
  # R7, R8: attended, with a live run's files beside it
  # ==============================================================================================================
  own attended; look
  as_before "$M, attended" "${SLUGS[@]}"
  json_owner "$M, attended" "[\"attended\",null,null,null,\"${PREFIX}ready\"]"

  # ==============================================================================================================
  # R7, R8: the two run modes, in every state
  # ==============================================================================================================
  for MODE in hawthorne moab; do
    own "$MODE"
    rm -rf "$WORK/before"; cp -R "$ROOT/.agent/status" "$WORK/before"
    for STATE in live prepared stopped crashed finished no-file replaced unreadable; do
      state "$STATE" "$MODE"; look
      L="$M, $MODE, $STATE"
      case "$STATE" in
        live) for s in "${SLUGS[@]}"; do follows "$L" "$MODE" "$STATE" "$s"; done ;;
        prepared|stopped|crashed|finished)
          for s in "${AGENTS[@]}"; do follows "$L" "$MODE" "$STATE" "$s"; done
          as_before "$L" "${USERS[@]}" ;;
        *) as_before "$L" "${SLUGS[@]}" ;;
      esac
      if [[ "$MODE" == hawthorne ]]; then json_owner "$L" "[\"hawthorne\",\"$RUN\",null,null,\"${PREFIX}ready\"]"
      else json_owner "$L" "[\"moab\",\"$RUN\",\"$CAMPAIGN\",\"$STAGE\",\"$PREFIX$CAMPAIGN-s2-ready\"]"; fi
    done
    out=$(diff -r "$WORK/before" "$ROOT/.agent/status" 2>&1); eq "$M, $MODE: reading wrote nothing in the status files" "$out" ''

    # The other places that print the step.
    state live "$MODE"; ask bare --line; ask screen; ask report --report; wait
    L="$M, $MODE, live"
    got bare; code "$L, --line for the repo: exit 0" 0
    has "$L, --line for the repo: nobody has a step" ' next: nobody — '
    if [[ "$MODE" == hawthorne ]]; then has "$L, --line for the repo: names the run" "next: .*$RUN$END"
    else has "$L, --line for the repo: names the campaign" "next: .*$CAMPAIGN$END"; fi
    got screen; code "$L, the bare screen: exit 0" 0
    eq "$L, the bare screen: nobody has a step in any of the six" "$(grep -c '^  next: nobody — ' <<<"$out")" 6
    got report; code "$L, --report: exit 0" 0
    out=$(sed -n '/^\*\*Next\*\*/,/^\*\*Risks/p' <<<"$out")
    has "$L, --report: a next step for ready" 'Spec ready: .'
    hasnt "$L, --report: not the attended step" 'Continue with|Finish review|Waiting on|Clear a blocker|Review the work|Get the pull request|null'
  done
done
finish
