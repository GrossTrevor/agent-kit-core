#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# shellcheck disable=SC2030,SC2031  # each batch runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-change, review r1 of the shell guard's word reader and hook rule (R9-R13, R17-R19). Both mocks.
#   F1  a case ... esac inside $( ): an arm's ) doesn't end the substitution.
#   F2  git config's options that take a value, short, abbreviated, and joined by =.
#   F3  the wrappers' options that take a value: env -a and --argv0, and abbreviated long ones.
#   F4  a cd in eval counts for what follows; in bash -c it ends with the script.
#   F5  from a workspace's root, a link to a member's hooks directory or hook.
#   F6  a library cut off after any function but its last refuses everything.
#   F8  many relative cds stay cheap, and the hook behind them is still seen.
# F7 (a shift in an array index or in $[ ]) is a known limit and has no case here.
# Each refused form stands beside one that passes, one change apart. A refusal has to be the one that a plain form gets
# (a skipping commit, a changed hooks path, a removed hook), so that one for another reason, such as a command that
# "can't be read", doesn't count; the texts themselves aren't held.
# Not here, because git reads it otherwise than it looks: git config <key> --type path sets the key to "--type".
# The commit's skip flag and the setting stand as @N@ and @H@, because the session's own guards read command lines.
# No command is ever run: each is text for the hook, checked to parse as bash (bash -n).
# Synthetic data only; needs no git history of this repo. SHOW=1 prints each answer, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CLAUDE_PROJECT_DIR CORE_HOME BASH_ENV
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_KIT_MODES ACTIONS_DIR DATABASE_URL DIRECT_URL
unset POSTGRES_URL LOCAL_DB_HOSTS GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_PREFIX GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS CDPATH
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
umask 022
JOBS=4 PARTS=3
NV="--no""-verify" HP="core.hooks""Path"
NL=$'\n'
REAL_REALPATH=$(command -v realpath) || { echo "Bail out! realpath isn't on PATH"; exit 2; }
mkdir -p "$WORK/res"
cd "$WORK" || exit 2
shown() { local s=${1:0:200}; printf '%s' "${s//$'\n'/⏎}"; }
fill() { CMD=${1//@N@/"$NV"}; CMD=${CMD//@H@/"$HP"}; CMD=${CMD//@R@/"$R"}; }  # fill <text>: with its placeholders replaced, in $CMD

# ---- Checkouts ---------------------------------------------------------------------------------------------------------
# For each mock a repo whose hooks path is .githooks (gh), and for the workspace one more with git's default (def).
where() { if [[ "$1" == web ]]; then R="$WORK/web-$2"; else R="$WORK/workspace/src/$2"; fi; }
place() {  # place <mock>
  local m=$1 n f
  if [[ "$m" == workspace ]]; then mkdir -p "$WORK/workspace/.wskit"; printf 'BASE_BRANCH=main\n' > "$WORK/workspace/.wskit/kit.conf"; fi
  for n in gh def; do
    where "$m" "$n"
    new_git "$R" main
    if [[ "$m" == web ]]; then mkdir -p "$R/.kit"; printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf"; fi
    for f in .githooks/pre-commit .githooks-old/pre-commit src/a.txt src/.githooks/pre-commit build/x; do mkdir -p "$R/${f%/*}"; printf 'synthetic\n' > "$R/$f"; done
    ln -s .githooks "$R/h"; ln -s src "$R/s"
    git -C "$R" add -A; git -C "$R" commit -qm base; mkdir -p "$R/.git/hooks"
    [[ "$n" == def ]] || git -C "$WORK" config --file "$R/.git/config" "$HP" .githooks || exit 2
  done
}
use() {  # use <mock>: R the checkout, D the directory the command starts in, A the adapter, G the core's copy
  M=$1 A="$CORE/tests/mocks/$1/kit/adapter.conf" G=$CORE
  where "$1" gh; D=$R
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
CN=0
hook() {  # hook <command> [<VAR=value>...]: the command as Claude Code's payload, from $D; $out the output, $rc the exit
  fill "$1"; shift
  printf '%s' "$CMD" > "$WORK/res/$CN.cmd"
  jq -cn --rawfile c "$WORK/res/$CN.cmd" --arg d "$D" '{session_id: "synthetic", transcript_path: "", cwd: $d, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/res/$CN.in" || exit 2
  out=$(cd "$D" && env KIT_ADAPTER="$A" "$@" timeout 120 "$G/hooks/kit-guard-bash.sh" < "$WORK/res/$CN.in" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ from %s: %s\nexit %s\n%s\n' "${D#"$WORK/"}" "$(shown "$CMD")" "$rc" "$out"; fi
  return 0
}
declare -A PLAIN=([skip]="git commit @N@ -m x" [path]="git config @H@ x" [hook]="rm .githooks/pre-commit") REF=()
refs() {  # refs <mock>: what each plain form is told, in REF
  local k; use "$1"
  for k in skip path hook; do
    hook "${PLAIN[$k]}"; code "$M, fixture: the plain form ($k) is refused" 2
    if [[ -n "$out" && "$out" != *"can't run: "* && "$out" != *"failed (exit"* ]]; then ok; else bad "$M, fixture: the plain form ($k) is refused by a rule"; fi
    REF[$M-$k]=$out
  done
  if [[ "${REF[$M-skip]}" != "${REF[$M-path]}" && "${REF[$M-skip]}" != "${REF[$M-hook]}" ]]; then ok; else bad "$M, fixture: the refusals can be told apart"; fi
}
no() {  # no <skip|path|hook> <label> <command> [<VAR=value>...]: refused as the plain form is
  hook "$3" "${@:4}"
  if [[ "$rc" == 2 && "$out" == "${REF[$M-$1]}" ]]; then ok
  else out="exit $rc"$'\n'"$out"; bad "$M, $2: refused, as a plain one is ($1): $(shown "$CMD")"; fi
}
yes_() {  # yes_ <label> <command> [<VAR=value>...]
  hook "$2" "${@:3}"
  if [[ "$rc" == 0 ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "$M, $1: passes: $(shown "$CMD")"; fi
}
cant() {  # cant <label> <command> [<VAR=value>...]: refused because the guard can't tell, and it says something
  hook "$2" "${@:3}"
  if [[ "$rc" == 2 && -n "$out" ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "$M, $1: refused: $(shown "$CMD")"; fi
}

# =====================================================================================================================
# The pairs: a kind, a label, the refused form, the passing twin. All from the root of gh.
# =====================================================================================================================
PAIRS=()
pair() { PAIRS+=("$1" "$2" "$3" "$4"); }
GC="git commit"

# ---- F1: a case inside $( ) ----
subst() {  # subst <label> <body>: the body in $( ), in double quotes and not, before a commit, in one, and before a change
  pair skip "F1, $1, in double quotes" "m=\"\$($2)\"$NL$GC -m \"\$m\" -n" "m=\"\$($2)\"$NL$GC -m \"\$m\""
  pair skip "F1, $1, in double quotes, as the message" "$GC -m \"\$($2)\" -n" "$GC -m \"\$($2)\""
  pair skip "F1, $1, unquoted, as the message" "$GC -m \$($2) -n" "$GC -m \$($2)"
  pair hook "F1, $1, unquoted, before a change" "x=\$($2); rm h/pre-commit" "x=\$($2); rm s/a.txt"
}
subst "one arm" "case x in x) echo 1;; esac"
subst "a last arm without ;;" "case x in x) echo 1; esac"
subst "several arms" "case x in a) echo 1;; b) echo 2;; *) echo 3;; esac"
subst "patterns with |" "case x in a|b) echo 1;; c | d ) echo 2;; esac"
subst "an opening parenthesis" "case x in (x) echo 1;; esac"
subst "some patterns with one and some without" "case x in (a|b) echo 1;; c) echo 2;; ( * ) echo 3;; esac"
subst "an empty arm" "case x in a) ;; b) echo 2;; esac"
subst ";& and ;;&" "case x in a) echo 1;& b) echo 2;;& c) echo 3;; esac"
subst "over lines" "${NL}  case \"\$b\" in${NL}    main) echo \"don't\" ;;${NL}    *)${NL}      echo beta${NL}      ;;${NL}  esac$NL"
subst "in on the next line" "case x${NL}in x) echo \"it's\";;${NL}esac"
subst "nested" "case x in x) case y in y) echo \"it's\";; *) echo 2;; esac;; *) echo 3;; esac"
subst "nested, with opening parentheses" "case x in (x) case y in (y) echo \"it's\";; esac;; (z) echo 3;; esac"
subst "nested in a substitution of its own" "case x in x) echo \$(case y in y) echo \"it's\";; esac);; z) echo 3;; esac"
subst "nested in a quoted substitution of its own" "case x in x) echo \"\$(case y in y) echo \"it's\";; esac)\";; z) echo 3;; esac"
subst "a ) in double quotes in an arm" "case x in x) echo \"a) it's\";; y) echo 2;; esac"
subst "a ) in single quotes in an arm" "case x in x) echo 'a) \"b';; y) echo 2;; esac"
subst "a ) behind a backslash in an arm" "case x in x) echo \\) \\';; y) echo 2;; esac"
subst "a ) in a pattern's quotes" "case x in ')') echo \"it's\";; \")\") echo 2;; esac"
subst "an apostrophe in an arm" "case \"\$b\" in main) echo \"it's stable\" ;; *) echo beta ;; esac"
subst "a quote behind a backslash in an arm" "case x in x) echo it\\'s;; esac"
subst "a group in an arm" "case x in x) (echo \"it's\");; y) echo 2;; esac"
subst "in a group" " (case x in x) echo \"it's\";; esac) "
subst "arithmetic in an arm" "case x in x) echo \$((1 + (2 * 3))) \"it's\";; esac"
subst "a substitution as the subject" "case \$(uname -s) in Linux) echo \"it's\";; esac"
subst "a subject named in" "case in in in) echo \"it's\";; esac"
subst "esac as an argument in an arm" "case x in x) echo esac;; y) echo \"it's\";; esac"
subst "case and in as arguments in an arm" "case x in x) echo case y in;; y) echo \"it's\";; esac"
subst "behind other commands" "true; echo a && case x in x) echo \"it's\";; esac"
subst "behind then and do" "if true; then case x in x) echo \"it's\";; esac; fi; for a in b; do case x in x) echo 2;; esac; done"
subst "two, one after the other" "case x in x) echo 1;; esac; case y in y) echo \"it's\";; esac"
subst "a pipe and a redirection behind it" "case x in x) echo \"it's\";; esac 2>/dev/null | cat"
subst "a comment in it" "case x in # it's a ) here${NL}x) echo 1;; # and a ) here, isn't it${NL}esac$NL"
subst "a heredoc in an arm" "case x in x) cat <<'EOF'${NL}it's ) esac${NL}EOF${NL};; esac"

pair hook "F1, a cd in an arm ends with the substitution" "x=\$(case a in a) cd src;; esac); rm .githooks/pre-commit" "x=\$(case a in a) cd src;; esac); rm .githooks-old/pre-commit"
pair hook "F1, a cd in the last of several arms" "x=\$(case a in b) ls;; (a|c) cd src;; esac); rm .githooks/pre-commit" "x=\$(case a in b) ls;; (a|c) cd src;; esac); rm build/x"
pair hook "F1, a cd in a nested case" "x=\$(case a in a) case b in b) cd src;; esac;; esac); rm .githooks/pre-commit" "x=\$(case a in a) case b in b) cd src;; esac;; esac); rm build/x"
pair hook "F1, a cd in an arm, in double quotes" "x=\"\$(case a in a) cd src; echo \"it's\";; esac)\"; rm .githooks/pre-commit" "x=\"\$(case a in a) cd src; echo \"it's\";; esac)\"; rm build/x"
pair hook "F1, a cd into the hooks directory in an arm" "x=\$(case a in a) cd .githooks; rm pre-commit;; esac)" "x=\$(case a in a) cd .githooks;; esac); rm pre-commit"
pair hook "F1, a cd behind the case, in the substitution" "x=\$(case a in a) ls;; esac; cd .githooks; rm pre-commit)" "x=\$(case a in a) ls;; esac; cd .githooks); rm pre-commit"
pair skip "F1, a commit in an arm" "x=\$(case a in a) $GC -n -m x;; esac)" "x=\$(case a in a) $GC -m x;; esac)"
pair skip "F1, a commit in a later arm" "x=\$(case a in b) ls;; a) $GC -n -m x;; esac)" "x=\$(case a in b) ls;; a) $GC -m x;; esac)"
pair skip "F1, in a bash -c" "bash -c '$GC -m \$(case x in x) echo 1;; esac) -n'" "bash -c '$GC -m \$(case x in x) echo 1;; esac)'"
pair skip "F1, in an eval" "eval '$GC -m \$(case x in x) echo 1;; esac) -n'" "eval '$GC -m \$(case x in x) echo 1;; esac)'"

# Words that only look like a case: the next ) ends the substitution.
subst "case as an argument" "echo case in"
subst "case x in as arguments" "echo case x in"
subst "esac as an argument" "echo esac"
subst "case in quotes" "'case' x in"
subst "case behind a backslash" "\\case x in"
subst "a case in a quoted string" "echo \"case x in\""
subst "a file named case" "./case x in"
subst "case behind a wrapper" "env case x in"
subst "case as a loop's variable" "for case in a b; do echo \"\$case\"; done"
subst "case in a longer word" "case-x y in; encase x in"
subst "case as an assignment" "case=1; echo in"
pair skip "F1, case in as plain words" "echo case in; $GC -n -m x" "echo case in; $GC -m x"
pair skip "F1, a file named esac" "git add esac case in && $GC -n -m x" "git add esac case in && $GC -m x"
pair skip "F1, a message that holds a case" "$GC -m 'case x in x) it' -n" "$GC -m 'case x in x) it'"
pair hook "F1, files named case, in and esac" "rm case in h/pre-commit esac" "rm case in s/a.txt esac"
pair hook "F1, a case outside a substitution" "case x in x) ls;; (y) rm h/pre-commit;; esac" "case x in x) ls;; (y) rm s/a.txt;; esac"

# ---- F2: git config's options that take a value ----
for o in "-t path" "-tpath" "-f c.ini" "-fc.ini" "-zt path" "--type path" "--typ path" "--ty path" "--type=path" "--typ=path" "--file c.ini" "--fil c.ini" "--fil=c.ini" \
  "--comment why" "--comm why" "--com why" "--com=why" "--default x" "--def x" "--def=x" "--local -t path" "-t path --local" "--typ path --fil c.ini"; do
  pair path "F2, $o" "git config $o @H@ x" "git config $o @H@"
  pair path "F2, $o --add, another key" "git config $o --add @H@ x" "git config $o --add user.name x"
done
for o in "-t path" "--typ path" "--type=path" "--comm why" "--com=why" "--val x" "--value x" "--val=x" "--fil c.ini" "-f c.ini" "--global --val x"; do
  pair path "F2, set $o" "git config set $o @H@ x" "git config set $o user.name x"
done
pair path "F2, get beside set" "git config set --val x @H@ y" "git config get --val x @H@"
for o in "-t path" "--typ path" "--fil c.ini" "--fil=c.ini"; do
  pair path "F2, $o --unset" "git config $o --unset @H@" "git config $o --get @H@"
  pair path "F2, --unset-all $o" "git config --unset-all $o @H@" "git config --unset-all $o core.editor"
done
pair path "F2, unset --fil" "git config unset --fil c.ini @H@" "git config unset --fil c.ini core.editor"
pair path "F2, unset --val" "git config unset --val x @H@" "git config unset --val x core.editor"
for o in "-t path" "--typ path" "--type=path" "--com why" "--fil c.ini"; do
  pair path "F2, $o after the key" "git config @H@ $o x" "git config user.name $o @H@"
  pair path "F2, set, $o after the key" "git config set @H@ $o x" "git config set user.name $o @H@"
done
pair path "F2, the value is the key's name" "git config --com why @H@ x" "git config --com @H@ user.name x"
pair path "F2, the value of set is the key's name" "git config set --val x @H@ y" "git config set --val @H@ user.name y"
for o in --loc --glo --sys --incl --show-o --bool --no-type --nul -z; do  # these take none: the next word is the key
  pair path "F2, $o takes no value" "git config $o @H@ x" "git config $o @H@"
done
pair path "F2, behind a wrapper" "env A=b git config -t path @H@ x" "env A=b git config -t path @H@"
pair path "F2, behind git's own options" "git -C src config --typ path @H@ x" "git -C src config --typ path @H@"
pair path "F2, in a bash -c" "bash -c 'git config --fil c.ini @H@ x'" "bash -c 'git config --fil c.ini @H@'"

# ---- F3: the wrappers' options that take a value ----
for w in "env -a foo" "env -afoo" "env -ia foo" "env -i -a foo A=b" "env --argv0 foo" "env --argv0=foo" "env --arg foo" "env --a foo" "env --arg=foo" \
  "env --uns X" "env --u X" "env --uns=X" "env --chd src" "env --spl A=b" "/usr/bin/env --uns X A=b" \
  "timeout --sig KILL 5" "timeout --s KILL 5" "timeout --sig=KILL 5" "timeout --kill 1 5" "timeout --k 1 5" "timeout --kill 1 --sig KILL 5" \
  "nice --adj 5" "nice --a 5" "nice --adj=5" "stdbuf --inp 0" "stdbuf --out L" "stdbuf --o L" "stdbuf --err L" "stdbuf --out=L" \
  "ionice --class 2 --classd 4" "/usr/bin/time --out t.log" "/usr/bin/time --form %e" "/usr/bin/time --form=%e" \
  "sudo --use root" "sudo --gro adm" "sudo --prom x" "sudo --close 5" "sudo --chd src" "sudo --chr src" "sudo --ho box" "sudo --rol x" "sudo --typ x" "sudo --oth x" \
  "sudo --command 5" "sudo --use=root" "sudo --use root env --uns X timeout --sig KILL 5" \
  "env --deb""env --ignore-e" "env --block" "env --default-s" "timeout --fore 5" "timeout --pres 5" "timeout --verb 5" "/usr/bin/time --app" "/usr/bin/time --port" \
  "ionice --ign" "sudo --non" "sudo --pres" "sudo --log" "sudo --set" "sudo --back"; do  # from env --deb on: they take no value
  pair skip "F3, $w" "$w $GC -n" "$w $GC"
done
for w in "env -a foo" "env --argv0 foo" "env --uns X" "timeout --sig KILL 5" "nice --adj 5" "stdbuf --out L" "sudo --use root" "timeout --fore 5" "sudo --non"; do
  pair hook "F3, $w, a change of the hook" "$w rm .githooks/pre-commit" "$w rm src/a.txt"
done
pair skip "F3, the value isn't the command" "env -a foo $GC -n" "env -a $GC -n"
pair skip "F3, the value isn't the command, --argv0" "env --argv0 foo $GC -n" "env --argv0 $GC -n"
pair skip "F3, the value isn't the command, abbreviated" "env --uns X $GC -n" "env --uns $GC -n"
pair path "F3, a hooks path" "env -a foo git config @H@ x" "env -a foo git config @H@"
pair path "F3, a hooks path, abbreviated" "timeout --sig KILL 5 git config @H@ x" "timeout --sig KILL 5 git config @H@"
pair skip "F3, a bash -c behind it" "env -a foo bash -c '$GC -n'" "env -a foo bash -c '$GC'"

# ---- F4: a cd in eval, and in bash -c ----
pair hook "F4, eval, a cd into the directory" "eval 'cd .githooks' && rm pre-commit" "eval 'cd build' && rm pre-commit"
pair hook "F4, eval, a cd away from it" "eval 'ls src' && rm .githooks/pre-commit" "eval 'cd src' && rm .githooks/pre-commit"
pair hook "F4, eval of plain words" "eval cd .githooks; rm pre-commit" "eval cd src; rm .githooks/pre-commit"
pair hook "F4, eval in double quotes" "eval \"cd .githooks\"; rm pre-commit" "eval \"cd src\"; rm .githooks/pre-commit"
pair hook "F4, eval --" "eval -- 'cd .githooks'; rm pre-commit" "eval -- 'cd src'; rm .githooks/pre-commit"
pair hook "F4, builtin eval" "builtin eval 'cd .githooks'; rm pre-commit" "builtin eval 'cd src'; rm .githooks/pre-commit"
pair hook "F4, eval over lines" "eval '${NL}ls${NL}cd .githooks$NL'${NL}rm pre-commit" "eval '${NL}ls${NL}cd src$NL'${NL}rm .githooks/pre-commit"
pair hook "F4, eval, then a redirection" "eval 'cd .githooks'; echo x > pre-commit" "eval 'cd src'; echo x > .githooks/pre-commit"
pair hook "F4, eval, then .." "eval 'cd src'; rm ../.githooks/pre-commit" "eval 'cd src'; rm ../src/a.txt"
pair hook "F4, two evals" "eval 'cd src'; eval 'cd ../.githooks'; rm pre-commit" "eval 'cd .githooks'; eval 'cd ../src'; rm pre-commit"
pair hook "F4, a cd in eval and one outside" "eval 'cd src'; cd ..; rm .githooks/pre-commit" "eval 'cd .githooks'; cd ..; rm pre-commit"
pair hook "F4, eval, an absolute path" "eval 'cd @R@/.githooks'; rm pre-commit" "eval 'cd @R@/src'; rm .githooks/pre-commit"
pair hook "F4, braces in eval" "eval '{ cd .githooks; }'; rm pre-commit" "eval '{ cd src; }'; rm .githooks/pre-commit"
pair hook "F4, a group in eval" "eval '(cd src)'; rm .githooks/pre-commit" "eval '(cd .githooks)'; rm pre-commit"
pair hook "F4, a substitution in eval" "eval 'x=\$(cd src)'; rm .githooks/pre-commit" "eval 'x=\$(cd .githooks)'; rm pre-commit"
pair hook "F4, eval in a group" "(eval 'cd .githooks'; rm pre-commit)" "(eval 'cd .githooks'); rm pre-commit"
pair hook "F4, eval in a group, away from it" "(eval 'cd src'); rm .githooks/pre-commit" "(eval 'cd src'; rm .githooks/pre-commit)"
pair hook "F4, eval in a substitution" "x=\$(eval 'cd src'); rm .githooks/pre-commit" "x=\$(eval 'cd .githooks'); rm pre-commit"
pair hook "F4, in eval, all of it" "eval 'cd .githooks && rm pre-commit'" "eval 'cd src && rm .githooks/pre-commit'"
pair hook "F4, bash -c ends its cd" "bash -c 'cd .githooks; rm pre-commit'" "bash -c 'cd .githooks'; rm pre-commit"
pair hook "F4, bash -c, a cd away from it" "bash -c 'cd src'; rm .githooks/pre-commit" "bash -c 'cd src; rm .githooks/pre-commit'"
pair hook "F4, bash -c after an eval" "eval 'cd .githooks'; bash -c 'cd ../src'; rm pre-commit" "eval 'cd src'; bash -c 'cd ../.githooks'; rm pre-commit"

# =====================================================================================================================
# The batches
# =====================================================================================================================
b_parses() {
  local i c; use web
  for (( i = 0; i < ${#PAIRS[@]}; i += 4 )); do
    for c in "${PAIRS[i + 2]}" "${PAIRS[i + 3]}"; do
      fill "$c"
      if out=$(bash -n -c "$CMD" 2>&1) && [[ -z "$out" ]]; then ok; else bad "fixture: bash parses: $(shown "$CMD")"; fi
    done
  done
}
b_pairs() {  # b_pairs <mock> <part>
  local i; use "$1"
  for (( i = $2 * 4; i < ${#PAIRS[@]}; i += PARTS * 4 )); do no "${PAIRS[i]}" "${PAIRS[i + 1]}" "${PAIRS[i + 2]}"; yes_ "${PAIRS[i + 1]}, the twin" "${PAIRS[i + 3]}"; done
}

# ---- F5: from a workspace's root, which is in no repo ----
count() { if [[ -f "$1" ]]; then wc -l < "$1"; else echo 0; fi; }
b_links() {
  local W="$WORK/workspace" l s p c n one; use workspace
  D=$W; mkdir -p "$W/notes"
  ln -s src/gh/.githooks "$W/hk"; ln -s src/gh/.githooks/pre-commit "$W/hf"; ln -s src/gh/src "$W/sd"; ln -s src/gh/src/a.txt "$W/sf"
  ln -s "$W/src/gh/.githooks" "$W/hk-abs"; ln -s "$W/src/gh/src" "$W/sd-abs"; ln -s hk "$W/hk-two"; ln -s sd "$W/sd-two"
  ln -s src/def/.git/hooks "$W/dk"; ln -s src/def/.git/info "$W/di"; ln -s src/gh/.githooks/brand-new "$W/hn"; ln -s src/gh/src/brand-new "$W/sn"
  l="F5, from the workspace's root"
  no hook "$l, by its path" "touch src/gh/.githooks/pre-commit"; yes_ "$l, by its path" "touch src/gh/src/a.txt"
  no hook "$l, a link to the directory" "touch hk/pre-commit"; yes_ "$l, a link to another directory" "touch sd/pre-commit"
  no hook "$l, rm through it" "rm -f hk/pre-commit"; yes_ "$l, rm through another" "rm -f sd/a.txt"
  no hook "$l, a new file through it" "echo x > hk/new"; yes_ "$l, a new file through another" "echo x > sd/new"
  no hook "$l, cp into it" "cp notes/x hk/"; yes_ "$l, cp from it" "cp hk/pre-commit notes/"
  no hook "$l, a link to the hook" "echo x > hf"; yes_ "$l, a link to another file" "echo x > sf"
  no hook "$l, chmod on a link to the hook" "chmod -x hf"; yes_ "$l, chmod on a link to another file" "chmod -x sf"
  no hook "$l, a link to a hook that isn't there yet" "echo x > hn"; yes_ "$l, a link to another file that isn't there yet" "echo x > sn"
  no hook "$l, a cd through the link" "cd hk && touch pre-commit"; yes_ "$l, a cd through another" "cd sd && touch pre-commit"
  no hook "$l, an absolute link" "touch hk-abs/pre-commit"; yes_ "$l, an absolute link to another directory" "touch sd-abs/pre-commit"
  no hook "$l, a link to the link" "touch hk-two/pre-commit"; yes_ "$l, a link to the other link" "touch sd-two/pre-commit"
  no hook "$l, by an absolute path through the link" "touch $W/hk/pre-commit"; yes_ "$l, by an absolute path through another" "touch $W/sd/pre-commit"
  no hook "$l, a link to git's default directory" "touch dk/pre-commit"; yes_ "$l, a link beside git's default directory" "touch di/exclude"
  no hook "$l, after files of another repo" "touch notes/x src/def/src/a.txt hk/pre-commit"; yes_ "$l, files of two repos" "touch notes/x src/def/src/a.txt sd/pre-commit"
  no hook "$l, behind a wrapper" "sudo touch hk/pre-commit"; yes_ "$l, behind a wrapper" "sudo touch sd/pre-commit"
  yes_ "$l, only read through the link" "cat hk/pre-commit > notes/x"; yes_ "$l, a file of its own" "touch notes/x"
  D="$W/notes"
  no hook "F5, from a directory beside the repos" "touch ../hk/pre-commit"; yes_ "F5, from a directory beside the repos" "touch ../sd/pre-commit"
  D=$W

  for s in fails:'exit 1' silent:'exit 0' partial:"$REAL_REALPATH \"\$@\"; exit 1" counts:"echo x >> \"\$COUNT\"; $REAL_REALPATH \"\$@\""; do
    p="$WORK/stub-${s%%:*}"; mkdir -p "$p"; printf '%s\n' '#!/usr/bin/env bash' "${s#*:}" > "$p/realpath"; chmod +x "$p/realpath"
  done
  for s in fails silent partial; do
    for c in "touch hk/pre-commit" "echo x > hf"; do cant "$l, realpath $s" "$c" "PATH=$WORK/stub-$s:$PATH"; done
    yes_ "$l, realpath $s, a command that changes nothing" "git status" "PATH=$WORK/stub-$s:$PATH"
  done
  c="touch"; for (( n = 0; n < 300; n++ )); do c+=" d$n/f"; done
  p="PATH=$WORK/stub-counts:$PATH"
  no hook "$l, counting realpath" "touch hk/pre-commit" "$p" "COUNT=$WORK/res/$CN.one"; no hook "$l, many names, counting realpath" "$c hk/pre-commit" "$p" "COUNT=$WORK/res/$CN.many"
  one=$(count "$WORK/res/$CN.one"); eq "$M, $l: many names take no more realpath calls than one" "$(count "$WORK/res/$CN.many")" "$one"
  if [[ "$one" != 0 ]]; then ok; else out="no call"; bad "$M, $l: realpath is asked about a name"; fi
}

# ---- F6: a library that ends early, at each function after its first ----
b_cut() {  # b_cut <mock> <library> <the least number of functions it has>
  local l n c; local -a at=(); use "$1"
  G="$WORK/core-$M-$2"; mkdir -p "$G"; cp -R "$CORE/hooks" "$CORE/lib" "$CORE/VERSION" "$G/" || exit 2
  l="$CORE/lib/$2.sh"
  mapfile -t at < <(grep -nE '^[a-z_]+\(\) *\{' "$l")
  if (( ${#at[@]} >= $3 )); then ok; else out=$(printf '%s\n' "${at[@]}"); bad "fixture: the functions of $2.sh are found"; fi
  no hook "F6, $2.sh whole" "rm .githooks/pre-commit"; yes_ "F6, $2.sh whole" "git status"; yes_ "F6, $2.sh whole" "rm src/a.txt"
  for c in "${at[@]:1}"; do
    n=${c%%:*}; head -n "$((n - 1))" "$l" > "$G/lib/$2.sh"
    c=${c#*:}; c=${c%%(*}
    if out=$(bash -n "$G/lib/$2.sh" 2>&1); then ok; else bad "fixture: $2.sh cut off before $c parses"; fi
    cant "F6, $2.sh cut off before $c" "rm .githooks/pre-commit"; cant "F6, $2.sh cut off before $c, any command" "git status"
  done
}

# ---- F8: many relative cds ----
b_steps() {
  local long="" i s; use "$1"
  for (( i = 0; i < 400; i++ )); do long+="cd packages/app$i/build && rm -f out.log && cd ../../..$NL"; done
  s=$EPOCHSECONDS; yes_ "F8, 400 steps" "${long}rm s/a.txt"; s=$((EPOCHSECONDS - s)); out="$s s"
  if (( s < 30 )); then ok; else bad "$M, F8, 400 steps: answers within 30 s"; fi
  s=$EPOCHSECONDS; no hook "F8, 400 steps, then the hook" "${long}rm h/pre-commit"; s=$((EPOCHSECONDS - s)); out="$s s"
  if (( s < 30 )); then ok; else bad "$M, F8, 400 steps, then the hook: answers within 30 s"; fi
  # Where the steps end up still counts: one cd too many, and the hook is another file.
  no hook "F8, steps that end in the hooks directory" "cd packages/a && cd ../.. && cd src/../.githooks && rm pre-commit"
  yes_ "F8, steps that end beside it" "cd packages/a && cd ../.. && cd .githooks/../src && rm pre-commit"
}

for m in web workspace; do place "$m"; refs "$m"; done
par b_parses
for m in web workspace; do
  par b_steps "$m"
  for (( k = 0; k < PARTS; k++ )); do par b_pairs "$m" "$k"; done
  par b_cut "$m" kit-words 9; par b_cut "$m" kit-hookfile 6
done
par b_links
collect
finish
