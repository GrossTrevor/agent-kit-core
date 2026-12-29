# Decisions — core-0-10-0-judge

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-judge`.

### D-1: Who runs the judge's command during a night, the lead or the supervisor?   [blocks: the S6 plan]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-29 by lead · **Decided:** 2026-12-29
**Answer (user):** A: the lead runs the one line the script prints, then calls hawthorne decide again. By the user, 2026-12-29.
**Unblocked:** the S6 plan
**Why it matters now:** it decides what S6 builds. The script can't run the judge itself: `hawthorne decide` runs in the lead's sandbox, where the web kit hides the Codex login.
**Context:**
- The reviewer's second opinion already runs as a bare `codex exec` line outside the sandbox (`agents/reviewer.md`, step 5).
- Tried today: `codex exec` with an output schema wrote a valid answer file, and the run guard let that command through while it refused the Write tool, a redirect and `cp` on the same file.
- The supervisor (`lib/hawthorne/session.sh`) runs outside the sandbox, in your shell's environment. S7 changes that loop next.
- campaign.md, S6: a judge that can't run or can't be read must refuse.
**Options:**
  A. The lead runs one line the script prints, then calls `hawthorne decide` again. No guard, hook, overlay or run-loop change. A lead set on forging the answer could still do it with a script of its own, as it could edit the run file today.
  B. The supervisor runs it when `decide` leaves a request. The lead never touches the answer's command, but the request and answer files stay in a folder it can write. It adds a run-loop change with its own review, and runs a command outside the sandbox on the lead's request.
  (C. defer: no judge in 0.10.0, and S6 is dropped by a re-plan.)
**Recommendation:** A, because it stops the same honest mistakes with far less new code in the riskiest file. Confidence: high.
  What would change it: a night where a lead wrote its own answer. If it turns out wrong: B can reuse A's question, schema and checks.
**Timeline impact:** A: none, one night. B: probably a second night. C: one night shorter.
