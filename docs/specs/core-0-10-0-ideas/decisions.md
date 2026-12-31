# Decisions — core-0-10-0-ideas

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-ideas`.

### D-1: Which of an ideation round's ideas go into the backlog?            [blocks: spec, T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-30 by spec · **Decided:** 2026-12-30
**Answer (user):** A: only the ideas the user picks from the top 7 are filed. By the user, 2026-12-30.
**Unblocked:** T3
**Why it matters now:** it decides what `/ideate` writes, and its text has to be final before the night because its render sums are locked.
**Context:**
- The backlog has 306 open entries, 50 of them ideas (`kit-status backlog list --json`, 2026-12-30).
- INBOX-2 section 11 names a flood of low-value ideas as the main risk. It shows the top 7 and sends the output to the backlog, but doesn't say which ideas are filed.
- `backlog add` only refuses a repeated title, so nothing else stops near-duplicates.
**Options:**
  A. Only the ones the user picks from the top 7. The rest are shown once and not kept. The backlog grows only by what the user wants.
  B. The top 7, without asking. Nothing good is lost, but each round adds up to 7 entries nobody chose.
  C. defer: A.
**Recommendation:** A because the backlog is already long and a round is attended anyway. Confidence: high.
  What would change it: wanting rounds that run without the user, which is a later step. If it turns out wrong: one line of the skill's text and its two sums.
**Timeline impact:** none for either.

### D-2: Where does /triage keep what its research agents find?            [blocks: spec, T2]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-30 by spec · **Decided:** 2026-12-30
**Answer (user):** A: in the entry, through a new append-only verb, kit-status backlog note. By the user, 2026-12-30.
**Unblocked:** spec, T2
**Why it matters now:** it decides whether the night builds a new `kit-status` verb, and the skill's text has to be final before the night.
**Context:**
- INBOX-2 section 12 estimates 5 to 15 dollars of research for each entry.
- `kit-status backlog` can add an entry and change its status or target, but can't add text to one (`lib/status/backlog.sh`). The file is never edited by hand.
- The campaign says both skills write only to the backlog (campaign.md, S8's exit criteria).
**Options:**
  A. In the entry itself, through a new append-only verb, `kit-status backlog note B-<n> --text-file <f>`. A later `/spec` finds it with `backlog show`. One new verb for the night to build and test.
  B. In an untracked report under `.agent/`. No new verb, but it stays on this machine, nothing links to it, and it strains the exit criterion.
  C. Only on screen. The least work, but the research is paid for again when the entry comes up later.
  (D. defer: C)
**Recommendation:** A because the research costs more than the verb, and entries that aren't picked keep it too. Confidence: high.
  What would change it: triage being so rare that nobody reads a note again. If it turns out wrong: the verb stays unused; removing it after a release needs a migration note.
**Timeline impact:** A: about an hour of the night (a guess). B and C: none.

### D-3: May the locked size test stop counting the descriptions of skills only the user can start?            [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-30 by spec · **Decided:** 2026-12-30
**Answer (user):** A: the user adds the two lines to tests/test-agent-eval-size-0-10-0.sh, in the skills patch. By the user, 2026-12-30.
**Unblocked:** T1
**Why it matters now:** two locked tests disagree once the skills exist. One limits the text every session loads to 10,731 bytes, and one demands that `size` counts every skill's description. Together the two new ones are 246 bytes, and 3 are free.
**Context:**
- Claude Code leaves such a description out of a session (code.claude.com, skills page, read 2026-12-30), so counting it is wrong.
- `tests/test-context-size-0-10-0.sh` says to shorten the text and not to raise its limit. `tests/test-agent-eval-size-0-10-0.sh` counts every file under `skills/`.
- Tried in a scratch clone: with `size` fixed and a two-line edit to the second test, both pass, and the total stays 10,728.
**Options:**
  A. The user adds two lines to `tests/test-agent-eval-size-0-10-0.sh`, in the same patch as the skills. It then skips a skill with the exact line `disable-model-invocation: true`. No check is removed.
  B. The user raises the limit to 10,977 in the other test. `size` then reports 246 bytes that no session loads.
  C. defer: T1 parks, and the stage can't pass its tests.
**Recommendation:** A because the number stays true and the limit stays where it is. Confidence: high.
  What would change it: Claude Code loading those descriptions after all. If it turns out wrong: revert two lines and T1's commit.
**Timeline impact:** A and B: none. C: S8 moves a night.
