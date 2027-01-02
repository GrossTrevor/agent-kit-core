#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for other processes
# core-suite-speed, what review A found:
#   1. R21's wait holds once per suite and kind, not once per file, and R20 holds again after the hung file.
#   2. shellcheck passes, and a pass is recorded, only when the list of scripts was made and isn't empty.
#   3. All three executable bits are in the fingerprint (R3).
#   4. A full run that fails removes the record of a pass of the same contents, and no other. core-check failing alone
#      keeps it: tests/test-suite-run-0-10-0.sh holds the suite to that (core.lock isn't part of the contents).
#
# No check of 1 goes by a measured time: a file that may not wait has the real limit of 1200 s, so one that waits all
# the same is still waiting when the check gives up. Every wait ends by itself. Every case has its own CORE_TESTS_DIR,
# so the real shared directory is never used. Points 2 and 4 need T2's patch on tests/run.sh.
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

ME=$(id -u)
LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 60); fi
note() { printf '# %s\n' "$*"; }
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
UP=()
cleanup() {
  local p
  for p in ${UP[@]+"${UP[@]}"}; do kill -KILL -- "-$p" 2>/dev/null; wait "$p" 2>/dev/null; done
  if [[ -z "${KEEP:-}" ]]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT

mkdir -p "$WORK/stub" "$WORK/c" || quit "the scratch directories"
printf '#!/bin/sh\necho "synthetic shellcheck 1.0"\n' > "$WORK/stub/shellcheck"
chmod 755 "$WORK/stub/shellcheck"

# ================ 1. a hung file
cat > "$WORK/job" <<'EOF'
#!/bin/sh
echo "S $1" >> "$LOG"
n=0
if [ "$2" = hold ]; then
  while [ ! -e "$GO/$1" ] && [ "$n" -lt 600 ]; do sleep 0.1; n=$((n + 1)); done
fi
echo "E $1" >> "$LOG"
EOF
# One file of a suite. Files with the same $res are files of one suite.
cat > "$WORK/drv" <<'EOF'
set -uo pipefail
. "$LIB" || exit 97
ts_dir; [ "$TS_DIR" = "$WANT" ] || exit 97
ts_slots_init || exit 97
TS_WAIT_MAX=$4
ts_run "$1" "$2" "$JOB" "$2" "$3"
EOF
chmod 755 "$WORK/job"

N=0 C="" L="" LIMIT=9 CAP=15
fresh() {  # fresh: a CORE_TESTS_DIR and a log of its own
  N=$((N + 1)); C="$WORK/c/$N" L="$WORK/c/$N/log" LIMIT=9
  if ! { mkdir -p "$C/go" && mkdir -m 700 "$C/shared"; }; then quit "a scratch CORE_TESTS_DIR"; fi
  : > "$L"
}
start() {  # start <suite> <tag> <file|alone> <limit of its wait> [hold]: in the background, in a group of its own
  mkdir -p "$C/res $1" || quit "a results directory"
  set -m
  env TEST_JOBS_MACHINE="$LIMIT" CORE_TESTS_DIR="$C/shared" WANT="$C/shared/core-tests-$ME" LIB="$CORE/tests/suite.sh" \
    JOB="$WORK/job" LOG="$L" GO="$C/go" res="$C/res $1" "$BASH" "$WORK/drv" "$3" "$2" "${5:-now}" "$4" > "$C/out.$2" 2>&1 &
  set +m
  UP+=("$!")
}
until_true() {  # until_true <cmd...>: 1 when it isn't so within $CAP seconds; less once one wait has failed
  local t=$SECONDS
  until "$@"; do if (( SECONDS - t > CAP )); then CAP=6; return 1; fi; sleep 0.05; done
}
seen() { grep -qxF -- "$1" "$L"; }
all() { out=$(cat "$L" "$C"/out.* 2>/dev/null); }
reaches() { if until_true seen "$2"; then ok; else all; bad "$1"; fi; }  # reaches <name> <log line>
holds_back() {  # holds_back <name> <tag> <running tag>: <tag> doesn't start while the other runs (R20)
  sleep 1.5
  if seen "S $2" || seen "E $3"; then all; bad "$1"; else ok; fi
}
said() { cat "$C"/out.* 2>/dev/null | grep -c 'waited.*beside'; }

if ! command -v flock >/dev/null; then
  note "NOT RUN: a hung file, because there is no flock here"
else
  # ---- ordinary files behind a hung "alone" one
  fresh; LIMIT=2
  start P hung alone 1200 hold; reaches "setup: the alone file runs" "S hung"
  start Q a file 2; start Q b file 2; start Q c file 2
  for f in a b c; do reaches "three files wait at once: $f runs beside the hung file" "E $f"; done
  eq "three files wait at once: it is said once" "$(said)" 1
  eq "three files wait at once: no more at once than the machine's two slots" \
    "$(awk '$1 == "S" { n++; if (n > m) m = n } $1 == "E" { n-- } END { print m }' "$L")" 2
  start Q d file 1200; reaches "a later file doesn't wait again" "E d"
  eq "a later file doesn't say it again" "$(said)" 1
  start Q e alone 1200; holds_back "the other kind has its own wait" e hung
  : > "$C/go/hung"
  reaches "setup: the hung file ends" "E hung"; reaches "the alone file runs then" "E e"
  start Q f file 1200; reaches "setup: a file runs with the gate free" "E f"
  start R other alone 1200 hold; reaches "setup: another alone file runs" "S other"
  start Q g file 1200; holds_back "after the hung file, an ordinary file waits for an alone one again" g other
  : > "$C/go/other"; reaches "and runs after it" "E g"

  # ---- "alone" files behind a hung ordinary one
  fresh
  start P hung file 1200 hold; reaches "setup: the ordinary file runs" "S hung"
  start Q a alone 2; reaches "an alone file runs beside a hung one after its wait" "E a"
  start Q b alone 1200; reaches "the next alone file doesn't wait again" "E b"
  eq "alone files: it is said once" "$(said)" 1
  : > "$C/go/hung"; reaches "setup: the hung file ends" "E hung"
  start Q c alone 1200; reaches "setup: an alone file runs with the gate free" "E c"
  start R other file 1200 hold; reaches "setup: another file runs" "S other"
  start Q d alone 1200; holds_back "after the hung file, an alone file runs alone again" d other
  : > "$C/go/other"; reaches "and runs after it" "E d"
fi

# ================ 2 and 4. tests/run.sh in a vendored copy of one test file
P="" K="" D=""
mk() {  # mk: a released core with its own shared directory
  N=$((N + 1)); P="$WORK/c/$N" K="$WORK/c/$N/core"; D="$P/shared/core-tests-$ME"
  if ! { mkdir -p "$K/tests" "$K/tools" "$K/lib" "$K/bin" "$P/bin" && mkdir -m 700 "$P/shared" "$P/tmp"; }; then quit "a fixture"; fi
  if ! { cp "$CORE/tests/run.sh" "$CORE/tests/suite.sh" "$K/tests/" && cp "$CORE/tools/core-check.sh" "$K/tools/"; }; then quit "the files under test"; fi
  printf '9.9.9\n' > "$K/VERSION"; printf ':\n' > "$K/bin/tool"
  printf '#!/bin/sh\necho "# tests 1"\n[ ! -e "%s/broken" ]\n' "$P" > "$K/tests/test-a.sh"
  chmod 755 "$K/tests/test-a.sh"
  ( cd "$K" && find . -type f | sed 's|^\./||' | sort | xargs sha256sum > "$P/m" && mv "$P/m" MANIFEST ) || quit "a MANIFEST"
}
go() {  # go [VAR=value...]: runs the fixture's suite
  run ${LIM[@]+"${LIM[@]}"} env CORE_TESTS_DIR="$P/shared" TMPDIR="$P/tmp" PATH="$P/bin:$WORK/stub:$PATH" \
    TEST_JOBS=2 TEST_JOBS_MACHINE=4 "$@" "$K/tests/run.sh"
}
stub() {  # stub <tool> <sh code>: first on PATH for this fixture; the code finds the real tool in $real
  local real; real=$(command -v "$1") || quit "there is no $1"
  printf '#!/bin/sh\nreal="%s"\n%s\n' "$real" "$2" > "$P/bin/$1"; chmod 755 "$P/bin/$1"
}
records() { if [[ -d "$D/pass" ]]; then find "$D/pass" ! -type d | grep -c .; else echo 0; fi; }

# ---- 2. the list of scripts. Only the call that makes it is broken.
unlisted() {  # unlisted <name> <what that sort does>
  mk; stub sort "[ \"\$*\" = -u ] || exec \"\$real\" \"\$@\"
$2"
  go; code "$1: exit 1" 1
  has "$1: shellcheck is not ok" '^not ok - shellcheck'
  hasnt "$1: shellcheck is not said to pass" '^ok - shellcheck'
  eq "$1: nothing is recorded" "$(records)" 0
}
unlisted "sort fails and prints nothing" 'exit 1'
unlisted "sort prints the list and then fails" '"$real" "$@"; exit 1'
unlisted "an empty list without an error" 'cat >/dev/null; exit 0'
mk; go; code "setup: a whole list: exit 0" 0
has "setup: a whole list: shellcheck passes" '^ok - shellcheck \([1-9]'
eq "setup: a whole list: recorded" "$(records)" 1

# ---- 4. a run that fails
OTHER=$(printf 'a%.0s' {1..64})  # the record of other contents
REC=""
passed() {  # passed: a fixture with a record of its own pass, in $REC, and one of another fingerprint
  mk; go
  REC=$(find "$D/pass" -type f 2>/dev/null | head -n 1)
  if [[ -z "$REC" ]] || ! printf 'synthetic\n' > "$D/pass/$OTHER"; then quit "a recorded pass"; fi
}
gone() {  # gone <name>
  code "$1: exit 1" 1
  eq "$1: the record of these files is gone" "$([[ -e "$REC" ]] && echo there)" ""
  eq "$1: the record of other files stays" "$([[ -e "$D/pass/$OTHER" ]] && echo there)" there
}
passed; : > "$P/broken"
go CORE_TESTS_FORCE=1; gone "a forced run that fails"
rm "$P/broken"; go; code "the next plain run: exit 0" 0
hasnt "the next plain run isn't skipped" '^# SKIPPED'
has "and runs the files" '^ok - tests/test-a\.sh'

# A record of another number of files isn't used, so this run is full without being forced.
passed; : > "$P/broken"; sed 's/^files=.*/files=7/' "$REC" > "$P/r" && cat "$P/r" > "$REC"
go; gone "a plain run that fails"

passed; printf 'version=9.9.8\n' > "$P/core.lock"
go CORE_TESTS_FORCE=1; code "core-check alone fails: exit 1" 1
eq "core-check alone fails: the record stays" "$([[ -e "$REC" ]] && echo there)" there
: > "$P/broken"; go; gone "core-check and a test fail"

passed; : > "$P/broken"
stub rm 'for a in "$@"; do case $a in */pass/[0-9a-f]*) exit 1 ;; esac; done
exec "$real" "$@"'
go CORE_TESTS_FORCE=1; code "the record can't be removed: still exit 1" 1
has "the record can't be removed: it is said" '^# .*record.*pass/'
has "the record can't be removed: the totals still count the failure" '^# fail 1$'

# The helper by itself, where it must not remove.
drop() {  # drop <fingerprint>
  run env CORE_TESTS_DIR="$P/shared" "$BASH" -c '. "$1" && ts_dir && ts_record_drop "$2"' drop "$CORE/tests/suite.sh" "$1"
}
passed; chmod 770 "$D/pass"
drop "${REC##*/}"; code "a pass folder others can write: a failure" 1
eq "a pass folder others can write: the record stays" "$([[ -e "$REC" ]] && echo there)" there
chmod 700 "$D/pass"; : > "$D/keep"
drop "../keep"; eq "a name that is no fingerprint removes nothing" "$([[ -e "$D/keep" ]] && echo there)" there
drop "${REC##*/}"; code "the record of a fingerprint: removed without a failure" 0
eq "it is gone, and the other stays" "$(ls "$D/pass")" "$OTHER"

# ================ 3. the executable bits
V="$WORK/v"
if ! { mkdir -p "$V" && printf 'synthetic\n' > "$V/tool"; }; then quit "a copy"; fi
fp() {  # fp <mode>: the fingerprint of the copy with its one file in that mode
  chmod "$1" "$V/tool" || quit "chmod"
  env PATH="$WORK/stub:$PATH" "$BASH" -c '. "$1" && ts_fingerprint "$2" && printf "%s" "$TS_FP"' fp "$CORE/tests/suite.sh" "$V" 2>&1
}
differ() {  # differ <mode> <mode>
  local a b; a=$(fp "$1") b=$(fp "$2")
  out="$1: $a"$'\n'"$2: $b"
  if [[ "$a" =~ ^[0-9a-f]{64}$ && "$b" =~ ^[0-9a-f]{64}$ && "$a" != "$b" ]]; then ok; else bad "from $1 to $2: another fingerprint"; fi
}
eq "setup: the same mode, the same fingerprint" "$(fp 755)" "$(fp 755)"
differ 755 744
differ 755 754
differ 644 645
finish
