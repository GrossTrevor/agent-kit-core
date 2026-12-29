# core-0-10-0-modes: release notes

One front door for each run mode (IB-8 phase 2, B-25), with B-230, B-91 and B-269. Built from requirements.md
(R1-R24), plan.md's "Defaults taken", D-1 A, D-2 A and the code on the stage branch. The release's own CHANGELOG.md,
VERSION and MIGRATION.md text is S10's.

## CHANGELOG lines

**New: one command for each mode takes an ask or a name (R10 to R15)**
- `/overstreet`, `/hawthorne` and `/moab` each take an ask in plain words or a name. With an ask, the lead agrees a name
  with the user first. The texts tell it never to put the ask's words on a command line.
- A name with no spec or campaign is asked about before anything is written.
- The older forms keep working: `/overstreet <slug>`, `/spec`, `/hawthorne prep|run|resume|report` and
  `/moab plan|checkin|status|stop|resume|close`.

**New: `kit-status route attended|hawthorne|moab <name>... [--json]` (R1 to R9)**
- It prints each name's next step in that mode, with the command or action that does it. It only reads.
- `attended` takes one spec, `hawthorne` one or more, `moab` one campaign.
- It exits 0 when each name got a step, `new` and `refused` included, and 2 for wrong usage or state it can't read.

**The estimate where a mode is picked (R16, R17, B-230)**
- The planner ends by running `kit-status estimate <slug>` and reporting the recommended mode.
- `/hawthorne prep` shows the estimate before it asks for the time budget, and `/moab plan` uses it to propose the number
  of stages. The user confirms the numbers.

**Two texts caught up with the code (R18, R19)**
- The `verify` skill lists `agent-verify ratchet` (B-91).
- The `hawthorne` and `moab` skills name `follow-up` among the journal's kinds (B-269).

## MIGRATION text

- No new adapter key, no changed default, and no added or renamed skill or agent.
- One new `kit-status` verb, `route`, in a new file a kit gets with the release, `lib/status/route.sh`.
- `kit-status --help` is one line longer, and its range in AGENTS.md moved to `2,46`.

## The user's five text commits (R20)

To drop one, revert its commit and delete its one test file in the same commit. Apart from that, plan.md ("The five
texts") says that reverting the hawthorne text alone conflicts in the fixture, and gives the way round it. No revert was
tried on the built branch.

| text | commit | test file to delete with it |
|---|---|---|
| `skills/ship/SKILL.md` | `0ad4b81` | `tests/test-modes-text-ship-0-10-0.sh` |
| `skills/hawthorne/SKILL.md` | `3f6d789` | `tests/test-modes-text-hawthorne-0-10-0.sh` |
| `skills/moab/SKILL.md` | `ec6518b` | `tests/test-modes-text-moab-0-10-0.sh` |
| `agents/planner.md` | `3d6386f` | `tests/test-modes-text-planner-0-10-0.sh` |
| `skills/verify/SKILL.md` | `c126eea` | `tests/test-modes-text-verify-0-10-0.sh` |

Each commit holds its own sums in `tests/fixtures/render-0.4.0.sha256`.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-status-route-0-10-0.sh`, `tests/test-status-route-prop-0-10-0.sh`,
  `tests/test-status-route-moab-0-10-0.sh`, `tests/test-modes-text-ship-0-10-0.sh`,
  `tests/test-modes-text-hawthorne-0-10-0.sh`, `tests/test-modes-text-moab-0-10-0.sh`,
  `tests/test-modes-text-planner-0-10-0.sh`, `tests/test-modes-text-verify-0-10-0.sh`,
  `tests/test-status-route-review-r1-0-10-0.sh` and `tests/test-status-route-review-r2-0-10-0.sh`.
- The user's locked edit: `tests/fixtures/render-0.4.0.sha256`, in the five commits above.

No mock changed.

## Known limits

- A lead can skip `route`. The scripts that start work still refuse by themselves.
- A prepared or stopped run of another mode is noted only when it is the spec's recorded run or the current one. An older
  stopped run isn't noted.
- A kit on 0.9.1 has no `route`. The texts then fall back to `kit-status <slug>`, and `/moab` to
  `moab status <campaign>`.
- `route` refuses an unreadable `decisions.md`, review, evidence or spec file, also a damaged one that the step wouldn't
  need (B-372). The other `kit-status` screens still read an unreadable `decisions.md` as no open decisions, and an
  unreadable review or spec file as absent (B-369).
- With a `SPECS_DIR` that starts with a slash, `route` looks at the file system's root. In a workspace it can then miss
  an unreadable `decisions.md`; in a single repo it refuses every tracked spec that isn't closed (B-368).
- When `.agent/hawthorne/current` is missing while a run is live, `route` and `kit-status <slug>` offer to resume it (B-371).
- Nothing here was measured by a sweep.
