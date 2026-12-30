# core-0-10-0-headsup: plan

Stage S7 of the campaign core-0-10-0: tell a live run something, or have it skip work (IB-2, B-26). One spec, one stage branch
(`ship/core-0-10-0-s7-core-0-10-0-headsup`), four tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground agent at a time, on the
installed 0.9.1 kit. Inputs: requirements.md (R1-R27, M1-M3), design.md, tasks.md (T1-T4), `docs/specs/core-0-10-0/campaign.md` (S7, Scope limits, Delegation) and
its journal. Checked against main at `1033179`, which holds S6.

## Open questions

None. D-1 is answered: A, the user adds `headsup` to the verb list of the locked `tests/test-kit-guard-bash-0-6-2.sh`, on the stage branch before the night. It is R27's one exception.

Every other point where the spec was loose is settled under "Defaults taken", and none of them loosens a requirement.

Nothing here needs a production action. Pushes, PRs and merges are the user's.

## Needs attention

1. **One locked edit comes first, the user's,** as a patch: below, under "The locked edit". The spec expected none. It goes on the stage branch and never on main: that test is red until T1 lands, and preflight runs
   verify on main.
2. **One change to design.md keeps a second locked test green:** `lib/hawthorne/run.sh` sources `headsup.sh`, not `bin/hawthorne`. Tried as design.md has it, `tests/test-hawthorne-lead-result.sh` fails 6 checks:
   it loads `run.sh` and `session.sh` by hand, so `HW_HOLD_JQ` isn't there. Details under "The recount".
3. **The report must work without `run.sh`.** `tests/test-redaction-edges.sh` and `tests/test-redaction-scrub-order.sh` load only `report.sh`. T3 asks "has this run any heads-ups" in plain jq
   before it touches `HW_HOLD_JQ`.
4. **T1 also touches `lib/hawthorne/run.sh`,** for the line that sources `headsup.sh`. tasks.md gives that file to T2 only. The tasks are serial, so nothing collides.
5. **A hold can close a spec at once.** `next` wraps up a spec with finished tasks as soon as nothing in it is ready, before it goes on to the next spec. After that the hold can't be released (R7).
   The command has to say so for the held spec, not only for the whole run.
6. **A campaign's stage that ends on `all-parked` is finished for Moab,** and `moab resume` restarts only a stopped stage. So a hold that ends a stage sends its work to a re-plan, even if it
   is released in the morning. `lib/moab/` may not change (R26): it goes in the release notes as a known limit.
7. **Nothing here proves that a real lead heeds the text.** The tests use a stub lead. A hold is enforced by the script; the information is only read. The release notes say so.
8. **PATH's tools are the installed 0.9.1** during the night, so the night's own run can't be sent a heads-up. Only the tests exercise this code.

## The locked edit (the user's, before the night)

`docs/proposals/core-0-10-0-headsup-guard-verbs-edit.patch` adds `headsup` to the list `HV` in `tests/test-kit-guard-bash-0-6-2.sh`, and moves the counts that follow from it (line 331: 18 verbs, 162 and 36 cases). Two lines. It applies with `git apply --index`.

- Before the night, in this order: S6's check-in is recorded; this spec, the plan, D-1 and the patch are on main and pushed; the stage branch is made from main; the edit is committed on it; then prep.
- Until T1 lands, that test is red on the stage branch. So T1 goes first, and no `fast` runs before it is merged.

## The recount (R12, R27)

**One locked edit, and no fixture or render sum changes.** Checked on a prototype of the whole spec in a scratch clone of `1033179`.

| what changes | who reads it | a locked edit? |
|---|---|---|
| `hawthorne --help`: the two `probe` lines made one, `headsup` added | `test-hawthorne-notes.sh` and `test-hawthorne-wip-branch.sh` (29 lines), `test-judge-decide-0-10-0.sh` (the exits), `test-hawthorne-approved-copy.sh` (`start` is line 4 and `resume` line 7); AGENTS.md's range `2,30` | no, **if `headsup` goes after the `report` line**: above `resume` it moves line 7 |
| `headsup` in the four verb lists | the guard, kit-guard and contract tests; `tests/fixtures/policy-0.6.1.sh`, which `test-hawthorne-guard-k3-misreads.sh`, `-k3-property.sh` and `-tighten.sh` compare with; `test-kit-guard-bash-0-6-2.sh`, which compares its own list with the first one in `policy.sh` | **yes, the last one.** No case of the others names the new verb |
| `run.sh` sources `headsup.sh` | tests that load `run.sh` by hand: `test-hawthorne-lead-result.sh`, `-approved-copy-sessions.sh`, `-report-numbers.sh`, `-report-actions.sh`, `-halftime-0-9-0.sh`, `-session-time-0-9-0.sh`, `-dirty-newline-names.sh`, `-plan-verifies.sh`, `-heartbeat-contract.sh`, `test-locks.sh`, `test-review-r1-0-9-0-report.sh` | no, **if `run.sh` finds it by its own path**: some of them never set `CORE_HOME` |
| `next`, `task start`, the run file | the tests with a stub lead; `test-hawthorne-lead-result.sh` compares what the supervisor decides, before and after a session | no: with no `headsups` key nothing is added |
| the report's section, held tasks, base line | every `test-*report*.sh`; the two redaction tests | no, if the plain-jq check comes first |
| `status`, `resume` | the session tests | no: no line without a heads-up |
| allow rules | `test-hawthorne-overlay-*.sh`, `tests/fixtures/hawthorne-overlay-0.5.0.txt` | no: none is added |
| the always-loaded text | `test-context-size-0-10-0.sh` | no: no rule or description changes |

**What was run:** in the scratch clone, one file at a time.
- 90 of the 484 test files pass on the prototype with the locked edit and none fails: each `test-hawthorne-guard-*`, `test-kit-guard*`, `test-contract*`, `test-hawthorne-overlay-*` and `test-redaction-*` file that the four tasks verify, every
  test that loads `run.sh` by hand, the size test, the Hawthorne report tests, most judge tests and `test-moab.sh`. Most ran before two late moves that touch none of what
  they read: the help line's place, and the locked edit itself. The help tests ran again after them.
- Three tests were red on the way, and each fixed a rule above: the source line, the help line's place, and the verb list with its counts.
- A throwaway test of 39 checks passes on both mocks, with a stub lead and real start and resume. With no heads-up in the file, `next`, `task start`, `status`, the run file and the report are main's, byte for byte (R12).
- The prototype adds about 180 lines: `headsup.sh` has 110, and `run.sh`, `session.sh` and `report.sh` get about 60 between them.
- **Not run:** the other test files, `agent-verify`, `tests/run.sh`, shellcheck on anything but `headsup.sh`, and the two property tests. The night's first `fast` covers the files.

**design.md's three claims, tried on the prototype, on both mocks:**
- `resume` accepts a run that has heads-ups, and names the hold: true.
- With `headsup.sh` missing, `next` exits 2 and prints nothing on stdout, and `task start` starts nothing: true, also with `run.sh` doing the sourcing.
- The supervisor's `cmd_next` never sees `HAWTHORNE_RUN`: true. Three idle sessions left every `shown_at` null. It holds because nobody sets the variable in the shell that starts a run, so T2
  also unsets it in `hw_supervise`.

A red test outside this list at night is a new finding: park, don't edit.

## Defaults taken (so nobody asks)

**The record and its helpers (T1)**
- `HW_HOLD_JQ` stays in `lib/hawthorne/headsup.sh`, the one definition. `run.sh` sources that file through `BASH_SOURCE`, near its top. `bin/hawthorne` gets only the dispatch and the help line, which goes directly after `report`.
- The list "can't be read" (R17) when the key is there and isn't a list, or when an entry isn't an object with an id of the form `H-<n>`, a text, and a hold, `shown_at` and `released_at` of the right
  types. An explicit null for the whole list counts too: the script never writes one.
- A damaged list refuses a new heads-up and a release, with exit 2. The run then stops on its own, with everything held.

**Sending (T1)**
- **The check that counts is made inside the locked update.** The same jq refusal runs before the lock, for the message, and again in the filter, which fails when the answer changed. Then the command
  checks again and either refuses or retries. So two senders never get one id, and a task that starts in between is refused as running. design.md allows a stale check; this is stricter.
- R8 reads "is set" as set at all, an empty value included, before anything else is looked at.
- "No run is live" (R4) is `hw_alive`, plus a run file that isn't finished. A run told to stop still takes a heads-up until then. The run is always the current one: no run argument.
- `--text-file` takes at most 4,096 bytes, as a spec's note does. The text goes through `hw_note_clean`, and then line and paragraph separators (U+2028, U+2029) become spaces too, because
  `hw_note_clean` leaves them and R5 wants one line.
- 200 characters are counted by jq, after cleaning. Released heads-ups count towards the 20.
- One `--hold` in a heads-up. `--release` takes nothing beside it. A flag given twice is refused.
- A hold on a whole spec is accepted while one of its tasks runs, and when it has no pending task: it covers pending tasks only, and the answer says a task in hand goes on.
- After a hold, the command prints one more line when the held spec has nothing else ready: its finished work is wrapped up at the lead's next step, and the hold can't be released after that. When the
  whole run has nothing else ready, it says that the run stops.
- The run file's log names the id only, never the text.
- A folder that can't be written is told from a held lock with `-w`, before the lock. No check for a linked worktree: the user's own shell may send from one.
- The guard entry's label stays "the user's own Hawthorne commands".

**What the lead sees, and holds (T2)**
- `headsups` is added last to the JSON, after `review`'s place for a stage's branch is worked out; the order of keys that exist today doesn't move.
- `shown_at` is written once for each id that was printed, never for one that arrived since. The write runs in a subshell with its output dropped, so a failed one can't stop `next`.
- `task start` makes its check inside the same locked update that sets `running`. When that fails, it looks again: held is exit 3, anything else is today's exit 2 with today's message.
- Only a pending task is refused. A `start` on a running, done or parked task does what it does today.
- After a failed try, `hawthorne task … fail` still prints RETRY for a held task. The `start` that follows says to run `next`. Changing that line isn't worth a new state.
- `hw_record_session` leaves held tasks out of "a task was ready". It reads the holds as they are when the session ends.
- The run file's "Heads-ups" section stands before "Budget".

**The report, `status`, `resume` (T3)**
- "Heads-ups" stands between "Needs you" and "Decided for you", and only when the run file has the key.
- The text goes in a code span with backticks replaced, so its markdown stays text. `status` and `resume` print it plainly.
- A held task gets its own heading under "Needs you", after the parked ones: "Held by you", each hold in force that covers it, and what waits on it. "Nothing is parked." isn't printed then.
- An unreadable list gives one block that says so and names every pending task, in place of the held ones.
- The base line names every heads-up that expected the move, a released one included, after "MOVED during the run: check it".
- `resume` prints only heads-ups that hold work. `status` prints every one in force.

**No e2e task.** The kit's e2e slot is Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md): R18's and R19's property tests walk the two tables.

## How the tasks run

- One package. Tests come first. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer
  runs `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …` (`docs(T4): …`). Only the implementer's branch merges. Everyone commits before reporting.
- A wrong committed test is fixed in another new file, never edited. **A property test is run with at least 30 seeds on the prototype, and a second pair of eyes reads its model, before its commit** (B-379).
- The order is T1, T2, T3, T4. The spec's files are shared between tasks, so none runs beside another.
- The verify commands run files at once with `xargs`, which exits 123 when one fails. A foreground call ends at 10 minutes, so start T1's and T2's lists in the background. While `agent-verify` runs, use `-P 1`.
  The dry run marks these lines REFUSED only because a pipe into `xargs` can't be an allow rule. They run in the sandbox, as in S4 to S6: don't park for that.

**What the lead does itself**
- `TEST_JOBS=4 agent-verify fast` in the background after each merge into the stage branch (none before T1's), never two at once, and `TEST_JOBS=4 agent-verify full` once per reviewed head, beside the review. `full` on the last
  merge stands in for its `fast`.
- `agent-verify diff`, and `git diff --name-status main HEAD -- agents/ skills/ tests/ lib/moab/ lib/adapter.sh lib/hawthorne/overlay.sh` before the review: added test files and the user's one commit, nothing else (R26, R27).
- The review, with the Codex second opinion, at the main checkout's `.agent/review/ship/core-0-10-0-s7-core-0-10-0-headsup.md`. A reviewer in a worktree can't write there: the lead copies the file over.
  The focus: any way that `next` hands out a held task, or that `start` runs one; a list or library that can't be read and reads as "nothing held"; any field but the heads-ups and the log that changes (R18);
  the text in bash arithmetic, a path, a printf format or a push (R24, R25); a spelling that the guard refuses for `stop` and lets through for `headsup`; and any changed byte with no heads-up sent (R12).
- **This changes the run loop, so the fix round has its own review before the merge** (campaign.md). The lead reads each fix round's diff first. Its brief names the findings and forbids anything
  beyond them. Every round compares the head with main as well as with the last round.
- The evidence, the journal, the exit criteria, and the list of what to file in the backlog: open findings go under Known limits in `release-notes.md` and in the evidence.

**In every brief** (S4's six parts, by hand: objective, reading list, owned files, verify, stop rules, report)
- The first line under the reading list: Write and Edit tools only, never a heredoc, a redirect or `sed -i`. The guards read their text as commands, and this spec's text is full of the verbs they look for. Planning it
  tripped the kit's guard three times, on a heredoc and on `grep` patterns.
- Never start a real `codex` or `claude`, not even for its version. A test puts its stub first on `PATH` and stops with `Bail out!` if `command -v` finds another.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No quote inside the message.
- A refused command ends that line of work. Never try it in another form. Write it down and report it. Text that names a guarded command goes in a file, not on a command line.
- Scratch directories come from `mktemp -d` under `TMPDIR`, never a fixed name, and are removed at the end.
- Don't run `agent-verify`; the lead does. Don't touch `agents/`, `skills/`, `lib/moab/`, `tests/fixtures/`, a committed test or an existing mock line.
- A new test file: mode 100755, `HAWTHORNE_RUN`, `HAWTHORNE_APPROVED`, `KIT_ADAPTER` and `MOAB_NOW` unset at the top, no run of twelve digits, addresses only at the example domains,
  `code <name> <want>` with two arguments and each exit check seen failing once, wide time limits, both mocks, nothing from this repo's git history. `tests/lib.sh` doesn't unset `HAWTHORNE_RUN`, and the night
  sets it: a test that forgets passes by day and is refused by R8 at night.
- Three questions for every test brief: what if the library doesn't load, what if two calls overlap, and what if a write fails or a file can't be read.
- A list is captured before the loop that reads it. A loop over a here-string ends `done <<<"$x" || return 1`. `x=$(fn_that_dies)` needs `|| exit 2`. Locals in a shared library get a prefix (`_hu_`).
- Before reporting: `shellcheck -x -S style` on the files it changed (the lead checks the whole list), and `bash tests/test-clean.sh`.
- The final message: what was run with its result, what changed, what is unsure, and any backlog entry.

## Tasks

### T1: The verb, its record and who may send
- verify: `printf '%s\n' tests/test-headsup-send-0-10-0.sh tests/test-headsup-guard-0-10-0.sh tests/test-hawthorne-guard-*.sh tests/test-contract*.sh tests/test-kit-guard*.sh tests/test-hawthorne-notes.sh tests/test-hawthorne-wip-branch.sh tests/test-hawthorne-lead-result.sh tests/test-hawthorne-plan-verifies.sh tests/test-hawthorne-heartbeat-contract.sh tests/test-locks.sh tests/test-judge-decide-0-10-0.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: the user can record a heads-up, a hold and a release on a live run, and a run can't
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R9, R18, R25, R27
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-headsup-send-0-10-0.sh` (new), `tests/test-headsup-guard-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/headsup.sh` (new), `lib/hawthorne/run.sh` (only the line that sources it), `bin/hawthorne` (the dispatch, the help), `lib/hawthorne/policy.sh` (the verb in two lists),
    `hooks/kit-guard-bash.sh` (the verb in two lists)
- risk: high. It edits both guards, and it writes to a live run's state. The lists only grow, so nothing that is refused today passes.
- red before the change, on both mocks:
  - each refusal beside an allowed twin: no live run; empty, blank, 201 characters against 200, a 21st heads-up against a 20th; an unknown spec, an unknown task, a running, done and parked task, a wrapped-up
    spec; an unknown, a released and a too-late id; a hold with no text; two holds; `--release` with a text. After each refusal the run file is the same, byte for byte.
  - the text with newlines, escape codes, C1, direction marks, U+2028, quotes, `$(touch x)` and invalid UTF-8: one line, and no file made. The text from `--text-file`, and that file unreadable, a folder, a dead link, or over 4,096 bytes.
  - release works after the run was stopped. Two holds on one task: one release leaves it held.
  - `HAWTHORNE_RUN` set to this run, to another and to nothing: every form is refused. The folder read-only: the message names the main checkout, and comes at once, not after 10 seconds.
  - eight senders at once: eight ids, eight entries. A hold beside a `task start` on the same task, many times: never both a recorded hold and a "held" answer for a task that was already running.
  - the messages: the lead's next step can be an hour away; the held spec has nothing else ready; the run has nothing else ready.
  - a damaged list: a string, null, a list holding a string, an entry with no id: sending and releasing are refused.
  - R18 [PROPERTY], fixed seed: random sequences of sends, holds and releases leave the approval's hash and every field but `headsups` and `log` as they were.
  - the guards, on both sides: every spelling that a committed guard test refuses for `hawthorne stop`, with `headsup`; the same behind a scheduler and with `CLAUDECODE` cleared; a commit message and a
    `grep` that mention it pass, as they do for `stop`; and a plain `hawthorne headsup` passes the kit's shell guard, since the user's own session may send.
  - `hawthorne --help` names `headsup`, still names `probe`, and has 29 lines.
- traps: `st_update` ends the script when it fails, so a check inside its filter needs a subshell around it. `hw_alive` needs the `pid` file, not only a fresh `alive`. The guard test's own text is read by the
  guards: build the verbs from pieces, as the committed guard tests do. An unreadable or read-only file can't be tested as root: skip that case then, and say so in the output.

### T2: What the lead sees and what a hold does
- verify: `{ printf '%s\n' tests/test-headsup-*.sh tests/test-contract.sh tests/test-judge-*.sh tests/test-clean.sh; find tests -maxdepth 1 -name 'test-hawthorne-*.sh' ! -name '*guard*'; } | xargs -P 4 -n 1 bash`
- goal: `next` shows the heads-ups in force, and neither it nor `task start` gives out held work
- requirements: R10, R11, R12, R13, R14, R15, R16, R17, R19, R25, R27
- size: M, +1 review
- milestones: M2, M3
- deps: T1
- owns:
  - test-writer: `tests/test-headsup-next-0-10-0.sh` (new), `tests/test-headsup-prop-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`cmd_next`, `cmd_task`'s `start`, `hw_render`), `lib/hawthorne/session.sh` (`hw_record_session`, and one name in `hw_supervise`'s `unset`), `lib/hawthorne/headsup.sh`
- risk: high. It is the loop that hands out all work. A mistake one way runs a task the user held; the other way ends a night early.
- red before the change, on both mocks:
  - each row of design.md's two tables, and two holds on one task.
  - `next` on a `task` and on a `spec` action has the sentence and the list. A `stop` and a `checkpoint` have neither. A released heads-up isn't listed.
  - a hold on the last ready task of a spec with finished tasks: the `spec` action with `complete` false. On the last ready task of the run: `all-parked`. A task that depends on a held one isn't handed out.
  - a held task keeps `pending` in the run file and in `kit-status`, its tries don't move, and no brief is filed.
  - a hold that lands between `next` and `start`: exit 3, and the run file and the status file are the same, byte for byte. Released, the same `start` runs.
  - a held task that is running and then fails: pending, and not handed out.
  - R11: `shown_at` is set by a call with this run's `HAWTHORNE_RUN`, once, and not by a call without it or with another run's. A supervisor whose lead never calls `next` leaves it null. A run file that can't be
    written: `next` still prints its action and exits 0.
  - R17: the damaged lists of T1, each: nothing handed out, `start` is exit 3, and a running task is still handed back.
  - `headsup.sh` missing, empty, or cut in the middle: `next` prints no action and exits 2, and `start` starts nothing.
  - the session record: "a task was ready" isn't said of a held one, and still is of a ready one.
  - R12: with no heads-up, the output of `next`, `task start` and `status`, and the run file, compared with expected text that the test holds.
  - R19 [PROPERTY], fixed seed, in its own file: random run files and holds. What `next` hands out is ready and not held, by a model that the test writes in its own words; and after every release, `next` gives
    what it gave with none placed.
- green before and after: `tests/test-hawthorne-lead-result.sh`, `tests/test-hawthorne-per-session.sh`.
- traps: `HW_HOLD_JQ` may be unbound or empty. In `next` and `start` that must refuse, so give it no default there. In `hw_record_session` an error loses only the "differs" text, so keep the record. In the
  property's model, leave out what the spec doesn't settle, and compare actions without the `headsups` key.

### T3: The report, `status` and `resume`
- verify: `printf '%s\n' tests/test-headsup-*.sh tests/test-*report*.sh tests/test-hawthorne-heartbeat-*.sh tests/test-redaction-*.sh tests/test-hawthorne-approved-copy*.sh tests/test-hawthorne-session-*.sh tests/test-hawthorne-lead-result.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: the user sees which heads-ups are in force, and in the morning what stayed undone because of them
- requirements: R12, R17, R20, R21, R22, R23, R24, R25, R27
- size: S
- milestones: M2, M3
- deps: T2
- owns:
  - test-writer: `tests/test-headsup-report-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/report.sh`, `lib/hawthorne/session.sh` (`cmd_status`, `cmd_resume`)
- risk: low. It only reads the run file.
- red before the change, on both mocks:
  - the section: never shown, shown, released, with a hold on a task, on a spec and with none.
  - "Needs you": a held task with what waits on it, one held twice, one whose hold was released (not listed), and "Nothing is parked." gone when something is held.
  - the base moved with a heads-up that expected it, with one that didn't, and with none: MOVED and "check it" every time. Not moved, but expected: "unchanged".
  - a text with a heading, a link, backticks, HTML and a pipe: one line, one code span.
  - a damaged list: one block that says so, exit 0, and every other section still there.
  - `status` with one in force and one released. `resume` names a hold in force, and says nothing of a heads-up without one.
  - a run with heartbeats and a halftime push on: no push and no heartbeat note holds the text.
- green before and after: a run file with no `headsups` gives the same report and `status`. Compare with expected lines that the test holds, not with git history.
- traps: `test-redaction-edges.sh` loads `report.sh` alone, so `HW_HOLD_JQ` is unbound there and would end the report. jq's status 1 means "no", and anything else means "couldn't tell": keep them apart.

### T4: Docs, release notes and the stage's review
- verify: `bash tests/run.sh`
- goal: README and AGENTS.md name the heads-up, the release notes hold its limits, and the stage is reviewed
- requirements: R26, R27
- size: S
- milestones: M2, M3
- deps: T1, T2, T3
- owns:
  - docs: `README.md` (the Hawthorne bullet), `AGENTS.md` (at most four lines in the Hawthorne section), `docs/specs/core-0-10-0-headsup/release-notes.md` (new)
- risk: low.
- must hold in AGENTS.md: `HW_HOLD_JQ` is the one definition of a held task, `run.sh` sources `headsup.sh` because tests load `run.sh` alone, and the user's verb list has four copies. The help range `2,30` stays.
- must hold in `release-notes.md`: it follows `docs/specs/core-0-10-0-modes/release-notes.md`. Its test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round. MIGRATION text for S10: no new key, no
  changed default, one new `hawthorne` verb, one new file. Known limits: a script of the lead's can edit the list; a hold can wrap up a spec at once, and then it can't be released; a campaign's stage that a hold
  ended isn't resumed; a heads-up waits for the lead's next step; and no real run has used it.
- no test-writer: the size, the sums and the fixtures already have locked tests, and R26 is the lead's `git diff`.
- no edit to CHANGELOG.md, VERSION or MIGRATION.md here.
- `tests/run.sh` takes longer than a foreground call may: run it in the background with `TEST_JOBS=4`, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` on the merged head counts as this run.
- then the lead's part, under "How the tasks run".

## Exit criteria

| S7's criterion | proved by |
|---|---|
| 1. every task done, `tests/run.sh` passes with shellcheck run | T1 to T4, the lead's `fast` and `full` |
| 2. a heads-up never changes scope, plan, overlay or delegation, a run's lead can't send one, and a hold only makes the run skip work | T1 (R8, R9, R18), T2 (R13, R19) |
| 3. no locked test, fixture, sum or pinned source changed, except by the user | the lead's `git diff --name-status` |
| 4. release notes, a review with the second opinion, and a review of the fix round | T4, the lead |

## Estimate

An estimate, not a commitment: about 5 to 7 hours of the 10. `kit-status estimate` gave 2h 29m to 5h 58m before this plan, counting four M tasks, from 266 finished tasks in this repo, and recommends Hawthorne. This one is higher because
the fix round needs its own review, and each `fast` or `full` took 55 to 75 minutes in S6, whose night, with the same shape, took under six and a half hours.

If the night runs short, T4's docs are the ones to leave for the morning. T1 without T2 records holds that nothing obeys, so never merge the stage with only T1.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2,M3 | The verb, its record and who may send |
| T2 | M | T1 | M2,M3 | What the lead sees and what a hold does |
| T3 | S | T2 | M2,M3 | The report, status and resume |
| T4 | S | T1,T2,T3 | M2,M3 | Docs, release notes and the stage's review |

```mermaid
graph LR
  U["the user's locked edit"] --> T1
  T1["T1 verb, record, guards"] --> T2["T2 next and holds"]
  T2 --> T3["T3 report, status, resume"]
  T1 --> T4
  T2 --> T4
  T3 --> T4["T4 docs, review"]
```
