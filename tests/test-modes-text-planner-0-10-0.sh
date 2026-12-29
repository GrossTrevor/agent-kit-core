#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-modes T3 (R16): the planner ends with the estimate.
#   - `kit-status estimate <slug>` comes after `phase planned`, and nothing the planner runs comes after it.
#   - Both commands, taken from the rendered text, run in that order on a spec with a plan in a scratch place, and the
#     estimate prints a recommendation and the history it is based on.
#   - The mode is the user's to pick.
# It reads agents/planner.md only, so reverting that text's commit needs only this file deleted.
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset CORE_HOME BRANCH_PREFIX WORKSPACE_MODE WORKSPACE_REPOS SPECS_TRACKED METRICS_FILE
export LC_ALL=C KIT_METRICS_TRANSCRIPTS="$WORK/transcripts"
SRC="$CORE/agents/planner.md"
S=orders-export
mkdir -p "$KIT_METRICS_TRANSCRIPTS"

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
place() {  # place <mock> <dir>: an enabled repo or workspace with no specs
  if [[ "$1" == web ]]; then
    new_git "$2"; mkdir -p "$2/.kit"; printf 'BASE_BRANCH=main\n' > "$2/.kit/mock.conf"
  else
    mkdir -p "$2/.wskit"; printf 'BASE_BRANCH=main\n' > "$2/.wskit/kit.conf"; new_git "$2/src/pkga"
  fi
}
ks() { run env KIT_ADAPTER="$a" "$CORE/bin/kit-status" "$@"; code "$m: setup: kit-status $1" 0; }
from_text() {  # from_text <command from the text>
  local -a argv
  read -ra argv <<<"${1//<slug>/$S}"
  run env KIT_ADAPTER="$a" "${argv[@]}"
}

for m in web workspace; do
  a="$CORE/tests/mocks/$m/kit/adapter.conf"
  run env KIT_ADAPTER="$a" "$CORE/bin/kit-info" render "$SRC" "$WORK/$m.md"
  code "$m: the planner renders" 0
  text=$(flat < "$WORK/$m.md")

  # Every kit-status command in the text, in order: the phase, then the estimate, are the last two.
  cmds=$(grep -oE '`kit-status [^`]+`' <<<"$text" | tr -d '`' | tail -n 2)
  phase=${cmds%%$'\n'*} est=${cmds##*$'\n'}
  eq "$m: the estimate is the last command" "$est" 'kit-status estimate <slug>'
  eq "$m: right after the phase is set" "$phase" 'kit-status set <slug> phase planned'
  [[ "$est" == 'kit-status estimate '* && "$phase" == *' phase planned' ]] || continue
  out=${text##*'`kit-status estimate <slug>`'}
  has "$m: the planner reports the mode it recommends" 'recommends'
  has "$m: or that there is too little history" 'too little history'
  has "$m: and the user picks" 'user picks'

  place "$m" "$WORK/$m"
  cd "$WORK/$m" || exit 2
  specs=$(KIT_ADAPTER="$a" "$CORE/bin/kit-info" get SPECS_DIR) || exit 2
  mkdir -p "$specs/$S"
  for f in requirements design tasks; do printf '# Orders export\n\nSynthetic.\n' > "$specs/$S/$f.md"; done
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | M | T1 | - | write the synthetic output |' > "$specs/$S/plan.md"
  ks init "$S"
  ks sync "$S"
  ks mark "$S" approved
  from_text "$phase"
  code "$m: the text's phase command runs" 0
  from_text "$est"
  code "$m: the text's estimate command runs on the planned spec" 0
  has "$m: it prints a recommendation" '[Rr]ecommend'
  has "$m: and the history it is based on" 'based on'
  has "$m: and says when that is too little" 'too little history'
done

finish
