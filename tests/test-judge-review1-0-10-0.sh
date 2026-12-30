#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, jq and shell text that must never be expanded
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# The six findings of the decision judge's review r1 (core-0-10-0-judge T2: R2, R3, R5, R6, R8, R10, R11), on scratch
# checkouts of both mocks, each beside a valid twin:
#   - nolib: lib/hawthorne/judge.sh missing, unreadable, or loading without its gate, the key set.
#   - adapter: a line that names the key and can't be parsed, and an adapter's directory that can't be searched.
#   - race: a second decide that runs whole between the first one's reads and its writes.
#   - entry: the log's entry changes after it was hashed and before the answer is recorded.
#   - lost refusal: a refusal the run file couldn't take still holds in that run.
#   - leak: a kept label after the Recommendation, and options that come only there.
# Nothing here races for real: a stub of head or rm, first on PATH for that one call, runs the other call to its end and
# then goes on, so the order never depends on the machine's load. The judge is never started. Synthetic data only.
# Every case has its own copy of a prepared checkout, four at a time. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME
unset AGENT_ISOLATION SPECS_TRACKED USER_LABEL KIT_STATUS_NOW DECISION_JUDGE_CMD HOOK HOOK_ARG
KEY=DECISION_JUDGE_CMD
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
S1=floor-demo S2=floor-two
JOBS=4
CLI="clau""de"  # from pieces, so no command line that shows this file holds it
VALID='judge-tool --schema <schema> -o <out> "<prompt>"'
LEAK=ZQLEAK
RECORDED='D-1 decided-by-hawthorne (review in the morning). Continue, and commit decisions.md with the task.'

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/kits" "$WORK/res" "$WORK/c" "$WORK/hooked" || exit 2
: > "$STUB_LOG"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2  # preflight asks it for its flags and its login
for t in judge-tool codex; do
  printf '%s\n' '#!/usr/bin/env bash' "echo $t >> \"$WORK/started\"" 'exit 1' > "$WORK/bin/$t" || exit 2
done
for t in semgrep gitleaks bwrap node make; do  # health asks for these
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$WORK/bin/$t" || exit 2
done
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
for t in judge-tool codex "$CLI" semgrep gitleaks bwrap node make mock-verify ws-verify; do
  chmod +x "$WORK/bin/$t" || exit 2
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
# head and rm, in a directory only a hooked call has on its PATH: the first use on the file $HOOK_ARG runs $HOOK/go first.
for t in head rm; do
  real=$(command -v "$t") || exit 2
  printf '%s\n' '#!/usr/bin/env bash' 'for a in "$@"; do' \
    '  if [[ "$a" == "${HOOK_ARG:?}" && -f "${HOOK:?}/go" ]]; then' \
    '    mv "$HOOK/go" "$HOOK/went"; bash "$HOOK/went" > "$HOOK/log" 2>&1 < /dev/null' '  fi' 'done' \
    "exec $real \"\$@\"" > "$WORK/hooked/$t" || exit 2
  chmod +x "$WORK/hooked/$t" || exit 2
done
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
cd "$WORK" || exit 2

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
yes_() { if "${@:2}"; then ok; else bad "$1"; fi; }  # yes_ <label> <command...>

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

# ---- Kits, cores and checkouts -----------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <name> [<line>...]: a copy of the mock's kit with these lines, and no other, for the key
  local d="$WORK/kits/$1-$2" m=$1; shift 2
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit" "$d/" || exit 2
  grep -v "^$KEY=" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf" || exit 2
}
kit() { A="$WORK/kits/$M-$1/kit/adapter.conf"; }  # kit <name>: the adapter in force
mkcore() {  # mkcore <kind>: a scratch core whose judge.sh is whole, or broken that way
  local d="$WORK/core-$1" f
  mkdir "$d" && cp -R "$CORE/bin" "$CORE/lib" "$CORE/VERSION" "$d/" || exit 2
  f="$d/lib/hawthorne/judge.sh"
  case "$1" in
    whole) ;;
    missing) rm -f "$f" ;;
    unreadable) chmod 000 "$f" ;;
    empty) : > "$f" ;;
    cut) head -n 60 "$CORE/lib/hawthorne/judge.sh" > "$f" ;;
    nogate) sed 's/^hw_judge_gate()/hw_judge_gate_gone()/' "$CORE/lib/hawthorne/judge.sh" > "$f" ;;
  esac || exit 2
  if [[ "$1" != whole && -r "$f" ]] && grep -q '^hw_judge_gate()' "$f"; then echo "Bail out! core-$1 still has the gate"; exit 2; fi
}
NOW=1893456000
hw() {  # hw <args...>: hawthorne ($HW) from $P; stdout alone in $C/so, both in $out, the exit in $rc
  local -a e=(env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW")
  NOW=$((NOW + 60))
  [[ -z "${HK:-}" ]] || e+=(PATH="$WORK/hooked:$PATH" HOOK="$HK" HOOK_ARG="$JA")
  (cd "$P" && "${e[@]}" timeout 180 "$HW" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); }
at() {  # at <dir>: the checkout under it becomes the current one
  C=$1
  if [[ "$M" == web ]]; then P="$C/webapp" SP="$C/webapp/docs/specs"; else P="$C/root" SP="$C/root/specs"; fi
  B="$C/brief.md" AN="$C/answer.md" LOG="$SP/$S1/decisions.md"
  RID=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  J="$P/.agent/hawthorne/run-$RID.json" JD="$P/.agent/hawthorne/judge"
  JQ="$JD/$RID-$S1-D-1.md" JA="$JD/$RID-$S1-D-1.json"
}
fresh() {  # fresh [asked]: a copy of the mock's prepared checkout, with the kit whose key is set
  NCO=$((NCO + 1)); HK=""
  cp -R "$WORK/tpl-$M${1:+-$1}" "$WORK/c/$CN.$NCO" || exit 2
  at "$WORK/c/$CN.$NCO"; kit on
}
place() {  # place <mock>: its checkout, both specs approved, and a run over them, in $WORK/tpl-<mock>
  local r s
  M=$1; HK=""; mkdir -p "$WORK/tpl-$M"; at "$WORK/tpl-$M"; kit empty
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
# mkbrief [order=late] [xrec=<lines after the recommendation>] [xend=<lines at the end>]; late: the options come after the
# recommendation, and only there
mkbrief() {
  local kv order=usual xrec='' xend='' opts
  for kv in "$@"; do
    case "$kv" in
      order=*) order=${kv#*=} ;; xrec=*) xrec=${kv#*=} ;; xend=*) xend=${kv#*=} ;;
      *) echo "Bail out! mkbrief: $kv"; exit 2 ;;
    esac
  done
  opts=$'**Options:**\n  A. The simple way, one file.\n     UNDEROPTION\n  B. The other way, two files.'
  {
    printf '%s\n' '### D-?: Which file layout should T1 use?   [blocks: T1]  [reversible: yes]' \
      "**Why it matters now:** the task can't finish without this." '  UNDERWHY' \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' '  UNDERCONTEXT'
    [[ "$order" == late ]] || printf '%s\n' "$opts"
    printf '%s\n' "**Recommendation:** A because it's smaller. Confidence: medium." \
      '  What would change it: a later requirement. If it turns out wrong: a failing test.'
    [[ -z "$xrec" ]] || printf '%s\n' "$xrec"
    [[ "$order" != late ]] || printf '%s\n' "$opts"
    printf '%s\n' '**Timeline impact:** none.'
    [[ -z "$xend" ]] || printf '%s\n' "$xend"
  } > "$B"
}
mkanswer() { printf 'Option: A\nWhy: the smallest change\nReverse: move the file back\nCost: ten minutes\n' > "$AN"; }
AGREE='{"option": "A", "confidence": "high", "reason": "it is the smaller one"}'
DISAGREE='{"option": "B", "confidence": "high", "reason": "it is the clearer one"}'
put() { mkdir -p "$JD"; printf '%s\n' "$1" > "$JA"; }  # put <answer>: straight into the answer file

# ---- Deciding ----------------------------------------------------------------------------------------------------------
decide() { hw decide "${1:-$S1}" --brief-file "$B" --answer-file "$AN" --risk low --task T1; }  # decide [<slug>]
rec() {  # rec <jq filter> [<slug>]: what it gives for the one record of that spec's D-1
  jq -r --arg s "${2:-$S1}" "[.judge[] | select(.slug == \$s and .d == \"D-1\")] | if length == 1 then .[0] else error(\"\\(length) records\") end | $1" "$J" 2>&1
}
undecided() {  # undecided <label>: nothing decided for the first spec, in the log or the run file
  local o=$out
  eq "$1: the run file has no decision" "$(jq -c --arg s "$S1" '[.decisions[] | select(.slug == $s)]' "$J" 2>&1)" '[]'
  out=$(cat "$LOG" 2>&1)
  has "$1: the log's entry is still open" '^\*\*Status:\*\* open'
  hasnt "$1: the log has no answer" 'decided-by-hawthorne|\*\*Answer'
  out=$o
}
refused() {  # refused <label>: the last decide refused D-1, and decided nothing
  code "$1: exit 3" 3
  hasF "$1: prints the park step" 'park --kind decision --d D-1'
  hasnt "$1: prints no command to run" '^judge-tool '
  undecided "$1"
}
asked() {  # asked <label>: the last decide asked, and decided nothing
  code "$1: exit 4" 4
  has "$1: prints the command" '^judge-tool '
  undecided "$1"
  eq "$1: recorded as asked" "$(rec .state)" asked
}
decided() {  # decided <label> [<slug>]: the last decide recorded that spec's D-1, with the judge's agreement
  local s=${2:-$S1}
  code "$1: exit 0" 0
  eq "$1: in the run file" "$(jq -r --arg s "$s" '[.decisions[] | select(.slug == $s) | "\(.d) \(.option)"] | join(", ")' "$J" 2>&1)" 'D-1 A'
  eq "$1: recorded as agreed" "$(rec .state "$s")" agreed
  out=$(ks decision show "$s" D-1); has "$1: in the log" '^\*\*Status:\*\* decided-by-hawthorne'
}
nojudge() {  # nojudge <label>: decided at once, as with no key
  code "$1: exit 0" 0
  eq "$1: the output of a kit with no key" "$out" "$RECORDED"
  eq "$1: decided, with no judge in the run file" "$(jq -c '[(.decisions | length), has("judge")]' "$J" 2>&1)" '[1,false]'
}

# ---- A call inside another ---------------------------------------------------------------------------------------------
hook() {  # hook <shell line>...: what runs, once, just before the next decide first uses head or rm on the answer file
  HK="$C/hook"; mkdir "$HK" || exit 2
  printf '%s\n' "$@" > "$HK/go"
}
inner() {  # inner <name> [<slug>]: the line of a whole decide in a hook; its output and exit go to $HK/<name>.*
  printf '(cd %q && env KIT_ADAPTER=%q HAWTHORNE_NOW=%q %q decide %q --brief-file %q --answer-file %q --risk low --task T1) > "$HOOK/%s.out" 2>&1; echo $? > "$HOOK/%s.rc"' \
    "$P" "$A" "$NOW" "$HW" "${2:-$S1}" "$B" "$AN" "$1" "$1"
}
went() {  # went <label> [<name> <exit>]...: the hook ran, and its calls ended so
  local L=$1 o=$out; shift
  out=$(cat "$HK/log" 2>&1); yes_ "fixture $L: the other call came between" test -f "$HK/went"
  while (( $# )); do
    out=$(cat "$HK/$1.out" 2>&1); eq "$L: the call between ($1) exits $2" "$(cat "$HK/$1.rc" 2>&1)" "$2"; shift 2
  done
  out=$o; HK=""
}

# =======================================================================================================================
# The cases
# =======================================================================================================================
c_nolib() {  # c_nolib <core>
  local L="nolib ($M, judge.sh $1)"
  HW="$WORK/core-$1/bin/hawthorne"
  fresh; mkbrief; mkanswer; decide
  if [[ "$1" == whole ]]; then asked "$L"; else refused "$L"; fi
  fresh asked; put "$AGREE"; decide
  if [[ "$1" == whole ]]; then decided "$L, after the ask"; else refused "$L, after the ask"; fi
}
c_line() {  # c_line <kit name> yes|no: a line of the adapter; yes when it must change nothing
  local L="adapter ($M, $1)"
  fresh; kit "$1"; mkbrief; mkanswer; decide
  if [[ "$2" == yes ]]; then nojudge "$L"; return 0; fi
  refused "$L"; hasF "$L: names the key" "$KEY"
  fresh asked; kit "$1"; put "$AGREE"; decide
  refused "$L, after the ask"
}
c_nodir() {  # c_nodir locked|nofile|nodir: without its adapter a kit has the default marker, so the checkout gets one too
  local L="adapter ($M, its directory: $1)"
  fresh; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/kit.env"; mkbrief; mkanswer
  cp -R "$WORK/kits/$M-on" "$C/k" || exit 2
  A="$C/k/kit/adapter.conf"
  case "$1" in locked) chmod 000 "$C/k/kit" ;; nofile) rm -f "$A" ;; nodir) rm -rf "$C/k" ;; esac
  decide
  [[ "$1" != locked ]] || chmod 755 "$C/k/kit"
  if [[ "$1" == locked ]]; then refused "$L"; hasF "$L: names the key" "$KEY"; else nojudge "$L"; fi
}
c_health() {  # c_health <kit name>|locked|nodir yes|no: yes when health must say nothing of the key
  local L="health ($M, $1)" d="$WORK/c/$CN.h"
  mkdir "$d"
  case "$1" in
    locked) cp -R "$WORK/kits/$M-on" "$d/k" && chmod 000 "$d/k/kit" || exit 2; A="$d/k/kit/adapter.conf" ;;
    nodir) A="$d/k/kit/adapter.conf" ;;
    *) kit "$1" ;;
  esac
  out=$(cd "$d" && KIT_ADAPTER="$A" timeout 180 "$KI" health --no-verify 2>&1 </dev/null); rc=$?
  [[ "$1" != locked ]] || chmod 755 "$d/k/kit"
  if [[ "$2" == yes ]]; then
    has "$L: health ran" '^(PASS|WARN|FAIL) '
    hasntF "$L: no line names the key" "$KEY"
  else
    code "$L: exit 1" 1
    has "$L: a FAIL names the key" "^FAIL .*$KEY"
  fi
}

c_race_answer() {  # c_race_answer same|other: a call that is refused comes just before this one reads the agreeing answer
  local L="race ($M, a refusal of the $1 decision before the read)"
  fresh asked; mkbrief; mkanswer; put "$AGREE"
  printf '%s\n' "$AGREE" > "$C/agree"; printf '%s\n' "$DISAGREE" > "$C/disagree"
  if [[ "$1" == same ]]; then
    hook "$(printf 'cp %q %q' "$C/disagree" "$JA")" "$(inner first)" "$(printf 'cp %q %q' "$C/agree" "$JA")"
    decide; went "$L" first 3
    refused "$L"
    eq "$L: the record stays refused" "$(rec .state)" refused
    decide; refused "$L, asked again"
  else
    hook "$(inner ask "$S2")" "$(inner first "$S2")"
    decide; went "$L" ask 4 first 3
    decided "$L"
    eq "$L: the other one stays refused" "$(rec .state "$S2")" refused
  fi
}
c_race_ask() {  # c_race_ask refused|asked|other: another first call comes after this one found no record
  local L="race ($M, $1 before the ask)" o
  fresh; mkbrief; mkanswer
  case "$1" in
    refused) hook "$(inner ask)" "$(inner first)"; decide; went "$L" ask 4 first 3 ;;
    asked) hook "$(inner ask)"; decide; went "$L" ask 4 ;;
    other) hook "$(inner ask "$S2")"; decide; went "$L" ask 4; asked "$L"; return 0 ;;
  esac
  # 2 is what an ask that can't be recorded exits today, and 3 a refusal. Either way nothing may be run or recorded.
  o=$out; out="exit $rc"$'\n'"$o"
  yes_ "$L: the late call exits 2 or 3" test "$rc" = 2 -o "$rc" = 3
  out=$o; hasnt "$L: it prints no command to run" '^judge-tool '
  undecided "$L"
  [[ "$1" != refused ]] || eq "$L: the record stays refused" "$(rec .state)" refused
}

c_entry() {  # c_entry context|option|why|unrelated: the log changes just before the answer is read
  local L="entry ($M, $1)" t old='' new=''
  fresh asked; mkbrief; mkanswer; put "$AGREE"
  cp "$LOG" "$C/log.before" || exit 2
  case "$1" in
    context) old='leaves it open' new='settles it' ;;
    option) old='The simple way, one file' new='The simple way, nine files' ;;
    why) old="can't finish without this" new='can finish without this' ;;
    unrelated)
      t=$(<"$B"); printf '%s\n' "${t/Which file layout/Which port}" > "$C/other.md"
      ks decision add "$S1" --file "$C/other.md" --by hawthorne > /dev/null; cp "$LOG" "$C/log.after" ;;
  esac
  if [[ "$1" != unrelated ]]; then t=$(<"$LOG"); printf '%s\n' "${t/"$old"/"$new"}" > "$C/log.after"; fi
  cp "$C/log.before" "$LOG"
  out=$(cat "$C/log.after"); yes_ "fixture $L: the log changes" test -n "$(diff "$C/log.before" "$C/log.after")"
  hook "$(printf 'cp %q %q' "$C/log.after" "$LOG")"
  decide; went "$L"
  if [[ "$1" == unrelated ]]; then decided "$L"; else refused "$L"; fi
}

c_lost() {  # c_lost disagreeing|missing: the first refusal finds a run file it can't write
  local L="lost refusal ($M, $1)"
  fresh asked; mkbrief; mkanswer
  if [[ "$1" == disagreeing ]]; then put "$DISAGREE"; fi
  chmod 555 "$P/.agent/hawthorne"; decide; chmod 755 "$P/.agent/hawthorne"
  refused "$L: the first call"
  eq "fixture $L: the run file never took it" "$(rec .state)" asked
  put "$AGREE"; decide; refused "$L: then an agreeing answer"
  put "$AGREE"; decide; refused "$L: and again"
  decide "$S2"; code "$L: another decision is asked" 4
  printf '%s\n' "$AGREE" > "$JD/$RID-$S2-D-1.json"
  decide "$S2"; decided "$L: and recorded" "$S2"
}

fields() {  # fields <label>: the question, in $out, holds every kept field and the lines under it
  local w
  for w in 'Which file layout should T1 use?' "the task can't finish without this" UNDERWHY 'leaves it open' UNDERCONTEXT \
    'The simple way' UNDEROPTION 'The other way'; do hasF "$1: the question holds '$w'" "$w"; done
}
c_leak() {  # c_leak <label> xrec|xend <the late label>
  local L="leak ($M, $1)"
  fresh; mkbrief "$2=$3 $LEAK, so go with A."$'\n'"  A. $LEAK under it."$'\n'"$LEAK last."; mkanswer; decide
  asked "$L"
  out=$(cat "$JQ" 2>&1); hasntF "$L: none of its lines" "$LEAK"; fields "$L"
  put "$AGREE"; decide; decided "$L: the answer still counts"
}
c_order() {  # c_order usual|late
  local L="leak ($M, options in the $1 place)"
  fresh; mkbrief "order=$1"; mkanswer; decide
  if [[ "$1" == late ]]; then refused "$L"; return 0; fi
  asked "$L"
  out=$(cat "$JQ" 2>&1); fields "$L"
  hasnt "$L: nothing from the Recommendation on" 'Recommendation|What would change it|Timeline impact'
}

CORES=(whole missing empty cut nogate)
(( EUID == 0 )) || CORES+=(unreadable)
for k in "${CORES[@]}"; do mkcore "$k"; done

for m in web workspace; do
  M=$m
  mkkit "$m" on "$KEY=$VALID"
  mkkit "$m" empty "$KEY="
  mkkit "$m" spaced "$KEY = $VALID"
  mkkit "$m" exported "export $KEY=$VALID"
  mkkit "$m" empty-then-spaced "$KEY=" "$KEY = $VALID"
  mkkit "$m" commented "# $KEY = $VALID" "  # $KEY=$VALID"
  mkkit "$m" other-line "SOME_NOTE = not a line the loader knows"
  place "$m"
  # The template most cases start from: one decision, asked.
  cp -R "$WORK/tpl-$m" "$WORK/tpl-$m-asked" || exit 2
  at "$WORK/tpl-$m-asked"; kit on; mkbrief; mkanswer; decide
  asked "fixture ($m): the checkout that has asked"

  for k in "${CORES[@]}"; do par c_nolib "$k"; done

  for k in spaced exported empty-then-spaced; do par c_line "$k" no; par c_health "$k" no; done
  for k in commented other-line; do par c_line "$k" yes; par c_health "$k" yes; done
  par c_health nodir yes
  # A workspace is one only by its adapter, so without it hawthorne finds no repo there and never gets to decide.
  if [[ "$m" == web ]]; then par c_nodir nofile; par c_nodir nodir; fi

  par c_race_answer same
  par c_race_answer other
  for k in refused asked other; do par c_race_ask "$k"; done

  for k in context option why unrelated; do par c_entry "$k"; done

  if (( EUID == 0 )); then
    echo "# skipped as root ($m): an unreadable judge.sh, an adapter's directory that can't be searched, and a refusal that can't be written"
  else
    par c_health locked no
    [[ "$m" != web ]] || par c_nodir locked
    par c_lost disagreeing
    par c_lost missing
  fi

  par c_leak 'a second Context' xrec '**Context:**'
  par c_leak 'a second Why' xrec '**Why it matters now:**'
  par c_leak 'second Options' xrec '**Options:**'
  par c_leak 'a second Context at the end' xend '**Context:**'
  par c_order usual
  par c_order late
done
collect
out=$(cat "$WORK/started" 2>/dev/null); eq "R21: no judge was started" "$out" ''

finish
