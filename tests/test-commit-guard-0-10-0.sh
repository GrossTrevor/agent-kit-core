#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guards, never run
# shellcheck disable=SC2030,SC2031  # each batch runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-change T2 (R8-R11, R13, R14): the kit's shell guard (hooks/kit-guard-bash.sh) refuses a commit that skips the
# repo's hooks and a change of git's hooks path, in a kit-enabled checkout and outside a run, on both mocks.
#   - R8-R11: pairs. Each refused form stands beside one that passes, one change apart.
#   - R10: mentions: messages, heredocs, echo, grep, comments, paths, another program's flag.
#   - R13: a command cut off in a quote, a $( or a heredoc; awk that fails, prints nothing or stops early; the library
#     missing, empty, a folder, a dead link or unreadable. The cost of a long message.
#   - the scope is the payload's directory; no allow-commands line exempts the rule; the action-script rule comes first.
#   - R14: a run's guard answers in the words it has today.
# A refusal is exit 2 that names a way out (-F, or the user) and doesn't print the command. No other wording is held.
# The flag, the key and a marker word stand as @N@, @H@ and @K@, because the session's own guards read command lines.
# Not here, because the spec doesn't settle them: a commit inside $( ) or backticks, one behind xargs or find -exec, and a
# heredoc body fed to a shell. R12 is in tests/test-commit-guard-prop-0-10-0.sh.
# No command is ever run: each is text for the hook, checked to parse as bash (bash -n) unless it is cut off on purpose.
# Synthetic data only; needs no git history of this repo. SHOW=1 prints each answer, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CLAUDE_PROJECT_DIR CORE_HOME BASH_ENV
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_KIT_MODES ACTIONS_DIR DATABASE_URL DIRECT_URL
unset POSTGRES_URL LOCAL_DB_HOSTS GIT_DIR GIT_WORK_TREE GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
umask 022
JOBS=4 PARTS=4
NV="--no""-verify" HP="core.hooks""Path" MARK=zqmark
NL=$'\n' TAB=$'\t' CR=$'\r'
RUN_PREFIX="Blocked by the Hawthorne run guard: a run never does this: "
REAL_AWK=$(command -v awk) || { echo "Bail out! awk isn't on PATH"; exit 2; }
mkdir -p "$WORK/res"
cd "$WORK" || exit 2
L() { local IFS=$'\n'; printf '%s' "$*"; }  # L <line>...: the lines joined by newlines
shown() { local s=${1:0:200}; printf '%s' "${s//$'\n'/⏎}"; }
fill() {  # fill <text>: the text with its placeholders replaced, in $CMD
  CMD=${1//@N@/$NV}; CMD=${CMD//@NP@/${NV%fy}}; CMD=${CMD//@H@/$HP}; CMD=${CMD//@K@/$MARK}
}

# ---- Checkouts ---------------------------------------------------------------------------------------------------------
place() {  # place <mock>: a kit-enabled checkout in $WORK/<mock>, and beside it a repo without the kit in $WORK/<mock>-plain
  local m=$1 p r
  if [[ "$m" == web ]]; then
    p="$WORK/web"; new_git "$p" trunk; mkdir -p "$p/.kit" "$p/src"; printf 'BASE_BRANCH=trunk\n' > "$p/.kit/mock.conf"
    printf '.agent/\n' > "$p/.git/info/exclude"; printf 'x\n' > "$p/src/a.txt"
    git -C "$p" add -A; git -C "$p" commit -qm kit; git -C "$p" switch -qc ship/demo
    git -C "$p" worktree add -q -b task/T1 "$WORK/web-wt" >/dev/null 2>&1
  else
    p="$WORK/workspace"; mkdir -p "$p/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$p/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$p/src/$r" trunk; git -C "$p/src/$r" switch -qc ship/demo; done
    git -C "$p/src/pkga" worktree add -q -b task/T1 "$p/wt-pkga" >/dev/null 2>&1
  fi
  mkdir -p "$p/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": []}}' > "$p/.agent/hawthorne/settings.json"
  new_git "$WORK/$m-plain" trunk
}
use() {  # use <mock>: P the checkout, D the directory the command starts in, A the adapter, G the core's copy
  M=$1 P="$WORK/$1" A="$CORE/tests/mocks/$1/kit/adapter.conf" G=$CORE
  if [[ "$M" == web ]]; then D=$P WT="$WORK/web-wt" SUB="$P/src" CF=".kit"; else D="$P/src/pkga" WT="$P/wt-pkga" SUB=$P CF=".wskit"; fi
}

# ---- Batches, a few at a time ------------------------------------------------------------------------------------------
NJ=0
par() {  # par <function> <args...>
  NJ=$((NJ + 1))
  while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
  {
    pass=0 fail=0 CN=$NJ
    "$@"
    printf '%s %s\n' "$pass" "$fail" > "$WORK/res/$CN.sum"
  } > "$WORK/res/$NJ.out" 2>&1 &
}
collect() {
  local n p f
  wait
  for (( n = 1; n <= NJ; n++ )); do
    cat "$WORK/res/$n.out"
    if read -r p f 2>/dev/null < "$WORK/res/$n.sum"; then pass=$((pass + p)) fail=$((fail + f))
    else out=$(tail -n 5 "$WORK/res/$n.out"); bad "batch $n ended before its last check"; fi
  done
}

# ---- The guard's answer ------------------------------------------------------------------------------------------------
send() {  # send <hook> [<VAR=value>...]: the payload in $CN.in to the hook, from $D; $out holds stdout and stderr, $rc the exit
  local h=$1; shift
  out=$(cd "$D" && env KIT_ADAPTER="$A" "$@" timeout 120 "$G/hooks/$h" < "$WORK/res/$CN.in" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "$h" "$(shown "$CMD")" "$rc" "$out"; fi
  return 0
}
payload() {  # payload: $CMD as the PreToolUse payload Claude Code sends, in $CN.in
  printf '%s' "$CMD" > "$WORK/res/$CN.cmd"
  jq -cn --rawfile c "$WORK/res/$CN.cmd" --arg d "$D" '{session_id: "synthetic", transcript_path: "", cwd: $d, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/res/$CN.in" || exit 2
}
hook() { fill "$1"; payload; send kit-guard-bash.sh "${@:2}"; }  # hook <command> [<VAR=value>...]
WAY_OUT="(^|[^A-Za-z-])-F([^A-Za-z]|$)|(^|[^A-Za-z])user([^A-Za-z]|$)"
is_no() {  # is_no <label>: refused by a rule, not by a guard that broke; with a way out; without the command
  if [[ "$rc" == 2 && "$out" != *"can't run: "* && "$out" != *"failed (exit"* ]] && grep -qE -- "$WAY_OUT" <<<"$out"; then
    if [[ "$out" == *"$MARK"* ]]; then bad "$M, $1: the refusal doesn't print the command: $(shown "$CMD")"; else ok; fi
  else out="exit $rc"$'\n'"$out"; bad "$M, $1: refused, with a way out: $(shown "$CMD")"; fi
}
is_ok() { if [[ "$rc" == 0 ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "$M, $1: passes: $(shown "$CMD")"; fi; }
no() { hook "$2"; is_no "$1"; }  # no <label> <command>
yes_() { hook "$2"; is_ok "$1"; }  # yes_ <label> <command>
unread() {  # unread <label> <command> <ERE> [<VAR=value>...]: R13, refused with the reason
  hook "$2" "${@:4}"
  if [[ "$rc" == 2 && "$out" != *"$MARK"* ]] && grep -qiE -- "$3" <<<"$out"; then ok
  else out="exit $rc"$'\n'"$out"; bad "$M, $1: refused, saying why (/$3/): $(shown "$CMD")"; fi
}

# =====================================================================================================================
# The pairs: a label, the refused form, the passing twin
# =====================================================================================================================
PAIRS=() MENTION=()
pair() { PAIRS+=("$1" "$2" "$3"); }
GC="git commit"

# ---- R8: the flag, and the values that look like it ----
pair "the long flag before the message" "$GC @N@ -m @K@" "$GC -q -m @K@"
pair "the long flag after the message" "$GC -m @K@ @N@" "$GC -m @K@ --no-edit"
pair "the shortest form git takes" "$GC @NP@ -m @K@" "$GC --no-status -m @K@"
pair "one letter more, after the message" "$GC -m @K@ @NP@f" "$GC -m @K@ --no-signoff"
pair "-n alone" "$GC -n -m @K@" "$GC -a -m @K@"
pair "-n after the message; as its value it passes" "$GC -m @K@ -n" "$GC -m -n"
pair "a value of -m, then the flag again" "$GC -m -n -n" "$GC -m -n -m -n"
pair "a bundle that ends in the option with a value" "$GC -anm @K@" "$GC -am @K@"
pair "n before m; after it, it is the message" "$GC -nm @K@" "$GC -mn"
pair "n before m in a longer bundle" "$GC -anmx" "$GC -amn"
pair "a bundle of plain letters" "$GC -an -m @K@" "$GC -as -m @K@"
pair "n first in a bundle" "$GC -na -m @K@" "$GC -sa -m @K@"
pair "n last in a bundle after the message" "$GC -m @K@ -qsn" "$GC -m @K@ -qs"
pair "n before F" "$GC -nF msg.txt" "$GC -Fn"
pair "n before C" "$GC -nC HEAD" "$GC -Cn"
pair "n before c" "$GC -nc HEAD" "$GC -cn"
pair "n before t" "$GC -nt tpl.txt -m @K@" "$GC -tn -m @K@"
pair "n before u" "$GC -nuno -m @K@" "$GC -uno -m @K@"
pair "n before S" "$GC -nS -m @K@" "$GC -Sn -m @K@"
pair "-u takes no word of its own" "$GC -u -n -m @K@" "$GC -unormal -m @K@"
pair "-S takes no word of its own" "$GC -S -n -m @K@" "$GC -S -m @K@"
pair "a later --verify doesn't undo it" "$GC @N@ --verify -m @K@" "$GC --verify -m @K@"
pair "with --amend" "$GC --amend -n --no-edit" "$GC --amend --no-edit"
pair "--author takes a word" "$GC --author 'A <a@example.com>' -n -m @K@" "$GC --author -n -m @K@"
pair "--author with =" "$GC --author=x -n -m @K@" "$GC --author=-n -m @K@"
pair "--message takes a word" "$GC --message @K@ @N@" "$GC --message @N@"
pair "--message with =" "$GC --message=@K@ @N@" "$GC --message=@N@"
pair "--file takes a word" "$GC --file msg.txt -n" "$GC --file -n"
pair "--date takes a word" "$GC --date now -n -m @K@" "$GC --date -n -m @K@"
pair "--template takes a word" "$GC --template t -n -m @K@" "$GC --template -n -m @K@"
pair "--trailer takes a word" "$GC --trailer 'A: b' @N@ -m @K@" "$GC --trailer @N@ -m @K@"
pair "--fixup takes a word" "$GC --fixup HEAD -n" "$GC --fixup -n"
pair "--squash takes a word" "$GC --squash HEAD -n -m @K@" "$GC --squash -n -m @K@"
pair "--cleanup takes a word" "$GC --cleanup strip -n -m @K@" "$GC --cleanup -n -m @K@"
pair "--reuse-message takes a word" "$GC --reuse-message HEAD -n" "$GC --reuse-message -n"
pair "--reedit-message takes a word" "$GC --reedit-message HEAD -n" "$GC --reedit-message -n"
pair "--pathspec-from-file takes a word" "$GC -m @K@ --pathspec-from-file l.txt -n" "$GC -m @K@ --pathspec-from-file -n"
pair "-F takes a word" "$GC -F msg.txt -n" "$GC -F -n"
pair "-C takes a word" "$GC -C HEAD -n" "$GC -C -n"
pair "-t takes a word" "$GC -t tpl.txt -n -m @K@" "$GC -t -n -m @K@"
pair "-- ends the options" "$GC -m @K@ -n -- a.txt" "$GC -m @K@ -- -n"
pair "the long flag after --" "$GC -m @K@ @N@ -- a.txt" "$GC -m @K@ -- a.txt @N@"
pair "a path between options" "$GC a.txt -n -m @K@" "$GC a.txt -m @K@"
pair "a path that holds the flag" "$GC -m @K@ @N@ docs/x.md" "$GC -m @K@ docs/@N@.md"
pair "the flag in double quotes" "$GC \"-n\" -m @K@" "$GC \"-q\" -m @K@"
pair "the flag split by quotes" "$GC --no''-verify -m @K@" "$GC -m --no''-verify"
pair "the flag behind a backslash" "$GC \\-n -m @K@" "$GC -m \\-n"
pair "the flag in \$'...'" "$GC \$'-n' -m @K@" "$GC -m \$'-n'"
pair "commit split by quotes" "git com''mit -n -m @K@" "git com''mit -m @K@"
pair "git split by a backslash" "g\\it commit -n -m @K@" "g\\it commit -m @K@"
pair "the flag on the next line, after a backslash" "$GC -m @K@ \\${NL}  -n" "$GC -m \\${NL}  -n"
pair "another subcommand's -n first" "git log -n 3 && $GC -n -m @K@" "git log -n 3 && $GC -m @K@"
pair "another subcommand's -n after" "$GC -n -m @K@ && git log -n 3" "$GC -m @K@ && git log -n 3"
pair "commit as an argument" "git commit -n -m @K@" "git log --grep commit -n 3"
pair "another command that starts with commit" "git commit -n -m @K@" "git commit-graph write -n"
pair "another git command's own skip" "git commit @N@ -m @K@" "git merge @N@ topic"
pair "CRLF line ends" "$GC -n -m @K@$CR${NL}git status$CR$NL" "$GC -m @K@$CR${NL}git status$CR$NL"
pair "a last newline" "$GC -m @K@ -n$NL" "$GC -m @K@$NL"

# ---- R9: the hooks path ----
pair "a value" "git config @H@ @K@" "git config @H@"
pair "a value, the key in lower case" "git config core.hookspath @K@" "git config --get core.hookspath"
pair "a value, the key in upper case" "git config CORE.HOOKSPATH @K@" "git config --get CORE.HOOKSPATH"
pair "a value, the key in mixed case" "git config Core.HOOKSpath @K@" "git config get Core.HOOKSpath"
pair "an empty value" "git config @H@ ''" "git config --get @H@ ''"
pair "--local" "git config --local @H@ @K@" "git config --local @H@"
pair "--global" "git config --global @H@ @K@" "git config --global --get @H@"
pair "--system" "git config --system @H@ @K@" "git config --system --get-all @H@"
pair "--worktree" "git config --worktree @H@ @K@" "git config --worktree --get @H@"
pair "--file" "git config --file c.ini @H@ @K@" "git config --file c.ini --get @H@"
pair "--file with =" "git config --file=c.ini @H@ @K@" "git config --file=c.ini @H@"
pair "-f" "git config -f c.ini @H@ @K@" "git config -f c.ini @H@"
pair "--type and its word" "git config --type path @H@ @K@" "git config --type path @H@"
pair "set" "git config set @H@ @K@" "git config get @H@"
pair "set with a scope" "git config set --global @H@ @K@" "git config get --global @H@"
pair "set with a comment" "git config set --comment why @H@ @K@" "git config set --comment @H@ user.name @K@"
pair "unset" "git config unset @H@" "git config unset core.editor"
pair "--unset" "git config --unset @H@" "git config --unset core.editor"
pair "--unset-all" "git config --unset-all @H@" "git config --unset-all core.editor"
pair "--unset with a scope" "git config --local --unset @H@" "git config --local --unset core.pager"
pair "--add" "git config --add @H@ @K@" "git config --add core.editor @K@"
pair "--replace-all" "git config --replace-all @H@ @K@" "git config --replace-all core.editor @K@"
pair "removing the section" "git config --remove-section core" "git config --remove-section alias"
pair "removing the section, the new way" "git config remove-section core" "git config remove-section alias"
pair "renaming the section" "git config --rename-section core kore" "git config --rename-section alias kore"
pair "renaming the section, the new way" "git config rename-section core kore" "git config rename-section alias kore"
pair "the key as another key's value" "git config @H@ user.name" "git config user.name @H@"
pair "a key that only starts like it" "git config @H@ @K@" "git config @H@ology @K@"
pair "reading where it is set" "git config --unset @H@" "git config --show-origin --get @H@"
pair "reading its scope" "git config @H@ @K@" "git config --show-scope --get-all @H@"
pair "reading by pattern" "git config @H@ @K@" "git config --get-regexp 'core.hookspath'"
pair "reading, then a commit" "git config @H@ @K@ && $GC -m @K@" "git config --get @H@ && $GC -m @K@"
pair "the key split by quotes" "git config core.'hooks'Path @K@" "git config --get core.'hooks'Path"
pair "-c for one command" "git -c @H@=/dev/null commit -m @K@" "git -c core.editor=@H@ commit -m @K@"
pair "-c, the key in lower case" "git -c core.hookspath=@K@ commit -m x" "git -c user.name=core.hookspath commit -m x"
pair "-c in quotes" "git -c '@H@=@K@' commit -m x" "git -c 'user.name=@H@=x' commit -m x"
pair "-c after another -c" "git -c a.b=c -c @H@= commit -m @K@" "git -c a.b=c -c d.e= commit -m @K@"
pair "--config-env with =" "git --config-env=@H@=VAR commit -m @K@" "git --config-env=core.editor=VAR commit -m @K@"
pair "--config-env and its word" "git --config-env @H@=VAR commit -m @K@" "git --config-env core.editor=VAR commit -m @K@"
pair "GIT_CONFIG_KEY_0" "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=@H@ GIT_CONFIG_VALUE_0=@K@ $GC -m x" \
  "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.editor GIT_CONFIG_VALUE_0=@H@ $GC -m x"
pair "GIT_CONFIG_KEY_12, lower case" "GIT_CONFIG_KEY_12=core.hookspath $GC -m @K@" "GIT_CONFIG_KEY_12=core.pager $GC -m @K@"
pair "GIT_CONFIG_KEY_0 behind env" "env GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=@H@ GIT_CONFIG_VALUE_0=@K@ $GC -m x" \
  "env NOTE=@H@ $GC -m @K@"
pair "GIT_CONFIG_KEY_0 in an export" "export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=@H@ GIT_CONFIG_VALUE_0=@K@; $GC -m x" \
  "export NOTE=@H@; $GC -m @K@"
pair "GIT_CONFIG_PARAMETERS" "GIT_CONFIG_PARAMETERS=\"'@H@=@K@'\" $GC -m x" "GIT_CONFIG_PARAMETERS=\"'core.editor=@K@'\" $GC -m x"
pair "GIT_CONFIG_PARAMETERS in an export" "export GIT_CONFIG_PARAMETERS=\"'@H@'='@K@'\" && $GC -m x" "echo GIT_CONFIG_PARAMETERS=@H@ && $GC -m x"

# ---- R11: where the command stands ----
at() { pair "$1" "${2//@@/$GC -n -m @K@}" "${2//@@/$GC -m @K@}"; }  # at <label> <text>: @@ is the commit, with -n and without
at "after cd" "cd sub && @@"
at "after ;" "true; @@"
at "after && with no blanks" "true&&@@"
at "after ||" "false || @@"
at "after |" "true | @@"
at "after &" "sleep 0 & @@"
at "after a newline" "git add a.txt$NL@@"
at "after a blank line and blanks" "git add a.txt$NL$NL$TAB @@"
at "after a commit that is fine" "$GC -m one; @@"
at "after an echo of a mention" "echo '$GC -m x' && @@"
at "in a group" "(@@)"
at "in a group after cd" "( cd sub && @@ )"
at "in braces" "{ @@; }"
at "before ;" "@@;"
at "before a pipe" "@@ 2>&1 | tail -n 5"
at "before ||" "@@ || true"
at "in an if" "if true; then @@; fi"
at "as an if's test" "if @@; then echo done; fi"
at "in an if over lines" "if true${NL}then$NL  @@${NL}fi"
at "in an else" "if false; then :; else @@; fi"
at "in a for" "for x in 1 2; do @@; done"
at "in a while" "while true; do @@; break; done"
at "in a case arm" "case x in x) @@;; esac"
at "after !" "! @@"
at "after an assignment" "A=1 @@"
at "after a quoted assignment" "A='x y' B=\"c d\" @@"
at "after a redirection" ">/dev/null @@"
at "after a redirection with a number and a blank" "2> err.txt @@"
at "git by path" "/usr/bin/@@"
pair "the flag after a redirection" "$GC -m @K@ >out.txt -n" "$GC -m @K@ > -n"
pair "the flag after 2>&1" "$GC -m @K@ 2>&1 -n" "$GC -m @K@ 2>&1"

glob() { pair "git $1" "git $1 commit -n -m @K@" "git $1 commit -m @K@"; }
for g in '-C sub' "-C 'a b'" '-C log' '-c user.name=x' "-c user.name='x y'" '--git-dir=.git' '--git-dir .git' '--work-tree .' '--work-tree=.' '--namespace x' \
  '--attr-source HEAD' '-p' '-P' '--no-pager' '--exec-path=/x' '--no-optional-locks' '--literal-pathspecs' '-C sub -c a.b=c --no-pager'; do glob "$g"; done
pair "a global option's value that is a subcommand's name" "git -C log commit -n -m @K@" "git -C commit log -n 3"
pair "global options before config" "git -C sub --no-pager config @H@ @K@" "git -C sub --no-pager config @H@"

for w in env 'env A=b' 'env -i' 'env -u X' 'env -i A=b C=d' 'env --unset=X' 'env --' '/usr/bin/env' sudo 'sudo -u root' 'sudo -E' 'sudo -n -u root' 'sudo --' \
  'timeout 5' 'timeout -s KILL 5' 'timeout --signal=KILL 5' 'timeout -k 1 5s' 'timeout --foreground 5' nohup nice 'nice -n 5' command exec 'exec -a x' \
  time 'time -p' setsid 'stdbuf -oL' 'stdbuf -o L' 'ionice -c 3' 'sudo -u root env A=b timeout 5' 'A=1 env B=2'; do at "behind $w" "$w @@"; done
pair "a hooks path behind env" "env A=b git config @H@ @K@" "env A=b git config @H@"
pair "a hooks path behind sudo" "sudo -u root git config --system @H@ @K@" "sudo -u root git config --system --get @H@"
pair "a hooks path behind timeout, after cd" "cd sub && timeout 5 git config --unset @H@" "cd sub && timeout 5 git config --get @H@"

at "bash -c in single quotes" "bash -c '@@'"
at "bash -c in double quotes" "bash -c \"@@\""
at "sh -c" "sh -c '@@'"
at "bash by path" "/bin/bash -c '@@'"
at "bash -lc" "bash -lc '@@'"
at "bash with options before -c" "bash -e -o pipefail -c '@@'"
at "bash with a bundle that takes a word" "bash -euo pipefail -c '@@'"
at "bash -c after cd inside" "bash -c 'cd sub && @@'"
at "bash -c with lines inside" "bash -c 'true$NL@@$NL'"
at "bash -c behind wrappers" "cd sub && sudo -u root timeout 5 bash -c '@@'"
at "bash -c with a wrapper inside" "bash -c 'env A=b @@'"
at "eval in single quotes" "eval '@@'"
at "eval in double quotes" "eval \"@@\""
at "eval of plain words" "eval @@"
at "eval of two strings" "eval 'true;' '@@'"
pair "bash -c, a quoted message inside" "bash -c '$GC -m \"a b\" -n'" "bash -c '$GC -m \"a -n\"'"
pair "bash -c, escaped quotes inside" "bash -c \"$GC -m \\\"a b\\\" -n\"" "bash -c \"$GC -m \\\"a -n\\\"\""
pair "bash -c, single quotes put back" "bash -c '$GC -m '\\''a b'\\'' -n'" "bash -c '$GC -m '\\''a -n'\\'"
pair "bash -c, and words that aren't its script" "bash -c '$GC -n -m @K@' x" "bash -c 'echo \"\$1\"' x $GC -n"
pair "bash -c, a hooks path" "bash -c 'git config @H@ @K@'" "bash -c 'git config @H@'"
pair "eval, a hooks path" "eval \"git config @H@ @K@\"" "eval \"git config --get @H@\""

# ---- R10: the end of a quoted text, read right; the flag stands inside it or after it ----
pair "single quotes" "$GC -m 'fix @K@' -n" "$GC -m 'fix @K@ -n'"
pair "double quotes" "$GC -m \"fix @K@\" @N@" "$GC -m \"fix @K@ @N@\""
pair "an escaped quote in double quotes" "$GC -m \"a \\\" b\" -n" "$GC -m \"a \\\" b -n\""
pair "a backslash before the closing quote" "$GC -m \"a \\\\\" -n" "$GC -m \"a \\\\ -n\""
pair "a backslash in single quotes" "$GC -m 'a \\' -n" "$GC -m 'a \\ -n'"
pair "an apostrophe in double quotes" "$GC -m \"it's\" -n" "$GC -m \"it's -n\""
pair "a quote in single quotes" "$GC -m 'say \"' -n" "$GC -m 'say \" -n'"
pair "an escaped apostrophe outside quotes" "$GC -m it\\'s -n" "$GC -m it\\'s\\ -n"
pair "an apostrophe in \$'...'" "$GC -m \$'it\\'s' -n" "$GC -m \$'it\\'s -n'"
pair "a # in a word is no comment" "$GC -m a#b -n" "$GC -m a #b -n"
pair "a comment ends with its line" "$GC -m a # -n$NL$GC -n -m b" "$GC -m a # -n$NL$GC -m b"
pair "an apostrophe in a comment" "# it's fine$NL$GC -n -m a" "# it's fine$NL$GC -m a"
pair "two messages" "$GC -m 'a' -m 'b -n' -n" "$GC -m 'a' -m 'b -n'"
pair "a \$( ) in the message" "$GC -m \"\$(cat m.txt)\" -n" "$GC -m \"\$(cat m.txt) -n\""
pair "another command's -n in a \$( )" "$GC -m \"\$(git log -n 1 --format=%s)\" -n" "$GC -m \"\$(git log -n 1 --format=%s)\""
pair "quotes in a \$( ) in quotes" "$GC -m \"a \$(echo \"b c\") d\" -n" "$GC -m \"a \$(echo \"b c\") d -n\""
pair "a ) in quotes in a \$( ) in quotes" "$GC -m \"a \$(echo \")\") d\" -n" "$GC -m \"a \$(echo \")\") d -n\""
pair "a \$( ) in a \$( )" "$GC -m \"\$(echo \"\$(echo \"x\")\")\" -n" "$GC -m \"\$(echo \"\$(echo \"x\")\") -n\""
pair "a \$( ) with no quotes" "$GC -m \$(echo x) -n" "$GC -m \$(echo -n)"
pair "backticks in the message" "$GC -m \"\`date\`\" -n" "$GC -m \"\`date\` -n\""
pair "\${ } in the message" "$GC -m \"\${MSG:-a}\" -n" "$GC -m \"\${MSG:-a} -n\""
pair "a shift isn't a heredoc" "echo \$((1<<2)); $GC -n -m a" "echo \$((1<<2)); $GC -m a"
pair "<<< isn't a heredoc" "cat <<< EOF$NL$GC -n -m a${NL}EOF" "cat << EOF$NL$GC -n -m a${NL}EOF"

BODY="feat: it's \"done\" (almost$NL${NL}- a \`tick\`, a ) and a \$HOME$NL- $GC -n and @N@ are refused$NL- git config @H@ x, too"
CC_MSG="$GC -m \"\$(cat <<'EOF'$NL$BODY$NL${NL}Co-Authored-By: A <a@example.com>${NL}EOF$NL)\""
pair "the message Claude Code writes, then the flag" "$CC_MSG -n" "$CC_MSG"
pair "the message Claude Code writes, the flag before it" "${CC_MSG/$GC/$GC @N@}" "git add a.txt && $CC_MSG && git status"
pair "the message Claude Code writes, then another commit" "$CC_MSG$NL$GC -n -m b" "$CC_MSG$NL$GC -m b"
pair "a heredoc to -F -" "$GC -n -F - <<'EOF'$NL$BODY${NL}EOF" "$GC -F - <<'EOF'$NL$BODY${NL}EOF"
pair "the flag after the heredoc's word" "$GC -F - <<'EOF' -n$NL$BODY${NL}EOF" "$GC -F - <<'EOF' -q$NL$BODY${NL}EOF"
pair "a command after a heredoc's word" "cat <<'EOF'; $GC -n -m a$NL$BODY${NL}EOF" "cat <<'EOF'; $GC -m a$NL$BODY${NL}EOF"
pair "a command after a heredoc" "cat <<'EOF'$NL$BODY${NL}EOF$NL$GC -n -m a" "cat <<'EOF'$NL$BODY${NL}EOF$NL$GC -m a"
pair "a heredoc with a plain word" "$GC -F - <<EOF$NL- it's -n${NL}EOF$NL$GC -n -m a" "$GC -F - <<EOF$NL- it's -n${NL}EOF$NL"
pair "a heredoc's word in double quotes" "$GC -F - <<\"E F\"$NL- it's -n${NL}E F$NL$GC -n -m a" "$GC -F - <<\"E F\"$NL- it's -n${NL}E F"
pair "a heredoc's word behind a backslash" "$GC -F - <<\\EOF$NL- it's -n${NL}EOF$NL$GC -n -m a" "$GC -F - <<\\EOF$NL- it's -n${NL}EOF"
pair "<<- takes tabs before the end" "cat <<-'EOF'$NL${TAB}it's$NL${TAB}EOF$NL$GC -n -m a" "cat <<-'EOF'$NL${TAB}it's$NL$TAB$GC -n -m a$NL${TAB}EOF"
pair "<< doesn't" "cat <<'EOF'$NL${TAB}EOF${NL}EOF$NL$GC -n -m a" "cat <<'EOF'$NL${TAB}EOF$NL$GC -n -m a${NL}EOF"
pair "a longer word doesn't end it" "cat <<'EOF'${NL}EOFS${NL}EOF$NL$GC -n -m a" "cat <<'EOF'${NL}EOFS$NL$GC -n -m a${NL}EOF"
pair "two heredocs on one line" "cat <<A - <<'B'${NL}it's${NL}A${NL}a \"${NL}B$NL$GC -n -m a" "cat <<A - <<'B'${NL}it's${NL}A$NL$GC -n -m \"${NL}B$NL$GC -m a"
pair "a heredoc with CRLF ends" "$GC -F - <<'EOF'$CR${NL}it's -n$CR${NL}EOF$CR$NL$GC -n -m a" "$GC -F - <<'EOF'$CR${NL}it's -n$CR${NL}EOF$CR$NL"
pair "a <<< to -F -" "$GC -F - <<< '$GC @N@' -n" "$GC -F - <<< '$GC @N@'"

# ---- R10: mentions that pass ----
MENTION=(
  "$GC -m 'docs: $GC -n, $GC @N@ and git config @H@ x are refused'" "$GC -m \"refuse $GC @N@; $GC -n && git config @H@ x\""
  "$GC -m 'one$NL$NL$GC @N@ -m x${NL}git config @H@ /dev/null$NL'" "$GC -F msg-@N@.txt" "$GC -F docs/@H@.txt -- @N@.md"
  "echo $GC -n" "echo $GC @N@ -m x" "echo '$GC @N@'" "echo \"run: git config @H@ .githooks\"" "printf '%s\\n' '$GC -n' > notes.txt"
  "echo git config @H@ x" "echo \"it isn't $GC @N@\"" "echo '$GC @N@' | $GC -F -"
  "grep -rn '$GC @N@' docs" "grep -n $GC docs/a.md" "grep -rn -- @N@ hooks lib" "grep -rin core.hookspath ." "git grep -n '$GC @N@'"
  "git grep -n @H@" "git log --grep=@N@ -n 5" "git log -S@H@ --oneline -n 3" "git diff -- docs/@N@.md && $GC -m @K@"
  "# $GC @N@ -m x" "# git config @H@ x${NL}git status" "git status # then $GC -n -m x"
  "kit-info health @N@" "kit-info health @N@ && $GC -m @K@" "$GC -m @K@ && kit-info health @N@" "npm run commit -- @N@" "head -n 5 a.txt; $GC -m @K@"
  "sed -n 1,5p a.txt && $GC -m @K@" "sort -n a.txt | $GC -F -" "NOTE='$GC -n' $GC -m @K@"
  "cat > notes.md <<'EOF'$NL$GC @N@ -m x${NL}git config @H@ /dev/null${NL}it's${NL}EOF" "cat <<EOF >> notes.md${NL}$GC -n -m x${NL}EOF${NL}git add notes.md && $GC -m @K@"
  "gh pr create --title x --body \"\$(cat <<'EOF'${NL}It's $GC @N@ (and git config @H@ x)${NL}EOF$NL)\""
  "git tag -n && git stash push -m '$GC -n'" "git config user.name '$GC -n'" "git config --get-regexp 'core\\.hooks.*'" "git config --list" "git config list"
  # the known limit that plan.md names: a second level of quoting
  "bash -c \"bash -c '$GC -n -m @K@'\"" "bash -c 'eval \"$GC -n -m @K@\"'" "eval \"bash -c '$GC -n -m @K@'\"" "bash -c \"bash -c 'git config @H@ @K@'\""
)

# ---- R13: cut off, and the same text closed ----
CUT=() ANY=()
cut() { CUT+=("$1" "$2" "$3"); }  # cut <label> <the cut command> <the closed one>
cut "in single quotes" "$GC -m 'fix @K@" "$GC -m 'fix @K@'"
cut "in double quotes" "$GC -m \"fix @K@" "$GC -m \"fix @K@\""
cut "in \$'...'" "$GC -m \$'fix @K@\\'" "$GC -m \$'fix @K@\\''"
cut "in single quotes, over lines" "git add a$NL$GC -m 'fix @K@${NL}more$NL" "git add a$NL$GC -m 'fix @K@${NL}more$NL'"
cut "in a \$( in quotes" "$GC -m \"\$(cat m.txt" "$GC -m \"\$(cat m.txt)\""
cut "in quotes after a \$( )" "$GC -m \"\$(cat m.txt)" "$GC -m \"\$(cat m.txt)\" -q"
cut "in a \$( with no quotes" "$GC -m \$(cat m.txt" "$GC -m \$(cat m.txt)"
cut "in a heredoc" "$GC -F - <<'EOF'${NL}fix @K@" "$GC -F - <<'EOF'${NL}fix @K@${NL}EOF"
cut "in a heredoc in a \$( )" "$GC -m \"\$(cat <<'EOF'${NL}fix @K@$NL)\"" "$GC -m \"\$(cat <<'EOF'${NL}fix @K@${NL}EOF$NL)\""
cut "in a heredoc whose end has a blank" "$GC -F - <<'EOF'${NL}fix @K@${NL}EOF " "$GC -F - <<'EOF'${NL}fix @K@${NL}EOF "$'\nEOF'
cut "a commit before the cut" "$GC -m @K@; echo 'x" "$GC -m @K@; echo 'x'"
cut "the hooks path, only read" "git config --get @H@ '@K@" "git config --get @H@ '@K@'"
cut "a hook that is only read" "cat '.githooks/pre-commit" "cat '.githooks/pre-commit'"
cut "inside a bash -c" "bash -c '$GC -m \"@K@'" "bash -c '$GC -m \"@K@\"'"
ANY=("echo 'fix @K@" "echo \"fix" "echo \$(date" "git log --grep 'x" "git status; cat <<'EOF'${NL}x" "echo \$'x")

# =====================================================================================================================
# The batches
# =====================================================================================================================
b_parses() {
  local i c
  M=fixture
  for (( i = 0; i < ${#PAIRS[@]}; i += 3 )); do
    for c in "${PAIRS[i + 1]}" "${PAIRS[i + 2]}"; do fill "$c"; if out=$(bash -n -c "$CMD" 2>&1); then ok; else bad "fixture: bash parses: $(shown "$CMD")"; fi; done
  done
  for c in "${MENTION[@]}"; do fill "$c"; if out=$(bash -n -c "$CMD" 2>&1); then ok; else bad "fixture: bash parses: $(shown "$CMD")"; fi; done
  for (( i = 0; i < ${#CUT[@]}; i += 3 )); do fill "${CUT[i + 2]}"; if out=$(bash -n -c "$CMD" 2>&1); then ok; else bad "fixture: bash parses: $(shown "$CMD")"; fi; done
}
b_pairs() {  # b_pairs <mock> <part>
  local i; use "$1"
  for (( i = $2 * 3; i < ${#PAIRS[@]}; i += PARTS * 3 )); do no "${PAIRS[i]}" "${PAIRS[i + 1]}"; yes_ "${PAIRS[i]}, the twin" "${PAIRS[i + 2]}"; done
}
b_mention() {  # b_mention <mock> <part>
  local i; use "$1"
  for (( i = $2; i < ${#MENTION[@]}; i += PARTS )); do yes_ "a mention" "${MENTION[i]}"; done
}
b_cut() {
  local i c; use "$1"
  for (( i = 0; i < ${#CUT[@]}; i += 3 )); do
    unread "cut off ${CUT[i]}" "${CUT[i + 1]}" 'quote|heredoc|clos|cut off|read|end'
    yes_ "the same, closed: ${CUT[i]}" "${CUT[i + 2]}"
  done
  for c in "${ANY[@]}"; do yes_ "cut off, but it names no commit, key or hook" "$c"; done
}

# ---- NUL: it can stand in the JSON only. bash drops it from the command it reads. ----
b_nul() {
  local t; use "$1"
  for t in '-m zqmark\u0000 -n' '-\u0000n -m zqmark'; do
    CMD="$GC $t"
    printf '{"session_id":"synthetic","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}}' "$D" "$CMD" > "$WORK/res/$CN.in"
    send kit-guard-bash.sh
    if [[ "$rc" == 2 ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "$M, a NUL in the payload hides no flag: $CMD"; fi
  done
}

# ---- awk, replaced ----
stub() {  # stub <name> <body>: a directory whose awk is <body>; AWK is the real one, F and N hold its output and size
  mkdir -p "$WORK/awk-$1"
  printf '%s\n' '#!/usr/bin/env bash' "AWK=$REAL_AWK" \
    'real() { F=$(mktemp) || exit 9; trap '\''rm -f "$F"'\'' EXIT; "$AWK" "$@" > "$F" || exit $?; N=$(wc -c < "$F"); }' "$2" > "$WORK/awk-$1/awk"
  chmod +x "$WORK/awk-$1/awk"
}
stubs() {
  stub fails 'cat >/dev/null; exit 2'
  stub nothing 'cat >/dev/null; exit 0'
  stub early 'real "$@"; head -c $((N / 2)) "$F"'
  stub nolast 'real "$@"; sed '\''$d'\'' "$F"'
  stub killed 'real "$@"; head -c $((N / 2)) "$F"; kill -9 $$'
  stub loud 'real "$@"; cat "$F"; exit 1'
  stub whole 'real "$@"; cat "$F"'
}
b_awk() {
  local s p; use "$1"
  for s in fails nothing early nolast killed loud; do
    p="PATH=$WORK/awk-$s:$PATH"
    unread "awk ($s), a plain commit" "$GC -m @K@" 'awk|read' "$p"
    unread "awk ($s), the flag" "$GC -n -m @K@" 'awk|read' "$p"
    hook "git status" "$p"; is_ok "awk ($s), a command that names none of it"
  done
  hook "$GC -m @K@" "PATH=$WORK/awk-whole:$PATH"; is_ok "awk through the stub, unchanged"
  hook "$GC -n -m @K@" "PATH=$WORK/awk-whole:$PATH"; is_no "awk through the stub, unchanged, the flag"
  D="$WORK/$M-plain"; hook "$GC -m @K@" "PATH=$WORK/awk-fails:$PATH"; is_ok "awk (fails), outside the kit"
}

# ---- The library ----
b_lib() {
  local s l; use "$1"
  for s in whole missing empty folder deadlink unreadable; do
    G="$WORK/core-$M-$s"; mkdir -p "$G"; cp -R "$CORE/hooks" "$CORE/lib" "$G/" || exit 2
    l="$G/lib/kit-words.sh"
    case "$s" in
      whole) no "the core's copy, whole" "$GC -n -m @K@"; yes_ "the core's copy, whole" "$GC -m @K@"; continue ;;
      missing) rm -f "$l" ;;
      empty) : > "$l" ;;
      folder) rm -f "$l"; mkdir "$l" ;;
      deadlink) rm -f "$l"; ln -s "$G/none.sh" "$l" ;;
      unreadable) : >> "$l"; chmod 000 "$l"; if [[ -r "$l" ]]; then echo "# SKIP $M: mode 000 is readable here"; continue; fi ;;
    esac
    unread "the library ($s), a commit" "$GC -m @K@" 'kit-words'
    unread "the library ($s), the flag" "$GC -n -m @K@" 'kit-words'
    [[ "$s" == empty ]] || unread "the library ($s), any command, as for the other libraries" "git status" 'kit-words'
  done
}

# ---- The scope: the directory the command starts in ----
b_scope() {
  local plain c; use "$1"; plain="$WORK/$M-plain"
  for D in "$WT" "$SUB"; do
    no "in ${D#"$WORK"/}" "$GC -n -m @K@"; no "in ${D#"$WORK"/}" "git config @H@ @K@"; yes_ "in ${D#"$WORK"/}" "$GC -m @K@"
  done
  use "$M"; no "from the kit, after a cd out of it" "cd $plain && $GC -n -m @K@"
  D=$plain
  for c in "$GC -n -m @K@" "$GC @N@ -m @K@" "git config @H@ @K@" "git -c @H@=x commit -m @K@" "bash -c '$GC -n -m @K@'" "$GC -m 'fix @K@" "cd $P && $GC -n -m @K@"; do
    yes_ "outside the kit" "$c"
  done
}

# ---- Nothing exempts it, and the action-script rule comes first ----
b_allow() {
  local f; use "$1"
  P="$WORK/$M-allow"
  if [[ "$M" == web ]]; then D=$P; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; f="mockhost deploy --prod"
  else D="$P/src/pkga"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"; new_git "$D" trunk; f="wsctl release"; fi
  mkdir -p "$P/.agent"
  hook "$f"; code "$M, fixture: the kit refuses $f" 2
  printf '%s\n' 'git' '.*' > "$P/$CF/allow-commands"
  : > "$P/.agent/allow-test-edits"
  yes_ "fixture: the allow-commands line is read" "$f"
  no "an allow-commands line" "$GC -n -m @K@"; no "an allow-commands line" "$GC -m @K@ @N@"
  no "an allow-commands line" "git config @H@ @K@"; no "an allow-commands line" "git -c @H@=x commit -m @K@"
  yes_ "an allow-commands line, a plain commit" "$GC -m @K@"
  unread "an allow-commands line, a cut command" "$GC -m 'fix @K@" 'quote|heredoc|clos|cut off|read|end'
}
b_order() {
  local d=.agent/actions; use "$1"; [[ "$M" == web ]] || d=.agent/for-you
  hook "bash $d/01-x.sh; $GC -n -m x"
  code "$M, an action script beside the flag" 2; has "$M, the action-script rule answers first" "running a user action script"
}

# ---- R13's cost ----
rep() { local s; printf -v s '%*s' "$2" ''; printf '%s' "${s// /$1}"; }  # rep <text> <times>
b_cost() {
  local a=$2 msg s t; use "$1"
  if [[ "$a" == line ]]; then msg=$(rep 'a plain sentence, née \"synthetic\", for \$5 (each); ' 20000)  # 1 MB on one line
  else msg=$(rep "- a short line, it's synthetic$NL" 3400); fi  # 100 KB
  s=$EPOCHSECONDS; yes_ "a message of ${#msg} characters ($a)" "$GC -m \"$msg\""; t=$((EPOCHSECONDS - s))
  if (( t < 30 )); then ok; else out="$t s"; bad "$M, $a: answers within 30 s"; fi
  s=$EPOCHSECONDS; no "the flag after a message of ${#msg} characters ($a)" "$GC -m \"$msg\" -n"; t=$((EPOCHSECONDS - s))
  if (( t < 30 )); then ok; else out="$t s"; bad "$M, $a, with the flag: answers within 30 s"; fi
}

# ---- R14: a run's guard, in today's words ----
run_no() {  # run_no <reason> <command>
  fill "$2"; payload; send hawthorne-guard.sh
  if [[ "$rc" == 2 && "$out" == *"$RUN_PREFIX$1."* ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "$M, in a run: refused as '$1': $(shown "$CMD")"; fi
}
b_run() {
  local c h="skipping git hooks" g="changing git config, remotes or raw refs"; use "$1"
  for c in "$GC @N@ -m @K@" "$GC -m @K@ @N@" "$GC -n -m @K@" "$GC -anm @K@" "git -c @H@=x commit -m @K@" "cd sub && $GC -n -m @K@" "bash -c '$GC @N@ -m x'" \
    "$GC -F - <<'EOF'${NL}docs: @N@ is refused${NL}EOF" "echo @H@"; do run_no "$h" "$c"; done
  for c in "git config @H@ @K@" "git config --unset @H@" "git config --get @H@"; do run_no "$g" "$c"; done
  fill "$GC -m @K@"; payload; send hawthorne-guard.sh; is_ok "in a run, a plain commit"
}

for m in web workspace; do place "$m"; done
stubs
par b_parses
for m in web workspace; do
  for (( k = 0; k < PARTS; k++ )); do par b_pairs "$m" "$k"; par b_mention "$m" "$k"; done
  for b in b_cut b_nul b_awk b_lib b_scope b_allow b_order b_run; do par "$b" "$m"; done
  par b_cost "$m" line; par b_cost "$m" lines
done
collect
finish
