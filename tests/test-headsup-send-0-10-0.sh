#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and hostile values meant literally
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-headsup T1 (R1-R8, R18, R25, R27): `hawthorne headsup`, on scratch checkouts of both mocks, each with a
# synthetic run file as hawthorne init writes it, and this test's own pid as the live run.
#   - the record: its fields, its id, what is printed, and a log line that names the id and never the text.
#   - every refusal beside an allowed twin, one change apart. After a refusal nothing in the run's folder has changed.
#   - the text: one line, only data, 200 characters after cleaning; from a flag or a file.
#   - who may send: HAWTHORNE_RUN set at all, an empty value too, refuses every form.
#   - two calls at once: the check that counts is the one under the lock, so a state that changed while a call waited for
#     the lock decides. Eight senders get eight ids. A hold beside a `task start` never lands after it.
#   - what can't be read or written: a damaged list, a run file, a folder, a failing write, a missing headsup.sh.
#   - R18 [PROPERTY]: random sends, holds and releases change no field but .headsups and .log, and not the approval's hash.
#     HU_SEED changes the seed, HU_OPS the length of a sequence.
# The guards have their own file, tests/test-headsup-guard-0-10-0.sh; what `next`, `task start`, `status` and the report do
# with a heads-up isn't tested here. A case that needs an unreadable or read-only file is skipped as root, and says so.
# Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW DECISION_JUDGE_CMD GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC
umask 022
HW="$CORE/bin/hawthorne"
ID=20261221T010000Z NOW=1893456000 AT=2030-01-01T00:00:00Z
SEED=${HU_SEED:-20261230} OPS=${HU_OPS:-30}
JOBS=4 LIVE=$$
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
# The run: alpha has a done, a running, a pending, a waiting (T4 needs T3) and a parked task; beta has one pending task;
# gamma was wrapped up as partial, with T2 left.
run_file() {
  jq -n --arg id "$ID" '
    def t($s; $i; $st; $d): {slug: $s, id: $i, goal: "synthetic goal", size: "S", deps: $d, verify: "true", status: $st,
      attempts: 0, failures: [], parked: (if $st == "parked" then {kind: "question", d: "D-1", waiting: "You: decide", command: null, log: null} else null end),
      branch: null, verify_line: null, started: null, finished: null};
    def s($n; $f): {slug: $n, title: $n, ship: "ship/\($n)", from: null, scoped: false, finished: $f, verify_line: null,
      evidence: null, level: null, change_report: null, partial: $f};
    {schema: 1, id: $id, created: "2026-12-21T01:00:00Z", base: "trunk", base_sha: null, refs_sha: null,
     approved: {sha: "synthetic", at: "2026-12-21T01:00:00Z", in_claude_code: false}, campaign: null, budget_seconds: 3600,
     used_seconds: 0, retries: 3, max_usd: null, spent_usd: 0, heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n",
     specs: [s("alpha"; false), s("beta"; false), s("gamma"; true)],
     tasks: [t("alpha"; "T1"; "done"; []), t("alpha"; "T2"; "running"; []), t("alpha"; "T3"; "pending"; []),
             t("alpha"; "T4"; "pending"; ["T3"]), t("alpha"; "T5"; "parked"; []), t("beta"; "T1"; "pending"; []),
             t("gamma"; "T1"; "done"; []), t("gamma"; "T2"; "pending"; [])],
     pinned: [], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: 1893455000,
     session: null, restarts: 0, safety: null, log: [{at: "2026-12-21T01:00:00Z", text: "run created"}]}'
}
place() {  # place <mock>: its checkout with the live run, in $WORK/tpl-<mock>
  local m=$1 r p
  mkdir -p "$WORK/tpl-$m"
  if [[ "$m" == web ]]; then
    p="$WORK/tpl-$m/webapp"
    new_git "$p" trunk; mkdir -p "$p/.kit"; printf 'BASE_BRANCH=trunk\n' > "$p/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$p/.git/info/exclude"
    git -C "$p" add -A; git -C "$p" commit -qm kit
  else
    p="$WORK/tpl-$m/root"; mkdir -p "$p/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$p/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$p/src/$r" trunk; printf '.claude/worktrees/\n' > "$p/src/$r/.git/info/exclude"; done
    if git -C "$p" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $p is inside a git repo on this machine"; exit 2; fi
  fi
  mkdir -p "$p/.agent/hawthorne" || exit 2
  run_file > "$p/.agent/hawthorne/run-$ID.json" || exit 2
  printf '%s\n' "$ID" > "$p/.agent/hawthorne/current"
  printf '%s\n' "$LIVE" > "$p/.agent/hawthorne/pid"
  printf '%s\n' '{"permissions": {"allow": []}}' > "$p/.agent/hawthorne/settings.json"
}
fresh() {  # fresh <mock>: a copy of its checkout becomes the current one
  NCO=$((NCO + 1)); M=$1 C="$WORK/c/$CN.$NCO"
  cp -R "$WORK/tpl-$M" "$C" || exit 2
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then P="$C/webapp"; else P="$C/root"; fi
  D="$P" HWD="$P/.agent/hawthorne" J="$P/.agent/hawthorne/run-$ID.json"
  XE=(-u HAWTHORNE_RUN)
}
edit() { if ! jq "$@" "$J" > "$C/edit.json" || ! cat "$C/edit.json" > "$J"; then echo "Bail out! can't edit the run file: $*"; exit 2; fi; }
hwx() {  # hwx <args...>: hawthorne from $D with the environment $XE; stdout in $C/so, both in $out, the exit in $rc
  (cd "$D" && env "${XE[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" timeout 60 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$D" "$out" "$rc"; fi
  return 0
}
hu() { hwx headsup "$@"; }
bg() {  # bg <n> <args...>: hawthorne in the background; its output and exit in $C/b<n>.out and .rc
  local n=$1; shift
  { (cd "$D" && env -u HAWTHORNE_RUN KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" timeout 60 "$HW" "$@") > "$C/b$n.out" 2>&1 </dev/null; echo "$?" > "$C/b$n.rc"; } &
}
bg_read() { out=$(cat "$C/b$1.out"); rc=$(cat "$C/b$1.rc"); }
snap() { (cd "$HWD" && find . -type f ! -name .lock -print0 | LC_ALL=C sort -z | xargs -0 sha256sum); }
q() { jq -r "$@" "$J"; }

no() {  # no <label> <what the message must hold, an ERE, or ""> <headsup args...>: exit 2, and nothing written
  local l=$1 re=$2 was now; shift 2
  was=$(snap); hu "$@"; now=$(snap)
  code "$l: refused" 2
  hasnt "$l: by the verb itself" 'unknown command'
  [[ -z "$re" ]] || has "$l: says why" "$re"
  if [[ "$was" == "$now" ]]; then ok; else out=$(diff <(printf '%s\n' "$was") <(printf '%s\n' "$now")); bad "$l: nothing in the run's folder changed"; fi
}
yes() {  # yes <label> <id> <headsup args...>: exit 0, with that id printed on stdout
  local l=$1 id=$2; shift 2
  hu "$@"; code "$l: accepted" 0
  if grep -qE "(^|[^A-Za-z0-9-])$id([^0-9]|\$)" "$C/so"; then ok; else bad "$l: prints $id on stdout"; fi
}
released() {  # released <label> <id>
  hu --release "$2"; code "$1: released" 0
  eq "$1: $2 has a release time" "$(q --arg i "$2" '.headsups[]? | select(.id == $i) | .released_at')" "$AT"
}
entry() {  # entry <id> <text> <hold json> <released_at json>: a record as the script writes it, to put in the run file
  jq -cn --arg i "$1" --arg t "$2" --argjson h "$3" --argjson r "$4" \
    '{id: $i, at: "2026-12-21T01:00:00Z", text: $t, hold: $h, expect_base_move: false, shown_at: null, released_at: $r}'
}
fill() {  # fill <n> <released_at json>: n heads-ups already in the run file
  edit --argjson n "$1" --argjson r "$2" '.headsups = [range($n) | {id: "H-\(. + 1)", at: "2026-12-21T01:00:00Z", text: "synthetic",
    hold: null, expect_base_move: false, shown_at: null, released_at: $r}]'
}

# ---- R1, R2, R3: the record --------------------------------------------------------------------------------------------
c_record() {
  local m=$1 want T1 T3
  T1='main will move at about 23:00' T3='ZQTOKEN leave it'
  fresh "$m"
  eq "record ($m): no list before the first one" "$(q 'has("headsups")')" false
  yes "R1 ($m): a text" H-1 --text "$T1"
  has "R1 ($m): it says the lead sees it at its next step" '[Nn]ext step'
  has "R1 ($m): and that this can be an hour or more away" '[Hh]our'
  yes "R2 ($m): the base will move" H-2 --text 'merging' --expect-base-move
  yes "R2 ($m): a hold on a task" H-3 --text "$T3" --hold alpha/T3
  yes "R2 ($m): a hold on a spec, and the base" H-4 --expect-base-move --hold beta --text 'both'
  want=$(jq -nSc --arg at "$AT" --arg a "$T1" --arg c "$T3" '
    def e($i; $t; $h; $b): {id: $i, at: $at, text: $t, hold: $h, expect_base_move: $b, shown_at: null, released_at: null};
    [e("H-1"; $a; null; false), e("H-2"; "merging"; null; true), e("H-3"; $c; {slug: "alpha", task: "T3"}; false),
     e("H-4"; "both"; {slug: "beta", task: null}; true)]')
  eq "record ($m): the four records, field by field" "$(q -Sc .headsups)" "$want"
  eq "record ($m): the schema stays 1" "$(q .schema)" 1
  eq "record ($m): the log names each id" "$(q '[.log[].text | scan("H-[0-9]+")] | unique | join(" ")')" "H-1 H-2 H-3 H-4"
  eq "record ($m): the log never holds a text" "$(q '[.log[].text | select(contains("ZQTOKEN"))] | length')" 0
  NOW=$((NOW + 60))
  hu --release H-3; code "R3 ($m): a release" 0
  eq "R3 ($m): only that one's release time changed" "$(q -Sc .headsups)" "$(jq -Sc '.[2].released_at = "2030-01-01T00:01:00Z"' <<<"$want")"
  has "R3 ($m): it names the id" 'H-3'
  eq "R3 ($m): the log names the release" "$(q '[.log[].text | select(contains("H-3"))] | length')" 2
  yes "R3 ($m): the next one gets a new id" H-5 --text 'after a release'
}
c_two_holds() {
  local m=$1
  fresh "$m"
  yes "two holds ($m): one" H-1 --text one --hold alpha/T3; yes "two holds ($m): the other" H-2 --text two --hold alpha/T3
  released "two holds ($m)" H-1
  eq "two holds ($m): one release leaves the other in force" \
    "$(q -c '[.headsups[]? | select(.released_at == null) | {id, hold}]')" '[{"id":"H-2","hold":{"slug":"alpha","task":"T3"}}]'
}
c_worktree() {  # the user's own shell may be in a linked worktree: the record goes to the run in the main checkout
  local m=$1 r
  fresh "$m"
  if [[ "$m" == web ]]; then r=$P; else r="$P/src/pkga"; fi
  git -C "$r" worktree add -q -b task/x "$r/.claude/worktrees/x" >/dev/null 2>&1 || { out=$r; bad "worktree ($m): fixture"; return; }
  D="$r/.claude/worktrees/x"
  yes "from a linked worktree ($m)" H-1 --text 'from a worktree'
  eq "from a linked worktree ($m): it is in the run file" "$(q '.headsups[]?.text')" 'from a worktree'
}

# ---- The flags ---------------------------------------------------------------------------------------------------------
c_flags() {
  local m=$1
  fresh "$m"
  printf 'from a file\n' > "$C/t.txt"
  yes "flags ($m): fixture, one to release" H-1 --text first
  no "flags ($m): nothing at all" ''
  no "R2 ($m): a hold with no text" 'text' --hold alpha/T3
  no "R2 ($m): --expect-base-move with no text" 'text' --expect-base-move
  no "flags ($m): both texts" '' --text a --text-file "$C/t.txt"
  no "flags ($m): --text twice" '' --text a --text b
  no "flags ($m): --text-file twice" '' --text-file "$C/t.txt" --text-file "$C/t.txt"
  no "flags ($m): two holds" 'hold|twice' --text a --hold alpha/T3 --hold beta
  no "flags ($m): --expect-base-move twice" '' --text a --expect-base-move --expect-base-move
  no "flags ($m): --release twice" '' --release H-1 --release H-1
  no "flags ($m): --release with a text" 'release' --release H-1 --text a
  no "flags ($m): --release with a file" 'release' --text-file "$C/t.txt" --release H-1
  no "flags ($m): --release with a hold" 'release' --release H-1 --hold alpha/T3
  no "flags ($m): --release with --expect-base-move" 'release' --release H-1 --expect-base-move
  no "flags ($m): --text with no value" '' --text
  no "flags ($m): --text-file with no value" '' --text-file
  no "flags ($m): --hold with no value" '' --text a --hold
  no "flags ($m): --release with no value" '' --release
  no "flags ($m): an unknown flag" '--branch' --text a --branch main
  no "flags ($m): a run can't be named" '' --text a "$ID"
  yes "flags ($m): twin, one text" H-2 --text a
  yes "flags ($m): twin, one file" H-3 --text-file "$C/t.txt"
  yes "flags ($m): twin, one hold" H-4 --text a --hold alpha/T3
  yes "flags ($m): twin, one --expect-base-move" H-5 --text a --expect-base-move
  released "flags ($m): twin, one release" H-1
}

# ---- R4: a live run ----------------------------------------------------------------------------------------------------
c_live() {
  local m=$1 dead
  sleep 0 & dead=$!; wait "$dead"
  fresh "$m"; rm "$HWD/pid"
  no "R4 ($m): no session is running" '' --text a
  no "R4 ($m): the same with a hold" '' --text a --hold alpha/T3
  touch "$HWD/alive"
  no "R4 ($m): a fresh tick without a pid file isn't a live run" '' --text a
  printf '%s\n' "$dead" > "$HWD/pid"
  yes "R4 ($m): twin, a pid of another namespace with a fresh tick is" H-1 --text a
  touch -d @1700000000 "$HWD/alive"
  no "R4 ($m): a dead pid with an old tick isn't" '' --text a
  printf '%s\n' "$LIVE" > "$HWD/pid"
  yes "R4 ($m): twin, a live pid is" H-2 --text a
  edit '.finished_at = "2026-12-21T02:00:00Z" | .stop_reason = "all-done"'
  no "R4 ($m): a finished run isn't, whatever the pid file says" '' --text a
  edit '.finished_at = null | .stop_reason = null'
  printf 'stopped\n' > "$HWD/stop"
  yes "R4 ($m): a run told to stop still takes one" H-3 --text a
  rm "$HWD/current"
  no "R4 ($m): no run was ever made" '' --text a
}
c_stopped() {  # R3: a release works while the run is stopped
  local m=$1
  fresh "$m"
  edit --argjson a "$(entry H-1 one '{"slug": "alpha", "task": "T3"}' null)" --argjson b "$(entry H-2 two null null)" '.headsups = [$a, $b]'
  rm "$HWD/pid"
  released "R3 ($m): after a crash" H-1
  edit '.finished_at = "2026-12-21T02:00:00Z" | .stop_reason = "stopped" | .segment_started = null'
  no "R3 ($m): sending to the stopped run" '' --text a
  released "R3 ($m): after a stop" H-2
}

# ---- R5: the text and the number of heads-ups --------------------------------------------------------------------------
c_size() {
  local m=$1 L200 W200
  printf -v L200 '%200s' ''; L200=${L200// /a}; W200=${L200//a/é}
  fresh "$m"
  no "R5 ($m): an empty text" '' --text ''
  no "R5 ($m): blanks" '' --text '   '
  no "R5 ($m): only characters that become spaces" '' --text $'\n\t\e\u0085\u202e'
  no "R5 ($m): only line separators" '' --text $'\u2028\u2029'
  no "R5 ($m): 201 characters" '200' --text "${L200}b"
  no "R5 ($m): 201 characters of two bytes" '200' --text "${W200}b"
  yes "R5 ($m): twin, one character" H-1 --text 'a'
  yes "R5 ($m): twin, 200 characters" H-2 --text "$L200"
  yes "R5 ($m): 200 characters of two bytes" H-3 --text "$W200"
  yes "R5 ($m): 200 after cleaning" H-4 --text $'\n'"$L200"$'\n\n'
  eq "R5 ($m): the lengths kept" "$(q -c '[.headsups[]?.text | length]')" '[1,200,200,200]'
  fresh "$m"; fill 19 null
  yes "R5 ($m): the 20th heads-up" H-20 --text a
  no "R5 ($m): the 21st" '20' --text a
  no "R5 ($m): the 21st, with a hold" '20' --text a --hold alpha/T3
  released "R5 ($m): a full list can still be released from" H-20
  no "R5 ($m): a released one still counts" '20' --text a
}
c_text() {
  local m=$1 i n=0 can
  # Named as ~/canary in the text: a long scratch path (release-check's) took the text over its 200 characters.
  fresh "$m"; can="$HOME/canary"; rm -f "$can"
  local -a IN=(
    $'one\ntwo\r\nthree\tfour' $'\e[31mred\e[0m' $'c1 \u0085x\u009bx' $'dir \u202ex\u2066x\u200fx\u061cx' $'sep \u2028x\u2029x'
    $'\n  trimmed \n' '"quoted" and '"'single'"' \ back\n \(.x) %s %d' '$(touch ~/canary) `touch ~/canary` ; touch ~/canary' 'H-9 --hold alpha/T3'
  )
  local -a OUT=(
    'one two  three four' '[31mred [0m' 'c1  x x' 'dir  x x x x' 'sep  x x'
    'trimmed' "${IN[6]}" "${IN[7]}" "${IN[8]}"
  )
  for (( i = 0; i < ${#IN[@]}; i++ )); do
    n=$((n + 1)); yes "R5, R25 ($m): text $n" "H-$n" --text "${IN[i]}"
    eq "R5, R25 ($m): text $n as it is kept" "$(q --argjson i "$i" '.headsups[$i]?.text')" "${OUT[i]}"
  done
  # The bytes come from a file inside the timed shell: some versions of timeout refuse an argument that isn't UTF-8.
  n=$((n + 1)); printf 'cut \xff\xc3 here' > "$C/bytes.txt"
  (cd "$D" && env -u HAWTHORNE_RUN KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" timeout 60 bash -c '"$1" headsup --text "$(cat "$2")"' _ "$HW" "$C/bytes.txt") > "$C/so" 2>&1 </dev/null; rc=$?
  out=$(cat "$C/so"); code "R5 ($m): invalid UTF-8: accepted" 0
  has "R5 ($m): invalid UTF-8: its id" "H-$n"
  eq "R5 ($m): invalid UTF-8, the text around it" "$(q --argjson i "$((n - 1))" '.headsups[$i]?.text | tostring | startswith("cut ") and endswith(" here")')" true
  for (( i = 0; i < ${#IN[@]}; i++ )); do
    printf '%s' "${IN[i]}" > "$C/t.txt"; n=$((n + 1))
    yes "R5, R25 ($m): text $((i + 1)) from a file" "H-$n" --text-file "$C/t.txt"
    eq "R5, R25 ($m): text $((i + 1)) from a file, as it is kept" "$(q --argjson i "$((n - 1))" '.headsups[$i]?.text')" "${OUT[i]}"
  done
  eq "R5 ($m): every text is one line of plain characters" "$(q -c '[.headsups[]?.text | select(test("[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u2028-\u202e\u2066-\u2069]"))] | [length]')" '[0]'
  eq "R5 ($m): all of them are there" "$(q '.headsups | length')" "$n"
  if [[ -e "$can" ]]; then out=$can; bad "R25 ($m): no text was run"; else ok; fi
}
c_file() {
  local m=$1
  fresh "$m"
  printf 'nul \0 here\n' > "$C/nul.txt"
  { printf 'big'; head -c 4093 /dev/zero | tr '\0' '\n'; } > "$C/at.txt"
  { cat "$C/at.txt"; printf '\n'; } > "$C/over.txt"
  eq "file ($m): fixture, 4096 and 4097 bytes" "$(wc -c < "$C/at.txt" | tr -d ' ') $(wc -c < "$C/over.txt" | tr -d ' ')" '4096 4097'
  : > "$C/empty.txt"; ln -s "$C/gone.txt" "$C/dead.txt"; ln -s "$C/at.txt" "$C/link.txt"; mkdir "$C/dir.txt"
  no "file ($m): missing" 'gone\.txt' --text-file "$C/gone.txt"
  no "file ($m): a dead link" 'dead\.txt' --text-file "$C/dead.txt"
  no "file ($m): a folder" 'dir\.txt' --text-file "$C/dir.txt"
  no "file ($m): empty" '' --text-file "$C/empty.txt"
  no "file ($m): 4097 bytes" '4096' --text-file "$C/over.txt"
  yes "file ($m): twin, 4096 bytes" H-1 --text-file "$C/at.txt"
  yes "file ($m): twin, a link to a file" H-2 --text-file "$C/link.txt"
  yes "file ($m): a NUL byte" H-3 --text-file "$C/nul.txt"
  eq "file ($m): what was kept" "$(q -c '[.headsups[]?.text]')" '["big","big","nul   here"]'
  if (( EUID == 0 )); then echo "# skipped as root: an unreadable text file ($m)"; return; fi
  printf 'secret\n' > "$C/shut.txt"; chmod 000 "$C/shut.txt"
  no "file ($m): unreadable" 'shut\.txt' --text-file "$C/shut.txt"
  chmod 600 "$C/shut.txt"
  yes "file ($m): twin, readable" H-4 --text-file "$C/shut.txt"
}

# ---- R6: what can be held ----------------------------------------------------------------------------------------------
c_hold() {
  local m=$1 can
  fresh "$m"; can="$C/canary"
  no "R6 ($m): an unknown spec" 'nope' --text a --hold nope
  no "R6 ($m): a task of an unknown spec" 'nope' --text a --hold nope/T3
  no "R6 ($m): an unknown task" 'T9' --text a --hold alpha/T9
  no "R6 ($m): a task of another spec" 'T3' --text a --hold beta/T3
  no "R6 ($m): a task with no spec" '' --text a --hold /T3
  no "R6 ($m): a spec and an empty task" '' --text a --hold alpha/
  no "R6 ($m): an empty hold" '' --text a --hold ''
  no "R6 ($m): a hold that is shell and jq text" '' --text a --hold "alpha/T3\$(touch $can)\") | ."
  no "R6 ($m): an array subscript" '' --text a --hold "alpha/a[\$(touch $can)]"
  no "R6 ($m): a running task" "haw""thorne stop" --text a --hold alpha/T2
  no "R6 ($m): a done task" 'T1.*done|done.*T1' --text a --hold alpha/T1
  no "R6 ($m): a parked task" 'T5.*parked|parked.*T5' --text a --hold alpha/T5
  no "R6 ($m): a wrapped-up spec" 'gamma' --text a --hold gamma
  no "R6 ($m): a pending task of a wrapped-up spec" 'gamma' --text a --hold gamma/T2
  if [[ -e "$can" ]]; then out=$can; bad "R25 ($m): no hold was run"; else ok; fi
  yes "R6 ($m): twin, a pending task" H-1 --text a --hold alpha/T3
  yes "R6 ($m): twin, one that waits on another" H-2 --text a --hold alpha/T4
  yes "R6 ($m): twin, an open spec" H-3 --text a --hold beta
  yes "R6 ($m): twin, a spec with a running task" H-4 --text a --hold alpha
  has "R6 ($m): it says that the task in hand goes on" '[Ii]n hand|running|goes on'
  edit '.specs |= map(.finished = false)'
  yes "R6 ($m): twin, the same task of a spec that isn't wrapped up" H-5 --text a --hold gamma/T2
  edit '.tasks |= map(if .slug == "beta" then .status = "done" else . end)'
  yes "R6 ($m): a spec with no pending task" H-6 --text a --hold beta
}

# ---- R7: what can be released ------------------------------------------------------------------------------------------
c_release() {
  local m=$1 can
  fresh "$m"; can="$C/canary"
  no "R7 ($m): a release with no list at all" 'H-1' --release H-1
  edit --argjson a "$(entry H-1 one '{"slug": "alpha", "task": "T3"}' null)" --argjson b "$(entry H-2 two '{"slug": "alpha", "task": null}' null)" \
    --argjson c "$(entry H-3 three null null)" --argjson d "$(entry H-4 four '{"slug": "beta", "task": "T1"}' null)" \
    --argjson e "$(entry H-5 five null '"2026-12-21T01:30:00Z"')" '.headsups = [$a, $b, $c, $d, $e]'
  no "R7 ($m): an unknown id" 'H-6' --release H-6
  no "R7 ($m): a number without its H" '' --release 1
  no "R7 ($m): an empty id" '' --release ''
  no "R7 ($m): an id that is shell text" '' --release "H-1[\$(touch $can)]"
  no "R7 ($m): one released before" 'H-5.*released|released.*H-5' --release H-5
  edit '.specs |= map(if .slug == "alpha" then .finished = true else . end)'
  no "R7 ($m): a held task whose spec was wrapped up since" '[Nn]ext run' --release H-1
  no "R7 ($m): a held spec that was wrapped up since" '[Nn]ext run' --release H-2
  released "R7 ($m): twin, one with no hold" H-3
  released "R7 ($m): twin, a hold on another spec" H-4
  edit '.specs |= map(if .slug == "alpha" then .finished = false else . end)'
  released "R7 ($m): twin, a held task whose spec is open" H-1
  released "R7 ($m): twin, a held spec that is open" H-2
  no "R7 ($m): the same id again" 'H-1.*released|released.*H-1' --release H-1
  if [[ -e "$can" ]]; then out=$can; bad "R25 ($m): no id was run"; else ok; fi
}

# ---- What a hold's answer says -----------------------------------------------------------------------------------------
extra() {  # extra <file> <file>: the lines only the first one has
  local l; l=$(grep -vxFf "$2" "$1") || l=""
  printf '%s' "$l"
}
say_hold() {  # say_hold <name> <hold> <jq edit>: the answer to that hold on a fresh run with these tasks, in $S/<name>
  fresh "$M"; edit "$3"
  hu --text a --hold "$2"; code "messages ($M): $1 is recorded" 0
  cp "$C/so" "$S/$1"
}
c_say() {
  local S few
  M=$1 S="$WORK/res/say-$1"; mkdir -p "$S"
  # alpha: one task done, T3 pending, T4 behind it; beta: one pending task
  few='.tasks |= map(select((.slug == "alpha" and (.id | IN("T1", "T3", "T4"))) or .slug == "beta"))'
  say_hold spec alpha/T3 "$few"
  say_hold more alpha/T3 "$few"' | .tasks += [.tasks[] | select(.id == "T3") | .id = "T6"]'
  say_hold all alpha/T3 "$few"' | .tasks |= map(if .slug == "beta" then .status = "parked" else . end)'
  say_hold bare beta/T1 '.tasks |= map(select(.slug == "beta"))'
  say_hold open beta/T1 "$few"
  out=$(extra "$S/spec" "$S/more"); has "messages ($M): nothing else is ready in the spec, so it is wrapped up" '[Ww]rap'
  has "messages ($M): and the hold can't be released after that" '[Rr]eleas'
  out=$(extra "$S/all" "$S/spec"); has "messages ($M): nothing else is ready in the run, so it stops" '[Ss]top'
  out=$(extra "$S/bare" "$S/open"); has "messages ($M): the same with no finished work" '[Ss]top'
  fresh "$M"; edit "$few"' | .tasks += [.tasks[] | select(.id == "T3") | .id = "T6"]'
  yes "messages ($M): a hold while another task is ready" H-1 --text a --hold alpha/T6; cp "$C/so" "$S/first"
  yes "messages ($M): a hold on the last one left" H-2 --text a --hold alpha/T3
  out=$(extra "$C/so" "$S/first"); has "messages ($M): a task that is held already doesn't count as ready" '[Ww]rap'
}

# ---- R8: a run can't send ----------------------------------------------------------------------------------------------
c_run() {
  local m=$1 v
  fresh "$m"; printf 'from a file\n' > "$C/t.txt"
  yes "R8 ($m): fixture, one to release" H-1 --text first
  for v in "$ID" 20250101T000000Z ''; do
    XE=(HAWTHORNE_RUN="$v")
    no "R8 ($m): HAWTHORNE_RUN='$v', a text" '' --text a
    no "R8 ($m): HAWTHORNE_RUN='$v', a file" '' --text-file "$C/t.txt"
    no "R8 ($m): HAWTHORNE_RUN='$v', a hold" '' --text a --hold alpha/T3
    no "R8 ($m): HAWTHORNE_RUN='$v', the base" '' --text a --expect-base-move
    no "R8 ($m): HAWTHORNE_RUN='$v', a release" '' --release H-1
  done
  XE=(-u HAWTHORNE_RUN)
  yes "R8 ($m): twin, a text" H-2 --text a; yes "R8 ($m): twin, a file" H-3 --text-file "$C/t.txt"
  yes "R8 ($m): twin, a hold" H-4 --text a --hold alpha/T3; yes "R8 ($m): twin, the base" H-5 --text a --expect-base-move
  released "R8 ($m): twin, a release" H-1
}

# ---- Two calls at once -------------------------------------------------------------------------------------------------
# The test holds the lock while a call waits for it, changes the run file, and lets go. The call waits up to 10 s.
grab() { ( set -C; printf '%s\n' "$$" > "$HWD/.lock" ) 2>/dev/null || { echo "Bail out! the lock is taken"; exit 2; }; }
late() {  # late <label> <why, an ERE> <jq edit made while it waits> <headsup args...>: refused for what the edit made true
  local l=$1 re=$2 e=$3 was; shift 3
  grab; bg 1 headsup "$@"; sleep 2; edit "$e"; was=$(snap); rm -f "$HWD/.lock"; wait
  bg_read 1; code "$l: refused" 2; hasnt "$l: by the verb itself" 'unknown command'
  [[ -z "$re" ]] || has "$l: says why" "$re"
  eq "$l: nothing was written" "$(snap)" "$was"
}
c_late() {
  local m=$1
  fresh "$m"
  late "under the lock ($m): the task started" "haw""thorne stop" '.tasks |= map(if .slug == "alpha" and .id == "T3" then .status = "running" else . end)' --text a --hold alpha/T3
  fresh "$m"
  late "under the lock ($m): the spec was wrapped up" 'beta' '.specs |= map(if .slug == "beta" then .finished = true else . end)' --text a --hold beta
  fresh "$m"
  late "under the lock ($m): the run finished" '' '.finished_at = "2026-12-21T02:00:00Z"' --text a
  fresh "$m"; fill 19 null
  late "under the lock ($m): the 20th came first" '20' '.headsups += [.headsups[0] | .id = "H-20"]' --text a
}
c_late_release() {
  local m=$1
  fresh "$m"; edit --argjson a "$(entry H-1 one '{"slug": "alpha", "task": "T3"}' null)" '.headsups = [$a]'
  late "under the lock ($m): the held spec was wrapped up" '[Nn]ext run' '.specs |= map(if .slug == "alpha" then .finished = true else . end)' --release H-1
  fresh "$m"; edit --argjson a "$(entry H-1 one null null)" '.headsups = [$a]'
  late "under the lock ($m): another call released it" 'H-1' '.headsups[0].released_at = "2026-12-21T01:30:00Z"' --release H-1
  # Twins: what changed doesn't concern the call, so it goes through, with the id that is free by then
  fresh "$m"; grab; bg 1 headsup --text mine --hold alpha/T3; sleep 2
  edit --argjson a "$(entry H-1 theirs null null)" '.headsups = [$a]'; rm -f "$HWD/.lock"; wait
  bg_read 1; code "under the lock ($m): twin, another heads-up came first" 0; has "under the lock ($m): twin, it gets the next id" 'H-2'
  eq "under the lock ($m): twin, both are there" "$(q -c '[.headsups[]? | [.id, .text]]')" '[["H-1","theirs"],["H-2","mine"]]'
}
c_eight() {
  local m=$1 i got=""
  fresh "$m"
  for i in 1 2 3 4 5 6 7 8; do bg "$i" headsup --text "sender $i"; done; wait
  for i in 1 2 3 4 5 6 7 8; do
    bg_read "$i"; code "eight senders ($m): sender $i" 0
    got=$(grep -oE 'H-[0-9]+' <<<"$out" | head -n1)
    eq "eight senders ($m): sender $i was told its own id" "$(q --arg i "${got:-none}" '.headsups[]? | select(.id == $i) | .text')" "sender $i"
  done
  eq "eight senders ($m): eight ids" "$(q -c '[.headsups[]?.id]')" '["H-1","H-2","H-3","H-4","H-5","H-6","H-7","H-8"]'
}
c_race() {  # a hold beside a start of the same task: a recorded hold came before the start, a refused one after it
  local m=$1 k hrc h s
  for (( k = 0; k < 8; k++ )); do
    fresh "$m"
    if (( k % 2 )); then bg 1 headsup --text a --hold alpha/T3; sleep "0.$((k / 2))"; bg 2 task alpha T3 start
    else bg 2 task alpha T3 start; sleep "0.$((k / 2))"; bg 1 headsup --text a --hold alpha/T3; fi
    wait
    bg_read 1; hrc=$rc
    h=$(q '[.log[].text | contains("H-1")] | index(true) // "none"'); s=$(q '[.log[].text | test("alpha/T3 started")] | index(true) // "none"')
    case "$hrc" in
      0)
        eq "race $k ($m): the hold is recorded" "$(q -c '[.headsups[]?.hold]')" '[{"slug":"alpha","task":"T3"}]'
        if [[ "$h" != none && ( "$s" == none || "$h" -lt "$s" ) ]]; then ok; else out=$(q -c .log); bad "race $k ($m): it was recorded before the task started"; fi ;;
      *)
        code "race $k ($m): the hold is refused" 2
        has "race $k ($m): as running" "haw""thorne stop"
        eq "race $k ($m): the task runs, and no hold is recorded" "$(q -c '[(.tasks[] | select(.slug == "alpha" and .id == "T3") | .status), (.headsups // [] | length)]')" '["running",0]' ;;
    esac
    [[ -n "${KEEP:-}" ]] || rm -rf "$C"
  done
}

# ---- What can't be read or written -------------------------------------------------------------------------------------
c_damaged() {
  local m=$1 k v good
  good=$(entry H-1 one null null)
  local -a BAD=(
    '"a string"' 'null' '{}' '7' "[$good, \"x\"]" "[$good, null]" "[$good, {\"text\": \"no id\"}]"
    "[$good, $(jq -c '.id = 2' <<<"$good")]" "[$good, $(jq -c '.id = "H-x"' <<<"$good")]" "[$good, $(jq -c '.id = "H-2" | .text = 5' <<<"$good")]"
    "[$good, $(jq -c '.id = "H-2" | .hold = "alpha/T3"' <<<"$good")]" "[$good, $(jq -c '.id = "H-2" | .hold = {slug: 5, task: null}' <<<"$good")]"
    "[$good, $(jq -c '.id = "H-2" | .shown_at = 5' <<<"$good")]" "[$good, $(jq -c '.id = "H-2" | .released_at = true' <<<"$good")]"
  )
  fresh "$m"
  for (( k = 0; k < ${#BAD[@]}; k++ )); do
    v=${BAD[k]}; edit --argjson v "$v" '.headsups = $v'
    no "damaged list ($m) $k, sending: ${v:0:90}" '' --text a
    no "damaged list ($m) $k, a hold" '' --text a --hold alpha/T3
    no "damaged list ($m) $k, releasing the sound one" '' --release H-1
  done
  edit --argjson v "[$good, $(jq -c '.id = "H-2" | .hold = {slug: "alpha", task: null} | .shown_at = "2026-12-21T01:30:00Z"' <<<"$good")]" '.headsups = $v'
  yes "damaged list ($m): twin, a sound list" H-3 --text a
  released "damaged list ($m): twin, a sound list" H-1
  edit '.headsups = []'
  yes "damaged list ($m): twin, an empty list" H-1 --text a
}
c_io() {
  local m=$1 was s
  fresh "$m"
  # A write that fails: mv can't put the new run file in place
  mkdir "$C/stub"
  printf '%s\n' '#!/usr/bin/env bash' 'case "${!#}" in *run-*.json) echo "mv: synthetic failure" >&2; exit 1 ;; esac' "exec $(command -v mv) \"\$@\"" > "$C/stub/mv"
  chmod +x "$C/stub/mv"
  XE=(-u HAWTHORNE_RUN PATH="$C/stub:$PATH")
  no "a failed write ($m)" '' --text a
  if grep -q 'H-[0-9]' "$C/so"; then bad "a failed write ($m): no id is printed"; else ok; fi
  if [[ -e "$HWD/.lock" ]]; then out=$(ls -la "$HWD"); bad "a failed write ($m): the lock is let go"; else ok; fi
  XE=(-u HAWTHORNE_RUN)
  yes "a failed write ($m): twin, a write that works" H-1 --text a
  was=$(cat "$J")
  printf '{"schema": 1, "tasks": [' > "$J"
  no "a run file cut short ($m)" '' --text a
  no "a run file cut short ($m), a release" '' --release H-1
  printf '%s\n' "$was" > "$J"
  yes "a run file cut short ($m): twin, the whole file" H-2 --text a
  if (( EUID == 0 )); then echo "# skipped as root: an unreadable run file and a read-only folder ($m)"; return; fi
  s=$(sha256sum < "$J"); chmod 000 "$J"
  hu --text a; code "an unreadable run file ($m): refused" 2; hasnt "an unreadable run file ($m): by the verb itself" 'unknown command'
  chmod 644 "$J"; eq "an unreadable run file ($m): unchanged" "$(sha256sum < "$J")" "$s"
  chmod 555 "$HWD"; was=$SECONDS
  no "a read-only folder ($m)" 'main checkout' --text a
  s=$((SECONDS - was)); out="$s s"
  if (( s < 9 )); then ok; else bad "a read-only folder ($m): it comes at once, not after the lock's 10 s"; fi
  no "a read-only folder ($m), a release" 'main checkout' --release H-1
  chmod 755 "$HWD"
  yes "a read-only folder ($m): twin, writable" H-3 --text a
  released "a read-only folder ($m): twin, a release" H-1
}
c_library() {  # headsup.sh missing or empty: nothing is recorded, and nothing says it was
  local m=$1 lib v was
  fresh "$m"
  mkdir "$C/core"; cp -R "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/templates" "$C/core/" || { out=$C; bad "library ($m): fixture"; return; }
  [[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$C/core/"
  local HW="$C/core/bin/hawthorne"
  lib="$C/core/lib/hawthorne/headsup.sh"
  if [[ -f "$lib" ]]; then ok; else out=$lib; bad "library ($m): the verb lives in lib/hawthorne/headsup.sh"; return; fi
  yes "library ($m): the copy works" H-1 --text a
  for v in missing empty; do
    if [[ "$v" == missing ]]; then rm "$lib"; else : > "$lib"; fi
    was=$(snap); hu --text a
    if (( rc != 0 )); then ok; else bad "library ($m), $v: sending fails"; fi
    if grep -q 'H-[0-9]' "$C/so"; then bad "library ($m), $v: no id is printed"; else ok; fi
    hu --release H-1
    if (( rc != 0 )); then ok; else bad "library ($m), $v: a release fails"; fi
    eq "library ($m), $v: nothing was written" "$(snap)" "$was"
  done
}

# ---- R18 [PROPERTY] ----------------------------------------------------------------------------------------------------
rest() { jq -Sc 'del(.headsups, .log)' "$J" | sha256sum; }
hash_of() {  # the approval's hash, by the core's own function
  bash -c 'CORE_HOME=$1; . "$1/lib/adapter.sh"; . "$1/lib/hawthorne/overlay.sh"; hw_approval_hash_of "$2" "$3"' _ "$CORE" "$HWD/settings.json" "$J" 2>/dev/null
}
c_prop() {
  local m=$1 k op n=0 id want r0 h0 t bad0
  local -a HELD=() REL=() ARGS=()
  # target|1 when R6 lets it be held in this run, which nothing here changes
  local -a TG=('alpha|1' 'alpha/T3|1' 'alpha/T4|1' 'beta|1' 'beta/T1|1' 'alpha/T1|0' 'alpha/T2|0' 'alpha/T5|0' 'alpha/T9|0' 'gamma|0' 'gamma/T2|0' 'nope|0')
  fresh "$m"
  # The fields an approval covers, and some that only some runs have
  edit '.campaign = {name: "camp", stage: 1} | .pinned = [{spec: "alpha", file: "tests/x.sh"}] | .decisions = [{slug: "alpha", d: "D-1", option: "A"}]
    | .specs[0].notes = {STACK: "feat-x"} | .judge = [] | .spent_usd = 1.25'
  RANDOM=$((SEED % 32768)); [[ "$m" == web ]] || RANDOM=$(((SEED + 1) % 32768))
  r0=$(rest); h0=$(hash_of)
  if [[ "$h0" =~ ^[0-9a-f]{64}$ ]]; then ok; else out=$h0; bad "R18 ($m): fixture, the approval's hash"; fi
  bad0=$fail
  for (( k = 1; k <= OPS && fail == bad0; k++ )); do
    op=$((RANDOM % 12)) want=0 id="" t=""
    # Every sequence opens with one step of each kind that is accepted; the rest is random.
    case "$k" in 1) op=3 ;; 2) op=4 t='alpha/T3|1' ;; 3) op=4 t='beta|1' ;; 4) op=8 id=2 ;; esac
    case "$op" in
      0|1|2|3) ARGS=(--text "note $k"); (( op < 3 )) || ARGS+=(--expect-base-move); (( n < 20 )) || want=2 ;;
      4|5|6|7)
        t=${t:-${TG[RANDOM % ${#TG[@]}]}}; ARGS=(--text "hold $k" --hold "${t%|*}")
        if [[ "$t" == *'|0' ]] || (( n >= 20 )); then want=2; fi
        t=${t%|*} ;;
      8|9|10)
        id=${id:-$((RANDOM % (n + 2) + 1))}; ARGS=(--release "H-$id")
        if (( id > n )) || [[ -n "${REL[id]:-}" ]]; then want=2; fi ;;
      *) ARGS=(--text ' '); want=2 ;;
    esac
    hu "${ARGS[@]}"
    code "R18 ($m, seed $SEED) step $k: ${ARGS[*]}" "$want"
    if [[ "$want" == 0 ]]; then if [[ -n "$id" ]]; then REL[id]=1; else n=$((n + 1)); HELD[n]=$t; fi; fi
    eq "R18 ($m, seed $SEED) step $k: every other field is as it was: ${ARGS[*]}" "$(rest)" "$r0"
    eq "R18 ($m, seed $SEED) step $k: the approval's hash is as it was: ${ARGS[*]}" "$(hash_of)" "$h0"
  done
  if (( n > 0 )); then ok; else out="$n heads-ups"; bad "R18 ($m, seed $SEED): the sequence sent something"; fi
  want=$(for (( k = 1; k <= n; k++ )); do printf 'H-%s %s %s\n' "$k" "${HELD[k]:--}" "${REL[k]:-0}"; done)
  eq "R18 ($m, seed $SEED): the list holds what was accepted" \
    "$(q '.headsups[]? | "\(.id) \(if .hold == null then "-" elif .hold.task == null then .hold.slug else "\(.hold.slug)/\(.hold.task)" end) \(if .released_at == null then 0 else 1 end)"')" "$want"
}

# ---- Runs --------------------------------------------------------------------------------------------------------------
# R27: the help
run "$HW" --help
code "R27: --help" 0
has "R27: --help names the verb" "haw""thorne headsup "
has "R27: --help still names probe" "haw""thorne probe "
eq "R27: --help is still 29 lines" "$(wc -l <<<"$out" | tr -d ' ')" 29

CASES=${HU_CASES:-"record two_holds worktree flags live stopped size text file hold release say run late late_release eight race damaged io library prop"}
for m in web workspace; do place "$m"; done
for t in $CASES; do for m in web workspace; do par "c_$t" "$m"; done; done
collect
finish
