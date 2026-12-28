# Decisions — core-0-10-0-briefs

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-briefs`.

### D-1: How is an incomplete brief refused before an agent starts?   [blocks: the S4 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by lead · **Decided:** 2026-12-27
**Answer (user):** A: two commands, kit-info brief template and kit-info brief check <file>, and no hook. By the user, 2026-12-27.
**Unblocked:** nothing else
**Why it matters now:** S4's exit criterion 2 wants a check that refuses a brief with a part missing. Where the check sits decides the code, the reviews and what you must install.
**Context:**
- A brief needs six parts: objective, reading list, owned files, verify commands, stop rules, report format (campaign.md, S4).
- Today the skills only ask that a brief names the spec's path in some kits (`skills/hawthorne/SKILL.md`, the loop, step 3). Leads write the rest by hand.
- `kit-info result-check <file>` is the pattern: silent when fine, one line a problem.
- The eval tasks are frozen, but each try may run any Bash command in its sandbox (core-0-10-0-measure D-5 A), so a new command can be measured.
**Options:**
  A. Two commands: `kit-info brief template` prints the structure and `kit-info brief check <file>` refuses an incomplete one. The skills tell the lead to write the brief to a file, check it, then point the agent at it. A lead that skips the step isn't stopped.
  B. A, plus a hook on every agent start that refuses one without a checked brief. It can't be skipped, but it is a new guard with its own review, and it also stops small ad hoc agents.
  (C. defer: a template only, and exit criterion 2 fails.)
**Recommendation:** A, because it is one night's work and the sweep shows whether leads follow it. Confidence: high.
  What would change it: leads skipping the check. If it turns out wrong: B can be added on top of A's check.
**Timeline impact:** A: none. B: S4 probably needs a second night. C: a re-plan.

### D-2: Which skill and agent texts change in S4?   [blocks: the S4 spec, your locked edit]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by lead · **Decided:** 2026-12-27
**Answer (user):** A: three texts, the planner and the overstreet and hawthorne skills, with their six sums. The user applies them. By the user, 2026-12-27.
**Unblocked:** your locked edit
**Why it matters now:** these texts are pinned, so you apply the edit with its render sums before the night. More texts mean more to read, and more that the sweep has to judge at once.
**Context:**
- Pinned: every `agents/*.md` and `skills/*/SKILL.md`, two sums each (`tests/fixtures/render-0.4.0.sha256`).
- The leads' texts are the overstreet and hawthorne skills. The planner must write the pinned table (B-202).
- Each worker already has its own final-message rule. The implementer's is three lines; the reviewer's is a fixed verdict.
- D-6 A of the campaign: the sweep keeps or drops the change, and one commit a text lets one be dropped alone.
**Options:**
  A. Three texts, six sums: the planner, and the overstreet and hawthorne skills. The brief carries the report format, so the workers' texts stay.
  B. A, plus fixed final-message headings in the implementer, test-writer and verifier: six texts, twelve sums. Leads parse reports more easily, but the format is then in two places.
  (C. defer: the planner only. The check exists, but nothing tells a lead to use it.)
**Recommendation:** A, because it meets every exit criterion with the smallest edit. Confidence: high.
  What would change it: the sweep showing workers ignore the brief's report format. If it turns out wrong: B is a later edit of three texts.
**Timeline impact:** A: about ten minutes of yours. B: about twenty. C: none, but S5 has less to build on.

### D-3: Which other parts of IB-13 does S4 build?   [blocks: the S4 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by lead · **Decided:** 2026-12-27
**Answer (user):** A: none of the three in S4; file them in the backlog. By the user, 2026-12-27.
**Unblocked:** the S4 spec
**Why it matters now:** IB-13's triage lists more than S4's exit criteria ask for, and a stage has to fit one night.
**Context:** `~/kits/INBOX-2.md` section 13 also proposes:
- a shared file of the interfaces as built, which every brief points to;
- an effort table: which model and effort by task size and risk;
- the planner reporting how many tasks can run side by side, so a lead skips worktrees when it is one.
The eval harness, its largest part, shipped in S1. The first sweeps passed 30 of 30, so they can't show that a cheaper model is as good (core-0-10-0 D-6).
**Options:**
  A. None of the three. File them in the backlog; S4 is the brief, its check, B-202 and B-273.
  B. The interfaces file only: a section of the brief's reading list, and a rule that the lead keeps the file up to date.
  C. All three. The effort table changes models without a way to measure the loss.
  (D. defer: the same as A.)
**Recommendation:** A, because every exit criterion is met without them. Confidence: medium.
  What would change it: harder eval tasks (IC-10) that can compare models. If it turns out wrong: each is its own small task later.
**Timeline impact:** A: none. B: about an hour of the night. C: probably a second night.

### D-4: When does the kit-info range in AGENTS.md move to 3,41?   [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-28 by hawthorne · **Decided:** 2026-12-28
**Answer (user):** Keep A, by the user, 2026-12-28.
**Unblocked:** T1
**Answer (Hawthorne, review in the morning):** Option A. three locked tests compare AGENTS.md with the help output, so the line belongs with T1's change
  To reverse: revert the one-line AGENTS.md commit on the stage branch (cost: one commit, no other file)
**Why it matters now:** T1's two new help lines move the range. Locked tests compare AGENTS.md with the help output, so T1's verify command and every fast run stay red until AGENTS.md follows.
**Context:**
- plan.md gives AGENTS.md to T4, which depends on T1 to T3. Its recount says no test compares the range with AGENTS.md. That is wrong: `tests/test-kit-info-notify-test.sh`, `tests/test-slots-kit-info.sh` and `tests/test-tools-check.sh` do.
- AGENTS.md itself says to adjust the range when a header changes length.
- No test or fixture has to change.
**Options:**
  A. The lead moves the range on the stage branch right after T1's merge, one line. T4 keeps its other AGENTS.md lines.
  B. Leave it to T4. T1 can't pass its verify command, and three red tests can hide other failures all night.
  (C. defer: the same as B.)
**Recommendation:** A, because it is the line the tests ask for and it touches no other task. Confidence: high.
  What would change it: a test that pins the old range. If it turns out wrong: revert the one-line commit.
**Timeline impact:** none for A. B parks T1, and T3 and T4 with it.
