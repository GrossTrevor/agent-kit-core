# core-0-10-0-owner: plan

Stage S3 of the campaign core-0-10-0: the owner record and hand-offs between modes (IB-8 phase 1, B-25, B-126, B-179). One spec, one stage
branch (`ship/core-0-10-0-s3-core-0-10-0-owner`), six tasks, run as one unattended Hawthorne night of at most 10 hours, one foreground
task at a time. Inputs: requirements.md (R1-R19, M1-M3), design.md, tasks.md (T1-T6), decisions.md (D-1 A, D-2 A, D-3 A),
`docs/specs/core-0-10-0/campaign.md` and its journal. Line numbers are main's at `59c41e0`.

The plan was made by reading. No test, prototype or `agent-verify` was run for it, because an eval sweep may be using this checkout.

## Open questions

None. Four came up in planning and the user answered them on 2026-12-27: D-4 A, D-5 A, D-6 A and D-7 B.

Nothing here needs a production action. Pushes, PRs and merges are the user's.

## Needs attention

1. **Where the spec and the code disagreed,** besides the four questions. Each is settled below without changing a requirement:
   - a missing review can't go on the spec's record in the run file. The locked `tests/test-hawthorne-spec-verdict-0-8-2.sh:115-118` and `:164-178` compare that whole
     record. It goes in a top-level key of the run file instead (T4).
   - "time has been used" isn't enough to tell that a run began. A session of 0 seconds uses none, and a resumed run may have used none, so
     `restarts > 0` counts too (T2).
2. **`hawthorne next` is compared byte for byte for a plain ship branch.** T4 changes its output only for another branch (D-7 B). This stage needs
   no locked edit.
3. **`tests/test-moab.sh:238-242` answers a decision on main while the stage branch exists.** So for a branch other than `<prefix><slug>`, the guard fires only
   when that branch holds `decisions.md` (T1).
4. **`moab resume` can't resume a crashed stage** (`lib/moab/stage.sh:341` says it is still stopping, because `mb_sync` skips a run with no `finished_at`), and
   `hawthorne resume` refuses campaign runs. The bug exists today and Moab is out of this spec's files. T6 lists it as a known limit, and the lead files it.
5. **PATH's tools are the installed 0.9.1** during the night, so the lead's own `kit-status` and `hawthorne` calls don't exercise this code. Only the tests do.

## The recount

Searched the tracked files under `tests/` for what this stage changes. By reading only, so a red test outside this table is a new finding: park, don't edit.

| what changes | who reads it | locked edit? |
|---|---|---|
| `hawthorne next`, `spec` action | `test-hawthorne-per-session.sh:246`, `:268`, `:283` compare the bytes, for `<prefix><slug>` branches. `test-hawthorne-spec-verdict-0-8-2.sh:218`, `:265` and `test-core-0-8-2-review-r1.sh:285` pick fields, but from stdout and stderr together, so no text may go to stderr | no, with D-7 B |
| `complete: false` | `test-hawthorne-per-session.sh:88`, `:92` | no: a partial finish reads no review, so no key |
| the spec's record in the run file | `test-hawthorne-spec-verdict-0-8-2.sh`, whole | no, with the top-level key |
| `cmd_spec`'s lines when there is no review | the same test: exactly 2 lines | no: the text stays |
| "Nothing is parked." | `test-contract.sh:192` | no: the condition stays |
| "Needs you", one more item | readers find their own `###` heading (`test-hawthorne-init-blocked.sh`, `test-hawthorne-wip-branch.sh`, `test-plan-pins-flag.sh`) | no |
| the view JSON, `.owner` | the goldens and `keys` checks read backlog entries and decisions, not the spec's view | no |
| history, `what: "owner"` | `report.jq:21-45` filters by `what`; `view.jq:102` doesn't, so T2's entry must be skipped there | no |
| reads with a run file and no record | `test-status-check-run-ship-0-8-1.sh:340-378` | no, with D-4 A |
| `decision add` and `answer` on main | `test-moab.sh:238-242` | no, with the "holds it" condition |
| init: order, messages, nothing written on a refusal | `test-hawthorne-init-unmerged-done.sh`, `test-hawthorne-init-squash-merged-0-8-2.sh` (hashes every file), `test-hawthorne-review-r1.sh`, `test-core-0-8-2-review-r1.sh`, `-r2.sh` | no: the owner check comes after `hw_unmerged_done`, and only reads |
| `run.sh` sourced alone | `test-hawthorne-plan-verifies.sh:189`, `test-hawthorne-heartbeat-contract.sh:66` | no: `bin/hawthorne` sources `lib/owner.sh`, never `run.sh` |
| a new lib file | `tests/run.sh` globs its shellcheck list; no test lists `lib/` by file | no |
| `--help` and its range | `test-status-all.sh`, `test-status-estimate-0-9-0.sh:479`, `test-status-approve-user-0-9-0.sh`, `test-release-files.sh` | no: no help line changes |

## Defaults taken (so nobody asks)

**The branch that holds a spec (T1)**
- `store.sh` gets the helper. It answers the owner's branch if that branch exists, else `<prefix><slug>`. A second one, `ship_of` moved from `check.sh`
  unchanged, adds the run file. Only `--check` and `handoff` call the second.
- **R17, and why an old run can't change what is printed:** no other output reads a run file to choose a branch. A branch that is gone or already in HEAD is ignored, by
  `ship_elsewhere`'s own rule. A squash-merged branch that lingers isn't in HEAD, so a stage branch's files are also read only while the phase is before
  `merged`. This repo has about 50 old run files, many naming branches that still exist; almost all of their specs are `closed`.
- `--check`'s own branch, `path_of` and `handoff` use the stage branch at any phase, as the locked test's merged case wants.
- `<prefix><slug>` keeps 0.9.1's guard exactly. Any other branch must also hold `decisions.md`.
- The message names the branch to switch to. `spec_exists_anywhere` looks on the same branch.
- In a workspace the specs are outside git, so only the review path, the git block, `--check` and `handoff` follow the branch, per repo.

**The internal entry (T2, T3)**
- `bin/kit-status` dispatches `_owner check` and `_owner claim` to `write.sh`. The underscore keeps it apart from a slug (slugs start with a letter or a digit), as
  `_supervise` does in `bin/hawthorne`. It isn't in `--help`.
- `hw_kit` sets `KIT_STATUS_FROM_HAWTHORNE=1` for its child only. `_owner` exits 2 without it.
- `set … task … start` claims only when `HAWTHORNE_RUN` and that variable are both empty and `attended` doesn't already own the spec. So a locked test that calls
  `kit-status set` directly gets a record and one history entry, which none of them reads, and `hawthorne task … start` gets neither.
- With no record there is no other mode, so no take-over check. The first claim just writes. Init's own `hw_unmerged_done` still runs for every spec.
- The attended claim is in the same `store_update` as the task's start, so a refusal or a failed write leaves the file byte for byte.

**Run states (T2), as `session.sh` really writes them**

| when | what the run file and directory hold | state |
|---|---|---|
| after init | `finished_at` and `segment_started` null, used 0, restarts 0, `current` names it | prepared |
| `start`, until the first session | `current`, `base_sha` and a log line; `segment_started` still null | prepared for a few seconds, and still so when the launch fails, so `start` can be repeated |
| a session | `segment_started` set, `pid` and `alive` there | live |
| between sessions, or a checkpoint | `segment_started` null, used or restarts above 0, supervisor alive | live |
| `hawthorne stop` asked | only a `stop` file | live, until the supervisor finishes the run |
| `next` said stop | `stop_reason` set, `finished_at` null | live |
| ended | `finished_at` and `stop_reason` set | stopped when the reason is `stopped`, else finished |
| resumed | both null again, used kept, restarts +1 | live |
| the supervisor died | `finished_at` null, no live `pid`, `alive` 90 s old or gone | stopped (D-6 A) |
| no run file, or prepared and no longer current | | gone |

- Live also needs `current` to name the run: `pid` and `alive` belong to the directory, not to a run.
- `lib/owner.sh` holds its own copy of the alive rule, because `kit-status` doesn't source `session.sh`. It names `hw_alive`, so the two are changed together.
- Numbers from a run file are compared in jq, never in bash arithmetic (AGENTS.md, Hawthorne).

**Init (T3)**
- Every spec is checked before the run file exists, after `hw_unmerged_done`. Then one `_owner claim` call covers all specs under one lock, checks again, keeps a copy of each
  status file, and puts them all back if one write fails. Each write runs in a subshell, because `store_write` exits.
- If the claim fails, init removes the run's `.json` and `.md`, and puts `current` back to what it was (R6).

**The review (T4)**
- The run file gets `reviews_missing: {<slug>: <path>}`, set when a whole spec finishes with no review and deleted when a later finish finds one.

**No formal model** (design.md). No adapter key, skill, agent or rule text changes, so no ADAPTER.md or MIGRATION.md row and no fixture sum moves.
**No e2e task.** The kit's e2e slot is Playwright, for pages and HTTP endpoints, and this repo has neither.

## How the tasks run

- One package. A task's verify is its named test files, run with `bash` from the repo root. The lead runs `agent-verify fast` in the background after each merge
  into the stage branch, and `full` once per reviewed head: about 27 to 35 minutes each, never two at once.
- Tests come first in each id. The test-writer proves its test red on the branch and green on a throwaway prototype, then commits `test(Tn): …`. The implementer runs
  `git merge --ff-only <its branch>`, changes only what it owns and commits `feat(Tn): …` (`docs(T6): …`). Only the implementer's branch merges. Everyone
  commits before reporting, and nobody but the lead runs `agent-verify`. A wrong committed test is fixed in another new file, never edited.
- **Files that two tasks touch:** `lib/status/store.sh` (T1, T5), `lib/hawthorne/run.sh` (T3, T4), `lib/status/view.jq` (T2 one line, T5),
  `lib/owner.sh` (T2, T3). The deps keep each pair in order. T4 and
  T5 share nothing, and could swap.
- Before reporting: `shellcheck -x -S style` over `tests/run.sh`'s whole list from the repo root, and `bash tests/test-clean.sh`.

**In every brief** (the journal's lessons, and AGENTS.md's)
- Write and Edit tools only, never a heredoc, a redirect or `sed -i`: the run's guard reads their text as commands.
- Each commit is one plain command, named paths only: `git add <files>`, then `git commit -m '<one line>'` or `-F <file>`.
- A refused command ends that line of work. Never try it in another form.
- Scratch directories come from `mktemp -d` under `TMPDIR`. Nothing under `tools/eval/tasks/` or `tools/eval/grade-lib.sh` changes.
- A new test file: mode 100755, `HAWTHORNE_RUN` and `KIT_ADAPTER` unset at the top, no run of twelve digits, `code <name> <want>` with two arguments, wide time limits, both mocks.
- Locals in shared libraries have a prefix. A list is captured before the loop that reads it, and a failed `git`, `find` or `jq` is a refusal.
- The reviewer writes to the main checkout's `.agent/review/ship/core-0-10-0-s3-core-0-10-0-owner.md`. If it can't write there, it prints the review and the lead saves it.

## Tasks

### T1: The branch that holds a spec
- verify: `for f in tests/test-status-*.sh tests/test-moab.sh tests/test-clean.sh; do bash "$f" || exit 1; done`
- goal: `kit-status`, `--check`, `handoff` and the decision log read a stage's spec from the stage's branch
- requirements: R12, R13, R17, R19
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-status-stage-branch-0-10-0.sh` (new)
  - implementer: `lib/status/store.sh`, `lib/status/check.sh`, `lib/status/decisions.sh`, `lib/status/handoff.sh`
- risk: high. A wrong branch forks a decision log or hides a spec, and every `kit-status` output goes through these helpers.
- must include: `test-status-check-run-ship-0-8-1.sh`, `test-status-check-workspace.sh`, `test-status-handoff.sh`, `test-status-answer-label.sh`, `test-status-decision-*.sh`, `test-moab.sh`.
- red before the change, on both mocks (the test writes `.owner` into the status file itself; T2 writes it for real):
  - a spec whose `requirements.md`, `tasks.md` and `decisions.md` are only on the owner's branch: `<slug>`, `--json`, `decision list` and `--check` see them (web; a workspace has one copy on disk).
  - `decision add` and `decision answer` on main refuse and name the stage branch when it holds `decisions.md`; the log is unchanged.
  - `handoff` gives the stage branch, from the record and from a run file alone, in each repo that has it.
- green before and after: a stage branch without `decisions.md` doesn't stop `add` or `answer`; phase `merged` or later with a lingering branch prints 0.9.1's output; a run file and no record changes nothing but `--check` and `handoff`.
- traps: `view_json` asks for the branch from subshells, so a cache filled inside `$( )` is lost: fill it before. `ship_elsewhere` is always false in a workspace. `CHECK_BRANCH` still wins in `path_of`.

### T2: The owner record, the shared check and the attended claim
- verify: `for f in tests/test-owner-*-0-10-0.sh tests/test-status-*.sh tests/test-git-holds*.sh tests/test-metrics-*.sh tests/test-skill-ship-default.sh tests/test-hawthorne-init*.sh tests/test-clean.sh; do bash "$f" || exit 1; done`
- goal: a spec records which mode has it, and a take-over that would lose work is refused
- requirements: R1, R3, R4, R5, R9, R10, R11, R16, R19
- size: L (one check and its property; the record without the check would let a take-over through)
- milestones: M2, M3
- deps: T1
- owns:
  - test-writer: `tests/test-owner-record-0-10-0.sh`, `tests/test-owner-conflict-0-10-0.sh` (new)
  - implementer: `lib/owner.sh` (new), `lib/status/write.sh`, `bin/kit-status` (source and dispatch), `lib/status/view.jq` (`auto_done` only: skip `owner` entries)
- risk: high. A check that says clear when it couldn't tell loses someone's work.
- red before the change, on both mocks:
  - the first direct `start` writes the record on `<prefix><slug>` and one history entry; the second start adds none; with `HAWTHORNE_RUN` or the marker set, neither.
  - `_owner` without the marker exits 2 and writes nothing. It isn't in `--help`.
  - R9: one case for each reason, with exit 2, the spec, the task or run, and what clears it. The neighbour of each passes: a run that ended, a done branch squash-merged, a worktree with no work, an old
    worktree whose `feat(T2)` belongs to another spec.
  - R10: an in-progress task with no worktree is a note, and the take-over goes through.
  - an unreadable run file, a run file that isn't JSON, a failed `git worktree list` and a failed repo listing are each refused.
  - R11 [PROPERTY], fixed seed: owner, run state (every row of the table above), task states and worktrees. Refused exactly when the model names a reason; the status file's hash is unchanged on a refusal.
  - a milestone with a `done_when` isn't reached by an `owner` entry.
- traps: `kc_worktrees` gives a directory and no branch, so ask each worktree for its own. A deleted worktree directory is not work. Functions start with `ow_` and use nothing of `hw_*`. The commit's time is compared with the
  task's `started`, both real clocks. `hw_unmerged_done` stays in `run.sh` until T3 moves it.

### T3: Hawthorne and Moab claim at init (+1 review)
- verify: `for f in tests/test-hawthorne-owner-0-10-0.sh tests/test-owner-*-0-10-0.sh tests/test-hawthorne-init*.sh tests/test-hawthorne-review-r1.sh tests/test-core-0-8-2-review-r1.sh tests/test-core-0-8-2-review-r2.sh tests/test-git-holds*.sh tests/test-hawthorne-plan-verifies.sh tests/test-hawthorne-heartbeat-contract.sh tests/test-hawthorne-pinned-run.sh tests/test-plan-pins*.sh tests/test-contract*.sh tests/test-moab*.sh tests/test-clean.sh; do bash "$f" || exit 1; done`
- goal: `hawthorne init` takes each spec for its run, all or none
- requirements: R2, R4, R6, R9, R10, R19
- size: M
- milestones: M2, M3
- deps: T2
- owns:
  - test-writer: `tests/test-hawthorne-owner-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`hw_kit`, `hw_unmerged_done`'s move, `cmd_init`), `bin/hawthorne` (the source line), `lib/owner.sh` (the moved rule)
- risk: high. It changes what init refuses, and every night starts there.
- red before the change, on both mocks:
  - init records `hawthorne`, or `moab` with campaign and stage, with each spec's ship branch, `--ship` included.
  - an attended task in progress in a worktree refuses init with exit 2; every file is as before, no run file, `current` unchanged.
  - two specs, the second refused: the first isn't claimed. The second's status file unwritable at the claim: both files byte for byte as before, no run left, `current` as it was.
  - `hawthorne task … start`, `done` and `spec … done` during a run don't change the owner.
  - a night after an unmerged stage of the same campaign (`moab` to `moab`) goes ahead.
- traps: `hw_unmerged_done`'s messages move byte for byte. Refused inits in `test-hawthorne-init-squash-merged-0-8-2.sh` hash every file, so the check takes no lock and leaves no file. Root ignores file modes: skip the unwritable case there.

### T4: The review path, and a missing review in the report (+1 review)
- verify: `for f in tests/test-hawthorne-review-missing-0-10-0.sh tests/test-hawthorne-per-session.sh tests/test-hawthorne-spec-verdict-0-8-2.sh tests/test-core-0-8-2-review-r1.sh tests/test-hawthorne-report*.sh tests/test-hawthorne-fold-report.sh tests/test-hawthorne-wip-branch.sh tests/test-review-r1-0-9-0-report.sh tests/test-review-r2-0-9-0-report.sh tests/test-review-units.sh tests/test-steps-report*.sh tests/test-redaction-*.sh tests/test-contract*.sh tests/test-clean.sh; do bash "$f" || exit 1; done`
- goal: a stage's lead is told where the review is read from, and a spec that ends without one is in the morning's "Needs you"
- requirements: R14, R15, R19
- size: S
- milestones: M2, M3
- deps: T3
- owns:
  - test-writer: `tests/test-hawthorne-review-missing-0-10-0.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`cmd_next`, `cmd_spec`), `lib/hawthorne/report.sh` (`hw_section_needs`)
- risk: medium. `next` is what drives the lead, and its JSON must stay one line.
- red before the change, on both mocks:
  - `next`'s `spec` action for a stage branch, with `complete: true`, ends with `review`: the stage branch's path, and a linked review's. With `complete: false`, or on
    `<prefix><slug>`, there is no key and the bytes are 0.9.1's.
  - a whole spec finished with no review is an item under "Needs you", with the path and the branch (in a workspace, the repos that have it); one with a review isn't; a review found on a later finish takes the item away; the phase is as today.
  - "Nothing is parked." still shows beside that item.
- traps: `hw_review_path` runs in bash, so add the key after the jq that picks the action, only for that action. Path and branch go through `hw_clean`. Nothing on stderr.

### T5: The next step follows the owner
- verify: `for f in tests/test-status-*.sh tests/test-owner-*-0-10-0.sh tests/test-skill-ship-default.sh tests/test-moab-status-stacked-0-8-2.sh tests/test-moab.sh tests/test-contract*.sh tests/test-hawthorne-report-actions.sh tests/test-clean.sh; do bash "$f" || exit 1; done`
- goal: `kit-status` names the run that has a spec, and the command that continues it
- requirements: R7, R8, R17
- size: M
- milestones: M2, M3
- deps: T1, T2, T3
- owns:
  - test-writer: `tests/test-status-owner-next-0-10-0.sh` (new)
  - implementer: `lib/status/view.jq`, `lib/status/render.jq`, `lib/status/store.sh` (`view_json`)
- risk: medium. The session-start line, the check-in and the morning report all print this step.
- red before the change, on both mocks:
  - one case for each line of R7, `hawthorne` and `moab`, in `<slug>`, `--line` and `--json`, which agree.
  - a step that waits on the user stays as it is, except while a run is live. A live run's step has `owner: "nobody"`.
  - an unreadable run file gives 0.9.1's step.
- green before and after: with no record, every output is 0.9.1's, byte for byte (outputs kept in the test), and the JSON has no `owner` key.
- traps: the report prints `--line` after `finished_at` is set, so it reads "finished", never "live". The JSON reaches jq by file or stdin, never `--argjson`. A stopped Moab stage's command is `moab resume <campaign>`, never `hawthorne resume`.

### T6: Docs, release notes and the stage's review
- verify: `bash tests/run.sh`
- goal: README says who hands what to whom, AGENTS.md has the new rules, and the stage is reviewed
- requirements: R16, R18
- size: S
- milestones: M2
- deps: T1, T2, T3, T4, T5
- owns: `README.md` (a new table of hand-offs between modes), `AGENTS.md` (the kit-status section only), `docs/specs/core-0-10-0-owner/release-notes.md` (new). No test-writer: no code changes.
- risk: low. Docs only.
- must hold: `release-notes.md` follows `docs/specs/core-0-9-0-metrics/release-notes.md`, with the known limits (Needs attention 4, and a spec whose only run predates 0.10.0). Its test files come from
  `git diff --name-only main HEAD -- tests/`, checked again after every fix round. No edit to CHANGELOG.md, VERSION, MIGRATION.md or ADAPTER.md.
- `tests/run.sh` takes longer than a foreground call may: run it in the background, and its shellcheck line must not say "NOT RUN". The lead's `agent-verify fast` counts as this run.
- then the lead: the reviewer beside `agent-verify full`, fix rounds, each with its own review, and the evidence. For the backlog: requirements.md's Out of scope rows and Needs attention 4.

## Estimate

An estimate, not a commitment: about 7 to 9 hours of the 10, reviews included, so there is little slack. `kit-status estimate` gives 3h 39m to 7h 29m, from 248 finished tasks.
This one is higher because it is based on two nights of this campaign: S1 took 6.5 hours for seven tasks and S2 4.7 hours for five. This
stage has six, but T2 is L, T1 to T3 change shared code, and two tasks have an extra review.

| task | about |
|---|---|
| T1 | 70 min |
| T2 | 110 min |
| T3 | 75 min |
| T4 | 45 min |
| T5 | 65 min |
| T6 | 25 min |
| review, `full`, one or two fix rounds | 60 to 150 min |

If the night runs short, T6 and then T5 are the ones to leave: T1 to T4 are safe to merge without them.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2,M3 | The branch that holds a spec |
| T2 | L | T1 | M2,M3 | The owner record, the shared check and the attended claim |
| T3 | M | T2 | M2,M3 | Hawthorne and Moab claim at init, +1 review |
| T4 | S | T3 | M2,M3 | The review path, and a missing review in the report, +1 review |
| T5 | M | T1,T2,T3 | M2,M3 | The next step follows the owner |
| T6 | S | T1,T2,T3,T4,T5 | M2 | Docs, release notes and the stage's review |

```mermaid
graph LR
  T1["T1 branch of a spec"] --> T2["T2 owner record and check"]
  T2 --> T3["T3 claim at init, +1 review"]
  T3 --> T4["T4 missing review, +1 review"]
  T1 --> T5["T5 next step"]
  T2 --> T5
  T3 --> T5
  T1 --> T6["T6 docs, notes, review"]
  T2 --> T6
  T3 --> T6
  T4 --> T6
  T5 --> T6
```
