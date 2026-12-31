#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and stub scripts meant literally
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-ideas T2: `kit-status backlog note` (R1-R7, R19, R20; design.md's exit table), on both mocks.
#   - notes: any entry, any status, every shape of the file's end; the file, `list --json` and `show` after each. The
#     expected file is built from parts, never read back. Shell characters come out as they went in.
#   - refused: each bad call beside an allowed twin: exit 2, a reason, nothing on stdout, the file as it was, no lock.
#   - issue: a kit-issue's note is redacted as `add` redacts, or refused; `export` prints notes, scrubbed.
#   - file: backlog.md unreadable, read-only, a folder, a dead link, missing. tools: the n-th call of cp, head, tail, cat
#     and jq under the lock fails, for each n that the command reaches.
#   - many: eight notes and a set at once. held: another command's lock stays.
#   - worktree (web only: a workspace's specs lie outside any repo, so nothing there is an agent worktree).
#   - words: --help, the two messages that list the verbs, and each message of `add` and `set` for a bad call, against
#     text held here (green before and after).
#   - kills: TERM, INT and HUP, to the process and to its group, at four points: the lock just taken, the lock held
#     (a stub jq), before the write (a stub cp), and while it waits for a lock that this test holds. Each has a twin.
# The property (R2) is in test-backlog-note-prop-0-10-0.sh. A kill in the middle of the copy is a known limit.
# BN_CASES picks cases by name. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED SPECS_TRACKED AGENT_ISOLATION CLAUDE_PROJECT_DIR IDENTIFIER_PATTERNS
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC LC_ALL=C
umask 022
KS="$CORE/bin/kit-status"
DAY=2026-12-31 NOW=2026-12-31T09:00:00Z
JOBS=3
RJQ=$(command -v jq) RCP=$(command -v cp) RSLEEP=$(command -v sleep)
mkdir -p "$WORK/res" "$WORK/c" || exit 2
cd "$WORK" || exit 2

# ---- Cases, a few at a time --------------------------------------------------------------------------------------------
NJ=0
par() {  # par <case> <args...>: one case in a subshell, in its own checkout; its output and totals go to files
  if [[ -n "${BN_CASES:-}" && " $BN_CASES " != *" $1 "* ]]; then return 0; fi
  NJ=$((NJ + 1))
  while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
  {
    trap - EXIT
    pass=0 fail=0 CN=$NJ
    "c_$1" "${@:2}"
    printf '%s %s\n' "$pass" "$fail" > "$WORK/res/$CN.sum"
    [[ -n "${KEEP:-}" ]] || rm -rf "$WORK/c/$CN"
  } > "$WORK/res/$NJ.out" 2>&1 &
}
collect() {
  local n p f
  wait
  for (( n = 1; n <= NJ; n++ )); do
    cat "$WORK/res/$n.out"
    if read -r p f 2>/dev/null < "$WORK/res/$n.sum"; then pass=$((pass + p)) fail=$((fail + f))
    else out=$(tail -n 5 "$WORK/res/$n.out"); bad "case $n ended before its last check"; fi
  done
}

# ---- A checkout and its backlog ----------------------------------------------------------------------------------------
fresh() {  # fresh <mock>: a kit-enabled repo (web) or workspace, with the standard backlog
  M=$1 C="$WORK/c/$CN"
  mkdir -p "$C/stub" || exit 2
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then
    P="$C/webapp" SPECS=docs/specs CONF=.kit/mock.conf; new_git "$P"
    printf '.agent/\n.claude/worktrees/\n' >> "$P/.git/info/exclude"
  else P="$C/root" SPECS=specs CONF=.wskit/kit.conf; new_git "$P/src/pkga"; fi
  mkdir -p "$P/$SPECS" "$P/${CONF%/*}"; printf 'BASE_BRANCH=main\n' > "$P/$CONF"
  BL="$P/$SPECS/backlog.md" LOCK="$P/.agent/status/.lock"
  backlog
}
# The file is PRE, then for each entry BODY (its last line isn't empty) and GAP (empty lines).
backlog() {  # backlog: five entries, ids 1 2 3 5 9, one of each status; B-5 has no text and B-3 is a kit-issue
  PRE=$'# Backlog\n\nWork found but not done.\n\n' NOEOL=0
  ID=(1 2 3 5 9) GAP=($'\n' $'\n\n' $'\n' $'\n' '')
  BODY=()
  BODY[0]=$(entry 1 follow-up open)$'\n\nThe synthetic cache has no limit.\n\nA second paragraph.\n'
  BODY[1]=$(entry 2 idea 'specced synth-slug')$'\n\nA synthetic idea.\n- **Status:** open, a line of the text\n'
  BODY[2]=$(entry 3 kit-issue 'done v0.1.0')$'\n\nA synthetic fault.\n'
  BODY[3]=$(entry 5 limit 'merged into B-2')$'\n'
  BODY[4]=$(entry 9 idea 'dropped: not needed')$'\n\nThe last one.\n'
  write
}
entry() {  # entry <n> <kind> <status>
  printf '### B-%s: Synthetic entry %s\n- **Kind:** %s · **Size:** M · **Target:** v0.%s.0\n' "$1" "$1" "$2" "$1"
  printf -- '- **Status:** %s · **Filed:** 2026-12-01 by lead\n' "$3"
  if [[ "$2" == kit-issue ]]; then printf -- '- **Versions:** core 0.0.1, mock 0.0.1\n'; fi
  printf -- '- **Source:** none\n- **Revisit when:** none\n'
}
model() {
  local i s=$PRE
  for (( i = 0; i < ${#ID[@]}; i++ )); do s+=${BODY[i]}${GAP[i]}; done
  if (( NOEOL )); then s=${s%$'\n'}; fi
  printf '%s' "$s"
}
write() { model > "$BL" || { echo "Bail out! can't write $BL"; exit 2; }; }
noted() {  # noted <index> <who> <text>: the model with that note; the text's empty last lines are $TG
  BODY[$1]+=$'\n'"**Note, $DAY${2:+ by $2}:**"$'\n\n'"$3"$'\n'
  GAP[$1]=$TG${GAP[$1]}; TG=""
  if (( $1 == ${#ID[@]} - 1 )); then NOEOL=0; fi
}
TG=""

ksin() {  # ksin <dir> <args...>: stdout in $so, both in $out, the exit in $rc
  local d=$1; shift
  (cd "$d" && env "${XE[@]}" KIT_ADAPTER="$A" KIT_STATUS_NOW="$NOW" timeout 120 "$KS" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  so=$(cat "$C/so"); out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$d" "$out" "$rc"; fi
  return 0
}
ks() { ksin "$P" "$@"; }
XE=(-u HAWTHORNE_RUN)
stubs() { XE=(PATH="$C/stub:$PATH"); }
nostubs() { XE=(-u HAWTHORNE_RUN); }
is_model() {  # is_model <label>: the file is the model's, byte for byte
  model > "$C/want"
  if cmp -s "$C/want" "$BL"; then ok; else out=$(diff -a "$C/want" "$BL" 2>&1); bad "$1 (< wanted, > got)"; fi
}
unlocked() { if [[ -e "$LOCK" || -L "$LOCK" ]]; then out="left: $LOCK"; bad "$1: no lock is left"; rm -f "$LOCK"; else ok; fi; }
one_line() {  # one_line <label> <id>: R1's success line
  out=$so
  if [[ "$so" != *$'\n'* && " $so " == *[!0-9A-Za-z]"$2"[!0-9]* ]]; then ok; else bad "$1: R1: one line on stdout, which names $2"; fi
}
good() {  # good <label> <index> <who> <text> <args...>: the note is accepted, and everything of R2 holds
  local l="$M: $1" i=$2 who=$3 text=$4 was id; shift 4
  id="B-${ID[i]}"
  ks backlog list --status all --json; was=$so
  ks backlog note "$id" "$@"; code "$l: it is accepted" 0; one_line "$l" "$id"; unlocked "$l"
  noted "$i" "$who" "$text"
  is_model "$l: R2: the note is at the entry's end and nothing else moved"
  ks backlog list --status all --json; eq "$l: R2: list --json is the same" "$so" "$was"
  ks backlog show "$id"; eq "$l: R2: show is the old entry, then the note" "$so"$'\n' "${BODY[i]}"
}
quick() {  # quick <label> <index> <who> <text> <args...>: the twin of a refusal: accepted, and the file is right
  local l="$M: $1, twin" i=$2 who=$3 text=$4; shift 4
  ks backlog note "B-${ID[i]}" "$@"; code "$l: it is accepted" 0
  noted "$i" "$who" "$text"; is_model "$l: the file"
}
refused() {  # refused <label> <pattern of the reason> <args after note...>
  local l="$M: $1" why=$2; shift 2
  ks backlog note "$@"; code "$l: it is refused" 2; has "$l: it says why" "$why"
  eq "$l: no success line" "$so" ""; is_model "$l: the file is as it was"; unlocked "$l"
}

# ---- Accepted notes ----------------------------------------------------------------------------------------------------
c_notes() {
  local i shape s big
  fresh "$1"
  for i in 0 1 2 3 4; do good "R1: entry ${ID[i]}" "$i" triage "Checked entry $i." --text "Checked entry $i." --by triage; done
  good "a second note on one entry" 1 "a second reader" "Still so." --by "a second reader" --text "Still so."
  good "the same note again" 1 "a second reader" "Still so." --by "a second reader" --text "Still so."
  good "no --by" 0 "" "Nobody signed." --text "Nobody signed."
  good "an empty --by is no --by" 0 "" "Nobody signed." --text "Nobody signed." --by ''
  good "an option given twice: the last one counts" 0 two "Second." --text First. --by one --text Second. --by two
  for shape in newline none empty spaces; do
    for i in 0 2 4; do
      backlog
      case $shape in
        newline) ;; none) NOEOL=1 ;; empty) GAP[4]=$'\n\n\n' ;;
        spaces) BODY[0]+=$'   \n' BODY[2]+=$' \n' BODY[4]+=$'  \n' ;;
      esac
      write; good "the file ends with: $shape, entry ${ID[i]}" "$i" triage "A finding." --text "A finding." --by triage
    done
  done
  backlog; BODY[4]=$'### B-9: Synthetic, only a heading\n' NOEOL=1; write
  good "an entry that is only a heading" 4 triage "A finding." --text "A finding." --by triage

  backlog
  s=$'- **Status:** done\n- **Kind:** limit · **Size:** L · **Target:** v9\n\n- **Status:** done v9 · **Filed:** 2020-01-01 by nobody\n- **Source:** x\n#### four\n ### B-2: indented\n### '
  s=${s% }
  for i in 0 3; do good "a text that looks like fields, on entry ${ID[i]}" "$i" triage "$s" --by triage --text "$s"; done
  s=$'`code` "double" \'single\' $(touch pwned) `touch pwned` $HOME ${x} %s %d 100% \\n \\\\ \\\n * ? [a] ~ ! & | ; < >\t.'
  good "shell characters by --text" 1 triage "$s" --by triage --text "$s"
  printf '%s\n' "$s" > "$C/text.md"
  good "shell characters by --text-file" 4 triage "$s" --by triage --text-file "$C/text.md"
  good "shell characters in --by" 2 '$(touch pwned) %s `x` \n' "Said so." --by '$(touch pwned) %s `x` \n' --text "Said so."
  eq "$M: nothing in a text ran" "$(find "$C" "$WORK/home" -name pwned)" ""

  printf 'No newline at its end.' > "$C/text.md"
  good "a text file with no newline at its end" 0 triage "No newline at its end." --by triage --text-file "$C/text.md"
  printf '\n\nFirst.\n\nLast.\n\n\n' > "$C/text.md"; TG=$'\n\n'
  good "a text file with empty lines around the text" 0 triage $'\n\nFirst.\n\nLast.' --by triage --text-file "$C/text.md"
  good "and another note after it" 0 triage "More." --by triage --text "More."
  big=$(awk 'BEGIN { for (i = 0; i < 5000; i++) printf "line %d of a long synthetic finding, 40 bytes\n", i }')
  printf '%s\n' "$big" > "$C/text.md"
  good "a text over the limit on one argument" 0 triage "$big" --by triage --text-file "$C/text.md"
}

# ---- Refusals, each beside an allowed twin -------------------------------------------------------------------------------
c_refused() {
  local id t="A finding."
  fresh "$1"
  for id in B-0 B-01 b-1 1 B- B-1x ' B-1' 'B-1 ' B-1.0 --text; do refused "R3: the id '$id'" "isn't a backlog id" "$id" --text "$t"; done
  refused "R3: an id that isn't there" "B-4 isn't in" B-4 --text "$t"
  refused "R3: an id past the last" "B-91 isn't in" B-91 --text "$t"
  refused "no id" 'note B-<n>'
  refused "an empty id" 'note B-<n>' ''
  quick "the ids" 4 "" "$t" --text "$t"
  refused "R3: no text" 'text' B-1
  refused "R3: no text, with --by" 'text' B-1 --by triage
  refused "R3: an empty --text" 'text' B-1 --text ''
  refused "R3: only spaces" 'text' B-1 --text $' \t \n  '
  printf 'From a file.\n' > "$C/text.md"
  refused "R3: both ways" 'text' B-1 --text "$t" --text-file "$C/text.md"
  quick "one way" 0 "" "From a file." --text-file "$C/text.md"
  : > "$C/empty.md"; printf '  \n\n\t\n' > "$C/spaces.md"; ln -s nowhere "$C/dead.md"; mkdir "$C/folder.md"
  refused "R3: an empty file" 'text' B-1 --text-file "$C/empty.md"
  refused "R3: a file of spaces" 'text' B-1 --text-file "$C/spaces.md"
  refused "R3: a file that isn't there" 'text.*none\.md' B-1 --text-file "$C/none.md"
  refused "R3: a dead link" 'text.*dead\.md' B-1 --text-file "$C/dead.md"
  refused "R3: a folder" 'text.*folder\.md' B-1 --text-file "$C/folder.md"
  ln -s text.md "$C/live.md"
  quick "a link to a file" 0 "" "From a file." --text-file "$C/live.md"
  if (( $(id -u) == 0 )); then echo "# NOT RUN ($M): an unreadable text file, because root reads every file"
  else
    printf 'Not to be read.\n' > "$C/shut.md"; chmod 000 "$C/shut.md"
    refused "R3: a file that can't be read" "text: can't read" B-1 --text-file "$C/shut.md"
  fi
  refused "R3: ### at the start" '###' B-1 --text '### B-77: a heading'
  refused "R3: ### at a later line's start" '###' B-1 --text $'First.\n### a heading\nLast.'
  printf 'First.\n### B-2: a heading' > "$C/split.md"
  refused "R3: ### in a file" '###' B-1 --text-file "$C/split.md"
  quick "### elsewhere" 0 "" $'x ### y\n #### z\n###\n###B-2: x' --text $'x ### y\n #### z\n###\n###B-2: x'
  refused "R3: --by with a newline" 'by' B-1 --text "$t" --by $'lead\n### B-9: x'
  refused "R3: --by with a carriage return" 'by' B-1 --text "$t" --by $'lead\r'
  quick "--by of two words" 0 "the lead" "$t" --text "$t" --by "the lead"
  refused "two faults: both are named (by)" 'by: ' B-1 --text '' --by $'a\nb'
  refused "two faults: both are named (text)" 'text: ' B-1 --text '' --by $'a\nb'
  refused "an option it doesn't have" 'unknown argument: --title' B-1 --text "$t" --title x
  refused "a word too many" 'unknown argument: more' B-1 --text "$t" more
  refused "--text without its value" '--text needs' B-1 --text
  refused "--text-file without its value" '--text-file needs' B-1 --text-file
  refused "--by without its value" '--by needs' B-1 --text "$t" --by
}

# ---- A kit-issue's note, and export ----------------------------------------------------------------------------------------
c_issue() {
  local raw red id12 arn="arn:synthetic:thing/one"
  fresh "$1"
  printf 'BASE_BRANCH=main\nIDENTIFIER_PATTERNS=tkt-[0-9]{4}\n' > "$P/$CONF"
  id12=$(printf '%s%s' 123456 789012)
  raw=$'See tkt-1234 and '"$id12"$'.\n\nAlso '"$arn"' here, and `code`.'
  printf '%s\n' "$raw" > "$C/text.md"
  ks backlog add --kind kit-issue --title 'Synthetic twin of the note' --text-file "$C/text.md"
  code "$M: fixture: add takes the same text" 0
  ks backlog show B-10; red=${so#*$'\n\n'}
  if [[ "$red" == *'[id]'* && "$red" != *"$id12"* && "$red" != *tkt-1234* && "$red" != *"$arn"* ]]; then ok
  else out=$red; bad "$M: fixture: add redacts it"; fi
  write  # without the twin
  good "R4: a kit-issue's note is redacted as add redacts" 2 "tkt-1234" "$red" --by tkt-1234 --text-file "$C/text.md"
  good "R4: by --text too" 2 triage "$red" --by triage --text "$raw"
  good "R4: an idea's note isn't" 1 triage "$raw" --by triage --text "$raw"

  raw='Seen in /home/someone/notes and by one@example.invalid for tkt-1234.'
  good "a note for export" 0 "tkt-1234" "$raw" --by tkt-1234 --text "$raw"
  ks backlog export --status all; code "$M: R7: export" 0
  eq "$M: R7: export has every note" "$(grep -c "Note, $DAY" <<<"$so")" 4
  out=$so; has "$M: R7: with its text" 'Seen in \[path\]'; hasnt "$M: R7: scrubbed" 'tkt-1234|someone|example\.invalid'

  printf 'BASE_BRANCH=main\nIDENTIFIER_PATTERNS=tkt-([0-9]\n' > "$P/$CONF"
  refused "R4: a kit-issue that can't be redacted" 'IDENTIFIER_PATTERNS' B-3 --text "Plain."
  refused "R4: the same from a file" 'IDENTIFIER_PATTERNS' B-3 --text-file "$C/text.md"
  quick "R4: an idea needs no redaction" 1 "" "Plain." --text "Plain."
  printf 'BASE_BRANCH=main\n' > "$P/$CONF"
  quick "R4: a kit-issue once the pattern is right" 2 "" "Plain." --text "Plain."
}

# ---- backlog.md that can't be used, and tools that fail --------------------------------------------------------------------
c_file() {
  local l t="A finding."
  fresh "$1"
  stop() {  # stop <label> <pattern>: refused, whatever the file is
    ks backlog note B-1 --text "$t"; code "$M: R6: $1: it is refused" 2; eq "$M: R6: $1: no success line" "$so" ""
    has "$M: R6: $1: it says why" "$2"; unlocked "$M: R6: $1"
  }
  if (( $(id -u) == 0 )); then echo "# NOT RUN ($M): an unreadable and a read-only backlog.md, because root may do both"
  else
    chmod 000 "$BL"; stop "unreadable" "can't read"; chmod 644 "$BL"; is_model "$M: R6: unreadable: the file is as it was"
    chmod 444 "$BL"; stop "read-only" "can't write"; is_model "$M: R6: read-only: the file is as it was"
    ks backlog list; code "$M: R6: read-only, twin: list still works" 0
    chmod 644 "$BL"
  fi
  quick "R6: once it can be written" 0 "" "$t" --text "$t"
  mv "$BL" "$C/kept.md"
  stop "missing" "B-1 isn't in"
  if [[ -e "$BL" || -L "$BL" ]]; then out=$(ls -la "$BL"); bad "$M: R6: missing: no file is made"; else ok; fi
  mkdir "$BL"; stop "a folder" "can't read"; l=$(find "$BL"); eq "$M: R6: a folder: nothing is put in it" "$l" "$BL"; rmdir "$BL"
  ln -s "$C/nowhere.md" "$BL"; stop "a dead link" "can't read"
  if [[ -L "$BL" && ! -e "$C/nowhere.md" ]]; then ok; else out=$(ls -la "$BL"); bad "$M: R6: a dead link: it stays, and its target isn't made"; fi
  rm "$BL"; ln -s "$C/kept.md" "$BL"
  quick "R6: a link to the file" 0 "" "$t" --text "$t"
  if [[ -L "$BL" ]]; then ok; else bad "$M: R6: a link to the file: it is still a link"; fi
}
c_tools() {  # c_tools <mock>: the n-th call under the lock fails; no step's failure may be passed over
  local t n real calls
  fresh "$1"; stubs
  for t in cp head tail cat jq; do
    real=$(command -v "$t"); [[ "$t" != jq ]] || real=$RJQ
    printf '%s\n' '#!/usr/bin/env bash' "if [[ -e '$LOCK' ]]; then n=0; [[ ! -e '$C/n' ]] || n=\$(< '$C/n'); n=\$((n + 1)); echo \"\$n\" > '$C/n'" \
      "  [[ \$n != \"\$(< '$C/fail-at')\" ]] || { echo '$t: synthetic failure' >&2; exit 1; }; fi" "exec '$real' \"\$@\"" > "$C/stub/$t"
    chmod +x "$C/stub/$t"
    for (( n = 1; n <= 20; n++ )); do
      rm -f "$C/n"; echo "$n" > "$C/fail-at"
      ks backlog note B-2 --text "A finding." --by triage
      calls=0; [[ ! -e "$C/n" ]] || calls=$(< "$C/n")
      if (( calls < n )); then  # it needs no n-th call: the twin, where nothing failed
        code "$M: R6: $t, no call fails: it is accepted" 0; noted 1 triage "A finding."
        is_model "$M: R6: $t, no call fails: the file"; unlocked "$M: R6: $t, no call fails"; break
      fi
      code "$M: R6: $t fails at call $n: it is refused" 2; eq "$M: R6: $t fails at call $n: no success line" "$so" ""
      is_model "$M: R6: $t fails at call $n: the file is as it was"; unlocked "$M: R6: $t fails at call $n"
      write
    done
    if (( n <= 20 )); then ok; else bad "$M: R6: $t: fixture, the calls end"; fi
    if [[ "$t" == cp || "$t" == jq ]]; then
      if (( n > 1 )); then ok; else bad "$M: R6: $t: fixture, it is called under the lock"; fi
    fi
    rm -f "$C/stub/$t"
  done
}

# ---- Two at once, and a lock that is held --------------------------------------------------------------------------------
c_many() {
  local i n=0 pids=() rcs="" s
  fresh "$1"
  for (( i = 1; i <= 8; i++ )); do
    (cd "$P" && exec env KIT_ADAPTER="$A" KIT_STATUS_NOW="$NOW" "$KS" backlog note B-2 --by "writer$i" --text "finding $i of eight") > "$C/m$i" 2>&1 &
    pids+=($!)
  done
  (cd "$P" && exec env KIT_ADAPTER="$A" KIT_STATUS_NOW="$NOW" "$KS" backlog set B-2 target v0.77.0) > "$C/m9" 2>&1 &
  pids+=($!)
  for i in "${pids[@]}"; do wait "$i"; rcs+="$? "; done
  out=$(cat "$C"/m?); eq "$M: R5: eight notes and a set at once all succeed" "$rcs" '0 0 0 0 0 0 0 0 0 '
  s=$(< "$BL")
  for (( i = 1; i <= 8; i++ )); do
    if [[ "$s" == *$'\n\n'"**Note, $DAY by writer$i:**"$'\n\n'"finding $i of eight"$'\n'* ]]; then n=$((n + 1)); fi
  done
  out=$s; eq "$M: R5: each of the eight notes is there, whole" "$n $(grep -c 'finding . of eight' "$BL")" '8 8'
  ks backlog list --status all --json
  eq "$M: R5: the set is there too" "$(jq -r '.[1].target' <<<"$so")" v0.77.0
  eq "$M: R5: and the entries are the same" "$(jq -c 'map(.num)' <<<"$so")" '[1,2,3,5,9]'
  unlocked "$M: R5: eight notes and a set at once"
}
c_held() {
  fresh "$1"
  mkdir -p "${LOCK%/*}"; echo 'someone else' > "$LOCK"
  ks backlog note B-1 --text "A finding."
  code "$M: R5: another command holds the lock: it is refused" 2; eq "$M: R5: held: no success line" "$so" ""
  has "$M: R5: held: it says why" 'another kit-status holds'
  eq "$M: R5: held: that lock stays" "$(cat "$LOCK" 2>&1)" 'someone else'
  is_model "$M: R5: held: the file is as it was"
  rm -f "$LOCK"; quick "R5: the lock is free" 0 "" "A finding." --text "A finding."
}

# ---- An agent worktree -------------------------------------------------------------------------------------------------
c_worktree() {
  local wt v
  fresh web; wt="$C/wt"
  git -C "$P" worktree add -q -b agent-wt "$wt" main || { bad "fixture: a linked worktree"; return; }
  mkdir -p "$wt/$SPECS"; cp "$BL" "$wt/$SPECS/backlog.md"
  for v in 'note B-1 --text x' 'note B-3 --text x' 'note B-1 --text x --by lead'; do
    # shellcheck disable=SC2086  # $v is a list of plain words
    ksin "$wt" backlog $v; code "R5: $v in a worktree: it is refused" 2
    eq "R5: $v in a worktree: no success line" "$so" ""
    has "R5: $v in a worktree: list the note in the final message" '[Ll]ist the note in your final message'
    is_model "R5: $v in a worktree: the main checkout's file is as it was"
    if cmp -s "$C/want" "$wt/$SPECS/backlog.md"; then ok; else bad "R5: $v in a worktree: its own copy is as it was"; fi
    unlocked "R5: $v in a worktree"
  done
  v='kit-status: this is an agent worktree: the backlog is written from the main checkout. List the entry in your final message (kind, size, title, text); the lead files it with kit-status backlog add.'
  ksin "$wt" backlog add --kind idea --title x --text x; eq "R20: add's words in a worktree" "$rc $out" "2 $v"
  ksin "$wt" backlog set B-1 open; eq "R20: set's words in a worktree" "$rc $out" "2 $v"
  quick "R5: from the main checkout" 0 "" x --text x
}

# ---- The words of --help, add and set ------------------------------------------------------------------------------------
c_words() {
  local t121 bad_line=$'kit-status: not added:'
  fresh "$1"
  msg() {  # msg <wanted output> <args...>: exit 2, and every byte of the message
    local w=$1; shift
    ks backlog "$@"; out=$(grep -v '^cat: ' <<<"$out"); eq "$M: R20: backlog ${*@Q}" "$rc $out" "2 $w"
  }
  ks --help; code "$M: R20: --help" 0; eq "$M: R20: --help keeps its 45 lines" "$(wc -l <<<"$so")" 45
  has "$M: --help names note and its options" 'note B-<n> .*--text .*--text-file .*--by'
  has "$M: --help still names show" 'kit-status backlog show B-<n>'
  ks backlog; code "$M: backlog alone" 2; has "$M: backlog alone names note" '\bnote\b'
  ks backlog frobnicate; code "$M: an unknown verb" 2; has "$M: an unknown verb: note is in the list" '\bnote\b'

  msg "$bad_line
  - kind: '' isn't one of: follow-up, idea, kit-issue, limit
  - title: needed (one line, at most 120 characters)
  - text: needed (--text <text> or --text-file <f>)" add
  msg "$bad_line
  - kind: 'bug' isn't one of: follow-up, idea, kit-issue, limit
  - size: 'XL' isn't one of: S, M, L, ?
  - title: must be one line
  - source: needed, on one line (none when there isn't one)
  - target: needed, on one line (none when there isn't one)
  - revisit: needed, on one line (none when there isn't one)
  - by: must be one line
  - text: give --text or --text-file, not both" \
    add --kind bug --size XL --title $'a\nb' --source '' --target $'a\nb' --revisit ' ' --by $'a\nb' --text x --text-file "$BL"
  t121=$(printf 'x%.0s' {1..121})
  msg "$bad_line
  - title: 121 characters; at most 120
  - by: can't hold ' · **' (it separates the fields of a line)
  - text: a line starts with '### ', which would split the entry; indent it or reword it" \
    add --kind idea --title "$t121" --by 'a · **b' --text $'x\n### y'
  msg "$bad_line"$'\n  - text: is empty' add --kind idea --title x --text ' '
  msg "$bad_line"$'\n'"  - text: no such file: $C/none.md" add --kind idea --title x --text-file "$C/none.md"
  msg "$bad_line"$'\n'"  - text: no such file: $C/stub" add --kind idea --title x --text-file "$C/stub"
  if (( $(id -u) != 0 )); then
    echo x > "$C/shut.md"; chmod 000 "$C/shut.md"
    msg "$bad_line"$'\n'"  - text: can't read $C/shut.md"$'\n  - text: is empty' add --kind idea --title x --text-file "$C/shut.md"
  fi
  msg "kit-status: unknown argument: --frob (see kit-status --help)" add --frob
  msg "kit-status: --text needs a value" add --text
  msg "kit-status: title: B-1 already has this title and isn't dropped. Set it dropped first, or reword the new one." \
    add --kind idea --title 'Synthetic entry 1' --text x
  printf 'BASE_BRANCH=main\nIDENTIFIER_PATTERNS=tkt-([0-9]\n' > "$P/$CONF"
  msg "kit-status: not added: the kit-issue couldn't be redacted, so nothing was written. Check IDENTIFIER_PATTERNS in $CONF." \
    add --kind kit-issue --title x --text x
  printf 'BASE_BRANCH=main\n' > "$P/$CONF"
  msg "kit-status: usage: kit-status backlog set B-<n> open|specced <slug>|done <where>|merged B-<m>|dropped --reason <text>|target <milestone>" set
  msg "kit-status: 'b-1' isn't a backlog id (B-<n>)" set b-1 open
  msg "kit-status: backlog set B-1 needs a status: open, specced <slug>, done <where>, merged B-<m>, dropped --reason <text>, or target <milestone>" set B-1
  msg "kit-status: 'pondering' isn't a status (open, specced <slug>, done <where>, merged B-<m>, dropped --reason <text>) or target" set B-1 pondering
  msg "kit-status: B-4 isn't in $SPECS/backlog.md" set B-4 open
  msg "kit-status: B-1 can't be merged into itself" set B-1 merged B-1
  msg "kit-status: merged: B-4 isn't in $SPECS/backlog.md" set B-1 merged B-4
  msg "kit-status: reason: backlog set B-1 dropped needs one (--reason <text> or --reason-file <f>)" set B-1 dropped
  msg "kit-status: not set: reason: can't hold ' · **' (it separates the fields of a line). Nothing was written." set B-1 dropped --reason 'a · **b'
  is_model "$M: R20: none of these wrote anything"; unlocked "$M: R20: the refusals"
  ks backlog add --kind idea --title 'Synthetic new' --text x; eq "$M: R20: add's success line" "$rc $out" "0 B-10 added to $SPECS/backlog.md"
  ks backlog set B-10 open; eq "$M: R20: set's success line" "$rc $out" "0 B-10 set in $SPECS/backlog.md"
}

# ---- Kills ---------------------------------------------------------------------------------------------------------------
launch() {  # launch <command...>: in its own process group, $LP, with the stubs first on PATH
  # A background job of a script ignores INT, and so would all it starts: env puts the signals back
  rm -f "$C/hit"
  (cd "$P" && exec setsid env --default-signal=TERM,INT,HUP PATH="$C/stub:$PATH" KIT_ADAPTER="$A" KIT_STATUS_NOW="$NOW" "$@") \
    > "$C/so" 2> "$C/se" </dev/null &
  LP=$!
}
NOTE=(backlog note B-2 --by triage --text $'A finding.\n\nIts second part.')
living() { ps -A -o pgid= -o stat= | awk -v g="$LP" '$1 == g && $2 !~ /^Z/ { n++ } END { print n + 0 }'; }
gone() {  # gone <label>: within 30 s nothing of the command is left running
  local i
  for (( i = 0; i < 300; i++ )); do if [[ "$(living)" == 0 ]]; then ok; return 0; fi; sleep 0.1; done
  out=$(ps -A -o pgid= -o pid= -o args= | awk -v g="$LP" '$1 == g'); bad "$1: nothing of it is left running"
  kill -KILL -- "-$LP" 2>/dev/null
}
hit() {  # hit <label>: the stub was reached
  local i
  for (( i = 0; i < 600; i++ )); do if [[ -e "$C/hit" ]]; then ok; return 0; fi; sleep 0.05; done
  out=$(cat "$C/so" "$C/se"); bad "$1: fixture, the stub was never reached"; kill -KILL -- "-$LP" 2>/dev/null; return 1
}
send() {  # send <signal> <group|process>
  if [[ "$2" == group ]]; then kill -s "$1" -- "-$LP" 2>/dev/null; else kill -s "$1" "$LP" 2>/dev/null; fi
}
# A stub must die by the signal itself, or the bash that waits for it takes an INT as handled. After a kill of the process
# alone, bash waits for the stub, so the stub ends by itself.
stub_wait() {  # stub_wait <tool> <real tool> <condition> <twentieths of a second>: its first call that meets the condition waits
  printf '%s\n' '#!/usr/bin/env bash' "if $3 && [[ ! -e '$C/hit' ]]; then" \
    '  for s in TERM INT HUP; do trap "trap - $s; kill -s $s \$\$" "$s"; done' "  : > '$C/hit'" \
    "  for (( i = 0; i < $4; i++ )); do '$RSLEEP' 0.05; done" '  trap - TERM INT HUP' 'fi' "exec '$2' \"\$@\"" > "$C/stub/$1"
  chmod +x "$C/stub/$1"
}
kill_files() {  # the file with no note, with one and with two
  backlog; model > "$C/f0"
  noted 1 triage $'A finding.\n\nIts second part.'; model > "$C/f1"
  noted 1 triage $'A finding.\n\nIts second part.'; model > "$C/f2"
}
after() {  # after <label> <group|process>: what holds once the killed command is gone
  local i next
  wait "$LP" 2>/dev/null; gone "$1"
  for (( i = 0; i < 300; i++ )); do [[ -e "$LOCK" ]] || break; [[ "$(living)" != 0 ]] || break; sleep 0.1; done
  unlocked "$1"
  if [[ "$2" == group ]]; then eq "$1: no success line" "$(cat "$C/so")" ""; fi
  if cmp -s "$C/f0" "$BL"; then ok; next=$C/f1
  elif cmp -s "$C/f1" "$BL"; then ok; next=$C/f2
  else out=$(diff -a "$C/f0" "$BL" 2>&1); bad "$1: the file is the old one, or has the whole note"; return; fi
  nostubs; ks "${NOTE[@]}"; code "$1: the next note works" 0
  if cmp -s "$next" "$BL"; then ok; else out=$(diff -a "$next" "$BL" 2>&1); bad "$1: and is in the file"; fi
  unlocked "$1, the next note"
}
c_taken() {  # c_taken <signal> <group|process>: point 1, the lock just taken, 20 times
  local n=0 late=0 end l
  fresh web; kill_files
  # Without this wait the command could be over before a busy machine lets this test send its signal
  stub_wait jq "$RJQ" "[[ -e '$LOCK' ]]" 10
  while (( n < 20 && late < 20 )); do
    l="R6: $1 to the $2, the lock just taken"
    cp "$C/f0" "$BL"; launch "$KS" "${NOTE[@]}"
    end=$((SECONDS + 30))
    while [[ ! -e "$LOCK" ]] && (( SECONDS < end )); do :; done
    if [[ ! -e "$LOCK" ]]; then
      wait "$LP" 2>/dev/null; out=$(cat "$C/so" "$C/se"); bad "$l: fixture, the lock was never there"; return
    fi
    if ! send "$1" "$2" || [[ -s "$C/so" ]]; then  # too late, so it says nothing about a kill
      late=$((late + 1)); wait "$LP" 2>/dev/null; continue
    fi
    n=$((n + 1)); after "$l, $n" "$2"
  done
  eq "$l: fixture, 20 signals came in time" "$n" 20
}
c_kill() {  # c_kill <mock> <jq|cp>: point 2, the lock held, and point 3, before the write
  local sig how n i l
  fresh "$1"; kill_files
  if [[ "$2" == jq ]]; then stub_wait jq "$RJQ" "[[ -e '$LOCK' ]]" 20
  else stub_wait cp "$RCP" "[[ \"\${!#}\" == '$BL' ]]" 20; fi
  for how in group process; do
    for sig in TERM INT HUP; do
      n=2; [[ "$sig $how" != "HUP group" ]] || n=10
      for (( i = 1; i <= n; i++ )); do
        l="$M: R6: $sig to the $how, in $2, $i"
        cp "$C/f0" "$BL"; launch "$KS" "${NOTE[@]}"; hit "$l" || return
        if [[ -e "$LOCK" ]]; then ok; else out=$(ls -la "$P/.agent/status" 2>&1); bad "$l: fixture, the lock is held"; fi
        if [[ "$(living)" != 0 ]]; then ok; else bad "$l: fixture, the group can be seen"; fi
        send "$sig" "$how"; after "$l" "$how"
      done
    done
  done
  l="$M: R6: held up in $2 and not killed"
  cp "$C/f0" "$BL"; launch "$KS" "${NOTE[@]}"; hit "$l" || return
  wait "$LP"; rc=$?; out=$(cat "$C/so" "$C/se"); so=$(cat "$C/so")
  code "$l: it finishes" 0; one_line "$l" B-2; unlocked "$l"
  if cmp -s "$C/f1" "$BL"; then ok; else out=$(diff -a "$C/f1" "$BL" 2>&1); bad "$l: the note is there"; fi
}
c_wait() {  # c_wait <mock>: point 4, killed while it waits for a lock that this test holds
  local sig how l
  fresh "$1"; kill_files; mkdir -p "${LOCK%/*}"
  printf '%s\n' '#!/usr/bin/env bash' ": > '$C/hit'" "exec '$RSLEEP' \"\$@\"" > "$C/stub/sleep"; chmod +x "$C/stub/sleep"
  for how in group process; do
    for sig in TERM INT HUP; do
      l="$M: R6: $sig to the $how while it waits"
      cp "$C/f0" "$BL"; echo 'someone else' > "$LOCK"; launch "$KS" "${NOTE[@]}"; hit "$l" || return
      send "$sig" "$how"; wait "$LP" 2>/dev/null; rc=$?; gone "$l"
      if (( rc > 128 )); then ok; else out=$(cat "$C/so" "$C/se"); bad "$l: it ends by the signal (exit $rc)"; fi
      eq "$l: someone else's lock stays" "$(cat "$LOCK" 2>&1)" 'someone else'; rm -f "$LOCK"
      after "$l" group
    done
  done
  l="$M: R6: it waits and isn't killed"
  cp "$C/f0" "$BL"; echo 'someone else' > "$LOCK"; launch "$KS" "${NOTE[@]}"; hit "$l" || return
  rm -f "$LOCK"; wait "$LP"; rc=$?; out=$(cat "$C/so" "$C/se"); code "$l: it gets the lock" 0; unlocked "$l"
  if cmp -s "$C/f1" "$BL"; then ok; else out=$(diff -a "$C/f1" "$BL" 2>&1); bad "$l: the note is there"; fi
}
c_caller() {  # c_caller <mock>: an INT to the group stops the script that called it too, as it does for any command
  local l="$1: R6: INT to the group"
  fresh "$1"; kill_files; stub_wait jq "$RJQ" "[[ -e '$LOCK' ]]" 20
  cp "$C/f0" "$BL"; launch bash -c '"$@"; echo "went on, exit $?"' _ "$KS" "${NOTE[@]}"; hit "$l" || return
  send INT group; wait "$LP" 2>/dev/null; gone "$l"
  eq "$l: the script that called it stops" "$(cat "$C/so")" ""; unlocked "$l"
  cp "$C/f0" "$BL"; launch bash -c '"$@"; echo "went on, exit $?"' _ "$KS" "${NOTE[@]}"; hit "$l, twin" || return
  wait "$LP"; out=$(cat "$C/so"); has "$l, twin: with no signal it goes on" '^went on, exit 0$'
}

for m in web workspace; do
  for c in held notes refused issue file tools many words; do par "$c" "$m"; done
  for c in jq cp; do par kill "$m" "$c"; done
  par wait "$m"; par caller "$m"
done
par worktree
for s in TERM INT HUP; do par taken "$s" group; par taken "$s" process; done
collect

finish
