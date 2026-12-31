---
description: Drive one story from its current phase all the way to a merged-ready PR
model: opus
argument-hint: <story-id>
allowed-tools: Bash(bash scripts/phase.sh:*), Bash(bash scripts/gates.sh:*), Bash(bash scripts/attest.sh check:*), Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*), Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(bash scripts/check-boundaries.sh:*), Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*), Bash(bash scripts/ci-local.sh:*), Bash(bash scripts/task.sh:*), Bash(bash scripts/story.sh:*), Bash(bash scripts/run-status.sh:*), Bash(bash scripts/procedure.sh:*), Bash(git:*), Read, Grep, Glob, Edit, Write, Task
---

Story: $ARGUMENTS[0]

Current harness state:
!`bash scripts/phase.sh show`
!`bash scripts/procedure.sh $ARGUMENTS[0] --parts phase,returns,rules`

Act as the **lead-po** orchestrator and run this story through every phase to
REVIEW without stopping for approval between phases. Follow exactly the same
per-phase procedure as `/advance-story` — the phases, the dispatches, the
verification and the rules are identical. That procedure's block for the
current phase is printed above, and on entering each later phase, after
`bash scripts/phase.sh set`, you read its block with
`bash scripts/procedure.sh $ARGUMENTS[0] --parts phase`. The only difference is that you
keep going. That includes how the story is read: never the whole file, but its
frontmatter and the sections each phase needs, per the table
`bash scripts/procedure.sh $ARGUMENTS[0] --parts head` prints, with
`bash scripts/story.sh section $ARGUMENTS[0] <name>`. A block not shown above is
`bash scripts/procedure.sh $ARGUMENTS[0] --parts <PHASE>` (on a return to RED, the
test-developer brief is in `PLANNED`).

**Start where the story is.** The block printed above is the one that
leaves the story's current phase, so a story at RED, GREEN or GATES is
continued from there and not started again. First read what the story
already records for the phase it is in, and do only what is missing.
A dispatch whose result is in the story, and whose runs
`bash scripts/attest.sh check` calls `fresh` with the `exit:` its block
asks for, is not made again.
A phase with no such record has not finished, whatever the frontmatter
says: finish it before you leave it.
A story at REVIEW or DONE is not driven: report its phase and its PR,
relay `bash scripts/plan.sh <id>` as printed, and stop.

To move one phase and stop, the user runs `/advance-story <id>` instead.

Two steps in that procedure are ordered for a reason, and running without
approval between phases is exactly when they get quietly reordered:

- **RED ends with `bash scripts/gates.sh --fast`; GREEN ends with the full
  run, `bash scripts/attest.sh -- bash scripts/gates.sh`.** In RED not for a
  pass — the test gates should be red — but to see whether the tests are
  admissible to the gates that will judge them. In GREEN the full run is that
  question and the verdict at once. The coverage gate runs the same tests
  instrumented, which is slower than the test command and slower again on CI.
  A suite can pass RED, pass GREEN, pass every local gate, and still fail a
  required gate in CI on a timeout nobody measured. GATES runs the full gates
  again only when `bash scripts/attest.sh check -- bash scripts/gates.sh` is
  not `fresh` with `exit: 0` or the story's `## Gate results` shows no
  passing run on that tree, after the deferred verifications and
  `bash scripts/mutate.sh --check`.
- **The subagent runs them; you check the record.** RED runs the test command
  and `--fast` through `bash scripts/attest.sh --`; GREEN runs the full gate
  run, and the test command unless a configured gate already runs it word for
  word, and nothing in front of the full run on the closing tree, `--fast`
  included. When a dispatch
  returns, `bash scripts/attest.sh check -- <the same words>` says whether that
  run was made on the tree as it is now. For a dispatch's runs you run only
  `check`, except the two runs GATES makes yours (below); run the command
  itself, directly, only when the answer is not `fresh`, and say in the story
  which it was; `fresh` says it ran
  here, not that it passed, so read `exit:`, `last:` and the log it names.
- **GATES → REVIEW opens with a review of the diff and its callers**, by the
  `diff-review` skill on a fresh `lead-po` dispatch on the DIFF-REVIEW row,
  its model read from `bash scripts/plan.sh models $ARGUMENTS[0]`, and goes on only on
  `Verdict: Ship.`; each finding carries a `Route` label that you follow and
  check with `bash scripts/classify.sh`, never choose, as step 1 of
  advance-story's GATES → REVIEW says. `bash scripts/selftest-needed.sh` decides whether
  `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`, the suites the
  diff can break, runs at all - only when the diff touches a `harness`
  path; on `skip` its line goes into `## Notes` and the full self-test
  still runs in CI, on the PR or, where the step is `selftest.sh --ci`, on
  its schedule.
  On `run`, `bash scripts/selftest-needed.sh --where` says where: on `ci`
  nothing is started here, its line goes into `## Notes`, the
  `selftest-windows` job runs the suites on the pull request, and the pull
  request is not ready until that check has succeeded on its head commit
  and its log shows the suites ran, as REVIEW → DONE says; on `local` the
  run is made here.
  When it runs, it is started before the review is dispatched
  and runs detached beside the review, while the story is still at GATES;
  a fix the review routes leaves it running and is dispatched at once, and
  the runs that check it, `bash scripts/gates.sh` and then a new self-test,
  start when the old self-test exits. The full run,
  `SELFTEST_JOBS=4 bash scripts/selftest.sh`, takes its place only in the
  three cases advance-story's step 2 names. You run the full gates and the
  self-test yourself, each through `bash scripts/attest.sh --` with the Bash
  tool's `run_in_background`, and check each with
  `bash scripts/attest.sh check` - for the self-test,
  `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`;
  a failing gate or suite goes to a `feature-developer` on the GATES row.
  `bash scripts/check-boundaries.sh` is your own run too. Then it sets the phase before
  committing, runs `bash scripts/check-boundaries.sh`, and pushes and opens
  the PR. A suite the story never touched can fail on its change, and CI runs
  them all. `check-boundaries.sh` reads the phase out of the *committed*
  frontmatter, so a commit made while the story still says `phase: GATES` is
  one CI rejects — intermittently, depending on when that job runs, which is
  worse than always.

- **A return to RED ends with pasted red, not with a note saying it went red.**
  A corrected test runs for the first time against code that already satisfies
  it, so it passes immediately and forever; the Test Developer earns it by
  mutating the specific behaviour it pins, watching that assertion fail,
  reverting, and pasting the output into `## Regressions`. `check-boundaries.sh`
  refuses the PR otherwise. The entry is headed `R-<n>` and carries its
  `**Adjudicated R-<n>:**` record; a return no review finding routed gets an
  ADJUDICATE dispatch before the test changes, mechanical returns included,
  as `/advance-story` says. GREEN on re-entry may legitimately be a no-op you
  verify yourself rather than delegate.
- **GREEN confirms the negative-control values RED recorded**, not just that
  the control tests pass. RED could not run them: its suite failed at import.
- **A claim that the contract is wrong is adjudicated before it is accepted,
  and not by you.** When a subagent reports that an acceptance criterion, a
  threshold or a frozen test is wrong, dispatch a fresh `lead-po` on the
  ADJUDICATE row of `models.conf` (the model from
  `bash scripts/plan.sh models <id>`), as `/advance-story` says: it reproduces
  the claim on different inputs, without reusing the claimant's code, and
  answers upheld or rejected. An upheld claim's `## Regressions` or
  `## Amendments` entry carries the record it writes,
  ``**Adjudicated <id>:** `<model>` (resolved <name>), ...``; a rejected one
  gets a line in `## Notes` and no entry. An entry that follows a diff-review
  finding or a PR-feedback item routed `RED` or `AMEND` was adjudicated by that
  dispatch, and its record names it. Running unattended is exactly when this
  gets skipped, and it is the difference between a correct escalation and a
  plausible excuse for not failing.
- **A mutation table in the handoff is a claim until you run one.** When RED
  says the suite discriminates, run **one** mutation it predicts a count for —
  the one whose predicted catch is a single assertion — with
  `bash scripts/mutate.sh <file> '<expression>' -- <test command>`, against the
  one suite that holds that assertion. It restores the file and verifies the
  restore; compare the count and confirm green. Unattended is when this gets
  skipped too, and when a hand-rolled `sed -i` leaves a mutation in the tree.
  That one run, the story's deferred verifications and nothing more is the
  budget (`rules.md`, "Mutation work per story"); the rest of the table, and
  every assertion that passed on arrival, is `/audit-mutations`' work, which
  this loop never starts.
- **A required gate that reports `BLOCKED` (exit 3) is one of the reasons to
  stop and ask.** The environment would not let it start, so it has no verdict;
  do not retry it on a hunch, and do not treat it as a code defect. The path —
  a PO decision recorded in the story's `## Notes`, REVIEW with the gate
  *pending CI*, DONE only once the PR's CI run for it is quoted there, on one
  line carrying the gate id and the run URL — is in `/advance-story`.
- **PLANNED → RED is a `lead-po` dispatch on the PLANNED row**, briefed with
  advance-story's checklist, not work you do inline. It cannot ask the user
  anything, so its questions come back to you and you put them to the user;
  read the `Contract`, `Deferred verifications` and `Model guidance` it wrote,
  and record the model it resolved to, before you commit at PLANNED.
- **PLANNED → RED pins the `## Contract` and lists the callers of every changed
  signature.** RED cannot find those callers itself: the old signature still
  exists during RED, so they still compile and never appear in its typecheck.
- **PLANNED → RED names the required gate that would fail if the artifact
  broke.** If only an optional gate can, `required_gates` gets it before the
  phase moves. Every required gate once passed over a story none of them had
  exercised.

Stop and ask the user only when:

- an acceptance criterion is ambiguous and the readings lead to different code;
- a required gate fails in a way that needs a product decision, or reports
  `BLOCKED` for anything other than a tool you can install;
- the epic's done-when needs something no story so far delivers, so this story
  has to close the gap;
- the tests turn out to be wrong, so the story must return to RED;
- the story is bigger than one cycle and needs splitting;
- something outside the story is broken and fixing it would exceed this scope;
- a diff-review finding is routed `AMEND`: the criterion is the user's to
  change, under `## Amendments`;
- an ADJUDICATE dispatch upholds a claim against an acceptance criterion:
  the amendment is the user's to approve.

Never resolve one of those by guessing in order to keep the loop running.

Between phases, state in one line which phase you are entering and why the
previous one is genuinely complete — with the command output that proves it, not
an assertion that it passed.

At the end, report the PR link first, then these five lines, each as short
as what it reports allows:

- **Tests:** the test files RED wrote or changed, the number of tests
  in each, and for every acceptance criterion the test that covers it.
- **Deferred verifications:** each entry's id, its owner phase and
  `passed` or `WAIVED` with the reason, as the story records it.
- **Changes of course:** every return to RED, adjudication, amendment
  and contract block RED amended, each in half a line, or `none`.
- **Review:** the diff review's verdict, and each finding with its
  route and what was done.
- **Gates:** the full gate summary, each gate that failed on the way
  and what fixed it, and anything deliberately left out.

Last, what to run next: the output of `bash scripts/plan.sh after $ARGUMENTS[0]`, relayed as printed.
The story is at REVIEW by then, so it appears under `In flight:`. Report as
`rules.md`, "Reporting to the user" says.
