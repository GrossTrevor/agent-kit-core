# shellcheck shell=bash
# shellcheck disable=SC2034  # ROOT, MAIN, ... are read by the other slib modules
# kit-status internals: where things live, the clock, locking, reading and writing a status file.
# Config comes through cfg_get (a sed parse): like the hooks, this never sources repo files.

PHASES=(drafting approved planned in-progress review verified handoff pr-open merged deployed closed)
CTX=""; LOCKED=""
# view_json's answers about one spec (spec_where). Emptied here, so a caller's variable of the name is never believed.
_vj_slug="" _vj_branch="" _vj_else="" _vj_unsure=""
cleanup() { [[ -n "$LOCKED" ]] && kc_lock_release "$LOCKED"; [[ -n "$CTX" ]] && rm -rf "$CTX"; return 0; }
trap cleanup EXIT

die() { printf 'kit-status: %s\n' "$*" >&2; exit 2; }
say_err() { printf 'kit-status: %s\n' "$*" >&2; }

status_env() {  # sets ROOT, MAIN, SPECS_DIR, STATUS_DIR, PREFIX; prints why and fails when the kit isn't on here
  KA_PROBED=""  # the trust check asked adapter.sh with KIT_ROOT at $PWD; from here on it is MAIN
  if kc_multi; then
    ROOT=$(kc_find_root "$PWD") || { say_err "this isn't inside a kit-enabled workspace (no $(ka_get ENABLE_MARKER) above here) — $(ka_get ENABLE_HINT)"; return 1; }
  else
    git rev-parse --show-toplevel >/dev/null 2>&1 || { say_err "not inside a git repo"; return 1; }
    ROOT=$(kc_find_root "$PWD") || { say_err "this repo isn't kit-enabled (no $(ka_get ENABLE_MARKER)) — $(ka_get ENABLE_HINT)"; return 1; }
  fi
  MAIN=$(kc_main "$ROOT")
  SPECS_DIR=$(kc_specs_dir "$MAIN")
  STATUS_DIR="$MAIN/.agent/status"
  PREFIX=$(ka_get BRANCH_PREFIX)
  CTX=$(mktemp -d) || { say_err "can't create a temp directory"; return 1; }
}

now_ts() {
  if [[ -n "${KIT_STATUS_NOW:-}" ]]; then
    [[ "$KIT_STATUS_NOW" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || die "KIT_STATUS_NOW must look like 2026-11-08T12:00:00Z"
    echo "$KIT_STATUS_NOW"
  else date -u +%FT%TZ; fi
}
today() { if [[ -n "${KIT_STATUS_NOW:-}" ]]; then echo "${KIT_STATUS_NOW:0:10}"; else date +%F; fi; }
valid_date() { jq -en --arg d "$1" '$d | strptime("%Y-%m-%d") | mktime | strftime("%Y-%m-%d") == $d' >/dev/null 2>&1; }
at_ts() {  # at_ts <date or timestamp> → UTC timestamp jq can parse (fromdateiso8601 takes only ...Z)
  if [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && valid_date "$1"; then echo "$1T12:00:00Z"
  elif [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] && valid_date "${1:0:10}"; then echo "$1"
  else die "'$1' isn't a date (use YYYY-MM-DD or YYYY-MM-DDTHH:MM:SSZ)"; fi
}
check_slug() {
  [[ "$1" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || die "'$1' isn't a spec slug (lowercase letters, digits, . _ -)"
}
read_text() {  # read_text <inline text> <file>: whichever was given
  if [[ -n "$2" ]]; then [[ -f "$2" ]] || die "no such file: $2"; cat "$2"; else printf '%s' "$1"; fi
}

# Writes happen only in the main checkout: worktree agents may not reach it from their sandbox, and
# their copies of the spec files would diverge. The lead records what they report.
require_writable() {
  is_linked_worktree "$ROOT" && die "this is an agent worktree. Status and decisions are written from the main checkout: put this in your final message (or $(ka_get PROPOSALS_DIR)/<task-id>.md) and let the lead record it."
  mkdir -p "$STATUS_DIR"
  if [[ -e "$MAIN/.git" ]]; then  # a workspace root isn't a repo, so there's no exclude file to keep .agent/ out of
    local ex; ex=$(git -C "$MAIN" rev-parse --git-path info/exclude)
    [[ "$ex" == /* ]] || ex="$MAIN/$ex"
    mkdir -p "$(dirname "$ex")"
    grep -qxF '.agent/' "$ex" 2>/dev/null || grep -qE '^/?\.agent/?$' "$MAIN/.gitignore" 2>/dev/null || echo '.agent/' >> "$ex"
  fi
  lock_acquire
}
lock_signal() {  # lock_signal <TERM|INT|HUP>: let go of the lock, then end by that signal
  trap '' TERM INT HUP  # a second signal must not run cleanup again: the lock may be someone else's by then
  # Emptied because bash also runs the EXIT trap when the signal below ends it.
  cleanup; LOCKED="" CTX=""
  # By the signal, not exit: a caller's bash takes an INT its child exits from as handled, and goes on.
  trap - "$1"; kill -s "$1" "$$"
}
lock_acquire() {  # kc_lock_try (lib/common.sh): one holder, even under parallel fan-out
  local l="$STATUS_DIR/.lock" i _la_s _la_got=""
  # A signal between the lock file's creation and LOCKED would leave the lock behind, so until then it is only noted.
  # shellcheck disable=SC2064  # the signal's name is fixed here, on purpose
  for _la_s in TERM INT HUP; do trap "_la_got=$_la_s" "$_la_s"; done
  # Most holders are brief, so the first waits are short: 25 x 0.02 s + 95 x 0.1 s, still 10 s in all.
  for (( i = 0; i < 120; i++ )); do
    if ( trap '' TERM INT HUP; kc_lock_try "$l" ); then
      LOCKED=$l
      # shellcheck disable=SC2064
      for _la_s in TERM INT HUP; do trap "lock_signal $_la_s" "$_la_s"; done
      # A signal during the exit's own cleanup would run it again, and remove the next holder's lock.
      trap 'trap "" TERM INT HUP; cleanup' EXIT
      [[ -z "$_la_got" ]] || lock_signal "$_la_got"
      return 0
    fi
    [[ -z "$_la_got" ]] || lock_signal "$_la_got"
    if (( i < 25 )); then sleep 0.02; else sleep 0.1; fi
  done
  trap - TERM INT HUP
  [[ -z "$_la_got" ]] || lock_signal "$_la_got"
  die "another kit-status holds $l. If none is running, the user can remove it: $(kc_lock_remove_cmd "$l")"
}

status_file() { echo "$STATUS_DIR/$1.json"; }
store_exists() { [[ -f "$(status_file "$1")" ]]; }
store_load() {  # store_load <slug> → the JSON; a corrupt or newer file stops here and is never overwritten
  local f; f=$(status_file "$1")
  [[ -f "$f" ]] || die "no status for '$1' — run: kit-status init $1"
  jq -e 'select(.schema == 1)' "$f" 2>/dev/null || die "$f is corrupt or from a newer kit. Nothing was changed; fix the file or restore it, then retry."
}
store_write() {  # store_write <slug> <file holding the new JSON>
  local f; f=$(status_file "$1")
  jq -e 'select(.schema == 1 and (.phase | type == "string"))' "$2" >/dev/null 2>&1 || die "refusing to write an invalid status file for '$1' (kit bug)"
  local tmp; tmp=$(mktemp "$STATUS_DIR/.tmp.XXXXXX") || die "can't write in $STATUS_DIR"
  if ! { cp "$2" "$tmp" && mv "$tmp" "$f"; }; then rm -f "$tmp"; die "can't write $f"; fi
}
# store_update <slug> <by> <jq filter> [jq args...]: runs under the caller's lock. The filter sees $now,
# $by and hist(obj), which appends to the change history every report and forecast reads from.
store_update() {
  local slug=$1 by=$2 filter=$3; shift 3
  local out="$CTX/update.json"
  store_load "$slug" | jq --arg now "$(now_ts)" --arg by "$by" "$@" \
    "def hist(\$o): .history += [\$o + {at: \$now, by: \$by}]; $filter | .updated = \$now" > "$out" \
    || die "couldn't update the status for '$slug'; nothing was changed"
  store_write "$slug" "$out"
}
spec_exists_anywhere() { [[ -d "$MAIN/$SPECS_DIR/$1" ]] || git -C "$MAIN" cat-file -e "$(spec_branch "$1"):$SPECS_DIR/$1" 2>/dev/null; }

# ---- Spec files: the checkout's branch may not be the one holding the spec -----------------------
# In a workspace the specs sit at its root, outside any repo, so there's only the copy on disk; a spec's branch
# lives in each repo it touched, so "has the branch" means any of them.
main_is_repo() { [[ -e "$MAIN/.git" ]]; }
has_branch() {
  local r
  if main_is_repo; then git -C "$MAIN" rev-parse --verify -q "refs/heads/$1" >/dev/null; return; fi
  while IFS= read -r r; do git -C "$r" rev-parse --verify -q "refs/heads/$1" >/dev/null && return 0; done < <(kc_repos "$MAIN")
  return 1
}
current_branch() {  # the status is git's: 1 detached, above that it failed
  local _cb_r
  main_is_repo || { echo workspace; return 0; }
  git -C "$MAIN" symbolic-ref --short -q HEAD && return 0
  _cb_r=$?; echo DETACHED; return "$_cb_r"
}
# The branch that holds a spec: its owner's ship branch while that exists, else <prefix><slug>. Returns 2, having printed
# that fallback, when the record or git can't be read: a reader may go on with it, a writer must not. Cached in a file,
# not a variable, because view_json asks from subshells.
owner_branch() {
  local _ob_f="$CTX/owner-branch-$1" _ob_s _ob_refs _ob_b="" _ob_rc=0
  if [[ -f "$_ob_f" ]]; then
    { read -r _ob_rc; read -r _ob_b; } < "$_ob_f"
  else
    _ob_s=$(status_file "$1")
    if [[ -f "$_ob_s" ]]; then
      # Slurped, because jq succeeds on an empty file, which would read as "no record".
      _ob_b=$(jq -rs 'if length == 1 and (.[0] | type) == "object" then .[0].owner
          | if . == null then empty else .branch | if type == "string" then . else error("branch") end end
        else error("not a status file") end' "$_ob_s" 2>/dev/null) || { _ob_b=""; _ob_rc=2; }
    fi
    if [[ -n "$_ob_b" ]]; then
      if main_is_repo; then
        # for-each-ref rather than rev-parse: a git that fails must not look like a branch that is gone.
        if _ob_refs=$(git -C "$MAIN" for-each-ref --format='%(refname)' "refs/heads/$_ob_b" 2>/dev/null); then
          [[ $'\n'"$_ob_refs"$'\n' == *$'\n'"refs/heads/$_ob_b"$'\n'* ]] || _ob_b=""
        else _ob_b=""; _ob_rc=2; fi
      else has_branch "$_ob_b" || _ob_b=""; fi
    fi
    _ob_b=${_ob_b:-$PREFIX$1}
    printf '%s\n' "$_ob_rc" "$_ob_b" > "$_ob_f"
  fi
  printf '%s\n' "$_ob_b"
  return "$_ob_rc"
}
# For the spec's files: a squash-merged stage branch that lingers isn't in HEAD, so from merged on it no longer counts.
# A status of 2 says jq couldn't tell the phase: the branch printed is still the one to read.
spec_branch() {
  [[ -z "$_vj_slug" || "$1" != "$_vj_slug" ]] || { printf '%s\n' "$_vj_branch"; return 0; }
  local _sb_b _sb_r=0; _sb_b=$(owner_branch "$1")
  if [[ "$_sb_b" != "$PREFIX$1" ]]; then
    jq -e '.phase | IN("merged", "deployed", "closed")' "$(status_file "$1")" >/dev/null 2>&1
    case $? in 0) _sb_b="$PREFIX$1" ;; 1) ;; *) _sb_r=2 ;; esac
  fi
  printf '%s\n' "$_sb_b"
  return "$_sb_r"
}
# The ship branch --check and handoff read. A spec with no record may still have a run file from an older version: when
# <prefix><slug> is missing, the newest one naming the slug says which branch it is (B-85, D-4).
# Each file is read alone: one damaged file must not hide the others.
ship_of() {
  local slug=$1 f rows="" out
  out=$(owner_branch "$slug")
  f=$(status_file "$slug")
  if [[ "$out" != "$PREFIX$slug" ]] || has_branch "$out" || { [[ -f "$f" ]] && ! jq -e '.owner == null' "$f" >/dev/null 2>&1; }; then
    echo "$out"; return
  fi
  while IFS= read -r -d '' f; do
    out=$(jq -c --arg s "$slug" 'select(type == "object") | (.created // "" | tostring) as $c
      | .specs[]? | select(type == "object" and .slug == $s and (.ship | type) == "string" and .ship != "") | {c: $c, ship}' < "$f" 2>/dev/null) || continue
    [[ -n "$out" ]] && rows+=$out$'\n'
  done < <(find "$MAIN/.agent/hawthorne" -maxdepth 1 -type f -name 'run-*.json' -print0 2>/dev/null)
  out=$(jq -rs 'sort_by(.c) | last.ship // empty' <<<"$rows" 2>/dev/null) || out=""
  echo "${out:-$PREFIX$slug}"
}
branch_elsewhere() {  # branch_elsewhere <branch>: 0 it holds work this checkout doesn't have, 1 it doesn't, 2 git failed
  local _be_head _be_r
  ow_has_ref "$MAIN" "$1" || return
  # A failed git reads as "elsewhere" here, as ever; _vj_unsure keeps spec_where from remembering it.
  _be_head=$(current_branch) || (( $? == 1 )) || _vj_unsure=1
  [[ "$_be_head" != "$1" ]] || return 1
  # By its full name: git resolves a bare one to a tag first.
  git -C "$MAIN" merge-base --is-ancestor "refs/heads/$1" HEAD 2>/dev/null
  _be_r=$?
  (( _be_r <= 1 )) || _vj_unsure=1
  (( _be_r != 0 ))
}
ship_elsewhere() {  # the spec's branch holds work this checkout doesn't have; 2 git failed
  [[ "$1" != "$_vj_slug" || -z "$_vj_else" ]] || return "$_vj_else"
  main_is_repo || return 1
  branch_elsewhere "$(spec_branch "$1")"
}
# view_json's spec files are read in $( ) subshells, which can't tell one another what they found: asked once here, in
# view_json's shell, into its locals. Where the files are, never what they hold; nothing a failed git or jq said.
spec_where() {  # spec_where <slug>
  local _sw_b _sw_r
  owner_branch "$1" >/dev/null || return 0
  _sw_b=$(spec_branch "$1") || return 0
  _vj_slug=$1 _vj_branch=$_sw_b _vj_unsure=""
  ship_elsewhere "$1" 2>/dev/null; _sw_r=$?
  [[ -n "$_vj_unsure" ]] || (( _sw_r > 1 )) || _vj_else=$_sw_r
}
# A mode may take a spec on a branch without its log while <prefix><slug> still holds the unmerged one: that one is live.
dec_older() {  # dec_older <slug>: 0 and that branch, 1 there is none, 2 git failed
  local _do_old=$PREFIX$1 _do_b _do_o _do_rel="$SPECS_DIR/$1/decisions.md"
  main_is_repo || return 1
  _do_b=$(spec_branch "$1")
  [[ "$_do_b" != "$_do_old" ]] || return 1
  _do_o=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$_do_b" -- "$_do_rel") || return 2
  [[ -z "$_do_o" ]] || return 1
  branch_elsewhere "$_do_old" || return
  _do_o=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$_do_old" -- "$_do_rel") || return 2
  [[ -n "$_do_o" ]] || return 1
  printf '%s\n' "$_do_old"
}
spec_cat() {  # spec_cat <slug> <file>: the live copy of a spec file, wherever it is
  local rel="$SPECS_DIR/$1/$2" ref base b
  if [[ "$2" == decisions.md ]] && ref=$(dec_older "$1" 2>/dev/null); then git -C "$MAIN" show "refs/heads/$ref:$rel"; return; fi
  b=$(spec_branch "$1")
  if ship_elsewhere "$1" && git -C "$MAIN" cat-file -e "refs/heads/$b:$rel" 2>/dev/null; then git -C "$MAIN" show "refs/heads/$b:$rel"; return; fi
  b=refs/heads/$b
  if [[ -f "$MAIN/$rel" ]]; then cat "$MAIN/$rel"; return; fi
  main_is_repo || return 1
  base=$(base_ref "$MAIN")
  for ref in "$b" ${base:+"$base"}; do
    git -C "$MAIN" cat-file -e "$ref:$rel" 2>/dev/null && { git -C "$MAIN" show "$ref:$rel"; return; }
  done
  return 1
}
spec_has() { spec_cat "$1" "$2" >/dev/null 2>&1; }
spec_reqs() {  # spec_reqs <slug>: the requirements, or for a bugfix spec its bugfix.md
  spec_cat "$1" requirements.md 2>/dev/null || spec_cat "$1" bugfix.md
}

# Where the reviewer and verifier write: REVIEW_PATHS and EVIDENCE_PATHS, {slug} and {branch} filled in. A kit whose
# verifier may write somewhere its docs don't name lists both; the first that exists wins, and --check notes it.
# {branch} is the owner's at any phase: a merged stage's review stays where it was written. --check and handoff set
# CHECK_BRANCH when only a run file names a stage's branch (B-85).
path_of() { local p=$1; p=${p//\{slug\}/"$2"}; p=${p//\{branch\}/"${3:-${CHECK_BRANCH:-$(owner_branch "$2")}}"}; echo "$p"; }
review_path() {
  local l p; l=$(jq -r '.links.review // empty' "$(status_file "$1")" 2>/dev/null)
  [[ -n "$l" ]] && { echo "$l"; return; }
  while IFS= read -r p; do p=$(path_of "$p" "$1"); [[ -f "$MAIN/$p" ]] && { echo "$p"; return; }; done < <(ka_get REVIEW_PATHS)
  path_of "$(ka_get REVIEW_PATHS | head -n1)" "$1"
}
evidence_path() {
  local l p; l=$(jq -r '.links.evidence // empty' "$(status_file "$1")" 2>/dev/null)
  [[ -n "$l" ]] && { echo "$l"; return; }
  while IFS= read -r p; do p=$(path_of "$p" "$1"); [[ -f "$MAIN/$p" ]] && { echo "$p"; return; }; done < <(ka_get EVIDENCE_PATHS)
  path_of "$(ka_get EVIDENCE_PATHS | head -n1)" "$1"
}
last_commit_on() {  # last_commit_on <branch>: its newest commit time, across the workspace's repos
  local r t max=0
  if main_is_repo; then git -C "$MAIN" log -1 --format=%ct "$1" 2>/dev/null || echo 0; return; fi
  while IFS= read -r r; do t=$(git -C "$r" log -1 --format=%ct "$1" 2>/dev/null || echo 0); (( ${t:-0} > max )) && max=$t; done < <(kc_repos "$MAIN")
  echo "$max"
}
epoch_of() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }

# ---- The view: everything a screen, check or report needs, computed once by view.jq --------------
history_file() {  # finished tasks with real timestamps, across every spec in this repo
  local h="$CTX/history.json" f; local -a fs=()
  if [[ ! -f "$h" ]]; then
    for f in "$STATUS_DIR"/*.json; do [[ -f "$f" ]] && fs+=("$f"); done
    if (( ${#fs[@]} )); then jq -s '[.[] | .tasks[]? | select(.status == "done" and .started and .finished) | {size, started, finished}]' "${fs[@]}" > "$h" 2>/dev/null || echo '[]' > "$h"
    else echo '[]' > "$h"; fi
  fi
  echo "$h"
}
metrics_rows() { local c; c="$MAIN/$(ka_get METRICS_FILE)"; if [[ -f "$c" ]]; then echo $(( $(wc -l < "$c") - 1 )); else echo 0; fi; }
bl_map_file() {  # prints a file holding {"B-<n>": {status}}; a file, because view_json runs in subshells
  local bl_f="$CTX/backlog-map.json"
  if [[ ! -f "$bl_f" ]]; then
    { bl_parse | jq -c 'map({key: .id, value: {status}}) | from_entries'; } > "$bl_f" 2>/dev/null || echo '{}' > "$bl_f"
  fi
  echo "$bl_f"
}
view_json() {  # view_json <slug> [base] → the computed view; base leaves a run out of the next step
  local slug=$1 st="$CTX/st-$1.json" rv ev rverdict="" rconf=0 everdict="" sb last ship=false f
  local _vj_slug="" _vj_branch="" _vj_else="" _vj_unsure=""
  store_load "$slug" > "$st"
  rv=$(review_path "$slug"); ev=$(evidence_path "$slug")
  if [[ -f "$MAIN/$rv" ]]; then rverdict=$(head -n1 "$MAIN/$rv"); rconf=$(grep -c '^- \[confirmed\]' "$MAIN/$rv"); fi
  [[ -f "$MAIN/$ev" ]] && everdict=$(head -n1 "$MAIN/$ev")
  spec_where "$slug"
  sb=$(spec_branch "$slug")
  has_branch "$sb" && ship=true
  last=0; [[ $ship == true ]] && last=$(last_commit_on "$sb")
  dec_json "$slug" > "$CTX/dec-$slug.json"
  { spec_cat "$slug" tasks.md 2>/dev/null || true; } | boxes_json > "$CTX/box-$slug.json"
  local files=""
  for f in requirements design tasks plan; do
    spec_has "$slug" "$f.md" && files+=",\"$f\":true"
  done
  # Only a spec without requirements.md needs its bugfix.md looked for.
  [[ "$files" == *'"requirements"'* ]] || { spec_reqs "$slug" >/dev/null 2>&1 && files+=',"requirements":true'; }
  files="{${files#,}}"
  local wdraw wd=null
  wdraw=$(ka_get FORECAST_WORKDAYS); wdraw=${wdraw//[[:space:]]/}
  # Unset, empty or invalid: null, so the arithmetic is 0.6.2's calendar days.
  [[ -z "$wdraw" ]] || wd=$(kc_workdays "$wdraw") || wd=null
  # The record says only who has the spec; the run's state changes under it, so it is read on every call. An id that
  # couldn't be a run's (ow_check's rule) or a jq that fails reads as no run, which leaves the step as it is.
  local run rstate=""
  run=$(jq -r '.owner | objects | select(.mode == "hawthorne" or .mode == "moab") | .run | strings' "$st" 2>/dev/null) || run=""
  [[ "${2:-}" == base || ! "$run" =~ ^[A-Za-z0-9._-]+$ ]] || rstate=$(ow_run_state "$run")
  jq -n -L "$SLIB" --slurpfile s "$st" --slurpfile d "$CTX/dec-$slug.json" --slurpfile b "$CTX/box-$slug.json" \
    --slurpfile h "$(history_file)" --argjson files "$files" --arg now "$(now_ts)" --arg today "$(today)" \
    --arg rv "$rv" --arg rverdict "$rverdict" --argjson rconf "${rconf:-0}" --arg ev "$ev" --arg everdict "$everdict" \
    --argjson ship "$ship" --argjson last "${last:-0}" --argjson metrics "$(metrics_rows)" --argjson names "$(names_json)" \
    --argjson workdays "$wd" --arg wdraw "$wdraw" --slurpfile bl "$(bl_map_file)" --arg rstate "$rstate" \
    'include "view"; {backlog: $bl[0], run_state: $rstate, workdays: $workdays, workdays_raw: $wdraw, status: $s[0], decisions: $d[0], boxes: $b[0], history: $h[0], files: $files, now: $now, today: $today,
      review: {path: $rv, first: $rverdict, confirmed: $rconf}, evidence: {path: $ev, first: $everdict},
      git: {ship: $ship, last_commit: $last}, metrics_rows: $metrics, names: $names} | view' \
    || die "couldn't compute the view for '$slug' (kit bug or a hand-edited status file)"
}
NAMES_JSON=""
names_json() {  # the kit's skill and agent names, for the next action
  [[ -n "$NAMES_JSON" ]] || NAMES_JSON=$(jq -cn --arg spec "$(ka_get SKILL_SPEC)" --arg ship "$(ka_get SKILL_SHIP)" \
    --arg reviewer "$(ka_get AGENT_REVIEWER)" --arg verifier "$(ka_get AGENT_VERIFIER)" '{spec: $spec, ship: $ship, reviewer: $reviewer, verifier: $verifier}')
  echo "$NAMES_JSON"
}
# The box-key rule, shared by boxes_json and the Task index's tasks.md column: "T3", "3." and "**T3**" all name T3.
BOXKEY_JQ='def boxkey: gsub("[*`]"; "") | sub("[.:)]+$"; "")
  | if test("^[0-9][0-9.]*$") then "T" + . elif test("^[A-Za-z]+-?[0-9][0-9.]*$") then . else null end;'
boxes_json() {  # stdin: tasks.md → [{key, checked, text}]; Kiro ticks these
  jq -Rn "$BOXKEY_JQ"'[inputs | capture("^\\s*[-*] \\[(?<c>[ xX])\\]\\s*(?<t>.*)$")?
    | {key: (.t | split(" ")[0] // "" | boxkey), checked: (.c != " "), text: (.t | gsub("[*`]"; ""))}]'
}
active_slugs() {  # every spec with a status file, in name order
  local f
  for f in "$STATUS_DIR"/*.json; do [[ -f "$f" ]] && basename "$f" .json; done
}
untracked_specs() {  # spec directories with no status file (older specs)
  local d s
  for d in "$MAIN/$SPECS_DIR"/*/; do
    [[ -d "$d" ]] || continue
    s=$(basename "$d"); store_exists "$s" || echo "$s"
  done
}
