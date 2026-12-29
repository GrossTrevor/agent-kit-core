# shellcheck shell=bash
# shellcheck disable=SC2154,SC2016  # MAIN, SPECS_DIR, PREFIX, ... come from store.sh; single quotes hold jq
# kit-status route: the next step of a spec or a campaign for a mode (core-0-10-0-modes). Read-only. What couldn't be read is never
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

# Walked from the top: below a directory that can't be searched, or a link that leads nowhere, `-e` and `-d` answer "not there".
_rt_searchable() {  # <path, under MAIN unless absolute>: exit 2 when what is there can't be told
  local d=$MAIN part
  local -a parts
  [[ "$1" != /* ]] || d=""
  IFS=/ read -ra parts <<<"$1" || die "couldn't walk $1"
  for part in "${parts[@]}"; do
    d+=/$part
    [[ ! -d "$d" || -x "$d" ]] || die "can't read $d"
    [[ ! -L "$d" || -e "$d" ]] || die "can't read $d: a link that doesn't resolve"
  done
}

_rt_readable() {  # <path, under MAIN unless absolute>: exit 2 when something is, or may be, there and can't be read
  local p=$1
  [[ "$p" == /* ]] || p=$MAIN/$p
  _rt_searchable "$1"
  # -f first: reading a fifo would hang.
  [[ ! -e "$p" ]] || { [[ -f "$p" ]] && cat "$p" >/dev/null 2>&1; } || die "can't read $p"
}

# Leaves in the caller's _rt_left the files <ref> doesn't have; exit 2 when git can't say or can't read one.
_rt_on_ref() {  # <ref> <dir> <file>...
  local ref=$1 dir=$2 out file
  shift 2
  local -a paths=()
  for file in "$@"; do paths+=("$dir/$file"); done
  out=$(git -C "$MAIN" ls-tree --name-only "$ref" -- "${paths[@]}" 2>/dev/null) || die "git failed in $MAIN"
  # git may print the directory in another form than SPECS_DIR has, and quoted, so only the name is matched.
  out=$'\n'${out//\"/}$'\n'
  _rt_left=()
  for file in "$@"; do
    if [[ "$out" == */"$file"$'\n'* ]]; then
      git -C "$MAIN" cat-file blob "$ref:$dir/$file" >/dev/null 2>&1 || die "can't read $dir/$file at ${ref#refs/heads/}"
    else _rt_left+=("$file"); fi
  done
}

# The view reads a file it can't open as absent, which would change the step. Looks where spec_cat looks.
_rt_inputs() {  # <slug>: exit 2 when the live copy of a spec file is there and can't be read
  local dir="$SPECS_DIR/$1" old b="" base rc file
  local -a _rt_left=() files=(requirements.md bugfix.md design.md tasks.md plan.md decisions.md) away=()
  if main_is_repo; then
    # Not owner_branch's status 2: that is also a record it can't read, which stays the take-over check's `refused`.
    b=$(jq -r '.owner | objects | .branch | strings' "$(status_file "$1")" 2>/dev/null) || die "can't read the status of '$1'"
    if [[ -n "$b" ]]; then
      ow_has_ref "$MAIN" "$b"; rc=$?
      (( rc <= 1 )) || die "git failed in $MAIN"
    fi
    old=$(dec_older "$1" 2>/dev/null); rc=$?
    (( rc <= 1 )) || die "git failed in $MAIN"
    if (( rc == 0 )); then
      _rt_on_ref "refs/heads/$old" "$dir" decisions.md
      (( ${#_rt_left[@]} == 0 )) || die "can't read $dir/decisions.md at $old"
      unset 'files[-1]'
    fi
    b=$(spec_branch "$1")
    ship_elsewhere "$1"; rc=$?
    (( rc <= 1 )) || die "git failed in $MAIN"
    if (( rc == 0 )); then
      _rt_on_ref "refs/heads/$b" "$dir" "${files[@]}"
      files=("${_rt_left[@]}")
    fi
  fi
  for file in "${files[@]}"; do
    if [[ -e "$MAIN/$dir/$file" || -L "$MAIN/$dir/$file" ]]; then _rt_readable "$dir/$file"
    else away+=("$file"); fi
  done
  main_is_repo && (( ${#away[@]} )) || return 0
  ow_has_ref "$MAIN" "$b"; rc=$?
  (( rc <= 1 )) || die "git failed in $MAIN"
  if (( rc == 0 )); then
    _rt_on_ref "refs/heads/$b" "$dir" "${away[@]}"
    away=("${_rt_left[@]}")
  fi
  base=$(base_ref "$MAIN")
  [[ -z "$base" ]] || (( ${#away[@]} == 0 )) || _rt_on_ref "$base" "$dir" "${away[@]}"
}

# Every candidate is looked at: review_path and evidence_path pass over one they can't see.
_rt_outputs() {  # <slug>: exit 2 when the review or the evidence is there and can't be read
  local f key list p
  f=$(status_file "$1")
  for key in review evidence; do
    p=$(jq -r --arg k "$key" '.links[$k] // empty' "$f" 2>/dev/null) || die "can't read $f"
    if [[ -n "$p" ]]; then _rt_readable "$p"; continue; fi
    list=$(ka_get "${key^^}_PATHS") || die "couldn't read ${key^^}_PATHS"
    while IFS= read -r p; do
      [[ -z "$p" ]] || _rt_readable "$(path_of "$p" "$1")"
    done <<<"$list" || die "couldn't walk ${key^^}_PATHS"
  done
}

_rt_spec() {  # <attended|hawthorne> <slug> → one JSON object
  local mode=$1 slug=$2 f dir="$MAIN/$SPECS_DIR/$2" tracked=true phase="" rec="" rmode="" rrun="" rcamp="" rstage="" rstate=""
  local other=false blind="" out camp cur="" info cmode ccamp cstage state v owner="" action="" step="" notes="" reasons="" rc id
  f=$(status_file "$slug")
  _rt_searchable .agent/status
  _rt_searchable "$SPECS_DIR/$slug"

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
          # Only whether each answer is empty: git may print a path in another form than SPECS_DIR has.
          camp=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$PREFIX$slug" -- "$SPECS_DIR/$slug/campaign.md" 2>/dev/null) || die "git failed in $MAIN"
          v=$(git -C "$MAIN" ls-tree --name-only "refs/heads/$PREFIX$slug" -- \
            "$SPECS_DIR/$slug/requirements.md" "$SPECS_DIR/$slug/bugfix.md" 2>/dev/null) || die "git failed in $MAIN"
          if [[ -n "$camp" && -z "$v" ]]; then
            _rt_emit "$slug" "$mode" new "write the spec: /$(ka_get SKILL_SPEC) $slug" "" \
              "$slug is a campaign (it has a campaign.md), not a spec"
            return
          fi
        fi
      fi
      [[ -n "$out" ]] || { _rt_emit "$slug" "$mode" new "write the spec: /$(ka_get SKILL_SPEC) $slug"; return; }
    elif [[ -f "$dir/campaign.md" && ! -f "$dir/requirements.md" && ! -f "$dir/bugfix.md" ]]; then
      _rt_emit "$slug" "$mode" new "write the spec: /$(ka_get SKILL_SPEC) $slug" "" \
        "$slug is a campaign (it has a campaign.md), not a spec"
      return
    fi
  else
    # Whitespace becomes "_" because is_phase matches a substring of the list, so two neighbouring words would pass.
    # Control characters too: bash drops a NUL, which would leave a phase that passes.
    phase=$(jq -rs 'if length == 1 and (.[0] | type) == "object" and .[0].schema == 1 and (.[0].phase | type) == "string"
      and (.[0].tasks | type) == "array" then .[0].phase | gsub("[\\s[:cntrl:]]"; "_") else error("status") end' "$f" 2>/dev/null) \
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
    _rt_inputs "$slug"
    _rt_outputs "$slug"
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

# A run file cut to what the view reads. Damaged is never "still running".
_rt_stage_run() {  # <stage> <run file> → {id, over, stop_reason, ...}
  jq -ces --arg id "$1" 'if length == 1 and (.[0] | type) == "object" and .[0].schema == 1 and (.[0].tasks | type) == "array"
    then .[0] | {id: $id, over: ((.finished_at // "") != ""), stop_reason, total: (.tasks | length),
      done: ([.tasks[] | select(.status == "done")] | length), parked: ([.tasks[] | select(.status == "parked")] | length),
      spent_usd: (.spent_usd // 0)}
    else error("run") end' "$2" 2>/dev/null
}

_rt_campaign() {  # <name> → one JSON object
  local name=$1 md="$MAIN/$SPECS_DIR/$1/campaign.md" st="$MAIN/.agent/moab/$1/campaign.json"
  local state rows id status run f r runs="" sha="" now approved out="" step action refs ref
  _rt_searchable ".agent/moab/$name"
  _rt_searchable ".agent/moab/archive/$name"
  _rt_searchable "$SPECS_DIR/$name"

  if [[ ! -e "$st" && ! -L "$st" ]]; then
    if [[ -e "$MAIN/.agent/moab/archive/$name/campaign.json" ]]; then _rt_emit "$name" moab 'done' nothing; return; fi
    if [[ -f "$md" ]]; then _rt_emit "$name" moab plan "/moab plan $name"; return; fi
    if main_is_repo; then
      refs=$(git -C "$MAIN" for-each-ref --format='%(refname)' refs/heads 2>/dev/null) || die "git failed in $MAIN"
      while IFS= read -r ref; do
        [[ -n "$ref" ]] || continue
        out=$(git -C "$MAIN" ls-tree --name-only "$ref" -- "$SPECS_DIR/$name/campaign.md" 2>/dev/null) || die "git failed in $MAIN"
        [[ -z "$out" ]] || { _rt_emit "$name" moab plan "/moab plan $name" "" "its campaign.md is only on branch ${ref#refs/heads/}"; return; }
      done <<<"$refs" || die "couldn't read the branches of $MAIN"
    fi
    [[ ! -e "$(status_file "$name")" && ! -d "$MAIN/$SPECS_DIR/$name" ]] || out="$name is a spec: a campaign needs its own name"
    _rt_emit "$name" moab new "/moab plan $name" "" "$out"; return
  fi

  state=$(jq -cs 'if length == 1 and (.[0] | type) == "object" and .[0].schema == 1 and (.[0].stages | type) == "array"
    and all(.[0].stages[]; type == "object" and (.id | type) == "string" and (.status | type) == "string")
    then .[0] else error("state") end' "$st" 2>/dev/null) || die "can't read $st: it is damaged or from a newer kit"
  rows=$(jq -r '.stages[] | select(.status == "running" or .status == "prepped")
    | [.id, .status, (.run // "" | tostring)] | join("\u001f")' <<<"$state") || die "couldn't read $st"
  while IFS=$'\x1f' read -r id status run; do
    [[ -n "$run" ]] || continue
    [[ "$run" =~ ^[A-Za-z0-9._-]+$ ]] || die "can't read $st: stage $id has a run id that isn't one"
    f="$MAIN/.agent/hawthorne/run-$run.json"
    [[ -e "$f" || -L "$f" ]] || continue
    r=$(_rt_stage_run "$id" "$f") || die "can't read $f: it is damaged"
    [[ "$status" != running ]] || runs+=$r$'\n'
  done <<<"$rows" || die "couldn't read the stages of '$name'"

  # As campaign_view has it: a campaign.md that is gone or unreadable counts as edited.
  [[ ! -f "$md" ]] || sha=$(sha256sum "$md" 2>/dev/null | cut -d' ' -f1) || sha=""
  now=$(campaign_now) || exit 2
  # Its exit status is that of the last run it looked at, approved or not; bad output fails --argjson below.
  approved=$(kc_approved_runs "$MAIN" "$st")
  # `moab status` records an ended run before it looks (mb_sync). Nothing may be written here, so only in memory.
  out=$(printf '%s\n' "$state" "$runs" | jq -rn -L "$CORE_HOME/lib/moab" --arg name "$name" --argjson now "$now" \
    --arg sha "$sha" --argjson approved "$approved" 'include "view";
    input as $s0
    | (reduce (inputs | select(.over)) as $r ($s0;
        (.stages[] | select(.id == $r.id and .status == "running")) |= (
          .status = (if $r.stop_reason == "stopped" then "stopped" else "finished" end)
          | .finished_at = (if $r.stop_reason == "stopped" then null else $now end)
          | .outcome = ($r | {stop_reason, total, done, parked, spent_usd}))
        | if .status == "running" and all(.stages[]; .status != "running") then .status = "approved" else . end)) as $s
    | ($s | view) as $v
    | def waits($start): first($v.waiting[] | select(startswith($start))) // null;
      def of($status; $words): first($s.stages[] | select(.status == $status) | waits("\(.id) \($words)") // empty) // null;
    (waits("approve campaign.md from your own shell: ") // waits("campaign.md changed since you approved it: ")
      // waits("the campaign is paused: ")) as $first
    | if $v.running then
        ["working", "stage \($v.running) is running (run \(first($s.stages[] | select(.id == $v.running)).run)): moab status \($name)"]
      elif $first then ["yours", $first]
      elif $v.checkin_due then ["checkin", "/moab checkin \($name)"]
      else (of("stopped"; "was stopped mid-stage: ") // of("prepped"; "is prepared")) as $stage
        | if $stage then ["yours", $stage]
          elif $v.stages_done == $v.stages_total then ["close", "/moab close \($name)"]
          else ["checkin", "/moab checkin \($name)"] end
      end
    | map(gsub("[[:cntrl:]]"; " ")) | join("\u001f")') || die "couldn't read campaign $name (kit bug, or a damaged state file)"
  IFS=$'\x1f' read -r step action <<<"$out"
  [[ -n "$step" ]] || die "couldn't read campaign $name"
  _rt_emit "$name" moab "$step" "$action"
}

cmd_route() {
  local use="usage: kit-status route attended|hawthorne|moab <name>... [--json]" json=false mode="" a all="" out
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
    moab)
      (( ${#names[@]} == 1 )) || die "$use (moab takes one campaign)"
      # `moab`'s own rule, so `new` never invites a name it refuses.
      [[ "${names[0]}" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "a campaign name is lowercase letters, digits and dashes" ;;
    *) die "$use" ;;
  esac
  for a in "${names[@]}"; do
    check_slug "$a"; [[ "$a" != repo ]] || die "'repo' is reserved for the cross-cutting decision log"
  done
  if main_is_repo; then git -C "$MAIN" for-each-ref --count=1 >/dev/null 2>&1 || die "git failed in $MAIN"; fi
  # Nothing is printed until every name has its step.
  for a in "${names[@]}"; do
    if [[ "$mode" == moab ]]; then out=$(_rt_campaign "$a") || exit 2
    else out=$(_rt_spec "$mode" "$a") || exit 2; fi
    all+=$out$'\n'
  done
  if [[ $json == true ]]; then jq -s . <<<"$all" || die "couldn't print the steps"
  else
    jq -r '"\(.name): \(.step): \(.action)", ((.reasons[], (.notes[] | "note: " + .)) | "  " + .)' <<<"$all" \
      || die "couldn't print the steps"
  fi
}
