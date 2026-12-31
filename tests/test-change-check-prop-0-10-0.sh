#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold text the shell must not expand
# core-0-10-0-change T1, R7 [PROPERTY]: for any acyclic plan, the change check's second note names exactly the tasks from
# which the first task can't be reached.
# The model walks the deps from each task, as the requirement puts it. Most plans go straight to pc_notes; a few on each
# mock go through `kit-status --check` and `hawthorne questions`.
# The first task may have deps too, and then the first note is there as well. What it may name besides the first task is
# what that task depends on, and in an acyclic plan none of those reaches it: the set of names is the same.
# Left out, because the spec doesn't settle it: ids given twice, and a first task whose dep isn't in the plan.
# CC_SEED changes the seed, CC_N the number of plans. A failure prints the seed, the case and its Task index.
# Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME BASH_ENV GIT_DIR GIT_WORK_TREE SPECS_TRACKED CHECK_WORKSPACE_REPOS
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD XDG_STATE_HOME BRANCH_PREFIX
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-01-01T00:00:00Z
umask 022
SEED=${CC_SEED:-20261231} N=${CC_N:-150} SLUG=shape-demo
if [[ ! "$SEED" =~ ^[0-9]{1,9}$ || ! "$N" =~ ^[1-9][0-9]{0,4}$ ]]; then echo "Bail out! CC_SEED and CC_N are plain numbers"; exit 2; fi
SEED=$((10#$SEED))  # 08 is a number too

# ---- A random acyclic plan: IDS in the table's order, DEPS by id ------------------------------------------------------------
declare -A DEPS=()
IDS=()
POOL=(T1 T2 T3 T10 T11 T1.1 T1a t1 X-1 A_2 B7 T100)  # each could be taken for another by a careless match
shuffle() {  # shuffle <word>...: into $SHUFFLED
  local i j t; SHUFFLED=("$@")
  for (( i = $# - 1; i > 0; i-- )); do j=$((RANDOM % (i + 1))); t=${SHUFFLED[i]}; SHUFFLED[i]=${SHUFFLED[j]}; SHUFFLED[j]=$t; done
}
generate() {
  local n i j dense; local -a order
  n=$((RANDOM % 9 + 1)); dense=$((RANDOM % 4 + 2))
  shuffle "${POOL[@]}"; order=("${SHUFFLED[@]:0:n}")
  DEPS=()
  # A task may only wait for one before it in `order`, so there is no cycle; the table's own order is another one.
  for (( i = 0; i < n; i++ )); do
    DEPS[${order[i]}]=""
    for (( j = 0; j < i; j++ )); do (( RANDOM % dense )) || DEPS[${order[i]}]+=" ${order[j]}"; done
  done
  # Half the time the first row is the root of it all, as a plan that follows the shape has it.
  if (( RANDOM % 2 )); then shuffle "${order[@]:1}"; IDS=("${order[0]}" ${SHUFFLED[@]+"${SHUFFLED[@]}"}); else shuffle "${order[@]}"; IDS=("${SHUFFLED[@]}"); fi
  # An id that isn't in the plan leads nowhere. The first task gets none.
  for i in ${IDS[@]+"${IDS[@]:1}"}; do (( RANDOM % 12 )) || DEPS[$i]+=" Z9"; done
}
index() {  # the Task index of the plan, with the deps written in each way a plan may
  local id d w sep
  printf '## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
  for id in "${IDS[@]}"; do
    d=""
    for w in ${DEPS[$id]}; do case $((RANDOM % 3)) in 0) sep=", " ;; 1) sep="," ;; *) sep=" " ;; esac; d+="${d:+$sep}$w"; done
    if [[ -z "$d" ]]; then if (( RANDOM % 2 )); then d=-; else d=none; fi; fi
    printf '| %s | S | %s | - | a synthetic goal |\n' "$id" "$d"
  done
}

# ---- R7, in this file's own words ----------------------------------------------------------------------------------------------
reaches() {  # reaches <task>: walking from it along the deps, the first task is met
  local d
  if [[ "$1" == "${IDS[0]}" ]]; then return 0; fi
  for d in ${DEPS[$1]-}; do if reaches "$d"; then return 0; fi; done
  return 1
}
work_out() {  # sets WANT: the tasks that never meet it, sorted
  local id; WANT=""
  for id in "${IDS[@]}"; do reaches "$id" || WANT+="$id"$'\n'; done
  WANT=$(sort <<<"${WANT%$'\n'}")
}
named() {  # named <text>: the plan's ids in it as whole words, but for the first task's, sorted
  local w id
  while IFS= read -r w; do
    w=${w%.}
    for id in "${IDS[@]:1}"; do [[ "$id" != "$w" ]] || printf '%s\n' "$id"; done
  done < <(grep -oE '[A-Za-z0-9._/-]+' <<<"$1") | sort -u
}
judge() {  # judge <label> <what was printed>
  local got; got=$(named "$2")
  if [[ "$got" == "$WANT" ]]; then ok; else out="named: ${got//$'\n'/ }"$'\n'"wanted: ${WANT//$'\n'/ }"$'\n'"$2"$'\n'"$PLAN"; bad "$1"; fi
  if [[ -z "$WANT" && -z "${DEPS[${IDS[0]}]}" ]]; then
    if [[ -z "$2" ]]; then ok; else out="$2"$'\n'"$PLAN"; bad "$1: a plan that follows the shape has no note"; fi
  fi
}
REQ='# Shape demo'$'\n\n''**Type:** change'$'\n\n''## Tests this changes'$'\n\n''none'

echo "# R7: seed $SEED, $N plans"
# ---- Straight to pc_notes ---------------------------------------------------------------------------------------------------------
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
notes_of() {  # notes_of <plan>: in a subshell, since the core's libraries set names of their own
  (export CORE_HOME=$CORE
    for l in adapter common plan-pins plan-change; do
      # shellcheck source=/dev/null
      . "$CORE/lib/$l.sh" || exit 90
    done
    pc_notes "$1" "$REQ") 2>/dev/null
}
some=0 none=0 first=0
for (( c = 1; c <= N; c++ )); do
  RANDOM=$(( (SEED * 31 + c * 977) % 32768 ))  # each case has its own seed, so one can be found again
  generate; PLAN=$'# Plan\n\n'$(index); work_out
  if [[ -n "$WANT" ]]; then some=$((some + 1)); else none=$((none + 1)); fi
  [[ -z "${DEPS[${IDS[0]}]}" ]] || first=$((first + 1))
  got=$(notes_of "$PLAN"); rc=$?; out=$PLAN
  code "R7 (seed $SEED, case $c): pc_notes exits 0" 0
  judge "R7 (seed $SEED, case $c)" "$got"
done
echo "# $some plans with a task to name, $none with none, $first whose first task has deps"
if (( N < 100 || (some > N / 10 && none > N / 10 && first > N / 10) )); then ok; else out=""; bad "the plans are of every kind"; fi

# ---- A few through both commands, on both mocks --------------------------------------------------------------------------------------
for m in web workspace; do
  export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf"
  P="$WORK/$m"
  if [[ "$m" == web ]]; then D="$P/docs/specs/$SLUG"; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
  else D="$P/specs/$SLUG"; new_git "$P/src/pkga" trunk; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"; fi
  mkdir -p "$D"; printf '%s\n' "$REQ" > "$D/requirements.md"
  (cd "$P" && "$CORE/bin/kit-status" init "$SLUG") >/dev/null 2>&1 || { echo "Bail out! kit-status init in $P"; exit 2; }
  for (( c = 1; c <= 6; c++ )); do
    RANDOM=$(( (SEED * 31 + c * 1409 + ${#m}) % 32768 ))
    generate; PLAN=$'# Plan\n\n'$(index); work_out; printf '%s\n' "$PLAN" > "$D/plan.md"
    run env -C "$P" timeout 60 "$CORE/bin/kit-status" --check "$SLUG"; text=$out
    # The status file knows no task, so any id in a note is the change check's; the MISMATCH about that has none.
    judge "R7 ($m, seed $SEED, case $c), --check" "$(grep "^note      $SLUG: " <<<"$text")"
    run env -C "$P" timeout 60 "$CORE/bin/hawthorne" questions "$SLUG"; text=$out
    judge "R7 ($m, seed $SEED, case $c), questions" "$(grep -vE '^(questions: .*)?$' <<<"$text")"
  done
done
finish
