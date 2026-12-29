#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-0-10-0-modes T3 (R18, B-91): the verify skill's mode table has a row for `ratchet`, as the driver's --help has it.
#   - The mode and its flag are the ones --help lists, and the row says what is counted.
#   - Setting the baseline is the user's, in both.
# It reads skills/verify/SKILL.md only, so reverting that text's commit needs only this file deleted.
# Few words are matched: later stages change this text. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW VERIFY_CMD
export LC_ALL=C
SRC="$CORE/skills/verify/SKILL.md"

for m in web workspace; do
  a="$CORE/tests/mocks/$m/kit/adapter.conf"
  run env KIT_ADAPTER="$a" "$CORE/bin/kit-info" render "$SRC" "$WORK/$m.md"
  code "$m: the skill renders" 0
  cmd=$(KIT_ADAPTER="$a" "$CORE/bin/kit-info" get VERIFY_CMD) || exit 2

  run env KIT_ADAPTER="$a" "$CORE/bin/agent-verify" --help
  code "$m: the driver's help prints" 0
  help=$(grep -E '^#? +agent-verify ratchet ' <<<"$out")
  if [[ -n "$help" ]]; then ok; else bad "$m: the driver's help lists ratchet"; fi
  usage=$(grep -oE 'ratchet( \[[^]]*\])*' <<<"$help"); usage=${usage%%$'\n'*}

  row=$(grep -F "| \`$cmd ratchet" "$WORK/$m.md")
  out=$row
  if [[ -n "$row" ]]; then ok; else bad "$m: the mode table has a row for ratchet"; continue; fi
  eq "$m: the row has the mode and flag of the driver's help" "$(cut -d'|' -f2 <<<"$row" | tr -d '`' | xargs)" "$cmd $usage"
  for w in counts lint typecheck 'per package' baseline; do
    out=$help; has "$m: the help says '$w'" "${w%s}"
    out=$row; has "$m: the row says '$w'" "${w%s}"
  done
  out=$help; has "$m: in the help, --accept is the user's" '--accept .*user'
  out=$row; has "$m: in the row, --accept is the user's" '`--accept` .*only the user'
done

finish
