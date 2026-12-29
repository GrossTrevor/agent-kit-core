#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the backticks are the docs' Markdown, matched as text, never expanded
# DECISION_JUDGE_CMD, the decision judge's adapter key (core-0-10-0-judge T1: R1, R3's health half, R16, R20, R21), on
# scratch copies of both mocks' kits:
#   - kit-info get and --json: empty by default, a set value whole; a repo's config that names the key changes neither.
#   - kit-info health: nothing for an empty or a valid value; a FAIL naming the key for each bad one, with a valid twin
#     one change apart, and when the check itself can't run. Everything else health prints stays as it was.
#   - hawthorne dry-run: a judge a run may never run is a counted REFUSED row with a closing sentence of its own; an
#     allowed or empty one changes no byte.
#   - ADAPTER.md and MIGRATION.md: one row each.
# No judge ever starts: codex and the Claude CLI are stubs first on PATH, checked before anything runs. Synthetic data
# only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME
unset AGENT_ISOLATION SPECS_TRACKED KIT_STATUS_NOW DECISION_JUDGE_CMD
unset SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD
KEY=DECISION_JUDGE_CMD
HW="$CORE/bin/hawthorne" KI="$CORE/bin/kit-info" KST="$CORE/bin/kit-status"
SLUG=judge-demo
CLI="clau""de"  # from pieces, so no command line that shows this file holds it
SESSION='starting another Claude session'

# ---- Stubs first on PATH -----------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub" CALLS="$WORK/calls.log"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/out" "$WORK/kits" || exit 2
: > "$STUB_LOG"; : > "$CALLS"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2  # preflight asks it for its flags and its login
for t in codex judge-tool; do
  printf '%s\n' '#!/usr/bin/env bash' "printf '%s %s\\n' $t \"\$*\" >> \"\$CALLS\"" 'exit 1' > "$WORK/bin/$t" || exit 2
done
for t in semgrep gitleaks bwrap node make; do  # node and make are the mocks' REQUIRED_TOOLS
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$WORK/bin/$t" || exit 2
done
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
for t in codex "$CLI" judge-tool semgrep gitleaks bwrap node make mock-verify ws-verify; do
  chmod +x "$WORK/bin/$t" || exit 2
  if [[ "$(command -v "$t")" != "$WORK/bin/$t" ]]; then echo "Bail out! $t on PATH isn't this test's stub"; exit 2; fi
done
# The sandbox on, one ask and one allow rule, so that the dry run shows every outcome and overlay works.
printf '%s\n' '{"permissions": {"ask": ["Bash(git commit *)"], "allow": ["Bash(kit-status decision list *)"]},' \
  ' "sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
cd "$WORK" || exit 2

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
same() {  # same <label> <got file> <wanted file>
  if cmp -s "$2" "$3"; then ok; else out=$(diff "$3" "$2" | head -n 30); bad "$1"; fi
}
num() { grep -c . <<<"$1"; return 0; }  # the lines in a value, 0 when it is empty

# ---- The scratch kits --------------------------------------------------------------------------------------------------
for m in web workspace; do
  mkdir -p "$WORK/kits/$m" && cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/" || exit 2
  grep -vE "^($KEY|SECOND_OPINION_[A-Z_]+)=" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$WORK/kits/$m.base" || exit 2
done
kit() {  # kit <mock> [<line>...]: the mock's adapter with these lines and no others for the judge and the second opinion; sets A
  A="$WORK/kits/$1/kit/adapter.conf"
  cat "$WORK/kits/$1.base" > "$A" || exit 2
  shift
  (( $# == 0 )) || printf '%s\n' "$@" >> "$A" || exit 2
}
ki() {  # ki <dir> <args...>: the core's kit-info from <dir>, on the adapter $A
  local d=$1; shift
  out=$(cd "$d" && KIT_ADAPTER="$A" "${KI_BIN:-$KI}" "$@" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ kit-info %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}
health() { ki "${1:-$WORK}" health --no-verify; }
others() { grep -vE "$KEY|^[A-Z]+ disk " <<<"$out"; return 0; }  # health's lines about anything but the key; free disk moves

# design.md's example value, and a short one that every bad value is one change away from.
EXAMPLE='codex exec --skip-git-repo-check --sandbox read-only --ephemeral --output-schema <schema> -o <out> "<prompt>"'
VALID='judge-tool --schema <schema> -o <out> "<prompt>"'

quiet() {  # quiet <label>: health, just run, says nothing of the key and all else as before
  local o=$out
  hasntF "health ($1): no line names the key" "$KEY"
  out=$o; out=$(others)
  eq "health ($1): every other line as with no key" "$out" "$V"
}
valid() {  # valid <label> <value> [<adapter line>...]
  local l=$1 v=$2; shift 2
  kit "$m" "$@" "$KEY=$v"; health
  code "health ($m, $l): exits 0" 0
  quiet "$m, $l"
}
refused() {  # refused <label> <value> <text the reason holds> [<adapter line>...]
  local l=$1 v=$2 why=$3 o; shift 3
  kit "$m" "$@" "$KEY=$v"; health; o=$out
  code "health ($m, $l): exits 1" 1
  has "health ($m, $l): a FAIL line names the key and gives a reason" "^FAIL .*$KEY.*[a-z]{2,} .*[a-z]{2,}"
  out=$(grep "^FAIL .*$KEY" <<<"$o")
  [[ -z "$why" ]] || hasF "health ($m, $l): the reason" "$why"
  out=$o; hasnt "health ($m, $l): the key isn't unknown, and doesn't pass" "^(PASS|WARN) .*$KEY"
  out=$o; out=$(others)
  eq "health ($m, $l): every other line as with no key" "$out" "$V"
}

for m in web workspace; do
  # ---- R1: get and --json ----------------------------------------------------------------------------------------------
  kit "$m"
  ki "$WORK" get "$KEY"; code "get ($m, not set): exits 0" 0; eq "get ($m, not set): empty" "$out" ''
  ki "$WORK" --json; out=$(jq -c --arg k "$KEY" '[.keys | has($k), .[$k]]' <<<"$out" 2>&1)
  eq "--json ($m, not set): the key is there, an empty string" "$out" '[true,""]'
  kit "$m" "$KEY=$EXAMPLE"
  ki "$WORK" get "$KEY"; code "get ($m, set): exits 0" 0; eq "get ($m, set): the whole value, its quotes too" "$out" "$EXAMPLE"
  ki "$WORK" --json; out=$(jq -r --arg k "$KEY" '.keys[$k]' <<<"$out" 2>&1)
  eq "--json ($m, set): the whole value" "$out" "$EXAMPLE"

  # A repo's config that names the key: neither the value nor health follows it.
  C="$WORK/conf-$m"; new_git "$C" trunk
  if [[ "$m" == web ]]; then f="$C/.kit/mock.conf"; else f="$C/.wskit/kit.conf"; fi
  mkdir -p "${f%/*}" || exit 2
  for v in '' "$VALID"; do
    kit "$m" "$KEY=$v"; l=${v:+set}; l=${l:-empty}
    printf 'BASE_BRANCH=trunk\n' > "$f"
    health "$C"; out=$(grep -v '^[A-Z]* disk ' <<<"$out"); before="$rc $out"
    printf '%s=%s -p "<prompt>"\n' "$KEY" "$CLI" >> "$f"
    ki "$C" get "$KEY"; eq "get ($m, the adapter's $l, a repo's config names another): the adapter's" "$out" "$v"
    ki "$C" --json; out=$(jq -r --arg k "$KEY" '.keys[$k]' <<<"$out" 2>&1)
    eq "--json ($m, the adapter's $l, a repo's config names another): the adapter's" "$out" "$v"
    health "$C"; out=$(grep -v '^[A-Z]* disk ' <<<"$out")
    eq "health ($m, the adapter's $l, a repo's config names a forbidden one): as without it" "$rc $out" "$before"
  done

  # ---- R3: health ------------------------------------------------------------------------------------------------------
  kit "$m"; health; code "health ($m, not set): exits 0" 0
  V=$(others)
  quiet "$m, not set"
  valid 'empty' ''
  valid "design.md's example" "$EXAMPLE"
  valid 'the short twin' "$VALID"

  refused 'no <prompt>' 'judge-tool --schema <schema> -o <out>' '<prompt>'
  refused 'no <schema>' 'judge-tool -o <out> "<prompt>"' '<schema>'
  refused 'no <out>' 'judge-tool --schema <schema> "<prompt>"' '<out>'

  refused '<repo>' "$VALID <repo>" ''
  valid 'repo, no brackets' "$VALID repo"
  # Beside all three real ones, so only the check on what is left over can see them.
  refused '<Out>' "$VALID <Out>" ''
  valid 'Out, no brackets' "$VALID Out"
  refused '<out_file>' "$VALID <out_file>" ''
  valid 'out_file, no brackets' "$VALID out_file"
  refused '<Out> in the place of <out>' 'judge-tool --schema <schema> -o <Out> "<prompt>"' ''

  refused 'a redirect out' "$VALID > log" ''
  refused 'a redirect in' "$VALID < log" ''
  refused 'a redirect of stderr' "$VALID 2>/dev/null" ''
  valid 'the word, no redirect' "$VALID log"

  refused 'starts a session' "$CLI -p --schema <schema> -o <out> \"<prompt>\"" "$SESSION"
  valid 'another tool with -p' 'judge-tool -p --schema <schema> -o <out> "<prompt>"'
  refused 'pushes' 'git push --schema <schema> -o <out> "<prompt>"' 'push'
  valid 'git log' 'git log --schema <schema> -o <out> "<prompt>"'

  # What a run may never do is asked of the filled command. The first pattern matches only once no placeholder is left,
  # whatever health fills in; the second only while <schema> is still there.
  refused "the kit forbids the filled command" "$VALID" 'judging the filled way' \
    'OVERLAY_FORBIDDEN=judging the filled way|re:^judge-tool [^<]*$'
  valid 'the kit forbids only the unfilled text' "$VALID" 'OVERLAY_FORBIDDEN=judging the raw way|re:judge-tool --schema <schema>'

  refused 'refers to itself' "$VALID {{$KEY}}" ''
  refused 'names a key that is not there' "$VALID {{NO_SUCH_KEY}}" ''
  valid 'names another key' "$VALID {{KIT_NAME}}"

  # An adapter that exists but can't be read isn't "no judge".
  kit "$m" "$KEY=$VALID"
  chmod 000 "$A" || exit 2
  if [[ -r "$A" ]]; then
    echo "# SKIP health ($m, an unreadable adapter): this user reads a file of mode 000 (root)"
  else
    health  # its exit proves nothing here: without the adapter other checks fail too
    has "health ($m, an unreadable adapter): a FAIL line names the key" "^FAIL .*$KEY"
  fi
  chmod 644 "$A" || exit 2
  health; code "health ($m, the adapter readable again): exits 0" 0; quiet "$m, the adapter readable again"

  # A check that can't run is a FAIL, never silence. In copies of the core, each with one library gone or empty.
  for x in whole no-judge empty-judge broken-judge no-policy; do
    S="$WORK/core-$m-$x"; mkdir -p "$S" || exit 2
    for d in bin lib hooks templates rules agents skills VERSION; do
      [[ ! -e "$CORE/$d" ]] || cp -R "$CORE/$d" "$S/" || exit 2
    done
    case "$x" in
      no-judge) rm -f "$S/lib/hawthorne/judge.sh" ;;
      empty-judge) : > "$S/lib/hawthorne/judge.sh" ;;
      broken-judge) printf 'if then (\n' > "$S/lib/hawthorne/judge.sh" ;;
      no-policy) rm -f "$S/lib/hawthorne/policy.sh" ;;
    esac
    kit "$m" "$KEY=$VALID"
    KI_BIN="$S/bin/kit-info" health
    if [[ "$x" == whole ]]; then
      code "health ($m, a whole copy of the core): exits 0" 0
      hasntF "health ($m, a whole copy of the core): no line names the key" "$KEY"
    else
      code "health ($m, the check can't run: $x): exits 1" 1
      has "health ($m, the check can't run: $x): a FAIL line names the key" "^FAIL .*$KEY"
    fi
    rm -rf "$S"
  done
done

# ---- R16: the dry run --------------------------------------------------------------------------------------------------
NOW=1893456000
hwr() {  # hwr <args...>: the core's hawthorne from $P, on the adapter $A
  NOW=$((NOW + 60))
  out=$(cd "$P" && KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}
dry() {  # dry <tag> [<adapter line>...]: a dry run at a fixed clock; $WORK/out/<mock>-<tag>.out, .err, .tsv and .rc
  local t="$WORK/out/$m-$1" r; shift
  kit "$m" "$@"
  rm -f "$P/.agent/hawthorne/dry-run.tsv"
  (cd "$P" && KIT_ADAPTER="$A" HAWTHORNE_NOW=1893500000 "$HW" dry-run > "$t.out" 2> "$t.err" </dev/null); r=$?
  printf '%s\n' "$r" > "$t.rc"
  if [[ -f "$P/.agent/hawthorne/dry-run.tsv" ]]; then cp "$P/.agent/hawthorne/dry-run.tsv" "$t.tsv"; else echo missing > "$t.tsv"; fi
  if (( SHOW )); then printf '\n$ hawthorne dry-run (%s)\n' "$t"; cat "$t.out" "$t.err"; echo "exit $r"; fi
  eq "dry run (${t##*/}): exits 0" "$r" 0
}
place() {  # a scratch checkout of the mock $m with an approved two-task spec and a run; sets P
  local d r v
  if [[ "$m" == web ]]; then
    P="$WORK/dry-web/webapp"; v='mock-verify fast'; d="$P/docs/specs/$SLUG"
    new_git "$P" trunk; mkdir -p "$P/.kit" "$d" || exit 2
    CONF="$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    P="$WORK/dry-workspace/root"; v='ws-verify quick'; d="$P/specs/$SLUG"
    mkdir -p "$P/.wskit" "$d" || exit 2
    CONF="$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo"; exit 2; fi
  fi
  printf 'BASE_BRANCH=trunk\n' > "$CONF"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$d/requirements.md"
  printf '%s\n' '# Plan' '' '## Tasks' '### T1' '- `goal`: succeeds normally' "- \`verify\`: \`$v\`" '' \
    '### T2' '- `goal`: succeeds normally' "- \`verify\`: \`$v\`" '' '## Task index' \
    '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | succeeds normally |' '| T2 | S | T1 | - | succeeds normally |' > "$d/plan.md"
  out=$(cd "$P" && export KIT_ADAPTER="$A" && "$KST" init "$SLUG" 2>&1 && "$KST" sync "$SLUG" 2>&1 \
    && "$KST" set "$SLUG" phase approved 2>&1); rc=$?
  code "fixture ($m): the spec is approved" 0
  if [[ "$m" == web ]]; then git -C "$P" add -A && git -C "$P" commit -qm "spec $SLUG" || exit 2; fi
  hwr preflight "$SLUG"; code "fixture ($m): preflight passes" 0
  hwr init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($m): init makes the run" 0
}
n_refused() { sed -nE 's/.*refused or denied: ([0-9]+).*/\1/p' "$WORK/out/$m-$1.out"; }
judge_rows() { grep -F "$KEY" "$WORK/out/$m-$1.out"; return 0; }
judge_tsv() { awk -F'\t' -v k="$KEY" 'index($0, k)' "$WORK/out/$m-$1.tsv"; }
added() {  # added <tag> <control tag>: lines of the first dry run that the second lacks, without rows and the count's line
  grep -vxF -f "$WORK/out/$m-$2.out" "$WORK/out/$m-$1.out" | grep -vE " REFUSED |refused or denied: |^A task that needs a refused"
  return 0
}
unchanged() {  # unchanged <tag> <control tag> <label>
  local x
  for x in out err tsv rc; do same "dry run ($m, $3): $x as with no judge" "$WORK/out/$m-$1.$x" "$WORK/out/$m-$2.$x"; done
}
row() {  # row <tag> <why>: exactly one REFUSED row for the judge, in the table and in the tsv
  local r; r=$(judge_rows "$1"); out=$r
  eq "dry run ($m, $1): one line names the key" "$(num "$r")" 1
  out=$r; has "dry run ($m, $1): it is a REFUSED row with the reason, and names the decision judge" " REFUSED .*$2.*the decision judge.*$KEY"
  out=$r; hasnt "dry run ($m, $1): the placeholders are filled in" '<(prompt|schema|out)>'
  out=$(awk -v k="$KEY" 'NR == 1 { next } /^$/ { exit } index($0, k) { n++ } END { print n + 0 }' "$WORK/out/$m-$1.out")
  eq "dry run ($m, $1): it is in the table, before the blank line" "$out" 1
  r=$(judge_tsv "$1"); out=$r
  eq "dry run ($m, $1): one tsv row names the key" "$(num "$r")" 1
  out=$(cut -f2-4 <<<"$r"); has "dry run ($m, $1): the tsv row is refused, with the reason and the key" "^refused"$'\t'".*$2.*"$'\t'"$KEY\$"
}

SO_CMD="SECOND_OPINION_CMD=codex review --base <base>"
SO_ASK='SECOND_OPINION_ASK_CMD=codex exec --skip-git-repo-check "<prompt>"'
SO_BAD="SECOND_OPINION_ASK_CMD=$CLI -p \"<prompt>\""
JUDGE_BAD="$KEY=$CLI -p --schema <schema> -o <out> \"<prompt>\""
REVIEWER='The reviewer writes "Sibyl second opinion: NOT RUN" for a refused second opinion.'
for m in web workspace; do
  SO=('SECOND_OPINION_NAME=Sibyl' "$SO_CMD")
  kit "$m" "${SO[@]}" "$SO_ASK"
  place
  : > "$CALLS"; : > "$STUB_LOG"
  dry none "${SO[@]}" "$SO_ASK"
  dry empty "${SO[@]}" "$SO_ASK" "$KEY="
  dry example "${SO[@]}" "$SO_ASK" "$KEY=$EXAMPLE"
  dry twin "${SO[@]}" "$SO_ASK" "$KEY=judge-tool -p --schema <schema> -o <out> \"<prompt>\""
  dry lacks "${SO[@]}" "$SO_ASK" "$KEY=judge-tool \"<prompt>\""
  dry judge "${SO[@]}" "$SO_ASK" "$JUDGE_BAD"
  dry reviewer "${SO[@]}" "$SO_BAD"
  dry reviewer-ok "${SO[@]}" "$SO_BAD" "$KEY=$EXAMPLE"
  dry both "${SO[@]}" "$SO_BAD" "$JUDGE_BAD"

  out=$(cat "$WORK/out/$m-none.out"); has "fixture ($m): the dry run has its table and its count" 'refused or denied: [0-9]+'
  hasntF "fixture ($m): nothing about a refused second opinion in the control" 'NOT RUN'
  unchanged empty none 'an empty key'
  unchanged example none "design.md's example"
  unchanged twin none 'another tool with -p'
  unchanged lacks none "a missing placeholder is health's to report"

  # Only the judge refused.
  row judge "$SESSION"
  eq "dry run ($m, judge): refused or denied counts it" "$(n_refused judge)" "$(( $(n_refused none) + 1 ))"
  out=$(cat "$WORK/out/$m-judge.out"); hasntF "dry run ($m, judge): not the reviewer's sentence" 'second opinion: NOT RUN'
  closing=$(added judge none); out=$closing
  eq "dry run ($m, judge): one closing sentence is added" "$(num "$closing")" 1
  out=$closing; has "dry run ($m, judge): it is about the judge" '[Jj]udge'
  out=$(awk -v s="$closing" 's != "" && /refused or denied: / { sum = NR } s != "" && $0 == s { at = NR }
    END { print (sum && at > sum) ? "after" : "elsewhere" }' "$WORK/out/$m-judge.out")
  eq "dry run ($m, judge): it comes after the summary line" "$out" after
  same "dry run ($m, judge): stderr as with no judge" "$WORK/out/$m-judge.err" "$WORK/out/$m-none.err"
  grep -vF "$KEY" "$WORK/out/$m-judge.tsv" > "$WORK/out/$m-judge.rest"
  same "dry run ($m, judge): the tsv's other rows as with no judge" "$WORK/out/$m-judge.rest" "$WORK/out/$m-none.tsv"

  # Only the reviewer's second opinion refused: today's text, and an allowed judge adds nothing.
  eq "dry run ($m, reviewer): its closing sentence, once, and no other" "$(added reviewer none)" "$REVIEWER"
  out=$(grep -cF "(the reviewer's second opinion, SECOND_OPINION_ASK_CMD)" "$WORK/out/$m-reviewer.out")
  eq "dry run ($m, reviewer): its row keeps its tail" "$out" 1
  unchanged reviewer-ok reviewer 'the second opinion refused, the judge allowed'

  # Both.
  row both "$SESSION"
  eq "dry run ($m, both): refused or denied counts both" "$(n_refused both)" "$(( $(n_refused none) + 2 ))"
  out=$(added both none); hasF "dry run ($m, both): the reviewer's sentence" "$REVIEWER"
  out=$(added both reviewer)
  eq "dry run ($m, both): and the judge's own, the same as when it is alone" "$out" "${closing:-no closing sentence for the judge}"

  # The check reads the filled command.
  dry filled "${SO[@]}" "$SO_ASK" "$KEY=$VALID" 'OVERLAY_FORBIDDEN=judging the filled way|re:^judge-tool [^<]*$'
  row filled 'judging the filled way'
  dry raw "${SO[@]}" "$SO_ASK" "$KEY=$VALID" 'OVERLAY_FORBIDDEN=judging the raw way|re:judge-tool --schema <schema>'
  unchanged raw none 'only the unfilled text is forbidden'

  # No rule is added for a judge, refused or allowed.
  for x in none example judge; do
    if [[ "$x" == none ]]; then dry "ov-$x" "${SO[@]}" "$SO_ASK"
    elif [[ "$x" == example ]]; then dry "ov-$x" "${SO[@]}" "$SO_ASK" "$KEY=$EXAMPLE"
    else dry "ov-$x" "${SO[@]}" "$SO_ASK" "$JUDGE_BAD"; fi
    hwr overlay; code "overlay ($m, $x): written" 0
    jq -S . "$P/.agent/hawthorne/settings.json" > "$WORK/out/$m-$x.overlay" 2>&1
  done
  same "overlay ($m): the same with an allowed judge" "$WORK/out/$m-example.overlay" "$WORK/out/$m-none.overlay"
  same "overlay ($m): the same with a refused judge" "$WORK/out/$m-judge.overlay" "$WORK/out/$m-none.overlay"

  # A repo's config can't set a judge.
  printf '%s\n' "$JUDGE_BAD" >> "$CONF"
  dry conf "${SO[@]}" "$SO_ASK"
  unchanged conf none "a repo's config names a forbidden judge"

  out=$(cat "$CALLS" "$STUB_LOG"); eq "R21 ($m): nothing ran a judge, a second opinion or the CLI" "$out" ''
done

# ---- R20: the docs and the mock ----------------------------------------------------------------------------------------
section() { awk -v h="$2" '/^##/ { on = (index($0, h) > 0) } on' "$1"; }  # section <file> <heading's text>
out=$(grep "^| \`$KEY\`" "$CORE/ADAPTER.md")
eq "ADAPTER.md: one row for the key" "$(num "$out")" 1
out=$(section "$CORE/ADAPTER.md" "A run's overlay" | grep "^| \`$KEY\`")
eq "ADAPTER.md: it is in the table under A run's overlay" "$(num "$out")" 1
row=$out
for p in '<prompt>' '<schema>' '<out>'; do out=$row; hasF "ADAPTER.md: the row names $p" "$p"; done
out=$row; has "ADAPTER.md: the row says to write <prompt> in double quotes" '"<prompt>"|double quote'
out=$(grep "^| \`$KEY\`" "$CORE/MIGRATION.md")
eq "MIGRATION.md: one row for the key" "$(num "$out")" 1
out=$(section "$CORE/MIGRATION.md" 'New adapter keys' | grep "^| \`$KEY\` (0\.10\.0) |")
eq "MIGRATION.md: it is under New adapter keys, marked (0.10.0)" "$(num "$out")" 1
out=$(grep "^$KEY=" "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock sets the key, empty" "$out" "$KEY="

finish
