#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and jq programs
# core-0-10-0-owner T2 (R1, R3, R4, R5, R10, R16; D-1 A, D-2 A): which mode has a spec, as the status file records it.
# On scratch places for both mocks (mocks/web, one repo with prefix ship/; mocks/workspace, repos src/pkga and src/pkgb
# with prefix feature/). The refusals of a take-over are in test-owner-conflict-0-10-0.sh, whose header specifies the
# internal entry `_owner check|claim` that both files call.
# Red before T2:
# - R1, R3, R5: the first `set demo task <id> start` outside a run records attended, on <prefix>demo, since now, and adds
#   one history entry {what: owner, from: null, to: attended}. A second start adds neither.
# - R5, R10: a start on a spec another mode has takes it, with both modes in the history; `_owner claim` does the same
#   for hawthorne and moab, with the run, campaign and stage, for several specs at once, each on its own branch.
# - what a claim prints is what it recorded, though the owner's branch is cached per process (store.sh, owner_branch).
# - `_owner claim` is all or none: a refused spec, or a write that fails, leaves every status file byte for byte.
# - a milestone with a `done when` isn't reached by an owner entry in the history.
# Green before and after:
# - R4: with HAWTHORNE_RUN or KIT_STATUS_FROM_HAWTHORNE set, a start neither claims nor is refused.
# - R16: no other write claims or drops a record; a start that fails claims nothing; `_owner` without its variable exits 2
#   and writes nothing; --help doesn't name it.
# - T1's failure paths: `decision add` and `answer` refuse, writing nothing, when the record or git can't be read.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z NOW=2026-11-20T09:00:00Z LATER=2026-11-21T09:00:00Z
export KIT_STATUS_NOW=$NOW GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
RUN1=20261118T200000Z RUN2=20261119T200000Z

M="" ROOT="" KA="" PREFIX="" SPECS="" B="" S=""
declare -a REPOS=()
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
ks() {  # ks <args...>: kit-status in $ROOT; stdout and stderr in $out, the exit in $rc
  out=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (%s)\n%s\nexit %s\n' "$*" "$ROOT" "$out" "$rc"; fi
  return 0
}
owner_cmd() { local -x KIT_STATUS_FROM_HAWTHORNE=1; ks _owner "$@"; }  # owner_cmd <check|claim> <args...>
st() {  # st <args...>: a kit-status write the setup needs, on SETUP's date
  local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $* in $ROOT: $o"
}
spec() {  # spec <slug>: an approved spec with three pending tasks
  local d="$ROOT/$SPECS/$1"
  mkdir -p "$d"; printf '# Demo %s\n\nSynthetic.\n' "$1" > "$d/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | S | - | - | write the synthetic output |' \
    '| T3 | S | - | - | show the synthetic total |' > "$d/plan.md"
  st init "$1" --title "Demo $1"; st sync "$1"; st mark "$1" approved
}
place() {  # place <mock> <name>: a fresh place with the approved spec demo, committed on main where the mock tracks specs
  local r
  M=$1; ROOT="$WORK/$2/$1"
  KA="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then
    PREFIX=ship/ SPECS=docs/specs
    new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"; REPOS=("$ROOT")
  else
    PREFIX=feature/ SPECS=specs
    mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb")
    for r in "${REPOS[@]}"; do new_git "$r"; done
  fi
  B="${PREFIX}demo" S="${PREFIX}c-s2-demo"
  spec demo
  if [[ "$M" == web ]]; then git -C "$ROOT" add .kit docs; git -C "$ROOT" commit -qm 'docs(demo): spec and plan' || setup_bad "commit the spec"; fi
}
sfile() { printf '%s\n' "$ROOT/.agent/status/${1:-demo}.json"; }
sq() { jq -c "$1" "$(sfile "${2:-demo}")" 2>&1; }  # sq <jq program> [<slug>]: a value of the status file
edit_status() {  # edit_status <jq args...>: demo's status file through jq
  jq "$@" "$(sfile)" > "$WORK/edit.json" || setup_bad "edit the status file"
  cp "$WORK/edit.json" "$(sfile)" || setup_bad "write the status file"
}
own() {  # own <mode> <branch>: demo's record, in design.md's shape
  edit_status --arg m "$1" --arg b "$2" --arg r "$RUN1" '.owner = ({mode: $m} + (if $m == "attended" then {} else {run: $r} end)
    + (if $m == "moab" then {campaign: "c", stage: "S2"} else {} end) + {branch: $b, since: "2026-11-18T20:00:00Z"})'
}
live_run() {  # live_run <id>: a run in the middle of a session, whose supervisor is this test's shell
  local h="$ROOT/.agent/hawthorne"; mkdir -p "$h"
  jq -n --arg id "$1" --arg b "$S" '{schema: 1, id: $id, created: "2026-11-18T20:00:00Z", base: "main", campaign: null, budget_seconds: 28800,
    used_seconds: 60, specs: [{slug: "demo", ship: $b, from: null, finished: false}], tasks: [], stop_reason: null, finished_at: null,
    segment_started: 1795032000, restarts: 0, log: []}' > "$h/run-$1.json" || setup_bad "write run-$1.json"
  printf '%s\n' "$1" > "$h/current"; printf '%s\n' "$$" > "$h/pid"; touch "$h/alive"
}
lit() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }  # lit <label> <text>
nolit() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
snap() { cp "$(sfile "${1:-demo}")" "$WORK/snap-${1:-demo}" || setup_bad "copy the status file"; }
unchanged() {  # unchanged <label> [<slug>]: the status file is snap's copy, byte for byte
  if cmp -s "$WORK/snap-${2:-demo}" "$(sfile "${2:-demo}")"; then ok
  else out=$(diff "$WORK/snap-${2:-demo}" "$(sfile "${2:-demo}")"); bad "$1: the status file is byte for byte as before"; fi
}
nolock() { if [[ -e "$ROOT/.agent/status/.lock" ]]; then bad "$1: no lock is left"; else ok; fi; }
OWNERS='[.history[] | select(.what == "owner") | [.from, .to]]'
WHO='.owner | [.mode, .branch, .since, .run // null, .campaign // null, .stage // null]'

# A git that fails only the call named by STUB_GIT_FAIL, an extended regex over its arguments.
REAL_GIT=$(command -v git) || setup_bad "no git"
mkdir -p "$WORK/stub"
printf '%s\n' '#!/usr/bin/env bash' 'if [[ -n "${STUB_GIT_FAIL:-}" && " $* " =~ $STUB_GIT_FAIL ]]; then' \
  '  printf "%s\n" "$*" >> "$STUB_GIT_LOG"; echo "fatal: synthetic failure" >&2; exit 128' 'fi' "exec '$REAL_GIT' \"\$@\"" > "$WORK/stub/git"
# An mv that can't write the file named by STUB_MV_FAIL.
printf '%s\n' '#!/usr/bin/env bash' 'if [[ -n "${STUB_MV_FAIL:-}" && "${!#}" == *"$STUB_MV_FAIL" ]]; then echo "mv: synthetic failure" >&2; exit 1; fi' \
  "exec '$(command -v mv)' \"\$@\"" > "$WORK/stub/mv"
chmod +x "$WORK/stub/git" "$WORK/stub/mv"
export STUB_GIT_LOG="$WORK/stub/failed.log"

for MOCK in web workspace; do
  # ==============================================================================================================
  # R1, R3, R5: the first attended start
  # ==============================================================================================================
  place "$MOCK" first
  L="$M R3 (no record)"
  eq "$L: control: init, sync and mark leave no record" "$(sq 'has("owner")')" false
  ks set demo task T1 start --owner synthetic-agent
  code "$L: start exits 0" 0
  eq "$L: attended has it, on $B, since now, with no run" "$(sq "$WHO")" "[\"attended\",\"$B\",\"$NOW\",null,null,null]"
  eq "$L: one history entry, from null" "$(sq "$OWNERS")" '[[null,"attended"]]'
  eq "$L: the entry has its time and writer" "$(sq '.history[] | select(.what == "owner") | [.at, (.by | type)]')" "[\"$NOW\",\"string\"]"
  eq "$L: the task started and the phase moved, as on 0.9.1" "$(sq '[.phase, .tasks[0].status, .tasks[0].started, .tasks[0].owner]')" \
    "[\"in-progress\",\"in_progress\",\"$NOW\",\"synthetic-agent\"]"
  was=$(sq .owner)
  KIT_STATUS_NOW=$LATER ks set demo task T2 start
  code "$L, a second start: exits 0" 0
  KIT_STATUS_NOW=$LATER ks set demo task T1 start
  eq "$L, two more starts: the record is the first one's" "$(sq .owner)" "$was"
  eq "$L, two more starts: still one history entry" "$(sq "$OWNERS")" '[[null,"attended"]]'
  nolock "$L"
  ks demo --json; code "$L: demo --json still reads the file" 0

  # R16: nothing else claims, or drops a record.
  place "$MOCK" others
  L="$M R16"
  for a in 'set demo task T1 done' 'set demo task T2 block --reason synthetic' 'set demo task T2 unblock' 'set demo task T1 reset' \
    'set demo phase review' 'set demo stages a,b' 'set demo link review .agent/review/x.md' 'sync demo' 'mark demo phase in-progress' 'init demo'; do
    # shellcheck disable=SC2086  # $a is the command's words
    ks $a; code "$L: $a exits 0" 0
    eq "$L: $a doesn't claim" "$(sq 'has("owner")')" false
  done
  own moab "$S"; was=$(sq .owner)
  for a in 'set demo task T1 done' 'set demo task T1 reset' 'set demo phase in-progress' 'sync demo' 'mark demo phase in-progress' 'init demo'; do
    # shellcheck disable=SC2086
    ks $a; code "$L (moab has it): $a exits 0" 0
    eq "$L (moab has it): $a keeps the record" "$(sq .owner)" "$was"
  done
  eq "$L: no history entry either" "$(sq "$OWNERS")" '[]'

  # A start that fails claims nothing.
  place "$MOCK" failed-start
  snap
  for a in 'T9 start' 'T1 start --nonsense' 'T1 start --at yesterday' 'T1 begin'; do
    # shellcheck disable=SC2086
    ks set demo task $a; code "$M R3 (set demo task $a): exit 2" 2
    unchanged "$M R3 (set demo task $a)"
  done

  # ==============================================================================================================
  # R4: a run's scripts and its lead
  # ==============================================================================================================
  for v in HAWTHORNE_RUN KIT_STATUS_FROM_HAWTHORNE; do
    place "$MOCK" "in-run-$v"
    val=1; [[ "$v" == HAWTHORNE_RUN ]] && val=$RUN1
    L="$M R4 ($v set)"
    export "$v=$val"
    ks set demo task T1 start; code "$L, no record: start exits 0" 0
    eq "$L, no record: no claim" "$(sq '[has("owner"), .tasks[0].status]')" '[false,"in_progress"]'
    eq "$L, no record: no history entry" "$(sq "$OWNERS")" '[]'
    own moab "$S"; live_run "$RUN1"; was=$(sq .owner)
    for a in 'T2 start' 'T2 done' 'T3 start' 'T3 block --reason synthetic'; do
      # shellcheck disable=SC2086
      ks set demo task $a; code "$L, moab's live run: $a exits 0" 0
      eq "$L, moab's live run: $a keeps the owner" "$(sq .owner)" "$was"
    done
    eq "$L, moab's live run: no history entry" "$(sq "$OWNERS")" '[]'
    unset "$v"
  done

  # ==============================================================================================================
  # The internal entry is the run's only
  # ==============================================================================================================
  place "$MOCK" entry
  own attended "$B"; snap
  L="$M _owner without its variable"
  for a in check claim; do
    ks _owner "$a" hawthorne "$RUN2" "" "" demo "$B" ""; code "$L: $a exits 2" 2
    unchanged "$L: $a"
    HAWTHORNE_RUN=$RUN2 ks _owner "$a" hawthorne "$RUN2" "" "" demo "$B" ""; code "$L, HAWTHORNE_RUN set: $a exits 2" 2
    KIT_STATUS_FROM_HAWTHORNE='' ks _owner "$a" hawthorne "$RUN2" "" "" demo "$B" ""; code "$L, the variable empty: $a exits 2" 2
    unchanged "$L: $a, again"
  done
  ks --help; code "$M: --help exits 0" 0
  nolit "$M: --help doesn't name _owner" _owner
  nolit "$M: --help doesn't name its variable" KIT_STATUS_FROM_HAWTHORNE
  # Wrong arguments, with the variable. The control shows that the right ones pass.
  L="$M _owner, wrong arguments"
  owner_cmd check hawthorne "$RUN2" "" "" demo "$B" ""; code "$L: control: the right ones exit 0" 0
  for a in check claim; do
    owner_cmd "$a"; code "$L: $a alone" 2
    owner_cmd "$a" hawthorne "$RUN2" "" ""; code "$L: $a, no spec" 2
    owner_cmd "$a" hawthorne "$RUN2" "" "" demo "$B"; code "$L: $a, a spec without its start" 2
    owner_cmd "$a" attended "" "" "" demo "$B" ""; code "$L: $a, mode attended" 2
    owner_cmd "$a" nonsense "$RUN2" "" "" demo "$B" ""; code "$L: $a, an unknown mode" 2
    owner_cmd "$a" moab "$RUN2" "" S2 demo "$B" ""; code "$L: $a, moab without a campaign" 2
    owner_cmd "$a" hawthorne "$RUN2" "" "" nosuch "${PREFIX}nosuch" ""; code "$L: $a, a spec with no status file" 2
  done
  owner_cmd claim hawthorne "" "" "" demo "$B" ""; code "$L: claim, no run id" 2
  owner_cmd claim moab "$RUN2" c "" demo "$B" ""; code "$L: claim, moab without a stage" 2
  owner_cmd nonsense hawthorne "$RUN2" "" "" demo "$B" ""; code "$L: neither check nor claim" 2
  unchanged "$L"

  # ==============================================================================================================
  # R1, R5, R10: runs claim, and a spec changes hands
  # ==============================================================================================================
  place "$MOCK" claim
  spec other; spec third
  L="$M R1 (claim)"
  snap other
  owner_cmd claim hawthorne "$RUN1" "" "" demo "$B" ""
  code "$L, hawthorne, no record: exit 0" 0
  eq "$L, hawthorne: the record" "$(sq "$WHO")" "[\"hawthorne\",\"$B\",\"$NOW\",\"$RUN1\",null,null]"
  eq "$L, hawthorne: the history" "$(sq "$OWNERS")" '[[null,"hawthorne"]]'
  unchanged "$L: a spec it doesn't name" other
  nolock "$L"
  st set other task T1 start  # attended takes other, so the two specs below come from different modes
  KIT_STATUS_NOW=$LATER owner_cmd claim moab "$RUN2" c S2 demo "$S" "" other "${PREFIX}c-s2-other" "" third "${PREFIX}c-s2-third" "$S"
  code "$L, moab, three specs: exit 0" 0
  CLAIMED=$out
  for s in demo other third; do
    eq "$L, moab, three specs: $s has its own branch" "$(sq "$WHO" "$s")" "[\"moab\",\"${PREFIX}c-s2-$s\",\"$LATER\",\"$RUN2\",\"c\",\"S2\"]"
    # What a claim prints agrees with what it wrote.
    out=$CLAIMED; has "$L, moab, three specs: a line has $s and its new branch" "^$s: .*${PREFIX}c-s2-$s( |\$)"
  done
  out=$CLAIMED; hasnt "$L, moab, three specs: no line has demo's old branch" "$B( |\$)"
  eq "$L: demo's history has both changes" "$(sq "$OWNERS")" '[[null,"hawthorne"],["hawthorne","moab"]]'
  eq "$L: other's history has the mode it came from" "$(sq "$OWNERS" other)" '[[null,"attended"],["attended","moab"]]'
  eq "$L: third had no owner" "$(sq "$OWNERS" third)" '[[null,"moab"]]'
  eq "$L: no task or phase changed" "$(sq '[.phase, .tasks[].status]')" '["approved","pending","pending","pending"]'

  # The user takes it back: the run has no file any more. The stage's branch exists, so a branch read before the claim
  # differs from the one after it.
  for r in "${REPOS[@]}"; do git -C "$r" branch "$S" main || setup_bad "branch $S in $r"; git -C "$r" branch "$B" main; done
  ks demo --json; eq "$M: control: before it, the review path is the stage's" "$(jq -r .review.path <<<"$out" 2>&1)" ".agent/review/$S.md"
  ks set demo task T1 start
  code "$M R10 (attended takes it back): exit 0" 0
  nolit "$M R10 (attended takes it back): the output doesn't name the old branch" "$S"
  eq "$M R10 (attended takes it back): the record, with nothing left of the run" "$(sq "$WHO")" "[\"attended\",\"$B\",\"$NOW\",null,null,null]"
  eq "$M R10 (attended takes it back): the history" "$(sq "$OWNERS")" '[[null,"hawthorne"],["hawthorne","moab"],["moab","attended"]]'
  ks demo --json; eq "$M R10 (attended takes it back): the review path follows" "$(jq -r .review.path <<<"$out" 2>&1)" ".agent/review/$B.md"

  # The same run mode again: the record names the new run and its branch.
  owner_cmd claim moab "$RUN1" c S1 demo "${PREFIX}c-s1-demo" ""
  owner_cmd claim moab "$RUN2" c S2 demo "$S" ""
  code "$L, moab again: exit 0" 0
  eq "$L, moab again: the record is the new run's" "$(sq "$WHO")" "[\"moab\",\"$S\",\"$NOW\",\"$RUN2\",\"c\",\"S2\"]"

  # ==============================================================================================================
  # A claim is all or none
  # ==============================================================================================================
  place "$MOCK" atomic
  spec other; spec third
  L="$M claim, all or none"
  own moab "$S"; live_run "$RUN1"
  snap demo; snap other; snap third
  owner_cmd claim hawthorne "$RUN2" "" "" other "${PREFIX}other" "" demo "$B" "" third "${PREFIX}third" ""
  code "$L (the second is refused): exit 2" 2
  has "$L (the second is refused): the message names it" '(^|[^/A-Za-z-])demo([^A-Za-z-]|$)'
  for s in other demo third; do unchanged "$L (the second is refused), $s" "$s"; done
  nolock "$L (the second is refused)"
  rm -rf "$ROOT/.agent/hawthorne"
  PATH="$WORK/stub:$PATH" STUB_MV_FAIL=/demo.json owner_cmd claim hawthorne "$RUN2" "" "" other "${PREFIX}other" "" demo "$B" "" third "${PREFIX}third" ""
  code "$L (the second can't be written): exit 2" 2
  for s in other demo third; do unchanged "$L (the second can't be written), $s" "$s"; done
  nolock "$L (the second can't be written)"
  eq "$L: only the status files are left" "$(cd "$ROOT/.agent/status" && find . -type f | sort | paste -sd' ')" './demo.json ./other.json ./third.json'
  owner_cmd claim hawthorne "$RUN2" "" "" other "${PREFIX}other" "" demo "$B" "" third "${PREFIX}third" ""
  code "$L: control: with neither, exit 0" 0
  # The attended claim and the task's start are one write.
  place "$MOCK" atomic-start
  snap
  PATH="$WORK/stub:$PATH" STUB_MV_FAIL=/demo.json ks set demo task T1 start
  code "$M R3 (the status file can't be written): exit 2" 2
  unchanged "$M R3 (the status file can't be written)"

  # ==============================================================================================================
  # A milestone's done-when, from the history
  # ==============================================================================================================
  # `to` is a mode here, which isn't a phase, so only a done-when of the first phase shows it. The owner entry comes
  # first, as in a file whose earlier history was cut.
  place "$MOCK" milestone
  L="$M (a milestone done when drafting)"
  edit_status '.milestones = [{id: "M1", name: "Synthetic start", target: null, done_at: null, done_when: "drafting"}]
    | .history = [{at: "2026-11-11T09:00:00Z", by: "set", what: "phase", to: "drafting"}]'
  ks demo --json; eq "$L: control: reached by the phase entry" "$(jq -c '.milestones[0].done_at' <<<"$out" 2>&1)" '"2026-11-11T09:00:00Z"'
  edit_status '.history = [{at: "2026-11-10T09:00:00Z", by: "set", what: "owner", from: null, to: "moab"}] + .history'
  ks demo --json; eq "$L: the owner entry before it doesn't count" "$(jq -c '.milestones[0].done_at' <<<"$out" 2>&1)" '"2026-11-11T09:00:00Z"'
  edit_status '.history |= map(select(.what == "owner"))'
  ks demo --json; eq "$L: an owner entry alone doesn't reach it" "$(jq -c '.milestones[0].done_at' <<<"$out" 2>&1)" null
done

# ================================================================================================================
# T1's failure paths, web (a workspace's log is one plain file, so its guard asks nothing)
# ================================================================================================================
place web guard
printf '%s\n' '### D-0: Which synthetic reader comes first?  [blocks: merge]  [reversible: yes]' \
  '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
  '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
  '**Recommendation:** A because it is cheaper. Confidence: high.' \
  '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
  '**Timeline impact:** none.' > "$WORK/brief.md"
printf 'A, the first one.\n' > "$WORK/answer.md"
st decision add demo --file "$WORK/brief.md" --by test-writer
git -C "$ROOT" add docs; git -C "$ROOT" commit -qm 'docs(demo): D-1' || setup_bad "commit D-1"
# The stage's branch has a commit main doesn't, and holds decisions.md.
git -C "$ROOT" checkout -q -b "$S" || setup_bad "checkout -b $S"
printf 'synthetic\n' > "$ROOT/work.txt"; git -C "$ROOT" add work.txt; git -C "$ROOT" commit -qm 'feat(T1): synthetic' || setup_bad "commit on $S"
git -C "$ROOT" checkout -q main || setup_bad "checkout main"
own moab "$S"; cp "$(sfile)" "$WORK/good.json"
LOG="$ROOT/$SPECS/demo/decisions.md"; cp "$LOG" "$WORK/log.md"
guard_refuses() {  # guard_refuses <label>: add and answer exit 2, with the log and the status file as they are
  local c; snap
  for c in add answer; do
    if [[ "$c" == add ]]; then ks decision add demo --file "$WORK/brief.md" --by test-writer
    else ks decision answer demo D-1 --status decided --answer-file "$WORK/answer.md"; fi
    code "web decision $c ($1): exit 2" 2
    if cmp -s "$WORK/log.md" "$LOG"; then ok; else out=$(diff "$WORK/log.md" "$LOG"); bad "web decision $c ($1): the log is unchanged"; cp "$WORK/log.md" "$LOG"; fi
    unchanged "web decision $c ($1)"
  done
}
guard_refuses "control: the stage's branch holds the log"
lit "web decision (control): the message names $S" "$S"
printf 'not json\n' > "$(sfile)"; guard_refuses "the status file isn't JSON"
: > "$(sfile)"; guard_refuses "the status file is empty"
for o in '"moab"' '["moab"]' '{"mode": "moab"}' '{"mode": "moab", "branch": 7}' 'true'; do
  jq --argjson o "$o" '.owner = $o' "$WORK/good.json" > "$(sfile)" || setup_bad "write a damaged record"
  guard_refuses "owner is $o"
done
cp "$WORK/good.json" "$(sfile)"
SAVED=$PATH
for f in for-each-ref ls-tree; do
  : > "$STUB_GIT_LOG"
  export PATH="$WORK/stub:$SAVED" STUB_GIT_FAIL=" $f "
  guard_refuses "git $f fails"
  export PATH=$SAVED; unset STUB_GIT_FAIL
  out=$(cat "$STUB_GIT_LOG"); lit "web decision (git $f fails): control: the guard made that call" "$f"
done
# With the branch gone, the same commands go through: it was the failures that stopped them.
git -C "$ROOT" branch -qD "$S" || setup_bad "delete $S"
ks decision answer demo D-1 --status decided --answer-file "$WORK/answer.md"; code "web decision answer (control: no such branch): exit 0" 0

finish
