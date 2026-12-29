# Decisions — core-0-10-0-modes

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-modes`.

### D-1: Who works out the next step when a mode's command gets a name?            [blocks: the S5 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-28 by spec · **Decided:** 2026-12-28
**Answer (user):** A, by the user, 2026-12-28.
**Unblocked:** nothing else
**Why it matters now:** it decides what the night builds. If it's guessed wrong, S5 is either nothing but text, or a verb nobody needs.
**Context:**
- S5's exit criteria say each mode's command names the next step from the owner record (`docs/specs/core-0-10-0/campaign.md`, S5).
- `kit-status <slug>` names one next step, for the mode that has the spec (`lib/status/view.jq`, `next_action` and `owner_step`). It can't say what comes next in another mode.
- S3's take-over check runs only when work starts (`hawthorne init`, `kit-status set … start`), after the spec talk is over.
- AGENTS.md: the script owns anything that must hold when the model doesn't.
- INBOX-2 section 4 allowed at most one new read-only verb.

**Options:**
  A. A read-only `kit-status route <mode> <name>`. The three skills run it and do what it says. Testable on both mocks, about two tasks of code.
  B. Text only: each skill reads `kit-status <slug> --json` and works it out. No new verb and a shorter night, but three copies of the rules, and a lead can get one wrong.
  (C. defer: the same as B.)

**Recommendation:** A, because one tested table can't send an unapproved spec to a run, and three texts can. Confidence: high.
  What would change it: wanting no new verb before 1.0. If it turns out wrong: the verb is read-only, so removing it and three paragraphs undoes it.
**Timeline impact:** A: none, it fits one night (an estimate). B: a night about half as long.

### D-2: Are the stage skills, spec and verify, hidden from the slash menu in 0.10.0?            [blocks: the S5 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-28 by spec · **Decided:** 2026-12-28
**Answer (user):** A, by the user, 2026-12-28. Hiding goes to the backlog.
**Unblocked:** the S5 spec
**Why it matters now:** it changes which pinned files you edit before the night, and what your kits' users see after the release.
**Context:**
- You wrote that skills like spec, plan and ship become agent-only (`~/kits/INBOX-2.md`, "users only call how they want the work to be done").
- Its triage proposed hiding `/verify` and keeping `/spec` visible for one release, with a pointer (section 8, Open decisions).
- S5's exit criteria say the old commands keep working.
- `user-invocable: false` hides a skill from the menu; the model can still call it (section 8, from Claude Code's docs; not tried here). It saves no tokens.
- You typed `/web-spec` 28 times and `/spec` 5 times in the transcripts section 8 counted.

**Options:**
  A. Hide nothing in 0.10.0. The front doors arrive first; hiding goes to the backlog for a later release.
  B. Hide `/verify` now and keep `/spec` visible: one more line in a text you edit anyway, but a typed `/verify` stops working.
  C. Hide both now. Cleanest menu, but it breaks a command you use, and an exit criterion would have to change.

**Recommendation:** A, because the new way in is untried and hiding saves nothing but menu lines. Confidence: medium.
  What would change it: a crowded menu bothering you now. If it turns out wrong: one line a skill, in a later release.
**Timeline impact:** none for A or B. C: a campaign edit and its approval today.
