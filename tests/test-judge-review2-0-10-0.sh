#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, jq and shell text that must never be expanded
# shellcheck disable=SC2030,SC2031  # each case runs in its own subshell, on purpose; its totals come back in a file
# Two findings of the decision judge's review r2 (core-0-10-0-judge T2: R6, R8, R10), and one rule no test held, on scratch
# checkouts of both mocks, each beside a valid twin:
#   - question (N1): the question file must hold exactly the question for the log's entry as it is, or no answer counts.
#   - link (N4): a refusal that can't be written never removes files through a judge/ folder that is a link.
#   - label: a kept label opens its field once, also before the Recommendation.
# The judge is never started. Synthetic data only.
# Every case has its own copy of a prepared checkout, four at a time. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME
unset AGENT_ISOLATION SPECS_TRACKED USER_LABEL KIT_STATUS_NOW DECISION_JUDGE_CMD
KEY=DECISION_JUDGE_CMD
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
S1=floor-demo
JOBS=4
CLI="clau""de"  # from pieces, so no command line that shows this file holds it
VALID='judge-tool --schema <schema> -o <out> "<prompt>"'
LEAK=ZQLEAK
# What a comparison through the shell could mangle: backslashes, quotes, substitutions, globs, non-ASCII, trailing spaces.
RICH='C:\new\table \\ "double" '\''single'\'' `tick` $HOME $(x) %s & * [a] naïve – 日本   '

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/kits" "$WORK/res" "$WORK/c" || exit 2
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
collect() {
  local n p f
  wait
  for (( n = 1; n <= NJ; n++ )); do
    cat "$WORK/res/$n.out"
    if read -r p f 2>/dev/null < "$WORK/res/$n.sum"; then pass=$((pass + p)) fail=$((fail + f))
    else out=$(tail -n 5 "$WORK/res/$n.out"); bad "case $n ended before its last check"; fi
  done
}

# ---- Kits and checkouts ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <name> <line>: a copy of the mock's kit with this line, and no other, for the key
  local d="$WORK/kits/$1-$2"
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$1/kit" "$d/" || exit 2
  grep -v "^$KEY=" "$CORE/tests/mocks/$1/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  printf '%s\n' "$3" >> "$d/kit/adapter.conf" || exit 2
}
kit() { A="$WORK/kits/$M-$1/kit/adapter.conf"; }  # kit <name>: the adapter in force
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P; both outputs in $out, the exit in $rc
  local -a e=(env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW")
  NOW=$((NOW + 60))
  out=$(cd "$P" && "${e[@]}" timeout 180 "$HW" "$@" 2>&1 </dev/null); rc=$?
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
  NCO=$((NCO + 1))
  cp -R "$WORK/tpl-$M${1:+-$1}" "$WORK/c/$CN.$NCO" || exit 2
  at "$WORK/c/$CN.$NCO"; kit on
}
place() {  # place <mock>: its checkout, the spec approved, and a run over it, in $WORK/tpl-<mock>
  local r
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
  mkdir -p "$SP/$S1"
  printf '# %s\n\nSomething small.\n' "$S1" > "$SP/$S1/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$SP/$S1/plan.md"
  out=$(ks init "$S1" && ks sync "$S1" && ks set "$S1" phase approved); rc=$?
  code "fixture ($M): the spec is approved" 0
  if [[ "$M" == web ]]; then git -C "$P" add -A; git -C "$P" commit -qm specs; fi
  hw preflight "$S1"; code "fixture ($M): preflight passes" 0
  hw init "$S1" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($M): init makes the run" 0
  at "$C"
  if [[ ! -f "$J" ]]; then out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($M): the run file exists"; echo "Bail out! no run"; exit 2; fi
}

# ---- Briefs and answers ------------------------------------------------------------------------------------------------
# mkbrief [rich=<text in the context and an option>] [xctx=<lines between the context and the options>]
#         [xopt=<lines between the options and the recommendation>]
mkbrief() {
  local kv rich='' xctx='' xopt=''
  for kv in "$@"; do
    case "$kv" in
      rich=*) rich=${kv#*=} ;; xctx=*) xctx=${kv#*=} ;; xopt=*) xopt=${kv#*=} ;;
      *) echo "Bail out! mkbrief: $kv"; exit 2 ;;
    esac
  done
  {
    printf '%s\n' '### D-?: Which file layout should T1 use?   [blocks: T1]  [reversible: yes]' \
      "**Why it matters now:** the task can't finish without this." '  UNDERWHY' \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' "  UNDERCONTEXT${rich:+ $rich}"
    [[ -z "$xctx" ]] || printf '%s\n' "$xctx"
    printf '%s\n' '**Options:**' '  A. The simple way, one file.' "     UNDEROPTION${rich:+ $rich}" '  B. The other way, two files.'
    [[ -z "$xopt" ]] || printf '%s\n' "$xopt"
    printf '%s\n' "**Recommendation:** A because it's smaller. Confidence: medium." \
      '  What would change it: a later requirement. If it turns out wrong: a failing test.' '**Timeline impact:** none.'
  } > "$B"
}
mkanswer() { printf 'Option: A\nWhy: the smallest change\nReverse: move the file back\nCost: ten minutes\n' > "$AN"; }
AGREE='{"option": "A", "confidence": "high", "reason": "it is the smaller one"}'
DISAGREE='{"option": "B", "confidence": "high", "reason": "it is the clearer one"}'
put() { mkdir -p "$JD"; printf '%s\n' "$1" > "$JA"; }  # put <answer>: straight into the answer file

# ---- Deciding ----------------------------------------------------------------------------------------------------------
decide() { hw decide "$S1" --brief-file "$B" --answer-file "$AN" --risk low --task T1; }
rec() {  # rec <jq filter>: what it gives for the one record of D-1
  jq -r --arg s "$S1" "[.judge[] | select(.slug == \$s and .d == \"D-1\")] | if length == 1 then .[0] else error(\"\\(length) records\") end | $1" "$J" 2>&1
}
undecided() {  # undecided <label>: nothing decided, in the log or the run file
  local o=$out
  eq "$1: the run file has no decision" "$(jq -c '.decisions' "$J" 2>&1)" '[]'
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
decided() {  # decided <label>: the last decide recorded D-1, with the judge's agreement
  code "$1: exit 0" 0
  eq "$1: in the run file" "$(jq -r '[.decisions[] | "\(.d) \(.option)"] | join(", ")' "$J" 2>&1)" 'D-1 A'
  eq "$1: recorded as agreed" "$(rec .state)" agreed
  out=$(ks decision show "$S1" D-1); has "$1: in the log" '^\*\*Status:\*\* decided-by-hawthorne'
}

# =======================================================================================================================
# The cases
# =======================================================================================================================
c_question() {  # c_question <kind>: the question file as the ask wrote it, or changed in that way
  local L="question ($M, $1)" t
  if [[ "$1" == rich* ]]; then
    fresh; mkbrief "rich=$RICH"; mkanswer; decide; asked "$L: the ask"
    out=$(cat "$JQ" 2>&1); hasF "fixture $L: the question holds the text" "  UNDERCONTEXT $RICH"
  else
    fresh asked; mkbrief; mkanswer
  fi
  cp "$JQ" "$C/q" || exit 2
  t=$(<"$C/q")
  case "$1" in
    'as asked' | 'rich, as asked') ;;
    'an older entry') printf '%s\n' "${t/leaves it open/settles it}" > "$JQ" ;;
    'one byte more') printf '%s.\n' "$t" > "$JQ" ;;
    'one byte more in front') printf ' %s\n' "$t" > "$JQ" ;;
    'a NUL byte more') printf '\0' >> "$JQ" ;;
    'one byte less') printf '%s\n' "${t%?}" > "$JQ" ;;
    'no last newline') printf '%s' "$t" > "$JQ" ;;
    'a newline more') printf '\n' >> "$JQ" ;;
    'empty') : > "$JQ" ;;
    'unreadable') chmod 000 "$JQ" ;;
    'rich, without its trailing spaces') sed 's/ *$//' "$C/q" > "$JQ" ;;
    *) echo "Bail out! c_question: $1"; exit 2 ;;
  esac
  put "$AGREE"
  if [[ "$1" == *'as asked' ]]; then decide; decided "$L"; return 0; fi
  out="the file is as it was"; no_ "fixture $L: the file differs" cmp -s "$C/q" "$JQ"
  decide; refused "$L"
  # Putting the right question back can't lift a refusal.
  rm -f "$JQ"; cp "$C/q" "$JQ" || exit 2
  put "$AGREE"; decide; refused "$L: then with the right question"
}

c_link() {  # c_link <none|asked> <linked|real>: the first refusal finds a run file it can't write
  local L="link ($M, $1 before, a $2 judge folder)" q a
  fresh "${1#none}"; mkbrief; mkanswer
  q="$C/else/${JQ##*/}" a="$C/else/${JA##*/}"
  mkdir "$C/else" || exit 2
  if [[ "$1" == asked ]]; then
    put "$DISAGREE"; cp "$JQ" "$q" && cp "$JA" "$a" || exit 2
  else
    printf 'my own notes\n' > "$q"; printf '{"mine": true}\n' > "$a"
  fi
  cp "$q" "$C/q"; cp "$a" "$C/a"
  if [[ "$2" == linked ]]; then rm -rf "$JD"; ln -s "$C/else" "$JD" || exit 2; fi
  chmod 555 "$P/.agent/hawthorne"; decide; chmod 755 "$P/.agent/hawthorne"
  refused "$L"
  if [[ "$1" == asked ]]; then eq "fixture $L: the run file never took it" "$(rec .state)" asked
  else eq "fixture $L: the run file never took it" "$(jq -c '.judge // []' "$J" 2>&1)" '[]'; fi
  out=$(ls -la "$C/else" "$JD/" 2>&1)
  if [[ "$2" == linked ]]; then
    yes_ "$L: the question's file is still there with its text" cmp -s "$C/q" "$q"
    yes_ "$L: the answer's file is still there with its text" cmp -s "$C/a" "$a"
  else
    no_ "$L: the question is removed" test -e "$JQ"
    no_ "$L: the answer is removed" test -e "$JA"
  fi
}

c_label() {  # c_label <label> xctx|xopt: the label a second time, before the recommendation
  local L="label ($M, a second $1, $2)" w
  fresh; mkbrief "$2=**$1:** $LEAK again."$'\n'"  A. $LEAK under it."$'\n'"$LEAK last."; mkanswer; decide
  asked "$L"
  out=$(cat "$JQ" 2>&1); hasntF "$L: none of its lines" "$LEAK"
  for w in "the task can't finish without this" UNDERWHY 'leaves it open' UNDERCONTEXT 'The simple way' UNDEROPTION 'The other way'; do
    hasF "$L: the question holds '$w'" "$w"
  done
  put "$AGREE"; decide; decided "$L: the answer still counts"
}

for m in web workspace; do
  M=$m
  mkkit "$m" on "$KEY=$VALID"
  mkkit "$m" empty "$KEY="
  place "$m"
  # The template most cases start from: one decision, asked.
  cp -R "$WORK/tpl-$m" "$WORK/tpl-$m-asked" || exit 2
  at "$WORK/tpl-$m-asked"; kit on; mkbrief; mkanswer; decide
  asked "fixture ($m): the checkout that has asked"

  for k in 'as asked' 'an older entry' 'one byte more' 'one byte more in front' 'a NUL byte more' 'one byte less' \
    'no last newline' 'a newline more' 'empty' 'rich, as asked' 'rich, without its trailing spaces'; do par c_question "$k"; done

  if (( EUID == 0 )); then
    echo "# skipped as root ($m): an unreadable question, and a refusal that can't be written"
  else
    par c_question 'unreadable'
    par c_link none linked
    par c_link asked linked
    par c_link asked real
  fi

  par c_label Context xctx
  par c_label Context xopt
  par c_label 'Why it matters now' xctx
  par c_label 'Why it matters now' xopt
  par c_label Options xopt
done
collect
out=$(cat "$WORK/started" 2>/dev/null); eq "R21: no judge was started" "$out" ''

finish
