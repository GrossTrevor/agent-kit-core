#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and jq programs
# core-0-10-0-modes T1, R7 and R8 [PROPERTY], with R4: `kit-status route attended|hawthorne demo` over mixes of phase, files,
# tasks, an open decision, owner record and run state, on both mocks. The examples are in test-status-route-0-10-0.sh.
#
# The model says only what the requirements settle, so a case may be anything else that it doesn't forbid:
#   R7  a spec in `drafting` never gets `plan`, `work`, `prep`, `start` or `resume`.
#   R4  a live run that covers the spec gives `working`, whatever the rest is, and whichever record there is.
#   R8  every name and every byte under .agent/ and the specs directory is the same before and after.
#   R1  exit 0 with one step from the fixed list; or exit 2 with stdout empty, and that only when a file is damaged.
# Left out on purpose, because the spec doesn't settle them: which of the other steps a case gets, a live run whose file
# doesn't list the spec that names it as owner, and a begun run that isn't the current one while a supervisor is going.
# PROP_N: cases per mock (default 100). PROP_SEED: the seed. A failure prints both and the case. Synthetic data only; no
# git history needed. SHOW=1 prints each case, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z
export KIT_STATUS_NOW=2026-11-20T09:00:00Z GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
RUN=20261118T200000Z OTHER_RUN=20261117T200000Z
DEAD_PID=99999999  # above the largest pid a kernel gives
JOBS=6 PROP_N=${PROP_N:-100} PROP_SEED=${PROP_SEED:-20261228}
[[ "$PROP_N" =~ ^[0-9]{1,5}$ && "$PROP_SEED" =~ ^[0-9]{1,9}$ ]] || { echo "PROP_N and PROP_SEED are numbers" >&2; exit 2; }
echo "# seed $PROP_SEED, $PROP_N cases a mock"
STEPS=' new done working yours spec refused start resume plan work prep '

setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
# Not $RANDOM: bash changed its generator in 5.1, and a seed has to mean the same cases everywhere.
LCG=$PROP_SEED PICK=""
pick() {  # pick <value>...: one of them, into PICK
  LCG=$(( (LCG * 1103515245 + 12345) % 2147483648 ))
  PICK=$(( (LCG / 65536) % $# + 1 )); PICK=${!PICK}
}

template() {  # template <mock>: the place that every case copies: demo with all its files, T1's branch unmerged, nothing committed
  local r d t="$WORK/template/$1" ka="$CORE/tests/mocks/$1/kit/adapter.conf" specs=specs repo o
  if [[ "$1" == web ]]; then
    # The spec stays uncommitted: kit-status would read a deleted file from the base.
    specs=docs/specs repo=$t; new_git "$t"; mkdir -p "$t/.kit"; printf 'BASE_BRANCH=main\n' > "$t/.kit/mock.conf"
    printf '.agent/\n' >> "$t/.git/info/exclude"
  else
    repo=$t/src/pkgb; mkdir -p "$t/.wskit" "$t/src"; printf 'BASE_BRANCH=main\n' > "$t/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$t/src/$r"; done
  fi
  if ! { git -C "$repo" checkout -qb task/T1 && printf 'work\n' > "$repo/work.txt" && git -C "$repo" add work.txt \
    && git -C "$repo" commit -qm 'feat(T1): synthetic' && git -C "$repo" checkout -q main; }; then setup_bad "T1's branch in $repo"; fi
  d="$t/$specs/demo"; mkdir -p "$d"
  printf '# Demo\n\nSynthetic.\n' | tee "$d/requirements.md" "$d/design.md" > "$d/tasks.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | S | T1 | - | write the synthetic output |' \
    '| T3 | S | - | - | show the synthetic total |' > "$d/plan.md"
  printf '%s\n' '### D-0: Which synthetic reader comes first?  [blocks: T2]  [reversible: yes]' \
    '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
    '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
    '**Recommendation:** A because it is cheaper. Confidence: high.' \
    '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
    '**Timeline impact:** none.' > "$WORK/brief.md"
  for r in 'init demo --title Demo' 'sync demo' "decision add demo --file $WORK/brief.md --by test-writer"; do
    # shellcheck disable=SC2086  # the arguments, split
    o=$(cd "$t" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$ka" "$KS" $r 2>&1) || setup_bad "kit-status $r in $t: $o"
  done
}

runfile() {  # runfile <dir> <id> <mode> <slug> <jq edit>: as `hawthorne init` writes it, then edited
  jq -n --arg id "$2" --arg m "$3" --arg s "$4" '{schema: 1, id: $id, created: "2026-11-18T20:00:00Z", base: "main", base_sha: null,
    refs_sha: null, approved: null, campaign: (if $m == "moab" then {name: "c-night", stage: "S2"} else null end), budget_seconds: 28800,
    used_seconds: 0, retries: 3, specs: [{slug: $s, title: $s, ship: ("x/" + $s), from: null, scoped: false, finished: false}],
    tasks: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null, session: null,
    restarts: 0, log: []} | '"$5" > "$1/run-$2.json"
}
sums() { (cd "$1" && find .agent "$2" -print | sort && find .agent "$2" -type f -exec cksum {} + | sort); }

# one <n> <mock> <mode> <form> <phase> <files> <plan> <t1> <t2> <t3> <t1 branch> <decision> <owner> <owner's run> <run> <run's mode>:
# builds the case in a place of its own and asks. What it leaves: $WORK/case/<n>/{out,err,rc,before,after}
one() {
  local n=$1 mock=$2 mode=$3 form=$4 phase=$5 files=$6 plan=$7 t1=$8 t2=$9 t3=${10} br=${11} dec=${12} owner=${13} orun=${14} st=${15} rmode=${16}
  local c="$WORK/case/$n" p="$WORK/case/$n/place" specs=specs f h x
  local -a flag=()
  [[ "$mock" != web ]] || specs=docs/specs
  mkdir -p "$c" && cp -R "$WORK/template/$mock" "$p" || return 1
  for f in requirements design tasks; do [[ "$files" == *"${f:0:1}"* ]] || rm "$p/$specs/demo/$f.md" || return 1; done
  [[ "$plan" == plan ]] || rm "$p/$specs/demo/plan.md" || return 1
  [[ "$dec" == open ]] || rm "$p/$specs/demo/decisions.md" || return 1
  f="$p/.agent/status/demo.json"
  jq --arg phase "$phase" --arg plan "$plan" --arg br "$br" --arg o "$owner" --arg r "$orun" --arg at "$SETUP" \
    --argjson st "{\"T1\": \"$t1\", \"T2\": \"$t2\", \"T3\": \"$t3\"}" '.phase = $phase
    | .tasks |= (if $plan != "plan" then [] else map(.status = $st[.id]
        | .branch = (if .id == "T1" and $br == "branch" then "task/T1" else null end)
        | .started = (if .status == "pending" then null else $at end) | .finished = (if .status == "done" then $at else null end)
        | .reason = (if .status == "blocked" then "a synthetic blocker" else null end)) end)
    | if $o == "none" then . else .owner = ({mode: $o} + (if $o == "attended" then {} else {run: $r} end)
        + (if $o == "moab" then {campaign: "c-night", stage: "S2"} else {} end) + {branch: "x/demo", since: $at}) end' \
    "$f" > "$c/status" && cp "$c/status" "$f" && rm "$c/status" || return 1
  h="$p/.agent/hawthorne"
  if [[ "$st" != none ]]; then
    mkdir -p "$h"; printf '%s\n' "$RUN" > "$h/current"
    case "$st" in
      live|elsewhere) x=demo; [[ $st == live ]] || x=another
        runfile "$h" "$RUN" "$rmode" "$x" '.segment_started = 1795032000 | .used_seconds = 60' || return 1
        printf '%s\n' "$$" > "$h/pid"; touch "$h/alive" ;;
      prepared) runfile "$h" "$RUN" "$rmode" demo . || return 1 ;;
      stopped|finished) x=stopped; [[ $st == stopped ]] || x=complete
        runfile "$h" "$RUN" "$rmode" demo ".used_seconds = 900 | .finished_at = \"2026-11-19T04:00:00Z\" | .stop_reason = \"$x\"" || return 1 ;;
      crashed) runfile "$h" "$RUN" "$rmode" demo '.used_seconds = 60' || return 1
        printf '%s\n' "$DEAD_PID" > "$h/pid"; touch -d "@$(( $(date +%s) - 7200 ))" "$h/alive" ;;
      bad-run) printf '{"finished_at": nul' > "$h/run-$RUN.json"; printf '%s\n' "$$" > "$h/pid"; touch "$h/alive" ;;
      bad-current) rm "$h/current"; mkdir "$h/current"; runfile "$h" "$RUN" "$rmode" demo '.used_seconds = 60' || return 1
        printf '%s\n' "$$" > "$h/pid"; touch "$h/alive" ;;
      bad-status) printf '{"schema": 1, "phase": "' > "$f" ;;
      *) return 1 ;;
    esac
  fi
  [[ "$form" == text ]] || flag=(--json)
  sums "$p" "$specs" > "$c/before" || return 1
  (cd "$p" && KIT_ADAPTER="$CORE/tests/mocks/$mock/kit/adapter.conf" exec "$KS" route "$mode" demo ${flag[@]+"${flag[@]}"}) > "$c/out" 2> "$c/err"
  x=$?
  sums "$p" "$specs" > "$c/after" || return 1
  [[ -n "${KEEP:-}" ]] || rm -rf "$p"
  echo "$x" > "$c/rc"  # last: its absence says that the case wasn't built
}

template web; template workspace
CASES=() RUNS=0
for MOCK in web workspace; do
  for (( i = 0; i < PROP_N; i++ )); do
    pick attended hawthorne; mode=$PICK
    pick text json; form=$PICK
    pick drafting drafting drafting drafting drafting drafting approved planned in-progress review verified handoff pr-open merged deployed closed; phase=$PICK
    pick rdt rdt rdt rd r rt dt ''; files=$PICK
    pick plan plan none; plan=$PICK
    pick pending in_progress blocked 'done' 'done'; t1=$PICK
    pick pending in_progress blocked 'done'; t2=$PICK
    pick pending in_progress 'done'; t3=$PICK
    pick branch none none; br=$PICK
    pick open none none; dec=$PICK
    pick none attended hawthorne hawthorne moab moab; owner=$PICK
    pick none live live live prepared prepared stopped stopped crashed finished elsewhere bad-run bad-current bad-status; st=$PICK
    pick hawthorne moab; rmode=$PICK
    pick "$RUN" "$RUN" "$RUN" "$OTHER_RUN"; orun=$PICK  # the other run has no file: it is gone
    # A record and its own run's file agree on the mode, and on the spec.
    if [[ "$owner" == hawthorne || "$owner" == moab ]] && [[ "$orun" == "$RUN" ]]; then
      rmode=$owner; [[ "$st" != elsewhere ]] || orun=$OTHER_RUN
    fi
    CASES+=("$MOCK $mode $form $phase files=${files:--} $plan $t1 $t2 $t3 $br decision=$dec owner=$owner/$orun run=$st/$rmode")
    while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
    one "$RUNS" "$MOCK" "$mode" "$form" "$phase" "$files" "$plan" "$t1" "$t2" "$t3" "$br" "$dec" "$owner" "$orun" "$st" "$rmode" 2> "$WORK/one-$RUNS.err" &
    RUNS=$((RUNS + 1))
  done
done
wait

drafts=0 lives=0
for (( n = 0; n < RUNS; n++ )); do
  c="$WORK/case/$n" l="seed $PROP_SEED, case $n: ${CASES[n]}"
  [[ -f "$c/rc" ]] || { out=$(cat "$WORK/one-$n.err"); bad "$l: the case couldn't be built"; continue; }
  read -r _ mode form phase _ <<<"${CASES[n]}"; st=${CASES[n]##* run=}; st=${st%/*}
  rc=$(cat "$c/rc"); stdout=$(cat "$c/out")
  if [[ "$form" == json ]]; then
    step=$(jq -r 'if type == "array" and length == 1 and .[0].name == "demo" then .[0].step else "?" end' <<<"$stdout" 2>/dev/null) || step="?"
  else step=$(head -n1 <<<"$stdout"); [[ "$step" == 'demo: '*': '* ]] && { step=${step#demo: }; step=${step%%: *}; } || step="?"; fi
  if (( SHOW )); then printf '%s: exit %s, %s\n' "$l" "$rc" "$step"; fi
  out="$stdout"$'\n'"$(cat "$c/err")"
  case "$rc" in
    0) if [[ -n "$step" && "$STEPS" == *" $step "* ]]; then ok; else bad "$l: R1, no step from the list ('$step')"; fi ;;
    2) if [[ "$st" == bad-* && -z "$stdout" ]]; then ok; else bad "$l: R1, exit 2 on state that can be read, or with text on stdout"; fi ;;
    *) bad "$l: R1, exit $rc" ;;
  esac
  if [[ "$phase" == drafting ]]; then
    drafts=$((drafts + 1))
    case "$step" in plan|work|prep|start|resume) bad "$l: R7, an unapproved spec got '$step'" ;; *) ok ;; esac
  fi
  if [[ "$st" == live ]]; then
    lives=$((lives + 1))
    if [[ "$rc $step" == '0 working' ]]; then ok; else bad "$l: R4, a live run gave '$step' (exit $rc)"; fi
  fi
  if cmp -s "$c/before" "$c/after"; then ok; else out=$(diff "$c/before" "$c/after"); bad "$l: R8, something was written"; fi
done
# A generator that stops making the cases that matter would pass everything.
if (( PROP_N >= 100 )); then
  out="$drafts drafting, $lives live, of $RUNS"
  if (( drafts >= 40 && lives >= 20 )); then ok; else bad "the cases cover R7 and R4"; fi
fi
finish
