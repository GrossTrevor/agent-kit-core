#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-briefs T3 (R8): what the ship skill tells the lead about briefs works as written.
#   - Both `kit-info brief` commands stand before the first name of an agent.
#   - The commands and the brief's path are taken from the rendered text and used: the template, filled in at that
#     path, passes the check.
# It reads skills/ship/SKILL.md only, so reverting that text's commit needs only this file deleted (D-6 of the campaign).
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER AGENT_ISOLATION SPECS_TRACKED
KI="$CORE/bin/kit-info"
SRC="$CORE/skills/ship/SKILL.md"
NAMES=(AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER AGENT_REVIEWER AGENT_VERIFIER)

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
body() { awk 'NR == 1 && $0 == "---" { fm = 1; next } fm { if ($0 == "---") fm = 0; next } { print }' "$1"; }
# The blank-line separated block that holds the check command, on one line.
briefs_par() { awk 'BEGIN { RS = "" } index($0, "`kit-info brief check") { print; exit }' | flat; }
hasP() { if grep -qiF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
at() {  # at <word>: where it first stands as a whole word in $text, or nothing
  local hits
  hits=$(LC_ALL=C grep -obwF -- "$1" <<<"$text") || return 0
  hits=${hits%%$'\n'*}; printf '%s' "${hits%%:*}"
}
runs() {  # runs <command from the text> <brief>: run it as words, its <file> replaced by the brief's path
  local w i
  read -ra w <<<"$1"
  for i in "${!w[@]}"; do [[ "${w[$i]}" != '<'*'>' ]] || w[i]=$2; done
  run env KIT_ADAPTER="$a" "${w[@]}"
}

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
    code "$n: the skill renders" 0
    text=$(body "$d/text.md" | flat)
    par=$(body "$d/text.md" | briefs_par)

    first=""
    for k in "${NAMES[@]}"; do
      name=$(KIT_ADAPTER="$a" "$KI" get "$k")
      p=$(at "$name")
      out="$k=$name"
      if [[ -n "$name" && -n "$p" ]]; then ok; else bad "$n: the text names each agent"; continue; fi
      if [[ -z "$first" ]] || (( p < first )); then first=$p; fi
    done
    for c in "kit-info brief template" "kit-info brief check"; do
      p=$(at "$c"); out="'$c' at ${p:-nowhere}, the first agent at ${first:-nowhere}"
      if [[ -n "$p" && -n "$first" ]] && (( p < first )); then ok; else bad "$n: '$c' stands before the first agent's name"; fi
    done

    out=$par
    hasP "$n: it holds for every agent" "before you start any agent"
    hasP "$n: the brief is written with the Write tool" "Write tool"
    hasP "$n: the check is run until it is silent" "prints nothing"
    hasP "$n: the agent gets the file's absolute path" "absolute path"

    path=$(grep -oE '`\.agent/tmp/[^`]+`' <<<"$par" | sed 's/`//g; s/<[^<>]*>/x1/g'); path=${path%%$'\n'*}
    out=$par
    if [[ "$path" =~ ^\.agent/tmp/[A-Za-z0-9._-]+$ ]]; then ok; else bad "$n: names the brief's file under .agent/tmp/"; path=.agent/tmp/none.md; fi
    new_git "$d/repo"
    cd "$d/repo" || exit 2
    brief="$d/repo/$path"
    mkdir -p "${brief%/*}" || exit 2

    cmds=$(grep -oE '`kit-info brief [^`]+`' <<<"$par"); cmds=${cmds//\`/}
    tpl_cmd=$(grep -m1 '^kit-info brief template' <<<"$cmds")
    check_cmd=$(grep -m1 '^kit-info brief check' <<<"$cmds")
    out=$par
    if [[ -n "$tpl_cmd" && -n "$check_cmd" ]]; then ok; else bad "$n: the paragraph gives both commands"; continue; fi
    runs "$tpl_cmd" "$brief"
    code "$n: the text's template command runs" 0
    printf '%s\n' "$out" > "$brief"
    runs "$check_cmd" "$brief"
    code "$n: the text's check command refuses the template left as it is" 1
    sed -i 's/^<.*>$/Filled in for this case./' "$brief"
    runs "$check_cmd" "$brief"
    code "$n: the text's check command passes a filled copy" 0
    eq "$n: and prints nothing" "$out" ""
  done
done

finish
