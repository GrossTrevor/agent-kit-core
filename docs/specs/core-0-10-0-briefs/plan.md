# core-0-10-0-briefs: plan

Stage S4 of the campaign core-0-10-0: one brief structure for agents (IB-13, B-30), with B-202 and B-273. One spec, one stage branch
(`ship/core-0-10-0-s4-core-0-10-0-briefs`), four tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground agent at a
time, on the installed 0.9.1 kit. Inputs: requirements.md (R1-R18, M1-M3), design.md, tasks.md (T1-T4), decisions.md (D-1 A, D-2 A, D-3 A),
`docs/specs/core-0-10-0/campaign.md` (S4, Scope limits, Delegation, D-6) and its journal. Line numbers are main's at `e95f90e`.

## Open questions

None. Every point where the spec was loose is settled under "Defaults taken", and none of them loosens a requirement.

Nothing here needs a production action. Sweeps, pushes, PRs and merges are the user's.

## Needs attention

1. **The user's three text commits come first** (R10). They are ready as patches, below under "The three texts". Without them T3 is red.
2. **The render sums aren't guarded in this repo.** Its config sets `PROTECTED_TESTS` to `tests/test-*.sh` and three more scripts, which replaces the
   built-in `tests/*`. So the test guard doesn't stop an agent from editing `tests/fixtures/render-0.4.0.sha256`, and design.md's rule ("keep those
   `kit_protected_test` matches") would never flag B-273's own case here. T2 therefore counts the built-in test globs too (Defaults). For the
   night: the fixture is off-limits by R10 and the campaign's scope limits, not by a hook. Every brief says so, and the lead checks the diff.
3. **`git grep` can fail and exit 1.** With an unreadable blob it prints an error and exits 1, the same as "no match" (tried). So T2 also treats anything on
   stderr as a failure, or R13 breaks.
4. **The texts go near the top of each skill,** not where design.md puts them. Both skills start the planner before the place design.md
   names (ship step 3, hawthorne prep step 1), and R8 says "before it starts any agent".
5. **PATH's tools are the installed 0.9.1** during the night: no `kit-info brief`, and the lead's own `kit-status` and `hawthorne` don't exercise this
   code. Only the tests do. The night's briefs follow the list under "In every brief", by hand.
6. **After the night** the user's sweep judges the three texts together (D-6 A). To drop one: revert its commit, and delete its one test file from T3 in
   the same commit. Nothing else has to change. Each revert was tried alone and is clean.

## The three texts (the user's, before the night)

Three patches in `docs/proposals/`, one commit each, on the stage branch, in this order. Each also changes its two sums and adds one note line in
`tests/fixtures/render-0.4.0.sha256`.

| order | patch | source | web sum | workspace sum |
|---|---|---|---|---|
| 1 | `core-0-10-0-briefs-planner-edit.patch` | `agents/planner.md` | `352a52a5…` | `076516af…` |
| 2 | `core-0-10-0-briefs-ship-edit.patch` | `skills/ship/SKILL.md` | `26bc6855…` | `5c478930…` |
| 3 | `core-0-10-0-briefs-hawthorne-edit.patch` | `skills/hawthorne/SKILL.md` | `50bd69bc…` | `3a73a3da…` |

- The ship patch needs the planner patch first. The hawthorne patch applies at any point. All orders that apply give the same bytes.
- The note lines aren't in date order. They sit apart so that one commit can be reverted alone without a conflict.
- Before the night, in this order: this plan, the spec and the patches are on main and pushed; the stage branch is made from main; the three commits go on
  it; then prep.

Where the wording differs from design.md, and why:
- **Place:** a **Briefs** paragraph near the top of both skills, which covers every phase. The hawthorne loop's step 3 points back to it.
- The hawthorne file name holds the spec too, because a night can have two specs with a T1. A planner or reviewer has no task, so the name takes
  `plan` or `review`.
- The planner's example uses T1 and T2. design.md's T3 isn't in the `## Task index` example above it, and `pp_table` refuses such a row.
- The planner is told that rows start at the left margin, because `pp_table` refuses an indented one, and that `file` is the locked file, not the source.

## The recount (R16)

**No locked edit beyond the six sums and their three note lines.** Checked on a prototype with the three patches and a working T1 and T2, not by reading alone.

| what changes | who reads it | another locked edit? |
|---|---|---|
| the planner, ship and hawthorne sources | the six sums (`test-pipeline-isolation.sh`), and phrases in `test-pipeline-*.sh`, `test-agents-one-git-command.sh`, `test-skill-ship-default.sh`, `test-steps-docs.sh`, `test-status-*.sh`, `test-second-opinion-*.sh` and the install and harness tests | no: every phrase is still there |
| descriptions, always-loaded text | `test-context-size-0-10-0.sh` (10,731 bytes; 10,728 now) | no: unchanged (R17) |
| `kit-info --help`, two lines longer | twelve test files look for single lines; none counts them or compares the range with AGENTS.md | no |
| `templates/`, a new file | copied whole or read by name | no |
| `hawthorne questions`, `kit-status --check` | `test-plan-pins-flag.sh` compares both whole, and wants `lib/kit-common.sh` unloaded for a plan with no owned path; `test-status-check-*.sh`, `test-status-all.sh` | no: the new lines need an owned source with a sum line, or a failure |

**What was run.** With the three patches alone, all 63 test files that name these sources, their renders or the fixture pass, and `test-pipeline-isolation.sh`
passes after each patch. With T1 and T2 prototyped as well, all 460 test files pass, and shellcheck is clean over `tests/run.sh`'s whole list. The new tests
don't exist yet, so they are not covered. No `agent-verify` was run. A red test outside this list at night is a new finding: park, don't edit.

## Defaults taken (so nobody asks)

**The brief and its check (T1)**
- The template is design.md's, with one line changed. `Owns` reads: `<the exact files it may create or change, relative to its own checkout (a reviewer's file: its absolute path); everything else is off-limits>`.
  An agent in a worktree reads the brief at an absolute path in the main checkout, and must not take that checkout for its own.
- A part's heading is `## ` at the left margin, then the name, any letter case, with trailing blanks or a carriage return ignored. Any other level 2 heading ends the part. An
  indented or underlined heading isn't a part, so it reads as missing.
- A fence opens with three or more backticks or tildes at any indentation (a backtick fence has no backtick after them), and closes with the same character, at
  least as many, alone on its line. Text in a fence is content. Headings of any level, blank lines and the fence lines aren't.
- A placeholder is any of the template's `<…>` lines, alone on a line, in any part and also in a fence. It is reported even beside real text.
- Each part gets its lines in the template's order: `missing`, or any of `appears twice`, `empty` (one of its copies is blank) and the placeholder line, each
  at most once.
- 64 KiB is 65,536 bytes, and exactly that many pass. The file is read once: the size, the NUL check and the parts come from the same bytes. A wrong number
  of arguments is a usage error, exit 2.
- A template that can't be read, or doesn't hold exactly six placeholders, is exit 2, never "no problems".
- Code goes in `lib/brief.sh`. `lib/slots/brief.sh` already owns the prefix `ksb_`, and `kit-info` sources it, so the new functions start with `ab_`.

**The flag (T2)**
- **"Locked file":** a file on the base with at least one sum line, which `kit_protected_test` matches **or** the built-in and the kit's test globs match
  (`KR_TEST_GLOBS`). A repo's `PROTECTED_TESTS` can narrow the guard, but it can't silence this note. It only adds notes.
- The name on a sum line is what the guard's rule reads: `^[0-9a-f]{64}  (.+)$` with `LC_ALL=C`. It names a source when it is the source's path or ends in
  `/<path>`, compared as text.
- **Pinned** means that the guard would let this task change that line. A row for the task that starts `sum lines:` pins the names it covers. A row
  for the whole file pins everything, unless any row for the same file is a `sum lines:` one, because the guard then keeps to the list.
- **Globs in `owns`:** matched with `[[ == ]]` against each sum name and its shorter endings, and only a path that is on the base counts. The line names that real path. A
  brace list and a path ending in `...` or `/` aren't expanded: a known limit.
- **Workspaces:** the source and the locked file are written as plan.md writes them, with the repo's directory first. The sources listed after `sum lines:` are
  compared with the names in the sum file, as the guard compares them, so they are relative to the repo.
- `kit-status --check` in a workspace with `CHECK_WORKSPACE_REPOS` off runs no task checks, so it gives no flag there, as for a locked test today. `hawthorne
  questions` does.
- **It didn't run:** a missing base branch, a failed `git grep` (above 1, or any text on stderr), or a sum file that can't be read. `questions` prints a section and `--check` a note
  that say so. With no owned path nothing is listed, no library is loaded and nothing is said.
- `git grep` runs once a repo and call, with `--no-color --full-name`, submodules off, `--` after the ref, and names ended by NUL.
- Wording is design.md's. The existing section and note keep their bytes.

**The texts' tests (T3)**
- Three files, one a text, instead of tasks.md's one, so a dropped text takes one whole file with it and no locked test is edited.
- No new size test. `test-context-size-0-10-0.sh` already holds the limit, and the lead compares `tools/agent-eval.sh size` on the branch with main's for R17.

**No e2e task.** The kit's e2e slot is Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md). No adapter key, so no ADAPTER.md or
MIGRATION.md row.

## How the tasks run

- One package. Tests come first. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer
  runs `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …` (`docs(T4): …`). Only the implementer's branch merges, except in T3, which
  has only a test-writer. Everyone commits before reporting.
- A wrong committed test is fixed in another new file, never edited. Have a property test's model read by a second pair of eyes before its commit: once
  committed it is locked, and in S3 one blocked a review fix.
- The verify commands run four files at once (T2 six) with `xargs`, which exits 123 when one fails, so every file still has to pass. Timed on the prototype, on an idle machine and
  without the new tests: T1 4 min, T2 6 min 20 s, T3 1 min. So T2's list, and any list under load, goes in the background or in two halves. While
  `agent-verify` runs, use `-P 1` and start it in the background.
- T1 and T2 share no file and don't depend on each other, so the night can do them in either order.

**What the lead does itself**
- `agent-verify fast` in the background after each merge into the stage branch, never two at once. It takes 27 to 46 minutes, and about an hour with test lists beside it. Meanwhile the
  next task's agents may work in their own worktrees, one at a time, one test file at a time.
- `agent-verify full` once per reviewed head, beside the review, and `agent-verify diff`.
- `git diff --name-status main HEAD -- agents/ skills/ tests/` before the review: added test files, and the user's three commits, nothing else. `git log main..HEAD -- tests/fixtures/`
  lists only those commits. `tools/eval/tasks/` and `tools/eval/grade-lib.sh` are unchanged (R18).
- The review, with the Codex second opinion, at the main checkout's `.agent/review/ship/core-0-10-0-s4-core-0-10-0-briefs.md`. A reviewer in a worktree can't write there: it
  prints its review, or the lead copies the file over. The focus: a brief that passes with a part missing (fences, letter case, size, NUL, a killed awk), R7, the flag
  against the guard's own rule, silence after a failure, and any change to an existing line.
- One fix round, its diff read by the lead before its own review. The brief for it names the findings and forbids anything beyond them. Every round compares the head with main
  as well as with the last round.
- The evidence, the journal, the exit criteria, and the list of what to file in the backlog: `kit-status` isn't in a run's overlay, so open findings go under
  Known limits in `release-notes.md` and in the evidence.

**In every brief** (the journal's lessons, and AGENTS.md's)
- Write and Edit tools only, never a heredoc, a redirect or `sed -i`: the run's guard reads their text as commands.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No quote inside the message.
- A refused command ends that line of work. Never try it in another form. Write it down and report it.
- Scratch directories come from `mktemp -d` under `TMPDIR`, never a fixed name. Never `cd` into `tools/eval/tasks/`.
- Don't run `agent-verify`; the lead does. Don't touch `agents/`, `skills/`, `tests/fixtures/`, a committed test or an existing mock line.
- A new test file: mode 100755, `HAWTHORNE_RUN`, `HAWTHORNE_APPROVED` and `KIT_ADAPTER` unset at the top, no run of twelve digits, addresses only at the example domains,
  `code <name> <want>` with two arguments and each exit check seen failing once, wide time limits, both mocks, nothing from this repo's git history.
- Locals in shared libraries have a prefix. A list is captured before the loop that reads it, or ends in a sentinel the reader checks. A loop over a here-string ends `done <<<"$x" || return 1`.
- Before reporting: `shellcheck -x -S style` over `tests/run.sh`'s whole list from the repo root, and `bash tests/test-clean.sh`.
- The final message: what was run with its result, what changed, what is unsure, and any backlog entry.

## Tasks

### T1: The brief's template and its check
- verify: `printf '%s\n' tests/test-brief-check-0-10-0.sh tests/test-kit-info*.sh tests/test-slots-kit-info.sh tests/test-result-schema-0-8-0.sh tests/test-slot-templates.sh tests/test-release-files.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: `kit-info brief template` prints the six parts, and `kit-info brief check` refuses a brief with one missing
- requirements: R1, R2, R3, R4, R5, R6, R7, R15
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-brief-check-0-10-0.sh` (new)
  - implementer: `templates/agent-brief.md` (new), `lib/brief.sh` (new), `bin/kit-info` (the header, its `sed` range, one function and one `case` line)
- risk: low. Two new commands that only read. A check that passes what it couldn't read is the one real danger.
- red before the change:
  - the template: six `## ` headings in order, a line under each, the same bytes from both mocks, a repo without the kit and a plain directory.
  - each of the six parts missing, twice, blank and left as the template has it: exit 1, and exactly one line that names it. All six wrong: the lines in the template's order.
  - R5: a part's heading only inside a fence (backticks and tildes, indented, a longer fence round a shorter one, one never closed); a part with only a `###` heading, only an empty fence.
  - R4: a missing file, a directory, a FIFO (with a time limit: it must not block), no read permission (skip as root), empty, a NUL byte, 65,536 and 65,537 bytes. Exit 2, stdout empty.
  - a killed or failing awk, first on `PATH`, and a template that is gone or short, in a scratch copy of the core: exit 2.
  - R6 [PROPERTY], fixed seed: briefs built from filled parts, other headings and fences, in any order. Each passes; with one part removed or emptied the check exits 1 and names that part.
  - R7: a brief holding a marker word, a terminal escape and `$(…)` in every place: the marker is in no output, and no file is created. A brief whose name starts with `-` or holds a space.
  - `kit-info --help` shows both commands, and its last line is still the header's `The adapter:` line.
- traps: `lib/brief.sh` is sourced only for this verb. bash drops NUL bytes from a variable, so count them first. awk takes an argument such as `a=b` as an assignment: give it the files on stdin. In a pipeline check every part's status, not only the last.

### T2: The flag for a task that owns a pinned source
- verify: `printf '%s\n' tests/test-plan-pins*.sh tests/test-pinned*.sh tests/test-hawthorne-pinned-run.sh tests/test-kit-guard-tests-pinned.sh tests/test-status-*.sh tests/test-hawthorne-plan-verifies.sh tests/test-hawthorne-init-blocked.sh tests/test-hawthorne-init-ship-plan-0-8-1.sh tests/test-clean.sh | xargs -P 6 -n 1 bash`
- goal: `hawthorne questions` and `kit-status --check` name a task that owns a file whose sum a locked file holds, when no row pins it
- requirements: R11, R12, R13, R14, R15
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-plan-pins-sources-0-10-0.sh` (new)
  - implementer: `lib/plan-pins.sh` (new functions only), `lib/hawthorne/run.sh` (`cmd_questions`, the lines after `pp_unflagged`), `lib/status/check.sh` (`check_tasks`, the same place)
- risk: medium. `lib/plan-pins.sh` is also read by the test guard and by init, so no existing function changes.
- red before the change, on both mocks:
  - an unfinished task that owns a source with a sum in a locked file: the section's line and the note, with the task, the source and the locked file. Exit codes as before.
  - no flag: a done task, a source with no sum, a sum file no test glob matches, a whole-file row for that task, a `sum lines:` row that lists the source.
  - a flag: a row for another task; a `sum lines:` row without the source; a whole-file row beside another task's `sum lines:` row.
  - `PROTECTED_TESTS` set to something that leaves the fixture out: still flagged.
  - a glob in `owns` (`skills/*/SKILL.md`): each real path on the base, and nothing for a name that only looks like one. Files in the current directory that match it change nothing, with `noglob` on and off.
  - two sum files for one source, a name with a space, two mocks' lines for one source: one line for each pair of source and locked file.
  - the listing fails: a base branch that is gone, a blob removed from the object store, a `git` stub that exits 2, and one that prints an error and exits 1. Both commands say that the check didn't run, with the exit codes as before.
  - a workspace: the second repo's source and locked file, with its directory in front. With `CHECK_WORKSPACE_REPOS` off, `--check` is as before.
  - `color.grep=always`, `submodule.recurse=true` and `grep.patternType=fixed` in the repo's config change nothing.
- the same rule as the guard: feed the near misses of `tests/test-pinned-bounded-0-9-0.sh` (`:52-78`) to both. A line the guard lets change under a `sum lines:` row is one the flag calls pinned, and the other way round.
- green before and after: with nothing to flag, both outputs are 0.9.1's, byte for byte, and `kit-status --check` doesn't load `lib/kit-common.sh` for a plan with no owned path.
- traps: Needs attention 2 and 3. The output of `git grep` starts with `<ref>:`, and the ref may be `origin/main`. `kc_multi` decides the repo as in `pp_unflagged`. `questions` hides a failure of `pp_unflagged` with `|| txt=""`: don't copy that. Two tests source
  `run.sh` alone (`test-hawthorne-plan-verifies.sh`, `test-hawthorne-heartbeat-contract.sh`), so new code stays inside functions.

### T3: The three texts say what the code does
- verify: `printf '%s\n' tests/test-brief-text-*-0-10-0.sh tests/test-pipeline*.sh tests/test-context-size-0-10-0.sh tests/test-skill-ship-default.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: the commands, the file path and the table in the user's texts work as written
- requirements: R8, R9, R17
- size: S
- milestones: M2, M3
- deps: T1
- owns: `tests/test-brief-text-planner-0-10-0.sh`, `tests/test-brief-text-ship-0-10-0.sh`, `tests/test-brief-text-hawthorne-0-10-0.sh` (all new). A test-writer only: there is no code to write, and its commit is `test(T3): …`.
- risk: low. If a text is wrong, only the user can change it: park, with the exact edit.
- must hold, on renders for both mocks and with agents in place as well as in worktrees:
  - ship and hawthorne: after the front matter, both commands stand before the first name of an agent, `{{AGENT_PLANNER}}`'s included; the text says "before you start any agent", names the Write tool and the file's absolute path. Each command, taken from the
    text, runs: `kit-info brief template`, then `kit-info brief check` on a filled copy prints nothing.
  - hawthorne: a review's and a fix round's agents are named, and step 3 of the loop points to the paragraph.
  - planner: its example table, moved to the left margin and put in a plan with the planner's own first `## Task index` example, is accepted by `pp_table` with two rows, one of them a `sum lines:` row; the text says to leave the table out when there is none.
  - each file reads one text only, so a revert of that text needs only that file deleted.
- red proof: these pass at once, because the user's commits came first. So prove each red against main's version of the source in a scratch copy of the core, and say so in the final message.
- traps: match few words, not whole sentences. A later stage changes these texts, and every phrase pinned here is one more locked edit then (S5, S9).

### T4: Docs, release notes and the stage's review
- verify: `bash tests/run.sh`
- goal: README and AGENTS.md name the two commands and the flag, and the stage is reviewed
- requirements: R15, R16, R18
- size: S
- milestones: M2, M3
- deps: T1, T2, T3
- owns: `README.md`, `AGENTS.md` (the `kit-info` `sed` range, and at most three lines on briefs and the flag), `docs/specs/core-0-10-0-briefs/release-notes.md` (new). No test-writer: no code changes.
- risk: low. Docs only.
- must hold: `release-notes.md` follows `docs/specs/core-0-10-0-context/release-notes.md`. Its test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round. Known limits: the check reads structure, not sense, and a lead can skip it
  (D-1 A); globs with braces, `...` and directories in `owns`; no flag from `--check` in a workspace by default; the render sums aren't guarded in this repo (Needs attention 2). No edit to CHANGELOG.md, VERSION, MIGRATION.md or ADAPTER.md.
- `tests/run.sh` takes longer than a foreground call may: run it in the background, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` on the merged head counts as this run.
- then the lead's part, under "How the tasks run".

## Exit criteria

| S4's criterion | proved by |
|---|---|
| 1. every task done, `tests/run.sh` passes with shellcheck run | T1 to T4, the lead's `fast` and `full` |
| 2. a check refuses a brief that lacks one of the six parts, with cases for each | T1 (R3, R6) |
| 3. the planner's text writes the pinned table, and a task that owns a pinned source is flagged | the user's planner commit and T3; T2 |
| 4. no locked test, fixture, sum or pinned source changed, except by the user | the lead's two `git` checks |
| 5. release notes, and a review with the second opinion; findings fixed with a test or listed to file | T4, the lead |

## Estimate

An estimate, not a commitment: about 5 to 7 hours of the 10. `kit-status estimate` gives 2h 26m to 5h 46m, from 254 finished tasks in this repo. This one is higher because S3's six tasks
took about 10 hours, fix rounds included; S4 has two code tasks, neither changing a guard or the run loop.

| task | about |
|---|---|
| T1 | 70 min |
| T2 | 100 min |
| T3 | 35 min |
| T4 | 20 min |
| `fast` that the agents can't work beside | 30 to 60 min |
| review, `full`, one or two fix rounds | 60 to 150 min |

If the night runs short, T4's docs are the ones to leave for the morning. T2 can be dropped from the merge without touching T1 and T3, but then criterion 3 fails.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2,M3 | The brief's template and its check |
| T2 | M | - | M2,M3 | The flag for a task that owns a pinned source |
| T3 | S | T1 | M2,M3 | The three texts say what the code does |
| T4 | S | T1,T2,T3 | M2,M3 | Docs, release notes and the stage's review |

```mermaid
graph LR
  U["the user's three text commits"] --> T3
  T1["T1 template and check"] --> T3["T3 tests of the texts"]
  T1 --> T4["T4 docs, notes, review"]
  T2["T2 pinned source flag"] --> T4
  T3 --> T4
  T4 --> S["the user's sweep, by day"]
```
