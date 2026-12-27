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
