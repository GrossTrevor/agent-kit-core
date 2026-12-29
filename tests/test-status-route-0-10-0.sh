#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and jq programs
# core-0-10-0-modes T1 (R1-R6, R21, R24; D-1 A): `kit-status route attended|hawthorne <slug>... [--json]` prints the next
# step of a spec for a mode. The properties (R7, R8) are in test-status-route-prop-0-10-0.sh, `route moab` in T2's file.
#
# Text: "<name>: <step>: <action>" a name, then the take-over check's reasons and the notes, indented by two spaces.
# --json, anywhere: an array of {name, mode, step, action, reasons, notes}; reasons and notes are arrays of strings, [] for
# none. Exit 0 when each name got a step, `new` and `refused` too; else 2 with stdout empty, whichever name it was.
#
# One scratch place for each mock (mocks/web, one repo with prefix ship/; mocks/workspace, repos under src/ with prefix
# feature/) holds the specs that SLUGS lists. Each state writes their owner records and the run files in S3's shapes.
# What is compared whole: `yours` (kit-status <slug> --json's action), `spec` and `work` (the view's step with no run in
# it), `prep`, `start`, `resume`, `working`, and the reasons (kit-status set ... start's). The rest only by a few words.
# Red before T1: all but the usage cases and the outputs of today, which are held here for a prepared run.
# Synthetic data only; no git history needed. SHOW=1 prints each answer, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z STARTED=2026-11-15T00:00:00Z NEW=2026-11-17T09:00:00Z NOW=2026-11-20T09:00:00Z
export KIT_STATUS_NOW=$NOW GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
RUN=20261118T200000Z CAMPAIGN=c-night STAGE=S2
DEAD_PID=99999999  # above the largest pid a kernel gives
JOBS=6

# bare    drafting, files missing      written  drafting, all three files   okayed  approved, no plan
# mapped  planned                      ready    in progress, T2 can start   again   in review, no review yet
# early   handed off, T2 unfinished    proven   verified                    shut    closed
# asks    an open decision             stuck    a blocked task              quest   the reviewer asks
# ended   handed off                   sent     its PR is open              landed  merged
SLUGS=(bare written okayed mapped ready again early proven shut asks stuck quest ended sent landed)
YOURS=(written asks stuck quest ended sent landed)

M="" ROOT="" KA="" PREFIX="" SPECS="" SHIP="" SPEC="" REV="" H="" RT2="" O="$WORK/out"
mkdir -p "$O" "$WORK/base"
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
st() {  # st <args...>: a kit-status write the setup needs, on SETUP's date
  local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $* in $ROOT: $o"
}
g() { local r=$1; shift; git -C "$r" "$@" >/dev/null 2>&1 || setup_bad "git $* in $r"; }

# ---- The place ---------------------------------------------------------------------------------------------------------
DONE='def done($ids): .tasks |= map(if .id | IN($ids[]) then .status = "done" | .started = $at | .finished = $at else . end);'
REASON='a synthetic blocker: 100%s, 5%d \n \033 "quoted" $(id) `id`'  # a printf format or an eval would change it
edit() {  # edit <slug> <jq args...>: its status file through jq
  local f="$ROOT/.agent/status/$1.json"; shift
  jq "$@" "$f" > "$WORK/edit.json" || setup_bad "edit $f"
  cp "$WORK/edit.json" "$f" || setup_bad "write $f"
}
spec() {  # spec <slug> <jq edit> [<file>...]: a spec with those files, its status file edited
  local s=$1 e=$2 d="$ROOT/$SPECS/$1" f; shift 2
  mkdir -p "$d"
  for f in "$@"; do printf '# Spec\n\nSynthetic.\n' > "$d/$f.md"; done
  if [[ " $* " == *' plan '* ]]; then
    printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
      '| T1 | S | - | - | read the synthetic input |' '| T2 | S | T1 | - | write the synthetic output |' > "$d/plan.md"
  fi
  st init "$s" --title "Spec $s"; st sync "$s"
  edit "$s" --arg at "$SETUP" --arg reason "$REASON" "$DONE $e"
}
place() {  # place <mock>
  local r all='requirements design tasks plan'
  M=$1 ROOT="$WORK/$1" KA="$CORE/tests/mocks/$1/kit/adapter.conf"; H="$ROOT/.agent/hawthorne"
  if [[ "$M" == web ]]; then
    PREFIX=ship/ SPECS=docs/specs SHIP=mw-ship SPEC=mw-spec REV=mw-reviewer RT2=$ROOT
    new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"
  else
    PREFIX=feature/ SPECS=specs SHIP=ws-ship SPEC=spec REV=reviewer RT2=$ROOT/src/pkgb
    mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$ROOT/src/$r"; done
  fi
  spec bare . requirements
  spec written . requirements design tasks
  spec okayed '.phase = "approved"' requirements design tasks
  # shellcheck disable=SC2086  # a list of names
  {
    spec mapped '.phase = "planned"' $all
    spec ready '.phase = "in-progress" | done(["T1"])' $all
    spec again '.phase = "review" | done(["T1", "T2"])' $all
    spec early '.phase = "handoff" | done(["T1"])' $all
    spec proven '.phase = "verified" | done(["T1", "T2"])' $all
    spec shut '.phase = "closed" | done(["T1", "T2"])' $all
    spec asks '.phase = "planned"' $all
    spec stuck '.phase = "in-progress" | .tasks[0] |= (.status = "blocked" | .reason = $reason)' $all
    spec quest '.phase = "review" | done(["T1", "T2"]) | .links.review = ".agent/review/quest.md"' $all
    spec ended '.phase = "handoff" | done(["T1", "T2"])' $all
    spec sent '.phase = "pr-open" | done(["T1", "T2"])' $all
    spec landed '.phase = "merged" | done(["T1", "T2"])' $all
  }
  mkdir -p "$ROOT/.agent/review"; printf 'spec-question\n\nSynthetic.\n' > "$ROOT/.agent/review/quest.md"
  printf '%s\n' '### D-0: Which synthetic reader comes first?  [blocks: merge]  [reversible: yes]' \
    '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
    '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
    '**Recommendation:** A because it is cheaper. Confidence: high.' \
    '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
    '**Timeline impact:** none.' > "$WORK/brief.md"
  st decision add asks --file "$WORK/brief.md" --by test-writer
  # Beside them: a directory nobody tracks yet, and a campaign's.
  mkdir -p "$ROOT/$SPECS/loose" "$ROOT/$SPECS/$CAMPAIGN"
  printf '# Loose\n\nSynthetic.\n' > "$ROOT/$SPECS/loose/requirements.md"
  printf '# Campaign: a synthetic one\n' > "$ROOT/$SPECS/$CAMPAIGN/campaign.md"
  if [[ "$M" == web ]]; then
    g "$ROOT" add .kit docs; g "$ROOT" commit -qm 'docs: the synthetic specs'
    # Only on their ship branches: one that nobody tracks, one that is tracked and waits for its approval.
    st init branched --title 'Spec branched'
    for r in away branched; do
      g "$ROOT" checkout -qb "ship/$r"; mkdir -p "$ROOT/$SPECS/$r"
      for f in requirements design tasks; do printf '# Away\n\nSynthetic.\n' > "$ROOT/$SPECS/$r/$f.md"; done
      g "$ROOT" add docs; g "$ROOT" commit -qm "docs($r): spec"; g "$ROOT" checkout -q main
    done
  fi
  rm -rf "$WORK/base/$M"; cp -R "$ROOT/.agent/status" "$WORK/base/$M" || setup_bad "keep the status files"
}

# ---- The record and the run --------------------------------------------------------------------------------------------
own() {  # own <hawthorne|moab|attended|none>: every spec's record, on status files as the place made them
  local s
  for s in "${SLUGS[@]}"; do
    jq --arg m "$1" --arg p "$PREFIX" --arg r "$RUN" --arg c "$CAMPAIGN" --arg g "$STAGE" 'if $m == "none" then . else
      (if $m == "moab" then $p + $c + "-s2-" + .slug else $p + .slug end) as $b
      | .owner = ({mode: $m} + (if $m == "attended" then {} else {run: $r} end)
        + (if $m == "moab" then {campaign: $c, stage: $g} else {} end) + {branch: $b, since: "2026-11-14T20:00:00Z"}) end' \
      "$WORK/base/$M/$s.json" > "$ROOT/.agent/status/$s.json" || setup_bad "write $s's record"
  done
}
runfile() {  # runfile <id> <mode> <jq edit>: a run over all the specs, as `hawthorne init` writes it, then edited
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
state() {  # state <name> <mode>: the run's files
  rm -rf "$H"; [[ "$1" != none ]] || return 0
  mkdir -p "$H"; printf '%s\n' "$RUN" > "$H/current"
  case "$1" in
    live) runfile "$RUN" "$2" "$BEGUN"; supervisor alive ;;
    elsewhere) runfile "$RUN" "$2" "$BEGUN | .specs |= map(.slug = \"not-\" + .slug)"; supervisor alive ;;  # live, on other specs
    prepared) runfile "$RUN" "$2" . ;;
    stopped) runfile "$RUN" "$2" "$OVER | .stop_reason = \"stopped\"" ;;
    crashed) runfile "$RUN" "$2" "$BEGUN"; supervisor dead ;;
    finished) runfile "$RUN" "$2" "$OVER | .stop_reason = \"complete\"" ;;
    damaged) printf '{"schema": 1, "id": "%s", "finished_at": nul' "$RUN" > "$H/run-$RUN.json"; supervisor alive ;;
    # A directory, because root reads a file whatever its mode.
    no-current) runfile "$RUN" "$2" "$BEGUN"; supervisor alive; rm -f "$H/current"; mkdir "$H/current" ;;
    *) setup_bad "no state called $1" ;;
  esac
}

# ---- Asking ------------------------------------------------------------------------------------------------------------
ask() {  # ask <name> <args...>: kit-status in the background, JOBS at most; $O/<name>.out, .err and .rc
  local n=$1; shift
  while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
  { (cd "$ROOT" && KIT_ADAPTER="$KA" exec "$KS" "$@") > "$O/$n.out" 2> "$O/$n.err"; echo $? > "$O/$n.rc"; } &
}
got() { out=$(cat "$O/$1.out" 2>/dev/null); rc=$(cat "$O/$1.rc" 2>/dev/null); }
look() {  # look <slug>...: both modes, as text and as JSON, and the spec's own view
  local s m
  rm -f "$O"/*
  for s in "$@"; do
    for m in attended hawthorne; do ask "$s.$m.text" route "$m" "$s"; ask "$s.$m.json" route "$m" "$s" --json; done
    ask "$s.view" "$s" --json
  done
  wait
}
view_action() { jq -r '.next.action' "$O/$1.view.out" 2>&1; }
A="" NOTES="" REASONS=""  # the last answer's action, notes and reasons, a line each
step() {  # step <label> <mode> <slug> <step>: that step in both forms, with the same action, reasons and notes
  local l="$1: route $2 $3" n="$3.$2" rest line
  got "$n.json"; code "$l --json: exit 0" 0
  eq "$l --json: one object with the six keys" "$(jq -c 'if type == "array" then map(keys) else type end' <<<"$out" 2>&1)" \
    '[["action","mode","name","notes","reasons","step"]]'
  eq "$l --json: the name, the mode and the step" "$(jq -r '.[0] | "\(.name) \(.mode) \(.step)"' <<<"$out" 2>&1)" "$3 $2 $4"
  eq "$l --json: reasons and notes are lists of strings" "$(jq -c '.[0] | [.reasons, .notes] | map(type == "array" and all(.[]; type == "string" and . != ""))' <<<"$out" 2>&1)" '[true,true]'
  A=$(jq -r '.[0].action' <<<"$out" 2>&1)
  REASONS=$(jq -r '.[0].reasons[]' <<<"$out" 2>&1); NOTES=$(jq -r '.[0].notes[]' <<<"$out" 2>&1)
  hasnt "$l --json: the action says something" '"action": ?(""|null)'
  got "$n.text"; code "$l: exit 0" 0
  if (( SHOW )); then printf '%s\n%s\n' "$l" "$out"; fi
  eq "$l: the first line is the JSON's step" "$(head -n1 <<<"$out")" "$3: $4: $A"
  rest=$(tail -n +2 <<<"$out")
  eq "$l: a line for each reason and note" "$(grep -c . <<<"$rest")" "$(grep -c . <<<"$REASONS"$'\n'"$NOTES")"
  eq "$l: each indented by two spaces" "$(grep -vE '^  [^ ]|^$' <<<"$rest")" ''
  while IFS= read -r line; do
    line=${line#note: }
    [[ -z "$line" || "$rest" == *"$line"* ]] || bad "$l: the text has '$line'"
  done <<<"$REASONS"$'\n'"$NOTES"
  [[ "$4" == refused ]] || eq "$l: no reasons without a refusal" "$REASONS" ''
}
does() { step "$1" "$2" "$3" "$4"; eq "$1: route $2 $3: the action" "$A" "$5"; }  # does <label> <mode> <slug> <step> <action>
notes() { out=$NOTES; has "$1" "$2"; }                                                # notes <label> <regex>, of the last answer
yours() {  # yours <label> <slug>...: in both modes, the action that kit-status <slug> --json has
  local l=$1 s m; shift
  for s in "$@"; do for m in attended hawthorne; do does "$l" "$m" "$s" yours "$(view_action "$s")"; done; done
}
base_step() {  # base_step <slug>: the agent's step with no run in it, as 0.9.1 has it
  case "$1" in
    bare) echo "/$SPEC bare (finish the spec)" ;;
    mapped) echo "/$SHIP mapped (start T1)" ;;
    ready) echo "/$SHIP ready (start T2)" ;;
    early) echo "/$SHIP early (start T2)" ;;
    again) echo "/$SHIP again (run $REV)" ;;
    proven) echo "/$SHIP proven (hand off)" ;;
  esac
}
attended() {  # attended <label> <slug>: an approved spec's step in attended mode
  if [[ "$2" == okayed ]]; then step "$1" attended okayed plan; out=$A; has "$1: route attended okayed: planning" '[Pp]lan'
  else does "$1" attended "$2" work "$(base_step "$2")"; fi
}
prep() { does "$1" hawthorne "$2" prep "/hawthorne prep $2"; }
refuses() {  # refuses <label> <name> <args...>: exit 2, nothing on stdout, a reason on stderr
  local l=$1 n=$2; shift 2
  got "$n"; code "$l: exit 2" 2; eq "$l: nothing on stdout" "$out" ''
  out=$(cat "$O/$n.err"); has "$l: says why on stderr" '[a-z]'
}
sums() { (cd "$ROOT" && find .agent "$SPECS" -print | sort; find .agent "$SPECS" -type f -exec cksum {} + | sort); }

gold() { awk -v w="@@ $1" '/^@@ / { on = ($0 == w); next } on' "$WORK/gold.txt" | sed "s#<P>#$PREFIX#g; s#<RUN>#$RUN#g"; }
# R21: `ready` with a run of hawthorne's prepared, as 0.10.0-S4 prints it.
cat > "$WORK/gold.txt" <<'GOLD'
@@ web --check ready
MISMATCH  ready: T1 marked done, but no branch was recorded and no commit named '(T1)' exists on ship/ready
note      repo: no passing mock-verify run in this checkout yet
CHECK: 1 mismatch, 1 note (1 spec)
@@ workspace --check ready
note      repo: git checks not run in multi-repo-workspace mode: task commits, branches and merges are for you to confirm
CHECK: 0 mismatches, 1 note (1 spec)
@@ ready --line
ready: tasks in progress · 1/2 tasks · next: you — hawthorne start (run <RUN> is prepared)
@@ ready
ready — Spec ready
Phase: tasks in progress    Progress: 1/2 tasks    Last activity: 10 days ago
Next: you — hawthorne start (run <RUN> is prepared)

Tasks, in DAG order:
  done     T1  S  read the synthetic input
  pending  T2  S  write the synthetic output  after T1
Critical path: T2 (1 point left)

Milestones:
  none set
  forecast basis: no forecast: only 16 tasks finished over 1 days in the last 28 days; it takes 5 over 3

Decisions:
  none

Files:
  review: .agent/review/<P>ready.md (not written yet)
  evidence: .agent/evidence/<P>ready.md (not written yet)
GOLD

# ---- The help ----------------------------------------------------------------------------------------------------------
run "$KS" --help; code "--help: exit 0" 0
has "--help lists route, its modes and --json" '^#   kit-status route .*attended.*hawthorne.*--json'
range=$(grep -oE '`kit-status` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | grep -oE '[0-9]+,[0-9]+')
eq "AGENTS.md's range for kit-status prints the help" "$(sed -n "${range:-1,1}p" "$KS")" "$out"

for MOCK in web workspace; do
  place "$MOCK"

  # ==============================================================================================================
  # R1, R6: no record and no run. Each row of design.md's table that needs neither.
  # ==============================================================================================================
  own none; state none; L="$M, no record"
  sums > "$WORK/before"
  look "${SLUGS[@]}"
  does "$L" attended bare spec "$(base_step bare)"; does "$L" hawthorne bare spec "$(base_step bare)"
  yours "$L" "${YOURS[@]}"
  for s in okayed mapped ready again early proven; do
    attended "$L" "$s"; eq "$L: route attended $s: no notes" "$NOTES" ''
    prep "$L" "$s"; eq "$L: route hawthorne $s: no notes" "$NOTES" ''
  done
  for m in attended hawthorne; do step "$L" "$m" shut 'done'; done
  # The view's own words, so that a change of both at once shows.
  eq "$L: written waits for its approval" "$(view_action written)" 'read the spec and approve it (then: kit-status mark written approved)'
  eq "$L: asks waits for its decision" "$(view_action asks)" '/decide asks (1 open, first D-1)'
  eq "$L: stuck waits for its blocker" "$(view_action stuck)" "unblock T1: $REASON"
  eq "$L: quest waits for the reviewer's question" "$(view_action quest)" "answer the reviewer's spec question: .agent/review/quest.md"
  eq "$L: sent waits for the merge" "$(view_action sent)" 'merge the PR, then: kit-status mark sent merged'

  # ==============================================================================================================
  # R3: no spec; a directory with no status file; a campaign's; a spec only on its ship branch
  # ==============================================================================================================
  names=(nosuch loose "$CAMPAIGN"); [[ "$M" == workspace ]] || names+=(away branched)
  look "${names[@]}"
  for m in attended hawthorne; do
    step "$L" "$m" nosuch new
    does "$L" "$m" loose spec 'kit-status init loose && kit-status sync loose'
    step "$L, a campaign's name" "$m" "$CAMPAIGN" new; notes "$L: route $m $CAMPAIGN: a note says what it is" '[Cc]ampaign'
    if [[ "$M" == web ]]; then
      does "$L, only on its ship branch" "$m" away spec 'kit-status init away && kit-status sync away'
      does "$L, only on its ship branch" "$m" branched yours "$(view_action branched)"
    fi
  done

  # ==============================================================================================================
  # R2: usage. R1: several names, and --json anywhere
  # ==============================================================================================================
  rm -f "$O"/*
  U=('|' 'an unknown mode|weekly ready' 'no name|attended' 'no name|hawthorne' 'only a flag|--json' 'no name, a flag|hawthorne --json'
    'two names|attended ready okayed' 'a bad slug|attended Ready!' 'a path|attended ../ready' 'a bad second slug|hawthorne ready Ready!'
    'repo|attended repo' 'repo|hawthorne repo' 'repo second|hawthorne ready repo' 'an unknown flag|attended ready --line'
    'an unknown flag|hawthorne --all ready')
  # shellcheck disable=SC2086  # the arguments, split
  for i in "${!U[@]}"; do ask "u$i" route ${U[i]#*|}; done
  ask many route hawthorne ready nosuch asks shut; ask many.json route hawthorne ready nosuch asks shut --json
  ask j1 route --json hawthorne ready; ask j2 route hawthorne --json ready; ask j3 route hawthorne ready --json
  ask j4 route hawthorne ready --json okayed
  wait
  for i in "${!U[@]}"; do refuses "$M: route ${U[i]#*|} (${U[i]%%|*})" "u$i"; done
  got many; code "$M: four names: exit 0" 0
  eq "$M: four names: a line each, in the order given" "$(grep -v '^  ' <<<"$out" | sed -E 's/^([^:]*: [^:]*): .*/\1/')" \
    $'ready: prep\nnosuch: new\nasks: yours\nshut: done'
  got many.json; code "$M: four names --json: exit 0" 0
  eq "$M: four names --json: an object each, in the order given" "$(jq -c 'map([.name, .step, .mode])' <<<"$out" 2>&1)" \
    '[["ready","prep","hawthorne"],["nosuch","new","hawthorne"],["asks","yours","hawthorne"],["shut","done","hawthorne"]]'
  got j3; want=$out; eq "$M: --json last: an object" "$(jq -r '.[0].step' <<<"$out" 2>&1)" prep
  for i in j1 j2; do got "$i"; code "$M: --json first or between: exit 0" 0; eq "$M: --json first or between: the same" "$out" "$want"; done
  got j4; eq "$M: --json between two names" "$(jq -c 'map(.name)' <<<"$out" 2>&1)" '["ready","okayed"]'
  sums > "$WORK/after"; eq "$M: nothing was written" "$(diff "$WORK/before" "$WORK/after")" ''

  # An action is data: no control character reaches the screen.
  edit stuck '.tasks[0].reason = "one\ntwo\tthree\u001b[31m four"'
  look stuck
  for m in attended hawthorne; do
    got "stuck.$m.text"; code "$M, a reason with control characters: route $m: exit 0" 0
    eq "$M, a reason with control characters: route $m: one line" "$(grep -c '' <<<"$out")" 1
    has "$M, a reason with control characters: route $m: the step" '^stuck: yours: unblock T1: one.two.three.*four$'
    eq "$M, a reason with control characters: route $m: none left" "$(tr -d '\n' <<<"$out" | tr -dc '[:cntrl:]' | wc -c | tr -d ' ')" 0
    got "stuck.$m.json"; eq "$M, a reason with control characters: route $m --json: none left" "$(jq -c '.[0].action | test("[[:cntrl:]]")' <<<"$out" 2>&1)" false
  done

  # ==============================================================================================================
  # R4: a live run
  # ==============================================================================================================
  for rec in hawthorne moab; do
    if [[ $rec == hawthorne ]]; then busy="run $RUN is working on it, nothing to start"
    else busy="stage $STAGE of the campaign $CAMPAIGN is working on it, nothing to start"; fi
    own "$rec"; state live "$rec"; look bare written okayed ready asks shut
    for s in bare written okayed ready asks shut; do
      eq "$M, $rec's live run: kit-status $s --json says it" "$(view_action "$s")" "$busy"
      for m in attended hawthorne; do does "$M, $rec's live run" "$m" "$s" working "$busy"; done
    done
    # Only `current` names it: the run was resumed after another mode took the spec, or there is no record.
    for o in attended none; do
      own "$o"; look bare ready asks shut
      for s in bare ready asks shut; do for m in attended hawthorne; do
        does "$M, record $o, $rec's live run in current" "$m" "$s" working "$busy"
      done; done
    done
    state elsewhere "$rec"; look ready asks
    attended "$M, $rec's live run on other specs" ready; prep "$M, $rec's live run on other specs" ready
    yours "$M, $rec's live run on other specs" asks
  done

  # ==============================================================================================================
  # A run that isn't live: asked in its own mode, and in the other
  # ==============================================================================================================
  NAMED="$RUN|$CAMPAIGN"
  for rec in hawthorne moab; do
    own "$rec"
    for s in prepared stopped crashed finished; do
      L="$M, $rec's $s run"
      state "$s" "$rec"; look bare "${YOURS[@]}" okayed ready
      yours "$L" "${YOURS[@]}"
      for m in attended hawthorne; do does "$L" "$m" bare spec "$(base_step bare)"; done
      for n in okayed ready; do
        attended "$L" "$n"; [[ $s == finished ]] || notes "$L: route attended $n: a note names the run" "$NAMED"
        case "$rec $s" in
          'hawthorne prepared') does "$L" hawthorne "$n" start "hawthorne start (run $RUN is prepared)" ;;
          'hawthorne stopped'|'hawthorne crashed') does "$L" hawthorne "$n" resume "hawthorne resume $RUN" ;;
          *) prep "$L" "$n"; [[ $s == finished ]] || notes "$L: route hawthorne $n: a note names the run" "$NAMED" ;;
        esac
        if [[ "$rec" == hawthorne && $s != finished ]]; then
          eq "$L: $n: kit-status --json has the same action" "$A" "$(view_action "$n")"
        fi
      done
    done
  done
  # B-328: attended has it, and the run in `current` still covers it.
  own attended
  for s in prepared stopped; do
    state "$s" hawthorne; look ready
    attended "$M, attended's, a $s run in current" ready; notes "$M, attended's, a $s run in current: a note names the run" "$RUN"
  done

  # ==============================================================================================================
  # R21: what kit-status prints today, with a prepared run in it
  # ==============================================================================================================
  own hawthorne; state prepared hawthorne; rm -f "$O"/*
  ask screen; ask detail ready; ask line ready --line; ask json ready --json; ask check --check ready; ask report --report --no-record
  wait
  for w in 'ready|detail' 'ready --line|line' "$M --check ready|check"; do
    eq "$M: kit-status ${w%%|*} is as it was" "$(cat "$O/${w#*|}.out")" "$(gold "${w%%|*}")"
  done
  # Of the longer ones, what they say of ready.
  START="hawthorne start (run $RUN is prepared)"
  got json; eq "$M: ready --json's step is as it was" "$(jq -cS .next <<<"$out" 2>&1)" \
    "{\"action\":\"$START\",\"owner\":\"you\",\"plain\":\"Start the unattended run that is prepared.\"}"
  got screen; eq "$M: the screen's block for ready is as it was" "$(sed -n '/^ready  /,/^$/p' <<<"$out")" \
    "ready  tasks in progress  [#####-----] 1/2 tasks  last activity 10 days ago"$'\n'"  next: you — $START"
  got report; eq "$M: --report's next step for ready is as it was" "$(sed -n '/^\*\*Next/,/^\*\*Risks/p' <<<"$out" | grep '^- Spec ready:')" \
    '- Spec ready: Start the unattended run that is prepared.'

  # ==============================================================================================================
  # R5: the take-over check refuses, with its own reasons; neighbours that it lets through
  # ==============================================================================================================
  own moab; state none
  taken() {  # taken <label> <regex>...: ready is refused in both modes, for the reasons set ... start has
    local l="$M, $1" m re want; shift
    want=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" set ready task T2 start 2>&1 >/dev/null); rc=$?
    code "$l: control: set ... start refuses" 2
    want=$(tail -n +2 <<<"$want" | grep -v '^note: ')
    look ready asks
    for m in attended hawthorne; do
      step "$l" "$m" ready refused
      eq "$l: route $m: the reasons of set ... start" "$REASONS" "$want"
      out=$REASONS; for re in "$@"; do has "$l: route $m: says it" "$re"; done
    done
    yours "$l, but it waits on the user" asks
  }
  task() {  # task <id> <status> <branch>: of ready
    edit ready --arg i "$1" --arg s "$2" --arg b "$3" --arg at "$STARTED" '.tasks |= map(if .id != $i then . else
      .status = $s | .branch = $b | .started = $at | .finished = (if $s == "done" then $at else null end) end)'
  }
  work_on() {  # work_on <branch> <subject>: a commit on a new branch of RT2
    g "$RT2" checkout -qb "$1" main; printf '%s\n' "$2" > "$RT2/work.txt"; g "$RT2" add work.txt
    GIT_AUTHOR_DATE=$NEW GIT_COMMITTER_DATE=$NEW git -C "$RT2" commit -qm "$2" || setup_bad "commit '$2'"
    g "$RT2" checkout -q main
  }
  work_on task/T1 'feat(T1): synthetic'; task T1 'done' task/T1
  re=(T1 task/T1); [[ "$M" == web ]] || re+=(src/pkgb)  # R24: only the second repo has the branch
  taken "T1 is done on an unmerged branch" "${re[@]}"
  if [[ "$M" == workspace ]]; then out=$REASONS; hasnt "$M: the repo without the branch isn't named" 'src/pkga'; fi
  g "$RT2" merge -q --no-ff -m 'Merge task/T1' task/T1
  look ready; attended "$M, T1's branch is merged" ready; prep "$M, T1's branch is merged" ready

  work_on task/T2 'feat(T2): synthetic'; task T2 in_progress task/T2
  look ready
  for m in attended hawthorne; do
    if [[ $m == attended ]]; then does "$M, T2 in progress, no worktree" attended ready work 'finish T2'
    else prep "$M, T2 in progress, no worktree" ready; fi
    notes "$M, T2 in progress, no worktree: route $m: the check's note" 'ready T2 was in progress, with no work for it in a worktree'
  done
  g "$RT2" worktree add -q "$WORK/wt-$M" task/T2
  taken "T2's worktree holds work" T2 "wt-$M"
  g "$RT2" worktree remove --force "$WORK/wt-$M"

  # An owner record that can't be read says nothing about who has it, whichever mode asks.
  own none
  for bad_owner in '{"mode": "someone", "branch": "x"}' '{"mode": "hawthorne", "branch": "x"}' '"attended"'; do
    edit ready --argjson o "$bad_owner" '.owner = $o'
    taken "the owner record is $bad_owner" 'owner record'
  done

  # ==============================================================================================================
  # Can't tell: `refused` when another mode has the spec, else exit 2; a good name beside it prints nothing either
  # ==============================================================================================================
  for s in damaged no-current; do
    L="$M, run files: $s"
    own hawthorne; state "$s" hawthorne; rm -f "$O"/*
    look ready; ask same route hawthorne ready; ask same.json route hawthorne ready --json; wait
    step "$L, hawthorne's" attended ready refused; out=$REASONS; has "$L: route attended ready: names the run" "$RUN"
    refuses "$L, hawthorne's: route hawthorne ready" same; refuses "$L, hawthorne's: route hawthorne ready --json" same.json
    for o in none attended; do
      own "$o"; rm -f "$O"/*
      ask att route attended ready; ask att.json route attended ready --json
      if [[ $o == none ]]; then ask haw route hawthorne ready; fi
      wait
      refuses "$L, record $o: route attended ready" att; refuses "$L, record $o: route attended ready --json" att.json
      if [[ $o == none ]]; then refuses "$L, record $o: route hawthorne ready" haw; fi
    done
  done
  own none; state none
  f="$ROOT/.agent/status/okayed.json"
  for w in 'not JSON|not json' 'empty|' 'cut short|{"schema": 1, "slug": "okayed", "phase": "appr' 'a list|[]' \
    'an unknown phase|phase' 'no phase|null'; do
    case "${w#*|}" in
      phase) edit okayed '.phase = "paused"' ;;
      null) cp "$WORK/base/$M/okayed.json" "$f"; edit okayed 'del(.phase)' ;;
      *) printf '%s' "${w#*|}" > "$f" ;;
    esac
    rm -f "$O"/*
    ask att route attended okayed; ask haw route hawthorne okayed; ask json route hawthorne okayed --json
    ask first route hawthorne okayed ready; ask second route hawthorne ready okayed; ask second.json route hawthorne ready okayed --json
    wait
    for n in att haw json first second second.json; do refuses "$M, the status file is ${w%%|*}, $n" "$n"; done
    cp "$WORK/base/$M/okayed.json" "$f"
  done
done
finish
