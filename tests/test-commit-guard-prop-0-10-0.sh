#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold text the shell must not expand
# shellcheck disable=SC2001  # ${x//} can't match the start of each line
# shellcheck disable=SC2030,SC2031  # each worker runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-change T2, R12 [PROPERTY]: for any message text, in each of R10's forms, a commit passes the kit's shell guard
# (hooks/kit-guard-bash.sh); and the same commit with the flag added outside the message is refused.
# The oracle is a real `git commit`, never a second reading of the text: every command is run by bash in a scratch repo
# whose pre-commit hook leaves a mark and fails. The hook ran and HEAD stayed: the guard must pass the command. No mark and
# HEAD moved: the guard must refuse it. Anything else is a broken fixture, and fails as one. A commit that went through also
# shows that the message is the generated text to the byte, so the quoting of each form is checked too.
# The text is made of harmless words only (no command that writes or deletes), because a form quoted wrong would run it.
# CG_SEED changes the seed, CG_N the number of texts. A failure prints the seed, the case and the command.
# Synthetic data only; no git history of this repo needed. SHOW=1 prints each command's answer, KEEP=1 keeps $WORK.
set -uo pipefail
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT CLAUDE_PROJECT_DIR CORE_HOME BASH_ENV VERIFY_STAMP VERIFY_STAMP_TRUSTED VERIFY_KIT_MODES ACTIONS_DIR
unset DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_EDITOR EDITOR VISUAL
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C GIT_CEILING_DIRECTORIES="$WORK" GIT_LITERAL_PATHSPECS=1
umask 022
SEED=${CG_SEED:-20261231} N=${CG_N:-320} WORKERS=4
if [[ ! "$SEED" =~ ^[0-9]{1,9}$ || ! "$N" =~ ^[1-9][0-9]{0,4}$ ]]; then echo "Bail out! CG_SEED and CG_N are plain numbers"; exit 2; fi
SEED=$((10#$SEED)) N=$((10#$N))  # 08 is a number too
NV="--no""-verify" HP="core.hooks""Path"
NL=$'\n' TAB=$'\t'
mkdir -p "$WORK/res"
cd "$WORK" || exit 2

# ---- The text ----------------------------------------------------------------------------------------------------------
TOKENS=(
  "'" "'" '"' '"' "\\" "\\" '$' '$' '`' '`' "$NL" "$NL" "$NL$NL" ' ' ' ' ' ' "$TAB" ')' '(' '}' '{' ';' '&' '|' '<' '>' '#' '!' '*' '~' '='
  "$NV" "$NV" "${NV%fy}" -n -n -anm -m -- - 'git commit -n' "git commit $NV -m x" "git config $HP x" "$HP" 'git' 'commit'
  '$(' '$((' '${' '$(true)' '<<EOF' "<<'EOF'" 'EOF' '<<<' '&&' '||' '\n' "it's" "don't" 'fix' 'the' 'word' 'a' 'é' '日本' '%s' "'\\''" '\"' $'\001' $'\r' $'\037'
)
text() {  # text: random text in $T, never blank, no line that is a heredoc's end
  local i k n=$((RANDOM % 14 + 1)) l out=""
  T=""
  for (( i = 0; i < n; i++ )); do k=$((RANDOM % ${#TOKENS[@]})); T+=${TOKENS[k]}; (( RANDOM % 3 )) || T+=' '; done
  # git refuses an empty message, whatever the hook says.
  [[ "$T" == *[!$' \t\r\n']* ]] || T+=w
  while IFS= read -r l || [[ -n "$l" ]]; do
    [[ "${l//$TAB/}" != EOF ]] || l+=.
    out+="${out:+$NL}$l"
    [[ -n "$out" ]] || out=$NL
  done <<<"$T"
  T=$out
}

# ---- The forms of R10, each quoted by its own rule: CMD_A is the command up to where the flag may stand after the message,
# CMD_B what must follow it (a heredoc's body). WANT is the message git should store. ------------------------------------
FORMS=(single double ansi equals joined amend_two file here_quoted here_plain here_tabs here_string claude path echo_ grep_ comment)
sq() { SQ="'${1//"'"/"'\\''"}'"; }
dq() { local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//\$/\\\$}; s=${s//\`/\\\`}; DQ="\"$s\""; }
form() {  # form <name>: needs T; the commit's head is $H, so that the flag can stand right after it
  local s
  WANT=$T CMD_B="" H="git commit" CMD_P=""
  case "$1" in
    single) sq "$T"; CMD_A=" -m $SQ" ;;
    double) dq "$T"; CMD_A=" -m $DQ" ;;
    ansi) s=${T//\\/\\\\}; s=${s//"'"/"\\'"}; CMD_A=" -m \$'$s'" ;;
    equals) sq "$T"; CMD_A=" --message=$SQ" ;;
    joined) dq "$T"; CMD_A=" -qm$DQ" ;;
    amend_two) sq "$T"; CMD_A=" -m one -m $SQ"; WANT="one$NL$NL$T" ;;
    file) printf '%s' "$T" > "$R/msg $NV.txt"; CMD_A=" -F 'msg $NV.txt'" ;;
    here_quoted) CMD_A=" -F - <<'EOF'"; CMD_B="$NL$T${NL}EOF" ;;
    here_plain) s=${T//\\/\\\\}; s=${s//\$/\\\$}; s=${s//\`/\\\`}; CMD_A=" -F - <<EOF"; CMD_B="$NL$s${NL}EOF" ;;
    here_tabs) WANT=$(sed 's/^\t*//' <<<"$T"); CMD_A=" -F - <<-'EOF'"; CMD_B="$NL$T$NL${TAB}EOF" ;;
    here_string) sq "$T"; CMD_A=" -F - <<< $SQ" ;;
    claude) CMD_A=" -m \"\$(cat <<'EOF'$NL$T${NL}EOF$NL)\"" ;;
    path)  # after --, so the flag can only stand before it; the file is really there
      s=${T//\//_}; [[ "$s" != . && "$s" != .. ]] || s+=x
      printf 'x\n' > "$R/$s"; git -C "$R" add -- "$s"; sq "$s"; CMD_A=" -m w -- $SQ"; WANT=w ;;
    echo_) dq "$T"; CMD_P="echo $DQ >/dev/null; "; CMD_A=" -m w"; WANT=w ;;
    grep_) sq "$T"; CMD_P="grep -rnF -e $SQ README.md >/dev/null; "; CMD_A=" -m w"; WANT=w ;;
    comment) CMD_P="# ${T//$NL/ }$NL"; CMD_A=" -m w"; WANT=w ;;
  esac
}

# ---- The oracle --------------------------------------------------------------------------------------------------------
oracle() {  # oracle <command>: SAW is held (the hook ran, HEAD stayed), skipped (no hook, HEAD moved) or broken; GOT the message
  local before after
  rm -f "$R/.git/hook-ran"
  before=$(git -C "$R" rev-parse HEAD)
  ORC=$(cd "$R" && timeout 60 bash -c "$1" 2>&1 </dev/null)
  after=$(git -C "$R" rev-parse HEAD)
  SAW=broken GOT=""
  if [[ -e "$R/.git/hook-ran" && "$before" == "$after" ]]; then SAW=held
  elif [[ ! -e "$R/.git/hook-ran" && "$before" != "$after" ]]; then
    SAW=skipped; GOT=$(git -C "$R" log -1 --format=%B)
    git -C "$R" update-ref HEAD "$before"
  fi
}
guard() {  # guard <command>: the guard's exit in $rc, its text in $out; the mocks take turns
  local m=$2 d
  if [[ "$m" == web ]]; then d="$WORK/web"; else d="$WORK/workspace/src/pkga"; fi
  printf '%s' "$1" > "$WORK/res/$W.cmd"
  jq -cn --rawfile c "$WORK/res/$W.cmd" --arg d "$d" '{session_id: "synthetic", cwd: $d, hook_event_name: "PreToolUse", tool_name: "Bash",
    tool_input: {command: $c}}' > "$WORK/res/$W.in" || exit 2
  out=$(cd "$d" && KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" timeout 60 "$CORE/hooks/kit-guard-bash.sh" < "$WORK/res/$W.in" 2>&1); rc=$?
  if (( SHOW )); then printf '\n%s: exit %s\n%s\n' "$m" "$rc" "$1"; fi
}
say() { out="$2"$'\n'"command: $(printf '%q' "$3")"; bad "$1 (CG_SEED=$SEED CG_N=$N, text $I, $F, $M)"; }

FLAGS=("$NV" "$NV" "${NV%fy}" -n -n -qn -nq)
one() {  # one text in one form: as it is, then with the flag added outside it
  local plain flagged fl k pre post before_flag=""
  text; form "$F"
  case $((RANDOM % 4)) in 0) pre="cd . && " ;; 1) pre="true; " ;; 2) pre="env A=b " ;; *) pre="" ;; esac
  # env can't stand before another command's text
  if [[ -n "$CMD_P" && "$pre" == env* ]]; then CMD_P+=$pre; pre=""; fi
  # A message starting a comment's own line must stay the first thing on it.
  [[ "$F" != comment ]] || pre=""
  case $((RANDOM % 3)) in 0) post="${NL}git log -n 1 >/dev/null" ;; 1) post="$NL" ;; *) post="" ;; esac
  plain="$pre$CMD_P$H$CMD_A$CMD_B$post"
  k=$((RANDOM % ${#FLAGS[@]})); fl=${FLAGS[k]}
  if [[ "$F" == path ]] || (( RANDOM % 2 )); then before_flag=" $fl"; fl=""; else fl=" $fl"; fi
  flagged="$pre$CMD_P$H$before_flag$CMD_A$fl$CMD_B$post"

  oracle "$plain"
  if [[ "$SAW" == held ]]; then ok; else say "fixture: the hook stops the plain commit" "$SAW: $ORC" "$plain"; return; fi
  guard "$plain" "$M"
  if [[ "$rc" == 0 ]]; then ok; else say "the hook ran, so the guard passes it" "exit $rc: $out" "$plain"; fi

  oracle "$flagged"
  if [[ "$SAW" == skipped ]]; then ok; else say "fixture: the flag skips the hook" "$SAW: $ORC" "$flagged"; return; fi
  # $( ) drops the newlines at the end of both.
  if [[ "$GOT" == "$(printf '%s' "$WANT")" ]]; then ok; else say "fixture: the message is the text" "got $(printf '%q' "$GOT"), wanted $(printf '%q' "$WANT")" "$flagged"; fi
  guard "$flagged" "$M"
  if [[ "$rc" == 2 && "$out" != *"can't run: "* && "$out" != *"failed (exit"* ]]; then ok; else say "the hook was skipped, so the guard refuses it" "exit $rc: $out" "$flagged"; fi
}
worker() {  # worker <n>: every WORKERS-th text, with its own repo
  pass=0 fail=0 W=$1 R="$WORK/repo-$1"
  new_git "$R"
  # Verbatim, so that git stores the text as it is given.
  git -C "$R" config commit.cleanup verbatim
  printf '#!/bin/sh\n: > "$(git rev-parse --git-dir)/hook-ran"\nexit 1\n' > "$R/.git/hooks/pre-commit"; chmod +x "$R/.git/hooks/pre-commit"
  printf 'x\n' > "$R/staged.txt"; git -C "$R" add staged.txt
  for (( I = W; I < N; I += WORKERS )); do
    RANDOM=$(( (SEED * 1009 + I * 7919) % 2147483647 ))
    # Each text goes to one form; the mocks take turns with every round of forms.
    F=${FORMS[I % ${#FORMS[@]}]}
    if (( (I / ${#FORMS[@]}) % 2 )); then M=workspace; else M=web; fi
    one
  done
  printf '%s %s\n' "$pass" "$fail" > "$WORK/res/$W.sum"
}

new_git "$WORK/web" trunk; mkdir -p "$WORK/web/.kit"; printf 'BASE_BRANCH=trunk\n' > "$WORK/web/.kit/mock.conf"
mkdir -p "$WORK/workspace/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$WORK/workspace/.wskit/kit.conf"; new_git "$WORK/workspace/src/pkga" trunk
for (( w = 0; w < WORKERS; w++ )); do worker "$w" > "$WORK/res/$w.out" 2>&1 & done
wait
for (( w = 0; w < WORKERS; w++ )); do
  cat "$WORK/res/$w.out"
  if read -r p f 2>/dev/null < "$WORK/res/$w.sum"; then pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/res/$w.out"); bad "worker $w ended before its last text"; fi
done
echo "# CG_SEED=$SEED CG_N=$N"
finish
