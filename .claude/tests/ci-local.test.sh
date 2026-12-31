#!/usr/bin/env bash
# Tests for scripts/ci-local.sh - the local run of what CI runs.
#
# The script's whole value is that it is the SAME sequence, and that is exactly
# the property that rots: somebody adds a step to gates.yml, nobody adds it here,
# and a green local run starts meaning less than it says. So the load-bearing
# test is not "does it work" - it is "does it still agree with the workflows",
# derived from the workflow files rather than from a list copied out of them.
#
# The other half is fail-fast. A runner stops a job at the first failing step;
# a script that carries on and prints a summary at the end can report four
# passes under a failure, which is the one thing a CI substitute must not do.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

SCRIPT="$REPO_ROOT/scripts/ci-local.sh"
WF="$REPO_ROOT/.github/workflows"

# ---------------------------------------------------------------------------
describe "it runs what the workflows run"

# --dry-run prints the commands and executes none of them, which is what makes
# this checkable at all: the alternative is running the real suite to find out
# what it would have run.
dry="$( bash "$SCRIPT" --dry-run 2>&1 )"
assert_eq "--dry-run succeeds" 0 "$?"


# The script must RUN what the workflows say, and the only way to guarantee that
# in a project whose workflows this repository does not control is to read them.
#
# The first version hardcoded five steps and this test asserted they matched the
# workflow files. In THIS repository they matched by construction, so the test
# passed and looked meaningful. In a consuming project the workflow legitimately
# gains `pnpm install --frozen-lockfile` and `pnpm exec playwright install`, and
# the assertion then failed permanently, in a suite nobody could make green - the
# precise shape of red that teaches people to stop reading test output.
#
# So: derive. These assert the derivation, not a list.
missing=""
while IFS= read -r cmd; do
  [ -z "$cmd" ] && continue
  case "$cmd" in *'${{'*) continue ;; esac
  # awk over a here-string, not `printf | grep -qF`. `grep -qF` leaves at its
  # first match, the printf behind it dies of SIGPIPE, and pipefail promotes 141
  # to the status this `||` reads - so a command that IS in the script is
  # reported missing. index() is the same literal-substring test grep -F does.
  # WORLD-086 R-1.
  awk 'BEGIN { n = ARGV[1]; ARGV[1] = "" } index($0, n) { h = 1 } END { exit !h }' \
    "$cmd" <<<"$dry" || missing="$missing
  $cmd"
# Both spellings. This derivation reads THIS repository's workflows, and every
# one of them happens to use the two-line `name:` / `run:` form - so a grep for
# `^run:` derived a complete list here and would have under-derived in any
# project writing the compact `- run: cmd`. The script had the identical blind
# spot in its own parser, which is why neither side caught it: the test and the
# code were wrong in the same direction.
done <<< "$(grep -hE '^[[:space:]]*(-[[:space:]]+)?run:' "$WF"/gates.yml "$WF"/boundaries.yml \
             | sed -E 's/^[[:space:]]*(-[[:space:]]+)?run:[[:space:]]*//')"
assert_eq "every workflow step appears in the script" "" "$missing"

# ---------------------------------------------------------------------------
describe "a project whose workflow has its own steps"

# The regression. A consuming project adds toolchain setup to gates.yml; those
# steps ARE part of what CI runs, so a local stand-in that skips them is not a
# stand-in. Nothing here may be specific to this repository's own five commands.
PFIX="$(make_project_fixture)"
mkdir -p "$PFIX/.github/workflows"
cat > "$PFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - name: Install npm dependencies
        run: pnpm install --frozen-lockfile
      - name: Install Playwright Chromium
        run: pnpm exec playwright install --with-deps chromium
      - name: Run gates
        run: bash scripts/gates.sh
YML
cat > "$PFIX/.github/workflows/boundaries.yml" <<'YML'
name: boundaries
on: [pull_request]
jobs:
  boundaries:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - name: Check agent boundaries
        run: bash scripts/check-boundaries.sh origin/${{ github.base_ref }}
YML
pdry="$( cd "$PFIX" && bash scripts/ci-local.sh --dry-run 2>&1 )"
assert_contains "a project's install step is run"    "pnpm install --frozen-lockfile" "$pdry"
assert_contains "and its browser install"            "pnpm exec playwright install --with-deps chromium" "$pdry"
assert_contains "alongside the harness's own"        "bash scripts/gates.sh" "$pdry"
# The base_ref expression resolves rather than being passed through literally.
#
# STDOUT ONLY, and the whole resolved command. When the substitution fails the
# step is skipped with a note - on stderr - that quotes the command verbatim:
#   note: skipping a boundaries step this cannot resolve locally:
#     bash scripts/check-boundaries.sh origin/${{ github.base_ref }}
# so a haystack that folds stderr into stdout contains
# `bash scripts/check-boundaries.sh origin/` precisely BECAUSE resolution
# failed. Deleting the substitution outright left this assertion green and was
# caught only by the guard below - which means the thing this one names was not
# the thing it tested.
pout="$( cd "$PFIX" && bash scripts/ci-local.sh --dry-run 2>/dev/null )"
assert_contains "the base ref expression is resolved" \
  "bash scripts/check-boundaries.sh origin/main" "$pout"
case "$pdry" in
  *'${{'*) _bad "no unresolved workflow expression survives" "found one: $pdry" ;;
  *) _ok "no unresolved workflow expression survives" ;;
esac
# And nothing this repository happens to run is invented for a project that
# does not: the fixture's gates.yml has no selftest step.
case "$pdry" in
  *selftest*) _bad "it does not invent steps the workflow lacks" "selftest appeared: $pdry" ;;
  *) _ok "it does not invent steps the workflow lacks" ;;
esac

# A `run: |` block is one step spanning lines, and dropping its body would run a
# truncated command - worse than skipping it.
cat > "$PFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - name: Two things
        run: |
          bash scripts/selftest.sh
          bash scripts/gates.sh --list
YML
pdry="$( cd "$PFIX" && bash scripts/ci-local.sh --dry-run 2>&1 )"
assert_contains "a block scalar's first line"  "bash scripts/selftest.sh"     "$pdry"
assert_contains "and its second"               "bash scripts/gates.sh --list" "$pdry"
rm -rf "$PFIX"

# PR_HEAD_SHA is not decoration. Without it check-boundaries.sh hashes the
# WORKING TREE, and with it the commit - so a local run that omits it answers a
# different question from the PR check it is standing in for.
assert_contains "it sets PR_HEAD_SHA the way the workflow does" "PR_HEAD_SHA" "$(cat "$SCRIPT")"

# ---------------------------------------------------------------------------
describe "it stops at the first failing step, like a runner"

FIX="$(make_project_fixture)"
mkdir -p "$FIX/.github/workflows"
# Steps are read from the workflows now, so a fixture needs them to have any.
# selftest first, so that stubbing it red exercises the fail-fast path.
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - name: Harness self-test
        run: bash scripts/selftest.sh
      - name: Run gates
        run: bash scripts/gates.sh
YML
trap 'rm -rf "$FIX"' EXIT
write_conf "$FIX" <<'CONF'
gate     | unit | required | . | printf 'Tests  3 passed (3)\n'
evidence | unit | Tests +[1-9][0-9]* passed
CONF

# The first step, stubbed red. Everything after it must not run: `gates.sh` in
# particular WRITES - it stamps .claude/state/last-gate-run - so "carried on
# after a failure" is observable rather than a matter of reading the output.
printf '#!/usr/bin/env bash\necho "stub selftest: red"\nexit 1\n' > "$FIX/scripts/selftest.sh"
rm -f "$FIX/.claude/state/last-gate-run"
out="$( cd "$FIX" && bash scripts/ci-local.sh 2>&1 )"; rc=$?
assert_eq "a failing first step fails the run" 1 "$rc"
assert_contains "and says which step failed" "selftest" "$out"
if [ -f "$FIX/.claude/state/last-gate-run" ]; then
  _bad "and does not run the steps after it" "gates.sh ran anyway: a stamp was written"
else
  _ok "and does not run the steps after it"
fi

# The failing step's own output has to survive. A wrapper that swallows it and
# prints its own verdict makes every failure a second command to reproduce.
assert_contains "the failing step's output is shown" "stub selftest: red" "$out"

# ---------------------------------------------------------------------------
describe "it says what it is about to judge, before it judges it"

# `check-boundaries.sh` judges the COMMIT, so a run started before committing
# returns a perfectly green verdict about the PREVIOUS commit - a right answer
# to a question nobody asked. I did that three times in one day while building
# this, and the information was not missing: a note already fired on a dirty
# tree, naming HEAD, and I read past it twice.
#
# Read past it for a reason worth fixing rather than remembering. The verdict
# line begins `ci-local:`, so that is what a reader greps - and the note did
# not, and only appeared when the tree happened to be dirty. The subject was
# discoverable only by reading the whole log, which is the one thing a summary
# line exists to avoid.
#
# So: the subject is announced FIRST, unconditionally, in the same shape as the
# verdict. One `grep '^ci-local:'` now returns what was judged and what the
# answer was, in that order.
SFIX="$(make_project_fixture)"
mkdir -p "$SFIX/.github/workflows"
cat > "$SFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - name: A step that passes
        run: printf 'stub: green\n'
YML
( cd "$SFIX" && git add -A >/dev/null 2>&1 \
    && git -c user.email=t@t -c user.name=t commit -qm "a workflow" >/dev/null 2>&1 )
sout="$( cd "$SFIX" && bash scripts/ci-local.sh 2>&1 )"
shead="$(printf '%s\n' "$sout" | grep '^[[]ci-local[]]' | head -1)"
ssha="$( cd "$SFIX" && git rev-parse --short=7 HEAD )"

# Matched on the SUBJECT's own wording, not merely on `^ci-local:` carrying the
# sha. The verdict line carries it too, and while it was the only such line an
# assertion written that way passed against a script that announced nothing -
# which is what the first draft of this did.
assert_contains "the first ci-local: line names the commit being judged" \
  "judging commit $ssha" "$shead"
# Before the steps, not after them: a subject printed at the end is a subject
# you meet once the decision is already made.
first_step="$(printf '%s\n' "$sout" | grep -n 'stub: green' | head -1 | cut -d: -f1)"
subject_at="$(printf '%s\n' "$sout" | grep -n '^[[]ci-local[]]' | head -1 | cut -d: -f1)"
if [ -n "$first_step" ] && [ -n "$subject_at" ] && [ "$subject_at" -lt "$first_step" ]; then
  _ok "and says it before running anything"
else
  _bad "and says it before running anything" \
    "subject at line ${subject_at:-none}, first step at ${first_step:-none}"
fi
# Two lines, not one: the subject and the verdict, both reachable by the grep a
# reader actually types.
assert_eq "so one grep returns both the subject and the verdict" 2 \
  "$(printf '%s\n' "$sout" | grep -c '^[[]ci-local[]]')"

# The dirty-tree note carries the prefix too, for the same reason: it is about
# what is being judged, and it was previously invisible to that grep.
printf 'uncommitted\n' >> "$SFIX/docs/notes.md"
sout="$( cd "$SFIX" && bash scripts/ci-local.sh 2>&1 )"
assert_contains "and a dirty tree says so under the same prefix" \
  "[ci-local] uncommitted changes" "$sout"

# THE COLLISION THAT MADE THE SUBJECT LINE NECESSARY IN THE FIRST PLACE.
#
# The script's report and a test suite's summary had the same shape. That is not
# a coincidence to be worked around: `selftest.sh` IS one of the steps, it runs
# this script's own suite, and that suite's summary line reads
# `ci-local: 26 passed, 0 failed`. So a reader grepping the script's prefix got
# the SUITE's verdict mixed in with the SCRIPT's - and a waiting loop written
# against `^ci-local:` matched the suite's line and reported a run finished that
# had barely started. The information was right; the name was shared.
#
# The script's own voice is `[ci-local]` now, which no `summary <name>` can
# produce. The step below prints the old shape deliberately.
cat > "$SFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - name: A step whose output looks like the report
        run: printf 'ci-local: 26 passed, 0 failed\n'
YML
( cd "$SFIX" && git add -A >/dev/null 2>&1 \
    && git -c user.email=t@t -c user.name=t commit -qm "a lookalike step" >/dev/null 2>&1 )
cout="$( cd "$SFIX" && bash scripts/ci-local.sh 2>&1 )"
assert_eq "a step that prints the old shape is not mistaken for the script" 2 \
  "$(printf '%s\n' "$cout" | grep -c '^[[]ci-local[]]')"
# And the step's output still reaches the terminal unaltered - the fix is to the
# script's own voice, not to what it shows you.
assert_contains "while its output is still shown in full" "ci-local: 26 passed, 0 failed" "$cout"
rm -rf "$SFIX"

# ---------------------------------------------------------------------------
describe "the branches that decide WHAT runs, and in WHICH order"

OFIX="$(make_project_fixture)"
mkdir -p "$OFIX/.github/workflows"

# Skipping is the honest answer for an expression this cannot resolve, and the
# two halves are separate claims: it must SAY so, and it must carry on with the
# steps it can run. Deleting the `continue` left both untested - the step would
# have been run with `${{ matrix.os }}` still in it, which is a command CI never
# ran.
cat > "$OFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/setup-${{ matrix.os }}.sh
      - run: bash scripts/gates.sh
YML
oerr="$( cd "$OFIX" && bash scripts/ci-local.sh --dry-run 2>&1 >/dev/null )"
oout="$( cd "$OFIX" && bash scripts/ci-local.sh --dry-run 2>/dev/null )"
assert_contains "an unresolvable expression is skipped OUT LOUD" "skipping a gates step" "$oerr"
assert_contains "and the note quotes what it could not resolve" 'matrix.os' "$oerr"
assert_contains "while the steps it CAN resolve still run" "bash scripts/gates.sh" "$oout"
case "$oout" in
  *'${{'*) _bad "and the unresolved step is not emitted" "it was: $oout" ;;
  *) _ok "and the unresolved step is not emitted" ;;
esac

# A folded scalar is the other block form. `run: >` joins its lines into one
# command; `run: |` keeps them separate. Narrowing the match to `|` alone left
# every assertion green and silently dropped every folded step a project wrote.
cat > "$OFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: >
          bash scripts/gates.sh
          --gate unit
YML
oout="$( cd "$OFIX" && bash scripts/ci-local.sh --dry-run 2>/dev/null )"
assert_contains "a folded scalar's body is emitted" "bash scripts/gates.sh" "$oout"
assert_contains "and so is its continuation" "--gate unit" "$oout"

# ORDER, not presence. gates.yml goes first because it carries the selftest and
# the fast checks, and there is no sense discovering a broken harness after a
# full build. Asserted by comparing the two line numbers rather than by grepping
# for gates.yml at all: the obvious mutation - dropping the line that emits it
# first - removes gates.yml from the list ENTIRELY, so a presence check would
# report the ordering broken for the wrong reason and pass a real reordering.
cat > "$OFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/selftest.sh
YML
cat > "$OFIX/.github/workflows/aaa-first-alphabetically.yml" <<'YML'
name: aaa
on: [pull_request]
jobs:
  aaa:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/check-boundaries.sh origin/main
YML
oout="$( cd "$OFIX" && bash scripts/ci-local.sh --dry-run 2>/dev/null )"
g_at="$(printf '%s\n' "$oout" | grep -n 'scripts/selftest.sh'        | head -1 | cut -d: -f1)"
b_at="$(printf '%s\n' "$oout" | grep -n 'scripts/check-boundaries.sh' | head -1 | cut -d: -f1)"
if [ -n "$g_at" ] && [ -n "$b_at" ] && [ "$g_at" -lt "$b_at" ]; then
  _ok "gates.yml runs first even when another workflow sorts before it"
else
  _bad "gates.yml runs first even when another workflow sorts before it" \
    "gates at line ${g_at:-none}, the other at ${b_at:-none}: $oout"
fi
rm -rf "$OFIX"

# ---------------------------------------------------------------------------
describe "HARNESS-079 AC-8: a gates.yml split into two jobs is replayed, both halves, in order"

# The split `gates.sh --skip` exists for: one slow gate in a job of its own.
# Nothing in ci-local.sh knows about jobs - it reads every `run:` line in file
# order - so this should already hold. The test is here so that it is a fact
# rather than a claim: a parser that learned to stop at the first job, or to
# keep one `scripts/gates.sh` step per file, would replay half of CI and call
# it green.
SFIX="$(make_project_fixture)"
mkdir -p "$SFIX/.github/workflows"
cat > "$SFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: windows-latest
    timeout-minutes: 75
    steps:
      - uses: actions/checkout@v5
      - name: Run gates, all but integration
        run: bash scripts/gates.sh --skip integration
  integration:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v5
      - name: Run the integration gate
        run: bash scripts/gates.sh --gate integration
YML
sout="$( cd "$SFIX" && bash scripts/ci-local.sh --dry-run 2>/dev/null )"; src=$?
assert_eq "AC-8: --dry-run over a two-job gates.yml exits 0" 0 "$src"
assert_eq "AC-8: the first job's step is printed, once" 1 \
  "$(printf '%s\n' "$sout" | grep -cxF -- 'bash scripts/gates.sh --skip integration')"
assert_eq "AC-8: the second job's step is printed, once" 1 \
  "$(printf '%s\n' "$sout" | grep -cxF -- 'bash scripts/gates.sh --gate integration')"
s_at="$(printf '%s\n' "$sout" | grep -nxF -- 'bash scripts/gates.sh --skip integration' | head -1 | cut -d: -f1)"
i_at="$(printf '%s\n' "$sout" | grep -nxF -- 'bash scripts/gates.sh --gate integration' | head -1 | cut -d: -f1)"
if [ -n "$s_at" ] && [ -n "$i_at" ] && [ "$s_at" -lt "$i_at" ]; then
  _ok "AC-8: in file order, the --skip job first"
else
  _bad "AC-8: in file order, the --skip job first" "--skip at line ${s_at:-none}, --gate at ${i_at:-none}: $sout"
fi
rm -rf "$SFIX"

# ---------------------------------------------------------------------------
describe "only workflows CI runs on a pull request"

# HARNESS-100 (ported from clean_calendar HARNESS-052). The script's claim is
# "what PR CI runs", and it read every *.yml. A deploy workflow - push to main,
# workflow_dispatch, plain-shell steps, the shape of upstream's own
# deploy.yml.template once renamed as its header says - would then be RUN from
# a developer's machine. So a workflow contributes steps only when its `on:`
# names `pull_request`.
#
# Each step touches its own marker, so the dry listing and the real run are
# checked against the same names. Matched as WHOLE lines, not substrings: the
# listing is one command per line, and `touch .m-both` floating inside a longer
# line is not a step being listed. Through awk over a here-string, never
# `printf | grep -q`, which a pipefail SIGPIPE can turn into a false miss.
has_line() { # <exact line> <haystack>
  awk 'BEGIN { n = ARGV[1]; ARGV[1] = "" } $0 == n { h = 1 } END { exit !h }' "$1" <<<"$2"
}
has_text() { # <substring> <haystack>
  awk 'BEGIN { n = ARGV[1]; ARGV[1] = "" } index($0, n) { h = 1 } END { exit !h }' "$1" <<<"$2"
}

TFIX="$(make_project_fixture)"
mkdir -p "$TFIX/.github/workflows"
# The real gates.yml's shape: a block mapping, pull_request among other events.
cat > "$TFIX/.github/workflows/gates.yml" <<'YML'
name: gates
on:
  pull_request:
  # a comment between the events
  schedule:
    - cron: '0 6 * * 1'
  workflow_dispatch:
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: touch .m-gates
YML
# deploy.yml.template's shape: push to main and a manual trigger, nothing else.
cat > "$TFIX/.github/workflows/deploy.yml" <<'YML'
name: deploy
on:
  push:
    branches: [main]
  workflow_dispatch:
jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: production
    steps:
      - run: touch .m-deploy
YML
cat > "$TFIX/.github/workflows/both.yml" <<'YML'
name: both
on: [push, pull_request]
jobs:
  both:
    runs-on: ubuntu-latest
    steps:
      - run: touch .m-both
YML
cat > "$TFIX/.github/workflows/bare.yml" <<'YML'
name: bare
on: pull_request
jobs:
  bare:
    runs-on: ubuntu-latest
    steps:
      - run: touch .m-bare
YML
# The negative control for a filter that greps the file for the word: every
# mention of pull_request here is outside `on:`.
cat > "$TFIX/.github/workflows/release.yml" <<'YML'
name: release
# Not run on pull_request: releases happen from main only.
on:
  push:
    branches: [main]
jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - name: Only when not a pull_request
        if: github.event_name != 'pull_request'
        run: touch .m-release
YML
# The negative control for a filter that matches pull_request as a PREFIX.
# pull_request_target runs the BASE branch's code, so it is not what this PR
# runs. Two files, because the inline and the block spellings are read by
# different branches of a filter and each can be wrong on its own.
cat > "$TFIX/.github/workflows/target.yml" <<'YML'
name: target
on: [pull_request_target]
jobs:
  target:
    runs-on: ubuntu-latest
    steps:
      - run: touch .m-target
YML
cat > "$TFIX/.github/workflows/target-block.yml" <<'YML'
name: target-block
on:
  pull_request_target:
jobs:
  targetblock:
    runs-on: ubuntu-latest
    steps:
      - run: touch .m-targetblock
YML
# R-1: a block SEQUENCE under `on:` written in column 0. Valid YAML, accepted
# by GitHub, and the unindented layout of the `- pull_request` shape the filter
# already reads - so a filter that ends the block at the first column-0 line
# drops this workflow and the run still reports green.
cat > "$TFIX/.github/workflows/compact.yml" <<'YML'
name: compact
on:
- pull_request
- workflow_dispatch
jobs:
  compact:
    runs-on: ubuntu-latest
    steps:
    - run: touch .m-compact
YML
# Its negative control: the same layout holding only `- push`, then `jobs:`
# whose own column-0 sequence mentions pull_request (the shape the diff review
# measured; a parsing control, not a runnable workflow). A filter that never
# lets a column-0 line end the block reads past `jobs:` as part of `on:` and
# lists it. The mention has to be in column 0: an indented one is skipped by
# the first-indentation rule whatever ends the block, so it would control
# nothing.
cat > "$TFIX/.github/workflows/compact-push.yml" <<'YML'
name: compact-push
on:
- push
jobs:
- pull_request
- run: touch .m-compact-push
YML

tout="$( cd "$TFIX" && bash scripts/ci-local.sh --dry-run 2>/dev/null )"
terr="$( cd "$TFIX" && bash scripts/ci-local.sh --dry-run 2>&1 >/dev/null )"

# AC-1
if has_line "touch .m-gates" "$tout"; then _ok "AC-1: a block on: with pull_request among other events is listed"
else _bad "AC-1: a block on: with pull_request among other events is listed" "stdout: $tout"; fi
if has_text "m-deploy" "$tout"; then _bad "AC-1: a push-only workflow's step is not listed" "stdout: $tout"
else _ok "AC-1: a push-only workflow's step is not listed"; fi
# AC-3
if has_line "touch .m-both" "$tout"; then _ok "AC-3: on: [push, pull_request] is listed"
else _bad "AC-3: on: [push, pull_request] is listed" "stdout: $tout"; fi
# AC-4
if has_line "touch .m-bare" "$tout"; then _ok "AC-4: a bare on: pull_request is listed"
else _bad "AC-4: a bare on: pull_request is listed" "stdout: $tout"; fi
# AC-5
if has_text "m-release" "$tout"; then _bad "AC-5: pull_request mentioned outside on: does not count" "stdout: $tout"
else _ok "AC-5: pull_request mentioned outside on: does not count"; fi
# AC-6
if has_line "note: not running deploy.yml: it does not trigger on pull_request" "$terr"; then
  _ok "AC-6: an excluded workflow is named on stderr"
else _bad "AC-6: an excluded workflow is named on stderr" "stderr: $terr"; fi
if has_line "note: not running release.yml: it does not trigger on pull_request" "$terr"; then
  _ok "AC-6: so is the one that only mentions pull_request"
else _bad "AC-6: so is the one that only mentions pull_request" "stderr: $terr"; fi
if has_text "not running gates.yml" "$terr"; then _bad "AC-6: an included workflow is not reported excluded" "stderr: $terr"
else _ok "AC-6: an included workflow is not reported excluded"; fi
# AC-8
if has_line "touch .m-target" "$tout"; then _bad "AC-8: on: [pull_request_target] is not listed" "stdout: $tout"
else _ok "AC-8: on: [pull_request_target] is not listed"; fi
if has_line "touch .m-targetblock" "$tout"; then _bad "AC-8: a block on: holding only pull_request_target: is not listed" "stdout: $tout"
else _ok "AC-8: a block on: holding only pull_request_target: is not listed"; fi
if has_line "note: not running target.yml: it does not trigger on pull_request" "$terr"; then
  _ok "AC-8: the inline pull_request_target workflow is named on stderr"
else _bad "AC-8: the inline pull_request_target workflow is named on stderr" "stderr: $terr"; fi
if has_line "note: not running target-block.yml: it does not trigger on pull_request" "$terr"; then
  _ok "AC-8: the block pull_request_target workflow is named on stderr"
else _bad "AC-8: the block pull_request_target workflow is named on stderr" "stderr: $terr"; fi
# R-1: the column-0 block sequence
if has_line "touch .m-compact" "$tout"; then _ok "R-1: an on: sequence written in column 0 holding - pull_request is listed"
else _bad "R-1: an on: sequence written in column 0 holding - pull_request is listed" "stdout: $tout"; fi
if has_text "not running compact.yml" "$terr"; then _bad "R-1: the column-0 pull_request workflow is not reported excluded" "stderr: $terr"
else _ok "R-1: the column-0 pull_request workflow is not reported excluded"; fi
if has_line "touch .m-compact-push" "$tout"; then _bad "R-1: a column-0 on: sequence holding only - push is not listed, though jobs: mentions pull_request" "stdout: $tout"
else _ok "R-1: a column-0 on: sequence holding only - push is not listed, though jobs: mentions pull_request"; fi
if has_line "note: not running compact-push.yml: it does not trigger on pull_request" "$terr"; then
  _ok "R-1: the column-0 push-only workflow is named on stderr"
else _bad "R-1: the column-0 push-only workflow is named on stderr" "stderr: $terr"; fi

# AC-2: a real run. The positive marker is the control that the run happened
# at all - without it, "no deploy marker" is equally true of a run that
# executed nothing.
rm -f "$TFIX"/.m-*
rout="$( cd "$TFIX" && bash scripts/ci-local.sh 2>&1 )"; rrc=$?
assert_eq "AC-2: the real run succeeds" 0 "$rrc"
if [ -f "$TFIX/.m-gates" ]; then _ok "AC-2: the pull_request workflow's step ran"
else _bad "AC-2: the pull_request workflow's step ran" "no .m-gates; output: $rout"; fi
if [ -f "$TFIX/.m-deploy" ]; then _bad "AC-2: the push-only workflow's step did not run" "a .m-deploy marker was written"
else _ok "AC-2: the push-only workflow's step did not run"; fi
if has_line "note: not running deploy.yml: it does not trigger on pull_request" "$rout"; then
  _ok "AC-6: a real run names the excluded workflow too"
else _bad "AC-6: a real run names the excluded workflow too" "output: $rout"; fi

# ---------------------------------------------------------------------------
# HARNESS-166. A third workflow, .github/workflows/selftest-windows.yml, runs
# the changed suites on windows-latest (Contract C-1), and carries the marker
# that keeps it out of the local replay (C-5).
#
# What is read from THIS repository's files goes through left_pin, one
# assertion each: a refresh ships no workflow, and a consumer's are its own.
# The controls run on files this suite writes, on every reading.
LEFT_SINCE_SELFTEST_WINDOWS="HARNESS-166"
H166_WF="$REPO_ROOT/.github/workflows/selftest-windows.yml"
H166_R="$(left_reading "$REPO_ROOT" "$LEFT_SINCE_SELFTEST_WINDOWS")"
H166_MARK='# ci-local: not replayed (a subset of the gates.yml self-test, on another OS)'
H166_RUN='if [ -z "${GITHUB_BASE_REF:-}" ]; then bash scripts/selftest.sh; elif bash scripts/selftest-needed.sh "origin/$GITHUB_BASE_REF"; then bash scripts/selftest.sh --changed "origin/$GITHUB_BASE_REF"; else [ "$?" = 1 ]; fi'
H166_W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$FIX" "${TFIX:?}" "${H166_W:?}"' EXIT

# h166_conc <gates.yml>   The body of its `concurrency:` block, renamed for the
# Windows job.
h166_conc() {
  [ -f "$1" ] || return 0
  awk '/^concurrency:/ { on = 1; next } /^[^ ]/ { on = 0 } on { gsub(/gates-/, "selftest-windows-"); print }' "$1"
}

# h166_shape <workflow> <concurrency body>   C-1's shape check: one line per
# deviation, nothing for a file that has the shape. Comment lines and blank
# lines count for nothing after line 1. A block is reported as its lines
# joined by `|`, indentation kept, because in YAML the indentation is content.
h166_shape() {
  [ -f "$1" ] || { printf 'no such file\n'; return 0; }
  MARK="$H166_MARK" CONC="$2" RUN="$H166_RUN" awk '
    function chk(what, want, got) { if (got != want) print what ": " (got == "" ? "(nothing)" : got) }
    function top(key,   i, on, c, s) {
      for (i = 1; i <= n; i++) {
        if (I[i] == 0) { on = (T[i] == key ":"); c += on; if (!on && index(T[i], key ":") == 1) return T[i]; continue }
        if (on) s = s (s == "" ? "" : "|") R[i]
      }
      return c > 1 ? "written " c " times" : s
    }
    NR == 1 { chk("marker", ENVIRON["MARK"], $0) }
    /^[[:space:]]*(#|$)/ { next }
    {
      t = $0; sub(/^ */, "", t); n++; R[n] = $0; T[n] = t; I[n] = length($0) - length(t)
      if (t ~ /^["\047]?(paths|branches)(-ignore)?["\047]?[ ]*:/) print "filter: " t
      if (t ~ /^(- )?["\047]?continue-on-error/) print "failure let through: " t
    }
    END {
      chk("on", "  pull_request:|  workflow_dispatch:", top("on"))
      chk("permissions", "  contents: read", top("permissions"))
      conc = ENVIRON["CONC"]; gsub(/\n/, "|", conc)
      chk("concurrency", conc, top("concurrency"))

      for (i = 1; i <= n; i++) {
        if (I[i] == 0) { injobs = (T[i] == "jobs:"); instep = 0; continue }
        if (!injobs) continue
        if (I[i] == 2) { jobs = jobs (jobs == "" ? "" : "|") T[i]; instep = 0; continue }
        if (R[i] == "    steps:") { instep = 1; continue }
        if (I[i] == 4) instep = 0
        if (!instep) { head = head (head == "" ? "" : "|") R[i]; continue }
        if (I[i] == 6) s++
        K[i] = s; S[s] = S[s] (S[s] == "" ? "" : "|") R[i]
        v = T[i]; sub(/^- /, "", v)
        if (v == N1) p1 = s
        if (v == N2) p2 = s
        if (v == N3) p3 = s
        if (v == N1 || v == N2 || v == N3) names = names (names == "" ? "" : "|") v
      }
      chk("jobs", "selftest-windows:", jobs)
      chk("job", "    if: github.event.repository.private == false|    runs-on: windows-latest|    timeout-minutes: 150|    defaults:|      run:|        shell: bash", head)

      for (i = 1; i <= n; i++) if (T[i] ~ /^(- )?uses:/) {
        u++; chk("uses", "      - uses: actions/checkout@v5|        with:|          fetch-depth: 0", K[i] ? S[K[i]] : R[i])
      }
      if (!u) print "uses: (nothing)"
      chk("steps", N1 "|" N2 "|" N3, names)

      # The install step, up to the next of the three.
      for (i = 1; i <= n; i++) if (p1 && K[i] >= p1 && (!p2 || K[i] < p2) && T[i] ~ /^curl / && match(T[i], / -o [^ ]+/)) {
        c = i; tok = substr(T[i], RSTART + 4, RLENGTH - 4); break
      }
      if (!c) print "install: no curl line with -o"
      else {
        chk("line after curl", "bash scripts/doctor.sh --verify-sha256 " tok, T[c + 1])
        base = tok; gsub(/"/, "", base); sub(/.*[\/\\]/, "", base)
        for (i = 1; i <= n; i++) if (K[i] >= p1 && (!p2 || K[i] < p2) && index(T[i], base)) {
          if (i < c) print "touched before the download: " T[i]
          if (i > c + 1) runs = 1
        }
        if (!runs) print "install: nothing runs " base " after it is verified"
      }

      for (i = 1; i <= n; i++) if (p2 && K[i] == p2) {
        if (T[i] == "bash scripts/doctor.sh --git-bash") gb = 1
        if (I[i] == 8) keys = keys (keys == "" ? "" : "|") T[i]
      }
      if (!gb) print "shell step: no line bash scripts/doctor.sh --git-bash"
      chk("shell step keys", "run: |", keys)
      chk("self-test step", "      - " N3 "|        env:|          SELFTEST_JOBS: 4|        run: " ENVIRON["RUN"], p3 ? S[p3] : "")
    }' N1="name: Install the recorded Git for Windows" N2="name: The shell is the recorded one" \
       N3="name: Harness self-test, the suites this change can break" "$1"
}

# h166_marked <workflows dir>   The workflows whose first line is C-5's marker,
# in name order, on one line.
h166_marked() {
  local f l got=""
  for f in "$1"/*.yml; do
    [ -f "$f" ] || continue
    l=""; IFS= read -r l < "$f"
    case "${l%$'\r'}" in '# ci-local: not replayed ('?*')') got="$got ${f##*/}" ;; esac
  done
  printf '%s' "${got# }"
}

describe "HARNESS-166 AC-1: the Windows job has exactly C-1's shape"

left_pin "$H166_R" "HARNESS-166 AC-1: selftest-windows.yml deviates from C-1 nowhere" \
  "" "$(h166_shape "$H166_WF" "$(h166_conc "$REPO_ROOT/.github/workflows/gates.yml")")"

# C-1's text, written here, so the check is seen to pass on the shape and to
# name each departure from it on a tree that has no such workflow.
H166_CONC='  group: selftest-windows-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: ${{ github.event_name == '"'pull_request'"' }}'
cat > "$H166_W/c1.yml" <<'YML'
# ci-local: not replayed (a subset of the gates.yml self-test, on another OS)
name: selftest-windows
# A comment may stand anywhere after line 1.
on:
  pull_request:
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  group: selftest-windows-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  selftest-windows:
    if: github.event.repository.private == false
    runs-on: windows-latest
    timeout-minutes: 150
    defaults:
      run:
        shell: bash
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0
      - name: Install the recorded Git for Windows
        run: |
          curl -fsSL --retry 3 -o "$RUNNER_TEMP/recorded-git.exe" https://example.invalid/recorded-git-2.7z.exe
          bash scripts/doctor.sh --verify-sha256 "$RUNNER_TEMP/recorded-git.exe"
          "$RUNNER_TEMP/recorded-git.exe" -o"$(cygpath -w "$RUNNER_TEMP/recorded-git")" -y
          cygpath -w "$RUNNER_TEMP/recorded-git/cmd" >> "$GITHUB_PATH"
          cygpath -w "$RUNNER_TEMP/recorded-git/bin" >> "$GITHUB_PATH"
      - name: The shell is the recorded one
        run: |
          command -v bash git; uname -s; git config --show-origin --get core.autocrlf || true
          bash scripts/doctor.sh --git-bash
      - name: Harness self-test, the suites this change can break
        env:
          SELFTEST_JOBS: 4
        run: if [ -z "${GITHUB_BASE_REF:-}" ]; then bash scripts/selftest.sh; elif bash scripts/selftest-needed.sh "origin/$GITHUB_BASE_REF"; then bash scripts/selftest.sh --changed "origin/$GITHUB_BASE_REF"; else [ "$?" = 1 ]; fi
YML
# h166_departs <what> <sed expression> <what the check says>
h166_departs() {
  sed -E "$2" "$H166_W/c1.yml" > "$H166_W/copy.yml"
  assert_eq "HARNESS-166 AC-1 control: $1" "$3" "$(h166_shape "$H166_W/copy.yml" "$H166_CONC")"
}
H166_ST='      - name: Harness self-test, the suites this change can break|        env:|          SELFTEST_JOBS: 4|        run: '
h166_departs "C-1's own text deviates nowhere" '' ''
h166_departs "--ci in place of --changed is named" 's/--changed/--ci/' \
  "self-test step: $H166_ST${H166_RUN/--changed/--ci}"
h166_departs "a paths: filter is named" $'s/^  pull_request:$/&\\\n    paths:/' \
  'filter: paths:
on:   pull_request:|    paths:|  workflow_dispatch:'
h166_departs "any status of selftest-needed.sh let through is named" 's/ else \[ .* \]; fi$/ fi/' \
  "self-test step: $H166_ST${H166_RUN/ else*/ fi}"
h166_departs "a missing marker is named" 1d 'marker: name: selftest-windows'
h166_departs "another trigger is named" 's/^  workflow_dispatch:$/  push:/' 'on:   pull_request:|  push:'
h166_departs "a wider token is named" 's/^  contents: read$/  contents: write/' 'permissions:   contents: write'
h166_departs "another concurrency group is named" 's/^  group: selftest-windows-/  group: gates-/' \
  'concurrency:   group: gates-${{ github.event.pull_request.number || github.ref }}|  cancel-in-progress: ${{ github.event_name == '"'pull_request'"' }}'
h166_departs "a job that also runs on a private repository is named" '/^    if: /d' \
  'job:     runs-on: windows-latest|    timeout-minutes: 150|    defaults:|      run:|        shell: bash'
h166_departs "a shallow checkout is named" '/fetch-depth/d' 'uses:       - uses: actions/checkout@v5|        with:'
h166_departs "a verify line whose failure is swallowed is named" 's/^( *bash .*--verify-sha256 .*)$/\1 || true/' \
  'line after curl: bash scripts/doctor.sh --verify-sha256 "$RUNNER_TEMP/recorded-git.exe" || true'
h166_departs "a download run before it is verified is named" $'s/^( *)bash .*--verify-sha256 (.*)$/\\1\\2 -y\\\n&/' \
  'line after curl: "$RUNNER_TEMP/recorded-git.exe" -y'
h166_departs "a job that never checks its shell is named" '/--git-bash/d' \
  'shell step: no line bash scripts/doctor.sh --git-bash'
h166_departs "a self-test step whose failure does not count is named" $'s/^        env:$/        continue-on-error: true\\\n&/' \
  "failure let through: continue-on-error: true
self-test step: ${H166_ST/|        env:/|        continue-on-error: true|        env:}$H166_RUN"

describe "HARNESS-166 AC-1: the self-test line, run as Actions runs it against stubs of the two scripts"

mkdir -p "$H166_W/stubs/scripts"
cat > "$H166_W/stubs/scripts/selftest-needed.sh" <<'EOF'
printf ' [selftest-needed.sh%s]' "${*:+ $*}" >> ran
exit "$H166_NEEDED"
EOF
cat > "$H166_W/stubs/scripts/selftest.sh" <<'EOF'
printf ' [selftest.sh%s]' "${*:+ $*}" >> ran
exit "$H166_SELF"
EOF
H166_LINE=""
[ ! -f "$H166_WF" ] || H166_LINE="$(awk '
  $0 == "      - name: Harness self-test, the suites this change can break" { on = 1; next }
  /^      - / { on = 0 }
  on && /^        run: / { sub(/^        run: /, ""); print; exit }' "$H166_WF")"
# h166_row <what> <GITHUB_BASE_REF> <needed exits> <selftest exits> <want>
h166_row() {
  local rc
  : > "$H166_W/stubs/ran"
  ( cd "$H166_W/stubs" && GITHUB_BASE_REF="$2" H166_NEEDED="$3" H166_SELF="$4" \
      bash --noprofile --norc -e -o pipefail -c "$H166_LINE" ) >/dev/null 2>&1; rc=$?
  left_pin "$H166_R" "HARNESS-166 AC-1: $1" "$5" "exit $rc, ran$(cat "$H166_W/stubs/ran")"
}
h166_row "no base ref: every suite" "" 99 0 "exit 0, ran [selftest.sh]"
h166_row "run: the changed suites against the base, and a pass passes" main 0 0 \
  "exit 0, ran [selftest-needed.sh origin/main] [selftest.sh --changed origin/main]"
h166_row "run: a failing suite fails the step" main 0 1 \
  "exit 1, ran [selftest-needed.sh origin/main] [selftest.sh --changed origin/main]"
h166_row "skip: the step passes and no suite runs" main 1 99 "exit 0, ran [selftest-needed.sh origin/main]"
h166_row "a usage error (2) fails the step and no suite runs" main 2 99 "exit 1, ran [selftest-needed.sh origin/main]"
h166_row "a killed selftest-needed.sh (141) fails the step and no suite runs" main 141 99 \
  "exit 1, ran [selftest-needed.sh origin/main]"

describe "HARNESS-166 AC-5: a workflow whose first line is the marker is not replayed"

left_pin "$H166_R" "HARNESS-166 AC-5: the workflows whose first line is the marker are exactly selftest-windows.yml" \
  "selftest-windows.yml" "$(h166_marked "$REPO_ROOT/.github/workflows")"
# Derived from the two files by name, as at the top of this suite, so a step
# that arrives from anywhere else is a difference. The base is given, so
# nothing is fetched.
H166_WANT="$(grep -hE '^[[:space:]]*(-[[:space:]]+)?run:' "$WF"/gates.yml "$WF"/boundaries.yml 2>/dev/null \
  | sed -E -e 's/^[[:space:]]*(-[[:space:]]+)?run:[[:space:]]*//' -e 's/\$\{\{ github\.base_ref \}\}/main/g')"
H166_GOT="$(bash "$SCRIPT" --dry-run origin/main 2>"$H166_W/err")"
left_pin "$H166_R" "HARNESS-166 AC-5: ci-local.sh --dry-run prints exactly the steps of gates.yml then boundaries.yml, and the note for the marked one" \
  "$H166_WANT
note: not running selftest-windows.yml: not replayed (a subset of the gates.yml self-test, on another OS)" \
  "$H166_GOT
$(cat "$H166_W/err")"

# The rule on a fixture, every spelling in one run: TFIX's workflows are
# replaced. h166_wf <name> <line 1> [<line after name:>] [<on>]   A workflow
# whose step is `touch .m-<name>`; an empty line is not written.
H166_D="${TFIX:?}/.github/workflows"
rm -f "${H166_D:?}"/*.yml
h166_wf() {
  { [ -z "$2" ] || printf '%s\n' "$2"
    printf 'name: %s\n' "$1"
    [ -z "${3:-}" ] || printf '%s\n' "$3"
    printf 'on: %s\njobs:\n  j:\n    runs-on: ubuntu-latest\n    steps:\n      - run: touch .m-%s\n' "${4:-pull_request}" "$1"
  } > "$H166_D/$1.yml"
}
h166_wf gates ""
h166_wf m-crlf $'# ci-local: not replayed (why)\r'
h166_wf m-paren '# ci-local: not replayed (why (and how))'
h166_wf m-plain '# ci-local: not replayed (why)'
h166_wf m-push '# ci-local: not replayed (why)' '' push
h166_wf n-after '# ci-local: not replayed (why), for now'
h166_wf n-bare '# ci-local: not replayed'
h166_wf n-deleted ""
h166_wf n-empty '# ci-local: not replayed ()'
h166_wf n-indent ' # ci-local: not replayed (why)'
h166_wf n-line2 "" '# ci-local: not replayed (why)'
# h166_dry   $h166_out and $h166_err of a dry run in the fixture.
h166_dry() {
  h166_out="$( cd "$TFIX" && bash scripts/ci-local.sh --dry-run origin/main 2>"$H166_W/err" )"
  h166_err="$(cat "$H166_W/err")"
}
h166_dry
assert_eq "HARNESS-166 AC-5: the marked workflows' steps are not listed; with the marker deleted, on line 2, or not exactly it, they are" \
  "touch .m-gates
touch .m-n-after
touch .m-n-bare
touch .m-n-deleted
touch .m-n-empty
touch .m-n-indent
touch .m-n-line2" "$h166_out"
assert_eq "HARNESS-166 AC-5: each marked workflow is named on stderr with its reason, before its triggers are read, and nothing else is" \
  "note: not running m-crlf.yml: not replayed (why)
note: not running m-paren.yml: not replayed (why (and how))
note: not running m-plain.yml: not replayed (why)
note: not running m-push.yml: not replayed (why)" "$h166_err"
# The marked-set check above, on a copy of gates.yml that carries the marker:
# this suite names it, and the script drops the same set.
h166_wf gates '# ci-local: not replayed (why)'
h166_dry
assert_eq "HARNESS-166 AC-5 control: the marker on a copy of gates.yml: the marked-set check names it, and ci-local.sh drops the same files" \
  "gates.yml m-crlf.yml m-paren.yml m-plain.yml m-push.yml
gates.yml m-crlf.yml m-paren.yml m-plain.yml m-push.yml" \
  "$(h166_marked "$H166_D")
$(awk '/: not replayed \(/ { sub(/^note: not running /, ""); sub(/:.*/, ""); s = s (s == "" ? "" : " ") $0 } END { print s }' <<<"$h166_err")"
rm -rf "${TFIX:?}" "${H166_W:?}"

summary "ci-local"
