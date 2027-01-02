# core-suite-speed: plan

Day work on `ship/core-suite-speed`, cut from main at `5bfdebf` (S9 is merged). Inputs: requirements.md (R1-R26, M1-M3), design.md, tasks.md (T1-T6),
decisions.md (D-1 A, D-2 A, D-3 A). One package. tasks.md's T1 is split in two and T3 in six; the `tasks.md` column of the Task index maps them back.

Milestones, the user's dates: **M1** planned 2027-01-01, **M2** merged on main with the times 2027-01-03, **M3** synced into web-agent-kit 2027-01-08.

## Open questions

None. D-1 to D-3 are decided, and everything else has a default below.

## Needs attention

1. **The user applies both patches once, in one step (U1), and the rest of T3 waits for it.** See "The user's steps".
2. **The timed runs need the machine alone for about 5 hours in all** (an estimate, under "Estimate"). No agent, test run, stage or prep may run beside one.
3. **`spec_cat`, `view_json` and `main_root` are called inside `$( )`,** so what they remember there is lost when the subshell ends. `lib/status/store.sh:129` already keeps one
   answer in a file for that reason, which R13 forbids for anything new. T3.4 therefore works the answer out once in the calling shell, before the subshells start.
4. **Rendering many files in one process (design.md, speed-up 2) needs a way in, and R26 allows no new command.** T3.3 adds an internal entry, `kit-info _render`, that isn't in `--help`,
   as `kit-status _owner` is. `kit-info render` doesn't change.
5. **tasks.md's one test file for T3 can't work.** A test file is locked after its first commit, and T3 has four parts. Each part gets its own `tests/test-speed-same-<part>-0-10-0.sh`.
6. **T5's own new test is green without the patch.** tasks.md says it is red until then. What goes red when T5 merges is `tests/test-slot-verify.sh` and `tests/test-verify-modes.sh`.
7. **`CORE_TESTS_FORCE=1` from release-check reaches every test file it runs.** The new tests unset it, with `TEST_JOBS`, `TEST_JOBS_MACHINE` and `CORE_TESTS_DIR`, or they pass
   here and fail in release-check.
8. **Author names can't show who changed a locked file (R25):** agents commit under the user's git identity. The check is on content: main's file plus the patch equals the branch's file.

Nothing here needs a production action. Pushes, PRs, merges on main and the web-agent-kit sync are the user's.

## Locked files

| file | change | who, when |
|---|---|---|
| `tests/run.sh` | `docs/specs/core-suite-speed/run.sh.patch`, from T2 | the user, U1 |
| `tests/test-slot-verify.sh` | one stub line, in `docs/specs/core-suite-speed/docker-stubs.patch`, from T5 (D-2 A) | the user, U1 |
| `tests/test-verify-modes.sh` | the same line, in the same patch (D-3 A) | the user, U1 |

- No agent task owns a locked file, so there is no pinned table: a row there would open the file to an agent.
- `tests/fixtures/` and the render sums don't move: no adapter key, agent or skill changes. A task that finds otherwise stops and reports.
- **`tests/suite.sh` isn't locked here.** `PROTECTED_TESTS` in `.kit/verify.env` is `tests/test-*.sh tests/lib.sh tests/run.sh tests/stub-claude.sh`, and it replaces the built-in globs. The built-in
  `tests/*` does match it, so a repo without its own `PROTECTED_TESTS` locks it. Neither list matches anything under `docs/specs/`, so the patch files can be fixed.

## The user's steps

- **U1, after review A and before T3.1.** The lead writes one action script: `git apply --check` both patches, apply them, commit the three files by name with the subject
  `test(core-suite-speed): apply run.sh.patch and docker-stubs.patch`. Until then the branch is red on `tests/test-suite-run-0-10-0.sh`, `tests/test-slot-verify.sh` and
  `tests/test-verify-modes.sh`, so nobody runs `fast` or `full` on it between T5's or T2's merge and U1.
- **U2, only if a later review changes `tests/run.sh`:** a second patch, `run.sh-r1.patch`, applied the same way. Review A comes before U1 to make this unlikely.
- **U3:** the push, the PR and the merge, by 2027-01-03. S10's prep waits for it (campaign core-0-10-0). Later, the sync into web-agent-kit (M3).

## Waves

At most 5 agents at once. "Written" means drafted and tested in a worktree. Merges into the branch are the lead's, one at a time.

| wave | agents, in parallel | the machine |
|---|---|---|
| 1 | T1.1, T4, T5, T3.2 and T3.3 (written only) | shared |
| 2 | T1.2 after T1.1; T3.4 (written only) | shared |
| 3 | T2 after T1.2; T3.5's test (written only) | shared |
| 4 | review A, on T1.1, T1.2, T2, T4, T5 with both patches applied in a scratch clone; its fix round | shared |
| U1 | the user applies the patches | |
| 5 | none: T3.1, the baseline | **alone** |
| 6 | none while timing: T3.2, T3.3, T3.4, T3.5, each timed, then merged or dropped | **alone** for each timing |
| 7 | review B, on all of T3 and the whole branch; its fix round, with its own review (R26, "+1 review") | shared |
| 8 | none: T3.6, the last whole-suite run | **alone** |
| 9 | T6 | shared |

T3's parts share no file with waves 1 to 4, so writing them early costs nothing. None merges before T3.1's run has ended.

## Who measures what (R11)

The lead runs every measurement in the main checkout's session, with no agent in flight and `uptime`'s load under 1 first. The numbers go in `docs/specs/core-suite-speed/evidence.md`.

| measurement | when | command | runs |
|---|---|---|---|
| the whole suite, before | T3.1, after U1 | `TEST_JOBS=6 agent-verify full`; the suite's own step is the number | 1 |
| one speed-up | before its merge | the lead's timing script, on the targets below | 3 before, 3 after |
| the whole suite, after | T3.6, after review B | the same as before | 1 |

- Both whole-suite runs use the patched `tests/run.sh` and the same `TEST_JOBS`, so only the speed-ups differ. They also give the `full` passes that the branch needs, so no run is spent twice.
- If the user can't do U1 in time, the lead runs the baseline in a scratch clone with both patches applied: `TEST_JOBS=6 tests/run.sh`. T3.6 then uses `tests/run.sh` in a clone too.
- **Before** is the branch head and **after** is the implementer's branch on that head, in two scratch clones, run in turn (before, after, before, …) so that a drift hits both.
- A speed-up with no gain isn't merged. "No gain": the slowest "after" isn't faster than the fastest "before" on any target. Its numbers still go in the evidence.
- The timing script goes in `.agent/tmp/`, written with the Write tool. It clears the session's own variables for the installer and gives it a scratch `HOME`.

| part | targets |
|---|---|
| T3.2 | 200 × `kit-info get KIT_NAME`; `tests/test-hawthorne-overlay-narrowing.sh` |
| T3.3 | one install into a scratch `HOME`; `tests/test-install-pending-0-8-0.sh` |
| T3.4 | 20 × `kit-status <slug> --line` and 5 × `kit-status --check` on a fixture; `tests/test-hawthorne-report-numbers.sh`; `tests/test-plan-pins-review-r1-0-9-0.sh` |
| T3.5 | 8 parallel `kit-status set … start`, five rounds; `tests/test-locks.sh` |

R12: for each target file, the evidence also gives its `# tests` count before and after. They must be equal.

## How the tasks run

**From draft to commit.** A test file is locked from its first commit, so it stays a draft until it has passed against the real fix.
1. The test-writer works in its own worktree, from the branch head. It writes the test, proves it red there, and green on a throwaway prototype of its own. It commits nothing and reports the path of its worktree.
   For a test that is green from the start (T3's), red means: each check fails on a copy of the code with one fault put in.
2. The lead copies the draft to `.agent/tmp/core-suite-speed/<task>/` in the main checkout and notes its sha256.
3. The implementer, in a fresh worktree from the branch head, copies the draft in, writes the fix, and runs the draft. It doesn't edit the draft. If the draft is wrong, it stops and says where; a fresh test-writer fixes it.
4. When it is green, the implementer commits the test alone (`test(<id>): …`), then the code (`feat(<id>): …` or `perf(<id>): …`).
5. The lead checks the test's sha256, runs it on the `test` commit (red) and on the head (green), and merges. A fault found after that goes in another new test file.

**In every brief**
- Agents don't run `agent-verify` or the real `tests/run.sh`. The lead runs `full`, in the main checkout.
- No agent edits a locked file, in a scratch clone either: the clone has `.kit/verify.env`, so the guard refuses there too. To make a patch, copy the file to a directory outside any repo and edit the copy.
- A refused command ends that line of work. Report it, never retry it in another form.
- Commits name their files (`git add <files>`), never `-A`. Commit before reporting.
- A new test: mode 100755; the variables of item 7 unset at the top, with `KIT_ADAPTER` and `HAWTHORNE_RUN`; `shellcheck -x -S style` clean from the repo root; no run of twelve digits; `code <name> <want>`
  with each exit check seen failing once; time limits of 30 s for 1 s of work; nothing from this repo's git history, since it also runs in a vendored copy.
- `tests/suite.sh` is sourced by a locked file: every function and variable in it starts with `ts_` or `TS_`, and every local with `_ts_`.
- The verify commands that use `xargs` run in the background. Use `-P 2` while other agents run.
- Report: what ran and its result, what changed, what is unsure, and backlog entries.

**The lead**
- Reviews A and B both get the Codex second opinion, and write to `.agent/review/ship/core-suite-speed.md` in the main checkout.
- R25: on a scratch copy of main's three locked files, apply the patches and compare with the branch's (`cmp`). `git diff --name-only main HEAD -- tests/` lists them and new files, nothing else.
- R26: `git diff --name-only main HEAD -- hooks/ ADAPTER.md lib/hawthorne/policy.sh` is empty, and `KA_KEYS` is unchanged.
- **The real skip, once, before M2 if the day allows:** `KEEP=1 tools/release-check.sh` on the final head, alone, then the kept kit's `core/tests/run.sh` again, which must print `# SKIPPED`. No fixture can show that
  the 500 real files leave a vendored copy as they found it (R4). If there is no time, S10's own day run of release-check does it, and the release notes say so until then.

## Defaults taken (so nobody asks)

**The suite**
- What `tests/suite.sh` offers, so T1.1, T1.2 and T2 can be written apart. It only defines functions, and each answers through variables:

  | function | does |
  |---|---|
  | `ts_dir` | sets `TS_DIR`, the shared directory, or leaves it empty with the reason in `TS_WHY` |
  | `ts_fingerprint <core dir>` | sets `TS_FP`; 1 when there is none |
  | `ts_record_read <fp>` | 0 for a good record, with `TS_REC_VERSION`, `TS_REC_WHEN`, `TS_REC_FILES` |
  | `ts_record_write <fp> <version> <files>` | 1 with `TS_WHY` when it can't |
  | `ts_order <file...>` | sets the array `TS_ORDER`: no time first, then slowest first; without usable times, the order given |
  | `ts_times_write <tsv>` | merges this run's seconds into the times file and sets `TS_TIMES` to its path |
  | `ts_slots_init` | reads `TEST_JOBS_MACHINE` (2 when it is bad) and sets `TS_SHARED` to 0 or 1, with `TS_WHY` |
  | `ts_run <file\|alone> <id> <cmd...>` | runs it in a slot; leaves `<id>.out`, `<id>.rc` and `<id>.sec` in the caller's `$res` |

- The waits of 30 s (R17) and 20 minutes (R21) are plain assignments in `tests/suite.sh`, so the environment can't change them. A test sources the file, then sets short ones.
- With no usable shared directory the seconds go to a file made with `mktemp`, so R9 still has a path to print.
- The waiting line (R17) is `# waiting for another suite's test files`, once a suite, on stdout.
- In a vendored copy, core-check counts as one test in the totals, passed or failed.
- At most 40 files in a shellcheck slice (B-364). Slices take slots like files do and get no line of their own.
- `TEST_JOBS=1` still runs the files one after another. `bash` under 4.3 too.

**Docker**
- The check is `e2e_docker_answers` in `lib/verify/e2e.sh`. It calls `need docker` first, so R24's text stays.
- "First line" is the first line of stderr that isn't blank. When the 10 s run out: `docker didn't answer within 10 s`.

**T3**
- Nothing remembered comes from the environment: a guard that read a variable set by its caller could be fed an adapter. Every such variable is emptied when the library loads.
- A failed git or jq call is never remembered as an answer.
- `bin/kit-info:81`, `lib/status/store.sh:15` and `tools/kit-install.sh:56` load the adapter a second time in the same process. T3.3 and T3.4 drop those calls, each in its own files.
- `lib/moab/campaign.sh:42` has the same 0.1 s retry. It isn't in design.md's list, so it stays and goes in the backlog.
- R11's whole-suite limit is no target: no total is promised (design.md).

**T4 doesn't wait for T2,** unlike tasks.md: its test uses stubs, and the variable does nothing until U1.

**No e2e task.** `kit-info slots e2e` gives Playwright, for pages and HTTP endpoints, and this repo has neither. **No formal model** (design.md): R3, R14 and R20 get property tests.

## Tasks

Each verify command runs from the repo root of the task's worktree.

### T1.1: The fingerprint, the pass record and the times
- verify: `bash tests/test-suite-record-0-10-0.sh && shellcheck -x -S style tests/suite.sh tests/test-suite-record-0-10-0.sh && bash tests/test-clean.sh`
- goal: a vendored copy's full pass can be recorded, found again and refused when anything changed, and test times are kept
- requirements: R1, R3, R4, R6, R7, R9, R10 (the functions; T2 wires them)
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-suite-record-0-10-0.sh` (new)
  - implementer: `tests/suite.sh` (new)
- risk: medium. A wrong "same" skips a suite that should run.
- red before the change:
  - R3 [PROPERTY]: random trees and one random change each (edit, add, remove, rename, executable bit, symlink, a name with a newline): the fingerprint changes or there is none. At least 30 seeds.
  - each tool version changes it, by a stub first on `PATH`; a tool that fails or prints nothing gives no fingerprint.
  - R7: a record that is unreadable, empty, cut off, holds shell code, is a link, a folder or another user's (skipped with a message when it can't be made), or sits in a directory open to others. A full or read-only directory: says so.
  - the directory order of design.md, each candidate missing, a link, not writable, open to others.
  - R10: no times, damaged times, some files unknown, a name that is no longer there.
- traps: list with `find … -print0` and check its end, never a glob. A number from a record or the times file is checked for digits before any arithmetic. Two suites write the times at once: temp file and rename.

### T1.2: The slots and the "alone" group
- verify: `bash tests/test-suite-slots-0-10-0.sh && bash tests/test-suite-record-0-10-0.sh && shellcheck -x -S style tests/suite.sh tests/test-suite-slots-0-10-0.sh && bash tests/test-clean.sh`
- goal: any number of suites share the machine's limit, and an "alone" file really runs alone
- requirements: R14, R15, R16, R17, R18, R20, R21
- size: M
- milestones: M2, M3
- deps: T1.1
- owns:
  - test-writer: `tests/test-suite-slots-0-10-0.sh` (new)
  - implementer: `tests/suite.sh`
- risk: medium. A lock that is never let go stops every suite on the machine.
- red before the change, every case with its own `CORE_TESTS_DIR`:
  - R14 and R20 [PROPERTY]: 2 to 4 suites with random jobs on 1 to 4 slots. Each job notes its start and end; the test counts the overlaps itself.
  - R16: the suite killed with KILL while a file runs; a test that leaves a child behind. The slot is free once the file ends.
  - R20: a suite that keeps starting files beside a waiting "alone" one. R21 in both directions with short waits: it runs, says so, and R14 still holds.
  - R17 on and off. R18: `flock` hidden, and an unusable directory. `TEST_JOBS_MACHINE` of `0`, `-1`, `x`, `08`, and empty.
  - a test that exits 1, as `flock -n` does for a busy slot: its exit code is the one reported, and it ran once.
- traps: the seconds are taken inside the slot, so waiting doesn't count. `flock -o` closes its own descriptor only: the gate's must not reach the test either. Overlaps are judged by order, not by tight times.

### T2: The suite uses them
- verify: `d=$(mktemp -d) && git clone -q . "$d/c" && git -C "$d/c" apply "$PWD/docs/specs/core-suite-speed/run.sh.patch" && bash "$d/c/tests/test-suite-run-0-10-0.sh" && (cd "$d/c" && shellcheck -x -S style tests/run.sh tests/suite.sh tests/test-suite-run-0-10-0.sh)` (commit first: a clone holds only commits)
- after U1, the lead: `bash tests/test-suite-run-0-10-0.sh`, then `full` in T3.1
- goal: `tests/run.sh` skips a recorded pass in a vendored copy, prints seconds, and runs the notifier test alone
- requirements: R1, R2, R4, R5, R6, R8, R9, R10, R14, R15, R17, R18, R19, R20, R21
- size: M
- milestones: M2, M3
- deps: T1.2
- owns:
  - test-writer: `tests/test-suite-run-0-10-0.sh` (new)
  - implementer: `docs/specs/core-suite-speed/run.sh.patch` (new)
- risk: high. This file decides whether the core is tested at all. In review A.
- red before the patch, on a fixture: a scratch core with the real `tests/run.sh`, `tests/suite.sh` and `tools/core-check.sh`, three small tests, a `VERSION` and a `MANIFEST`:
  - each row of design.md's table, and R8. The second run prints one `# SKIPPED` line with all four facts, its totals count core-check only, and it exits 0.
  - no record after: a failing test, a failing shellcheck, no shellcheck, a `core.lock` with another version, a file changed while the suite ran.
  - `tests/suite.sh` missing or broken: the suite exits non-zero and never says passed. A `tests/suite.sh` whose functions all answer 0 can't turn a failure into a pass, nor skip without a `MANIFEST`.
  - the seconds on each line, the ten slowest, the path of the file with all of them, the slowest-first order.
  - R19: the notifier test is in `alone` and its 10 s limit is unchanged in its file.
- traps: the patch comes from `diff -u` with `a/tests/run.sh` and `b/tests/run.sh` as names, and `git apply --check` passes on main's file. The pass count, the exit code and the `MANIFEST` check stay in `tests/run.sh` (design.md).

### T4: release-check always runs the whole suite
- verify: `bash tests/test-suite-force-0-10-0.sh && bash tests/test-release-check-scratch-0-9-1.sh && bash tests/test-install-review-s4c-round2.sh && bash tests/test-install-review-s4c-round3.sh && shellcheck -x -S style tools/release-check.sh tests/test-suite-force-0-10-0.sh && bash tests/test-clean.sh`
- goal: a release is never proved by a skipped suite
- requirements: R8
- size: S
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-suite-force-0-10-0.sh` (new)
  - implementer: `tools/release-check.sh`
- risk: low.
- red before the change: in a scratch repo that holds the script, a stub `tools/make-release.sh` and a stub `tools/sync-core.sh` that notes its environment and exits 1, `CORE_TESTS_FORCE` is `1` there, whatever the caller set it to.
- traps: three locked tests read this script's text, so its `S=$(mktemp …)` line and hook loops stay as they are.

### T5: "docker works" asks Docker
- verify: `bash tests/test-docker-answers-0-10-0.sh && d=$(mktemp -d) && git clone -q . "$d/c" && git -C "$d/c" apply "$PWD/docs/specs/core-suite-speed/docker-stubs.patch" && bash "$d/c/tests/test-slot-verify.sh" && bash "$d/c/tests/test-verify-modes.sh" && bash tests/test-clean.sh` (commit first)
- after U1, the lead: `bash tests/test-docker-answers-0-10-0.sh && bash tests/test-slot-verify.sh && bash tests/test-verify-modes.sh`
- goal: the step passes only when the Docker server answers, and says why when it doesn't
- requirements: R22, R23, R24
- size: S
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-docker-answers-0-10-0.sh` (new)
  - implementer: `lib/verify/e2e.sh`, `docs/specs/core-suite-speed/docker-stubs.patch` (new)
- risk: low.
- red before the change, with Docker stubs: the server answers; client only, with an error on stderr; an empty answer with exit 0; a stub that hangs for 60 s (the step ends well before); no `timeout` on `PATH`; no `docker`; `SANDBOX_RUNTIME` set and unset; no compose file, so Docker isn't called.
- traps: the stub line answers `version` before the stub logs, and no assertion changes. 326 and 295 checks must pass, as in design.md.

### T3.1: The baseline (the lead)
- verify: `TEST_JOBS=6 agent-verify full`
- goal: the whole suite's time and every file's seconds, before any speed-up
- requirements: R9, R11
- size: S
- milestones: M2
- deps: T2, T4, T5
- owns:
  - lead: `docs/specs/core-suite-speed/evidence.md` (new)
- needs U1. Alone. No test-writer. It is also the first `full` of the patched suite: a red file is fixed before T3.2 is timed, and the baseline is run again.

### T3.2: The adapter load
- verify: `bash tests/test-speed-same-adapter-0-10-0.sh && grep -lE 'KA_KEYS|KA_KIND|KA_DEFAULT|KA_ORDER|KA_DOC|ka_load' tests/test-*.sh | xargs -P 2 -n 1 bash && printf '%s\n' tests/test-contract.sh tests/test-kit-info.sh tests/test-kit-guard-bash.sh tests/test-kit-guard-tests.sh tests/test-kit-fail-closed.sh tests/test-clean.sh | xargs -P 2 -n 1 bash`
- goal: every core command starts sooner, with the same adapter
- requirements: R11, R12, R13, R26
- size: M
- milestones: M2
- deps: T3.1 (to merge; it is written in wave 1)
- owns:
  - test-writer: `tests/test-speed-same-adapter-0-10-0.sh` (new)
  - implementer: `lib/adapter.sh`
- risk: high. Both guards and every run load it, and it fails closed. +1 review.
- the test holds a copy of today's `ka_load` and compares every `KA_*` array and scalar, and `ka_get` of every key, on both mocks, on no adapter, and on random ones: unknown and bad lines, repeated keys, quotes, `#`, `|`, `{{KEY}}`, `@KIT@`, no final newline, carriage returns. Also:
  a second `ka_load` in the same process after the file changed reads the new file; `KA_*` names set in the environment change nothing; an unreadable adapter behaves as today.
- traps: `KA_KEYS` keeps its text and order, since `bin/kit-info` and tests read it. The adapter is parsed, never sourced, and no parsed form is written anywhere.

### T3.3: The installer renders in one process
- verify: `bash tests/test-speed-same-install-0-10-0.sh && grep -lE 'kit-install\.sh|kit-info"? render' tests/test-*.sh | xargs -P 2 -n 1 bash && bash tests/test-clean.sh`
- goal: an install renders its files without one `kit-info` per file, and writes the same bytes
- requirements: R11, R12, R13, R26
- size: M
- milestones: M2
- deps: T3.2
- owns:
  - test-writer: `tests/test-speed-same-install-0-10-0.sh` (new)
  - implementer: `bin/kit-info`, `tools/kit-install.sh`
- risk: medium. It writes the user's agents, skills and rules. +1 review.
- the test installs under a scratch `HOME` from both mocks and compares each rendered file with `kit-info render` of its template, one at a time. It also compares stdout, stderr, exit code and what is on disk with text recorded from today's installer, for: a good install, a second one over edits, a template that names an unknown key
  in the first, a middle and the last place, and two sources for one destination.
- default: **if the batch fails in any way, its output is thrown away and the loop of today runs.** The messages, their order and what is already placed then stay as they are.
- traps: the second half uses the installed copy's `kit-info`, with `CORE_HOME` and `KIT_ADAPTER` unset, so `@KIT@` is the installed path. Paths go in with NUL ends. `kit-info`'s `--help` range stays.

### T3.4: Repeated lookups
- verify: `bash tests/test-speed-same-lookups-0-10-0.sh && ls tests/test-status-*.sh tests/test-owner-*.sh tests/test-hawthorne-init*.sh tests/test-plan-pins*.sh tests/test-base-branch-fallbacks.sh tests/test-kit-hooks-health.sh tests/test-locks.sh tests/test-clean.sh | xargs -P 2 -n 1 bash`
- goal: one `kit-status` or `hawthorne` command asks git and jq each question once
- requirements: R11, R12, R13, R26
- size: M
- milestones: M2
- deps: T3.3
- owns:
  - test-writer: `tests/test-speed-same-lookups-0-10-0.sh` (new)
  - implementer: `lib/common.sh`, `lib/status/store.sh`, `lib/hawthorne/run.sh`
- risk: high. A stale answer writes a decision to the wrong branch. +1 review.
- the test compares the whole output and exit code of `kit-status` (`--line`, detail, `--json`, `--check`, `decision list`, `set`, `sync`) and `hawthorne questions` with text recorded from today's code under a fixed clock, on both mocks, with the spec on main, on its ship branch, on both, and from a linked worktree. And it shows that
  an answer doesn't outlive its use: a file edited, a branch made and a branch deleted between two calls in one process are seen, and a git that fails once isn't remembered.
- defaults: remember **where** a file is, never its content, and only inside one `view_json` or one `hw_spec_cat` group. `main_root` itself stays as it is for the guards; its callers in these three files stop asking twice. The supervisor lives for hours, so nothing it calls in a loop keeps an answer from the last round.
- traps: item 3. No new file in `$CTX` (R13). `tests/test-owner-conflict-0-10-0.sh` fails each git call in turn and wants a refusal every time.

### T3.5: The lock waits
- verify: `bash tests/test-speed-same-locks-0-10-0.sh && grep -lE 'lock_acquire|hw_lock|kc_lock_try' tests/test-*.sh | xargs -P 2 -n 1 bash && bash tests/test-clean.sh`
- goal: a command that finds the lock busy tries again sooner, and gives up at the same 10 s
- requirements: R11, R12, R13, R26
- size: S
- milestones: M2
- deps: T3.4
- owns:
  - test-writer: `tests/test-speed-same-locks-0-10-0.sh` (new)
  - implementer: `lib/status/store.sh`, `lib/hawthorne/run.sh`
- risk: medium. +1 review.
- **measure first:** the lead times T3.5's targets before an implementer starts, with the share spent in `sleep`. Under 5% of both targets, the part is dropped and its test never committed.
- red before the change, with a `sleep` first on `PATH` that notes its argument and returns at once: the first wait is under 0.1 s, all waits of a lock that never frees add up to 10 s, and the message is today's. Green before and after: TERM, INT and HUP while waiting and while holding leave no lock and no other's lock removed.
- default: 25 tries at 0.02 s, then 95 at 0.1 s. Counted, so a clock that jumps changes nothing. The traps in `lock_acquire` stay line for line, and no lock is taken in a new subshell.

### T3.6: The last run and the evidence (the lead)
- verify: `TEST_JOBS=6 agent-verify full`
- goal: the whole suite's time after the speed-ups, and all numbers in one place
- requirements: R11, R12, R25, R26
- size: S
- milestones: M2
- deps: T3.5
- owns:
  - lead: `docs/specs/core-suite-speed/evidence.md`
- after review B and its fix round, alone. A code change after it needs another `full`. Dropped speed-ups are listed with their numbers.

### T6: Docs and release notes
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh && bash tests/test-verify-docs.sh && bash tests/test-steps-docs.sh && bash tests/test-pipeline.sh`
- goal: README and AGENTS.md say how the suite skips and shares the machine, and S10 has its text
- requirements: R2, R8, R9, R14, R22
- size: S
- milestones: M2, M3
- deps: T3.6
- owns:
  - docs: `README.md`, `AGENTS.md`, `docs/specs/core-suite-speed/release-notes.md` (new)
- risk: low. No test-writer.
- README.md: what a skip looks like, `CORE_TESTS_FORCE`, `CORE_TESTS_DIR`, `TEST_JOBS_MACHINE`, `tests/suite.sh`. AGENTS.md: the measured times of `fast` and `full`, that `tests/suite.sh` isn't locked and what stays in `tests/run.sh` for that reason, and the traps found. Lines are only added or corrected.
- `release-notes.md` follows `docs/specs/core-0-10-0-ideas/release-notes.md`. Under MIGRATION: a vendored suite that passed is skipped, a changed default. New test files from `git diff --name-only main HEAD -- tests/`. Known limits: a suite older than 0.10.0 takes no slots; two suites share
  nothing when `/tmp/claude-<uid>` is missing and their `TMPDIR` differs, as inside release-check; a record made by hand is believed; web-agent-kit's `scripts/check.sh` hides the `# SKIPPED` line (requirements.md, "Out of scope").
- no edit to CHANGELOG.md, VERSION, MIGRATION.md or the roadmap: S10 does those. Only `.md` files change, so T3.6's `full` still stands.

## Risks

- **M2 is two days away and U1 stands in the middle.** If U1 or a timing slips past 2027-01-03, T1.1 to T2, T4, T5 and T6 can ship alone, and T3 moves to 0.10.1 (D-1: no cost to the campaign). S10 doesn't slip for this.
- **The speed-ups may gain little.** The fifty slowest files are 43% of the time. Skipping, not T3, is what M3 needs.
- **T3 touches code that the guards load.** A change in what a guard refuses blocks the merge, whatever it gains.
- **The slots must hold on this machine while the night kit is still 0.9.1:** its suites take no slots until web-agent-kit syncs.

## Estimate

An estimate, not a commitment. Machine time alone, from design.md's numbers: two whole-suite runs of about 50 minutes, about 2 h 10 min for the four parts' timings (the target files' times with 6 at once, six runs each), and about 45 minutes for the real-skip check: near 5 hours.
Agents idle during those. The rest runs beside each other, in waves 1 to 4, 7 and 9. `kit-status estimate core-suite-speed` gives 6h 12m to 18h 55m for twelve tasks of these sizes in an
unattended run, one agent at a time, from 280 finished tasks here; it has no figure for attended work.

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T1.1 | M | - | M2,M3 | The fingerprint, the pass record and the times | T1 |
| T1.2 | M | T1.1 | M2,M3 | The slots and the alone group | T1 |
| T2 | M | T1.2 | M2,M3 | The suite uses them, as a patch | T2 |
| T3.1 | S | T2,T4,T5 | M2 | The baseline, by the lead | T3 |
| T3.2 | M | T3.1 | M2 | The adapter load | T3 |
| T3.3 | M | T3.2 | M2 | The installer renders in one process | T3 |
| T3.4 | M | T3.3 | M2 | Repeated lookups | T3 |
| T3.5 | S | T3.4 | M2 | The lock waits | T3 |
| T3.6 | S | T3.5 | M2 | The last run and the evidence, by the lead | T3 |
| T4 | S | - | M2 | release-check always runs the whole suite | T4 |
| T5 | S | - | M2 | docker works asks Docker | T5 |
| T6 | S | T3.6 | M2,M3 | Docs and release notes | T6 |

```mermaid
graph LR
  T11["T1.1 record, times"] --> T12["T1.2 slots"] --> T2["T2 run.sh patch"]
  T2 --> RA["review A"]
  T4["T4 release-check"] --> RA
  T5["T5 docker"] --> RA
  RA --> U1["U1: the user applies both patches"]
  U1 --> T31["T3.1 baseline, alone"]
  T31 --> T32["T3.2 adapter load"] --> T33["T3.3 installer"] --> T34["T3.4 lookups"] --> T35["T3.5 lock waits"]
  T35 --> RB["review B, +1"]
  RB --> T36["T3.6 last run, alone"] --> T6["T6 docs"]
```
