#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq
# shellcheck disable=SC2030,SC2031  # each batch runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-headsup T2, R19 [PROPERTY]: random run files and random sets of holds, on scratch checkouts of both mocks.
#   - a task that `next` hands out is in hand, or is pending with its dependencies done and no hold in force on it;
#   - `next` gives the action that the rules below work out, so a hold also never hides work that is free;
#   - with every hold released, `next` gives, byte for byte, what it gives with none placed (the `headsups` key aside);
#   - `task … start` refuses a pending task with exit 3 exactly when a hold in force covers it.
# The rules are worked out here in bash, from R13, R14 and R15, and never with the core's own definition of a hold.
# Left out, because the spec doesn't settle it: a dependency on a task that isn't in the spec, and a start of a task whose
# dependencies aren't done (only its exit for a hold is compared). Stops, checkpoints and damaged lists have examples in
# tests/test-headsup-next-0-10-0.sh.
# HU_SEED changes the seed, HU_N the number of run files for each mock. A failure prints the seed, the case and its run file.
# Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW DECISION_JUDGE_CMD GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC
umask 022
HW="$CORE/bin/hawthorne"
ID=20261221T010000Z NOW=1893456000
SEED=${HU_SEED:-20261230} N=${HU_N:-40} BATCHES=2
if [[ ! "$SEED" =~ ^[0-9]{1,9}$ || ! "$N" =~ ^[1-9][0-9]{0,4}$ ]]; then echo "Bail out! HU_SEED and HU_N are plain numbers"; exit 2; fi
SEED=$((10#$SEED))  # 08 is a number too
# Nothing here starts a session; a stub first on PATH makes sure.
CLI="clau""de"
for t in "$CLI" codex; do
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
cd "$WORK" || exit 2

place() {  # place <mock> <dir>: a kit-enabled checkout with a live run; sets P, A and J
  local r
  A="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ "$1" == web ]]; then
    P="$2/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
  else
    P="$2/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
  fi
  mkdir -p "$P/.agent/hawthorne" || exit 2
  J="$P/.agent/hawthorne/run-$ID.json"
  printf '%s\n' "$ID" > "$P/.agent/hawthorne/current"
  printf '%s\n' '{"permissions": {"allow": []}}' > "$P/.agent/hawthorne/settings.json"
}

# ---- One random run: SPECS, TASKS (both in file order), and what is known of each ----------------------------------------
rnd() { RN=$((RANDOM % $1)); }
generate() {  # generate <late>: 1 is a run near its end, where a stop is likely; few of the others reach one
  local s i n d k h w="" late=$1
  SPECS=() TASKS=() HOLD=() FREED=(); unset STATUS NEEDS WRAPPED; declare -gA STATUS=() NEEDS=() WRAPPED=()
  for s in alpha beta gamma; do
    [[ "$s" != gamma ]] || { rnd 2; (( RN )) || continue; }
    SPECS+=("$s"); rnd 28; WRAPPED[$s]=$((late ? RN < 21 : RN < 4))
    rnd 4; n=$((RN + 1))
    for (( i = 1; i <= n; i++ )); do
      k="$s/T$i"; TASKS+=("$k"); rnd 20; (( late == 0 || RN > 7 )) || RN=$((RN + 11))
      if (( RN < 11 )); then STATUS[$k]=pending; elif (( RN < 13 )); then STATUS[$k]=running
      elif (( RN < 18 )); then STATUS[$k]="done"; else STATUS[$k]=parked; fi
      d=""
      # Any other task of the spec, a later one too: file order is not the order of work
      for (( h = 1; h <= n; h++ )); do if (( h != i )); then rnd 5; if (( RN == 0 )); then d+=" $s/T$h"; fi; fi; done
      NEEDS[$k]=$d
    done
  done
  rnd 6; n=$RN
  for (( i = 0; i < n; i++ )); do
    rnd 10
    if (( RN == 0 )); then w=none; elif (( RN == 1 )); then w=elsewhere/T1
    elif (( RN < 4 )); then rnd ${#SPECS[@]}; w=${SPECS[RN]}
    else rnd ${#TASKS[@]}; w=${TASKS[RN]}; fi
    HOLD+=("$w"); rnd 3; FREED+=($((RN == 0)))
  done
}
write_run() {  # write_run <none|holds|freed>: the run file, with no heads-ups, as generated, or all of them released
  local k i lines="" hs=""
  for k in "${SPECS[@]}"; do lines+="S"$'\t'"$k"$'\t'"${WRAPPED[$k]}"$'\n'; done
  for k in "${TASKS[@]}"; do lines+="T"$'\t'"$k"$'\t'"${STATUS[$k]}"$'\t'"${NEEDS[$k]# }"$'\n'; done
  if [[ "$1" != none ]]; then
    for (( i = 0; i < ${#HOLD[@]}; i++ )); do
      k=${FREED[i]}; [[ "$1" != freed ]] || k=1
      hs+="H"$'\t'"${HOLD[i]}"$'\t'"$k"$'\n'
    done
  fi
  printf '%s%s' "$lines" "$hs" | jq -Rn --arg id "$ID" '
    [inputs | split("\t")] as $l
    | {schema: 1, id: $id, created: "2026-12-21T01:00:00Z", base: "trunk", base_sha: "base0", refs_sha: null, approved: null, campaign: null,
       budget_seconds: 3600, used_seconds: 0, retries: 3, max_usd: null, spent_usd: 0, heartbeat_seconds: 0, delegation: "none",
       specs: [$l[] | select(.[0] == "S") | {slug: .[1], title: .[1], ship: "ship/\(.[1])", from: null, scoped: false, finished: (.[2] == "1"), partial: false}],
       tasks: [$l[] | select(.[0] == "T") | (.[1] | split("/")) as $k
         | {slug: $k[0], id: $k[1], goal: "goal of \(.[1])", size: "S", deps: [.[3] | split(" ")[] | select(. != "") | split("/")[1]], verify: "true",
            status: .[2], attempts: 0, failures: [], parked: null, branch: null, verify_line: null, started: null, finished: null}],
       pinned: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null, session: null, restarts: 0,
       safety: null, log: []}
    | [$l[] | select(.[0] == "H")] as $h
    | if ($h | length) == 0 then . else .headsups = [$h | to_entries[] | (.value[1] | split("/")) as $w
        | {id: "H-\(.key + 1)", at: "2026-12-21T01:00:00Z", text: "synthetic", expect_base_move: false, shown_at: null,
           hold: (if .value[1] == "none" then null else {slug: $w[0], task: ($w[1] // null)} end),
           released_at: (if .value[2] == "1" then "2026-12-21T01:30:00Z" else null end)}] end' > "$J" || { echo "Bail out! can't write a run file"; exit 2; }
}

# ---- The rules ---------------------------------------------------------------------------------------------------------
covered() {  # covered <spec>/<task>: some heads-up that isn't released holds this task, or its whole spec
  local i
  for (( i = 0; i < ${#HOLD[@]}; i++ )); do
    if [[ "${FREED[i]}" == 0 && ( "${HOLD[i]}" == "$1" || "${HOLD[i]}" == "${1%/*}" ) ]]; then return 0; fi
  done
  return 1
}
may_run() {  # may_run <spec>/<task>: in hand, whatever holds it; or waiting for nothing and held by nobody
  local d
  case "${STATUS[$1]}" in running) return 0 ;; pending) ;; *) return 1 ;; esac
  for d in ${NEEDS[$1]}; do if [[ "${STATUS[$d]}" != "done" ]]; then return 1; fi; done
  if covered "$1"; then return 1; fi
  return 0
}
work_out() {  # sets WANT: the first open spec with a task that may run, or with finished work to wrap up; else a stop
  local s k any all
  for s in "${SPECS[@]}"; do
    [[ "${WRAPPED[$s]}" == 0 ]] || continue
    any=no all=yes
    for k in "${TASKS[@]}"; do
      [[ "${k%/*}" == "$s" ]] || continue
      if may_run "$k"; then WANT="task $k ${STATUS[$k]}"; return; fi
      if [[ "${STATUS[$k]}" == "done" ]]; then any=yes; else all=no; fi
    done
    if [[ "$any" == yes ]]; then WANT="spec $s complete=$all"; return; fi
  done
  all=yes; for k in "${TASKS[@]}"; do [[ "${STATUS[$k]}" == "done" ]] || all=no; done
  if [[ "$all" == yes ]]; then WANT="stop all-done"; else WANT="stop all-parked"; fi
}

# ---- The cases ---------------------------------------------------------------------------------------------------------
hwx() {  # hwx <args...>: stdout in $ANS, all of it in $out, the exit in $rc
  ANS=$(cd "$P" && env -u HAWTHORNE_RUN KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" timeout 60 "$HW" "$@" 2>"$C/se" </dev/null); rc=$?
  out="$ANS"$'\n'"$(cat "$C/se")"
  if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}
failed() { out="$(jq -c '{specs: [.specs[] | [.slug, .finished]], tasks: [.tasks[] | [.slug, .id, .status, .deps]], headsups: [.headsups[]? | [.hold, .released_at]]}' "$C/case.json")"$'\n'"$out"; bad "$1"; }
batch() {  # batch <mock> <number>
  local m=$1 b=$2 c L got k placed pend turned=0 nt=0 ns=0 np=0 nh=0
  local -a SPECS TASKS HOLD FREED; C="$WORK/$m-$b"
  mkdir -p "$C"; place "$m" "$C"
  for (( c = b; c <= N; c += BATCHES )); do
    # Each case has its own seed, so one can be found again whatever the batches are
    RANDOM=$(( (SEED * 31 + c * 977 + (${#m} * 7919)) % 32768 ))
    generate $((c % 8 < 2)); work_out; L="R19 ($m, seed $SEED, case $c)"
    write_run holds; cp "$J" "$C/case.json"
    hwx next; if [[ "$rc" == 0 ]]; then ok; else failed "$L: next exits 0, not $rc"; fi
    got=$(jq -r 'if .action == "task" then "task \(.spec)/\(.task) \(if .resuming then "running" else "pending" end)"
      elif .action == "spec" then "spec \(.spec) complete=\(if .complete then "yes" else "no" end)" else "\(.action) \(.reason)" end' <<<"$ANS" 2>&1)
    if [[ "$got" == task\ * ]]; then
      k=${got#task }; k=${k% *}
      if [[ -n "${STATUS[$k]:-}" ]] && may_run "$k"; then ok; else failed "$L: handed out $k, which is held, waits for another task, or isn't open"; fi
    fi
    if [[ "$got" == "$WANT" ]]; then ok; else failed "$L: next gives '$got', wanted '$WANT'"; fi
    case "$WANT" in task*) nt=$((nt + 1)) ;; spec*) ns=$((ns + 1)) ;; *) np=$((np + 1)) ;; esac
    placed=$(jq -c 'del(.headsups)' <<<"$ANS" 2>&1)

    write_run none; hwx next; got=$ANS
    [[ "$placed" == "$got" ]] || turned=$((turned + 1))
    write_run freed; hwx next; ANS=$(jq -c 'del(.headsups)' <<<"$ANS" 2>&1)
    if [[ "$ANS" == "$got" ]]; then ok; else out="released: $ANS"$'\n'"none placed: $got"; failed "$L: every hold released is as none placed"; fi

    pend=(); for k in "${TASKS[@]}"; do [[ "${STATUS[$k]}" != pending ]] || pend+=("$k"); done
    (( ${#pend[@]} > 0 )) || continue
    k=${pend[RANDOM % ${#pend[@]}]}
    write_run holds; hwx task "${k%/*}" "${k#*/}" start
    if covered "$k"; then
      nh=$((nh + 1))
      if [[ "$rc" == 3 ]] && cmp -s "$C/case.json" "$J"; then ok; else failed "$L: start of the held $k is exit 3 and changes nothing (exit $rc)"; fi
    elif [[ "$rc" == 0 && "$(jq -r --arg k "$k" '.tasks[] | select("\(.slug)/\(.id)" == $k) | .status' "$J")" == running ]]; then ok
    else failed "$L: start of $k, which nothing holds, runs (exit $rc)"; fi
  done
  printf '%s %s %s %s %s %s %s\n' "$pass" "$fail" "$turned" "$nt" "$ns" "$np" "$nh" > "$C.sum"
}

echo "# R19: seed $SEED, $N run files for each mock"
for m in web workspace; do
  for (( b = 1; b <= BATCHES; b++ )); do ( pass=0 fail=0; batch "$m" "$b" ) > "$WORK/$m-$b.out" 2>&1 & done
done
wait
turned=0 nt=0 ns=0 np=0 nh=0
for m in web workspace; do
  for (( b = 1; b <= BATCHES; b++ )); do
    cat "$WORK/$m-$b.out"
    if read -r p f a1 a2 a3 a4 a5 2>/dev/null < "$WORK/$m-$b.sum"; then
      pass=$((pass + p)) fail=$((fail + f)) turned=$((turned + a1)) nt=$((nt + a2)) ns=$((ns + a3)) np=$((np + a4)) nh=$((nh + a5))
    else out=$(tail -n 5 "$WORK/$m-$b.out"); bad "batch $m $b ended before its last case"; fi
  done
done
echo "# R19: $nt tasks, $ns specs and $np stops wanted; a hold turned $turned answers; $nh starts of a held task"
# Fewer than 40 run files may miss a kind; the default never may, or the property says nothing.
if (( N >= 40 )); then
  out="$nt $ns $np $turned $nh"
  if (( nt > 0 && ns > 0 && np > 0 && turned >= 5 && nh >= 5 )); then ok; else bad "R19 (seed $SEED): the cases reach every kind of answer, and holds that matter"; fi
fi
finish
