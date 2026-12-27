# core-0-10-0-context: release notes

The context diet (IA-2, B-29): less text in every session, with no rule meant to be lost. Built from requirements.md
(R1-R15), plan.md's "Defaults taken", D-1 A, D-2 A, D-3 A and the code on the stage branch. The release's own
CHANGELOG.md, VERSION and MIGRATION.md text is S10's.

## CHANGELOG lines

**New: `kit-status decision template` (R3 to R6)**
- Prints the decision-brief format and how to file one: what CORE-RULES.md's "Decision briefs" section held in 0.9.1,
  now `templates/decision-brief.md`, with the kit's enable marker, specs directory and proposals directory filled in.
- Writes nothing. Works in a linked worktree, a workspace, a repo the kit isn't enabled in and a plain directory.
- Exit 0; 2 with nothing on stdout for any argument, or when the template can't be rendered.

**A Hawthorne run may read the format (R8)**
- The run's overlay has one more row, `Bash(kit-status decision template)`, with no `*`: the command with anything after
  it is not allowed.

**Shorter always-loaded text (R1, R2, R7, R9)**
- CORE-RULES.md: "Decision briefs" keeps the rules for when to ask and points at the command; "Unattended runs" keeps
  what binds every agent in a run and points at the `hawthorne` skill; "Campaigns" points at the `moab` skill; "Status"
  and "Copy-ready steps" say the same in fewer words. No heading is renamed, removed or moved (R11).
- WORKFLOW-RULES.md: a shorter header and shorter lines for the fast and full checks.
- The descriptions of the `decide`, `hawthorne`, `moab`, `onboard` and `status` skills are shorter (D-2 A). No skill
  body and no agent source changed (R13).

## MIGRATION text

- No new adapter key, no changed default. One new verb, `kit-status decision template`.
- `kit-status`'s `--help` range in AGENTS.md moved to `2,45`.
- `decision add`, `answer`, `list` and `show` are unchanged (R13).

## Size

`tools/agent-eval.sh size --core <ref>`, in bytes (rules and descriptions, rendered for the web mock):

| ref | CORE-RULES.md | WORKFLOW-RULES.md | agent and skill descriptions | total |
|---|---|---|---|---|
| `v0.9.1` | 8,902 | 3,040 | 3,388 | 15,330 |
| stage branch (at `a323ae3`) | 5,199 | 2,758 | 2,771 | 10,728 |

4,602 bytes less (30.0%), about 1,150 tokens at bytes / 4. The limit is 10,731 (R1), so 3 bytes are free.

## Removed rules and where each is still said (R10)

Line numbers are this branch's. "Format" is `templates/decision-brief.md`, which the command prints; "help" is
`kit-status --help`, cited as lines of `bin/kit-status`; "H" is `skills/hawthorne/SKILL.md`; "M" is
`skills/moab/SKILL.md`; "CORE" is `rules/CORE-RULES.md`.

| removed from | rule | where it is still said |
|---|---|---|
| CORE, Decision briefs | the sources of a question (spec self-critique, planner, reviewer, hand-offs, onboarding, implementer) | Format:2-3 |
| | the brief format itself | Format:5-17 |
| | about 200 words; read the docs and code now; label a guess | Format:18-19 |
| | the question tool as well, after the written brief | Format:20-21 |
| | earliest-blocking first, and which can take the default | Format:22 |
| | the log, its two paths, and that they apply in enabled repos | Format:24-25 |
| | `--supersedes` when new facts contradict an answer | Format:26-27 |
| | how to add a brief; never write `decisions.md`; why it goes through a file | Format:28-30 |
| | keep existing open-question lists, by D-id | Format:31-32 |
| | agents in a worktree can't write the log, and where their brief goes | Format:33-34 |
| CORE, Unattended runs | started by `hawthorne start` after the user approves the overlay | H:57-71 |
| | inside the delegation rules, take the recommended option with `hawthorne decide`, otherwise park | H:178-198 (CORE:52 now says only "parks": see Known limits, R1-1) |
| | the question tool is off in a run | H:84 |
| | never push, open a PR or deploy; never loosen a test | H:91, H:94-95; `rules/WORKFLOW-RULES.md`:19 and :24; CORE:8-9 |
| CORE, Campaigns | one stage a night, a check-in every morning, planned in `campaign.md` | M:14-16, M:29 |
| | the user approves every re-plan, and runs `moab approve`, `start` and `resume` from their own shell | M:21-23, M:70-72 |
| | the lead reads the journal first, and records what later nights need | M:104-106, H:97-100 |
| | record each exit criterion, only after checking it | M:106-107, H:100-102 |
| | quote `kit-status campaign` too; never report a campaign from memory | M:110-111 |
| CORE, Status | the state file's path; computed from files and git | help: `bin/kit-status`:2 and :44 |
| | the planner and the verifier update the status too | help: `bin/kit-status`:20 (skills and the lead); `agents/planner.md`:59, `agents/verifier.md`:29-31 |
| | the forms of `mark` (`pr-open`, `merged`, `closed`, `deployed <stage>`) | help: `bin/kit-status`:16-17 |
| | run `mark` only when the user asks "explicitly" (CORE:61 now says "unless they ask") | `skills/status/SKILL.md`:28-29 |
| CORE, Copy-ready steps | relayed steps keep their numbers | H:218-219 (CORE:41 keeps "exactly as printed") |
| WORKFLOW-RULES, header | truthfulness, decision briefs, unattended runs and status are in CORE-RULES.md | CORE's own headings (:6, :12, :51, :58); WORKFLOW-RULES:4 says it loads with it |
| | this file names the commands | CORE:3-4 |

Said in fewer words but still in CORE: an unknown value is explained above its block (:31); `--check` lists where the
status file and reality disagree (:59); agents in a worktree report to the lead and don't update the status (:60).

Only reworded, or an example or reason dropped: the places a command can appear in, the sample `expect:` text, "as is",
"truly" unknown, why a blank line goes before `---`, what "reporting to a lead" covers, the PR-in-the-browser and
morning-report examples, "never by editing the JSON" (now "never by hand"), "Project facts live in the repo's AGENTS.md"
(the rule that it wins on facts stays), and the wording of the fast and full checks.

## Commits, so that one change can be reverted alone (R2)

Each of these reverts without a conflict against `a323ae3`.

| change | commit | test block to drop with it, in `tests/test-core-rules-diet-0-10-0.sh` |
|---|---|---|
| CORE, Decision briefs | `e4dfd21` | `block_decision_briefs` and its line in the closing loop |
| CORE, Unattended runs | `c732225` | `block_unattended_runs` and its line |
| CORE, Campaigns | `9e14791` | `block_campaigns` and its line |
| CORE, Status | `e77fa05` | `block_status` and its line |
| CORE, Copy-ready steps | `a1575c3` | `block_copy_ready_steps` and its line |
| WORKFLOW-RULES.md | `a323ae3` | none |
| the five descriptions (the user's) | `cd760db` | none; the commit holds its own sums in `tests/fixtures/render-0.4.0.sha256` |

Reverting any one of the seven also turns `tests/test-context-size-0-10-0.sh` red: the total goes over `LIMIT`. That
test, and the block above, are locked, so the edit is the user's, in the same commit as the revert.

The command (`3b8c22a`) and the overlay row (`b59f724`) are separate commits. The shorter "Decision briefs" section
needs both.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-hawthorne-overlay-brief-template-0-10-0.sh`, `tests/test-status-decision-template-0-10-0.sh` with
  `tests/fixtures/decision-brief-0.9.1.md`, `tests/test-core-rules-diet-0-10-0.sh` and
  `tests/test-context-size-0-10-0.sh`.
- The user's locked edit: `tests/fixtures/hawthorne-overlay-0.5.0.txt` (D-3 A, `0fedb9f`).

The user's other locked edit, the render sums for the descriptions, is already on main (`cd760db`). No mock changed.

## Known limits

- `dec_lint` doesn't know three of the format's placeholders: `<A/B>`, `<how we'd notice, cost to undo>` and
  `<which milestone moves and roughly how much>`. A brief with only those left unfilled is accepted, as in 0.9.1. The
  format printed unfilled is still refused.
- The printed format names the kit's own specs directory, not one a repo sets with `SPECS_DIR`, nor a kit's
  `REPO_DECISIONS_FILE`. `decision add` still files into the right log.
- Dropping one change after the sweep needs an edit to a locked test (see above).
- `kit-status` on PATH is the installed release until the user installs the new one, so until then the command runs by
  path (`bash bin/kit-status decision template`).

From review r1, all low, and left as they are because the first two change text the user approved:
- "Unattended runs" says any question parks the task, while the `hawthorne` skill has the lead decide one inside the
  delegation rules. It errs on the safe side (R1-1, B-313, with a wording that fits).
- `mark` lost the word "explicitly", and the place that still has it isn't one the Status section points at (R1-2, B-314).
- `kit-status decision list` is now named as the first check in every repo. Where the kit isn't on, it exits 2 and says
  so (R1-3, B-315).
- When an adapter value names an unknown key, `kit-info render` leaves a hole and exits 0, and so does the printed format.
  This is older than the stage (R1-4, B-316).
- 3 bytes are left under the size test's limit, so a later rule needs a cut of the same size (B-317).

## Still to come (R15)

Not done, and not claimed: the user's sweep on the stage branch's text, then `tools/agent-eval.sh compare` of the
baseline and that sweep with `--rule diet`. It must say KEEP before S2 merges. On DROP, the change behind the loss is
reverted and the size is measured again.
