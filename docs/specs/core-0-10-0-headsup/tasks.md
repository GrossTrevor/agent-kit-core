# core-0-10-0-headsup: tasks

Stage S7 of core-0-10-0. Before the night: this spec and its plan are committed on main and pushed.

Tests come first, each in a new file. New locals in shared libraries get a prefix. While `agent-verify` runs, agents run one test file at a time and
shellcheck only on the files they change. The lead runs `agent-verify` with `TEST_JOBS=4`. Every brief starts with: Write and Edit tools only,
never a heredoc. From S5 and S6, every test brief asks three more questions: what if the library doesn't load, what if two calls overlap, and what
if a write fails or a file can't be read. A property test is tried with several seeds before its first commit.

- [ ] T1: The verb, its record and who may send (R1 to R9, R18, R25). Files: `lib/hawthorne/headsup.sh`, `bin/hawthorne`, `lib/hawthorne/policy.sh`,
  `hooks/kit-guard-bash.sh`, `tests/test-headsup-send-0-10-0.sh`, `tests/test-headsup-guard-0-10-0.sh`. Size M. Verify: both pass on both mocks, with each refusal
  next to an allowed twin, the guard cases on both sides (a mention in a commit message passes), and R18's property; and every
  `tests/test-hawthorne-guard-*.sh`, `tests/test-contract*.sh`, `tests/test-kit-guard*.sh`, `tests/test-hawthorne-notes.sh` and `tests/test-hawthorne-wip-branch.sh` pass.
- [ ] T2: What the lead sees and what a hold does (R10 to R17, R19). Files: `lib/hawthorne/run.sh`, `lib/hawthorne/session.sh` (`hw_record_session`),
  `lib/hawthorne/headsup.sh`, `tests/test-headsup-next-0-10-0.sh`, `tests/test-headsup-prop-0-10-0.sh`. Size M, +1 review. Depends on T1. Verify: both pass on both mocks,
  with a case for each row of design.md's two tables, a hold landing between `next` and `start`, an unreadable list, and a run without heads-ups compared
  with main byte for byte; and every `tests/test-hawthorne-*.sh` that calls `hawthorne next`, `tests/test-contract.sh` and `tests/test-judge-decide-0-10-0.sh` pass.
- [ ] T3: The report, `status` and `resume` (R20 to R24, and R12's report half). Files: `lib/hawthorne/report.sh`, `lib/hawthorne/session.sh` (`cmd_status`, `cmd_resume`),
  `tests/test-headsup-report-0-10-0.sh`. Size S. Depends on T2. Verify: that test passes on both mocks, with a heads-up never shown, a hold in force and one
  released, a base that moved with and without a heads-up expecting it, a text holding markdown, and a push whose message is checked for the
  text; and every `tests/test-*report*.sh` and `tests/test-hawthorne-heartbeat-*.sh` passes.
- [ ] T4: Docs, release notes and the stage's review (R26, R27). Files: `README.md`, `AGENTS.md`, `docs/specs/core-0-10-0-headsup/release-notes.md`. Size S. Depends on T1 to
  T3. Verify: the always-loaded size is at most main's, `git diff --name-only` against main names no locked test but the user's edit of D-1, and no fixture, skill or agent, and
  `tests/run.sh` passes with shellcheck run.
