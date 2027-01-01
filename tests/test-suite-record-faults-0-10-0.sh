#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for the suite library's own process, and for the stubs
# core-suite-speed T1.1 (R1, R3, R4, R7, R9, R10), beside tests/test-suite-record-0-10-0.sh, whose header is the contract
# of tests/suite.sh: the faults that test lets through. Most need a tool that misbehaves, so a stub stands first on PATH.
# Green from the start: each check but the one named setup was seen failing on a copy of tests/suite.sh with one fault put in.
#
# The real /tmp/claude-<uid> is never touched: the library under test is a copy in which a literal /tmp is a directory
# in $WORK. Synthetic data only; no git history needed. SHOW=1 prints each call, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE
unset TS_DIR TS_WHY TS_FP TS_REC_VERSION TS_REC_WHEN TS_REC_FILES TS_ORDER TS_TIMES TMPDIR CDPATH
umask 022
exec < /dev/null  # a command given an empty file name reads stdin, and would wait for a terminal

REAL="$CORE/tests/suite.sh" SUT="$WORK/suite.sh" FT="$WORK/faketmp" ME=$(id -u) T=$'\t'
H64=$(printf 'synthetic' | sha256sum); H64=${H64%% *}
LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 30); fi
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
mkdir -p "$FT" "$WORK/c" "$WORK/stub" || quit "the scratch directories"
chmod 1777 "$FT"

# The copy: /tmp as a path of its own becomes $FT. "$dir/tmp.XXXX" and the like stay.
[[ -f "$REAL" ]] || quit "there is no tests/suite.sh"
sed -E -e ':a' -e 's#(^|[^A-Za-z0-9_})*.])/tmp($|[^A-Za-z0-9_.-])#\1@FT@\2#' -e 'ta' "$REAL" | sed "s#@FT@#$FT#g" > "$SUT"
# Without this the cases below would use the real one.
grep -qF "$FT/claude-" "$SUT" || quit "the copy still names the real /tmp/claude-<uid>"

# ts <CORE_TESTS_DIR, or - for unset> <code> [args...]: the code in a fresh bash that has sourced the library. $rc is the
# code's status; 97 when the library can't be sourced and 98 when the code never came to its end, so neither ever
# passes for a refusal.
PRE=""
ts() {
  local d=$1 c=$2 e=(-u CORE_TESTS_DIR -u TMPDIR); shift 2
  if [[ "$d" != - ]]; then e+=("CORE_TESTS_DIR=$d"); fi
  rm -f "$WORK/end"
  out=$(${LIM[@]+"${LIM[@]}"} env "${e[@]}" PATH="${PRE:+$PRE:}$PATH" LIB="$SUT" END="$WORK/end" CODE="$c" "$BASH" -c '
    set -uo pipefail
    . "$LIB" || exit 97
    eval "$CODE"; s=$?; : > "$END"; exit "$s"' ts "$@" 2>&1); rc=$?
  if [[ ! -f "$WORK/end" && $rc != 97 ]]; then out+=$'\n'"(the code stopped early, exit $rc)"; rc=98; fi
  if (( SHOW )); then printf '\n$ ts %s %s [%s]\n%s\nexit %s\n' "$d" "$c" "$*" "$out" "$rc"; fi
  return 0
}
no() { if (( rc > 0 && rc < 97 )); then ok; else bad "$1 (exit $rc, wanted a refusal)"; fi; }  # no <name>
is() { local o=$out; if [[ "$o" == "$2" ]]; then ok; else out="got: $o"$'\n'"wanted: $2"; bad "$1"; fi; }  # is <name> <whole output>
FP='ts_fingerprint "$1" 2>/dev/null; s=$?; printf "%s" "$TS_FP"; (exit $s)'
READ='ts_dir 2>/dev/null; ts_record_read "$1" 2>/dev/null && printf "%s|%s|%s" "$TS_REC_VERSION" "$TS_REC_FILES" "$TS_REC_WHEN"'
WRITE='ts_dir 2>/dev/null; TS_WHY=""; ts_record_write "$1" "$2" "$3" 2>/dev/null; s=$?; printf "%s" "$TS_WHY"; (exit $s)'
ORDER='ts_dir 2>/dev/null; ts_order "$@" 2>/dev/null; (( ${#TS_ORDER[@]} )) && printf "%s\n" "${TS_ORDER[@]}"; :'
TIMES='ts_dir 2>/dev/null; ts_times_write "$1" 2>/dev/null; s=$?; printf "%s" "$TS_TIMES"; (exit $s)'
N=0
fresh() {  # fresh: a CORE_TESTS_DIR of its own in $C, with the shared directory in $S
  N=$((N + 1)); C="$WORK/c/$N"; S="$C/core-tests-$ME"; mkdir -m 700 "$C" "$S" || quit "a scratch CORE_TESTS_DIR"
}
stub() {  # stub <tool> <sh code>: first on PATH until PRE is emptied; the code finds the real tool in $real
  local real; real=$(command -v "$1") || quit "there is no $1"
  rm -f "$WORK/stub/"*; printf '#!/bin/sh\nreal="%s"\n%s\n' "$real" "$2" > "$WORK/stub/$1"
  chmod 755 "$WORK/stub/$1"; PRE="$WORK/stub"
}
# Where this runs there may be no shellcheck, and a fingerprint needs its version.
if command -v shellcheck >/dev/null; then :; else
  printf '#!/bin/sh\necho "version: 0.11.0"\n' > "$WORK/bin/shellcheck"; chmod 755 "$WORK/bin/shellcheck"
fi

# ---- ts_fingerprint (R1, R3)
V="$WORK/v1"; mkdir -p "$V/bin" "$V/tests"
printf '0.10.0-synthetic\n' > "$V/VERSION"; printf 'two\n' > "$V/tests/two.sh"
printf '#!/bin/sh\necho one\n' > "$V/bin/one"; chmod 755 "$V/bin/one"
fresh
ts "$C" "$FP" "$V"; code "a plain copy has a fingerprint" 0; has "it is a sha256" '^[0-9a-f]{64}$'; FP1=$out

# The library can't count on the caller's pipefail: a list cut short by a failing sort would hide a change.
LOOSE="set +o pipefail; $FP"
stub sort '"$real" "$@"; exit 0'
ts "$C" "$LOOSE" "$V"; code "a caller without pipefail: a fingerprint" 0; is "a caller without pipefail: the same one" "$FP1"
stub sort '"$real" "$@"; exit 1'
ts "$C" "$LOOSE" "$V"; code "sort prints and then fails: no fingerprint" 1; is "sort prints and then fails: TS_FP is empty" ""

# It reads all its input first, or the failure would be the broken pipe's.
stub sha256sum 'cat >/dev/null; exit 0'
ts "$C" "$FP" "$V"; code "sha256sum prints nothing: no fingerprint" 1; is "sha256sum prints nothing: TS_FP is empty" ""

# Not every sha256sum escapes a newline in a name. Without that, one file whose name holds a whole line of its output
# looks like two files.
stub sha256sum 'if [ "$1" = -- ]; then shift; fi
if [ $# = 0 ]; then exec "$real"; fi
for f in "$@"; do h=$("$real" < "$f") || exit 1; printf "%s  %s\n" "${h%% *}" "$f"; done'
HB=$(printf 'of b\n' | sha256sum); HB=${HB%% *}
mkdir -p "$WORK/two" "$WORK/one/a"$'\n'"$HB  ."
printf 'of a\n' > "$WORK/two/a"; printf 'of b\n' > "$WORK/two/b"; printf 'of a\n' > "$WORK/one/a"$'\n'"$HB  ./b"
sums() { (cd "$1" && find . -type f -print0 | sort -z | xargs -0 "$PRE/sha256sum" --); }
out=$(sums "$WORK/one"); is "setup: the two copies look alike in sha256sum's output" "$(sums "$WORK/two")"
ts "$C" "$FP" "$WORK/two"; code "two files, with a sha256sum that escapes nothing" 0; A=$out
ts "$C" "$FP" "$WORK/one"; code "one file with a newline in its name" 0
if [[ "$rc" == 0 && -n "$out" && "$out" != "$A" ]]; then ok; else bad "copies that look alike in sha256sum's output have different fingerprints"; fi
PRE=""

mkdir -p "$WORK/cdpath/v1"; printf 'another copy\n' > "$WORK/cdpath/v1/VERSION"
ts "$C" 'cd "$1" && CDPATH=$2 && ts_fingerprint v1 2>/dev/null; s=$?; printf "%s" "$TS_FP"; (exit $s)' "$WORK" "$WORK/cdpath"
code "a relative directory, with CDPATH set" 0; is "it is the directory here, not the one in CDPATH" "$FP1"

# ---- ts_dir (design.md, "The shared directory")
SECOND="$FT/claude-$ME"; mkdir -m 700 "$SECOND" "$WORK/first" "$WORK/elsewhere" || quit "the candidates"
ln -s elsewhere "$WORK/link"
# From $WORK, so that the relative path names a directory that would do.
DIRS='cd "$1" || exit 99; ts_dir 2>/dev/null; printf "%s" "$TS_DIR"'
empty() { out=$(find "$2" -mindepth 1 2>&1); is "$1" ""; }  # empty <name> <dir>
for slash in / //; do
  ts "$WORK/link$slash" "$DIRS" "$WORK"; is "CORE_TESTS_DIR is a link with $slash after it: the second" "$SECOND/core-tests-$ME"
  empty "a link with $slash after it: nothing is made where it points" "$WORK/elsewhere"
done
for d in first ./first; do
  ts "$d" "$DIRS" "$WORK"; is "CORE_TESTS_DIR is $d: the second" "$SECOND/core-tests-$ME"
  empty "CORE_TESTS_DIR is $d: nothing is made in it" "$WORK/first"
done
ts "$WORK/first/" "$DIRS" "$WORK"; is "a real directory with a slash after it is used" "$WORK/first/core-tests-$ME"

# ---- ts_record_read (R1, R7)
fresh; REC="$S/pass/$H64"
ts "$C" "$WRITE" "$H64" 0.10.0-synthetic 4321; code "a pass is recorded" 0
cp "$REC" "$WORK/good" || quit "the record isn't at pass/<fingerprint>"
when() { awk -v w="$1" '/^when=/ { $0 = "when=" w } { print }' "$WORK/good" > "$REC"; }  # when <text>: the good record, with that time
when 2026-01-02T03:04:05Z
ts "$C" "$READ" "$H64"; code "a record with another time is good" 0; is "and has that time" "0.10.0-synthetic|4321|2026-01-02T03:04:05Z"
for w in '' x 2026-01-02 '2026-01-02 03:04:05' 2026-01-02T03:04:05 2026-01-02T03:04:05Zx x2026-01-02T03:04:05Z 2026-01-02T03:04:5xZ '$(date)'; do
  when "$w"; ts "$C" "$READ" "$H64"; no "a record with the time '$w'"
done
STALE='ts_dir; ts_record_read "$1" && [[ "$TS_REC_VERSION|$TS_REC_FILES|$TS_REC_WHEN" == ?*"|"?*"|"?* ]] || exit 99
  if [[ -n "$3" ]]; then cat "$3" > "$TS_DIR/pass/$1"; fi
  ts_record_read "$2" 2>/dev/null; s=$?; printf "%s|%s|%s" "$TS_REC_VERSION" "$TS_REC_FILES" "$TS_REC_WHEN"; (exit $s)'
cp "$WORK/good" "$REC"; ts "$C" "$STALE" "$H64" "${H64//[0-9]/a}" ""
no "a good record, then none"; is "a good record, then none: no facts are left" "||"
sed 's/^files=.*/files=x/' "$WORK/good" > "$WORK/bad"; cp "$WORK/good" "$REC"; ts "$C" "$STALE" "$H64" "$H64" "$WORK/bad"
no "a good record, then a damaged one"; is "a good record, then a damaged one: no facts are left" "||"

# ---- ts_record_write (R1, R7)
unwritten() {  # unwritten <name> [<dir>]: a 1 that says why, and neither a record nor a temp file in the directory
  code "$1: can't be recorded" 1; has "$1: it says why" '[a-z]'
  out=""; if [[ -d "${2:-$S/pass}" ]]; then out=$(find "${2:-$S/pass}" -mindepth 1 2>&1); fi; is "$1: nothing is left" ""
}
for v in '' '1 0' $'1.0\nend' '$(id)' $'1\033[31m' 1/0; do
  fresh; ts "$C" "$WRITE" "$H64" "$v" 5; unwritten "the version $(printf '%q' "$v")"
done
for n in '' x -5 1+1 08 1.5 1234567890 $'5\nend' 'a[$(id)]'; do
  fresh; ts "$C" "$WRITE" "$H64" 1.0 "$n"; unwritten "$(printf '%q' "$n") files"
done
for how in 777 770 702; do
  fresh; mkdir "$S/pass"; chmod "$how" "$S/pass"; ts "$C" "$WRITE" "$H64" 1.0 5; unwritten "a pass directory of mode $how"
done
fresh; mkdir -m 700 "$C/mine"; ln -s ../mine "$S/pass"; ts "$C" "$WRITE" "$H64" 1.0 5; unwritten "a pass directory that is a link" "$C/mine"
stub date 'echo 2026-01-02T03:04:05Z; exit 1'
fresh; ts "$C" "$WRITE" "$H64" 1.0 5; unwritten "a date that fails"
stub mktemp 'echo "mktemp: no room" >&2; exit 1'
fresh; ts "$C" "$WRITE" "$H64" 1.0 5; unwritten "a mktemp that can't write"
PRE=""

# ---- the times (R9, R10)
lines() { local IFS=$'\n'; printf '%s' "$*"; }
tsv() { printf '%s\t%s\n' "$@"; }  # tsv <file> <seconds>...
a=tests/test-a.sh b=tests/test-b.sh c=tests/test-c.sh
fresh; TF="$S/times.tsv"; tsv "$a" 9 "$b" 100 "$c" 20 > "$TF"
stub sort '"$real" "$@"'
ts "$C" "$ORDER" "$a" "$b" "$c"; is "a sort that works: slowest first" "$(lines "$b" "$c" "$a")"
every() {  # every <name>: each of the three files is in the order, once
  out=$(sort <<<"$out"); is "$1: every file is still in the order" "$(lines "$a" "$b" "$c")"
}
stub sort '"$real" "$@" | sed 1d'; ts "$C" "$ORDER" "$a" "$b" "$c"; every "a sort that drops the first line"
stub sort '"$real" "$@" | sed "\$d"'; ts "$C" "$ORDER" "$a" "$b" "$c"; every "a sort that drops the last line"
stub sort 'cat >/dev/null'; ts "$C" "$ORDER" "$a" "$b" "$c"; every "a sort that drops every line"
PRE=""

{ tsv "$b" 100 "$c" 20; printf 'garbage\n'; } > "$TF"; tsv "$a" 9 > "$WORK/run.tsv"
ts "$C" "$TIMES" "$WORK/run.tsv"; code "times written over a damaged file" 0; is "TS_TIMES is times.tsv" "$TF"
out=$(cat "$TF"); is "over a damaged file: only this run's times are in it" "$a${T}9"
for bad in "tests/test-z.sh${T}x" "tests/test-z.sh$T-4" garbage "${T}7" ''; do
  tsv "$b" 100 "$c" 20 > "$TF"; { printf '%s\n' "$bad"; tsv "$a" 50; } > "$WORK/run.tsv"
  ts "$C" "$TIMES" "$WORK/run.tsv"; code "a run with the line '$bad' writes its times" 0
  out=$(sort "$TF"); is "a run with the line '$bad': the good times, old and new" "$(tsv "$a" 50 "$b" 100 "$c" 20)"
  ts "$C" "$ORDER" "$c" "$a" "$b"; is "a run with the line '$bad': the times can be used" "$(lines "$b" "$a" "$c")"
done

# ---- the real /tmp wasn't used: whatever a case made, it made in $WORK
out=$(ls -A "$FT" 2>&1); is "the stand-in for /tmp holds only what these cases put there" "claude-$ME"
finish
