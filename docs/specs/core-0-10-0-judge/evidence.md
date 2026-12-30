READY: the last review approves and `agent-verify full` PASS at 27012a7. Needs attention: no real run has used the judge, and one locked test's model needs your edit (B-379)

# Evidence: core-0-10-0-judge (campaign core-0-10-0, stage S6)

Branch `ship/core-0-10-0-s6-core-0-10-0-judge`, from `main` at a0138b3. The review approved faf24b9, whose tree is 27012a7's, and
`full` ran at 27012a7. After it come only `docs/specs/backlog.md`, the Known limits in `release-notes.md`, and this file. Hawthorne run
20261229T215322Z.

`kit-status core-0-10-0-judge --line`, read before the spec was wrapped up:

```
core-0-10-0-judge: tasks in progress · 4/4 tasks · M1 2026-12-29 no estimate · next: agent — /overstreet core-0-10-0-judge (integrate, then review)
```

## Needs attention

1. **Nothing here proves the judge inside a real run.** Every test uses a stub, the night's own tools were the installed 0.9.1, and no kit
   sets `DECISION_JUDGE_CMD` yet. That the printed line leaves the sandbox at night depends on the kit's settings.
2. **The property test flags a correct recording for some seeds (B-379).** `PROP_SEED=23 PROP_N=100` fails at one case; the gate is right and
   the model is wrong, by review r3's check. The seed that `tests/run.sh` uses passes. The file is locked, so the edit is yours.
3. **The change report** (`agent-verify diff`): RISK, 25 files. ADAPTER.md and lib/adapter.sh are risk paths: one new key, empty by default. The other lines are "untested: file", because no stack module covers shell; `tests/run.sh` ran every new test file. No dependency change, migration or deleted test.
4. **Two fix rounds, where the plan has one.** Round 1 fixed six findings, one of them high: with `judge.sh` missing, `decide` recorded with
   the key set. Review r2 approved that round, but found an order that it had loosened (N1). The lead sent N1 and N4 back anyway, because
   this is the decision floor and the time was there.
5. **What the night did that you may want to know**
   - The run guard refused four read-only calls by agents (`git -C` with a variable, `kit-info health --no-verify`); none was
     needed, and no task was parked.
   - Two agents used `sed -i` on their own scratch scripts, against their brief. No tracked file was touched that way.
   - T3 and T4 share one verify run, the `full` on their merge, instead of a `fast` each: `full` holds all of `fast`'s checks.
   - The agents' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| 27012a7, the finished stage | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 19 files)`; tests/run.sh 485 of 485, shellcheck clean on 581 files; semgrep and the secret scan clean |
| af3a3a9, all four tasks | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 17 files)`; tests/run.sh 483 of 483 |
| 9c612a7, T2's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 14 files)` |
| 150c2db, T1's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 9 files)` |

T1's, T2's and T3's own verify lists also passed on the stage branch. No e2e or formal model applies (plan.md). The always-loaded text is
10,728 bytes, as on main (R20).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 the key, health, the dry run | 863742e | 10a9935 `test-judge-key-0-10-0.sh` (433) |
| T2 asking and answering | 12b0f74 | 233b675 `test-judge-decide-0-10-0.sh` (2122), 5e6040a `test-judge-prop-0-10-0.sh` (128) |
| T3 the report | 55512e6 | 70e5946 `test-judge-report-0-10-0.sh` (340) |
| T4 the skill's text and docs | the user's 2151911, and c6b2e88 | cefa75b `test-judge-text-0-10-0.sh` (52) |
| fix round 1 | 3541177 | c8818e1 `test-judge-review1-0-10-0.sh` (736) |
| fix round 2 | faf24b9 | 2099dc0 `test-judge-review2-0-10-0.sh` (557) |

Each new test was red before its change and green after it. T4's passed at once, because the user's text came first, and was proven red
against main's skill.

## Review

`.agent/review/ship/core-0-10-0-s6-core-0-10-0-judge.md` holds the third round's verdict, with the earlier findings and their state below it.
Repros: `repro-s6-r1/` to `repro-s6-r3/` beside it.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | af3a3a9 | fix-needed | 6: 1 high, 2 medium, 3 low | all fixed with tests |
| 2 | 3541177 | approve | 5 low | N1 and N4 fixed with tests, N2, N3 and N5 in the backlog |
| 3 | faf24b9 | approve | 2 low | in the backlog |

Codex ran in every round. In round 3 it rated P1 high and P2 medium; the reviewer rated both low, with reasons in the review.

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T4 done; `tests/run.sh` with shellcheck in the `full` run above |
| 2 | pass | `test-judge-decide` (each refusal of R9 beside an allowed twin, and R4), R12's property test, and both review test files, on both mocks. Left: two calls at once (B-380), an adapter that turns readable mid-call (B-381), a folder swapped mid-call (B-376) |
| 3 | pass | `tests/test-hawthorne-decide-floor.sh` passes unchanged; R2's cases compare exits, output, log and run file; review r2 compared 15 adapter shapes with main |
| 4 | pass | `git diff --name-status main HEAD -- agents skills hooks tests`: seven added test files, one added line in the web mock, and the user's 2151911 and 8932681 |
| 5 | pass | `release-notes.md`; three review rounds with Codex, each fix round reviewed; every confirmed finding is fixed with a test or listed in the backlog (B-376 to B-383) |

## Not verified

- A real judge inside `hawthorne decide`, and whether a lead follows the skill's text on exit 4.
- How often a real judge would agree. Nothing counts it across runs yet (B-375).
- Reverting the skill's commit on the built branch.
- The tests as real root, where file modes stop nothing: the cases that need them print that they didn't run.
