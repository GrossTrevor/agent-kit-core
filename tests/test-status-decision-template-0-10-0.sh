#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks
# `kit-status decision template` (core-0-10-0-context T1: R3, R4, R5, R6, R13), on both mocks:
#   1. R3: exit 0, nothing on stderr, and stdout is tests/fixtures/decision-brief-0.9.1.md byte for byte, with the
#      mock's enable marker, specs directory and proposals directory written here by hand; no `{{` left.
#   2. R4: the same bytes from the main checkout, a directory in it, a linked worktree, a repo with no log, a repo the
#      kit isn't enabled in and a plain directory (and, in the workspace mock, one of its repos). Every file, its mode
#      and time, and every `git status` stay as they were, and nothing is left in TMPDIR.
#   3. R5: any argument, an empty one too: exit 2, nothing on stdout, `usage: kit-status decision template` on stderr.
#   4. A failed render never prints part of the format (design, Failure): in a copy of the core, the template missing,
#      unreadable (skipped as root) or naming an unknown key on its last line gives exit 2, a reason and no stdout.
#   5. R6 [PROPERTY]: the block between the fences with every <...> filled with random words, and one of yes/costly/no
#      and of high/medium/low picked, is taken by `decision add` and lands in the log as written. Unfilled it is
#      refused, and so is a brief with only <option> or only <reason> left.
#   6. R13: an unknown `decision` verb still exits 2, and the usage names template beside the four old verbs.
#   7. --help lists the verb, and the range AGENTS.md states for kit-status prints exactly --help.
# The fixture is the 0.9.1 section with {{KEY}}s that this test fills itself, so it doesn't rest on the renderer.
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees, SEED=<n> another run.
set -uo pipefail
unset HAWTHORNE_RUN KIT_ADAPTER
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
KS="$CORE/bin/kit-status"
FIXTURE="$CORE/tests/fixtures/decision-brief-0.9.1.md"
CASES=50  # on each mock, so 100
SEED=${SEED:-100}
TMP="$WORK/tmp" O="$WORK/stdout" E="$WORK/stderr"
mkdir -p "$TMP"
M="" R="" MAIN="" S="" WANT=""

try() {  # try <dir> <command...>: run it there; stdout in $O, stderr in $E, both in out, the exit status in rc
  local dir=$1; shift
  ( cd "$dir" && TMPDIR="$TMP" "$@" ) > "$O" 2> "$E"; rc=$?
  out="stdout:"$'\n'"$(cat "$O")"$'\n'"stderr:"$'\n'"$(cat "$E")"
  if (( SHOW )); then printf '\n$ %s\n%s\n' "$*" "$out"; fi
}
silent() { if [[ ! -s "$2" ]]; then ok; else bad "$1"; fi; }
err_has() { if grep -qE -- "$2" "$E"; then ok; else bad "$1 (wanted /$2/ on stderr)"; fi; }
is_format() {  # is_format <label>: the last try printed the whole format and nothing else
  code "$1: exit 0" 0
  silent "$1: nothing on stderr" "$E"
  if cmp -s "$WANT" "$O"; then ok; else out=$(diff "$WANT" "$O"); bad "$1: stdout is the 0.9.1 format with this kit's values"; fi
}
snap() {  # every path under $R and HOME with its type, mode, size, time and sum, then each repo's git status
  local g
  while IFS= read -r g; do
    printf 'status %s\n' "$g"; GIT_OPTIONAL_LOCKS=0 git -C "${g%/.git}" status --porcelain --untracked-files=all
  done < <(find "$R" -name .git -prune -print | LC_ALL=C sort)
  find "$R" "$HOME" -printf '%p %y %m %s %T@ %l\n' | LC_ALL=C sort
  find "$R" "$HOME" -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum
}

setup() {  # setup <mock>: its places under $R; the main checkout (or workspace) is $MAIN, the wanted text $WANT
  local marker text
  M=$1 R="$WORK/$1" MAIN="$WORK/$1/main" WANT="$WORK/$1.want"
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  mkdir -p "$R/plain" "$R/nolog"
  new_git "$R/not-enabled"
  PLACES=("$MAIN" "$R/nolog" "$R/not-enabled" "$R/plain" "$R/wt")
  case "$1" in
    web)
      marker=.kit/mock.conf S=docs/specs
      new_git "$MAIN"; new_git "$R/nolog" ;;
    workspace)
      marker=.wskit/kit.conf S=specs
      new_git "$MAIN/src/pkga"; new_git "$R/nolog/src/pkga"
      git -C "$MAIN/src/pkga" worktree add -q -b agent-wt "$R/wt" main || { echo "Bail out! no linked worktree ($M)" >&2; exit 2; }
      PLACES+=("$MAIN/src/pkga") ;;
  esac
  mkdir -p "$MAIN/${marker%/*}" "$R/nolog/${marker%/*}" "$MAIN/$S"
  printf 'BASE_BRANCH=main\n' > "$MAIN/$marker"; printf 'BASE_BRANCH=main\n' > "$R/nolog/$marker"
  printf '# Decisions — repo\n\nSynthetic.\n' > "$MAIN/$S/decisions.md"
  PLACES+=("$MAIN/$S")
  if [[ "$1" == web ]]; then
    git -C "$MAIN" add .kit docs; git -C "$MAIN" commit -qm kit
    git -C "$R/nolog" add .kit; git -C "$R/nolog" commit -qm kit
    git -C "$MAIN" worktree add -q -b agent-wt "$R/wt" main || { echo "Bail out! no linked worktree ($M)" >&2; exit 2; }
  fi
  text=$(<"$FIXTURE")
  text=${text//'{{ENABLE_MARKER}}'/"$marker"}
  text=${text//'{{SPECS_DIR}}'/"$S"}
  text=${text//'{{PROPOSALS_DIR}}'/docs/proposals}
  printf '%s\n' "$text" > "$WANT"
  if grep -qF '{{' "$WANT"; then out=$(grep -nF '{{' "$WANT"); bad "$M: the fixture has a key this test doesn't fill"; fi
}

# ---- 1 and 2: the format, from anywhere, writing nothing ----
places() {
  local d before after
  before=$(snap)
  for d in "${PLACES[@]}"; do
    try "$d" "$KS" decision template
    is_format "$M: R3, R4: from ${d#"$R"/}"
    if grep -qF '{{' "$O"; then bad "$M: R3: a {{ is left, from ${d#"$R"/}"; else ok; fi
  done
  after=$(snap)
  if [[ "$before" == "$after" ]]; then ok; else out=$(diff <(echo "$before") <(echo "$after")); bad "$M: R4: every file and git status as before"; fi
  out=$(find "$TMP" -mindepth 1); eq "$M: R4: nothing left in TMPDIR" "$out" ""
}

# ---- 3: no arguments ----
args() {
  local d a
  for d in "$MAIN" "$R/plain"; do
    for a in x repo --json --help --quiet-if-none ""; do
      try "$d" "$KS" decision template "$a"
      code "$M: R5: template '$a' in ${d#"$R"/}" 2
      silent "$M: R5: template '$a' in ${d#"$R"/}: nothing on stdout" "$O"
      err_has "$M: R5: template '$a' in ${d#"$R"/}: the usage line" 'usage: kit-status decision template'
    done
  done
  try "$MAIN" "$KS" decision template a b
  code "$M: R5: two arguments" 2; silent "$M: R5: two arguments: nothing on stdout" "$O"
  err_has "$M: R5: two arguments: the usage line" 'usage: kit-status decision template'
}

# ---- 4: half a format is never printed ----
refuses() {  # refuses <what> <reason ERE>: the copy's command, in the main checkout and a plain directory
  local d
  for d in "$MAIN" "$R/plain"; do
    try "$d" "$COPY/bin/kit-status" decision template
    code "$M: $1, in ${d#"$R"/}: exit 2" 2
    silent "$M: $1, in ${d#"$R"/}: nothing on stdout" "$O"
    err_has "$M: $1, in ${d#"$R"/}: says why" "$2"
  done
}
failures() {
  local t
  COPY="$WORK/$M-core"; t="$COPY/templates/decision-brief.md"
  mkdir -p "$COPY"
  cp -R "$CORE/VERSION" "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/templates" "$COPY/"
  try "$MAIN" "$COPY/bin/kit-status" decision template
  is_format "$M: control: the copy of the core prints the format"
  # The lines above the bad key are good ones, so a renderer that prints as it goes has printed them by then.
  printf 'A good line.\nMarker {{ENABLE_MARKER}}.\nThen {{NO_SUCH_KEY}}.\n' > "$t"
  refuses "an unknown key after good lines" 'NO_SUCH_KEY'
  printf 'A good line.\nMarker {{ENABLE_MARKER}}.\n{{?NO_SUCH_KEY}}Then more.\n' > "$t"
  refuses "an unknown key in a condition, after good lines" 'NO_SUCH_KEY'
  printf 'A good line.\n' > "$t"; chmod 000 "$t"
  if [[ -r "$t" ]]; then echo "# $M: this user reads a mode 000 file (root?): the unreadable template is not tested"
  else refuses "an unreadable template" 'decision-brief\.md'; fi
  rm -f "$t"
  refuses "a missing template" 'decision-brief\.md'
}

# ---- 5: a filled format is a complete brief ----
WORDS=(apple "can't" café '`code`' '$HOME' 'a&b' '50%' 'back\slash' '"quoted"' '*' T3 docs/x.md:12 – maybe slower cheap vendor
  milestone two weeks 'e.g.' '(guess)' low yes '#4' "'single'" '~20')
words() {  # words <least> <most>: sets W to that many random words. No subshell: RANDOM stays seeded
  local i n=$(($1 + RANDOM % ($2 - $1 + 1)))
  W=""
  for (( i = 0; i < n; i++ )); do W+="${W:+ }${WORDS[RANDOM % ${#WORDS[@]}]}"; done
}
fill() {  # fill <question's tail> [<placeholder to leave>]: sets BRIEF to $BLOCK, filled
  local rest=$BLOCK tag pick
  BRIEF=""
  while [[ "$rest" == *"<"*">"* ]]; do
    BRIEF+=${rest%%<*}; rest=${rest#*<}
    tag=${rest%%>*}; rest=${rest#*>}
    if [[ -n "${2:-}" && "$tag" == "$2" ]]; then BRIEF+="<$tag>"; continue; fi
    words 1 6
    case "$tag" in
      n) W=$((RANDOM % 90)) ;;
      "the decision, as a question") W+=" $1?" ;;
    esac
    BRIEF+="$W"
  done
  BRIEF+=$rest
  pick=(yes costly no); BRIEF=${BRIEF/'yes/costly/no'/"${pick[RANDOM % 3]}"}
  pick=(high medium low); BRIEF=${BRIEF/'high/medium/low'/"${pick[RANDOM % 3]}"}
}
add() { printf '%s\n' "$BRIEF" > "$WORK/brief.md"; try "$MAIN" "$KS" decision add "$1" --file "$WORK/brief.md" --by t; }
refused() {  # refused <label>: add takes $BRIEF for incomplete, and the log stays as it was
  local log="$MAIN/$S/briefs/decisions.md" before after
  before=$(cat "$log" 2>&1); add briefs
  code "$M: R6: $1 is refused" 2
  err_has "$M: R6: $1: says it isn't complete" 'this brief is not complete'
  err_has "$M: R6: $1: names the placeholders" 'template placeholders'
  after=$(cat "$log" 2>&1); eq "$M: R6: $1: the log is as before" "$after" "$before"
}
property() {
  local i log="$MAIN/$S/briefs/decisions.md" body lines n
  try "$MAIN" "$KS" decision template
  BLOCK=$(awk '/^```/ { if (on) exit; on = 1; next } on' "$O")
  if [[ "$BLOCK" != '### D-<'*'<option>'*'<reason>'* ]]; then
    bad "$M: R6: no fenced format to fill, so its $CASES cases can't run"; return
  fi
  mkdir -p "$MAIN/$S/briefs"; printf '# briefs\n\nSynthetic.\n' > "$MAIN/$S/briefs/requirements.md"
  RANDOM=$SEED
  for (( i = 1; i <= CASES; i++ )); do
    fill "in case $i"
    if [[ "$BRIEF" =~ \<[^\>]*\> ]]; then out=$BRIEF; bad "$M: case $i (seed $SEED): this test left a placeholder"; continue; fi
    add briefs
    body=${BRIEF#*$'\n'}; mapfile -t lines <<<"$body"; n=${#lines[@]}
    if [[ "$rc" == 0 && -s "$O" && "$(tail -n "$n" "$log" 2>/dev/null)" == "$body" ]]; then ok
    else out+=$'\n'"brief:"$'\n'"$BRIEF"; bad "$M: R6: case $i (seed $SEED): add takes the filled format as written"; fi
  done
  eq "$M: R6: the log holds every case" "$(grep -cE '^### D-[0-9]+: .* in case [0-9]+\?' "$log" 2>/dev/null)" "$CASES"
  BRIEF=$BLOCK; refused "the format as printed"
  fill "with an option left" option; refused "a brief with only <option> left"
  fill "with a reason left" reason; refused "a brief with only <reason> left"
}

# ---- 6: the other verbs ----
verbs() {
  local v verb
  for v in bogus templates ""; do
    try "$MAIN" "$KS" decision ${v:+"$v"}
    code "$M: R13: decision '$v' exits 2" 2
    silent "$M: R13: decision '$v': nothing on stdout" "$O"
    for verb in add answer list show template; do
      err_has "$M: R13: decision '$v': the usage names $verb" "usage: kit-status decision (.*[^a-z])?$verb([^a-z]|\$)"
    done
  done
}

for mock in web workspace; do
  setup "$mock"; places; args; failures; verbs; property
done

# ---- 7: the help ----
unset KIT_ADAPTER
try "$WORK" "$KS" --help
code "--help" 0
help=$(<"$O")
if grep -qE '^#   kit-status decision template( |$)' <<<"$help"; then ok; else bad "--help lists kit-status decision template"; fi
range=$(grep -oE '`kit-status` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
if [[ -n "$range" ]]; then ok; else out=""; bad "AGENTS.md states kit-status's --help range"; fi
eq "AGENTS.md's kit-status range prints exactly --help" "$(sed -n "${range:-1,1}p" "$KS")" "$help"
last=$(awk 'NR > 1 && !/^#/ { print NR - 1; exit }' "$KS")
eq "AGENTS.md's kit-status range is the whole header" "$range" "2,$last"

finish
