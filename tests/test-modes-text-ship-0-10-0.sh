#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-modes T3 (R10 to R13): the ship skill's front door says what `kit-status route attended` does.
#   - Its list handles each step that mode can print, and no other.
#   - Its route command, taken from the rendered text, runs in a scratch place and says `new` for a name with no spec.
#   - The ask stays off the command line, a new name may be a typing mistake, and the lead stops for the approval.
# It reads skills/ship/SKILL.md only, so reverting that text's commit needs only this file deleted.
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset CORE_HOME BRANCH_PREFIX WORKSPACE_MODE WORKSPACE_REPOS SPECS_TRACKED
export LC_ALL=C
SRC="$CORE/skills/ship/SKILL.md"
STEPS='done new plan refused spec work working yours'
OTHER_MODE='prep resume start'  # `route` prints these for hawthorne only

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
words() { tr ' ' '\n' | sed '/^$/d' | sort -u | tr '\n' ' ' | sed 's/ $//'; }
# From the front door's paragraph to the next one that opens with a bold name
door() { awk '/^\*\*/ { on = (index($0, "**Front door") == 1) } on'; }
# The steps a list on stdin handles: the backticked words that stand right before a colon
handled() { grep -E '^- ' | grep -oE '(`[a-z]+`(,| and|, and)? ?)+:' | grep -oE '[a-z]+`' | tr -d '`' | words; }
code_steps() {
  awk '/^_rt_spec\(\)/ { on = 1 } on; /^}/ { on = 0 }' "$CORE/lib/status/route.sh" \
    | grep -oE "(_rt_emit \"[$]slug\" \"[$]mode\" |[ (]step=)'?[a-z]+" | grep -oE '[a-z]+$' | words
}
place() {  # place <mock> <dir>: an enabled repo or workspace with no specs
  if [[ "$1" == web ]]; then
    new_git "$2"; mkdir -p "$2/.kit"; printf 'BASE_BRANCH=main\n' > "$2/.kit/mock.conf"
  else
    mkdir -p "$2/.wskit"; printf 'BASE_BRANCH=main\n' > "$2/.wskit/kit.conf"; new_git "$2/src/pkga"
  fi
}

eq "the steps this test knows are the ones the code prints for a spec" "$(code_steps)" "$(words <<<"$STEPS $OTHER_MODE")"

for m in web workspace; do
  a="$CORE/tests/mocks/$m/kit/adapter.conf"
  run env KIT_ADAPTER="$a" "$CORE/bin/kit-info" render "$SRC" "$WORK/$m.md"
  code "$m: the skill renders" 0
  front=$(door < "$WORK/$m.md")
  eq "$m: the front door handles each step of the mode, and no other" "$(handled <<<"$front")" "$STEPS"

  text=$(flat <<<"$front"); out=$text
  has "$m: the ask stays off the command line" '[Nn]ever put the .{0,40}command line'
  has "$m: a new name may be a typing mistake" 'typing mistake'
  has "$m: the lead stops for the approval" 'stop for .{0,20}approval'
  has "$m: and goes on only when route no longer says yours" 'no longer says `yours`'

  cmd=$(grep -oE '`kit-status route [^`]+`' <<<"$text"); cmd=${cmd%%$'\n'*}; cmd=${cmd//\`/}
  out=$text
  if [[ -n "$cmd" ]]; then ok; else bad "$m: the front door gives the route command"; continue; fi
  place "$m" "$WORK/$m"
  cd "$WORK/$m" || exit 2
  read -ra argv <<<"${cmd//<slug>/no-such-spec}"
  run env KIT_ADAPTER="$a" "${argv[@]}"
  code "$m: the text's route command runs" 0
  has "$m: and says new for a name with no spec" '^no-such-spec: new: '
  run env KIT_ADAPTER="$a" "${argv[@]}" --json
  eq "$m: it asks for this mode" "$(jq -r '.[].mode' <<<"$out")" attended
done

finish
