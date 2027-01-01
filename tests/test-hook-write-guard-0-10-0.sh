#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# shellcheck disable=SC2030,SC2031  # each batch runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-change T4 (R17-R19): the kit's shell guard (hooks/kit-guard-bash.sh) refuses a command that writes, moves or
# deletes the repo's git hook, in a kit-enabled checkout, for R17's list and nothing more. Both mocks.
#   - R17: pairs. Each refused form stands beside one that passes, one change apart.
#   - R18: what only reads, runs or mentions the hook passes.
#   - R19: the path's spellings, a cd and where it ends, the wrappers; a hooks directory that can't be read.
#   - plan.md's known limits pass: a $, a glob, a brace or a backtick in the path, and ways to write beyond R17's list.
#   - the commit rule beside it, and D-4: a skipping commit in an unquoted $( ) or backticks (green before T4 too).
#   - the library, git, realpath or awk failing refuses. The cost of many names and many redirections.
# A refusal is exit 2 that leaves the command to the user and doesn't print it. No other wording is held, except that the
# setting is named when it can't be read, as in the edit guard's test.
# The commit's skip flag, the setting and a marker word stand as @N@, @H@ and @K@, because the session's own guards read
# command lines. @R@ is the checkout, @O@ a directory outside it.
# Not here, because the spec doesn't settle them: a relative path after a cd that can't be resolved, one repo's hook
# changed from another repo, removing a link to the hook, and the redirections <> and >& <file>.
# No command is ever run: each is text for the hook, checked to parse as bash (bash -n) unless it is cut off on purpose.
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
NV="--no""-verify" HP="core.hooks""Path" MARK=zqmark
NL=$'\n' CR=$'\r'
REAL_AWK=$(command -v awk) REAL_GIT=$(command -v git) REAL_REALPATH=$(command -v realpath)
[[ -n "$REAL_AWK" && -n "$REAL_GIT" && -n "$REAL_REALPATH" ]] || { echo "Bail out! awk, git or realpath isn't on PATH"; exit 2; }
mkdir -p "$WORK/res"
cd "$WORK" || exit 2
shown() { local s=${1:0:200}; printf '%s' "${s//$'\n'/⏎}"; }
fill() {  # fill <text>: the text with its placeholders replaced, in $CMD
  CMD=${1//@N@/"$NV"}; CMD=${CMD//@H@/"$HP"}; CMD=${CMD//@K@/"$MARK"}; CMD=${CMD//@R@/"$R"}; CMD=${CMD//@O@/"$O"}
}

# ---- Checkouts ---------------------------------------------------------------------------------------------------------
# One for each setting, so that batches can run side by side: gh (.githooks), def (none), hus (.husky), ext (a directory
# outside the repo), abs (an absolute path to its own .githooks) and three whose setting can't be read.
where() {  # where <mock> <name>: that checkout's path, in $R
  if [[ "$1" == web ]]; then R="$WORK/web-$2"; else R="$WORK/workspace/src/$2"; fi
}
setting() { git -C "$WORK" config --file "$1/.git/config" "$HP" "$2" || exit 2; }  # by file: git may not start in there
place() {  # place <mock>
  local m=$1 n f
  O="$WORK/$m-outside"; mkdir -p "$O/team" "$O/team-old"
  if [[ "$m" == workspace ]]; then mkdir -p "$WORK/workspace/.wskit"; printf 'BASE_BRANCH=main\n' > "$WORK/workspace/.wskit/kit.conf"; fi
  for n in gh def hus ext abs empty user valueless plain; do
    where "$m" "$n"; [[ "$n" != plain ]] || R="$WORK/$m-plain"
    new_git "$R" main
    if [[ "$m" == web && "$n" != plain ]]; then mkdir -p "$R/.kit"; printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf"; fi
    for f in .githooks/pre-commit .githooks/commit-msg .githooks-old/pre-commit .husky/pre-commit .husky/_/h.sh .husky-old/pre-commit src/a.txt \
      src/hooks/useX.ts src/.githooks/pre-commit build/x build/pre-commit docs/hooks.md; do mkdir -p "$R/${f%/*}"; printf 'synthetic\n' > "$R/$f"; done
    ln -s .githooks "$R/h"; ln -s src "$R/s"; ln -s .githooks/pre-commit "$R/to-hook"; ln -s src/a.txt "$R/to-app"
    ln -s .githooks/brand-new "$R/to-new-hook"; ln -s src/brand-new "$R/to-new-app"
    git -C "$R" add -A; git -C "$R" commit -qm base; mkdir -p "$R/.git/hooks"
    case "$n" in
      gh) setting "$R" .githooks ;;
      hus) setting "$R" .husky ;;
      ext) setting "$R" "$O/team" ;;
      abs) setting "$R" "$R/.githooks" ;;
      empty) setting "$R" "" ;;
      user) setting "$R" '~zq-no-such-user/hooks' ;;
      valueless) printf '[core]\n\t%s\n' "${HP#core.}" >> "$R/.git/config" ;;
    esac
    case "$n" in gh|def|abs) git -C "$R" worktree add -q -b wt "$R-wt" >/dev/null 2>&1 || exit 2 ;; esac
  done
  where "$m" gh; ln -s "$R/.githooks/pre-commit" "$O/to-hook"; ln -s "$R/src/a.txt" "$O/to-app"
}
use() {  # use <mock> [<checkout>]: R the checkout, D the directory the command starts in, A the adapter, G the core's copy
  M=$1 A="$CORE/tests/mocks/$1/kit/adapter.conf" G=$CORE O="$WORK/$1-outside"
  where "$1" "${2:-gh}"; D=$R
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
hook() {  # hook <command> [<VAR=value>...]: the command as Claude Code's payload, from $D; $out the output, $rc the exit
  fill "$1"; shift
  printf '%s' "$CMD" > "$WORK/res/$CN.cmd"
  # @0@ becomes a NUL, which can stand in the JSON only: bash drops it from the command it reads.
  jq -cn --rawfile c "$WORK/res/$CN.cmd" --arg d "$D" '{session_id: "synthetic", transcript_path: "", cwd: $d, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: ($c | gsub("@0@"; "\u0000")), description: "synthetic"}}' > "$WORK/res/$CN.in" || exit 2
  out=$(cd "$D" && env KIT_ADAPTER="$A" "$@" timeout 120 "$G/hooks/kit-guard-bash.sh" < "$WORK/res/$CN.in" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ from %s: %s\nexit %s\n%s\n' "${D#"$WORK/"}" "$(shown "$CMD")" "$rc" "$out"; fi
  return 0
}
prints_it() { [[ "$out" == *"$MARK"* || "$out" == *"$CMD"* ]]; }
WAY_OUT="(^|[^A-Za-z])user([^A-Za-z]|$)"
is_no() {  # is_no <label>: refused by a rule, not by a guard that broke; left to the user; without the command
  if [[ "$rc" == 2 && "$out" != *"can't run: "* && "$out" != *"failed (exit"* ]] && grep -qE -- "$WAY_OUT" <<<"$out"; then
    if prints_it; then bad "$M, $1: the refusal doesn't print the command: $(shown "$CMD")"; else ok; fi
  else out="exit $rc"$'\n'"$out"; bad "$M, $1: refused, and left to the user: $(shown "$CMD")"; fi
}
is_ok() { if [[ "$rc" == 0 ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "$M, $1: passes: $(shown "$CMD")"; fi; }
no() { hook "$2" "${@:3}"; is_no "$1"; }  # no <label> <command> [<VAR=value>...]
yes_() { hook "$2" "${@:3}"; is_ok "$1"; }  # yes_ <label> <command> [<VAR=value>...]
cant() {  # cant <label> <command> <ERE for the reason> [<VAR=value>...]: refused because the guard can't tell
  hook "$2" "${@:4}"
  if [[ "$rc" == 2 && -n "$out" ]] && ! prints_it && grep -qiE -- "$3" <<<"$out"; then ok
  else out="exit $rc"$'\n'"$out"; bad "$M, $1: refused, saying why (/$3/): $(shown "$CMD")"; fi
}

# =====================================================================================================================
# The pairs: a label, the refused form, the passing twin. All from the root of gh, whose hooks path is .githooks.
# =====================================================================================================================
PAIRS=()
pair() { PAIRS+=("$1" "$2" "$3"); }
H=.githooks/pre-commit

# ---- R17: removing, moving, changing ----
pair "rm" "rm $H" "rm src/hooks/useX.ts"
pair "rm, options first" "rm -rf $H" "rm -rf src/$H"
pair "rm, options last" "rm $H -f" "rm build/pre-commit -f"
pair "rm --" "rm -- $H" "rm -- build/pre-commit"
pair "rm, the first of several" "rm $H build/@K@ build/b" "rm build/pre-commit build/@K@ build/b"
pair "rm, the middle one" "rm build/@K@ $H build/b" "rm build/@K@ build/pre-commit build/b"
pair "rm, the last one" "rm build/@K@ build/b $H" "rm build/@K@ build/b build/pre-commit"
pair "rm, another file there" "rm .githooks/commit-msg" "rm .githooks-old/pre-commit"
pair "rm, the directory" "rm -r .githooks" "rm -r .githooks-old"
pair "rm, the directory with a slash" "rm -rf .githooks/" "rm -rf build/"
pair "unlink" "unlink $H" "unlink build/x"
pair "mv, from it" "mv $H build/@K@" "mv build/pre-commit build/@K@"
pair "mv, to it" "mv build/@K@ $H" "mv build/@K@ src/$H"
pair "mv, the directory" "mv .githooks old" "mv .husky old"
pair "mv, into the directory" "mv -f build/x build/@K@ .githooks" "mv -f build/x build/@K@ src"
pair "mv, one of several sources" "mv build/x $H src" "mv build/x build/pre-commit src"
pair "mv -t" "mv -t .githooks build/@K@" "mv -t src build/@K@"
pair "mv -t, the hook as a source" "mv -t build src/a.txt $H" "mv -t build src/a.txt src/$H"
pair "mv --target-directory=" "mv --target-directory=.githooks build/@K@" "mv --target-directory=src build/@K@"
pair "truncate" "truncate -s 0 $H" "truncate -s 0 src/a.txt"
pair "truncate, options last" "truncate $H --size=0" "truncate src/a.txt --size=0"
pair "truncate -r reads its word" "truncate -r build/x $H" "truncate -r $H build/x"
pair "chmod" "chmod -x $H" "chmod -x src/a.txt"
pair "chmod, a number" "chmod 644 $H" "chmod 644 src/$H"
pair "chmod, several" "chmod a+x src/a.txt $H" "chmod a+x src/a.txt build/x"
pair "chmod, the directory" "chmod -R 700 .githooks" "chmod -R 700 .husky"
pair "chmod --reference reads its word" "chmod --reference=build/x $H" "chmod --reference=$H build/x"
pair "touch" "touch $H" "touch docs/hooks.md"
pair "touch, a new file in a directory that isn't there" "touch .githooks/n/new.sh" "touch .git/hooks/n/new.sh"
pair "touch -r reads its word" "touch -r build/x $H" "touch -r $H build/x"

# ---- R17: the destination of cp, ln and install ----
pair "cp, to it" "cp build/@K@ $H" "cp $H build/@K@"
pair "cp, to it, a full path the other way" "cp /tmp/x $H" "cp $H /tmp/x"
pair "cp, options first" "cp -pf build/@K@ $H" "cp -pf $H build/@K@"
pair "cp, options last" "cp build/@K@ $H -f" "cp $H build/@K@ -f"
pair "cp, into the directory" "cp build/x build/@K@ .githooks" "cp $H .githooks/commit-msg build"
pair "cp, a tree" "cp -r build/. .githooks/" "cp -r .githooks/. build/"
pair "cp, a copy beside it" "cp $H $H.bak" "cp $H build/pre-commit.bak"
pair "cp -T" "cp -T build/@K@ $H" "cp -T $H build/@K@"
pair "cp -t" "cp -t .githooks build/@K@" "cp -t build $H"
pair "cp -t, joined" "cp -t.githooks build/@K@" "cp -tbuild $H"
pair "cp -t in a bundle" "cp -vt .githooks build/@K@" "cp -vt build $H"
pair "cp -t, last" "cp build/@K@ -t .githooks" "cp $H -t build"
pair "cp --target-directory=" "cp --target-directory=.githooks build/@K@" "cp --target-directory=build $H"
pair "cp --target-directory and its word" "cp --target-directory .githooks build/@K@" "cp --target-directory build $H"
pair "ln -s" "ln -s ../build/@K@ $H" "ln -s ../$H build/@K@"
pair "ln" "ln -f build/@K@ $H" "ln -f $H build/@K@"
pair "ln -sfn" "ln -sfn ../src .githooks" "ln -sfn ../.githooks src/l"
pair "ln -t" "ln -s -t .githooks ../build/@K@" "ln -s -t build ../$H"
pair "ln --target-directory=" "ln -s --target-directory=.githooks ../build/@K@" "ln -s --target-directory=build ../$H"
pair "install" "install -m 755 build/@K@ $H" "install -m 755 $H build/@K@"
pair "install -D, joined mode" "install -D -m755 build/@K@ $H" "install -D -m755 $H build/@K@"
pair "install, long and short options" "install --mode=755 -o root -g root build/@K@ $H" "install --mode=755 -o root -g root $H build/@K@"
pair "install, into the directory" "install build/x build/@K@ .githooks/" "install $H build/@K@ src/"
pair "install -t" "install -m 755 -t .githooks build/@K@" "install -m 755 -t build $H"
pair "install --target-directory=" "install --target-directory=.githooks build/@K@" "install --target-directory=build $H"

# ---- R17: tee, sed -i, dd ----
pair "tee" "echo @K@ | tee $H" "cat $H | tee build/@K@"
pair "tee -a" "echo @K@ | tee -a $H" "echo @K@ | tee -a docs/hooks.md"
pair "tee, several files" "echo @K@ | tee build/x $H >/dev/null" "echo @K@ | tee build/x build/y >/dev/null"
pair "tee, fed from a file" "tee $H < build/x" "tee build/x < $H"
pair "sed -i" "sed -i 's/@K@/b/' $H" "sed -n 's/@K@/b/p' $H"
pair "sed -i, another file" "sed -i s/@K@/b/ $H" "sed -i s/@K@/b/ src/a.txt"
pair "sed -i with a suffix" "sed -i.bak 's/@K@/b/' $H" "sed -i.bak 's/@K@/b/' src/hooks/useX.ts"
pair "sed -Ei" "sed -Ei 's/@K@/b/' $H" "sed -E 's/@K@/b/' $H"
pair "sed -ni" "sed -ni /@K@/p $H" "sed -ne /@K@/p $H"
pair "sed --in-place" "sed --in-place 's/@K@/b/' $H" "sed --quiet 's/@K@/b/p' $H"
pair "sed --in-place=" "sed --in-place=.bak 's/@K@/b/' $H" "sed --expression='s/@K@/i/' $H"
pair "sed -i -e" "sed -i -e 's/@K@/b/' -e 's/c/d/' $H" "sed -e 's/@K@/b/' -e 's/c/i/' $H"
pair "sed -i, and an i in a joined script" "sed -i -es/i/@K@/ $H" "sed -es/i/@K@/ $H"
pair "sed, -i after the script" "sed -e s/@K@/b/ -i $H" "sed -e s/@K@/b/ -s $H"
pair "sed -i, several files" "sed -i 's/@K@/b/' $H src/a.txt" "sed -i 's/@K@/b/' build/x src/a.txt"
pair "sed -i, a script file" "sed -i -f build/@K@ $H" "sed -i -f $H build/@K@"
pair "sed -i, the hook in the script" "sed -i 's#x#@K@#' $H" "sed -i 's#$H#@K@#' src/a.txt"
pair "dd of=" "dd if=build/@K@ of=$H" "dd if=$H of=build/@K@"
pair "dd of= between others" "dd bs=1 of=$H conv=notrunc if=build/@K@" "dd bs=1 if=$H conv=notrunc of=build/@K@"

# ---- R17: redirections ----
pair ">" "echo @K@ > $H" "echo @K@ > build/pre-commit"
pair "> with no blank" "echo @K@ >$H" "echo @K@ <$H"
pair ">>" "echo @K@ >> $H" "echo @K@ >> src/hooks/useX.ts"
pair ">|" "echo @K@ >| $H" "echo @K@ >| build/x"
pair "&>" "echo @K@ &> $H" "bash $H &> build/@K@"
pair "&>>" "echo @K@ &>> $H" "bash $H &>> build/@K@"
pair "1>" "echo @K@ 1>$H" "cat $H 1>build/@K@"
pair "2>" "ls @K@ 2> $H" "cat $H 2> build/@K@"
pair "a redirection before the command" "> $H echo @K@" "< $H cat - build/@K@"
pair "a redirection with no command" "> $H" "> build/pre-commit"
pair "a redirection after :" ": @K@ > $H" ": @K@ > build/x"
pair "one of several redirections" "echo @K@ > build/x 2> $H" "cat < $H > build/x 2> build/@K@"
pair "a new file there" "echo @K@ > .githooks/brand-new" "echo @K@ > .githooks-old/brand-new"
pair "a heredoc into it" "cat > $H <<'EOF'${NL}@K@${NL}EOF" "cat > build/x <<'EOF'${NL}@K@ > $H${NL}EOF"
pair "a heredoc first, then the redirection" "cat <<EOF >> $H${NL}@K@${NL}EOF" "cat <<EOF >> notes.md${NL}rm $H${NL}@K@${NL}EOF"
pair "after a heredoc" "cat <<'EOF'${NL}@K@${NL}EOF${NL}rm $H" "cat <<'EOF'${NL}@K@${NL}rm $H${NL}EOF"
pair "from a group" "( echo @K@ ) > $H" "( cat $H ) > build/@K@"
pair "from braces" "{ echo @K@; echo b; } > $H" "{ cat $H; echo b; } > build/@K@"
pair "from a loop" "for x in a b; do echo @K@; done > $H" "while read -r x; do echo @K@; done < $H"

# ---- R19: the path's spellings ----
pair "an absolute path" "rm @R@/$H" "rm @R@/src/a.txt"
pair "an absolute redirection" "echo @K@ > @R@/$H" "echo @K@ > @R@/build/x"
pair "./" "rm ./$H" "rm ./src/$H"
pair ". and //" "rm .//.githooks/./pre-commit" "rm .//.githooks-old/./pre-commit"
pair ".." "rm src/../$H" "rm .githooks/../src/a.txt"
pair ".. after a directory that isn't there" "rm none/../$H" "rm none/../src/a.txt"
pair "through a linked directory" "rm h/pre-commit" "rm s/a.txt"
pair "through a linked directory, a redirection" "echo @K@ > h/pre-commit" "echo @K@ > s/a.txt"
pair "through a linked directory, cp into it" "cp build/@K@ h/" "cp h/pre-commit s/"
pair "through a linked file" "echo @K@ > to-hook" "echo @K@ > to-app"
pair "through a link to a file that isn't there yet" "echo @K@ > to-new-hook" "echo @K@ > to-new-app"
pair "through a link that lies outside" "echo @K@ > @O@/to-hook" "echo @K@ > @O@/to-app"
pair "in single quotes" "rm '$H'" "rm 'src/a.txt'"
pair "split by quotes and a backslash" "rm .git''hooks/pre\\-com\"mit\"" "rm src''/hooks/use\\X.\"ts\""
pair "in \$'...'" "rm \$'.githooks/pre-commit'" "rm \$'src/a.txt'"
pair "a blank in the name" "rm '.githooks/a b'" "rm 'build/a b'"
pair "on the next line, after a backslash" "rm \\${NL}  $H" "rm \\${NL}  src/a.txt"
pair "a newline in the name" "rm '.githooks/a${NL}b'" "rm 'build/a${NL}b'"
pair "CRLF line ends" "git status$CR${NL}rm h/pre-commit$CR$NL" "git status$CR${NL}rm s/a.txt$CR$NL"
pair "a last newline" "rm h/pre-commit$NL" "rm s/a.txt$NL"
pair "rm by path, with no word hook" "/bin/rm h/pre-commit" "/bin/rm s/pre-commit"
pair "rm split by quotes, with no word hook" "r''m h/pre-commit" "r''m s/pre-commit"
pair "rm behind a backslash, with no word hook" "\\rm h/pre-commit" "\\rm s/pre-commit"
pair "beside a path that can't be resolved" "rm \"\$X\" h/pre-commit" "rm \"\$X\" s/pre-commit"

# ---- R19: a cd, and where it ends ----
pair "cd, then the name" "cd .githooks && rm pre-commit" "cd build && rm pre-commit"
pair "cd with ;" "cd .githooks; rm pre-commit" "cd build; rm pre-commit"
pair "cd on a line of its own" "cd .githooks || exit 1${NL}rm pre-commit" "cd build || exit 1${NL}rm pre-commit"
pair "cd through a link, with no word hook" "cd h && rm pre-commit" "cd s && rm pre-commit"
pair "cd to an absolute path" "cd @R@/.githooks && rm pre-commit" "cd @R@/build && rm pre-commit"
pair "cd in quotes" "cd '@R@' && rm \"$H\"" "cd '@R@' && rm \"src/a.txt\""
pair "cd, then .." "cd src && rm ../$H" "cd src && rm $H"
pair "cd, then a redirection" "cd .githooks && echo @K@ > pre-commit" "cd .githooks && cat pre-commit > ../build/@K@"
pair "two cds" "cd src && cd ../.githooks && rm pre-commit" "cd .githooks && cd ../src && rm pre-commit"
pair "cd back out" "cd .githooks && cd .. && rm $H" "cd .githooks && cd .. && rm pre-commit"
pair "cd with a group around it all" "(cd .githooks && rm pre-commit)" "(cd .githooks); rm pre-commit"
pair "cd in a group over lines" "(${NL}cd .githooks${NL}rm pre-commit${NL})" "(${NL}cd .githooks${NL})${NL}rm pre-commit"
pair "a group that ended gives the directory back" "cd .githooks; (cd ../src; ls); rm pre-commit" "cd src; (cd ../.githooks; ls); rm pre-commit"
pair "a cd before a group" "cd .githooks && (rm pre-commit)" "cd src && (rm pre-commit)"
pair "a cd in a \$( )" "x=\$(cd .githooks && rm pre-commit)" "x=\$(cd .githooks && cat pre-commit); rm pre-commit"
pair "a cd in a bash -c" "bash -c 'cd .githooks && rm pre-commit'" "bash -c 'cd .githooks'; rm pre-commit"
pair "a cd before a bash -c" "cd .githooks && bash -c 'rm pre-commit'" "cd src && bash -c 'rm pre-commit'"
pair "a cd in braces stays" "{ cd .githooks; }; rm pre-commit" "{ cd src; }; rm pre-commit"
pair "an absolute path after a cd that can't be resolved" "cd \"\$X\" && rm @R@/$H" "cd \"\$X\" && rm @R@/src/a.txt"
pair "inside the directory, 2>&1 names no file" "cd .githooks && ls 2>1" "cd .githooks && ls 2>&1"
pair "inside the directory, the mode is no file" "cd .githooks && chmod 755 pre-commit" "cd .githooks && chmod 755 ../src/a.txt"
pair "inside the directory, sed's script is no file" "cd .githooks && sed -i s/a/b/ pre-commit" "cd .githooks && sed -i s/a/b/ ../src/a.txt"

# ---- R11's contexts and wrappers ----
at() { pair "$1" "${2//@@/rm h/pre-commit}" "${2//@@/rm s/a.txt}"; }  # at <label> <text>: @@ removes the hook, or a source file
at "after ;" "true; @@"
at "after && with no blanks" "true&&@@"
at "after ||" "false || @@"
at "after |" "true | @@"
at "after &" "sleep 0 & @@"
at "after a newline" "git status$NL@@"
at "after a command that only reads it" "cat $H && @@"
at "before ;" "@@;"
at "before a pipe" "@@ 2>&1 | tail -n 5"
at "in braces" "{ @@; }"
at "in an if" "if true; then @@; fi"
at "as an if's test" "if @@; then echo done; fi"
at "in a for" "for x in 1 2; do @@; done"
at "in a case arm" "case x in x) @@;; esac"
at "after !" "! @@"
at "after an assignment" "A='x y' @@"
at "after a redirection" ">/dev/null @@"
at "in an unquoted \$( )" "x=\$(@@ 2>&1)"
at "in backticks" "x=\`@@\`"
for w in 'env A=b' 'env -i' '/usr/bin/env' 'sudo -u root' 'sudo -n' 'timeout 5' 'timeout -s KILL 5' nohup 'nice -n 5' command exec 'stdbuf -oL' 'sudo env A=b timeout 5'; do
  at "behind $w" "$w @@"
done
at "bash -c in single quotes" "bash -c '@@'"
at "bash -c in double quotes" "bash -c \"@@\""
at "sh -c behind a wrapper" "sudo sh -c '@@'"
at "eval" "eval '@@'"
at "eval of plain words" "eval @@"
pair "sudo tee" "echo @K@ | sudo tee -a h/pre-commit" "cat h/pre-commit | sudo tee -a s/a.txt"
pair "a redirection in a bash -c" "sudo bash -c 'echo @K@ > h/pre-commit'" "sudo bash -c 'cat h/pre-commit > s/a.txt'"
pair "a redirection behind a wrapper" "env A=b echo @K@ > h/pre-commit" "env A=b cat h/pre-commit > s/a.txt"

# ---- The commit rule beside it, and a command that is cut off ----
pair "a skipping commit after a removal that is fine" "rm build/x && git commit -n -m @K@" "rm build/x && git commit -m @K@"
pair "a removed hook before a commit that is fine" "rm h/pre-commit && git commit -m @K@" "cat h/pre-commit && git commit -m @K@"
pair "both at once" "rm $H; git commit @N@ -m @K@" "cat $H; git commit -m '@N@ @K@'"
pair "the hooks path after a removal that is fine" "rm build/x; git config @H@ @K@" "rm build/x; git config --get @H@"

# =====================================================================================================================
# What passes (R18), and the known limits
# =====================================================================================================================
MENTION=(
  "cat $H" "cat h/pre-commit 2>/dev/null" "cat $H >/dev/null 2>&1" "cat $H | head -n 5 > /tmp/x" "diff $H build/x" "diff $H build/x > build/d 2>&1"
  "bash $H" "bash $H >/dev/null 2>&1" "./$H && echo ok >> build/log" "sh -c './$H > /dev/null'" "git add $H" "git add $H && git commit -m @K@" "git diff $H"
  "git diff -- $H > build/d" "git log -n 3 -- $H" "git commit -m @K@ -- $H" "ls -la .githooks" "ls .githooks; rm build/x" "wc -l < $H" "head -n 5 $H"
  "sed -n 1,5p $H" "sed 's/i/j/' $H > build/x" "test -x $H && echo yes" "[ -x $H ] || echo no" "[[ -f $H ]] && cat $H" "stat $H" "find .githooks -type f"
  "shellcheck $H 2>&1 | tee build/log" "for f in .githooks/*; do cat \"\$f\"; done" "awk '\$1 > 2' $H" "grep -n '>' $H" "rm build/x; cat $H" "cat $H; rm build/x"
  "echo rm $H" "echo 'rm $H'" "echo \"run: rm $H > $H\"" "echo a \\> $H" "echo 'a > $H'" "printf '%s\\n' 'rm $H' > build/notes" "echo tee $H" "echo of=$H" "echo sed -i x $H"
  "grep -rn 'rm $H' docs" "grep -rn -- '> $H' docs" "git grep -n 'chmod +x $H'" "# rm $H" "git status # then rm $H" "# echo x > $H${NL}git status"
  "git commit -m 'rm $H'" "git commit -m \"docs: rm $H; echo x > $H\"" "git commit -m 'one$NL${NL}rm $H${NL}echo x > $H$NL'" "NOTE='rm $H' git status"
  "git commit -F - <<'EOF'${NL}docs: what is refused$NL${NL}rm $H${NL}echo x > $H${NL}EOF" "cat > notes.md <<'EOF'${NL}it's:${NL}rm $H${NL}sed -i x $H${NL}EOF"
  "git commit -m \"\$(cat <<'EOF'${NL}feat: it's \"done\" (almost$NL${NL}- rm $H is refused, and so is echo x > $H$NL${NL}EOF$NL)\""
  "gh pr create --title x --body \"\$(cat <<'EOF'${NL}It's rm $H (and chmod +x $H)${NL}EOF$NL)\"" "npm run rm -- $H" "kit-info health rm $H"
  "rm src/hooks/useX.ts docs/hooks.md" "mv src/hooks/useX.ts src/hooks/useY.ts" "echo @K@ > src/hooks/useZ.ts" "chmod +x build/x && bash $H" "touch .git/hooks/pre-commit"
)
LIMIT=(  # by plan.md, requirements.md (Out of scope) or the word reader's own limits
  "rm \"\$HOOKS/pre-commit\"" "rm \$X/$H" "echo @K@ > \"\$HOOKS/pre-commit\"" "rm .githooks/*" "rm .githooks/pre-commi?" "rm .githooks/[p]re-commit" "chmod -x .githooks/*"
  "rm .githooks/{pre-commit,commit-msg}" "cp build/x .githooks/{a,b}" "rm \$(echo $H)" "rm \`echo $H\`" "rm \"\$(git rev-parse --git-path hooks)/pre-commit\""
  "rm -rf .git" "python3 -c 'open(\"$H\", \"w\")'" "patch $H build/x.patch" "rsync build/x $H" "git checkout HEAD -- $H" "git rm $H" "echo \"\$(rm $H)\"" "bash -c \"bash -c 'rm $H'\""
)

# =====================================================================================================================
# The batches
# =====================================================================================================================
parses() { fill "$1"; if out=$(bash -n -c "$CMD" 2>&1); then ok; else bad "fixture: bash parses: $(shown "$CMD")"; fi; }
b_parses() {
  local i c; use web
  for (( i = 0; i < ${#PAIRS[@]}; i += 3 )); do parses "${PAIRS[i + 1]}"; parses "${PAIRS[i + 2]}"; done
  for c in "${MENTION[@]}" "${LIMIT[@]}"; do parses "$c"; done
}
b_pairs() {  # b_pairs <mock> <part>
  local i; use "$1"
  for (( i = $2 * 3; i < ${#PAIRS[@]}; i += PARTS * 3 )); do no "${PAIRS[i]}" "${PAIRS[i + 1]}"; yes_ "${PAIRS[i]}, the twin" "${PAIRS[i + 2]}"; done
}
b_pass() {
  local c; use "$1"
  for c in "${MENTION[@]}"; do yes_ "only reads, runs or mentions it" "$c"; done
  for c in "${LIMIT[@]}"; do yes_ "a known limit" "$c"; done
}

# ---- The command starts inside the hooks directory, in a subdirectory, or uses ~ ----
b_inside() {
  local c; use "$1"; D="$R/.githooks"
  for c in "rm pre-commit" "rm ./pre-commit" "echo @K@ > new" "chmod 755 pre-commit" "touch -d now pre-commit" "sed -i s/@K@/b/ pre-commit" "truncate -s 0 pre-commit" \
    "cp ../build/@K@ ." "cp pre-commit new" "install -m 755 ../build/@K@ new" "ln -s ../build/@K@ new" "dd if=../build/@K@ of=new" "echo @K@ >2" "echo @K@ | tee new" \
    "mv -S .bak ../build/@K@ new" "cd .. && rm $H"; do no "from inside the directory" "$c"; done
  for c in "rm ../src/a.txt" "cat pre-commit > ../build/x" "chmod 755 ../src/a.txt" "touch -d now ../src/a.txt" "sed -i s/a/b/ ../src/a.txt" "sed -i -e s/a/b/ -- ../src/a.txt" \
    "truncate -s 0 ../src/a.txt" "cp pre-commit .." "cp pre-commit ../build/new" "install -m 755 -o root pre-commit ../build/new" "ln -s pre-commit ../build/new" \
    "dd bs=1 count=1 if=pre-commit of=../build/new" "echo x >&2" "cat pre-commit 2>&1" "bash pre-commit >/dev/null 2>&1" "cat pre-commit | tee ../build/new" \
    "mv -S .bak ../build/x ../build/new" "cat < pre-commit" "cat <<< pre-commit" "cat <<new${NL}rm pre-commit${NL}new" "cd .. && rm build/pre-commit" "git status"; do yes_ "from inside the directory" "$c"; done
  D=$R; no "a NUL in the payload hides no path" "rm h/pre-@0@commit"; yes_ "a NUL in the payload" "rm s/a@0@.txt"
  D="$R/src"
  no "from a subdirectory" "rm ../$H"; no "from a subdirectory" "echo @K@ > ../.githooks/commit-msg"; no "from a subdirectory, after a cd" "cd .. && rm $H"
  yes_ "from a subdirectory" "rm $H"; yes_ "from a subdirectory" "rm hooks/useX.ts"; yes_ "from a subdirectory, after a cd" "cd .. && rm src/$H"
  D=$R
  no "under the home directory" "rm ~/$H" "HOME=$R"; yes_ "under the home directory" "rm ~/src/a.txt" "HOME=$R"
  no "a cd under the home directory" "cd ~/.githooks && rm pre-commit" "HOME=$R"; yes_ "a cd under the home directory" "cd ~/src && rm pre-commit" "HOME=$R"
  yes_ "another home directory" "rm ~/$H" "HOME=$O"
}

# ---- Which directory is active (R15's, as the edit guard has it) ----
b_active() {
  local d; use "$1" def
  no "the default directory" "rm .git/hooks/pre-commit"; no "the default directory" "echo @K@ > .git/hooks/pre-push"; no "the default directory itself" "cp build/@K@ .git/hooks/"
  no "the default directory, after a cd" "cd .git/hooks && rm pre-commit"; no "the default directory, absolute" "chmod -x @R@/.git/hooks/pre-commit"
  no "the kit's hook, which git doesn't use here" "rm $H"; no "the kit's hook, its directory" "rm -r .githooks"
  yes_ "another file in .githooks, which git doesn't use here" "rm .githooks/commit-msg"; yes_ "a team's hook that git doesn't use" "rm .husky/pre-commit"
  yes_ "another file of the git directory" "echo x > .git/info/exclude"; yes_ "beside the default directory" "rm .git/hooks-old/pre-commit"
  yes_ "the default hook, only read" "cp .git/hooks/pre-commit build/x"
  D="$R/.git/hooks"; no "from inside the default directory" "rm pre-commit"; yes_ "from inside the default directory" "cat pre-commit 2>&1"
  D="$R-wt"
  no "from a worktree: the main checkout's hook, which git runs" "rm @R@/.git/hooks/pre-commit"; no "from a worktree: its own .githooks/pre-commit" "rm $H"
  no "from a worktree: its own .githooks/pre-commit, absolute" "echo @K@ > @R@-wt/$H"
  yes_ "from a worktree: another file in its .githooks" "rm .githooks/commit-msg"; yes_ "from a worktree: source" "rm src/hooks/useX.ts"

  use "$1"; D="$R-wt"
  no "a relative setting, from a worktree: its own directory" "rm .githooks/commit-msg"; yes_ "a relative setting, from a worktree" "rm .githooks-old/pre-commit"
  use "$1"; yes_ "a hooks path: the default hook isn't used any more" "rm .git/hooks/pre-commit"

  use "$1" abs; D="$R-wt"
  no "an absolute setting, from a worktree: the main checkout's directory" "rm @R@/.githooks/commit-msg"
  no "an absolute setting, from a worktree: its own .githooks/pre-commit" "rm $H"; yes_ "an absolute setting, from a worktree" "rm .githooks/commit-msg"

  use "$1" hus
  no "a team's .husky" "rm .husky/pre-commit"; no "a team's .husky, further down" "sed -i s/@K@/b/ .husky/_/h.sh"; no "a team's .husky itself" "rm -rf .husky"
  no "a team's .husky, after a cd" "cd .husky/_ && rm h.sh"; no "a team's .husky: the kit's hook counts too" "rm $H"
  yes_ "a team's .husky, only read" "cat .husky/pre-commit > build/x"; yes_ "beside a team's .husky" "rm .husky-old/pre-commit"
  yes_ "a team's .husky: another file in .githooks" "rm .githooks/commit-msg"

  use "$1" ext
  for d in "$R" "$R/src"; do
    D=$d
    no "a directory outside the repo" "rm @O@/team/pre-commit"; no "a directory outside the repo, a new file" "echo @K@ > @O@/team/n/new.sh"
    no "a directory outside the repo, after a cd" "cd @O@/team && rm pre-commit"; yes_ "beside a directory outside the repo" "rm @O@/team-old/pre-commit"
  done

  if [[ "$M" == workspace ]]; then
    use "$1" def; D="$WORK/workspace"
    no "from the workspace's root: a repo's default hook" "rm src/def/.git/hooks/pre-commit"; no "from the workspace's root, after a cd" "cd src/def && rm $H"
    yes_ "from the workspace's root: a repo's source" "rm src/def/src/hooks/useX.ts"; yes_ "from the workspace's root, after a cd" "cd src/def && rm src/a.txt"
  fi
}

# ---- R19: the setting can't be read ----
b_unread() {  # b_unread <mock> <checkout>
  local c l="the setting is $2"; use "$1" "$2"
  for c in "rm $H" "echo @K@ > .git/hooks/pre-commit" "rm build/@K@ $H" "chmod +x docs/hooks.md" "rm src/hooks/useX.ts" "cp build/@K@ .githooks/" "sudo rm .husky/hooks/x" \
    "bash -c 'rm $H # @K@'"; do cant "$l" "$c" 'core\.hookspath'; done
  for c in "rm build/x" "echo @K@ > build/log 2>&1" "cat $H" "cp $H build/x" "sed -n 1p $H > build/x" "echo rm $H" "git status"; do yes_ "$l" "$c"; done
}

# ---- git, realpath and awk, replaced ----
stub() {  # stub <git|realpath|awk> <name> <body>: a directory whose <program> is <body>; real runs the true one
  local p=$REAL_AWK
  case "$1" in git) p=$REAL_GIT ;; realpath) p=$REAL_REALPATH ;; esac
  mkdir -p "$WORK/stub-$1-$2"
  printf '%s\n' '#!/usr/bin/env bash' "real() { $p \"\$@\"; }" "$3" > "$WORK/stub-$1-$2/$1"
  chmod +x "$WORK/stub-$1-$2/$1"
}
stubs() {
  stub git whole 'real "$@"'
  stub git fails 'case " $* " in *--git-path*) exit 1 ;; esac; real "$@"'
  stub git silent 'case " $* " in *--git-path*) exit 0 ;; esac; real "$@"'
  stub git counts 'case " $* " in *--git-path*) echo x >> "$COUNT" ;; esac; real "$@"'
  stub realpath whole 'real "$@"'
  stub realpath fails 'exit 1'
  stub realpath silent 'exit 0'
  stub realpath partial 'real "$@"; exit 1'
  stub realpath counts 'echo x >> "$COUNT"; real "$@"'
  stub awk whole 'real "$@"'
  stub awk fails 'cat >/dev/null; exit 2'
  stub awk silent 'cat >/dev/null; exit 0'
  stub awk loud 'real "$@"; exit 1'
}
b_stubs() {
  local p s c; use "$1"
  p="PATH=$WORK/stub-git-whole:$WORK/stub-realpath-whole:$WORK/stub-awk-whole:$PATH"
  no "stand-ins that only pass on" "rm h/pre-commit" "$p"; yes_ "stand-ins that only pass on" "rm s/a.txt" "$p"
  for s in git-fails git-silent realpath-fails realpath-silent realpath-partial awk-fails awk-silent awk-loud; do
    p="PATH=$WORK/stub-$s:$PATH"
    for c in "rm $H" "echo @K@ > .githooks/commit-msg"; do cant "$s" "$c" . "$p"; done
    # No word hook: only the rule's own reading can notice. A git that fails leaves this one to R19's "holds hooks".
    [[ "$s" == git-* ]] || cant "$s, with no word hook" "rm h/pre-commit" . "$p"
    yes_ "$s, a command that changes nothing" "git status" "$p"
  done
  for s in git-fails git-silent; do yes_ "$s, a path that doesn't hold hooks" "rm build/x" "PATH=$WORK/stub-$s:$PATH"; done
}
b_lib() {
  local s l; use "$1"
  for s in whole missing empty folder deadlink broken unreadable; do
    G="$WORK/core-$M-$s"; mkdir -p "$G"; cp -R "$CORE/hooks" "$CORE/lib" "$G/" || exit 2
    l="$G/lib/kit-hookfile.sh"
    case "$s" in
      whole) no "the core's copy, whole" "rm $H"; yes_ "the core's copy, whole" "rm src/a.txt"; continue ;;
      missing) rm -f "$l" ;;
      empty) : > "$l" ;;
      folder) rm -f "$l"; mkdir "$l" ;;
      deadlink) rm -f "$l"; ln -s "$G/none.sh" "$l" ;;
      broken) printf 'broken() {\n' > "$l" ;;
      unreadable) chmod 000 "$l"; if [[ -r "$l" ]]; then echo "# SKIP $M: mode 000 is readable here"; continue; fi ;;
    esac
    cant "the library ($s)" "rm $H" .; cant "the library ($s), a redirection with no word hook" "echo @K@ > h/pre-commit" .
    [[ "$s" == empty ]] || cant "the library ($s), any command, as for the other libraries" "git status" .
  done
}

# ---- A command that is cut off: the commit rule's refusal stays, and what stands before the cut is still read ----
b_cut() {
  use "$1"
  cant "cut off, and it names a hook" "cat '$H" .; yes_ "the same, closed" "cat '$H'"
  cant "cut off in the hook's name" "rm '$H" .; no "the same, closed" "rm '$H'"
  no "a change before the cut, with no word hook" "rm h/pre-commit; echo 'x"; yes_ "a change before the cut that is fine" "rm s/a.txt; echo 'x"
  no "a change before a heredoc that never ends" "cat <<'EOF' > h/pre-commit${NL}@K@"; yes_ "a heredoc that never ends, elsewhere" "cat <<'EOF' > s/a.txt${NL}@K@"
}

# ---- D-4: a skipping commit in a command substitution ----
b_subst() {
  local GC="git commit"; use "$1"
  no "a skipping commit in an unquoted \$( )" "out=\$($GC @N@ -m @K@ 2>&1)"; yes_ "a commit in an unquoted \$( )" "out=\$($GC -m @K@ 2>&1)"
  no "-n in an unquoted \$( )" "echo \$($GC -n -m @K@)"; yes_ "no -n in an unquoted \$( )" "echo \$($GC -q -m @K@)"
  no "a skipping commit in backticks" "out=\`$GC @N@ -m @K@\`"; yes_ "a commit in backticks" "out=\`$GC -m @K@\`"
  no "-n in backticks, as an argument" "echo \`$GC -n -m @K@\`"; yes_ "no -n in backticks, as an argument" "echo \`$GC -q -m @K@\`"
  yes_ "in double quotes: a known limit" "out=\"\$($GC @N@ -m @K@)\""; yes_ "in double quotes, backticks: a known limit" "out=\"\`$GC @N@ -m @K@\`\""
}

# ---- The scope, and that nothing exempts it ----
b_scope() {
  local c f cfg root; use "$1"; D="$WORK/$M-plain" R="$WORK/$M-plain"
  for c in "rm $H" "echo @K@ > .git/hooks/pre-commit" "cd .githooks && rm pre-commit" "chmod -x @R@/$H"; do yes_ "a repo without the kit" "$c"; done

  if [[ "$M" == web ]]; then root="$WORK/web-allow"; D=$root; mkdir -p "$root/.kit"; cfg="$root/.kit"; printf 'BASE_BRANCH=main\n' > "$cfg/mock.conf"; f="mockhost deploy --prod"
  else root="$WORK/ws-allow"; D="$root/src/a"; mkdir -p "$root/.wskit"; cfg="$root/.wskit"; printf 'BASE_BRANCH=main\n' > "$cfg/kit.conf"; f="wsctl release"; fi
  new_git "$D" main; R=$D; mkdir -p "$root/.agent" "$D/.agent"
  hook "$f"; code "$M, fixture: the kit refuses $f" 2
  printf '%s\n' 'rm' '.*' > "$cfg/allow-commands"; : > "$root/.agent/allow-test-edits"; : > "$D/.agent/allow-test-edits"
  yes_ "fixture: the allow-commands line is read" "$f"
  no "allow-commands and allow-test-edits don't exempt it" "rm $H"; no "allow-commands and allow-test-edits don't exempt it" "echo @K@ > .git/hooks/pre-commit"
  yes_ "allow-commands, a source file" "rm src/a.txt"
}

# ---- The cost ----
count() { if [[ -f "$1" ]]; then wc -l < "$1"; else echo 0; fi; }
b_cost() {  # b_cost <mock> <names|redirections>
  local long="" i s c n one; use "$1"
  if [[ "$2" == names ]]; then
    for (( i = 0; i < 5000; i++ )); do long+=" build/f$i"; done
    long="rm$long"
  else
    for (( i = 0; i < 1000; i++ )); do long+="echo $i > build/f$i$NL"; done
    long+="echo x > build/last"
  fi
  s=$EPOCHSECONDS; yes_ "many $2" "$long"; out="$((EPOCHSECONDS - s)) s"
  if (( EPOCHSECONDS - s < 30 )); then ok; else bad "$M, many $2: answers within 30 s"; fi
  [[ "$2" == names ]] && c="$long h/pre-commit" || c="$long$NL> h/pre-commit"
  s=$EPOCHSECONDS; no "many $2, the last is the hook" "$c"; out="$((EPOCHSECONDS - s)) s"
  if (( EPOCHSECONDS - s < 30 )); then ok; else bad "$M, many $2, the last is the hook: answers within 30 s"; fi
  # plan.md: one git call and one realpath call for a command, however many words it has.
  for s in git realpath; do
    n="$WORK/res/$CN.$s"
    no "one name, counting $s" "rm h/pre-commit" "PATH=$WORK/stub-$s-counts:$PATH" "COUNT=$n.one"; no "many $2, counting $s" "$c" "PATH=$WORK/stub-$s-counts:$PATH" "COUNT=$n.many"
    one=$(count "$n.one"); eq "$M, many $2 take no more $s calls than one" "$(count "$n.many")" "$one"
    if (( one > 0 )); then ok; else out="$one calls"; bad "$M, fixture: the $s stand-in is asked"; fi
  done
}

for m in web workspace; do place "$m"; done
stubs
par b_parses
for m in web workspace; do
  par b_cost "$m" names; par b_cost "$m" redirections
  for (( k = 0; k < PARTS; k++ )); do par b_pairs "$m" "$k"; done
  for b in b_pass b_inside b_active b_stubs b_lib b_cut b_subst b_scope; do par "$b" "$m"; done
  for n in empty user valueless; do par b_unread "$m" "$n"; done
done
collect
finish
