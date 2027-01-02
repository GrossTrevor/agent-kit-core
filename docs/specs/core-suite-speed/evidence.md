# core-suite-speed: the measurements (R11, R12)

All runs on 2027-01-01 (Pacific), on the same VM after its restart at 18:04: 8 vCPUs, 12,151 MB in total (`free -m`, the same at the start and end of
every part), swap empty, no out-of-memory kill in any run. Nothing else ran beside them, and each part started with a load under 1.

The times in design.md are from 2026-12-29, when the VM had less memory. They aren't comparable with these, and no gain below is worked out from them.

## The whole suite

One `agent-verify full` with `TEST_JOBS=6 TEST_JOBS_MACHINE=8`. The suite's own step is the number. It includes shellcheck.

| | head | suite | whole run | result | files' seconds added up |
|---|---|---|---|---|---|
| before | 32114a8 | 3,103 s | 3,109 s | `VERIFY full: PASS (7 steps; untested: 17 files)`, 515 of 515 | 17,590 |
| after | | | | not run yet (T3.6) | |

"Before" has everything in the spec except the speed-ups (T3).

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

Each part was timed on top of the ones above it. All three are merged, since the plan drops a part only when no target gains. T3.2's gain is about 5 ms
a command, too small to show on its test file.

**T3.5, measured before it was built.** A throwaway trial waited 0.02 s between tries instead of 0.1 s:

| target | before | trial | change | slowest trial / fastest before |
|---|---|---|---|---|
| 8 parallel `kit-status set … start`, five rounds | 4.50 s | 2.29 s | -49.1% | 2.37 / 4.49 |
| `test-locks.sh` (17 tests) | 10.10 s | 7.61 s | -24.7% | 7.69 / 10.07 |

That is over the plan's 5% line on both targets, so T3.5 gets built. The built version is timed again before its merge.
