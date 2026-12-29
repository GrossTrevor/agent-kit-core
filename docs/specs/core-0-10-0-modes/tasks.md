# core-0-10-0-modes: tasks

Stage S5 of core-0-10-0. Before the night: S4 is merged, this spec, its decisions and its plan are committed on main and pushed, and the
user's five text commits (R20) are on the stage branch.

Tests come first, each in a new file. New locals in shared libraries get a prefix. Every brief has S4's six parts, by hand, since the
installed kit can't check them. While `agent-verify` runs, agents run one test file at a time and shellcheck only on the files they
change. The lead runs `agent-verify` with `TEST_JOBS=4`: on this machine, eight shellcheck jobs at once ran out of memory in S4.

- [ ] T1: `kit-status route` for specs (R1 to R8, R24). Files: `lib/status/route.sh`, `bin/kit-status`, `lib/owner.sh` only if the start branch has to
  move there, AGENTS.md's `kit-status` help range, `tests/test-status-route-0-10-0.sh`. Size M. Verify: that test passes on both mocks, with a
  case for each row of design.md's table, R7's and R8's properties, a run file that can't be read and an unknown phase; and every
  `tests/test-status-*.sh`, `tests/test-owner-*.sh` and `tests/test-tools-check.sh` pass.
- [ ] T2: `kit-status route moab` (R2, R3, R9). Files: `lib/status/route.sh`, `tests/test-status-route-moab-0-10-0.sh`. Size S. Depends on T1.
  Verify: that test passes, with a case for each row of the campaign table and one that compares the step with `moab status`; and
  `tests/test-moab.sh` passes.
- [ ] T3: The five texts say what the code does (R10 to R19, R23). Files: `tests/test-modes-text-ship-0-10-0.sh`,
  `tests/test-modes-text-hawthorne-0-10-0.sh`, `tests/test-modes-text-moab-0-10-0.sh`, `tests/test-modes-text-planner-0-10-0.sh`,
  `tests/test-modes-text-verify-0-10-0.sh`. Size S. Depends on T1. Verify: they pass on both mocks: every step `route` can print is
  handled in each front door, the commands named exist, the five journal kinds match `moab journal`'s own list, and the
  always-loaded size is at most main's.
- [ ] T4: Docs, release notes and the stage's review. Files: `README.md`, `AGENTS.md`, `docs/specs/core-0-10-0-modes/release-notes.md`. Size S.
  Depends on T1 to T3. Verify: `tests/run.sh` passes with shellcheck run.
