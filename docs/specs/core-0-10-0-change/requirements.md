# core-0-10-0-change: change specs, and the hook guard outside runs

Stage S9 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IA-5.2 (B-33) and B-76. It depends on S4 and S5, both merged.

Open decisions: none. In `decisions.md`, answered by the user on 2026-12-31: D-1 A (the texts, plus notes; refusing on a blocking note is B-402) and D-2 B (the skipping
commit, the hooks path, edits of the hook file, and shell commands that change it).

Defaults taken, for the user to correct at approval:
- A change spec is the usual three files with one marker line and two sections. No new file name, skill, command or adapter key.
- The first task's tests cover only what stays the same. A test of behaviour that the change alters would have to be edited later in the same spec.
- The user approves the list of tests a change may alter with the spec, and again as plan.md's pinned table. In a run, the test guard opens only those files, as
  today. Attended, `.agent/allow-test-edits` stays the only override: opening pinned files outside a run would loosen a guard (B-403).
- The shell rules apply in kit-enabled checkouts, by the directory the command starts in. An `allow-commands` line doesn't exempt them: the user can run such a command in
  their own terminal.
- For shell commands that change the hook file, R17's list is the whole promise. Another way to write a file is a known limit, not a finding to fix in the night.
- The patch also carries B-399 (two wordings in `/ideate` and `/triage`) and B-401 (two locked tests that fail when free disk space crosses 2 GB, which stopped S8's
  preflight twice).

## Context

- `/spec` has a shape for a feature and one for a bug. Neither asks what a change to existing code must keep, or which existing tests it alters
  (`~/kits/INBOX.md`, section 5). The agent finds out when the test guard refuses an edit.
- Most of the parts exist: the planner writes `## Pinned locked edits` (S4), and the test-writer has a rule for behaviour-preserving tasks, whose tests pass before and after.
- The pre-commit hook is the repo's secret scan and its refusal of real env files. In a run, a commit that skips it is refused (`lib/hawthorne/policy.sh`). Outside a run
  nothing refuses it, and under auto mode an agent can also edit the hook without a prompt (B-76).
- The run's rule can't be copied as it is. It also refuses a commit whose message only mentions the flag, when the message comes from a heredoc, which is how Claude Code usually writes one.

The readers are the user, who approves a change, and any agent working in a kit-enabled repo by day.

## Requirements

### The change type (IA-5.2)

R1. The spec skill SHALL say that a change to how existing code works, or a refactor, has the line `**Type:** change` and the sections `## Stays the same` and
`## Tests this changes`, and that its first task only writes tests, which pass on the base branch before any code changes.

R2. The planner's text SHALL say that such a plan's first task is a behaviour-preserving test-writer task, that every other task depends on it, and that each file in
`## Tests this changes` has a row in `## Pinned locked edits`.

R3. The user SHALL make the edits for R1 and R2, with their sums, B-399 and B-401, by applying `docs/proposals/core-0-10-0-change-texts-edit.patch` on the stage branch before the
night. No night task SHALL change an `agents/*.md` or `skills/*/SKILL.md` source, a render sum or a locked test.

R4. WHEN a change spec has a plan, `kit-status --check` and `hawthorne questions` SHALL print a note for each of these (D-1):
- the first task in the Task index depends on another task;
- a task doesn't depend on the first one, directly or through others;
- a file in `## Tests this changes` has no row in `## Pinned locked edits`.

R5. The notes SHALL NOT change either command's exit code. IF the plan or the list can't be read THEN the output SHALL say that the check didn't run, never nothing.

R6. A spec is a change spec when its requirements.md has a line outside fenced code that is `**Type:** change`, in any letter case and with any trailing blanks. For every
other spec, both commands' output SHALL stay as it is on main.

R7. [PROPERTY] For any acyclic plan, R4's second note SHALL name exactly the tasks from which the first task can't be reached.

### A commit that skips the hooks (B-76, D-2)

R8. WHEN an agent's shell command, in a kit-enabled checkout, runs `git commit` with the long skip flag, any abbreviation of it that git accepts, or `-n` alone or in a bundle such as
`-anm`, THE shell guard SHALL refuse it, saying to fix what the hook found or to leave the commit to the user.

R9. The guard SHALL also refuse a command that sets or unsets git's hooks path with `git config`, or gives another one to a single git command by option or environment.
Reading the setting SHALL pass.

R10. A command that only mentions these SHALL pass: in a message given by `-m`, `-F`, a quoted string over several lines or a heredoc, in a path after `--`, in `echo` or `grep`,
or as another program's own flag, such as `kit-info health`'s. A value is not a flag: `-m -n` and `-mn` pass.

R11. R8 and R9 SHALL hold behind `cd <dir> &&`, any earlier command on the line, git's own global options, a wrapper such as `env`, `sudo` or `timeout`, and one level of `bash -c '…'` or `eval`.

R12. [PROPERTY] For any message text, in each of R10's forms, a commit SHALL pass; and the same commit with the flag added outside the message SHALL be refused.

R13. IF a command that names git and one of these can't be read to its end THEN the guard SHALL refuse it and say why. The reading's cost SHALL grow linearly with the command's length.

R14. A run's own refusals SHALL stay as they are: `lib/hawthorne/policy.sh` doesn't change.

### An edit of the hook (B-76, D-2)

R15. WHEN an agent edits a file in the repo's active hooks directory, or the `.githooks/pre-commit` that `kit-enable` writes, THE edit guard SHALL ask the user first. In a
run it SHALL refuse.

R16. `.agent/allow-test-edits` SHALL NOT skip R15's question. IF the active hooks directory can't be read THEN the edit SHALL be refused with the reason.

### A shell command that changes the hook (D-2)

R17. WHEN an agent's shell command, in a kit-enabled checkout, names a hook file of R15 or its directory as what one of these changes, THE shell guard SHALL refuse it:
- a redirection that writes (`>`, `>>`, `>|`, `&>`), or `tee`;
- `rm`, `unlink`, `mv` (either side), `truncate`, `chmod` or `touch`;
- the destination of `cp`, `ln` or `install`;
- `sed -i`, or `dd` with `of=`.

R18. A command that only reads or runs the hook SHALL pass: `cat`, `diff`, `cp` from it, `bash <the hook>`, `git add`, `git diff`, or a mention in quoted text or a heredoc body.

R19. R17 SHALL hold for a path written relative, absolute, through a link, with `.` or `..` in it, or after a plain `cd <dir>` earlier in the command, and behind R11's wrappers. IF the
active hooks directory can't be read THEN a command on R17's list that names a path holding `hooks` SHALL be refused with the reason.

### What must not change

R20. No adapter key, command, agent or skill SHALL be added, and no built-in rule SHALL be removed or narrowed.

R21. EVERY locked test SHALL pass unchanged, apart from the patch's edits. The planner recounts this against every test on HEAD before prep.

R22. The text loaded in every session SHALL NOT grow (`tools/agent-eval.sh size`: 10,728 bytes on main, and the same with the patch).

R23. README.md and AGENTS.md SHALL describe the change type and the three guard rules, with their known limits. The spec SHALL have `release-notes.md`.

## Out of scope
- Opening a pinned file outside a run.
- Writing tests for untested code outside a change spec, and an architecture or hotspot map (INBOX.md, section 5).
- Refusing a plan on a note (B-402, from D-1).
- A skip or a hook change through a script, a git alias, a variable, another program or a second level of quoting: the guard reads command text. Known limits.
- Ways to change the hook file beyond R17's list, such as `python -c`, `patch`, `rsync` or `git checkout <ref> -- <path>`. Known limits.
- Skipping the hooks of `git push`, `merge` and others.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-31 |
| M2 | S9 finished overnight | 2027-01-01 |
| M3 | S9 merged | 2027-01-01 |
