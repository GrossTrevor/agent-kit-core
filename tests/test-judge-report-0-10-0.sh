#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, jq and shell text that must never be expanded
# shellcheck disable=SC2030,SC2031  # each mock runs in its own subshell, on purpose; its totals come back in a file
# The judge in the morning report (core-0-10-0-judge T3: R13, R15), on one real run a mock, over two specs that each have
# a D-1. Every case writes the run file with jq and reads one `hawthorne report`.
#   - no judge list: the two sections the judge can appear in, line for line as on 0.9.1. Green before the change.
#   - agreed: the option and the confidence under that decision's own heading, and nowhere else.
#   - refused: one block in "Needs you", after the parked tasks, one line a record, with both options and the reason, or why.
#   - the judge's words are text: one line, one code span, whatever they hold.
#   - a judge list that can't be read is one line, and the rest of the report is still there.
# After every case, no line of the same run's report without its judge list may be missing. The cases marked "never from
# decide" hold what hawthorne decide doesn't write: the run file is the lead's to edit. No judge is ever started. Synthetic
# data only. SHOW=1 prints each report, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME
unset AGENT_ISOLATION SPECS_TRACKED USER_LABEL KIT_STATUS_NOW DECISION_JUDGE_CMD IDENTIFIER_PATTERNS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
S1=rep-one S2=rep-two
CLI="clau""de"  # from pieces, so no command line that shows this file holds it
HEAD='### Refused by the judge'
AGREED='- **The judge:** option A, high confidence'

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" || exit 2
: > "$STUB_LOG"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2  # preflight asks it for its flags and its login
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/bin/codex"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
for t in codex "$CLI" mock-verify ws-verify; do
  chmod +x "$WORK/bin/$t" || exit 2
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
cd "$WORK" || exit 2

# ---- One run a mock ----------------------------------------------------------------------------------------------------
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P; stdout alone in $C/so, both in $out, the exit in $rc
  NOW=$((NOW + 60))
  (cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" KIT_STATUS_NOW=2030-01-01T12:00:00Z timeout 180 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" KIT_STATUS_NOW=2030-01-01T12:00:00Z "$KS" "$@" 2>&1); }
mkbrief() {  # mkbrief <question>
  printf '%s\n' "### D-?: $1   [blocks: T1]  [reversible: yes]" "**Why it matters now:** the task can't finish without this." \
    '**Context:** requirements.md R1 leaves it open. Guess: either works.' '**Options:**' '  A. The simple way, one file.' \
    '  B. The other way, two files.' "**Recommendation:** A because it's smaller. Confidence: medium." \
    '  What would change it: a later requirement. If it turns out wrong: a failing test.' '**Timeline impact:** none.' > "$C/brief.md"
}
place() {  # place <mock>: a checkout, both specs approved, a run over them, and each spec's D-1 decided with no judge
  local r s
  M=$1 C="$WORK/$1"; mkdir -p "$C" && cp -R "$CORE/tests/mocks/$M/kit" "$C/" || exit 2
  A="$C/kit/adapter.conf"
  if [[ "$M" == web ]]; then
    P="$C/webapp" SP="$C/webapp/docs/specs"
    new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    P="$C/root" SP="$C/root/specs"
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
  fi
  for s in "$S1" "$S2"; do
    mkdir -p "$SP/$s"
    printf '# %s\n\nSomething small.\n' "$s" > "$SP/$s/requirements.md"
    printf '%s\n' '# Plan' '' '## Tasks' '### T1' '- `goal`: the first part' '- `verify`: `true`' '### T2' '- `goal`: the second part' '- `verify`: `true`' '' \
      '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' '| T1 | S | - | - | the first part |' \
      '| T2 | S | - | - | the second part |' > "$SP/$s/plan.md"
    out=$(ks init "$s" && ks sync "$s" && ks set "$s" phase approved); rc=$?
    code "fixture ($M): $s is approved" 0
  done
  if [[ "$M" == web ]]; then git -C "$P" add -A; git -C "$P" commit -qm specs; fi
  hw preflight "$S1" "$S2"; code "fixture ($M): preflight passes" 0
  hw init "$S1" "$S2" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($M): init makes the run" 0
  mkbrief 'Which file layout should T1 use?'
  printf 'Option: A\nWhy: the smallest change\nReverse: move the file back\nCost: ten minutes\n' > "$C/answer.md"
  for s in "$S1" "$S2"; do
    hw decide "$s" --brief-file "$C/brief.md" --answer-file "$C/answer.md" --risk low --task T1; code "fixture ($M): $s has a D-1, decided" 0
  done
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  if [[ ! -f "$J" ]] || ! cp "$J" "$C/base.json"; then echo "Bail out! no run"; exit 2; fi
}

# ---- Reports -----------------------------------------------------------------------------------------------------------
# recs <compact JSON of the fields that differ>...: a judge list with every field that decide writes
recs() {
  printf '%s\n' "$@" | jq -cs --arg s "$S1" 'map({slug: $s, d: "D-1", asked: "2030-01-01T00:00:00Z", sha: ("ab" * 32), lead: "A", state: "agreed",
    option: null, confidence: null, reason: null, why: null} + .)'
}
sec() { awk -v h="## $1" '$0 == h { p = 1; print; next } /^## / { p = 0 } p' <<<"$R"; }  # sec <title>: that section of the report
under() { awk -v h="$1" 'index($0, h) == 1 { p = 1; print; next } /^##/ { p = 0 } p' <<<"$R"; }  # under <heading's start>: that block alone
count() { grep -cF -- "$2" <<<"$1"; }  # count <text> <fixed string>: the lines that hold it
line_of() { grep -nF -- "$1" <<<"$R" | head -n 1 | cut -d: -f1; }
rows() { under "$HEAD" | grep -E "(rep-one|rep-two)[^A-Za-z0-9]{1,5}D-[0-9]+"; }  # the refused block's lines, one a record
row() { rows | grep -E "$1[^A-Za-z0-9]{1,5}$2([^0-9]|\$)"; }  # row <slug> <D-id>
HEADS='## Needs you|## Decided for you|## Filed for later|## Morning actions|## Evidence|## Timeline|## Next run'
declare -A PLAIN=()
rpt() {  # rpt <label> <jq filter on $BASE> [<judge list>]: the report of that run file in $R; nothing else in it may be lost
  local L=$1 k gone
  jq --argjson j "${3:-null}" "$2"' | if $j == null then . else .judge = $j end' "$BASE" > "$C/case.json" || { bad "fixture ($M): $L"; return 0; }
  jq 'del(.judge)' "$C/case.json" > "$C/plain.json"
  k=$(sha256sum < "$C/plain.json")
  if [[ -z "${PLAIN[$k]:-}" ]]; then
    cp "$C/plain.json" "$J"; hw report; PLAIN[$k]="$C/plain-${#PLAIN[@]}.md"; cp "$C/so" "${PLAIN[$k]}"
  fi
  cp "$C/case.json" "$J"; hw report; R=$(cat "$C/so")
  code "$L: exit 0" 0
  out=$(cat "$C/se"); eq "$L: nothing on stderr" "$out" ''
  eq "$L: every section, once and in order" "$(grep '^## ' <<<"$R" | paste -sd'|')" "$HEADS"
  gone=$(diff "${PLAIN[$k]}" "$C/so" | grep '^<' | grep -vxE '< ?|< Nothing is parked\.')
  eq "$L: no other line of the report is lost" "$gone" ''
  out=$R
}
once() { eq "$1" "$(count "$R" "$2")" 1; }     # once <label> <text>: on one line of the whole report
never() { eq "$1" "$(count "$R" "$2")" 0; }
in_span() {  # in_span <label> <line> <first> <last>: both words, and all between them, in one code span
  out=$2
  if awk -F'`' -v a="$3" -v b="$4" 'NF % 2 == 0 { exit 1 } { for (i = 2; i <= NF; i += 2) if (index($i, a) && index($i, b)) f = 1 } END { exit !f }' <<<"$2"; then ok; else bad "$1"; fi
}
has_word() { out=$2; has "$1" "(^|[^A-Za-z0-9])$3([^A-Za-z0-9]|\$)"; }  # has_word <label> <line> <word>

# =======================================================================================================================
DECIDED='## Decided for you

### rep-one D-1 (T1): option A
- **Why:** the smallest change
- **To reverse it:** move the file back
- **What that costs:** ten minutes

### rep-two D-1 (T1): option A
- **Why:** the smallest change
- **To reverse it:** move the file back
- **What that costs:** ten minutes

These are `decided-by-hawthorne`: go through them with `/decide <spec>`, or change one with `kit-status decision add <spec> --file <brief> --supersedes D-<n>`.'
NOTHING='## Needs you

Nothing is parked.'
PARKED='### rep-one T2: the second part
- **Parked because:** it needs a decision outside the rules
- **Waiting on:** You: /decide rep-one D-2
- **Blocks:** nothing else in this run'

c_none() {
  local L="no judge list ($M)"
  rpt "$L" .
  eq "$L: Needs you, as on 0.9.1" "$(sec 'Needs you')" "$NOTHING"
  eq "$L: Decided for you, as on 0.9.1" "$(sec 'Decided for you')" "$DECIDED"
  out=$R; hasnt "$L: the report never mentions a judge" '[Jj]udge'
}
c_agreed() {
  local L="agreed ($M)"
  rpt "$L, one of two D-1s" . "$(recs '{"option":"A","confidence":"high","reason":"smaller"}')"
  eq "$L: under its own heading" "$(under "### $S1 D-1" | grep -cxF -- "$AGREED")" 1
  eq "$L: not under the other spec's D-1" "$(under "### $S2 D-1" | grep -ci judge)" 0
  once "$L: once in the report" '**The judge:**'
  never "$L: no refused block" "$HEAD"
  eq "$L: Needs you is unchanged" "$(sec 'Needs you')" "$NOTHING"

  rpt "$L, both D-1s" . "$(recs "{\"slug\":\"$S2\",\"option\":\"A\",\"confidence\":\"medium\",\"reason\":\"smaller\"}" '{"option":"A","confidence":"high","reason":"smaller"}')"
  eq "$L: the first spec's own confidence" "$(under "### $S1 D-1" | grep -F '**The judge:**')" "$AGREED"
  eq "$L: the second spec's own confidence" "$(under "### $S2 D-1" | grep -F '**The judge:**')" '- **The judge:** option A, medium confidence'
}
c_asked() {  # its open D-entry is what shows, under "Questions waiting on you"
  local L="asked, never answered ($M)"
  rpt "$L" . "$(recs '{"d":"D-7","state":"asked"}')"
  never "$L: not a refusal" "$HEAD"
  eq "$L: Needs you is unchanged" "$(sec 'Needs you')" "$NOTHING"
  eq "$L: Decided for you is unchanged" "$(sec 'Decided for you')" "$DECIDED"
}
c_refused() {  # every kind at once; C is the lead's option and E the judge's, so no other word is taken for one
  local L="refused ($M)" x d
  rpt "$L, seven records" '.decisions = []' "$(recs \
    '{"d":"D-11","state":"refused","lead":"C","option":"E","confidence":"high","reason":"zqdisagree is safer","why":"the judge names option E, not C"}' \
    '{"d":"D-12","state":"refused","lead":"C","option":"C","confidence":"low","reason":"zqlow is a guess","why":"the judge is not confident enough (low)"}' \
    '{"d":"D-13","state":"refused","lead":"C","option":"none","confidence":"medium","reason":"zqnone of them work","why":"the judge says none of the options"}' \
    '{"d":"D-14","state":"refused","lead":"C","why":"there is no answer: the judge wrote no file"}' \
    '{"d":"D-15","state":"refused","lead":"C","asked":null,"why":"DECISION_JUDGE_CMD must contain <out>"}' \
    "{\"slug\":\"$S2\",\"d\":\"D-11\",\"state\":\"refused\",\"lead\":\"C\",\"option\":\"E\",\"confidence\":\"medium\",\"reason\":\"zqother spec\",\"why\":\"the judge names option E, not C\"}" \
    '{"d":"D-16","state":"asked","lead":"C"}')"
  once "$L: one block" "$HEAD"
  eq "$L: in Needs you" "$(count "$(sec 'Needs you')" "$HEAD")" 1
  out=$(under "$HEAD"); eq "$L: a line for each refused record" "$(rows | grep -c .)" 6
  for d in D-11 D-12 D-13 D-14 D-15; do eq "$L: $S1 $d has one" "$(row "$S1" "$d" | grep -c .)" 1; done
  eq "$L: $S2 D-11 has one" "$(row "$S2" D-11 | grep -c .)" 1
  out=$R; hasnt "$L: Nothing is parked isn't printed" '^Nothing is parked'
  has "$L: nothing was decided" '^Nothing was decided for you\.$'
  x=$(row "$S1" D-11)
  has_word "$L, disagreeing: the lead's option" "$x" C; has_word "$L, disagreeing: the judge's option" "$x" E
  has_word "$L, disagreeing: the confidence" "$x" high; in_span "$L, disagreeing: the reason in a code span" "$x" zqdisagree safer
  x=$(row "$S1" D-12)
  has_word "$L, low: the option" "$x" C; has_word "$L, low: the confidence" "$x" low; in_span "$L, low: the reason" "$x" zqlow guess
  x=$(row "$S1" D-13)
  has_word "$L, none: the lead's option" "$x" C; has_word "$L, none: the judge's" "$x" none; in_span "$L, none: the reason" "$x" zqnone work
  x=$(row "$S1" D-14); out=$x
  has "$L, no answer: says why" 'there is no answer: the judge wrote no file'; hasnt "$L, no answer: no null" 'null'
  x=$(row "$S1" D-15); out=$x
  has "$L, a bad key: says why" 'DECISION_JUDGE_CMD must contain'; hasnt "$L, a bad key: no null" 'null'
  x=$(row "$S2" D-11)
  in_span "$L: the second spec's D-11 has its own reason" "$x" zqother spec
  for x in zqdisagree zqlow zqnone zqother; do once "$L: $x is said once" "$x"; done
}
c_other_spec() {  # the same number in two specs: one refused, the other decided with no judge
  local L="refused in one spec, decided in the other ($M)"
  rpt "$L" "$(printf '.decisions |= map(select(.slug == "%s"))' "$S1")" \
    "$(recs "{\"slug\":\"$S2\",\"state\":\"refused\",\"lead\":\"C\",\"option\":\"E\",\"confidence\":\"high\",\"reason\":\"zqreason\",\"why\":\"the judge names option E, not C\"}")"
  eq "$L: the decided one has no judge line" "$(under "### $S1 D-1" | grep -ci judge)" 0
  eq "$L: the refused one is listed" "$(row "$S2" D-1 | grep -c .)" 1
  eq "$L: and nothing else is" "$(rows | grep -c .)" 1
}
c_text() {  # the judge's words stay text
  local L="hostile text ($M)" x long list
  # A backslash, markdown, HTML and shell text can all come from decide: it strips only control characters.
  list=$(jq -cn --arg r "ZQA # Heading [a link](http://example.invalid/x) **bold** <b>tag</b> back\`tick \`\`\` fence C:\\new\\table \$(touch $C/canary) a[\$(touch $C/canary)] %s%n | ZQZ" \
    '{state: "refused", lead: "C", d: "D-11", option: "E", confidence: "high", reason: $r, why: "the judge names option E, not C"}')
  rpt "$L, markdown" . "$(recs "$list")"
  once "$L, markdown: the reason is on one line" ZQA
  x=$(row "$S1" D-11)
  in_span "$L, markdown: all of it in one code span" "$x" ZQA ZQZ
  out=$x
  for t in '# Heading' '[a link](http://example.invalid/x)' '**bold**' '<b>tag</b>' 'C:\new\table' '%s%n'; do
    if grep -qF -- "$t" <<<"$x"; then ok; else bad "$L, markdown: the reason holds '$t' as it was"; fi
  done
  if [[ -e "$C/canary" ]]; then bad "$L: the reason ran a command"; else ok; fi

  # Never from decide: control characters, which it strips, and more than 300 characters, which it cuts.
  list=$(jq -cn '{state: "refused", lead: "C", d: "D-11", option: "E", confidence: "high", why: "the judge names option E, not C",
    reason: "ZQA one\n## Fake heading\r\n```\ntwo\u001b[31m red\u0007 \u009b \u202e turned \u2028 parted\tZQZ"}')
  rpt "$L, control characters, never from decide" . "$(recs "$list")"
  x=$(row "$S1" D-11)
  in_span "$L, control characters: one line, one code span" "$x" ZQA ZQZ
  out=$R; hasnt "$L, control characters: no line of its own" '^(## Fake|```|two)'
  for t in $'\x1b' $'\x07' $'\r' $'\xc2\x9b' $'\xe2\x80\xae' $'\xe2\x80\xa8'; do
    out=$(printf '%q' "$t"); if LC_ALL=C grep -qF -- "$t" <<<"$R"; then bad "$L, control characters: this one is gone"; else ok; fi
  done

  printf -v long '%*s' 299 ''; long="s${long// /q}"
  rpt "$L, 300 characters" . "$(recs "{\"state\":\"refused\",\"lead\":\"C\",\"d\":\"D-11\",\"option\":\"E\",\"confidence\":\"high\",\"reason\":\"$long\",\"why\":\"the judge names option E, not C\"}")"
  once "$L, 300 characters: whole" "$long"
  rpt "$L, 400 characters, never from decide" . "$(recs "{\"state\":\"refused\",\"lead\":\"C\",\"d\":\"D-11\",\"option\":\"E\",\"confidence\":\"high\",\"reason\":\"${long}$(printf '%*s' 100 '' | tr ' ' q)\",\"why\":\"the judge names option E, not C\"}")"
  once "$L, 400 characters: cut to 300" "${long:0:280}"
  never "$L, 400 characters: no more than 300" "${long}q"
}
c_fields() {  # values that no script writes, in the other fields of a list of objects
  local L="odd fields, never from decide ($M)"
  rpt "$L, text" . "$(recs \
    '{"option":"A\n## Fake option","confidence":"high\n## Fake confidence","reason":"x"}' \
    '{"d":"D-11","state":"refused","lead":"C\n## Fake lead","option":"E\n## Fake judge `code`","confidence":"high\n## Fake level","reason":"ZQA ZQZ","why":"said\n## Fake why"}')"
  out=$R; hasnt "$L, text: none gets a line of its own" '^## Fake'
  eq "$L, text: the refused one is one line" "$(row "$S1" D-11 | grep -c .)" 1
  in_span "$L, text: and its reason is in one code span" "$(row "$S1" D-11)" ZQA ZQZ
  # What these say isn't settled, only that the report survives them, which rpt checks.
  rpt "$L, types" . "$(recs '{"option":7,"confidence":["high"],"reason":{"a":1}}' \
    '{"d":"D-11","state":"refused","lead":3,"option":{"a":"b"},"confidence":true,"reason":["x"],"why":9}')"
}
c_damaged() {  # c_damaged <label> <judge value>
  local L="damaged, never from decide ($M, $1)"
  rpt "$L" . "$2"
  eq "$L: one line says it can't be read" "$(grep -icE 'judge.*read|read.*judge' <<<"$R")" 1
}
c_parked() {  # a task really parked on the decision the judge refused, with its brief in the log
  local L="refused, with a task parked on it ($M)" x a b
  cp "$C/base.json" "$J"; mkbrief 'Which name should T2 use?'
  hw task "$S1" T2 park --kind decision --brief-file "$C/brief.md"; code "fixture ($M): T2 is parked" 0
  eq "fixture ($M): on D-2" "$(jq -r '.tasks[] | select(.status == "parked") | "\(.slug) \(.id) \(.parked.d)"' "$J")" "$S1 T2 D-2"
  cp "$J" "$C/parked.json"; BASE="$C/parked.json"

  rpt "no judge list, a task parked ($M)" .
  eq "no judge list, a task parked ($M): its block, as on 0.9.1" "$(under "### $S1 T2" | sed -n '1,4p')" "$PARKED"
  out=$R; hasnt "no judge list, a task parked ($M): the report never mentions a judge" '[Jj]udge'

  rpt "$L" . "$(recs '{"d":"D-2","state":"refused","lead":"C","option":"E","confidence":"high","reason":"zqparked is safer","why":"the judge names option E, not C"}')"
  once "$L: one block" "$HEAD"
  eq "$L: one line" "$(rows | grep -c .)" 1
  once "$L: the reason is said once" zqparked
  x=$(row "$S1" D-2); in_span "$L: with the reason" "$x" zqparked safer
  a=$(line_of "### $S1 T2") b=$(line_of "$HEAD"); out="the parked task is on line ${a:-none}, the block on line ${b:-none}"
  if [[ -n "$a" && -n "$b" ]] && (( a < b )); then ok; else bad "$L: the block comes after the parked task"; fi

  rpt "$L, and another refused" . "$(recs '{"d":"D-2","state":"refused","lead":"C","option":"E","confidence":"high","reason":"zqparked","why":"the judge names option E, not C"}' \
    '{"d":"D-11","state":"refused","lead":"C","why":"there is no answer: the judge wrote no file"}')"
  eq "$L: the one no task waits on is listed too" "$(rows | grep -c .) $(row "$S1" D-11 | grep -c .)" '2 1'
  c_damaged 'a string, with a task parked' '"asked"'
}

suite() {  # suite <mock>
  place "$1"; BASE="$C/base.json"
  c_none; c_agreed; c_asked; c_refused; c_other_spec; c_text; c_fields
  c_damaged 'a string' '"asked"'
  c_damaged 'false' 'false'
  c_damaged 'an object' '{"slug": "rep-one", "d": "D-1", "state": "agreed"}'
  c_damaged 'a list holding a string' "$(recs '{"option":"A","confidence":"high","reason":"smaller"}' | jq -c '. + ["x"]')"
  c_parked
}

# The mocks side by side: each has its own checkout, and its totals come back in a file.
for m in web workspace; do
  { pass=0 fail=0; suite "$m"; printf '%s %s\n' "$pass" "$fail" > "$WORK/$m.sum"; } > "$WORK/$m.out" 2>&1 &
done
wait
for m in web workspace; do
  cat "$WORK/$m.out"
  if read -r p f 2>/dev/null < "$WORK/$m.sum"; then pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/$m.out"); bad "$m ended before its last check"; fi
done
finish
