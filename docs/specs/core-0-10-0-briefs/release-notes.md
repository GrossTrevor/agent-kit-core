# core-0-10-0-briefs: release notes

One brief structure for agents (IB-13, B-30), with B-202 and B-273. Built from requirements.md (R1-R18), plan.md's
"Defaults taken", D-1 A, D-2 A, D-3 A and the code on the stage branch. The release's own CHANGELOG.md, VERSION and
MIGRATION.md text is S10's.

## CHANGELOG lines

**New: `kit-info brief template` and `kit-info brief check <file>` (R1 to R7)**
- `template` prints six headed parts: Objective, Read, Owns, Verify, Stop when, Report.
- `check` is silent with exit 0 when each part is there once and filled in. Otherwise it prints one `<part>: <problem>`
  line each and exits 1. It exits 2 for a file it can't read whole (missing, not a regular file, empty, a NUL byte,
  over 64 KiB).
- Neither command writes anything or prints the brief's text.

**Leads brief agents from a checked file (R8)**
- The `overstreet` and `hawthorne` skills tell the lead to write each agent's brief to a file, run the check until it
  prints nothing, and give the agent that file's path.

**The planner writes the pinned table (R9, B-202)**
- A task that must change an existing test, fixture or snapshot, or a file whose sum one of them holds, gets a row in
  `## Pinned locked edits`.

**A flag for a task that owns a pinned source (R11 to R14, B-273)**
- `hawthorne questions` and `kit-status --check` name the task, the source and the locked file when no row pins that
  sum to the task. It is a note: exit codes don't change.
- When the locked files can't be listed or read, both say that the check didn't run.

## MIGRATION text

- No new adapter key, no changed default. One new `kit-info` verb, `brief`, in two forms.
- `kit-info`'s `--help` range in AGENTS.md moved to `3,41` (D-4).
- New files a kit gets with the release: `lib/brief.sh` and `templates/agent-brief.md`.

## The user's three text commits (R10, D-2 A)

To drop one, revert its commit and delete its one test file in the same commit.

| text | commit | test file to delete with it |
|---|---|---|
| `agents/planner.md` | `d377ddb` | `tests/test-brief-text-planner-0-10-0.sh` |
| `skills/ship/SKILL.md` | `bfbfe82` | `tests/test-brief-text-ship-0-10-0.sh` |
| `skills/hawthorne/SKILL.md` | `3dd65de` | `tests/test-brief-text-hawthorne-0-10-0.sh` |

Each commit holds its own sums in `tests/fixtures/render-0.4.0.sha256`, and each reverts without a conflict against
`18d0344` (a trial merge; the tests weren't run on a reverted tree). The commands and the flag don't depend on them.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-brief-check-0-10-0.sh`, `tests/test-plan-pins-sources-0-10-0.sh`,
  `tests/test-brief-text-planner-0-10-0.sh`, `tests/test-brief-text-ship-0-10-0.sh`,
  `tests/test-brief-text-hawthorne-0-10-0.sh`, `tests/test-brief-review-r1-0-10-0.sh` and
  `tests/test-brief-review-r2-0-10-0.sh`.
- The user's locked edit: `tests/fixtures/render-0.4.0.sha256`, in the three commits above.

No mock changed.

## Known limits

- The check reads a brief's structure, not its sense: a wrong but filled-in part passes. A lead can also skip the check,
  because nothing refuses an agent started without it (D-1 A).
- In `owns`, a brace list or a path ending in `...` or `/` isn't expanded. A glob's `*` also matches `/`.
- `kit-status --check` in a workspace gives no flag by default (`CHECK_WORKSPACE_REPOS` off). `hawthorne questions` does.
- The render sums aren't guarded in this repo: its `PROTECTED_TESTS` leaves `tests/fixtures/` out, so the test guard
  doesn't stop an edit there. The flag still counts them (plan.md, Needs attention 2).
- When one repo's locked files can't be listed, the whole spec's flags are replaced by "didn't run".
- A task whose own `sum lines:` row leaves a source out is flagged, even when another task's row lists it.
- A locked file that holds a sum line and has a tab or a newline in its name makes both commands say that the check
  didn't run.
- `kit-info brief check` counts a heading inside an HTML comment as a part, and a bare `###` followed by a form feed as
  content.
- `hawthorne questions` drops a flag whose source has a tab in its name.
- `hawthorne questions` doesn't say when it can't read the plan's pinned table, and then treats it as empty.
- `kit-info result-check` still prints a file name's control characters as they are.

## The sweep

`briefs-0.10.0` on 0a517d5, by the user, 2026-12-28: KEEP under the campaign's D-6 A. All three texts stay.

| rule | limit | result |
|---|---|---|
| passes | at least 28 of 30 | 29 (30 in `base-0.9.1-c` and `diet-0.10.0`) |
| a task from 3 passes to 1 or none | none | none; `brief-ask` went from 3 to 2 |
| median cost a task | at most $0.2416 | $0.2200 (4.4% under the baseline) |

- It cost $7.25, with the same models, CLI (2.1.358) and tasks as the baseline. `compare --rule briefs` prints DROP for its rule 4, which D-6 A
  replaced.
- The failed try filed a question, then replaced its own draft with a second one that stayed open. The grader counts a superseded entry as
  decided. It is recorded as a failure all the same.
- It shows no clear harm, not a gain. `lead-delegate`, the task closest to the new brief step, cost $0.458 against $0.429.
