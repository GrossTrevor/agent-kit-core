# core-0-10-0-owner: design

## The record

`.owner` in `.agent/status/<slug>.json`, absent until a mode takes the spec. The schema stays 1: an older `kit-status` ignores the
key and keeps it, because every write goes through `store_update`, which edits the JSON it read.

```
"owner": {"mode": "moab", "run": "20261227T200000Z", "campaign": "core-0-10-0", "stage": "S3",
          "branch": "ship/core-0-10-0-s3-core-0-10-0-owner", "since": "2026-12-27T20:00:00Z"}
```

History gets `{what: "owner", from: <mode or null>, to: <mode>}`. `auto_done` in `view.jq` reads a history entry's `to` as a phase
whatever its `what` is, so it must skip `owner` entries.

## Who writes it

| mode | when | where in the code |
|---|---|---|
| attended | the first `set <slug> task <id> start` outside a run | `set_task`, `lib/status/write.sh` |
| hawthorne, moab | `hawthorne init`, after the run file exists | `cmd_init`, `lib/hawthorne/run.sh` |

- "Outside a run" means that `HAWTHORNE_RUN` is unset and the caller isn't `hw_kit`. `hw_kit` marks its calls with one internal
  variable. That variable is a hint, as `CLAUDECODE` is, not a boundary: setting it by hand only skips a claim.
- There is no new public verb (R16). Init needs an internal entry into `write.sh`. The planner picks its form; it isn't in
  `--help`, and it refuses unless `hw_kit` calls it.
- Init covers several specs. It checks all of them first and writes after, so a refusal changes nothing. If a write fails
  midway, init puts back the records it had changed and removes the run file and `current` (R6).
- Moab writes nothing itself. A stage is a Hawthorne run with a campaign, so init knows it.

## State machine

The stored part is only "who took it last". A run's state is read from `.agent/hawthorne/run-<id>.json` on every call:

| state | how it's read |
|---|---|
| live | `finished_at` is null, a segment has started or time has been used or it was resumed, `current` names it, and its supervisor is alive (`hw_alive`'s rule) |
| prepared | not live, not finished, nothing used, and `current` names this run |
| stopped | finished with `stop_reason` "stopped", or begun and unfinished with its supervisor dead (D-6 A) |
| finished | finished with any other reason |
| gone | no file, or prepared but no longer the current run |

A file that exists but can't be parsed is "unknown": R7 shows 0.9.1's next step, and R9 refuses. The refusal
for a live run names `hawthorne stop`, or `moab stop <campaign>`, which settles it.

Changes of owner: any mode to any other through the check below; the same mode again needs no check beyond what init does today.

## The shared check

One function in a new `lib/owner.sh`, sourced by `kit-status` and `hawthorne`, so the two can't disagree. It takes the slug, the new
mode and the start branch, prints one reason a line, and exits 0 (clear), 1 (conflict) or 2 (couldn't tell, which callers treat as
a conflict).

1. **Live run:** the owner's run by the table above.
2. **Done but unmerged:** `hw_unmerged_done`'s rule (`git_holds`, `hw_recorded`), moved here with its messages unchanged. Init keeps
   calling it for every spec, with or without a change of mode, as today.
3. **In progress in a worktree:** for each `in_progress` task, a linked worktree matches when
   - its branch is the one recorded for the task, and has commits the start doesn't, or uncommitted changes; or
   - with no branch recorded (the attended skill records one only at `done`), it holds a commit that isn't in the start or the
     base, whose subject is `<type>(<task id>)`, made after the task started. The time bound matters: old worktrees with
     another spec's `feat(T2)` are common here.

The start branch is the spec's ship branch if it exists, else `--from`, else the base, as init works it out now. For the attended
mode it is `<BRANCH_PREFIX><slug>`, else the base.

Lists are captured before the loops that read them, and a failed `git worktree list` or `find` is exit 2 (AGENTS.md, Traps).

## Reading a stage's files

One helper in `store.sh` answers "which branch holds this spec": the owner's branch if it exists, else `$PREFIX$1`. A
second one, `ship_of` moved from `check.sh`, adds the run file; only `--check` and `cmd_handoff` call it (D-4 A). `spec_cat`, `ship_elsewhere`, `spec_exists_anywhere`, `dec_write_guard`, `path_of`, `view_json`'s git block and
`cmd_handoff` use it in place of `$PREFIX$1`. Its answer is cached per slug for one call, because `view_json` asks often.

An effect to know: while a stage is unmerged, a brief for its spec is filed on the stage branch. The guard's message names it.

## The next step

`view_json` passes `view.jq` the owner and its run state. `next_action` is computed as today, then an owner step replaces it:
- always while a run is live;
- otherwise only when today's answer has `owner: "agent"`, as R7 lists.

## The review

- `hawthorne next` adds `review` to its `spec` action, from `hw_review_path`, when the spec is complete and its ship branch isn't
  `<prefix><slug>` (D-7 B). A locked test compares the output for a plain branch byte for byte, so that stays as it is.
- `cmd_spec` (`run.sh`) records the path in the run file's top-level `reviews_missing`, by slug, when a whole spec has no review. The
  report's "Needs you" prints an item for it. "Nothing is parked." stays when nothing is, since a missing review isn't a parked task.

## Failure modes
- **A lead forgets the hand-off:** nothing to forget; the scripts record it.
- **An attended session starts a task while a run is live:** refused, with the run's name. Tonight it would silently share the spec.
- **Planning in an attended session before any task starts** isn't claimed (D-1 A). A run can take the spec then, as today.
- **A squash-merged task branch** counts as merged, by `git_holds`.

No hosted service and no production action. Authorization doesn't change: the user's commands keep their refusals.

A formal model isn't worth it. The states are few, one lock covers the writes, and R11's property test walks the combinations.
