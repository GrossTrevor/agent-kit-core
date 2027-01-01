# Decisions — core-0-10-0-change

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-change`.

### D-1: What makes sure that a change spec's plan follows its shape?            [blocks: spec, T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-31 by spec · **Decided:** 2026-12-31
**Answer (user):** A: the texts, plus notes in kit-status --check and hawthorne questions. An idea to harden this across the board later, so that a note refuses when it is blocking, goes in the backlog. By the user, 2026-12-31.
**Unblocked:** T1
**Why it matters now:** it decides whether the night builds a check or only tests the skills' texts. With texts alone, a plan that skips the first task looks fine until the review.
**Context:**
- The shape: the first task writes tests that pass on the base branch, every other task comes after it, and each test the change alters is in plan.md's pinned table (campaign.md, S9's exit criteria).
- `kit-status --check` and `hawthorne questions` already print a note, never a refusal, for a locked test that a task owns and the plan doesn't pin (S4, D-1 A of core-0-10-0-briefs).
- `kit-status set <slug> phase planned` refuses a plan with a cycle or a bad size.
**Options:**
  A. The texts, plus notes in the same two commands: about 100 lines and two test files. A note can be missed.
  B. The texts, plus a refusal at `phase planned`. Nothing slips through, but a change that needs a setup task first can't be planned without a way around it.
  C. defer: the texts alone. T1 goes, and the lead has to notice a wrong plan.
**Recommendation:** A because it matches the pin notes, and the user sees them at prep, before the night. Confidence: medium.
  What would change it: plans that ignore the note. If it turns out wrong: the note becomes a refusal in a few lines.
**Timeline impact:** none for A or B; C saves about an hour of the night.

### D-2: How much of the repo's pre-commit hook is guarded outside runs?            [blocks: spec, T2, T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-31 by spec · **Decided:** 2026-12-31
**Answer (user):** B: A (the skipping commit, any change of the hooks path, and a question before an edit of the hook file), and also refuse shell commands that write, move or delete the hook file. By the user, 2026-12-31.
**Unblocked:** spec, T2, T3
**Why it matters now:** the hook is the secret scan. By day, an agent under auto mode can skip it or edit it without a prompt (B-76), and a guard's scope has to be fixed before its night.
**Context:**
- The campaign already requires that a commit which skips the hooks is refused, and that a message which mentions it passes.
- B-76 also names the hook file itself. The edit guard can ask, as it does for vendored files (`hooks/kit-guard-tests.sh`).
- 0.9.1's guard work took many review rounds. The campaign's rule: after two fix rounds, a spelling that main also lets through is filed, not fixed.
**Options:**
  A. Refuse the skipping commit and any change of git's hooks path, and ask before an edit of the hook file. Two guards change, each with its own review.
  B. A, and also refuse shell commands that write, move or delete the hook file. More complete, but redirects, `cp`, `sed` and the like have endless spellings: likely more rounds than one night holds.
  C. Only the skipping commit. The smallest, but pointing the hooks path elsewhere does the same thing in one command.
  D. defer: A.
**Recommendation:** A because it closes the plain ways round the scan and stays small enough for one night. Confidence: high.
  What would change it: an agent seen changing the hook through the shell. If it turns out wrong: B is a later addition.
**Timeline impact:** none for A or C; B probably needs a spare day.

### D-3: How is the approved patch corrected, now that it turns a locked test red?            [blocks: prep, T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-31 by planner · **Decided:** 2026-12-31
**Answer (user):** A: reword the phrase to "the pinned locked edits table (below)" and redo the two planner sums. By the user, 2026-12-31.
**Unblocked:** prep, T5
**Why it matters now:** the patch goes on the stage branch before the night. As approved, it fails `tests/test-brief-text-planner-0-10-0.sh`, so prep's preflight, or the first `fast`, would stop on it.
**Context:**
- That locked test takes the first bullet of the planner's text that holds `## Pinned locked edits` in backticks, and reads its table (lines 20 to 28 and 50). The patch adds an earlier bullet with the same words, so 24 of its 54 checks fail. Run on 2026-12-31 in a scratch clone.
- design.md lists 11 test files tried with the patch. This one isn't among those it names.
- The user approved the patch's text with the spec, so a change of it is the user's.
**Options:**
  A. Reword one phrase of the new bullet: "gets a row in the pinned locked edits table (below)". One line and the planner's two sums change. Tried: 54 of 54 pass, and the render sums match.
  B. Keep the text and edit the locked test to skip the new bullet. One more locked edit, and a weaker test.
  C. defer: the default is A, and the patch isn't applied until the user agrees.
**Recommendation:** A because the meaning stays, and no test changes. Confidence: high.
  What would change it: a wish to have the heading's exact name in that sentence. If it turns out wrong: one line and two sums to change back.
**Timeline impact:** none for A or B, if answered before tonight's prep; without an answer S9 doesn't start, and M2 moves by a day.

### D-4: Does the commit rule read a commit inside a command substitution?            [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-31 by hawthorne · **Decided:** 2026-12-31
**Answer (user):** Keep it (option A).
**Unblocked:** T2
**Answer (Hawthorne, review in the morning):** Option A. R8 asks for it, it only adds refusals, and Claude Code's own message form stays in double quotes
  To reverse: drop the branch in lib/kit-words.sh that reads commands inside an unquoted substitution (cost: a few lines and their test cases)
**Why it matters now:** R8 refuses a command that "runs" a skipping commit, and `out=$(git commit … 2>&1)` runs one. design.md only says that a quoted string is text, and R11's list doesn't name this form. T2's implementer needs one answer.
**Context:**
- design.md, "The word reader": the reader already has to follow `$( )` to find where a word ends.
- plan.md, T2: the heredoc in `"$(cat <<'EOF' … EOF )"`, which Claude Code writes for every commit message, must pass (R10). It always stands in double quotes.
- requirements.md, Out of scope: "a second level of quoting" is a known limit.
- The committed tests (888e452) have no case for it, either way.
**Options:**
  A. Read the commands inside an unquoted `$( )` and backticks. Inside double quotes they stay text, as design.md says, and go in the known limits. Only adds refusals.
  B. Read neither: both forms are known limits. Less code, but an ordinary spelling of a skipping commit passes.
  (C. defer — the implementer would pick one, unrecorded.)
**Recommendation:** A because R8 already asks for it and the message form that must pass is never unquoted. Confidence: high.
  What would change it: an everyday command that A refuses wrongly. If it turns out wrong: a refused command says so at once, and one branch of the reader goes away.
**Timeline impact:** none, for each option.
