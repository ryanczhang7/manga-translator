#!/usr/bin/env bash
# Tests for scripts/selftest-needed.sh (HARNESS-075): does this story's diff
# touch a path `classify.sh` calls `harness`? `run` (exit 0) when it does, or
# when the diff cannot be computed; `skip` (exit 1) when it does not.
#
# THE LINES ARE READ OUT, NOT DERIVED (story, Contract, "Output"). Every
# expected line below is written out whole, with the em dash, and compared
# WHOLE with assert_eq: `selftest-needed: run` is a prefix of the fail-toward-
# run lines too, so a floating `run` needle would be satisfied by the script
# failing to compute anything. The only value read from the fixture is the
# merge-base's short SHA, via `git rev-parse --short` on the ref the fixture
# itself arranged - never via the script's own enumeration.
#
# EVERY CASE IS RUN TWICE: from the fixture root and from its `src/`
# subdirectory, because the script must `cd` to the top level first (Contract,
# "Changed set"). A script that ran `git diff` relative to the cwd would list
# the same paths but `ls-files --others` would not, and a subdirectory run is
# what tells them apart.
#
# THE CONTROLS. The AC-2 skip and the AC-1 mixed diff differ by exactly one
# committed path, `scripts/z.sh`, so a run/skip decided by count (or by "any
# change at all") cannot pass both. The explicit-base and origin/main cases each
# carry a second reading against the other ref, which must give the OTHER
# answer - that is what makes "the ref was used" observable.
#
# THE RED SHAPE. scripts/selftest-needed.sh does not exist in RED, so every
# `bash <script>` exits 127 with empty stdout. One named assertion says so
# first; every case runs regardless, and every assertion is unconditional, so
# the executed count is the same in RED and GREEN.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
FIXES=()
cleanup() { local f; rm -rf "$WORK"; for f in "${FIXES[@]}"; do rm -rf "$f"; done; }
trap cleanup EXIT

# --- fixture helpers ----------------------------------------------------------

gitc() { git -C "$d" -c user.email=t@t -c user.name=t "$@"; }

# new_fixture   d := a fresh make_project_fixture, its one commit on `main`.
new_fixture() {
  d="$(make_project_fixture)"; FIXES+=("$d")
  gitc branch -M main >/dev/null 2>&1
}

# story_branch   Check out a story branch at the current HEAD.
story_branch() { gitc checkout -q -b story/T-1-fixture >/dev/null 2>&1; }

# put <rel> [content]   Write a file in the fixture, making its directory.
put() {
  mkdir -p "$(dirname "$d/$1")"
  printf '%s\n' "${2:-x}" > "$d/$1"
}

# commit_all <msg>
commit_all() { gitc add -A >/dev/null 2>&1; gitc commit -qm "$1" >/dev/null 2>&1; }

# short <ref>   The ref's short SHA, as `git rev-parse --short` prints it.
short() { gitc rev-parse --short "$1" 2>/dev/null; }

CEIL=""   # GIT_CEILING_DIRECTORIES for the run; empty = none

# run_sn <cwd> [args...]   Runs the fixture's copy of the script from <cwd>.
# RC := exit status, OL := stdout lines (CR stripped), FIRST := OL[0],
# NOUT := stdout line count, ERR := stderr.
run_sn() {
  local cwd="$1" i; shift
  ( cd "$cwd" && GIT_CEILING_DIRECTORIES="$CEIL" bash "$SN" "$@" ) >"$WORK/o" 2>"$WORK/e"
  RC=$?
  OL=(); mapfile -t OL < "$WORK/o"
  for i in "${!OL[@]}"; do OL[$i]="${OL[$i]%$'\r'}"; done
  NOUT="${#OL[@]}"; FIRST="${OL[0]-}"
  ERR=""; [ -s "$WORK/e" ] && ERR="$(cat "$WORK/e")"
}

# expect <label> <rc> <line> <quiet:yes|no> [args...]   Run from the fixture
# root and from src/, and assert each time: the exit status, the whole first
# line, exactly one stdout line, and - when <quiet> is yes, the run/skip paths -
# nothing on stderr (Contract, "Output").
expect() {
  local label="$1" rc="$2" line="$3" quiet="$4" where cwd
  shift 4
  for where in root subdir; do
    cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
    run_sn "$cwd" "$@"
    assert_eq "$label [from $where]: exits $rc" "$rc" "$RC"
    assert_eq "$label [from $where]: the first line is exactly the pinned line" "$line" "$FIRST"
    assert_eq "$label [from $where]: stdout is exactly one line" 1 "$NOUT"
    [ "$quiet" = yes ] && assert_eq "$label [from $where]: nothing on stderr" "" "$ERR"
  done
  return 0
}

SUBDIR=src
D='—'   # the em dash the Contract pins
CI_TAIL='; the full self-test still runs in CI: on the PR, or on its schedule where the workflow uses --ci'

# ---------------------------------------------------------------------------
describe "the script exists"

assert_eq "scripts/selftest-needed.sh exists in this repository" \
  "" "$([ -f "$REPO_ROOT/scripts/selftest-needed.sh" ] || printf 'missing')"

# ---------------------------------------------------------------------------
describe "AC-1: a harness path among the story's changes answers run, exit 0"

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "add x"
expect "a COMMITTED new scripts/x.sh answers run and names it" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/x.sh" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put .claude/tests/project-x.test.sh 'true'; gitc add .claude/tests/project-x.test.sh >/dev/null 2>&1
expect "an UNCOMMITTED (staged) .claude/tests/project-x.test.sh answers run and names it" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): .claude/tests/project-x.test.sh" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put .github/workflows/ci.yml 'on: push'
expect "an UNTRACKED .github/workflows/ci.yml answers run and names it" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): .github/workflows/ci.yml" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"
put CLAUDE.md '# rules'; commit_all "add CLAUDE.md"; story_branch
put CLAUDE.md '# rules, edited'
expect "an unstaged edit to CLAUDE.md answers run and names it" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): CLAUDE.md" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"
put scripts/y.sh '#!/usr/bin/env bash'; commit_all "add y"; story_branch
rm -f "$d/scripts/y.sh"
expect "a DELETED scripts/y.sh answers run and names it: classification is by path" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/y.sh" yes

# The mixed diff, and AC-2's control: the AC-2 skip's six paths plus one
# committed harness path. An ignored untracked file sits beside them and is not
# a changed path (ls-files --exclude-standard).
mixed_paths() {
  put src/app.ts 'export const a = 1'
  put src/app.test.ts 'test("a", () => {})'
  put docs/wiki/x.md '# x'
  put package.json '{}'
  put .dockerignore '.claude'
  put vendor/lib.js 'module.exports = 1'
}
new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
mixed_paths; put scripts/z.sh '#!/usr/bin/env bash'; commit_all "mixed"
put node_modules/pkg/index.js 'ignored'
expect "a mixed diff whose ONLY harness path is scripts/z.sh, beside source, test, docs, manifest, config and vendor paths, answers run (AC-2's control)" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/z.sh" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/c.sh; put scripts/a.sh; put scripts/b.sh; commit_all "three"
expect "exactly three harness paths are all listed, in sort order, with no \`+N more\`" 0 \
  "selftest-needed: run $D 3 harness path(s) changed against main (merge-base $(short main)): scripts/a.sh, scripts/b.sh, scripts/c.sh" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/d.sh; put scripts/c.sh; put scripts/a.sh; put scripts/b.sh; commit_all "four"
expect "four harness paths list the first three in sort order, then \`, +1 more\`" 0 \
  "selftest-needed: run $D 4 harness path(s) changed against main (merge-base $(short main)): scripts/a.sh, scripts/b.sh, scripts/c.sh, +1 more" yes

# ---------------------------------------------------------------------------
describe "AC-2: no harness path among the changes answers skip, exit 1"

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
mixed_paths; commit_all "no harness"
put node_modules/pkg/index.js 'ignored'
expect "source, test, docs, manifest, config and vendor paths only (and an ignored untracked file) answer skip with the count and the base" 1 \
  "selftest-needed: skip $D no harness path among 6 changed path(s) against main (merge-base $(short main))$CI_TAIL" yes

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
expect "a branch with no changes at all answers skip with \`0 changed path(s)\`" 1 \
  "selftest-needed: skip $D no harness path among 0 changed path(s) against main (merge-base $(short main))$CI_TAIL" yes

# ---------------------------------------------------------------------------
describe "AC-3: when the diff cannot be computed, it answers run, exit 0"

new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch -M trunk >/dev/null 2>&1; story_branch
put src/app.ts 'export const a = 1'; commit_all "source only"
expect "neither origin/main nor main resolves: run, saying so" 0 \
  "selftest-needed: run $D cannot compute the diff: no origin/main or main to compare against; defaulting to run" no

# An unrelated-history `main`: a root commit of the empty tree, made with
# plumbing so the story branch's checkout is never disturbed.
new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch -M story/T-1-fixture >/dev/null 2>&1
put src/app.ts 'export const a = 1'; commit_all "source only"
empty_tree="$(gitc mktree </dev/null 2>/dev/null)"
unrelated="$(gitc commit-tree "$empty_tree" -m unrelated 2>/dev/null)"
gitc update-ref refs/heads/main "$unrelated" >/dev/null 2>&1
assert_eq "precondition: main exists and shares no history with the story branch" \
  "1:1" "$(gitc rev-parse --verify -q main >/dev/null 2>&1 && printf 1):$(gitc merge-base main HEAD >/dev/null 2>&1 || printf 1)"
expect "main resolves but \`git merge-base\` fails: run, naming the base" 0 \
  "selftest-needed: run $D cannot compute the diff: no merge base with main; defaulting to run" no

# Not a git checkout: the scripts, hooks and confs, with no .git anywhere up
# to the ceiling.
nd="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"; FIXES+=("$nd")
mkdir -p "$nd/.claude" "$nd/$SUBDIR"
cp -r "$REPO_ROOT/scripts" "$nd/scripts"
cp -r "$REPO_ROOT/.claude/hooks" "$nd/.claude/hooks"
cp -r "$REPO_ROOT/.claude/harness" "$nd/.claude/harness"
CEIL="$(dirname "$nd")"
assert_eq "precondition: the directory is not inside any git checkout" \
  "no" "$(cd "$nd" && GIT_CEILING_DIRECTORIES="$CEIL" git rev-parse --show-toplevel >/dev/null 2>&1 && printf yes || printf no)"
d="$nd"; SN="$d/scripts/selftest-needed.sh"
expect "outside any git checkout: run, saying so" 0 \
  "selftest-needed: run $D cannot compute the diff: not a git checkout; defaulting to run" no
CEIL=""

# ---------------------------------------------------------------------------
describe "AC-3: an explicit base ref is used in place of the resolution"

# main has moved past `release` with a harness commit; the story branch adds a
# source file. Against main: one changed path, no harness (skip). Against
# release: the harness commit too (run). The two refs give different answers.
new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch release >/dev/null 2>&1
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "harness on main"
story_branch; put src/app.ts 'export const a = 1'; commit_all "source"
expect "\`selftest-needed.sh release\` diffs against release and says \`against release\`" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against release (merge-base $(short release)): scripts/x.sh" yes release
expect "control: the same fixture with no argument resolves main and gives the other answer" 1 \
  "selftest-needed: skip $D no harness path among 1 changed path(s) against main (merge-base $(short main))$CI_TAIL" yes

# ---------------------------------------------------------------------------
describe "AC-3: origin/main is preferred over main when both resolve"

# origin/main is a plain ref one commit behind main (no network). Against
# origin/main the harness commit on main is in the diff (run); against main it
# is not (skip).
new_fixture; SN="$d/scripts/selftest-needed.sh"
behind="$(gitc rev-parse HEAD 2>/dev/null)"
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "harness on main"
gitc update-ref refs/remotes/origin/main "$behind" >/dev/null 2>&1
story_branch; put src/app.ts 'export const a = 1'; commit_all "source"
expect "with both refs present and no argument, origin/main is the base" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against origin/main (merge-base $(short origin/main)): scripts/x.sh" yes
expect "control: \`selftest-needed.sh main\` on the same fixture gives the other answer" 1 \
  "selftest-needed: skip $D no harness path among 1 changed path(s) against main (merge-base $(short main))$CI_TAIL" yes main

# ---------------------------------------------------------------------------
describe "Contract: a second argument, or a \`-\`-prefixed one, is a usage error, exit 2"

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
run_sn "$d" main extra
assert_eq "two arguments exit 2" 2 "$RC"
assert_eq "two arguments print nothing on stdout" 0 "$NOUT"
assert_eq "two arguments say why on stderr" yes "$([ -n "$ERR" ] && printf yes || printf no)"
run_sn "$d" --help
assert_eq "a \`-\`-prefixed argument exits 2" 2 "$RC"
assert_eq "a \`-\`-prefixed argument prints nothing on stdout" 0 "$NOUT"
assert_eq "a \`-\`-prefixed argument says why on stderr" yes "$([ -n "$ERR" ] && printf yes || printf no)"

# ---------------------------------------------------------------------------
# HARNESS-075, Return 1 (GATES -> RED, from the diff review, findings 1-4).
# Four wrong-way skips the cases above could not see: the script called by a
# RELATIVE path, a rename, git itself failing, and a non-ASCII name. Every
# other case calls the script by absolute path, so these are the only ones
# that do not.

describe "AC-1 / Contract: called by a relative path from inside the checkout, it still answers run"

new_fixture; story_branch
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "add x"
REL_LINE="selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/x.sh"
for rel in "src|../scripts/selftest-needed.sh" "scripts|selftest-needed.sh"; do
  SN="${rel#*|}"; run_sn "$d/${rel%%|*}"
  assert_eq "\`bash $SN\` from ${rel%%|*}/ exits 0" 0 "$RC"
  assert_eq "\`bash $SN\` from ${rel%%|*}/: the first line is exactly the line the root call gives" "$REL_LINE" "$FIRST"
  assert_eq "\`bash $SN\` from ${rel%%|*}/: stdout is exactly one line" 1 "$NOUT"
  assert_eq "\`bash $SN\` from ${rel%%|*}/: nothing on stderr" "" "$ERR"
done

describe "AC-1: a renamed harness file counts under its OLD name too"

# tools/ is not a harness path (classify.sh calls tools/r.sh `source`), so the
# rename's destination alone answers skip; its source, scripts/r.sh, is the
# one harness path.
new_fixture; SN="$d/scripts/selftest-needed.sh"
put scripts/r.sh '#!/usr/bin/env bash'; commit_all "add r"; story_branch
mkdir -p "$d/tools"; gitc mv scripts/r.sh tools/r.sh >/dev/null 2>&1; commit_all "move r"
assert_eq "precondition: the rename's destination, tools/r.sh, is not a harness path in the fixture" \
  "source" "$(cd "$d" && bash scripts/classify.sh tools/r.sh 2>/dev/null | awk -F'\t' '{ print $1 }')"
expect "a committed \`git mv scripts/r.sh tools/r.sh\` answers run and names scripts/r.sh" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/r.sh" yes

describe "AC-3 / PO decision 3: when git itself fails to list the changes, it answers run"

# A staged harness file, then an index git cannot read: `git diff` and
# `git ls-files` both fail, while rev-parse and merge-base still work. The
# reason text between the prefix and the suffix is the implementer's.
new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/new.sh '#!/usr/bin/env bash'; gitc add scripts/new.sh >/dev/null 2>&1
printf garbage > "$d/.git/index"
assert_eq "precondition: \`git diff\` fails on the corrupted index" \
  "fails" "$(gitc diff --name-only main >/dev/null 2>&1 && printf works || printf fails)"
GF_PRE="selftest-needed: run $D cannot compute the diff: "
GF_SUF="; defaulting to run"
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  run_sn "$cwd"
  assert_eq "a corrupted index [from $where]: exits 0" 0 "$RC"
  assert_eq "a corrupted index [from $where]: the first line begins \`cannot compute the diff: \`" "$GF_PRE" "${FIRST:0:${#GF_PRE}}"
  assert_eq "a corrupted index [from $where]: the first line ends \`; defaulting to run\`" "$GF_SUF" \
    "$([ "${#FIRST}" -ge "${#GF_SUF}" ] && printf '%s' "${FIRST: -${#GF_SUF}}")"
  assert_eq "a corrupted index [from $where]: stdout is exactly one line" 1 "$NOUT"
done

describe "AC-1: a harness path with a non-ASCII name is seen, and named as the filesystem names it"

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
CAFE='.claude/tests/project-café.test.sh'
put "$CAFE" 'true'
assert_eq "precondition: the file exists under its UTF-8 name" "yes" "$([ -f "$d/$CAFE" ] && printf yes || printf no)"
expect "an UNTRACKED $CAFE answers run and names it unquoted" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): $CAFE" yes

# ---------------------------------------------------------------------------
# HARNESS-077: the wrong-way skips HARNESS-075's second diff review left open
# (findings 1-3). Each case has a harness change on the branch, so the only
# correct answers are `run` - and every one of them answers `skip` (or exits
# 1 silently) against the HARNESS-075 script except AC-2, which passes on
# arrival and is earned by the story's DV-2 mutation.
#
# gf_run <cwd> [env...]   Runs the fixture's script from <cwd>, with optional
# `VAR=value` words set for its environment only; sets RC, FIRST, NOUT, ERR as
# run_sn does. gf_assert <label> <where>   Asserts the fail-toward-run SHAPE:
# exit 0, GF_PRE prefix, GF_SUF suffix, one line. The reason text between them
# is the implementer's; stderr is asserted only by the AC-1 case.
gf_run() {   # <cwd> [env...]
  local cwd="$1" i; shift
  ( cd "$cwd" && env "$@" bash "$SN" ) >"$WORK/o" 2>"$WORK/e"
  RC=$?
  OL=(); mapfile -t OL < "$WORK/o"
  for i in "${!OL[@]}"; do OL[$i]="${OL[$i]%$'\r'}"; done
  NOUT="${#OL[@]}"; FIRST="${OL[0]-}"
  ERR=""; [ -s "$WORK/e" ] && ERR="$(cat "$WORK/e")"
}
gf_assert() {   # <label> <where>
  assert_eq "$1 [from $2]: exits 0" 0 "$RC"
  assert_eq "$1 [from $2]: the first line begins \`cannot compute the diff: \`" "$GF_PRE" "${FIRST:0:${#GF_PRE}}"
  assert_eq "$1 [from $2]: the first line ends \`; defaulting to run\`" "$GF_SUF" \
    "$([ "${#FIRST}" -ge "${#GF_SUF}" ] && printf '%s' "${FIRST: -${#GF_SUF}}")"
  assert_eq "$1 [from $2]: stdout is exactly one line" 1 "$NOUT"
}

describe "HARNESS-077 AC-1: a lib.sh that trips \`set -u\` when sourced answers run, and its error reaches stderr"

# The fixture's COPY of lib.sh is test data: a line reading an unset variable
# goes in as its line 2. Rewritten with awk, not `sed -i` (GNU-only).
new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "add x"
FLIB="$d/.claude/hooks/lib.sh"
awk 'NR == 2 { print "echo \"$NOPE_UNSET\"" } { print }' "$FLIB" > "$WORK/lib.sh" && cat "$WORK/lib.sh" > "$FLIB"
assert_eq "precondition: sourcing the fixture's lib.sh under \`set -u\` in a subshell fails" \
  "fails" "$( ( set -u; . "$FLIB" ) >/dev/null 2>&1 && printf loads || printf fails)"
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  gf_run "$cwd"
  gf_assert "a lib.sh with an unbound variable on line 2" "$where"
  assert_eq "a lib.sh with an unbound variable on line 2 [from $where]: stderr is not empty" \
    "non-empty" "$([ -n "$ERR" ] && printf non-empty || printf empty)"
  assert_contains "a lib.sh with an unbound variable on line 2 [from $where]: stderr names the unbound variable" \
    "NOPE_UNSET" "$ERR"
done

describe "HARNESS-077 AC-2: a COMMITTED harness path with a non-ASCII name is seen, and named unquoted"

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put "$CAFE" 'true'; commit_all "café"
assert_eq "precondition: the file exists under its UTF-8 name" "yes" "$([ -f "$d/$CAFE" ] && printf yes || printf no)"
assert_eq "precondition: the commit holds it under its UTF-8 name, and nothing else is changed or untracked" \
  "$CAFE|" "$(gitc -c core.quotePath=false diff --name-only main HEAD 2>/dev/null)|$(gitc status --porcelain 2>/dev/null)"
expect "a COMMITTED $CAFE answers run and names it unquoted" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): $CAFE" yes

describe "HARNESS-077 AC-3(a): with paths.conf missing, a harness change answers run, not a misfiled skip"

new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "add x"
rm -f "$d/.claude/harness/paths.conf"
assert_eq "precondition: the fixture's .claude/harness/paths.conf is gone" \
  "gone" "$([ -e "$d/.claude/harness/paths.conf" ] && printf present || printf gone)"
# Asked of the fixture's lib.sh: classify.sh itself refuses without the file (HARNESS-185).
assert_eq "precondition: without it, the fixture's classifier misfiles scripts/x.sh as source" \
  "source" "$( export CLAUDE_PROJECT_DIR="$d"; . "$d/.claude/hooks/lib.sh"; cd "$d" && printf 'scripts/x.sh\n' | classify_stdin | awk -F'\t' '{ print $1 }' )"
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  gf_run "$cwd"
  gf_assert "paths.conf missing" "$where"
done

describe "HARNESS-077 AC-3(b): a classify pipeline that exits non-zero answers run, not skip"

# The contrivance, confined to the one invocation: a fake `awk` first on PATH,
# exiting 2. $WORK is a POSIX path (mktemp), so it holds no `:` to split PATH.
new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "add x"
mkdir -p "$WORK/fakebin"
printf '#!/usr/bin/env bash\nexit 2\n' > "$WORK/fakebin/awk"; chmod +x "$WORK/fakebin/awk"
assert_eq "precondition: with the fake first on PATH, \`awk 'BEGIN{}'\` exits 2" \
  2 "$(PATH="$WORK/fakebin:$PATH" awk 'BEGIN{}' >/dev/null 2>&1; printf '%s' "$?")"
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  gf_run "$cwd" PATH="$WORK/fakebin:$PATH"
  gf_assert "an awk that exits 2" "$where"
done

# ---------------------------------------------------------------------------
# HARNESS-078: the answer is one line whatever lib.sh prints while loading
# (AC-4), and a harness path git C-quotes under ANY core.quotePath is seen by
# its real name (AC-5). Both have a harness change on the story branch, so the
# only correct answer is the pinned `run` line, compared whole by `expect`.

describe "HARNESS-078 AC-4: a lib.sh that prints while it is sourced does not add a line to the answer"

# The fixture's COPY of lib.sh is test data: an `echo` goes in as its line 2,
# rewritten with awk, not `sed -i`. The rewrite is committed on main BEFORE
# the story branch, so lib.sh is not itself a changed path and the answer
# names exactly one: scripts/x.sh, committed on the story branch.
new_fixture; SN="$d/scripts/selftest-needed.sh"
FLIB="$d/.claude/hooks/lib.sh"
awk 'NR == 2 { print "echo lib-loaded-on-stdout" } { print }' "$FLIB" > "$WORK/lib.sh" && cat "$WORK/lib.sh" > "$FLIB"
commit_all "a lib.sh that prints on load"; story_branch
put scripts/x.sh '#!/usr/bin/env bash'; commit_all "add x"
assert_eq "precondition: sourcing the fixture's lib.sh prints exactly \`lib-loaded-on-stdout\` on stdout" \
  "lib-loaded-on-stdout" "$( (CLAUDE_PROJECT_DIR="$d"; . "$FLIB") 2>/dev/null)"
assert_eq "precondition: the only path changed against main is scripts/x.sh, and the tree is clean" \
  "scripts/x.sh|" "$(gitc diff --name-only main HEAD 2>/dev/null)|$(gitc status --porcelain 2>/dev/null)"
expect "a lib.sh that prints a line on load: the answer is still the one pinned run line" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/x.sh" yes

describe "HARNESS-078 AC-5: a harness path named with \`\"\`, \`\\\` or a tab is seen, and named byte for byte"

# git C-quotes `"`, `\` and a tab under core.quotePath=false too, so the
# quoted name classified `source` and the script answered skip - a wrong-way
# skip. Each name is run UNTRACKED (the `ls-files` listing) and COMMITTED (the
# `git diff` listing), because each listing needs its own `-z`. Decision 3:
# Git Bash cannot hold these names, so on MINGW/MSYS/CYGWIN the cases are not
# run and one stdout line says so; a skip is not counted as a pass. Everywhere
# else the fixture holding the name byte for byte is an assert_eq.
H78_TAB="$(printf '\t')"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    printf '    SKIP %s\n' "HARNESS-078 AC-5 (decision 3): the .claude/tests/a\"b.test.sh, .claude/tests/a\\b.test.sh and .claude/tests/a<TAB>b.test.sh cases, untracked and committed, are not run on $(uname -s): Git Bash maps \" and a tab to private-use code points and cannot create \\ at all; not counted as a pass"
    ;;
  *)
    for h78_name in '.claude/tests/a"b.test.sh' '.claude/tests/a\b.test.sh' ".claude/tests/a${H78_TAB}b.test.sh"; do
      h78_label="$(printf '%s' "$h78_name" | sed "s/$H78_TAB/<TAB>/")"

      new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
      mkdir -p "$d/.claude/tests"; printf 'true\n' > "$d/$h78_name"
      assert_eq "precondition: git lists $h78_label, and nothing else, as untracked, byte for byte" \
        "$h78_name" "$(gitc ls-files -z --others --exclude-standard 2>/dev/null | tr '\0' '\n')"
      expect "an UNTRACKED $h78_label answers run and names it byte for byte" 0 \
        "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): $h78_name" yes

      new_fixture; SN="$d/scripts/selftest-needed.sh"; story_branch
      mkdir -p "$d/.claude/tests"; printf 'true\n' > "$d/$h78_name"; commit_all "quoted name"
      assert_eq "precondition: the commit holds $h78_label, and nothing else, byte for byte, and the tree is clean" \
        "$h78_name|" "$(gitc diff -z --name-only main HEAD 2>/dev/null | tr '\0' '\n')|$(gitc status --porcelain 2>/dev/null)"
      expect "a COMMITTED $h78_label answers run and names it byte for byte" 0 \
        "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): $h78_name" yes
    done
    ;;
esac

# ===========================================================================
# HARNESS-094: `--suites [base-ref]` - WHICH suites the diff can break, one
# per line, or the single line `all`; exit 1 and nothing on stdout when no
# harness path changed. The rules (story, Contract): R1 a changed
# .claude/tests/<name>.test.sh selects <name>; R2 _lib.sh, _spawns.sh or
# scripts/selftest.sh selects `all`; R3 a suite whose SOURCE holds the path as
# a fixed string; R4 the five scanner rows; R5 a harness path no rule maps
# selects `all`. Amendment A-1 (RED): a rule contributes a name only when
# .claude/tests/<name>.test.sh exists in the tree - see the deleted-suite case.
# Amendments at GATES: AM-1 / A-4, R2 also names .claude/hooks/lib.sh; AM-2 /
# A-5, the *.sh scanner rows (lib, sigpipe, grep-count) ADD their suite but do
# not map a path, so a *.sh that only they match is R5's `all`.
#
# THE FIXTURE. suites_stubs writes nine throwaway suites into the fixture's
# .claude/tests and commits them on `main`, so every list below is read out,
# not derived: alpha and beta mention .claude/harness/m.conf, beta also
# .claude/harness/n.conf, alpha also the three shell files the AC-4 scanner
# cases change (scripts/probes/x.sh, .claude/hooks/x.sh, .claude/foo/x.sh -
# AM-2: a *.sh that only the *.sh rows match is `all`, so the cases that pin
# those rows need R3 to map the path), policy mentions
# .claude/skills/foo/SKILL.md, and gamma and the five scanner suites mention
# no path at all. The stubs are
# never executed - R3 reads source - so they are one comment line each. Every
# name is lowercase letters and at most one `-`, chosen so that `sort` gives
# the same order in the C locale and in en_US (gamma < grep-count, policy <
# profiles, shipped-docs < sigpipe either way).
#
# THE NEEDLES. stdout is compared WHOLE, with its line count, from the root
# and from src/. stderr's first line (the header) is compared whole where the
# fixture makes it deterministic; one per-suite line per rule kind is matched
# by reason_lines, which pins everything but the padding width between the
# name and the path (the Contract shows the shape, not a width).
#
# THE RED SHAPE. Today `--suites` is a `-`-prefixed argument, so every run
# exits 2 with the usage line and empty stdout. Every case runs regardless and
# every assertion is unconditional, so the executed count is the same in RED
# and GREEN. The usage cases and the run/skip-unchanged case pass on arrival;
# the handoff says what earns them.

SUITE_STUBS="alpha beta gamma grep-count lib policy profiles shipped-docs sigpipe"

# suites_stubs   Writes the nine stub suites into $d/.claude/tests and commits
# them on the current branch (main).
suites_stubs() {
  local s
  for s in $SUITE_STUBS; do put ".claude/tests/$s.test.sh" "# fixture suite $s"; done
  printf '# reads .claude/harness/m.conf\n' >> "$d/.claude/tests/alpha.test.sh"
  printf '# runs scripts/probes/x.sh, .claude/hooks/x.sh and .claude/foo/x.sh\n' >> "$d/.claude/tests/alpha.test.sh"
  printf '# reads .claude/harness/m.conf and .claude/harness/n.conf\n' >> "$d/.claude/tests/beta.test.sh"
  printf '# reads .claude/skills/foo/SKILL.md\n' >> "$d/.claude/tests/policy.test.sh"
  commit_all "stub suites"
}

# suites_fixture   d := a fresh fixture holding the stubs on main, checked out
# on a story branch with no change yet.
suites_fixture() {
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  suites_stubs
  story_branch
}

# es_run <cwd> [args...]   run_sn, then OUTS := the whole stdout, its lines
# joined by newlines (CR stripped; "" when there is none), ERR with CR
# stripped, ERR1 := the first line of stderr.
es_run() {
  run_sn "$@"
  OUTS=""; [ "$NOUT" -gt 0 ] && OUTS="$(printf '%s\n' "${OL[@]}")"
  ERR="${ERR//$'\r'/}"; ERR1="${ERR%%$'\n'*}"
}

# nlines <text>   How many lines <text> holds: 0 for "", else newlines + 1.
nlines() {
  local t="$1" n=0
  [ -n "$t" ] || { printf 0; return; }
  n=1; t="${t//[!$'\n']/}"; printf '%s' $((n + ${#t}))
}

# expect_suites <label> <rc> <stdout> <errmode> <err> [args...]
# From the fixture root and from src/: the exit status, the WHOLE stdout and
# its line count, and stderr - <errmode> `whole`: stderr is exactly <err>;
# `first`: stderr's first line is exactly <err>. Four assertions per
# directory, eight per call, unconditionally.
expect_suites() {
  local label="$1" rc="$2" want="$3" mode="$4" werr="$5" where cwd
  shift 5
  for where in root subdir; do
    cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
    es_run "$cwd" "$@"
    assert_eq "$label [from $where]: exits $rc" "$rc" "$RC"
    assert_eq "$label [from $where]: stdout is exactly the pinned list" "$want" "$OUTS"
    assert_eq "$label [from $where]: stdout has exactly $(nlines "$want") line(s)" "$(nlines "$want")" "$NOUT"
    if [ "$mode" = whole ]; then
      assert_eq "$label [from $where]: stderr is exactly the pinned text" "$werr" "$ERR"
    else
      assert_eq "$label [from $where]: stderr's first line is exactly the pinned header" "$werr" "$ERR1"
    fi
  done
  return 0
}

# reason_lines <name> <path> <rule>   How many lines of the last run's stderr
# are `  <name>`, one or more spaces, then exactly `<path> (<rule>)`.
reason_lines() {
  awk -v n="$1" -v t="$2 ($3)" '
    substr($0, 1, 2 + length(n)) == "  " n {
      s = substr($0, 3 + length(n))
      if (s ~ /^ +/) { sub(/^ +/, "", s); if (s == t) c++ }
    }
    END { print c + 0 }' <<REASON_ERR
$ERR
REASON_ERR
}

# out_has <line>   How many lines of the last run's stdout are exactly <line>.
out_has() {
  awk -v l="$1" '$0 == l { c++ } END { print c + 0 }' <<OUT_LINES
$OUTS
OUT_LINES
}

# hdr <k> <m> <paths> [base]   The pinned --suites header for a list.
hdr() {
  local b="${4:-main}"
  printf 'selftest-needed: suites %s %s of %s selected from %s harness path(s) changed against %s (merge-base %s)' \
    "$D" "$1" "$2" "$3" "$b" "$(short "$b")"
}
SUITES_ALL="selftest-needed: suites $D all: "
SUITES_FB_PRE="${SUITES_ALL}cannot compute the diff: "
SUITES_FB_SUF="; defaulting to every suite"

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-1: --suites prints the suites whose source mentions a changed path"

suites_fixture
put .claude/harness/n.conf 'n'; commit_all "n.conf"
expect_suites "a committed .claude/harness/n.conf, mentioned only by beta, prints beta" 0 \
  "beta" first "$(hdr 1 9 1)" --suites
assert_eq "the control: alpha, whose source mentions m.conf but not n.conf, is not printed" 0 "$(out_has alpha)"
assert_eq "the control: gamma, whose source mentions no path, is not printed" 0 "$(out_has gamma)"

suites_fixture
put .claude/harness/m.conf 'm'; gitc add .claude/harness/m.conf >/dev/null 2>&1
put .claude/harness/n.conf 'n'
expect_suites "a STAGED m.conf and an UNTRACKED n.conf print alpha and beta, sorted, beta once" 0 \
  "alpha
beta" first "$(hdr 2 9 2)" --suites
assert_eq "stderr names alpha's first selecting path and the rule: (mentioned)" 1 \
  "$(reason_lines alpha .claude/harness/m.conf mentioned)"
assert_eq "stderr names beta's FIRST path in sort order, m.conf, not n.conf" 1 \
  "$(reason_lines beta .claude/harness/m.conf mentioned)"

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-2: a changed suite selects itself; _lib.sh, _spawns.sh, hooks/lib.sh and selftest.sh select all"

suites_fixture
put .claude/tests/gamma.test.sh '# fixture suite gamma, edited'
expect_suites "an edited .claude/tests/gamma.test.sh, mentioned by no suite, prints gamma (and the *.sh scanners, shipped-docs among them)" 0 \
  "gamma
grep-count
shipped-docs
sigpipe" first "$(hdr 4 9 1)" --suites
assert_eq "stderr names gamma's path and the rule: (itself)" 1 \
  "$(reason_lines gamma .claude/tests/gamma.test.sh itself)"
assert_eq "HARNESS-107 AC-1: stderr names shipped-docs' path and the pattern that matched: (scans .claude/tests/*.sh)" 1 \
  "$(reason_lines shipped-docs .claude/tests/gamma.test.sh 'scans .claude/tests/*.sh')"

suites_fixture
put .claude/tests/delta.test.sh '# a new suite'
expect_suites "a NEW untracked .claude/tests/delta.test.sh prints delta and the *.sh scanners, shipped-docs among them, and the count of suites is the tree's (10)" 0 \
  "delta
grep-count
shipped-docs
sigpipe" first "$(hdr 4 10 1)" --suites

suites_fixture
put .claude/tests/_lib.sh '# a library'; put .claude/harness/n.conf 'n'
expect_suites "a changed .claude/tests/_lib.sh beside a mapped n.conf prints all, and says why" 0 \
  "all" whole "${SUITES_ALL}.claude/tests/_lib.sh is read by every suite" --suites

suites_fixture
put .claude/tests/_spawns.sh '# a tracer'
expect_suites "a changed .claude/tests/_spawns.sh prints all, and says why" 0 \
  "all" whole "${SUITES_ALL}.claude/tests/_spawns.sh is read by every suite" --suites

suites_fixture
printf '# edited on the story branch\n' >> "$d/scripts/selftest.sh"
expect_suites "an edited scripts/selftest.sh prints all, and says why" 0 \
  "all" whole "${SUITES_ALL}scripts/selftest.sh is read by every suite" --suites

# AM-1 / Contract A-4: the harness library that 11 scripts source is R2's,
# not merely a scripts-or-hooks *.sh for the scanner rows (which gave 15 of 34
# on the real tree, `## Diff review` finding 1). The needle is the WHOLE
# stderr, so `... is mapped by no rule` (R5, the same stdout) does not pass.
suites_fixture
printf '# edited on the story branch\n' >> "$d/.claude/hooks/lib.sh"
expect_suites "AM-1: an edited .claude/hooks/lib.sh prints all, and says it is read by every suite" 0 \
  "all" whole "${SUITES_ALL}.claude/hooks/lib.sh is read by every suite" --suites

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-3: a path no rule maps, or a diff that cannot be computed, prints all"

suites_fixture
put .claude/harness/x.conf 'x'; put .claude/harness/m.conf 'm'
expect_suites "the control: a new .claude/harness/x.conf that no rule maps, beside a mapped m.conf, prints all and names x.conf" 0 \
  "all" whole "${SUITES_ALL}.claude/harness/x.conf is mapped by no rule; defaulting to every suite" --suites

suites_fixture
put .claude/harness/m.conf 'm'
expect_suites "the control for the control: m.conf alone, which R3 maps, prints the list, not all" 0 \
  "alpha
beta" first "$(hdr 2 9 1)" --suites

new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch -M trunk >/dev/null 2>&1; story_branch
put .claude/harness/m.conf 'm'; commit_all "m"
expect_suites "neither origin/main nor main resolves: all, with the existing reason" 0 \
  "all" whole "${SUITES_FB_PRE}no origin/main or main to compare against${SUITES_FB_SUF}" --suites

new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch -M story/T-1-fixture >/dev/null 2>&1
put .claude/harness/m.conf 'm'; commit_all "m"
empty_tree="$(gitc mktree </dev/null 2>/dev/null)"
unrelated="$(gitc commit-tree "$empty_tree" -m unrelated 2>/dev/null)"
gitc update-ref refs/heads/main "$unrelated" >/dev/null 2>&1
assert_eq "precondition: main exists and shares no history with the story branch" \
  "1:1" "$(gitc rev-parse --verify -q main >/dev/null 2>&1 && printf 1):$(gitc merge-base main HEAD >/dev/null 2>&1 || printf 1)"
expect_suites "main resolves but has no merge base: all, with the existing reason" 0 \
  "all" whole "${SUITES_FB_PRE}no merge base with main${SUITES_FB_SUF}" --suites

nd="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"; FIXES+=("$nd")
mkdir -p "$nd/.claude" "$nd/$SUBDIR"
cp -r "$REPO_ROOT/scripts" "$nd/scripts"
cp -r "$REPO_ROOT/.claude/hooks" "$nd/.claude/hooks"
cp -r "$REPO_ROOT/.claude/harness" "$nd/.claude/harness"
CEIL="$(dirname "$nd")"
assert_eq "precondition: the directory is not inside any git checkout" \
  "no" "$(cd "$nd" && GIT_CEILING_DIRECTORIES="$CEIL" git rev-parse --show-toplevel >/dev/null 2>&1 && printf yes || printf no)"
d="$nd"; SN="$d/scripts/selftest-needed.sh"
expect_suites "outside any git checkout: all, with the existing reason" 0 \
  "all" whole "${SUITES_FB_PRE}not a git checkout${SUITES_FB_SUF}" --suites
CEIL=""

# fb_lines   How many lines of the last run's stderr begin SUITES_FB_PRE and
# end SUITES_FB_SUF - the fallback's line, whatever reason sits between.
fb_lines() {
  awk -v p="$SUITES_FB_PRE" -v s="$SUITES_FB_SUF" '
    length($0) >= length(p) + length(s) && substr($0, 1, length(p)) == p &&
    substr($0, length($0) - length(s) + 1) == s { c++ }
    END { print c + 0 }' <<FB_ERR
$ERR
FB_ERR
}

suites_fixture
put .claude/harness/m.conf 'm'; commit_all "m"
FLIB="$d/.claude/hooks/lib.sh"
awk 'NR == 2 { print "echo \"$NOPE_UNSET\"" } { print }' "$FLIB" > "$WORK/lib.sh" && cat "$WORK/lib.sh" > "$FLIB"
assert_eq "precondition: sourcing the fixture's lib.sh under \`set -u\` in a subshell fails" \
  "fails" "$( ( set -u; . "$FLIB" ) >/dev/null 2>&1 && printf loads || printf fails)"
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  es_run "$cwd" --suites
  assert_eq "a lib.sh that will not load [from $where]: exits 0" 0 "$RC"
  assert_eq "a lib.sh that will not load [from $where]: stdout is exactly all" "all" "$OUTS"
  assert_eq "a lib.sh that will not load [from $where]: stdout is exactly one line" 1 "$NOUT"
  assert_eq "a lib.sh that will not load [from $where]: stderr carries the fallback line once" 1 "$(fb_lines)"
done

suites_fixture
put .claude/harness/m.conf 'm'; commit_all "m"
rm -f "$d/.claude/harness/paths.conf"
assert_eq "precondition: the fixture's .claude/harness/paths.conf is gone" \
  "gone" "$([ -e "$d/.claude/harness/paths.conf" ] && printf present || printf gone)"
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  es_run "$cwd" --suites
  assert_eq "paths.conf missing [from $where]: exits 0" 0 "$RC"
  assert_eq "paths.conf missing [from $where]: stdout is exactly all" "all" "$OUTS"
  assert_eq "paths.conf missing [from $where]: stdout is exactly one line" 1 "$NOUT"
  assert_eq "paths.conf missing [from $where]: stderr carries the fallback line once" 1 "$(fb_lines)"
done

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-4: the scanner rows select suites that read the tree by glob"

# AM-2 / Contract A-5: the *.sh rows are ADDITIVE. Each path below is
# mentioned by alpha (R3), which maps it; the rows add their suites beside it.
suites_fixture
put scripts/probes/x.sh '#!/usr/bin/env bash'
expect_suites "a new scripts/probes/x.sh (a deeper scripts/*.sh) that alpha mentions prints alpha, and grep-count, lib and sigpipe beside it" 0 \
  "alpha
grep-count
lib
sigpipe" first "$(hdr 4 9 1)" --suites
assert_eq "stderr names lib's path and the pattern that matched: (scans scripts/*.sh)" 1 \
  "$(reason_lines lib scripts/probes/x.sh 'scans scripts/*.sh')"

suites_fixture
put .claude/hooks/x.sh '#!/usr/bin/env bash'
expect_suites "a new .claude/hooks/x.sh that alpha mentions prints alpha, and grep-count, lib and sigpipe beside it" 0 \
  "alpha
grep-count
lib
sigpipe" first "$(hdr 4 9 1)" --suites

suites_fixture
put .claude/foo/x.sh '#!/usr/bin/env bash'
expect_suites "a new .claude/foo/x.sh that alpha mentions prints alpha, and grep-count and sigpipe beside it" 0 \
  "alpha
grep-count
sigpipe" first "$(hdr 3 9 1)" --suites
assert_eq "and not lib, whose rows are scripts/ and .claude/hooks/ only" 0 "$(out_has lib)"

# AM-2's control: a *.sh that ONLY the *.sh rows match is mapped by no rule.
# A helper suites source by relative name ("$HERE/_helpers.sh") is never
# mentioned by its repo path, so R3 cannot see it (`## Diff review` finding
# 2: 2 of 34 on the real tree, while _helpers.conf gave all). The needle is
# the WHOLE stderr, so R2's `is read by every suite` does not pass either.
# HARNESS-096 AC-3 renamed both fixtures to names no real file will take:
# a suite that names a path as test data maps it (R3), so a fixture named
# like a plausible real file kept that real file from R5 on the real tree.
suites_fixture
put .claude/tests/_h096_fixture_helper.sh 'helper() { :; }'
expect_suites "AM-2 control: an untracked .claude/tests/_h096_fixture_helper.sh that no suite mentions prints all, and names it as mapped by no rule" 0 \
  "all" whole "${SUITES_ALL}.claude/tests/_h096_fixture_helper.sh is mapped by no rule; defaulting to every suite" --suites

suites_fixture
put scripts/h096-fixture-tool.sh '#!/usr/bin/env bash'
expect_suites "AM-2: a new scripts/h096-fixture-tool.sh that no suite mentions prints all, though lib, sigpipe and grep-count scan it" 0 \
  "all" whole "${SUITES_ALL}scripts/h096-fixture-tool.sh is mapped by no rule; defaulting to every suite" --suites

suites_fixture
put .claude/skills/stack-profiles/reference/x.txt 'x'
expect_suites "a file under .claude/skills/stack-profiles/reference/ prints profiles" 0 \
  "profiles" first "$(hdr 1 9 1)" --suites

suites_fixture
put .claude/commands/x.md '# x'; put .claude/agents/x.md '# x'
expect_suites "a .md under .claude/commands/ and one under .claude/agents/ print shipped-docs, not all" 0 \
  "shipped-docs" first "$(hdr 1 9 2)" --suites

suites_fixture
put .claude/skills/bar/deep/notes.md '# notes'
expect_suites "the control: a .md two levels under .claude/skills/ that no suite mentions prints shipped-docs, not all" 0 \
  "shipped-docs" first "$(hdr 1 9 1)" --suites

suites_fixture
put .claude/skills/foo/SKILL.md '# a skill'
expect_suites "a .md under .claude/skills/ that policy mentions prints policy and shipped-docs" 0 \
  "policy
shipped-docs" first "$(hdr 2 9 1)" --suites

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-5: no harness path is exit 1 and nothing on stdout; a base ref is used; usage"

suites_fixture
put src/app.ts 'export const a = 1'; commit_all "source only"
expect_suites "a source-only diff: nothing on stdout, exit 1, the existing skip line on stderr" 1 \
  "" whole "selftest-needed: skip $D no harness path among 1 changed path(s) against main (merge-base $(short main))$CI_TAIL" --suites

# main has moved past `release` with a harness commit; the story branch adds a
# source file. Against release the harness commit is in the diff; against
# main it is not.
new_fixture; SN="$d/scripts/selftest-needed.sh"
suites_stubs
gitc branch release >/dev/null 2>&1
put .claude/harness/n.conf 'n'; commit_all "n.conf on main"
story_branch; put src/app.ts 'export const a = 1'; commit_all "source"
expect_suites "\`--suites release\` diffs against release and prints beta" 0 \
  "beta" first "$(hdr 1 9 1 release)" --suites release
expect_suites "control: \`--suites\` on the same fixture resolves main and selects nothing" 1 \
  "" whole "selftest-needed: skip $D no harness path among 1 changed path(s) against main (merge-base $(short main))$CI_TAIL" --suites

suites_fixture
for args in "--suites -x" "--suites main extra" "main --suites"; do
  es_run "$d" $args   # split on purpose: each string is an argument list
  assert_eq "\`$args\` exits 2" 2 "$RC"
  assert_eq "\`$args\` prints nothing on stdout" 0 "$NOUT"
  assert_eq "\`$args\` says why on stderr" yes "$([ -n "$ERR" ] && printf yes || printf no)"
done

suites_fixture
put .claude/harness/m.conf 'm'; commit_all "m"
expect "without --suites, a fixture holding suites still answers the unchanged run line" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): .claude/harness/m.conf" yes

# ---------------------------------------------------------------------------
describe "HARNESS-094 A-1: a rule names a suite only when its file exists in the tree"

# gamma.test.sh deleted on the branch: R1 would name gamma, which can no
# longer run (selftest.sh --changed would say "No suites matched"). Under A-5
# (AM-2) the *.sh scanner rows no longer map a path, and no suite mentions
# gamma's, so nothing maps it: R5's `all`, naming it. Before A-5 this case
# expected `grep-count sigpipe` and a count of 8 suites.
suites_fixture
gitc rm -q .claude/tests/gamma.test.sh >/dev/null 2>&1; commit_all "drop gamma"
expect_suites "a DELETED .claude/tests/gamma.test.sh prints all, not gamma, and names it as mapped by no rule" 0 \
  "all" whole "${SUITES_ALL}.claude/tests/gamma.test.sh is mapped by no rule; defaulting to every suite" --suites

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-8: CLAUDE.md's command list names both, directly after the selftest-needed.sh line"

# HARNESS-145: CLAUDE.md is a file refresh-harness.sh LEAVES, so the pins of
# this block, of HARNESS-096 AC-4's and of HARNESS-115 AC-8's go through
# left_pin (_lib.sh): judged only where the tree reads template, and exactly
# one assertion each on every reading. cm094, cm096 and cm115 <label> <root>
# <CLAUDE.md file> compute the reading inside, never passed in, and read the
# text from the file they are given. An empty label gives today's titles byte
# for byte.
CM_ANCHOR="bash scripts/selftest-needed.sh  # does this story's diff touch a harness path? exit 0 run / 1 skip"
CM_L1='bash scripts/selftest-needed.sh --suites   # which suites that diff can break, one per line, or `all`'
CM_L2='SELFTEST_JOBS=4 bash scripts/selftest.sh --changed   # run exactly those; the local self-test before a PR (HARNESS-095 switches the procedure to it)'
# cm_text <CLAUDE.md file>   its text, CRs removed; nothing on stderr.
cm_text() { tr -d '\r' 2>/dev/null < "$1"; }
# cm_count <line> <text>   lines of <text> exactly <line>
cm_count() {
  awk -v l="$1" '$0 == l { c++ } END { print c + 0 }' <<CM_LINES
$2
CM_LINES
}
cm094() {
  local _r _t _l="${1:+[$1] }"
  _r="$(left_reading "$2" "$LEFT_SINCE_CLAUDE_MD")"; _t="$(cm_text "$3")"
  left_pin "$_r" "${_l}precondition: CLAUDE.md holds the existing selftest-needed.sh line exactly once" 1 "$(cm_count "$CM_ANCHOR" "$_t")"
  left_pin "$_r" "${_l}the two lines directly after it are the --suites line, then the --changed line" "$CM_L1
$CM_L2" "$(awk -v a="$CM_ANCHOR" 'f && n < 2 { print; n++ } $0 == a { f = 1 }' <<CM_AFTER
$_t
CM_AFTER
)"
  left_pin "$_r" "${_l}the --suites line appears exactly once" 1 "$(cm_count "$CM_L1" "$_t")"
  left_pin "$_r" "${_l}the --changed line appears exactly once" 1 "$(cm_count "$CM_L2" "$_t")"
}
n0=$((_pass + _fail))
cm094 "" "$REPO_ROOT" "$REPO_ROOT/CLAUDE.md"
cm145_real094="$((_pass + _fail - n0))"

# ---------------------------------------------------------------------------
# HARNESS-096. R3 counts a mention only where it ends where the path ends
# (story, Contract "R3, amended" and C-2): the character after the match is
# end of line, or is not in [A-Za-z0-9_/-] and is not a `.` followed by
# [A-Za-z0-9].
#
# THE RED SHAPE. Today R3 is a bare `index`, so a longer path starting with
# the changed one maps it: the two dirty-mention cases and AC-2 print a list
# where `all` is pinned, and AC-4's texts are absent. The clean-mention cases
# are CONTROLS - a clean mention is a substring too - and pass on arrival;
# they fail only if GREEN's boundary check refuses a terminator it must
# accept. Every stub line is appended to gamma, which names no path. A changed
# scripts/x.sh is a scripts/*.sh, so the scanner rows add grep-count, lib and
# sigpipe beside a mapping suite: the pinned list is four suites (Contract
# C-3 amended in RED: it said `hdr 1 9 1`).
describe "HARNESS-096 AC-1: a mention counts only where it ends where the path ends"

h096_fixture() {   # <line appended to gamma>   d := the fixture, on its branch
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  suites_stubs
  printf '%s\n' "$1" >> "$d/.claude/tests/gamma.test.sh"
  commit_all "gamma names a path"
  story_branch
}

h096_fixture '# keeps scripts/x.sh.bak and runs scripts/xy.sh'
put scripts/x.sh '#!/usr/bin/env bash'
expect_suites "AC-1: gamma names scripts/x.sh.bak and scripts/xy.sh only, so an untracked scripts/x.sh is mapped by no rule and prints all" 0 \
  "all" whole "${SUITES_ALL}scripts/x.sh is mapped by no rule; defaulting to every suite" --suites

h096_fixture '# keeps scripts/x.sh-old, scripts/x.sh_old, scripts/x.sh/sub, scripts/x.sh.d and scripts/x.sh2'
put scripts/x.sh '#!/usr/bin/env bash'
expect_suites "AC-1: a mention continued by -, _, /, .<alnum> or a digit is a longer path, so scripts/x.sh still prints all" 0 \
  "all" whole "${SUITES_ALL}scripts/x.sh is mapped by no rule; defaulting to every suite" --suites

H096_MAPPED="gamma
grep-count
lib
sigpipe"
H096_TERMS=(" " '"' "'" '`' ")" ":" ",")
H096_NAMES=("a space" "a double quote" "a single quote" "a backtick" "a closing parenthesis" "a colon" "a comma")
for i in "${!H096_TERMS[@]}"; do
  h096_fixture "# runs scripts/x.sh${H096_TERMS[$i]} then stops"
  put scripts/x.sh '#!/usr/bin/env bash'
  expect_suites "AC-1 control: gamma names scripts/x.sh followed by ${H096_NAMES[$i]}, so scripts/x.sh maps to gamma" 0 \
    "$H096_MAPPED" first "$(hdr 4 9 1)" --suites
  assert_eq "AC-1 control (${H096_NAMES[$i]}): gamma is printed exactly once" 1 "$(out_has gamma)"
done

h096_fixture '# the last step runs scripts/x.sh.'
put scripts/x.sh '#!/usr/bin/env bash'
expect_suites "AC-1 control: gamma names scripts/x.sh followed by a sentence-ending . at end of line, so scripts/x.sh maps to gamma" 0 \
  "$H096_MAPPED" first "$(hdr 4 9 1)" --suites
assert_eq "AC-1 control (a sentence-ending .): gamma is printed exactly once" 1 "$(out_has gamma)"

h096_fixture '# keeps scripts/x.sh.bak then scripts/x.sh'
put scripts/x.sh '#!/usr/bin/env bash'
expect_suites "AC-1 control: a dirty mention THEN a clean one on the same line still maps scripts/x.sh to gamma" 0 \
  "$H096_MAPPED" first "$(hdr 4 9 1)" --suites
assert_eq "AC-1 control (dirty then clean): gamma is printed exactly once" 1 "$(out_has gamma)"

# ---------------------------------------------------------------------------
describe "HARNESS-096 AC-2: a path that is the prefix of a longer file name is not mentioned by it"

h096_fixture '# runs scripts/new-story.sh'
put scripts/new 'x'
expect_suites "AC-2: gamma names scripts/new-story.sh only, so an untracked scripts/new is mapped by no rule and prints all" 0 \
  "all" whole "${SUITES_ALL}scripts/new is mapped by no rule; defaulting to every suite" --suites

h096_fixture '# runs scripts/new then stops'
put scripts/new 'x'
expect_suites "AC-2 control: gamma names scripts/new followed by a space, so scripts/new maps to gamma alone" 0 \
  "gamma" first "$(hdr 1 9 1)" --suites
assert_eq "AC-2 control: gamma is printed exactly once" 1 "$(out_has gamma)"

# ---------------------------------------------------------------------------
describe "HARNESS-096 AC-3: this suite's R5 fixtures take names no real harness file will take"

# The old names are spelled in two halves, so this needle is not itself a
# mention of them in this file.
SN_TEST="$REPO_ROOT/.claude/tests/selftest-needed.test.sh"
SN_TEST_TEXT="$(tr -d '\r' < "$SN_TEST")"
h096_lines_holding() {   # <needle>   lines of this suite's source holding it
  awk -v n="$1" 'index($0, n) { c++ } END { print c + 0 }' <<H096_SRC
$SN_TEST_TEXT
H096_SRC
}
h096_lines_equal() {   # <line>   lines of this suite's source exactly <line>
  awk -v l="$1" '$0 == l { c++ } END { print c + 0 }' <<H096_SRC
$SN_TEST_TEXT
H096_SRC
}
H096_OLD_HELPER=".claude/tests/""_helpers.sh"
H096_OLD_TOOL="scripts/""newtool.sh"
assert_eq "this suite's source names the old helper fixture path on no line" 0 "$(h096_lines_holding "$H096_OLD_HELPER")"
assert_eq "this suite's source names the old tool fixture path on no line" 0 "$(h096_lines_holding "$H096_OLD_TOOL")"
assert_eq "the AM-2 control writes .claude/tests/_h096_fixture_helper.sh, on exactly one line" 1 \
  "$(h096_lines_equal "put .claude/tests/_h096_fixture_helper.sh 'helper() { :; }'")"
assert_eq "the AM-2 case writes scripts/h096-fixture-tool.sh, on exactly one line" 1 \
  "$(h096_lines_equal "put scripts/h096-fixture-tool.sh '#!/usr/bin/env bash'")"
assert_eq "classify.sh calls .claude/tests/_h096_fixture_helper.sh harness" \
  "harness	.claude/tests/_h096_fixture_helper.sh" \
  "$(cd "$REPO_ROOT" && bash scripts/classify.sh .claude/tests/_h096_fixture_helper.sh 2>/dev/null | tr -d '\r')"
assert_eq "classify.sh calls scripts/h096-fixture-tool.sh harness" \
  "harness	scripts/h096-fixture-tool.sh" \
  "$(cd "$REPO_ROOT" && bash scripts/classify.sh scripts/h096-fixture-tool.sh 2>/dev/null | tr -d '\r')"

# ---------------------------------------------------------------------------
describe "HARNESS-096 AC-4: the header and CLAUDE.md declare that a mention as test data maps a path"

SNH_TEXT="$(tr -d '\r' < "$REPO_ROOT/scripts/selftest-needed.sh")"
snh_count() {   # <line>   lines of selftest-needed.sh exactly <line>
  awk -v l="$1" '$0 == l { c++ } END { print c + 0 }' <<SNH_LINES
$SNH_TEXT
SNH_LINES
}
SNH_R2_TAIL='#                every suite: `all` (A-4)'
SNH_R4='#   R4 scans     a row of the SCANS table below; an `add` row adds its suite'
SNH_N1='#   R3 mentioned a suite whose source holds the path as a fixed substring'
SNH_N2='#                that ends where the path ends; comments and test data'
SNH_N3='#                count, so a path a suite names only as test data is'
SNH_N4='#                mapped by that mention and never reaches R5 (HARNESS-096)'
SNH_O1='#   R3 mentioned a suite whose source holds the path as a fixed substring,'
SNH_O2='#                comments included (over-selects, never under-selects)'
assert_eq "precondition: the header's R2 row ends on its one \`all\` (A-4) line" 1 "$(snh_count "$SNH_R2_TAIL")"
assert_eq "the header's new R3 line 1 appears exactly once" 1 "$(snh_count "$SNH_N1")"
assert_eq "the header's new R3 line 2 appears exactly once" 1 "$(snh_count "$SNH_N2")"
assert_eq "the header's new R3 line 3 appears exactly once" 1 "$(snh_count "$SNH_N3")"
assert_eq "the header's new R3 line 4 appears exactly once" 1 "$(snh_count "$SNH_N4")"
assert_eq "the four R3 lines sit, in order, between the R2 row and the R4 row" "$SNH_N1
$SNH_N2
$SNH_N3
$SNH_N4
$SNH_R4" "$(awk -v a="$SNH_R2_TAIL" 'f && n < 5 { print; n++ } $0 == a { f = 1 }' <<SNH_AFTER
$SNH_TEXT
SNH_AFTER
)"
assert_eq "the old R3 line (ending in a comma) is gone" 0 "$(snh_count "$SNH_O1")"
assert_eq "the old \`never under-selects\` line is gone" 0 "$(snh_count "$SNH_O2")"
assert_eq "no line of selftest-needed.sh still claims R3 never under-selects" 0 \
  "$(awk 'index($0, "never under-selects") { c++ } END { print c + 0 }' <<SNH_CLAIM
$SNH_TEXT
SNH_CLAIM
)"

# The third line is HARNESS-098's: it supersedes HARNESS-096 C-5's pin of
# `... is mapped by that mention and does not reach `all`.`, which is false
# for the R2 paths (suites name them and --suites still answers `all`).
CM_P1='`--suites` maps a changed path to every suite whose source names it, ending'
CM_P2='where the path ends, comments and test data included. A path a suite names'
CM_P3='only as test data counts as mentioned, never as unmapped (which gives `all`).'
CM_O3='only as test data is mapped by that mention and does not reach `all`.'
CM_GATES_HEAD='`gates.sh` judges the **code**'
# HARNESS-115 C-6 / C-8 supersedes this paragraph's shape: three lines become
# six, the last three stating the `# fixture-only:` declaration. CM_P4-CM_P6
# are its new lines; the HARNESS-115 AC-8 block below counts each.
CM_P4='A suite'"'"'s `# fixture-only: <path>` line says it only writes its own copy of'
CM_P5='that path: the suite is then not selected for it, unless its source also'
CM_P6='names the path under `$REPO_ROOT/`.'
# HARNESS-154 (story C-1, C-4; PO-4 decided): the paragraph moved out of
# CLAUDE.md to its three homes, procedure:GATES, the test-developer's file and
# the lead-po's. cm096 keeps the two pins that are about CLAUDE.md's own
# command block, still through left_pin; the six-line pins and the two "is
# gone" pins are made per home by h154_decl096 below, plain, because a
# refresh replaces those files. "The declaration sits in ## Running things"
# is retired: where the paragraph lives is now the registry's cm.run.suites
# row, which rules-trim's rules_map_problems holds. The line numbers of the
# last pin moved from 160-162 to 116-118: `## Two stories at once` shrank from
# 60 lines to 16 (story C-2). HARNESS-162 moved them from 116-118 to 121-123,
# bytes unchanged: its C-8 put five lines into `## Phase lock`, above them.
cm096() {
  local _r _t _l="${1:+[$1] }"
  _r="$(left_reading "$2" "$LEFT_SINCE_CLAUDE_MD")"; _t="$(cm_text "$3")"
  left_pin "$_r" "${_l}the code block holding --suites still closes directly into the \`mutate.sh\` exists paragraph" "
\`mutate.sh\` exists because" "$(awk -v a="$CM_L1" '
    f == 0 && $0 == a { f = 1; next }
    f == 1 && $0 == "```" { f = 2; next }
    f == 2 && n < 1 { print; n++; next }
    f == 2 { print substr($0, 1, 26); exit }' <<CM_FENCE
$_t
CM_FENCE
)"
  left_pin "$_r" "${_l}CLAUDE.md lines 121-123 are still the selftest-needed.sh, --suites and --changed lines, byte for byte" "$CM_ANCHOR
$CM_L1
$CM_L2" "$(awk 'NR >= 121 && NR <= 123' <<CM_LINENO
$_t
CM_LINENO
)"
}
n0=$((_pass + _fail))
cm096 "" "$REPO_ROOT" "$REPO_ROOT/CLAUDE.md"
cm145_real096="$((_pass + _fail - n0))"

# h154_decl096 <home> <file>   The pins cm096 made over CLAUDE.md, made over
# one home of the paragraph: lines 1-3 once each, the old line 3 and its claim
# gone, and the six lines one paragraph of their own. Plain assert_eq: the
# homes are files a refresh REPLACES, judged on every tree. Titles name the
# home where they named CLAUDE.md.
h154_decl096() {
  local _h="$1" _t; _t="$(cm_text "$2")"
  assert_eq "$_h's declaration line 1 appears exactly once" 1 "$(cm_count "$CM_P1" "$_t")"
  assert_eq "$_h's declaration line 2 appears exactly once" 1 "$(cm_count "$CM_P2" "$_t")"
  assert_eq "$_h's declaration line 3 appears exactly once" 1 "$(cm_count "$CM_P3" "$_t")"
  assert_eq "$_h's old declaration line 3 (ending \`does not reach \`all\`.\`) is gone" 0 "$(cm_count "$CM_O3" "$_t")"
  assert_eq "no line of $_h still claims a test-data mention does not reach \`all\`" 0 \
    "$(awk 'index($0, "does not reach `all`") { c++ } END { print c + 0 }' <<H154_CLAIM
$_t
H154_CLAIM
)"
  # PO-4 (a): the neighbour in CLAUDE.md is no longer the point; the six lines
  # together, a blank line before and after, are.
  assert_eq "$_h: the declaration is its own paragraph, its six lines together with a blank line before and after" "[]
[$CM_P1]
[$CM_P2]
[$CM_P3]
[$CM_P4]
[$CM_P5]
[$CM_P6]
[]" "$(awk -v p="$CM_P1" '
    { b[NR] = $0 }
    $0 == p && !s { s = NR }
    END { if (s) for (i = s - 1; i <= s + 6; i++) print "[" b[i] "]" }' <<H154_PARA
$_t
H154_PARA
)"
}
# The homes, story C-1's order (procedure:GATES is read as the whole file; which
# part holds it is rules_map_problems' question).
H154_SUITES_HOMES=".claude/harness/procedure.md .claude/agents/test-developer.md .claude/agents/lead-po.md"
for h154_h in $H154_SUITES_HOMES; do h154_decl096 "$h154_h" "$REPO_ROOT/$h154_h"; done

# AC-3 controls, on a home built from the pinned lines (the real homes do not
# hold the paragraph until GREEN). Run in a subshell so that the counters and
# the FAIL lines are the control's, not the suite's: compliant, it fails
# nothing; with line 2 reworded, exactly the assertions that read line 2 fail.
H154_HOME="$WORK/h154-home.md"
# h154_home [<line 2> [<line 5>]]   The fixture home, a line replaced when given.
h154_home() { printf '%s\n' '# a home' '' "$CM_P1" "${1:-$CM_P2}" "$CM_P3" "$CM_P4" "${2:-$CM_P5}" "$CM_P6" '' 'Next paragraph.' > "$H154_HOME"; }
h154_fails() { ( _pass=0; _fail=0; VERBOSE=; "$@" ) | awk 'substr($0, 1, 9) == "    FAIL " { print substr($0, 10) }'; }
h154_home
assert_eq "HARNESS-154 AC-3: a home holding the paragraph as C-1 pastes it fails none of h154_decl096's six assertions" \
  "" "$(h154_fails h154_decl096 fixture-home "$H154_HOME")"
h154_home 'where the path ends, comments and test data excluded. A path a suite names'
assert_eq "HARNESS-154 AC-3 control: line 2 reworded at one home fails that home's line-2 pin and its paragraph pin, and nothing else" \
  "fixture-home's declaration line 2 appears exactly once
fixture-home: the declaration is its own paragraph, its six lines together with a blank line before and after" \
  "$(h154_fails h154_decl096 fixture-home "$H154_HOME")"
h154_home; printf '\n%s\n' "$CM_O3" >> "$H154_HOME"
assert_eq "HARNESS-154 AC-3 control: the old line 3 added at one home fails that home's two is-gone pins, and nothing else" \
  "fixture-home's old declaration line 3 (ending \`does not reach \`all\`.\`) is gone
no line of fixture-home still claims a test-data mention does not reach \`all\`" \
  "$(h154_fails h154_decl096 fixture-home "$H154_HOME")"

# ===========================================================================
# HARNESS-115. A suite that names a path only to write its own fixture copy
# says so on a line of its own, `# fixture-only: <path> [<path> ...]` at
# column 0 (Contract C-1), and R3 then does not select it for that path
# (C-2 case 3). The declaration is ignored when the suite's own source holds
# the path directly after the REPO_ROOT variable and a slash (C-2 case 2). A
# path that only declaring suites name answers `all` (C-2, D-2), and a list
# answer says on its last stderr line which suites a declaration left out
# (C-3).
#
# THE ORACLES (C-7). AC-1 and AC-2 are SETTLED: the lists are the story's,
# measured at PLANNED, read out here and never derived from the script; `m`
# is counted from the real directory. AC-3..AC-7 are mechanical: stdout is
# compared whole, the C-3 stderr lines byte for byte, from the root and from
# src/. AC-8 counts whole lines with ==.
#
# THIS SUITE DECLARES NOTHING (Contract C-4, amended in RED). It never spells
# any of AC-1's four paths whole: each is built from two halves, as
# HARNESS-096 AC-3 does, so its copy in the real-tree fixtures is not a
# mention and the AC-1 list (which does not hold selftest-needed) and the
# AC-7 name list (which does not either) are both reachable.
#
# THE RED SHAPE. scripts/selftest-needed.sh reads no declaration yet, so a
# declaring suite is selected `(mentioned)`, no path answers the new `all`,
# and no `not selected` line is printed. Every case runs and every assertion
# is unconditional, so the executed count is the same in RED and GREEN. The
# controls (AC-3's removed line, AC-4) pass on arrival; the handoff says what
# earns each.

H115_V=".claude/harness/""VERSION"
H115_F=".claude/tests/""floors.conf"
H115_ST=".claude/tests/""selftest.test.sh"
H115_SD=".claude/tests/""shipped-docs.test.sh"
# HARNESS-131: the floors suite, built from two halves like H115_ST, so this
# suite's copy in the real-tree fixtures does not mention it either.
H131_FT=".claude/tests/""floors.test.sh"
H115_P1='.claude/harness/h115-one.conf'
H115_P2='.claude/harness/h115-two.conf'
H115_P3='.claude/harness/h115-three.conf'
H115_DESPITE='mentioned under $REPO_ROOT, despite fixture-only'
H115_NS='  not selected (fixture-only): '
H115_M=0
# A consumer's own project-*.test.sh suites are not the shipped suites these
# pins describe (HARNESS-119: fantasy-world-builder's project-handoff and
# project-harness-deps name VERSION and floors.conf), so neither the count
# nor h115_real's copy takes them.
for f in "$REPO_ROOT"/.claude/tests/*.test.sh; do
  case "${f##*/}" in project-*) continue ;; esac
  [ -e "$f" ] && H115_M=$((H115_M+1))
done

# h115_ns_count   How many lines of the last run's stderr begin with the
# not-selected prefix.
h115_ns_count() {
  awk -v p="$H115_NS" 'substr($0, 1, length(p)) == p { c++ } END { print c + 0 }' <<H115_ERR
$ERR
H115_ERR
}

# h115_expect <label> <stdout> <errmode> <err> <ns> [name|path|rule ...]
# From the root and from src/, `--suites`: exit 0; stdout WHOLE and its line
# count; stderr - <errmode> `whole`: exactly <err>, `first`: its first line
# exactly <err>; <ns> non-empty: stderr's LAST line is exactly <ns>, and it is
# the one not-selected line; <ns> empty: no not-selected line at all; and
# each `name|path|rule` is a reason line, exactly once.
h115_expect() {
  local label="$1" want="$2" mode="$3" werr="$4" ns="$5" where cwd spec rn rp nwant
  shift 5
  nwant=0; [ -n "$ns" ] && nwant=1
  for where in root subdir; do
    cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
    es_run "$cwd" --suites
    assert_eq "$label [from $where]: exits 0" 0 "$RC"
    assert_eq "$label [from $where]: stdout is exactly the pinned list" "$want" "$OUTS"
    assert_eq "$label [from $where]: stdout has exactly $(nlines "$want") line(s)" "$(nlines "$want")" "$NOUT"
    if [ "$mode" = whole ]; then
      assert_eq "$label [from $where]: stderr is exactly the pinned text" "$werr" "$ERR"
    else
      assert_eq "$label [from $where]: stderr's first line is exactly the pinned header" "$werr" "$ERR1"
    fi
    if [ -n "$ns" ]; then
      assert_eq "$label [from $where]: stderr's last line is exactly the not-selected line" "$ns" "${ERR##*$'\n'}"
    fi
    assert_eq "$label [from $where]: stderr holds $nwant not-selected line(s)" "$nwant" "$(h115_ns_count)"
    for spec in "$@"; do
      rn="${spec%%|*}"; rp="${spec#*|}"
      assert_eq "$label [from $where]: stderr's reason line for $rn is exactly \`${rp%%|*} (${rp#*|})\`, once" 1 \
        "$(reason_lines "$rn" "${rp%%|*}" "${rp#*|}")"
    done
  done
  return 0
}

# h115_real [fn]   d := a fixture whose `main` holds a copy of every real
# suite and its own floors file (C-5), on a story branch with no change yet.
# <fn>, when given, runs before the commit on main - so an edit it makes to
# a copied suite is in the base, not a changed path.
h115_real() {
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  mkdir -p "$d/.claude/tests"
  local f
  for f in "$REPO_ROOT"/.claude/tests/*.test.sh; do
    case "${f##*/}" in project-*) ;; *) cp "$f" "$d/.claude/tests/" ;; esac
  done
  printf 'floor | h115 | 1\n' > "$d/$H115_F"
  [ -z "${1-}" ] || "$1"
  commit_all "the real suites"
  story_branch
}

# h115_edit <rel>...   Append a line to each path on the story branch.
h115_edit() { local r; for r in "$@"; do printf '# edited on the story branch\n' >> "$d/$r"; done; }

# ---------------------------------------------------------------------------
describe "HARNESS-115: this suite names none of AC-1's four paths whole, so it needs no declaration"

assert_eq "this suite's source holds the whole VERSION path on no line" 0 "$(h096_lines_holding "$H115_V")"
assert_eq "this suite's source holds the whole floors.conf path on no line" 0 "$(h096_lines_holding "$H115_F")"
assert_eq "this suite's source holds the whole selftest.test.sh path on no line" 0 "$(h096_lines_holding "$H115_ST")"
assert_eq "this suite's source holds the whole shipped-docs.test.sh path on no line" 0 "$(h096_lines_holding "$H115_SD")"
assert_eq "this suite's source holds the whole floors.test.sh path on no line (HARNESS-131)" 0 "$(h096_lines_holding "$H131_FT")"
assert_eq "precondition: the real tree holds the suites AC-1 counts (m > 0)" yes "$([ "$H115_M" -gt 0 ] && printf yes || printf no)"

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-1: HARNESS-114's four paths select 8 real suites, not 11 (HARNESS-131: floors reads floors.conf, selftest is selected as itself)"

h115_real
h115_edit "$H115_V" "$H115_F" "$H115_ST" "$H115_SD"
h115_expect "AC-1: VERSION, floors.conf, selftest.test.sh and shipped-docs.test.sh changed over the real suites print the eight suites that read, scan or are them" \
  "doctor
floors
grep-count
lib
selftest
shipped-docs
sigpipe
worktree" first "$(hdr 8 "$H115_M" 4)" \
  "${H115_NS}boundaries host-load refresh run-lock run-queue" \
  "doctor|$H115_V|mentioned" \
  "floors|$H115_F|mentioned" \
  "grep-count|$H115_ST|scans *.sh" \
  "lib|$H115_V|mentioned" \
  "selftest|$H115_ST|itself" \
  "shipped-docs|$H115_ST|scans .claude/tests/*.sh" \
  "sigpipe|$H115_ST|scans *.sh" \
  "worktree|$H115_V|mentioned"

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-2 (control): the suites that read the real VERSION and floors.conf stay selected (HARNESS-131: floors, not selftest, reads floors.conf)"

h115_real
h115_edit "$H115_V" "$H115_F"
h115_expect "AC-2: VERSION and floors.conf changed over the real suites print doctor, floors, lib and worktree, and leave selftest out" \
  "doctor
floors
lib
worktree" first "$(hdr 4 "$H115_M" 2)" \
  "${H115_NS}boundaries host-load refresh run-lock run-queue selftest" \
  "doctor|$H115_V|mentioned" \
  "lib|$H115_V|mentioned" \
  "worktree|$H115_V|mentioned" \
  "floors|$H115_F|mentioned"

# ---------------------------------------------------------------------------
# The synthetic cases. Two stub suites in a fixture of their own (C-5), so
# the `9` of the HARNESS-094/096 pins does not move: `reader` names P1 and
# declares nothing; `writer` names P1 and P2 after `$FIX/`, plus whatever
# lines a case appends; H115_STUBS_EXTRA names more stub suites, committed
# beside them. The stubs are read, never run. Every changed path but one is a
# .conf under .claude/harness, which no scanner row matches.
h115_fixture() {   # [line ...]   each appended to writer; d := the fixture, on its branch
  local l
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  put .claude/tests/reader.test.sh "# fixture suite reader: reads $H115_P1"
  put .claude/tests/writer.test.sh "# fixture suite writer: writes \$FIX/$H115_P1 and \$FIX/$H115_P2"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.claude/tests/writer.test.sh"; done
  for l in ${H115_STUBS_EXTRA-}; do put ".claude/tests/$l.test.sh" "# fixture suite $l"; done
  commit_all "h115 stubs"
  story_branch
}

describe "HARNESS-115 AC-3: a suite that declares a changed path fixture-only is not selected for it"

h115_fixture "# fixture-only: $H115_P1"
put "$H115_P1" 'one'
h115_expect "AC-3: writer declares P1, reader does not; P1 changed prints reader alone" \
  "reader" first "$(hdr 1 2 1)" "${H115_NS}writer" \
  "reader|$H115_P1|mentioned"

h115_fixture
put "$H115_P1" 'one'
h115_expect "AC-3 control: the same fixture with writer's declaration line removed prints both" \
  "reader
writer" first "$(hdr 2 2 1)" "" \
  "reader|$H115_P1|mentioned" "writer|$H115_P1|mentioned"

h115_fixture "# fixture-only: $H115_P1"$'\r'
put "$H115_P1" 'one'
h115_expect "C-1: a declaration line ending in a carriage return still declares (CRLF checkouts)" \
  "reader" first "$(hdr 1 2 1)" "${H115_NS}writer" \
  "reader|$H115_P1|mentioned"

h115_fixture "# fixture-only: $H115_P2 $H115_P1"
put "$H115_P1" 'one'
h115_expect "C-1: a declaration naming two paths declares the second one too" \
  "reader" first "$(hdr 1 2 1)" "${H115_NS}writer" \
  "reader|$H115_P1|mentioned"

h115_fixture "# fixture-only: $H115_P2" "# fixture-only: $H115_P1"
put "$H115_P1" 'one'
h115_expect "C-1: a suite's declared set is every path on every declaration line" \
  "reader" first "$(hdr 1 2 1)" "${H115_NS}writer" \
  "reader|$H115_P1|mentioned"

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-4: a declaration covers only its suite and the paths it names; mention stays the default"

h115_fixture "# fixture-only: $H115_P1"
put "$H115_P2" 'two'
h115_expect "AC-4(a): writer declares P1 only; P2, which it also names, changed prints writer (mentioned)" \
  "writer" first "$(hdr 1 2 1)" "" \
  "writer|$H115_P2|mentioned"

h115_fixture "# fixture-only: $H115_P1"
put "$H115_P1" 'one'
printf '# edited on the story branch\n' >> "$d/.claude/tests/writer.test.sh"
h115_expect "AC-4(b): writer declares P1 and its own .test.sh changed beside P1: writer is printed (itself)" \
  "reader
writer" first "$(hdr 2 2 2)" "" \
  "reader|$H115_P1|mentioned" "writer|.claude/tests/writer.test.sh|itself"

H115_BAD=("  # fixture-only: $H115_P1" "#fixture-only: $H115_P1" "# fixture-only $H115_P1" "# fixture-only: ${H115_P1%.conf}")
H115_BAD_NAMES=("an indented line" "\`#fixture-only:\` with no space" "\`# fixture-only\` with no colon" "a line naming only a prefix of the path")
for i in "${!H115_BAD[@]}"; do
  h115_fixture "${H115_BAD[$i]}"
  put "$H115_P1" 'one'
  h115_expect "AC-4(c): ${H115_BAD_NAMES[$i]} declares nothing, so writer is still printed (mentioned)" \
    "reader
writer" first "$(hdr 2 2 1)" "" \
    "reader|$H115_P1|mentioned" "writer|$H115_P1|mentioned"
done

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-5 (control): a declaration the suite's own source contradicts is ignored"

h115_fixture "# fixture-only: $H115_P1" "cat \"\$REPO_ROOT/$H115_P1\""
put "$H115_P1" 'one'
h115_expect "AC-5: writer declares P1 but reads \"\$REPO_ROOT/P1\": writer is printed, saying why" \
  "reader
writer" first "$(hdr 2 2 1)" "" \
  "reader|$H115_P1|mentioned" "writer|$H115_P1|$H115_DESPITE"

h115_fixture "# fixture-only: $H115_P1" "cat \"\${REPO_ROOT}/$H115_P1\""
put "$H115_P1" 'one'
h115_expect "AC-5: writer declares P1 but reads \"\${REPO_ROOT}/P1\": writer is printed, saying why" \
  "reader
writer" first "$(hdr 2 2 1)" "" \
  "reader|$H115_P1|mentioned" "writer|$H115_P1|$H115_DESPITE"

h115_fixture "# fixture-only: $H115_P1" "cat \"\$REPO_ROOT/$H115_P1.bak\""
put "$H115_P1" 'one'
h115_expect "C-2 (2): \"\$REPO_ROOT/P1.bak\" is a longer path, not P1, so it does not contradict the declaration" \
  "reader" first "$(hdr 1 2 1)" "${H115_NS}writer" \
  "reader|$H115_P1|mentioned"

# The real spellings: the copies in the fixture, never the real files, get
# the line, on main, so the copy is not itself a changed path.
h115_decl_doctor() { printf '# fixture-only: %s\n' "$H115_V" >> "$d/.claude/tests/doctor.test.sh"; }
# HARNESS-131 (C-5): the floors.conf half points at floors.test.sh, which now
# holds the real-tree read selftest.test.sh used to (`$REPO_ROOT/` + the path).
h115_decl_floors() { printf '# fixture-only: %s\n' "$H115_F" >> "$d/$H131_FT"; }

h115_real h115_decl_doctor
h115_edit "$H115_V"
h115_expect "AC-5: a copy of the real doctor.test.sh declaring VERSION is still printed when VERSION changes" \
  "doctor
lib
worktree" first "$(hdr 3 "$H115_M" 1)" "${H115_NS}boundaries refresh" \
  "doctor|$H115_V|$H115_DESPITE" "lib|$H115_V|mentioned" "worktree|$H115_V|mentioned"

h115_real h115_decl_floors
h115_edit "$H115_F"
h115_expect "AC-5 / HARNESS-131 AC-3: a copy of the real floors.test.sh declaring floors.conf is still printed when floors.conf changes" \
  "floors" first "$(hdr 1 "$H115_M" 1)" "${H115_NS}host-load refresh run-lock run-queue selftest" \
  "floors|$H115_F|$H115_DESPITE"

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-6: a path that only declaring suites name answers all"

H115_ALL3="${SUITES_ALL}$H115_P3 is named only as fixture data by the suites that mention it; defaulting to every suite"

h115_fixture "# writes \$FIX/$H115_P3" "# fixture-only: $H115_P3"
put "$H115_P3" 'three'
h115_expect "AC-6: P3, named only by writer, which declares it, prints all and says why" \
  "all" whole "$H115_ALL3" ""

h115_fixture "# writes \$FIX/$H115_P3" "# fixture-only: $H115_P3"
put "$H115_P3" 'three'; put "$H115_P1" 'one'
h115_expect "AC-6: P3 beside a P1 that reader maps still prints all, naming P3" \
  "all" whole "$H115_ALL3" ""

h115_fixture "# writes \$FIX/$H115_P3" "# fixture-only: $H115_P3"
put "$H115_P3" 'three'; put .claude/harness/h115-zz.conf 'zz'
h115_expect "C-2: P3 and an unmapped h115-zz.conf after it in sort order: the reason is P3's" \
  "all" whole "$H115_ALL3" ""

h115_fixture "# writes \$FIX/$H115_P3" "# fixture-only: $H115_P3"
put "$H115_P3" 'three'; put .claude/harness/h115-aa.conf 'aa'
h115_expect "C-2: an unmapped h115-aa.conf before P3 in sort order gives the reason, as today" \
  "all" whole "${SUITES_ALL}.claude/harness/h115-aa.conf is mapped by no rule; defaulting to every suite" ""

# C-2: R4 does not read declarations; a `map` row still places the path. The
# shipped-docs stub is committed on main beside the other two, so it is not
# itself a changed path.
H115_STUBS_EXTRA=shipped-docs
h115_fixture "# writes \$FIX/.claude/commands/h115.md" "# fixture-only: .claude/commands/h115.md"
H115_STUBS_EXTRA=""
put .claude/commands/h115.md '# x'
h115_expect "C-2: a path writer declares and a shipped-docs map row matches prints shipped-docs, not all" \
  "shipped-docs" first "$(hdr 1 3 1)" "${H115_NS}writer" \
  "shipped-docs|.claude/commands/h115.md|scans .claude/commands/*.md"

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-7: the not-selected line names only suites absent from stdout"

h115_fixture "# fixture-only: $H115_P1"
put "$H115_P1" 'one'; put "$H115_P2" 'two'
h115_expect "AC-7: writer declares P1 but is selected by P2: no not-selected line, and its reason is P2's" \
  "reader
writer" first "$(hdr 2 2 2)" "" \
  "reader|$H115_P1|mentioned" "writer|$H115_P2|mentioned"

# ---------------------------------------------------------------------------
describe "HARNESS-115 AC-8: the header, CLAUDE.md and advance-story.md state the declaration"

SNH_ABSENT="# absent, contributes nothing - and a path left with no existing suite is R5's."
SNH_KNOWN='# Known limit: a suite that exercises a changed script only through another'
SNH_D1='# R3, narrowed by declaration (HARNESS-115). A suite that names a path only'
SNH_D2='# to write its own fixture copy says so on a line of its own, at column 0:'
SNH_D3='#   # fixture-only: <path> [<path> ...]'
SNH_D4='# R3 then does not select that suite for that path, and that mention does'
SNH_D5='# not map it: a path named only by declaring suites is R5'"'"'s. A declaration'
SNH_D6='# is ignored, and the suite selected, when the suite'"'"'s source also holds the'
SNH_D7='# path directly after `$REPO_ROOT/` or `${REPO_ROOT}/`. Nothing else checks'
SNH_D8='# that a declaration is true: a read through a helper or by a composed path'
SNH_D9='# is the declaring suite'"'"'s to know.'
assert_eq "precondition: the header's A-1 sentence ends on its one \`R5's.\` line" 1 "$(snh_count "$SNH_ABSENT")"
assert_eq "the header's declaration block opens exactly once" 1 "$(snh_count "$SNH_D1")"
assert_eq "the header's declaration block sits directly after the A-1 sentence, then \`#\` and the transitive Known limit" "#
$SNH_D1
$SNH_D2
$SNH_D3
$SNH_D4
$SNH_D5
$SNH_D6
$SNH_D7
$SNH_D8
$SNH_D9
#
$SNH_KNOWN" "$(awk -v a="$SNH_ABSENT" 'f && n < 12 { print; n++ } $0 == a { f = 1 }' <<SNH_DECL
$SNH_TEXT
SNH_DECL
)"

# HARNESS-154 (story C-1, C-4): lines 4-6 are pinned per home by h154_decl115
# below, plain. What cm115 keeps over CLAUDE.md is the other half of a move:
# the paragraph is no longer there, so it was moved and not copied. One
# left_pin, where there were three.
cm115() {
  local _r _t _l="${1:+[$1] }"
  _r="$(left_reading "$2" "$LEFT_SINCE_CLAUDE_MD")"; _t="$(cm_text "$3")"
  left_pin "$_r" "${_l}CLAUDE.md holds none of the six lines of the --suites paragraph: it moved to its homes and was not copied" 0 \
    "$(( $(cm_count "$CM_P1" "$_t") + $(cm_count "$CM_P2" "$_t") + $(cm_count "$CM_P3" "$_t") + $(cm_count "$CM_P4" "$_t") + $(cm_count "$CM_P5" "$_t") + $(cm_count "$CM_P6" "$_t") ))"
}
n0=$((_pass + _fail))
cm115 "" "$REPO_ROOT" "$REPO_ROOT/CLAUDE.md"
cm145_real115="$((_pass + _fail - n0))"

# h154_decl115 <home> <file>   cm115's three pins as they were, over one home.
h154_decl115() {
  local _h="$1" _t; _t="$(cm_text "$2")"
  assert_eq "$_h's declaration line 4 (the fixture-only rule) appears exactly once" 1 "$(cm_count "$CM_P4" "$_t")"
  assert_eq "$_h's declaration line 5 appears exactly once" 1 "$(cm_count "$CM_P5" "$_t")"
  assert_eq "$_h's declaration line 6 appears exactly once" 1 "$(cm_count "$CM_P6" "$_t")"
}
for h154_h in $H154_SUITES_HOMES; do h154_decl115 "$h154_h" "$REPO_ROOT/$h154_h"; done
h154_home
assert_eq "HARNESS-154 AC-3: the fixture home fails none of h154_decl115's three assertions" \
  "" "$(h154_fails h154_decl115 fixture-home "$H154_HOME")"
h154_home "" 'that path: the suite is then selected for it, unless its source also'
assert_eq "HARNESS-154 AC-3 control: line 5 reworded at one home fails that home's line-5 pin, and nothing else" \
  "fixture-home's declaration line 5 appears exactly once" "$(h154_fails h154_decl115 fixture-home "$H154_HOME")"
# cm115's control: a template reading over a CLAUDE.md that
# holds the paragraph's line 5 fails exactly cm115's one pin. The root is a
# fixture that reads template on every tree (it holds the story file
# LEFT_SINCE_CLAUDE_MD names), so the control runs on a consumer's tree too.
H154_TPL="$WORK/h154-template"; mkdir -p "$H154_TPL/docs/backlog/stories"
: > "$H154_TPL/docs/backlog/stories/$LEFT_SINCE_CLAUDE_MD.md"
printf '%s\n' '# house rules' '' "$CM_P5" > "$WORK/h154-claude-copy.md"
assert_eq "HARNESS-154 control: a CLAUDE.md that still holds one line of the paragraph, read as the template, fails cm115's one pin" \
  "CLAUDE.md holds none of the six lines of the --suites paragraph: it moved to its homes and was not copied" \
  "$(h154_fails cm115 "" "$H154_TPL" "$WORK/h154-claude-copy.md")"
printf '%s\n' '# house rules' > "$WORK/h154-claude-copy.md"
assert_eq "HARNESS-154: the same CLAUDE.md without that line, read as the template, fails nothing" \
  "" "$(h154_fails cm115 "" "$H154_TPL" "$WORK/h154-claude-copy.md")"
# HARNESS-145 C-2: a bootstrapped consumer whose CLAUDE.md is its own, with
# none of the pinned text. The three blocks execute as many assertions there
# as on the real tree, and fail none.
CM145="$WORK/cm145-consumer"; mkdir -p "$CM145/.claude/harness"
printf '%s\n' 'BOOTSTRAPPED=yes' 'gate | unit | required | . | printf ok' 'evidence | unit | -' > "$CM145/.claude/harness/project.conf"
printf '%s\n' '# house rules' > "$CM145/CLAUDE.md"
f0=$_fail
n0=$((_pass + _fail)); cm094 consumer-fixture "$CM145" "$CM145/CLAUDE.md"; cm145_fix094="$((_pass + _fail - n0))"
n0=$((_pass + _fail)); cm096 consumer-fixture "$CM145" "$CM145/CLAUDE.md"; cm145_fix096="$((_pass + _fail - n0))"
n0=$((_pass + _fail)); cm115 consumer-fixture "$CM145" "$CM145/CLAUDE.md"; cm145_fix115="$((_pass + _fail - n0))"
assert_eq "HARNESS-145 AC-5: the three CLAUDE.md blocks execute as many assertions on a consumer's tree as on this one, and fail none there (real | consumer | failed)" \
  "4 2 1 | 4 2 1 | 0" "$cm145_real094 $cm145_real096 $cm145_real115 | $cm145_fix094 $cm145_fix096 $cm145_fix115 | $((_fail - f0))"
# HARNESS-154 (C-4, AC-7): the triple was 4 9 3. cm094 is unchanged (4
# left_pins); cm096 keeps 2 of its 9 (the code-block pin and the line-number
# pin): 6 became h154_decl096's plain per-home pins and one (## Running
# things) is retired; cm115 keeps 1 where it had 3, all three per home now.
# Counted as the left_pin calls in each function's body. The same on an
# adopted tree: no BOOTSTRAPPED and no story file LEFT_SINCE_CLAUDE_MD names.
CM154="$WORK/cm154-adopted"; mkdir -p "$CM154"; printf '%s\n' '# house rules' > "$CM154/CLAUDE.md"
f0=$_fail; n0=$((_pass + _fail))
cm094 adopted-fixture "$CM154" "$CM154/CLAUDE.md"; cm096 adopted-fixture "$CM154" "$CM154/CLAUDE.md"; cm115 adopted-fixture "$CM154" "$CM154/CLAUDE.md"
assert_eq "HARNESS-154 AC-7: on an adopted tree the three CLAUDE.md blocks execute 7 assertions, one per pin, and fail none (assertions | failed)" \
  "7 | 0" "$((_pass + _fail - n0)) | $((_fail - f0))"

# advance-story.md's step 2 of GATES -> REVIEW is a reflowed paragraph, so
# its clause is matched in the step's text with its lines joined by single
# spaces; the step runs from `2. \`bash scripts/selftest-needed.sh\`` to the
# next `3. `.
# HARNESS-136: the command file and .claude/harness/procedure.md, as
# procedure_view in _lib.sh joins them; step 2 is in the procedure file once
# the text has moved.
AS_TEXT="$(procedure_view "$REPO_ROOT" | tr -d '\r')"
AS_STEP2_HEAD='2. `bash scripts/selftest-needed.sh` — it answers `run` (exit 0) when the'
AS_STEP2="$(awk -v h="$AS_STEP2_HEAD" '
    f && /^3\. / { exit }
    $0 == h { f = 1 }
    f { sub(/^[ \t]+/, ""); sub(/[ \t]+$/, ""); out = (out == "" ? $0 : out " " $0) }
    END { print out }' <<AS_LINES
$AS_TEXT
AS_LINES
)"
h115_occ() {   # <needle>   occurrences of <needle> in AS_STEP2
  awk -v n="$1" '{ s = $0; c = 0; while ((k = index(s, n)) > 0) { c++; s = substr(s, k + length(n)) } print c }' <<H115_STEP
$AS_STEP2
H115_STEP
}
assert_eq "precondition: advance-story.md holds step 2's first line exactly once" 1 \
  "$(awk -v l="$AS_STEP2_HEAD" '$0 == l { c++ } END { print c + 0 }' <<AS_COUNT
$AS_TEXT
AS_COUNT
)"
assert_eq "step 2 says a suite is chosen when it mentions a changed path and does not declare it \`fixture-only\`, once" 1 \
  "$(h115_occ 'a suite that mentions a changed path and does not declare it `fixture-only`,')"
assert_eq "step 2 no longer says only \`a suite that mentions a changed path,\`" 0 \
  "$(h115_occ 'a suite that mentions a changed path,')"
assert_eq "the backticked word \`fixture-only\` appears in step 2 exactly once" 1 "$(h115_occ '`fixture-only`')"

# ---------------------------------------------------------------------------
# HARNESS-117. make_fixture in _lib.sh copies the real paths.conf, phases.conf
# and models.conf into every fixture it builds, so a suite reads them without
# naming them. A change to one of the three answers `all`, at the R2 step,
# with a reason of its own (Contract C-1).
#
# THE NEEDLE IS THE WHOLE STDERR (C-3). R5 gives the same stdout, `all`, for
# a path no rule maps, with a different reason; so every conf answer below is
# `expect_suites ... "all" whole "<the one pinned stderr line>"`, and a
# conf that reached `all` only through R5 fails on the stderr comparison.
#
# THE ORACLES. AC-1 is settled: the answer and its reason are the story's,
# read out, never derived from the script. AC-2..AC-5 are mechanical: stdout
# whole, stderr whole, lines whole, from the root and from src/.
#
# THIS SUITE SPELLS THE THREE CONFS WHOLE (C-3, AC-1). Its own copy in the
# real-tree fixtures then mentions them, which changes nothing once GREEN
# lands: the R2 step answers before any mention is read.
#
# THE RED SHAPE. scripts/selftest-needed.sh has no conf step yet: AC-1 and
# AC-2 print a list, AC-2 (b) also its not-selected line, AC-4 answers `all`
# through R5, and AC-5's texts are absent. Every case runs and every
# assertion is unconditional, so the executed count is the same in RED and
# GREEN. AC-3's controls and AC-2 (a)'s second-path control pass on arrival;
# the story's DV-3 earns AC-3's at GATES.

H117_PATHS='.claude/harness/paths.conf'
H117_PHASES='.claude/harness/phases.conf'
H117_MODELS='.claude/harness/models.conf'
H117_REASON='is copied into every fixture make_fixture builds'

# h117_conf <label> <path>   The conf answer for <path>, from the root and
# from src/: exit 0, stdout exactly `all`, stderr exactly the one pinned line.
h117_conf() {
  expect_suites "$1" 0 "all" whole "${SUITES_ALL}$2 $H117_REASON" --suites
}

# h117_fixture [name|line ...]   d := a fixture whose `main` holds one stub
# suite per argument, .claude/tests/<name>.test.sh, its one line being
# `# fixture suite <name>: <line>` (a newline in <line> starts a second line
# at column 0), on a story branch with no change yet. A
# builder of its own (C-3), so the `9` of the HARNESS-094/096 pins does not
# move. No stub name is a scanner suite's, so no SCANS row is live.
h117_fixture() {
  local s
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  for s in "$@"; do put ".claude/tests/${s%%|*}.test.sh" "# fixture suite ${s%%|*}: ${s#*|}"; done
  commit_all "h117 stubs"
  story_branch
}

# ---------------------------------------------------------------------------
describe "HARNESS-117 AC-1: one conf changed over the real suites answers all, with the conf's reason"

h115_real
h115_edit "$H117_PATHS"
h117_conf "AC-1: .claude/harness/paths.conf changed over the real suites answers all, saying it is copied into every fixture" "$H117_PATHS"

h115_real
h115_edit "$H117_PHASES"
h117_conf "AC-1: .claude/harness/phases.conf changed over the real suites answers all, saying it is copied into every fixture" "$H117_PHASES"

h115_real
h115_edit "$H117_MODELS"
h117_conf "AC-1: .claude/harness/models.conf changed over the real suites answers all, saying it is copied into every fixture" "$H117_MODELS"

# C-1: `.claude/harness/...` sorts before `.claude/tests/_lib.sh`, so a conf
# changed beside an existing R2 path gives the conf's reason.
h117_fixture "quiet|reads nothing"
h115_edit "$H117_PHASES" .claude/tests/_lib.sh
h117_conf "C-1: phases.conf changed beside .claude/tests/_lib.sh answers all with phases.conf's reason, the first in sort order" "$H117_PHASES"

# C-1, the other order (R-1, diff review round 1 finding 1): a path no rule
# maps sorts BEFORE `.claude/harness/` and answers `all` through R5 first, so
# its reason stands. Pins the conf arm's `[ -n "$why_all" ] ||` guard: without
# it the conf, read second, overwrites the earlier reason.
h117_fixture "quiet|reads nothing"
h115_edit "$H117_PHASES"
put .claude/aaa-h117-unmapped.txt 'unmapped'
expect_suites "C-1: an unmapped .claude/aaa-h117-unmapped.txt, first in sort order, keeps its reason when phases.conf changes beside it" 0 \
  "all" whole "${SUITES_ALL}.claude/aaa-h117-unmapped.txt is mapped by no rule; defaulting to every suite" --suites

# ---------------------------------------------------------------------------
describe "HARNESS-117 AC-2: no mention and no fixture-only declaration narrows a conf"

h117_fixture "named|reads $H117_PHASES" "other|reads .claude/harness/h117-other.conf"
h115_edit "$H117_PHASES"
h117_conf "AC-2(a): phases.conf, which stub named names, changed alone answers all, not named" "$H117_PHASES"

h117_fixture "named|reads $H117_PHASES" "other|reads .claude/harness/h117-other.conf"
put .claude/harness/h117-other.conf 'other'
expect_suites "AC-2(a) control: h117-other.conf alone, which stub other names, prints other, so the next case's second path is a mapped one" 0 \
  "other" first "$(hdr 1 2 1)" --suites
assert_eq "AC-2(a) control: other's reason is exactly \`.claude/harness/h117-other.conf (mentioned)\`" 1 \
  "$(reason_lines other .claude/harness/h117-other.conf mentioned)"

h117_fixture "named|reads $H117_PHASES" "other|reads .claude/harness/h117-other.conf"
h115_edit "$H117_PHASES"
put .claude/harness/h117-other.conf 'other'
h117_conf "AC-2(a): phases.conf changed beside h117-other.conf, which stub other names, answers all with phases.conf's reason, not both stubs" "$H117_PHASES"

# decl's second line is its declaration, at column 0, committed on main.
h117_fixture "plain|reads $H117_MODELS" "decl|writes \$FIX/$H117_MODELS"$'\n'"# fixture-only: $H117_MODELS"
h115_edit "$H117_MODELS"
h115_expect "AC-2(b): models.conf, named by plain and declared fixture-only by decl, answers all, with no not-selected line" \
  "all" whole "${SUITES_ALL}$H117_MODELS $H117_REASON" ""

# ---------------------------------------------------------------------------
describe "HARNESS-117 AC-3 (control): only the three whole paths; a nested or longer name is an ordinary path"

h117_fixture "nested|reads .claude/harness/h117/phases.conf" "backup|reads .claude/harness/paths.conf.bak"
put .claude/harness/h117/phases.conf 'nested'
expect_suites "AC-3: .claude/harness/h117/phases.conf, named by stub nested, prints nested, not all" 0 \
  "nested" first "$(hdr 1 2 1)" --suites
assert_eq "AC-3: nested's reason is exactly \`.claude/harness/h117/phases.conf (mentioned)\`" 1 \
  "$(reason_lines nested .claude/harness/h117/phases.conf mentioned)"

h117_fixture "nested|reads .claude/harness/h117/phases.conf" "backup|reads .claude/harness/paths.conf.bak"
put .claude/harness/paths.conf.bak 'backup'
expect_suites "AC-3: .claude/harness/paths.conf.bak, named by stub backup, prints backup, not all" 0 \
  "backup" first "$(hdr 1 2 1)" --suites
assert_eq "AC-3: backup's reason is exactly \`.claude/harness/paths.conf.bak (mentioned)\`" 1 \
  "$(reason_lines backup .claude/harness/paths.conf.bak mentioned)"

# ---------------------------------------------------------------------------
describe "HARNESS-117 AC-4: the rule covers every single-file copy _lib.sh makes from \$REPO_ROOT"

# The path on each line of the real _lib.sh that is `cp "$REPO_ROOT/<path>"`
# (no `-r`), CR stripped, sorted. The loop below is driven by this list, not
# by a second literal one, so a fourth copy is asked about unedited.
H117_COPIED="$(tr -d '\r' < "$REPO_ROOT/.claude/tests/_lib.sh" | awk '
    match($0, /^[[:space:]]*cp "\$REPO_ROOT\//) {
      s = substr($0, RLENGTH + 1); k = index(s, "\"")
      if (k > 0) print substr(s, 1, k - 1)
    }' | LC_ALL=C sort)"
assert_eq "AC-4: the real _lib.sh copies exactly the three confs, single-file, from \$REPO_ROOT" "$H117_MODELS
$H117_PATHS
$H117_PHASES" "$H117_COPIED"

H117_COPIED_LIST=()
mapfile -t H117_COPIED_LIST <<<"$H117_COPIED"
for p in "${H117_COPIED_LIST[@]}"; do
  [ -n "$p" ] || continue
  h117_fixture "quiet|reads nothing"
  h115_edit "$p"
  h117_conf "AC-4: $p, copied by _lib.sh and named by no stub, changed alone answers all with the conf's reason, not R5's" "$p"
done

# ---------------------------------------------------------------------------
describe "HARNESS-117 AC-5: the header and advance-story.md state the rule"

SNH_BACKSTOP="# CI's full run is the backstop."
SNH_F1='# R2, for the fixture confs (HARNESS-117). `make_fixture` in'
SNH_F2='# .claude/tests/_lib.sh copies the real .claude/harness/paths.conf,'
SNH_F3='# phases.conf and models.conf into every fixture it builds, so a suite'
SNH_F4='# reads them without naming them. A change to one of the three answers'
SNH_F5='# `all`, like an R2 path, with the reason'
SNH_F6='# `<path> is copied into every fixture make_fixture builds`. No mention'
SNH_F7='# and no `# fixture-only:` line narrows that.'
assert_eq "precondition: the header's Known limit paragraph ends on its one backstop line" 1 "$(snh_count "$SNH_BACKSTOP")"
assert_eq "the header's fixture-conf block opens exactly once" 1 "$(snh_count "$SNH_F1")"
assert_eq "the header's fixture-conf block sits directly after the backstop line, then a blank line and \`set -uo pipefail\`" "#
$SNH_F1
$SNH_F2
$SNH_F3
$SNH_F4
$SNH_F5
$SNH_F6
$SNH_F7

set -uo pipefail" "$(awk -v a="$SNH_BACKSTOP" 'f && n < 10 { print; n++ } $0 == a { f = 1 }' <<SNH_CONF
$SNH_TEXT
SNH_CONF
)"
assert_eq "step 2 says every suite is chosen when the library or a fixture conf changed, once" 1 \
  "$(h115_occ 'every suite when a path cannot be placed or the library or a fixture conf changed;')"
assert_eq "step 2 no longer says only \`or the library changed;\`" 0 \
  "$(h115_occ 'or the library changed;')"

# ===========================================================================
# HARNESS-131. Two selections narrowed by declaration, not by rule: nine
# suites that name CLAUDE.md only in a comment, a fixture copy or a table of
# names declare it `fixture-only`, and the floor table's assertions moved out
# of selftest.test.sh into floors.test.sh, which reads the real floors.conf.
# Every list, reason line and not-selected line below is MECHANICAL (C-6),
# read out of the story and compared whole by h115_expect; `m` is counted.
#
# THE RED SHAPE. Run against the suites as they stood before the story: the
# CLAUDE.md case prints fourteen names and no not-selected line, the
# floors.conf case prints `selftest`. The declarations and floors.test.sh
# then land in the same phase (C-1), and the handoff holds both runs.
# ===========================================================================

H131_CM='CLAUDE.md'
H131_NS_CM="${H115_NS}lib phase-guard plan refresh shipped-docs sigpipe worktree"

# Before the commit on main: a tracked CLAUDE.md, so the change is an edit.
h131_claude() { put "$H131_CM" '# house rules'; }
# AC-3's first half: the copy of the real mutate.test.sh declares CLAUDE.md.
h131_decl_mutate() { h131_claude; printf '# fixture-only: %s\n' "$H131_CM" >> "$d/.claude/tests/mutate.test.sh"; }

# ---------------------------------------------------------------------------
describe "HARNESS-131 AC-1: a CLAUDE.md edit over the real suites selects the eight suites that read it"

# HARNESS-145 (AC-6, C-4): attest reads the real CLAUDE.md through
# green_close_problems since HARNESS-134, and no longer declares it
# fixture-only: six selected, eight declaring. HARNESS-153 (C-6): rules-trim
# reads it through rules_map_problems and no longer declares it: seven
# selected, seven declaring.
# HARNESS-162 (AC-6): settings reads it through claude_way_out: eight selected,
# seven declaring.
h115_real h131_claude
h115_edit "$H131_CM"
h115_expect "AC-1: CLAUDE.md changed over the real suites prints attest, mutate, reporting, rules-trim, run-queue, selftest-needed, settings and story, and names the seven that declare it" \
  "attest
mutate
reporting
rules-trim
run-queue
selftest-needed
settings
story" first "$(hdr 8 "$H115_M" 1)" "$H131_NS_CM" \
  "attest|$H131_CM|mentioned" \
  "mutate|$H131_CM|mentioned" \
  "reporting|$H131_CM|mentioned" \
  "rules-trim|$H131_CM|mentioned" \
  "run-queue|$H131_CM|mentioned" \
  "selftest-needed|$H131_CM|mentioned" \
  "settings|$H131_CM|mentioned" \
  "story|$H131_CM|mentioned"

# ---------------------------------------------------------------------------
describe "HARNESS-131 AC-2: a floors.conf edit over the real suites selects floors, not selftest"

h115_real
h115_edit "$H115_F"
h115_expect "AC-2: floors.conf changed over the real suites prints floors alone, and names selftest among the suites that declare it" \
  "floors" first "$(hdr 1 "$H115_M" 1)" "${H115_NS}host-load refresh run-lock run-queue selftest" \
  "floors|$H115_F|mentioned"

# ---------------------------------------------------------------------------
describe "HARNESS-131 AC-3: a suite that reads the real CLAUDE.md is selected whatever it declares"

# The second half (floors.test.sh declaring floors.conf) is HARNESS-115 AC-5's
# second case above, pointed at floors.test.sh by this story (C-5).
h115_real h131_decl_mutate
h115_edit "$H131_CM"
h115_expect "AC-3: a copy of the real mutate.test.sh declaring CLAUDE.md is still printed when CLAUDE.md changes, saying why" \
  "attest
mutate
reporting
rules-trim
run-queue
selftest-needed
settings
story" first "$(hdr 8 "$H115_M" 1)" "$H131_NS_CM" \
  "attest|$H131_CM|mentioned" \
  "mutate|$H131_CM|$H115_DESPITE" \
  "reporting|$H131_CM|mentioned" \
  "rules-trim|$H131_CM|mentioned" \
  "run-queue|$H131_CM|mentioned" \
  "selftest-needed|$H131_CM|mentioned" \
  "settings|$H131_CM|mentioned" \
  "story|$H131_CM|mentioned"

# ---------------------------------------------------------------------------
describe "HARNESS-131 AC-6: selftest.test.sh declares floors.conf and no longer reads the real one"

# The real file, through a composed path (H115_ST is two halves), so this
# suite still names it nowhere whole. That read is invisible to the selection
# rule - a selftest.test.sh-only diff does not choose this suite - which is
# the declared limit of the rule ("a composed path is the declaring suite's to
# know"); CI's full run is the backstop. AC-2's not-selected line is the
# behavioural half of this criterion and runs on every floors.conf diff.
H131_ST_TEXT="$(tr -d '\r' < "$REPO_ROOT/$H115_ST" 2>/dev/null)"
h131_st_equal() {   # <line>   lines of the real selftest suite exactly <line>
  awk -v l="$1" '$0 == l { c++ } END { print c + 0 }' <<H131_ST
$H131_ST_TEXT
H131_ST
}
h131_st_holding() {   # <needle>   lines of the real selftest suite holding it
  awk -v n="$1" 'index($0, n) { c++ } END { print c + 0 }' <<H131_ST
$H131_ST_TEXT
H131_ST
}
assert_eq "precondition: the real selftest suite was read (its summary line, exactly once)" 1 \
  "$(h131_st_equal 'summary "selftest"')"
assert_eq "AC-6: the real selftest suite holds \`# fixture-only: <floors.conf>\` at column 0, exactly once" 1 \
  "$(h131_st_equal "# fixture-only: $H115_F")"
assert_eq "AC-6: the real selftest suite holds floors.conf directly after \$REPO_ROOT/ on no line" 0 \
  "$(h131_st_holding "\$REPO_ROOT/$H115_F")"
assert_eq "AC-6: the real selftest suite holds floors.conf directly after \${REPO_ROOT}/ on no line" 0 \
  "$(h131_st_holding "\${REPO_ROOT}/$H115_F")"
assert_eq "AC-6: the real selftest suite names suites_without_floor on no line, so it cannot call it on the real tree" 0 \
  "$(h131_st_holding 'suites_without_floor')"

# ---------------------------------------------------------------------------
# HARNESS-126 AC-7. Once a project's CI uses `selftest.sh --ci`, a pull request
# that changes no harness path runs no upstream suite, so "CI runs the
# self-test on the PR" stops being true. The skip line's own ending is pinned
# whole above, through CI_TAIL (Contract C-6). This block pins the prose that
# says the same thing: the header of scripts/selftest-needed.sh, read as its
# opening comment block (up to the `--suites` section) with each line's `# `
# stripped and the lines joined by single spaces, so a reflow does not matter;
# and step 2 of GATES -> REVIEW in advance-story.md, as AS_STEP2 above joins it.
# Each old sentence must be gone AND the replacement must name the schedule:
# a deleted sentence alone passes the absence checks, and the presence check
# is the one an untouched file fails as well (neither text says `schedule`
# today).
describe "HARNESS-126 AC-7: the header and advance-story.md no longer say CI runs the self-test on every PR"

H126_HDR="$(awk '
    /^# --- `--suites/ { exit }
    /^#/ { s = $0; sub(/^#[ \t]*/, "", s); sub(/[ \t]+$/, "", s)
           if (s != "") out = (out == "" ? s : out " " s) }
    END { print out }' <<H126_SNH
$SNH_TEXT
H126_SNH
)"
h126_occ() {   # <needle> <text>   occurrences of <needle> in <text>
  awk -v n="$1" '{ s = $0; c = 0; while ((k = index(s, n)) > 0) { c++; s = substr(s, k + length(n)) } t += c } END { print t + 0 }' <<H126_TEXT
$2
H126_TEXT
}
assert_eq "precondition: the header block was read (it names the run/skip usage line once)" 1 \
  "$(h126_occ 'bash scripts/selftest-needed.sh [base-ref]' "$H126_HDR")"
assert_eq "the header no longer says \`CI still runs the self-test\`" 0 \
  "$(h126_occ 'CI still runs the self-test' "$H126_HDR")"
assert_eq "the header no longer says CI's own run on the PR is the backstop either way" 0 \
  "$(h126_occ "CI's own run on the PR is the backstop either way" "$H126_HDR")"
assert_eq "the header names the scheduled full run as what still runs the self-test" yes \
  "$( [ "$(h126_occ 'schedule' "$H126_HDR")" -ge 1 ] && printf yes || printf no)"
assert_eq "advance-story.md's step 2 no longer says CI runs the self-test on the PR" 0 \
  "$(h126_occ 'CI runs the self-test on the PR' "$AS_STEP2")"
assert_eq "advance-story.md's step 2 names the scheduled full run" yes \
  "$( [ "$(h126_occ 'schedule' "$AS_STEP2")" -ge 1 ] && printf yes || printf no)"

# ---------------------------------------------------------------------------
# HARNESS-136 AC-8. The procedure's text moves from the command file into
# the harness file, and eleven suites read it through procedure_view in
# _lib.sh. A helper names nothing to R3, so each of the eleven names the file
# in its own source (Contract C-6), and refresh, which writes its own copies,
# declares it fixture-only. The list is the story's, read out (C-7).
# HARNESS-153 (C-6): rules-trim names it too, for the copy rules_map_problems
# hands procedure.sh in a scratch root: twelve readers.
#
# THE PATH IS BUILT FROM TWO HALVES HERE, so the assertion below does not
# itself select this suite: RED wrote it first and watched it print `all`
# over the real suites, before any suite named the file (C-6). This suite's
# own mention is the comment line that follows, written after that run.
# The procedure's text, read through procedure_view: .claude/harness/procedure.md
#
# THE CONTROL is the same change over the suites with every whole mention of
# the path made a longer path (`_was` appended, a path character, so R3
# reads no clean hit): the suites as they stood on a655175, where no suite
# named it. It prints `all`, with R5's reason.
H136_P=".claude/harness/""procedure.md"
h136_unname() {
  local f
  for f in "$d"/.claude/tests/*.test.sh; do
    awk -v p="$H136_P" '{
        out = ""; s = $0
        while ((k = index(s, p)) > 0) { out = out substr(s, 1, k - 1) p "_was"; s = substr(s, k + length(p)) }
        print out s }' "$f" > "$f.h136" && mv "$f.h136" "$f"
  done
}

describe "HARNESS-136 AC-8: a change to the procedure file alone selects the twelve suites that read the procedure"

h115_real
h115_edit "$H136_P"
h115_expect "AC-8: the procedure file changed alone over the real suites prints the twelve readers, and names refresh as not selected" \
  "attest
boundaries
dispatch
phase
policy
procedure
reporting
rules-trim
run-queue
selftest-needed
shipped-docs
story" first "$(hdr 12 "$H115_M" 1)" \
  "${H115_NS}refresh" \
  "attest|$H136_P|mentioned" \
  "boundaries|$H136_P|mentioned" \
  "dispatch|$H136_P|mentioned" \
  "phase|$H136_P|mentioned" \
  "policy|$H136_P|mentioned" \
  "procedure|$H136_P|mentioned" \
  "reporting|$H136_P|mentioned" \
  "rules-trim|$H136_P|mentioned" \
  "run-queue|$H136_P|mentioned" \
  "selftest-needed|$H136_P|mentioned" \
  "shipped-docs|$H136_P|mentioned" \
  "story|$H136_P|mentioned"

describe "HARNESS-136 AC-8 (control): with no suite naming the procedure file, the same change prints all"

h115_real h136_unname
h115_edit "$H136_P"
expect_suites "AC-8 control: the procedure file changed over suites that do not name it prints all, mapped by no rule" 0 \
  "all" whole "${SUITES_ALL}$H136_P is mapped by no rule; defaulting to every suite" --suites

# ---------------------------------------------------------------------------
# HARNESS-149. `--floors [base-ref]` names the suites whose floor line the
# story's diff changed, so GATES -> REVIEW step 2 can run each on its own
# before the `--changed` run starts (Contract C-1, C-2, C-3).
#
# THE ORACLES (C-5). AC-1 to AC-3 are mechanical: stdout is compared WHOLE,
# with its line count, and stderr WHOLE, each line as C-1 words it - the
# per-name lines `selftest-needed: --floors: <suite>: <file> <old> -> <new>`,
# the `floors` copy line, `no floor changed against <base> (merge-base
# <short>)`, and `cannot compare: <reason>` with the reason text `fallback`
# already passes (C-1) or C-2 gives (`cannot read <file> at merge-base
# <short>`). The usage text is pinned whole too: AC-3 asks for "the usage
# text", and C-1 gives its third line. AC-4 is settled: the floor line is
# selftest.sh's own output, read out, never reworded. AC-5's guard is
# floors_step_problems below, C-4's phrases and reasons as written there.
#
# THE TWO FLOORS FILES ARE NEVER SPELLED WHOLE HERE: H115_F and H131_FT are
# built from two halves above, and so is H149_PF, so that this suite's copy in
# the real-tree fixtures mentions neither (HARNESS-115's pins, above).
#
# THE RED SHAPE. Today `--floors` is a `-`-prefixed argument, so every
# `--floors` run exits 2 with the two-line usage text and empty stdout. Every
# case runs regardless and every assertion is unconditional, so the executed
# count is the same in RED and GREEN. What passes on arrival, by design: an
# empty-stdout pin where the answer is "nothing", the usage cases' exit 2 and
# empty stdout, AC-3's control (run/skip and `--suites` unchanged on the same
# checkouts) and AC-4's single-suite runs, which are existing selftest.sh
# behaviour (story, "Deferred verifications", budget paragraph).
H149_PF=".claude/tests/""project-floors.conf"
H149_PRE='selftest-needed: --floors: '
H149_COPY="${H149_PRE}floors: $H131_FT holds a copy of $H115_F"
H149_USAGE='usage: bash scripts/selftest-needed.sh [base-ref]
       bash scripts/selftest-needed.sh --suites [base-ref]
       bash scripts/selftest-needed.sh --floors [base-ref]
       bash scripts/selftest-needed.sh --where [base-ref]'

# fl_write <rel> [line ...]   Write the fixture file <rel>, one line per
# argument, each ended by a newline; no argument writes an empty file.
fl_write() {
  local rel="$1"; shift
  mkdir -p "$(dirname "$d/$rel")"
  : > "$d/$rel"
  [ "$#" -eq 0 ] || printf '%s\n' "$@" > "$d/$rel"
}

# fl_fixture [suite ...]   d := a fresh fixture on `main`, with a stub
# .claude/tests/<suite>.test.sh per argument, NOT yet committed: the caller
# writes the base's floors files, then commits and branches.
fl_fixture() {
  local s
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  for s in "$@"; do put ".claude/tests/$s.test.sh" "# fixture suite $s"; done
}

# fl_none   The pinned `no floor changed` line against main.
fl_none() { printf '%sno floor changed against %s (merge-base %s)' "$H149_PRE" "${1:-main}" "$(short "${1:-main}")"; }

# fl_line <suite> <file> <old> <new>   The pinned exit-0 stderr line.
fl_line() { printf '%s%s: %s %s -> %s' "$H149_PRE" "$1" "$2" "$3" "$4"; }

# ---------------------------------------------------------------------------
describe "HARNESS-149 AC-1: --floors names each suite whose floor line changed, committed, staged or in the working tree"

fl_fixture alpha beta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5' 'floor | beta | 4'
commit_all "alpha 5"
expect_suites "AC-1: a COMMITTED change of alpha's floor names alpha and floors" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors
# AC-3's control, on the same checkout: the two existing modes answer as before.
expect "AC-3 control: on the same checkout the run/skip mode still answers its run line" 0 \
  "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): $H115_F" yes
expect_suites "AC-3 control: on the same checkout --suites still answers all, the path mapped by no stub suite" 0 \
  "all" whole "${SUITES_ALL}$H115_F is mapped by no rule; defaulting to every suite" --suites

fl_fixture alpha beta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5' 'floor | beta | 4'
gitc add -- "$H115_F" >/dev/null 2>&1
expect_suites "AC-1: a STAGED change of alpha's floor names alpha and floors" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors

fl_fixture alpha beta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5' 'floor | beta | 4'
expect_suites "AC-1: an UNSTAGED working-tree change of alpha's floor names alpha and floors" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors

# Sorted (LC_ALL=C), not in file order; an unchanged line in the middle.
fl_fixture alpha beta gamma floors
fl_write "$H115_F" 'floor | beta | 4' 'floor | gamma | 1' 'floor | alpha | 3'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | beta | 6' 'floor | gamma | 1' 'floor | alpha | 2'
expect_suites "AC-1: two changed lines in reverse file order print sorted, each once, gamma's unchanged line not named" 0 \
  "alpha
beta
floors" whole "$(fl_line alpha "$H115_F" 3 2)
$(fl_line beta "$H115_F" 4 6)
$H149_COPY" --floors

# A line added is `none -> <new>`; and the controls beside it: padding, a CR,
# a comment that looks like a floor line, an untouched line.
fl_fixture alpha beta gamma delta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4' 'floor | delta | 7'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor   |   alpha   |    3   ' 'floor | delta | 7' '# floor | delta | 99' 'floor | gamma | 2'
printf 'floor | beta | 4\r\n' >> "$d/$H115_F"
expect_suites "AC-1: an ADDED gamma line is named as none -> 2; alpha re-padded, beta CR-ended, a commented delta and an unchanged delta are not" 0 \
  "floors
gamma" whole "$H149_COPY
$(fl_line gamma "$H115_F" none 2)" --floors

fl_fixture alpha beta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor |alpha|3' '   floor | beta | 4'
expect_suites "AC-1 control: lines whose only change is their padding name nothing: exit 1, no floor changed" 1 \
  "" whole "$(fl_none)" --floors

fl_fixture alpha beta
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5' 'floor | beta | 4'
expect_suites "AC-1: with no floors suite in the tree, alpha's change names alpha alone" 0 \
  "alpha" whole "$(fl_line alpha "$H115_F" 3 5)" --floors

# C-2: a file absent on one side is an empty file, not a failure.
fl_fixture alpha floors
commit_all "no floors file"; story_branch
fl_write "$H115_F" 'floor | alpha | 3'
expect_suites "C-2: a floors file absent at the merge base reads as empty: alpha's line is added, none -> 3" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" none 3)
$H149_COPY" --floors

# C-2: a suite repeated inside one file takes its last line.
fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | alpha | 3'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 9' 'floor | alpha | 3'
expect_suites "C-2: a repeated suite whose FIRST line changed and last did not names nothing" 1 \
  "" whole "$(fl_none)" --floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | alpha | 9'
expect_suites "C-2: a repeated suite whose LAST line changed is named, 3 -> 9" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 9)
$H149_COPY" --floors

# C-2: a line removed names nothing; a value that is not a number is text.
fl_fixture alpha beta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 3'
expect_suites "C-2: a floor line REMOVED in the working tree names nothing" 1 \
  "" whole "$(fl_none)" --floors
fl_write "$H115_F" 'floor | alpha | five' 'floor | beta | 4'
expect_suites "C-2: a value changed to one that is not a number still names the suite, 3 -> five" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 five)
$H149_COPY" --floors

# ---------------------------------------------------------------------------
describe "HARNESS-149 AC-2: project-floors.conf names its suite and never adds floors; a suite with no file names nothing"

fl_fixture alpha floors project-mine
fl_write "$H115_F" 'floor | alpha | 3'
fl_write "$H149_PF" 'floor | project-mine | 2'
commit_all "floors"; story_branch
fl_write "$H149_PF" 'floor | project-mine | 4'
expect_suites "AC-2: a changed project-mine line names project-mine, and not floors" 0 \
  "project-mine" whole "$(fl_line project-mine "$H149_PF" 2 4)" --floors
fl_write "$H115_F" 'floor | alpha | 5'
expect_suites "AC-2: with alpha changed as well, floors is added on alpha's account; the names are united and sorted" 0 \
  "alpha
floors
project-mine" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY
$(fl_line project-mine "$H149_PF" 2 4)" --floors

fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 3' 'floor | ghost | 1'
expect_suites "AC-2: a line added for a suite with no .test.sh names nothing, so no floor changed" 1 \
  "" whole "$(fl_none)" --floors

fl_fixture alpha floors project-mine
fl_write "$H115_F" 'floor | alpha | 3'
fl_write "$H149_PF" 'floor | project-mine | 2'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 3' 'floor | ghost | 1'
fl_write "$H149_PF" 'floor | project-mine | 4'
expect_suites "AC-2: a fileless ghost in floors.conf beside a changed project-mine adds no floors: only printed names count" 0 \
  "project-mine" whole "$(fl_line project-mine "$H149_PF" 2 4)" --floors

# R-2 (return to RED, diff review round 1, finding 3). C-1's "each once"
# ACROSS the two files: alpha changed in floors.conf and added to
# project-floors.conf is named once, on floors.conf's line, which comes first.
fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5'
fl_write "$H149_PF" 'floor | alpha | 5'
expect_suites "R-2: alpha changed in floors.conf and added to project-floors.conf is named once, with floors.conf's line alone" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors

# ---------------------------------------------------------------------------
describe "HARNESS-149 AC-3: no floor changed, or no comparison, is exit 1 with one stderr line; bad arguments are usage"

fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3'
commit_all "floors"; story_branch
expect_suites "AC-3: a branch with no change at all: exit 1, stdout empty, the no-floor-changed line" 1 \
  "" whole "$(fl_none)" --floors
put src/app.ts 'export const a = 1'; commit_all "source only"
expect_suites "AC-3: a branch changing only a source file: exit 1, the no-floor-changed line" 1 \
  "" whole "$(fl_none)" --floors

# An explicit base ref is the one compared against: `release` predates main's
# floor change, so against release alpha changed and against main it did not.
fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3'
commit_all "floors"
gitc branch release >/dev/null 2>&1
fl_write "$H115_F" 'floor | alpha | 5'; commit_all "alpha 5 on main"
story_branch
expect_suites "C-1: \`--floors release\` compares against release and names alpha and floors" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors release
expect_suites "C-1 control: \`--floors\` on the same checkout resolves main, where nothing changed" 1 \
  "" whole "$(fl_none main)" --floors

new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch -M trunk >/dev/null 2>&1; story_branch
put src/app.ts 'export const a = 1'; commit_all "source only"
expect_suites "AC-3: neither origin/main nor main resolves: cannot compare, saying so" 1 \
  "" whole "${H149_PRE}cannot compare: no origin/main or main to compare against" --floors
expect "AC-3 control: the run/skip mode on the same checkout still answers its fallback run line" 0 \
  "selftest-needed: run $D cannot compute the diff: no origin/main or main to compare against; defaulting to run" no

new_fixture; SN="$d/scripts/selftest-needed.sh"
gitc branch -M story/T-1-fixture >/dev/null 2>&1
put src/app.ts 'export const a = 1'; commit_all "source only"
empty_tree="$(gitc mktree </dev/null 2>/dev/null)"
unrelated="$(gitc commit-tree "$empty_tree" -m unrelated 2>/dev/null)"
gitc update-ref refs/heads/main "$unrelated" >/dev/null 2>&1
expect_suites "AC-3: main resolves but shares no history: cannot compare, no merge base with main" 1 \
  "" whole "${H149_PRE}cannot compare: no merge base with main" --floors

nd="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"; FIXES+=("$nd")
mkdir -p "$nd/.claude" "$nd/$SUBDIR"
cp -r "$REPO_ROOT/scripts" "$nd/scripts"
cp -r "$REPO_ROOT/.claude/hooks" "$nd/.claude/hooks"
cp -r "$REPO_ROOT/.claude/harness" "$nd/.claude/harness"
CEIL="$(dirname "$nd")"
d="$nd"; SN="$d/scripts/selftest-needed.sh"
expect_suites "AC-3: outside any git checkout: cannot compare, not a git checkout" 1 \
  "" whole "${H149_PRE}cannot compare: not a git checkout" --floors
CEIL=""

# The merge base's blob for floors.conf, its loose object file removed: in
# the tree, and unreadable. Read as empty it would make alpha look added.
fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3' '# h149 unreadable-blob fixture'
commit_all "floors"; story_branch
h149_blob="$(gitc rev-parse "main:$H115_F" 2>/dev/null)"
rm -f "$d/.git/objects/${h149_blob:0:2}/${h149_blob:2}"
assert_eq "precondition: the merge base lists floors.conf in its tree and its blob cannot be read" "listed:unreadable" \
  "$(gitc ls-tree main -- "$H115_F" 2>/dev/null | awk 'length { printf "listed" }'):$(gitc cat-file -e "$h149_blob" 2>/dev/null && printf readable || printf unreadable)"
fl_write "$H115_F" 'floor | alpha | 5' '# h149 unreadable-blob fixture'
expect_suites "AC-3: a floors file in the merge base's tree that cannot be read from it: cannot compare, naming the file and the merge base" 1 \
  "" whole "${H149_PRE}cannot compare: cannot read $H115_F at merge-base $(short main)" --floors

fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5'
for args in "--floors main extra" "--floors -x" "--floors --suites" "--suites --floors" "main --floors"; do
  es_run "$d" $args   # split on purpose: each string is an argument list
  assert_eq "AC-3: \`$args\` exits 2" 2 "$RC"
  assert_eq "AC-3: \`$args\` prints nothing on stdout" 0 "$NOUT"
  assert_eq "AC-3: \`$args\` prints exactly the three-line usage text on stderr" "$H149_USAGE" "$ERR"
done

# R-1 (return to RED, diff review round 1, finding 2). Two causes the four
# cases above do not reach: the step that READS the floor lines failing, and a
# floors file at the real one's size (130,888 bytes on this branch).
#
# (a) THE STUB. An `awk` first on PATH that exits 126 when any argument holds
# the text `floor`, and otherwise execs the real awk. Nothing else the script
# runs in this mode passes awk that text: lib.sh holds no `floor` anywhere,
# and no awk program in selftest-needed.sh mentions it but the floor-reading
# one, which tests `kind != "floor"` (any reader of floor lines has to name
# the kind), and the two that print its result, which run only after it has
# succeeded. So the stub breaks that step and only that step before it: the
# --suites control below runs every other awk under the same stub
# and answers as AC-1's control does without it. The exit-2 stub of
# HARNESS-077 AC-3(b) breaks every awk, which here would reach `cannot load`
# or `classify_stdin` first and pass for the wrong reason. The script's own
# process only: h149_stub_run puts the stub on PATH inside its subshell, and
# the suite's own awk is untouched.
H149_BIN="$WORK/h149bin"
mkdir -p "$H149_BIN"
printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in *floor*) exit 126 ;; esac; done\nexec %q "$@"\n' \
  "$(command -v awk)" > "$H149_BIN/awk"
chmod +x "$H149_BIN/awk"

# h149_stub_run <cwd> [args...]   es_run's captures (RC, OL, NOUT, OUTS, ERR,
# ERR1), with H149_BIN first on PATH for the script's process alone.
h149_stub_run() {
  local cwd="$1" i; shift
  ( cd "$cwd" && PATH="$H149_BIN:$PATH" GIT_CEILING_DIRECTORIES="$CEIL" bash "$SN" "$@" ) >"$WORK/o" 2>"$WORK/e"
  RC=$?
  OL=(); mapfile -t OL < "$WORK/o"
  for i in "${!OL[@]}"; do OL[$i]="${OL[$i]%$'\r'}"; done
  NOUT="${#OL[@]}"
  OUTS=""; [ "$NOUT" -gt 0 ] && OUTS="$(printf '%s\n' "${OL[@]}")"
  ERR=""; [ -s "$WORK/e" ] && ERR="$(cat "$WORK/e")"
  ERR="${ERR//$'\r'/}"; ERR1="${ERR%%$'\n'*}"
}

assert_eq "R-1 precondition: with the stub first on PATH, an awk program not naming floor runs as awk" \
  "through" "$(PATH="$H149_BIN:$PATH" awk 'BEGIN { print "through" }' 2>/dev/null)"
assert_eq "R-1 precondition: with the stub first on PATH, an awk program naming floor exits 126" \
  126 "$(PATH="$H149_BIN:$PATH" awk 'BEGIN { k = "floor" }' >/dev/null 2>&1; printf '%s' "$?")"

fl_fixture alpha floors
fl_write "$H115_F" 'floor | alpha | 3'
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5'
expect_suites "R-1 control: without the stub, this checkout's alpha 3 -> 5 names alpha and floors" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors
H149_CC="${H149_PRE}cannot compare: "
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  h149_stub_run "$cwd" --floors
  assert_eq "R-1: an awk that fails reading the floor lines is cannot compare, never no floor changed [from $where]: exits 1" 1 "$RC"
  assert_eq "R-1: an awk that fails reading the floor lines is cannot compare, never no floor changed [from $where]: stdout is empty" 0 "$NOUT"
  assert_eq "R-1: an awk that fails reading the floor lines is cannot compare, never no floor changed [from $where]: stderr is exactly one line" 1 "$(nlines "$ERR")"
  assert_eq "R-1: an awk that fails reading the floor lines is cannot compare, never no floor changed [from $where]: the line begins \`cannot compare: \`" \
    "$H149_CC" "${ERR1:0:${#H149_CC}}"
done
for where in root subdir; do
  cwd="$d"; [ "$where" = subdir ] && cwd="$d/$SUBDIR"
  h149_stub_run "$cwd" --suites
  assert_eq "R-1 control: under the same stub --suites answers as without it, so the stub breaks only the floor reading [from $where]: exits 0" 0 "$RC"
  assert_eq "R-1 control: under the same stub --suites answers as without it, so the stub breaks only the floor reading [from $where]: stdout is exactly all" "all" "$OUTS"
  assert_eq "R-1 control: under the same stub --suites answers as without it, so the stub breaks only the floor reading [from $where]: stdout has exactly 1 line" 1 "$NOUT"
  assert_eq "R-1 control: under the same stub --suites answers as without it, so the stub breaks only the floor reading [from $where]: stderr is exactly the pinned text" \
    "${SUITES_ALL}$H115_F is mapped by no rule; defaulting to every suite" "$ERR"
done

# (b) A floors file past 131,072 bytes, on both sides: a comment block of
# 1,000 lines of 146 bytes. Linux refuses to start a program one of whose
# environment strings is longer than that (MAX_ARG_STRLEN), so a reader that
# hands the text over in the environment answers "no floor changed" there.
# Red only on Linux: on Windows the same call works, and this passes on
# arrival (story, R-1).
h149_big="$(awk 'BEGIN { s = sprintf("%138s", ""); gsub(/ /, "x", s); for (i = 0; i < 1000; i++) print "# h149 " s }')"
fl_fixture alpha beta floors
fl_write "$H115_F" 'floor | alpha | 3' 'floor | beta | 4' "$h149_big"
commit_all "floors"; story_branch
fl_write "$H115_F" 'floor | alpha | 5' 'floor | beta | 4' "$h149_big"
assert_eq "R-1 precondition: floors.conf is over 131,072 bytes at the merge base and in the working tree" "over:over" \
  "$([ "$(gitc cat-file -s "main:$H115_F" 2>/dev/null || printf 0)" -gt 131072 ] && printf over || printf under):$([ "$(wc -c < "$d/$H115_F")" -gt 131072 ] && printf over || printf under)"
expect_suites "R-1: a floors.conf over 131,072 bytes with alpha 3 -> 5 still names alpha and floors" 0 \
  "alpha
floors" whole "$(fl_line alpha "$H115_F" 3 5)
$H149_COPY" --floors

# ---------------------------------------------------------------------------
# AC-4: the 2026-12-05 failure, found by one suite. `alpha` is a stub suite
# that prints its own summary line (C-6), which is what selftest.sh's
# executed_count reads; the run is the fixture's own copy of selftest.sh.
describe "HARNESS-149 AC-4: the suite --floors names, run on its own, fails on the floor the diff raised past it"

# h149_alpha <old> <new>   d := a fixture whose alpha executes 3 assertions,
# its floor <old> on main and <new> committed on the story branch.
h149_alpha() {
  new_fixture; SN="$d/scripts/selftest-needed.sh"
  mkdir -p "$d/.claude/tests"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "alpha: 3 passed, 0 failed\n"' > "$d/.claude/tests/alpha.test.sh"
  fl_write "$H115_F" "$1"
  commit_all "alpha at its old floor"; story_branch
  fl_write "$H115_F" "$2"
  commit_all "alpha at its new floor"
}
# h149_run_alpha   The fixture's selftest.sh, alpha alone: ST_RC, ST_OUT.
h149_run_alpha() {
  ST_OUT="$( cd "$d" && env -u SELFTEST_JOBS VERBOSE= bash scripts/selftest.sh alpha 2>&1 )"; ST_RC=$?
  ST_OUT="${ST_OUT//$'\r'/}"
}
h149_lines_equal() {   # <line>   lines of ST_OUT exactly <line>
  awk -v l="$1" '$0 == l { c++ } END { print c + 0 }' <<H149_ST
$ST_OUT
H149_ST
}

h149_alpha 'floor | alpha | 3' 'floor | alpha | 5'
expect_suites "AC-4: alpha's floor raised 3 -> 5 names alpha alone" 0 \
  "alpha" whole "$(fl_line alpha "$H115_F" 3 5)" --floors
h149_run_alpha
assert_eq "AC-4: \`bash scripts/selftest.sh alpha\` then exits non-zero" yes \
  "$([ "$ST_RC" -ne 0 ] && printf yes || printf no)"
assert_eq "AC-4: and prints selftest.sh's floor line for alpha, exactly once" 1 \
  "$(h149_lines_equal "FAIL alpha  did 3 units of work, below the floor of 5 in $H115_F")"

h149_alpha 'floor | alpha | 3' 'floor |   alpha |    3   '
expect_suites "AC-4 control: alpha's floor 3 -> 3 padded differently names nothing" 1 \
  "" whole "$(fl_none)" --floors

h149_alpha 'floor | alpha | 2' 'floor | alpha | 3'
expect_suites "AC-4 control: alpha's floor raised 2 -> 3 names alpha" 0 \
  "alpha" whole "$(fl_line alpha "$H115_F" 2 3)" --floors
h149_run_alpha
assert_eq "AC-4 control: and its single-suite run exits 0" 0 "$ST_RC"
assert_eq "AC-4 control: and its last line is \`1 harness suite(s) passed.\`" "1 harness suite(s) passed." \
  "${ST_OUT##*$'\n'}"

# ---------------------------------------------------------------------------
# AC-5: GATES -> REVIEW step 2 asks --floors and runs what it names before
# the --changed run. floors_step_problems <root> is C-4's guard: step 2 as
# AS_STEP2 reads it (procedure_view, from the head line to the next `3. `,
# lines trimmed and joined by single spaces), one `<path>: <reason>` line per
# violation, nothing on a compliant tree, always 0. A fixture is a root with
# a stub command file and a procedure file.
describe "HARNESS-149 AC-5: step 2 runs the suites whose floor changed, one after another, before the --changed run"

FSP_N1='`bash scripts/selftest-needed.sh --floors`'
FSP_N2='`bash scripts/selftest.sh <suite>`'
FSP_N3='one after another'
FSP_N4='do not start the `--changed` run on that tree'
FSP_N5='The `--changed` run still selects and runs these suites'
FSP_CHG='`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
FSP_R1="$H136_P: step 2 does not run the suites whose floor changed before the --changed run"
FSP_R2="$H136_P: step 2 asks --floors after the --changed run has started"

floors_step_problems() {
  local root="$1" text step miss=0 p a b
  text="$(procedure_view "$root" 2>/dev/null | tr -d '\r')"
  step="$(awk -v h="$AS_STEP2_HEAD" '
      f && /^3\. / { exit }
      $0 == h { f = 1 }
      f { sub(/^[ \t]+/, ""); sub(/[ \t]+$/, ""); out = (out == "" ? $0 : out " " $0) }
      END { print out }' <<FSP_TEXT
$text
FSP_TEXT
)"
  [ -n "$step" ] || miss=1
  for p in "$FSP_N1" "$FSP_N2" "$FSP_N3" "$FSP_N4" "$FSP_N5"; do
    case "$step" in *"$p"*) ;; *) miss=1 ;; esac
  done
  [ "$miss" = 0 ] || printf '%s\n' "$FSP_R1"
  case "$step" in
    *"$FSP_N1"*)
      case "$step" in
        *"$FSP_CHG"*)
          a="${step%%"$FSP_N1"*}"; b="${step%%"$FSP_CHG"*}"
          [ "${#a}" -lt "${#b}" ] || printf '%s\n' "$FSP_R2" ;;
      esac ;;
  esac
  return 0
}

# fsp_root <step-2 text>   A fresh root holding the stub command file and a
# procedure file whose step 2 is <step-2 text>, between a step 1 and a 3.
fsp_root() {
  local r
  r="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"; FIXES+=("$r")
  mkdir -p "$r/.claude/commands" "$r/.claude/harness"
  printf '%s\n' '---' 'description: fixture' '---' '' 'Story: $1' > "$r/.claude/commands/advance-story.md"
  printf '%s\n' '# fixture procedure' '' '1. The first step.' "$1" '3. The third step.' > "$r/$H136_P"
  FSP=$r
}

# The passage as C-3 gives it, wrapped as written there.
FSP_PASSAGE_WRAPPED="$AS_STEP2_HEAD
   story's changes, committed or not, include a path.
   on the same answer. On \`run\`, first ask
   \`bash scripts/selftest-needed.sh --floors\`: it names the suites whose
   floor line this story's diff changed, and \`floors\`, the suite that
   checks the copied table, when the change is in \`floors.conf\`. Run each
   suite it names on its own, \`bash scripts/selftest.sh <suite>\`, one after
   another, each detached as the \`--changed\` run below is and each ended
   before the next starts, and all of them before the \`--changed\` run
   starts. A single suite does not wait in the machine queue, and it
   enforces its own floor. Paste each run's last line into \`## Notes\`. A
   suite that fails there would fail the \`--changed\` run too, much later:
   it takes GATES' own routes now (the feature-developer, or RED if a test
   is wrong), and you do not start the \`--changed\` run on that tree. When
   \`--floors\` names none (exit 1), go straight on. The \`--changed\` run
   still selects and runs these suites; nothing is taken out of it. Then
   \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` — the suites this
   story's diff can break, once, while the story is still at GATES."

# The same passage on one line, so that one phrase at a time can be removed.
FSP_ONE="first ask $FSP_N1: it names the suites whose floor line changed. Run each suite it names on its own, $FSP_N2, $FSP_N3, before the \`--changed\` run starts. A suite that fails takes GATES' own routes, and you $FSP_N4. $FSP_N5; nothing is taken out of it."
fsp_compliant() { # [passage]   head, the passage on one line, then the run
  printf '%s\n   on the same answer. On `run`, %s\n   Then %s — the suites this\n   story'"'"'s diff can break.' \
    "$AS_STEP2_HEAD" "${1-$FSP_ONE}" "$FSP_CHG"
}

# Step 2 as it stands before this story (7384ce0, procedure.md lines 365 to
# 378): from its head line through the line naming the --changed run. The
# rest of the step, to `3. `, holds none of N1 to N5 (checked at RED).
FSP_BEFORE="$AS_STEP2_HEAD
   story's changes, committed or not, include a path \`classify.sh\` calls
   \`harness\` - the files the harness suites read - and \`skip\` (exit 1)
   otherwise. When it cannot compute the diff (for example no base to compare
   against, no merge base, git failing, or its own library or \`paths.conf\`
   not loading) it says why and answers \`run\`. On \`skip\`,
   paste its line into \`## Notes\` as
   \`- Self-test skipped at GATES → REVIEW (<date>): selftest-needed: skip — ...\`
   and go on to step 3. A skipped run is deferred to CI, not lost: the full
   self-test still runs there, on the PR, or on the workflow's schedule
   where the step is \`selftest.sh --ci\`, which skips the upstream suites
   on the same answer. On \`run\`,
   \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` — the suites this
   story's diff can break, once, while the story is still at GATES."

# The whole passage, but only after the --changed run's code span.
FSP_LATE="$AS_STEP2_HEAD
   on the same answer. On \`run\`,
   $FSP_CHG — the suites this
   story's diff can break. After it has started, $FSP_ONE"

assert_eq "AC-5: over the real tree, floors_step_problems prints nothing" "" \
  "$(floors_step_problems "$REPO_ROOT")"

fsp_root "$FSP_PASSAGE_WRAPPED"
assert_eq "AC-5: a fixture holding C-3's passage as wrapped there prints nothing" "" "$(floors_step_problems "$FSP")"
fsp_root "$(fsp_compliant)"
assert_eq "AC-5: a fixture holding every phrase on one line, before the --changed run, prints nothing" "" \
  "$(floors_step_problems "$FSP")"
fsp_root "$(fsp_compliant | awk '{ printf "%s\r\n", $0 }')"
assert_eq "AC-5: the same fixture with CRLF line ends prints nothing" "" "$(floors_step_problems "$FSP")"

fsp_root "$FSP_BEFORE"
assert_eq "AC-5 control: step 2 as it stands before this story gives exactly the does-not-run line" "$FSP_R1" \
  "$(floors_step_problems "$FSP")"
fsp_root "$FSP_LATE"
assert_eq "AC-5 control: the whole passage only after the --changed code span gives exactly the asks-after line" "$FSP_R2" \
  "$(floors_step_problems "$FSP")"
fsp_root "2. some other step 2
   with $FSP_ONE and $FSP_CHG"
assert_eq "AC-5: a procedure whose step 2 head cannot be found gives exactly the does-not-run line" "$FSP_R1" \
  "$(floors_step_problems "$FSP")"

i=0
for p in "$FSP_N1" "$FSP_N2" "$FSP_N3" "$FSP_N4" "$FSP_N5"; do
  i=$((i+1))
  fsp_root "$(fsp_compliant "${FSP_ONE//"$p"/}")"
  assert_eq "AC-5: the compliant step with N$i (\`$p\`) alone removed gives exactly the does-not-run line" "$FSP_R1" \
    "$(floors_step_problems "$FSP")"
done


# ===========================================================================
# HARNESS-167. `--where [base-ref]`: may the self-test be left to CI? `ci`
# (exit 1) only when the Windows job's workflow is in the checkout, the diff
# touches neither it nor the recorded Git Bash, and doctor's `--git-bash`
# exits 0; anything else is `local` (exit 0) with the first reason that applies
# (Contract C-1).
#
# THE ORACLE (C-7) is mechanical: every line below is C-1's, written out whole
# with the em dash and compared whole by `expect`, from the root and from src/,
# with the exit status, the line count and an EMPTY stderr every time.
#
# ONE CHECKOUT, SWITCHED BETWEEN BRANCHES. `main` gains the workflow and then
# the record in two commits, so a branch taken before either has a diff that
# holds no deletion: `h167-early` lacks both, `h167-mid` lacks the record. The
# doctor is a stub (the real one exits 1 on CI's Ubuntu), and what it prints
# and exits is read from the environment, so a doctor fault changes no file:
# each single-fault case differs from the `ci` case in that one thing.
#
# THE THREE PATHS ARE NEVER SPELLED WHOLE HERE, comments included: each is
# built from two halves, as H115_F and H149_PF are, so this suite's copy in the
# real-tree fixtures mentions none of them and no selection count above moves.
#
# THE RED SHAPE. `--where` is a `-`-prefixed argument today: exit 2, the usage
# text on stderr, stdout empty. Every case runs regardless and every assertion
# is unconditional, so the executed count is the same in RED and GREEN.
H167_DOC="scripts/""doctor.sh"
H167_WF=".github/workflows/""selftest-windows.yml"
H167_CF=".claude/harness/""git-bash.conf"
H167_LOCAL="selftest-where: local $D "
H167_CI="selftest-where: ci $D $H167_WF runs this selection on the recorded Git Bash"
H167_NO_WF="${H167_LOCAL}this tree has no $H167_WF"
H167_NO_DOC="${H167_LOCAL}this tree has no $H167_DOC"
H167_OK='  ok       git-bash     git 2.55.0.windows.5, bash 5.3.15, msys 3.6.10, as recorded\n'

h167_diff() { printf '%sthe diff changes %s, which the Windows job itself depends on' "$H167_LOCAL" "$1"; }
h167_doctor() { printf '%sbash %s --git-bash exited %s: %s' "$H167_LOCAL" "$H167_DOC" "$1" "$2"; }
h167_cannot() { printf '%scannot compute the diff: %s; defaulting to local' "$H167_LOCAL" "$1"; }

# h167_says <rc> [stdout] [stderr]   What the stub does from now on; the two
# texts are printf %b's, so `\n`, `\r` and `\t` in them are the characters.
export H167_ASKED="$WORK/h167-asked" H167_RC=0 H167_OUT="" H167_ERR=""
h167_says() { H167_RC="$1"; H167_OUT="${2-}"; H167_ERR="${3-}"; }
h167_stub() {
  mkdir -p "$1/scripts"
  cat > "$1/$H167_DOC" <<'STUB'
#!/usr/bin/env bash
printf '<%s>\n' "$*" >> "$H167_ASKED"
printf '%b' "$H167_OUT"
printf '%b' "$H167_ERR" >&2
exit "$H167_RC"
STUB
}
h167_on() { gitc checkout -q "$1" >/dev/null 2>&1; }
# h167_clean   The checkout as its branch committed it, untracked files gone.
h167_clean() { gitc reset -q --hard >/dev/null 2>&1; gitc clean -fdq >/dev/null 2>&1; }

new_fixture; H167_D="$d"; SN="$d/scripts/selftest-needed.sh"
h167_stub "$d"; commit_all "the stub doctor"
gitc checkout -q -b h167-early >/dev/null 2>&1; put scripts/x.sh; commit_all "x"
h167_on main; put "$H167_WF" 'on: pull_request'; commit_all "the workflow"
gitc branch release >/dev/null 2>&1
gitc checkout -q -b h167-mid >/dev/null 2>&1; put scripts/x.sh; commit_all "x"
h167_on main; put "$H167_CF" 'bash 5.3.15'; commit_all "the record"
gitc checkout -q -b h167-src >/dev/null 2>&1; put src/app.ts 'export const a = 1'; commit_all "source"
h167_on main; story_branch
# Beside one ordinary harness path, three names that only resemble the two.
put scripts/x.sh; put "$H167_WF.bak"; put "$H167_CF.old"; put "docs/$H167_CF"; commit_all "x and three near misses"

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-1: --where answers ci when the workflow is there, the diff leaves it and the record alone, and doctor exits 0"

h167_says 0 "$H167_OK"
: > "$H167_ASKED"
expect "AC-1: all three hold, the diff holding names that only begin or end like the two paths" 1 "$H167_CI" yes --where
assert_eq "C-1: doctor was asked once per run, with --git-bash and nothing else" "<--git-bash>
<--git-bash>" "$(cat "$H167_ASKED")"
assert_eq "C-1: --where wrote nothing: the checkout is as committed" "" "$(gitc status --porcelain 2>/dev/null)"
expect "AC-2: on the same checkout the run/skip mode still answers its run line" 0 \
  "selftest-needed: run $D 3 harness path(s) changed against main (merge-base $(short main)): $H167_CF.old, $H167_WF.bak, scripts/x.sh" yes
expect_suites "AC-2: on the same checkout --suites still answers all, the first path mapped by no suite" 0 \
  "all" whole "${SUITES_ALL}$H167_CF.old is mapped by no rule; defaulting to every suite" --suites
h167_says 0 "$H167_OK" 'a warning on stderr\n'
expect "AC-1: a doctor that exits 0 and also writes to stderr is still ci, its stderr not passed on" 1 "$H167_CI" yes --where

h167_says 0 "$H167_OK"
h167_on h167-src
expect "C-1: --where does not ask whether a self-test is needed: a source-only diff is ci too" 1 "$H167_CI" yes --where
expect "AC-2: and on that checkout the run/skip mode still answers skip" 1 \
  "selftest-needed: skip $D no harness path among 1 changed path(s) against main (merge-base $(short main))$CI_TAIL" yes

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-1: with no workflow in the checkout, --where answers local, whatever else is wrong"

h167_on h167-early
expect "AC-1 single fault: no workflow file" 0 "$H167_NO_WF" yes --where
put "$H167_CF"; h167_says 1 '  STALE    git-bash     recorded bash 5.3.15, found 5.2.37\n'
expect "C-1 order: no workflow, a changed record and a failing doctor give the workflow's line" 0 "$H167_NO_WF" yes --where
h167_clean; h167_says 0 "$H167_OK"
h167_on story/T-1-fixture; rm -f "${d:?}/${H167_WF:?}"
expect "C-1 order: a workflow the diff DELETES is looked for on disk: absent, not changed" 0 "$H167_NO_WF" yes --where
h167_clean

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-1: a diff that touches the workflow or the record answers local: committed, uncommitted, untracked"

for p in "$H167_WF" "$H167_CF"; do
  put "$p" 'edited'
  expect "AC-1 single fault: ${p##*/} edited and not committed" 0 "$(h167_diff "$p")" yes --where
  gitc add -A >/dev/null 2>&1
  expect "AC-1 single fault: ${p##*/} edited and staged" 0 "$(h167_diff "$p")" yes --where
  gitc commit -qm "edited" >/dev/null 2>&1
  expect "AC-1 single fault: ${p##*/} edited and committed" 0 "$(h167_diff "$p")" yes --where
  gitc reset -q --hard HEAD~1 >/dev/null 2>&1
done
gitc mv "$H167_CF" "$H167_CF.moved" >/dev/null 2>&1
expect "C-1: the record renamed counts under its old name" 0 "$(h167_diff "$H167_CF")" yes --where
h167_clean
put "$H167_WF" 'edited'; put "$H167_CF" 'edited'
expect "C-1 order: both changed names the record" 0 "$(h167_diff "$H167_CF")" yes --where
h167_clean
put "$H167_WF" 'edited'; h167_says 1 '  STALE    git-bash     recorded bash 5.3.15, found 5.2.37\n'
expect "C-1 order: a changed workflow and a failing doctor give the diff's line" 0 "$(h167_diff "$H167_WF")" yes --where
rm -f "${d:?}/${H167_DOC:?}"
expect "C-1 order: a changed workflow and no doctor give the diff's line" 0 "$(h167_diff "$H167_WF")" yes --where
h167_clean; h167_says 0 "$H167_OK"

h167_on h167-early; put "$H167_WF"
expect "AC-1 single fault: an UNTRACKED workflow" 0 "$(h167_diff "$H167_WF")" yes --where
h167_clean; h167_on h167-mid
expect "control: the checkout the untracked record goes into is ci without it" 1 "$H167_CI" yes --where
put "$H167_CF"
expect "AC-1 single fault: an UNTRACKED record" 0 "$(h167_diff "$H167_CF")" yes --where
h167_clean; h167_on story/T-1-fixture

# `release` is main before the record: against it the record is in the diff.
expect "C-1: \`--where release\` compares against release, where the record is changed" 0 "$(h167_diff "$H167_CF")" yes --where release
expect "C-1 control: \`--where main\` on the same checkout is ci" 1 "$H167_CI" yes --where main

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-1: a doctor that is missing or does not exit 0 answers local, quoting its first line"

h167_says 1 '  STALE    git-bash     recorded bash 5.3.15, found 5.2.37\n  STALE    git-bash     recorded msys 3.6.10, found 3.6.5\n               the Windows CI job installs the recorded one: update it\n'
expect "AC-1 single fault: doctor exits 1 with two STALE rows and the hint: the first row, trimmed, its inner blanks kept" 0 \
  "$(h167_doctor 1 'STALE    git-bash     recorded bash 5.3.15, found 5.2.37')" yes --where
h167_says 2 '' 'doctor.sh: cannot compare this shell: the record is missing or has no git line\n'
expect "AC-1: doctor exits 2 with stderr alone: stderr's line" 0 \
  "$(h167_doctor 2 'doctor.sh: cannot compare this shell: the record is missing or has no git line')" yes --where
h167_says 3
expect "AC-1: doctor exits 3 and prints nothing: no output" 0 "$(h167_doctor 3 'no output')" yes --where
h167_says 1 '\n \t \r\n\t  STALE  a  * 100%% \\\\n  b \t\r\nsecond\n' 'on stderr\n'
expect "C-1: blank lines first, a CR, tabs, a star, percents and a backslash: stdout's first non-blank line, literally, before stderr's" 0 \
  "$(h167_doctor 1 'STALE  a  * 100%% \\n  b')" yes --where
h167_says 7 ' \r\n\n' '\n  only here  \n'
expect "C-1: a stdout of blank lines is not a line: stderr's first non-blank one" 0 "$(h167_doctor 7 'only here')" yes --where
h167_says 7 ' \n' '\t\r\n'
expect "C-1: both streams blank: no output" 0 "$(h167_doctor 7 'no output')" yes --where
h167_says 0 "$H167_OK"
rm -f "${d:?}/${H167_DOC:?}"
expect "AC-1: no doctor in the tree" 0 "$H167_NO_DOC" yes --where

# The doctor is the harness's own, beside the script; the workflow is the
# checkout's. The script is run from a second tree that has the stub and no
# workflow, over this checkout, whose doctor is still removed.
H167_SELF="$WORK/h167-self"; mkdir -p "$H167_SELF/.claude"
cp -r "$H167_D/scripts" "$H167_SELF/scripts"; cp -r "$H167_D/.claude/hooks" "$H167_SELF/.claude/hooks"
cp -r "$H167_D/.claude/harness" "$H167_SELF/.claude/harness"; h167_stub "$H167_SELF"
SN="$H167_SELF/scripts/selftest-needed.sh"
expect "C-1: the script run from another tree asks that tree's doctor and looks for the workflow in the checkout" 1 "$H167_CI" yes --where
SN="$H167_D/scripts/selftest-needed.sh"
h167_clean

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-1: when the diff cannot be computed, --where answers local with the reason, before any other"

h167_says 1 'no\n'
expect "C-1 order: no merge base and a failing doctor give the diff's reason" 0 \
  "$(h167_cannot 'no merge base with nosuchref')" yes --where nosuchref
h167_says 0 "$H167_OK"
gitc branch -M main h167-trunk >/dev/null 2>&1
expect "AC-1: neither origin/main nor main resolves" 0 \
  "$(h167_cannot 'no origin/main or main to compare against')" yes --where
gitc branch -M h167-trunk main >/dev/null 2>&1

# Each git listing failing alone: a git first on PATH that refuses one
# subcommand and otherwise is git.
H167_BIN="$WORK/h167bin"; mkdir -p "$H167_BIN"
printf '#!/usr/bin/env bash\n[ "${1-}" != "$H167_REFUSE" ] || exit 128\nexec %q "$@"\n' "$(command -v git)" > "$H167_BIN/git"
chmod +x "$H167_BIN/git"
export H167_REFUSE=diff
PATH="$H167_BIN:$PATH" expect "AC-1: git diff fails" 0 "$(h167_cannot 'git diff against main failed')" yes --where
H167_REFUSE=ls-files
PATH="$H167_BIN:$PATH" expect "AC-1: git ls-files fails" 0 "$(h167_cannot 'git ls-files failed')" yes --where
H167_REFUSE=none
PATH="$H167_BIN:$PATH" expect "control: the same git refusing nothing is ci" 1 "$H167_CI" yes --where

# An awk that fails empties the changed-path list without failing git: the
# other modes notice when the classify step fails, and so must this one, or a
# diff nobody could read is answered ci.
mkdir -p "$H167_BIN/awk2"
printf '#!/usr/bin/env bash\nexit 2\n' > "$H167_BIN/awk2/awk"; chmod +x "$H167_BIN/awk2/awk"
PATH="$H167_BIN/awk2:$PATH" expect "AC-1: an awk that fails, so the changed paths cannot be read" 0 \
  "$(h167_cannot 'cannot classify the changed paths: classify_stdin failed')" yes --where

mv "$d/.claude/harness/paths.conf" "$WORK/h167-paths.conf"
expect "AC-1: no paths.conf" 0 \
  "$(h167_cannot "cannot classify the changed paths: no $d/.claude/harness/paths.conf")" yes --where
h167_clean
# In the other modes the library's own error reaches stderr (HARNESS-077);
# here stderr is empty in every case (AC-1).
FLIB="$d/.claude/hooks/lib.sh"
awk 'NR == 2 { print "echo \"$NOPE_UNSET\"" } { print }' "$FLIB" > "$WORK/lib.sh" && cat "$WORK/lib.sh" > "$FLIB"
expect "AC-1: a lib.sh that fails to load, its error kept off stderr" 0 "$(h167_cannot "cannot load $FLIB")" yes --where
h167_clean

d="$H167_SELF"; SN="$d/scripts/selftest-needed.sh"; mkdir -p "$d/$SUBDIR"; CEIL="$WORK"
expect "AC-1: outside any git checkout" 0 "$(h167_cannot 'not a git checkout')" yes --where
CEIL=""

# ---------------------------------------------------------------------------
describe "HARNESS-167 C-1: --where's bad arguments are usage, and the header documents the mode"

d="$H167_D"; SN="$d/scripts/selftest-needed.sh"
for args in "--where -x" "--where main extra" "main --where" "--where --suites" "--suites --where"; do
  es_run "$d" $args   # split on purpose: each string is an argument list
  assert_eq "C-1: \`$args\` exits 2" 2 "$RC"
  assert_eq "C-1: \`$args\` prints nothing on stdout" 0 "$NOUT"
  assert_eq "C-1: \`$args\` prints exactly the usage text, its --where line last, on stderr" "$H149_USAGE" "$ERR"
done
assert_eq "C-1: the script's header has the line \`#   bash scripts/selftest-needed.sh --where [base-ref]\`, once" 1 \
  "$(snh_count '#   bash scripts/selftest-needed.sh --where [base-ref]')"

# ===========================================================================
# HARNESS-183. The script asked only whether paths.conf can be read. With its
# rules gone every path is `source`, so a branch that emptied the file was
# answered `skip`. A damaged file - no `test` rule, or not the rule
# `docs | **/*.md` - now answers as a missing one does, in every mode.
#
# THE ORACLE (C-9) is mechanical: the answers are C-3's, whole, from the root and
# from src/, with the exit status and the whole of stderr.
#
# ONE CHECKOUT in which every mode has a different answer to give: its diff adds
# scripts/x.sh, which a stub suite names, and moves a floor, and `--where` would
# say `ci`. The premise shows those answers with the whole file; without it a
# mode that failed for a reason of its own would look right here.
#
# EACH HALF DECIDES ALONE ONCE. Without its `test` rules the file still holds the
# docs rule; cut inside the last rule it still holds every `test` rule.
H183_PC=".claude/harness/paths.conf"
H183_LAST='docs | **/*.md'
new_fixture; H183_D="$d"; SN="$d/scripts/selftest-needed.sh"
H183_F="$WORK/h183"; mkdir -p "$H183_F"
gitc config core.autocrlf false   # the CRLF file is committed as it is

# The files, made from the fixture's own copy by what its lines say, never by
# number. A project that takes this suite may hold the rule higher up; `shipped`
# is then its file with the rule moved last. UTF-16 is what `>` writes in Windows
# PowerShell 5.1: a mark, then a NUL after each byte.
(
  cd "$H183_F" || exit 1
  tr -d '\r' < "$d/$H183_PC" > shipped
  if [ "$(awk '!/^[ \t]*(#|$)/ { l = $0 } END { print l }' shipped)" != "$H183_LAST" ]; then
    { grep -vxF "$H183_LAST" shipped; printf '%s\n' "$H183_LAST"; } > moved; mv moved shipped
  fi
  : > zero
  head -c 300 shipped > first300
  awk '/^[ \t]*harness[ \t]*\|/ { exit } { print }' shipped > beforeharness
  printf "$(od -An -v -tu1 shipped | awk 'BEGIN { printf "\\377\\376" }
    { for (i = 1; i <= NF; i++) printf "\\%03o\\000", $i }')" > utf16
  awk '!/^[ \t]*test[ \t]*\|/' shipped > notest
  _t="$(awk '{ l[NR] = $0 } !/^[ \t]*(#|$)/ { n = NR } END { for (i = 1; i <= n; i++) print l[i] }' shipped)"
  printf '%s' "${_t%?}" > insidelast
  crlf_copy shipped crlf
  awk -v r="$H183_LAST" '$0 == r { next } /^[ \t]*test[ \t]*\|/ && !d { print r; d = 1 } { print }' shipped > above
)
# h183_facts <name>   What that file holds beside the shipped one, read by a
# parser of the test's own: which of its rules, where the docs rule stands, and
# what its bytes and its end are like.
h183_facts() {
  local f="$H183_F/$1"
  printf '%s: %s' "$1" "$(LC_ALL=C awk -F'|' '
    function w(k) { return (!c[k] ? "no " : c[k] == a[k] ? "all " : "some ") k }
    FNR == 1 { part++ }
    { sub(/\r$/, "") } /^[ \t]*(#|$)/ || NF < 2 { next }
    { k = $1; g = $2; gsub(/[ \t]/, "", k); gsub(/[ \t]/, "", g); if (k !~ /^[a-z]+$/) next }
    part == 1 { a[k]++; next }
    { c[k]++; last = (k == "docs" && g == "**/*.md"); if (last) seen = 1 }
    END { printf "%s, %s, docs rule %s", w("harness"), w("test"), (!seen ? "gone" : last ? "last" : "not last") }' "$H183_F/shipped" "$f")"
  [ "$(tr -d '\000' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', NULs'
  [ "$(tr -d '\r' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', CRs'
  case "$1" in
    zero|first300) printf ', %d bytes' "$(wc -c < "$f")" ;;
    beforeharness) printf ', cut at [%s]' "$(awk -v n="$(awk 'END { print NR }' "$f")" 'NR == n + 1 { sub(/[ \t]*\|.*/, ""); print }' "$H183_F/shipped")" ;;
    insidelast) printf ', ends in [%s]' "$(awk '{ l = $0 } END { print l }' "$f")"
      [ -z "$(tail -c 1 "$f")" ] || printf ' and no newline' ;;
  esac
  printf '\n'
}

# ---------------------------------------------------------------------------
describe "HARNESS-183 premise: what the damaged and the whole files hold, and what each mode answers with a whole one"

assert_eq "HARNESS-183 AC-1 premise: what each damaged file holds" "zero: no harness, no test, docs rule gone, 0 bytes
first300: no harness, no test, docs rule gone, 300 bytes
beforeharness: no harness, no test, docs rule gone, cut at [harness]
utf16: no harness, no test, docs rule gone, NULs
notest: all harness, no test, docs rule last
insidelast: all harness, all test, docs rule gone, ends in [docs | **/*.m] and no newline" \
  "$(for _n in zero first300 beforeharness utf16 notest insidelast; do h183_facts "$_n"; done)"
assert_eq "HARNESS-183 AC-3 premise: what each whole file holds" "shipped: all harness, all test, docs rule last
crlf: all harness, all test, docs rule last, CRs
above: all harness, all test, docs rule not last" \
  "$(for _n in shipped crlf above; do h183_facts "$_n"; done)"

h167_stub "$d"; h167_says 0 "$H167_OK"
put "$H167_WF" 'on: pull_request'; put "$H167_CF" 'bash 5.3.15'
put .claude/tests/alpha.test.sh '# runs scripts/x.sh'
put "$H131_FT" "# reads $H115_F"
fl_write "$H115_F" 'floor | alpha | 3'
cp "$H183_F/shipped" "$d/$H183_PC"
commit_all "a whole paths.conf"; story_branch
put scripts/x.sh; fl_write "$H115_F" 'floor | alpha | 5'; commit_all "x and a floor"

h183_whole=""
for _m in "" --suites --where --floors; do
  es_run "$d" $_m   # split on purpose: no option is no argument
  h183_whole="$h183_whole${_m:-no option}: exit $RC, ${OUTS//$'\n'/, }
"
done
assert_eq "HARNESS-183 AC-1 premise: with the whole file no mode gives the answer it must give with a damaged one, but the exit status of three" \
  "no option: exit 0, selftest-needed: run $D 2 harness path(s) changed against main (merge-base $(short main)): $H115_F, scripts/x.sh
--suites: exit 0, alpha, floors
--where: exit 1, $H167_CI
--floors: exit 0, alpha, floors
" "$h183_whole"

# ---------------------------------------------------------------------------
describe "HARNESS-183 AC-1: with a damaged paths.conf a harness change answers run, and says why"

H183_WHY="cannot classify the changed paths: $d/$H183_PC is empty, cut short or unreadable: it must hold a \`test\` rule and the rule \`docs | **/*.md\`"
while IFS='|' read -r _n _what; do
  cp "$H183_F/$_n" "$d/$H183_PC"
  expect "HARNESS-183 AC-1: $_what" 0 \
    "selftest-needed: run $D cannot compute the diff: $H183_WHY; defaulting to run" yes
done <<'EOF_KINDS'
first300|the first 300 bytes
beforeharness|cut just before the first harness rule
utf16|as UTF-16
notest|without its test rules
insidelast|cut inside its last rule
zero|zero bytes
EOF_KINDS
expect_suites "HARNESS-183 AC-1: zero bytes: --suites answers all, giving the reason" 0 \
  "all" whole "$SUITES_FB_PRE$H183_WHY$SUITES_FB_SUF" --suites
expect "HARNESS-183 AC-1: zero bytes: --where answers local, giving the reason" 0 \
  "$(h167_cannot "$H183_WHY")" yes --where
expect_suites "HARNESS-183 AC-1: zero bytes: --floors cannot compare, giving the reason" 1 \
  "" whole "${H149_PRE}cannot compare: $H183_WHY" --floors
h167_clean

# ---------------------------------------------------------------------------
describe "HARNESS-183 AC-3 control: with a whole paths.conf the answers are the ordinary ones"

# Each file is committed on main first, so it is not itself a changed path.
while IFS='|' read -r _n _what; do
  h167_on main
  cp "$H183_F/$_n" "$d/$H183_PC"; commit_all "$_what"
  gitc checkout -q -B story/T-1-fixture >/dev/null 2>&1
  put scripts/x.sh
  expect "HARNESS-183 AC-3: $_what: a harness change answers its ordinary run line" 0 \
    "selftest-needed: run $D 1 harness path(s) changed against main (merge-base $(short main)): scripts/x.sh" yes
  rm -f "$d/scripts/x.sh"; put src/app.ts 'export const a = 1'
  expect "HARNESS-183 AC-3: $_what: a source-only change answers its ordinary skip line" 1 \
    "selftest-needed: skip $D no harness path among 1 changed path(s) against main (merge-base $(short main))$CI_TAIL" yes
  rm -f "$d/src/app.ts"
  assert_eq "HARNESS-183 AC-3 premise: $_what: the file in the checkout was that one, byte for byte" same \
    "$(cmp -s "$H183_F/$_n" "$d/$H183_PC" && printf same || printf differs)"
done <<'EOF_KINDS'
shipped|the shipped file
crlf|the shipped file with CRLF endings
above|with the docs rule standing above the test rules
EOF_KINDS

summary "selftest-needed"
