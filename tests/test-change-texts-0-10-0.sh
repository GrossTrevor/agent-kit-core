#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-change T5: the spec skill's and the planner's texts keep what a change spec needs, on both mocks' renders.
#   - R1: the marker line, the two sections, and a first task that only writes tests, which pass on the base branch.
#   - R2: that task's goal, every other task's dependency on it, and a pinned row for each listed file.
#   - R22: the skill's description, which every session loads, is no longer than before a change could trigger it.
# The marker and the list's heading are judged by lib/plan-change.sh, so a text can't teach a spelling the notes skip.
# These checks were green from their first run, so each has changed copies that only it may catch.
# Few words are matched, with line breaks joined: later stages change these texts. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW AGENT_ISOLATION SPECS_TRACKED
export LC_ALL=C
# shellcheck source=../lib/plan-change.sh
. "$CORE/lib/plan-change.sh" || exit 2
SPEC="$CORE/skills/spec/SKILL.md"
PLANNER="$CORE/agents/planner.md"

# The description before the change type, for its length (R22).
OLD_DESC='description: Start any new feature or bug fix in a kit-enabled repo by writing a three-file spec (EARS requirements, design, tasks) under {{SPECS_DIR}}/<slug>/ and getting the user'\''s approval before planning.'
TYPE='**Type:** change'
KEEPS='## Stays the same'
LISTS='## Tests this changes'

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
section() {  # section <heading>: its lines on stdin, up to the next `## ` outside a fence
  awk -v want="$1" '/^[ \t]*```/ { fence = !fence } !fence && /^## / { on = ($0 == want); next } on'
}
# The first top-level bullet on stdin that holds any of the change type's three names, so losing one still finds it.
change_bullet() {
  awk -v a="$TYPE" -v b="$KEEPS" -v c="$LISTS" '
    function done_item() { if (!found && (index(item, a) || index(item, b) || index(item, c))) { printf "%s", item; found = 1 }; item = "" }
    /^- / || /^[^ \t]/ { done_item() }
    { item = item $0 "\n" }
    END { done_item() }' | flat
}
paragraph() { awk -v RS= -v want="$1" 'index($0, want) { print; exit }' | flat; }
holds() { grep -qiE -- "$2" <<<"$1"; }

# marker_in, list_in <flat text>: a backticked span there is one that the library reads as the marker, as the heading
marker_in() {
  local s spans
  spans=$(grep -oE '`[^`]+`' <<<"$1") || return 1
  while IFS= read -r s; do if pc_is_change <<<"${s//\`/}"; then return 0; fi; done <<<"$spans"
  return 1
}
list_in() {
  local s spans got
  spans=$(grep -oE '`[^`]+`' <<<"$1") || return 1
  while IFS= read -r s; do
    got=$(pc_tests <<<"${s//\`/}"$'\n\n- `tests/orders.test.sh`: the old total') || continue
    if [[ "$got" == tests/orders.test.sh ]]; then return 0; fi
  done <<<"$spans"
  return 1
}

# judge <spec skill> <planner> <longest description>: sets `miss` to the names of the rules the two texts don't keep
judge() {
  local item para desc rule
  miss=""
  desc=$(awk '/^---$/ { if (++d == 2) exit } /^description:/' <<<"$1")
  if ! holds "$desc" '(^|[^a-z])change([^a-z]|$)'; then miss+="spec-description "; fi
  if [[ -z "$desc" ]] || (( ${#desc} > $3 )); then miss+="spec-size "; fi
  item=$(section '## requirements.md' <<<"$1" | change_bullet)
  if ! holds "$item" 'existing code.*refactor'; then miss+="spec-scope "; fi
  if ! marker_in "$item"; then miss+="spec-marker "; fi
  if [[ "$item" != *"\`$KEEPS\`"* ]]; then miss+="spec-stays "; fi
  if ! list_in "$item"; then miss+="spec-tests "; fi
  if ! holds "$item" '`- ` line.*backticks.*`none`'; then miss+="spec-list-form "; fi
  para=$(section '## tasks.md' <<<"$1" | paragraph 'first task')
  if ! holds "$para" 'change.*first task only writes tests.*pass on the base branch before any code'; then miss+="spec-first-task "; fi

  item=$(change_bullet <<<"$2")
  if ! marker_in "$item"; then miss+="planner-marker "; fi
  if ! holds "$item" 'first task in the task index is a test-writer task'; then miss+="planner-first-task "; fi
  if ! holds "$item" 'goal starts `Behaviour-preserving:`'; then miss+="planner-goal "; fi
  if ! holds "$item" 'pass on the base branch'; then miss+="planner-base "; fi
  if ! holds "$item" 'every other task depends on it'; then miss+="planner-deps "; fi
  rule=$(grep -oiE 'each file in `[^`]+`[^.]* row in [^.]*pinned locked edits' <<<"$item")
  if ! list_in "$rule"; then miss+="planner-pins "; fi
  miss=${miss% }
}

# swap <text> <old> <new>: sets `new_text`, the first <old> replaced wherever its words wrap; 1 when it isn't there
swap() {
  local re="" c i m
  for (( i = 0; i < ${#2}; i++ )); do
    c=${2:i:1}
    case "$c" in ' ') re+='[[:space:]]+' ;; [A-Za-z0-9]) re+=$c ;; *) re+="[$c]" ;; esac
  done
  [[ "$1" =~ $re ]] || return 1
  m=${BASH_REMATCH[0]}
  new_text=${1%%"$m"*}$3${1#*"$m"}
}
caught() {  # caught <rule> <spec|planner> <old> <new>: that copy breaks this rule and no other
  local s=$spec p=$planner n="$m: $2 with '$3' changed to '$4'"
  out="'$3' isn't in the text"
  case "$2" in
    spec) if ! swap "$spec" "$3" "$4"; then bad "$n: the copy differs"; return; fi; s=$new_text ;;
    *) if ! swap "$planner" "$3" "$4"; then bad "$n: the copy differs"; return; fi; p=$new_text ;;
  esac
  judge "$s" "$p" "$max"
  eq "$n fails one check, its own" "$miss" "$1"
}

for m in web workspace; do
  d="$WORK/$m"
  mkdir -p "$d" || exit 2
  printf -- '---\n%s\n---\n' "$OLD_DESC" > "$d/old-source.md"
  for f in "$SPEC:spec" "$PLANNER:planner" "$CORE/agents/test-writer.md:writer" "$d/old-source.md:old"; do
    run env KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" "$CORE/bin/kit-info" render "${f%:*}" "$d/${f##*:}.md"
    code "$m: the ${f##*:} text renders" 0
  done
  spec=$(<"$d/spec.md") planner=$(<"$d/planner.md") old=$(grep '^description:' "$d/old.md")
  max=${#old}

  judge "$spec" "$planner" "$max"
  eq "$m: the two texts keep every rule of R1, R2 and R22" "$miss" ""
  out=$(flat < "$d/writer.md")
  has "$m: the test-writer has a rule for the goal's first word" 'Behaviour-preserving'

  caught spec-marker spec "$TYPE" 'a note'
  caught spec-marker spec "$TYPE" '**Type**: change'
  caught spec-stays spec "$KEEPS" '## Context'
  caught spec-tests spec "$LISTS" '## Context'
  caught spec-tests spec "$LISTS" '## Tests changed'
  caught spec-scope spec 'or a refactor' ''
  caught spec-list-form spec '`none`' 'nothing'
  caught spec-first-task spec 'only writes tests' 'writes code'
  caught spec-first-task spec 'pass on the base branch' 'fail on the base branch'
  caught spec-description spec 'fix or change' 'fix'
  caught spec-size spec 'description: Start' 'description: Always start'

  caught planner-marker planner "$TYPE" 'a note'
  caught planner-marker planner "$TYPE" '**Type**: change'
  caught planner-first-task planner 'the first task in the Task index' 'one task in the Task index'
  caught planner-goal planner 'Behaviour-preserving:' 'Tests:'
  caught planner-base planner 'pass on the base branch' 'fail on the base branch'
  caught planner-deps planner 'Every other task depends on it' 'Other tasks may run beside it'
  caught planner-pins planner 'gets a row in' 'is named in'
  caught planner-pins planner "$LISTS" '## Tests changed'

  # Whole rules gone, as a later edit would more likely drop them.
  judge "$(awk -v RS= -v ORS='\n\n' '!index($0, "only writes tests")' <<<"$spec")" "$planner" "$max"
  eq "$m: spec without its first-task paragraph fails one check, its own" "$miss" spec-first-task
  judge "" "" "$max"
  eq "$m: two empty texts keep no rule" "$(wc -w <<<"$miss" | tr -d ' ')" 14
done

finish
