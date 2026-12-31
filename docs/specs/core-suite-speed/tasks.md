# core-suite-speed: tasks

Built by day on its own branch (D-1 A), never while a stage, prep or another test run is going. Tests first in each task, in new files.
The user applies both patch files on the branch before it is merged; until then T2's and T5's new tests are red. The night stages edit some of the same files,
so main is merged into the branch after each stage's merge. The review checks R25: only the user's commits change a locked file.

- [ ] T1: The suite's helpers: fingerprint, pass record, times and slots (R1 to R4, R6 to R10, R14 to R18, R20, R21).
  Files: `tests/suite.sh`, `tests/test-suite-record-0-10-0.sh`, `tests/test-suite-slots-0-10-0.sh`. R3, R14 and R20 get property tests.
  Verify: `tests/test-suite-record-0-10-0.sh && tests/test-suite-slots-0-10-0.sh`
- [ ] T2: The suite uses them, as a patch to the locked `tests/run.sh`, with the notifier test in `alone` (R1, R2, R5, R9, R15, R19). After T1.
  Files: `docs/specs/core-suite-speed/run.sh.patch`, `tests/test-suite-run-0-10-0.sh`. The new test runs a fixture suite, never the real one.
  Verify, once the user has applied the patch: `tests/test-suite-run-0-10-0.sh`, then `agent-verify full`
- [ ] T3: The speed-ups in design.md's list, one commit each, with times before and after (R11 to R13, R26).
  Files: `lib/adapter.sh`, `lib/common.sh`, `lib/status/store.sh`, `lib/hawthorne/run.sh`, `bin/kit-info`, `tools/kit-install.sh`,
  `tests/test-speed-same-0-10-0.sh` (old and new output compared), `docs/specs/core-suite-speed/evidence.md`.
  Verify: `tests/test-speed-same-0-10-0.sh`, then `agent-verify full`. The plan may split this one: it is likely over 200 lines. +1 review (R26).
- [ ] T4: `tools/release-check.sh` always runs the whole suite (R8). After T2.
  Files: `tools/release-check.sh`, `tests/test-suite-force-0-10-0.sh`. Verify: `tests/test-suite-force-0-10-0.sh`
- [ ] T5: "docker works" asks Docker, with one patch to the two locked stubs (R22 to R24, D-2 A, D-3).
  Files: `lib/verify/e2e.sh`, `docs/specs/core-suite-speed/docker-stubs.patch`, `tests/test-docker-answers-0-10-0.sh`.
  Verify, once the user has applied the patch: `tests/test-docker-answers-0-10-0.sh && tests/test-slot-verify.sh && tests/test-verify-modes.sh`
- [ ] T6: Docs: README and AGENTS.md on skipping, `CORE_TESTS_FORCE`, `CORE_TESTS_DIR` and `TEST_JOBS_MACHINE`, and AGENTS.md's run times. `release-notes.md`
  for S10, with the skip under MIGRATION, since it changes a default. After T2 to T5.
  Files: `README.md`, `AGENTS.md`, `docs/specs/core-suite-speed/release-notes.md`. Verify: `tests/test-clean.sh`
