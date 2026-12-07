#!/usr/bin/env bash
# Tests for scripts/selftest.sh's ASSERTION FLOORS.
#
# PORTED FROM A CONSUMING PROJECT, manga-translator's MT-039, which built this
# and shipped it downstream while upstream had nothing like it. It came back
# because a refresh would have deleted it: `scripts/selftest.sh` and
# `.claude/tests/_lib.sh` are REPLACED by refresh-harness.sh while
# `floors.conf` and this suite are KEPT, so the implementation would have gone
# and its configuration and tests would have stayed - the H26 shape the refresh
# script's own header warns about. Ported rather than overwritten.
#
# The problem it solves: selftest.sh runs each harness suite and reads its exit
# status and nothing else. A suite that executed zero assertions exits 0; a
# suite replaced by a single `printf` exits 0. So each suite declares in
# .claude/tests/floors.conf how much work it is worth, and a suite that does
# less fails the run even when it exits 0. It is the `evidence`/`floor` idea
# project.conf already applies to GATES, turned on the harness's own tests.
#
# Two things about this file are worth knowing before changing it.
#
# 1. The floor is the EXECUTED assertion count - the `N` of summary()'s
#    `<name>: N passed, M failed` line - and not the number of `assert_` call
#    sites in the source. They are different numbers, and measured on THIS
#    tree rather than inherited: `profiles` is ONE call site inside a loop and
#    37 executed assertions; `lib` is 50 call sites and 139. A call-site floor
#    for `profiles` would be 1, and deleting 36 of its 37 assertions would
#    satisfy it. Every fixture suite below is generated in that same shape -
#    one call site, a loop - so the distinction is live in every case rather
#    than argued about in a comment.
#
# 2. Every fixture runs against a THROWAWAY tree, never this checkout. The
#    fixture gets its own .claude/tests with its own suites and its own
#    floors.conf, so nothing here depends on - or disturbs - the real suites
#    whose counts the shipped floors.conf records.
#
# The real-tree assertion block - the shipped floors file has a floor for every
# suite, each at the count measured from a full run of this repository - lives
# in floors.test.sh, beside this file (HARNESS-131). It moved so that a story
# raising a floor selects that suite before a PR, not this one; this suite
# never reads the real floors file. (The name is left bare on purpose: the
# whole path here would make every edit to that suite's table select this
# one again.)
#
# fixture-only: .claude/tests/floors.conf
#   writes its fixture's own floors files; never reads the real one.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_project_fixture)"
# HARNESS-036: the cases at the end background selftest.sh runs whose suites
# hold on files. On any exit, release every hold and wait every background run
# (each hold is bounded, so the wait is too) before the fixture is removed.
BG=""
selftest_cleanup() {
  local p
  mkdir -p "$FIX/mk/release" 2>/dev/null && : > "$FIX/mk/release/all"
  for p in $BG; do wait "$p" 2>/dev/null; done
  rm -rf "$FIX"
}
trap selftest_cleanup EXIT

mkdir -p "$FIX/.claude/tests"
# The REAL _lib.sh, for the same reason make_fixture copies the real paths.conf:
# the summary() format string this story reads is the one the repository ships.
cp "$REPO_ROOT/.claude/tests/_lib.sh" "$FIX/.claude/tests/_lib.sh"

# --- fixture helpers ---------------------------------------------------------

# reset_suites   Empties the fixture's test directory and BOTH floors files.
# HARNESS-020 added project-floors.conf; a block that writes one and a later
# block that assumes it absent would otherwise be coupled through the fixture.
reset_suites() {
  rm -f "$FIX"/.claude/tests/*.test.sh "$FIX/.claude/tests/floors.conf" \
        "$FIX/.claude/tests/project-floors.conf"
}

# passing_suite <name> <n>   A suite with exactly ONE `assert_` call site,
# executed <n> times. That shape is AC-7's subject, not an accident of writing.
passing_suite() {
  {
    printf '#!/usr/bin/env bash\n'
    printf '. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"\n'
    printf 'i=0\n'
    printf 'while [ $i -lt %d ]; do\n' "$2"
    printf '  assert_eq "case $i" x x\n'
    printf '  i=$((i+1))\n'
    printf 'done\n'
    printf 'summary "%s"\n' "$1"
  } > "$FIX/.claude/tests/$1.test.sh"
}

# floors   floors.conf body on stdin.
floors() { cat > "$FIX/.claude/tests/floors.conf"; }

# selftest [args...]   Runs the fixture's copy of scripts/selftest.sh. Sets
# `out` and `RC` as globals rather than echoing, so that $? survives.
selftest() { out="$( cd "$FIX" && bash scripts/selftest.sh "$@" 2>&1 )"; RC=$?; }

# shortfall   The floor-shortfall line out of the last run, or empty. Empty is
# never treated as a match by the assertions below: a preceding assert_contains
# on the WHOLE output reports what was printed instead.
#
# ONE awk over a here-string, not `grep | head -1`. The ported original was
# `printf | grep -F | head -1`, and check-sigpipe.sh flagged it on arrival:
# `head` exits on its first line, the writer upstream takes SIGPIPE and dies
# 141, and under `pipefail` that corpse becomes the status. Fixed here rather
# than waived - the guard was right, and the downstream copy it came from has
# the same latent defect because its own guard predates the rule.
shortfall() {
  awk 'index($0, "below the floor") { print; exit }' <<SHORTFALL_OUT
$out
SHORTFALL_OUT
}

# ---------------------------------------------------------------------------
describe "AC-1  a suite below its floor fails the run, though the suite exits 0"

reset_suites
passing_suite new-story 21
floors <<'FLOORS'
floor | new-story | 22
FLOORS

# The premise, asserted rather than assumed: there is nothing wrong with the
# suite. 21 passing assertions, no failures, exit 0. That is precisely the
# state the existing exit-status check cannot see.
( cd "$FIX" && bash .claude/tests/new-story.test.sh >/dev/null 2>&1 )
assert_eq "the shrunken suite itself still exits 0" 0 "$?"

selftest new-story
assert_eq "but the self-test run exits non-zero" 1 "$RC"
assert_contains "and reports a floor shortfall" "below the floor" "$out"
line="$(shortfall)"
assert_contains "the shortfall names the suite" "new-story" "$line"
assert_contains "and both numbers, in the words gates.sh already uses" \
  "did 21 units of work, below the floor of 22" "$line"
assert_not_contains "the run does not also claim everything passed" \
  "harness suite(s) passed." "$out"

# ---------------------------------------------------------------------------
describe "AC-2  floors that match reality pass everything, and pass silently"

# The negative control for AC-1. A mechanism that satisfies AC-1 by failing
# always, or by failing any suite whose count it cannot parse, dies here.
reset_suites
passing_suite alpha 3
passing_suite beta  7
passing_suite gamma 1
floors <<'FLOORS'
# floors for the fixture suites
floor | alpha | 3
floor | beta  | 7
floor | gamma | 1
FLOORS
selftest
assert_eq "the run exits 0" 0 "$RC"
assert_contains "and says every suite passed" "3 harness suite(s) passed." "$out"
assert_not_contains "no suite is reported short" "below the floor" "$out"
assert_not_contains "and nothing is reported as a fault at all" "FAIL" "$out"

# ---------------------------------------------------------------------------
describe "AC-3  a floor is a floor, not an equality"

# Without this the mechanism becomes a tax on every future story: a story that
# ADDS an assertion would have to edit floors.conf to stay green. One that
# REMOVES one must.
reset_suites
passing_suite new-story 23
floors <<'FLOORS'
floor | new-story | 22
FLOORS
selftest new-story
assert_eq "a suite above its floor exits 0" 0 "$RC"
assert_contains "and the run says it passed" "1 harness suite(s) passed." "$out"
assert_not_contains "no shortfall is reported for a suite that grew" \
  "below the floor" "$out"

# ---------------------------------------------------------------------------
describe "AC-4  the floor does not displace the check that already exists"

# 22 passing assertions and one failing: the floor of 22 is MET, and the run
# must fail anyway. A mechanism that reduces to "is the count high enough"
# passes a suite whose assertions are red.
reset_suites
{
  printf '#!/usr/bin/env bash\n'
  printf '. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"\n'
  printf 'i=0\n'
  printf 'while [ $i -lt 22 ]; do\n'
  printf '  assert_eq "case $i" x x\n'
  printf '  i=$((i+1))\n'
  printf 'done\n'
  printf 'assert_eq "the one that is wrong" want got\n'
  printf 'summary "new-story"\n'
} > "$FIX/.claude/tests/new-story.test.sh"
floors <<'FLOORS'
floor | new-story | 22
FLOORS
selftest new-story
assert_eq "a failing assertion still fails the run" 1 "$RC"
assert_contains "the suite's own summary shows the floor was met" \
  "new-story: 22 passed, 1 failed" "$out"
assert_contains "and the run reports the suite as failed" \
  "harness suite(s) FAILED" "$out"
assert_not_contains "the floor is not what is blamed, because it was met" \
  "below the floor" "$out"

# ---------------------------------------------------------------------------
describe "AC-5  a malformed floors line is named, with its line and its fault"

# gates.sh:112 drops any `kind` it does not recognise, so a one-character typo
# switches a gate's evidence off in silence. A floors mechanism that inherits
# that silence is a floor a typo turns off with no output.

# (a) a floor naming a suite that does not exist.
reset_suites
passing_suite alpha 3
# Line 1 is the comment, 2 is blank, 3 is alpha's floor, and the fault is on
# line 4. The comment and the blank line are there so that a mechanism
# reporting a count of PARSED lines rather than a file line number gets the
# wrong answer here.
floors <<'FLOORS'
# a comment, and a blank line, before the fault

floor | alpha | 3
floor | ghost | 12
FLOORS
selftest
assert_eq "an unmatched floor fails the run" 1 "$RC"
assert_contains "it says which file and line" "floors.conf:4" "$out"
assert_contains "it names the suite it could not find" "ghost" "$out"
assert_contains "and which of the two faults this is" "does not exist" "$out"

# (b) a floor whose value is not a number.
reset_suites
passing_suite alpha 3
floors <<'FLOORS'
# the fault is on line 2
floor | alpha | lots
FLOORS
selftest
assert_eq "a non-numeric floor fails the run" 1 "$RC"
assert_contains "it says which file and line" "floors.conf:2" "$out"
assert_contains "it names the suite" "alpha" "$out"
assert_contains "and which of the two faults this is" "is not a number" "$out"
assert_not_contains "it is not quietly read as zero and passed" \
  "harness suite(s) passed." "$out"

# ---------------------------------------------------------------------------
describe "AC-6  a suite with no floor line fails the run"

# Twelve suites exist today and none has a floor, so this criterion is what
# makes C-3's table exhaustive rather than a sample. The friction is the point:
# a thirteenth suite must declare what it is worth, because a suite with no
# floor is a suite that can be emptied.
reset_suites
passing_suite alpha  3
passing_suite orphan 5
floors <<'FLOORS'
floor | alpha | 3
FLOORS
selftest
assert_eq "an undeclared suite fails the run" 1 "$RC"
assert_contains "it says a floor is missing" "no floor line" "$out"
miss="$(printf '%s\n' "$out" | grep -F 'no floor line' | head -1)"
assert_contains "and names the suite that has none" "orphan" "$miss"
assert_not_contains "and not the suite that has one" "alpha" "$miss"

# ---------------------------------------------------------------------------
describe "AC-7  the count read is the EXECUTED count, not the call sites"

# The failure this criterion exists to prevent: `grep -c assert_` over the
# source is the obvious reading of "assertion count" and it is the wrong
# quantity. profiles is 1 call site and 44 executed.
reset_suites
passing_suite loopy 5
assert_eq "the fixture suite really does have exactly one assert_ call site" \
  1 "$(grep -cE '^[[:space:]]*assert_' "$FIX/.claude/tests/loopy.test.sh")"
assert_contains "and really does execute five" "loopy: 5 passed, 0 failed" \
  "$( cd "$FIX" && bash .claude/tests/loopy.test.sh 2>&1 )"
floors <<'FLOORS'
floor | loopy | 5
FLOORS
selftest loopy
assert_eq "one call site executing five times meets a floor of five" 0 "$RC"

# The discriminating half. Four executions against a floor of five must fail
# reporting FOUR - an implementation counting call sites would report ONE, and
# would be wrong here in a way the pass above cannot show.
reset_suites
passing_suite loopy 4
floors <<'FLOORS'
floor | loopy | 5
FLOORS
selftest loopy
assert_eq "four executions against a floor of five fails" 1 "$RC"
line="$(shortfall)"
assert_contains "and the observed number is the executed count, not the call site" \
  "did 4 units of work, below the floor of 5" "$line"

# ---------------------------------------------------------------------------
describe "C-4  the summary line is matched anchored, by name, and the last wins"

# Three decoys, each defeating a different sloppy read: an anchored,
# correctly-named line EARLY (first-match), an indented one LATE (unanchored),
# and an anchored one under another name LATE (no name key). The real count is
# 3 against a floor of 5, so any read that takes a decoy passes and is caught.
reset_suites
cat > "$FIX/.claude/tests/decoy.test.sh" <<'DECOY'
#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
printf 'decoy: 99 passed, 0 failed\n'
i=0
while [ $i -lt 3 ]; do
  assert_eq "case $i" x x
  i=$((i+1))
done
summary "decoy"
printf '    decoy: 77 passed, 0 failed\n'
printf 'other: 88 passed, 0 failed\n'
DECOY
floors <<'FLOORS'
floor | decoy | 5
FLOORS
selftest decoy
assert_eq "the decoys do not rescue a suite below its floor" 1 "$RC"
line="$(shortfall)"
assert_contains "the count comes from the anchored, correctly named, last line" \
  "did 3 units of work, below the floor of 5" "$line"

# ---------------------------------------------------------------------------
describe "C-4  a suite that prints no summary line at all is a failure"

# The strongest form of the defect this story closes: a suite replaced by
# `exit 0` prints nothing, and must not be read as meeting its floor. An
# implementation that treats a missing summary as "no floor to check" is
# defeated by a one-line edit.
reset_suites
{
  printf '#!/usr/bin/env bash\n'
  printf 'printf "silent: did some work, honest\\n"\n'
  printf 'exit 0\n'
} > "$FIX/.claude/tests/silent.test.sh"
floors <<'FLOORS'
floor | silent | 7
FLOORS
selftest silent
assert_eq "a suite that prints no summary fails the run" 1 "$RC"
assert_contains "it names the suite" "silent" "$out"
assert_contains "and says no count could be read" "no summary line" "$out"
assert_not_contains "it is not excused as having no floor to check" \
  "harness suite(s) passed." "$out"

# ---------------------------------------------------------------------------
describe "C-4  the suite's own output still reaches the reader"

# The mechanism needs the suite's stdout, and the cheap way to get it swallows
# it. A failing suite whose output is captured and dropped makes every failure
# a second command to reproduce.
reset_suites
cat > "$FIX/.claude/tests/talky.test.sh" <<'TALKY'
#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
describe "a section heading"
assert_eq "a passing case" x x
assert_eq "a failing case" want got
summary "talky"
TALKY
floors <<'FLOORS'
floor | talky | 1
FLOORS
selftest talky
assert_eq "the failing suite fails the run" 1 "$RC"
assert_contains "the section heading survives" "a section heading" "$out"
assert_contains "the failing assertion's name survives" "FAIL a failing case" "$out"
assert_contains "and the detail under it" "expected: want" "$out"

out="$( cd "$FIX" && VERBOSE=1 bash scripts/selftest.sh talky 2>&1 )"
assert_contains "VERBOSE=1 still names every passing assertion" \
  "ok   a passing case" "$out"

# ---------------------------------------------------------------------------
describe "C-7  summary()'s format string is now load bearing for selftest.sh"

# The one genuine coupling this story introduces, pinned at this end so that a
# change to _lib.sh cannot break the floor read in silence.
# The haystack is summary() alone, not the whole file: a failure here should
# read like a bug report about one function, not print 200 lines of helpers.
assert_contains "the format string selftest.sh reads is unchanged" \
  "printf '\n%s: %d passed, %d failed\n'" \
  "$(sed -n '/^summary() {/,/^}/p' "$REPO_ROOT/.claude/tests/_lib.sh")"

# And live, rather than by grep: what summary() actually emits matches C-4's
# anchored regex exactly.
reset_suites
passing_suite shape 2
assert_eq "summary() emits exactly the anchored line C-4 matches" \
  "shape: 2 passed, 0 failed" \
  "$( cd "$FIX" && bash .claude/tests/shape.test.sh 2>&1 | grep -E '^shape: [0-9]+ passed, [0-9]+ failed$' )"

# ---------------------------------------------------------------------------
describe "C-2  the floors file uses project.conf's grammar"

reset_suites
passing_suite sloppy 3
# Written through printf rather than a heredoc on purpose: the floor line has
# TRAILING space, which is half of what "leading/trailing space trimmed" means,
# and an editor or a formatter that strips it from this file would silently
# delete the case. Generated at run time, nothing can strip it.
printf '%s\n' \
  '' \
  '# a comment, ignored - including one that looks exactly like a floor:' \
  '# floor | sloppy | 999' \
  '' \
  '   floor   |   sloppy   |   9   ' | floors
selftest sloppy
assert_eq "a sloppily spaced floor is still read" 1 "$RC"
line="$(shortfall)"
assert_contains "space is trimmed and the commented-out floor ignored" \
  "did 3 units of work, below the floor of 9" "$line"

# ===========================================================================
# HARNESS-020: a project declares its own suites' floors in
# .claude/tests/project-floors.conf, which upstream never ships and the refresh
# keeps. Every needle below is a WHOLE LINE of selftest.sh's output, compared
# with `grep -cxF`, because the fault strings are mechanical (the story's
# Contract pins them byte for byte) and a floating substring is satisfied by
# the wrong file's name in the right sentence.
# ===========================================================================

# project_floors   project-floors.conf body on stdin.
project_floors() { cat > "$FIX/.claude/tests/project-floors.conf"; }

# exact_lines <line>   How many lines of the last run's output are EXACTLY
# <line>. A here-doc rather than a pipe, for check-sigpipe.sh; no `|| echo 0`
# fallback, for check-grep-count.sh - grep -c already prints 0.
exact_lines() {
  grep -cxF -- "$1" <<EXACT_OUT
$out
EXACT_OUT
}

PF=".claude/tests/project-floors.conf"
MISSING_TAIL="no floor line in .claude/tests/floors.conf or .claude/tests/project-floors.conf; every suite must declare one (a project's own suites go in project-floors.conf)"

# ---------------------------------------------------------------------------
describe "HARNESS-020 AC-1  a suite floored only in project-floors.conf passes the full-run audit"

# alpha is upstream's (floors.conf), project-mine is the project's own. The
# full run is the one CI invokes, and the one FWB's refresh broke.
reset_suites
passing_suite alpha 3
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
# a project's own suites
floor | project-mine | 4
FLOORS
selftest
assert_eq "a full run with a project-floored suite exits 0" 0 "$RC"
assert_eq "and says both suites passed" 1 "$(exact_lines "2 harness suite(s) passed.")"
assert_eq "and counts both floors as met, the project's included" 1 \
  "$(exact_lines "assertion floors: all 2 suite(s) met their declared floor (7 assertions executed, 7 declared).")"
# Prefix, not the new whole line: this must fail under the OLD wording too.
assert_eq "and the project suite is not reported as missing a floor" 0 \
  "$(printf '%s\n' "$out" | grep -c '^FAIL project-mine  no floor line')"
assert_not_contains "and no fault of any kind is printed" "FAIL" "$out"

describe "HARNESS-020 AC-1  and that floor is enforced, not merely accepted"

# The same declaration with the suite one assertion short. An implementation
# that satisfies the audit by treating project-floors.conf as "these suites
# need no floor" passes the block above and dies here.
reset_suites
passing_suite alpha 3
passing_suite project-mine 3
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
floor | project-mine | 4
FLOORS
selftest
assert_eq "a project suite below its project floor fails the full run" 1 "$RC"
# Contract amendment (RED): the shortfall names the file the floor came FROM.
# Saying `in .claude/tests/floors.conf` here would send the reader to edit the
# upstream file the refresh wipes - the very defect this story removes.
assert_eq "the shortfall names the suite, both numbers and project-floors.conf" 1 \
  "$(exact_lines "FAIL project-mine  did 3 units of work, below the floor of 4 in $PF")"
assert_eq "while upstream's suite, which met its floor, is not blamed" 0 \
  "$(printf '%s\n' "$out" | grep -c '^FAIL alpha ')"
assert_not_contains "and the run does not also claim everything passed" \
  "harness suite(s) passed." "$out"

describe "HARNESS-020 AC-1  a floors.conf floor's shortfall still names floors.conf"

# The control for the amendment above: the file a floor came from is reported
# per floor, not swapped wholesale for the new name.
reset_suites
passing_suite alpha 2
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
floor | project-mine | 4
FLOORS
selftest
assert_eq "an upstream suite below its floor fails the full run" 1 "$RC"
assert_eq "and its shortfall line names floors.conf, byte for byte as before" 1 \
  "$(exact_lines "FAIL alpha  did 2 units of work, below the floor of 3 in .claude/tests/floors.conf")"

# ---------------------------------------------------------------------------
describe "HARNESS-020 AC-2  a suite floored in neither file names both files"

# No project-floors.conf at all: exactly the tree FWB had after the refresh,
# and the case where the old message pointed only at the upstream file.
reset_suites
passing_suite alpha 3
passing_suite project-orphan 5
floors <<'FLOORS'
floor | alpha | 3
FLOORS
selftest
assert_eq "an unfloored suite fails the full run" 1 "$RC"
assert_eq "the fault names both files and where a project's own floor belongs" 1 \
  "$(exact_lines "FAIL project-orphan  $MISSING_TAIL")"
assert_eq "the old one-file wording is gone" 0 \
  "$(exact_lines "FAIL project-orphan  no floor line in .claude/tests/floors.conf; every suite must declare one")"

# The same with a project-floors.conf present that floors something else: the
# message does not depend on whether the project file exists.
reset_suites
passing_suite alpha 3
passing_suite project-mine 2
passing_suite project-orphan 5
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
floor | project-mine | 2
FLOORS
selftest
assert_eq "with a project file present, an unfloored suite still fails" 1 "$RC"
assert_eq "and the fault names both files, the same words" 1 \
  "$(exact_lines "FAIL project-orphan  $MISSING_TAIL")"
assert_eq "and only the unfloored suite is named" 1 \
  "$(printf '%s\n' "$out" | grep -c '^FAIL ')"

# ---------------------------------------------------------------------------
describe "HARNESS-020 AC-3  a project-floors.conf fault is named, with its file, line and fault"

# Each fault on a line number that a count of PARSED lines would get wrong: a
# comment and a blank line come first.

# (a) malformed line.
reset_suites
passing_suite alpha 3
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
# a comment, and a blank line, before the fault

floor | project-mine | 4
this is not a floor
FLOORS
selftest
assert_eq "a malformed project-floors.conf line fails the full run" 1 "$RC"
assert_eq "named with project-floors.conf, line 4, and the fault" 1 \
  "$(exact_lines "FAIL $PF:4  is not a floor line: 'this is not a floor'")"

# (b) a floor naming a suite that does not exist.
reset_suites
passing_suite alpha 3
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
# the fault is on line 3

floor | project-ghost | 12
floor | project-mine | 4
FLOORS
selftest
assert_eq "a project floor naming a missing suite fails the full run" 1 "$RC"
assert_eq "named with project-floors.conf, line 3, the suite, and the missing file" 1 \
  "$(exact_lines "FAIL $PF:3  floor names 'project-ghost', but .claude/tests/project-ghost.test.sh does not exist")"

# (c) a suite floored in BOTH files. Without this, a project could quietly
# lower an upstream suite's floor from the file the refresh never replaces.
reset_suites
passing_suite alpha 3
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
floor | project-mine | 4
floor | alpha | 1
FLOORS
selftest
assert_eq "a suite floored in both files fails the full run" 1 "$RC"
assert_eq "named against project-floors.conf's line 2, naming floors.conf" 1 \
  "$(exact_lines "FAIL $PF:2  floor for 'alpha' is already declared in .claude/tests/floors.conf; a suite has one floor")"
assert_eq "and the floors.conf line is not the one blamed" 0 \
  "$(printf '%s\n' "$out" | grep -c '^FAIL \.claude/tests/floors\.conf')"

# (d) the remaining two faults of the shared grammar, against the project file.
reset_suites
passing_suite alpha 3
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
# two faults
flor | project-mine | 4
floor | project-mine | lots
FLOORS
selftest
assert_eq "a non-numeric or unknown-kind project floor fails the full run" 1 "$RC"
assert_eq "an unknown kind is named with project-floors.conf and its line" 1 \
  "$(exact_lines "FAIL $PF:2  unknown kind 'flor'; the only kind is 'floor'")"
assert_eq "a non-number is named with project-floors.conf and its line" 1 \
  "$(exact_lines "FAIL $PF:3  floor for 'project-mine' is not a number: 'lots'")"

describe "HARNESS-020 AC-3  a fault that names no suite is reported, not dropped"

# Found in RED, and the reason (a) above cannot pass by reuse alone. A fault
# that carries no suite name - `is not a floor line`, `does not exist` - is
# queued as "<TAB><message>", and the report loop reads it back with
# IFS=<TAB>. TAB is an IFS WHITESPACE character, so read strips the leading
# one, the message lands in the name field, the message field is empty, and
# `[ -n "$fmsg" ] || continue` drops it. Measured on the shipped selftest.sh:
# a floors.conf holding `this is not a floor` passes the full run, exit 0. So
# the malformed-line fault has never been printed, for either file, and the
# missing-floors.conf fault is printed only by accident - every suite then
# also lacks a floor. These two pin the shared report path for floors.conf;
# (a) pins it for project-floors.conf.
reset_suites
passing_suite alpha 3
floors <<'FLOORS'
floor | alpha | 3
this is not a floor
FLOORS
selftest
assert_eq "a malformed floors.conf line fails the full run" 1 "$RC"
assert_eq "named with floors.conf, its line, and the fault" 1 \
  "$(exact_lines "FAIL .claude/tests/floors.conf:2  is not a floor line: 'this is not a floor'")"

reset_suites
passing_suite alpha 3
selftest
assert_eq "a missing floors.conf fails the full run" 1 "$RC"
assert_eq "and says so in its own words, not only through each suite's missing floor" 1 \
  "$(exact_lines "FAIL .claude/tests/floors.conf  does not exist; every suite must declare its assertion floor there")"

describe "HARNESS-020 AC-3  control: no project-floors.conf is not a fault"

# An upstream tree - this repository - ships no project-floors.conf, and must
# pass exactly as before. The needle is the file's NAME anywhere in the output:
# every fault above prints it, so a mechanism that makes absence a fault (or so
# much as mentions the file when it is absent) is caught here.
reset_suites
passing_suite alpha 3
passing_suite beta  7
floors <<'FLOORS'
floor | alpha | 3
floor | beta  | 7
FLOORS
selftest
assert_eq "with no project-floors.conf the full run exits 0" 0 "$RC"
assert_eq "and says both suites passed" 1 "$(exact_lines "2 harness suite(s) passed.")"
assert_not_contains "and project-floors.conf is not mentioned at all" "project-floors.conf" "$out"
assert_eq "and no line is a fault" 0 "$(printf '%s\n' "$out" | grep -c '^FAIL')"

# ---------------------------------------------------------------------------
describe "HARNESS-020 AC-4  a single-suite run enforces a project-floors.conf floor"

reset_suites
passing_suite alpha 3
passing_suite project-mine 3
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
floor | project-mine | 4
FLOORS
selftest project-mine
assert_eq "a project suite below its project floor fails its single-suite run" 1 "$RC"
assert_eq "naming the suite, both numbers and project-floors.conf" 1 \
  "$(exact_lines "FAIL project-mine  did 3 units of work, below the floor of 4 in $PF")"
assert_not_contains "and it is not waved through as having no floor" \
  "WARNING: no floor line for project-mine" "$out"

# The passing half: at its floor, the single-suite run is clean and counts
# the floor as met - not "passed, with a warning that no floor exists".
reset_suites
passing_suite alpha 3
passing_suite project-mine 4
floors <<'FLOORS'
floor | alpha | 3
FLOORS
project_floors <<'FLOORS'
floor | project-mine | 4
FLOORS
selftest project-mine
assert_eq "at its project floor the single-suite run exits 0" 0 "$RC"
assert_eq "and the floor is counted as met" 1 \
  "$(exact_lines "assertion floors: all 1 suite(s) met their declared floor (4 assertions executed, 4 declared).")"
assert_not_contains "with no missing-floor warning" "WARNING: no floor line" "$out"

# ===========================================================================
# HARNESS-036: opt-in concurrent suites, SELFTEST_JOBS. Every case below runs
# the fixture's copy of selftest.sh with SELFTEST_JOBS stated explicitly - a
# value, empty, or removed with `env -u` - and with VERBOSE empty, so nothing
# here depends on the caller's environment. The cases above are left alone
# and inherit the caller's value; under SELFTEST_JOBS=4 they exercise the
# concurrent path for free.
#
# THE SYNTHETIC SUITES are generated by held(): each sources _held.sh (below,
# written into the fixture), which records into the marker directory mk/ what
# the suite saw, and can HOLD - block on a file - so that ordering is a state
# the test controls rather than a race it hopes to win. Every hold is bounded:
# 120 s by default, 20 s for AC-3's work-conserving case (its control is meant
# to hit the bound), and a hold that waits on OTHER SUITES also gives up after
# 30 s with no other suite alive (LONELY) - a serial runner can never clear it,
# and without that every such hold would cost the suite its full bound. Once
# any hold in a run has timed out, every other hold in that run gives up at
# once: one failure is the evidence, the rest would be waiting time. A hold
# that times out fails the suite with
#     FAIL <name>: its hold cleared before its bound
# which is the line AC-3's control reads.
#
# What a suite records, all under mk/:
#   peers/<name>     the suites alive when it started, ITSELF INCLUDED. Each
#                    suite creates alive/<name> and THEN lists alive/, so of
#                    any set of suites alive together the last to start lists
#                    them all: the largest listing is the true peak.
#   started/<name>   created on start; finished/<name> created as it exits
#   state/<name>     `ls -A .claude/state` as it started
#   buf/<name>       the listing of .claude/state/selftest.*/ as it started
#   finbefore/<name> the suites that had finished when it finished
#   lockend/<name>   .claude/state/run.lock as it finished
#   timeout/<name>   created if its hold hit a bound
#
# Every executed assertion counts: a held() suite executes N+1 (its N cases
# and the hold assertion), so a floor of N+1 is met and N+2 is not.
# ===========================================================================

MK="$FIX/mk"
HW="$FIX/w"
mkdir -p "$HW"

cat > "$FIX/.claude/tests/_held.sh" <<'HELD'
# Sourced by HARNESS-036's synthetic suites, after _lib.sh. Inputs, set by the
# suite before sourcing: S (name), N (cases), and optionally WAIT_REL (hold
# until mk/release/<S> or mk/release/all), WAIT_FIN / WAIT_START (hold until
# those suites have finished / started), WAIT_COUNT (hold until that many
# suites have started), BOUND, LONELY, SETTLE, EXIT_RC, NOSUM, ERRLINE, TRAIL,
# FINISH_DELAY. mk/release/<S> or mk/release/all always clears a hold.
: "${N:=1}" "${BOUND:=120}" "${LONELY:=}" "${WAIT_REL:=}" "${WAIT_FIN:=}"
: "${WAIT_START:=}" "${WAIT_COUNT:=}" "${SETTLE:=}" "${EXIT_RC:=}" "${NOSUM:=}"
: "${ERRLINE:=}" "${TRAIL:=}" "${FINISH_DELAY:=}"
M="$REPO_ROOT/mk"
mkdir -p "$M/alive" "$M/started" "$M/finished" "$M/peers" "$M/state" "$M/buf" \
         "$M/lockend" "$M/finbefore" "$M/release" "$M/timeout"
: > "$M/alive/$S"
ls "$M/alive" > "$M/peers/$S"
ls -A "$REPO_ROOT/.claude/state" > "$M/state/$S" 2>/dev/null
ls -A "$REPO_ROOT"/.claude/state/selftest.*/ > "$M/buf/$S" 2>/dev/null
: > "$M/started/$S"

h_cond() {
  local x c
  if [ -e "$M/release/$S" ] || [ -e "$M/release/all" ]; then return 0; fi
  [ -n "$WAIT_REL" ] && return 1
  for x in $WAIT_FIN; do [ -e "$M/finished/$x" ] || return 1; done
  for x in $WAIT_START; do [ -e "$M/started/$x" ] || return 1; done
  if [ -n "$WAIT_COUNT" ]; then
    c=0
    for x in "$M"/started/*; do [ -e "$x" ] && c=$((c+1)); done
    [ "$c" -ge "$WAIT_COUNT" ] || return 1
  fi
  return 0
}
h_alone() {
  local x
  for x in "$M"/alive/*; do
    [ -e "$x" ] && [ "$x" != "$M/alive/$S" ] && return 1
  done
  return 0
}
held=cleared
if [ -n "$WAIT_REL$WAIT_FIN$WAIT_START$WAIT_COUNT" ]; then
  i=0; alone=0
  while ! h_cond; do
    if [ "$i" -ge $((BOUND*5)) ]; then held="timed out"; break; fi
    if [ -n "$LONELY" ]; then
      if h_alone; then alone=$((alone+1)); else alone=0; fi
      if [ "$alone" -ge $((LONELY*5)) ]; then held="timed out"; break; fi
    fi
    for x in "$M"/timeout/*; do [ -e "$x" ] && held="timed out"; done
    [ "$held" = cleared ] || break
    sleep 0.2; i=$((i+1))
  done
  if [ -n "$SETTLE" ] && [ "$held" = cleared ]; then sleep "$SETTLE"; fi
fi
[ "$held" = cleared ] || : > "$M/timeout/$S"

describe "$S"
printf '%s: a line of its own output\n' "$S"
[ -n "$ERRLINE" ] && printf '%s: a line on stderr\n' "$S" >&2
assert_eq "$S: its hold cleared before its bound" cleared "$held"
i=0
while [ "$i" -lt "$N" ]; do assert_eq "$S case $i" x x; i=$((i+1)); done
rc=0
if [ -z "$NOSUM" ]; then summary "$S"; rc=$?; fi
[ -n "$TRAIL" ] && printf '\n\n\n'
[ -n "$FINISH_DELAY" ] && sleep "$FINISH_DELAY"
cp "$REPO_ROOT/.claude/state/run.lock" "$M/lockend/$S" 2>/dev/null
ls "$M/finished" > "$M/finbefore/$S"
rm -f "$M/alive/$S"
: > "$M/finished/$S"
exit "${EXIT_RC:-$rc}"
HELD

# held <name> [VAR=value ...]   A synthetic suite. PAD=<n> adds n comment
# lines, which changes nothing but the file's size: C-2 lets GREEN start the
# largest file first, and the cases whose meaning depends on WHICH suites
# start first are padded so that size order and glob order agree.
# HARNESS-125 C-1 makes that the concurrent path's order. A padded fixture
# steps PAD by 2 per glob position (100 bytes, more than any two of its
# unpadded files differ by), and states the result with h_rank as a
# precondition, so an argument edit that breaks the order fails by name.
held() {
  local n="$1" kv p
  shift
  {
    printf '#!/usr/bin/env bash\n'
    printf '. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"\n'
    printf 'S=%s\n' "$n"
    for kv in "$@"; do
      case "$kv" in
        PAD=*) p=0; while [ "$p" -lt "${kv#PAD=}" ]; do
                 printf '# padding, so that this file sorts larger by size\n'; p=$((p+1)); done ;;
        *) printf '%s\n' "$kv" ;;
      esac
    done
    printf '. "$(dirname "${BASH_SOURCE[0]}")/_held.sh"\n'
  } > "$FIX/.claude/tests/$n.test.sh"
}

# mk_reset   No markers. Holds are released only by files the case creates.
mk_reset() { rm -rf "$MK"; mkdir -p "$MK/release"; }

# release <name>...   Pre-releases a hold, so a serial run never blocks on it.
release() { local s; for s in "$@"; do : > "$MK/release/$s"; done; }

# jrun <jobs> [args]   The fixture's selftest.sh in the foreground, with
# SELFTEST_JOBS=<jobs>, or removed when <jobs> is `-`. stdout to $HW/out,
# stderr to $HW/err, status in JRC. Kept as files so that byte identity is
# checked with cmp, trailing newlines included.
JRC=""
jrun() {
  local j="$1"
  shift
  if [ "$j" = - ]; then
    ( cd "$FIX" && env -u SELFTEST_JOBS VERBOSE= bash scripts/selftest.sh "$@" ) > "$HW/out" 2> "$HW/err"
  else
    ( cd "$FIX" && SELFTEST_JOBS="$j" VERBOSE= bash scripts/selftest.sh "$@" ) > "$HW/out" 2> "$HW/err"
  fi
  JRC=$?
}

# keep <tag>   Saves the last run's out/err as out.<tag>/err.<tag>.
keep() { cp "$HW/out" "$HW/out.$1"; cp "$HW/err" "$HW/err.$1"; }

# jstart <jobs> [args]   The SCRIPT ITSELF backgrounded from inside the
# fixture - `cd`, then `bash scripts/selftest.sh &` - so that $! is the pid in
# the buffer directory's name and in the lock (as run-lock.test.sh does).
HP=""
jstart() {
  local j="$1" here="$PWD"
  shift
  cd "$FIX" || return 1
  SELFTEST_JOBS="$j" VERBOSE= bash scripts/selftest.sh "$@" > "$HW/out" 2> "$HW/err" &
  HP=$!
  cd "$here" || return 1
  BG="$BG $HP"
}

# h_wait <file>...   Polls up to 60 s for every file to exist. 0 once they do.
h_wait() {
  local i=0 f ok
  while [ "$i" -lt 300 ]; do
    ok=1
    for f in "$@"; do [ -e "$f" ] || ok=0; done
    [ "$ok" = 1 ] && return 0
    sleep 0.2; i=$((i+1))
  done
  return 1
}

# yn <test...>   `yes` or `no`, so a failure message says which.
yn() { if "$@"; then printf yes; else printf no; fi; }
present() { if [ -e "$1" ]; then printf present; else printf absent; fi; }

# h_lines <file>   Its line count, 0 when absent. Pure bash.
h_lines() {
  local n=0 l
  [ -f "$1" ] || { printf 0; return; }
  while IFS= read -r l || [ -n "$l" ]; do n=$((n+1)); done < "$1"
  printf '%s' "$n"
}

# h_count <dir>   How many entries mk/<dir> holds.
h_count() {
  local n=0 f
  for f in "$MK/$1"/*; do [ -e "$f" ] && n=$((n+1)); done
  printf '%s' "$n"
}

# h_peak   The most suites alive at once, from the peers listings.
h_peak() {
  local m=0 f n
  for f in "$MK"/peers/*; do
    [ -e "$f" ] || continue
    n="$(h_lines "$f")"
    [ "$n" -gt "$m" ] && m="$n"
  done
  printf '%s' "$m"
}

# h_saw_re <ERE>   How many suites' .claude/state listings hold a matching line.
h_saw_re() {
  local n=0 f
  for f in "$MK"/state/*; do
    [ -e "$f" ] || continue
    grep -qE -- "$1" "$f" && n=$((n+1))
  done
  printf '%s' "$n"
}

# h_saw_line <dir> <line|@NAME@>   How many of mk/<dir>/* hold the exact line,
# `@NAME@` replaced by each file's own suite name.
h_saw_line() {
  local n=0 f want
  for f in "$MK/$1"/*; do
    [ -e "$f" ] || continue
    want="${2//@NAME@/${f##*/}}"
    grep -qxF -- "$want" "$f" && n=$((n+1))
  done
  printf '%s' "$n"
}

# h_left   What the run left in the fixture's .claude/state: selftest.*
# entries, run.lock and run.lock.*, space-joined. Empty when clean.
h_left() {
  local f l=""
  for f in "$FIX"/.claude/state/selftest.* "$FIX"/.claude/state/run.lock \
           "$FIX"/.claude/state/run.lock.*; do
    [ -e "$f" ] && l="$l ${f##*/}"
  done
  printf '%s' "${l# }"
}

# h_last <name>   The last line of $HW/out.<name>.
h_last() { awk 'END { print }' "$HW/out.$1"; }

# h_exact <line> <file>   How many lines of <file> are exactly <line>.
h_exact() { grep -cxF -- "$1" "$2"; }

# h_same <a> <b>   `identical` or the first lines of the difference.
h_same() {
  if cmp -s "$1" "$2"; then printf identical
  else printf 'differ:\n%s' "$(diff "$1" "$2" 2>&1 | awk 'NR <= 12')"; fi
}

# h_rank <down|up|equal> <name>...   Whether the fixture suites' file sizes,
# taken in the order given, run strictly down, strictly up, or are all equal:
# the word itself when they do, else `not <word>:` and every name=bytes. The
# size is what HARNESS-125 C-1 schedules by - `wc -c` of the suite file - so a
# case whose meaning depends on start order states its own precondition.
h_rank() {
  local want="$1" n sz prev="" ok=1 all=""
  shift
  for n in "$@"; do
    if [ ! -f "$FIX/.claude/tests/$n.test.sh" ]; then
      all="$all $n=missing"; ok=0; prev=""; continue
    fi
    sz=$(( $(wc -c < "$FIX/.claude/tests/$n.test.sh") ))
    all="$all $n=$sz"
    if [ -n "$prev" ]; then
      case "$want" in
        down)  [ "$sz" -lt "$prev" ] || ok=0 ;;
        up)    [ "$sz" -gt "$prev" ] || ok=0 ;;
        equal) [ "$sz" -eq "$prev" ] || ok=0 ;;
      esac
    fi
    prev="$sz"
  done
  if [ "$ok" = 1 ]; then printf '%s' "$want"; else printf 'not %s:%s' "$want" "$all"; fi
}

# ---------------------------------------------------------------------------
describe "HARNESS-036 AC-1  SELFTEST_JOBS unset, empty or 1 runs today's sequential loop, byte for byte"

# Five suites: one that holds until the second has started (pre-released for
# the sequential runs, so it never blocks there), one that writes stderr and
# ends in blank lines, one that exits 3 with its floor met, one below its
# floor, one with no summary line. 3 of 5 fail, for three different reasons.
reset_suites
held a1-holds  N=3 WAIT_START=a2-stderr LONELY=30
held a2-stderr N=2 ERRLINE=1 TRAIL=1
held a3-exits3 N=4 EXIT_RC=3
held a4-short  N=1
held a5-silent NOSUM=1
floors <<'FLOORS'
floor | a1-holds  | 4
floor | a2-stderr | 3
floor | a3-exits3 | 5
floor | a4-short  | 3
floor | a5-silent | 1
FLOORS

# THE GOLDEN: stdout of the release-77 scripts/selftest.sh (c9260a7, the one
# in the tree at RED) on exactly this fixture, captured in RED. Its stderr was
# empty and it exited 1. Only text the synthetic suites print and selftest.sh's
# own lines - no paths, no pids.
cat > "$HW/golden" <<'GOLDEN'

=== a1-holds ===

  a1-holds
a1-holds: a line of its own output

a1-holds: 4 passed, 0 failed

=== a2-stderr ===

  a2-stderr
a2-stderr: a line of its own output
a2-stderr: a line on stderr

a2-stderr: 3 passed, 0 failed

=== a3-exits3 ===

  a3-exits3
a3-exits3: a line of its own output

a3-exits3: 5 passed, 0 failed

=== a4-short ===

  a4-short
a4-short: a line of its own output

a4-short: 2 passed, 0 failed
FAIL a4-short  did 2 units of work, below the floor of 3 in .claude/tests/floors.conf

=== a5-silent ===

  a5-silent
a5-silent: a line of its own output
FAIL a5-silent  printed no summary line, so its floor of 1 could not be checked

assertion floors: 3 of 5 suite(s) met their declared floor.
3 of 5 harness suite(s) FAILED.
GOLDEN

for mode in unset empty 1; do
  mk_reset; release a1-holds
  case "$mode" in
    unset) jrun - ;;
    empty) jrun "" ;;
    1)     jrun 1 ;;
  esac
  keep "ac1-$mode"
  assert_eq "SELFTEST_JOBS $mode: the run exits 1, as release 77 does on this fixture" 1 "$JRC"
  assert_eq "SELFTEST_JOBS $mode: stdout is byte-identical to release 77's" identical \
    "$(h_same "$HW/golden" "$HW/out")"
  assert_eq "SELFTEST_JOBS $mode: stderr is identical to release 77's, which was empty" "" \
    "$(cat "$HW/err")"
  assert_eq "SELFTEST_JOBS $mode: precondition - all five suites ran" 5 "$(h_count finished)"
  assert_eq "SELFTEST_JOBS $mode: no two suites were ever alive at once" 1 "$(h_peak)"
  assert_eq "SELFTEST_JOBS $mode: no suite saw a .claude/state/selftest.* entry while it ran" 0 \
    "$(h_saw_re '^selftest\.')"
  assert_eq "SELFTEST_JOBS $mode: and none is left after it, nor a run.lock" "" "$(h_left)"
done

describe "HARNESS-036 AC-1  control: the same fixture at SELFTEST_JOBS=3 is concurrent"

mk_reset
jrun 3
assert_eq "SELFTEST_JOBS=3: suites were alive together (peak above 1)" yes \
  "$(yn [ "$(h_peak)" -ge 2 ])"
assert_eq "SELFTEST_JOBS=3: a suite saw a .claude/state/selftest.<pid> buffer directory while it ran" yes \
  "$(yn [ "$(h_saw_re '^selftest\.[0-9]+$')" -ge 1 ])"
assert_eq "SELFTEST_JOBS=3: and the same fixture still exits 1" 1 "$JRC"

# ---------------------------------------------------------------------------
describe "HARNESS-036 AC-2  concurrent output is the serial output, failures included"

# b1 is first in glob order and finishes LAST (it holds until every other
# suite has finished). b2 exits 3 with its floor met, and holds until b3 has
# finished, so it is neither first nor last to finish, nor first or last in
# glob order. b3 is below its floor, b4 prints no summary line, b5 writes
# stderr and ends in blank lines.
reset_suites
held b1-last   N=1 "WAIT_FIN='b2-exits3 b3-short b4-silent b5-stderr b6-plain'" LONELY=30 PAD=10
held b2-exits3 N=2 EXIT_RC=3 WAIT_FIN=b3-short LONELY=30 PAD=8
held b3-short  N=1 PAD=6
held b4-silent NOSUM=1 PAD=4
held b5-stderr N=1 ERRLINE=1 TRAIL=1 PAD=2
held b6-plain  N=1
floors <<'FLOORS'
floor | b1-last   | 2
floor | b2-exits3 | 3
floor | b3-short  | 3
floor | b4-silent | 1
floor | b5-stderr | 2
floor | b6-plain  | 2
FLOORS

assert_eq "precondition (HARNESS-125 C-5): b1..b6 are padded so that size order is glob order" down \
  "$(h_rank down b1-last b2-exits3 b3-short b4-silent b5-stderr b6-plain)"

mk_reset; release b1-last b2-exits3
jrun 1; keep ac2f-1; rc1="$JRC"
mk_reset
jrun 3; keep ac2f-3; rc3="$JRC"
assert_eq "SELFTEST_JOBS=1 over the failing fixture exits 1" 1 "$rc1"
assert_eq "SELFTEST_JOBS=3 over the failing fixture exits 1" 1 "$rc3"
assert_eq "SELFTEST_JOBS=1's last line counts the three failures" \
  "3 of 6 harness suite(s) FAILED." "$(h_last ac2f-1)"
assert_eq "SELFTEST_JOBS=3's last line counts the same three failures" \
  "3 of 6 harness suite(s) FAILED." "$(h_last ac2f-3)"
assert_eq "SELFTEST_JOBS=3's stdout is byte-identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/out.ac2f-1" "$HW/out.ac2f-3")"
assert_eq "SELFTEST_JOBS=3's stderr is identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/err.ac2f-1" "$HW/err.ac2f-3")"
assert_eq "precondition: all six suites ran at SELFTEST_JOBS=3" 6 "$(h_count finished)"
assert_eq "control: at SELFTEST_JOBS=3 the first suite in glob order finished last" 5 \
  "$(h_lines "$MK/finbefore/b1-last")"
assert_eq "control: and b2-exits3 was neither the first nor the last to finish" yes \
  "$(yn grep -qxF b3-short "$MK/finbefore/b2-exits3")"

describe "HARNESS-036 AC-2  an all-passing fixture: the same totals, the same verdict"

reset_suites
held c1-last   N=2 "WAIT_FIN='c2-plain c3-stderr c4-plain'" LONELY=30 PAD=6
held c2-plain  N=1 PAD=4
held c3-stderr N=3 ERRLINE=1 TRAIL=1 PAD=2
held c4-plain  N=2
floors <<'FLOORS'
floor | c1-last   | 3
floor | c2-plain  | 2
floor | c3-stderr | 4
floor | c4-plain  | 3
FLOORS
assert_eq "precondition (HARNESS-125 C-5): c1..c4 are padded so that size order is glob order" down \
  "$(h_rank down c1-last c2-plain c3-stderr c4-plain)"
mk_reset; release c1-last
jrun 1; keep ac2p-1; rc1="$JRC"
mk_reset
jrun 3; keep ac2p-3; rc3="$JRC"
FLOORLINE="assertion floors: all 4 suite(s) met their declared floor (12 assertions executed, 12 declared)."
assert_eq "SELFTEST_JOBS=1 over the passing fixture exits 0" 0 "$rc1"
assert_eq "SELFTEST_JOBS=3 over the passing fixture exits 0" 0 "$rc3"
assert_eq "SELFTEST_JOBS=3's stdout is byte-identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/out.ac2p-1" "$HW/out.ac2p-3")"
assert_eq "SELFTEST_JOBS=3's stderr is identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/err.ac2p-1" "$HW/err.ac2p-3")"
assert_eq "SELFTEST_JOBS=1 prints the all-met floors line once" 1 "$(h_exact "$FLOORLINE" "$HW/out.ac2p-1")"
assert_eq "SELFTEST_JOBS=3 prints the all-met floors line once" 1 "$(h_exact "$FLOORLINE" "$HW/out.ac2p-3")"
assert_eq "SELFTEST_JOBS=1 ends with 4 harness suite(s) passed." \
  "4 harness suite(s) passed." "$(h_last ac2p-1)"
assert_eq "SELFTEST_JOBS=3 ends with 4 harness suite(s) passed." \
  "4 harness suite(s) passed." "$(h_last ac2p-3)"
assert_eq "control: at SELFTEST_JOBS=3 the first suite in glob order finished last" 3 \
  "$(h_lines "$MK/finbefore/c1-last")"

describe "HARNESS-036 AC-2  one named suite at SELFTEST_JOBS=3 is the same single-suite run"

# A suite with no floor line, so the single-suite WARNING lines on stderr are
# part of what must be identical.
held c5-nofloor N=1 ERRLINE=1
mk_reset
jrun 1 c5-nofloor; keep ac2s-1; rc1="$JRC"
mk_reset
jrun 3 c5-nofloor; keep ac2s-3; rc3="$JRC"
assert_eq "SELFTEST_JOBS=1 c5-nofloor exits 0" 0 "$rc1"
assert_eq "SELFTEST_JOBS=3 c5-nofloor exits 0" 0 "$rc3"
assert_eq "SELFTEST_JOBS=3 c5-nofloor: stdout byte-identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/out.ac2s-1" "$HW/out.ac2s-3")"
assert_eq "SELFTEST_JOBS=3 c5-nofloor: stderr identical to SELFTEST_JOBS=1's, its WARNING lines included" identical \
  "$(h_same "$HW/err.ac2s-1" "$HW/err.ac2s-3")"
assert_eq "precondition: that stderr does carry the no-floor WARNING" 1 \
  "$(h_exact "WARNING: whether that suite did any work. Declare one before the full run." "$HW/err.ac2s-3")"
assert_eq "SELFTEST_JOBS=3 c5-nofloor runs exactly one suite: one header, its own" "=== c5-nofloor ===" \
  "$(grep -E '^=== .* ===$' "$HW/out.ac2s-3")"
assert_eq "and only that suite started" 1 "$(h_count started)"

describe "HARNESS-036 AC-2  a name that matches nothing at SELFTEST_JOBS=3"

mk_reset
jrun 3 nosuchsuite
assert_eq "SELFTEST_JOBS=3 nosuchsuite exits 1" 1 "$JRC"
assert_eq "with the shipped No suites matched line, alone, on stderr" \
  "No suites matched 'nosuchsuite'. Looked in .claude/tests/*.test.sh" "$(cat "$HW/err")"
assert_eq "and nothing on stdout" "" "$(cat "$HW/out")"
assert_eq "and no suite started" 0 "$(h_count started)"

describe "HARNESS-036 AC-2  a finished suite is printed while a later one is still held"

reset_suites
held d1-quick N=1
held d2-held  N=1 WAIT_REL=1
held d3-held  N=1 WAIT_REL=1
floors <<'FLOORS'
floor | d1-quick | 2
floor | d2-held  | 2
floor | d3-held  | 2
FLOORS
mk_reset
jstart 3
if h_wait "$MK/started/d2-held" "$MK/started/d3-held"; then both=yes; else both=no; fi
assert_eq "precondition: at SELFTEST_JOBS=3, d2-held and d3-held are both running and held" yes "$both"
# The runner may back off between polls; give it up to 30 s to print.
i=0; shown=no
while [ "$i" -lt 150 ]; do
  if [ "$(h_exact '=== d1-quick ===' "$HW/out")" = 1 ] && \
     [ "$(h_exact 'd1-quick: 2 passed, 0 failed' "$HW/out")" = 1 ]; then shown=yes; break; fi
  sleep 0.2; i=$((i+1))
done
heldnow="d2-held=$(present "$MK/finished/d2-held") d3-held=$(present "$MK/finished/d3-held")"
assert_eq "while both later suites are concurrently held, d1-quick's whole block is already on stdout" \
  "both-held=yes printed=yes finished: d2-held=absent d3-held=absent" \
  "both-held=$both printed=$shown finished: $heldnow"
release all
wait "$HP"; rc="$?"
assert_eq "released, the run exits 0" 0 "$rc"

# ---------------------------------------------------------------------------
describe "HARNESS-036 AC-3  at most SELFTEST_JOBS suites alive at once, and exactly that many"

# Each suite holds until K suites have started, then 1 s more, so the first K
# are alive together and an over-eager runner has time to start one more.
peak_case() { # <jobs> <suites> <K>
  local j="$1" n="$2" k="$3" s=1
  reset_suites
  : > "$FIX/.claude/tests/floors.conf"
  while [ "$s" -le "$n" ]; do
    held "e$s" N=1 WAIT_COUNT="$k" SETTLE=1 LONELY=30
    printf 'floor | e%s | 2\n' "$s" >> "$FIX/.claude/tests/floors.conf"
    s=$((s+1))
  done
  mk_reset
  jrun "$j"
  assert_eq "SELFTEST_JOBS=$j over $n held suites exits 0" 0 "$JRC"
  assert_eq "SELFTEST_JOBS=$j over $n: precondition - all $n ran" "$n" "$(h_count finished)"
  assert_eq "SELFTEST_JOBS=$j over $n: the most suites alive at once is exactly $k" "$k" "$(h_peak)"
}
peak_case 2 4 2
peak_case 3 5 3
peak_case 10 4 4

describe "HARNESS-036 AC-3  a free slot is refilled when ANY suite exits, not the oldest"

# w1 holds (20 s) until w4, the last in glob order, has started. With two
# slots that needs w2 and w3 to come and go beside a w1 that is still
# running. Padding makes w1 the largest file and w4 the smallest, so a
# largest-first start order starts the same two first as glob order does.
work_case() {
  reset_suites
  held w1-first N=1 WAIT_START=w4-last BOUND=20 PAD=40
  held w2-mid   N=1 PAD=10
  held w3-mid   N=1 PAD=10
  held w4-last  N=1
  floors <<'FLOORS'
floor | w1-first | 2
floor | w2-mid   | 2
floor | w3-mid   | 2
floor | w4-last  | 2
FLOORS
  mk_reset
}
work_case
jrun 2
assert_eq "SELFTEST_JOBS=2: the run completes and exits 0" 0 "$JRC"
assert_eq "SELFTEST_JOBS=2: w1-first's hold cleared, it did not time out" absent "$(present "$MK/timeout/w1-first")"

work_case
jrun 1
assert_eq "control: SELFTEST_JOBS=1 over the same fixture exits 1" 1 "$JRC"
assert_eq "control: because w1-first reports that its hold timed out" 1 \
  "$(h_exact '    FAIL w1-first: its hold cleared before its bound' "$HW/out")"

# ---------------------------------------------------------------------------
describe "HARNESS-036 AC-4  a bad SELFTEST_JOBS is refused before anything runs"

reset_suites
held h1 N=1
held h2 N=1
floors <<'FLOORS'
floor | h1 | 2
floor | h2 | 2
FLOORS
refusal() {
  printf "selftest: SELFTEST_JOBS must be a whole number of suites to run at once, 1 or more; got '%s'. Nothing was run." "$1"
}
for v in 0 00 -1 abc 1.5 ' 2' 2x; do
  for target in full h1; do
    mk_reset
    if [ "$target" = full ]; then jrun "$v"; else jrun "$v" h1; fi
    assert_eq "SELFTEST_JOBS='$v', $target run: exits 2" 2 "$JRC"
    assert_eq "SELFTEST_JOBS='$v', $target run: stderr is exactly the one refusal line" \
      "$(refusal "$v")" "$(cat "$HW/err")"
    assert_eq "SELFTEST_JOBS='$v', $target run: nothing on stdout" "" "$(cat "$HW/out")"
    assert_eq "SELFTEST_JOBS='$v', $target run: no suite started" 0 "$(h_count started)"
    assert_eq "SELFTEST_JOBS='$v', $target run: no run.lock and no selftest.* left" "" "$(h_left)"
  done
done

describe "HARNESS-036 AC-4  the value is checked before the floors file"

floors <<'FLOORS'
floor | h1 | 2
floor | h2 | 2
this is not a floor
FLOORS
mk_reset
jrun abc
assert_eq "SELFTEST_JOBS=abc over a malformed floors.conf: exits 2, not the floors audit's 1" 2 "$JRC"
assert_eq "and stderr is the refusal line, alone" "$(refusal abc)" "$(cat "$HW/err")"
assert_eq "and no floors fault is printed: stdout is empty" "" "$(cat "$HW/out")"

describe "HARNESS-036 AC-4  control: a value above the number of suites is accepted"

floors <<'FLOORS'
floor | h1 | 2
floor | h2 | 2
FLOORS
mk_reset
jrun 10
assert_eq "SELFTEST_JOBS=10 over two suites exits 0" 0 "$JRC"
assert_eq "and both passed" 1 "$(h_exact '2 harness suite(s) passed.' "$HW/out")"

# ---------------------------------------------------------------------------
describe "HARNESS-036 AC-5  buffers under .claude/state/selftest.<pid>/, the lock held to the end"

# f1 holds until f2 and f3 have finished, so which suite finishes last is a
# state the test controls (found in RED: picking "the suite whose finbefore
# lists the other two" is a race when suites finish together - none may).
reset_suites
held f1 N=1 "WAIT_FIN='f2 f3'" LONELY=30
held f2 N=1
held f3 N=1
floors <<'FLOORS'
floor | f1 | 2
floor | f2 | 2
floor | f3 | 2
FLOORS
mk_reset
jstart 3
wait "$HP"; rc="$?"
assert_eq "SELFTEST_JOBS=3 over three passing suites exits 0" 0 "$rc"
assert_eq "every suite saw .claude/state/selftest.<pid>, <pid> being selftest.sh's own (\$!)" 3 \
  "$(h_saw_line state "selftest.$HP")"
assert_eq "C-2: and its own buffer, <name>.out, already in it" 3 "$(h_saw_line buf '@NAME@.out')"
assert_eq "precondition: f1 finished last, after f2 and f3" 2 "$(h_lines "$MK/finbefore/f1")"
assert_eq "the suite that finished last still saw run.lock recording selftest.sh's pid" "$HP" \
  "$(awk -F'\t' '$1 == "pid" { print $2; exit }' "$MK/lockend/f1" 2>/dev/null)"
assert_eq "after exit 0: no selftest.* and no run.lock or run.lock.* remain" "" "$(h_left)"

held f1 N=1
held f2 N=1 EXIT_RC=1
mk_reset
jstart 3
wait "$HP"; rc="$?"
assert_eq "SELFTEST_JOBS=3 with one suite exiting 1 (floor met) exits 1" 1 "$rc"
assert_eq "after exit 1: no selftest.* and no run.lock or run.lock.* remain" "" "$(h_left)"

describe "HARNESS-036 AC-5  TERM drains the running suites, starts no more, and cleans up"

reset_suites
held t1-held N=1 WAIT_REL=1 FINISH_DELAY=1
held t2-held N=1 WAIT_REL=1 FINISH_DELAY=1
held t3-queued N=1
floors <<'FLOORS'
floor | t1-held   | 2
floor | t2-held   | 2
floor | t3-queued | 2
FLOORS
mk_reset
jstart 2
if h_wait "$MK/started/t1-held" "$MK/started/t2-held"; then both=yes; else both=no; fi
assert_eq "precondition: at SELFTEST_JOBS=2, t1-held and t2-held are both running and held" yes "$both"
kill -TERM "$HP" 2>/dev/null
sleep 1
assert_eq "sent TERM, selftest.sh is still alive one second later, while its suites are held" yes \
  "$(yn kill -0 "$HP" 2>/dev/null)"
assert_eq "and still holds run.lock while it drains" present "$(present "$FIX/.claude/state/run.lock")"
release all
wait "$HP"; rc="$?"
assert_eq "released, the run exits 143" 143 "$rc"
assert_eq "t1-held wrote its finished marker before the run exited" present "$(present "$MK/finished/t1-held")"
assert_eq "t2-held wrote its finished marker before the run exited" present "$(present "$MK/finished/t2-held")"
assert_eq "the queued t3-queued never started" absent "$(present "$MK/started/t3-queued")"
assert_eq "after TERM: no selftest.* and no run.lock or run.lock.* remain" "" "$(h_left)"

# ===========================================================================
# HARNESS-090: a parallel run that ends before its summary keeps what it has.
# The EXIT handler prints every started suite's block it can, names what is
# missing, and keeps the buffer directory when a result could not be printed;
# a start the scheduler sees fail is reported as a block and the run goes on.
# Every needle is a WHOLE LINE or a whole block, because the Contract pins the
# strings byte for byte. Every hold is bounded (BOUND=60, and LONELY where a
# hold waits on another suite), and every case releases all holds before it
# waits for the run.
#
# THE RED SHAPE. The release-110 handler prints nothing, names nothing and
# removes the buffer directory, and SELFTEST_FAIL_START does not exist, so the
# named suite simply runs. The preconditions, status 143, h_left, the started
# set, the "no ... line" absences, the twin and the AC-3 header order and
# control already hold today; the blocks, the trailers, the kept directory and
# the rest of AC-3 do not. Every assertion executes unconditionally, and the
# one loop is a fixed list of three, so the executed count is the same in RED
# and GREEN.
# ===========================================================================

# jrun_env <jobs> <VAR=value>... -- [args]   jrun with extra environment words
# for the fixture's selftest.sh. jrun itself is left alone.
jrun_env() {
  local j="$1" e=()
  shift
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do e[${#e[@]}]="$1"; shift; done
  [ "$#" -gt 0 ] && shift
  ( cd "$FIX" && env SELFTEST_JOBS="$j" VERBOSE= ${e[@]+"${e[@]}"} bash scripts/selftest.sh "$@" ) \
    > "$HW/out" 2> "$HW/err"
  JRC=$?
}

# h_block <name> <file>   The suite's block as selftest.sh printed it: from its
# `=== <name> ===` line up to, not including, the next header, the early-end
# trailer or the summary. The blank line that opens the next block is kept,
# so two blocks followed by the same kind of thing compare byte for byte.
h_block() {
  awk -v h="=== $1 ===" '
    $0 == h { on = 1; print; next }
    on && (/^=== .* ===$/ || /^selftest: / || /^assertion floors: / || / harness suite\(s\) /) { exit }
    on { print }' "$2"
}

# h_heads <file>   The names of its `=== <name> ===` lines, in order, space-joined.
h_heads() {
  awk '/^=== .* ===$/ { n = $0; sub(/^=== /, "", n); sub(/ ===$/, "", n); s = s (s == "" ? "" : " ") n }
       END { print s }' "$1"
}

# h_tail <n> <file>   Its last <n> lines.
h_tail() {
  awk -v k="$1" '{ l[NR] = $0 } END { for (i = NR - k + 1; i <= NR; i++) if (i >= 1) print l[i] }' "$2"
}

# h_names <dir>   The entries of mk/<dir>, space-joined, in glob order.
h_names() {
  local s="" f
  for f in "$MK/$1"/*; do [ -e "$f" ] && s="$s ${f##*/}"; done
  printf '%s' "${s# }"
}

# h_count_re <ERE> <file>   How many lines of <file> match. grep -c prints 0.
h_count_re() { grep -cE -- "$1" "$2"; }

# ---------------------------------------------------------------------------
describe "HARNESS-090 AC-1 AC-2 AC-4  TERM with a finished, unprinted suite: every started block printed, the rest named, buffers removed"

# SELFTEST_JOBS=2. e1-held holds, so nothing can be printed; e2-done finishes
# as soon as e1-held has started and waits, unprinted, behind it; its slot
# goes to e3-held, which holds. e4-queued and e5-queued are never started.
reset_suites
held e1-held   N=1 WAIT_REL=1 BOUND=60 PAD=8
held e2-done   N=1 WAIT_START=e1-held LONELY=30 BOUND=60 PAD=6
held e3-held   N=1 WAIT_REL=1 BOUND=60 PAD=4
held e4-queued N=1 PAD=2
held e5-queued N=1
floors <<'FLOORS'
floor | e1-held   | 2
floor | e2-done   | 2
floor | e3-held   | 2
floor | e4-queued | 2
floor | e5-queued | 2
FLOORS
assert_eq "precondition (HARNESS-125 C-5): e1..e5 are padded so that size order is glob order" down \
  "$(h_rank down e1-held e2-done e3-held e4-queued e5-queued)"
mk_reset
jstart 2
assert_eq "precondition: e2-done has finished and e3-held has started in its slot" yes \
  "$(yn h_wait "$MK/finished/e2-done" "$MK/started/e3-held")"
assert_eq "precondition: e1-held is still holding, so nothing can be printed yet" absent \
  "$(present "$MK/finished/e1-held")"
assert_eq "precondition: e2-done's block is not in the output before the TERM" 0 \
  "$(h_exact '=== e2-done ===' "$HW/out")"
kill -TERM "$HP" 2>/dev/null
sleep 2
release all
wait "$HP"; rc="$?"
assert_eq "AC-2: the TERM still ends the run with 143" 143 "$rc"
assert_eq "AC-1: only the three started suites ran (the TERM started no more)" "e1-held e2-done e3-held" \
  "$(h_names started)"
assert_eq "AC-1: every started suite's block is printed, once each, in glob order" "e1-held e2-done e3-held" \
  "$(h_heads "$HW/out")"
for s in e1-held e2-done e3-held; do
  assert_eq "AC-1: $s's block carries its own summary line" 1 "$(h_exact "$s: 2 passed, 0 failed" "$HW/out")"
done
assert_eq "AC-2: the run ends with an empty line, the ended-before line and the never-started line" \
  "
selftest: ended before its summary: 3 of 5 suite(s) reported (status 143).
selftest: never started: e4-queued e5-queued" "$(h_tail 3 "$HW/out")"
assert_eq "AC-2: no unreported line when every started block was printed" 0 \
  "$(h_count_re '^selftest: unreported:' "$HW/out")"
assert_eq "AC-4: no buffers-kept line when every started block was printed" 0 \
  "$(h_count_re '^selftest: buffers kept:' "$HW/out")"
assert_eq "AC-2: nothing says the suites passed" 0 "$(h_count_re 'harness suite\(s\) passed\.' "$HW/out")"
assert_eq "AC-2: no assertion floors line" 0 "$(h_count_re '^assertion floors:' "$HW/out")"
assert_eq "AC-4: every block printed, so the buffer directory and the lock are gone" "" "$(h_left)"
cp "$HW/out" "$HW/out.early"
h_block e2-done "$HW/out.early" > "$HW/blk.early"

# The twin: the same fixture, every hold released, run to its summary.
mk_reset
release all
jrun 2
assert_eq "twin: the same fixture with every hold released reaches its summary and exits 0" 0 "$JRC"
h_block e2-done "$HW/out" > "$HW/blk.full"
assert_eq "twin precondition: its e2-done block holds e2-done's summary line" 1 \
  "$(h_exact 'e2-done: 2 passed, 0 failed' "$HW/blk.full")"
assert_eq "AC-1: the block the early end printed for e2-done is byte for byte the summary run's" identical \
  "$(h_same "$HW/blk.full" "$HW/blk.early")"

# ---------------------------------------------------------------------------
describe "HARNESS-090 AC-4 AC-2  a started suite whose buffer is not a readable file: named unreported, buffers kept"

# SELFTEST_JOBS=2. k1-held, before it sources _held.sh, makes k3-later's
# buffer path a DIRECTORY, then holds. k2-done waits for k1-held's started
# marker (written after the mkdir), so k3-later cannot start before the
# directory exists. When k3-later starts, its `> $BUF/k3-later.out` fails in
# the child (Is a directory): its script never runs, the child exits non-zero,
# and its buffer is a directory. Its slot goes to k4-held, which holds.
reset_suites
held k1-held   N=1 WAIT_REL=1 BOUND=60 \
  'for d in "$REPO_ROOT"/.claude/state/selftest.*/; do mkdir "${d}k3-later.out"; done' PAD=8
held k2-done   N=1 WAIT_START=k1-held LONELY=30 BOUND=60 PAD=6
held k3-later  N=1 PAD=4
held k4-held   N=1 WAIT_REL=1 BOUND=60 PAD=2
held k5-queued N=1
floors <<'FLOORS'
floor | k1-held   | 2
floor | k2-done   | 2
floor | k3-later  | 2
floor | k4-held   | 2
floor | k5-queued | 2
FLOORS
assert_eq "precondition (HARNESS-125 C-5): k1..k5 are padded so that size order is glob order" down \
  "$(h_rank down k1-held k2-done k3-later k4-held k5-queued)"
mk_reset
jstart 2
KBUF="$FIX/.claude/state/selftest.$HP"
assert_eq "precondition: k2-done has finished and k4-held has started, after k3-later's turn" yes \
  "$(yn h_wait "$MK/finished/k2-done" "$MK/started/k4-held")"
assert_eq "precondition: k3-later's buffer is a directory" yes "$(yn test -d "$KBUF/k3-later.out")"
assert_eq "precondition: k3-later's script never ran" absent "$(present "$MK/started/k3-later")"
kill -TERM "$HP" 2>/dev/null
sleep 2
release all
wait "$HP"; rc="$?"
assert_eq "AC-2: the TERM still ends the run with 143" 143 "$rc"
assert_eq "AC-1: the other started suites' blocks are printed, in glob order, and k3-later has none" \
  "k1-held k2-done k4-held" "$(h_heads "$HW/out")"
assert_eq "AC-2 AC-4: the run ends with the ended-before, never-started, unreported and buffers-kept lines" \
  "
selftest: ended before its summary: 3 of 5 suite(s) reported (status 143).
selftest: never started: k5-queued
selftest: unreported: k3-later
selftest: buffers kept: .claude/state/selftest.$HP/" "$(h_tail 5 "$HW/out")"
assert_eq "AC-4: the buffer directory is still there after the run exits" present "$(present "$KBUF")"
rm -rf "$KBUF"
assert_eq "AC-4: with the kept buffers removed by the test, nothing else is left (the lock was released)" \
  "" "$(h_left)"

# ---------------------------------------------------------------------------
describe "HARNESS-090 AC-3  SELFTEST_FAIL_START: the named suite is reported not started, and the run goes on"

# Four passing suites at SELFTEST_JOBS=2, the hook naming the second in glob
# order. No holds: nothing here waits on anything.
reset_suites
held g1-first   N=1 PAD=6
held g2-nostart N=1 PAD=4
held g3-after   N=1 PAD=2
held g4-after   N=1
floors <<'FLOORS'
floor | g1-first   | 2
floor | g2-nostart | 2
floor | g3-after   | 2
floor | g4-after   | 2
FLOORS
assert_eq "precondition (HARNESS-125 C-5): g1..g4 are padded so that size order is glob order" down \
  "$(h_rank down g1-first g2-nostart g3-after g4-after)"
mk_reset
jrun_env 2 SELFTEST_FAIL_START=g2-nostart --
assert_eq "AC-3: a suite whose start failed makes the run exit 1" 1 "$JRC"
assert_eq "AC-3: all four blocks are printed, in glob order" "g1-first g2-nostart g3-after g4-after" \
  "$(h_heads "$HW/out")"
printf '=== g2-nostart ===\nFAIL g2-nostart  not started: fork: simulated by SELFTEST_FAIL_START\n\n' \
  > "$HW/blk.want"
h_block g2-nostart "$HW/out" > "$HW/blk.got"
assert_eq "AC-3: g2-nostart's block is its header and the one not-started line" identical \
  "$(h_same "$HW/blk.want" "$HW/blk.got")"
assert_eq "AC-3: g2-nostart's start was not attempted" absent "$(present "$MK/started/g2-nostart")"
assert_eq "AC-3: every other suite, the two after it included, started and finished" \
  "g1-first g3-after g4-after" "$(h_names finished)"
assert_eq "AC-3: the floors line counts the three that ran, and not the one that did not start" 1 \
  "$(h_exact 'assertion floors: all 3 suite(s) met their declared floor (6 assertions executed, 6 declared).' "$HW/out")"
assert_eq "AC-3: it counts as one failure among four suites" 1 \
  "$(h_exact '1 of 4 harness suite(s) FAILED.' "$HW/out")"
assert_eq "AC-3: and the run does not say the suites passed" 0 \
  "$(h_count_re 'harness suite\(s\) passed\.' "$HW/out")"

mk_reset
jrun_env 2 SELFTEST_FAIL_START= --
assert_eq "control: with SELFTEST_FAIL_START empty, the same fixture exits 0" 0 "$JRC"
assert_eq "control: and all four passed" 1 "$(h_exact '4 harness suite(s) passed.' "$HW/out")"
assert_eq "control: and g2-nostart started" present "$(present "$MK/started/g2-nostart")"

# ---------------------------------------------------------------------------
# R-1 (from GATES, diff review, 2026-11-06). Two cases the first review found
# missing: a second signal while the handler drains (finding 2), and the
# handler's failed-start branch (finding 3).

# h_scrub   Removes whatever a run left in the fixture's .claude/state, so a
# handler that died mid-drain (or a mutation that kept the buffers) cannot
# leak a lock or a buffer directory into the next case. Called only AFTER the
# case's own h_left assertion has read the state.
h_scrub() {
  rm -rf "$FIX"/.claude/state/selftest.* "$FIX"/.claude/state/run.lock \
         "$FIX"/.claude/state/run.lock.* 2>/dev/null
  return 0
}

# jstart_env <jobs> <VAR=value>... -- [args]   jstart with extra environment
# words, exported to the backgrounded script only (local -x unwinds when the
# function returns). Same `cd`-then-`bash ... &` shape as jstart, so $! is
# still selftest.sh's own pid. jstart itself is left alone.
jstart_env() {
  local j="$1" here="$PWD" e=()
  shift
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do e[${#e[@]}]="$1"; shift; done
  [ "$#" -gt 0 ] && shift
  [ "${#e[@]}" -gt 0 ] && local -x "${e[@]}"
  cd "$FIX" || return 1
  SELFTEST_JOBS="$j" VERBOSE= bash scripts/selftest.sh "$@" > "$HW/out" 2> "$HW/err" &
  HP=$!
  cd "$here" || return 1
  BG="$BG $HP"
}

describe "HARNESS-090 AC-1 (R-1)  a second TERM while the handler drains does not end it: every started block printed, the lock released"

# SELFTEST_JOBS=2, the first HARNESS-090 case's shape with four suites:
# d1-held holds; d2-done finishes behind it, unprinted; d3-held holds in its
# slot; d4-queued never starts. The first TERM puts the run in its EXIT
# handler, waiting on d1-held; the second arrives during that wait.
reset_suites
held d1-held   N=1 WAIT_REL=1 BOUND=60 PAD=6
held d2-done   N=1 WAIT_START=d1-held LONELY=30 BOUND=60 PAD=4
held d3-held   N=1 WAIT_REL=1 BOUND=60 PAD=2
held d4-queued N=1
floors <<'FLOORS'
floor | d1-held   | 2
floor | d2-done   | 2
floor | d3-held   | 2
floor | d4-queued | 2
FLOORS
assert_eq "precondition (HARNESS-125 C-5): d1..d4 are padded so that size order is glob order" down \
  "$(h_rank down d1-held d2-done d3-held d4-queued)"
mk_reset
jstart 2
assert_eq "precondition: d2-done has finished and d3-held has started in its slot" yes \
  "$(yn h_wait "$MK/finished/d2-done" "$MK/started/d3-held")"
assert_eq "precondition: d1-held is still holding, so nothing can be printed yet" absent \
  "$(present "$MK/finished/d1-held")"
assert_eq "precondition: d2-done's block is not in the output before the TERM" 0 \
  "$(h_exact '=== d2-done ===' "$HW/out")"
kill -TERM "$HP" 2>/dev/null
sleep 2
kill -TERM "$HP" 2>/dev/null
sleep 1
release all
wait "$HP"; rc="$?"
# Whatever the handler did, let the held suites finish before the next case
# resets the markers they write (bounded by h_wait's 60 s; not an assertion).
h_wait "$MK/finished/d1-held" "$MK/finished/d3-held" || :
assert_eq "AC-2: two TERMs still end the run with 143" 143 "$rc"
assert_eq "AC-1: only the three started suites ran (neither TERM started more)" "d1-held d2-done d3-held" \
  "$(h_names started)"
assert_eq "AC-1: after a second TERM, every started suite's block is printed, once each, in glob order" \
  "d1-held d2-done d3-held" "$(h_heads "$HW/out")"
for s in d1-held d2-done d3-held; do
  assert_eq "AC-1: after a second TERM, $s's block carries its own summary line" 1 \
    "$(h_exact "$s: 2 passed, 0 failed" "$HW/out")"
done
assert_eq "AC-2: after a second TERM, the run ends with an empty line, the ended-before line and the never-started line" \
  "
selftest: ended before its summary: 3 of 4 suite(s) reported (status 143).
selftest: never started: d4-queued" "$(h_tail 3 "$HW/out")"
assert_eq "AC-4: after a second TERM, the buffer directory and the lock are gone" "" "$(h_left)"
h_scrub

# ---------------------------------------------------------------------------
describe "HARNESS-090 AC-3 (R-1)  a TERM after a failed start: the handler prints the not-started block in its place"

# SELFTEST_JOBS=2. h1-held starts and holds; h2-nostart is named in
# SELFTEST_FAIL_START, so its start fails and the scheduler refills the slot
# in the same pass with h3-held, which holds. h4-queued never starts. The
# main loop cannot print h2-nostart's block while h1-held, before it, is
# unprinted, so the TERM leaves that block to the handler's STARTERR branch.
reset_suites
held h1-held    N=1 WAIT_REL=1 BOUND=60 PAD=6
held h2-nostart N=1 PAD=4
held h3-held    N=1 WAIT_REL=1 BOUND=60 PAD=2
held h4-queued  N=1
floors <<'FLOORS'
floor | h1-held    | 2
floor | h2-nostart | 2
floor | h3-held    | 2
floor | h4-queued  | 2
FLOORS
assert_eq "precondition (HARNESS-125 C-5): h1..h4 are padded so that size order is glob order" down \
  "$(h_rank down h1-held h2-nostart h3-held h4-queued)"
mk_reset
jstart_env 2 SELFTEST_FAIL_START=h2-nostart --
assert_eq "precondition: h1-held and h3-held have both started, h3-held in the slot h2-nostart failed to take" yes \
  "$(yn h_wait "$MK/started/h1-held" "$MK/started/h3-held")"
assert_eq "precondition: h2-nostart's start was not attempted" absent "$(present "$MK/started/h2-nostart")"
assert_eq "precondition: h1-held is still holding, so nothing can be printed yet" 0 \
  "$(h_exact '=== h1-held ===' "$HW/out")"
kill -TERM "$HP" 2>/dev/null
sleep 2
release all
wait "$HP"; rc="$?"
h_wait "$MK/finished/h1-held" "$MK/finished/h3-held" || :
assert_eq "AC-2: the TERM ends the run with 143" 143 "$rc"
assert_eq "AC-1 AC-3: the handler prints all three started blocks, the failed start's in its glob place" \
  "h1-held h2-nostart h3-held" "$(h_heads "$HW/out")"
printf '=== h2-nostart ===\nFAIL h2-nostart  not started: fork: simulated by SELFTEST_FAIL_START\n\n' \
  > "$HW/blk.want"
h_block h2-nostart "$HW/out" > "$HW/blk.got"
assert_eq "AC-3: the handler's h2-nostart block is its header and the one not-started line" identical \
  "$(h_same "$HW/blk.want" "$HW/blk.got")"
assert_eq "AC-2: the failed start's block counts as reported; h4-queued is named never started" \
  "
selftest: ended before its summary: 3 of 4 suite(s) reported (status 143).
selftest: never started: h4-queued" "$(h_tail 3 "$HW/out")"
assert_eq "AC-2: a failed start is not named unreported" 0 \
  "$(h_count_re '^selftest: unreported:' "$HW/out")"
assert_eq "AC-4: every block printed, so the buffer directory and the lock are gone" "" "$(h_left)"
h_scrub

# ===========================================================================
# HARNESS-125: the concurrent path starts the largest suite FILE first (C-1),
# equal sizes in glob order, and still prints in glob order (C-2); the EXIT
# handler names as never started exactly the suites start_suite was never
# entered for (C-3). The one-at-a-time path is unchanged.
#
# START ORDER is observed as C-6 gives it, with no hook in selftest.sh. Every
# suite below carries SEEN_REC ahead of _held.sh, so its FIRST act lists
# mk/started/ into mk/seen/<name> - before its own start marker exists. Two
# suites started in the same scheduler pass race to write those markers, so
# of the first two started only the PAIR is pinned: neither saw a third suite
# started. Every later start is decided by a hold, not a race: with two slots
# a third suite starts only when a slot frees, and one of the first two holds
# (WAIT_START) until the suite meant to start third has started. The holds
# are bounded (BOUND=60, LONELY=30), and none of them can deadlock under glob
# order or under size order, so a wrong order fails an assertion rather than
# timing out.
#
# THE RED SHAPE. Today's scheduler starts in glob order. So the reversed
# fixture's AC-1 assertions, AC-3's start-order precondition and AC-4's
# precondition, started set, block order and trailer fail; AC-1's control,
# AC-2 (ties in glob order), AC-3's byte comparison and AC-5 hold today.
# Every assertion executes unconditionally, and the two loops have fixed
# lists, so the executed count is the same in RED and GREEN.
# ===========================================================================

SEEN_REC='mkdir -p "$REPO_ROOT/mk/started" "$REPO_ROOT/mk/seen"; ls "$REPO_ROOT/mk/started" > "$REPO_ROOT/mk/seen/$S"'

# h_besides <name> [allowed...]   The suites <name> saw started as its first
# act, less the allowed names, space-joined in name order; `<no record>` when
# it never ran. h_seen <name> is the whole set.
h_besides() {
  local n="$1" s="" l a skip
  shift
  [ -f "$MK/seen/$n" ] || { printf '<no record>'; return; }
  while IFS= read -r l; do
    skip=0
    for a in "$@"; do [ "$l" = "$a" ] && skip=1; done
    [ "$skip" = 1 ] || s="$s $l"
  done < "$MK/seen/$n"
  printf '%s' "${s# }"
}
h_seen() { h_besides "$1"; }

# h_order <name>...   The names in the order they started, by how many suites
# each saw started; ties keep the order given. Only meaningful where no two
# start together - the one-at-a-time path.
h_order() {
  local n
  for n in "$@"; do printf '%s %s\n' "$(h_lines "$MK/seen/$n")" "$n"; done \
    | sort -s -n -k1,1 | awk '{ s = s (s == "" ? "" : " ") $2 } END { print s }'
}

# order_fixture <pad1> <pad2> <pad3> <pad4>   s1-least..s4-most, glob order,
# each padded by the PAD given. `0 2 4 6` is THE REVERSED FIXTURE (sizes grow
# in glob order), `6 4 2 0` its control (sizes shrink in glob order). The
# holds are the same in both: s1-least holds until s3-more has started, and
# s4-most until s2-less has. Each executes 2 assertions; floor 2.
order_fixture() {
  reset_suites
  held s1-least N=1 "$SEEN_REC" WAIT_START=s3-more LONELY=30 BOUND=60 PAD="$1"
  held s2-less  N=1 "$SEEN_REC" PAD="$2"
  held s3-more  N=1 "$SEEN_REC" PAD="$3"
  held s4-most  N=1 "$SEEN_REC" WAIT_START=s2-less LONELY=30 BOUND=60 PAD="$4"
  floors <<'FLOORS'
floor | s1-least | 2
floor | s2-less  | 2
floor | s3-more  | 2
floor | s4-most  | 2
FLOORS
}

# ---------------------------------------------------------------------------
describe "HARNESS-125 AC-1  the largest suite files start first: four suites whose sizes run against glob order"

# Expected at SELFTEST_JOBS=2: s4-most and s3-more start; s3-more exits and
# its slot goes to s2-less (s4-most holds until it has); then s1-least, last.
order_fixture 0 2 4 6
assert_eq "precondition: the reversed fixture's sizes grow in glob order" up \
  "$(h_rank up s1-least s2-less s3-more s4-most)"
mk_reset
jrun 2
assert_eq "SELFTEST_JOBS=2 over the reversed fixture exits 0 with no hold timed out" "rc=0 timeouts=0" \
  "rc=$JRC timeouts=$(h_count timeout)"
assert_eq "AC-1: the two largest, s3-more and s4-most, are the first two started: neither saw a smaller suite started" \
  "s3-more saw [] s4-most saw []" \
  "s3-more saw [$(h_besides s3-more s4-most)] s4-most saw [$(h_besides s4-most s3-more)]"
assert_eq "AC-1: s2-less, third in size, is started third: it saw exactly the two largest started" \
  "s3-more s4-most" "$(h_seen s2-less)"
assert_eq "AC-1: s1-least, the smallest, is started last: it saw every other suite started" \
  "s2-less s3-more s4-most" "$(h_seen s1-least)"
assert_eq "AC-1: and the blocks are still printed in glob order" "s1-least s2-less s3-more s4-most" \
  "$(h_heads "$HW/out")"

describe "HARNESS-125 AC-1  control: the same four suites, padded so that size order is glob order, start in glob order"

order_fixture 6 4 2 0
assert_eq "control precondition: the control fixture's sizes shrink in glob order" down \
  "$(h_rank down s1-least s2-less s3-more s4-most)"
mk_reset
jrun 2
assert_eq "control: SELFTEST_JOBS=2 exits 0 with no hold timed out" "rc=0 timeouts=0" \
  "rc=$JRC timeouts=$(h_count timeout)"
assert_eq "control: s1-least and s2-less, the two largest here, are the first two started" \
  "s1-least saw [] s2-less saw []" \
  "s1-least saw [$(h_besides s1-least s2-less)] s2-less saw [$(h_besides s2-less s1-least)]"
assert_eq "control: s3-more is started third: it saw exactly s1-least and s2-less started" \
  "s1-least s2-less" "$(h_seen s3-more)"
assert_eq "control: s4-most, the smallest here, is started last" \
  "s1-least s2-less s3-more" "$(h_seen s4-most)"

# ---------------------------------------------------------------------------
describe "HARNESS-125 AC-2  suites of equal size start in glob order among themselves"

# Four files of identical size: the same-length names and the same lines.
# q1-tie holds until q3-tie has started; the others "wait" on themselves,
# which clears at once and keeps the sizes equal.
reset_suites
held q1-tie N=1 "$SEEN_REC" WAIT_START=q3-tie LONELY=30 BOUND=60
held q2-tie N=1 "$SEEN_REC" WAIT_START=q2-tie LONELY=30 BOUND=60
held q3-tie N=1 "$SEEN_REC" WAIT_START=q3-tie LONELY=30 BOUND=60
held q4-tie N=1 "$SEEN_REC" WAIT_START=q4-tie LONELY=30 BOUND=60
floors <<'FLOORS'
floor | q1-tie | 2
floor | q2-tie | 2
floor | q3-tie | 2
floor | q4-tie | 2
FLOORS
assert_eq "precondition: q1-tie..q4-tie are all the same size" equal \
  "$(h_rank equal q1-tie q2-tie q3-tie q4-tie)"
mk_reset
jrun 2
assert_eq "SELFTEST_JOBS=2 over four equal sizes exits 0 with no hold timed out" "rc=0 timeouts=0" \
  "rc=$JRC timeouts=$(h_count timeout)"
assert_eq "AC-2: q1-tie and q2-tie, first in glob order, are the first two started" \
  "q1-tie saw [] q2-tie saw []" \
  "q1-tie saw [$(h_besides q1-tie q2-tie)] q2-tie saw [$(h_besides q2-tie q1-tie)]"
assert_eq "AC-2: q3-tie is started third" "q1-tie q2-tie" "$(h_seen q3-tie)"
assert_eq "AC-2: q4-tie, last in glob order, is started last" "q1-tie q2-tie q3-tie" "$(h_seen q4-tie)"

# ---------------------------------------------------------------------------
describe "HARNESS-125 AC-3  print order is glob order whatever the start order: SELFTEST_JOBS=2 prints SELFTEST_JOBS=1's bytes"

# The reversed fixture plus s5-exits3 (exits 3, floor met), the largest file
# of all, and s6-short (below its floor). At SELFTEST_JOBS=2, s5-exits3 is
# started first and printed fifth.
order_fixture 0 2 4 6
held s5-exits3 N=2 "$SEEN_REC" EXIT_RC=3 PAD=10
held s6-short  N=1 "$SEEN_REC"
floors <<'FLOORS'
floor | s1-least  | 2
floor | s2-less   | 2
floor | s3-more   | 2
floor | s4-most   | 2
floor | s5-exits3 | 3
floor | s6-short  | 3
FLOORS
assert_eq "precondition: s1-least..s4-most grow in size in glob order, and s5-exits3 is larger still" up \
  "$(h_rank up s1-least s2-less s3-more s4-most s5-exits3)"
mk_reset; release s1-least s4-most
jrun 1; keep ac3-1; rc1="$JRC"
mk_reset
jrun 2; keep ac3-2; rc2="$JRC"
assert_eq "precondition: at SELFTEST_JOBS=2, s5-exits3, fifth in glob order and largest, is among the first two started" \
  "" "$(h_besides s5-exits3 s4-most)"
assert_eq "AC-3: both runs exit 1, the same status" "jobs1=1 jobs2=1" "jobs1=$rc1 jobs2=$rc2"
assert_eq "AC-3: SELFTEST_JOBS=2's stdout is byte-identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/out.ac3-1" "$HW/out.ac3-2")"
assert_eq "AC-3: SELFTEST_JOBS=2's stderr is byte-identical to SELFTEST_JOBS=1's" identical \
  "$(h_same "$HW/err.ac3-1" "$HW/err.ac3-2")"
assert_eq "AC-3: SELFTEST_JOBS=2 prints the six blocks in glob order" \
  "s1-least s2-less s3-more s4-most s5-exits3 s6-short" "$(h_heads "$HW/out.ac3-2")"
assert_eq "AC-3: and counts the exit-3 suite and the under-floor suite as its two failures" \
  "2 of 6 harness suite(s) FAILED." "$(h_last ac3-2)"

# ---------------------------------------------------------------------------
describe "HARNESS-125 AC-4  TERM while the two largest run: the first two in glob order are named never started"

# The reversed sizes again, with the two largest holding until released. At
# SELFTEST_JOBS=2 both slots stay full, so s1-least and s2-less - first in
# glob order - cannot have been started when the TERM arrives.
reset_suites
held s1-least N=1 "$SEEN_REC"
held s2-less  N=1 "$SEEN_REC" PAD=2
held s3-more  N=1 "$SEEN_REC" WAIT_REL=1 BOUND=60 PAD=4
held s4-most  N=1 "$SEEN_REC" WAIT_REL=1 BOUND=60 PAD=6
floors <<'FLOORS'
floor | s1-least | 2
floor | s2-less  | 2
floor | s3-more  | 2
floor | s4-most  | 2
FLOORS
assert_eq "precondition: the sizes grow in glob order" up "$(h_rank up s1-least s2-less s3-more s4-most)"
mk_reset
jstart 2
assert_eq "precondition: s3-more and s4-most, the two largest, are both running and held" yes \
  "$(yn h_wait "$MK/started/s3-more" "$MK/started/s4-most")"
assert_eq "precondition: and s1-least and s2-less have not been started" \
  "s1-least=absent s2-less=absent" \
  "s1-least=$(present "$MK/started/s1-least") s2-less=$(present "$MK/started/s2-less")"
kill -TERM "$HP" 2>/dev/null
sleep 2
release all
wait "$HP"; rc="$?"
h_wait "$MK/finished/s3-more" "$MK/finished/s4-most" || :
assert_eq "AC-4: the TERM ends the run with 143" 143 "$rc"
assert_eq "AC-4: only the two largest ran (the TERM started no more)" "s3-more s4-most" "$(h_names started)"
assert_eq "AC-4: every started suite's block is printed, once each, in glob order" "s3-more s4-most" \
  "$(h_heads "$HW/out")"
for s in s3-more s4-most; do
  assert_eq "AC-4: $s's block carries its own summary line" 1 "$(h_exact "$s: 2 passed, 0 failed" "$HW/out")"
done
assert_eq "AC-4: the run ends with the ended-before line and a never-started line naming exactly s1-least s2-less" \
  "
selftest: ended before its summary: 2 of 4 suite(s) reported (status 143).
selftest: never started: s1-least s2-less" "$(h_tail 3 "$HW/out")"
assert_eq "AC-4: no unreported line, since every started block was printed" 0 \
  "$(h_count_re '^selftest: unreported:' "$HW/out")"
assert_eq "AC-4: every started block printed, so the buffer directory and the lock are gone" "" "$(h_left)"
h_scrub

# ---------------------------------------------------------------------------
describe "HARNESS-125 AC-5  one at a time is unchanged: the reversed fixture starts and prints in glob order"

order_fixture 0 2 4 6
for mode in unset 1; do
  mk_reset; release s1-least s4-most
  if [ "$mode" = unset ]; then jrun -; else jrun 1; fi
  assert_eq "SELFTEST_JOBS $mode over the reversed fixture exits 0" 0 "$JRC"
  assert_eq "AC-5: SELFTEST_JOBS $mode starts the suites in glob order, not by size" \
    "s1-least s2-less s3-more s4-most" "$(h_order s1-least s2-less s3-more s4-most)"
  assert_eq "AC-5: SELFTEST_JOBS $mode prints them in glob order" \
    "s1-least s2-less s3-more s4-most" "$(h_heads "$HW/out")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-036 AC-6  state, suite and portability hygiene, in this repository"

README="$REPO_ROOT/.claude/state/README.md"
# state_row <path cell>   Table rows with that path cell whose last cell is yes.
state_row() {
  local p; p="$(printf '%s' "$1" | sed 's/[.*]/\\&/g')"
  tr -d '\r' < "$README" | grep -cE -- "^\\| \`$p\` +\\|.*\\| yes +\\|\$"
}
assert_eq "README has one selftest.<pid>/*.out row, hand-editable yes" 1 "$(state_row 'selftest.<pid>/*.out')"
assert_eq "control: the same reader finds the existing run.lock.<pid> row" 1 "$(state_row 'run.lock.<pid>')"

git -C "$REPO_ROOT" check-ignore -q --no-index .claude/state/selftest.12345/gates.out; rc=$?
assert_eq ".claude/state/selftest.<pid>/<name>.out is gitignored here" 0 "$rc"
git -C "$REPO_ROOT" check-ignore -q --no-index .claude/state/README.md; rc=$?
assert_eq "control: the same check reports .claude/state/README.md as not ignored" 1 "$rc"

# C-2 pins this line, exactly, because DV-1's single sed expression targets it.
assert_eq "scripts/selftest.sh defines suite_status on exactly the one line DV-1 mutates" 1 \
  "$(grep -cxF 'suite_status() { wait "$1"; }' "$REPO_ROOT/scripts/selftest.sh")"
assert_eq "and defines it nowhere else" 1 \
  "$(grep -cE '^[[:space:]]*suite_status[[:space:]]*\(\)' "$REPO_ROOT/scripts/selftest.sh")"

# forbidden <file>   "<line>: <construct>" for each code line - full-line
# comments skipped, a trailing ` # ...` stripped - holding a construct bash
# 3.2 lacks or that would need one.
forbidden() {
  awk '
    /^[[:space:]]*#/ { next }
    { line = $0; sub(/[[:space:]]#.*$/, "", line)
      n = split("wait -n|wait -p|mapfile|readarray|coproc|declare -A|local -A|typeset -A", w, "|")
      for (i = 1; i <= n; i++) if (index(line, w[i])) printf "%d: %s\n", FNR, w[i] }' "$1"
}
assert_eq "scripts/selftest.sh's code lines use no wait -n, wait -p, mapfile, readarray, coproc or associative array" \
  "" "$(forbidden "$REPO_ROOT/scripts/selftest.sh")"
printf '%s\n' '  wait -n' '# wait -n, mapfile and coproc, in a comment' 'x=1  # declare -A in a trailing comment' \
  '  local -A seen' > "$HW/__probe_forbidden.sh"
assert_eq "control: the same reader flags them on code lines and not in comments" "1: wait -n
4: local -A" "$(forbidden "$HW/__probe_forbidden.sh")"

# ===========================================================================
# HARNESS-094: several suites by name (AC-6), and `--changed [base-ref]`
# (AC-7), which asks `scripts/selftest-needed.sh --suites` what to run.
#
# AC-6 runs in $FIX with passing_suite and jrun, as the cases above do. AC-7
# needs a git history the selection can diff - `main`, a story branch, a
# change - and $FIX's working tree is full of untracked run artefacts (mk/,
# w/, .claude/state), each of which would be a changed harness path. So every
# AC-7 case builds its own fixture with cf_new: three passing suites committed
# on main, .claude/state/ ignored, and the run's output kept in $HW, outside
# it. In that fixture alpha and gamma mention .claude/harness/m.conf and beta
# mentions nothing, so a new m.conf selects exactly alpha and gamma (R3).
#
# THE RED SHAPE. Today a second name is ignored (ONLY is $1) and `--changed`
# is a suite name that matches nothing, so the multi-name cases run one suite
# and every `--changed` run exits 1 with `No suites matched '--changed'`.
# Nothing hangs, every assertion below is unconditional, and the executed
# count is the same in RED and GREEN.
# ===========================================================================

CFS=""
trap 'selftest_cleanup; for c in $CFS; do rm -rf "$c"; done' EXIT

# cf_suite <name> <n> [path]   A passing suite in $CF, n assertions, whose
# source mentions [path] in a comment when given.
cf_suite() {
  {
    printf '#!/usr/bin/env bash\n'
    [ -n "${3:-}" ] && printf '# reads %s\n' "$3"
    printf '. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"\n'
    printf 'i=0\n'
    printf 'while [ $i -lt %d ]; do\n' "$2"
    printf '  assert_eq "case $i" x x\n'
    printf '  i=$((i+1))\n'
    printf 'done\n'
    printf 'summary "%s"\n' "$1"
  } > "$CF/.claude/tests/$1.test.sh"
}

cfgit() { git -C "$CF" -c user.email=t@t -c user.name=t "$@"; }

# cf_new [beta-floor]   CF := a fresh project fixture on `main` holding the
# real _lib.sh and alpha (3, mentions m.conf), beta (2) and gamma (1, mentions
# m.conf), floored at 3, [beta-floor] (default 2) and 1, committed. Not yet on
# a story branch: cf_story does that.
cf_new() {
  CF="$(make_project_fixture)"; CFS="$CFS $CF"
  mkdir -p "$CF/.claude/tests"
  cp "$REPO_ROOT/.claude/tests/_lib.sh" "$CF/.claude/tests/_lib.sh"
  cf_suite alpha 3 .claude/harness/m.conf
  cf_suite beta  2
  cf_suite gamma 1 .claude/harness/m.conf
  printf 'floor | alpha | 3\nfloor | beta  | %s\nfloor | gamma | 1\n' "${1:-2}" \
    > "$CF/.claude/tests/floors.conf"
  printf '.claude/state/\n' >> "$CF/.gitignore"
  cfgit branch -M main >/dev/null 2>&1
  cfgit add -A >/dev/null 2>&1
  cfgit commit -qm "three suites" >/dev/null 2>&1
}
cf_story() { cfgit checkout -q -b story/T-1-fixture >/dev/null 2>&1; }

# crun <jobs> [args]   $CF's selftest.sh, SELFTEST_JOBS=<jobs> or removed with
# `-`, VERBOSE empty. stdout to $HW/c.out, stderr to $HW/c.err, status CRC.
CRC=""
crun() {
  local j="$1"
  shift
  if [ "$j" = - ]; then
    ( cd "$CF" && env -u SELFTEST_JOBS VERBOSE= bash scripts/selftest.sh "$@" ) > "$HW/c.out" 2> "$HW/c.err"
  else
    ( cd "$CF" && SELFTEST_JOBS="$j" VERBOSE= bash scripts/selftest.sh "$@" ) > "$HW/c.out" 2> "$HW/c.err"
  fi
  CRC=$?
}
ckeep() { cp "$HW/c.out" "$HW/c.out.$1"; cp "$HW/c.err" "$HW/c.err.$1"; }

# c_reason <name> <path> <rule>   How many lines of $HW/c.err are `  <name>`,
# spaces, then exactly `<path> (<rule>)` - a --suites reason line passed through.
c_reason() {
  awk -v n="$1" -v t="$2 ($3)" '
    { sub(/\r$/, "") }
    substr($0, 1, 2 + length(n)) == "  " n {
      s = substr($0, 3 + length(n))
      if (s ~ /^ +/) { sub(/^ +/, "", s); if (s == t) c++ }
    }
    END { print c + 0 }' "$HW/c.err"
}

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-6  two names run exactly those two, in glob order, with no whole-file audit"

# beta has no floor line and the file holds a line that is not a floor line:
# a full run fails on both before anything runs (the control below), and a
# run naming alpha and gamma answers for neither.
reset_suites
passing_suite alpha 3
passing_suite beta  7
passing_suite gamma 1
floors <<'FLOORS'
floor | alpha | 3
this is not a floor
floor | gamma | 1
FLOORS
cat > "$HW/golden.ac6" <<'GOLDEN'

=== alpha ===

alpha: 3 passed, 0 failed

=== gamma ===

gamma: 1 passed, 0 failed

assertion floors: all 2 suite(s) met their declared floor (4 assertions executed, 4 declared).
2 harness suite(s) passed.
GOLDEN
mk_reset
jrun - gamma alpha
assert_eq "\`selftest.sh gamma alpha\` exits 0" 0 "$JRC"
assert_eq "and its stdout is alpha's block then gamma's (glob order, not argument order), one floors line, 2 passed" \
  identical "$(h_same "$HW/golden.ac6" "$HW/out")"
assert_eq "and nothing on stderr: both named suites have a floor" "" "$(cat "$HW/err")"
assert_eq "the control: beta, the suite not named, did not run" 0 "$(h_exact '=== beta ===' "$HW/out")"
jrun -
keep ac6-full
assert_eq "the control: a full run over the same floors file exits 1" 1 "$JRC"
assert_eq "because it audits the whole file: 2 faults, nothing run" \
  "2 fault(s) in .claude/tests/floors.conf. Nothing was run." "$(h_last ac6-full)"

describe "HARNESS-094 AC-6  each named suite gets the single-suite floor rule"

jrun - alpha beta
keep ac6-nofloor
assert_eq "\`selftest.sh alpha beta\`, beta unfloored, exits 0" 0 "$JRC"
assert_eq "stderr is exactly the single-suite WARNING for beta, and nothing else" \
  "WARNING: no floor line for beta in .claude/tests/floors.conf or .claude/tests/project-floors.conf, so this run cannot tell
WARNING: whether that suite did any work. Declare one before the full run." "$(cat "$HW/err")"
assert_eq "the floors line counts the one floored suite" 1 \
  "$(h_exact 'assertion floors: all 1 suite(s) met their declared floor (3 assertions executed, 3 declared).' "$HW/out")"
assert_eq "and the last line counts both suites that ran" "2 harness suite(s) passed." "$(h_last ac6-nofloor)"

floors <<'FLOORS'
floor | alpha | 4
floor | beta  | 7
floor | gamma | 2
FLOORS
jrun - alpha gamma
keep ac6-short
assert_eq "\`selftest.sh alpha gamma\`, both below their floors, exits 1" 1 "$JRC"
assert_eq "alpha's floor is enforced" 1 \
  "$(h_exact 'FAIL alpha  did 3 units of work, below the floor of 4 in .claude/tests/floors.conf' "$HW/out")"
assert_eq "and so is gamma's, the second name" 1 \
  "$(h_exact 'FAIL gamma  did 1 units of work, below the floor of 2 in .claude/tests/floors.conf' "$HW/out")"
assert_eq "and the last line counts both failures out of the two that ran" \
  "2 of 2 harness suite(s) FAILED." "$(h_last ac6-short)"

describe "HARNESS-094 AC-6  a name that matches nothing, among several, runs nothing"

mk_reset
jrun - alpha nosuch
assert_eq "\`selftest.sh alpha nosuch\` exits 1" 1 "$JRC"
assert_eq "with the shipped No suites matched line naming nosuch, alone, on stderr" \
  "No suites matched 'nosuch'. Looked in .claude/tests/*.test.sh" "$(cat "$HW/err")"
assert_eq "and nothing on stdout: alpha, which does exist, did not run" "" "$(cat "$HW/out")"
assert_eq "and no run.lock or selftest.* is left" "" "$(h_left)"

# ---------------------------------------------------------------------------
describe "HARNESS-094 AC-7  --changed runs the selected suites after one header line"

cf_new; cf_story
printf 'm\n' > "$CF/.claude/harness/m.conf"
cat > "$HW/golden.ac7" <<'GOLDEN'
selftest: --changed — 2 of 3 suite(s) selected: alpha gamma

=== alpha ===

alpha: 3 passed, 0 failed

=== gamma ===

gamma: 1 passed, 0 failed

assertion floors: all 2 suite(s) met their declared floor (4 assertions executed, 4 declared).
2 harness suite(s) passed.
GOLDEN
crun - --changed
ckeep ac7-1
assert_eq "\`selftest.sh --changed\` with a new m.conf exits 0" 0 "$CRC"
assert_eq "its stdout is the header line, then alpha's and gamma's blocks, the floors line and 2 passed" \
  identical "$(h_same "$HW/golden.ac7" "$HW/c.out.ac7-1")"
assert_eq "the control: beta, which does not mention m.conf, did not run" 0 \
  "$(h_exact '=== beta ===' "$HW/c.out.ac7-1")"
assert_eq "stderr passes through --suites' reason line for alpha" 1 \
  "$(c_reason alpha .claude/harness/m.conf mentioned)"
crun 3 --changed
assert_eq "at SELFTEST_JOBS=3 it exits 0 too" 0 "$CRC"
assert_eq "and its stdout is byte-identical to the serial run's" identical \
  "$(h_same "$HW/c.out.ac7-1" "$HW/c.out")"

describe "HARNESS-094 AC-7  --changed audits the whole floors file first"

# beta's floor is not a number, and beta is NOT selected: the audit still
# fails the run before any suite. The fault is committed on main, so the
# story branch's only change is m.conf and the selection is a list, not all.
cf_new lots; cf_story
printf 'm\n' > "$CF/.claude/harness/m.conf"
cat > "$HW/golden.ac7-audit" <<'GOLDEN'
FAIL .claude/tests/floors.conf:2  floor for 'beta' is not a number: 'lots'
FAIL beta  no floor line in .claude/tests/floors.conf or .claude/tests/project-floors.conf; every suite must declare one (a project's own suites go in project-floors.conf)

2 fault(s) in .claude/tests/floors.conf. Nothing was run.
GOLDEN
crun - --changed
ckeep ac7-audit
assert_eq "the control: \`--changed\` over a floors fault in an UNSELECTED suite exits 1" 1 "$CRC"
assert_eq "and its stdout is the full run's fault report and nothing else: no header, no suite" identical \
  "$(h_same "$HW/golden.ac7-audit" "$HW/c.out.ac7-audit")"
crun - alpha gamma
assert_eq "while naming the same two suites does not audit, and exits 0" 0 "$CRC"

describe "HARNESS-094 AC-7  --changed that resolves to all is a full run under one header line"

cf_new; cf_story
printf 'x\n' > "$CF/.claude/harness/x.conf"
crun - --changed
ckeep ac7-all; rc_all="$CRC"
crun -
ckeep ac7-full; rc_full="$CRC"
awk 'NR > 1' "$HW/c.out.ac7-all" > "$HW/c.out.ac7-all-tail"
assert_eq "precondition: a plain full run of the fixture exits 0" 0 "$rc_full"
assert_eq "\`--changed\` with an unmapped x.conf exits 0" 0 "$rc_all"
assert_eq "its first line is the every-suite header carrying --suites' reason" \
  "selftest: --changed — every suite: .claude/harness/x.conf is mapped by no rule; defaulting to every suite" \
  "$(awk 'NR == 1' "$HW/c.out.ac7-all")"
assert_eq "and everything after it is byte for byte the full run's stdout" identical \
  "$(h_same "$HW/c.out.ac7-full" "$HW/c.out.ac7-all-tail")"

describe "HARNESS-094 AC-7  --changed with no harness change runs nothing, exit 1"

cf_new; cf_story
mkdir -p "$CF/src"; printf 'export const a = 1\n' > "$CF/src/app.ts"
cfgit add -A >/dev/null 2>&1; cfgit commit -qm "source only" >/dev/null 2>&1
crun - --changed
assert_eq "\`--changed\` over a source-only diff exits 1" 1 "$CRC"
assert_eq "and stdout is exactly the selected-no-suite line, the skip line appended" \
  "selftest: --changed selected no suite — selftest-needed: skip — no harness path among 1 changed path(s) against main (merge-base $(cfgit rev-parse --short main 2>/dev/null)); the full self-test still runs in CI: on the PR, or on its schedule where the workflow uses --ci" \
  "$(tr -d '\r' < "$HW/c.out")"
assert_eq "and no run.lock was left in the fixture" absent "$(present "$CF/.claude/state/run.lock")"

describe "HARNESS-094 AC-7  --changed <ref> passes the base through"

# release is main before a harness commit; the story branch, cut after it,
# adds a source file. Against main nothing is selected; against release m.conf is.
cf_new
cfgit branch release >/dev/null 2>&1
printf 'm\n' > "$CF/.claude/harness/m.conf"
cfgit add -A >/dev/null 2>&1; cfgit commit -qm "m.conf on main" >/dev/null 2>&1
cf_story
mkdir -p "$CF/src"; printf 'export const a = 1\n' > "$CF/src/app.ts"
cfgit add -A >/dev/null 2>&1; cfgit commit -qm "source" >/dev/null 2>&1
crun - --changed release
ckeep ac7-ref
assert_eq "\`--changed release\` exits 0" 0 "$CRC"
assert_eq "and its first line selects alpha and gamma" \
  "selftest: --changed — 2 of 3 suite(s) selected: alpha gamma" "$(awk 'NR == 1' "$HW/c.out.ac7-ref")"
assert_eq "and its last line counts the two that ran" "2 harness suite(s) passed." \
  "$(awk 'END { print }' "$HW/c.out.ac7-ref")"
crun - --changed
assert_eq "control: \`--changed\` with no ref resolves main and selects nothing, exit 1" 1 "$CRC"

describe "HARNESS-094 AC-7  --changed whose selection fails is exit 2"

cf_new; cf_story
crun - --changed -x
assert_eq "\`--changed -x\` (a usage error from --suites) exits 2" 2 "$CRC"
assert_eq "and prints nothing on stdout" "" "$(cat "$HW/c.out")"
assert_eq "and stderr's first line says it cannot select" "selftest: --changed cannot select: " \
  "$(awk 'NR == 1 { print substr($0, 1, length("selftest: --changed cannot select: ")) }' "$HW/c.err")"

# ===========================================================================
# HARNESS-126: `selftest.sh --ci`. On a pull request whose diff changes no
# harness path - `selftest-needed.sh origin/$GITHUB_BASE_REF` answers skip,
# exit 1 - it runs the two tree guards and every project-*.test.sh suite, and
# no upstream suite. In every other state it is the full run, byte for byte
# from the first suite header on (Contract C-2, C-3).
#
# THE FIXTURE. CI_FX is a project fixture whose scripts/selftest-needed.sh,
# scripts/check-sigpipe.sh and scripts/check-grep-count.sh are STUBS: each
# appends a line to ci/ran/<name> when it runs, prints one fixed stdout line,
# and exits with the status in ci/<name>.rc (needed: 1, the guards: 0, when
# the file is absent). The needed stub records its arguments, each in <>, so
# that "asked about origin/<base>" is observable. Its stdout is ci/needed.out,
# printed only when that file exists. The suites:
#   upstream        THE MARKER. An upstream suite (3 assertions, floored in
#                   floors.conf) that appends to ci/ran/upstream. It must NOT
#                   run on the skip path (AC-1's negative) and MUST run in
#                   every full state (AC-4's positive): the same file in both.
#   project-alpha   2 assertions, floored in project-floors.conf (from AC-2)
#   project-beta    1 assertion, likewise; ci/beta.fail makes it fail.
# The two GITHUB_* variables are set or removed explicitly on every run,
# because this suite itself runs in CI, where Actions sets both.
#
# THE RED SHAPE. Today `--ci` is a suite name that matches nothing: every
# `--ci` run exits 1 with `No suites matched '--ci'` on stderr and nothing on
# stdout, and `--ci x` / `project-alpha --ci` exit 1 the same way. Nothing
# hangs, every assertion below is unconditional, and the executed count is
# the same in RED and GREEN.
# ===========================================================================

describe "HARNESS-126  the --ci fixture"

CI_FX="$(make_project_fixture)"; CFS="$CFS $CI_FX"
mkdir -p "$CI_FX/.claude/tests"
cp "$REPO_ROOT/.claude/tests/_lib.sh" "$CI_FX/.claude/tests/_lib.sh"

# ci_stub <script> <marker> <line>   A stub that records, prints, and exits as
# ci/<marker>.rc says (default 1 for `needed`, 0 otherwise).
ci_stub() {
  local def=0
  [ "$2" = needed ] && def=1
  {
    printf '#!/usr/bin/env bash\n'
    printf 'R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"\n'
    printf 'mkdir -p "$R/ci/ran"\n'
    printf 'for a in "$@"; do printf "<%%s>" "$a"; done >> "$R/ci/ran/%s"\n' "$2"
    printf 'printf "\\n" >> "$R/ci/ran/%s"\n' "$2"
    printf 'rc=%s; [ -f "$R/ci/%s.rc" ] && rc="$(cat "$R/ci/%s.rc")"\n' "$def" "$2" "$2"
    if [ "$2" = needed ]; then
      printf '[ -f "$R/ci/needed.out" ] && cat "$R/ci/needed.out"\n'
    else
      printf 'printf "%s, exit %%s\\n" "$rc"\n' "$3"
    fi
    printf 'exit "$rc"\n'
  } > "$CI_FX/scripts/$1"
}
ci_stubs() {
  ci_stub selftest-needed.sh  needed    ''
  ci_stub check-sigpipe.sh    sigpipe   'check-sigpipe: stub ran'
  ci_stub check-grep-count.sh grepcount 'check-grep-count: stub ran'
}

# ci_suite <name> <n> [failfile]   A suite of <n> assertions that records its
# run in ci/ran/<name>; with [failfile], its first assertion fails while
# ci/<failfile> exists.
ci_suite() {
  {
    printf '#!/usr/bin/env bash\n'
    printf '. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"\n'
    printf 'mkdir -p "$REPO_ROOT/ci/ran"; printf "ran\\n" >> "$REPO_ROOT/ci/ran/%s"\n' "$1"
    if [ -n "${3:-}" ]; then
      printf 'v=x; [ -f "$REPO_ROOT/ci/%s" ] && v=failed\n' "$3"
    else
      printf 'v=x\n'
    fi
    printf 'assert_eq "case 0" x "$v"\n'
    printf 'i=1\n'
    printf 'while [ $i -lt %d ]; do\n' "$2"
    printf '  assert_eq "case $i" x x\n'
    printf '  i=$((i+1))\n'
    printf 'done\n'
    printf 'summary "%s"\n' "$1"
  } > "$CI_FX/.claude/tests/$1.test.sh"
}

ci_stubs
ci_suite upstream 3 upstream.fail
printf 'floor | upstream | 3\n' > "$CI_FX/.claude/tests/floors.conf"

CI_SKIP="selftest-needed: skip — no harness path among 1 changed path(s) against origin/main (merge-base 0abc123); the full self-test still runs in CI: on the PR, or on its schedule where the workflow uses --ci"
CI_RUN="selftest-needed: run — 1 harness path(s) changed against origin/main (merge-base 0abc123): scripts/x.sh"
CI_PASSED="selftest: --ci — passed. The upstream suites were not run; they run on any pull request that changes a harness path, and in full on schedule."
CI_HDR0="selftest: --ci — no harness path changed against origin/main: running the tree guards, not the upstream suites"
CI_HDR2="selftest: --ci — no harness path changed against origin/main: running the tree guards and 2 project suite(s), not the upstream suites"

# ci_reset   No markers, no rc files, the stubs back, and the skip answer.
ci_reset() {
  rm -rf "$CI_FX/ci"
  mkdir -p "$CI_FX/ci/ran"
  ci_stubs
  printf '%s\n' "$CI_SKIP" > "$CI_FX/ci/needed.out"
}

# ci_run <event> <base> [args...]   The fixture's selftest.sh with
# GITHUB_EVENT_NAME=<event> and GITHUB_BASE_REF=<base>, either removed when
# given as `-` (an empty <base> is set, empty). SELFTEST_JOBS removed, VERBOSE
# empty. stdout to $HW/ci.out, stderr to $HW/ci.err, status in CIRC.
CIRC=""
ci_run() {
  local ev="$1" br="$2"
  shift 2
  local e=(env -u SELFTEST_JOBS -u GITHUB_EVENT_NAME -u GITHUB_BASE_REF VERBOSE=)
  [ "$ev" = - ] || e+=("GITHUB_EVENT_NAME=$ev")
  [ "$br" = - ] || e+=("GITHUB_BASE_REF=$br")
  ( cd "$CI_FX" && "${e[@]}" bash scripts/selftest.sh "$@" ) > "$HW/ci.out" 2> "$HW/ci.err"
  CIRC=$?
}
ci_keep() { cp "$HW/ci.out" "$HW/ci.out.$1"; cp "$HW/ci.err" "$HW/ci.err.$1"; }

# ci_ran <marker>   How many times that stub or suite ran (lines in its record).
ci_ran() { h_lines "$CI_FX/ci/ran/$1"; }
# ci_asked   The needed stub's recorded arguments, or `not asked`.
ci_asked() { if [ -f "$CI_FX/ci/ran/needed" ]; then tr -d '\r' < "$CI_FX/ci/ran/needed"; else printf 'not asked'; fi; }
# ci_ran_any   Every record in ci/ran, space-joined; empty when nothing ran.
ci_ran_any() {
  local f l=""
  for f in "$CI_FX"/ci/ran/*; do [ -e "$f" ] && l="$l ${f##*/}"; done
  printf '%s' "${l# }"
}

# ---------------------------------------------------------------------------
describe "HARNESS-126 AC-1  a pull request with no harness path runs the guards and no upstream suite"

ci_reset
cat > "$HW/golden.ci1" <<GOLDEN
$CI_SKIP
$CI_HDR0
check-sigpipe: stub ran, exit 0
check-grep-count: stub ran, exit 0
$CI_PASSED
GOLDEN
ci_run pull_request main --ci
ci_keep ac1
assert_eq "\`--ci\` on a pull_request against main, needed answering skip, exits 0" 0 "$CIRC"
assert_eq "the marker suite \`upstream\` did not run" 0 "$(ci_ran upstream)"
assert_eq "check-sigpipe.sh ran exactly once" 1 "$(ci_ran sigpipe)"
assert_eq "check-grep-count.sh ran exactly once" 1 "$(ci_ran grepcount)"
assert_eq "selftest-needed.sh was asked about origin/main, and only that" "<origin/main>" "$(ci_asked)"
assert_eq "stdout carries the selftest-needed skip line exactly once" 1 "$(h_exact "$CI_SKIP" "$HW/ci.out.ac1")"
assert_eq "stdout carries C-3's opening line, with no project-suite clause, exactly once" 1 \
  "$(h_exact "$CI_HDR0" "$HW/ci.out.ac1")"
assert_eq "stdout carries C-3's closing passed line exactly once" 1 "$(h_exact "$CI_PASSED" "$HW/ci.out.ac1")"
assert_eq "stdout is the skip line, the opening line, both guards' output and the passed line, in that order, and nothing else" \
  identical "$(h_same "$HW/golden.ci1" "$HW/ci.out.ac1")"
assert_eq "with no project suite, stderr carries no \`No suites matched\` line" 0 \
  "$(grep -c 'No suites matched' "$HW/ci.err.ac1")"

ci_reset
ci_run pull_request release --ci
assert_eq "against GITHUB_BASE_REF=release, selftest-needed.sh is asked about origin/release" "<origin/release>" "$(ci_asked)"
assert_eq "and the opening line names origin/release" 1 \
  "$(h_exact "selftest: --ci — no harness path changed against origin/release: running the tree guards, not the upstream suites" "$HW/ci.out")"

# ---------------------------------------------------------------------------
describe "HARNESS-126 AC-2  the project's own suites still run on the skip path, with their floors"

ci_suite project-alpha 2
ci_suite project-beta 1 beta.fail
printf 'floor | project-alpha | 2\nfloor | project-beta | 1\n' > "$CI_FX/.claude/tests/project-floors.conf"

# The reference: C-3 step 3 is the several-name run of exactly those suites.
ci_reset
ci_run - - project-alpha project-beta
ci_keep names
assert_eq "precondition: \`selftest.sh project-alpha project-beta\` exits 0 in this fixture" 0 "$CIRC"
assert_eq "precondition: and prints the two-suite floors line" 1 \
  "$(h_exact 'assertion floors: all 2 suite(s) met their declared floor (3 assertions executed, 3 declared).' "$HW/ci.out.names")"
{ printf '%s\n%s\n' "$CI_SKIP" "$CI_HDR2"
  printf 'check-sigpipe: stub ran, exit 0\ncheck-grep-count: stub ran, exit 0\n'
  cat "$HW/ci.out.names"
  printf '%s\n' "$CI_PASSED"; } > "$HW/golden.ci2"

ci_reset
ci_run pull_request main --ci
ci_keep ac2
assert_eq "\`--ci\` with two floored project suites exits 0" 0 "$CIRC"
assert_eq "stdout is the skip line, the opening line naming 2 project suite(s), the guards, the two-suite run's stdout, then the passed line" \
  identical "$(h_same "$HW/golden.ci2" "$HW/ci.out.ac2")"
assert_eq "project-alpha ran once" 1 "$(ci_ran project-alpha)"
assert_eq "project-beta ran once" 1 "$(ci_ran project-beta)"
assert_eq "the marker suite \`upstream\` still did not run" 0 "$(ci_ran upstream)"
assert_eq "exactly two suite headers were printed" 2 "$(grep -cE '^=== .* ===$' "$HW/ci.out.ac2")"
assert_eq "and the floors line for those two suites" 1 \
  "$(h_exact 'assertion floors: all 2 suite(s) met their declared floor (3 assertions executed, 3 declared).' "$HW/ci.out.ac2")"

ci_reset
: > "$CI_FX/ci/beta.fail"
ci_run pull_request main --ci
ci_keep ac2-fail
assert_eq "a failing project suite makes \`--ci\` exit 1" 1 "$CIRC"
assert_eq "its run is reported as one of two failed" 1 "$(h_exact '1 of 2 harness suite(s) FAILED.' "$HW/ci.out.ac2-fail")"
assert_eq "and the closing passed line is not printed" 0 "$(h_exact "$CI_PASSED" "$HW/ci.out.ac2-fail")"
assert_eq "both guards still ran" "1 1" "$(ci_ran sigpipe) $(ci_ran grepcount)"

ci_reset
printf 'floor | project-alpha | 3\nfloor | project-beta | 1\n' > "$CI_FX/.claude/tests/project-floors.conf"
ci_run pull_request main --ci
ci_keep ac2-floor
printf 'floor | project-alpha | 2\nfloor | project-beta | 1\n' > "$CI_FX/.claude/tests/project-floors.conf"
assert_eq "a project suite under its floor makes \`--ci\` exit 1" 1 "$CIRC"
assert_eq "the shortfall names project-alpha and project-floors.conf" 1 \
  "$(h_exact 'FAIL project-alpha  did 2 units of work, below the floor of 3 in .claude/tests/project-floors.conf' "$HW/ci.out.ac2-floor")"
assert_eq "and the closing passed line is not printed" 0 "$(h_exact "$CI_PASSED" "$HW/ci.out.ac2-floor")"

# ---------------------------------------------------------------------------
describe "HARNESS-126 AC-3  a failing tree guard fails the step, and everything else still runs"

ci_reset
printf '1\n' > "$CI_FX/ci/sigpipe.rc"
ci_run pull_request main --ci
ci_keep ac3-sp
assert_eq "check-sigpipe.sh exiting 1 makes \`--ci\` exit 1" 1 "$CIRC"
assert_eq "its output is printed" 1 "$(h_exact 'check-sigpipe: stub ran, exit 1' "$HW/ci.out.ac3-sp")"
assert_eq "check-grep-count.sh still ran, once" 1 "$(ci_ran grepcount)"
assert_eq "and both project suites still ran" "1 1" "$(ci_ran project-alpha) $(ci_ran project-beta)"
assert_eq "the marker suite \`upstream\` did not run" 0 "$(ci_ran upstream)"
assert_eq "the closing passed line is not printed" 0 "$(h_exact "$CI_PASSED" "$HW/ci.out.ac3-sp")"

ci_reset
printf '1\n' > "$CI_FX/ci/grepcount.rc"
ci_run pull_request main --ci
ci_keep ac3-gc
assert_eq "check-grep-count.sh exiting 1 makes \`--ci\` exit 1" 1 "$CIRC"
assert_eq "its output is printed" 1 "$(h_exact 'check-grep-count: stub ran, exit 1' "$HW/ci.out.ac3-gc")"
assert_eq "check-sigpipe.sh ran, once" 1 "$(ci_ran sigpipe)"
assert_eq "and both project suites still ran" "1 1" "$(ci_ran project-alpha) $(ci_ran project-beta)"
assert_eq "the closing passed line is not printed" 0 "$(h_exact "$CI_PASSED" "$HW/ci.out.ac3-gc")"

# ---------------------------------------------------------------------------
describe "HARNESS-126 AC-4  anything but a clean skip is the full run"

# The reference: `bash scripts/selftest.sh` with no argument, in this fixture.
# No suite here reads GITHUB_*, ci/ or the three stubbed scripts, so the
# no-argument run is the same in every state below; it is taken once per
# fixture content (passing, then with the marker failing).
ci_reset
ci_run - -
ci_keep full
CI_FULL_RC="$CIRC"
assert_eq "precondition: the no-argument run of the fixture exits 0" 0 "$CI_FULL_RC"
assert_eq "precondition: and the marker suite ran in it" 1 "$(ci_ran upstream)"
CI_FULL_N="$(h_lines "$HW/ci.out.full")"

# ci_full_case <label> <prefix:none|exact|one> <want> <asked> <event> <base>
# Runs `--ci` in the state already arranged, and asserts: the exit status is
# the no-argument run's, every suite ran (the marker included), no guard ran,
# what selftest-needed.sh was asked, the stdout lines before the full run's
# are exactly <prefix>, and the rest is the no-argument stdout byte for byte.
#   none    nothing before the first suite: the whole stdout is identical
#   exact   one line, exactly <want>
#   one     one line, matching the ERE <want>
ci_full_case() {
  local label="$1" kind="$2" want="$3" asked="$4" n pre
  shift 4
  ci_run "$@" --ci
  assert_eq "$label: exits as the no-argument run does" "$CI_FULL_RC" "$CIRC"
  assert_eq "$label: the marker suite ran" 1 "$(ci_ran upstream)"
  assert_eq "$label: no tree guard ran" "0 0" "$(ci_ran sigpipe) $(ci_ran grepcount)"
  assert_eq "$label: selftest-needed.sh was asked: $asked" "$asked" "$(ci_asked)"
  n="$(h_lines "$HW/ci.out")"
  tail -n "$CI_FULL_N" "$HW/ci.out" > "$HW/ci.out.tail"
  assert_eq "$label: stdout from the first suite header on is the no-argument run's, byte for byte" \
    identical "$(h_same "$HW/ci.out.full" "$HW/ci.out.tail")"
  # A stdout shorter than the full run's has no prefix to judge: say so, so
  # that no prefix check below can pass on it.
  if [ "$n" -lt "$CI_FULL_N" ]; then
    pre="<stdout has $n line(s), fewer than the full run's $CI_FULL_N>"
  else
    pre="$(awk -v k=$((n - CI_FULL_N)) 'NR <= k' "$HW/ci.out" | tr -d '\r')"
  fi
  case "$kind" in
    none)
      assert_eq "$label: nothing is printed before the first suite header" "" "$pre" ;;
    exact)
      assert_eq "$label: the one line before the first suite header is exactly the one expected" "$want" "$pre" ;;
    one)
      assert_eq "$label: exactly one line before the first suite header, matching /$want/" "1 1" \
        "$(printf '%s\n' "$pre" | awk -v re="$want" '$0 ~ re { m++ } END { print NR " " m + 0 }')" ;;
  esac
  return 0
}

ci_reset; ci_full_case "GITHUB_EVENT_NAME unset" none "" "not asked" - main
ci_reset; ci_full_case "schedule" none "" "not asked" schedule main
ci_reset; ci_full_case "workflow_dispatch" none "" "not asked" workflow_dispatch main
ci_reset; ci_full_case "push" none "" "not asked" push main
ci_reset; ci_full_case "pull_request, GITHUB_BASE_REF empty" one 'GITHUB_BASE_REF' "not asked" pull_request ""
ci_reset; printf '0\n' > "$CI_FX/ci/needed.rc"; printf '%s\n' "$CI_RUN" > "$CI_FX/ci/needed.out"
ci_full_case "selftest-needed.sh answering run" exact "$CI_RUN" "<origin/main>" pull_request main
ci_reset; printf '2\n' > "$CI_FX/ci/needed.rc"; rm -f "$CI_FX/ci/needed.out"
ci_full_case "selftest-needed.sh exiting 2" one '(^|[^0-9])2([^0-9]|$).*full|full.*(^|[^0-9])2([^0-9]|$)' "<origin/main>" pull_request main
ci_reset; printf '127\n' > "$CI_FX/ci/needed.rc"; rm -f "$CI_FX/ci/needed.out"
ci_full_case "selftest-needed.sh exiting 127" one '(^|[^0-9])127([^0-9]|$).*full|full.*(^|[^0-9])127([^0-9]|$)' "<origin/main>" pull_request main
ci_reset; rm -f "$CI_FX/scripts/selftest-needed.sh"
ci_full_case "selftest-needed.sh absent" one 'selftest-needed\.sh' "not asked" pull_request main
ci_reset; rm -f "$CI_FX/scripts/check-sigpipe.sh"
ci_full_case "check-sigpipe.sh absent" one 'check-sigpipe\.sh' "not asked" pull_request main
ci_reset; rm -f "$CI_FX/scripts/check-grep-count.sh"
ci_full_case "check-grep-count.sh absent" one 'check-grep-count\.sh' "not asked" pull_request main

# The exit-status clause, with a status that is not 0: the marker suite fails,
# so the no-argument run exits 1, and `--ci` in a full state must too.
ci_reset; : > "$CI_FX/ci/upstream.fail"
ci_run - -
ci_keep full-fail
CI_FULL_RC="$CIRC"
CI_FULL_N="$(h_lines "$HW/ci.out.full-fail")"
cp "$HW/ci.out.full-fail" "$HW/ci.out.full"
assert_eq "precondition: with the marker suite failing, the no-argument run exits 1" 1 "$CI_FULL_RC"
ci_reset; : > "$CI_FX/ci/upstream.fail"
ci_full_case "push, the marker suite failing" none "" "not asked" push main

# ---------------------------------------------------------------------------
describe "HARNESS-126 AC-5  --ci takes no other argument"

# In the skip state, so that an implementation that ignored the extra
# argument would run the guards and leave a record.
ci_usage_case() {   # <label> <args...>
  local label="$1"
  shift
  ci_reset
  ci_run pull_request main "$@"
  assert_eq "$label: exits 2" 2 "$CIRC"
  assert_eq "$label: prints nothing on stdout" "" "$(cat "$HW/ci.out")"
  assert_eq "$label: stderr's first line is a usage line for scripts/selftest.sh" "usage: bash scripts/selftest.sh" \
    "$(awk 'NR == 1 { sub(/\r$/, ""); print substr($0, 1, length("usage: bash scripts/selftest.sh")) }' "$HW/ci.err")"
  # A line that begins `usage:` and names --ci: today's `No suites matched
  # '--ci'` also names it, so the needle is the usage line, not the word.
  assert_eq "$label: and a usage line on stderr names --ci" yes \
    "$(awk '{ sub(/\r$/, "") } /^usage:/ && index($0, "--ci") { m = 1 } END { print (m ? "yes" : "no") }' "$HW/ci.err")"
  assert_eq "$label: runs nothing: no stub and no suite left a record" "" "$(ci_ran_any)"
}
ci_usage_case "\`--ci x\`" --ci x
ci_usage_case "\`--ci --ci\`" --ci --ci
ci_usage_case "\`--ci ''\`" --ci ""
ci_usage_case "\`project-alpha --ci\`" project-alpha --ci

summary "selftest"
