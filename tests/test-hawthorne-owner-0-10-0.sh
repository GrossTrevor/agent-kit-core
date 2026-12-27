#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and Markdown backticks
# core-0-10-0-owner T3 (R2, R4, R6, R9, R10, R19): `hawthorne init` takes each of its specs for the run, all or none. On
# scratch copies of both mocks (web: one repo, prefix ship/; workspace: src/pkga and src/pkgb, prefix feature/), under
# tests/lib.sh's HOME, the core by path. The record's shape is design.md's; which take-over is a conflict is
# test-owner-conflict-0-10-0.sh's subject, so here each kind is tried once, through init.
# - R2: init records `hawthorne`, or `moab` with the campaign and stage, with the run's id and the ship branch the run
#   file has for that spec, --ship and --from included. Nothing else in the status file changes, and no other spec's.
# - R9, R19: work in a linked worktree (in the workspace, in the second repo) or a live run refuses init with exit 2, every
#   file as before, `current` absent or as it was. Of two specs with the second refused, the first isn't claimed. The work
#   counts as merged when the run's own start holds it: the existing --ship branch, or --from.
# - A git failure while init looks at a done task's branch, or at the start, refuses init (0.9.1 read it as merged).
# - R10: a task in progress with no worktree is named, and init goes ahead.
# - R6: a claim that fails after the run file was written leaves no run, `current` as it was, and every status file as before.
# - A stage after an unmerged stage of the same campaign goes ahead, and the record moves to the new run and branch.
# - R4: `hawthorne task ... start|done` and `spec ... done` leave the owner and its history alone, with HAWTHORNE_RUN or
#   without. The mark hawthorne puts on its kit-status calls doesn't reach the verify command.
# Refusals are checked by exit code, files, and the names in the message, not by its sentences.
# Synthetic data only. No session is started. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW KIT_STATUS_FROM_HAWTHORNE GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help), the kits' verify commands, and a git and an mv that can fail ---------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub" VERIFY_LOG="$WORK/verify.log" FAIL_LOG="$WORK/failed.log"
REAL_GIT=$(command -v git) REAL_MV=$(command -v mv)
export REAL_GIT REAL_MV
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/failing"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
cat > "$WORK/bin/mock-verify" <<'EOF'
#!/usr/bin/env bash
echo "mark=${KIT_STATUS_FROM_HAWTHORNE:-none}" >> "$VERIFY_LOG"
echo "VERIFY ${1:-fast}: PASS (1 steps)"
EOF
cat > "$WORK/bin/ws-verify" <<'EOF'
#!/usr/bin/env bash
echo "mark=${KIT_STATUS_FROM_HAWTHORNE:-none}" >> "$VERIFY_LOG"
echo "ws-verify ${1:-quick}: OK (2 repos)"
EOF
# Fails a question about whether branch $FAIL_REF exists, in a repo whose path ends in $FAIL_IN. Everything else is git's.
cat > "$WORK/failing/git" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${FAIL_REF:-}" && "${1:-}" == -C && "${2:-}" == *"${FAIL_IN:-}" ]]; then
  case "${3:-}" in rev-parse|for-each-ref|show-ref)
    for a in "${@:4}"; do
      if [[ "$a" == "refs/heads/$FAIL_REF" || "$a" == "refs/heads/$FAIL_REF^{commit}" ]]; then
        echo "git $*" >> "$FAIL_LOG"; echo "fatal: synthetic failure" >&2; exit 128
      fi
    done ;;
  esac
fi
exec "$REAL_GIT" "$@"
EOF
# Can't write the status file of spec $FAIL_STATUS.
cat > "$WORK/failing/mv" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${FAIL_STATUS:-}" && "${!#}" == */.agent/status/"$FAIL_STATUS".json ]]; then
  echo "mv $*" >> "$FAIL_LOG"; echo "mv: synthetic failure" >&2; exit 1
fi
exec "$REAL_MV" "$@"
EOF
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" "$WORK/failing/git" "$WORK/failing/mv"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Commands --------------------------------------------------------------------------------------------------------
M="" P="" A="" R="" R2="" PRE="" VL="" TPL="" H=""
NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, a minute later each time; stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
init() { hw init "$@" --budget 1h --delegation-file "$WORK/deleg.md"; }
failing() { local -x PATH="$WORK/failing:$PATH"; : > "$FAIL_LOG"; "$@"; }  # failing <command...>: with the failing git and mv first
fired() { if [[ -s "$FAIL_LOG" ]]; then ok; else bad "$1: the synthetic failure was reached"; fi; }
ks() { local o; o=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1) || bail "kit-status $* in $P: $o"; }
g() { local r=$1 o; shift; o=$("$REAL_GIT" -C "$r" "$@" 2>&1) || bail "git $* in $r: $o"; }
commit() {  # commit <dir> <file> <subject>
  printf '%s\n' "$3" > "$1/$2"; g "$1" add "$2"; g "$1" commit -q -m "$3"
}

# ---- Places ------------------------------------------------------------------------------------------------------------
template() {  # template <mock>: alpha, beta and gamma approved, T1 to T3 pending; alpha and beta through preflight
  local r s d; M=$1; P="$WORK/tpl/$M"
  if [[ "$M" == web ]]; then
    A="$CORE/tests/mocks/web/kit/adapter.conf" PRE=ship/ VL="VERIFY fast: PASS (1 steps)" d="$P/docs/specs"
    new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n' > "$P/.git/info/exclude"
  else
    A="$CORE/tests/mocks/workspace/kit/adapter.conf" PRE=feature/ VL="ws-verify quick: OK (2 repos)" d="$P/specs"
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
  fi
  for s in alpha beta gamma; do
    mkdir -p "$d/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$d/$s/requirements.md"
    { printf '# Plan\n\n## Tasks\n'
      for r in 1 2 3; do printf '### T%s\n- goal: part %s\n- verify: `true`\n' "$r" "$r"; done
      printf '\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
      for r in 1 2 3; do printf '| T%s | S | - | - | part %s |\n' "$r" "$r"; done
    } > "$d/$s/plan.md"
    ks init "$s"; ks sync "$s"; ks set "$s" phase approved
  done
  if [[ "$M" == web ]]; then g "$P" add .kit docs; g "$P" commit -q -m "kit and specs"; fi
  TPL=$P
}
use() {  # use <case>: a fresh copy, past preflight. R is the first repo, R2 the last (the same one in web), H the run directory
  P="$WORK/c/$M-$1"; mkdir -p "$WORK/c" "$WORK/wt"; cp -a "$TPL" "$P" || bail "can't copy $TPL"
  H="$P/.agent/hawthorne" R=$P R2=$P
  if [[ "$M" == workspace ]]; then R="$P/src/pkga" R2="$P/src/pkgb"; fi
  hw preflight alpha beta; [[ "$rc" == 0 ]] || bail "preflight fails ($M $1): $out"
}
worktree() {  # worktree <case> <task>: WT, a linked worktree in R2 on task/<task>, with a commit for the task
  WT="$WORK/wt/$M-$1-$2"; g "$R2" worktree add -q -b "task/$2" "$WT" trunk; commit "$WT" "$2.txt" "feat($2): synthetic"
}
holding() {  # holding <branch> <what>: a branch in R2 from trunk with <what> merged in
  g "$R2" switch -q -c "$1" trunk; g "$R2" merge -q --no-ff --no-edit "$2"; g "$R2" switch -q trunk
}

# ---- What a run left, and what it recorded ---------------------------------------------------------------------------
tree() {  # every file of $P but git's object stores, with its hash
  (cd "$P" && find . -path '*/.git/objects' -prune -o -type f -print0 | sort -z | xargs -0 sha256sum) || echo "can't read $P"
}
runs() { find "$H" -maxdepth 1 \( -name 'run-*' -o -name current \) -printf '%f\n' 2>/dev/null | sort; }
sq() { jq -c "$2" "$P/.agent/status/$1.json" 2>&1; }  # sq <slug> <filter>
owned() {  # owned <label> <slug> <mode> <branch> [<campaign> <stage>]: the whole record, for the current run
  local id want; id=$(cat "$H/current" 2>/dev/null)
  want=$(jq -cnS --arg m "$3" --arg r "$id" --arg b "$4" --arg c "${5:-}" --arg s "${6:-}" \
    '{mode: $m, run: $r, branch: $b} + (if $c == "" then {} else {campaign: $c, stage: $s} end)')
  eq "$1: $2's record" "$(jq -cS '.owner | del(.since)' "$P/.agent/status/$2.json" 2>&1)" "$want"
  eq "$1: $2's record has its time" "$(sq "$2" '.owner.since | type == "string" and test("^[0-9-]{10}T[0-9:]{8}Z$")')" true
  eq "$1: the run has the same ship branch for $2" "$(jq -r --arg s "$2" '.specs[] | select(.slug == $s) | .ship' "$H/run-$id.json" 2>&1)" "$4"
}
changes() { sq "$1" '[.history[] | select(.what == "owner") | [.from, .to]]'; }  # changes <slug>: each change of owner
refused() {  # refused <label> <regexes, one a line> <init args...>: exit 2, each regex in the message, no file changed
  local l=$1 res=$2 re before after; shift 2
  before=$(tree); init "$@"; after=$(tree)
  code "$l: init refuses" 2
  while IFS= read -r re; do has "$l: the message names it" "$re"; done <<<"$res"
  eq "$l: every file as before" "$(diff <(printf '%s\n' "$before") <(printf '%s\n' "$after"))" ""
}
ALPHA='(^|[^/A-Za-z-])alpha([^A-Za-z-]|$)' BETA='(^|[^/A-Za-z-])beta([^A-Za-z-]|$)'  # the spec, not inside a branch's name
t() { printf '(^|[^/A-Za-z0-9])%s([^0-9.]|$)' "$1"; }  # t <task>: likewise

for MOCK in web workspace; do
  template "$MOCK"

  # ==== R2: init records each spec ====
  use record; g "$R" branch stage-one trunk
  cp -a "$P/.agent/status" "$WORK/before-$M" || bail "copy the status files"
  init alpha beta --ship "alpha=${PRE}other-name" --from beta=stage-one
  L="$M R2 (hawthorne)"
  code "$L: init" 0
  owned "$L, --ship" alpha hawthorne "${PRE}other-name"
  owned "$L, --from" beta hawthorne "${PRE}beta"
  for s in alpha beta; do
    eq "$L R5: $s's history" "$(changes "$s")" '[[null,"hawthorne"]]'
    eq "$L: nothing else in $s's status changes" "$(sq "$s" 'del(.owner, .updated) | .history |= map(select(.what != "owner"))')" \
      "$(jq -c 'del(.updated)' "$WORK/before-$M/$s.json")"
  done
  eq "$L: gamma, not in the run, is as before" "$(cat "$P/.agent/status/gamma.json")" "$(cat "$WORK/before-$M/gamma.json")"

  # ==== R2: a campaign's stage, then the next one on top of it, unmerged ====
  use stages; S1="${PRE}camp-s1-alpha" S2="${PRE}camp-s2-alpha"
  init alpha --campaign camp/S1 --ship "alpha=$S1" --only alpha=T1,T2
  L="$M R2 (moab)"
  code "$L: init" 0; owned "$L" alpha moab "$S1" camp S1
  eq "$L R5: the history" "$(changes alpha)" '[[null,"moab"]]'
  g "$R2" switch -q -c task/T1 trunk; commit "$R2" T1.txt 'feat(T1): synthetic'; g "$R2" switch -q trunk
  holding "$S1" task/T1
  hw task alpha T1 start; hw task alpha T1 "done" --branch task/T1 --verify-line "$VL"; [[ "$rc" == 0 ]] || bail "T1 done ($M): $out"
  hw task alpha T2 start; worktree stages T2
  # The first night is over.
  jq '.finished_at = "2030-01-01T06:00:00Z" | .stop_reason = "budget"' "$H/run-$(cat "$H/current").json" > "$WORK/run.json" || bail "end the run"
  cp "$WORK/run.json" "$H/run-$(cat "$H/current").json" || bail "end the run"
  refused "$M R9 (hawthorne takes a stage's spec, T2's work in a worktree)" "$ALPHA"$'\n'"$(t T2)"$'\n'"$WT" alpha --from "alpha=$S1"
  init alpha --campaign camp/S2 --ship "alpha=$S2" --from "alpha=$S1"
  L="$M (a stage after an unmerged one)"
  code "$L: init" 0; owned "$L" alpha moab "$S2" camp S2
  eq "$L: the mode didn't change, so neither does the history" "$(changes alpha)" '[[null,"moab"]]'

  # ==== R9: an attended task in progress, with its work in a worktree ====
  use attended; ks set alpha task T2 start; worktree attended T2
  WORKTREE="$ALPHA"$'\n'"$(t T2)"$'\n'"$WT"
  L="$M R9 (an attended task's work in a worktree)"
  refused "$L, no run yet" "$WORKTREE" alpha
  eq "$L, no run yet: no run and no current" "$(runs)" ""
  refused "$L, a stage" "$WORKTREE" alpha --campaign camp/S1 --ship "alpha=${PRE}camp-s1-alpha"
  refused "$L, the second of two specs" "$WORKTREE" beta alpha
  eq "$L, the second of two specs: the first isn't claimed" "$(sq beta 'has("owner")')" false
  init beta; code "$L: control: beta by itself goes ahead" 0
  refused "$L, another run is current" "$WORKTREE" alpha
  # The start is the run's own: --from, or an existing --ship branch, which goes first.
  cp "$P/.agent/status/alpha.json" "$WORK/alpha.json" || bail "copy alpha.json"
  holding stage-one task/T2
  init alpha --from alpha=stage-one
  code "$L, --from holds the work: init" 0; owned "$L, --from holds the work" alpha hawthorne "${PRE}alpha"
  eq "$L R5: the history" "$(changes alpha)" '[[null,"attended"],["attended","hawthorne"]]'
  cp "$WORK/alpha.json" "$P/.agent/status/alpha.json" || bail "put alpha.json back"
  init alpha --ship alpha=stage-one
  code "$L, the existing --ship branch holds it: init" 0; owned "$L, --ship holds it" alpha hawthorne stage-one
  cp "$WORK/alpha.json" "$P/.agent/status/alpha.json" || bail "put alpha.json back"
  g "$R2" branch "${PRE}alpha" trunk
  refused "$L, --from holds it but the existing ship branch doesn't" "$WORKTREE" alpha --from alpha=stage-one

  # ==== R9: a live run has the spec ====
  use live; init alpha --campaign camp/S1 --ship "alpha=${PRE}camp-s1-alpha"; [[ "$rc" == 0 ]] || bail "init ($M live): $out"
  ID=$(cat "$H/current")
  jq '.segment_started = 1893456000 | .used_seconds = 60' "$H/run-$ID.json" > "$WORK/run.json" || bail "start the run"
  cp "$WORK/run.json" "$H/run-$ID.json"; printf '%s\n' "$$" > "$H/pid"; touch "$H/alive"
  refused "$M R9 (a live stage has alpha)" "$ALPHA"$'\n'"$ID"$'\n''moab stop camp' alpha
  refused "$M R9 (a live stage has the second spec)" "$ALPHA"$'\n'"$ID" beta alpha
  jq '.segment_started = null | .finished_at = "2030-01-01T06:00:00Z" | .stop_reason = "budget"' "$H/run-$ID.json" > "$WORK/run.json" || bail "end the run"
  cp "$WORK/run.json" "$H/run-$ID.json"; rm -f "$H/pid" "$H/alive"
  init alpha; code "$M R10 (the stage ended): init" 0; owned "$M R10 (the stage ended)" alpha hawthorne "${PRE}alpha"
  eq "$M R5 (the stage ended): the history" "$(changes alpha)" '[[null,"moab"],["moab","hawthorne"]]'

  # ==== R10: a task in progress with no worktree ====
  use note; ks set alpha task T2 start
  init alpha beta; L="$M R10 (T2 in progress, no worktree)"
  code "$L: init" 0; has "$L: init names it" "alpha.*[^A-Za-z0-9]T2([^0-9.]|\$)"
  owned "$L" alpha hawthorne "${PRE}alpha"; owned "$L" beta hawthorne "${PRE}beta"

  # ==== R6: the claim fails after the run file was written ====
  use claim; ks set alpha task T2 start  # so alpha has a record to put back
  for prior in no a; do
    L="$M R6 (beta's status can't be written, $prior run before)"
    if [[ $prior == a ]]; then init beta; [[ "$rc" == 0 ]] || bail "init beta ($M): $out"; fi
    kept=$(runs)
    export FAIL_STATUS=beta
    failing refused "$L" "$BETA" alpha beta; fired "$L"
    unset FAIL_STATUS
    eq "$L: the runs and current are those from before" "$(runs)" "$kept"
    [[ $prior == a ]] || eq "$L: no run at all" "$kept" ""
  done
  if [[ "$(id -u)" != 0 ]]; then  # root writes whatever the mode
    chmod 555 "$P/.agent/status"
    refused "$M R6 (the status directory can't be written)" "status" alpha beta
    chmod 755 "$P/.agent/status"
  fi
  init alpha beta; code "$M R6: control: init again, with nothing in the way" 0
  owned "$M R6: control" alpha hawthorne "${PRE}alpha"; owned "$M R6: control" beta hawthorne "${PRE}beta"

  # ==== A git failure isn't "merged" ====
  use git
  g "$R2" switch -q -c task/T1 trunk; commit "$R2" T1.txt 'feat(T1): synthetic'; g "$R2" switch -q trunk
  ks set alpha task T1 start; ks set alpha task T1 "done" --branch task/T1
  jq 'del(.owner)' "$P/.agent/status/alpha.json" > "$WORK/alpha.json" || bail "drop the record"
  cp "$WORK/alpha.json" "$P/.agent/status/alpha.json"  # with no record, only init's own check on done tasks looks
  export FAIL_REF=task/T1 FAIL_IN=${R2#"$P"}
  L="$M (git fails on whether a done task's branch exists)"
  failing refused "$L" "$ALPHA"$'\n'"$(t T1)"$'\n''task/T1' alpha; fired "$L"
  failing refused "$L, second of two specs" "$ALPHA"$'\n''task/T1' beta alpha; fired "$L, second of two specs"
  unset FAIL_REF
  # Merged into the base but not into the ship branch, whose lookup fails: the base must not stand in for it.
  g "$R2" branch "${PRE}alpha" trunk; g "$R2" merge -q --no-ff --no-edit task/T1
  hw preflight alpha beta; [[ "$rc" == 0 ]] || bail "preflight ($M git): $out"
  L="$M (git fails on whether the ship branch exists)"
  export FAIL_REF="${PRE}alpha"
  failing refused "$L" "$ALPHA"$'\n'"$(t T1)"$'\n''task/T1' alpha; fired "$L"
  unset FAIL_REF FAIL_IN
  g "$R2" branch -D "${PRE}alpha"
  init alpha; code "$M: control: git answers, and T1 is merged" 0; owned "$M: control" alpha hawthorne "${PRE}alpha"

  # ==== R4: the run's own commands leave the owner alone ====
  use run; init alpha beta --campaign camp/S1; [[ "$rc" == 0 ]] || bail "init ($M run): $out"
  ID=$(cat "$H/current")
  for s in alpha beta; do
    g "$R" switch -q -c "task/$s" trunk; commit "$R" "$s.txt" "feat(T1): $s"; g "$R" switch -q trunk; g "$R" branch "$PRE$s" "task/$s"
  done
  for state in prepared live; do
    if [[ $state == live ]]; then
      jq '.segment_started = 1893456000 | .used_seconds = 60' "$H/run-$ID.json" > "$WORK/run.json" || bail "start the run"
      cp "$WORK/run.json" "$H/run-$ID.json"; printf '%s\n' "$$" > "$H/pid"; touch "$H/alive"
    fi
    for s in alpha beta; do
      L="$M R4 (a $state run, $s$([[ $s == alpha ]] || echo ', HAWTHORNE_RUN set'))"
      [[ $s == alpha ]] || export HAWTHORNE_RUN=$ID
      rec=$(sq "$s" .owner); ch=$(changes "$s"); task=$([[ $state == live ]] && echo T2 || echo T1)
      hw task "$s" "$task" start; code "$L: task start" 0
      eq "$L: the status follows the start" "$(sq "$s" ".tasks[] | select(.id == \"$task\") | .status")" '"in_progress"'
      eq "$L, start: the owner" "$(sq "$s" .owner)" "$rec"; eq "$L, start: its history" "$(changes "$s")" "$ch"
      hw task "$s" "$task" "done" --branch "task/$s" --verify-line "$VL"; code "$L: task done" 0
      eq "$L: the status follows the end" "$(sq "$s" ".tasks[] | select(.id == \"$task\") | .status")" '"done"'
      eq "$L, done: the owner" "$(sq "$s" .owner)" "$rec"; eq "$L, done: its history" "$(changes "$s")" "$ch"
      if [[ $state == live ]]; then
        hw spec "$s" "done" --verify-line "$VL"; code "$L: spec done" 0
        eq "$L: the phase follows the spec" "$(sq "$s" .phase)" '"verified"'
        eq "$L, spec done: the owner" "$(sq "$s" .owner)" "$rec"; eq "$L, spec done: its history" "$(changes "$s")" "$ch"
      fi
      unset HAWTHORNE_RUN
    done
  done
  eq "$M R4: the record is the stage's throughout" "$(sq alpha '[.owner.mode, .owner.run]')" "[\"moab\",\"$ID\"]"
done
eq "the mark is for kit-status alone: no verify command sees it" "$(sort -u "$VERIFY_LOG" 2>&1)" "mark=none"

finish
