#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for other processes
# core-suite-speed T1.2 (R14, R16, R18, R21), beside tests/test-suite-slots-0-10-0.sh, whose header is the contract of
# ts_slots_init and ts_run: the faults that test lets through.
# Green from the start: each check but those named setup was seen failing on a copy of tests/suite.sh with a fault put in.
#
# It judges by the log the jobs write ("S <tag>" at the start, "E <tag>" at the end), never by how long something took.
# Every wait ends by itself, so a file that waits for ever is a failed check. The library under test is a copy in which a
# literal /tmp is a directory in $WORK, and every case has its own CORE_TESTS_DIR: the real shared directory is never used.
# Synthetic data only; no git history needed. KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE TMPDIR
unset TS_DIR TS_WHY TS_FP TS_REC_VERSION TS_REC_WHEN TS_REC_FILES TS_ORDER TS_TIMES TS_SHARED TS_SLOTS
unset TS_TIMES_LINE TS_WAIT_NOTE TS_WAIT_MAX TS_INNER
umask 022
exec < /dev/null

REAL="$CORE/tests/suite.sh" SUT="$WORK/suite.sh" FT="$WORK/faketmp" ME=$(id -u)
CAP=30  # seconds to wait for something that takes about one; less once one wait has failed, so a broken library ends soon
note() { printf '# %s\n' "$*"; }
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }

N=0 LIMIT=1 XPATH="" C="" L="" GO="" S=""
UP=()  # by case: the process group of a suite that hasn't ended yet
killcase() { if [[ -n "${UP[$1]:-}" ]]; then kill -KILL -- "-${UP[$1]}" 2>/dev/null; wait "${UP[$1]}" 2>/dev/null; UP[$1]=""; fi; }
cleanup() {
  local i
  for i in ${UP[@]+"${!UP[@]}"}; do killcase "$i"; done
  if [[ -z "${KEEP:-}" ]]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT

mkdir -p "$FT" "$WORK/c" || quit "the scratch directories"
: > "$FT/core-tests-$ME"  # a file there: no case can fall back to the stand-in for /tmp
[[ -f "$REAL" ]] || quit "there is no tests/suite.sh"
sed -E -e ':a' -e 's#(^|[^A-Za-z0-9_})*.])/tmp($|[^A-Za-z0-9_.-])#\1@FT@\2#' -e 'ta' "$REAL" | sed "s#@FT@#$FT#g" > "$SUT"
# Without this the cases below could use the real one.
grep -qF "$FT/claude-" "$SUT" || quit "the copy still names the real /tmp/claude-<uid>"
"$BASH" -c '. "$1" && declare -F ts_dir ts_slots_init ts_run' have "$SUT" >/dev/null 2>&1 || quit "tests/suite.sh has no ts_run"

cat > "$WORK/job" <<'EOF'
#!/bin/sh
echo "S $1" >> "$LOG"
n=0
if [ "$2" = hold ]; then
  while [ ! -e "$GO/go" ] && [ "$n" -lt 900 ]; do sleep 0.1; n=$((n + 1)); done
fi
echo "E $1" >> "$LOG"
exit "$3"
EOF
# A suite, as tests/run.sh is one: <job...>, a job being "<file|alone> <now|hold> <exit code>". The jobs after the first
# start once that one runs. "over" gets a line when a ts_run has returned, also when the suite itself is gone by then.
cat > "$WORK/drv" <<'EOF'
set -uo pipefail
echo $$ > "$res/pid"
. "$LIB" || exit 97
ts_dir; ts_slots_init || exit
printf '%s|%s\n' "$TS_SHARED" "$TS_WHY" > "$res/init"; echo "$TS_SLOTS" > "$res/slots"
k=0
for j in "$@"; do
  read -r kind act c <<<"$j"
  { ts_run "$kind" "t$k" "$JOB" "$kind.$k" "$act" "$c"; echo "$k" >> "$res/over"; } &
  if (( k == 0 && $# > 1 )); then
    for (( n = 0; n < 600; n++ )); do [[ ! -s "$LOG" ]] || break; sleep 0.05; done
  fi
  k=$((k + 1))
done
: > "$res/queued"
wait
EOF
chmod 755 "$WORK/job"

at() { C="$WORK/c/case $1" L="$WORK/c/case $1/log" GO="$WORK/c/case $1" S="$WORK/c/case $1/shared/core-tests-$ME" NOW=$1; }
fresh() {  # fresh: a CORE_TESTS_DIR with the shared directory in $S, a log and a results directory of its own; one slot
  N=$((N + 1)); at "$N"
  if ! { mkdir -p "$C/res" && mkdir -m 700 "$C/shared" "$S"; }; then quit "a scratch CORE_TESTS_DIR"; fi
  : > "$L"; LIMIT=1 XPATH=""
}
suite() {  # suite <job...>: in the background, in a process group of its own
  set -m
  { env PATH="${XPATH:+$XPATH:}$PATH" TEST_JOBS_MACHINE="$LIMIT" CORE_TESTS_DIR="$C/shared" TMPDIR="$FT" LIB="$SUT" \
      JOB="$WORK/job" LOG="$L" GO="$GO" res="$C/res" "$BASH" "$WORK/drv" "$@" > "$C/res/stdout" 2> "$C/res/stderr"
    echo $? > "$C/res/done"; } 2>/dev/null &
  set +m
  UP[N]=$!
}
stub() {  # stub <tool> <sh code>: first on PATH for this case's suite; the code finds the real tool in $real
  local real; real=$(command -v "$1") || quit "there is no $1"
  mkdir "$C/bin"; printf '#!/bin/sh\nreal="%s"\n%s\n' "$real" "$2" > "$C/bin/$1"; chmod 755 "$C/bin/$1"; XPATH="$C/bin"
}
until_true() {  # until_true <cmd...>: 1 when it isn't so within $CAP seconds
  local t=$SECONDS
  until "$@"; do if (( SECONDS - t > CAP )); then CAP=8; return 1; fi; sleep 0.05; done
}
all() { out=$(cat "$L" "$C/res/stdout" "$C/res/stderr" 2>/dev/null); }
ended() {  # ended <name>: the suite came to its end, with 0
  if until_true test -s "$C/res/done"; then
    UP[NOW]=""; all; rc=$(< "$C/res/done"); code "$1" 0
  else all; out="it is still waiting"$'\n'"$out"; bad "$1"; killcase "$NOW"; fi
}
once() {  # once <name> <number of jobs>: each ran once, came to its end, and its own exit code is there (3, 4, ...)
  local k want="" got=""
  for (( k = 0; k < $2; k++ )); do want+="1 1 $((k + 3)), "
    got+="$(grep -c "^S .*[.]$k\$" "$L") $(grep -c "^E .*[.]$k\$" "$L") $(cat "$C/res/t$k.rc" 2>/dev/null), "; done
  eq "$1" "$got" "$want"
}

# ---- what the caller's environment holds is gone once the library is sourced
vars=(TS_DIR TS_WHY TS_FP TS_REC_VERSION TS_REC_WHEN TS_REC_FILES TS_TIMES TS_SHARED TS_SLOTS TS_ORDER
  TS_TIMES_LINE TS_WAIT_NOTE TS_WAIT_MAX TS_INNER)
bads=(); for v in "${vars[@]}"; do bads+=("$v=wrong"); done
seen=$(env "${bads[@]}" "$BASH" -c 'set -u; . "$1" || exit 97; shift; for v in "$@"; do printf "%s=%s\n" "$v" "${!v-}"; done
  echo "order: ${#TS_ORDER[@]}"' env "$SUT" "${vars[@]}" 2>&1)
for v in "${vars[@]}"; do
  out=$(grep "^$v=" <<<"$seen")
  case $v in
    TS_TIMES_LINE|TS_WAIT_*|TS_INNER) has "$v in the environment is replaced" "^$v=.+"; hasnt "$v isn't the caller's" '=wrong$' ;;
    TS_SHARED) has "TS_SHARED in the environment doesn't count" '^TS_SHARED=0?$' ;;
    *) has "$v in the environment is emptied" "^$v=\$" ;;
  esac
done
out=$seen; has "TS_ORDER starts without an element" '^order: 0$'

if ! command -v flock >/dev/null; then
  note "NOT RUN: every case with slots, because there is no flock here"
  finish; exit
fi

# ---- every case starts first and is judged after, so that they share their waits
# A flock that can't do what ts_run needs. BusyBox, too, answers an option it doesn't know with 1, which reads as "busy".
fresh; F1=$N; stub flock 'exit 1'; suite "file now 3" "alone now 4"
fresh; F2=$N; stub flock 'for a in "$@"; do [ "$a" != -o ] || { echo "flock: invalid option -- o" >&2; exit 1; }; done
exec "$real" "$@"'; suite "file now 3" "alone now 4"
fresh; F3=$N; stub flock 'for a in "$@"; do case $a in [0-9]) echo "flock: $a: no such file" >&2; exit 1 ;; esac; done
exec "$real" "$@"'; suite "file now 3" "alone now 4"

# 20 digits: in 64-bit arithmetic the first wraps to a huge number, the second to one below 0.
zeros=$(printf '0%.0s' {1..19})
fresh; BIG1=$N; LIMIT="9${zeros//0/9}"; suite "file now 3" "alone now 4"
fresh; BIG2=$N; LIMIT="3$zeros"; suite "file now 3" "alone now 4"

# The only slot can't be used. Opening a FIFO would block; a link would be followed, and its target made.
fresh; FIFO=$N; mkfifo "$S/slot-1" || quit "a FIFO"; suite "file now 3" "alone now 4"
fresh; LINK=$N; ln -s "$C/elsewhere" "$S/slot-1"; suite "file now 3" "alone now 4"
fresh; SHUT=$N; : > "$S/slot-1"; chmod 000 "$S/slot-1"
if [[ -r "$S/slot-1" || -w "$S/slot-1" ]]; then SHUT=""; note "NOT RUN: a slot of mode 000, which this user can open all the same"
else suite "file now 3" "alone now 4"; fi

# The marker that says a command has run can't be written: when ts_run clears it, a link that leads nowhere takes its
# place. The command's own 1 must not read as flock's "busy" then.
fresh; MARK=$N; stub rm '"$real" "$@"; s=$?
for a in "$@"; do case $a in *.on) ln -s no-such-dir/on "$a" ;; esac; done
exit $s'; suite "file now 1"

# ---- a suite's own shell is killed while files of it wait, one for the slot and one for the gate (R16)
fresh; suite "file hold 3" "file now 4" "alone now 5"
if until_true test -e "$C/res/queued"; then ok; else all; bad "setup: two files wait behind the one that runs"; fi
sleep 1  # both have looked at least once by now; were one slower, only a fault could slip by
p=$(cat "$C/res/pid" 2>/dev/null); if [[ "$p" =~ ^[0-9]+$ ]]; then kill -KILL "$p"; fi
if until_true test -s "$C/res/done"; then ok; else all; bad "setup: the suite's shell is gone"; fi
eq "setup: only the first had started by then" "$(< "$L")" "S file.0"
: > "$GO/go"
over() { [[ -f "$C/res/over" && "$(grep -c . "$C/res/over")" == 3 ]]; }
free() { local f; for f in turn gate slot-1; do flock -n -x "$S/$f" true || return 1; done; }
gone=0
if until_true over; then gone=1; ok; else all; bad "a killed suite: the waiting files give up and the running one ends"; fi
eq "a killed suite: the running file ends, and none of the waiting ones starts" "$(< "$L")" "S file.0"$'\n'"E file.0"
if until_true free; then ok; else gone=0; all; bad "a killed suite: the turn, the gate and the slot are free then"; fi
if (( gone )); then UP[N]=""; else killcase "$N"; fi

# ---- the others
for c in "$F1:fails always" "$F2:has no -o" "$F3:can't lock a descriptor"; do
  at "${c%%:*}"; w="a flock that ${c#*:}"
  ended "$w: the suite ends"; once "$w: each file runs once" 2
  out=$(cat "$C/res/init" 2>&1); has "$w: nothing is shared, and there is a reason" '^0\|.*[a-z]'
done
for c in "$BIG1:a 9" "$BIG2:a 3"; do
  at "${c%%:*}"; w="a limit of 20 digits that starts with ${c#*:}"
  ended "$w: the suite ends"; once "$w: each file runs once" 2
  out=$(cat "$C/res/slots" 2>&1); has "$w: the number of slots is one that can be counted to" '^[1-9][0-9]{0,5}$'
  eq "$w: the files take a slot, and say nothing" "$(cat "$C/res/stdout" "$C/res/stderr")" ""
done
at "$FIFO"; ended "the only slot is a FIFO: the suite ends"; once "the only slot is a FIFO: each file runs once" 2
at "$LINK"; ended "the only slot is a link: the suite ends"; once "the only slot is a link: each file runs once" 2
if [[ -L "$S/slot-1" && ! -e "$C/elsewhere" ]]; then ok; else out=$(ls -l "$C" "$S"); bad "the only slot is a link: it isn't followed"; fi
if [[ -n "$SHUT" ]]; then
  at "$SHUT"; ended "the only slot can't be opened: the suite ends"; once "the only slot can't be opened: each file runs once" 2
  eq "the only slot can't be opened: each file says so, by name" \
    "$(grep '^# .*without a slot' "$C/res/stdout" | grep -cF "$WORK/job")" 2
fi
at "$MARK"; ended "no marker can be written: the suite ends"
eq "no marker can be written: the file runs once, and its exit code is kept" "$(< "$L") $(cat "$C/res/t0.rc" 2>&1)" "S file.0"$'\n'"E file.0 1"
if [[ -L "$C/res/t0.on" && ! -e "$C/res/t0.on" ]]; then ok; else out=$(ls -l "$C/res"); bad "setup: there was no marker"; fi

eq "setup: the stand-in for /tmp wasn't used" "$(ls -A "$FT")" "core-tests-$ME"
finish
