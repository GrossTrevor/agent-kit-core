#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-briefs T3 (R9): the pinned table the planner is told to write is one `pp_table` reads.
#   - The planner's own two examples, its first `## Task index` table and its `## Pinned locked edits` table, go into a
#     plan under the headings the text gives, at the left margin, and come back as two rows, one of them `sum lines:`.
#   - The text says to start each row at the left margin and to leave the table out when nothing is pinned.
# It reads agents/planner.md only, so reverting that text's commit needs only this file deleted (D-6 of the campaign).
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER AGENT_ISOLATION SPECS_TRACKED
KI="$CORE/bin/kit-info"
SRC="$CORE/agents/planner.md"
# shellcheck source=../lib/plan-pins.sh
. "$CORE/lib/plan-pins.sh" || exit 2

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
# bullet <text>: the first top-level bullet on stdin that holds it
bullet() {
  awk -v want="$1" '
    function done_item() { if (!found && index(item, want)) { printf "%s", item; found = 1 }; item = "" }
    /^- / || /^[^ \t]/ { done_item() }
    { item = item $0 "\n" }
    END { done_item() }'
}
# The first fenced block on stdin, without its fence and with the fence's indent taken off each line
block() {
  awk '
    /^[ \t]*```/ { if (on) exit; on = 1; match($0, /^[ \t]*/); ind = RLENGTH; next }
    on { print substr($0, ind + 1) }'
}
heading() { local h; h=$(grep -oE '`## [^`]+`'); h=${h%%$'\n'*}; printf '%s' "${h//\`/}"; }
hasP() { if grep -qiF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }

for m in web workspace; do
  for iso in worktree none caller; do
    n="$m, $iso"
    d="$WORK/$m-$iso"
    mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || exit 2
    a="$d/kit/adapter.conf"
    printf 'AGENT_ISOLATION=%s\n' "$iso" >> "$a"
    run env KIT_ADAPTER="$a" "$KI" get AGENT_ISOLATION
    eq "$n: the scratch kit has the isolation this case is for" "$out" "$iso"
    run env KIT_ADAPTER="$a" "$KI" render "$SRC" "$d/text.md"
    code "$n: the planner renders" 0

    index=$(bullet '`## Task index`' < "$d/text.md")
    pinned=$(bullet '`## Pinned locked edits`' < "$d/text.md")
    out=$index
    if [[ -n "$index" ]]; then ok; else bad "$n: the text gives a ## Task index"; fi
    out=""
    if [[ -n "$pinned" ]]; then ok; else bad "$n: the text gives a ## Pinned locked edits table"; continue; fi
    printf '# demo: plan\n\n%s\n\n%s\n\n%s\n\n%s\n' "$(heading <<<"$index")" "$(block <<<"$index")" \
      "$(heading <<<"$pinned")" "$(block <<<"$pinned")" > "$d/plan.md"

    rows=$(pp_table < "$d/plan.md" 2> "$d/err"); rc=$?
    out="$rows"$'\n'"$(cat "$d/err" "$d/plan.md")"
    code "$n: pp_table accepts the planner's example" 0
    eq "$n: it reads two rows" "$(grep -c . <<<"$rows")" 2
    eq "$n: one of them opens only sum lines" "$(cut -f3 <<<"$rows" | grep -c '^sum lines:')" 1

    out=$(flat <<<"$pinned")
    hasP "$n: the rows start at the left margin" "left margin"
    hasP "$n: no table when nothing is pinned" "leave the table out"
  done
done

finish
