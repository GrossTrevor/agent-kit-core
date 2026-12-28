# core-0-10-0-briefs: one brief structure for agents

Stage S4 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IB-13 (B-30), with B-202 and B-273. It depends on S1
and S2, both merged. S5, S6 and S9 build on it.

Open decisions: none. In `decisions.md`, answered by the user on 2026-12-27: D-1 A (two commands, no hook), D-2 A (three pinned
texts, six sums, applied by the user) and D-3 A (no interfaces file, effort table or parallel width: B-355 to B-357). In the
campaign's log: D-6 A, the rule that keeps or drops the three texts after the sweep.

Defaults taken, for the user to correct at approval:
- The check reads a brief's structure, not its sense: a wrong but filled-in part passes.
- A part that doesn't apply says so with a reason (`none: <why>`); an empty part is refused.
- A brief is a file under `.agent/tmp/`. It isn't committed, and nothing cleans it up.
- The flag for a pinned source is a note, as the one for a locked test is. It never blocks a run by itself.
- No overlay rule is added, so the locked overlay fixture doesn't move. In a run the new commands run in the sandbox, as
  `kit-info slots` does today.

## Context

- A lead writes each agent's brief by hand. The skills say only that it names the spec's path, and only in kits with untracked
  specs. In S1 to S3 the same lines had to be put in every brief from memory (the campaign's journal: the Write tool only,
  scratch directories from `mktemp -d`, one plain commit command).
- Anthropic's multi-agent write-up names what a brief needs: an objective, an output format, guidance on tools and sources, and
  boundaries (`~/kits/INBOX-2.md`, section 13).
- `hawthorne init` reads plan.md's `## Pinned locked edits` table, but nothing tells the planner to write it (B-202).
- `hawthorne questions` and `kit-status --check` flag a task that owns a locked test the plan doesn't pin. They don't flag a task
  that owns a file whose sum a locked fixture holds, though editing that file turns the fixture's test red (B-273).

The reader is the lead of an `/overstreet` or Hawthorne run, and the user, who reads what the lead was told to do.

## Requirements

### The brief and its check (D-1 A)

R1. `kit-info brief template` SHALL print the brief's structure: six parts, in this order, each a level 2 heading with one line
saying what goes in it: Objective, Read, Owns, Verify, Stop when, Report.

R2. `kit-info brief check <file>` SHALL print nothing and exit 0 when the file has all six parts, each once and each filled in.

R3. IF a part is missing, appears twice, is blank, or still holds the template's own placeholder THEN the check SHALL print one
line for each problem, naming the part, and exit 1.

R4. IF the file can't be read, isn't a regular file, is empty, holds a NUL byte or is over 64 KiB THEN the check SHALL say so on stderr
and exit 2. It SHALL never exit 0 for a file it couldn't read whole.

R5. A heading inside a fenced code block SHALL NOT count as a part, and a part whose only content is a heading or an empty fence SHALL
count as blank.

R6. [PROPERTY] For any brief that passes, removing any one of its six parts, or emptying it, SHALL make the check exit 1 and name
that part.

R7. The two commands SHALL work outside a kit-enabled repo, write nothing, and never print the brief's own text.

### What the leads and the planner are told (D-2 A)

R8. The overstreet and hawthorne skills SHALL tell the lead, before it starts any agent, to write the brief to a file, run the
check until it prints nothing, and give the agent that file's absolute path.

R9. The planner's text SHALL tell it to write a `## Pinned locked edits` table, in the form `pp_table` reads, when a task must
change an existing test, fixture or snapshot, or a file whose sum one of them holds; and to leave the table out otherwise (B-202).

R10. The user SHALL make the edits for R8 and R9, one commit a text, each with its render sums, on the stage branch before the
night. No night task SHALL change an `agents/*.md` or `skills/*/SKILL.md` source, or a render sum.

### A task that owns a pinned source (B-273)

R11. WHEN an unfinished task owns a file whose sum a locked file holds, and the plan has no `## Pinned locked edits` row that pins that
locked file to that task, THE script SHALL say so, naming the task, the source and the locked file, in both `hawthorne questions`
and `kit-status --check`.

R12. A locked file holds a source's sum when it has a line `<64 hex digits>  <name>` whose name is the source's path or ends in
`/<the source's path>`, as the test guard reads a `sum lines:` row. A row whose change starts `sum lines:` pins the source only if
it lists it.

R13. The flag SHALL be a note: the exit codes of `hawthorne questions` and `kit-status --check` stay as on 0.9.1. IF the locked files can't be
listed or read THEN the output SHALL say that the check didn't run, never nothing.

R14. In a workspace, R11 SHALL be checked in the repo that the owned path is in.

### What must not change

R15. No adapter key, skill or agent SHALL be added, and no existing command's output SHALL change, apart from R11's lines and
`kit-info --help`.

R16. EVERY locked test SHALL pass unchanged, apart from the six render sums of R10. The planner recounts this against every test
on HEAD before prep, and names any other locked edit then.

R17. The text loaded in every session SHALL NOT grow (`tools/agent-eval.sh size`): the skills' and agents' descriptions stay as
they are.

R18. No night task SHALL start an eval sweep or change `tools/eval/tasks/` or `tools/eval/grade-lib.sh`.

## Out of scope
- A hook that refuses an agent start without a checked brief (D-1).
- Fixed final-message headings in the workers' own texts (D-2).
- One file of interfaces as built, an effort table, and parallel width (D-3: B-355, B-356, B-357).
- Checking a brief against plan.md, such as its owned files against the task's.

## After the night
The user runs the third sweep by day, on the stage branch, before it merges. D-6 A judges it against `base-0.9.1-c`. A text that fails is
reverted alone.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-27 |
| M2 | S4 finished overnight | 2026-12-28 |
| M3 | S4 swept and merged | 2026-12-28 |
