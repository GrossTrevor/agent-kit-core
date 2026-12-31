# core-0-10-0-change: plan

Stage S9 of the campaign core-0-10-0: change specs, and the hook guard outside runs (IA-5.2, B-76). One spec, one stage branch
(`ship/core-0-10-0-s9-core-0-10-0-change`), six tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground agent at a time, on the
installed 0.9.1 kit. Inputs: requirements.md (R1-R23, M1-M3), design.md, tasks.md (T1-T6), decisions.md, `docs/specs/core-0-10-0/campaign.md` (S9, Scope limits, Risks, Delegation) and
its journal. Checked against main at `e0e5251`, which holds S8.

## Open questions

None. D-3 is answered (A, by the user on 2026-12-31): `docs/proposals/core-0-10-0-change-texts-edit.patch` now holds the reworded phrase and the planner's two new sums.

## Needs attention

D-1 A, D-2 B and D-3 A are answered. No night task changes a locked file. Nothing here needs a production action. Pushes, PRs and merges are the user's.
Items 1 to 6 are places where design.md, followed to the letter, would miss a requirement or break one. Each has a default below that keeps the requirement, so none is a question.

1. **The edit rule has to come earlier than design.md puts it.** "Before the vendored question" is too late: `hooks/kit-guard-tests.sh` first leaves with exit 0 when the edited file's directory is in no
   work tree (`kit_scope "$sdir" || exit 0`), and `.git/hooks` is in none. In repo mode the default hook would never be asked about. T3 puts the rule above that line and takes the scope from the payload's directory or the file's repo.
2. **A question must not replace a refusal (R20).** Asked first, as designed, a locked test that lies in the hooks directory (`.husky/x.test.js`) would go from refused to a question. So T3 only notes that
   the file is a hook file, runs every check there is today, and asks where the guard would otherwise let the edit through or ask.
3. **The quick test that skips the reading would miss R19's link.** With `.githooks` reachable as `h`, `rm h/pre-commit` names neither `hook` nor the directory. So does `rm pre-commit` from inside the directory. T4 gives its rule its own quick
   test: a word of R17's list, or a `>`.
4. **`kit-status --check` skips `check_tasks` in a workspace** unless `CHECK_WORKSPACE_REPOS` is on (`lib/status/check.sh`, `check_one`), and it is off by default. The notes of R4 would never show there. The change check needs no git, so
   T1 calls it from `check_one`, in every mode. In `hawthorne questions` it stands outside the block that needs the status file, for the same reason.
5. **A 1 MB message takes main's guard about 20 s already** when it has 38,000 lines, before any new code. T2's 1 MB test uses one long line (0.8 s on main), and a many-line message of 100 KB (2.2 s). A many-line one of 1 MB would fail on a busy machine for main's own cost.
6. **git accepts `--no-veri` and longer, not `--no-ver`.** The shorter ones are ambiguous with `--no-verbose`, and git 2.53 refuses them. Refusing them too is harmless. `-uno`, `-Sn` and `-mn` carry an `n` that is a value: they pass.
7. **One hook file is outside the spec.** With `ENABLE_PRECOMMIT=gitdir` and a team's own hooks path, the kit's checks sit in the git directory's `hooks/<kit>-pre-commit`, which the active hook calls. It is neither in the active directory nor
   `.githooks/pre-commit`, so R15 and R17 don't cover it. It goes in Known limits and the backlog. Guarding it would be a change beyond the spec: park, don't add.
8. **The user's patch goes on the stage branch, never on main,** before prep. T5 is red without it. As first approved it turned a locked test red; corrected (D-3 A), no test that was run is red, and `fast` may run at any time.
9. **The night's agents use the installed 0.9.1 guards.** Only tests exercise the new rules, and nothing shows that a real planner follows the new text. The release notes say both.

## The recount (R20, R21)

**No locked edit beyond the patch, as corrected by D-3 A.** The patch's own files are `tests/fixtures/render-0.4.0.sha256`, `tests/test-kit-info-skill-names.sh` and `tests/test-kit-info-skill-names-exact.sh`: the user's, made before the night, so they get no pinned row here.

Checked by searching all 495 test files, the fixtures and the mocks, and by running tests against a throwaway prototype of T1 to T4 in a scratch clone of `e0e5251` with the patch applied.

| what changes | who could turn red | a locked edit? |
|---|---|---|
| `hooks/kit-guard-bash.sh`: the commit rule and the hook-file rule | 51 files run or copy it (T2's list). None sends it a commit with the skip flag, a hooks path or a change of a hook file | no |
| the same, for a command cut off in a quote or a heredoc | the guard tests that send broken quoting | no: all 51 pass on the prototype, which refuses a cut-off command |
| `hooks/kit-guard-tests.sh`: the question | 38 files run or copy it (T3's list). None edits a file in a hooks directory | no |
| three new files in `lib/` | nothing counts or lists `lib/`. Tests that copy the core copy all of `lib/`; those that break one library break an old one. README's layout is read for names that must be there, not for extra ones | no |
| a hook that sources more | `kit-info health` runs both guards on its probes (`tests/test-kit-hooks-health.sh`, `tests/test-kit-info-stamp-dir.sh`); the probes hold no commit | no: a missing library makes the probe fail, which is right |
| the hook libraries' text | `tests/test-slots.sh`, `tests/test-slots-adapter-layers.sh` and `tests/test-verify-stamp.sh` grep the hooks and the old libraries for words that must not be there | no, if the hooks never name slots, `kit_tool_hint` or `reinstall_hint` |
| `kit-status --check` and `hawthorne questions` | the tests that read their output (T1's two lists). No spec in a test, a fixture or a mock has the line `**Type:** change`, so R6 keeps their output | no |
| `lib/hawthorne/run.sh` and `lib/status/check.sh` source one more file | the tests that load `run.sh` by hand, without `bin/hawthorne`, some with no `CORE_HOME` | no, **if both find it by their own path**, as `run.sh` finds `headsup.sh` |
| the skill, planner and render texts (the patch) | the render, pipeline, text and size tests (T5's lists) | **the patch only, as corrected (D-3 A)** |
| README.md and AGENTS.md | `tests/test-release-files.sh`, `tests/test-verify-docs.sh`, `tests/test-pipeline.sh`, and the tests of the help ranges | no, if T6 only adds |

**What was run:** in the scratch clone, four files at a time.
- 69 files that name either guard: all pass on the prototype.
- 45 files that read `--check` or `hawthorne questions`, or load `run.sh`, `check.sh` or `plan-pins.sh` by hand: all pass on the prototype.
- 69 files that name an agent, a skill or a sum, on the patch with D-3 A: all pass. With the patch as first approved, `tests/test-brief-text-planner-0-10-0.sh` fails 24 of 54 checks and the 31 other text tests that were run pass.
- About 30 commands and 9 edits by hand on the web mock: a sample of the forms in R8 to R11 and R17 to R19 is refused, the twins tried pass (not tried: links, most wrappers, the workspace mock), and the default hook and a new file in the active directory are asked about. The prototype's cost gave item 5 and T2's trap.
- **Not run:** `agent-verify`, `tests/run.sh`, shellcheck, the other test files, and the two property tests. The night's first `fast` covers the files.

A red test outside this list at night is a new finding: park, don't edit.

## Defaults taken (so nobody asks)

**The change check (T1)**
- `lib/plan-change.sh` is sourced by `lib/status/check.sh` and `lib/hawthorne/run.sh`, through `BASH_SOURCE`. `bin/` doesn't change.
- The first task is the first row of `## Task index`. Its deps are read as `task_rows` (`lib/status/write.sh`) reads them: split at commas and blanks, with `-` and `none` left out, and the heading matched by its beginning.
- A spec without a requirements.md (a bugfix spec) isn't a change spec: no output. A requirements.md that is there but can't be read (mode, folder, dead link): "didn't run", since it may be one (R5). A change spec without a plan.md: no output.
- Unreadable, and said so: a plan that can't be read or has no task row; a pinned table that `pp_table` refuses; `## Tests this changes` missing, empty, given twice, or with a `- ` line without a backticked path; a NUL byte in either file.
- `none` counts in any letter case, with a final full stop. A line that isn't a `- ` line continues the one above.
- Both commands print the ids and paths with control characters taken out. The notes come in the plan's order.
- `--check` prints them as `note` lines, so its count of notes grows; that is the only other change.

**The word reader and the commit rule (T2)**
- Refused as skip flags: `--no-veri` and longer, and `n` in a bundle before a letter that takes a value (`m`, `F`, `C`, `c`, `t`) or may have one joined on (`u`, `S`). A later `--verify` doesn't undo it.
- `git config`: refused for a value, `set`, `unset`, `--add`, `--replace-all`, `--unset`, `--unset-all`, and for removing or renaming the whole `core` section, with any scope option or `--file`. The key alone, `get`, `--get*` and `--show-*` pass.
- One git command: `-c`, `--config-env`, and `GIT_CONFIG_KEY_<n>` or `GIT_CONFIG_PARAMETERS` naming the key, before the command, behind `env`, or in an `export`. `GIT_CONFIG_GLOBAL` and the like name a file, not the key: a known limit.
- A reading that is cut off is refused only when the command names git with `commit` or the key, or names a hook (R13). Any other passes, as on main. bash runs a command whose heredoc never ends, so the rules also run on what was read before the cut.
- The rule asks `kit_scope` with the payload's directory and nothing else (requirements.md, "Defaults taken").
- The refusal names `-F <file>` as the way out for a message.

**The hook file and the edit rule (T3)**
- A path is asked about for two repos: the payload directory's and the file's own. For a file inside a git directory, the second one is that git directory's repo. A hooks path outside any repo is found through the first.
- A path that is in no repo, such as the root of a workspace, has no active hooks directory: "no", not "can't tell".
- "Can't tell" is git or `realpath` failing inside a repo. An empty `core.hooksPath` does that, so every edit there is refused until it is fixed: the message names the setting.
- A hooks path that points at the repo's root makes every file a hook file. It asks each time: a known limit.
- A hook that git no longer uses, such as `.git/hooks/pre-commit` beside a hooks path of `.githooks`, isn't guarded.

**The shell rule for the hook file (T4)**
- A plain `cd` inside `( )` ends with the group. A leading `~/` is the home directory. Braces, like `$` and globs, can't be resolved and pass.
- `cp`, `ln` and `install` also take their destination from `-t` and `--target-directory`. `sed -i` counts in a bundle (`-Ei`, `-i.bak`) and as `--in-place`.
- Removing a parent (`rm -rf .git`) doesn't name the hook or its directory: a known limit.
- One `git` call and one `realpath` call for a command, however many words it has.

**No e2e task.** `kit-info slots e2e` gives Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md): R7 and R12 have property tests.

## How the tasks run

- One package. The order is T1, T2, T3, T5, T4, T6. T1, T2, T3 and T5 share no file and can be written while `fast` runs on an earlier merge. T4 starts from a branch that holds T2 and T3, since it works in T2's files and calls T3's library.
- Tests come first. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer runs `git merge --ff-only <its branch>`, changes only what it owns and commits
  `feat(Tn): …` (`docs(T6): …`). Only the implementer's branch merges. Everyone commits before reporting. T5 has no implementer: its test-writer's branch merges.
- A wrong committed test is fixed in another new file, never edited. A property test runs with at least 30 seeds on the prototype, and the lead reads its model, before its commit (B-379).
- The verify commands run files at once with `xargs`, which exits 123 when one fails. Start each in the background: a foreground call ends at 10 minutes. While `agent-verify` runs, use `-P 1`.
  The dry run marks these lines REFUSED only because a pipe into `xargs` can't be an allow rule. They run in the sandbox, as in S4 to S8: don't park for that.

**What the lead does itself**
- `df -m /tmp` first, then `TEST_JOBS=4 agent-verify fast` in the background after a merge, never two at once, and `TEST_JOBS=4 agent-verify full` once per reviewed head, beside the review. One `fast` can cover several merges.
- `agent-verify diff`, and `git diff --name-status main HEAD -- agents/ skills/ rules/ tests/ hooks/ lib/ tools/` before the review: new test files, the owned files and the user's one commit, nothing else (R3, R14, R20, R21).
- Three reviews with the Codex second opinion, all "+1 review": T2 and T3 can share one, T4 has its own, and the whole branch gets the stage's, at the main checkout's `.agent/review/ship/core-0-10-0-s9-core-0-10-0-change.md`. A reviewer in a worktree can't write there: the lead copies the file over.
  The focus: anything main refuses that now passes or only asks; an ordinary commit that is refused (R10); a hook that crashes or times out; a list read as empty.
- The lead reads each fix round's diff first. Its brief names the findings and forbids anything beyond them. Every round compares the head with main as well as with the last round, and every guard fix round has its own review before the merge.
- **When to stop fixing:** after two fix rounds, a spelling that main also lets through is filed, not fixed (campaign, Risks). A loosening still blocks. Other ways to write the hook file are known limits from the start.
- Leave three hours after the first review. If the night runs short, park T4: T1, T2, T3 and T5 stand without it, and T6 then leaves R17 to R19 out of the docs.
- The evidence, the journal, the exit criteria, and what to file in the backlog: open findings go under Known limits in `release-notes.md` and in the evidence.

**In every brief** (S4's six parts: objective, reading list, owned files, verify, stop rules, report)
- The first line under the reading list: Write and Edit tools only, never a heredoc, a redirect or `sed -i`. The guards read their text as commands.
- Test files build the skip flag from parts. A command line that names it is refused in the night.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`. No quote inside the message.
- A refused command ends that line of work. Never try it in another form. Write it down and report it.
- Never change this repo's own hook, hooks path or git config. Tests do that in scratch repos, with `HOME` set to a scratch directory.
- Scratch directories come from `mktemp -d` under `TMPDIR` and are removed at the end. A file in `.agent/tmp` has `0-10-0-s9` in its name.
- Don't run `agent-verify`; the lead does. Don't touch `agents/`, `skills/`, `tests/fixtures/`, `tests/mocks/`, a committed test, `lib/hawthorne/policy.sh`, `lib/kit-rules.sh` or `docs/specs/backlog.md`.
- A new test file: mode 100755, `HAWTHORNE_RUN`, `HAWTHORNE_APPROVED`, `KIT_ADAPTER` and `MOAB_NOW` unset at the top, no run of twelve digits, addresses only at the example domains,
  `code <name> <want>` with two arguments and each exit check seen failing once, wide time limits, both mocks, nothing from this repo's git history.
- Four questions for every test brief: what if a file can't be read, is a dead link or a folder; what if the text holds a NUL byte, no final newline or odd line ends; what if the library that holds the check doesn't load; and what if git, awk or `realpath` fails?
- A list is captured before the loop that reads it. `x=$(fn_that_dies)` needs `|| exit 2`. A here-string loop ends `|| return 1`. Locals in a shared library get a prefix.
- Before reporting: `shellcheck -x -S style` on the files it changed (the lead checks the whole list), and `bash tests/test-clean.sh`.
- The final message: what was run with its result, what changed, what is unsure, and any backlog entry.

## Tasks

### T1: The change check
- verify: `printf '%s\n' tests/test-change-check-0-10-0.sh tests/test-change-check-prop-0-10-0.sh tests/test-hawthorne-init-blocked.sh tests/test-hawthorne-init-ship-plan-0-8-1.sh tests/test-hawthorne-pinned-run.sh tests/test-pinned-bounded-0-9-0.sh tests/test-plan-pins-flag.sh tests/test-plan-pins-review-r1-0-9-0.sh tests/test-plan-pins-review-r2-0-9-0.sh tests/test-plan-pins-sources-0-10-0.sh tests/test-plan-pins.sh tests/test-status-check-run-ship-0-8-1.sh tests/test-status-check-workspace-owns.sh tests/test-status-check-workspace.sh tests/test-status-repo-log.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- second list, which must pass too: `printf '%s\n' tests/test-hawthorne-approved-copy-sessions.sh tests/test-hawthorne-dirty-newline-names.sh tests/test-hawthorne-halftime-0-9-0.sh tests/test-hawthorne-heartbeat-contract.sh tests/test-hawthorne-lead-result.sh tests/test-hawthorne-plan-verifies.sh tests/test-hawthorne-preflight-stamp.sh tests/test-hawthorne-report-actions.sh tests/test-hawthorne-report-numbers.sh tests/test-hawthorne-session-time-0-9-0.sh tests/test-kit-info-specs-ignored-0-6-2.sh tests/test-locks.sh tests/test-moab-close-followups-0-9-0.sh tests/test-owner-review-r3-0-10-0.sh tests/test-review-r1-0-9-0-report.sh tests/test-status-answer-label.sh tests/test-status-ask-tag.sh tests/test-status-backlog-check.sh tests/test-status-backlog-r2-fixes.sh tests/test-status-backlog-r3-fixes.sh tests/test-status-backlog-review-fixes.sh tests/test-status-backlog-rows-0-9-0.sh tests/test-status-decision-unblocked.sh tests/test-status-estimate-0-9-0.sh tests/test-status-milestones-auto.sh tests/test-status-people-review-s5-r1.sh tests/test-status-review-r1-0-7-0.sh tests/test-status-route-0-10-0.sh tests/test-status-spec-shapes.sh tests/test-status-stage-branch-0-10-0.sh | xargs -P 4 -n 1 bash`
- about 4 and 7 minutes with nothing beside them, without the new tests.
- goal: a change spec whose plan doesn't follow its shape says so at prep, and no other spec's output moves
- requirements: R4, R5, R6, R7
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-change-check-0-10-0.sh` (new), `tests/test-change-check-prop-0-10-0.sh` (new)
  - implementer: `lib/plan-change.sh` (new), `lib/status/check.sh`, `lib/hawthorne/run.sh`
- risk: low. It only prints. The two files it changes are shared by every check and every run, so a library that doesn't load must not stop `next` or `task start`: only the notes say "didn't run".
- red before the change, on both mocks and in both commands:
  - each of R4's three notes on and off, alone and together; the exit code the same with and without notes; the workspace mock with `CHECK_WORKSPACE_REPOS` off and on.
  - the marker: in a fence (backticks and tildes), in another letter case, with trailing blanks and a carriage return, indented, in the middle of a line, with another word after it, absent.
  - each unreadable case under "Defaults taken". Each prints one line and never nothing.
  - green before and after: a feature spec and a bugfix spec, whose whole output equals text taken from the same command with the new library's call stubbed out.
  - R7 [PROPERTY], in its own file: random acyclic plans, against a model that walks the deps from each task. The model must not copy the code's loop.
- traps: task ids and paths come from a file, so none may reach bash arithmetic or a `test -gt`. In a workspace the paths start with the repo's name, in the list as in the pinned table.

### T2: The word reader and the commit rule
- verify: `printf '%s\n' tests/test-commit-guard-0-10-0.sh tests/test-commit-guard-prop-0-10-0.sh tests/test-headsup-guard-0-10-0.sh tests/test-kit-fail-closed.sh tests/test-kit-guard-bash-0-6-2.sh tests/test-kit-guard-bash.sh tests/test-kit-guard-env-heredoc.sh tests/test-kit-guard-forms.sh tests/test-kit-guard-r2-0-6-2.sh tests/test-kit-guard-r3-0-6-2.sh tests/test-kit-guard-r4-0-6-2.sh tests/test-kit-guard-review-0-6-2.sh tests/test-kit-guard-round2.sh tests/test-kit-guard-round3.sh tests/test-kit-guard-round4.sh tests/test-kit-guard-round5.sh tests/test-kit-guard-round6.sh tests/test-kit-guard-round7.sh tests/test-kit-guard-round8.sh tests/test-kit-guard-tests-pinned.sh tests/test-kit-guard-tighten.sh tests/test-kit-health-precommit.sh tests/test-kit-hooks-health.sh tests/test-kit-info-stamp-dir.sh tests/test-slots-adapter-layers.sh tests/test-verify-kit-review-s3.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- second list, which must pass too: `printf '%s\n' tests/test-config-trusted-d12-0-6-2.sh tests/test-config-trusted-d12-r7-0-6-2.sh tests/test-config-trusted-d6-0-6-2.sh tests/test-config-trusted-hooks-scope.sh tests/test-config-trusted-hooks.sh tests/test-config-trusted-review-0-6-2.sh tests/test-config-trusted-review-r1.sh tests/test-config-trusted-review-r2.sh tests/test-config-trusted-review-s2.sh tests/test-config-trusted-review-s2b-r1.sh tests/test-config-trusted-review-s2b.sh tests/test-config-trusted-review-s2c-r1.sh tests/test-config-trusted-review-s2c.sh tests/test-config-trusted-review-s2d-r1.sh tests/test-config-trusted-review-s2d.sh tests/test-install-hooks.sh tests/test-install-onfailure.sh tests/test-install-review-s4c.sh tests/test-install-settings.sh tests/test-install.sh tests/test-kit-stamp-trusted.sh tests/test-stamp-trust-review-s2.sh tests/test-stamp-trust-review-s2b.sh tests/test-stamp-trust-review-s2c.sh tests/test-stamp-trust-review-s2d-r1.sh tests/test-stamp-trust-review-s2d-r2.sh tests/test-stamp-trust-review-s2d.sh | xargs -P 4 -n 1 bash`
- about 3 and 4 minutes with nothing beside them, without the new tests.
- goal: outside a run, a commit that skips the hooks and a change of the hooks path are refused, and a message that only mentions them passes
- requirements: R8, R9, R10, R11, R12, R13, R14
- size: L (the reader and its first rule can't land apart)
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-commit-guard-0-10-0.sh` (new), `tests/test-commit-guard-prop-0-10-0.sh` (new)
  - implementer: `lib/kit-words.sh` (new), `hooks/kit-guard-bash.sh`
- risk: high. Every shell command of every session goes through this hook, and it fails closed: a mistake blocks ordinary work, or a crash blocks everything. +1 review.
- red before the change, on both mocks, each refused form beside a passing twin:
  - R8's flags as listed under "Defaults taken", with the option before and after the message. Twins: `-m -n`, `-mn`, `-amn`, `-uno`, `-Sn`, `--author -n`, `-- -n`, `git log -n 3 && git commit -m x`.
  - R9's forms, the key in any letter case. Twins: the reading forms.
  - R10's mentions: `-m`, `-F`, a quoted string over lines, a heredoc fed to `-F -`, and **the heredoc in `"$(cat <<'EOF' … EOF )"`, which Claude Code writes, with an apostrophe, a quote and a `)` in the body**; `echo`, `grep`, a comment, `kit-info health`'s flag.
  - R11: after `cd`, `;`, `&&`, `|`, a newline, `(`, `if … then`; git's global options with a value; each wrapper with options; one level of `bash -c` and `eval`, single and double quoted. A second level passes: a known limit.
  - R13: cut off in each kind of quote, in `$(` and in a heredoc; awk replaced by one that fails, prints nothing or stops early; the library missing.
  - outside a kit-enabled checkout: passes. An `allow-commands` line: still refused. A run's refusals, in the words they have today (R14).
  - cost: item 5's two messages, each under 30 s.
  - R12 [PROPERTY], in its own file: random message text (quotes, backslashes, `$`, backticks, newlines, the flag itself) in each of R10's forms, quoted by the test for that form. It passes; with the flag added outside, it's refused. The oracle is a real `git commit` in a scratch repo whose hook fails.
- traps:
  - `LC_ALL=C` for awk, or `substr` gets slow on non-ASCII text. **Don't add to an array element one character at a time:** the prototype did, and a 1 MB double-quoted message took 31 s instead of under 1 s. Take a run of plain characters with `match`, and collect pieces.
  - `<<<`, `<<-`, several heredocs on one line, and a heredoc inside `$( )`. `$'…'` has its own escapes.
  - awk's last record says that it finished. No such record refuses, as `kg_g8` does.
  - The rule runs after the action-script rule and doesn't look at `kg_allowed`.

### T3: The hook file and the edit rule
- verify: `printf '%s\n' tests/test-hook-edit-guard-0-10-0.sh tests/test-base-branch-fallbacks.sh tests/test-fixes-review-r1b-0-9-0.sh tests/test-hawthorne-pinned-run.sh tests/test-kit-guard-tests-inplace.sh tests/test-kit-guard-tests-pinned.sh tests/test-kit-guard-tests-repo-globs-order.sh tests/test-kit-guard-tests-repo-globs.sh tests/test-kit-guard-tests.sh tests/test-kit-health-precommit.sh tests/test-kit-hooks-health.sh tests/test-pinned-bounded-0-9-0.sh tests/test-plan-pins-review-r1-0-9-0.sh tests/test-plan-pins-review-r2-0-9-0.sh tests/test-plan-pins-sources-0-10-0.sh tests/test-verify-config-guard-keys.sh tests/test-verify-guard-keys-0-6-2.sh tests/test-verify-guard-keys-d13-0-6-2.sh tests/test-verify-guard-keys-d13-r7-0-6-2.sh tests/test-verify-guard-keys-d13-r8-0-6-2.sh tests/test-verify-review-s2f-round2.sh tests/test-verify-review-s2f.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- second list, which must pass too: `printf '%s\n' tests/test-config-trusted-d12-0-6-2.sh tests/test-config-trusted-d12-r7-0-6-2.sh tests/test-config-trusted-d6-0-6-2.sh tests/test-config-trusted-hooks.sh tests/test-config-trusted-review-0-6-2.sh tests/test-config-trusted-review-r1.sh tests/test-config-trusted-review-r2.sh tests/test-config-trusted-review-s2.sh tests/test-config-trusted-review-s2b-r1.sh tests/test-config-trusted-review-s2b.sh tests/test-config-trusted-review-s2c-r1.sh tests/test-config-trusted-review-s2c.sh tests/test-config-trusted-review-s2d-r1.sh tests/test-config-trusted-review-s2d.sh tests/test-install-hooks.sh tests/test-install-onfailure.sh tests/test-kit-stamp-trusted.sh | xargs -P 4 -n 1 bash`
- about 4 and 2 minutes with nothing beside them, without the new tests.
- goal: an agent's edit of the repo's hook asks the user first, and a run refuses it
- requirements: R15, R16, R20
- size: S
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-hook-edit-guard-0-10-0.sh` (new)
  - implementer: `lib/kit-hookfile.sh` (new), `hooks/kit-guard-tests.sh`
- risk: medium. The guard protects every locked test, so a new early exit could open one. +1 review.
- red before the change, on both mocks:
  - asked: `.githooks/pre-commit`, the default `.git/hooks/pre-commit`, another file and a new file in the active directory, a team's `.husky/`, a hooks path outside the repo, the hook through a link and through `..`; from the repo, a subdirectory, a linked worktree (its own `.githooks` and the main checkout's hooks) and a directory outside.
  - refused: each of these in a run, also when the file is pinned; a locked test inside the hooks directory, as on main; an unreadable hooks directory, with the setting named.
  - `.agent/allow-test-edits` there: still asked. A file that is both vendored and a hook: asked once.
  - passes as on main: a source file under `src/hooks/`, a hook git doesn't use, a file in no repo, a checkout without the kit.
- traps: items 1 and 2. `git rev-parse` reads `GIT_DIR` and `GIT_WORK_TREE` from the environment. The library answers 0, 1 or 2, so every caller tests for 2 by name, and any other status is "can't tell".

### T4: The shell rule for the hook file
- verify: `printf '%s\n' tests/test-hook-write-guard-0-10-0.sh tests/test-commit-guard-0-10-0.sh tests/test-commit-guard-prop-0-10-0.sh tests/test-hook-edit-guard-0-10-0.sh tests/test-headsup-guard-0-10-0.sh tests/test-kit-fail-closed.sh tests/test-kit-guard-bash-0-6-2.sh tests/test-kit-guard-bash.sh tests/test-kit-guard-env-heredoc.sh tests/test-kit-guard-forms.sh tests/test-kit-guard-r2-0-6-2.sh tests/test-kit-guard-r3-0-6-2.sh tests/test-kit-guard-r4-0-6-2.sh tests/test-kit-guard-review-0-6-2.sh tests/test-kit-guard-round2.sh tests/test-kit-guard-round3.sh tests/test-kit-guard-round4.sh tests/test-kit-guard-round5.sh tests/test-kit-guard-round6.sh tests/test-kit-guard-round7.sh tests/test-kit-guard-round8.sh tests/test-kit-guard-tests-pinned.sh tests/test-kit-guard-tighten.sh tests/test-kit-health-precommit.sh tests/test-kit-hooks-health.sh tests/test-kit-info-stamp-dir.sh tests/test-slots-adapter-layers.sh tests/test-verify-kit-review-s3.sh tests/test-clean.sh | xargs -P 4 -n 1 bash`
- second list, which must pass too: `printf '%s\n' tests/test-config-trusted-d12-0-6-2.sh tests/test-config-trusted-d12-r7-0-6-2.sh tests/test-config-trusted-d6-0-6-2.sh tests/test-config-trusted-hooks-scope.sh tests/test-config-trusted-hooks.sh tests/test-config-trusted-review-0-6-2.sh tests/test-config-trusted-review-r1.sh tests/test-config-trusted-review-r2.sh tests/test-config-trusted-review-s2.sh tests/test-config-trusted-review-s2b-r1.sh tests/test-config-trusted-review-s2b.sh tests/test-config-trusted-review-s2c-r1.sh tests/test-config-trusted-review-s2c.sh tests/test-config-trusted-review-s2d-r1.sh tests/test-config-trusted-review-s2d.sh tests/test-install-hooks.sh tests/test-install-onfailure.sh tests/test-install-review-s4c.sh tests/test-install-settings.sh tests/test-install.sh tests/test-kit-stamp-trusted.sh tests/test-stamp-trust-review-s2.sh tests/test-stamp-trust-review-s2b.sh tests/test-stamp-trust-review-s2c.sh tests/test-stamp-trust-review-s2d-r1.sh tests/test-stamp-trust-review-s2d-r2.sh tests/test-stamp-trust-review-s2d.sh | xargs -P 4 -n 1 bash`
- about 3 and 4 minutes with nothing beside them, without the new tests.
- goal: outside a run, a shell command that writes, moves or deletes the hook file is refused, for R17's list and nothing more
- requirements: R17, R18, R19
- size: M
- milestones: M2, M3
- deps: T2, T3
- owns:
  - test-writer: `tests/test-hook-write-guard-0-10-0.sh` (new)
  - implementer: `lib/kit-words.sh`, `hooks/kit-guard-bash.sh`
- risk: high, for T2's reason, and because spellings have no end (D-2). +1 review.
- red before the change, on both mocks, each refused form beside a passing twin:
  - each command of R17's list, its options before and after the path, one file and several, and the hook's directory itself.
  - R19's path forms, `rm h/pre-commit` through a linked directory and `rm pre-commit` from inside it among them; R11's wrappers.
  - R18's twins; `cp <hook> /tmp/x`; `sed -n` on the hook; `2>&1` and `>/dev/null` beside a hook that is only read; `rm src/hooks/useX.ts`; a heredoc body and a message that hold `rm .githooks/pre-commit`.
  - the hooks directory unreadable: refused when the path holds `hooks`, and `rm build/x` passes.
  - cost: `rm` with 5,000 names, and a command with 1,000 redirections, each under 30 s. T2's tests stay green.
- traps: item 3. R17's list is the whole promise: another way to write the file is a known limit, never a fix in the night.

### T5: The user's texts are held to R1, R2 and R22
- verify: `printf '%s\n' tests/test-change-texts-0-10-0.sh tests/test-brief-text-planner-0-10-0.sh tests/test-modes-text-planner-0-10-0.sh tests/test-ideas-skills-0-10-0.sh tests/test-pipeline.sh tests/test-pipeline-isolation.sh tests/test-pipeline-skills.sh tests/test-kit-info-render-stack.sh tests/test-context-size-0-10-0.sh tests/test-agent-eval-size-0-10-0.sh tests/test-clean.sh | xargs -P 2 -n 1 bash`
- goal: a later edit that drops the marker, a section or a rule turns a test red
- requirements: R1, R2, R3, R22
- size: S
- milestones: M2, M3
- deps: none (the user's patch is on the branch)
- owns:
  - test-writer: `tests/test-change-texts-0-10-0.sh` (new)
- risk: low. One new test and no code.
- must hold on both mocks' renders: the marker line, both section names, the first task that only writes tests and passes on the base branch, and in the planner's text the goal's first word, the dependency of every other task and the pinned row.
- it must fail on changed copies, each once: without the marker, either section, the first-task rule, the dependency rule, or the pinned-row rule.
- traps: these checks are green from the start, so the changed copies are what proves the test. Search with line breaks joined, for the terms and not the sentence. If a text breaks a requirement, nobody edits it: park with the line and the requirement.

### T6: Docs, release notes and the stage's review
- verify: `bash tests/run.sh`
- goal: README and AGENTS.md describe the change type and the three guard rules, the release notes hold the limits, and the stage is reviewed
- requirements: R20, R21, R22, R23
- size: S
- milestones: M2, M3
- deps: T1, T2, T3, T4, T5
- owns:
  - docs: `README.md`, `AGENTS.md`, `docs/specs/core-0-10-0-change/release-notes.md` (new)
- risk: low.
- must hold in README.md: one bullet for the change type and its notes, one for the three guard rules, and `kit-words.sh`, `kit-hookfile.sh` and `plan-change.sh` in the layout's `lib/` line. No line that is there goes away.
- must hold in AGENTS.md: under "Kit hooks", what the two new libraries hold and that both guards ask `lib/kit-hookfile.sh`; that a question never stands in for a refusal; and the traps that the night finds. The help ranges stay.
- must hold in `release-notes.md`: it follows `docs/specs/core-0-10-0-ideas/release-notes.md`. Its test files come from `git diff --name-only main HEAD -- tests/`, checked again after every fix round. MIGRATION text for S10: no new key, command, agent or skill;
  commands that a kit's users may have run through an agent and that are now refused, with `-F` and "run it in your own terminal" as the ways out. Known limits: requirements.md's "Out of scope", items 7 and 9 above, and each limit named under "Defaults taken".
- the always-loaded size: `tools/agent-eval.sh size` on the committed head gives 10,728 (R22).
- no test-writer: the sizes, sums and ranges have tests, and R20 and R21 are the lead's `git diff`.
- no edit to CHANGELOG.md, VERSION, MIGRATION.md, the roadmap or the backlog here.
- `tests/run.sh` takes longer than a foreground call may: run it in the background with `TEST_JOBS=4`, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` on the merged head counts as this run.
- then the lead's part, under "How the tasks run".

## Exit criteria

| S9's criterion | proved by |
|---|---|
| 1. every task done, `tests/run.sh` passes with shellcheck run | T1 to T6, the lead's `fast` and `full` |
| 2. a change spec has a first task whose tests pass on the base, and names the tests it changes through the pinned table | T1's notes, T5's texts |
| 3. outside a run, a skipping commit is refused and a mention passes | T2 |
| 4. no locked test, fixture, sum or pinned source changed, except by the user | the lead's `git diff --name-status` |
| 5. release notes, a review with the second opinion, and a review of each guard fix round | T6, the lead |

## Estimate

An estimate, not a commitment: about 6 to 9 hours of the 10. `kit-status estimate` gives 3h 21m to 9h 00m for one Hawthorne night with this plan's sizes, from 274 finished tasks in this repo. Its top is over the
8 hours a night it assumes; the campaign gives 10. The plan has one L, two M and three S. The long verify runs and the guard reviews decide the night, not the coding: S8 took one `fast` and two `full` runs
of about 67 minutes each. D-2 B "probably needs a spare day": T4 is the one to park.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2,M3 | The change check |
| T2 | L | - | M2,M3 | The word reader and the commit rule |
| T3 | S | - | M2,M3 | The hook file and the edit rule |
| T4 | M | T2,T3 | M2,M3 | The shell rule for the hook file |
| T5 | S | - | M2,M3 | The user's texts are held to R1, R2 and R22 |
| T6 | S | T1,T2,T3,T4,T5 | M2,M3 | Docs, release notes and the stage's review |

```mermaid
graph LR
  U["the user's patch"] --> T5["T5 texts"]
  T2["T2 commit rule"] --> T4["T4 shell rule"]
  T3["T3 edit rule"] --> T4
  T1["T1 change check"] --> T6["T6 docs, review"]
  T2 --> T6
  T3 --> T6
  T4 --> T6
  T5 --> T6
```
