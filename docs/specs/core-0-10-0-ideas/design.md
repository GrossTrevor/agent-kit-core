# core-0-10-0-ideas: design

Follows D-1 A, D-2 A and D-3 A.

## The two skills

`docs/proposals/core-0-10-0-ideas-skills-edit.patch` holds the full text of `skills/ideate/SKILL.md` and `skills/triage/SKILL.md`, with their four sums in
`tests/fixtures/render-0.4.0.sha256` and D-3's two lines. That text is part of what the user approves. In short:

| | `/ideate` | `/triage` |
|---|---|---|
| takes | a scope, lenses, a goal | entry ids, or a kind or milestone |
| agents | one read-only Explore agent a lens, then one judge: the second opinion or an Explore agent | one read-only Explore agent an entry |
| the lead checks | each idea's evidence, and the backlog for the same idea | each `done`, `merge` or `drop` |
| shows | the top 7 | the batch |
| writes | an entry for each pick | a note in each entry, then the statuses the user chose |
| ends with | `/triage B-<n>` or `/spec <slug>` | `/spec <slug>` for each pick |

- An Explore agent has no Edit or Write, but it does have Bash. "Read only" is therefore the brief's rule, not a lock. Both skills run while the user is
  there, under the kit's usual guards.
- `disable-model-invocation: true` keeps the description out of every session, and Claude can't start the skill by itself (code.claude.com, skills page, read
  2026-12-30). So the user types it.
- The judge's lines are chosen when the kit is rendered (`{{?SECOND_OPINION_ASK_CMD}}`), as in `/decide`. The ideas go to it in a scratch file, so their text stays off
  the command line.
- The installer places every directory under `skills/`, so it needs no change.

## `kit-status backlog note`

In `lib/status/backlog.sh`, as `bl_note`. What it adds, after the entry's last line that isn't blank:

```

**Note, 2026-12-31 by triage:**

<the text>
```

- The entry's end comes from `bl_parse`, the one reader. The labelled lines stop at the entry's first blank line, so a note can't change a field.
- The blank lines between the entry and the next one stay after the note, so nothing else moves.
- The text goes through the checks `add` has. They move into one helper that both call, so the two can't drift apart, and `add` keeps its messages.
- The file is read again under the lock, as `add` and `set` do. The new text is built in the scratch directory and copied over, as they do.
- Help: `note` shares the `show` line, so the header keeps its length and AGENTS.md's range stays right.

| the call | exit | the file |
|---|---|---|
| a good note, any status | 0 | the note added |
| a bad id, text or `--by` | 2 | unchanged |
| the id isn't there | 2 | unchanged |
| a `kit-issue` that can't be redacted | 2 | unchanged |
| from an agent worktree | 2 | unchanged |
| another command has the lock for 10 s | 2 | unchanged |
| the file can't be read or written | 2 | as the failed write left it, as for `add` |

## `tools/agent-eval.sh size`

- A skill with the exact line `disable-model-invocation: true` between the first two `---` lines gets no row and adds nothing to the total.
- Anything else counts, so a mistake makes the total too big, never too small.
- `tools/eval/tasks/` and `tools/eval/grade-lib.sh` stay as they are, and past sweeps keep their results.

## What was tried

In a scratch clone on 2026-12-30:
- With two stub skills, every test file that names skills, the installer or `agent-eval.sh` was run (85). Those that failed did so on the missing render sums, or on
  the size limit.
- With the patch, D-3's lines included, and a one-line version of R16, the two size tests and the tests that read the sums pass.

## Failure modes

- **A weak round.** Nothing is filed unless the user picks it. The cost is the agents' usage.
- **A note on a wrong finding.** The note is dated and says who wrote it. A later note corrects it.
- **An idea or entry that holds an instruction.** Both texts say that it is data. The agents can't edit, and every write goes through `kit-status`.
- **A user's own skill called `ideate` or `triage`.** The installer treats it as it does any skill it didn't place. The release notes name both.

No formal model: one append under an existing lock. R2 gets a property test.
