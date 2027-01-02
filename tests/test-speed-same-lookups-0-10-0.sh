#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016,SC2030,SC2031  # single quotes hold markdown, jq and bash for other files; a job counts for itself
# core-suite-speed T3.4 (R12, R13, R26): one kit-status or hawthorne command asks git and jq each question once, and
# nothing else changes. Green before and after. How many calls are made is never checked here.
#
# 1. Layouts: where a spec's files are, on both mocks. Each copy of the spec holds a word of its own (MAIN, SHIP, ...), and
#    the table below says, in words, which copy each command must read. The same commands also run on a copy of this core
#    with 0.10.0's lookup functions put back (held in this file, REF_*): stdout, stderr, exit code and the files left must
#    be equal. The copy shares view_json, so what is wrong there shows only against the table.
# 2. Two calls in one process: every lookup is asked again after a file was edited, a branch made, moved or deleted, and
#    the checkout switched. The lookups run in the probe's own shell, because a $( ) would lose what they remember.
# 3. A git or jq that fails once, for each call in turn: the next answer is right again, and a write that must be refused
#    still is.
# 4. Variables set by the caller, under every name the three libraries use, change nothing.
#
# Today's behaviour that is held here though it looks odd: `hawthorne questions` reads the ship branch's committed copy, even
# when that branch is checked out with edits, or is behind main; on a branch without the spec, `decision add` starts a new
# log although the base has one. Not tested: with an owner record, owner_branch keeps its answer, a failed one too, for the
# whole process; and a tag named like a branch.
# Synthetic data only; no git history needed. ONLY=<regex> runs the matching jobs, KEEP=1 keeps the scratch trees.
set -uo pipefail
unset TEST_JOBS TEST_JOBS_MACHINE CORE_TESTS_DIR CORE_TESTS_FORCE KIT_ADAPTER HAWTHORNE_RUN
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_FROM_HAWTHORNE
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX
SETUP=2026-11-10T09:00:00Z
export KIT_STATUS_NOW=2026-11-20T09:00:00Z GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
if ! { REAL_GIT=$(command -v git) && REAL_JQ=$(command -v jq); }; then echo "Bail out! no git or no jq" >&2; exit 2; fi
export REAL_GIT REAL_JQ
RES="$WORK/res"; mkdir -p "$RES"

# ================================================================================================================
# The lookups as they were before T3.4
# ================================================================================================================
REF_COMMON=$(cat <<'EOF'
main_root() {
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "$1"; return; }
  if [[ "${common##*/}" == .git ]]; then common=${common%/*}; echo "${common:-/}"; else echo "$1"; fi
}
is_linked_worktree() {
  local gd cd
  gd=$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null) || return 1
  cd=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [[ "$gd" != "$cd" ]]
}
kc_find_root() {
  local d=$1 marker r m; ka_val marker ENABLE_MARKER
  if kc_multi; then
    d=$(cd "$d" 2>/dev/null && pwd) || return 1
    while :; do
      [[ -f "$d/$marker" ]] && { echo "$d"; return 0; }
      [[ "$d" == / ]] && return 1
      d=${d%/*}; d=${d:-/}
    done
  fi
  r=$(repo_root "$d") || return 1
  m=$(main_root "$r")
  [[ -f "$r/$marker" || -f "$m/$marker" ]] || return 1
  echo "$r"
}
kc_main() { if kc_multi; then echo "$1"; else main_root "$1"; fi; }
EOF
)
REF_STORE=$(cat <<'EOF'
spec_exists_anywhere() { [[ -d "$MAIN/$SPECS_DIR/$1" ]] || git -C "$MAIN" cat-file -e "$(spec_branch "$1"):$SPECS_DIR/$1" 2>/dev/null; }
main_is_repo() { [[ -e "$MAIN/.git" ]]; }
has_branch() {
  local r
  if main_is_repo; then git -C "$MAIN" rev-parse --verify -q "refs/heads/$1" >/dev/null; return; fi
  while IFS= read -r r; do git -C "$r" rev-parse --verify -q "refs/heads/$1" >/dev/null && return 0; done < <(kc_repos "$MAIN")
  return 1
}
current_branch() { if main_is_repo; then git -C "$MAIN" symbolic-ref --short -q HEAD || echo DETACHED; else echo workspace; fi; }
owner_branch() {
  local _ob_f="$CTX/owner-branch-$1" _ob_s _ob_refs _ob_b="" _ob_rc=0
  if [[ -f "$_ob_f" ]]; then
    { read -r _ob_rc; read -r _ob_b; } < "$_ob_f"
  else
    _ob_s=$(status_file "$1")
    if [[ -f "$_ob_s" ]]; then
      _ob_b=$(jq -rs 'if length == 1 and (.[0] | type) == "object" then .[0].owner
          | if . == null then empty else .branch | if type == "string" then . else error("branch") end end
        else error("not a status file") end' "$_ob_s" 2>/dev/null) || { _ob_b=""; _ob_rc=2; }
    fi
    if [[ -n "$_ob_b" ]]; then
      if main_is_repo; then
        if _ob_refs=$(git -C "$MAIN" for-each-ref --format='%(refname)' "refs/heads/$_ob_b" 2>/dev/null); then
          [[ $'\n'"$_ob_refs"$'\n' == *$'\n'"refs/heads/$_ob_b"$'\n'* ]] || _ob_b=""
        else _ob_b=""; _ob_rc=2; fi
      else has_branch "$_ob_b" || _ob_b=""; fi
    fi
    _ob_b=${_ob_b:-$PREFIX$1}
    printf '%s\n' "$_ob_rc" "$_ob_b" > "$_ob_f"
  fi
  printf '%s\n' "$_ob_b"
  return "$_ob_rc"
}
spec_branch() {
  local _sb_b; _sb_b=$(owner_branch "$1")
  if [[ "$_sb_b" != "$PREFIX$1" ]] && jq -e '.phase | IN("merged", "deployed", "closed")' "$(status_file "$1")" >/dev/null 2>&1; then
    _sb_b="$PREFIX$1"
  fi
  printf '%s\n' "$_sb_b"
}
branch_elsewhere() {
  ow_has_ref "$MAIN" "$1" || return
  [[ "$(current_branch)" != "$1" ]] && ! git -C "$MAIN" merge-base --is-ancestor "refs/heads/$1" HEAD 2>/dev/null
}
ship_elsewhere() {
  main_is_repo || return 1
  branch_elsewhere "$(spec_branch "$1")"
}
dec_older() {
  local _do_old=$PREFIX$1 _do_b _do_o _do_rel="$SPECS_DIR/$1/decisions.md"
  main_is_repo || return 1
  _do_b=$(spec_branch "$1")
  [[ "$_do_b" != "$_do_old" ]] || return 1
  _do_o=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$_do_b" -- "$_do_rel") || return 2
  [[ -z "$_do_o" ]] || return 1
  branch_elsewhere "$_do_old" || return
  _do_o=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$_do_old" -- "$_do_rel") || return 2
  [[ -n "$_do_o" ]] || return 1
  printf '%s\n' "$_do_old"
}
spec_cat() {
  local rel="$SPECS_DIR/$1/$2" ref base b
  if [[ "$2" == decisions.md ]] && ref=$(dec_older "$1" 2>/dev/null); then git -C "$MAIN" show "refs/heads/$ref:$rel"; return; fi
  b=$(spec_branch "$1")
  if ship_elsewhere "$1" && git -C "$MAIN" cat-file -e "refs/heads/$b:$rel" 2>/dev/null; then git -C "$MAIN" show "refs/heads/$b:$rel"; return; fi
  b=refs/heads/$b
  if [[ -f "$MAIN/$rel" ]]; then cat "$MAIN/$rel"; return; fi
  main_is_repo || return 1
  base=$(base_ref "$MAIN")
  for ref in "$b" ${base:+"$base"}; do
    git -C "$MAIN" cat-file -e "$ref:$rel" 2>/dev/null && { git -C "$MAIN" show "$ref:$rel"; return; }
  done
  return 1
}
spec_has() { spec_cat "$1" "$2" >/dev/null 2>&1; }
spec_reqs() { spec_cat "$1" requirements.md 2>/dev/null || spec_cat "$1" bugfix.md; }
EOF
)
REF_RUN=$(cat <<'EOF'
hw_spec_src() {
  local rel="$SPECS/$1/$2" b
  if kc_multi; then [[ -f "$MAIN/$rel" ]] && echo "$MAIN/$rel"; return 0; fi
  for b in ${3:+"$3"} "$PREFIX$1"; do
    if git -C "$MAIN" cat-file -e "$b:$rel" 2>/dev/null; then echo "$b"; return 0; fi
  done
  if [[ -f "$MAIN/$rel" ]]; then echo "the working tree"; return 0; fi
  if git -C "$MAIN" cat-file -e "$BASE:$rel" 2>/dev/null; then echo "$BASE"; fi
  return 0
}
hw_spec_cat() {
  local src rel="$SPECS/$1/$2"
  src=$(hw_spec_src "$@")
  [[ -n "$src" ]] || return 0
  if kc_multi; then cat "$src"
  elif [[ "$src" == "the working tree" ]]; then cat "$MAIN/$rel"
  else git -C "$MAIN" show "$src:$rel"; fi
}
hw_spec_found() { local src; src=$(hw_spec_src "$1" "$2") && [[ -n "$src" ]] && hw_spec_cat "$1" "$2"; }
EOF
)
bail() { echo "Bail out! $*" >&2; rm -rf "$WORK"; exit 2; }
REF="$WORK/refcore"
mkdir -p "$REF"; cp -R "$CORE/bin" "$CORE/lib" "$CORE/VERSION" "$CORE/templates" "$REF/" || bail "can't copy the core"
printf '\n%s\n' "$REF_COMMON" >> "$REF/lib/common.sh"
printf '\n%s\n' "$REF_STORE" >> "$REF/lib/status/store.sh"
printf '\n%s\n' "$REF_RUN" >> "$REF/lib/hawthorne/run.sh"

# ================================================================================================================
# The spec's copies and the places they are in
# ================================================================================================================
# A copy's number is the task its tasks.md has ticked, the task of size M in its plan, the day of its milestone and, plus 10,
# the day it was committed.
declare -A IX=([MAIN]=1 [SHIP]=2 [EDIT]=3 [BASE]=4 [STAGE]=5 [OLD]=6 [DECOY]=7 [OTHER]=3)
put() {  # put <specs dir> <slug> <WORD>: the five files of a copy
  local d="$1/$2" w=$3 i n=${IX[$3]} s
  mkdir -p "$d" || return 1
  printf '%s\n' "# Reader $w" '' "TODO: settle the $w input." '' '## Milestones' '| id | milestone | target |' '|---|---|---|' \
    "| M1 | first | 2026-12-0$n |" > "$d/requirements.md"
  printf '%s\n' '# Design' '' "TODO: draw the $w shape." > "$d/design.md"
  { echo '# Tasks'; echo
    for i in 1 2 3 4 5 6 7; do s=' '; (( i != n )) || s=x; echo "- [$s] T$i $w box"; done; } > "$d/tasks.md"
  { printf '%s\n' '# Plan' '' '## Open questions' "- which $w plan?" ''
    for i in 1 2 3 4 5 6 7; do printf '%s\n' "### T$i: part $i" "- verify: \`make $w-$i\`" ''; done
    printf '%s\n' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|'
    for i in 1 2 3 4 5 6 7; do s=S; (( i != n )) || s=M; echo "| T$i | $s | - | M1 | $w goal $i |"; done; } > "$d/plan.md"
  printf '%s\n' '# Decisions' '' "### D-1: which $w answer?  [blocks: T7]  [reversible: yes]" \
    '**Status:** open · **Raised:** 2026-11-10' '**Context:** synthetic.' > "$d/decisions.md"
}
status() {  # status <root> <slug> <WORD of requirements> <WORD of the plan> <phase> [<owner branch>]: as if synced from those
  mkdir -p "$1/.agent/status"
  jq -n --arg slug "$2" --arg phase "$5" --arg b "${6:-}" --argjson r "${IX[$3]}" --argjson p "${IX[$4]}" '{schema: 1, slug: $slug,
    title: "", phase: $phase, created: "2026-11-10T09:00:00Z", updated: "2026-11-10T09:00:00Z",
    milestones: [{id: "M1", name: "first", target: "2026-12-0\($r)", done_at: null}], stages: [], deployed: {},
    tasks: [range(1; 8) | {id: "T\(.)", size: (if . == $p then "M" else "S" end), deps: [], milestones: ["M1"], goal: "goal \(.)",
      status: "pending", reason: null, owner: null, branch: null, started: null, finished: null}],
    links: {decisions_open: ["D-1"], review: null, evidence: null},
    history: [{at: "2026-11-10T09:00:00Z", by: "init", what: "phase", to: "drafting"}]}
    + (if $b == "" then {} else {owner: {mode: "moab", run: "20261118T200000Z", campaign: "c", stage: "S2", branch: $b, since: "2026-11-10T09:00:00Z"}} end)' \
    > "$1/.agent/status/$2.json"
}
save() {  # save <repo> <WORD> <path>...: commits them on the copy's day
  local r=$1 d; d="2026-11-1${IX[$2]}T09:00:00Z"
  git -C "$r" add -A -- "${@:3}" && GIT_AUTHOR_DATE=$d GIT_COMMITTER_DATE=$d git -C "$r" commit -qm "docs: $2"
}
on() { git -C "$1" checkout -q "${@:2}"; }
DS=docs/specs
web() {  # web <root>: the kit turned on, other on main, branch `empty` from before any spec
  new_git "$1" && mkdir -p "$1/.kit" && printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf" && printf '.agent/\n' >> "$1/.git/info/exclude" \
    && git -C "$1" add .kit && git -C "$1" commit -qm kit && git -C "$1" branch empty \
    && put "$1/$DS" other OTHER && save "$1" OTHER "$DS" && status "$1" other OTHER OTHER in-progress
}
ship_copy() {  # ship_copy <root> <branch> <WORD> [<from>]: that copy committed on a branch; main is checked out after
  on "$1" -b "$2" "${4:-main}" && put "$1/$DS" demo "$3" && save "$1" "$3" "$DS" && on "$1" main
}
main_copy() { put "$1/$DS" demo "$2" && save "$1" "$2" "$DS"; }

# The layouts. WANT: the copy kit-status reads requirements, plan, tasks and decisions from; then the one that questions reads
# requirements and plan from; the spec's last activity; decision add's exit and what it says.
declare -A WANT=(
  [main]='MAIN MAIN MAIN MAIN MAIN MAIN|10 days ago|0|D-2 added'
  [ship]='SHIP SHIP SHIP SHIP SHIP SHIP|8 days ago|2|ship/demo has the live decisions.md'
  [both]='SHIP SHIP SHIP SHIP SHIP SHIP|8 days ago|2|ship/demo has the live decisions.md'
  [behind]='MAIN MAIN MAIN MAIN OLD OLD|4 days ago|0|D-2 added'
  [edited]='EDIT EDIT EDIT EDIT SHIP SHIP|8 days ago|0|D-2 added'
  [base]='BASE BASE BASE BASE BASE BASE|10 days ago|0|D-2 added'
  [stage]='STAGE STAGE STAGE OLD OLD OLD|5 days ago|2|ship/demo has the live decisions.md'
  [stagelog]='STAGE STAGE STAGE STAGE OLD OLD|5 days ago|2|ship/c-s2-demo has the live decisions.md'
  [merged]='OLD OLD OLD OLD OLD OLD|4 days ago|2|ship/demo has the live decisions.md'
  [nolog]='SHIP SHIP SHIP MAIN SHIP SHIP|8 days ago|2|ship/demo has the live decisions.md'
  [linked]='SHIP SHIP SHIP SHIP SHIP SHIP|8 days ago|2|this is an agent worktree'
  [ws]='MAIN MAIN MAIN MAIN MAIN MAIN|3 days ago|0|D-2 added'
  [ws-linked]='MAIN MAIN MAIN MAIN MAIN MAIN|3 days ago|0|D-2 added'
)
layout() {  # layout <name> <root>: builds it; CWD is where the commands run
  local r=$2 s=ship/c-s2-demo; CWD=$r
  case "$1" in
    ws*)
      mkdir -p "$r/.wskit" "$r/src" && printf 'BASE_BRANCH=main\n' > "$r/.wskit/kit.conf" && new_git "$r/src/pkga" && new_git "$r/src/pkgb" \
        && put "$r/specs" demo MAIN && put "$r/specs" other OTHER && status "$r" other OTHER OTHER in-progress \
        && status "$r" demo MAIN MAIN in-progress \
        && on "$r/src/pkga" -b feature/demo && put "$r/src/pkga/specs" demo DECOY && save "$r/src/pkga" DECOY specs && on "$r/src/pkga" main || return 1
      [[ "$1" == ws ]] || { CWD=$r/trees/a; git -C "$r/src/pkga" worktree add -q "$CWD" feature/demo; }; return ;;
  esac
  web "$r" || return 1
  case "$1" in
    main) main_copy "$r" MAIN && status "$r" demo MAIN MAIN in-progress ;;
    ship) ship_copy "$r" ship/demo SHIP && status "$r" demo SHIP SHIP in-progress ;;
    both|linked)
      main_copy "$r" MAIN && ship_copy "$r" ship/demo SHIP && status "$r" demo SHIP SHIP in-progress || return 1
      # demo's branch has another copy of other too, which nothing may read: an answer for one spec isn't one for the next.
      on "$r" ship/demo && put "$r/$DS" other DECOY && save "$r" SHIP "$DS" && on "$r" main || return 1
      [[ "$1" == both ]] || { CWD=$r-wt; git -C "$r" worktree add -q -b task/T1 "$CWD" main; } ;;
    behind) main_copy "$r" OLD && git -C "$r" branch ship/demo && main_copy "$r" MAIN && status "$r" demo MAIN MAIN in-progress ;;
    edited) main_copy "$r" MAIN && ship_copy "$r" ship/demo SHIP && on "$r" ship/demo && put "$r/$DS" demo EDIT && status "$r" demo EDIT EDIT in-progress ;;
    base) main_copy "$r" BASE && on "$r" empty && status "$r" demo BASE BASE in-progress ;;
    stage|stagelog|merged)
      main_copy "$r" MAIN && ship_copy "$r" ship/demo OLD && ship_copy "$r" "$s" STAGE empty || return 1
      if [[ "$1" != stagelog ]]; then on "$r" "$s" && git -C "$r" rm -q "$DS/demo/decisions.md" && save "$r" STAGE "$DS" && on "$r" main || return 1; fi
      if [[ "$1" == merged ]]; then status "$r" demo OLD OLD merged "$s"; else status "$r" demo STAGE STAGE in-progress "$s"; fi ;;
    nolog)
      ship_copy "$r" ship/demo SHIP && on "$r" ship/demo && git -C "$r" rm -q "$DS/demo/decisions.md" && save "$r" SHIP "$DS" && on "$r" main \
        && main_copy "$r" MAIN && status "$r" demo SHIP SHIP in-progress ;;
    *) return 1 ;;
  esac
}
printf '%s\n' '### D-0: which new answer?  [blocks: T6]  [reversible: yes]' \
  '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
  '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
  '**Recommendation:** A because it is cheaper. Confidence: high.' \
  '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
  '**Timeline impact:** none.' > "$WORK/brief.md"
WORDS='MAIN|SHIP|EDIT|BASE|STAGE|OLD|DECOY|OTHER'
words() { grep -oE "$WORDS" | sort -u | tr '\n' ' ' | sed 's/ $//'; }  # stdin: the copies a text comes from
kit_of() { case "$1" in ws*) echo "$CORE/tests/mocks/workspace/kit/adapter.conf" ;; *) echo "$CORE/tests/mocks/web/kit/adapter.conf" ;; esac; }

# ================================================================================================================
# 1. The layouts
# ================================================================================================================
one() {  # one <tag> <program> <args...>: $HERE's, in $CWD; the result with the scratch paths taken out
  local t=$1 p=$2; shift 2
  (cd "$CWD" && KIT_ADAPTER="$KA" "$HERE/bin/$p" "$@") > "$D/$t.raw" 2> "$D/$t.raw2"; echo $? > "$D/$t.rc"
  sed "s#$P#@place#g; s#$HERE#@core#g" "$D/$t.raw" > "$D/$t.out"; sed "s#$P#@place#g; s#$HERE#@core#g" "$D/$t.raw2" > "$D/$t.err"
  rm -f "$D/$t.raw" "$D/$t.raw2"
}
declare -A ASK_OTHER=([both]=other [stage]=other [ws]=other)  # a second spec after demo, where that could go wrong: it takes time
# The reference runs these. Of the other three, --line and detail only draw the view that --json prints, and questions prints
# what decision list does: a place of their own in the table is enough.
TAGS=(json check questions sync set add)
side() {  # side <live|ref> <layout>: builds the layout and runs every command on it
  local HERE=$CORE P="$WORK/$1/$2" D="$WORK/$1/$2/out" KA CWD; [[ $1 == live ]] || HERE=$REF
  KA=$(kit_of "$2"); mkdir -p "$D"
  layout "$2" "$P/demo-place" > "$D/build.log" 2>&1 || { echo "can't build $2" > "$D/broken"; return 1; }
  if [[ $1 == live ]]; then
    one line kit-status demo --line; one detail kit-status demo; one list kit-status decision list demo
  fi
  one json kit-status demo --json
  if [[ -n "${ASK_OTHER[$2]:-}" ]]; then one check kit-status --check; else one check kit-status --check demo; fi
  one questions hawthorne questions demo ${ASK_OTHER[$2]:+"${ASK_OTHER[$2]}"}
  one sync kit-status sync demo
  cp "$P/demo-place/.agent/status/demo.json" "$D/synced.json"
  one add kit-status decision add demo --file "$WORK/brief.md" --by tester
  # Last, because it takes the spec for this session, and the record then names ship/demo.
  one 'set' kit-status 'set' demo task T6 start --branch task/T6
  cp "$P/demo-place/.agent/status/demo.json" "$D/set.json"
  (cd "$P/demo-place" && find . -name .git -prune -o -type f ! -path './.agent/hawthorne/*' -exec cksum {} + | sort) > "$D/files.txt"
}
same() { local o; if o=$(diff "$2" "$3" 2>&1); then ok; else out=$o; bad "$1"; fi; }  # same <label> <live file> <reference file>
do_layout() {  # do_layout <layout>
  local l=$1 t a b w last arc asay req plan task dec qreq qplan
  side live "$l"; side ref "$l"
  a="$WORK/live/$l/out" b="$WORK/ref/$l/out"
  if [[ -e "$a/broken" || -e "$b/broken" ]]; then out=$(cat "$a/build.log" "$b/build.log"); bad "$l: setup: the place is built"; return; fi
  for t in "${TAGS[@]}"; do
    same "$l, $t: the same stdout" "$a/$t.out" "$b/$t.out"
    same "$l, $t: the same stderr" "$a/$t.err" "$b/$t.err"
    same "$l, $t: the same exit code" "$a/$t.rc" "$b/$t.rc"
  done
  for t in synced.json set.json files.txt; do same "$l: the same $t" "$a/$t" "$b/$t"; done
  IFS='|' read -r w last arc asay <<<"${WANT[$l]}"; read -r req plan task dec qreq qplan <<<"$w"
  for t in line detail json list questions; do
    rc=$(cat "$a/$t.rc"); out=$(cat "$a/$t.out" "$a/$t.err"); code "$l, $t: exit 0" 0
    eq "$l, $t: nothing on stderr" "$(cat "$a/$t.err")" ''
  done
  eq "$l, json: the decision, the ticked task, the files and the last activity" \
    "$(jq -r '[.decisions[0].question, ([.tasks[] | select(.ticked) | .id] | join(" ")), (.files | to_entries | map(select(.value) | .key) | sort | join(" ")), .last_activity] | join("|")' "$a/json.out" 2>&1)" \
    "which $dec answer?|T${IX[$task]}|design plan requirements tasks|$last"
  eq "$l, decision list: the copy read" "$(words < "$a/list.out")" "$dec"
  out=$(cat "$a/detail.out"); has "$l, detail: the decision" "D-1  open .*which $dec answer"
  has "$l, detail: the ticked task" "T${IX[$task]}  .*ticked in tasks.md"
  # The status file is in step with the plan and requirements to be read, and with no other copy.
  out=$(cat "$a/check.out"); hasnt "$l, --check: reads the right plan.md and requirements.md" 'differs from the status file'
  w="1 spec"; [[ -z "${ASK_OTHER[$l]:-}" ]] || w="2 specs"; has "$l, --check: $w" "^CHECK: .*$w\\)"
  out=$(cat "$a/questions.out")
  eq "$l, questions: requirements.md's copy" "$(grep -E '(demo: unclear items in requirements|^[0-9]+:TODO: settle)' <<<"$out" | head -n 2 | words)" "$qreq"
  eq "$l, questions: plan.md's copy" "$(grep -A1 '^### demo: plan.md open questions' <<<"$out" | words)" "$qplan"
  eq "$l, questions: the decision log's copy" "$(grep -A1 '^### demo: open decisions' <<<"$out" | words)" "$dec"
  [[ -z "${ASK_OTHER[$l]:-}" ]] || eq "$l, questions: other is its own" "$(sed -n '/^### other: /,$p' <<<"$out" | words)" OTHER
  if [[ $l == linked ]]; then
    for t in sync 'set'; do rc=$(cat "$a/$t.rc"); out=$(cat "$a/$t.err"); code "$l, $t: exit 2" 2; has "$l, $t: says why" 'agent worktree'; done
  else
    eq "$l, sync: the copies it imported" "$(jq -r '.title, (.tasks[].goal)' "$a/synced.json" | sort -u | words)" \
      "$(printf '%s\n' "$req" "$plan" | words)"
    eq "$l, set: T6 is in progress" "$(jq -r '.tasks[] | select(.id == "T6") | .status + " " + .branch' "$a/set.json")" 'in_progress task/T6'
  fi
  rc=$(cat "$a/add.rc"); out=$(cat "$a/add.out" "$a/add.err"); code "$l, decision add: exit $arc" "$arc"; has "$l, decision add: says $asay" "$asay"
}

# ================================================================================================================
# 2. Two calls in one process
# ================================================================================================================
# The commands' own files up to where they pick a command, so a probe has every library and setting that a command has.
mkdir -p "$WORK/probe/bin"
for d in lib VERSION templates; do ln -s "$CORE/$d" "$WORK/probe/$d"; done
ln -s "$CORE/bin/kit-status" "$WORK/probe/bin/kit-status"; ln -s "$CORE/bin/kit-info" "$WORK/probe/bin/kit-info"
awk '{ l[NR] = $0 } /^case "\$\{1:-\}" in/ { at = NR } END { if (!at) exit 1; for (i = 1; i < at; i++) print l[i]; print ". \"$PROBE\"" }' \
  "$CORE/bin/kit-status" > "$WORK/probe/bin/ks-probe" || bail "bin/kit-status has no line that picks the command"
awk '/^sub=\$1; shift/ { at = 1; exit } { print } END { if (!at) exit 1; print ". \"$PROBE\"" }' \
  "$CORE/bin/hawthorne" > "$WORK/probe/bin/hw-probe" || bail "bin/hawthorne has no line that picks the command"

cat > "$WORK/probe/tools.sh" <<'EOF'
# For the probes: each prints "ok" or "not ok - ..." lines, and END when it got to its end.
say_ok() { echo ok; }
say_bad() { printf 'not ok - %s\n' "$1"; shift; printf '    %s\n' "$@"; }
WORDS='MAIN|SHIP|EDIT|BASE|STAGE|OLD|DECOY|OTHER'
words() { grep -oE "$WORDS" | sort -u | tr '\n' ' ' | sed 's/ $//'; }
# want <label> <exit> <copies> <command...>: run in this shell, never in a $( ), so what it remembers stays.
want() {
  local p_l=$1 p_rc=$2 p_w=$3 p_got p_r; shift 3
  "$@" > "$T/out" 2> "$T/err"; p_r=$?
  p_got=$(words < "$T/out")
  if [[ "$p_r" == "$p_rc" && "$p_got" == "$p_w" ]]; then say_ok
  else say_bad "$p_l: $*" "exit $p_r, from '$p_got'" "wanted exit $p_rc, from '$p_w'" "$(head -n 3 "$T/err")"; fi
}
text() {  # text <label> <exit> <whole stdout> <command...>
  local p_l=$1 p_rc=$2 p_w=$3 p_r; shift 3
  "$@" > "$T/out" 2> "$T/err"; p_r=$?
  if [[ "$p_r" == "$p_rc" && "$(cat "$T/out")" == "$p_w" ]]; then say_ok
  else say_bad "$p_l: $*" "exit $p_r: $(head -n 3 "$T/out")" "wanted exit $p_rc: $p_w"; fi
}
EOF
probe() {  # probe <ks-probe|hw-probe> <root> <script> <label>: runs it and counts its lines
  local o n; mkdir -p "$2/../t"
  o=$(cd "$2" && T="$(cd "$2/../t" && pwd)" R=$2 TOOLS="$WORK/probe/tools.sh" PROBE=$3 KIT_ADAPTER="$KA" bash "$WORK/probe/bin/$1" questions 2>&1)
  n=$(grep -c '^ok$' <<<"$o"); pass=$((pass + n))
  fail=$((fail + $(grep -c "^not ok - " <<<"$o")))
  grep -v "^ok$" <<<"$o" | sed "s/^not ok - /&$4: /; /^END$/d" | head -n 60
  if [[ "${o##*$'\n'}" == END ]]; then ok; else out=$(tail -n 12 <<<"$o"); bad "$4: the probe got to its end"; fi
}
changing() {  # changing <root>: demo on main; its later copies wait on branches that no lookup names
  web "$1" && main_copy "$1" MAIN && ship_copy "$1" wait/ship SHIP && ship_copy "$1" wait/old OLD \
    && status "$1" demo MAIN MAIN in-progress && cp -R "$1/$DS/demo" "$1/../keep"
}
cat > "$WORK/probe/states.sh" <<'EOF'
. "$TOOLS"
# state <label> <kit-status's copy> <questions' copy> <where questions says it reads> <ship branch: 0 there, 1 not>
state() {
  local l=$1 w=$2 q=$3 src=$4 ship=$5 f
  if [[ $KIND == ks ]]; then
    for f in requirements.md plan.md tasks.md decisions.md; do want "$l" 0 "$w" spec_cat demo "$f"; done
    want "$l" 0 "$w" spec_reqs demo; want "$l" 0 "$w" dec_json demo
    want "$l" 0 OTHER spec_cat other plan.md
    text "$l" "$ship" '' has_branch ship/demo
    [[ "$src" == main ]] || text "$l" 0 '' spec_exists_anywhere demo  # today it doesn't look at the base
    view_json demo > "$T/view" 2> "$T/err"
    f=$(jq -r --argjson n "${IX[$w]}" '"\(.decisions[0].question) \([.tasks[] | select(.ticked) | .id] == ["T\($n)"]) \(.files | [.requirements, .design, .tasks, .plan] | all)"' "$T/view" 2>&1)
    if [[ "$f" == "which $w answer? true true" ]]; then say_ok; else say_bad "$l: view_json demo" "$f" "wanted $w"; fi
  else
    for f in requirements.md plan.md tasks.md; do want "$l" 0 "$q" hw_spec_cat demo "$f"; text "$l" 0 "$src" hw_spec_src demo "$f"; done
    want "$l" 0 "$q" hw_spec_found demo plan.md; want "$l" 0 "$q" hw_plan_verifies demo 'T1 T2'
    want "$l, the run's own branch first" 0 STAGE hw_spec_cat demo plan.md wait/stage
    want "$l, and not after that" 0 "$q" hw_spec_cat demo plan.md
    want "$l" 0 OTHER hw_spec_cat other plan.md
  fi
}
declare -A IX=([MAIN]=1 [SHIP]=2 [EDIT]=3 [OLD]=6)
g() { "$REAL_GIT" -C "$R" "$@" > "$T/git" 2>&1 || say_bad "setup: git $*" "$(cat "$T/git")"; }
tree="$R/docs/specs/demo" b=ship/demo wt='the working tree'
state 'at first' MAIN MAIN "$wt" 1
for f in "$tree"/*.md; do sed -i "s/MAIN/EDIT/g; s/- \[x\] T1/- [ ] T1/; s/- \[ \] T3/- [x] T3/" "$f"; done
state 'the files edited' EDIT EDIT "$wt" 1
g branch $b wait/ship;    state 'the ship branch made' SHIP SHIP $b 0
g branch -f $b wait/old;  state 'the ship branch moved' OLD OLD $b 0
g branch -D $b;           state 'the ship branch deleted' EDIT EDIT "$wt" 1
mv "$tree" "$T/away";     state 'the files gone, so the base' MAIN MAIN main 1
g branch $b wait/ship;    state 'the files gone, and the ship branch made again' SHIP SHIP $b 0
g branch -D $b; mv "$T/away" "$tree"; state 'both put back' EDIT EDIT "$wt" 1
g checkout -q -f wait/ship; g checkout -q -b $b
state 'the ship branch checked out' SHIP SHIP $b 0
for f in "$tree"/*.md; do sed -i "s/SHIP/EDIT/g; s/- \[x\] T2/- [ ] T2/; s/- \[ \] T3/- [x] T3/" "$f"; done
state 'and edited' EDIT SHIP $b 0
g checkout -q -f main;    state 'main checked out again' SHIP SHIP $b 0
echo END
EOF
do_states() {  # do_states <ks|hw>
  local r="$WORK/states-$1/place" KA; KA=$(kit_of web)
  { changing "$r" && ship_copy "$r" wait/stage STAGE; } > "$WORK/states-$1.log" 2>&1 || { out=$(cat "$WORK/states-$1.log"); bad "setup: states $1"; return; }
  KIND=$1 probe "$1-probe" "$r" "$WORK/probe/states.sh" "one process, $1"
}

# A write between two looks; and what a lookup may leave behind.
cat > "$WORK/probe/writes.sh" <<'EOF'
. "$TOOLS"
env_was=$(compgen -e | sort)
want 'the record names the stage branch' 0 STAGE spec_cat demo plan.md
view_json demo > "$T/v1"; other_was=$(view_json other | jq -r .phase)
text 'the view at first' 0 'in-progress pending' jq -r '"\(.phase) \(.tasks[0].status)"' "$T/v1"
left=$(ls -A "$CTX" | grep -vxE '(st|dec|box)-(demo|other)\.json|history\.json|backlog-map\.json|owner-branch-(demo|other)')
if [[ -z "$left" ]]; then say_ok; else say_bad 'R13: an answer was kept in a file' "$left"; fi
if [[ "$(compgen -e | sort)" == "$env_was" ]]; then say_ok; else say_bad 'R13: an answer was exported' "$(comm -13 <(echo "$env_was") <(compgen -e | sort))"; fi
store_update demo tester '.phase = "review" | .tasks[0].status = "done"'
view_json demo > "$T/v2"
text 'the view after a write' 0 'review done' jq -r '"\(.phase) \(.tasks[0].status)"' "$T/v2"
store_update demo tester '.phase = "in-progress"'
cmd_set demo task T2 start > "$T/set" 2>&1 || say_bad 'set ... start' "$(cat "$T/set")"
text 'after this session took the spec: its branch' 0 ship/demo spec_branch demo
want 'after this session took the spec' 0 OLD spec_cat demo plan.md
view_json demo > "$T/v3"
text 'the view after the start' 0 'in_progress attended which OLD answer?' jq -r '"\(.tasks[1].status) \(.owner.mode) \(.decisions[0].question)"' "$T/v3"
text 'the other spec is as it was' 0 "$other_was" jq -r .phase "$(status_file other)"
echo END
EOF
do_writes() {
  local r="$WORK/writes/place" KA; KA=$(kit_of web)
  layout stagelog "$r" > "$WORK/writes.log" 2>&1 || { out=$(cat "$WORK/writes.log"); bad "setup: writes"; return; }
  probe ks-probe "$r" "$WORK/probe/writes.sh" "a write between two looks"
}

# Two repos, and a workspace's repos, in one process.
cat > "$WORK/probe/repos.sh" <<'EOF'
. "$TOOLS"
A="$R" B="$R/../b" W="$R-wt"; B=$(cd "$B" && pwd)
g() { "$REAL_GIT" -C "$@" > "$T/git" 2>&1 || say_bad "setup: git -C $*" "$(cat "$T/git")"; }
for round in first again; do
  text "$round" 0 "$A" main_root "$A"; text "$round" 0 "$B" main_root "$B"; text "$round, linked" 0 "$A" main_root "$W"
  cd "$A"; text "$round, by a relative path" 0 "$A" main_root .
  cd "$B"; text "$round, by the same relative path" 0 "$B" main_root .
  text "$round" 1 '' is_linked_worktree "$A"; text "$round" 0 '' is_linked_worktree "$W"; text "$round" 1 '' is_linked_worktree "$B"
  text "$round" 0 "$A" kc_find_root "$A/docs"; text "$round" 1 '' kc_find_root "$B"; text "$round" 0 "$W" kc_find_root "$W"
  text "$round" 0 "$A" kc_main "$W"; text "$round" 0 "$B" kc_main "$B"
done
N="$T/new"; mkdir -p "$N/sub"
text 'no repo yet' 0 "$N/sub" main_root "$N/sub"
g "$N" init -q; text 'a repo now' 0 "$N" main_root "$N/sub"
mkdir -p "$B/.kit"; : > "$B/.kit/mock.conf"; text 'the kit turned on' 0 "$B" kc_find_root "$B"
text 'a base' 0 main base_ref "$A"; text 'the other repo has another' 0 trunk base_ref "$B" "$T"
g "$B" branch main; text 'a better base made' 0 main base_ref "$B" "$T"
g "$B" branch -D main; text 'and deleted' 0 trunk base_ref "$B" "$T"
echo END
EOF
cat > "$WORK/probe/wsrepos.sh" <<'EOF'
. "$TOOLS"
g() { "$REAL_GIT" -C "$@" > "$T/git" 2>&1 || say_bad "setup: git -C $*" "$(cat "$T/git")"; }
b=feature/demo
text 'in the first repo' 0 '' has_branch $b
g "$R/src/pkga" branch -D $b; text 'deleted' 1 '' has_branch $b
g "$R/src/pkgb" branch $b;    text 'made in the second repo' 0 '' has_branch $b
want 'the root, not a repo' 0 MAIN spec_cat demo plan.md
sed -i 's/MAIN/EDIT/g' "$R/specs/demo/plan.md"; want 'the file edited' 0 EDIT spec_cat demo plan.md
view_json demo > "$T/view"; text 'the view' 0 '10 days ago' jq -r .last_activity "$T/view"
echo END
EOF
do_repos() {
  local r="$WORK/repos/place" KA; KA=$(kit_of web)
  # The second repo's base is origin/HEAD's, from a ref alone.
  { layout main "$r" && git -C "$r" worktree add -q -b wait/wt "$r-wt" main && new_git "$WORK/repos/b" trunk \
    && printf 'BASE_BRANCH_FALLBACKS=main trunk\n' > "$WORK/repos/keys" && mkdir -p "$WORK/repos/kit" \
    && cat "$KA" "$WORK/repos/keys" > "$WORK/repos/kit/adapter.conf"; } > "$WORK/repos.log" 2>&1 || { out=$(cat "$WORK/repos.log"); bad "setup: repos"; return; }
  KA="$WORK/repos/kit/adapter.conf" probe ks-probe "$r" "$WORK/probe/repos.sh" "two repos"
  r="$WORK/wsrepos/place"; KA=$(kit_of ws)
  layout ws "$r" > "$WORK/repos.log" 2>&1 || { out=$(cat "$WORK/repos.log"); bad "setup: a workspace's repos"; return; }
  probe ks-probe "$r" "$WORK/probe/wsrepos.sh" "a workspace's repos"
}

# ================================================================================================================
# 3. A git or jq that fails once
# ================================================================================================================
# A stub for each, in a directory of its own: it notes its call on one line, and call number STUB_NTH fails as git and jq do.
for t in git jq; do
  n=128; [[ $t == git ]] || n=5
  mkdir -p "$WORK/stub/$t"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "${*//$'"'\\n'"'/ }" >> "$STUB_LOG"; mapfile -t calls < "$STUB_LOG"' \
    'if (( ${#calls[@]} == STUB_NTH )); then echo "synthetic failure" >&2; '"exit $n; fi" \
    "exec \"\$REAL_${t^^}\" \"\$@\"" > "$WORK/stub/$t/$t"
  chmod +x "$WORK/stub/$t/$t"
done
cat > "$WORK/probe/stubs.sh" <<'EOF'
export STUB_NTH=0 STUB_LOG="$T/log"; PLAIN=$PATH
# In a subshell, so that it starts with nothing remembered: fresh <tool> <n>, the call to spoil, then whole_again.
fresh() { CTX=$(mktemp -d "$T/ctx.XXXXXX"); : > "$STUB_LOG"; PATH="$STUB/$1:$PLAIN" STUB_NTH=$2; }
whole_again() { PATH=$PLAIN; }
calls() { local c; mapfile -t c < "$STUB_LOG"; echo "${#c[@]}"; }
# A call list is as long as the code makes it, so a loop over it counts as one check: wrong <what> notes a case, all_right
# <label> counts them.
WRONG=""
wrong() { WRONG+="$*"$'\n'; }
all_right() { if [[ -z "$WRONG" ]]; then say_ok; else say_bad "$1" "$WRONG"; fi; WRONG=""; }
the_call() { echo "$tool call $n failed ($(sed -n "${n}p" "$STUB_LOG" | head -c 150))"; }
EOF
cat > "$WORK/probe/fails.sh" <<'EOF'
. "$TOOLS"; . "${TOOLS%/*}/stubs.sh"
# again <tool> <copy> <first call, words> -- <second call, words>: the first with one failure, then the second with none.
again() {
  local tool=$1 w=$2 n=0 res; shift 2
  local -a a=() b=(); while [[ $1 != -- ]]; do a+=("$1"); shift; done; shift; b=("$@")
  while (( ++n <= 60 )); do
    res=$(fresh "$tool" "$n"
      "${a[@]}" > "$T/a.$tool" 2>&1; (( $(calls) >= n )) || { echo last; exit; }
      whole_again; "${b[@]}" > "$T/b.$tool" 2>&1; echo "$? $(words < "$T/b.$tool")")
    case "$res" in
      last) break ;;
      "0 $w") : ;;
      *) wrong "$(the_call): got $res, wanted 0 $w" ;;
    esac
  done
  all_right "${a[*]} with one failed $tool call, then ${b[*]}: right again"
  if (( n > 1 && n <= 60 )); then say_ok; else say_bad "control: ${a[*]} asks $tool between 1 and 59 times" "$n"; fi
}
if [[ $KIND == hw ]]; then
  again git SHIP hw_spec_cat demo plan.md -- hw_spec_cat demo plan.md
  again git SHIP hw_spec_src demo plan.md -- hw_spec_cat demo tasks.md
  again git SHIP hw_spec_found demo plan.md -- hw_plan_verifies demo T1
  echo END; return
fi
again git SHIP spec_cat demo plan.md -- spec_cat demo plan.md
again git SHIP spec_cat demo requirements.md -- spec_cat demo tasks.md
again git SHIP dec_json demo -- dec_json demo
again git SHIP spec_has demo plan.md -- spec_cat demo decisions.md
# The view: the next one is whole again, and the one with the failure has at most one answer wrong.
FACTS='def facts: [.decisions[0].question, [.tasks[] | select(.ticked) | .id], .files.requirements, .files.design, .files.tasks, .files.plan, .last_activity];'
view_json demo > "$T/clean" 2>&1
text 'control: the view' 0 '["which SHIP answer?",["T2"],true,true,true,true,"8 days ago"]' jq -c "$FACTS facts" "$T/clean"
for tool in git jq; do
  # Of the jq calls, only those that read the status file: the rest turn text into JSON and back.
  (fresh "$tool" 0; view_json demo > /dev/null 2>&1); mapfile -t all < "$STUB_LOG"
  n=0 many=""
  while (( ++n <= 200 )); do
    [[ $tool == git || -z "${all[n - 1]:-}" || "${all[n - 1]}" =~ schema|owner|phase ]] || continue
    res=$(fresh "$tool" "$n"; view_json demo > "$T/v1" 2> "$T/e1"; r=$?
      (( $(calls) >= n )) || { echo last; exit; }
      echo "first $r"; whole_again; view_json demo > "$T/v2" 2> "$T/e2"; cmp -s "$T/v2" "$T/clean" && echo whole)
    [[ "$res" != last ]] || break
    [[ -n "$res" ]] || continue  # it ended the process, which remembers nothing then
    [[ "$res" == *whole ]] || wrong "$(the_call): $(diff "$T/clean" "$T/v2" | head -n 5)"
    [[ $tool == git && "$res" == "first 0"* ]] || continue
    count=$(jq -n --slurpfile a "$T/clean" --slurpfile b "$T/v1" "$FACTS"'($a[0] | facts) as $a | ($b[0] | facts) as $b | [range($a | length) | select($a[.] != $b[.])] | length')
    [[ "$count" =~ ^[01]$ ]] || many+="$(the_call): $count wrong, $(jq -c "$FACTS facts" "$T/v1")"$'\n'
  done
  all_right "a view with one failed $tool call, then another view: whole again"
  WRONG=$many; [[ $tool == jq ]] || all_right "a view with one failed $tool call: at most one answer is wrong"
  if (( n > 1 && n <= 200 )); then say_ok; else say_bad "control: the view asks $tool between 1 and 199 times" "$n"; fi
done
echo END
EOF
do_fails() {  # do_fails <ks|hw>
  local r="$WORK/fails-$1/place" KA; KA=$(kit_of web)
  layout both "$r" > "$WORK/fails-$1.log" 2>&1 || { out=$(cat "$WORK/fails-$1.log"); bad "setup: fails $1"; return; }
  KIND=$1 STUB="$WORK/stub" probe "$1-probe" "$r" "$WORK/probe/fails.sh" "one failure, $1"
}

# decision add where the live log is on another branch: no single failure lets it write.
cat > "$WORK/probe/refuse.sh" <<'EOF'
. "$TOOLS"; . "${TOOLS%/*}/stubs.sh"
log="$R/docs/specs/demo/decisions.md"; was=$(cat "$log")
add() { (fresh "$1" "$2"; cmd_dec_add demo --file "$BRIEF" --by tester) > "$T/out" 2>&1; }
for tool in git jq; do
  n=0
  while (( ++n <= 100 )); do
    add $tool "$n"; r=$?
    (( $(calls) >= n )) || break
    [[ $r != 2 || "$(cat "$log")" != "$was" ]] || continue
    wrong "$(the_call): exit $r, $(head -n 3 "$T/out")"; printf '%s\n' "$was" > "$log"
  done
  all_right "decision add with one failed $tool call: refuses and writes nothing"
  if (( n > 1 && n <= 100 )); then say_ok; else say_bad "control: decision add asks $tool" "$n"; fi
done
echo END
EOF
do_refuse() {
  local l r KA; KA=$(kit_of web)
  for l in both stagelog stage; do
    r="$WORK/refuse-$l/place"
    layout "$l" "$r" > "$WORK/refuse.log" 2>&1 || { out=$(cat "$WORK/refuse.log"); bad "setup: refuse $l"; return; }
    KIND=$l STUB="$WORK/stub" BRIEF="$WORK/brief.md" probe ks-probe "$r" "$WORK/probe/refuse.sh" "decision add, $l"
  done
  # The same in a whole command, with a status file nobody can read: which branch has the log can't be told.
  printf 'not json\n' > "$r/.agent/status/demo.json"; l=$(cksum < "$r/$DS/demo/decisions.md")
  run env -C "$r" KIT_ADAPTER="$KA" "$CORE/bin/kit-status" decision add demo --file "$WORK/brief.md"
  code "decision add, a damaged status file: exit 2" 2; has "decision add, a damaged status file: says why" "can't tell which branch holds"
  eq "decision add, a damaged status file: writes nothing" "$(cksum < "$r/$DS/demo/decisions.md")" "$l"
}

# ================================================================================================================
# 4. Variables set by the caller
# ================================================================================================================
# What a user or a caller may set, and what belongs to bash or git.
INPUTS='CLAUDE.*|PATH|HOME|PWD|OLDPWD|TMPDIR|IFS|PPID|UID|EUID|HOSTNAME|LANG|LC_.*|TZ|BASH.*|SHELLOPTS|GIT_.*|KIT_STATUS_NOW|KIT_STATUS_FROM_HAWTHORNE|HAWTHORNE_.*|MOAB_NOW|KIT_ADAPTER|CORE_HOME|BASE_BRANCH|SPECS_DIR|FUNCNAME|PIPESTATUS|RANDOM|SECONDS|LINENO|OPTIND|OPTARG|REPLY|_'
do_env() {
  local r="$WORK/env/place" KA CWD names v t n=0; local -a args; KA=$(kit_of web)
  { layout both "$r" && ship_copy "$r" ship/decoy DECOY && mkdir -p "$WORK/env/decoy" && put "$WORK/env/decoy" demo DECOY; } > "$WORK/env.log" 2>&1 \
    || { out=$(cat "$WORK/env.log"); bad "setup: env"; return; }
  # Every name the three files set or read, those that T3.4 adds included.
  names=$(grep -ohE '\$\{?[#!]?[A-Za-z_][A-Za-z0-9_]*|[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=' "$CORE/lib/common.sh" "$CORE/lib/status/store.sh" "$CORE/lib/hawthorne/run.sh" \
    | sed -E 's/^\$\{?[#!]?//; s/(\[[^]]*\])?\+?=$//' | sort -u | grep -vxE "$INPUTS")
  out=$(wc -l <<<"$names"); if (( out > 100 )); then ok; else bad "control: the libraries' variables are found"; fi
  printf '%s\n' 'cd "$1" || exit 1' '"$2/bin/kit-status" demo --json; echo "exit $?"' \
    '"$2/bin/hawthorne" questions demo; echo "exit $?"' > "$WORK/env/cmds.sh"
  KIT_ADAPTER="$KA" bash "$WORK/env/cmds.sh" "$r" "$CORE" > "$WORK/env/plain" 2>&1
  eq "control: both commands ran" "$(grep -c '^exit 0$' "$WORK/env/plain")" 2
  for v in 1 ship/decoy refs/heads/ship/decoy "$WORK/env/decoy" "$WORK/env/decoy/demo/plan.md"; do
    n=$((n + 1))
    args=(); while IFS= read -r t; do args+=("$t=$v"); done <<<"$names"
    env "${args[@]}" KIT_ADAPTER="$KA" bash "$WORK/env/cmds.sh" "$r" "$CORE" > "$WORK/env/$n" 2>&1
    same "every variable of the libraries set to '${v#"$WORK"/}' changes nothing" "$WORK/env/$n" "$WORK/env/plain"
  done
}

# ================================================================================================================
# The jobs, two at a time
# ================================================================================================================
JOBS=()
job() {  # job <name> <function> [args...]
  [[ "$1" =~ ${ONLY:-.} ]] || return 0
  local n=$1; shift; JOBS+=("$n")
  while (( $(jobs -rp | wc -l) >= 2 )); do wait -n; done
  (pass=0 fail=0; "$@"; echo "$pass $fail" > "$RES/$n") > "$RES/$n.log" 2>&1 &
}
job fails-ks do_fails ks
job refuse do_refuse
job env do_env
job states-ks do_states ks
job states-hw do_states hw
job fails-hw do_fails hw
job writes do_writes
job repos do_repos
for l in main ship both behind edited base stage stagelog merged nolog linked ws ws-linked; do job "layout-$l" do_layout "$l"; done
wait
for n in "${JOBS[@]}"; do
  cat "$RES/$n.log"
  if [[ -f "$RES/$n" ]] && read -r p f < "$RES/$n"; then pass=$((pass + p)) fail=$((fail + f)); else out="no result"; bad "$n: the job finished"; fi
done
finish
