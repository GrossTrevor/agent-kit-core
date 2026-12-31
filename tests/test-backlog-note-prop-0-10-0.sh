#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and dollar signs
# core-0-10-0-ideas T2, R2 [PROPERTY]: for any backlog and any accepted note, every other byte of the file stays, every
# field that `backlog list --json` prints stays for every entry, and `backlog show` prints the old entry, then the note.
#
# The model. The test never reads its expectation out of kit-status or out of the file: it builds the backlog from
# parts it keeps, so it knows each entry's last line that isn't empty without looking for it.
#   file    = PRE, then for each entry BODY[i] and GAP[i]. BODY ends with a line that isn't empty (a line of spaces is
#             one), GAP is 0 to 3 empty lines. The file may have no newline at its end when the last GAP is empty.
#   note    = an empty line, `**Note, <day> by <who>:**` (no ` by <who>` without --by), an empty line, the text.
#   after a note on entry i: BODY[i] = BODY[i] + note, and empty lines at the text's end go to the front of GAP[i].
# After each note the file is compared with the model byte for byte, `list --status all --json` with what it was before
# the first note, and `show` with BODY[i]. The notes on one backlog follow each other, so a note also meets notes.
# Generated: 1 to 6 entries, ids with gaps and out of order, every kind and status, entries with no text, with only a
# heading or with a field line missing, a preamble with near-headings; texts with lines that look like fields, headings
# or notes, empty lines at the start, inside and at the end, lines of spaces, a carriage return, quotes, `$( )`,
# backslashes, `%s` and bytes above 127, given by --text or --text-file, with and without a newline at the end.
# Left out, because the spec doesn't settle the answer: an id twice in a file, ids with a leading zero, a NUL byte, text
# that isn't UTF-8, a line of nothing but a carriage return, a --text that ends in a newline, ` · **` in --by, and
# (it has its own cases in test-backlog-note-0-10-0.sh) text that redaction changes.
#
# A failure prints the seed and stops that mock. NOTE_SEED=<n> replays another seed, NOTE_COUNT=<n> sets the notes a
# mock gets. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-31T09:00:00Z
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW CORE_HOME IDENTIFIER_PATTERNS AGENT_ISOLATION SPECS_TRACKED GIT_DIR GIT_WORK_TREE
KS="$CORE/bin/kit-status"
DAY=2026-12-31
SEED=${NOTE_SEED:-81031} COUNT=${NOTE_COUNT:-60}
[[ "$SEED" =~ ^[0-9]{1,9}$ && "$COUNT" =~ ^[1-9][0-9]{0,5}$ ]] || { echo "Bail out! NOTE_SEED and NOTE_COUNT are whole numbers" >&2; exit 2; }
M="" ROOT="" BL="" PRE="" NOEOL=0 DESC="" LINE="" STATUS=""
declare -a ID=() BODY=() GAP=() ARGS=()

setup() {  # setup <mock>: a kit-enabled repo (web) or workspace (workspace)
  M=$1 ROOT="$WORK/$1"
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit" "$ROOT/docs/specs"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
         BL="$ROOT/docs/specs/backlog.md" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src" "$ROOT/specs"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; BL="$ROOT/specs/backlog.md" ;;
  esac
}
ks() {
  out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}

# ---- Generators: every RANDOM draw is made in this shell, never in $( ), so a seed replays exactly -----------------------
WORDS=(alpha beta synthetic widget queue '`code`' '#tag' '###' 'x ### y' '**bold**' '\back' '\n' '$dollar' '$(touch pwned)' '%pct'
  '%s' "it's" '"quoted"' '<angle>' '&' '|pipe|' '~' '*' '·' 'é' '日本' '![x](y)' '-')
words() {  # words <n>: n of them in LINE
  local i; LINE=""
  for (( i = 0; i < $1; i++ )); do LINE+="${LINE:+ }${WORDS[RANDOM % ${#WORDS[@]}]}"; done
}
line() {  # line: in LINE, a line that isn't empty and doesn't start with `### `
  words $(( RANDOM % 5 + 1 ))
  case $(( RANDOM % 16 )) in
    0) LINE="- **Status:** done v9 · **Filed:** 2020-01-01 by nobody" ;;
    1) LINE="- **Kind:** limit · **Size:** L · **Target:** v9.9.9" ;;
    2) LINE="- **Source:** $LINE" ;;
    3) LINE="- **Revisit when:** $LINE" ;;
    4) LINE="**Note, 2020-01-01 by nobody:**" ;;
    5) LINE=" ### B-1: an indented heading" ;;
    6) LINE="#### $LINE" ;;
    7) LINE="###B-2: no space" ;;
    8) LINE="   " ;;
    9) LINE="$LINE  " ;;
    10) LINE="$LINE"$'\r' ;;
    11) LINE=$'\t'"$LINE" ;;
    12) LINE="## $LINE" ;;
    *) LINE="text $LINE" ;;
  esac
  if [[ "$LINE" == '### '* ]]; then LINE="x $LINE"; fi  # a text with such a line is refused (R3), so it's no accepted note
}
text_lines() {  # text_lines <n>: n lines in TL, empty ones among them, the last one not empty, and one with a word
  local i n=$1; TL=""
  for (( i = 1; i < n; i++ )); do
    if (( RANDOM % 5 == 0 )); then LINE=""; else line; fi
    TL+="$LINE"$'\n'
  done
  if (( RANDOM % 6 == 0 )); then TL+=$'a word\n   \n'; else words 2; TL+="end $LINE"$'\n'; fi
}
empties() { local i; EM=""; for (( i = 0; i < $1; i++ )); do EM+=$'\n'; done; }  # empties <n>: n empty lines in EM
status() {
  case $(( RANDOM % 6 )) in
    0|1) STATUS=open ;; 2) STATUS="specced synth-slug" ;; 3) STATUS="done v0.1.0" ;; 4) STATUS="merged into B-1" ;;
    5) words 2; STATUS="dropped: no longer needed, $LINE" ;;
  esac
}
backlog() {  # a new backlog in PRE, ID, BODY, GAP and NOEOL, written to the file
  local n=$(( RANDOM % 6 + 1 )) i j t num=0 kinds=(follow-up idea kit-issue limit) sizes=(S M L '?') kind fields
  ID=() BODY=() GAP=() NOEOL=0
  case $(( RANDOM % 4 )) in
    0) PRE="" ;;
    1) PRE=$'# Backlog\n\n### Not an entry\n### B-x: nor this\n- **Status:** open · **Filed:** 2020-01-01\n' ;;
    *) PRE=$'# Backlog\n\nWork found but not done.\n\n' ;;
  esac
  for (( i = 0; i < n; i++ )); do num=$(( num + 1 + (RANDOM % 3) * (RANDOM % 7) )); ID+=("$num"); done
  if (( RANDOM % 3 == 0 )); then
    for (( i = n - 1; i > 0; i-- )); do j=$(( RANDOM % (i + 1) )); t=${ID[i]}; ID[i]=${ID[j]}; ID[j]=$t; done
  fi
  for (( i = 0; i < n; i++ )); do
    words 3; BODY[i]="### B-${ID[i]}: Synthetic $LINE"$'\n'
    kind=${kinds[RANDOM % 4]}; status
    fields="- **Kind:** $kind · **Size:** ${sizes[RANDOM % 4]} · **Target:** v0.$(( RANDOM % 9 )).0"$'\n'
    fields+="- **Status:** $STATUS · **Filed:** 2026-12-0$(( RANDOM % 9 + 1 ))"
    if (( RANDOM % 2 )); then fields+=" by lead"; fi
    fields+=$'\n'
    if [[ "$kind" == kit-issue ]]; then fields+=$'- **Versions:** core 0.0.1, mock 0.0.1\n'; fi
    fields+=$'- **Source:** none\n- **Revisit when:** none\n'
    case $(( RANDOM % 10 )) in
      0) ;;                                                      # only the heading
      1|2) BODY[i]+=$fields ;;                                   # no text
      3) text_lines 2; BODY[i]+="${fields#*$'\n'}"$'\n'"$TL" ;;  # no kind line
      4) text_lines 3; BODY[i]+="$fields$TL" ;;                  # no empty line before the text
      *) text_lines $(( RANDOM % 7 + 1 )); BODY[i]+="$fields"$'\n'"$TL" ;;
    esac
    empties $(( RANDOM % 4 )); GAP[i]=$EM
  done
  if [[ -z "${GAP[n - 1]}" ]] && (( RANDOM % 2 )); then NOEOL=1; fi
  model > "$BL" || { echo "Bail out! can't write $BL" >&2; exit 2; }
}
model() {  # the file as the model has it
  local i s=$PRE
  for (( i = 0; i < ${#ID[@]}; i++ )); do s+=${BODY[i]}${GAP[i]}; done
  if (( NOEOL )); then s=${s%$'\n'}; fi
  printf '%s' "$s"
}
note() {  # note: a note for a random entry in ARGS, and the model moved on; $E is the entry
  local text by="" lead tail
  E=$(( RANDOM % ${#ID[@]} ))
  empties $(( RANDOM % 4 == 0 ? RANDOM % 3 : 0 )); lead=$EM
  empties $(( RANDOM % 3 == 0 ? RANDOM % 3 : 0 )); tail=$EM
  text_lines $(( RANDOM % 6 + 1 )); text=$lead$TL
  ARGS=(backlog note "B-${ID[E]}")
  case $(( RANDOM % 4 )) in 0) ;; 1) by=triage ;; 2) by="a second reader" ;; 3) words 2; by="it's $LINE" ;; esac
  if [[ -n "$by" ]]; then ARGS+=(--by "$by"); fi
  if [[ -z "$tail" ]] && (( RANDOM % 2 )); then ARGS+=(--text "${text%$'\n'}")
  else
    if [[ -z "$tail" ]] && (( RANDOM % 3 == 0 )); then printf '%s' "${text%$'\n'}" > "$WORK/text.md"
    else printf '%s' "$text$tail" > "$WORK/text.md"; fi
    ARGS+=(--text-file "$WORK/text.md")
  fi
  DESC="B-${ID[E]}, entry $(( E + 1 )) of ${#ID[@]}: $(printf '%q ' "${ARGS[@]}")"
  BODY[E]+=$'\n'"**Note, $DAY${by:+ by $by}:**"$'\n\n'"$text"
  GAP[E]=$tail${GAP[E]}
  if (( E == ${#ID[@]} - 1 )); then NOEOL=0; fi
}

checks() {  # checks <n>: after note n, the model holds
  local want="$WORK/want.md" shown="$WORK/shown.md" src
  if [[ "$rc" != 0 ]]; then bad "$M: note $1: a good note exits 0 (exit $rc)"; return; fi
  if [[ "$(grep -c '' <<<"$out")" != 1 || "$out" != *"B-${ID[E]} "* ]]; then bad "$M: note $1: R1: one line, naming the entry"; return; fi
  model > "$want"
  if ! cmp -s "$want" "$BL"; then
    out=$(diff -a "$want" "$BL" 2>&1); bad "$M: note $1: R2: the file is the old one with the note after the entry's last line (< wanted, > got)"; return
  fi
  ks backlog list --status all --json
  if [[ "$rc" != 0 || "$out" != "$JSON" ]]; then out="was: $JSON"$'\n'"now: $out"; bad "$M: note $1: R2: list --json is the same"; return; fi
  printf '%s' "${BODY[E]}" > "$want"
  (cd "$ROOT" && "$KS" backlog show "B-${ID[E]}") > "$shown" 2>&1; src=$?
  if [[ "$src" != 0 ]] || ! cmp -s "$want" "$shown"; then
    out=$(diff -a "$want" "$shown" 2>&1); bad "$M: note $1: R2: show is the old entry, then the note (< wanted, > got; exit $src)"; return
  fi
  ok
}
props() {  # props <mock> <seed offset>
  local n=0 k f0
  setup "$1"; RANDOM=$(( SEED + $2 ))
  while (( n < COUNT )); do
    backlog
    ks backlog list --status all --json; JSON=$out
    # The generator's own check: kit-status sees the entries the model has
    if [[ "$rc" != 0 ]] || [[ "$(jq -c 'map(.num)' <<<"$JSON" 2>&1)" != "[$(IFS=,; printf '%s' "${ID[*]}")]" ]]; then
      bad "$M: fixture: list has the model's entries"; printf '# seed %s, before note %d\n' "$SEED" "$((n + 1))"; return
    fi
    for (( k = RANDOM % 3 + 1; k > 0 && n < COUNT; k-- )); do
      n=$((n + 1)) f0=$fail
      note; ks "${ARGS[@]}"; checks "$n"
      if (( fail > f0 )); then
        printf '# property failed: seed %s, mock %s, note %d, on %s\n# Replay: NOTE_SEED=%s NOTE_COUNT=%s bash tests/test-backlog-note-prop-0-10-0.sh\n' \
          "$SEED" "$M" "$n" "$DESC" "$SEED" "$COUNT"
        return
      fi
    done
  done
}
E=0 TL="" EM="" JSON=""
props web 0
props workspace 1
eq "nothing in a note ran" "$(find "$WORK" -name pwned)" ""

finish
