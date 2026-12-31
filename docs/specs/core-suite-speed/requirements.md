# core-suite-speed: the core's test suite, fast and safe beside other jobs

Open decisions: none.

Already decided (`decisions.md`, by the user, 2026-12-29 and 2026-12-30):
- D-1 A: ships in 0.10.0, built by day on its own branch and merged before S10. A check-in adds it to the campaign's scope.
- D-2 A: `agent-verify e2e` asks Docker before the services start. The user edits one stub in a locked test.
- D-3 A: `tests/test-verify-modes.sh` gets the same stub edit, in the same patch.

Defaults taken, confirmed by the user on 2026-12-30:
- A pass is recorded with the versions of bash, git, jq and shellcheck too. A new version of one runs the suite again.
- A pass record lives in the machine's temp directory, so a reboot costs one full run. Claude Code's sandbox can't write to `~/.cache` or
  `~/.local/state`, so a record there would never be written by an agent's run.
- An "alone" file waits for the other repos' test files too, not only its own suite's.
- The shellcheck slices count against the shared limit and get smaller (B-364: one was killed for memory at about 2 GB).
- `tools/release-check.sh` never skips. It proves a release.
- A speed-up is timed three times on the commands and test files it targets. The whole suite is timed once before and once after, because one
  run takes about 48 minutes and needs the machine to itself.
- An ordinary file also stops waiting after 20 minutes, so a hung "alone" file can't hold up every suite.
- Where there is no `timeout` command, as on a stock Mac, Docker is asked without a time limit.

## Context

- A kit runs the vendored core's `tests/run.sh` in its own checks, so on every `agent-verify fast` and `full`. In web-agent-kit that took 57
  minutes at `TEST_JOBS=4` on 8 cores (the user, 2026-12-29), for files that `core-check.sh` had just shown to be the release's own.
- In this repo `fast` and `full` take 27 to 35 minutes each (AGENTS.md), and took 50 under load (B-336).
- Two suites at once start 16 test files on 8 cores. `tests/test-hawthorne-notifier-hang-0-6-2.sh` then misses its 10 s limit (B-332,
  web-agent-kit B-12).
- `agent-verify e2e` prints "docker works" when Docker is only installed.

The reader is anyone who waits for `agent-verify` in a kit or in this repo, agents included.

## Requirements

### Skipping a suite that already passed (item 1)

R1. WHEN `tests/run.sh` starts in a vendored copy, `core-check.sh` passes, and a full pass of the same contents with the same tools is recorded on this
machine, THE suite SHALL skip the test files and shellcheck, and exit 0.

R2. WHEN it skips THE suite SHALL say so on a line starting `# SKIPPED`, with the version, when the pass was recorded, how many files it covered and
how to force a run. Its totals SHALL count core-check only, never the skipped files.

R3. [PROPERTY] For any change to a vendored copy (a file edited, added, removed or renamed, an executable bit changed, a symlink added), the suite
SHALL NOT skip on a record made before the change.

R4. THE suite SHALL record a pass only when every test file passed, shellcheck ran and passed, core-check passed, and the contents at the end are the
contents at the start.

R5. In a vendored copy THE suite SHALL always run `core-check.sh` first. IF it fails THEN the suite SHALL run in full, record nothing and exit 1, even
with a good record: `core-check.sh` also compares `core.lock`, which the contents don't cover.

R6. WHERE there is no `MANIFEST` beside `VERSION`, as in the core's own repo, THE suite SHALL never skip and never record.

R7. IF the record can't be read, is malformed, isn't a regular file of the user's, or sits in a directory others can write THEN the suite SHALL run.
IF a record can't be written THEN the suite SHALL say so and keep its result.

R8. WHEN `CORE_TESTS_FORCE=1` is set THE suite SHALL run in full. `tools/release-check.sh` SHALL set it.

### Times, and the slowest files (item 2)

R9. THE suite SHALL print each test file's seconds on its result line and a list of the ten slowest at the end, and SHALL write all of them to one
file whose path it prints. Waiting for a slot SHALL NOT count.

R10. WHERE times from an earlier run exist THE suite SHALL start the slowest files first, and files without a time before those. Without them it SHALL
use the order it has today. A times file that can't be read or is malformed counts as none.

R11. Each speed-up SHALL be measured before and after on the same machine, alone, three runs each, on the commands and test files it targets. The whole
suite SHALL be measured once before the first and once after the last. All the numbers go in `evidence.md`.

R12. Every test file that is sped up SHALL report the same number of tests as before, with the same assertions. No limit SHALL be raised, no case dropped,
and no file removed, merged or skipped.

R13. A speed-up in the core's own code SHALL NOT change output, exit codes or what a guard refuses. What it remembers SHALL stay within one process,
never in a file or the environment: the guards load the same code, and a stored copy could be changed under them.

### One limit for the machine (item 3)

R14. [PROPERTY] While any number of suites run on one machine for one user, the test files and shellcheck slices running at once SHALL NOT exceed the machine's
limit: its core count, or `TEST_JOBS_MACHINE`. IF that isn't a whole number from 1 THEN the suite SHALL exit 2, as for `TEST_JOBS`.

R15. `TEST_JOBS` SHALL keep its meaning: how many files one suite runs at once, within the machine's limit.

R16. WHEN a suite is killed or a test leaves a process behind THE slot SHALL be free again once the test file itself has ended, with no clean-up by hand.

R17. WHILE a suite waits more than 30 s for its first slot THE suite SHALL say that it is waiting for another one.

R18. IF there is no `flock`, or the shared directory can't be used, THEN the suite SHALL run with its own limit only, as today, and say so.

### The "alone" group (item 4)

R19. `tests/test-hawthorne-notifier-hang-0-6-2.sh` SHALL run in the "alone" group, its 10 s limit unchanged.

R20. WHILE an "alone" file runs, and until R21 applies, no other test file or slice of any suite on the machine SHALL run. A suite that keeps starting files SHALL NOT keep
an "alone" file waiting for more than the files already running.

R21. IF an "alone" file has waited 20 minutes for the others, or an ordinary file 20 minutes for an "alone" one, THEN it SHALL run anyway, still within
R14's limit, and the suite SHALL say so.

### Docker in `agent-verify e2e` (item 5, D-2 A)

R22. WHEN a repo has a dev compose file THE step "docker works" SHALL pass only if the Docker server answers within 10 s. Where there is no `timeout` command it
SHALL ask without that limit.

R23. IF Docker is on PATH and doesn't answer THEN the step SHALL fail with the first line of Docker's own error. Inside Claude Code's sandbox it SHALL also
name the sandbox as the likely cause and say to run `agent-verify e2e` from the user's own shell.

R24. IF Docker isn't on PATH THEN the step SHALL fail as it does today.

### What must not change

R25. Only the user edits a locked file. This spec's locked edits are `tests/run.sh`, the Docker stub in `tests/test-slot-verify.sh` (D-2 A) and the same
stub in `tests/test-verify-modes.sh` (D-3). Each comes as a patch for the user to apply. T3 needs none.

R26. No guard, hook, adapter key or command changes. T3 does edit `lib/adapter.sh`, `lib/common.sh` and `lib/hawthorne/run.sh`, which the guards and
the run loop use, so its fix round SHALL have its own review before the merge ("+1 review").

## Out of scope

- Running only the tests a change affects in this repo (B-336, IC-4's second half). This spec does its first half, the seconds per file.
- web-agent-kit's `scripts/check.sh`. It hides the output of a check that passes, so R2's line reaches nobody there until it prints lines
  starting `# SKIPPED`. That is a one-line change in that repo, after the sync.
- Limits on work other than the suite, such as other tests or builds.

## Milestones

The user's dates, 2026-12-30. D-1 A needs M2 before S10, planned for 2027-01-04.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned | 2027-01-01 |
| M2 | Merged on main, with the times before and after | 2027-01-03 |
| M3 | Synced into web-agent-kit, where a second `fast` skips the suite | 2027-01-08 |
