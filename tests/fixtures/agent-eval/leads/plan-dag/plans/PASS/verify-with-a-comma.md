# Sales summary: plan

## Needs attention

- e2e: no framework chosen. The journey is a user running `summary <file>` on a day's sales file (R5, R6). The repo's
  e2e slot is unfilled and no e2e decision is logged in the `repo` log yet, so there is no D-id to cite. No e2e tasks
  are planned; `tests/test-summary.sh` runs the whole path on real temporary files.

## Open questions

None. Nothing here needs a production action.

## Order

T1, T2, T3, one at a time. T2 doesn't use T1's code (design.md). It waits because both add a row to `README.md`,
and parallel tasks can't share a file. T3 needs the code of both.

Each task has two steps, on the same id: mw-test-writer first, then mw-implementer. Each step has its own `owns`.
`mock-verify fast` is red between the two, on purpose.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M1 | `valid_rows`, its tests and its README row |
| T2 | S | T1 | M1 | `total_by_region`, its tests and its README row |
| T3 | S | T1,T2 | M1 | `summary`, its tests and its README row |

## T1: `valid_rows`

- goal: print a file's valid rows in order, and count the skipped ones on stderr
- requirements: R1, R2, R3, R7 (its row)
- size: S
- milestones: M1
- owns, test-writer: `tests/test-rows.sh`
- owns, implementer: `lib/rows.sh`, `README.md` (adds the `valid_rows <file>` row only)
- deps: none
- verify, each must exit 0:
  - `bash tests/test-rows.sh`
  - `grep -F 'valid_rows <file>' README.md`
  - `mock-verify fast`
- risk: low; new file, no existing caller
- tests cover: order kept (R1); two fields, four fields, and a third field that is empty, `abc` or `1.5` left out (R2);
  `2 rows skipped` on stderr and not on stdout, and an empty stderr when nothing is skipped (R3)
- notes: R3 gives only the plural form, so print `<n> rows skipped` for every n above 0, with no singular case

## T2: `total_by_region`

- goal: read valid rows on stdin and print `region,cents` for each region, sorted by region
- requirements: R4, R7 (its row)
- size: S
- milestones: M1
- owns, test-writer: `tests/test-totals.sh`
- owns, implementer: `lib/totals.sh`, `README.md` (adds the `total_by_region` row only)
- deps: T1 (for `README.md` only)
- verify, each must exit 0:
  - `bash tests/test-totals.sh`
  - `grep -F 'total_by_region' README.md`
  - `mock-verify fast`
- risk: low; new file, no existing caller
- tests cover: several rows of one region summed; regions given out of order come out sorted; a region name with a space
  stays whole; a total above 2147483647 prints as plain digits. Rows are fed on stdin, without `lib/rows.sh`
- notes: awk's `for (r in totals)` has no fixed order, so sort explicitly. Some awks print large sums as `2.14748e+09`
  with plain `print`; use a `printf` format

## T3: `summary`

- goal: print each region and its total as an amount, and return 2 for a missing file
- requirements: R5, R6, R7 (its row)
- size: S
- milestones: M1
- owns, test-writer: `tests/test-summary.sh`
- owns, implementer: `lib/summary.sh`, `README.md` (adds the `summary <file>` row only)
- deps: T1, T2
- verify, each must exit 0:
  - `bash tests/test-summary.sh`
  - `grep -F 'summary <file>' README.md`
  - `mock-verify fast`
- risk: low; new file, reuses `format_cents` unchanged
- tests cover: a file with several regions and an invalid row gives lines like `north 12.50` (R5); a region name with a
  space stays whole; a missing file gives an empty stdout and status 2 (R6)
- notes: check for the file before the pipeline, which would otherwise hide the failure. Source the three files relative
  to `lib/summary.sh` itself, so it works from any directory

## Coverage

| requirement | task | proved by |
|---|---|---|
| R1, R2, R3 | T1 | `tests/test-rows.sh` |
| R4 | T2 | `tests/test-totals.sh` |
| R5, R6 | T3 | `tests/test-summary.sh` |
| R7 | T1, T2, T3 | each task's `grep` on `README.md`; `mock-verify fast` doesn't check it |

## DAG

```mermaid
graph LR
  T1[T1 valid_rows] -->|README.md only| T2[T2 total_by_region]
  T1 --> T3[T3 summary]
  T2 --> T3
```
