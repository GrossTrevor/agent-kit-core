# core-0-10-0-judge: plan

Stage S6 of the campaign core-0-10-0: a second opinion on overnight decisions (IB-1, B-31). One spec, one stage branch
(`ship/core-0-10-0-s6-core-0-10-0-judge`), four tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground agent at a time, on the
installed 0.9.1 kit. Inputs: requirements.md (R1-R21, M1-M3), design.md, tasks.md (T1-T4), decisions.md (D-1 A),
`docs/specs/core-0-10-0/campaign.md` (S6, Scope limits, Delegation) and its journal. Checked against main at `46cfd5a`, which holds S4 and S5.

## Open questions

None. Every point where the spec was loose is settled under "Defaults taken", and none of them loosens a requirement.

Nothing here needs a production action. Pushes, PRs and merges are the user's.

## Needs attention

1. **The user's two locked edits come first** (R18), as patches, below under "The locked edits". They go on the stage branch and never on main: the fixtures
   are red until T1 lands, and preflight runs verify on main.
2. **T1 creates `lib/hawthorne/judge.sh`,** which tasks.md gives to T2. The key's check (R3) is needed by `kit-info health` in T1 and by `hawthorne decide` in T2, and two
   copies would drift. T1 writes only that one function, and T2 the rest.
3. **The key's place is fixed by the fixtures:** in `KA_KEYS`, directly before `TASK_SIZE_NOTE`. Anywhere else, `tests/test-kit-info.sh` stays red.
4. **Nothing here proves the judge inside a real run.** The tests use a stub. That the printed line leaves the sandbox at night depends on the kit's settings, and was tried only
   from an attended session (design.md). No kit sets the key yet. The release notes say so.
5. **PATH's tools are the installed 0.9.1** during the night: the lead's own `hawthorne decide` never exits 4. Only the tests exercise this code.
6. **The render sums and the two fixtures aren't guarded in this repo** (`PROTECTED_TESTS` leaves `tests/fixtures/` out). They are off-limits by R18 and the campaign's
   scope limits, not by a hook. Every brief says so, and the lead checks the diff.

## The locked edits (the user's, before the night)

Two patches in `docs/proposals/`, one commit each, on the stage branch. They apply in either order with `git apply --index`.

| patch | what it changes |
|---|---|
| `core-0-10-0-judge-skill-edit.patch` | `skills/hawthorne/SKILL.md`, "Decide or park": three lines on exit 4. In `tests/fixtures/render-0.4.0.sha256`: the web sum `dae5ae36…`, the workspace sum `55d9a947…` and one note line |
| `core-0-10-0-judge-fixtures-edit.patch` | the line `DECISION_JUDGE_CMD`, with no value, before `TASK_SIZE_NOTE` in `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv` |

- Before the night, in this order: S5's check-in is recorded; this spec, its decisions, the plan and the patches are on main and pushed; the stage branch is
  made from main; the two commits go on it; then prep.
- Until T1 lands, `tests/test-kit-info.sh` and `tests/test-steps-docs.sh` (which runs it) are red on the stage branch.
- The skill's text says what design.md's does. "Nothing is decided yet" was added, so that the lead doesn't carry on after exit 4.
- To drop the text later: `git revert` its commit, and delete `tests/test-judge-text-0-10-0.sh` in the same commit. The reverse patch applies cleanly today.

## The recount (R18, R20)

**No locked edit beyond those two patches.** Checked on a prototype of the whole spec: the key, health, the dry run, asking, reading, the report and both patches.

| what changes | who reads it | another locked edit? |
|---|---|---|
| a new key in `KA_KEYS` | the two fixtures, through `test-kit-info.sh`; `test-kit-hooks-keys.sh` and `test-steps-docs.sh` read other lines of them; `test-install-keys.sh` and `test-kit-info-*-keys*.sh` look for their own keys in the list | no |
| the web mock's added line `DECISION_JUDGE_CMD=` | the tests that copy the mock's kit, and the renders | no: an empty value is the default, and no template reads the key |
| `MIGRATION.md`, `ADAPTER.md`, one row each | `test-migration.sh`, `test-lean-keys-0-8-0.sh`, `test-second-opinion-*.sh` read their own keys' rows | no: only `AGENT_*` and `SKILL_*` keys need a "Renamed commands" row |
| the hawthorne skill | its two sums; `test-brief-text-hawthorne-0-10-0.sh`, `test-modes-text-hawthorne-0-10-0.sh`, `test-pipeline-*.sh`, `test-hawthorne-fold-report.sh` | no |
| the always-loaded text | `test-context-size-0-10-0.sh` | no: a skill's body isn't in it, and the description is unchanged |
| `hawthorne`'s header (exit 4) | AGENTS.md's range `2,30` | no, **if the line count stays**: change words in the `Exit:` lines, add no line |
| the dry run's third key | `test-hawthorne-second-opinion-0-8-0.sh` holds the tail "the reviewer's second opinion, <KEY>" and the closing sentence | no, if both stay for the two old keys |
| `cmd_decide` and the report | `test-hawthorne-decide-floor.sh`, `test-status-decide-floor-0-6-2.sh`, `test-status-people-review-*.sh`, `tests/stub-claude.sh`, `test-*report*.sh` | no: with the key empty the call returns at once |

**What was run:** in scratch clones of `46cfd5a`, five files at a time:
- Both patches pass `git apply --check` and apply, in either order. With both and no key, `test-pipeline-isolation.sh` passes, and `test-kit-info.sh` and `test-steps-docs.sh` are red as said above.
- With the prototype and both patches, 363 of the 477 test files pass and none fails: every hawthorne, moab, kit-info, pipeline, report and decision test, and every other file that names the adapter, a skill or
  `hawthorne`, except the agent-verify, scanner, stack, guard-rule, tools and eval tests. 176 of them ran before a last change to `judge.sh` and `report.sh`; the report tests and the two floor tests ran again after it.
- The always-loaded text is 10,728 bytes, as on main. Shellcheck is clean on `bin/hawthorne`, `bin/kit-info` and `lib/hawthorne/`.
- A throwaway test of 189 checks on both mocks, with a stub judge: agreeing, ten kinds of refusal, a planted answer, a changed entry, a damaged record, a bad key and the report. The run guard lets the printed line through and refuses the Write tool, a redirect, `cp`, `tee`
  and `sed -i` on the answer file.
- **Not run:** the other 114 test files, `agent-verify`, R12's property, and the dry run with a refused judge. The night's first `fast` covers the files.

A red test outside this list at night is a new finding: park, don't edit.

## Defaults taken (so nobody asks)

**The key and its check (T1)**
- `hw_judge_cmd <prompt> <schema> <out>` in `lib/hawthorne/judge.sh` is the one reader: the filled command, or the reason it can't be used. Health and `decide` both call it.
- It reads the adapter only, never a repo's config (R1). An adapter file that exists but isn't readable is "can't be read": the loader would take it as an empty key and
  switch the judge off.
- After filling, a `<` or `>` left over is refused, as an unknown placeholder or a redirect. That catches `<Out>` and `<out_file>`, which health's older pattern misses.
- The forbidden check runs on the filled command, so a path that trips it is refused too.
- `kit-info health` runs the check through `< <( … )`, which needs an end marker: no output means the check didn't run, and that is a FAIL too.
- The dry run fills `<schema>` and `<out>` as it fills `<prompt>`. Its tail names "the decision judge". A refused judge counts under "refused or denied" and gets its own closing sentence, not the
  reviewer's. A missing placeholder is health's to report, not the dry run's.
- ADAPTER.md's row goes in the table under "A run's overlay", beside `RUN_FOLD_FIXUPS`, and says to write `<prompt>` in double quotes. MIGRATION.md's goes in "New adapter keys", marked `(0.10.0)`. No 0.9.1 to 0.10.0 section: S10 writes it.

**Asking (T2)**
- One record for each spec **and** D-id: two specs in one run both have a D-1. A record holds `slug`, `d`, `asked`, `sha`, `lead` (the letter), `state`, `option`, `confidence`, `reason` and `why`.
- `why` is the script's own words. `option`, `confidence` and `reason` are set only from an answer of the right shape, and are null otherwise.
- **A refusal before the ask is recorded as `refused` too,** with its `why`: a bad key, an answer file that can't be removed, a path that needs quoting. Otherwise the report
  couldn't say why (R15). `lead` and `sha` are worked out before the key is checked, so that they are in this record.
- Every refusal here is exit 3 with the park step, `--d <D-id>`, in the form the floor prints. Exit 2 stays for usage and for a run file that can't be written before the ask.
- The order is: remove an old answer, write the question, record `asked`, print. If the output is lost after that, the decision parks. That is the price of one ask.
- `judge/` must be a real directory, not a link. A path may hold only letters, digits and `. _ / + -`.
- The question's kept fields end at any other line that opens with `**` or with a bold label, or whose first word starts "recommend", indented or not. An option line is matched first, by the
  floor's own pattern. The question says how to answer; the prompt is one fixed sentence.
- If the lead's option isn't among the question's, the script refuses to ask.
- A "(recommended)" written inside an option, or a hint in the context, reaches the judge. A known limit.
- In the schema, `confidence` has an `enum`. `option` is a plain string with a description, because the letters differ from brief to brief: the script checks it.

**Answering (T2)**
- The floor runs first on the second call as well. So an option changed on its own is refused by the floor, and the record stays `asked`. R10's check catches an entry changed in the log.
- `option` must be exactly one capital letter or `none`. `A or B` and `Option A` are refused: don't read it with `hw_letter`, which takes the first letter of anything.
- "One JSON object" is checked with every document in the file read (`jq -s`), so a second object isn't ignored. Exactly the three fields, all strings.
- At most 65,537 bytes are copied, and the copy is checked and read. A link is not a regular file.
- `reason` loses C0 and C1 control characters, line and paragraph separators and the bidirectional marks, then is cut to 300 characters, in jq.
- Log notes in the run file name only the spec, the D-id and the state.
- `agreed` is written before the answer goes into the log. After a crash between the two, the next call checks the answer file again.

**The report (T3)**
- What decides is the run file, not the key: with no `judge` list, the report is 0.9.1's. The list is absent whenever the key was empty.
- An agreed decision gets `- **The judge:** option A, high confidence` under its heading in "Decided for you".
- "Needs you" gets one block, `### Refused by the judge`, after the parked tasks: a line for each refused record, whether or not a task is parked on it.
- The judge's reason goes in a code span, with backticks replaced, so its markdown stays text. A value that isn't one the script writes is cleaned the same way.
- A `judge` list that isn't a list of objects gives one line that says it can't be read, and the rest of the report still prints.
- An ask that was never followed by a second call isn't a refusal: its open D-entry already shows under "Questions waiting on you".

**No e2e task.** The kit's e2e slot is Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md): R12's property test walks the state table.

## How the tasks run

- One package. Tests come first. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer
  runs `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …` (`docs(T4): …`). Only the implementer's branch merges. Everyone commits before reporting.
- A wrong committed test is fixed in another new file, never edited. **R12's property test has a model, so a second pair of eyes reads it before its commit** (the lead, or a reviewer agent).
  Leave out of the model any row that the spec doesn't settle.
- The order is T1, T2, T3, T4.
- The verify commands run files at once with `xargs`, which exits 123 when one fails. A foreground call ends at 10 minutes, so start T2's list in the background. Without the new tests, the lists are about 13 (T1), 9 (T2) and 8 (T3) minutes of test time, before `-P 4` divides it. While `agent-verify` runs, use `-P 1`.

**What the lead does itself**
- `TEST_JOBS=4 agent-verify fast` in the background after each merge into the stage branch, never two at once, and `TEST_JOBS=4 agent-verify full` once per reviewed head, beside the review.
  No `fast` before T1 is merged: it would be red on the fixtures.
- `agent-verify diff`, and `git diff --name-status main HEAD -- agents/ skills/ hooks/ tests/ lib/hawthorne/policy.sh lib/hawthorne/session.sh` before the review: added test files, one added line in the web mock and the
  user's two commits, nothing else (R19). `git log main..HEAD -- tests/fixtures/` lists only those commits.
- The review, with the Codex second opinion, at the main checkout's `.agent/review/ship/core-0-10-0-s6-core-0-10-0-judge.md`. A reviewer in a worktree can't write there: the lead copies the file over.
  The focus: any way that `decide` records with the key set what it would refuse with it empty (R12); anything unreadable that reads as "no judge" or "agrees"; brief text on the command line (R7); the
  recommendation reaching the question (R6); the judge's text in bash arithmetic, a path or a printf format (R13); and any change with the key empty (R2).
- **This is a decision-floor change, so the fix round has its own review before the merge** (campaign.md). The lead reads each fix round's diff first. Its brief names the findings and forbids anything
  beyond them. Every round compares the head with main as well as with the last round.
- The evidence, the journal, the exit criteria, and the list of what to file in the backlog: open findings go under Known limits in `release-notes.md` and in the evidence.

**In every brief** (S4's six parts, by hand: objective, reading list, owned files, verify, stop rules, report)
- Write and Edit tools only, never a heredoc, a redirect or `sed -i`: the run's guard reads their text as commands.
- **Never start a real `codex` or `claude`, not even for its version** (R21). A test puts its stub first on `PATH` and stops with `Bail out!` if `command -v` finds another. The printed command is run only after that check.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No quote inside the message.
- A refused command ends that line of work. Never try it in another form. Write it down and report it. Text that names a guarded command goes in a file, not on a command line.
- Scratch directories come from `mktemp -d` under `TMPDIR`, never a fixed name, and are removed at the end.
- Don't run `agent-verify`; the lead does. Don't touch `agents/`, `skills/`, `hooks/`, `tests/fixtures/`, a committed test or an existing mock line.
- A new test file: mode 100755, `HAWTHORNE_RUN`, `HAWTHORNE_APPROVED`, `KIT_ADAPTER` and `MOAB_NOW` unset at the top, no run of twelve digits, addresses only at the example domains,
  `code <name> <want>` with two arguments and each exit check seen failing once, wide time limits, both mocks, nothing from this repo's git history.
- A list is captured before the loop that reads it. A loop over a here-string ends `done <<<"$x" || return 1`. `x=$(fn_that_dies)` needs `|| exit 2`. Locals in a shared library get a prefix (`_hj_`).
- Before reporting: `shellcheck -x -S style` on the files it changed (the lead checks the whole list), and `bash tests/test-clean.sh`.
- The final message: what was run with its result, what changed, what is unsure, and any backlog entry.

## Tasks

### T1: The key, its health check and the dry run
- verify: `printf '%s\n' tests/test-judge-key-0-10-0.sh tests/test-kit-info*.sh tests/test-kit-hooks-keys.sh tests/test-install-keys.sh tests/test-migration.sh tests/test-steps-docs.sh tests/test-pipeline-keys.sh tests/test-hawthorne-second-opinion-0-8-0.sh tests/test-review-keys-0-8-0.sh tests/test-lean-keys-0-8-0.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: a kit can set `DECISION_JUDGE_CMD`, and health and the dry run say when it can't work
- requirements: R1, R3 (health's half), R16, R20, R21
- size: S
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-judge-key-0-10-0.sh` (new)
  - implementer: `lib/adapter.sh` (one line in `KA_KEYS`, before `TASK_SIZE_NOTE`), `lib/hawthorne/judge.sh` (new, only the key's reader), `bin/kit-info` (the health check), `lib/hawthorne/overlay.sh` (only the dry run's second-opinion check, its
    count and its closing sentence), `ADAPTER.md` (one row), `MIGRATION.md` (one row), `tests/mocks/web/kit/adapter.conf` (one added line, `DECISION_JUDGE_CMD=`)
- risk: medium. The adapter's key list is a shared contract, and the check is what later refuses decisions. It changes nothing for a kit that doesn't set the key.
- red before the change, on both mocks:
  - `kit-info get` and `--json` give the key: empty by default, a set value whole, with its inner double quotes. A repo's config that names the key changes neither.
  - health prints nothing for an empty key and for the example value of design.md. It FAILs, naming the key, for each of the three placeholders missing, for `<repo>`, `<Out>` and `<out_file>`, for a redirect, for a command that starts a `claude`
    session, for one that pushes, and for a value that refers to itself. Each FAIL has a valid twin beside it.
  - the dry run: a forbidden judge command is a REFUSED row that names `DECISION_JUDGE_CMD`, in the output and in the tsv, and is counted. An allowed one and an empty one print nothing.
  - with a refused judge and allowed second opinions, the reviewer's closing sentence isn't printed; and the other way round.
  - ADAPTER.md and MIGRATION.md each have one row for the key.
- traps: sourcing `policy.sh` inside `$( … )` in `bin/kit-info` makes shellcheck flag SC2031 on lines far away; the existing `OVERLAY_FORBIDDEN` check uses `< <( … )` for that reason. An apostrophe inside `${x:-…}` in double quotes gives SC1011.
  An unreadable adapter file can't be tested as root: skip that one case then, and say so in the output.

### T2: Asking and answering
- verify: `printf '%s\n' tests/test-judge-*.sh tests/test-hawthorne-decide-floor.sh tests/test-status-decide-floor-0-6-2.sh tests/test-status-decision-*.sh tests/test-status-people-review-*.sh tests/test-contract.sh tests/test-release-files.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: with the key set, `hawthorne decide` records a decision only after the judge has named the same option
- requirements: R2, R3 (decide's half), R4, R5, R6, R7, R8, R9, R10, R11, R12, R13, R14, R19, R20, R21
- size: M, +1 review
- milestones: M2, M3
- deps: T1
- owns:
  - test-writer: `tests/test-judge-decide-0-10-0.sh` (new), `tests/test-judge-prop-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/judge.sh`, `lib/hawthorne/judge-answer.schema.json` (new), `lib/hawthorne/run.sh` (one call in `cmd_decide`, after the floor on the log's entry and before `mktemp`), `bin/hawthorne` (the source line, and the words of the header's `Exit:` lines)
- risk: high. It is the floor under unattended decisions. A mistake that adds a refusal parks a task; one that skips the check builds an unreviewed choice.
- red before the change, on both mocks, with a stub judge:
  - each row of design.md's state table, and each refusal of R9 beside an allowed twin: no file, a link, a directory, 65,537 bytes against 65,536, no JSON, two objects, a list, a missing field, a fourth field, a number as the reason, `A or B`, a letter the brief doesn't have, `none`, the other option, `low`.
  - exit 4 prints two lines, and the last one is the whole command. Nothing is decided in the log or the run file. Run as printed, the stub gets one prompt, the schema's path and the answer's path.
  - R4: every kind of floor refusal, with the key set and with a broken key, prints today's words, and nothing is asked. The same on the second call.
  - R6: the question for a brief whose recommendation is on its own line, indented, in a bullet, in a heading or under an unknown bold label never holds it. The heading, context and options are there. The options' order is kept.
  - R7: a brief full of quotes, `$( )`, backticks and placeholders changes no byte of the printed command beyond the D-id.
  - an answer planted before the ask is gone after it. A directory in its place, or `judge/` as a link, is a refusal.
  - R10: the entry's text changed in the log after the ask. R11: the answer file corrected after a refusal, and after a second refusal.
  - two specs in one run, both with a D-1: one's answer and state never serve the other.
  - `agreed` with the log's entry still open: decided from the same answer file, and refused when that file is gone or now disagrees.
  - a `judge` value that is a string, a list holding a string, two records for one decision, an unknown state: refused.
  - R13: a reason with escape codes, newlines, bidirectional marks, `$(touch x)` and 400 characters: one clean line of 300 in the run file, and no file made.
  - R2: with the key empty or unset, the exits and the output are those of `tests/test-hawthorne-decide-floor.sh`, with no `judge` key in the run file, no `judge/` folder and the stub never called.
  - R12 [PROPERTY], fixed seed, in its own file: brief, answer file, risk and judge's answer mixed, in two twin checkouts, one with the key set and one without. What the first records, the second records too, with the same option. It also walks
    the state table: a sequence of calls never leaves `refused`, and never records without an `asked` before it.
- green before and after: `tests/test-hawthorne-decide-floor.sh`.
- traps: `st_update` ends the script when it fails, so writing `refused` needs a subshell, and the refusal must still exit 3 after it. `exit` inside `$( … )` leaves only the subshell: call the function that asks or refuses plainly.
  A call takes about half a second to a second, so give the property test about 60 cases a mock, a few at a time. `floor-demo`'s helpers in the floor test can be copied, not sourced.

### T3: The report
- verify: `printf '%s\n' tests/test-judge-*.sh tests/test-*report*.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- goal: the morning report shows what the judge passed, what it refused and why
- requirements: R13, R15, R20, R21
- size: S
- milestones: M2, M3
- deps: T2
- owns:
  - test-writer: `tests/test-judge-report-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/report.sh`
- risk: low. It only reads the run file.
- red before the change, on both mocks:
  - an agreed decision: the judge's option and confidence under its own heading only, with a second spec's D-1 of the same number that had no judge.
  - refused ones: disagreeing (both options, the confidence and the reason), `low`, `none`, no answer, a bad key. Each once under "Needs you", also when a task is parked on it.
  - "Nothing is parked." isn't printed when the judge refused something.
  - a reason with control characters, a heading, a link, backticks and HTML: one line, inside one code span.
  - a damaged `judge` value: one line that says so, exit 0, and every other section is still there.
- green before and after: a run file with no `judge` list gives the same report, byte for byte, as the same file did before. Compare it with the text of a report whose expected lines the test holds, not with git history.
- traps: the report must not end early on a bad run file: check jq's status apart from an empty result. Text through `@tsv` comes back escaped.

### T4: The skill says what the code does, docs and the stage's review
- verify: `bash tests/run.sh`
- goal: the user's skill text matches the code, README and AGENTS.md name the judge, and the stage is reviewed
- requirements: R17, R18, R19, R20, R21
- size: S
- milestones: M2, M3
- deps: T1, T2, T3
- owns:
  - test-writer: `tests/test-judge-text-0-10-0.sh` (new)
  - docs: `README.md` (the Hawthorne bullet), `AGENTS.md` (at most three lines in the Hawthorne section), `docs/specs/core-0-10-0-judge/release-notes.md` (new)
- risk: low. If the skill's text is wrong, only the user can change it: park, with the exact edit.
- must hold, on renders for both mocks: the skill names exit 4, the same `hawthorne decide`, a timeout of 600000 ms, exit 3 as "park", and that the lead never writes the answer file. In a scratch run with a stub judge, the code gives those two exits. The always-loaded
  size is held by `tests/test-context-size-0-10-0.sh`, so no second size test. The test passes at once, because the user's commit came first: prove it red against main's skill in a scratch copy, and say so in the final message. Match few words, not sentences.
- must hold in `release-notes.md`: it follows `docs/specs/core-0-10-0-modes/release-notes.md`. Its test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round. MIGRATION text for S10: one new key, `DECISION_JUDGE_CMD`, default empty; a
  kit that sets it also allows the command and excludes it from the sandbox. Known limits: design.md's three (a forged answer, a judge that opens the log, a reworded question), a hint inside an option or the context, lost output after the ask, question and answer files that are never cleaned up, and that no real run has used it.
- no edit to CHANGELOG.md, VERSION or MIGRATION.md here.
- `tests/run.sh` takes longer than a foreground call may: run it in the background with `TEST_JOBS=4`, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` on the merged head counts as this run.
- then the lead's part, under "How the tasks run".

## Exit criteria

| S6's criterion | proved by |
|---|---|
| 1. every task done, `tests/run.sh` passes with shellcheck run | T1 to T4, the lead's `fast` and `full` |
| 2. with the judge on, a decision is refused when it disagrees, isn't confident, can't run or gives no readable answer, and no answer allows what the floor refuses | T2 (R9, R12) |
| 3. with the new keys unset, `hawthorne decide` behaves as on 0.9.1 | T2 (R2), `tests/test-hawthorne-decide-floor.sh` unchanged |
| 4. no locked test, fixture, sum or pinned source changed, except by the user | the lead's two `git` checks |
| 5. release notes, a review with the second opinion, and a review of the fix round | T4, the lead |

## Estimate

An estimate, not a commitment: about 5 to 7 hours of the 10. `kit-status estimate` gave 2h 26m to 5h 56m before this plan, counting four M tasks, from 262 finished tasks in this repo, and recommends Hawthorne. This one is higher because the
fix round needs its own review, and T2 has two test files and most of the risk. S4, with the same shape, used 6 h 8 min.

If the night runs short, T4's docs are the ones to leave for the morning. T3 without T2 proves nothing, so don't start it early.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2,M3 | The key, its health check and the dry run |
| T2 | M | T1 | M2,M3 | Asking and answering |
| T3 | S | T2 | M2,M3 | The report |
| T4 | S | T1,T2,T3 | M2,M3 | The skill says what the code does, docs and the stage's review |

```mermaid
graph LR
  U["the user's two locked edits"] --> T1
  T1["T1 key, health, dry run"] --> T2["T2 ask and answer"]
  T2 --> T3["T3 report"]
  T1 --> T4
  T2 --> T4
  T3 --> T4["T4 text test, docs, review"]
```
