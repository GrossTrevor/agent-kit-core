#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # briefs hold literal backticks and $(...), never expanded by the shell
# core-0-10-0-briefs T1: `kit-info brief template` and `kit-info brief check <file>` (R1-R7, R15).
#   - R1: six level 2 headings in order, one placeholder line each, the same bytes everywhere.
#   - R2, R3: a filled brief is silent (exit 0); each part missing, twice, blank or left as the template has it gives
#     exactly its one line (exit 1). The words are design.md's ("The check").
#   - R4: what can't be read whole is exit 2, stdout empty; so is a failed awk and a template that is gone or short.
#   - R5: fences and headings. R7: nothing written, and no text of the brief in any output.
#   - R6 [PROPERTY]: fixed seed, printed on a failure; BRIEF_CHECK_SEED overrides it.
# The template's wording isn't pinned: its placeholders are read from the command's own output.
# Every exit 2 case also wants a message other than "unknown command: brief", or a kit-info without the verb passes it.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WSP="$CORE/tests/mocks/workspace/kit/adapter.conf"
D="$WORK/briefs"
mkdir -p "$D" "$WORK/plain" || exit 2
cd "$WORK/plain" || exit 2
export KIT_ADAPTER="$WEB"

PARTS=(Objective Read Owns Verify "Stop when" Report)
FENCE='```'
CR=$'\r' TAB=$'\t' NL=$'\n'

# ---- helpers ---------------------------------------------------------------------------------------------------
so="" se=""
br() {  # br <args...>: `kit-info brief <args>`; stdout in $so, stderr in $se, both in $out, the exit in $rc
  so=$(timeout 30 "$KI" brief "$@" < /dev/null 2> "$WORK/stderr"); rc=$?
  se=$(cat "$WORK/stderr")
  out="$so$se"
}
passes() {  # passes <label> <file>
  br check "$2"
  code "$1: exits 0" 0
  eq "$1: prints nothing" "$out" ""
}
probs() {  # probs <label> <file> <lines>: exit 1 and exactly these lines
  br check "$2"
  code "$1: exits 1" 1
  eq "$1: one line for each problem" "$out" "$3"
}
refuses() {  # refuses <label> <args...>: exit 2, a reason on stderr only
  local label=$1; shift
  br "$@"
  code "$label: exits 2" 2
  eq "$label: nothing on stdout" "$so" ""
  if [[ -n "$se" && "$se" != *"unknown command: brief"* ]]; then ok; else out=$se; bad "$label: says why on stderr"; fi
}

declare -A HEAD BODY
ORDER=()
reset() {  # a brief with all six parts filled in
  local p
  ORDER=("${PARTS[@]}")
  for p in "${PARTS[@]}"; do HEAD[$p]="## $p"; BODY[$p]="What to know about this, in one line."; done
}
write() {  # write <name>: the brief as $F
  local p
  F="$D/$1.md"
  {
    printf '# Brief: T9 implementer\n'
    for p in "${ORDER[@]}"; do printf '\n%s\n%s\n' "${HEAD[$p]}" "${BODY[$p]}"; done
  } > "$F" || exit 2
}
without() {  # without <part>: ORDER loses it
  local p keep=()
  for p in "${ORDER[@]}"; do [[ "$p" == "$1" ]] || keep+=("$p"); done
  ORDER=("${keep[@]}")
}

# ---- R1: the template -------------------------------------------------------------------------------------------
declare -A HOLD
for p in "${PARTS[@]}"; do HOLD[$p]=""; done
br template
code "template: exits 0" 0
eq "template: nothing on stderr" "$se" ""
tpl=$so
eq "template: the six parts in order, and no other level 2 heading" "$(grep '^## ' <<<"$tpl")" "$(printf '## %s\n' "${PARTS[@]}")"
part=""
while IFS= read -r l; do
  case "$l" in
    '## '*) part=${l#'## '} ;;
    '<'*'>') if [[ -n "$part" && -z "${HOLD[$part]:-}" ]]; then HOLD[$part]=$l; else HOLD[extra]=$l; fi ;;
  esac
done <<<"$tpl"
for p in "${PARTS[@]}"; do
  if [[ -n "${HOLD[$p]}" ]]; then ok; else out=$tpl; bad "template: $p has a placeholder line"; fi
done
eq "template: one placeholder line a part" "${HOLD[extra]:-}" ""
"$KI" brief template > "$WORK/tpl.web" 2>/dev/null
if cmp -s "$WORK/tpl.web" "$CORE/templates/agent-brief.md"; then ok; else out=""; bad "template: prints templates/agent-brief.md as it is"; fi
new_git "$WORK/repo"
for where in "$WORK/repo" "$WORK/plain"; do
  for a in "$WEB" "$WSP" "$WORK/none/adapter.conf"; do
    (cd "$where" && KIT_ADAPTER="$a" "$KI" brief template) > "$WORK/tpl.other" 2>&1
    if [[ -s "$WORK/tpl.other" ]] && grep -q '^## Objective$' "$WORK/tpl.other" && cmp -s "$WORK/tpl.web" "$WORK/tpl.other"; then ok
    else out=$(cat "$WORK/tpl.other"); bad "template: the same bytes in ${where##*/} with ${a#"$CORE/"}"; fi
  done
done

# ---- R2, R3: each part, on both mocks ---------------------------------------------------------------------------
for a in "$WEB" "$WSP"; do
  export KIT_ADAPTER="$a"
  m=${a%/kit/adapter.conf}; m=${m##*/}
  reset; write full; passes "$m: a filled brief" "$F"
  for p in "${PARTS[@]}"; do
    reset; without "$p"; write missing
    probs "$m: $p missing" "$F" "$p: missing"
    reset; ORDER+=("$p"); write twice
    probs "$m: $p twice" "$F" "$p: appears twice"
    reset; BODY[$p]=""; write blank
    probs "$m: $p blank" "$F" "$p: empty"
    reset; BODY[$p]=${HOLD[$p]}; write placeholder
    probs "$m: $p left as the template has it" "$F" "$p: still the template's placeholder"
  done
done
export KIT_ADAPTER="$WEB"

printf '%s\n' "$tpl" > "$D/untouched.md"
probs "the template untouched" "$D/untouched.md" "$(printf "%s: still the template's placeholder\n" "${PARTS[@]}")"
while IFS= read -r l; do
  case "$l" in '<'*'>') printf 'Filled in.\n' ;; *) printf '%s\n' "$l" ;; esac
done <<<"$tpl" > "$D/filled.md"
passes "the template with its six lines filled in" "$D/filled.md"

printf '\n\n' > "$D/blank-lines.md"
probs "a file of blank lines" "$D/blank-lines.md" "$(printf '%s: missing\n' "${PARTS[@]}")"
reset; ORDER=(Report Verify Owns Read Objective); BODY[Report]="" BODY[Verify]=${HOLD[Verify]} BODY[Read]=""
ORDER+=(Objective); write mixed
probs "several problems come in the template's order, not the file's" "$F" \
  "Objective: appears twice${NL}Read: empty${NL}Verify: still the template's placeholder${NL}Stop when: missing${NL}Report: empty"
reset; ORDER=(Report "Stop when" Verify Owns Read Objective); write reversed
passes "the parts in another order" "$F"

reset; ORDER+=(Read Read); write thrice
probs "a part three times is one line" "$F" "Read: appears twice"
reset; write twice-blank; printf '\n## Read\n\n' >> "$F"
br check "$F"; code "twice, one copy blank: exits 1" 1
eq "twice, one copy blank: both lines" "$(sort <<<"$out")" "Read: appears twice${NL}Read: empty"

# ---- placeholders -----------------------------------------------------------------------------------------------
reset; BODY[Owns]="lib/example.sh$NL${HOLD[Owns]}"; write beside
probs "a placeholder beside real text" "$F" "Owns: still the template's placeholder"
reset; BODY[Owns]="${HOLD[Owns]}${NL}lib/example.sh$NL${HOLD[Owns]}"; write hold-twice
probs "the same placeholder twice is one line" "$F" "Owns: still the template's placeholder"
reset; BODY[Report]="A summary.$NL${HOLD[Objective]}"; write elsewhere
probs "another part's placeholder names the part that holds it" "$F" "Report: still the template's placeholder"
reset; BODY[Verify]="Run this.$NL$FENCE$NL${HOLD[Verify]}$NL$FENCE"; write hold-fenced
probs "a placeholder in a fence" "$F" "Verify: still the template's placeholder"
reset; BODY[Read]="<slug>" BODY[Owns]="<div>text</div>" BODY[Verify]="The template says: ${HOLD[Verify]} and this fills it."; write tags
passes "a line in angle brackets that isn't the template's, and a placeholder inside a longer line" "$F"

# ---- headings ---------------------------------------------------------------------------------------------------
reset
HEAD[Objective]="## OBJECTIVE" HEAD[Read]="## read" HEAD[Owns]="## Owns   " HEAD[Verify]="## Verify$TAB"
HEAD["Stop when"]="## stop When" HEAD[Report]="## Report$CR"; write spelling
passes "headings in any letter case, with trailing blanks or a carriage return" "$F"
for h in "### Verify" "# Verify" " ## Verify" "Verify$NL------" "## Verify it" "## Verify: how"; do
  reset; HEAD[Verify]=$h; write not-a-part
  probs "'${h//$NL/ }' isn't the part" "$F" "Verify: missing"
done
reset; BODY[Verify]="$NL## Notes${NL}Some text."; write ended
probs "another level 2 heading ends the part" "$F" "Verify: empty"
reset; BODY[Verify]="bash tests/example.sh$NL$NL## Notes${NL}Some text."; write others
passes "other level 2 headings between the parts" "$F"
reset; BODY[Verify]="### Commands${NL}bash tests/example.sh"; write sub
passes "text under a level 3 heading fills the part" "$F"

# ---- R5: only a heading, or an empty fence -----------------------------------------------------------------------
for b in "### Commands" "$NL### Commands$NL$NL#### More$NL" "$FENCE$NL$FENCE" "${FENCE}bash$NL$NL$FENCE" "~~~$NL~~~" "  $TAB" \
  "### Commands$NL$FENCE$NL$FENCE"; do
  reset; BODY[Verify]=$b; write hollow
  probs "a part that holds only '${b//$NL/ }'" "$F" "Verify: empty"
done
reset; BODY[Verify]="$FENCE${NL}bash tests/example.sh$NL$FENCE"; write fenced-text
passes "text in a fence fills the part" "$F"

# ---- R5: a heading inside a fence -------------------------------------------------------------------------------
fenced() {  # fenced <label> <text>: <text>, put in Owns, hides a `## Verify`; the parts after it still count
  reset; without Verify; BODY[Owns]="lib/example.sh$NL$2"; write fenced
  probs "$1" "$F" "Verify: missing"
}
inner="## Verify${NL}bash tests/example.sh"
fenced "a heading in a backtick fence" "$FENCE$NL$inner$NL$FENCE"
fenced "a heading in a fence with a language" "${FENCE}markdown$NL$inner$NL$FENCE"
fenced "a heading in a tilde fence" "~~~$NL$inner$NL~~~"
fenced "a heading in an indented fence" "  $FENCE$NL$inner$NL  $FENCE"
fenced "a heading in a deeply indented fence" "        $FENCE$NL$inner$NL        $FENCE"
fenced "a longer fence round a shorter one" "$FENCE\`$NL$FENCE$NL$inner$NL$FENCE$NL$FENCE\`"
fenced "tildes don't close backticks" "$FENCE$NL~~~$NL$inner$NL$FENCE"
fenced "backticks don't close tildes" "~~~$NL$FENCE$NL$inner$NL~~~"
fenced "a fence line with text after it closes nothing" "$FENCE$NL$FENCE text$NL$inner$NL$FENCE"
fenced "a longer line closes the fence" "$FENCE$NL$inner$NL$FENCE\`\`"
reset; BODY[Verify]="bash tests/example.sh$NL$FENCE$NL$inner$NL$FENCE"; write fenced-again
passes "a part's heading again, in a fence, isn't a second copy" "$F"
reset; BODY[Owns]="lib/example.sh$NL${FENCE}text"; write unclosed
probs "a fence never closed runs to the end" "$F" "Verify: missing${NL}Stop when: missing${NL}Report: missing"
reset; BODY[Owns]="${FENCE}lib/example.sh$FENCE"; write inline
passes "three backticks with a backtick after them open no fence" "$F"
reset; BODY[Owns]='``'; write two-ticks
passes "two backticks open no fence" "$F"

# ---- R4: what can't be read whole --------------------------------------------------------------------------------
refuses "a missing file" check "$D/no-such-file.md"
refuses "a directory" check "$D"
mkfifo "$WORK/fifo" || exit 2
refuses "a FIFO, without waiting for a writer" check "$WORK/fifo"
refuses "a device" check /dev/null
: > "$D/zero.md"
refuses "an empty file" check "$D/zero.md"
reset; write locked; chmod 000 "$F"
if (( EUID == 0 )); then echo "# running as root, who can read any file: the mode-000 case is NOT RUN"
else refuses "a file without read permission" check "$F"; fi
chmod 600 "$F"

reset; write whole
{ cat "$F"; printf '\0'; } > "$D/nul-end.md"
{ printf '\0'; cat "$F"; } > "$D/nul-start.md"
{ printf '# Brief\n\n## Obj\0ective\nText.\n'; sed '1,/^## Objective/d' "$F"; } > "$D/nul-heading.md"
for f in nul-end nul-start nul-heading; do refuses "a NUL byte ($f)" check "$D/$f.md"; done

sized() {  # sized <file> <bytes>: a filled brief of exactly that many bytes
  local n
  reset; write sized-base
  n=$(wc -c < "$F") || exit 2
  { cat "$F"; head -c "$(( $2 - n - 1 ))" /dev/zero | tr '\0' x; printf '\n'; } > "$1" || exit 2
  [[ "$(wc -c < "$1")" -eq "$2" ]] || { echo "sized: $1 isn't $2 bytes" >&2; exit 2; }
}
sized "$D/limit.md" 65536; passes "65,536 bytes" "$D/limit.md"
sized "$D/over.md" 65537; refuses "65,537 bytes" check "$D/over.md"
reset; printf -v wide '%*s' 40000 ''; BODY[Report]=${wide// /é}; write wide
export LC_ALL=C.UTF-8
refuses "the limit is in bytes: 40,000 characters of two bytes" check "$F"
unset LC_ALL
reset; without Report; write cut; head -c 70000 /dev/zero | tr '\0' x >> "$F"
refuses "a file over the limit is refused, not judged on its first part" check "$F"

reset; write args
refuses "no verb" ""
refuses "an unknown verb" nosuch
refuses "check without a file" check
refuses "check with two files" check "$F" "$F"
refuses "template with an argument" template "$F"

# ---- R4: an awk that fails, and a template that is gone or short -------------------------------------------------
REAL_AWK=$(command -v awk) || exit 2
export REAL_AWK AWK_RAN="$WORK/awk-ran"
stub_awk() {  # stub_awk <dir> <last line>: an awk that leaves a mark, then runs <last line>
  mkdir -p "$1" && printf '#!/usr/bin/env bash\n: > "$AWK_RAN"\n%s\n' "$2" > "$1/awk" && chmod +x "$1/awk" || exit 2
}
stub_awk "$WORK/awk-real" 'exec "$REAL_AWK" "$@"'
stub_awk "$WORK/awk-fails" 'exit 2'
stub_awk "$WORK/awk-silent" 'cat > /dev/null; exit 0'
stub_awk "$WORK/awk-killed" 'kill -9 $$'
stub_awk "$WORK/awk-late" '"$REAL_AWK" "$@"; exit 3'
stub_awk "$WORK/awk-cut" 'x=$("$REAL_AWK" "$@"); printf "%s" "$x" | sed "\$d"; exit 0'
reset; write good
reset; without Verify; write bad
OLDPATH=$PATH
PATH="$WORK/awk-real:$OLDPATH"
passes "control: an awk that works" "$D/good.md"
if [[ -e "$AWK_RAN" ]]; then ok; else out=""; bad "control: the check runs the awk that is first on PATH"; fi
for s in fails silent killed late cut; do
  PATH="$WORK/awk-$s:$OLDPATH"
  run "$KI" result-schema; code "control: kit-info itself starts with awk-$s" 0
  for f in good bad; do
    br check "$D/$f.md"
    code "awk-$s on a $f brief: exits 2" 2
    if [[ -n "$se" && "$se" != *"unknown command: brief"* ]]; then ok; else bad "awk-$s on a $f brief: says why on stderr"; fi
  done
done
PATH=$OLDPATH

for m in web workspace; do
  S="$WORK/scratch-$m"
  mkdir -p "$S/core" || exit 2
  for x in VERSION bin lib hooks rules templates; do cp -R "$CORE/$x" "$S/core/$x" || exit 2; done
  cp -R "$CORE/tests/mocks/$m/kit" "$S/kit" || exit 2
  unset KIT_ADAPTER
  KI="$S/core/bin/kit-info" T="$S/core/templates/agent-brief.md"
  passes "$m: control: a scratch copy of the core" "$D/good.md"
  # lib/brief.sh is for this verb alone, so no other command (or hook) pays for it.
  printf ': > "%s"\n' "$S/loaded" > "$S/brief-probe"
  if [[ -f "$S/core/lib/brief.sh" ]]; then ok; else out=""; bad "$m: lib/brief.sh is there"; fi
  cp "$S/core/lib/brief.sh" "$S/brief.sh" 2>/dev/null
  cat "$S/brief-probe" >> "$S/core/lib/brief.sh"
  "$KI" brief check "$D/good.md" > /dev/null 2>&1
  if [[ -e "$S/loaded" ]]; then ok; else out=""; bad "$m: control: the check loads lib/brief.sh"; fi
  rm -f "$S/loaded"
  for c in "result-schema" "get KIT_NAME" "slots" "--help" "guards"; do
    # shellcheck disable=SC2086  # a verb and its argument
    "$KI" $c > /dev/null 2>&1
    if [[ -e "$S/loaded" ]]; then out=""; bad "$m: kit-info $c doesn't load lib/brief.sh"; rm -f "$S/loaded"; else ok; fi
  done
  cp "$S/brief.sh" "$S/core/lib/brief.sh" 2>/dev/null
  rm -f "$T"
  refuses "$m: the template is gone, check" check "$D/good.md"
  refuses "$m: the template is gone, template" template
  : > "$T"
  refuses "$m: the template is empty, check" check "$D/good.md"
  grep -vxF -- "${HOLD[Report]}" <<<"$tpl" > "$T"
  refuses "$m: the template holds five placeholders" check "$D/good.md"
  printf '%s\n<one more>\n' "$tpl" > "$T"
  refuses "$m: the template holds seven placeholders" check "$D/good.md"
  KI="$CORE/bin/kit-info"
done
export KIT_ADAPTER="$WEB"

# ---- R7: names, no writes, no text of the brief ------------------------------------------------------------------
Q="$WORK/quiet"
mkdir -p "$Q/tmp" || exit 2
reset; write named
for n in "-n.md" "--two.md" "two words.md" "a=b.md" "FS=x" '$(touch ran).md' '*.md'; do cp "$F" "$Q/$n" || exit 2; done
reset; without Read; write named-bad
cp "$F" "$Q/-bad.md" && cp "$F" "$Q/x=y bad.md" || exit 2

MARK=zqmarkqz ESC=$'\033'
evil="$MARK ${ESC}[31m \$(touch ran) \`touch ran\` \${MARK} %s %n \\n & ; > ran"
reset
for p in "${PARTS[@]}"; do BODY[$p]="$evil$NL### $evil$NL$FENCE$MARK$NL## $evil$NL$evil$NL$FENCE$NL## $evil$NL$evil"; done
write evil; { printf '%s\n' "$evil"; cat "$F"; } > "$Q/evil.md"
BODY[Read]="" BODY[Verify]="$evil$NL${HOLD[Verify]}" HEAD[Owns]="## Owns $evil"; ORDER+=(Report)
write evil-bad; cp "$F" "$Q/evil-bad.md"
{ cat "$F"; printf '\0'; } > "$Q/evil-nul.md"
{ cat "$F"; for (( i = 0; i < 1000; i++ )); do printf '%s\n' "$evil"; done; } > "$Q/evil-over.md"

snap() { (cd "$Q" && find . "$HOME" "$WORK/repo" -print | LC_ALL=C sort; cksum "$Q"/*.md); }
before=$(snap)
cd "$Q" || exit 2
export TMPDIR="$Q/tmp"
for n in "-n.md" "--two.md" "two words.md" "a=b.md" "FS=x" '$(touch ran).md' '*.md'; do passes "a brief named '$n'" "$n"; done
for n in "-bad.md" "x=y bad.md"; do probs "a brief named '$n' with a part missing" "$n" "Read: missing"; done
passes "a brief with a marker, an escape and commands in every place" evil.md
probs "the same with problems" evil-bad.md \
  "Read: empty${NL}Owns: missing${NL}Verify: still the template's placeholder${NL}Report: appears twice"
for n in evil evil-bad evil-nul evil-over; do
  br check "$n.md"
  if [[ "$out" == *"unknown command: brief"* || "$out" == *"$MARK"* || "$out" == *"$ESC"* ]]; then bad "$n: none of the brief's text is printed"; else ok; fi
done
refuses "the marker brief with a NUL byte" check evil-nul.md
refuses "the marker brief over the limit" check evil-over.md
br template
(cd "$WORK/repo" && KIT_ADAPTER="$WSP" "$KI" brief check "$Q/evil.md") > "$WORK/in-repo" 2>&1; rc=$?
out=$(cat "$WORK/in-repo"); code "in a repo without the kit: exits 0" 0; eq "in a repo without the kit: prints nothing" "$out" ""
unset TMPDIR
cd "$WORK/plain" || exit 2
eq "nothing is written: the same files, the same bytes" "$(snap)" "$before"

# ---- R15: --help -------------------------------------------------------------------------------------------------
run "$KI" --help
has "--help shows the template command" 'kit-info brief template( |$)'
has "--help shows the check" 'kit-info brief check <file>( |$)'
out=$(tail -n 1 <<<"$out")
has "--help still ends with the header's last line" '^#? ?The adapter:'

# ---- R6 [PROPERTY] -----------------------------------------------------------------------------------------------
# For any brief that passes, taking out one part, or emptying it, exits 1 and names that part.
# What the model relies on: "removing" takes the heading and all its lines; "emptying" leaves only blank lines, deeper
# headings or an empty fence; every fence is closed; every part has a plain line outside any fence. A mutation touches
# one part only, so its line is the whole output.
# The generator sets globals: RANDOM in a command substitution wouldn't move the sequence on.
SEED=${BRIEF_CHECK_SEED:-20101}
RANDOM=$SEED
CASES=40
pick=""
one_of() { local n=$#; shift "$(( RANDOM % n ))"; pick=$1; }
heading() {  # heading <part>: a spelling of its heading, in $pick
  one_of "$1" "$1" "${1^^}" "${1,,}"; local h=$pick
  one_of "" "" " " "   " "$TAB" "$CR"; pick="## $h$pick"
}
plain() {
  one_of "Change the parser so that it accepts R2." "- tests/example.test.sh" "    an indented note" "<slug>" "<b>bold</b>" \
    "Read the part called \`## Verify\` first." "1. bash tests/example.sh | tail -n 3" "a = b; \$HOME \\ & %s" "none: nothing slow here"
}
fence() {  # a closed fence, sometimes with a part's heading or a shorter fence in it, in $pick
  local c n ind info="" f text
  one_of '`' '~'; c=$pick
  n=$(( 3 + RANDOM % 3 )); printf -v f '%*s' "$n" ''; f=${f// /$c}
  one_of "" "  "; ind=$pick
  one_of "" bash markdown; info=$pick
  plain; text=$pick
  if (( RANDOM % 2 )); then one_of "${PARTS[@]}"; text+="$NL## $pick"; plain; text+="$NL$pick"; fi
  if (( n > 3 )); then text+="$NL${f:0:3}"; fi
  if (( RANDOM % 3 == 0 )); then text+="$NL"; fi
  one_of "" "$c"
  pick="$ind$f$info$NL$text$NL$ind$f$pick"
}
body() {  # one to five blocks, one of them always a plain line, in $pick
  local n=$(( RANDOM % 5 )) at i b=""
  at=$(( RANDOM % (n + 1) ))
  for (( i = 0; i <= n; i++ )); do
    if (( i == at )); then plain
    else
      case $(( RANDOM % 4 )) in
        0) plain ;;
        1) one_of "### Notes" "#### Verify" "### Report" ;;
        2) pick="" ;;
        3) fence ;;
      esac
    fi
    b+="$pick$NL"
  done
  pick=$b
}
hollow() {
  one_of "" "$NL" "  $NL$TAB$NL" "### Notes$NL" "$NL#### Read$NL$NL" "$FENCE$NL$FENCE$NL" "~~~~text$NL$NL~~~~$NL" "### Notes$NL$FENCE$NL$FENCE$NL"
}
emit() {  # emit <file> <part> <what replaces it: "" to remove it, else the whole segment>
  local i
  {
    printf '%s' "$preamble"
    for i in "${!segs[@]}"; do
      if [[ "${names[i]}" == "$2" ]]; then printf '%s' "$3"; else printf '%s' "${segs[i]}"; fi
    done
  } > "$1" || exit 2
}
P="$WORK/prop.md"
for (( c = 0; c < CASES; c++ )); do
  if (( c % 2 )); then export KIT_ADAPTER="$WSP"; else export KIT_ADAPTER="$WEB"; fi
  rest=("${PARTS[@]}") names=() segs=() heads=()
  one_of "" "# Brief: T9 implementer$NL" "# Brief: T9 implementer$NL${NL}Read all of it.$NL$NL"; preamble=$pick
  while (( ${#rest[@]} )); do
    if (( RANDOM % 4 == 0 )); then
      one_of "## Notes" "## Reading list" "## Verify later" "## Context"; h=$pick; body
      names+=("-") heads+=("$h") segs+=("$h$NL$pick")
    fi
    i=$(( RANDOM % ${#rest[@]} )); p=${rest[i]}
    unset 'rest[i]'; rest=("${rest[@]}")
    heading "$p"; h=$pick; body
    names+=("$p") heads+=("$h") segs+=("$h$NL$pick")
  done
  emit "$P" none ""
  br check "$P"
  if [[ "$rc" == 0 && -z "$out" ]]; then ok
  else out+="$NL$(cat -A "$P")"; bad "property: seed $SEED case $c: the brief passes (exit $rc)"; continue; fi
  for i in "${!names[@]}"; do
    p=${names[i]}
    [[ "$p" == "-" ]] && continue
    emit "$P" "$p" ""
    br check "$P"
    if [[ "$rc" == 1 && "$out" == "$p: missing" ]]; then ok
    else out+="$NL$(cat -A "$P")"; bad "property: seed $SEED case $c: $p removed (exit $rc)"; fi
    hollow
    emit "$P" "$p" "${heads[i]}$NL$pick"
    br check "$P"
    if [[ "$rc" == 1 && "$out" == "$p: empty" ]]; then ok
    else out+="$NL$(cat -A "$P")"; bad "property: seed $SEED case $c: $p emptied (exit $rc)"; fi
  done
done

finish
