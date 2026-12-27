#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold stub bodies and Markdown
# core-0-10-0-context T2 (R8, R14): a run's overlay allows exactly `kit-status decision template`, and nothing else
# that 0.9.1's didn't. On scratch copies of both mocks, with the sandbox on and no rule of the user's:
# - the dry run lists the command once, sandboxed, right above `kit-status decision add x --file f`, and its row has the
#   rule body and example `kit-status decision template` and the reason "the brief format";
# - the written overlay holds Bash(kit-status decision template) once, and its other rules are exactly the ones 0.9.1
#   wrote for the same run (RULES_091 and the mock's own, below), so a rule added beside the new one fails here;
# - the gate, with that overlay, allows the exact command and denies it with an argument, a longer word, another
#   decision verb, and a second command after `;`, `&&` or `|`, whether or not the second one is allowed by itself.
# The deny cases hold before the change too: they pin the other side.
# Synthetic data only; no git history needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES GUARD_HOOK CLAUDE_PROJECT_DIR
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" GATE="$CORE/hooks/hawthorne-gate.sh"
SLUG=template-demo
CMD='kit-status decision template'
RULE="Bash($CMD)"
SANDBOXED='no rule; runs in the sandbox, and the auto-mode classifier may still review it'
RULES_091=(
  'Bash(git add *)'
  'Bash(git commit -F *)'
  'Bash(git commit -m *)'
  'Bash(git commit -q -F *)'
  'Bash(git commit -q -m *)'
  'Bash(git merge --no-ff *)'
  'Bash(git switch *)'
  'Bash(hawthorne decide *)'
  'Bash(hawthorne halt *)'
  'Bash(hawthorne next)'
  'Bash(hawthorne spec *)'
  'Bash(hawthorne status)'
  'Bash(hawthorne task *)'
  'Bash(kit-status backlog add *)'
  'Bash(kit-status decision add *)'
  'Bash(kit-status decision list *)'
  'Bash(kit-status decision show *)'
  'Bash(kit-status init *)'
  'Bash(kit-status set *)'
  'Bash(kit-status sync *)'
)
RULES_WEB=('Bash(mock-metrics log *)' 'Bash(mock-verify *)')
RULES_WORKSPACE=('Bash(ws-verify *)')
DENY=(
  "$CMD x"
  "${CMD}s"
  'kit-status decision answer x D-1 --status decided'
  "$CMD; kit-status decision list x"
  "$CMD && kit-status decision list x"
  "$CMD | kit-status decision list x"
  "$CMD; touch x"
  "$CMD && touch x"
  "$CMD | tee x"
)

mkdir -p "$HOME/.claude" "$WORK/stub"
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$WORK/bin/node"; cp "$WORK/bin/node" "$WORK/bin/make"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" "$WORK/bin/node" "$WORK/bin/make"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P with adapter $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir> <verify of T1>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' "$2" > "$1/$SLUG/plan.md"
}
approve_spec() {
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
place() {  # place <mock>: a scratch kit and checkout of that mock with an approved spec and a run; sets A, P, R
  local m=$1 r
  mkdir -p "$WORK/kits/$m"
  cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  A="$WORK/kits/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga"
  fi
  hw preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes the run" 0
}
gate() {  # gate <command>: the gate's decision (allow, deny, or what it printed instead) in $out
  local a
  a=$(jq -cn --arg c "$1" --arg d "$R" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | env KIT_ADAPTER="$A" "$GATE" 2>&1)
  if (( SHOW )); then printf '\n$ gate %s  (in %s)\n%s\n' "$1" "$R" "$a"; fi
  out=$(jq -r '.hookSpecificOutput.decision.behavior // "none"' <<<"$a" 2>/dev/null) || out="(not JSON) $a"
  [[ -n "$out" ]] || out="(no answer) $a"
}

WANT_LINE=$(printf '%-42s %-10s %s' "$CMD" sandboxed "$SANDBOXED")
for m in web workspace; do
  place "$m"
  ov="$P/.agent/hawthorne/settings.json" tsv="$P/.agent/hawthorne/dry-run.tsv"

  # ---- The dry run ---------------------------------------------------------------------------------------------------
  hw dry-run
  code "fixture ($m): the dry run" 0
  dry=$out
  out=$(grep -F "$CMD" <<<"$dry")
  eq "R8 ($m): the dry run lists $CMD once, sandboxed" "$out" "$WANT_LINE"
  out=$(awk '/^kit-status decision add x --file f / { print prev; exit } { prev = $0 }' <<<"$dry")
  eq "R8 ($m): right above kit-status decision add x --file f" "$out" "$WANT_LINE"
  # dry-run.tsv has no example column: the lines above show the example, this one the rule body.
  out=$(awk -F'\t' -v c="$CMD" 'index($0, c) { print $1 "|" $2 "|" $4 }' "$tsv")
  eq "R8 ($m): its row's rule body, outcome and reason" "$out" "$CMD|sandboxed|the brief format"

  # ---- The written overlay -------------------------------------------------------------------------------------------
  hw overlay
  code "fixture ($m): the overlay is written" 0
  rules=$(jq -r '.permissions.allow[]' "$ov" 2>&1)
  out=$rules
  eq "R8 ($m): the overlay holds $RULE once" "$(grep -cxF -- "$RULE" <<<"$rules")" 1
  if [[ "$m" == web ]]; then own=("${RULES_WEB[@]}"); else own=("${RULES_WORKSPACE[@]}"); fi
  want=$(printf '%s\n' "${RULES_091[@]}" "${own[@]}" | LC_ALL=C sort)
  rest=$(grep -vxF -- "$RULE" <<<"$rules" | LC_ALL=C sort)
  eq "R8 ($m): every other rule is one 0.9.1 wrote, and none is gone" "$rest" "$want"

  # ---- The gate, with the overlay as written ---------------------------------------------------------------------------
  gate 'kit-status decision list x'
  eq "control ($m): the gate allows a command 0.9.1's overlay allowed" "$out" allow
  gate "$CMD"
  eq "R8 ($m): the gate allows $CMD" "$out" allow
  for c in "${DENY[@]}"; do
    gate "$c"
    eq "R8 ($m): the gate denies $c" "$out" deny
  done
done

finish
