# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold jq
# Heads-ups: what the user tells a live run, or has it skip (core-0-10-0-headsup). The text is only ever data.

# The one definition of a held task, shared like HW_CHECKPOINT_JQ. Contract, with the run file as input:
# hw_hu_ok: the list is absent or well formed. hw_inforce: its unreleased entries, [] when not ok. hw_holds($slug; $id):
# those that cover the task. hw_held($slug; $id): any does, or the list can't be read; callers ask only of pending tasks.
HW_HOLD_JQ='
  def hw_hu_ok: (has("headsups") | not) or (.headsups | type == "array" and all(.[];
      type == "object" and (.id | type == "string" and test("^H-[0-9]+$")) and (.text | type == "string")
      and has("hold") and has("shown_at") and has("released_at")
      and (.hold | . == null or (type == "object" and (.slug | type == "string") and (.task | type | . == "string" or . == "null")))
      and (.shown_at | type | . == "string" or . == "null") and (.released_at | type | . == "string" or . == "null")));
  def hw_inforce: if hw_hu_ok then [.headsups[]? | select(.released_at == null)] else [] end;
  def hw_holds($slug; $id): [hw_inforce[] | select(.hold != null and .hold.slug == $slug and (.hold.task == null or .hold.task == $id))];
  def hw_held($slug; $id): (hw_hu_ok | not) or (hw_holds($slug; $id) | length > 0);
'

# "ok", or why not. Read before the lock for the message, and again under it, where it counts.
HW_HU_WHY_JQ='
  def hu_why:
    if hw_hu_ok | not then "the run file'"'"'s list of heads-ups can'"'"'t be read, so nothing was written"
    elif $rel then
      ([.headsups[]? | select(.id == $id)] | .[0]) as $e
      | if $e == null then "this run has no heads-up \($id)"
        elif $e.released_at != null then "\($id) was already released"
        elif $e.hold != null and any(.specs[]; .slug == $e.hold.slug and .finished) then
          "the spec that \($id) holds was wrapped up since, so that work is left for the next run"
        else "ok" end
    elif .finished_at != null then "no run is live: this one has finished"
    elif (.headsups | length) >= 20 then "this run already holds 20 heads-ups, released ones included"
    elif $slug == "" then "ok"
    else
      ([.specs[] | select(.slug == $slug)] | .[0]) as $s
      | ([.tasks[] | select(.slug == $slug and .id == $task)] | .[0]) as $t
      | if $s == null then "this run has no spec \($slug)"
        elif $s.finished then "\($slug) was already wrapped up, so there is nothing left to hold"
        elif $task == "" then "ok"
        elif $t == null then "this run has no task \($slug)/\($task)"
        elif $t.status == "pending" then "ok"
        elif $t.status == "running" then "\($slug)/\($task) is running, and a hold never interrupts it: use hawthorne stop"
        elif $t.status == "done" then "\($slug)/\($task) is done"
        elif $t.status == "parked" then "\($slug)/\($task) is parked"
        else "\($slug)/\($task) isn'"'"'t pending" end
    end;
'

hw_hu_after_hold() {  # hw_hu_after_hold <slug>: what the hold just recorded means for the run
  local _hu_words _hu_w
  _hu_words=$(st -r --arg slug "$1" "$HW_HOLD_JQ"'
    . as $r | [.tasks[] | select(.status == "done") | "\(.slug)/\(.id)"] as $done
    | def ready($s): any($r.tasks[]; .slug == $s and (.status == "running" or (.status == "pending"
        and all(.deps[]?; . as $d | "\($s)/\($d)" | IN($done[])) and (.id as $i | $r | hw_held($s; $i) | not))));
    (if any(.tasks[]; .slug == $slug and .status == "running") then "hand" else empty end),
    (if (ready($slug) | not) and any(.tasks[]; .slug == $slug and .status == "done") then "wrap" else empty end),
    (if any(.specs[] | select(.finished | not); ready(.slug)) then empty else "stop" end)') || return 0
  for _hu_w in $_hu_words; do
    case "$_hu_w" in
      hand) say "A hold covers pending tasks only: the task in hand goes on (hawthorne stop interrupts it)." ;;
      wrap) say "Nothing else in $1 is ready, so its finished work is wrapped up at the lead's next step. The hold can't be released after that." ;;
      stop) say "Nothing else in the run is ready, so the run stops." ;;
    esac
  done
}

hw_hu_shown() {  # hw_hu_shown <what next printed>: records when each id in it was first shown
  local _hu_ids
  _hu_ids=$(jq -c '[.headsups.list[]?.id]' <<<"$1") || return 0
  # Nothing new means no write at all
  st -e --argjson ids "$_hu_ids" 'any(.headsups[]?; (.id | IN($ids[])) and .shown_at == null)' >/dev/null 2>&1 || return 0
  # The answer is already out, so a write that fails only leaves the report saying it was never seen
  # A subshell drops the EXIT trap, so it sets its own, or a kill leaves the lock behind
  ( trap hw_unlock EXIT; st_update '.headsups |= map(if (.id | IN($ids[])) and .shown_at == null then .shown_at = $at else . end)' \
      --argjson ids "$_hu_ids" ) >/dev/null 2>&1 || return 0
}

cmd_headsup() {
  # A run must not talk to itself (R8). Set at all counts, empty included.
  [[ -z "${HAWTHORNE_RUN+x}" ]] || die "a heads-up is the user's: a run can't send or release one"
  local _hu_usage="usage: hawthorne headsup --text <t>|--text-file <f> [--hold <spec>[/<task>]] [--expect-base-move] | --release H-<n>"
  local _hu_text="" _hu_file="" _hu_hold="" _hu_id="" _hu_base=false _hu_rel=false _hu_seen=" "
  while (( $# )); do
    [[ "$_hu_seen" != *" $1 "* ]] || die "$1 is given twice"
    _hu_seen+="$1 "
    case "$1" in
      --expect-base-move) _hu_base=true; shift ;;
      --text|--text-file|--hold|--release)
        (( $# >= 2 )) || die "$1 needs a value"
        case "$1" in
          --text) _hu_text=$2 ;;
          --text-file) _hu_file=$2 ;;
          --hold) _hu_hold=$2 ;;
          --release) _hu_id=$2; _hu_rel=true ;;
        esac
        shift 2 ;;
      *) die "unknown argument: $1. $_hu_usage" ;;
    esac
  done
  local _hu_slug="" _hu_task="" _hu_clean="" _hu_size
  if [[ "$_hu_rel" == true ]]; then
    [[ "$_hu_seen" == " --release " ]] || die "--release takes nothing beside it"
  else
    [[ "$_hu_seen" != *" --text "* || "$_hu_seen" != *" --text-file "* ]] || die "give one of --text and --text-file"
    case "$_hu_seen" in
      *" --text-file "*)
        [[ -f "$_hu_file" && -r "$_hu_file" ]] || die "--text-file must be a readable file: $_hu_file"
        _hu_size=$(wc -c < "$_hu_file") || die "can't read $_hu_file"
        (( _hu_size <= 4096 )) || die "--text-file is over 4096 bytes: $_hu_file"
        _hu_clean=$(hw_note_clean < "$_hu_file") || die "can't clean the text" ;;
      *" --text "*) _hu_clean=$(printf '%s' "$_hu_text" | hw_note_clean) || die "can't clean the text" ;;
      *) die "a heads-up needs a text. $_hu_usage" ;;
    esac
    # hw_note_clean leaves the line and paragraph separators, and a heads-up is one line (R5)
    _hu_clean=$(printf '%s' "$_hu_clean" | jq -Rrs 'gsub("[\u2028\u2029]"; " ") | sub("^ +"; "") | sub(" +$"; "")') || die "can't clean the text"
    [[ -n "$_hu_clean" ]] || die "the text is empty"
    jq -en --arg t "$_hu_clean" '$t | length <= 200' >/dev/null || die "the text is over 200 characters"
    if [[ "$_hu_seen" == *" --hold "* ]]; then
      _hu_slug=${_hu_hold%%/*}
      [[ "$_hu_hold" != */* ]] || _hu_task=${_hu_hold#*/}
      [[ -n "$_hu_slug" && ( "$_hu_hold" != */* || -n "$_hu_task" ) ]] || die "--hold takes <spec> or <spec>/<task>"
    fi
  fi
  hw_run ""
  [[ "$_hu_rel" == true ]] || hw_alive || die "no run is live here, so there is nobody to tell"
  # Checked here, or hw_lock would wait and then blame another hawthorne
  [[ -w "$HW_DIR" ]] || die "can't write $HW_DIR: run this from the main checkout or your own shell"

  local -a _hu_args=(--argjson rel "$_hu_rel" --arg id "$_hu_id" --arg slug "$_hu_slug" --arg task "$_hu_task")
  local _hu_filter _hu_why _hu_out _hu_try
  if [[ "$_hu_rel" == true ]]; then
    _hu_filter='(.headsups[] | select(.id == $id)).released_at = $at | note("\($id) released")'
  else
    # The id goes out through debug: a read after the lock could be another sender's
    _hu_filter='"H-\(([.headsups[]?.id | ltrimstr("H-") | tonumber] | max // 0) + 1)" as $new
      | ($new | debug) as $printed
      | .headsups = ((.headsups // []) + [{id: $new, at: $at, text: $text,
          hold: (if $slug == "" then null else {slug: $slug, task: (if $task == "" then null else $task end)} end),
          expect_base_move: $base, shown_at: null, released_at: null}])
      | note("\($new) recorded")'
  fi
  # A second turn only when the run changed between the two checks
  for _hu_try in 1 2 3; do
    _hu_why=$(st -r "${_hu_args[@]}" "$HW_HOLD_JQ$HW_HU_WHY_JQ"'hu_why') || die "couldn't read $RUN_JSON"
    [[ "$_hu_why" == ok ]] || die "${_hu_why:-could not read $RUN_JSON}"
    # Captured in a subshell, so st_update's exit on a failed check doesn't end the command without its reason
    # The trap: a subshell drops the script's, and a kill would leave the lock behind
    if _hu_out=$(trap hw_unlock EXIT; st_update "$HW_HOLD_JQ$HW_HU_WHY_JQ"'if hu_why != "ok" then error("hu-recheck") else . end | '"$_hu_filter" \
        "${_hu_args[@]}" --arg text "$_hu_clean" --argjson base "$_hu_base" 2>&1); then
      if [[ "$_hu_rel" == true ]]; then say "$_hu_id released."; return 0; fi
      [[ "$_hu_out" =~ \[\"DEBUG:\",\"(H-[0-9]+)\"\] ]] || die "recorded, but its id can't be told: see ${RUN_MD#"$MAIN"/}"
      say "${BASH_REMATCH[1]} recorded. The lead sees it at its next step, which can be an hour or more away."
      [[ -z "$_hu_slug" ]] || hw_hu_after_hold "$_hu_slug"
      return 0
    fi
    [[ "$_hu_out" == *hu-recheck* ]] || break
  done
  grep -v '^\["DEBUG:"' <<<"$_hu_out" >&2
  exit 2
}
