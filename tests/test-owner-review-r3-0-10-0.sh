#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and markdown
# core-0-10-0-owner, the stage review's four findings: (1) a begun, unfinished run that names the spec still counts
# when the record has moved to another run; (2) a detached worktree is searched by commit subject after a done or a
# reset; (3) a `&` in a ship branch stays a `&` in the review path; (4) a tag can't stand in for a branch of its name.
# Findings 1 and 2 on both mocks.
set -uo pipefail
unset HAWTHORNE_RUN KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_NOW MOAB_NOW CORE_HOME REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z STARTED=2026-11-15T00:00:00Z NEW=2026-11-17T09:00:00Z
export KIT_STATUS_NOW=$STARTED GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
RUN=20261118T200000Z NEXT=20261119T200000Z CLAIM=20261120T200000Z
DEAD_PID=99999999  # above the largest pid a kernel gives
M="" ROOT="" KA="" R="" WT="" B="" H="" N=0

die_setup() { out="$*"; bad "setup: $*"; finish; exit 1; }
ks() { out=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
st() { ks "$@"; [[ "$rc" == 0 ]] || die_setup "kit-status $*: $out"; }
owner_cmd() { local -x KIT_STATUS_FROM_HAWTHORNE=1; ks _owner "$@"; }
g() { local r=$1; shift; git -C "$r" "$@" >/dev/null 2>&1 || die_setup "git $* in $r"; }
commit_in() {  # commit_in <dir> <subject> <date>
  N=$((N + 1)); printf 'work %s\n' "$N" > "$1/work-$N.txt"; g "$1" add "work-$N.txt"
  GIT_AUTHOR_DATE=$3 GIT_COMMITTER_DATE=$3 git -C "$1" commit -qm "$2" || die_setup "commit in $1"
}

place() {  # place <mock> <case>: the spec demo with T1 and T2 pending, no owner record. R is the repo that gets the work
  local d r
  M=$1 ROOT="$WORK/$2/$1" KA="$CORE/tests/mocks/$1/kit/adapter.conf"
  H="$ROOT/.agent/hawthorne"
  if [[ "$M" == web ]]; then
    new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"; d="$ROOT/docs/specs/demo" R=$ROOT B=ship/demo
  else
    mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$ROOT/src/$r"; done
    d="$ROOT/specs/demo" R="$ROOT/src/pkgb" B=feature/demo
  fi
  mkdir -p "$d"; printf '# Demo\n\nSynthetic.\n' > "$d/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | S | - | - | write the synthetic output |' > "$d/plan.md"
  st init demo --title Demo; st sync demo; st mark demo approved
  if [[ "$M" == web ]]; then g "$ROOT" add .kit docs; g "$ROOT" commit -qm 'docs(demo): spec and plan'; fi
}

sfile() { printf '%s\n' "$ROOT/.agent/status/demo.json"; }
record() {  # record <jq object for .owner>
  jq --arg b "$B" ".owner = ($1 + {branch: \$b, since: \"2026-11-14T20:00:00Z\"})" "$(sfile)" > "$WORK/s.json" || die_setup "add the record"
  cp "$WORK/s.json" "$(sfile)" || die_setup "write the record"
}
TO=()  # the mode that takes the spec, as _owner takes it
check() { owner_cmd check "${TO[@]}" demo "$B" ""; }
refused() {  # refused <label> <check's exit> <regex>...: check, claim and an attended start refuse, and nothing changes
  local l=$1 want=$2 re who; shift 2
  cp "$(sfile)" "$WORK/snap.json" || die_setup "copy the status file"
  for who in check claim start; do
    [[ "$who" != start || "$(jq -r .owner.mode "$(sfile)")" != attended ]] || continue
    case "$who" in
      check) check; code "$l, check: exit $want" "$want" ;;
      claim) owner_cmd claim "${TO[@]}" demo "$B" ""; code "$l, claim: exit 2" 2 ;;
      start) ks set demo task T2 start; code "$l, start: exit 2" 2 ;;
    esac
    for re in "$@"; do has "$l, $who: says it" "$re"; done
    if cmp -s "$WORK/snap.json" "$(sfile)"; then ok; else bad "$l, $who: the status file is as before"; fi
  done
}
passes() {  # passes <label> [<note regex>]: check is clear, with that note or with nothing to say
  check; code "$1: exit 0" 0
  if [[ -n "${2:-}" ]]; then has "$1: the note" "$2"; else eq "$1: says nothing" "$out" ""; fi
}
NOTE='^note: demo T1 was in progress, with no work for it in a worktree$'

# ---- Finding 1 ---------------------------------------------------------------------------------------------------------
runfile() {  # runfile <id> <jq edit>: a run of demo
  mkdir -p "$H"
  jq -n --arg id "$1" '{schema: 1, id: $id, used_seconds: 0, restarts: 0, segment_started: null, finished_at: null, stop_reason: null,
      specs: [{slug: "demo"}]} | '"$2" > "$H/run-$1.json" || die_setup "write run-$1.json"
}
supervisor() {
  case "$1" in
    alive) printf '%s\n' "$$" > "$H/pid"; touch "$H/alive" ;;
    ticking) printf '%s\n' "$DEAD_PID" > "$H/pid"; touch "$H/alive" ;;
    dead) printf '%s\n' "$DEAD_PID" > "$H/pid"; touch -d "@$(( $(date +%s) - 7200 ))" "$H/alive" ;;
  esac
}
BEGUN='.segment_started = 1795032000 | .used_seconds = 60'
again_init() {  # again_init <case>: hawthorne's run is going; a second init of demo has moved the record to a prepared run
  place "$MOCK" "$1"
  record "{mode: \"hawthorne\", run: \"$NEXT\"}"
  runfile "$RUN" "$BEGUN"; runfile "$NEXT" .; printf '%s\n' "$NEXT" > "$H/current"; supervisor alive
}
other_runs() {
  local L="$MOCK finding 1" how real_find
  for how in alive ticking; do
    again_init "f1-$how"; supervisor $how
    refused "$L (supervisor $how)" 2 "$RUN" 'hawthorne stop'
  done
  again_init f1-moab; runfile "$RUN" "$BEGUN | .campaign = {name: \"camp\", stage: \"S1\"}"
  refused "$L (a campaign's run)" 2 "$RUN" 'moab stop camp'
  again_init f1-restarts; runfile "$RUN" '.restarts = 1'
  refused "$L (only restarted)" 2 "$RUN"
  again_init f1-attended; record '{mode: "attended"}'
  refused "$L (the record says attended)" 2 "$RUN" 'hawthorne stop'
  again_init f1-damaged; printf '{\n' > "$H/run-$RUN.json"
  refused "$L (a damaged run file, supervisor alive)" 2 "$RUN" 'hawthorne stop'
  if [[ "$(id -u)" != 0 ]]; then  # root reads a file whatever its mode
    again_init f1-pid; rm -f "$H/alive"; chmod 000 "$H/pid"
    refused "$L (can't tell whether a supervisor is alive)" 2 "$RUN"
  fi
  again_init f1-find; supervisor dead
  real_find=$(command -v find) || die_setup "no find"
  printf '#!/usr/bin/env bash\n[[ "$*" != *run-* ]] || exit 1\nexec %q "$@"\n' "$real_find" > "$WORK/bin/find"
  chmod +x "$WORK/bin/find"
  check; code "$L, the run files can't be listed: exit 2" 2
  has "$L, the run files can't be listed: says it" "can't be listed"
  rm -f "$WORK/bin/find"
  # Neighbours.
  again_init f1-dead; supervisor dead; passes "$L, the supervisor is dead"
  again_init f1-old; printf '{\n' > "$H/run-$RUN.json"; supervisor dead; passes "$L, an old damaged file, no supervisor"
  again_init f1-ended; runfile "$RUN" "$BEGUN | .finished_at = \"2026-11-15T04:00:00Z\" | .stop_reason = \"budget\""
  passes "$L, the other run ended"
  again_init f1-spec; runfile "$RUN" "$BEGUN | .specs = [{slug: \"demo-two\"}]"; passes "$L, the other run is another spec's"
  again_init f1-fresh; runfile "$RUN" .; passes "$L, the other run never began"
  again_init f1-own; record "{mode: \"hawthorne\", run: \"$RUN\"}"; printf '%s\n' "$RUN" > "$H/current"
  check; code "$L, the record's own run is live: still a conflict" 1
  again_init f1-same; TO=(hawthorne "$CLAIM" "" ""); passes "$L, the same mode"
}

# ---- Finding 2 ---------------------------------------------------------------------------------------------------------
# detached <case> <action>...: T1 goes through those actions by this session, then has a detached worktree
detached() {
  local c=$1 a; shift
  place "$MOCK" "$c"
  for a in "$@"; do
    case "$a" in
      start-on) st set demo task T1 start --branch task/first ;;
      done-on) st set demo task T1 'done' --branch task/first ;;
      *) st set demo task T1 "$a" ;;
    esac
  done
  WT="$ROOT.wt"; g "$R" worktree add -q --detach "$WT" main
}
detached_head() {
  local L="$MOCK finding 2" first
  for first in gone there; do
    detached "f2-$first" start done-on reset start; [[ $first == gone ]] || g "$R" branch task/first main
    commit_in "$WT" 'feat(T1): synthetic' "$NEW"
    refused "$L (the recorded branch is $first)" 1 '(^|[^A-Za-z0-9])T1([^0-9.]|$)' "worktree $WT holds work"
    # A branch holds the commit and HEAD is still detached, as after `git switch --detach`.
    g "$WT" branch task/T1; refused "$L (on a branch too, recorded $first)" 1 "worktree $WT holds work"
  done
  detached f2-plain start-on; g "$R" branch task/first main; commit_in "$WT" 'feat(T1): synthetic' "$NEW"
  passes "$L, neither done nor reset" "$NOTE"
  detached f2-none start done-on reset start; g "$R" branch task/first main; commit_in "$WT" 'feat(T2): synthetic' "$NEW"
  passes "$L, no commit for the task" "$NOTE"
  detached f2-merged start done-on reset start; g "$R" branch task/first main; commit_in "$WT" 'feat(T1): synthetic' "$NEW"
  g "$WT" branch task/T1; g "$R" merge -q --no-ff -m 'Merge task/T1' task/T1
  passes "$L, the commit is in the base" "$NOTE"
}

for MOCK in web workspace; do
  TO=(moab "$CLAIM" c S3); other_runs
  TO=(hawthorne "$CLAIM" "" ""); detached_head
done

# ---- Finding 3 ---------------------------------------------------------------------------------------------------------
# The function alone: a whole run per case would add nothing to what it answers.
fn=$(sed -n '/^hw_review_path() {/,/^}/p' "$CORE/lib/hawthorne/run.sh") || die_setup "read hw_review_path"
[[ -n "$fn" ]] || die_setup "hw_review_path not found"
review_of() {  # review_of <slug> <ship>
  out=$(MAIN="$WORK/f3" bash -c 'ka_get() { printf "%s\n" ".agent/review/{slug}/{branch}.md"; }'$'\n'"$fn"$'\n''hw_review_path "$1" "$2"' _ "$1" "$2" 2>&1)
}
mkdir -p "$WORK/f3/.agent/review/alpha/ship"
review_of alpha 'ship/a&b'; eq "finding 3: a & in the branch, no file" "$out" '.agent/review/alpha/ship/a&b.md'
printf 'approve\n' > "$WORK/f3/.agent/review/alpha/ship/a&b.md"
review_of alpha 'ship/a&b'; eq "finding 3: a & in the branch, the file is there" "$out" '.agent/review/alpha/ship/a&b.md'
review_of 'a&b' ship/plain; eq "finding 3: a & in the slug" "$out" '.agent/review/a&b/ship/plain.md'
review_of alpha ship/plain; eq "finding 3: a plain branch" "$out" .agent/review/alpha/ship/plain.md

# ---- Finding 4 ---------------------------------------------------------------------------------------------------------
brief() {  # brief <question>
  printf '%s\n' "### D-0: $1  [blocks: T1]  [reversible: yes]" \
    '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
    '**Options:**' '  A. the first option — cheap, nothing ruled out' '  B. the second option — dearer, nothing ruled out' \
    '**Recommendation:** A because it is cheaper. Confidence: high.' \
    '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
    '**Timeline impact:** none.' > "$WORK/brief.md"
}
logged() {  # logged <case> <branch>: that branch alone holds decisions.md, with one decision; the checkout is on main
  place web "$1"
  g "$ROOT" switch -q -c "$2"; brief 'Which synthetic reader comes first?'
  st decision add demo --file "$WORK/brief.md" --by test-writer
  g "$ROOT" add docs; g "$ROOT" commit -qm 'docs(demo): decision'; g "$ROOT" switch -q main
}
STAGE=ship/c-s2-demo
guarded() {  # guarded <label> <branch>: with a tag of the branch's name on main, the log is read from the branch
  ks decision list demo; code "$1, list: exit 0" 0; has "$1: list reads the branch's log" 'Which synthetic reader comes first'
  brief 'Which synthetic colour comes first?'
  ks decision add demo --file "$WORK/brief.md" --by test-writer; code "$1, add: refused" 2
  has "$1: names the branch" "git switch $2"
  if [[ -e "$ROOT/docs/specs/demo/decisions.md" ]]; then bad "$1: no second log"; else ok; fi
}
logged f4-stage "$STAGE"; B=$STAGE; record '{mode: "moab", run: "'"$RUN"'", campaign: "c", stage: "S2"}'
guarded "finding 4, no tag" "$STAGE"
g "$ROOT" tag "$STAGE" main; guarded "finding 4, a tag of the stage branch's name" "$STAGE"
# <prefix><slug> holds the unmerged log and the owner's branch has none: that older branch is the live one.
logged f4-older ship/demo; g "$ROOT" branch "$STAGE" main; B=$STAGE; record '{mode: "moab", run: "'"$RUN"'", campaign: "c", stage: "S2"}'
g "$ROOT" tag ship/demo main; guarded "finding 4, a tag of the older branch's name" ship/demo
finish
