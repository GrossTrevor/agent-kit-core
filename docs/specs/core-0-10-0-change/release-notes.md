# core-0-10-0-change: release notes

Change specs, and the guard on the repo's git hook outside runs (IA-5.2, B-33, B-76). Built from requirements.md
(R1-R23), design.md, plan.md's "Defaults taken", D-1 A, D-2 B, D-3 A, D-4 and the code on the stage branch. The release's
own CHANGELOG.md, VERSION and MIGRATION.md text is S10's.

The new guard rules have only run in tests: the night that built them used the installed 0.9.1 guards. No real planner
or lead has followed the new spec and planner texts.

## CHANGELOG lines

**New: a change spec, for a change to how existing code works or a refactor (R1 to R7)**
- It is the usual three files with the line `**Type:** change` and two sections, `## Stays the same` and
  `## Tests this changes`.
- Its first task only writes tests, which pass on the base branch before any code changes. Every other task comes after
  it, and each file in `## Tests this changes` gets a row in plan.md's `## Pinned locked edits`.
- `kit-status --check` and `hawthorne questions` print a note when the first task depends on another, when a task
  doesn't depend on the first, or when a listed file has no pinned row. When the plan or the list can't be read, they
  say that the check didn't run. Neither command's exit code changes, and other specs print what they did.
- The spec skill's description now covers a change, so that one triggers it.

**New: in a kit-enabled checkout, an agent can't skip or change the repo's git hook unasked (R8 to R19)**
- The shell guard refuses `git commit` with `--no-verify`, an abbreviation of it or `-n`, and a command that sets,
  unsets or overrides `core.hooksPath`. A message that only mentions these passes, as does reading the setting.
- An edit of a file in the active hooks directory, or of `.githooks/pre-commit`, asks you first. A run refuses it.
  `.agent/allow-test-edits` doesn't skip the question, and a file the guard refused before is still refused.
- The shell guard refuses a command that changes those files: a redirection that writes, `tee`, `rm`, `unlink`, `mv`,
  `truncate`, `chmod`, `touch`, the destination of `cp`, `ln` or `install`, `sed -i` and `dd of=`. Reading and running
  the hook passes.
- No `allow-commands` line exempts the shell rules.
- The guard reads command text. It stops the plain ways round the hook and is not a boundary.

**Fixed**
- `/ideate` says that the backlog changed only when it filed something, and `/triage` names the file under `.agent/tmp/`
  that takes the reason for a drop (B-399).
- Two of the core's tests no longer fail when free disk space crosses the health check's warning line between two runs
  (B-401).

## MIGRATION text

- No new adapter key, command, agent or skill, and no changed default. No built-in rule is removed or narrowed. A run's
  own refusals are unchanged.
- Three new files in `lib/` that a kit gets with the release: `plan-change.sh`, `kit-words.sh` and `kit-hookfile.sh`.
- The texts of the spec skill, the planner, `/ideate` and `/triage` changed, so their renders change.
- Commands that an agent may have run for you in a kit-enabled repo and that are now refused:
  - `git commit -n` or `git commit --no-verify`. Have the agent fix what the hook found, or run the commit in your own
    terminal. Where only the message mentions the flag, write the message to a file and commit with `-F <file>`.
  - `git config core.hooksPath <dir>`, and `git -c core.hooksPath=<dir> ...`. Run it in your own terminal.
  - Setting up or repairing a hook from the shell, such as `chmod +x .githooks/pre-commit` or
    `cp <file> .githooks/pre-commit`. Run it in your own terminal.
- An agent's edit of a hook now asks you first, including one in a team's hooks directory such as `.husky/`.
- Where git can't say where the hooks are, such as with an empty `core.hooksPath`, every edit is refused until the
  setting is fixed, and so is a listed command on a path that holds `hooks`.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-change-check-0-10-0.sh`, `tests/test-change-check-prop-0-10-0.sh`,
  `tests/test-change-review-r1-0-10-0.sh`, `tests/test-change-texts-0-10-0.sh`, `tests/test-commit-guard-0-10-0.sh`,
  `tests/test-commit-guard-prop-0-10-0.sh`, `tests/test-hook-edit-guard-0-10-0.sh` and
  `tests/test-hook-write-guard-0-10-0.sh`.
- The user's locked edits (commit `b22309f`, D-3): `tests/test-kit-info-skill-names.sh` and
  `tests/test-kit-info-skill-names-exact.sh` (B-401), and `tests/fixtures/render-0.4.0.sha256`, with the sums of the
  changed texts.

No mock changed.

## Known limits

The commit rule doesn't see:
- A commit in a command substitution inside double quotes, behind `xargs`, `find -exec` or `env -S`, or in a heredoc fed
  to a shell (D-4).
- A skip flag written as `$'\x2dn'` or made by brace expansion.
- A commit after an unquoted heredoc whose end word is split by a backslash and a line end, or behind `time -p case ...`
  in a `$( )`.

The commit rule wrongly refuses (B-405):
- A commit on a line after `a[1<<2]=5` or `$[1 << 3]`: the `<<` is read as a heredoc, so the command seems never to end.
- A commit beside a `case` keyword in an array list inside a quoted `$( )`, such as `"$(kw=(case esac in do); ...)"`.

Both shell rules don't see (B-406, with the two items above it):
- A command in `coproc NAME { ...; }`.
- A command behind `env -f <file>`, an option of the uutils `env`.
- A `git config <key>` followed by an option, which git reads as the value.
- A skip or a hook change through a script, a git alias, a variable, another program or a second level of quoting.
- A command behind a wrapper the reader doesn't know, such as `doas`. It knows `env`, `sudo`, `timeout`, `nice`, `time`,
  `stdbuf`, `ionice`, `exec`, `command`, `builtin`, `nohup` and `setsid`.
- A command that starts outside a kit-enabled checkout, even when it does `cd` into one.

The rules for the hook file:
- Only the commands listed above count. `python -c`, `patch`, `rsync`, `git checkout <ref> -- <path>` and `git rm` pass.
- A path with `$`, a backtick, a glob or a brace passes, and so does removing a parent (`rm -rf .git`).
- The shell rule assumes that a `cd` succeeds and stays in this shell. After a failed, piped or backgrounded `cd`, or
  one in a function that is only defined, a relative path is resolved in the wrong directory. `pushd`, `env -C` and
  `sudo -D` aren't read. After a `cd` that can't be resolved (`cd "$(...)"`), a relative path passes.
- From one repo, a shell command on another repo's hook passes. An edit of it is asked about, also when that other repo
  doesn't have the kit.
- From a linked worktree, a shell command on the main checkout's hook, by its path, passes too. An edit of it is asked
  about.
- `<>` on a hook, `cp --parents <hook> .` and `chmod <hook> -- -x` pass.
- A `case` pattern named `cd` is read as a command, so a relative path after it passes.
- After `cd -P` or `set -P` in a command, relative `cd`s aren't shortened, so hundreds of them can run the guard long
  enough to be refused. So can a chain of over a thousand `cd`s that only goes down (B-407).
- From a workspace's root, a command that names a link leading to itself is refused, because `realpath` fails (B-411).
- A `>` inside `[[ ]]` or `(( ))` is read as a redirection. The command is refused wrongly only when the next word is a
  hook's path.
- A submodule's hooks, reached from the superproject by their path under `.git/modules/`, aren't covered.
- A hooks path written as `./` is refused like an empty one. A hooks path that isn't a directory (`/dev/null`) has no
  hook files. A hooks path at the repo's root makes every file a hook file.
- A file that a hook is only a link to, edited by its own path, isn't covered when it lies outside the hooks directory.
  The target of `.githooks/pre-commit` is covered (B-410, with the other repos, worktrees and submodules above).
- A hook that git no longer uses, such as `.git/hooks/pre-commit` beside a hooks path of `.githooks`, isn't covered.
  `.githooks/pre-commit` always is.
- With `ENABLE_PRECOMMIT=gitdir` and a team's own hooks path, the kit's checks sit in the git directory's
  `hooks/<kit>-pre-commit`, which neither rule covers (B-404).
- The shell rules don't cover skipping the hooks of `git push`, `merge` and other commands.

Elsewhere:
- "git can't say where the hooks are" also shows beside a dead `.git` file, where `core.hooksPath` isn't the cause
  (B-411).
- The test guard, as on 0.9.1, sees no repo when git fails at everything or when `GIT_DIR` or `GIT_WORK_TREE` point
  elsewhere, and then lets a locked test through. Only the hook answers were hardened. When git can't name the
  checkout's root, the commit rule too takes it for one without the kit (B-408).
- The change check: when `lib/plan-change.sh` doesn't load, every spec says that the check didn't run. Text before the
  first `- ` line of `## Tests this changes` makes the list unreadable. A spec file that is only on a ref and that git
  fails to read counts as not there (B-413). A file pinned to any task satisfies the third note.
- A change spec is held to its shape by notes only, which can be missed (B-402). Outside a run, pinned files aren't
  opened for it: `.agent/allow-test-edits` is still the override (B-403).
- The commit guard's property test builds a command that bash can't parse at `CG_SEED=424242`, and fails there. Its
  default seed passes (B-409, with three cases that the fix round's tests lack).
- As on 0.9.1, the shell guard takes about 89 s on a 200 KB line of unclosed substitutions, from older rules (measured
  during the night, B-412).
