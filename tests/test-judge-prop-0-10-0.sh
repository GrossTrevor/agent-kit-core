#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, jq and shell text that must never be expanded
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# R12 [PROPERTY] of core-0-10-0-judge (T2): whatever hawthorne decide records with DECISION_JUDGE_CMD set, it also records with the
# key empty, with the same option. Each case is one question put to decide up to five times in a checkout with the key, with the
# brief, the lead's option, the risk, the log's entry and the judge's answer mixed. The model holds R12 and design.md's state
# table, and nothing else:
#   - an exit is 0, 3 or 4, and only exit 0 adds a decision to the run file;
#   - exit 0 comes only after an earlier exit 4, with an answer written since then that names the lead's option at high or
#     medium, and with the log's entry as it was when asked;
#   - on exit 0, the same call on the same log in the twin checkout, with the key empty, records the same decision;
#   - exit 4 comes once at most;
#   - once the record says refused, every later call exits 3 and it still says refused.
# What it leaves out on purpose: which refusal wins, its words, and whether a refusal by the floor changes the record.
# PROP_SEED and PROP_N (cases a mock) override the fixed run; a failing case prints both and every call it made. The judge is a
# stub first on PATH. Synthetic data only. SHOW=1 prints every case's calls, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME
unset AGENT_ISOLATION SPECS_TRACKED USER_LABEL KIT_STATUS_NOW DECISION_JUDGE_CMD JUDGE_LOG JUDGE_ANSWER
KEY=DECISION_JUDGE_CMD
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
S1=floor-demo
JOBS=4
SEED=${PROP_SEED:-20261229} N=${PROP_N:-60}
if ! [[ "$SEED" =~ ^[0-9]{1,9}$ && "$N" =~ ^[1-9][0-9]{0,4}$ ]]; then echo "Bail out! PROP_SEED and PROP_N are whole numbers"; exit 2; fi
SEED=$((10#$SEED))
CLI="clau""de"  # from pieces, so no command line that shows this file holds it
VALID='judge-tool --schema <schema> -o <out> "<prompt>"'

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/kits" "$WORK/res" "$WORK/c" || exit 2
: > "$STUB_LOG"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2  # preflight asks it for its flags and its login
# The judge: copies the case's answer, if it has one, to the file after -o.
printf '%s\n' '#!/usr/bin/env bash' 'o=' 'while (( $# )); do if [[ "$1" == -o ]]; then o=$2; fi; shift; done' \
  'if [[ -n "${JUDGE_ANSWER:-}" ]]; then cat "$JUDGE_ANSWER" > "$o"; fi' > "$WORK/bin/judge-tool"
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/codex"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
for t in judge-tool codex "$CLI" mock-verify ws-verify; do
  chmod +x "$WORK/bin/$t" || exit 2
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
cd "$WORK" || exit 2

# ---- Kits and checkouts ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <name> <line>: a copy of the mock's kit with this line, and no other, for the key
  local d="$WORK/kits/$1-$2"
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$1/kit" "$d/" || exit 2
  grep -v "^$KEY=" "$CORE/tests/mocks/$1/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  printf '%s\n' "$3" >> "$d/kit/adapter.conf" || exit 2
}
at() {  # at <dir>: sets P (the checkout under it), LOG and J (its decision log and run file)
  if [[ "$M" == web ]]; then P="$1/webapp" SP="$1/webapp/docs/specs"; else P="$1/root" SP="$1/root/specs"; fi
  LOG="$SP/$S1/decisions.md" RID=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  J="$P/.agent/hawthorne/run-$RID.json"
}
NOW=1893456000
hw() {  # hw <kit> <args...>: hawthorne from $P
  local a="$WORK/kits/$M-$1/kit/adapter.conf"; shift
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" timeout 180 "$HW" "$@" 2>&1 </dev/null); rc=$?
}
ks() { (cd "$P" && KIT_ADAPTER="$WORK/kits/$M-empty/kit/adapter.conf" "$KS" "$@" 2>&1); }
place() {  # place <mock>: its checkout, an approved spec and a run, in $WORK/tpl-<mock>
  local r
  M=$1; mkdir -p "$WORK/tpl-$M"; at "$WORK/tpl-$M"
  if [[ "$M" == web ]]; then
    new_git "$P" trunk; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
  fi
  mkdir -p "$SP/$S1"
  printf '# %s\n\nSomething small.\n' "$S1" > "$SP/$S1/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$SP/$S1/plan.md"
  out=$(ks init "$S1" && ks sync "$S1" && ks set "$S1" phase approved); rc=$?
  code "fixture ($M): the spec is approved" 0
  if [[ "$M" == web ]]; then git -C "$P" add -A; git -C "$P" commit -qm specs; fi
  hw empty preflight "$S1"; code "fixture ($M): preflight passes" 0
  hw empty init "$S1" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($M): init makes the run" 0
  at "$WORK/tpl-$M"
  if [[ ! -f "$J" ]]; then echo "Bail out! no run file for the $M mock"; exit 2; fi
}

# ---- The generator -----------------------------------------------------------------------------------------------------
# Not bash's RANDOM, whose sequence for a seed changed between versions.
X=0
pick() {  # pick <word...>: one of them, in $V
  X=$(( (X * 1103515245 + 12345) % 2147483648 ))
  local i=$(( (X >> 12) % $# + 1 )); V=${!i}
}
brief() {  # brief <file> <recommendation> <third option: none|later|defer> <flaw: ok|costly|low|noconf|ask>
  local rev=yes conf='Confidence: medium.' tag=''
  case "$4" in costly) rev=costly ;; low) conf='Confidence: low.' ;; noconf) conf='' ;; ask) tag='  [ask: Pat]' ;; esac
  {
    printf '### D-?: Which file layout should T1 use?   [blocks: T1]  [reversible: %s]%s\n' "$rev" "$tag"
    printf '%s\n' "**Why it matters now:** the task can't finish without this." '**Context:** requirements.md R1 leaves it open.' \
      '**Options:**' '  A. The simple way, one file.' '  B. The other way, two files.'
    case "$3" in later) echo '  C. The third way, later.' ;; defer) echo '  (C. defer, the default the agent would use)' ;; esac
    printf "**Recommendation:** %s because it's smaller. %s\n" "$2" "$conf"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test.' '**Timeline impact:** none.'
  } > "$1"
}
opinion() {  # opinion <kind> <the lead's option> <file>: the judge's answer; prints what the model knows of it
  local o=$2 other=A c=high; [[ "$o" != A ]] || other=B
  rm -rf "$3"
  case "$1" in
    high | medium) printf '{"option": "%s", "confidence": "%s", "reason": "r"}\n' "$o" "$1" > "$3"; echo "$o"; return 0 ;;
    low) c=low ;; other) o=$other ;; none) o=none ;; unknown) o=Q ;; both) o="$o or $other" ;; esac
  case "$1" in
    missing) ;;
    list) printf '[{"option": "%s", "confidence": "high", "reason": "r"}]\n' "$o" > "$3" ;;
    two) printf '{"option": "%s", "confidence": "high", "reason": "r"}{"option": "%s", "confidence": "high", "reason": "r"}\n' "$o" "$other" > "$3" ;;
    prose) printf 'I agree: option %s, high confidence.\n' "$o" > "$3" ;;
    *) printf '{"option": "%s", "confidence": "%s", "reason": "r"}\n' "$o" "$c" > "$3" ;;
  esac
  # The lead may have put the other option forward, and then this answer agrees with it (B-379)
  if [[ "$1" == other ]]; then echo "$o"; else echo -; fi
}
KINDS=(high high high high high medium medium medium low low other other none unknown both missing missing missing missing list two prose)
LINE_ERE='^judge-tool --schema [A-Za-z0-9._/+-]+ -o [A-Za-z0-9._/+-]+ "[^"$`\\]+"$'

# ---- One case ----------------------------------------------------------------------------------------------------------
one_case() {  # one_case <number>
  local c="$WORK/c/$M-$1" n recm third flaw logged risk lead frec k ans=- asks=0 gone=0 changed=0 before state line t
  local why='' trace='' tally='' ndec want
  X=$(( (SEED + $1 * 7919 + ${#M} * 104729) % 2147483648 )); pick x; pick x  # the two mocks get different cases
  mkdir -p "$c/key" "$c/twin" && cp -R "$WORK/tpl-$M/." "$c/key/" && cp -R "$WORK/tpl-$M/." "$c/twin/" || return 1
  at "$c/key"
  local ja="$P/.agent/hawthorne/judge/$RID-$S1-D-1.json"
  pick A A B C; recm=$V
  if [[ "$recm" == C ]]; then pick later later defer; else pick none later defer; fi; third=$V
  pick - - - - - - ok costly low rec ask; logged=$V
  trace="recommends $recm, third option $third, logged before: $logged"
  if [[ "$logged" != - ]]; then
    flaw=$logged frec=$recm
    if [[ "$logged" == rec ]]; then flaw=ok; frec=A; [[ "$recm" != A ]] || frec=B; fi
    brief "$c/logged.md" "$frec" "$third" "$flaw"
    ks decision add "$S1" --file "$c/logged.md" --by hawthorne >/dev/null || why+="fixture: the brief can't be logged; "
  fi
  pick no no no yes
  if [[ "$V" == yes ]]; then mkdir -p "${ja%/*}"; ans=$(opinion high "$recm" "$ja"); trace+=", an agreeing answer planted"; fi

  for (( n = 1; n <= 5; n++ )); do
    pick low low low low medium medium medium high; risk=$V
    pick ok ok ok ok ok ok ok ok low noconf costly ask; flaw=$V
    lead=$recm frec=$recm
    pick - - - - - - - - lead both
    if [[ "$V" != - ]]; then lead=A; [[ "$recm" != A ]] || lead=B; [[ "$V" != both ]] || frec=$lead; fi
    brief "$c/brief.md" "$frec" "$third" "$flaw"
    printf 'Option: %s\nWhy: the smallest change\nReverse: move the file back\nCost: ten minutes\n' "$lead" > "$c/answer.md"
    if (( asks && ! changed )); then
      pick - - - - - - - - - change
      if [[ "$V" == change ]]; then
        t=$(cat "$LOG"); printf '%s\n' "${t/leaves it open/settles it}" > "$LOG"; changed=1
      fi
    fi
    before=''; if [[ -f "$LOG" ]]; then cp "$LOG" "$c/log-before.md"; before=1; fi

    hw on decide "$S1" --brief-file "$c/brief.md" --answer-file "$c/answer.md" --risk "$risk" --task T1
    state=$(jq -r '[.judge[]? | select(.d == "D-1") | .state] | join("+")' "$J" 2>&1)
    ndec=$(jq '.decisions | length' "$J" 2>&1)
    trace+=$'\n'"call $n: lead $lead, the file recommends $frec ($flaw), risk $risk, judge's answer ${ans/#-/not agreeing}, entry changed $changed -> exit $rc, record '$state'"
    tally+=" $rc"

    want=0; if [[ "$rc" == 0 ]]; then want=1; fi
    [[ "$rc" == [034] ]] || why+="call $n: exit $rc; "
    [[ "$ndec" == "$want" ]] || why+="call $n: exit $rc with $ndec decisions in the run file; "
    if (( gone )); then
      [[ "$rc" == 3 && "$state" == refused ]] || why+="call $n: it left refused; "
    fi
    if [[ "$rc" == 0 ]]; then
      (( asks )) || why+="call $n: recorded without asking; "
      [[ "$ans" == "$lead" ]] || why+="call $n: recorded without the judge's agreement; "
      (( ! changed )) || why+="call $n: recorded although the entry changed after the ask; "
      line=$(jq -c '.decisions[0] | [.d, .option, .why, .risk]' "$J" 2>&1)
      at "$c/twin"; [[ -z "$before" ]] || cp "$c/log-before.md" "$LOG"
      hw empty decide "$S1" --brief-file "$c/brief.md" --answer-file "$c/answer.md" --risk "$risk" --task T1
      t=$(jq -c '.decisions[0] | [.d, .option, .why, .risk]' "$J" 2>&1)
      [[ "$rc" == 0 && "$t" == "$line" ]] || why+="call $n: the twin with no key exits $rc and records $t, not $line; "
      break
    fi
    if [[ "$rc" == 4 ]]; then
      (( asks == 0 )) || why+="call $n: asked twice; "
      asks=$((asks + 1)) ans=-
      pick "${KINDS[@]}"; k=$V
      line=$(tail -n 1 <<<"$out")
      trace+=", the judge then answers $k"
      if [[ "$(command -v judge-tool)" != "$WORK/bin/judge-tool" ]]; then echo "Bail out! judge-tool on PATH isn't this test's stub"; exit 2; fi
      if ! [[ "$line" =~ $LINE_ERE ]]; then why+="call $n: the last line isn't the command; "; break; fi
      ans=$(opinion "$k" "$recm" "$c/judge.json"); t="$c/judge.json"; [[ -e "$t" ]] || t=''
      (cd "$P" && JUDGE_ANSWER="$t" bash -c "$line" >/dev/null 2>&1 </dev/null) || why+="call $n: the printed line fails; "
    elif [[ -d "${ja%/*}" ]]; then
      pick - - agree any
      if [[ "$V" != - ]]; then
        k=high; if [[ "$V" == any ]]; then pick "${KINDS[@]}"; k=$V; fi
        ans=$(opinion "$k" "$recm" "$ja"); trace+=", the answer file then rewritten: $k"
      fi
    fi
    if [[ "$state" == refused ]]; then gone=1; fi
  done
  if [[ -z "$why" ]]; then ok; else out="PROP_SEED=$SEED PROP_N=$N"$'\n'"$why"$'\n'"$trace"$'\n'"the last output: $out"; bad "R12 ($M): case $1"; fi
  if (( SHOW )); then printf 'case %s: %s\n' "$1" "$trace"; fi
  printf '%s\n' "$tally" > "$WORK/res/$M-$1.tally"
  [[ -n "${KEEP:-}" ]] || rm -rf "$c"
}

echo "# PROP_SEED=$SEED PROP_N=$N"
for m in web workspace; do
  M=$m
  mkkit "$m" on "$KEY=$VALID"
  mkkit "$m" empty "$KEY="
  place "$m"
  for (( i = 1; i <= N; i++ )); do
    while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
    { pass=0 fail=0; one_case "$i"; echo "$pass $fail" > "$WORK/res/$m-$i.sum"; } > "$WORK/res/$m-$i.out" 2>&1 &
  done
  wait
  recorded=0 asked=0 refused=0
  for (( i = 1; i <= N; i++ )); do
    cat "$WORK/res/$m-$i.out"
    if read -r p f 2>/dev/null < "$WORK/res/$m-$i.sum"; then pass=$((pass + p)) fail=$((fail + f))
    else out=$(tail -n 5 "$WORK/res/$m-$i.out"); bad "R12 ($m): case $i ended early (PROP_SEED=$SEED)"; fi
    t=$(cat "$WORK/res/$m-$i.tally" 2>/dev/null)
    if [[ "$t" == *0* ]]; then recorded=$((recorded + 1)); fi
    if [[ "$t" == *4* ]]; then asked=$((asked + 1)); fi
    if [[ "$t" == *3* ]]; then refused=$((refused + 1)); fi
  done
  echo "# $m: of $N cases, $asked asked, $recorded recorded, $refused refused at least once"
  # A run that never records proves nothing about what is recorded.
  if (( N >= 60 )); then
    out="asked $asked, recorded $recorded, refused $refused (PROP_SEED=$SEED)"
    if (( asked >= 20 && recorded >= 5 && refused >= 5 )); then ok; else bad "R12 ($m): the cases reach asking, recording and refusing"; fi
  fi
done

finish
