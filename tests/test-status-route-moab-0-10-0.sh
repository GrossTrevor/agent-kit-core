#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and awk
# core-0-10-0-modes T2 (R1, R2, R3, R8, R9): `kit-status route moab <campaign> [--json]` prints the campaign's next step
# and agrees with `moab status`.
#
# Text: "<name>: <step>: <action>", then the notes, indented by two spaces. --json, anywhere: an array of one
# {name, mode, step, action, reasons, notes}, mode "moab". Exit 0 for each step, else 2 with stdout empty.
#
# On both mocks (mocks/web, one repo; mocks/workspace, specs at the workspace root). `moab init` makes the campaign, and
# its stages, approval, check-ins and run files are then written by this test, so no stage runs.
#   - Examples: each row of design.md's campaign table, in the order plan.md's "Defaults taken" gives.
#   - [PROPERTY] R8, R9: over generated campaigns, the step follows from what `moab status` prints afterwards, and
#     nothing was written. Replay a failure with SEED=<the printed seed>; N=<n> sets the campaigns per mock.
# `moab status` records what a run file says, so it always runs after `route`, and R8's sums are taken before it.
# Compared whole: a `yours` action, with a line under `moab status`'s "Waiting on you". Other actions by a few words.
# Not covered, because the spec doesn't settle them: a closed campaign that was never archived, and a campaign of no stages.
# Red before T2, where `moab` is an unknown mode: all but the usage cases.
# Synthetic data only; no git history needed. SHOW=1 prints each answer, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS BRANCH_PREFIX SPECS_TRACKED
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z MOAB_NOW=1796806800  # the same moment
C=demo RUN0=20261207T010000Z RUN1=20261209T010000Z
DEAD_PID=99999999  # above the largest pid a kernel gives
SEED=${SEED:-$(( (RANDOM << 15) | RANDOM ))} N=${N:-24}
[[ "$SEED" =~ ^[0-9]+$ && "$N" =~ ^[0-9]+$ ]] || { echo "Bail out! SEED and N are whole numbers"; exit 2; }
M="" P="" KA="" SD="" ST="" BASE="" MD="" H=""
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
mkdir -p "$HOME/.claude"

# ---- The place ---------------------------------------------------------------------------------------------------------
campaign_md() {  # campaign_md <file>
  cat > "$1" <<'EOF'
# Campaign: Route demo

## Goal
The route demo is done.

## Definition of done
- mock-verify fast passes on the base.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 9
- Hours a night: 2
- USD a night: 3
- USD total: 40

## Stages

### S1: Groundwork
- Covers: route-demo
- Depends on: none
- Exit criteria:
  - the tasks are done and verify passes

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the review.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
place() {  # place <mock>
  local r o sha
  M=$1 P="$WORK/$1" KA="$CORE/tests/mocks/$1/kit/adapter.conf"; H="$P/.agent/hawthorne"
  if [[ "$M" == web ]]; then
    SD=docs/specs; new_git "$P"; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"
    printf '.agent/\n' >> "$P/.git/info/exclude"
  else
    SD=specs; mkdir -p "$P/.wskit" "$P/src"; printf 'BASE_BRANCH=main\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r"; done
  fi
  MD="$P/$SD/$C/campaign.md"
  mkdir -p "$P/$SD/$C" "$P/$SD/drafted" "$P/$SD/old" "$P/$SD/untracked" "$P/$SD/tracked"
  campaign_md "$MD"; cp "$MD" "$WORK/campaign.md"
  cp "$MD" "$P/$SD/drafted/campaign.md"; cp "$MD" "$P/$SD/old/campaign.md"
  for r in untracked tracked; do printf '# Spec\n\nSynthetic.\n' > "$P/$SD/$r/requirements.md"; done
  if [[ "$M" == web ]]; then
    git -C "$P" add .kit docs >/dev/null 2>&1 || setup_bad "git add in $P"
    git -C "$P" commit -q -m 'docs: a synthetic campaign' || setup_bad "git commit in $P"
    # A campaign.md that only its ship branch has.
    git -C "$P" checkout -q -b ship/away || setup_bad "a branch in $P"
    mkdir -p "$P/$SD/away"; cp "$MD" "$P/$SD/away/campaign.md"
    git -C "$P" add docs >/dev/null 2>&1 || setup_bad "git add on ship/away"
    git -C "$P" commit -q -m 'docs: a campaign on its branch' || setup_bad "git commit on ship/away"
    git -C "$P" checkout -q main || setup_bad "back to main in $P"
  fi
  o=$(cd "$P" && KIT_ADAPTER="$KA" "$CORE/bin/kit-status" init tracked --title Tracked 2>&1) || setup_bad "kit-status init ($M): $o"
  o=$(cd "$P" && KIT_ADAPTER="$KA" "$CORE/bin/moab" init "$C" 2>&1) || setup_bad "moab init ($M): $o"
  ST="$P/.agent/moab/$C/campaign.json" BASE="$WORK/base-$M.json"
  sha=$(sha256sum "$MD" | cut -d' ' -f1)
  # Approved, and checked in after the last finish, so nothing waits until a case says so.
  jq --arg sha "$sha" --argjson now "$MOAB_NOW" '.status = "approved" | .approved = {sha: $sha, at: ($now - 400000)}
    | .started = ($now - 390000) | .checkins = [{at: ($now - 600), verdict: "on-track", why: "fine", merged: []}] | .stages = []' \
    "$ST" > "$BASE" || setup_bad "the base state ($M)"
  mkdir -p "$H" "$P/.agent/moab/archive/old" "$P/.agent/moab/archive/gone"
  # Archived: one whose campaign.md is still there, as a close leaves it, and one whose directory was deleted since.
  for r in old gone; do
    jq --arg n "$r" '.name = $n | .status = "closed" | .closed_at = 1796800000' "$BASE" > "$P/.agent/moab/archive/$r/campaign.json" \
      || setup_bad "the archived state ($M)"
  done
}

# ---- States ------------------------------------------------------------------------------------------------------------
# jq: s(<n>; <dep ids>; <status>), as campaign.json keeps it. A finished one is merged; the title is no guide to anything.
STAGE='def s($n; $deps; $status): ($now - 90000 + $n * 3600) as $t | ($status == "finished") as $fin | ($status == "pending") as $pend
  | {id: "S\($n)", title: "moab start demo, S\($n) was stopped mid-stage: check in", covers: [{slug: "route-demo", tasks: null}],
     deps: $deps, stack: [], exit: [{n: 1, text: "verify passes", result: (if $fin then "pass" else null end), note: null}],
     status: $status, run: (if $pend then null elif $fin then $run0 else $run1 end), from: null,
     branches: (if $pend then [] else [{slug: "route-demo", branch: "ship/demo-s\($n)", from: null}] end),
     prepped_at: (if $pend then null else $t - 1800 end),
     started_at: (if $pend or $status == "prepped" then null else $t - 1200 end),
     finished_at: (if $fin then $t else null end), merged_at: (if $fin then $t + 60 else null end),
     outcome: (if $fin then {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0.5,
       used_seconds: 1800, report: ".agent/hawthorne/report-\($run0).md"} else null end), parked_resolved: $fin};
  def due: .checkins = [];
  def edited: .approved.sha = "another";
  def paused: .status = "paused";
  def parked($n): .stages[$n - 1] |= (.outcome.parked = 2 | .parked_resolved = false);
  def unmerged($n): .stages[$n - 1].merged_at = null;
  def failed($s; $why): .preflight = [{at: ($now - 300), stage: $s, ok: false, lines: ["PASS  the tree is clean", "FAIL  " + $why]}];'
runfile() {  # runfile <id> <jq edit>: a stage's run, as `hawthorne init` writes it, then edited
  jq -n --arg id "$1" --arg c "$C" '{schema: 1, id: $id, created: "2026-12-08T20:00:00Z", base: "main", base_sha: null,
    refs_sha: null, approved: null, campaign: {name: $c, stage: "S2"}, budget_seconds: 7200, used_seconds: 0, retries: 3,
    specs: [{slug: "route-demo", title: "Route demo", ship: "ship/demo-s2", from: null, scoped: false, finished: false}],
    tasks: [{slug: "route-demo", id: "T1", status: "pending"}], decisions: [], stop_reason: null, stop_detail: null,
    finished_at: null, segment_started: null, session: null, restarts: 0, log: []} | '"$2" > "$H/run-$1.json" \
    || setup_bad "write run-$1.json"
}
BEGUN='.approved = {at: 1796780000} | .segment_started = 1796780000 | .used_seconds = 60'
# After the last check-in of the base state, so a clock read from the run file or from now both make one due.
OVER="$BEGUN"' | .segment_started = null | .finished_at = "2026-12-09T08:55:00Z" | .tasks[0].status = "done"'
state() {  # state <run: none|new|approved|live|dead|ended|stopped|a damage> <stages> [<jq edit>]
  rm -rf "$H"; mkdir -p "$H"; cp "$WORK/campaign.md" "$MD" || setup_bad "campaign.md ($M)"
  rm -f "$P/.agent/moab/$C/status.md"
  runfile "$RUN0" "$OVER | .stop_reason = \"all-done\""
  printf '%s\n' "$RUN1" > "$H/current"
  case "$1" in
    none) ;;
    new) runfile "$RUN1" . ;;
    approved) runfile "$RUN1" '.approved = {at: 1796780000}' ;;
    live) runfile "$RUN1" "$BEGUN"; printf '%s\n' "$$" > "$H/pid"; touch "$H/alive" ;;
    dead) runfile "$RUN1" "$BEGUN"; printf '%s\n' "$DEAD_PID" > "$H/pid" ;;
    ended) runfile "$RUN1" "$OVER | .stop_reason = \"all-done\"" ;;
    stopped) runfile "$RUN1" "$OVER | .stop_reason = \"stopped\"" ;;
    truncated) printf '{"schema": 1, "id": "%s", "finished_at": nul' "$RUN1" > "$H/run-$RUN1.json" ;;
    empty) : > "$H/run-$RUN1.json" ;;
    list) printf '[]\n' > "$H/run-$RUN1.json" ;;
    *) setup_bad "no run state called $1" ;;
  esac
  jq --argjson now "$MOAB_NOW" --arg run0 "$RUN0" --arg run1 "$RUN1" "$STAGE .stages = [$2] | ${3:-.}" "$BASE" > "$ST" \
    || setup_bad "write the state: $2 | ${3:-.}"
}

# ---- Asking ------------------------------------------------------------------------------------------------------------
sums() { (cd "$P" && find .agent "$SD" -print | sort; find .agent "$SD" -type f -exec cksum {} + | sort); }
ask() {  # ask <command> <args...>: stdout in $out, stderr in $err, exit in $rc
  local x=$1; shift
  out=$(cd "$P" && KIT_ADAPTER="$KA" "$CORE/bin/$x" "$@" 2> "$WORK/err"); rc=$?; err=$(cat "$WORK/err")
  if (( SHOW )); then printf '\n$ %s %s  (%s)\n%s\n%s\nexit %s\n' "$x" "$*" "$M" "$out" "$err" "$rc"; fi
  return 0
}
A="" STEP="" NOTES="" err=""  # the last answer
route() {  # route <label> <name>: both forms, which say the same, and nothing written
  local l="$1 ($M)" n=$2 js rest line
  sums > "$WORK/before"
  ask kit-status route moab "$n" --json; code "$l --json: exit 0" 0; js=$out
  ask kit-status route moab "$n"; code "$l: exit 0" 0
  sums > "$WORK/after"
  line=$out; eq "$l: R8, nothing was written" "$(diff "$WORK/before" "$WORK/after")" ''
  eq "$l --json: one object, its keys, name and mode" "$(jq -c 'if type == "array" then map([keys, .name, .mode]) else type end' <<<"$js" 2>&1)" \
    "[[[\"action\",\"mode\",\"name\",\"notes\",\"reasons\",\"step\"],\"$n\",\"moab\"]]"
  eq "$l --json: reasons and notes are lists of strings" \
    "$(jq -c '.[0] | [.reasons, .notes] | map(type == "array" and all(.[]; type == "string" and . != ""))' <<<"$js" 2>&1)" '[true,true]'
  STEP=$(jq -r '.[0].step' <<<"$js" 2>&1); A=$(jq -r '.[0].action' <<<"$js" 2>&1); NOTES=$(jq -r '.[0].notes[]' <<<"$js" 2>&1)
  out=$js; hasnt "$l --json: the action says something" '"action": ?(""|null)'
  out=$line
  eq "$l: the first line is the JSON's step" "$(head -n1 <<<"$out")" "$n: $STEP: $A"
  rest=$(tail -n +2 <<<"$out")
  eq "$l: a line for each note, indented by two spaces" "$(grep -cE '^  [^ ]' <<<"$rest")" "$(grep -c . <<<"$NOTES")"
  while IFS= read -r line; do
    [[ -z "$line" || "$rest" == *"$line"* ]] || bad "$l: the text has the note '$line'"
  done <<<"$NOTES"
}
is() {  # is <label> <step> <regex of the action>: the last answer
  eq "$1 ($M): the step" "$STEP" "$2"; out=$A; has "$1 ($M): the action" "$3"
}
notes() { out=$NOTES; has "$1 ($M): a note says so" "$2"; }

# The view's lines by their start, since a preflight's line can hold any text.
APPROVE='^approve campaign\.md from your own shell: ' EDITED='^campaign\.md changed since you approved it: '
PAUSED='^the campaign is paused: ' DUE='^check in: ' HALTED='^S[0-9]+ was stopped mid-stage: ' READY='^S[0-9]+ is prepared'
WAITS=""
status() {  # status <label>: `moab status`, only ever after route. WAITS: what it waits for
  ask moab status "$C"; code "$1 ($M): moab status: exit 0" 0
  WAITS=$(awk '/^## / { on = ($0 == "## Waiting on you"); next } on && /^- /' <<<"$out" | sed 's/^- //')
}
case_is() {  # case_is <label> <step> <regex of the action>: the step, then what `moab status` says to it
  local running
  route "$1" "$C"; is "$1" "$2" "$3"; status "$1"
  running=$(grep -cE '^\*\*State:\*\* .*, S[0-9]+ running  ' <<<"$out")
  eq "$1 ($M): R9, working only when moab status has a stage running" "$running" "$([[ "$2" == working ]] && echo 1 || echo 0)"
  case "$2" in
    yours) if grep -qxF -- "$A" <<<"$WAITS"; then ok; else out="action: $A"$'\n'"$WAITS"; bad "$1 ($M): R9, the action is a line of moab status's"; fi ;;
    close) out=$WAITS; hasnt "$1 ($M): R9, no check-in is due" "$DUE" ;;
  esac
}
due() { out=$WAITS; has "$1 ($M): R9, moab status lists the check-in" "$DUE"; }
refuses() {  # refuses <label> <args...>: exit 2, nothing on stdout, a reason on stderr, nothing written
  local l="$1 ($M)"; shift
  sums > "$WORK/before"; ask kit-status "$@"; sums > "$WORK/after"
  code "$l: exit 2" 2; eq "$l: nothing on stdout" "$out" ''
  out=$err; has "$l: says why on stderr" '[a-z]'
  eq "$l: nothing was written" "$(diff "$WORK/before" "$WORK/after")" ''
}

# ---- Examples ----------------------------------------------------------------------------------------------------------
CHECKIN="/moab checkin $C" CLOSE="/moab close $C"
S1='s(1; []; "finished")'
names() {  # the rows that need no live state, and usage
  local l i j want
  state none "$S1, s(2; [\"S1\"]; \"pending\")"
  route 'R3, no such campaign' nosuch; is 'R3, no such campaign' new '/moab plan nosuch'
  for i in untracked tracked; do
    l="R3, a spec's slug, $i"; route "$l" "$i"; is "$l" new .; notes "$l" '[Ss]pec'
  done
  l='campaign.md without state'; route "$l" drafted; is "$l" plan '/moab plan drafted'
  if [[ "$M" == web ]]; then
    l='campaign.md on another branch only'; route "$l" away; is "$l" plan '/moab plan away'; notes "$l" 'ship/away|branch'
  fi
  l='archived, campaign.md still there'; route "$l" old; is "$l" 'done' .
  l='archived, its campaign.md deleted'; route "$l" gone; is "$l" 'done' .
  # The same name again, with live state: the archive no longer speaks for it.
  mkdir -p "$P/.agent/moab/archive/$C"; cp "$P/.agent/moab/archive/old/campaign.json" "$P/.agent/moab/archive/$C/campaign.json" \
    || setup_bad "archive $C"
  case_is 'archived once and live again' checkin "$CHECKIN"
  rm -rf "$P/.agent/moab/archive/$C"

  refuses 'no name' route moab
  refuses 'no name, a flag' route moab --json
  refuses 'two names' route moab "$C" drafted
  refuses 'a name with a dot' route moab demo.two
  refuses 'a name with an underscore' route moab demo_two
  refuses 'a name in capitals' route moab Demo
  refuses 'a path' route moab "../$C"
  refuses 'an unknown flag' route moab "$C" --line
  ask kit-status route moab "$C" --json; want=$out
  has "--json last ($M): an answer" '"moab"'
  for j in 'route --json moab' 'route moab --json'; do
    # shellcheck disable=SC2086  # the arguments, split
    ask kit-status $j "$C"; code "$j $C ($M): exit 0" 0; eq "$j $C ($M): the same" "$out" "$want"
  done
}
steps() {
  local d l NEXT='s(2; ["S1"]; "pending")' PREP='s(2; ["S1"]; "prepped")' HALT='s(2; ["S1"]; "stopped")' GO='s(2; ["S1"]; "running")'
  # ---- working
  l='a stage is running'; state live "$S1, $GO, s(3; [\"S2\"]; \"pending\")" '.status = "running"'; case_is "$l" working 'S2'
  l='running, campaign.md edited'; state live "$S1, $GO" '.status = "running" | edited'; case_is "$l" working 'S2'
  l='running, paused: it is still stopping'; state live "$S1, $GO" paused; case_is "$l" working 'S2'
  l='running, a check-in is due'; state live "$S1, $GO" '.status = "running" | due'; case_is "$l" working 'S2'; due "$l"
  l='running, its supervisor is gone'; state dead "$S1, $GO" '.status = "running"'; case_is "$l" working 'S2'

  # ---- a running stage whose run has ended, before anything recorded it
  l='the run ended by itself'; state ended "$S1, $GO, s(3; [\"S2\"]; \"pending\")" '.status = "running"'
  cp "$ST" "$WORK/state.json"; route "$l" "$C"; is "$l" checkin "$CHECKIN"
  if cmp -s "$WORK/state.json" "$ST"; then ok; else out=$(diff "$WORK/state.json" "$ST"); bad "$l ($M): campaign.json is as it was"; fi
  status "$l"; due "$l"
  eq "$l ($M): moab status is what records it" "$(jq -r '.stages[1].status' "$ST")" finished
  l='the last run ended by itself'; state ended "$S1, $GO" '.status = "running"'; case_is "$l" checkin "$CHECKIN"; due "$l"
  l='the run was stopped'; state stopped "$S1, $GO, s(3; [\"S2\"]; \"pending\")" '.status = "running"'
  cp "$ST" "$WORK/state.json"; route "$l" "$C"; is "$l" yours '^S2 was stopped mid-stage: '
  if cmp -s "$WORK/state.json" "$ST"; then ok; else out=$(diff "$WORK/state.json" "$ST"); bad "$l ($M): campaign.json is as it was"; fi
  status "$l"; eq "$l ($M): R9, the action is moab status's line" "$(grep -E "$HALTED" <<<"$WAITS")" "$A"
  eq "$l ($M): moab status is what records it" "$(jq -r '.stages[1].status' "$ST")" stopped
  l='the run was stopped by a pause'; state stopped "$S1, $GO" paused; case_is "$l" yours "$PAUSED"
  l='the run ended, campaign.md edited'; state ended "$S1, $GO" '.status = "running" | edited'; case_is "$l" yours "$EDITED"; due "$l"

  # ---- yours, for campaign.md, then for a pause
  l='never approved'; state none 's(1; []; "pending")' '.status = "draft" | .approved = null | .started = null | due'; case_is "$l" yours "$APPROVE"
  l='never approved, a check-in due'; state none "$S1, $NEXT" '.approved = null | due'; case_is "$l" yours "$APPROVE"; due "$l"
  l='edited'; state none "$S1, $NEXT" edited; case_is "$l" yours "$EDITED"
  # The real file, not the state's sum: the step has to read campaign.md as it is now.
  l='campaign.md changed on disk'; state none "$S1, $NEXT"; printf '\nOne more line.\n' >> "$MD"; case_is "$l" yours "$EDITED"
  l='campaign.md deleted'; state none "$S1, $NEXT"; rm -f "$MD"; case_is "$l" yours "$EDITED"
  l='edited, a check-in due'; state none "$S1, $NEXT" 'edited | due'; case_is "$l" yours "$EDITED"; due "$l"
  l='edited and paused'; state none "$S1, $NEXT" 'edited | paused'; case_is "$l" yours "$EDITED"
  l='edited, a stage prepared'; state approved "$S1, $PREP" edited; case_is "$l" yours "$EDITED"
  l='edited, every stage finished'; state none "$S1" edited; case_is "$l" yours "$EDITED"
  l='paused'; state none "$S1, $NEXT" paused; case_is "$l" yours "$PAUSED"
  l='paused, a check-in due'; state none "$S1, $NEXT" 'paused | due'; case_is "$l" yours "$PAUSED"; due "$l"
  l='paused, a stage stopped'; state stopped "$S1, $HALT" paused; case_is "$l" yours "$PAUSED"
  l='paused, a stage prepared'; state approved "$S1, $PREP" paused; case_is "$l" yours "$PAUSED"

  # ---- checkin when one is due, then yours for a stage
  l='a check-in is due'; state none "$S1, $NEXT" due; case_is "$l" checkin "$CHECKIN"; due "$l"
  l='a check-in older than the last finish'; state none "$S1, $NEXT" '.checkins[0].at = $now - 200000'; case_is "$l" checkin "$CHECKIN"; due "$l"
  l='a check-in due, a stage prepared'; state approved "$S1, $PREP" due; case_is "$l" checkin "$CHECKIN"; due "$l"
  l='a check-in due, a stage stopped'; state stopped "$S1, $HALT" due; case_is "$l" checkin "$CHECKIN"; due "$l"
  l='a check-in due, every stage finished'; state none "$S1" due; case_is "$l" checkin "$CHECKIN"; due "$l"
  l='a stage stopped'; state stopped "$S1, $HALT"; case_is "$l" yours '^S2 was stopped mid-stage: '
  l='a stage stopped, another prepared'; state stopped "$S1, s(2; [\"S1\"]; \"prepped\"), s(3; [\"S1\"]; \"stopped\")"
  case_is "$l" yours '^S3 was stopped mid-stage: '
  l='prepared, its run not approved'; state new "$S1, $PREP"; case_is "$l" yours "^S2 is prepared: hawthorne approve $RUN1, "
  l='prepared and approved'; state approved "$S1, $PREP"; case_is "$l" yours '^S2 is prepared and approved: '
  # moab status lists these before the prepared stage, and none of them is the user's step here.
  l='prepared, with parked items, an unmerged stage and a failed preflight'
  state approved "$S1, s(2; [\"S1\"]; \"prepped\")" 'parked(1) | unmerged(1) | failed("S2"; "the campaign is paused: check in: S9 is prepared")'
  case_is "$l" yours '^S2 is prepared and approved: '
  out=$WAITS; for d in '^2 parked items from S1' "^merge S1's review" "^S2's preflight failed"; do has "$l ($M): moab status lists more" "$d"; done

  # ---- close, then checkin
  l='every stage finished'; state none "$S1, s(2; [\"S1\"]; \"finished\")"; case_is "$l" close "$CLOSE"
  l='a stage left, none prepared'; state none "$S1, $NEXT"; case_is "$l" checkin "$CHECKIN"
  l='approved, nothing begun'; state none 's(1; []; "pending")' '.started = null | due'; case_is "$l" checkin "$CHECKIN"
  l='nothing prepared, a parked item'; state none "$S1, $NEXT" 'parked(1)'; case_is "$l" checkin "$CHECKIN"
  l='nothing prepared, an unmerged stage'; state none "$S1, $NEXT" 'unmerged(1)'; case_is "$l" checkin "$CHECKIN"
  l="nothing prepared, a failed preflight with the view's words in it"
  state none "$S1, $NEXT" 'failed("S2"; "campaign.md changed since you approved it: moab approve demo")'; case_is "$l" checkin "$CHECKIN"
}
damaged() {
  local d
  for d in truncated empty list; do
    state "$d" "$S1, s(2; [\"S1\"]; \"running\")" '.status = "running"'
    refuses "a running stage's run file is damaged ($d)" route moab "$C"
    refuses "a running stage's run file is damaged ($d), --json" route moab "$C" --json
  done
  for d in '{"schema": 1, "name": "demo", "stages": [' '' '[]' '{}'; do
    state none "$S1"; printf '%s' "$d" > "$ST"
    refuses "campaign.json is damaged ('$d')" route moab "$C"
  done
}

# ---- [PROPERTY] R8, R9 -------------------------------------------------------------------------------------------------
LCG=$SEED
draws() {  # draws <n>: the next n numbers as a JSON array in $DRAWS (an LCG, so a seed replays on any bash)
  local i; DRAWS=""
  for (( i = 0; i < $1; i++ )); do LCG=$(( (LCG * 1103515245 + 12345) & 0x7fffffff )); DRAWS+="${DRAWS:+,}$(( LCG >> 8 ))"; done
  DRAWS="[$DRAWS]"
}
# One to four stages: some finished, then at most one that is prepared, running or stopped, as Moab leaves them, then pending ones.
GEN='def d($k; $m): $r[$k] % $m;
  d(0; 4) as $fin | (if $active == "none" then 0 else 1 end) as $act | ([1 - $fin - $act, 0] | max) as $least
  | (.stages = ([range(1; $fin + 1) | s(.; (if . > 1 then ["S\(. - 1)"] else [] end); "finished")]
      + [range($fin + 1; $fin + 1 + $act) | s(.; (if . > 1 then ["S\(. - 1)"] else [] end); $active)]
      + [range($fin + $act + 1; $fin + $act + 1 + $least + d(1; 2)) | s(.; (if . > 1 then ["S\(. - 1)"] else [] end); "pending")]))
  | .status = (if d(2; 4) == 0 then "paused" elif $active == "running" then "running" else "approved" end)
  | (if d(3; 6) == 0 then edited elif d(3; 6) == 1 then .approved = null else . end)
  | (if d(4; 3) == 0 then due elif d(4; 3) == 1 then .checkins[0].at = $now - 200000 else . end)
  | (if $fin > 0 and d(5; 3) == 0 then parked($fin) else . end)
  | (if $fin > 0 and d(6; 3) == 0 then unmerged($fin) else . end)
  | (if d(7; 4) == 0 then failed("S1"; "the campaign is paused: moab resume demo") else . end)'
expected() {  # expected: the step and, for `yours`, its line, from `moab status --json` in $out
  jq -r --arg approve "$APPROVE" --arg edited "$EDITED" --arg paused "$PAUSED" --arg due "$DUE" --arg halted "$HALTED" --arg ready "$READY" '
    . as $v | def line($re): first($v.waiting[] | select(test($re))) // null;
    if .running then ["working", ""]
    elif line($approve + "|" + $edited) then ["yours", line($approve + "|" + $edited)]
    elif line($paused) then ["yours", line($paused)]
    elif line($due) then ["checkin", ""]
    elif line($halted) then ["yours", line($halted)]
    elif line($ready) then ["yours", line($ready)]
    elif .stages_done == .stages_total then ["close", ""]
    else ["checkin", ""] end | join("\u001f")' <<<"$out"
}
property() {
  local i kind active edit want line l seen="" s
  for (( i = 0; i < N; i++ )); do
    case $(( i % 8 )) in
      0|5) kind=none active=none ;; 1) kind=new active=prepped ;; 2) kind=approved active=prepped ;; 3) kind=live active=running ;;
      4) kind=ended active=running ;; 6) kind=stopped active=running ;; 7) kind=stopped active=stopped ;;
    esac
    draws 8
    edit="$DRAWS as \$r | \"$active\" as \$active | $GEN"
    state "$kind" '' "$edit"
    l="R8, R9 (campaign $i, SEED=$SEED)"
    cp "$ST" "$WORK/state.json"
    route "$l" "$C"
    ask moab status "$C" --json; code "$l ($M): moab status --json: exit 0" 0
    want=$(expected) || setup_bad "read moab status --json (campaign $i, SEED=$SEED)"
    line=${want#*$'\x1f'} want=${want%%$'\x1f'*} seen+=" $want"
    if [[ "$STEP" == "$want" && ( "$want" != yours || "$A" == "$line" ) ]]; then ok; else
      out="got: $STEP: $A"$'\n'"wanted: $want: $line"$'\n'"$(jq -c '{status, approved, checkins, stages: [.stages[] | [.id, .status]]}' "$WORK/state.json")"
      bad "$l ($M): the step is the one moab status's own answer gives"
    fi
  done
  echo "# R8, R9 ($M): SEED=$SEED, $N campaigns:$(for s in working yours checkin close; do printf ' %s %s' "$s" "$(tr ' ' '\n' <<<"$seen" | grep -cx "$s")"; done)"
}

for m in web workspace; do
  place "$m"
  names
  steps
  damaged
  property
done
finish
