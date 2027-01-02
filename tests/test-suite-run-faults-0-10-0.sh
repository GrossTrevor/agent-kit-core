#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for the fixtures' own processes
# core-suite-speed T2, beside tests/test-suite-run-0-10-0.sh, whose header says what tests/run.sh prints: the faults in
# tests/run.sh that test lets through.
#   1. A record made with another number of test files is used.
#   2. A copy without a fingerprint is skipped.
#   3. Without wait -n (bash before 4.3), TEST_JOBS=1 starts every file at once.
#   4. Without TEST_JOBS, the files run one after another.
#
# Every case runs the real tests/run.sh, tests/suite.sh and tools/core-check.sh in a scratch core with a few tiny test
# files. Lines added to the scratch copy of tests/suite.sh replace a function, or wait itself.
# What ran at once is judged by the order of the lines in one log, never by how long something took, and every wait
# ends by itself. Every run has a CORE_TESTS_DIR of its own, so the real shared directory is never used.
# Red before T2's patch. Synthetic data only; no git history needed. SHOW=1 prints each run, KEEP=1 keeps the fixtures.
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
LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 120); fi
# lib.sh's eq leaves its own text in $out when it fails, and the checks after it would read that instead of the run's.
eq() { if [[ "$2" == "$3" ]]; then ok; else local o=$out; out="got: $2"$'\n'"wanted: $3"; bad "$1"; out=$o; fi; }
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }

# ---- programs: a shellcheck that notes its calls, and a machine of three cores
mkdir -p "$WORK/stub" "$WORK/three" "$WORK/f" || quit "the scratch directories"
cat > "$WORK/stub/shellcheck" <<'EOF'
#!/bin/sh
case " $* " in *" --version "*) echo "synthetic shellcheck 1.0"; exit 0 ;; esac
echo "$*" >> "$LOG.sc"
EOF
printf '#!/bin/sh\necho 3\n' > "$WORK/three/getconf"
chmod 755 "$WORK/stub/shellcheck" "$WORK/three/getconf"

# ---- a fixture: $P holds core/, its own shared directory and its own TMPDIR
N=0
tfile() {  # tfile <file> <tests> [<sh code>] [<exit code>]: a test file that logs its start and its end
  cat > "$C/tests/$1" <<EOF
#!/bin/sh
echo "S $1" >> "\$LOG"
${3:-:}
echo "# tests $2"
echo "E $1" >> "\$LOG"
exit ${4:-0}
EOF
  chmod 755 "$C/tests/$1"
}
mk() {  # mk: a core of three test files, without a MANIFEST
  N=$((N + 1)); P="$WORK/f/$N" C="$WORK/f/$N/core" L="$WORK/f/$N/log"; D="$P/shared/core-tests-$ME"
  if ! { mkdir -p "$C/tests" "$C/tools" "$C/lib" "$C/bin" && mkdir -m 700 "$P/shared" "$P/tmp"; }; then quit "a fixture"; fi
  if ! { cp "$CORE/tests/run.sh" "$CORE/tests/suite.sh" "$C/tests/" && cp "$CORE/tools/core-check.sh" "$C/tools/"; }; then quit "the files under test"; fi
  printf '9.9.9\n' > "$C/VERSION"
  printf ':\n' > "$C/bin/tool"
  printf '# a synthetic library\n' > "$C/lib/one.sh"
  tfile test-a.sh 3; tfile test-b.sh 2; tfile test-c.sh 1
}
seal() {  # seal: makes the fixture a vendored release, as it is now
  ( cd "$C" && rm -f MANIFEST && find . -type f ! -name MANIFEST | sed 's|^\./||' | sort | xargs sha256sum > "$P/m" && mv "$P/m" MANIFEST ) || quit "a MANIFEST"
}
lib() { printf '\n%s\n' "$1" >> "$C/tests/suite.sh"; }  # lib <code>: replaces a function of the fixture's tests/suite.sh
go() {  # go [VAR=value...]: runs the fixture's suite; the machine's own limit is never what holds a file back
  : > "$L"; : > "$L.sc"
  run ${LIM[@]+"${LIM[@]}"} env CORE_TESTS_DIR="$P/shared" TMPDIR="$P/tmp" PATH="$WORK/stub:$PATH" LOG="$L" TEST_JOBS_MACHINE=9 "$@" "$C/tests/run.sh"
}

# ---- what a run did
started() { sed -n 's/^S //p' "$L"; }
records() { if [[ -d "$D/pass" ]]; then find "$D/pass" ! -type d | grep -c .; else echo 0; fi; }
full() {  # full <name>: every test file ran once, shellcheck ran, and nothing was skipped
  eq "$1: every test file ran once" "$(started | sort)" "$(cd "$C/tests" && printf '%s\n' test-*.sh | sort)"
  eq "$1: shellcheck ran" "$([[ -s "$L.sc" ]] && echo yes)" yes
  hasnt "$1: nothing is skipped" 'SKIPPED'
}
skips() {  # skips <name> <test files>: the record was used
  code "$1: exit 0" 0
  has "$1: it says so" "^# SKIPPED .*[^0-9]$2 test files"
  eq "$1: no test file ran" "$(started)" ""
}
peak() { awk '$1 == "S" { n++; if (n > m) m = n } $1 == "E" { n-- } END { print m + 0 }' "$L"; }  # the most at once

# ======== 1. a record with another number of test files (R4). The fingerprint never changes, so only the count can tell.
mk; lib "ts_fingerprint() { TS_FP=$(printf z | sha256sum | cut -c1-64); }"; seal
go TEST_JOBS=2; code "the first pass: exit 0" 0
full "the first pass"
go TEST_JOBS=2; skips "the same files" 3
tfile test-d.sh 1; seal
go TEST_JOBS=2; code "a test file more than in the record: exit 0" 0
full "a test file more than in the record"
go TEST_JOBS=2; skips "the record of the new number" 4
rm "$C/tests/test-a.sh"; seal
go TEST_JOBS=2; code "a test file fewer than in the record: exit 0" 0
full "a test file fewer than in the record"

# ======== 2. no fingerprint, and a library that finds a good record all the same (R7)
mk
lib 'ts_fingerprint() { TS_FP=""; return 1; }
ts_record_read() { TS_REC_VERSION=9.9.9 TS_REC_WHEN=2027-01-01T00:00:00Z TS_REC_FILES=3; }'
seal
go TEST_JOBS=2; code "no fingerprint: exit 0" 0
full "no fingerprint"
eq "no fingerprint: no record" "$(records)" 0

# ======== 3. a bash without wait -n: one file at a time, as TEST_JOBS=1 says (R14)
mk
lib 'wait() { if [[ "${1:-}" == -n ]]; then echo "wait: -n: invalid option" >&2; return 2; fi; builtin wait "$@"; }'
tfile test-a.sh 3 'sleep 1'; tfile test-b.sh 2 'sleep 1' 1; tfile test-c.sh 1 'sleep 1'
go TEST_JOBS=1; code "no wait -n: the failing file makes it exit 1" 1
full "no wait -n"
eq "no wait -n: one file at a time" "$(peak)" 1
eq "no wait -n: each file's own result" "$(sed -n -E 's/^((not )?ok - tests\/[^ ]*).*/\1/p' <<<"$out")" "ok - tests/test-a.sh
not ok - tests/test-b.sh
ok - tests/test-c.sh"
has "no wait -n: the failure is counted" '^# fail 1$'

# ======== 4. no TEST_JOBS: as many at once as there are cores (R14), with no times to go by
# A file ends only once three have started. The first to give up frees the others, so a suite that runs them one after
# another ends too. The second after that is for a fourth file that shouldn't be there.
MEET='n=0; while [ "$(grep -c "^S" "$LOG")" -lt 3 ] && [ ! -e "$LOG.late" ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done
[ "$n" -lt 300 ] || : > "$LOG.late"
sleep 1'
mk
for f in test-a.sh test-b.sh test-c.sh test-d.sh test-e.sh; do tfile "$f" 1 "$MEET"; done
eq "no TEST_JOBS: there are no times yet" "$([[ -e "$D/times.tsv" ]] && echo times)" ""
go PATH="$WORK/three:$WORK/stub:$PATH"; code "no TEST_JOBS: exit 0" 0
full "no TEST_JOBS"
eq "no TEST_JOBS, 3 cores: three files at once, and no more" "$(peak)" 3
finish
