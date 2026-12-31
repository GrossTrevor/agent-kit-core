#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and stub scripts meant literally
# core-0-10-0-ideas review r1, F1: `kit-status backlog note` refuses a text with a NUL byte (R2, R3), on both mocks.
# A NUL can hide a heading from the check, which redaction then uncovers, and as the last byte it glues the note to the
# next heading. Each refusal has an allowed twin without the NUL. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW GIT_DIR GIT_WORK_TREE XDG_STATE_HOME
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED SPECS_TRACKED AGENT_ISOLATION CLAUDE_PROJECT_DIR IDENTIFIER_PATTERNS
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" TZ=UTC
KS="$CORE/bin/kit-status"
DAY=2026-12-31 NOW=2026-12-31T09:00:00Z
RTR=$(command -v tr) RWC=$(command -v wc)

fresh() {  # fresh <mock>: a kit-enabled repo (web) or workspace
  M=$1 C="$WORK/$1"
  mkdir -p "$C/stub" || exit 2
  A="$CORE/tests/mocks/$M/kit/adapter.conf"
  if [[ "$M" == web ]]; then
    P="$C/webapp" SPECS=docs/specs CONF=.kit/mock.conf; new_git "$P"
    printf '.agent/\n' >> "$P/.git/info/exclude"
  else P="$C/root" SPECS=specs CONF=.wskit/kit.conf; new_git "$P/src/pkga"; fi
  mkdir -p "$P/$SPECS" "$P/${CONF%/*}"; printf 'BASE_BRANCH=main\n' > "$P/$CONF"
  BL="$P/$SPECS/backlog.md" LOCK="$P/.agent/status/.lock" T="$C/text.md"
  XPATH=$PATH
}
entry() {  # entry <n> <kind>
  printf '### B-%s: Synthetic entry %s\n- **Kind:** %s · **Size:** M · **Target:** none\n' "$1" "$1" "$2"
  printf -- '- **Status:** open · **Filed:** 2026-12-01\n- **Source:** none\n- **Revisit when:** none\n'
}
# B-1 is a kit-issue and B-2 an idea. $1 is what stands between them: an empty line, or nothing.
backlog() {
  GAP=${1-$'\n'}
  { printf '# Backlog\n\n'; entry 1 kit-issue; printf '%s' "$GAP"; entry 2 idea; } > "$BL" || exit 2
  cp "$BL" "$C/old" || exit 2
}
noted() {  # noted <1|2>: the old file with $T's text as a note on that entry, in $C/want
  { printf '# Backlog\n\n'; entry 1 kit-issue
    if [[ "$1" == 1 ]]; then printf '\n**Note, %s:**\n\n' "$DAY"; cat "$T"; fi
    printf '%s' "$GAP"; entry 2 idea
    if [[ "$1" == 2 ]]; then printf '\n**Note, %s:**\n\n' "$DAY"; cat "$T"; fi
  } > "$C/want"
}
ks() {
  (cd "$P" && env PATH="$XPATH" KIT_ADAPTER="$A" KIT_STATUS_NOW="$NOW" timeout 120 "$KS" "$@") > "$C/so" 2> "$C/se" </dev/null; rc=$?
  so=$(cat "$C/so"); out=$(cat "$C/so" "$C/se")
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
same() {  # same <label> <wanted file>
  if cmp -s "$2" "$BL"; then ok; else out=$(diff -a "$2" "$BL" 2>&1); bad "$1 (< wanted, > got)"; fi
}
unlocked() { if [[ -e "$LOCK" || -L "$LOCK" ]]; then out="left: $LOCK"; bad "$1: no lock is left"; rm -f "$LOCK"; else ok; fi; }
refused() {  # refused <label> <pattern of the reason> <args after note...>
  local l="$M: $1" why=$2; shift 2
  ks backlog note "$@"; code "$l: it is refused" 2; has "$l: it says why" "$why"
  eq "$l: no success line" "$so" ""; same "$l: the file is as it was" "$C/old"; unlocked "$l"
}
accepted() {  # accepted <label> <1|2>: $T is noted on that entry
  local l="$M: $1"
  ks backlog note "B-$2" --text-file "$T"; code "$l: it is accepted" 0
  noted "$2"; same "$l: the file" "$C/want"; unlocked "$l"
}
pair() {  # pair <label> <1|2> <gap> <format with a NUL> <format of the twin> [<reason>]
  backlog "$3"
  # shellcheck disable=SC2059  # the formats are the fixtures, with their escapes
  printf "$4" > "$T"
  refused "$1" "${6:-text: holds a NUL byte}" "B-$2" --text-file "$T"
  # shellcheck disable=SC2059
  printf "$5" > "$T"
  accepted "$1, twin" "$2"
}

nul_cases() {
  local n
  for n in 1 2; do
    pair "a hidden heading on B-$n" "$n" $'\n' 'found\n##\0# B-900: made up\n- not an entry\n' 'found\n## # B-900: made up\n- not an entry\n'
    pair "a NUL last, the next heading right after, B-1" 1 '' 'found\0' 'found\n'
    pair "a NUL first on B-$n" "$n" $'\n' '\0found\n' 'found\n'
    pair "a NUL in the middle on B-$n" "$n" $'\n' 'fo\0und\n' 'found\n'
    # Some greps see no character in a lone NUL, so the earlier check refuses it first
    pair "a NUL alone on B-$n" "$n" $'\n' '\0' 'x\n' 'text: (is empty|holds a NUL byte)'
  done
  backlog; printf 'fo\0und\n' > "$T"
  refused "a NUL and a bad --by: the NUL is named" 'text: holds a NUL byte' B-1 --text-file "$T" --by $'a\nb'
  has "$M: a NUL and a bad --by: so is --by" 'by: must be one line'
  mkdir -p "${LOCK%/*}"; echo 'someone else' > "$LOCK"
  ks backlog note B-1 --text-file "$T"; code "$M: a held lock: still refused" 2
  has "$M: a held lock: the NUL is found before the lock" 'text: holds a NUL byte'
  eq "$M: a held lock: it stays" "$(cat "$LOCK" 2>&1)" 'someone else'
  rm -f "$LOCK"
}

other_bytes() {
  local n
  for n in 1 2; do
    backlog; printf 'caf\303\251 \342\234\223 \346\227\245\n' > "$T"; accepted "UTF-8 on B-$n" "$n"
    backlog; printf 'a line\r\n' > "$T"; accepted "a carriage return at the end on B-$n" "$n"
    backlog; printf 'not UTF-8: \351\n' > "$T"; accepted "a Latin-1 byte on B-$n" "$n"
  done
}

one_reason() {  # one_reason <label> <args after note...>: a text already at fault gets no second line about it
  local l="$M: $1"; shift
  ks backlog note "$@"; code "$l: it is refused" 2
  eq "$l: one reason" "$(grep -c '^  - ' "$C/se")" 1
}
already() {
  backlog; printf 'fo\0und\n' > "$T"; mkdir -p "$C/folder"
  one_reason "a missing file" B-1 --text-file "$C/none.md"
  one_reason "a folder" B-1 --text-file "$C/folder"
  one_reason "both ways" B-1 --text x --text-file "$T"
  one_reason "no text" B-1
}

broken_tools() {
  local t n real
  backlog; printf 'found\n' > "$T"
  # The stubs fail only the calls the check makes, so a refusal comes from it
  for t in tr:1 wc:1 wc:2; do
    n=${t#*:} t=${t%:*}
    if [[ "$t" == tr ]]; then real=$RTR; else real=$RWC; fi
    rm -f "$C/n" "$C/stub/tr" "$C/stub/wc"
    printf '%s\n' '#!/usr/bin/env bash' \
      "if [[ \"\$1\" == '$([[ $t == tr ]] && echo -d || echo -c)' && ( '$t' != tr || \"\$2\" == '\\000' ) ]]; then" \
      "  k=0; [[ ! -e '$C/n' ]] || k=\$(< '$C/n'); k=\$((k + 1)); echo \"\$k\" > '$C/n'" \
      "  [[ \$k != $n ]] || { echo '$t: synthetic failure' >&2; exit 1; }" 'fi' "exec '$real' \"\$@\"" > "$C/stub/$t"
    chmod +x "$C/stub/$t"
    XPATH="$C/stub:$PATH"
    refused "$t fails at call $n" "text: can't read" B-1 --text-file "$T"
    eq "$M: $t fails at call $n: one reason" "$(grep -c '^  - ' "$C/se")" 1
    XPATH=$PATH
    accepted "$t fails at call $n, twin without the stub" 1
    backlog
  done
}

# Known limit: add still takes a NUL byte, as on 0.9.1, since its output must not change (R20). Only its exit and message
# are held.
add_as_before() {
  local k
  for k in idea kit-issue; do
    backlog; printf 'fo\0und\n' > "$T"
    ks backlog add --kind "$k" --title "Synthetic $k" --text-file "$T"; code "$M: add, $k: a NUL is taken" 0
    # stdout only: bash's own warning about the NUL differs between versions
    eq "$M: add, $k: its message" "$so" "B-3 added to $SPECS/backlog.md"
  done
}

for mock in web workspace; do
  fresh "$mock"
  nul_cases
  other_bytes
  already
  broken_tools
  add_as_before
done
finish
