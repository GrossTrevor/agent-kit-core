#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and markdown backticks
# core-0-10-0-owner T4 (B-179; R14, R15, R19; D-7 B): the review path, and a missing review in the morning report.
# Both mocks, each built once with the real commands: alpha ships on a stage's branch (init --ship), beta on
# <prefix><slug>, one done task each. .agent/ is snapshotted and put back before each case.
# - R15: `hawthorne next`'s `spec` action for a complete spec on a stage's branch ends with "review", the path that
#   `hawthorne spec` reads: REVIEW_PATHS with the stage's branch, or the status file's link. One line of JSON, nothing on
#   stderr. Pinned, byte for byte as 0.9.1: <prefix><slug>, no ship branch recorded, complete: false, a task, a stop.
# - R14: a whole spec that finishes with no review is in the run file's top-level .reviews_missing (slug to path), and is
#   an item (a `###` heading naming the spec) under "Needs you", with the path and the branch; also a spec the run
#   covers in part, as a stage's is. Not one with a review, whatever its verdict, and not a --partial finish. A review
#   found on a later finish takes both away, and a refusal takes the item away: the spec isn't finished then.
# - "Nothing is parked." stays beside the item. The spec's record, its two output lines and its phase are as 0.9.1.
# - R19: in a workspace the item names every repo that has the branch, and no other.
# What the item says beyond that is left open. A report takes over a second, so each one serves several cases, and the
# mocks run side by side. Synthetic data only; no history of this repo needed; no timing. SHOW=1 prints each command's
# output, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C
unset HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW KIT_STATUS_FROM_HAWTHORNE
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REVIEW_PATHS AGENT_REVIEWER RISK_REPORT_FILE GIT_DIR GIT_WORK_TREE
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
ESC=$'\033'
bail() { echo "Bail out! $*"; exit 2; }

export HAWTHORNE_BACKEND=nohup HAWTHORNE_NOTIFY="$WORK/bin/notify"
mkdir -p "$HOME/.claude"
printf '%s\n' '#!/usr/bin/env bash' 'cat > /dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ----------------------------------------------------------------------------------------------------------
NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, a minute later each time; stdout alone in $SCR/stdout, stderr in $SCR/stderr
  NOW=$((NOW + 60))
  (cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" > "$SCR/stdout" 2> "$SCR/stderr"); rc=$?
  out=$(cat "$SCR/stdout" "$SCR/stderr")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
must() { "$@"; [[ "$rc" == 0 ]] || bail "$* ($M): $out"; }
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
wrap() { local s=$1; shift; hw spec "$s" "done" --verify-line "$VL" "$@"; }  # wrap <slug> [flags...]
phase() { jq -r .phase "$P/.agent/status/$1.json" 2>&1; }
edit_run() { { jq --arg b "$STAGE" "$1" "$RJ" > "$SCR/edit.json" && cp "$SCR/edit.json" "$RJ"; } || bail "can't edit the run file: $1"; }
reset() { rm -rf "$P/.agent"; cp -a "$SNAP" "$P/.agent" || bail "can't restore .agent ($M)"; }
review() { mkdir -p "$(dirname "$P/$1")"; printf '%s\n' "$2" > "$P/$1"; }  # review <path> <line 1>
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
missing() { jq -r --arg s "$1" '(.reviews_missing // {})[$s] // "none"' "$RJ" 2>&1; }  # missing <slug>: the recorded path
says() {  # says <label> <literal>: `next` prints exactly that line, and nothing on stderr
  hw next; code "$1: exit 0" 0
  printf '%s\n' "$2" > "$SCR/wanted"
  if cmp -s "$SCR/wanted" "$SCR/stdout"; then ok; else out+=$'\n'"wanted: $2"; bad "$1: that line, byte for byte"; fi
  eq "$1: nothing on stderr" "$(cat "$SCR/stderr")" ""
}
names() {  # names <label> <path>: `next` offers alpha, complete, with exactly that review path
  says "$1" "$(jq -cn --arg b "$STAGE" --arg p "$2" '{action: "spec", spec: "alpha", ship: $b, complete: true, review: $p}')"
}
needs() {  # needs <label>: the report, in $REPORT, and its "Needs you", in $NEEDS
  hw report; code "$1: the report" 0
  REPORT=$out NEEDS=$(awk '/^## Needs you$/ {on = 1; next} on && /^## / {exit} on' <<<"$out")
}
item() {  # item <slug>: the `###` items of $NEEDS whose heading names that spec and that speak of a review
  awk -v s="$1" '
    function flush() { if (head ~ ("(^|[^A-Za-z0-9_-])" s "([^A-Za-z0-9_-]|$)") && tolower(text) ~ /review/) printf "%s", text; head = text = "" }
    /^### / {flush(); head = $0}
    head != "" {text = text $0 "\n"}
    END {flush()}' <<<"$NEEDS"
}
listed() {  # listed <label> <slug> <path> <branch>: one item for it, in the last report
  local i rest; i=$(item "$2")
  out=$NEEDS; if [[ "$(grep -c '^### ' <<<"$i")" == 1 ]]; then ok; else bad "$1: one item for $2 under Needs you"; fi
  out=$i; hasF "$1: the item has the path it looked for" "$3"
  # The path can hold the branch's name, so it's taken out before the branch is looked for.
  rest=${i//"$3"/@PATH@}; out=$rest
  if grep -qE -- "(^|[^A-Za-z0-9_/.-])${4//./\\.}([^A-Za-z0-9_/-]|\$)" <<<"$rest"; then ok; else bad "$1: the item names the branch to review, $4"; fi
}
unlisted() { out=$NEEDS; if [[ -z "$(item "$2")" ]]; then ok; else bad "$1: no item for $2"; fi; }  # unlisted <label> <slug>
nothing_parked() { out=$NEEDS; has "$1: the report says that nothing is parked" '^Nothing is parked\.$'; }
as_before() {  # as_before <label> <slug> <evidence or ->: the spec's whole record is the one 0.9.1 leaves
  local want
  want=$(jq -S --arg s "$2" --arg e "$3" --arg l "$VL" '.specs[] | select(.slug == $s) | . + {finished: true, verify_line: $l,
    evidence: (if $e == "-" then null else $e end), level: null, change_report: null, partial: false}' "$SNAP/hawthorne/run-$RUN.json")
  eq "$1: the spec's record is 0.9.1's" "$(jq -S --arg s "$2" '.specs[] | select(.slug == $s)' "$RJ")" "$want"
}

# ---- Each mock, built once --------------------------------------------------------------------------------------------
setup() {  # setup <web|workspace>: M, P, A, R, PRE, VL, RJ, RUN, SCR, SNAP, the branches and the paths
  local s sd r b
  M=$1 P="$WORK/$1" A="$CORE/tests/mocks/$1/kit/adapter.conf" SCR="$WORK/$1-tmp"
  export STUB_DIR="$WORK/$1-stub" STUB_LOG="$WORK/$1-stub.log"; mkdir -p "$SCR" "$STUB_DIR"
  if [[ "$M" == web ]]; then
    R=$P PRE=ship/ VL="VERIFY fast: PASS (1 steps)" sd=docs/specs
    new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    R="$P/src/pkga" PRE=feature/ VL="ws-verify quick: OK (2 repos)" sd=specs
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
  fi
  STAGE="${PRE}camp-s2-alpha" PLAIN="${PRE}beta"
  RPA=".agent/review/$STAGE.md" RPB=".agent/review/$PLAIN.md"
  for s in alpha beta; do
    mkdir -p "$P/$sd/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$P/$sd/$s/requirements.md"
    printf '# Plan\n\n## Tasks\n### T1\n- goal: one part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | one part |\n' > "$P/$sd/$s/plan.md"
    ks init "$s"; ks sync "$s"; ks set "$s" phase approved
  done
  if [[ "$M" == web ]]; then { git -C "$P" add .kit docs && git -C "$P" commit -q -m "kit and specs"; } || bail "commit in $P"; fi
  must hw preflight alpha beta
  must hw init alpha beta --ship "alpha=$STAGE" --budget 1h --delegation-file "$WORK/deleg.md" --heartbeat 0
  RUN=$(cat "$P/.agent/hawthorne/current") RJ="$P/.agent/hawthorne/run-$RUN.json"
  for s in alpha beta; do
    b=$PLAIN; [[ "$s" == beta ]] || b=$STAGE
    { git -C "$R" switch -q -c "task/$s-T1" trunk && printf 'work\n' > "$R/$s.txt" && git -C "$R" add "$s.txt" \
      && git -C "$R" commit -q -m "feat(T1): $s" && git -C "$R" branch "$b" && git -C "$R" switch -q trunk; } || bail "branches in $R"
    must hw task "$s" T1 start
    must hw task "$s" T1 "done" --branch "task/$s-T1" --verify-line "$VL"
    ks set "$s" phase review
  done
  rm -f "$P/.agent/change-report.md"
  SNAP="$WORK/snap-$M"; cp -a "$P/.agent" "$SNAP" || bail "can't snapshot .agent ($M)"
}
PARKED='.status = "parked" | .parked = {kind: "hand", d: null, waiting: "You: ask the ops team", command: null, log: null}'

# ---- R15 --------------------------------------------------------------------------------------------------------------
next_says() {
  local l f
  reset; names "R15 ($M, a stage's branch)" "$RPA"
  review "$RPA" approve; names "R15 ($M, the review is there)" "$RPA"
  edit_run '.specs[0].scoped = true | .campaign = {name: "camp", stage: "s2"}'; names "R15 ($M, a campaign's stage)" "$RPA"
  ks set alpha link review .agent/review/mine.md; names "R15 ($M, linked)" .agent/review/mine.md
  ks set alpha link review "$WORK/ext/$M.md"; names "R15 ($M, an absolute link)" "$WORK/ext/$M.md"
  f='.agent/review/a "b" \c $(touch pwned).md'; ks set alpha link review "$f"; names "R15 ($M, quotes and a backslash in the link)" "$f"
  if [[ -e "$P/pwned" ]]; then bad "R15 ($M): a path is never run"; else ok; fi
  ks set alpha link review ".agent/review/${ESC}[31mred"$'\a\nnext.md'; hw next; l="R15 ($M, control characters in the link)"
  code "$l: exit 0" 0
  eq "$l: one line" "$(wc -l < "$SCR/stdout" | tr -d ' ')" 1
  eq "$l: JSON, with a path and no control character but a newline" \
    "$(jq -c '[.action, (.review | type), (.review // "" | test("[\u0000-\u0009\u000b-\u001f\u007f]"))]' "$SCR/stdout" 2>&1)" '["spec","string",false]'
  eq "$l: nothing on stderr" "$(cat "$SCR/stderr")" ""
  reset; rm -f "$P/.agent/status/alpha.json"; names "R15 ($M, no status file)" "$RPA"
  # Two REVIEW_PATHS: the first that exists, else the first, as `hawthorne spec` looks.
  mkdir -p "$WORK/kit-$M"; cp -R "$CORE/tests/mocks/$M/kit" "$WORK/kit-$M/" || bail "can't copy the $M kit"
  printf 'REVIEW_PATHS=.agent/review/{slug}-first.md\nREVIEW_PATHS=.agent/review/{branch}.md\n' >> "$WORK/kit-$M/kit/adapter.conf"
  A="$WORK/kit-$M/kit/adapter.conf"
  reset; names "R15 ($M, two paths, neither there)" .agent/review/alpha-first.md
  review "$RPA" approve; names "R15 ($M, two paths, the second there)" "$RPA"
  A="$CORE/tests/mocks/$M/kit/adapter.conf"

  # Pinned: 0.9.1's bytes
  reset; edit_run '.specs[0].finished = true'
  says "D-7 ($M, <prefix><slug>)" "{\"action\":\"spec\",\"spec\":\"beta\",\"ship\":\"$PLAIN\",\"complete\":true}"
  ks set beta link review .agent/review/mine.md
  says "D-7 ($M, <prefix><slug>, linked)" "{\"action\":\"spec\",\"spec\":\"beta\",\"ship\":\"$PLAIN\",\"complete\":true}"
  reset; edit_run 'del(.specs[0].ship)'
  says "D-7 ($M, no ship branch recorded)" '{"action":"spec","spec":"alpha","ship":null,"complete":true}'
  reset; edit_run ".tasks += [.tasks[0] | .id = \"T2\" | $PARKED]"
  says "R15 ($M, complete: false on a stage's branch)" "{\"action\":\"spec\",\"spec\":\"alpha\",\"ship\":\"$STAGE\",\"complete\":false}"
  reset; edit_run '.tasks[0].status = "pending" | .base_sha = null'
  says "R15 ($M, a task on a stage's branch)" "{\"action\":\"task\",\"spec\":\"alpha\",\"ship\":\"$STAGE\",\"from\":null,\"start\":null,\"task\":\"T1\",\"goal\":\"one part\",\"verify\":\"true\",\"attempt\":1,\"of\":3,\"resuming\":false}"
  reset; edit_run '.specs[].finished = true'
  says "R15 ($M, a stop)" '{"action":"stop","reason":"all-done","then":"Finish the step you are on, commit what passed, then end your turn. The supervisor writes the report."}'
}

# ---- R14, R19 ---------------------------------------------------------------------------------------------------------
found_later() {  # both specs finish whole with no review, which then turns up
  local l="R14 ($M, no review)"
  reset; wrap alpha; code "$l: exit 0" 0
  eq "$l: the two lines are 0.9.1's" "$out" "No review found for alpha (looked for $RPA), so it's finished without one.
alpha wrapped up. Next: hawthorne next"
  eq "$l: .reviews_missing has the path" "$(missing alpha)" "$RPA"; as_before "$l" alpha -
  eq "$l: the phase is verified, as 0.9.1" "$(phase alpha)" verified
  needs "$l"; listed "$l" alpha "$RPA" "$STAGE"; unlisted "$l, not wrapped up yet" beta; nothing_parked "$l"
  if [[ "$M" == workspace ]]; then
    out=$(item alpha); has "R19 (the branch in one repo): it is named" '(^|[^a-z])pkga([^a-z]|$)'
    hasnt "R19 (the branch in one repo): the other isn't" 'pkgb'
    git -C "$P/src/pkgb" branch "$STAGE" trunk || bail "a branch in pkgb"
  fi
  wrap beta; needs "$l, both specs"
  eq "$l, both specs: .reviews_missing" "$(jq -cS '.reviews_missing' "$RJ")" "$(jq -cSn --arg a "$RPA" --arg b "$RPB" '{alpha: $a, beta: $b}')"
  listed "$l, the first of two" alpha "$RPA" "$STAGE"; listed "$l, on <prefix><slug>" beta "$RPB" "$PLAIN"
  if [[ "$M" == workspace ]]; then
    out=$(item alpha); has "R19 (the branch in both repos): the first is named" '(^|[^a-z])pkga([^a-z]|$)'
    has "R19 (the branch in both repos): and the second" '(^|[^a-z])pkgb([^a-z]|$)'
    out=$(item beta); hasnt "R19 (another spec's branch, in one repo): only that one" 'pkgb'
  fi
  # A review for one of them, found on a later finish
  review "$RPA" approve; wrap alpha; needs "$l, then approved"
  eq "$l, then approved: the key is gone" "$(missing alpha)" none; unlisted "$l, then approved" alpha; as_before "$l, then approved" alpha -
  eq "$l, then approved: the other spec's stays" "$(missing beta)" "$RPB"; listed "$l, the other spec" beta "$RPB" "$PLAIN"
  # And one that doesn't approve: refused once, then finished as not ready
  review "$RPB" fix-needed; wrap beta; code "$l, then fix-needed: refused" 2
  needs "$l, then fix-needed"; unlisted "$l, then fix-needed: not finished, and its review was found" beta
  wrap beta; code "$l, then fix-needed twice: finished" 0; needs "$l, then fix-needed twice"
  eq "$l, then fix-needed twice: the key is gone" "$(missing beta)" none; unlisted "$l, then fix-needed twice" beta
  nothing_parked "$l, all found"
}
other_finishes() {
  local l v ev=.agent/evidence/alpha.md
  # The phase, as 0.9.1, with evidence
  for v in 'READY|handoff' 'NOT READY: no tests|verified'; do
    l="R14 ($M, evidence ${v%|*})"; reset; review "$ev" "${v%|*}"; wrap alpha --evidence "$ev"
    eq "$l: .reviews_missing has the path" "$(missing alpha)" "$RPA"; as_before "$l" alpha "$ev"
    eq "$l: the phase is 0.9.1's" "$(phase alpha)" "${v#*|}"
  done
  # A review with any verdict isn't missing
  l="R14 ($M, a review from the start)"; reset; review "$RPA" 'spec-question: is R3 right?'; review "$RPB" approve
  wrap alpha; code "$l, a question: exit 0" 0; wrap beta; code "$l, approved: exit 0" 0; needs "$l"
  eq "$l, a question: .reviews_missing hasn't it" "$(missing alpha)" none; unlisted "$l, a question" alpha
  eq "$l, approved: .reviews_missing hasn't it" "$(missing beta)" none; unlisted "$l, approved" beta
  # A --partial finish reads no review. Beside it, a link to a file that isn't there; the last path looked for is kept.
  l="R14 ($M, --partial)"; reset; wrap alpha --partial; code "$l: exit 0" 0
  ks set beta link review .agent/review/moved.md; wrap beta
  eq "R14 ($M, a dead link): .reviews_missing has the link" "$(missing beta)" .agent/review/moved.md
  ks set beta link review .agent/review/gone.md; wrap beta
  eq "R14 ($M, another dead link): the last path it looked for" "$(missing beta)" .agent/review/gone.md
  needs "$l"; eq "$l: .reviews_missing hasn't it" "$(missing alpha)" none; unlisted "$l" alpha
  listed "R14 ($M, a dead link)" beta .agent/review/gone.md "$PLAIN"
  # A spec the run covers in part, as a stage's is; its branch gone by the morning; beside a parked task.
  l="R14 ($M, a stage that covers part of a spec, beside a parked task)"; reset
  edit_run ".specs[0].scoped = true | (.tasks[] | select(.slug == \"beta\")) |= ($PARKED)"; wrap alpha
  eq "$l: .reviews_missing has the path" "$(missing alpha)" "$RPA"; eq "$l: the phase stays" "$(phase alpha)" review
  git -C "$R" branch -q -m "$STAGE" kept || bail "rename the branch"
  [[ "$M" == web ]] || git -C "$P/src/pkgb" branch -q -m "$STAGE" kept || bail "rename the branch in pkgb"
  needs "$l"; listed "$l, its branch gone" alpha "$RPA" "$STAGE"
  out=$NEEDS; has "$l: the parked task is there" '^### beta T1: one part$'; hasnt "$l: something is parked" 'Nothing is parked'
}
report_text() {  # what the run file holds can't add a heading or a control character to the report
  local l="R14 ($M, control characters)"
  reset; ks set alpha link review ".agent/review/${ESC}[31mred"$'\a\n## Injected\n### Injected.md'; wrap alpha
  edit_run '.specs[0].ship = $b + "\u0007\n## Injected\n### Injected"'
  needs "$l"; out=$(item alpha); hasF "$l: the item is there" .agent/review/
  out=$REPORT; hasnt "$l: no line of its own" '^#+ Injected'
  if grep -q '[[:cntrl:]]' < <(tr -d '\n\t\200-\377' <<<"$REPORT"); then bad "$l: no control character"; else ok; fi
}

suite() {  # suite <mock>: in a background shell of its own, so its totals go through a file
  pass=0 fail=0
  setup "$1"
  next_says; found_later; other_finishes; report_text
  echo "$pass $fail" > "$WORK/$1.totals"
}
for m in web workspace; do suite "$m" > "$WORK/$m.out" 2>&1 & done
wait
for m in web workspace; do
  cat "$WORK/$m.out"
  if read -r p f 2>/dev/null < "$WORK/$m.totals"; then pass=$((pass + p)) fail=$((fail + f))
  else out="no totals"; bad "the $m suite ran to its end"; fi
done
finish
