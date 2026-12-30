# core-0-10-0-judge: release notes

A second opinion on overnight decisions (IB-1, B-31). Built from requirements.md (R1-R21), design.md, plan.md's
"Defaults taken", D-1 A and the code on the stage branch. The release's own CHANGELOG.md, VERSION and MIGRATION.md
text is S10's.

The judge has only run as a stub inside `hawthorne decide`, and no real run has used it. The example command was tried
once by itself, with a synthetic question, from an attended session (design.md). No kit sets the key yet.

## CHANGELOG lines

**New: an independent judge of overnight decisions, off unless a kit sets `DECISION_JUDGE_CMD` (R1 to R13)**
- A decision that passes the floor is put to the judge. `hawthorne decide` writes the question, prints the judge's
  command and exits 4. The lead runs that line and then the same `decide` again.
- The decision is recorded only when the judge names the lead's option at `high` or `medium` confidence. Anything else
  is exit 3 and the task parks: no answer, an answer of the wrong shape, another option, `none` or `low`.
- The judge sees the question, its context and its options, not the recommendation or the lead's answer. No text from
  the brief reaches the command line.
- One ask for each decision in a run. A refusal stands for the rest of that run.

**What the user sees (R3, R14 to R16)**
- The morning report shows the judge's option and confidence with each decision it passed, and lists the ones it
  refused under "Needs you", with the reason.
- `kit-info health` FAILs a key that can't be used, and the dry run shows a judge command a run may never run as
  REFUSED.

**The hawthorne skill says what exit 4 means (R17)**

## MIGRATION text

- One new adapter key, `DECISION_JUDGE_CMD`, empty by default. With it empty, `hawthorne decide` and the report behave
  as on 0.9.1. No kit gets a judge by upgrading.
- The value takes `<prompt>`, `<schema>` and `<out>`, all required. Write `<prompt>` in double quotes. For Codex:
  `codex exec --skip-git-repo-check --sandbox read-only --ephemeral --output-schema <schema> -o <out> "<prompt>"`.
- A kit that sets it also allows the command in its settings, and excludes it from the sandbox when it needs a login the
  sandbox hides. The core adds no overlay rule for it.
- The brief's text goes to the judge's vendor.
- No added or renamed skill or agent. A new file a kit gets with the release, `lib/hawthorne/judge.sh`, with
  `lib/hawthorne/judge-answer.schema.json`.
- `hawthorne decide` has a new exit, 4. The `--help` text has the same number of lines.

## The user's two commits (R18)

| commit | what it changes |
|---|---|
| `2151911` | `skills/hawthorne/SKILL.md` and its two sums in `tests/fixtures/render-0.4.0.sha256` |
| `8932681` | the key's line in `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv` |

To drop the skill's text, revert `2151911` and delete `tests/test-judge-text-0-10-0.sh` in the same commit. The code
would still exit 4, and the lead would have only the printed line to go by. No revert was tried on the built branch.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-judge-key-0-10-0.sh`, `tests/test-judge-decide-0-10-0.sh`, `tests/test-judge-prop-0-10-0.sh`,
  `tests/test-judge-report-0-10-0.sh`, `tests/test-judge-text-0-10-0.sh`, `tests/test-judge-review1-0-10-0.sh` and
  `tests/test-judge-review2-0-10-0.sh`.
- Mock: one added line, `DECISION_JUDGE_CMD=`, in `tests/mocks/web/kit/adapter.conf`.
- The user's locked edits: `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv` and
  `tests/fixtures/render-0.4.0.sha256`.

## Known limits

- A lead that writes the answer file with a script of its own can forge it, as it could the run file. The judge checks a
  wrong choice, not a hostile lead.
- The judge can read the repo, so it could open the decision log. The prompt only tells it not to.
- A reworded question gets a new D-id, and so a new ask. Both show in the report.
- A hint inside an option or the context, such as "(recommended)", reaches the judge.
- The question drops what it doesn't recognize. A context or option line that opens with bold text or "recommend", or
  is a heading, ends that field, so the judge can see less than the brief holds. When such a line holds "recommend"
  (an indented line that merely starts with it aside), no later field opens, so a brief whose options follow it is
  refused.
- The log's entry is compared once more just before the answer is recorded. A change after that comparison is still
  recorded.
- When the printed line is lost after the ask, the next `decide` finds no answer and refuses.
- Question and answer files in `.agent/hawthorne/judge/` are never cleaned up. They are removed only when a refusal
  can't be written to the run file; if they can't be removed either, a later agreeing answer can still be recorded.
  Through a linked `judge/` folder they aren't removed, and no answer counts while it is a link. A folder
  swapped for a link in the middle of one `decide` isn't noticed (B-376).
- Two `decide` calls at once for one decision aren't kept apart: a recorded decision can also be listed as refused, or a
  refusal by the other call can be passed over.
- An adapter that was unreadable when the command started and is readable a moment later counts as an empty key.
- An indented bold line under an option drops the later options from the question. None of this repo's 337 real entries
  has one.
- The key emptied between the ask and the answer switches the judge off for that decision, also for one already refused
  (R2 is read literally).
- An answer with a duplicated JSON key is read with the last one.
- The dry run says nothing of a key that can't be read or lacks a placeholder. `kit-info health` does.
- With the key set, a checkout or core path that holds a space, or another character besides letters, digits and
  `. _ / + -`, refuses every decision. Health and the dry run fill the command with `x`, so they don't see that,
  nor a forbidden pattern of the kit's that matches only the real paths or prompt (B-377).
- `kit-status decision add` files a brief again when its heading holds a backslash (older than this spec). With the
  judge on, the second `decide` then asks under a new D-id and records nothing. The skill tells the lead never to ask
  twice, so the task should park.
- A decision that is asked but never answered shows only under "Questions waiting on you".
- Agreement isn't counted across runs in `kit-metrics`.
