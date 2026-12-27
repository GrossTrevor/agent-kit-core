#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-10-0-context T4: how much text every session loads (R1), WORKFLOW-RULES.md's headings (R11), and the agents'
# and skills' `description:` lines (R12), on the source and on both mock kits' renders.
# Needs no git history: the size is measured in a scratch repo. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN KIT_ADAPTER EVAL_CORE EVAL_REF_CORE
KI="$CORE/bin/kit-info"

# 70% of the 15,330 bytes `tools/agent-eval.sh size` gives for 0.9.1 (R1). Over it, shorten the text: don't raise this.
LIMIT=10731

# The `#` and `##` headings of 0.9.1's WORKFLOW-RULES.md, in order. @KIT@ stands for the kit's name.
HEADINGS='# Workflow rules for coding agents in a @KIT@ repo
## Definition of done
## Production, data and secrets
## Monorepos
## How work flows'

# ---- R1: the always-loaded text ------------------------------------------------------------------------------------
# `size` measures a commit of a repo whose root is the core, which a kit's vendored core/ isn't.
scratch_core() {  # scratch_core <dir>
  local x
  mkdir -p "$1/tests" || return 1
  for x in VERSION bin lib hooks rules agents skills templates tools; do cp -R "$CORE/$x" "$1/$x" || return 1; done
  cp -R "$CORE/tests/mocks" "$1/tests/mocks" || return 1
  rm -rf "$1/tools/eval/tasks"
  git init -q -b main "$1" && git -C "$1" config user.name Test && git -C "$1" config user.email test@example.invalid \
    && git -C "$1" add -A && git -C "$1" commit -qm "the core under test"
}
src="$WORK/src"
run scratch_core "$src"; code "the core is copied into a scratch repo" 0
out=$("$src/tools/agent-eval.sh" size --core HEAD 2>"$WORK/err"); rc=$?
rows=$out
if (( rc != 0 )); then out+=$'\n'"stderr: $(<"$WORK/err")"; fi
code "size measures it" 0
total=$(awk '$1 == "total" { print $2 }' <<<"$rows")
if [[ ! $total =~ ^[1-9][0-9]{0,8}$ ]]; then
  bad "size prints one total, a number of bytes (got '$total')"
elif (( total > LIMIT )); then
  bad "the always-loaded text is at most $LIMIT bytes (it's $total, $((total - LIMIT)) over)"
else ok; fi

# ---- R11: no heading of WORKFLOW-RULES.md renamed, removed or moved --------------------------------------------------
headings() { awk '/^[ \t]*(```|~~~)/ { fence = !fence; next } !fence && /^##? /' "$1"; }
render() {  # render <mock> <source> <output>
  run env KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf" "$KI" render "$2" "$3"
  code "$1: ${2#"$CORE/"} renders" 0
}
WF="$CORE/rules/WORKFLOW-RULES.md"
eq "source: WORKFLOW-RULES.md's headings are 0.9.1's, in order" "$(headings "$WF")" "${HEADINGS/@KIT@/"{{KIT_NAME}}"}"
for m in web workspace; do
  kit=$(awk -F= '$1 == "KIT_NAME" { print $2 }' "$CORE/tests/mocks/$m/kit/adapter.conf")
  render "$m" "$WF" "$WORK/$m-workflow.md"
  eq "$m: WORKFLOW-RULES.md's headings are 0.9.1's, in order" "$(headings "$WORK/$m-workflow.md")" "${HEADINGS/@KIT@/"$kit"}"
done

# ---- R12: every description is one line of plain YAML ----------------------------------------------------------------
# front <file>: the lines between the first two `---`. Prints nothing when the front matter never closes.
front() { awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { printf "%s", b; exit } { b = b $0 "\n" }' "$1"; }
plain_yaml() {  # plain_yaml <name> <value>: an unquoted value that YAML reads back as it's written
  local why="" marks="\"'[]{}<>|&*!%@\`#,"
  out="description: $2"
  if [[ $2 != *[![:space:]]* ]]; then why="is empty"
  elif [[ $marks == *"${2:0:1}"* || $2 =~ ^[-?:]([[:space:]]|$) ]]; then why="opens with a YAML mark"
  elif [[ $2 == *": "* || $2 == *: ]]; then why="has a colon and a space, or ends in a colon"
  elif [[ $2 == *" #"* ]]; then why="has a space and a #, which starts a comment"; fi
  if [[ -z $why ]]; then ok; else bad "$1: the description $why"; fi
}
keeps() {  # keeps <mock> <skill> <text>...: the shortened description still has each text
  local m=$1 s=$2 t; shift 2
  out=$(front "$WORK/$m/skills/$s/SKILL.md" | grep '^description:')
  for t in "$@"; do
    if [[ $out == *"$t"* ]]; then ok; else bad "$m: the $s skill's description keeps '$t'"; fi
  done
}

files=()
while IFS= read -r -d '' f; do files+=("${f#"$CORE/"}"); done \
  < <(find "$CORE/agents" -maxdepth 1 -type f -name '*.md' -print0; find "$CORE/skills" -mindepth 2 -maxdepth 2 -name SKILL.md -print0)
# 0.9.1 has five agents and nine skills: fewer means the list above went wrong and the loop below checks too little.
out=$(printf '%s\n' ${files[@]+"${files[@]}"})
if (( ${#files[@]} >= 14 )); then ok; else bad "found the agents and skills (${#files[@]}, wanted 14 or more)"; fi

for m in web workspace; do
  for f in ${files[@]+"${files[@]}"}; do
    mkdir -p "$WORK/$m/${f%/*}"
    render "$m" "$CORE/$f" "$WORK/$m/$f"
    fm=$(front "$WORK/$m/$f")
    eq "$m: $f has one description: line in its front matter" "$(grep -c '^description:' <<<"$fm")" 1
    # An indented line after it would be part of the value, and `size` wouldn't count it.
    out=$fm
    if awk 'on && /^[ \t]/ { found = 1 } { on = /^description:/ } END { exit !found }' <<<"$fm"; then
      bad "$m: $f: the description is one line"
    else ok; fi
    v=$(awk '/^description:/ { sub(/^description:[ \t]*/, ""); print; exit }' <<<"$fm")
    plain_yaml "$m: $f" "$v"
  done
  keeps "$m" decide /decide "Use for"
  keeps "$m" hawthorne /hawthorne "Use for"
  keeps "$m" moab /moab "Use for"
  keeps "$m" onboard "after it is enabled"
  keeps "$m" status "Use when"
done

finish
