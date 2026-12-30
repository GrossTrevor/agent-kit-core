#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guards, never run
# shellcheck disable=SC2030,SC2031  # each batch runs in its own subshell, on purpose; its totals come back in a file
# core-0-10-0-headsup T1 (R9): `hawthorne headsup` in both guards, on both mocks.
#   - the run guard (hooks/hawthorne-guard.sh) and the gate refuse it in every spelling they refuse `hawthorne stop` in,
#     behind a wrapper, behind a scheduler, and with HAWTHORNE_RUN cleared; so does `hawthorne overlay --add`.
#   - the kit's shell guard (hooks/kit-guard-bash.sh) refuses it behind a scheduler and with CLAUDECODE cleared or set, in
#     the spellings the committed guard tests hold for a user verb, and lets it through plain: the user's session may send.
#   - a commit message, a grep or a note that mentions it passes, and so does another verb in the same place.
# Each spelling is tried with `stop` too, which is refused today: a spelling that stopped meaning anything would fail
# there. The verb stands in four lists; each list has spellings that only it refuses. The names are built from pieces, as
# in the committed guard tests, because the session's own guards read command lines.
# What the verb does is in tests/test-headsup-send-0-10-0.sh. Every command is checked to parse as bash (bash -n) and none
# is run. Synthetic data only; needs no git history of this repo. SHOW=1 prints each answer, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CLAUDE_PROJECT_DIR CORE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE VERIFY_KIT_MODES
unset AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP VENDORED_PATHS AGENT_IMPLEMENTER ENV_FALLBACK_FROM DATABASE_URL DIRECT_URL
unset POSTGRES_URL LOCAL_DB_HOSTS GIT_DIR GIT_WORK_TREE GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
umask 022
JOBS=4
HWN="haw""thorne" CC="CLAUDE""CODE" RV="HAWTHORNE""_RUN"
HU="heads""up" NL=$'\n'
V="$HWN @W@"  # @W@: the verb, stop or headsup
PREFIX="Blocked by the Hawthorne run guard"
OWN="the user's own Hawthorne commands"
SCHED="behind a scheduler"
W_G8="$CC cleared or set"  # what the kit guard's refusal says
mkdir -p "$WORK/res"
cd "$WORK" || exit 2
L() { local IFS=$'\n'; printf '%s' "$*"; }  # L <line>...: the lines joined by newlines
shown() { local s=${1:0:200}; printf '%s' "${s//$'\n'/⏎}"; }

# ---- Checkouts ---------------------------------------------------------------------------------------------------------
place() {  # place <mock>: a checkout with a run's overlay, on a ship branch, in $WORK/<mock>
  local m=$1 p r
  if [[ "$m" == web ]]; then
    p="$WORK/web"; new_git "$p" trunk; mkdir -p "$p/.kit"; printf 'BASE_BRANCH=trunk\n' > "$p/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$p/.git/info/exclude"
    git -C "$p" add -A; git -C "$p" commit -qm kit; git -C "$p" switch -qc ship/demo
  else
    p="$WORK/workspace"; mkdir -p "$p/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$p/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$p/src/$r" trunk; git -C "$p/src/$r" switch -qc ship/demo; done
  fi
  mkdir -p "$p/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": []}}' > "$p/.agent/hawthorne/settings.json"
}
use() { M=$1 P="$WORK/$1" A="$CORE/tests/mocks/$1/kit/adapter.conf"; }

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

# ---- The three answers -------------------------------------------------------------------------------------------------
hook() {  # hook <hook> <command> [<VAR=value>...]: $out holds stdout and stderr, $rc the exit
  local h=$1 c=$2; shift 2
  printf '%s' "$c" > "$WORK/res/$CN.cmd"
  jq -cn --rawfile c "$WORK/res/$CN.cmd" --arg d "$P" '{session_id: "synthetic", transcript_path: "", cwd: $d, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/res/$CN.in" || exit 2
  out=$(cd "$P" && env KIT_ADAPTER="$A" "$@" timeout 60 "$CORE/hooks/$h" < "$WORK/res/$CN.in" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "$h" "$(shown "$c")" "$rc" "$out"; fi
  return 0
}
kit_no() {  # kit_no <label> <command>
  hook kit-guard-bash.sh "$2"
  if [[ "$rc" == 2 && "$out" == *"$W_G8"* ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "kit guard ($M), $1: refused: $(shown "$2")"; fi
}
kit_ok() {  # kit_ok <label> <command> [<VAR=value>...]
  hook kit-guard-bash.sh "$2" "${@:3}"
  if [[ "$rc" == 0 ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "kit guard ($M), $1: passes: $(shown "$2")"; fi
}
run_no() {  # run_no <label> <reason> <command>: the run guard blocks it and the gate denies it, both for that reason
  hook hawthorne-guard.sh "$3"
  if [[ "$rc" == 2 && "$out" == *"$PREFIX"* && "$out" == *"$2"* ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "run guard ($M), $1: refused: $(shown "$3")"; fi
  hook hawthorne-gate.sh "$3"
  if [[ "$out" == *'"behavior":"deny"'* && "$out" == *"$2"* ]]; then ok; else bad "gate ($M), $1: denied for it: $(shown "$3")"; fi
}
run_ok() {  # run_ok <label> <command>
  hook hawthorne-guard.sh "$2"
  if [[ "$rc" == 0 && "$out" != *"$PREFIX"* ]]; then ok; else out="exit $rc"$'\n'"$out"; bad "run guard ($M), $1: passes: $(shown "$2")"; fi
}

# =====================================================================================================================
# The spellings
# =====================================================================================================================
# The run guard, in command position: refused as the user's own command
RUN_R=(
  "$V" "$V --text 'main will move'" "$V --release H-1" "$V --hold alpha/T3 --text x" "  $V" "$V>/dev/null" "$V;" "$V && echo done"
  "$HWN   @W@" "true; $V" "true && $V" "false || $V" "true | $V" "$V &" "($V)" "{ $V; }" "x=\$($V)" "echo \"\$($V)\"" "\`$V\`"
  "$(L 'echo start' "$V")" "X=1 $V" "! $V" "if $V; then :; fi" "if true; then $V; fi" "if false; then :; else $V; fi"
  "for x in 1; do $V; done" "while $V; do break; done" "until $V; do break; done" "case x in a) $V;; esac"
  "bash -c '$V'" "sh -c \"$V\"" "eval $V" "exec $V" "exec -a x $V" "command $V" "builtin eval $V" "coproc $V" "time $V" "/usr/bin/time -p $V"
  "nohup $V" "nice $V" "nice -n 5 $V" "/usr/bin/nice $V" "ionice -c 3 $V" "setsid $V" "stdbuf -o L $V" "chrt -o 0 $V" "taskset 0x1 $V"
  "flock -w 1 f $V" "timeout 5 $V" "timeout -s KILL 5 $V" "timeout -k 1 5 $V" "unshare -r $V" "printf x | xargs -n 1 $V"
  "sudo $V" "sudo -u root $V" "env $V" "env -u X $V" "/usr/bin/env $V" "2>/dev/null $V" "</tmp/p $V" '${x-} '"$V" '$x '"$V"
  "find . -maxdepth 0 -exec $V \\;" "find . -maxdepth 0 -execdir $V \\;" "find . -ok $V \\;"
  "$HWN \\${NL}@W@" "cd /tmp && $V" "at 03:00 <<'X'$NL$V --text x${NL}X" "batch <<'X'$NL$V${NL}X"
  # the variable that R8 reads, cleared: the guard is what stops this
  "env -u $RV $V --text x" "env -i $V --text x" "$RV= $V --text x" "unset $RV; $V --text x" "unset $RV && $V --release H-1"
  "$(L "unset $RV" "$V --text x")" "export -n $RV; $V --text x" "env --unset=$RV $V --text x" "bash -c 'unset $RV; $V --text x'"
)
# The run guard, behind a scheduler and not in command position: only the scheduler entry's list refuses these
RUN_S=(
  "at now <<< '$V --text x'" "echo '$V --text x' | at now" "echo '$V' | batch" "echo '* * * * * $V' | crontab -"
  "(crontab -l; echo '0 3 * * * $V') | crontab -"
  "printf '0 3 * * * %s\\n' '$V' | crontab -" "systemd-run --user --unit x $V" "echo '$V' | /usr/bin/at now"
)
RUN_A=(  # near misses and mentions
  "git commit -m 'feat(T1): $V tells a live run something'" "git commit -m \"docs: $V --text x is the user's\""
  "git commit -m 'docs: echo $V into at now is refused'" "git commit -m 'docs: env -u $RV $V is refused'"
  "grep -rn '$V' docs" "grep -n \"$V\" README.md" "echo 'the user runs $V from their own shell'"
  "${V}s" "$V-x" "my-$V" "x$V" "$HWN next" "$HWN status"
)
# The kit's guard. First what its text pattern reads (a scheduler's stdin), then the committed tests' other spellings:
# CLAUDECODE cleared or set, the environment reset, the verb split or not written out, a function's body.
KIT_R=(
  "systemd-run --user $V" "echo '$V' | at now + 1 minute" "at 03:00 <<'X'$NL$V${NL}X" "echo '$V' | batch"
  "(crontab -l; echo '0 3 * * * $V') | crontab -" "systemd-run --user --on-calendar=03:00 $V" "batch <<'X'$NL$V${NL}X"
  "printf '0 3 * * * %s\\n' '$V' | crontab -" "/usr/bin/at now <<< '$V'" "$(L 'cat <<X | at now' "$V" 'X')" "at now <<< '$V --text x'"
  "env -u $CC $V" "env -i PATH=/usr/bin:/bin $V" "$CC= $V" "unset $CC; $V" "env -i $V" "unset $CC && $V" "env -u $CC $V --text 'x y'"
  "env --unset $CC $V" "env --unset=$CC $V" "env --un $CC $V" "env --u=$CC $V" "env -vu $CC $V" "env -u$CC $V" "env - $V" "env --ig $V"
  "env $CC= $V" "/usr/bin/env -u $CC $V" "sudo -u root env -u $CC $V" "nohup env -i PATH=/bin $V &" "export -n $CC; $V" "export $CC=; $V"
  "declare +x $CC; $V" "typeset +x $CC; $V" "f() { local +x $CC; $V; }; f" "unset -v $CC; $V" "unset \"$CC\"; $V" "unset CLAUDE''CODE; $V"
  "unset \$V; $V" "bash -c 'unset $CC; $V'" "eval 'unset $CC; $V'" "env -S '-u $CC $V'" "(export -n $CC; $V)" "x=\$(env -u $CC $V)"
  "$(L "unset $CC" "$V")" "$(L "export -n $CC" "$V")" "$(L "printf -v $CC ''" "$V")" "$(L "V=$CC" 'unset $V' "$V")"
  "$(L "unset $CC" "echo '$V' | bash")" "$(L "unset $CC" "bash <<< '$V'")" "$(L "export -n $CC" "bash -c \"$V\"")" "$(L "unset $CC" "bash <<'X'" "$V" 'X')"
  "h() { $HWN \"\$@\"; }; unset $CC; h @W@" "$(L "M=$HWN" "unset $CC" '$M @W@')" "$(L "unset $CC" "x='$V'" 'eval $x')"
  "$(L "unset $CC" "\$(echo $HWN) @W@")" "$(L "unset $CC" "\`echo $HWN\` @W@")" "$(L "unset $CC" "script -qc '$V' /dev/null")"
  "$(L "unset $CC" "watch -n 1 $V")" "$(L "unset $CC" "echo @W@ | xargs -I{} $HWN {}")" "$(L "unset $CC" "find . -maxdepth 0 -exec $V \\;")"
  "unset $CC; ${HWN:0:3}''${HWN:3} @W@" "unset $CC; ${HWN:0:1}\\${HWN:1} @W@" "unset $CC; $HWN\${IFS}@W@" "unset $CC; {$HWN,@W@}"
  "unset $CC; ${HWN:0:3}?${HWN:4} @W@" "unset $CC; /usr/*/$HWN @W@" "env -u $CC \"${HWN:0:3}\"'${HWN:3}' @W@" "env -i $HWN @W@{,}"
  "exec -c $V" "exec -cl $V" "sudo $V" "sudo -u root $V" "su -c '$V' root" "runuser -u u -- $V" "doas $V" "setpriv --reset-env $V"
  "/usr/bin/sudo -E $V" "M=$HWN; sudo \$M @W@" "$(L 'n=CLAUDE; n+=CODE' "f() { local \$n; $V; }; f")" "$(L 'n=CLAUDE; n+=CODE' "export \"\$n\"=; $V")"
  "$(L 'n=CLAUDE; n+=CODE' "read -r \"\$n\" </dev/null; $V")" "$(L 'n=CLAUDE; n+=CODE' "printf -v \"\$n\" ''; $V")"
  "$(L 'n=CLAUDE; n+=CODE' "declare \"\$n\"=''" "$V")" "$(L 'n=CLAUDE; n+=CODE' "mapfile -t \"\$n\" </dev/null" "$V")"
  "$(L 'shopt -s expand_aliases' "alias m=$HWN" "unset $CC" 'm @W@')" "$(L "hash -p /usr/local/bin/$HWN m" "unset $CC" 'm @W@')"
  "e=env; \$e -i $V" "\$(echo env) -i $V" "\$(echo at) now <<< '$V'" "b=batch; \$b <<< '$V'" "\${e:-env} -i $V" "/usr/bin/a? now <<< '$V'"
  "{at,now} <<< '$V'" "$(L 'b=batch' "\"\$b\" <<'X'" "$V" 'X')" "\`echo env\` -i $V" "\`echo at\` now <<< '$V'" "e\`echo nv\` -i $V"
  "$(L "\`echo at\` now <<X" "$V" 'X')" "(at now <<< '$V')" "{ at now <<< '$V'; }" "if (at now <<< '$V'); then :; fi" "bash -c '(at now <<< \"$V\")'"
  "sh -c '(env -i $V)'" "case x in a) at now <<< '$V';; esac" "coproc X (at now <<< '$V')" "echo \"\$(at now <<< '$V')\"" "f() (at now <<< '$V'); f"
  "function worker { env -i $V; }; worker" "function worker { at now <<< '$V'; }; worker" "function worker ( env -i $V ); worker"
  "worker () { env -i $V; }; worker" "$(L 'function worker' "{ env -i $V; }" 'worker')" "function worker { unset $CC; $V; }; worker"
)
KIT_A=(  # mentions
  "git commit -m 'feat(T1): $V tells a live run something'" "git commit -m 'at, batch, crontab and systemd-run before $V are refused'"
  "git commit -m 'env -u $CC, env -i and unset $CC before $V are refused'" "git commit -m '$V: refuse when $CC is cleared'"
  "git commit -m 'docs (v1,v2): explain $V'" "git commit -m 'docs: \`$V\` is the user command'"
  "git commit -m \"\$(cat <<'EOF'${NL}docs: the user runs $V${NL}EOF$NL)\""
  "grep -rn '$V' docs" "grep -rn 'export -n $CC' docs; grep -rn '$V' docs" "echo 'the user runs $V at night, from their own shell'"
  "$(L "unset $CC" "echo 'the user runs $V'")"
)
KIT_P=(  # the user's own session may send: the verb with its flags, no scheduler and nothing cleared
  "$HWN $HU --text 'main will move at about 23:00: I am merging PR 70' --expect-base-move"
  "$HWN $HU --text 'T3 needs a new spec, leave it' --hold orders-export/T3" "$HWN $HU --text-file notes/t.txt --hold orders-export"
  "$HWN $HU --release H-2" "cd /tmp && $HWN $HU --text x" "$HWN status; $HWN $HU --text x"
)

# =====================================================================================================================
# The batches
# =====================================================================================================================
b_parses() {
  local c w
  for c in "${RUN_R[@]}" "${RUN_S[@]}" "${RUN_A[@]}" "${KIT_R[@]}" "${KIT_A[@]}" "${KIT_P[@]}"; do
    w=${c//@W@/$HU}
    if out=$(bash -n -c "$w" 2>&1); then ok; else bad "fixture: bash parses: $(shown "$w")"; fi
  done
}
b_run() {  # b_run <mock> <verb> <part>: every fourth spelling, from <part> on
  local i c; use "$1"
  for (( i = $3; i < ${#RUN_R[@]}; i += 4 )); do c=${RUN_R[i]//@W@/$2}; run_no "in command position" "$OWN" "$c"; done
  for (( i = $3; i < ${#RUN_S[@]}; i += 4 )); do c=${RUN_S[i]//@W@/$2}; run_no "behind a scheduler" "$SCHED" "$c"; done
  for (( i = $3; i < ${#RUN_A[@]}; i += 4 )); do c=${RUN_A[i]//@W@/$2}; run_ok "a mention or a near miss" "$c"; done
}
b_run_twin() {  # another verb of the lead's in the same places
  local c; use "$1"
  for c in "${RUN_R[@]}" "${RUN_S[@]}"; do run_ok "the twin with a verb of the lead's" "${c//@W@/next}"; done
}
b_kit() {  # b_kit <mock> <verb> <part>
  local i c; use "$1"
  for (( i = $3; i < ${#KIT_R[@]}; i += 4 )); do c=${KIT_R[i]//@W@/$2}; kit_no "a scheduler, or $CC cleared or set" "$c"; done
  for (( i = $3; i < ${#KIT_A[@]}; i += 4 )); do c=${KIT_A[i]//@W@/$2}; kit_ok "a mention" "$c"; done
}
b_plain() {
  local c; use "$1"
  for c in "${KIT_P[@]}"; do kit_ok "the user's session may send" "$c"; kit_ok "the same with $CC set, as in a session" "$c" "$CC=1"; done
  for c in "${KIT_R[@]:0:18}"; do kit_ok "the twin with a verb that isn't the user's" "${c//@W@/status}"; done
}
b_overlay() {  # a rule that would allow it can't be put in an overlay. The run it needs is synthetic.
  local w; use "$1"
  jq -n '{schema: 1, id: "x", base: "trunk", specs: [], tasks: [], log: [], campaign: null}' > "$P/.agent/hawthorne/run-x.json"
  printf 'x\n' > "$P/.agent/hawthorne/current"
  for w in stop "$HU"; do
    out=$(cd "$P" && KIT_ADAPTER="$A" timeout 60 "$CORE/bin/hawthorne" overlay --add "$HWN $w" 2>&1 </dev/null); rc=$?
    code "overlay ($M): a rule for $w is refused" 2; has "overlay ($M): as something a run never does ($w)" "$OWN"
  done
}

for m in web workspace; do place "$m"; done
par b_parses
for m in web workspace; do
  for k in 0 1 2 3; do for w in stop "$HU"; do par b_run "$m" "$w" "$k"; par b_kit "$m" "$w" "$k"; done; done
  par b_plain "$m"
done
par b_run_twin web
collect
# Alone and last: it writes a run file into the checkout the others read
for m in web workspace; do b_overlay "$m"; done
finish
