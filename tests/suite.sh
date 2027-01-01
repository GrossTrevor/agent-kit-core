# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # awk text in single quotes; the TS_ variables are read by tests/run.sh
# What tests/run.sh uses to skip a suite that already passed and to start the slowest files first. Sourcing it only
# defines; call ts_dir first, in the same shell, for everything but ts_fingerprint. A wrong "same" skips a suite that
# should run, so whatever can't be told gives no answer. Bash 3.2 must be able to run it.

TS_TIMES_LINE='NF == 2 && $1 != "" && $2 ~ /^[0-9]+$/'

ts__ok() {  # a real directory of the user's that only the user can write
  local _ts_m
  [[ -d "$1" && ! -L "$1" && -O "$1" && -w "$1" && -x "$1" ]] || return 1
  _ts_m=$(ls -ld -- "$1/") || return 1
  [[ "${_ts_m:5:1}" != w && "${_ts_m:8:1}" != w ]]
}

ts_dir() {
  local _ts_c _ts_d
  TS_DIR="" TS_WHY="no usable directory"
  for _ts_c in "${CORE_TESTS_DIR:-}" "/tmp/claude-$EUID" "${TMPDIR:-/tmp}"; do
    # With a trailing slash, -L wouldn't see a link.
    while [[ "$_ts_c" == ?*/ ]]; do _ts_c=${_ts_c%/}; done
    # A relative path would name a directory inside the copy being tested.
    [[ "$_ts_c" == /* ]] || continue
    # /tmp itself is open to all, so only what is made in it is checked.
    if [[ "$_ts_c" == "/tmp" ]]; then [[ -d "$_ts_c" ]] || continue
    elif ! ts__ok "$_ts_c"; then TS_WHY="$_ts_c isn't a directory of yours that is closed to others"; continue
    fi
    _ts_d="$_ts_c/core-tests-$EUID"
    [[ -e "$_ts_d" || -L "$_ts_d" ]] || mkdir -m 700 "$_ts_d" 2>/dev/null
    # Never repaired with chmod: what is already in an open directory could be anyone's.
    if ts__ok "$_ts_d"; then TS_DIR=$_ts_d TS_WHY=""; return 0; fi
    TS_WHY="$_ts_d isn't a directory of yours that is closed to others"
  done
  return 1
}

# Only for a $( ): it changes the directory, the options and the locale.
ts__hash() {
  local _ts_tool _ts_v _ts_all="format 1" _ts_odd _ts_names _ts_exec _ts_sums
  set -o pipefail
  export LC_ALL=C
  for _ts_tool in bash git jq shellcheck; do
    _ts_v=$("$_ts_tool" --version 2>/dev/null) && [[ -n "$_ts_v" ]] || return 1
    _ts_all+=$'\n'"$_ts_tool $_ts_v"
  done
  # CDPATH could send cd to another directory of the same name.
  [[ -d "$1" ]] && CDPATH='' cd -- "$1" || return 1
  _ts_odd=$(find . ! -type f ! -type d -print) && [[ -z "$_ts_odd" ]] || return 1
  # The names go in NUL-separated, so no name can pass for two, however sha256sum prints it.
  _ts_names=$(find . -type f -print0 | sort -z | sha256sum) || return 1
  _ts_exec=$(find . -type f -perm -u+x -print0 | sort -z | sha256sum) || return 1
  _ts_sums=$(find . -type f -print0 | sort -z | xargs -0 sha256sum --) || return 1
  printf '%s\n' "$_ts_all" "$_ts_names" "$_ts_exec" "$_ts_sums" | sha256sum
}

ts_fingerprint() {
  local _ts_h
  TS_FP=""
  _ts_h=$(ts__hash "$1") || return 1
  _ts_h=${_ts_h%% *}
  [[ "$_ts_h" =~ ^[0-9a-f]{64}$ ]] || return 1
  TS_FP=$_ts_h
}

ts__record() { printf 'version=%s\nwhen=%s\nfiles=%s\nend\n' "$1" "$2" "$3"; }

# The version is printed on a terminal and the count may reach arithmetic, so neither is taken as it comes.
ts__facts() { [[ "$1" =~ ^[0-9A-Za-z._+-]+$ && "$2" =~ ^(0|[1-9][0-9]{0,8})$ ]]; }

ts_record_read() {
  local _ts_f _ts_v="" _ts_w="" _ts_n=""
  TS_REC_VERSION="" TS_REC_WHEN="" TS_REC_FILES=""
  [[ -n "${TS_DIR:-}" && "$1" =~ ^[0-9a-f]{64}$ ]] && ts__ok "$TS_DIR" && ts__ok "$TS_DIR/pass" || return 1
  _ts_f="$TS_DIR/pass/$1"
  [[ -f "$_ts_f" && ! -L "$_ts_f" && -O "$_ts_f" && -r "$_ts_f" ]] || return 1
  { IFS= read -r _ts_v && IFS= read -r _ts_w && IFS= read -r _ts_n; } < "$_ts_f" || return 1
  _ts_v=${_ts_v#version=} _ts_w=${_ts_w#when=} _ts_n=${_ts_n#files=}
  ts__facts "$_ts_v" "$_ts_n" && [[ "$_ts_w" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || return 1
  # Byte for byte: read drops NULs and stops early, and neither a padded nor a cut record may pass.
  ts__record "$_ts_v" "$_ts_w" "$_ts_n" | cmp -s - "$_ts_f" || return 1
  TS_REC_VERSION=$_ts_v TS_REC_WHEN=$_ts_w TS_REC_FILES=$_ts_n
}

ts_record_write() {
  local _ts_p _ts_new _ts_now
  TS_WHY=""
  [[ -n "${TS_DIR:-}" ]] || { TS_WHY="there is no shared directory"; return 1; }
  [[ "$1" =~ ^[0-9a-f]{64}$ ]] || { TS_WHY="there is no fingerprint"; return 1; }
  ts__facts "$2" "$3" || { TS_WHY="the version or the number of files can't be recorded"; return 1; }
  _ts_p="$TS_DIR/pass"
  # Another suite may make it between the two tests.
  [[ -d "$_ts_p" ]] || mkdir -m 700 "$_ts_p" 2>/dev/null
  ts__ok "$_ts_p" || { TS_WHY="$_ts_p isn't a directory of yours that is closed to others"; return 1; }
  # mv would move the new record into a folder of that name and report success.
  [[ ! -d "$_ts_p/$1" ]] || { TS_WHY="$_ts_p/$1 is a folder"; return 1; }
  _ts_now=$(date -u +%Y-%m-%dT%H:%M:%SZ) || { TS_WHY="can't tell the time"; return 1; }
  _ts_new=$(mktemp "$_ts_p/.new.XXXXXX" 2>/dev/null) || { TS_WHY="can't write in $_ts_p"; return 1; }
  { ts__record "$2" "$_ts_now" "$3" > "$_ts_new"; } 2>/dev/null && mv -f "$_ts_new" "$_ts_p/$1" 2>/dev/null && return 0
  rm -f "$_ts_new"
  TS_WHY="can't write $_ts_p/$1"
  return 1
}

ts__times_ok() {  # one bad line and the whole file counts as none
  local _ts_f="${TS_DIR:-}/times.tsv"
  [[ -n "${TS_DIR:-}" && -f "$_ts_f" && -O "$_ts_f" && -r "$_ts_f" ]] || return 1
  LC_ALL=C awk -F '\t' "$TS_TIMES_LINE"' { next } { bad = 1 } END { exit bad || !NR }' "$_ts_f" 2>/dev/null
}

ts_order() {
  local _ts_out _ts_f _ts_new
  TS_ORDER=()
  (( $# )) || return 0
  TS_ORDER=("$@")
  ts__times_ok || return 0
  _ts_out=$(set -o pipefail; export LC_ALL=C
    printf '%s\n' "$@" |
      awk -F '\t' 'NR == FNR { t[$1] = $2; next } { print ($0 in t) "\t" (($0 in t) ? t[$0] : 0) "\t" $0 }' "$TS_DIR/times.tsv" - |
      sort -s -t $'\t' -k1,1n -k2,2nr | cut -f3-) || return 0
  _ts_new=()
  while IFS= read -r _ts_f; do _ts_new+=("$_ts_f"); done <<<"$_ts_out"
  # A shorter list would leave test files unrun and the suite green.
  if (( ${#_ts_new[@]} == $# )); then TS_ORDER=("${_ts_new[@]}"); fi
  return 0
}

ts_times_write() {
  local _ts_new _ts_old=/dev/null
  TS_TIMES=""
  if [[ -n "${TS_DIR:-}" && ! -d "$TS_DIR/times.tsv" ]] && _ts_new=$(mktemp "$TS_DIR/.times.XXXXXX" 2>/dev/null); then
    if ts__times_ok; then _ts_old="$TS_DIR/times.tsv"; fi
    # Renamed into place: of two suites writing at once one loses its times, and no reader sees half a file.
    if LC_ALL=C awk -F '\t' "$TS_TIMES_LINE"' { t[$1] = $2 } END { for (f in t) print f "\t" t[f] }' "$_ts_old" "$1" \
        2>/dev/null > "$_ts_new" && mv -f "$_ts_new" "$TS_DIR/times.tsv" 2>/dev/null; then
      TS_TIMES="$TS_DIR/times.tsv"
      return 0
    fi
    rm -f "$_ts_new"
  fi
  TS_TIMES=$(mktemp) && cat "$1" > "$TS_TIMES"
}
