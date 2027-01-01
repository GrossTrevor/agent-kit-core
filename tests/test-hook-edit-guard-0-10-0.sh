#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2030,SC2031  # each mock's group runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-change T3 (R15, R16, R20): an agent's edit of a git hook asks the user first (hooks/kit-guard-tests.sh and
# lib/kit-hookfile.sh), and a run refuses it.
# - A hook file is one in the active hooks directory of the payload directory's repo or of the file's own, or a
#   checkout's .githooks/pre-commit, however the path is written. .agent/allow-test-edits doesn't skip the question.
# - Whatever the guard refuses without this rule stays refused in the hooks directory: the question never stands in.
# - Can't tell (the setting, git, realpath, the library) refuses.
# - Each asked or refused case stands beside one that passes, one change apart.
# The answers: asked is exit 0 with one JSON object that asks; refused is exit 2 with nothing on stdout; passed is exit 0
# with nothing said. No wording is held but the setting's name, and the locked test's block that is there today.
# Not here, because the spec doesn't settle them: a repo without the kit edited from one that has it, the file a hook
# links to when that file is outside the hooks directory, and a git that fails at everything.
# Both mock kits, as two parallel groups. A group that dies counts as a failure. Synthetic data only; none of this
# repo's git history. SHOW=1 prints each answer, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_NOW CORE_HOME BASH_ENV PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER VERIFY_STAMP VERIFY_STAMP_TRUSTED KIT_NAME
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_PREFIX
unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" LC_ALL=C GIT_CEILING_DIRECTORIES="$WORK"
umask 022
HP="core.hooks""Path"
REAL_GIT=$(command -v git) REAL_REALPATH=$(command -v realpath)
[[ -n "$REAL_GIT" && -n "$REAL_REALPATH" ]] || { echo "Bail out! git or realpath isn't on PATH"; exit 2; }
CHECKOUT_ID=$(printf '%s' "$WORK" | sha256sum | cut -c1-16) RUN_ID=run-20261231T220000Z
cd "$WORK" || exit 2

# ---- Driving the guard -----------------------------------------------------------------------------------------------
# Globals of a group: TAG, A (KIT_ADAPTER), KN, IMPL, R (the repo), B (another repo with the kit), W (where the kit's
# marker is), WT (R's linked worktree), P (a repo without the kit), O (a directory in no repo), PX (what plan.md puts
# before R's paths), G (scratch). For one edit: C (the payload's cwd), HA (HAWTHORNE_APPROVED, or - for unset), TOOL, HENV.
TAG="" A="" KN="" IMPL="" R="" B="" W="" WT="" P="" O="" PX="" G="" C="" HA=- TOOL=Edit sout="" GUARD="$CORE/hooks/kit-guard-tests.sh"
HENV=()
edit() {  # edit <file> [<agent type>]: stderr in $out, stdout in $sout, the exit in $rc
  local -a e=(env ${HENV[@]+"${HENV[@]}"} "KIT_ADAPTER=$A")
  [[ "$HA" == - ]] || e+=("HAWTHORNE_APPROVED=$HA")
  jq -nc --arg t "$TOOL" --arg f "$1" --arg a "${2:-}" --arg cwd "$C" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default", hook_event_name: "PreToolUse", tool_name: $t,
     tool_input: (if $t == "Write" then {file_path: $f, content: "synthetic\n"}
       elif $t == "MultiEdit" then {file_path: $f, edits: [{old_string: "a", new_string: "b"}]}
       else {file_path: $f, old_string: "a", new_string: "b", replace_all: false} end)}
    + (if $a == "" then {} else {agent_id: "a1", agent_type: $a} end)' >"$G/in" || exit 2
  ( cd "$C" && "${e[@]}" timeout 120 "$GUARD" <"$G/in" >"$G/out" 2>"$G/err" ); rc=$?
  out=$(<"$G/err"); sout=$(<"$G/out")
  if (( SHOW )); then printf '\n$ %s %s, from %s, HAWTHORNE_APPROVED=%s\nexit %s\n%s\n%s\n' "$TOOL" "$1" "$C" "$HA" "$rc" "$out" "$sout"; fi
  return 0
}
verdict() {  # verdict <label> <file> <what is wrong>
  if [[ -z "$3" ]]; then ok; else out="stderr: $out"$'\n'"stdout: $sout"; bad "$TAG: $1:$3 (${2#"$WORK/"}, from ${C#"$WORK/"})"; fi
}
ask() {  # ask <label> <file> [<agent type>]
  local why="" d
  edit "$2" "${3:-}"
  [[ "$rc" == 0 ]] || why+=" exit $rc, wanted 0;"
  d=$(jq -rs 'if length == 1 then .[0].hookSpecificOutput | "\(.hookEventName) \(.permissionDecision) \(.permissionDecisionReason | type == "string" and length > 0)"
    else "\(length) objects" end' <<<"$sout" 2>&1)
  [[ "$d" == "PreToolUse ask true" ]] || why+=" it doesn't ask once: $d;"
  verdict "$1" "$2" "$why"
}
pass() {  # pass <label> <file> [<agent type>]
  local why=""
  edit "$2" "${3:-}"
  [[ "$rc" == 0 ]] || why+=" exit $rc, wanted 0;"
  [[ -z "$out$sout" ]] || why+=" it said something;"
  verdict "$1" "$2" "$why"
}
no() {  # no <label> <file> [<ERE for the message, any case>] [<agent type>]
  local why=""
  edit "$2" "${4:-}"
  [[ "$rc" == 2 ]] || why+=" exit $rc, wanted 2;"
  [[ -z "$sout" ]] || why+=" it printed on stdout;"
  [[ -n "$out" ]] || why+=" it gave no reason;"
  [[ -z "${3:-}" ]] || grep -qiE -- "$3" <<<"$out" || why+=" the reason doesn't match /$3/;"
  verdict "$1" "$2" "$why"
}
LOCKED="is an existing test on"
NAMED="core\.hookspath"
hooks() {  # hooks <repo> <value>|-: git's hooks path there, or - for unset
  # By file name and from outside the repo: git refuses to start in a repo whose setting it can't read.
  git -C "$WORK" config --file "$1/.git/config" --unset-all "$HP"
  [[ "$2" == - ]] || git -C "$WORK" config --file "$1/.git/config" "$HP" "$2" || exit 2
}
override() { mkdir -p "$1/.agent"; : >"$1/.agent/allow-test-edits"; }
no_override() { rm -f "$1/.agent/allow-test-edits"; }
pins() {  # pins [<file>]...: a run's approved copy, pinning these; sets HA
  local d="$HOME/.local/state/$KN/hawthorne/approved/$CHECKOUT_ID/$RUN_ID"
  mkdir -p "$d"; printf '{"synthetic": true}\n' >"$d/settings.json"
  jq -nc '[$ARGS.positional[] | {slug: "demo", file: ., task: "T2", change: "one line"}]' --args "$@" >"$d/pinned.json" || exit 2
  HA="$d/settings.json"
}

# ---- The trees -------------------------------------------------------------------------------------------------------
seed() {  # seed <repo>: the base's files, then a branch with one more test in .husky, as a test-writer commits it
  local r=$1 f
  for f in src/app.js src/hooks/x.ts src/real.sh .githooks/pre-commit .githooks/commit-msg .githooks-old/pre-commit docs/.githooks/pre-commit \
    .husky/pre-commit .husky/_/h.sh .husky/x.test.js .husky/trusted/t.sh .husky-old/pre-commit .husky/vend/pre-commit \
    vendor/lib/v.js tests/a.test.js; do
    mkdir -p "$r/$(dirname "$f")"; printf 'a synthetic\n' >"$r/$f"
  done
  # Links: a directory, the file, one that isn't there yet, and each one's twin.
  ln -s .githooks "$r/h"; ln -s src/hooks "$r/s"; ln -s .husky "$r/u"
  ln -s .githooks/pre-commit "$r/to-hook"; ln -s src/app.js "$r/to-app"
  ln -s .githooks/brand-new "$r/to-new-hook"; ln -s src/brand-new.js "$r/to-new-app"
  ln -s ../src/real.sh "$r/.githooks/out-link"
  git -C "$r" add -A; git -C "$r" commit -qm base
  git -C "$r" checkout -q -b topic
  printf 'a synthetic\n' >"$r/.husky/branch.test.js"
  git -C "$r" add -A; git -C "$r" commit -qm "a test of the branch"
}

# ---- The default directory -------------------------------------------------------------------------------------------
default_dir() {
  hooks "$R" -; C=$R
  ask "the default hook" "$R/.git/hooks/pre-commit"
  ask "another file there" "$R/.git/hooks/pre-push"
  ask "a new file in a directory that isn't there" "$R/.git/hooks/a/b/c.sh"
  ask "a relative path" .git/hooks/pre-commit
  ask "the kit's hook, when git uses another directory" "$R/.githooks/pre-commit"
  pass "another file in .githooks, which git doesn't use" "$R/.githooks/commit-msg"
  pass "a directory whose name only starts the same" "$R/.githooks-old/pre-commit"
  pass "a .githooks that isn't at the root" "$R/docs/.githooks/pre-commit"
  pass "a team's hook that git doesn't use" "$R/.husky/pre-commit"
  pass "another file of the git directory" "$R/.git/info/exclude"
  pass "a directory beside the hooks" "$R/.git/hooks-old/pre-commit"
  pass "source under src/hooks/" "$R/src/hooks/x.ts"
  pass "a new file under src/hooks/" "$R/src/hooks/new/y.ts"
  for TOOL in Write MultiEdit; do
    ask "$TOOL of the default hook" "$R/.git/hooks/pre-commit"
    ask "$TOOL of the kit's hook" "$R/.githooks/pre-commit"
    pass "$TOOL of source" "$R/src/hooks/x.ts"
  done; TOOL=Edit
  C="$R/src"
  ask "from a subdirectory: the default hook" ../.git/hooks/pre-commit
  ask "from a subdirectory: the kit's hook" "$R/.githooks/pre-commit"
  pass "from a subdirectory: source" hooks/x.ts
  C=$WT
  ask "from a linked worktree: the main checkout's hook, which git runs" "$R/.git/hooks/pre-commit"
  ask "from a linked worktree: its own .githooks/pre-commit" "$WT/.githooks/pre-commit"
  pass "from a linked worktree: another file in its .githooks" "$WT/.githooks/commit-msg"
  pass "from a linked worktree: source" "$WT/src/hooks/x.ts"
  C=$O
  ask "from outside: the default hook" "$R/.git/hooks/pre-commit"
  ask "from outside: a new file in the default directory" "$R/.git/hooks/n/new.sh"
  ask "from outside: the kit's hook" "$R/.githooks/pre-commit"
  ask "from outside: a worktree's own .githooks/pre-commit" "$WT/.githooks/pre-commit"
  pass "from outside: another file of the git directory" "$R/.git/info/exclude"
  pass "from outside: source" "$R/src/hooks/x.ts"
  pass "from outside: a file in no repo" "$O/hooks/pre-commit"
  C=$B
  ask "from another repo: the default hook" "$R/.git/hooks/pre-commit"
  pass "from another repo: source" "$R/src/hooks/x.ts"
  if [[ "$W" != "$R" ]]; then
    C=$W
    ask "from the workspace's root: a repo's default hook" "$R/.git/hooks/pre-commit"
    ask "from the workspace's root: a repo's .githooks/pre-commit" src/a/.githooks/pre-commit
    pass "from the workspace's root: a repo's source" "$R/src/hooks/x.ts"
    pass "the workspace's root is no repo: its own .githooks/pre-commit" "$W/.githooks/pre-commit"
  fi
  C=$P
  pass "a repo without the kit: its default hook" "$P/.git/hooks/pre-commit"
  pass "a repo without the kit: its .githooks/pre-commit" "$P/.githooks/pre-commit"
}

# ---- A hooks path ----------------------------------------------------------------------------------------------------
hooks_path() {
  hooks "$R" .githooks; C=$R
  ask ".githooks: the hook" "$R/.githooks/pre-commit"
  ask ".githooks: another file" "$R/.githooks/commit-msg"
  ask ".githooks: a new file in a directory that isn't there" "$R/.githooks/n/new.sh"
  ask ".githooks: a name with a space and a glob" "$R/.githooks/a [b]*"
  pass ".githooks: the default hook isn't used any more" "$R/.git/hooks/pre-commit"
  pass ".githooks: a directory whose name only starts the same" "$R/.githooks-old/pre-commit"
  ask "through a linked directory" "$R/h/commit-msg"
  pass "through a linked directory, to source" "$R/s/x.ts"
  ask "through a linked file" "$R/to-hook"
  pass "through a linked file, to source" "$R/to-app"
  ask "through a link to a hook that isn't there yet" "$R/to-new-hook"
  pass "through a link to source that isn't there yet" "$R/to-new-app"
  ask "a hook that is itself a link to a file elsewhere" "$R/.githooks/out-link"
  ask "through .." "$R/src/../.githooks/commit-msg"
  ask "through . and //" "$R/.//.githooks/./commit-msg"
  ask "through .. after a directory that isn't there" "$R/none/../.githooks/commit-msg"
  pass "through .., out of the hooks directory" "$R/.githooks/../src/app.js"
  C="$R/src"
  ask "a relative setting, from a subdirectory" "$R/.githooks/commit-msg"
  ask "a relative setting and path, from a subdirectory" ../.githooks/commit-msg
  pass "a relative setting, from a subdirectory: source" "$R/src/hooks/x.ts"
  C=$WT
  ask "a relative setting, from a worktree: its own directory" "$WT/.githooks/commit-msg"
  ask "a relative setting, from a worktree: the main checkout's" "$R/.githooks/commit-msg"
  pass "a relative setting, from a worktree: source" "$WT/src/hooks/x.ts"
  C=$O
  ask "a relative setting, from outside" "$R/.githooks/commit-msg"
  ln -s "$R/.githooks/commit-msg" "$O/to-hook"; ln -s "$R/src/app.js" "$O/to-app"
  ask "from outside, through a link that lies in no repo" "$O/to-hook"
  pass "from outside, through such a link to source" "$O/to-app"

  hooks "$R" "$R/.githooks"; C=$WT
  ask "an absolute setting, from a worktree: the main checkout's directory" "$R/.githooks/commit-msg"
  ask "an absolute setting, from a worktree: its own .githooks/pre-commit" "$WT/.githooks/pre-commit"
  pass "an absolute setting, from a worktree: another file in its .githooks" "$WT/.githooks/commit-msg"

  hooks "$R" .husky; C=$R
  ask "a team's .husky: the hook" "$R/.husky/pre-commit"
  ask "a team's .husky: a file further down" "$R/.husky/_/h.sh"
  ask "a team's .husky: .githooks/pre-commit counts too" "$R/.githooks/pre-commit"
  pass "a team's .husky: another file in .githooks" "$R/.githooks/commit-msg"
  pass "a team's .husky: a directory whose name only starts the same" "$R/.husky-old/pre-commit"

  hooks "$R" .git/team; C=$R
  ask "a setting inside the git directory" "$R/.git/team/pre-commit"
  pass "a setting inside the git directory: the default hook" "$R/.git/hooks/pre-commit"
  C=$O; mkdir -p "$R/.git/team"
  ask "a setting inside the git directory, from outside" "$R/.git/team/pre-commit"

  hooks "$R" "$O/team"; mkdir -p "$O/team"
  for C in "$R" "$R/src" "$WT"; do
    ask "a directory outside the repo" "$O/team/pre-commit"
    ask "a new file in a directory outside the repo" "$O/team/n/new.sh"
    pass "a directory beside the one outside" "$O/team-old/pre-commit"
  done
  C=$O; pass "a directory in no repo, from no repo" "$O/team/pre-commit"
  C=$R
  # shellcheck disable=SC2088  # git expands it
  hooks "$R" '~/team'
  ask "a setting under the home directory" "$HOME/team/pre-commit"
  pass "beside a setting under the home directory" "$HOME/team-old/pre-commit"

  hooks "$R" .
  ask "a setting that is the repo's root: every file" "$R/src/app.js"
  no "a setting that is the repo's root: a locked test stays locked" "$R/tests/a.test.js" "$LOCKED"

  # The default directory may itself be a link.
  hooks "$R" -; mv "$R/.git/hooks" "$R/.git/hooks.kept"; ln -s ../.husky "$R/.git/hooks"
  ask "the default directory is a link: the hook by its name there" "$R/.git/hooks/pre-commit"
  ask "the default directory is a link: the hook where it lies" "$R/.husky/pre-commit"
  no "the default directory is a link: a locked test by its name there" "$R/.git/hooks/x.test.js" "$LOCKED"
  no "the default directory is a link: a locked test where it lies" "$R/.husky/x.test.js" "$LOCKED"
  pass "the default directory is a link: source" "$R/src/hooks/x.ts"
  rm "$R/.git/hooks"; mv "$R/.git/hooks.kept" "$R/.git/hooks"
}

# ---- What is refused today stays refused (R20), and the override doesn't skip the question (R16) ---------------------
refusals() {
  local d
  hooks "$R" .husky; C=$R
  no "a locked test in the hooks directory" "$R/.husky/x.test.js" "$LOCKED"
  no "the same through a linked directory" "$R/u/x.test.js" "$LOCKED"
  no "the same through .." "$R/src/../.husky/x.test.js" "$LOCKED"
  for TOOL in Write MultiEdit; do no "$TOOL of a locked test in the hooks directory" "$R/.husky/x.test.js" "$LOCKED"; done; TOOL=Edit
  no "a locked test elsewhere" "$R/tests/a.test.js" "$LOCKED"
  ask "a new test in the hooks directory" "$R/.husky/new.test.js"
  pass "a new test elsewhere" "$R/tests/new.test.js"
  no "$IMPL: a test of its branch in the hooks directory" "$R/.husky/branch.test.js" "$LOCKED" "$IMPL"
  ask "another agent: the same test" "$R/.husky/branch.test.js"
  C=$WT; no "from a worktree: a locked test in its hooks directory" "$WT/.husky/x.test.js" "$LOCKED"
  C=$O; no "from outside: a locked test in the hooks directory" "$R/.husky/x.test.js" "$LOCKED"

  for d in "$R" "$W"; do
    override "$d"; C=$R
    ask "the override in ${d#"$WORK/"}: a hook" "$R/.husky/pre-commit"
    ask "the override in ${d#"$WORK/"}: the kit's hook" "$R/.githooks/pre-commit"
    ask "the override in ${d#"$WORK/"}: a test in the hooks directory" "$R/.husky/x.test.js"
    pass "the override in ${d#"$WORK/"}: a test elsewhere" "$R/tests/a.test.js"
    pass "the override in ${d#"$WORK/"}: source" "$R/src/app.js"
    no_override "$d"
  done
  override "$WT"; C=$WT
  ask "the override in a worktree: its hook" "$WT/.husky/pre-commit"
  ask "the override in a worktree: a test in its hooks directory" "$WT/.husky/x.test.js"
  pass "the override in a worktree: a test elsewhere" "$WT/tests/a.test.js"
  no_override "$WT"
  hooks "$R" -; override "$R"; C=$R
  ask "the override: the default hook" "$R/.git/hooks/pre-commit"
  no_override "$R"

  # The hooks directory may lie in another repo, whose own locks hold there.
  hooks "$R" "$B/tests"
  no "hooks in another repo: its locked test" "$B/tests/a.test.js" "$LOCKED"
  ask "hooks in another repo: a file that isn't a test" "$B/tests/helper.sh"
  pass "hooks in another repo: its source" "$B/src/app.js"
  override "$R"; no "hooks in another repo: an override that isn't that repo's" "$B/tests/a.test.js" "$LOCKED"; no_override "$R"
  override "$B"; ask "hooks in another repo: that repo's override" "$B/tests/a.test.js"; no_override "$B"

  # Vendored and a hook.
  hooks "$R" .husky
  ask "vendored and a hook: asked once" "$R/.husky/vend/pre-commit"
  override "$R"; ask "vendored and a hook, with the override: asked once" "$R/.husky/vend/pre-commit"; no_override "$R"
  ask "vendored only: asked as today" "$R/vendor/lib/v.js"
}

# A copy of the mock with the keys and functions that refuse before any override is read.
other_refusals() {
  local keep=$A k="$G/kit" f
  mkdir -p "$k"; cp -R "${A%/*}/." "$k/" || exit 2
  printf '\nVERIFY_STAMP_TRUSTED=%s\n' "$R/.husky/trusted" >>"$k/adapter.conf"
  for f in kit_config_file kit_test_globs; do
    if ! grep -q "^$f()" "$k/adapter.sh"; then
      # shellcheck disable=SC2016  # the child shell's own arguments
      bash -c '. "$1" >/dev/null 2>&1; declare -f "$2"' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" "$f" >>"$k/adapter.sh" || exit 2
    fi
  done
  A="$k/adapter.conf"; hooks "$R" .husky; C=$R; override "$R"
  ask "the kit's copy, with nothing in the way" "$R/.husky/pre-commit"
  no "a trusted stamp in the hooks directory" "$R/.husky/trusted/t.sh" VERIFY_STAMP_TRUSTED
  printf '%s\tkill\t-\n' "$R" >"$G/globs"; HENV=("MOCK_TEST_GLOBS=$G/globs")
  no "the kit's test globs crash: a hook" "$R/.husky/pre-commit" kit_test_globs
  no "the kit's test globs crash: source" "$R/src/app.js" kit_test_globs
  printf '*\t*\tkill\t-\n' >"$G/trust"; HENV=("MOCK_CONFIG_TRUST=$G/trust")
  no "the config can't be trusted: a hook" "$R/.husky/pre-commit" kit_config_file
  no "the config can't be trusted: source" "$R/src/app.js" kit_config_file
  HENV=(); no_override "$R"; A=$keep
}

# ---- A run (R15) -----------------------------------------------------------------------------------------------------
in_a_run() {
  local t
  pins; C=$R; hooks "$R" -
  no "a run: the default hook" "$R/.git/hooks/pre-commit"
  no "a run: a new file in the default directory" "$R/.git/hooks/n/new.sh"
  no "a run: the kit's hook" "$R/.githooks/pre-commit"
  pass "a run: a hook git doesn't use" "$R/.githooks/commit-msg"
  pass "a run: source" "$R/src/hooks/x.ts"
  C=$WT
  no "a run, from a worktree: the main checkout's hook" "$R/.git/hooks/pre-commit"
  no "a run, from a worktree: its own .githooks/pre-commit" "$WT/.githooks/pre-commit"
  pass "a run, from a worktree: source" "$WT/src/hooks/x.ts"
  C=$O; no "a run, from outside: the default hook" "$R/.git/hooks/pre-commit"
  C="$R/src"; no "a run, from a subdirectory" ../.git/hooks/pre-commit
  C=$P; pass "a run, a repo without the kit" "$P/.git/hooks/pre-commit"
  C=$R; hooks "$R" .githooks
  for t in h/commit-msg to-hook to-new-hook src/../.githooks/commit-msg; do no "a run: another spelling of a hook" "$R/$t"; done
  for TOOL in Write MultiEdit; do no "a run: $TOOL of a hook" "$R/.githooks/commit-msg"; done; TOOL=Edit
  hooks "$R" "$O/team"; no "a run: a hooks directory outside the repo" "$O/team/pre-commit"
  pass "a run: beside a hooks directory outside the repo" "$O/team-old/pre-commit"

  hooks "$R" .husky
  no "a run: a locked test in the hooks directory" "$R/.husky/x.test.js"
  no "a run: vendored and a hook" "$R/.husky/vend/pre-commit"
  ask "a run: vendored only, asked as today" "$R/vendor/lib/v.js"
  override "$R"; no "a run: the override changes nothing" "$R/.husky/pre-commit"; no_override "$R"
  pins "$PX.husky/pre-commit" "$PX.husky/x.test.js" "$PX.githooks/pre-commit" "${PX}tests/a.test.js"
  no "a run: a pinned hook" "$R/.husky/pre-commit"
  no "a run: a pinned test in the hooks directory" "$R/.husky/x.test.js"
  no "a run: the kit's hook, pinned" "$R/.githooks/pre-commit"
  pass "a run: a pinned test elsewhere" "$R/tests/a.test.js"
  HA="$G/none.json"; no "a variable that names nothing is still a run" "$R/.husky/pre-commit"
  HA=""; ask "an empty variable is no run" "$R/.husky/pre-commit"
  HA=-
}

# ---- Can't tell (R16) ------------------------------------------------------------------------------------------------
cant_tell() {
  local v n
  for v in empty user valueless; do
    case "$v" in
      empty) hooks "$R" "" ;;
      user) hooks "$R" '~zq-no-such-user/hooks' ;;
      valueless) hooks "$R" -; cp "$R/.git/config" "$G/config.kept"; printf '[core]\n\t%s\n' "${HP#core.}" >>"$R/.git/config" ;;
    esac
    n="the setting is ${v/user/a home that is not there}"
    C=$R
    no "$n: the kit's hook" "$R/.githooks/pre-commit" "$NAMED"
    no "$n: the default hook" "$R/.git/hooks/pre-commit" "$NAMED"
    no "$n: source" "$R/src/app.js" "$NAMED"
    C=$WT; no "$n: from a worktree" "$WT/src/app.js" "$NAMED"
    C="$R/src"; no "$n: from a subdirectory" "$R/src/app.js" "$NAMED"
    C=$O; no "$n: from outside" "$R/src/app.js" "$NAMED"
    pass "$n: a file in no repo" "$O/x.txt"
    C=$R; override "$R"; no "$n: with the override" "$R/src/app.js" "$NAMED"; no_override "$R"
    pins "$PX.githooks/pre-commit"; no "$n: in a run" "$R/.githooks/pre-commit" "$NAMED"; HA=-
    C=$B; pass "$n: another repo isn't touched by it" "$B/src/app.js"
    if [[ "$W" != "$R" ]]; then C=$W; pass "$n: the workspace's root isn't touched by it" "$W/notes.md"; fi
    if [[ "$v" == valueless ]]; then cp "$G/config.kept" "$R/.git/config"; fi
  done
  hooks "$P" ""; C=$P; pass "the setting is empty in a repo without the kit" "$P/src/app.js"; hooks "$P" -

  hooks "$R" .githooks; C=$R
  stub git exec; stub realpath exec
  HENV=("PATH=$G/stub:$PATH"); ask "stand-ins that only pass on" "$R/.githooks/commit-msg"
  pass "stand-ins that only pass on: source" "$R/src/app.js"
  for v in fail silent; do
    stub git "$v"; stub realpath exec
    no "git's answer about the hooks is a $v one: a hook" "$R/.githooks/commit-msg"
    no "git's answer about the hooks is a $v one: source" "$R/src/app.js"
    stub git exec; stub realpath "$v"
    no "realpath's answer is a $v one: a hook" "$R/.githooks/commit-msg"
    no "realpath's answer is a $v one: source" "$R/src/app.js"
  done
  HENV=()
}
stub() {  # stub <git|realpath> <exec|fail|silent>: a stand-in first on PATH. git's fails only when asked about the hooks.
  local real=$REAL_REALPATH when='*' act
  if [[ "$1" == git ]]; then real=$REAL_GIT when='*--git-path*|*[hH]ooks[pP]ath*'; fi
  case "$2" in exec) act=: ;; fail) act='exit 1' ;; silent) act='exit 0' ;; esac
  mkdir -p "$G/stub"
  # shellcheck disable=SC2016  # the stand-in's own variables
  printf '#!/bin/bash\ncase " $* " in %s) %s ;; esac\nexec %q "$@"\n' "$when" "$act" "$real" >"$G/stub/$1"
  chmod 755 "$G/stub/$1"
}

# ---- git's variables -------------------------------------------------------------------------------------------------
git_env() {
  local e label
  hooks "$R" .githooks; hooks "$B" -
  for e in "GIT_DIR=$B/.git" "GIT_WORK_TREE=$B" "GIT_DIR=$B/.git GIT_WORK_TREE=$B" "GIT_DIR=$P/.git GIT_WORK_TREE=$P" "GIT_DIR=$WORK/none"; do
    read -ra HENV <<<"$e"; label=${e//"$WORK/"/}; C=$R
    ask "$label: the active directory" "$R/.githooks/commit-msg"
    pass "$label: a hook git doesn't use" "$R/.git/hooks/pre-commit"
    pass "$label: source" "$R/src/hooks/x.ts"
    pins; no "$label, in a run" "$R/.githooks/commit-msg"; HA=-
    C=$O; ask "$label, from outside" "$R/.githooks/pre-commit"
  done
  C=$P; HENV=("GIT_DIR=$R/.git" "GIT_WORK_TREE=$R"); pass "the kit's repo in git's variables, in a repo without the kit" "$P/.githooks/pre-commit"
  HENV=()
}

# ---- The library -----------------------------------------------------------------------------------------------------
library() {
  local k="$G/core" l s keep=$GUARD
  mkdir -p "$k"; cp -R "$CORE/lib" "$CORE/hooks" "$CORE/VERSION" "$k/" || exit 2
  GUARD="$k/hooks/kit-guard-tests.sh" l="$k/lib/kit-hookfile.sh"; hooks "$R" .githooks; C=$R
  ask "a copy of the core" "$R/.githooks/pre-commit"
  pass "a copy of the core: source" "$R/src/app.js"
  for s in missing empty folder "dead link" "syntax error" unreadable; do
    rm -rf "$l"
    case "$s" in
      empty) : >"$l" ;;
      folder) mkdir "$l" ;;
      "dead link") ln -s none "$l" ;;
      "syntax error") printf 'broken() {\n' >"$l" ;;
      unreadable) : >"$l"; chmod 000 "$l"; [[ ! -r "$l" ]] || continue ;;  # root reads it anyway
    esac
    no "the library is $s: a hook" "$R/.githooks/pre-commit"
    no "the library is $s: source" "$R/src/app.js"
  done
  GUARD=$keep
}

suite() {
  default_dir; hooks_path; refusals; other_refusals; in_a_run; cant_tell; git_env; library
}

# ==== The two mocks ===================================================================================================
enable() { mkdir -p "$1/${2%/*}"; printf 'BASE_BRANCH=main\nVENDORED_PATHS="vendor/lib .husky/vend"\n' >"$1/$2"; }
group() {  # group <web|ws>
  local d
  TAG=$1 G="$WORK/$1.tmp" O="$WORK/$1-outside" P="$WORK/$1-plain"; mkdir -p "$G" "$O"
  export HOME="$WORK/home-$1"; mkdir -p "$HOME"
  new_git "$P" main; seed "$P"
  if [[ "$1" == web ]]; then
    A="$CORE/tests/mocks/web/kit/adapter.conf" KN=mock-web-kit IMPL=mw-implementer
    R="$WORK/web/repo [1]" B="$WORK/web/other" W=$R PX=""  # a space and brackets, which a careless pattern would read
    for d in "$R" "$B"; do new_git "$d" main; enable "$d" .kit/mock.conf; seed "$d"; done
  else
    A="$CORE/tests/mocks/workspace/kit/adapter.conf" KN=mock-workspace-kit IMPL=ws-implementer
    W="$WORK/ws" R="$WORK/ws/src/a" B="$WORK/ws/src/b" PX=src/a/
    enable "$W" .wskit/kit.conf
    for d in "$R" "$B"; do new_git "$d" main; seed "$d"; done
  fi
  WT="$WORK/$1-wt"; git -C "$R" worktree add -q -b wt "$WT" topic || exit 2
  mkdir -p "$R/.git/hooks" "$P/.git/hooks"
  suite
}
pids=()
for g in web ws; do
  ( pass=0 fail=0; group "$g"; printf '%s %s done\n' "$pass" "$fail" >"$WORK/$g.sum" ) >"$WORK/$g.log" 2>&1 &
  pids+=("$!")
done
wait "${pids[@]}"
for g in web ws; do
  cat "$WORK/$g.log"; p="" f="" e=""
  read -r p f e 2>/dev/null <"$WORK/$g.sum" || e=""
  if [[ "$e" == "done" ]]; then pass=$((pass + p)) fail=$((fail + f)); echo "# $g: $p of $((p + f)) pass"
  else out=$(tail -n 5 "$WORK/$g.log"); bad "the $g group ended before its last check"; fi
done
finish
