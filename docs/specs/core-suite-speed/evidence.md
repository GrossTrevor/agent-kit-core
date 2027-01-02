# core-suite-speed: the measurements (R11, R12)

All runs on 2027-01-01 (Pacific), on the same VM after its restart at 18:04: 8 vCPUs, 12,151 MB in total (`free -m`, the same at the start and end of
every part), swap empty, no out-of-memory kill in any run. Nothing else ran beside them, and each part started with a load under 1.

The times in design.md are from 2026-12-29, when the VM had less memory. They aren't comparable with these, and no gain below is worked out from them.

## The whole suite

One `agent-verify full` with `TEST_JOBS=6 TEST_JOBS_MACHINE=8`. The suite's own step is the number. It includes shellcheck.

| | head | suite | whole run | result | files' seconds added up |
|---|---|---|---|---|---|
| before | 32114a8 | 3,103 s | 3,109 s | `VERIFY full: PASS (7 steps; untested: 17 files)`, 515 of 515 | 17,590 |
| after | 2b9c14b | 2,868 s | 2,873 s | `VERIFY full: PASS (7 steps; untested: 32 files)`, 524 of 524 | 16,192 |

The suite took 235 s less (-7.6%), with nine more test files. "Before" has everything in the spec except the speed-ups (T3)
and review B's fixes: `run.sh-r1.patch`, three small fixes and two of the nine new test files. So the 235 s is the net of all of these, not the speed-ups alone.

- The 514 files in both runs add up to 17,590 s before and 16,011 s after (-9.0%). The nine new files add 181 s.
- Most of that is in the `install` tests: `test-install-pending-0-8-0.sh` took 471 s before and 313 s after.
- Both runs started without saved times, so both used the default order. What starting the slowest files first gains wasn't measured.
- It is one run each, as R11 asks, so a small part of the difference can be chance.
- A full run on 5bb6776 also passed, 522 of 522. Its 3,149 s don't count: it ran five files at once, beside reviewers and other agents.

## Each speed-up

Two scratch clones, one without and one with the change, run in turn (before, after, before, ...), three runs each. Medians below; the rule for a gain is
that the slowest "after" beats the fastest "before". Every command gave the same output in both clones, and every file the same number of tests.

| part | target | before | after | change | slowest after / fastest before | gain |
|---|---|---|---|---|---|---|
| T3.2 | 200 × `kit-info get KIT_NAME` | 9.00 s | 7.89 s | -12.3% | 7.91 / 8.93 | yes |
| T3.2 | `test-hawthorne-overlay-narrowing.sh` (409 tests) | 207.70 s | 208.28 s | +0.3% | 208.30 / 205.53 | no |
| T3.3 | one install | 6.08 s | 3.89 s | -36.0% | 3.92 / 6.00 | yes |
| T3.3 | `test-install-pending-0-8-0.sh` (316 tests) | 368.36 s | 240.37 s | -34.7% | 242.89 / 359.67 | yes |
| T3.4 | 20 × `kit-status <slug> --line` | 5.09 s | 3.27 s | -35.8% | 3.29 / 5.08 | yes |
| T3.4 | 5 × `kit-status --check` | 5.05 s | 4.46 s | -11.7% | 4.46 / 5.03 | yes |
| T3.4 | `test-hawthorne-report-numbers.sh` (836 tests) | 170.32 s | 143.93 s | -15.5% | 143.96 / 170.25 | yes |
| T3.4 | `test-plan-pins-review-r1-0-9-0.sh` (517 tests) | 176.98 s | 174.79 s | -1.2% | 174.93 / 176.96 | yes, small |
| T3.5 | 8 parallel `kit-status set … start`, five rounds | 4.30 s | 2.14 s | -50.2% | 2.25 / 4.30 | yes |
| T3.5 | `test-locks.sh` (17 tests) | 9.34 s | 6.98 s | -25.3% | 7.02 / 9.30 | yes |

Each part was timed on top of the ones above it. All four are merged, since the plan drops a part only when no target gains. T3.2's gain is about 5 ms
a command, too small to show on its test file.

T3.5 had to show first that lock waits matter (the plan's line is 5% of both targets). A throwaway trial that waited 0.02 s between tries instead of 0.1 s
took the same two targets from 4.50 to 2.29 s and from 10.10 to 7.61 s, so it was built.

## A real skip

On 2027-01-02, in the scratch kit that `tools/release-check.sh` synced from 14d305a (0.9.1 in `VERSION`), its `core/tests/run.sh` ran twice:

| run | time | result |
|---|---|---|
| first | 3,198 s | 525 of 525, core-check and shellcheck included |
| second | 3 s | `# SKIPPED agent-kit-core 0.9.1: these files passed in full at 2027-01-02T08:45:20Z (523 test files).` and core-check |

The first run's time isn't comparable with the tables above: it ran five files at once, for a while beside other tests. The copy still matched its
`MANIFEST` afterwards, so the real test files leave it unchanged.

That release-check itself had failed on one file, `test-headsup-send-0-10-0.sh`, and main has the same fault: with a scratch path over 28 characters, its
text passes the 200 that a heads-up may have. The user fixed the test in 04c3db7. It passes at 41 and 80 characters, 1,572 checks, and still fails when
`hawthorne` runs the text.
