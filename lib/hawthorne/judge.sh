# shellcheck shell=bash
# shellcheck disable=SC2016,SC2015  # single quotes hold jq; in "A && B || refuse", either failure must refuse
# The decision judge (core-0-10-0-judge). Needs lib/adapter.sh and lib/hawthorne/policy.sh; hw_judge_gate and what it
# calls need lib/hawthorne/run.sh too. It only ever adds refusals: whatever can't be read or written is one.

# hw_judge_cmd <prompt> <schema> <out>: the one reader of DECISION_JUDGE_CMD. Returns 0 with the filled command (nothing
# when the key is empty), or 1 with one line saying why it can't be used; any other output or status is a refusal too.
hw_judge_cmd() {
  local _hj_f=${KIT_ADAPTER:-"$CORE_HOME/../kit/adapter.conf"} _hj_cmd _hj_p _hj_why _hj_rc _hj_d
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  # The loader takes an adapter it can't read as an empty one, which would switch the judge off.
  if [[ -e "$_hj_f" || -L "$_hj_f" ]] && ! [[ -f "$_hj_f" && -r "$_hj_f" ]]; then
    echo "DECISION_JUDGE_CMD can't be read: the adapter file isn't a readable file"; return 1
  fi
  # Behind a directory that can't be searched, an adapter looks the same as no adapter.
  _hj_d=$_hj_f
  while [[ ! -e "$_hj_d" && ! -L "$_hj_d" ]]; do
    [[ "$_hj_d" == */* ]] || { _hj_d=.; break; }
    _hj_d=${_hj_d%/*}; _hj_d=${_hj_d:-/}
  done
  if [[ ! -e "$_hj_d" ]] || [[ -d "$_hj_d" && ! -x "$_hj_d" ]]; then
    echo "DECISION_JUDGE_CMD can't be read: a directory above the adapter can't be searched, or is a dead link"; return 1
  fi
  # The loader drops a line it can't parse, so a mistyped key would read as an empty one.
  for _hj_p in "${KA_BAD[@]+"${KA_BAD[@]}"}"; do
    [[ "$_hj_p" != *DECISION_JUDGE_CMD* ]] \
      || { echo "DECISION_JUDGE_CMD can't be read: adapter ${_hj_p%%:*} names it and isn't KEY=value"; return 1; }
  done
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

# hw_judge_question <log entry>: sets HW_JUDGE_QUESTION and HW_JUDGE_LETTERS (its option letters, each between spaces).
# Only the fields named here are kept, so that nothing unknown can carry the lead's recommendation to the judge.
hw_judge_question() {
  local LC_ALL=C _hj_line _hj_keep=0 _hj_opts=0 _hj_head="" _hj_used="" _hj_past=""
  local _hj_label='^[*][*](Why it matters now|Context|Options):[*][*]'
  local _hj_ore='^[[:space:]]*([-*+][[:space:]]+)?([*][*])?([(])?([*][*])?([A-Z])([*][*])?[.):]'
  # "My first word is recommend", a bold label behind any punctuation, or a heading
  local _hj_stop='^[^A-Za-z]*([*][*]|__|[Rr][Ee][Cc][Oo][Mm][Mm][Ee][Nn][Dd])|^[[:space:]]*#'
  HW_JUDGE_LETTERS=" "
  HW_JUDGE_QUESTION="Answer the question below: the letter of one option, or none if no option is right; your confidence (high, medium or low); and a short reason. Reply with one JSON object holding option, confidence and reason, and nothing else."$'\n\n'
  while IFS= read -r _hj_line; do
    if [[ -z "$_hj_head" && "$_hj_line" == "### D-"* ]]; then
      _hj_head=1
    # A label opens its field once and never after the recommendation: a repeat there would carry the lead's choice.
    elif [[ -z "$_hj_past" && "$_hj_line" =~ $_hj_label && "$_hj_used" != *"|${BASH_REMATCH[1]}|"* ]]; then
      _hj_used+="|${BASH_REMATCH[1]}|"; _hj_keep=1; _hj_opts=0
      [[ "${BASH_REMATCH[1]}" != Options ]] || _hj_opts=1
    elif (( _hj_opts )) && [[ "$_hj_line" =~ $_hj_ore ]]; then
      HW_JUDGE_LETTERS+="${BASH_REMATCH[5]} "
    else
      if [[ "$_hj_line" =~ $_hj_stop ]]; then
        _hj_keep=0; _hj_opts=0
        # An indented line that merely starts with the word is wrapped text of its field; later labels still open.
        [[ "$_hj_line" != *[Rr][Ee][Cc][Oo][Mm][Mm][Ee][Nn][Dd]* \
          || "$_hj_line" =~ ^[[:space:]]+[Rr][Ee][Cc][Oo][Mm][Mm][Ee][Nn][Dd] ]] || _hj_past=1
      fi
      (( _hj_keep )) || continue
    fi
    HW_JUDGE_QUESTION+=$_hj_line$'\n'
  done <<<"$1" || return 1
  [[ -n "$_hj_head" ]]
}

# hw_judge_read <answer file> <lead's letter> <option letters>: prints {option, confidence, reason, why}; why is null only
# when the judge agrees. The judge's words go through jq as data and nowhere else.
hw_judge_read() {
  local _hj_why="" _hj_out="" _hj_tmp _hj_n
  if [[ -L "$1" ]]; then _hj_why="the answer file is a link"
  elif [[ ! -e "$1" ]]; then _hj_why="there is no answer: the judge wrote no file"
  elif [[ ! -f "$1" ]]; then _hj_why="the answer isn't a regular file"
  elif ! _hj_tmp=$(mktemp); then _hj_why="the answer can't be copied to be checked"
  else
    # Only the copy is measured and read, so the file can't change between the two.
    if ! head -c 65537 -- "$1" >"$_hj_tmp" 2>/dev/null || ! _hj_n=$(wc -c <"$_hj_tmp") || ! [[ "${_hj_n//[[:space:]]/}" =~ ^[0-9]+$ ]]; then
      _hj_why="the answer file can't be read"
    elif (( ${_hj_n//[[:space:]]/} > 65536 )); then _hj_why="the answer is over 64 KiB"
    else
      _hj_out=$(jq -cs --arg lead "$2" --arg letters "$3" '
        def clean: gsub("[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u2028-\u202e\u2066-\u2069]"; "") | .[:300];
        if length == 1 then .[0] else empty end
        | select(type == "object" and keys == ["confidence", "option", "reason"] and all(.[]; type == "string")
            and (.confidence == "high" or .confidence == "medium" or .confidence == "low"))
        | .option as $o
        | {option: ($o | clean), confidence, reason: (.reason | clean),
           why: (if $o == "none" then "the judge says none of the options"
                 elif any($letters | split(" ")[] | select(. != ""); . == $o) | not then "the judge names no option of the brief"
                 elif $o != $lead then "the judge names option \($o), not \($lead)"
                 elif .confidence == "low" then "the judge is not confident enough (low)"
                 else null end)}' "$_hj_tmp" 2>/dev/null) || _hj_out=""
      [[ -n "$_hj_out" ]] || _hj_why="the answer isn't one JSON object of the schema's shape"
    fi
    rm -f -- "$_hj_tmp"
  fi
  if [[ -n "$_hj_why" ]]; then
    jq -cn --arg w "$_hj_why" '{option: null, confidence: null, reason: null, why: $w}'
  else
    printf '%s\n' "$_hj_out"
  fi
}

_hj_park() {  # _hj_park <D-id> <why>: the refusal the lead sees; exits 3
  say "OUTSIDE THE RULES: $1: the decision judge: $2. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --d $1"
  exit 3
}

_hj_record() {  # _hj_record <slug> <D-id> <fields, a JSON object with a state>: ends the script when it can't write
  # The move is checked here, under the run file's lock: what the gate read earlier may be stale by now.
  st_update '[.judge[]? | select(.slug == $s and .d == $d) | .state] as $was
    | if $f.state == "refused" or ($f.state == "asked" and $was == []) or ($f.state == "agreed" and ($was == ["asked"] or $was == ["agreed"]))
      then . else error("the record moved on") end
    | ($f + (if $f.state == "asked" then {asked: $at} else {} end)) as $n
    | if any(.judge[]?; .slug == $s and .d == $d) then .judge |= map(if .slug == $s and .d == $d then . + $n else . end)
      else .judge += [{slug: $s, d: $d, asked: null, lead: null, sha: null, option: null, confidence: null, reason: null, why: null} + $n] end
    | note("\($s) \($d): the decision judge: \($n.state)")' --arg s "$1" --arg d "$2" --argjson f "$3"
}

_hj_refuse() {  # _hj_refuse <slug> <D-id> <why> [<more fields>]: records it where it can, and refuses either way
  local _hj_x=${4:-} _hj_f
  [[ -n "$_hj_x" ]] || _hj_x='{}'
  # A subshell, because a failed write ends the script and the refusal must still be made.
  if ! { _hj_f=$(jq -cn --argjson x "$_hj_x" --arg w "$3" '$x + {state: "refused", why: $w}') \
    && (_hj_record "$1" "$2" "$_hj_f") >/dev/null 2>&1; }; then
    # The record still says asked, and the gate takes no answer without its question.
    # Through a linked folder these names would be someone else's files.
    [[ ! -d "$HW_DIR/judge" || -L "$HW_DIR/judge" ]] \
      || rm -f -- "$HW_DIR/judge/$RUN-$1-$2.md" "$HW_DIR/judge/$RUN-$1-$2.json" 2>/dev/null
  fi
  _hj_park "$2" "$3"
}

# hw_judge_ask <slug> <D-id> <lead> <sha> <log entry> <command> <question file> <answer file> <schema>: asks once; exits 4,
# or 3 when it can't ask.
hw_judge_ask() {
  local LC_ALL=C _hj_pre _hj_p _hj_dir=${7%/*}
  _hj_pre=$(jq -cn --arg l "$3" --arg h "$4" '{lead: $l, sha: $h}') || _hj_park "$2" "the question can't be recorded"
  # The command is one line the lead runs as it is, so nothing in it may need quoting.
  [[ "$1" =~ ^[a-z0-9][a-z0-9._-]*$ && "$2" =~ ^D-[0-9]+$ && "$RUN" =~ ^[A-Za-z0-9._+-]+$ ]] \
    || _hj_refuse "$1" "$2" "the run id, slug or decision id can't go into a path" "$_hj_pre"
  for _hj_p in "$7" "$8" "$9"; do
    [[ "$_hj_p" =~ ^[A-Za-z0-9._/+-]+$ ]] || _hj_refuse "$1" "$2" "a path needs quoting, so no command can be printed" "$_hj_pre"
  done
  [[ "$6" != *$'\n'* ]] || _hj_refuse "$1" "$2" "DECISION_JUDGE_CMD isn't one line" "$_hj_pre"
  [[ ! -L "$_hj_dir" ]] && { [[ -d "$_hj_dir" ]] || mkdir "$_hj_dir" 2>/dev/null; } \
    || _hj_refuse "$1" "$2" "the judge folder isn't a folder that can be used" "$_hj_pre"
  # An answer written before the question must never be read.
  rm -f -- "$7" "$8" 2>/dev/null && [[ ! -e "$8" && ! -L "$8" ]] \
    || _hj_refuse "$1" "$2" "an old question or answer can't be removed" "$_hj_pre"
  hw_judge_question "$5" || _hj_refuse "$1" "$2" "the question can't be built from the log's entry" "$_hj_pre"
  [[ "$HW_JUDGE_LETTERS" == *" $3 "* ]] || _hj_refuse "$1" "$2" "the question doesn't list the lead's option" "$_hj_pre"
  printf '%s' "$HW_JUDGE_QUESTION" 2>/dev/null >"$7" || _hj_refuse "$1" "$2" "the question can't be written" "$_hj_pre"
  _hj_p=$(jq -c '. + {state: "asked"}' <<<"$_hj_pre") || _hj_park "$2" "the question can't be recorded"
  _hj_record "$1" "$2" "$_hj_p"
  say "$2: ask the decision judge first. Run the next line as the whole command, then run this decide again."
  say "$6"
  exit 4
}

# hw_judge_gate <slug> <D-id> <answer's Option> <log entry>: cmd_decide's one call, after the floor. It returns only when
# the decision may be recorded: the key is empty, or the judge agrees. Otherwise it exits 3 or 4. Never call it in $( ).
hw_judge_gate() {
  local _hj_q="$HW_DIR/judge/$RUN-$1-$2.md" _hj_schema="$CORE_HOME/lib/hawthorne/judge-answer.schema.json"
  local _hj_a="$HW_DIR/judge/$RUN-$1-$2.json" _hj_cmd _hj_rc _hj_lead _hj_sha _hj_rec _hj_state _hj_res _hj_new _hj_now
  _hj_cmd=$(hw_judge_cmd "Read $_hj_q and answer the question in it, without reading any decision log or brief." "$_hj_schema" "$_hj_a"); _hj_rc=$?
  if [[ "$_hj_rc" == 0 && -z "$_hj_cmd" ]]; then return 0; fi

  _hj_lead=$(hw_letter "$3")
  _hj_sha=$(printf '%s\n%s' "$4" "$_hj_lead" | sha256sum) || _hj_sha=""
  _hj_sha=${_hj_sha%% *}
  [[ "$_hj_sha" =~ ^[0-9a-f]{64}$ ]] || _hj_park "$2" "the log's entry can't be hashed"
  # A record that can't be read is never taken for one that isn't there.
  _hj_rec=$(st -c --arg s "$1" --arg d "$2" '
    if has("judge") | not then null
    elif (.judge | type) != "array" or any(.judge[]; type != "object" or (.slug | type) != "string" or (.d | type) != "string") then error("damaged")
    else [.judge[] | select(.slug == $s and .d == $d)]
      | if length == 0 then null elif length == 1 then .[0] else error("damaged") end
    end' 2>/dev/null) || _hj_park "$2" "its record in the run file can't be read"
  _hj_state=$(jq -r 'if . == null then "none" elif .state == "asked" or .state == "agreed" or .state == "refused" then .state else "unknown" end' <<<"$_hj_rec" 2>/dev/null) || _hj_state=unknown
  case "$_hj_state" in
    none | asked | agreed) ;;
    refused) _hj_park "$2" "it was already refused in this run" ;;
    *) _hj_park "$2" "its record in the run file can't be read" ;;
  esac
  # A refusal the run file couldn't take removes the question, or leaves a linked folder, so this keeps it refused.
  [[ "$_hj_state" == none ]] || [[ -f "$_hj_q" && ! -L "$_hj_q" && ! -L "${_hj_q%/*}" ]] \
    || _hj_refuse "$1" "$2" "its question file is gone or its folder is a link, so no answer can count"

  if (( _hj_rc != 0 )); then
    _hj_new='{}'
    if [[ "$_hj_state" == none ]]; then
      _hj_new=$(jq -cn --arg l "$_hj_lead" --arg h "$_hj_sha" '{lead: $l, sha: $h}') || _hj_new='{}'
    fi
    _hj_refuse "$1" "$2" "${_hj_cmd:-DECISION_JUDGE_CMD was not checked}" "$_hj_new"
  fi
  if [[ "$_hj_state" == none ]]; then hw_judge_ask "$1" "$2" "$_hj_lead" "$_hj_sha" "$4" "$_hj_cmd" "$_hj_q" "$_hj_a" "$_hj_schema"; fi

  [[ $(jq -r --arg h "$_hj_sha" --arg l "$_hj_lead" 'if .sha == $h and .lead == $l then "same" else "changed" end' <<<"$_hj_rec") == same ]] \
    || _hj_refuse "$1" "$2" "the log's entry or the lead's option changed after the judge was asked"
  hw_judge_question "$4" || _hj_refuse "$1" "$2" "the question can't be built from the log's entry"
  # The judge answered the file, which another call may have written. cmp, as $(<file) drops newlines and NULs.
  printf '%s' "$HW_JUDGE_QUESTION" | cmp -s - "$_hj_q" \
    || _hj_refuse "$1" "$2" "its question file doesn't hold the question for the log's entry"
  _hj_res=$(hw_judge_read "$_hj_a" "$_hj_lead" "$HW_JUDGE_LETTERS") || _hj_res=""
  [[ -n "$_hj_res" ]] || _hj_refuse "$1" "$2" "the answer can't be checked"
  if [[ $(jq -r 'if .why == null then "agreed" else "no" end' <<<"$_hj_res") != agreed ]]; then
    _hj_new=$(jq -c 'del(.why)' <<<"$_hj_res") || _hj_new='{}'
    _hj_refuse "$1" "$2" "$(jq -r '.why // "the answer was not checked"' <<<"$_hj_res")" "$_hj_new"
  fi
  _hj_new=$(jq -c '. + {state: "agreed"}' <<<"$_hj_res") || _hj_park "$2" "the agreement can't be recorded"
  (_hj_record "$1" "$2" "$_hj_new") >/dev/null || _hj_park "$2" "the agreement can't be recorded"
  # The answer is written to the log as it is now, which may not be the text the judge saw. Last, to keep that gap short.
  _hj_now=$(hw_kit decision show "$1" "$2") && [[ "$_hj_now" == "$4" ]] \
    || _hj_refuse "$1" "$2" "the log's entry changed, or can't be read, before the decision was recorded"
  return 0
}
