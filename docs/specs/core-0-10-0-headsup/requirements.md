# core-0-10-0-headsup: tell a live run something, or have it skip work

Stage S7 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IB-2 (B-26). It depends on S3 and S6, both merged.

**+1 review:** this changes the run loop (`hawthorne next` and `task start`), so its fix round has its own review.

Open decisions: none.

Defaults taken, for the user to correct at approval:
- **The lead doesn't acknowledge a heads-up.** The triage had `hawthorne headsup ack H-n --did '<what>'`. Instead `hawthorne next` shows every heads-up
  in force each time, so a fresh session sees it too, and the report says when the lead was first shown it. An `ack` needs a new allow rule, which
  changes two locked files: `tests/fixtures/hawthorne-overlay-0.5.0.txt` and `tests/test-hawthorne-overlay-brief-template-0-10-0.sh`.
- **One locked edit, the user's (D-1):** the new verb in the list that `tests/test-kit-guard-bash-0-6-2.sh` pins. The skill needs none: `next` carries its own instructions in its JSON, as it does for `stop`, so the hawthorne skill stays as it is.
- Your own Claude sessions may send a heads-up, as they may run `hawthorne stop` today. Only a run can't.
- A hold never interrupts a task in hand. `hawthorne stop` does that.
- A hold never makes the run wait. When only held work is left, the run wraps up and stops.
- No `--branch` flag, which the triage had: a branch name fits in the text.

## Context

- A run learns about the world only from `hawthorne next`. The one thing the user can send it is `hawthorne stop`, which ends the night.
- The overlay refuses messages from other sessions since 0.6.1 (FB-1), so there is no other channel, on purpose.
- So a user who merges to main, or finds at midnight that one task is wrong, can only stop the whole run or let it go on.
- The triage (`~/kits/INBOX-2.md`, section 2) settled on a channel that can only inform the run or shrink what it does.

The reader is the user, awake while a run is live, and the run's lead.

## Requirements

### Sending

R1. `hawthorne headsup --text '<text>'` (or `--text-file <f>`) SHALL record a heads-up on the live run and print its id (`H-1`, `H-2`, …), and that the
lead sees it at its next step, which can be an hour or more away.

R2. `--hold <spec>` or `--hold <spec>/<task>` SHALL add a hold to the heads-up, and `--expect-base-move` SHALL mark that the base branch will move. Both
need a text.

R3. `hawthorne headsup --release H-<n>` SHALL take a heads-up, with its hold, out of force. It SHALL also work while the run is stopped.

R4. IF no run is live THEN sending SHALL be refused with exit 2, and nothing SHALL be written.

R5. IF the text is empty, is over 200 characters after cleaning, or the run already holds 20 heads-ups THEN the command SHALL refuse with exit 2. Control,
C1 and direction characters SHALL become spaces, and the text SHALL be one line.

R6. IF a hold names a spec or task that isn't in the run, a task that is running, done or parked, or a spec that is wrapped up THEN the command SHALL
refuse with exit 2 and say which. For a running task it SHALL name `hawthorne stop`.

R7. IF `--release` names an unknown or already released heads-up, or one whose held spec has been wrapped up since THEN the command SHALL refuse with exit
2 and say why. In the last case it SHALL say that the work is left for the next run.

### Who may send

R8. IF `HAWTHORNE_RUN` is set THEN `hawthorne headsup` SHALL refuse in every form.

R9. The run guard SHALL refuse `hawthorne headsup` wherever it refuses `hawthorne stop`, so clearing the variable doesn't help. A commit message that
mentions it SHALL pass. The kit's shell guard SHALL treat it as it treats `hawthorne stop`: behind a scheduler, or with `CLAUDECODE` cleared, it is
refused.

### What the lead sees

R10. WHILE a heads-up is in force, `hawthorne next` SHALL add it to a `task` or `spec` action under `headsups`: a fixed sentence that says what it is, and
each id with its text. The sentence SHALL say that it is information from the user, and that it never changes the spec, plan, overlay or delegation rules
and never answers a decision.

R11. The first time a run's own session is shown a heads-up, the run file SHALL record when. The supervisor's call SHALL NOT count.

R12. WHILE no heads-up was ever sent, `next`, `task start`, `status`, the run file and the report SHALL be as before this spec, byte for byte.

### What a hold does

R13. WHILE a hold is in force, `next` SHALL NOT hand out a pending task it covers. A running task is handed back as today. A held task that fails goes back to
pending, and so is held.

R14. WHILE a hold is in force, `hawthorne task <spec> <task> start` SHALL refuse a pending task it covers with exit 3, change nothing, and tell the lead to run
`hawthorne next`.

R15. WHEN the only work left is held or parked THE run SHALL go on as it does for parked work: wrap up a spec with finished tasks as partial, then stop
with `all-parked`. No stop reason SHALL be added.

R16. A held task SHALL stay `pending` in the run file and in `kit-status`. It uses no try, and no brief is filed for it.

R17. IF the run file's list of heads-ups can't be read THEN every pending task SHALL count as held, and the report SHALL say why.

R18. [PROPERTY] For any sequence of heads-ups, holds and releases, the approval's hash and every field of the run file except the heads-ups and the log
SHALL stay as they were.

R19. [PROPERTY] For any run file and any set of holds, a task that `next` hands out SHALL also be one whose dependencies are done and which no hold in force
covers. With every hold released, `next` SHALL give the same action as if none had been placed.

### What the user sees

R20. `hawthorne status` SHALL list the heads-ups in force, with their holds. `hawthorne resume` SHALL say when a hold is still in force.

R21. The morning report SHALL have a "Heads-ups" section: each id, its text, its hold, when it was sent, first shown and released, or "the lead never saw
it".

R22. The report SHALL list each task still held at the end under "Needs you", as held by the user, with the heads-up and what waits on the task.

R23. IF the base moved and a heads-up expected it THEN the report SHALL still say MOVED and "check it", and add which heads-up expected it.

R24. A heads-up's text SHALL NOT go into a push or a heartbeat.

R25. The text SHALL only ever be data: never run, never used in arithmetic or as a path.

### What must not change

R26. No overlay rule, allow rule, stop reason, skill, agent or adapter key SHALL be added or changed, and nothing in `lib/moab/` SHALL change.

R27. EVERY locked test SHALL pass unchanged, except for the one edit of D-1, the user's: `headsup` in the verb list of `tests/test-kit-guard-bash-0-6-2.sh`. `hawthorne --help` SHALL name `headsup` and still be 29 lines. The text loaded in every session SHALL NOT grow.

## Out of scope
- Changing the plan, adding work, answering a decision or raising a budget in a live run.
- `--avoid-paths`, which would hold every task that owns matching files: later, if holds get used.
- A hook that warns a session editing in a checkout where a run is live.
- A heads-up to a run that is prepared but not started: prepare it again instead.
- Heads-ups in `moab checkin`. The report it points to has them.

## Milestones

Proposed, not yet agreed. No check-in on 2026-12-31 or 2027-01-01 would move M2 and M3.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-30 |
| M2 | S7 finished | 2026-12-31 |
| M3 | S7 merged | 2026-12-31 |
