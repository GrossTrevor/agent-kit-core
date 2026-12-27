READY for the user's day step and merge: review r1 approves (8253571, with Codex) and `agent-verify full` PASS on 3382bed. Needs attention: the after-sweep hasn't run and must say KEEP before the merge, and four low review findings are left, two of them about the approved rules text

# Evidence: core-0-10-0-context (campaign core-0-10-0, stage S2)

Branch `ship/core-0-10-0-s2-core-0-10-0-context`, from `main` at 5579ebc. Reviewed at 8253571. After it come only the merge
commits, `docs/specs/backlog.md`, the release notes' Known limits and this file. Hawthorne run 20261226T211829Z.

`kit-status core-0-10-0-context --line`, read before the spec was wrapped up:

```
core-0-10-0-context: tasks in progress · 4/5 tasks · M1 2026-12-26 no estimate · next: agent — finish T5
```

## Needs attention

1. **The after-sweep decides the merge (R15).** Nothing here shows how agents behave on the shorter text. The user runs the
   sweep from main's harness on this branch, then `compare --rule diet` against `base-0.9.1-c`. On DROP, the commit behind the
   loss is reverted; the release notes list each commit and the locked test block that goes with it.
2. **Two findings are about the text the user approved, so the night left them.** Both are in the backlog (B-313, B-314).
   - R1-1: CORE-RULES now says any question parks the task, while the `hawthorne` skill lets the lead decide one inside the
     delegation rules. It errs on the safe side. A wording that fits is ready: "nobody can answer, so never ask or wait: an
     undecided question or a blocked command parks the task" (10,731 bytes, exactly the limit).
   - R1-2: `mark` lost the word "explicitly". Putting it back needs about 8 bytes cut elsewhere.
   - Changing either before the sweep means the sweep measures the final text.
3. **B-315 and B-316** hold the other two findings: `decision list` is named first even where the kit isn't on (R1-3), and `kit-info render`
   exits 0 when an adapter value names an unknown key (R1-4, older than this branch).
4. **T2 adds one line to what an unattended run may do without a prompt:** exactly `kit-status decision template`. The review
   tried 34 other spellings and commands against the gate, and all were denied.
5. **The change report says RISK** (16 files, 10 items): the two rules files, which are the stage's subject, and eight
   "untested: file" lines, because no stack module covers shell files. `tests/run.sh` ran every new test file. No migration,
   dependency change or deleted test, and no changed hook or installer.
6. **Two slips by the night's agents, neither in a commit.**
   - A test-writer made its first scratch copy in `/tmp/claude-1000/p`, which another session had already made. The three files
     that were there (`big`, `t`, `probe.sh`) keep their old dates. A file with the same name as one of the core's could have
     been overwritten, and that can't be ruled out. The directory was left as it is.
   - The lead overwrote three scratch drafts from an earlier night, `.agent/tmp/bl-r1-1.md` to `bl-r1-3.md`, without reading
     them. That folder is ignored by git, so they can't be restored. They were input files for backlog entries.

## Verification

| head | what | result |
|---|---|---|
| 3382bed, the finished stage | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 8 files)`; tests/run.sh 452 of 452, shellcheck clean on 544 files; semgrep and the secret scan clean |
| 3382bed | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 8 files)`; tests/run.sh 452 of 452 |
| T4's merge | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 8 files)`; tests/run.sh 452 of 452, shellcheck clean on 544 files |
| T3's merge | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 7 files)`; tests/run.sh 451 of 451, shellcheck clean on 543 files |
| T1's merge, 8cd6b3f | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 6 files)`; tests/run.sh 450 of 450, shellcheck clean on 542 files |
| T2's merge, 39bba30 | `agent-verify fast` | `VERIFY fast: PASS (2 steps; untested: 3 files)`; tests/run.sh 449 of 449, shellcheck clean on 541 files |

Each task's own verify files also passed in its implementer's worktree, and again inside `tests/run.sh`. "Untested: files" means
that no stack module covers shell and markdown files. No e2e or formal model applies (plan.md).

## Tasks and tests

| task | code | tests (checks) |
|---|---|---|
| T2 the overlay row | b59f724 | 97904e3 `test-hawthorne-overlay-brief-template-0-10-0.sh` (40) |
| T1 `kit-status decision template` | 3b8c22a | c10504e `test-status-decision-template-0-10-0.sh` (361) |
| T3 CORE-RULES.md | e4dfd21, c732225, 9e14791, e77fa05, a1575c3 | 30db785 `test-core-rules-diet-0-10-0.sh` (179) |
| T4 WORKFLOW-RULES.md | a323ae3 | 287c5ee `test-context-size-0-10-0.sh` (137) |
| T5 docs | 8253571, 3382bed | `test-release-files.sh`, `test-clean.sh` |

Each new test was red before its change and green after it.

## Review

`.agent/review/ship/core-0-10-0-s2-core-0-10-0-context.md`, with its repros beside it.

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| 1 | 8253571 | approve | R1-1 to R1-4, low | all four filed in the backlog; R1-3 is also in the release notes |

Codex ran twice: `codex review --base main` had nothing to act on; `codex exec` said fix-needed, with R1-1 and one finding the
reviewer dropped, because the locked render sums already catch it. There was no second round: nothing but docs changed after
the first.

## Exit criteria

| # | result | evidence |
|---|---|---|
| 1 | pass | T1 to T5 done; tests/run.sh with shellcheck in the `full` run above |
| 2 | pass | `tools/agent-eval.sh size`: 15,330 bytes at v0.9.1, 10,728 here, 30.0% less |
| 3 | pass | five commits in CORE-RULES.md, one in WORKFLOW-RULES.md, one for the descriptions (cd760db, the user's); each reverts without a conflict |
| 4 | pass | `git diff --name-status main HEAD -- tests agents skills hooks`: added files, and the overlay fixture in 0fedb9f, the user's edit (D-3 A). git shows one author for every commit, so it can't prove who made it |
| 5 | pass | `release-notes.md`; review r1 with Codex; every finding is in the backlog |

## The user's day step (R15)

It spends money: the baseline cost $7.19 for the same 30 tries. While it runs, leave the main checkout on its commit and start
no `agent-verify`. The baseline used Claude Code 2.1.358 with Opus 5.6 and Sonnet 5.6; use the same if you can.

---

**Step 1 — Go to main, for its harness** (expect: `Switched to branch 'main'`)
```bash
git -C ~/kits/agent-kit-core switch main
```

---

**Step 2 — Check the tasks are readable** (expect: ten tasks, and no `task.json is missing`)
```bash
~/kits/agent-kit-core/tools/agent-eval.sh list
```

---

**Step 3 — Run the sweep** (in your own terminal; expect: 30 tries under the label `diet-0.10.0`)
```bash
~/kits/agent-kit-core/tools/agent-eval.sh run --label diet-0.10.0 --core ship/core-0-10-0-s2-core-0-10-0-context --keep
```

---

**Step 4 — Compare it with the baseline** (expect: `KEEP`; on `DROP`, don't merge, and read a failed plan-dag try first, B-311)
```bash
~/kits/agent-kit-core/tools/agent-eval.sh compare base-0.9.1-c diet-0.10.0 --rule diet
```

---

## Not verified

- How agents behave on the shorter text: that is the sweep.
- How Claude Code itself matches the new allow rule. Only the core's gate was tested, and tonight's run used the installed 0.9.1.
- The tests on the tree with one commit reverted. Only that each revert applies cleanly.
