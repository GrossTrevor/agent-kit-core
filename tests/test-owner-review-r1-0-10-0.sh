#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, Markdown backticks and stub scripts
# core-0-10-0-owner, T1 to T3's first review: a case for each finding fixed, beside the neighbour that must still pass.
# On scratch copies of both mocks (web: one repo, prefix ship/; workspace: src/pkga and src/pkgb, prefix feature/).
# 1 an earlier start of a task still bounds its commits; 3 an older <prefix><slug> log stays guarded; 5 a detached HEAD
# isn't "no work"; 6 a run file names the ship branch only without a record; 8 a failed git refuses a decision write;
# 9 init fails when `current` can't be written; 10 '&' in a branch stays literal; init's claim arguments are all there.
# Synthetic data only. No session is started. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW KIT_STATUS_FROM_HAWTHORNE GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
unset REVIEW_PATHS EVIDENCE_PATHS USER_LABEL CHECK_WORKSPACE_REPOS HANDOFF_TEMPLATE
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
bail() { echo "Bail out! $*"; exit 2; }

export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub" FAIL_LOG="$WORK/failed.log"
REAL_GIT=$(command -v git) REAL_JQ=$(command -v jq)
export REAL_GIT REAL_JQ
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/gitfail" "$WORK/jqshort"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
# Fails every rev-parse for branch $FAIL_REF, and every for-each-ref for it after the first.
cat > "$WORK/gitfail/git" <<'EOF'
#!/usr/bin/env bash
if [[ " $* " == *" refs/heads/$FAIL_REF "* || " $* " == *" refs/heads/$FAIL_REF^{commit} "* ]]; then
  case " $* " in
    *" for-each-ref "*) echo seen >> "$FAIL_LOG.seen"; (( $(wc -l < "$FAIL_LOG.seen") > 1 )) && { echo "git $*" >> "$FAIL_LOG"; exit 128; } ;;
    *" rev-parse "*) echo "git $*" >> "$FAIL_LOG"; exit 128 ;;
  esac
fi
exec "$REAL_GIT" "$@"
EOF
# Lists only the first spec's claim arguments, then fails.
cat > "$WORK/jqshort/jq" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *'.[] | .slug, .ship, (.from // "")' ]]; then
  echo "jq $*" >> "$FAIL_LOG"; "$REAL_JQ" "$@" | head -n 3; exit 5
fi
exec "$REAL_JQ" "$@"
EOF
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" "$WORK/gitfail/git" "$WORK/jqshort/jq"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
printf '%s\n' '### D-0: Which synthetic colour?  [blocks: T1]  [reversible: yes]' '**Why it matters now:** a synthetic task waits.' \
  '**Context:** a scratch spec in a test (synthetic).' '**Options:**' '  A. red — cheap' '  B. blue — dearer' \
  '**Recommendation:** A because it is cheaper. Confidence: high.' \
  '  What would change it: taste. If it turns out wrong: answer again.' '**Timeline impact:** none.' > "$WORK/brief.md"
printf 'STEP 1: Push {ship}\n\ngit push -u origin {ship}\n' > "$WORK/handoff.tpl"

M="" P="" A="" R2="" PRE="" TPL="" H="" WT="" NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A; stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
init() { hw init "$@" --budget 1h --delegation-file "$WORK/deleg.md"; }
run() {  # run <args...>: kit-status in $P; stdout and stderr in $out, the exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { run "$@"; [[ "$rc" == 0 ]] || bail "kit-status $* in $P: $out"; }
check() {  # check <slug>: would a hawthorne run be allowed to take it?
  local -x KIT_STATUS_FROM_HAWTHORNE=1
  run _owner check hawthorne 20301120T000000Z "" "" "$1" "$PRE$1" ""
}
claim() {  # claim <slug> <ship>: a moab stage takes it
  local -x KIT_STATUS_FROM_HAWTHORNE=1
  ks _owner claim moab 20301118T000000Z camp S1 "$1" "$2" ""
}
g() { local r=$1 o; shift; o=$("$REAL_GIT" -C "$r" "$@" 2>&1) || bail "git $* in $r: $o"; }
commit() {  # commit <dir> <file> <subject> [<date>]
  printf '%s\n' "$3" > "$1/$2"; g "$1" add "$2"
  GIT_AUTHOR_DATE=${4:-2026-11-16T00:00:00Z} GIT_COMMITTER_DATE=${4:-2026-11-16T00:00:00Z} g "$1" commit -q -m "$3"
}
at() { export KIT_STATUS_NOW=$1; }
worktree() {  # worktree <name> <branch>: WT, a linked worktree in R2 on <branch>, cut from trunk
  WT="$WORK/wt/$M-$1"; g "$R2" worktree add -q -b "$2" "$WT" trunk
}
tree() { (cd "$P" && find . -path '*/.git/objects' -prune -o -type f -print0 | sort -z | xargs -0 sha256sum) || echo "can't read $P"; }
runs() { find "$H" -maxdepth 1 \( -name 'run-*' -o -name current \) -printf '%f\n' 2>/dev/null | sort; }

template() {  # template <mock>: alpha and beta approved, T1 to T3 pending, through preflight's requirements
  local r s d; M=$1; P="$WORK/tpl/$M"
  if [[ "$M" == web ]]; then
    A="$CORE/tests/mocks/web/kit/adapter.conf" PRE=ship/ d="$P/docs/specs"
    new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n' > "$P/.git/info/exclude"
  else
    A="$CORE/tests/mocks/workspace/kit/adapter.conf" PRE=feature/ d="$P/specs"
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; done
  fi
  # A kit copy, so hand-off has a template.
  mkdir -p "$WORK/kit/$M"; cp -R "$CORE/tests/mocks/$M/." "$WORK/kit/$M/"
  printf 'HANDOFF_TEMPLATE=%s\n' "$WORK/handoff.tpl" >> "$WORK/kit/$M/kit/adapter.conf"
  at 2026-11-10T00:00:00Z
  for s in alpha beta; do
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
use() {  # use <case>: a fresh copy. R2 is the last repo (the only one in web), H the run directory
  P="$WORK/c/$M-$1"; mkdir -p "$WORK/c" "$WORK/wt"; cp -a "$TPL" "$P" || bail "can't copy $TPL"
  H="$P/.agent/hawthorne" R2=$P
  [[ "$M" == web ]] || R2="$P/src/pkgb"
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  at 2026-11-15T00:00:00Z
}

for MOCK in web workspace; do
  template "$MOCK"

  # ==== 1: the earliest start bounds a task's commits ====
  use restart; ks set alpha task T1 start; worktree restart task/T1; commit "$WT" T1.txt 'feat(T1): synthetic'
  at 2026-11-17T00:00:00Z
  L="$M 1 (T1 started again after its commit)"
  check alpha; code "$L: control, before the second start" 1
  ks set alpha task T1 start
  check alpha; code "$L: still refused" 1; has "$L: names the task" 'alpha T1'
  use before; worktree before task/T2; commit "$WT" T2.txt 'feat(T2): an earlier spec' 2026-11-14T00:00:00Z
  ks set alpha task T2 start; at 2026-11-17T00:00:00Z; ks set alpha task T2 start
  check alpha; code "$M 1: a commit older than the first start still isn't the task's" 0

  # ==== 5: a detached HEAD ====
  use rebase; ks set alpha task T1 start --branch task/T1; worktree rebase task/T1
  commit "$WT" same.txt 'feat(T1): synthetic'; commit "$R2" same.txt 'trunk moves'
  if "$REAL_GIT" -C "$WT" rebase trunk >/dev/null 2>&1; then bail "no conflict to stop the rebase"; fi
  check alpha; code "$M 5 (the recorded branch is mid-rebase, conflicted)" 1; has "$M 5: names the worktree" "$WT"
  use stop; ks set alpha task T1 start --branch task/T1; worktree stop task/T1
  commit "$WT" T1.txt 'feat(T1): synthetic'; commit "$R2" other.txt 'trunk moves'
  if "$REAL_GIT" -C "$WT" rebase --exec false trunk >/dev/null 2>&1; then bail "exec didn't stop the rebase"; fi
  check alpha; code "$M 5 (mid-rebase, clean tree)" 1
  use subject; ks set alpha task T1 start; worktree subject task/T1
  commit "$WT" same.txt 'feat(T1): synthetic'; commit "$R2" same.txt 'trunk moves'
  if "$REAL_GIT" -C "$WT" rebase trunk >/dev/null 2>&1; then bail "no conflict to stop the rebase"; fi
  check alpha; code "$M 5 (no branch recorded, mid-rebase on the first commit)" 1
  use detached; ks set alpha task T1 start --branch task/T1; worktree detached task/T1
  commit "$WT" T1.txt 'feat(T1): synthetic'; g "$WT" checkout -q --detach
  check alpha; code "$M 5 (detached at the recorded branch, clean)" 1
  commit "$WT" T1b.txt 'synthetic, on the detached HEAD'
  check alpha; code "$M 5 (detached, ahead of the recorded branch)" 1
  printf 'new\n' > "$WT/new.txt"
  check alpha; code "$M 5 (detached and dirty: can't tell)" 2; has "$M 5: says the HEAD is detached" 'detached'
  use idle; ks set alpha task T1 start --branch task/T1; g "$R2" branch task/T1 trunk
  WT="$WORK/wt/$M-idle"; g "$R2" worktree add -q --detach "$WT" trunk
  check alpha; code "$M 5 (a clean detached HEAD at the base is no work)" 0
  use merged; ks set alpha task T1 start --branch task/T1; g "$R2" branch task/T1 trunk
  worktree merged other; commit "$WT" x.txt 'chore: unrelated'; g "$WT" checkout -q --detach
  check alpha; code "$M 5 (a detached HEAD of other work, the recorded branch merged)" 0
  use elsewhere; ks set alpha task T1 start --branch task/T1; g "$R2" branch task/T1 trunk
  worktree elsewhere other; commit "$WT" same.txt 'chore: unrelated'; commit "$R2" same.txt 'trunk moves'
  if "$REAL_GIT" -C "$WT" rebase trunk >/dev/null 2>&1; then bail "no conflict to stop the rebase"; fi
  check alpha; code "$M 5 (another branch mid-rebase is no work)" 0

  # ==== 6: a run file names the ship branch only without a record ====
  use handoff; A="$WORK/kit/$M/kit/adapter.conf"; mkdir -p "$H"
  jq -n --arg a "${PRE}camp-s1-alpha" --arg b "${PRE}camp-s1-beta" \
    '{created: "2026-11-14T00:00:00Z", specs: [{slug: "alpha", ship: $a}, {slug: "beta", ship: $b}]}' > "$H/run-20261114T000000Z.json"
  claim alpha "${PRE}camp-s1-alpha"; g "$R2" branch "${PRE}camp-s1-alpha" trunk; g "$R2" branch "${PRE}camp-s1-beta" trunk
  ks set alpha task T1 start
  run handoff alpha; code "$M 6 (attended took it back, no ship branch yet)" 1
  has "$M 6: says which branch is missing" "${PRE}alpha "; hasnt "$M 6: not the stage's" 'camp-s1'
  run handoff beta; code "$M 6: control, with no record the run file names it" 0; has "$M 6: control" "${PRE}camp-s1-beta"

  # ==== 9: current can't be written ====
  if [[ "$(id -u)" != 0 ]]; then  # root writes whatever the mode
    use current; hw preflight alpha beta; [[ "$rc" == 0 ]] || bail "preflight ($M): $out"
    init beta; [[ "$rc" == 0 ]] || bail "init beta ($M): $out"
    kept=$(runs) was=$(cat "$H/current"); chmod 444 "$H/current"
    init alpha
    code "$M 9 (current can't be written)" 2; has "$M 9: names it" 'current'
    eq "$M 9: no run files are left" "$(runs)" "$kept"; eq "$M 9: current is as it was" "$(cat "$H/current")" "$was"
    chmod 644 "$H/current"
    init alpha; code "$M 9: control, once it can be written" 0
  fi

  # ==== 10: & in a branch name ====
  for name in 'a&b' plain; do
    use "amp-$name"; claim alpha "${PRE}$name"; g "$R2" branch "${PRE}$name" trunk
    run alpha --json; eq "$M 10 ($name): the review path" "$(jq -r .review.path <<<"$out" 2>&1)" ".agent/review/${PRE}$name.md"
  done

  # ==== init's claim arguments ====
  use short; hw preflight alpha beta; [[ "$rc" == 0 ]] || bail "preflight ($M): $out"
  before=$(tree); : > "$FAIL_LOG"
  SAVED=$PATH; export PATH="$WORK/jqshort:$PATH"
  init alpha beta
  export PATH=$SAVED
  code "$M (only one spec's claim arguments)" 2
  if [[ -s "$FAIL_LOG" ]]; then ok; else bad "$M: the synthetic failure was reached"; fi
  eq "$M: nothing was written" "$(diff <(printf '%s\n' "$before") <(tree))" ""
  init alpha beta; code "$M: control, with all of them" 0

  [[ "$MOCK" == web ]] || continue

  # ==== 3: <prefix><slug> holds the log, the owner's branch doesn't ====
  use older; g "$P" switch -q -c ship/alpha; ks decision add alpha --file "$WORK/brief.md" --by test
  g "$P" add docs; g "$P" commit -q -m 'docs: D-1'; g "$P" switch -q trunk
  claim alpha ship/camp-s1-alpha; g "$P" branch ship/camp-s1-alpha trunk
  run decision list alpha; code "web 3: list" 0; has "web 3: list reads ship/alpha's log" 'D-1'
  run decision add alpha --file "$WORK/brief.md" --by test
  code "web 3: add is refused" 2; has "web 3: names the branch" 'ship/alpha '
  if [[ -e "$P/docs/specs/alpha/decisions.md" ]]; then bad "web 3: no second log"; rm "$P/docs/specs/alpha/decisions.md"; else ok; fi
  g "$P" switch -q ship/camp-s1-alpha
  run decision add alpha --file "$WORK/brief.md" --by test; code "web 3: refused on the stage's branch too" 2
  rm -f "$P/docs/specs/alpha/decisions.md"  # only a failed refusal leaves one
  g "$P" switch -q ship/alpha
  sed 's/synthetic colour/synthetic shape/' "$WORK/brief.md" > "$WORK/brief2.md"
  run decision add alpha --file "$WORK/brief2.md" --by test; code "web 3: control, on ship/alpha" 0; has "web 3: control" 'D-2 '
  use neither; claim alpha ship/camp-s1-alpha; g "$P" branch ship/camp-s1-alpha trunk
  g "$P" switch -q -c ship/alpha; commit "$P" work.txt 'synthetic'; g "$P" switch -q trunk
  run decision add alpha --file "$WORK/brief.md" --by test; code "web 3: with the log on neither branch, add goes through (D-5)" 0

  # ==== 8: git fails while looking for the branch ====
  use gitfail; g "$P" switch -q -c ship/camp-s1-alpha; printf '# Decisions\n' > "$P/docs/specs/alpha/decisions.md"
  g "$P" add docs; g "$P" commit -q -m 'docs: log'; g "$P" switch -q trunk
  claim alpha ship/camp-s1-alpha
  : > "$FAIL_LOG"; rm -f "$FAIL_LOG.seen"
  SAVED=$PATH; export PATH="$WORK/gitfail:$PATH" FAIL_REF=ship/camp-s1-alpha
  run decision add alpha --file "$WORK/brief.md" --by test
  export PATH=$SAVED; unset FAIL_REF
  code "web 8 (git fails on the stage's branch)" 2
  if [[ -s "$FAIL_LOG" ]]; then ok; else bad "web 8: the synthetic failure was reached"; fi
  if [[ -e "$P/docs/specs/alpha/decisions.md" ]]; then bad "web 8: nothing was written"; else ok; fi
  g "$P" branch -qD ship/camp-s1-alpha
  run decision add alpha --file "$WORK/brief.md" --by test; code "web 8: control, with no such branch" 0
done

finish
