#!/usr/bin/env bash
# Tests for scripts/check-boundaries.sh - the half of CI that judges the
# COMMIT rather than the code.
#
# It reads a story file as it was committed and as it stands on the base
# branch, so every case here is a real two-branch repository: a base commit, a
# story branch, and a diff between them.
#
# fixture-only: .claude/harness/VERSION
#   writes its fixture's own copy, base and branch; never reads the real one.
# fixture-only: .claude/hooks/phase-guard.sh .claude/settings.json
#   the same: paths a quick branch changes in its fixture (HARNESS-187).

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_project_fixture)"
trap 'rm -rf "$FIX" "${KB:-}" "${K_NS_COPY:-}" "${K_DECOY:-}" "${H130F:-}"' EXIT

git -C "$FIX" -c user.email=t@t -c user.name=t branch -M main >/dev/null 2>&1

# The fixture's own branch decides which story is under test, so the CI
# variables that override that have to be cleared - otherwise this suite reads
# the story id out of the branch of whatever PR is running it, finds no story,
# and exits before reaching a single one of the checks below. It passes locally
# and fails on a runner, which is the failure mode the harness spends the rest
# of its documentation warning about. PR_HEAD_SHA goes for the same reason: it
# would recompute the gate hash at a commit in the real repository.
#
# run_boundaries sets BOTH $out and $rc, because they are two different claims
# and this suite spent its whole life making only the first. It passed 52/52
# against a check-boundaries.sh mutated to `exit 1` unconditionally - a script
# refusing every pull request it was ever handed - and it passes today with the
# two-claimant rule downgraded from `problem` to `note`, because `note` prints
# the same words. The status is what CI acts on; the message is only what the
# author reads. A helper that returns the output through a command substitution
# cannot carry the status back, which is why this one sets globals instead.
run_boundaries() { # sets $out and $rc
  out="$( cd "$FIX" && GITHUB_HEAD_REF= PR_HEAD_SHA= bash scripts/check-boundaries.sh main 2>&1 )"
  rc=$?
}

# refused <what> <needle>   Reads $out and $rc from the run just made. Both
# halves, always: a message with exit 0 is a warning nobody is stopped by, and a
# non-zero exit carrying the wrong message sends the next person to the wrong
# rule. The needle has to be on one line that begins `FAIL  ` (HARNESS-175):
# anywhere in the output, an `ok` line that says the words satisfied it, and
# nearly every fixture here exits 1 for want of a gate record whatever it says.
refused() {
  local line said=0
  while IFS= read -r line; do
    case "$line" in
      "FAIL  "*) case "${line#"FAIL  "}" in *"$2"*) said=1 ;; esac ;;
    esac
  done <<< "$out"
  if [ "$said" -eq 0 ]; then
    _bad "$1" "expected a FAIL line saying: $2
actual:                    $out"; return
  fi
  if [ "${rc:-0}" -eq 0 ]; then
    _bad "$1" "said '$2' but exited 0, so CI would merge this"; return
  fi
  _ok "$1"
}

# accepts_manifest <what>   The other direction, where the run legitimately
# still exits non-zero: these fixture stories carry no ## Gate results, so the
# gate-record rule refuses them for a reason that has nothing to do with the
# manifest. What is asserted is therefore the absence of THIS rule's refusal,
# not a clean exit.
accepts_manifest() {
  case "$out" in
    *"outside the test-dependency block"*) _bad "$1" "refused: $out" ;;
    *) _ok "$1" ;;
  esac
}
commit_all() { git -C "$FIX" add -A >/dev/null 2>&1
               git -C "$FIX" -c user.email=t@t -c user.name=t commit -qm "${1:-wip}" >/dev/null 2>&1; }

# story_on_branch [type] [extra-frontmatter-line] [phase]   Writes
# docs/backlog/stories/T-1.md on a fresh story branch cut from main, with the
# body on stdin appended after the frontmatter. Defaults: type feature, no extra
# line, phase REVIEW - which writes the same bytes the argument-free form always
# wrote, so every call site that passes nothing is unchanged (HARNESS-054). The
# phase argument is HARNESS-062's: a rule that runs at REVIEW|DONE needs a DONE
# fixture, or dropping DONE from its case label survives (audit mutant B07).
story_on_branch() {
  local type="${1:-feature}" extra="${2:-}" phase="${3:-REVIEW}"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
  git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
  mkdir -p "$FIX/docs/backlog/stories"
  {
    printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: %s\nstatus: todo\nphase: %s\nbranch: story/T-1-fixture\n' "$type" "$phase"
    [ -n "$extra" ] && printf -- '%s\n' "$extra"
    printf -- '---\n\n'
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
    cat
  } > "$FIX/docs/backlog/stories/T-1.md"
  commit_all "story T-1"
}

# HARNESS-037. The 3g and 3h refusals say WHAT counts as a pasted result,
# because an agent that pasted its result as prose with inline backticks was
# told "paste the output" and had no way to learn the rule but to read
# has_pasted_output. The clause is the story's C-1, byte for byte, and it is the
# same in both messages. Pinned as WHOLE lines (grep -cxF, fixed string,
# anchored both ends): the refused helper matches a substring, so a message
# that dropped a word of the rule - "four spaces" for "exactly four spaces" -
# would still satisfy every refused needle in this file.
BLOCK_RULE='a line beginning with three backticks or three tildes (a fence), or a line indented by exactly four spaces - a tab does not count, nor does inline code in backticks, nor anything inside an HTML comment.'
# want_3g <section>   The whole output line 3g prints for fixture story T-1.
want_3g() {
  printf 'FAIL  story T-1: ## %s describes something without showing it. What counts as showing it is the shape, not the words: %s Paste the output as such a block - the failure a reverted mutation produced, or the before/after measurement taken under the gate command. A test corrected while the implementation exists has never been observed to fail, and a description of red is not red.' "$1" "$BLOCK_RULE"
}
WANT_3H="FAIL  story T-1: ## Deferred verifications has no result and no waiver. The phase that owned it has passed and nothing says what happened. What counts as a result is the shape, not the words: $BLOCK_RULE Paste the output as such a block - what was mutated and what failed - or write WAIVED with the reason. This is the control that makes a threshold or a round trip mean anything; skipping it silently is the failure it was filed against."
# whole_line <what> <line>   Reads $out from the run just made: <line> appears
# in it exactly once, as a whole line. A count, on a here-string, never a pipe.
whole_line() {
  assert_eq "$1" 1 "$(grep -cxF -- "$2" <<< "$out")"
}

# HARNESS-175. What block 3h says, whole. dv_says compares EVERY line of the run
# that holds `## Deferred verifications`, in order, with the lines given: so
# each line is pinned whole, and their number and order with it, and a line that
# names the wrong entry has nowhere to hide. dv_exit is the exit status, with
# every FAIL line that is NOT this block's beside it: "exited 1" means this
# block only where that list is empty.
dv_says() { # <what> <expected line>...
  local what="$1" want; shift
  want="$(printf '%s\n' "$@")"
  assert_eq "$what" "$want" "$(grep -F '## Deferred verifications' <<< "$out")"
}
dv_exit() { # <what> <status>
  assert_eq "$1" "exit $2; other FAIL lines: none" \
    "exit $rc; other FAIL lines: $(awk '/^FAIL/ && !index($0, "## Deferred verifications") { n++; print } END { if (!n) print "none" }' <<< "$out")"
}
# The section judged whole (C-3), today's words.
DV_OWNED='ok    ## Deferred verifications names the phase that owns each entry'
WANT_3H_OWNER="FAIL  story T-1: ## Deferred verifications does not declare an owner. Write 'Owner: GATES' (or RED, GREEN, REVIEW) beside what it verifies. A phase merely NAMED in the prose is not an owner - the template asks you to say why the phase that wants it cannot run it, so 'RED cannot run this' would otherwise discharge this check while naming nobody."
# The section judged entry by entry (C-2).
dv_no_owner() { # <id>
  printf '%s' "FAIL  story T-1: ## Deferred verifications: $1 does not declare an owner. Write 'Owner: GATES' (or RED, GREEN, REVIEW) in that entry, on or below a line that begins **$1. An owner declared in another entry, or above the first entry, does not count: each entry is judged by itself."
}
dv_no_result() { # <id>
  printf '%s' "FAIL  story T-1: ## Deferred verifications: $1 has no result and no waiver. What counts as a result is the shape, not the words: $BLOCK_RULE Paste the output as such a block below a line that begins **$1 - what was mutated and what failed - or write WAIVED with the reason in that entry. A result or a waiver in another entry, or above the first entry, does not count: each entry is judged by itself."
}
dv_waits() { # <id>
  printf '%s' "  ## Deferred verifications: $1 is owned by REVIEW and has no result yet. That is not refused while the story is at REVIEW, where the result may need the open pull request; it is refused once the story is DONE. Paste the result below a line that begins **$1, or write WAIVED with the reason in that entry, in the story's next commit."
}
dv_done() { # <k>
  if [ "$1" -eq 1 ]; then printf '%s' 'ok    ## Deferred verifications carries a result or a waiver for its 1 entry'
  else printf '%s' "ok    ## Deferred verifications carries a result or a waiver for each of its $1 entries"; fi
}
# dv_body [<tag>...]   A section on stdin, with some lines taken out. A line
# `@<tag> text` is `text`, and is dropped where <tag> is an argument;
# `@-<tag> text` is the opposite, there only where <tag> is an argument. `@T `
# is a tab, which no editor can then turn into spaces, and `@E text` is `text`
# with a space, a tab and a carriage return after it. (Git Bash's awk drops the
# last on reading, so only a run elsewhere, CI's for one, sees it.)
dv_body() {
  awk -v drop=" $* " '
    /^@T / { print "\t" substr($0, 4); next }
    /^@E / { print substr($0, 4) " \t\r"; next }
    /^@-?[0-9]+/ {
      t = $0; sub(/ .*/, "", t); rest = substr($0, length(t) + 2); t = substr(t, 2)
      neg = (substr(t, 1, 1) == "-"); if (neg) t = substr(t, 2)
      if ((index(drop, " " t " ") > 0) != neg) next
      print rest; next
    }
    { print }'
}

# ---------------------------------------------------------------------------
describe "a return to RED has to show the red"

# The first non-negotiable is a property of an assertion, not of a phase. On a
# corrective RED the implementation already exists, so the corrected assertion
# passes on its first execution and passes forever unless somebody deliberately
# breaks what it pins. Prose saying that happened is not evidence that it did.
story_on_branch <<'EOF'
## Regressions

The seaFloorM test asserted a RangeError the rule does not require. Corrected
to a floor below sea level, and it passes now.
EOF
run_boundaries
refused "described but not shown" "## Regressions describes something without showing it"

story_on_branch <<'EOF'
## Regressions

The seaFloorM test asserted a RangeError the rule does not require. Corrected
to a floor below sea level. Probed by mutating the guard to compare against
zero, which is the bug the test names:

```
 x compares seaFloorM against the document's sea level, not against zero
 Tests  1 failed | 27 passed (28)
```

Reverted; `git diff` clean.
EOF
run_boundaries
assert_contains "shown in a fence" "ok    ## Regressions carries pasted output" "$out"

story_on_branch <<'EOF'
## Regressions

Corrected the AC-4 helper, which was too slow for the coverage gate. Before and
after, both under `bash scripts/gates.sh --gate coverage`:

    AC-4 property test   4,275 ms  ->  367 ms

Thresholds, seeds and numRuns untouched; the measured statistics are identical.
EOF
run_boundaries
assert_contains "shown as an indented measurement" "ok    ## Regressions carries pasted output" "$out"

# The section is optional. A story that never returned to RED omits it, and
# the template's own commented-out block is not a claim about anything.
story_on_branch <<'EOF'
## Notes

One clean cycle.
EOF
run_boundaries
case "$out" in
  *"## Regressions"*) _bad "an absent section is not a failure" "complained anyway: $out" ;;
  *) _ok "an absent section is not a failure" ;;
esac

story_on_branch <<'EOF'
## Regressions

<!-- REQUIRED if this story ever returned to RED after GREEN or GATES; omit
     otherwise. One block per return:
       * which test, what it asserted, and what was wrong with it
       * what earns it, since "watched it fail" cannot apply once the
         implementation exists -->
EOF
run_boundaries
case "$out" in
  *"## Regressions"*) _bad "an untouched template block is not a claim" "complained anyway: $out" ;;
  *) _ok "an untouched template block is not a claim" ;;
esac

# HARNESS-037 AC-1. A reverted mutation, reported in prose - complete, honest,
# and in the one shape the check cannot see. The refusal has to say what shape
# it CAN see, or the author learns the rule by reading the predicate.
story_on_branch <<'EOF'
## Regressions

The seaFloorM test was corrected to a floor below sea level. Probed by mutating
the guard to compare against zero: the corrected test failed, one failure out
of twenty-eight, and the guard was reverted with cmp clean.
EOF
run_boundaries
refused "AC-1: a reverted mutation in prose is refused" "## Regressions describes something without showing it"
whole_line "AC-1: the 3g refusal for ## Regressions is exactly the line the contract gives, naming what counts" \
  "$(want_3g Regressions)"

# HARNESS-037 AC-3. The message states a rule; these pin that the rule it states
# is the rule the check applies, in both directions. Each passes against today's
# detection - they pin behaviour this story must NOT change - and DV-2 and DV-3
# in the story are what earn them, at GATES.
#
# (a) "three tildes" counts: a ~~~ fence is accepted. DV-3 flips this one.
story_on_branch <<'EOF'
## Regressions

Probed by mutating the guard to compare against zero:

~~~
 x compares seaFloorM against the document's sea level, not against zero
 Tests  1 failed | 27 passed (28)
~~~

Reverted.
EOF
run_boundaries
assert_contains "AC-3 (a): a block fenced with three tildes counts as pasted output" \
  "ok    ## Regressions carries pasted output" "$out"

# (b) "a tab does not count": the only indented line is led by a TAB, written
# with printf so no editor can quietly turn it into spaces. DV-2 flips it.
printf '## Regressions\n\nProbed by mutating the guard to compare against zero; the run printed:\n\n\tTests  1 failed | 27 passed (28)\n\nReverted.\n' | story_on_branch
run_boundaries
refused "AC-3 (b): a result indented by a tab is refused" "## Regressions describes something without showing it"
whole_line "AC-3 (b): and the refusal is AC-1's whole line" "$(want_3g Regressions)"

# (c) "nor anything inside an HTML comment": the only fence lies inside a
# comment, and prose follows. DV-2 flips it.
story_on_branch <<'EOF'
## Regressions

<!-- the shape to use:
```
 x the test name
```
-->
Probed by mutating the guard to compare against zero, and the test failed.
Reverted.
EOF
run_boundaries
refused "AC-3 (c): a fence inside an HTML comment, then prose, is refused" "## Regressions describes something without showing it"
whole_line "AC-3 (c): and the refusal is AC-1's whole line" "$(want_3g Regressions)"

# ---------------------------------------------------------------------------
describe "the story comes from GITHUB_HEAD_REF where CI sets it"

# On a pull_request the checkout is a detached merge commit, so the branch name
# says "HEAD" and names no story; CI passes the real one in GITHUB_HEAD_REF.
# Pinned here because this suite was written without it, inherited the variable
# from the runner, and silently checked nothing at all.
story_on_branch <<'EOF'
## Regressions

Described, not shown.
EOF
head_sha="$(git -C "$FIX" rev-parse HEAD)"
git -C "$FIX" checkout -q --detach "$head_sha" 2>/dev/null
out="$( cd "$FIX" && GITHUB_HEAD_REF=story/T-1-fixture PR_HEAD_SHA= bash scripts/check-boundaries.sh main 2>&1 )"; rc=$?
assert_contains "a detached checkout still finds the story" "story T-1 is in REVIEW" "$out"
git -C "$FIX" checkout -q story/T-1-fixture 2>/dev/null

# ---------------------------------------------------------------------------
describe "a PR is opened from REVIEW, as committed"

# This is why /advance-story sets the phase BEFORE committing. phase.sh set
# rewrites the frontmatter; this script reads the frontmatter back out of the
# commit; so a commit made while the story still said GATES carries GATES to
# CI no matter what the working tree says afterwards. Committing first passed
# whenever the PR happened to be opened before this job ran, which is worse
# than always failing: it taught one project that the order was cosmetic.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
mkdir -p "$FIX/docs/backlog/stories"
printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: GATES\nbranch: story/T-1-fixture\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n' \
  > "$FIX/docs/backlog/stories/T-1.md"
commit_all "T-1 committed before the phase was set"
run_boundaries
refused "a commit carrying GATES is refused" "a PR should be opened from REVIEW or DONE"

# ---------------------------------------------------------------------------
describe "the same rule covers gate probes"

story_on_branch <<'EOF'
## Gate probes

Broke the import boundary and the lint gate failed, as expected. Reverted.
EOF
run_boundaries
refused "a gate probe described but not shown" "## Gate probes describes something without showing it"
# HARNESS-037 AC-1, second case: the probe above is a reverted mutation told in
# prose, and the same refusal names the same rule for this section.
whole_line "AC-1: the 3g refusal for ## Gate probes is exactly the line the contract gives, naming what counts" \
  "$(want_3g 'Gate probes')"

# ---------------------------------------------------------------------------
describe "acceptance criteria are frozen"

# The anchor case: this is what 3d exists for, and it also proves the suite is
# reading the base branch rather than the working tree.
git -C "$FIX" checkout -q main 2>/dev/null
mkdir -p "$FIX/docs/backlog/stories"
printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: PLANNED\nbranch: story/T-1-fixture\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n' \
  > "$FIX/docs/backlog/stories/T-1.md"
commit_all "T-1 planned"

git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works differently now.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n' \
  > "$FIX/docs/backlog/stories/T-1.md"
commit_all "T-1 review"
run_boundaries
refused "changed criteria with no amendment" "## Acceptance criteria differ from main"

# ---------------------------------------------------------------------------
describe "criteria freeze at the last committed PLANNED state (HARNESS-033)"

# Law 6 freezes criteria once a story LEAVES PLANNED, and advance-story.md calls
# PLANNED the last phase in which they may change freely. 3d used to compare
# with the base branch whatever the phase, so a story merged to main at PLANNED
# and refined on its own branch before RED was refused (the manga-translator
# field case, issue #97 finding B) - and a story new in its PR, which is every
# story this repository has run, had no freeze at all. The baseline is now the
# state immediately before the FIRST commit that left PLANNED (else the base),
# and nothing after that commit is consulted.
#
# Every history is built commit by commit, one fresh story id per case, so a
# case that needs "new in the PR" cannot find its id on main. Base copies are
# committed on main and main is put back at the end of the block, so nothing
# below this describe sees them.
#
# "Accepted" is two claims: no criteria refusal, and the exact ok/note line.
# Never exit 0 - these stories carry no ## Gate results, so 3e refuses them.
crit_main_before="$(git -C "$FIX" rev-parse main)"

# crit_write <id> <phase> <criteria> [amendment]   The story file, as it stands
# in the working tree. Its branch: frontmatter is the fixture branch, or 3c
# refuses, and the branch name is where 3d's story id comes from.
crit_write() {
  mkdir -p "$FIX/docs/backlog/stories"
  {
    printf -- '---\nid: %s\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: %s\nbranch: story/%s-fixture\n---\n\n' "$1" "$2" "$1"
    printf -- '## Acceptance criteria\n\n- **AC-1** - %s.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n' "$3"
    [ -n "${4:-}" ] && printf -- '\n## Amendments\n\n%s\n' "$4"
  } > "$FIX/docs/backlog/stories/$1.md"
}
# crit_base <id> <phase> <criteria>   Commits the story on main: the base copy.
crit_base() {
  git -C "$FIX" checkout -q main 2>/dev/null
  crit_write "$1" "$2" "$3"
  commit_all "$1 on main at $2"
}
# crit_branch <id>   A fresh story/<id>-fixture cut from main.
crit_branch() {
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D "story/$1-fixture" >/dev/null 2>&1
  git -C "$FIX" checkout -q -b "story/$1-fixture" 2>/dev/null
}
# crit_commit <id> <phase> <criteria> [amendment]   One committed state. Sets
# $c7 to the first seven characters of the full commit id - not rev-parse
# --short, which can print more.
crit_commit() {
  crit_write "$@"
  commit_all "$1 at $2"
  local c; c="$(git -C "$FIX" rev-parse HEAD)"; c7="${c:0:7}"
}
# run_boundaries_against <base-ref>   run_boundaries with the base ref chosen,
# for AC-6's unwalkable base. Sets $out and $rc.
run_boundaries_against() {
  out="$( cd "$FIX" && GITHUB_HEAD_REF= PR_HEAD_SHA= bash scripts/check-boundaries.sh "$1" 2>&1 )"
  rc=$?
}

# AC-1, the field case: main holds the story at PLANNED v1; the branch refines
# it at PLANNED, then moves on. Today this is refused with `differ from main`.
crit_base T-31 PLANNED "criteria v1"
crit_branch T-31
crit_commit T-31 PLANNED "criteria v2"; p7="$c7"
crit_commit T-31 RED     "criteria v2"
crit_commit T-31 REVIEW  "criteria v2"
run_boundaries
assert_not_contains "AC-1: a refinement committed at PLANNED on the branch is not refused" \
  "## Acceptance criteria differ from" "$out"
assert_contains "AC-1: the criteria are judged against the branch's PLANNED commit" \
  "ok    acceptance criteria unchanged since the last committed PLANNED state ($p7)" "$out"

# AC-2, first case: a return to PLANNED after RED cannot move the baseline.
# New in the PR; today it is skipped as "nothing to freeze".
crit_branch T-32
crit_commit T-32 PLANNED "criteria v1"; first7="$c7"
crit_commit T-32 RED     "criteria v1"
crit_commit T-32 PLANNED "criteria v2"
crit_commit T-32 RED     "criteria v2"
crit_commit T-32 REVIEW  "criteria v2"
run_boundaries
refused "AC-2: a flip back to PLANNED is refused against the FIRST PLANNED commit, not the second" \
  "## Acceptance criteria differ from the last committed PLANNED state ($first7)"

# AC-2, second case: the story had already left PLANNED on main. A PLANNED
# commit on the branch comes after the freeze and cannot reopen it.
# (Control: passes today, and must still pass under DV-1.)
crit_base T-33 RED "criteria v1"
crit_branch T-33
crit_commit T-33 PLANNED "criteria v2"
crit_commit T-33 REVIEW  "criteria v2"
run_boundaries
refused "AC-2: a story already past PLANNED on main cannot be reopened by a PLANNED commit on the branch" \
  "## Acceptance criteria differ from main"

# AC-3, else the base: the refinement was never committed at PLANNED, so the
# baseline is main's copy. (Control: passes today; the case above at REVIEW is
# the same rule.)
crit_base T-34 PLANNED "criteria v1"
crit_branch T-34
crit_commit T-34 RED    "criteria v2"
crit_commit T-34 REVIEW "criteria v2"
run_boundaries
refused "AC-3: a refinement first committed at RED is compared with main" \
  "## Acceptance criteria differ from main"

# AC-4 (a): new in the PR, refined across two PLANNED commits, then frozen.
crit_branch T-35
crit_commit T-35 PLANNED "criteria v1"
crit_commit T-35 PLANNED "criteria v2"; p7="$c7"
crit_commit T-35 RED     "criteria v2"
crit_commit T-35 REVIEW  "criteria v2"
run_boundaries
assert_not_contains "AC-4a: a new story refined while PLANNED is not refused" \
  "## Acceptance criteria differ from" "$out"
assert_contains "AC-4a: a new story is judged against its LAST PLANNED commit" \
  "ok    acceptance criteria unchanged since the last committed PLANNED state ($p7)" "$out"

# AC-4 (b): new in the PR, first committed at RED, changed later. Today this
# is the skip note; it is the hole every new-in-PR story fell through.
crit_branch T-36
crit_commit T-36 RED    "criteria v1"; r7="$c7"
crit_commit T-36 REVIEW "criteria v2"
run_boundaries
refused "AC-4b: a new story first committed at RED is frozen at that commit" \
  "## Acceptance criteria differ from the first commit that left PLANNED ($r7)"

# AC-4 (c): the same history with the criteria left alone.
crit_branch T-37
crit_commit T-37 RED    "criteria v1"; r7="$c7"
crit_commit T-37 REVIEW "criteria v1"
run_boundaries
assert_not_contains "AC-4c: a new story whose criteria never changed after RED is not refused" \
  "## Acceptance criteria differ from" "$out"
assert_contains "AC-4c: and is reported unchanged since the first commit that left PLANNED" \
  "ok    acceptance criteria unchanged since the first commit that left PLANNED ($r7)" "$out"

# AC-4 (d): nothing has left PLANNED, committed or in the working tree.
crit_branch T-38
crit_commit T-38 PLANNED "criteria v1"
crit_commit T-38 PLANNED "criteria v2"
run_boundaries
assert_not_contains "AC-4d: a story that never left PLANNED has no criteria refusal" \
  "## Acceptance criteria differ from" "$out"
assert_contains "AC-4d: and says its criteria are not frozen yet" \
  "  story T-38 has not left PLANNED in any committed state; its criteria are not frozen yet" "$out"

# AC-5: the escape hatch still works on both refused new-in-PR histories.
crit_branch T-32
crit_commit T-32 PLANNED "criteria v1"
crit_commit T-32 RED     "criteria v1"
crit_commit T-32 PLANNED "criteria v2"
crit_commit T-32 RED     "criteria v2"
crit_commit T-32 REVIEW  "criteria v2" "AC-1 said v1 and says v2; approved by the PO because v1 was unsatisfiable."
run_boundaries
assert_not_contains "AC-5: the flip-back history with an ## Amendments entry is not refused" \
  "## Acceptance criteria differ from" "$out"
assert_contains "AC-5: the flip-back history is accepted on its ## Amendments entry" \
  "ok    acceptance criteria changed, with an ## Amendments entry" "$out"

crit_branch T-36
crit_commit T-36 RED    "criteria v1"
crit_commit T-36 REVIEW "criteria v2" "AC-1 said v1 and says v2; approved by the PO because v1 was unsatisfiable."
run_boundaries
assert_not_contains "AC-5: a first-committed-at-RED change with an ## Amendments entry is not refused" \
  "## Acceptance criteria differ from" "$out"
assert_contains "AC-5: a first-committed-at-RED change is accepted on its ## Amendments entry" \
  "ok    acceptance criteria changed, with an ## Amendments entry" "$out"

# AC-6: no merge base, so no history to walk. The base is an ORPHAN branch
# holding the story at PLANNED v1 - chosen over a depth-1 clone because it is
# faster on Windows, and `git merge-base` fails on both. The control is AC-1:
# the same history WITH a merge base is accepted.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" checkout -q --orphan unrelated-T-39 2>/dev/null
crit_write T-39 PLANNED "criteria v1"
commit_all "T-39 on an unrelated history"
crit_branch T-39
crit_commit T-39 PLANNED "criteria v2"
crit_commit T-39 REVIEW  "criteria v2"
run_boundaries_against unrelated-T-39
assert_contains "AC-6: with no merge base the check says the history cannot be walked" \
  "  no merge base with unrelated-T-39, so the branch's history cannot be walked; criteria compared with unrelated-T-39 itself" "$out"
refused "AC-6: and falls back to comparing with the base itself, as before" \
  "## Acceptance criteria differ from unrelated-T-39"

# AC-7: the procedure tells the orchestrator to commit at PLANNED, which is
# what makes the PLANNED baseline reachable. One assertion over the real file,
# pure bash. Line breaks fold to spaces so that a wrapped sentence still counts.
# HARNESS-136: read through procedure_view (_lib.sh): the command file and, once
# the text has moved, .claude/harness/procedure.md.
adv="$(procedure_view "$REPO_ROOT")"
adv_after="${adv#*"Create and switch to the story's branch"}"
if [ "$adv_after" = "$adv" ]; then
  _bad "AC-7: advance-story.md says to commit the story while it is still PLANNED" \
    "anchor 'Create and switch to the story's branch' not found in .claude/commands/advance-story.md"
else
  adv_seg="${adv_after%%"Set the phase;"*}"
  adv_seg="${adv_seg//$'\r'/}"
  adv_seg="${adv_seg//$'\n'/ }"
  assert_contains "AC-7: advance-story.md says to commit the story while it is still PLANNED, before setting the phase" \
    'while it still says `phase: PLANNED`' "$adv_seg"
fi

git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" reset -q --hard "$crit_main_before" 2>/dev/null


# ---------------------------------------------------------------------------
describe "a story copy of any size gets its criteria line (HARNESS-089)"

# The FWB field case: on Git for Windows (bash 5.3.15, cygwin) a here-string
# whose payload falls in a narrow window just above 64 KiB blocks forever, and
# criteria_baseline fed every committed story copy through one. A story whose
# first non-PLANNED copy was 65,566 bytes hung check-boundaries.sh for five
# hours. Measured on that shell, 2026-11-05: payloads up to 65,535 return,
# 65,536 to 65,566 block, 66,000 to 140,000 return. `$(git show)` strips the
# file's trailing newline and the here-string appends one, so a 65,566-byte
# FILE is a 65,566-byte write: inside the window. On Linux nothing here hangs,
# so a green Linux run says nothing about the fix; the window is this host's.
#
# Three histories, one shape - PLANNED small, RED, GREEN - built with the
# HARNESS-033 helpers. Only the RED copy's size differs: small, exactly 65,566
# bytes, and 135,000 bytes (outside the window today: it pins that size does
# not matter at all, not merely that one size was fixed). Each run is under
# `timeout 120`, because the defect is a hang and a hung suite holds the run
# lock. The oversized histories must print what the small one prints: the same
# status and the same criteria line, with their own PLANNED commit's c7.

# crit_pad <id> <bytes>   Appends a ## Notes section of fixed-width lines to
# the working-tree story so the FILE is exactly <bytes> long: 64-byte lines,
# then one short line for the remainder. One awk, no loop in bash.
crit_pad() {
  local f="$FIX/docs/backlog/stories/$1.md" have
  printf '\n## Notes\n\n' >> "$f"
  have="$(wc -c < "$f")"; have="${have//[[:space:]]/}"
  awk -v r="$(( $2 - have ))" 'BEGIN {
    w = "padding line: fixed width, so the file size is exact. ";
    while (length(w) < 63) w = w "x";
    w = substr(w, 1, 63);
    for (i = 0; i < int(r / 64); i++) print w;
    if (r % 64 > 0) print substr(w, 1, r % 64 - 1);
  }' >> "$f"
}
# crit_size_history <id> <bytes>   PLANNED small, then RED and GREEN padded to
# <bytes> (0: no padding). Sets $p7 to the PLANNED commit's c7, and $red_size
# and $red_blob to the RED copy's size on disk and as committed.
crit_size_history() {
  crit_branch "$1"
  crit_commit "$1" PLANNED "criteria v1"; p7="$c7"
  crit_write "$1" RED "criteria v1"
  [ "$2" -gt 0 ] && crit_pad "$1" "$2"
  red_size="$(wc -c < "$FIX/docs/backlog/stories/$1.md")"; red_size="${red_size//[[:space:]]/}"
  commit_all "$1 at RED"
  red_blob="$(git -C "$FIX" cat-file -s "HEAD:docs/backlog/stories/$1.md" 2>/dev/null)"
  crit_write "$1" GREEN "criteria v1"
  [ "$2" -gt 0 ] && crit_pad "$1" "$2"
  commit_all "$1 at GREEN"
}
# run_boundaries_against_timed <base-ref>   run_boundaries_against under
# `timeout 120`. Sets $out and $rc; a hang is rc 124 with whatever was printed
# before it.
run_boundaries_against_timed() {
  out="$( cd "$FIX" && GITHUB_HEAD_REF= PR_HEAD_SHA= timeout 120 bash scripts/check-boundaries.sh "$1" 2>&1 )"
  rc=$?
}

# The small twin: the reference every oversized history is compared with.
crit_size_history T-40 0
run_boundaries_against_timed main
small_rc="$rc"
assert_eq "AC-1: the small-copy history is not killed by the timeout (status 124)" \
  no "$([ "$rc" -eq 124 ] && echo "yes, status 124" || echo no)"
whole_line "AC-1: the small-copy history reports its criteria unchanged since its PLANNED commit" \
  "ok    acceptance criteria unchanged since the last committed PLANNED state ($p7)"

for crit_bytes in 65566 135000; do
  crit_id="T-41"; [ "$crit_bytes" = 135000 ] && crit_id="T-42"
  crit_size_history "$crit_id" "$crit_bytes"
  assert_eq "AC-1 precondition: the RED copy is exactly $crit_bytes bytes on disk" "$crit_bytes" "$red_size"
  assert_eq "AC-1 precondition: the RED copy is exactly $crit_bytes bytes as committed" "$crit_bytes" "$red_blob"
  run_boundaries_against_timed main
  assert_eq "AC-1: a $crit_bytes-byte RED copy does not hang check-boundaries.sh (status 124 under timeout 120)" \
    no "$([ "$rc" -eq 124 ] && echo "yes, status 124" || echo no)"
  assert_eq "AC-1: a $crit_bytes-byte RED copy exits with the small-copy history's status" "$small_rc" "$rc"
  whole_line "AC-1: a $crit_bytes-byte RED copy reports the same criteria line as the small-copy history" \
    "ok    acceptance criteria unchanged since the last committed PLANNED state ($p7)"
done

git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" reset -q --hard "$crit_main_before" 2>/dev/null


# ---------------------------------------------------------------------------
describe "no here-string carries a story copy or a git show result (HARNESS-089)"

# The rule AC-2 states, mechanically, over any script: for each line holding
# `<<<`, every `$name` or `${name` token in the text after `<<<` names a
# variable, and the line is refused if any assignment to that variable
# anywhere in the script (`name=$(` or `name="$(`) opens with `git show`,
# `git cat-file`, `cat ` or `<` (the `$(< file)` form). One fault line per
# offending line, naming the first such variable on it:
#   <path>:<n>: here-string carries <name>, assigned from <command>
# <command> is the opener as matched: `git show`, `git cat-file`, `cat` or `<`.
# <path> is printed as given. One awk reading the file twice: the first pass
# collects the assignments by name, the second enumerates the `<<<` lines.
# Nothing is skipped: a comment holding `<<<` is a line holding `<<<`.
here_string_sources() { # <script>
  awk -v path="$1" '
    FNR == NR {
      s = $0
      while (match(s, /[A-Za-z_][A-Za-z0-9_]*="?\$\(/)) {
        name = substr(s, RSTART, RLENGTH); sub(/="?\$\($/, "", name)
        s = substr(s, RSTART + RLENGTH)
        rest = s; sub(/^[ \t]+/, "", rest)
        cmd = ""
        if (index(rest, "git show") == 1) cmd = "git show"
        else if (index(rest, "git cat-file") == 1) cmd = "git cat-file"
        else if (index(rest, "cat ") == 1) cmd = "cat"
        else if (index(rest, "<") == 1) cmd = "<"
        if (cmd != "" && !(name in src)) src[name] = cmd
      }
      next
    }
    {
      i = index($0, "<<<"); if (!i) next
      s = substr($0, i + 3)
      while (match(s, /\$\{?[A-Za-z_][A-Za-z0-9_]*/)) {
        name = substr(s, RSTART, RLENGTH); sub(/^\$\{?/, "", name)
        s = substr(s, RSTART + RLENGTH)
        if (name in src) {
          printf "%s:%d: here-string carries %s, assigned from %s\n", path, FNR, name, src[name]
          break
        }
      }
    }' "$1" "$1"
}

# The real tree. At 3b9f531 this prints six lines - 330, 336, 372, 1077, 1086
# and 1113 - and the story pastes them; after the fix it prints nothing.
assert_eq "AC-2: no here-string in scripts/check-boundaries.sh carries a story copy or a git show result" \
  "" "$(cd "$REPO_ROOT" && here_string_sources scripts/check-boundaries.sh)"

# The fixtures: the defect put back on one line, and the shapes around it.
# hs_fix <name>   Writes the body on stdin to $FIX/hs/<name>.sh; sets $hs_p.
hs_fix() { mkdir -p "$FIX/hs"; hs_p="$FIX/hs/$1.sh"; cat > "$hs_p"; }

hs_fix one-git-show <<'SH'
x="$(git show a:b)"
cmd <<< "$x"
SH
assert_eq "AC-2: a here-string fed from \`git show\` is refused on that one line" \
  "$hs_p:2: here-string carries x, assigned from git show" "$(here_string_sources "$hs_p")"

hs_fix rev-parse <<'SH'
x="$(git rev-parse HEAD)"
cmd <<< "$x"
SH
assert_eq "AC-2: a here-string fed from \`git rev-parse\` is accepted" \
  "" "$(here_string_sources "$hs_p")"

hs_fix two-vars <<'SH'
a="$(git rev-parse HEAD)"
b="$(git show a:b)"
cmd <<< "$a"$'\n'"$b"
SH
assert_eq "AC-2: a here-string of two variables names the one assigned from \`git show\`, not the other" \
  "$hs_p:3: here-string carries b, assigned from git show" "$(here_string_sources "$hs_p")"

hs_fix redirect-read <<'SH'
x="$(< story.md)"
cmd <<< "$x"
SH
assert_eq "AC-2: a here-string fed from \`\$(< file)\` is refused" \
  "$hs_p:2: here-string carries x, assigned from <" "$(here_string_sources "$hs_p")"

hs_fix cat-unquoted <<'SH'
x=$(cat story.md)
cmd <<< "$x"
SH
assert_eq "AC-2: a here-string fed from \`cat\`, unquoted assignment, is refused" \
  "$hs_p:2: here-string carries x, assigned from cat" "$(here_string_sources "$hs_p")"

hs_fix cat-file-braced <<'SH'
if ! x="$(git cat-file -p HEAD:f)"; then exit 1; fi
cmd <<< "${x}"
SH
assert_eq "AC-2: a \${name} here-string fed from \`git cat-file\` inside an \`if !\` is refused" \
  "$hs_p:2: here-string carries x, assigned from git cat-file" "$(here_string_sources "$hs_p")"

hs_fix assigned-later <<'SH'
f() { cmd <<< "$x"; }
y="$(git rev-parse HEAD)"
cmd <<< "$y"
x="$(git show a:b)"
SH
assert_eq "AC-2: an assignment anywhere in the script counts, and only the line using it is refused" \
  "$hs_p:1: here-string carries x, assigned from git show" "$(here_string_sources "$hs_p")"
rm -rf "$FIX/hs"


# ---------------------------------------------------------------------------
describe "no scratch directory, no verdict; the scratch directory is left empty (HARNESS-097)"

# check-boundaries.sh writes every story copy and git show result to a scratch
# file under .claude/state/check-boundaries/ (HARNESS-089). At release 110 the
# `mkdir -p` that makes that directory ignored its status: with a plain file at
# the path every `git show ... > "$cp"` failed with `Not a directory`, the
# criteria were judged against an empty baseline, and the run printed a verdict
# - `ok    acceptance criteria changed, with an ## Amendments entry` - read
# from evidence it never had (HARNESS-089's diff review, finding 1). A run that
# cannot read its evidence refuses instead.
#
# The fixture is the reviewer's: a base copy at PLANNED on main, the branch at
# REVIEW with the SAME criteria and an ## Amendments entry. With the directory
# the run says `unchanged since main`; without it the empty baseline differs
# from everything, and the amendment turns that into `ok ... changed`. The
# branch's story is a SPIKE, which is what makes $rc mean something: a feature
# story at REVIEW needs a ## Gate results record only gates.sh can write, and at
# any other phase is refused as "a PR should be opened from REVIEW", so every
# feature fixture exits 1 whatever the scratch directory does. A spike at REVIEW
# that changes no source exits 0 - checked by the twin below - so the non-zero
# exit asserted with the plain file in place is the refusal's own.
crit_base   T-43 PLANNED "criteria v1"
crit_branch T-43
{ printf -- '---\nid: T-43\ntitle: Fixture story\nslug: fixture\ntype: spike\nstatus: todo\nphase: REVIEW\nbranch: story/T-43-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - criteria v1.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n'
  # HARNESS-102: block 3k refuses a new ## Amendments entry with no head and no
  # adjudication record, which would make the twin below exit 1 for 3k's
  # reason and not the directory's. So the entry is headed AM-1 and carries the
  # one record that needs no dispatch (AC-7). 3d reads only that the section has
  # content, so the plain-file case above it is unchanged.
  printf -- '\n## Amendments\n\n- **AM-1.** AC-1 unchanged; this entry exists so that an empty baseline reads as an amended change.\n- **Adjudicated AM-1:** requested by the user, 2026-11-11.\n'
} > "$FIX/docs/backlog/stories/T-43.md"
commit_all "T-43 at REVIEW, a spike"

# The precondition: a plain file where the directory goes. make_fixture made
# $FIX/.claude/state, so the parent exists; `mkdir -p` over a plain file exits 1
# with `File exists` on Git for Windows bash and on Linux alike.
rm -rf "$FIX/.claude/state/check-boundaries"
: > "$FIX/.claude/state/check-boundaries"
run_boundaries

# The needle is a whole FAIL line, never the bare path: at release 110 bash's
# own redirect error - `.../.claude/state/check-boundaries/copy-<pid>.md: Not a
# directory`, on stderr, which run_boundaries captures - already carries the
# path, so `refused "..." ".claude/state/check-boundaries"` passes over the
# defect. Only a line that starts `FAIL  ` (problem's prefix) counts.
cb_fail_lines="$(grep -E '^FAIL  .*\.claude/state/check-boundaries' <<< "$out")"
if [ -n "$cb_fail_lines" ]; then
  _ok "AC-1: with a plain file at .claude/state/check-boundaries, a FAIL line names that path"
else
  _bad "AC-1: with a plain file at .claude/state/check-boundaries, a FAIL line names that path" \
    "expected a line starting 'FAIL  ' that names .claude/state/check-boundaries
actual:   $out"
fi
assert_eq "AC-1: with a plain file at .claude/state/check-boundaries, the run exits non-zero" \
  non-zero "$([ "$rc" -ne 0 ] && echo non-zero || echo "$rc")"
# No criteria verdict of any kind: neither `ok    acceptance criteria ...` nor
# the `## Acceptance criteria differ` refusal, so the match ignores case.
assert_eq "AC-1: with a plain file at .claude/state/check-boundaries, no line mentions acceptance criteria" \
  "" "$(grep -i 'acceptance criteria' <<< "$out")"

# The plain file goes BEFORE anything else runs: every later check-boundaries
# run in this suite shares $FIX, and with the file in place each would be
# refused for AC-1's reason rather than judged on its own.
rm -f "$FIX/.claude/state/check-boundaries"
run_boundaries

# The twin: the same fixture, directory creatable, gets its ordinary verdict and
# its ordinary status - so the refusal above is the directory's, not the
# fixture's.
whole_line "AC-1 twin: with the plain file gone, the same fixture reports its criteria unchanged since main" \
  "ok    acceptance criteria unchanged since main"
assert_eq "AC-1 twin: with the plain file gone, the same fixture exits 0" 0 "$rc"

# AC-2: the run has exited, and its scratch files went with it. Passes on
# arrival - the trap predates this story - and is earned by DV-1, which deletes
# the trap and watches this name the copy-<pid>.md it leaves behind.
assert_eq "AC-2: after a run, .claude/state/check-boundaries exists as a directory" \
  directory "$([ -d "$FIX/.claude/state/check-boundaries" ] && echo directory || echo missing)"
assert_eq "AC-2: after a run, .claude/state/check-boundaries is empty" \
  "" "$(ls -A "$FIX/.claude/state/check-boundaries" 2>&1)"

git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" reset -q --hard "$crit_main_before" 2>/dev/null


# ---------------------------------------------------------------------------
describe "a BLOCKED gate can reach REVIEW, but only with the decision written down"

# H16's third state. A required gate that the environment would not launch has
# no verdict: it neither passed nor failed. The story may go to REVIEW with that
# gate pending CI, because CI is a different machine under a different policy -
# and it may not go to DONE until CI has actually run it. Before this, the
# recorded result had to start with "pass", so the path the loop now prescribes
# was one CI would have refused.
#
# The record has to be a real one: gates.sh writes the marker and the tree hash,
# and nothing else can. So the fixture runs it.
story_blocked() { # <phase> [required_gates] ; body on stdin
  local phase="$1" rg="${2:-}" extra; extra="$(cat)"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
  git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
  write_conf "$FIX" <<'CONF'
gate     | unit  | required | . | printf 'Tests  47 passed (47)\n'
gate     | types | required | . | printf 'error: could not execute process (never executed)\n'; exit 101
evidence | unit  | Tests +[1-9][0-9]* passed
evidence | types | Tests +[1-9][0-9]* passed
CONF
  mkdir -p "$FIX/docs/backlog/stories"
  {
    printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: %s\nbranch: story/T-1-fixture\n' "$phase"
    [ -n "$rg" ] && printf -- 'required_gates: %s\n' "$rg"
    printf -- '---\n\n'
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
    printf -- '## Notes\n\n%s\n\n## Gate results\n\n' "$extra"
  } > "$FIX/docs/backlog/stories/T-1.md"
  # project.conf is code the gate hash covers, so it is committed BEFORE the run.
  commit_all "T-1 conf"
  ( cd "$FIX" && bash scripts/gates.sh --story T-1 >/dev/null 2>&1 )
  commit_all "T-1 $phase"
}

# HARNESS-180 AC-1, AC-2. The two refusals name the section to write in. Each
# text is typed here from the story's Contract, C-2, and compared whole: the old
# and the new wording share every word `refused` is given below.
blocked_said() { # <whole line> ; "exit <rc>, <n> FAIL line(s), <n> whole" for the run just made
  printf 'exit %s, %s' "$rc" "$(awk -v l="$1" \
    '/^FAIL  / { f++ } $0 == l { c++ } END { printf "%d FAIL line(s), %d whole", f, c }' <<<"$out")"
}
H180_REVIEW="FAIL  story T-1: gate 'types' was BLOCKED - the environment would not launch it - and nothing in the story says so. Record the PO decision in ## Notes, on one line naming the gate and 'pending CI': which gate, the log line quoted, and what makes this the environment rather than the code. See /advance-story, GATES."
H180_DONE="FAIL  story T-1: gate 'types' was BLOCKED locally and has not been verified on CI, so this story is not DONE. Quote the PR's CI run for it in ## Notes - one line carrying the gate id and the run URL - or re-run the gates somewhere they are not blocked."

story_blocked REVIEW <<'EOF'
1. PO decision: the `types` gate is BLOCKED here, not failing - Smart App Control
   refuses the locally built binary by reputation (os error 4551), the branch does
   not touch it, and the same command passes elsewhere. Marking types pending CI.
EOF
run_boundaries
assert_contains "a blocked gate at REVIEW with the decision recorded" "recorded gate result: blocked" "$out"
assert_contains "and the gate is named as pending CI" "types" "$out"
# The EXIT STATUS, which is what "not refused" actually means and what CI acts
# on. The old form looked for one refusal message and would have accepted a run
# that refused this PR for any other reason - and nothing in this suite read the
# status at all, so `check-boundaries.sh` could have exited 1 through every case
# here without a single assertion noticing.
assert_eq "and it is not refused" 0 "$rc"
assert_eq "HARNESS-180 AC-1 control: with the decision recorded in ## Notes the run exits 0 and refuses nothing" \
  "exit 0, 0 FAIL line(s), 0 whole" "$(blocked_said "$H180_REVIEW")"

story_blocked REVIEW <<'EOF'
Ran the gates. One of them did not work on this machine.
EOF
run_boundaries
refused "a blocked gate with nothing written down is refused" "pending CI"
assert_eq "HARNESS-180 AC-1: at REVIEW the one refusal says the PO decision is recorded in ## Notes, in those words" \
  "exit 1, 1 FAIL line(s), 1 whole" "$(blocked_said "$H180_REVIEW")"

story_blocked DONE <<'EOF'
1. PO decision: types is BLOCKED locally by Smart App Control. Marking it
   pending CI.
EOF
run_boundaries
refused "DONE needs more than pending: it needs the CI run" "has not been verified on CI"
assert_eq "HARNESS-180 AC-2: at DONE the one refusal says the CI run is quoted in ## Notes, in those words" \
  "exit 1, 1 FAIL line(s), 1 whole" "$(blocked_said "$H180_DONE")"

story_blocked DONE <<'EOF'
1. PO decision: types was BLOCKED locally by Smart App Control (os error 4551).
2. types passed on CI: https://github.com/o/r/actions/runs/412 - "Tests 47 passed".
EOF
run_boundaries
assert_contains "DONE with the CI run quoted is accepted" "ok    blocked gate 'types' was verified on CI" "$out"
assert_eq "and DONE with the CI run quoted exits 0, so CI would merge it" 0 "$rc"
assert_eq "HARNESS-180 AC-2 control: with the CI run quoted in ## Notes the run exits 0 and refuses nothing" \
  "exit 0, 0 FAIL line(s), 0 whole" "$(blocked_said "$H180_DONE")"

# The distinction has to cut both ways: an ordinary failure is still refused.
story_blocked REVIEW <<'EOF'
1. types is pending CI.
EOF
write_conf "$FIX" <<'CONF'
gate     | unit  | required | . | printf 'Tests  47 passed (47)\n'
gate     | types | required | . | printf 'error TS2322: Type string is not assignable to number\n'; exit 2
evidence | unit  | Tests +[1-9][0-9]* passed
evidence | types | Tests +[1-9][0-9]* passed
CONF
commit_all "T-1 conf ordinary failure"
( cd "$FIX" && bash scripts/gates.sh --story T-1 >/dev/null 2>&1 )
commit_all "T-1 review failing"
run_boundaries
refused "a recorded failure is still refused" "recorded gate result is 'fail"

# HARNESS-179 AC-5. A record that says blocked and names no gate: the real one,
# less its BLOCKED line. The line is counted whole, beside the exit status.
unnamed_said() { # "exit <rc>, <n>" for the run just made
  printf 'exit %s, %s' "$rc" "$(awk -v l="FAIL  story T-1: the record says blocked but no BLOCKED line names a gate. Re-run 'bash scripts/gates.sh'." \
    '$0 == l { c++ } END { print c + 0 }' <<<"$out")"
}
story_blocked REVIEW <<'EOF'
1. types is pending CI.
EOF
run_boundaries
assert_eq "HARNESS-179 AC-5 control: the record as gates.sh wrote it exits 0 and is not told that no line names a gate" \
  "exit 0, 0" "$(unnamed_said)"
t1="$FIX/docs/backlog/stories/T-1.md"
t1_blocked="$(awk '/^[[:space:]]+BLOCKED[[:space:]]/ { c++ } END { print c + 0 }' "$t1")"
awk '!/^[[:space:]]+BLOCKED[[:space:]]/' "$t1" > "$FIX/.git/t1.new" && cp "$FIX/.git/t1.new" "$t1"
commit_all "T-1 names no gate"
run_boundaries
assert_eq "HARNESS-179 AC-5: with its one BLOCKED line gone the record is refused, once, in those words" \
  "1 line removed, exit 1, 1" "$t1_blocked line removed, $(unnamed_said)"


# ---------------------------------------------------------------------------
describe "a deferred verification is discharged or waived, never just filed"

# H8 and K6. Some verifications provably cannot run in the phase that wants
# them: RED cannot mutate an encoder that does not exist yet, so the negative
# control that gives a round-trip property its meaning has to be named at
# PLANNED and run later. That is the honest answer, and it was working - until
# you notice the commitment is PROSE, and prose does not fail a build. One
# story ran its deferred control because it had written the promise into its
# own report twice. Nothing else would have noticed.
story_on_branch <<'EOF'
## Deferred verifications

With one field dropped from the encoder, AC-1's property test must fail, and
the orchestrator should watch it fail rather than take the claim.
EOF
run_boundaries
refused "no phase owns it" "does not declare an owner"


# The owner has to be DECLARED, not merely mentioned. The first version grepped
# the whole block for any phase word, and the story template tells an author to
# write "why the phase that wants it cannot run it" - so the sentence the
# template asks for ("RED cannot run this") discharged the obligation with no
# owner named anywhere. A check satisfied by the boilerplate that prompts it is
# not a check. Found by the second mutation audit.
story_on_branch <<'EOF'
## Deferred verifications

With one field dropped from the encoder, AC-1's property test must fail. RED
cannot run this - there is no encoder to mutate yet.

```
 x round-trips an arbitrary world document
 Tests  1 failed | 44 passed (45)
```
EOF
run_boundaries
refused "a phase merely mentioned is not an owner" "does not declare an owner"
dv_says "HARNESS-175 AC-4: no owner, with a result: byte for byte" \
  "$WANT_3H_OWNER" "ok    ## Deferred verifications carries its result"

# Declared, in the form the template teaches.
story_on_branch <<'EOF'
## Deferred verifications

With one field dropped from the encoder, AC-1's property test must fail. RED
cannot run this - there is no encoder to mutate yet. **Owner: GATES.**

```
 x round-trips an arbitrary world document
 Tests  1 failed | 44 passed (45)
```
EOF
run_boundaries
assert_contains "an explicit Owner: satisfies it" "ok    ## Deferred verifications names the phase" "$out"
# Naming the phase is half of it. A block that names GATES and reaches the PR
# with nothing recorded is the failure K6 describes exactly: a commitment that
# outlived the phase that owed it.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. RED cannot run
   this - there is no encoder to mutate. Owner: GATES.
EOF
run_boundaries
refused "named, owned, and never run" "no result and no waiver"
dv_says "HARNESS-175 AC-4: an owner and no result: byte for byte" "$DV_OWNED" "$WANT_3H"

# Discharged: the phase ran it and pasted what happened. Same predicate as
# ## Regressions and ## Gate probes, for the same reason - "we ran it" is not
# a result.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. RED could not run
   it - no encoder existed. Owner: GATES. Run there against the real encoder:

```
 x round-trips an arbitrary world document
   - relation.note: expected "worn" to be "undefined"
 Tests  1 failed | 44 passed (45)
```

   Reverted; `cmp` clean.
EOF
run_boundaries
assert_contains "run, with the failure shown" "ok    ## Deferred verifications carries its result" "$out"
dv_says "HARNESS-175 AC-4: an owner and a result: byte for byte" \
  "$DV_OWNED" "ok    ## Deferred verifications carries its result"

# Waived: the story decided not to run it, in writing. A waiver is a decision
# somebody can argue with later, which is the whole difference between it and
# silence.
story_on_branch <<'EOF'
## Deferred verifications

1. Owner: GATES. WAIVED - the encoder this control mutates moved to WORLD-010
   with the criterion it belonged to, so there is nothing here to break.
EOF
run_boundaries
assert_contains "waived in writing" "ok    ## Deferred verifications carries an explicit waiver" "$out"
dv_says "HARNESS-175 AC-4: an owner and a waiver: byte for byte" \
  "$DV_OWNED" "ok    ## Deferred verifications carries an explicit waiver"

# And the section is optional: most stories defer nothing, and a story that
# omits it is not asked about it.
story_on_branch <<'EOF'
## Notes

Nothing deferred.
EOF
run_boundaries
case "$out" in
  *"Deferred verifications"*) _bad "silent when the section is absent" "said something about it: $out" ;;
  *) _ok "silent when the section is absent" ;;
esac

# HARNESS-037 AC-2. The issue #97 shape: owned, run, reported - in prose, with
# the restore lines in inline backticks. The check is right to refuse it (the
# audit's decision 6 D); the message has to say why, in the same words as 3g.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. Owner: GATES.
   Ran it at GATES; `mutate.sh` reported the failure and `cmp` confirmed the
   restore.
EOF
run_boundaries
refused "AC-2: a result reported in prose with inline backticks is refused" "## Deferred verifications has no result and no waiver"
whole_line "AC-2: the 3h refusal is exactly the line the contract gives, naming what counts" "$WANT_3H"

# HARNESS-037 AC-3 (d): "nor inline code" - the output itself quoted in inline
# backticks within a sentence, owned, no waiver. DV-2 flips it.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. Owner: GATES.
   The run printed `x round-trips an arbitrary world document` and then
   `Tests  1 failed | 44 passed (45)`, and the encoder was put back.
EOF
run_boundaries
refused "AC-3 (d): output quoted in inline backticks within prose is refused" "## Deferred verifications has no result and no waiver"
whole_line "AC-3 (d): and the refusal is AC-2's whole line" "$WANT_3H"

# HARNESS-062 AC-2, audit mutant B04. The owner has to be a PHASE, not merely
# a word after "owner:". Every acceptance above names GATES and the one refusal
# names nobody at all, so widening has_owner's phase list to any run of letters
# (`[a-z]*`) survived the whole suite: `owner: banana` would have counted as a
# declared owner. The fixture is exactly the shape that mutant admits - lower
# case, a colon, one word - and carries a fenced result, so the owner check is
# the only rule with anything to say about it.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. owner: banana

```
 x round-trips an arbitrary world document
 Tests  1 failed | 44 passed (45)
```
EOF
run_boundaries
refused "HARNESS-062 AC-2: an owner line naming no phase (owner: banana) is refused" "does not declare an owner"

# Its control names GREEN, not GATES: B04's widened class still matches GATES,
# and a control the mutant cannot tell apart from the original says nothing
# about which phases the list really carries.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. Owner: GREEN

```
 x round-trips an arbitrary world document
 Tests  1 failed | 44 passed (45)
```
EOF
run_boundaries
assert_contains "HARNESS-062 AC-2: the same section with Owner: GREEN is accepted as owned" \
  "ok    ## Deferred verifications names the phase that owns each entry" "$out"

# HARNESS-062 AC-3, audit mutant B05. A waiver is the WORD "waived". The only
# waiver fixture above writes WAIVED in capitals with a space after it, so
# matching the bare substring survived: "unwaived" - which says the opposite -
# would have counted as a waiver and discharged the entry. The prose below
# carries no block and no "waived" as a word of its own; re-read it before
# changing it, because one stray "waived" makes the case pass for the wrong
# reason.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. Owner: GATES.
   This entry is still unwaived, and nobody has run it yet.
EOF
run_boundaries
refused "HARNESS-062 AC-3: 'unwaived' is not a waiver, so the entry has no result and no waiver" \
  "## Deferred verifications has no result and no waiver"
whole_line "HARNESS-062 AC-3: and the refusal is the whole 3h line" "$WANT_3H"

# Its two controls: the word in lower case mid-sentence, and at the start of a
# line with a colon - the two spellings an author actually writes, neither of
# them the capitalised WAIVED the case above already holds.
story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. Owner: GATES.
   The PO waived it on 2026-10-17: the encoder moved to WORLD-010.
EOF
run_boundaries
assert_contains "HARNESS-062 AC-3: 'waived' in lower case mid-sentence is a waiver" \
  "ok    ## Deferred verifications carries an explicit waiver" "$out"

story_on_branch <<'EOF'
## Deferred verifications

1. Drop a field from the encoder; AC-1's property must fail. Owner: GATES.
Waived: the encoder moved to WORLD-010 with the criterion it belonged to.
EOF
run_boundaries
assert_contains "HARNESS-062 AC-3: 'Waived:' starting a line is a waiver" \
  "ok    ## Deferred verifications carries an explicit waiver" "$out"

# ---------------------------------------------------------------------------
describe "a harness change bumps the stamp"

# The stamp only helps if it is current, and a stamp somebody has to remember
# to bump is a stamp that will be wrong exactly when it matters. So CI refuses
# a harness change that leaves it alone.
#
# The scoping is the careful part. This must NOT fire in a project built on the
# harness, where .claude/ is edited all the time - project.conf, paths.conf,
# .gitignore - by people who are not upstream and have nothing to stamp. Two
# conditions together: the branch is not a story branch (downstream work is,
# upstream harness rounds are not), and the repo has not been bootstrapped
# (which every real project does, and the template never does).
harness_branch() { # <file to touch> ... ; body of VERSION on stdin
  local ver; ver="$(cat)"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D harness/thing >/dev/null 2>&1
  git -C "$FIX" checkout -q -b harness/thing 2>/dev/null
  [ -n "$ver" ] && printf '%s\n' "$ver" > "$FIX/.claude/harness/VERSION"
  commit_all "harness change"
}

# Baseline: main carries a stamp, and the fixture is the unbootstrapped
# template.
git -C "$FIX" checkout -q main 2>/dev/null
printf '2026-01-01\n' > "$FIX/.claude/harness/VERSION"
printf 'BOOTSTRAPPED=no\n' > "$FIX/.claude/harness/project.conf"
commit_all "baseline stamp"

printf 'touched by a harness change\n' >> "$FIX/.claude/hooks/lib.sh"
harness_branch </dev/null
run_boundaries
refused "a harness change with a stale stamp is refused" "does not bump"

printf 'touched again\n' >> "$FIX/.claude/hooks/lib.sh"
harness_branch <<'EOF'
2026-02-02
EOF
run_boundaries
assert_contains "bumping it satisfies the check" "ok    harness version bumped" "$out"

# Downstream safety, both halves. A bootstrapped project editing .claude/ on a
# non-story branch is not upstream and has nothing to stamp.
git -C "$FIX" checkout -q main 2>/dev/null
printf 'BOOTSTRAPPED=yes\n' > "$FIX/.claude/harness/project.conf"
commit_all "bootstrapped now"
printf 'a project edit\n' >> "$FIX/.claude/hooks/lib.sh"
harness_branch </dev/null
run_boundaries
case "$out" in
  *"does not bump"*) _bad "a bootstrapped project is not asked to bump" "it fired: $out" ;;
  *) _ok "a bootstrapped project is not asked to bump" ;;
esac

# And a change that touches no harness file is not asked either, bootstrapped
# or not: the stamp describes the harness, not the commit.
git -C "$FIX" checkout -q main 2>/dev/null
printf 'BOOTSTRAPPED=no\n' > "$FIX/.claude/harness/project.conf"
commit_all "unbootstrapped again"
printf 'just a document\n' >> "$FIX/docs/notes.md"
harness_branch </dev/null
run_boundaries
case "$out" in
  *"does not bump"*) _bad "a docs-only change is not asked to bump" "it fired: $out" ;;
  *) _ok "a docs-only change is not asked to bump" ;;
esac

# The other half of the scoping, and the half a mutation caught as untested.
# An unbootstrapped repo on a STORY branch is not a hypothetical: it is the
# bootstrap story of every new project, which touches .claude/ by definition -
# it writes project.conf. Without the story-branch guard this check refuses the
# first PR of every project generated from this template, and no case here
# noticed until the guard was deliberately removed and nothing went red.
git -C "$FIX" checkout -q main 2>/dev/null
printf 'BOOTSTRAPPED=no\n' > "$FIX/.claude/harness/project.conf"
commit_all "unbootstrapped, pre-bootstrap-story"
story_on_branch <<'EOF'
## Scaffold inventory

vite.config.ts - configuration, no behaviour
EOF
printf 'BOOTSTRAPPED=no\ngate | unit | required | . | printf x\n' > "$FIX/.claude/harness/project.conf"
commit_all "the bootstrap story configures the project"
run_boundaries
case "$out" in
  *"does not bump"*) _bad "a story branch is never asked to bump" "the bootstrap story would be refused: $out" ;;
  *) _ok "a story branch is never asked to bump" ;;
esac

# ---------------------------------------------------------------------------
describe "RED may add a test dependency, and only a test dependency"

# H22. RED now owns the manifest, because a failing test routinely needs a
# test-only dependency and every ecosystem declares that in the same file as the
# production dependencies. The permission is only safe if something reads what
# RED actually wrote - otherwise "RED may edit the manifest" is "RED may add a
# production dependency", and the phase that may not write production code gets
# to pull production code in from a registry instead.
#
# The lock cannot do this: it sees a path, not a diff. So the commit does.

# manifest_story <phase> <manifest> <content>   A branch whose FIRST commit
# carries the manifest change with the story in <phase>, and whose second moves
# the story to REVIEW so the PR itself is well formed. That shape matters: by
# the time CI sees a PR the story says REVIEW, so a check that only looked at
# the tip would never see a RED commit at all.
manifest_story() {
  local phase="$1" file="$2" body="$3"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
  git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
  mkdir -p "$FIX/docs/backlog/stories"
  _story_file "$phase"
  printf '%s' "$body" > "$FIX/$file"
  commit_all "T-1 $phase manifest"
  _story_file REVIEW
  commit_all "T-1 to review"
}
_story_file() {
  {
    printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: %s\nbranch: story/T-1-fixture\n---\n\n' "$1"
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n'
  } > "$FIX/docs/backlog/stories/T-1.md"
}

# The baseline both branches diverge from.
git -C "$FIX" checkout -q main
cat > "$FIX/Cargo.toml" <<'TOML'
[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"

[dev-dependencies]
TOML
cat > "$FIX/package.json" <<'JSON'
{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0"
  },
  "devDependencies": {
  }
}
JSON
cat > "$FIX/pyproject.toml" <<'TOML'
[project]
name = "fixture"
dependencies = ["httpx"]

[tool.ruff]
line-length = 100
TOML
commit_all "baseline manifests"

# --- the case the finding is about: a test-only dependency in RED -----------
manifest_story RED Cargo.toml '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"

[dev-dependencies]
tempfile = "3"
'
run_boundaries
assert_contains "a dev-dependency added in RED is fine" "ok    RED touched only test dependencies" "$out"

manifest_story RED package.json '{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0"
  },
  "devDependencies": {
    "@testing-library/dom": "10.0.0"
  }
}
'
run_boundaries
assert_contains "the same in package.json" "ok    RED touched only test dependencies" "$out"

# --- what the permission must not become -----------------------------------
manifest_story RED Cargo.toml '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"
regex = "1"

[dev-dependencies]
'
run_boundaries
refused "a production dependency added in RED is refused" "outside the test-dependency block"
assert_contains "and the file is named" "Cargo.toml" "$out"

# A version bump is the same defect wearing a smaller costume: it changes what
# production code resolves to, from the phase that may not write production code.
manifest_story RED Cargo.toml '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "2.0"

[dev-dependencies]
'
run_boundaries
refused "so is bumping an existing production dependency" "outside the test-dependency block"

manifest_story RED package.json '{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0",
    "express": "4.0.0"
  },
  "devDependencies": {
  }
}
'
run_boundaries
refused "and a production dependency in package.json" "outside the test-dependency block"

# --- GREEN is not RED ------------------------------------------------------
# The asymmetry is deliberate and stays: GREEN's whole job is making the tests
# pass, and pulling in a library is a legitimate way to do it.
manifest_story GREEN Cargo.toml '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"
regex = "1"

[dev-dependencies]
'
run_boundaries
case "$out" in
  *"outside the test-dependency block"*) _bad "GREEN may add a production dependency" "refused: $out" ;;
  *) _ok "GREEN may add a production dependency" ;;
esac

# --- the honest gap --------------------------------------------------------
# A lockfile has no dev/production split to read, so nothing here can verify
# one. It is permitted unchecked, which is sound only because the manifest it
# follows from IS checked: a dependency nobody declared cannot be used.
#
# The real shape of that commit is BOTH files - you add a dev-dependency and the
# lockfile moves with it - and that is what makes a positive assertion possible.
# Asserting the ABSENCE of one message was satisfied by a lockfile refused with
# a DIFFERENT one: dropping `*.lock` from the skip sent Cargo.lock to a parser
# that has no rule for it, refused it as `__UNPARSEABLE__`, and left all 52
# assertions green. The count is the load-bearing half - `1`, not `2`, is what
# says the lockfile was skipped rather than merely tolerated.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
_story_file RED
printf '%s' '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"

[dev-dependencies]
tempfile = "3"
' > "$FIX/Cargo.toml"
printf '%s' 'version = 3

[[package]]
name = "tempfile"
version = "3.10.1"
' > "$FIX/Cargo.lock"
commit_all "T-1 RED dev-dependency, and the lockfile that follows it"
_story_file REVIEW
commit_all "T-1 to review"
run_boundaries
assert_contains "a lockfile is permitted unchecked" \
  "ok    RED touched only test dependencies (1 manifest change(s))" "$out"

# --- every shape of dev block the parser claims to know ---------------------
#
# The cases above pin exactly two ecosystems' happy paths: one plain
# `[dev-dependencies]` and one flat `devDependencies`. Everything else
# manifest_strip_dev recognises was unasserted, so four separate narrowings of
# it survived the whole suite - and each one turns a LEGITIMATE dev-dependency
# into `changed '<file>' outside the test-dependency block`, in the phase least
# able to argue with the refusal. A false positive here is worse than a false
# negative: it is the exact condition under which an agent meets a refusal with
# no sanctioned next step and invents one.
#
# Each positive below is followed by the control that stops an over-broad fix
# from passing it. "Treat any [target.*] section as dev" satisfies the first
# assertion and fails the second.


# Cargo: a platform-gated test dependency is still a test dependency.
manifest_story RED Cargo.toml '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"

[dev-dependencies]

[target.'"'"'cfg(unix)'"'"'.dev-dependencies]
nix = "0.27"
'
run_boundaries; accepts_manifest "a target-specific dev-dependency is a dev-dependency"

manifest_story RED Cargo.toml '[package]
name = "fixture"
version = "0.1.0"

[dependencies]
serde = "1.0"

[dev-dependencies]

[target.'"'"'cfg(unix)'"'"'.dependencies]
nix = "0.27"
'
run_boundaries; refused "but a target-specific PRODUCTION dependency is not" "outside the test-dependency block"

# PEP 735. The block a modern Python project actually puts its test deps in.
manifest_story RED pyproject.toml '[project]
name = "fixture"
dependencies = ["httpx"]

[dependency-groups]
test = ["pytest"]

[tool.ruff]
line-length = 100
'
run_boundaries; accepts_manifest "a PEP 735 dependency group is a dev block"

# poetry, which the same file may use instead.
manifest_story RED pyproject.toml '[project]
name = "fixture"
dependencies = ["httpx"]

[tool.poetry.group.dev.dependencies]
pytest = "^8"

[tool.ruff]
line-length = 100
'
run_boundaries; accepts_manifest "so is a poetry dev group"

# The control that keeps the TOML rule honest, and the one the code comment
# already argues for: an extra is not a test dependency. It can be a production
# extra, and the safe error is a refusal RED can escalate.
manifest_story RED pyproject.toml '[project]
name = "fixture"
dependencies = ["httpx"]

[project.optional-dependencies]
pdf = ["reportlab"]

[tool.ruff]
line-length = 100
'
run_boundaries; refused "an optional-dependencies extra is NOT a dev block" "outside the test-dependency block"

# --- JSON: the block ends at ITS closing brace, not the first one -----------
# A nested object inside devDependencies is ordinary, and the depth counter is
# the only thing keeping it from ending the block early. Both sides need the
# same shape, so the baseline moves - with production AFTER the dev block,
# which is what makes the control below able to fail.
git -C "$FIX" checkout -q main
cat > "$FIX/package.json" <<'JSON'
{
  "name": "fixture",
  "devDependencies": {
    "jest": "29.0.0",
    "c8": { "reporter": ["text"], "exclude": ["dist/**"] }
  },
  "dependencies": {
    "left-pad": "1.0.0"
  }
}
JSON
commit_all "a nested dev block, with production after it"

manifest_story RED package.json '{
  "name": "fixture",
  "devDependencies": {
    "jest": "29.0.0",
    "c8": { "reporter": ["text"], "exclude": ["dist/**"] },
    "msw": "2.0.0"
  },
  "dependencies": {
    "left-pad": "1.0.0"
  }
}
'
run_boundaries; accepts_manifest "a nested object does not end the dev block early"

# THE control. An exit condition that swallows the rest of the file passes the
# assertion above and makes every production change after a dev block invisible.
manifest_story RED package.json '{
  "name": "fixture",
  "devDependencies": {
    "jest": "29.0.0",
    "c8": { "reporter": ["text"], "exclude": ["dist/**"] }
  },
  "dependencies": {
    "left-pad": "2.0.0"
  }
}
'
run_boundaries; refused "and production AFTER the dev block is still read" "outside the test-dependency block"

# --- punctuation is not a dependency ---------------------------------------
# Adding a dev block where none existed leaves a trailing comma behind on one
# side only, and a blank separator that has no counterpart. Both are the edit's
# punctuation, not its content. A check that calls either a production change
# is a check people route around - which is the whole argument for manifest_norm
# and, until now, the only place that argument was written down.
git -C "$FIX" checkout -q main
cat > "$FIX/package.json" <<'JSON'
{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0"
  }
}
JSON
commit_all "a manifest with no dev block at all"

manifest_story RED package.json '{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0"
  },
  "devDependencies": {
    "jest": "29.0.0"
  }
}
'
run_boundaries; accepts_manifest "a first dev block, and the comma it leaves behind"

manifest_story RED package.json '{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0"
  },

  "devDependencies": {
    "jest": "29.0.0"
  }
}
'
run_boundaries; accepts_manifest "and the blank line somebody put between them"

# ---------------------------------------------------------------------------
describe "the story is found by what claims the branch, not by the branch's name"

# Every check from 3b onward is gated behind knowing WHICH story this is, and
# that was read out of the branch name with ^story/. A real project names two of
# its three story types differently - bug/world-storage-megabyte-timeout,
# chore/tauri-capability-acl-guard - and those names carry no story id at all,
# so the id came back empty and the script exited before a single story check
# ran. The PR went green in four seconds having verified nothing: the phase, the
# frozen criteria, the gate record against the tree, the handoff, all skipped.
#
# Loosening the pattern cannot fix it, because there is no id in the name to
# find. The lookup has to be inverted: ask which story CLAIMS this branch. That
# datum already exists and is already enforced - phase.sh refuses to start a
# story whose frontmatter branch is not the checkout.

# story_claiming <branch> <phase> [id]
story_claiming() {
  local br="$1" phase="$2" id="${3:-T-1}"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D "$br" >/dev/null 2>&1
  git -C "$FIX" checkout -q -b "$br" 2>/dev/null
  mkdir -p "$FIX/docs/backlog/stories"
  {
    printf -- '---\nid: %s\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: %s\nbranch: %s\n---\n\n' "$id" "$phase" "$br"
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n'
  } > "$FIX/docs/backlog/stories/$id.md"
  commit_all "$id on $br"
}

# A bug/ branch, deliberately left in GATES: if the story is found, the
# open-a-PR-from-REVIEW check fires. That it fires is the whole assertion - it
# is proof the eight gated checks are running at all.
story_claiming bug/world-storage-megabyte-timeout GATES
run_boundaries
assert_contains "a bug/ branch is matched to its story" "story T-1 is in phase 'GATES'" "$out"

story_claiming chore/tauri-capability-acl-guard GATES
run_boundaries
assert_contains "so is a chore/ branch" "story T-1 is in phase 'GATES'" "$out"

# The old form keeps working, and keeps working by the fast path rather than by
# accident: this one's frontmatter names the branch too, as every story's does.
story_claiming story/T-1-fixture GATES
run_boundaries
assert_contains "story/ still resolves" "story T-1 is in phase 'GATES'" "$out"

# A branch no story claims is not an error - a harness PR is exactly that - but
# it must SAY so. Exiting in silence is how eight skipped checks looked like
# eight passing ones for six stories.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D harness/some-fix >/dev/null 2>&1
git -C "$FIX" checkout -q -b harness/some-fix 2>/dev/null
printf 'x\n' > "$FIX/docs/notes.md"; commit_all "a harness change"
run_boundaries
assert_contains "an unclaimed branch says so" "no story claims branch" "$out"

# Two stories claiming one branch is ambiguous, and picking one silently is the
# same defect in a smaller costume.
story_claiming bug/shared-branch GATES T-1
{
  printf -- '---\nid: T-2\ntitle: Second\nslug: second\ntype: feature\nstatus: todo\nphase: GATES\nbranch: bug/shared-branch\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n'
} > "$FIX/docs/backlog/stories/T-2.md"
commit_all "a second story claiming the same branch"
run_boundaries
refused "two claimants is a problem, not a coin flip" "claimed by more than one story"
rm -f "$FIX/docs/backlog/stories/T-2.md"

# The story/ fast path is not redundant with the lookup, and a mutation proved
# the suite could not tell: disabling the pattern left all assertions green.
# What it is FOR is the case where the frontmatter is wrong - a story/<ID>
# branch whose `branch:` field names something else. The lookup cannot match
# that, and without the fast path the story goes unidentified and every check
# below is skipped with a note, when what the author needs is the mismatch
# reported as the problem it is.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D story/T-1-renamed >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-renamed 2>/dev/null
{
  printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-the-old-name\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "T-1 on a branch its frontmatter does not name"
run_boundaries
assert_contains "a story/ branch with stale frontmatter is still identified" \
  "frontmatter says branch" "$out"
case "$out" in
  *"no story claims branch"*) _bad "and is not written off as unclaimed" "it was skipped: $out" ;;
  *) _ok "and is not written off as unclaimed" ;;
esac

# ---------------------------------------------------------------------------
describe "a story is located by its filename, so the id inside must agree"

# phase.sh, gates.sh and this script all find a story by filename and then read
# its frontmatter. A disagreement between the two points three tools at
# different things and none of them says a word; check 1 is the only place that
# can notice. It had no fixture at all, so relaxing it to `[ -n "$fid" ]` - any
# non-empty id will do - changed nothing any assertion read.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
mkdir -p "$FIX/docs/backlog/stories"
{
  printf -- '---\nid: T-9\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "a story whose id does not match its filename"
run_boundaries
refused "an id that disagrees with the filename" \
  "frontmatter id 'T-9' does not match filename 'T-1'"

# ---------------------------------------------------------------------------
describe "the handoff is the only channel to the next agent"

# A subagent starts with empty context, so an empty ## Handoff ends the phase
# having handed over nothing - "as discussed above" does not survive the
# boundary. The rule is scoped to feature and fix stories, and nothing pinned
# that scope: renaming the case labels to a type no story has, which switches
# the rule off entirely, left every assertion green.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
{
  printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\n'
  printf -- '<!-- REQUIRED. The command that fails, its output, and the shape the\n     next agent has to build against. -->\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "a story whose handoff was never written"
run_boundaries
refused "a feature story with a template-only handoff" "## Handoff is empty"

# ---------------------------------------------------------------------------
describe "a gate the story escalated for itself appears in the record"

# gates.sh enforces required_gates while it runs; this catches the record
# written BEFORE the escalation was added, where the gate is optional again by
# the time anyone looks. No fixture ever set required_gates, so the loop body
# never executed once - and a loop that never runs cannot be broken by anything
# done to its condition.
story_blocked REVIEW <<'EOF'
1. PO decision: the `types` gate is BLOCKED here, not failing - Smart App Control
   refuses the locally built binary by reputation (os error 4551), the branch does
   not touch it, and the same command passes elsewhere. Marking types pending CI.
EOF
# The escalation lands AFTER the run, as the comment above describes: `lint` is
# not in the record at all - neither PASS nor BLOCKED.
sed -i 's/^branch: story\/T-1-fixture$/&\nrequired_gates: [lint]/' "$FIX/docs/backlog/stories/T-1.md"
commit_all "T-1 escalates lint after the run"
run_boundaries
refused "a required gate the record has no PASS for" \
  "frontmatter requires gate 'lint', but the recorded run has no PASS for it"

# HARNESS-071. A gate is only ever BLOCKED because it is required, so a
# story-required gate the environment refused is the ordinary BLOCKED case, not
# an exception to it. Demanding a PASS for it contradicted the BLOCKED check,
# which accepts REVIEW on "pending CI" - and no local run can ever produce that
# PASS, so the path /advance-story prescribes was closed to every story that
# escalated the gate it blocked on (CAL-016, `db`, in clean_calendar). The
# pending-CI line and, at DONE, the CI run URL are judged by the BLOCKED check;
# this rule defers to it.
story_blocked REVIEW '[types]' <<'EOF'
1. PO decision: the `types` gate is BLOCKED here, not failing - Smart App Control
   refuses the locally built binary by reputation (os error 4551), the branch does
   not touch it, and the same command passes elsewhere. Marking types pending CI.
EOF
run_boundaries
assert_contains "a required gate that was BLOCKED defers to the pending-CI check" \
  "ok    story-required gate 'types' was BLOCKED; judged as pending CI above" "$out"
assert_eq "and a blocked required gate recorded as pending CI is not refused" 0 "$rc"

# Deferring must not become a way past the BLOCKED check: with nothing written
# down, the same story is still refused, by that check.
story_blocked REVIEW '[types]' <<'EOF'
Ran the gates. One of them did not work on this machine.
EOF
run_boundaries
refused "a blocked required gate with no pending-CI line is still refused" \
  "gate 'types' was BLOCKED - the environment would not launch it - and nothing in the story says so"

# And at DONE the CI run is still owed.
story_blocked DONE '[types]' <<'EOF'
1. PO decision: types is BLOCKED locally by Smart App Control. Marking it
   pending CI.
EOF
run_boundaries
refused "a blocked required gate at DONE still needs the CI run" \
  "gate 'types' was BLOCKED locally and has not been verified on CI"

# Only a gate the BLOCKED check actually judged is deferred. A spike's record is
# not judged above, so its BLOCKED required gate has had no pending-CI check and
# is still owed a PASS here.
story_blocked REVIEW '[types]' <<'EOF'
1. PO decision: types is BLOCKED locally by Smart App Control. Marking it
   pending CI.
EOF
sed -i 's/^type: feature$/type: spike/' "$FIX/docs/backlog/stories/T-1.md"
commit_all "T-1 is a spike"
run_boundaries
refused "a spike's blocked required gate is not deferred, since nothing judged it" \
  "frontmatter requires gate 'types', but the recorded run has no PASS for it"

# The other direction, and this fixture IS clean, so it asserts the exit status
# rather than the absence of a message.
story_blocked REVIEW '[unit]' <<'EOF'
1. PO decision: the `types` gate is BLOCKED here, not failing - Smart App Control
   refuses the locally built binary by reputation (os error 4551), the branch does
   not touch it, and the same command passes elsewhere. Marking types pending CI.
EOF
run_boundaries
assert_contains "one that did pass is reported as passing" \
  "ok    story-required gate 'unit' passed in the recorded run" "$out"
assert_eq "and the run is clean" 0 "$rc"

# HARNESS-062 AC-1, audit mutant B08. The gate id has to END where the record's
# gate name ends - a space, a "(" or the end of the line. Every record above
# names gates that share no prefix, so dropping that terminator survived: a
# PASS for `unit-slow` would have stood in for a required `unit` that never ran.
# The record here is pasted, not run: rule 3e-i reads the section's text, and
# the tree-hash rule that refuses a pasted record says so in different words.
# So the refusal is asserted by its needle, and the two controls by their ok
# line rather than by $rc, which the tree-hash rule keeps non-zero throughout.
story_on_branch feature 'required_gates: [unit]' <<'EOF'
## Gate results

PASS         unit-slow (1s)
EOF
run_boundaries
refused "HARNESS-062 AC-1: a PASS for unit-slow does not satisfy a required unit" \
  "frontmatter requires gate 'unit', but the recorded run has no PASS for it"

story_on_branch feature 'required_gates: [unit]' <<'EOF'
## Gate results

PASS         unit (12s)
EOF
run_boundaries
assert_contains "HARNESS-062 AC-1: PASS unit followed by its timing satisfies a required unit" \
  "ok    story-required gate 'unit' passed in the recorded run" "$out"

story_on_branch feature 'required_gates: [unit]' <<'EOF'
## Gate results

PASS         unit
EOF
run_boundaries
assert_contains "HARNESS-062 AC-1: PASS unit ending the line satisfies a required unit" \
  "ok    story-required gate 'unit' passed in the recorded run" "$out"

# HARNESS-062 AC-4, audit mutant B07. The rule runs at DONE as well as REVIEW,
# and every fixture that reached it was at REVIEW, so dropping DONE from its
# case label survived: a story could be closed with a gate it escalated never
# having passed. Under that mutant other rules still refuse this story, which
# is why refused checks the message as well as the status. The second case is
# the same rule from the other side - at DONE, a gate that did pass is SAID to
# have passed - and it goes red under B07 too, because the rule never runs.
story_on_branch feature 'required_gates: [unit]' DONE <<'EOF'
## Gate results

PASS         unit-slow (1s)
EOF
run_boundaries
refused "HARNESS-062 AC-4: at DONE, a PASS for unit-slow does not satisfy a required unit" \
  "frontmatter requires gate 'unit', but the recorded run has no PASS for it"

story_on_branch feature 'required_gates: [unit]' DONE <<'EOF'
## Gate results

PASS         unit (12s)
EOF
run_boundaries
assert_contains "HARNESS-062 AC-4: at DONE, a recorded PASS unit is reported as passing" \
  "ok    story-required gate 'unit' passed in the recorded run" "$out"

# ---------------------------------------------------------------------------
describe "a spike that escalates a gate has to have run it"

# HARNESS-054, ported from manhwa-cropper 3ac70e3. The required_gates re-check
# lived inside the non-spike arm of 3e, and inside the else of its marker test,
# so a spike that named a gate in required_gates and never ran it merged with
# nothing said but "spike story; gate record not required". Every fixture in
# the describe above is type: feature, so no spike had ever been put through.
#
# The exemption is right and stays (AC-2); only its width was wrong. AC-1a and
# AC-1b are pinned separately because they fail through different code today:
# no record at all, and a real record with no PASS for the escalated gate.
# AC-3 is AC-1b's twin with integration in the record, so a fix that refused
# every escalating spike passes AC-1 and fails AC-3.

# gates_recorded <what>   Runs the real gates.sh for T-1 in the fixture. Its
# record is the only one check-boundaries.sh's tree hash agrees with, so it is
# never pasted - and a run that quietly stopped recording would make AC-1b
# pass for the wrong reason and AC-3 fail for one, hence the assertion.
gates_recorded() {
  local g
  g="$( cd "$FIX" && bash scripts/gates.sh --story T-1 2>&1 )"
  assert_contains "fixture: $1 was recorded by gates.sh" \
    "recorded in docs/backlog/stories/T-1.md" "$g"
}

story_on_branch spike 'required_gates: [integration]' <<'EOF'
## Notes

A spike that named a gate in its frontmatter and never ran it.
EOF
run_boundaries
assert_contains "AC-1a an escalating spike with no gate record is refused" \
  "story T-1: frontmatter requires gate 'integration'" "$out"
assert_eq "AC-1a and the run fails rather than noting and moving on" 1 "$rc"

story_on_branch spike 'required_gates: [integration]' </dev/null
write_conf "$FIX" <<'CONF'
gate     | unit | required | . | printf 'Tests  47 passed (47)\n'
evidence | unit | Tests +[1-9][0-9]* passed
CONF
# project.conf is code the gate hash covers, and gates.sh will not record while
# a gated file is untracked, so it is committed BEFORE the run.
commit_all "T-1 conf"
gates_recorded "a run that never touched integration"
commit_all "T-1 recorded, integration unrun"
run_boundaries
assert_contains "AC-1b a recorded run with no PASS for the escalated gate is refused" \
  "story T-1: frontmatter requires gate 'integration'" "$out"
assert_eq "AC-1b and that run fails too" 1 "$rc"

story_on_branch spike 'required_gates: []' <<'EOF'
## Notes

A spike that escalated nothing, which is what a spike usually is.
EOF
run_boundaries
assert_contains "AC-2 a spike escalating nothing still needs no gate record" \
  "spike story; gate record not required" "$out"
assert_eq "AC-2 and merges" 0 "$rc"

story_on_branch spike 'required_gates: [integration]' </dev/null
write_conf "$FIX" <<'CONF'
gate     | unit        | required | . | printf 'Tests  47 passed (47)\n'
evidence | unit        | Tests +[1-9][0-9]* passed
gate     | integration | optional | . | printf 'Tests  3 passed (3)\n'
evidence | integration | Tests +[1-9][0-9]* passed
CONF
commit_all "T-1 conf"
gates_recorded "a run that did cover integration"
assert_contains "fixture: the record carries a PASS for integration" \
  "PASS         integration" "$(cat "$FIX/docs/backlog/stories/T-1.md")"
commit_all "T-1 recorded, integration run"
assert_eq "fixture: the record's tree is the tree being merged" \
  "$( cd "$FIX" && CLAUDE_PROJECT_DIR="$FIX" bash -c '. .claude/hooks/lib.sh; gate_tree_hash' )" \
  "$(sed -nE '/^[[:space:]]*tree:[[:space:]]*[0-9a-f]+/{s/^[[:space:]]*tree:[[:space:]]*([0-9a-f]+).*/\1/p;q;}' "$FIX/docs/backlog/stories/T-1.md")"
run_boundaries
assert_eq "AC-3 a spike that ran the gate it escalated merges" 0 "$rc"
# No line BEGINS with FAIL - read on a here-string, never a pipe. A message
# that merely mentions the word is not an objection. The lines themselves are
# the actual value, so a failure names the objection rather than a count.
assert_eq "AC-3 and nothing in the run objects" "" "$(grep '^FAIL' <<< "$out")"

# ---------------------------------------------------------------------------
describe "each deferred verification is judged by itself (HARNESS-175)"

# Block 3h asked its two questions of the section, so one owner owned every
# entry and one block or one waiver discharged them all: a story with two
# promises and one result merged. Every fixture here is a SPIKE, which needs no
# gate record, so a complete one exits 0 and a refused one exits 1 for this
# block and nothing else - dv_exit says both. (HARNESS-175, C-7.)

# The twin every refusal below stands beside: two entries, both complete.
dv_two() { # [<tag to drop>...]
  dv_body "$@" <<'BODY'
## Deferred verifications

**DV-1. The defect put back.** RED cannot run this. **Owner: GATES.**

@1 ```
@1  x one entry's result is not another's
@1 ```

@20 **DV-2. The probe.** RED cannot run this. **Owner: GATES.**
@-20 **DV-2. The probe.** RED cannot run this.

@2 ```
@2  x the rule, against a real story
@2 ```
BODY
}
dv_two | story_on_branch spike
run_boundaries
dv_says "AC-3: two entries headed **DV-<n>, each with its own owner and result, are counted and nothing is refused" \
  "$DV_OWNED" "$(dv_done 2)"
dv_exit "AC-1, AC-2: control: the complete story merges" 0

dv_two 2 | story_on_branch spike
run_boundaries
dv_says "AC-1: DV-1's result does not discharge DV-2, and DV-2 alone is refused" \
  "$DV_OWNED" "$(dv_no_result DV-2)"
dv_exit "AC-1: and that is what fails the run" 1

story_on_branch spike <<'BODY'
## Deferred verifications

**DV-1. The defect put back.** Owner: GATES. WAIVED - the encoder moved to T-9.

**DV-2. The probe.** Owner: GATES.
BODY
run_boundaries
dv_says "AC-1: DV-1's waiver does not waive DV-2, and DV-2 alone is refused" \
  "$DV_OWNED" "$(dv_no_result DV-2)"

story_on_branch spike <<'BODY'
## Deferred verifications

Both were WAIVED once, and this was pasted for the two of them:

```
 x the test name
```

**DV-1. The defect put back.** Owner: GATES.

**DV-2. The probe.** Owner: GATES.
BODY
run_boundaries
dv_says "AC-1: a block, and the waiver word, above the first entry heading are no entry's: both are refused" \
  "$DV_OWNED" "$(dv_no_result DV-1)" "$(dv_no_result DV-2)"

story_on_branch spike <<'BODY'
## Deferred verifications

**DV-1. The defect put back.** Owner: GATES. To run:

    bash scripts/mutate.sh src/main.ts 's/1/2/' -- bash scripts/task.sh test

**DV-2. The probe.** Owner: GATES.
BODY
run_boundaries
dv_says "AC-1: a command indented by four spaces in DV-1 is not DV-2's result" \
  "$DV_OWNED" "$(dv_no_result DV-2)"

dv_two 20 | story_on_branch spike
run_boundaries
dv_says "AC-2: DV-1's owner does not own DV-2, and DV-2 alone is refused" \
  "$(dv_no_owner DV-2)" "$(dv_done 2)"
dv_exit "AC-2: and that is what fails the run" 1

# Headed 2, 12, 1: the order is the file's, not the numbers', and DV-1 is not
# the front of DV-12.
story_on_branch spike <<'BODY'
## Deferred verifications

Owner: GATES for all three.

**DV-2. The probe.**

    x two

**DV-12. The wrong value.**

    x twelve

**DV-1. The defect put back.**

    x one
BODY
run_boundaries
dv_says "AC-2: an owner above the first entry heading owns none of the three, each refused in the order they are headed" \
  "$(dv_no_owner DV-2)" "$(dv_no_owner DV-12)" "$(dv_no_owner DV-1)" "$(dv_done 3)"

# AC-3, every shape an entry's heading or its result may take, in one section.
# One run accepts them all; the two after it take the results away from half
# the entries each, so each shape is also seen refused, while its neighbours,
# which keep theirs, are not. With tag 5 dropped, DV-5's labelled result is
# MOVED below DV-6's heading rather than removed: whose it is, is where it sits.
dv_shapes() { # [<tag to drop>...]
  dv_body "$@" <<'BODY'
## Deferred verifications

**DV-1. The first heading has no block; a later one does.** Owner: GATES.

- **DV-2. A list item.** Owner: GATES.

@2 ```
@2  x two
@2 ```

 **DV-3. Indented by one space.** Owner: GREEN.

@3     x three

   - **DV-4. Indented by three, with a dash.** Owner: GATES.

@4 ~~~
@4  x four
@4 ~~~

**DV-5. Its result has a label that names it.** Owner: GATES.

@5 **Result, DV-5 (GATES):**
@5
@5     x five

**DV-6. Its result has a label that names nobody.** Owner: GATES.

@-5 **Result, DV-5 (GATES):**
@-5
@-5     x five
@6 *Result, GATES: passed.*
@6
@6 ```
@6  x six
@6 ```

**DV-7. Not to be run after all.** Owner: GATES.
@7 WAIVED - the encoder moved to T-9.

**DV-8. Run together with the next.** Owner: GATES.

**DV-9. Run together with the last.** Owner: GATES.

**DV-12. Not DV-1, and not DV-2.** Owner: GATES.

  **DV-1, run at GATES:**

@1 ```
@1  x one
@1 ```

**DV-8 and DV-9, run at GATES:**

@8 ```
@8  x eight and nine
@8 ```

**DV-12b, run at GATES, in a bold that runs on

@12     x twelve
BODY
}
dv_shapes | story_on_branch spike
run_boundaries
dv_says "AC-3: every heading shape and every place a result may sit: ten entries, nothing refused" \
  "$DV_OWNED" "$(dv_done 10)"
dv_exit "AC-3: and the run is clean" 0

dv_shapes 1 3 5 8 | story_on_branch spike
run_boundaries
dv_says "AC-3: control: with no block under the later heading, the one-space heading, or the heading of two ids, and DV-5's labelled block below DV-6, those five are refused and no other" \
  "$DV_OWNED" "$(dv_no_result DV-1)" "$(dv_no_result DV-3)" "$(dv_no_result DV-5)" "$(dv_no_result DV-8)" "$(dv_no_result DV-9)"

dv_shapes 2 4 6 7 12 | story_on_branch spike
run_boundaries
dv_says "AC-3: control: with the list item's, the three-space heading's, the unlabelled, the waived and DV-12's taken away, those five are refused and no other" \
  "$DV_OWNED" "$(dv_no_result DV-2)" "$(dv_no_result DV-4)" "$(dv_no_result DV-6)" "$(dv_no_result DV-7)" "$(dv_no_result DV-12)"

# What is not a heading. DV-1's only result is itself a line that would be one
# if it were not indented by four spaces.
dv_mentions() { # [<tag to drop>...]
  dv_body "$@" <<'BODY'
## Deferred verifications

DV-1 is the one defect put back; the probe is DV-2, and so in its way is
DV-3, which nobody owes.

<!-- An entry looks like this:
**DV-4. In a comment.** Owner: GATES.
-->

**DV-1. The defect put back.** Unlike DV-5, or **DV-6**, it is owed. Owner: GATES.

### DV-7

*DV-8, run at GATES:*

DV-9: run at GATES.

@T **DV-10. Led by a tab.**

@1     **DV-11. Four spaces: a line of the pasted result.**
BODY
}
dv_mentions | story_on_branch spike
run_boundaries
dv_says "AC-3: a mention, a comment, a second bold, a # heading, one asterisk, a tab and four spaces are not entry headings: the count is 1" \
  "$DV_OWNED" "$(dv_done 1)"
dv_exit "AC-3: and that run is clean" 0

dv_mentions 1 | story_on_branch spike
run_boundaries
dv_says "AC-3: control: the same section without DV-1's result is refused naming DV-1 and no other" \
  "$DV_OWNED" "$(dv_no_result DV-1)"

# Return to RED, R-1. A heading-shaped line inside a closed fence is what was
# pasted, not a heading: it starts no entry and ends none, and the id it quotes
# gets nothing of what is around it. Each odd entry quotes the even one after
# it, whose own owner or result a tag takes away, and each fence has a line
# that a careless reader takes for its end just above the quoted heading: the
# other character (DV-5), fewer of them (DV-7), fewer with words after (DV-9).
# DV-9's owner stands after its fence, and DV-99 is another story's.
dv_quoted() { # [<tag to drop>...]
  dv_body "$@" <<'BODY'
## Deferred verifications

<!-- A fence in a comment is no fence:
```
-->

**DV-1. Quotes the entry after it.** Owner: GATES.

```
report said:
**DV-2** is still owed.
```

**DV-2. b.** Owner: GATES.

@2     x two

**DV-4. Headed before the paste that quotes it.** Owner: GATES.

@4     x four

**DV-3. Has its result further down.** Owner: GATES.

**DV-3, run at GATES:**

@E ```console
**DV-4** is still owed, and so is
**DV-99. Another story's.**
@E ```

**DV-5. A pasted diff.** Owner: GATES.

  ~~~ diff
 ```sh
-**DV-6. What it said.**
+**DV-6. What it says.**
~~~~~

**DV-6. f.** Owner: GATES.

@6     x six

**DV-7. A pasted entry, whole.** Owner: GATES.

     ````
```
**DV-8. h.** Owner: GATES. WAIVED - in the paste.

    x eight, in the paste
     ````

    x seven

@8 **DV-8. h.** Owner: GATES.
@-8 **DV-8. h.** RED cannot run this.

@8     x eight

**DV-9. Its owner is below its fence.**

````
```text
**DV-10** is still owed.
````

Owner: GATES.

**DV-10. j.** Owner: GATES.

@10     x ten
BODY
}
dv_quoted | story_on_branch spike
run_boundaries
dv_says "AC-3 (R-1): a heading quoted inside a closed fence heads nothing: ten entries, nothing refused" \
  "$DV_OWNED" "$(dv_done 10)"
dv_exit "AC-3 (R-1): and that run is clean" 0

dv_quoted 2 4 6 8 10 | story_on_branch spike
run_boundaries
dv_says "AC-1, AC-2 (R-1): an entry quoted in another's pasted output gets no owner, block or waiver from it: the five quoted are refused and no other" \
  "$(dv_no_owner DV-8)" "$(dv_no_result DV-2)" "$(dv_no_result DV-4)" "$(dv_no_result DV-6)" "$(dv_no_result DV-8)" "$(dv_no_result DV-10)"
dv_exit "AC-1, AC-2 (R-1): and that is what fails the run" 1

story_on_branch spike <<'BODY'
## Deferred verifications

1. **The probe.** Owner: GATES.

```
**DV-1** is still owed.
```
BODY
run_boundaries
dv_says "AC-4 (R-1): a section whose only heading is quoted in a closed fence has no entry heading, and is judged whole" \
  "$DV_OWNED" "ok    ## Deferred verifications carries its result"

# A fence nobody closed would hide every entry after it, so it is refused, and
# nothing else is said: whose a line is cannot be told. DV-2 is complete in the
# first; in the second a `## ` line cuts the section short inside a fence that
# looks closed, and DV-2 is never seen; in the fourth no heading is outside.
dv_open="FAIL  story T-1: ## Deferred verifications: a fence in the section is never closed, or another is opened inside it, so whose a line is cannot be told and no entry was judged. A fence is opened by a line that begins, indented or not, with three or more backticks or tildes, and closed by a later line of nothing but the same character, at least as many of them. A line that begins '## ' ends the section, inside a fence too: put a space in front of a pasted one. Close the fence; where the pasted text has fence lines of its own, put it in a longer fence."
story_on_branch spike <<'BODY'
## Deferred verifications

**DV-1. a.** Owner: GATES.

```
 x one

**DV-2. b.** Owner: GATES.

    x two
BODY
run_boundaries
dv_says "AC-1 (R-1): a fence that is never closed is refused, and hides no entry in silence" "$dv_open"
dv_exit "AC-1 (R-1): and that is what fails the run" 1

story_on_branch spike <<'BODY'
## Deferred verifications

**DV-1. a.** Owner: GATES.

```
 x one

**DV-2. b.**

**DV-3. c.** Owner: GATES.

```console
 x three
BODY
run_boundaries
dv_says "AC-1 (R-1): a fence never closed is refused when a later entry's fence with words after it would seem to close it" "$dv_open"

story_on_branch spike <<'BODY'
## Deferred verifications

**DV-1. a.** Owner: GATES.

```
## A heading in the pasted report
```

**DV-2. b.**
BODY
run_boundaries
dv_says "AC-1 (R-1): a '## ' line inside a fence cuts the section short, and that is refused as a fence never closed" "$dv_open"

story_on_branch spike <<'BODY'
## Deferred verifications

Both were run as

```
bash scripts/task.sh test

**DV-1. a.** Owner: GATES.

    x one

**DV-2. b.** Owner: GATES.

    x two
BODY
run_boundaries
dv_says "AC-1 (R-1): a fence opened above the first heading and never closed is refused, not judged whole" "$dv_open"

story_on_branch spike <<'BODY'
## Deferred verifications

1. **The probe.** Owner: GATES.

```
 x the rule, against a real story
BODY
run_boundaries
dv_says "AC-4 (R-1): control: with no heading at all, a fence never closed changes nothing" \
  "$DV_OWNED" "ok    ## Deferred verifications carries its result"

# Return to RED, R-2. A comment opener with no closer - quoted in inline code,
# say - hides no later entry. Inside its own entry the predicates still stop at
# it, all four questions alike: DV-4's second owner and its block are below one.
dv_opener() { # [<tag to drop>...]
  dv_body "$@" <<'BODY'
## Deferred verifications

**DV-1. a.** Owner: GATES.

    x one

Nothing inside an HTML comment (`<!--`) counts.

**DV-2. b.** Owner: GATES.

@2     x two

@3 **DV-3. c.** Owner: GATES.
@-3 **DV-3. c.** RED cannot run this.

@3     x three

**DV-4. d.** Owner: GATES.

@4     x four

<!-- never closed

Owner: REVIEW.

    x below the opener
BODY
}
dv_opener | story_on_branch spike
run_boundaries
dv_says "AC-3 (R-2): a comment opener that is never closed hides no later entry: the count is 4" \
  "$DV_OWNED" "$(dv_done 4)"
dv_exit "AC-3 (R-2): and that run is clean" 0

dv_opener 2 3 4 | story_on_branch spike
run_boundaries
dv_says "AC-1, AC-2 (R-2): entries after an unclosed comment opener are judged, and what is below one in its own entry still counts for nothing" \
  "$(dv_no_owner DV-3)" "$(dv_no_result DV-2)" "$(dv_no_result DV-3)" "$(dv_no_result DV-4)"
dv_exit "AC-1, AC-2 (R-2): and that is what fails the run" 1

# AC-6. The result of an entry owned by REVIEW may need the open pull request.
dv_review() { # [<tag to drop>...]
  dv_body "$@" <<'BODY'
## Deferred verifications

**DV-1. The defect put back.** Owner: GATES.

    x one

**DV-2. The Windows job passes on the pull request.** Owner: REVIEW.

@2     selftest-windows  pass  19m35s
BODY
}
dv_review 2 | story_on_branch spike
run_boundaries
dv_says "AC-6: at REVIEW, an entry owned by REVIEW with no result is noted, not refused, and the results are not called complete" \
  "$DV_OWNED" "$(dv_waits DV-2)"
dv_exit "AC-6: and the pull request may be opened" 0

dv_review 2 | story_on_branch spike '' DONE
run_boundaries
dv_says "AC-6: at DONE the same entry is refused, and nothing is noted" \
  "$DV_OWNED" "$(dv_no_result DV-2)"
dv_exit "AC-6: and that is what fails the run at DONE" 1

for p in REVIEW DONE; do
  dv_review | story_on_branch spike '' "$p"
  run_boundaries
  dv_says "AC-6: at $p the same entry with its own result is complete, with no note" \
    "$DV_OWNED" "$(dv_done 2)"
  dv_exit "AC-6: and the run at $p is clean" 0
done

# Owned by REVIEW is DECLARED, as an owner is, and it is the entry's. Notes and
# refusals come in entry order, after the owners.
story_on_branch spike <<'BODY'
## Deferred verifications

**DV-2.** Owner: REVIEW.

**DV-1.** Owner: GATES, checked again at REVIEW.

**DV-4.** Owner: GATES for the first half. Owner: REVIEW for the second.

**DV-3.** RED cannot run this; REVIEW can.
BODY
run_boundaries
dv_says "AC-6: control: only an entry that declares Owner: REVIEW waits; one owned by GATES, or by nobody, is refused at REVIEW" \
  "$(dv_no_owner DV-3)" "$(dv_waits DV-2)" "$(dv_no_result DV-1)" "$(dv_waits DV-4)" "$(dv_no_result DV-3)"

# AC-4. No line reads as an entry heading, so the section is judged whole, in
# today's words, and an owner of REVIEW does not make it wait.
dv_body <<'BODY' | story_on_branch spike
## Deferred verifications

### DV-1

*DV-2, the Windows job:* Owner: REVIEW.

DV-3: the same.

@T **DV-4. Led by a tab.**
BODY
run_boundaries
dv_says "AC-4: a section with no entry heading is judged whole and refused at REVIEW, whoever owns it" \
  "$DV_OWNED" "$WANT_3H"
dv_exit "AC-4: and that is what fails the run" 1

story_on_branch spike <<'BODY'
## Deferred verifications

<!-- REQUIRED when a verification cannot run in the phase that wants it.
**DV-1. The shape of an entry.** Owner: GATES. -->
BODY
run_boundaries
dv_says "AC-4: a section holding only a comment is not asked about, an entry heading inside it or not" ""
dv_exit "AC-4: and that run is clean" 0

# The check reads the story of THIS branch. T-2 is somebody else's, long DONE,
# from before the rule.
dv_two | story_on_branch spike
printf -- '---\nid: T-2\ntitle: Second\nslug: second\ntype: spike\nstatus: done\nphase: DONE\nbranch:\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Deferred verifications\n\n**DV-1. Never run.** Owner: GATES.\n' \
  > "$FIX/docs/backlog/stories/T-2.md"
commit_all "a DONE story with an entry nobody ran"
run_boundaries
assert_eq "AC-4: another story's entry with no result refuses nothing on this branch" \
  "" "$(grep -F '## Deferred verifications' <<< "$out" | grep '^FAIL')"
dv_exit "AC-4: and this story still merges" 0

# ---------------------------------------------------------------------------
describe "HARNESS-180 AC-3: a section that could not be split is refused, once, in those words"

# An entry id too long to be a file name is what the splitter cannot write into
# a scratch folder that exists. unsplit_said counts this one line and reads the
# status; HARNESS-181 AC-1, on the same run, compares every line of the section's.
UNSPLIT="FAIL  story T-1: could not split ## Deferred verifications into its entries"
unsplit_said() { # "exit <rc>, <n>" for the run just made
  printf 'exit %s, %s' "$rc" "$(awk -v l="FAIL  story T-1: could not split ## Deferred verifications into its entries" \
    '$0 == l { c++ } END { print c + 0 }' <<<"$out")"
}
unsplit_story() { # <the second entry's heading, less its two asterisks>
  story_on_branch spike <<BODY
## Deferred verifications

**DV-1. First.** Owner: GATES.

    1 failed, 27 passed

**$1** Owner: GATES.

    1 failed, 27 passed
BODY
}
unsplit_story "DV-$(printf '%0300d' 0 | tr 0 9). A name too long to be a file."
run_boundaries
assert_eq "HARNESS-180 AC-3: with a second entry whose name is too long to be a file, the story is refused in that one line" \
  "exit 1, 1" "$(unsplit_said)"
# HARNESS-181 AC-1. The same run, every line of the section's: nothing is said of
# an entry that could not be read, so neither is called unowned or unverified.
dv_says "HARNESS-181 AC-1: a section that could not be split gets the split refusal and no verdict on any entry" "$UNSPLIT"
unsplit_story "DV-2. A name short enough."
run_boundaries
assert_eq "HARNESS-180 AC-3 control: with the second entry named DV-2 the story merges and is not told so" \
  "exit 0, 0" "$(unsplit_said)"

# ---------------------------------------------------------------------------
describe "HARNESS-181: after a split that failed nothing is said of an entry, refused or ok"

# AC-2. An `awk` first on PATH stands in for the splitter's call only, the one
# with an argument out=<path>/dv-<pid>; every other call goes to the real awk,
# whose path is taken before PATH changes. It lives in the fixture's .git, so no
# commit holds it and the exit trap has it if the run is cut short.
h181_real_awk="$(command -v awk)"
h181_bin="$FIX/.git/h181-awk"
h181_run() { # <works|idle> <status>   run_boundaries, the splitter's awk exiting <status>
  local path0="$PATH" work="\"$h181_real_awk\" \"\$@\""
  [ "$1" = works ] || work=":"
  mkdir -p "$h181_bin"
  cat > "$h181_bin/awk" <<AWK
#!/usr/bin/env bash
for a in "\$@"; do case "\$a" in out=*/dv-*)
$work
exit $2 ;; esac; done
exec "$h181_real_awk" "\$@"
AWK
  chmod +x "$h181_bin/awk"
  PATH="$h181_bin:$PATH"
  run_boundaries
  PATH="$path0"
  rm -rf "$h181_bin"
}
unsplit_story "DV-2. A name short enough."
h181_run works 0
dv_says "HARNESS-181 AC-2 control: with the stand-in awk doing the splitter's work and exiting 0, both entries are judged and complete" \
  "$DV_OWNED" "$(dv_done 2)"
h181_run works 2
dv_says "HARNESS-181 AC-2 (a): the splitter's awk writes every entry, prints every id and exits 2: the split refusal and nothing else" "$UNSPLIT"
dv_exit "HARNESS-181 AC-2 (a): and that is what fails the run" 1
h181_run idle 2
dv_says "HARNESS-181 AC-2 (b): the splitter's awk writes and prints nothing and exits 2: the split refusal and nothing else" "$UNSPLIT"
dv_exit "HARNESS-181 AC-2 (b): and that is what fails the run" 1

# AC-3. The control for all of the above: a section that CAN be split is judged.
story_on_branch spike <<'BODY'
## Deferred verifications

**DV-1. First.** RED cannot run this.

**DV-2. Second.** Owner: GATES.

    1 failed, 27 passed
BODY
run_boundaries
dv_says "HARNESS-181 AC-3: in a section that can be split, an entry with no owner and no result is refused for both, and the complete one for neither" \
  "$(dv_no_owner DV-1)" "$(dv_no_result DV-1)"
dv_exit "HARNESS-181 AC-3: and that is what fails the run" 1

# ---------------------------------------------------------------------------
describe "machine-local state is never committed"

# current-story.env carries the phase the guard reads. Committing it publishes
# one machine's idea of which story is active to everyone who checks the branch
# out. rules.md says it must never happen - and the check had no fixture, so
# inverting its condition, to fire only when the file is ABSENT, was invisible.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D harness/committed-state >/dev/null 2>&1
git -C "$FIX" checkout -q -b harness/committed-state 2>/dev/null
mkdir -p "$FIX/.claude/state"
printf 'STORY_ID=T-1\nPHASE=GREEN\n' > "$FIX/.claude/state/current-story.env"
git -C "$FIX" add -f .claude/state/current-story.env >/dev/null 2>&1
commit_all "somebody committed the lock file"
run_boundaries
refused "a committed current-story.env is refused" "is tracked; it is machine-local state"
# And it does not say the opposite in the same breath. The `ok` sat OUTSIDE the
# `if`, so the one repository this rule exists for was told both at once.
case "$out" in
  *"ok    harness state not tracked"*)
    _bad "and does not also report it clean" "both, in one run: $out" ;;
  *) _ok "and does not also report it clean" ;;
esac

# ---------------------------------------------------------------------------
describe "a section is not empty because it was too big to read"

# Reported from a consuming project, reproduced here before being fixed:
#
#   strip_comments | grep -q '[^[:space:]]'
#
# `strip_comments` is an awk that buffers the whole input and writes it in ONE
# printf at END. `grep -q` exits at its first match, the writer dies of SIGPIPE,
# and `set -uo pipefail` promotes 141 to the pipeline's status - so the predicate
# returns FALSE for a section that plainly has content. Measured on this machine:
# 1,000 and 50,000 bytes exit 0; 200,000 and 1,500,000 exit 141.
#
# It fails CLOSED, which is the better direction, but it refuses a good PR and it
# strikes exactly the stories that wrote the most. And the threshold is a RACE on
# the pipe buffer rather than a constant: the same shape passed on Windows and
# failed on ubuntu-latest in the reporting project.
#
# 1.5 MiB rather than the ~200 KB that reproduces here, because the buffer size
# is what varies between machines and this test must fail on the defect wherever
# it runs.
#
# ONE awk, not `yes ... | head -c`. `head -c` leaves at its byte limit, the
# `yes` behind it dies of SIGPIPE, and `set -uo pipefail` promotes 141 to the
# status of the pipeline that IS this function's body - so big_section itself
# returns false, in a suite written to catch exactly that shape. Same bytes
# (31,457 whole lines plus the first 14 of the next), one process, no pipe.
# WORLD-086 R-1.
big_section() {
  awk 'BEGIN { l = "the handoff says what the next agent needs to know\n"
               n = 1572864
               while (n >= length(l)) { printf "%s", l; n -= length(l) }
               if (n > 0) printf "%s", substr(l, 1, n) }' < /dev/null
}

git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
{
  printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\n'
  big_section; printf '\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "a story whose handoff is enormous"
run_boundaries
case "$out" in
  *"## Handoff is empty"*)
    _bad "a 1.5 MiB handoff is not reported empty" "it was called empty: the predicate died of SIGPIPE" ;;
  *) _ok "a 1.5 MiB handoff is not reported empty" ;;
esac

# THE CONTROL. Without it, a predicate rewritten to answer "yes" unconditionally
# passes the assertion above, and the rule stops being a rule.
{
  printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\n'
  printf -- '<!-- REQUIRED. Still not written. -->\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "and one whose handoff is still the template"
run_boundaries
refused "while a template-only one still is" "## Handoff is empty"

# The same shape guards ## Regressions, where the question is whether the
# section SHOWS its failure rather than merely describing one. A fenced block a
# megabyte in is still a fenced block.
{
  printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
  printf -- '## Regressions\n\nCorrected the AC-2 assertion. Probed by mutation:\n\n```\n'
  big_section; printf '\n x the assertion fails against the mutant\n```\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "a regressions section with a very large fenced block"
run_boundaries
# ASSERTED ON THE `ok` LINE, not on the absence of the complaint. When
# has_content dies of SIGPIPE the section reads as ABSENT, and an absent
# ## Regressions is not a complaint - so "the complaint is missing" was true
# for a reason that had nothing to do with the fence being found. That version
# of this assertion passed against the defect it was written for.
assert_contains "a fenced block a megabyte in is still shown" \
  "ok    ## Regressions carries pasted output" "$out"

# THE FOURTH INSTANCE, and the one that proves the point about not fixing this
# by dropping `pipefail`. It is not one of the two named helpers - it is an
# inline `printf | strip_comments | grep -qiE` looking for the owner of a
# deferred verification, with the same buffering writer and the same
# early-exiting reader. Fixing only `has_content` and `has_pasted_output` would
# have left a large ## Deferred verifications refused for naming no owner while
# naming one in its first line.
{
  printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
  printf -- '## Deferred requirements placeholder\n\n'
  printf -- '## Deferred verifications\n\nAC-2 cannot run until the renderer exists. Owner: GATES\n\nResult, run at GATES:\n\n```\n x the property fails against the lossy encoder\n```\n\n'
  big_section; printf '\n'
} > "$FIX/docs/backlog/stories/T-1.md"
commit_all "a very large deferred-verifications section that names its owner"
run_boundaries
assert_contains "an owner named a megabyte from the end is still found" \
  "ok    ## Deferred verifications names the phase that owns each entry" "$out"

# HARNESS-175. The same size, with entries: whatever carries an entry's text to
# the predicates has to carry a megabyte of it, and DV-2 is still judged by
# itself behind it.
{
  printf -- '## Deferred verifications\n\n**DV-1. The defect put back.** Owner: GATES.\n\n'
  big_section
  printf -- '\n\n```\n x the property fails against the lossy encoder\n```\n\n**DV-2. The probe.** Owner: GATES.\n'
} | story_on_branch spike
run_boundaries
dv_says "HARNESS-175 AC-1: a megabyte into DV-1 its result is still found, and DV-2 after it is still refused" \
  "$DV_OWNED" "$(dv_no_result DV-2)"

# ---------------------------------------------------------------------------
describe "the gate record is a stamp on a tree, not a sentence about one"

# Law 3: the record carries a hash of the code the gates ran against, and this
# script refuses a PR where that hash does not describe the code being merged.
# Nothing observed any part of that. Deleting the comparison outright -
# `[ "$rec" = "$now" ]` replaced by `true` - passed 59 of 59, because no fixture
# ever produced a mismatch for it to miss.
#
# Writing a CONSTANT stamp is already caught, by the exit-status assertions
# added for the story checks: a stamp that describes no tree makes the clean
# fixture refuse, and something finally reads the status. That is the opposite
# direction from this one. A broken comparison makes runs more PERMISSIVE, and
# nothing permissive is visible without an input that ought to have been
# refused.
GATE_STORY_NOTE='1. PO decision: the `types` gate is BLOCKED here, not failing - Smart App Control
   refuses the locally built binary by reputation (os error 4551), the branch does
   not touch it, and the same command passes elsewhere. Marking types pending CI.'

printf '%s\n' "$GATE_STORY_NOTE" | story_blocked REVIEW
run_boundaries
assert_contains "a record made against this tree matches it" \
  "ok    gate record matches the working tree" "$out"
assert_eq "and a record matching this tree leaves the run clean" 0 "$rc"

# End to end, and the direct form of "the stamp is a real hash": what gates.sh
# wrote equals gate_tree_hash computed independently over the same tree. The
# assertion above would also fail against a constant, but only as a side effect
# of the constant happening not to match - this one says what is actually
# claimed.
rec_tree="$(sed -nE 's/^[[:space:]]*tree:[[:space:]]*([0-9a-f]+).*/\1/p' \
  "$FIX/docs/backlog/stories/T-1.md" | head -1)"
live_tree="$( cd "$FIX" && CLAUDE_PROJECT_DIR="$FIX" bash -c \
  '. .claude/hooks/lib.sh; gate_tree_hash' 2>/dev/null )"
assert_eq "and the stamp gates.sh wrote IS that hash" "$live_tree" "$rec_tree"

# Source moved after the run. The test moves with it, so that section 3a is
# satisfied and the only thing left to refuse this PR is the stamp.
printf 'export const x = 2\n'                       > "$FIX/src/main.ts"
printf 'test("x", () => {})\n// and one more\n'     > "$FIX/tests/main.test.ts"
commit_all "code changed after the gates ran"
run_boundaries
refused "a stamp describing a different tree is refused" "gates were recorded against tree"

# And a TEST changing is enough on its own. The hash covers test files because a
# suite edited after the last full run is exactly the case law 3 exists for -
# the gates passed against code nobody is merging. Dropping `test` from the
# gated set left the stamp matching, and passed all 14 suites.
printf '%s\n' "$GATE_STORY_NOTE" | story_blocked REVIEW
printf 'test("x", () => {})\n// a case added after the run\n' > "$FIX/tests/main.test.ts"
commit_all "only a test changed after the gates ran"
run_boundaries
refused "a test changing alone breaks the stamp too" "gates were recorded against tree"

# ---------------------------------------------------------------------------
describe "the local verdict and CI's verdict agree about an untracked file (HARNESS-014, AC-2)"

# CI recomputes the stamp from the PR head COMMIT (PR_HEAD_SHA set), which holds
# no untracked file. The local run recomputed it from the working tree with
# `git add -A`, which folded every untracked gated file in. So a record made
# against a clean tree was refused locally the moment a stray .patch appeared,
# while CI accepted the same commit - and HARNESS-012 and -013 ran this script in
# a throwaway worktree to get an answer they could trust. After HARNESS-014 the
# working-tree hash is the tree `git commit -a` would make, and the two agree.
run_boundaries_at_head() { # sets $out and $rc, with PR_HEAD_SHA at HEAD, as CI and ci-local.sh do
  out="$( cd "$FIX" && GITHUB_HEAD_REF= PR_HEAD_SHA="$(git rev-parse HEAD)" bash scripts/check-boundaries.sh main 2>&1 )"
  rc=$?
}

printf '%s\n' "$GATE_STORY_NOTE" | story_blocked REVIEW      # record made by gates.sh, tree fully committed
mkdir -p "$FIX/handoff"
printf 'diff --git a/x b/x\n' > "$FIX/handoff/x.patch"         # untracked; classifies source, as the specimen does
run_boundaries
assert_contains "AC-2: an untracked gated file does not spoil the local verdict" \
  "ok    gate record matches the working tree" "$out"
assert_eq "AC-2: and the local run exits 0" 0 "$rc"
run_boundaries_at_head
assert_contains "AC-2: CI's verdict on the same commit is the same" \
  "ok    gate record matches commit" "$out"
assert_eq "AC-2: and CI's run exits 0" 0 "$rc"

# Control: a COMMITTED change to a tracked source file is refused by both, with
# the same message. The test moves with it so that only the stamp is left to
# refuse. Without this, "always say the record matches" passes AC-2.
printf 'export const x = 4\n'                       > "$FIX/src/main.ts"
printf 'test("x", () => {})\n// and one more\n'     > "$FIX/tests/main.test.ts"
commit_all "source changed after the gates ran, stray still present"
run_boundaries
refused "AC-2 control: a committed source change is refused locally" "gates were recorded against tree"
run_boundaries_at_head
refused "AC-2 control: and refused by CI's computation too" "gates were recorded against tree"
# The stray was swept into that commit by commit_all's `add -A`. Take it out of
# the tree so that no later block inherits a source file none of them wrote.
git -C "$FIX" rm -q -r --cached handoff >/dev/null 2>&1
rm -rf "$FIX/handoff"
commit_all "stray removed"

# ---------------------------------------------------------------------------
describe "production code arrives with tests, or with an inventory"

# Law 1, at the commit. Replacing the condition with `false` sends every PR down
# the else branch, where it prints
#   ok    source changes accompanied by test changes (3 source, 0 test)
# which is the line a CORRECT pr gets. The rule off, and reporting a pass in the
# same breath - the same shape as the `harness state not tracked` defect, and
# 59 of 59 green. No fixture changed source without changing tests.

story_on_branch <<'EOF'
## Notes

One clean cycle.
EOF
printf 'export const x = 99\n' > "$FIX/src/main.ts"
commit_all "source with no test"
run_boundaries
refused "a feature story whose source moved alone" \
  "Production code ships with the test that demanded it"

# The control. Without it, "refuse every diff that touches source" passes the
# assertion above, and the else branch - the one that prints the reassuring
# line - is never shown to be reachable for the right reason.
story_on_branch <<'EOF'
## Notes

One clean cycle.
EOF
printf 'export const x = 100\n'                      > "$FIX/src/main.ts"
printf 'test("x", () => {})\n// covering it\n'       > "$FIX/tests/main.test.ts"
commit_all "source with the test that demanded it"
run_boundaries
assert_contains "but source WITH a test is accepted" \
  "ok    source changes accompanied by test changes" "$out"

# scaffold_story <type>   A story of <type> at REVIEW whose ## Scaffold
# inventory is whatever arrives on stdin. The bootstrap exception is the only
# way source may arrive without tests, and it is not free: every production file
# written has to be named.
scaffold_story() {
  local t="$1" inv; inv="$(cat)"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
  git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
  mkdir -p "$FIX/docs/backlog/stories"
  {
    printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: %s\nstatus: todo\nphase: REVIEW\nbranch: story/T-1-fixture\n---\n\n' "$t"
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
    printf -- '## Scaffold inventory\n\n%s\n' "$inv"
  } > "$FIX/docs/backlog/stories/T-1.md"
}

# Template-only is empty: the template is mostly comments, and a story that
# never filled it in has claimed nothing.
scaffold_story chore <<'EOF'
<!-- REQUIRED for a bootstrap or chore story that writes production code: every
     file written, and the test that covers it. -->
EOF
printf 'export const x = 1\nexport const y = 2\n' > "$FIX/src/main.ts"
commit_all "a chore that writes source and lists nothing"
run_boundaries
refused "a chore with a template-only inventory" "## Scaffold inventory is empty"

# Named, but not all of them. The per-file check is what makes the inventory an
# inventory rather than a paragraph.
scaffold_story chore <<'EOF'
src/main.ts - the entry point, covered by tests/main.test.ts
EOF
printf 'export const x = 1\n'      > "$FIX/src/main.ts"
printf 'export const helper = 1\n' > "$FIX/src/helper.ts"
commit_all "a chore that writes two files and lists one"
run_boundaries
refused "a source file missing from the inventory" "not named in ## Scaffold inventory:"
assert_contains "and the refusal names the file it missed" "src/helper.ts" "$out"

# The control for both of the above: an inventory that does account for
# everything is accepted, so neither is satisfied by a check that refuses every
# scaffold story it sees.
scaffold_story chore <<'EOF'
src/main.ts   - the entry point, covered by tests/main.test.ts
src/helper.ts - the helper it calls, covered by tests/main.test.ts
EOF
printf 'export const x = 1\n'      > "$FIX/src/main.ts"
printf 'export const helper = 1\n' > "$FIX/src/helper.ts"
commit_all "a chore that lists everything it wrote"
run_boundaries
assert_contains "an inventory naming every file is accepted" \
  "ok    every changed source file is named in ## Scaffold inventory" "$out"

# ---------------------------------------------------------------------------
describe "a story that predates touches: is still accepted (HARNESS-006, AC-5 control)"

# HARNESS-006 added `touches:` to the story template and to what
# `plan.sh conflicts` reads. It is a NEW field: every story already in a
# backlog lacks it, and a required-key check that grew a sixth key would make
# the whole backlog unmergeable in one release. So a story with no `touches:`
# key raises nothing about it. story_on_branch writes exactly such a story.
#
# PASSES ON ARRIVAL: nothing refuses the key's absence today, so this assertion
# has never been watched to fail. It is earned in GATES, per the story's
# `## Deferred verifications`, by adding `touches` to check-boundaries.sh's
# required-key loop (`for key in id title type status phase`) through
# scripts/mutate.sh and watching THIS assertion go red - the refusal that
# mutation prints is `frontmatter missing 'touches'`, which the needle below
# matches. The needle is the bare word so that any other spelling of a refusal
# about the key is caught too; the check's output names no other "touches".
story_on_branch <<'EOF'
## Notes

Written before the field existed.
EOF
run_boundaries
assert_not_contains "a story with no touches: key is not refused for lacking one" \
  "touches" "$out"

# ---------------------------------------------------------------------------
describe "GREEN and GATES add no suppression to source (HARNESS-081): the fixture"

# Issue #132. The lock freezes tests in GREEN and GATES, and 3i reads what RED
# puts in a manifest; nothing read what GREEN and GATES ADD to source, and the
# cheapest way to make a lint, type or coverage gate stop complaining is a
# one-line directive that silences the tool. Block 3j walks every GREEN and
# GATES commit, as 3i walks RED ones, and refuses an added line that is a
# suppression directive unless the story's ## Suppressions declares it.
#
# THE FIXTURE IS A SPIKE, AND THAT IS WHAT MAKES $rc MEAN SOMETHING. A feature
# story at REVIEW needs a ## Gate results record only a real gates.sh run can
# write, so every feature fixture in this file exits 1 whatever 3j does, and a
# refusal's status assertion would be satisfied by 3e. A spike at REVIEW needs
# no record, and its ## Scaffold inventory names every path the branch changes,
# so a branch this rule does not refuse exits 0 - the premise below, checked
# before anything relies on it. Nothing in the rule may key on the story type:
# AC-1 is pinned on a feature story as well, by its whole line.

# _src_story <phase> <inventory paths> [body] [type]   Writes the T-1 story.
_src_story() {
  {
    printf -- '---\nid: T-1\ntitle: Fixture story\nslug: fixture\ntype: %s\nstatus: todo\nphase: %s\nbranch: story/T-1-fixture\n---\n\n' "${4:-spike}" "$1"
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
    printf -- '## Scaffold inventory\n\n%s - fixture\nsrc/clean.ts - fixture\n' "$2"
    [ -n "${3:-}" ] && printf -- '\n%s\n' "$3"
  } > "$FIX/docs/backlog/stories/T-1.md"
}
# _src_branch   A fresh story/T-1-fixture cut from main.
_src_branch() {
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D story/T-1-fixture >/dev/null 2>&1
  git -C "$FIX" checkout -q -b story/T-1-fixture 2>/dev/null
  mkdir -p "$FIX/docs/backlog/stories"
}
# _short   The short form of HEAD, as check-boundaries.sh prints a commit.
_short() { local c; c="$(git -C "$FIX" rev-parse HEAD)"; printf '%s' "${c:0:7}"; }

# source_story <phase> <path> <line> [then]   C-5's helper, in the shape of
# manifest_story: a branch whose first commit carries the story at <phase> and
# appends <line> to <path> (creating it), and whose last moves the story to
# REVIEW with the body on stdin appended - which is how a ## Suppressions entry
# reaches the WORKING-TREE story the rule reads. Sets $sup_c (the short commit
# that added <line>) and $sup_n (its line number in the file as committed).
#   [then] = clean   a GREEN commit appending a clean line to src/clean.ts sits
#                    in between, so the rule has a commit it must judge
#   [then] = GATES   a GATES commit appends <line> to <path> a second time, and
#                    sets $sup_c2 and $sup_n2 for it
# SRC_STORY_TYPE overrides the story type (default spike).
source_story() {
  local phase="$1" path="$2" line="$3" then="${4:-}" t="${SRC_STORY_TYPE:-spike}" body
  body="$(cat)"
  _src_branch
  mkdir -p "$(dirname "$FIX/$path")"
  _src_story "$phase" "$path" "" "$t"
  printf '%s\n' "$line" >> "$FIX/$path"
  commit_all "T-1 $phase adds a line to $path"
  sup_c="$(_short)"; sup_n="$(awk 'END { print NR }' "$FIX/$path")"
  case "$then" in
    clean)
      _src_story GREEN "$path" "" "$t"
      printf 'export const clean = 1\n' >> "$FIX/src/clean.ts"
      commit_all "T-1 GREEN, a clean source change" ;;
    GATES)
      _src_story GATES "$path" "" "$t"
      printf '%s\n' "$line" >> "$FIX/$path"
      commit_all "T-1 GATES adds the same line again"
      sup_c2="$(_short)"; sup_n2="$(awk 'END { print NR }' "$FIX/$path")" ;;
  esac
  _src_story REVIEW "$path" "$body" "$t"
  commit_all "T-1 to review"
}

# The refusal, as C-2 states it, byte for byte, and pinned as a WHOLE line: a
# substring needle is satisfied by a message that dropped the line number or
# named the wrong phase in a clause the needle did not reach.
SUP_TAIL=". GREEN and GATES may not silence a tool to reach green; if this one is needed, declare it in ## Suppressions - one line carrying the path, the rule id and 'approved by <who>', with the reason - and say why in that line."
# want_3j <commit> <PHASE> <path> <line no> <rule id> <added line, trimmed> [suffix]
want_3j() { printf "FAIL  story T-1: commit %s (%s) added a suppression to '%s' line %s [%s]: %s%s%s" "$1" "$2" "$3" "$4" "$5" "$6" "$SUP_TAIL" "${7:-}"; }
# want_3j_ok <n>   The rule's summary line over <n> judged commits (C-1 b).
want_3j_ok() { printf 'ok    GREEN/GATES added no suppression (%s commit(s) judged)' "$1"; }
# sup_fails   Every line of $out this rule printed as a refusal - the lines, not
# a count, so a failure names them. A here-string, never a pipe.
sup_fails() { grep -F -- 'added a suppression to' <<< "$out"; }
# sup_nfail   How many such lines.
sup_nfail() { grep -cF -- 'added a suppression to' <<< "$out"; }
# sup_count <line>   How many whole lines of $out equal <line>.
sup_count() { grep -cxF -- "$1" <<< "$out"; }

AC1_LINE='// eslint-disable-next-line @typescript-eslint/no-explicit-any'

# A known baseline on main: src/main.ts is one line, so a line appended to it is
# line 2; and no T-1 story on main, so every branch's story is new in the PR
# and 3d has no criteria to compare (an earlier describe commits one to main).
git -C "$FIX" checkout -q main 2>/dev/null
printf 'export const x = 1\n' > "$FIX/src/main.ts"
git -C "$FIX" rm -q --cached docs/backlog/stories/T-1.md >/dev/null 2>&1
rm -f "$FIX/docs/backlog/stories/T-1.md"
commit_all "HARNESS-081 baseline: src/main.ts is one line, no T-1 on main"

# The premise. PASSES ON ARRIVAL, by design: it is a claim about the fixture,
# not about 3j, and it is what makes the `rc 0` and `rc 1` halves below say
# something about this rule rather than about some other one.
source_story GREEN src/main.ts 'export const y = 2' </dev/null
run_boundaries </dev/null
assert_eq "fixture: a spike branch whose GREEN commit adds a clean line exits 0, and nothing objects" \
  "0|" "$rc|$(grep '^FAIL' <<< "$out")"

# ---------------------------------------------------------------------------
describe "AC-1: a suppression added in GREEN or GATES is refused, by path, line, commit and phase"

for ph in GREEN GATES; do
  source_story "$ph" src/main.ts "$AC1_LINE" </dev/null
  run_boundaries </dev/null
  whole_line "AC-1 ($ph): the refusal names eslint-disable, src/main.ts, line 2, the commit and $ph" \
    "$(want_3j "$sup_c" "$ph" src/main.ts 2 eslint-disable "$AC1_LINE")"
  assert_eq "AC-1 ($ph): it is the only refusal this rule prints" 1 "$(sup_nfail)"
  assert_eq "AC-1 ($ph): and the run exits 1, where the same branch without the line exits 0" 1 "$rc"
  assert_eq "AC-1 ($ph): and no summary line claims the commit was clean beside the refusal" 0 \
    "$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"
done

# The rule is about the commit's phase and the path's category, never the story
# type - the spike fixture must not be what makes it fire.
SRC_STORY_TYPE=feature source_story GREEN src/main.ts "$AC1_LINE" </dev/null
run_boundaries </dev/null
whole_line "AC-1: a feature story's GREEN commit is refused by the same whole line" \
  "$(want_3j "$sup_c" GREEN src/main.ts 2 eslint-disable "$AC1_LINE")"

# A-1 (a), diff review finding 1. The documented GATES -> REVIEW step sets the
# phase and only THEN commits, so a fix still uncommitted at that moment lands in
# a commit whose own story says REVIEW. Judged by its first parent's phase
# (C-9), and the FAIL line says both: `(REVIEW, after GATES)`. The branch: a
# story-only commit at <parent phase> (no source path, so not itself a judged
# commit), then ONE commit that sets REVIEW and appends the AC-1 line.
for pph in GATES GREEN; do
  _src_branch
  _src_story "$pph" src/main.ts
  commit_all "T-1 to $pph"
  _src_story REVIEW src/main.ts
  printf '%s\n' "$AC1_LINE" >> "$FIX/src/main.ts"
  commit_all "T-1 to review, with the $pph work still uncommitted"
  rev_c="$(_short)"
  run_boundaries </dev/null
  whole_line "AC-1 (REVIEW after $pph): a line committed by the step that sets REVIEW is refused, naming 'REVIEW, after $pph'" \
    "$(want_3j "$rev_c" "REVIEW, after $pph" src/main.ts 2 eslint-disable "$AC1_LINE")"
  assert_eq "AC-1 (REVIEW after $pph): rc|refusals|summary - refused once, and nothing calls it clean" \
    "1|1|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"
done

# A-1 (b), diff review finding 6. Every case above adds ONE line, so it is the
# first of its hunk and its number is the hunk header's: a counter that never
# advances would pass them all. Three lines appended in one GREEN commit, the
# needle third: src/main.ts is one line on main, so the needle is line 4. PASSES
# ON ARRIVAL (the counter is right today); earned by a mutate.sh run deleting the
# `ln++` for an added line, in ## Regressions, Return 1.
source_story GREEN src/main.ts $'export const a = 1\nexport const b = 2\n// @ts-ignore' </dev/null
run_boundaries </dev/null
whole_line "AC-1: the third of three lines added in one hunk is refused by ITS line number, 4, not the hunk's first" \
  "$(want_3j "$sup_c" GREEN src/main.ts 4 ts-ignore '// @ts-ignore')"
assert_eq "AC-1: three lines in one hunk - the two clean ones are not refused (refusals)" 1 "$(sup_nfail)"

# ---------------------------------------------------------------------------
describe "AC-2: every row of the needle table is refused by its rule id, in GREEN and in GATES"

# C-2's table, one row per example line: <rule id>|<path>|<example added line>.
# HARNESS-082 appends its rows HERE and inherits both the refusal below and the
# path inventory. Paths are `source` by the real paths.conf the fixture copies;
# the two config-file linters' rows go to a Dockerfile and a Makefile, which it
# calls `config`, so no classification is faked.
# The last two rows are A-1's (finding 5): directives the tools honour with no
# space before the opener, which an anchor of whitespace alone missed.
AC2_ROWS="$(cat <<'ROWS'
eslint-disable|src/main.ts|// eslint-disable-next-line @typescript-eslint/no-explicit-any
ts-ignore|src/main.ts|// @ts-ignore
biome-ignore|src/main.ts|// biome-ignore lint/suspicious/noExplicitAny: legacy
noqa|src/app.py|x = eval(s)  # noqa: S307
type-ignore|src/app.py|y = f()  # type: ignore[attr-defined]
rust-allow|src/lib.rs|#[allow(dead_code)]
rust-allow|src/lib.rs|#![allow(clippy::all)]
gd-warning-ignore|src/player.gd|@warning_ignore("unused_parameter")
coverage-ignore|src/main.ts|/* istanbul ignore next */
coverage-ignore|src/main.ts|// c8 ignore start
no-cover|src/app.py|def f():  # pragma: no cover
stryker-disable|src/main.ts|// Stryker disable next-line all
hadolint-ignore|Dockerfile|# hadolint ignore=DL3008
shellcheck-disable|Makefile|# shellcheck disable=SC2086
eslint-disable|src/main.ts|foo();// eslint-disable-line
noqa|src/app.py|x = eval(s)# noqa
stub-throw|src/main.ts|throw new Error("not implemented")
stub-throw|src/main.ts|throw Error('Not Implemented')
stub-throw|src/main.ts|  throw new NotImplementedError()
stub-throw|src/main.ts|const f = () => { throw new Error(`TODO: wire the cache`) }
stub-throw|src/main.ts|throw new Error("unimplemented")
stub-todo|src/lib.rs|todo!()
stub-todo|src/lib.rs|unimplemented!("later")
stub-todo|src/lib.rs|    Some(todo!())
stub-todo|src/lib.rs|    _ => unreachable!(),
stub-todo|src/lib.rs|let x = todo!();
stub-raise|src/app.py|raise NotImplementedError
stub-raise|src/app.py|    raise NotImplementedError("later")
stub-gd|src/player.gd|push_error("not implemented")
stub-gd|src/player.gd|assert(false)
stub-gd|src/player.gd|    assert( false, "unreachable")
stub-throw|src/main.ts|throw new Error("Method not implemented.");
stub-throw|src/main.ts|throw new Error('not yet implemented')
stub-throw|src/main.ts|throw new Error("NOT IMPLEMENTED")
stub-gd|src/player.gd|push_error("Not implemented")
empty-handler|src/main.ts|} catch (e) {}
empty-handler|src/main.ts|} catch {}
empty-handler|src/app.py|except: pass
empty-handler|src/app.py|    except Exception: ...  # swallowed
ROWS
)"
# HARNESS-082's return 1 (diff review round 1, findings 2-4) appended the last
# eight rows above, from the amended C-1: TypeScript's quick-fix stub (a prefix
# inside the quotes), `not yet implemented` in single quotes, the upper-case
# spelling; GDScript's capital-N push_error; and the ONE-LINE empty handler in
# its two shapes - a brace pair with nothing between, and `except ...:` with
# `pass` or `...` and an optional comment - refused under the same rule id as
# C-3's two-line window.
# HARNESS-082 appended the last fifteen rows above (its C-1 table, the four stub
# rows): every spelling the contract names - `throw` with and without `new`, a
# custom NotImplementedError class, the message in any of its three quote
# characters and case; `todo!`/`unimplemented!`/`unreachable!` after `(`, `=>`,
# `=` and indentation (the widened `O`); `raise` bare and with a message; and
# GDScript's two spellings. They are refused by HARNESS-081's wording, byte for
# byte (C-4: the word "suppression" stays).
# The C-3 non-matching corpus, <path>|<line>. Each would be refused by a needle
# that floated rather than anchoring on the comment opener, and each must be
# clean. The last three are RED's (C-3 amendment): the two string-literal cases
# C-3 names are excluded by each ERE's TAIL guard - `"` follows `noqa` - not by
# the opener anchor, so these are the lines on which only the anchor holds.
C3_ROWS="$(cat <<'ROWS'
src/main.ts|// never add an eslint-disable here
src/main.ts|const s = "# noqa";
src/main.ts|// see rules.md: "# pragma: no cover" is refused
src/main.ts|// Stryker restore all
src/lib.rs|fn allow(x: u32) -> u32 { x }
src/lib.rs|let expect = 3;
src/main.ts|// @ts-ignored-thing
src/app.py|    Lines ending in type: ignore are not honoured here.
src/app.py|url = "http://x/#noqa"
src/app.py|const s = "# noqa: S307";
src/app.py|url = "http://x/#noqa:frag"
src/lib.rs|msg = "#[allow(dead_code)]"
src/main.ts|const msg = "todo!()"
src/main.ts|const t = `unimplemented!()`
src/lib.rs|let s = 'todo!()';
src/lib.rs|let unimplemented = 0;
src/lib.rs|fn todo_later()
src/lib.rs|my_todo!(x)
src/main.ts|} catch (e) { log(e) }
src/main.ts|throw new Error("no such user")
src/app.py|raise NotImplementedErrorSubclass()
src/player.gd|assert(is_ready)
src/player.gd|assert(false_positives == 0)
src/main.ts|assert(falseCount === 0);
src/app.py|except KeyError: retry()
src/main.ts|throw new Error("could not open the file")
ROWS
)"
# HARNESS-082's return 1 (diff review round 1, findings 2-4) appended the last
# four rows above, from the amended C-2: `false` as the start of an identifier
# (stub-gd's tail guard), in both case conventions; a one-line except WITH a
# body (not the one-line empty-handler row); and a message that contains `not`
# but is not a stub (the widened stub-throw prefix must still need the word
# `implemented`).
# HARNESS-082 appended the last ten rows above: its C-2 corpus, one line per
# commit - a stub inside each of the three quote characters (the `O` class
# excludes them), `unimplemented` and `todo_` as identifiers, a macro whose name
# merely ends in `todo`, a handler with a body on one line (no opener: the line
# does not end in `{`), a real error message, the NotImplementedError tail guard,
# and an assert on a real condition. C-1's accepted false positive - a COMMENT
# quoting a stub - is deliberately absent: it is refused by design. The
# multi-line members of C-2 are their own describe below, since this table is
# one line per commit.
# _trim <s>   <s> without leading or trailing whitespace, as the refusal quotes it.
_trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }

# ONE branch, ONE run: per row a GREEN commit adding the line and then a GATES
# commit adding it again, each recorded with the whole refusal it must draw. One
# run rather than one per row because a check-boundaries.sh run costs about 3 s
# on this host and the rows differ only in data; every row is still asserted by
# its own whole line, and the exit status is pinned per case by AC-1. GATES is in
# every row because DV-1 narrows the phase test to GREEN and needs every row's
# GATES half to go red.
ac2_paths="$(awk -F'|' 'NF && !seen[$2]++ { printf "%s ", $2 }' <<< "$AC2_ROWS")"
_src_branch
ac2_want=()
while IFS='|' read -r rid path line; do
  [ -z "$rid" ] && continue
  for ph in GREEN GATES; do
    _src_story "$ph" "$ac2_paths"
    printf '%s\n' "$line" >> "$FIX/$path"
    commit_all "T-1 $ph adds [$rid] to $path"
    ac2_want+=("$rid|$ph|$path: $(_trim "$line")|$(want_3j "$(_short)" "$ph" "$path" "$(awk 'END { print NR }' "$FIX/$path")" "$rid" "$(_trim "$line")")")
  done
done <<< "$AC2_ROWS"
_src_story REVIEW "$ac2_paths"
commit_all "T-1 to review"
run_boundaries </dev/null
for w in "${ac2_want[@]}"; do
  rid="${w%%|*}"; w="${w#*|}"; ph="${w%%|*}"; w="${w#*|}"; what="${w%%|*}"
  whole_line "AC-2 [$rid] ($ph): the added line is refused by its whole line, naming $rid - $what" "${w#*|}"
done
assert_eq "AC-2: the table branch - rc|refusals (one per added line)|summary" \
  "1|${#ac2_want[@]}|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# ---------------------------------------------------------------------------
describe "AC-2 control: a line that only mentions a directive is clean (C-3)"

# Same run shape - one GREEN commit per corpus line to a source file - and the
# claims that make "clean" mean something: exit 0, no refusal from anywhere, and
# the rule's own summary over every commit it judged, so a rule that judged
# nothing cannot pass. Per row, the line is not quoted anywhere in the output.
c3_paths="$(awk -F'|' 'NF && !seen[$1]++ { printf "%s ", $1 }' <<< "$C3_ROWS")"
_src_branch
c3_n=0
while IFS='|' read -r path line; do
  [ -z "$path" ] && continue
  _src_story GREEN "$c3_paths"
  printf '%s\n' "$line" >> "$FIX/$path"
  commit_all "T-1 GREEN adds a C-3 line to $path"
  c3_n=$((c3_n+1))
done <<< "$C3_ROWS"
_src_story REVIEW "$c3_paths"
commit_all "T-1 to review"
run_boundaries </dev/null
while IFS='|' read -r path line; do
  [ -z "$path" ] && continue
  assert_eq "AC-2 control: '$line' in $path is not refused" "" \
    "$(grep -F -- "$(_trim "$line")" <<< "$out")"
done <<< "$C3_ROWS"
assert_eq "AC-2 control: the corpus branch - rc|refusals|summary($c3_n)" \
  "0||1" "$rc|$(grep '^FAIL' <<< "$out")|$(sup_count "$(want_3j_ok "$c3_n")")"

describe "AC-3: other phases, and docs, harness and test paths, are not judged"

# One branch: the AC-1 line added by a RED, a PLANNED, a SCAFFOLD, a REVIEW and
# a DONE commit in turn, then one clean GREEN commit. The summary over exactly
# ONE judged commit is the half that is red before 3j exists, and the half that
# catches a rule judging every commit: that one would print five refusals and
# count six. A-1 (finding 1) judges a commit by its FIRST PARENT's phase too,
# so this case is meaningful only because no commit here has a GREEN or GATES
# parent: REVIEW's parent is SCAFFOLD, DONE's is REVIEW, and the one commit
# whose parent IS GREEN - the final "to review" - changes only the story.
_src_branch
for ph in RED PLANNED SCAFFOLD REVIEW DONE; do
  _src_story "$ph" src/main.ts
  printf '%s\n' "$AC1_LINE" >> "$FIX/src/main.ts"
  commit_all "T-1 $ph adds the AC-1 line"
done
_src_story GREEN src/main.ts
printf 'export const clean = 1\n' >> "$FIX/src/clean.ts"
commit_all "T-1 GREEN, a clean source change"
_src_story REVIEW src/main.ts
commit_all "T-1 to review"
run_boundaries </dev/null
for ph in RED PLANNED SCAFFOLD REVIEW DONE; do
  assert_eq "AC-3: the AC-1 line added in a $ph commit is not refused" "" \
    "$(grep -F -- "($ph) added a suppression" <<< "$out")"
done
assert_eq "AC-3: across those phases - rc|refusals|summary(1)" \
  "0||1" "$rc|$(sup_fails)|$(sup_count "$(want_3j_ok 1)")"

# A GREEN commit adding the line to a path classify.sh calls docs, harness or
# test is out of scope by the classifier's answer. One branch: a GREEN commit
# per path, then one clean GREEN source commit, so the summary says the rule ran
# and judged exactly one - a GREEN commit touching only such paths is not a
# judged commit (C-1 b, and DV-2's "no 3j ok line" depends on it).
_src_branch
for path in docs/backlog/stories/T-1.md scripts/x.sh tests/a.test.ts; do
  _src_story GREEN src/clean.ts
  mkdir -p "$(dirname "$FIX/$path")"
  printf '%s\n' "$AC1_LINE" >> "$FIX/$path"
  commit_all "T-1 GREEN adds the AC-1 line to $path"
done
_src_story GREEN src/clean.ts
printf 'export const clean = 1\n' >> "$FIX/src/clean.ts"
commit_all "T-1 GREEN, a clean source change"
_src_story REVIEW src/clean.ts
commit_all "T-1 to review"
run_boundaries </dev/null
for path in docs/backlog/stories/T-1.md scripts/x.sh tests/a.test.ts; do
  assert_eq "AC-3: the AC-1 line added to $path ($(cd "$FIX" && bash scripts/classify.sh "$path" | cut -f1)) in GREEN is not refused" "" \
    "$(grep -F -- "'$path'" <<< "$out")"
done
assert_eq "AC-3: across those paths - rc|refusals|summary(1)" \
  "0||1" "$rc|$(sup_fails)|$(sup_count "$(want_3j_ok 1)")"

# ---------------------------------------------------------------------------
describe "AC-4: removed lines and context lines are never judged"

# Both files carry a directive ON MAIN, which this rule does not judge (Out of
# scope: suppressions already on the base branch).
git -C "$FIX" checkout -q main 2>/dev/null
printf 'x = 1\ny = eval(s)  # noqa: S307\nz = 3\n' > "$FIX/src/app.py"
printf '#[allow(dead_code)]\nfn a() {}\n'          > "$FIX/src/lib.rs"
commit_all "HARNESS-081 AC-4 baseline: a noqa and an allow on main"
_src_branch
_src_story GREEN "src/app.py src/lib.rs"
printf 'x = 1\nz = 3\n' > "$FIX/src/app.py"
commit_all "T-1 GREEN removes the noqa line"
_src_story GREEN "src/app.py src/lib.rs"
printf '#[allow(dead_code)]\nfn a() -> u32 { 1 }\n' > "$FIX/src/lib.rs"
commit_all "T-1 GREEN edits the line beside the allow"
_src_story REVIEW "src/app.py src/lib.rs"
commit_all "T-1 to review"
run_boundaries </dev/null
assert_eq "AC-4: a removed # noqa and an #[allow] left as context - rc|refusals" \
  "0|" "$rc|$(sup_fails)"
whole_line "AC-4: and the summary counts the two GREEN commits it judged" "$(want_3j_ok 2)"
# Put main back as the describes above found it.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" rm -q --cached src/app.py src/lib.rs >/dev/null 2>&1
rm -f "$FIX/src/app.py" "$FIX/src/lib.rs"
commit_all "HARNESS-081 AC-4 baseline removed"

# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
describe "AC-5: a suppression declared in ## Suppressions is accepted, and only a whole declaration"

# The entry is one line carrying the path, the rule id and `approved by`, read
# from the WORKING-TREE story after HTML comments are stripped (C-4). So the
# branch is built once - the AC-1 commit - and each case rewrites the story in
# the working tree only, uncommitted: an implementation reading the section
# from HEAD rather than from $sfile fails the first case.
source_story GREEN src/main.ts "$AC1_LINE" </dev/null
ac5_c="$sup_c"
# ac5 <body>   Rewrite the working-tree story at REVIEW with <body> (printf %b) and run.
# ac5_path is the inventory path, src/main.ts unless a case below moves it.
ac5_path=src/main.ts
ac5() { _src_story REVIEW "$ac5_path" "$(printf '%b' "$1")"; run_boundaries </dev/null; }
AC5_OK="ok    suppression [eslint-disable] in 'src/main.ts' is declared in ## Suppressions"

ac5 '## Suppressions\n\n- `src/main.ts` [eslint-disable] approved by ryan: the generated client types this as any; replacing the generator is its own story.'
assert_eq "AC-5: a declared suppression - rc|refusals" "0|" "$rc|$(sup_fails)"
whole_line "AC-5: and the rule says the path is declared" "$AC5_OK"

# Order free, case-insensitive, and the bare rule id as a word (C-4).
ac5 '## Suppressions\n\n- Approved By ryan: eslint-disable in src/main.ts, because the generated client types this as any.'
assert_eq "AC-5: the three in another order, other case, rule id bare - rc|refusals|declared" \
  "0||1" "$rc|$(sup_fails)|$(sup_count "$AC5_OK")"

# Return 2 (C-9 as amended, round 2 finding 2): the path in single quotes, the
# way the FAIL line itself prints it, so an author who copies it is declared.
ac5 "## Suppressions\n\n- 'src/main.ts' [eslint-disable] approved by ryan: copied from the refusal"
assert_eq "AC-5: a path in single quotes, as the refusal prints it - rc|refusals" "0|" "$rc|$(sup_fails)"
whole_line "AC-5: and the quoted path is declared" "$AC5_OK"

# The controls. Each leaves the refusal in place, by its whole line - so the
# message still says what an entry must carry - and the partial entries say
# which part is missing (C-4 amendment). The four A-1 rows (finding 4): a line
# names a path only as a whole token that is its first path-like token, and a
# bare rule id counts only where no id is bracketed (C-9); a line that does
# not name the path gets no suffix. <what>|<suffix after SUP_TAIL>|<body>
while IFS='|' read -r what suffix entry; do
  [ -z "$what" ] && continue
  ac5 "$entry"
  assert_eq "AC-5 control, $what: still refused, by the whole line - rc|refusals|line|declared" \
    "1|1|1|0" \
    "$rc|$(sup_nfail)|$(sup_count "$(want_3j "$ac5_c" GREEN src/main.ts 2 eslint-disable "$AC1_LINE" "$suffix")")|$(grep -cF -- 'is declared in ## Suppressions' <<< "$out")"
done <<'ROWS'
an entry inside an HTML comment||## Suppressions\n\n<!-- - `src/main.ts` [eslint-disable] approved by ryan: legacy -->
an entry naming the path but not the rule id| The ## Suppressions line naming 'src/main.ts' is missing the rule id [eslint-disable].|## Suppressions\n\n- `src/main.ts` [noqa] approved by ryan: legacy
an entry naming path and rule id without approved by| The ## Suppressions line naming 'src/main.ts' is missing 'approved by'.|## Suppressions\n\n- `src/main.ts` [eslint-disable]: legacy
an entry for a different path||## Suppressions\n\n- `src/other.ts` [eslint-disable] approved by ryan: legacy
a whole entry outside ## Suppressions||## Notes\n\n- `src/main.ts` [eslint-disable] approved by ryan: legacy
the path only after another path (A-1)||## Suppressions\n\n- src/other.ts [noqa] approved by ryan: same as src/main.ts
the path only after another path, right rule id (A-1)||## Suppressions\n\n- src/other.ts [eslint-disable] approved by ryan: same as src/main.ts
an entry for src/main.ts.bak (A-1)||## Suppressions\n\n- `src/main.ts.bak` [eslint-disable] approved by ryan: legacy
another id bracketed, the right one only bare (A-1)| The ## Suppressions line naming 'src/main.ts' is missing the rule id [eslint-disable].|## Suppressions\n\n- src/main.ts [noqa] approved by ryan: not eslint-disable
ROWS
# The working-tree edits are this describe's alone.
git -C "$FIX" checkout -q -- . 2>/dev/null

# Return 2 (C-9 as amended, round 2 finding 1): a Next.js route-group path.
# Its parentheses are part of the path, so a tokenizer that splits on them
# makes it undeclarable - backticked or bare. Its own branch: a GREEN commit
# adds the AC-1 line to it, then each case rewrites the working-tree story.
ac5_path='app/(auth)/page.tsx'
source_story GREEN "$ac5_path" "$AC1_LINE" </dev/null
AC5_RG="ok    suppression [eslint-disable] in 'app/(auth)/page.tsx' is declared in ## Suppressions"
ac5 '## Suppressions\n\n- `app/(auth)/page.tsx` [eslint-disable] approved by ryan: route group'
assert_eq "AC-5: a route-group path, backticked - rc|refusals" "0|" "$rc|$(sup_fails)"
whole_line "AC-5: and the backticked route-group path is declared" "$AC5_RG"
ac5 '## Suppressions\n\n- app/(auth)/page.tsx [eslint-disable] approved by ryan: route group'
assert_eq "AC-5: a route-group path, bare - rc|refusals" "0|" "$rc|$(sup_fails)"
whole_line "AC-5: and the bare route-group path is declared" "$AC5_RG"
ac5_path=src/main.ts
git -C "$FIX" checkout -q -- . 2>/dev/null

# ---------------------------------------------------------------------------
describe "AC-6: a commit the rule could not judge is said out loud; no judged commit, nothing said"

# The first commit on the branch holds the AC-1 line and no story file, so
# `git show <c>:docs/backlog/stories/T-1.md` fails there: no phase, so no
# verdict. 3i skips such a commit with `continue`; this rule says so (C-1 a),
# and does not count it as clean.
_src_branch
printf '%s\n' "$AC1_LINE" >> "$FIX/src/main.ts"
commit_all "T-1 work before the story file existed"
nostory_c="$(_short)"
_src_story REVIEW src/main.ts
commit_all "T-1 story, at REVIEW"
run_boundaries </dev/null
whole_line "AC-6: the commit with no readable story file is named as not judged" \
  "  commit $nostory_c: story file not readable at this commit; GREEN/GATES additions not judged"
assert_eq "AC-6: and it is neither refused nor counted - rc|refusals|summary" \
  "0||0" "$rc|$(sup_fails)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# A branch with no GREEN or GATES commit at all: the rule has looked at nothing
# and says nothing - no `ok` over zero commits, which is the vacuous pass. Every
# commit's story file is readable, so there is no note either. PASSES ON
# ARRIVAL: before 3j exists nothing prints these words; see the handoff for
# what earns it.
source_story RED src/main.ts "$AC1_LINE" </dev/null
run_boundaries </dev/null
assert_eq "AC-6: a branch with only RED and REVIEW commits - rc|anything from this rule" \
  "0|" "$rc|$(grep -F -e 'GREEN/GATES' -e 'added a suppression' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-082 AC-1: a stub added in GREEN or GATES is refused as stub-throw, by path, line, commit and phase"

# HARNESS-082 (issue #132, second cut) appends four stub rows to 3j's table and
# one two-line matcher, `empty-handler`. Everything else - the walk, the phases,
# the classifier, the refusal text, ## Suppressions - is HARNESS-081's and is
# pinned above. The same spike fixture, the same whole-line refusal (C-4: the
# word "suppression" stays). One branch: a GREEN commit appends the line to
# src/main.ts (line 2 - main's baseline is one line) and a GATES commit appends
# it again (line 3).
STUB_LINE='throw new Error("not implemented")'
source_story GREEN src/main.ts "$STUB_LINE" GATES </dev/null
run_boundaries </dev/null
whole_line "HARNESS-082 AC-1 (GREEN): the refusal names stub-throw, src/main.ts, line 2, the commit and GREEN" \
  "$(want_3j "$sup_c" GREEN src/main.ts 2 stub-throw "$STUB_LINE")"
whole_line "HARNESS-082 AC-1 (GATES): the refusal names stub-throw, src/main.ts, line 3, the commit and GATES" \
  "$(want_3j "$sup_c2" GATES src/main.ts 3 stub-throw "$STUB_LINE")"
assert_eq "HARNESS-082 AC-1: rc|refusals|summary - refused twice, exit 1, and nothing calls it clean" \
  "1|2|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-082 AC-3: an empty handler added as two consecutive lines is refused as empty-handler, naming the opener"

# The matcher is C-3's: the previous ADDED line is an opener, the current added
# line is its closer, both in one hunk. The refusal names the OPENER's line
# number and quotes the opener's trimmed text.
#
# Files the describes below need on main, beside src/main.ts's one-line
# baseline: an opener left as context for a closer to be added under it (the
# AC-3 control), three unchanged lines for a two-hunk commit, an abstract method
# whose decorator and def predate the branch (C-3's "added lines only"), and a
# file holding the stubs AC-5 removes. Removed again at the end of this section.
git -C "$FIX" checkout -q main 2>/dev/null
printf 'try {\n  f()\n} catch (e) {\n'                                       > "$FIX/src/handler.ts"
printf 'try:\n    f()\nexcept Exception:\n'                                   > "$FIX/src/handler.py"
printf 'const a = 1\nconst b = 2\nconst c = 3\n'                              > "$FIX/src/twohunk.ts"
printf 'class Shape(ABC):\n    @abstractmethod\n    def area(self):\n'        > "$FIX/src/iface.py"
printf 'fn a() -> u32 {\n    todo!()\n}\nfn b() -> u32 {\n    unimplemented!()\n}\n' > "$FIX/src/stubs.rs"
commit_all "HARNESS-082 baseline: a context opener, a two-hunk file, a pre-existing abstract method, two stubs"

# _nlines <path>   How many lines <path> holds in the fixture's working tree; 0
# when it does not exist yet.
_nlines() { if [ -f "$FIX/$1" ]; then awk 'END { print NR }' "$FIX/$1"; else printf 0; fi; }

# <PHASE>|<path>|<opener>|<closer>, one commit per row, the two lines appended
# consecutively. Every opener and closer spelling C-3 pins: `} catch (e) {`, a
# bare `catch {`, a typed binding, Java's `catch (Exception e) {`, indentation;
# a closer that is a lone `}`, an indented `}` and `} finally {`; `except`
# bare, with a class, with `as`, and a closer of `pass`, `...` and
# `pass  # why`. GATES is in two rows, one per opener kind.
EH_ROWS="$(cat <<'ROWS'
GREEN|src/main.ts|} catch (e) {|}
GREEN|src/app.py|except Exception:|    pass
GATES|src/main.ts|  } catch (e) {|  }
GATES|src/app.py|except Exception:|    pass
GREEN|src/main.ts|catch (e) {|} finally {
GREEN|src/main.ts|catch {|}
GREEN|src/main.ts|} catch (e: unknown) {|}
GREEN|src/main.ts|    catch (Exception e) {|    }
GREEN|src/app.py|except:|    ...
GREEN|src/app.py|    except Foo as e:|        pass  # swallowed on purpose
ROWS
)"
eh_paths="src/main.ts src/app.py src/iface.py src/base.py"
_src_branch
eh_want=()
while IFS='|' read -r ph path opener closer; do
  [ -z "$ph" ] && continue
  _src_story "$ph" "$eh_paths"
  eh_ln=$(( $(_nlines "$path") + 1 ))
  printf '%s\n%s\n' "$opener" "$closer" >> "$FIX/$path"
  commit_all "T-1 $ph adds an empty handler to $path"
  eh_want+=("$ph, '$(_trim "$opener")' then '$(_trim "$closer")' in $path|$(want_3j "$(_short)" "$ph" "$path" "$eh_ln" empty-handler "$(_trim "$opener")")")
done <<< "$EH_ROWS"

# HARNESS-082's return 1 (diff review round 1, finding 1; C-3's amended
# Precedence bullet). An opener whose line ALSO hits a table row is still armed:
# only the closer test is skipped on a hit. So one commit adding the opener and
# its closer draws TWO refusals, both at the opener's line - the row's and
# `empty-handler` - and declaring the row's id does not declare the handler.
# Two entries per commit, so the branch count below counts both. Colon: `noqa`
# on a bare except. Brace: `coverage-ignore` inside a `} ... catch (e) {` line
# that still ENDS in `{` - C-3's brace opener must end in `{`, so a directive
# trailing the brace (`{ // eslint-disable-line`) is not an opener and is not
# this case.
while IFS='|' read -r ph path rid opener closer; do
  [ -z "$ph" ] && continue
  _src_story "$ph" "$eh_paths"
  eh_ln=$(( $(_nlines "$path") + 1 ))
  printf '%s\n%s\n' "$opener" "$closer" >> "$FIX/$path"
  commit_all "T-1 $ph adds an empty handler whose opener carries [$rid] to $path"
  eh_want+=("$ph, '$(_trim "$opener")' then '$(_trim "$closer")' in $path, the row's own refusal [$rid] at the opener|$(want_3j "$(_short)" "$ph" "$path" "$eh_ln" "$rid" "$(_trim "$opener")")")
  eh_want+=("$ph, '$(_trim "$opener")' then '$(_trim "$closer")' in $path, AND empty-handler at the opener although it hit [$rid]|$(want_3j "$(_short)" "$ph" "$path" "$eh_ln" empty-handler "$(_trim "$opener")")")
done <<'ROWS'
GREEN|src/app.py|noqa|except:  # noqa: E722|    pass
GREEN|src/main.ts|coverage-ignore|} /* istanbul ignore next */ catch (e) {|}
ROWS

# C-3's "added lines only", the positive half: a raise added under a decorator
# and def that are already on main is not the abstract-method idiom as far as
# the diff can see, and is refused as stub-raise.
_src_story GREEN "$eh_paths"
eh_ln=$(( $(_nlines src/iface.py) + 1 ))
printf '        raise NotImplementedError\n' >> "$FIX/src/iface.py"
commit_all "T-1 GREEN adds a raise under a decorator that is context"
eh_want+=("stub-raise under a decorator and def that are context|$(want_3j "$(_short)" GREEN src/iface.py "$eh_ln" stub-raise 'raise NotImplementedError')")
# The exclusion needs the DECORATOR, not only the def: a raise under an added
# def with no decorator, and under an added `@staticmethod`, are both refused.
_src_story GREEN "$eh_paths"
printf 'class Base:\n    def f(self):\n        raise NotImplementedError\n' >> "$FIX/src/base.py"
commit_all "T-1 GREEN adds a raise under an undecorated def"
eh_want+=("stub-raise under an added def with no decorator|$(want_3j "$(_short)" GREEN src/base.py 3 stub-raise 'raise NotImplementedError')")
_src_story GREEN "$eh_paths"
printf '    @staticmethod\n    def g():\n        raise NotImplementedError\n' >> "$FIX/src/base.py"
commit_all "T-1 GREEN adds a raise under an added @staticmethod"
eh_want+=("stub-raise under an added @staticmethod and def|$(want_3j "$(_short)" GREEN src/base.py 6 stub-raise 'raise NotImplementedError')")
_src_story REVIEW "$eh_paths"
commit_all "T-1 to review"
run_boundaries </dev/null
for w in "${eh_want[@]}"; do
  whole_line "HARNESS-082 AC-3: ${w%%|*} - refused by its whole line" "${w#*|}"
done
assert_eq "HARNESS-082 AC-3: the handler branch - rc|refusals (one per handler or raise)|summary" \
  "1|${#eh_want[@]}|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-082's return 2: a directive on a closer or on a one-line handler does not approve the empty handler, and a two-catch line is refused once"

# HARNESS-082's return 2 (diff review round 2, finding 1 and nice-to-have 2;
# C-3's Precedence bullet, amended clauses (a), (b), (c)). Return 1 closed the
# hole on the OPENER line; these are the other two lines of a handler. A branch
# of its own, so every count above is unchanged and the one below is exact.
#   (a) a directive on the CLOSER: the row's refusal stays at the closer's line,
#       quoting the closer, and empty-handler is printed at the OPENER's line,
#       quoting the opener - two refusals per commit;
#   (b) a directive on a ONE-LINE handler: the winning row's refusal and then
#       empty-handler, both at that line, both quoting it - two per commit, and
#       the directive's first ("after the winning row's");
#   (c) `} catch (A e) {} catch (B e) {` over `}`: the line reports
#       empty-handler through the one-line row AND is armed as an opener; it is
#       refused as empty-handler exactly ONCE. One commit, one refusal.
_src_branch
r2_want=()
# (a) <path>|<rule id>|<opener>|<closer>, one GREEN commit each.
while IFS='|' read -r path rid opener closer; do
  [ -z "$path" ] && continue
  _src_story GREEN "$eh_paths"
  r2_op=$(( $(_nlines "$path") + 1 ))
  printf '%s\n%s\n' "$opener" "$closer" >> "$FIX/$path"
  commit_all "T-1 GREEN adds an empty handler whose closer carries [$rid] to $path"
  r2_want+=("(a) '$(_trim "$opener")' then '$(_trim "$closer")' in $path, the row's own refusal [$rid] at the closer|$(want_3j "$(_short)" GREEN "$path" "$((r2_op + 1))" "$rid" "$(_trim "$closer")")")
  r2_want+=("(a) '$(_trim "$opener")' then '$(_trim "$closer")' in $path, AND empty-handler at the opener although the closer hit [$rid]|$(want_3j "$(_short)" GREEN "$path" "$r2_op" empty-handler "$(_trim "$opener")")")
done <<'ROWS'
src/main.ts|eslint-disable|catch (err) {|} // eslint-disable-line
src/app.py|noqa|except ValueError:|    pass  # noqa: SIM105
ROWS
# (b) <path>|<rule id>|<one-line handler>, one GREEN commit each. The ordering
# pair is kept to assert "after the winning row's".
r2_order=()
while IFS='|' read -r path rid line; do
  [ -z "$path" ] && continue
  _src_story GREEN "$eh_paths"
  r2_ln=$(( $(_nlines "$path") + 1 ))
  printf '%s\n' "$line" >> "$FIX/$path"
  commit_all "T-1 GREEN adds a one-line empty handler carrying [$rid] to $path"
  r2_dir="$(want_3j "$(_short)" GREEN "$path" "$r2_ln" "$rid" "$(_trim "$line")")"
  r2_eh="$(want_3j "$(_short)" GREEN "$path" "$r2_ln" empty-handler "$(_trim "$line")")"
  r2_want+=("(b) '$(_trim "$line")' in $path, the row's own refusal [$rid]|$r2_dir")
  r2_want+=("(b) '$(_trim "$line")' in $path, AND empty-handler at the same line although it hit [$rid]|$r2_eh")
  r2_order+=("'$(_trim "$line")' in $path: [$rid]|$r2_dir|$r2_eh")
done <<'ROWS'
src/main.ts|eslint-disable|} catch {} // eslint-disable-line no-empty
src/app.py|noqa|except OSError: ...  # noqa: S112
ROWS
# (c) the two-catch line over its closer.
_src_story GREEN "$eh_paths"
r2_ln=$(( $(_nlines src/main.ts) + 1 ))
printf '%s\n%s\n' '} catch (IOException e) {} catch (Exception e) {' '}' >> "$FIX/src/main.ts"
commit_all "T-1 GREEN adds a two-catch line whose second catch is opened and closed"
r2_c="$(want_3j "$(_short)" GREEN src/main.ts "$r2_ln" empty-handler '} catch (IOException e) {} catch (Exception e) {')"
_src_story REVIEW "$eh_paths"
commit_all "T-1 to review"
run_boundaries </dev/null
for w in "${r2_want[@]}"; do
  whole_line "HARNESS-082's return 2: ${w%%|*} - refused by its whole line" "${w#*|}"
done
# _r2_at <line>   The number of the first line of $out that equals <line>
# exactly; empty when none. ENVIRON, not -v, so no escape is interpreted.
_r2_at() { R2W="$1" awk '$0 == ENVIRON["R2W"] { print NR; exit }' <<< "$out"; }
for w in "${r2_order[@]}"; do
  what="${w%%|*}"; w="${w#*|}"; r2_d="$(_r2_at "${w%%|*}")"; r2_e="$(_r2_at "${w#*|}")"
  if [ -n "$r2_d" ] && [ -n "$r2_e" ] && [ "$r2_d" -lt "$r2_e" ]; then r2_got=before
  else r2_got="directive at line ${r2_d:-<none>}, empty-handler at line ${r2_e:-<none>}"; fi
  assert_eq "HARNESS-082's return 2 (b): $what - the row's refusal is printed, then empty-handler after it" \
    before "$r2_got"
done
assert_eq "HARNESS-082's return 2 (c): '} catch (IOException e) {} catch (Exception e) {' then '}' is refused as empty-handler exactly once, by its whole line" \
  1 "$(sup_count "$r2_c")"
assert_eq "HARNESS-082's return 2: the branch - rc|refusals (two per (a) and (b) commit, one for (c))|summary" \
  "1|$(( ${#r2_want[@]} + 1 ))|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-082's return 3: a directive on a stub line does not approve the stub - every rule a line matches is reported"

# HARNESS-082's return 3 (diff review round 3, finding 1; C-3's Precedence
# bullet, "Every rule a line matches is reported", and C-4 as amended). The
# directive rows come first in the table, so "first row wins" let a directive on
# a stub line hide the stub, and declaring the directive passed the stub. Now
# one refusal per distinct rule id the line matches, in table order. A branch of
# its own, so every count above is unchanged and the one below is exact.
# <path>|<directive id>|<stub id>|<line>: each line matches exactly those two
# rows of today's table and no third (checked by testing every row of
# suppression_needles against each line, gawk and the default awk). One GREEN
# commit per line; two whole-line refusals at that line, the directive's first.
r3_paths="src/app.py src/lib.rs src/main.ts src/player.gd"
_src_branch
r3_want=()
r3_order=()
while IFS='|' read -r path did sid line; do
  [ -z "$path" ] && continue
  _src_story GREEN "$r3_paths"
  r3_ln=$(( $(_nlines "$path") + 1 ))
  printf '%s\n' "$line" >> "$FIX/$path"
  commit_all "T-1 GREEN adds a [$sid] stub carrying [$did] to $path"
  r3_dir="$(want_3j "$(_short)" GREEN "$path" "$r3_ln" "$did" "$(_trim "$line")")"
  r3_stub="$(want_3j "$(_short)" GREEN "$path" "$r3_ln" "$sid" "$(_trim "$line")")"
  r3_want+=("'$(_trim "$line")' in $path, the directive's refusal [$did]|$r3_dir")
  r3_want+=("'$(_trim "$line")' in $path, AND the stub's refusal [$sid] at the same line although it hit [$did]|$r3_stub")
  r3_order+=("'$(_trim "$line")' in $path: [$did] then [$sid]|$r3_dir|$r3_stub")
done <<'ROWS'
src/app.py|no-cover|stub-raise|raise NotImplementedError  # pragma: no cover
src/lib.rs|eslint-disable|stub-todo|let x = todo!(); // eslint-disable-line
src/main.ts|coverage-ignore|stub-throw|throw new Error("not implemented") // istanbul ignore next
src/player.gd|noqa|stub-gd|push_error("not implemented") # noqa
ROWS
# The @abstractmethod exclusion drops ONLY stub-raise: an abstract method whose
# raise carries `# pragma: no cover`, all three lines added in one commit, is
# refused exactly once, for no-cover, at the raise's line.
_src_story GREEN "$r3_paths"
r3_ln=$(( $(_nlines src/app.py) + 3 ))
printf '    @abstractmethod\n    def f(self):\n        raise NotImplementedError  # pragma: no cover\n' >> "$FIX/src/app.py"
commit_all "T-1 GREEN adds an abstract method whose raise carries [no-cover]"
r3_ac="$(_short)"
r3_abs_nc="$(want_3j "$r3_ac" GREEN src/app.py "$r3_ln" no-cover 'raise NotImplementedError  # pragma: no cover')"
r3_abs_sr="$(want_3j "$r3_ac" GREEN src/app.py "$r3_ln" stub-raise 'raise NotImplementedError  # pragma: no cover')"
_src_story REVIEW "$r3_paths"
commit_all "T-1 to review"
run_boundaries </dev/null
for w in "${r3_want[@]}"; do
  whole_line "HARNESS-082's return 3: ${w%%|*} - refused by its whole line" "${w#*|}"
done
for w in "${r3_order[@]}"; do
  what="${w%%|*}"; w="${w#*|}"; r3_d="$(_r2_at "${w%%|*}")"; r3_s="$(_r2_at "${w#*|}")"
  if [ -n "$r3_d" ] && [ -n "$r3_s" ] && [ "$r3_d" -lt "$r3_s" ]; then r3_got=before
  else r3_got="directive at line ${r3_d:-<none>}, stub at line ${r3_s:-<none>}"; fi
  assert_eq "HARNESS-082's return 3: $what - the directive's refusal is printed, then the stub's after it (table order)" \
    before "$r3_got"
done
assert_eq "HARNESS-082's return 3: an @abstractmethod raise carrying '# pragma: no cover' is not refused as stub-raise (whole lines)" \
  0 "$(sup_count "$r3_abs_sr")"
assert_eq "HARNESS-082's return 3: an @abstractmethod raise carrying '# pragma: no cover' is refused as no-cover exactly once, at the raise's line (whole lines)" \
  1 "$(sup_count "$r3_abs_nc")"
assert_eq "HARNESS-082's return 3: the abstract-method commit draws exactly one refusal in all" \
  1 "$(grep -cF -- "commit $r3_ac (GREEN) added a suppression to" <<< "$out")"
assert_eq "HARNESS-082's return 3: the branch - rc|refusals (two per directive-on-stub commit, one for the abstract method)|summary" \
  "1|$(( ${#r3_want[@]} + 1 ))|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# AC-4's shape for the new behaviour: the no-cover + stub-raise line with ONLY
# [no-cover] declared. The declaration discharges no-cover and nothing else, so
# the stub is still refused - one refusal, exit 1. A here-string, not a pipe:
# source_story sets $sup_c and $sup_n in THIS shell.
R3_AC4_LINE='raise NotImplementedError  # pragma: no cover'
source_story GREEN src/app.py "$R3_AC4_LINE" \
  <<< $'## Suppressions\n\n- `src/app.py` [no-cover] approved by ryan: coverage tool cannot reach it'
run_boundaries </dev/null
whole_line "HARNESS-082's return 3 AC-4: the declared [no-cover] is accepted" \
  "ok    suppression [no-cover] in 'src/app.py' is declared in ## Suppressions"
whole_line "HARNESS-082's return 3 AC-4: declaring [no-cover] does not declare the stub - refused as stub-raise by its whole line" \
  "$(want_3j "$sup_c" GREEN src/app.py "$sup_n" stub-raise "$R3_AC4_LINE" " The ## Suppressions line naming 'src/app.py' is missing the rule id [stub-raise].")"
assert_eq "HARNESS-082's return 3 AC-4: only [no-cover] declared - rc|refusals" \
  "1|1" "$rc|$(sup_nfail)"

# ---------------------------------------------------------------------------
describe "HARNESS-082 AC-2/AC-3 controls: a handler that pre-existed, has a body or spans hunks, and an abstract method, are clean"

# One branch of GREEN commits, each one C-2 or C-3 says is NOT refused, and the
# claims that make "clean" mean something: exit 0, no FAIL from anywhere, and
# the rule's summary over every commit it judged - a rule that judged nothing
# cannot pass. <what>|<path>|<lines appended in one commit, \n-separated>:
#   - a closer added under an opener that is CONTEXT (AC-3's control), brace
#     and colon;
#   - `except ValueError:` then a statement then `pass` (C-2: the `pass` is the
#     third added line, not the second);
#   - `@abstractmethod` / `def` / `raise NotImplementedError`, all three added
#     (C-3's exclusion), and its `@abc.abstractmethod` / `async def` spelling.
EHC_ROWS="$(cat <<'ROWS'
a brace closer added under a context opener|src/handler.ts|}
a colon closer added under a context opener|src/handler.py|    pass
an except whose next added line is a statement|src/app.py|except ValueError:\n    retries += 1\n    pass
an abstract method, all three lines added|src/shapes.py|class Shape(ABC):\n    @abstractmethod\n    def area(self):\n        raise NotImplementedError
an abc.abstractmethod on an async def, all three lines added|src/shapes.py|    @abc.abstractmethod\n    async def load(self):\n        raise NotImplementedError("subclass")
ROWS
)"
ehc_paths="src/handler.ts src/handler.py src/app.py src/shapes.py src/twohunk.ts"
_src_branch
ehc_n=0
while IFS='|' read -r what path lines; do
  [ -z "$what" ] && continue
  _src_story GREEN "$ehc_paths"
  printf '%b\n' "$lines" >> "$FIX/$path"
  commit_all "T-1 GREEN: $what"
  ehc_n=$((ehc_n+1))
done <<< "$EHC_ROWS"
# Two hunks in ONE commit: the opener added above three unchanged lines, the
# closer below them. Only a hunk header clears the window (C-3), and here one
# sits between the two added lines.
_src_story GREEN "$ehc_paths"
printf '} catch (e) {\nconst a = 1\nconst b = 2\nconst c = 3\n}\n' > "$FIX/src/twohunk.ts"
commit_all "T-1 GREEN: an opener and a closer in two hunks"
ehc_n=$((ehc_n+1))
_src_story REVIEW "$ehc_paths"
commit_all "T-1 to review"
run_boundaries </dev/null
while IFS='|' read -r what path lines; do
  [ -z "$what" ] && continue
  assert_eq "HARNESS-082 control: $what ($path) is not refused" "" \
    "$(grep -F -- "'$path' line" <<< "$out")"
done <<< "$EHC_ROWS"
assert_eq "HARNESS-082 control: an opener and a closer in two hunks of one commit are not refused" "" \
  "$(grep -F -- "'src/twohunk.ts' line" <<< "$out")"
assert_eq "HARNESS-082 controls: the branch - rc|FAIL lines|summary($ehc_n)" \
  "0||1" "$rc|$(grep '^FAIL' <<< "$out")|$(sup_count "$(want_3j_ok "$ehc_n")")"

# ---------------------------------------------------------------------------
describe "HARNESS-082 AC-4: a stub declared in ## Suppressions is accepted by HARNESS-081's hatch"

# Only that a new row discharges through the existing mechanism; the hatch's
# parsing is HARNESS-081's AC-5 and is not re-tested here. A here-string, not a
# pipe: source_story sets $sup_c in THIS shell.
source_story GREEN src/main.ts "$STUB_LINE" \
  <<< $'## Suppressions\n\n- `src/main.ts` [stub-throw] approved by ryan: feature-flagged, the test asserts it throws'
run_boundaries </dev/null
assert_eq "HARNESS-082 AC-4: the declared stub-throw - rc|refusals" "0|" "$rc|$(sup_fails)"
whole_line "HARNESS-082 AC-4: and the rule says the stub is declared" \
  "ok    suppression [stub-throw] in 'src/main.ts' is declared in ## Suppressions"

# ---------------------------------------------------------------------------
describe "HARNESS-082 AC-5: a stub removed is never judged, and the commit is still counted"

# src/stubs.rs holds a todo!() and an unimplemented!() on main. One GREEN
# commit deletes the todo!() line outright; a second replaces the
# unimplemented!() with a value. Both are judged commits; neither adds a stub.
_src_branch
_src_story GREEN src/stubs.rs
printf 'fn a() -> u32 {\n}\nfn b() -> u32 {\n    unimplemented!()\n}\n' > "$FIX/src/stubs.rs"
commit_all "T-1 GREEN removes the todo!() line"
_src_story GREEN src/stubs.rs
printf 'fn a() -> u32 {\n}\nfn b() -> u32 {\n    2\n}\n' > "$FIX/src/stubs.rs"
commit_all "T-1 GREEN replaces the unimplemented!() with a value"
_src_story REVIEW src/stubs.rs
commit_all "T-1 to review"
run_boundaries </dev/null
assert_eq "HARNESS-082 AC-5: a removed todo!() and a replaced unimplemented!() - rc|refusals" \
  "0|" "$rc|$(sup_fails)"
whole_line "HARNESS-082 AC-5: and the summary counts both GREEN commits as judged" "$(want_3j_ok 2)"

# Put main back as the describes above found it.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" rm -q --cached src/handler.ts src/handler.py src/twohunk.ts src/iface.py src/stubs.rs >/dev/null 2>&1
rm -f "$FIX/src/handler.ts" "$FIX/src/handler.py" "$FIX/src/twohunk.ts" "$FIX/src/iface.py" "$FIX/src/stubs.rs"
commit_all "HARNESS-082 baseline removed"

# ---------------------------------------------------------------------------
describe "HARNESS-124: block 3j reads its diff under forced git colour - the forcing, and the premise"

# The weekly step `Harness self-test, with colour forced` sets
# GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.ui GIT_CONFIG_VALUE_0=always, and
# under it every HARNESS-081 and HARNESS-082 case above failed on every
# scheduled run since 3j merged: `git show` colours a patch written to a file
# as to a terminal, so no line begins with `diff --git `, `@@ ` or `+`, the
# awk in suppression_hits sees no added line, and the rule passes with nothing
# judged (HARNESS-124 ## Context). The pull request path never forces colour,
# so nothing above could see it. The cases below force it themselves (C-3).
#
# run_boundaries_coloured   run_boundaries, with the three variables set for
# this ONE check-boundaries.sh invocation and nothing else: a prefix
# assignment, so the fixture's own git calls never see them and the next case
# does not inherit them. Under the weekly step they are already in the
# environment and this sets them again, to the same values - so every case
# below passes identically on both paths, and expects LITERAL text: a second,
# "uncoloured" run in the same process would be coloured there too, so it is
# no baseline (C-3).
run_boundaries_coloured() { # sets $out and $rc
  out="$( cd "$FIX" && GITHUB_HEAD_REF= PR_HEAD_SHA= GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.ui GIT_CONFIG_VALUE_0=always bash scripts/check-boundaries.sh main 2>&1 )"
  rc=$?
}

# The AC-1 fixture: HARNESS-081's, unchanged - a spike whose GREEN commit
# appends the AC-1 line to the one-line src/main.ts, so it is line 2.
source_story GREEN src/main.ts "$AC1_LINE" </dev/null

# The premise, two halves, each the other's control. PASSES ON ARRIVAL: it is a
# claim about git, not about 3j, and it is what makes the cases below exercise
# the coloured path rather than assume it. Under the three variables the AC-1
# commit's diff, read the way block 3j reads it today, has NO line beginning
# with `+`; with `--no-color` added under the same variables it has the added
# line again, byte for byte (C-2, first bullet). If git ever stops colouring a
# patch written to a file, the first half goes red and says the cases below
# have stopped testing anything.
h124_dp="$(cd "$FIX" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.ui GIT_CONFIG_VALUE_0=always git show --format= --unified=0 "$sup_c" -- src/main.ts 2>&1)"
assert_eq "HARNESS-124 premise: under forced colour the AC-1 commit's --unified=0 diff of src/main.ts has no line beginning with '+'" \
  0 "$(grep -c '^+' <<< "$h124_dp")"
h124_dp="$(cd "$FIX" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.ui GIT_CONFIG_VALUE_0=always git show --no-color --format= --unified=0 "$sup_c" -- src/main.ts 2>&1)"
assert_eq "HARNESS-124 premise: under forced colour the same diff with --no-color carries the added line as '+<line>', once" \
  1 "$(grep -cxF -- "+$AC1_LINE" <<< "$h124_dp")"

# ---------------------------------------------------------------------------
describe "HARNESS-124 AC-1: under forced git colour, a suppression added in GREEN is still refused, by path, line, commit and phase"

# The four claims HARNESS-081 AC-1 makes of this branch uncoloured, with the
# same literal refusal. Today: no refusal, exit 0, and the summary line printed
# over a commit that added a directive.
run_boundaries_coloured </dev/null
whole_line "HARNESS-124 AC-1: under forced colour the refusal names eslint-disable, src/main.ts, line 2, the commit and GREEN, by its whole line" \
  "$(want_3j "$sup_c" GREEN src/main.ts 2 eslint-disable "$AC1_LINE")"
assert_eq "HARNESS-124 AC-1: under forced colour it is the only refusal this rule prints (refusals)" 1 "$(sup_nfail)"
assert_eq "HARNESS-124 AC-1: under forced colour the run exits 1, where the same branch without the line exits 0" 1 "$rc"
assert_eq "HARNESS-124 AC-1: under forced colour no summary line claims the commit was clean beside the refusal" 0 \
  "$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-124 AC-2: under forced git colour, the shapes that depend on the diff's structure are judged as uncoloured"

# (a) HARNESS-081's A-1 (b) fixture: three lines appended in one GREEN commit,
# the needle third, so it is line 4 - the line counter reads the hunk header
# and every `+` line.
source_story GREEN src/main.ts $'export const a = 1\nexport const b = 2\n// @ts-ignore' </dev/null
run_boundaries_coloured </dev/null
whole_line "HARNESS-124 AC-2 (a): under forced colour the third of three lines added in one hunk is refused by ITS line number, 4" \
  "$(want_3j "$sup_c" GREEN src/main.ts 4 ts-ignore '// @ts-ignore')"
assert_eq "HARNESS-124 AC-2 (a): under forced colour - rc|refusals|summary (refused once, exit 1, nothing calls it clean)" \
  "1|1|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# (b) HARNESS-082 AC-3's first row: `} catch (e) {` then `}` appended to the
# one-line src/main.ts in one GREEN commit - the previous-added-line window.
# Refused once, as empty-handler, at the opener's line, 2.
_src_branch
_src_story GREEN src/main.ts
printf '%s\n%s\n' '} catch (e) {' '}' >> "$FIX/src/main.ts"
commit_all "T-1 GREEN adds an empty handler to src/main.ts"
h124_eh="$(_short)"
_src_story REVIEW src/main.ts
commit_all "T-1 to review"
run_boundaries_coloured </dev/null
whole_line "HARNESS-124 AC-2 (b): under forced colour '} catch (e) {' then '}' is refused as empty-handler at the opener's line, 2, by its whole line" \
  "$(want_3j "$h124_eh" GREEN src/main.ts 2 empty-handler '} catch (e) {')"
assert_eq "HARNESS-124 AC-2 (b): under forced colour - rc|refusals|summary (refused once, exit 1, nothing calls it clean)" \
  "1|1|0" "$rc|$(sup_nfail)|$(grep -cF -- 'GREEN/GATES added no suppression' <<< "$out")"

# (c) HARNESS-082's control row: an abstract method, all three lines added in
# one GREEN commit, is not refused as stub-raise - the two-previous-added-lines
# window. The claims the uncoloured control makes: nothing refused on the path,
# exit 0, no FAIL from anywhere, and the summary over the one judged commit.
# PASSES ON ARRIVAL, by construction: today under colour 3j judges nothing, so
# it refuses nothing here either. It is a control against the FIX - a reading
# of a coloured diff that recovers the `+` lines but loses the window - and is
# earned by the probe recorded in the story's handoff.
_src_branch
_src_story GREEN src/shapes.py
printf 'class Shape(ABC):\n    @abstractmethod\n    def area(self):\n        raise NotImplementedError\n' >> "$FIX/src/shapes.py"
commit_all "T-1 GREEN: an abstract method, all three lines added"
_src_story REVIEW src/shapes.py
commit_all "T-1 to review"
run_boundaries_coloured </dev/null
assert_eq "HARNESS-124 AC-2 (c): under forced colour an abstract method, all three lines added (src/shapes.py), is not refused" "" \
  "$(grep -F -- "'src/shapes.py' line" <<< "$out")"
assert_eq "HARNESS-124 AC-2 (c): under forced colour - rc|FAIL lines|summary(1)" \
  "0||1" "$rc|$(grep '^FAIL' <<< "$out")|$(sup_count "$(want_3j_ok 1)")"

# ---------------------------------------------------------------------------
describe "HARNESS-124 AC-3: under forced git colour the rule does not refuse everything - a declared suppression and a clean commit"

# The AC-1 fixture with HARNESS-081 AC-5's first declaration on the REVIEW
# story. No refusal and exit 0 - which a rule that judges nothing also gives,
# so the `is declared` line is pinned too: it is printed only for a hit the
# rule found and then discharged. A here-string, not a pipe: source_story sets
# $sup_c in THIS shell.
source_story GREEN src/main.ts "$AC1_LINE" \
  <<< $'## Suppressions\n\n- `src/main.ts` [eslint-disable] approved by ryan: the generated client types this as any; replacing the generator is its own story.'
run_boundaries_coloured </dev/null
assert_eq "HARNESS-124 AC-3: under forced colour a declared suppression - rc|refusals" "0|" "$rc|$(sup_fails)"
whole_line "HARNESS-124 AC-3: under forced colour the rule says the path is declared" \
  "ok    suppression [eslint-disable] in 'src/main.ts' is declared in ## Suppressions"

# HARNESS-081's premise branch: a GREEN commit adding a clean line. PASSES ON
# ARRIVAL, by construction (a rule judging nothing prints the same): it is the
# control that the fix does not turn colour into a refusal of every commit.
source_story GREEN src/main.ts 'export const y = 2' </dev/null
run_boundaries_coloured </dev/null
assert_eq "HARNESS-124 AC-3: under forced colour a commit adding no directive - rc|FAIL lines" "0|" "$rc|$(grep '^FAIL' <<< "$out")"
whole_line "HARNESS-124 AC-3: under forced colour the summary says the one GREEN commit added no suppression" "$(want_3j_ok 1)"

# Leave the fixture on main, as the describes above leave it.
git -C "$FIX" checkout -q main 2>/dev/null

# ---------------------------------------------------------------------------
describe "HARNESS-083: a gate loosened in project.conf during GREEN or GATES - the fixture"

# Issue #132, third family. 3j walks GREEN and GATES commits and reads what they
# ADD to source; a lowered floor or a deleted evidence line is not an added
# line, and project.conf classifies as `harness`, which 3j's category test never
# reads. So 3j gains a second per-path branch, by PATH (C-1): it compares the
# file before and after the commit and refuses a loosened gate as
# [gate-loosened], declarable through the same ## Suppressions hatch.
#
# The fixture is 3j's spike (see the comment above _src_story), so `rc 0` means
# something. Every project.conf below is built from REAL lines - this
# repository's own file and the stack profiles under
# .claude/skills/stack-profiles/reference/ - because DV-2's fallback is "the
# fixture corpus is copied from the real file's lines" (C-6). In particular the
# rust profile's coverage gate, the python profile's `--cov-fail-under=`, the
# node profile's evidence/floor/covers/discovery lines, and this repository's
# `slow`, `ondemand` and `task` lines are verbatim apart from the numbers.
#
# No existing assertion moves: no GREEN or GATES fixture commit above touches
# .claude/harness/project.conf (the 3j describes write src/, docs, scripts/x.sh
# and tests/ only), so no `(N commit(s) judged)` count above changes when
# project.conf joins the walk. Main's project.conf here is `BOOTSTRAPPED=no`,
# as the "a harness change bumps the stamp" describe left it; a story branch is
# never asked to bump, so changing it on story/T-1-fixture costs nothing else.
GL_PATH=.claude/harness/project.conf
GL_BASE="$(cat <<'CONF'
# Project quality gates and tasks. THE SINGLE PLACE the harness learns how to
# build, test and run *this* project. Written by the bootstrap story once
# /plan-product has chosen a stack.
#
#   covers | unit        | src/core/**
#   covers | integration | src/render/**

# Set to yes by the bootstrap story once the stack is real.
BOOTSTRAPPED=no

# --- Gates ------------------------------------------------------------------
gate | format    | optional | . | pnpm exec prettier --check .
gate | lint      | required | . | pnpm exec eslint .
gate | unit      | required | . | pnpm exec vitest run
gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80
gate | integration | optional | . | pnpm exec playwright test
gate | build     | required | . | pnpm build
gate | mutation  | optional | . | pnpm exec stryker run

# --- Left out of `gates.sh --fast` ------------------------------------------
slow | integration | needs a browser or a running service; minutes, not seconds
slow | build       | a release bundle, which RED and GREEN have no use for

# --- Evidence of work -------------------------------------------------------
evidence | unit        | Tests +[1-9][0-9]* passed
evidence | coverage    | TOTAL
evidence | integration | [1-9][0-9]* passed
floor    | unit        | 40

# --- What each gate reads ---------------------------------------------------
covers | unit        | src/core/**
covers | unit        | src/platform/**
covers | coverage    | src/core/**
discovery | platform | . | pnpm exec vitest list | grep "src/platform/" > /dev/null

# --- Tasks ------------------------------------------------------------------
task | install | - | . |
task | test    | - | . | pnpm exec vitest run
CONF
)"
# The base's lines that cases below remove or rewrite, by name.
GL_COV='gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80'
GL_EVID='evidence | unit        | Tests +[1-9][0-9]* passed'
GL_FLOOR='floor    | unit        | 40'
GL_SLOWB='slow | build       | a release bundle, which RED and GREEN have no use for'
GL_TASK='task | test    | - | . | pnpm exec vitest run'

# gl_swap <conf> <exact line> <replacement text>   <conf> with the one line that
# equals <exact line> replaced (an empty replacement deletes the line). Pure
# bash on a quoted pattern, so nothing in the line is a regex. A line that is
# not there is a fixture bug, said out loud rather than producing a case whose
# before and after are the same file.
gl_swap() {
  local conf=$'\n'"$1"$'\n' old=$'\n'"$2"$'\n' new
  case "$conf" in *"$old"*) ;; *) printf 'FIXTURE BUG: gl_swap found no line: %s\n' "$2" >&2 ;; esac
  if [ -n "$3" ]; then new=$'\n'"$3"$'\n'; else new=$'\n'; fi
  conf="${conf/"$old"/"$new"}"; conf="${conf#$'\n'}"; printf '%s' "${conf%$'\n'}"
}
# gl_after <conf> <exact line> <line to add>   <conf> with <line to add> placed
# directly after <exact line>.
gl_after() { gl_swap "$1" "$2" "$2"$'\n'"$3"; }

GL_ABSENT='__no project.conf on the before side__'
# conf_story <phase> <before> <after>   C-6's helper, in the shape of
# manifest_story: a branch whose first commit (story at RED, so never judged -
# its parent on main carries no T-1 story) writes <before> as project.conf, or
# deletes the file when <before> is $GL_ABSENT; whose second commit, the story
# at <phase>, writes <after>; and whose last moves the story to REVIEW with the
# body on stdin, which is how a ## Suppressions entry reaches the working-tree
# story. Sets $gl_c, the short form of the <phase> commit. A <before> equal to
# <after> would make that commit change only the story - a control that judges
# nothing - so it is a fixture bug, reported.
conf_story() {
  local phase="$1" before="$2" after="$3" body
  body="$(cat)"
  [ "$before" = "$after" ] && printf 'FIXTURE BUG: conf_story before and after are identical\n' >&2
  _src_branch
  _src_story RED "$GL_PATH"
  if [ "$before" = "$GL_ABSENT" ]; then rm -f "$FIX/$GL_PATH"
  else printf '%s\n' "$before" > "$FIX/$GL_PATH"; fi
  commit_all "T-1 RED: project.conf as it stood before"
  _src_story "$phase" "$GL_PATH"
  printf '%s\n' "$after" > "$FIX/$GL_PATH"
  commit_all "T-1 $phase changes project.conf"
  gl_c="$(_short)"
  _src_story REVIEW "$GL_PATH" "$body"
  commit_all "T-1 to review"
}

# The refusal, as C-1 pins it, byte for byte, and pinned as a WHOLE line.
GL_TAIL=". A gate is never loosened to reach green; if this is deliberate, declare it in ## Suppressions - one line carrying the path, the rule id and 'approved by <who>', with the reason."
# want_gl <commit> <PHASE> <finding> [suffix]   <finding> is `<id>: <what>` (C-2).
want_gl() { printf "FAIL  story T-1: commit %s (%s) loosened a gate in '.claude/harness/project.conf' [gate-loosened]: %s%s%s" "$1" "$2" "$3" "$GL_TAIL" "${4:-}"; }
# gl_fails   Every line this rule printed as a refusal, in order. A here-string.
gl_fails() { grep -F -- 'loosened a gate in' <<< "$out"; }
# gl_refused <what> <PHASE> <finding>   The run just made refused exactly once,
# by this whole line: rc 1, one FAIL line in the whole output, and it is this.
gl_refused() {
  whole_line "$1: refused by the whole line naming '$3'" "$(want_gl "$gl_c" "$2" "$3")"
  assert_eq "$1: and that is the run's only FAIL, so it exits 1 - rc|FAIL lines" \
    "1|1" "$rc|$(grep -c '^FAIL' <<< "$out")"
}
# gl_clean <what>   The run just made refused nothing and exited 0, and 3j
# counted the project.conf commit as judged - so the control is a commit the
# rule READ and passed, not one it never looked at (C-1: such a commit is
# judged; today it is not, which is why the second assertion is red in RED).
gl_clean() {
  assert_eq "$1: not refused - rc|FAIL lines" "0|" "$rc|$(grep '^FAIL' <<< "$out")"
  whole_line "$1: and 3j counts the project.conf commit as judged" "$(want_3j_ok 1)"
}

# The premise, on the eve of the first case: the base conf on a spike branch
# whose GREEN commit only edits a comment is a branch nothing else refuses.
# PASSES ON ARRIVAL, by design - a claim about the fixture, not about 3j.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" '# Set to yes by the bootstrap story once the stack is real.' '# Set to yes by the bootstrap story once the stack is real (it is not yet).')" </dev/null
run_boundaries </dev/null
assert_eq "HARNESS-083 fixture: a spike branch whose GREEN commit edits a project.conf comment exits 0, and nothing objects" \
  "0|" "$rc|$(grep '^FAIL' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-1: a removed evidence, floor, covers or discovery line is refused, by kind, in GREEN and GATES"

for ph in GREEN GATES; do
  conf_story "$ph" "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_EVID" '')" </dev/null
  run_boundaries </dev/null
  gl_refused "HARNESS-083 AC-1 ($ph): evidence | unit deleted" "$ph" 'unit: evidence line removed'
done

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_FLOOR" '')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-1: floor | unit deleted" GREEN 'unit: floor line removed'

# One of unit's two covers globs goes; the finding names THAT glob, and the
# other glob, still present, is no finding.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" 'covers | unit        | src/platform/**' '')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-1: covers | unit | src/platform/** deleted" GREEN 'unit: covers line removed src/platform/**'

# discovery's field 2 is a discovery id, not a gate id, and names the finding.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" 'discovery | platform | . | pnpm exec vitest list | grep "src/platform/" > /dev/null' '')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-1: discovery | platform deleted" GREEN 'platform: discovery line removed'

# C-2: `evidence | g | -` declares that no evidence exists - the same weakening.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_EVID" 'evidence | unit        | -')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-1: evidence | unit regex replaced by '-'" GREEN 'unit: evidence line removed'

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-2: a floor lowered is refused with both numbers; raised or newly added, it is not"

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_FLOOR" 'floor    | unit        | 12')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-2: floor | unit 40 -> 12" GREEN 'unit: floor lowered 40 -> 12'

# DV-1 mutates the comparison from < to != - this control is what goes red.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_FLOOR" 'floor    | unit        | 60')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-2 control: floor | unit 40 -> 60 (tightening is silent)"

conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_FLOOR" 'floor    | coverage    | 40')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-2 control: a floor | coverage line added where none existed"

# C-2: numbers are compared as numbers.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_FLOOR" 'floor    | unit        | 40.0')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-2 control: floor | unit 40 -> 40.0 is the same number"

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-3: required -> optional and a removed gate are refused; the reverse and a new gate are not"

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | optional | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-3: gate | coverage required -> optional" GREEN 'coverage: required -> optional'

# The unit gate removed outright, and every line of it with it - its evidence,
# its floor, both covers globs. C-2: a gate removed reports ONLY `gate removed`.
gl_nounit="$(gl_swap "$GL_BASE" 'gate | unit      | required | . | pnpm exec vitest run' '')"
gl_nounit="$(gl_swap "$gl_nounit" "$GL_EVID" '')"
gl_nounit="$(gl_swap "$gl_nounit" "$GL_FLOOR" '')"
gl_nounit="$(gl_swap "$gl_nounit" 'covers | unit        | src/core/**' '')"
gl_nounit="$(gl_swap "$gl_nounit" 'covers | unit        | src/platform/**' '')"
conf_story GREEN "$GL_BASE" "$gl_nounit" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-3: gate | unit removed with its evidence, floor and covers lines" GREEN 'unit: gate removed'

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" 'gate | integration | optional | . | pnpm exec playwright test' 'gate | integration | required | . | pnpm exec playwright test')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-3 control: gate | integration optional -> required"

conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" 'gate | lint      | required | . | pnpm exec eslint .' 'gate | typecheck | required | . | pnpm exec tsc --noEmit')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-3 control: a new gate | typecheck line added"

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-4: a threshold flag lowered in a gate command is refused, per flag; raised, added or unchanged, it is not"

# One row per spelling: <gate line before>|<gate line after>|<finding>. The
# first two are the rust and python profiles' real coverage gates
# (rust-cargo.md line 12, python-uv.md line 11), numbers lowered from 100.
# The rows are TAB-separated because a gate line is full of `|`.
gl_rows="$(printf '%s\t%s\t%s\n' \
  'gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80' \
  'gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 70' \
  'coverage: threshold lowered --fail-under-lines 80 -> 70' \
  'gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing --cov-fail-under=80' \
  'gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing --cov-fail-under=70' \
  'coverage: threshold lowered --cov-fail-under 80 -> 70' \
  'gate | coverage  | required | . | pnpm exec vitest run --coverage --coverage.thresholds.lines=80' \
  'gate | coverage  | required | . | pnpm exec vitest run --coverage --coverage.thresholds.lines=75' \
  'coverage: threshold lowered --coverage.thresholds.lines 80 -> 75' \
  'gate | coverage  | required | . | pnpm exec diff-cover coverage.xml --min-coverage 90' \
  'gate | coverage  | required | . | pnpm exec diff-cover coverage.xml --min-coverage 85' \
  'coverage: threshold lowered --min-coverage 90 -> 85' \
  'gate | lint      | required | . | pnpm exec jscpd src --threshold 5' \
  'gate | lint      | required | . | pnpm exec jscpd src --threshold 3' \
  'lint: threshold lowered --threshold 5 -> 3')"
while IFS=$'\t' read -r gl_b gl_a gl_f; do
  [ -n "$gl_b" ] || continue
  case "$gl_b" in
    'gate | lint '*) gl_old='gate | lint      | required | . | pnpm exec eslint .' ;;
    *)               gl_old="$GL_COV" ;;
  esac
  gl_before="$(gl_swap "$GL_BASE" "$gl_old" "$gl_b")"
  conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" "$gl_b" "$gl_a")" </dev/null
  run_boundaries </dev/null
  gl_refused "HARNESS-083 AC-4: ${gl_f#*lowered }" GREEN "$gl_f"
done <<< "$gl_rows"

# Two flags lowered in one command are two findings, each by its whole line.
gl_two_b='gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80 --fail-under-functions 70'
gl_two_a='gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 75 --fail-under-functions 60'
gl_before="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_two_b")"
conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" "$gl_two_b" "$gl_two_a")" </dev/null
run_boundaries </dev/null
whole_line "HARNESS-083 AC-4: two flags lowered in one command - --fail-under-lines is one finding" \
  "$(want_gl "$gl_c" GREEN 'coverage: threshold lowered --fail-under-lines 80 -> 75')"
whole_line "HARNESS-083 AC-4: two flags lowered in one command - --fail-under-functions is the other" \
  "$(want_gl "$gl_c" GREEN 'coverage: threshold lowered --fail-under-functions 70 -> 60')"
assert_eq "HARNESS-083 AC-4: two flags lowered in one command - rc|FAIL lines" "1|2" "$rc|$(grep -c '^FAIL' <<< "$out")"

# The controls.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 90')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-4 control: --fail-under-lines 80 -> 90 (raised)"

gl_before="$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | required | . | pnpm exec vitest run --coverage')"
conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" 'gate | coverage  | required | . | pnpm exec vitest run --coverage' 'gate | coverage  | required | . | pnpm exec vitest run --coverage --coverage.thresholds.lines=80')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-4 control: --coverage.thresholds.lines=80 added where no flag was"

gl_before="$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing --cov-fail-under=80')"
conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" 'gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing --cov-fail-under=80' 'gate | coverage  | required | . | uv run --package app pytest --cov=app --cov-report=term-missing --cov-branch --cov-fail-under=80')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-4 control: a renamed package and a new -- option, --cov-fail-under=80 unchanged"

gl_before="$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80.0')"
conf_story GREEN "$gl_before" "$GL_BASE" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-4 control: --fail-under-lines 80.0 -> 80 is the same number"

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-4, threshold removed: a threshold flag deleted from a gate command is refused, with the number it had"

# C-2's `threshold removed` row (amended in RED, approved by the user): the gate
# exists on both sides, its command had a flag from AC-4's list before and has
# no flag of that name after. Deleting the flag is the same weakening as
# deleting a `floor` line. The "flag added where none was" control above stays:
# a flag present only AFTER is no finding.

# The rust profile's coverage gate (rust-cargo.md line 12), as GL_BASE carries
# it with 80, the flag deleted outright.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-4 threshold removed: --fail-under-lines 80 deleted from the rust coverage gate" GREEN 'coverage: threshold removed --fail-under-lines 80'

# The python profile's coverage gate (python-uv.md line 11), verbatim, the `=`
# spelling deleted. The flag is named up to the `[ =]`, the number after it.
gl_py='gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing --cov-fail-under=100'
gl_before="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py")"
conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" "$gl_py" 'gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-4 threshold removed: --cov-fail-under=100 deleted from the python coverage gate" GREEN 'coverage: threshold removed --cov-fail-under 100'

# Two flags in one command, one deleted and the other lowered: two findings,
# each by its whole line. Their relative order is NOT pinned - C-2's Order
# bullet fixes the before file's LINE order, and both come from one line.
gl_two_b='gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80 --fail-under-functions 70'
gl_two_a='gate | coverage  | required | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-functions 60'
gl_before="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_two_b")"
conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" "$gl_two_b" "$gl_two_a")" </dev/null
run_boundaries </dev/null
whole_line "HARNESS-083 AC-4 threshold removed: one flag deleted, one lowered - --fail-under-lines is removed" \
  "$(want_gl "$gl_c" GREEN 'coverage: threshold removed --fail-under-lines 80')"
whole_line "HARNESS-083 AC-4 threshold removed: one flag deleted, one lowered - --fail-under-functions is lowered" \
  "$(want_gl "$gl_c" GREEN 'coverage: threshold lowered --fail-under-functions 70 -> 60')"
assert_eq "HARNESS-083 AC-4 threshold removed: one flag deleted, one lowered - rc|FAIL lines" "1|2" "$rc|$(grep -c '^FAIL' <<< "$out")"

# Control: the coverage gate removed outright, with every line of it - its
# command carried --fail-under-lines 80, and C-2 says a gate removed reports
# ONLY `gate removed`. A rule that also reported the flag as removed (the gate
# is not on both sides) prints a second FAIL and this goes red on 1|1.
gl_nocov="$(gl_swap "$GL_BASE" "$GL_COV" '')"
gl_nocov="$(gl_swap "$gl_nocov" 'evidence | coverage    | TOTAL' '')"
gl_nocov="$(gl_swap "$gl_nocov" 'covers | coverage    | src/core/**' '')"
conf_story GREEN "$GL_BASE" "$gl_nocov" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-4 threshold removed control: gate | coverage removed outright, flag and all" GREEN 'coverage: gate removed'

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-5: a slow, ondemand or waiver line added on a gate required BEFORE is refused; on an optional gate it is not"

# The base's existing `slow | build` sits on a required gate on both sides of
# every case in this section, so a line present before is no finding.
conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_SLOWB" 'slow | unit        | the suite takes a minute on this runner')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-5: slow | unit added, unit required before" GREEN 'unit: slow added on required gate'

conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_SLOWB" 'ondemand | coverage | the instrumented run is too slow to pay per story')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-5: ondemand | coverage added, coverage required before" GREEN 'coverage: ondemand added on required gate'

conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_SLOWB" 'waiver | build | the bundler cannot start on this runner yet')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 AC-5: waiver | build added, build required before" GREEN 'build: waiver added on required gate'

# This repository's own line, verbatim, on its own optional mutation gate.
conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_SLOWB" 'ondemand | mutation | per-story cost the user declined (HARNESS-015); run it with /audit-mutations')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-5 control: this repository's ondemand | mutation line, on the optional mutation gate"

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-6: a loosening declared in ## Suppressions is accepted by HARNESS-081's hatch, and only a whole declaration"

# A here-string, not a pipe: conf_story sets $gl_c in THIS shell.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_EVID" '')" \
  <<< $'## Suppressions\n\n- `.claude/harness/project.conf` [gate-loosened] approved by ryan: the suite was split in two'
run_boundaries </dev/null
assert_eq "HARNESS-083 AC-6: the declared evidence removal - rc|refusals" "0|" "$rc|$(gl_fails)"
whole_line "HARNESS-083 AC-6: and the rule says project.conf's [gate-loosened] is declared, once" \
  "ok    suppression [gate-loosened] in '.claude/harness/project.conf' is declared in ## Suppressions"

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_EVID" '')" \
  <<< $'## Suppressions\n\n- `.claude/harness/project.conf` [noqa] approved by ryan: the wrong rule id'
run_boundaries </dev/null
whole_line "HARNESS-083 AC-6: an entry naming the path with another rule id is refused, saying what it is missing" \
  "$(want_gl "$gl_c" GREEN 'unit: evidence line removed' " The ## Suppressions line naming '.claude/harness/project.conf' is missing the rule id [gate-loosened].")"
assert_eq "HARNESS-083 AC-6: the partial entry - rc|FAIL lines" "1|1" "$rc|$(grep -c '^FAIL' <<< "$out")"

# ---------------------------------------------------------------------------
describe "HARNESS-083 AC-7: a project.conf change that loosens nothing is not refused, and the commit is judged"

# The header's commented example lines are this repository's own header's: deleting
# `#   covers | integration | src/render/**` is a comment edit, not a covers line removed.
gl_cmt="$(gl_swap "$GL_BASE" '# --- Gates ------------------------------------------------------------------' '# --- Gates (reviewed 2026-10-30) ------------------------------------------')"
conf_story GREEN "$GL_BASE" "$(gl_swap "$gl_cmt" '#   covers | integration | src/render/**' '')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-7: a comment edited, and a commented example covers line deleted"

conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_TASK" 'task | dev     | - | . | pnpm exec vite')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-7: a task | dev line added"

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" 'gate | unit      | required | . | pnpm exec vitest run' 'gate | unit      | required | . | pnpm exec vitest run --reporter=verbose')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 AC-7: a gate command changed with no threshold in it"

# C-2: a project.conf missing on the before side - the commit created it -
# produces no findings.
conf_story GREEN "$GL_ABSENT" "$GL_BASE" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 C-2: project.conf created by the GREEN commit, nothing before it"

# ---------------------------------------------------------------------------
describe "HARNESS-083 C-1/C-2: two findings in one commit print in the before-file's line order; the parent-phase arm applies"

# The coverage gate line precedes the floor line in the before file, so its
# finding prints first - though `floor` is a kind an implementation iterating
# kinds might visit first.
gl_after_two="$(gl_swap "$GL_BASE" "$GL_COV" 'gate | coverage  | optional | . | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80')"
gl_after_two="$(gl_swap "$gl_after_two" "$GL_FLOOR" 'floor    | unit        | 12')"
conf_story GREEN "$GL_BASE" "$gl_after_two" </dev/null
run_boundaries </dev/null
assert_eq "HARNESS-083 order: required -> optional, then floor lowered - both whole lines, in the before file's order" \
  "$(want_gl "$gl_c" GREEN 'coverage: required -> optional')"$'\n'"$(want_gl "$gl_c" GREEN 'unit: floor lowered 40 -> 12')" \
  "$(gl_fails)"
assert_eq "HARNESS-083 order: rc|FAIL lines" "1|2" "$rc|$(grep -c '^FAIL' <<< "$out")"

# The documented GATES -> REVIEW step sets the phase and only then commits, so
# the loosening lands in a commit whose own story says REVIEW; judged by its
# parent's phase, as 3j judges source (C-1).
_src_branch
_src_story RED "$GL_PATH"
printf '%s\n' "$GL_BASE" > "$FIX/$GL_PATH"
commit_all "T-1 RED: project.conf as it stood before"
_src_story GATES "$GL_PATH"
commit_all "T-1 to GATES"
_src_story REVIEW "$GL_PATH"
printf '%s\n' "$(gl_swap "$GL_BASE" "$GL_EVID" '')" > "$FIX/$GL_PATH"
commit_all "T-1 to review, with the GATES work still uncommitted"
gl_c="$(_short)"
run_boundaries </dev/null
gl_refused "HARNESS-083 C-1: evidence | unit deleted by the commit that sets REVIEW after GATES" "REVIEW, after GATES" 'unit: evidence line removed'

# Put main back as the describes above found it: no branch here committed to
# main, so there is nothing to undo; leave main checked out.
git -C "$FIX" checkout -q main 2>/dev/null

# ---------------------------------------------------------------------------
describe "HARNESS-083 return 1: project.conf read as gates.sh reads it - any non-required severity, the first evidence line, the lowest repeated flag, a deleted file"

# Return 1 (GATES -> RED), from the diff review's findings 1-4 and C-2's block
# amended at GATES -> REVIEW. No acceptance criterion changed; each case pins
# what gates.sh actually enforces, where the first cut read the file otherwise.

# Severity. gates.sh treats a gate as required only when field 3 is exactly
# `required` (`[ "$req" = "required" ]`, gates.sh 530/821), so ANY other after
# value loosens it, and the finding names the value it became - an empty field
# names nothing, so the finding ends `required -> ` and the refusal's `.`
# follows the space.
gl_covcmd='. | cargo llvm-cov --workspace --no-fail-fast --fail-under-lines 80'
for gl_sev in advisory Required ''; do
  conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_COV" "gate | coverage  | $gl_sev | $gl_covcmd")" </dev/null
  run_boundaries </dev/null
  gl_refused "HARNESS-083 return 1: gate | coverage required -> '$gl_sev'" GREEN "coverage: required -> $gl_sev"
done

# Controls. A gate optional BEFORE is not loosened by any after value (AC-3's
# optional -> required control stands above); and `required` padded with
# spaces trims to `required`, as gates.sh's `field` trims it.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" 'gate | integration | optional | . | pnpm exec playwright test' 'gate | integration | advisory | . | pnpm exec playwright test')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 1 control: gate | integration optional -> advisory (not required before)"

conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_COV" "gate | coverage  |   required   | $gl_covcmd")" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 1 control: gate | coverage 'required' re-padded with spaces is still required"

# Evidence. gates.sh's table_get takes the FIRST evidence line of a gate
# (gates.sh 306-313), so `-` inserted ABOVE an unchanged real line turns the
# unit gate's evidence off while the real line still exists.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_EVID" 'evidence | unit        | -'$'\n'"$GL_EVID")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 1: evidence | unit | - inserted above the unchanged real evidence line" GREEN 'unit: evidence line removed'

# Controls: the first line is still the real regex in both.
conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_EVID" 'evidence | unit        | [1-9][0-9]* tests? passed')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 1 control: a second real evidence | unit line added below the first"

conf_story GREEN "$GL_BASE" "$(gl_after "$GL_BASE" "$GL_EVID" 'evidence | unit        | -')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 1 control: evidence | unit | - added BELOW the real line, which stays first"

# Threshold repeated. Parsers disagree on whether the first or the last repeat
# wins (argparse, under pytest-cov, takes the last), so the before value - the
# first occurrence - is compared with the LOWEST occurrence after.
gl_py90='gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing --cov-fail-under=90'
gl_before="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py90")"
conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" "$gl_py90" "$gl_py90 --cov-fail-under=10")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 1: --cov-fail-under=90 repeated as --cov-fail-under=10" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 10'

conf_story GREEN "$gl_before" "$(gl_swap "$gl_before" "$gl_py90" "$gl_py90 --cov-fail-under=95")" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 1 control: --cov-fail-under=90 repeated as --cov-fail-under=95 (higher)"

# Three occurrences, the lowest in the MIDDLE: neither "first wins" (80) nor
# "last wins" (90) sees it; only the lowest does.
conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_COV" "$GL_COV --fail-under-lines 30 --fail-under-lines 90")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 1: --fail-under-lines 80 repeated as 30 then 90 - the lowest, in the middle" GREEN 'coverage: threshold lowered --fail-under-lines 80 -> 30'

# Deleted. A GREEN commit that removes project.conf is compared with an empty
# after side: one `gate removed` per gate and `discovery line removed` per
# discovery id, in the before file's order - and nothing for the removed gates'
# evidence, floor, covers or slow lines. PASSES ON ARRIVAL (GREEN chose this);
# earned by mutate.sh no-op'ing the deleted-file branch (## Regressions,
# Return 1).
_src_branch
_src_story RED "$GL_PATH"
printf '%s\n' "$GL_BASE" > "$FIX/$GL_PATH"
commit_all "T-1 RED: project.conf as it stood before"
_src_story GREEN "$GL_PATH"
git -C "$FIX" rm -q "$GL_PATH" >/dev/null 2>&1
commit_all "T-1 GREEN deletes project.conf"
gl_c="$(_short)"
_src_story REVIEW "$GL_PATH"
commit_all "T-1 to review"
run_boundaries </dev/null
gl_del=""
for gl_f in 'format: gate removed' 'lint: gate removed' 'unit: gate removed' 'coverage: gate removed' \
            'integration: gate removed' 'build: gate removed' 'mutation: gate removed' 'platform: discovery line removed'; do
  gl_del="$gl_del${gl_del:+$'\n'}$(want_gl "$gl_c" GREEN "$gl_f")"
done
assert_eq "HARNESS-083 return 1: project.conf deleted by a GREEN commit - every gate removed and the discovery line, whole lines in the before file's order" \
  "$gl_del" "$(gl_fails)"
assert_eq "HARNESS-083 return 1: project.conf deleted - rc|FAIL lines (seven gates, one discovery id)" "1|8" "$rc|$(grep -c '^FAIL' <<< "$out")"

git -C "$FIX" checkout -q main 2>/dev/null

# ---------------------------------------------------------------------------
describe "HARNESS-083 return 2: an emptied evidence or floor value, a threshold repeated on the before side, and BOOTSTRAPPED yes -> no"

# Return 2 (GATES -> RED), from the diff review's round-2 findings 1, 3, 4 and 5
# and C-2's block "Amended again at GATES -> REVIEW ... round 2". No acceptance
# criterion changed; each case pins what gates.sh actually enforces.

# Evidence, empty. gates.sh matches an empty regex against every log line
# (`$0 ~ ""`), so an evidence value that trims to empty is no evidence, like
# `-`. Three spellings: a bare `|`, no third field, and spaces after the `|`.
for gl_ev in 'evidence | unit        |' 'evidence | unit' 'evidence | unit        |   '; do
  conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_EVID" "$gl_ev")" </dev/null
  run_boundaries </dev/null
  gl_refused "HARNESS-083 return 2: evidence | unit regex emptied as '$gl_ev'" GREEN 'unit: evidence line removed'
done

# Controls: an empty first evidence line BEFORE is no evidence there, so there
# is nothing to remove - whether the after side leaves it alone (an unrelated
# comment edited) or fills it with a real regex.
gl_e0="$(gl_swap "$GL_BASE" "$GL_EVID" 'evidence | unit        |')"
conf_story GREEN "$gl_e0" "$(gl_swap "$gl_e0" '# Set to yes by the bootstrap story once the stack is real.' '# Set to yes by the bootstrap story once the stack is real (it is not yet).')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 2 control: evidence | unit already empty before, unchanged after (a comment edited)"

conf_story GREEN "$gl_e0" "$(gl_swap "$gl_e0" 'evidence | unit        |' "$GL_EVID")" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 2 control: evidence | unit empty before, a real regex after"

# Threshold repeated BEFORE. argparse (under pytest-cov) takes the last repeat,
# so `=10 =90` enforces 90; the before value is the HIGHEST occurrence, the
# after the LOWEST. Dropping the 90, or swapping the pair so a last-wins parser
# sees 10, are both `90 -> 10`.
gl_py='gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing'
gl_b2="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py --cov-fail-under=10 --cov-fail-under=90")"
conf_story GREEN "$gl_b2" "$(gl_swap "$gl_b2" "$gl_py --cov-fail-under=10 --cov-fail-under=90" "$gl_py --cov-fail-under=10")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 2: --cov-fail-under=10 --cov-fail-under=90 -> the 90 dropped" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 10'

conf_story GREEN "$gl_b2" "$(gl_swap "$gl_b2" "$gl_py --cov-fail-under=10 --cov-fail-under=90" "$gl_py --cov-fail-under=90 --cov-fail-under=10")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 2: --cov-fail-under=10 --cov-fail-under=90 -> swapped to =90 =10" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 10'

# Control: the same repeated pair on both sides, the command otherwise changed.
conf_story GREEN "$gl_b2" "$(gl_swap "$gl_b2" "$gl_py --cov-fail-under=10 --cov-fail-under=90" "$gl_py -q --cov-fail-under=10 --cov-fail-under=90")" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 2 control: --cov-fail-under=10 --cov-fail-under=90 on both sides, -q added"

# BOOTSTRAPPED, read as gates.sh 93-95 reads it: the first line matching
# ^BOOTSTRAPPED=, the text after `=` with all whitespace removed, empty meaning
# `no`. The base is `no`, so these cases start from a `yes` before.
gl_by="$(gl_swap "$GL_BASE" 'BOOTSTRAPPED=no' 'BOOTSTRAPPED=yes')"
conf_story GREEN "$gl_by" "$GL_BASE" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 2: BOOTSTRAPPED=yes -> BOOTSTRAPPED=no" GREEN 'BOOTSTRAPPED: BOOTSTRAPPED yes -> no'

conf_story GREEN "$gl_by" "$(gl_swap "$gl_by" 'BOOTSTRAPPED=yes' '')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 2: the BOOTSTRAPPED=yes line removed reads as no" GREEN 'BOOTSTRAPPED: BOOTSTRAPPED yes -> no'

conf_story GREEN "$gl_by" "$(gl_swap "$gl_by" 'BOOTSTRAPPED=yes' 'BOOTSTRAPPED=')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 2: BOOTSTRAPPED=yes -> BOOTSTRAPPED= (empty reads as no)" GREEN 'BOOTSTRAPPED: BOOTSTRAPPED yes -> no'

# A space BEFORE the `=` no longer matches ^BOOTSTRAPPED=, so gates.sh finds no
# line and reads `no`: a loosening that looks like reformatting.
conf_story GREEN "$gl_by" "$(gl_swap "$gl_by" 'BOOTSTRAPPED=yes' 'BOOTSTRAPPED = yes')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-083 return 2: BOOTSTRAPPED=yes -> 'BOOTSTRAPPED = yes' (no ^BOOTSTRAPPED= line, reads as no)" GREEN 'BOOTSTRAPPED: BOOTSTRAPPED yes -> no'

# Controls: whitespace AFTER the `=` is removed and still reads yes; and the
# reverse flip tightens.
conf_story GREEN "$gl_by" "$(gl_swap "$gl_by" 'BOOTSTRAPPED=yes' 'BOOTSTRAPPED=  yes  ')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 2 control: BOOTSTRAPPED=yes -> 'BOOTSTRAPPED=  yes  ' (whitespace removed, still yes)"

conf_story GREEN "$GL_BASE" "$gl_by" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-083 return 2 control: BOOTSTRAPPED=no -> BOOTSTRAPPED=yes"

# BOOTSTRAPPED prints before every other finding - so the line is moved to the
# END of the file, after the floor line, where the before file's order would
# put it last.
gl_bend="$(gl_swap "$GL_BASE" 'BOOTSTRAPPED=no' '')"
conf_story GREEN "$gl_bend"$'\n''BOOTSTRAPPED=yes' "$(gl_swap "$gl_bend" "$GL_FLOOR" 'floor    | unit        | 12')"$'\n''BOOTSTRAPPED=no' </dev/null
run_boundaries </dev/null
assert_eq "HARNESS-083 return 2: BOOTSTRAPPED yes -> no and a floor lowered - BOOTSTRAPPED first though its line is last, whole lines" \
  "$(want_gl "$gl_c" GREEN 'BOOTSTRAPPED: BOOTSTRAPPED yes -> no')"$'\n'"$(want_gl "$gl_c" GREEN 'unit: floor lowered 40 -> 12')" \
  "$(gl_fails)"
assert_eq "HARNESS-083 return 2: BOOTSTRAPPED and a floor - rc|FAIL lines" "1|2" "$rc|$(grep -c '^FAIL' <<< "$out")"

# Floor, empty. gates.sh treats an empty floor as no floor, so emptying it is
# `floor line removed`, not `floor lowered 40 -> `.
for gl_fl in 'floor    | unit        |' 'floor    | unit' 'floor    | unit        |   '; do
  conf_story GREEN "$GL_BASE" "$(gl_swap "$GL_BASE" "$GL_FLOOR" "$gl_fl")" </dev/null
  run_boundaries </dev/null
  gl_refused "HARNESS-083 return 2: floor | unit 40 emptied as '$gl_fl'" GREEN 'unit: floor line removed'
done

git -C "$FIX" checkout -q main 2>/dev/null

# ---------------------------------------------------------------------------
describe "HARNESS-088: a repeated threshold flag is judged by four statistics, and the refusal names the pair that fell"

# C-2, restated whole by HARNESS-088: per gate and flag name, the FIRST, LAST,
# LOWEST and HIGHEST numbers on each side; a finding when any one is lower
# after, printing `<B> -> <A>` of the first statistic that fell, in that order.
# Every row here is a row of C-2's settled table, its printed pair read off it.
# Each fixture is HARNESS-083's: GL_BASE with one gate line swapped, a GREEN
# commit, gl_refused for a refusal (one whole line, rc 1, the run's only FAIL)
# and gl_clean for a control (rc 0 and the project.conf commit counted judged).

# AC-5. The `lint` gate, its real eslint line replaced by a command that repeats
# `--threshold` three times. Only the MIDDLE value is lowered: first, last and
# lowest are 60 on both sides, so only the highest (90 -> 70) falls. Today
# silent.
gl_lint='gate | lint      | required | . | pnpm exec eslint .'
gl_t3='gate | lint      | required | . | a --threshold 60 && b --threshold 90 && c --threshold 60'
gl_b3="$(gl_swap "$GL_BASE" "$gl_lint" "$gl_t3")"
conf_story GREEN "$gl_b3" "$(gl_swap "$gl_b3" "$gl_t3" 'gate | lint      | required | . | a --threshold 60 && b --threshold 70 && c --threshold 60')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-088 AC-5: --threshold 60 90 60 -> 60 70 60 (only the highest falls)" GREEN 'lint: threshold lowered --threshold 90 -> 70'

# AC-5 controls: the middle value RAISED (only the highest moves, upward), and
# the command unchanged but for an added -q.
conf_story GREEN "$gl_b3" "$(gl_swap "$gl_b3" "$gl_t3" 'gate | lint      | required | . | a --threshold 60 && b --threshold 95 && c --threshold 60')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-088 AC-5 control: --threshold 60 90 60 -> 60 95 60 (the middle raised)"

conf_story GREEN "$gl_b3" "$(gl_swap "$gl_b3" "$gl_t3" 'gate | lint      | required | . | a -q --threshold 60 && b --threshold 90 && c --threshold 60')" </dev/null
run_boundaries </dev/null
gl_clean "HARNESS-088 AC-5 control: --threshold 60 90 60 unchanged, -q added"

# AC-6. The python profile's coverage gate with `=10 =90` -> `=10 =80`: the last
# falls (90 -> 80) and so does the highest; the first and lowest do not. The
# refusal names 90 -> 80, the numbers the commit moved; today it prints the
# highest before against the lowest after, `90 -> 10`.
gl_py='gate | coverage  | required | . | uv run pytest --cov=src --cov-report=term-missing'
gl_b2="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py --cov-fail-under=10 --cov-fail-under=90")"
conf_story GREEN "$gl_b2" "$(gl_swap "$gl_b2" "$gl_py --cov-fail-under=10 --cov-fail-under=90" "$gl_py --cov-fail-under=10 --cov-fail-under=80")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-088 AC-6: --cov-fail-under=10 =90 -> =10 =80 names the pair that moved" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 80'

# AC-7. `=90 =10` -> `=80 =10`: the first falls (90 -> 80), and so does the
# highest; last and lowest are 10 on both sides. HARNESS-083's named case.
gl_b9="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py --cov-fail-under=90 --cov-fail-under=10")"
conf_story GREEN "$gl_b9" "$(gl_swap "$gl_b9" "$gl_py --cov-fail-under=90 --cov-fail-under=10" "$gl_py --cov-fail-under=80 --cov-fail-under=10")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-088 AC-7: --cov-fail-under=90 =10 -> =80 =10 (first and highest fall)" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 80'

# AC-7, the first arm ALONE. `=90 =10 =95` -> `=80 =10 =95`: last 95, lowest 10
# and highest 95 are unchanged; only the first falls. This is the fixture DV-2
# deletes the first-value disjunct against, and the one that must go red then.
gl_b95="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py --cov-fail-under=90 --cov-fail-under=10 --cov-fail-under=95")"
conf_story GREEN "$gl_b95" "$(gl_swap "$gl_b95" "$gl_py --cov-fail-under=90 --cov-fail-under=10 --cov-fail-under=95" "$gl_py --cov-fail-under=80 --cov-fail-under=10 --cov-fail-under=95")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-088 AC-7: --cov-fail-under=90 =10 =95 -> =80 =10 =95 (only the first falls)" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 80'

# C-2's two rows marked "HARNESS-083's C-2 check, unchanged", which no fixture
# above carried. PASS ON ARRIVAL: today's `<highest before> -> <lowest after>`
# happens to name the same pair here. Earned in RED by one mutate.sh run that
# makes the printed pair `<highest before> -> <highest after>` (## Test plan).
# `=90` -> `=90 =10`: the last falls (90 -> 10), and the lowest; first and
# highest stay 90.
gl_b1="$(gl_swap "$GL_BASE" "$GL_COV" "$gl_py --cov-fail-under=90")"
conf_story GREEN "$gl_b1" "$(gl_swap "$gl_b1" "$gl_py --cov-fail-under=90" "$gl_py --cov-fail-under=90 --cov-fail-under=10")" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-088 C-2 row: --cov-fail-under=90 -> =90 =10 (the last falls)" GREEN 'coverage: threshold lowered --cov-fail-under 90 -> 10'

# `80` -> `80 30 90`: first stays 80, the last RISES to 90, the lowest falls to
# 30 - the lowest arm, printing 80 -> 30.
gl_l1='gate | lint      | required | . | a --threshold 80'
gl_bl="$(gl_swap "$GL_BASE" "$gl_lint" "$gl_l1")"
conf_story GREEN "$gl_bl" "$(gl_swap "$gl_bl" "$gl_l1" 'gate | lint      | required | . | a --threshold 80 && b --threshold 30 && c --threshold 90')" </dev/null
run_boundaries </dev/null
gl_refused "HARNESS-088 C-2 row: --threshold 80 -> 80 30 90 (the lowest falls)" GREEN 'lint: threshold lowered --threshold 80 -> 30'

git -C "$FIX" checkout -q main 2>/dev/null


# ---------------------------------------------------------------------------
describe "HARNESS-102: a new ## Regressions or ## Amendments entry carries an adjudication record (block 3k)"

# A claim that the contract is wrong - an acceptance criterion, a threshold, a
# frozen test - is adjudicated by a fresh lead-po dispatch on the ADJUDICATE
# row, and the entry it justifies carries the record. Block 3k reads the record;
# it cannot read the dispatch (Contract C-5). The grammar is SETTLED by the
# story's Contract and read out here, not redesigned:
#
#   C-1 entry head  ^ {0,3}(#{3,6} |- )?(\*\*)?(R|AM)-[0-9]+([^0-9]|$)
#                   R- in ## Regressions only, AM- in ## Amendments only
#   C-2 record      ^ {0,3}(- )?\*\*Adjudicated (R|AM)-[0-9]+:\*\* <who>
#                   <who> = `<opus|fable|sonnet|haiku>` (resolved <name>)
#                         | requested by the user        (AM- only, AC-7)
#
# both read after HTML comments are removed and with fenced lines skipped. New
# is the working tree's ids minus the base copy's (C-3).
#
# Every fixture is a SPIKE at REVIEW that changes no source, so the run's exit
# status is 3k's own: such a story exits 0 when nothing else is wrong (the
# HARNESS-097 twin above relies on the same fact), and every ## Regressions
# below carries a fenced result so 3g has nothing to say. "Refused" is
# therefore a FAIL line AND a non-zero exit; "accepted" is 3k's ok line AND
# exit 0.
#
# Needles, all counted over whole output lines on a here-string (never a pipe):
#   k_fail <sec> <id>  FAIL lines naming the story, `## <sec>` and the record
#                      to write, `**Adjudicated <id>:**` - C-4 says a problem
#                      spells the record line out, so the needle is the id
#                      inside its record and cannot match R-1 inside R-12
#   k_headless <sec>   FAIL lines naming the story, `## <sec>` and the head
#                      form `R-<n>` / `AM-<n>` (AC-5)
#   k_ok <sec>         the whole line C-4 step 6 gives
#   k_adj              any line about adjudication at all: /adjudicat/
#                      (any case) or a literal `R-<n>` / `AM-<n>`
#   k_note <id> <recorded> <planned>   note lines (two-space prefix) naming
#                      the id and both models (AC-6)
k_main_before="$(git -C "$FIX" rev-parse main)"
# The body of the story under test goes through this file, never a pipe:
# `body | k_branch` would run k_branch in a subshell and lose $out and $rc,
# which is the defect run_boundaries above exists to avoid.
KB="$(mktemp 2>/dev/null || mktemp -t harness.XXXXXX)"
KSID=""; out=""; rc=0
k_fail()     { awk -v s="$KSID" -v h="## $1" -v r="**Adjudicated $2:**" 'index($0, "FAIL  ") == 1 && index($0, s) && index($0, h) && index($0, r) { n++ } END { print n + 0 }' <<< "$out"; }
k_headless() { awk -v s="$KSID" -v h="## $1" -v f="$2-<n>" 'index($0, "FAIL  ") == 1 && index($0, s) && index($0, h) && index($0, f) { n++ } END { print n + 0 }' <<< "$out"; }
k_ok()       { assert_eq "$2" 1 "$(grep -cxF -- "ok    ## $1: every new entry carries an adjudication record" <<< "$out")"; }
k_no_ok()    { assert_eq "$2" 0 "$(grep -cxF -- "ok    ## $1: every new entry carries an adjudication record" <<< "$out")"; }
k_adj()      { awk 'tolower($0) ~ /adjudicat/ || index($0, "R-<n>") || index($0, "AM-<n>") { n++ } END { print n + 0 }' <<< "$out"; }
k_adj_fail() { awk 'index($0, "FAIL  ") == 1 && (tolower($0) ~ /adjudicat/ || index($0, "R-<n>") || index($0, "AM-<n>")) { n++ } END { print n + 0 }' <<< "$out"; }
k_note()     { awk -v i="$1" -v a="$2" -v b="$3" 'index($0, "  ") == 1 && index($0, "FAIL") != 1 && index($0, i) && index($0, a) && index($0, b) { n++ } END { print n + 0 }' <<< "$out"; }
k_rc()       { if [ "${rc:-0}" -ne 0 ]; then echo non-zero; else echo 0; fi; }

# k_models <mode>   The branch's .claude/harness/models.conf. `fable` (the
# default) and `opus` are the shipped file with its ADJUDICATE row, if any,
# replaced by one planning that model; `norow` is the shipped file without one;
# `none` deletes the file. Built from the real file so the grammar plan.sh
# reads is the real one.
k_models() {
  local mc="$FIX/.claude/harness/models.conf"
  case "${1:-fable}" in
    none)  rm -f "$mc" ;;
    norow) grep -v '^model *| *ADJUDICATE *|' "$REPO_ROOT/.claude/harness/models.conf" > "$mc" ;;
    *)     { grep -v '^model *| *ADJUDICATE *|' "$REPO_ROOT/.claude/harness/models.conf"
             printf 'model  | ADJUDICATE | lead-po | %s | a claim that the contract is wrong, judged fresh\n' "$1"; } > "$mc" ;;
  esac
}
# k_story <id>   The story file, body from $KB: a spike at REVIEW on its own
# branch, with criteria and a handoff, then the body.
k_story() {
  mkdir -p "$FIX/docs/backlog/stories"
  {
    printf -- '---\nid: %s\ntitle: Fixture story\nslug: fixture\ntype: spike\nstatus: todo\nphase: REVIEW\nbranch: story/%s-fixture\n---\n\n' "$1" "$1"
    printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Handoff: RED -> GREEN\n\nthe command, the failure, the export shape.\n\n'
    cat "$KB"
  } > "$FIX/docs/backlog/stories/$1.md"
}
# k_base <id>   Commit the base copy on main, body from $KB.
k_base() {
  git -C "$FIX" checkout -q main 2>/dev/null
  k_story "$1"
  commit_all "$1 on main"
}
# k_branch <id> [models-mode]   A fresh story/<id>-fixture from main with the
# story (body from $KB) and models.conf, committed; then the run. KSID := id.
k_branch() {
  KSID="$1"
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D "story/$1-fixture" >/dev/null 2>&1
  git -C "$FIX" checkout -q -b "story/$1-fixture" 2>/dev/null
  k_story "$1"
  k_models "${2:-fable}"
  commit_all "$1 on its branch"
  run_boundaries
}

# The pasted result every ## Regressions fixture carries, for 3g.
K_RESULT='```
 x the corrected assertion, under the mutation
 1 failed, 27 passed
```'
K_REC_R1='- **Adjudicated R-1:** `fable` (resolved claude-fable-5-2), 2026-11-14, fresh dispatch: reproduced on a two-workflow fixture of its own.'
K_REC_AM1='- **Adjudicated AM-1:** `fable` (resolved claude-fable-5-2), 2026-11-14, diff review round 1, finding 2.'

# k_reg <head-line> <record-line-or-empty>   A ## Regressions section: the
# head, prose, the pasted result, then the record.
k_reg() {
  printf '## Regressions\n\n%s\n\nThe test expected one fault where the script reports two.\n\n%s\n\n' "$1" "$K_RESULT"
  [ -n "${2:-}" ] && printf '%s\n\n' "$2"
  return 0
}

# --- AC-3: a new id without a record is refused, one FAIL per id ------------
# T-110 has no copy on main: every head is new (C-3).
k_reg '### R-1 (the AC-2 count)' '' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-3: a new \`### R-1\` with no record, on a story the base has no copy of, gives exactly one FAIL naming the story, ## Regressions and R-1" \
  1 "$(k_fail Regressions R-1)"
assert_eq "HARNESS-102 AC-3: and the run exits non-zero" non-zero "$(k_rc)"
k_no_ok Regressions "HARNESS-102 AC-3: and there is no ok line for ## Regressions beside the FAIL"

{ k_reg '### R-1 (the AC-2 count)' ''; printf '### R-2 (the timeout)\n\nToo slow under coverage.\n\n%s\n' "$K_RESULT"; } > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-3: two new ids with no record give one FAIL each: R-1 once, R-2 once" \
  "1 1" "$(k_fail Regressions R-1) $(k_fail Regressions R-2)"

# R-12 is not R-1: the trailing ([^0-9]|$) of C-1, and the id inside its record.
k_reg '### R-12 (a later return)' '' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-3: a new \`### R-12\` with no record gives one FAIL for R-12 and none for R-1" \
  "1 0" "$(k_fail Regressions R-12) $(k_fail Regressions R-1)"

printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight; approved by the user.\n' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-3: a new \`- **AM-1\` in ## Amendments with no record gives exactly one FAIL naming ## Amendments and AM-1" \
  1 "$(k_fail Amendments AM-1)"
assert_eq "HARNESS-102 AC-3: and the run exits non-zero" non-zero "$(k_rc)"

# The three spellings the tree uses (C-1): `### R-1 (`, `**R-1 (`, `- **R-1 (`.
for head in '### R-1 (the count)' '**R-1 (the count).**' '- **R-1 (the count).**' '   ### R-1 (indented three)'; do
  k_reg "$head" '' > "$KB"; k_branch T-110
  assert_eq "HARNESS-102 AC-3: the head spelled \`$head\` is an entry head: one FAIL for R-1" 1 "$(k_fail Regressions R-1)"
done

# --- AC-4: a well-formed record discharges it -------------------------------
k_reg '### R-1 (the AC-2 count)' "$K_REC_R1" > "$KB"; k_branch T-110
k_ok Regressions "HARNESS-102 AC-4: a new R-1 with its \`- **Adjudicated R-1:** \`fable\` (resolved claude-fable-5-2)\` record prints the ## Regressions ok line"
assert_eq "HARNESS-102 AC-4: and no FAIL about adjudication" 0 "$(k_adj_fail)"
assert_eq "HARNESS-102 AC-4: and the spike exits 0" 0 "$(k_rc)"

{ k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"; printf '### R-2 (the timeout)\n\n%s\n\n**Adjudicated R-2:** `opus` (resolved claude-opus-5-5), 2026-11-15, PR feedback at REVIEW, item 1.\n' "$K_RESULT"; } > "$KB"; k_branch T-110 opus
assert_eq "HARNESS-102 AC-4: two ids, each with its record (the second without its leading \`- \`), are accepted: no FAIL about adjudication, exit 0" \
  "0 0" "$(k_adj_fail) $(k_rc)"

printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight; approved by the user.\n%s\n' "$K_REC_AM1" > "$KB"; k_branch T-110
k_ok Amendments "HARNESS-102 AC-4: a new AM-1 with its record prints the ## Amendments ok line"
assert_eq "HARNESS-102 AC-4: and no FAIL about adjudication, exit 0" "0 0" "$(k_adj_fail) $(k_rc)"

# Each refusal of AC-4, built from the accepted R-1 case above by changing the
# one thing it names. The accepted case is each one's twin.
k_refused() { # <what>
  assert_eq "HARNESS-102 AC-4: $1: refused, one FAIL for R-1" 1 "$(k_fail Regressions R-1)"
  assert_eq "HARNESS-102 AC-4: $1: and the run exits non-zero" non-zero "$(k_rc)"
}
k_reg '### R-1 (the AC-2 count)' "<!-- $K_REC_R1 -->" > "$KB"; k_branch T-110
k_refused "the record inside an HTML comment"
k_reg '### R-1 (the AC-2 count)' "<!--
$K_REC_R1
-->" > "$KB"; k_branch T-110
k_refused "the record on its own line inside a multi-line HTML comment"
k_reg '### R-1 (the AC-2 count)' "\`\`\`
$K_REC_R1
\`\`\`" > "$KB"; k_branch T-110
k_refused "the record inside a backtick-fenced block"
k_reg '### R-1 (the AC-2 count)' "~~~
$K_REC_R1
~~~" > "$KB"; k_branch T-110
k_refused "the record inside a tilde-fenced block"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//R-1/R-2}" > "$KB"; k_branch T-110
k_refused "the record names a different id (R-2)"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//R-1/R-12}" > "$KB"; k_branch T-110
k_refused "the record names R-12, which is not R-1"
{ k_reg '### R-1 (the AC-2 count)' ''; printf '## Amendments\n\n%s\n' "$K_REC_R1"; } > "$KB"; k_branch T-110
k_refused "the record sits in the other section (## Amendments)"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//\`fable\`/\`gpt-5\`}" > "$KB"; k_branch T-110
k_refused "the record names a model that is not opus, fable, sonnet or haiku"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1// (resolved claude-fable-5-2)/}" > "$KB"; k_branch T-110
k_refused "the record has no (resolved <name>)"
k_reg '### R-1 (the AC-2 count)' '- **Adjudicated R-1:** fable' > "$KB"; k_branch T-110
k_refused "the record's model is not backticked and it has no resolved name (PLANNED's own refused example)"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//(resolved claude-fable-5-2)/(resolved )}" > "$KB"; k_branch T-110
k_refused "the record's resolved name is empty"
k_reg '### R-1 (the AC-2 count)' "The record would read $K_REC_R1" > "$KB"; k_branch T-110
k_refused "the record words in the middle of a prose line, not at its start"

# The other direction, so the refusals above are about the record and not
# about the fixture: the fenced cases with the record ALSO written outside.
k_reg '### R-1 (the AC-2 count)' "\`\`\`
not a record
\`\`\`

$K_REC_R1" > "$KB"; k_branch T-110
k_ok Regressions "HARNESS-102 AC-4: twin: a fence before the record does not swallow the record after it: the ok line"

# Fenced and commented heads are not heads either (C-1's two exclusions).
printf '## Regressions\n\nA note about a test, with its output:\n\n```\n### R-1 (inside a fence)\n 1 failed\n```\n\n<!-- ### R-2 (inside a comment) -->\n' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-4: a head inside a fence or a comment is not an entry head: no FAIL for R-1 or R-2" \
  "0 0" "$(k_fail Regressions R-1) $(k_fail Regressions R-2)"
assert_eq "HARNESS-102 AC-5: and the section, which has new content and no head outside them, is refused as headless" \
  1 "$(k_headless Regressions R)"

# A story fresh from new-story.sh: its two template comments discharge nothing.
# Twin: the generated story, untouched apart from phase and type, gets no
# adjudication line at all.
git -C "$FIX" checkout -q main 2>/dev/null
mkdir -p "$FIX/docs/backlog/stories"; rm -f "$FIX/docs/backlog/stories/T-104.md"
( cd "$FIX" && bash scripts/new-story.sh T-104 "Template fixture" "" spike >/dev/null 2>&1 )
k_ns_branch="$(awk -F': *' '$1 == "branch" { print $2; exit }' "$FIX/docs/backlog/stories/T-104.md" 2>/dev/null)"
k_ns_branch="${k_ns_branch%% *}"
k_ns() { # [add-head]   T-104 on its branch, phase REVIEW, optionally one head
  KSID=T-104
  git -C "$FIX" checkout -q main 2>/dev/null
  git -C "$FIX" branch -D "$k_ns_branch" >/dev/null 2>&1
  git -C "$FIX" checkout -q -b "$k_ns_branch" 2>/dev/null
  mkdir -p "$FIX/docs/backlog/stories"
  awk -v add="${1:-}" '/^phase: / { print "phase: REVIEW"; next }
       { print }
       add != "" && $0 == "## Regressions" { print ""; print add }' "$K_NS_COPY" > "$FIX/docs/backlog/stories/T-104.md"
  k_models fable
  commit_all "T-104 from the template"
  run_boundaries
}
K_NS_COPY="$(mktemp 2>/dev/null || mktemp -t harness.XXXXXX)"
cp "$FIX/docs/backlog/stories/T-104.md" "$K_NS_COPY" 2>/dev/null
rm -f "$FIX/docs/backlog/stories/T-104.md"
assert_eq "HARNESS-102 AC-4: precondition: new-story.sh wrote a story with a branch and a ## Regressions heading" \
  "branch 1" "$([ -n "$k_ns_branch" ] && echo branch || echo none) $(grep -cx '## Regressions' "$K_NS_COPY" 2>/dev/null || true)"
k_ns
assert_eq "HARNESS-102 AC-4: a story fresh from new-story.sh, untouched, gets no adjudication line at all" 0 "$(k_adj)"
k_ns '- **R-1 (probe).**'
assert_eq "HARNESS-102 AC-4: the same story with one entry head added and nothing else is refused: one FAIL for R-1 - the template's own comments do not discharge it" \
  1 "$(k_fail Regressions R-1)"
rm -f "$K_NS_COPY"

# --- AC-4: an id the base copy already has is not judged ---------------------
# T-111 on main carries R-1 with no record (an entry from before this rule).
k_reg '### R-1 (from before)' '' > "$KB"; k_base T-111
{ k_reg '### R-1 (from before)' ''; printf '### R-2 (new)\n\n%s\n\n%s\n' "$K_RESULT" "${K_REC_R1//R-1/R-2}"; } > "$KB"; k_branch T-111
assert_eq "HARNESS-102 AC-4: an R-1 the base copy already has is not judged: no FAIL for R-1" 0 "$(k_fail Regressions R-1)"
k_ok Regressions "HARNESS-102 AC-4: and the new R-2, recorded, gives the ok line"
assert_eq "HARNESS-102 AC-4: and the spike exits 0" 0 "$(k_rc)"

{ k_reg '### R-1 (from before)' ''; printf '### R-2 (new)\n\n%s\n' "$K_RESULT"; } > "$KB"; k_branch T-111
assert_eq "HARNESS-102 AC-4: twin: the new R-2 without its record is refused, and the old R-1 still is not judged" \
  "1 0" "$(k_fail Regressions R-2) $(k_fail Regressions R-1)"

# Prose added under the id the base already has: not judged (C-5's stated limit).
{ k_reg '### R-1 (from before)' ''; printf 'A later note on R-1.\n'; } > "$KB"; k_branch T-111
assert_eq "HARNESS-102 AC-4: prose added under an id the base already has is not judged: no adjudication line at all, exit 0" \
  "0 0" "$(k_adj) $(k_rc)"

# The section exactly as the base has it: nothing is new (C-4 step 2).
k_reg '### R-1 (from before)' '' > "$KB"; k_branch T-111
assert_eq "HARNESS-102 AC-4: a section identical to the base copy's says nothing: no adjudication line at all, exit 0" \
  "0 0" "$(k_adj) $(k_rc)"

# --- AC-4: sections with nothing outside comments say nothing ----------------
printf '## Regressions\n\n<!-- REQUIRED if this story ever returned to RED. R-<n> heads an entry.\n     **Adjudicated R-<n>:** `fable` (resolved <name>) -->\n\n## Amendments\n\n<!-- **Adjudicated AM-<n>:** `fable` (resolved <name>) -->\n' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-4: two sections holding only comments get no adjudication line at all, neither ok nor FAIL, and exit 0" \
  "0 0" "$(k_adj) $(k_rc)"
printf '## Notes\n\nOne clean cycle.\n' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-4: a story with neither section gets no adjudication line at all, and exits 0" \
  "0 0" "$(k_adj) $(k_rc)"

# --- AC-5: new content and no head at all ------------------------------------
printf '## Regressions\n\nThe count test was corrected; probed:\n\n%s\n' "$K_RESULT" > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-5: new ## Regressions content with no entry head gives one FAIL naming ## Regressions and the head \`R-<n>\`" \
  1 "$(k_headless Regressions R)"
assert_eq "HARNESS-102 AC-5: and the run exits non-zero" non-zero "$(k_rc)"
printf '## Amendments\n\nAC-1 said v1 and says v2; approved by the PO.\n' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-5: new ## Amendments content with no entry head gives one FAIL naming ## Amendments and the head \`AM-<n>\`" \
  1 "$(k_headless Amendments AM)"
assert_eq "HARNESS-102 AC-5: and the run exits non-zero" non-zero "$(k_rc)"
# HARNESS-082's spelling carries no id, so it is headless.
printf '## Regressions\n\n### Return 1\n\nCorrected.\n\n%s\n' "$K_RESULT" > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-5: \`### Return 1\` is not an entry head: the headless FAIL" 1 "$(k_headless Regressions R)"
# Each section reads only its own letters: an AM- head in ## Regressions is not one.
printf '## Regressions\n\n### AM-1 (misfiled)\n\n%s\n' "$K_RESULT" > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-5: an \`AM-1\` head in ## Regressions is not a Regressions head: the headless FAIL, and no FAIL for AM-1" \
  "1 0" "$(k_headless Regressions R) $(k_fail Regressions AM-1)"
# Twin: the same headless content already on the base is not new.
printf '## Amendments\n\nAC-1 said v1 and says v2; approved by the PO.\n' > "$KB"; k_base T-112
printf '## Amendments\n\nAC-1 said v1 and says v2; approved by the PO.\n' > "$KB"; k_branch T-112
assert_eq "HARNESS-102 AC-5: twin: the same headless ## Amendments content already on the base is not new: no adjudication line, exit 0" \
  "0 0" "$(k_adj) $(k_rc)"

# --- AC-6: a record naming another model than the row plans: a note ---------
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//\`fable\` (resolved claude-fable-5-2)/\`sonnet\` (resolved claude-sonnet-5)}" > "$KB"; k_branch T-110 fable
k_ok Regressions "HARNESS-102 AC-6: a record naming \`sonnet\` where the ADJUDICATE row plans \`fable\` is accepted: the ok line"
assert_eq "HARNESS-102 AC-6: and no FAIL about adjudication, exit 0" "0 0" "$(k_adj_fail) $(k_rc)"
assert_eq "HARNESS-102 AC-6: and one note line naming R-1, the model recorded (sonnet) and the model planned (fable)" \
  1 "$(k_note R-1 sonnet fable)"
k_reg '### R-1 (the AC-2 count)' "$K_REC_R1" > "$KB"; k_branch T-110 opus
assert_eq "HARNESS-102 AC-6: a \`fable\` record where the row plans \`opus\` gives the note naming R-1, fable and opus" \
  1 "$(k_note R-1 fable opus)"
k_reg '### R-1 (the AC-2 count)' "$K_REC_R1" > "$KB"; k_branch T-110 fable
assert_eq "HARNESS-102 AC-6: twin: a \`fable\` record where the row plans \`fable\` gives no note" 0 "$(k_note R-1 fable fable)"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//\`fable\` (resolved claude-fable-5-2)/\`sonnet\` (resolved claude-sonnet-5)}" > "$KB"; k_branch T-110 norow
assert_eq "HARNESS-102 AC-6: with no ADJUDICATE row in models.conf there is no note, and the record is still accepted" \
  "0 0" "$(k_note R-1 sonnet fable) $(k_rc)"
k_reg '### R-1 (the AC-2 count)' "${K_REC_R1//\`fable\` (resolved claude-fable-5-2)/\`sonnet\` (resolved claude-sonnet-5)}" > "$KB"; k_branch T-110 none
assert_eq "HARNESS-102 AC-6: with no models.conf at all there is no note, and the record is still accepted" \
  "0 0" "$(k_note R-1 sonnet fable) $(k_rc)"

# --- AC-7: requested by the user, for an amendment only ---------------------
printf '## Amendments\n\n- **AM-1 (AC-2).** The user asked for eight rows.\n- **Adjudicated AM-1:** requested by the user, 2026-11-14.\n' > "$KB"; k_branch T-110
k_ok Amendments "HARNESS-102 AC-7: \`**Adjudicated AM-1:** requested by the user\` is accepted for an amendment: the ok line"
assert_eq "HARNESS-102 AC-7: and no FAIL about adjudication, exit 0" "0 0" "$(k_adj_fail) $(k_rc)"
k_reg '### R-1 (the AC-2 count)' '- **Adjudicated R-1:** requested by the user, 2026-11-14.' > "$KB"; k_branch T-110
assert_eq "HARNESS-102 AC-7: the same words for an R- entry in ## Regressions are refused: one FAIL for R-1" \
  1 "$(k_fail Regressions R-1)"
assert_eq "HARNESS-102 AC-7: and the run exits non-zero" non-zero "$(k_rc)"

# --- C-9: three entries from this tree, copied verbatim ----------------------
# The fixtures that were NOT written from this contract's reading of the
# format. Each story's ## Regressions and ## Amendments were copied byte for
# byte from this repository's story file at d686c39, are held under
# .claude/tests/fixtures/boundaries/, are pinned by the checksum assertion
# below, and are never read from docs/backlog, which a consumer does not have
# or holds a different story under the same id (HARNESS-106). None carries a
# record, so each must be refused naming its ids. The spellings: HARNESS-089
# `### R-1`, HARNESS-095 `**R-1`, HARNESS-099 `- **R-1` with a second
# `- **R-1 before side, ...` line under the same id.
# The five files, so that selftest-needed.sh maps a change to any of them to
# this suite: .claude/tests/fixtures/boundaries/HARNESS-089.md,
# .claude/tests/fixtures/boundaries/HARNESS-095.md,
# .claude/tests/fixtures/boundaries/HARNESS-099.md,
# .claude/tests/fixtures/boundaries/HARNESS-102.md,
# .claude/tests/fixtures/boundaries/.gitattributes (which keeps them byte for
# byte under a consumer's own attributes and core.autocrlf).
k_real() { # <story> -> stdout: its ## Regressions and ## Amendments, verbatim
  local f="$TESTS_DIR/fixtures/boundaries/$1.md" s
  for s in Regressions Amendments; do
    printf '## %s\n' "$s"
    awk -v h="## $s" 'index($0, h) == 1 { on = 1; next } on && /^## / { exit } on { print }' "$f"
  done
}
# k_real_reg <story> -> stdout: its ## Regressions, verbatim, for the R-3 twin
# (f) below. A function, not an inline awk with the path as its argument: the
# path is expanded when the function runs, so under k_at_decoy it is expanded
# with the decoy root (HARNESS-106 C-4).
k_real_reg() {
  awk 'index($0, "## Regressions") == 1 { on = 1 } on && /^## / && index($0, "## Regressions") != 1 { exit } on { print }' \
    "$TESTS_DIR/fixtures/boundaries/$1.md"
}
# HARNESS-106: the decoy root, a consumer's backlog. It holds no HARNESS-095,
# -099 or -102 (the first consumer's state) and a HARNESS-089 that is an
# unrelated local story with neither section (the second consumer's). Every
# reader call below runs under it, so a reader that goes back to the
# repository's own backlog fails here, upstream, as it would in a consumer.
# k_at_decoy runs one command with REPO_ROOT set to the decoy and puts it back;
# no subshell, because $out and $rc are globals (see the comment above KB=).
# Only the reader call is wrapped: k_branch reaches k_models, which reads
# models.conf under the real root and must keep doing so.
K_DECOY="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
mkdir -p "$K_DECOY/docs/backlog/stories"
printf -- '---\nid: HARNESS-089\ntitle: An unrelated local story\nphase: DONE\n---\n\n## Context\n\nA story of this project whose id happens to collide with an upstream one.\n' \
  > "$K_DECOY/docs/backlog/stories/HARNESS-089.md"
k_at_decoy() { local r="$REPO_ROOT" e; REPO_ROOT="$K_DECOY"; "$@"; e=$?; REPO_ROOT="$r"; return "$e"; }
# AC-2: the four copies are the bytes taken at d686c39, in every tree the suite
# ships to. One line per file, `<CRC> <bytes> <name>`; a missing file gives a
# line with no CRC and no size, which does not match, so nothing is skipped.
k_sums() {
  local id
  for id in HARNESS-089 HARNESS-095 HARNESS-099 HARNESS-102; do
    printf '%s %s.md\n' "$({ cksum < "$TESTS_DIR/fixtures/boundaries/$id.md"; } 2>/dev/null)" "$id"
  done
}
assert_eq "HARNESS-106 AC-2: each vendored copy under fixtures/boundaries holds the bytes taken at d686c39: its CRC, size and file name, all four" \
  "679495376 6306 HARNESS-089.md
1572516679 6026 HARNESS-095.md
2058360084 6957 HARNESS-099.md
3699688268 16374 HARNESS-102.md" "$(k_sums)"
for real in HARNESS-089 HARNESS-095 HARNESS-099; do
  k_at_decoy k_real "$real" > "$KB"; k_branch T-113
  assert_eq "HARNESS-102 C-9: $real's own ## Regressions and ## Amendments, verbatim, are refused: one FAIL for R-1, one for AM-1, no headless FAIL, non-zero" \
    "1 1 0 0 non-zero" "$(k_fail Regressions R-1) $(k_fail Amendments AM-1) $(k_headless Regressions R) $(k_headless Amendments AM) $(k_rc)"
done

# --- Return 1 (R-1, diff review 1 finding 1): a section 3k cannot read -------
# adj_scan drops everything after a comment opener that never closes, and a
# line that opens AND closes a fence on the same line toggles the fence open
# for the rest of the section. Either way an entry after that point is never
# judged, and the run says ok. The fix fails closed (C-4 step 2a, amended in
# RED): a section with new content that holds an unclosed comment opener, or
# that ends inside a fence, gets exactly one FAIL naming the story, the section
# and the word `unreadable`, and nothing else about that section - no FAIL for
# an id (the scan cannot be trusted either way), no ok line.
#
# Needles: k_unreadable counts FAIL lines naming the story, `## <sec>` and
# `unreadable`; k_fails counts every FAIL line in the run, so "exactly one"
# means one in the whole output. The opener is held in a variable only so that
# no assertion NAME below carries it: a name is pasted into the story's own
# ## Regressions, which block 3k reads.
k_unreadable() { awk -v s="$KSID" -v h="## $1" 'index($0, "FAIL  ") == 1 && index($0, s) && index($0, h) && index($0, "unreadable") { n++ } END { print n + 0 }' <<< "$out"; }
k_fails()      { awk 'index($0, "FAIL  ") == 1 { n++ } END { print n + 0 }' <<< "$out"; }
K_OPEN='<!--'
K_STRAY_C="The review quoted \`$K_OPEN\` in its finding, and nothing after it closes it."
K_STRAY_F='```bash x```'
# k_r1r2 <stray-line-or-empty> <R-2 record-or-empty>   ## Regressions: R-1 with
# its result and record, then the stray line, then a new R-2 with its result.
k_r1r2() {
  k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"
  [ -n "$1" ] && printf '%s\n\n' "$1"
  printf '### R-2 (the timeout)\n\nToo slow under coverage.\n\n%s\n' "$K_RESULT"
  [ -n "${2:-}" ] && printf '\n%s\n' "$2"
  return 0
}
k_unread_refused() { # <what> <sec> [tag, default R-1]
  local t="${3:-R-1}"
  assert_eq "HARNESS-102 $t: $1: exactly one FAIL in the run, and it names the story, ## $2 and says the section is unreadable" \
    "1 1" "$(k_fails) $(k_unreadable "$2")"
  assert_eq "HARNESS-102 $t: $1: and the run exits non-zero" non-zero "$(k_rc)"
  k_no_ok "$2" "HARNESS-102 $t: $1: and there is no ok line for ## $2"
}
k_readable() { # <what> <sec> [tag, default R-1]
  local t="${3:-R-1}"
  k_ok "$2" "HARNESS-102 $t: twin: $1: the ok line for ## $2"
  assert_eq "HARNESS-102 $t: twin: $1: no unreadable FAIL, no FAIL at all, exit 0" \
    "0 0 0" "$(k_unreadable "$2") $(k_fails) $(k_rc)"
}

# (a) An unclosed comment opener, quoted in inline code, before an unrecorded R-2.
k_r1r2 "$K_STRAY_C" '' > "$KB"; k_branch T-114
k_unread_refused "a prose line quoting an unclosed comment opener in inline code, then a new R-2 with no record" Regressions
# The reverse the review named: the record AFTER the opener is not seen, which
# today reads as "R-1 has no record" - a refusal for the wrong reason.
{ k_reg '### R-1 (the AC-2 count)' ''; printf '%s\n\n%s\n' "$K_STRAY_C" "$K_REC_R1"; } > "$KB"; k_branch T-114
k_unread_refused "an unclosed comment opener between R-1 and its record: the refusal is the unreadable one, not a missing record" Regressions
# (b) A one-line fence, opened and closed on the same line, before an unrecorded R-2.
k_r1r2 "$K_STRAY_F" '' > "$KB"; k_branch T-114
k_unread_refused "a line that opens and closes a backtick fence on the same line, then a new R-2 with no record" Regressions
# (e) An ordinary multi-line fence that is never closed: the section ends inside
# it, and the R-2 head inside it is hidden. Decided in RED: "ends inside a
# fence" is the rule, whatever opened the fence, so this is unreadable too.
{ k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"; printf '```\n 1 failed, 27 passed\n\n### R-2 (the timeout)\n\nToo slow under coverage.\n'; } > "$KB"; k_branch T-114
k_unread_refused "a multi-line fence that is never closed, so the section ends inside it, with a new R-2 head after the opener" Regressions
# (d) The same for ## Amendments.
printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight.\n%s\n\n%s\n\n- **AM-2 (AC-3).** AC-3 said one FAIL and says two.\n' "$K_REC_AM1" "$K_STRAY_C" > "$KB"; k_branch T-114
k_unread_refused "## Amendments: AM-1 recorded, a prose line quoting an unclosed comment opener, then a new AM-2 with no record" Amendments
printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight.\n%s\n\n%s\n\n- **AM-2 (AC-3).** AC-3 said one FAIL and says two.\n' "$K_REC_AM1" "$K_STRAY_F" > "$KB"; k_branch T-114
k_unread_refused "## Amendments: AM-1 recorded, a one-line fence, then a new AM-2 with no record" Amendments

# (c) Twins: the same sections with the stray line removed and R-2 recorded.
k_r1r2 '' "${K_REC_R1//R-1/R-2}" > "$KB"; k_branch T-114
k_readable "the comment and one-line-fence cases without the stray line, R-2 recorded" Regressions
# A comment opener quoted WITH its closer is readable: the rule is "unclosed".
k_r1r2 "The review quoted \`$K_OPEN x -->\` in its finding." "${K_REC_R1//R-1/R-2}" > "$KB"; k_branch T-114
k_readable "a prose line quoting a comment opener that is closed on the same line" Regressions
# A fence that is closed is readable (the existing "fence before the record"
# twin is the same claim for a fence before a record; this one ends the section).
k_r1r2 '' "${K_REC_R1//R-1/R-2}" > "$KB"; printf '\n```\n 1 failed\n```\n' >> "$KB"; k_branch T-114
k_readable "a fence that is closed as the last thing in the section" Regressions
printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight.\n%s\n\n- **AM-2 (AC-3).** AC-3 said one FAIL and says two.\n%s\n' "$K_REC_AM1" "${K_REC_AM1//AM-1/AM-2}" > "$KB"; k_branch T-114
k_readable "## Amendments without the stray line, AM-2 recorded" Amendments
# The step's position: after step 2. A section holding the opener that is
# identical to the base copy says nothing - the stories already on main are not
# re-judged by this rule.
k_r1r2 "$K_STRAY_C" '' > "$KB"; k_base T-115
k_r1r2 "$K_STRAY_C" '' > "$KB"; k_branch T-115
assert_eq "HARNESS-102 R-1: twin: an unreadable section identical to the base copy's says nothing: no unreadable FAIL, no adjudication line, exit 0" \
  "0 0 0" "$(k_unreadable Regressions) $(k_adj) $(k_rc)"

# --- Return 1 (R-2, diff review 1 finding 4): a wrapped prose line is not a head
# C-1, amended in RED: a head carries one of the prefixes `#{3,6} `, `- ` or
# `**`. A prose line that wraps to begin with an id is prose. The twin - the
# three prefixed spellings still ARE heads, and give a FAIL when unrecorded - is
# the head-spelling loop under AC-3 above, not repeated here.
{ k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"; printf 'The same defect as\nR-2 of HARNESS-094 did the same thing to a different suite.\n'; } > "$KB"; k_branch T-114
assert_eq "HARNESS-102 R-2: a prose line that wraps to begin \`R-2 of HARNESS-094\` is not an entry head: no FAIL for R-2" \
  0 "$(k_fail Regressions R-2)"
k_ok Regressions "HARNESS-102 R-2: and the section, whose only entry R-1 is recorded, gets the ok line"
assert_eq "HARNESS-102 R-2: and the run exits 0" 0 "$(k_rc)"
printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight, as\nAM-2 of HARNESS-094 also did.\n%s\n' "$K_REC_AM1" > "$KB"; k_branch T-114
assert_eq "HARNESS-102 R-2: in ## Amendments, a wrapped line beginning \`AM-2 of\` is not an entry head: no FAIL for AM-2, exit 0" \
  "0 0" "$(k_fail Amendments AM-2) $(k_rc)"

# --- Return 2 (R-3, diff review 2 finding 1): a stray PAIR hides what is between
# Step 2a judges the END of the section: an opener with no closer, an odd count
# of fence lines. A pair of stray lines balances both - two one-line fences, a
# quoted opener with a later quoted closer, a quoted opener with a later
# ordinary comment - and a new unrecorded R-2 between them is never judged:
# the run says ok. C-4, amended in RED (return 2): a section whose head-shaped
# line was removed with a comment or skipped inside a fence, and whose id is
# not also a head outside them, is unreadable too - when the section has a head
# outside them at all; with none, step 3's headless FAIL (AC-5) is the refusal,
# which the AC-5 case above ("a head inside a fence or a comment") pins.
#
# Every fixture: a recorded `### R-1`, then a new `### R-2`, the stray lines
# around it. Refused exactly as the R-1 cases are (k_unread_refused). The
# stray lines live in variables so that no assertion name carries one: the
# names are pasted into the story's own ## Regressions, which block 3k reads.
K_CLOSE='-->'
K_STRAY_CL="The closer, \`$K_CLOSE\`, is what ends a comment."
K_STRAY_CC="$K_OPEN a note left by the reviewer, closed as usual $K_CLOSE"
# k_r3 <before> <after> <R-2 record-or-empty>   ## Regressions: R-1 with its
# result and record; <before>; a new R-2 with its result; <after>; the record.
k_r3() {
  k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"
  printf '%s\n\n### R-2 (the timeout)\n\nToo slow under coverage.\n\n%s\n\n%s\n' "$1" "$K_RESULT" "$2"
  [ -n "${3:-}" ] && printf '\n%s\n' "$3"
  return 0
}
# k_r3_twin <before> <after>   The same pair with only prose between them, and
# R-2, recorded, after the pair: nothing head-shaped is hidden.
k_r3_twin() {
  k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"
  printf '%s\n\nA sentence of prose about the timeout.\n\n%s\n\n### R-2 (the timeout)\n\nToo slow under coverage.\n\n%s\n\n%s\n' "$1" "$2" "$K_RESULT" "${K_REC_R1//R-1/R-2}"
}

# (a) A one-line fence before R-2 and another after it.
k_r3 "$K_STRAY_F" "$K_STRAY_F" '' > "$KB"; k_branch T-116
k_unread_refused "a one-line fence before a new unrecorded R-2 and another after it" Regressions R-3
k_r3_twin "$K_STRAY_F" "$K_STRAY_F" > "$KB"; k_branch T-116
k_readable "two one-line fences with only prose between them, R-2 recorded after them" Regressions R-3
# (b) A prose line quoting the opener in backticks before R-2, and a later prose
# line quoting the closer in backticks.
k_r3 "$K_STRAY_C" "$K_STRAY_CL" '' > "$KB"; k_branch T-116
k_unread_refused "a prose line quoting the comment opener before a new unrecorded R-2, and a later prose line quoting the closer" Regressions R-3
k_r3_twin "$K_STRAY_C" "$K_STRAY_CL" > "$KB"; k_branch T-116
k_readable "the quoted opener and the quoted closer with only prose between them, R-2 recorded after them" Regressions R-3
# (c) The quoted opener before R-2, and a later ordinary, complete HTML comment.
k_r3 "$K_STRAY_C" "$K_STRAY_CC" '' > "$KB"; k_branch T-116
k_unread_refused "a prose line quoting the comment opener before a new unrecorded R-2, and a later ordinary complete comment" Regressions R-3
k_r3_twin "$K_STRAY_C" "$K_STRAY_CC" > "$KB"; k_branch T-116
k_readable "the quoted opener and a later ordinary comment with only prose between them, R-2 recorded after them" Regressions R-3
# (d) (a) in ## Amendments, with AM- ids.
printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight.\n%s\n\n%s\n\n- **AM-2 (AC-3).** AC-3 said one FAIL and says two.\n\n%s\n' "$K_REC_AM1" "$K_STRAY_F" "$K_STRAY_F" > "$KB"; k_branch T-116
k_unread_refused "## Amendments: AM-1 recorded, a one-line fence before a new unrecorded AM-2 and another after it" Amendments R-3
printf '## Amendments\n\n- **AM-1 (AC-2).** AC-2 said seven rows and says eight.\n%s\n\n%s\n\nA sentence of prose.\n\n%s\n\n- **AM-2 (AC-3).** AC-3 said one FAIL and says two.\n%s\n' "$K_REC_AM1" "$K_STRAY_F" "$K_STRAY_F" "${K_REC_AM1//AM-1/AM-2}" > "$KB"; k_branch T-116
k_readable "## Amendments: two one-line fences with only prose between them, AM-2 recorded after them" Amendments R-3
# (e) A legitimately fenced example holding a head-shaped line. Decided in RED:
# where its id IS also a head outside the fence, nothing is hidden and the
# section is read as usual - accepted. Where it is NOT, the fenced line is the
# same shape as (a) and is refused: the pair below differs in that one id.
k_r1r2 '' "${K_REC_R1//R-1/R-2}" > "$KB"; printf '\nThe head as the template spells it:\n\n~~~\n### R-2 (the timeout)\n~~~\n' >> "$KB"; k_branch T-116
k_readable "a closed fence holding a head-shaped line whose id is also a head outside it" Regressions R-3
k_r1r2 '' "${K_REC_R1//R-1/R-2}" > "$KB"; printf '\nThe head as the template spells it:\n\n~~~\n### R-3 (the next one)\n~~~\n' >> "$KB"; k_branch T-116
k_unread_refused "a closed fence holding a head-shaped line whose id is no head outside it" Regressions R-3
# The position of the new test: a section with NO head outside its fences and
# comments is refused by step 3 (AC-5), not as unreadable.
printf '## Regressions\n\nA note about a test, with its output:\n\n```\n### R-1 (inside a fence)\n 1 failed\n```\n\n<!-- ### R-2 (inside a comment) -->\n' > "$KB"; k_branch T-116
assert_eq "HARNESS-102 R-3: twin: heads only inside a fence and a comment, none outside: the headless FAIL and no unreadable one" \
  "1 0" "$(k_headless Regressions R) $(k_unreadable Regressions)"
# (f) This story's own ## Regressions, R-1 to R-3, verbatim, on a story the
# base has no copy of: every id is new and recorded, and its pasted output
# holds no hidden head. As for the C-9 cases, the section was copied byte for
# byte from HARNESS-102's story file at d686c39, is held under
# .claude/tests/fixtures/boundaries/, is pinned by the checksum assertion
# above, and is never read from docs/backlog, which a consumer does not have
# (HARNESS-106).
k_at_decoy k_real_reg HARNESS-102 > "$KB"; k_branch T-117
assert_eq "HARNESS-102 R-3: twin: HARNESS-102's own ## Regressions, verbatim, is not refused as unreadable and gets the ok line" \
  "0 1" "$(k_unreadable Regressions) $(grep -cxF -- "ok    ## Regressions: every new entry carries an adjudication record" <<< "$out")"

# --- HARNESS-103: the unreadable refusal says how to fix a hidden head
# Step 2a's one message names three causes, and its remedies answered the first
# two only. HARNESS-103 Contract C-1 settles one more sentence, appended after
# the kept remedy sentence; it is read out here, not redesigned. The fixture
# (C-3): a recorded R-1, a prose line, then a closed tilde fence whose one line
# is head-shaped and names an id that is no head outside it - refused today as
# unreadable (case (e) above), so what is red is the message's text.
#
# Every head-shaped line and every fence marker lives in a variable, never in
# an assertion name: a name is pasted into a story's ## Regressions or handoff,
# which block 3k reads (HARNESS-103 C-4).
K_HID='### R-3 (the next one)'
K_TILDE='~~~'
K_REMEDY="Close the comment, close the fence, or quote the opener together with its closer, or name it in words. For a hidden head: move the entry's head outside the comment or fence, or, if it is only an example, indent it four spaces or quote it inline; and write a fence's markers on lines of their own."
# k_ends_remedy   FAIL lines that END with the whole of $K_REMEDY: a fixed-string
# suffix compare, so it pins the kept sentence, the new one, their order, and
# that nothing follows them. Never a floating grep.
k_ends_remedy() { awk -v t="$K_REMEDY" 'index($0, "FAIL  ") == 1 && length($0) >= length(t) && substr($0, length($0) - length(t) + 1) == t { n++ } END { print n + 0 }' <<< "$out"; }
# AC-1: the fence holding the example head; refused, and the one FAIL ends with
# both remedy sentences. One assert_eq, so nothing in it is green on arrival.
{ k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"; printf 'The head as the template spells it:\n\n%s\n%s\n%s\n' "$K_TILDE" "$K_HID" "$K_TILDE"; } > "$KB"; k_branch T-118
assert_eq "HARNESS-103 AC-1: a closed fence holding an example head for the next id: exactly one FAIL, it says ## Regressions is unreadable, and it ends with the kept remedy sentence followed by the remedy for a hidden head" \
  "1 1 1" "$(k_fails) $(k_unreadable Regressions) $(k_ends_remedy)"
assert_eq "HARNESS-103 AC-1: and the run exits non-zero" non-zero "$(k_rc)"
# AC-2 (a): the same fence, its one line indented four spaces - not head-shaped.
{ k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"; printf 'The head as the template spells it:\n\n%s\n    %s\n%s\n' "$K_TILDE" "$K_HID" "$K_TILDE"; } > "$KB"; k_branch T-118
k_readable "the example head in the closed fence indented four spaces, as the message advises" Regressions "HARNESS-103 AC-2"
# AC-2 (b): no fence; the example head quoted in inline code mid-sentence.
{ k_reg '### R-1 (the AC-2 count)' "$K_REC_R1"; printf 'The next entry would be headed `%s` in this section, as the template spells it.\n' "$K_HID"; } > "$KB"; k_branch T-118
k_readable "the example head quoted inline in a sentence of prose with no fence, as the message advises" Regressions "HARNESS-103 AC-2"

# Put main back as this block found it, for anything appended after it.
git -C "$FIX" checkout -q main 2>/dev/null
git -C "$FIX" reset -q --hard "$k_main_before" 2>/dev/null
rm -f "$KB"
rm -rf "$K_DECOY"

# ---------------------------------------------------------------------------
describe "HARNESS-130: block 1 validates every story file in one pass, and says what it said"

# Block 1 asked each story file its five questions with a program per question
# (basename, awk, five greps, two awks, a grep against phases.conf, a grep for
# the criteria heading): 11 external processes per story file. The story makes
# it one awk over all of them. AC-1 and AC-6 are the cost, read from
# trace_script's process count - not wall clock, so the number is the same on
# CI and on a loaded host. AC-2 to AC-5 are what the block SAYS, compared WHOLE,
# line for line, against text spelled here from the story's Contract C-2 - not
# captured from the script - with the exit status asserted separately, for
# run_boundaries' reason at the top of this file.
#
# One fixture of its own, H130F, with the story files rewritten per case. A
# "block-1 run" is check-boundaries.sh against a base ref that does not exist:
# the script runs blocks 1 and 2, prints the skip note and exits with block 1's
# status. Traces go under the fixture's .claude/state, which no case commits.
H130F="$(make_project_fixture)"
git -C "$H130F" branch -M main >/dev/null 2>&1
H130_S="$H130F/docs/backlog/stories"
H130_T="$H130F/.claude/state"
H130_T2="docs/backlog/stories/T-2.md"
H130_OK="ok    story files validated"
H130_HS="ok    harness state not tracked"
H130_NOTE="  base ref 'no-such-base' not available; skipped diff checks"

# h130_stories <id>...   Exactly these well-formed stories, as story() writes them.
h130_stories() {
  local id
  rm -f "$H130_S"/*.md
  for id in "$@"; do story "$H130F" "$id" PLANNED </dev/null; done
}
# h130_rw <id> <awk program>   Story <id> as story() writes it, passed through
# the awk program: the one fault a case is about, and nothing else.
h130_rw() {
  story "$H130F" "$1" PLANNED </dev/null
  awk "$2" "$H130_S/$1.md" > "$H130_S/$1.tmp" && mv -f "$H130_S/$1.tmp" "$H130_S/$1.md"
}
# h130_run [base]   Sets $out (stdout and stderr) and $rc; base no-such-base.
h130_run() {
  out="$( cd "$H130F" && GITHUB_HEAD_REF= PR_HEAD_SHA= bash scripts/check-boundaries.sh "${1:-no-such-base}" 2>&1 )"
  rc=$?
}
# h130_whole <what> <rc> <line>...   Two claims about the run just made: its
# whole output is exactly these lines, and it exited <rc>.
h130_whole() {
  local what="$1" want_rc="$2"; shift 2
  assert_eq "$what: the whole output, line for line" "$(printf '%s\n' "$@")" "$out"
  assert_eq "$what: the exit status" "$want_rc" "$rc"
}
# h130_fault <what> <awk program> <message>...   AC-3's shape: well-formed T-1
# and T-3, T-2 through the program, a block-1 run. The output is T-2's FAIL
# lines with these messages, in this order, then the two closing lines - no
# `story files validated`, and T-1 and T-3 never named - and the exit is 1.
h130_fault() {
  local what="$1" prog="$2" m want=(); shift 2
  for m in "$@"; do want+=("FAIL  $H130_T2: $m"); done
  h130_stories T-1 T-3
  h130_rw T-2 "$prog"
  h130_run
  h130_whole "$what" 1 "${want[@]}" "$H130_HS" "$H130_NOTE"
}
# h130_trace <out-prefix> <base>   trace_script's table for one run, with the CI
# variables that pick the branch cleared, as h130_run clears them.
h130_trace() {
  ( unset GITHUB_HEAD_REF PR_HEAD_SHA; trace_script "$H130F" "$H130_T/$1" check-boundaries.sh "$2" )
}
# h130_same <what> <counts, 3 stories> <counts, 6 stories>   The two TOTALs are
# equal; on failure both tables, so the report names the command that grew.
h130_same() {
  local a b
  a="$(ext_count "$2" TOTAL)"; b="$(ext_count "$3" TOTAL)"
  if [ -n "$a" ] && [ "$a" = "$b" ]; then
    _ok "$1"
  else
    _bad "$1" "3 story files: $a processes; 6 story files: $b
by command, 3 story files:
$2
by command, 6 story files:
$3"
  fi
}
# h130_at_most <n> <counts>   "yes" when the TOTAL is at most n, else "no (<TOTAL>)".
h130_at_most() {
  local t; t="$(ext_count "$2" TOTAL)"
  if [ "$t" -le "$1" ]; then printf 'yes'; else printf 'no (%s)' "$t"; fi
}
h130_commit() {
  git -C "$H130F" add -A docs >/dev/null 2>&1
  git -C "$H130F" -c user.email=t@t -c user.name=t commit -qm "${1:-h130}" >/dev/null 2>&1
}

# AC-1. Today 38 and 71: 5 fixed (rm, dirname, mkdir, two git) + 11 per story.
h130_stories T-1 T-2 T-3
h130_c3="$(h130_trace b3 no-such-base)"
h130_stories T-1 T-2 T-3 T-4 T-5 T-6
h130_c6="$(h130_trace b6 no-such-base)"
assert_eq "HARNESS-130 AC-1 control: both traced block-1 runs got to the end of block 1 and printed '$H130_OK'" \
  "1 1" "$(grep -cxF -- "$H130_OK" "$H130_T/b3.out") $(grep -cxF -- "$H130_OK" "$H130_T/b6.out")"
h130_same "HARNESS-130 AC-1: a block-1 run spawns as many external processes over 6 story files as over 3" "$h130_c3" "$h130_c6"
assert_eq "HARNESS-130 AC-1: a block-1 run spawns at most 6 external processes (five fixed and one awk), over 3 story files and over 6" \
  "yes yes" "$(h130_at_most 6 "$h130_c3") $(h130_at_most 6 "$h130_c6")"
assert_eq "HARNESS-130 AC-1: no basename is run by a block-1 run, over 3 story files or over 6" \
  "0 0" "$(ext_count "$h130_c3" basename) $(ext_count "$h130_c6" basename)"
assert_eq "HARNESS-130 AC-1: no grep is run by a block-1 run, over 3 story files or over 6" \
  "0 0" "$(ext_count "$h130_c3" grep) $(ext_count "$h130_c6" grep)"

# AC-2. A clean tree.
h130_stories T-1 T-2 T-3
h130_run
h130_whole "HARNESS-130 AC-2: three well-formed stories validate, then the two closing lines" 0 \
  "$H130_OK" "$H130_HS" "$H130_NOTE"

# AC-3. One fault in T-2, T-1 and T-3 well formed and never named.
h130_fault "HARNESS-130 AC-3.1: a first line that is not --- gets the one missing-frontmatter line, though the file also lacks every key and the criteria heading" \
  'BEGIN { print "# T-2"; print ""; print "A story with no frontmatter."; exit }' \
  "missing YAML frontmatter"
h130_fault "HARNESS-130 AC-3.2: an empty (0-byte) story file gets the one missing-frontmatter line" \
  '0' \
  "missing YAML frontmatter"
h130_fault "HARNESS-130 AC-3.3: a story with no title: line is told the title is missing" \
  '!/^title:/' \
  "frontmatter missing 'title'"
h130_fault "HARNESS-130 AC-3.3: a story with no type: line is told the type is missing" \
  '!/^type:/' \
  "frontmatter missing 'type'"
h130_fault "HARNESS-130 AC-3.3: a story with no status: line is told the status is missing" \
  '!/^status:/' \
  "frontmatter missing 'status'"
h130_fault "HARNESS-130 AC-3.4: a story with no id: line is told the id is missing, then that an empty id does not match its filename" \
  '!/^id:/' \
  "frontmatter missing 'id'" "frontmatter id '' does not match filename 'T-2'"
h130_fault "HARNESS-130 AC-3.5: a story with no phase: line is told the phase is missing, then that the empty phase is unknown" \
  '!/^phase:/' \
  "frontmatter missing 'phase'" "unknown phase ''"
h130_fault "HARNESS-130 AC-3.6: a story whose id is not its filename is told both" \
  '/^id:/ { print "id: T-9"; next } 1' \
  "frontmatter id 'T-9' does not match filename 'T-2'"
h130_fault "HARNESS-130 AC-3.7: a story in phase BOGUS is told the phase is unknown" \
  '/^phase:/ { print "phase: BOGUS"; next } 1' \
  "unknown phase 'BOGUS'"
h130_fault "HARNESS-130 AC-3.7: a story in phase RE, a prefix of a real phase, is told the phase is unknown" \
  '/^phase:/ { print "phase: RE"; next } 1' \
  "unknown phase 'RE'"
h130_fault "HARNESS-130 AC-3.8: a story with no ## Acceptance criteria heading is told it has no such section" \
  '!/^## Acceptance criteria/' \
  "no '## Acceptance criteria' section"

# AC-4. Several faults across two files, in file order and today's check order.
h130_stories T-1
h130_rw T-2 '!/^(id|title|type|status|phase):/ && !/^## Acceptance criteria/'
h130_rw T-3 '/^phase:/ { print "phase: BOGUS"; next } 1'
h130_run
h130_whole "HARNESS-130 AC-4: T-2's five missing keys (id, title, type, status, phase), its id, phase and criteria lines, then T-3's phase, in that order" 1 \
  "FAIL  $H130_T2: frontmatter missing 'id'" \
  "FAIL  $H130_T2: frontmatter missing 'title'" \
  "FAIL  $H130_T2: frontmatter missing 'type'" \
  "FAIL  $H130_T2: frontmatter missing 'status'" \
  "FAIL  $H130_T2: frontmatter missing 'phase'" \
  "FAIL  $H130_T2: frontmatter id '' does not match filename 'T-2'" \
  "FAIL  $H130_T2: unknown phase ''" \
  "FAIL  $H130_T2: no '## Acceptance criteria' section" \
  "FAIL  docs/backlog/stories/T-3.md: unknown phase 'BOGUS'" \
  "$H130_HS" "$H130_NOTE"

# AC-5. What counts as present. Each beside AC-3.7, where a wrong phase is
# refused, so a block that accepts everything does not pass.
h130_stories T-1 T-3
h130_rw T-2 '!/^title:/ { print } END { print "title: a line in the body, below the frontmatter" }'
h130_run
h130_whole "HARNESS-130 AC-5: a title: line only in the body still counts as the title being present (the key test reads the whole file)" 0 \
  "$H130_OK" "$H130_HS" "$H130_NOTE"
h130_stories T-1 T-3
h130_rw T-2 '/^phase:/ { print "phase: RED   # a comment"; next } 1'
h130_run
h130_whole "HARNESS-130 AC-5: phase: RED with a trailing comment is accepted (the comment is stripped from the value)" 0 \
  "$H130_OK" "$H130_HS" "$H130_NOTE"
h130_stories T-1 T-3
h130_rw T-2 '!/^id:/ { print } END { print "id: T-2" }'
h130_run
h130_whole "HARNESS-130 AC-5: an id: line only in the body is not the story's id (values come from the frontmatter only)" 1 \
  "FAIL  $H130_T2: frontmatter id '' does not match filename 'T-2'" "$H130_HS" "$H130_NOTE"
h130_stories T-1 T-3
h130_rw T-2 '/^phase:/ { print "phase: R.D"; next } 1'
h130_run
h130_whole "HARNESS-130 AC-5: phase: R.D is accepted, as the regular-expression match against phases.conf accepts it today (Contract C-4)" 0 \
  "$H130_OK" "$H130_HS" "$H130_NOTE"

# Contract C-2, rule 1: a story path the awk cannot read as a file - here a
# directory named T-2.md - is reported as missing its frontmatter and the other
# files are still judged. Whatever an awk says on stderr about it differs by
# implementation (gawk warns and skips; CI's is mawk), so this pins the FAIL
# lines and the exit status, not the whole output.
h130_stories T-1 T-3
mkdir "$H130_S/T-2.md"
h130_run
rmdir "$H130_S/T-2.md"
assert_eq "HARNESS-130 C-2: a directory where a story file should be is reported as missing its frontmatter, and is the only FAIL" \
  "FAIL  $H130_T2: missing YAML frontmatter" "$(grep '^FAIL' <<< "$out")"
assert_eq "HARNESS-130 C-2: and that run exits 1" 1 "$rc"

# R-2 (diff review round 1, finding 2): block 1's one awk dying must not read
# as a clean tree. An `awk` first on PATH runs the real awk - so the record
# file is complete and every story is judged clean - and then exits 3. A
# block-1 run spawns exactly one awk (AC-1), so no other awk meets the wrapper.
# The whole output is pinned: the fail-closed line in place of `story files
# validated`, then the two closing lines, and exit 1. The wrapper lives under
# the fixture and goes with it.
h130_real_awk="$(command -v awk)"
mkdir -p "$H130_T/awk3"
printf '#!/usr/bin/env bash\n"%s" "$@"\nexit 3\n' "$h130_real_awk" > "$H130_T/awk3/awk"
chmod +x "$H130_T/awk3/awk"
h130_stories T-1 T-2 T-3
h130_path0="$PATH"
PATH="$H130_T/awk3:$PATH"
h130_run
PATH="$h130_path0"
h130_whole "HARNESS-130 R-2: when block 1's awk exits 3 after reading every story, the run says it could not validate the story files, never that they validated" 1 \
  "FAIL  could not validate the story files: awk exited 3" "$H130_HS" "$H130_NOTE"

# AC-6. The claimant lookup, on a branch whose name carries no story id. main
# holds the stories and the branch is cut from it, so the diff is empty in both
# fixtures and only the story count differs. Today 51 and 87.
h130_stories T-1 T-2 T-3
h130_commit "three stories"
git -C "$H130F" checkout -q -B bug/none main 2>/dev/null
h130_a3="$(h130_trace a3 main)"
git -C "$H130F" checkout -q main 2>/dev/null
h130_stories T-1 T-2 T-3 T-4 T-5 T-6
h130_commit "six stories"
git -C "$H130F" checkout -q -B bug/none main 2>/dev/null
h130_a6="$(h130_trace a6 main)"
h130_same "HARNESS-130 AC-6: looking for the story that claims the branch spawns as many external processes over 6 story files as over 3" "$h130_a3" "$h130_a6"
assert_eq "HARNESS-130 AC-6: both runs say no story claims branch 'bug/none'" \
  "1 1" "$(grep -cxF -- "  no story claims branch 'bug/none'; the story checks below did not run" "$H130_T/a3.out") $(grep -cxF -- "  no story claims branch 'bug/none'; the story checks below did not run" "$H130_T/a6.out")"
git -C "$H130F" checkout -q main 2>/dev/null
h130_stories T-2 T-3
h130_rw T-1 '/^phase:/ { print "phase: REVIEW"; next } /^branch:/ { print "branch: bug/none"; next } 1'
h130_commit "T-1 claims bug/none"
git -C "$H130F" checkout -q -B bug/none main 2>/dev/null
h130_run main
assert_eq "HARNESS-130 AC-6: a branch claimed by one story's branch: goes on to that story's checks" \
  1 "$(grep -cxF -- "ok    story T-1 is in REVIEW" <<< "$out")"
git -C "$H130F" checkout -q main 2>/dev/null
h130_stories T-3
h130_rw T-1 '/^phase:/ { print "phase: REVIEW"; next } /^branch:/ { print "branch: bug/none"; next } 1'
h130_rw T-2 '/^branch:/ { print "branch: bug/none"; next } 1'
h130_commit "T-1 and T-2 claim bug/none"
git -C "$H130F" checkout -q -B bug/none main 2>/dev/null
h130_run main
assert_eq "HARNESS-130 AC-6: a branch claimed by two stories is refused with both ids, in file order" \
  1 "$(grep -cxF -- "FAIL  branch 'bug/none' is claimed by more than one story (T-1 T-2). One branch, one story: fix the frontmatter of whichever is wrong." <<< "$out")"
assert_eq "HARNESS-130 AC-6: and that run exits non-zero" \
  non-zero "$([ "$rc" -ne 0 ] && printf non-zero || printf '%s' "$rc")"
rm -rf "$H130F"

# ---------------------------------------------------------------------------
# HARNESS-185. Every check on the diff asks what a path is, and paths.conf
# answers. With its `manifest` rules cut off, a RED commit that adds a production
# dependency was not named, and the diff was called `ok`. A damaged file - no
# `test` rule, or not the rule `docs | **/*.md` - now ends the run with one line.
#
# EACH HALF DECIDES ALONE ONCE: `notest` still holds the docs rule, `nomanifest`
# every `test` rule. The damage is in the checkout, beside the commit. This
# fixture's run fails for want of a gate record too, so the status alone would
# say nothing: it stands in one value with the last line.
#
# The files are made from this repository's own by what its lines say, never by
# number. `moved` is its file in the older layout: the `manifest` rules directly
# below the last `test` rule, the docs rule last. A project that takes this suite
# may hold them in either order, and in this order the cut before `manifest`
# leaves every `test` rule standing.
H185_WHY='.claude/harness/paths.conf is missing, empty, cut short or unreadable: it must hold a `test` rule and the rule `docs | **/*.md`'
H185_F="$FIX/.git/h185"   # goes with the fixture, and git does not look there
h185_make() {
  mkdir -p "$H185_F" && (
    cd "$H185_F" || exit 1
    tr -d '\r' < "$REPO_ROOT/.claude/harness/paths.conf" > whole
    awk '{ k = $0; gsub(/[ \t]/, "", k) }
      k == "docs|**/*.md" { next }
      /^[ \t]*manifest[ \t]*\|/ { m = m $0 "\n"; next }
      { l[++n] = $0 } /^[ \t]*test[ \t]*\|/ { t = n }
      END { for (i = 1; i <= n; i++) { print l[i]; if (i == t) printf "%s", m }
            print "docs | **/*.md" }' whole > moved
    : > zero
    awk '!/^[ \t]*test[ \t]*\|/' moved > notest
    awk '/^[ \t]*manifest[ \t]*\|/ { exit } { print }' moved > nomanifest
  )
}
# h185_facts <name>...   How many of `moved`'s rules each file still holds, by a
# parser of the test's own.
h185_facts() {
  local n
  for n in "$@"; do
    printf '%s: %s\n' "$n" "$(LC_ALL=C awk -F'|' '
      function w(k) { return (!c[k] ? "no " : c[k] == a[k] ? "every " : "some ") k }
      FNR == 1 { part++ }
      /^[ \t]*(#|$)/ || NF < 2 { next }
      { k = $1; g = $2; gsub(/[ \t]/, "", k); gsub(/[ \t]/, "", g) }
      part == 1 { a[k]++; next }
      { c[k]++; if (k == "docs" && g == "**/*.md") d = 1 }
      END { printf "%s, %s, docs rule %s", w("test"), w("manifest"), (d ? "there" : "gone") }' \
      "$H185_F/moved" "$H185_F/$n")"
  done
}
# h185_put <name, or missing> <root>   Puts that file in place as <root>'s
# paths.conf, and says so loudly if it could not.
h185_put() {
  local to="$2/.claude/harness/paths.conf"
  rm -f "$to"
  if [ "$1" = missing ]; then [ ! -e "$to" ]
  else cp "$H185_F/$1" "$to" && cmp -s "$H185_F/$1" "$to"; fi \
    || _bad "HARNESS-185 premise: the $1 paths.conf is in place" "it is not, at $to"
}
H185_FACTS='zero: no test, no manifest, docs rule gone
notest: no test, every manifest, docs rule there
nomanifest: every test, no manifest, docs rule gone'
h185_make
# h185_run <file, or missing>   Stdout in $out, stderr in $err, status in $rc.
h185_run() {
  h185_put "$1" "$FIX"
  ( cd "$FIX" && GITHUB_HEAD_REF= PR_HEAD_SHA= bash scripts/check-boundaries.sh main ) \
    > "$H185_F/out" 2> "$H185_F/err" < /dev/null
  rc=$?
  out="$(cat "$H185_F/out")"; err="$(cat "$H185_F/err")"
}

describe "HARNESS-185 premise: the made files, and a commit the check refuses"

assert_eq "HARNESS-185 premise: the damaged files, each short of the docs rule or of every test rule" \
  "$H185_FACTS" "$(h185_facts zero notest nomanifest)"
git -C "$FIX" checkout -q -f main 2>/dev/null
printf '{\n  "name": "fixture",\n  "dependencies": {\n    "left-pad": "1.0.0"\n  },\n  "devDependencies": {\n  }\n}\n' > "$FIX/package.json"
commit_all "HARNESS-185: one production dependency"
manifest_story RED package.json '{
  "name": "fixture",
  "dependencies": {
    "left-pad": "1.0.0",
    "right-pad": "1.0.0"
  },
  "devDependencies": {
  }
}
'
H185_SHA="$(git -C "$FIX" rev-parse --short HEAD~1)"
h185_run moved
assert_eq "HARNESS-185 premise: with a whole paths.conf the run exits 1 and names the commit that added the dependency, once" \
  "exit 1, 1 line" "exit $rc, $(awk -v s="FAIL  story T-1: commit $H185_SHA changed 'package.json' outside the test-dependency block" \
    'index($0, s) == 1 { n++ } END { print n + 0 }' <<< "$out") line"

describe "HARNESS-185 AC-2: with a damaged paths.conf the run stops at the diff, and says why"

while IFS='|' read -r _n _what; do
  h185_run "$_n"
  assert_eq "HARNESS-185 AC-2: $_what: exit 1, nothing on stderr, and the last line gives the reason" \
    "exit 1, stderr [], last line:
FAIL  cannot judge the diff: $H185_WHY" \
    "exit $rc, stderr [$err], last line:
$(awk '{ l = $0 } END { print l }' "$H185_F/out")"
  assert_eq "HARNESS-185 AC-2: $_what: that is the run's one FAIL line, so nothing was judged by wrong categories" \
    "FAIL  cannot judge the diff: $H185_WHY" "$(awk '/^FAIL/' "$H185_F/out")"
done <<'EOF_KINDS'
missing|the file missing
zero|zero bytes
notest|without its test rules
nomanifest|cut before the first manifest rule
EOF_KINDS
git -C "$FIX" checkout -q -f main 2>/dev/null

# ---------------------------------------------------------------------------
# HARNESS-187. A branch named `quick/...` that no story claims carries a small
# fix without a story, so check-boundaries.sh holds it to four rules of its own:
# 20 counted lines, an allow-list of paths, no suppression, and the evidence in
# a commit message. Any other branch is judged as it was.
#
# A run is read whole: qk_verdict prints the exit status, each finding the case
# names that some FAIL line carries, and every FAIL line that carries none of
# them. So a case fails when the finding is missing, when the run exits the
# wrong way, and when some other rule is what refused it. The words of a line
# are free; what it names is not.
#
# qk-base is main as the branches are cut from it, and main moves on after, by
# 30 lines in a refused file: a diff against main's tip instead of the merge
# base fails every case here that should pass. Both of those commits carry
# evidence, which is not the branch's own.
QK_M="$FIX/.git/qk-msg"   # goes with the fixture, and git does not look there
QK_NONE='No behaviour change: only comments moved.'
# In two pieces: written whole, the path would select this suite for every story that
# raises a floor, and selftest-needed.test.sh pins which suites name it.
QK_FLOORS=.claude/tests/"floors.conf"
QK_SCRIPTS='plan new-story story procedure tidy task dev doctor host-load run-status refresh-harness'

# qk_add <n> <path>...   Appends n comment lines to each.
qk_add() {
  local n="$1" p; shift
  for p in "$@"; do
    mkdir -p "$(dirname "$FIX/$p")"
    awk -v n="$n" 'BEGIN { while (n-- > 0) print "# quick" }' >> "$FIX/$p"
  done
}
# qk_empty <path>...   Creates each with nothing in it: a changed path of no lines.
qk_empty() { local p; for p in "$@"; do mkdir -p "$(dirname "$FIX/$p")"; : > "$FIX/$p"; done; }
qk_commit() { # [--amend]   the message on stdin
  cat > "$QK_M"
  git -C "$FIX" add -A >/dev/null 2>&1
  git -C "$FIX" -c user.email=t@t -c user.name=t commit -q "$@" -F "$QK_M" >/dev/null 2>&1
}
qk_cut() { git -C "$FIX" checkout -q -f -B "$1" qk-base 2>/dev/null; } # <branch>
qk_bump() { printf '2 (2000-01-02)\n' > "$FIX/.claude/harness/VERSION"; }

# qk_lines <prefix> <finding>...   Of $out's lines that begin <prefix>: `names
# <finding>` for each finding one line carries, then `other <line>` for each line
# that carries none. A finding is words joined by `|`, all on one line; a word
# counts only whole, so `21` is not in `210`, nor `src/a.ts` in `src/a.ts.bak`.
qk_lines() {
  local pre="$1"; shift
  QK_PRE="$pre" QK_WANT="$(printf '%s\n' "$@")" awk '
    function has(l, w,   at, i, b, a) {
      at = 1
      while ((i = index(substr(l, at), w)) > 0) {
        i += at - 1; b = (i > 1) ? substr(l, i - 1, 1) : " "; a = substr(l, i + length(w), 2)
        if (b !~ /[A-Za-z0-9_.\/-]/ && a !~ /^([A-Za-z0-9_\/-]|\.[A-Za-z0-9])/) return 1
        at = i + 1
      }
      return 0
    }
    BEGIN { n = split(ENVIRON["QK_WANT"], want, "\n"); pre = ENVIRON["QK_PRE"] }
    index($0, pre) == 1 {
      l = substr($0, length(pre) + 1); hit = 0
      for (i = 1; i <= n; i++) {
        if (want[i] == "") continue
        k = split(want[i], w, "|"); all = 1
        for (j = 1; j <= k; j++) if (!has(l, w[j])) all = 0
        if (all) { got[i] = 1; hit = 1 }
      }
      if (!hit) other = other "other " l "\n"
    }
    END { for (i = 1; i <= n; i++) if (got[i]) print "names " want[i]; printf "%s", other }' <<< "$out"
}
# qk_refused <what> <finding>...   Exits non-zero, each finding on a FAIL line,
# and no FAIL line about anything else.  qk_passes <what>   Exit 0, no FAIL line.
qk_refused() {
  local what="$1"; shift
  run_boundaries
  assert_eq "$what" "$(printf 'exit non-zero'; printf '\nnames %s' "$@")" \
    "$([ "$rc" -eq 0 ] && printf 'exit 0\n' || printf 'exit non-zero\n'; qk_lines 'FAIL  ' "$@")"
}
qk_passes() {
  run_boundaries
  assert_eq "$1" "exit 0" "$(printf 'exit %s\n' "$rc"; qk_lines 'FAIL  ')"
}

git -C "$FIX" checkout -q -f main 2>/dev/null
qk_add 1 .claude/agents/qk.md .claude/commands/qk.md .claude/skills/qk/SKILL.md \
  .claude/tests/qk.test.sh "$QK_FLOORS" .claude/settings.json \
  docs/wiki/qk.md docs/backlog/epics/QK.md docs/backlog/follow-ups.md README.md Dockerfile package.json
printf 'gone\nas well\n' > "$FIX/src/qk-gone.ts"
printf 'one hook\nof two lines\n' > "$FIX/.claude/hooks/qk-moved.sh"
printf 'test("old", () => {})\n' > "$FIX/tests/qk-old.test.ts"
printf 'an old suite\n' > "$FIX/.claude/tests/qk-old.test.sh"
qk_commit <<< "quick base

$QK_NONE"
git -C "$FIX" branch -f qk-base main
qk_add 30 scripts/gates.sh
qk_commit <<< "main moved on

$QK_NONE"

describe "HARNESS-187 AC-1, AC-2: a small change passes on a quick branch, 20 counted lines at most"

# 17 counted: one line in each of 4 prompts and 11 scripts, and 2 deleted from
# src/. Not counted: VERSION, 200 lines of tests and 200 of documents, a binary
# document. The suppression of the first commit is gone by the second; those
# left are in a test. Two files named almost like settings are source.
qk_cut quick/small
qk_bump
qk_add 1 .claude/agents/qk.md .claude/commands/qk.md .claude/skills/qk/SKILL.md .claude/harness/procedure.md
for _s in $QK_SCRIPTS; do qk_add 1 "scripts/$_s.sh"; done
rm -f "$FIX/src/qk-gone.ts"
qk_empty src/qk-config.ts src/settings.json
qk_add 100 .claude/tests/qk.test.sh tests/main.test.ts
printf 'f() // @ts-ignore\n// @ts-ignore\n' >> "$FIX/tests/main.test.ts"
qk_add 50 docs/wiki/qk.md docs/backlog/epics/QK.md docs/backlog/follow-ups.md README.md
printf 'a\000b' > "$FIX/docs/wiki/qk.png"
printf 'f() // eslint-disable-line no-console\n' >> "$FIX/src/main.ts"
qk_commit <<< "a small fix"
git -C "$FIX" checkout -q qk-base -- src/main.ts 2>/dev/null
qk_commit <<< "without the directive

$QK_NONE"
run_boundaries
assert_eq "HARNESS-187 AC-1: a quick branch that keeps every rule exits 0, and one ok line gives its 17 counted lines and the limit of 20" \
  "exit 0
1 such line" \
  "$(printf 'exit %s\n' "$rc"; qk_lines 'FAIL  '
     awk '/^ok / && /(^|[^0-9])17([^0-9]|$)/ && /(^|[^0-9])20([^0-9]|$)/ { n++ } END { print n + 0, "such line" }' <<< "$out")"

printf 'export const x = 2\nexport const y = 2\n' > "$FIX/src/main.ts"
qk_commit <<< "three more"
qk_passes "HARNESS-187 AC-2: exactly 20 counted lines pass, 200 in tests and 200 in documents beside them"
printf 'a\000b' > "$FIX/src/qk.bin"
qk_commit <<< "a binary file"
qk_refused "HARNESS-187 AC-2: a counted file git cannot count is refused by name" "src/qk.bin"
git -C "$FIX" reset -q --hard HEAD~1 2>/dev/null
qk_add 1 src/main.ts
qk_commit <<< "one more"
qk_refused "HARNESS-187 AC-2: 21 counted lines are refused, the line naming 21 and 20" "21|20"

describe "HARNESS-187 AC-3: a path the list does not allow is refused by name"

# One branch, every refused path, few lines: the run has to name each. The files
# added are empty, so the limit has nothing to say. The moved hook is refused
# under its old name; its new one is a document.
QK_EDITED=(.claude/hooks/phase-guard.sh scripts/gates.sh .claude/settings.json \
  .claude/harness/paths.conf "$QK_FLOORS" Dockerfile package.json)
QK_ADDED=(.github/workflows/qk.yml scripts/qk-gate.sh CODEOWNERS Cargo.lock vendor/qk.js \
  eslint.config.js vitest.config.ts ruff.toml tests/qk.ini setup.cfg poetry.lock biome.jsonc \
  app/package.json app/Makefile app/justfile .eslintrc.json src/.qk/a.ts)
QK_GONE=(.claude/hooks/qk-moved.sh tests/qk-old.test.ts .claude/tests/qk-old.test.sh)
qk_cut quick/paths
qk_bump
qk_add 1 "${QK_EDITED[@]}"
qk_empty "${QK_ADDED[@]}"
git -C "$FIX" mv .claude/hooks/qk-moved.sh docs/wiki/qk-moved.md
rm -f "$FIX/tests/qk-old.test.ts" "$FIX/.claude/tests/qk-old.test.sh"
story "$FIX" T-9 PLANNED </dev/null
qk_commit <<< "many paths

$QK_NONE"
qk_refused "HARNESS-187 AC-3: the phase lock, gate scripts, settings, workflows, a story, manifests, tool settings, a moved hook and two deleted tests are each refused by name" \
  "${QK_EDITED[@]}" "${QK_ADDED[@]}" "${QK_GONE[@]}" docs/backlog/stories/T-9.md

describe "HARNESS-187 AC-4, AC-5: no suppression, and the evidence is in a commit message"

qk_cut quick/silenced
printf 'f() // eslint-disable-line no-console\n' >> "$FIX/src/main.ts"
printf 'try {\n  f()\n} catch (e) {\n}\n' > "$FIX/src/qk.ts"
qk_add 1 tests/main.test.ts
qk_commit <<'EOF'
silence the tool

Seen to fail: main.test.ts, "f is called".

```
 1 failed, 3 passed
```
EOF
qk_refused "HARNESS-187 AC-4: a directive, and a two-line empty handler, added to source are each refused by path and rule id" \
  "src/main.ts|eslint-disable" "src/qk.ts|empty-handler"

# One branch, its last message rewritten per case. The commit before it holds an
# output block and no evidence line, so messages read as one text would pass the
# second case. Its test is the harness's own, which paths.conf calls `harness`.
QK_SAY='Seen to fail:|No behaviour change:'
qk_cut quick/evidence
qk_bump
qk_add 1 scripts/task.sh .claude/tests/qk.test.sh
qk_commit <<'EOF'
the fix

    1 failed, 3 passed
EOF
qk_add 1 scripts/task.sh
qk_commit <<< "the rest of it"
qk_refused "HARNESS-187 AC-5: no evidence in any message is refused, saying both lines that would do" "$QK_SAY"
qk_commit --amend <<< "the rest of it

Seen to fail: the qk suite."
qk_refused "HARNESS-187 AC-5: a Seen to fail: line with no output block in its own message is refused" "$QK_SAY"
qk_commit --amend <<'EOF'
the rest of it

    1 failed, 3 passed

Seen to fail: the qk suite.
EOF
qk_refused "HARNESS-187 AC-5: an output block above the Seen to fail: line is not under it" "$QK_SAY"
qk_commit --amend <<'EOF'
the rest of it

I say No behaviour change: in the middle of a line.
No behaviour change:
EOF
qk_refused "HARNESS-187 AC-5: No behaviour change: with no reason, or not at the start of a line, is refused" "$QK_SAY"
qk_commit --amend <<'EOF'
the rest of it

Seen to fail: the qk suite.

    1 failed, 3 passed
EOF
qk_passes "HARNESS-187 AC-5: a Seen to fail: line with an output block under it passes, a harness suite being the test changed"

qk_cut quick/no-test
qk_bump
qk_add 1 scripts/task.sh
qk_commit <<'EOF'
a fix with no test

Seen to fail: nothing that is in the diff.

    1 failed, 3 passed
EOF
qk_refused "HARNESS-187 AC-5: Seen to fail: on a branch that changes no test file is refused" "No behaviour change:"

qk_cut quick/words
qk_add 1 README.md docs/wiki/qk.md
qk_commit <<< "words only"
qk_passes "HARNESS-187 AC-5: a branch that changes only documents needs no evidence"

describe "HARNESS-187 AC-6: every other branch is judged as it was"

# Each breaks all four rules and carries no evidence.
qk_break() {
  qk_bump
  qk_add 500 scripts/gates.sh
  printf 'f() // eslint-disable-line no-console\n' >> "$FIX/src/main.ts"
  rm -f "$FIX/tests/qk-old.test.ts"
}
qk_cut harness/quick/x
qk_break
qk_commit <<< "a harness round"
qk_passes "HARNESS-187 AC-6: a 500-line change to gates.sh, a suppression and a deleted test, with no evidence, pass on harness/quick/x"
# A spike, because its checks ask for no gate record: the run is clean today.
qk_cut quick/claimed
qk_break
mkdir -p "$FIX/docs/backlog/stories"
printf -- '---\nid: T-9\ntitle: Fixture\ntype: spike\nstatus: todo\nphase: REVIEW\nbranch: quick/claimed\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n' \
  > "$FIX/docs/backlog/stories/T-9.md"
qk_commit <<< "a story on a branch of that name"
qk_passes "HARNESS-187 AC-6: the same change on a quick/ branch a story claims is judged by that story's checks alone"
git -C "$FIX" checkout -q -f main 2>/dev/null

describe "HARNESS-187 return 1: an earlier failure is kept, a name git has to quote and a submodule are refused"

# The quick rules pass here, so only block 3a's refusal is left to say no.
qk_cut quick/untested
qk_add 1 src/main.ts
qk_commit <<< "source alone

$QK_NONE"
qk_refused "HARNESS-187 C-1: source changed with no test change is refused on a quick branch too, and by nothing else" \
  "1 source file(s) changed with no test changes"

# Put in the index alone: NTFS cannot hold the name. So no `add -A`, which would
# drop it again, and the branch is left by a forced checkout.
qk_cut quick/quoted
qk_add 1 tests/main.test.ts
git -C "$FIX" add tests/main.test.ts >/dev/null 2>&1
_blob="$(printf 'f() // eslint-disable-line no-console\n' | git -C "$FIX" hash-object -w --stdin)"
git -C "$FIX" -c core.protectNTFS=false update-index --add --cacheinfo "100644,$_blob,src/a\"b.ts"
git -C "$FIX" -c core.protectNTFS=false -c user.email=t@t -c user.name=t commit -q -m "a quote in the name" -m "$QK_NONE" >/dev/null 2>&1
qk_refused "HARNESS-187 AC-3: a name git has to quote, which the suppression rule cannot read, is refused by name" 'src/a\"b.ts'
git -C "$FIX" -c core.protectNTFS=false checkout -q -f main 2>/dev/null

# `ignore = all` keeps a submodule out of a plain `git diff`. It is on main before
# the branch is cut. Its directory stays empty, as in a clone without submodules,
# and `add -A` then leaves the entry as it is. Last, because main changes.
# qk_gitlink <40 hex>   The commit lib/engine points at.
qk_gitlink() { git -C "$FIX" update-index --add --cacheinfo "160000,$1,lib/engine"; }
mkdir -p "$FIX/lib/engine"
printf '[submodule "engine"]\n\tpath = lib/engine\n\turl = https://example.invalid/engine\n\tignore = all\n' > "$FIX/.gitmodules"
qk_gitlink 1111111111111111111111111111111111111111
qk_commit <<< "a submodule"
git -C "$FIX" branch -f qk-base main
qk_cut quick/submodule
qk_gitlink 2222222222222222222222222222222222222222
qk_add 1 tests/main.test.ts
qk_commit <<< "move the submodule

$QK_NONE"
qk_refused "HARNESS-187 AC-3: a submodule moved to another commit is refused by name, where its ignore setting hides it" "lib/engine"
git -C "$FIX" checkout -q -f main 2>/dev/null

assert_eq "HARNESS-107 AC-4: the exit trap in force at the end of the suite removes every temp path the suite makes" \
  "trap -- 'rm -rf \"\$FIX\" \"\${KB:-}\" \"\${K_NS_COPY:-}\" \"\${K_DECOY:-}\" \"\${H130F:-}\"' EXIT" "$(trap -p EXIT)"

summary "boundaries"
