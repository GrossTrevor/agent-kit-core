# core-suite-speed: release notes

A vendored suite that already passed is skipped, several suites share one machine, and the core's own commands are faster. Built from
requirements.md (R1-R26), design.md, plan.md's "Defaults taken", D-1 A, D-2 A, D-3 A, evidence.md and the code on the branch. The release's own
CHANGELOG.md, VERSION and MIGRATION.md text is S10's.

The skip was seen once on a real synced kit, the scratch kit that release-check builds: 3,198 s for the full run, then 3 s (evidence.md).

## CHANGELOG lines

**New: a vendored core that already passed its tests isn't tested again (R1 to R8)**
- In a kit's `core/`, `tests/run.sh` records a full pass: every test, core-check and shellcheck. The next run on the same files, with the same tools,
  runs core-check only and prints a line starting `# SKIPPED`, with the version, when the pass was and how many files it covered.
- Any change to the copy runs everything again: a file edited, added, removed or renamed, an executable bit, a link. A failed full run drops the record.
- `CORE_TESTS_FORCE=1` runs everything, and `tools/release-check.sh` always sets it. In the core's own repo nothing is ever skipped.

**New: the suites of one user share the machine (R14 to R21)**
- However many suites run at once, no more test files and shellcheck slices run together than the machine has cores, or `TEST_JOBS_MACHINE`.
  `TEST_JOBS` still says how many one suite runs at once.
- The files that measure the machine itself run with nothing beside them, from any suite. A wait over 30 s is said, and after 20 minutes a file runs anyway.
- Without `flock`, or without a usable shared directory, a suite has only its own limit and says so.

**New: seconds per test file (R9, R10)**
- Each result line ends with the file's seconds, the ten slowest are listed at the end, and the next run starts the slowest first.

**Changed: `agent-verify e2e` asks the Docker server before it starts services (R22 to R24, D-2)**
- "docker works" passes only when the server answers within 10 s. It used to check only that the command was there. A failure shows Docker's own error, and
  inside Claude Code's sandbox it says to run `agent-verify e2e` from your own shell.

**Faster (R11 to R13; times in evidence.md)**
- The core's whole suite took 2,868 s alone on 8 cores, from 3,103 s (-7.6%), with nine more test files in it.
- An install takes about 36% less time, `kit-status <slug> --line` 36% less, `kit-status --check` 12% less and a small `kit-info` call 12% less.
- A command that finds the status or run lock busy tries again after 0.02 s at first, not 0.1 s. It still gives up after 10 s.

**Fixed: a list of scripts that is cut short is never a pass**
- `tests/run.sh` said `ok - shellcheck` when it couldn't list some of the scripts. It now fails.

## MIGRATION text

- **Changed default:** in a kit, `core/tests/run.sh` skips files that already passed in full. A check that wants every run sets `CORE_TESTS_FORCE=1`.
- No new adapter key. Three new environment variables, all optional: `CORE_TESTS_FORCE`, `CORE_TESTS_DIR` and `TEST_JOBS_MACHINE`.
- Records, times and locks are in `core-tests-<uid>/`, in the first usable one of `CORE_TESTS_DIR`, `/tmp/claude-<uid>` and `${TMPDIR:-/tmp}`. Deleting it is
  safe while no suite runs: the next suite just runs in full.
- A kit's own check that hides the output of a passing command also hides the `# SKIPPED` line.
- `agent-verify e2e` now fails early where Docker is installed but its server doesn't answer.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-docker-answers-0-10-0.sh`, `tests/test-install-batch-fails-0-10-0.sh`, `tests/test-speed-empty-name-0-10-0.sh`,
  `tests/test-speed-lookup-faults-0-10-0.sh`, `tests/test-speed-same-adapter-0-10-0.sh`, `tests/test-speed-same-install-0-10-0.sh`,
  `tests/test-speed-same-locks-0-10-0.sh`, `tests/test-speed-same-lookups-0-10-0.sh`, `tests/test-suite-force-0-10-0.sh`,
  `tests/test-suite-order-0-10-0.sh`, `tests/test-suite-record-0-10-0.sh`, `tests/test-suite-record-faults-0-10-0.sh`,
  `tests/test-suite-review-a-0-10-0.sh`, `tests/test-suite-review-a2-0-10-0.sh`, `tests/test-suite-run-0-10-0.sh`,
  `tests/test-suite-run-faults-0-10-0.sh`, `tests/test-suite-script-list-0-10-0.sh`, `tests/test-suite-slots-0-10-0.sh`,
  `tests/test-suite-slots-faults-0-10-0.sh` and `tests/test-suite-speed-review-b-0-10-0.sh`.
- New, not a test: `tests/suite.sh`, the part of the runner that isn't locked.
- The user's locked edits (D-2, D-3): `tests/run.sh` in two patches, and one Docker stub line each in `tests/test-slot-verify.sh` and
  `tests/test-verify-modes.sh`.
- One more locked edit by the user, outside the spec: `tests/test-headsup-send-0-10-0.sh` failed wherever its scratch path was over 28 characters, as
  release-check's always is. Its text now names a file as `~/canary`. The checks are the same.

No mock changed.

## Known limits

- A suite from before 0.10.0 takes no slots, so the shared limit holds only between suites of 0.10.0 or later. Other work (one test file run by path, builds,
  the other steps of `agent-verify`) takes none either (B-434).
- Two suites share nothing when `/tmp/claude-<uid>` is missing and their `TMPDIR`s differ. release-check joins the others, except when
  `/tmp/claude-<uid>` is there but can't be used (B-437).
- A free slot goes to whoever asks next, not to who waited longest (B-424), and after a 20-minute wait later files can run beside healthy ones (B-433).
- A record made by hand is believed. Only the user can write in its directory.
- `tests/run.sh` fails, without naming the cause, when `lib/`, a folder in it or a mock's folder is a link, when it can't read a folder, or when a script's name
  isn't valid UTF-8 (B-438).
- A signal at the wrong moment can leave hawthorne's lock behind, or remove the next holder's (B-436). By reading, not reproduced, and not new.
- Not tried on macOS: bash 3.2 and BSD tools were only considered by reading.
- web-agent-kit's `scripts/check.sh` hides the `# SKIPPED` line until it prints such lines, a one-line change in that repo after the sync.
