# Sales summary: plan

Three small tasks, run one after another. No open questions, and nothing needs a production action.

## Needs attention

- **e2e: no framework chosen.** `kit-info slots e2e` reports the slot unfilled, and `kit-status decision list repo`
  has no decision on it. The journey this spec adds is running `summary <file>` on a day's sales file. No e2e task is
  planned; T3's test runs `summary` on real files, through all the functions. The repo-level brief isn't filed yet,
  because this planning run was limited to writing plan.md. The lead files it.

## Why the tasks are serial

T1 and T2 have independent code, but tasks.md gives each its own row in README.md, and parallel tasks can't share a
file. So T2 waits for T1. T3 needs both in any case.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M1 | `valid_rows`, its tests and its README row |
| T2 | S | T1 | M1 | `total_by_region`, its tests and its README row |
| T3 | S | T1,T2 | M1 | `summary`, its tests and its README row |

Each task has two steps under the same id: mw-test-writer first, then mw-implementer. The test step is proved by its
new test failing because the function doesn't exist yet; `mock-verify fast` is red until the implementer finishes.
`checks.sh` picks up new `tests/test-*.sh` files by itself.

## T1: `valid_rows`

- **satisfies:** R1, R2, R3, R7 (its row)
- **owns, test step:** `tests/test-rows.sh`
- **owns, implement step:** `lib/rows.sh`, `README.md`
- **deps:** none
- **verify:** `mock-verify fast`, with `ok - tests/test-rows.sh` in its output; and `grep -F 'lib/rows.sh' README.md`
- **risk:** low. New file, no existing callers.
- **tests cover:** valid rows printed unchanged and in order; rows with two and four fields left out; third field empty,
  `abc` or `1.5` left out; `2 rows skipped` on stderr and not on stdout; nothing on stderr when no row is left out.
- **notes:** a whole number is digits only; negative amounts would be refunds, which are out of scope. The spec doesn't
  give the wording for one skipped row, so use a two-row case and don't pin the singular.

## T2: `total_by_region`

- **satisfies:** R4, R7 (its row)
- **owns, test step:** `tests/test-totals.sh`
- **owns, implement step:** `lib/totals.sh`, `README.md`
- **deps:** T1 (shares `README.md`; no code dependency)
- **verify:** `mock-verify fast`, with `ok - tests/test-totals.sh` in its output; and `grep -F 'lib/totals.sh' README.md`
- **risk:** low. New file, no existing callers.
- **tests cover:** several rows of one region summed; regions given out of order come out sorted; output is
  `region,cents`; empty input prints nothing; a total above 2147483647 prints as plain digits.
- **notes:** awk's `for (k in a)` order is unspecified, so sort explicitly. Some awks print large sums in exponent form
  with plain `print`; format the number. Sort order for mixed-case names depends on the locale and the spec doesn't
  settle it, so test with lowercase names.

## T3: `summary`

- **satisfies:** R5, R6, R7 (its row)
- **owns, test step:** `tests/test-summary.sh`
- **owns, implement step:** `lib/summary.sh`, `README.md`
- **deps:** T1, T2
- **verify:** `mock-verify fast`, with `ok - tests/test-summary.sh` in its output; and `grep -F 'lib/summary.sh' README.md`
- **risk:** low. Uses `format_cents` from `lib/money.sh` without changing it.
- **tests cover:** a file with several regions and some invalid rows prints lines like `north 12.50`, sorted, with the
  invalid rows not counted; a region name containing a space; a missing file gives empty stdout and status 2;
  sourcing `lib/summary.sh` from another directory works.
- **notes:** check for the file before the pipeline, because a pipeline returns only its last command's status. Source
  the sibling files relative to `BASH_SOURCE`, not the caller's directory. Create test files under `mktemp -d` and
  remove them.

## Requirement coverage

| requirement | task |
|---|---|
| R1, R2, R3 | T1 |
| R4 | T2 |
| R5, R6 | T3 |
| R7 | T1, T2, T3 (one row each) |

## DAG

```mermaid
graph LR
  T1[T1 valid_rows] --> T2[T2 total_by_region]
  T1 --> T3[T3 summary]
  T2 --> T3
  T3 --> M1((M1))
```
