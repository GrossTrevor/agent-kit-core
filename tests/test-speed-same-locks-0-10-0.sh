#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold code for another shell
# core-suite-speed T3.5 (R11-R13): a command that finds the state lock busy tries again sooner and gives up at the same
# 10 s, for kit-status (lock_acquire) and hawthorne (hw_lock). A `sleep` first on PATH notes its argument and returns at
# once, and can free the lock or send a signal at a chosen wait, so nothing here depends on timing. The schedule itself
# isn't pinned: only the first wait, the longest one and the sum. Moab's lock is out of scope. No git history needed.
set -uo pipefail
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" KIT_STATUS_NOW=2026-11-26T08:00:00Z CORE
bail() { echo "Bail out! $1" >&2; rm -rf "$WORK"; exit 2; }

R="$WORK/repo" S="$WORK/stub" LK="$WORK/lk"; export LK
REAL_MV=$(command -v mv) REAL_RM=$(command -v rm); export REAL_MV REAL_RM
mkdir -p "$S/wait" "$S/hold" "$S/gone" "$LK"
OTHER='someone else'

# ---- The stand-ins ----------------------------------------------------------------------------------------------
# sleep: runs $LK/wait-<n> at wait n. Past 1000 waits it kills a caller that would never give up.
cat > "$S/wait/sleep" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$LK/waits"
mapfile -t w < "$LK/waits"
if [[ -f "$LK/wait-${#w[@]}" ]]; then . "$LK/wait-${#w[@]}"; fi
if (( ${#w[@]} >= 1000 )); then kill -s KILL "$(<"$LK/pid")"; fi
exit 0
SH
# mv: both tools move the new state into place under their lock, so the first mv is a moment when it is held.
cat > "$S/hold/mv" <<'SH'
#!/usr/bin/env bash
if [[ ! -e "$LK/held" ]]; then cat "$LOCK" > "$LK/held" 2>&1; if [[ -f "$LK/hold" ]]; then . "$LK/hold"; fi; fi
exec "$REAL_MV" "$@"
SH
# rm: the lock goes, another holder takes it at once, and a signal arrives before the caller has gone on.
cat > "$S/gone/rm" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do
  [[ "$a" == "$LOCK" && ! -e "$LK/gone" ]] || continue
  "$REAL_RM" "$@"; echo 'someone else' > "$LOCK"; : > "$LK/gone"; kill -s TERM "$(<"$LK/pid")"; exit 0
done
exec "$REAL_RM" "$@"
SH
chmod +x "$S"/*/*

# ---- One repo with a spec and a run -----------------------------------------------------------------------------
plan() {  # plan <prefix>: eight tasks
  local i
  printf '# Plan\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
  for (( i = 1; i <= 8; i++ )); do printf '| %sT%d | S | - | - | task %d |\n' "$1" "$i" "$i"; done
}
{ new_git "$R" && mkdir -p "$R/.kit" "$R/docs/specs/locky" "$R/.agent/hawthorne" \
  && printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf" && plan A > "$R/docs/specs/locky/plan.md"; } > "$WORK/log" 2>&1 \
  || bail "no repo: $(cat "$WORK/log")"
cd "$R" || exit 2
# A lock left behind here is a finding for the checks below, so it must not stop the setup.
{ kit-status init locky && rm -f .agent/status/.lock && kit-status sync locky && rm -f .agent/status/.lock; } > "$WORK/log" 2>&1 || bail "no status: $(cat "$WORK/log")"
jq -n '{schema: 1, id: "r1", base: "main", tasks: [], specs: [], log: [], decisions: [], headsups: [],
  stop_reason: null, stop_detail: null}' > .agent/hawthorne/run-r1.json
echo r1 > .agent/hawthorne/current

use() {  # use <kit-status|hawthorne>: the command that takes its lock, and where its state is
  T=$1
  case "$T" in
    kit-status) STATE="$R/.agent/status/locky.json" LOCK="$R/.agent/status/.lock"
      HINT="another kit-status holds $LOCK. If none is running, the user can remove it:"
      CMD=(kit-status set locky task AT1 start) DONE='any(.tasks[]; .id == "AT1" and .status == "in_progress")' ;;
    hawthorne) STATE="$R/.agent/hawthorne/run-r1.json" LOCK="$R/.agent/hawthorne/.lock"
      HINT="another hawthorne holds $LOCK. If none is running, remove it:"
      CMD=(hawthorne halt other --detail synthetic) DONE='.stop_reason == "other"' ;;
  esac
  export LOCK
  [[ -f "$WORK/$T.json" ]] || cp "$STATE" "$WORK/$T.json"
}
fresh() { rm -rf "$LOCK" "$LK"; mkdir -p "$LK"; cp "$WORK/$T.json" "$STATE"; }
busy() { echo "$OTHER" > "$LOCK"; }
at_wait() { printf '%s\n' "$2" >> "$LK/wait-$1"; }  # at_wait <n> <code>
free='"$REAL_RM" -f "$LOCK"'
# An INT goes to the whole group, as Ctrl-C does: bash goes on after one that its running child survives.
send() { if [[ "$1" == INT ]]; then echo 'kill -s INT -- "-$(<"$LK/pid")"'; else echo "kill -s $1 \"\$(<\"\$LK/pid\")\""; fi; }
# call <stub dir>...: runs CMD in its own process group with the stubs first on PATH; sets rc, out, err and waits.
# The suite starts its files in the background, where INT is ignored and a bash can't undo that, hence env.
call() {
  local p="" d; for d in "$@"; do p+="$S/$d:"; done
  ( exec setsid env --default-signal=TERM,INT,HUP PATH="$p$PATH" \
      bash -c 'echo "$$" > "$LK/pid"; exec "$@"' _ "${CMD[@]}" ) > "$LK/out" 2> "$LK/err" < /dev/null &
  wait "$!" 2>/dev/null; rc=$?
  err=$(cat "$LK/err"); out=$(cat "$LK/out" "$LK/err")
  waits=0; if [[ -f "$LK/waits" ]]; then waits=$(wc -l < "$LK/waits"); fi
}
landed() { if jq -e "$DONE" "$STATE" >/dev/null 2>&1; then ok; else bad "$1: the change landed"; fi; }
unchanged() { if cmp -s "$STATE" "$WORK/$T.json"; then ok; else bad "$1: the state is as it was"; fi; }
unlocked() { if [[ -e "$LOCK" ]]; then out="left: $(cat "$LOCK" 2>&1)"; bad "$1: no lock is left"; else ok; fi; }
theirs() { eq "$1: the other holder's lock stays" "$(cat "$LOCK" 2>&1)" "$OTHER"; }
total() { awk '!/^[0-9]*\.?[0-9]+$/ {bad = 1} {s += $1} END {if (bad) print "not seconds"; else printf "%.3f\n", s}' "$1"; }
declare -A NUM=([TERM]=143 [INT]=130 [HUP]=129)

for tool in kit-status hawthorne; do
  use "$tool"

  # ---- A lock that never frees ----------------------------------------------------------------------------------
  fresh; busy; call wait
  code "$T, never freed: exit" 2
  eq "$T, never freed: today's message" "$err" "$T: $HINT rm -f '$LOCK'"
  eq "$T, never freed: nothing on stdout" "$(cat "$LK/out")" ""
  theirs "$T, never freed"; unchanged "$T, never freed"
  [[ -s "$LK/waits" ]] || : > "$LK/waits"
  eq "$T: all waits add up to 10 s" "$(total "$LK/waits")" 10.000
  out="first wait: $(head -n 1 "$LK/waits")"
  if awk 'NR == 1 {good = $1 > 0 && $1 < 0.1} END {exit !good}' "$LK/waits"; then ok; else bad "$T: the first wait is under 0.1 s"; fi
  out="waits: $(sort -u "$LK/waits" | tr '\n' ' ')"
  if awk '$1 > 0.1 {long = 1} END {exit long}' "$LK/waits"; then ok; else bad "$T: no wait is longer than today's 0.1 s"; fi
  cp "$LK/waits" "$WORK/$T.waits"; last=$waits

  fresh; mkdir "$LOCK"; call wait
  code "$T, a lock directory: exit" 2
  eq "$T, a lock directory: today's message" "$err" "$T: $HINT rmdir '$LOCK'"
  if [[ -d "$LOCK" ]]; then ok; else bad "$T, a lock directory: it stays"; fi

  # ---- A lock freed while the caller waits ----------------------------------------------------------------------
  fresh; call wait
  code "$T, a free lock: exit" 0; landed "$T, a free lock"; unlocked "$T, a free lock"; eq "$T, a free lock: no wait" "$waits" 0
  for n in 1 3 $((last - 1)); do
    l="$T, freed at wait $n"
    fresh; busy; at_wait "$n" "$free"; call wait
    code "$l: exit" 0; landed "$l"; unlocked "$l"; eq "$l: taken at the next try" "$waits" "$n"
  done

  # ---- Signals --------------------------------------------------------------------------------------------------
  for s in TERM INT HUP; do
    l="$T, $s while waiting"
    fresh; busy; at_wait 2 "$(send "$s")"; call wait
    code "$l: ends by the signal" "${NUM[$s]}"; eq "$l: at once" "$waits" 2; theirs "$l"; unchanged "$l"

    l="$T, $s as the lock frees"
    fresh; busy; at_wait 2 "$free"; at_wait 2 "$(send "$s")"; call wait
    code "$l: ends by the signal" "${NUM[$s]}"; unlocked "$l"; unchanged "$l"

    l="$T, $s while holding"
    fresh; send "$s" > "$LK/hold"; call wait hold
    eq "$l: it held its own lock" "$(cat "$LK/held" 2>&1)" "$(cat "$LK/pid")"
    code "$l: ends by the signal" "${NUM[$s]}"; unlocked "$l"
  done
  l="$T, TERM in the last wait"
  fresh; busy; at_wait "$last" "$(send TERM)"; call wait
  code "$l: ends by the signal" 143; theirs "$l"
done

# kit-status only: hawthorne makes neither promise today.
use kit-status
l="kit-status, TERM as it lets go at the end"
fresh; call wait gone
code "$l: exit" 0; landed "$l"; theirs "$l"
l="kit-status, a second TERM as the first lets go"
fresh; send TERM > "$LK/hold"; call wait hold gone
code "$l: ends by the signal" 143; theirs "$l"

# ---- The functions themselves: a clock that jumps, and a signal the moment the lock is made ---------------------
# `sleep` and `date` are functions here, so the jump reaches SECONDS and, once unset, bash's EPOCH variables too.
cat > "$WORK/probe.sh" <<'SH'
set -uo pipefail
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"
case "$1" in
  kit-status) . "$CORE/lib/status/store.sh"; STATUS_DIR=${LOCK%/*}; take=lock_acquire ;;
  hawthorne) . "$CORE/lib/hawthorne/run.sh"; HW_DIR=${LOCK%/*}; take=hw_lock ;;
esac
case "$2" in
  made) eval "real_$(declare -f kc_lock_try)"
    kc_lock_try() { real_kc_lock_try "$@" || return 1; kill -s "$SIG" "$$"; return 0; } ;;
  *) step=$2; unset EPOCHSECONDS EPOCHREALTIME
    clock() { EPOCHSECONDS=$1 EPOCHREALTIME=$1.000000; }
    clock 1800000000
    date() { echo "$EPOCHSECONDS"; }
    sleep() { printf '%s\n' "$*" >> "$LK/waits"; SECONDS=$((SECONDS + step)); clock $((EPOCHSECONDS + step))
      calls=$((${calls:-0} + 1)); if (( calls >= 1000 )); then kill -s KILL "$$"; fi; } ;;
esac
"$take"
echo taken
SH
for tool in kit-status hawthorne; do
  use "$tool"
  for step in 3600 -3600; do
    fresh; busy; CMD=(bash "$WORK/probe.sh" "$T" "$step"); call
    code "$T, the clock jumps $step s at each wait: exit" 2
    eq "$T, the clock jumps $step s at each wait: the same waits" "$(cat "$LK/waits" 2>&1)" "$(cat "$WORK/$T.waits")"
  done
done
use kit-status
for s in TERM INT HUP; do
  l="kit-status, $s the moment the lock is made"
  fresh; export SIG=$s; CMD=(bash "$WORK/probe.sh" kit-status made); call
  code "$l: ends by the signal" "${NUM[$s]}"; hasnt "$l: it goes no further" '^taken$'; unlocked "$l"
done

# ---- Parallel calls, with the real sleep ------------------------------------------------------------------------
fresh
for r in B C; do
  plan "$r" > docs/specs/locky/plan.md
  run kit-status sync locky; code "round $r: sync" 0
  for (( i = 1; i <= 8; i++ )); do kit-status set locky task "${r}T$i" start > "$WORK/par-$i" 2>&1 & done; wait
  n=$(jq --arg p "${r}T" '[.tasks[] | select((.id | startswith($p)) and .status == "in_progress")] | length' "$STATE")
  eq "round $r: 8 parallel task starts all land" "$n" 8; unlocked "round $r"
done
use hawthorne; fresh
for (( i = 1; i <= 8; i++ )); do hawthorne halt other --detail "call $i" > "$WORK/par-$i" 2>&1 & done; wait
eq "8 parallel hawthorne halts all land" "$(jq '[.log[].text] | unique | length' "$STATE")" 8; unlocked "hawthorne in parallel"

finish
