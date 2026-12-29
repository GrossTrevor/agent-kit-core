# core-0-10-0-modes: design

## `kit-status route`

A new `lib/status/route.sh`, loaded by `bin/kit-status` like the other modules. It computes nothing of its own about a spec: it reads
`view_json` (the phase, the files, the next step), `ow_run_state` and `ow_check` (`lib/owner.sh`), and for a campaign the Moab view that
`kit-status campaign` already reads. A mode's name is the owner record's word, so the attended command's name stays an adapter key.

Output is one line a name, `<name>: <step>: <action>`, then `ow_check`'s reasons and notes, indented. `--json` prints an array of
`{name, mode, step, action, reasons, notes}`. Exit 0 whenever each name got a step (`refused` and `new` included), 2 for usage or for state
it can't read. A step is information, so a refusal isn't an error here: `hawthorne init` and `set … start` still refuse by themselves.

### Steps for a spec, first match wins

| step | when | action |
|---|---|---|
| `new` | no status file and no spec directory, on any branch `spec_exists_anywhere` looks at | write the spec |
| `done` | phase `closed` | nothing |
| `working` | a live run covers it | the run or stage, as `owner_step` says it |
| `yours` | the view's next step belongs to the user and isn't a run's start, resume or leftovers | that step, word for word |
| `spec` | phase `drafting`, files missing | finish the spec |
| `refused` | another mode owns it, and `ow_check` gives 1 or 2 | the reasons |
| `start` | the asked mode owns it and its run is prepared | the user's start command |
| `resume` | the asked mode owns it and its run is stopped | the user's resume command |
| `plan` | attended, phase `approved` | the planner |
| `work` | attended, any later phase before the hand-off | the view's step |
| `prep` | hawthorne, phase `approved` or later | `/hawthorne prep <slug>` |

- The approval row comes from the view (`drafting` with all three files is the user's step), so R7 has one source.
- A phase that isn't in the known list exits 2. It never falls through to `work`.
- `ow_check` needs the ship branch and the start branch: both are worked out as `set_task` (attended) and `cmd_init` (hawthorne) do now. If
  that code can't be called as it is, the planner moves it into `lib/owner.sh` without changing its messages.
- A spec that a prepared or stopped run of another mode still covers isn't a conflict in S3. `route` names that run in a note (B-328).
- Attended work on a spec that a `moab` stage owns goes through `ow_check` like any other change of mode.

### Steps for a campaign

| step | when |
|---|---|
| `new` | no `campaign.md` and no state |
| `plan` | `campaign.md` without state |
| `working` | a stage is running |
| `yours` | waiting on `moab approve`, `moab start` or `moab resume` |
| `checkin` | a check-in is due, or a stage is left and none is prepared |
| `close` | every stage finished |
| `done` | archived |

A spec's slug with no `campaign.md` gives `new`, with a note that it is a spec and that a campaign needs its own name.

## The five texts (the user's edits)

The planner turns these into one patch a text, with the ten sums, tried on a prototype on S4's text. Wording may change there; what each says
may not. No `description:` line changes.

**`skills/ship/SKILL.md`**: the title takes `<ask | spec slug>`, and a **Front door** paragraph comes before **Briefs**:

> **Front door.** With a slug, run `kit-status route attended <slug>` and do the step it prints. `new`: ask whether it's a new spec or a
> typing mistake. `yours`: give the user that step and stop. `refused`: show the reasons and stop. With an ask in plain words, agree a slug
> with the user, then write the spec as /{{SKILL_SPEC}} says. Never put the ask on a command line. When the spec is written, stop for the user's
> approval. After it, go on here. If the context is getting full, suggest `/clear` and `/{{SKILL_SHIP}} <slug>`: the files hold the state.

**`skills/hawthorne/SKILL.md`**: a short `/hawthorne <ask | slug...>` section before `prep`, saying the same for `route hawthorne`, and that `prep`,
`run`, `resume` and `report` as the first word are those phases. In `prep` step 3, `kit-status estimate <slug>` for each spec before the budget
question. `follow-up` in the campaign paragraph's `moab journal … add` line.

**`skills/moab/SKILL.md`**: the same for `/moab <goal | campaign>` with `route moab`. A goal becomes a campaign name agreed with the user, then
`plan`. In `plan` step 2, the estimate of each spec that has a plan sets the number of stages. `follow-up` in the night's stage section.

**`agents/planner.md`**, the last step: after `phase planned` passes, run `kit-status estimate <slug>` and report the mode it recommends, its reason and
its basis line, or "too little history". The planner never picks the mode.

**`skills/verify/SKILL.md`**: one row in the mode table for `{{VERIFY_CMD}} ratchet`.

## Failure modes

- **A lead skips `route`.** Nothing stops it. The scripts that start work still refuse on their own: `hawthorne init`, `set … start` and preflight.
- **An ask that looks like a slug** (one word): `route` says `new`, and the lead asks (R13).
- **State changes between `route` and the work.** The writers check again, under their lock, as today.
- **An older `kit-status` on PATH** has no `route`: usage error, exit 2, and the lead falls back to `kit-status <slug>`. The text says so.
- **The night's own tools are the installed 0.9.1**, so only the tests exercise `route`.

## Security and privacy

- The ask never reaches a shell (R11). Names pass `check_slug` before any path is built from them.
- No guard, hook, overlay, run loop or decision floor changes, so no task is marked "+1 review".

No formal model: `route` is a pure function of state that is already modelled by S3's property test, and R7 and R8 walk the
combinations. No production action.
