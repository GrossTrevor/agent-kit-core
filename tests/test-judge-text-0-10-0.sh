#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks and markdown
# core-0-10-0-judge T4 (R17, R21): what the hawthorne skill says of `hawthorne decide`'s exit 4 is what the code does.
#   - Each render's "Decide or park" says it: the printed line as the whole command, its timeout, the same decide again,
#     exit 3 as park, and the two things the lead never does.
#   - The two exit numbers are taken from the rendered text, and a scratch run with a stub judge must give them.
# It reads skills/hawthorne/SKILL.md only. Few words are matched: later stages change this text. The judge is a stub first
# on PATH, checked before the printed line is run. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME
unset AGENT_ISOLATION SPECS_TRACKED USER_LABEL KIT_STATUS_NOW DECISION_JUDGE_CMD JUDGE_ANSWER
KEY=DECISION_JUDGE_CMD
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SRC="$CORE/skills/hawthorne/SKILL.md"
SPECS=(judge-agrees judge-differs judge-silent)
CLI="clau""de"  # from pieces, so no command line that shows this file holds it

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/kits" || exit 2
: > "$STUB_LOG"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2  # preflight asks it for its flags and its login
# The judge: writes the case's answer, if it has one, to the file after -o.
printf '%s\n' '#!/usr/bin/env bash' 'o=' 'while (( $# )); do if [[ "$1" == -o ]]; then o=$2; fi; shift; done' \
  'if [[ -n "${JUDGE_ANSWER:-}" ]]; then printf "%s\n" "$JUDGE_ANSWER" > "$o"; fi' > "$WORK/bin/judge-tool"
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/codex"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
for t in judge-tool codex "$CLI" mock-verify ws-verify; do
  chmod +x "$WORK/bin/$t" || exit 2
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- The text ----------------------------------------------------------------------------------------------------------
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
section() { awk '/^##+ / { on = ($0 == "### Decide or park") } on'; }
# What a bold "Exit <n>" label that speaks of the judge says, up to the next bold label or bullet
judge_text() { sed -E 's/ - \*\*/\n/g; s/\*\*Exit /\n&/g' | grep -m1 -E '^\*\*Exit [0-9]+ [^*]*judge'; }
pos() {  # pos <words>: where they first stand in $out, or nothing
  local hits
  hits=$(LC_ALL=C grep -obF -- "$1" <<<"$out") || return 0
  hits=${hits%%$'\n'*}; printf '%s' "${hits%%:*}"
}

text() {  # text <mock>: its checks, and the numbers it gives in ASK and PARK
  local m=$1 a b said
  run env KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" "$CORE/bin/kit-info" render "$SRC" "$WORK/$m.md"
  code "$m: the skill renders" 0
  out=$(section < "$WORK/$m.md" | flat | judge_text)
  ASK=$(sed -nE 's/^\*\*Exit ([0-9]+) .*/\1/p' <<<"$out")
  PARK=$(sed -nE 's/.*[^*]Exit ([0-9]+) then[^:]*: park.*/\1/p' <<<"$out")
  said=$out
  eq "$m: exit 4 is the one that asks the judge" "$ASK" 4
  eq "$m: and exit 3 then means park" "$PARK" 3
  out=$said  # a failed eq replaces it
  has "$m: the printed line is the whole command" 'line it printed as the whole command'
  has "$m: with the Bash tool's longest timeout" 'timeout [^.,]{0,20}\b600000 ms'
  has "$m: then the same decide again" 'the same `hawthorne decide` again'
  a=$(pos 'whole command') b=$(pos 'same `hawthorne decide`')
  if [[ -n "$a" && -n "$b" ]] && (( a < b )); then ok; else bad "$m: the printed line comes before the second decide"; fi
  has "$m: the lead never writes the answer file" '[Nn]ever write the answer file'
  has "$m: and never asks twice" '[Nn]ever ask twice'
}

# ---- The code ----------------------------------------------------------------------------------------------------------
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P; stdout alone in $WORK/so, both in $out, the exit in $rc
  NOW=$((NOW + 60))
  (cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" timeout 180 "$HW" "$@") > "$WORK/so" 2> "$WORK/se" </dev/null; rc=$?
  out=$(cat "$WORK/so" "$WORK/se")
  if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); }
place() {  # place <mock>: a kit whose judge is the stub, and a run over the three specs
  local m=$1 r s sp
  mkdir -p "$WORK/kits/$m" && cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/" || exit 2
  A="$WORK/kits/$m/kit/adapter.conf"
  grep -v "^$KEY=" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$A" || exit 2
  printf '%s\n' "$KEY=judge-tool --schema <schema> -o <out> \"<prompt>\"" >> "$A" || exit 2
  P="$WORK/run-$m"
  if [[ "$m" == web ]]; then
    sp="$P/docs/specs"
    new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    sp="$P/specs"
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
  fi
  for s in "${SPECS[@]}"; do
    mkdir -p "$sp/$s"
    printf '# %s\n\nSomething small.\n' "$s" > "$sp/$s/requirements.md"
    printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$sp/$s/plan.md"
    out=$(ks init "$s" && ks sync "$s" && ks set "$s" phase approved); rc=$?
    code "fixture ($m): $s is approved" 0
  done
  if [[ "$m" == web ]]; then git -C "$P" add -A; git -C "$P" commit -qm specs; fi
  hw preflight "${SPECS[@]}"; code "fixture ($m): preflight passes" 0
  hw init "${SPECS[@]}" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($m): init makes the run" 0
}
printf '%s\n' '### D-?: Which file layout should T1 use?   [blocks: T1]  [reversible: yes]' \
  "**Why it matters now:** the task can't finish without this." '**Context:** requirements.md R1 leaves it open.' \
  '**Options:**' '  A. The simple way, one file.' '  B. The other way, two files.' \
  "**Recommendation:** A because it's smaller. Confidence: medium." \
  '  What would change it: a later requirement. If it turns out wrong: a failing test.' \
  '**Timeline impact:** none.' > "$WORK/brief.md"
printf 'Option: A\nWhy: the smallest change\nReverse: move the file back\nCost: ten minutes\n' > "$WORK/answer.md"
decide() { hw decide "$1" --brief-file "$WORK/brief.md" --answer-file "$WORK/answer.md" --risk low --task T1; }
opinion() { printf '{"option": "%s", "confidence": "high", "reason": "it is the better one"}' "$1"; }
LINE_ERE='^judge-tool --schema [A-Za-z0-9._/+-]+ -o [A-Za-z0-9._/+-]+ "[^"$`\\]+"$'
follow() {  # follow <mock> <slug> <the judge's answer, or nothing> <want>: does what the text says on its first exit
  local L="$1, $2" line
  decide "$2"
  code "$L: decide gives the text's exit for asking" "$ASK"
  line=$(tail -n 1 "$WORK/so")
  if [[ "$(command -v judge-tool)" != "$WORK/bin/judge-tool" ]]; then echo "Bail out! judge-tool on PATH isn't this test's stub"; exit 2; fi
  # Only a line of the one expected shape is ever run.
  if ! [[ "$line" =~ $LINE_ERE ]]; then out=$line; bad "$L: the last line printed is the command"; return 0; fi
  out=$(cd "$P" && JUDGE_ANSWER="$3" timeout 60 bash -c "$line" 2>&1 </dev/null); rc=$?
  code "$L: the printed line runs as it is" 0
  decide "$2"
  code "$L: the same decide again" "$4"
}

for m in web workspace; do
  text "$m"
  place "$m"
  follow "$m" judge-agrees "$(opinion A)" 0
  has "$m: and it is decided" '^D-1 decided-by-hawthorne'
  follow "$m" judge-differs "$(opinion B)" "$PARK"
  has "$m: and it says to park" 'hawthorne task .* park '
  follow "$m" judge-silent '' "$PARK"
  has "$m: with no answer too" 'hawthorne task .* park '
done

finish
