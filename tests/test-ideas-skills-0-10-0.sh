#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, regexes and markdown
# core-0-10-0-ideas T3 (R8 to R15): the texts of skills/ideate/SKILL.md and skills/triage/SKILL.md, as rendered for both
# mocks, each with a second opinion and without one, and for one kit whose second opinion has another name and command.
# `check <dir>` is every check, on one kit's renders; it leaves the ids of the failed ones in RED.
#   - Rules (`want`, `absent`): a pattern the text must or must not hold, in the whole text or in one part of it. A space
#     in a pattern matches any whitespace, line breaks included. Patterns hold a number and its noun or a few words, so
#     the sentences around them can be reworded.
#   - braces, flag, numbers, paths, targets, commands, runs: see their code. `runs` takes each `kit-status` command from
#     the text, fills its placeholders and runs it on a scratch backlog. The second opinion's command is only read.
# The texts passed when this test was written, so changed copies are its proof: each check has at least one that turns
# it red, on every kit, and `proved` fails for a check that has none. The unchanged twin of each copy is the render.
# Not held here: /triage's `drop` step has the lead write the reason "to a file" and names no path (R10).
# Synthetic data only; no git history needed. SHOW=1 lists each copy with the checks it turned red.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset CORE_HOME BRANCH_PREFIX WORKSPACE_MODE WORKSPACE_REPOS SPECS_TRACKED KIT_STATUS_NOW GIT_DIR GIT_WORK_TREE
unset AGENT_ISOLATION CLAUDE_PROJECT_DIR IDENTIFIER_PATTERNS XDG_STATE_HOME
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" LC_ALL=C TZ=UTC
KI="$CORE/bin/kit-info" KS="$CORE/bin/kit-status"
NL=$'\n'
mkdir -p "$WORK/scratch" || exit 2
cd "$WORK/scratch" || exit 2

# ---- The rules -------------------------------------------------------------------------------------------------------
R_ID=() R_SKILL=() R_PART=() R_KITS=() R_RE=() R_ADD=()
want() { R_ID+=("$1"); R_SKILL+=("$2"); R_PART+=("$3"); R_KITS+=("$4"); R_RE+=("$5"); R_ADD+=(''); }
absent() { R_ID+=("$1"); R_SKILL+=("$2"); R_PART+=(all); R_KITS+=("$3"); R_RE+=("$4"); R_ADD+=("$5"); }  # $5: what a changed copy adds

# want <id> <skill> <part> <kits: any|with|without> <pattern>; @ASK@ and @NAME@ are the kit's own
for s in ideate triage; do
  want "$s-name" "$s" front any "${NL}name: $s$NL"
  want "$s-ask" "$s" before-start any 'how many agents[^#]*user (agrees|confirms|says yes)'
  want "$s-read-only" "$s" agents any 'read-only [^.#]*agent'
  want "$s-no-change" "$s" agents any '[Cc]hange no file'
  want "$s-data" "$s" intro any 'is data[^#]*instruction[^.#]*(isn.t|not|never)'
  want "$s-unattended" "$s" intro any 'HAWTHORNE_RUN[^.#]*stop'
  want "$s-never-writes" "$s" intro any 'never writes [^.#]*spec[^.#]*plan[^.#]*decision log[^.#]*code'
  want "$s-only-backlog" "$s" intro any 'only to the backlog'
done
want cap-lenses ideate intro any '4 lenses[^.#]*[^0-9.#]6[^0-9]'
want cap-ideas ideate intro any '[^0-9]5 ideas'
want cap-shown ideate intro any '[^0-9]7 ideas'
want cap-judge ideate intro any '[^0-9]1 judge'
want cap-entries triage intro any '[^0-9]5 entries[^.#]*[^0-9.#]8[^0-9]'
want cap-agents triage intro any '[^0-9]1 agent'
want ideate-picks ideate intro any 'only what the user picks'
want ideate-nothing-else ideate all any 'nothing else'
want ideate-asks-first ideate before-add any 'question tool'
want ideate-whole-backlog ideate all any '`kit-status backlog list[^`]* --status all'
want ideate-already-there ideate all any '[Dd]rop [^.]*already there'
want ideate-stays-dropped ideate all any 'user dropped [^.]*stays dropped'
want ideate-add ideate all any '`kit-status backlog add '
want triage-every-entry triage all any 'every entry (in|of) the batch'
want triage-chosen triage all any 'only what the user (chose|chooses)|Only what the user (chose|chooses)'
want triage-asks-first triage before-set any 'question tool'
want triage-note triage all any '`kit-status backlog note '
want triage-set triage all any '`kit-status backlog set '
want triage-list triage all any '`kit-status backlog list '
want triage-kind triage all any '`--kind`'
want triage-target triage all any '`--target`'
want ideate-agent-judge ideate all any 'judge is one [^.#]*agent'
want ideate-fallback ideate all with 'use the agent[^.#]*instead'
want ideate-prompt ideate all with '`Read \.agent/tmp/ideate-judge\.md\.[^`]*Change no file'
# The same patterns on /decide's render: "the form /decide uses" holds only while both texts have it.
for s in ideate decide; do
  want "$s-so-command" "$s" all with '`@ASK@`'
  want "$s-so-whole" "$s" all with 'whole command, with no `cd`, pipe, redirect or env prefix'
  want "$s-so-timeout" "$s" all with '[^0-9]600000 ms'
  want "$s-so-error" "$s" all with '`@NAME@ second opinion: NOT RUN \(<error>\)`'
  want "$s-so-late" "$s" all with '`@NAME@ second opinion: NOT RUN \(no result after 10 minutes\)`'
  want "$s-so-no-retry" "$s" all with '(don.t|never|not) retry'
done
for s in ideate triage; do
  absent "$s-no-name" "$s" without '@NAME@|[Cc]odex' 'Or ask @NAME@.'
  absent "$s-no-not-run" "$s" without 'NOT RUN' 'Say NOT RUN.'
  absent "$s-no-timeout" "$s" without '600000' 'Wait 600000 ms.'
done
OTHER_IDS=(read braces ideate-flag triage-flag numbers paths targets commands runs)

# ---- Reading a text ----------------------------------------------------------------------------------------------------
declare -A TXT RAN PROVED
RED='' WHY=''
red() { [[ " $RED " == *" $1 "* ]] || RED="${RED:+$RED }$1"; WHY+="$1: ${2:0:300}$NL"; }

literal() {  # literal <text>: it as a pattern, in LIT
  local i c
  LIT=''
  for (( i = 0; i < ${#1}; i++ )); do
    c=${1:i:1}
    case "$c" in '.'|'['|']'|'('|')'|'*'|'+'|'?'|'{'|'}'|'|'|'^'|'$'|\\) LIT+="\\$c" ;; *) LIT+=$c ;; esac
  done
}
pattern() {  # pattern <rule number>: its regex for the kit being checked, in RE
  local a
  RE=${R_RE[$1]}
  literal "$ASK"; a=$LIT
  literal "$NAME"
  RE=${RE//@ASK@/"$a"}; RE=${RE//@NAME@/"$LIT"}
  RE=${RE// /[[:space:]]+}
}
START_RE='[Ss]tart[[:space:]][^.#]*agent'
part() {  # part <name> <text>: that part, a piece of the text as it stands, in PART; empty when there isn't one
  local m b t
  PART=''
  case "$1" in
    all) PART=$2 ;;
    front) [[ "$2" == "---$NL"*"$NL---$NL"* ]] || return 0; t=${2#*"$NL---$NL"}; PART=${2%"$NL---$NL$t"}$NL ;;
    intro) PART=${2%%"$NL## "*} ;;
    before-start|agents)
      [[ "$2" =~ $START_RE ]] || return 0
      m=${BASH_REMATCH[0]}; b=${2%%"$m"*}
      if [[ "$1" == before-start ]]; then PART=$b; return 0; fi
      t=${2#*"$m"}; PART="${b##*"$NL## "}$m${t%%"$NL## "*}" ;;
    before-add|before-set)
      m="\`kit-status backlog ${1#before-} "
      [[ "$2" != *"$m"* ]] || PART=${2%%"$m"*} ;;
  esac
}
# spans <text>: each code span and each line of a fenced block, as it stands in RAW and with its line breaks joined in
# SPAN; the rest of the text in OUTSIDE.
spans() {
  local t='' line in_fence=0 s
  local fence='^[[:space:]]*```'
  RAW=() SPAN=() OUTSIDE=''
  while IFS= read -r line; do
    if [[ "$line" =~ $fence ]]; then in_fence=$(( 1 - in_fence )); continue; fi
    if (( in_fence )) && [[ -n "$line" ]]; then line="\`$line\`"; fi
    t+=$line$NL
  done <<<"$1" || return 1
  while [[ "$t" == *'`'*'`'* ]]; do
    OUTSIDE+=${t%%\`*}; t=${t#*\`}
    s=${t%%\`*}; t=${t#*\`}
    RAW+=("$s")
    s=${s//$NL/ }
    while [[ "$s" == *'  '* ]]; do s=${s//  / }; done
    s=${s# }; SPAN+=("${s% }")
  done
  OUTSIDE+=$t
}

# ---- Running a command from the text -----------------------------------------------------------------------------------
place() {  # place <mock>: an enabled repo or workspace, with a backlog of two entries
  local p="$WORK/place/$1" n
  if [[ "$1" == web ]]; then new_git "$p"; mkdir -p "$p/.kit"; printf 'BASE_BRANCH=main\n' > "$p/.kit/mock.conf"
  else mkdir -p "$p/.wskit"; printf 'BASE_BRANCH=main\n' > "$p/.wskit/kit.conf"; new_git "$p/src/pkga"; fi
  mkdir -p "$p/$(<"$WORK/$1-with/specs")"
  {
    printf '# Backlog\n\nWork found but not done.\n'
    for n in 1 2; do
      printf '\n### B-%s: Synthetic entry %s\n- **Kind:** idea · **Size:** M · **Target:** v0.1.0\n' "$n" "$n"
      printf -- '- **Status:** open · **Filed:** 2026-12-01 by lead\n- **Source:** none\n- **Revisit when:** none\n\nText %s.\n' "$n"
    done
  } > "$WORK/place/$1.backlog"
  printf 'A synthetic text.\n' > "$p/text.md"
}
# try <command>: it on a fresh copy of the backlog of the mock being checked, in TRIED: empty when it exits 0 and did
# something (a writer changed the file, a reader printed the entry). The answer is kept, as the copies share commands.
try() {
  local key="$MOCK|$1" p="$WORK/place/$MOCK" bl o r argv=()
  if [[ -z "${RAN[$key]+x}" ]]; then
    bl="$p/$(<"$WORK/$MOCK-with/specs")/backlog.md"
    cp "$WORK/place/$MOCK.backlog" "$bl" || exit 2
    eval "argv=($1)"  # commands() let through only words, spaces, commas and double quotes
    o=$(cd "$p" && KIT_ADAPTER="$CORE/tests/mocks/$MOCK/kit/adapter.conf" timeout 60 "$KS" "${argv[@]:1}" 2>&1); r=$?
    RAN[$key]=''
    if (( r != 0 )); then RAN[$key]="exit $r: $o"
    elif [[ "$1" =~ ^kit-status\ backlog\ (list|show) ]]; then [[ "$o" == *B-1* ]] || RAN[$key]="it printed no entry: $o"
    elif cmp -s "$WORK/place/$MOCK.backlog" "$bl"; then RAN[$key]='it changed nothing'; fi
  fi
  TRIED=${RAN[$key]}
}
fill() {  # fill <command>: its placeholders filled in, in FILLED
  local c=$1
  c=${c//'B-<n>'/B-1}; c=${c//'B-<m>'/B-2}; c=${c//'<S|M|L>'/S}; c=${c//'<file>'/text.md}
  c=${c//'<title>'/A synthetic title}; c=${c//'<date>'/2026-12-31}; c=${c//'<lens>'/perf}
  c=${c//'<slug>'/synthetic-slug}; c=${c//'<where>'/v0.1.0}; c=${c//'<milestone>'/v0.2.0}
  FILLED=$c
}
# commands <skill> <text>: every code span is something this knows, or it's red. A writer is one of the three backlog
# verbs. A command it can't read is red too, never skipped.
commands() {
  local s i flags=() lists=() v f
  local ok_cmd='^kit-status backlog (add|note|set|list|show)( |$)' safe='^[A-Za-z0-9 ./_,"-]+$'
  local plain='^(--)?[a-z][a-z-]*$|^[A-Z][A-Z_]+$|^<[a-z]+>$|^\[[a-z]+\]$|^/[a-z-]+( [^/]*)?$|^[A-Z][a-z]+ [^;|&]*\.$'
  local path='^[^ ]*/[^ ]*$|^[^ ]+\.[a-z]+$'
  spans "$2" || { red commands "$1: the text can't be read"; return 0; }
  [[ "$OUTSIDE" != *kit-status* ]] || red commands "$1: kit-status stands outside a code span"
  [[ "$OUTSIDE" != *'`'* ]] || red commands "$1: a code span has no end"
  for i in "${!SPAN[@]}"; do
    s=${SPAN[$i]}
    if [[ "$s" == 'kit-status backlog' ]]; then continue  # the tool's name
    elif [[ "$s" == *kit-status* ]]; then
      fill "$s"
      if ! [[ "$s" =~ $ok_cmd ]]; then red commands "$1: not one of add, note, set, list and show: $s"; continue; fi
      v=${FILLED//[^\"]/}
      if ! [[ "$FILLED" =~ $safe ]] || (( ${#v} % 2 )); then red commands "$1: can't read this command: $s"; continue; fi
      [[ "$s" != 'kit-status backlog list'* ]] || lists+=("$FILLED")
      try "$FILLED"
      [[ -z "$TRIED" ]] || red runs "$1: $FILLED: $TRIED"
    elif [[ "$s" =~ $plain ]]; then
      if [[ "$s" == --* ]]; then flags+=("$s"); fi
    elif [[ "$s" == 'git log' || "$s" == 'merge B-<m>' || "$s" == "$ASK" || "$s" == "$NAME second opinion: NOT RUN ("*')' ]]; then :
    elif [[ "$s" =~ $path ]]; then
      case "$s" in
        *..*) red paths "$1: $s" ;;
        .agent/tmp/*|.agent/review/|"$SPECS/backlog.md") ;;
        *) red paths "$1: $s" ;;
      esac
    else red commands "$1: can't tell what this is: $s"; fi
  done
  # /triage gives its list's filters as bare options; /ideate's bare options are its own.
  [[ "$1" == triage ]] || return 0
  for s in "${lists[@]}"; do
    for f in "${flags[@]}"; do
      case "$f" in --kind) v=idea ;; --target) v=v0.1.0 ;; *) v=synthetic ;; esac
      try "$s $f $v"
      [[ -z "$TRIED" ]] || red runs "$1: $s $f $v: $TRIED"
    done
  done
}

# ---- The checks --------------------------------------------------------------------------------------------------------
check() {  # check <dir>: a kit's renders and facts
  local s i t rest n noun hit re
  local num='(^|[^0-9])([0-9]+)[[:space:]]+(lens|idea|judge|entr|agent)' tgt='[Ww]rite[[:space:]][^`#]*[[:space:]]to[[:space:]]+`([^`]+)`'
  RED='' WHY=''
  MOCK=$(<"$1/mock"); MODE=$(<"$1/mode"); ASK=$(<"$1/ask"); NAME=$(<"$1/name"); SPECS=$(<"$1/specs")
  for s in ideate triage decide; do
    TXT[$s]=''
    if [[ -f "$1/$s.md" && -r "$1/$s.md" && -s "$1/$s.md" ]]; then TXT[$s]=$(<"$1/$s.md")$NL; else red read "$1/$s.md"; fi
  done
  [[ -z "$RED" ]] || return 0
  for i in "${!R_ID[@]}"; do
    [[ "${R_KITS[$i]}" == any || "${R_KITS[$i]}" == "$MODE" ]] || continue
    part "${R_PART[$i]}" "${TXT[${R_SKILL[$i]}]}"
    pattern "$i"
    hit=0; if [[ "$PART" =~ $RE ]]; then hit=1; fi
    if [[ -n "${R_ADD[$i]}" ]]; then (( ! hit )) || red "${R_ID[$i]}" "must not hold /$RE/"
    else (( hit )) || red "${R_ID[$i]}" "wanted /$RE/ in: ${R_PART[$i]}"; fi
  done
  for s in ideate triage; do
    t=${TXT[$s]}
    [[ "$t" != *'{{'* ]] || red braces "$s holds {{"
    part front "$t"
    [[ "$PART" == *"${NL}disable-model-invocation: true$NL"* ]] || red "$s-flag" 'not in the frontmatter'
    rest=$t
    while [[ "$rest" =~ $num ]]; do
      n=${BASH_REMATCH[2]} noun=${BASH_REMATCH[3]} hit=${BASH_REMATCH[0]}; rest=${rest#*"$hit"}
      case "$noun $n" in 'lens 4'|'lens 6'|'idea 5'|'idea 7'|'judge 1'|'entr 5'|'entr 8'|'agent 1') ;; *) red numbers "$s: $hit" ;; esac
    done
    rest=$t; n=0; re=$tgt
    while [[ "$rest" =~ $re ]]; do
      hit=${BASH_REMATCH[0]} noun=${BASH_REMATCH[1]}; rest=${rest#*"$hit"}; n=$((n + 1))
      if [[ "$noun" != .agent/tmp/* || "$noun" == *..* ]]; then red targets "$s writes by hand to $noun"; fi
    done
    (( n )) || red targets "$s names no file it writes by hand"
    commands "$s" "$t"
  done
}

# ---- Changed copies ----------------------------------------------------------------------------------------------------
# copy <label> <skill> <new text> <id> [only]: this kit's renders with one text changed turn <id> red, and with `only`
# nothing else.
copy() {
  local d="$WORK/copy"
  if [[ "$3" == "${ORIG[$2]}" ]]; then out="the text is the same"; bad "$KIT: $1: the copy is changed"; return 0; fi
  rm -rf "$d"; cp -R "$WORK/$KIT" "$d" && printf '%s' "$3" > "$d/$2.md" || exit 2
  judge_copy "$1" "$4" "${5:-}"
}
judge_copy() {  # judge_copy <label> <id> <only>
  check "$WORK/copy"
  if (( SHOW )); then printf '%s: %s -> %s\n' "$KIT" "$1" "$RED"; fi
  out="red: $RED$NL$WHY"
  if [[ " $RED " != *" $2 "* ]] || [[ -n "$3" && "$RED" != "$2" ]]; then bad "$KIT: $1 turns ${3:+only }$2 red"; return 0; fi
  ok; PROVED["$KIT $2"]=1
}
rule_copies() {  # each rule's own copies: what it matches taken out, moved to the end, or its numbers changed
  local i id s t p p2 m n k
  for i in "${!R_ID[@]}"; do
    [[ "${R_KITS[$i]}" == any || "${R_KITS[$i]}" == "$MODE" ]] || continue
    id=${R_ID[$i]} s=${R_SKILL[$i]}; t=${ORIG[$s]}
    if [[ -n "${R_ADD[$i]}" ]]; then copy "$id: added" "$s" "$t$NL${R_ADD[$i]//@NAME@/$NAME}$NL" "$id"; continue; fi
    part "${R_PART[$i]}" "$t"; pattern "$i"; p=$PART p2=$PART m=''
    for (( k = 0; k < 20; k++ )); do
      [[ "$p2" =~ $RE ]] || break
      m=${BASH_REMATCH[0]}; p2=${p2/"$m"/"$NL"}
    done
    copy "$id: taken out" "$s" "${t/"$p"/"$p2"}" "$id"
    case "${R_PART[$i]}" in before-*) copy "$id: moved to the end" "$s" "${t/"$p"/"$p2"}$NL$m$NL" "$id" ;; esac
    if [[ "$id" == cap-* && "$p" =~ $RE ]]; then
      m=${BASH_REMATCH[0]}
      for n in 1 4 5 6 7 8; do
        [[ "$m" != *"$n"* ]] || copy "$id: $n is now 9" "$s" "${t/"$m"/"${m/"$n"/9}"}" "$id"
      done
    fi
  done
}
option_copies() {  # each option of each kit-status command, and /triage's bare ones, misspelled
  local s i r o rest re='(--[a-z-]+)'
  for s in ideate triage; do
    spans "${ORIG[$s]}"
    local raws=("${RAW[@]}")
    for i in "${!raws[@]}"; do
      r=${raws[$i]}
      [[ "$r" == 'kit-status backlog '* || ( "$s" == triage && "$r" == --* ) ]] || continue
      rest=$r
      while [[ "$rest" =~ $re ]]; do
        o=${BASH_REMATCH[1]}; rest=${rest#*"$o"}
        copy "$o misspelled in: ${r//$NL/ }" "$s" "${ORIG[$s]/"\`$r\`"/"\`${r/"$o"/"${o}z"}\`"}" runs
      done
    done
  done
}
other_copies() {
  local s t flag="disable-model-invocation: true$NL" m
  for s in ideate triage; do
    t=${ORIG[$s]}
    copy "$s: the flag dropped" "$s" "${t/"$flag"/}" "$s-flag" only
    copy "$s: the flag moved into the body" "$s" "${t/"$flag"/}$NL$flag" "$s-flag" only
    copy "$s: the flag moved to the body's first line" "$s" "${t/"$flag---$NL"/"---$NL$flag"}" "$s-flag" only
    copy "$s: the flag false" "$s" "${t/"$flag"/"disable-model-invocation: false$NL"}" "$s-flag" only
    copy "$s: a {{KEY}} left" "$s" "$t{{NO_SUCH_KEY}}$NL" braces only
    copy "$s: another number of ideas" "$s" "${t}Take 12 ideas.$NL" numbers only
    copy "$s: another number of agents" "$s" "${t}Start 3 agents.$NL" numbers only
    copy "$s: kit-status set <slug> phase" "$s" "${t}Then \`kit-status set <slug> phase reviewed\`.$NL" commands only
    copy "$s: the same in a fenced block" "$s" "$t\`\`\`bash${NL}kit-status set <slug> phase reviewed$NL\`\`\`$NL" commands only
    copy "$s: kit-status outside a code span" "$s" "${t}Run kit-status backlog list.$NL" commands only
    copy "$s: another command that writes" "$s" "${t}Then \`git commit -am done\`.$NL" commands only
    copy "$s: a command with an unknown placeholder" "$s" "${t}Then \`kit-status backlog show <entry>\`.$NL" commands only
    copy "$s: a command with a pipe" "$s" "${t}Then \`kit-status backlog list | tee x\`.$NL" commands only
    copy "$s: a status that isn't one" "$s" "${t}Then \`kit-status backlog set B-<n> finished\`.$NL" runs only
    copy "$s: a file of the specs" "$s" "${t}Put it in \`$SPECS/plan.md\`.$NL" paths only
    copy "$s: a path out of .agent/tmp" "$s" "${t}Put it in \`.agent/tmp/../x.md\`.$NL" paths only
    copy "$s: a hand-written file elsewhere" "$s" "${t}Write the rest to \`.agent/review/\`.$NL" targets only
  done
  # The two of the plan's list that the rules' own copies show only as "at least"
  t=${ORIG[ideate]}; part intro "$t"
  if [[ "$PART" =~ [^0-9]1[[:space:]]judge ]]; then m=${BASH_REMATCH[0]}; copy "a cap removed" ideate "${t/"$m"/ }" cap-judge only; else out=$PART; bad "$KIT: the judge's cap is found"; fi
  for s in ideate triage; do
    t=${ORIG[$s]}; part before-start "$t"
    if [[ "$PART" =~ how[[:space:]]+many[[:space:]]+agents ]]; then m=${BASH_REMATCH[0]}; copy "$s: the ask removed" "$s" "${t/"$m"/it}" "$s-ask" only; else out=$PART; bad "$KIT: $s: the ask is found"; fi
  done
}
unread_copies() {  # a render that is missing, empty, a folder or a dead link is red, never a pass
  local how d="$WORK/copy"
  for how in missing empty folder link; do
    rm -rf "$d"; cp -R "$WORK/$KIT" "$d" && rm "$d/triage.md" || exit 2
    case "$how" in empty) : > "$d/triage.md" ;; folder) mkdir "$d/triage.md" ;; link) ln -s "$WORK/no-such-file" "$d/triage.md" ;; esac
    judge_copy "triage.md: $how" read only
  done
}

# ---- The kits ----------------------------------------------------------------------------------------------------------
kit() {  # kit <name> <mock> <with|without> [lines...]: a copy of the mock's adapter with the lines added, and its renders
  local d="$WORK/$1" m=$2 mode=$3 a s key; shift 3
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || exit 2
  a="$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$a"
  printf '%s\n' "$m" > "$d/mock"; printf '%s\n' "$mode" > "$d/mode"
  for key in ask:SECOND_OPINION_ASK_CMD name:SECOND_OPINION_NAME specs:SPECS_DIR; do
    KIT_ADAPTER="$a" "$KI" get "${key#*:}" > "$d/${key%%:*}" || exit 2
  done
  for s in ideate triage decide; do
    run env KIT_ADAPTER="$a" "$KI" render "$CORE/skills/$s/SKILL.md" "$d/$s.md"
    code "${d##*/}: $s renders" 0
  done
  out=$(<"$d/ask")
  if [[ "$mode" == with ]]; then eq "${d##*/}: it has a second opinion" "${out:+yes}" yes; else eq "${d##*/}: it has none" "$out" ''; fi
}
kit web-with web with
kit web-without web without 'SECOND_OPINION_ASK_CMD='
kit workspace-with workspace with
kit workspace-without workspace without 'SECOND_OPINION_ASK_CMD='
kit web-other web with 'SECOND_OPINION_NAME=Sibyl' 'SECOND_OPINION_ASK_CMD=other-tool ask "<prompt>"'
place web
place workspace

declare -A ORIG
for KIT in web-with web-without workspace-with workspace-without web-other; do
  check "$WORK/$KIT"
  ids=("${OTHER_IDS[@]}")
  for i in "${!R_ID[@]}"; do [[ "${R_KITS[$i]}" != any && "${R_KITS[$i]}" != "$MODE" ]] || ids+=("${R_ID[$i]}"); done
  for id in "${ids[@]}"; do
    if [[ " $RED " == *" $id "* ]]; then out=$(grep -F -- "$id: " <<<"$WHY"); bad "$KIT: $id"; else ok; fi
  done
  if [[ " $RED " == *' read '* ]]; then continue; fi
  for s in ideate triage decide; do ORIG[$s]=${TXT[$s]}; done
  rule_copies
  option_copies
  other_copies
  unread_copies
  for id in "${ids[@]}"; do
    out="no changed copy turned it red"
    if [[ -n "${PROVED["$KIT $id"]:-}" ]]; then ok; else bad "$KIT: $id is proved by a copy"; fi
  done
done

finish
