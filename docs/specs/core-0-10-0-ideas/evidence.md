READY: the last review approves and `agent-verify full` PASS at 6daabe3. Needs attention: no round, triage or note has run for real, and every `kit-status` command that writes now handles its lock differently when killed

# Evidence: core-0-10-0-ideas (campaign core-0-10-0, stage S8)

Branch `ship/core-0-10-0-s8-core-0-10-0-ideas`, from `main` at dd9dd50. The last review approved 474b162, and `full` ran on its merge, 6daabe3.
That head adds only `docs/specs/backlog.md` and the ids in `release-notes.md` to the approved code. Only this file comes after it. Hawthorne run 20261231T042727Z.

`kit-status core-0-10-0-ideas --line`, read before the spec was wrapped up:

```
core-0-10-0-ideas: tasks in progress · 4/4 tasks · M1 2026-12-30 missed · next: agent — /overstreet core-0-10-0-ideas (integrate, then review)
```

## Needs attention

1. **The change report** (`agent-verify diff`): RISK, 17 files. The two risk paths are `lib/status/store.sh` and `tools/agent-eval.sh`. The first is the lock below, the second is R16.
   The "untested: file" lines are there because no stack module covers shell; `tests/run.sh` ran every new test file. No dependency change, migration or deleted test.
2. **`lock_acquire` changed for every `kit-status` command that writes** (plan.md, "Needs attention" 1). A command killed by TERM, INT or HUP now lets go of its lock, which is the
   fault filed as B-392. The first review sent bursts of signals to `note` and `set` in 160 runs, with a rival waiting for the lock: none was left and none was stolen.
   `decision`, `init`, `sync` and `mark` share the code but got no signals of their own.
3. **Nothing here proves a real round or triage.** The tests hold the two texts to their rules and run each command in them on a scratch backlog. Whether a lead follows the texts isn't known.
4. **Two wordings in the skills are yours to change** (B-399): `/triage`'s drop step names no path for the reason file, and `/ideate` can be read as saying that the backlog changed when nothing was filed.
5. **What the night did that you may want to know**
   - T2, T3 and T4 had no `fast` of their own: the `full` on their merge holds all of its checks.
   - The second reviewer ran `agent-verify paths` once in the main checkout while `full` was running there. It runs no checks, and rewrote only empty side files in `.agent/logs/`.
   - One agent's `git -C` with a variable in the path was refused by the run guard; it stopped there. No other command was refused.
   - The agents' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| 6daabe3, the finished stage | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 11 files)`; tests/run.sh 496 of 496, shellcheck clean on 593 files; semgrep and the secret scan clean |
| eef37ea, all four tasks | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 10 files)`; tests/run.sh 495 of 495 |
| 5dfec0e, T1's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 4 files)`; tests/run.sh 492 of 492, shellcheck clean on 589 files |

T1's, T2's and T3's own verify lists passed on their agents' branches, by their reports. No e2e or formal model applies (plan.md).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 `size` | db711ff | a7f748c `test-agent-eval-hidden-0-10-0.sh` (70) |
| T2 `note`, the lock | d3b33b7 | 22f27d8 `test-backlog-note-0-10-0.sh` (2894), `test-backlog-note-prop-0-10-0.sh` (121) |
| T3 the skills' texts | none | 3c2e343 `test-ideas-skills-0-10-0.sh` (1132) |
| T4 docs | 30444fe, 474b162 | none of its own (plan.md) |
| fix round 1 | d009c40 | 6d284af `test-backlog-note-review1-0-10-0.sh` (292) |

T1's, T2's and the fix round's tests were red before the change and green after it. T3's was green from the start, so changed copies of the texts prove it: each check has one that turns it red.
The property test ran with 37 seeds before its commit, and the lead read its model.

The tests can't tell whether both halves of the lock's signal handling are needed: with the exit trap in place, a version without the second half stayed green.

## Review

`.agent/review/ship/core-0-10-0-s8-core-0-10-0-ideas.md` holds the second round's verdict, with the first round's findings below it. Repros: `repro-core-0-10-0-s8-r1/` and
`repro-core-0-10-0-s8-r2/` beside it. Codex ran in both rounds, and ran no test.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | eef37ea | fix-needed | F1 medium: a note's text with a NUL byte could add or lose another entry | fixed with a test |
| 2, the fix round's own | 474b162 | approve | none | - |

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T4 done; `tests/run.sh` with shellcheck in the `full` run above |
| 2 | pass | `test-ideas-skills-0-10-0.sh`, on both mocks, each with and without a second opinion |
| 3 | pass | between main and the branch, `agents/ skills/ rules/ hooks/ lib/hawthorne/ tests/` has five added test files; the skills, their sums and the size test changed only in a1209ac, the user's commit |
| 4 | pass | release-notes.md; two review rounds with Codex; F1 fixed with a test, the rest filed |

## Filed in the backlog

B-395 to B-401: `add` and NUL bytes, an atomic write of backlog.md, a damaged kind line, two loose inputs, the two skill wordings, `redact_ids` on an unreadable config, and two locked tests that fail when free space crosses 2 GB (from the check-in, not this branch). B-394 already held the title on the command line. B-392 can be closed by the check-in.
