# core-0-10-0-briefs: design

## The brief

`templates/agent-brief.md`, printed as it is by `kit-info brief template`:

```
# Brief: <task id and agent>

## Objective
<what is true when this is done, in one or two sentences, with the requirement ids>

## Read
<the files and sections to read first, by path and heading; and what not to read>

## Owns
<the exact files it may create or change; everything else is off-limits>

## Verify
<the exact commands that prove it, and which slow ones are left to the lead>

## Stop when
<what ends the work early: a change outside Owns, a locked test, a refused command, an unclear spec; and where to write it down>

## Report
<what the final message holds, in order: the verify summary line, what changed, what is unsure, what to review first>
```

- A placeholder is a line that starts with `<` and ends with `>` and is one of the template's own lines. The check compares whole
  lines with the template it ships with, so `<slug>` or an HTML tag in a real brief isn't a problem.
- Headings match without regard to case, after trimming trailing blanks. Other headings may appear anywhere: a level 2 heading that isn't one of
  the six ends the part before it.
- A reviewer's or planner's brief uses the same six parts. `Owns` then names the one file it writes.

## The check

A new `lib/brief.sh`, sourced only by `kit-info brief`, so no hook pays for it. One awk pass over the file prints a line for each problem:

| problem | line |
|---|---|
| missing | `Verify: missing` |
| twice | `Verify: appears twice` |
| blank | `Verify: empty` |
| the template's line | `Verify: still the template's placeholder` |

- The names in the output come from the script's own list, never from the file, so a brief can't put text into the output (R7).
- Exit codes follow `kit-info result-check`: 0, 1 for problems, 2 for a file that can't be read or a usage error.
- The awk's own exit status is checked before its output is trusted, and the script expects a closing sentinel line from it. No sentinel
  means exit 2: a killed or failed awk must not read as "no problems" (AGENTS.md, Traps).
- An unclosed fence runs to the end of the file, so the parts after it read as missing.

`kit-info --help` gains two lines, and its `sed` range moves with them (AGENTS.md).

## The pinned source flag

In `lib/plan-pins.sh`, beside `pp_unflagged`:

- `pp_sum_files <repo> <cfgroot>`: the locked files on the base that hold at least one `<64 hex>  <name>` line. It lists with
  `git grep -lzE` on the base ref and keeps those `kit_protected_test` matches. `git grep` exits 1 for "none" and more for an
  error, so the two are told apart.
- `pp_unflagged_sources <slug> <plan> <root> <cfgroot> "<ids>"`: `task<TAB>source<TAB>locked file` for each owned path that such a line
  names and no row pins. An owned glob is matched against the names, as a glob, never by the shell.
- `hawthorne questions` gets the section `<slug>: tasks that own a file whose sum a locked file holds, not pinned`.
- `kit-status --check` gets the note `<task> owns <source>, whose sum in <locked file> plan.md doesn't pin`.
- The existing section and note keep their words: `tests/test-plan-pins-flag.sh` pins them.

The rule for what a sum line names is the guard's (`hooks/kit-guard-tests.sh`, `kt_bounded`). The two must agree, and a test
compares them on the same lines.

## The three texts (the user's edits)

The planner turns these into one patch a text, with the six sums, tried on a prototype. Wording may change there; what each says may not.

**`agents/planner.md`**, after the `## Task index` rule:

> - When a task must change an existing test, fixture or snapshot, or a file whose sum one of them holds, add a `## Pinned locked
>   edits` table with exactly these columns, one row for each file and task. Leave it out when there is none.
>   ```
>   | file | task | change |
>   |---|---|---|
>   | tests/orders.test.ts | T2 | the two cases that expect the old total |
>   | tests/fixtures/sums.sha256 | T3 | sum lines: docs/api.md |
>   ```
>   A `change` that starts `sum lines:` lists source files, and opens only their sums. Name every row under `## Needs attention`
>   too: a night opens these files, so the user reads them first.

**`skills/ship/SKILL.md`**, in step 4, before the first agent starts, so it covers every later step:

> **Briefs.** Before each agent you start, here and below, write its brief to `.agent/tmp/brief-<task>-<agent>.md` with the Write tool.
> `kit-info brief template` prints the six parts. Run `kit-info brief check <file>` until it prints nothing. Then start the
> agent with the file's absolute path and nothing it has to guess: "Read <path> first; it is your whole brief."

**`skills/hawthorne/SKILL.md`**, in the loop's `task` step 3: the same three sentences, and "a review's or a fix round's agent too".

## Failure modes

- **A lead skips the check.** Nothing stops it (D-1 A). The sweep and the review of a night's briefs show it.
- **An agent in a worktree can't read the brief.** The path is absolute, in the main checkout, which agents read today for untracked
  specs. The night's own agents aren't a test of this: they run on the installed 0.9.1.
- **A repo with many sum files.** `git grep` runs once a call and only for plans with `owns` paths.

## Security and privacy

- A brief is untrusted text to the check: it is never sourced, expanded or printed.
- Nothing here changes a guard, a hook, the overlay or the run loop, so no task is marked "+1 review".

No formal model: there is no state. No production action.
