---
name: parallel-stories
description: How to run two stories at once, one worktree each, and how to ask which pairs are safe to run together. Read it before starting a second story in a second worktree.
---

# Two stories at once

**One worktree, one story, one lock.** The lock is already per-worktree:
`.claude/state/*` is gitignored and a git worktree has its own working
directory, so each gets its own `current-story.env`, its own gate stamp and its
own copy of the harness. Nothing is shared and nothing coordinates them.
The hooks follow the session rather than `CLAUDE_PROJECT_DIR`. They read the
tree holding the session's `cwd`, and a write into another worktree of the same
repository is judged by *that* worktree's lock, whether it comes by absolute
path, by `cd`, or into a nested `.claude/worktrees/<name>`. The denial then
carries a `worktree:` line.

```bash
git worktree add ../adh-WORLD-015 -b story/WORLD-015-slug   # a tree per story
bash scripts/doctor.sh          # says which worktree you are in, and whether
                                # its harness release matches the main checkout
```

**Before you pick the second story, ask which pairs are safe:**

```bash
bash scripts/plan.sh conflicts
```

It compares the file paths two stories declare and reports `CONFLICT`, `clear`
or `UNKNOWN`. **It reads each story's `touches:` frontmatter first**, and falls
back to the paths its `## Contract` mentions only when `touches:` is absent or
`[]`. `touches:` is written when the story is cut, so it is the one declaration
that exists before anyone has started — fill it (`story-authoring` says how).

**`UNKNOWN` is not `clear`.** A story with neither a filled `touches:` nor a
written `## Contract` declares nothing, and every pair involving it is
unjudgeable — the stories that predate the field, for a start. When you see it:

- fill `touches:` for both stories — one line of frontmatter, and the thing
  that makes the answer mechanical; or
- judge the pair by hand, and treat two stories that touch the same script as a
  conflict until you have read both.

A story that declares both gets a `DRIFT` line for each path on its Contract's
`**Writes:**` line that its `touches:` does not cover. It is a warning, never a
refusal. It reads only the `**Writes:**` line, not every path the prose
*mentions*, so a Contract with no `**Writes:**` line gets no DRIFT at all.

Never read `UNKNOWN` as permission. The command exits non-zero only on a real
`CONFLICT`, precisely so that the ordinary unjudgeable case does not train you
to ignore it.

**A conflict the tool cannot see.** `plan.sh conflicts` judges declarations,
not diffs, so a story that strays outside its own `## Contract` strays into the
other worktree's story with nothing reporting it. Nothing checks a declaration
against the diff it produced yet.

**Refreshing.** `bash scripts/refresh-harness.sh` updates the tree it is run
in and leaves the others alone — correct, but it means two worktrees can sit on
different harness releases, running different hooks and different gates. That is
what `doctor.sh`'s `worktree` row reports. Refresh each tree you intend to keep,
and remember a refresh inside a worktree lands as an uncommitted diff on that
worktree's story branch.

## Holding the worktrees together

These rules are the orchestrator's: the session running `/advance-story` or
`/complete-story`. "As above" in the first of them means the one-story
dispatch of the procedure that `bash scripts/procedure.sh <id>` prints.
In "Two PRs at REVIEW", "as above" means the way the procedure's GREEN → GATES
step 5 runs the full gates: the orchestrator runs it itself, through
`bash scripts/attest.sh -- bash scripts/gates.sh` with the Bash tool's
`run_in_background`, then checks it with
`bash scripts/attest.sh check -- bash scripts/gates.sh`;
`bash scripts/procedure.sh <id> --parts GREEN` prints that step.

**Parallelism is a capability, not the default.** With one worktree, which is
every project until the user asks for or creates a second, nothing in this
section applies: pick one story and dispatch it exactly as above. Never create
a worktree to make work parallel on your own initiative.

When the user has more than one worktree (`git worktree list`), each worktree
runs one story under its own lock, gate record and harness copy. Holding them
together is your job, and these rules cover it.

**Choosing what runs together.** Candidates are the stories `plan.sh next` does
not call `blocked`. Pairs are the lines of `bash scripts/plan.sh conflicts
--pairs`, which prints `<id><TAB><id>` for each `clear` pair and nothing else.
Blocked stories are already left out. Select only from those lines: a pair
that is not printed is not selectable, whether the table calls it `CONFLICT` or
`UNKNOWN`. **UNKNOWN is not permission.** Either get the story's `touches:`
filled or run the stories one after another. For three or more worktrees, every
pair within the chosen set must be a line of `--pairs`. Stories already in
flight count as members of that set. Empty output means nothing may pair, so
run one story at a time. Do not parse the human table; `--pairs` is there so
you never have to.

**Dispatching into a worktree.** The worktree is checked out on the story's
`branch:`. Before dispatch, run `bash scripts/phase.sh show` *in that worktree*.
If it names a different `STORY_ID`, refuse, and say which story you found
there. `No active story` or the selected story itself means you may proceed.
This check is yours to make, because `phase.sh set` overwrites an active story
rather than refusing. Its branch guard names a branch, not a story, and is only
a backstop. Give the subagent the worktree's absolute path and tell it to run
every command from there: its shell starts elsewhere, and a `scripts/gates.sh`
run from the wrong tree judges the wrong story.

**When one fails a gate.** The failing story takes its usual route
(`/advance-story`). Every other in-flight story finishes the phase it is in,
stops at that boundary and is not advanced. A subagent is never cut off
mid-phase. Write a line in each stopped story's `## Notes`: the phase it stopped
at and which story failed which gate in which worktree. Then report every
story: its worktree, the phase it stopped at, and why it stopped. Resume the
stopped stories only once the failure is understood, because a gate failure can
have a cause the stories share. Nothing may stop without a record, and one
story's failure must not go unmentioned in the others.

**Two PRs at REVIEW.** Report a merge order and the reason for it. Use a
dependency or backlog order when one exists. If neither exists, say so, and
put first the PR that has the smaller effect on the other branch. Say plainly
that the second PR's gates ran against a tree without the first. Never say or
imply that the two were verified together, because no gate here has seen them
together. **The position this harness takes: the second PR waits for the
first to merge.** After the user merges the first, merge the updated `main`
into the second branch in its worktree - a merge, not a rebase, because the
branch is already published and a rebase would need a force-push. Run
`bash scripts/gates.sh` there, as above, commit its record with the story still at
REVIEW, push, and only then report the second PR ready. That merged tree is the
tree `main` will have after the second merge, so this one gate run is the joint
verification, and it costs one run per extra PR. Nothing forces it until you
merge: the stamp is checked at the PR head, so a second PR left behind `main`
stays green. Once `main` brings the first PR's code in, the old stamp no
longer matches the tree and `check-boundaries.sh` refuses it, so the re-run is
not optional. If the merge
conflicts, or the gates fail, the pair was jointly wrong even though its
declarations were clear. Treat that as a gate failure in the second story, and
say that is what it was. The user merges both PRs. You never merge.
