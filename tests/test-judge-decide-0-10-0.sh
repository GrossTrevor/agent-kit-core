#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, jq and shell text that must never be expanded
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# hawthorne decide with DECISION_JUDGE_CMD set (core-0-10-0-judge T2: R2-R11, R13, R14, R21), on scratch checkouts of both
# mocks, each with a run over two specs. R12 has its own file, tests/test-judge-prop-0-10-0.sh.
#   - asking: exit 4, two lines, the last one the whole command; what the question holds and what it must not; the record.
#   - answering: agreeing at high or medium is decided, and every other answer is refused, beside an allowed twin.
#   - the state table: asked, agreed after a crash, refused for good, and a record that can't be read.
#   - the floor first, word for word as with no key, before the ask, after it, and with a broken key.
#   - no key: 0.9.1's exits and output, and no trace of a judge.
# The judge is a stub first on PATH, checked before every line that is run. Synthetic data only. Every case has its own copy of
# a prepared checkout, four cases at a time. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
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
SCHEMA="$CORE/lib/hawthorne/judge-answer.schema.json"
S1=floor-demo S2=floor-two
JOBS=4
CLI="clau""de"  # from pieces, so no command line that shows this file holds it
VALID='judge-tool --schema <schema> -o <out> "<prompt>"'
Q1='Which file layout should T1 use?'
LEAK=ZQLEAK

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/kits" "$WORK/res" "$WORK/c" "$WORK/why" || exit 2
: > "$STUB_LOG"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2  # preflight asks it for its flags and its login
# The judge: logs its arguments one a line, then writes the case's answer, if it has one, to the file after -o.
printf '%s\n' '#!/usr/bin/env bash' '{ echo "== call"; printf "%s\n" "$@"; } >> "${JUDGE_LOG:?}"' 'o=' \
  'while (( $# )); do if [[ "$1" == -o ]]; then o=$2; fi; shift; done' \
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

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
yes_() { if "${@:2}"; then ok; else bad "$1"; fi; }  # yes_ <label> <command...>
no_() { if "${@:2}"; then bad "$1"; else ok; fi; }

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
DONE=0
collect() {
  local n p f
  wait
  for (( n = DONE + 1; n <= NJ; n++ )); do
    cat "$WORK/res/$n.out"
    if read -r p f 2>/dev/null < "$WORK/res/$n.sum"; then pass=$((pass + p)) fail=$((fail + f))
    else out=$(tail -n 5 "$WORK/res/$n.out"); bad "case $n ended before its last check"; fi
  done
  DONE=$NJ
}

# ---- Kits and checkouts ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <name> [<line>...]: a copy of the mock's kit with these lines, and no other, for the key
  local d="$WORK/kits/$1-$2" m=$1; shift 2
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit" "$d/" || exit 2
  grep -v "^$KEY=" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf" || exit 2
}
kit() { A="$WORK/kits/$M-$1/kit/adapter.conf"; }  # kit <name>: the adapter in force
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P; stdout alone in $C/so, both in $out, the exit in $rc
  NOW=$((NOW + 60))
  (cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" JUDGE_LOG="$C/argv" timeout 180 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); }
at() {  # at <dir>: the checkout under it becomes the current one
  C=$1
  if [[ "$M" == web ]]; then P="$C/webapp" SP="$C/webapp/docs/specs"; else P="$C/root" SP="$C/root/specs"; fi
  B="$C/brief.md" AN="$C/answer.md" ANS="$C/judge.json"
  RID=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  J="$P/.agent/hawthorne/run-$RID.json" JD="$P/.agent/hawthorne/judge"
  JQ="$JD/$RID-$S1-D-1.md" JA="$JD/$RID-$S1-D-1.json"
}
fresh() {  # fresh [asked]: a copy of the mock's prepared checkout, with the kit whose key is set
  NCO=$((NCO + 1))
  cp -R "$WORK/tpl-$M${1:+-$1}" "$WORK/c/$CN.$NCO" || exit 2
  at "$WORK/c/$CN.$NCO"; kit on
}
place() {  # place <mock>: its checkout, both specs approved, and a run over them, in $WORK/tpl-<mock>
  local r s
  M=$1; mkdir -p "$WORK/tpl-$M"; at "$WORK/tpl-$M"; kit empty
  if [[ "$M" == web ]]; then
    new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
  fi
  for s in "$S1" "$S2"; do
    mkdir -p "$SP/$s"
    printf '# %s\n\nSomething small.\n' "$s" > "$SP/$s/requirements.md"
    printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$SP/$s/plan.md"
    out=$(ks init "$s" && ks sync "$s" && ks set "$s" phase approved); rc=$?
    code "fixture ($M): $s is approved" 0
  done
  if [[ "$M" == web ]]; then git -C "$P" add -A; git -C "$P" commit -qm specs; fi
  hw preflight "$S1" "$S2"; code "fixture ($M): preflight passes" 0
  hw init "$S1" "$S2" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($M): init makes the run" 0
  at "$C"
  if [[ ! -f "$J" ]]; then out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($M): the run file exists"; echo "Bail out! no run"; exit 2; fi
}

# ---- Briefs and answers ------------------------------------------------------------------------------------------------
# mkbrief [q=<question>] [ctx=<context>] [rev=<r>] [conf=<text>] [rec=<letter>] [tag=<[ask: …]>] [opta=<A's text>] [optc=<line>]
# [xctx=<lines after the context>] [xopt=<lines after the options>] [xrec=<lines after the recommendation>]
mkbrief() {
  local kv q=$Q1 ctx='requirements.md R1 leaves it open. Guess: either works.' rev=yes conf='Confidence: medium.' rec=A
  local tag='' opta='The simple way, one file.' optc='' xctx='' xopt='' xrec=''
  for kv in "$@"; do
    case "$kv" in
      q=*) q=${kv#*=} ;; ctx=*) ctx=${kv#*=} ;; rev=*) rev=${kv#*=} ;; conf=*) conf=${kv#*=} ;; rec=*) rec=${kv#*=} ;;
      tag=*) tag=${kv#*=} ;; opta=*) opta=${kv#*=} ;; optc=*) optc=${kv#*=} ;;
      xctx=*) xctx=${kv#*=} ;; xopt=*) xopt=${kv#*=} ;; xrec=*) xrec=${kv#*=} ;;
      *) echo "Bail out! mkbrief: $kv"; exit 2 ;;
    esac
  done
  {
    printf '### D-?: %s   [blocks: T1]  [reversible: %s]%s\n' "$q" "$rev" "${tag:+  $tag}"
    printf '%s\n' "**Why it matters now:** the task can't finish without this." "**Context:** $ctx"
    [[ -z "$xctx" ]] || printf '%s\n' "$xctx"
    printf '%s\n' '**Options:**' "  A. $opta" '  B. The other way, two files.'
    [[ -z "$optc" ]] || printf '  %s\n' "$optc"
    [[ -z "$xopt" ]] || printf '%s\n' "$xopt"
    printf "**Recommendation:** %s because it's smaller.%s\n" "$rec" "${conf:+ $conf}"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test.'
    [[ -z "$xrec" ]] || printf '%s\n' "$xrec"
    printf '%s\n' '**Timeline impact:** none.'
  } > "$B"
}
mkanswer() { printf 'Option: %s\nWhy: %s\nReverse: move the file back\nCost: ten minutes\n' "$1" "${2:-the smallest change}" > "$AN"; }
opinion() { printf '{"option": "%s", "confidence": "%s", "reason": "%s"}\n' "$1" "${2:-high}" "${3:-it is the smaller one}"; }
AGREE=$(opinion A)

# ---- Deciding ----------------------------------------------------------------------------------------------------------
decide() {  # decide [<risk> [<slug>]]
  hw decide "${2:-$S1}" --brief-file "$B" --answer-file "$AN" --risk "${1:-low}" --task T1
}
rec() {  # rec <jq filter> [<slug> [<D-id>]]: what it gives for that decision's one record
  jq -r --arg s "${2:-$S1}" --arg d "${3:-D-1}" "[.judge[] | select(.slug == \$s and .d == \$d)] | if length == 1 then .[0] else error(\"\\(length) records\") end | $1" "$J" 2>&1
}
undecided() {  # undecided <label> [<slug>]: nothing decided in the log or the run file
  local o=$out
  eq "$1: the run file has no decision" "$(jq -c .decisions "$J" 2>&1)" '[]'
  out=$(cat "$SP/${2:-$S1}/decisions.md" 2>&1)
  hasnt "$1: the log has no answer" 'decided-by-hawthorne|\*\*Answer'
  out=$o
}
LINE_ERE='^judge-tool --schema [A-Za-z0-9._/+-]+ -o [A-Za-z0-9._/+-]+ "[^"$`\\]+"$'
asked() {  # asked <label> [<slug> [<D-id>]]: the last decide asked, and did nothing else
  local o=$out
  code "$1: exit 4" 4
  eq "$1: two lines" "$(wc -l < "$C/so")" 2
  out=$(tail -n 1 "$C/so"); has "$1: the last line is the whole command" "$LINE_ERE"; out=$o
  undecided "$1" "${2:-$S1}"
  eq "$1: recorded as asked" "$(rec .state "${2:-$S1}" "${3:-D-1}")" asked
}
refused() {  # refused <label> [<slug> [norecord]]: the last decide refused D-1, and recorded that
  local s=${2:-$S1} o=$out
  code "$1: exit 3" 3
  hasF "$1: prints the park step" 'hawthorne task <slug> <id> park --kind decision --d D-1'
  hasnt "$1: prints no command to run" '^judge-tool '
  undecided "$1" "$s"
  if [[ -z "${3:-}" ]]; then
    eq "$1: recorded as refused, with a reason why" "$(rec '[.state, (.why | type == "string" and length > 3)] | @tsv' "$s")" $'refused\ttrue'
  fi
  out=$o
}
decided() {  # decided <label> [<letter> [<slug>]]: the last decide recorded D-1 with that option, and the judge's agreement
  local l=${2:-A} s=${3:-$S1} o=$out
  code "$1: exit 0" 0
  has "$1: says so" '^D-1 decided-by-hawthorne'
  out=$(ks decision show "$s" D-1)
  has "$1: in the log" '^\*\*Status:\*\* decided-by-hawthorne'
  has "$1: with the option" "^\\*\\*Answer \\(Hawthorne, review in the morning\\):\\*\\* Option $l"
  eq "$1: in the run file" "$(jq -r --arg s "$s" '[.decisions[] | select(.slug == $s) | "\(.d) \(.option)"] | join(", ")' "$J" 2>&1)" "D-1 $l"
  eq "$1: recorded as agreed" "$(rec '[.state, .option] | @tsv' "$s")" "agreed"$'\t'"$l"
  out=$o
}
judge() {  # judge [<answer>]: runs the line decide printed, as printed, with the stub giving this answer (none: no file)
  local line
  if [[ "$(command -v judge-tool)" != "$WORK/bin/judge-tool" ]]; then echo "Bail out! judge-tool on PATH isn't this test's stub"; exit 2; fi
  line=$(tail -n 1 "$C/so")
  # Only a line of the one expected shape is ever run.
  if ! [[ "$line" =~ $LINE_ERE ]]; then out=$line; bad "the printed line can be run"; return 0; fi
  if [[ -n "${1:-}" ]]; then printf '%s\n' "$1" > "$ANS"; else ANS=""; fi
  (cd "$P" && JUDGE_LOG="$C/argv" JUDGE_ANSWER="$ANS" bash -c "$line" </dev/null); rc=$?
  code "the printed line runs" 0
  ANS="$C/judge.json"
}
put() { mkdir -p "$JD"; printf '%s\n' "$1" > "$JA"; }  # put <answer>: straight into the answer file

# =======================================================================================================================
# The cases
# =======================================================================================================================
c_flow() {  # c_flow <confidence>: ask, judge, decide, on a fresh checkout
  local L="flow ($M, $1)" sha
  local -a a=()
  fresh; mkbrief; mkanswer A "WHYTEXT the smallest"; decide
  asked "R5 $L"
  eq "R14 $L: the record's fields" "$(rec 'keys | join(" ")')" 'asked confidence d lead option reason sha slug state why'
  eq "R14 $L: the lead's letter, and nothing from a judge yet" "$(rec '[.lead, .option, .confidence, .reason, (.asked | type)] | @json')" '["A",null,null,null,"string"]'
  sha=$(rec .sha); out=$sha; has "$L: a sha256" '^[0-9a-f]{64}$'
  out=$(ks decision show "$S1" D-1); has "R5 $L: the brief is filed, open" '^\*\*Status:\*\* open '
  yes_ "R5 $L: the question is a file" test -f "$JQ"
  no_ "R5 $L: no answer file yet" test -e "$JA"
  no_ "R21 $L: decide never runs the judge" test -e "$C/argv"
  judge "$(opinion A "$1" 'REASONTEXT it is smaller')"
  if [[ -f "$C/argv" ]]; then mapfile -t a < "$C/argv"; fi
  eq "R7 $L: one call with five arguments" "${#a[@]} ${a[0]:-} ${a[1]:-} ${a[3]:-}" '6 == call --schema -o'
  yes_ "R7 $L: the schema's path" test "$(cd "$P" && realpath -m -- "${a[2]:-/}")" -ef "$SCHEMA"
  eq "R7 $L: the answer's path" "$(cd "$P" && realpath -m -- "${a[4]:-/}")" "$JA"
  out=${a[5]:-}; hasF "R7 $L: the prompt names the question" "$RID-$S1-D-1.md"
  hasntF "R7 $L: the prompt holds nothing of the brief" 'file layout'
  decide
  decided "R8 $L"
  eq "R14 $L: the judge's confidence and reason, the same sha" "$(rec '[.lead, .confidence, .reason, .sha] | @tsv')" "A"$'\t'"$1"$'\tREASONTEXT it is smaller\t'"$sha"
  eq "$L: still one call" "$(grep -c '^== call' "$C/argv")" 1
  out=$(jq -r '.log[].text' "$J"); hasntF "R13 $L: the run's log notes hold none of the judge's words" REASONTEXT
  decide
  code "$L: a third call finds it answered, as on 0.9.1" 2
  has "$L: and says so" 'already answered'
  eq "$L: it stays agreed" "$(rec .state)" agreed
}
c_letter_b() {  # the letters aren't fixed: a brief that recommends B
  fresh; mkbrief rec=B; mkanswer B; decide; asked "R8 ($M, lead B)"
  judge "$(opinion B)"; decide; decided "R8 ($M, lead B, the judge says B)" B
  fresh; mkbrief rec=B; mkanswer B; decide
  judge "$(opinion A)"; decide; refused "R9 ($M, lead B, the judge says A)"
}

# ---- R9: each answer on a checkout that has asked ----------------------------------------------------------------------
reason_of() { printf '%s\n' "${out%%Park the task*}" > "$WORK/why/$M-$1"; }
c_answer() {  # c_answer <label> yes|no <answer> [<the record's option, confidence and reason>]
  fresh asked; put "$3"; decide
  if [[ "$2" == yes ]]; then decided "R8 ($M): $1"
  else
    refused "R9 ($M): $1"
    [[ -z "${4:-}" ]] || eq "R14 ($M): $1: what the record keeps of the answer" "$(rec '[.option, .confidence, .reason] | @json')" "$4"
  fi
  case "$1" in 'two objects') reason_of shape ;; 'a letter the brief lacks') reason_of letter ;; none) reason_of none ;;
    'the other option') reason_of other ;; low) reason_of low ;; esac
}
c_size() {  # c_size <bytes> yes|no <front|back>: the same agreeing answer, padded with blanks to that size
  local pad
  fresh asked; mkdir -p "$JD"
  printf -v pad '%*s' "$(( $1 - ${#AGREE} ))" ''
  if [[ "$3" == back ]]; then printf '%s%s' "$AGREE" "$pad" > "$JA"; else printf '%s%s' "$pad" "$AGREE" > "$JA"; fi
  eq "fixture ($M): the answer has $1 bytes" "$(wc -c < "$JA")" "$1"
  decide
  if [[ "$2" == yes ]]; then decided "R9 ($M): $1 bytes, blanks at the $3"; else refused "R9 ($M): $1 bytes, blanks at the $3"; reason_of big; fi
}
c_file() {  # c_file <kind>: what is at the answer's path isn't a regular file that can be read
  fresh asked; mkdir -p "$JD"
  case "$1" in
    missing) ;;
    link) printf '%s\n' "$AGREE" > "$C/elsewhere.json"; ln -s "$C/elsewhere.json" "$JA" ;;
    'dead link') ln -s "$C/nowhere.json" "$JA" ;;
    directory) mkdir "$JA" ;;
    fifo) mkfifo "$JA" ;;
    unreadable) printf '%s\n' "$AGREE" > "$JA"; chmod 000 "$JA" ;;
    empty) : > "$JA" ;;
  esac
  decide; refused "R9 ($M): $1"
  case "$1" in missing | link) reason_of "$1" ;; esac
  eq "R14 ($M): $1: the record has no judge's answer" "$(rec '[.option, .confidence, .reason] | @json')" '[null,null,null]'
}

# ---- R10, R11 and the state table --------------------------------------------------------------------------------------
swap() {  # swap <slug> <old> <new>: changes text in that spec's log, once
  local f="$SP/$1/decisions.md" t
  t=$(cat "$f" 2>/dev/null)
  if [[ "$t" != *"$2"* ]]; then out=$t; bad "fixture ($M): the log holds '$2'"; return 0; fi
  printf '%s\n' "${t/"$2"/"$3"}" > "$f"
}
c_changed() {  # c_changed context|option|both|unrelated|agreed
  fresh asked; put "$AGREE"
  case "$1" in
    context) swap "$S1" 'leaves it open' 'settles it' ;;
    option) swap "$S1" 'The simple way, one file' 'The simple way, nine files' ;;
    both) mkbrief rec=B; mkanswer B; swap "$S1" '**Recommendation:** A' '**Recommendation:** B'; put "$(opinion B)" ;;
    agreed) state agreed; swap "$S1" 'leaves it open' 'settles it' ;;
    unrelated) mkbrief 'q=Which port should T1 use?'; cp "$B" "$C/other.md"; ks decision add "$S1" --file "$C/other.md" --by hawthorne >/dev/null; mkbrief ;;
  esac
  decide
  if [[ "$1" == unrelated ]]; then decided "R10 ($M): another entry in the log changes nothing"
  else refused "R10 ($M): the entry changed after the ask ($1)"; fi
}
c_lead_alone() {  # the option changed on its own is the floor's to refuse, and the ask still stands
  fresh asked; put "$(opinion B)"; mkanswer B; decide
  code "R10 ($M): the lead's option changed on its own: exit 3" 3
  has "R10 ($M): in the floor's words" "option B isn't the brief's recommendation"
  undecided "R10 ($M): the lead's option changed on its own"
  eq "R10 ($M): the record stays asked" "$(rec .state)" asked
  put "$AGREE"; mkanswer A; decide; decided "R10 ($M): the first option again"
}
c_sticky() {  # c_sticky <label> <first answer, empty for none>: R11
  fresh asked; [[ -z "$2" ]] || put "$2"
  decide; refused "R11 ($M, $1): the first refusal"
  put "$AGREE"; decide; refused "R11 ($M, $1): the answer corrected after it"
  put "$AGREE"; decide; refused "R11 ($M, $1): and again after the second"
  [[ -z "$2" ]] || eq "R14 ($M, $1): the record keeps what the judge first said" "$(rec .option)" "$(jq -r .option <<<"$2")"
}
state() {  # state <state>: that state in the one record, the rest as it is
  jq --arg x "$1" '.judge[0].state = $x' "$J" > "$C/j" && cp "$C/j" "$J"
}
c_agreed() {  # c_agreed same|gone|disagrees: agreed, but the log's entry is still open
  fresh asked; put "$AGREE"; state agreed
  case "$1" in gone) rm -f "$JA" ;; disagrees) put "$(opinion B)" ;; esac
  decide
  if [[ "$1" == same ]]; then decided "agreed before a crash ($M): the same answer file"
  else refused "agreed before a crash ($M): the answer file $1"; fi
}
c_damaged() {  # c_damaged <label> <jq filter on the run file>
  fresh asked; put "$AGREE"
  if jq "$2" "$J" > "$C/j"; then cp "$C/j" "$J"; else bad "fixture ($M): $1"; fi
  decide; refused "a damaged record ($M, $1)" "$S1" norecord
}
c_damaged_first() {  # a judge value of the wrong type, before any ask
  fresh; mkbrief; mkanswer A
  jq '.judge = "asked"' "$J" > "$C/j" && cp "$C/j" "$J"
  decide; refused "a damaged record ($M, a string before any ask)" "$S1" norecord
}
c_two_specs() {
  local q2
  fresh; q2="$JD/$RID-$S2-D-1.json"; mkbrief; mkanswer A
  decide low "$S1"; asked "two specs ($M): the first one's D-1"; judge "$AGREE"
  decide low "$S2"; asked "two specs ($M): the second one's D-1" "$S2"
  no_ "two specs ($M): the second has no answer yet" test -e "$q2"
  decide low "$S2"
  code "two specs ($M): the second, with no answer of its own: exit 3" 3
  eq "two specs ($M): each has its own state" "$(rec .state "$S1") $(rec .state "$S2")" 'asked refused'
  decide low "$S1"; decided "two specs ($M): the first, after the second was refused"
  fresh; mkbrief; mkanswer A
  decide low "$S1"; judge "$(opinion B)"; decide low "$S1"; refused "two specs ($M): the first refused"
  decide low "$S2"; asked "two specs ($M): the second is still asked" "$S2"; judge "$AGREE"
  decide low "$S2"; decided "two specs ($M): and decided" A "$S2"
}

# ---- Before the ask ----------------------------------------------------------------------------------------------------
c_planted() {  # c_planted file|link|directory|judge-link|judge-file
  fresh; mkbrief; mkanswer A; printf '%s\n' "$AGREE" > "$C/elsewhere.json"
  case "$1" in
    file) put "$AGREE" ;;
    link) mkdir -p "$JD"; ln -s "$C/elsewhere.json" "$JA" ;;
    directory) mkdir -p "$JA"; : > "$JA/kept" ;;
    judge-link) mkdir "$C/outside"; ln -s "$C/outside" "$JD" ;;
    judge-file) : > "$JD" ;;
  esac
  decide
  case "$1" in
    file | link)
      asked "an answer planted before the ask ($M, $1)"
      out=$(ls -la "$JD" 2>&1); no_ "an answer planted before the ask ($M, $1): it is gone" test -e "$JA" -o -L "$JA"
      eq "an answer planted before the ask ($M, $1): a link's target is untouched" "$(cat "$C/elsewhere.json")" "$AGREE"
      decide; refused "an answer planted before the ask ($M, $1): it never counts" ;;
    *)
      refused "no place for the answer ($M, $1)"
      [[ "$1" != judge-link ]] || eq "no place for the answer ($M, $1): nothing written through the link" "$(ls -A "$C/outside")" '' ;;
  esac
}
c_badpath() {  # a checkout whose path would need quoting
  fresh; mkdir "$C/odd dir"; mv "$P" "$C/odd dir/"; at "$C/odd dir"; mkbrief; mkanswer A
  decide; refused "a path that needs quoting ($M)"
}
c_readonly_ask() {  # the run file can't be written before the ask
  fresh; mkbrief; mkanswer A; mkdir -p "$JD"; chmod 555 "$P/.agent/hawthorne"
  decide; chmod 755 "$P/.agent/hawthorne"
  code "the ask can't be recorded ($M): exit 2" 2
  hasnt "the ask can't be recorded ($M): no command to run" '^judge-tool '
  undecided "the ask can't be recorded ($M)"
  eq "the ask can't be recorded ($M): no record" "$(jq -c 'has("judge")' "$J")" false
  decide; asked "the ask can't be recorded ($M): asked once it can be"
}
c_readonly_refusal() {  # refused can't be written: the refusal stands all the same
  fresh asked; put "$(opinion B)"; chmod 555 "$P/.agent/hawthorne"
  decide; chmod 755 "$P/.agent/hawthorne"
  refused "the refusal can't be recorded ($M)" "$S1" norecord
}
c_badkey() {  # c_badkey <kit name>: R3, and once refused the repaired key doesn't bring it back
  fresh; kit "$1"; mkbrief; mkanswer A; decide
  refused "R3 ($M, $1)"
  hasF "R3 ($M, $1): names the key" "$KEY"
  eq "R14 ($M, $1): the record has the lead's letter and a sha, and no answer" \
    "$(rec '[.lead, (.sha | test("^[0-9a-f]{64}$")), .option, .confidence, .reason] | @json')" '["A",true,null,null,null]'
  kit on; decide; refused "R11 ($M, $1): the key repaired in the same run"
}
c_badkey_after() {  # the key breaks between the ask and the answer
  fresh asked; put "$AGREE"; kit missing-out; decide
  refused "R3 ($M): the key broken after the ask"
}

# ---- R4: the floor first, in today's words -----------------------------------------------------------------------------
c_floor() {  # c_floor <label> <wanted text> <wanted exit> <risk> <option> <brief field...>
  local L="R4 ($M, $1)" want=$2 wrc=$3 risk=$4 opt=$5 k base; shift 5
  local -a f=("$@")
  fresh; mkbrief "${f[@]}"; mkanswer "$opt"; cp "$B" "$WORK/c/$CN.b.md"; cp "$AN" "$WORK/c/$CN.a.md"
  for k in empty on missing-out second; do
    if [[ "$k" == second ]]; then fresh asked; kit on; else fresh; kit "$k"; fi
    B="$WORK/c/$CN.b.md" AN="$WORK/c/$CN.a.md"  # one path for all, so that the messages can be compared whole
    decide "$risk"
    if [[ "$k" == empty ]]; then
      base="$rc $out"
      code "$L: refused with no key" "$wrc"; hasF "$L: the floor's words" "$want"
      continue
    fi
    eq "$L: with the key ($k), today's exit and output" "$rc $out" "$base"
    no_ "$L: the judge isn't called ($k)" test -e "$C/argv"
    if [[ "$k" == second ]]; then eq "$L: the ask still stands" "$(rec .state)" asked
    else
      eq "$L: nothing recorded ($k)" "$(jq -c 'has("judge")' "$J")" false
      no_ "$L: no question ($k)" test -e "$JD"
    fi
  done
}
c_floor_logged() {  # c_floor_logged <label> <wanted text> <the logged brief's field>: refused on the entry in the log
  local L="R4 ($M, logged $1)" k base
  for k in empty on missing-out; do
    fresh; kit "$k"; mkbrief "$3"; ks decision add "$S1" --file "$B" --by hawthorne >/dev/null
    mkbrief; mkanswer A; decide
    if [[ "$k" == empty ]]; then
      base="$rc $out"
      code "$L: refused with no key" 3; hasF "$L: the floor's words" "$2"; hasF "$L: on the entry" 'D-1'
      continue
    fi
    eq "$L: with the key ($k), today's exit and output" "$rc $out" "$base"
    eq "$L: nothing recorded ($k)" "$(jq -c 'has("judge")' "$J")" false
    no_ "$L: no question ($k)" test -e "$JD"
  done
}

# ---- R6 and R7: the question and the command ---------------------------------------------------------------------------
c_question() {  # c_question <label> <brief field...>: the marker is only in the lead's own opinion
  local L="R6 ($M, $1)" n; shift
  fresh; mkbrief 'ctx=CONTEXTTEXT leaves it open.' 'optc=C. The third way, OPTIONTHREE.' "conf=$LEAK. Confidence: medium." "$@"
  mkanswer A "$LEAK"
  out=$(cat "$B"); hasF "fixture $L: the brief holds the marker" "$LEAK"
  decide; asked "$L"
  out=$(cat "$JQ" 2>&1)
  hasntF "$L: none of the lead's opinion" "$LEAK"
  hasnt "$L: no Recommendation, and nothing from under it" '\*\*Recommendation|What would change it|Timeline impact'
  hasF "$L: the heading" 'Which file layout should T1 use?'
  hasF "$L: why it matters" "the task can't finish without this"
  hasF "$L: the context" CONTEXTTEXT
  n=$(grep -oE '(The simple way|The other way|OPTIONTHREE)' <<<"$out" | paste -sd'|')
  eq "$L: the options, in their order" "$n" 'The simple way|The other way|OPTIONTHREE'
}
c_question_lines() {  # the lines under a kept field stay, and the log's entry is the source
  fresh; mkbrief 'ctx=LOGGEDCONTEXT' $'xctx=  a second line, UNDERCONTEXT' 'optc=C. The third way' $'xopt=     UNDEROPTION'
  ks decision add "$S1" --file "$B" --by hawthorne >/dev/null
  mkbrief 'ctx=FILECONTEXT'; mkanswer A; decide; asked "R6 ($M): a brief filed earlier"
  out=$(cat "$JQ" 2>&1)
  for n in LOGGEDCONTEXT UNDERCONTEXT UNDEROPTION; do hasF "R6 ($M): the question holds $n" "$n"; done
  hasntF "R6 ($M): it comes from the log, not the file" FILECONTEXT
}
c_command() {  # R7: two briefs in one checkout, one plain and one full of shell text
  local one two n="$WORK/c/$CN.pwned"
  local nasty='"$(touch '"$n"')" `touch '"$n"'` & <prompt> <schema> <out> '"'x' \"y\" ; | > \\ %s \$HOME *"
  fresh; mkbrief; mkanswer A; decide; asked "R7 ($M): a plain brief"; one=$(tail -n 1 "$C/so")
  # No backslash in the question: kit-status wouldn't know such a heading again, and would file it twice.
  mkbrief "q=Is ${nasty//\\/} right?" "ctx=$nasty" "opta=$nasty"; mkanswer A "$nasty"; decide
  asked "R7 ($M): a brief full of shell text" "$S1" D-2; two=$(tail -n 1 "$C/so")
  eq "R7 ($M): the command differs only in the D-id" "$two" "${one//-D-1./-D-2.}"
  out=$(cat "$JD/$RID-$S1-D-2.md" 2>&1); hasF "R7 ($M): the question holds the text as it is" "$nasty"
  judge "$AGREE"; decide
  code "R7 ($M): and it is decided" 0; has "R7 ($M): as D-2" '^D-2 decided-by-hawthorne'
  no_ "R7 ($M): none of it ran" test -e "$n"
}

# ---- R13: the judge's words are data -----------------------------------------------------------------------------------
c_reason() {  # c_reason <A|B>: 400 characters and more, with everything a terminal or a shell could act on
  local L="R13 ($M, the judge says $1)" n="$WORK/c/$CN.pwned" fill r
  fresh asked
  fill=$(printf '%400s' '' | tr ' ' x); fill=${fill//x/$'\xc3\xa9'}
  # The control and direction characters are built by jq, so this file holds none of them.
  put "$(jq -cn --arg o "$1" --arg f "$fill" --arg n "$n" '{option: $o, confidence: "high",
    reason: ("RT\u001b[31m\n\r\t\u0000\u007f\u0085\u009b\u2028\u2029\u200e\u200f\u202a\u202e\u2066\u2069$(touch \($n)) `touch \($n)` %s \\ " + $f)}')"
  decide
  if [[ "$1" == A ]]; then decided "$L"; else refused "$L"; fi
  r=$out
  eq "$L: 300 characters, no control or direction character, on one line" "$(rec '.reason | [length, test("[\\x{0}-\\x{1f}\\x{7f}-\\x{9f}\\x{200e}\\x{200f}\\x{2028}-\\x{202e}\\x{2066}-\\x{2069}]")] | @json')" '[300,false]'
  out=$(rec .reason); has "$L: the words are kept as text" '^RT'; hasF "$L: the shell text too" '$(touch '
  no_ "$L: none of it ran" test -e "$n"
  out=$r$(cat "$P/.agent/hawthorne/run-$RID.md"); hasntF "$L: no escape code in the output or the rendered run file" $'\x1b'
  hasntF "$L: no direction mark either" $'\xe2\x80\xae'
}
c_hostile_option() {  # an option that bash arithmetic or a path would act on
  local n="$WORK/c/$CN.pwned" o
  for o in "a[\$(touch $n)]" "\$(touch $n)" '../../../x'; do
    fresh asked; put "$(jq -cn --arg o "$o" '{option: $o, confidence: "high", reason: "r"}')"; decide
    refused "R13 ($M): an option that is shell text"
    no_ "R13 ($M): it never ran" test -e "$n"
  done
}

# ---- R2: no key --------------------------------------------------------------------------------------------------------
c_nokey() {  # c_nokey empty|unset
  local L="R2 ($M, the key $1)"
  fresh; kit "$1"; mkbrief; mkanswer A; put "$(opinion B)"; rm -rf "$JD"; decide
  code "$L: decided at once" 0
  eq "$L: 0.9.1's output" "$out" 'D-1 decided-by-hawthorne (review in the morning). Continue, and commit decisions.md with the task.'
  out=$(ks decision show "$S1" D-1); has "$L: in the log" '^\*\*Status:\*\* decided-by-hawthorne'
  eq "$L: the run file's decision" "$(jq -r '.decisions[] | [.d, .option, .risk, .task] | @tsv' "$J")" $'D-1\tA\tlow\tT1'
  eq "$L: no judge in the run file" "$(jq -c 'has("judge")' "$J")" false
  mkbrief 'q=Which port should T1 use?'; mkanswer B; decide
  code "$L: the floor still refuses" 3
  eq "$L: in 0.9.1's words" "$out" "OUTSIDE THE RULES: option B isn't the brief's recommendation (A). Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $B"
  no_ "$L: no judge folder" test -e "$JD"
  no_ "$L: the judge isn't called" test -e "$C/argv"
}

# =======================================================================================================================
# The schema and the help
# =======================================================================================================================
out=$(jq -c '[.type, .additionalProperties, (.required | sort), (.properties | keys), .properties.option.type, .properties.reason.type, (.properties.confidence.enum | sort)]' "$SCHEMA" 2>&1)
eq "the schema: three required fields and no other" "$out" '["object",false,["confidence","option","reason"],["confidence","option","reason"],"string","string",["high","low","medium"]]'
out=$("$HW" --help 2>&1); out=${out#*Exit:}
has "hawthorne --help: the exits name 4" '(^|[^0-9])4([^0-9]|$)'

for m in web workspace; do
  M=$m
  mkkit "$m" on "$KEY=$VALID"
  mkkit "$m" empty "$KEY="
  mkkit "$m" unset
  mkkit "$m" missing-prompt "$KEY=judge-tool --schema <schema> -o <out>"
  mkkit "$m" missing-schema "$KEY=judge-tool -o <out> \"<prompt>\""
  mkkit "$m" missing-out "$KEY=judge-tool --schema <schema> \"<prompt>\""
  mkkit "$m" unknown "$KEY=$VALID <repo>"
  mkkit "$m" forbidden "$KEY=git push origin main --schema <schema> -o <out> \"<prompt>\""
  place "$m"
  # The template most cases start from: one decision, asked.
  cp -R "$WORK/tpl-$m" "$WORK/tpl-$m-asked" || exit 2
  at "$WORK/tpl-$m-asked"; kit on; mkbrief; mkanswer A; decide
  asked "fixture ($m): the checkout that has asked"

  par c_flow high
  par c_flow medium
  par c_letter_b
  par c_two_specs

  for k in missing link 'dead link' directory fifo empty; do par c_file "$k"; done
  if (( EUID == 0 )); then echo "# skipped as root ($m): an unreadable answer, and a run file that can't be written"
  else par c_file unreadable; par c_readonly_ask; par c_readonly_refusal; fi
  par c_size 65536 yes back; par c_size 65536 yes front
  par c_size 65537 no back; par c_size 65537 no front
  N='[null,null,null]'
  par c_answer 'the plain agreeing answer' yes "$AGREE"
  par c_answer 'medium confidence' yes "$(opinion A medium)"
  par c_answer 'low' no "$(opinion A low r)" '["A","low","r"]'
  par c_answer 'the other option' no "$(opinion B high r)" '["B","high","r"]'
  par c_answer 'none' no "$(opinion none high r)" '["none","high","r"]'
  par c_answer 'a letter the brief lacks' no "$(opinion Q)"
  par c_answer 'A or B' no "$(opinion 'A or B')"
  par c_answer 'Option A' no "$(opinion 'Option A')"
  par c_answer 'a small letter' no "$(opinion a)"
  par c_answer 'an empty option' no "$(opinion '')"
  par c_answer 'a newline after the letter' no "$(opinion 'A\n')"
  par c_answer 'a NUL after the letter' no "$(opinion 'A\u0000')"
  par c_answer 'not JSON' no 'I would pick A, with high confidence.' "$N"
  par c_answer 'two objects' no "$AGREE $AGREE" "$N"
  par c_answer 'two objects, the second disagreeing' no "$AGREE"$'\n'"$(opinion B)" "$N"
  par c_answer 'text after the object' no "$AGREE and more" "$N"
  par c_answer 'a list' no "[$AGREE]" "$N"
  par c_answer 'null' no null "$N"
  par c_answer 'no option' no '{"confidence": "high", "reason": "r"}' "$N"
  par c_answer 'no confidence' no '{"option": "A", "reason": "r"}' "$N"
  par c_answer 'no reason' no '{"option": "A", "confidence": "high"}' "$N"
  par c_answer 'a fourth field' no '{"option": "A", "confidence": "high", "reason": "r", "note": "n"}' "$N"
  par c_answer 'a number as the reason' no '{"option": "A", "confidence": "high", "reason": 7}' "$N"
  par c_answer 'a list as the option' no '{"option": ["A"], "confidence": "high", "reason": "r"}' "$N"
  par c_answer 'an unknown confidence' no "$(opinion A certain)" "$N"
  par c_answer 'High' no "$(opinion A High)" "$N"

  for k in context option both unrelated agreed; do par c_changed "$k"; done
  par c_lead_alone
  par c_sticky 'no answer first' ''
  par c_sticky 'disagreeing first' "$(opinion B)"
  par c_sticky 'low first' "$(opinion A low)"
  for k in same gone disagrees; do par c_agreed "$k"; done
  par c_damaged 'a string' '.judge = "asked"'
  par c_damaged 'an object' '.judge = .judge[0]'
  par c_damaged 'a list holding a string' '.judge += ["x"]'
  par c_damaged 'two records for one decision' '.judge += [.judge[0]]'
  par c_damaged 'an unknown state' '.judge[0].state = "passed"'
  par c_damaged 'no state' 'del(.judge[0].state)'
  par c_damaged 'no sha' 'del(.judge[0].sha)'
  par c_damaged_first

  for k in file link directory judge-link judge-file; do par c_planted "$k"; done
  par c_badpath
  for k in missing-prompt missing-schema missing-out unknown forbidden; do par c_badkey "$k"; done
  par c_badkey_after

  par c_floor 'costly' 'only a decision marked [reversible: yes] can be made tonight' 3 low A rev=costly
  par c_floor 'high risk' 'a high-risk decision waits for the user' 3 high A
  par c_floor 'low confidence' 'confidence is low' 3 low A 'conf=Confidence: low.'
  par c_floor 'no confidence' 'confidence is missing' 3 low A conf=
  par c_floor 'not the recommendation' "option B isn't the brief's recommendation" 3 low B
  par c_floor 'the deferral' 'option C is the deferral' 3 low C rec=C 'optc=(C. defer, the default the agent would use)'
  par c_floor 'someone else' 'the brief asks Pat' 3 low A 'tag=[ask: Pat]'
  par c_floor 'an unknown risk' 'risk must be low, medium or high' 2 maybe A
  par c_floor_logged 'costly' "isn't marked [reversible: yes] in the log" rev=costly
  par c_floor_logged 'low confidence' 'confidence is low' 'conf=Confidence: low.'
  par c_floor_logged 'recommending B' "isn't the brief's recommendation" rec=B
  par c_floor_logged 'someone else' 'the brief asks Pat' 'tag=[ask: Pat]'

  par c_question 'its own line'
  par c_question 'lines under it' "xrec=  And $LEAK here."$'\n'"  A last $LEAK."
  par c_question 'indented' "xopt=  Recommendation: A, $LEAK"$'\n'"    under it, $LEAK"
  par c_question 'indented and bold' "xopt=  **Recommendation:** A, $LEAK"
  par c_question 'in a bullet' "xopt=- Recommendation: A, $LEAK"$'\n'"  under it, $LEAK"
  par c_question 'in a bold bullet' "xopt=  - **Recommendation:** A, $LEAK"
  par c_question 'in a heading' "xopt=#### Recommendation"$'\n'"A, $LEAK"
  par c_question 'recommended, in small letters' "xopt=recommended: A, $LEAK"
  par c_question 'under an unknown bold label' "xopt=**My pick:** A, $LEAK"$'\n'"under it, $LEAK"
  par c_question 'in the context' "xctx=  Recommendation: A, $LEAK"
  par c_question 'under an unknown label in the context' "xctx=**Lean:** A, $LEAK"
  par c_question_lines
  par c_command
  par c_reason A
  par c_reason B
  par c_hostile_option
  par c_nokey empty
  par c_nokey unset
  collect

  # R9's "say which": eight kinds of refusal, eight different reasons, whatever their wording.
  n=0
  for k in missing link big shape letter none other low; do [[ -s "$WORK/why/$m-$k" ]] && n=$((n + 1)); done
  eq "R9 ($m): every kind of refusal gives a reason" "$n" 8
  out=$(sort "$WORK/why/$m-"* | uniq -d); eq "R9 ($m): no two kinds give the same one" "$out" ''
done

finish
