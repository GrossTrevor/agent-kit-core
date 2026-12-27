# Decisions — core-0-10-0-context

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-context`.

### D-1: Does the decision-brief format move out of the always-loaded rules, behind a command?            [blocks: the S2 spec, S2 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-26 by spec · **Decided:** 2026-12-26
**Answer (user):** A: the format moves behind kit-status decision template; the rules keep a short rule that points at it. By the user.
**Unblocked:** nothing else
**Why it matters now:** S2 must cut the kit's always-loaded text by 30% (campaign D-3 A), from 15,330 bytes to 10,731. This section is the largest cut there is.
**Context:**
- "Decision briefs" is 2,621 of CORE-RULES.md's 8,902 bytes. It loads in every session and is needed only when a question is asked.
- In a prototype, a short rule that points at the command saves 2,287 bytes. None of the nine rules tests run on it failed.
- The other sections are mostly pinned word by word, so 30% isn't reachable without this one.
- `decision add` refuses a brief in the wrong format, but can't judge weak reasoning (INBOX.md 2). The eval task brief-ask covers the format.

**Options:**
  A. Add `kit-status decision template`, which prints the format and how to file it. The rules keep the duty to write a brief, to check the log first, and the pointer to the command. An agent makes one more call per question.
  B. Keep the format in the rules. S2 then ends near 12%, fails its exit criterion, and D-3's limit needs a re-plan.

**Recommendation:** A, because the format is needed in few sessions and paid for in all. Confidence: medium.
  What would change it: brief-ask failing in the sweep after S2. If it turns out wrong: revert one commit.
**Timeline impact:** A: none. B: a re-plan today.

### D-2: Where do the last 500 or so bytes of the 30% come from?            [blocks: the S2 spec, S2 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-26 by spec · **Decided:** 2026-12-26
**Answer (user):** A: the five longest skill descriptions are shortened, keeping their trigger words; the user applies one patch with the ten sums before the stage. By the user.
**Unblocked:** the S2 spec, S2 prep
**Why it matters now:** the answer decides whether you make locked edits before tonight's stage.
**Context:**
- With the brief format moved (D-1 A), Hawthorne and Moab cut to pointers, and every section that isn't pinned tightened, a prototype reaches 11,120 bytes, 27.5%. Two pinned phrases have to go back, about 100 bytes. The ceiling is 10,731.
- The five longest skill descriptions (moab 430, hawthorne 360, status 307, decide 281, onboard 281) are 1,659 bytes. They load in every session too.
- Those files are pinned: ten sums in `tests/fixtures/render-0.4.0.sha256`, so the edit is yours, as in the campaign's scope limits.
- A description is how the model decides to use a skill, so a cut must keep the trigger words. No eval task tests that.

**Options:**
  A. Shorten those five descriptions, about 550 bytes, keeping each "Use for" trigger. You apply one patch with the ten sums before the stage. The spec quotes the text.
  B. Edit the locked checks that pin rules wording, and cut there. More locked edits, in several files, and it drops wording earlier specs asked for.
  C. Lower the target to 25%. No locked edit, but it changes campaign D-3 and S2's exit criterion, so you approve the campaign again.

**Recommendation:** A, because it is one patch and the text is mostly explanation, not triggers. Confidence: medium.
  What would change it: another test that pins a description. If it turns out wrong: a skill stops being picked up, and its one commit is reverted.
**Timeline impact:** A: a few minutes today. B: an hour or more. C: a re-approval.

### D-3: Will you make a second locked edit, to the overlay fixture, so a run may use `kit-status decision template` (R8)?            [blocks: T2, S2 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-26 by planner · **Decided:** 2026-12-26
**Answer (user):** A: the user makes the fixture edit on the stage branch before prep. By the user.
**Unblocked:** T2, S2 prep
**Why it matters now:** R14 says your descriptions patch is the only locked edit. That is wrong: R8's overlay row also changes a locked fixture. Without an answer T2 parks, and every later task waits for it.
**Context:**
- `tests/fixtures/hawthorne-overlay-0.5.0.txt` holds the dry run and the allow list byte for byte. With the row, `test-contract-fold.sh` fails 12 checks and `test-hawthorne-ask-rules.sh` 8. With the six-line edit both pass (run on a prototype, 2026-12-26).
- The campaign keeps fixture edits yours. On main the edit fails until T2 lands, and preflight verifies main, so it goes on the stage branch, as in core-0-9-0-notify D-3 A.
- Without the row the command still runs in the sandbox, but the auto-mode classifier may refuse it.

**Options:**
  A. Apply the fixture edit on the stage branch before prep. T2 goes first. About five minutes.
  B. Drop R8 and T2. No fixture edit; a night's agent may be refused the format, and then parks with a brief written from memory.
  (C. defer: S2 doesn't start tonight)
**Recommendation:** A, because it keeps the approved spec and has worked before. Confidence: high.
  What would change it: no time before prep. If it turns out wrong: revert T2 and the edit together.
**Timeline impact:** A: none. B: none, about 40 minutes less work. C: one night.

### D-4: Do two sentences of the shortened rules get their lost meaning back before the sweep?  [blocks: the S2 after-sweep, S2 merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by moab-checkin · **Decided:** 2026-12-27
**Answer (user):** A: fix both sentences now, in one commit on the stage branch, with a review and a full verify before the sweep. By the user.
**Unblocked:** the S2 after-sweep, S2 merge
**Why it matters now:** the sweep must measure the text that ships. A wording change made after it means another sweep, or shipping text nobody measured.
**Context:**
- CORE-RULES.md now says "a question ... parks the task", but the `hawthorne` skill lets the lead decide one inside the delegation rules (review r1 R1-1, B-313; Codex found it too).
- `kit-status mark` is now never run "unless they ask"; 0.9.1 said "explicitly" (R1-2, B-314).
- Both texts are the ones you approved, so the night left them.
- Tried on a scratch copy of the stage branch: "An undecided question or a blocked command parks the task" and "never run it unless explicitly asked", paid for with punctuation. The size stays 10,728 of 10,731 bytes, and the ten rules test files I ran pass. No locked edit is needed.

**Options:**
  A. Fix both now, in one commit on the stage branch, then sweep. Costs a short review of that commit and a new full verify. Reverting one of the two sections later may need a small conflict resolved.
  B. Keep the text as it is. Leads may park a question they were allowed to decide, and B-313 and B-314 stay open.

**Recommendation:** A, because it costs no bytes and removes a contradiction every night's lead reads. Confidence: high.
  What would change it: a full verify that fails on the new wording. If it turns out wrong: the sweep shows it, and one commit is reverted.
**Timeline impact:** A: under an hour before the sweep. B: none.
