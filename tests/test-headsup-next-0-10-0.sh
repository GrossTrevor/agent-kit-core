#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, stub scripts and hostile values meant literally
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-headsup T2 (R10-R17, R25, R27): what the lead sees of a heads-up, and what a hold does, on both mocks.
#   - each row of design.md's two state tables, for `next` and for `task … start`, with a twin one change apart.
#   - R10: `headsups` on a task and on a spec action, last in the JSON; never on a stop or a checkpoint.
#   - R11: shown_at is written once, by a call that has this run's HAWTHORNE_RUN, and a failed write never stops `next`.
#   - R12: with no heads-up, `next`, `task start`, `status` and the run file against text that this test holds.
#   - R14: a held start is exit 3 and changes nothing, also when the hold lands while the start waits for the lock.
#   - R15, R16: partial wrap-up, then all-parked; a held task stays pending in the run file and in kit-status.
#   - R17: a list that can't be read holds everything pending. So does an entry without its hold, shown_at or
#     released_at key: the script always writes all three.
#   - headsup.sh missing, empty or cut: `next` answers nothing, `start` starts nothing, a session's record is kept.
#   - the session record and the supervisor, with a stub lead: whole runs, a stall, a resume.
# The report, `status` and `resume` with a heads-up have their own test. R19's property is test-headsup-prop-0-10-0.sh.
# A case that needs a read-only folder is skipped as root, and says so. HU_CASES picks cases by name.
# Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW DECISION_JUDGE_CMD GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED
unset MOAB_STAGE_RUN CLAUDE_PROJECT_DIR AGENT_ISOLATION GUARD_HOOK RUN_FOLD_FIXUPS KIT_NAME
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC CORE
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
umask 022
HW="$CORE/bin/hawthorne"
ID=20261221T010000Z NOW=1893456000 AT=2030-01-01T00:00:00Z
JOBS=4 LIVE=$$
mkdir -p "$WORK/res" "$WORK/c" "$HOME/.claude" || exit 2
cleanup() {
  local f
  for f in "$WORK"/night-*/*/.agent/hawthorne/pid; do if [[ -f "$f" ]]; then kill "$(cat "$f")" 2>/dev/null; fi; done
  return 0
}
trap cleanup EXIT

# ---- The stub lead -----------------------------------------------------------------------------------------------------
# Session n runs $STUB_DIR/plan-<n>, or with none works as a lead does: it asks `next`, starts and finishes the task or
# wraps up the spec, and ends its turn on anything else. Its answers are in call-<n>.next. It ends with a stop-said
# result. Past 8 sessions it stops the run, so a wrong loop ends.
CLI="clau""de"
cat > "$WORK/bin/$CLI" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools --json-schema <schema>"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.next' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
: > "$me.next"
change() { jq "$@" "$RJ" > "$me.tmp" && cp "$me.tmp" "$RJ.stub" && mv "$RJ.stub" "$RJ"; }
lead() {
  local i ans s t p
  for (( i = 0; i < 20; i++ )); do
    ans=$("$CORE/bin/hawthorne" next 2>>"$me.err"); printf '%s\n' "$ans" >> "$me.next"
    s=$(jq -r .spec <<<"$ans"); t=$(jq -r .task <<<"$ans")
    case "$(jq -r .action <<<"$ans")" in
      task) "$CORE/bin/hawthorne" task "$s" "$t" start >> "$me.err" 2>&1 || return 0
        change --arg t "$t" '.tasks |= map(if .id == $t then .status = "done" else . end)' ;;
      spec) p=(); [[ "$(jq -r .complete <<<"$ans")" == true ]] || p=(--partial)
        "$CORE/bin/hawthorne" spec "$s" "done" --verify-line "$VLINE" "${p[@]}" >> "$me.err" 2>&1 || return 0 ;;
      *) return 0 ;;
    esac
  done
}
if (( n > 8 )); then printf 'stopped\n' > .agent/hawthorne/stop
elif [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"
else lead; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: [],
  structured_output: {outcome: "stop-said", summary: "Nothing left.", tasks: []}}'
sleep 0.2  # so the stream has the event on disk before the session counts as ended
EOF
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/codex"
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
for t in "$CLI" codex; do
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
cd "$WORK" || exit 2

# ---- Cases, a few at a time --------------------------------------------------------------------------------------------
NJ=0
par() {  # par <function> <args...>: one case in a subshell; its output and totals go to files
  NJ=$((NJ + 1))
  while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
  {
    trap - EXIT
    pass=0 fail=0 CN=$NJ NCO=0
    "$@"
    printf '%s %s\n' "$pass" "$fail" > "$WORK/res/$CN.sum"
    [[ -n "${KEEP:-}" ]] || rm -rf "$WORK/c/$CN."*
  } > "$WORK/res/$NJ.out" 2>&1 &
}
collect() {
  local n p f
  wait
  for (( n = 1; n <= NJ; n++ )); do
    cat "$WORK/res/$n.out"
    if read -r p f 2>/dev/null < "$WORK/res/$n.sum"; then pass=$((pass + p)) fail=$((fail + f))
    else out=$(tail -n 5 "$WORK/res/$n.out"); bad "case $n ended before its last check"; fi
  done
}

# ---- Checkouts and runs ------------------------------------------------------------------------------------------------
# The run: alpha has T1 done, T2 and T3 pending, and T4, which needs T3. beta has one pending task.
run_file() {  # run_file <branch prefix> <base sha>
  jq -n --arg id "$ID" --arg pre "$1" --arg base "$2" '
    def t($s; $i; $st; $d): {slug: $s, id: $i, goal: "goal of \($s) \($i)", size: "S", deps: $d, verify: "true", status: $st,
      attempts: 0, failures: [], parked: null, branch: null, verify_line: null, started: null, finished: null};
    def s($n): {slug: $n, title: $n, ship: "\($pre)\($n)", from: null, scoped: false, finished: false, verify_line: null,
      evidence: null, level: null, change_report: null, partial: false};
    {schema: 1, id: $id, created: "2026-12-21T01:00:00Z", base: "trunk", base_sha: $base, refs_sha: null,
     approved: {sha: "synthetic", at: "2026-12-21T01:00:00Z", in_claude_code: false}, campaign: null, budget_seconds: 3600,
     used_seconds: 0, retries: 3, max_usd: null, spent_usd: 0, heartbeat_seconds: 7200, delegation: "## May decide\nnaming",
     specs: [s("alpha"), s("beta")],
     tasks: [t("alpha"; "T1"; "done"; []), t("alpha"; "T2"; "pending"; []), t("alpha"; "T3"; "pending"; []),
             t("alpha"; "T4"; "pending"; ["T3"]), t("beta"; "T1"; "pending"; [])],
     pinned: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: 1893455000,
     session: null, restarts: 0, safety: null, log: [{at: "2026-12-21T01:00:00Z", text: "run created"}]}'
}
spec() {  # spec <specs dir> <slug> <tasks> <verify>: an approved spec whose T4 needs T3
  local i d
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  {
    printf '# Plan\n\n## Tasks\n'
    for (( i = 1; i <= $3; i++ )); do printf '### T%s\n- `goal`: step %s\n- `verify`: `%s`\n\n' "$i" "$i" "$4"; done
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for (( i = 1; i <= $3; i++ )); do d=-; (( i != 4 )) || d=T3; printf '| T%s | S | %s | - | step %s |\n' "$i" "$d" "$i"; done
  } > "$1/$2/plan.md"
  for d in "init $2" "sync $2" "set $2 phase approved"; do
    # shellcheck disable=SC2086  # $d is a list of plain words
    "$CORE/bin/kit-status" $d >/dev/null 2>&1 || { echo "Bail out! kit-status $d failed in $PWD"; exit 2; }
  done
}
tree() {  # tree <mock> <dir>: a kit-enabled checkout with both specs; sets p
  local r
  if [[ "$1" == web ]]; then
    p="$2/webapp"; new_git "$p" trunk; mkdir -p "$p/.kit"; printf 'BASE_BRANCH=trunk\n' > "$p/.kit/mock.conf"
    printf '.agent/\n.claude/\n' > "$p/.git/info/exclude"
  else
    p="$2/root"; mkdir -p "$p/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$p/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$p/src/$r" trunk; printf '.claude/worktrees/\n' > "$p/src/$r/.git/info/exclude"; done
    if git -C "$p" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $p is inside a git repo on this machine"; exit 2; fi
  fi
}
place() {  # place <mock>: its checkout with the live run, in $WORK/tpl-<mock>
  local m=$1 p sp pre base
  tree "$m" "$WORK/tpl-$m"
  if [[ "$m" == web ]]; then sp=docs/specs pre=ship/ base=base0; else sp=specs pre=feature/ base=$'pkga base1\npkgb base2'; fi
  cd "$p" || exit 2
  export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf"
  spec "$sp" alpha 4 true; spec "$sp" beta 1 true
  unset KIT_ADAPTER
  if [[ "$m" == web ]]; then git add .kit docs; git commit -qm specs; fi
  mkdir -p .agent/hawthorne || exit 2
  run_file "$pre" "$base" > ".agent/hawthorne/run-$ID.json" || exit 2
  printf '%s\n' "$ID" > .agent/hawthorne/current
  printf '%s\n' "$LIVE" > .agent/hawthorne/pid
  printf '%s\n' '{"permissions": {"allow": []}}' > .agent/hawthorne/settings.json
  cp ".agent/hawthorne/run-$ID.json" "$WORK/run-$m.json"
  cd "$WORK" || exit 2
}
fresh() {  # fresh <mock>: a copy of its checkout becomes the current one
  NCO=$((NCO + 1)); M=$1 C="$WORK/c/$CN.$NCO"
  cp -R "$WORK/tpl-$M" "$C" || exit 2
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then P="$C/webapp" SPD=docs/specs PRE=ship/ VLINE='VERIFY fast: PASS (1 steps)'
  else P="$C/root" SPD=specs PRE=feature/ VLINE='ws-verify quick: OK (2 repos)'; fi
  D="$P" HWD="$P/.agent/hawthorne" J="$P/.agent/hawthorne/run-$ID.json"
  XE=(-u HAWTHORNE_RUN)
}
# Every edit sees these. hu(id; hold; released_at) appends a record as the script writes it.
DEFS='def to($k; $s): .tasks |= map(if "\(.slug)/\(.id)" == $k then .status = $s else . end);
  def T($s; $t): {slug: $s, task: $t};
  def wrapped($s): .specs |= map(if .slug == $s then .finished = true else . end);
  def entry($i; $h; $r): {id: $i, at: "2026-12-21T01:00:00Z", text: "text of \($i)", hold: $h, expect_base_move: false, shown_at: null, released_at: $r};
  def hu($i; $h; $r): .headsups = ((.headsups // []) + [entry($i; $h; $r)]);
  def hu($i; $h): hu($i; $h; null);
  def REL: "2026-12-21T01:30:00Z";
'
edit() {  # edit <filter> [<jq args>...]
  local f=$1; shift
  if ! jq "$@" "$DEFS$f" "$J" > "$C/edit.json" || ! cat "$C/edit.json" > "$J"; then echo "Bail out! can't edit the run file: $f"; exit 2; fi
}
state() { rm -f "$HWD/stop"; cat "$WORK/run-$M.json" > "$J"; edit "$@"; }  # the run file from its start, then the edit
hwx() {  # hwx <args...>: hawthorne from $D with the environment $XE; stdout in $C/so, both in $out, the exit in $rc
  (cd "$D" && env "${XE[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" KIT_STATUS_NOW="$AT" timeout 60 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$D" "$out" "$rc"; fi
  return 0
}
bg() {  # bg <n> <args...>: hawthorne in the background; its stdout and exit in $C/b<n>.so and .rc
  local n=$1; shift
  { (cd "$D" && env "${XE[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" KIT_STATUS_NOW="$AT" timeout 60 "$HW" "$@") > "$C/b$n.so" 2> "$C/b$n.se" </dev/null; echo "$?" > "$C/b$n.rc"; } &
}
bg_read() { cp "$C/b$1.so" "$C/so"; out=$(cat "$C/b$1.so" "$C/b$1.se"); rc=$(cat "$C/b$1.rc"); }
snap() { (cd "$P/.agent" && find hawthorne status -type f ! -name .lock -print0 | LC_ALL=C sort -z | xargs -0 sha256sum); }
q() { jq -r "$@" "$J"; }
# The answer in short: "task alpha/T2 new|again", "spec alpha complete|partial", "stop all-parked", "checkpoint".
SHORT='if .action == "task" then "task \(.spec)/\(.task) \(if .resuming then "again" else "new" end)"
  elif .action == "spec" then "spec \(.spec) \(if .complete then "complete" else "partial" end)"
  elif .action == "stop" then "stop \(.reason)" else .action end'
answer() {  # answer <label> <short answer>: what the last call printed, one JSON object and nothing else on stdout
  local got
  code "$1: exit" 0
  got=$(jq -rs "if length == 1 then .[0] | $SHORT else \"\\(length) values\" end" "$C/so" 2>&1)
  if [[ "$got" == "$2" ]]; then ok; else out="got: $got"$'\n'"wanted: $2"$'\n'"$out"; bad "$1"; fi
}
nx() { hwx next; answer "$1" "$2"; }  # nx <label> <short answer>
listed() {  # listed <label> <ids, space separated>: the heads-ups the last answer names; "" is no `headsups` key at all
  eq "$1" "$(jq -r 'if has("headsups") then [.headsups.list[].id] | join(" ") else "no key" end' "$C/so" 2>&1)" "${2:-no key}"
}
held() {  # held <label> <slug> <task>: start is refused with exit 3, and nothing changes
  local was now
  was=$(snap); hwx task "$2" "$3" start; now=$(snap)
  code "$1: start is refused" 3
  has "$1: it says to run next" "haw""thorne next"
  hasnt "$1: and not that it runs" "^$2/$3 running"
  if [[ "$was" == "$now" ]]; then ok; else out=$(diff <(printf '%s\n' "$was") <(printf '%s\n' "$now")); bad "$1: the run file and the status file didn't change"; fi
}
starts() {  # starts <label> <slug> <task>
  hwx task "$2" "$3" start; code "$1: start runs" 0
  eq "$1: the task is running" "$(q --arg s "$2" --arg i "$3" '.tasks[] | select(.slug == $s and .id == $i) | .status')" running
}

# ---- design.md's two tables --------------------------------------------------------------------------------------------
c_pending() {  # a pending task, with and without a hold in force
  local m=$1
  fresh "$m"
  state '.'; nx "pending, no hold ($m)" "task alpha/T2 new"; starts "pending, no hold ($m)" alpha T2
  state 'hu("H-1"; T("alpha"; "T2"))'; nx "pending, held ($m): the next ready one" "task alpha/T3 new"; held "pending, held ($m)" alpha T2
  starts "pending, held ($m): twin, another task" alpha T3
  state 'hu("H-1"; T("alpha"; "T2"); REL)'; nx "pending, released ($m)" "task alpha/T2 new"; starts "pending, released ($m)" alpha T2
  state 'hu("H-1"; null)'; nx "pending, a heads-up with no hold ($m)" "task alpha/T2 new"; starts "pending, a heads-up with no hold ($m)" alpha T2
  state 'hu("H-1"; T("alpha"; null))'; nx "a spec held ($m): its finished work" "spec alpha partial"
  held "a spec held ($m)" alpha T2; held "a spec held ($m), its last task" alpha T4
  starts "a spec held ($m): twin, another spec" beta T1
  state 'hu("H-1"; T("alpha"; null); REL)'; nx "a spec released ($m)" "task alpha/T2 new"; starts "a spec released ($m)" alpha T2
  state 'to("alpha/T1"; "pending") | hu("H-1"; T("alpha"; null))'; nx "a spec held with nothing finished ($m): the next spec" "task beta/T1 new"
  # The same task id in two specs: a hold covers its own spec's only.
  state 'to("alpha/T1"; "pending") | hu("H-1"; T("beta"; "T1"))'; nx "a hold on beta/T1 ($m): alpha/T1 is free" "task alpha/T1 new"
  held "a hold on beta/T1 ($m)" beta T1; starts "a hold on beta/T1 ($m): alpha/T1" alpha T1
  state 'to("alpha/T1"; "pending") | hu("H-1"; T("alpha"; "T1"))'; held "a hold on alpha/T1 ($m)" alpha T1; starts "a hold on alpha/T1 ($m): beta/T1" beta T1
}
c_running() {  # a running task, held or not, is handed back
  local m=$1 h
  fresh "$m"
  for h in 'T("alpha"; "T3")' 'T("alpha"; null)'; do
    state "to(\"alpha/T3\"; \"running\") | hu(\"H-1\"; $h)"
    nx "running, held by $h ($m): handed back" "$([[ "$h" == *null* ]] && echo "task alpha/T3 again" || echo "task alpha/T2 new")"
    starts "running, held by $h ($m)" alpha T3
    state "to(\"alpha/T2\"; \"running\") | hu(\"H-1\"; $h) | hu(\"H-2\"; T(\"alpha\"; \"T2\"))"
    nx "running, held with $h ($m): handed back first" "task alpha/T2 again"; starts "running, held with $h ($m), the first" alpha T2
  done
}
c_as_today() {  # a start of a task that isn't pending does what it does with no heads-up in the file
  local m=$1 st h t0 t1 k
  fresh "$m"
  for st in running "done" parked; do
    k=$(sha256sum "$P/.agent/status/alpha.json"); cp "$P/.agent/status/alpha.json" "$C/alpha.json"
    state "to(\"alpha/T2\"; \"$st\")"; hwx task alpha T2 start
    t0=$(printf '%s\n%s\n' "$rc" "$out"; q -S .; cat "$P/.agent/status/alpha.json")
    for h in 'T("alpha"; "T2")' 'T("alpha"; null)'; do
      cat "$C/alpha.json" > "$P/.agent/status/alpha.json"
      eq "fixture ($m): the status file is back" "$(sha256sum "$P/.agent/status/alpha.json")" "$k"
      state "to(\"alpha/T2\"; \"$st\") | hu(\"H-1\"; $h)"; hwx task alpha T2 start
      t1=$(printf '%s\n%s\n' "$rc" "$out"; q -S 'del(.headsups)'; cat "$P/.agent/status/alpha.json")
      code "$st, held by $h ($m): start's exit" 0
      if [[ "$t1" == "$t0" ]]; then ok; else out=$(diff <(printf '%s\n' "$t0") <(printf '%s\n' "$t1")); bad "$st, held by $h ($m): start does what it does today"; fi
    done
    cat "$C/alpha.json" > "$P/.agent/status/alpha.json"
  done
  state 'to("alpha/T2"; "parked") | to("alpha/T3"; "done") | hu("H-1"; T("alpha"; "T2")) | hu("H-2"; T("alpha"; "T3"))'
  nx "done and parked, held ($m): as today" "task alpha/T4 new"
}
c_two() {  # two holds on one task: free only when both are released
  local m=$1 a b
  fresh "$m"
  for a in 'T("alpha"; "T2")' 'T("alpha"; null)'; do
    for b in 'REL; null' 'null; REL'; do
      state "hu(\"H-1\"; $a; ${b%;*}) | hu(\"H-2\"; T(\"alpha\"; \"T2\"); ${b#*; })"
      hwx next; code "two holds, $a, $b ($m)" 0
      hasnt "two holds, $a, $b ($m): one is left" '"task":"T2"'; held "two holds, $a, $b ($m)" alpha T2
    done
    state "hu(\"H-1\"; $a; REL) | hu(\"H-2\"; T(\"alpha\"; \"T2\"); REL)"
    nx "two holds, $a, both released ($m)" "task alpha/T2 new"; starts "two holds, $a, both released ($m)" alpha T2
  done
}
c_verb() {  # the same through the verb: a hold lands between next and start, and is released
  local m=$1
  fresh "$m"
  nx "between next and start ($m): before" "task alpha/T2 new"
  hwx headsup --text 'leave it' --hold alpha/T2; code "between next and start ($m): the hold" 0
  held "between next and start ($m)" alpha T2; nx "between next and start ($m): next, as start says" "task alpha/T3 new"
  hwx headsup --release H-1; code "between next and start ($m): the release" 0
  nx "between next and start ($m): released" "task alpha/T2 new"; starts "between next and start ($m): released" alpha T2
  # A running task that is held, and then fails
  edit 'hu("H-2"; T("alpha"; "T2"))'
  nx "a held task in hand ($m)" "task alpha/T2 again"
  hwx task alpha T2 fail --log synthetic.log; code "a held task fails ($m)" 0
  eq "a held task fails ($m): pending, with its try counted" "$(q -c '.tasks[1] | [.status, .attempts]')" '["pending",1]'
  nx "a held task failed ($m): not handed out" "task alpha/T3 new"; held "a held task failed ($m)" alpha T2
  edit '.headsups[1].released_at = REL'
  nx "a failed task, released ($m): twin" "task alpha/T2 new"; eq "a failed task, released ($m): its second try" "$(jq .attempt "$C/so")" 2
}

# ---- R15, R16 ----------------------------------------------------------------------------------------------------------
c_last() {
  local m=$1 HOLD='hu("H-1"; T("alpha"; "T3"))' was
  fresh "$m"
  state "$HOLD"' | to("alpha/T2"; "done")'
  nx "R13 ($m): a task that needs the held one isn't handed out" "spec alpha partial"
  state 'hu("H-1"; T("alpha"; "T2")) | to("alpha/T2"; "done")'; nx "R13 ($m): twin, what it needs isn't held" "task alpha/T3 new"
  state 'hu("H-1"; T("alpha"; "T4")) | to("alpha/T2"; "done") | to("alpha/T3"; "done")'; nx "R15 ($m): the last ready task of a spec" "spec alpha partial"
  state 'hu("H-1"; T("alpha"; "T4"); REL) | to("alpha/T2"; "done") | to("alpha/T3"; "done")'; nx "R15 ($m): twin, released" "task alpha/T4 new"
  state '.tasks |= map(.status = "done") | hu("H-1"; T("alpha"; null))'; nx "a finished spec with a hold on it ($m): wrapped up in full" "spec alpha complete"
  state 'wrapped("alpha") | hu("H-1"; T("beta"; "T1"))'; nx "R15 ($m): the last ready task of the run" "stop all-parked"
  eq "R15 ($m): the stop is recorded, with no new reason" "$(q .stop_reason)" all-parked
  state 'wrapped("alpha") | hu("H-1"; T("beta"; "T1"); REL)'; nx "R15 ($m): twin, released" "task beta/T1 new"
  state 'to("alpha/T1"; "pending") | hu("H-1"; T("alpha"; null)) | hu("H-2"; T("beta"; null))'; nx "R15 ($m): everything held, nothing finished" "stop all-parked"
  # From the hold to the end, through the lead's own verbs
  state 'hu("H-1"; T("alpha"; null)) | to("beta/T1"; "parked")'; was=$(q -Sc '[.tasks, .decisions]'); cp "$P/.agent/status/alpha.json" "$C/alpha.json"
  nx "R15 ($m), a night: the finished work" "spec alpha partial"; held "R16 ($m), a night" alpha T2
  hwx spec alpha "done" --partial --verify-line "$VLINE"; code "R15 ($m), a night: wrapped up as partial" 0
  nx "R15 ($m), a night: then it stops" "stop all-parked"
  eq "R16 ($m): the held tasks as they were, no try, no brief" "$(q -Sc '[.tasks, .decisions]')" "$was"
  eq "R16 ($m): three are pending" "$(q '[.tasks[] | select(.status == "pending")] | length')" 3
  if cmp -s "$C/alpha.json" "$P/.agent/status/alpha.json"; then ok; else out=$(diff "$C/alpha.json" "$P/.agent/status/alpha.json"); bad "R16 ($m): kit-status has them as they were"; fi
  eq "R16 ($m): pending in kit-status" "$(jq -r '.tasks[] | select(.id == "T2") | .status' "$P/.agent/status/alpha.json")" pending
  if [[ -e "$P/$SPD/alpha/decisions.md" ]]; then out=$(cat "$P/$SPD/alpha/decisions.md"); bad "R16 ($m): no brief is filed"; else ok; fi
}

# ---- R10: what is printed ----------------------------------------------------------------------------------------------
c_shape() {
  local m=$1 can act was w txt
  fresh "$m"; can="$C/canary"
  txt="say \"hi\" 'there' \\ back %s \$(touch $can) \`touch $can\` | # H-9"
  # Each answer beside the same one with no heads-up: the key comes last, and nothing else differs.
  for act in 'to("alpha/T2"; "running") | .tasks[1].attempts = 1' '.' 'to("alpha/T2"; "parked") | to("alpha/T3"; "parked")' \
    '.tasks |= map(.status = "done")' '.tasks |= map(.status = "done") | .specs[0].ship = "ship/camp-s1-alpha"'; do
    state "$act"; hwx next; code "R10 ($m), no heads-up: $act" 0; was=$(cat "$C/so"); listed "R10 ($m), no heads-up, no key: $act" ""
    state "$act"' | hu("H-1"; null) | hu("H-2"; T("beta"; "T1")) | hu("H-3"; null; REL) | .headsups[0].text = $x' --arg x "$txt"; hwx next
    code "R10 ($m): $act" 0; listed "R10 ($m), in force and not the released one: $act" "H-1 H-2"
    eq "R10 ($m), the rest as before: $act" "$(jq -c 'del(.headsups)' "$C/so" 2>&1)" "$was"
    eq "R10 ($m), the key is last: $act" "$(jq -r 'keys_unsorted | last' "$C/so" 2>&1)" headsups
    eq "R10 ($m), its shape: $act" "$(jq -c '.headsups | [keys, (.list | map(keys) | unique), (.what | type)]' "$C/so" 2>&1)" '[["list","what"],[["id","text"]],"string"]'
    eq "R10, R25 ($m), each id with its text: $act" "$(jq -c '.headsups.list' "$C/so" 2>&1)" "$(jq -cn --arg x "$txt" '[{id: "H-1", text: $x}, {id: "H-2", text: "text of H-2"}]')"
    out=$(jq -r '.headsups.what' "$C/so" 2>&1 | tr '[:upper:]\n' '[:lower:] ')
    for w in information user 'never changes' spec plan overlay delegation 'never answers' decision; do has "R10 ($m), the sentence says '$w': $act" "$w"; done
  done
  if [[ -e "$can" ]]; then out=$can; bad "R25 ($m): the text was run"; else ok; fi
  state 'hu("H-1"; null; REL) | hu("H-2"; T("alpha"; "T2"); REL)'; nx "R10 ($m): all released" "task alpha/T2 new"; listed "R10 ($m): all released, no key" ""
  # A stop or a checkpoint ends the session, so it carries nothing.
  state 'hu("H-1"; null)'; printf 'stopped\n' > "$HWD/stop"; nx "R10 ($m): the user's stop" "stop stopped"; listed "R10 ($m): the user's stop, no key" ""
  state 'hu("H-1"; null) | .used_seconds = 3600'; nx "R10 ($m): the budget" "stop budget"; listed "R10 ($m): the budget, no key" ""
  state 'hu("H-1"; null) | .stop_reason = "context"'; nx "R10 ($m): a halt" "stop context"; listed "R10 ($m): a halt, no key" ""
  state 'hu("H-1"; T("beta"; null)) | wrapped("alpha")'; nx "R10 ($m): all parked" "stop all-parked"; listed "R10 ($m): all parked, no key" ""
  state 'hu("H-1"; null) | .tasks |= map(.status = "done") | wrapped("alpha") | wrapped("beta")'; nx "R10 ($m): all done" "stop all-done"; listed "R10 ($m): all done, no key" ""
  state 'hu("H-1"; null) | .per_session = 1 | .finished_at_launch = 0'; nx "R10 ($m): a checkpoint" checkpoint; listed "R10 ($m): a checkpoint, no key" ""
  state 'hu("H-1"; null) | .per_session = 2 | .finished_at_launch = 0'; nx "R10 ($m): twin, one task short of a checkpoint" "task alpha/T2 new"; listed "R10 ($m): twin, the key" "H-1"
}
c_render() {  # the run file's own page
  local m=$1 a b c
  fresh "$m"
  hwx headsup --text 'main moves at 23:00'; code "the page ($m): fixture" 0
  a=$(grep -nx '## Scope' "$HWD/run-$ID.md" | cut -d: -f1); b=$(grep -n '^## Heads-ups' "$HWD/run-$ID.md" | cut -d: -f1); c=$(grep -nx '## Budget' "$HWD/run-$ID.md" | cut -d: -f1)
  out=$(cat "$HWD/run-$ID.md")
  if [[ -n "$a" && -n "$b" && -n "$c" ]] && (( a < b && b < c )); then ok; else bad "the page ($m): Heads-ups stands before Budget"; fi
  out=$(sed -n '/^## Heads-ups/,/^## Budget/p' "$HWD/run-$ID.md")
  has "the page ($m): the id with its text, on one line" 'H-1.*main moves at 23:00'
}

# ---- R11: shown_at -----------------------------------------------------------------------------------------------------
shown() { eq "$1" "$(q -c '[.headsups[].shown_at]')" "$2"; }  # shown <label> <the list of times>
c_shown() {
  local m=$1 v was L1=2030-01-01T00:01:00Z
  fresh "$m"
  for v in 'a call without it|' "another run's|20250101T000000Z" "this run's file name|run-$ID.json"; do
    state 'hu("H-1"; null)'; if [[ -n "${v#*|}" ]]; then XE=(HAWTHORNE_RUN="${v#*|}"); fi
    nx "R11 ($m), ${v%%|*}" "task alpha/T2 new"; listed "R11 ($m), ${v%%|*}: printed" H-1; shown "R11 ($m), ${v%%|*}: not counted" '[null]'
  done
  XE=(HAWTHORNE_RUN=); state 'hu("H-1"; null)'; nx "R11 ($m), an empty value" "task alpha/T2 new"; shown "R11 ($m), an empty value: not counted" '[null]'
  XE=(HAWTHORNE_RUN="$ID")
  state 'hu("H-1"; null) | hu("H-2"; T("alpha"; "T2")) | hu("H-3"; null; REL)'; was=$(q -Sc 'del(.headsups, .log)')
  nx "R11 ($m), the run's own session" "task alpha/T3 new"; shown "R11 ($m): each one printed, and not the released one" "[\"$AT\",\"$AT\",null]"
  eq "R11 ($m): no other field changed" "$(q -Sc 'del(.headsups, .log)')" "$was"
  eq "R11 ($m): nor another of the record's" "$(q -Sc '[.headsups[] | del(.shown_at)]')" "$(jq -nSc "$DEFS"'[entry("H-1"; null; null), entry("H-2"; T("alpha"; "T2"); null), entry("H-3"; null; REL)] | map(del(.shown_at))')"
  NOW=$((NOW + 60)); cp "$J" "$C/was.json"
  nx "R11 ($m), asked again" "task alpha/T3 new"; listed "R11 ($m): it is printed each time" "H-1 H-2"; shown "R11 ($m): only the first time is kept" "[\"$AT\",\"$AT\",null]"
  if cmp -s "$C/was.json" "$J"; then ok; else out=$(diff "$C/was.json" "$J"); bad "R11 ($m): the second call writes nothing"; fi
  edit 'hu("H-4"; null)'; nx "R11 ($m), one more" "task alpha/T3 new"; shown "R11 ($m): the new one gets its own time" "[\"$AT\",\"$AT\",null,\"$L1\"]"
  state 'hu("H-1"; null) | .tasks |= map(.status = "done")'; nx "R11 ($m), on a spec" "spec alpha complete"; shown "R11 ($m): on a spec too" "[\"$L1\"]"
  # What isn't printed isn't shown.
  state 'hu("H-1"; null)'; printf 'stopped\n' > "$HWD/stop"; nx "R11 ($m), a stop" "stop stopped"; shown "R11 ($m): a stop shows nothing" '[null]'
  state 'hu("H-1"; null) | .per_session = 1 | .finished_at_launch = 0'; nx "R11 ($m), a checkpoint" checkpoint; shown "R11 ($m): a checkpoint shows nothing" '[null]'
}
grab() { ( set -C; printf '%s\n' "$$" > "$HWD/.lock" ) 2>/dev/null || { echo "Bail out! the lock is taken"; exit 2; }; }
c_shown_late() {  # two calls at once: the write waits for the lock while the run file changes
  local m=$1
  fresh "$m"; XE=(HAWTHORNE_RUN="$ID")
  state 'hu("H-1"; null)'; grab; bg 1 next; sleep 2; edit 'hu("H-2"; null)'; rm -f "$HWD/.lock"; wait
  bg_read 1; answer "R11 ($m), one arrives meanwhile" "task alpha/T2 new"
  eq "R11 ($m): what was printed is what counts as shown" "$(q '[.headsups[] | select(.shown_at != null) | .id] | join(" ")')" "$(jq -r '[.headsups.list[]?.id] | join(" ")' "$C/so")"
  eq "R11 ($m): the first one was" "$(q '.headsups[0].shown_at')" "$AT"
  state 'hu("H-1"; null)'; grab; bg 1 next; sleep 2; edit '.headsups[0].shown_at = "2029-12-31T23:59:00Z"'; rm -f "$HWD/.lock"; wait
  bg_read 1; answer "R11 ($m), another call was first" "task alpha/T2 new"; shown "R11 ($m): its time stays" '["2029-12-31T23:59:00Z"]'
}
c_shown_write() {  # the time can't be written: the answer still comes
  local m=$1
  fresh "$m"
  mkdir "$C/stub"
  printf '%s\n' '#!/usr/bin/env bash' 'case "${!#}" in *run-*.json) echo "mv: synthetic failure" >&2; exit 1 ;; esac' "exec $(command -v mv) \"\$@\"" > "$C/stub/mv"
  chmod +x "$C/stub/mv"
  XE=(HAWTHORNE_RUN="$ID" PATH="$C/stub:$PATH")
  state 'hu("H-1"; T("alpha"; "T2"))'; nx "R11 ($m), a failed write" "task alpha/T3 new"; listed "R11 ($m), a failed write: still printed" H-1; shown "R11 ($m), a failed write: the report can say never" '[null]'
  if [[ -e "$HWD/.lock" ]]; then out=$(ls -la "$HWD"); bad "R11 ($m), a failed write: the lock is let go"; else ok; fi
  # The same failure under start: today's refusal for a free task, and still the hold's for a held one
  held "a failed write ($m), a held task" alpha T2
  cp "$J" "$C/was.json"; hwx task alpha T3 start; code "a failed write ($m), a free task: today's exit" 2; has "a failed write ($m): today's message" "couldn't update .*nothing was changed"
  if cmp -s "$C/was.json" "$J"; then ok; else out=$(diff "$C/was.json" "$J"); bad "a failed write ($m): nothing changed"; fi
  XE=(HAWTHORNE_RUN="$ID"); starts "a failed write ($m): twin, a write that works" alpha T3
  if (( EUID == 0 )); then echo "# skipped as root: a read-only folder ($m)"; return; fi
  state 'hu("H-1"; null)'; chmod 555 "$HWD"; nx "R11 ($m), a read-only folder" "task alpha/T2 new"; listed "R11 ($m), a read-only folder: still printed" H-1; chmod 755 "$HWD"
  nx "R11 ($m), a read-only folder: twin" "task alpha/T2 new"; shown "R11 ($m), a read-only folder: twin, written" "[\"$AT\"]"
}

# ---- R14: under the lock -----------------------------------------------------------------------------------------------
c_late() {  # late <the edit made while start waits>: the check that counts is made in the update that sets `running`
  local m=$1 was e
  fresh "$m"
  for e in 'hu("H-1"; T("alpha"; "T2"))' 'hu("H-1"; T("alpha"; null))' '.headsups = "damaged"'; do
    state '.'; grab; bg 1 task alpha T2 start; sleep 2; edit "$e"; was=$(snap); rm -f "$HWD/.lock"; wait
    bg_read 1; code "R14 ($m), while start waits, $e: refused" 3; has "R14 ($m), while start waits, $e: says to run next" "haw""thorne next"
    eq "R14 ($m), while start waits, $e: nothing changed" "$(snap)" "$was"
  done
  for e in 'hu("H-1"; T("alpha"; "T3"))' 'hu("H-1"; T("alpha"; "T2"); REL)' 'hu("H-1"; null)'; do
    state '.'; grab; bg 1 task alpha T2 start; sleep 2; edit "$e"; rm -f "$HWD/.lock"; wait
    bg_read 1; code "R14 ($m), twin, $e: it runs" 0
    eq "R14 ($m), twin, $e: with the heads-up kept" "$(q -c '[.tasks[1].status, (.headsups | length)]')" '["running",1]'
  done
}

# ---- R17: a list that can't be read ------------------------------------------------------------------------------------
c_damaged() {
  local m=$1 k v was
  local -a BAD=(
    '"a string"' 'null' '{}' '7' 'false' '[entry("H-1"; null; null), "x"]' '[entry("H-1"; null; null), null]' '[entry("H-1"; null; null), {text: "no id"}]'
    '[entry("H-1"; null; null) | .id = 2]' '[entry("H-x"; null; null)]' '[entry("H-1"; null; null) | .text = 5]'
    '[entry("H-1"; "alpha/T3"; null)]' '[entry("H-1"; {slug: 5, task: null}; null)]' '[entry("H-1"; {slug: "beta", task: 5}; null)]'
    '[entry("H-1"; null; null) | .shown_at = 5]' '[entry("H-1"; null; true)]'
    # The script writes every key, so one that is gone was damaged: each alone, and on a record that holds nothing else.
    '[entry("H-1"; null; null) | del(.hold)]' '[entry("H-1"; null; null) | del(.shown_at)]' '[entry("H-1"; null; null) | del(.released_at)]'
    '[entry("H-1"; null; REL) | del(.hold)]' '[entry("H-1"; null; REL) | del(.shown_at)]'
  )
  fresh "$m"
  for (( k = 0; k < ${#BAD[@]}; k++ )); do
    v=".headsups = ${BAD[k]}"
    state "to(\"alpha/T1\"; \"pending\") | $v"; nx "R17 ($m) $k, nothing is handed out: $v" "stop all-parked"
    state "$v"; nx "R17 ($m) $k, finished work is wrapped up" "spec alpha partial"
    held "R17 ($m) $k, $v" alpha T2
    was=$(snap); hwx headsup --text a; code "R17 ($m) $k, sending is refused: $v" 2; eq "R17 ($m) $k, sending changes nothing" "$(snap)" "$was"
    state "to(\"alpha/T3\"; \"running\") | $v"; nx "R17 ($m) $k, a running task is handed back" "task alpha/T3 again"
    starts "R17 ($m) $k, a running task" alpha T3
    # The page must still be written, or the user reads an old one
    out=$(cat "$HWD/run-$ID.md" 2>&1); has "R17 ($m) $k, the page is written" 'alpha/T3 started'; has "R17 ($m) $k, the page is whole" '^## Budget$'
  done
  for v in '[entry("H-1"; null; null)]' '[entry("H-1"; T("beta"; null); null)]' '[entry("H-1"; T("alpha"; "T2"); REL)]' '[entry("H-1"; null; null) | .shown_at = REL]' '[]'; do
    state ".headsups = $v"; nx "R17 ($m), twin, a sound list: $v" "task alpha/T2 new"; starts "R17 ($m), twin, a sound list: $v" alpha T2
  done
}

# ---- headsup.sh doesn't load -------------------------------------------------------------------------------------------
c_library() {
  local m=$1 lib v f n HW
  fresh "$m"; mkdir "$C/core"; cp -R "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/templates" "$C/core/" || { out=$C; bad "library ($m): fixture"; return; }
  [[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$C/core/"
  HW="$C/core/bin/hawthorne" lib="$C/core/lib/hawthorne/headsup.sh"
  cp "$lib" "$C/lib.sh" || { out=$lib; bad "library ($m): fixture, the file"; return; }
  n=$(grep -n 'def hw_held' "$C/lib.sh" | head -n 1 | cut -d: -f1)
  [[ "$n" =~ ^[0-9]+$ ]] || { out=$n; bad "library ($m): fixture, where to cut"; return; }
  state 'hu("H-1"; T("alpha"; "T2"))'; nx "library ($m), whole: twin" "task alpha/T3 new"; held "library ($m), whole: twin" alpha T2
  for v in missing empty cut blank; do
    case "$v" in
      missing) rm "$lib" ;;
      empty) : > "$lib" ;;
      cut) head -n "$((n - 1))" "$C/lib.sh" > "$lib" ;;
      blank) printf '%s\n' '# shellcheck shell=bash' "HW_HOLD_JQ=''" > "$lib" ;;
    esac
    for f in '.' 'hu("H-1"; T("alpha"; "T2"))' 'hu("H-1"; null)'; do
      state "$f"; hwx next
      code "library ($m), $v, $f: next fails" 2
      eq "library ($m), $v, $f: and hands out nothing" "$(cat "$C/so")" ""
      cp "$J" "$C/was.json"; hwx task alpha T2 start
      if (( rc != 0 && rc != 3 )); then ok; else bad "library ($m), $v, $f: start fails (exit $rc)"; fi
      if cmp -s "$C/was.json" "$J"; then ok; else out=$(diff "$C/was.json" "$J"); bad "library ($m), $v, $f: start starts nothing"; fi
    done
  done
}

# ---- The session record ------------------------------------------------------------------------------------------------
cat > "$WORK/record" <<'EOF'
#!/usr/bin/env bash
# record <core> <run id> [<none|blank>]: records one session, as hw_segment does, with the definition of a hold as it is or gone
set -uo pipefail
CORE_HOME=$1
for f in adapter common hawthorne/policy hawthorne/run hawthorne/overlay hawthorne/session hawthorne/report; do . "$CORE_HOME/lib/$f.sh" || exit 9; done
kc_trust_prime_here "$PWD" || exit 9
hw_env; hw_run "$2"
case "${3:-}" in none) unset HW_HOLD_JQ ;; blank) HW_HOLD_JQ='' ;; esac
( hw_record_session 0 1 ) || true
EOF
chmod +x "$WORK/record"
session() {  # session <label> <differs, as JSON> <state> [<tasks named, JSON>] [<none|blank>]: a lead that said it was told to stop
  state "$3"
  jq -cn --argjson t "${4:-[]}" '{type: "result", structured_output: {outcome: "stop-said", summary: "done here", tasks: $t}}' > "$HWD/stream-$ID.jsonl"
  out=$(cd "$D" && env -u HAWTHORNE_RUN KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" timeout 60 "$WORK/record" "$CORE" "$ID" ${5:+"$5"} 2>&1 </dev/null)
  eq "$1" "$(q -c '[.sessions[]? | [.outcome, .summary, .differs]]')" "[[\"stop-said\",\"done here\",$2]]"
}
c_session() {
  local m=$1 READY='"a task was ready"' ALL='hu("H-1"; T("alpha"; null)) | hu("H-2"; T("beta"; "T1"))'
  fresh "$m"
  session "session ($m): a ready task, no heads-up" "$READY" '.'
  session "session ($m): every ready task held" null "$ALL"
  session "session ($m): one held, another ready" "$READY" 'hu("H-1"; T("alpha"; null))'
  session "session ($m): the hold released" "$READY" 'hu("H-1"; T("alpha"; null)) | hu("H-2"; T("beta"; "T1"); REL)'
  session "session ($m): a held task in hand" "$READY" "$ALL"' | to("alpha/T2"; "running")'
  session "session ($m): only one that needs a held task" null 'hu("H-1"; T("alpha"; "T3")) | to("alpha/T2"; "done") | to("beta/T1"; "done")'
  session "session ($m): a list that can't be read" null '.headsups = "damaged"'
  session "session ($m): a held task named as finished" '"not done or parked: alpha/T2"' "$ALL" '["alpha/T1", "alpha/T2"]'
  for v in none blank; do
    state "$ALL"; session "session ($m): the definition is $v, and the record is kept" null "$ALL"' | to("alpha/T2"; "parked")' '[]' "$v"
  done
}

# ---- R12: no heads-up was ever sent ------------------------------------------------------------------------------------
page() {  # page <T2's status> <log lines...>: the run file's page
  printf '%s\n' "# Hawthorne run $ID" '' \
    '**State:** running  ·  **Approved:** 2026-12-21T01:00:00Z  ·  **Base:** trunk' '' '## Scope' '' \
    '| spec | task | status | tries | branch | goal |' '|---|---|---|---|---|---|' \
    '| alpha | T1 | done | 0 | - | goal of alpha T1 |' "| alpha | T2 | $1 | 0 | - | goal of alpha T2 |" \
    '| alpha | T3 | pending | 0 | - | goal of alpha T3 |' '| alpha | T4 | pending | 0 | - | goal of alpha T4 |' \
    '| beta | T1 | pending | 0 | - | goal of beta T1 |' '' '## Budget' '' '- Time: 3600 seconds, used 0' '- Retries per task: 3' \
    '- Spend cap: none' '- Heartbeat: every 7200 seconds, if a notifier is set up' '' '## Delegation rules' '' '## May decide' naming '' \
    '## Overlay rules' '' '(no overlay yet)' '' '## Start command' '' '```' "haw""thorne start $ID" '```' '' '## Log' '' "${@:2}"
}
c_before() {
  local m=$1 start starts task sha r1 r2 THEN v
  THEN='"then":"Finish the step you are on, commit what passed, then end your turn. The supervisor writes the report."}'
  fresh "$m"
  if [[ "$m" == web ]]; then
    start='"base0"'; sha=$(git -C "$P" rev-parse trunk); starts="{\".\": {\"branch\": \"ship/alpha\", \"sha\": \"$sha\", \"at\": \"$AT\"}}"
  else
    start='{"pkga":"base1","pkgb":"base2"}'; r1=$(git -C "$P/src/pkga" rev-parse trunk); r2=$(git -C "$P/src/pkgb" rev-parse trunk)
    starts="{\"src/pkga\": {\"branch\": \"feature/alpha\", \"sha\": \"$r1\", \"at\": \"$AT\"}, \"src/pkgb\": {\"branch\": \"feature/alpha\", \"sha\": \"$r2\", \"at\": \"$AT\"}}"
  fi
  task='{"action":"task","spec":"alpha","ship":"'$PRE'alpha","from":null,"start":'$start',"task":"T2","goal":"goal of alpha T2","verify":"true","attempt":1,"of":3,"resuming":false}'
  for v in "" "$ID"; do  # the lead's own call writes nothing either
    if [[ -n "$v" ]]; then XE=(HAWTHORNE_RUN="$v"); fi
    state '.'; hwx next; eq "R12 ($m): next, a task (HAWTHORNE_RUN='$v')" "$rc $out" "0 $task"
    if cmp -s "$WORK/run-$m.json" "$J"; then ok; else out=$(diff "$WORK/run-$m.json" "$J"); bad "R12 ($m): next changes nothing (HAWTHORNE_RUN='$v')"; fi
  done
  XE=(-u HAWTHORNE_RUN)
  hwx task alpha T2 start; eq "R12 ($m): task start" "$rc $out" "0 alpha/T2 running"
  jq --arg at "$AT" --argjson s "$starts" '.tasks[1].status = "running" | .tasks[1].started = $at | .specs[0].starts = $s
    | .log += [{at: $at, text: "alpha/T2 started"}]' "$WORK/run-$m.json" > "$C/want.json"
  if cmp -s "$C/want.json" "$J"; then ok; else out=$(diff "$C/want.json" "$J"); bad "R12 ($m): the run file after a start, byte for byte"; fi
  page running '- 2026-12-21T01:00:00Z run created' "- $AT alpha/T2 started" > "$C/want.md"
  if cmp -s "$C/want.md" "$HWD/run-$ID.md"; then ok; else out=$(diff "$C/want.md" "$HWD/run-$ID.md"); bad "R12 ($m): its page, byte for byte"; fi
  hwx status; eq "R12 ($m): status" "$rc $out" "0 run $ID: running
1/5 tasks done, 0 parked
current task: alpha/T2 goal of alpha T2
budget left: 0h 43m
--- run file: .agent/hawthorne/run-$ID.md
\`\`\`

## Log

- 2026-12-21T01:00:00Z run created
- $AT alpha/T2 started"
  state 'to("alpha/T2"; "parked") | to("alpha/T3"; "parked")'; hwx next; eq "R12 ($m): next, a spec" "$rc $out" '0 {"action":"spec","spec":"alpha","ship":"'"$PRE"'alpha","complete":false}'
  state '.tasks |= map(.status = "done")'; hwx next; eq "R12 ($m): next, a finished spec" "$rc $out" '0 {"action":"spec","spec":"alpha","ship":"'"$PRE"'alpha","complete":true}'
  state 'wrapped("alpha") | to("beta/T1"; "parked")'; hwx next; eq "R12 ($m): next, a stop" "$rc $out" '0 {"action":"stop","reason":"all-parked",'"$THEN"
  eq "R12 ($m): no key was added on the way" "$(q 'has("headsups")')" false
}

# ---- Whole runs, with the stub lead ------------------------------------------------------------------------------------
wait_finished() {
  local i
  for (( i = 0; i < 1200; i++ )); do
    [[ ! -f "$HWD/pid" && "$(q '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; kill "$(cat "$HWD/pid")" 2>/dev/null; sleep 2; return 1
}
again() { rm -rf "$HWD" "$P/.agent/status" "$HOME/.local/state"/*/hawthorne/approved/"$RKEY"; cp -a "$C/run" "$HWD"; cp -a "$C/status" "$P/.agent/status"; rm -f "$STUB_DIR"/*; }
go() {  # go <label> <start|resume> [<VAR=value>...]: the run to its end
  local l=$1 v=$2; shift 2
  run env "$@" timeout 90 "$HW" "$v" "$ID"; code "$l: $v" 0
  if (( rc == 0 )); then wait_finished; fi
}
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.next' | wc -l | tr -d ' '; }
told() { jq -r "$SHORT" "$STUB_DIR/call-$1.next" 2>/dev/null | paste -sd, ; }  # told <session>: its answers
c_night() {
  local m=$1 p sp vc v
  M=$m C="$WORK/night-$m"; mkdir -p "$C"; tree "$m" "$C"; P=$p HWD="$p/.agent/hawthorne"
  export STUB_DIR="$C/stub" KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf"; mkdir -p "$STUB_DIR"
  cd "$P" || return
  if [[ "$m" == web ]]; then sp=docs/specs vc='mock-verify fast' VLINE='VERIFY fast: PASS (1 steps)'
  else sp=specs vc='ws-verify quick' VLINE='ws-verify quick: OK (2 repos)'; echo $(( $(date +%s) + 36000 )) > .wskit/credential; fi
  export VLINE
  spec "$sp" alpha 3 "$vc"
  if [[ "$m" == web ]]; then git add .kit docs; git commit -qm spec; fi
  run "$HW" preflight alpha; code "night ($m): fixture, preflight" 0
  run "$HW" init alpha --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "night ($m): fixture, init" 0
  local ID; ID=$(cat "$HWD/current"); J="$HWD/run-$ID.json"; export RJ=$J
  for v in dry-run "overlay $ID" "approve $ID"; do
    # shellcheck disable=SC2086  # $v is a list of plain words
    run "$HW" $v; code "night ($m): fixture, ${v%% *}" 0
  done
  cp -a "$HWD" "$C/run"; cp -a "$P/.agent/status" "$C/status"
  local RKEY; RKEY=$(printf '%s' "$P" | sha256sum | cut -c1-16)

  # R11: three idle sessions. The supervisor asks after each, and its variable comes from the shell that started the run.
  again; edit 'hu("H-1"; null)'; for v in 1 2 3; do echo : > "$STUB_DIR/plan-$v"; done
  go "R11 ($m), an idle lead" start HAWTHORNE_RUN="$ID"
  eq "R11 ($m): an idle lead: three sessions, then a stall" "$(calls) $(q .stop_reason)" "3 lead-stalled"
  shown "R11 ($m): the supervisor's calls don't count" '[null]'

  # R15, R16: a hold on T3. One session does the rest, wraps up what is finished, and the run stops by itself.
  again; edit 'hu("H-1"; T("alpha"; "T3"))'; go "R15 ($m), a hold on T3" start
  eq "R15 ($m): what the lead was told" "$(told 1)" "task alpha/T1 new,task alpha/T2 new,spec alpha partial,stop all-parked"
  eq "R15 ($m): one session, stopped as with parked work" "$(calls) $(q .stop_reason)" "1 all-parked"
  eq "R16 ($m): T3 is pending, with no try" "$(q -c '.tasks[2] | [.status, .attempts, .parked]')" '["pending",0,null]'
  eq "R16 ($m): in kit-status it is as before the run" "$(jq -Sc '[.tasks[] | select(.id == "T3")]' "$P/.agent/status/alpha.json")" "$(jq -Sc '[.tasks[] | select(.id == "T3")]' "$C/status/alpha.json")"
  eq "R11 ($m): the lead was shown it" "$(q '.headsups[0].shown_at | type')" string
  eq "session ($m): it stopped rightly" "$(q -c '[.sessions[] | [.outcome, .differs]]')" '[["stop-said",null]]'
  again; edit 'hu("H-1"; T("alpha"; "T3"); REL)'; go "R15 ($m), twin, released" start
  eq "R15 ($m): twin, released: all of it" "$(told 1) $(q .stop_reason)" "task alpha/T1 new,task alpha/T2 new,task alpha/T3 new,spec alpha complete,stop all-done all-done"

  # A lead that ends its turn with only held work left hasn't stalled: the supervisor's own question stops the run.
  again; edit 'hu("H-1"; T("alpha"; null))'; echo : > "$STUB_DIR/plan-1"; go "R15 ($m), all of it held" start
  eq "R15 ($m): all of it held: one session" "$(calls) $(q .stop_reason)" "1 all-parked"

  # The run ends, and the hold is still in force after a resume.
  again; edit 'hu("H-1"; T("alpha"; "T1"))'; printf '%s\n' 'printf "stopped\n" > .agent/hawthorne/stop' > "$STUB_DIR/plan-1"
  go "a resume ($m), stopped first" start; eq "a resume ($m): in force after the run ends" "$(q -c '[.stop_reason, .headsups[0].released_at]')" '["stopped",null]'
  go "a resume ($m)" resume
  eq "a resume ($m): and still holds" "$(told 2) $(q '.tasks[0].status')" "task alpha/T2 new,task alpha/T3 new,spec alpha partial,stop all-parked pending"
  cd "$WORK" || return
}

# ---- Runs --------------------------------------------------------------------------------------------------------------
CASES=${HU_CASES:-"night damaged shape pending running as_today two verb last render shown shown_late shown_write late library session before"}
for m in web workspace; do place "$m"; done
for t in $CASES; do for m in web workspace; do par "c_$t" "$m"; done; done
collect
finish
