# core-0-10-0-owner: tasks

Stage S3 of core-0-10-0. Before the night: S2 is merged, or the user chose to start S3 without it (S3 depends on nothing); this
spec, its decisions and its plan are committed on main, and main is pushed.

Tests come first, each in a new file. New locals in shared libraries get a prefix, and implementers run the whole shellcheck list
of `tests/run.sh`. Every brief says: Write and Edit tools only, never a heredoc; scratch directories come from `mktemp -d`.

- [ ] T1: The branch that holds a spec (R12, R13, R19). Files: `lib/status/store.sh`, `lib/status/check.sh`,
  `lib/status/decisions.sh`, `lib/status/handoff.sh`, `tests/test-status-stage-branch-0-10-0.sh`. Size M. Verify: that test and every
  `tests/test-status-*.sh` pass, with a stage's spec on its branch only, on both mocks.
- [ ] T2: The owner record, the shared check and the attended claim (R1, R3 to R5, R9 to R11, R16). Files: `lib/owner.sh`,
  `lib/status/write.sh`, `bin/kit-status`, `tests/test-owner-record-0-10-0.sh`, `tests/test-owner-conflict-0-10-0.sh`. Size L.
  Depends on T1. Verify: those tests and every `tests/test-status-*.sh` pass, with R11's property and an unreadable run file and
  a failed `git worktree list` each refused.
- [ ] T3: Hawthorne and Moab claim at init (R2, R4, R6, R9, R19). **+1 review.** Files: `lib/hawthorne/run.sh`, `bin/hawthorne`,
  `tests/test-hawthorne-owner-0-10-0.sh`. Size M. Depends on T2. Verify: that test, every `tests/test-hawthorne-init*.sh`, the
  existing tests of the unmerged-done refusal, and `tests/test-moab.sh` pass.
- [ ] T4: The review path, and a missing review in the report (R14, R15). **+1 review.** Files: `lib/hawthorne/run.sh`,
  `lib/hawthorne/report.sh`, `tests/test-hawthorne-review-missing-0-10-0.sh`. Size S. Depends on T3. Verify: that test and every
  `tests/test-hawthorne-report*.sh` pass.
- [ ] T5: The next step follows the owner (R7, R8, R17). Files: `lib/status/view.jq`, `lib/status/render.jq`, `lib/status/store.sh`,
  `tests/test-status-owner-next-0-10-0.sh`. Size M. Depends on T3. Verify: that test and every `tests/test-status-*.sh` pass, with
  one case for each line of R7 and 0.9.1's output compared for a spec with no record.
- [ ] T6: Docs, release notes and the stage's review. Files: `README.md` (the table of hand-offs between modes), `AGENTS.md`
  (kit-status), `docs/specs/core-0-10-0-owner/release-notes.md`. Size S. Depends on T1 to T5. Verify: `tests/run.sh` passes with
  shellcheck run.
