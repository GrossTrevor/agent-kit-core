# core-0-10-0-ideas: release notes

Look for improvements on demand, and find out what backlog entries are worth now (IB-11, B-52). Built from
requirements.md (R1-R20), design.md, plan.md's "Defaults taken", D-1 A, D-2 A, D-3 A and the code on the stage branch.
The release's own CHANGELOG.md, VERSION and MIGRATION.md text is S10's.

No round, triage or note has run for real. The tests check what the two skills say, not whether a lead follows it.

## CHANGELOG lines

**New: `/ideate` and `/triage`, which only you can start (R8 to R15)**
- `/ideate` runs one capped round of ideas for improving the repo, ranks them, shows 7 at most and files only the ones
  you pick. It compares them with the whole backlog, dropped entries included.
- `/triage` researches a few open backlog entries, 5 unless you ask for more and 8 at most, writes a note in each and
  changes a status or target only as you choose.
- Both ask you before they start agents, tell those agents to read only, and stop in an unattended run.
- With `SECOND_OPINION_ASK_CMD` set, `/ideate` gives the ranking to it, with a Claude agent as the fallback.

**New: `kit-status backlog note` adds a dated note to an entry (R1 to R5, R7)**
- `kit-status backlog note B-<n> --text '<text>'`, or `--text-file <f>`, with an optional `--by <who>`, adds the note at
  the end of the entry, whatever its status. No field changes, and no other byte of the file, apart from a newline added
  when the file ends without one.
- A note on a `kit-issue` is redacted as the entry's text was, and `backlog export` includes notes, scrubbed.
- It writes only from the main checkout. A refusal says why and changes nothing.

**Fixed: a killed `kit-status` no longer leaves its lock behind (R6)**
- A command that writes lets go of its lock when TERM, INT or HUP kills it.

**Changed: `tools/agent-eval.sh size` leaves out a skill only you can start (R16, R17)**
- A skill whose frontmatter has the line `disable-model-invocation: true` gets no row and adds nothing to the total.
  Claude Code leaves its description out of a session.

## MIGRATION text

- No new adapter key and no changed default.
- Two new skills with the fixed names `ideate` and `triage`. A skill of your own may share one of those names, so check
  before you move to the release.
- One new `backlog` verb, `note`. The two messages that list the `backlog` verbs now name it, and `kit-status --help`
  keeps its number of lines.
- `kit-status` lets go of its lock when it is killed by TERM, INT or HUP.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-agent-eval-hidden-0-10-0.sh`, `tests/test-backlog-note-0-10-0.sh`,
  `tests/test-backlog-note-prop-0-10-0.sh`, `tests/test-backlog-note-review1-0-10-0.sh` and
  `tests/test-ideas-skills-0-10-0.sh`.
- The user's locked edits (commit `a1209ac`, D-3): `tests/test-agent-eval-size-0-10-0.sh`, which now skips a skill only
  the user can start, and `tests/fixtures/render-0.4.0.sha256`, with the sums of the two new skills.

No mock changed.

## Known limits

- Notes, rounds and triages have never run for real. The tests check the skills' texts, not whether a lead follows them.
  The installed 0.9.1 `kit-status` has no `note`.
- `/ideate` puts an idea's title on the command line, and `add` can't read a title from a file (B-394).
- A kill in the middle of the copy, or a write that fails part way (such as on a full disk), can leave part of
  backlog.md, as for `add` and `set` (B-396).
- `backlog add` still accepts a text with a NUL byte, as on 0.9.1 (B-395).
- "Read only" is the brief's rule for an Explore agent, which has Bash. It is not a lock.
- The caps are text in the skills, and no script holds them.
- `/triage`'s drop step says to write the reason "to a file" without naming `.agent/tmp/`, though the text is meant to
  write scratch files nowhere else (R10, B-399).
- `redact_ids` treats a failed read of `IDENTIFIER_PATTERNS` as "no patterns", so a `kit-issue` would be written without
  the kit's own patterns. `add` has this today and `note` inherits it. Found by reading the code, not reproduced (B-400).
- `size` leaves out a skill whose frontmatter has the exact line and also a second line that contradicts it.
