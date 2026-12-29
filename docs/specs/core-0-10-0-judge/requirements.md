# core-0-10-0-judge: a second opinion on overnight decisions

Stage S6 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IB-1 (B-31). It depends on S4, merged. S7 builds on it.

Open decisions: none. D-1 A (`decisions.md`, answered by the user on 2026-12-29): the lead runs the judge's command.

Defaults taken, for the user to correct at approval:
- Off unless the kit sets the new key. No kit gets a judge by upgrading.
- Every decision that passes the floor goes to the judge, low risk included. This repo's run files hold 38 overnight decisions, about one a
  night, 28 of them low risk.
- The judge passes a decision at `high` or `medium` confidence, as the floor does for the lead's own.
- One ask for each decision in a run. There is no second try after a refusal, a timeout or a bad answer: the task parks.
- The judge sees the question, its context and its options, but not the recommendation or the lead's answer.
- Agreement shows in the morning report. Counting it across runs in `kit-metrics` goes to the backlog.

## Context

- Overnight, the lead writes the brief, recommends an option, rates its own confidence and the risk, and then decides. The floor
  (`hw_brief_floor`, `lib/hawthorne/run.sh`) checks those words. Nothing independent looks at the choice before it is built.
- The triage (`~/kits/INBOX-2.md`, section 1) settled on one independent check by another model family, which can only add refusals.
- A run can't start another Claude session (`lib/hawthorne/policy.sh`), so the judge is another tool, such as Codex.
- `hawthorne decide` runs in the lead's sandbox. A kit that hides the judge's login there, as the web kit does, can only run it as a
  bare command its settings exclude from the sandbox, which is how the reviewer's second opinion runs.

The reader is the lead of a Hawthorne run, and the user, who reads in the morning what was decided and what the judge refused.

## Requirements

### The key

R1. An adapter key `DECISION_JUDGE_CMD`, empty by default, SHALL hold the judge's command. It takes three placeholders, all required:
`<prompt>`, `<schema>` (the answer's JSON schema) and `<out>` (the file the answer goes to). A repo's config SHALL NOT set it.

R2. WHILE the key is empty, `hawthorne decide` SHALL behave as on 0.9.1: the same exits, output, log entries and run file.

R3. IF the key can't be read, lacks a placeholder, holds an unknown one, or is a command a run may never run THEN `hawthorne decide` SHALL refuse
every decision, and `kit-info health` SHALL FAIL with the reason.

### Asking

R4. The floor SHALL run first, on the brief and on its entry in the log, with the messages it has today. The judge SHALL NOT be asked about a
decision the floor refuses.

R5. WHEN a decision passes the floor and hasn't been put to the judge in this run THE command SHALL file the brief, write the question,
print the exact judge command as one line, record that it asked, and exit 4. It SHALL NOT record a decision.

R6. The question SHALL be built from the entry in the log. It SHALL hold the heading, the context and the options, and SHALL NOT hold the
Recommendation, the lines under it, or the lead's answer.

R7. The printed command SHALL hold no text from the brief: only the key's value with the three placeholders filled in by the script.

### Answering

R8. WHEN `hawthorne decide` runs again for a decision it has asked about THE command SHALL read the judge's answer and record the decision
only if the answer names the same option, at `high` or `medium` confidence.

R9. IF the answer is missing, isn't a regular file, is over 64 KiB, isn't one JSON object of the schema's shape, names no option of the brief, says
`none`, disagrees or is `low` THEN the command SHALL refuse with exit 3, say which, and print the park step.

R10. IF the entry in the log or the lead's option changed after the judge was asked THEN the command SHALL refuse with exit 3.

R11. Once the judge has refused a decision, the same run SHALL refuse it every time, whatever the answer file says later.

R12. [PROPERTY] For any brief, answer file, risk and judge's answer, a decision that `hawthorne decide` records with the key set SHALL also be one it
records with the key empty.

R13. The judge's text SHALL only ever be data: never run, never used in arithmetic or as a path, stripped of control characters and cut to 300
characters before it is printed or stored.

### What the user sees

R14. The run file SHALL record for each question the D-id, the lead's option, the judge's option, its confidence, its reason and the outcome.

R15. The morning report SHALL show the judge's option and confidence with each decision it passed. For each one it refused it SHALL show both
options and the judge's reason, or why there was no answer. WHILE the key is empty, the report SHALL be as on 0.9.1.

R16. The dry run SHALL show the judge's command as REFUSED when a run may never run it, as it does for the reviewer's second opinion.

### The lead's text and the locked edits

R17. The hawthorne skill SHALL tell the lead what exit 4 means: run the printed line as the whole command, with a 10 minute timeout, then run
the same `hawthorne decide` again; and never write the answer file or retry a refused judge.

R18. The user SHALL make the locked edits on the stage branch before the night: the skill with its two render sums, and one line for the new key in each
of `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`. The planner names any other, after a recount against every test on HEAD.

### What must not change

R19. No guard, hook, overlay rule, supervisor or run-loop code SHALL change, and no skill, agent or command SHALL be added.

R20. EVERY locked test SHALL pass unchanged, apart from R18's edits. The text loaded in every session SHALL NOT grow.

R21. No test and no night task SHALL start a real judge: tests put a stub first on `PATH` and stop if it isn't the one found.

## Out of scope
- Judging anything else: reviews, hand-offs, or whether a task is done.
- Jev or another new vendor. The key can name any command that writes the answer file.
- Setting the key in a kit. That is the kit's change, when it takes 0.10.0.
- Counting agreement across runs in `kit-metrics`.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-29 |
| M2 | S6 finished overnight | 2026-12-30 |
| M3 | S6 merged | 2026-12-30 |
