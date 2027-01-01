READY: the last review approves and `agent-verify full` passes at 394dd02. Needs attention: the guards now refuse some commands that agents run by day, no new rule has run outside tests, and one decision (D-4) was taken in the night

# Evidence: core-0-10-0-change (campaign core-0-10-0, stage S9)

Branch `ship/core-0-10-0-s9-core-0-10-0-change`, from `main` at dee8ac7. The last review approved c7e36a0. After it come the backlog entries and the Known limits in `release-notes.md` (394dd02, the head that
`full` ran on), and this file. Hawthorne run 20261231T203521Z.

`kit-status core-0-10-0-change --line`, read before the spec was wrapped up:

```
core-0-10-0-change: tasks in progress · 6/6 tasks · M1 2026-12-31 no estimate · next: agent — /overstreet core-0-10-0-change (integrate, then review)
```

## Needs attention

1. **The change report** (`agent-verify diff`): RISK. The two risk paths are the guards, `hooks/kit-guard-bash.sh` and `hooks/kit-guard-tests.sh`: they are the change itself. No dependency change, migration or deleted test.
   The "untested: file" lines are there because no stack module covers shell.
2. **What agents can no longer do in a kit-enabled repo, once this is released:** commit with the hooks skipped, change git's hooks path, or write, move or delete the repo's hook from the shell. Editing the hook asks you first, and a run
   refuses it. No `allow-commands` line exempts these: you run such a command in your own terminal. `release-notes.md` lists them under MIGRATION text.
3. **Both guards fail closed on more things now.** With an empty `core.hooksPath`, every edit is refused until the setting is fixed. A `>` in a command costs one more awk pass (about 5 ms here).
4. **D-4 was decided in the night:** the commit rule reads a commit in an unquoted `$( )` or backticks, and not inside double quotes. Review it with the step in the morning report.
5. **The new rules have run only in tests.** The night's agents used the installed 0.9.1 guards, and no planner has followed the new text.
6. **A wrong refusal is possible in rare shell text** (B-405). The second review ran 49 long everyday commands, where only three forms written to provoke it were refused, and 8,500 random ones against a real bash.
7. **Where the night left the plan**
   - T2, T3, T4 and T5 had no `fast` of their own: one `full` on their merge holds all of its checks. Waiting for a `fast` each would have cost the time for the fix round.
   - The plan names three reviews. There were two: r1 over the guards and the whole branch, and r2 over the fix round and the whole branch again.
   - Review r1 found eight faults in the new code. Seven are fixed with tests, and F7 is filed.
   - The run's guard or gate refused six harmless commands by agents: a probe loop and a `git diff`, both with a variable behind `git -C`; `git config -h`; a commit message file under `$TMPDIR`; and two greps whose
     pattern read like a skipping commit. The agents didn't retry them, except that the commit was made with a message file in `.agent/tmp/`, as the refusal said. None blocked a task.
   - Reviewer r1 ran `agent-verify paths` once in the main checkout while `full` was running. It runs no checks; it rewrote side files in `.agent/logs/`.
   - The agents' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| 394dd02, the finished stage | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 18 files)`; tests/run.sh 504 of 504, shellcheck clean on 604 files |
| 8e46c0f, T1 to T5 | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 17 files)`; tests/run.sh 503 of 503, shellcheck clean on 603 files |
| T1's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 8 files)`; tests/run.sh 498 of 498, shellcheck clean on 596 files |

"untested" counts files that no stack module covers: this repo is shell, and `tests/run.sh` ran every test file.
The verify lists of T1 to T5 in plan.md passed on the agents' branches, by their reports. `tools/agent-eval.sh size` gives 10,728 bytes, as on main (R22). No e2e or formal model applies (plan.md).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 the change check | f7c1927 | 677ef01 `test-change-check-0-10-0.sh` (1820), `test-change-check-prop-0-10-0.sh` (359) |
| T2 the word reader, the commit rule | 4243a9e | 888e452 `test-commit-guard-0-10-0.sh` (1879), `test-commit-guard-prop-0-10-0.sh` (1600) |
| T3 the hook file, the edit rule | 13fab53 | cf5e754 `test-hook-edit-guard-0-10-0.sh` (493) |
| T4 the shell rule | fb1d180 | 38a33ae `test-hook-write-guard-0-10-0.sh` (1833) |
| T5 the texts | none (the user's b22309f) | 449d63c `test-change-texts-0-10-0.sh` (54) |
| T6 docs | d146787, 394dd02 | none of its own (plan.md) |
| fix round 1 | c7e36a0 | 37acc60 `test-change-review-r1-0-10-0.sh` (2447) |

The tests of T1 to T4 and of the fix round were red before the change and green after it. T5's was green from the start, so changed copies of the texts prove it.
The property tests ran with 30 seeds or more before their commit, and the lead read both models. The commit one fails at seed 424242, a fault of its generator (B-409).

## Review

`.agent/review/ship/core-0-10-0-s9-core-0-10-0-change.md` holds the second round's verdict, with the first round's findings below it. Repros: `repro-0-10-0-s9-r1/` and `repro-0-10-0-s9-r2/` beside it.
Codex ran in both rounds.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | d146787 | fix-needed | F1 to F8: five medium, three low. None lets pass what main refuses | F1 to F6 and F8 fixed with tests; F7 filed (B-405) |
| 2, the fix round's own | c7e36a0 | approve | F9 to F13, all low | filed (B-405, B-406, B-407, B-411) |

F9 and F13 are refusals that the fix round brought, in rare forms. F10 passes a form that the head before the fix refused; main passes it too.

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T6 done; `tests/run.sh` with shellcheck in the `full` run above |
| 2 | pass | T1's two tests and `test-change-texts-0-10-0.sh`. Notes and texts only: nothing refuses a plan that ignores them (B-402) |
| 3 | pass | T2's two tests, on both mocks |
| 4 | pass | between main and the branch, `agents/ skills/ rules/ hooks/ lib/ tests/` has eight added test files; the texts, sums and two locked tests changed only in b22309f, the user's commit |
| 5 | pass | release-notes.md; two review rounds with Codex; the guards' fix round was reviewed before its merge |

## Filed in the backlog

B-405 and B-406 (what the word reader refuses wrongly or doesn't see), B-407 (the cost of many `cd`s), B-408 (the guards see no repo when git's variables are set or git fails: older than this stage, and it opens locked
tests), B-409 (test gaps), B-410 (hook files not covered), B-411 (two misleading refusals), B-412 (slow on very long lines, older), B-413 (the change check and a failed git read). B-408 is the one to look at first.
