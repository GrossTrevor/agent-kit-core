# Decisions — core-0-10-0-owner

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-owner`.

### D-1: How does the attended mode record that it owns a spec?  [blocks: the S3 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by spec · **Decided:** 2026-12-27
**Answer (user):** A: the scripts claim the spec, when the first attended task starts. No skill edit. By the user.
**Unblocked:** the S3 spec
**Why it matters now:** Hawthorne and Moab can record it in their scripts, but the attended mode is only a skill, and its text is pinned.
**Context:** `kit-status set <slug> task <id> start` already runs at the first attended task and moves the phase (lib/status/write.sh). The ship skill has two sums in tests/fixtures/render-0.4.0.sha256.

**Options:**
  A. The scripts do it: `kit-status set` claims the spec outside a run. No pinned edit. Planning before the first task isn't claimed.
  B. A new kit-status verb, called from the skill's step 1. It claims earlier, but needs a pinned edit before the night, and a lead can forget it.

**Recommendation:** A, because the script holds it even when the model forgets. Confidence: high.
  What would change it: planning one spec in two modes at once. If it turns out wrong: S5 rewrites this skill and can add the call.
**Timeline impact:** A: none. B: one more edit before the night.

### D-2: What happens when a run mode wants a spec that another mode owns?  [blocks: the S3 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by spec · **Decided:** 2026-12-27
**Answer (user):** A: refuse only a real conflict (an unmerged done task, an in-progress task with a live worktree, a live run); otherwise the new mode takes over and it is recorded. By the user.
**Unblocked:** the S3 spec
**Why it matters now:** it is S3's main rule, and S5 and S7 build on it.
**Context:** the campaign already asks for a refusal on an unmerged done task and on an in-progress task with a live worktree (campaign.md, S3). It doesn't say what happens with neither.

**Options:**
  A. Refuse only for a real conflict: those two, or a run that is live. Otherwise the new mode takes over, and the change goes in the history.
  B. Always refuse until the user releases the spec. Safer, but every normal morning hand-back needs a command.

**Recommendation:** A, because hand-backs happen every morning. Confidence: medium.
  What would change it: two attended sessions often sharing a spec. If it turns out wrong: the history shows who took it.
**Timeline impact:** none for either.

### D-3: Does S3 let a campaign adopt a half-finished attended branch?  [blocks: the S3 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by spec · **Decided:** 2026-12-27
**Answer (user):** A: left out of S3 and filed in the backlog. By the user.
**Unblocked:** the S3 spec
**Why it matters now:** it decides whether S3 fits in one night.
**Context:** INBOX-2 item 4 proposes an `- Adopt:` line in campaign.md. S3's exit criteria don't mention it. `hawthorne init --from` already does the underlying work.

**Options:**
  A. Leave it out and file it in the backlog. Moving such a spec into a campaign still needs a merge first.
  B. Include it: a campaign.md format change, lint and tests, about one more medium task.

**Recommendation:** A, because S3 is already full. Confidence: medium.
  What would change it: a half-finished spec the user wants in a campaign soon. If it turns out wrong: it is added later without changing the record.
**Timeline impact:** A: none. B: S3 may spill into a second night.

### D-4: With no owner record, where may kit-status use the branch that the newest run file names?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by planner · **Decided:** 2026-12-27
**Answer (user):** A: the owner's branch everywhere; the newest run file only in `--check` and `handoff`. By the user.
**Unblocked:** nothing else
**Why it matters now:** R12 says everywhere. A locked test forbids it outside `--check`, so T1 as written turns the suite red.
**Context:** `tests/test-status-check-run-ship-0-8-1.sh:340-378` has a run file naming a stage branch and no owner record. It wants `kit-status demo`, `--json`, `--line`, the bare list, `decision list` and `decision show` to print what they print with no run file, and D-2 on the stage branch not to be listed. R18 says no locked test changes. From 0.10.0 every new run writes a record, so the fallback only serves specs whose last run was made by an older version.
**Options:**
  A. Follow the owner's branch everywhere, and the run file only in `--check` (as today) and `handoff` — no locked edit; low risk; a spec whose only run predates 0.10.0 reads as on 0.9.1
  B. R12 as written — a locked edit of that section, which reverses what it checks; old run files can change what old specs print
**Recommendation:** A because new runs lose nothing and old specs can't change. Confidence: high.
  What would change it: an unfinished stage from 0.9.1 that you still want read from its branch. If it turns out wrong: a spec shows main's copy of its files; the fix is one helper.
**Timeline impact:** A none. B needs the locked edit before prep, and about half an hour more in T1.

### D-5: May `kit-status decision answer` refuse on main while an unmerged stage branch holds that spec's log?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by planner · **Decided:** 2026-12-27
**Answer (user):** A: the guard covers `answer` too, only when the stage branch holds decisions.md, and names that branch. One exception to R16. By the user.
**Unblocked:** T1
**Why it matters now:** R16 keeps `decision answer` as on 0.9.1. R12 moves the reads and the fork guard to the stage branch, and `answer` shares both.
**Context:** `dec_write_guard` (`lib/status/decisions.sh:72`) is called by `cmd_dec_add` and `cmd_dec_answer`, so `answer` already refuses for `ship/<slug>`. If `answer` read the stage's log but wrote main's, it could print "recorded" for an entry main's file doesn't have. The locked `tests/test-moab.sh:238-242` answers on main while the stage branch exists but holds no `decisions.md`, so the guard may fire only when the branch holds that file.
**Options:**
  A. The guard covers `answer` too, only when the stage branch holds `decisions.md` — no forked log; you switch branch first, and the message names it; R16 gets this one exception
  B. `answer` reads and writes main's copy, as on 0.9.1 — R16 holds to the letter; an answer to a stage's own question says there is no such entry
**Recommendation:** A because it is the rule `ship/<slug>` already has. Confidence: high.
  What would change it: you often answer stage questions from main before merging. If it turns out wrong: a refusal that names the branch; one condition to undo.
**Timeline impact:** none for either.

### D-6: Should a run whose supervisor died count as stopped, rather than live?  [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by planner · **Decided:** 2026-12-27
**Answer (user):** A: live also needs the supervisor to be alive; an unfinished run whose supervisor died reads as stopped. By the user.
**Unblocked:** T2
**Why it matters now:** design.md counts it as live and says `hawthorne stop` settles it. It doesn't, so R9 could block a spec with no way out.
**Context:** `cmd_stop` (`lib/hawthorne/session.sh:256`) dies with "no run is going here" when the supervisor is gone. Only a resume finishes such a run. For a Moab stage, `mb_sync` keeps it `running`, and `moab resume` then says it is still stopping (`lib/moab/stage.sh:341`). `hw_alive` (`session.sh:13`) already tells the two apart: the pid answers, or the `alive` file is under 90 seconds old.
**Options:**
  A. Live needs `hw_alive`'s rule as well; an unfinished run that isn't alive reads as stopped: R7 shows the resume command and R9's other checks still apply — small; in the seconds between start and the first tick it may read as stopped
  B. Keep the design's table — a crashed run blocks its specs until someone edits its run file by hand
**Recommendation:** A because a crash must not lock a spec. Confidence: high.
  What would change it: a supervisor that can go 90 seconds without a tick. If it turns out wrong: a take-over beside a working run, seen in the spec's history; one function to change.
**Timeline impact:** none for A. B risks a stuck campaign after any crash.

### D-7: Does `hawthorne next` name the review path for every run, or only for a stage's branch?  [blocks: T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by planner · **Decided:** 2026-12-27
**Answer (user):** B: `hawthorne next` names the review path only when the ship branch isn't the plain prefix and slug, so no locked edit is needed. By the user.
**Unblocked:** T4
**Why it matters now:** R15 adds a key to the `spec` step that `hawthorne next` prints. A locked test compares that whole line byte for byte.
**Context:**
- `tests/test-hawthorne-per-session.sh:87` and `:91` hold the exact JSON for a finished `ship/psspec`, a plain run's branch.
- The campaign's scope limits and S3's exit criterion allow a locked edit only when the user makes it before the night. Made then, it turns every fast check red until T4 lands.
- B-179 happened on a campaign stage, whose branch isn't `<prefix><slug>`.

**Options:**
  A. R15 as written, for every run. Needs the two locked lines changed, and a change to the campaign's rule or a red branch until T4.
  B. The key only when the ship branch isn't `<prefix><slug>`. No locked edit. It covers every Moab stage. A plain run's lead isn't told the path, but the missing review still shows under "Needs you".

**Recommendation:** B, because it covers the case that went wrong and needs no locked edit. Confidence: high.
  What would change it: a plain Hawthorne run losing its review the same way. If it turns out wrong: add the key everywhere later, with the two-line edit.
**Timeline impact:** A: a re-plan or a red branch for part of the night. B: none.

### D-8: How should review findings 2 and 4 be closed, given the locked property test?  [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-27 by hawthorne · **Decided:** 2026-12-27
**Answer (user):** Keep A.
**Unblocked:** T3
**Answer (Hawthorne, review in the morning):** Option A. it closes both repros without a locked edit, and it only adds refusals
  To reverse: revert the fix commit that names findings 2 and 4 on the stage branch (cost: one small revert; both findings are open again)
**Why it matters now:** two high findings stay open: a stale recorded branch hides work on another branch, and a live run stops counting once another run is prepared.
**Context:** the plain fixes turn `tests/test-owner-conflict-0-10-0.sh` red. Finding 2 (fall back to commit subjects) fails three property cases: its model expects no look at other worktrees when a branch is recorded. Finding 4 (begun, not current, supervisor alive reads as unknown) fails two: its table says such a run is stopped. The review is `.agent/review/ship/core-0-10-0-s3-core-0-10-0-owner-t3.md`.
**Options:**
  A. Narrower conditions: look at other branches only when the history has a `done` or `reset` for the task; read the run as unknown only when `current` names a run file that exists. No locked edit, and only more refusals.
  B. The plain fixes, with the user editing the test's model at a check-in. Wider refusals; the findings stay open until then.
  (C. defer — ship both as known limits)
**Recommendation:** A because it covers both repros and only adds refusals. Confidence: medium.
  What would change it: a stale branch with no `done` or `reset` in the history. If it turns out wrong: a repro shows a take-over with unmerged work; one condition to widen.
**Timeline impact:** A: a short fix round tonight. B: waits for the check-in. C: none.
