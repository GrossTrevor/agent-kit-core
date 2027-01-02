#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the probe is bash for another shell
# core-suite-speed T3.4 (R12): outside a view no spec is remembered, so an empty name must be looked up, not taken for the
# remembered one. The expected answers are those of the code before T3.4. No git history needed.
set -uo pipefail
unset KIT_ADAPTER HAWTHORNE_RUN
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
unset BRANCH_PREFIX _vj_slug _vj_branch _vj_else _vj_unsure
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"

r="$WORK/place"
if ! { new_git "$r" && mkdir -p "$r/.kit" && printf 'BASE_BRANCH=main\n' > "$r/.kit/mock.conf" \
  && git -C "$r" add .kit && git -C "$r" commit -qm kit; } > "$WORK/log" 2>&1; then
  echo "Bail out! can't build $r: $(cat "$WORK/log")" >&2; rm -rf "$WORK"; exit 2
fi
printf '%s\n' 'set -uo pipefail' 'CORE_HOME=$1; shift' \
  '. "$CORE_HOME/lib/adapter.sh"; . "$CORE_HOME/lib/common.sh"; . "$CORE_HOME/lib/owner.sh"; . "$CORE_HOME/lib/status/store.sh"' \
  'ka_load; status_env || exit 99' '"$@"' > "$WORK/probe.sh"
# answers <label> <exit> <stdout> <function> [<arg>...]: stderr must be empty
answers() {
  local l=$1 want_rc=$2 want=$3; shift 3
  (cd "$r" && bash "$WORK/probe.sh" "$CORE" "$@") > "$WORK/out" 2> "$WORK/err"; rc=$?
  out=$(cat "$WORK/out" "$WORK/err")
  code "$l: exit $want_rc" "$want_rc"
  eq "$l: stdout" "$(cat "$WORK/out"; echo .)" "$want."
  eq "$l: stderr" "$(cat "$WORK/err")" ''
}

answers "spec_branch of an empty name" 0 $'ship/\n' spec_branch ''
answers "dec_older of an empty name" 1 '' dec_older ''
answers "ship_elsewhere of an empty name" 1 '' ship_elsewhere ''
finish
