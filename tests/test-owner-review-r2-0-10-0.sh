#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and markdown
# core-0-10-0-owner, the first review of T3, findings 2 and 4 (D-8 A), on both mocks.
# Finding 2: a task's recorded branch outlives `reset` and `start`, so with a `done` or `reset` in its history, work for it
# on another branch is found by commit subject. Finding 4: a run that began and is no longer current still counts as
# unknown while `current` names an existing run file and a supervisor is alive.
set -uo pipefail
unset HAWTHORNE_RUN KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_NOW MOAB_NOW CORE_HOME REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z OLD=2026-11-12T09:00:00Z STARTED=2026-11-15T00:00:00Z NEW=2026-11-17T09:00:00Z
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
worktree() { WT="$ROOT.wt-$1"; g "$R" worktree add -q -b "$1" "$WT" main; }  # worktree <new branch>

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
TO=()  # the mode that takes the spec, as _owner takes it: another than the record's, or no check is made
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

# ---- Finding 2 ---------------------------------------------------------------------------------------------------------
# again <case> <action>...: T1 goes through those actions by this session, then has a linked worktree on task/T1
again() {
  local c=$1 a; shift
  place "$MOCK" "$c"
  for a in "$@"; do
    case "$a" in
      start-on) st set demo task T1 start --branch task/first ;;
      done-on) st set demo task T1 'done' --branch task/first ;;
      *) st set demo task T1 "$a" ;;
    esac
  done
  worktree task/T1
}
elsewhere() {
  local L="$MOCK finding 2" seq
  # The review's repro B2, then each of the two actions without the other.
  for seq in 'start done-on reset start' 'start done-on start' 'start-on reset start'; do
    # shellcheck disable=SC2086  # the actions are words
    again "f2-${seq// /-}" $seq; commit_in "$WT" 'feat(T1): synthetic' "$NEW"
    refused "$L ($seq)" 1 '(^|[^A-Za-z0-9])T1([^0-9.]|$)' "worktree $WT holds work"
  done
  # Neighbours. With neither in the history, a worktree on another branch is not looked into, as before.
  again plain start-on; commit_in "$WT" 'feat(T1): synthetic' "$NEW"
  passes "$L, neither done nor reset" "$NOTE"
  again other-task start-on; st set demo task T2 start; st set demo task T2 reset; commit_in "$WT" 'feat(T1): synthetic' "$NEW"
  passes "$L, only another task was reset" "$NOTE"
  again no-commit start done-on reset start; commit_in "$WT" 'feat(T2): synthetic' "$NEW"
  passes "$L, no commit for the task" "$NOTE"
  again old-commit start done-on reset start; commit_in "$WT" 'feat(T1): synthetic' "$OLD"
  passes "$L, a commit from before the task started" "$NOTE"
  again merged start done-on reset start; commit_in "$WT" 'feat(T1): synthetic' "$NEW"; g "$R" merge -q --no-ff -m 'Merge task/T1' task/T1
  passes "$L, the commit is in the base" "$NOTE"
  again own-branch start done-on reset start; g "$WT" switch -q -c task/first
  passes "$L, a clean worktree on the recorded branch" "$NOTE"
}

# ---- Finding 4 ---------------------------------------------------------------------------------------------------------
runfile() {  # runfile <id> <jq edit>
  mkdir -p "$H"
  jq -n --arg id "$1" '{schema: 1, id: $id, used_seconds: 0, restarts: 0, segment_started: null, finished_at: null, stop_reason: null}
    | '"$2" > "$H/run-$1.json" || die_setup "write run-$1.json"
}
supervisor() {
  case "$1" in
    alive) printf '%s\n' "$$" > "$H/pid"; touch "$H/alive" ;;
    ticking) printf '%s\n' "$DEAD_PID" > "$H/pid"; touch "$H/alive" ;;
    dead) printf '%s\n' "$DEAD_PID" > "$H/pid"; touch -d "@$(( $(date +%s) - 7200 ))" "$H/alive" ;;
  esac
}
BEGUN='.segment_started = 1795032000 | .used_seconds = 60'
moved_on() {  # moved_on <case>: hawthorne's run is going, and `current` has since moved to a newly prepared one
  place "$MOCK" "$1"
  jq --arg r "$RUN" --arg b "$B" '.owner = {mode: "hawthorne", run: $r, branch: $b, since: "2026-11-14T20:00:00Z"}' "$(sfile)" > "$WORK/s.json" \
    || die_setup "add the record"
  cp "$WORK/s.json" "$(sfile)" || die_setup "write the record"
  runfile "$RUN" "$BEGUN"; runfile "$NEXT" .; printf '%s\n' "$NEXT" > "$H/current"; supervisor alive
}
not_current() {
  local L="$MOCK finding 4" how
  for how in alive ticking; do
    moved_on "f4-$how"; supervisor $how
    refused "$L (supervisor $how)" 2 "$RUN" 'hawthorne stop'
  done
  if [[ "$(id -u)" != 0 ]]; then  # root reads a file whatever its mode
    moved_on f4-pid; rm -f "$H/alive"; chmod 000 "$H/pid"
    refused "$L (can't tell whether a supervisor is alive)" 2 "$RUN"
  fi
  # Neighbours: each still reads as before, so the take goes through (T1 is pending, so there is nothing to say).
  moved_on dead; supervisor dead; passes "$L, the supervisor is dead"
  moved_on nofile; rm -f "$H/run-$NEXT.json"; passes "$L, current names no run file"
  moved_on empty; : > "$H/current"; passes "$L, current is empty"
  moved_on ended; runfile "$RUN" "$BEGUN | .segment_started = null | .finished_at = \"2026-11-15T04:00:00Z\" | .stop_reason = \"budget\""
  passes "$L, the run ended"
  moved_on fresh; runfile "$RUN" .; passes "$L, the run never began"
}

for MOCK in web workspace; do
  TO=(hawthorne "$CLAIM" "" ""); elsewhere
  TO=(moab "$CLAIM" c S3); not_current
done
finish
