# Decisions — core-0-10-0-headsup

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-headsup`.

### D-1: May the locked guard test's verb list get the new verb, `headsup`, before S7's night?   [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-30 by planner · **Decided:** 2026-12-30
**Answer (user):** A: the user makes the two-line edit on the stage branch before the night. R27 gets this one exception. By the user, 2026-12-30.
**Unblocked:** T1
**Why it matters now:** R27 says every locked test passes unchanged, and design.md adds `headsup` to a list that a locked test pins word for word. Built as designed, T1 can't be green.
**Context:** `tests/test-kit-guard-bash-0-6-2.sh:293-299` compares its own list with the first verb list in `lib/hawthorne/policy.sh:122`, and then tries each verb in every guarded form. On the plan's prototype it is
the one check of that file that fails (1,289 pass). The user made such edits before S6 too.
**Options:**
  A. The user applies `docs/proposals/core-0-10-0-headsup-guard-verbs-edit.patch`, two lines (the word and its counts), on the stage branch before the night. The locked test then covers `headsup` in every form. That file is red until T1 lands. R27 gets this one exception.
  B. No locked edit: `headsup` goes in a second alternative of the same guard entry, which the test doesn't read. R27 holds to the letter, but it goes round the pin, and only a new test covers the verb.
  C. Defer: T1 parks, and the night builds nothing, since T2 to T4 depend on it.
**Recommendation:** A because the pin is there so that a new verb gets the old tests. Confidence: high.
  What would change it: no check-in before the night. If it turns out wrong: revert one commit, minutes.
**Timeline impact:** none for A or B. C moves M2 and M3 by a night.
