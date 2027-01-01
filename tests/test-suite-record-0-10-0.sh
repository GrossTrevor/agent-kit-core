#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold shell code for the suite library's own process, and damaged records
# core-suite-speed T1.1 (R1, R3 [PROPERTY], R4, R6, R7, R9, R10; the functions, which T2 wires into tests/run.sh):
# the fingerprint of a vendored copy, the record of a full pass, the shared directory they sit in, and the test times.
#
# The contract of tests/suite.sh tested here (docs/specs/core-suite-speed/plan.md, "Defaults taken"; the lines marked *
# are this test's reading where the plan leaves it open). The caller is a bash with `set -uo pipefail`, like tests/run.sh.
#   Sourcing it only defines functions and plain variables, all named ts_ or TS_. Nothing prints or changes the caller's
#   own variables, options, traps or directory.
#   ts_dir  sets TS_DIR to <candidate>/core-tests-<uid>, made with mode 700, for the first usable candidate of
#           $CORE_TESTS_DIR, /tmp/claude-<uid>, ${TMPDIR:-/tmp}; else TS_DIR is empty and TS_WHY says why.
#           Usable: a real directory (no link), the user's, writable, and closed to others.
#         * Closed: nobody else can write, so 755 is closed, and a group's write bit is open. An open TMPDIR is refused;
#           only /tmp itself may be open, and there core-tests-<uid> has to pass the check.
#         * A core-tests-<uid> that is there already and fails the check is never used, nor made safe by a chmod: what
#           is in it could be anyone's.
#         * A candidate that isn't there isn't made. The exit status isn't tested.
#         * The file writes both paths out (/tmp/claude-..., ${TMPDIR:-/tmp}), because this test moves them, below.
#   ts_fingerprint <core dir>  0 and TS_FP, a sha256 in hex; 1 when there is none, * and then TS_FP is empty.
#         * The path of the copy and the files' times don't count. Each tool is asked through PATH with --version, bash too.
#         * All that a tool prints counts: shellcheck's version is on its second line.
#   The other four are called after ts_dir, in the same shell *.
#   ts_record_read <fp>  0 for a good record, with TS_REC_VERSION, TS_REC_WHEN and TS_REC_FILES; else not 0.
#         * The record is the file $TS_DIR/pass/<fp> and holds the three as plain text; TS_REC_WHEN has a YYYY-MM-DD in it.
#         * Anything in it besides what ts_record_write wrote makes it malformed.
#   ts_record_write <fp> <version> <files>  0, or 1 with TS_WHY. It renames a temp file into place. * An empty <fp> is a 1.
#   ts_order <file...>  sets the array TS_ORDER: files with no time first, * in the order given, then the slowest first.
#         * One bad line makes the whole times file count as none.
#   ts_times_write <tsv>  <tsv> is a file * of lines "<test file><TAB><whole seconds>". Merges them into $TS_DIR/times.tsv,
#         * which has the same lines, and sets TS_TIMES to its path. When that can't be written, * for any reason, TS_TIMES
#           is another file, with this run's lines.
#
# The real /tmp/claude-<uid> is never touched: the library under test is a copy in which a literal /tmp is a directory
# in $WORK, and every case sets CORE_TESTS_DIR or takes it away on purpose. One case runs the file as it is.
# Red before T1.1: every check, because there is no tests/suite.sh.
# PROP_N: the property's seeds (default 48, at least one per kind of change); PROP_SEED: the first. Synthetic data only;
# no git history needed. SHOW=1 prints each call, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN CORE_TESTS_FORCE CORE_TESTS_DIR TEST_JOBS TEST_JOBS_MACHINE
unset TS_DIR TS_WHY TS_FP TS_REC_VERSION TS_REC_WHEN TS_REC_FILES TS_ORDER TS_TIMES TMPDIR
umask 022
exec < /dev/null  # a command given an empty file name reads stdin, and would wait for a terminal

REAL="$CORE/tests/suite.sh" SUT="$WORK/suite.sh" FT="$WORK/faketmp" ME=$(id -u) T=$'\t'
H64=$(printf 'synthetic' | sha256sum); H64=${H64%% *}
LIM=(); if command -v timeout >/dev/null; then LIM=(timeout -k 5 30); fi
ROOTLY=0; if (( ME == 0 )); then ROOTLY=1; fi
note() { printf '# %s\n' "$*"; }
quit() { out="$*"; bad "setup: $*"; finish; exit 1; }
mkdir -p "$FT" "$WORK/c" "$WORK/open" || quit "the scratch directories"
chmod 1777 "$FT"; chmod 777 "$WORK/open"

# The copy: /tmp as a path of its own becomes $FT. "$dir/tmp.XXXX" and the like stay.
if [[ -f "$REAL" ]]; then
  sed -E -e ':a' -e 's#(^|[^A-Za-z0-9_})*.])/tmp($|[^A-Za-z0-9_.-])#\1@FT@\2#' -e 'ta' "$REAL" | sed "s#@FT@#$FT#g" > "$SUT"
fi
out=$(grep -nF "$FT" "$SUT" 2>&1)
has "tests/suite.sh is there and writes out /tmp/claude-<uid>" "faketmp/claude-"
has "tests/suite.sh writes out \${TMPDIR:-/tmp}" 'TMPDIR:-.*faketmp'

# ts <CORE_TESTS_DIR, or - for unset> <code> [args...]: the code in a fresh bash that has sourced the library. $rc is the
# code's status; 97 when the library can't be sourced and 98 when the code never came to its end, so neither ever
# passes for a refusal.
PRE="" TD="" LIB=$SUT
ts() {
  local d=$1 c=$2 e=(-u CORE_TESTS_DIR -u TMPDIR); shift 2
  if [[ "$d" != - ]]; then e+=("CORE_TESTS_DIR=$d"); fi
  if [[ -n "$TD" ]]; then e+=("TMPDIR=$TD"); fi
  rm -f "$WORK/end"
  out=$(${LIM[@]+"${LIM[@]}"} env "${e[@]}" PATH="${PRE:+$PRE:}$PATH" LIB="$LIB" END="$WORK/end" CODE="$c" "$BASH" -c '
    set -uo pipefail
    [[ -f "$LIB" ]] || { echo "there is no tests/suite.sh"; exit 97; }
    . "$LIB" || exit 97
    eval "$CODE"; s=$?; : > "$END"; exit "$s"' ts "$@" 2>&1); rc=$?
  if [[ ! -f "$WORK/end" && $rc != 97 ]]; then out+=$'\n'"(the code stopped early, exit $rc)"; rc=98; fi
  if (( SHOW )); then printf '\n$ ts %s %s [%s]\n%s\nexit %s\n' "$d" "$c" "$*" "$out" "$rc"; fi
  return 0
}
no() { if (( rc > 0 && rc < 97 )); then ok; else bad "$1 (exit $rc, wanted a refusal)"; fi; }  # no <name>
is() { local o=$out; if [[ "$o" == "$2" ]]; then ok; else out="got: $o"$'\n'"wanted: $2"; bad "$1"; fi; }  # is <name> <whole output>
why() { if (( rc == 97 )); then bad "$1"; else has "$1" "$2"; fi; }  # why <name> <pattern>: has, but no library is no reason
mode_of() { local m; m=$(ls -ld "$1" 2>/dev/null) && printf '%s' "${m:0:10}"; }
# What a function says on stderr when it fails isn't its answer, so it's dropped.
FP='ts_fingerprint "$1" 2>/dev/null; s=$?; printf "%s" "$TS_FP"; (exit $s)'
READ='ts_dir 2>/dev/null; ts_record_read "$1" 2>/dev/null && printf "%s|%s|%s" "$TS_REC_VERSION" "$TS_REC_FILES" "$TS_REC_WHEN"'
WRITE='ts_dir 2>/dev/null; TS_WHY=""; ts_record_write "$1" "$2" "$3" 2>/dev/null; s=$?; printf "%s" "$TS_WHY"; (exit $s)'
ORDER='ts_dir 2>/dev/null; ts_order "$@" 2>/dev/null; (( ${#TS_ORDER[@]} )) && printf "%s\n" "${TS_ORDER[@]}"; :'
TIMES='ts_dir 2>/dev/null; ts_times_write "$1" 2>/dev/null; printf "%s" "$TS_TIMES"'
N=0
fresh() { N=$((N + 1)); C="$WORK/c/$N"; S="$C/core-tests-$ME"; mkdir -m 700 "$C" || quit "a scratch CORE_TESTS_DIR"; }

# ---- sourcing it, and what a call leaves in the caller
tree() {  # tree <dir>: a small vendored copy
  mkdir -p "$1/bin" "$1/tests" "$1/.hid"
  printf '0.10.0-synthetic\n' > "$1/VERSION"; printf 'synthetic manifest\n' > "$1/MANIFEST"
  printf '#!/bin/sh\necho one\n' > "$1/bin/one"; chmod 755 "$1/bin/one"
  printf 'two\n' > "$1/tests/two.sh"; printf 'three\n' > "$1/.hid/.three"; printf 'four\n' > "$1/a file"
}
tree "$WORK/v1"
fresh
printf 'tests/test-a.sh\t3\n' > "$WORK/run.tsv"
ts "$C" ':'
code "sourcing it succeeds" 0
is "sourcing it prints nothing" ""
out=$(find "$C" "$FT" -mindepth 1); if [[ -f "$SUT" ]]; then is "sourcing it makes no file" ""; else bad "sourcing it makes no file"; fi
ts "$C" '
  names() { compgen -v; compgen -A function; }
  state() { local v; shopt -p; set +o; trap -p; pwd; umask; printf "%q\n" "$IFS"; for v in $own; do printf "%s=%s\n" "$v" "${!v}"; done; }
  own="a b c d e f g h i j k l m n o p q r s t u v w x y z dir file files line name out pass fail tests jobs res running version when why tmp"
  for x in $own; do printf -v "$x" "%s" "kept-$x"; done; x=kept-x
  trap "echo bye >/dev/null" EXIT
  before="" after="" b_state="" a_state="" shown=""
  before=$(names); b_state=$(state)
  { ts_dir; ts_fingerprint "$1"; ts_record_write "$TS_FP" 1.0 3; ts_record_read "$TS_FP"; ts_times_write "$2"; ts_order p q; } > "$3" 2>&1
  a_state=$(state); after=$(names)
  echo "printed: $(cat "$3")"
  echo "changed: $(diff <(echo "$b_state") <(echo "$a_state"))"
  echo "names: $(comm -13 <(sort <<<"$before") <(sort <<<"$after") | grep -vE "^(ts_|TS_|_ts_|BASH_|COLUMNS$|LINES$|MAPFILE$|PIPESTATUS$|REPLY$|OPTARG$|OPTIND$|_$)" | tr "\n" " ")"
  echo "all six: $(declare -F ts_dir ts_fingerprint ts_record_read ts_record_write ts_order ts_times_write | wc -l | tr -d " ") $TS_REC_FILES ${#TS_ORDER[@]}"
' "$WORK/v1" "$WORK/run.tsv" "$WORK/printed"
has "the six functions are there, and work in one shell" '^all six: 6 3 2$'
has "no function prints" '^printed: $'
has "the caller's variables, options, traps and directory stay as they were" '^changed: $'
has "every new name starts with ts_ or TS_" '^names: *$'

# ---- ts_fingerprint (R1, R3, R4, R6)
fpr() { ts "$WORK/c/1" "$FP" "$1"; }  # fpr <dir>
fpr "$WORK/v1"; code "a plain copy has a fingerprint" 0; FP1=$out
has "it is a sha256" '^[0-9a-f]{64}$'
if [[ ! "$FP1" =~ ^[0-9a-f]{64}$ ]]; then FP1="a fingerprint"; fi
fpr "$WORK/v1"; code "asked again" 0; is "the same copy has the same fingerprint" "$FP1"
cp -R "$WORK/v1" "$WORK/v 2"; find "$WORK/v 2" -type f -exec touch -d @1700000000 {} +
fpr "$WORK/v 2"; code "a second copy" 0; is "the same contents elsewhere, with other times, have the same fingerprint" "$FP1"
ts "$WORK/c/1" 'cd "$1" && ts_fingerprint . && printf "%s" "$TS_FP"' "$WORK/v1"
code "asked from inside the copy" 0; is "'.' is the same copy" "$FP1"
ts "$WORK/c/1" 'set -f; shopt -s nullglob; ts_fingerprint "$1" && printf "%s" "$TS_FP"' "$WORK/v1"
code "with globs off" 0; is "globs turned off change nothing" "$FP1"
ts "$WORK/c/1" 'ts_fingerprint "$1"; a=$TS_FP; echo more >> "$1/tests/two.sh"; ts_fingerprint "$1"; b=$TS_FP
  [[ -n "$a" && -n "$b" && "$a" != "$b" ]] && echo differ' "$WORK/v 2"
is "a change between two calls in one process is seen (R4)" "differ"
ts "$WORK/c/1" 'ts_fingerprint "$1" || exit 99; ts_fingerprint "$1/none" 2>/dev/null; s=$?; printf "%s" "$TS_FP"; (exit $s)' "$WORK/v1"
code "a directory that isn't there has no fingerprint" 1; is "and the last answer doesn't stay in TS_FP" ""

none() {  # none <name>: $V has no fingerprint
  fpr "$V"; code "$1: no fingerprint" 1; is "$1: TS_FP is empty" ""
}
odd() { V="$WORK/odd/$1"; mkdir -p "$WORK/odd"; cp -R "$WORK/v1" "$V"; }
odd link; ln -s two.sh "$V/tests/alias.sh"; none "a link to a file"
odd dirlink; ln -s tests "$V/more"; none "a link to a directory"
odd dangling; ln -s nowhere "$V/.gone"; none "a link to nothing"
odd fifo; mkfifo "$V/tests/pipe"; none "a named pipe"
if (( ROOTLY )); then note "NOT RUN as root: unreadable files and directories in the copy"
else
  odd unread; chmod 000 "$V/tests/two.sh"; none "a file that can't be read"
  odd undir; chmod 000 "$V/.hid"; none "a directory that can't be listed"; chmod 755 "$V/.hid"
fi
# Two different copies whose lists of names look alike line by line.
odd nl1; printf 'x\n' > "$V/tests/a"$'\n'"b"; fpr "$V"; A="$rc:$out"
odd nl2; printf 'x\n' > "$V/tests/a\\nb"; fpr "$V"
if (( rc == 97 )) || [[ "$rc" == 0 && "$A" == "0:$out" ]]; then bad "a newline in a name isn't a backslash and an n"; else ok; fi
# sha256sum and a loop over lines both see a name with a newline in their own way: the contents still have to count.
odd nl3; printf 'y\n' > "$V/tests/a"$'\n'"b"; fpr "$V"
if (( rc == 97 )) || [[ "$rc" == 0 && "$A" == "0:$out" ]]; then bad "the contents of a file with a newline in its name count"; else ok; fi
odd sp1; printf 'x\n' > "$V/p  q"; fpr "$V"; code "a name with two spaces" 0; A=$out
odd sp2; printf 'x\n' > "$V/p q"; fpr "$V"; code "a name with one space" 0
if [[ -n "$out" && "$out" != "$A" ]]; then ok; else bad "a name's spaces count"; fi

# The tools' versions, by stubs first on PATH. A stub hands every other call to the real tool.
says() {  # says <tool> <version>: what the real one prints, in its real shape
  case $1 in
    bash) printf 'GNU bash, version %s(1)-release (x86_64-pc-linux-gnu)\nCopyright (C) 2025 Free Software Foundation, Inc.\n' "$2" ;;
    git) printf 'git version %s\n' "$2" ;;
    jq) printf 'jq-%s\n' "$2" ;;
    shellcheck) printf 'ShellCheck - shell script analysis tool\nversion: %s\nlicense: GNU General Public License, version 3\n' "$2" ;;
  esac
}
stub() {  # stub <tool> <exit> <version, or "">
  local real; real=$(command -v "$1") || real=/bin/false
  mkdir -p "$WORK/stub"; rm -f "$WORK/stub/"*; says "$1" "$3" > "$WORK/stub.txt"; if [[ -z "$3" ]]; then : > "$WORK/stub.txt"; fi
  printf '#!/bin/sh\nfor a in "$@"; do case $a in --version|-version|-V|version) cat "%s"; exit %s ;; esac; done\nexec "%s" "$@"\n' \
    "$WORK/stub.txt" "$2" "$real" > "$WORK/stub/$1"
  chmod 755 "$WORK/stub/$1"; PRE="$WORK/stub"
}
# Where this runs there may be no shellcheck: then the others are asked beside a stand-in for it.
if command -v shellcheck >/dev/null; then :; else
  says shellcheck 0.11.0 > "$WORK/sc.txt"; printf '#!/bin/sh\ncat "%s"\n' "$WORK/sc.txt" > "$WORK/bin/shellcheck"; chmod 755 "$WORK/bin/shellcheck"
fi
for tool in bash git jq shellcheck; do
  stub "$tool" 0 7.1.1; fpr "$WORK/v1"; code "$tool 7.1.1" 0; A=$out; if (( rc )); then A="a fingerprint"; fi
  stub "$tool" 0 7.1.1; fpr "$WORK/v1"; code "$tool 7.1.1 again" 0; is "the same $tool gives the same fingerprint" "$A"
  stub "$tool" 0 7.1.2; fpr "$WORK/v1"; code "$tool 7.1.2" 0
  if [[ "$rc" == 0 && -n "$out" && "$out" != "$A" ]]; then ok; else bad "another version of $tool changes the fingerprint"; fi
  V="$WORK/v1"
  stub "$tool" 1 7.1.1; none "$tool fails"
  stub "$tool" 127 ""; none "$tool isn't there"
  stub "$tool" 0 ""; none "$tool prints nothing"
done
PRE=""

# ---- R3 [PROPERTY]: whatever changes in a vendored copy, a record from before is no record for it
KINDS=(edit samesize add hidden remove rename newline execbit symlink swap movedir manifest)
PROP_N=${PROP_N:-48} PROP_SEED=${PROP_SEED:-1}
pick() { printf -v "$1" '%s' "${files[RANDOM % ${#files[@]}]}"; }  # pick <var>: one of the copy's files
grow() {  # grow <dir>: a random copy; its files in $files, no two with the same contents
  local n i f dirs=(. bin lib/x "lib/y z" .hid tests/mocks/-d) names=(a.sh -b "c d" .e "f'g" 'h$i' j\\k l.md)
  files=(); mkdir -p "$1"; n=$((RANDOM % 7 + 3))
  for (( i = 0; i < n; i++ )); do
    f="${dirs[RANDOM % ${#dirs[@]}]}/$i${names[RANDOM % ${#names[@]}]}"; if (( i % 2 )); then f="${f%/*}/${f##*/"$i"}$i"; fi
    mkdir -p "$1/${f%/*}"; printf 'line %s %s\nend\n' "$i" "$RANDOM" > "$1/$f"; if (( RANDOM % 3 == 0 )); then chmod 755 "$1/$f"; fi
    files+=("$f")
  done
  printf '0.10.0-synthetic\n' > "$1/VERSION"; printf 'manifest %s\n' "$RANDOM" > "$1/MANIFEST"
}
change() {  # change <dir> <kind>; what it did in $did
  local f g; pick f; pick g; while [[ "$g" == "$f" ]]; do pick g; done; did="$2 $f"
  case $2 in
    edit) printf 'x' >> "$1/$f" ;;
    samesize) touch -r "$1/$f" "$WORK/ref"; sed 's/^end$/eNd/' "$1/$f" > "$WORK/new"; cat "$WORK/new" > "$1/$f"; touch -r "$WORK/ref" "$1/$f" ;;
    add) printf 'new\n' > "$1/${f%/*}/zz new" ;;
    hidden) : > "$1/${f%/*}/.new" ;;
    remove) rm -f -- "$1/$f" ;;
    rename) mv -- "$1/$f" "$1/$f.old" ;;
    newline) mv -- "$1/$f" "$1/$f"$'\n'"x" ;;
    execbit) if [[ -x "$1/$f" ]]; then chmod 644 "$1/$f"; else chmod 755 "$1/$f"; fi ;;
    symlink) mv -- "$1/$f" "$WORK/target"; cp "$WORK/target" "$WORK/target.$N"; ln -s "$WORK/target.$N" "$1/$f" ;;
    swap) mv -- "$1/$f" "$WORK/swap"; mv -- "$1/$g" "$1/$f"; mv "$WORK/swap" "$1/$g"; did+=" with $g" ;;
    movedir) mkdir -p "$1/moved"; mv -- "$1/$f" "$1/moved/" ;;
    manifest) printf 'x\n' >> "$1/MANIFEST" ;;
  esac
}
for (( p = 0; p < PROP_N; p++ )); do
  RANDOM=$((PROP_SEED + p)); kind=${KINDS[p % ${#KINDS[@]}]}; what="property, seed $((PROP_SEED + p))"
  fresh; V="$WORK/prop/$p"; did=""; grow "$V"
  ts "$C" 'ts_dir; ts_fingerprint "$1" && ts_record_write "$TS_FP" 0.10.0-synthetic 9 && ts_record_read "$TS_FP" && printf "%s" "$TS_FP"' "$V"
  before=$out; code "$what: the copy as it is can be recorded and found" 0
  change "$V" "$kind" || quit "change $V: $kind"
  ts "$C" 'ts_dir; if ts_fingerprint "$1" 2>/dev/null; then
      if ts_record_read "$TS_FP" 2>/dev/null; then echo "found a record"; else echo "no record"; fi; echo "$TS_FP"
    else echo "no fingerprint ($TS_FP)"; fi' "$V"
  if [[ "$rc" == 0 && "$out" == "no fingerprint ()" ]] || [[ "$rc" == 0 && "$kind" != symlink && "$out" == "no record"$'\n'* && "$out" != *"$before"* ]]
  then ok; else out="$did"$'\n'"before: $before"$'\n'"$out"; bad "$what: changed, so no record"; fi
  rm -rf "$V"
done

# ---- ts_dir: which directory (design.md, "The shared directory")
mkdir -p "$WORK/elsewhere"; chmod 700 "$WORK/elsewhere"
SECOND="$FT/claude-$ME" THIRD="$WORK/third"
reset_dirs() {  # all three candidates usable, and empty
  chmod -R u+rwx "$WORK/first dir" "$SECOND" "$THIRD" "$FT/core-tests-$ME" 2>/dev/null
  rm -rf "$WORK/first dir" "$SECOND" "$THIRD" "$FT/core-tests-$ME" "$WORK/elsewhere/core-tests-$ME"
  mkdir -m 700 "$WORK/first dir" "$SECOND" "$THIRD" || quit "the three candidates"
}
spoil() {  # spoil <dir> <how>: false when it can't be done here
  case $2 in
    missing) rm -rf "$1" ;;
    link) rm -rf "$1"; ln -s "$WORK/elsewhere" "$1" ;;
    file) rm -rf "$1"; : > "$1" ;;
    readonly) (( ! ROOTLY )) && chmod 500 "$1" ;;
    open) chmod 777 "$1" ;;
    other-writes) chmod 702 "$1" ;;
    group-writes) chmod 770 "$1" ;;
    foreign) (( ROOTLY )) && chown 65534 "$1" ;;
  esac
}
DIRS='TS_DIR=old TS_WHY=""; ts_dir 2>/dev/null; printf "%s|%s" "$TS_DIR" "$TS_WHY"'
gives() {  # gives <name> <candidate>: TS_DIR is in it, a directory of mode 700
  local o=$out
  if [[ "$rc" != 97 && "${o%%|*}" == "$2/core-tests-$ME" ]]; then ok; else out="$o"; bad "$1: wanted $2"; fi
  out=$(mode_of "$2/core-tests-$ME"); is "$1: the directory has mode 700" "drwx------"
}
HOWS=(missing link file readonly open other-writes group-writes foreign)
TD=$THIRD
reset_dirs; ts "$WORK/first dir" "$DIRS"; gives "CORE_TESTS_DIR is first" "$WORK/first dir"
out=$(find "$SECOND" "$THIRD" -mindepth 1); if [[ -f "$SUT" ]]; then is "nothing is made in the others" ""; else bad "nothing is made in the others"; fi
ts "$WORK/first dir" "$DIRS"; gives "the same directory the second time" "$WORK/first dir"
reset_dirs; (umask 000; ts "$WORK/first dir" "$DIRS"); ts "$WORK/first dir" ':'; out="x|"; if [[ -f "$SUT" ]]; then out="$WORK/first dir/core-tests-$ME|"; fi
gives "a umask of 000 doesn't open it" "$WORK/first dir"
reset_dirs; chmod 755 "$WORK/first dir"; ts "$WORK/first dir" "$DIRS"; gives "a directory others can only read is closed" "$WORK/first dir"
reset_dirs; ts - "$DIRS"; gives "no CORE_TESTS_DIR: /tmp/claude-<uid>" "$SECOND"
reset_dirs; ts "" "$DIRS"; gives "an empty CORE_TESTS_DIR: /tmp/claude-<uid>" "$SECOND"
untouched() {  # untouched <name> <candidate> <how>: nothing was made in it, nor where it points
  out=$(find "$2/" "$WORK/elsewhere" -mindepth 1 2>/dev/null; if [[ "$3" == missing && -e "$2" ]]; then echo "made $2"; fi)
  if (( rc == 97 )); then bad "$1"; else is "$1" ""; fi
}
for how in "${HOWS[@]}"; do
  reset_dirs
  if ! spoil "$WORK/first dir" "$how"; then note "NOT RUN here: a directory that is '$how' (root: $ROOTLY)"; continue; fi
  ts "$WORK/first dir" "$DIRS"; gives "CORE_TESTS_DIR $how: the second" "$SECOND"
  untouched "CORE_TESTS_DIR $how: left alone" "$WORK/first dir" "$how"
  reset_dirs; spoil "$SECOND" "$how"
  ts - "$DIRS"; gives "/tmp/claude-<uid> $how: TMPDIR" "$THIRD"
  untouched "/tmp/claude-<uid> $how: left alone" "$SECOND" "$how"
  reset_dirs; spoil "$SECOND" "$how"; spoil "$THIRD" "$how"
  ts - "$DIRS"; why "all $how: TS_DIR is empty and TS_WHY says why" '^\|.*[a-z]'
  untouched "TMPDIR $how: left alone" "$THIRD" "$how"
done
TD=""
reset_dirs; rm -rf "$SECOND"; ts - "$DIRS"; gives "no TMPDIR: /tmp itself, open as it is" "$FT"
ts - "$DIRS"; gives "/tmp itself, the second time" "$FT"
TD=$FT
reset_dirs; rm -rf "$SECOND"; ts - "$DIRS"; gives "a TMPDIR of /tmp is the same" "$FT"
TD=""
for how in link file open other-writes group-writes readonly foreign; do
  reset_dirs; rm -rf "$SECOND"; mkdir -m 700 "$FT/core-tests-$ME"
  if ! spoil "$FT/core-tests-$ME" "$how"; then note "NOT RUN here: core-tests-<uid> that is '$how' (root: $ROOTLY)"; continue; fi
  ts - "$DIRS"; why "core-tests-<uid> in /tmp is $how: TS_DIR is empty and TS_WHY says why" '^\|.*[a-z]'
done
# With a candidate that is fine, a core-tests-<uid> made by someone else isn't.
for how in link open group-writes; do
  reset_dirs; rm -rf "$SECOND"; mkdir -m 700 "$FT/core-tests-$ME"; chmod 777 "$FT/core-tests-$ME"
  mkdir -m 700 "$WORK/first dir/core-tests-$ME"; spoil "$WORK/first dir/core-tests-$ME" "$how"
  ts "$WORK/first dir" "$DIRS"; why "core-tests-<uid> in CORE_TESTS_DIR is $how: not used" '^\|.*[a-z]'
done
reset_dirs; rm -rf "$SECOND"; mkdir -m 777 "$FT/core-tests-$ME"; chmod 777 "$FT/core-tests-$ME"
# From here on /tmp/claude-<uid> and /tmp itself can't be used: a case has its own CORE_TESTS_DIR or nothing.

# ---- the record (R1, R4, R7)
fresh
ts "$C" "$READ" "$H64"; no "no record yet"
D1=$(date -u +%F); ts "$C" "$WRITE" "$H64" 0.10.0-synthetic 4321; D2=$(date -u +%F)
code "a pass is recorded" 0
ts "$C" "$READ" "$H64"; code "and found by another process" 0
has "with its version, number of files and day" "^0\.10\.0-synthetic\|4321\|[^|]*($D1|$D2)[^|]*$"
REC="$S/pass/$H64"; out="no regular file at pass/<fingerprint>"; if [[ -f "$REC" && ! -L "$REC" ]]; then ok; else bad "it is the file pass/<fingerprint>"; fi
out=$(mode_of "$S/pass"); has "others can't write where it sits" '^d....-..-.$'
ts "$C" "$READ" "${H64%?}"; no "a shorter fingerprint"
ts "$C" "$READ" ""; no "an empty fingerprint"
ts "$C" "$WRITE" "" 1.0 5; code "an empty fingerprint can't be recorded" 1; why "and it says why" '[a-z]'
cp "$REC" "$WORK/good" 2>/dev/null || : > "$WORK/good"
ln "$REC" "$WORK/held" 2>/dev/null
ts "$C" "$WRITE" "$H64" 0.10.1-synthetic 77; code "recorded again" 0
ts "$C" "$READ" "$H64"; code "found again" 0; has "with the new facts" '^0\.10\.1-synthetic\|77\|'
if [[ -s "$WORK/good" ]] && cmp -s "$WORK/good" "$WORK/held"; then ok; else out=$(cat "$WORK/held" 2>&1); bad "it was renamed into place: the old file kept its contents"; fi
rm -f "$WORK/held"
LIB=$REAL; fresh
ts "$C" "$WRITE" "$H64" 0.10.0-synthetic 8; code "the file as it is, not the copy, records" 0
ts "$C" "$READ" "$H64"; code "and finds" 0; has "the same facts" '^0\.10\.0-synthetic\|8\|'
LIB=$SUT
(umask 000; fresh; chmod 700 "$C"; ts "$C" "$WRITE" "$H64" 1.0 8; printf '%s' "$rc" > "$WORK/rc"); rc=$(cat "$WORK/rc"); N=$((N + 1)); C="$WORK/c/$N"
code "recorded under a umask of 000" 0
ts "$C" "$READ" "$H64"; code "it can still be used" 0

# A record that isn't one. Each starts from a good record that reads 0, so only the damage can be the reason.
out=$(tr '\n' ' ' < "$WORK/good"); has "the record holds its facts as plain text" '0\.10\.0-synthetic.*4321|4321.*0\.10\.0-synthetic'
PWN="$WORK/pwned"
have() {  # have: a fresh directory with the good record, in $REC
  fresh; REC="$S/pass/$H64"; ts "$C" "$WRITE" "$H64" 0.10.0-synthetic 4321
  mkdir -p "$S/pass"; chmod 700 "$S" "$S/pass"; cp "$WORK/good" "$REC"; ts "$C" "$READ" "$H64"
  if [[ "$rc" != 0 ]]; then bad "setup: a copied record is good"; fi
}
refuse() { ts "$C" "$READ" "$H64"; no "$1"; if [[ -e "$PWN" ]]; then bad "$1: its shell code ran"; rm -f "$PWN"; fi; }
have
: > "$REC"; refuse "an empty record"
printf '\n\n\n\n\n\n' > "$REC"; refuse "a record of empty lines"
head -c 300 /dev/zero > "$REC"; refuse "a record of NUL bytes"
printf '\377\376\001garbage\002\n' > "$REC"; refuse "a record of garbage"
printf 'touch "%s"\n$(touch "%s")\n`touch "%s"`\n' "$PWN" "$PWN" "$PWN" > "$REC"; refuse "a record of shell code"
for v in 'x' '-5' '' '4 2' '0x10' "a[\$(touch $PWN)]" "\$(touch $PWN)" "1+1"; do
  awk -v v="$v" '{ i = index($0, "4321"); if (i) $0 = substr($0, 1, i - 1) v substr($0, i + 4); print }' "$WORK/good" > "$REC"
  refuse "a record with '${v//$WORK/W}' files"
done
{ cat "$WORK/good"; printf 'touch "%s"\n' "$PWN"; } > "$REC"; refuse "a good record with shell code after it"
{ printf 'touch "%s"\n' "$PWN"; cat "$WORK/good"; } > "$REC"; refuse "a good record with shell code before it"
size=$(wc -c < "$WORK/good"); size=$((size))
# The last byte may be a newline alone, which says nothing; every shorter piece has lost a fact or a part of one.
fresh
ts "$C" 'ts_dir; ts_record_write "$1" a 1 || exit 99
  good=$(cat "$2"; echo .); good=${good%.}; seen=0
  for (( n = 0; n <= ${#good} - 2; n++ )); do
    printf "%s" "${good:0:n}" > "$TS_DIR/pass/$1"; seen=$((seen + 1))
    if ts_record_read "$1" 2>/dev/null; then echo "cut off after $n bytes: taken for good"; fi
  done
  printf "%s" "$good" > "$TS_DIR/pass/$1"; ts_record_read "$1" && echo "whole: good, after $seen pieces"' "$H64" "$WORK/good"
is "a record cut off anywhere is refused" "whole: good, after $((size - 1)) pieces"

have; mv "$REC" "$S/pass/kept"; ln -s kept "$REC"; refuse "a record that is a link to a good one"
rm -f "$REC"; ln -s nowhere "$REC"; refuse "a record that is a link to nothing"
rm -f "$REC"; mkdir "$REC"; refuse "a record that is a folder"
ts "$C" "$WRITE" "$H64" 1.0 5; code "a folder in its place: can't be recorded" 1; why "a folder in its place: it says why" '[a-z]'
rmdir "$REC" 2>/dev/null || rm -rf "$REC"; mkfifo "$REC"; refuse "a record that is a named pipe"
have; printf 'mine\n' > "$WORK/victim"; rm -f "$REC"; ln -s "$WORK/victim" "$REC"
ts "$C" "$WRITE" "$H64" 1.0 5; A=$rc; ts "$C" "$READ" "$H64"
if (( A == 0 && rc == 0 )) || (( A == 1 && rc > 0 && rc < 97 )); then ok; else bad "a link in its place: recorded and found, or refused (write $A, read $rc)"; fi
out=$(cat "$WORK/victim"); if (( A == 97 )); then bad "a link in its place isn't written through"; else is "a link in its place isn't written through" "mine"; fi
if (( ROOTLY )); then
  note "NOT RUN as root: an unreadable record, a directory that can't be written"
  have; chown 65534 "$REC"; refuse "another user's record"
else
  have; chmod 000 "$REC"; refuse "a record that can't be read"
  note "NOT RUN: another user's record, and another user's directory (only root can make them)"
  have; rm -f "$REC"; ts "$C" 'ts_dir; chmod 500 "$TS_DIR/pass" "$TS_DIR"; TS_WHY=""; ts_record_write "$1" 1.0 5 2>/dev/null; s=$?
    chmod 700 "$TS_DIR" "$TS_DIR/pass"; printf "%s" "$TS_WHY"; (exit $s)' "$H64"
  code "a read-only directory: can't be recorded" 1; why "a read-only directory: it says why" '[a-z]'
  refuse "a read-only directory: no record after"
fi
for how in 777 770 702; do
  have; chmod "$how" "$S/pass"; refuse "a record in a pass directory of mode $how"
  have; chmod "$how" "$S"; refuse "a record in a shared directory of mode $how"
done
# No room: every write fails, as on a full disk.
have; rm -f "$REC"
ts "$C" 'ts_dir; trap "" XFSZ; (ulimit -f 0; TS_WHY=""; ts_record_write "$1" 1.0 5 2>/dev/null; s=$?; printf "%s" "$TS_WHY"; exit $s)' "$H64"
code "no room: can't be recorded" 1; why "no room: it says why" '[a-z]'
refuse "no room: no record after"
ts - "$WRITE" "$H64" 1.0 5; code "no shared directory: can't be recorded" 1; why "no shared directory: it says why" '[a-z]'
ts - "$READ" "$H64"; no "no shared directory: no record"

# ---- the times (R9, R10)
lines() { local IFS=$'\n'; printf '%s' "$*"; }
tsv() { printf '%s\t%s\n' "$@"; }  # tsv <file> <seconds>...
sec() { awk -F '\t' -v f="$1" '$1 == f { print $2 }' 2>/dev/null < "$2"; }  # sec <test file> <times file>
a=tests/test-a.sh b=tests/test-b.sh c=tests/test-c.sh d=tests/test-d.sh a2=tests/test-a.sh.d.sh g=tests/testXa.sh
fresh
ts "$C" "$ORDER" "$c" "$a" "$b"; code "no times: an order" 0; is "no times: the order given" "$(lines "$c" "$a" "$b")"
ts "$C" 'ts_dir; ts_order; echo "${#TS_ORDER[@]}"'; is "no files: an empty order" 0
tsv "$a" 9 "$b" 100 "$c" 20 tests/test-gone.sh 500 > "$WORK/run1.tsv"
ts "$C" "$TIMES" "$WORK/run1.tsv"; code "the times are written" 0; is "TS_TIMES is times.tsv in the shared directory" "$S/times.tsv"
TF="$S/times.tsv"; out="$(sec "$a" "$TF") $(sec "$b" "$TF") $(sec "$c" "$TF") $(sec tests/test-gone.sh "$TF")"
is "it has every file's seconds" "9 100 20 500"
ts "$C" "$ORDER" "$a" "$b" "$c"; is "slowest first, by number, and a file that is gone isn't in it" "$(lines "$b" "$c" "$a")"
ts "$C" "$ORDER" "$a" "$d" "$b" "$a2" "$c" "$g"; is "files without a time go first, in the order given" "$(lines "$d" "$a2" "$g" "$b" "$c" "$a")"
ts "$C" 'set -f; TS_ORDER=(old one two three four); ts_dir; ts_order "$@"; printf "%s\n" "${TS_ORDER[@]}"' "$a" "$c"
is "an earlier TS_ORDER doesn't stay" "$(lines "$c" "$a")"
ln "$TF" "$WORK/held.tsv" 2>/dev/null; cp "$TF" "$WORK/old.tsv" 2>/dev/null
tsv "$a" 300 "$d" 1 > "$WORK/run2.tsv"
ts "$C" "$TIMES" "$WORK/run2.tsv"; code "a second run's times are written" 0
out="$(sec "$a" "$TF") $(sec "$b" "$TF") $(sec "$c" "$TF") $(sec "$d" "$TF")"
is "they are merged: new ones replace, the others stay" "300 100 20 1"
ts "$C" "$ORDER" "$a" "$b" "$c" "$d"; is "the merged order" "$(lines "$a" "$b" "$c" "$d")"
if [[ -s "$WORK/old.tsv" ]] && cmp -s "$WORK/old.tsv" "$WORK/held.tsv"; then ok; else out=$(cat "$WORK/held.tsv" 2>&1); bad "times.tsv was renamed into place: the old file kept its contents"; fi
cp "$TF" "$WORK/times.good" 2>/dev/null || : > "$WORK/times.good"

damaged() {  # damaged <name>: times.tsv, as it is now, counts as none
  ts "$C" "$ORDER" "$c" "$a" "$d" "$b"; A=$rc; is "$1: the order given" "$(lines "$c" "$a" "$d" "$b")"
  rc=$A; code "$1: no failure" 0
  if [[ -e "$PWN" ]]; then bad "$1: its shell code ran"; rm -f "$PWN"; fi
}
# Undamaged these four come out as a b c d, so the order given shows that the times weren't used.
badline() { { head -n 2 "$WORK/times.good"; printf '%s\n' "$1"; tail -n +3 "$WORK/times.good"; } > "$TF"; }
if [[ -s "$WORK/times.good" ]]; then
  : > "$TF"; damaged "an empty times file"
  printf '\377\376garbage\001\n' > "$TF"; damaged "a times file of garbage"
  for v in x -4 '' 1.5x '3 4' 0x1f "a[\$(touch $PWN)]" "\$(touch $PWN)"; do badline "tests/test-z.sh$T$v"; damaged "one line with '${v//$WORK/W}' seconds"; done
  badline 'tests/test-z.sh 12'; damaged "one line without a tab"
  badline "touch \"$PWN\""; damaged "one line of shell code"
  # Not wrong by its shape, and no number that bash can count with: every file still comes out once.
  for v in "$(printf '9%.0s' {1..40})" 08; do
    badline "tests/test-d.sh$T$v"; ts "$C" "$ORDER" "$c" "$a" "$d" "$b"; code "${#v} digits, '${v:0:3}': no failure" 0
    out=$(sort <<<"$out"); is "${#v} digits, '${v:0:3}': every file once" "$(lines "$a" "$b" "$c" "$d")"
  done
  rm -f "$TF"; mkdir "$TF"; damaged "a folder in its place"; rmdir "$TF"
  if (( ROOTLY )); then note "NOT RUN as root: a times file that can't be read"
  else cp "$WORK/times.good" "$TF"; chmod 000 "$TF"; damaged "a times file that can't be read"; chmod 600 "$TF"; fi
  badline "tests/test-z.sh${T}x"; ts "$C" "$TIMES" "$WORK/run1.tsv"; code "times written over a damaged file" 0
  ts "$C" "$ORDER" "$a" "$b" "$c"; is "and they can be used" "$(lines "$b" "$c" "$a")"
else bad "damaged times: there is no good times file to start from"; fi

spare() {  # spare <name>: TS_TIMES, in $out, is some other file with run1's seconds
  local p=$out; if (( rc == 0 )) && [[ -n "$p" && -f "$p" ]]; then ok; else bad "$1: TS_TIMES is a file"; fi
  out="$(sec "$a" "$p") $(sec "$b" "$p") $(sec "$c" "$p")"; is "$1: it has this run's seconds" "9 100 20"
  if [[ -f "$p" && "$p" != "$C"/* ]]; then rm -f "$p"; fi
}
TD="$WORK/open"  # open to all, so no candidate, but mktemp can use it where /tmp itself is read-only
ts - "$TIMES" "$WORK/run1.tsv"; spare "no shared directory"
ts - "$ORDER" "$c" "$a"; is "no shared directory: the order given" "$(lines "$c" "$a")"
if (( ! ROOTLY )); then
  fresh; ts "$C" 'ts_dir; chmod 500 "$TS_DIR"; ts_times_write "$1" 2>/dev/null; s=$?; chmod 700 "$TS_DIR"; printf "%s" "$TS_TIMES"; (exit $s)' "$WORK/run1.tsv"
  spare "a read-only directory"
fi

TD=""

# Suites that write at once: whoever reads finds a whole file, and no earlier time is lost.
fresh; for (( i = 0; i < 400; i++ )); do tsv "tests/test-base-$i.sh" "$((i + 1))"; done > "$WORK/base.tsv"
ts "$C" "$TIMES" "$WORK/base.tsv"; code "400 times are written" 0; TF="$S/times.tsv"
GOOD="^tests/test-(base-[0-9]+|w[1-4])\.sh${T}[0-9]+\$"
writer() {  # writer <n>: eight writes; runs in the background, so its $END and $rc are its own
  tsv "tests/test-w$1.sh" "$1" > "$WORK/w$1.tsv"; local from="$WORK/w$1.tsv" WORK="$WORK/w$1"; mkdir -p "$WORK"
  ts "$C" 'ts_dir; for n in 1 2 3 4 5 6 7 8; do ts_times_write "$1" || exit 99; [[ "$TS_TIMES" == "$TS_DIR/times.tsv" ]] || exit 99; done' "$from"
  echo "$rc" > "$WORK/rc"
}
for w in 1 2 3 4; do writer "$w" & done
short="" reads=0
while [[ -n "$(jobs -r)" ]] || (( reads == 0 )); do
  snap=$(cat "$TF" 2>/dev/null; echo end); reads=$((reads + 1))
  if [[ "$(grep -c '^tests/test-base-' <<<"$snap")" != 400 || "$(grep -vcE "$GOOD" <<<"$snap")" != 1 ]]; then short="read $reads isn't a whole file"; break; fi
done
wait
out=$(cat "$WORK"/w[1-4]/rc | tr '\n' ' '); is "four suites write their times at once" "0 0 0 0 "
out=$short; is "a reader always finds a whole file" ""
out="$(grep -c "^tests/test-base-" "$TF" 2>/dev/null) $(grep -vcE "$GOOD" "$TF" 2>/dev/null)"
is "after them, every earlier time is there and every line is whole" "400 0"
out=$(find "$S" -type f ! -name times.tsv 2>/dev/null); if [[ -d "$S" ]]; then is "no temp file is left" ""; else bad "no temp file is left"; fi

# ---- the real /tmp wasn't used: whatever a case made, it made in $WORK
out=$(ls -A "$FT" 2>&1); if [[ -f "$SUT" ]]; then is "the stand-in for /tmp holds only what these cases put there" "core-tests-$ME"; else bad "the stand-in for /tmp"; fi
finish
