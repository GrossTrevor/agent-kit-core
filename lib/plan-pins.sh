# shellcheck shell=bash
# plan.md's pinned locked edits and `- owns:` paths, read one way for init, questions and --check (core-0-9-0-locked R20).
# Sourced after lib/common.sh. It loads the guard's libraries only inside pp_locked, so a caller that never asks which
# paths are locked (kit-status without owns paths) doesn't pay for them.

pp__trim() { local s=$1; s=${s#"${s%%[! $'\t']*}"}; s=${s%"${s##*[! $'\t']}"}; printf '%s' "$s"; }

# A bounded row is one whose change starts `sum lines:`: in a run the test guard then lets the file change only in the
# sums of the sources listed after it, so a locked sum fixture can be pinned without opening every line of it (B-51).

# pp__b_why <the list after `sum lines:`>: what is wrong with its first bad source, or nothing.
pp__b_why() {
  local pp__b_rest="$1," pp__b_e
  while [[ -n "$pp__b_rest" ]]; do
    pp__b_e=$(pp__trim "${pp__b_rest%%,*}") || return 1
    pp__b_rest=${pp__b_rest#*,}
    if [[ -z "$pp__b_e" ]]; then printf 'an empty source'
    elif [[ "$pp__b_e" == /* ]]; then printf 'an absolute source'
    elif [[ "$pp__b_e" == *..* ]]; then printf 'a source holding ..'
    elif [[ "$pp__b_e" == *[*?[]* ]]; then printf 'a glob character in a source'
    elif [[ "$pp__b_e" == *[[:cntrl:]]* ]]; then printf 'a control character in a source'
    else continue; fi
    return 0
  done
}

# pp_table: the plan on stdin; prints file<TAB>task<TAB>change per row. Exit 1 and the bad row on stderr: a plan that
# can't be read must never look like "nothing pinned".
pp_table() {
  local plan ids rows l rest file task change seen=$'\n' out="" why pp__b_key
  plan=$(cat) || return 1
  # The Task index heading is matched as kit-status matches it (a prefix), and its header and rule rows are dropped.
  ids=$(awk '/^## /{on = (index(tolower($0), "## task index") == 1); hdr = 1; next}
    on && /^[ \t]*\|/ { if (hdr) { hdr = 0; next }
      split($0, c, "|"); gsub(/^[ \t]+|[ \t]+$/, "", c[2]); if (c[2] !~ /^:?-+:?$/) print c[2] }' <<<"$plan") || return 1
  rows=$(awk '/^## /{on = (tolower($0) ~ /^## pinned locked edits[ \t]*$/); next} on && /^\|/' <<<"$plan") || return 1
  l=$(awk '/^## /{h = tolower($0); on = (h ~ /^## pinned locked edits/); if (on && h !~ /^## pinned locked edits[ \t]*$/) print; next}
    on && /^[ \t]+\|/' <<<"$plan") || return 1
  if [[ -n "$l" ]]; then
    printf 'plan.md ## Pinned locked edits: this line would be skipped: %s\n' "$(head -n1 <<<"$l" | tr -d '\000-\010\013-\037\177')" >&2
    return 1
  fi
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    [[ "$l" =~ ^\|[[:space:]:|-]+$ && "$l" == *---* ]] && continue
    rest=${l#|}
    file=$(pp__trim "${rest%%|*}")
    if [[ "$rest" == *'|'* ]]; then rest=${rest#*|}; else rest=""; fi
    task=$(pp__trim "${rest%%|*}")
    if [[ "$rest" == *'|'* ]]; then rest=${rest#*|}; else rest=""; fi
    change=$(pp__trim "$rest"); change=$(pp__trim "${change%|}")
    [[ "$file/$task/$change" == file/task/change ]] && continue
    [[ "$file" != \`*\` ]] || { file=${file#\`}; file=${file%\`}; }
    why=""
    if [[ -z "$file" || -z "$task" || -z "$change" ]]; then why="an empty cell"
    elif [[ "$file" == /* ]]; then why="an absolute file"
    elif [[ "$file" == *..* ]]; then why="a file holding .."
    elif [[ "$file" == *[*?[]* ]]; then why="a glob character in file"
    elif [[ "$file" == *[[:cntrl:]]* ]]; then why="a control character in file"
    elif [[ "${change//$'\t'/ }" == *[[:cntrl:]]* ]]; then why="a control character in change"
    elif ! grep -qxF -- "$task" <<<"$ids"; then why="a task that isn't in ## Task index"
    # Tabs become spaces in the output, so the row is recognised as the guard will read it.
    elif [[ "${change//$'\t'/ }" == "sum lines:"* ]]; then why=$(pp__b_why "${change#*:}") || return 1; fi
    if [[ -n "$why" ]]; then
      printf 'plan.md ## Pinned locked edits: %s in the row: %s\n' "$why" "$(printf '%s' "$l" | tr -d '\000-\010\013-\037\177')" >&2
      return 1
    fi
    # A bounded row is only a duplicate of the same bounded row: dropping it behind a whole-file one would unbound the file.
    pp__b_key="$file"$'\t'"$task"
    [[ "${change//$'\t'/ }" != "sum lines:"* ]] || pp__b_key+=$'\t'"$change"
    [[ "$seen" != *$'\n'"$pp__b_key"$'\n'* ]] || continue
    seen+="$pp__b_key"$'\n'
    out+="$file"$'\t'"$task"$'\t'"${change//$'\t'/ }"$'\n'
  done <<<"$rows"
  printf '%s' "$out"
}

# pp_owns <task id>: the plan on stdin; the backticked paths of that task's `- owns:` bullet and its more-indented
# lines. This is check_branches_ws's reading of a bullet, narrowed to one `### <id>` section.
pp_owns() {
  awk -v id="$1" '
    function paths(s,   w) {
      while (match(s, /`[^`]+`/)) { w = substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH); if (w ~ /[\/.]/) print w }
    }
    { match($0, /^[ \t]*/); ind = RLENGTH }
    /^#+ / { cont = 0; line = $0; gsub(/[*`:,()\[\]]/, " ", line); split(line, w, " "); cur = (w[1] == "###" && w[2] == id); next }
    !cur { next }
    cont && NF && ind > oind { paths($0); next }
    { cont = 0 }
    /^[ \t]*[-*][ \t]+owns:/ { cont = 1; oind = ind; paths($0) }'
}

# pp_locked <repo root> <rel> <cfgroot>: 0 when the repo's test globs match <rel> and the base branch holds it.
pp_locked() {
  local b
  if ! declare -F kit_protected_test >/dev/null; then
    # shellcheck source=/dev/null
    . "$CORE_HOME/lib/kit-common.sh" && . "$CORE_HOME/lib/kit-rules.sh" || return 1
  fi
  kit_protected_test "$1" "$2" "$3" || return 1
  b=$(base_ref "$1" "$3") && [[ -n "$b" ]] || return 1
  git -C "$1" cat-file -e "$b:$2" 2>/dev/null || return 1
}

# pp_unflagged <slug> <plan text> <root> <cfgroot> "<ids>": task<TAB>file for each locked path a task owns that no row
# pins to that task. Files are written as plan.md writes them (a workspace's start with the repo's name).
pp_unflagged() {
  local plan=$2 root=$3 cfg=$4 pins id owns f r n rel repo repos="" rs; local -a ids=()
  read -ra ids <<<"$5"
  pins=$(pp_table <<<"$plan" 2>/dev/null) || pins=""
  if kc_multi; then rs=$(kc_repos "$root") || return 1; repos=$rs; fi
  for id in ${ids[@]+"${ids[@]}"}; do
    owns=$(pp_owns "$id" <<<"$plan") || return 1
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      repo=$root rel=$f
      if kc_multi; then
        repo=""
        while IFS= read -r r; do
          [[ -n "$r" ]] || continue
          n=$(kc_repo_name "$r" "$root")
          if [[ "$f" == "$n"/* ]]; then repo=$r rel=${f#"$n"/}; fi
        done <<<"$repos"
        [[ -n "$repo" ]] || continue
      fi
      pp_locked "$repo" "$rel" "$cfg" || continue
      # Not `cut | grep -q`: grep's early exit would fail the pipeline and read a pinned path as unpinned.
      [[ $'\n'"$pins" != *$'\n'"$f"$'\t'"$id"$'\t'* ]] || continue
      printf '%s\t%s\n' "$id" "$f"
    done <<<"$owns"
  done
  return 0
}

# pp_sum_files <repo> <cfgroot>: file<TAB>name for each sum line of each locked file on the base. Exit 1, never a short
# list, when they can't be listed or read.
pp_sum_files() {
  # C and the pattern: a sum line is what kt_bounded (hooks/kit-guard-tests.sh) reads as one.
  local LC_ALL=C pp_sf_re='^[0-9a-f]{64}  (.+)$'
  local pp_sf_b pp_sf_r pp_sf_f pp_sf_g pp_sf_hit pp_sf_end="" pp_sf_out=""
  local -a pp_sf_gs=() pp_sf_w=() pp_sf_files=()
  if ! declare -F kit_protected_test >/dev/null; then
    # shellcheck source=/dev/null
    . "$CORE_HOME/lib/kit-common.sh" && . "$CORE_HOME/lib/kit-rules.sh" || return 1
  fi
  pp_sf_b=$(base_ref "$1" "$2") && [[ -n "$pp_sf_b" ]] || return 1
  # The built-in globs count too: a repo's PROTECTED_TESTS can narrow the guard, but must not silence this.
  kr_test_globs
  for pp_sf_g in "${KR_TEST_GLOBS[@]}"; do
    read -ra pp_sf_w <<<"$pp_sf_g" || return 1
    pp_sf_gs+=(${pp_sf_w[@]+"${pp_sf_w[@]}"})
  done
  # git grep exits 1 for "no match" and also after an unreadable blob, so its stderr is read in with the names: a record
  # that isn't a name, and isn't the closing exit status, is a failure.
  while IFS= read -r -d '' pp_sf_r; do
    if [[ -z "$pp_sf_end" && "$pp_sf_r" == "$pp_sf_b":* ]]; then pp_sf_files+=("${pp_sf_r#"$pp_sf_b":}")
    else [[ -z "$pp_sf_end" ]] || return 1; pp_sf_end=$pp_sf_r; fi
  done < <(pp_sf_rc=0
    git -C "$1" grep -lzE --no-color --full-name --no-recurse-submodules -e '^[0-9a-f]{64}  .' "$pp_sf_b" -- 2>&1 || pp_sf_rc=$?
    printf '\001%s\0' "$pp_sf_rc")
  [[ "$pp_sf_end" == $'\001'[01] ]] || return 1
  for pp_sf_f in ${pp_sf_files[@]+"${pp_sf_files[@]}"}; do
    pp_sf_hit=0
    ! kit_protected_test "$1" "$pp_sf_f" "$2" || pp_sf_hit=1
    for pp_sf_g in ${pp_sf_gs[@]+"${pp_sf_gs[@]}"}; do
      # shellcheck disable=SC2053  # a glob match, as kit_protected_test does it
      [[ "$pp_sf_f" != $pp_sf_g ]] || pp_sf_hit=1
    done
    (( pp_sf_hit )) || continue
    # The rows are file<TAB>name lines, so such a name would be skipped, or read as a sum line's name.
    [[ "$pp_sf_f" != *[$'\t\n']* ]] || return 1
    pp_sf_end=""
    while IFS= read -r pp_sf_r; do
      pp_sf_end=$pp_sf_r
      [[ ! "$pp_sf_r" =~ $pp_sf_re ]] || pp_sf_out+="$pp_sf_f"$'\t'"${BASH_REMATCH[1]}"$'\n'
    done < <(pp_sf_rc=0; git -C "$1" cat-file blob "$pp_sf_b:$pp_sf_f" 2>/dev/null || pp_sf_rc=$?; printf '\n\001%s\n' "$pp_sf_rc")
    [[ "$pp_sf_end" == $'\0010' ]] || return 1
  done
  printf '%s' "$pp_sf_out"
}

# pp__us_open <pins> <task> <locked file> <name>: 0 when a row pins that sum line to the task. A row for the whole file
# doesn't, once any `sum lines:` row bounds the file and none lists the name: the guard then keeps to the lists.
pp__us_open() {
  local pp__uo_f pp__uo_t pp__uo_c pp__uo_rest pp__uo_s pp__uo_whole=0 pp__uo_bounded=0 pp__uo_listed=0
  while IFS=$'\t' read -r pp__uo_f pp__uo_t pp__uo_c; do
    [[ "$pp__uo_f" == "$3" ]] || continue
    if [[ "$pp__uo_c" != "sum lines:"* ]]; then
      [[ "$pp__uo_t" != "$2" ]] || pp__uo_whole=1
      continue
    fi
    pp__uo_bounded=1 pp__uo_rest="${pp__uo_c#*:},"
    while [[ -n "$pp__uo_rest" ]]; do
      pp__uo_s=$(pp__trim "${pp__uo_rest%%,*}")
      pp__uo_rest=${pp__uo_rest#*,}
      [[ "$4" == "$pp__uo_s" || "$4" == */"$pp__uo_s" ]] || continue
      [[ "$pp__uo_t" != "$2" ]] || return 0
      pp__uo_listed=1
    done
  done <<<"$1" || return 1
  (( pp__uo_whole && (! pp__uo_bounded || pp__uo_listed) ))
}

# pp__us_paths <repo> <base>: adds repo<newline>path to the caller's pp_us_base for each path on the base. Exit 1 when
# they can't all be listed: asking path by path reads a failed lookup as "not there".
pp__us_paths() {
  local pp__up_p pp__up_end=""
  while IFS= read -r -d '' pp__up_p; do
    pp__up_end=$pp__up_p
    [[ "$pp__up_p" == /* ]] || pp_us_base[$1$'\n'$pp__up_p]=1
  done < <(pp__up_rc=0
    git -C "$1" ls-tree -r -z --full-tree --name-only "$2" 2>/dev/null || pp__up_rc=$?
    printf '/%s\0' "$pp__up_rc")
  # No path on a tree starts with /, so only the exit status can be this.
  [[ "$pp__up_end" == /0 ]]
}

# pp_unflagged_sources <slug> <plan text> <root> <cfgroot> "<ids>": task<TAB>source<TAB>locked file for each path a task
# owns whose sum a locked file holds, when no row pins that line to it. Paths are written as plan.md writes them.
# Exit 1 when that can't be told. Run it in a subshell: it turns nocasematch off.
pp_unflagged_sources() {
  local pp_us_plan=$2 pp_us_root=$3 pp_us_cfg=$4 pp_us_pins pp_us_repos="" pp_us_id pp_us_owns pp_us_f pp_us_r pp_us_n
  local pp_us_repo pp_us_rel pp_us_pre pp_us_file pp_us_name pp_us_end pp_us_lock pp_us_key pp_us_seen=$'\n' pp_us_out=""
  local -a pp_us_ids=() pp_us_srcs=()
  local pp_us_line pp_us_b
  local -A pp_us_sums=() pp_us_base=() pp_us_listed=()
  shopt -u nocasematch
  read -ra pp_us_ids <<<"$5" || return 1
  pp_us_pins=$(pp_table <<<"$pp_us_plan" 2>/dev/null) || pp_us_pins=""
  if kc_multi; then pp_us_repos=$(kc_repos "$pp_us_root") || return 1; fi
  for pp_us_id in ${pp_us_ids[@]+"${pp_us_ids[@]}"}; do
    pp_us_owns=$(pp_owns "$pp_us_id" <<<"$pp_us_plan") || return 1
    while IFS= read -r pp_us_f; do
      [[ -n "$pp_us_f" ]] || continue
      pp_us_repo=$pp_us_root pp_us_rel=$pp_us_f
      if kc_multi; then
        pp_us_repo=""
        while IFS= read -r pp_us_r; do
          [[ -n "$pp_us_r" ]] || continue
          pp_us_n=$(kc_repo_name "$pp_us_r" "$pp_us_root")
          if [[ "$pp_us_f" == "$pp_us_n"/* ]]; then pp_us_repo=$pp_us_r pp_us_rel=${pp_us_f#"$pp_us_n"/}; fi
        done <<<"$pp_us_repos" || return 1
        [[ -n "$pp_us_repo" ]] || continue
      fi
      pp_us_pre=${pp_us_f%"$pp_us_rel"}
      if [[ -z "${pp_us_sums[$pp_us_repo]+x}" ]]; then
        pp_us_sums[$pp_us_repo]=$(pp_sum_files "$pp_us_repo" "$pp_us_cfg") || return 1
      fi
      if [[ "$pp_us_rel" == *[*?[]* && -z "${pp_us_listed[$pp_us_repo]+x}" ]]; then
        pp_us_b=$(base_ref "$pp_us_repo" "$pp_us_cfg") && [[ -n "$pp_us_b" ]] || return 1
        pp__us_paths "$pp_us_repo" "$pp_us_b" || return 1
        pp_us_listed[$pp_us_repo]=1
      fi
      # Split by hand: a tab in IFS would strip one that ends the name, which the guard keeps.
      while IFS= read -r pp_us_line; do
        pp_us_file=${pp_us_line%%$'\t'*} pp_us_name=${pp_us_line#*$'\t'}
        [[ -n "$pp_us_file" ]] || continue
        pp_us_srcs=()
        if [[ "$pp_us_name" == "$pp_us_rel" || "$pp_us_name" == */"$pp_us_rel" ]]; then
          pp_us_srcs=("$pp_us_rel")
        elif [[ "$pp_us_rel" == *[*?[]* ]]; then
          # A glob is matched against each path the line can name, and counts only for one the base holds.
          pp_us_end=$pp_us_name
          while :; do
            # shellcheck disable=SC2053  # the owned glob, matched as text: the shell never expands it
            if [[ "$pp_us_end" == $pp_us_rel && -n "${pp_us_base[$pp_us_repo$'\n'$pp_us_end]+x}" ]]; then
              pp_us_srcs+=("$pp_us_end")
            fi
            [[ "$pp_us_end" == */* ]] || break
            pp_us_end=${pp_us_end#*/}
          done
        fi
        (( ${#pp_us_srcs[@]} )) || continue
        pp_us_lock=$pp_us_pre$pp_us_file
        ! pp__us_open "$pp_us_pins" "$pp_us_id" "$pp_us_lock" "$pp_us_name" || continue
        for pp_us_end in "${pp_us_srcs[@]}"; do
          pp_us_key=$pp_us_id$'\t'$pp_us_pre$pp_us_end$'\t'$pp_us_lock
          [[ "$pp_us_seen" != *$'\n'"$pp_us_key"$'\n'* ]] || continue
          pp_us_seen+=$pp_us_key$'\n'
          pp_us_out+=$pp_us_key$'\n'
        done
      done <<<"${pp_us_sums[$pp_us_repo]}" || return 1
    done <<<"$pp_us_owns" || return 1
  done
  printf '%s' "$pp_us_out"
}

# pp_pinned_ok <file as R1 writes it>: 0 only when pinned.json beside the run's approved copy names exactly that file.
# Anything it can't read or doesn't trust is "not pinned" (R10, R11).
pp_pinned_ok() {
  local ap=${HAWTHORNE_APPROVED:-} kn="" pre real rpre pins size
  [[ "$ap" == /* && "$ap" != *..* && "${HOME:-}" == /* ]] || return 1
  ka_val kn KIT_NAME || return 1
  [[ -n "$kn" ]] || return 1
  pre="$HOME/.local/state/$kn/hawthorne/approved"
  # Both sides resolved: ~/.local/state may itself be a symlink, and a link out of the directory is the lead's to write.
  # pinned.json is read from the resolved directory, so what was checked is what is read.
  real=$(realpath -e -- "$ap" 2>/dev/null) && rpre=$(realpath -e -- "$pre" 2>/dev/null) || return 1
  [[ -n "$rpre" && "$real" == "$rpre"/* && -f "$real" ]] || return 1
  pins=${real%/*}/pinned.json
  [[ -f "$pins" && ! -L "$pins" && -r "$pins" ]] || return 1
  size=$(stat -c %s -- "$pins" 2>/dev/null) && [[ "$size" =~ ^[0-9]+$ ]] && (( size <= 1048576 )) || return 1
  # Slurped, so a file of several JSON documents is refused whole rather than judged by its last one.
  jq -es --arg f "$1" 'length == 1 and (.[0] | type == "array" and all(.[]; type == "object" and (.file | type) == "string")
    and any(.[]; .file == $f))' < "$pins" >/dev/null 2>&1 || return 1
}

# pp_pinned_bound <file as R1 writes it>: the sources of every bounded row for the file, one a line; nothing when no row
# bounds it, so any bounded row wins over a whole-file one (R15). Exit 1, never "not bounded", when pinned.json can't be
# read or trusted, or a bounded row's list is empty or malformed.
pp_pinned_bound() {
  local pb_ap=${HAWTHORNE_APPROVED:-} pb_kn="" pb_pre pb_real pb_pins pb_size
  [[ "$pb_ap" == /* && "$pb_ap" != *..* && "${HOME:-}" == /* ]] || return 1
  ka_val pb_kn KIT_NAME || return 1
  [[ -n "$pb_kn" ]] || return 1
  pb_real=$(realpath -e -- "$pb_ap" 2>/dev/null) && pb_pre=$(realpath -e -- "$HOME/.local/state/$pb_kn/hawthorne/approved" 2>/dev/null) || return 1
  [[ -n "$pb_pre" && "$pb_real" == "$pb_pre"/* && -f "$pb_real" ]] || return 1
  pb_pins=${pb_real%/*}/pinned.json
  [[ -f "$pb_pins" && ! -L "$pb_pins" && -r "$pb_pins" ]] || return 1
  pb_size=$(stat -c %s -- "$pb_pins" 2>/dev/null) && [[ "$pb_size" =~ ^[0-9]+$ ]] && (( pb_size <= 1048576 )) || return 1
  # The entries are checked again here because the caller reads them one a line.
  jq -rs --arg f "$1" 'if length == 1 and (.[0] | type == "array" and all(.[]; type == "object" and (.file | type) == "string"))
      then .[0] else error("shape") end
    | [ .[] | select(.file == $f) | .change | select(type == "string" and startswith("sum lines:"))
        | (.[10:] | if . == "" then [.] else split(",") end)[] | gsub("^[ \t]+|[ \t]+$"; "")
        | if . == "" or startswith("/") or contains("..") or test("[*?\\[[:cntrl:]]") then error("source") else . end ]
    | .[]' < "$pb_pins" 2>/dev/null || return 1
}
