# core-0-10-0-briefs: tasks

Stage S4 of core-0-10-0. Before the night: this spec, its decisions and its plan are committed on main, main is pushed, and the
user's three text commits (R10) are on the stage branch.

Tests come first, each in a new file. New locals in shared libraries get a prefix, and implementers run the whole shellcheck list
of `tests/run.sh`. Every brief says: Write and Edit tools only, never a heredoc; scratch directories come from `mktemp -d`; one plain
commit command. While `agent-verify` runs, agents run one test file at a time.

- [ ] T1: The brief's template and its check (R1 to R7, R15). Files: `templates/agent-brief.md`, `lib/brief.sh`, `bin/kit-info`,
  `tests/test-brief-check-0-10-0.sh`. Size M. Verify: that test passes, with a case for each of the six parts missing, twice, blank and
  left as the template has it, R6's property, and each refusal of R4; and every `tests/test-kit-info*.sh` and
  `tests/test-result-schema-0-8-0.sh` pass.
- [ ] T2: The flag for a task that owns a pinned source (R11 to R14). Files: `lib/plan-pins.sh`, `lib/hawthorne/run.sh`,
  `lib/status/check.sh`, `tests/test-plan-pins-sources-0-10-0.sh`. Size M. Verify: that test passes on both mocks, with a whole-file row, a
  `sum lines:` row that lists the source and one that doesn't, a glob in `owns`, and a failed listing; and every
  `tests/test-plan-pins*.sh`, `tests/test-pinned*.sh` and `tests/test-status-*.sh` pass.
- [ ] T3: The three texts say what the code does (R8, R9, R17). Files: `tests/test-brief-texts-0-10-0.sh`. Size S. Depends on T1. Verify: that
  test passes on both mocks: each rendered skill names both commands before its first agent start, the planner's example table is
  one `pp_table` accepts, and the always-loaded size is at most what it is on main.
- [ ] T4: Docs, release notes and the stage's review. Files: `README.md`, `AGENTS.md`,
  `docs/specs/core-0-10-0-briefs/release-notes.md`. Size S. Depends on T1 to T3. Verify: `tests/run.sh` passes with shellcheck run.
