# shellcheck shell=bash
# `kit-info brief`: an agent's brief, as a template and a check of its structure (design: "The brief", "The check").
# A brief is untrusted text: never sourced, expanded or printed. Every line of output names a part from this file's list.

ab_die() {
  # A file's name is as untrusted as its text. C keeps UTF-8 bytes; the second pattern is the two-byte C1 controls.
  local LC_ALL=C _ab_msg="$*"
  _ab_msg=${_ab_msg//[[:cntrl:]]/?}
  _ab_msg=${_ab_msg//$'\302'[$'\200'-$'\237']/?}
  printf 'kit-info: brief: %s\n' "$_ab_msg" >&2
  return 2
}

# The template on stdin, a \001 line, then the brief. The closing `end` tells a finished run from a cut or silent one.
ab_parts() {
  LC_ALL=C awk '
    function close_part() { if (cur && !full) blank[cur] = 1; cur = 0 }
    BEGIN { n = split("Objective,Read,Owns,Verify,Stop when,Report", name, ",") }
    { sub(/[ \t\r]+$/, "") }
    !brief && $0 == "\001" { brief = 1; next }
    !brief { if ($0 ~ /^<.*>$/) { hold[$0] = 1; holds++ }; next }
    {
      bare = $0; gsub(/^[[:space:]]+|[[:space:]]+$/, "", bare)
      if (cur && (bare in hold)) held[cur] = 1
      mark = ""
      if (match($0, /^[ \t]*(```+|~~~+)/)) {
        mark = substr($0, 1, RLENGTH); sub(/^[ \t]*/, "", mark)
        rest = substr($0, RLENGTH + 1)
      }
    }
    fence != "" {
      if (mark != "" && rest == "" && index(mark, fence) == 1) fence = ""
      else if (bare != "") full = 1
      next
    }
    mark != "" && !(mark ~ /^`/ && index(rest, "`")) { fence = mark; next }
    /^##([ \t]|$)/ {
      close_part()
      for (i = 1; i <= n; i++) if (tolower($0) == "## " tolower(name[i])) { cur = i; seen[i]++; full = 0 }
      next
    }
    bare != "" && $0 !~ /^ ? ? ?##*([ \t]|$)/ { full = 1 }
    END {
      close_part()
      if (holds != n) exit 2
      for (i = 1; i <= n; i++) {
        if (!seen[i]) print name[i] ": missing"
        if (seen[i] > 1) print name[i] ": appears twice"
        if (blank[i]) print name[i] ": empty"
        if (held[i]) print name[i] ": still the template\047s placeholder"
      }
      print "end"
    }
  '
}

ab_check() {  # ab_check <file> <template>
  local LC_ALL=C _ab_data _ab_tpl _ab_out
  [[ -f "$1" && -r "$1" ]] || { ab_die "can't read $1 as a regular file"; return 2; }
  # One read serves the size, the NUL check and the parts. A variable can't hold NUL, so it arrives as \001.
  _ab_data=$(head -c 65537 < "$1" | tr '\001\000' '\002\001' && printf x) || { ab_die "reading $1 failed"; return 2; }
  _ab_data=${_ab_data%x}
  [[ -n "$_ab_data" ]] || { ab_die "$1 is empty"; return 2; }
  (( ${#_ab_data} <= 65536 )) || { ab_die "$1 is over 64 KiB"; return 2; }
  [[ "$_ab_data" != *$'\001'* ]] || { ab_die "$1 holds a NUL byte"; return 2; }
  _ab_tpl=$(cat "$2") || { ab_die "can't read the template $2"; return 2; }
  _ab_out=$(printf '%s\n\001\n%s' "$_ab_tpl" "$_ab_data" | ab_parts) && [[ $'\n'"$_ab_out" == *$'\nend' ]] ||
    { ab_die "the check didn't finish (awk failed, or $2 doesn't hold six placeholders)"; return 2; }
  [[ "$_ab_out" == end ]] && return 0
  printf '%s\n' "${_ab_out%$'\nend'}"
  return 1
}

ab_brief() {  # ab_brief <core> <args...>
  local _ab_tpl=$1/templates/agent-brief.md
  shift
  case "${1:-}:$#" in
    template:1) cat "$_ab_tpl" || { ab_die "can't read the template $_ab_tpl"; return 2; } ;;
    check:2) ab_check "$2" "$_ab_tpl" ;;
    *) ab_die "usage: kit-info brief template | kit-info brief check <file>"; return 2 ;;
  esac
}
