READY: the sweep passed (KEEP under D-6 A, 29 of 30), the last review approves and `agent-verify full` PASS at 5e339ab. Needs attention: `fast` and `full` each failed once because the machine ran out of memory

# Evidence: core-0-10-0-briefs (campaign core-0-10-0, stage S4)

Branch `ship/core-0-10-0-s4-core-0-10-0-briefs`, from `main` at 8c65b2d. Reviewed at c232436; `full` ran at 5e339ab, which adds only
`docs/specs/backlog.md` to the reviewed code. After it come only this file and the check-in's docs: the sweep's result, D-4 and two backlog entries. Hawthorne run 20261228T160739Z.

`kit-status core-0-10-0-briefs --line`, read before the spec was wrapped up:

```
core-0-10-0-briefs: tasks in progress · 4/4 tasks · M1 2026-12-27 missed · next: agent — /overstreet core-0-10-0-briefs (integrate, then review)
```

## Needs attention

1. **The sweep is done: keep all three texts** (D-6 A of the campaign). 29 of 30 passed, and the median cost is 4.4% under the baseline.
   `release-notes.md` has the numbers.
2. **D-4 was decided at night, and the user kept it** at the check-in. The `kit-info` help range in AGENTS.md moved with T1, not with
   T4: three locked tests compare it with `--help`. The plan's recount had missed them.
3. **One sum file with a tab or a newline in its name turns a spec's pinned source flags into "didn't run".** On purpose, after
   review r2; the message doesn't name the file (B-363).
4. **The change report says RISK** (22 files), only for "untested: file" lines: no stack module covers shell or a fixture, and
   `tests/run.sh` ran every new test file. No dependency change, migration or deleted test.
5. **What the night did that you may want to know**
   - `agent-verify fast` failed once, on T1's merge, for two reasons that weren't T1's. The kernel killed a shellcheck slice for lack of
     memory, while an agent ran the whole shellcheck list beside it, as the lead's brief had asked. And
     `test-hawthorne-notifier-hang-0-6-2.sh` missed its 10 s limit under that load. It passed alone, shellcheck was clean on all 556
     files in small slices, and `fast` passed on the same commit on the second try. In the run file this is T1's one failed attempt.
   - `agent-verify full` failed once too, on 5e339ab: 467 of 468, and again a shellcheck slice killed for memory, this time with nothing
     of the night's beside it. `bin/hawthorne` and `bin/kit-info` need 2 to 2.5 GB each, on main as well (B-364). It then ran with
     `TEST_JOBS=4`, the runner's own setting for how many files run at once: the same tests and files, fewer at a time.
   - T2, T3, T4 and fix round 1 had no `fast` of their own: one `fast` ran on the final code, after T2's and T3's own lists had passed on the merge of all
     four tasks and fix round 1.
   - The run guard refused five commands, none of them tried again: an agent's scratch test run with `git -C "$d"`, an agent's
     `git commit --amend`, two agents' reads of a git setting, and the lead's edit of a brief whose text named that command. The
     reviewer of r1 had two more refused (its review names them). No task was parked for them, because no task needed them.
   - The first agent of fix round 1 stopped at such a refusal without a change. A fresh one did the work.
   - Two agents wrote uncommitted work or scratch files with scripts or `sed -i`, against their brief.
   - The agents' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| 5e339ab, the finished stage | `agent-verify full` | failed once (above), then with `TEST_JOBS=4`: `VERIFY full: PASS (7 steps; untested: 13 files)`; tests/run.sh 468 of 468, shellcheck clean on 562 files; semgrep and the secret scan clean |
| 08866e3, all tasks and both fix rounds | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 13 files)`; tests/run.sh 468 of 468, shellcheck clean on 562 files |
| 2dbf6a3, all tasks and fix round 1 | T2's list, T3's list | exit 0 (53 files), exit 0 (22 files) |
| T1's merge, 6ab1da0 | `agent-verify fast` | failed once (above), then `VERIFY fast: PASS (2 steps; untested: 4 files)` |
| T1's merge, 6ab1da0 | T1's list | exit 0 (37 files) |

No e2e or formal model applies (plan.md). The always-loaded text is 10,728 bytes, as on main (R17).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 the template and its check | 44f43ed, 6ab1da0 | 09c1544 `test-brief-check-0-10-0.sh` (892) |
| T2 the pinned source flag | c3e6ed8, deb2510 | 9fb995a `test-plan-pins-sources-0-10-0.sh` (154) |
| T3 the three texts | the user's d377ddb, bfbfe82, 3dd65de | 05fa247 `test-brief-text-planner-` (54), `-ship-` (114), `-hawthorne-0-10-0.sh` (132) |
| T4 docs | 892d03b | `test-clean.sh`, `test-release-files.sh`, `test-tools-check.sh` |
| fix round 1 | f3c4c23, 6a3e402 | 7121d82 `test-brief-review-r1-0-10-0.sh` (85) |
| fix round 2 | c232436 | a1ccc24 `test-brief-review-r2-0-10-0.sh` (66) |

Each new test was red before its change and green after it. T3's were proven red against the texts as they were on main.

## Review

`.agent/review/ship/core-0-10-0-s4-core-0-10-0-briefs.md`, rewritten each round.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | 892d03b | fix-needed | 6: 1 medium, 5 low | all fixed with tests |
| 2 | 6a3e402 | fix-needed | 3 low, all from fix round 1 | all fixed with tests |
| 3 | c232436 | approve | none | follow-ups in the backlog |

Codex ran in every round with `codex exec`; `codex review` wasn't run, because it can't be pointed at an agent's worktree.

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T4 done; tests/run.sh with shellcheck in the `full` run above |
| 2 | pass | `test-brief-check-0-10-0.sh`: each of the six parts missing, twice, blank and unfilled, and a property test |
| 3 | pass | the user's planner commit with `test-brief-text-planner-0-10-0.sh`; `test-plan-pins-sources-0-10-0.sh`, on both mock kits |
| 4 | pass | `git diff --name-status main HEAD -- agents skills tests tools`: seven added test files, and the user's three commits |
| 5 | pass | `release-notes.md`; three review rounds with Codex; every finding is fixed with a test, the follow-ups are B-359 to B-364 |

## Not verified

- Whether leads follow the three texts. Only the sweep and later nights show it. Nothing forces a brief to be checked (D-1 A).
- The night's own tools were the installed 0.9.1, which has no `kit-info brief`: the night's briefs had the six parts but weren't checked.
- Dropping a text was tried in scratch clones: each of the three commits reverted alone, with its one test file deleted. The render sums,
  the size test and the other two texts' tests passed each time. The rest of the suite wasn't run on them.
