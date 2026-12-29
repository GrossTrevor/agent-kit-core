# core-0-10-0-modes: one front door per run mode

Stage S5 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IB-8, phase 2 (B-25), with B-230, B-91 and B-269. It
depends on S3 (the owner record, merged) and S4 (the brief structure, not merged yet). S8 and S9 build on it.

Open decisions: none. In `decisions.md`, answered by the user on 2026-12-28: D-1 A (a read-only `kit-status route` works out the next
step) and D-2 A (no stage skill is hidden in 0.10.0; hiding them goes to the backlog).

Defaults taken, for the user to correct at approval:
- Approval works as today: the user runs `kit-status mark <slug> approved`. No new way to approve is added.
- A name with no spec is never silently a new spec: the lead asks first, because it may be a typing mistake.
- The estimate only suggests numbers. The user confirms the night's budget and any spending cap, as today.
- The skills' `description:` lines and the rules files stay as they are: 3 bytes are left under the locked size test. So the
  rewrite of "How work flows" that INBOX-2 section 8 proposes isn't done here.
- These texts are not measured by a sweep. The campaign plans three, and S4's is the last.

## Context

- The user picks how work runs (attended, one night, several nights) but must know which stage command comes first. `/overstreet`
  stops when there is no approved spec, `/hawthorne prep` wants planned slugs, and `/moab plan` wants a campaign name.
- Since S3, `kit-status` knows which mode has a spec and names that owner's next step. It can't answer "what is next if I want this
  spec in that mode", and `kit-status estimate` (0.9.0) isn't called by anything (B-230).
- The `verify` skill doesn't list `agent-verify ratchet` (B-91), and the hawthorne and moab skills name four of the journal's five
  kinds (B-269).

The reader is the user, who types one command for each mode, and the lead that answers it.

## Requirements

### The next step for a mode (D-1 A)

R1. `kit-status route <attended|hawthorne|moab> <name>... [--json]` SHALL print, for each name, one step from the fixed list in
design.md, with the command or action that does it.

R2. The names SHALL be spec slugs for `attended` (one) and `hawthorne` (one or more), and a campaign name for `moab` (one). A name
that isn't a valid slug, a wrong count or an unknown mode SHALL exit 2 with nothing on stdout.

R3. WHEN a name has no spec or campaign THE step SHALL be `new`, with exit 0.

R4. WHILE an unattended run that covers the spec is live THE step SHALL be `working`, naming the run, in every mode.

R5. IF another mode has the spec and the take-over check of S3 finds a conflict, or can't tell, THEN the step SHALL be `refused`, with
that check's own reasons.

R6. WHEN the spec waits on the user (an open decision, the approval, a blocked task, a review, a merge) THE step SHALL be `yours`, with
the same action that `kit-status <slug>` prints.

R7. [PROPERTY] For any mix of phase, files, tasks, decisions, owner and run state, a spec that isn't approved SHALL never get a step
that plans or runs it (`plan`, `work`, `prep` or `start`), in any mode.

R8. [PROPERTY] `route` SHALL write nothing: every file under `.agent/` and the specs directory stays byte for byte as it was.

R9. For `moab`, the step SHALL come from the view that `moab status` prints, so the two can't disagree.

### The front doors

R10. `/overstreet`, `/hawthorne` and `/moab` SHALL each take an ask in plain words or a name, and SHALL do the step `route` gives for it.

R11. WHEN the argument is an ask THE lead SHALL agree a name with the user and then run the spec stage (attended and hawthorne) or the
campaign's planning (moab). The ask's text SHALL NOT be put on a shell command line.

R12. WHEN the spec stage ends in any mode THE lead SHALL stop, give the user the approval step, and go on only after `route` no longer
says `yours`.

R13. IF a name gets the step `new` THEN the lead SHALL ask whether it is a new spec or a typing mistake before it writes anything.

R14. The forms of today SHALL keep working with the same meaning: `/overstreet <slug>`, `/spec`, `/hawthorne prep|run|resume|report` and
`/moab plan|checkin|status|stop|resume|close`. An argument that starts with one of those words is that form, never an ask.

R15. `run` and `resume` SHALL NOT go through the front door: an unattended session never asks and never starts a spec.

### The estimate where a mode is picked (B-230)

R16. The planner's last step SHALL run `kit-status estimate <slug>` and report its recommended mode and reason with its basis, or that
there is too little history.

R17. `/hawthorne prep` SHALL show the estimate for each spec before it asks for the time budget, and `/moab plan` SHALL use it for the
number of stages. Neither SHALL start with a number the user hasn't confirmed.

### Two texts that are behind the code

R18. The verify skill SHALL list `agent-verify ratchet`, saying what it does as the driver's own help says it (B-91).

R19. The hawthorne and moab skills SHALL name all five journal kinds, `follow-up` included (B-269).

### What must not change

R20. The user SHALL make the edits for R10 to R19 (`skills/ship`, `skills/hawthorne`, `skills/moab`, `skills/verify`, `agents/planner.md`), one
commit a text, each with its two render sums, on the stage branch before the night. No night task SHALL change them.

R21. No adapter key, skill or agent SHALL be added or renamed. No existing `kit-status`, `hawthorne` or `moab` output SHALL change, apart from
`kit-status --help`.

R22. EVERY locked test SHALL pass unchanged, apart from the ten render sums of R20. The planner recounts this against every test on the
stage branch's HEAD, and names any other locked edit before prep.

R23. The text loaded in every session SHALL NOT grow (`tools/agent-eval.sh size`).

R24. In a workspace, R4 to R7 SHALL hold for a spec whose branches are in several repos.

## Out of scope
- One approval for a campaign and its first spec (IC-11, 0.12.0).
- Hiding `/spec` or `/verify` from the menu (D-2 A), and rewriting WORKFLOW-RULES.md's "How work flows".
- Refusing `kit-status mark … approved` inside Claude Code: it can't tell the user's `! ` from the agent (a guess, not tried).
- The morning report or the check-in choosing the next mode by itself.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-28 |
| M2 | S5 finished overnight | 2026-12-29 |
| M3 | S5 merged | 2026-12-29 |
