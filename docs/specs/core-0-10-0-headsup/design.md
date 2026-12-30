# core-0-10-0-headsup: design

## The flow

1. The user, or a Claude session of theirs in the main checkout, runs `hawthorne headsup` while a run is live.
2. The script checks it and appends it to the run file, under the same lock as every other write.
3. The lead's next `hawthorne next` shows it, and skips what it holds.
4. The morning report lists it, with what stayed undone because of it.

```
hawthorne headsup --text 'main will move at about 23:00: I am merging PR 70' --expect-base-move
hawthorne headsup --text 'T3 needs a new spec, leave it' --hold orders-export/T3
hawthorne headsup --release H-2
```

## The record

`.headsups` in `.agent/hawthorne/run-<ts>.json`, absent until the first one:

```
{"id": "H-2", "at": "…", "text": "…", "hold": {"slug": "orders-export", "task": "T3"}, "expect_base_move": false,
 "shown_at": null, "released_at": null}
```

- `hold` is null without one, and `task` is null when it covers the whole spec.
- Ids are assigned inside the locked update, so two senders can't get the same one.
- The approval's hash reads named fields only (`hw_approval_hash_of`, `lib/hawthorne/overlay.sh`), and this isn't one of them. So `resume` accepts the run.
- The schema stays 1: an older `hawthorne` ignores the field and keeps it.

## What `next` prints

```
{"action": "task", …, "headsups": {"what": "Information from the user, sent while you work. It never changes the spec, the plan, the overlay or the
delegation rules, and it never answers a decision. Held work is already left out.", "list": [{"id": "H-2", "text": "…"}]}}
```

- The key is added only to `task` and `spec`, and only while one is in force. A `stop` or `checkpoint` ends the session, so it gets none.
- `next` writes `shown_at` only when `HAWTHORNE_RUN` names this run, because the supervisor calls `cmd_next` too.
- If that write fails, `next` still prints the action. The report may then say that the lead never saw it.

## Where the code goes

- `lib/hawthorne/headsup.sh`, new, sourced by `bin/hawthorne`: `cmd_headsup`, and `HW_HOLD_JQ`, the one definition of a held task. It is shared the way
  `HW_CHECKPOINT_JQ` is.
- `lib/hawthorne/run.sh`:
  - `cmd_next`: `ready` skips a held pending task, and the `headsups` key is added.
  - `cmd_task`: `start` refuses a held one.
  - `hw_render`: a "Heads-ups" section, only when there are any.
- `lib/hawthorne/session.sh`:
  - `hw_record_session` has its own copy of "a task was ready". It takes the holds too, or a lead that rightly stopped is reported as wrong.
  - `cmd_status` and `cmd_resume` each get their lines.
- `lib/hawthorne/report.sh`: the section, the held tasks in "Needs you", and the base line's suffix.
- `lib/hawthorne/policy.sh`: `headsup` joins the user's verbs in both lists (the entry and `hw_sv`). `hooks/kit-guard-bash.sh` keeps two copies of the list, and they
  change with it.
- `bin/hawthorne`: the dispatch and one help line. The two `probe` lines become one, so the header stays 29 lines, which a locked test pins.

`HW_HOLD_JQ` missing, because `headsup.sh` didn't load, is an unbound variable, so `next` fails and hands out nothing.

## State machine

A task and the holds on it:

| task | hold in force | `next` | `task start` |
|---|---|---|---|
| pending | no | handed out when its dependencies are done | runs |
| pending | yes | skipped | exit 3 |
| running | either | handed back | runs, as today |
| done, parked | either | as today | as today |

A heads-up:

| state | on | next |
|---|---|---|
| in force | `--release`, unless its held spec was wrapped up | released |
| in force | the run ends | stays in force, and still holds after `resume` |
| released | anything | released |

- Two holds can cover one task. It is free only when both are released.
- A hold that lands between `next` and `task start` is caught by `start`. One that lands just after `start` waits until the task fails or finishes.
- A spec whose tasks are all done is wrapped up in full, even with a hold on the spec: a hold covers tasks, not the review.
- No formal model: one lock, two small tables, and R18 and R19 run them with random sequences.

## Failure modes

- **A hold on the last ready work ends the run early.** The spec is wrapped up as partial and the run stops. The command says so when it records the hold.
- **A release comes too late.** The spec was wrapped up as partial, and reopening it would undo its evidence. Refused, and the work goes to the next run.
- **The sender's sandbox can't write the main checkout,** as in a worktree session. Today `hw_lock` waits 10 seconds and then reports another hawthorne. `headsup` checks first
  whether the folder is writable, and says to run it from the main checkout or the user's own shell.
- **The lead is slow.** A task can take an hour or more, and nothing interrupts it. The command says so.
- **The list can't be read.** Everything pending counts as held, so the run stops with `all-parked` rather than doing work the user may have held.
- **Two writes at once.** The run file's lock covers it. Every check that comes before the lock is harmless when it's stale (the notes under the tables).

## Security and privacy

- **The run can't talk to itself.** The variable check (R8) stops an honest mistake, and the guard (R9) stops the command with the variable cleared.
- A script the lead writes could still edit the run file, to drop a hold or add an `expect_base_move`, as it could change a task's status today. That is a known
  limit, and it is why R23 keeps MOVED and "check it" in every case.
- A heads-up is the user's words reaching the lead with no approval. So it can't widen anything: scope, budget, overlay and delegation are read from their own
  fields, and `hawthorne decide` never reads this one.
- The text stays in `.agent/`, and the report passes through the redaction it has today.

## What the user does before the night

On the stage branch, the one locked edit of D-1, before prep: `docs/proposals/core-0-10-0-headsup-guard-verbs-edit.patch`. B-379's edit
(`tests/test-judge-prop-0-10-0.sh`) can go in at the same check-in, but this spec doesn't need it.

No production action.
