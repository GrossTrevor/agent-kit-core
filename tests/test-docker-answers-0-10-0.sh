#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# core-suite-speed T5 (R22-R24, D-2 A): `agent-verify e2e`'s step "docker works" asks the Docker server, not only PATH.
# Every run calls the core's driver by path in a scratch repo under $WORK, with an explicit PATH: $WORK/sys mirrors the
# PATH the test started with, minus docker; $WORK/sys-nt also lacks timeout. The docker on PATH is always the stub.
#
# The docker stub appends its arguments to $DOCKER_LOG. `compose` works. `version` does what $DOCKER_MODE says:
#   up      the server's version, exit 0
#   slow    the same, after 2 s (inside the 10 s)
#   down    nothing from the server; on stderr a blank line, $ERR1, $ERR2; exit 1
#   empty   nothing from the server, no stderr, exit 0
#   hang    its pid, its parent's and its child's go to $PIDS, then nothing for 60 s
# Without `.Server` in the arguments it prints the client's part too, as the real one does, whether or not a server answers.
#
# What this pins: the FAIL line names "docker works"; the step's output has the first stderr line that isn't blank and not
# the one after it; "docker didn't answer within 10 s" when the limit runs out; with SANDBOX_RUNTIME set, the words
# "likely" and "sandbox", and `agent-verify e2e` with "own shell"; without docker, today's two lines, exactly.
# Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset CORE_TESTS_FORCE TEST_JOBS TEST_JOBS_MACHINE CORE_TESTS_DIR KIT_ADAPTER HAWTHORNE_RUN SANDBOX_RUNTIME \
  SKIP AGENT_VERIFY_SKIP REQUIRE_TESTS TEST_EVIDENCE_REGEX AV_ROOT AV_MAIN AV_MODE AV_STATE KIT_DIR CORE_HOME \
  VERIFY_STACKS VERIFY_GRAPHS FORMATTERS VERIFY_STAMP E2E_CMD E2E_COMPOSE E2E_FILTER E2E_FRAMEWORK \
  E2E_FRAMEWORK_DIRS E2E_NONE_REASON E2E_EVIDENCE_REGEX

# ---- PATH and stubs -----------------------------------------------------------------------------------------------------
IFS=: read -ra pdirs <<<"$PATH"
mirror() {  # mirror <dir> <hidden tool>...: links to everything on the PATH, minus these
  local to=$1 d t; shift
  mkdir -p "$to"
  for d in "${pdirs[@]}"; do
    [[ -n "$d" && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
    find "$d" -mindepth 1 -maxdepth 1 ! -type d -print0 2>/dev/null | xargs -0 -r ln -s -t "$to" -- 2>/dev/null
  done
  for t in "$@"; do rm -f "$to/$t"; done
}
SYS="$WORK/sys"; SYS_NT="$WORK/sys-nt"; ST="$WORK/stub-docker"; mkdir -p "$ST"
mirror "$SYS" docker
mirror "$SYS_NT" docker timeout gtimeout
P_ALL="$ST:$CORE/bin:$SYS"; P_NOTIMEOUT="$ST:$CORE/bin:$SYS_NT"; P_NODOCKER="$CORE/bin:$SYS"
on_path() { (PATH=$1; hash -r; command -v "$2") || true; }

DOCKER_LOG="$WORK/docker.log"; DOCKER_MODE="$WORK/docker-mode"; PIDS="$WORK/pids"; E2E_LOG="$WORK/e2e.log"
ERR1='synthetic: permission denied on the socket'; ERR2='synthetic: second line of the error'
{
  printf '#!/usr/bin/env bash\nDOCKER_LOG=%q\nDOCKER_MODE=%q\nPIDS=%q\nERR1=%q\nERR2=%q\n' \
    "$DOCKER_LOG" "$DOCKER_MODE" "$PIDS" "$ERR1" "$ERR2"
  cat <<'EOF'
printf '%s\n' "$*" >> "$DOCKER_LOG"
case "${1:-}" in
  compose) echo "Container synthetic-db  Started"; exit 0 ;;
  version) ;;
  *) echo "synthetic docker: unexpected command: $*" >&2; exit 64 ;;
esac
IFS= read -r m < "$DOCKER_MODE"
[[ "$*" == *.Server* ]] || printf 'Client:\n Version: 99.0.1\n'
case "$m" in
  slow) sleep 2; echo 99.0.2 ;;
  up) echo 99.0.2 ;;
  down) echo; printf '\n%s\n%s\n' "$ERR1" "$ERR2" >&2; exit 1 ;;
  empty) echo ;;
  hang) sleep 60 & printf '%s\n' "$$" "$PPID" "$!" > "$PIDS"; wait ;;
esac
exit 0
EOF
} > "$ST/docker"
{
  printf '#!/usr/bin/env bash\necho ran >> %q\n' "$E2E_LOG"
  printf 'echo "Tests  4 passed (4)"\n'
} > "$WORK/e2e.sh"
chmod +x "$ST/docker" "$WORK/e2e.sh"

eq "precondition: the docker on the PATH is the stub" "$(on_path "$P_ALL" docker)" "$ST/docker"
eq "precondition: the same without timeout" "$(on_path "$P_NOTIMEOUT" docker)" "$ST/docker"
eq "precondition: no docker on the PATH without the stub" "$(on_path "$P_NODOCKER" docker)" ""
eq "precondition: timeout is on the PATH" "$(on_path "$P_ALL" timeout)" "$SYS/timeout"
eq "precondition: no timeout on the PATH without it" "$(on_path "$P_NOTIMEOUT" timeout)" ""
# Nothing below may reach a real docker.
(( fail == 0 )) || { finish; exit 1; }

# ---- A kit with no stack module, and a repo with a compose file ---------------------------------------------------------
KIT="$WORK/kits/web/kit"; mkdir -p "$KIT"
cp -R "$CORE/tests/mocks/web/kit/." "$KIT/" || exit 2
grep -vE '^(E2E_FRAMEWORK|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" \
  > "$KIT/adapter.conf" || exit 2
R="$WORK/repo"
new_git "$R" main || exit 2
mkdir -p "$R/.kit"
printf 'E2E_FRAMEWORK=custom\nE2E_CMD=bash %s\n' "$WORK/e2e.sh" > "$R/.kit/mock.conf"
COMPOSE="$R/docker-compose.dev.yml"
printf 'services: {}\n' > "$COMPOSE"
git -C "$R" add -A && git -C "$R" commit -qm fixture || exit 2

# ---- Helpers ------------------------------------------------------------------------------------------------------------
ENVS=()
avr() {  # avr <PATH> <docker mode>: $out and $rc; $said is the failing step's output, $flat the same on one line; $took
  local t0=$SECONDS
  : > "$DOCKER_LOG"; : > "$E2E_LOG"; rm -f "$PIDS"; printf '%s\n' "$2" > "$DOCKER_MODE"
  out=$(cd "$R" && env "${ENVS[@]}" PATH="$1" KIT_ADAPTER="$KIT/adapter.conf" "$AV" e2e 2>&1 </dev/null |
    sed $'s/\033\\[[0-9;]*m//g'); rc=$?   # pipefail: agent-verify's status
  took=$((SECONDS - t0)); ENVS=()
  said=$(sed -n 's/^    //p' <<<"$out"); flat=$(tr '\n' ' ' <<<"$said")
  if (( SHOW )); then printf '\n$ agent-verify e2e (%s) exit %s, %ss\n%s\ndocker calls:\n%s\n' "$2" "$rc" "$took" "$out" "$(<"$DOCKER_LOG")"; fi
}
said_has() { if grep -qiE -- "$2" <<<"$flat"; then ok; else bad "$1 (the step's output, wanted /$2/)"; fi; }
said_hasnt() { if grep -qiE -- "$2" <<<"$flat"; then bad "$1 (the step's output must not match /$2/)"; else ok; fi; }
calls() { cut -d' ' -f1 "$DOCKER_LOG" | tr '\n' ' '; }
passed() {  # passed <tag>: the server was asked, then the services started, then the tests ran
  code "$1: exit 0" 0
  has "$1: PASS" '^VERIFY e2e: PASS'
  eq "$1: docker was asked before the services started" "$(calls)" 'version compose '
  eq "$1: the tests ran" "$(<"$E2E_LOG")" ran
}
failed() {  # failed <tag>: at "docker works", and nothing after it ran
  code "$1: exit 1" 1
  has "$1: the FAIL line names the step" '^VERIFY e2e: FAIL.*docker works'
  hasnt "$1: not a PASS" '^VERIFY e2e: PASS'
  eq "$1: no services were started" "$(grep -c '^compose' "$DOCKER_LOG")" 0
  eq "$1: the tests didn't run" "$(<"$E2E_LOG")" ""
}
asked() { eq "$1: docker was asked, once" "$(calls)" 'version '; }
sandbox_named() {
  said_has "$1: the sandbox is the likely cause" 'likely.*sandbox|sandbox.*likely'
  said_has "$1: run it from the user's own shell" 'agent-verify e2e.*own shell|own shell.*agent-verify e2e'
}
sandbox_unnamed() { said_hasnt "$1: no word of a sandbox" 'sandbox|own shell'; }

# ---- R22: the server answers --------------------------------------------------------------------------------------------
T="the server answers"
avr "$P_ALL" up
passed "$T"

T="the server answers after 2 s"
avr "$P_ALL" slow
passed "$T"

T="the server answers, in the sandbox"
ENVS=(SANDBOX_RUNTIME=1)
avr "$P_ALL" up
passed "$T"
hasnt "$T: no advice" 'own shell'

T="the server answers, no timeout on PATH"
avr "$P_NOTIMEOUT" up
passed "$T"

# ---- R23: docker is there and the server doesn't answer -----------------------------------------------------------------
T="client only"
avr "$P_ALL" down
failed "$T"; asked "$T"
said_has "$T: the first line of docker's error" "$ERR1"
said_hasnt "$T: only the first line" "$ERR2"
sandbox_unnamed "$T"

T="client only, in the sandbox"
ENVS=(SANDBOX_RUNTIME=1)
avr "$P_ALL" down
failed "$T"; asked "$T"
said_has "$T: the first line of docker's error" "$ERR1"
sandbox_named "$T"

T="client only, no timeout on PATH"
avr "$P_NOTIMEOUT" down
failed "$T"; asked "$T"
said_has "$T: the first line of docker's error" "$ERR1"
said_hasnt "$T: not an error about timeout" 'timeout'

T="an empty answer with exit 0"
avr "$P_ALL" empty
failed "$T"; asked "$T"
said_has "$T: the step says something about docker" 'docker'
sandbox_unnamed "$T"

T="an empty answer with exit 0, in the sandbox"
ENVS=(SANDBOX_RUNTIME=1)
avr "$P_ALL" empty
failed "$T"; asked "$T"
sandbox_named "$T"

# The limit is 10 s and the stub hangs for 60: 40 leaves a busy box 30 s.
T="docker hangs, in the sandbox"
ENVS=(SANDBOX_RUNTIME=1)
avr "$P_ALL" hang
failed "$T"; asked "$T"
said_has "$T: the message" "docker didn't answer within 10 s"
sandbox_named "$T"
if (( took < 40 )); then ok; else bad "$T: the step ends well before the 60 s (took $took s)"; fi
pids=()
[[ ! -f "$PIDS" ]] || mapfile -t pids < "$PIDS"
eq "$T: the stub wrote its three pids" "${#pids[@]}" 3
left=""
for _ in {1..50}; do
  left=""
  for p in "${pids[@]}"; do ! kill -0 "$p" 2>/dev/null || left+="$p "; done
  [[ -n "$left" ]] || break
  sleep 0.1
done
eq "$T: nothing is left running" "$left" ""

# ---- R24: no docker on PATH, today's message ----------------------------------------------------------------------------
TODAY=$'docker: not installed\nfix: install docker with your package manager, then run agent-verify again'
T="no docker"
avr "$P_NODOCKER" up
failed "$T"
eq "$T: today's message, unchanged" "$said" "$TODAY"

T="no docker, in the sandbox"
ENVS=(SANDBOX_RUNTIME=1)
avr "$P_NODOCKER" up
failed "$T"
eq "$T: today's message, unchanged" "$said" "$TODAY"

# ---- No compose file: docker isn't called -------------------------------------------------------------------------------
T="no compose file"
rm -f "$COMPOSE"
avr "$P_ALL" down
code "$T: exit 0" 0
has "$T: PASS" '^VERIFY e2e: PASS'
eq "$T: docker is never called" "$(calls)" ""
eq "$T: the tests ran" "$(<"$E2E_LOG")" ran

finish
