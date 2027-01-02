#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold adapter text that must stay text
# core-suite-speed T3.2 (R12, R13, R26): a faster ka_load (lib/adapter.sh) gives the same adapter as the one before it.
#
# The reference is a copy of the functions as they were at 0.10.0's S9, embedded below (REF). It gets its key table from
# the live KA_KEYS, so a key added later changes both sides. Each side runs in its own bash, as lib/adapter.sh and
# lib/adapter-ref.sh of one scratch core, so that every path is the same. For each adapter both write down:
#   - ka_load's output and exit code, then every KA_* array and scalar, KIT_DIR, CORE_HOME and CORE_VERSION
#   - ka_source, ka_get and ka_val of every key and of two names that aren't keys: value, messages, exit codes
#   - the same state again after that, with the cache filled
# and the two files must be equal, apart from the order of an associative array and the "<file>: line <n>:" that bash
# puts before its own errors. KA_V isn't compared: it is ka_unquote_to's scratch result, which is compared directly.
# Variables that only the live file has are allowed (a faster load may keep something), unless the environment can set
# them, they are exported, or they show in anything above.
#
# The adapters: both mock kits, none, fixed ones for each rule of the format, unreadable and odd paths, and random ones.
# They run in the C locale and in a UTF-8 one, since [[:space:]] and a byte that isn't valid text depend on it.
# A failing random adapter names its seed: SPEED_SEED=<seed> SPEED_COUNT=1 runs that one alone. Synthetic data only.
set -uo pipefail
unset CORE_TESTS_FORCE TEST_JOBS TEST_JOBS_MACHINE CORE_TESTS_DIR KIT_ADAPTER HAWTHORNE_RUN CORE_HOME CORE_VERSION KIT_DIR KIT_ROOT MAIN BASH_ENV
for v in "${!KA_@}"; do unset "$v"; done
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
utf8=$(locale -a 2>/dev/null | grep -iE '^(C|en_US)\.utf-?8$' | head -n 1)
export LC_ALL=C
SEED=${SPEED_SEED:-41027} COUNT=${SPEED_COUNT:-150}
[[ "$SEED" =~ ^[1-9][0-9]{0,8}$ && "$COUNT" =~ ^[1-9][0-9]{0,4}$ ]] || { echo "Bail out! SPEED_SEED and SPEED_COUNT are whole numbers from 1" >&2; exit 2; }
LIMIT=(); ! command -v timeout >/dev/null || LIMIT=(timeout 300)  # an endless {{KEY}} loop would hang the suite
H="$WORK/h" CW="$WORK/cwd"
mkdir -p "$H" "$CW" "$WORK/home-live" "$WORK/tmp-live" "$WORK/home-ref" "$WORK/tmp-ref"

# ---- The reference: 0.10.0's functions, word for word ----------------------------------------------------------------
cat > "$H/ref-head" <<'REF'
CORE_HOME=${CORE_HOME:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
CORE_VERSION=""; read -r CORE_VERSION < "$CORE_HOME/VERSION" 2>/dev/null; CORE_VERSION=${CORE_VERSION//[[:space:]]/}; CORE_VERSION=${CORE_VERSION:-unknown}
REF
cat > "$H/ref-body" <<'REF'
declare -A KA=() KA_KIND=() KA_DEFAULT=() KA_DOC=() KA_FROM=() KA_CACHE=() KA_FILLING=() KA_FNS=()
KA_PROBED=""; KA_SH_FAIL=0; KA_TEXT=""; KA_UNREAD=0
KA_ORDER=(); KA_UNKNOWN=(); KA_BAD=(); KA_FILE=""; KA_SH=""; KIT_DIR=""

ka_unquote() { ka_unquote_to "$1"; printf '%s' "$KA_V"; }
ka_unquote_to() {  # sets KA_V to one value as written after KEY=: "..." or '...' kept whole, else a trailing " # comment" dropped
  local v=$1
  v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
  if [[ "$v" == \"*\" && ${#v} -ge 2 ]]; then v=${v:1:${#v}-2}; v=${v//\\\"/\"}
  elif [[ "$v" == \'*\' && ${#v} -ge 2 ]]; then v=${v:1:${#v}-2}
  else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
  v=${v//@KIT@/"$KIT_DIR"}; v=${v//@CORE@/"$CORE_HOME"}
  KA_V=$v
}

ka_load() {  # reads the defaults, then the adapter; safe to call more than once
  local e key kind def doc f line n=0 v
  KA=(); KA_KIND=(); KA_DEFAULT=(); KA_DOC=(); KA_FROM=(); KA_ORDER=(); KA_UNKNOWN=(); KA_BAD=(); KA_CACHE=(); KA_FNS=(); KA_PROBED=""; KA_SH_FAIL=0; KA_TEXT=""; KA_UNREAD=0
  for e in "${KA_KEYS[@]}"; do
    key=${e%%|*}; e=${e#*|}; kind=${e%%|*}; e=${e#*|}
    # The default may itself hold |, so the description is what follows the last |.
    doc=${e##*|}; def=${e%|*}
    KA_KIND[$key]=$kind; KA_DOC[$key]=$doc; KA_ORDER+=("$key")
    if [[ "$kind" == s ]]; then KA_DEFAULT[$key]=$def; else KA_DEFAULT[$key]=${def//|/$'\n'}; fi
  done
  f=${KIT_ADAPTER:-"$CORE_HOME/../kit/adapter.conf"}
  KA_FILE=""; KA_SH=""; KIT_DIR=""
  if [[ -f "$f" ]]; then
    KA_FILE=$(readlink -f "$f"); KIT_DIR=${KA_FILE%/*}; KIT_DIR=${KIT_DIR%/*}; KIT_DIR=${KIT_DIR:-/}
    [[ -f "${KA_FILE%/*}/adapter.sh" ]] && KA_SH="${KA_FILE%/*}/adapter.sh"
    while IFS= read -r line || [[ -n "$line" ]]; do
      n=$((n + 1))
      [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
      if [[ ! "$line" =~ ^[[:space:]]*([A-Z][A-Z0-9_]*)=(.*)$ ]]; then KA_BAD+=("line $n: $line"); continue; fi
      key=${BASH_REMATCH[1]}; ka_unquote_to "${BASH_REMATCH[2]}"; v=$KA_V
      if [[ -z "${KA_KIND[$key]:-}" ]]; then KA_UNKNOWN+=("$key"); continue; fi
      if [[ "${KA_KIND[$key]}" == s ]]; then KA[$key]=$v
      elif [[ -z "${KA_FROM[$key]:-}" ]]; then KA[$key]=$v
      else KA[$key]+=$'\n'"$v"; fi
      KA_FROM[$key]=adapter
    done < "$KA_FILE"
  fi
  KA_LOADED=1
}

ka__fill() {  # fills KA_CACHE[<KEY>]
  local key=$1 v inner out="" l
  [[ -n "${KA_CACHE[$key]+set}" ]] && return 0
  [[ -n "${KA_KIND[$key]:-}" ]] || { printf 'core: no adapter key %s\n' "$key" >&2; return 2; }
  [[ -z "${KA_FILLING[$key]:-}" ]] || { printf 'core: adapter key %s refers to itself\n' "$key" >&2; return 2; }
  case "${KA_KIND[$key]}" in
    a) v=${KA_DEFAULT[$key]}; [[ -n "${KA_FROM[$key]:-}" ]] && v+=$'\n'"${KA[$key]}" ;;
    *) if [[ -n "${KA_FROM[$key]:-}" ]]; then v=${KA[$key]}; else v=${KA_DEFAULT[$key]}; fi ;;
  esac
  # A default that names another key ({{KEY}}) follows it.
  KA_FILLING[$key]=1
  while [[ "$v" =~ \{\{([A-Z][A-Z0-9_]*)\}\} ]]; do
    inner=${BASH_REMATCH[1]}
    ka__fill "$inner" || { unset 'KA_FILLING[$key]'; return 2; }
    v=${v//"{{$inner}}"/"${KA_CACHE[$inner]}"}
  done
  unset 'KA_FILLING[$key]'
  v=${v//@KIT@/"$KIT_DIR"}; v=${v//@CORE@/"$CORE_HOME"}
  while IFS= read -r l; do [[ "$l" =~ ^[[:space:]]*$ ]] || out+="${out:+$'\n'}$l"; done <<<"$v"
  KA_CACHE[$key]=$out
}
ka_get() {  # ka_get <KEY>: the value, the adapter's or the default; a list comes one item a line
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  ka__fill "$1" || return 2
  [[ -z "${KA_CACHE[$1]}" ]] || printf '%s\n' "${KA_CACHE[$1]}"
}
ka_val() {  # ka_val <var> <KEY>: the same value, into a variable, without a subshell
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  ka__fill "$2" || return 2
  printf -v "$1" '%s' "${KA_CACHE[$2]}"
}
ka_list() { ka_get "$1"; }  # the same thing, named for readability at call sites that loop
ka_source() { if [[ -n "${KA_FROM[$1]:-}" ]]; then echo adapter; else echo default; fi; }
ka_load
REF

# ---- What both sides write down --------------------------------------------------------------------------------------
cat > "$H/note.sh" <<'NOTE'
t_maps=(KA KA_KIND KA_DEFAULT KA_DOC KA_FROM KA_CACHE KA_FILLING KA_FNS)
t_lists=(KA_ORDER KA_UNKNOWN KA_BAD KA_KEYS)
t_ones=(KA_PROBED KA_SH_FAIL KA_TEXT KA_UNREAD KA_FILE KA_SH KA_LOADED KIT_DIR CORE_HOME CORE_VERSION)
t_state() {  # every array and scalar, one line an element
  local t_n t_k
  for t_n in "${t_maps[@]}" "${t_lists[@]}"; do
    local -n t_r=$t_n
    printf '%s: %d\n' "$t_n" "${#t_r[@]}"
    for t_k in "${!t_r[@]}"; do printf '%s[%s]=%q\n' "$t_n" "$t_k" "${t_r[$t_k]}"; done
    unset -n t_r
  done
  for t_n in "${t_ones[@]}"; do
    if [[ -n "${!t_n+x}" ]]; then printf '%s=%q\n' "$t_n" "${!t_n}"; else printf '%s is unset\n' "$t_n"; fi
  done
}
t_types() {  # each name's attributes; x is left out, since a name that came from the environment keeps it
  local t_n t_d
  for t_n in "${t_maps[@]}" "${t_lists[@]}" "${t_ones[@]}"; do
    t_d=$(declare -p "$t_n" 2>/dev/null); t_d=${t_d#declare }; t_d=${t_d%% *}; printf 'type %s %s\n' "$t_n" "${t_d//[-x]/}"
  done
}
t_keys() {  # every key, through the three readers
  local t_k t_v t_rc
  for t_k in "${T_KEYS[@]}"; do
    printf 'source %s ' "$t_k"; ka_source "$t_k"
    printf 'get %s\n' "$t_k"; ka_get "$t_k" && t_rc=0 || t_rc=$?; printf 'get %s rc=%s\n' "$t_k" "$t_rc"
  done
  for t_k in "${T_KEYS[@]}"; do
    t_v=untouched; ka_val t_v "$t_k" && t_rc=0 || t_rc=$?; printf 'val %s rc=%s %q\n' "$t_k" "$t_rc" "$t_v"
  done
}
t_all() { t_state; t_keys; echo "after the reads"; t_state; }
NOTE
# many.sh <lib> <out dir> <list>: one bash, one ka_load an adapter. The list's lines: a name, a tab, a path.
cat > "$H/many.sh" <<'MANY'
. "$T_H/note.sh"; . "$T_KEYFILE"
t_out=$2; t_list=$3
{ . "$1"; echo "rc=$?"; } > "$t_out/first-source" 2>&1
while IFS=$'\t' read -r -u 8 t_name t_path; do
  KIT_ADAPTER=$t_path
  { ka_load; echo "load rc=$?"; t_all; } > "$t_out/$t_name" 2>&1
done 8< "$t_list"
MANY
# once.sh <lib> <setup>: a fresh bash, which sources the library with some shell options on, as the core's scripts do.
cat > "$H/once.sh" <<'ONCE'
. "$T_H/note.sh"; . "$T_KEYFILE"
t_opts() { printf 'options %s\n' "$-"; shopt; printf 'IFS %q LC_ALL %q\n' "$IFS" "${LC_ALL-unset}"; trap; umask; }
t_lib=$1; eval "$2"; set --
t_ex0=$(compgen -e); t_be=""; t_be=$(compgen -v); t_o0=$(t_opts)
. "$t_lib"
t_rc=$?; t_o1=$(t_opts); t_ex1=$(compgen -e); t_af=$(compgen -v)
set +eu; set +f; IFS=$' \t\n'; shopt -u nocasematch nullglob extglob
echo "sourced rc=$t_rc"
[[ "$t_o0" == "$t_o1" ]] && echo "options kept" || echo "options changed"
[[ "$t_ex0" == "$t_ex1" ]] && echo "exports kept" || echo "exports changed"
while IFS= read -r t_n; do
  [[ $'\n'"$t_be"$'\n' == *$'\n'"$t_n"$'\n'* ]] && continue
  case "$t_n" in t_*|KA_*|KA|_ka_*|KIT_DIR|CORE_HOME|CORE_VERSION|BASH_*|MAPFILE|PIPESTATUS|FUNCNAME|_) ;; *) echo "new variable $t_n" ;; esac
done <<<"$t_af"
t_types; t_all
ONCE
# again.sh <lib> <out dir> <scratch kit>: loads again and again in one bash while the world around it changes.
cat > "$H/again.sh" <<'AGAIN'
. "$T_H/note.sh"; . "$T_KEYFILE"
t_out=$2; t_d=$3; t_a="$t_d/kit/adapter.conf"; t_step=""
rm -rf "$t_d"; mkdir -p "$t_d/kit" "$t_d/two/kit" "$t_d/core/lib" "$t_d/three/kit"
t_step() { t_step=$1; }
t_note() { { ka_load; echo "load rc=$?"; t_all; } > "$t_out/$t_step" 2>&1; }
printf 'KIT_NAME=first\nREPO_CONFIG=a1\nREPO_CONFIG=a2\nNOPE=1\nbad one\nREQUIRED_TOOLS=t1\n' > "$t_a"
printf 'KIT_NAME=two\nVERIFY_CMD=@KIT@/v\n' > "$t_d/two/kit/adapter.conf"
printf 'kit_tool_hint() { echo hi; }\n' > "$t_d/two/kit/adapter.sh"
printf 'KIT_NAME=three\nVERIFY_CMD=@CORE@/v\n' > "$t_d/three/kit/adapter.conf"
touch -r "$t_a" "$t_d/stamp"
KIT_ADAPTER=$t_a
t_step 01-source; { . "$1"; echo "rc=$?"; t_all; } > "$t_out/$t_step" 2>&1
t_step 02-unchanged; t_note
t_step 03-same-size-and-time
  printf 'KIT_NAME=other\nREPO_CONFIG=b1\nVERIFY_CMD=b2\n\nNOPA=1\nbad two\nREQUIRED_TOOLS=t2\n' > "$t_a"; touch -r "$t_d/stamp" "$t_a"; t_note
t_step 04-appended; printf 'KIT_NAME=last\nREPO_CONFIG=b3' >> "$t_a"; t_note
t_step 05-adapter-sh-appears; printf 'kit_health() { :; }\n' > "$t_d/kit/adapter.sh"; t_note
t_step 06-adapter-sh-goes; rm "$t_d/kit/adapter.sh"; t_note
t_step 07-dirty-state
  KA[KIT_VERSION]=dirty KA_FROM[KIT_VERSION]=adapter KA_CACHE[KIT_NAME]=dirty KA_KIND[NOPE]=s KA_DEFAULT[SPECS_DIR]=dirty KA_DOC[NOPE]=d
  KA_FNS[kit_health]=1 KA_PROBED=1 KA_SH_FAIL=1 KA_TEXT=text KA_UNREAD=1 KA_ORDER+=(NOPE) KA_UNKNOWN+=(dirty) KA_BAD+=(dirty)
  KA_FILE=dirty KA_SH=dirty KIT_DIR=dirty; t_note
t_step 08-other-adapter; KIT_ADAPTER="$t_d/two/kit/adapter.conf"; t_note
t_step 09-back; KIT_ADAPTER=$t_a; t_note
t_step 10-replaced-by-rename; printf 'KIT_NAME=renamed\n' > "$t_d/new"; mv -f "$t_d/new" "$t_a"; t_note
t_step 11-unreadable; chmod 000 "$t_a"; t_note; chmod 644 "$t_a"
t_step 12-readable-again; t_note
t_step 13-relative-path; cd "$t_d/two" || exit 3; KIT_ADAPTER=kit/adapter.conf; t_note
t_step 14-relative-path-elsewhere; cd "$t_d/three" || exit 3; t_note
t_step 15-core-home-changed; t_home=$CORE_HOME; CORE_HOME="$t_d/core"; t_note
t_step 16-default-path; KIT_ADAPTER=""; t_note
t_step 17-default-path-unset; unset KIT_ADAPTER; t_note
t_step 18-core-home-back; CORE_HOME=$t_home; t_note
t_step 19-gone; KIT_ADAPTER=$t_a; rm "$t_a"; t_note
t_step 20-load-on-first-get
  printf 'KIT_NAME=lazy\n' > "$t_a"; unset KA_LOADED
  { ka_get KIT_NAME; echo "rc=$?"; t_all; } > "$t_out/$t_step" 2>&1
t_step 21-load-on-first-val
  printf 'KIT_NAME=lazier\n' > "$t_a"; unset KA_LOADED
  { ka_val t_v KIT_NAME; echo "rc=$? $t_v"; t_all; } > "$t_out/$t_step" 2>&1
t_step 22-no-load-on-a-later-get
  printf 'KIT_NAME=unseen\n' > "$t_a"
  { ka_get KIT_NAME; ka_get KIT_VERSION; t_all; } > "$t_out/$t_step" 2>&1
t_step 23-the-callers-own-variables
  t_names=(e key kind def doc f line n v l i k x s a r d val out inner REPLY item value row name default rest raw)
  for t_n in "${t_names[@]}"; do printf -v "$t_n" 'mine %s' "$t_n"; done
  { ka_load; ka_val t_v VERIFY_BIN; for t_n in "${t_names[@]}"; do printf '%s=%q\n' "$t_n" "${!t_n-unset}"; done; } > "$t_out/$t_step" 2>&1
t_step 24-the-callers-stdin
  { while IFS= read -r t_n; do printf 'line %s\n' "$t_n"; ka_load; done; } > "$t_out/$t_step" 2>&1 < <(printf '1\n2\n3\n')
t_step 25-unquote
  { for t_n in 'a # b' ' "a # b" ' "'a'" '"a\"b"' '"' "'" '"a' '' ' ' '#a' ' #a' $'a\t#b' $'"a"\r' '@KIT@/@CORE@' 'a\b' '""' '"a" # b'; do
      ka_unquote_to "$t_n"; printf '%q -> %q\n' "$t_n" "$KA_V"; printf '%q\n' "$(ka_unquote "$t_n")"; done; } > "$t_out/$t_step" 2>&1
AGAIN

mk_core() {  # mk_core <dir> [<file of rows for the table>]: a scratch core holding the live library and the reference
  local c=$1 rows=${2:-}
  mkdir -p "$c"; cp -R "$CORE/lib" "$CORE/VERSION" "$c/" || exit 2
  if [[ -n "$rows" ]]; then
    awk -v rows="$rows" '{ print } /^KA_KEYS=\($/ { while ((getline l < rows) > 0) print l }' "$CORE/lib/adapter.sh" > "$c/lib/adapter.sh"
  fi
  # shellcheck disable=SC2016  # the child expands these
  KIT_ADAPTER="$WORK/none" "$BASH" -c '. "$1" || exit 9; declare -p KA_KEYS' _ "$c/lib/adapter.sh" > "$c/table" || { echo "Bail out! lib/adapter.sh doesn't load" >&2; exit 2; }
  { cat "$H/ref-head" "$c/table" "$H/ref-body"; } > "$c/lib/adapter-ref.sh"
  # Only the names: this file must not touch KA_KEYS, which one check sets in the environment.
  "$BASH" -c '. "$1"; printf "T_KEYS=("; for e in "${KA_KEYS[@]}"; do printf "%q " "${e%%|*}"; done; echo "NO_SUCH_KEY kit_name)"' _ "$c/table" > "$c/keys.sh"
}
side() {  # side <live|ref> <core dir> <locale> <script> [args...]: runs one of the scripts above on one side
  local s=$1 c=$2 loc=$3 script=$4 lib=adapter.sh; shift 4
  [[ "$s" == live ]] || lib=adapter-ref.sh
  ( cd "$CW" && HOME="$WORK/home-$s" TMPDIR="$WORK/tmp-$s" LC_ALL="$loc" T_H="$H" T_KEYFILE="$c/keys.sh" \
      ${LIMIT[@]+"${LIMIT[@]}"} "$BASH" "$H/$script" "$c/lib/$lib" "$@" )
}
norm() { sed -E 's/^.*: line [0-9]+: //' "$1" | sort; }
same() {  # same <what> <live file> <reference's file>
  if [[ ! -s "$3" ]]; then out="the reference wrote nothing in $3"; bad "$1"; return; fi
  if cmp -s "$2" "$3"; then ok; return; fi
  out=$(diff <(norm "$3") <(norm "$2") 2>&1 | cut -c1-300)
  if [[ -z "$out" && -f "$2" ]]; then ok; else out="< the reference, > lib/adapter.sh now"$'\n'"$out"; bad "$1"; fi
}
both_many() {  # both_many <label> <core dir> <locale> <list>: every adapter of the list on both sides, one check each
  local lab=$1 c=$2 loc=$3 list=$4 o="$WORK/out/$1" name path l r
  mkdir -p "$o/live" "$o/ref"
  side live "$c" "$loc" many.sh "$o/live" "$list" > "$o/live.log" 2>&1 & l=$!
  side ref "$c" "$loc" many.sh "$o/ref" "$list" > "$o/ref.log" 2>&1 & r=$!
  rc=0; wait "$l" || rc=$?; out=$(head -n 20 "$o/live.log"); code "$lab: lib/adapter.sh gets through the list" 0
  rc=0; wait "$r" || rc=$?; out=$(head -n 20 "$o/ref.log"); code "$lab: the reference gets through the list" 0
  same "$lab: sourcing the file" "$o/live/first-source" "$o/ref/first-source"
  while IFS=$'\t' read -r name path; do same "$lab: $name ($path)" "$o/live/$name" "$o/ref/$name"; done < "$list"
}
both_once() {  # both_once <label> <core dir> <locale> <adapter> <setup> [VAR=value...]: a fresh bash; only the live side gets the VARs
  local lab=$1 c=$2 loc=$3 ad=$4 setup=$5 o="$WORK/once" lrc rrc; shift 5
  mkdir -p "$o"
  ( for v in "$@"; do export "${v?}"; done; KIT_ADAPTER=$ad side live "$c" "$loc" once.sh "$setup" ) > "$o/live" 2>&1; lrc=$?
  ( KIT_ADAPTER=$ad side ref "$c" "$loc" once.sh "$setup" ) > "$o/ref" 2>&1; rrc=$?
  same "$lab" "$o/live" "$o/ref"
  rc=$lrc out=$(head -n 20 "$o/live"); code "$lab: the exit code" "$rrc"
}

# ---- The adapters ----------------------------------------------------------------------------------------------------
FIX="$WORK/fix" LIST="$WORK/fixed.list"
: > "$LIST"
add() { printf '%s\t%s\n' "$1" "$2" >> "$LIST"; }  # add <name> <path>: the path goes on the list
fx() { mkdir -p "$FIX/$1/kit"; printf '%b' "$2" > "$FIX/$1/kit/adapter.conf"; add "$1" "$FIX/$1/kit/adapter.conf"; }  # fx <name> <text, %b>
mk_core "$WORK/core"
C="$WORK/core"
cp -R "$CORE/tests/mocks" "$WORK/mocks"
add mock-web "$WORK/mocks/web/kit/adapter.conf"
add mock-workspace "$WORK/mocks/workspace/kit/adapter.conf"
add none "$WORK/none/adapter.conf"
fx empty ''
fx comments '# a comment\n\n   \n\t# indented\n#KIT_NAME=no\n'
fx repeated 'KIT_NAME=one\nREPO_CONFIG=a\nREQUIRED_TOOLS=x\nKIT_NAME=two\nREPO_CONFIG=b\nREQUIRED_TOOLS=y\nREPO_CONFIG=a\nKIT_NAME=three\n'
fx unknown 'NOPE=1\nKIT_NAME=k\nNOPE=2\nALSO_NOT=\nKA_KEYS=x\nKIT_NAMES=y\nKIT_NAM=z\n'
fx bad-lines 'KIT_NAME\nkit_name=x\nexport KIT_NAME=x\nKIT_NAME =x\n1KEY=x\n=x\n_KEY=x\nKIT-NAME=x\nKIT_NAME+=x\nKIT_NAME[0]=x\n  two words\t\n'
fx indented '  KIT_NAME=a\n\tVERIFY_CMD=\tb  c \t\n   REPO_CONFIG=  d\n'
fx quotes 'KIT_NAME="a # b"  \nVERIFY_CMD='"'"' c # d '"'"'\nENABLE_HINT="say \\"hi\\" \\\\ now"\nSPECS_DIR="open\nBRANCH_PREFIX="\nVERIFY_STAMP='"'"'\nNOTIFY_CMD="a" # note\nUSER_LABEL=""\nREVIEW_UNIT="a" b "c"\nACTIONS_DIR='"'"'x\\"y'"'"'\n'
fx hashes 'KIT_NAME=a#b\nVERIFY_CMD=a # b # c\nENABLE_HINT=a\t# b\nSPECS_DIR=# all\nBRANCH_PREFIX= # all\nVERIFY_STAMP=#x\nREPO_CONFIG=a #\nREPO_CONFIG=b#\n'
fx bars 'KIT_NAME=a|b|c\nREPO_CONFIG=a|b\nREPO_CONFIG=|\nREQUIRED_TOOLS=x|y|z\nGUARD_PROD_RULES=l|re:a|b$|^c\n'
fx blank-values 'KIT_NAME=\nREPO_CONFIG=\nREQUIRED_TOOLS=\nVERIFY_CMD="   "\nWORKSPACE_REPOS=""\nWORKSPACE_REPOS=x\nWORKSPACE_REPOS=\nINSTALL_CODEX_RULES=\n'
fx references 'VERIFY_CMD={{KIT_NAME}}-v {{KIT_NAME}}\nKIT_NAME=k\nENABLE_MARKER={{SPECS_DIR}}/m\nREPO_CONFIG=pre-{{ENABLE_HINT}}\nREQUIRED_TOOLS={{REPO_CONFIG}}\nNOTIFY_CMD={{KIT_NAM}}\nRISK_REPORT_CMD={{kit}} {{}} {KIT_NAME}\nUSER_LABEL={{{KIT_NAME}}}\nACTIONS_DIR={{{{KIT_NAME}}}}\n'
fx reference-loops 'KIT_NAME={{KIT_NAME}}\nVERIFY_CMD={{VERIFY_BIN}}\nENABLE_MARKER={{REPO_CONFIG}}\nSPECS_DIR=ok\n'
fx reference-made-by-a-value 'KIT_NAME={{\nVERIFY_CMD={{KIT_NAME}}SPECS_DIR}}\nUSER_LABEL=a&b\\\\&\nNOTIFY_CMD={{USER_LABEL}}\n'
fx places 'VERIFY_CMD=@KIT@/v @CORE@/w @KIT@\nREPO_CONFIG=@KIT@@CORE@\nGUARD_HOOK="@KIT@/a b.sh"\nKIT_NAME=@kit@ @KIT @@KIT@@\n'
fx shell-text 'KIT_NAME=$(touch PWNED)\nVERIFY_CMD=`touch PWNED`\nENABLE_HINT=$HOME ~ * ? [a-z] \\n %%s ; touch PWNED\nREPO_CONFIG=*\nREPO_CONFIG=~/x\nKA[$(touch PWNED)]=x\n'
fx no-final-newline 'KIT_NAME=a\nREPO_CONFIG=last'
fx no-final-newline-bad 'KIT_NAME=a\nlast bad'
fx no-final-newline-comment 'KIT_NAME=a\n# last'
fx only-a-newline '\n'
fx crlf 'KIT_NAME=a\r\nVERIFY_CMD="b c"\r\n\r\n# c\r\nREPO_CONFIG=d # e\r\nREPO_CONFIG=f\r\nbad\r\nREQUIRED_TOOLS=\r\nSPECS_DIR=g\r'
fx inner-cr 'KIT_NAME=a\rb\nVERIFY_CMD=a\r# b\n\rREPO_CONFIG=c\nREPO_CONFIG=\r\nKIT\rNAME=x\n'
fx controls 'KIT_NAME=a\001b\033[0m\nVERIFY_CMD=\v\fa\v\f\nSPECS_DIR=a\v#b\nREPO_CONFIG=\177\n'
fx nul 'KIT_NAME=a\0000b\nREPO_CONFIG=\0000\n\0000\nVER\0000IFY_CMD=c\nREPO_CONFIG=d\0000\nSPECS_DIR=e\0000'
fx utf8 'KIT_NAME=\0303\0251t\0303\0251\nVERIFY_CMD=\0342\0200\0203a\0342\0200\0203# b\nSPECS_DIR=\0302\0240a\0302\0240\nKIT_NAM\0303\0211=x\n\0342\0200\0203REPO_CONFIG=em\n\0342\0200\0203\n'
fx not-utf8 'KIT_NAME=a\0377b\n\0377KIT_NAME=c\nREPO_CONFIG=\0303\nREPO_CONFIG=\0351 # x\nVERIFY_CMD="\0377"\n\0377\nSPECS_DIR=\0342\0200\n'
fx byte-order-mark '\0357\0273\0277KIT_NAME=a\nVERIFY_CMD=b\n'
long=""; for ((i = 0; i < 300; i++)); do long+="PROTECTED_PATHS=path/$i/*\nVALUE_RULES=l$i|a b\nKIT_VERSION=$i\nUNKNOWN_$i=x\n"; done
fx long "$long"
# Odd places: each holds the same adapter, whose values name its own directory.
placed='KIT_NAME=p\nVERIFY_CMD=@KIT@/v\nGUARD_HOOK=@KIT@/g|@CORE@\nREPO_CONFIG={{VERIFY_CMD}}\n'
fx 'with-adapter-sh' "$placed"; printf 'kit_health() { :; }\n' > "$FIX/with-adapter-sh/kit/adapter.sh"
fx 'adapter-sh-is-a-directory' "$placed"; mkdir "$FIX/adapter-sh-is-a-directory/kit/adapter.sh"
n=0; for d in 'a b' 'a&b' 'a*[b]?' 'a\b' 'a$(x)`y`' "a'\"b" 'a@CORE@b' 'a@KIT@b' 'a{{KIT_NAME}}b' $'\303\251' $'a\377b' '#a #b'; do
  n=$((n + 1)); mkdir -p "$FIX/odd/$d/kit"; printf '%b' "$placed" > "$FIX/odd/$d/kit/adapter.conf"; add "odd-directory-$n" "$FIX/odd/$d/kit/adapter.conf"
done
mkdir -p "$WORK/links/kit" "$FIX/a-directory/kit/adapter.conf" "$FIX/locked/kit" "$FIX/locked-directory/kit"
ln -s "$FIX/with-adapter-sh/kit/adapter.conf" "$WORK/links/kit/adapter.conf"; add a-link "$WORK/links/kit/adapter.conf"
ln -s "$WORK/nowhere" "$WORK/links/kit/dangling.conf"; add a-dangling-link "$WORK/links/kit/dangling.conf"
add a-directory "$FIX/a-directory/kit/adapter.conf"
mkfifo "$WORK/links/kit/pipe.conf"; add a-pipe "$WORK/links/kit/pipe.conf"
add a-device /dev/null
add a-relative-path ../fix/quotes/kit/adapter.conf
add dots "$FIX/quotes/kit/../../hashes/./kit//adapter.conf"
add a-missing-relative-path kit/adapter.conf
printf '%b' "$placed" > "$FIX/locked/kit/adapter.conf"; chmod 000 "$FIX/locked/kit/adapter.conf"; add unreadable "$FIX/locked/kit/adapter.conf"
printf '%b' "$placed" > "$FIX/locked-directory/kit/adapter.conf"; chmod 000 "$FIX/locked-directory/kit"; add unreadable-directory "$FIX/locked-directory/kit/adapter.conf"

# The random ones. An adapter's text depends on its seed and on the key table only.
mapfile -t KEYS < <("$BASH" -c '. "$1"; printf "%s\n" "${T_KEYS[@]}"' _ "$C/keys.sh")
NKEYS=$((${#KEYS[@]} - 2)) LINKED=(KIT_NAME VERIFY_CMD ENABLE_MARKER VERIFY_BIN ENABLE_HINT REPO_CONFIG SPECS_DIR REQUIRED_TOOLS)
ATOMS=(x main 'a b' ' ' '  ' '\t' '\r' '\v' '#' ' #' ' # c' '\t#' '"' "'" '\\"' "\\\\\\\\" '|' '||' '{{' '}}' '{' '@KIT@' '@CORE@' '@KI' '$(touch PWNED)' '`id`'
  '$HOME' '*' '&' '~' '=' '%s' '\\n' '\0303\0251' '\0342\0200\0203' '\0302\0240' '\0377' '\0303' '\0000')
G=""
r() { G=$((RANDOM % $1)); }
rkey() { r 10; if (( G < 5 )); then r "${#LINKED[@]}"; G=${LINKED[G]}; else r "$NKEYS"; G=${KEYS[G]}; fi; }
rvalue() {  # G: a value of 0 to 6 atoms, sometimes inside quotes
  local v="" n i q=""
  r 7; n=$G
  for ((i = 0; i < n; i++)); do r 6; if (( G == 0 )); then rkey; v+="{{$G}}"; else r "${#ATOMS[@]}"; v+=${ATOMS[G]}; fi; done
  r 6; case $G in 0) q='"' ;; 1) q="'" ;; esac
  G=$q$v$q
}
radapter() {  # radapter <seed> <file>
  local t="" n i k eol='\n'
  RANDOM=$1
  r 8; (( G > 0 )) || eol='\r\n'
  r 14; n=$((G + 1))
  for ((i = 0; i < n; i++)); do
    r 20; k=$G
    case $k in
      0) t+='# a comment' ;; 1) rvalue; t+=$G ;; 2) ;; 3) rvalue; t+="NOT_A_KEY$k=$G" ;; 4) rkey; t+="$G = x" ;; 5) rkey; t+="export $G=x" ;;
      6) rkey; t+="$G" ;; 7) rkey; t+=" \t$G="; rvalue; t+=$G ;; *) rkey; t+="$G="; rvalue; t+=$G ;;
    esac
    (( i < n - 1 )) && t+=$eol
  done
  r 3; (( G == 0 )) || t+=$eol
  printf '%b' "$t" > "$2"
}
RLIST="$WORK/random.list"; mkdir -p "$WORK/random/kit"
for ((i = 0; i < COUNT; i++)); do
  s=$((SEED + i)); radapter "$s" "$WORK/random/kit/$s.conf"
  printf 'seed-%s\t%s\n' "$s" "$WORK/random/kit/$s.conf" >> "$RLIST"
done
echo "# random adapters: seeds $SEED to $((SEED + COUNT - 1)) (SPEED_SEED=<seed> SPEED_COUNT=1 runs one)"
prints() { find "$WORK/mocks" "$FIX" "$WORK/random" "$C" -type f -exec cksum {} + 2>/dev/null | sort; find "$WORK/mocks" "$FIX" "$WORK/random" "$C" 2>/dev/null | sort; }
before=$(prints)

# ---- One process, many adapters --------------------------------------------------------------------------------------
both_many fixed-C "$C" C "$LIST"
both_many random-C "$C" C "$RLIST"
if [[ -n "$utf8" ]]; then
  both_many fixed-utf8 "$C" "$utf8" "$LIST"
  both_many random-utf8 "$C" "$utf8" "$RLIST"
else echo "# no UTF-8 locale on this machine: the UTF-8 half is NOT RUN"; fi

# The comparison means something: the reference's notes are whole, and the adapters reach each part of ka_load.
R="$WORK/out/fixed-C/ref"
eq "the reference notes every key of the table" "$(grep -c '^KA_ORDER\[' "$R/none")" "$((NKEYS * 2))"
eq "the reference reads every key and two that aren't" "$(grep -c '^get .* rc=' "$R/none")" "$((NKEYS + 2))"
for p in '^KA_UNKNOWN\[0\]=NOPE$' '^KA_BAD\[0\]=line' 'refers to itself$' 'no adapter key NO_SUCH_KEY$' "^KA\\[.*\\]=.*\\\\r" '^KA_SH=/' '^KIT_DIR=/'; do
  if grep -rqE -- "$p" "$R"; then ok; else out=""; bad "fixture: some fixed adapter gives /$p/"; fi
done
if (( COUNT >= 100 )); then
  for p in '^KA_UNKNOWN\[1\]=' '^KA_BAD\[1\]=' 'refers to itself$' 'no adapter key' "^KA\\[.*\\]=.*\\\\n" '^KA\[.*\]=.*PWNED'; do
    if grep -rqE -- "$p" "$WORK/out/random-C/ref"; then ok; else out=""; bad "fixture: some random adapter gives /$p/"; fi
  done
fi
# A few answers written out by hand, so the two sides can't be wrong together.
L="$WORK/out/fixed-C/live"
lit() { if grep -qxF -- "$3" "$L/$2"; then ok; else out=$(grep -F -- "${3%%=*}" "$L/$2" | head -n 5); bad "$1 (wanted: $3)"; fi; }
lit "one value: the last line wins" repeated 'KA[KIT_NAME]=three'
lit "a list: its lines add up" repeated "KA[REPO_CONFIG]=\$'a\\nb\\na'"
lit "an unknown key is noted, not taken" unknown 'KA_UNKNOWN[0]=NOPE'
lit "a bad line is noted with its number" no-final-newline-bad 'KA_BAD[0]=line\ 2:\ last\ bad'
lit "a carriage return at the end goes" crlf 'KA[KIT_NAME]=a'
lit "a carriage return after a quoted value goes" crlf 'KA[VERIFY_CMD]=b\ c'
lit "a NUL byte is dropped" nul 'KA[KIT_NAME]=ab'
lit "a comment after a value goes" hashes 'KA[VERIFY_CMD]=a'
lit "text that looks like shell stays text" shell-text 'KA[KIT_NAME]=\$\(touch\ PWNED\)'
lit "an unreadable adapter is still the adapter" unreadable "KA_FILE=$FIX/locked/kit/adapter.conf"
if [[ -r "$FIX/locked/kit/adapter.conf" ]]; then echo "# this user reads a file with mode 000: an unreadable adapter is NOT TESTED"
else
  lit "an unreadable adapter gives the defaults" unreadable 'KA: 0'
  if grep -q 'Permission denied$' "$L/unreadable"; then ok; else out=$(head -n 5 "$L/unreadable"); bad "an unreadable adapter gives bash's own error"; fi
fi

# ---- A fresh process: how the core's scripts load it ------------------------------------------------------------------
EVERY="$FIX/every/kit/adapter.conf"; mkdir -p "$FIX/every/kit"
for f in repeated unknown bad-lines indented quotes hashes blank-values references places crlf utf8 not-utf8 no-final-newline; do cat "$FIX/$f/kit/adapter.conf"; echo; done > "$EVERY"
before=$(prints)
for a in "$WORK/mocks/web/kit/adapter.conf" "$WORK/mocks/workspace/kit/adapter.conf" "$WORK/none" "$EVERY" "$FIX/locked/kit/adapter.conf"; do
  w=${a#"$WORK/"}
  both_once "fresh, as it is: $w" "$C" C "$a" :
  both_once "fresh, set -uo pipefail: $w" "$C" "${utf8:-C}" "$a" 'set -uo pipefail'
  both_once "fresh, set -euo pipefail: $w" "$C" C "$a" 'set -euo pipefail'
done
for m in 'set -f' "IFS=" "IFS=:=|a" "IFS=\$'\\n'" 'shopt -s nullglob extglob' 'shopt -s nocasematch' 'shopt -s lastpipe; set +m'; do
  both_once "fresh, $m" "$C" "${utf8:-C}" "$EVERY" "$m"
done

# ---- R13: nothing comes from the environment --------------------------------------------------------------------------
# Every name the live file holds after a load, and every name its text reads or sets, so a variable that the faster load
# adds is covered without being listed here. Left out: the documented inputs, and what bash itself owns.
mapfile -t names < <({
  grep -oE '[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=' "$C/lib/adapter.sh" | sed -E 's/[^A-Za-z0-9_].*//'
  grep -oE '\$\{?[#!]?[A-Za-z_][A-Za-z0-9_]*' "$C/lib/adapter.sh" | sed -E 's/^[^A-Za-z_]+//'
  grep -oiE '_*ka_[A-Za-z0-9_]*' "$C/lib/adapter.sh"
  KIT_ADAPTER="$WORK/none" "$BASH" -c '. "$1"; compgen -v' _ "$C/lib/adapter.sh" | grep -iE '^_*ka(_|$)'
  printf '%s\n' key kind def doc e f line n v
} | sort -u | grep -vxE 'CORE_HOME|KIT_ADAPTER|KIT_ROOT|MAIN|HOME|PWD|OLDPWD|PATH|IFS|TMPDIR|LANG|LC_.*|BASH.*|SHELLOPTS|PIPESTATUS|FUNCNAME|RANDOM|UID|EUID|PPID|_|[A-Z]' )
if (( ${#names[@]} > 20 )); then ok; else out="${names[*]}"; bad "fixture: the names to set in the environment"; fi
for p in KA KA_KEYS KA_KIND KA_DEFAULT KA_ORDER KA_CACHE KA_LOADED KA_FILE KIT_DIR key line; do
  if printf '%s\n' "${names[@]}" | grep -xF -- "$p" >/dev/null; then ok; else out="${names[*]}"; bad "fixture: $p is set in the environment"; fi
done
n=0; for value in 1 '' "$FIX/quotes/kit/adapter.conf" 'KIT_NAME|s|evil|from the environment' 'KIT_NAME=evil' '([KIT_NAME]="evil" [0]="KIT_NAME")' 'x[$(touch PWNED)]'; do
  n=$((n + 1)); vars=(); for v in "${names[@]}"; do vars+=("$v=$value"); done
  for a in "$WORK/mocks/web/kit/adapter.conf" "$WORK/none"; do
    both_once "every name set to '$value' in the environment: ${a#"$WORK/"}" "$C" C "$a" 'set -uo pipefail' "${vars[@]}"
  done
done

# ---- One process, one adapter that changes -----------------------------------------------------------------------------
mkdir -p "$WORK/out/again/live" "$WORK/out/again/ref"
for s in live ref; do
  rc=0; side "$s" "$C" C again.sh "$WORK/out/again/$s" "$WORK/changing" > "$WORK/out/again/$s.log" 2>&1 || rc=$?
  out=$(head -n 20 "$WORK/out/again/$s.log"); code "a changing adapter, $s side: the script gets through" 0
done
for f in "$WORK/out/again/ref"/*; do same "a changing adapter: ${f##*/}" "$WORK/out/again/live/${f##*/}" "$f"; done
eq "a changing adapter: every step is there" "$(find "$WORK/out/again/ref" -type f | wc -l | tr -d ' ')" 25
L="$WORK/out/again/live"
lit "the second load reads the new file, though its size and time are the old ones" 03-same-size-and-time 'KA[KIT_NAME]=other'
lit "and its list starts again" 03-same-size-and-time 'KA[REPO_CONFIG]=b1'
lit "a file that goes leaves the defaults" 19-gone 'KA: 0'
lit "a get after the load doesn't read the file again" 22-no-load-on-a-later-get 'lazier'

# ---- A table with other rows: nothing about today's keys is written into the code --------------------------------------
cat > "$WORK/rows" <<'ROWS'
  "T_BARS|s|a|b||c|a default with bars"
  "T_LIST|l|{{T_BARS}}|x y||  |z|a list with empty items"
  "T_ADD|a|@CORE@/x|{{T_LIST}}|@KIT@/y|its doc has = and {{T_BARS}} and # in it"
  "T_NODOC|s|v|"
  "T_EMPTY|a||"
  "T_SPACES|s|  # a  |kept as it is"
  "T_ODD|s|\$(x) \`y\` \\n %s & * \"q\" 'r'|odd text"
  "T_MISSING|s|{{NO_SUCH}}|names no key"
  "T_LOOP_A|s|{{T_LOOP_B}}|a loop"
  "T_LOOP_B|l|{{T_LOOP_A}}|a loop"
ROWS
mk_core "$WORK/core2" "$WORK/rows"
eq "fixture: the other rows are in the table" "$(grep -cE '^get T_[A-Z_]+ rc=' <(KIT_ADAPTER="$WORK/none" side ref "$WORK/core2" C once.sh : 2>&1))" 10
fx other-rows 'T_BARS=@KIT@|q\nT_LIST=one\nT_ADD=two\nT_LIST={{T_BARS}}\nT_ADD=three\nT_NODOC="# n"\nT_LOOP_B=cut\nT_EMPTY=\nT_ODD=\n'
{ sed -n 1,6p "$LIST"; tail -n 1 "$LIST"; } > "$WORK/other.list"
both_many other-table "$WORK/core2" C "$WORK/other.list"

# ---- R13: nothing is left on disk, and nothing in an adapter runs --------------------------------------------------------
rm -rf "$FIX/other-rows"
out=$(find "$WORK/home-live" "$WORK/tmp-live" -mindepth 1); eq "loading leaves no file in HOME or TMPDIR" "$out" ""
out=$(diff <(printf '%s\n' "$before") <(prints)); eq "loading changes nothing in the kit or the core" "$out" ""
out=$(find "$CW" -mindepth 1); eq "nothing in an adapter or the environment runs" "$out" ""
chmod 755 "$FIX/locked-directory/kit"  # or finish can't remove $WORK
finish
