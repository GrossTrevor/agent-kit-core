# core-0-10-0-ideas: plan

Stage S8 of the campaign core-0-10-0: `/ideate` and `/triage`, with `kit-status backlog note` (IB-11, B-52). One spec, one stage branch
(`ship/core-0-10-0-s8-core-0-10-0-ideas`), four tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground agent at a time, on the
installed 0.9.1 kit. Inputs: requirements.md (R1-R20, M1-M3), design.md, tasks.md (T1-T4), `docs/specs/core-0-10-0/campaign.md` (S8, Scope limits, Delegation) and
its journal. Checked against main at `c6d36ed`, which holds S7.

## Open questions

None. D-1, D-2 and D-3 are answered, all A. Every other loose point is settled under "Defaults taken", and none of them loosens a requirement.

Nothing here needs a production action. Pushes, PRs and merges are the user's.

## Needs attention

1. **T2 also changes `lib/status/store.sh`,** which tasks.md doesn't list. R6 can't be met without it. When a signal comes just as the lock file appears, today's code leaves the lock behind: in a scratch clone, 37 to 40 times in 40 for
   TERM and HUP. `add` does the same. The change is in `lock_acquire`, so every `kit-status` command that writes gets it. It changes no output and no guard, hook or run loop. It is the fault filed as B-392, which the check-in after S8 can close. Details under T2.
2. **The user's patch goes on the stage branch, never on main,** before prep. From then until T1 lands, `tests/test-agent-eval-size-0-10-0.sh` and `tests/test-context-size-0-10-0.sh` are red. So T1 goes first,
   and no `fast` runs before it is merged.
3. **The patch's comment cited R15 for R16's rule.** Corrected in the patch on 2026-12-30, before the user applied it. No sum moved.
4. **Notes and rounds have never run for real.** T3 checks the skills' texts, not whether a lead follows them. PATH's `kit-status` is 0.9.1 during the night and has no `note`. The release notes say both.
5. **`/ideate` puts an idea's title on the command line** (`backlog add --title`), although design.md keeps the ideas' text off it for the judge. The title comes from an agent that read the repo. `add` has no option to read
   a title from a file, and R18 locks the text: a known limit, and an entry for the backlog.

## The recount (R18 to R20)

**No locked edit beyond the patch.** Checked on a prototype of T1 and T2 in a scratch clone of `c6d36ed` with the patch applied.

| what changes | who reads it | a locked edit? |
|---|---|---|
| the two messages that list the verbs | `test-status-backlog.sh:317` checks the exit only. No other test, fixture or mock holds either text | no |
| the other `backlog` messages | the `test-status-backlog*.sh` files | no: `add`, `set`, `list` and `show` were run on main and on the prototype with 40 calls, refusals included, and the two outputs differ in those two messages only |
| `kit-status --help`: `note` on the `show` line | seven tests: `-status-all`, `-status-approve-user-0-9-0`, `-status-handoff`, `-status-decision-template-0-10-0`, `-status-route-0-10-0`, `-status-estimate-0-9-0`, `-owner-record-0-10-0`; and `test-release-files.sh`. They compare it with the header and with AGENTS.md's range `2,46` | no, **if the header keeps its 45 lines** |
| `lock_acquire` in `store.sh` | `test-locks.sh`, `test-owner-*.sh`, every `test-status-*.sh` that writes. `test-status-approve-user-0-9-0.sh` reads the `PHASES=(` line of `store.sh` | no |
| `size` | `test-agent-eval-*.sh`, `test-context-size-0-10-0.sh` | D-3's two lines, in the patch |
| README.md | `test-pipeline.sh` (the `skills/` entry of the layout, and one bullet that names the pipeline), `test-verify-docs.sh`, `test-release-files.sh` | no: all three look for names that stay |
| AGENTS.md | the help ranges (the tests above, `test-metrics*.sh`, `test-kit-info-*.sh`, `test-tools-check.sh`, `test-slots-kit-info.sh`, `test-verify-core.sh`), `test-install-onfailure.sh`, `test-verify-docs.sh` | no, if T4 only adds |
| the list of skills | every test finds them on disk; `test-agent-eval-run-0-10-0.sh` copies nine by name into a scratch core | no |

**What was run:** in the scratch clone, one file at a time.
- 76 test files pass on the prototype and none fails: every `test-status-*`, `test-owner-*` and `test-agent-eval-*` file, `test-locks.sh`, the size test, the seed test, the two Moab backlog tests, the report's backlog test, the core rules' backlog test,
  `test-release-files.sh`, `test-pipeline.sh`, `test-verify-docs.sh` and `test-clean.sh`. T1's list takes about 6.5 minutes one file at a time and T2's about 10, without the new tests.
- The notes themselves, on a copy of this repo's backlog (393 entries): the first, a middle and the last entry, in five shapes of file. The fields and `show` were right each time.
- Kills: the six kinds, at the moment the lock appears (12 to 40 each) and while `jq` or `cp` ran. With both halves of the `store.sh` change, no lock was left.
- **Not run:** `agent-verify`, `tests/run.sh`, the tests that name skills or the installer (the lead runs those by day), the other test files, a property test, and the workspace mock for the notes and kills.

A red test outside this list at night is a new finding: park, don't edit.

## Defaults taken (so nobody asks)

**`size` (T1)**
- The frontmatter starts at line 1 with `---` and ends at the next `---`. A file that doesn't start so, or whose frontmatter never ends, counts as loaded.
- Only a file under `skills/` can be left out. An agent with the line counts.
- A skill with no description still stops `size`, hidden or not. A file that can't be read stops it too.
- The header comment of `tools/agent-eval.sh` stays as it is.

**`note` (T2)**
- The arguments come after the id. An option given twice: the last one counts, as in `add`. An empty `--by ''` is no `--by`, as in `add`.
- "Blank" means an empty line. A line of spaces belongs to the entry, as it does for `show`, so the note goes after it. Otherwise `show` wouldn't print the old entry first (R2).
- When the file has no newline at its end, the entry's last line gets one. That is the only byte added outside the note.
- The text is kept as given, with a newline at its end, as `add` keeps it. Blank lines at its end stay in the file, and `show` leaves them out.
- The id is looked up under the lock, so the redaction of a `kit-issue` (R4) runs there too. `--by` isn't redacted, as in `add`; `export` scrubs it (R7).
- Each step that builds the new text is checked, not only the last one: in `{ a; b; c; } || die`, a failed `a` passes.
- A backlog.md that is a folder or a dead link: "can't read", exit 2, not "B-1 isn't in the file". `bl_parse` reads both as no file, so `note` asks first.
- Refusals begin `kit-status: not noted:`, or are one line, as in `add`. `redact_fail`'s words belong to `add`, so `note` has its own.
- In a workspace the specs lie outside any repo, so nothing there is an agent worktree. R5's refusal is tested on the web mock only, as `test-status-backlog.sh` does for `add`.
- A second `note` with the same text is accepted.

**The skills' test (T3)**
- Both mocks configure a second opinion, so "without one" is a scratch copy of the mock's adapter with `SECOND_OPINION_ASK_CMD=` empty, as in `test-hawthorne-second-opinion-0-8-0.sh`.
- The bare words `kit-status backlog` in `/triage` name the tool and are no command. The second opinion's command is not a writing one: its prompt says "Change no file".
- If a text breaks a requirement, nobody edits the skill (R18). T3 parks with the line and the requirement, and goes on with the rest.

**No e2e task.** The kit's e2e slot is Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md): R2 has a property test.

## How the tasks run

- One package. Tests come first. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer
  runs `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …` (`docs(T4): …`). Only the implementer's branch merges. Everyone commits before reporting. T3 has no implementer: its test-writer's branch merges.
- A wrong committed test is fixed in another new file, never edited. **A property test runs with at least 30 seeds on the prototype, and a second pair of eyes reads its model, before its commit** (B-379).
- The order is T1, T2, T3, T4. No two tasks share a file. While `fast` runs on one merge, the next task can be written in its own worktree.
- The verify commands run files at once with `xargs`, which exits 123 when one fails. A foreground call ends at 10 minutes: start T1's and T2's in the background. While `agent-verify` runs, use `-P 1` and one file at a time.
  The dry run marks these lines REFUSED only because a pipe into `xargs` can't be an allow rule. They run in the sandbox, as in S4 to S7: don't park for that.

**What the lead does itself**
- `TEST_JOBS=4 agent-verify fast` in the background after each merge into the stage branch (none before T1's), never two at once, and `TEST_JOBS=4 agent-verify full` once per reviewed head, beside the review. T3 changes one new
  test file, so one `fast` can cover the merges of T2 and T3. `full` on the last merge stands in for its `fast`.
- `agent-verify diff`, and `git diff --name-status main HEAD -- agents/ skills/ rules/ tests/ hooks/ lib/hawthorne/ lib/adapter.sh tools/` before the review: new test files, `tools/agent-eval.sh` and the user's one commit, nothing else (R18 to R20).
- The review, with the Codex second opinion, at the main checkout's `.agent/review/ship/core-0-10-0-s8-core-0-10-0-ideas.md`. A reviewer in a worktree can't write there: the lead copies the file over.
  The focus: any byte that changes outside the note, or any field that moves (R2); a refusal that writes; success printed after a failed write; a lock left behind, or another command's lock removed; `add` and `set` unchanged; a `size` too small.
- The lead reads each fix round's diff first. Its brief names the findings and forbids anything beyond them. Every round compares the head with main as well as with the last round. A round that touches `store.sh` gets its own review.
  S7's lesson: leave three hours after the first review.
- The evidence, the journal, the exit criteria, and what to file in the backlog: open findings go under Known limits in `release-notes.md` and in the evidence.

**In every brief** (S4's six parts, by hand: objective, reading list, owned files, verify, stop rules, report)
- The first line under the reading list: Write and Edit tools only, never a heredoc, a redirect or `sed -i`. The guards read their text as commands. While this plan was written, one refused a heredoc that only listed test files.
- Never start a real `codex` or `claude`, not even for its version. T3 reads the command's text and never runs it.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No quote inside the message.
- A refused command ends that line of work. Never try it in another form. Write it down and report it.
- Scratch directories come from `mktemp -d` under `TMPDIR` and are removed at the end. A file in `.agent/tmp` has `0-10-0-s8` in its name.
- Don't run `agent-verify`; the lead does. Don't touch `agents/`, `skills/`, `tests/fixtures/`, `tests/mocks/`, a committed test, or `docs/specs/backlog.md`. Tests use a scratch backlog.
- A new test file: mode 100755, `HAWTHORNE_RUN`, `HAWTHORNE_APPROVED`, `KIT_ADAPTER` and `MOAB_NOW` unset at the top, no run of twelve digits, addresses only at the example domains,
  `code <name> <want>` with two arguments and each exit check seen failing once, wide time limits, both mocks, nothing from this repo's git history.
- Four questions for every test brief: what if the file can't be read, is a folder or a dead link; what if a write fails; what if two calls overlap; and what if the command is killed (TERM, INT and HUP, to the process and to its group)?
- A list is captured before the loop that reads it. `x=$(fn_that_dies)` needs `|| exit 2`. Locals in a shared library get a prefix.
- Before reporting: `shellcheck -x -S style` on the files it changed (the lead checks the whole list), and `bash tests/test-clean.sh`. `A && B || die` is SC2015 there: write an `if`.
- The final message: what was run with its result, what changed, what is unsure, and any backlog entry.

## Tasks

### T1: `size` leaves out a skill only the user can start
- verify: `printf '%s\n' tests/test-context-size-0-10-0.sh tests/test-agent-eval-*.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: the total is what a session really loads, and the two size tests are green again
- requirements: R16, R17, R19
- size: S
- milestones: M2, M3
- deps: none (the user's patch is on the branch)
- owns:
  - test-writer: `tests/test-agent-eval-hidden-0-10-0.sh` (new)
  - implementer: `tools/agent-eval.sh` (`cmd_size` only)
- risk: low. A wrong count changes a report, and a sweep's `text_bytes`. Every doubt counts as loaded, so a mistake can only make the total too big.
- red before the change:
  - a skill with the exact line: no row, and the total without it.
  - green before and after, each still counted: `false`, `True`, `"true"`, two spaces, a space or a carriage return at the end, an indented line, `disable_model_invocation`, a comment; the line in the body; the line before the first `---`; frontmatter
    that never ends; the line in an agent and in a rule.
  - two hidden skills beside one that isn't. A hidden skill with no description: `size` stops as before.
  - the core as it is: 10,728 bytes at most, and no row for `ideate` or `triage`. Skip this one, saying so, where the core isn't its own repo.
- traps: `size` reads a commit, not the disk, so the test commits in a scratch repo; `test-agent-eval-size-0-10-0.sh` shows how. Never write in `tools/eval/tasks/` or `tools/eval/grade-lib.sh`: they are frozen for the campaign.

### T2: `kit-status backlog note`
- verify: `printf '%s\n' tests/test-backlog-*.sh tests/test-status-backlog*.sh tests/test-status-all.sh tests/test-status-approve-user-0-9-0.sh tests/test-status-handoff.sh tests/test-status-decision-template-0-10-0.sh tests/test-status-route-0-10-0.sh tests/test-status-estimate-0-9-0.sh tests/test-owner-record-0-10-0.sh tests/test-locks.sh tests/test-moab-checkin-backlog.sh tests/test-moab-close-followups-0-9-0.sh tests/test-hawthorne-report-backlog.sh tests/test-release-files.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- the other `tests/test-status-*.sh` and `tests/test-owner-*.sh` write through the same lock. They take too long for one call, so the lead's `fast` after the merge covers them.
- goal: what a triage finds is kept in the entry, and nothing else in the file moves
- requirements: R1, R2, R3, R4, R5, R6, R7, R19, R20
- size: M
- milestones: M2, M3
- deps: none. It runs after T1, because `fast` is red until T1 lands
- owns:
  - test-writer: `tests/test-backlog-note-0-10-0.sh` (new), `tests/test-backlog-note-prop-0-10-0.sh` (new)
  - implementer: `lib/status/backlog.sh`, `bin/kit-status` (one line of the header), `lib/status/store.sh` (`lock_acquire`, and one helper beside it)
- risk: medium. It writes the user's only backlog file, and `lock_acquire` is shared by every `kit-status` command that writes.
- the change in `store.sh`, as tried. Both halves are needed:
  - **Taking the lock.** While the file is made, TERM, INT and HUP are only noted down in the main shell and ignored in the subshell that makes it. Once `LOCKED` is set, a noted signal is acted on. With only a check of the pid in `cleanup`, one lock in 40 was still left.
  - **Holding it.** From then on each signal has a trap that runs `cleanup`, puts the default back and sends the signal to itself. Without it, a HUP to the group while `jq` ran left the lock 3 times in 5. It ends by the signal and not by `exit`, because
    a caller's bash takes an INT that its child exits from as handled, and goes on.
  - `kc_lock_try` in `lib/common.sh` stays as it is: Hawthorne uses it too.
- red before the change, on both mocks:
  - each row of design.md's table, each refusal beside an allowed twin, and the file compared byte for byte after each. The success line names the entry.
  - the first, a middle and the last entry; the file with and without a newline at its end, and with blank lines or a line of spaces there; an entry with no text; statuses open, specced, done, merged and dropped; two notes on one entry.
  - the text: missing, empty, only spaces, both ways, `### ` at a line's start, and the file missing, unreadable, a folder. `--by` with a newline. Ids `B-0`, `B-01`, `b-1`, `1` and one that isn't there.
  - a text that looks like fields (`- **Status:** done`): no field changes. Quotes, backticks, `$(touch x)`, `%s` and backslashes come out as they went in, and no file is made.
  - a `kit-issue`: redacted; with a broken `IDENTIFIER_PATTERNS`, refused. `export` prints a note, scrubbed.
  - from an agent worktree (web): refused, and the message says to list the note in the final message.
  - backlog.md unreadable, read-only, a folder, a dead link, missing: exit 2, no success line, no lock. A failing `cp`, `head`, `tail` or `cat` from a stub: the same.
  - eight notes at once on one entry and a `set` beside them: all of them are in the file. The lock held by another: exit 2, and that lock stays.
  - `--help` names `note` and has 45 lines. Each message of `add` and `set` for a bad call, compared with text that the test holds (green before and after).
  - R2 [PROPERTY], fixed seed, in its own file: random backlogs and notes. With the note cut out, the file is the old one; `list --status all --json` is the same; `show` is the old `show`, an empty line and the note.
- **how a kill is tested,** in `tests/test-backlog-note-0-10-0.sh`. Signals TERM, INT and HUP, each to the process and to its group:
  - Start the command with `setsid env --default-signal=TERM,INT,HUP …` in the background, so its pid is its group's id. A script's background job ignores INT otherwise, and the test would prove nothing. `tests/test-headsup-review1-0-10-0.sh` has the helpers (`launch`, `living`, `gone`, `hit`).
  - Point 1, the lock just taken: poll without a sleep until the lock file is there, then send. 20 times for each of the six, on one mock. This is the case that is red without the `store.sh` change.
  - Point 2, the lock held: a stub `jq` first on `PATH`, once the lock exists, says that it was reached and waits a second. 10 times for HUP to the group, twice for the rest.
  - Point 3, before the write: the same with a stub `cp`, whose last argument is backlog.md.
  - Point 4, waiting: the test holds the lock itself. The killed command ends, and that lock stays.
  - After each: the lock is gone within 30 s, nothing of the group is left running, no success line for a kill of the group, the file is the old one or the old one with the whole note, and the next `note` works at once.
  - The twin: the same stubs and no kill, exit 0. A fixture check that the stub was reached and the lock was there.
  - A stub must die by the signal itself (`trap - INT; kill -INT $$`), or bash takes the INT for handled. After a kill of the process alone, bash waits for its child first, so the stub must end by itself.
- traps: the checks taken out of `add` add to its `problems` list, in the same order, so the helper writes to the caller's array and is never called in `$( )`. `bl_need_main`'s words stay for `add` and `set`. Never call `require_writable` in a subshell: it
  has no EXIT trap. An unreadable file can't be tested as root: skip that case and say so. The header comment of `backlog.sh` says "written only by add and set": bring it up to date.
- known limit for the release notes: a kill in the middle of the copy can leave part of the file, as for `add` and `set`.

### T3: The skills' texts are held to R8 to R15
- verify: `printf '%s\n' tests/test-ideas-skills-0-10-0.sh tests/test-pipeline-isolation.sh tests/test-kit-info-render-stack.sh tests/test-clean.sh | xargs -P 2 -n 1 bash`
- goal: a later edit that drops a cap, the flag or a rule turns a test red
- requirements: R8, R9, R10, R11, R12, R13, R14, R15
- size: S
- milestones: M2, M3
- deps: T2, whose verb R15 checks
- owns:
  - test-writer: `tests/test-ideas-skills-0-10-0.sh` (new)
- risk: low. One new test and no code.
- must hold, on both mocks' renders, with and without a second opinion:
  - no `{{` left; the flag's exact line inside the frontmatter; `name: ideate` and `name: triage`.
  - the caps as numbers: 4 and 6 lenses, 5 ideas, 7 shown, 1 judge; 5 and 8 entries, 1 agent. The words that ask the user before the agents start stand before the step that starts them.
  - each `kit-status` command in a code span, its placeholders filled in, is run against a scratch backlog and exits 0. `list` also runs with `--kind` and with `--target`. No command that writes but `backlog add`, `note` and `set`, and at least one of each in the text that has it.
  - every hand-written path is under `.agent/tmp/`. The sentences of R10, R11, R13 and R14, searched for with their line breaks joined.
  - `SECOND_OPINION_ASK_CMD`: with it, its command, 600000 ms, the two NOT RUN lines and the agent as the fallback, in `/decide`'s words; empty, only the agent.
- it must fail on changed copies, each once: a cap removed, `kit-status set <slug> phase` added, the flag dropped, the flag moved into the body, an option misspelled, the ask removed. The checks are a function of a directory, so the copies need no switch from outside.
- traps: these checks are green from the start, so the changed copies are what proves the test. A pattern that is too exact blocks a later wording fix for the user: match the number and its noun, not the sentence.

### T4: Docs, release notes and the stage's review
- verify: `bash tests/run.sh`
- goal: README and AGENTS.md name the two skills and `note`, the release notes hold the limits, and the stage is reviewed
- requirements: R17, R18, R19, R20
- size: S
- milestones: M2, M3
- deps: T1, T2, T3
- owns:
  - docs: `README.md`, `AGENTS.md`, `docs/specs/core-0-10-0-ideas/release-notes.md` (new)
- risk: low.
- must hold in README.md: `ideate/` and `triage/` in the layout's `skills/` entry, one bullet for the two skills, and `note` where the backlog is named. No line that is there goes away.
- must hold in AGENTS.md, in at most four lines: a skill with `disable-model-invocation: true` costs a session nothing, and `size` leaves it out; `note` only appends, after the entry's last line that isn't empty; and why `lock_acquire` holds signals back. The help range `2,46` stays.
- must hold in `release-notes.md`: it follows `docs/specs/core-0-10-0-headsup/release-notes.md`. Its test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round. MIGRATION text for S10: no new key and no changed default, two new skills
  with fixed names (`ideate`, `triage`) that a user's own skill may share, one new `backlog` verb, and `kit-status` letting go of its lock when it is killed. Known limits: items 4 and 5 of "Needs attention", the kill in the middle of the copy, "read only" being the brief's rule
  and not a lock, and the caps being text and not a script.
- the always-loaded size: `tools/agent-eval.sh size` on the committed head gives 10,728 at most (R17).
- no test-writer: the size, the sums and the ranges already have tests, and R18 is the lead's `git diff`.
- no edit to CHANGELOG.md, VERSION, MIGRATION.md, the roadmap or the backlog here.
- `tests/run.sh` takes longer than a foreground call may: run it in the background with `TEST_JOBS=4`, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` on the merged head counts as this run.
- then the lead's part, under "How the tasks run".

## Exit criteria

| S8's criterion | proved by |
|---|---|
| 1. every task done, `tests/run.sh` passes with shellcheck run | T1 to T4, the lead's `fast` and `full` |
| 2. both skills render on both mocks, carry their caps, and write only to the backlog | T3 |
| 3. no locked test, fixture, sum or pinned source changed, except by the user | the lead's `git diff --name-status` |
| 4. release notes, and a review with the second opinion | T4, the lead |

## Estimate

An estimate, not a commitment: about 5 to 7 hours of the 10. `kit-status estimate` gave 2h 28m to 6h 01m before this plan,
counting four M tasks, from 270 finished tasks in this repo, and recommends Hawthorne. The plan has one M and three S, but the long verify runs decide the night, not the coding. S7, with four tasks and two review rounds, took about eight
hours, and each `fast` or `full` took 70 to 130 minutes there. This stage has one M task where S7 had two, and no run loop.

If the night runs short, T4's docs are the ones to leave for the morning. Never merge the stage without T1: its size tests are red. Without T2, `/triage` names a verb that isn't there.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2,M3 | size leaves out a skill only the user can start |
| T2 | M | - | M2,M3 | kit-status backlog note |
| T3 | S | T2 | M2,M3 | The skills' texts are held to R8 to R15 |
| T4 | S | T1,T2,T3 | M2,M3 | Docs, release notes and the stage's review |

```mermaid
graph LR
  U["the user's patch"] --> T1["T1 size"]
  U --> T3
  T2["T2 backlog note"] --> T3["T3 skills' texts"]
  T1 --> T4["T4 docs, review"]
  T2 --> T4
  T3 --> T4
```
