# core-0-10-0-modes: plan

Stage S5 of the campaign core-0-10-0: one front door per run mode (IB-8 phase 2, B-25), with B-230, B-91 and B-269. One spec, one stage branch
(`ship/core-0-10-0-s5-core-0-10-0-modes`), four tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground agent at a time, on the
installed 0.9.1 kit. Inputs: requirements.md (R1-R24, M1-M3), design.md, tasks.md (T1-T4), decisions.md (D-1 A, D-2 A),
`docs/specs/core-0-10-0/campaign.md` (S5, Scope limits, Delegation) and its journal. Checked against main at `4c53d75`, which holds S4.

## Open questions

None. Every point where the spec was loose is settled under "Defaults taken", and none of them loosens a requirement.

Nothing here needs a production action. Pushes, PRs and merges are the user's.

## Needs attention

1. **The user's five text commits come first** (R20). They are ready as patches, below under "The five texts". Without them T3 is red.
2. **The render sums aren't guarded in this repo** (`PROTECTED_TESTS` leaves `tests/fixtures/` out). The fixture is off-limits by R20 and the campaign's scope
   limits, not by a hook. Every brief says so, and the lead checks the diff.
3. **T1 also changes `lib/status/store.sh`,** which tasks.md doesn't list: one optional argument of `view_json`. Without it `route attended` can only print
   "hawthorne start" for a spec that a prepared run has, since the view's step already has the run in it. `lib/owner.sh` doesn't change.
4. **`moab status` writes before it prints:** it first records what a running stage's run file says. `route` may not write (R8), so it applies the same two
   fields in memory. Without that, `route moab` says `working` on the morning after a night, where `moab status` says that a check-in is due (R9).
5. **PATH's tools are the installed 0.9.1** during the night: no `kit-status route` and no `kit-info brief`. Only the tests exercise this code. The night's
   briefs follow the list under "In every brief", by hand.
6. **Reverting the hawthorne text alone conflicts in the fixture,** because the hawthorne and moab sums are neighbouring lines. "The five texts" has
   the way round it, which was tried.

## The five texts (the user's, before the night)

Five patches in `docs/proposals/`, one commit each, on the stage branch, in this order. Each changes its two sums and adds one note line in
`tests/fixtures/render-0.4.0.sha256`, and applies with `git apply --index`.

| order | patch | source | web sum | workspace sum |
|---|---|---|---|---|
| 1 | `core-0-10-0-modes-ship-edit.patch` | `skills/ship/SKILL.md` | `466854ec…` | `c518255d…` |
| 2 | `core-0-10-0-modes-hawthorne-edit.patch` | `skills/hawthorne/SKILL.md` | `d94512be…` | `661ddd12…` |
| 3 | `core-0-10-0-modes-moab-edit.patch` | `skills/moab/SKILL.md` | `3bc13523…` | `c8bb2d82…` |
| 4 | `core-0-10-0-modes-planner-edit.patch` | `agents/planner.md` | `8d79fa89…` | `fde0c4ee…` |
| 5 | `core-0-10-0-modes-verify-edit.patch` | `skills/verify/SKILL.md` | `dde9b090…` | `58d4915e…` |

- Apply them in this order: a later patch's context holds the earlier ones' lines.
- Before the night, in this order: S4's check-in is recorded; this spec, its decisions, the plan and the patches are on main and pushed; the stage branch is
  made from main; the five commits go on it; then prep.
- To drop one text later, `git revert` its commit and delete its test file from T3 in the same commit. For the hawthorne text, git reports a conflict in the
  fixture; the commit's own diff with no context lines (`git show -U0 <commit>`), applied with `git apply -R --index --unidiff-zero`, reverses it cleanly.

Where the wording differs from design.md, and why:
- **Every step has a line.** design.md's paragraph for `ship` names `new`, `yours` and `refused`. T3 wants each step `route` can print handled, so the texts
  also name `spec`, `working`, `done`, `plan`, `work`, `start`, `resume`, `prep`, `checkin` and `close`.
- **The heading of `ship` stays `<spec slug>`,** where design.md has `<ask | spec slug>`: `tests/test-pipeline-ship.sh` and `tests/test-skill-ship-default.sh` hold that line whole, so
  changing it would be two more locked edits (R22). The Front door paragraph's first line says that the argument is a slug or an ask.
- **An ask or a name** is told apart by its form: one word in a slug's form is a name. `/hawthorne` takes several names, so an ask in lowercase words
  looks the same there: the text says that a phrase is an ask, and to ask the user in doubt. Otherwise its words would reach a command line (R11).
- **The front door of `ship` stands before Briefs and names no agent,** because `tests/test-brief-text-ship-0-10-0.sh` wants the brief commands before the first agent's name.
- **`moab`'s plan step 3** also says to stop for a spec's approval (R12), since that is where a campaign's specs are written.
- `yours` in `moab` may name two commands (the run's approval and the start), so the text says "each command it names".

## The recount (R22)

**No locked edit beyond the ten sums and their five note lines.** Checked on a prototype: the five patches, a working `route` for all three modes and the help range.

| what changes | who reads it | another locked edit? |
|---|---|---|
| the heading of `ship` | `test-pipeline-ship.sh`, `test-skill-ship-default.sh` | it would be, so the heading stays |
| the five sources | the ten sums (`test-pipeline-isolation.sh`); S4's `test-brief-text-*-0-10-0.sh`; phrases in `test-pipeline-*.sh`, `test-skill-ship-default.sh`, `test-moab-why-file-0-8-1.sh`, `test-steps-docs.sh` and the install, slot and harness tests | no |
| descriptions, always-loaded text | `test-context-size-0-10-0.sh` | no: unchanged (R23) |
| `kit-status --help`, one line longer, so `2,46` | `test-release-files.sh`, `test-status-all.sh`, `test-status-estimate-0-9-0.sh`, `test-status-approve-user-0-9-0.sh` and `test-status-decision-template-0-10-0.sh` compare it with AGENTS.md's range | no, but **T1 owns that AGENTS.md line**, or they are red until T4 |
| `view_json`'s optional argument | every `test-status-*.sh` and `test-owner-*.sh`, through the outputs | no: the default is as before |

**What was run,** in scratch clones of `4c53d75`, one file at a time or a few at once:
- The final five patches apply in order. `test-pipeline-isolation.sh` passes after each one, and with each one alone taken out again.
- With all five, the 40 test files that read the ship text or a render pass, S4's three and `test-context-size-0-10-0.sh` among them. The always-loaded text is 10,728 bytes, as on main.
- With the prototype as well, T1's list (50 files) and `test-moab*.sh` (8) pass, and shellcheck is clean on `bin/kit-status` and `lib/status/`.
- In all, 158 of the 467 test files ran and pass; some of them with an earlier draft of the ship heading. **The others weren't run,** and neither was `agent-verify`. The night's first `fast` covers them.
- The prototype against design.md's tables: 456 mixes of phase, files, owner and run state on each mock, with no break of R4, R7 or R8; and 14 campaign states on the web mock, each
  agreeing with `moab status`. Not tried: `refused` for an unmerged branch or a worktree, and open decisions.

A red test outside this list at night is a new finding: park, don't edit.

## Defaults taken (so nobody asks)

**The steps for a spec (T1).** design.md's table, first match wins, with these points settled:
- **`working` comes before `done`.** R4 says "in every mode" while a run is live, so a closed spec with a live run is `working`.
- **A live run that the record doesn't name.** A run can be resumed after another mode took the spec. Only the run in `current` can be live, so
  `route` also reads that run file and, when it covers the spec and is live, says `working` and names it.
- **`yours`, `spec`, `plan` and `work` take the view's step without the run:** `view_json <slug> base`. With a run that isn't live, an agent's step is
  replaced in the ordinary view, and a user's step isn't, so `yours` is still what `kit-status <slug>` prints (R6).
- **`work`** is every step of an agent's in attended mode past `approved`. That includes a hand-off phase with unfinished tasks, which the view sends back to the work.
- **Another mode's record:** `ow_check <slug> <file> <mode> <BRANCH_PREFIX><slug> ""`, the values `set_task` and `cmd_init` use when no `--ship` or `--from` is given. So nothing moves into `lib/owner.sh`.
  It is called in every case: for the same mode it only checks that the record can be read. 1 or 2 is `refused`.
- **The same mode, or no record:** `ow_check` looks for no runs then. `route` calls `ow_run_state` and `ow_other_runs` itself, and when either can't tell whether a run is live it exits 2 with their reasons.
- **Notes:** `ow_check`'s `note: ` lines, and a prepared or stopped run of another mode that still covers the spec: the record's, else the one in `current` (B-328). Older
  stopped runs aren't listed: a known limit.
- **A spec directory with no status file** gives `spec`, with the action the detail view gives: `kit-status init <slug> && kit-status sync <slug>`. A
  directory with a campaign.md and no requirements is a campaign, so it gives `new` with a note.
- **`start` and `resume`** take their text from `owner_step`, given an agent's step and that run.
- **Several names:** every step is worked out before anything is printed. One that can't be read exits 2 with stdout empty.
- `repo` is refused as a name, as `init` does. Control characters in an action are replaced. `--json` may stand anywhere.
- New functions and locals start with `_rt_`, except `cmd_route`.

**The steps for a campaign (T2).** The order is the one in which `moab status` lists what it waits for, so that the two agree:
`done` (archived, no live state), `new`, `plan`, `working`, `yours` for an unapproved or edited campaign.md, `yours` for a paused one, `checkin` when one is due,
`yours` for a stopped stage, `yours` for a prepared one, `close`, then `checkin`.
- `yours` prints the line of the view's `waiting` list that belongs to it, word for word.
- A name that isn't a campaign's (`moab` takes no dot or underscore) exits 2, because `new` would invite a name `moab` refuses.
- A running stage whose run file has ended counts as finished or stopped, as `moab status` would record it. Nothing is written.
- A campaign.md that is only on another branch gives `plan` with a note.
- R7 for a campaign: `route moab` names a campaign, never a spec. A stage whose spec isn't approved can't start: preflight fails on `drafting`.

**The texts' tests (T3).** One file a text, so a dropped text takes one whole file with it. T3 also depends on T2, because the moab text handles T2's steps.
No new size test: `test-context-size-0-10-0.sh` holds the limit, and the lead compares `tools/agent-eval.sh size` on the branch with main's (R23).

**No e2e task.** The kit's e2e slot is Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md). No adapter key, so no ADAPTER.md or
MIGRATION.md row.

## How the tasks run

- One package. Tests come first. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer
  runs `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …` (`docs(T4): …`). Only the implementer's branch merges, except in T3, which
  has only a test-writer. Everyone commits before reporting.
- A wrong committed test is fixed in another new file, never edited. **T1's property test has a model: a second pair of eyes reads it before its commit** (the lead, or a
  reviewer agent). Once committed it is locked, and in S3 one blocked a review fix. Leave out of the model any row the spec doesn't settle.
- The order is T1, T2, T3, T4: T1 and T2 share `lib/status/route.sh`, and T3 and T4 need both.
- The verify commands run files at once with `xargs`, which exits 123 when one fails. Timed on the prototype without the new tests: T1 9 min 43 s, T2 2 min 25 s. A foreground call ends at
  10 minutes, so start T1's list in the background. While `agent-verify` runs, use `-P 1`.

**What the lead does itself**
- `TEST_JOBS=4 agent-verify fast` in the background after each merge into the stage branch, never two at once, and `TEST_JOBS=4 agent-verify full` once per reviewed head, beside the review.
  Eight shellcheck jobs ran this machine out of memory in S4. Meanwhile the next task's agents may work in their own worktrees, one at a time.
- While `fast` tests the main checkout, T4 can merge the finished branches in its own worktree, and the review can start there. Merge into the stage branch only after `fast` ends.
- `agent-verify diff`, and `git diff --name-status main HEAD -- agents/ skills/ tests/` before the review: added test files and the user's five commits, nothing else.
  `git log main..HEAD -- tests/fixtures/` lists only those commits. `tools/eval/tasks/` and `tools/eval/grade-lib.sh` are unchanged.
- The review, with the Codex second opinion, at the main checkout's `.agent/review/ship/core-0-10-0-s5-core-0-10-0-modes.md`. A reviewer in a worktree can't write there: the lead copies the file over.
  The focus: R7 for an unapproved spec, anything that reads as "no run" when it couldn't be read, R8 (temporary files included), `route moab` against `moab status`, and any change to an existing output.
- One fix round, its diff read by the lead before its own review. Its brief names the findings and forbids anything beyond them. Every round compares the head with main as well as with the last round.
- The evidence, the journal, the exit criteria, and the list of what to file in the backlog: open findings go under Known limits in `release-notes.md` and in the evidence.

**In every brief** (S4's six parts, by hand: objective, reading list, owned files, verify, stop rules, report)
- Write and Edit tools only, never a heredoc, a redirect or `sed -i`: the run's guard reads their text as commands.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No quote inside the message.
- A refused command ends that line of work. Never try it in another form. Write it down and report it. A command line that names one of the user's Moab
  commands is refused even as a search pattern: put such text in a file.
- Scratch directories come from `mktemp -d` under `TMPDIR`, never a fixed name, and are removed at the end. Never `cd` into `tools/eval/tasks/`.
- Don't run `agent-verify`; the lead does. Don't touch `agents/`, `skills/`, `tests/fixtures/`, a committed test or an existing mock line.
- A new test file: mode 100755, `HAWTHORNE_RUN`, `HAWTHORNE_APPROVED`, `KIT_ADAPTER` and `MOAB_NOW` unset at the top, no run of twelve digits, addresses only at the example domains,
  `code <name> <want>` with two arguments and each exit check seen failing once, wide time limits, both mocks, nothing from this repo's git history.
- A list is captured before the loop that reads it. A loop over a here-string ends `done <<<"$x" || return 1`. `x=$(fn_that_dies)` needs `|| exit 2`.
- Before reporting: `shellcheck -x -S style` on the files it changed (the lead checks the whole list), and `bash tests/test-clean.sh`.
- The final message: what was run with its result, what changed, what is unsure, and any backlog entry.

## Tasks

### T1: The next step for a spec
- verify: `printf '%s\n' tests/test-status-*.sh tests/test-owner-*.sh tests/test-hawthorne-owner-0-10-0.sh tests/test-release-files.sh tests/test-tools-check.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: `kit-status route attended|hawthorne <slug>...` prints one step a name, with the command or action that does it
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R21, R24
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-status-route-0-10-0.sh` (new)
  - implementer: `lib/status/route.sh` (new), `bin/kit-status` (one header line, its `sed` range, the module list, one `case` line), `lib/status/store.sh` (`view_json`'s optional second argument), `AGENTS.md` (only `kit-status`'s `2,45` in the help-range line)
- risk: medium. It only reads, but a wrong step could send an unapproved spec to a run, and every `kit-status` screen starts from `view_json`.
- red before the change, on both mocks:
  - each row of design.md's spec table, in both modes, as text and as `--json` (its six keys), with the action in full.
  - usage: no mode, an unknown mode, no name, two names for `attended`, a bad slug, `repo`, an unknown flag. Exit 2, stdout empty. Don't use `moab` as the unknown mode: T2 adds it.
  - `yours` for an open decision, the approval, a blocked task, a review question, the PR and the merge: the action is `kit-status <slug> --json`'s, also with a finished, prepared or stopped run.
  - `refused`: a done task whose branch isn't merged, a worktree with work, an unreadable owner record. The reasons are those `kit-status set … start` prints for the same state.
  - a live run in the record, a live run only in `current`, a closed spec with a live run: `working`, naming the run, or the campaign and stage.
  - a prepared and a stopped run, asked in its own mode (`start`, `resume`) and in the other (the other mode's step, with a note).
  - can't tell: a run file that can't be read with a supervisor going, an unreadable `current`, a damaged status file, an unknown phase. Exit 2 with stdout empty, or `refused` when another mode has the spec.
    With a second good name in the same call, stdout is still empty.
  - a spec directory without a status file, a campaign's directory, a spec only on its ship branch.
  - R7 [PROPERTY], fixed seed: phase, files, tasks, an open decision, owner and run state mixed. A `drafting` spec never gets `plan`, `work`, `prep`, `start` or `resume`; a live run always gives `working`.
  - R8 [PROPERTY], in the same cases: a sum over every file under `.agent/` and the specs directory, names included, is the same before and after.
  - R24: in the workspace, a done task's branch unmerged in the second repo only gives `refused`, naming that repo.
  - `kit-status --help` lists `route`, and AGENTS.md's range prints exactly the help.
- green before and after: `kit-status`, `<slug>`, `--line`, `--json`, `--check` and `--report` for the same places, byte for byte.
- traps: `die` inside `$(…)` leaves only the subshell. `next.action` can hold a user's reason with any character: never put it in a printf format. `cat` on `current` in an `if` hides its failure.
  A call takes about half a second to a second, so give the property test about 100 cases a mock, run in the background a few at a time. A run's `alive` file is judged by the real clock.

### T2: The next step for a campaign
- verify: `printf '%s\n' tests/test-status-route-*.sh tests/test-moab*.sh tests/test-clean.sh | xargs -P 3 -n 1 bash`
- goal: `kit-status route moab <campaign>` prints the campaign's step, from the view that `moab status` prints
- requirements: R2, R3, R8, R9
- size: S
- milestones: M2, M3
- deps: T1
- owns:
  - test-writer: `tests/test-status-route-moab-0-10-0.sh` (new)
  - implementer: `lib/status/route.sh`, `bin/kit-status` (only if the header line needs `moab` added; the range stays)
- risk: low. Read-only, over a view that exists.
- red before the change, on both mocks:
  - each row of design.md's campaign table, on state files written by the test, with the order under "Defaults taken": edited and check-in due, paused and check-in due, check-in due and prepared, a parked item or an unmerged stage with nothing prepared.
  - R9: for each of those states, `route` runs first and `moab status` after it. A `yours` action is a line of its "Waiting on you"; `checkin` is there when the list names a check-in; `working` when the state says a stage is running.
  - a running stage whose run file has ended, by itself and by a stop: `checkin` and `yours`, before anything has recorded it, and `campaign.json` unchanged.
  - a spec's slug (`new`, with a note), a name with a dot, two names, a damaged `campaign.json`, a damaged run file: exit 2 for all but the first.
  - R8's sum, as in T1.
- traps: `moab status` writes, so it always comes after `route` in a case. Set the clock with `MOAB_NOW` for both. A stage's title can hold any text: match the view's lines by their start.

### T3: The five texts say what the code does
- verify: `printf '%s\n' tests/test-modes-text-*-0-10-0.sh tests/test-brief-text-*-0-10-0.sh tests/test-pipeline*.sh tests/test-context-size-0-10-0.sh tests/test-skill-ship-default.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: the front doors handle every step, and the commands and lists in the user's five texts are the code's
- requirements: R10, R11, R12, R13, R14, R15, R16, R17, R18, R19, R23
- size: S
- milestones: M2, M3
- deps: T1, T2
- owns: `tests/test-modes-text-ship-0-10-0.sh`, `tests/test-modes-text-hawthorne-0-10-0.sh`, `tests/test-modes-text-moab-0-10-0.sh`, `tests/test-modes-text-planner-0-10-0.sh`, `tests/test-modes-text-verify-0-10-0.sh` (all new).
  A test-writer only: there is no code to write, and its commit is `test(T3): …`.
- risk: low. If a text is wrong, only the user can change it: park, with the exact edit.
- must hold, on renders for both mocks:
  - ship, hawthorne, moab: the front door names each step its mode can print, in backticks. Its `kit-status route` command, taken from the text and given a name that doesn't exist, runs and prints `new`. It says never to put
    the ask on a command line, to ask about a typing mistake, and to stop for the user's approval.
  - hawthorne: the four words that are never an ask are the title's own forms. `run` and `resume`'s sections don't name `route` (R15). The estimate stands before the time budget question.
  - moab: the same for its six words. The estimate stands in `plan`.
  - hawthorne and moab: the kinds in `moab journal … add` are those that `moab journal`'s own usage line lists.
  - planner: `kit-status estimate <slug>` comes after `phase planned`, and the command runs on a planned spec in a scratch repo.
  - the verify skill: its table has a row for `ratchet`, a mode the driver's `--help` lists, and says that `--accept` is the user's.
  - each file reads one source only, so a revert of that text needs only that file deleted.
- red proof: these pass at once, because the user's commits came first. So prove each red against main's version of the source in a scratch copy of the core, and say so in the final message.
- traps: match few words, not whole sentences. S9 changes some of these texts again, and every phrase pinned here is one more locked edit then.

### T4: Docs, release notes and the stage's review
- verify: `bash tests/run.sh`
- goal: README and AGENTS.md name `kit-status route` and the front doors, and the stage is reviewed
- requirements: R20, R21, R22, R23
- size: S
- milestones: M2, M3
- deps: T1, T2, T3
- owns: `README.md`, `AGENTS.md` (at most three lines on `route` in the kit-status section; the help range is T1's), `docs/specs/core-0-10-0-modes/release-notes.md` (new). No test-writer: no code changes.
- risk: low. Docs only.
- must hold: `release-notes.md` follows `docs/specs/core-0-10-0-briefs/release-notes.md`. Its test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round. Known limits: a lead can skip
  `route`; an older stopped run isn't noted; a kit on 0.9.1 has no `route`; nothing here was measured by a sweep. No edit to CHANGELOG.md, VERSION, MIGRATION.md or ADAPTER.md.
- `tests/run.sh` takes longer than a foreground call may: run it in the background with `TEST_JOBS=4`, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` on the merged head counts as this run.
- then the lead's part, under "How the tasks run".

## Exit criteria

| S5's criterion | proved by |
|---|---|
| 1. every task done, `tests/run.sh` passes with shellcheck run | T1 to T4, the lead's `fast` and `full` |
| 2. each command takes an ask or a slug and names the next step from the owner record; the old commands keep working | T1, T2; the user's texts and T3 |
| 3. spec approval stays the user's in every path | T1 (R7), T3 (R12) |
| 4. no locked test, fixture, sum or pinned source changed, except by the user | the lead's two `git` checks |
| 5. release notes, and a review with the second opinion; findings fixed with a test or listed to file | T4, the lead |

## Estimate

An estimate, not a commitment: about 5 to 7 hours of the 10. `kit-status estimate` gives 2h 2m to 5h 7m, from 258 finished tasks in this repo, and recommends Hawthorne. This one is higher because S4, with the same shape (two code tasks, one of
texts' tests, docs, three review rounds), used 6 h 8 min.

If the night runs short, T4's docs are the ones to leave for the morning.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2,M3 | The next step for a spec |
| T2 | S | T1 | M2,M3 | The next step for a campaign |
| T3 | S | T1,T2 | M2,M3 | The five texts say what the code does |
| T4 | S | T1,T2,T3 | M2,M3 | Docs, release notes and the stage's review |

```mermaid
graph LR
  U["the user's five text commits"] --> T3
  T1["T1 route for specs"] --> T2["T2 route for campaigns"]
  T1 --> T3["T3 tests of the texts"]
  T2 --> T3
  T3 --> T4["T4 docs, notes, review"]
```
