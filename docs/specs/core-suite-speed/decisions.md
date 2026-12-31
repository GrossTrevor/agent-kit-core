# Decisions — core-suite-speed

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-suite-speed`.

### D-1: Does this ship in 0.10.0, or in 0.10.1 after the campaign?            [blocks: planning, dates]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-29 by lead · **Decided:** 2026-12-29
**Answer (user):** A: 0.10.0, built by day on its own branch and merged before S10. By the user, 2026-12-29.
**Unblocked:** planning, dates
**Why it matters now:** the web kit gets nothing until a release is synced, and the campaign's scope is closed unless a check-in re-plans it.
**Context:** `docs/specs/core-0-10-0/campaign.md` ends with S10 on 2027-01-04 and lands 2027-01-05 at the earliest, target 2027-01-08. The roadmap puts 0.10.1 on 2027-01-11 with "no default changes", and skipping a vendored suite is a default change. IC-4 (0.12.0) already plans the per-file seconds; that half would move here.
**Options:**
  A. 0.10.0, built by day on its own branch and merged before S10. The remaining nights gain from any speed-up. Risk: more day work during the campaign, and one more thing S10 waits for.
  B. 0.10.1, after the campaign. Nothing touches the campaign. It bends 0.10.1's "no default changes" rule, and the web kit waits about a week longer.
  C. defer: treated as B.
**Recommendation:** A because a minor release may change a default and the remaining nights each run the suite several times. Confidence: medium.
  What would change it: a campaign night slipping, which uses the spare days. If it turns out wrong: the branch isn't merged by S10, and it moves to 0.10.1 at no cost.
**Timeline impact:** A: none if merged by 2027-01-04. B: 0.10.1 grows by about two days of work (a guess).

### D-2: Is Docker asked before the services start, or only after they fail to?            [blocks: T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-29 by lead · **Decided:** 2026-12-29
**Answer (user):** A: ask first, with the one-line edit to the Docker stub in tests/test-slot-verify.sh made by the user. By the user, 2026-12-29.
**Unblocked:** T5
**Why it matters now:** the locked `tests/test-slot-verify.sh` (lines 324 to 327) fails if `docker` is called for anything except the one `compose up`, so asking first needs your edit.
**Context:** `lib/verify/e2e.sh:81` runs `need docker`, which only looks on PATH. In this session's sandbox `docker` is on PATH and `docker info` says "permission denied" on the socket, so "docker works" passes and the next step fails.
**Options:**
  A. Ask first. "docker works" runs `docker version` with a 10 s limit and fails with the reason. You add one line to that test's docker stub, so it answers `version` without logging it. No assertion changes.
  B. Ask only after `compose up` fails, and rename the first step "docker is installed". No locked edit. A Docker that hangs still hangs the start step.
  C. defer: B.
**Recommendation:** A because the step then means what it says, and you already apply a patch to `tests/run.sh` for this spec. Confidence: medium.
  What would change it: you want no edit to that test. If it turns out wrong: it's one step, small to undo.
**Timeline impact:** none for either.

### D-3: May tests/test-verify-modes.sh get the same one-line Docker stub edit as tests/test-slot-verify.sh?            [blocks: T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-30 by lead · **Decided:** 2026-12-30
**Answer (user):** A: the user adds the same one-line stub edit to both locked tests, in one patch, before the merge. By the user, 2026-12-30.
**Unblocked:** T5
**Why it matters now:** D-2 A named one locked test. A second one breaks in the same way, so T5 can't be green with only that edit.
**Context:** both tests have a Docker stub that logs every call and expect exactly one call, `compose up` (`tests/test-verify-modes.sh:374-376`, `tests/test-slot-verify.sh:324-327`). Tried in a scratch clone on 2026-12-30: with Docker asked first, `test-verify-modes.sh` fails 21 checks. With one added line in its stub, which answers `version` before logging, all 295 pass. No assertion changes.
**Options:**
  A. The user applies the same one-line stub edit to both locked tests, in one patch, before core-suite-speed merges.
  B. Go back on D-2 A: ask Docker only after `compose up` fails. No locked stub edit at all, but a Docker that hangs still hangs the start step.
  C. defer: T5 waits, and the rest of the spec goes ahead without it.
**Recommendation:** A because it is the edit D-2 A already accepted, in one more file. Confidence: high.
  What would change it: not wanting a second locked test touched. If it turns out wrong: revert one line and T5's commit, minutes.
**Timeline impact:** none for any option.
