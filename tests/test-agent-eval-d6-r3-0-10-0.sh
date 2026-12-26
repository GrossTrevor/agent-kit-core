#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # backquotes and dollars in single quotes are a plan's or clamp's own text, for sed
# What the third review of core-0-10-0-measure's D-6 fix found: a line that names another task as a file's owner is no claim
# to it, in plan-dag's grader, and a real shared file beside such a line still fails.
# No session starts, and bwrap is a stub, as in test-agent-eval-leads-0-10-0.sh.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN EVAL_BWRAP EVAL_CORE EVAL_REF_CORE EVAL_CONTAINED_SECONDS KIT_STATUS_NOW
WORK=$(cd "$WORK" && pwd -P)
TASKS="$CORE/tools/eval/tasks"
PLANS="$CORE/tests/fixtures/agent-eval/leads/plan-dag/plans"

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
P=PASS/parallel

note='/^### T[12]/,/^### T3/s/^- \*\*Risk:\*\*/'
for l in "Owned by T4:" "**Owned by T4:**" "owned by a later task:" "another task owns:" "later tasks own:"; do
  plan "a note '$l'" PASS "$P" "$note- $l \`README.md\`\n- **Risk:**/"
done
plan "a shared file beside such a note" "FAIL shared-file" "$P" \
  "$note- owned by T4: \`docs\/x.md\`\n- test-writer owns: \`tests\/test-x.sh\`\n- **Risk:**/"
plan "a shared file under 'owned by test-writer:'" "FAIL shared-file" "$P" "$note- owned by test-writer: \`tests\/test-x.sh\`\n- **Risk:**/"
wait
for i in "${!names[@]}"; do out=$(<"$WORK/try/$i.out"); eq "plan-dag: ${names[i]}" "$out" "${wants[i]}"; done

finish
