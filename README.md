# agent-kit-core

The generic part of a personal agent kit for Claude Code and Codex. Kits vendor a pinned, checksummed release of it
and describe themselves through an adapter ([ADAPTER.md](ADAPTER.md)); the core never names a kit, a company or a host.

What it holds:

- **Hawthorne** (`bin/hawthorne`, `skills/hawthorne/`): the unattended overnight run. `/hawthorne prep` clears every
  question and permission prompt while the user is at the keyboard; the run never asks, decides only inside the
  delegation rules, parks the rest, commits locally only, and writes a morning report. A kit that sets
  `DECISION_JUDGE_CMD` adds an independent judge: a decision is recorded only when the judge names the same option.
  While a run is live, `hawthorne headsup` sends its lead a short heads-up, which it sees at its next step; `--hold`
  also has it skip a pending spec or task. It can't add work or answer a decision, and a run can't send one.
- **Moab** (`bin/moab`, `skills/moab/`, experimental): a campaign over several nights, one Hawthorne stage a night,
  with a ten-minute check-in each morning. `/moab plan` writes `campaign.md` with the user (goal, done, budget,
  one-night stages with exit criteria, risks, rollback, delegation); `/moab checkin` clears last night and prepares
  tonight. Preflight before every stage pulls the base and checks the budget, the Claude login and the kit's
  credentials, and a FAIL means the stage doesn't start. The `moab` launcher only wraps `hawthorne start`.
- **kit-status** (`bin/kit-status`, `skills/status/`): where each spec stands, computed from files and git, with a
  forecast labelled as an estimate; `kit-status estimate <slug>`, which turns the repo's own history into time, cost and seven-day-limit ranges per run mode with a recommendation; the decision log, `decisions.md`, that `/decide` (`skills/decide/`) walks, with `kit-status decision template` printing the brief format; and the backlog of work found but not done, `kit-status backlog`. `kit-status route attended|hawthorne|moab <name>...` prints each name's next step in that mode ([Front doors](#front-doors)).
  `kit-status backlog note` adds a dated note at the end of an entry, whatever its status, and changes no field.
- **Ideas and triage** (`skills/{ideate,triage}/`): `/ideate` is one capped round of ideas for the repo, and files only the ones the user picks; `/triage` researches a few backlog entries, notes the findings in each and sets statuses as the user decides. Only the user can start either, and their texts limit what they write to the backlog and scratch files.
- **kit-metrics** (`bin/kit-metrics`, `lib/metrics/`): `log` and `show` keep one row per shipped spec; `report` reads run files,
  streams, that file and transcripts and prints runs, tasks by size, tokens by model, attended sessions and reviews as
  markdown or `--json`; `context` reads transcripts and prints start, peak and tool-result tokens (an estimate) of main
  sessions and each subagent type. `report` and `context` write nothing, and exit 3 when a source isn't recognised.
- **The pipeline** (`agents/`, `skills/{spec,ship,verify,onboard,formal-model}/`, `rules/WORKFLOW-RULES.md`): the five
  agents, the five skills (the pipeline skill is installed as `/overstreet`
  unless the kit's `SKILL_SHIP` says otherwise) and the workflow rules, as templates a kit renders with its adapter.
- **kit-info** (`bin/kit-info`): the adapter's keys, health checks and credential checks; `kit-info brief template`
  prints the six parts of an agent's brief and `kit-info brief check <file>` refuses one with a part missing or unfilled.
- **Pinned sources**: `hawthorne questions` and `kit-status --check` name a task that owns a file whose sum a locked file
  holds, when no `## Pinned locked edits` row in plan.md pins that sum to it.
- **Change specs**: a spec for a change to existing code, or a refactor, has `**Type:** change`, `## Stays the same` and
  `## Tests this changes`, and its first task only writes tests that pass on the base branch. `kit-status --check` and
  `hawthorne questions` print a note when a task doesn't come after the first one, or a listed test has no pinned row. A
  note changes no exit code.
- **The repo's git hook** (kit-enabled checkouts): the kit's guards refuse an agent's commit that skips the hooks
  (`--no-verify`, `-n`) or a change of `core.hooksPath`, ask before it edits a hook file (a run refuses), and refuse a
  shell command that writes, moves or deletes one. The shell rules read command text, so they are a tripwire: a script,
  an alias, a variable, another program or a second level of quoting gets past them, and so does a path with a glob or a
  `$`.
- **Core rules** (`rules/CORE-RULES.md`): truthfulness, decision briefs, unattended runs and status, for every kit.

## Layout

```
VERSION  ADAPTER.md  CHANGELOG.md  MIGRATION.md (moving a kit to this release)  AGENTS.md (for agents changing the core)
bin/        kit-info  hawthorne  kit-status  moab  agent-verify  kit-metrics
hooks/      the run's two hooks: the gate (PermissionRequest) and the guard (PreToolUse)
            kit-*.sh  the kit's hooks (Bash guard, test guard, Stop gate, pass recorder, format-and-lint, action-notify)
            kit-format-and-lint.sh  formats and lints a file after an edit
            kit-hooks.json  their registry
lib/        adapter.sh  common.sh  steps.sh  redact.sh  kit-common.sh  kit-rules.sh  slots.sh  plan-pins.sh  brief.sh  slots/  hawthorne/  status/  metrics/  moab/  result/
            kit-words.sh  kit-hookfile.sh  (the guards' command reader and hook files)  plan-change.sh  (change specs)
            verify/  the agent-verify modes   stacks/  one module per language stack
            install/  the installer's steps (place, hooks, settings, rules block, tools)
agents/     planner.md  test-writer.md  implementer.md  reviewer.md  verifier.md  (templates)
skills/     hawthorne/  moab/  decide/  status/  spec/  ship/  verify/  onboard/  formal-model/
            ideate/  triage/
            (templates, rendered by the kit's installer)
rules/      CORE-RULES.md  WORKFLOW-RULES.md      (templates)
templates/  morning-actions.txt (the default)  campaign.md (what /moab plan starts from)
            agent-brief.md (what kit-info brief template prints)
            settings.json  the core's settings layer   repo/  what kit-enable writes (AGENTS.md, CLAUDE.md, pre-commit)
tests/      run.sh, the contract tests, two mock kits (mocks/web, mocks/workspace) and a stub lead
tools/      make-release.sh  release-check.sh  sync-core.sh  core-check.sh
            kit-install.sh  puts a kit on this machine   kit-enable.sh  turns it on in a repo or workspace
            agent-eval.sh  eval/  sizes the kit's text, and runs and compares agent eval sweeps on synthetic tasks
```

## Front doors

Each mode has one command that takes an ask in plain words or a name: `/overstreet` (attended), `/hawthorne` (one night)
and `/moab` (several nights). With a name, the lead runs `kit-status route` and does the step it prints. With an ask, it
agrees a name with the user first, and the ask's words never go on a command line. The older forms, such as
`/hawthorne prep` and `/moab checkin`, keep their meaning.

`kit-status route <mode> <name>... [--json]` takes one spec slug for `attended`, one or more for `hawthorne`, and one
campaign name for `moab`. It only reads. It exits 0 when each name got a step, a refusal included, and 2 for wrong usage
or state it can't read.

| step | what it means |
|---|---|
| `new` | there is no such spec or campaign |
| `spec`, `plan` | the spec isn't finished; the spec needs planning, or `campaign.md` has no state yet |
| `yours` | it waits on the user |
| `work`, `prep`, `checkin`, `close` | the next thing the lead does in that mode |
| `start`, `resume` | a command for the user's own terminal |
| `working`, `done` | a run is live, or nothing is left |
| `refused` | another mode has the spec and the take-over check below fails, or can't tell |

Where a mode is picked (the planner's last step, `/hawthorne prep` and `/moab plan`), the lead also shows
`kit-status estimate`. It only suggests: the user confirms the numbers.

## Hand-offs between modes

`kit-status` records which mode has a spec: `attended`, `hawthorne` or `moab`. An attended session takes it at its first
`kit-status set <slug> task <id> start`, and a run takes it at `hawthorne init`. The record stays after a run ends.

The next step follows the record. A step that waits on you (a decision, a blocked task, a review of finished work, a
merge) stays as it is, except while a run is live.

| who has the spec | what the next step says |
|---|---|
| no record, or `attended` | the attended step |
| a live run | the run, or the campaign and stage, is working on it; nothing to start |
| a prepared run | `hawthorne start`, or `moab start <campaign>` |
| a stopped or crashed run | `hawthorne resume <run>`, or `moab resume <campaign>` |
| a finished run, with work left for an agent | `/hawthorne prep <slug>`, or `/moab checkin <campaign>` |
| a run that is gone or can't be read | the attended step |

When a different mode takes a spec, it goes through unless one of these holds. A refusal changes nothing and names the
spec, the task or run, and what to do.

| what refuses a take-over | what clears it |
|---|---|
| the owner's run is live | `hawthorne stop`, or `moab stop <campaign>` |
| a done task's branch isn't in the branch the new mode starts from | `git merge <branch>` there |
| a task is in progress and a linked worktree holds work for it | merge the work, or `kit-status set <slug> task <id> reset` |
| the check can't tell (git, a run file or the status file can't be read) | repair what the message names |

The same mode taking a spec again skips this check. `hawthorne init` refuses an unmerged done task in every case.

## Working on it

`tests/run.sh` runs everything: the contract tests against both mock adapters, and shellcheck when it's on PATH
(`UV_TOOL_DIR=$TMPDIR/uv-tools uvx --from shellcheck-py shellcheck -x -S style <files>` works without installing it).
Scripts are Bash with `set -uo pipefail`, and shellcheck-clean.

`TEST_JOBS` is how many test files one suite runs at once. All suites of one user together stay within the core count, or
`TEST_JOBS_MACHINE`. Each result line ends with the file's seconds, and the next run starts the slowest first. In a kit's
vendored copy, a full pass is recorded, and a later run on the same files runs core-check only and says so:
`# SKIPPED agent-kit-core <version>: these files passed in full at <time> (<n> test files). CORE_TESTS_FORCE=1 runs them again.`
Any change to the copy runs everything again. In this repo nothing is skipped. The records, times and locks are in
`core-tests-<uid>/`, in the first usable one of `CORE_TESTS_DIR`, `/tmp/claude-<uid>` and `${TMPDIR:-/tmp}`.
`tests/suite.sh` holds the code for all this.

A release: bump `VERSION`, add a `CHANGELOG.md` entry, commit, then `tools/release-check.sh`. It builds the release
from a scratch clone, syncs it into a scratch copy of the web mock kit (running the release's own tests), installs it
under a scratch `HOME` and enables a scratch repo. Outside its scratch directory it writes only the suite's shared
`core-tests-<uid>/`. Then `tools/make-release.sh`. It builds from
the committed tree only, reproducibly, and leaves `docs/specs/` out (`.gitattributes`). Copy `dist/agent-kit-core-<ver>.tar.gz` and its `.sha256` to the kit, then:

```bash
core/tools/sync-core.sh agent-kit-core-<ver>.tar.gz --into <kit>/<dir>/core   # the first time, from an extracted copy
```

It checks the checksum and every file's, replaces `core/` wholesale and runs the core's tests there. In the kit's own
checks, `core/tools/core-check.sh` fails if anyone edited the vendored copy, and `core/tests/run.sh` reruns the
contract tests, unless these files already passed (above). A change to the core is made here and released, never in a kit.

## Writing an adapter

Start from `tests/mocks/web/kit/` (one repo) or `tests/mocks/workspace/kit/` (several repos under one directory),
put `kit/` next to `core/`, and read [ADAPTER.md](ADAPTER.md). Then, from a repo or workspace the kit is enabled in:
`kit-info` shows every key and where its value came from, `kit-info health` checks the setup, and
`kit-info forbidden` lists what a run may never do.
