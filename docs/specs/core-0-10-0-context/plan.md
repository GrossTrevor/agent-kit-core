# core-0-10-0-context: plan

Stage S2 of the campaign core-0-10-0: the context diet (IA-2, B-29). One spec, one stage branch, five tasks, run as one unattended
Hawthorne night of 10 hours, one foreground task at a time. Inputs: requirements.md (R1-R15, M1-M3), design.md, tasks.md (T1-T5),
decisions.md (D-1 A, D-2 A), `docs/specs/core-0-10-0/campaign.md` (S2's exit criteria, Scope limits, Delegation) and its journal.
Every decision in the `repo` log is decided. Line numbers are main's at `d3425e9`, whose rules, agents and skills are byte for
byte v0.9.1's.

## Open questions

None. D-3 is decided: A, the user makes the overlay fixture edit on the stage branch before prep.

Nothing here needs a production action. Sweeps, pushes, PRs and merges are the user's.

## Needs attention

1. **Two things about the locked edits, both before prep.**
   - **The descriptions patch as filed turns main red.** `tests/test-pipeline-notes-file.sh` (locked) wants the lowercase words `write AGENTS.md and
     REVIEW.md` in onboard's description, and the patch says `Write`: 8 checks fail, and preflight then refuses the start. Edit 1 below has
     the one-letter fix and its two sums. The lead corrects the patch before the user applies it.
   - **A second locked edit is needed** (D-3): six lines in `tests/fixtures/hawthorne-overlay-0.5.0.txt`. It goes on
     `ship/core-0-10-0-s2-core-0-10-0-context`, never on main, because it is red until T2 lands and preflight runs verify on main.
2. **The order is T2, T1, T3, T4, T5.** The stage branch is red in two test files until T2 lands, so T2 goes first and T1 depends on
   it. T2 doesn't need T1's command: the row only names it. If T2 parks, everything waits. Under D-3 B, T2 goes and T1 has no deps.
3. **The rules draft loses six rules that nothing else says** (R10). They go back, and other words come out to pay for them. The result
   measures 10,728 bytes, 3 under R1's 10,731, instead of 10,697. "The final text" lists each replacement. An implementer who
   rewords has 3 bytes, so the default is to take the text as it is.
4. **The command must work where the kit isn't enabled.** CORE-RULES loads in every repo, but `kit-status` refuses outside an enabled
   one (`status_env`). Put behind it, the format would be lost in every other repo. So `decision template` is dispatched before
   `status_env` (T1).
5. **`dec_lint` doesn't know three of the format's placeholders** (R6): `<A/B>`, `<how we'd notice, cost to undo>` and
   `<which milestone moves and roughly how much>`. The unfilled format is still refused, for `[reversible: yes/costly/no]` and for
   the placeholders it does know (`<option>`, `<reason>`, `<the decision…>`, `<the fact…>`, `<task ids…>`). A brief with only those
   three left in is accepted, as in 0.9.1. T5 records it as a known limit. `dec_lint` doesn't change (R13).
6. **Dropping one change after the sweep needs a test edit too.** The size test and T3's test go red when a rules commit is reverted
   (R15). Those files are locked by then, so that edit is the user's, in the same commit as the revert. T3's checks are grouped by section,
   each named for its commit, so it is clear which block goes.
7. **Before the night,** in this order: the baseline sweep is recorded (the journal: leave the main checkout on its commit while it
   runs); S1's follow-up is merged; the user's corrected descriptions patch, the spec and this plan are on main and pushed; then the stage branch is
   made from main and the fixture edit committed on it; then prep.
8. **Tonight's run uses the installed 0.9.1 kit.** `kit-status decision template` isn't there, and its overlay hasn't got the row. A
   brief written tonight follows CORE-RULES.md as installed. Agents run the new command only as `bin/kit-status` in tests.
9. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec has neither.
10. **The review** goes to the main checkout's absolute `.agent/review/ship/core-0-10-0-s2-core-0-10-0-context.md`, with the Codex second
    opinion. T2 is the +1 review: a fix round that touches `lib/hawthorne/overlay.sh` gets its own. The focus: R8 on both sides,
    R10's table line by line against 0.9.1, and that no part of a failed render reaches stdout (R3).
11. **Exit criteria and tasks:** all tasks done and `tests/run.sh` green with shellcheck run (T1-T5, then the lead's `agent-verify fast`);
    30% smaller (T4, and `tools/agent-eval.sh size` on the stage branch); one commit a change (T3 has five, T4 one; the descriptions are
    the user's); no locked change but the user's (`git diff --name-status main HEAD -- tests/` shows only added files and the user's
    fixture commit); release notes and review (T5, the lead).

## Locked edits

Two, both the user's. Both were applied to a prototype of the whole stage.

**1. The descriptions,** on main: `docs/proposals/core-0-10-0-context-locked-edit.patch` (five descriptions, ten sums), with three of its lines corrected (already in the file).
The length is the same, and with them `test-pipeline-notes-file.sh` and `test-pipeline-isolation.sh` pass.
- `skills/onboard/SKILL.md:3`: `after it is enabled. Write {{PROJECT_NOTES_FILE}}` becomes `after it is enabled; write {{PROJECT_NOTES_FILE}}`.
- `web/skills/onboard/SKILL.md`'s sum: `4151dc13d97d7c96835bd891c0cf3dcb6f90b2c9c184c9d272f21a9284e89631`
- `workspace/skills/onboard/SKILL.md`'s sum: `db06515f5ea92100ab42b3a7aec7cf526349cf0047f5f8edb3d41a3a0944f2ef`

**2. The overlay fixture,** on the stage branch (D-3), `docs/proposals/core-0-10-0-context-overlay-fixture-edit.patch`: `tests/fixtures/hawthorne-overlay-0.5.0.txt`, six lines, the same three in each mock's section.
- Above each `kit-status decision add x --file f` row (`:29` and `:81`), add this, with the outcome in column 44 like its neighbours:
  ```
  kit-status decision template               sandboxed  no rule; runs in the sandbox, and the auto-mode classifier may still review it
  ```
- In the counts, `no rule, sandboxed: 18` becomes `19` (web, `:42`), and `17` becomes `18` (workspace, `:93`).
- Below each `Bash(kit-status decision show *)` (`:61` and `:112`), add `Bash(kit-status decision template)`.

**The recount.** Searched every tracked file under `tests/` for what this stage changes, then ran tests on the prototype, one at a time.

| what changes | who reads it | another locked edit? |
|---|---|---|
| the overlay's core rows | the fixture above, compared whole by `test-contract-fold.sh:224-225` and `test-hawthorne-ask-rules.sh:296-298`. `test-kit-info-overlay-keys-0-9-0.sh:370` wants `backlog add` right after `decision show`, which the row's place keeps. The other overlay tests look for single rows, and none counts them | **yes: edit 2** |
| the five descriptions | the ten sums in `render-0.4.0.sha256` (`test-pipeline-isolation.sh`, `test-pipeline-notes-file.sh`), and onboard's words at `test-pipeline-notes-file.sh:82` | edit 1, as corrected |
| `bin/kit-status`'s header and range | `test-status-all.sh`, `test-status-estimate-0-9-0.sh:479` and `test-status-approve-user-0-9-0.sh` read the range from AGENTS.md and compare it with `--help`; `test-status-handoff.sh:457` wants one line | no, when the header, the `sed` range and AGENTS.md move in one commit |
| `decision`'s usage text | nobody; `status-decisions-0.4.0.txt` holds no usage line | no |
| `templates/` | copied whole (`install-fixtures.sh:108` and the harness tests) or read by name; no test lists its files | no |
| CORE-RULES, WORKFLOW-RULES | pinned phrases in `test-steps-docs.sh`, `test-pipeline-rules.sh`, `test-pipeline-review.sh`, the three `test-core-rules-*`, `test-hawthorne-session-env.sh:140-148`, `test-kit-info-tidy-review-fixes.sh:143` and `test-lean-keys-0-8-0.sh`; the install and harness tests work out what they expect from the source | no, with the text below |

**What was run.** On a prototype with both edits, the text below, T1's command and T2's row, 72 test files passed, one at a time: every reader of
the overlay fixture, of the render sums and of the rules' pinned phrases, the `--help` and decision tests, and the harness's. That includes
`test-hawthorne-overlay-narrowing.sh` (228 s), `-onfailure` (113 s) and `-review-r1-0-9-0` (108 s), which had timed out under load. The full suite and the whole
shellcheck list were not run on it. The three changed scripts are shellcheck clean. If a test outside this list is red at night, it is a new finding: park, don't edit.

## The final text (T3, T4)

`docs/proposals/core-0-10-0-context-rules-final.patch` holds the whole text. It is `core-0-10-0-context-rules-draft.patch` with these replacements. Together they measure 10,728 bytes with edit 1.

| task, commit | in the draft | becomes | bytes | why |
|---|---|---|---|---|
| T3, Copy-ready steps | `A step done by hand has no fence.` | `A step done by hand has no fence: say what to do, and where.` | +27 | R10 |
| T3, the same | `**More than one command** goes in` | ``**More than one command** (`&&`, `;`, `\|`, a second line) goes in`` | +32 | R10 (the `\|` is a plain pipe) |
| T3, the same | ``<slug>.sh` (NN:`` | ``<slug>.sh` in your checkout (NN:`` | +17 | R10 |
| T3, the same | `no secrets. Its block is` | `no secrets. The step says what it runs; its block is` | +28 | R10 |
| T3, the same | `list the commands; the lead writes the steps.` | `list the commands; it writes the steps and scripts.` | +6 | says who writes the scripts |
| T3, Status | `say what they're based on.` | `say what they're based on, or that history is too short.` | +30 | R10 |
| T4, header | `The repo's AGENTS.md wins on facts,` | `The repo's AGENTS.md, and the files it points to, win on facts,` | +28 | R10 |
| T3, Copy-ready steps | ``wherever it appears (hand-offs, `needs input:`, `/decide`, status, `kit-status mark`), and never only inline`` | `wherever it appears, never only inline` | -70 | examples of "wherever" |
| T3, the same | ``(expect: `branch 'ship/x' set up to track 'origin/ship/x'`)`` | ``(expect: `set up to track 'origin/ship/x'`)`` | -16 | the example still passes `steps_lint` |
| T3, Decision briefs | the four-line rule | the text below | -25 | same rules, fewer words |
| T3, Status | `never by editing the JSON` | `never by hand` | -12 | same rule |
| T4, fast line | `quick checks on the packages you changed and everything that depends on them` | `quick checks on what you changed and everything that depends on it` | -10 | same rule |
| T4, header | `CORE-RULES.md, and both apply.` | `CORE-RULES.md; both apply.` | -4 | same rule |

Decision briefs (R7):
```
Every question put to the user is a decision brief, never a bare question. First check `kit-status decision list <log>`:
decided questions stay decided. `kit-status decision template` prints the format and how to file it: run it before
writing one. Then point the user to `/decide <log>`.
```

## Where each removed rule is said (R10; T5 checks it line by line)

"Format" is `templates/decision-brief.md`. "H" is `skills/hawthorne/SKILL.md`, "M" is `skills/moab/SKILL.md`, "help" is `kit-status --help`
(lines of `bin/kit-status` at `d3425e9`; those after `:35` move down one with T1).

| removed from | rule | where it is still said |
|---|---|---|
| Decision briefs | the format; about 200 words; read the docs now; label a guess; the question tool as well; earliest-blocking first; the log and its two paths; `--supersedes`; how to add one; never write `decisions.md`; keep existing lists by D-id; what a worktree agent does | format, all of it |
| Unattended runs | started by `hawthorne start` after the user approves the overlay | H:57-71 |
| | inside the delegation rules, take the recommended option with `hawthorne decide` | H:183-197 |
| | the question tool is off | H:84 |
| | never push, open a PR or deploy; never loosen a test | H:91, H:94-95; WORKFLOW-RULES, Production; CORE-RULES, Truthfulness |
| Campaigns | one stage a night, a check-in every morning, planned in `campaign.md` | M:14-16, M:29 |
| | the user approves every re-plan too, and runs `moab approve`, `start` and `resume` from their own shell | M:21-23, M:70-72 |
| | the lead reads the journal first, and records what later nights need | M:104-106, H:97-100 |
| | record each exit criterion, only after checking it | M:106-107, H:100-102 |
| | quote `kit-status campaign` too; never from memory | M:110-111 |
| Status | the state file's path; computed from files and git | help:2, help:43 |
| | the planner and the verifier update it too | help:20 (skills and the lead); each agent's own text tells it to |
| | the forms of `mark` (`pr-open`, `merged`, `closed`, `deployed <stage>`) | help:16-17 |
| Copy-ready steps | relayed steps keep their numbers | H:218-219; "exactly as printed" stays |

**With no such place in the draft,** so put back above: what to say for a step done by hand; what counts as more than one command; that the
script goes in your own checkout; that the step says what it runs; that a forecast with too little history says so (`skills/status/SKILL.md:22`
has it, but the rule doesn't point there); that the files AGENTS.md points to win on facts too.

**Reworded, not removed:** examples and reasons (why the blank line before `---`, what "reporting to a lead" covers, the list after "wherever it
appears"). T5 lists them in one line.

## Defaults taken (so nobody asks)

**The command (T1)**
- `templates/decision-brief.md` is the 0.9.1 section with its heading (as `# Decision briefs`) and one change: `<specs dir>/decisions.md`
  becomes `{{SPECS_DIR}}/decisions.md`. R3 wants the specs directory filled in, while design.md says "word for word": R3 wins there.
- It prints the kit's own values, as R3 says. A repo that sets its own `SPECS_DIR`, or a kit that sets `REPO_DECISIONS_FILE`, still sees the
  kit's directory in that one sentence. `decision add` finds the right file by itself. A known limit for T5.
- `bin/kit-status` handles `decision template` right after `--help`: no enabled repo, no git, no trust check, no temp directory. It calls
  `ka_load` first, because `status_env` hasn't. `cmd_decision` has the verb too, and its usage line names it.
- It renders into a variable, then prints: a failed render prints nothing on stdout and exits 2.
- The help line goes after `decision show`. The range becomes `2,45` in `bin/kit-status` and in `AGENTS.md:35`.

**The overlay (T2)**
- The row is `'kit-status decision template' 'kit-status decision template' 'the brief format'`, just above `decision add *`.

**The size test (T4)**
- `tools/agent-eval.sh size` needs a git repo whose root is the core, which a vendored `core/` isn't (it exits 2 there). So the test copies
  `VERSION bin lib hooks rules agents skills templates tools` and `tests/mocks` into a scratch repo, without `tools/eval/tasks`, makes one commit
  and runs that copy's `size`, as `copy_core` in `test-agent-eval-size-0-10-0.sh:30-38` does. Tried from a plain copy of the core inside
  another directory: 10,728, the number the real history gives. The limit is written as 10,731, with its source.
- It measures this core's text, so a kit that vendors the release passes: `core/` can't be edited there.

**Dependencies.** The files each task owns are disjoint. T1 depends on T2 for a green branch, not for code.

**No formal model** (design.md). No new adapter key, so no ADAPTER.md or MIGRATION.md row; S10 writes the release's text.

## How the tasks run

- One package. A task's verify is its named test files, run with `bash` from the repo root. The lead runs `agent-verify fast` in the
  background after each merge into the stage branch, and `full` once per reviewed head: about 27 to 35 minutes each, never two at once.
- Tests come first in each id. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits
  `test(Tn): …`. The implementer runs `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …`
  (`docs(T3): …` and `docs(T4): …` for the rules, `docs(T5): …`). Only the implementer's branch merges. Everyone commits before
  reporting, and nobody but the lead runs `agent-verify`. A wrong committed test is fixed in another new file, never edited.
- Before reporting: `shellcheck -x -S style` over `tests/run.sh`'s whole list from the repo root, and `bash tests/test-clean.sh`.

**In every brief** (the journal's lessons from S1, and AGENTS.md's)
- Write and Edit tools only, never a heredoc, a redirect or `sed -i`: the run's guard reads their text as commands.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No `cd … &&` with quotes in it.
- A refused command ends that line of work. Don't try another spelling. `kit-status decision answer`, on a command line, is refused even as text:
  it belongs in the test file.
- No agent starts a Claude session or a sweep, or edits a locked test, a fixture, a skill or an agent source.
- A new test: mode 100755 before its first commit, no run of twelve digits, a time limit with a wide margin, `HAWTHORNE_RUN` and `KIT_ADAPTER` unset at the top.
- New locals in a sourced library take a prefix: `_dt_` in `decisions.sh`.
- A test over 600 s in an agent's shell is run in the background. Never run two of the overlay tests at once.

## Tasks

### T2: The overlay line (+1 review)
- verify: `bash tests/test-hawthorne-overlay-brief-template-0-10-0.sh && bash tests/test-contract-fold.sh && bash tests/test-hawthorne-ask-rules.sh && bash tests/test-kit-info-overlay-keys-0-9-0.sh && bash tests/test-hawthorne-overlay-cross-session.sh && bash tests/test-hawthorne-overlay-narrowing.sh && bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-hawthorne-overlay-review-r1-0-9-0.sh && bash tests/test-hawthorne-overlay-review-r2-0-9-0.sh && bash tests/test-hawthorne-overlay-review-r3-0-9-0.sh && bash tests/test-clean.sh`
- goal: a run's overlay allows exactly `kit-status decision template`, and nothing else that it didn't before
- requirements: R8, R14
- size: S
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-hawthorne-overlay-brief-template-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/overlay.sh` (one row in `hw_core_git_rules`)
- risk: high. It adds to what an unattended run may do without a prompt.
- precondition: the user's fixture edit is on the branch (`git log --oneline -3 -- tests/fixtures/hawthorne-overlay-0.5.0.txt`). If it isn't, park T2 with D-3.
- red before the change, on both mocks:
  - the dry run lists the command once, right above `decision add x --file f`; the written overlay holds `Bash(kit-status decision template)` once, and
    every other rule in it is one that 0.9.1 wrote (the test's own list).
  - the gate allows `kit-status decision template`. It denies `kit-status decision template x`, `kit-status decision templates`,
    `kit-status decision answer x D-1 --status decided`, and the command followed by `;`, `&&` or `|` and a second one (these pass before the change too).
- traps: the row has no `*`. Model the gate calls on `test-kit-info-overlay-keys-0-9-0.sh:380-393`. No command needs to exist for the row to pass the lint.

### T1: `kit-status decision template`
- verify: `bash tests/test-status-decision-template-0-10-0.sh && bash tests/test-status-decision-answer-stderr.sh && bash tests/test-status-decision-by-hand.sh && bash tests/test-status-decision-large-log.sh && bash tests/test-status-decision-unblocked.sh && bash tests/test-status-answer-label.sh && bash tests/test-status-all.sh && bash tests/test-status-estimate-0-9-0.sh && bash tests/test-status-approve-user-0-9-0.sh && bash tests/test-status-handoff.sh && bash tests/test-release-files.sh && bash tests/test-clean.sh`
- goal: `kit-status decision template` prints the brief format and how to file one, from anywhere, and writes nothing
- requirements: R3, R4, R5, R6, R13
- size: S
- milestones: M2, M3
- deps: T2
- owns:
  - test-writer: `tests/test-status-decision-template-0-10-0.sh`, `tests/fixtures/decision-brief-0.9.1.md` (new: the 0.9.1 section, for the comparison)
  - implementer: `templates/decision-brief.md` (new); `lib/status/decisions.sh`; `bin/kit-status` (the early dispatch, the help line, the range); `AGENTS.md` (`:35`,
    the `kit-status` range only)
- risk: medium. Every agent's questions depend on it once T3 lands.
- red before the change, on both mocks:
  - R3: exit 0, empty stderr, and stdout equal to the fixture with the mock's own marker, specs and proposals directories; no `{{` left.
  - R4: the same bytes from the main checkout, a linked worktree, a repo with no log, a repo the kit isn't enabled in, and a plain directory; every
    file and `git status` as before, and nothing left in `TMPDIR`.
  - R5: any argument gives exit 2, empty stdout and `usage: kit-status decision template`.
  - failure, in a copy of the core: the template missing, unreadable, or naming an unknown key gives exit 2, a reason on stderr and empty stdout.
  - R6 [PROPERTY], 100 cases, fixed seed: take the block between the fences, fill every `<...>` with random words, pick one of `yes/costly/no` and of `high/medium/low`;
    `decision add` takes it. The block unfilled is refused, and so is one with only a known placeholder left (`<option>`, `<reason>`).
  - the help lists the verb, and AGENTS.md's range prints exactly `--help`.
- traps: `CTX` and `MAIN` aren't set before `status_env`, so the function uses neither. The four `decision` verbs that exist stay byte for byte (R13). Each of the
  property's briefs needs its own question, or `add` refuses a duplicate. Root ignores file modes: skip the unreadable case there.

### T3: CORE-RULES.md, five commits
- verify: `bash tests/test-core-rules-diet-0-10-0.sh && bash tests/test-core-rules-background.sh && bash tests/test-core-rules-backlog.sh && bash tests/test-core-rules-comments-0-8-0.sh && bash tests/test-steps-docs.sh && bash tests/test-pipeline-review.sh && bash tests/test-pipeline-rules.sh && bash tests/test-hawthorne-session-env.sh && bash tests/test-kit-info-tidy-review-fixes.sh && bash tests/test-install-rules.sh && bash tests/test-clean.sh`
- goal: five sections of CORE-RULES.md are cut to what every session needs, one commit each
- requirements: R2, R7, R9, R10, R11, R14
- size: M
- milestones: M2, M3
- deps: T1, T2
- owns:
  - test-writer: `tests/test-core-rules-diet-0-10-0.sh` (new)
  - implementer: `rules/CORE-RULES.md`
- risk: high. It is what every agent in every repo with the kit reads, and a lost rule fails silently.
- commits, in this order, each touching one section: `docs(T3): Decision briefs …`, `… Unattended runs …`, `… Campaigns …`, `… Status …`, `… Copy-ready steps …`.
- red before the change, in blocks named for the commit they belong to, on the source and on both mocks' renders:
  - R7: the five things the section keeps, and no fenced format in it. R9: never ask or wait, park with the brief, a blocked command parks too, commits stay local, every other
    rule stands, the `hawthorne` skill is named.
  - Campaigns: the user approves, starts and resumes; `moab status`; the `moab` skill. Status: quote it, `init|sync|set`, `mark` as a step and never unasked, `--line`, history too short.
  - Copy-ready steps: the four rules put back above (these pass before the change too).
  - R11: the `#` and `##` headings, in order, are 0.9.1's (the test's own list), on both mocks.
- traps: the 0.9.1 file has `### D-<n>: …` inside a code fence, so skip fences when listing headings, or R11 contradicts D-1 A. Don't pin wording where a
  pattern does. `test-steps-docs.sh` allows 330 words in Copy-ready steps and lints the whole file. The file is read by `kit-info render`, so
  `{{ACTIONS_DIR}}` stays a key.

### T4: WORKFLOW-RULES.md and the size limit
- verify: `bash tests/test-context-size-0-10-0.sh && bash tests/test-pipeline-rules.sh && bash tests/test-pipeline-review.sh && bash tests/test-lean-keys-0-8-0.sh && bash tests/test-agent-eval-size-0-10-0.sh && bash tests/test-clean.sh`
- goal: the always-loaded text is at most 10,731 bytes, and a test holds it there
- requirements: R1, R2, R11, R12, R14
- size: S
- milestones: M2, M3
- deps: T3
- owns:
  - test-writer: `tests/test-context-size-0-10-0.sh` (new)
  - implementer: `rules/WORKFLOW-RULES.md` (one commit)
- risk: medium. The same readers as T3, in fewer lines.
- red before the change: the total (about 11,010 after T3). These hold already: WORKFLOW-RULES' headings are 0.9.1's, in order, on both mocks (R11); every agent and
  skill renders one `description:` line with no `: ` or ` #` in its value and no opening quote, bracket or other YAML mark (R12); the five shortened
  descriptions keep `/decide`, `/hawthorne` and `/moab` (onboard and status named no command) and their "Use for", "Use when" or "after it is enabled" (R12).
- traps: see "The size test". Set the scratch repo's git name and email in the test. When the total is over, print the rows, so the reader sees which file grew. If the
  user's descriptions patch isn't on the branch, the total is about 620 bytes over: park and say so, never cut more rules.

### T5: Docs, release notes and the stage's review
- verify: `bash tests/test-release-files.sh && bash tests/test-context-size-0-10-0.sh && bash tests/test-clean.sh`
- goal: README names the command, `release-notes.md` covers the stage with R10's list, and the stage is reviewed
- requirements: R10, R13, R14
- size: S
- milestones: M2
- deps: T1, T2, T3, T4
- owns: `README.md` (the kit-status bullet at `:16-17`), `docs/specs/core-0-10-0-context/release-notes.md` (new). No test-writer: no code changes.
- risk: low. Docs only.
- must hold: `release-notes.md` follows `docs/specs/core-0-9-0-metrics/release-notes.md`. It has R10's table, checked again by reading each cited line and comparing
  the final text with `git show v0.9.1:rules/CORE-RULES.md` and `WORKFLOW-RULES.md`; the size before and after, from `tools/agent-eval.sh size` on both refs; the commit
  of each change, so one can be reverted alone; and the known limits (Needs attention 5 and 6, the kit's own specs directory). No edit to CHANGELOG.md, VERSION, MIGRATION.md or
  ADAPTER.md. The test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round.
- then the lead: `agent-verify fast` in the background (it runs `tests/run.sh`, which tasks.md asks for; its shellcheck line must not say "NOT RUN"), then the reviewer
  beside `agent-verify full`, fix rounds, and the evidence, with the user's day step: the sweep from main's harness with `--core <the stage branch>`, then
  `compare --rule diet` (R15). To file in the backlog: `--brief` output, and this repo's own AGENTS.md (requirements.md, Out of scope).

## Estimate

An estimate, not a commitment: about 5 to 7 hours of the 10, reviews included. Based on S1 (2026-12-26): seven tasks took 42 to 69 minutes each, the lead's `fast` runs
included, and the review and evidence 40 minutes more. Five smaller tasks at about 40 to 50 minutes come to 3.5 to 4 hours; the review, `full` and one or two fix rounds with T2's
extra review add 1.5 to 3.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | S | - | M2,M3 | The overlay line for decision template |
| T1 | S | T2 | M2,M3 | kit-status decision template |
| T3 | M | T1,T2 | M2,M3 | CORE-RULES.md, five sections cut, one commit each |
| T4 | S | T3 | M2,M3 | WORKFLOW-RULES.md and the size limit |
| T5 | S | T1,T2,T3,T4 | M2 | Docs, release notes and the stage's review |

```mermaid
graph LR
  T2["T2 overlay line, +1 review"] --> T1["T1 decision template"]
  T1 --> T3["T3 CORE-RULES, five commits"]
  T2 --> T3
  T3 --> T4["T4 WORKFLOW-RULES, size limit"]
  T1 --> T5["T5 docs, notes, review"]
  T2 --> T5
  T3 --> T5
  T4 --> T5
```
