# core-0-10-0-judge: tasks

Stage S6 of core-0-10-0. Before the night: this spec, its decisions and its plan are committed on main and pushed, and the user's locked
edits (R18) are on the stage branch.

Tests come first, each in a new file. New locals in shared libraries get a prefix. While `agent-verify` runs, agents run one test file at a time and
shellcheck only on the files they change. The lead runs `agent-verify` with `TEST_JOBS=4`. Every brief starts with: Write and Edit tools only,
never a heredoc. The judge in every test is a stub (R21).

- [ ] T1: The key, its health check and the dry run (R1, R3's health half, R16). Files: `lib/adapter.sh`, `bin/kit-info`, `lib/hawthorne/overlay.sh`, `ADAPTER.md`,
  `MIGRATION.md`, `tests/mocks/web/kit/adapter.conf` (one added line, empty), `tests/test-judge-key-0-10-0.sh`. Size S. First, because the two fixtures
  are red until it lands. Verify: that test passes on both mocks, with a case for each placeholder missing, an unknown one, and a `claude`
  command; and every `tests/test-kit-info*.sh`, `tests/test-migration.sh` and `tests/test-hawthorne-second-opinion-0-8-0.sh` pass.
- [ ] T2: Asking and answering (R2 to R14). Files: `lib/hawthorne/judge.sh`, `lib/hawthorne/judge-answer.schema.json`, `lib/hawthorne/run.sh`, `bin/hawthorne`,
  `tests/test-judge-decide-0-10-0.sh`, `tests/test-judge-prop-0-10-0.sh`. Size M, +1 review. Depends on T1. Verify: both pass on both mocks, with a case
  for each row of design.md's state table and each refusal of R9 next to an allowed twin, R12's property, and an answer planted before the ask;
  and `tests/test-hawthorne-decide-floor.sh`, every `tests/test-status-decision-*.sh` and `tests/test-contract.sh` pass.
- [ ] T3: The report (R15). Files: `lib/hawthorne/report.sh`, `tests/test-judge-report-0-10-0.sh`. Size S. Depends on T2. Verify: that test passes, with an
  agreed, a disagreeing and an unanswered decision, a reason holding control characters and markdown, and the key empty giving 0.9.1's report;
  and every `tests/test-*report*.sh` passes.
- [ ] T4: The skill says what the code does, docs, release notes and the stage's review (R17, R20). Files: `tests/test-judge-text-0-10-0.sh`, `README.md`,
  `AGENTS.md`, `docs/specs/core-0-10-0-judge/release-notes.md`. Size S. Depends on T1 to T3. Verify: that test passes on both mocks, the always-loaded
  size is at most main's, and `tests/run.sh` passes with shellcheck run.
