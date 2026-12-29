#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-modes T3 (R10 to R14, R17, R19): the moab skill's front door says what `kit-status route moab` does.
#   - Its list handles each step a campaign can get, and no other.
#   - Its route command, taken from the rendered text, runs in a scratch place and says `new` for a name with no campaign.
#   - The goal stays off the command line, and a new name may be a typing mistake.
#   - In plan, the lead stops for a new spec's approval, and the estimate goes with the number of stages.
#   - The words that are never a goal are the title's own forms.
#   - The journal kinds are the ones `moab`'s own usage line lists.
# It reads skills/moab/SKILL.md only, so reverting that text's commit needs only this file deleted.
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset CORE_HOME BRANCH_PREFIX WORKSPACE_MODE WORKSPACE_REPOS SPECS_TRACKED
export LC_ALL=C
SRC="$CORE/skills/moab/SKILL.md"
STEPS='checkin close done new plan working yours'

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
words() { tr ' ' '\n' | sed '/^$/d' | sort -u | tr '\n' ' ' | sed 's/ $//'; }
section() { awk -v h="$1" '/^## / { on = (index($0, h) == 1) } on'; }
# The steps a list on stdin handles: the backticked words that stand right before a colon
handled() { grep -E '^- ' | grep -oE '(`[a-z]+`(,| and|, and)? ?)+:' | grep -oE '[a-z]+`' | tr -d '`' | words; }
# The first word of each of the title's forms but the front door's own
forms() { grep -m1 '^# /' | sed -E 's/<[^>]*>//g; s/\([^)]*\)//g' | cut -d'|' -f2- | tr '|' '\n' | awk '{ print $1 }' | words; }
# A campaign's steps are printed by _rt_emit, or are the first of a pair in its jq program.
code_steps() {
  awk '/^_rt_campaign\(\)/ { on = 1 } on; /^}/ { on = 0 }' "$CORE/lib/status/route.sh" \
    | grep -oE "(_rt_emit \"[$]name\" moab '?|\[\")[a-z]+" | grep -oE '[a-z]+$' | words
}
kinds() { grep -oE 'moab journal <campaign> \[?add [a-z|-]+' | sed 's/.* //' | tr '|' ' ' | words; }
route_cmd() { local c; c=$(grep -oE '`kit-status route [^`]+`'); c=${c%%$'\n'*}; printf '%s' "${c//\`/}"; }
place() {  # place <mock> <dir>: an enabled repo or workspace with no specs
  if [[ "$1" == web ]]; then
    new_git "$2"; mkdir -p "$2/.kit"; printf 'BASE_BRANCH=main\n' > "$2/.kit/mock.conf"
  else
    mkdir -p "$2/.wskit"; printf 'BASE_BRANCH=main\n' > "$2/.wskit/kit.conf"; new_git "$2/src/pkga"
  fi
}

eq "the steps this test knows are the ones the code prints for a campaign" "$(code_steps)" "$STEPS"

for m in web workspace; do
  a="$CORE/tests/mocks/$m/kit/adapter.conf"
  run env KIT_ADAPTER="$a" "$CORE/bin/kit-info" render "$SRC" "$WORK/$m.md"
  code "$m: the skill renders" 0

  run env KIT_ADAPTER="$a" "$CORE/bin/moab" --help
  want=$(kinds <<<"$out")
  if [[ -n "$want" ]]; then ok; else bad "$m: moab's help lists the journal kinds"; fi
  eq "$m: the text names the journal kinds moab takes" "$(flat < "$WORK/$m.md" | kinds)" "$want"

  front=$(section '## /moab <' < "$WORK/$m.md")
  eq "$m: the front door handles each step of the mode, and no other" "$(handled <<<"$front")" "$STEPS"
  text=$(flat <<<"$front"); out=$text
  has "$m: the goal stays off the command line" '[Nn]ever put the .{0,40}command line'
  has "$m: a new name may be a typing mistake" 'typing mistake'
  never=$(grep -oE 'first word that is [^.]*never a goal' <<<"$text" | grep -oE '`[a-z]+`' | tr -d '`' | words)
  eq "$m: the words that are never a goal are the title's forms" "$never" "$(forms < "$WORK/$m.md")"
  eq "$m: and those are today's" "$never" "checkin close plan resume status stop"
  cmd=$(route_cmd <<<"$text")

  plan=$(section '## /moab plan' < "$WORK/$m.md" | flat); out=$plan
  has "$m: plan shows the estimate for the number of stages" 'kit-status estimate <slug>.*number of stages'
  has "$m: a number the user confirms" 'user confirms'
  has "$m: the lead stops for a new spec's approval" 'user approves .{0,30}stop'
  has "$m: and goes on only when route no longer says yours" 'no longer says `yours`'
  spec_cmd=$(route_cmd <<<"$plan")

  out="front door: $cmd"$'\n'"plan: $spec_cmd"
  if [[ -n "$cmd" && -n "$spec_cmd" ]]; then ok; else bad "$m: the front door and plan each give a route command"; continue; fi
  place "$m" "$WORK/$m"
  cd "$WORK/$m" || exit 2
  read -ra argv <<<"${cmd//<campaign>/no-such-campaign}"
  run env KIT_ADAPTER="$a" "${argv[@]}"
  code "$m: the front door's route command runs" 0
  has "$m: and says new for a name with no campaign" '^no-such-campaign: new: '
  run env KIT_ADAPTER="$a" "${argv[@]}" --json
  eq "$m: it asks for this mode" "$(jq -r '.[].mode' <<<"$out")" moab
  read -ra argv <<<"${spec_cmd//<slug>/no-such-spec}"
  run env KIT_ADAPTER="$a" "${argv[@]}"
  code "$m: plan's route command runs" 0
  has "$m: and it takes a spec" '^no-such-spec: new: '
done

finish
