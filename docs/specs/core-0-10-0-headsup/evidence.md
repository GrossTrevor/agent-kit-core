READY: the last review approves and `agent-verify full` PASS at de91101. Needs attention: no real run has used a heads-up, D-2 was decided at night, and closing the terminal while sending can leave the run locked (B-386)

# Evidence: core-0-10-0-headsup (campaign core-0-10-0, stage S7)

Branch `ship/core-0-10-0-s7-core-0-10-0-headsup`, from `main` at 825cf3a. The last review approved the code at 51a48ca, read the docs at de91101, and
`full` ran at de91101. After it come only `docs/specs/backlog.md`, the Known limits in `release-notes.md`, and this file. Hawthorne run
20261230T102417Z.

`kit-status core-0-10-0-headsup --line`, read before the spec was wrapped up:

```
core-0-10-0-headsup: tasks in progress · 4/4 tasks · M1 2026-12-30 no estimate · next: agent — /overstreet core-0-10-0-headsup (integrate, then review)
```

## Needs attention

1. **The change report** (`agent-verify diff`): RISK, 18 files. The two risk paths are the guards: `hooks/kit-guard-bash.sh` and `lib/hawthorne/policy.sh` each got the
   word `headsup` in two verb lists, and nothing else. The other lines are "untested: file", because no stack module covers shell; `tests/run.sh` ran every new test file. No dependency change, migration or deleted test.
2. **D-2, decided at night, for you to review.** When a hold is released while the lead wraps up that spec as partial, the wrap-up is refused (exit 2) and
   `next` hands out the freed work. It only adds a refusal, and does nothing in a run without heads-ups. `/decide core-0-10-0-headsup` shows it.
3. **Nothing here proves a heads-up in a real run.** Every lead in the tests is a stub, and the night's own tools were the installed 0.9.1. A hold is
   enforced by the script; whether a lead heeds the text isn't known.
4. **Closing the terminal while `hawthorne headsup` writes can leave the run's lock behind (B-386, medium).** The run then can't record until the file is removed.
   The window is short: about 1 in 10 hang-ups that landed during the command. The reviewer tried a one-line fix. It wasn't made: with two hours left, a fix,
   its review and another `full` didn't fit.
5. **A hold can end a stage early,** and `moab resume` doesn't restart a stage that ended with `all-parked` (release-notes.md, Known limits).
6. **What the night did that you may want to know**
   - The r2 reviewer used one `sed -i` and two redirected copies on its own scratch scripts, against its brief. No tracked file was touched that way. No agent reported a refused command.
   - The lead overwrote eight old drafts in `.agent/tmp` (`bl-s7-1.md` to `bl-s7-8.md`, from core-0-9-0's S7). Nine entries with that source are in the backlog.
   - T3 and T4 had no `fast` of their own: the `full` on their merge holds all of its checks.
   - The agents' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| de91101, the finished stage | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 14 files)`; tests/run.sh 491 of 491, shellcheck clean on 588 files; semgrep and the secret scan clean |
| 301e954, all four tasks | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 13 files)` |
| 69186de, T2's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 11 files)` |
| 2930a5b, T1's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 8 files)` |

T1's, T2's and T3's own verify lists passed on their implementers' branches, by their reports. No e2e or formal model applies (plan.md).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 the verb, its record, the guards | a9700cd | ae67f3e `test-headsup-send-0-10-0.sh` (1572), `test-headsup-guard-0-10-0.sh` (1634) |
| T2 `next`, `task start`, the holds | 6ff94cb | d76d5ce `test-headsup-next-0-10-0.sh` (1650), `test-headsup-prop-0-10-0.sh` (365) |
| T3 the report, `status`, `resume` | 605d1a9 | 0a02b88 `test-headsup-report-0-10-0.sh` (944) |
| T4 docs | df06b1a, de91101 | none of its own (plan.md) |
| fix round 1 | 51a48ca | 8612e3d `test-headsup-review1-0-10-0.sh` (548) |

Each new test was red before its change and green after it. The two property tests were tried with 40 and 33 seeds before their commit, and the lead read both models.

## Review

`.agent/review/ship/core-0-10-0-s7-core-0-10-0-headsup.md` holds the second round's verdict, with the first round's findings below it. Repros: `repro-s7-r1/` and
`repro-s7-r2/` beside it. Codex ran in both rounds.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | 301e954 | fix-needed | F1 high, F2 medium, F3 low | F1 and F2 fixed with tests, F3 is B-389 |
| 2, the fix round's own | 51a48ca | approve | G1 medium, G2 low, G3 low | B-386, B-387, B-388 |

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T4 done; `tests/run.sh` with shellcheck in the `full` run above |
| 2 | pass | R18's property test: only the heads-ups and the log change, and the approval's hash stays. R8's and R9's cases, on both guards. R13's and R14's cases and R19's property test, on both mocks. Left: a script of the lead's can edit the run file, as it could before |
| 3 | pass | `git diff --name-status main HEAD -- agents skills tests`: six added test files, and the user's c7d3e71 (D-1). `lib/moab/`, `lib/adapter.sh` and `overlay.sh` are unchanged |
| 4 | pass | `release-notes.md`; two review rounds with Codex, the fix round reviewed on its own; each confirmed finding is fixed with a test or in the backlog |

## Not verified

- A heads-up in a real run, and what a real lead does with the text.
- `halt_error`, which D-2's refusal uses, on a jq other than 1.8.1.
- `resume` without heads-ups against main, byte for byte: the committed session tests pass, and the reviewer didn't compare it.
- The tests as real root, where file modes stop nothing: the cases that need them print that they didn't run.
- The kill cases on macOS: they need `setsid` and `env --default-signal`.
