# shellcheck shell=bash
# shellcheck disable=SC2154,SC2016  # MAIN comes from the caller; single quotes hold jq
# Which mode has a spec, and whether another may take it without losing work. Shared by kit-status and hawthorne, so the
# two can't disagree. A failed git, find or jq is never "no such branch" or an empty list: it is "couldn't tell" (2).

# The rule of hw_alive (lib/hawthorne/session.sh), which kit-status doesn't source: change the two together.
ow_alive() {  # 0 the run's supervisor is alive, 1 it isn't, 2 couldn't tell
  local _ow_h="$MAIN/.agent/hawthorne" _ow_p="" _ow_m _ow_bad=1
  [[ -e "$_ow_h/pid" ]] || return 1
  _ow_p=$(cat "$_ow_h/pid" 2>/dev/null) || _ow_bad=2
  [[ -n "$_ow_p" ]] && kill -0 "$_ow_p" 2>/dev/null && return 0
  [[ -e "$_ow_h/alive" ]] || return "$_ow_bad"
  _ow_m=$(stat -c %Y "$_ow_h/alive" 2>/dev/null || stat -f %m "$_ow_h/alive" 2>/dev/null) || return 2
  (( $(date +%s) - _ow_m < 90 )) && return 0
  return "$_ow_bad"
}
ow_run_state() {  # ow_run_state <run id>: live, prepared, stopped, finished, gone or unknown
  local _ow_h="$MAIN/.agent/hawthorne" _ow_f _ow_s _ow_cur="" _ow_rc
  _ow_f="$_ow_h/run-$1.json"
  if [[ -d "$_ow_h" && ! ( -r "$_ow_h" && -x "$_ow_h" ) ]]; then echo unknown; return; fi
  [[ -e "$_ow_f" || -L "$_ow_f" ]] || { echo gone; return; }
  # "Time used" alone misses a session of 0 seconds and a run resumed before it used any, hence restarts.
  _ow_s=$(jq -rs 'if length == 1 and (.[0] | type) == "object" and (.[0] | has("finished_at")) then .[0]
    | if .finished_at != null then (if .stop_reason == "stopped" then "stopped" else "finished" end)
      elif .segment_started != null or (.used_seconds // 0) > 0 or (.restarts // 0) > 0 then "begun" else "prepared" end
    else error("not a run") end' "$_ow_f" 2>/dev/null) || { echo unknown; return; }
  if [[ -e "$_ow_h/current" ]]; then _ow_cur=$(cat "$_ow_h/current" 2>/dev/null) || { echo unknown; return; }; fi
  case "$_ow_s" in
    begun)
      # pid and alive belong to the directory, so they speak for this run only while it is the current one. Init moves
      # `current` while a supervisor is going, so a live one under another run leaves this one's state open (D-8 A).
      if [[ "$_ow_cur" != "$1" ]]; then
        [[ -n "$_ow_cur" && -e "$_ow_h/run-$_ow_cur.json" ]] || { echo stopped; return; }
        ow_alive; _ow_rc=$?
        if (( _ow_rc == 1 )); then echo stopped; else echo unknown; fi
        return
      fi
      ow_alive; _ow_rc=$?
      case "$_ow_rc" in 0) echo live ;; 1) echo stopped ;; *) echo unknown ;; esac ;;
    prepared) if [[ "$_ow_cur" == "$1" ]]; then echo prepared; else echo gone; fi ;;
    *) echo "$_ow_s" ;;
  esac
}

ow_has_ref() {  # ow_has_ref <repo> <branch>: 0 it exists, 1 it doesn't, 2 git failed
  local _ow_o
  _ow_o=$(git -C "$1" for-each-ref --format='%(refname)' "refs/heads/$2" 2>/dev/null) || return 2
  [[ $'\n'"$_ow_o"$'\n' == *$'\n'"refs/heads/$2"$'\n'* ]]
}
ow_start() {  # ow_start <repo> <ship> <from>: "<ref><tab><what to call it>" of where the new mode starts; 2 couldn't tell
  local _ow_x
  ow_has_ref "$1" "$2"; _ow_x=$?
  (( _ow_x != 0 )) || { printf 'refs/heads/%s\tits ship branch %s\n' "$2" "$2"; return 0; }
  (( _ow_x == 1 )) || return 2
  if [[ -n "$3" ]]; then
    ow_has_ref "$1" "$3"; _ow_x=$?
    (( _ow_x != 0 )) || { printf 'refs/heads/%s\t--from %s\n' "$3" "$3"; return 0; }
    (( _ow_x == 1 )) || return 2
  fi
  _ow_x=$(base_ref "$1" "$MAIN"); [[ -n "$_ow_x" ]] || return 2
  printf '%s\tthe base %s\n' "$_ow_x" "$_ow_x"
}

# ow_recorded <campaign> <repo> <branch> <start>: 0 when a tip that a merged stage of the campaign recorded in this repo
# holds the branch (R6): a stage that was squashed and changed its tasks' lines again leaves nothing git can match. The
# record says only that the base has the work, so the start must be the base or contain its tip. Anything unreadable
# adds nothing.
ow_recorded() {
  local _ow_f=$MAIN/.agent/moab/$1/campaign.json _ow_label=. _ow_bs _ow_tips _ow_sha
  [[ -n "$1" && -f "$_ow_f" ]] || return 1
  kc_multi && _ow_label=$(kc_repo_name "$2" "$MAIN")
  _ow_tips=$(jq -r --arg l "$_ow_label" '.stages[] | select(.merged_at != null and .merged_at != false) | .tips[]
    | select(.repo == $l and (.sha | type == "string" and test("^[0-9a-f]{40,64}$"))) | .sha' <"$_ow_f" 2>/dev/null) || return 1
  [[ -n "$_ow_tips" ]] || return 1
  _ow_bs=$(base_ref "$2" "$MAIN"); [[ -n "$_ow_bs" ]] || return 1
  git -C "$2" merge-base --is-ancestor "$_ow_bs" "$4" 2>/dev/null || return 1
  while IFS= read -r _ow_sha; do
    git -C "$2" merge-base --is-ancestor "refs/heads/$3" "$_ow_sha" 2>/dev/null && return 0
  done <<<"$_ow_tips"
  return 1
}

# ow_unmerged <slug> <status or view JSON> <ship> <from> [<campaign>]: a line for each done task whose branch isn't in the
# start, in each repo that has the branch. 0 none, 1 some, 2 couldn't tell. A branch gone from every repo counts as merged.
ow_unmerged() {
  local _ow_slug=$1 _ow_ship=$3 _ow_from=$4 _ow_camp=${5:-} _ow_tasks _ow_repos _ow_id _ow_br _ow_r _ow_x _ow_s _ow_where _ow_rc=0
  if ! { _ow_tasks=$(jq -r '.tasks[] | select((.eff // .status) == "done" and (.branch // "") != "") | [.id, .branch] | @tsv' <<<"$2" 2>/dev/null) \
    && _ow_repos=$(kc_repos "$MAIN") && [[ -n "$_ow_repos" ]]; }; then
    echo "  $_ow_slug: can't tell whether its done tasks are merged: its tasks or the repos can't all be listed"; return 2
  fi
  while IFS=$'\t' read -r _ow_id _ow_br; do
    [[ -n "$_ow_br" ]] || continue
    while IFS= read -r _ow_r; do
      ow_has_ref "$_ow_r" "$_ow_br"; _ow_x=$?
      (( _ow_x != 1 )) || continue
      _ow_where=""; ! kc_multi || _ow_where=" of $(kc_repo_name "$_ow_r" "$MAIN")"
      if (( _ow_x != 0 )) || ! _ow_s=$(ow_start "$_ow_r" "$_ow_ship" "$_ow_from"); then
        echo "  $_ow_slug $_ow_id: can't tell whether branch $_ow_br is merged$_ow_where: git failed"; _ow_rc=2; continue
      fi
      git_holds "$_ow_r" "${_ow_s%%$'\t'*}" "refs/heads/$_ow_br" && continue
      ow_recorded "$_ow_camp" "$_ow_r" "$_ow_br" "${_ow_s%%$'\t'*}" && continue
      echo "  $_ow_slug $_ow_id: branch $_ow_br is not in ${_ow_s#*$'\t'}$_ow_where"
      (( _ow_rc == 2 )) || _ow_rc=1
    done <<<"$_ow_repos" || return 2
  done <<<"$_ow_tasks" || return 2
  return "$_ow_rc"
}

# A rebase detaches HEAD, and only git's state files still name the branch.
ow_rebasing() {  # ow_rebasing <worktree>: prints the ref of the branch it is rebasing, if any; 2 couldn't tell
  local _ow_g _ow_f _ow_n=""
  _ow_g=$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null) || return 2
  for _ow_f in "$_ow_g/rebase-merge/head-name" "$_ow_g/rebase-apply/head-name"; do
    [[ -e "$_ow_f" ]] || continue
    _ow_n=$(cat "$_ow_f" 2>/dev/null) || return 2
  done
  [[ "$_ow_n" != refs/heads/* ]] || printf '%s\n' "$_ow_n"
}
ow_dirty() {  # ow_dirty <worktree>: 0 it has changes, 1 it is clean, 2 git failed
  local _ow_o
  # The check must write nothing, and a user's status.showUntrackedFiles=no would hide new files.
  _ow_o=$(git --no-optional-locks -C "$1" status --porcelain --untracked-files=normal 2>/dev/null) || return 2
  [[ -n "$_ow_o" ]]
}
# A detached HEAD that no rebase explains is the task's only when it sits on the recorded branch's unmerged line. With
# changes in it, nothing says whose they are.
ow_detached_work() {  # ow_detached_work <repo> <worktree> <start> <recorded branch>: as ow_wt_work
  local _ow_x _ow_base _ow_h _ow_b="refs/heads/$4"
  ow_dirty "$2"; _ow_x=$?
  case "$_ow_x" in 0) return 3 ;; 2) return 2 ;; esac
  ow_has_ref "$1" "$4"; _ow_x=$?
  (( _ow_x == 0 )) || return "$_ow_x"
  _ow_base=$(base_ref "$1" "$MAIN"); [[ -n "$_ow_base" ]] || return 2
  _ow_h=$(git -C "$2" rev-parse --verify -q HEAD 2>/dev/null) || return 2
  git_holds "$1" "$3" "$_ow_b" && return 1
  git_holds "$1" "$_ow_base" "$_ow_b" && return 1
  git_holds "$1" "$3" "$_ow_h" && return 1
  git_holds "$1" "$_ow_base" "$_ow_h" && return 1
  git -C "$1" merge-base --is-ancestor "$_ow_b" "$_ow_h" 2>/dev/null; _ow_x=$?
  (( _ow_x != 0 )) || return 0
  (( _ow_x == 1 )) || return 2
  git -C "$1" merge-base --is-ancestor "$_ow_h" "$_ow_b" 2>/dev/null; _ow_x=$?
  (( _ow_x <= 1 )) || return 2
  return "$_ow_x"
}

# ow_wt_work <repo> <worktree> <start> <task> <recorded branch or ""> <task started, epoch> <1 once done or reset>: 0 the
# worktree holds work for the task that isn't in <start>, 1 it doesn't, 2 couldn't tell, 3 a detached HEAD with changes it
# can't place.
ow_wt_work() {
  local _ow_b _ow_x _ow_o _ow_base _ow_t _ow_s _ow_tip _ow_rev
  local -a _ow_revs=(HEAD)
  if [[ -n "$5" ]]; then
    _ow_b=$(git -C "$2" symbolic-ref -q HEAD 2>/dev/null); _ow_x=$?
    (( _ow_x <= 1 )) || return 2
    if (( _ow_x == 1 )); then
      _ow_b=$(ow_rebasing "$2") || return 2
      if [[ -z "$_ow_b" ]]; then
        ow_detached_work "$1" "$2" "$3" "$5"; _ow_x=$?
        # "No" speaks for the recorded branch only; after a done or a reset the commits may be for another one (D-8 A).
        (( _ow_x == 1 )) && [[ "$7" == 1 ]] || return "$_ow_x"
      fi
    fi
    if [[ "$_ow_b" == "refs/heads/$5" ]]; then
      ow_dirty "$2"
      case $? in 0) return 0 ;; 2) return 2 ;; esac
      git_holds "$1" "$3" "refs/heads/$5" || return 0
      (( _ow_x == 1 )) || return 1
      # A rebase stopped on a clean tree may hold commits that the branch doesn't have yet.
      _ow_base=$(base_ref "$1" "$MAIN"); [[ -n "$_ow_base" ]] || return 2
      _ow_tip=$(git -C "$2" rev-parse --verify -q HEAD 2>/dev/null) || return 2
      git_holds "$1" "$3" "$_ow_tip" && return 1
      git_holds "$1" "$_ow_base" "$_ow_tip" && return 1
      return 0
    fi
    # `reset` and `start` keep the recorded branch, so after a done or a reset the work may be on another one (D-8 A).
    [[ "$7" == 1 ]] || return 1
  fi
  _ow_base=$(base_ref "$1" "$MAIN"); [[ -n "$_ow_base" ]] || return 2
  _ow_b=$(ow_rebasing "$2") || return 2
  # Mid-rebase, the commits not yet replayed are only on the branch.
  [[ -z "$_ow_b" ]] || _ow_revs+=("$_ow_b")
  for _ow_rev in "${_ow_revs[@]}"; do
    _ow_o=$(git -C "$2" log --no-show-signature --format='%ct %s' "$_ow_rev" --not "$3" "$_ow_base" 2>/dev/null) || return 2
    while read -r _ow_t _ow_s; do
      # Old worktrees hold other specs' commits for the same task ids: only one made since this task started counts.
      [[ -n "$_ow_t" ]] && (( _ow_t >= $6 )) || continue
      [[ "${_ow_s%%(*}" =~ ^[a-z]+$ ]] || continue
      _ow_s=${_ow_s#*(}
      [[ "$_ow_s" == "$4):"* || "$_ow_s" == "$4)!:"* ]] || continue
      _ow_tip=$(git -C "$2" rev-parse --verify -q "$_ow_rev" 2>/dev/null) || return 2
      git_holds "$1" "$3" "$_ow_tip" && break
      git_holds "$1" "$_ow_base" "$_ow_tip" && break
      return 0
    done <<<"$_ow_o" || return 2
  done
  return 1
}

# A second init by the same mode moves the record to a new run without stopping the old one, so the record alone can't
# say that nothing is working on the spec.
ow_other_runs() {  # ow_other_runs <slug> <recorded run or "">: a line per run that may still be working on it; 0 none, 2 some
  local _ow_h="$MAIN/.agent/hawthorne" _ow_p _ow_n _ow_s _ow_up="" _ow_stop _ow_rc=0
  local -a _ow_files=()
  [[ -d "$_ow_h" ]] || return 0
  while IFS= read -r -d '' _ow_p; do _ow_files+=("$_ow_p"); done < <(
    find "$_ow_h/" -mindepth 1 -maxdepth 1 -name 'run-*.json' -print0 2>/dev/null; printf 'end %s\0' "$?")
  _ow_n=${#_ow_files[@]}
  if (( _ow_n == 0 )) || [[ "${_ow_files[_ow_n - 1]}" != "end 0" ]]; then
    echo "$1: can't tell whether another run is working on it: the run files under $_ow_h can't be listed"; return 2
  fi
  unset '_ow_files[_ow_n - 1]'
  for _ow_p in "${_ow_files[@]}"; do
    _ow_n=${_ow_p##*/run-}; _ow_n=${_ow_n%.json}
    [[ "$_ow_n" != "$2" ]] || continue
    _ow_s=$(jq -rs --arg s "$1" 'if length == 1 and (.[0] | type) == "object" and (.[0] | has("finished_at"))
        and ((.[0].specs // []) | type) == "array" then .[0]
      | if .finished_at == null and (.segment_started != null or (.used_seconds // 0) > 0 or (.restarts // 0) > 0)
          and any(.specs[]?; type == "object" and .slug == $s)
        then (.campaign | if type == "object" and (.name | type) == "string" and (.name | test("^[A-Za-z0-9._-]+$"))
          then "moab stop " + .name else "hawthorne stop" end)
        else "" end
      else error("not a run") end' "$_ow_p" 2>/dev/null) || _ow_s="?"
    [[ -n "$_ow_s" ]] || continue
    # Asked only for a run that matters: with no supervisor, an old unfinished or damaged file blocks nothing.
    if [[ -z "$_ow_up" ]]; then ow_alive; _ow_up=$?; fi
    (( _ow_up != 1 )) || continue
    _ow_n=${_ow_n//[[:cntrl:]]/?}; _ow_rc=2
    if [[ "$_ow_s" == "?" ]]; then
      _ow_stop="Stop it (hawthorne stop), or repair or remove run-$_ow_n.json under $_ow_h"
      echo "$1: can't tell whether run $_ow_n is working on it: its run file can't be read, and a supervisor may be going. $_ow_stop"
    else
      echo "$1: can't tell whether run $_ow_n is still working on it: it began, isn't finished, and a supervisor may be going. Stop it first: $_ow_s"
    fi
  done
  return "$_ow_rc"
}

# ow_check <slug> <status file> <new mode> <ship> <from> [<campaign>]: a line per reason, and a "note: " line per task in
# progress with no work to lose. 0 clear, 1 conflict, 2 couldn't tell. Writes nothing.
ow_check() {
  local _ow_slug=$1 _ow_f=$2 _ow_new=$3 _ow_ship=$4 _ow_from=$5 _ow_camp=${6:-} _ow_rc=0
  local _ow_json _ow_rec _ow_mode _ow_run _ow_rcamp _ow_stage _ow_repos _ow_lines _ow_line _ow_tasks _ow_id _ow_br _ow_at
  local _ow_r _ow_s _ow_x _ow_i _ow_n _ow_hit _ow_p _ow_past
  local -a _ow_wt=()
  # Slurped, because jq succeeds on an empty file, which would read as "no record".
  if ! { _ow_json=$(cat "$_ow_f" 2>/dev/null) && _ow_rec=$(jq -rs 'def clean: tostring | gsub("[\u0000-\u001f\u007f]"; "?");
      if length == 1 and (.[0] | type) == "object" and (.[0].tasks | type) == "array" then .[0].owner else error("status") end
      | if . == null then ""
        elif type == "object" and (.mode | IN("attended", "hawthorne", "moab")) and (.branch | type) == "string"
          and (.mode == "attended" or (.run | type == "string" and test("^[A-Za-z0-9._-]+$")))
        then [.mode, .run // "", .campaign // "", .stage // ""] | map(clean) | join("\u001f")
        else error("owner") end' <<<"$_ow_json" 2>/dev/null); }; then
    echo "$_ow_slug: can't tell which mode has it: the status file or its owner record can't be read. Repair $_ow_f"; return 2
  fi
  IFS=$'\x1f' read -r _ow_mode _ow_run _ow_rcamp _ow_stage <<<"$_ow_rec"
  [[ -n "$_ow_mode" && "$_ow_mode" != "$_ow_new" ]] || return 0

  if [[ "$_ow_mode" != attended ]]; then
    case "$(ow_run_state "$_ow_run")" in
      live) _ow_rc=1
        if [[ "$_ow_mode" == moab ]]; then echo "$_ow_slug: run $_ow_run ($_ow_rcamp/$_ow_stage) is working on it. Stop it first: moab stop $_ow_rcamp"
        else echo "$_ow_slug: run $_ow_run is working on it. Stop it first: hawthorne stop"; fi ;;
      prepared|stopped|finished|gone) ;;
      *) _ow_rc=2
        echo "$_ow_slug: can't tell whether run $_ow_run is live: its files under $MAIN/.agent/hawthorne can't be read, or a supervisor is going under another run. Stop that one (hawthorne stop), or repair or remove run-$_ow_run.json there" ;;
    esac
  fi

  ow_other_runs "$_ow_slug" "$_ow_run" || _ow_rc=2

  _ow_repos=$(kc_repos "$MAIN") && [[ -n "$_ow_repos" ]] || { echo "$_ow_slug: can't tell what its tasks hold: the repos can't all be listed"; return 2; }
  _ow_lines=$(ow_unmerged "$_ow_slug" "$_ow_json" "$_ow_ship" "$_ow_from" "$_ow_camp"); _ow_x=$?
  (( _ow_x <= _ow_rc )) || _ow_rc=$_ow_x
  while IFS= read -r _ow_line; do
    [[ -n "$_ow_line" ]] || continue
    _ow_line=${_ow_line#  }
    if [[ "$_ow_line" == *" is not in "* ]]; then
      _ow_br=${_ow_line#*: branch }
      _ow_line+=". Merge it there first: git merge ${_ow_br%% is not in *}"
    fi
    echo "$_ow_line"
  done <<<"$_ow_lines" || return 2

  # `started` moves when a task is started again, so the history's earliest start bounds its commits.
  _ow_tasks=$(jq -r '(.history // []) as $h | .tasks[] | select(.status == "in_progress") | .id as $i
    | [.id, .branch // "", ([.started // "1970-01-01T00:00:00Z", ($h[] | select(.what == "task" and .id == $i and .action == "start") | .at)]
      | map(fromdateiso8601) | min | tostring),
      (if any($h[]; .what == "task" and .id == $i and (.action == "done" or .action == "reset")) then "1" else "0" end)]
    | if any(.[]; test("[\u0000-\u001f]")) then error("control character") else join("\u001f") end' <<<"$_ow_json" 2>/dev/null) \
    || { echo "$_ow_slug: can't tell what is in progress: its tasks can't be read"; return 2; }
  while IFS=$'\x1f' read -r _ow_id _ow_br _ow_at _ow_past; do
    [[ -n "$_ow_id" ]] || continue
    _ow_hit=0
    while IFS= read -r _ow_r; do
      _ow_wt=()
      while IFS= read -r -d '' _ow_p; do _ow_wt+=("$_ow_p"); done < <(kc_worktrees "$_ow_r")
      _ow_n=${#_ow_wt[@]}
      if (( _ow_n < 2 )) || [[ "${_ow_wt[_ow_n - 2]}" != end || "${_ow_wt[_ow_n - 1]}" != 0 ]]; then
        echo "$_ow_slug $_ow_id: can't tell whether a worktree holds work for it: git worktree list failed in $_ow_r"; _ow_rc=2; _ow_hit=1; continue
      fi
      # From 2: git lists the main checkout first, and only linked worktrees count.
      for (( _ow_i = 2; _ow_i < _ow_n - 2; _ow_i += 2 )); do
        [[ "${_ow_wt[_ow_i]}" == dir ]] || continue
        _ow_p=${_ow_wt[_ow_i + 1]}
        if _ow_s=$(ow_start "$_ow_r" "$_ow_ship" "$_ow_from"); then
          ow_wt_work "$_ow_r" "$_ow_p" "${_ow_s%%$'\t'*}" "$_ow_id" "$_ow_br" "$_ow_at" "$_ow_past"; _ow_x=$?
        else _ow_x=2; fi
        case "$_ow_x" in
          1) ;;
          0) _ow_hit=1; (( _ow_rc == 2 )) || _ow_rc=1
            echo "$_ow_slug $_ow_id: in progress, and the worktree $_ow_p holds work for it. Merge that work (git merge), or give it up: kit-status set $_ow_slug task $_ow_id reset" ;;
          3) _ow_hit=1; _ow_rc=2
            echo "$_ow_slug $_ow_id: can't tell whether the worktree $_ow_p holds work for it: its HEAD is detached and it has changes. Switch it to a branch, or commit or remove the changes" ;;
          *) _ow_hit=1; _ow_rc=2; echo "$_ow_slug $_ow_id: can't tell whether the worktree $_ow_p holds work for it: git failed" ;;
        esac
      done
    done <<<"$_ow_repos" || return 2
    (( _ow_hit )) || echo "note: $_ow_slug $_ow_id was in progress, with no work for it in a worktree"
  done <<<"$_ow_tasks" || return 2
  return "$_ow_rc"
}
