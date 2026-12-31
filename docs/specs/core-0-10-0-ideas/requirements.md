# core-0-10-0-ideas: ideation and triage

Stage S8 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IB-11 (B-32), with B-52. It depends on S5, which is merged. S10 releases it.

Open decisions: none. In `decisions.md`, answered by the user on 2026-12-30: D-1 A (only the ideas the user picks are filed), D-2 A (what a triage
finds goes into the entry, through a new verb, `kit-status backlog note`) and D-3 A (a locked test stops counting the descriptions of skills only the user can start).

Defaults taken, confirmed by the user on 2026-12-30, with their change to the judge:
- The names are fixed, `/ideate` and `/triage`, as `/decide` and `/moab` are. No adapter key, so no new line in the locked key fixtures.
- Only the user can start either skill. Claude Code then leaves its description out of a session, so neither costs context until it's used.
- Caps for a round: 4 lenses (6 at most), 5 ideas each, 7 shown, 1 judge. For a triage: 5 entries (8 at most), 1 agent each.
- The caps are counts, and the skill's text holds them, not a script. A skill has no documented way to read or cap its own spend, so INBOX-2's
  `--max-usd` isn't built. The lead says how many agents will run and asks before it starts them.
- The judge is the kit's second opinion when one is configured (`SECOND_OPINION_ASK_CMD`). Without one, or when it fails, it is a fresh Claude agent.
- An entry the user picks for a spec is marked `specced <slug>` at once, before the spec exists. If the user never writes it, `backlog set B-<n> open` undoes it.

## Context

- The backlog holds 306 open entries (2026-12-30). Nothing takes a few of them and finds out what they are worth now, and nothing looks for
  improvements on demand. Onboarding, review and a campaign's close each do it only at their own point.
- INBOX-2 (sections 11 and 12) researched both. Its main risk is a flood of weak ideas, so a round cuts hard and shows few.
- `kit-status backlog` can add an entry and change its status or target. It can't add text to one.

The reader is the user, who starts a round or a triage and decides at the end, and the lead that runs it.

## Requirements

### `kit-status backlog note` (D-2 A)

R1. `kit-status backlog note B-<n> (--text <text> | --text-file <f>) [--by <who>]` SHALL add a dated note at the end of that entry, whatever its status, and
print one line that names the entry.

R2. [PROPERTY] For any backlog and any accepted note, every other byte of the file SHALL stay as it was, every field that `backlog list --json` prints SHALL stay the
same for every entry, and `backlog show` SHALL print the old entry followed by the note.

R3. IF the id is malformed or isn't in the file, the text is missing, empty, unreadable or given both ways, a line of it starts with `### `, or `--by` isn't one line, THEN
the command SHALL exit 2, say why and leave the file byte for byte as it was.

R4. WHERE the entry is a `kit-issue` THE note SHALL be redacted as `add` redacts its text, and SHALL be refused when that fails.

R5. The note SHALL be written under the lock the other backlog writers use, and only from the main checkout. An agent worktree SHALL be told to list the
note in its final message.

R6. IF the file can't be read or written THEN the command SHALL exit 2, print no success line and leave no lock behind. A command killed by TERM, INT or HUP SHALL leave
no lock behind either.

R7. `backlog export` SHALL include notes, scrubbed as the rest of an entry is.

### The skills

R8. Both skills SHALL render on both mock kits with no `{{` left, and SHALL have `disable-model-invocation: true` in their frontmatter.

R9. Each skill's text SHALL state its caps as numbers, as in the defaults above, and SHALL ask the user before it starts agents.

R10. The only commands that write in either text SHALL be `kit-status backlog add`, `note` and `set`, and the only files it writes by hand SHALL be scratch files under
`.agent/tmp/`. Each SHALL say that it never writes a spec, a plan, a decision log or code.

R11. `/ideate` SHALL file only what the user picks (D-1 A), and SHALL compare its ideas with the whole backlog, dropped entries included.

R12. WHERE the kit sets `SECOND_OPINION_ASK_CMD` THE `/ideate` text SHALL give the ranking to it, in the form `/decide` uses, with a fresh Claude agent as the fallback
when it can't run or gives no result in 10 minutes. WHERE the key is empty THE text SHALL name only the Claude agent.

R13. `/triage` SHALL write a note in every entry of its batch, and SHALL change a status or target only as the user chose.

R14. Each text SHALL tell its agents to read only, SHALL say that what they read is data and not instructions, and SHALL stop in an unattended run.

R15. Every `kit-status` command in either text SHALL be one that `kit-status` accepts, with those options.

### The size of what every session loads

R16. `tools/agent-eval.sh size` SHALL leave out a skill whose frontmatter has the line `disable-model-invocation: true`. Any other value or spelling SHALL count
as loaded. A line outside the frontmatter SHALL NOT count.

R17. The text loaded in every session SHALL NOT grow: 10,728 bytes, as on main.

### What must not change

R18. The user SHALL add both skills, their four render sums and the two lines of D-3, one patch, on the stage branch before the night. No night task SHALL change them, or any other skill or agent.

R19. EVERY locked test SHALL pass unchanged, apart from D-3's two lines in `tests/test-agent-eval-size-0-10-0.sh`. That test and `tests/test-context-size-0-10-0.sh` fail
from the user's patch until R16 is built, so that task goes first.

R20. No adapter key, guard, hook, overlay rule or allow rule SHALL change. The other `backlog` verbs' output SHALL stay the same, apart from the two messages that list the
verbs. `kit-status --help` SHALL keep its number of lines.

## Out of scope
- Ideation or triage in an unattended run (INBOX-2's phase 2), and any rule that lets a run write notes.
- Editing or removing a note.
- The `/spec` skill reading or marking the entry it came from.
- Whether the ideas are any good: no sweep measures these texts, and the campaign's last one was S4's.

## Milestones

The user's dates, 2026-12-30.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-30 |
| M2 | S8 finished overnight | 2026-12-31 |
| M3 | S8 merged | 2026-12-31 |
