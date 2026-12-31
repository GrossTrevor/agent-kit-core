#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-10-0-ideas T1 (R16, R17): `tools/agent-eval.sh size` leaves out a skill that only the user can start.
#
# Only the exact line `disable-model-invocation: true`, inside a skill's frontmatter, leaves it out. The frontmatter opens
# with `---` on line 1 and closes at the next `---`. Anything else counts as loaded, so a mistake can only make the total
# too big. Each table is compared whole, with exact numbers worked out here.
#
# `size` reads a commit, so the cases are commits of a scratch repo whose rules, agents and skills are all synthetic.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW EVAL_CORE EVAL_REF_CORE
WORK=$(cd "$WORK" && pwd -P)
T="$WORK/t"; mkdir -p "$T"   # the TMPDIR of what's under test, so leftovers show
FLAG='disable-model-invocation: true'
err="" expected="" sum=0

split() {  # split <cmd...>: stdout in $out, stderr in $err, the status in $rc
  out=$(TMPDIR="$T" "$@" 2>"$WORK/err"); rc=$?; err=$(<"$WORK/err")
}
table() { awk 'NR > 1 { print $1, $2, $3 }' <<<"$1"; }

# ---- the scratch core
src="$WORK/src"
copy_core() {
  local x
  mkdir -p "$src/tests" || return 1
  for x in VERSION bin lib hooks templates tools; do cp -R "$CORE/$x" "$src/$x" || return 1; done
  cp -R "$CORE/tests/mocks" "$src/tests/mocks" || return 1
  rm -rf "$src/tools/eval/tasks"
  mkdir -p "$src/rules" "$src/agents" "$src/skills" && git init -q -b main "$src"
}
run copy_core; code "the core is copied into a scratch repo" 0
AE="$src/tools/agent-eval.sh"

commit() {  # commit <tag>
  run git -C "$src" add -A; code "$1: git add" 0
  run git -C "$src" commit -qm "$1"; code "$1: git commit" 0
  run git -C "$src" tag "$1"; code "$1: git tag" 0
}
put() {  # put <file> <text>
  mkdir -p "$src/${1%/*}" && printf '%s' "$2" > "$src/$1"
}
counts() {  # counts <file> <the text of it that every session loads>
  local b
  b=$(printf '%s' "$2" | wc -c); b=$((b))
  sum=$((sum + b)); expected+="$1 $b $((b / 4))"$'\n'
}
wanted() {  # the table for what counts() was told of
  printf '%s' "$expected" | LC_ALL=C sort
  printf 'total %s %s\n' "$sum" "$((sum / 4))"
}
desc() { printf 'description: What %s does.' "$1"; }
loaded() {  # loaded <skill> <text>: a skill that counts, with desc() as its description
  put "skills/$1/SKILL.md" "$2"; counts "skills/$1/SKILL.md" "$(desc "$1")"$'\n'
}
front() {  # front <skill> <line>: a SKILL.md with that line at the end of its frontmatter
  printf -- '---\nname: %s\n%s\n%s\n---\n# Body\nx' "$1" "$(desc "$1")" "$2"
}
near() {  # near <skill> <line>: a line that looks like the flag and isn't it
  loaded "$1" "$(front "$1" "$2")"
  # Were the renderer to tidy the line, the case would test something else.
  run env KIT_ADAPTER="$src/tests/mocks/web/kit/adapter.conf" "$src/bin/kit-info" render "$src/skills/$1/SKILL.md"
  if grep -qxF -- "$2" <<<"$out"; then ok; else bad "fixture: the render keeps $1's line as it's written"; fi
}

# ---- everything that still counts
rule="---"$'\n'"$FLAG"$'\n'"---"$'\n'"A rule is loaded whole."$'\n'
put rules/FLAGGED.md "$rule"; counts rules/FLAGGED.md "$rule"
put agents/flagged.md "$(front flagged "$FLAG")"; counts agents/flagged.md "$(desc flagged)"$'\n'

loaded plain "$(front plain "license: none")"
near is-false 'disable-model-invocation: false'
near capital 'disable-model-invocation: True'
near quoted 'disable-model-invocation: "true"'
near two-spaces 'disable-model-invocation:  true'
near no-space 'disable-model-invocation:true'
near space-at-end "$FLAG "
near return-at-end "$FLAG"$'\r'
near indented "  $FLAG"
near underscores 'disable_model_invocation: true'
near commented "$FLAG # only the user"
near commented-out "# $FLAG"
near longer-key "x-$FLAG"

nl=$'\n'
loaded in-body "---${nl}name: in-body${nl}$(desc in-body)${nl}---${nl}${FLAG}${nl}"
loaded in-body-rules "---${nl}name: in-body-rules${nl}$(desc in-body-rules)${nl}---${nl}Body.${nl}---${nl}${FLAG}${nl}---${nl}"
loaded before-front "${FLAG}${nl}---${nl}name: before-front${nl}$(desc before-front)${nl}---${nl}Body.${nl}"
loaded late-front "${nl}---${nl}name: late-front${nl}$(desc late-front)${nl}${FLAG}${nl}---${nl}Body.${nl}"
loaded never-ends "---${nl}name: never-ends${nl}$(desc never-ends)${nl}${FLAG}${nl}Body.${nl}"
loaded turned "$(front turned "license: none")"
commit loaded

split "$AE" size --core loaded; code "nothing hidden: size exits 0" 0
eq "every near miss counts, and the total is exact" "$(table "$out")" "$(wanted)"

# ---- two hidden skills beside those: one with the flag last, one with it above the description
put skills/hidden-last/SKILL.md "$(front hidden-last "$FLAG")"
put skills/hidden-first/SKILL.md "---${nl}${FLAG}${nl}name: hidden-first${nl}$(desc hidden-first)${nl}---${nl}Body.${nl}"
commit two-hidden
split "$AE" size; code "two hidden skills: size exits 0" 0
eq "a hidden skill has no row and adds nothing to the total" "$(table "$out")" "$(wanted)"
hasnt "and isn't named anywhere" 'hidden-'
eq "size says nothing on stderr" "$err" ""

# ---- the flag is read from the commit, as the rest of the text is
put skills/turned/SKILL.md "$(front turned "$FLAG")"
split "$AE" size; code "an uncommitted flag: size exits 0" 0
eq "a flag that isn't committed hides nothing" "$(table "$out")" "$(wanted)"
commit turned-hidden
split "$AE" size --core two-hidden; code "the commit before: size exits 0" 0
eq "an older commit's skill counts, though HEAD hides it" "$(table "$out")" "$(wanted)"
b=$(printf '%s\n' "$(desc turned)" | wc -c)
sum=$((sum - b)); expected=$(printf '%s' "$expected" | grep -v '^skills/turned/')$'\n'
split "$AE" size; code "a skill that turns hidden: size exits 0" 0
eq "it leaves the table and takes exactly its bytes along" "$(table "$out")" "$(wanted)"

# ---- the smallest case: one that counts, two that don't
find "$src/skills" -mindepth 1 -maxdepth 1 ! -name plain ! -name 'hidden-*' -exec rm -rf {} +
expected="" sum=0
counts rules/FLAGGED.md "$rule"; counts agents/flagged.md "$(desc flagged)"$'\n'
counts skills/plain/SKILL.md "$(desc plain)"$'\n'
commit small
split "$AE" size; code "two hidden beside one that isn't: size exits 0" 0
eq "only the one that isn't hidden counts" "$(table "$out")" "$(wanted)"

# ---- a skill that size can't measure stops it, hidden or not
stops() {  # stops <name> <tag> <what stderr names>
  split "$AE" size --core "$2"; code "$1: size exits 1" 1
  eq "$1: no table and no total" "$out" ""
  if grep -qF -- "$3" <<<"$err"; then ok; else out="stderr: $err"; bad "$1: says which skill"; fi
}
put skills/hidden-mute/SKILL.md "---${nl}name: hidden-mute${nl}${FLAG}${nl}---${nl}Body.${nl}"
commit mute
stops "a hidden skill with no description" mute skills/hidden-mute/SKILL.md
put skills/hidden-mute/SKILL.md "---${nl}name: hidden-mute${nl}${FLAG}${nl}---${nl}$(desc hidden-mute)${nl}"
commit mute-body
stops "a hidden skill with a description only in its body" mute-body skills/hidden-mute/SKILL.md
rm "$src/skills/hidden-mute/SKILL.md"; ln -s nowhere "$src/skills/hidden-mute/SKILL.md"
commit dead-link
stops "a skill that's a dead link" dead-link skills/hidden-mute/SKILL.md
rm "$src/skills/hidden-mute/SKILL.md"; put skills/hidden-mute/SKILL.md/file "$FLAG"
commit folder
# `find -name '*.md'` lists the folder too, so it's a skill whose text can't be read.
stops "a skill that's a folder" folder skills/hidden-mute/SKILL.md

eq "size leaves no temporary files" "$(find "$T" -mindepth 1 | head -n 3)" ""

# ---- the core as it is (R17)
if [[ "$(git -C "$CORE" rev-parse --show-toplevel 2>/dev/null)" == "$(cd "$CORE" && pwd -P)" ]]; then
  for s in ideate triage; do
    run git -C "$CORE" cat-file -e "HEAD:skills/$s/SKILL.md"; code "fixture: the core has the $s skill" 0
  done
  split "$CORE/tools/agent-eval.sh" size; code "this core: size exits 0" 0
  hasnt "this core: no row for ideate or triage" '^skills/(ideate|triage)/'
  has "this core: a skill that isn't hidden has its row" '^skills/spec/SKILL\.md '
  total=$(awk '$1 == "total" { print $2 }' <<<"$out")
  if [[ $total =~ ^[1-9][0-9]{0,8}$ ]] && (( total <= 10728 )); then ok
  else bad "this core: every session loads 10,728 bytes at most (got '$total')"; fi
else
  echo "# skipped: this core isn't its own git repo, so its own size can't be measured here"
fi

finish
