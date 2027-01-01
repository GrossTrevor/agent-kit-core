#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for the fixtures' own processes
# core-suite-speed T2 (R1, R2, R4 to R10, R14, R15, R17 to R21): tests/run.sh skips a recorded pass in a vendored copy,
# prints seconds, shares the machine's slots, and runs the notifier test alone.
#
# Every case runs the real tests/run.sh, tests/suite.sh and tools/core-check.sh in a scratch core with a few tiny test
# files. Some add lines to the scratch copy of tests/suite.sh that replace one of its functions: the count, the exit code
# and the MANIFEST check belong to tests/run.sh, and have to hold whatever that file answers.
#
# What tests/run.sh prints, as tested here (docs/specs/core-suite-speed/plan.md, "Defaults taken"; the lines marked * are
# this test's choice where the spec leaves the wording open):
#   ok - tests/<file> (tests <n>) (<s> s) *       and for a failure "not ok - tests/<file> (<s> s)" *, then what it
#           prints today. In the order of today, whatever order the files started in.
#   ok - core-check | not ok - core-check *       one test, only in a vendored copy; a failure shows core-check's output.
#   # SKIPPED <version, time of the pass as recorded, "<n> test files" *, CORE_TESTS_FORCE=1>   one line.
#   # not recorded: <why> *       a full pass in a vendored copy that can't be written down. The result stays.
#   # own limit only: <TS_WHY> *  nothing is shared (R18).
#   #   <s> s  tests/<file> *     the ten slowest, slowest first, and no other line of that form.
#   # all times: <path> *         the file with every test file's seconds.
#   The last three lines are "# tests", "# pass" and "# fail", as today: agent-verify's test evidence reads them.
# * A tests/suite.sh that is missing, can't be read to its end, lacks a function or exits: not 0, and no "# fail 0".
# * A ts_order that loses or repeats a file, and a ts_run that runs nothing: a failure, exit 1.
# * A file that changed while the suite ran leaves no record, and the result stays what the tests gave.
#
# Every run has a CORE_TESTS_DIR of its own that exists with mode 700, so the real shared directory is never used.
# Overlaps are judged by the order of the lines in one log, so a slow machine can't make one up.
# Red before T2's patch. Synthetic data only; no git history needed. SHOW=1 prints each run, KEEP=1 keeps the fixtures.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE TMPDIR
unset TS_DIR TS_WHY TS_SHARED TS_FP TS_ORDER TS_TIMES TS_REC_VERSION TS_REC_WHEN TS_REC_FILES TS_WAIT_NOTE TS_WAIT_MAX
umask 022
exec < /dev/null

ME=$(id -u) T=$'\t' NOTIFIER=test-hawthorne-notifier-hang-0-6-2.sh
CAP=60  # seconds to wait for something that takes a few
LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 120); fi
FLOCK=0; if command -v flock >/dev/null; then FLOCK=1; fi
# lib.sh's eq leaves its own text in $out when it fails, and the checks after it would read that instead of the run's.
eq() { if [[ "$2" == "$3" ]]; then ok; else local o=$out; out="got: $2"$'\n'"wanted: $3"; bad "$1"; out=$o; fi; }
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }

# ---- programs: a shellcheck that notes its calls, and a PATH without one program
mkdir -p "$WORK/sc" "$WORK/two" "$WORK/f" || quit "the scratch directories"
cat > "$WORK/sc/shellcheck" <<'EOF'
#!/bin/sh
case " $* " in *" --version "*) echo "synthetic shellcheck 1.0"; exit 0 ;; esac
echo "S sc $$" >> "$LOG"
echo "$*" >> "$LOG.sc"
rc=0
if [ -n "${SC_BAD:-}" ]; then
  case " $* " in *" $SC_BAD "*) echo "In $SC_BAD line 1: a synthetic finding"; rc=1 ;; esac
fi
sleep "${SC_SLEEP:-0}"
echo "E sc $$" >> "$LOG"
exit "$rc"
EOF
printf '#!/bin/sh\necho 2\n' > "$WORK/two/getconf"
chmod 755 "$WORK/sc/shellcheck" "$WORK/two/getconf"
without() {  # without <program> <dir>: fills <dir> with links to everything on PATH but that program
  local d f list dirs; mkdir -p "$2"; IFS=: read -r -a dirs <<<"$PATH"
  for d in "${dirs[@]}"; do
    [[ -d "$d" ]] || continue
    list=(); for f in "$d"/*; do [[ "${f##*/}" == "$1" || ! -x "$f" || -d "$f" ]] || list+=("$f"); done
    (( ${#list[@]} == 0 )) || ln -s "${list[@]}" "$2/" 2>/dev/null  # a name that is there already came first on PATH
  done
  [[ -x "$2/bash" && ! -e "$2/$1" ]] || quit "a PATH without $1"
}
without shellcheck "$WORK/nosc"
without flock "$WORK/noflock"
BASE="$WORK/sc:$PATH"

# ---- a fixture: $P holds core/ (and core.lock), its own shared directory and its own TMPDIR
N=0
tfile() {  # tfile <file> <tests> [<sh code>] [<exit code>]: a test file that logs its start and its end
  local kind=file; case $1 in test-kit-rules.sh|test-tools-check.sh|"$NOTIFIER") kind=alone ;; esac
  cat > "$C/tests/$1" <<EOF
#!/bin/sh
echo "S $kind $1" >> "\$LOG"
${3:-:}
echo "# tests $2"
echo "# pass $2"
echo "# fail 0"
echo "E $kind $1" >> "\$LOG"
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
WRAP='eval "ts_run_real$(declare -f ts_run | sed 1s/^ts_run//)"'  # a replaced ts_run can still call the real one
go() {  # go [VAR=value...]: runs the fixture's suite
  : > "$L"; : > "$L.sc"
  run ${LIM[@]+"${LIM[@]}"} env CORE_TESTS_DIR="$P/shared" TMPDIR="$P/tmp" PATH="$BASE" LOG="$L" TEST_JOBS=2 TEST_JOBS_MACHINE=4 "$@" "$C/tests/run.sh"
}

# ---- what a run did
started() { sed -n -E 's/^S (file|alone) //p' "$L"; }
records() { if [[ -d "$D/pass" ]]; then find "$D/pass" ! -type d | grep -c .; else echo 0; fi; }
record() { find "$D/pass" ! -type d 2>/dev/null | head -n 1; }
ran_all() {  # ran_all <name>: every test file ran once, and shellcheck ran
  eq "$1: every test file ran once" "$(started | sort)" "$(cd "$C/tests" && printf '%s\n' test-*.sh | sort)"
  eq "$1: shellcheck ran" "$([[ -s "$L.sc" ]] && echo yes)" yes
}
totals() { eq "$1: the last three lines are the totals" "$(tail -n 3 <<<"$out")" "# tests $2"$'\n'"# pass $3"$'\n'"# fail $4"; }
full() { ran_all "$1"; hasnt "$1: nothing is skipped" 'SKIPPED'; }
red() {  # red <name>: a failure, and nothing that reads as a pass
  code "$1: exit 1" 1
  has "$1: a failure is counted" '^# fail [1-9]'
  hasnt "$1: nothing is skipped" 'SKIPPED'
}
skips() {  # skips <name>: the recorded pass was used
  code "$1: exit 0" 0
  eq "$1: one # SKIPPED line" "$(grep -c '^# SKIPPED' <<<"$out")" 1
  eq "$1: no test file ran" "$(started)" ""
  eq "$1: shellcheck didn't run" "$(cat "$L.sc")" ""
  totals "$1" 1 1 0
}
plain() { sed -E -e '/^# (tests|pass|fail) [0-9]+$/b' -e "/^# shellcheck isn't/b" -e '/^# /d' -e '/^ok - core-check/d' -e '/^(not )?ok - /s/ \([0-9]+ s\)$//' <<<"$out"; }
# peak: the most that ran at once, and how many starts broke an "alone" file's peace
peak() { awk '$1 == "S" { if (a || ($2 == "alone" && n)) v++; n++; if ($2 == "alone") a++; if (n > m) m = n }
  $1 == "E" { n--; if ($2 == "alone") a-- } END { print m + 0, v + 0 }' "$1"; }
limit() {  # limit <name> <most at once>
  local p o=$out; p=$(peak "$L"); out="peak and broken: $p"$'\n'"$(cat "$L")"
  if (( ${p% *} >= 1 && ${p% *} <= $2 )); then ok; else bad "$1: at most $2 at once"; fi
  if [[ "${p#* }" == 0 ]]; then ok; else bad "$1: nothing runs beside an alone file"; fi
  out=$o
}

# ======== the core's own repo: no MANIFEST (R6), and today's output
mk
go; code "no MANIFEST: exit 0" 0
full "no MANIFEST"
eq "no MANIFEST: today's output, but for the seconds and the # lines" "$(plain)" "ok - tests/test-a.sh (tests 3)
ok - tests/test-b.sh (tests 2)
ok - tests/test-c.sh (tests 1)
ok - shellcheck (8 files)
# tests 4
# pass 4
# fail 0"
has "R9: the seconds are on the result line" '^ok - tests/test-a\.sh \(tests 3\) \([0-9]+ s\)$'
hasnt "no MANIFEST: core-check isn't run" 'core-check'
hasnt "no MANIFEST: nothing about a record" 'recorded'
hasnt "slots are shared: no word about its own limit" 'own limit'
totals "no MANIFEST" 4 4 0
eq "no MANIFEST: no record" "$(records)" 0
eq "nothing is left in TMPDIR" "$(ls -A "$P/tmp")" ""
go; code "no MANIFEST, again: exit 0" 0
full "no MANIFEST, again"

# A library that finds a good record every time still can't make this repo's own suite skip.
mk
lib "ts_fingerprint() { TS_FP=$(printf x | sha256sum | cut -c1-64); }
ts_record_read() { TS_REC_VERSION=9.9.9 TS_REC_WHEN=2027-01-01T00:00:00Z TS_REC_FILES=3; }"
go; code "no MANIFEST, a library that always has a record: exit 0" 0
full "no MANIFEST, a library that always has a record"
eq "no MANIFEST, a library that always has a record: none is written" "$(records)" 0
go CORE_TESTS_FORCE=1; code "no MANIFEST, forced: exit 0" 0
full "no MANIFEST, forced"

# ======== a vendored copy: design.md's table, row by row
mk; seal
go; code "no record: exit 0" 0
full "no record"
has "no record: core-check counts as one test" '^ok - core-check'
totals "no record" 5 5 0
eq "no record: the pass is recorded" "$(records)" 1
# A date of the past in the record, so that a line with the time of now is seen.
r=$(record); [[ -n "$r" ]] && { sed 's/^when=.*/when=2001-02-03T04:05:06Z/' "$r" > "$P/r" && cat "$P/r" > "$r"; }
go; skips "a good record"
line=$(grep '^# SKIPPED' <<<"$out"); out=$line
has "R2: the version" '9\.9\.9'
has "R2: when the pass was recorded" '2001-02-03T04:05:06Z'
has "R2: how many files it covered" '(^|[^0-9])3 test files'
has "R2: how to force a run" 'CORE_TESTS_FORCE=1'
go CORE_TESTS_FORCE=0; skips "CORE_TESTS_FORCE=0 forces nothing"
go TEST_JOBS=1; skips "another TEST_JOBS"

go CORE_TESTS_FORCE=1; code "R8, forced over a good record: exit 0" 0
full "R8, forced over a good record"
totals "R8, forced over a good record" 5 5 0
eq "R8: the forced pass is recorded anew" "$(grep -c 2001-02-03 "$(record)" 2>/dev/null)" 0

# core.lock isn't part of the contents, so only core-check can tell (R5).
printf 'version=9.9.8\n' > "$P/core.lock"
go; red "R5, core.lock pins another version, over a good record"
full "R5, core.lock pins another version, over a good record"
has "R5: core-check's failure is a result" '^not ok - core-check'
has "R5: with its reason" 'core\.lock pins 9\.9\.8'
totals "R5" 5 4 1
go CORE_TESTS_FORCE=1; red "R5, forced"
printf 'version=9.9.9\n' > "$P/core.lock"
go; skips "core.lock pins this version: the record still counts"

# An edit that isn't in the MANIFEST, over a good record.
printf '# an edit\n' >> "$C/lib/one.sh"
go; red "an edited file"
full "an edited file"
has "an edited file: core-check names it" 'changed or missing: lib/one\.sh'
eq "an edited file: no second record" "$(records)" 1
# The next release, with that edit: another fingerprint.
seal
go; code "R3, another release: exit 0" 0
full "R3, another release"
go; skips "R3, another release, again"

# An unusable record: full run, and a new record.
for r in "$D"/pass/*; do [[ ! -f "$r" ]] || printf 'echo synthetic\n' > "$r"; done
go; code "R7, a malformed record: exit 0" 0
full "R7, a malformed record"
go; skips "R7, a malformed record is replaced"

# Forced with no record: it is recorded all the same.
mk; seal
go CORE_TESTS_FORCE=1; code "forced, no record: exit 0" 0
eq "forced, no record: the pass is recorded" "$(records)" 1

mk; seal; printf 'version=9.9.8\n' > "$P/core.lock"
go; red "R4, core.lock pins another version, no record"
eq "R4, core-check failed: no record" "$(records)" 0

# ======== no record unless everything passed (R4). The constant fingerprint makes tests/run.sh the one that decides.
FIXED="ts_fingerprint() { TS_FP=$(printf y | sha256sum | cut -c1-64); }"
mk; tfile test-b.sh 2 'echo "not ok - a synthetic failure"; echo "    its detail"' 1; lib "$FIXED"; seal
go; red "a failing test"
full "a failing test"
eq "a failing test: no record" "$(records)" 0
has "R9: the seconds are on a failure's line too" '^not ok - tests/test-b\.sh \([0-9]+ s\)$'
eq "a failing test: today's output" "$(plain)" "ok - tests/test-a.sh (tests 3)
not ok - tests/test-b.sh
    not ok - a synthetic failure
        its detail
    # tests 2
    # pass 2
    # fail 0
    # tests 2
    # pass 2
    # fail 0
ok - tests/test-c.sh (tests 1)
ok - shellcheck (8 files)
# tests 5
# pass 4
# fail 1"
go; red "a failing test, again"

mk; tfile "$NOTIFIER" 1 : 3; lib "$FIXED"; seal
go; red "a failing alone file"
has "a failing alone file: its line" "^not ok - tests/${NOTIFIER//./\\.}"
eq "a failing alone file: no record" "$(records)" 0

mk; lib "$FIXED"; seal
go SC_BAD=lib/one.sh; red "a failing shellcheck"
has "a failing shellcheck: its line" '^not ok - shellcheck'
has "a failing shellcheck: what it found" '^    In lib/one\.sh line 1: a synthetic finding'
totals "a failing shellcheck" 5 4 1
eq "a failing shellcheck: no record" "$(records)" 0

go PATH="$WORK/nosc"; code "no shellcheck: exit 0, as today" 0
has "no shellcheck: it says so, as today" "^# shellcheck isn't on PATH: NOT RUN$"
totals "no shellcheck" 4 4 0
eq "no shellcheck: no record" "$(records)" 0

mk; tfile test-b.sh 2 'echo "# changed by a test" >> lib/one.sh'; seal
go; code "a file changed while the suite ran: the result stays" 0
eq "a file changed while the suite ran: no record" "$(records)" 0

# ======== a record that can't be written (R7)
mk; seal; mkdir -m 700 "$D"; : > "$D/pass"
go; code "R7, the record can't be written: exit 0" 0
full "R7, the record can't be written"
has "R7: it says so, with the reason" '^# not recorded: .*pass'
totals "R7, the record can't be written" 5 5 0
# core-check lists files only, so a link passes it, and there is no fingerprint.
mk; seal; ln -s one.sh "$C/lib/link"
go; code "R7, no fingerprint: exit 0" 0
full "R7, no fingerprint"
has "R7, no fingerprint: it says so" '^# not recorded: .'
eq "R7, no fingerprint: no record" "$(records)" 0
# No shared directory at all.
mk; lib 'ts_dir() { TS_DIR="" TS_WHY="a synthetic reason"; return 1; }'; seal
go; code "no shared directory: exit 0" 0
full "no shared directory"
has "no shared directory: not recorded" '^# not recorded: .'
has "R18, no shared directory: it says so" '^# own limit only: .'
p=$(sed -n 's/^# all times: //p' <<<"$out")
eq "R9, no shared directory: the printed file has every file" "$(cut -f1 "$p" 2>/dev/null | sort)" $'tests/test-a.sh\ntests/test-b.sh\ntests/test-c.sh'
go; code "no shared directory, again: exit 0" 0
full "no shared directory, again"

# ======== a tests/suite.sh that doesn't do its job
broken() {  # broken <name> [<what it has to name>]
  if (( rc != 0 )); then ok; else bad "$1: not exit 0"; fi
  hasnt "$1: it never says passed" '^# fail 0|SKIPPED'
  if [[ -n "${2:-}" ]]; then has "$1: it names the file" "$2"; fi
}
mk; rm "$C/tests/suite.sh"; go; broken "no tests/suite.sh" 'suite\.sh'
mk; lib 'if then'; go; broken "a tests/suite.sh with a syntax error at its end" 'suite\.sh'
mk; : > "$C/tests/suite.sh"; go; broken "an empty tests/suite.sh" 'suite\.sh'
mk; lib 'unset -f ts_run'; go; broken "a tests/suite.sh without ts_run" 'suite\.sh'
mk; lib 'unset -f ts_record_read'; go; broken "a tests/suite.sh without ts_record_read" 'suite\.sh'
mk; lib 'exit 0'; go; broken "a tests/suite.sh that exits 0"
mk; lib 'ts_order() { exit 0; }'; go; broken "a ts_order that exits 0"

ZERO=""; for f in ts_dir ts_fingerprint ts_record_read ts_record_write ts_order ts_times_write ts_slots_init ts_run; do ZERO+="$f() { return 0; }"$'\n'; done
for how in "no MANIFEST" "a MANIFEST"; do
  mk; tfile test-b.sh 2 : 1; printf '%s' "$ZERO" > "$C/tests/suite.sh"; if [[ "$how" == a* ]]; then seal; fi
  go; broken "every function answers 0, $how"
done

# The results are counted against the list tests/run.sh made itself.
mk; lib "$FIXED"; lib 'ts_order() { TS_ORDER=("${@:2}"); }'; seal
go; red "a ts_order that loses a file"
has "a ts_order that loses a file: the lost one failed" '^not ok - tests/test-a\.sh'
eq "a ts_order that loses a file: no record" "$(records)" 0
mk; lib 'ts_order() { TS_ORDER=("$1" "$1" "${@:3}"); }'
go; red "a ts_order that gives one file for another"
has "a ts_order that gives one file for another: the lost one failed" '^not ok - tests/test-b\.sh'
mk; lib "$FIXED"; lib 'ts_order() { TS_ORDER=("$@" "$1"); }'; seal
go; red "a ts_order that repeats a file"
eq "a ts_order that repeats a file: no record" "$(records)" 0
mk; lib 'ts_order() { TS_ORDER=(); }'
go; red "a ts_order that gives nothing"
mk; lib "$FIXED"; lib 'ts_run() { return 0; }'; seal
go; red "a ts_run that runs nothing"
totals "a ts_run that runs nothing" 5 1 4
eq "a ts_run that runs nothing: no record" "$(records)" 0
mk; lib "$WRAP"; lib 'ts_run() { case " $* " in *" shellcheck "*) return 0 ;; esac; ts_run_real "$@"; }'
go; red "a ts_run that drops the shellcheck slices"
has "a ts_run that drops the shellcheck slices: shellcheck failed" '^not ok - shellcheck'

# ======== the seconds, the ten slowest and the order (R9, R10): a ts_run whose seconds are given
mk; rm "$C"/tests/test-[abc].sh
SECS="" i=0
for s in 40 7 300 12 90 1 55 210 33 8 150 61; do i=$((i + 1)); f=$(printf 'test-t%02d.sh' "$i"); tfile "$f" 1; SECS+="$s tests/$f"$'\n'; done
tfile "$NOTIFIER" 1; SECS+="500 tests/$NOTIFIER"
printf '%s\n' "$SECS" > "$P/secs"
lib "$WRAP"
lib 'ts_run() { ts_run_real "$@"; awk -v f="tests/$(basename "${@: -1}")" '"'"'$2 == f { print $1 }'"' '$P/secs'"' > "$res/$2.s"
  if [[ -s "$res/$2.s" ]]; then cat "$res/$2.s" > "$res/$2.sec"; fi; }'
go TEST_JOBS=1; code "seconds: exit 0" 0
eq "no times yet: the order of today, an alone file last" "$(started)" "$(printf 'test-t%02d.sh\n' 1 2 3 4 5 6 7 8 9 10 11 12; echo "$NOTIFIER")"
has "R9: each file's own seconds" '^ok - tests/test-t03\.sh \(tests 1\) \(300 s\)$'
has "R9: each file's own seconds, an alone file too" '^ok - tests/test-hawthorne-notifier-hang-0-6-2\.sh \(tests 1\) \(500 s\)$'
eq "R9: the ten slowest, slowest first" "$(sed -n -E 's/^# +([0-9]+) s +(tests\/.*)$/\1 \2/p' <<<"$out")" "$(sort -rn "$P/secs" | head -n 10)"
totals "seconds" 14 14 0
eq "R9: one line with the path" "$(grep -c '^# all times: /' <<<"$out")" 1
p=$(sed -n 's/^# all times: //p' <<<"$out")
eq "R9: that file has all of them" "$(sort "$p" 2>/dev/null)" "$(sed -E "s/^([0-9]+) (.*)/\2$T\1/" "$P/secs" | sort)"
tfile test-t13.sh 1
go TEST_JOBS=1; code "slowest first: exit 0" 0
eq "R10: the file without a time, then the slowest first" "$(started | grep '^test-t')" "test-t13.sh"$'\n'"$(grep test-t "$P/secs" | sort -rn | sed 's|.*/||')"
eq "R10: the result lines keep today's order" "$(sed -n -E 's/^ok - (tests[^ ]*) .*/\1/p' <<<"$out")" "$(cd "$C" && printf '%s\n' tests/test-*.sh)"
printf 'synthetic damage\n' >> "$D/times.tsv"
go TEST_JOBS=1; code "R10, a damaged times file: exit 0" 0
eq "R10, a damaged times file: the order of today" "$(started | grep '^test-t')" "$(cd "$C/tests" && printf '%s\n' test-t*.sh)"

# A file that takes time shows it: the seconds aren't only ever those of a quick one.
mk; tfile test-b.sh 2 'sleep 2.2'
go; code "a slow file: exit 0" 0
has "R9: a file of 2.2 s shows at least 2" '^ok - tests/test-b\.sh \(tests 2\) \(([2-9]|[1-9][0-9]+) s\)$'

# ======== TEST_JOBS and TEST_JOBS_MACHINE (R14, R15)
MEET='n=0; while [ "$(grep -c "^S file" "$LOG")" -lt 2 ] && [ "$n" -lt 300 ]; do sleep 0.1; n=$((n + 1)); done; [ "$n" -lt 300 ] || exit 1'
mk; tfile test-a.sh 1 "$MEET"; tfile test-b.sh 1 "$MEET"
for f in test-c.sh test-d.sh test-e.sh test-f.sh; do tfile "$f" 1 'sleep 0.2'; done
go SC_SLEEP=0.2; code "TEST_JOBS=2: two files run at once" 0
limit "TEST_JOBS=2" 2
go TEST_JOBS='' PATH="$WORK/two:$BASE"; code "no TEST_JOBS: as many as the machine has cores" 0
limit "no TEST_JOBS, 2 cores" 2
rm "$C/tests/test-a.sh" "$C/tests/test-b.sh"
go TEST_JOBS=1 SC_SLEEP=0.1; code "TEST_JOBS=1: exit 0" 0
limit "TEST_JOBS=1" 1
if (( FLOCK )); then
  go TEST_JOBS=4 TEST_JOBS_MACHINE=1 SC_SLEEP=0.1; code "TEST_JOBS_MACHINE=1: exit 0" 0
  limit "TEST_JOBS=4, TEST_JOBS_MACHINE=1" 1
fi
for v in 0 -1 x 08; do
  go TEST_JOBS="$v"; code "TEST_JOBS=$v: exit 2" 2
  has "TEST_JOBS=$v: today's message" "^TEST_JOBS must be a whole number from 1, not '$v'$"
  go TEST_JOBS_MACHINE="$v"; code "TEST_JOBS_MACHINE=$v: exit 2" 2
  has "TEST_JOBS_MACHINE=$v: it says which" 'TEST_JOBS_MACHINE'
  hasnt "TEST_JOBS_MACHINE=$v: no results" '^(ok|not ok|# tests|# pass|# SKIPPED)'
  eq "TEST_JOBS_MACHINE=$v: nothing ran" "$(cat "$L")" ""
done

# ======== shellcheck in slices of at most 40 files
mk; mkdir -p "$C/lib/sub" "$C/hooks" "$C/tests/mocks/one/kit" "$C/tests/mocks/one/bin"
for (( i = 1; i <= 90; i++ )); do printf ':\n' > "$C/lib/sub/f$i.sh"; done
for f in hooks/h.sh tests/mocks/one/kit/k.sh tests/mocks/one/bin/b; do printf ':\n' > "$C/$f"; done
want=$(cd "$C" && { find lib hooks tools tests/mocks/one/kit -name '*.sh'; find bin tests/mocks/one/bin -type f; find tests -maxdepth 1 -name '*.sh'; } | sort)
n=$(grep -c . <<<"$want")
for j in 1 3; do
  go TEST_JOBS="$j"; code "slices, TEST_JOBS=$j: exit 0" 0
  has "slices, TEST_JOBS=$j: one line for them all" "^ok - shellcheck \\($n files\\)$"
  eq "slices, TEST_JOBS=$j: one line only" "$(grep -c 'ok - shellcheck' <<<"$out")" 1
  eq "slices, TEST_JOBS=$j: every script once" "$(sed 's/^-x -S style //' "$L.sc" | tr ' ' '\n' | sort)" "$want"
  out=$(awk '{ print NF - 3 }' "$L.sc")
  if [[ -n "$out" ]] && awk '$1 > 40 || $1 < 1 { bad = 1 } END { exit bad }' <<<"$out"; then ok; else bad "slices, TEST_JOBS=$j: at most 40 files each"; fi
done
go SC_BAD=lib/sub/f50.sh; red "one bad slice"
has "one bad slice: what it found" 'In lib/sub/f50\.sh line 1'
totals "one bad slice" 4 3 1

# ======== R18: nothing shared, and the alone files still run last and alone
mk
for f in test-d.sh test-kit-rules.sh test-tools-check.sh "$NOTIFIER"; do tfile "$f" 1 'sleep 0.3'; done
for how in noflock flock; do
  if [[ $how == noflock ]]; then p="$WORK/sc:$WORK/noflock"; else p=$BASE; (( FLOCK )) || continue; fi
  go PATH="$p" TEST_JOBS=4; code "the alone files, $how: exit 0" 0
  if [[ $how == noflock ]]; then
    has "R18, no flock: it says so, with the reason" '^# own limit only: .*flock'
    eq "R18, no flock: once" "$(grep -c 'own limit' <<<"$out")" 1
    eq "no flock: the alone files are last" "$(started | tail -n 3 | sort)" "$(printf '%s\n' "$NOTIFIER" test-kit-rules.sh test-tools-check.sh)"
  fi
  ran_all "the alone files, $how"
  limit "the alone files, $how" 4
done
# R19: the limit in the real file is still 10 s, for both of its cases.
out=$(cat "$CORE/tests/$NOTIFIER")
eq "R19: both of the notifier test's limits are 10 s" "$(grep -cE "^(sleep 75|exit 0)' 10$" <<<"$out")" 2
eq "R19: and it has no other case" "$(grep -c '^bound_case ' <<<"$out")" 2

# ======== two suites on one machine (R14, R17, R20, R21)
bg() {  # bg <core> <output file> [VAR=value...]: a suite in the background, sharing this fixture's directory and log
  local c=$1 o=$2; shift 2
  ${LIM[@]+"${LIM[@]}"} env CORE_TESTS_DIR="$P/shared" TMPDIR="$P/tmp" PATH="$BASE" LOG="$L" GO="$P/go" "$@" "$c/tests/run.sh" > "$o" 2>&1 &
}
until_has() {  # until_has <pattern> <file>
  local t0=$SECONDS; while (( SECONDS - t0 < CAP )); do if grep -qE -- "$1" "$2" 2>/dev/null; then return 0; fi; sleep 0.1; done; return 1
}
HOLD='n=0; while [ ! -e "$GO" ] && [ "$n" -lt 900 ]; do sleep 0.1; n=$((n + 1)); done'
if (( FLOCK )); then
  mk
  for f in test-a.sh test-b.sh test-c.sh test-d.sh; do tfile "$f" 1 'sleep 0.2'; done
  tfile "$NOTIFIER" 1 'sleep 0.4'
  cp -R "$C" "$P/second"; : > "$L"; : > "$L.sc"
  bg "$C" "$P/o1" TEST_JOBS=4 TEST_JOBS_MACHINE=3 SC_SLEEP=0.2; p1=$!
  bg "$P/second" "$P/o2" TEST_JOBS=4 TEST_JOBS_MACHINE=3 SC_SLEEP=0.2; p2=$!
  wait "$p1"; rc=$?; out=$(cat "$P/o1"); code "two suites: the first exits 0" 0
  wait "$p2"; rc=$?; out=$(cat "$P/o2"); code "two suites: the second exits 0" 0
  eq "two suites: every file of both ran" "$(started | grep -c .)" 10
  limit "two suites" 3

  # The first suite holds the only slot, and the second says that it waits.
  mk; lib 'TS_WAIT_NOTE=1'; cp -R "$C" "$P/second"; tfile test-a.sh 1 "$HOLD"; : > "$L"; : > "$L.sc"
  bg "$C" "$P/o1" TEST_JOBS=1 TEST_JOBS_MACHINE=1; p1=$!
  until_has '^S file test-a' "$L" || true
  bg "$P/second" "$P/o2" TEST_JOBS=2 TEST_JOBS_MACHINE=1; p2=$!
  until_has '^# waiting for' "$P/o2"; rc=$?; out=$(cat "$P/o2"); code "R17: it says that it waits, while it waits" 0
  : > "$P/go"
  wait "$p1"; rc=$?; out=$(cat "$P/o1"); code "R17: the first suite exits 0" 0
  wait "$p2"; rc=$?; out=$(cat "$P/o2"); code "R17: the second suite exits 0" 0
  eq "R17: the line, once" "$(grep -c "^# waiting for another suite's test files$" <<<"$out")" 1

  # An alone file beside one that never ends: it gives up waiting, and says so.
  mk; lib 'TS_WAIT_MAX=1'; cp -R "$C" "$P/second"; tfile test-a.sh 1 "$HOLD"; : > "$L"; : > "$L.sc"
  C2=$C; C="$P/second"; tfile "$NOTIFIER" 1; C=$C2
  bg "$C" "$P/o1" TEST_JOBS=1 TEST_JOBS_MACHINE=3; p1=$!
  until_has '^S file test-a' "$L" || true
  bg "$P/second" "$P/o2" TEST_JOBS=1 TEST_JOBS_MACHINE=3; p2=$!
  until_has "^E alone $NOTIFIER" "$L"; rc=$?; out=$(cat "$L" "$P/o2"); code "R21: the alone file runs in the end" 0
  : > "$P/go"
  wait "$p1"; rc=$?; out=$(cat "$P/o1"); code "R21: the first suite exits 0" 0
  wait "$p2"; rc=$?; out=$(cat "$P/o2"); code "R21: the second suite exits 0" 0
  has "R21: it says so" "^# .*$NOTIFIER.*waited|^# .*waited.*$NOTIFIER"
else
  echo "# there is no flock on this machine: the cases with two suites did NOT run"
fi
finish
