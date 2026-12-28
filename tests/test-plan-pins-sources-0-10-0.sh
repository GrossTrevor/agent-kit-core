#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold Markdown backticks and file names with a $ in them
# core-0-10-0-briefs T2 (B-273; R11 to R15): a task that owns a file whose sum a locked file holds, when no row of
# plan.md pins it, in `hawthorne questions` and `kit-status --check`.
# - R11: a section line and a note for each pair of source and locked file, for unfinished tasks only. A row for another
#   task doesn't pin.
# - R12: what a sum line names, and what a `sum lines:` row pins, is the test guard's reading: both get the same lines.
# - R13: the exit codes stay, and a listing that fails says that the check didn't run.
# - R14: in a workspace, the repo that the owned path is in.
# Green before the change, pinned: with everything pinned, or no path owned, both outputs are 0.9.1's, written out here in
# full, and kit-status doesn't load the guard's libraries for a plan with no owned path.
# Not pinned, on purpose: where the new section stands, how its lines are punctuated, and the words around "didn't run";
# what else is flagged when only some of the locked files can be read; a source pinned to its task by a whole-file row
# beside another task's `sum lines:` row that lists it; an owned path that isn't on the base; braces, `...` and
# directories in `owns`; a table that init would refuse.
# Both mock kits. Git's dates and KIT_STATUS_NOW are fixed. Synthetic data only; none of this repo's git history; no
# timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME BASH_ENV CLAUDE_PROJECT_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE VENDORED_PATHS
unset AGENT_ISOLATION AGENT_IMPLEMENTER SPECS_TRACKED BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_NAME USER_LABEL
unset CHECK_WORKSPACE_REPOS MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG REPO_DECISIONS_FILE FORECAST_WORKDAYS
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-01-01T00:00:00Z
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" HOOK="$CORE/hooks/kit-guard-tests.sh"
SLUG=source-demo REASON='a synthetic vendor reply'
HEAD_NEW='tasks that own a file whose sum a locked file holds, not pinned'
UNRUN_RE='([Dd]idn.{1,3}t|[Dd]id not) run'
bail() { echo "Bail out! $*"; exit 2; }

# ---- Helpers ---------------------------------------------------------------------------------------------------------
eval "lib_$(declare -f eq)"
eq() { local keep=$out; lib_eq "$@"; out=$keep; }  # lib.sh's leaves the failure's text in $out, where later checks read
day() { export GIT_COMMITTER_DATE="@$((1767225600 + $1 * 86400)) +0000" GIT_AUTHOR_DATE="@$((1767225600 + $1 * 86400)) +0000"; }
g() { git -C "$1" "${@:2}" >/dev/null 2>&1 || bail "git ${*:2} in $1"; }
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-$1}" > "$1" || bail "can't write $1"; }  # put <file> [<text>]
ks() { (cd "$P" && "$KST" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
FROM="" ENVS=()  # FROM: a directory under $P to run in; ENVS: more environment for the command
cmd() {
  out=$(cd "$P/$FROM" && env ${ENVS[@]+"${ENVS[@]}"} "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s  (in %s)\n%s\nexit %s\n' "$*" "$P/$FROM" "$out" "$rc"; fi
}
questions() { cmd "$HW" questions "$SLUG"; }
check() { cmd "$KST" --check "$SLUG"; }

# holds <line> <text>: the line has the text as a word of its own, not as part of a longer path.
holds() { local l=" $1 "; [[ "$l" == *[\ :,\;\(\`\'\"]"$2"[\ :,\;\)\`\'\"]* ]]; }
# listed <label> <triples>: the section in $out has exactly one line for each task<TAB>source<TAB>locked file.
listed() {
  local want got w l t s f n why=""
  want=$(sort <<<"$2")
  got=$(awk -v h="### $SLUG: $HEAD_NEW" '$0 == h { on = 1; next } on && (/^$/ || /^### /) { exit } on' <<<"$out")
  [[ "$(grep -c . <<<"$got")" == "$(grep -c . <<<"$want")" ]] || why="$(grep -c . <<<"$got") lines, wanted $(grep -c . <<<"$want")"
  while IFS=$'\t' read -r t s f; do
    [[ -n "$t" ]] || continue
    n=0
    while IFS= read -r l; do if holds "$l" "$t" && holds "$l" "$s" && holds "$l" "$f"; then n=$((n + 1)); fi; done <<<"$got"
    [[ "$n" == 1 ]] || why+="; $n lines for $t, $s, $f"
  done <<<"$want"
  if [[ -z "$why" ]]; then ok; else w=$out; out="section:"$'\n'"$got"; bad "$1: ${why:0:200}"; out=$w; fi
}
noted() {  # noted <label> <triples>: --check's notes are exactly these
  local want
  want=$(while IFS=$'\t' read -r t s f; do [[ -z "$t" ]] || printf "note      %s: %s owns %s, whose sum in %s plan.md doesn't pin\n" "$SLUG" "$t" "$s" "$f"; done <<<"$2")
  eq "$1" "$(grep -F -- ', whose sum in ' <<<"$out" | sort)" "$(sort <<<"$want")"
}
q_rest() {  # q_rest <questions' output>: it without the new section, the one that says the check didn't run, and the count
  awk -v RS= -v h="### $SLUG: $HEAD_NEW" -v u="$UNRUN_RE" '{ l = $0; sub(/\n.*/, "", l) }
    l == h || $0 ~ u || /^questions: / { next } { printf "%s\n\n", $0 }' <<<"$1"
}
c_rest() { grep -vE -- ", whose sum in |$UNRUN_RE|^CHECK: " <<<"$out"; }
both() {  # both <label> <triples>: questions and --check name these and nothing else, and exit 0
  questions; code "$1: questions exits 0" 0; listed "$1: questions" "$2"
  check; code "$1: --check exits 0" 0; noted "$1: --check" "$2"
}

# ---- The files on the base -------------------------------------------------------------------------------------------
sum() { local s; printf -v s '%064d' 0; printf '%s' "${s//0/$1}"; }  # sum <hex digit>: 64 of them
OPEN=tests/fixtures/sums.sha256 LIST=tests/fixtures/list.sha256 PLAIN=locks/plain.sha256
SOURCES=(agents/reviewer.md rules/decide.md agents/late.md 'agents/a+b(1)&$x\1.md' 'agents/with space.md')
OTHERS=(agents/planner.md xagents/reviewer.md reviewer.md/more agents/reviewerXmd agents/early.md 'agents/aab1&$x\1.md' agents/Reviewer.md)
joined() { local s=""; printf -v s '%s, ' "$@"; printf '%s' "${s%, }"; }
ROW_ALL="sum lines: $(joined "${SOURCES[@]}")"

# The near misses of test-pinned-bounded-0-9-0.sh. One file a line, so that a verdict is about that line alone:
# near <what> <which of SOURCES the guard lets it change for, or -> <which of OTHERS, or -> <the text> [<the row, if not
# ROW_ALL>].
N_WHAT=() N_SRC=() N_OTHER=() N_TEXT=() N_ROW=()
near() { N_WHAT+=("$1"); N_SRC+=("$2"); N_OTHER+=("$3"); N_TEXT+=("$4"); N_ROW+=("${5:-$ROW_ALL}"); }
A=$(sum a) R1=agents/reviewer.md
near "a comment that names a source" - - "# $R1 has a line"$'\n'
near "a source's line" "$R1" - "$A  web/$R1"$'\n'
near "another source's line, the other mock's" rules/decide.md - "$A  workspace/rules/decide.md"$'\n'
near "a source the row doesn't list" - agents/planner.md "$A  web/agents/planner.md"$'\n'
near "a name that is the source itself" "$R1" - "$A  $R1"$'\n'
near "no / before the source" - xagents/reviewer.md "$A  web/xagents/reviewer.md"$'\n'
near "a longer name" - reviewer.md/more "$A  web/$R1/more"$'\n'
near "a . is not any character" - agents/reviewerXmd "$A  web/agents/reviewerXmd"$'\n'
near "no / before the source, at the start" - xagents/reviewer.md "$A  xagents/reviewer.md"$'\n'
near "63 digits" - - "${A:1}  web/$R1"$'\n'
near "a source the row doesn't list, beside one that it does" - agents/early.md "$A  web/agents/early.md"$'\n'
near "a source later in the list" agents/late.md - "$A  web/agents/late.md"$'\n'
near "a source with + ( ) & \$ and a backslash" 'agents/a+b(1)&$x\1.md' - "$A  web/agents/a+b(1)&\$x\\1.md"$'\n'
near "what that one matches as a pattern" - 'agents/aab1&$x\1.md' "$A  web/agents/aab1&\$x\\1.md"$'\n'
near "a source with a space" 'agents/with space.md' - "$A  web/agents/with space.md"$'\n'
near "one space and a *" - - "$A *web/$R1"$'\n'
near "another letter case" - agents/Reviewer.md "$A  web/agents/Reviewer.md"$'\n'
near "a name that holds a *" - - "$A  web/agents/any*.md"$'\n'
near "three spaces" "$R1" - "$A   web/$R1"$'\n'
near "a tab" - - "$A"$'\t'"web/$R1"$'\n'
near "65 digits" - - "a$A  web/$R1"$'\n'
near "capital digits" - - "$(sum A)  web/$R1"$'\n'
near "a space after the name" - - "$A  web/$R1 "$'\n'
near "a carriage return after the name" - - "$A  web/$R1"$'\r\n'
near "no final newline" "$R1" - "$A  web/$R1"
near "a space before the sum" - - " $A  web/$R1"$'\n'
near "a row that lists the last part of the name" "$R1" - "$A  web/$R1"$'\n' 'sum lines: reviewer.md, web/agents/planner.md'
near "a row that lists another name" "$R1" "$R1" "$A  web/$R1"$'\n' 'sum lines: web/agents/planner.md'
near "a row that lists the other mock's name only" "$R1" "$R1" "$A  web/$R1"$'\n' "sum lines: workspace/$R1"
near "a row that lists the whole name" "$R1" - "$A  web/$R1"$'\n' "sum lines: web/$R1"
nf() { printf 'tests/fixtures/near-%02d.sha256' "$1"; }

tf() { if [[ "$M" == web ]]; then echo unit/sums.mockspec; else echo web/checks/sums.t; fi; }  # the kit's own test glob matches it
pairs_for() { local n; for n in "$@"; do printf '%s  web/%s\n%s  workspace/%s\n' "$(sum 1)" "$n" "$(sum 2)" "$n"; done; }
base_files() {  # base_files <repo>
  local n i
  day 0
  for n in api guide listed unlisted other free "with space" remote; do put "$1/docs/$n.md"; done
  for n in one two three; do put "$1/skills/$n/SKILL.md"; done
  for n in "${SOURCES[@]}" "${OTHERS[@]}"; do put "$1/$n"; done
  put "$1/lib/app.sh"
  # ghost isn't on the base, decoy is only on disk, and the glob `skills/*/SKILL.md` must not find three in xskills/three.
  put "$1/$OPEN" "# docs/free.md and lib/app.sh have no line here"$'\n'"$(pairs_for docs/api.md docs/guide.md 'docs/with space.md' \
    docs/remote.md skills/one/SKILL.md skills/two/SKILL.md skills/ghost/SKILL.md skills/decoy/SKILL.md xskills/three/SKILL.md)"
  put "$1/$(tf)" "$(sum 3)  docs/api.md"
  put "$1/$LIST" "$(pairs_for docs/api.md docs/listed.md docs/unlisted.md docs/other.md)"
  put "$1/$PLAIN" "$(pairs_for docs/free.md)"
  for i in "${!N_TEXT[@]}"; do printf '%s' "${N_TEXT[i]}" > "$1/$(nf "$((i + 1))")" || bail "can't write near miss $i"; done
  g "$1" add -- docs skills rules agents xagents reviewer.md lib tests locks "$(dirname "$(tf)")"; g "$1" commit -q -m "the base's files"
  # What is only on disk counts for nothing, and what the base holds still counts when the disk has lost it.
  put "$1/skills/decoy/SKILL.md"; put "$1/tests/fixtures/new.sha256" "$(pairs_for lib/app.sh)"; put "$1/$(tf)" "# emptied"
}

# ---- The plans -------------------------------------------------------------------------------------------------------
# T1 is done, T6 ticked and T5 blocked. $PRE stands in front of the first repo's paths, $PREB the second's.
row() { printf '| `%s` | %s | %s |\n' "$1" "$2" "${3-a synthetic change}"; }
SOME() {
  row "$PRE$OPEN" T3
  row "$PRE$LIST" T4 'sum lines: docs/listed.md'; row "$PRE$LIST" T5; row "$PRE$LIST" T7 'sum lines: docs/api.md'
}
flagged() {  # what SOME leaves
  printf '%s\t%s\t%s\n' T2 "${PRE}docs/api.md" "$PRE$OPEN" T2 "${PRE}docs/api.md" "$PRE$(tf)" T2 "${PRE}docs/api.md" "$PRE$LIST" \
    T4 "${PRE}docs/unlisted.md" "$PRE$LIST" T5 "${PRE}docs/other.md" "$PRE$LIST" T7 "${PRE}docs/with space.md" "$PRE$OPEN" \
    T7 "${PRE}skills/one/SKILL.md" "$PRE$OPEN" T7 "${PRE}skills/two/SKILL.md" "$PRE$OPEN" T8 "${PREB}docs/remote.md" "$PREB$OPEN"
}
ALL() {
  local t; for t in T2 T3 T7; do row "$PRE$OPEN" "$t"; done
  row "$PREB$OPEN" T8; row "$PRE$(tf)" T2
  row "$PRE$LIST" T2 'sum lines: docs/api.md'; row "$PRE$LIST" T4 'sum lines: docs/listed.md, docs/unlisted.md'
  row "$PRE$LIST" T5 'sum lines: web/docs/other.md, workspace/docs/other.md'
}
NEAR() { local i; for i in "${!N_ROW[@]}"; do row "$PRE$(nf "$((i + 1))")" T3 "${N_ROW[i]}"; done; }
NONE() { :; }
ticks() { local s="" p; for p in "$@"; do s+="\`$PRE$p\`, "; done; printf '%s' "${s%, }"; }
plan() {  # plan <docs|near|none: what the tasks own> <the rows' function>
  local t; local -A owns=()
  case "$1" in
    docs) owns=([T1]=$(ticks docs/api.md) [T2]=$(ticks docs/api.md lib/app.sh docs/free.md) [T3]=$(ticks docs/guide.md)
        [T4]=$(ticks docs/listed.md docs/unlisted.md) [T5]=$(ticks docs/other.md) [T6]=$(ticks docs/api.md)
        [T7]=$(ticks 'docs/with space.md' 'skills/*/SKILL.md' skills/one/SKILL.md) [T8]="\`${PREB}docs/remote.md\`") ;;
    near) owns=([T2]=$(ticks "${SOURCES[@]}") [T3]=$(ticks "${SOURCES[@]}" "${OTHERS[@]}")) ;;
  esac
  { printf '# Plan\n\n## Tasks\n\n'
    for t in T1 T2 T3 T4 T5 T6 T7 T8; do
      printf '### %s: part %s\n- goal: reads `%sdocs/api.md`\n' "$t" "$t" "$PRE"
      [[ -z "${owns[$t]-}" ]] || printf -- '- owns: %s\n' "${owns[$t]}"
      printf -- '- verify: `true`\n\n'
    done
    printf '## Pinned locked edits\n\n| file | task | change |\n|---|---|---|\n'; "$2"
    printf '\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in T1 T2 T3 T4 T5 T6 T7 T8; do printf '| %s | S | - | - | part %s |\n' "$t" "$t"; done
  } > "$P/$SD/$SLUG/plan.md"
}

# ---- What both commands print with nothing to flag (0.9.1's text) ----------------------------------------------------
TODAY_Q=$'\n'"### $SLUG: tasks already blocked"$'\n'"T5 — $REASON"$'\n\n'"questions: 1 groups"
TICKED="note      $SLUG: T6 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline"
STAMP='note      repo: no passing mock-verify run in this checkout yet'
WS_NOTE='note      repo: git checks not run in multi-repo-workspace mode: task commits, branches and merges are for you to confirm'

# ---- The places ------------------------------------------------------------------------------------------------------
start_spec() {
  local s
  day 2; put "$REPO/lib/t1.sh"; g "$REPO" add lib/t1.sh; g "$REPO" commit -q -m 'feat(T1): part T1'
  put "$P/$SD/$SLUG/requirements.md" '# Sources'; put "$P/$SD/$SLUG/tasks.md" '- [x] 6. part T6'
  plan docs ALL
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  ks set "$SLUG" task T1 start; ks set "$SLUG" task T1 "done"
  put "$WORK/$M.reason" "$REASON"; ks set "$SLUG" task T5 block --reason-file "$WORK/$M.reason"
  s=$(cd "$P" && "$KST" "$SLUG" --json 2>/dev/null | jq -r '[.tasks[] | "\(.id)=\(.eff)"] | join(" ")')
  [[ "$s" == "T1=done T2=pending T3=pending T4=pending T5=blocked T6=done T7=pending T8=pending" ]] || bail "the tasks aren't as planned ($M): $s"
}
make_web() {
  M=web SD=docs/specs PRE="" PREB="" P="$WORK/web" REPO="$WORK/web" REPOB="$WORK/web" CONF="$WORK/web/.kit/mock.conf" KN=mock-web-kit
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  day 0; new_git "$P" trunk; put "$CONF" BASE_BRANCH=trunk
  printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
  g "$P" add .kit; g "$P" commit -q -m kit; base_files "$P"; start_spec
}
WS_OFF="$CORE/tests/mocks/workspace/kit/adapter.conf" WS_ON="$WORK/kits/ws-on/kit/adapter.conf"
make_workspace() {
  local r
  M=workspace SD=specs PRE=src/pkga/ PREB=src/pkgb/ P="$WORK/ws" KN=mock-workspace-kit
  REPO="$P/src/pkga" REPOB="$P/src/pkgb" CONF="$P/.wskit/kit.conf"
  # The mock as it is gives no git checks; this copy of it does.
  mkdir -p "$WORK/kits/ws-on"; cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-on/" || bail "can't copy the workspace mock"
  printf 'CHECK_WORKSPACE_REPOS=on\n' >> "$WS_ON"
  export KIT_ADAPTER=$WS_ON
  put "$CONF" BASE_BRANCH=trunk
  ! git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1 || bail "$P is inside a git repo on this machine"
  for r in pkga pkgb; do day 0; new_git "$P/src/$r" trunk; base_files "$P/src/$r"; done
  start_spec
}

# A git that notes each `git grep`, and can make it fail; everything else goes to the real one.
REAL_GIT=$(command -v git) || exit 2
mkdir -p "$WORK/stub"
{ printf '#!/usr/bin/env bash\nreal=%q\n' "$REAL_GIT"
  printf '%s\n' 'a=("$@") i=0' \
    'while (( i < $# )); do case ${a[i]} in -C|-c|--git-dir|--work-tree) i=$((i + 2)) ;; -*) i=$((i + 1)) ;; *) break ;; esac; done' \
    'if [[ "${a[i]-}" == grep ]]; then' \
    '  echo grep >> "$STUB_LOG"' \
    '  case "${STUB_GREP:-}" in 2) exit 2 ;; 1) echo "error: a synthetic failure" >&2; exit 1 ;; esac' \
    '  if [[ -n "${STUB_LOSE:-}" ]]; then' \
    '    "$real" "$@" > "$STUB_LOG.names"; rc=$?; mv "$STUB_LOSE" "$STUB_LOSE.lost"; cat "$STUB_LOG.names"; exit "$rc"' \
    '  fi' \
    'fi' 'exec "$real" "$@"'
} > "$WORK/stub/git"
chmod 755 "$WORK/stub/git"

# ---- R13: the locked files can't be listed or read -------------------------------------------------------------------
unrun() {  # unrun <label>: both commands say so, and differ in nothing else from a plan that owns no path
  local q c crc
  plan none NONE; questions; q=$(q_rest "$out"); hasnt "$1: no owned path: questions says nothing" "$UNRUN_RE"
  check; c=$(c_rest) crc=$rc; hasnt "$1: no owned path: --check says nothing" "$UNRUN_RE"
  says_unrun "$1" "$q" "$c" "$crc"
}
says_unrun() {  # says_unrun <label> <questions' other sections> <--check's other lines> <its exit code>
  plan docs SOME; questions
  code "$1: questions exits 0" 0
  if [[ -n "$(awk -v RS= -v s="### $SLUG: " -v u="$UNRUN_RE" 'index($0, s) == 1 && $0 ~ u' <<<"$out")" ]]; then ok
  else bad "$1: questions has a section that says the check didn't run"; fi
  eq "$1: questions' other sections are as before" "$(q_rest "$out")" "$2"
  check
  code "$1: --check's exit code is as before" "$4"
  has "$1: --check has a note that says the check didn't run" "^note      $SLUG: .*$UNRUN_RE"
  eq "$1: --check's other lines are as before" "$(c_rest)" "$3"
}
failures() {  # failures <today's --check lines>
  local x o q; q=$(q_rest "$TODAY_Q")
  ENVS=("PATH=$WORK/stub:$PATH" "STUB_LOG=$WORK/$M.greps" STUB_GREP=2); unrun "R13 ($M), git grep exits 2"
  ENVS=("PATH=$WORK/stub:$PATH" "STUB_LOG=$WORK/$M.greps" STUB_GREP=1); says_unrun "R13 ($M), git grep prints an error and exits 1" "$q" "$1" 0
  ENVS=()
  x=$(git -C "$REPO" rev-parse "trunk:$LIST"); o="$REPO/.git/objects/${x:0:2}/${x:2}"
  mv "$o" "$WORK/$M.blob" || bail "the locked file's object isn't loose"
  says_unrun "R13 ($M), a locked file's object is gone" "$q" "$1" 0
  mv "$WORK/$M.blob" "$o"
  # Listed, and then gone before it can be read. A reader that needs no second look may still name them all.
  plan docs SOME
  ENVS=("PATH=$WORK/stub:$PATH" "STUB_LOG=$WORK/$M.greps" "STUB_LOSE=$o")
  questions; [[ ! -f "$o.lost" ]] || mv "$o.lost" "$o"
  code "R13 ($M), a locked file is gone once listed: questions exits 0" 0
  if grep -qE -- "$UNRUN_RE" <<<"$out"; then ok; else listed "R13 ($M), a locked file is gone once listed: questions says so, or names every pair" "$(flagged)"; fi
  check; [[ ! -f "$o.lost" ]] || mv "$o.lost" "$o"
  code "R13 ($M), a locked file is gone once listed: --check exits 0" 0
  if grep -qE -- "$UNRUN_RE" <<<"$out"; then ok; else noted "R13 ($M), a locked file is gone once listed: --check says so, or names every pair" "$(flagged)"; fi
  ENVS=()
  g "$REPOB" branch -m trunk elsewhere
  unrun "R13 ($M), the base branch is gone"
  # The base is there again, but only as origin's: git grep's names then start with origin/trunk.
  g "$REPOB" update-ref refs/remotes/origin/trunk elsewhere
  plan docs SOME; questions; listed "R11 ($M), the base is only origin's: questions" "$(flagged)"
  check; noted "R11 ($M), the base is only origin's: --check" "$(flagged)"
  g "$REPOB" update-ref -d refs/remotes/origin/trunk; g "$REPOB" branch -m elsewhere trunk
}

# ---- R12: the guard and the flag read the same lines -------------------------------------------------------------------
guard_lets() {  # guard_lets <n> <the verdict written here, 1 or 0>: 0 when the run's guard lets the first digit of file n's line change
  if [[ "$M" != web ]]; then (( $2 )); return; fi
  local f t=${N_TEXT[$1 - 1]} new
  f=$REPO/$(nf "$1")
  new=${t/a/b}; [[ "$t" != AAAA* ]] || new=${t/A/B}
  out=$(jq -nc --arg f "$f" --arg cwd "$REPO" --arg t "$new" \
      '{session_id: "test", cwd: $cwd, hook_event_name: "PreToolUse", tool_name: "Write", tool_input: {file_path: $f, content: $t}}' \
    | (cd "$REPO" && HAWTHORNE_APPROVED="$APD/settings.json" "$HOOK" 2>&1)); rc=$?
  # Only this rule's own refusal counts: a crash, or a file that isn't pinned at all, would pass for "no".
  [[ "$rc" == 0 || ( "$rc" == 2 && "$out" == *"to its sum lines only"* ) ]] || bail "the guard gave no verdict on near miss $1, ${N_WHAT[$1 - 1]} (exit $rc): $out"
  [[ "$rc" == 0 ]]
}
pinned() {  # pinned <each file's change, in order>: the run's rows
  local i; local -a a=()
  for (( i = 1; i <= $#; i++ )); do a+=("$PRE$(nf "$i")" "${!i}"); done
  jq -nc '$ARGS.positional as $p | [range(0; $p | length; 2) | {slug: "demo", file: $p[.], task: "T3", change: $p[. + 1]}]' --args "${a[@]}" > "$APD/pinned.json"
}
same_rule() {  # The guard judges in the web mock; the workspace's flag is held to the verdicts written in the table.
  local i w n=${#N_TEXT[@]} f by_src="" by_row="" want="" verdicts="" expected="" s
  local -a names=() lets=()
  APD="$HOME/.local/state/$KN/hawthorne/approved/0123456789abcdef/run-20260101T000000Z"
  mkdir -p "$APD"; printf '{"synthetic": true}\n' > "$APD/settings.json"
  # The first question: is the line one of SOURCES'? The flag answers for T2, which has no row.
  for (( i = 0; i < n; i++ )); do names+=("$ROW_ALL"); done
  pinned "${names[@]}"
  for (( i = 1; i <= n; i++ )); do
    s=${N_SRC[i - 1]} f=$PRE$(nf "$i")
    w=1; [[ "$s" != - ]] || w=0
    (( ! w )) || expected+=" $i"
    if guard_lets "$i" "$w"; then lets[i]=1 verdicts+=" $i" by_src+="T2"$'\t'"$PRE$s"$'\t'"$f"$'\n'; else lets[i]=0; fi
  done
  [[ "$M" != web ]] || eq "R12 ($M): the guard's own reading of the near misses is the one written here" "$verdicts" "$expected"
  # The second: does the row open the line? The flag answers for T3, which owns every name and has a row a file.
  pinned "${N_ROW[@]}"
  verdicts="" expected=""
  for (( i = 1; i <= n; i++ )); do
    s=${N_OTHER[i - 1]} f=$PRE$(nf "$i")
    w=1; [[ "${N_SRC[i - 1]}" != - && "$s" == - ]] || w=0
    (( ! w )) || expected+=" $i"
    # A row that differs from ROW_ALL, or a line that ROW_ALL doesn't open, is the guard's to judge again.
    if [[ "${N_ROW[i - 1]}" == "$ROW_ALL" ]]; then (( lets[i] )); else guard_lets "$i" "$w"; fi && { verdicts+=" $i"; continue; }
    [[ "$s" == - ]] || by_row+="T3"$'\t'"$PRE$s"$'\t'"$f"$'\n'
  done
  [[ "$M" != web ]] || eq "R12 ($M): the guard's own reading of the rows is the one written here" "$verdicts" "$expected"
  want=$by_src${by_row%$'\n'}
  plan near NEAR
  both "R12 ($M): the flag names what the guard would let change for a source, and not what a row opens" "$want"
}

# ---- One pass over a mock ----------------------------------------------------------------------------------------------
suite() {  # suite <today's --check lines, before CHECK:> <its count of notes>
  local today=$1 n=$2 v kept; local -a repos=("$REPO")
  [[ "$REPOB" == "$REPO" ]] || repos+=("$REPOB")
  # Green before the change.
  for v in "docs ALL" "none NONE"; do
    # shellcheck disable=SC2086  # two words on purpose
    plan $v
    questions; code "pinned ($M), $v: questions exits 0" 0
    eq "pinned ($M), $v: questions prints what 0.9.1 does" "$out" "$TODAY_Q"
    check; code "pinned ($M), $v: --check exits 0" 0
    eq "pinned ($M), $v: --check prints what 0.9.1 does" "$out" "$today"$'\n'"CHECK: 0 mismatches, $n (1 spec)"
  done

  plan docs SOME
  questions
  code "R11 ($M): questions exits 0" 0
  listed "R11 ($M): questions has a line for each source and locked file that no row pins" "$(flagged)"
  eq "R11 ($M): it is one more group" "$(tail -n 1 <<<"$out")" "questions: 2 groups"
  eq "R11 ($M): the other sections are as before" "$(q_rest "$out")" "$(q_rest "$TODAY_Q")"
  check
  code "R13 ($M): --check exits 0" 0
  noted "R11 ($M): --check has a note for each" "$(flagged)"
  eq "R15 ($M): --check's other lines are as before" "$(c_rest)" "$today"
  eq "R13 ($M): CHECK: counts them as notes" "$(tail -n 1 <<<"$out")" "CHECK: 0 mismatches, $((${n%% *} + 9)) notes (1 spec)"

  # A mismatch beside them keeps its exit 1.
  ks set "$SLUG" task T3 start; ks set "$SLUG" task T3 "done"; check
  code "R13 ($M), beside a mismatch: --check exits 1" 1
  noted "R13 ($M), beside a mismatch: the same notes" "$(flagged)"
  ks set "$SLUG" task T3 reset

  # Matching files around the command, in a directory that has other names than the base.
  put "$P/around/skills/only/SKILL.md"; put "$P/around/${PRE}skills/only/SKILL.md"
  FROM=around; both "R11 ($M), run where the glob matches other files" "$(flagged)"; FROM=""
  if [[ "$M" == web ]]; then
    ENVS=(SHELLOPTS=noglob) FROM=around; both "R11 ($M), with noglob on, where the glob matches other files" "$(flagged)"; FROM=""; ENVS=()
  fi

  # PROTECTED_TESTS replaces the guard's globs. It adds to what the flag reads, and takes nothing away.
  kept=$(<"$CONF")
  put "$CONF" "$kept"$'\n'"PROTECTED_TESTS=${PLAIN%/*}/*"
  both "R11 ($M), PROTECTED_TESTS leaves the locked files out and names another sum file" "$(flagged; printf 'T2\t%s\t%s\n' "${PRE}docs/free.md" "$PRE$PLAIN")"
  put "$CONF" "$kept"

  # git's own settings, and one listing a repo.
  for v in "${repos[@]}"; do g "$v" config color.grep always; g "$v" config submodule.recurse true; g "$v" config grep.patternType fixed; done
  both "R11 ($M), with color.grep, submodule.recurse and grep.patternType set" "$(flagged)"
  for v in "${repos[@]}"; do g "$v" config --unset color.grep; g "$v" config --unset submodule.recurse; g "$v" config --unset grep.patternType; done
  ENVS=("PATH=$WORK/stub:$PATH" "STUB_LOG=$WORK/$M.greps"); : > "$WORK/$M.greps"
  questions; listed "R11 ($M), through the stub that fails nothing" "$(flagged)"
  eq "R11 ($M): git grep runs once for each repo a task owns a path in" "$(grep -c . "$WORK/$M.greps")" "${#repos[@]}"
  : > "$WORK/$M.greps"; plan none NONE; questions; check
  eq "pinned ($M), no owned path: git grep doesn't run" "$(grep -c . "$WORK/$M.greps")" 0
  ENVS=()

  failures "$today"
  same_rule
}

# ==== Both mocks, side by side ==========================================================================================
web_group() {
  make_web; suite "$TICKED"$'\n'"$STAMP" "2 notes"
  printf '%s\n' 'PS4='\''+@${BASH_SOURCE}@ '\''' 'set -x' > "$WORK/trace.env"
  plan none NONE; ENVS=("BASH_ENV=$WORK/trace.env"); check; ENVS=()
  if grep -q '@[^@]*/lib/status/check\.sh@' <<<"$out"; then ok; else out=$(tail -n 5 <<<"$out"); bad "pinned (web): the trace names --check's own library"; fi
  eq "pinned (web), no owned path: --check doesn't load lib/kit-common.sh" "$(grep -c '@[^@]*/lib/kit-common\.sh@' <<<"$out")" 0
}
workspace_group() {
  make_workspace; suite "$TICKED" "1 note"
  # As the mock is, --check runs no task checks there; questions still flags.
  KIT_ADAPTER=$WS_OFF; plan docs SOME
  questions; code "R14 (workspace, default): questions exits 0" 0; listed "R14 (workspace, default): questions" "$(flagged)"
  check; code "pinned (workspace, default): --check exits 0" 0
  eq "pinned (workspace, default): --check prints what 0.9.1 does" "$out" "$WS_NOTE"$'\n'"CHECK: 0 mismatches, 1 note (1 spec)"
}
for m in web workspace; do
  ( "${m}_group"; printf '%s %s\n' "$pass" "$fail" > "$WORK/$m.totals" ) > "$WORK/$m.log" 2>&1 &
done
wait
for m in web workspace; do
  cat "$WORK/$m.log"
  # A group that died wrote no totals: that is a failure, never "no failures".
  if read -r p f < "$WORK/$m.totals" && [[ "$p" =~ ^[0-9]+$ && "$f" =~ ^[0-9]+$ ]]; then pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/$m.log"); bad "the $m group ran to its end"; fi
done

cd "$CORE" || exit 2
finish
