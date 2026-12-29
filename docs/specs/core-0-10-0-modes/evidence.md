READY: the last review approves and `agent-verify full` PASS at 26589f0. Needs attention: the last fix round loosened one case, left for the backlog (B-368)

# Evidence: core-0-10-0-modes (campaign core-0-10-0, stage S5)

Branch `ship/core-0-10-0-s5-core-0-10-0-modes`, from `main` at 36fcc46. The review approved ac759b9, whose tree is 26589f0's, and
`full` ran at 26589f0. After it come only `docs/specs/backlog.md`, the Known limits in `release-notes.md`, and this file. Hawthorne run
20261229T031143Z.

`kit-status core-0-10-0-modes --line`, read before the spec was wrapped up:

```
core-0-10-0-modes: tasks in progress · 4/4 tasks · M1 2026-12-28 missed · next: agent — /overstreet core-0-10-0-modes (integrate, then review)
```

## Needs attention

1. **A `SPECS_DIR` with a leading slash (B-368).** Fix round 2 made `route` look for it at the file system's root. In a workspace with
   such a setting and an unreadable `decisions.md`, it gives `plan` or `prep`, where fix round 1 refused. `kit-status <slug>` gives the
   same step. The reviewer made it a backlog line, because it needs that spelling and an unreadable file together.
2. **The change report says RISK** (22 files). `lib/status/store.sh` is a risk path: `view_json` got an optional second argument, and
   its other callers don't pass it. The other lines are "untested: file", because no stack module covers shell or a fixture;
   `tests/run.sh` ran every new test file. No dependency change, migration or deleted test.
3. **Two fix rounds, where the plan has one.** Round 2 fixed four more findings, most of the same kind: something `route` can't read and
   took for absent.
4. **What the night did that you may want to know**
   - The run guard refused five calls by four agents: three heredocs that held shell or Python source, one `perl` edit, and one search
     whose pattern held a git option (B-374). The agents then used the Edit and Read tools, as their brief says. No task needed the
     refused calls, so none was parked. Each of the three reviews had one git command refused too, and didn't retry it.
   - One agent used `sed -i` on its own uncommitted tests, against its brief. The final files were run and linted after that.
   - T2, T3 and T4 share one `fast`, on the merge of all four tasks. The fix rounds had the route tests run on them, then `full`.
   - The implementers' commits name Claude Sonnet 5.6, the model that wrote them.

## Verification

| head | what | result |
|---|---|---|
| 26589f0, the finished stage | `TEST_JOBS=4 agent-verify full` | `VERIFY full: PASS (7 steps; untested: 14 files)`; tests/run.sh 478 of 478, shellcheck clean on 573 files; semgrep and the secret scan clean |
| dea1bad, all four tasks | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 12 files)` |
| b7ca40e, T1's merge | `TEST_JOBS=4 agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 6 files)` |

No e2e or formal model applies (plan.md). The always-loaded text is 10,728 bytes, as on main (R23).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T1 the next step for a spec | 580c9da | 749ae7f `test-status-route-0-10-0.sh` (6950), `test-status-route-prop-0-10-0.sh` (531) |
| T2 the next step for a campaign | eae5a97 | 7117778 `test-status-route-moab-0-10-0.sh` (1807) |
| T3 the five texts | the user's 0ad4b81, 3f6d789, ec6518b, 3d6386f, c126eea | 937be69 `test-modes-text-ship-` (21), `-hawthorne-` (39), `-moab-` (37), `-planner-` (28), `-verify-0-10-0.sh` (34) |
| T4 docs | 72c28cc | the tests that read README.md and AGENTS.md |
| fix round 1 | 1f43d6b | fab478a `test-status-route-review-r1-0-10-0.sh` (340) |
| fix round 2 | ac759b9 | 0f70d96 `test-status-route-review-r2-0-10-0.sh` (778) |

Each new test was red before its change and green after it. T3's were proven red against the texts as they were on main.

## Review

`.agent/review/ship/core-0-10-0-s5-core-0-10-0-modes.md` is the third round's; the first two are beside it as `-r1` and `-r2`, with the
repros in `repro-s5-r1/` to `repro-s5-r3/`.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | 72c28cc | fix-needed | 5: 2 medium, 3 low | all fixed with tests |
| 2 | 1f43d6b | fix-needed | 4: 2 medium, 2 low | all fixed with tests |
| 3 | ac759b9 | approve | none | follow-ups in the backlog |

Codex ran in every round with `codex exec`. `codex review` ran in the first only, and saw T1's merge alone, because it can't be pointed
at an agent's worktree.

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T4 done; `tests/run.sh` with shellcheck in the `full` run above |
| 2 | pass | the route tests on both mock kits, and T3's front-door tests; the old forms' sections are still in the skills, and their tests pass |
| 3 | pass | R7's property test (a `drafting` spec never gets `plan`, `work`, `prep`, `start` or `resume`), and T3's checks that each front door stops for the user's approval |
| 4 | pass | `git diff --name-status main HEAD -- agents skills tests tools`: ten added test files, and the user's five commits |
| 5 | pass | `release-notes.md`; three review rounds with Codex; every confirmed finding is fixed with a test, the follow-ups are B-368 to B-373 |

## Not verified

- Whether leads follow the front doors. Nothing forces one to run `route`, and no sweep measured the texts.
- `route` in a lead's hands: the night's own tools were the installed 0.9.1. The lead tried the branch's `route` by hand on this repo's
  real state. For this campaign and this spec it said `working` and named S5; a merged spec gave its deploy step, an unknown name
  `new`, a campaign asked for as a spec `new` with a note, and a name with a dot exit 2.
- Reverting one of the five texts on the built branch.
- The tests as real root, where file modes stop nothing: the cases that need them print that they didn't run.
