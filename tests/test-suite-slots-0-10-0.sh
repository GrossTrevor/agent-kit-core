#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for other processes
# core-suite-speed T1.2 (R14 [PROPERTY], R16, R17, R18, R20 [PROPERTY], R21; the functions, which T2 wires into
# tests/run.sh): any number of suites share the machine's slots, and an "alone" file runs with nothing beside it.
#
# The contract of tests/suite.sh tested here (docs/specs/core-suite-speed/plan.md, "Defaults taken"; the lines marked *
# are this test's reading where the plan leaves it open). The caller is a bash with `set -uo pipefail` that has called
# ts_dir, then ts_slots_init, in the same shell. It calls ts_run in the background, at most TEST_JOBS at once, and $res is
# its results directory. Neither function reads TEST_JOBS (R15 is the caller's).
#   TS_WAIT_NOTE=30, TS_WAIT_MAX=1200 *  the waits of R17 and R21 in seconds: plain assignments, so the environment can't
#           change them and a test can, after sourcing. They are read when a file waits, never copied at load.
#   ts_slots_init  0 with TS_SHARED=1; 0 with TS_SHARED=0 and the reason in TS_WHY (* it names flock when that is missing);
#         * 2, with TS_WHY naming TEST_JOBS_MACHINE, when that isn't a whole number from 1, also where nothing is shared.
#         * It returns 2 and prints nothing: saying it, and the exit, are the caller's. So is saying TS_WHY (R18).
#         * An empty TEST_JOBS_MACHINE counts as unset, as for TEST_JOBS. The core count comes from getconf, as there.
#   ts_run <file|alone> <id> <cmd...>  cmd is a program, not a function. Its own exit status isn't tested.
#           <id>.out  all that cmd printed, both streams.   <id>.rc  cmd's exit code, 128+n for a signal (* as today).
#           <id>.sec  whole seconds, without the waiting.
#         * cmd runs once, whatever becomes of it. When its parent is killed under it, there may be no .rc, never a 0.
#         * cmd's stdin is empty, never the caller's. Other files in $res are fine when their names aren't an id's.
#         * TS_SHARED=0: cmd runs at once, "alone" or not.
#         * A shared directory that disappears under a running suite never fails or stops a file (design.md, "Failure modes").
#   R20   * "the files already running" leaves out a file that still waits for a slot: an "alone" file goes before those.
#   R17     "# waiting for another suite's test files" on stdout, once a suite, only before its first slot, * and for an
#           "alone" file's turn as well.
#   R21   * a line on stdout that starts with "# ", and holds "waited" and cmd's first word. The limit is on turn and gate
#           only: a file that waits for a slot alone never gives up and says nothing.
#
# How it judges: every job adds "S <tag>" to one log when it starts and "E <tag>" as the last thing it does. The order of
# those lines is the order of the events, so an overlap in the log was a real one, and a slow machine can't make one up.
# The fixed sleeps only give a wrong file time to start: too short a sleep misses a fault and never fails good code.
# The library under test is a copy in which a literal /tmp is a directory in $WORK, so the real shared directory is never
# touched, and every case has its own CORE_TESTS_DIR.
# Red before T1.2: every check. PROP_N: the property's rounds (default 8); PROP_SEED: the first. KEEP=1 keeps the logs.
# Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE TMPDIR
unset TS_DIR TS_WHY TS_SHARED TS_WAIT_NOTE TS_WAIT_MAX
exec < /dev/null

REAL="$CORE/tests/suite.sh" SUT="$WORK/suite.sh" FT="$WORK/faketmp" ME=$(id -u)
CAP=40  # seconds to wait for something that takes about one; less once one wait has failed, so a broken library ends soon
WAITING="# waiting for another suite's test files"
note() { printf '# %s\n' "$*"; }
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
mkdir -p "$FT" "$WORK/c" "$WORK/noflock" || quit "the scratch directories"
: > "$FT/core-tests-$ME"  # a file there: no case can fall back to the stand-in for /tmp
: > "$SUT"
if [[ -f "$REAL" ]]; then
  sed -E -e ':a' -e 's#(^|[^A-Za-z0-9_})*.])/tmp($|[^A-Za-z0-9_.-])#\1@FT@\2#' -e 'ta' "$REAL" | sed "s#@FT@#$FT#g" > "$SUT"
fi
HAVE=0
if "$BASH" -c '. "$1" && declare -F ts_dir ts_slots_init ts_run' have "$SUT" >/dev/null 2>&1; then HAVE=1; fi
FLOCK=0; if command -v flock >/dev/null; then FLOCK=1; fi

# A job. Its start and end marks are single short appends, so the log's lines are whole and in order.
cat > "$WORK/job" <<'EOF'
#!/bin/sh
tag=$1 act=$2 a=${3:-} b=${4:-0}
echo "S $tag" >> "$LOG"
if [ -d "/proc/$$/fd" ]; then
  echo "F $tag" >> "$LOG.fd"
  case $(ls -l "/proc/$$/fd" 2>/dev/null) in *"/core-tests-"*) echo "L $tag" >> "$LOG.fd" ;; esac
fi
n=0
case $act in
  sleep) sleep "$a" ;;
  hold) while [ ! -e "$GO/$a" ] && [ "$n" -lt 900 ]; do sleep 0.1; n=$((n + 1)); done ;;
  meet) while [ "$(grep -c '^S' "$LOG")" -lt "$a" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
    if [ "$n" -lt 300 ]; then echo "M $tag" >> "$LOG"; fi ;;
  leave) sleep 300 & echo $! > "$GO/$a" ;;
  args) shift 2; for x in "$@"; do printf '[%s]' "$x"; done; b=0 ;;
  lots) awk 'BEGIN { for (i = 0; i < 40000; i++) print "a line of synthetic output, number " i }'
    awk 'BEGIN { for (i = 0; i < 40000; i++) print "a line of synthetic errors, number " i }' >&2 ;;
  stdin) cat ;;
esac
echo "E $tag" >> "$LOG"
case $act in
  signal) kill "-$a" $$; sleep 5 ;;
  orphan) kill -KILL "$PPID"; sleep 0.5 ;;
esac
exit "$b"
EOF
# A suite, as tests/run.sh is one: <name> <TEST_JOBS> <job...>, a job being "<file|alone|many> <action> <args>".
cat > "$WORK/drv" <<'EOF'
set -uo pipefail
name=$1 jobs=$2; shift 2
echo $$ > "$res/pid"
. "$LIB" || exit 97
declare -F ts_dir ts_slots_init ts_run >/dev/null || exit 97
if [[ -n "${NOTE:-}" ]]; then TS_WAIT_NOTE=$NOTE; fi
if [[ -n "${MAX:-}" ]]; then TS_WAIT_MAX=$MAX; fi
ts_dir; ts_slots_init || exit
printf '%s|%s\n' "$TS_SHARED" "$TS_WHY" > "$res/init"
if [[ -n "${GONE:-}" ]]; then rm -rf "$TS_DIR"; fi
running=0 k=0
spawn() {
  if (( running >= jobs )); then wait -n; running=$((running - 1)); fi
  ts_run "$@" &
  running=$((running + 1))
}
for j in "$@"; do
  read -r -a w <<<"$j"
  if [[ "${w[0]}" == many ]]; then
    for (( i = 0; i < 90; i++ )); do
      [[ ! -e "$GO/stop" ]] || break
      spawn file "t$k" "$JOB" "$name.file.$k" "${w[@]:1}"; k=$((k + 1))
    done
  else spawn "${w[0]}" "t$k" "$JOB" "$name.${w[0]}.$k" "${w[@]:1}"; k=$((k + 1)); fi
done
wait
EOF
chmod 755 "$WORK/job"

# ---- starting, waiting, cleaning up
N=0 LIMIT="" NOTE="" MAX="" GONE="" XPATH=""
GROUPS_UP=() LEFT=()
fresh() {  # fresh: a CORE_TESTS_DIR, a log and a place for signals of its own, and no options
  N=$((N + 1)); C="$WORK/c/case $N"; L="$C/log" GO="$C/go" S="$C/shared/core-tests-$ME"
  if ! { mkdir -p "$GO" && mkdir -m 700 "$C/shared"; }; then quit "a scratch CORE_TESTS_DIR"; fi
  : > "$L"; LIMIT="" NOTE="" MAX="" GONE="" XPATH=""
}
suite() {  # suite <name> <TEST_JOBS> <job...>: in the background, in a process group of its own
  local r="$C/res $1" e=(-u TEST_JOBS_MACHINE); mkdir -p "$r" || quit "a results directory"
  if [[ -n "$LIMIT" ]]; then e+=("TEST_JOBS_MACHINE=$LIMIT"); fi
  set -m
  { env "${e[@]}" PATH="${XPATH:-$PATH}" CORE_TESTS_DIR="$C/shared" TMPDIR="$FT" LIB="$SUT" JOB="$WORK/job" LOG="$L" GO="$GO" \
      NOTE="$NOTE" MAX="$MAX" GONE="$GONE" TS_WAIT_NOTE=1 TS_WAIT_MAX=1 res="$r" "$BASH" "$WORK/drv" "$@" > "$r/stdout" 2> "$r/stderr"
    echo $? > "$r/done"; } 2>/dev/null &
  set +m
  LAST=$!; GROUPS_UP+=("$LAST")
}
killgroup() { kill -KILL -- "-$1" 2>/dev/null; wait "$1" 2>/dev/null; }
cleanup() {
  local p
  for p in ${GROUPS_UP[@]+"${GROUPS_UP[@]}"}; do killgroup "$p"; done
  for p in ${LEFT[@]+"${LEFT[@]}"}; do kill -KILL "$p" 2>/dev/null; done
  if [[ -z "${KEEP:-}" ]]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT
until_true() {  # until_true <cmd...>: 1 when it isn't so within $CAP seconds
  local t=$SECONDS
  (( HAVE )) || return 1
  until "$@"; do if (( SECONDS - t > CAP )); then CAP=8; return 1; fi; sleep 0.05; done
}
seen() { grep -qxF -- "$1" "$L" 2>/dev/null; }
started() { if until_true seen "S $2"; then ok; else out="$2 didn't start"$'\n'"$(cat "$L")"; bad "$1"; fi; }  # started <name> <tag>
go() { local f; for f in "$@"; do : > "$GO/$f"; done; }
idle() { if (( HAVE )); then sleep "$1"; fi; }
ended() {  # ended <name> <suite...>: each suite came to its end, with 0
  local n=$1 s; shift
  for s in "$@"; do
    if ! until_true test -s "$C/res $s/done"; then
      out="suite $s is still waiting"$'\n'"$(cat "$L" "$C/res $s/stderr" 2>/dev/null)"; bad "$n"; killall_case; return
    fi
    if [[ "$(< "$C/res $s/done")" != 0 ]]; then out="suite $s: exit $(< "$C/res $s/done")"; bad "$n"; return; fi
  done
  ok
}
killall_case() { local p; for p in "${GROUPS_UP[@]}"; do killgroup "$p"; done; GROUPS_UP=(); }
# sound <name> <log> <jobs> <limits, "P=3 Q=1"> <1: alone files count>: each job ran once and ended, at most as many at once
# as the limit. Suites with other limits share the lower slots, so for every m the suites limited to m or less fill at most m.
AWK_SOUND='
  BEGIN { n = split(lims, l, " "); for (i = 1; i <= n; i++) { split(l[i], p, "="); lim[p[1]] = p[2] } }
  $1 == "S" { s++; split($2, t, "."); if ($2 in ran) no($2 " ran twice"); ran[$2] = 1
    if (strict) for (o in on) if (t[2] == "alone" || on[o] ~ /alone/) no($2 " started beside " o)
    on[$2] = t[2]
    for (m in lim) { c = 0; for (o in on) { split(o, q, "."); if (lim[q[1]] + 0 <= lim[m] + 0) c++ }
      if (c > lim[m] + 0) no(c " at once at " $2 ", the limit is " lim[m]) } }
  $1 == "E" { e++; if (!($2 in on)) no($2 " ended without a start"); delete on[$2] }
  function no(w) { if (!bad++) print w }
  END { if (s != want || e != want) no(s + 0 " starts and " e + 0 " ends, wanted " want); exit bad > 0 }'
sound() {
  local o
  if o=$(awk -v want="$3" -v lims="$4" -v strict="${5:-1}" "$AWK_SOUND" "$2" 2>&1); then ok; else out="$o"$'\n'"$(cat "$2")"; bad "$1"; fi
}
before() {  # before <name> <line> <line>: both are in the log, in this order
  local a b
  a=$(grep -nxF -- "$2" "$L" | head -n1) b=$(grep -nxF -- "$3" "$L" | head -n1)
  if [[ -n "$a" && -n "$b" ]] && (( ${a%%:*} < ${b%%:*} )); then ok; else out="wanted '$2' before '$3' in"$'\n'"$(cat "$L")"; bad "$1"; fi
}
file() { cat "$C/res $1/$2" 2>/dev/null; }  # file <suite> <name>
quiet() {  # quiet <name> <suite>: it ended well and printed nothing
  out=$(file "$2" stdout; file "$2" stderr)
  if [[ -z "$out" && "$(file "$2" "done")" == 0 ]]; then ok; else bad "$1"; fi
}
gaveup() {  # gaveup <name> <suite>: R21's line, on stdout
  out=$(file "$2" stdout); has "$1" "^# .*waited"; if grep -F waited <<<"$out" | grep -qF "$WORK/job"; then ok; else bad "$1: it names the file"; fi
}

# ---- sourcing it, and ts_slots_init
# init <TEST_JOBS_MACHINE, or - for unset> <code>: the code in a fresh bash that has called ts_dir
init() {
  local e=(-u TEST_JOBS_MACHINE); if [[ "$1" != - ]]; then e=("TEST_JOBS_MACHINE=$1"); fi
  out=$(env "${e[@]}" PATH="${XPATH:-$PATH}" CORE_TESTS_DIR="$C/shared" TMPDIR="$FT" res="$C" LIB="$SUT" CODE="$2" "$BASH" -c '
    set -uo pipefail
    . "$LIB" && declare -F ts_dir ts_slots_init ts_run >/dev/null || { echo "no ts_slots_init and ts_run"; exit 97; }
    ts_dir; eval "$CODE"' init 2>&1); rc=$?
}
INIT='said=$(ts_slots_init 2>&1); ts_slots_init >/dev/null 2>&1; s=$?; printf "%s|%s|%s" "$TS_SHARED" "$said" "$TS_WHY"; exit $s'
fresh
out=$(env TS_WAIT_NOTE=1 TS_WAIT_MAX=1 "$BASH" -c '. "$1" && echo "$TS_WAIT_NOTE $TS_WAIT_MAX"' waits "$SUT" 2>&1)
eq "the waits are 30 s and 20 minutes, whatever the environment says" "$out" "30 1200"
for v in 0 -1 x 08 1.5 3x '2 3' $'1\n2' 'a[$(touch pwned)]'; do
  printf -v q %q "$v"; init "$v" "cd \"\$res\"; $INIT"
  code "TEST_JOBS_MACHINE=$q is refused with 2" 2
  has "TEST_JOBS_MACHINE=$q: the reason names it, and nothing is printed" '^[01]?\|\|.*TEST_JOBS_MACHINE'
done
if (( HAVE )) && [[ ! -e "$C/pwned" ]]; then ok; else out=""; bad "a value is never run as code"; fi
if (( FLOCK )); then
  for v in 1 3 400 "" -; do
    init "$v" "$INIT"
    code "TEST_JOBS_MACHINE='$v' is taken" 0
    has "TEST_JOBS_MACHINE='$v': the slots are shared, and nothing is printed" '^1\|\|'
  done
  TS_SHARED=0 init 2 "$INIT"; has "TS_SHARED in the environment changes nothing" '^1\|'
fi
init 2 '
  names() { compgen -v; compgen -A function; }
  state() { local v; shopt -p; set +o; pwd; umask; printf "%q\n" "$IFS"; for v in $own; do printf "%s=%s\n" "$v" "${!v}"; done; }
  own="a b c d e f g h i j k l m n o p q r s t u v w x y z dir file files line name out pass fail tests jobs running id cmd kind slot rc sec start end why tmp"
  for x in $own; do printf -v "$x" "%s" "kept-$x"; done; x=kept-x
  before="" after="" b_state="" a_state=""
  before=$(names); b_state=$(state)
  ts_slots_init > "$res/printed" 2>&1; ts_run file one true >> "$res/printed" 2>&1
  a_state=$(state); after=$(names)
  echo "printed: $(cat "$res/printed")"
  echo "changed: $(diff <(echo "$b_state") <(echo "$a_state"))"
  echo "names: $(comm -13 <(sort <<<"$before") <(sort <<<"$after") | grep -vE "^(ts_|TS_|_ts_|BASH_|COLUMNS$|LINES$|MAPFILE$|PIPESTATUS$|REPLY$|OPTARG$|OPTIND$|_$)" | tr "\n" " ")"'
has "neither function prints" '^printed: $'
has "the caller's variables, options and directory stay as they were" '^changed: $'
has "every new name starts with ts_ or TS_" '^names: *$'

# ---- R18: nothing to share with
IFS=: read -r -a dirs <<<"$PATH"
for d in "${dirs[@]}"; do
  [[ ! -d "$d" ]] || find "$d/" -maxdepth 1 ! -type d ! -name flock -print0 | xargs -0 sh -c '[ $# = 0 ] || ln -s "$@" "$0" 2>/dev/null; :' "$WORK/noflock"
done
if PATH="$WORK/noflock" command -v flock >/dev/null; then quit "flock is still there"; fi
fresh; XPATH="$WORK/noflock"
init 2 "$INIT"; code "no flock is no error" 0
has "no flock: not shared, the reason names it, nothing is printed" '^0\|\|.*flock'
init 0 "$INIT"; code "no flock: a bad TEST_JOBS_MACHINE is still refused" 2
LIMIT=1; suite P 3 "file meet 3" "alone meet 3" "file meet 3 1"
fresh; mv "$C/shared" "$C/real"; : > "$C/shared"
init 2 "$INIT"; code "no usable directory is no error" 0
has "no usable directory: not shared, with a reason, nothing is printed" '^0\|\|.+'
LIMIT=1; suite P 3 "file meet 3" "alone meet 3" "file meet 3 1"
for c in $((N - 1)) "$N"; do
  C="$WORK/c/case $c" L="$WORK/c/case $c/log"
  ended "not shared (case $c): the suite ends" P
  eq "not shared (case $c): only the suite's own limit counts" "$(grep -c '^M' "$L")" 3
  eq "not shared (case $c): the exit codes" "$(file P t0.rc) $(file P t1.rc) $(file P t2.rc)" "0 0 1"
  out=$(file P t0.sec); has "not shared (case $c): the seconds" '^[0-9]+$'
  quiet "not shared (case $c): ts_run prints nothing" P
done

if (( ! FLOCK )); then
  note "NOT RUN: every case with slots, because there is no flock here"
  finish; exit
fi

# The directory goes away under the suite, and a gate that can't be opened.
fresh; LIMIT=1 GONE=1; suite P 2 "file sleep 0 1" "alone sleep 0 3"; ended "the shared directory disappears: the suite ends" P
eq "the shared directory disappears: each file's own exit code" "$(file P t0.rc) $(file P t1.rc) $(grep -c '^S' "$L")" "1 3 2"
fresh; mkdir -m 700 "$S"; mkdir "$S/gate" "$S/turn"; LIMIT=1; suite P 2 "file sleep 0 1" "alone sleep 0 3"
ended "turn and gate can't be written: the suite ends" P
eq "turn and gate can't be written: each file's own exit code" "$(file P t0.rc) $(file P t1.rc) $(grep -c '^S' "$L")" "1 3 2"

# ---- what ts_run leaves behind
fresh; LIMIT=3; CODES=(0 1 2 65 66 69 75 124 127 255) jobs=()
for v in "${CODES[@]}"; do jobs+=("file sleep 0 $v"); done
suite P 4 "${jobs[@]}" "alone sleep 0 1" "file signal TERM" "file signal KILL" "file lots x 1" "file args a*b \$HOME -n" "file orphan"
ended "a suite of odd files ends" P
for i in "${!CODES[@]}"; do eq "exit ${CODES[i]} is the one reported" "$(file P "t$i.rc")" "${CODES[i]}"; done
eq "an alone file's exit 1 is the one reported" "$(file P t10.rc)" 1
eq "a file killed by TERM" "$(file P t11.rc)" 143
eq "a file killed by KILL" "$(file P t12.rc)" 137
eq "a file that prints a lot and fails" "$(file P t13.rc)" 1
eq "all of both streams is kept" "$(file P t13.out | cksum)" "$(LOG=/dev/null GO=/ "$WORK/job" x lots 2>&1 | cksum)"
eq "the arguments arrive as they were" "$(file P t14.out)" '[a*b][$HOME][-n]'
eq "a file whose parent was killed isn't a pass" "$(file P t15.rc | grep -cx 0) $(grep -c 'P.file.15' "$L")" "0 2"
sound "each of them ran once, within the limit" "$L" 16 "P=3"
out=$(for (( i = 0; i < 15; i++ )); do file P "t$i.sec"; done); eq "every one has whole seconds" "$(grep -cE '^[0-9]+$' <<<"$out")" 15
out=$(file P stdout); if [[ "$(file P "done")" == 0 && -z "$out" ]]; then ok; else bad "nothing of it goes to the suite's own output"; fi

fresh; export L JOB="$WORK/job"
init 2 'ts_slots_init; export LOG="$L" GO="$res"
  { ts_run file in "$JOB" P.file.0 stdin; read -r x; echo "$x"; } <<<"for the caller"
  ts_run file none "$res/no such program" x; ts_run file some "$JOB" P.file.1 args "a b" "" "c
d" "\$x"; cat "$res/some.out"'
export -n L JOB
has "a file that reads stdin takes nothing from the caller" '^for the caller$'
has "spaces, newlines and empty arguments arrive as they were" '^\[a b\]\[\]\[c$'
has "and so does shell code" '^d\]\[\$x\]$'
eq "stdin is empty, and a program that isn't there fails" "$(cat "$C/in.out" 2>&1)$(cat "$C/in.rc" "$C/none.rc" 2>/dev/null | tr '\n' ' ')" "0 127 "

# ---- R16: a child left behind holds nothing, neither the slot nor the gate nor the turn
at() { C="$WORK/c/case $1" L="$WORK/c/case $1/log" GO="$WORK/c/case $1/go" S="$WORK/c/case $1/shared/core-tests-$ME"; }
fresh; LIMIT=1; suite P 1 "file leave c1"; ended "a file that leaves a child behind ends" P
suite Q 1 "alone leave c2"; ended "an alone file runs while that child lives" Q
suite R 2 "file sleep 0" "alone sleep 0"; ended "files run while an alone file's child lives" R
for c in c1 c2; do p=$(cat "$GO/$c" 2>/dev/null); if [[ "$p" =~ ^[0-9]+$ ]]; then LEFT+=("$p"); fi; done
if (( ${#LEFT[@]} == 2 )) && kill -0 "${LEFT[@]}" 2>/dev/null; then ok; else out="${LEFT[*]-}"; bad "both children outlived all that"; fi
sound "and nothing overlapped" "$L" 4 "P=1 Q=1 R=1"

# ---- the cases that wait for something not to happen share one wait
starts() { [[ "$(grep -c '^S' "$L")" -ge "$1" ]]; }
running() { if until_true starts "$2"; then ok; else out="wanted $2 starts"$'\n'"$(cat "$L")"; bad "$1"; fi; }  # running <name> <n>
killsuite() {  # killsuite <suite>: the suite's own process only, as the kernel would
  local p; p=$(file "$1" pid); if (( HAVE )) && [[ "$p" =~ ^[0-9]+$ ]]; then kill -KILL "$p"; fi
}
short() {  # short <name> <suite>: its seconds leave out the five it waited
  out=$(file "$2" t0.sec); if [[ "$out" =~ ^[0-9]+$ ]] && (( out < 4 )); then ok; else bad "$1"; fi
}
said() {  # said <name> <suite>: R17's line, while it still waits
  if until_true grep -qxF "$WAITING" "$C/res $2/stdout"; then ok; else out=$(file "$2" stdout); bad "$1"; fi
}

fresh; KILL1=$N LIMIT=1; suite P 1 "file hold a"; started "a suite's file runs" P.file.0; killsuite P; suite Q 1 "file sleep 0"
fresh; KILL2=$N LIMIT=2; suite P 1 "file hold a"; started "another suite's file runs" P.file.0; killsuite P; suite Q 1 "alone sleep 0"
fresh; KILL3=$N LIMIT=2; suite P 1 "file hold a"; started "a third suite's file runs" P.file.0; PP=$LAST; suite W 1 "alone sleep 0"; WW=$LAST
fresh; FULL=$N LIMIT=1; suite Q 1 "file hold a"; started "the suite with limit 1 has slot 1" Q.file.0
LIMIT=3; suite P 3 "file hold a" "file hold a" "file hold a"; running "the larger limit gives two more" 3
fresh; CORES=$N; mkdir -p "$WORK/cores"
for t in getconf nproc; do printf '#!/bin/sh\necho 2\n' > "$WORK/cores/$t"; chmod 755 "$WORK/cores/$t"; done
XPATH="$WORK/cores:$PATH"; suite P 3 "file hold a" "file hold a" "file hold a"; running "two files at once on two cores" 2
fresh; SLOTA=$N LIMIT=1 MAX=2; suite P 1 "file hold a"; started "a file holds the only slot" P.file.0; suite Q 1 "alone sleep 0"
fresh; SLOTB=$N LIMIT=1 MAX=2; suite P 1 "alone hold a"; started "an alone file holds the only slot" P.alone.0; suite Q 1 "file sleep 0"
fresh; SLOTC=$N LIMIT=1 MAX=2; suite P 1 "file hold a"; started "a file holds the only slot, no alone file about" P.file.0; suite Q 1 "file sleep 0"
fresh; OWN=$N LIMIT=1 NOTE=1; suite Q 2 "file hold a" "file hold a"; running "a suite has had its first slot" 1
fresh; SAY1=$N LIMIT=1; suite P 1 "file hold a"; started "one suite has the slot" P.file.0; NOTE=1; suite Q 3 "file sleep 0" "file sleep 0" "file sleep 0"
fresh; SAY2=$N LIMIT=2; suite P 1 "alone hold a"; started "one suite's alone file runs" P.alone.0; NOTE=1; suite Q 1 "file sleep 0"
fresh; SAY3=$N LIMIT=2; suite P 1 "file hold a"; started "one suite's file runs" P.file.0; NOTE=1; suite Q 1 "alone sleep 0"
fresh; AWAY=$N LIMIT=1; suite P 1 "file hold a"; started "a file runs in a directory that will go" P.file.0
suite Q 1 "file sleep 0 1"; suite R 1 "alone sleep 0 3"
idle 1.5
at "$AWAY"; rm -rf "$S"
at "$KILL3"; killgroup "$WW"; LIMIT=2 NOTE="" MAX=""; suite Q 1 "file sleep 0"; ended "a killed suite's waiting alone file holds nobody up (R16)" Q
killgroup "$PP"; LIMIT=1; suite Y 2 "alone sleep 0" "file sleep 0"; ended "a suite killed with its file leaves nothing locked (R16)" Y
if (( HAVE )) && ! seen "S W.alone.0" && ! seen "E P.file.0"; then ok; else out=$(cat "$L"); bad "both were killed before their time"; fi
at "$SAY1"; said "a suite that waits for its first slot says so (R17)" Q
at "$SAY2"; said "a suite that waits for an alone file says so" Q
at "$SAY3"; said "a suite whose alone file waits says so" Q
idle 5
for c in "$KILL1" "$KILL2" "$FULL" "$CORES" "$AWAY" "$SLOTA" "$SLOTB" "$SLOTC" "$OWN" "$SAY1" "$SAY2" "$SAY3"; do at "$c"; go a; done
at "$KILL1"; ended "the suite after a killed one ends (R16)" Q
before "a killed suite's file keeps its slot until it ends" "E P.file.0" "S Q.file.0"; sound "within the limit" "$L" 2 "P=1 Q=1"
at "$KILL2"; ended "the alone file after a killed suite ends" Q
before "an alone file waits for a killed suite's file" "E P.file.0" "S Q.alone.0"
at "$FULL"; ended "suites with limits 1 and 3 end" P Q; sound "the larger limit is the machine's" "$L" 4 "P=3 Q=1"
at "$CORES"; ended "the suite on two cores ends" P; sound "the limit is the core count" "$L" 3 "P=2"
at "$AWAY"; ended "the shared directory goes while files wait: they end" P Q R
eq "the shared directory goes while files wait: each one's own exit code" "$(file P t0.rc) $(file Q t0.rc) $(file R t0.rc) $(grep -c '^S' "$L")" "0 1 3 3"
at "$SLOTA"; ended "the alone file gets the slot" P Q
before "an alone file that gave up still takes a slot (R21, R14)" "E P.file.0" "S Q.alone.0"; short "its wait isn't in its seconds" Q
at "$SLOTB"; ended "the file gets the slot" P Q
before "a file that gave up still takes a slot (R21, R14)" "E P.alone.0" "S Q.file.0"; short "its wait isn't in its seconds either" Q
at "$SLOTC"; ended "the second file gets the slot" P Q
before "a file waits for its slot however long" "E P.file.0" "S Q.file.0"; short "waiting for a slot isn't in the seconds" Q
quiet "a file that waits for a slot alone never gives up, and under 30 s says nothing" Q
out=$(file P t0.sec); if [[ "$out" =~ ^[0-9]+$ ]] && (( out >= 4 )); then ok; else bad "the seconds a file ran are counted"; fi
at "$OWN"; ended "a suite that waits for itself ends" Q; sound "one after another" "$L" 2 "Q=1"; quiet "after its first slot a suite says nothing (R17)" Q
for c in "$SAY1" "$SAY2" "$SAY3"; do
  at "$c"; ended "the suite that said so ends (case $c)" P Q; eq "it said it once, and nothing else (case $c)" "$(file Q stdout)" "$WAITING"
  quiet "the suite that didn't wait says nothing (case $c)" P
done

# ---- R21: both directions, with a slot to spare
fresh; GIVE1=$N LIMIT=2 MAX=2; suite P 1 "file hold a"; started "a file that hangs runs" P.file.0; suite Q 1 "alone hold a"
fresh; GIVE2=$N LIMIT=2 MAX=2; suite P 1 "alone hold a"; started "an alone file that hangs runs" P.alone.0; suite Q 1 "file hold a"
at "$GIVE1"; started "an alone file runs after its limit (R21)" Q.alone.0; suite R 1 "file sleep 0"
at "$GIVE2"; started "a file runs after its limit beside an alone one (R21)" Q.file.0; suite R 1 "file sleep 0"
idle 3
for c in "$GIVE1" "$GIVE2"; do
  at "$c"; go a; ended "all three end (case $c)" P Q R; gaveup "the suite says so (case $c)" Q; quiet "the one that hangs doesn't (case $c)" P
  sound "giving up keeps to the limit (case $c)" "$L" 3 "P=2 Q=2 R=2" 0
done
at "$GIVE1"; before "it ran beside the file" "S Q.alone.0" "E P.file.0"
at "$GIVE2"; before "it ran beside the alone file" "S Q.file.0" "E P.alone.0"

# ---- R20: an alone file waits for the files that run, and for no others
turn_held() {  # until an alone file holds the turn: ten looks in a row, or ten seconds
  local k=0 t=$SECONDS
  (( HAVE )) || return 0
  while (( k < 10 && SECONDS - t < 10 )); do
    if [[ -e "$S/turn" ]] && ! flock -n "$S/turn" true; then k=$((k + 1)); else k=0; fi; sleep 0.05
  done
}
fresh; LIMIT=1; suite P 1 "file hold a"; started "a file has the only slot" P.file.0; suite B 3 "file sleep 0" "file sleep 0" "file sleep 0"
idle 1; suite Q 1 "alone sleep 0.2"; turn_held; go a
ended "the four and the alone file end" P B Q; sound "one at a time" "$L" 5 "P=1 B=1 Q=1"
out=$(cat "$L"); eq "the alone file goes before the files that wait for a slot" "$(sed -n 3p "$L")" "S Q.alone.0"
fresh; LIMIT=4; suite P 1 "file hold a"; started "a file of one suite runs" P.file.0; suite X 1 "alone hold b"; turn_held
suite B 1 "file sleep 0.2"; suite Y 1 "alone sleep 0.2"; idle 1.5; go a; started "the alone file starts after it" X.alone.0; idle 1.5; go b
ended "four suites end" P X B Y; before "it waited for another suite's file" "E P.file.0" "S X.alone.0"
sound "nothing ran beside either alone file" "$L" 4 "P=4 X=4 B=4 Y=4"
# Four slots, so that by chance alone the gate is hardly ever free.
fresh; LIMIT=4; suite P 6 "many sleep 0.4"; running "a suite keeps starting files" 4; suite Q 1 "alone sleep 0.2"
ended "the alone file beside it ends" Q; go stop; ended "and so does the suite" P
n=$(sed '/^S Q/q' "$L" | grep -c '^S P'); out="$n files started first"
if seen "S Q.alone.0" && (( n < 50 )); then ok; else bad "a suite that keeps starting files doesn't starve an alone one"; fi
n=$(grep -c '^S' "$L"); sound "and nothing ran beside it" "$L" "$(( n > 2 ? n : 3 ))" "P=4 Q=4"

# ---- R14 and R20 [PROPERTY]: random suites. In every fourth round the files give up after 1 s, and only R14 is judged.
: "${PROP_N:=8}" "${PROP_SEED:=1}"
full=0
for (( seed = PROP_SEED; seed < PROP_SEED + PROP_N; seed++ )); do
  RANDOM=$seed; fresh; strict=1 lims="" total=0 want="" got="" names=() base=$((seed % 4 + 1))
  if (( seed % 4 == 0 )); then strict=0 MAX=1 base=2; fi
  for (( s = 0; s < 2 + RANDOM % 3; s++ )); do names+=("S$s"); done
  lone=$((RANDOM % ${#names[@]}))
  for s in "${!names[@]}"; do
    LIMIT=$base; if (( seed % 3 == 0 )); then LIMIT=$((RANDOM % 4 + 1)); fi
    lims+="S$s=$LIMIT " jobs=()
    for (( j = 0; j < 3 + RANDOM % 3; j++ )); do
      kind='file'; if (( RANDOM % 6 == 0 || (s == lone && j == 1) )); then kind=alone; fi
      c=$((RANDOM % 3)) ms=$((RANDOM % 3))
      if (( ! strict )); then ms=$((RANDOM % 9)); fi
      jobs+=("$kind sleep 0.$ms$((RANDOM % 10)) $c"); want+="S$s.$j=$c " total=$((total + 1))
    done
    suite "S$s" $((RANDOM % 3 + 2)) "${jobs[@]}"
  done
  ended "seed $seed: every suite ends" "${names[@]}"
  sound "seed $seed: the limit holds and alone is alone ($lims)" "$L" "$total" "$lims" "$strict"
  for w in $want; do w=${w%=*}; got+="$w=$(file "${w%.*}" "t${w#*.}.rc") "; done
  eq "seed $seed: every file's own exit code" "$got" "$want"
  n=$(awk '$1 == "S" { if (++c > m) m = c } $1 == "E" { c-- } END { print m + 0 }' "$L"); if (( n > 1 )); then full=$((full + 1)); fi
done
if (( full > 0 || PROP_N < 4 )); then ok; else out=""; bad "some rounds had files side by side"; fi

# ---- the locks stay out of the files' own processes: every job above looked at its own descriptors
if [[ -d "/proc/$$/fd" ]]; then
  cat "$WORK/c"/*/log.fd > "$WORK/fds" 2>/dev/null
  out=$(grep '^L' "$WORK/fds" | sort | uniq -c)
  if [[ -z "$out" ]] && grep -q '^F .*alone' "$WORK/fds" && grep -q '^F .*file' "$WORK/fds"; then ok; else bad "no file has the turn, the gate or a slot open"; fi
else note "NOT RUN: a file's own descriptors, because there is no /proc here"; fi
finish
