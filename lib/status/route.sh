# shellcheck shell=bash
# shellcheck disable=SC2154,SC2016  # MAIN, SPECS_DIR, PREFIX, ... come from store.sh; single quotes hold jq
# kit-status route: the next step of a spec for a mode (core-0-10-0-modes). Read-only. What couldn't be read is never
# taken for "no run": it ends in exit 2 or in `refused`.

# owner_step's words for a run (view.jq), so route and the other screens can't differ.
_rt_owner_step() {  # <slug> <mode> <run> <campaign> <stage> <run state> <the agent's step>
  jq -rn -L "$SLIB" --arg slug "$1" --arg m "$2" --arg r "$3" --arg c "$4" --arg g "$5" --arg st "$6" --arg a "$7" \
    'include "view"; {owner: "agent", action: $a}
     | owner_step({slug: $slug, owner: {mode: $m, run: $r, campaign: (if $c == "" then null else $c end),
         stage: (if $g == "" then null else $g end)}}; $st) | .action'
}

# Empty when the run file doesn't list the spec, or can't be read: the caller learns of the latter from lib/owner.sh.
_rt_covers() {  # <run id> <slug> → "<mode><US><campaign><US><stage>"
  jq -r --arg s "$2" 'select(type == "object" and any(.specs[]?; type == "object" and .slug == $s))
    | (.campaign | if type == "object" then ["moab", .name, .stage] else ["hawthorne", "", ""] end)
    | map(. // "" | tostring | gsub("[[:cntrl:]]"; "?")) | join("\u001f")' "$MAIN/.agent/hawthorne/run-$1.json" 2>/dev/null || true
}

_rt_emit() {  # <name> <mode> <step> <action> [<reason lines> [<note lines>]]
  jq -cn --arg name "$1" --arg mode "$2" --arg step "$3" --arg action "$4" --arg reasons "${5:-}" --arg notes "${6:-}" \
    'def clean: gsub("[[:cntrl:]]"; " ");
     def lines: split("\n") | map(select(. != "") | clean);
     {name: $name, mode: $mode, step: $step, action: ($action | clean), reasons: ($reasons | lines), notes: ($notes | lines)}' \
    || die "couldn't format the step for '$1'"
}

_rt_spec() {  # <attended|hawthorne> <slug> → one JSON object
  local mode=$1 slug=$2 f dir="$MAIN/$SPECS_DIR/$2" tracked=true phase="" rec="" rmode="" rrun="" rcamp="" rstage="" rstate=""
  local other=false blind="" out cur="" info cmode ccamp cstage state v owner="" action="" step="" notes="" reasons="" rc id
  f=$(status_file "$slug")

  if [[ ! -e "$f" && ! -L "$f" ]]; then
    tracked=false
    if [[ ! -d "$dir" ]]; then
      out=""
      # Not spec_exists_anywhere: its `cat-file -e` can't tell a missing file from a git that failed.
      if main_is_repo; then
        ow_has_ref "$MAIN" "$PREFIX$slug"; rc=$?
        (( rc <= 1 )) || die "git failed in $MAIN"
        if (( rc == 0 )); then
          out=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$PREFIX$slug" -- "$SPECS_DIR/$slug" 2>/dev/null) || die "git failed in $MAIN"
        fi
      fi
      [[ -n "$out" ]] || { _rt_emit "$slug" "$mode" new "write the spec: /$(ka_get SKILL_SPEC) $slug"; return; }
    elif [[ -f "$dir/campaign.md" && ! -f "$dir/requirements.md" && ! -f "$dir/bugfix.md" ]]; then
      _rt_emit "$slug" "$mode" new "write the spec: /$(ka_get SKILL_SPEC) $slug" "" \
        "$slug is a campaign (it has a campaign.md), not a spec"
      return
    fi
  else
    phase=$(jq -rs 'if length == 1 and (.[0] | type) == "object" and .[0].schema == 1 and (.[0].phase | type) == "string"
      and (.[0].tasks | type) == "array" then .[0].phase else error("status") end' "$f" 2>/dev/null) \
      || die "can't read $f: it is damaged or from a newer kit"
    is_phase "$phase" || die "unknown phase '$phase' in $f"
    rec=$(jq -r '.owner | if . == null then ""
      elif type == "object" and (.mode | IN("attended", "hawthorne", "moab"))
      then [.mode, .run // "", .campaign // "", .stage // ""] | map(tostring | gsub("[[:cntrl:]]"; "?")) | join("\u001f")
      else "?" end' "$f" 2>/dev/null) || die "can't read $f"
    IFS=$'\x1f' read -r rmode rrun rcamp rstage <<<"$rec"
    [[ -z "$rmode" || "$rmode" == "$mode" ]] || other=true
    [[ "$rmode" == hawthorne || "$rmode" == moab ]] && [[ "$rrun" =~ ^[A-Za-z0-9._-]+$ ]] || rrun=""
  fi

  if [[ -n "$rrun" ]]; then
    rstate=$(ow_run_state "$rrun")
    if [[ "$rstate" == live ]]; then
      action=$(_rt_owner_step "$slug" "$rmode" "$rrun" "$rcamp" "$rstage" live "") || die "couldn't name run $rrun"
      _rt_emit "$slug" "$mode" working "$action"; return
    fi
    [[ "$rstate" != unknown ]] || blind="$slug: can't tell whether run $rrun is live: its files under $MAIN/.agent/hawthorne can't be read, or a supervisor is going under another run"
  fi
  # A run can be resumed after another mode took the spec, and only the run in `current` can be live.
  if [[ -e "$MAIN/.agent/hawthorne/current" ]]; then
    cur=$(cat "$MAIN/.agent/hawthorne/current" 2>/dev/null) \
      || { cur=""; blind+="${blind:+$'\n'}$slug: can't tell which run is current: $MAIN/.agent/hawthorne/current can't be read"; }
    [[ "$cur" =~ ^[A-Za-z0-9._-]+$ ]] || cur=""
  fi
  if [[ -n "$cur" && "$cur" != "$rrun" ]]; then
    info=$(_rt_covers "$cur" "$slug")
    if [[ -n "$info" && $(ow_run_state "$cur") == live ]]; then
      IFS=$'\x1f' read -r cmode ccamp cstage <<<"$info"
      action=$(_rt_owner_step "$slug" "$cmode" "$cur" "$ccamp" "$cstage" live "") || die "couldn't name run $cur"
      _rt_emit "$slug" "$mode" working "$action"; return
    fi
  fi
  out=$(ow_other_runs "$slug" "$rrun") || blind+="${blind:+$'\n'}${out:-$slug: can\'t tell whether another run is working on it}"
  # With another mode's record, the take-over check below says `refused` for the same state.
  [[ -z "$blind" || $other == true ]] || die "$blind"

  if [[ $tracked == false ]]; then
    _rt_emit "$slug" "$mode" spec "kit-status init $slug && kit-status sync $slug"; return
  fi

  # B-328: the take-over check lets a run that isn't live through, so say that it still covers the spec.
  for id in "$rrun" "$cur"; do
    [[ -n "$id" ]] || continue
    info=$(_rt_covers "$id" "$slug")
    [[ -n "$info" ]] || continue
    IFS=$'\x1f' read -r cmode ccamp cstage <<<"$info"
    [[ "$cmode" != "$mode" ]] || continue
    state=$(ow_run_state "$id")
    [[ "$state" == prepared || "$state" == stopped ]] || continue
    notes="run $id${ccamp:+ (campaign $ccamp, stage $cstage)} is $state and still covers it"
    break
  done

  if [[ "$phase" == closed && -z "$blind" ]]; then
    step='done' action=nothing
  else
    v=$(view_json "$slug" base) || exit 2
    owner=$(jq -r '.next.owner' <<<"$v") || die "couldn't read the view of '$slug'"
    action=$(jq -r '.next.action | gsub("[[:cntrl:]]"; " ")' <<<"$v") || die "couldn't read the view of '$slug'"
    if [[ "$owner" == you ]]; then step=yours
    elif [[ "$phase" == drafting ]]; then step=spec
    fi
  fi

  if [[ -z "$step" ]]; then
    # The ship and start branches that `set ... start` and `hawthorne init` use when none is given.
    out=$(ow_check "$slug" "$f" "$mode" "$PREFIX$slug" ""); rc=$?
    while IFS= read -r v; do
      if [[ "$v" == "note: "* ]]; then notes+="${notes:+$'\n'}${v#note: }"
      else reasons+="${reasons:+$'\n'}$v"; fi
    done <<<"$out" || die "couldn't read the take-over check of '$slug'"
    if (( rc != 0 )); then
      step=refused action="another mode has it, or its record can't be read"
    else
      [[ -z "$blind" ]] || die "$blind"
      reasons=""
      if [[ "$rmode" == "$mode" && ( "$rstate" == prepared || "$rstate" == stopped ) ]]; then
        step=start; [[ "$rstate" == prepared ]] || step=resume
        action=$(_rt_owner_step "$slug" "$rmode" "$rrun" "$rcamp" "$rstage" "$rstate" "$action") || die "couldn't name run $rrun"
      elif [[ "$mode" == hawthorne ]]; then step=prep action="/hawthorne prep $slug"
      elif [[ "$phase" == approved ]]; then step=plan
      else step=work
      fi
    fi
  fi
  _rt_emit "$slug" "$mode" "$step" "$action" "$reasons" "$notes"
}

cmd_route() {
  local use="usage: kit-status route attended|hawthorne <slug>... [--json]" json=false mode="" a all="" out
  local -a names=()
  for a in "$@"; do
    case "$a" in
      --json) json=true ;;
      -*) die "unknown flag: $a ($use)" ;;
      *) if [[ -z "$mode" ]]; then mode=$a; else names+=("$a"); fi ;;
    esac
  done
  case "$mode" in
    attended) (( ${#names[@]} == 1 )) || die "$use (attended takes one slug)" ;;
    hawthorne) (( ${#names[@]} >= 1 )) || die "$use" ;;
    *) die "$use" ;;
  esac
  for a in "${names[@]}"; do
    check_slug "$a"; [[ "$a" != repo ]] || die "'repo' is reserved for the cross-cutting decision log"
  done
  if main_is_repo; then git -C "$MAIN" for-each-ref --count=1 >/dev/null 2>&1 || die "git failed in $MAIN"; fi
  # Nothing is printed until every name has its step.
  for a in "${names[@]}"; do
    out=$(_rt_spec "$mode" "$a") || exit 2
    all+=$out$'\n'
  done
  if [[ $json == true ]]; then jq -s . <<<"$all" || die "couldn't print the steps"
  else
    jq -r '"\(.name): \(.step): \(.action)", ((.reasons[], (.notes[] | "note: " + .)) | "  " + .)' <<<"$all" \
      || die "couldn't print the steps"
  fi
}
