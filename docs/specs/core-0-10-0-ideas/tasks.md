# core-0-10-0-ideas: tasks

Stage S8 of core-0-10-0. Before the night: this spec and its plan are committed on main and pushed, and the user's patch is on the stage branch.

Tests come first, each in a new file. New locals in shared libraries get a prefix. While `agent-verify` runs, agents run one test file at a time and shellcheck
only on the files they change. The lead runs `agent-verify` with `TEST_JOBS=4`. Every task brief starts with: Write and Edit tools only, never a heredoc. Every test
brief asks: what if the file can't be read or is a folder, what if a write fails, what if two calls overlap, and what if the command is killed (TERM, INT and HUP, to the
process and to its group)? A property test is tried with several seeds before its first commit. Scratch files have `0-10-0-s8` in their name.

- [ ] T1: `size` leaves out a skill only the user can start (R16, R17). First, because the two size tests are red until it lands. Files: `tools/agent-eval.sh`,
  `tests/test-agent-eval-hidden-0-10-0.sh`. Size S. Verify: that test passes, with the flag on, off, misspelled, outside the frontmatter and on an agent; and
  `tests/test-context-size-0-10-0.sh` and every `tests/test-agent-eval-*.sh` pass.
- [ ] T2: `kit-status backlog note` (R1 to R7, R20). Files: `lib/status/backlog.sh`, `bin/kit-status`, `tests/test-backlog-note-0-10-0.sh`,
  `tests/test-backlog-note-prop-0-10-0.sh`. Size M. Verify: both pass on both mocks, with a case for each row of design.md's table and R2's property, on the first, a
  middle and the last entry, with and without a newline at the end of the file; and every `tests/test-status-backlog*.sh`, `tests/test-backlog-seed.sh`,
  `tests/test-moab-checkin-backlog.sh`, `tests/test-hawthorne-report-backlog.sh` and every test that reads `kit-status --help` pass.
- [ ] T3: The skills' texts are held to R8 to R15. Files: `tests/test-ideas-skills-0-10-0.sh`. Size S. Depends on T2, whose verb R15 checks. Verify: it passes on both
  mocks' renders, with and without a second opinion configured, and fails on a copy with a cap removed, another writing command added, the flag dropped or an option misspelled.
- [ ] T4: Docs, release notes and the stage's review (R18, R19). Files: `README.md`, `AGENTS.md`, `docs/specs/core-0-10-0-ideas/release-notes.md`. Size S. Depends on T1 to
  T3. Verify: the always-loaded size is at most main's; `git diff --name-only` against main names no locked test, fixture, skill or agent but the
  user's patch; and `tests/run.sh` passes with shellcheck run.
