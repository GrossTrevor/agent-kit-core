# core-0-10-0-owner: the owner record and hand-offs between modes

Stage S3 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IB-8, phase 1 (B-25), with B-126 and B-179. It
depends on no other stage. S5 (one front door per mode) and S7 (heads-up) build on it.

**+1 review:** T3 and T4, which change what `hawthorne init` refuses and what the run tells its lead.

Open decisions: none. In `decisions.md`, answered by the user on 2026-12-27: D-1 A (the scripts claim a spec, no
skill edit), D-2 A (only a real conflict refuses a change of mode) and D-3 A (no `- Adopt:` line in campaign.md); and, from planning,
D-4 A (an old run file names the branch only for `--check` and `handoff`), D-5 A (the log's guard covers `answer`), D-6 A (a crashed run
reads as stopped) and D-7 B (`hawthorne next` names the review path only for a stage's branch).

Defaults taken, for the user to correct at approval:
- A spec with no owner record behaves as on 0.9.1. Nothing is written to old status files until a mode next takes the spec.
- The record names the last owner and stays after a run ends, because its branch is still needed. Whether a run is live is
  read from the run file each time, never stored.
- `kit-status decision add` refuses to write a stage's log from another branch, as it already does for `ship/<slug>` (R12).
- A spec that finishes with no review keeps its phase as today, and becomes a "Needs you" item (R14).

## Context

- `kit-status` records a phase and tasks, but not which run mode has the spec. Its next step always names the attended
  command, even while a run is working on the spec (`lib/status/view.jq`, `next_action`).
- `hawthorne init` already refuses a done task whose branch isn't in the start (`hw_unmerged_done`, `lib/hawthorne/run.sh`).
  It doesn't look at a task that is in progress in someone's worktree, so a run starts that task again from scratch.
- A campaign stage's branch is `ship/<campaign>-s<n>-<slug>`. `kit-status --check` finds it (B-85), but reads the spec's own
  files only from the checkout, `ship/<slug>` and the base (B-126). `kit-status handoff` knows only `ship/<slug>`.
- A stage's review must sit at the stage-branch path. When it doesn't, the spec finishes without one, and one line of the
  lead's output is all that says so (B-179).

The reader is the user, with specs that move between an attended session, a Hawthorne night and a Moab campaign.

## Requirements

### The record

R1. A status file SHALL be able to hold one owner record: the mode (`attended`, `hawthorne` or `moab`), the ship branch, the
time it was taken and, for a run, its run id, with the campaign and stage for `moab`.

R2. WHEN `hawthorne init` creates a run THE script SHALL record each of its specs as owned by `hawthorne`, or by `moab` when the
run has a campaign, with the run's ship branch for that spec.

R3. WHEN `kit-status set <slug> task <id> start` runs outside a Hawthorne run THE script SHALL record the spec as owned by
`attended`, on `<BRANCH_PREFIX><slug>`, unless `attended` already owns it.

R4. WHILE a Hawthorne run is on, a `kit-status set` by its scripts or its lead SHALL NOT change the owner.

R5. EVERY change of owner SHALL be added to the spec's history, with the old and new mode.

R6. IF recording the owner fails in `hawthorne init` THEN init SHALL fail, saying so, and SHALL leave no run as the current one.

### The next step

R7. THE next step `kit-status` prints SHALL follow the owner:
- a run that is live: that run is working on the spec, by run id or by campaign and stage, and nothing to start;
- a run that is prepared and is the current one, but hasn't started: the user's start command (`hawthorne start`, or `moab start
  <campaign>`);
- a run the user stopped: the matching resume command;
- a finished stage with work left that an agent would do: `/moab checkin <campaign>`;
- a finished Hawthorne run with such work left: `/hawthorne prep <slug>`;
- `attended`, no record, or a run whose file is gone: as on 0.9.1.

A step that waits on the user (an open decision, a blocked task, the review of finished work, a merge) SHALL stay as it is, except
while a run is live.

R8. `kit-status <slug>`, `--json` and `--line` SHALL agree on the owner and the next step. The JSON SHALL carry the owner only
when there is a record.

### Changing mode

R9. IF a mode takes a spec that another mode owns, and any of these holds, THEN the script SHALL refuse with exit 2, change nothing,
and name the spec, the task or run, and what clears it:
- a run that covers the spec is live;
- a done task's branch isn't in the branch the new mode starts from;
- a task is in progress and a linked worktree holds work for it that isn't in that branch.

R10. IF none of them holds THEN the new mode SHALL take the spec without a question. An in-progress task with no such worktree SHALL
be named in a note.

R11. [PROPERTY] For any mix of owner, run state, task states and worktrees, a take-over SHALL be refused exactly when R9 names a
reason, and a refused one SHALL leave the status file byte for byte as it was. IF git or a run file can't be read during the
check THEN the take-over SHALL be refused.

### Stage branches (B-126)

R12. WHEN a spec's files are read, by `kit-status` or its `--check`, THE script SHALL look on the owner's branch, in the places
where it looks on `<BRANCH_PREFIX><slug>` today. Without a record, only `--check` and `handoff` SHALL use the branch that the newest run
file names (D-4 A). The guard that stops `decision add` and `decision answer` from forking a log SHALL use the owner's branch too, when
that branch holds `decisions.md`, and SHALL name it (D-5 A).

R13. `kit-status handoff <slug>` SHALL give the steps for that branch.

### A review that is found, or loudly missing (B-179)

R14. IF a spec finishes whole in a run and no review file is found THEN the morning report SHALL list it under "Needs you", with
the path it looked for and the branch to review.

R15. WHEN `hawthorne next` tells the lead to wrap up a whole spec whose ship branch isn't `<BRANCH_PREFIX><slug>` THE output SHALL name the
exact path the review is read from. For any other branch the output SHALL be as on 0.9.1 (D-7 B).

### What must not change

R16. No adapter key, command, skill or agent source SHALL be added or changed. `mark`, `sync`, `init` and `decision answer` SHALL
behave as on 0.9.1, except for the guard on `answer` in R12.

R17. WITH no owner record and no run file, every output of `kit-status` SHALL be the same as on 0.9.1, on both mock kits.

R18. EVERY locked test SHALL pass unchanged. Nothing here needs a locked edit; if the planner finds one, it names it before prep.

R19. In a workspace, R9 and R12 to R14 SHALL be checked in every repo the spec's branch or a task's branch is in.

## Out of scope
- An `- Adopt:` line in campaign.md (D-3 A): to the backlog.
- New front-door commands, and any change to a skill's text (S5).
- The morning report choosing the next mode, and a draft stage for leftovers (INBOX-2 4, part 5): to the backlog.
- `--check` looking for a stage's evidence file only under `.agent/evidence/`: to the backlog.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-27 |
| M2 | S3 finished overnight | 2026-12-28 |
| M3 | S3 merged | 2026-12-28 |
