#!/usr/bin/env bash
# Tests for scripts/phase.sh and the story frontmatter readers in lib.sh.
#
# phase.sh is the only supported way to change phase, so the checks it makes -
# unmet dependencies, the wrong branch - are load-bearing: an agent that gets
# past them starts writing code under a lock that says something untrue.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_project_fixture)"
trap 'rm -rf "$FIX"' EXIT

export CLAUDE_PROJECT_DIR="$FIX"
. "$REPO_ROOT/.claude/hooks/lib.sh"

phase() { ( cd "$FIX" && bash scripts/phase.sh "$@" 2>&1 ); }
new_story() { ( cd "$FIX" && bash scripts/new-story.sh "$@" 2>&1 ); }
sfile() { printf '%s/docs/backlog/stories/%s.md' "$FIX" "$1"; }

# ---------------------------------------------------------------------------
describe "frontmatter readers"

story "$FIX" T-9 PLANNED <<'EOF'
depends_on: [T-7, T-8]
required_gates: [integration]
EOF

assert_eq "a scalar"            "T-9"       "$(frontmatter_value "$(sfile T-9)" id)"
assert_eq "a phase"             "PLANNED"   "$(frontmatter_value "$(sfile T-9)" phase)"
assert_eq "an inline list"      "T-7 T-8 "  "$(frontmatter_list "$(sfile T-9)" depends_on | tr '\n' ' ')"
assert_eq "a one-element list"  "integration " "$(frontmatter_list "$(sfile T-9)" required_gates | tr '\n' ' ')"
assert_eq "a key that is absent" ""         "$(frontmatter_list "$(sfile T-9)" nope)"

# The block form, which YAML allows and an agent may well write by hand.
cat > "$(sfile T-10)" <<'EOF'
---
id: T-10
title: Block form
type: feature
status: todo
phase: PLANNED
depends_on:
  - T-7
  - T-8
---

## Acceptance criteria
EOF
assert_eq "a block list" "T-7 T-8 " "$(frontmatter_list "$(sfile T-10)" depends_on | tr '\n' ' ')"

# ---------------------------------------------------------------------------
describe "new-story.sh writes a story the harness can read"

out="$(new_story T-11 "A hex grid renders" EPIC-1 feature)"
assert_contains "it says where it went" "docs/backlog/stories/T-11.md" "$out"
assert_eq "id"       "T-11"                    "$(frontmatter_value "$(sfile T-11)" id)"
assert_eq "phase"    "PLANNED"                 "$(frontmatter_value "$(sfile T-11)" phase)"
assert_eq "branch"   "story/T-11-a-hex-grid-renders" "$(frontmatter_value "$(sfile T-11)" branch)"
assert_eq "required_gates starts empty" "" "$(frontmatter_list "$(sfile T-11)" required_gates | tr -d ' ')"

# ---------------------------------------------------------------------------
describe "phase.sh set: the branch has to match"

out="$(phase set T-11 RED)"
assert_contains "it refuses on the wrong branch" "belongs on" "$out"
assert_eq "and the story did not move" "PLANNED" "$(frontmatter_value "$(sfile T-11)" phase)"

git -C "$FIX" checkout -q -b story/T-11-a-hex-grid-renders
out="$(phase set T-11 RED)"
assert_contains "on the right branch it moves" "T-11 -> RED" "$out"

# A phase name that merely regex-matches a row is not a phase. `GREEN.` was
# accepted, written to the state file, and phase_allows - finding no such row
# - fell back to "unknown phase, do not block": the lock off, by typo.
out="$(phase set T-11 'GREEN.')"
assert_contains "a regex-matching phase name is refused" "unknown phase" "$out"
assert_eq "and the story did not move" "RED" "$(frontmatter_value "$(sfile T-11)" phase)"
assert_eq "frontmatter phase"  "RED"         "$(frontmatter_value "$(sfile T-11)" phase)"
assert_eq "frontmatter status" "in-progress" "$(frontmatter_value "$(sfile T-11)" status)"
assert_contains "and the hooks can see it" "PHASE=RED" "$(cat "$FIX/.claude/state/current-story.env")"

# `GREEN.` is KEPT, and it is also not the input that discriminates. As an awk
# regex it requires a sixth character, so it fails to match the row `GREEN`
# under `~` exactly as it does under `==` - the control for the defect cannot
# tell the fixed implementation from the broken one. A test named for the
# property it checks, using an input that cannot fail, is what this replaces.
#
# The inputs that DO discriminate are the ones where the typo is a prefix or a
# substring of a real phase. `cmd_set` uppercases its argument, so a fat-fingered
# `gree` arrives here as `GREE`.
for bad in GREE RE D; do
  out="$(phase set T-11 "$bad")"
  assert_contains "a phase name that is a prefix of a real one is refused: $bad" "unknown phase" "$out"
done
# And the metacharacter that matches every row at once.
out="$(phase set T-11 '.')"
assert_contains "so is a regex metacharacter matching any row" "unknown phase" "$out"

# Refusing is only half of it: nothing may have moved. A refusal that had
# already written the state file would leave the guard reading a phase the
# story does not claim.
assert_eq "and after all of them the story is still RED" "RED" "$(frontmatter_value "$(sfile T-11)" phase)"
assert_contains "and so is the state the hooks read" "PHASE=RED" "$(cat "$FIX/.claude/state/current-story.env")"

# --- the branch frontmatter, which is what check-boundaries reads ------------
#
# `check-boundaries.sh` finds the story that CLAIMS a branch by reading this
# key; with no claimant it skips eight checks and says so. new-story.sh writes
# it too, so on the common path this write is redundant - it is load-bearing for
# a story file written or edited by hand, and for one whose branch changed,
# which is exactly the file this fixture builds.
git -C "$FIX" checkout -q -b story/T-12-nobranch 2>/dev/null
mkdir -p "$FIX/docs/backlog/stories"
{
  printf -- '---\nid: T-12\ntitle: No branch key\nslug: nobranch\ntype: feature\nstatus: todo\nphase: PLANNED\n---\n\n'
  printf -- '## Acceptance criteria\n\n- **AC-1** - it works.\n'
} > "$FIX/docs/backlog/stories/T-12.md"
out="$(phase set T-12 RED)"
assert_contains "a story file with no branch: key still moves" "T-12 -> RED" "$out"
fm_branch="$(frontmatter_value "$FIX/docs/backlog/stories/T-12.md" branch)"
state_branch="$(sed -nE 's/^BRANCH=//p' "$FIX/.claude/state/current-story.env" | head -1)"
assert_eq "and the branch key is written into the frontmatter" "story/T-12-nobranch" "$fm_branch"
assert_eq "matching the branch the hooks were told about" "$state_branch" "$fm_branch"

# ---------------------------------------------------------------------------
describe "phase.sh set: dependencies have to be DONE"

story "$FIX" T-12 PLANNED <<'EOF'
depends_on: [T-11]
EOF
git -C "$FIX" checkout -q -b story/T-12-fixture
out="$(phase set T-12 RED)"
assert_contains "it refuses"        "depends on stories that are not DONE" "$out"
assert_contains "and names the one" "T-11" "$out"

out="$(phase set T-12 RED --force)"
assert_contains "--force says what it overrode" "warning: --force overrides unmet dependencies" "$out"
assert_eq "and moves the story" "RED" "$(frontmatter_value "$(sfile T-12)" phase)"

phase set T-11 DONE >/dev/null
git -C "$FIX" checkout -q story/T-12-fixture
out="$(phase set T-12 GREEN)"
assert_contains "with the dependency DONE it just moves" "T-12 -> GREEN" "$out"

phase clear >/dev/null

# ---------------------------------------------------------------------------
describe "phase.sh set <id> DONE ends with the plan.sh after report (HARNESS-018 AC-6)"

# Closing a story is the moment the next one is chosen, so the report that
# answers "what next, with which command, and what can run alongside it" is
# printed by the command that closes it, rather than reconstructed by hand.
#
# THE SUFFIX IS COMPARED WHOLE: the output must END with exactly what
# `plan.sh after K-1` prints, after one blank line. That report is captured on
# its own and must itself contain the Next line this backlog implies, so an
# empty report - which a suffix check alone would accept - fails here.
#
# stdout only: the Contract sends plan.sh's stderr to stderr.
#
# The backlog the report reads is everything this file built above, plus:
#   K-1  REVIEW, the story being closed
#   K-2  PLANNED, ordinary - first startable in glob order (K-* sorts before T-*)
story "$FIX" K-1 REVIEW </dev/null
story "$FIX" K-2 PLANNED <<'EOF'
touches: [src/k2.ts]
EOF
done_out="$( cd "$FIX" && bash scripts/phase.sh set K-1 DONE 2>/dev/null )"
done_rc=$?
after_out="$( cd "$FIX" && bash scripts/plan.sh after K-1 2>/dev/null )"
after_has_next="$(grep -cxF 'Next:      /complete-story K-2' <<<"$after_out")"
case "$done_out" in
  *$'\n\n'"$after_out") ends=ends ;;
  *) ends=does-not-end ;;
esac
assert_eq "AC-6: phase.sh set K-1 DONE ends with a blank line and then exactly what plan.sh after K-1 prints, and that report names Next" \
  "ends|1" "$ends|$after_has_next"
assert_eq "AC-6: the phase change itself is reported first, on the first line" \
  "K-1 -> DONE" "$(head -n 1 <<<"$done_out")"
assert_eq "AC-6: the after report's header and Next line both come after the -> DONE line" \
  "1|yes" "$(grep -cxF 'After K-1:' <<<"$done_out")|$(awk '
    $0 == "K-1 -> DONE" { d = NR } $0 == "After K-1:" { h = NR } index($0, "Next:      ") == 1 { n = NR }
    END { print ((d && h > d && n > h) ? "yes" : "no") }' <<<"$done_out")"
assert_eq "AC-6: and the phase change happened" "DONE" "$(frontmatter_value "$(sfile K-1)" phase)"

# HARNESS-066 C-7, the failure path: this fixture has no `origin`, so tidy.sh
# cannot resolve its default base and exits 2 without a census. The DONE
# report then carries no tidy line at all and the phase change still exits 0 -
# the same rule the block applies to plan.sh. The precondition is what keeps
# the silence from being satisfied by tidy.sh simply not being there: it is
# red until GREEN ships scripts/tidy.sh, which make_project_fixture copies in.
assert_eq "HARNESS-066 AC-6 precondition: this fixture carries scripts/tidy.sh and has no origin/main, so tidy fails here" \
  "present|unresolved" \
  "$([ -f "$FIX/scripts/tidy.sh" ] && printf present || printf absent)|$(git -C "$FIX" rev-parse -q --verify origin/main >/dev/null 2>&1 && printf resolved || printf unresolved)"
assert_eq "HARNESS-066 AC-6 (C-7): a tidy that fails adds no line to the DONE report - no line begins tidy:" \
  0 "$(awk 'index($0, "tidy:") == 1 { c++ } END { print c + 0 }' <<<"$done_out")"
assert_eq "HARNESS-066 AC-6 (C-7): and does not fail the phase change - phase.sh set K-1 DONE exits 0" 0 "$done_rc"

# CONTROL: any other phase prints no report. Each paired with the presence of
# its own `-> PHASE` line, so a run that printed nothing cannot pass.
git -C "$FIX" checkout -q -b story/K-2-fixture
for ph in RED GREEN GATES REVIEW PLANNED; do
  o="$( cd "$FIX" && bash scripts/phase.sh set K-2 "$ph" 2>/dev/null )"
  assert_eq "AC-6 control: phase.sh set K-2 $ph prints no after report" "1|0|0" \
    "$(grep -cxF "K-2 -> $ph" <<<"$o")|$(grep -c '^Next:' <<<"$o")|$(grep -c '^After K-2:' <<<"$o")"
done
phase clear >/dev/null

# The prose sites. These are read from the REAL tree, not the fixture: they are
# the instructions the orchestrator follows at the moment a story closes, and
# each must tell it to relay the report by naming the command that prints it.
# HARNESS-156 (story C-5): the third site was lead-po.md, whole; its rule,
# po.orch.close, now lives in the procedure's REVIEW part, cut as
# `bash scripts/procedure.sh` cuts it (review_part). Read alone, not through
# procedure_view, which the advance-story site already reads whole.
# review_part <procedure.md>   From the line beginning `**REVIEW → DONE.**` to
# just before the line beginning `**Returning to RED from GREEN or GATES.**`.
review_part() {
  awk 'index($0, "**REVIEW → DONE.**") == 1 { on = 1 } index($0, "**Returning to RED from GREEN or GATES.**") == 1 { on = 0 } on' "$1"
}
REVIEW_PART='.claude/harness/procedure.md, its REVIEW part'
for doc in .claude/commands/advance-story.md .claude/commands/complete-story.md "$REVIEW_PART"; do
  # HARNESS-136: advance-story.md is read through procedure_view (_lib.sh), which
  # adds .claude/harness/procedure.md, where its procedure text now lives.
  if [ "$doc" = .claude/commands/advance-story.md ]; then txt="$(procedure_view "$REPO_ROOT")"
  elif [ "$doc" = "$REVIEW_PART" ]; then txt="$(review_part "$REPO_ROOT/.claude/harness/procedure.md")"
  else txt="$(< "$REPO_ROOT/$doc")"; fi
  case "$txt" in *'bash scripts/plan.sh after'*) got=names ;; *) got=silent ;; esac
  assert_eq "AC-6: $doc names bash scripts/plan.sh after" "names" "$got"
done
# HARNESS-156 AC-3 control: the real procedure.md with `plan.sh after` changed
# in its REVIEW part alone. The part is silent, as lead-po.md was when it lost
# the line; the whole file still names it, which is why the site reads the
# part and not the procedure the advance-story site already reads.
h156_proc="$FIX/.claude/state/h156-procedure.md"
awk 'index($0, "**REVIEW → DONE.**") == 1 { on = 1 } index($0, "**Returning to RED from GREEN or GATES.**") == 1 { on = 0 } on { gsub(/plan\.sh after/, "plan.sh AFTER") } { print }' \
  "$REPO_ROOT/.claude/harness/procedure.md" > "$h156_proc"
case "$(review_part "$h156_proc")" in *'bash scripts/plan.sh after'*) got=names ;; *) got=silent ;; esac
case "$(< "$h156_proc")" in *'bash scripts/plan.sh after'*) whole=names ;; *) whole=silent ;; esac
assert_eq "AC-6 control (HARNESS-156): the real procedure.md with \`plan.sh after\` changed in its REVIEW part alone: the REVIEW part is silent, the whole file still names it" \
  "silent|names" "$got|$whole"
rm -f "$h156_proc"


# ---------------------------------------------------------------------------
# HARNESS-046 runs in a fixture of its own: phase.sh set writes the state file
# and moves frontmatter, and every block above depends on the state $FIX is in.
P46="$(make_project_fixture)"
trap 'rm -rf "$FIX" "$P46"' EXIT
p46() { ( cd "$P46" && bash scripts/phase.sh "$@" ); }

describe "HARNESS-046 AC-2: phase.sh set refuses an id that is not one path component"

# A story-shaped file one directory ABOVE the stories directory, inside the
# fixture: from docs/backlog/stories, ../EXIST is docs/backlog/EXIST.md (C-6).
# Measured on today's phase.sh, 2026-10-09: exit 0, EXIST.md rewritten (status
# and `branch: story/../EXIST-e` added), STORY_ID=../EXIST persisted.
printf -- '---\nid: EXIST\ntitle: Exists outside the stories directory\nslug: exist\ntype: feature\nstatus: todo\nphase: PLANNED\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n' \
  > "$P46/docs/backlog/EXIST.md"
cp "$P46/docs/backlog/EXIST.md" "$P46/EXIST.before"
rm -f "$P46/.claude/state/current-story.env"
assert_eq "HARNESS-046 AC-2 precondition: no current-story.env before the run" absent \
  "$([ -e "$P46/.claude/state/current-story.env" ] && printf present || printf absent)"

h46_err="$(p46 set ../EXIST PLANNED 2>&1 >/dev/null)"; h46_rc=$?
assert_eq "HARNESS-046 AC-2: phase.sh set ../EXIST PLANNED exits 1" 1 "$h46_rc"
assert_contains "HARNESS-046 AC-2: and prints the grammar message naming ../EXIST on stderr" \
  "error: story id '../EXIST' is not one path component: an id is letters, digits, '.', '_' or '-', and starts with a letter or digit" \
  "$h46_err"
assert_eq "HARNESS-046 AC-2: docs/backlog/EXIST.md is byte-for-byte unchanged" unchanged \
  "$(cmp -s "$P46/EXIST.before" "$P46/docs/backlog/EXIST.md" && printf unchanged || printf changed)"
assert_eq "HARNESS-046 AC-2: and current-story.env still does not exist" absent \
  "$([ -e "$P46/.claude/state/current-story.env" ] && printf "present: $(grep '^STORY_ID=' "$P46/.claude/state/current-story.env")" || printf absent)"

describe "HARNESS-046 AC-4: every id shape in use still works"

# The controls for the refusal: a grammar narrower than the settled one turns
# one of these red. new-story.sh then phase.sh set <id> PLANNED, both exit 0,
# and the story file is where it should be. PLANNED, because guard_transition
# skips it: this asserts the id check, not the branch or dependency checks.
for id in HARNESS-046 WORLD-014 T-1 T-A K-2 MT-071 a.b_c-1 x; do
  ( cd "$P46" && bash scripts/new-story.sh "$id" "x" >/dev/null 2>&1 ); h46_ns=$?
  p46 set "$id" PLANNED >/dev/null 2>&1; h46_ps=$?
  [ -f "$P46/docs/backlog/stories/$id.md" ] && h46_f=file || h46_f="no file"
  assert_eq "HARNESS-046 AC-4: new-story.sh $id then phase.sh set $id PLANNED both exit 0 and create docs/backlog/stories/$id.md" \
    "0|0|file" "$h46_ns|$h46_ps|$h46_f"
done

# ---------------------------------------------------------------------------
# HARNESS-066 AC-6 runs in a fixture of its own, with a real bare `origin` and
# `main` pushed to it, so tidy.sh's default base resolves; a real linked
# worktree (never a copy) and a real merged branch give it something to count.
describe "HARNESS-066 AC-6: phase.sh set <id> DONE prints tidy's census before the plan.sh after report"

P66="$(make_project_fixture)"
P66W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
cleanup66() {
  local w
  for w in "$P66W/q-rm" "$P66W/q-keep"; do
    git -C "$P66" worktree remove --force "$w" >/dev/null 2>&1
  done
  git -C "$P66" worktree prune >/dev/null 2>&1
  rm -rf "$FIX" "$P46" "$P66" "$P66W"
}
trap cleanup66 EXIT
p66() { ( cd "$P66" && bash scripts/phase.sh "$@" 2>/dev/null ); }
line66() { awk -v n="$2" 'NR == n { print; exit }' <<<"$1"; }
count66() { awk 'BEGIN { l = ARGV[2]; ARGV[2] = "" } $0 == l { c++ } END { print c + 0 }' - "$2" <<<"$1"; }

git -C "$P66" config core.autocrlf false
git init -q --bare "$P66W/origin.git"
git -C "$P66" remote add origin "$P66W/origin.git"
git -C "$P66" push -q origin HEAD:main >/dev/null 2>&1
git -C "$P66" worktree add -q --detach "$P66W/q-rm" HEAD >/dev/null 2>&1
find "$P66W/q-rm" -exec touch -t 202001010000 {} + 2>/dev/null
git -C "$P66" branch story/q-done HEAD
story "$P66" Q-1 REVIEW </dev/null
story "$P66" Q-2 REVIEW </dev/null

assert_eq "HARNESS-066 AC-6 precondition: q-rm is merged into origin/main, clean, unlocked and idle; story/q-done is merged, checked out nowhere, with no origin copy" \
  "merged|clean|unlocked|0|merged|0|noremote" \
  "$(git -C "$P66" merge-base --is-ancestor "$(git -C "$P66W/q-rm" rev-parse HEAD)" origin/main && printf merged || printf unmerged)|$([ -z "$(git -C "$P66W/q-rm" status --porcelain --untracked-files=all)" ] && printf clean || printf dirty)|$(count66 "$(git -C "$P66" worktree list --porcelain)" locked | awk '{ print ($1 ? "locked" : "unlocked") }')|$(find "$P66W/q-rm" -type f -mmin -1440 | awk 'END { print NR }')|$(git -C "$P66" merge-base --is-ancestor story/q-done origin/main && printf merged || printf unmerged)|$(count66 "$(git -C "$P66" worktree list --porcelain)" 'branch refs/heads/story/q-done')|$(git -C "$P66" rev-parse -q --verify refs/remotes/origin/story/q-done >/dev/null 2>&1 && printf remote || printf noremote)"

CEN66='tidy: 1 worktree(s), 1 removable, 0 kept; 1 merged branch(es) deletable'
APPLY66='tidy: run bash scripts/tidy.sh --apply to remove them'
d66="$(p66 set Q-1 DONE)"; d66_rc=$?
a66="$( cd "$P66" && bash scripts/plan.sh after Q-1 2>/dev/null )"
assert_eq "HARNESS-066 AC-6: the first two lines are still -> DONE and writes allowed:" \
  "Q-1 -> DONE|writes allowed: " "$(line66 "$d66" 1)|$(line66 "$d66" 2 | awk '{ print (index($0, "writes allowed: ") == 1 ? "writes allowed: " : $0) }')"
assert_eq "HARNESS-066 AC-6: the census is the third line, straight after writes allowed:" "$CEN66" "$(line66 "$d66" 3)"
assert_eq "HARNESS-066 AC-6: with one removable worktree and one deletable branch, the fourth line says how to remove them" \
  "$APPLY66" "$(line66 "$d66" 4)"
assert_eq "HARNESS-066 AC-6: each appears exactly once" "1|1" "$(count66 "$d66" "$CEN66")|$(count66 "$d66" "$APPLY66")"
case "$d66" in
  *"$CEN66"$'\n'"$APPLY66"$'\n\n'"$a66") e66=ends ;;
  *) e66=does-not-end ;;
esac
assert_eq "HARNESS-066 AC-6: then one blank line, and the output still ENDS with exactly what plan.sh after Q-1 prints (non-empty)" \
  "ends|nonempty" "$e66|$([ -n "$a66" ] && printf nonempty || printf empty)"
assert_eq "HARNESS-066 AC-6: DONE never applies - the removable worktree is still on disk and registered, and the branch still exists" \
  "there|1|story/q-done" \
  "$([ -d "$P66W/q-rm" ] && printf there || printf gone)|$(count66 "$(git -C "$P66" worktree list --porcelain)" "worktree $(git -C "$P66W/q-rm" rev-parse --show-toplevel 2>/dev/null)")|$(git -C "$P66" for-each-ref --format='%(refname:short)' refs/heads/story/q-done)"
assert_eq "HARNESS-066 AC-6: and the phase change happened, exit 0" "DONE|0" "$(frontmatter_value "$P66/docs/backlog/stories/Q-1.md" phase)|$d66_rc"

# Nothing to tidy: the removable worktree and the branch are gone, and the one
# worktree left is fresh, so KEEP recent. R + M = 0, N = 1: the census alone.
git -C "$P66" worktree remove "$P66W/q-rm" >/dev/null 2>&1
git -C "$P66" branch -D story/q-done >/dev/null 2>&1
git -C "$P66" worktree add -q --detach "$P66W/q-keep" HEAD >/dev/null 2>&1
CEN66B='tidy: 1 worktree(s), 0 removable, 1 kept; 0 merged branch(es) deletable'
assert_eq "HARNESS-066 AC-6 precondition: q-rm and story/q-done are gone, q-keep is registered and holds a file modified in the last day" \
  "gone||yes" \
  "$([ -e "$P66W/q-rm" ] && printf there || printf gone)|$(git -C "$P66" for-each-ref --format='%(refname:short)' refs/heads/story/q-done)|$([ -n "$(find "$P66W/q-keep" -type f -mmin -1440 | awk 'NR == 1')" ] && printf yes || printf no)"
d66b="$(p66 set Q-2 DONE)"
a66b="$( cd "$P66" && bash scripts/plan.sh after Q-2 2>/dev/null )"
assert_eq "HARNESS-066 AC-6: with nothing removable or deletable, the third line is the census alone" "$CEN66B" "$(line66 "$d66b" 3)"
assert_eq "HARNESS-066 AC-6: and there is no apply line" 0 "$(count66 "$d66b" "$APPLY66")"
case "$d66b" in
  *"$CEN66B"$'\n\n'"$a66b") e66b=ends ;;
  *) e66b=does-not-end ;;
esac
assert_eq "HARNESS-066 AC-6: census, one blank line, then exactly what plan.sh after Q-2 prints, to the end" "ends" "$e66b"

# ---------------------------------------------------------------------------
# HARNESS-163. `phase.sh set` refuses when the phase guard left no fresh stamp
# for the session it is run from (AC-2, AC-3; Contract C-2, C-3), and _lib.sh
# keeps every other suite out of it (AC-4).
#
# Nothing here writes under the real $HOME: the queue directory, and HOME where
# a case needs one, are this block's own. The clock is fixed, by a `date` first
# on PATH that answers `+%s` with H163_NOW, so a stamp's age is exact however
# busy the host is. The path of that directory has no drive letter in it: the
# colon would split the PATH entry and the stand-in would never be found.

H163="$(make_project_fixture)"
H163_W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
H163_W="$(cd "$H163_W" && pwd)"
trap 'cleanup66; rm -rf "${H163:?}" "${H163_W:?}"' EXIT
H163_Q="$H163_W/q"; H163_T=1700000000; H163_ID=h163-phase
H163_ENV="$H163/.claude/state/current-story.env"
H163_S="$H163/docs/backlog/stories/T-1.md"
mkdir -p "$H163_W/bin" "$H163_W/nostat" "$H163_W/bsd" "$H163_W/home"
H163_REAL_DATE="$(command -v date)"; export H163_REAL_DATE
cat > "$H163_W/bin/date" <<'EOF'
#!/usr/bin/env bash
if [ $# -eq 1 ] && [ "$1" = +%s ]; then printf '%s\n' "$H163_NOW"; exit 0; fi
exec "$H163_REAL_DATE" "$@"
EOF
# Two stand-ins for `stat`: one that cannot answer, and one that knows only the
# BSD spelling and says every file was last written at H163_AT.
printf '#!/usr/bin/env bash\nexit 1\n' > "$H163_W/nostat/stat"
cat > "$H163_W/bsd/stat" <<'EOF'
#!/usr/bin/env bash
if [ "$1 $2" = '-f %m' ]; then printf '%s\n' "$H163_AT"; exit 0; fi
printf 'stat: illegal option -- c\n' >&2; exit 1
EOF
chmod +x "$H163_W/bin/date" "$H163_W/nostat/stat" "$H163_W/bsd/stat"

# h163_as [-u NAME]... [NAME=value]... -- <phase.sh arguments>   One run as from a
# Claude Code session, CLAUDECODE=1 with an id and a queue directory, changed
# by what comes before the --. Sets p_rc, p_out and p_err.
h163_as() {
  local e=()
  while [ "$1" != -- ]; do e+=("$1"); shift; done; shift
  ( cd "$H163" && env CLAUDECODE=1 CLAUDE_CODE_SESSION_ID="$H163_ID" HARNESS_RUN_QUEUE_DIR="$H163_Q" \
      H163_NOW="$H163_T" PATH="$H163_W/bin:$PATH" env ${e[@]+"${e[@]}"} \
      bash scripts/phase.sh "$@" > "$H163_W/out" 2> "$H163_W/err" )
  p_rc=$?; p_out="$(cat "$H163_W/out")"; p_err="$(cat "$H163_W/err")"
}
h163_said() { printf 'exit %s\nstdout [%s]\nstderr [%s]' "$p_rc" "$p_out" "$p_err"; }
# h163_stamp <age> [id]   The only stamp there is, <age> seconds old.
h163_stamp() {
  rm -rf "${H163_Q:?}"; mkdir -p "$H163_Q/guard-alive"
  : > "$H163_Q/guard-alive/${2:-$H163_ID}"
  touch -d "@$((H163_T - $1))" "$H163_Q/guard-alive/${2:-$H163_ID}"
}
h163_nostamp() { rm -rf "${H163_Q:?}"; mkdir -p "$H163_Q/guard-alive"; }
# h163_reset   The story in RED, by both its records.
h163_reset() { cp "$H163_W/env.was" "$H163_ENV"; cp "$H163_W/story.was" "$H163_S"; }
h163_moved() { # what the last run changed, by name
  local m=""
  cmp -s "$H163_W/env.was" "$H163_ENV" || m="current-story.env"
  cmp -s "$H163_W/story.was" "$H163_S" || m="$m${m:+, }the story file"
  printf '%s' "${m:-nothing}"
}
# h163_refusal <reason> <id> <PHASE>   C-3's refusal, as the last run has to say it.
h163_refusal() {
  printf 'exit 1\nstdout []\nstderr [error: no sign that the phase guard ran before this command: %s. Nothing was changed.\nWhen the phase lock is on, every Write, Edit and Bash call passes through .claude/hooks/phase-guard.sh first, and each run leaves a stamp for the session. No fresh stamp means the lock may be off in this session. Stop and tell the user. bash scripts/doctor.sh names what to look for, in its guard row. If this command waited more than 15 minutes for approval, run it again.\nThe user may decide to go on:  bash scripts/phase.sh set %s %s --force]' "$1" "$2" "$3"
}
# h163_refused <what> <reason> [id] [PHASE]   The last run refused with that
# reason, and neither record of the phase moved.
h163_refused() {
  assert_eq "HARNESS-163 $1: phase.sh set refuses, exit 1 and C-3's three lines" \
    "$(h163_refusal "$2" "${3:-T-1}" "${4:-GREEN}")" "$(h163_said)"
  assert_eq "HARNESS-163 $1: the refusal changed neither current-story.env nor the story file" nothing "$(h163_moved)"
  h163_reset
}
# h163_went <what> [first line]   The last run did what set T-1 GREEN does from
# a terminal, saying only that, after the given line when there is one.
h163_went() {
  assert_eq "HARNESS-163 $1" "exit 0
stdout [${2:+$2
}$H163_GREEN]
stderr []
current-story.env, the story file" "$(h163_said)
$(h163_moved)"
  h163_reset
}

story "$H163" T-1 PLANNED </dev/null
git -C "$H163" checkout -q -b story/T-1-fixture
( cd "$H163" && bash scripts/phase.sh set T-1 RED >/dev/null 2>&1 )
cp "$H163_ENV" "$H163_W/env.was"; cp "$H163_S" "$H163_W/story.was"
# What the command says from a terminal, which everything below is held to.
H163_GREEN="$( cd "$H163" && bash scripts/phase.sh set T-1 GREEN 2>&1 )"
h163_reset
H163_NOID="CLAUDE_CODE_SESSION_ID is unset or is not usable as a file name"
H163_AT_ID="$H163_Q/guard-alive/$H163_ID"

describe "HARNESS-163 premise: the fixture's phase change works, and the clock is the test's"
assert_eq "HARNESS-163 premise: from a terminal the story goes to GREEN, in two lines" "T-1 -> GREEN|2" \
  "$(head -n 1 <<<"$H163_GREEN")|$(awk 'END { print NR }' <<<"$H163_GREEN")"
assert_eq "HARNESS-163 premise: the stand-in for date answers +%s, and hands the rest to the real one" "$H163_T|1970" \
  "$(H163_NOW="$H163_T" PATH="$H163_W/bin:$PATH" bash -c 'date +%s')|$(H163_NOW="$H163_T" PATH="$H163_W/bin:$PATH" bash -c 'date -u -d @0 +%Y')"

describe "HARNESS-163 AC-2: phase.sh set refuses when the guard left no stamp, or an old one"

h163_nostamp
h163_as -- set T-1 GREEN
h163_refused "AC-2: CLAUDECODE=1 and no stamp" "no stamp for this session at $H163_AT_ID"
rm -rf "${H163_Q:?}"
h163_as -- set T-1 GREEN
h163_refused "AC-2: no guard-alive directory at all" "no stamp for this session at $H163_AT_ID"
h163_stamp 0 h163-another
h163_as -- set T-1 GREEN
h163_refused "AC-2: a fresh stamp, but another session's" "no stamp for this session at $H163_AT_ID"
h163_nostamp; mkdir "$H163_AT_ID"
h163_as -- set T-1 GREEN
h163_refused "AC-2: a directory where the stamp goes" "no stamp for this session at $H163_AT_ID"

# The pair, one fixture, differing only in the stamp's age; 900 is not older
# than 900. A stamp dated ahead of the clock was written, not missed.
for _age in 901 86400; do
  h163_stamp "$_age"
  h163_as -- set T-1 GREEN
  h163_refused "AC-2: a stamp $_age seconds old" "the last stamp for this session is $_age seconds old (limit 900)"
done
for _age in 900 899 0 -50; do
  h163_stamp "$_age"
  h163_as -- set T-1 GREEN
  h163_went "AC-2 control: with a stamp $_age seconds old it goes on and says nothing new"
done

# The other readings of C-2: a stamp nobody can date, and a key nobody can build.
h163_stamp 0
h163_as PATH="$H163_W/nostat:$H163_W/bin:$PATH" -- set T-1 GREEN
h163_refused "AC-2: a stat that cannot answer" "the stamp at $H163_AT_ID cannot be dated"
h163_as H163_NOW=garbage -- set T-1 GREEN
h163_refused "AC-2: a clock that prints garbage" "the stamp at $H163_AT_ID cannot be dated"
h163_as PATH="$H163_W/bsd:$H163_W/bin:$PATH" H163_AT="$((H163_T - 901))" -- set T-1 GREEN
h163_refused "AC-2: a stat that knows only the BSD spelling, 901 seconds" "the last stamp for this session is 901 seconds old (limit 900)"
h163_as PATH="$H163_W/bsd:$H163_W/bin:$PATH" H163_AT="$((H163_T - 900))" -- set T-1 GREEN
h163_went "AC-2 control: a stat that knows only the BSD spelling, 900 seconds: it goes on"

h163_as -u CLAUDE_CODE_SESSION_ID -- set T-1 GREEN
h163_refused "AC-2: no CLAUDE_CODE_SESSION_ID" "$H163_NOID"
h163_as CLAUDE_CODE_SESSION_ID= -- set T-1 GREEN
h163_refused "AC-2: an empty CLAUDE_CODE_SESSION_ID" "$H163_NOID"
# Each of these ids has a fresh stamp under its own name, so nothing but the
# check on the name stands in the way.
H163_128="h163-$(printf '%0123d' 0)"
h163_stamp 0 "$H163_128"
h163_as CLAUDE_CODE_SESSION_ID="$H163_128" -- set T-1 GREEN
h163_went "AC-2 control: an id of 128 characters is a name: it goes on"
h163_stamp 0 "${H163_128}0"
h163_as CLAUDE_CODE_SESSION_ID="${H163_128}0" -- set T-1 GREEN
h163_refused "AC-2: an id of 129 characters" "$H163_NOID"
for _id in 'h163 x' 'h163.x' '../h163-x' '../guard-alive/h163-x'; do
  h163_stamp 0 "$_id"
  h163_as CLAUDE_CODE_SESSION_ID="$_id" -- set T-1 GREEN
  h163_refused "AC-2: the id [$_id]" "$H163_NOID"
done

# Where it looks: the run queue's directory, and $HOME's when that is not named.
h163_stamp 0
h163_as -u HARNESS_RUN_QUEUE_DIR -u HOME -- set T-1 GREEN
h163_refused "AC-2: neither HARNESS_RUN_QUEUE_DIR nor HOME" "neither HARNESS_RUN_QUEUE_DIR nor HOME is set"
h163_as HARNESS_RUN_QUEUE_DIR= HOME= -- set T-1 GREEN
h163_refused "AC-2: both of them empty" "neither HARNESS_RUN_QUEUE_DIR nor HOME is set"
h163_as -u HARNESS_RUN_QUEUE_DIR HOME="$H163_W/home" -- set T-1 GREEN
h163_refused "AC-2: no HARNESS_RUN_QUEUE_DIR, and no stamp under HOME" \
  "no stamp for this session at $H163_W/home/.cache/agentic-harness/guard-alive/$H163_ID"
mkdir -p "$H163_W/home/.cache/agentic-harness/guard-alive"
cp -p "$H163_AT_ID" "$H163_W/home/.cache/agentic-harness/guard-alive/$H163_ID"
h163_as -u HARNESS_RUN_QUEUE_DIR HOME="$H163_W/home" -- set T-1 GREEN
h163_went "AC-2 control: no HARNESS_RUN_QUEUE_DIR, and the stamp under HOME: it goes on"

# Every target phase, the two that skip the other checks included, and the
# phase as the command holds it: upper case.
h163_nostamp
for _ph in PLANNED RED GATES REVIEW DONE; do
  h163_as -- set T-1 "$_ph"
  h163_refused "AC-2: no stamp, to $_ph" "no stamp for this session at $H163_AT_ID" T-1 "$_ph"
done
h163_as -- set T-1 green
h163_refused "AC-2: no stamp, the phase in lower case" "no stamp for this session at $H163_AT_ID"
rm -f "$H163_ENV"
h163_as -- set T-1 GREEN
assert_eq "HARNESS-163 AC-2: with no current-story.env before the refusal there is none after" "exit 1, none" \
  "exit $p_rc, $([ -e "$H163_ENV" ] && printf 'one was written' || printf none)"
h163_reset

describe "HARNESS-163 AC-2: the refusal comes after the usage errors and before the other two refusals"

# h163_same <what> <arguments>   In a session with no stamp the command says
# what it says from a terminal, and moves nothing.
h163_same() {
  local what="$1" want; shift
  h163_as -u CLAUDECODE -- "$@"; want="$(h163_said)"
  h163_as -- "$@"
  assert_eq "HARNESS-163 AC-2: $what is still refused as such, exit 1" "exit 1, $want
nothing" "exit $p_rc, $(h163_said)
$(h163_moved)"
}
h163_same "a set with no story and no phase" set
h163_same "a set with no phase" set T-1
h163_same "an unknown phase" set T-1 NOPE
h163_same "an id that is not one path component" set ../T-1 GREEN
h163_same "a story with no file" set T-404 GREEN

# T-2 has an unmet dependency and another branch: both other refusals wait.
story "$H163" T-2 PLANNED <<'EOF'
depends_on: [T-1]
EOF
h163_as -- set T-2 RED
h163_refused "AC-2: no stamp, on a story with an unmet dependency and the wrong branch" \
  "no stamp for this session at $H163_AT_ID" T-2 RED
h163_as -u CLAUDECODE -- set T-2 RED --force
H163_T2="$p_out"
assert_eq "HARNESS-163 premise: from a terminal that story's --force prints the two warnings there are today" 2 \
  "$(grep -c '^warning: --force overrides ' <<<"$H163_T2" || true)"
story "$H163" T-2 PLANNED <<'EOF'
depends_on: [T-1]
EOF
h163_as -- set T-2 RED --force
assert_eq "HARNESS-163 AC-3: --force with no stamp warns of the guard check first, then of the other two" \
  "exit 0
stdout [warning: --force overrides the guard check (no stamp for this session at $H163_AT_ID)
$H163_T2]
stderr []" "$(h163_said)"
h163_reset

describe "HARNESS-163 AC-3: and only then"

# Each beside its refused twin: the first case of AC-2, same fixture, no stamp.
h163_as -u CLAUDECODE -- set T-1 GREEN
h163_went "AC-3: CLAUDECODE unset and no stamp: it goes on and prints nothing new"
h163_as -u CLAUDECODE -u CLAUDE_CODE_SESSION_ID -u HARNESS_RUN_QUEUE_DIR -u HOME -- set T-1 GREEN
h163_went "AC-3: a terminal with none of the variables set: it goes on and prints nothing new"
for _cc in '' 0 11 true; do
  h163_as CLAUDECODE="$_cc" -- set T-1 GREEN
  h163_went "AC-3: CLAUDECODE is [$_cc], not 1, and no stamp: it goes on and prints nothing new"
done
h163_as -- set T-1 GREEN --force
h163_went "AC-3: --force with no stamp goes on after C-3's warning" \
  "warning: --force overrides the guard check (no stamp for this session at $H163_AT_ID)"
h163_as -u CLAUDE_CODE_SESSION_ID -- set T-1 GREEN --force
h163_went "AC-3: --force with no session id goes on after C-3's warning" \
  "warning: --force overrides the guard check ($H163_NOID)"
h163_stamp 901
h163_as -- set T-1 GREEN --force
h163_went "AC-3: --force with a stamp 901 seconds old goes on after C-3's warning" \
  "warning: --force overrides the guard check (the last stamp for this session is 901 seconds old (limit 900))"
h163_stamp 900
h163_as -- set T-1 GREEN --force
h163_went "AC-3: --force with a stamp 900 seconds old goes on and prints nothing new"

# show, board and clear: what they print from a terminal, and no stamp dated.
h163_nostamp
for _cmd in show board clear; do
  h163_as -u CLAUDECODE -- "$_cmd"; _want="$(h163_said)"; h163_reset
  h163_as -- "$_cmd"
  assert_eq "HARNESS-163 AC-3: phase.sh $_cmd with no stamp exits 0 and prints what it prints from a terminal" \
    "exit 0, $_want" "exit $p_rc, $(h163_said)"
  h163_reset
done
h163_stamp 0
h163_stats() { # <arguments>   how many `stat`s a traced run in a session starts
  ( export CLAUDECODE=1 CLAUDE_CODE_SESSION_ID="$H163_ID" HARNESS_RUN_QUEUE_DIR="$H163_Q" H163_NOW="$H163_T" PATH="$H163_W/bin:$PATH"
    ext_count "$(trace_script "$H163" "$H163_W/trace" phase.sh "$@")" stat )
  h163_reset
}
assert_eq "HARNESS-163 AC-3: show, board and clear date no stamp; control: set dates it, once" \
  "show 0, board 0, clear 0, set 1" \
  "show $(h163_stats show), board $(h163_stats board), clear $(h163_stats clear), set $(h163_stats set T-1 GREEN)"

describe "HARNESS-163 AC-4: a suite's fixtures do not see the session it is run from"

assert_eq "HARNESS-163 AC-4: with both variables exported, sourcing _lib.sh leaves both unset" \
  "CLAUDECODE unset, CLAUDE_CODE_SESSION_ID unset" \
  "$(CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=h163-lib bash -c '. "$1"
     printf "CLAUDECODE %s, CLAUDE_CODE_SESSION_ID %s" "${CLAUDECODE-unset}" "${CLAUDE_CODE_SESSION_ID-unset}"' _ "$TESTS_DIR/_lib.sh")"

describe "HARNESS-165 AC-5: the board recommends each story the command plan.sh next gives it"

# The last block, so $FIX's backlog is emptied for it. The ID, PHASE and NEXT
# columns of every row, header included, as one value: a missing row, an extra
# one and a wrong command all read as different.
rm -f "$FIX"/docs/backlog/stories/*.md
for ph in GREEN PLANNED REVIEW; do story "$FIX" "B-$ph" "$ph" </dev/null; done
assert_eq "HARNESS-165 AC-5: the board's NEXT column is complete-story at GREEN and PLANNED, advance-story at REVIEW" \
  "ID PHASE NEXT
B-GREEN GREEN complete-story
B-PLANNED PLANNED complete-story
B-REVIEW REVIEW advance-story" \
  "$(phase board | awk '!NF { exit } NR != 2 { print $1, $2, $4 }')"

# ---------------------------------------------------------------------------
# HARNESS-176. `phase.sh set <id> DONE` refuses a story whose ## Deferred
# verifications has an entry with neither a pasted result nor a waiver
# (Contract C-3), through the reading check-boundaries.sh judges a pull request
# with (C-1). In a fixture of its own.
#
# Every story here is followed by a ## Regressions that holds a block and the
# waiver word, so a reading that ran past the end of the section would find both
# for the entry it is about to refuse.

H176="$(make_project_fixture)"
H176_W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'cleanup66; rm -rf "${H163:?}" "${H163_W:?}" "${H176:?}" "${H176_W:?}"' EXIT
git -C "$H176" config core.autocrlf false
H176_ENV="$H176/.claude/state/current-story.env"
H176_SCRATCH="$H176/.claude/state/check-boundaries"

# h176_story <id> <phase> [section]   A story at <phase> with that text, its
# heading included, where ## Deferred verifications goes; no text, no section.
h176_story() {
  h176_f="$H176/docs/backlog/stories/$1.md"
  story "$H176" "$1" "$2" </dev/null
  printf '\n%s\n\n## Regressions\n\nWAIVED\n\n    a block that is not the section'"'"'s\n' "${3:-}" >> "$h176_f"
}
# h176_set <id> <PHASE> [--force]   One run, its two streams apart. Sets d_rc,
# d_out and d_err, and keeps what the story and the lock were before it.
h176_set() {
  h176_f="$H176/docs/backlog/stories/$1.md"
  cp "$h176_f" "$H176_W/story.was"
  rm -f "$H176_W/env.was"; [ ! -e "$H176_ENV" ] || cp "$H176_ENV" "$H176_W/env.was"
  ( cd "$H176" && bash scripts/phase.sh set "$@" > "$H176_W/out" 2> "$H176_W/err" )
  d_rc=$?; d_out="$(cat "$H176_W/out")"; d_err="$(cat "$H176_W/err")"
}
h176_changed() { # what the last run changed, by name
  local m=""
  cmp -s "$H176_W/story.was" "$h176_f" || m="the story file"
  if [ -e "$H176_W/env.was" ]; then cmp -s "$H176_W/env.was" "$H176_ENV" || m="$m${m:+, }current-story.env"
  elif [ -e "$H176_ENV" ]; then m="$m${m:+, }current-story.env, which was not there"; fi
  printf '%s' "${m:-nothing}"
}
# h176_lines <text> <line>    How many lines of the text are exactly that line.
h176_lines() { awk 'BEGIN { l = ARGV[2]; ARGV[2] = "" } $0 == l { c++ } END { print c + 0 }' - "$2" <<<"$1"; }
# h176_holding <text> <words>   How many lines of the text hold those words.
h176_holding() { awk 'BEGIN { w = ARGV[2]; ARGV[2] = "" } index($0, w) { c++ } END { print c + 0 }' - "$2" <<<"$1"; }

# C-3's four cases, <what> and <how>.
H176_BLOCK='A block is a line that begins with three backticks or three tildes, or a line indented by exactly four spaces.'
H176_WHAT_ENTRY='## Deferred verifications has no result and no waiver for '
H176_HOW_ENTRY='Paste each result as a block inside its own entry, below a line that begins **DV-<n> with that entry'"'"'s number, or write WAIVED with the reason in that entry. '"$H176_BLOCK"
H176_WHAT_WHOLE='## Deferred verifications has no result and no waiver'
H176_HOW_WHOLE='Paste the result as a block in that section, or write WAIVED with the reason. '"$H176_BLOCK"' A story that deferred nothing leaves the section empty.'
H176_WHAT_FENCE='a fence in ## Deferred verifications is never closed, or another is opened inside it, so no entry was judged'
H176_HOW_FENCE='Close the fence; where the pasted text has fence lines of its own, put it in a longer fence.'
H176_WHAT_SPLIT='## Deferred verifications could not be split into its entries, so none was judged'
H176_HOW_SPLIT='The entries are written to .claude/state/check-boundaries while they are judged: check that it is a directory and can be written to.'

# h176_refused <label> <id> <what> <how>   The last run refused: exit 1, C-3's
# three lines on stderr and nothing else there, no `-> DONE` on stdout, and
# neither record of the phase moved.
h176_refused() {
  assert_eq "HARNESS-176 $1: phase.sh set DONE refuses, exit 1 and C-3's three lines on stderr" \
    "exit 1, 0 line(s) say $2 -> DONE
error: $2 cannot be set to DONE: $3. Nothing was changed.
$4 The story file is read as it is on disk, so nothing has to be committed first.
If closing the story anyway is a deliberate decision, record why in its ## Notes. The user may decide to go on:  bash scripts/phase.sh set $2 DONE --force" \
    "exit $d_rc, $(h176_lines "$d_out" "$2 -> DONE") line(s) say $2 -> DONE
$d_err"
  assert_eq "HARNESS-176 $1: and the refusal changed neither the story file nor current-story.env" nothing "$(h176_changed)"
}
# h176_moves <label> <id>   The last run closed the story, and overrode nothing.
h176_moves() {
  assert_eq "HARNESS-176 $1: it moves" \
    "exit 0, first line [$2 -> DONE], phase: DONE, 0 override line(s)" \
    "exit $d_rc, first line [$(awk 'NR == 1' <<<"$d_out")], phase: $(frontmatter_value "$h176_f" phase), $(h176_holding "$d_out
$d_err" 'warning: --force overrides the deferred') override line(s)"
}
# h176_forced <label> <id> <what>   The last run closed the story after C-3's
# warning, whole, once, on stdout and before the `-> DONE` line.
h176_forced() {
  assert_eq "HARNESS-176 $1: --force moves it after C-3's warning, whole, on stdout" \
    "exit 0, phase: DONE, the warning then -> DONE, 1 override line(s)
warning: --force overrides the deferred verifications check ($3)" \
    "exit $d_rc, phase: $(frontmatter_value "$h176_f" phase), $(awk -v d="$2 -> DONE" '
      index($0, "warning: --force overrides the deferred") == 1 && !w { w = NR } $0 == d && !m { m = NR }
      END { if (!w) print "no warning"; else print (m > w ? "the warning then -> DONE" : "the warning is not before -> DONE") }' <<<"$d_out"), $(h176_holding "$d_out
$d_err" 'warning: --force overrides the deferred') override line(s)
$(awk 'index($0, "warning: --force overrides the deferred") == 1' <<<"$d_out")"
}

# The fixtures the criteria name. H176_ONE is AC-1's first: DV-1 has its result,
# DV-2 is owned by REVIEW and has neither. A block at its end is DV-2's.
H176_DV1='## Deferred verifications

**DV-1. One field dropped from the encoder.** The property must fail. Owner: GATES.

    FAIL  the round trip keeps every field
    1 failed, 27 passed
'
H176_ONE="$H176_DV1"'
**DV-2. The deployed page answers.** It needs the open pull request. Owner: REVIEW.'
H176_THREE="$H176_ONE"'

**DV-3. The old client still reads it.** Owner: GATES.'
H176_RESULT='

    HTTP/1.1 200 OK'
H176_WAIVER='

WAIVED: the preview host was retired, and the smoke test covers it.'

describe "HARNESS-176 AC-1: an entry with neither a result nor a waiver stops the close, by name"

h176_story D-1 REVIEW "$H176_ONE"
h176_set D-1 DONE
h176_refused "AC-1: DV-2 owned by REVIEW has neither" D-1 "${H176_WHAT_ENTRY}DV-2" "$H176_HOW_ENTRY"
h176_story D-2 REVIEW "$H176_DV1"'
**DV-2. The deployed page answers.** Owner: GATES.'
h176_set D-2 DONE
h176_refused "AC-1: DV-2 owned by GATES has neither" D-2 "${H176_WHAT_ENTRY}DV-2" "$H176_HOW_ENTRY"
h176_story D-3 REVIEW "$H176_THREE"
h176_set D-3 DONE
h176_refused "AC-1: two of three entries have neither" D-3 "${H176_WHAT_ENTRY}DV-2, DV-3" "$H176_HOW_ENTRY"
# Entry order is the order of the headings, not of the numbers, and an entry
# headed twice is one entry.
h176_story D-4 REVIEW '## Deferred verifications

**DV-3. Headed first.** Owner: GATES.

**DV-2. Headed second.** Owner: GATES.

**DV-3, run at GATES.** Nothing was pasted.'
h176_set D-4 DONE
h176_refused "AC-1: DV-3 is headed before DV-2, and twice" D-4 "${H176_WHAT_ENTRY}DV-3, DV-2" "$H176_HOW_ENTRY"

# A lock on another story. Its contents are not what phase.sh would write.
h176_story D-1 REVIEW "$H176_ONE"
set_phase "$H176" RED
h176_set D-1 DONE
h176_refused "AC-1: with the lock on another story" D-1 "${H176_WHAT_ENTRY}DV-2" "$H176_HOW_ENTRY"
rm -f "$H176_ENV"

h176_story D-1 REVIEW "$H176_ONE$H176_RESULT"
h176_set D-1 DONE
h176_moves "AC-1 control: the first fixture with a block under DV-2" D-1
assert_eq "HARNESS-176 (C-1): the entries written out to be judged are gone when the command ends" "" \
  "$(find "$H176_SCRATCH" -name 'dv-*' 2>/dev/null)"
rm -f "$H176_ENV"

describe "HARNESS-176 AC-2: the result does not have to be committed"

# h176_uncommitted <id> <what> <addition>   Committed as AC-1's first fixture and
# refused; then the addition is written under DV-2 and not committed.
h176_uncommitted() {
  local rel="docs/backlog/stories/$1.md"
  h176_story "$1" REVIEW "$H176_ONE"
  git -C "$H176" add -- "$rel" >/dev/null 2>&1
  git -C "$H176" -c user.email=t@t -c user.name=t commit -qm "$1" -- "$rel" >/dev/null 2>&1
  h176_set "$1" DONE
  h176_refused "AC-2 control: committed with neither, before $2" "$1" "${H176_WHAT_ENTRY}DV-2" "$H176_HOW_ENTRY"
  h176_story "$1" REVIEW "$H176_ONE$3"
  assert_eq "HARNESS-176 AC-2 premise: with $2, the story file is changed and not committed" " M $rel" \
    "$(git -C "$H176" status --short -- "$rel")"
  h176_set "$1" DONE
  h176_moves "AC-2: with $2 in the working tree only" "$1"
  rm -f "$H176_ENV"
}
h176_uncommitted D-5 "a block pasted under DV-2" "$H176_RESULT"
h176_uncommitted D-6 "WAIVED and a reason in DV-2" "$H176_WAIVER"

describe "HARNESS-176 AC-3: --force overrides it and says so"

h176_story D-7 REVIEW "$H176_ONE"
h176_set D-7 DONE --force
h176_forced "AC-3: DV-2 has neither" D-7 "${H176_WHAT_ENTRY}DV-2"
h176_story D-7 REVIEW "$H176_THREE"
h176_set D-7 DONE --force
h176_forced "AC-3: DV-2 and DV-3 have neither" D-7 "${H176_WHAT_ENTRY}DV-2, DV-3"
h176_story D-7 REVIEW "$H176_ONE$H176_RESULT"
h176_set D-7 DONE --force
h176_moves "AC-3 control: --force where both entries have a block" D-7
rm -f "$H176_ENV"

# C-3: beside HARNESS-163's check, that one speaks first. A session, no stamp.
h176_story D-7 REVIEW "$H176_ONE"
export CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=h176 HARNESS_RUN_QUEUE_DIR="$H176_W/q"
h176_set D-7 DONE
assert_eq "HARNESS-176 (C-3): where the guard check refuses too, its line is the only error" \
  "exit 1, 1, 0" \
  "exit $d_rc, $(h176_holding "$d_err" 'error: no sign that the phase guard ran before this command'), $(h176_holding "$d_err" 'cannot be set to DONE')"
h176_set D-7 DONE --force
assert_eq "HARNESS-176 (C-3): with --force the guard check's warning comes first and this one second" \
  "warning: --force overrides the guard check (no stamp for this session at $H176_W/q/guard-alive/h176)
warning: --force overrides the deferred verifications check (${H176_WHAT_ENTRY}DV-2)
D-7 -> DONE" "$(awk 'NR <= 3' <<<"$d_out")"
unset CLAUDECODE CLAUDE_CODE_SESSION_ID HARNESS_RUN_QUEUE_DIR
rm -f "$H176_ENV"

describe "HARNESS-176 AC-4: what is judged, and what is not"

h176_story D-8 REVIEW
h176_set D-8 DONE
h176_moves "AC-4, 1: no ## Deferred verifications at all" D-8

# The section new-story.sh writes, cut out of a story it wrote.
( cd "$H176" && bash scripts/new-story.sh N-1 "A new story" >/dev/null 2>&1 )
H176_TPL="$(awk 'index($0, "## Deferred verifications") == 1 { on = 1; print; next } on && /^## / { exit } on' \
  "$H176/docs/backlog/stories/N-1.md")"
rm -f "$H176/docs/backlog/stories/N-1.md"
assert_eq "HARNESS-176 AC-4, 2 premise: new-story.sh writes the section, and it is one comment" "heading, comment opens, comment closes last" \
  "$(awk 'NR == 1 { print_h = ($0 == "## Deferred verifications") } NF && NR > 1 { if (!f) f = $0; l = $0 }
     END { print (print_h ? "heading" : "no heading") ", " (index(f, "<!--") == 1 ? "comment opens" : "[" f "]") ", " (l ~ /-->$/ ? "comment closes last" : "[" l "]") }' <<<"$H176_TPL")"
h176_story D-8 REVIEW "$H176_TPL"
h176_set D-8 DONE
h176_moves "AC-4, 2: the section as new-story.sh writes it" D-8

H176_WHOLE='## Deferred verifications

With one field dropped from the encoder the property must fail. Owner: GATES.'
h176_story D-8 REVIEW "$H176_WHOLE$H176_RESULT"
h176_set D-8 DONE
h176_moves "AC-4, 3: no entry heading, an owner and a block" D-8
h176_story D-8 REVIEW "$H176_WHOLE$H176_WAIVER"
h176_set D-8 DONE
h176_moves "AC-4, 3: no entry heading, an owner and WAIVED" D-8
rm -f "$H176_ENV"

h176_story D-9 REVIEW '## Deferred verifications

None for this story.'
h176_set D-9 DONE
h176_refused "AC-4, 4: no entry heading and only prose" D-9 "$H176_WHAT_WHOLE" "$H176_HOW_WHOLE"

h176_story D-9 REVIEW '## Deferred verifications

**DV-1. One field dropped from the encoder.** The property must fail.'"$H176_RESULT"
h176_set D-9 DONE
h176_moves "AC-4, 5: an entry with a block and no owner" D-9

H176_QUOTE='## Deferred verifications

**DV-1. One field dropped from the encoder.** Owner: GATES.

```
**DV-9. quoted
1 failed, 27 passed'
h176_story D-9 REVIEW "$H176_QUOTE"'
```'
h176_set D-9 DONE
h176_moves "AC-4, 6: a closed fence that quotes an entry heading" D-9
assert_eq "HARNESS-176 AC-4, 6: and the quoted DV-9 is named nowhere" 0 "$(h176_holding "$d_out
$d_err" DV-9)"
rm -f "$H176_ENV"
# The same quote, of an entry that is there: read as a heading, the rest of the
# fence would be DV-9's result and the story would close.
h176_story D-9 REVIEW "$H176_QUOTE"'
```

**DV-9. The deployed page answers.** Owner: REVIEW.'
h176_set D-9 DONE
h176_refused "AC-4, 6: the quoted heading is of an entry that has neither" D-9 "${H176_WHAT_ENTRY}DV-9" "$H176_HOW_ENTRY"

h176_story D-10 REVIEW "$H176_QUOTE"
h176_set D-10 DONE
h176_refused "AC-4, 7: a fence that is never closed" D-10 "$H176_WHAT_FENCE" "$H176_HOW_FENCE"
h176_set D-10 DONE --force
h176_forced "AC-4, 7: a fence that is never closed" D-10 "$H176_WHAT_FENCE"
rm -f "$H176_ENV"

# Only DONE is judged. The last line is the twin: the same file, set to DONE,
# does say `Deferred verifications`, once.
h176_story D-11 REVIEW "$H176_ONE"
git -C "$H176" checkout -q -b story/D-11-fixture
for _ph in RED GREEN GATES REVIEW PLANNED; do
  h176_set D-11 "$_ph"
  assert_eq "HARNESS-176 AC-4, 8: set to $_ph on its own branch, the phase is set and nothing is said of the section" \
    "exit 0, first line [D-11 -> $_ph], phase: $_ph, 0 line(s) hold Deferred verifications" \
    "exit $d_rc, first line [$(awk 'NR == 1' <<<"$d_out")], phase: $(frontmatter_value "$h176_f" phase), $(h176_holding "$d_out
$d_err" 'Deferred verifications') line(s) hold Deferred verifications"
done
h176_set D-11 DONE
assert_eq "HARNESS-176 AC-4, 8 control: the same story set to DONE is told of the section, once" 1 \
  "$(h176_holding "$d_out
$d_err" 'Deferred verifications')"
rm -f "$H176_ENV"

h176_story D-12 DONE "$H176_ONE"
h176_set D-12 DONE
h176_refused "AC-4, 9: a story that already says phase: DONE" D-12 "${H176_WHAT_ENTRY}DV-2" "$H176_HOW_ENTRY"

rm -rf "${H176_SCRATCH:?}"; : > "$H176_SCRATCH"
h176_story D-12 REVIEW "$H176_ONE"
h176_set D-12 DONE
h176_refused "AC-4, 10: a plain file where the entries are written" D-12 "$H176_WHAT_SPLIT" "$H176_HOW_SPLIT"
h176_story D-12 REVIEW
h176_set D-12 DONE
h176_moves "AC-4, 10: the same file in the way, and no section" D-12
rm -f "$H176_ENV" "$H176_SCRATCH"

# HARNESS-179, in the same fixture. Only an entry is written to the scratch path,
# so what is in the way there stops no story that has none.
describe "HARNESS-179 AC-1, AC-2, AC-4: only an entry that could not be written is a section that could not be split"

H179_WHOLE='## Deferred verifications

The control ran against the encoder. Owner: GATES.'
rm -rf "${H176_SCRATCH:?}"; : > "$H176_SCRATCH"
h176_story D-13 REVIEW "$H179_WHOLE"'

    1 failed, 27 passed'
h176_set D-13 DONE
h176_moves "HARNESS-179 AC-1: a plain file at the scratch path, no entry heading, an owner and a block" D-13
h176_story D-13 REVIEW "$H179_WHOLE"
h176_set D-13 DONE
h176_refused "HARNESS-179 AC-1 control: the same section without the block" D-13 "$H176_WHAT_WHOLE" "$H176_HOW_WHOLE"

H179_OPEN='## Deferred verifications

<!-- a comment that is never closed'
h176_story D-14 REVIEW "$H179_OPEN"
h176_set D-14 DONE
h176_moves "HARNESS-179 AC-2: a plain file at the scratch path, and only a comment that is never closed" D-14
rm -f "$H176_ENV" "$H176_SCRATCH"
h176_story D-14 REVIEW "$H179_OPEN"
h176_set D-14 DONE
h176_moves "HARNESS-179 AC-2 control: the same section, nothing at the scratch path" D-14
rm -f "$H176_ENV"

# 300 digits make a file name longer than the 255 a file system takes, so DV-1 is
# written and this one is not. The text is told whole: the id is not in it.
h176_story D-15 REVIEW "$H176_DV1
**DV-$(printf '%0300d' 0 | tr 0 9). A name too long to be a file.** Owner: GATES."
h176_set D-15 DONE
h176_refused "HARNESS-179 AC-4: an entry whose name is too long to be a file" D-15 "$H176_WHAT_SPLIT" "$H176_HOW_SPLIT"
h176_story D-15 REVIEW "$H176_DV1
**DV-2. A name short enough.** Owner: GATES.$H176_RESULT"
h176_set D-15 DONE
h176_moves "HARNESS-179 AC-4 control: the second entry headed DV-2, with a block" D-15
rm -f "$H176_ENV"

describe "HARNESS-176 AC-5: one reading, two callers"

# h176_defs <file>   How often the file defines each name, and how many of its
# lines hold the text of the heading expression.
h176_defs() {
  awk 'BEGIN { n = split("dv_verdicts has_owner has_waiver has_pasted_output owned_by_review section has_content strip_comments", N, " ") }
    { for (i = 1; i <= n; i++) if ($0 ~ ("^[[:space:]]*(function[[:space:]]+)?" N[i] "[[:space:]]*([(][[:space:]]*[)]|[{])")) C[i]++
      if (index($0, "\\*\\*DV-[0-9]")) x++ }
    END { for (i = 1; i <= n; i++) printf "%s %d, ", N[i], C[i]; printf "expression %d\n", x }' "$REPO_ROOT/$1"
}
h176_five() { h176_defs "$1" | sed -e 's/section .*expression/expression/'; }
# lib.sh gains none of the last three names (C-1): two scripts define their own.
assert_eq "HARNESS-176 AC-5: lib.sh defines the reading and its four predicates, each once, and none of the names the scripts keep" \
  "dv_verdicts 1, has_owner 1, has_waiver 1, has_pasted_output 1, owned_by_review 1, section 0, has_content 0, strip_comments 0" \
  "$(h176_defs .claude/hooks/lib.sh | sed -e 's/, expression.*//')"
for _s in scripts/check-boundaries.sh scripts/phase.sh; do
  assert_eq "HARNESS-176 AC-5: $_s defines none of the five and does not hold the heading expression" \
    "dv_verdicts 0, has_owner 0, has_waiver 0, has_pasted_output 0, owned_by_review 0, expression 0" "$(h176_five "$_s")"
done

describe "HARNESS-176 AC-6: the two texts say what happens to an entry owned by REVIEW"

# h176_times <needle>   How often stdin, runs of whitespace collapsed, holds it.
h176_times() {
  tr -s ' \t\r\n' '    ' | H176_N="$1" awk '{ s = s $0 } END { n = ENVIRON["H176_N"]; while ((i = index(s, n)) > 0) { c++; s = substr(s, i + length(n)) } print c + 0 }'
}
H176_PROC="$REPO_ROOT/.claude/harness/procedure.md"
H176_SKILL="$REPO_ROOT/.claude/skills/story-authoring/SKILL.md"
# Each new text with the first words of what the paragraph goes on to say.
H176_NEW_PROC='`check-boundaries.sh` refuses a PR in which an entry names no phase, or that reaches REVIEW with an entry that has neither a pasted result nor an explicit `WAIVED`. An entry owned by REVIEW may wait for the open pull request: it is noted there, and `phase.sh set <id> DONE` refuses the story while any entry has neither a result nor a waiver. Before that check existed the one story that ran its deferred control'
H176_OLD_PROC='whose block names no phase, or that reaches REVIEW with neither a pasted result nor an explicit `WAIVED`; before that check existed'
H176_NEW_SKILL='`check-boundaries.sh` refuses a PR in which an entry of `## Deferred verifications` names no phase, or that reaches REVIEW with an entry that has neither a pasted result nor an explicit `WAIVED` and a reason. An entry owned by REVIEW may wait for the open pull request: it is noted there, and `phase.sh set <id> DONE` refuses the story while any entry has neither a result nor a waiver. That is deliberate:'
H176_OLD_SKILL='names no phase, or that reaches REVIEW with neither a pasted result'
# The PLANNED part, cut as `bash scripts/procedure.sh <id> --parts PLANNED` cuts it.
assert_eq "HARNESS-176 AC-6: the PLANNED part of procedure.md holds C-5's text once, whole" 1 \
  "$(awk 'index($0, "**PLANNED → RED.**") == 1 { on = 1 } index($0, "**RED → GREEN.**") == 1 { on = 0 } on' "$H176_PROC" | h176_times "$H176_NEW_PROC")"
assert_eq "HARNESS-176 AC-6: procedure.md no longer holds the old clause" 0 "$(h176_times "$H176_OLD_PROC" < "$H176_PROC")"
assert_eq "HARNESS-176 AC-6: story-authoring's SKILL.md holds C-5's text once, whole" 1 "$(h176_times "$H176_NEW_SKILL" < "$H176_SKILL")"
assert_eq "HARNESS-176 AC-6: story-authoring's SKILL.md no longer holds the old clause" 0 "$(h176_times "$H176_OLD_SKILL" < "$H176_SKILL")"

# ---------------------------------------------------------------------------
# HARNESS-177. `phase.sh set <id> DONE` refuses a story whose recorded gate run
# left a gate BLOCKED while no line of the story carries that gate's id and a URL
# (Contract C-3), through the reading check-boundaries.sh judges a pull request
# with (C-1). In HARNESS-176's fixture, with its h176_set, h176_changed,
# h176_lines, h176_holding and h176_times.
#
# Every story here ends in a ## Regressions that quotes a second blocked record,
# of a gate `lint` with no run line: a reading that ran past the end of
# ## Gate results, or over the whole file, would refuse where it must not, or
# name `lint` where it must.

H177_QUOTED="## Regressions

$GATE_MARKER

    result: blocked (1 required gate(s) could not run; 0 ran, 0 unconfigured, 0 known)

    BLOCKED      lint (0s, exit 101, could not launch: could not execute process) -> .claude/state/gate-logs/lint.log"

# h177_story <id> <phase> <record> [notes] [context] [type] [section]   <record>
# is a ## Gate results section, its heading included, or nothing.
h177_story() {
  h176_f="$H176/docs/backlog/stories/$1.md"
  {
    printf -- '---\nid: %s\ntitle: Fixture story\nslug: fixture\ntype: %s\nstatus: todo\nphase: %s\nbranch: story/%s-fixture\n---\n\n' "$1" "${6:-feature}" "$2" "$1"
    printf -- '## Context\n\n%s\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n\n%s\n\n%s\n\n## Notes\n\n%s\n\n%s\n' \
      "${5:-}" "${7:-}" "$3" "${4:-}" "$H177_QUOTED"
  } > "$h176_f"
}

# h177_record   project.conf's gates on stdin: the ## Gate results the real
# gates.sh writes for them, in H177_REC, and its exit status in H177_RC.
h177_record() {
  write_conf "$H176"
  h177_story E-0 GREEN '## Gate results'
  git -C "$H176" add -A >/dev/null 2>&1
  git -C "$H176" -c user.email=t@t -c user.name=t commit -qm "E-0 conf" >/dev/null 2>&1
  ( cd "$H176" && bash scripts/gates.sh --story E-0 >/dev/null 2>&1 ); H177_RC=$?
  H177_REC="$(awk '/^## / { on = ($0 == "## Gate results") } on' "$h176_f")"
}
# h177_premise <which> <exit> <first word of result> <BLOCKED ids, in the record's order>
h177_premise() {
  assert_eq "HARNESS-177 (C-6) premise: gates.sh wrote $1" \
    "exit $2, 1 marker line(s), result: $3, BLOCKED: $4" \
    "exit $H177_RC, $(h176_lines "$H177_REC" "$GATE_MARKER") marker line(s), result: $(awk '$1 == "result:" { print $2; exit }' <<<"$H177_REC"), BLOCKED: $(awk '$1 == "BLOCKED" { printf "%s%s", s, $2; s = " " }' <<<"$H177_REC")"
}

describe "HARNESS-177: the three gate records, written by gates.sh"

git -C "$H176" checkout -q -b story/E-0-fixture
H177_UNIT="gate     | unit  | required | . | printf 'Tests  47 passed (47)\\n'
evidence | unit  | Tests +[1-9][0-9]* passed
evidence | types | Tests +[1-9][0-9]* passed"
H177_CANNOT="printf 'error: could not execute process (never executed)\\n'; exit 101"
h177_record <<<"$H177_UNIT
gate     | types | required | . | $H177_CANNOT"
h177_premise "a blocked record for types" 3 blocked types
H177_ONE="$H177_REC"
h177_record <<<"$H177_UNIT
gate     | types | required | . | $H177_CANNOT
gate     | build | required | . | $H177_CANNOT
evidence | build | Tests +[1-9][0-9]* passed"
h177_premise "a blocked record for types and then build" 3 blocked "types build"
H177_TWO="$H177_REC"
# Last, so that .claude/state/last-gate-run says pass while every refusal below
# is decided: the story file is the record, not that stamp (C-3).
h177_record <<<"$H177_UNIT
gate     | types | required | . | printf 'Tests  3 passed (3)\\n'"
h177_premise "a record that passes" 0 pass ""
H177_PASS="$H177_REC"
rm -f "$H176/docs/backlog/stories/E-0.md" "$H176_ENV"

H177_URL='https://github.com/o/r/actions/runs/412'
H177_PENDING='1. PO decision: types is BLOCKED by the environment; types pending CI.'
H177_RUN="2. types passed on CI: $H177_URL"
# C-3's two cases, <what> and <how>.
h177_what() { printf 'the story quotes no CI run for %s, which its recorded gate run left BLOCKED' "$1"; }
H177_HOW="Quote the pull request's CI run in ## Notes: for each gate, one line that carries the gate id and the run's URL."
H177_WHAT_UNNAMED='## Gate results says blocked and no BLOCKED line in it names a gate, so no gate was judged'
H177_HOW_UNNAMED="That record is written by bash scripts/gates.sh and never by hand: run it again on the story's branch."

# h177_refused <label> <id> <what> <how>   As the criteria define "Refused".
h177_refused() {
  assert_eq "HARNESS-177 $1: phase.sh set DONE refuses, exit 1 and C-3's three lines on stderr" \
    "exit 1, 0 line(s) say $2 -> DONE
error: $2 cannot be set to DONE: $3. Nothing was changed.
$4 The story file is read as it is on disk, so nothing has to be committed first.
If closing the story anyway is a deliberate decision, record why in its ## Notes. The user may decide to go on:  bash scripts/phase.sh set $2 DONE --force" \
    "exit $d_rc, $(h176_lines "$d_out" "$2 -> DONE") line(s) say $2 -> DONE
$d_err"
  assert_eq "HARNESS-177 $1: and the refusal changed neither the story file nor current-story.env" nothing "$(h176_changed)"
}
# h177_moves <label> <id>   As the criteria define "Moves".
h177_moves() {
  assert_eq "HARNESS-177 $1: it moves" \
    "exit 0, first line [$2 -> DONE], phase: DONE, 0 override line(s)" \
    "exit $d_rc, first line [$(awk 'NR == 1' <<<"$d_out")], phase: $(frontmatter_value "$h176_f" phase), $(h176_holding "$d_out
$d_err" 'warning: --force overrides the pending CI') override line(s)"
  rm -f "$H176_ENV"
}
# h177_forced <label> <id> <warnings>   The last run closed the story, and its
# stdout begins with those lines, whole, and then `<id> -> DONE`.
h177_forced() {
  assert_eq "HARNESS-177 $1: --force moves it after the warning, whole, on stdout" \
    "exit 0, phase: DONE, 1 line(s) override the pending CI check
$3
$2 -> DONE" \
    "exit $d_rc, phase: $(frontmatter_value "$h176_f" phase), $(h176_holding "$d_out
$d_err" 'warning: --force overrides the pending CI') line(s) override the pending CI check
$(awk -v d="$2 -> DONE" '{ print } $0 == d { exit }' <<<"$d_out")"
  rm -f "$H176_ENV"
}
h177_warning() { printf 'warning: --force overrides the pending CI check (%s)' "$1"; }

describe "HARNESS-177 AC-1: a blocked gate with no run line stops the close, by name"

h177_story E-1 REVIEW "$H177_ONE" "$H177_PENDING"
h176_set E-1 DONE
h177_refused "AC-1: types is pending CI and no run is quoted" E-1 "$(h177_what types)" "$H177_HOW"
h177_story E-2 REVIEW "$H177_ONE"
h176_set E-2 DONE
h177_refused "AC-1: neither a pending line nor a run line" E-2 "$(h177_what types)" "$H177_HOW"
h177_story E-3 REVIEW "$H177_TWO" "$H177_PENDING"
h176_set E-3 DONE
h177_refused "AC-1: types and then build are blocked, and neither has a run line" E-3 "$(h177_what "build, types")" "$H177_HOW"
h177_story E-3 REVIEW "$H177_TWO" "2. build passed on CI: $H177_URL"
h176_set E-3 DONE
h177_refused "AC-1: of the two, build has a run line" E-3 "$(h177_what types)" "$H177_HOW"

h177_story E-1 REVIEW "$H177_ONE" "$H177_PENDING"
set_phase "$H176" RED
h176_set E-1 DONE
h177_refused "AC-1: with the lock on another story" E-1 "$(h177_what types)" "$H177_HOW"
rm -f "$H176_ENV"

h177_story E-1 REVIEW "$H177_ONE" "$H177_PENDING
$H177_RUN"
h176_set E-1 DONE
h177_moves "AC-1 control: the first fixture with a run line added" E-1

describe "HARNESS-177 AC-2: the run line does not have to be committed"

h177_story E-4 REVIEW "$H177_ONE" "$H177_PENDING"
git -C "$H176" add -A >/dev/null 2>&1
git -C "$H176" -c user.email=t@t -c user.name=t commit -qm "E-4" >/dev/null 2>&1
h176_set E-4 DONE
h177_refused "AC-2 control: committed with no run line" E-4 "$(h177_what types)" "$H177_HOW"
rm -f "$H176_ENV"
h177_story E-4 REVIEW "$H177_ONE" "$H177_PENDING
$H177_RUN"
assert_eq "HARNESS-177 AC-2 premise: with the run line, the story file is changed and not committed" \
  " M docs/backlog/stories/E-4.md" "$(git -C "$H176" status --short -- docs/backlog/stories/E-4.md)"
h176_set E-4 DONE
h177_moves "AC-2: with the run line in the working tree only" E-4

describe "HARNESS-177 AC-3: --force overrides it and says so"

h177_story E-5 REVIEW "$H177_ONE" "$H177_PENDING"
h176_set E-5 DONE --force
h177_forced "AC-3: types has no run line" E-5 "$(h177_warning "$(h177_what types)")"
h177_story E-5 REVIEW "$H177_TWO" "$H177_PENDING"
h176_set E-5 DONE --force
h177_forced "AC-3: build and types have no run line" E-5 "$(h177_warning "$(h177_what "build, types")")"
h177_story E-5 REVIEW "$H177_ONE" "$H177_RUN"
h176_set E-5 DONE --force
h177_moves "AC-3 control: --force where the run is quoted" E-5

describe "HARNESS-177 AC-4: what is judged, and what is not"

h177_story E-6 REVIEW ""
h176_set E-6 DONE
h177_moves "AC-4, 1: no ## Gate results at all" E-6

# The section new-story.sh writes, cut out of a story it wrote.
( cd "$H176" && bash scripts/new-story.sh N-2 "A new story" >/dev/null 2>&1 )
H177_TPL="$(awk '/^## / { on = ($0 == "## Gate results") } on' "$H176/docs/backlog/stories/N-2.md")"
rm -f "$H176/docs/backlog/stories/N-2.md"
assert_eq "HARNESS-177 AC-4, 2 premise: new-story.sh writes the section, and it is one comment" \
  "## Gate results, comment opens, comment closes last" \
  "$(awk 'NR == 1 { h = $0 } NF && NR > 1 { if (!f) f = $0; l = $0 }
     END { print h ", " (index(f, "<!--") == 1 ? "comment opens" : "[" f "]") ", " (l ~ /-->$/ ? "comment closes last" : "[" l "]") }' <<<"$H177_TPL")"
h177_story E-6 REVIEW "$H177_TPL"
h176_set E-6 DONE
h177_moves "AC-4, 2: the section as new-story.sh writes it" E-6
h177_story E-6 REVIEW "## Gate results"
h176_set E-6 DONE
h177_moves "AC-4, 2: the heading with nothing under it" E-6

h177_story E-6 REVIEW "$H177_PASS" "$H177_PENDING"
h176_set E-6 DONE
h177_moves "AC-4, 3: a record that passes, and a pending line" E-6
h177_story E-6 REVIEW "$H177_ONE" "$H177_PENDING" "" spike
h176_set E-6 DONE
h177_moves "AC-4, 4: a spike with the blocked record" E-6

# 5 to 7 are the record with one line taken out or changed, by hand on purpose:
# gates.sh cannot be made to write them.
H177_UNNAMED="$(awk '$1 != "BLOCKED"' <<<"$H177_ONE")"
h177_story E-7 REVIEW "$H177_UNNAMED" "$H177_PENDING"
h176_set E-7 DONE
h177_refused "AC-4, 5: the record says blocked and names no gate" E-7 "$H177_WHAT_UNNAMED" "$H177_HOW_UNNAMED"
h176_set E-7 DONE --force
h177_forced "AC-4, 5: the record says blocked and names no gate" E-7 "$(h177_warning "$H177_WHAT_UNNAMED")"
h177_story E-7 REVIEW "$(awk -v m="$GATE_MARKER" '$0 != m' <<<"$H177_ONE")" "$H177_PENDING"
h176_set E-7 DONE
h177_moves "AC-4, 6: the record without gates.sh's marker" E-7
h177_story E-7 REVIEW "$(awk '$1 == "result:" { $0 = "    result: fail (1 required gate(s) failed, 1 blocked)" } 1' <<<"$H177_ONE")" "$H177_PENDING"
h176_set E-7 DONE
h177_moves "AC-4, 7: the record says fail and a gate in it was blocked" E-7

# Only DONE is judged. The last line is the twin: the same file, set to DONE,
# is told of the CI run in C-3's first two lines.
h177_story E-8 REVIEW "$H177_ONE" "$H177_PENDING"
git -C "$H176" checkout -q -b story/E-8-fixture
for _ph in RED GREEN GATES REVIEW PLANNED; do
  h176_set E-8 "$_ph"
  assert_eq "HARNESS-177 AC-4, 8: set to $_ph on its own branch, the phase is set and nothing is said of a CI run" \
    "exit 0, first line [E-8 -> $_ph], phase: $_ph, 0 line(s) hold CI run" \
    "exit $d_rc, first line [$(awk 'NR == 1' <<<"$d_out")], phase: $(frontmatter_value "$h176_f" phase), $(h176_holding "$d_out
$d_err" 'CI run') line(s) hold CI run"
done
h176_set E-8 DONE
assert_eq "HARNESS-177 AC-4, 8 control: the same story set to DONE is told of the CI run, in two lines" 2 \
  "$(h176_holding "$d_out
$d_err" 'CI run')"
rm -f "$H176_ENV"

h177_story E-9 DONE "$H177_ONE" "$H177_PENDING"
h176_set E-9 DONE
h177_refused "AC-4, 9: a story that already says phase: DONE" E-9 "$(h177_what types)" "$H177_HOW"
rm -f "$H176_ENV"

h177_story E-10 REVIEW "$H177_ONE" "$H177_PENDING
$H177_URL ran types"
h176_set E-10 DONE
h177_moves "AC-4, 10: the URL before the gate id" E-10
h177_story E-10 REVIEW "$H177_ONE" "$H177_PENDING" "$H177_URL ran types"
h176_set E-10 DONE
h177_moves "AC-4, 10: the same line in ## Context" E-10
h177_story E-10 REVIEW "$H177_ONE" "$H177_PENDING
types
$H177_URL"
h176_set E-10 DONE
h177_refused "AC-4, 10: the gate id on one line and the URL on the next" E-10 "$(h177_what types)" "$H177_HOW"
rm -f "$H176_ENV"

h177_story E-11 REVIEW "$H177_ONE" "$H177_PENDING" "" "" "$H176_ONE"
h176_set E-11 DONE
h177_refused "AC-4, 11: a deferred verification stops it first, alone" E-11 "${H176_WHAT_ENTRY}DV-2" "$H176_HOW_ENTRY"
h176_set E-11 DONE --force
h177_forced "AC-4, 11: both checks, HARNESS-176's first" E-11 \
  "warning: --force overrides the deferred verifications check (${H176_WHAT_ENTRY}DV-2)
$(h177_warning "$(h177_what types)")"

describe "HARNESS-177 (C-1): what blocked_gate_verdicts prints"

# h177_verdicts <id>   Its lines, tabs shown as commas, and its exit status.
h177_verdicts() {
  local out rc
  out="$(blocked_gate_verdicts "$H176/docs/backlog/stories/$1.md" 2>&1)"; rc=$?
  printf '%s\nexit %s' "$(tr '\t' ',' <<<"$out")" "$rc"
}
# The words of each line in capitals: both expressions ignore case.
h177_story E-12 REVIEW "$H177_TWO" "BUILD is PENDING CI
HTTPS://EXAMPLE.COM/412 ran TYPES"
assert_eq "HARNESS-177 (C-1): one line per gate, sorted, with what the story says of each" \
  "gate,build,pending,norun
gate,types,unsaid,run
exit 0" "$(h177_verdicts E-12)"
h177_story E-12 REVIEW "## Gate results (local)${H177_UNNAMED#'## Gate results'}"
assert_eq "HARNESS-177 (C-1): the heading is read by its beginning, and a record that names no gate is unnamed" \
  "unnamed
exit 0" "$(h177_verdicts E-12)"
h177_story E-12 REVIEW "$H177_PASS"
assert_eq "HARNESS-177 (C-1): nothing for a record that passes, and still status 0" "
exit 0" "$(h177_verdicts E-12)"

describe "HARNESS-177 AC-5: one reading, two callers"

# h177_holds <file>   How often it defines the reading, and how many of its lines
# hold the text of each expression.
h177_holds() {
  awk '/^[[:space:]]*(function[[:space:]]+)?blocked_gate_verdicts[[:space:]]*([(][[:space:]]*[)]|[{])/ { d++ }
    index($0, "https?://") { u++ } index($0, "BLOCKED[[:space:]]+") { b++ }
    END { printf "defined %d, https?:// %d, BLOCKED[[:space:]]+ %d", d, u, b }' "$REPO_ROOT/$1"
}
assert_eq "HARNESS-177 AC-5: lib.sh defines blocked_gate_verdicts, once" "defined 1" \
  "$(h177_holds .claude/hooks/lib.sh | sed -e 's/,.*//')"
for _s in scripts/check-boundaries.sh scripts/phase.sh; do
  assert_eq "HARNESS-177 AC-5: $_s neither defines the reading nor holds its two expressions" \
    "defined 0, https?:// 0, BLOCKED[[:space:]]+ 0" "$(h177_holds "$_s")"
done

describe "HARNESS-177 AC-6: the three sentences name what refuses at DONE"

# h177_text <file> <where> <new> <old>
h177_text() {
  assert_eq "HARNESS-177 AC-6: $2 holds C-5's new text once, whole" 1 "$(h176_times "$3" < "$REPO_ROOT/$1")"
  assert_eq "HARNESS-177 AC-6: $2 no longer holds the old text" 0 "$(h176_times "$4" < "$REPO_ROOT/$1")"
}
h177_text .claude/harness/procedure.md "procedure.md, step 4 of the BLOCKED list," \
  'path exists rather than a waiver. `phase.sh set <id> DONE` enforces this.' \
  '`check-boundaries.sh` enforces this at DONE.'
h177_text .claude/harness/procedure.md "procedure.md, the paragraph on CI timings," \
  'and the run URL, or `phase.sh` refuses to call the story DONE.' \
  'or `check-boundaries.sh` refuses to call the story DONE.'
h177_text .claude/skills/quality-gates/SKILL.md "quality-gates's SKILL.md" \
  'path exists rather than a waiver, and `phase.sh set <id> DONE` enforces it.' \
  'and `check-boundaries.sh` enforces it.'

describe "HARNESS-180 AC-4: complete-story.md says what is quoted at DONE, and where"

# The bullet on a BLOCKED gate, up to the next bullet. The text is typed from
# the story's Contract, C-3.
H180_CMD="$REPO_ROOT/.claude/commands/complete-story.md"
H180_NEW='The path — a PO decision recorded in the story'"'"'s `## Notes`, REVIEW with the gate *pending CI*, DONE only once the PR'"'"'s CI run for it is quoted there, on one line carrying the gate id and the run URL — is in `/advance-story`.'
assert_eq "HARNESS-180 AC-4: the bullet on a BLOCKED gate holds C-3's text once, whole" 1 \
  "$(awk 'index($0, "- **") == 1 { on = (index($0, "- **A required gate that reports `BLOCKED` (exit 3)") == 1) } on' "$H180_CMD" | h176_times "$H180_NEW")"
assert_eq "HARNESS-180 AC-4: complete-story.md no longer sends anyone to a CI log" 0 "$(h176_times 'CI log' < "$H180_CMD")"

summary "phase"
