#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-10-0-modes, review r2: `kit-status route` where a directory is a link that leads nowhere (N1), where a file the view reads
# can't be opened (N2), a campaign that only its branch has while SPECS_DIR isn't written as git prints it (N3), and a phase
# holding a control character (N4). What can't be read is exit 2 with stdout empty, never a step.
# N3 is for mocks/web only: a workspace's specs are outside any repo, so no branch holds them.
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
M="" ROOT="" KA="" SPECS="" BRANCH="" err=""

# A directory left at mode 000 would survive finish's rm.
trap '[[ ! -d "$WORK" ]] || chmod -R u+rwX "$WORK" 2>/dev/null; [[ -n "${KEEP:-}" ]] || rm -rf "$WORK"' EXIT
setup_bad() { out="$*"; bad "setup: $*"; finish; exit 1; }
st() { local o; o=$(cd "$ROOT" && KIT_STATUS_NOW=$SETUP KIT_ADAPTER="$KA" "$KS" "$@" 2>&1) || setup_bad "kit-status $*: $o"; }
g() { git -C "$ROOT" "$@" >/dev/null 2>&1 || setup_bad "git $*"; }
must() { "$@" || setup_bad "$*"; }

must mkdir "$WORK/probe"; : > "$WORK/probe/f"; must chmod 000 "$WORK/probe"
LOCKS=true
[[ ! -e "$WORK/probe/f" ]] || LOCKS=false  # root goes through any mode
must chmod 755 "$WORK/probe"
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
gives() {  # gives <label> <mode> <name> <step> [<regex the action has>]
  ks route "$2" "$3"
  code "$M: $1: route $2 $3: exit 0" 0
  has "$M: $1: route $2 $3: $4" "^$3: $4: .*${5:-}"
}
refuses() {  # refuses <label> <mode> <name>
  local l="$M: $1: route $2 $3"
  ks route "$2" "$3"
  code "$l: exit 2" 2
  eq "$l: stdout is empty" "$out" ''
  out=$err; has "$l: stderr says why" '^kit-status: .'
}
both() { local m; for m in attended hawthorne; do "$1" "$2" "$m" "${@:3}"; done; }

edit() {  # edit <slug> <jq filter>: its status file
  local f="$ROOT/.agent/status/$1.json"
  jq "$2" "$f" > "$WORK/edit" || setup_bad "edit $f"
  must cp "$WORK/edit" "$f"
}
place() {  # place <mock> [<directory> [<SPECS_DIR>]]: demo approved, night a campaign; nothing of them committed
  local f
  M=$1 ROOT="$WORK/${2:-$1}" KA="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ $M == web ]]; then
    SPECS=${3:-docs/specs} BRANCH=ship/demo; new_git "$ROOT"
    must mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    [[ -z "${3:-}" ]] || printf 'SPECS_DIR=%s\n' "$3" >> "$ROOT/.kit/mock.conf"
    g add .kit; g commit -qm 'the kit'
  else
    SPECS=specs BRANCH=feature/demo; must mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    new_git "$ROOT/src/pkga"; new_git "$ROOT/src/pkgb"
  fi
  must mkdir -p "$ROOT/$SPECS/demo" "$ROOT/$SPECS/night"
  for f in requirements design tasks; do printf '# Spec\n\nSynthetic.\n' > "$ROOT/$SPECS/demo/$f.md"; done
  printf '# Campaign: night\n' > "$ROOT/$SPECS/night/campaign.md"
  st init demo --title 'Spec demo'; st sync demo
  edit demo '.phase = "approved"'
}

printf '%s\n' '### D-0: Which synthetic reader comes first?  [blocks: merge]  [reversible: yes]' \
  '**Why it matters now:** a synthetic fixture needs an answer.' '**Context:** a scratch spec in a test (synthetic).' \
  '**Options:**' '  A. the first option: cheap, nothing ruled out' '  B. the second option: dearer, nothing ruled out' \
  '**Recommendation:** A because it is cheaper. Confidence: high.' \
  '  What would change it: a cost we did not know. If it turns out wrong: answer again with a new entry.' \
  '**Timeline impact:** none.' > "$WORK/brief.md"

asks() {  # asks <gives|refuses> <label> <mode:name:step>...
  local how=$1 label=$2 x m n s; shift 2
  for x in "$@"; do
    IFS=: read -r m n s <<<"$x"
    if [[ $how == gives ]]; then gives "$label" "$m" "$n" "$s"; else refuses "$label" "$m" "$n"; fi
  done
}
linked() {  # linked <directory under ROOT> <mode:name:step>...: that directory as a link, resolving and not
  local d=$1 p="$ROOT/$1" away="$WORK/away"; shift
  asks gives "N1 control, $d a directory" "$@"
  must mkdir "$away"; must mv "$p" "$away/it"; must ln -s "$away/it" "$p"
  asks gives "N1 control, $d a link that resolves" "$@"
  if locks "N1, $d a link to a place behind a directory at mode 000"; then
    must chmod 000 "$away"
    asks refuses "N1 $d a link behind a directory at mode 000" "$@"
    must chmod 755 "$away"
  fi
  must mv "$away" "$away.gone"
  asks refuses "N1 $d a dangling link" "$@"
  must mv "$away.gone" "$away"; must rm "$p"; must ln -s "${p##*/}" "$p"
  asks refuses "N1 $d a link to itself" "$@"
  must rm "$p"; must mv "$away/it" "$p"; must rmdir "$away"
  asks gives "N1 control, $d a directory again" "$@"
}
n1_links() {
  st decision add demo --file "$WORK/brief.md" --by test-writer
  linked "$SPECS" attended:demo:yours hawthorne:demo:yours attended:nosuch:new hawthorne:nosuch:new moab:night:plan
  linked "$SPECS/demo" attended:demo:yours hawthorne:demo:yours
  linked "$SPECS/night" attended:night:new hawthorne:night:new moab:night:plan
  linked .agent/status attended:demo:yours hawthorne:demo:yours
  must rm "$ROOT/$SPECS/demo/decisions.md"

  must mkdir -p "$ROOT/.agent/moab/night"
  # Not approved, so the step is the user's; without the state it would be `plan`.
  jq -n '{schema: 1, name: "night", title: "night", status: "draft", approved: null, started: null,
    budget: {days: 9, usd_night: 3, usd_total: 40}, checkins: [], preflight: [], log: [],
    stages: [{id: "S1", title: "synthetic", covers: [{slug: "demo", tasks: null}], deps: [], stack: [], exit: [], status: "planned",
      run: null, from: null, branches: [], prepped_at: null, started_at: null, finished_at: null, merged_at: null, outcome: null,
      parked_resolved: false}]}' > "$ROOT/.agent/moab/night/campaign.json" || setup_bad 'the campaign state'
  linked .agent/moab moab:night:yours
  must rm -r "$ROOT/.agent/moab"
}

unreadable() {  # unreadable <file under ROOT>: at mode 000 no step, and --line keeps its exit status
  must test -f "$ROOT/$1"
  locks "N2, $1 at mode 000" || return 0
  must chmod 000 "$ROOT/$1"
  both refuses "N2 $1 at mode 000" demo
  ks demo --line; code "$M: N2 $1 at mode 000: kit-status demo --line still exits 0" 0
  must chmod 644 "$ROOT/$1"
}
verdict() {  # verdict <file under ROOT> <first line>
  must mkdir -p "$(dirname "$ROOT/$1")"; printf '%s\n' "$2" > "$ROOT/$1" || setup_bad "write $1"
}
n2_files() {
  local f p kept="$WORK/kept.md"
  for p in ".agent/review/$BRANCH.md" notes/review.md; do
    edit demo '.phase = "review"'
    [[ $p != notes/* ]] || edit demo '.links.review = "notes/review.md"'
    gives "N2 control, no $p" attended demo work 'run .*reviewer'; gives "N2 control, no $p" hawthorne demo prep
    verdict "$p" spec-question
    both gives "N2 control, $p readable" demo yours "spec question: $p"
    unreadable "$p"
    both gives "N2 control, $p readable again" demo yours "spec question: $p"
    must rm "$ROOT/$p"
  done
  edit demo 'del(.links.review)'

  for p in ".agent/evidence/$BRANCH.md" notes/evidence.md; do
    edit demo '.phase = "verified"'
    [[ $p != notes/* ]] || edit demo '.links.evidence = "notes/evidence.md"'
    gives "N2 control, no $p" attended demo work 'hand off'; gives "N2 control, no $p" hawthorne demo prep
    verdict "$p" 'NOT READY: a synthetic reason'
    gives "N2 control, $p readable" attended demo work 'NOT READY: a synthetic reason'
    gives "N2 control, $p readable" hawthorne demo prep
    unreadable "$p"
    gives "N2 control, $p readable again" attended demo work 'NOT READY: a synthetic reason'
    must rm "$ROOT/$p"
  done
  edit demo 'del(.links.evidence)'

  edit demo '.phase = "drafting"'
  printf '# Plan\n\nSynthetic.\n' > "$ROOT/$SPECS/demo/plan.md" || setup_bad 'write plan.md'
  both gives 'N2 control, drafting, every file readable' demo yours 'approve it'
  for f in requirements design tasks plan; do
    unreadable "$SPECS/demo/$f.md"
    must mv "$ROOT/$SPECS/demo/$f.md" "$kept"
    if [[ $f == plan ]]; then both gives 'N2 control, drafting, no plan.md' demo yours 'approve it'
    else both gives "N2 control, drafting, no $f.md" demo spec 'finish the spec'; fi
    must mv "$kept" "$ROOT/$SPECS/demo/$f.md"
  done
  both gives 'N2 control, drafting, every file readable again' demo yours 'approve it'
  must rm "$ROOT/$SPECS/demo/plan.md"
  edit demo '.phase = "approved"'
}

n4_phase() {
  local p
  # As JSON escapes: a shell variable can't hold a NUL.
  for p in 'approved\u0000' 'clo\u0000sed' 'approved\t' 'approved\n' 'approved\u0001'; do
    edit demo ".phase = \"$p\""
    out=$(cat "$ROOT/.agent/status/demo.json"); [[ "$out" == *"\"phase\": \"$p\""* ]] || setup_bad "the phase $p isn't in the file"
    both refuses "N4 phase \"$p\"" demo
  done
  edit demo '.phase = "approved"'
  gives 'N4 control' attended demo plan; gives 'N4 control' hawthorne demo prep
}

branch() {  # branch <name> <file>...: that directory, only on ship/<name>
  local n=$1 f; shift
  g checkout -qb "ship/$n"; must mkdir -p "$ROOT/$SPECS/$n"
  for f in "$@"; do printf '# Synthetic\n' > "$ROOT/$SPECS/$n/$f"; done
  g add "$SPECS/$n"; g commit -qm "docs: $n"; g checkout -q main
  [[ ! -e "$ROOT/$SPECS/$n" ]] || setup_bad "$n is on main too"
}
n3_forms() {
  local form m n=0
  for form in docs/specs ./docs/specs docs//specs 'docs/spécs'; do
    n=$((n + 1)); place web "form$n" "$form"
    branch dusk campaign.md
    branch away requirements.md design.md tasks.md
    branch broken bugfix.md
    branch mixed campaign.md requirements.md
    for m in attended hawthorne; do
      gives "N3 SPECS_DIR=$form, a campaign only on its branch" "$m" dusk new
      has "$M: N3 SPECS_DIR=$form: route $m dusk: a note says it is a campaign" '^  note: .*campaign'
      gives "N3 control, SPECS_DIR=$form, a spec only on its branch" "$m" away spec
      gives "N3 control, SPECS_DIR=$form, a bugfix spec only on its branch" "$m" broken spec
      gives "N3 control, SPECS_DIR=$form, requirements beside a campaign.md" "$m" mixed spec
    done
  done
}

for mock in web workspace; do
  place "$mock"
  n1_links; n2_files; n4_phase
done
n3_forms
finish
