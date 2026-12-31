# core-0-10-0-change: tasks

Stage S9 of core-0-10-0. Before the night: this spec and its plan are committed on main and pushed, and the user's patch is on the stage branch.

Tests come first, each in a new file. T1, T2 and T3 share no file; T4 works in T2's files, after it. New locals in shared libraries get a prefix. Every task brief starts with: Write and Edit tools only, never a heredoc.
Every test brief asks: what if a file can't be read, is a dead link or a folder; what if the text holds a NUL byte, no final newline or odd line ends; and what if the library that holds the
check doesn't load? A property test is tried with several seeds, and the lead reads its model, before its first commit. Test files build the skip flag from parts, so that no command line
names it. Scratch files have `0-10-0-s9` in their name. The lead runs `agent-verify` with `TEST_JOBS=4`, and checks `df -m /tmp` before each run.

- [ ] T1: The change check (R4 to R7). Files: `lib/plan-change.sh`, `lib/status/check.sh`, `lib/hawthorne/run.sh`, `tests/test-change-check-0-10-0.sh`,
  `tests/test-change-check-prop-0-10-0.sh`. Size M. Verify: both pass on both mocks, with each of R4's notes on and off, the marker in a fence, in another case and absent, and an unreadable
  plan and list; and every `tests/test-status-check*.sh`, `tests/test-plan-pins*.sh` and `tests/test-pinned-*.sh`, and `tests/test-hawthorne-pinned-run.sh`, passes.
- [ ] T2: The word reader and the commit rule (R8 to R14). Files: `lib/kit-words.sh`, `hooks/kit-guard-bash.sh`, `tests/test-commit-guard-0-10-0.sh`,
  `tests/test-commit-guard-prop-0-10-0.sh`. Size L: the reader and its first rule can't land apart. +1 review. Verify: both pass on both mocks, with a refused and a passing twin for each form
  in R8 to R11, a checkout without the kit, an `allow-commands` line, a command cut off in a quote, and a 1 MB message under a 30 s limit; and every test that runs `kit-guard-bash.sh` passes.
- [ ] T3: The hook file and the edit rule (R15, R16). Files: `lib/kit-hookfile.sh`, `hooks/kit-guard-tests.sh`, `tests/test-hook-edit-guard-0-10-0.sh`. Size S. +1 review. Verify: it passes
  on both mocks, with the default and the `gitdir` hook, a linked worktree, a link to the hook, a run, and `.agent/allow-test-edits` present; and every test that runs `kit-guard-tests.sh` passes.
- [ ] T4: The shell rule for the hook file (R17 to R19). Files: `lib/kit-words.sh`, `hooks/kit-guard-bash.sh`, `tests/test-hook-write-guard-0-10-0.sh`. Size M. Depends on T2 and T3. +1 review.
  Verify: it passes on both mocks, with a refused and a passing twin for each command on R17's list and each path form in R19; and every test that runs `kit-guard-bash.sh` passes.
- [ ] T5: The user's texts are held to R1, R2 and R22. Files: `tests/test-change-texts-0-10-0.sh`. Size S. Verify: it passes on both mocks' renders and fails on a copy without the marker, either
  section, the first-task rule or the pinned-row rule; and `tests/test-context-size-0-10-0.sh` passes.
- [ ] T6: Docs, release notes and the stage's review (R20, R21, R23). Files: `README.md`, `AGENTS.md`, `docs/specs/core-0-10-0-change/release-notes.md`. Size S. Depends on T1 to T5. Verify:
  `git diff --name-only` against main names no locked test, fixture, skill or agent but the user's patch; and `tests/run.sh` passes with shellcheck run.

If the night runs short, T4 is the one to park: T1 to T3 and T5 stand without it.
