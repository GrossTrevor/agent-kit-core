# core-0-10-0-change: design

Follows D-1 A and D-2 B.

## The texts

`docs/proposals/core-0-10-0-change-texts-edit.patch` holds every edit the user makes: the spec skill, the planner, B-399's two wordings, the eight render sums and B-401's mask in two
locked tests. That text is part of what the user approves.

- The spec skill's description becomes "Start any feature, fix or change in …", so that a change triggers it. It is as long as before.
- The test-writer's text doesn't change. The planner starts the first task's goal with `Behaviour-preserving:`, which the test-writer already has a rule for: the tests pass before and
  after, and it lists one to three mutations that each test must catch. The lead runs those.
- B-401: the two tests compare `kit-info health` between runs and now read the disk line's PASS and WARN as the same. A FAIL still differs.

Tried on 2026-12-31 in a scratch clone of e0e5251 with the patch applied: the render, pipeline, ideas-skills, skill-names, size and clean tests (11 files) pass. The full suite was not run.
That first patch turned `tests/test-brief-text-planner-0-10-0.sh` red, which wasn't among them. D-3 A reworded one phrase, and that test passes; plan.md lists what was run on the corrected patch.

## The change check

A new `lib/plan-change.sh`, sourced after `lib/plan-pins.sh`:

| function | does |
|---|---|
| `pc_is_change` | requirements.md on stdin; 0 when R6's line is there, outside fences |
| `pc_tests` | requirements.md on stdin; the first backticked path of each `- ` line in `## Tests this changes` |
| `pc_notes <plan text> <requirements text>` | R4's notes, one a line; exit 1 when something can't be read |

- `check_tasks` (`lib/status/check.sh`) and `hawthorne questions` (`lib/hawthorne/run.sh`) call `pc_notes` beside the two pin notes they print today.
- The pins come from `pp_table`, the one reader of that table. A list that is neither `none` nor lines with a backticked path counts as unreadable.
- A path pinned to any task satisfies the third note. Whether the right task owns it is what the existing pin note says.

## The word reader and the commit rule

A new `lib/kit-words.sh` holds the reader and the commit rule, sourced by `hooks/kit-guard-bash.sh`. A library that doesn't load refuses, like the others. The rule runs in a kit-enabled checkout, after the action-script rule.

1. A plain substring test first (any case, quotes and backslashes taken out): a command that names neither `git` with `commit` or the hooks-path key, nor `hook`, nor the active hooks
   directory's name, costs nothing more.
2. One awk pass cuts the command into simple commands and their words, as the shell does: quotes, backslashes, `$( )` inside double quotes, comments and heredoc bodies. It knows a word's text and
   doesn't expand anything. It also gives each redirection's operator and target. A heredoc body and a quoted string are text, never a command.
3. For each simple command: skip assignments, redirections and wrappers with their options, then git's global options, and read the subcommand's words. An option that takes a value (`-m`, `-F`,
   `-C`, `-c`, `-t`, `--author` and the rest of git-commit(1)) takes the next word or the rest of its own, so a value is never read as a flag. `--` ends the options.
4. The string after `bash -c` or `eval` is read once more, the same way. One level only.

| the reading | result |
|---|---|
| a skip flag, or a hooks path set, unset or given | refused |
| only a mention | passes |
| ends inside a quote or a heredoc, awk fails, or its closing record is missing | refused (R13) |

- Why not the run's patterns: they read lines, not words. That's right for a run with nobody watching, but by day it would refuse ordinary commit messages (R10).
- `lib/kit-rules.sh`'s lists stay as they are. The rule isn't an entry, because an entry is one pattern a line.

## The hook file, and the shell rule for it

A new `lib/kit-hookfile.sh` says whether a path is a hook file, for both guards, so they can't disagree:
- The active directory is `git rev-parse --git-path hooks`, resolved, which follows the hooks-path setting. The path is resolved too, so a link to the hook counts.
- `.githooks/pre-commit` under the checkout's root counts as well: in a linked worktree the active one can be the main checkout's.
- Answers: yes, no, or can't tell. Can't tell refuses.

The shell rule reads the same simple commands as the commit rule. For each command on R17's list it takes the words that name what is changed, by that command's own options, resolves them against
the directory the command is in (the payload's, then each plain `cd`), and asks `lib/kit-hookfile.sh`. A word holding `$`, a backtick or a glob can't be resolved: it passes, as a known
limit, since refusing would stop ordinary scripts.

## The edit rule

In `hooks/kit-guard-tests.sh`, before the vendored question and `kit_test_edits_allowed`:
- It asks `lib/kit-hookfile.sh` about the edited path.
- The answer is `permissionDecision: ask`, as for a vendored file. With `HAWTHORNE_APPROVED` set it is exit 2, since nobody is there to answer.

## Failure modes

- A wrong refusal costs a commit until the message is written with `-F`. The refusal names that way out.
- A miss leaves things as on main. The guard is a tripwire, not a boundary, as `policy.sh` says of its own.
- The night's own agents use the installed 0.9.1 guard, so no new rule applies to them yet.

## Security

The rules only add refusals and questions. No secret is read. The refusal doesn't print the command.

## Formal model

None: no states and no concurrency. R7 and R12 are property tests.

## Production actions

None.
