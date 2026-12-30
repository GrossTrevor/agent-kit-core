#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, stub scripts, markdown and hostile values meant literally
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-headsup T3 (R12, R17, R20-R25): what the user sees of a heads-up, on both mocks.
#   - R21: the report's "Heads-ups" section, between "Needs you" and "Decided for you": id, text, hold, and when it was
#     sent, first shown and released, or "the lead never saw it".
#   - R22: "Held by you" under "Needs you", after the parked tasks: each hold in force, and what waits on the task.
#   - R23: MOVED and "check it" stay whatever a heads-up says; the ones that expected the move are named beside it.
#   - R25: the text is one line in one code span, wherever the report prints it, and nothing in it runs.
#   - R17: a list that can't be read (damaged, headsup.sh gone, a jq that fails) is said to be so, never shown as none,
#     and the rest of the report is still written.
#   - R20: `status` lists each one in force; `resume` names only those that hold work.
#   - R24: a run with heartbeats and a halftime push on sends counts and nothing else.
#   - R12: with no heads-up, the report and `status` against text that this test holds.
# Wording that requirements.md and plan.md leave open isn't pinned. HU_CASES picks cases by name.
# Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW DECISION_JUDGE_CMD GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED
unset MOAB_STAGE_RUN CLAUDE_PROJECT_DIR AGENT_ISOLATION GUARD_HOOK RUN_FOLD_FIXUPS KIT_NAME NOTIFY_ACTIONS HW_NOTIFY_SECS
unset IDENTIFIER_PATTERNS
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC CORE
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
umask 022
HW="$CORE/bin/hawthorne"
ID=20261221T010000Z NOW=1893456000 AT=2030-01-01T00:00:00Z
JOBS=3 LIVE=$$
mkdir -p "$WORK/res" "$WORK/c" "$HOME/.claude" || exit 2
cleanup() {
  local f
  for f in "$WORK"/night-*/*/.agent/hawthorne/pid; do if [[ -f "$f" ]]; then kill "$(cat "$f")" 2>/dev/null; fi; done
  return 0
}
trap cleanup EXIT

# ---- The stubs ---------------------------------------------------------------------------------------------------------
# Session n runs $STUB_DIR/plan-<n>, or with none works as a lead does. Each costs $COST. Past 6 it stops the run.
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
if (( n > 6 )); then printf 'stopped\n' > .agent/hawthorne/stop
elif [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"
else lead; fi
jq -cn --argjson c "${COST:-0.01}" '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: $c, is_error: false, permission_denials: [],
  structured_output: {outcome: "stop-said", summary: "Nothing left.", tasks: []}}'
sleep 0.2  # so the stream has the event on disk before the session counts as ended
EOF
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/codex"
printf '%s\n' '#!/usr/bin/env bash' 'l=$(cat); [[ -z "${SENT:-}" ]] || printf "%s\n" "$l" >> "$SENT"' > "$WORK/bin/notify"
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
  # Neither command renders the page, so what `status` prints of it is this
  printf 'page line %s\n' 1 2 3 4 5 6 7 > ".agent/hawthorne/run-$ID.md"
  cp ".agent/hawthorne/run-$ID.json" "$WORK/run-$m.json"
  cd "$WORK" || exit 2
}
fresh() {  # fresh <mock>: a copy of its checkout becomes the current one
  NCO=$((NCO + 1)); M=$1 C="$WORK/c/$CN.$NCO"
  cp -R "$WORK/tpl-$M" "$C" || exit 2
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then P="$C/webapp"; else P="$C/root"; fi
  HWD="$P/.agent/hawthorne" J="$P/.agent/hawthorne/run-$ID.json" R="$P/.agent/hawthorne/report-$ID.md"
  XE=(-u HAWTHORNE_RUN)
}
# Every edit sees these. hu(id; hold; shown_at; released_at) appends a record as the script writes it. Each time has
# its own minute, so a check on the minute holds however a time is printed.
DEFS='def to($k; $s): .tasks |= map(if "\(.slug)/\(.id)" == $k then .status = $s else . end);
  def T($s; $t): {slug: $s, task: $t};
  def SEEN: "2026-12-21T02:22:00Z"; def REL: "2026-12-21T03:33:00Z";
  def words($i): "words " + ({"H-1": "one", "H-2": "two", "H-3": "three", "H-4": "four"}[$i] // "more");
  def entry($i; $h; $s; $r): {id: $i, at: "2026-12-21T01:11:00Z", text: words($i), hold: $h, expect_base_move: false, shown_at: $s, released_at: $r};
  def hu($i; $h; $s; $r): .headsups = ((.headsups // []) + [entry($i; $h; $s; $r)]);
  def hu($i; $h): hu($i; $h; null; null);
  def park($k): .tasks |= map(if "\(.slug)/\(.id)" == $k then .status = "parked" | .parked = {kind: "question", waiting: "an answer"} else . end);
  def ended($moved): .finished_at = "2026-12-21T05:00:00Z" | .stop_reason = "all-parked" | .segment_started = null
    | .safety = {base_moved: $moved, remote_refs_moved: false, pushes_approved: 0, checkout: []};
'
edit() {  # edit <filter> [<jq args>...]
  local f=$1; shift
  if ! jq "$@" "$DEFS$f" "$J" > "$C/edit.json" || ! cat "$C/edit.json" > "$J"; then echo "Bail out! can't edit the run file: $f"; exit 2; fi
}
state() { rm -f "$HWD/stop"; cat "$WORK/run-$M.json" > "$J"; edit "$@"; }  # the run file from its start, then the edit
hwx() {  # hwx <args...>: hawthorne from $P with the environment $XE; stdout in $C/so, both in $out, the exit in $rc
  (cd "$P" && env "${XE[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" KIT_STATUS_NOW="$AT" timeout 60 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}

# ---- Reading the report ------------------------------------------------------------------------------------------------
TODAY="Needs you|Decided for you|Filed for later|Morning actions|Evidence|Timeline|Next run"
WITH="Needs you|Heads-ups|Decided for you|Filed for later|Morning actions|Evidence|Timeline|Next run"
CANT="([Cc]an.t|[Cc]annot|[Cc]ouldn.t|[Cc]ould not)"
UNREAD="$CANT.*[Hh]eads-ups?|[Hh]eads-ups?.*$CANT"
rep() {  # rep <label> [<filter> [<jq args>...]]: the report of the run file with that edit, whole
  local l=$1; shift
  if (( $# )); then state "$@"; fi
  rm -f "$R"; hwx report; code "$l: the report's exit" 0
  if [[ -s "$R" ]]; then ok; else bad "$l: the report is written"; : > "$R"; fi
}
heads() { sed -n 's/^## //p' "$R" | paste -sd'|'; }
sec() { awk -v h="## $1" '/^## /{on = ($0 == h)} on' "$R"; }  # sec <heading>: that section of the report
about() {  # about <H-n>: its part of the Heads-ups section, up to the next one's
  sec Heads-ups | awk -v id="$1" '{ line = $0; while (match(line, /H-[0-9]+/)) { on = (substr(line, RSTART, RLENGTH) == id); line = ""; } } on'
}
needs() {  # needs <slug> <task>: what "Needs you" says of that task, up to the next task's
  sec "Needs you" | awk -v re="^$1[/ ]$2\$" '/^##/ { on = 0 }
    { line = $0; if (match(line, /(alpha|beta)[\/ ]T[0-9]+/)) on = (substr(line, RSTART, RLENGTH) ~ re) } on'
}

# ---- R21: the section --------------------------------------------------------------------------------------------------
c_section() {
  local m=$1 l k
  fresh "$m"
  # Each alone, beside a twin that differs in one field
  rep "sent ($m)" 'hu("H-1"; null)'
  eq "R21 ($m): where the section stands" "$(heads)" "$WITH"
  out=$(about H-1); has "sent ($m): the text" 'words one'; has "sent ($m): when" '01:11'; has "sent ($m): never shown" 'the lead never saw it'; hasnt "sent ($m): no hold" 'alpha|beta'
  rep "shown ($m)" 'hu("H-1"; null; SEEN; null)'
  out=$(about H-1); has "shown ($m): when" '02:22'; has "shown ($m): and when it was sent" '01:11'; hasnt "shown ($m): it was seen" 'never saw'; hasnt "shown ($m): no release" '03:33'
  rep "released ($m)" 'hu("H-1"; null; SEEN; REL)'
  out=$(about H-1); has "released ($m): when" '03:33'; has "released ($m): when it was shown" '02:22'; hasnt "released ($m): it was seen" 'never saw'
  rep "released unseen ($m)" 'hu("H-1"; null; null; REL)'
  out=$(about H-1); has "released unseen ($m): when" '03:33'; has "released unseen ($m): never shown" 'the lead never saw it'
  rep "a hold on a task ($m)" 'hu("H-1"; T("alpha"; "T3"))'
  out=$(about H-1); has "a hold on a task ($m)" 'alpha[/ ]T3'
  rep "a hold on a spec ($m)" 'hu("H-1"; T("alpha"; null))'
  out=$(about H-1); has "a hold on a spec ($m)" 'alpha'; hasnt "a hold on a spec ($m): no task, and no null" 'alpha[/ ](T[0-9]|null)'
  # Together: each keeps its own
  l="four of them ($m)"
  rep "$l" 'hu("H-1"; null; SEEN; null) | hu("H-2"; T("alpha"; "T2")) | hu("H-3"; T("beta"; null); SEEN; REL) | hu("H-4"; null; null; REL)'
  eq "$l: in the order they were sent" "$(sec Heads-ups | grep -oE 'H-[0-9]+' | uniq | paste -sd' ')" "H-1 H-2 H-3 H-4"
  out=$(about H-1); has "$l: H-1" 'words one'; has "$l: H-1 was shown" '02:22'; hasnt "$l: H-1, nothing of the others" 'never saw|03:33|alpha|beta|words (two|three|four)'
  out=$(about H-2); has "$l: H-2" 'words two'; has "$l: H-2 holds" 'alpha[/ ]T2'; has "$l: H-2 unseen" 'the lead never saw it'; hasnt "$l: H-2, nothing of the others" '02:22|03:33|beta'
  out=$(about H-3); has "$l: H-3" 'words three'; has "$l: H-3 holds" 'beta'; has "$l: H-3 released" '03:33'; hasnt "$l: H-3, nothing of the others" 'never saw|alpha'
  out=$(about H-4); has "$l: H-4" 'words four'; has "$l: H-4 released" '03:33'; has "$l: H-4 unseen" 'the lead never saw it'; hasnt "$l: H-4, nothing of the others" '02:22|alpha|beta'
  # The times aren't checked by the one definition of a sound list, so one that is damaged must cost only itself
  for k in 'del(.headsups[0].at)' '.headsups[0].at = 5' '.headsups[0].at = {a: [1]}'; do
    rep "a damaged time ($m), $k" 'hu("H-1"; T("alpha"; "T2")) | '"$k"
    eq "a damaged time ($m), $k: every section" "$(heads)" "$WITH"; out=$(about H-1); has "a damaged time ($m), $k: the text" 'words one'
  done
}

# ---- R22: held at the end ----------------------------------------------------------------------------------------------
nothing_held() {  # nothing_held <label>: "Needs you" is as it is without the heads-up
  out=$(sec "Needs you"); hasnt "$1: nothing is held" 'Held by you|H-[0-9]'
}
c_needs() {
  local m=$1 l a b
  fresh "$m"
  l="T3 held ($m)"; rep "$l" 'hu("H-1"; T("alpha"; "T3"))'
  out=$(sec "Needs you"); has "$l: whose it is" 'Held by you'; hasnt "$l: something needs you" 'Nothing is parked'
  out=$(needs alpha T3); has "$l: the heads-up" 'H-1'; has "$l: what waits on it" 'T4'
  hasnt "$l: T4 isn't held itself" 'T2'; out=$(needs alpha T2)$(needs alpha T4)$(needs beta T1); eq "$l: no other task" "$out" ""
  l="T3 released ($m)"; rep "$l" 'hu("H-1"; T("alpha"; "T3"); SEEN; REL)'; nothing_held "$l"; has "$l: twin, nothing is parked" '^Nothing is parked\.$'
  l="no hold ($m)"; rep "$l" 'hu("H-1"; null)'; nothing_held "$l"; has "$l: twin, nothing is parked" '^Nothing is parked\.$'
  l="T2 held ($m)"; rep "$l" 'hu("H-1"; T("alpha"; "T2"))'
  out=$(needs alpha T2); has "$l: the heads-up" 'H-1'; hasnt "$l: nothing waits on it" 'T[134]'
  l="alpha held ($m)"; rep "$l" 'hu("H-1"; T("alpha"; null))'
  for a in T2 T3 T4; do out=$(needs alpha "$a"); has "$l: $a" 'H-1'; done
  out=$(needs alpha T3); has "$l: what waits on T3" 'T4'
  out=$(needs alpha T1)$(needs beta T1); eq "$l: not the finished task, nor the other spec's" "$out" ""
  # Two holds on one task, and each of them released
  l="T2 held twice ($m)"; a='hu("H-1"; T("alpha"; "T2"))' b='hu("H-2"; T("alpha"; null))'
  rep "$l" "$a | $b"; out=$(needs alpha T2); has "$l: the first" 'H-1'; has "$l: the second" 'H-2'
  out=$(needs alpha T3); has "$l: T3 has the second" 'H-2'; hasnt "$l: T3 hasn't the first" 'H-1'
  rep "$l, the first released" 'hu("H-1"; T("alpha"; "T2"); null; REL) | '"$b"; out=$(needs alpha T2); has "$l, the first released: the second" 'H-2'; hasnt "$l, the first released: not the first" 'H-1'
  rep "$l, the second released" "$a"' | hu("H-2"; T("alpha"; null); null; REL)'; out=$(needs alpha T2); has "$l, the second released: the first" 'H-1'; hasnt "$l, the second released: not the second" 'H-2'
  out=$(needs alpha T3); eq "$l, the second released: T3 is free" "$out" ""
  # The same task id in two specs
  l="beta/T1 held ($m)"; rep "$l" 'to("alpha/T1"; "pending") | hu("H-1"; T("beta"; "T1"))'; out=$(needs beta T1); has "$l" 'H-1'; out=$(needs alpha T1); eq "$l: not alpha/T1" "$out" ""
  # Only a pending task is held
  for a in running "done"; do l="T2 $a with a hold ($m)"; rep "$l" "to(\"alpha/T2\"; \"$a\") | hu(\"H-1\"; T(\"alpha\"; \"T2\"))"; nothing_held "$l"; done
  l="T2 parked with a hold ($m)"; rep "$l" 'park("alpha/T2") | hu("H-1"; T("alpha"; "T2"))'; nothing_held "$l"; has "$l: it is parked" 'Parked because'
  l="T2 parked, T3 held ($m)"; rep "$l" 'park("alpha/T2") | hu("H-1"; T("alpha"; "T3"))'
  out=$(sec "Needs you"); has "$l: the parked one" 'Parked because'; has "$l: the held one" 'Held by you'
  a=$(grep -n 'Waiting on:' <<<"$out" | head -n 1 | cut -d: -f1); b=$(grep -n 'Held by you' <<<"$out" | head -n 1 | cut -d: -f1)
  if [[ -n "$a" && -n "$b" ]] && (( a < b )); then ok; else bad "$l: the held one comes after the parked one"; fi
}

# ---- R23: the base -----------------------------------------------------------------------------------------------------
base_line() { grep -F '**Base branch `trunk`:**' "$R"; }
c_base() {
  local m=$1 l k X='.headsups[-1].expect_base_move = true'
  fresh "$m"
  rep "moved, none sent ($m)" 'ended(true)'; eq "moved, none sent ($m): as today" "$(base_line)" '- **Base branch `trunk`:** MOVED during the run: check it'
  l="moved, not expected ($m)"; rep "$l" 'ended(true) | hu("H-1"; null)'; out=$(base_line); has "$l" 'MOVED during the run: check it'; hasnt "$l: none is named" 'H-[0-9]'
  l="moved, expected ($m)"; rep "$l" "ended(true) | hu(\"H-1\"; null) | $X"; out=$(base_line); has "$l" 'MOVED during the run: check it.*H-1'
  eq "$l: on one line" "$(base_line | wc -l | tr -d ' ')" 1
  l="moved, one of three ($m)"; rep "$l" "ended(true) | hu(\"H-1\"; null) | hu(\"H-2\"; T(\"alpha\"; \"T2\")) | $X | hu(\"H-3\"; null)"; out=$(base_line); has "$l" 'MOVED during the run: check it.*H-2'; hasnt "$l: only that one" 'H-[13]'
  l="moved, two expected it, one released ($m)"; rep "$l" "ended(true) | hu(\"H-1\"; null; SEEN; REL) | $X | hu(\"H-2\"; null) | $X"; out=$(base_line); has "$l" 'MOVED during the run: check it.*H-1.*H-2'
  l="not moved, expected ($m)"; rep "$l" "ended(false) | hu(\"H-1\"; null) | $X"; out=$(base_line); has "$l" 'unchanged'; hasnt "$l" 'MOVED|check it'
  rep "not moved, none sent ($m)" 'ended(false)'; eq "not moved, none sent ($m): as today" "$(base_line)" '- **Base branch `trunk`:** unchanged'
  # Whatever the list looks like, a base that moved is still said to have moved
  for k in '.headsups = "damaged"' '.headsups = null' "hu(\"H-1\"; null) | $X | .headsups += [5]" 'hu("H-1"; null) | del(.headsups[0].expect_base_move)' \
    'hu("H-1"; null) | .headsups[0].expect_base_move = "$(false)"' 'hu("H-1"; null) | .headsups[0].expect_base_move = [1]'; do
    l="moved ($m), $k"; rep "$l" "ended(true) | $k"; out=$(base_line); has "$l" 'MOVED during the run: check it'
    out=$(heads); eq "$l: every section" "${out/Heads-ups|/}" "$TODAY"
  done
}

# ---- R25: only data ----------------------------------------------------------------------------------------------------
c_text() {
  local m=$1 can txt long k n six=424242
  fresh "$m"; can="$C/canary"
  # One code span: an even number of backticks before the one that opens it, none inside
  local SPAN='^[^`]*(`[^`]*`[^`]*)*`[^`]*MARKA[^`]*MARKZ[^`]*`'
  txt='MARKA ## heading [link](https://example.invalid/x) `code` ``two`` <b>html</b> | pipe %s \n $(touch '"$can"') `touch '"$can"'` MARKZ'
  for k in 'hu("H-1"; null)' 'hu("H-1"; T("alpha"; "T3"))'; do
    rep "a text with markdown ($m), $k" "$k | .headsups[0].text = \$x" --arg x "$txt"
    eq "a text with markdown ($m), $k: every section, and no other" "$(heads)" "$WITH"
    out=$(sec Heads-ups | grep -F MARKA); eq "a text with markdown ($m), $k: one line in its section" "$(grep -c '' <<<"$out")" 1
    out=$(grep -E 'MARKA|MARKZ' "$R"); n=$(grep -c '' <<<"$out"); eq "a text with markdown ($m), $k: one code span, wherever it stands" "$(grep -cE -- "$SPAN" <<<"$out")" "$n"
    for w in '## heading' '[link](https://example.invalid/x)' '<b>html</b>' 'pipe %s \n $(touch '; do
      out=$(grep -E 'MARKA|MARKZ' "$R")  # again: a failed eq leaves its own text there
      if grep -qF -- "$w" <<<"$out"; then ok; else bad "a text with markdown ($m), $k: '$w' is kept"; fi
    done
  done
  # What the verb would have cleaned: the run file is the lead's to write
  rep "a text with newlines ($m)" 'hu("H-1"; T("alpha"; "T3")) | .headsups[0].text = "MARKA\n## Fake\n### Fake\r\u001b[31m- fake MARKZ"'
  eq "a text with newlines ($m): no section of its own" "$(heads)" "$WITH"; out=$(sec Heads-ups); hasnt "a text with newlines ($m): one line" '^(#+ Fake|- fake)'
  has "a text with newlines ($m): one line, one span" "$SPAN"; hasnt "a text with newlines ($m): no escape code" $'\x1b'
  rep "a hold with newlines ($m)" 'hu("H-1"; T("alpha\n## Fake"; "T3\n## Fake"))'
  eq "a hold with newlines ($m): no section of its own" "$(heads)" "$WITH"
  long="MARKA $(printf 'é%.0s' $(seq 1 188)) MARKZ"
  rep "200 characters ($m)" 'hu("H-1"; null) | .headsups[0].text = $x' --arg x "$long"
  out=$(sec Heads-ups); if grep -qF -- "$long" <<<"$out"; then ok; else bad "200 characters ($m): whole"; fi
  rep "an account id ($m)" 'hu("H-1"; null) | .headsups[0].text = $x' --arg x "account $six$six moves"
  out=$(cat "$R"); hasnt "an account id ($m): redacted, like the rest" "$six$six"; has "an account id ($m): the text is there" 'account .* moves'
  # `status` prints it as it is
  state 'hu("H-1"; T("alpha"; "T3")) | .headsups[0].text = $x' --arg x "$txt"; hwx status; code "status, a text with markdown ($m)" 0
  if grep -qF -- "$txt" <<<"$out"; then ok; else bad "status, a text with markdown ($m): printed plainly"; fi
  if [[ -e "$can" ]]; then out=$can; bad "R25 ($m): the text was run"; else ok; fi
}

# ---- R17: it can't be read ---------------------------------------------------------------------------------------------
unread() {  # unread <label> <file>: the report says it can't read the heads-ups, and has every section of today
  local h
  h=$(heads); eq "$1: every section of today" "${h/Heads-ups|/}" "$TODAY"
  out=$(cat "$R"); has "$1: it says so" "$UNREAD"
}
c_damaged() {
  local m=$1 k l t
  local -a BAD=(
    '"a string"' 'null' '{}' '7' 'false' '[entry("H-1"; T("alpha"; "T2"); null; null), "x"]' '[entry("H-1"; null; null; null), {text: "no id"}]'
    '[entry("H-1"; null; null; null) | .text = 5]' '[entry("H-1"; "alpha/T3"; null; null)]' '[entry("H-1"; null; 5; null)]' '[entry("H-1"; null; null; null) | del(.released_at)]'
  )
  fresh "$m"
  for (( k = 0; k < ${#BAD[@]}; k++ )); do
    l="R17 ($m) $k, ${BAD[k]}"
    rep "$l" "to(\"alpha/T3\"; \"running\") | .headsups = ${BAD[k]}"; unread "$l"
    out=$(sec "Needs you"); has "$l: under Needs you" "$UNREAD"; hasnt "$l: something needs you" 'Nothing is parked'
    for t in 'alpha T2' 'alpha T4' 'beta T1'; do has "$l: $t counts as held" "${t/ /[/ ]}"; done
    hasnt "$l: a finished task doesn't" 'alpha[/ ]T1'
    hwx status; code "$l: status" 0; has "$l: status, the counts" '^1/5 tasks done'; has "$l: status doesn't pass over it" '[Hh]eads-up'
  done
  rep "R17 ($m), nothing pending" '.tasks |= map(.status = "done") | .headsups = "damaged"'; unread "R17 ($m), nothing pending"
  for k in '[entry("H-1"; null; null; null)]' '[entry("H-1"; T("alpha"; "T2"); SEEN; REL)]'; do
    rep "R17 ($m), twin, a sound list: $k" ".headsups = $k"; out=$(cat "$R"); hasnt "R17 ($m), twin, a sound list: $k" "$UNREAD"
  done
}
c_library() {  # headsup.sh doesn't load, or jq fails on the list
  local m=$1 lib v n HW sound
  fresh "$m"; mkdir "$C/core" "$C/stub"; cp -R "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/templates" "$C/core/" || { out=$C; bad "library ($m): fixture"; return; }
  [[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$C/core/"
  HW="$C/core/bin/hawthorne" lib="$C/core/lib/hawthorne/headsup.sh"
  cp "$lib" "$C/lib.sh" || { out=$lib; bad "library ($m): fixture, the file"; return; }
  n=$(grep -n 'def hw_held' "$C/lib.sh" | head -n 1 | cut -d: -f1)
  [[ "$n" =~ ^[0-9]+$ ]] || { out=$n; bad "library ($m): fixture, where to cut"; return; }
  rep "library ($m), whole, none sent" 'ended(true)'; sound=$(cat "$R")
  rep "library ($m), whole: twin" 'hu("H-1"; T("alpha"; "T2"))'; out=$(cat "$R"); hasnt "library ($m), whole: twin" "$UNREAD"
  for v in missing cut blank; do
    case "$v" in
      missing) rm "$lib" ;;
      cut) head -n "$((n - 1))" "$C/lib.sh" > "$lib" ;;
      blank) printf '%s\n' '# shellcheck shell=bash' "HW_HOLD_JQ=''" > "$lib" ;;
    esac
    rep "library ($m), $v, none sent" 'ended(true)'
    if [[ "$(cat "$R")" == "$sound" ]]; then ok; else out=$(diff <(printf '%s\n' "$sound") "$R"); bad "library ($m), $v, none sent: the report is as before"; fi
    rep "library ($m), $v" 'ended(true) | hu("H-1"; T("alpha"; "T2")) | .headsups[0].expect_base_move = true'; unread "library ($m), $v"
    out=$(base_line); has "library ($m), $v: the base" 'MOVED during the run: check it'
    hwx status; code "library ($m), $v: status" 0; out=$(cat "$C/so"); has "library ($m), $v: status, the counts" '^1/5 tasks done'; has "library ($m), $v: status doesn't pass over it" '[Hh]eads-up'
  done
  cp "$C/lib.sh" "$lib"
  printf '%s\n' '#!/usr/bin/env bash' 'for a in "$@"; do case "$a" in *headsups*) echo "jq: synthetic failure" >&2; exit 5 ;; esac; done' "exec $(command -v jq) \"\$@\"" > "$C/stub/jq"
  chmod +x "$C/stub/jq"
  state 'ended(true) | hu("H-1"; T("alpha"; "T2")) | .headsups[0].expect_base_move = true'
  XE=(-u HAWTHORNE_RUN PATH="$C/stub:$PATH")
  rep "a failed read ($m)"; unread "a failed read ($m)"; out=$(base_line); has "a failed read ($m): the base" 'MOVED during the run: check it'
  hwx status; code "a failed read ($m): status" 0; out=$(cat "$C/so"); has "a failed read ($m): status, the counts" '^1/5 tasks done'; has "a failed read ($m): status doesn't pass over it" '[Hh]eads-up'
}

# ---- R20: status -------------------------------------------------------------------------------------------------------
c_status() {
  local m=$1 l e
  fresh "$m"
  for e in '.' 'ended(false)'; do
    l="status ($m), $e"
    state "$e"' | hu("H-1"; null; SEEN; null) | hu("H-2"; T("alpha"; "T3")) | hu("H-3"; T("beta"; null); SEEN; REL) | hu("H-4"; T("beta"; null))'; hwx status
    code "$l" 0; has "$l: one in force" 'H-1.*words one'; has "$l: one that holds a task" 'H-2'; has "$l: its text" 'words two'; has "$l: its hold" 'alpha[/ ]T3'
    has "$l: one that holds a spec" 'H-4'; has "$l: its text too" 'words four'; has "$l: its hold too" 'beta'; hasnt "$l: a hold on a spec names no task" 'beta[/ ](T|null)'
    hasnt "$l: not the released one" 'H-3|words three'
    out=$(cat "$C/so"); has "$l: the rest as before" '^1/5 tasks done, 0 parked$'; has "$l: and the page" '^page line 7$'
  done
  state 'hu("H-1"; T("alpha"; "T3"); SEEN; REL)'; hwx status; code "status ($m), all released" 0; hasnt "status ($m), all released: none is listed" 'H-1|words one'
  state '.'; hwx status; hasnt "status ($m), none sent" '[Hh]eads-up'
}

# ---- R12: no heads-up was ever sent ------------------------------------------------------------------------------------
c_before() {
  local m=$1
  fresh "$m"
  state '.'; hwx status; eq "R12 ($m): status" "$rc $out" "0 run $ID: running
1/5 tasks done, 0 parked
current task: none
budget left: 0h 43m
--- run file: .agent/hawthorne/run-$ID.md
page line 2
page line 3
page line 4
page line 5
page line 6
page line 7"
  rep "R12 ($m), nothing parked" 'ended(true)'
  page "0 parked, stopped: all-parked" "Nothing is parked." \
    '- **Base branch `trunk`:** MOVED during the run: check it
- **Remote-tracking refs:** unchanged
- **Pushes the gate approved:** 0' "- **Not finished:** alpha T2, alpha T3, alpha T4, beta T1" > "$C/want.md"
  if cmp -s "$C/want.md" "$R"; then ok; else out=$(diff "$C/want.md" "$R"); bad "R12 ($m), nothing parked: the report, byte for byte"; fi
  rep "R12 ($m), one parked" 'park("alpha/T2")'
  page "1 parked, stopped: still running" "### alpha T2: goal of alpha T2
- **Parked because:** it needs a decision outside the rules
- **Waiting on:** an answer
- **Blocks:** nothing else in this run" \
    "- **Safety checks:** not run yet, because the run hasn't finished." "- **Answer or unblock first:** alpha T2
- **Not finished:** alpha T3, alpha T4, beta T1" > "$C/want.md"
  if cmp -s "$C/want.md" "$R"; then ok; else out=$(diff "$C/want.md" "$R"); bad "R12 ($m), one parked: the report, byte for byte"; fi
}
page() {  # page <the summary's end> <what needs you> <the safety lines> <what is left>: the whole report
  local pre=ship/ ship=mw-ship
  if [[ "$M" == workspace ]]; then pre=feature/ ship=ws-ship; fi
  printf '%s\n' "# Hawthorne report $ID" '' "**1/5 tasks, $1**" '' \
    "alpha: spec approved · 0/4 tasks · next: agent — /$ship alpha (plan it)" "beta: spec approved · 0/1 tasks · next: agent — /$ship beta (plan it)" '' \
    '## Needs you' '' "$2" '' '## Decided for you' '' 'Nothing was decided for you.' '' '## Filed for later' '' 'Not recorded for this run.' '' \
    '## Morning actions' '' \
    'Hawthorne pushed nothing, opened nothing, merged nothing and deployed nothing. These are yours, in order. Read the evidence file first.' \
    'Blocks with `#` lines are for bash; in zsh, run `setopt interactivecomments` first.' '' "Nothing finished, so there's nothing to push." '' \
    '## Evidence' '' '| spec | task | branch | verify |' '|---|---|---|---|' '| alpha | T1 | - | - |' '' \
    "- **alpha:** no change report: nothing reached \`${pre}alpha\`." "- **beta:** no change report: nothing reached \`${pre}beta\`." '' "$3" \
    "- **Gate log:** \`.agent/hawthorne/gate.log\`  ·  **Full stream:** \`.agent/hawthorne/stream-$ID.jsonl\`" '' \
    '## Timeline' '' '- **Time used:** 0h 00m of 1h 00m' '- **Tasks per hour:** not enough time to say' '- **Spend:** $0, as Claude Code estimates it' \
    '- **Lead sessions restarted:** 0' '- **alpha:** no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3' \
    '- **beta:** no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3' '' \
    '## Next run' '' "$4" "- **Then:** \`/decide\` for what's waiting, and \`/haw""thorne prep alpha beta\` if work is left." ''
}

# ---- Whole runs, with the stub lead: R24, and resume (R20) -------------------------------------------------------------
wait_finished() {
  local i
  for (( i = 0; i < 1200; i++ )); do
    [[ ! -f "$HWD/pid" && "$(jq -r '.finished_at // ""' "$J" 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; kill "$(cat "$HWD/pid")" 2>/dev/null; sleep 2; return 1
}
go() {  # go <label> <start|resume>: the run to its end; what the command printed stays in $said
  run timeout 90 "$HW" "$2" "$ID"; said=$out; code "$1: $2" 0
  if (( rc == 0 )); then wait_finished; fi
}
c_night() {
  local m=$1 p sp vc v l said="" pushes
  M=$m C="$WORK/night-$m"; mkdir -p "$C"; tree "$m" "$C"; P=$p HWD="$p/.agent/hawthorne"
  # A copy of the kit, so that both send the halftime push
  cp -R "$CORE/tests/mocks/$m" "$C/kit" || exit 2
  grep -v '^NOTIFY_ACTIONS=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$C/kit/kit/adapter.conf"; printf '\nNOTIFY_ACTIONS=on\n' >> "$C/kit/kit/adapter.conf"
  export STUB_DIR="$C/stub" KIT_ADAPTER="$C/kit/kit/adapter.conf" SENT="$C/sent" COST=0.6; mkdir -p "$STUB_DIR"
  cd "$P" || return
  if [[ "$m" == web ]]; then sp=docs/specs vc='mock-verify fast' VLINE='VERIFY fast: PASS (1 steps)'
  else sp=specs vc='ws-verify quick' VLINE='ws-verify quick: OK (2 repos)'; echo $(( $(date +%s) + 36000 )) > .wskit/credential; fi
  export VLINE
  spec "$sp" alpha 3 "$vc"; printf 'synthetic\n' > .agent/notify-tag
  if [[ "$m" == web ]]; then git add .kit docs; git commit -qm spec; fi
  run "$HW" preflight alpha; code "night ($m): fixture, preflight" 0
  run "$HW" init alpha --budget 2h --retries 3 --max-usd 1 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "night ($m): fixture, init" 0
  local ID; ID=$(cat "$HWD/current"); J="$HWD/run-$ID.json" R="$HWD/report-$ID.md"; export RJ=$J
  for v in dry-run "overlay $ID" "approve $ID"; do
    # shellcheck disable=SC2086  # $v is a list of plain words
    run "$HW" $v; code "night ($m): fixture, ${v%% *}" 0
  done
  cp -a "$HWD" "$C/approved"

  # R24: a heartbeat every second, half the spend used by the first session, and a hold in force all along
  l="R24 ($m)"
  edit '.heartbeat_seconds = 1 | hu("H-1"; T("alpha"; "T3")) | .headsups[0].text = "MARKA private words MARKZ"'
  echo 'sleep 3; lead' > "$STUB_DIR/plan-1"; go "$l" start
  pushes=$(cat "$SENT" 2>/dev/null); out=$pushes
  has "$l: heartbeats went out" 'tasks done, 0 parked, running"'; has "$l: and the last one" 'stopped: all-parked"'; has "$l: and the halftime push" '"kind":"halftime"'
  hasnt "$l: none holds the text" 'MARK|private'
  out=$(jq -r .message <<<"$pushes" | grep -vE '^hawthorne: [0-9]+/3 tasks done, [0-9]+ parked, (running|stopped: all-parked)$|^Hawthorne halftime \[[a-z0-9-]+\]: [0-9]+/3 done, [0-9]+ parked$')
  eq "$l: they hold the counts and nothing else" "$out" ""
  out=$(jq -r '.log[].text' "$J"); has "$l: the notes are there" '^heartbeat sent'; has "$l: halftime's too" '^halftime sent'; hasnt "$l: no note holds the text" 'MARK|private'
  out=$(sec Heads-ups); has "$l: twin, the run's own report has it" 'MARKA private words MARKZ'; has "$l: with its hold" 'alpha[/ ]T3'; hasnt "$l: and the lead saw it" 'never saw'
  out=$(needs alpha T3); has "$l: T3 is held at the end" 'H-1'

  # R20: resume, each time from the same stopped run
  rm -rf "$HWD"; cp -a "$C/approved" "$HWD"; rm -rf "$HOME/.local/state"/*/hawthorne/approved/"$(printf '%s' "$P" | sha256sum | cut -c1-16)"
  rm -f "$STUB_DIR"/* "$C/sent"; export COST=0.01
  for v in 1 2 3 4 5 6; do printf '%s\n' 'echo stopped > .agent/hawthorne/stop' > "$STUB_DIR/plan-$v"; done
  go "resume ($m), stopped first" start; rm -rf "$C/stopped"; cp -a "$HWD" "$C/stopped"
  again() { rm -rf "$HWD"; cp -a "$C/stopped" "$HWD"; rm -f "$STUB_DIR"/call-*; edit "$1"; go "$l" resume; out=$said; }
  l="resume ($m), a hold on a task"; again 'hu("H-1"; T("alpha"; "T3")) | hu("H-2"; null)'
  has "$l: it is named" 'H-1'; has "$l: with its text" 'words one'; has "$l: and what it holds" 'alpha[/ ]T3'; hasnt "$l: not the one that holds nothing" 'H-2|words two'
  l="resume ($m), a hold on a spec"; again 'hu("H-1"; T("alpha"; null))'
  has "$l: it is named" 'H-1'; hasnt "$l: no task" 'alpha[/ ](T[0-9]|null)'
  l="resume ($m), no hold"; again 'hu("H-1"; null)'; hasnt "$l: nothing is said" 'H-1|words one|[Hh]eads-up'
  l="resume ($m), released"; again 'hu("H-1"; T("alpha"; "T3"); SEEN; REL)'; hasnt "$l: nothing is said" 'H-1|words one'
  l="resume ($m), a list that can't be read"; again '.headsups = "damaged"'; has "$l: it isn't passed over" '[Hh]eads-up'
  cd "$WORK" || return
}

# ---- Runs --------------------------------------------------------------------------------------------------------------
CASES=${HU_CASES:-"night section needs base text damaged library status before"}
for m in web workspace; do place "$m"; done
for t in $CASES; do for m in web workspace; do par "c_$t" "$m"; done; done
collect
finish
