# core-0-10-0-owner: release notes

The CHANGELOG lines and MIGRATION text for release 0.10.0 (this stage edits neither CHANGELOG.md, VERSION nor MIGRATION.md), the
test files and the known limits. Built from requirements.md (R1-R19), plan.md's "Defaults taken", D-1 to D-8 and the code
on the stage branch. It is stage S3 of the campaign core-0-10-0: IB-8 phase 1 (B-25), with B-126 and B-179.

## CHANGELOG lines

`kit-status` records which mode has a spec, and a hand-off between modes that would lose work is refused. No adapter key,
public verb, skill or agent changed.

**The owner record (R1 to R6)**
- `.agent/status/<slug>.json` can hold `owner`: the mode (`attended`, `hawthorne` or `moab`), the ship branch, the time,
  and for a run its id, with campaign and stage for `moab`. The schema stays 1. A change of mode is added to the history.
- The first `kit-status set <slug> task <id> start` outside a run records `attended` on `<BRANCH_PREFIX><slug>`.
  `hawthorne init` records each of its specs, all or none. When the record can't be written, there is no run.

**Taking over (R9 to R11)**
- When a mode takes a spec that another mode has, it is refused with exit 2, and nothing changes, if the owner's run is
  live, a done task's branch isn't in the branch the new mode starts from, a task is in progress and a linked worktree
  holds work for it, or git or a file can't be read to tell. A run other than the recorded one that names the spec, has
  begun and isn't finished counts as "can't tell" while a supervisor is, or may be, alive.
- An in-progress task with no such work is named in a `note:` line, and the take-over goes through.
- `hawthorne init` refuses an unmerged done task whoever has the spec, as before. It now also refuses when git can't say
  whether the branch is merged.

**The next step (R7, R8)**
- With a run as owner, the next step names the live run (owner `nobody`), or the command that starts, resumes or follows
  up the run. A step that waits on the user stays, except while a run is live. `--json` has `owner` only when there is a
  record.

**Stage branches (B-126; R12, R13)**
- A spec's files are read from the owner's branch when it exists. `decision add` and `decision answer` refuse to write a
  copy of the log that isn't the live one, and name the branch to switch to. `kit-status handoff` gives that branch.

**A missing review (B-179; R14, R15)**
- `hawthorne next` adds `review`, the path the review is read from, when it wraps up a whole spec whose ship branch isn't
  `<BRANCH_PREFIX><slug>` (D-7 B). A plain branch's line is as in 0.9.1.
- A spec that finishes whole with no review is an item under the morning report's "Needs you", with the path and the branch.

## What a user sees (Defaults taken)

- With no record, the next step is as in 0.9.1. Nothing is written to an old status file until a mode takes the spec.
- The record names the last owner and stays after its run ends, because its branch is still needed. Whether a run is live
  is read from the run file each time.
- The same mode taking a spec again skips the take-over check.
- A run whose supervisor died reads as stopped (D-6 A).
- Planning in an attended session before the first task starts claims nothing (D-1 A).
- From phase `merged` on, a stage's branch no longer counts for reading the spec's files.
- A stage's branch blocks `decision add` and `answer` only when it holds `decisions.md` (D-5 A). While it doesn't, and
  `<BRANCH_PREFIX><slug>` still holds an unmerged log, that branch is the live one.
- A task's recorded branch is where its work is looked for. Other branches are searched by commit subject only when no
  branch is recorded, or the history has a `done` or `reset` for the task (D-8 A).
- In a workspace the specs are one copy on disk, so only the review path, the git times, `--check` and `handoff` follow the
  branch. Each repo that has a branch is checked.

## R18

No locked test, fixture, render sum or pinned source changed. Every test file in the diff is new.

## MIGRATION text

Under `## 0.9.1 to 0.10.0` in MIGRATION.md:
- No new adapter key, verb or skill.
- Status files gain an `owner` key when a mode next takes a spec. An older `kit-status` ignores and keeps it.
- `hawthorne init` and the first attended task start can now refuse a spec that another mode has (exit 2). The message
  says what clears it.

## Test files

New: `tests/test-status-stage-branch-0-10-0.sh`, `tests/test-owner-record-0-10-0.sh`,
`tests/test-owner-conflict-0-10-0.sh`, `tests/test-hawthorne-owner-0-10-0.sh`,
`tests/test-hawthorne-review-missing-0-10-0.sh`, `tests/test-status-owner-next-0-10-0.sh` and the review fix rounds'
`tests/test-owner-review-r1-0-10-0.sh`, `tests/test-owner-review-r2-0-10-0.sh` and
`tests/test-owner-review-r3-0-10-0.sh`. No fixture or mock changed.

## Known limits

- A failed write of `current` in `hawthorne init` leaves the specs' records naming a run that doesn't exist, and the
  previous owner is lost.

- `moab resume` can't resume a crashed stage: it says the stage is still stopping, and `hawthorne resume` refuses campaign
  runs. The next step still names `moab resume` for it.
- A spec whose only run predates 0.10.0 has no record. Only `--check` and `handoff` read it from that run's branch (D-4 A).
- `hawthorne start` and `resume` don't check who has the spec, so a prepared or stopped run can go on after another mode
  took it.
- A stale recorded branch with no `done` or `reset` in the task's history still hides work on another branch (D-8).
- In a sandbox, the `/dev/null` placeholders in a worktree show as untracked files, so a take-over can refuse when there is
  no work to lose.
- `--check` compares the verify stamp only on `<BRANCH_PREFIX><slug>`, not on a stage's branch.
- A task that is done only by a ticked box in tasks.md counts as in progress in the take-over check, so its branch isn't
  checked there. `hawthorne init` still checks it.
