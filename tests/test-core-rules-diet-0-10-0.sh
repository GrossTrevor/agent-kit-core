#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks and awk programs
# core-0-10-0-context T3 (R2, R7, R9, R10, R11): the five sections of rules/CORE-RULES.md that 0.10.0 cut, on the
# source and on both mock kits' renders.
#
# One block a commit. Each cut landed as its own commit so that it can be reverted alone (R2). To revert one, drop its
# block_* function and that function's line in the loop at the end; no other block reads that section.
#   docs(T3): Decision briefs   -> block_decision_briefs
#   docs(T3): Unattended runs   -> block_unattended_runs
#   docs(T3): Campaigns         -> block_campaigns
#   docs(T3): Status            -> block_status
#   docs(T3): Copy-ready steps  -> block_copy_ready_steps
# block_headings (R11) belongs to no commit: it holds before and after all five.
#
# A rule is looked for as words that share one sentence, in any order, with line breaks, case, backticks and asterisks
# ignored, so a rewording that keeps the rule passes. Each block also holds what tells the cut from the 0.9.1 text: a
# size limit about halfway between the two, and subjects that moved to a skill, `--help` or the printed format.
# Needs no git history. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN KIT_ADAPTER
RULES="$CORE/rules/CORE-RULES.md"
KI="$CORE/bin/kit-info"

# The `#` and `##` headings of 0.9.1's CORE-RULES.md, in order.
HEADINGS='# Core rules for coding agents (agent-kit-core)
## Truthfulness
## Decision briefs
## Copy-ready steps
## Code comments
## Unattended runs (/hawthorne)
## Campaigns (/moab, experimental)
## Status
## Background work
## Backlog'

# md <mode> <file> [<heading>]: `heads` prints the level 1 and 2 headings, `body` the lines under one of them. A fence
# closes only on a run of backticks at least as long as the one that opened it, so a ``` inside a ```` block is text.
md() {
  awk -v mode="$1" -v want="${3:-}" '
    { t = $0; sub(/^[ \t]+/, "", t); n = match(t, /^`+/) ? RLENGTH : 0; head = 0 }
    fence && n >= fence && substr(t, n + 1) ~ /^[ \t]*$/ { fence = 0; n = -1 }
    !fence && n >= 3 { fence = n; n = -1 }
    !fence && n != -1 && /^##? / { head = 1 }
    head && mode == "heads" { print }
    head { on = ($0 == want); next }
    on && mode == "body" { print }' "$2"
}

# open_section <heading>: reads the section into $body and its sentences into $sents. $L names the text under test.
open_section() {
  body=$(md body "$F" "$1")
  mapfile -t sents < <(printf '%s' "$body" | tr '\n' ' ' | tr -s ' \t' ' ' | sed -E 's/([.!?]) /\1\n/g' | tr -d '`*')
  out=$(md heads "$F")
  if [[ $body == *[![:space:]]* ]]; then ok; else bad "$L: '$1' is there, with text under it"; fi
}
# says <name> <ERE>...: one sentence of the section matches every pattern. Patterns are lower case.
says() {
  local name=$1 s re hit; shift
  for s in "${sents[@]}"; do
    hit=1
    for re in "$@"; do [[ ${s,,} =~ $re ]] || { hit=0; break; }; done
    if (( hit )); then ok; return 0; fi
  done
  out=$body; bad "$L: $name (no one sentence matches all of: $*)"
}
# moved <text>...: subjects the cut took out of this section.
moved() {
  local t
  for t in "$@"; do
    if [[ $body == *"$t"* ]]; then out=$body; bad "$L: '$t' moved out of the section"; else ok; fi
  done
}
at_most() {  # at_most <bytes>
  local n; n=$(printf '%s\n' "$body" | wc -c); n=${n// /}
  if (( n <= $1 )); then ok; else out=$body; bad "$L: the section is at most $1 bytes (it's $n)"; fi
}

# ---- docs(T3): Decision briefs (R7) --------------------------------------------------------------------------------
block_decision_briefs() {
  local L="$1 [Decision briefs]"
  open_section '## Decision briefs'
  says "every question to the user is a brief" '(every|any|each|all) question' 'user' 'brief'
  says "never a bare question" '(never|not)[^:;]* bare question'
  says "check the log first" '(first|before)' 'kit-status decision list <log>'
  says "decided questions stay decided" 'decided[^:;]* stays? decided'
  says "the template command gives the format" 'kit-status decision template' 'format'
  says "point the user to /decide" 'user' '/decide <log>'
  if grep -qE '^[[:space:]]*(```|~~~)' <<<"$body"; then out=$body; bad "$L: no fenced format in the section"; else ok; fi
  moved '**Options:**' '--supersedes' 'questions-<task-id>.md'
  at_most 800
}

# ---- docs(T3): Unattended runs (R9) --------------------------------------------------------------------------------
block_unattended_runs() {
  local L="$1 [Unattended runs]"
  open_section '## Unattended runs (/hawthorne)'
  says "nobody is there to answer" '(nobody|no one)' 'answer'
  says "never ask" '(never|not)[^:;]*[^a-z]ask([^a-z]|$)'
  says "never wait" '(never|not)[^:;]*[^a-z]wait([^a-z]|$)'
  says "a question parks the task, with its brief" 'question' 'park' 'brief'
  says "a blocked command parks the task too" 'blocked command' 'park'
  says "commits stay local" 'commit' '[^a-z]local'
  says "every other rule stands" '(every|all) other rules?' '(stand|hold|appl)'
  says "the hawthorne skill has the rest" 'hawthorne skill'
  moved 'hawthorne decide' '/hawthorne prep' 'AskUserQuestion'
  at_most 450
}

# ---- docs(T3): Campaigns -------------------------------------------------------------------------------------------
block_campaigns() {
  local L="$1 [Campaigns]"
  open_section '## Campaigns (/moab, experimental)'
  says "the user approves, starts and resumes" 'user' 'approve' 'start' 'resume'
  says "agents never do" 'agents?[^:;]* (never|not)|(never|no)[^:;]* agents?'
  says "quote moab status" 'quote' 'moab status'
  says "the moab skill has the rest" 'moab skill'
  moved 'moab journal' 'moab exit' 'campaign.md'
  at_most 350
}

# ---- docs(T3): Status ----------------------------------------------------------------------------------------------
block_status() {
  local L="$1 [Status]"
  open_section '## Status'
  says "quote kit-status" 'kit-status' 'quote'
  says "never from memory" '(never|not)[^:;]* from memory'
  says "kit-status init|sync|set updates it" 'kit-status init\|sync\|set'
  says "worktree agents report to the lead" 'worktree' 'report to the lead'
  says "PRs, merges and deploys are the user's" 'prs' 'merge' 'deploy' 'user'
  says "mark is given as a step" 'kit-status mark' '(give|hand)' '[^a-z]step'
  says "mark is never run unasked" '(never|not)[^:;]*[^a-z]run' '(unless|until|without)' '[^a-z]ask'
  says "a hand-off opens with the status line" 'hand-?off' 'kit-status <slug> --line'
  says "a forecast says what it's based on" '(forecast|estimate|say)' 'based on'
  says "a forecast says when history is too short" '(history|data)' '(short|little)'
  moved '.agent/status/' 'pr-open' 'the planner'
  at_most 640
}

# ---- docs(T3): Copy-ready steps ------------------------------------------------------------------------------------
block_copy_ready_steps() {
  local L="$1 [Copy-ready steps]"
  open_section '## Copy-ready steps'
  # The four rules said nowhere else (plan.md, "Where each removed rule is said"). These hold in 0.9.1 too.
  says "a step done by hand says what to do, and where" 'by hand' 'what to do' 'where'
  says "what counts as more than one command" 'more than one command' '&&' ';' '\|' 'second line' 'action script'
  says "the script goes in your own checkout" '<nn>-<slug>\.sh' 'your (own )?checkout'
  says "the step says what the script runs" 'step says what' '[^a-z]runs?'
  moved 'needs input:' 'into a heading' "morning report's"
  at_most 1660
}

# ---- R11: no heading renamed, removed or moved ---------------------------------------------------------------------
block_headings() {
  eq "$1 [headings]: the # and ## headings are 0.9.1's, in order" "$(md heads "$F")" "$HEADINGS"
}

if [[ ! -f $RULES ]]; then out="no such file: $RULES"; bad "rules/CORE-RULES.md exists"; finish; exit 1; fi
for m in source web workspace; do
  F=$RULES
  if [[ $m != source ]]; then
    F="$WORK/$m.md"
    run env KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" "$KI" render "$RULES" "$F"
    code "$m: CORE-RULES.md renders" 0
    [[ -s $F ]] || { bad "$m: the render isn't empty"; continue; }
  fi
  block_decision_briefs "$m"
  block_unattended_runs "$m"
  block_campaigns "$m"
  block_status "$m"
  block_copy_ready_steps "$m"
  block_headings "$m"
done

finish
