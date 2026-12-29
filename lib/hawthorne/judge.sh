# shellcheck shell=bash
# The decision judge (core-0-10-0-judge). Needs lib/adapter.sh and lib/hawthorne/policy.sh.

# hw_judge_cmd <prompt> <schema> <out>: the one reader of DECISION_JUDGE_CMD. Returns 0 with the filled command (nothing
# when the key is empty), or 1 with one line saying why it can't be used; any other output or status is a refusal too.
hw_judge_cmd() {
  local _hj_f=${KIT_ADAPTER:-"$CORE_HOME/../kit/adapter.conf"} _hj_cmd _hj_p _hj_why _hj_rc
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  # The loader takes an adapter it can't read as an empty one, which would switch the judge off.
  if [[ -e "$_hj_f" || -L "$_hj_f" ]] && ! [[ -f "$_hj_f" && -r "$_hj_f" ]]; then
    echo "DECISION_JUDGE_CMD can't be read: the adapter file isn't a readable file"; return 1
  fi
  ka_val _hj_cmd DECISION_JUDGE_CMD 2>/dev/null \
    || { echo "DECISION_JUDGE_CMD can't be read: it refers to itself or names a key that isn't there"; return 1; }
  [[ -n "$_hj_cmd" ]] || return 0
  for _hj_p in '<prompt>' '<schema>' '<out>'; do
    [[ "$_hj_cmd" == *"$_hj_p"* ]] || { echo "DECISION_JUDGE_CMD must contain $_hj_p"; return 1; }
  done
  # Quoted replacements: bash 5.2 expands an unquoted & to the matched text.
  _hj_cmd=${_hj_cmd//'<prompt>'/"$1"}
  _hj_cmd=${_hj_cmd//'<schema>'/"$2"}
  _hj_cmd=${_hj_cmd//'<out>'/"$3"}
  if [[ "$_hj_cmd" == *[\<\>]* ]]; then
    echo "DECISION_JUDGE_CMD holds a < or > beyond <prompt>, <schema> and <out>: an unknown placeholder or a redirect"; return 1
  fi
  _hj_why=$(hw_forbidden "$_hj_cmd"); _hj_rc=$?
  case "$_hj_rc" in
    1) printf '%s\n' "$_hj_cmd" ;;
    0) echo "DECISION_JUDGE_CMD is a command a run may never run: $_hj_why"; return 1 ;;
    *) echo "DECISION_JUDGE_CMD couldn't be checked against what a run may never run"; return 1 ;;
  esac
  return 0
}
