#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for the suite library's own process, and for the stubs
# core-suite-speed T1.1 (R10), beside tests/test-suite-record-faults-0-10-0.sh: ts_order must set TS_ORDER to exactly the
# files given, each as often as given, or leave them in the given order, whatever `sort` answers. A file lost there goes
# unrun and the suite stays green. The stubs answer with exit 0, so only what they print can give them away.
# Red before the fix: the empty sort with one file, the drop-and-repeat, the changed counts and the unknown name.
# Synthetic data only; no git history needed. KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE TMPDIR
unset TS_DIR TS_WHY TS_ORDER TS_TIMES
exec < /dev/null

SUT="$CORE/tests/suite.sh" ME=$(id -u) T=$'\t'
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
C="$WORK/c"; S="$C/core-tests-$ME"
{ mkdir -p "$WORK/stub" && mkdir -m 700 "$C" "$S"; } || quit "the scratch directories"
[[ -f "$SUT" ]] || quit "there is no tests/suite.sh"

PRE=""
order() {  # order <file...>: $out is TS_ORDER, each element in brackets
  out=$(env CORE_TESTS_DIR="$C" PATH="${PRE:+$PRE:}$PATH" LIB="$SUT" "$BASH" -c '
    set -uo pipefail
    . "$LIB" || exit 97
    ts_dir && [[ "$TS_DIR" == "$CORE_TESTS_DIR"/* ]] || exit 98
    ts_order "$@"
    (( ${#TS_ORDER[@]} )) && printf "[%s]" "${TS_ORDER[@]}"' order "$@" 2>&1); rc=$?
}
sorts() {  # sorts <sh code>: a sort that reads everything and then runs the code
  printf '#!/bin/sh\ncat > "%s"\n%s\n' "$WORK/stub/in" "$1" > "$WORK/stub/sort"
  chmod 755 "$WORK/stub/sort"; PRE="$WORK/stub"
}
is() { order "${@:3}"; eq "$1" "$rc $out" "0 $2"; }  # is <name> <TS_ORDER> <file...>

printf '%s\n' "a.sh${T}1" "b.sh${T}9" "c d.sh${T}5" "*\\t.sh${T}3" > "$S/times.tsv"

# With a sort that works, the order does change: without this, never reordering would pass everything below.
is "slowest first, no time before those" '[new.sh][b.sh][c d.sh][a.sh]' a.sh b.sh 'c d.sh' new.sh
is "a file given twice comes back twice" '[b.sh][a.sh][a.sh]' a.sh b.sh a.sh
is "names with spaces, stars and backslashes come back as they were" '[c d.sh][*\t.sh][a.sh]' a.sh '*\t.sh' 'c d.sh'

sorts 'exit 0'
is "a sort that prints nothing: one file stays" '[a.sh]' a.sh
is "a sort that prints nothing: all stay, as given" '[a.sh][b.sh]' a.sh b.sh

line() { printf '1\\t1\\t%s\\n' "$@"; }  # what sort would print for these files
sorts "printf '$(line b.sh b.sh c.sh)'"
is "a sort that drops one file and repeats another" '[a.sh][b.sh][c.sh]' a.sh b.sh c.sh
sorts "printf '$(line a.sh b.sh b.sh)'"
is "a sort that keeps the names and changes how often each comes" '[a.sh][b.sh][a.sh]' a.sh b.sh a.sh
sorts "printf '$(line other.sh b.sh)'"
is "a sort that names a file that wasn't given" '[a.sh][b.sh]' a.sh b.sh
sorts "printf '$(line b.sh)'"
is "a sort that drops a file" '[a.sh][b.sh]' a.sh b.sh
sorts "printf '$(line b.sh a.sh b.sh)'"
is "a sort that adds a line" '[a.sh][b.sh]' a.sh b.sh

finish
