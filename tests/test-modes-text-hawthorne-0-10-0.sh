#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-modes T3 (R10 to R17, R19): the hawthorne skill's front door says what `kit-status route hawthorne` does.
#   - Its list handles each step that mode can print, and no other.
#   - Its route command, taken from the rendered text, runs in a scratch place and says `new` for names with no spec.
#   - The ask stays off the command line, a new name may be a typing mistake, and the lead stops for the approval.
#   - The words that are never an ask are the title's own forms, and the unattended ones never go through `route`.
#   - In prep, the estimate stands before the question about the time budget.
#   - The journal kinds are the ones `moab`'s own usage line lists.
# It reads skills/hawthorne/SKILL.md only, so reverting that text's commit needs only this file deleted.
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset CORE_HOME BRANCH_PREFIX WORKSPACE_MODE WORKSPACE_REPOS SPECS_TRACKED
export LC_ALL=C
SRC="$CORE/skills/hawthorne/SKILL.md"
STEPS='done new prep refused resume spec start working yours'
OTHER_MODE='plan work'  # `route` prints these for attended only

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
words() { tr ' ' '\n' | sed '/^$/d' | sort -u | tr '\n' ' ' | sed 's/ $//'; }
section() { awk -v h="$1" '/^## / { on = (index($0, h) == 1) } on'; }
# The steps a list on stdin handles: the backticked words that stand right before a colon
handled() { grep -E '^- ' | grep -oE '(`[a-z]+`(,| and|, and)? ?)+:' | grep -oE '[a-z]+`' | tr -d '`' | words; }
# The first word of each of the title's forms but the front door's own
forms() { grep -m1 '^# /' | sed -E 's/<[^>]*>//g; s/\([^)]*\)//g' | cut -d'|' -f2- | tr '|' '\n' | awk '{ print $1 }' | words; }
code_steps() {
  awk '/^_rt_spec\(\)/ { on = 1 } on; /^}/ { on = 0 }' "$CORE/lib/status/route.sh" \
    | grep -oE "(_rt_emit \"[$]slug\" \"[$]mode\" |[ (]step=)'?[a-z]+" | grep -oE '[a-z]+$' | words
}
kinds() { grep -oE 'moab journal <campaign> \[?add [a-z|-]+' | sed 's/.* //' | tr '|' ' ' | words; }
at() {  # at <words>: where they first stand in $text, or nothing
  local hits
  hits=$(grep -obF -- "$1" <<<"$text") || return 0
  hits=${hits%%$'\n'*}; printf '%s' "${hits%%:*}"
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

  run env KIT_ADAPTER="$a" "$CORE/bin/moab" --help
  want=$(kinds <<<"$out")
  if [[ -n "$want" ]]; then ok; else bad "$m: moab's help lists the journal kinds"; fi
  eq "$m: the text names the journal kinds moab takes" "$(flat < "$WORK/$m.md" | kinds)" "$want"

  text=$(section '## /hawthorne prep' < "$WORK/$m.md" | flat); out=$text
  est=$(at 'kit-status estimate <slug>') ask=$(at 'for the time budget')
  if [[ -n "$est" && -n "$ask" ]] && (( est < ask )); then ok
  else bad "$m: prep shows the estimate (at ${est:-nowhere}) before it asks for the time budget (at ${ask:-nowhere})"; fi
  has "$m: the numbers are the ones the user confirms" 'user confirms'

  night=$(section '## /hawthorne run' < "$WORK/$m.md"); out=${night%%$'\n'*}
  has "$m: the unattended section is run's and resume's" '/hawthorne run .*/hawthorne resume '
  out=$(grep -nw 'route' <<<"$night")
  eq "$m: run and resume never go through route" "$out" ""

  front=$(section '## /hawthorne <' < "$WORK/$m.md")
  eq "$m: the front door handles each step of the mode, and no other" "$(handled <<<"$front")" "$STEPS"
  text=$(flat <<<"$front"); out=$text
  has "$m: the ask stays off the command line" '[Nn]ever put the .{0,40}command line'
  has "$m: a new name may be a typing mistake" 'typing mistake'
  has "$m: the lead stops for the approval" 'stop for .{0,20}approval'
  has "$m: and goes on only when route no longer says yours" 'no longer says `yours`'

  never=$(grep -oE 'first word that is [^.]*never an ask' <<<"$text" | grep -oE '`[a-z]+`' | tr -d '`' | words)
  eq "$m: the words that are never an ask are the title's forms" "$never" "$(forms < "$WORK/$m.md")"
  eq "$m: and those are today's" "$never" "prep report resume run"

  cmd=$(grep -oE '`kit-status route [^`]+`' <<<"$text"); cmd=${cmd%%$'\n'*}; cmd=${cmd//\`/}
  out=$text
  if [[ -n "$cmd" ]]; then ok; else bad "$m: the front door gives the route command"; continue; fi
  place "$m" "$WORK/$m"
  cd "$WORK/$m" || exit 2
  read -ra argv <<<"${cmd//<slug...>/no-such-spec nor-this-one}"
  run env KIT_ADAPTER="$a" "${argv[@]}"
  code "$m: the text's route command runs" 0
  has "$m: and says new for a name with no spec" '^no-such-spec: new: '
  has "$m: for each name" '^nor-this-one: new: '
  run env KIT_ADAPTER="$a" "${argv[@]}" --json
  eq "$m: it asks for this mode" "$(jq -r '.[].mode' <<<"$out" | sort -u)" hawthorne
done

finish
