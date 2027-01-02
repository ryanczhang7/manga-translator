---
description: Make a small fix on a quick branch and open its PR, without a story
model: opus
argument-hint: "[what to fix; empty takes items from the follow-ups list]"
---

Fix: $ARGUMENTS

Do this yourself, in this session; dispatch no agent. With nothing named above,
take as many items from `docs/backlog/follow-ups.md` as fit the limits. Name each
item you skip because a limit refuses it, and say it needs `/plan-story`.

**Stop, change nothing and name `/plan-story`** when:

- a story is active in this checkout (`bash scripts/phase.sh show`);
- the change needs more than 20 counted lines (added plus deleted; tests,
  documents and VERSION are free), a lint or type suppression, a deleted test,
  or a path the limits refuse: the phase lock, gate scripts and settings, tool
  settings, workflows, story files, dependency manifests;
- it changes project source and no test. That is refused, a comment fix included;
- it touches security: sign-in, permissions, secrets, checks on input. No script
  sees this one, so you decide it.

Otherwise:

1. Branch `quick/<slug>` from an up-to-date main.
2. When behaviour changes, write the test first, run that one test, watch it
   fail and keep the output. Then fix it and run that test again.
3. Delete the line of each list item you did. In the harness's own repository,
   also bump `.claude/harness/VERSION`.
4. Commit. Unless only documents changed, one message carries the evidence:
   - `Seen to fail: <test>` at the start of a line, with the failing output
     below it, indented by four spaces; or
   - `No behaviour change: <reason>` at the start of a line.
5. Run `bash scripts/check-boundaries.sh`. It holds the branch to these limits
   and names what breaks one. Never rename the branch to get past it. No full
   gate run or self-test here: CI runs them.
6. Push, and open a pull request that says what, why and the evidence in a few
   lines.

Report as `rules.md`, "Reporting to the user" says: the pull request, that the
user merges it once CI passes, and last, what to run next from
`bash scripts/plan.sh after`.
