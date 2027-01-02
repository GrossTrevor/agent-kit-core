#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is what the summary and the diffs' labels hold
# shellcheck disable=SC2016  # the templates' $ and ` are literal
# core-suite-speed T3.3 (R12, R13, R26): an install that renders many files in one process writes the same bytes, says
# the same things and stops at the same place as one that runs `kit-info render` once a file. Only what shows from
# outside is checked, so this holds on both sides of the change.
#
# The reference is made while the test runs: plan_files and build_want are a copy of the installer's loop of 0.9.0, one
# `kit-info render` a file. A new agent, skill or rule changes both sides. Only error messages and a few small
# templates written here are literal.
#
# Every install is of a scratch kit, under a throwaway HOME, with stubs first on PATH, and that is checked before the
# first one. Synthetic data only. Needs no git history and measures no time.
#
#   render, help   kit-info render's bytes, messages and exit codes; --help is its header, without an internal command
#   web            a good install with a misleading CORE_HOME and KIT_ADAPTER around it, then a second over user edits
#   workspace      a good install under another umask
#   the check      an unknown key in the first, a middle and the last template (the first bad one is named), and two
#                  sources for one destination, alone, after and before a bad template: nothing is written
#   the writes     the same three places, going bad only in the installed copy (a stub mv adds the key at the swap), as
#                  nothing else makes the second half fail: what was placed before stays, and nothing after is
set -uo pipefail
unset CORE_TESTS_FORCE TEST_JOBS TEST_JOBS_MACHINE CORE_TESTS_DIR KIT_ADAPTER HAWTHORNE_RUN CORE_HOME IF_INSTALLER
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT SPEED_BAD SPEED_IH
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
WORK=$(cd -P -- "$WORK" && pwd -P) || exit 1
umask 022

# ---- the guard: never a real install ----------------------------------------------------------------------------------
REAL_MV=$(command -v mv) || exit 1
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }
# The stub mv: once the staged copy is moved to SPEED_IH, it adds an unknown key to each file SPEED_BAD names there.
cat > "$IF_STUBS/mv" <<STUB
#!/usr/bin/env bash
"$REAL_MV" "\$@"; rc=\$?
if [[ -n \${SPEED_BAD:-} && \${!#} == "\${SPEED_IH:-}" ]]; then
  for rel in \$SPEED_BAD; do printf 'late {{NO_SUCH_LATE}} key\n' >> "\$SPEED_IH/core/\$rel"; done
fi
exit \$rc
STUB
chmod 755 "$IF_STUBS/mv"
hash -r
if_home guard
unsafe=""
[[ $HOME == "$WORK"/homes/* ]] || unsafe+="HOME is $HOME"$'\n'
for t in mv id claude curl wget sudo uv pipx bwrap semgrep gitleaks; do
  [[ $(command -v "$t") == "$IF_STUBS/$t" ]] || unsafe+="$t is $(command -v "$t")"$'\n'
done
if [[ -n $unsafe ]]; then out=$unsafe; bad "a throwaway HOME, and the stubs first on PATH"; finish; exit 1; fi
ok

# ---- helpers ----------------------------------------------------------------------------------------------------------
same() {  # same <label> <wanted> <got>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 24); bad "$1"; fi
}
same_file() {  # same_file <label> <wanted file> <got file>
  if cmp -s -- "$2" "$3"; then ok; else out=$(diff -- "$2" "$3" 2>&1 | head -n 24); bad "$1"; fi
}
tree() {  # tree <dir>: every entry under it that isn't a directory: path, type, full mode, sha256
  [[ -d $1 ]] || return 0
  ( cd "$1" && find . ! -type d -printf '%P\t%y %m\n' | LC_ALL=C sort &&
    find . -type f -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
}
sec() {  # sec <heading>: the items of one section of the summary
  awk -v h="$1" 'on && /^  / { sub(/^  /, ""); print; next } { on = 0 } index($0, h) == 1 { on = 1 }' <<<"$IF_OUT"
}
paths() { sed 's/[: ].*//'; }  # each item's path
one() { env -u CORE_HOME -u KIT_ADAPTER "$IH/core/bin/kit-info" render "$1" "$2" </dev/null; }  # one <template> <out>

IH="" CFG=""
kit() {  # kit <dir> <mock>: a scratch kit with templates that a batch could get wrong
  local c=$1/core o=$1/core/skills/zz-odd
  if ! { if_kit "$1" "$2" "TOOLS_CHECK_CMD=@KIT@/kit/check-tools" &&
    mkdir -p "$o/deep/er" "$c/skills/zzz-last" &&
    printf 'no newline at the end, {{KIT_NAME}}' > "$c/agents/j-no-newline.md" &&
    : > "$o/empty.md" &&
    printf '\n\nblank lines around\n\n\n' > "$o/blank.md" &&
    printf 'crlf {{KIT_NAME}}\r\nback\\slash \\n & %%s $HOME `x`  \n\ttab' > "$o/a name with blanks.md" &&
    printf '%s\n' '{{?WORKSPACE}}workspace: {{KIT_NAME}}' '{{!WORKSPACE}}repo: {{KIT_NAME}} {{KIT_NAME}}' \
      '{{?KIT_NAME}}{{!WORKSPACE}}both' 'end' > "$o/deep/er/cond.md" &&
    printf 'the tools check is {{TOOLS_CHECK_CMD}}\n' > "$o/SKILL.md" &&
    printf '#!/bin/sh\necho "{{KIT_NAME}} stays as it is"\n' > "$o/run.sh" &&
    printf 'the last one, {{VERIFY_CMD}}\n' > "$c/skills/zzz-last/SKILL.md" &&
    chmod 755 "$o/run.sh" "$o/blank.md" && chmod 600 "$o/SKILL.md"; }; then
    out=""; bad "$1: the scratch kit is built"; finish; exit 1
  fi
}
use() {  # use <home name> <mock>: a fresh HOME, and the paths the mock's adapter gives
  if_home "$1"
  if [[ $2 == web ]]; then IH=$HOME/.local/share/mock-web-kit CFG=$HOME/.config/mock-web-kit
  else IH=$HOME/.local/share/mock-workspace-home CFG=$HOME/.config/mock-workspace-kit; fi
}

dest() {  # dest <kit> <AGENT|SKILL> <name>: the installed name: the key's value, or the name when there is no such key
  local k=$2_${3^^}
  env -u CORE_HOME -u KIT_ADAPTER "$1/core/bin/kit-info" get "${k//-/_}" 2>/dev/null </dev/null || printf '%s\n' "$3"
}
# plan_files <kit>: today's order, a line a file: <render|copy> TAB <path under core/> TAB <path under the wanted tree>
plan_files() {
  local c=$1/core f d n
  for f in "$c"/rules/*.md; do printf 'render\t%s\trules/%s\n' "${f#"$c"/}" "${f##*/}"; done
  for f in "$c"/agents/*.md; do
    n=$(dest "$1" AGENT "$(basename "$f" .md)")
    printf 'render\t%s\tagents/%s.md\n' "${f#"$c"/}" "$n"
  done
  for d in "$c"/skills/*/; do
    d=${d%/}; n=$(dest "$1" SKILL "${d##*/}")
    while IFS= read -r f; do
      if [[ $f == *.md ]]; then printf 'render'; else printf 'copy'; fi
      printf '\t%s\tskills/%s/%s\n' "${f#"$c"/}" "$n" "${f#"$d"/}"
    done < <(find "$d" -type f | LC_ALL=C sort)
  done
}
# build_want <kit> [<path under core/> to stop at]: $WANT as the installer would fill it, a render at a time with the
# installed copy, and ORDER, the placed paths. Stopping at a rule leaves what its failed render wrote, as today.
WANT=$WORK/want
declare -a ORDER=()
build_want() {
  local kind src to f d
  rm -rf "$WANT"; mkdir -p "$WANT"; ORDER=()
  while IFS=$'\t' read -r kind src to; do
    mkdir -p "$(dirname -- "$WANT/$to")"
    if [[ $src == "${2:-}" ]]; then
      [[ $to != rules/* ]] || one "$IH/core/$src" "$WANT/$to" 2>/dev/null
      return 0
    fi
    if [[ $kind == render ]]; then one "$IH/core/$src" "$WANT/$to" || { out=$src; bad "the reference renders"; }
    else cp -- "$IH/core/$src" "$WANT/$to"; fi
    [[ $to == rules/* ]] || ORDER+=("$to")
  done < <(plan_files "$1")
  [[ -d $1/kit/claude ]] || return 0
  for f in "$1"/kit/claude/agents/*.md; do
    cp -- "$f" "$WANT/agents/${f##*/}"; ORDER+=("agents/${f##*/}")
  done
  for d in "$1"/kit/claude/skills/*/; do
    while IFS= read -r f; do
      to=skills/$(basename "$d")/${f#"$d"}
      mkdir -p "$(dirname -- "$WANT/$to")"; cp -- "$f" "$WANT/$to"; ORDER+=("$to")
    done < <(find "$d" -type f | LC_ALL=C sort)
  done
}
on_disk() {  # on_disk <label>: the rules, agents and skills on disk are the wanted tree: names, bytes and modes
  same "$1: the rules are the single renders, bytes and modes" "$(tree "$WANT/rules")" "$(tree "$IH/rules")"
  same "$1: the agents are the single renders, bytes and modes" "$(tree "$WANT/agents")" "$(tree "$HOME/.claude/agents")"
  same "$1: the skills are the single renders, bytes and modes" "$(tree "$WANT/skills")" "$(tree "$HOME/.claude/skills")"
}
manifest() {  # manifest: what installed.sha256 holds for the wanted tree
  local p s
  for p in "${ORDER[@]}"; do s=$(sha256sum < "$WANT/$p"); printf '%s %s\n' "${s%% *}" "$HOME/.claude/$p"; done |
    LC_ALL=C sort -t ' ' -k 2
}
tmp_empty() { eq "$1: nothing left in TMPDIR" "$(if_tmp_left)" ""; }
good() {  # good <label> <kit> <mock>: what every good install shows
  local l=$1 want
  code "$l: exit 0" 0
  eq "$l: nothing on stderr" "$IF_ERR" ""
  tmp_empty "$l"
  on_disk "$l"
  out=$(tree "$WANT"); has "$l: the reference has rules, agents and skills" '^rules/'
  has "$l: the reference has agents" '^agents/'; has "$l: the reference has skills" '^skills/'
  rm -rf "$T/kit-copy"; cp -R -- "$2" "$T/kit-copy"  # the modes a copy gets under this umask
  same "$l: the installed kit is the source kit, and only rules/ is added" "$(tree "$T/kit-copy")" \
    "$(tree "$IH" | grep -vE '^rules/|  \./rules/')"
  out=$(grep -rlF -- "$2" "$IH/rules" "$HOME/.claude/agents" "$HOME/.claude/skills" 2>&1)
  eq "$l: no rendered file names the source kit's path" "$out" ""
  eq "$l: @KIT@ in a value is the installed path" "$(cat "$HOME/.claude/skills/zz-odd/SKILL.md")" \
    "the tools check is $IH/kit/check-tools"
  if [[ $3 == web ]]; then want=$'repo: mock-web-kit mock-web-kit\nboth\nend'; else want=$'workspace: mock-workspace-kit\nend'; fi
  eq "$l: conditional lines" "$(cat "$HOME/.claude/skills/zz-odd/deep/er/cond.md")" "$want"
  want=$(cd "$IF_CWD" && "$IH/core/bin/kit-info" tools </dev/null 2>/dev/null)
  same "$l: after the summary's blank line, only the tools report" "$want" "$(sed '1,/^$/d' <<<"$IF_OUT")"
  same "$l: the summary's lines are its title, headings and items" "" \
    "$(sed '/^$/,$d' <<<"$IF_OUT" | sed 1d | grep -vE '^  [^ ]|^[A-Z].*:$')"
}
# others: the Installed items that aren't agents or skills, as paths
others() { sec Installed | paths | grep -vE '^~/\.claude/(agents|skills)/'; }
placed() { sec Installed | grep -E '^~/\.claude/(agents|skills)/'; }

# ---- kit-info render and --help ---------------------------------------------------------------------------------------
KW=$WORK/kits/web KS=$WORK/kits/ws
kit "$KW" web; kit "$KS" workspace
KI=$KW/core/bin/kit-info T=$WORK/t
mkdir -p "$T"; cd "$T" || exit 1
ki() { "$KI" "$@" > "$T/out" 2> "$T/err" </dev/null; rc=$?; out="$(cat "$T/out")"$'\n'"$(cat "$T/err")"; }

printf 'a {{KIT_NAME}} {{KIT_VERSION}}\n{{?WORKSPACE}}dropped\n\n{{!WORKSPACE}}kept\nlast \\t & {{REVIEW_UNIT}}' > good.md
printf 'a mock-web-kit 1.2.3\n\nkept\nlast \\t & PR\n' > good.want
ki render good.md; code "render to stdout: exit 0" 0
same_file "render to stdout: the bytes" good.want out
eq "render to stdout: no message" "$(cat err)" ""
ki render good.md made.md third.md; code "render to a file: exit 0" 0
same_file "render to a file: the bytes" good.want made.md
eq "render to a file: says nothing" "$(cat out err)" ""
eq "render: a third argument is not an output" "$(find . -name third.md)" ""
printf 'first\n{{KIT_NAME}}\nbad {{NO_SUCH_KEY}}\nnever\n' > bad.md
ki render bad.md part.md; code "render, an unknown key: exit 2" 2
eq "render, an unknown key: the message" "$(cat err)" "kit-info: bad.md names an unknown key {{NO_SUCH_KEY}}"
eq "render, an unknown key: the lines before it are written" "$(cat part.md)" $'first\nmock-web-kit'
printf 'first\n{{?NO_SUCH_COND}}x\n' > cond.md
ki render cond.md; code "render, an unknown condition: exit 2" 2
eq "render, an unknown condition: the message" "$(cat err)" "kit-info: cond.md names an unknown key {{NO_SUCH_COND}}"
eq "render, an unknown condition: the lines before it are printed" "$(cat out)" "first"
ki render; code "render without a template: exit 2" 2
has "render without a template: the usage" 'usage: kit-info render <template> \[<out>\]$'
ki render good.md "$T/none/x.md"; if (( rc )); then ok; else bad "render into a missing directory fails"; fi

# The header from line 3 to the first line of code: a changed header with an old range shows here.
awk 'NR > 2 && !/^#/ { exit } NR > 2' "$KI" > help.want
ki --help; code "kit-info --help: exit 0" 0
same_file "kit-info --help is the whole header and nothing else" help.want out
has "kit-info --help lists render as it was" '^#   kit-info render <template> \[<out>\]   fill \{\{KEY\}\}; '
hasnt "kit-info --help names no internal command" '_render'
ki no-such-command; hasnt "kit-info's answer to an unknown command names no internal one" '_render'

# ---- the web mock: a good install, then one over edits ------------------------------------------------------------------
L="web, a good install"
use web web
if_install_with CORE_HOME="$WORK/nowhere" KIT_ADAPTER="$KS/kit/adapter.conf" -- "$KW"
build_want "$KW"
good "$L" "$KW" web
same "$L: each agent and skill file is new, in today's order" \
  "$(printf '~/.claude/%s (new)\n' "${ORDER[@]}")" "$(placed)"
same "$L: the other items installed" \
  "$(printf '%s\n' '~/.local/bin' '~/.local/share/mock-web-kit' '~/.claude/settings.json' '~/.claude/CLAUDE.md' \
    '~/.codex/AGENTS.md' '~/.mock-web-rules/RULES.md')" "$(others)"
eq "$L: nothing kept, replaced or pruned" "$(sec Kept; sec Replaced; sec Pruned)" $'none\nnone\nnone'
same "$L: the manifest" "$(manifest)" "$(cat "$CFG/installed.sha256")"
miss=""
for f in "$WANT"/rules/*.md; do [[ $(<"$HOME/.codex/AGENTS.md") == *"$(<"$f")"* ]] || miss+="${f##*/} "; done
eq "$L: the Codex file holds each rendered rule" "$miss" ""

L="web, over edits"
A=$HOME/.claude/agents S=$HOME/.claude/skills
cp -- "$CFG/installed.sha256" "$T/man1"
printf 'my own line\n' >> "$A/mw-planner.md"
printf 'my own line\n' >> "$S/mw-ship/SKILL.md"
printf 'my own line\n' >> "$IH/rules/CORE-RULES.md"
cp -p -- "$IH/rules/CORE-RULES.md" "$T/rule-edit"
rm -- "$A/mw-verifier.md"
printf 'a later line, {{KIT_NAME}}\n' >> "$KW/core/agents/reviewer.md"
before=$(tree "$HOME/.claude/agents" | grep mw-planner; tree "$S/mw-ship")
if_install "$KW"
build_want "$KW"
KEPT=(.claude/agents/mw-planner.md .claude/skills/mw-ship/SKILL.md)
for rel in "${KEPT[@]}"; do
  same_file "$L: $rel's pending copy is the single render" "$WANT/${rel#.claude/}" "$CFG/pending/$rel"
  diff -u --label "~/$rel (yours)" --label "~/$rel (the kit's)" -- "$HOME/$rel" "$WANT/${rel#.claude/}" > "$T/diff"
  same_file "$L: $rel's diff is against the single render" "$T/diff" "$CFG/pending/$rel.diff"
done
same "$L: the edited files stay as they were" "$before" \
  "$(tree "$HOME/.claude/agents" | grep mw-planner; tree "$S/mw-ship")"
same_file "$L: the edited rule is saved" "$T/rule-edit" "$CFG/pending/install-home/rules/CORE-RULES.md"
# What is kept stays on disk, so from here the wanted tree holds the edits.
for rel in "${KEPT[@]}"; do cp -- "$HOME/$rel" "$WANT/${rel#.claude/}"; done
good "$L" "$KW" web
same "$L: only the changed template and the deleted file are placed, in order" \
  $'~/.claude/agents/mw-reviewer.md (updated)\n~/.claude/agents/mw-verifier.md (new)' "$(placed)"
same "$L: the kept files, in order" "$(printf '~/%s\n' "${KEPT[@]}")" "$(sec Kept | paths)"
same "$L: the replaced files" '~/.local/share/mock-web-kit/rules/CORE-RULES.md' "$(sec Replaced | paths)"
eq "$L: nothing pruned" "$(sec Pruned)" none
new=$(sha256sum < "$WANT/agents/mw-reviewer.md")
same "$L: the manifest: the changed file's new sum, and the kept files' old ones" \
  "$(awk -v p="$A/mw-reviewer.md" -v s="${new%% *}" '$2 == p { $1 = s } { print }' "$T/man1")" "$(cat "$CFG/installed.sha256")"

# ---- the workspace mock, under another umask ---------------------------------------------------------------------------
L="workspace, a good install"
use ws workspace
umask 027
if_install "$KS"
build_want "$KS"
good "$L" "$KS" workspace
umask 022
same "$L: each agent and skill file is new, in today's order" \
  "$(printf '~/.claude/%s (new)\n' "${ORDER[@]}")" "$(placed)"
same "$L: the other items installed" \
  "$(printf '%s\n' '~/.local/bin' '~/.local/share/mock-workspace-home' '~/.claude/settings.json' '~/.claude/CLAUDE.md')" "$(others)"
eq "$L: nothing kept, replaced or pruned" "$(sec Kept; sec Replaced; sec Pruned)" $'none\nnone\nnone'
same "$L: the manifest" "$(manifest)" "$(cat "$CFG/installed.sha256")"

# ---- refused by the check: nothing is written --------------------------------------------------------------------------
# refused <label> <kit> <mock> <wanted stderr>, with the kit already spoilt
refused() {
  local before
  before=$(if_snap "$HOME" "$2")
  if_install "$2"
  code "$1: exit 1" 1
  eq "$1: the message, and no other" "$IF_ERR" "$4"
  eq "$1: nothing on stdout" "$IF_OUT" ""
  same "$1: HOME and the kit are as they were" "$before" "$(if_snap "$HOME" "$2")"
  tmp_empty "$1"
}
spoil() { cp -p -- "$1" "$T/spoilt.${1//\//_}"; printf '%s\n' "$2" >> "$1"; }  # spoil <file> <line>
mend() { cp -p -- "$T/spoilt.${1//\//_}" "$1"; }
norender() { printf "error: the template %s doesn't render: kit-info: %s names an unknown key {{%s}}" "$1" "$1" "$2"; }

rules=("$KS"/core/rules/*.md)
FIRST=${rules[0]} MID=$KS/core/agents/reviewer.md LAST=$KS/core/skills/zzz-last/SKILL.md
use bad-first workspace
spoil "$FIRST" 'x {{NO_SUCH_FIRST}}'
refused "an unknown key in the first template" "$KS" workspace "$(norender "$FIRST" NO_SUCH_FIRST)"
mend "$FIRST"
use bad-middle workspace
spoil "$MID" '{{!NO_SUCH_MIDDLE}}x'; spoil "$LAST" '{{NO_SUCH_LAST}}'
refused "unknown keys in a middle and the last template: the first is named" "$KS" workspace "$(norender "$MID" NO_SUCH_MIDDLE)"
mend "$MID"
use bad-last workspace
refused "an unknown key in the last template" "$KS" workspace "$(norender "$LAST" NO_SUCH_LAST)"
mend "$LAST"

AD=$KW/kit/adapter.conf
use two-kit web
spoil "$AD" 'AGENT_REVIEWER=mw-extra'
refused "two sources, a core agent and the kit's" "$KW" web \
  "error: two sources install $HOME/.claude/agents/mw-extra.md: $KW/core/agents/reviewer.md and $KW/kit/claude/agents/mw-extra.md"
mend "$AD"
spoil "$AD" 'AGENT_REVIEWER=mw-planner'
use two-late-bad web
spoil "$KW/core/agents/verifier.md" '{{NO_SUCH_LATER}}'
refused "two sources, then an unknown key: the sources are named" "$KW" web \
  "error: two sources install $HOME/.claude/agents/mw-planner.md: $KW/core/agents/planner.md and $KW/core/agents/reviewer.md"
mend "$KW/core/agents/verifier.md"
use two-early-bad web
spoil "$KW/core/agents/implementer.md" '{{NO_SUCH_EARLIER}}'
refused "an unknown key, then two sources: the template is named" "$KW" web \
  "$(norender "$KW/core/agents/implementer.md" NO_SUCH_EARLIER)"
mend "$KW/core/agents/implementer.md"
mend "$AD"

# ---- failing while it writes: what came before stays -------------------------------------------------------------------
# stopped <label> <step> <path under core/> [<another bad one, later>]
stopped() {
  local f
  use "$1" web
  f=$IH/core/$3
  if_install_with SPEED_BAD="$3 ${4:-}" SPEED_IH="$IH" -- "$KW"
  build_want "$KW" "$3"
  code "$1: exit 1" 1
  eq "$1: the message, and no other" "$IF_ERR" \
    "error: step $2: rendering $f failed: kit-info: $f names an unknown key {{NO_SUCH_LATE}}"
  eq "$1: nothing on stdout" "$IF_OUT" ""
  on_disk "$1"
  eq "$1: no settings, CLAUDE.md, Codex file or manifest" \
    "$(find "$HOME/.claude/settings.json" "$HOME/.claude/CLAUDE.md" "$HOME/.codex" "$CFG/installed.sha256" 2>/dev/null)" ""
  tmp_empty "$1"
}
rules=("$KW"/core/rules/*.md)
stopped late-first 4 "rules/${rules[0]##*/}" agents/reviewer.md
eq "late-first: no agent or skill placed" "$(find "$HOME/.claude" -type f 2>/dev/null)" ""
stopped late-middle 5 agents/reviewer.md skills/zzz-last/SKILL.md
if (( ${#ORDER[@]} > 1 )); then ok; else bad "late-middle: agents before it were placed"; fi
stopped late-last 5 skills/zzz-last/SKILL.md

eq "no network command and no sudo was run" "$(cat "$IF_LOG")" ""
cd "$CORE" || exit 1
finish
