# core-suite-speed: design

Follows D-1 A, D-2 A and D-3 A.

## Where the code goes

- `tests/suite.sh`, new, sourced by `tests/run.sh`: the fingerprint, the pass record, the times and the slots. It isn't a locked file, so later fixes need no
  patch from the user.
- The count of passes and failures, the exit code and the check for `MANIFEST` (R6) stay in the locked `tests/run.sh`. An edit to `tests/suite.sh` alone
  then can't turn a failure into a pass, or make this repo's own suite skip.
- `tests/run.sh`, locked: one patch that sources it, runs files through it, prints the seconds and adds the notifier test to `alone`.
- `lib/verify/e2e.sh`: the Docker check, as a function there. `need` in `lib/verify/tools.sh` stays a PATH check for every other tool.
- `tools/release-check.sh`: sets `CORE_TESTS_FORCE=1`.

## The shared directory

- The first of these that is a real directory, owned by the user, writable, and closed to others: `CORE_TESTS_DIR`, `/tmp/claude-<uid>`,
  `${TMPDIR:-/tmp}`. The suite makes `core-tests-<uid>/` in it, mode 700.
- `/tmp` itself is open to all, so there the check applies to `core-tests-<uid>/`.
- Why not only `$TMPDIR`: it is `/tmp/claude-<uid>` inside the sandbox and unset outside, so the two would never share. Seen on 2026-12-29:
  `/dev/shm` is private to each sandboxed command, and `~/.cache` and `~/.local/state` are read-only.
- It holds `pass/<fingerprint>`, `times.tsv`, `turn`, `gate` and `slot-1` to `slot-<n>`.

## The pass record

- The fingerprint is a sha256 over a format number; every file's path, sha256 and executable bit, sorted; and the versions of bash, git, jq and shellcheck.
- It is computed from the files, never taken from `MANIFEST`. Anything that isn't a file or directory means no fingerprint, so no skip and no record.
- The record is written to a temp file in the same directory and renamed. It holds the version, the time and the number of files, and is read as data only.
- An agent that can write the temp directory could write a record by hand. What that buys it is small: core-check still proves the files are the release's, and the
  release passed its own suite in release-check. This is a time saver, not a guard.

| at start | core-check | record | what happens |
|---|---|---|---|
| no `MANIFEST` | not run | ignored | full run, nothing recorded |
| `MANIFEST` | fails | any | full run, exit 1, nothing recorded |
| `MANIFEST` | passes | none or unusable | full run, recorded if R4 holds |
| `MANIFEST` | passes | good | skipped, exit 0 |
| `MANIFEST`, `CORE_TESTS_FORCE=1` | passes | any | full run, recorded if R4 holds |

## The slots

- One file runs under `flock -n -o slot-<i>`, trying each slot, then sleeping briefly. `-o` keeps the lock out of the test's own processes, so a child it leaves
  behind holds nothing, and the kernel frees the lock when `flock` ends.
- `gate` is held shared by every ordinary file and exclusively by an "alone" one. An ordinary file passes through `turn` first, and an "alone" file holds `turn`
  while it waits, so no new file starts ahead of it.
- Whether the command ran is told by its exit code file, not by `flock`'s status, because a test may exit with the same number.
- Tried on 2026-12-29 with 12 ordinary jobs from two suites and one "alone" job on 3 slots: never more than 3 at once, nothing beside the "alone" job, and
  leftover children held no slot.
- A test of `tests/run.sh` runs it on a fixture with its own `CORE_TESTS_DIR`. Without that it would wait for the slot it runs in.
- Suites with different `TEST_JOBS_MACHINE` values share the lower-numbered slots, so the larger value is the limit.
- Both 20-minute limits (R21) are on `gate` and `turn` only. A file that stops waiting still takes a slot, so R14 holds.

## Docker

- `docker version --format '{{.Server.Version}}'` under a 10 s `timeout` asks the server, not only the client.
- `SANDBOX_RUNTIME` is set in Claude Code's sandbox. The message says "likely", because a user outside the `docker` group gets the same error.
- Two locked tests have a Docker stub that logs every call: `tests/test-slot-verify.sh` and `tests/test-verify-modes.sh`. The user's patch adds one line to
  each, so it answers `version` before it logs. No assertion changes.
- Tried on 2026-12-30 in a scratch clone, on the 20 test files that involve both e2e and a compose file or Docker stub, the guard tests left out: without
  the patch those two fail (3 and 21 checks), and with it both pass (326 and 295). The other 18 pass without it.

## The slowest files

Measured on 2026-12-29 at 1033179, 6 files at once on 8 cores with nothing beside them. Every one of the 484 files passed. It took 47m 41s, without
shellcheck. The files add up to 16,746 s, and to 17,877 s of CPU time, so the suite is short of CPU, not waiting.

| slowest | seconds |
|---|---|
| `test-install-pending-0-8-0.sh` | 470 |
| `test-hawthorne-overlay-narrowing.sh` | 256 |
| `test-hawthorne-report-numbers.sh` | 244 |
| `test-plan-pins-review-r1-0-9-0.sh` | 228 |
| `test-hawthorne-approve-review-r1-0-9-0.sh` | 208 |

- The ten slowest are 14% of the total and the fifty slowest 43%. Speeding up a few files alone can't make the suite fast.
- In the six slow files profiled line by line, nearly all the time is in the core's commands that they call, not in the tests' own lines. So the speed-ups
  go in those commands, every test that calls them gains, and no locked test changes.
- Starting programs costs what it should (bash 2.5 ms, jq 3.8 ms, git 2.6 ms). There are just very many of them.

What T3 speeds up, in this order, each kept only if R11 shows a gain:

1. **The adapter load** (`ka_load`, `lib/adapter.sh`): about 14 ms, paid by every core command as it starts, and about half of the 29 ms that a small
   `kit-info` call takes. It parses the whole key table each time.
2. **The installer** (`tools/kit-install.sh`): about 7 s an install, and `test-install-pending-0-8-0.sh` does 59. Much of the profiled time is `kit-info`
   rendering, with an adapter load for each call. Render many files in one process. The `install` tests are 1,851 s in all.
3. **Repeated lookups in `kit-status` and `hawthorne`**: `main_root`, `spec_cat` and `view_json` ask git and jq the same thing again within one command.
   Remember the answer within the process, only where nothing can change it in between.
4. **Lock waits** (`lock_acquire`, `hw_lock`): a busy lock is retried every 0.1 s. Retry sooner, with the same 10 s limit and the same EXIT trap: S7 of
   core-0-10-0 lost that trap to a subshell, and a kill then left the run locked. The profile showed waits here in tests
   that run commands in parallel, where it can't say how much of the wait costs real time. Measure first.

Left alone: `hw__forbidden` (`lib/hawthorne/policy.sh`) was the largest cost in the overlay profile, at about 0.8 ms a pattern pass. It is the guard's own
matching, and R26 keeps guards as they are.

No total is promised: the gain is known only after T3's measurements.

## Failure modes

- A hung test holds one slot until it is killed, as it holds a job today. A hung "alone" file stops the others for 20 minutes at most (R21), then they run beside
  it.
- `/tmp` is memory here (4.6 GB, about half used today). More suites at once would fill it, and the shared limit also bounds that.
- A cleaner that deletes a slot file while it is held lets one extra file run. It never fails a test by itself.

## What must be checked by hand

No formal model: the locks are three `flock` files, and R14 and R20 get property tests with real processes.
