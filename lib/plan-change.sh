# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold awk programs and Markdown backticks
# A change spec and its plan's shape, read one way for `kit-status --check` and `hawthorne questions` (core-0-10-0-change
# R4 to R6). Sourced after lib/common.sh and lib/plan-pins.sh. A tool that fails here is "can't tell", never "nothing to note".

# fence(l): 1 for a fence line or a line inside one.
PC__FENCE='function fence(l,   s, c, n) {
  s = l; sub(/^ ? ? ?/, "", s); c = substr(s, 1, 1); n = 0
  if (c == "`" || c == "~") while (substr(s, n + 1, 1) == c) n++
  if (pc_open != "") { if (c == pc_open && n >= pc_len && substr(s, n + 1) ~ /^[ \t\r]*$/) pc_open = ""; return 1 }
  if (n >= 3 && !(c == "`" && index(substr(s, n + 1), "`"))) { pc_open = c; pc_len = n; return 1 }
  return 0
}
'

# pc_is_change: requirements.md on stdin; 0 a change spec, 1 not one, 2 can't tell.
pc_is_change() {
  local pc_rc=0
  # awk's own failures exit 1 or 2, so "not found" needs a status of its own.
  awk "$PC__FENCE"'fence($0) { next }
    tolower($0) ~ /^\*\*type:\*\* change[ \t\r]*$/ { found = 1; exit }
    END { exit (found ? 0 : 3) }' || pc_rc=$?
  case "$pc_rc" in 0) return 0 ;; 3) return 1 ;; *) return 2 ;; esac
}

# pc_tests: requirements.md on stdin; the first backticked path of each `- ` line in `## Tests this changes`. Exit 1 for a
# list that is missing, there twice, or neither `none` nor such lines.
pc_tests() {
  awk "$PC__FENCE"'{ sub(/\r$/, "") }
    fence($0) { next }
    /^## / { on = (tolower($0) ~ /^## tests this changes[ \t]*$/); if (on) seen++; next }
    !on { next }
    /^- / { items++; if (match($0, /`[^`]+`/)) out = out substr($0, RSTART + 1, RLENGTH - 2) "\n"; else bad = 1; next }
    !items && /[^ \t]/ { lead = lead $0; leads++ }
    END {
      if (seen != 1 || bad) exit 1
      if (items ? leads : (leads != 1 || tolower(lead) !~ /^[ \t]*none\.?[ \t]*$/)) exit 1
      printf "%s", out
    }'
}

# pc_notes <plan text> <requirements text>: R4's notes, one a line; exit 1 when something can't be read.
pc_notes() (
  shopt -u nocasematch
  pc_out="" pc_n=0 pc_first=""
  # The first task's id, 1 or 0 for whether it waits for another, then each task that never gets to it. The rows and deps
  # are read as md_table and task_rows (lib/status/write.sh) read them.
  pc_index=$(awk '/^## /{ on = (index(tolower($0), "## task index") == 1); next }
    on && /^[ \t]*\|/ {
      l = $0; sub(/^[ \t]*\|/, "", l); sub(/\|[ \t\r]*$/, "", l); split("", c); split(l, c, "|")
      id = c[1]; gsub(/^[ \t\r]+|[ \t\r]+$/, "", id)
      if (id ~ /^:?-+:?$/) next
      if (!head) { head = 1; next }
      if (id != "") { rows++; ids[rows] = id; deps[rows] = c[3] }
    }
    END {
      if (!rows) exit 1
      for (i = 1; i <= rows; i++) {
        m = split(deps[i], w, /[ \t\r\f\v,]+/)
        for (k = 1; k <= m; k++) if (w[k] != "" && w[k] != "-" && w[k] != "none") dep[i, ++count[i]] = w[k]
      }
      for (k = 1; k <= count[1]; k++) if (dep[1, k] "" != ids[1] "") waits = 1
      met[ids[1]] = 1
      do {
        more = 0
        for (i = 2; i <= rows; i++)
          for (k = 1; k <= count[i] && !(ids[i] in met); k++) if (dep[i, k] in met) { met[ids[i]] = 1; more = 1 }
      } while (more)
      print ids[1]; print waits + 0
      for (i = 2; i <= rows; i++) if (!(ids[i] in met)) print ids[i]
    }' <<<"$1") || return 1
  pc_paths=$(pc_tests <<<"$2") || return 1
  pc_pins=$(pp_table <<<"$1" 2>/dev/null) || return 1
  while IFS= read -r pc_l; do
    pc_n=$((pc_n + 1)) pc_l=${pc_l//[[:cntrl:]]/}
    case "$pc_n" in
      1) pc_first=$pc_l ;;
      2) if [[ "$pc_l" == 1 ]]; then pc_out+="$pc_first, the first task in ## Task index, depends on another task"$'\n'; fi ;;
      *) pc_out+="$pc_l doesn't depend on the first task, $pc_first"$'\n' ;;
    esac
  done <<<"$pc_index" || return 1
  while IFS= read -r pc_l; do
    if [[ -n "$pc_l" && $'\n'"$pc_pins" != *$'\n'"$pc_l"$'\t'* ]]; then
      pc_out+="${pc_l//[[:cntrl:]]/} is in ## Tests this changes, with no row in ## Pinned locked edits"$'\n'
    fi
  done <<<"$pc_paths" || return 1
  printf '%s' "$pc_out"
)

# pc__read: stdin to stdout without its NUL bytes; 4 when there was one, which a command substitution would drop unseen.
pc__read() {
  local pc_chunk="" pc_rc=0
  while IFS= read -r -d '' pc_chunk; do printf '%s' "$pc_chunk"; pc_rc=4; done
  printf '%s' "$pc_chunk"
  return "$pc_rc"
}

# pc__live <reader> <slug> <file> <spec dir>: the file's text; 3 when there is none, 4 when it holds a NUL byte, 1 when
# it can't be read. The reader fails for a file that isn't there, so only the disk tells that from one it can't read.
pc__live() (
  set -o pipefail
  pc_rc=0
  pc_text=$("$1" "$2" "$3" 2>/dev/null | pc__read) || pc_rc=$?
  if (( pc_rc == 0 || pc_rc == 4 )); then printf '%s' "$pc_text"; return "$pc_rc"; fi
  if [[ -e "$4/$3" || -L "$4/$3" ]]; then return 1; fi
  return 3
)

# pc_spec <reader> <slug> <spec dir>: the notes for one spec, nothing for one that isn't a change or has no plan yet;
# exit 1 when the check couldn't run. <reader> <slug> <file> prints the live copy.
# Last in the file: a caller takes its presence to mean the whole library loaded.
pc_spec() {
  local pc_req pc_plan pc_rc=0 pc_is=0
  pc_req=$(pc__live "$1" "$2" requirements.md "$3") || pc_rc=$?
  case "$pc_rc" in 0 | 4) ;; 3) return 0 ;; *) return 1 ;; esac
  # Asked before a NUL byte counts: a spec that isn't a change prints nothing, whatever it holds.
  pc_is_change <<<"$pc_req" || pc_is=$?
  case "$pc_is" in 0) ;; 1) return 0 ;; *) return 1 ;; esac
  (( pc_rc == 0 )) || return 1
  pc_plan=$(pc__live "$1" "$2" plan.md "$3") || pc_rc=$?
  case "$pc_rc" in 0) ;; 3) return 0 ;; *) return 1 ;; esac
  pc_notes "$pc_plan" "$pc_req"
}
