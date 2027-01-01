#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-suite-speed T3.3 (R12, R13, R26): a render that RETURNS a failure stops an install, as an unknown key does.
#
# tests/test-speed-same-install-0-10-0.sh stops a render with an unknown key, which ends the whole kit-info process, so
# it can't see a batch that loses a render's status. Here a template can't be read, so the render returns. An installer
# that took that batch for a good one would place an empty file and exit 0.
#
# Every install is of a scratch kit, under a throwaway HOME, with stubs first on PATH, and that is checked before the
# first one. Independent installs run two at a time. Synthetic data only. Needs no git history, measures no time.
#
#   _render     the installer's batch by itself: a list cut short, a template that can't be read, an output that can't
#               be written: a status that isn't 0, and no pair after it is rendered
#   the writes  a template that can't be read from the swap on, in the first, a middle and the last place: the message
#               of a single render, what comes before it placed, nothing from it on
#   the record  an agent's template that can't be read stops the install earlier, at INSTALL_HOME's record
#   the check   a source template that can't be read, in the first and the last place: nothing is written
# Root can read anything, so those cases are NOT RUN as root.
set -uo pipefail
unset CORE_TESTS_FORCE TEST_JOBS TEST_JOBS_MACHINE CORE_TESTS_DIR KIT_ADAPTER HAWTHORNE_RUN CORE_HOME IF_INSTALLER
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT LATE_FILE LATE_IH LATE_SUMS
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
WORK=$(cd -P -- "$WORK" && pwd -P) || exit 1
ROOT=$WORK
umask 022
REAL_UID=$(id -u) || exit 1  # before the stub id, which always says 1000

# ---- the guard: never a real install ----------------------------------------------------------------------------------
REAL_MV=$(command -v mv) && REAL_SUM=$(command -v sha256sum) || exit 1
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }
# The stub mv: once the staged copy is moved to LATE_IH, nobody can read LATE_FILE there.
cat > "$IF_STUBS/mv" <<STUB
#!/usr/bin/env bash
"$REAL_MV" "\$@"; rc=\$?
[[ -z \${LATE_FILE:-} || \${!#} != "\${LATE_IH:-}" ]] || chmod 000 "\$LATE_IH/\$LATE_FILE"
exit \$rc
STUB
# The stub sha256sum: with LATE_SUMS it can read LATE_FILE and nothing else can, or the record of INSTALL_HOME would
# stop the install before its agents and skills.
cat > "$IF_STUBS/sha256sum" <<STUB
#!/usr/bin/env bash
late=\${LATE_IH:-}/\${LATE_FILE:-}
[[ -n \${LATE_SUMS:-} && -f \$late && ! -r \$late ]] || exec "$REAL_SUM" "\$@"
chmod 644 "\$late"; "$REAL_SUM" "\$@"; rc=\$?
chmod 000 "\$late"
exit \$rc
STUB
chmod 755 "$IF_STUBS/mv" "$IF_STUBS/sha256sum"
hash -r
if_home guard
unsafe=""
[[ $HOME == "$WORK"/homes/* ]] || unsafe+="HOME is $HOME"$'\n'
for t in mv sha256sum id claude curl wget sudo uv pipx bwrap semgrep gitleaks; do
  [[ $(command -v "$t") == "$IF_STUBS/$t" ]] || unsafe+="$t is $(command -v "$t")"$'\n'
done
if [[ -n $unsafe ]]; then out=$unsafe; bad "a throwaway HOME, and the stubs first on PATH"; finish; exit 1; fi
ok

# ---- a small scratch kit: fewer skills than the core has, so an install is short -----------------------------------------
KIT=$ROOT/kit
if ! { if_kit "$KIT" web && find "$KIT/core/skills" -mindepth 1 -maxdepth 1 ! -name ship ! -name spec -exec rm -rf -- {} + &&
  mkdir -p "$KIT/core/skills/zzz-last" &&
  printf 'the last one, {{KIT_NAME}}\n' > "$KIT/core/skills/zzz-last/SKILL.md"; }; then
  out=""; bad "the scratch kit is built"; finish; exit 1
fi
rules=("$KIT"/core/rules/*.md)
FIRST=core/rules/${rules[0]##*/} MID=core/agents/reviewer.md LAST=core/skills/zzz-last/SKILL.md

# ---- kit-info _render ---------------------------------------------------------------------------------------------------
T=$ROOT/t
mkdir -p "$T" && cd "$T" || exit 1
for n in 1 2 3; do printf 'file %s of {{KIT_NAME}}\n' "$n" > "t$n"; done
batch() {  # batch <word>...: the words as the batch's list, each ended by a NUL
  rm -rf o; mkdir o
  printf '%s\0' "$@" > list
  out=$("$KIT/core/bin/kit-info" _render < list 2>&1); rc=$?
}
failed() { if (( rc )); then ok; else bad "$1: a status that isn't 0"; fi; }
got() { eq "$1" "$(cd o && grep -r '' . | LC_ALL=C sort)" "$2"; }  # got <label> <file:line, each>
none_after() { eq "$1: the pair after it isn't rendered" "$(find o -name 3)" ""; }
R1='./1:file 1 of mock-web-kit' R2='./2:file 2 of mock-web-kit' R3='./3:file 3 of mock-web-kit'

batch t1 o/1 t2 o/2 t3 o/3
code "_render, three good pairs: exit 0" 0
got "_render, three good pairs: each is rendered" "$R1"$'\n'"$R2"$'\n'"$R3"
batch t1 o/1 t2
failed "_render, a list that ends after a template"
got "_render, a list that ends after a template: only the pair before it" "$R1"
batch t1
failed "_render, a list of one template and no output"
batch t1 o/1 t2 o/none/2 t3 o/3
failed "_render, an output in a missing directory"
got "_render, an output in a missing directory: only the pair before it" "$R1"
none_after "_render, an output in a missing directory"
batch t1 o/1 t2 o t3 o/3
failed "_render, an output that is a directory"
none_after "_render, an output that is a directory"

if (( REAL_UID == 0 )); then
  echo "NOT RUN: root can read any file, so the cases with a template that can't be read"
  finish; exit
fi
chmod 000 t2
batch t1 o/1 t2 o/2 t3 o/3
failed "_render, a middle template that can't be read"
got "_render, a middle template that can't be read: only the pair before it has text" "$R1"
none_after "_render, a middle template that can't be read"
batch t2 o/2 t3 o/3
failed "_render, a first template that can't be read"
none_after "_render, a first template that can't be read"
batch t1 o/1 t2 o/2
failed "_render, a last template that can't be read"

# ---- the installs -------------------------------------------------------------------------------------------------------
# Each install runs in a subshell with a directory of its own for everything if_install_with writes.
enter() { WORK=$ROOT/runs/$1 IF_TMP=$ROOT/runs/$1/tmp IF_CWD=$ROOT/runs/$1/cwd; if_home h; }  # enter <name>
save() {
  printf '%s' "$rc" > "$WORK/rc"; printf '%s' "$IF_OUT" > "$WORK/stdout"; printf '%s' "$IF_ERR" > "$WORK/stderr"
  if_tmp_left > "$WORK/left"
}
late() (  # late <name> <template> [<VAR=value>]: an install whose installed template can't be read from the swap on
  enter "$1"
  if_install_with LATE_FILE="$2" LATE_IH="$HOME/.local/share/mock-web-kit" ${3:+"$3"} -- "$KIT"
  save
)
early() (  # early <name> <template>: an install from a kit whose own template can't be read
  enter "$1"
  cp -R -- "$KIT" "$WORK/kit" && chmod 000 "$WORK/kit/$2" || exit 1
  if_snap "$HOME" "$WORK/kit" > "$WORK/before"
  if_install "$WORK/kit"
  if_snap "$HOME" "$WORK/kit" > "$WORK/after"
  save
)
late first "$FIRST" & late middle "$MID" LATE_SUMS=1 & wait
late last "$LAST" LATE_SUMS=1 & late record "$MID" & wait
early src-first "$FIRST" & early src-last "$LAST" & wait

load() {  # load <name>: one run's results, and its paths
  R=$ROOT/runs/$1 HOME=$ROOT/runs/$1/homes/h
  IH=$HOME/.local/share/mock-web-kit
  rc=$(cat "$R/rc"); IF_OUT=$(cat "$R/stdout"); IF_ERR=$(cat "$R/stderr"); out=$IF_OUT$'\n'$IF_ERR
}
# single <kit dir> <template> <out>: one `kit-info render`; WHY is what it says
single() { WHY=$(env -u CORE_HOME -u KIT_ADAPTER "$1/core/bin/kit-info" render "$1/$2" "$3" 2>&1 </dev/null); }
dest() {  # dest <AGENT|SKILL> <name>: the installed name: the key's value, or the name when there is no such key
  local k=$1_${2^^}
  "$KIT/core/bin/kit-info" get "${k//-/_}" 2>/dev/null </dev/null || printf '%s\n' "$2"
}
# The agents and skills in the installer's order: <template> TAB <path under ~/.claude>
for f in "$KIT"/core/agents/*.md; do
  n=$(dest AGENT "$(basename "$f" .md)")
  printf '%s\tagents/%s.md\n' "${f#"$KIT"/}" "$n"
done > "$T/plan"
for d in "$KIT"/core/skills/*/; do
  d=${d%/} n=$(dest SKILL "$(basename "$d")")
  find "$d" -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s\tskills/%s/%s\n' "${f#"$KIT"/}" "$n" "${f#"$d"/}"; done
done >> "$T/plan"
sums() { [[ ! -d $1 ]] || (cd "$1" && find . -type f -exec "$REAL_SUM" -- {} + | LC_ALL=C sort -k 2); }

stopped() {  # stopped <label> <wanted stderr>: what every install that stops while it writes shows
  code "$1: exit 1" 1
  eq "$1: the message, and no other" "$IF_ERR" "$2"
  eq "$1: nothing on stdout" "$IF_OUT" ""
  eq "$1: no settings, CLAUDE.md, Codex file or manifest" "$(find "$HOME/.claude/settings.json" "$HOME/.claude/CLAUDE.md" \
    "$HOME/.codex" "$HOME/.config/mock-web-kit/installed.sha256" 2>/dev/null)" ""
  eq "$1: nothing left in TMPDIR" "$(cat "$R/left")" ""
}
unreadable() {  # unreadable <label> <template>: the stub did its work, and WHY is a single render's message
  eq "$1: the installed template can't be read" "$(stat -c %a "$IH/$2")" 0
  if single "$IH" "$2" "$T/x"; then out=""; bad "$1: a single render of it fails"; else ok; fi
  out=$WHY; has "$1: a single render says why" 'Permission denied'
}

L="the first template, a rule"
load first
unreadable "$L" "$FIRST"
stopped "$L" "error: step 4: rendering $IH/$FIRST failed: $WHY"
# A single render opens its output first, so the rule's own file may be there, empty; the install has failed by then.
eq "$L: no rule has text" "$(find "$IH/rules" -type f -size +0)" ""
eq "$L: no later rule is there" "$(find "$IH/rules" -type f ! -name "${FIRST##*/}")" ""
eq "$L: no agent or skill is placed" "$(find "$HOME/.claude" -type f 2>/dev/null)" ""

for c in "middle|$MID|a middle template, an agent" "last|$LAST|the last template, a skill"; do
  IFS='|' read -r name tpl L <<<"$c"
  load "$name"
  unreadable "$L" "$tpl"
  stopped "$L" "error: step 5: rendering $IH/$tpl failed: $WHY"
  W=$T/want-$name n=0
  mkdir -p "$W/rules" "$W/claude"
  for f in "$KIT"/core/rules/*.md; do single "$IH" "core/rules/${f##*/}" "$W/rules/${f##*/}"; done
  while IFS=$'\t' read -r f to; do
    [[ $f != "$tpl" ]] || break
    mkdir -p "$(dirname -- "$W/claude/$to")"; n=$((n + 1))
    if [[ $f == *.md ]]; then single "$IH" "$f" "$W/claude/$to"; else cp -- "$IH/$f" "$W/claude/$to"; fi
  done < "$T/plan"
  if (( n > 1 )); then ok; else out="$n"; bad "$L: files come before it"; fi
  eq "$L: every rule is there, as a single render writes it" "$(sums "$IH/rules")" "$(sums "$W/rules")"
  eq "$L: what comes before it is placed, and nothing from it on" "$(sums "$HOME/.claude")" "$(sums "$W/claude")"
  eq "$L: no placed file is empty" "$(find "$HOME/.claude" -type f -empty)" ""
done

L="an agent's template, and the record can't read it either"
load record
unreadable "$L" "$MID"
out=$IF_ERR; has "$L: the record's message is the last" "^error: step 4: can't record $IH\$"
hasnt "$L: no render is blamed" 'rendering'
code "$L: exit 1" 1
eq "$L: no agent or skill is placed" "$(find "$HOME/.claude" -type f 2>/dev/null)" ""

for c in "src-first|$FIRST" "src-last|$LAST"; do
  IFS='|' read -r name tpl <<<"$c"
  L="the check, $tpl can't be read"
  load "$name"
  single "$R/kit" "$tpl" "$T/x"
  out=$WHY; has "$L: a single render says why" 'Permission denied'
  code "$L: exit 1" 1
  eq "$L: the message, and no other" "$IF_ERR" "error: the template $R/kit/$tpl doesn't render: $WHY"
  eq "$L: nothing on stdout" "$IF_OUT" ""
  eq "$L: HOME and the kit are as they were" "$(cat "$R/after")" "$(cat "$R/before")"
  eq "$L: nothing left in TMPDIR" "$(cat "$R/left")" ""
done

eq "no network command and no sudo was run" "$(cat "$IF_LOG")" ""
WORK=$ROOT
cd "$CORE" || exit 1
finish
