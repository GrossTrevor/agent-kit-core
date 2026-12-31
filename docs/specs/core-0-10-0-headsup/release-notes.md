# core-0-10-0-headsup: release notes

Tell a live run something, or have it skip work (IB-2, B-26). Built from requirements.md (R1-R27), design.md, plan.md's
"Defaults taken", D-1 A and the code on the stage branch. The release's own CHANGELOG.md, VERSION and MIGRATION.md
text is S10's.

Heads-ups have only run in tests, with stub leads, and no real run has used them. A hold is enforced by the script.
The rest of a heads-up is only text, and nothing shows that a real lead heeds it.

## CHANGELOG lines

**New: `hawthorne headsup` tells a live run something, or has it skip work (R1 to R9)**
- `hawthorne headsup --text '<text>'`, or `--text-file <f>`, records a short heads-up on the live run and prints its id.
- `--hold <spec>` or `--hold <spec>/<task>` also has the run skip that pending work. `--expect-base-move` says that the
  base branch will move.
- `hawthorne headsup --release H-<n>` takes one out of force, also while the run is stopped.
- A text is one line of at most 200 characters, and a run takes at most 20 heads-ups, released ones included.
- A run can't send or release one. You can, and so can a session of yours outside a run.

**What the lead sees, and what a hold does (R10 to R19)**
- `hawthorne next` shows the heads-ups in force with each task or spec it hands out. They never change the spec, the
  plan, the overlay or the delegation rules, and never answer a decision.
- A held task isn't handed out, and `task start` on it exits 3. It stays pending and uses no try. A task in hand goes
  on: `hawthorne stop` interrupts it.
- When only held or parked work is left, the run wraps up what it finished and stops with `all-parked`.
- When a hold is released while the lead wraps up that spec as partial, the wrap-up is refused (exit 2), and `next` hands
  out the freed work (D-2).
- A list of heads-ups that can't be read holds every pending task.

**What you see (R20 to R25)**
- `hawthorne status` lists the heads-ups in force, and `hawthorne resume` the holds still in force.
- The morning report has a "Heads-ups" section, and lists held tasks under "Needs you".
- A base branch that moved is still reported as MOVED with "check it", with the heads-up that expected it.
- A heads-up's text goes into no push and no heartbeat.

## MIGRATION text

- No new adapter key and no changed default. No added or changed skill, agent, overlay rule, allow rule or stop reason.
- One new `hawthorne` verb, `headsup`, in a new file a kit gets with the release, `lib/hawthorne/headsup.sh`.
- `headsup` joins your Hawthorne commands in the run's guard and the kit's shell guard. Both treat it as they treat
  `hawthorne stop`.
- The run file gets a `headsups` field with the first heads-up. Without one, `next`, `task start`, `status`, the run
  file and the report are as they were before.
- `hawthorne --help` keeps its number of lines.

## Test files

From `git diff --name-only main HEAD -- tests/`:

- New: `tests/test-headsup-send-0-10-0.sh`, `tests/test-headsup-guard-0-10-0.sh`, `tests/test-headsup-next-0-10-0.sh`,
  `tests/test-headsup-prop-0-10-0.sh`, `tests/test-headsup-report-0-10-0.sh` and `tests/test-headsup-review1-0-10-0.sh`.
- The user's locked edit: `tests/test-kit-guard-bash-0-6-2.sh`, `headsup` in the pinned verb list (commit `c7d3e71`,
  D-1).

No mock changed.

## Known limits

- A script of the lead's can edit the list in the run file, to drop a hold or to add an expected base move, as it could
  change a task's status.
- A hold can wrap up a spec at once, when nothing else in it is ready. It can't be released after that, and the work is
  left for the next run.
- A campaign's stage that a hold ended with `all-parked` is finished for Moab, and `moab resume` doesn't restart it. Its
  held work goes to a re-plan.
- A heads-up waits for the lead's next step, which can be an hour or more away.
- No real run has used it.
- A held task that was started and then failed is pending in the run file, but `kit-status` still shows it as in
  progress (review r1, F3). `kit-status` has no action that puts a started task back (B-389).
- After a hold, the command says that the spec is wrapped up at the lead's next step. When another spec goes first, that
  comes later, and the hold can be released until then (B-390).
- Closing the terminal at the moment `hawthorne headsup` writes can leave `.agent/hawthorne/.lock` behind. Later writes
  to the run then refuse, with the command that removes it, until it's gone (B-386).
- A hold released in the instant that `next` records `all-parked` is lost for that night (B-387).
- When `next` can't write its answer, on a full disk for example, it exits 0, where 0.9.1 exits 1 (B-388).
- A run already told to stop still wraps up a spec whose hold was just released.
- An older `hawthorne` reads the heads-ups as an unknown field, and ignores their holds.
- In a run folder that can't be written, `next` still prints its answer, then waits about 10 seconds trying to record
  that a heads-up was shown.
- The kit's shell guard and the run's guard both gained the verb. A run's lead that writes it in command position is
  refused.
