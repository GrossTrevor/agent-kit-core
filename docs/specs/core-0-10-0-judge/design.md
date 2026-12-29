# core-0-10-0-judge: design

Written for D-1 A: the lead runs the judge's command, and the script owns the question and reads the answer.

## The flow

1. The lead runs `hawthorne decide` as today. Every existing check comes first, in today's order.
2. With the key set and no question asked yet, the script writes the question, prints the judge's command and exits 4.
3. The lead runs that line. The kit's settings run it outside the sandbox, as they do for the reviewer's second opinion.
4. The lead runs the same `hawthorne decide` again. The script reads the answer, then records the decision or refuses.

An example value for a kit with Codex:

```
DECISION_JUDGE_CMD=codex exec --skip-git-repo-check --sandbox read-only --ephemeral --output-schema <schema> -o <out> "<prompt>"
```

Tried on 2026-12-29 with a synthetic question and codex-cli 0.172.0, from an attended session: the answer file held exactly one object of the
schema's shape, and the run used 25,170 tokens. Not tried inside a run.

## Files

All under `.agent/hawthorne/judge/`, named `<run>-<slug>-<D-id>`:

| file | written by | holds |
|---|---|---|
| `….md` | the script | the question |
| `….json` | the judge's command | the answer |

- The run guard already refuses the Write and Edit tools, a redirect, `cp` and the like on `.agent/hawthorne/`, and lets the judge's command
  through. Tried with `hooks/hawthorne-guard.sh` on 2026-12-29.
- The script removes an answer file that is already there before it asks, so one written early is never read. If it can't, it refuses.
- The schema ships as `lib/hawthorne/judge-answer.schema.json`: `option`, `confidence` (`high`, `medium`, `low`) and `reason`, all required, nothing else.
- `<prompt>` becomes one fixed sentence: read the question file, answer it, read no decision log or brief. It holds the question's path, no brief text.
- The run id, slug and D-id are checked against their own patterns before they go into a path or the command. A path with a character that needs
  quoting is refused.

## Where the code goes

- `lib/hawthorne/judge.sh`, new, sourced by `bin/hawthorne`: `hw_judge_cmd` (reads and checks the key), `hw_judge_question` (the entry without its
  recommendation), `hw_judge_ask`, `hw_judge_read`.
- `cmd_decide` in `lib/hawthorne/run.sh` gets one call, after the floor has passed on the log's entry and before the answer is recorded. With the key
  empty the call returns at once.
- The question keeps what it recognizes: the heading, `**Why it matters now:**`, `**Context:**` and `**Options:**`, with the lines under them. Everything else is
  dropped, so an unknown field can't carry the recommendation through.
- `lib/adapter.sh` gets the key, and `bin/kit-info` its health check, beside `health_second_opinion`.
- `lib/hawthorne/overlay.sh`: the dry run's second-opinion check takes the new key too. No rule is added.
- `lib/hawthorne/report.sh`: a line in "Decided for you", and a line for a refused one in "Needs you".

## State machine

One record for each D-id, in the run file's `judge` list, absent until the first ask:

| state | on `hawthorne decide` | next |
|---|---|---|
| none | the floor passes | `asked`, exit 4 |
| `asked` | the answer agrees at high or medium | `agreed`, exit 0 |
| `asked` | anything else (R9, R10) | `refused`, exit 3 |
| `refused` | any | `refused`, exit 3 |
| `agreed` | the decision was never recorded, such as after a crash | checked again from the answer file |

- `asked` holds a sha256 of the log's entry and the lead's option. A mismatch is a refusal (R10).
- A state that isn't one of these, or a record that can't be read, is a refusal.
- `refused` is written before the refusal is printed. If the write fails, the command still refuses.

No formal model: five rows, one writer, and R12's property test runs the whole table.

## Failure modes

- **The judge is down, logged out or slow.** The answer file is missing, so the decision is refused and the task parks. A night without the judge parks
  what it would have decided, about one task a night.
- **The lead forgets the second call.** Nothing is decided. The D-entry stays open and shows in the morning.
- **The lead forges the answer.** The guard refuses the plain ways, and the answer has to be written on purpose. A script of the lead's own could still
  do it, as it could write the run file today. The judge is a check on a wrong choice, not on a hostile lead. A known limit.
- **The judge reads the lead's recommendation.** It can read the repo, so it could open `decisions.md`. The prompt tells it not to. A known limit.
- **A reworded question gets a new D-id,** and so a new ask. Both show in the report. A known limit.

## Security and privacy

- The brief's text goes to the judge's vendor, as diffs already do with the reviewer's second opinion. Only a kit that sets the key does this.
- The brief never reaches a command line (R7), and the judge's reason is only printed after cleaning (R13).
- This changes the decision floor, so the review's fix round has its own review ("+1 review").

## What the user does before the night

The planner turns these into one patch each, tried on a prototype:
- The hawthorne skill, in "Decide or park", with its two sums. Wording may change, what it says may not:
  > **Exit 4 means ask the judge first.** Run the line it printed as the whole command, with the Bash tool's timeout at 600000 ms. Then run
  > the same `hawthorne decide` again. Exit 3 then means the judge refused, or gave no answer: park. Never write the answer file yourself,
  > and never ask twice.
- The new key's line in each of the two kit-info fixtures. They are red until T1 lands, so T1 goes first.

No production action.
