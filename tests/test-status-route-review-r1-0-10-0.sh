#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-10-0-modes, review r1: `kit-status route` where state can't be read (F1 the status directory, F2 decisions.md, F3 the
# specs directory), a campaign that only <prefix><name> has (F4), and a phase made of two list words (F5).
# What can't be read is exit 2 with stdout empty, never a step. Each finding has its controls beside it.
# F4 is for mocks/web only: a workspace's specs are outside any repo, so no branch holds them.
# Synthetic data only; no git history needed. SHOW=1 prints each answer, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset HAWTHORNE_RUN HAWTHORNE_APPROVED KIT_ADAPTER MOAB_NOW
unset HAWTHORNE_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX KIT_STATUS_FROM_HAWTHORNE
KS="$CORE/bin/kit-status"
SETUP=2026-11-10T09:00:00Z
export KIT_STATUS_NOW=2026-11-20T09:00:00Z GIT_AUTHOR_DATE=$SETUP GIT_COMMITTER_DATE=$SETUP
M="" ROOT="" KA="" SPECS="" err=""

# A directory left at mode 000 would survive finish's rm.
trap '[[ ! -d "$WORK" ]] || chmod -R u+rwX "$WORK" 2>/dev/null; [[ -n "${KEEP:-}" ]] || rm -rf "$WORK"' EXIT
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
st() { local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $*: $o"; }
g() { git -C "$ROOT" "$@" >/dev/null 2>&1 || setup_bad "git $*"; }

if ! { mkdir "$WORK/probe" && : > "$WORK/probe/f" && chmod 000 "$WORK/probe"; }; then setup_bad 'the permission probe'; fi
LOCKS=true
[[ ! -e "$WORK/probe/f" ]] || LOCKS=false  # root goes through any mode
chmod 755 "$WORK/probe"
locks() {  # locks <what>: whether chmod 000 stops this user; if not, says which cases didn't run
  [[ $LOCKS == false ]] || return 0
  printf '# not run (%s): %s: chmod 000 does not stop this user (root?)\n' "$M" "$1"
  return 1
}

ks() {  # ks <args...>: out is stdout alone, err is stderr
  out=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" 2> "$WORK/err"); rc=$?
  err=$(cat "$WORK/err")
  (( SHOW == 0 )) || printf '\n[%s] kit-status %s: exit %s\n%s\n%s\n' "$M" "$*" "$rc" "$out" "$err"
}
gives() {  # gives <label> <mode> <name> <step>
  ks route "$2" "$3"
  code "$M: $1: route $2 $3: exit 0" 0
  has "$M: $1: route $2 $3: $4" "^$3: $4: "
}
refuses() {  # refuses <label> <mode> <name>...
  local l="$M: $1: route ${*:2}"
  ks route "${@:2}"
  code "$l: exit 2" 2
  eq "$l: stdout is empty" "$out" ''
  out=$err; has "$l: stderr says why" '^kit-status: .'
}
both() { local m; for m in attended hawthorne; do "$1" "$2" "$m" "${@:3}"; done; }

place() {  # place <mock>: demo approved, later in progress, night a campaign; nothing of them committed
  local s f
  M=$1 ROOT="$WORK/$1" KA="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ $M == web ]]; then
    SPECS=docs/specs; new_git "$ROOT"
    mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    g add .kit; g commit -qm 'the kit'
  else
    SPECS=specs; mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    new_git "$ROOT/src/pkga"; new_git "$ROOT/src/pkgb"
  fi
  for s in demo later; do
    mkdir -p "$ROOT/$SPECS/$s"
    for f in requirements design tasks; do printf '# Spec\n\nSynthetic.\n' > "$ROOT/$SPECS/$s/$f.md"; done
  done
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' > "$ROOT/$SPECS/later/plan.md"
  mkdir -p "$ROOT/$SPECS/night"; printf '# Campaign: night\n' > "$ROOT/$SPECS/night/campaign.md"
  for s in demo later; do st init "$s" --title "Spec $s"; st sync "$s"; done
  phase demo approved; phase later in-progress
}
phase() {  # phase <slug> <text>
  local f="$ROOT/.agent/status/$1.json"
  jq --arg p "$2" '.phase = $p' "$f" > "$WORK/edit" || setup_bad "edit $f"
  cp "$WORK/edit" "$f" || setup_bad "write $f"
}

printf '%s\n' '### D-0: Which synthetic reader comes first?  [blocks: merge]  [reversible: yes]' \
  '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
  '**Options:**' '  A. the first option: cheap, nothing ruled out' '  B. the second option: dearer, nothing ruled out' \
  '**Recommendation:** A because it is cheaper. Confidence: high.' \
  '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
  '**Timeline impact:** none.' > "$WORK/brief.md"

f1_status() {
  local d
  gives 'F1 control' attended demo plan; gives 'F1 control' hawthorne demo prep
  locks "F1, .agent and .agent/status" || return 0
  for d in .agent/status .agent; do
    chmod 000 "$ROOT/$d"
    both refuses "F1 $d can't be searched" demo
    chmod 755 "$ROOT/$d"
  done
}

f3_specs() {  # before F2, while no spec has a decisions.md
  local n m
  both gives 'F3 control' nosuch new; gives 'F3 control' moab nosuch new
  both gives 'F3 control' night new; gives 'F3 control' moab night plan
  locks "F3, the specs directory and a name's own" || return 0
  chmod 000 "$ROOT/$SPECS"
  for n in nosuch night; do for m in attended hawthorne moab; do refuses "F3 $SPECS can't be searched" "$m" "$n"; done; done
  chmod 755 "$ROOT/$SPECS"
  chmod 000 "$ROOT/$SPECS/night"
  for m in attended hawthorne moab; do refuses "F3 $SPECS/night can't be searched" "$m" night; done
  chmod 755 "$ROOT/$SPECS/night"
}

line_holds() { ks "$2" --line; code "$M: $1: kit-status $2 --line still exits 0" 0; }
f2_decisions() {
  local s d
  gives 'F2 control, no decisions.md' attended demo plan; gives 'F2 control, no decisions.md' hawthorne demo prep
  gives 'F2 control, no decisions.md' attended later work; gives 'F2 control, no decisions.md' hawthorne later prep
  for s in demo later; do
    d="$ROOT/$SPECS/$s/decisions.md"
    st decision add "$s" --file "$WORK/brief.md" --by test-writer
    both gives 'F2 control, an open decision' "$s" yours
    if locks "F2, $s's decisions.md at mode 000"; then
      chmod 000 "$d"
      both refuses "F2 decisions.md can't be read" "$s"
      line_holds "F2 decisions.md can't be read" "$s"
      if [[ $s == later ]]; then  # the bad name is the second, after one that has a step
        refuses "F2 the second name's decisions.md can't be read" hawthorne nosuch later
      fi
      chmod 644 "$d"
      # With its directory closed the log doesn't even show as there.
      chmod 000 "${d%/*}"
      both refuses "F2 the directory of decisions.md can't be searched" "$s"
      chmod 755 "${d%/*}"
    fi
    mv "$d" "$WORK/kept.md"; mkdir "$d"
    both refuses 'F2 decisions.md is a directory' "$s"
    line_holds 'F2 decisions.md is a directory' "$s"
    rmdir "$d"; mv "$WORK/kept.md" "$d"
    both gives 'F2 control, readable again' "$s" yours
    rm "$d"
  done
}

f5_phase() {
  local p
  for p in 'drafting approved' 'approved planned' ' approved' 'approved ' ''; do
    phase demo "$p"
    both refuses "F5 phase '$p'" demo
  done
  phase demo approved
  gives 'F5 control' attended demo plan; gives 'F5 control' hawthorne demo prep
}

branch() {  # branch <name> <file>...: that directory, only on ship/<name>
  local n=$1 f; shift
  g checkout -qb "ship/$n"; mkdir -p "$ROOT/$SPECS/$n"
  for f in "$@"; do printf '# Synthetic\n' > "$ROOT/$SPECS/$n/$f"; done
  g add "$SPECS/$n"; g commit -qm "docs: $n"; g checkout -q main
  [[ ! -e "$ROOT/$SPECS/$n" ]] || setup_bad "$n is on main too"
}
campaign_new() {  # campaign_new <label> <mode> <name>
  gives "$1" "$2" "$3" new
  has "$M: $1: route $2 $3: a note says it is a campaign" '^  note: .*campaign'
}
f4_branch() {
  branch dusk campaign.md
  branch away requirements.md design.md tasks.md
  branch broken bugfix.md
  branch mixed campaign.md requirements.md
  branch mended campaign.md bugfix.md
  both campaign_new 'F4 a campaign only on its branch' dusk
  g checkout -q ship/dusk
  both campaign_new 'F4 control, its branch checked out' dusk
  g checkout -q main
  both gives 'F4 control, a spec only on its branch' away spec
  both gives 'F4 control, a bugfix spec only on its branch' broken spec
  both gives 'F4 control, requirements beside a campaign.md' mixed spec
  both gives 'F4 control, a bugfix beside a campaign.md' mended spec
}

for mock in web workspace; do
  place "$mock"
  f1_status; f3_specs; f2_decisions; f5_phase
  [[ $M != web ]] || f4_branch
done
finish
