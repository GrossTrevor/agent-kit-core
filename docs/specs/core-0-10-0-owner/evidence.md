READY for the user's merge: the last review approves and `agent-verify full` PASS at ac49287. Needs attention: D-8 was decided at night, and one medium finding is left for the backlog (B-324)

# Evidence: core-0-10-0-owner (campaign core-0-10-0, stage S3)

Branch `ship/core-0-10-0-s3-core-0-10-0-owner`, from `main` at eb122ac. Reviewed and checked at ac49287. After it come only
`docs/specs/backlog.md` and this file. Hawthorne run 20261227T113947Z.

`kit-status core-0-10-0-owner --line`, read before the spec was wrapped up:

```
core-0-10-0-owner: tasks in progress · 4/6 tasks · M1 2026-12-27 no estimate · next: agent — finish T5
```

## Needs attention

1. **D-8 was decided for you, at night** (`/decide core-0-10-0-owner`). Two high review findings could not be fixed as the
   review proposed, because the locked property test expects the old answer. Narrower conditions close both repros. One gap is
   left: a stale recorded branch, with no `done` or `reset` in the task's history, still hides work on another branch.
2. **`hawthorne start` and `resume` don't check who has the spec** (first review, finding 7, medium). A prepared or stopped run
   can go on after another mode took it. The fix changes the run loop, which the night's rules park, so it is in the backlog (B-324).
   The night filed B-324 to B-333 in all.
3. **For a crashed stage the next step names `moab resume`, which refuses today.** The refusal is an older bug, outside this
   spec's files. It is in the backlog and the known limits.
4. **The change report says RISK** (24 files), for `lib/status/store.sh`: every `kit-status` output goes through it. No dependency
   change, migration or deleted test. No stack module covers shell, so "untested: files" means only that; `tests/run.sh` ran
   every new test file.
5. **What the night did that you may want to know**
   - `agent-verify fast` failed once, on T2's merge: `test-hawthorne-notifier-hang-0-6-2.sh` missed its 10 s limit while an
     agent's tests ran beside it. It passed three times out of three alone, and `fast` passed on the same commit on the second try.
   - T5, T6 and the last fix round had no `fast` of their own. `full`, which contains `fast`'s checks, ran on the final commit.
     An earlier `full` on f9d3a43 was stopped at 277 of 459 test files, with no failure so far, because a fix replaced that commit.
   - In fix round r1 the run guard refused an agent's script that would have edited the source. The agent then made those
     edits with the Edit tool, which its brief asks for. The commit is 081767f, and both later reviews read it.
   - Some agents used heredocs or `sed -i` on scratch files and on uncommitted work, against their brief.
   - The agents' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| ac49287, the finished stage | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 20 files)`; tests/run.sh 461 of 461, shellcheck clean on 554 files; semgrep and the secret scan clean |
| T4 and fix round r2 | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 18 files)` |
| fix round r1, ce6e162 | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 15 files)` |
| T3's merge, c757ec3 | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 14 files)` |
| T2's merge, 87a5f28 | `agent-verify fast` | failed once (above), then `VERIFY fast: PASS (2 steps; untested: 11 files)` |
| T1's merge, 8057ca3 | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 5 files)`; tests/run.sh 453 of 453 |

Each task's own verify list also passed in its implementer's worktree. No e2e or formal model applies (plan.md).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 the branch that holds a spec | 18bda7b | d87f53b `test-status-stage-branch-0-10-0.sh` (227) |
| T2 the owner record and the check | f3b9388 | ff37887 `test-owner-record-0-10-0.sh` (366), `test-owner-conflict-0-10-0.sh` (1192) |
| T3 init claims its specs | 7d16ac8 | 492d5b7 `test-hawthorne-owner-0-10-0.sh` (339) |
| fix rounds r1 and r2 | 081767f, 6549e95 | 9fabc7a `test-owner-review-r1-0-10-0.sh` (75), 2f1bb88 `test-owner-review-r2-0-10-0.sh` (158) |
| T4 the review path, a missing review | 4052d38 | 9fc7695 `test-hawthorne-review-missing-0-10-0.sh` (243) |
| T5 the next step | dcb1fe1 | 1ec2e68 `test-status-owner-next-0-10-0.sh` (1212) |
| fix round r3 | 5e4dc25 | 244724c `test-owner-review-r3-0-10-0.sh` (265) |
| T6 docs | 1772509 | `test-clean.sh` |

Each new test was red before its change and green after it. No test covers one thing: that init's early check runs before the run
file is written. It was confirmed by reading.

## Review

`.agent/review/ship/core-0-10-0-s3-core-0-10-0-owner.md`, the first round's `…-t3.md`, and the repro scripts beside them.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1, T3's extra review | c757ec3 | fix-needed | 10: 4 high, 3 medium, 3 low | nine fixed with tests; finding 7 in the backlog |
| 2, the stage and T4's extra review | f9d3a43 | fix-needed | 4: 1 high, 1 medium, 2 low | all fixed with tests |
| 3, the last fix round | ac49287 | approve | none | three follow-ups in the backlog |

Codex ran in every round. In round 3 it said fix-needed for a run file whose `specs` is null; the reviewer reproduced it and
dropped it, because only a hand-edited file has that. It is in the backlog.

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T6 done; tests/run.sh with shellcheck in the `full` run above |
| 2 | pass | `test-owner-record`, `test-hawthorne-owner` and `test-status-owner-next`, on both mock kits |
| 3 | pass | `test-owner-conflict` with its property test, and the three review tests; the gaps left are in the known limits |
| 4 | pass | `test-status-stage-branch` for `--check`, `test-hawthorne-review-missing` for the "Needs you" item |
| 5 | pass | `git diff --name-status main HEAD -- tests agents skills hooks`: nine added test files, nothing changed or deleted |
| 6 | pass | `release-notes.md`; three review rounds with Codex; every finding is fixed with a test or in the backlog |

## Not verified

- The lead's own `hawthorne` and `kit-status` calls used the installed 0.9.1, so only the tests ran this code.
- No real run was taken from init to its report on this code; the run states in the tests are written by hand.
- Timing on a quiet machine: the new tests add several minutes of CPU to `tests/run.sh`.
