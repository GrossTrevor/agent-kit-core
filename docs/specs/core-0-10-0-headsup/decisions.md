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

### D-2: What should happen when the user releases a hold while the lead is already wrapping up that spec as partial?   [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-30 by hawthorne · **Decided:** 2026-12-30
**Answer (user):** A, confirmed by the user at the 2026-12-30 check-in: keep the refusal. The wrap-up exits 2 and the freed work is handed out.
**Unblocked:** T2
**Answer (Hawthorne, review in the morning):** Option A. it only adds a refusal, touches nothing in a run without heads-ups, and makes the release the user was promised real
  To reverse: revert the fix round's change to cmd_spec in lib/hawthorne/run.sh and its cases in tests/test-headsup-review1-0-10-0.sh (cost: one small commit, and review finding F2 becomes a known limit)
**Why it matters now:** review r1 (F2) showed that the user is told "H-1 released.", the wrap-up then finishes the spec, and the freed task is never handed out. The report doesn't list it under "Needs you".
**Context:** R7 refuses a release only once the spec is wrapped up, and R3 takes the hold out of force, so the release is valid (requirements.md). The wrap-up is `cmd_spec` with `--partial` (`lib/hawthorne/run.sh`), which today never looks at tasks. The time between the two can be an hour, since the lead runs its verify there.
The delegation rules let the lead decide how a review finding that only tightens is fixed. Repro: `.agent/review/ship/repro-s7-r1/release-during-wrapup.sh`.
**Options:**
  A. `hawthorne spec <spec> done --partial` refuses once more: when the run isn't stopping and a pending task of the spec is ready, held by nobody and covered by a released hold, it exits 2, changes nothing and says to run `hawthorne next`. No effect on a run without heads-ups. A few lines and a test.
  B. Leave it, and name it under Known limits. The user believes the work was freed, and learns in the morning that it wasn't.
  (C. defer — the same as B until someone decides)
**Recommendation:** A because it only adds a refusal, and it makes what the release told the user true. Confidence: high.
  What would change it: a lead that keeps calling the wrap-up and never runs `next`. If it turns out wrong: that spec stays open in the run file and the report says so; reverting is one commit.
**Timeline impact:** none for either. A is part of the fix round that F1 needs anyway.
