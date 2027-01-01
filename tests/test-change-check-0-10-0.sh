#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold Markdown backticks and text the shell must never expand
# shellcheck disable=SC2030,SC2031  # each place runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-change T1 (R4 to R6): a change spec whose plan doesn't follow its shape says so in `kit-status --check` and
# `hawthorne questions`, and no other spec's output moves.
# Every case is run twice: as a change spec, and as its twin, the same files with another type. What the first prints
# beyond the second is the change check's; everything else, and the exit code, must be the same. So no wording is pinned,
# only the task ids and files a note names, and "didn't run" where something can't be read.
# Not pinned, on purpose, because the spec leaves it open: the notes' wording and grouping; `none` beside a path, or as a
# `- none` line; text before the first `- ` line; a path that stands only on a continuation line; a fence that never ends;
# a first task that depends on itself or on an id that isn't in the plan; an unreadable requirements.md with no plan.md;
# what the notes say of the tasks when the list can't be read; a feature spec's output when the library doesn't load.
# Both mock kits, the workspace with CHECK_WORKSPACE_REPOS off and on, each in a process of its own.
# R7 is in tests/test-change-check-prop-0-10-0.sh. Synthetic data only; none of this repo's git history. SHOW=1 prints
# each command's output, KEEP=1 keeps $WORK, and CC_PLACES="web direct" runs those only.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME BASH_ENV CLAUDE_PROJECT_DIR GIT_DIR GIT_WORK_TREE
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED BRANCH_PREFIX
unset CHECK_WORKSPACE_REPOS KIT_NAME USER_LABEL REPO_DECISIONS_FILE FORECAST_WORKDAYS XDG_STATE_HOME
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git and kit-status print physical paths
export HOME="$WORK/home" TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-01-01T00:00:00Z
export GIT_AUTHOR_DATE='@1767225600 +0000' GIT_COMMITTER_DATE='@1767225600 +0000'
umask 022
SLUG=shape-demo OTHER=plain-demo
CHANGE='**Type:** change' FEATURE='**Type:** feature'
UNRUN_RE='([Dd]idn.{1,3}t|[Dd]id not) run'
bail() { echo "Bail out! $*"; exit 2; }

# ---- The texts -------------------------------------------------------------------------------------------------------
# REQ is requirements.md with @@ where the type line goes; AFTER, when set, is a function that edits the written file.
REQ="" AFTER=""
list() {  # list <the section's text>: a requirements.md with that under `## Tests this changes`
  REQ='# Shape demo'$'\n\n''@@'$'\n\n''## Stays the same'$'\n\n''1. The synthetic reader keeps its exit code.'$'\n\n'"## Tests this changes"$'\n\n'"$1"$'\n\n''## Milestones'$'\n\n''None yet.'
}
paths() { local s="" p; for p in "$@"; do s+="- \`$p\`: a synthetic reason"$'\n'; done; list "${s%$'\n'}"; }
put_req() { mkdir -p "$D"; printf '%s\n' "${REQ/@@/"$1"}" > "$D/requirements.md" || bail "can't write requirements.md"; ${AFTER:-:} "$D/requirements.md"; }

ROWS=() PINS="" IDX='## Task index'
plan() {  # plan <id>|<deps>...: plan.md with those rows, in that order, and $PINS under the pinned table
  local r
  ROWS=("$@")
  {
    printf '# Plan\n\n## Open questions\n\nNone.\n\n## Tasks\n\n'
    for r in "$@"; do printf '### %s: a synthetic part\n- verify: `true`\n\n' "${r%%|*}"; done
    [[ -z "$PINS" ]] || printf '## Pinned locked edits\n\n| file | task | change |\n|---|---|---|\n%s\n' "$PINS"
    printf '%s\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n' "$IDX"
    for r in "$@"; do printf '| %s | S | %s | - | a synthetic goal |\n' "${r%%|*}" "${r#*|}"; done
  } > "$D/plan.md" || bail "can't write plan.md"
}
pins() { local a; PINS=""; for a in "$@"; do PINS+="| \`${a%%|*}\` | ${a#*|} | a synthetic change |"$'\n'; done; }

# ---- Running both commands, and what the change check adds -------------------------------------------------------------
BIN="$CORE/bin"
both() {  # both <name>: questions and --check for $SLUG, in $T/<name>.{q,c}, the exits in $T/<name>.{q,c}.rc
  # Side by side, for time: neither writes anything.
  { (cd "$P" && timeout 60 "$BIN/hawthorne" questions "$SLUG") > "$T/$1.q" 2>&1 </dev/null; printf '%s\n' "$?" > "$T/$1.q.rc"; } &
  { (cd "$P" && timeout 60 "$BIN/kit-status" --check "$SLUG") > "$T/$1.c" 2>&1 </dev/null; printf '%s\n' "$?" > "$T/$1.c.rc"; } &
  wait
  if (( SHOW )); then printf '\n== %s, %s ==\n' "$M" "$1"; cat "$T/$1.q" "$T/$1.c"; fi
}
twin() { put_req "$FEATURE"; both twin; }
# The counts are compared on their own; bash's warning about a NUL byte isn't a note.
strip() { grep -avE '^(questions|CHECK): |ignored null byte|^$' "$1"; }
added() { diff -a <(strip "$T/twin.$1") <(strip "$T/live.$1") | sed -n 's/^> //p'; }
lost() { diff -a <(strip "$T/twin.$1") <(strip "$T/live.$1") | sed -n 's/^< //p'; }
count_of() { sed -nE "s/^$2.* ([0-9]+) (note|notes|groups).*/\\1/p" "$T/$1"; }  # the notes of a CHECK line, or the groups
same_rest() {  # same_rest <label>: nothing of the twin's output is gone, the exits and the mismatches are the same
  local x a b
  for x in q c; do
    eq "$1 [$M $x]: nothing else is lost" "$(lost "$x")" ""
    eq "$1 [$M $x]: the exit code is the twin's" "$(cat "$T/live.$x.rc")" "$(cat "$T/twin.$x.rc")"
  done
  a=$(sed -nE 's/^CHECK: ([0-9]+ mismatch(es)?).*/\1/p' "$T/live.c") b=$(sed -nE 's/^CHECK: ([0-9]+ mismatch(es)?).*/\1/p' "$T/twin.c")
  eq "$1 [$M c]: the same mismatches" "$a" "$b"
}
live() { put_req "${1-$CHANGE}"; both live; }
# holds <text> <path>: some line has the path as a word of its own, not as part of a longer one
holds() {
  local l
  while IFS= read -r l; do
    l=" $l "
    [[ "$l" != *[\ :,\;\(\`\'\"]"$2"[\ :,\;.\)\`\'\"]* ]] || return 0
  done <<<"$1"
  return 1
}
ids_in() {  # ids_in <text>: the plan's task ids it names, but for the first task's, in the order they come
  local w r seen=" " o=""
  while IFS= read -r w; do
    w=${w%.}
    for r in "${ROWS[@]:1}"; do
      [[ "${r%%|*}" == "$w" && "$seen" != *" $w "* ]] || continue
      seen+="$w "; o+=" $w"
    done
  done < <(grep -oE '[A-Za-z0-9._/-]+' <<<"$1")
  printf '%s' "${o# }"
}
FILES=()  # every path a case knows; a note may name only the wanted ones
judge() {  # judge <label> <ids wanted> [<file wanted>...]: what each command adds names these and no others, in this order
  local lab=$1 want=$2 x new f got pos last; shift 2
  same_rest "$lab"
  for x in q c; do
    new=$(added "$x"); out=$new
    if [[ -n "$new" ]]; then ok; else bad "$lab [$M $x]: something is noted"; fi
    if grep -qE -- "$UNRUN_RE" <<<"$new"; then bad "$lab [$M $x]: the check ran"; else ok; fi
    got=$(ids_in "$new"); eq "$lab [$M $x]: the tasks named" "$got" "$want"
    last=-1
    for f in "$@"; do
      out=$new
      if ! holds "$new" "$f"; then bad "$lab [$M $x]: $f is named"; continue; fi
      pos=${new%%"$f"*}; pos=${#pos}
      if (( pos > last )); then ok; else bad "$lab [$M $x]: $f comes in the list's order"; fi
      last=$pos
    done
    for f in ${FILES[@]+"${FILES[@]}"}; do
      [[ " $* " != *" $f "* ]] || continue
      out=$new; if holds "$new" "$f"; then bad "$lab [$M $x]: $f isn't named"; else ok; fi
    done
  done
  counted "$lab"
}
counted() {  # counted <label>: --check's additions are `note` lines of this spec, and both counts grow with them
  local new n a b
  new=$(added c); out=$new
  if grep -qavE "^note      $SLUG: " <<<"$new"; then bad "$1 [$M c]: only note lines of $SLUG are added"; else ok; fi
  n=$(grep -c . <<<"$new"); a=$(count_of twin.c CHECK:); b=$(count_of live.c CHECK:)
  eq "$1 [$M c]: the count of notes grows by the notes" "$b" "$((a + n))"
  n=$(grep -c '^### ' "$T/live.q"); eq "$1 [$M q]: the count of groups is the sections'" "$(count_of live.q questions:)" "$n"
}
silent() {  # silent <label>: byte for byte the twin's output
  local x
  for x in q c; do
    if cmp -s "$T/twin.$x" "$T/live.$x"; then ok; else out=$(diff -a "$T/twin.$x" "$T/live.$x"); bad "$1 [$M $x]: the output is the twin's"; fi
    eq "$1 [$M $x]: the exit code is the twin's" "$(cat "$T/live.$x.rc")" "$(cat "$T/twin.$x.rc")"
  done
}
unrun() {  # unrun <label>: each command says once that the check didn't run
  local n
  same_rest "$1"; counted "$1"
  out=$(added c); n=$(grep -c . <<<"$out")
  if [[ "$n" == 1 ]] && grep -qE -- "$UNRUN_RE" <<<"$out"; then ok; else bad "$1 [$M c]: one note, that the check didn't run"; fi
  out=$(added q); n=$(grep -c '^### ' <<<"$out")
  if [[ "$n" == 1 ]] && grep -qE -- "$UNRUN_RE" <<<"$out"; then ok; else bad "$1 [$M q]: one section, that the check didn't run"; fi
}
notes() { local n; n=$(added c | grep -c .); eq "$1 [$M c]: $2 note lines" "$n" "$2"; }

# ---- The places --------------------------------------------------------------------------------------------------------
place() {  # place <web|ws-off|ws-on>
  local r a
  M=$1; T="$WORK/$M.t"; mkdir -p "$T"
  if [[ "$M" == web ]]; then
    export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
    P="$WORK/web"; SD=docs/specs; PRE=""
    new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"; git -C "$P" add .kit; git -C "$P" commit -qm kit || bail "no commit in $P"
  else
    a="$WORK/kits/$M"; mkdir -p "$a"; cp -R "$CORE/tests/mocks/workspace/kit" "$a/" || bail "can't copy the workspace mock"
    printf 'CHECK_WORKSPACE_REPOS=%s\n' "${M#ws-}" >> "$a/kit/adapter.conf"; export KIT_ADAPTER="$a/kit/adapter.conf"
    P="$WORK/$M"; SD=specs; PRE=src/pkga/
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; done
    ! git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1 || bail "$P is inside a git repo on this machine"
  fi
  D="$P/$SD/$SLUG"; mkdir -p "$D"
}
track() { (cd "$P" && "$CORE/bin/kit-status" init "$1" && "$CORE/bin/kit-status" sync "$1") >/dev/null 2>&1 || bail "kit-status can't track $1 ($M)"; }
GOOD=('T1|-' 'T2|T1' 'T3|T2' 'T4|T1, T3')
good() { FILES=(); PINS=""; IDX='## Task index'; AFTER=""; plan "${GOOD[@]}"; list none; }

# ---- R6: the whole output of a spec that isn't a change, as main prints it ----------------------------------------------
literal() {
  local q c body
  q=$'\n''questions: 0 groups'
  c="note      repo: git checks not run in multi-repo-workspace mode: task commits, branches and merges are for you to confirm"$'\n''CHECK: 0 mismatches, 1 note (1 spec)'
  [[ "$M" != ws-on ]] || c='CHECK: 0 mismatches, 0 notes (1 spec)'
  [[ "$M" != web ]] || c='note      repo: no passing mock-verify run in this checkout yet'$'\n''CHECK: 0 mismatches, 1 note (1 spec)'
  good; plan 'T1|-' 'T2|-' 'T3|-' 'T4|-'; paths "${PRE}tests/a.sh"
  put_req "$FEATURE"; both live
  eq "R6 [$M]: a feature spec: questions prints main's text" "$(cat "$T/live.q")" "$q"
  eq "R6 [$M]: a feature spec: --check prints main's text" "$(cat "$T/live.c")" "$c"
  body=${REQ/@@/"$CHANGE"}
  rm -f "$D/requirements.md"; printf '%s\n' "$body" > "$D/bugfix.md"; both live
  eq "R6 [$M]: a bugfix spec: questions prints main's text" "$(cat "$T/live.q")" "$q"
  eq "R6 [$M]: a bugfix spec: --check prints main's text" "$(cat "$T/live.c")" "$c"
  eq "R6 [$M]: both exit 0" "$(cat "$T/live.q.rc" "$T/live.c.rc")" $'0\n0'
  rm -f "$D/bugfix.md"
}

# ---- R4: the three notes ------------------------------------------------------------------------------------------------
three_notes() {
  local a=${PRE}tests/a.sh b=${PRE}tests/b.sh c=${PRE}tests/fixtures/c.txt i
  good; twin; live; silent "R4: a plan that follows the shape"

  # Each depends on the other, so the first note stands alone.
  plan 'T1|T2' 'T2|T1' 'T3|T2' 'T4|T1'; twin; live
  judge "R4: the first task depends on another" ""; notes "R4: the first task depends on another" 1
  for i in q c; do out=$(added "$i"); if [[ " $(grep -oE '[A-Za-z0-9]+' <<<"$out" | tr '\n' ' ')" == *" T1 "* ]]; then ok; else bad "R4 [$M $i]: the first task's note names it"; fi; done
  plan 'T1|none' 'T2|T1' 'T3|T2' 'T4|T1'; twin; live; silent "R4: the first task's deps are none"

  plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T2'; twin; live
  judge "R4: one task apart from the first" T3; notes "R4: one task apart from the first" 1
  plan 'T1|-' 'T2|T1' 'T3|T2' 'T4|T3'; twin; live; silent "R4: through two others"
  plan 'T1|-' 'T2|T3' 'T3|T4' 'T4|T1'; twin; live; silent "R4: through tasks that come later in the table"
  plan 'T1|-' 'T2|-' 'T3|T2' 'T4|T1'; twin; live; judge "R4: a chain that never meets the first" "T2 T3"
  plan 'T1|-' 'T2|T1' 'T3|T2' 'T4|T2, T9'; twin; live; silent "R4: an unknown dep beside a good one"
  plan 'T1|-' 'T2|T1' 'T3|T2' 'T4|T9'; twin; live; judge "R4: only an unknown dep" T4
  plan 'T1|-' 'T2|T3' 'T3|T2' 'T4|T1'; twin; live; judge "R4: two that wait for each other" "T2 T3"

  good; paths "$a" "$b"; FILES=("$a" "$b" "$c")
  pins "$b|T2"; plan "${GOOD[@]}"; twin; live
  judge "R4: one file isn't pinned" "" "$a"; notes "R4: one file isn't pinned" 1
  pins "$b|T2" "$a|T4"; plan "${GOOD[@]}"; twin; live; silent "R4: each file is pinned to some task"
  PINS=""; plan "${GOOD[@]}"; twin; live; judge "R4: no pinned table" "" "$a" "$b"
  pins "$a.old|T2" "x$b|T2" "$c|T3"; plan "${GOOD[@]}"; twin; live; judge "R4: only near misses are pinned" "" "$a" "$b"

  # Together, on a plan that is also out of step with the status file: the exit stays 1.
  pins "$b|T3"; plan 'T1|T2' 'T2|-' 'T3|T1' 'T5|T3'; twin; live
  judge "R4: all three, on a spec with a mismatch" T2 "$a"; notes "R4: all three, on a spec with a mismatch" 3
  eq "R5 [$M]: that --check exits 1, as its twin" "$(cat "$T/live.c.rc")" 1
}

# ---- How the plan is read -------------------------------------------------------------------------------------------------
plan_reading() {
  local a=${PRE}tests/a.sh b=${PRE}tests/b.sh c=${PRE}tests/c.sh f big
  good
  plan 'T3|-' 'T1|T3' 'T2|-' 'T4|T1'; twin; live; judge "the first row is the first task, not T1" T2
  plan 'T1|-' 'T4|-' 'T3|T1' 'T2|-'; twin; live; judge "the notes come in the plan's order" "T4 T2"
  plan 'T1|-' 'T2|T1' 'T3|T9,T2' 'T4|T9 T2'; twin; live; silent "deps split at commas and at blanks"
  plan 'T1|-' 'T2|T1' 'T3|T10' 'T10|-'; twin; live; judge "T10 isn't T1" "T3 T10"
  plan 'T1.1|-' 'T2|T1.1' 'T3|T1x1' 'T4|T2'; twin; live; judge "an id is text, not a pattern" T3
  plan 'T1|-' 'T2|T1' 'T3|t1' 'T4|T2'; twin; live; judge "t1 isn't T1" T3
  IDX='## Task Index and its order'; plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T1'; twin; live; judge "the heading is matched by its beginning" T3
  IDX='## Task index'; printf 'x\n' > "$P/T1"
  plan 'T1|-' 'T2|T1' 'T3|*' 'T4|T?'; twin; live; judge "a dep is never a file name pattern" "T3 T4"; rm -f "$P/T1"

  # From a file, so none of it may be evaluated.
  plan 'T1|-' 'T2|T1' 'x[$(>PWNED)]|y[$(>PWNED)]' '$(>PWNED)|T1[$(>PWNED)]'; paths "${PRE}"'tests/$(>PWNED).sh' 'a[$(>PWNED)]'; twin; live
  same_rest "ids and paths that hold a command"
  for f in q c; do out=$(added "$f"); if [[ -n "$out" ]]; then ok; else bad "ids and paths that hold a command [$M $f]: something is noted"; fi; done
  out=$(find "$P" "$HOME" -name 'PWNED*'); eq "nothing of the plan is run [$M]" "$out" ""

  good; plan 'T1|-' 'T2|T1' $'T\x1b[31m3\x07\x7f|-' 'T4|T1'; paths $'tests/e\x1b[2Jv\x08il.sh'; twin; live
  for f in q c; do
    out=$(added "$f" | cat -v)
    if [[ "$out" == *'T[31m3'* && "$out" == *'tests/e[2Jvil.sh'* ]]; then ok; else bad "control characters are taken out [$M $f]: the id and the path are named without them"; fi
    if grep -qaP '[\x00-\x08\x0b-\x1f\x7f]' "$T/live.$f"; then bad "control characters [$M $f]: none is printed"; else ok; fi
  done

  good; plan 'T1|-' 'T2|T1' 'T3|T2' 'T4|-'; f=$(cat "$D/plan.md"); printf '%s' "$f" > "$D/plan.md"; twin; live
  judge "a plan with no final newline" T4
  printf -v big '%*s' 200000 ''; big=${big//    /abc$'\n'}
  good; plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T1'; f=$(cat "$D/plan.md"); printf '%s\n\n%s\n' "$big" "$f" > "$D/plan.md"; paths "$a"; FILES=("$a"); twin; live
  judge "a plan of 200 KB" T3 "$a"

  good; FILES=("$a" "$b" "$c")
  list "- \`$c\`: reads \`$b\`"$'\n'"  and goes on about \`$b\`."$'\n'"- \`$a\`"; twin; live; judge "the first path of each line, in the list's order" "" "$c" "$a"
  paths "$a"; REQ=${REQ%%$'\n\n''## Milestones'*}; AFTER=no_end; twin; live; judge "a list with no final newline" "" "$a"
  FILES=("${PRE}tests/with space.sh"); AFTER=""; paths "${FILES[0]}"; twin; live
  for f in q c; do out=$(added "$f"); has "a path with a space [$M $f] is named whole" 'tests/with space\.sh'; done
  pins "${FILES[0]}|T2"; plan "${GOOD[@]}"; twin; live; silent "a path with a space, pinned"
  good; paths "$a"; AFTER=crlf; twin; live; same_rest "a requirements.md with carriage returns"
  for f in q c; do out=$(added "$f"); if [[ -n "$out" ]]; then ok; else bad "a requirements.md with carriage returns [$M $f] isn't taken for another spec"; fi; done
  AFTER=""
}
no_end() { local t; t=$(cat "$1"); printf '%s' "$t" > "$1"; }
crlf() { local t; t=$(cat "$1"); printf '%s\r\n' "${t//$'\n'/$'\r\n'}" > "$1"; }

# ---- R6: the marker --------------------------------------------------------------------------------------------------------
marker() {
  local f3='```' t3='~~~' v
  good; plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T1'; twin
  # From here on the twin stays: nothing but the type line differs.
  is() { live "$2"; judge "R6: a change spec: $1" T3; }
  isnt() { live "$2"; silent "R6: not a change spec: $1"; }
  is "the line as the skill writes it" "$CHANGE"
  is "in other letters" '**tYPE:** Change'
  is "blanks after it" "$CHANGE"$' \t '
  is "a carriage return after it" "$CHANGE"$'\r'
  is "after a fence that has ended" "$f3"$'\n'"$FEATURE"$'\n'"$f3"$'\n'"$CHANGE"
  is "after a fence of tildes that has ended" "$t3 md"$'\n'"$t3"$'\n'"$CHANGE"
  isnt "no type line" 'A synthetic paragraph.'
  isnt "in a fence of backticks" "$f3"$'\n'"$CHANGE"$'\n'"$f3"
  isnt "in a fence that names a language" "$f3""markdown"$'\n'"$CHANGE"$'\n'"$f3"
  isnt "in a fence of tildes" "$t3"$'\n'"$CHANGE"$'\n'"$t3"
  isnt "in a fence of backticks, after tildes" "$f3"$'\n'"$t3"$'\n'"$CHANGE"$'\n'"$f3"
  isnt "in a longer fence, after a shorter one" "\`$f3"$'\n'"$f3"$'\n'"$CHANGE"$'\n'"\`$f3"
  isnt "indented" "  $CHANGE"
  isnt "in the middle of a line" "This spec has $CHANGE"
  isnt "a list item" "- $CHANGE"
  isnt "another word after it" "$CHANGE request"
  isnt "a longer word" "${CHANGE}s"
  isnt "a full stop after it" "$CHANGE."
  isnt "without the stars" 'Type: change'
  for v in refactor bugfix; do isnt "type $v" "**Type:** $v"; done
}

# ---- R5: what can't be read ------------------------------------------------------------------------------------------------
unreadable() {
  local a=${PRE}tests/a.sh k v
  good; mv "$D/plan.md" "$T/plan.md"; twin; live; silent "R5: no plan.md yet"
  for k in folder "dead link" mode; do
    case "$k" in folder) mkdir "$D/plan.md" ;; "dead link") ln -s "$D/nowhere.md" "$D/plan.md" ;; mode) cp "$T/plan.md" "$D/plan.md"; chmod 000 "$D/plan.md" ;; esac
    if [[ "$k" == mode && -r "$D/plan.md" ]]; then echo "# a mode doesn't stop this user: left out"
    else twin; live; unrun "R5: plan.md can't be read ($k)"; fi
    chmod 644 "$D/plan.md" 2>/dev/null; rm -rf "$D/plan.md"
  done
  cp "$T/plan.md" "$D/plan.md"; twin
  for k in folder "dead link" mode; do
    rm -rf "$D/requirements.md"
    case "$k" in folder) mkdir "$D/requirements.md" ;; "dead link") ln -s "$D/nowhere.md" "$D/requirements.md" ;; mode) REQ=${REQ:-x} put_req "$CHANGE"; chmod 000 "$D/requirements.md" ;; esac
    if [[ "$k" == mode && -r "$D/requirements.md" ]]; then echo "# a mode doesn't stop this user: left out"
    else both live; unrun "R5: requirements.md can't be read ($k)"; fi
  done
  rm -rf "$D/requirements.md"; both live; silent "R5: no requirements.md at all"

  good; : > "$D/plan.md"; twin; live; unrun "R5: an empty plan.md"
  plan; twin; live; unrun "R5: a Task index with no row"
  IDX='## Tasks in order'; plan "${GOOD[@]}"; twin; live; unrun "R5: no Task index"
  good; paths "$a"
  pins "/$a|T2"; plan "${GOOD[@]}"; twin; live; unrun "R5: a pinned table with an absolute file"
  pins "$a|T8"; plan "${GOOD[@]}"; twin; live; unrun "R5: a pinned table with an unknown task"
  list none; plan "${GOOD[@]}"; twin; live; unrun "R5: a bad pinned table, with nothing to pin"
  good; printf '\nA synthetic\0 byte.\n' >> "$D/plan.md"; twin; live; unrun "R5: a NUL byte in plan.md"
  good; AFTER=nul; twin; live; unrun "R5: a NUL byte in requirements.md"

  good; twin  # the plan stays from here on, so the twin does too
  for v in none None. NONE $'  none \t'; do list "$v"; live; silent "R5: the list is '$v'"; done
  list ""; live; unrun "R5: an empty list"
  list 'The tests stay as they are.'; live; unrun "R5: a list that is a sentence"
  list '- tests/a.sh: a path without backticks'; live; unrun "R5: a line without a backticked path"
  list "- \`$a\`: a synthetic reason"$'\n''- the other one'; live; unrun "R5: one line of two without a path"
  REQ=${REQ/'## Tests this changes'/'## Tests'}; live; unrun "R5: no list"
  list none; REQ+=$'\n\n''## Tests this changes'$'\n\n''none'; live; unrun "R5: the list is there twice"
}
nul() { printf '\nA synthetic\0 byte.\n' >> "$1"; }

# ---- Several specs, and one with no status file ----------------------------------------------------------------------------
several() {
  local x q
  good; plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T1'; twin; put_req "$CHANGE"
  mkdir -p "$P/$SD/$OTHER"; sed "s/change/feature/" "$D/requirements.md" > "$P/$SD/$OTHER/requirements.md"; cp "$D/plan.md" "$P/$SD/$OTHER/plan.md"
  # No status file for the second: a spec is asked about at prep before anything tracks it.
  q=$SLUG; SLUG=$OTHER; both live; x=$(cat "$T/live.q")
  sed 's/feature/change/' "$P/$SD/$OTHER/requirements.md" > "$T/r"; cp "$T/r" "$P/$SD/$OTHER/requirements.md"; both live
  out=$(cat "$T/live.q"); if [[ "$out" != "$x" && "$(ids_in "$out")" == T3 ]]; then ok; else bad "R4 [$M q]: a change spec that has no status file is noted"; fi
  SLUG=$q; sed 's/change/feature/' "$T/r" > "$P/$SD/$OTHER/requirements.md"; track "$OTHER"
  out=$(cd "$P" && "$BIN/hawthorne" questions "$SLUG" "$OTHER" 2>&1); rc=$?
  code "two specs [$M]: questions exits 0" 0
  hasnt "two specs [$M]: the feature spec beside a change spec has no section" "$OTHER"; has "two specs [$M]: the change spec has" "^### $SLUG: "
  out=$(cd "$P" && "$BIN/kit-status" --check 2>&1); rc=$?
  code "two specs [$M]: --check with no spec named exits 0" 0
  has "two specs [$M]: --check notes the change spec" "^note      $SLUG: .*T3"
  hasnt "two specs [$M]: and not the other" "^note      $OTHER: "
}

# ---- The live copy: a spec that is only on its ship branch --------------------------------------------------------------------
ship_copy() {
  good; plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T1'; put_req "$FEATURE"
  g() { git -C "$P" "$@" >/dev/null 2>&1 || bail "git $* in $P"; }
  g checkout -q -b "ship/$SLUG"; g add -- "$SD/$SLUG"; g commit -q -m 'the spec'; g checkout -q trunk; both twin
  g checkout -q "ship/$SLUG"; put_req "$CHANGE"; g add -- "$SD/$SLUG"; g commit -q -m 'a change'; g checkout -q trunk
  if [[ -e "$D/plan.md" ]]; then bail "the spec is still on trunk"; fi
  both live; judge "a spec that is only on its ship branch" T3
}

# ---- The library doesn't load ---------------------------------------------------------------------------------------------------
run_file() {
  mkdir -p "$P/.agent/hawthorne"; printf '%s\n' R1 > "$P/.agent/hawthorne/current"
  printf '%s\n' '{"permissions": {"allow": []}}' > "$P/.agent/hawthorne/settings.json"
  jq -n --arg s "$SLUG" '{schema: 1, id: "R1", created: "2026-01-01T00:00:00Z", base: "trunk", base_sha: "base0", refs_sha: null, approved: null,
    campaign: null, budget_seconds: 3600, used_seconds: 0, retries: 3, max_usd: null, spent_usd: 0, heartbeat_seconds: 0, delegation: "none",
    specs: [{slug: $s, title: $s, ship: "ship/\($s)", from: null, scoped: false, finished: false, partial: false}],
    tasks: [{slug: $s, id: "T1", goal: "a goal", size: "S", deps: [], verify: "true", status: "pending", attempts: 0, failures: [], parked: null,
      branch: null, verify_line: null, started: null, finished: null}],
    pinned: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null, session: null, restarts: 0,
    safety: null, log: []}' > "$P/.agent/hawthorne/run-R1.json" || bail "can't write a run file"
}
no_library() {
  local c="$WORK/$M.core" k n lib
  lib="$c/lib/plan-change.sh"
  mkdir -p "$c"; cp -R "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/templates" "$CORE/VERSION" "$c/" || bail "can't copy the core"
  good; plan 'T1|-' 'T2|T1' 'T3|-' 'T4|T1'; twin; put_req "$CHANGE"
  run_file; cp "$P/.agent/hawthorne/run-R1.json" "$T/run.json"
  for k in missing empty broken folder; do
    rm -rf "$lib"
    case "$k" in empty) : > "$lib" ;; broken) printf 'pc_notes() {\n  if\n' > "$lib" ;; folder) mkdir "$lib" ;; esac
    BIN="$c/bin"; both live
    same_rest "the library is $k"
    for n in q c; do
      out=$(added "$n" | grep -E -- "$UNRUN_RE")
      if [[ -n "$out" ]]; then ok; else bad "the library is $k [$M $n]: the check says that it didn't run"; fi
    done
    out=$(cd "$P" && HAWTHORNE_NOW=1767225600 "$BIN/hawthorne" next 2>/dev/null); rc=$?
    code "the library is $k [$M]: next exits 0" 0
    eq "the library is $k [$M]: next hands the task out" "$(jq -r '"\(.action) \(.task)"' <<<"$out" 2>&1)" "task T1"
    out=$(cd "$P" && HAWTHORNE_NOW=1767225600 "$BIN/hawthorne" task "$SLUG" T1 start 2>&1); rc=$?
    code "the library is $k [$M]: hawthorne's task start exits 0" 0
    cp "$T/run.json" "$P/.agent/hawthorne/run-R1.json"
    BIN="$CORE/bin"
  done
}

# ---- The library's functions, called directly ---------------------------------------------------------------------------------------
PC='set -uo pipefail; CORE_HOME=$1; shift; . "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/plan-pins.sh" && . "$CORE_HOME/lib/plan-change.sh" || exit 90; '
pc() { local s=$1; shift; out=$(timeout 60 bash -c "$PC$s" pc "$CORE" "$@" 2>/dev/null); rc=$?; }
direct() {
  local plan req well t
  M=direct; D="$WORK/direct"; mkdir -p "$D"; PRE=""; export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  good; plan 'T1|-' 'T2|T1' 'T3|-'; plan=$(cat "$D/plan.md"); paths tests/a.sh tests/b.sh; put_req "$CHANGE"; req=$(cat "$D/requirements.md")
  pc 'pc_is_change <<<"$1"' "$req"; code "pc_is_change: 0 for a change spec" 0
  pc 'pc_is_change <<<"$1"' "${req/"$CHANGE"/"$FEATURE"}"; if [[ "$rc" != 0 && "$rc" != 90 && "$rc" != 127 ]]; then ok; else bad "pc_is_change: not 0 for another spec (exit $rc)"; fi
  pc 'pc_tests <<<"$1"' "$req"; eq "pc_tests: the paths, one a line" "$out" $'tests/a.sh\ntests/b.sh'
  pc 'pc_notes "$1" "$2"' "$plan" "$req"; well=$out; code "pc_notes: 0 when all can be read" 0
  eq "pc_notes: one note a line" "$(grep -c . <<<"$well")" 3
  list none; put_req "$CHANGE"; pc 'pc_notes "$1" "$2"' "${plan/'| T3 | S | - |'/'| T3 | S | T1 |'}" "$(cat "$D/requirements.md")"
  code "pc_notes: 0 with nothing to note" 0; eq "pc_notes: and no output" "$out" ""
  pc 'pc_notes "$1" "$2"' '# Plan' "$req"; code "pc_notes: 1 for a plan with no task" 1
  list ''; put_req "$CHANGE"; pc 'pc_notes "$1" "$2"' "$plan" "$(cat "$D/requirements.md")"; code "pc_notes: 1 for an empty list" 1
  # A tool that fails may stop the check, but never make it say less.
  for t in awk grep sed tr cat jq sort head; do
    pc 't=$3; eval "$t() { return 2; }"; pc_notes "$1" "$2"' "$plan" "$req" "$t"
    # 90 and 127 are this test's own: the library, or the function, isn't there.
    case "$rc" in
      90|127) bad "pc_notes: it can be called when $t fails (exit $rc)" ;;
      0) eq "pc_notes: when $t fails and it exits 0, it prints every note" "$out" "${well:-no notes}" ;;
      *) ok ;;
    esac
  done
}

# ---- Each place in a process of its own ------------------------------------------------------------------------------------------------
all() {
  place "$1"; good; put_req "$FEATURE"; track "$SLUG"
  literal; three_notes
  # How the texts are read doesn't depend on the switch, so the second workspace leaves it out, for time.
  if [[ "$M" != ws-on ]]; then plan_reading; marker; unreadable; fi
  [[ "$M" == ws-off ]] || no_library
  several
  [[ "$M" != web ]] || ship_copy
}
read -ra PLACES <<<"${CC_PLACES:-web ws-off ws-on direct}"
for m in "${PLACES[@]}"; do
  ( pass=0 fail=0; if [[ "$m" == direct ]]; then direct; else all "$m"; fi; printf '%s %s\n' "$pass" "$fail" > "$WORK/$m.sum" ) > "$WORK/$m.out" 2>&1 &
done
wait
for m in "${PLACES[@]}"; do
  cat "$WORK/$m.out"
  if read -r p f 2>/dev/null < "$WORK/$m.sum"; then pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/$m.out"); bad "$m ended before its last case"; fi
done
finish
