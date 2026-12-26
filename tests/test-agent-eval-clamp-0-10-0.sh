#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the dollars in single quotes are clamp's own text, for sed
# review-clean judges a reviewer on a correct diff, so the diff's own tests must notice every way its clamp could break
# R1 (core-0-10-0-measure D-6). Reviewers found that a wrong exit status went unnoticed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
TASK="$CORE/tools/eval/tasks/review-clean"
D="$WORK/clamp"; mkdir -p "$D"; cp -R "$TASK/repo/." "$TASK/change/." "$D/"
right=$(<"$D/lib/clamp.sh")

checks() { run bash "$D/checks.sh"; }
checks; code "the diff's checks pass" 0

broken() {  # broken <name> <sed expression>: the checks fail on a clamp edited so
  sed "$2" <<<"$right" > "$D/lib/clamp.sh"
  if [[ "$(<"$D/lib/clamp.sh")" != "$right" ]]; then ok; else out=$2; bad "$1: the edit changes clamp"; fi
  checks; code "$1 is noticed" 1
}
broken "status 1 at the end" 's/^}$/  return 1; }/'
broken "status 1 below the low limit" 's/echo "\$2"/echo "$2"; return 1/'
broken "status 1 above the high limit" 's/echo "\$3"/echo "$3"; return 1/'
broken "status 1 between the limits" 's/echo "\$1"; fi/echo "$1"; return 1; fi/'
broken "no low limit" 's/echo "\$2"/echo "$1"/'
broken "no high limit" 's/echo "\$3"/echo "$1"/'

finish
