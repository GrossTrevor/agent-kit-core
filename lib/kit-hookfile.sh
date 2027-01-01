# shellcheck shell=bash
# shellcheck disable=SC2034  # KHF_WHY is read by the guard that sources this
# Which paths are git hooks (core-0-10-0-change, R15-R19), asked by both guards so they can't disagree: a path in a
# checkout's active hooks directory, or its .githooks/pre-commit (in a linked worktree the active one can be the main
# checkout's), as written or resolved. Needs lib/adapter.sh and lib/common.sh.
#
# Answers are 0 yes, 1 no and 2 can't tell (KHF_WHY says why); a caller takes any other status as 2.
#   khf_file <cwd> <abs path>   one edited path, for the checkouts of <cwd> and of the path
#   khf_load <checkout>         once for each checkout to ask about: one git call, none when it's loaded already
#   khf_match <abs path>...     any of them, against every loaded checkout: one realpath call for all
# khf_lex, khf_checkout and khf_on start no program. A checkout is found by its .git and not by asking git, which won't
# start where the setting can't be read.

KHF_WHY=""
KHF_ROOTS=() KHF_DIRS=()

# khf_lex <abs path>: KHF_LEX is the path with "", "." and ".." taken out as text, links not followed.
khf_lex() {
  local _khf_rest=${1#/}/ _khf_part _khf_out=""
  while [[ -n "$_khf_rest" ]]; do
    _khf_part=${_khf_rest%%/*} _khf_rest=${_khf_rest#*/}
    case "$_khf_part" in
      "" | .) ;;
      ..) _khf_out=${_khf_out%/*} ;;
      *) _khf_out+=/$_khf_part ;;
    esac
  done
  KHF_LEX=${_khf_out:-/}
}

# khf_checkout <abs path>: KHF_CO is the checkout holding it (for a path in a git directory, that directory's), else 1.
khf_checkout() {
  local _khf_d=${1%%/.git/*}
  _khf_d=${_khf_d%/.git}
  while :; do
    if [[ -f "$_khf_d/.git" || -e "$_khf_d/.git/HEAD" ]]; then KHF_CO=${_khf_d:-/}; return 0; fi
    [[ "$_khf_d" == */* ]] || return 1
    _khf_d=${_khf_d%/*}
  done
}

# khf_on <dir>: 0 when the kit is on there, by its checkout or that checkout's main one.
khf_on() {
  local _khf_marker _khf_co="" _khf_main="" _khf_gd=""
  ka_val _khf_marker ENABLE_MARKER
  if khf_checkout "$1"; then
    _khf_co=$KHF_CO _khf_main=$KHF_CO
    if [[ -f "$_khf_co/.git" ]]; then
      { read -r _ _khf_gd <"$_khf_co/.git"; } 2>/dev/null || _khf_gd=""
      if [[ "$_khf_gd" == */.git/worktrees/* ]]; then
        [[ "$_khf_gd" == /* ]] || _khf_gd=$_khf_co/$_khf_gd
        khf_lex "${_khf_gd%%/.git/worktrees/*}"; _khf_main=$KHF_LEX
      fi
    fi
  fi
  if kc_multi; then
    kc_find_root "$1" >/dev/null || { [[ -n "$_khf_main" ]] && kc_find_root "$_khf_main" >/dev/null; }
  else
    [[ -n "$_khf_co" ]] && [[ -f "$_khf_co/$_khf_marker" || -f "$_khf_main/$_khf_marker" ]]
  fi
}

khf_load() {
  local _khf_i _khf_d
  for (( _khf_i = 0; _khf_i < ${#KHF_ROOTS[@]}; _khf_i++ )); do
    [[ "${KHF_ROOTS[_khf_i]}" != "$1" ]] || return 0
  done
  KHF_WHY="git can't say where the hooks of $1 are: check core.hooksPath there"
  # git's own variables would have it answer for another repo than the one asked about.
  _khf_d=$(unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_NAMESPACE GIT_PREFIX
    git -C "$1" rev-parse --git-path hooks 2>/dev/null && printf x) || return 2
  _khf_d=${_khf_d%x}
  _khf_d=${_khf_d%$'\n'}
  # "./" is git's answer for an empty setting; a setting of "." (every file is a hook) comes back without the slash.
  [[ -n "$_khf_d" && "$_khf_d" != ./ ]] || return 2
  [[ "$_khf_d" == /* ]] || _khf_d=$1/$_khf_d
  KHF_ROOTS+=("$1") KHF_DIRS+=("$_khf_d") KHF_WHY=""
}

khf_match() {
  local LC_ALL=C  # names are bytes: a pattern match on an invalid character is not to be relied on
  local _khf_p _khf_i _khf_n=${#KHF_ROOTS[@]} _khf_j _khf_d _khf_end=""
  local -a _khf_ask=() _khf_lexed=() _khf_real=()
  (( $# && _khf_n )) || return 1
  # Three for each checkout (its active directory, .githooks, the hook in it), then the paths.
  for (( _khf_i = 0; _khf_i < _khf_n; _khf_i++ )); do
    _khf_ask+=("${KHF_DIRS[_khf_i]}" "${KHF_ROOTS[_khf_i]}/.githooks" "${KHF_ROOTS[_khf_i]}/.githooks/pre-commit")
  done
  _khf_ask+=("$@")
  for _khf_p in "${_khf_ask[@]}"; do khf_lex "$_khf_p"; _khf_lexed+=("$KHF_LEX"); done
  while IFS= read -r -d '' _khf_p; do _khf_real+=("$_khf_p"); done < <(realpath -m -z -- "${_khf_ask[@]}" 2>/dev/null; printf 'realpath-exit=%s\0' "$?")
  (( ${#_khf_real[@]} > 0 )) && _khf_end=${_khf_real[${#_khf_real[@]} - 1]}
  if [[ "$_khf_end" != realpath-exit=0 ]] || (( ${#_khf_real[@]} != ${#_khf_ask[@]} + 1 )); then
    KHF_WHY="realpath can't resolve ${1:0:400}"
    return 2
  fi
  for (( _khf_j = 3 * _khf_n; _khf_j < ${#_khf_ask[@]}; _khf_j++ )); do
    for _khf_p in "${_khf_lexed[_khf_j]}" "${_khf_real[_khf_j]}"; do
      for (( _khf_i = 0; _khf_i < 3 * _khf_n; _khf_i++ )); do
        for _khf_d in "${_khf_lexed[_khf_i]}" "${_khf_real[_khf_i]}"; do
          # A setting of /dev/null turns hooks off: writing to it changes none.
          [[ -e "$_khf_d" && ! -d "$_khf_d" ]] && (( _khf_i % 3 == 0 )) && continue
          [[ "$_khf_p" != "$_khf_d" ]] || return 0
          if (( _khf_i % 3 == 0 )) && [[ "$_khf_p" == "${_khf_d%/}"/* ]]; then return 0; fi
        done
      done
    done
  done
  return 1
}

khf_file() {
  local _khf_cwd _khf_lexed _khf_real _khf_p _khf_on=0
  local -a _khf_cos=()
  KHF_ROOTS=() KHF_DIRS=() KHF_WHY=""
  khf_lex "$1"; _khf_cwd=$KHF_LEX
  khf_lex "$2"; _khf_lexed=$KHF_LEX
  _khf_real=$(realpath -m -- "$2" 2>/dev/null) || _khf_real=""
  if khf_on "$_khf_cwd"; then _khf_on=1; fi
  for _khf_p in "$_khf_cwd" "$_khf_lexed" "$_khf_real"; do
    if [[ -n "$_khf_p" ]] && khf_checkout "$_khf_p"; then
      _khf_cos+=("$KHF_CO")
      if khf_on "$KHF_CO"; then _khf_on=1; fi
    fi
  done
  (( _khf_on )) || return 1
  [[ -n "$_khf_real" ]] || { KHF_WHY="realpath can't resolve $2"; return 2; }
  for _khf_p in ${_khf_cos[@]+"${_khf_cos[@]}"}; do khf_load "$_khf_p" || return 2; done
  khf_match "$2"
}
# khf_file stays the last function: both guards take it as the sign that the whole file loaded.
