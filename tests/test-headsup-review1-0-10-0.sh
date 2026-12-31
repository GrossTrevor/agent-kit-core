#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and stub scripts meant literally
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-headsup, findings F1 and F2 of review r1, on both mocks. Each case has a twin.
#   - F1, the lock: `task … start` (with no heads-up at all), `headsup --text`, `headsup --release` and a session's own `next`
#     are stopped by TERM or INT to their process group while they hold the run file's lock. The lock goes with them, and
#     the next command works. A stub `mv` says when the lock is held and keeps it held, so no case depends on timing.
#   - F1, one process: a `start` that waits for the lock and is killed alone never starts the task later, leaves nothing
#     running and doesn't take away the lock, which is someone else's.
#   - F1, unchanged: a held start is exit 3 and a start that can't write is exit 2, with nothing changed and no lock left.
#   - F2 (R7, R15; option A of its decision): `spec … done --partial` refuses while a pending task that a released hold
#     covered is ready and held by nobody. Everything else wraps up as before, a list that can't be read included.
# HU_CASES picks cases by name. Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's
# output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW DECISION_JUDGE_CMD GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED
unset MOAB_STAGE_RUN CLAUDE_PROJECT_DIR AGENT_ISOLATION GUARD_HOOK RUN_FOLD_FIXUPS KIT_NAME
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC
umask 022
HW="$CORE/bin/hawthorne"
ID=20261221T010000Z NOW=1893456000 AT=2030-01-01T00:00:00Z
JOBS=4 LIVE=$$
RMV=$(command -v mv) RSLEEP=$(command -v sleep)
mkdir -p "$WORK/res" "$WORK/c" || exit 2
# Nothing here starts a session; a stub first on PATH makes sure.
CLI="clau""de"
for t in "$CLI" codex; do
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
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
spec() {  # spec <specs dir> <slug> <tasks>: an approved spec whose T4 needs T3
  local i d
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  {
    printf '# Plan\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for (( i = 1; i <= $3; i++ )); do d=-; (( i != 4 )) || d=T3; printf '| T%s | S | %s | - | step %s |\n' "$i" "$d" "$i"; done
  } > "$1/$2/plan.md"
  for d in "init $2" "sync $2" "set $2 phase approved"; do
    # shellcheck disable=SC2086  # $d is a list of plain words
    "$CORE/bin/kit-status" $d >/dev/null 2>&1 || { echo "Bail out! kit-status $d failed in $PWD"; exit 2; }
  done
}
place() {  # place <mock>: its checkout with the live run, in $WORK/tpl-<mock>
  local m=$1 p r sp pre base
  if [[ "$m" == web ]]; then
    p="$WORK/tpl-$m/webapp" sp=docs/specs pre=ship/ base=base0; new_git "$p" trunk; mkdir -p "$p/.kit"
    printf 'BASE_BRANCH=trunk\n' > "$p/.kit/mock.conf"; printf '.agent/\n.claude/\n' > "$p/.git/info/exclude"
  else
    p="$WORK/tpl-$m/root" sp=specs pre=feature/ base=$'pkga base1\npkgb base2'; mkdir -p "$p/.wskit"
    printf 'BASE_BRANCH=trunk\n' > "$p/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$p/src/$r" trunk; printf '.claude/worktrees/\n' > "$p/src/$r/.git/info/exclude"; done
    if git -C "$p" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $p is inside a git repo on this machine"; exit 2; fi
  fi
  cd "$p" || exit 2
  export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf"
  spec "$sp" alpha 4; spec "$sp" beta 1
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
  cp -R "$WORK/tpl-$M" "$C" && mkdir "$C/stub" || exit 2
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then P="$C/webapp" VLINE='VERIFY fast: PASS (1 steps)'
  else P="$C/root" VLINE='ws-verify quick: OK (2 repos)'; fi
  HWD="$P/.agent/hawthorne" J="$P/.agent/hawthorne/run-$ID.json" LOCK="$P/.agent/hawthorne/.lock"
  XE=(-u HAWTHORNE_RUN)
}
# Every edit sees these. hu(id; hold; released_at) appends a record as the script writes it.
DEFS='def to($k; $s): .tasks |= map(if "\(.slug)/\(.id)" == $k then .status = $s else . end);
  def T($s; $t): {slug: $s, task: $t};
  def entry($i; $h; $r): {id: $i, at: "2026-12-21T01:00:00Z", text: "text of \($i)", hold: $h, expect_base_move: false, shown_at: null, released_at: $r};
  def hu($i; $h; $r): .headsups = ((.headsups // []) + [entry($i; $h; $r)]);
  def hu($i; $h): hu($i; $h; null);
  def REL: "2026-12-21T01:30:00Z";
  def only_T2: to("alpha/T3"; "done") | to("alpha/T4"; "done");
'
state() {  # state <filter>: the run file from its start, then the edit
  rm -f "$HWD/stop"
  if ! jq "$DEFS$1" "$WORK/run-$M.json" > "$C/edit.json" || ! cat "$C/edit.json" > "$J"; then echo "Bail out! can't edit the run file: $1"; exit 2; fi
}
hwx() {  # hwx <args...>: hawthorne with the environment $XE; stdout in $C/so, both in $out, the exit in $rc
  (cd "$P" && env "${XE[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" KIT_STATUS_NOW="$AT" timeout 60 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
q() { jq -r "$@" "$J"; }
# A wrap-up keeps a copy of the change report before its last check, which is no part of the run's state.
snap() { (cd "$P/.agent" && find hawthorne status -type f ! -name .lock ! -name 'change-*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum); }
same() {  # same <label> <an earlier snap>
  local now; now=$(snap)
  if [[ "$now" == "$2" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$now")); bad "$1"; fi
}
unlocked() { if [[ -e "$LOCK" ]]; then out="left: $LOCK"; bad "$1: the lock is let go"; else ok; fi; }
nx() {  # nx <label> <short answer>: "task alpha/T2", "spec alpha partial", "stop all-parked"
  hwx next; code "$1: next's exit" 0
  eq "$1: next" "$(jq -r 'if .action == "task" then "task \(.spec)/\(.task)" elif .action == "spec" then "spec \(.spec) \(if .complete then "complete" else "partial" end)"
    elif .action == "stop" then "stop \(.reason)" else .action end' "$C/so" 2>&1)" "$2"
}

# ---- F1: a command that is killed ---------------------------------------------------------------------------------------
launch() {  # launch <args...>: hawthorne in its own process group, $LP, with the stubs first on PATH
  # A background job of a script ignores INT, and so would all it starts: env puts both signals back
  (cd "$P" && exec setsid env --default-signal=INT,TERM "${XE[@]}" PATH="$C/stub:$PATH" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" KIT_STATUS_NOW="$AT" "$HW" "$@") \
    > "$C/so" 2> "$C/se" </dev/null &
  LP=$!
}
living() { ps -A -o pgid= -o stat= | awk -v g="$LP" '$1 == g && $2 !~ /^Z/ { n++ } END { print n + 0 }'; }
gone() {  # gone <tenths of a second>: nothing of the command is left running
  local i
  for (( i = 0; i < $1; i++ )); do [[ "$(living)" != 0 ]] || return 0; sleep 0.1; done
  return 1
}
hit() {  # hit <label>: the stub was reached
  local i
  for (( i = 0; i < 600; i++ )); do [[ ! -e "$C/hit" ]] || { ok; return 0; }; sleep 0.05; done
  out=$(cat "$C/so" "$C/se"); bad "$1: fixture, the stub was never reached"; kill -KILL -- "-$LP" 2>/dev/null; return 1
}
stub_mv() {  # the run file's replacement waits, with the lock held, until $C/go is there; without it, it never happens
  # The traps: bash goes on after an INT when the sleep it waits for ends by itself at that moment. The stub must die of the
  # signal, as the real mv would, or hawthorne's bash takes the INT for handled too.
  printf '%s\n' '#!/usr/bin/env bash' 'case "${!#}" in *run-*.json)' \
    '  for s in INT TERM; do trap "trap - $s; kill -$s \$\$; exit 1" "$s"; done' "  : > '$C/hit'" \
    "  for (( i = 0; i < 1200; i++ )); do [[ ! -e '$C/go' ]] || break; '$RSLEEP' 0.05; done" \
    "  [[ -e '$C/go' ]] || exit 1 ;;" 'esac' "exec '$RMV' \"\$@\"" > "$C/stub/mv"
  chmod +x "$C/stub/mv"
}
stub_sleep() {  # says when hawthorne waits for the lock: it sleeps between two tries
  printf '%s\n' '#!/usr/bin/env bash' ": > '$C/hit'" "exec '$RSLEEP' \"\$@\"" > "$C/stub/sleep"; chmod +x "$C/stub/sleep"
}
CASE_ST="" CASE_DID=""
declare -a CASE_ARGS=()
verb() {  # verb <name>: sets the run file, the arguments, and the filter that is true once the command did its work
  XE=(-u HAWTHORNE_RUN)
  case "$1" in
    start) CASE_ST='.' CASE_ARGS=(task alpha T2 start) CASE_DID='.tasks[1].status == "running"' ;;
    text) CASE_ST='.' CASE_ARGS=(headsup --text "a synthetic text") CASE_DID='(.headsups | length) == 1' ;;
    release) CASE_ST='hu("H-1"; T("alpha"; "T2"))' CASE_ARGS=(headsup --release H-1) CASE_DID='.headsups[0].released_at != null' ;;
    shown) CASE_ST='hu("H-1"; null)' CASE_ARGS=(next) CASE_DID='.headsups[0].shown_at != null'; XE=(HAWTHORNE_RUN="$ID") ;;
  esac
}
c_kill() {  # c_kill <mock> <TERM|INT>
  local m=$1 sig=$2 v l was
  fresh "$m"; stub_mv
  for v in start text release shown; do
    l="F1 ($m), $sig, $v"; verb "$v"; state "$CASE_ST"; rm -f "$C/hit" "$C/go"; was=$(snap)
    launch "${CASE_ARGS[@]}"; hit "$l" || continue
    if [[ -e "$LOCK" ]]; then ok; else out=$(ls -la "$HWD"); bad "$l: fixture, the lock is held"; fi
    if [[ "$(living)" != 0 ]]; then ok; else out=$(ps -A -o pgid= -o stat= 2>&1 | head -n 5); bad "$l: fixture, the group can be seen"; fi
    kill "-$sig" -- "-$LP"; wait "$LP" 2>/dev/null
    if gone 300; then ok; else out="still running"; bad "$l: the signal ends it"; kill -KILL -- "-$LP" 2>/dev/null; fi
    eq "$l: it was stopped before its write" "$(q "$CASE_DID")" false
    if [[ "$v" != start ]]; then ok; else rm -f "$HWD"/.tmp.*; same "$l: nothing else was written" "$was"; fi
    if [[ -e "$LOCK" ]]; then
      # The next command would wait 10 s for it and refuse
      out="left: $LOCK"; bad "$l: the lock is let go"; bad "$l: the next command works"; rm -f "$LOCK"
    else
      ok; hwx "${CASE_ARGS[@]}"; code "$l: the next command works" 0
    fi
    eq "$l: and does its work" "$(q "$CASE_DID")" true
  done
}
c_nokill() {  # the twin: held up just the same, and not killed
  local m=$1 v l
  fresh "$m"; stub_mv
  for v in start text release shown; do
    l="F1 ($m), twin, $v"; verb "$v"; state "$CASE_ST"; rm -f "$C/hit" "$C/go"
    launch "${CASE_ARGS[@]}"; hit "$l" || continue
    : > "$C/go"; wait "$LP"; rc=$?; out=$(cat "$C/so" "$C/se")
    code "$l: it finishes" 0; eq "$l: its work is done" "$(q "$CASE_DID")" true; unlocked "$l"
  done
}
c_alone() {  # one process is killed while it waits for a lock that this test holds
  local m=$1 l was
  fresh "$m"; stub_sleep
  l="F1 ($m), the parent alone"
  state '.'; was=$(snap); printf '%s\n' "$$" > "$LOCK"
  launch task alpha T2 start
  if hit "$l"; then
    kill -TERM "$LP"; wait "$LP" 2>/dev/null
    # With the lock still held: a child left behind waits up to 10 s for it
    if gone 50; then ok; else out=$(ps -A -o pgid= -o pid= -o args= | awk -v g="$LP" '$1 == g'); bad "$l: nothing of it is left running"; fi
    if [[ -e "$LOCK" ]]; then ok; else out="gone: $LOCK"; bad "$l: someone else's lock stays"; fi
    rm -f "$LOCK"; sleep 3
    eq "$l: the task is still pending" "$(q '.tasks[1].status')" pending
    rm -f "$HWD"/.tmp.*; same "$l: nothing was written" "$was"
    kill -KILL -- "-$LP" 2>/dev/null; rm -f "$LOCK"
  fi
  l="F1 ($m), the parent alone, twin"
  state '.'; rm -f "$C/hit"; printf '%s\n' "$$" > "$LOCK"
  launch task alpha T2 start
  if hit "$l"; then
    rm -f "$LOCK"; wait "$LP"; rc=$?; out=$(cat "$C/so" "$C/se")
    code "$l: it gets the lock" 0; eq "$l: the task runs" "$(q '.tasks[1].status')" running; unlocked "$l"
  fi
}
c_same() {  # what a start that is refused does today
  local m=$1 was h
  fresh "$m"
  for h in 'hu("H-1"; T("alpha"; "T2"))' 'hu("H-1"; T("alpha"; null))'; do
    state "$h"; was=$(snap); hwx task alpha T2 start
    code "F1 ($m), a held start, $h" 3; same "F1 ($m), a held start, $h: nothing changed" "$was"; unlocked "F1 ($m), a held start, $h"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'case "${!#}" in *run-*.json) echo "mv: synthetic failure" >&2; exit 1 ;; esac' "exec '$RMV' \"\$@\"" > "$C/stub/mv"
  chmod +x "$C/stub/mv"
  for h in '.' 'hu("H-1"; T("alpha"; "T3"))'; do
    XE=(-u HAWTHORNE_RUN PATH="$C/stub:$PATH")
    state "$h"; was=$(snap); hwx task alpha T2 start
    code "F1 ($m), a start that can't write, $h" 2; has "F1 ($m), a start that can't write, $h: today's message" 'nothing was changed'
    same "F1 ($m), a start that can't write, $h: nothing changed" "$was"; unlocked "F1 ($m), a start that can't write, $h"
    XE=(-u HAWTHORNE_RUN)
    hwx task alpha T2 start; code "F1 ($m), twin, a start that can, $h" 0; unlocked "F1 ($m), twin, a start that can, $h"
  done
}

# ---- F2: a hold released while the lead wraps up the spec ---------------------------------------------------------------
wrap() { hwx spec alpha "done" --verify-line "$VLINE" "$@"; }
refused() {  # refused <label> <the task next hands out>: the wrap-up is refused, changes nothing, and next has the work
  local was
  was=$(snap); wrap --partial
  code "$1: the wrap-up is refused" 2; has "$1: it says to run next" "haw""thorne next"; same "$1: nothing changed" "$was"
  unlocked "$1"
  eq "$1: the spec is open" "$(q '.specs[0].finished')" false
  nx "$1, then" "task $2"
}
wraps() {  # wraps <label> [<partial, as recorded>]: the wrap-up that was just run went through
  code "$1: the wrap-up's exit" 0
  eq "$1: the spec is wrapped up" "$(q -c '.specs[0] | [.finished, .partial]')" "[true,${2:-true}]"
}
c_release() {  # through the lead's and the user's own verbs
  local m=$1 l r id st want
  fresh "$m"
  # what is left of alpha and its holds | the ids to release | the task that is free then
  for r in 'only_T2 | hu("H-1"; T("alpha"; "T2"))|H-1|T2' \
    'hu("H-1"; T("alpha"; null))|H-1|T2' \
    'hu("H-1"; T("alpha"; "T2")) | hu("H-2"; T("alpha"; "T3"))|H-1|T2' \
    'hu("H-1"; T("alpha"; "T2")) | hu("H-2"; T("alpha"; "T3"))|H-2|T3' \
    'only_T2 | hu("H-1"; T("alpha"; "T2")) | hu("H-2"; T("alpha"; null))|H-1 H-2|T2'; do
    want=${r##*|}; st=${r%|*}; id=${st##*|}; st=${st%|*}; l="F2 ($m), $st, released: $id"
    state "$st"; nx "$l: before" "spec alpha partial"
    # shellcheck disable=SC2086  # a list of ids
    for id in $id; do hwx headsup --release "$id"; code "$l: the release of $id" 0; done
    refused "$l" "alpha/$want"
  done
  # Once it is held again, or done, the same wrap-up goes through
  state 'only_T2 | hu("H-1"; T("alpha"; "T2"); REL)'; wrap --partial; code "F2 ($m), refused, then held again: fixture" 2
  hwx headsup --text 'leave it after all' --hold alpha/T2; code "F2 ($m), refused, then held again: the hold" 0
  wrap --partial; wraps "F2 ($m), refused, then held again"
}
c_late() {  # the hold changes while the wrap-up waits for the lock: what counts is what is there when it writes
  local m=$1 l v was HELD='only_T2 | hu("H-1"; T("alpha"; "T2"))' FREE='only_T2 | hu("H-1"; T("alpha"; "T2"); REL)'
  fresh "$m"; stub_sleep
  for v in released held; do
    l="F2 ($m), $v while the wrap-up waits"
    if [[ "$v" == released ]]; then state "$HELD"; else state "$FREE"; fi
    rm -f "$C/hit"; printf '%s\n' "$$" > "$LOCK"
    launch spec alpha "done" --partial --verify-line "$VLINE"; hit "$l" || continue
    if [[ "$v" == released ]]; then state "$FREE"; else state "$HELD"; fi
    was=$(snap); rm -f "$LOCK"; wait "$LP"; rc=$?; out=$(cat "$C/so" "$C/se")
    if [[ "$v" == held ]]; then wraps "$l"
    else code "$l: it is refused" 2; has "$l: it says to run next" "haw""thorne next"; same "$l: nothing changed" "$was"; fi
    unlocked "$l"
  done
}
c_wraps() {
  local m=$1 s
  fresh "$m"
  for s in 'only_T2 | hu("H-1"; T("alpha"; "T2"))' 'hu("H-1"; T("alpha"; null))' \
    'only_T2 | hu("H-1"; T("alpha"; "T2"); REL) | hu("H-2"; T("alpha"; null))' \
    'only_T2 | hu("H-1"; T("alpha"; null); REL) | hu("H-2"; T("alpha"; "T2"))' \
    'to("alpha/T2"; "done") | to("alpha/T3"; "parked") | hu("H-1"; T("alpha"; "T4"); REL)' \
    'to("alpha/T2"; "done") | to("alpha/T3"; "parked") | hu("H-1"; T("alpha"; null); REL)' \
    'only_T2 | to("alpha/T2"; "parked") | hu("H-1"; T("alpha"; "T2"); REL)' \
    'to("alpha/T2"; "done") | to("alpha/T3"; "parked") | hu("H-1"; T("alpha"; "T2"); REL)' \
    'only_T2 | hu("H-1"; T("beta"; "T1"); REL)' 'only_T2 | hu("H-1"; T("beta"; null); REL)' \
    'only_T2 | to("alpha/T1"; "pending") | hu("H-1"; T("beta"; "T1"); REL)' \
    'hu("H-1"; T("alpha"; "T4"); REL)' 'only_T2 | hu("H-1"; null; REL)' 'only_T2 | hu("H-1"; null)' 'only_T2' '.' 'only_T2 | .headsups = []' \
    'only_T2 | hu("H-1"; T("alpha"; "T2"); REL) | .stop_reason = "stopped"' \
    'hu("H-1"; T("alpha"; null); REL) | .stop_reason = "budget"'; do
    state "$s"; wrap --partial; wraps "F2 ($m), twin, $s"; unlocked "F2 ($m), twin, $s"
  done
  state 'only_T2 | hu("H-1"; T("alpha"; "T2"); REL)'; printf 'stopped\n' > "$HWD/stop"
  wrap --partial; wraps "F2 ($m), twin, the stop file"
  for s in 'only_T2 | hu("H-1"; T("alpha"; "T2"); REL)' 'only_T2'; do
    state "$s"; wrap; wraps "F2 ($m), without --partial, $s" false
  done
}
c_damaged() {  # everything counts as held, so there is nothing that next would hand out
  local m=$1 v
  fresh "$m"
  for v in '"damaged"' 'null' '{}' '7' '[entry("H-1"; T("alpha"; "T2"); REL), "x"]' '[entry("H-1"; T("alpha"; "T2"); REL), null]' \
    '[entry("H-1"; T("alpha"; null); REL) | del(.shown_at)]' '[entry("H-1"; T("alpha"; "T2"); REL), (entry("H-2"; null; null) | .id = 2)]'; do
    state "only_T2 | .headsups = $v"; nx "F2 ($m), a damaged list, $v: before" "spec alpha partial"
    wrap --partial; wraps "F2 ($m), a damaged list, $v"
  done
}

# ---- Runs --------------------------------------------------------------------------------------------------------------
CASES=${HU_CASES:-"release wraps late kill:TERM kill:INT nokill alone same damaged"}
for m in web workspace; do place "$m"; done
for t in $CASES; do
  for m in web workspace; do
    # shellcheck disable=SC2086  # an empty second argument is no argument
    a=""; [[ "$t" != *:* ]] || a=${t#*:}
    par "c_${t%%:*}" "$m" ${a:+"$a"}
  done
done
collect
finish
