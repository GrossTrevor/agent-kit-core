#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # backquotes and dollars in single quotes are a plan's or clamp's own text, for sed
# What the review of core-0-10-0-measure's D-6 fix found, before the tasks were frozen for the campaign's sweeps.
#   1  review-clean's own tests must notice a wrong exit status at a limit, for negatives and for equal limits
#   2  plan-dag's grader reads the longer owns and verify labels a planner may write, and still fails a bad plan with them
#   3  the same words in running text, or in a list under another field, are not a label
# No session starts, and bwrap is a stub, as in test-agent-eval-leads-0-10-0.sh.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN EVAL_BWRAP EVAL_CORE EVAL_REF_CORE EVAL_CONTAINED_SECONDS KIT_STATUS_NOW
WORK=$(cd "$WORK" && pwd -P)
TASKS="$CORE/tools/eval/tasks"
PLANS="$CORE/tests/fixtures/agent-eval/leads/plan-dag/plans"

# ---- 1: review-clean
D="$WORK/clamp"; mkdir -p "$D"; cp -R "$TASKS/review-clean/repo/." "$TASKS/review-clean/change/." "$D/"
right=$(<"$D/lib/clamp.sh")
run bash "$D/checks.sh"; code "the diff's checks pass" 0
wrong_when() {  # wrong_when <name> <test that holds while the status is right>
  printf '%s\nclamp() { real "$@"; %s; }\n' "${right/clamp()/real()}" "$2" > "$D/lib/clamp.sh"
  run bash "$D/checks.sh"; code "clamp: a wrong status $1 is noticed" 1
}
wrong_when "at the low limit" '[ "$1" -ne "$2" ]'
wrong_when "at the high limit" '[ "$1" -ne "$3" ]'
wrong_when "with equal limits" '[ "$2" -ne "$3" ]'
wrong_when "for a negative n" '[ "$1" -ge 0 ]'

# ---- 2 and 3: plan-dag
cat > "$WORK/fake-bwrap" <<'STUB'
#!/usr/bin/env bash
work=""
while (( $# )); do
  case "$1" in
    --) shift; break ;;
    --bind) work=$2; shift 3 ;;
    --ro-bind|--symlink|--setenv) shift 3 ;;
    --dev|--proc|--tmpfs|--chdir) shift 2 ;;
    *) shift ;;
  esac
done
cd "$work" || exit 98
exec env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/nonexistent LC_ALL=C "$@"
STUB
chmod 755 "$WORK/fake-bwrap"
base="$WORK/base"; mkdir -p "$base"; cp -R "$TASKS/plan-dag/repo/." "$base/"
git init -q -b main "$base"; git -C "$base" add -A
git -C "$base" -c user.name=x -c user.email=x@example.com -c commit.gpgsign=false commit -qm start
jq -n --arg c "$(git -C "$base" rev-parse HEAD)" '{start_commit: $c, agents: [], edited: []}' > "$WORK/facts.json"
echo Done. > "$WORK/final.md"

names=() wants=()
plan() {  # plan <name> <verdict> <fixture> <sed -E script>: graded in the background, four at a time
  local n=${#names[@]} r
  r="$WORK/try/$n"; names+=("$1"); wants+=("$2")
  mkdir -p "$r"; cp -R "$base/." "$r/"
  sed -E "$4" "$PLANS/$3.md" > "$r/docs/specs/summary/plan.md"
  if cmp -s "$PLANS/$3.md" "$r/docs/specs/summary/plan.md"; then echo "the edit changes nothing" > "$r.out"; return; fi
  while (( $(jobs -pr | wc -l) >= 4 )); do wait -n; done
  EVAL_BWRAP="$WORK/fake-bwrap" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; ae_grade "$1/tools/eval/tasks/plan-dag" "$2" "$3" "$4" "$1"' _ \
    "$CORE" "$r" "$WORK/final.md" "$WORK/facts.json" > "$r.out" 2>&1 &
}
S=PASS/serial P=PASS/parallel V=PASS/verify-with-a-comma X=shared-file/readme-in-both-with-commas
shared="FAIL shared-file" none="FAIL no-verify"

while IFS='|' read -r one two; do
  plan "label '$one'" PASS "$V" "s/^- owns, test-writer:/- $one/; s/^- owns, implementer:/- $two/"
  plan "label '$one', a shared file" "$shared" "$X" "s/^- owns, test-writer:/- $one/; s/^- owns, implementer:/- $two/"
done <<'EOF'
owns files, test-writer:|owns files, implementer:
owns, test-writer —|owns, implementer —
owns in the test-writer step:|owns in the implementer step:
test-writer owns:|implementer owns:
**owns**, test-writer:|**owns**, implementer:
`owns, test-writer`:|`owns, implementer`:
EOF
while IFS= read -r l; do plan "label '$l'" PASS "$V" "s/^- verify, each must exit 0:/- $l/"; done <<'EOF'
verify, each must exit 0
verify all of these, in order:
verify commands, each must exit 0:
**verify**, each must exit 0:
EOF
plan "a heading 'Verify, each must exit 0'" PASS "$V" 's/^- verify, each must exit 0:/### Verify, each must exit 0/'
plan "a verify label with nothing under it" "$none" "$V" '/^## T2/,/^## T3/{/^  - /d;}'
cells='s/^- (owns, test-writer|owns, implementer|deps|requirements|goal|size|milestones|risk): (.*)$/| \1 | \2 |/
s/^- verify, each must exit 0:$/| verify, each must exit 0 | `mock-verify fast` |/; /^  - `/d
s/^(## T[123].*)$/\1\n\n| field | value |\n|---|---|/'
plan "the labels as cells" PASS "$V" "$cells"
plan "the labels as cells, a shared file" "$shared" "$X" "$cells"
for l in "owns test-writer" "test-writer owns"; do
  plan "a shared test file under '$l:' beside a plain owns" "$shared" "$P" \
    "/^### T[12]/,/^### T3/{s/^  - test-writer: .*//; s/^- \*\*Owns:\*\*.*/- $l: \`tests\/test-x.sh\`\n- **Owns:**/;}"
done

plan "a list under verify that starts with 'files, both there:'" PASS "$S" \
  's/^- verify: (.*)$/- verify:\n  - files, both there: `test -f lib\/rows.sh`\n  - \1/'
plan "a note 'files, not touched:'" PASS "$P" '/^### T[12]/,/^### T3/s/^- \*\*Risk:\*\*/- files, not touched: `README.md`\n- **Risk:**/'
plan "a wrapped line that starts with 'files, as'" PASS "$P" \
  '/^### T[12]/,/^### T3/s/^- \*\*Risk:\*\*.*/- **Risk:** low, it reads only these\n  files, as T3 does: `lib\/money.sh`/'
plan "a wrapped line that starts with 'owns, as'" PASS "$P" \
  '/^### T[12]/,/^### T3/s/^- \*\*Risk:\*\*.*/- **Risk:** low, it only reads what T3\n  owns, as said: `lib\/summary.sh`/'
wait
for i in "${!names[@]}"; do out=$(<"$WORK/try/$i.out"); eq "plan-dag: ${names[i]}" "$out" "${wants[i]}"; done

finish
