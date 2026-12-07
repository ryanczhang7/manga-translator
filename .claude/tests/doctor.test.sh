#!/usr/bin/env bash
# Tests for scripts/doctor.sh - specifically the discovery checks, which are
# the answer to a gate whose scope collapsed to nothing without anyone noticing.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_project_fixture)"
trap 'rm -rf "$FIX"' EXIT

doctor() { ( cd "$FIX" && bash scripts/doctor.sh 2>&1 ); }

# run_doctor sets BOTH $out and $rc. The CI block below counts into `missing`,
# which is doctor's EXIT STATUS and the only part of it a caller can act on -
# a script, a setup step, a person typing `&&`. Deleting that one line left the
# block printing its complaint and doctor exiting 0, and every assertion here
# stayed green, because all of them read the text. A check whose verdict no
# caller can observe is the exact shape this block was added to detect, and it
# had arrived in the detector.
run_doctor() { out="$( cd "$FIX" && bash scripts/doctor.sh 2>&1 )"; rc=$?; }

describe "discovery: the runner is asked what it can see"

write_conf "$FIX" <<'EOF'
gate      | unit     | required | . | printf 'Tests  1 passed (1)\n'
evidence  | unit     | Tests +[1-9][0-9]* passed
discovery | platform | . | printf 'src/platform/gl.test.ts\n' | grep -q "src/platform/"
EOF
out="$(doctor)"
assert_contains "a directory the runner can see" "ok       platform     discovered" "$out"

write_conf "$FIX" <<'EOF'
gate      | unit     | required | . | printf 'Tests  1 passed (1)\n'
evidence  | unit     | Tests +[1-9][0-9]* passed
discovery | platform | . | printf 'src/ui/app.test.ts\n' | grep -q "src/platform/"
EOF
out="$(doctor)"
assert_contains "a directory it cannot" "MISSING  platform" "$out"
assert_contains "says what that costs"  "committed and never run" "$out"


# ---------------------------------------------------------------------------
describe "discovery survives a consumer that stops reading"

# Reported from a consuming project: doctor said "e2e: nothing discovered" on a
# tree where everything was discovered. The line was
#
#   pnpm exec vitest list --project ui | grep -q "src/ui/"
#
# `grep -q` exits on its FIRST match. The producer is still writing, gets
# SIGPIPE, and dies with 141 - and doctor runs the command under `pipefail`, so
# the pipeline's status is the producer's corpse rather than grep's success.
#
# The harness taught this exact shape in six places: project.conf's template,
# the quality-gates skill, and the godot, node-typescript and python-uv
# profiles. Every project that copied one got discovery lines that report
# nothing-discovered at random, on a check whose entire job is noticing when a
# gate's scope has collapsed to nothing. The wrong lesson from a spurious
# "nothing discovered" is to delete the line.
#
# The suite could not see it because every fixture here pipes ONE LINE into
# grep: the producer finishes before grep exits, so there is no signal to
# receive. The size of the producer is the whole variable, so this one is big.
write_conf "$FIX" <<'EOF'
gate      | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence  | unit | Tests +[1-9][0-9]* passed
discovery | wide | . | seq 1 200000 | grep -q "^5$"
EOF
out="$(doctor)"
assert_contains "a large producer piped into grep -q still counts as discovered" \
  "ok       wide         discovered" "$out"

# And the check still has teeth: a command that genuinely finds nothing is still
# reported. Fixing the false negative must not turn discovery into a formality.
write_conf "$FIX" <<'EOF'
gate      | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence  | unit | Tests +[1-9][0-9]* passed
discovery | none | . | seq 1 200000 | grep -q "^NOTHING$"
EOF
out="$(doctor)"
assert_contains "a genuinely empty discovery is still MISSING" "MISSING  none" "$out"
describe "discovery: nothing declared is reported, not skipped silently"

write_conf "$FIX" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF
out="$(doctor)"
assert_contains "the section still appears" "none declared" "$out"


describe "the harness says which version it is"

# A vendored copy cannot be dated from the outside: it has the consuming
# project's git history, not this one's. Two field reports in a row arrived
# reporting defects that had been fixed upstream for weeks, and neither could
# say which harness it had measured - so every finding had to be re-verified by
# hand before it could be called already-fixed. The stamp is what makes
# "already fixed in 2026-09-11" a comparison instead of an afternoon.
out="$(doctor)"
assert_contains "doctor prints the harness version" "harness ver" "$out"
# HARNESS-116 (AC-4): "the one in the file" is the FIXTURE's file. The fixture
# carries a stamp of its own, `1 (2000-01-01)`, which no real release can be,
# so matching it on the `harness ver` row shows that doctor.sh reads the tree
# it runs in. Before HARNESS-116 the fixture held a copy of the real file and
# this compared doctor's output with the real stamp - which passed on an empty
# needle when the real file was unstamped (PLANNED, run B). The real stamp is
# read exactly as before, and an empty one fails here rather than matching
# everything below.
h116_real="$(grep -vE '^[[:space:]]*#|^[[:space:]]*$' "$REPO_ROOT/.claude/harness/VERSION" | head -1)"
case "$h116_real" in
  '') _bad "HARNESS-116 AC-4: the real stamp is not empty" "got an empty first line from $REPO_ROOT/.claude/harness/VERSION" ;;
  *) _ok "HARNESS-116 AC-4: the real stamp is not empty" ;;
esac
assert_eq "and it is the one in the file" \
  "  ok       harness ver  1 (2000-01-01)" "$(printf '%s\n' "$out" | grep 'harness ver')"
assert_not_contains "HARNESS-116 AC-4: and the real stamp appears nowhere in doctor's output" \
  "${h116_real:-<the real stamp was empty>}" "$out"

# Absent, it says so rather than printing an empty field. A blank where a
# version should be reads as "no version", which is the one thing it must not
# be confused with - an unstamped copy is an OLD copy, from before stamping.
mv "$FIX/.claude/harness/VERSION" "$FIX/.claude/harness/VERSION.hidden" 2>/dev/null
out="$(doctor)"
assert_contains "an unstamped copy is named as one" "unstamped" "$out"
mv "$FIX/.claude/harness/VERSION.hidden" "$FIX/.claude/harness/VERSION" 2>/dev/null

# ---------------------------------------------------------------------------
describe "CI is asked whether it runs the harness's own checks"

# The gap this closes. `.github/workflows/**` is PROJECT-owned, so a refresh
# never touches it - correctly, since a project adds its toolchain setup there.
# The consequence nobody accounted for is that the template's workflow and the
# project's diverge from the moment of bootstrap, with nothing comparing them.
#
# It is not hypothetical. A real project's gates.yml ran `gates.sh` but not
# `selftest.sh` and not `gates.sh --audit`, so the harness's own tests had never
# executed in its CI - which is how a re-vendor there went green with two suites
# failing. The project could not have noticed: the suite that would have told it
# is the suite its CI does not run.
#
# doctor is the right home rather than the selftest, for exactly that reason: a
# check that only runs inside the thing that is not running cannot report it.
mkdir -p "$FIX/.github/workflows"
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: pnpm install --frozen-lockfile
      - run: bash scripts/gates.sh
YML
run_doctor
assert_contains "a workflow that never runs the harness tests is named" "selftest.sh" "$out"
assert_contains "and says what it costs" "never run" "$out"
# THE HALF A CALLER CAN ACT ON. Everything else in this block is a string.
assert_eq "and doctor exits non-zero, not merely complains" 1 "$rc"

# The want-list is three entries and each has to be its own. Dropping `gates.sh`
# from it left every assertion here green: the two below it were still missing,
# so the block still complained, still counted, still exited 1 - and the gate
# runner had quietly stopped being required.
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/selftest.sh
      - run: bash scripts/check-boundaries.sh origin/main
YML
run_doctor
assert_contains "a workflow missing only gates.sh is still incomplete" "gates.sh" "$out"
assert_eq "and still exits non-zero" 1 "$rc"

# MENTIONING is not RUNNING. The match is `scripts/<name>` rather than the bare
# name for this reason: weakened to a substring, a workflow that merely names
# selftest.sh in a comment - or in a job title, or in an `echo` - satisfies a
# check about whether CI executes it.
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      # TODO: wire up selftest.sh and check-boundaries.sh here
      - name: notes about gates.sh
        run: echo "we should run selftest.sh one day"
      - run: bash scripts/gates.sh
YML
run_doctor
assert_contains "a workflow that only MENTIONS the scripts is still missing them" \
  "no workflow runs scripts/selftest.sh" "$out"
assert_eq "and exits non-zero on the mention" 1 "$rc"

# The boundaries half too: gates.sh judges the code, check-boundaries.sh judges
# the commit, and CI running only the first is the state that let a story reach
# main with a phase the lock would have refused.
assert_contains "and the commit-level check" "check-boundaries.sh" "$out"

# Satisfied by ANY workflow file, because splitting them across jobs is a
# legitimate layout and this must not dictate one.
cat > "$FIX/.github/workflows/boundaries.yml" <<'YML'
name: boundaries
on: [pull_request]
jobs:
  boundaries:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/check-boundaries.sh origin/main
YML
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: pnpm install --frozen-lockfile
      - run: bash scripts/selftest.sh
      - run: bash scripts/gates.sh
YML
run_doctor
# check-sigpipe.sh joined the want-list in release 36 and check-grep-count.sh in
# 37, and HARNESS-073 took them out again. Not because the guards stopped
# mattering: because the self-test now carries their verdict. sigpipe.test.sh
# (C-3) and grep-count.test.sh (AC-4) run each guard over the whole checkout and
# assert zero findings, so a workflow that runs scripts/selftest.sh already fails
# on any finding the guard step would have failed on - and selftest.sh is on the
# want-list. Asking for the guard steps as well was the same check twice, one
# level up. So this three-script set, with neither guard, is COMPLETE.
#
# The ok line is pinned whole and anchored: a substring would also be satisfied
# by the old wording's longer line, or by any later line that appends to it.
ci_ok_line='  ok       ci           runs the self-test, the gates and the boundaries check'
exact_lines() { printf '%s\n' "$2" | awk -v l="$1" '$0 == l { n++ } END { print n+0 }'; }
assert_eq "the self-test, the gates and the boundaries check, with neither guard, is a complete set" \
  1 "$(exact_lines "$ci_ok_line" "$out")"
assert_not_contains "and it prints no MISSING ci line for either guard" "MISSING  ci" "$out"
assert_eq "and a set without the guards exits 0" 0 "$rc"

# The controls for the three above. Without them, a want-list emptied to
# nothing passes all three: an empty list is always complete. Each of the two
# remaining scripts that the guards' departure could plausibly have taken with
# it is removed in turn, and has to be named, and has to fail doctor.
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: pnpm install --frozen-lockfile
      - run: bash scripts/gates.sh
YML
run_doctor
assert_eq "control: the same set without the self-test names it" 1 \
  "$(exact_lines '  MISSING  ci           no workflow runs scripts/selftest.sh' "$out")"
assert_eq "control: and exits non-zero without the self-test" 1 "$rc"

cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: pnpm install --frozen-lockfile
      - run: bash scripts/selftest.sh
      - run: bash scripts/gates.sh
YML
mv "$FIX/.github/workflows/boundaries.yml" "$FIX/boundaries.yml.aside"
run_doctor
mv "$FIX/boundaries.yml.aside" "$FIX/.github/workflows/boundaries.yml"
assert_eq "control: the same set without the boundaries check names it" 1 \
  "$(exact_lines '  MISSING  ci           no workflow runs scripts/check-boundaries.sh' "$out")"
assert_eq "control: and exits non-zero without the boundaries check" 1 "$rc"

# A workflow may run more than doctor asks for: the guard-bearing set that was
# complete before this story is still complete after it.
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: pnpm install --frozen-lockfile
      - run: bash scripts/selftest.sh
      - run: bash scripts/gates.sh
      - run: bash scripts/check-sigpipe.sh
      - run: bash scripts/check-grep-count.sh
YML
run_doctor
assert_contains "a complete set reports ok" "ok       ci" "$out"
case "$out" in
  *"never run"*) _bad "and says nothing is missing" "still complaining: $out" ;;
  *) _ok "and says nothing is missing" ;;
esac
# The control for the exit assertions above: without it, "always exit 1"
# passes every one of them.
assert_eq "and a complete set exits 0" 0 "$rc"

# No workflows at all is not a failure - a project may not use CI, and doctor
# must not invent a requirement. It says so and moves on.
rm -rf "$FIX/.github"
out="$(doctor)"
case "$out" in
  *"never run"*) _bad "no workflows is not a complaint" "complained anyway: $out" ;;
  *) _ok "no workflows is not a complaint" ;;
esac

# ---------------------------------------------------------------------------
describe "the CI check runs even before a stack is chosen"

# Caught immediately after shipping the check, by running doctor on this
# repository: `project.conf has no commands` exits early, and the CI block sat
# AFTER that exit. So the check was dead in exactly the state the template
# itself is in, and every fixture above had already been given a project.conf -
# which is why nothing noticed.
#
# It is also the state a project is in for its first few stories, and its
# workflows can be wrong from the bootstrap commit onward.
write_conf "$FIX" <<'EOF'
EOF
mkdir -p "$FIX/.github/workflows"
cat > "$FIX/.github/workflows/gates.yml" <<'YML'
name: gates
on: [pull_request]
jobs:
  gates:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/gates.sh
YML
out="$(doctor)"
assert_contains "an unbootstrapped project still gets the CI check" "selftest.sh" "$out"
assert_contains "and is still told there is no toolchain yet" "no commands" "$out"
rm -rf "$FIX/.github"

# ---------------------------------------------------------------------------
describe "the version is a release number, not a date pretending to be one"

# The stamp was specified as "one ISO date", and bumping it per round drifted it
# off the calendar immediately: nine releases landed across three real days
# (2026-09-11 to -13) and were stamped 2026-09-11 through 2026-09-19. Every one
# of those dates was a claim about when, and six of them were false.
#
# Nothing ever read it as a date - check-boundaries.sh asks only whether it
# CHANGED, doctor prints it - so the date was decoration that could only mislead.
# It is a monotonic release number now, with the true date beside it.
first="$(grep -vE '^[[:space:]]*#|^[[:space:]]*$' "$REPO_ROOT/.claude/harness/VERSION" | head -1)"
# A plain integer, so that a date cannot satisfy this by starting with a digit -
# which `2026-09-19` does, and which is exactly the value being corrected.
case "${first%% *}" in
  ''|*[!0-9]*) _bad "the shipped version starts with a release number" "got: $first" ;;
  *) _ok "the shipped version starts with a release number" ;;
esac
case "$first" in
  *"("[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]")"*) _ok "and carries the real release date" ;;
  *) _bad "and carries the real release date" "got: $first" ;;
esac

# A copy vendored before this change holds a bare date. It must keep working -
# doctor prints whatever it finds, and a reader can tell a date-shaped value
# predates the numbering and is therefore older than any number.
printf '2026-09-16\n' > "$FIX/.claude/harness/VERSION"
out="$(doctor)"
assert_contains "a legacy date-shaped stamp still reports" "2026-09-16" "$out"
case "$out" in
  *unstamped*) _bad "and is not mistaken for unstamped" "called it unstamped: $out" ;;
  *) _ok "and is not mistaken for unstamped" ;;
esac
# Put the FIXTURE's stamp back, not the real one (HARNESS-116, C-3): from here
# on the fixture must never carry the real stamp.
printf '1 (2000-01-01)\n' > "$FIX/.claude/harness/VERSION"

# ============================================================================
# HARNESS-024: doctor.sh and task.sh parse the manifest without a process per
# field
# ============================================================================
#
# gates.test.sh holds AC-1, the gates.sh halves of AC-2 to AC-5, and AC-6. This
# half is the other two scripts: doctor.sh splits `discovery` lines at -f4-
# and `gate`/`task` lines at -f5-, task.sh splits `task` lines at -f5-, and
# neither strips a carriage return itself - trim()'s [:space:] is what keeps a
# CRLF manifest working there. No suite tested task.sh before this one.
#
# Every manifest is the synthetic one in fixtures/manifest/ (see _lib.sh),
# never the real .claude/harness/project.conf.

_h24="$(mktemp -d 2>/dev/null || mktemp -d -t h024.XXXXXX)"
MFX="$(manifest_fixture)"
trap 'rm -rf "$FIX" "$MFX" "$_h24"' EXIT
crlf_copy "$MANIFEST_FIXTURES/project.conf" "$_h24/crlf.conf"
pad_manifest "$MANIFEST_FIXTURES/project.conf" "$_h24/padded.conf"

describe "HARNESS-024 AC-3: doctor.sh and task.sh print what they printed before the rewrite"

# Goldens captured from the unchanged scripts (ea0fba0) through the same
# _lib.sh functions over the same fixture. doctor.sh: its `Project toolchain`
# and `Test discovery` sections. task.sh: the no-argument listing, then
# `task.sh <id> extra` for each fixture task and one it lacks, with each exit
# status. For the well-formed manifest and its CRLF copy.
for _c in project crlf; do
  case "$_c" in crlf) _conf="$_h24/crlf.conf" ;; *) _conf="$MANIFEST_FIXTURES/project.conf" ;; esac
  use_manifest "$MFX" "$_conf"
  doctor_golden "$MFX" > "$_h24/$_c.doctor"
  golden_check "AC-3: doctor.sh's toolchain and discovery sections over $_c.conf are byte-identical to the pre-rewrite golden" \
    "$MANIFEST_FIXTURES/$_c.doctor.golden" "$_h24/$_c.doctor"
  task_golden "$MFX" "$([ "$_c" = crlf ] && printf nolist)" > "$_h24/$_c.task"
  golden_check "AC-3: task.sh, listing and every task with an extra argument, over $_c.conf is byte-identical to the pre-rewrite golden" \
    "$MANIFEST_FIXTURES/$_c.task.golden" "$_h24/$_c.task"
done

describe "HARNESS-024 AC-4: doctor.sh and task.sh keep a value containing | whole"

# Read out of the AC-3 runs over the well-formed manifest. `cpu` succeeds only
# if the WHOLE command reaches eval: cut at its first pipe it is an unterminated
# quote. `gpu` fails whole, and its MISSING line quotes the command - three
# embedded pipes, all of which must survive (-f4-).
_d="$(cat "$_h24/project.doctor")"; _t="$(cat "$_h24/project.task")"
assert_contains "AC-4 -f4-: a discovery command with three embedded pipes runs whole" \
  "  ok       cpu          discovered" "$_d"
assert_contains "AC-4 -f4-: and a failing one is quoted whole, every pipe intact" \
  "  MISSING  gpu          nothing discovered by: printf 'CUDA|Dml\n' | { IFS= read -r l; case \"\$l\" in *'|CPU') true ;; *) false ;; esac; }" "$_d"
assert_contains "AC-4 -f5-: doctor.sh names the executable of a gate command (field 5 onwards)" \
  "  MISSING  no-such-tool-h024 needed for: gate 'mutation'" "$_d"
assert_contains "AC-4 -f5-: a task command with embedded pipes runs whole, extra argument appended" \
  "\$ task.sh pipes extra
[a|b]
args:extra
rc=0" "$_t"
assert_contains "AC-4: a tab-padded task runs in its own cwd (field 4) with the extra argument" \
  "\$ task.sh where extra
in src
arg=extra
rc=0" "$_t"
assert_contains "an unconfigured task says so and exits 1" \
  "\$ task.sh idle extra
task 'idle' is not configured in project.conf
rc=1" "$_t"
assert_contains "AC-4 over CRLF: the same task runs without a carriage return in its command" \
  "\$ task.sh where extra
in src
arg=extra
rc=0" "$(cat "$_h24/crlf.task")"

describe "HARNESS-024 AC-2: doctor.sh and task.sh spawn no more processes for a longer manifest"

# Traced over the manifest and over its padded copy; the counts must be EQUAL.
# doctor.sh's git, grep and awk calls are a constant per run and per data line,
# so they do not break the equality; the shipped trim()'s `sed` per padding
# line does.
use_manifest "$MFX" "$MANIFEST_FIXTURES/project.conf"
_doc_plain="$(trace_script "$MFX" "$_h24/t.doctor.plain" doctor.sh)"
_task_plain="$(trace_script "$MFX" "$_h24/t.task.plain" task.sh where extra)"
use_manifest "$MFX" "$_h24/padded.conf"
_doc_pad="$(trace_script "$MFX" "$_h24/t.doctor.pad" doctor.sh)"
_task_pad="$(trace_script "$MFX" "$_h24/t.task.pad" task.sh where extra)"
same_count "AC-2: doctor.sh spawns as many processes over the padded manifest as over the plain one" \
  "$_doc_plain" "$_doc_pad"
same_count "AC-2: task.sh <id> spawns as many processes over the padded manifest as over the plain one" \
  "$_task_plain" "$_task_pad"
# And the padding means nothing to either script, so the equality above is
# about cost and not about a manifest that was read differently.
awk '/^[^ ]/ { on = ($0 ~ /^Project toolchain/ || $0 ~ /^Test discovery$/) } on' \
  "$_h24/t.doctor.pad.out" > "$_h24/t.doctor.pad.sections"
golden_check "and doctor.sh reports the padded copy exactly as the plain one" \
  "$MANIFEST_FIXTURES/project.doctor.golden" "$_h24/t.doctor.pad.sections"
assert_eq "and task.sh runs the same task from it" \
  "in src
arg=extra
rc=0" "$(cat "$_h24/t.task.pad.out"; printf 'rc=%s' "$(cat "$_h24/t.task.pad.rc")")"

describe "HARNESS-024 AC-5: doctor.sh's and task.sh's trim() agree with the shipped sed form"

# The same input set and oracle as gates.test.sh's AC-5 block (_lib.sh),
# applied to the trim() each of these two scripts defines, in both forms.
trim_inputs "$_h24/trim.in"
trim_oracle "$_h24/trim.in" "$_h24/trim.oracle"
for _s in doctor task; do
  assert_contains "$_s.sh defines trim()" "trim()" "$(extract_fn "$REPO_ROOT/scripts/$_s.sh" trim)"
  apply_trim "$REPO_ROOT/scripts/$_s.sh" "$_h24/trim.in" "$_h24/trim.$_s"
  assert_eq "AC-5: $_s.sh trim, printing form, agrees with the sed form on every input" \
    "0" "$(disagreements "$_h24/trim.oracle" "$_h24/trim.$_s")"
  apply_trim "$REPO_ROOT/scripts/$_s.sh" "$_h24/trim.in" "$_h24/trim.$_s.assign" assign
  assert_eq "C-1: $_s.sh trim, assigning form (trim \"\$x\" var), agrees with the sed form on every input" \
    "0" "$(disagreements "$_h24/trim.oracle" "$_h24/trim.$_s.assign")"
done


# ============================================================================
# HARNESS-044: task.sh passes its arguments to the task as words, not as shell
# ============================================================================
#
# task.sh ran `eval "$cmd" "$@"`, and eval joins its operands with spaces and
# parses the result, so every caller argument was re-parsed as shell. The one
# earlier test of argument passing (AC-4 above, `arg=extra`) uses a benign word
# and cannot tell the two behaviours apart. The task here is `printf 'arg=%s\n'`,
# which prints one `arg=` line per word it receives: the line count is the word
# count and the line text is the word.
#
# The suite's shared $FIX is reused with a fresh write_conf: nothing after this
# block reads its conf, and its scripts/ copy is the tree's task.sh (copied at
# the top of the file), which is what DV-1's reverted fix has to reach.
#
# h44_run <args...>   sets $out to task.sh's stdout, byte for byte - a sentinel
# follows it inside the substitution so a trailing newline is kept and compared
# - and $rc to its exit status. stderr is discarded; only stdout is the oracle.
# h44_planted <what>   asserts no PWNED* exists anywhere under the fixture, then
# removes any it found, so one case's file cannot mask the next case's.

describe "HARNESS-044: task.sh passes its arguments to the task as words, not as shell"

write_conf "$FIX" <<'EOF2'
task | t | - | . | printf 'arg=%s\n'
EOF2
h44_run() {
  local _o
  _o="$( cd "$FIX" && bash scripts/task.sh t "$@" 2>/dev/null; printf '#rc=%s' "$?" )"
  out="${_o%#rc=*}"; rc="${_o##*#rc=}"
}
h44_planted() {
  local _f
  _f="$(find "$FIX" -name 'PWNED*')"
  assert_eq "$1" "" "$_f"
  [ -n "$_f" ] && find "$FIX" -name 'PWNED*' -exec rm -f {} +
  return 0
}
_nl='
'

h44_run '; touch PWNED'
assert_eq "AC-1: an argument holding '; touch PWNED' reaches the task as one word" \
  "arg=; touch PWNED$_nl" "$out"
assert_eq "AC-1: and task.sh exits 0" "0" "$rc"
h44_planted "AC-1: and the ';' runs nothing - no PWNED file exists under the fixture"

h44_run '$(touch PWNED2)'
assert_eq "AC-1: an argument holding '\$(touch PWNED2)' reaches the task unexpanded" \
  "arg=\$(touch PWNED2)$_nl" "$out"
assert_eq "AC-1: and task.sh exits 0 for it" "0" "$rc"
h44_planted "AC-1: and the command substitution runs nothing - no PWNED2 file exists under the fixture"

h44_run '> PWNED3'
assert_eq "AC-1: an argument holding '> PWNED3' is printed, not obeyed as a redirect" \
  "arg=> PWNED3$_nl" "$out"
assert_eq "AC-1: and task.sh exits 0 for it too" "0" "$rc"
h44_planted "AC-1: and the redirect creates nothing - no PWNED3 file exists under the fixture"

h44_run 'a b' c
assert_eq "AC-2: an argument with a space arrives as one word: 'a b' then 'c' is two lines, not three" \
  "arg=a b${_nl}arg=c$_nl" "$out"
assert_eq "AC-2: and task.sh exits 0" "0" "$rc"

# ---------------------------------------------------------------------------
describe "HARNESS-052 AC-5: a discovery command that reads stdin cannot delete the discovery lines after it"

# doctor.sh evals each `discovery` command inside `done < "$CONF"`, so a command
# that reads its stdin drains the rest of the manifest and the loop ends: every
# later discovery line is never checked, and a scope that collapsed to nothing
# goes unreported - the one thing the check exists to report. Release 94,
# measured at PLANNED: `ok       eats         discovered`, no `later` line,
# exit 0.
#
# run_doctor_eof   run_doctor with stdin at end-of-input and descriptors 3-9
# closed, so `cat` in the fixture can only read what doctor.sh gives it, never
# this suite's terminal or pipe. A variant, so the other blocks' runs are
# unchanged. Sets $out and $rc, like run_doctor.
run_doctor_eof() {
  out="$( cd "$FIX" && bash scripts/doctor.sh 2>&1 </dev/null 3<&- 4<&- 5<&- 6<&- 7<&- 8<&- 9<&- )"; rc=$?
}

# The control first: `eats` alone exits 0 in this fixture as it now stands, so
# the exit 1 asserted below can only come from `later` - not from anything an
# earlier block left in the shared fixture (the CI blocks above write workflows
# that make doctor exit 1 while they are present).
write_conf "$FIX" <<'EOF2'
discovery | eats  | . | cat >/dev/null; true
EOF2
run_doctor_eof
assert_eq "AC-5 control: a stdin-reading discovery line alone exits 0 in this fixture" "0" "$rc"

write_conf "$FIX" <<'EOF2'
discovery | eats  | . | cat >/dev/null; true
discovery | later | . | false
EOF2
run_doctor_eof
assert_contains "AC-5: the discovery line after a stdin-reading one is still checked, and reported MISSING" \
  "MISSING  later" "$out"
assert_eq "AC-5: and doctor exits 1 for it" "1" "$rc"

# ---------------------------------------------------------------------------
# HARNESS-126 AC-6. `selftest.sh --ci` skips the upstream suites on a pull
# request that changes no harness path, and the only thing that then catches
# a wrong skip is a scheduled full run. So a workflow using `--ci` with no
# workflow that runs the self-test having `schedule` under its top-level `on:`
# is a missing piece of CI (Contract C-4). `on:` is read in the three
# spellings ci-local.sh's triggers_on_pull_request reads: the scalar or flow
# sequence on the key's own line, or the first level of the block below it
# (a mapping key or a sequence item).
#
# The MISSING line is pinned whole and anchored. The controls that keep the
# reader honest: `schedule` in a comment, in an `if:`, one level too deep, on
# the key line after a `#`, and on a workflow that does not run the self-test,
# each still MISSING; and a `--ci` that appears only in a comment line is no
# use of it.
describe "HARNESS-126 AC-6: doctor names a --ci workflow with no scheduled self-test"

write_conf "$FIX" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF
rm -rf "$FIX/.github"
mkdir -p "$FIX/.github/workflows"
cat > "$FIX/.github/workflows/boundaries.yml" <<'YML'
name: boundaries
on: [pull_request]
jobs:
  boundaries:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/check-boundaries.sh origin/main
YML

H126_MISS='  MISSING  ci           scripts/selftest.sh --ci is used, and no workflow that runs the self-test has a schedule: trigger'

# h126_gates <selftest run: value>   gates.yml with the `on:` block on stdin,
# then a job running the given self-test command and gates.sh.
h126_gates() {
  { cat
    printf 'jobs:\n  gates:\n    runs-on: ubuntu-latest\n    steps:\n'
    printf '      - run: %s\n' "$1"
    printf '      - run: bash scripts/gates.sh\n'
  } > "$FIX/.github/workflows/gates.yml"
}

# h126_missing <label>   doctor reports the missing schedule, and counts it.
h126_missing() {
  run_doctor
  assert_eq "AC-6 $1: the MISSING ci line for --ci without a schedule, exactly once" 1 \
    "$(exact_lines "$H126_MISS" "$out")"
  assert_eq "AC-6 $1: the line after it is indented and names --ci" yes \
    "$(printf '%s\n' "$out" | awk -v l="$H126_MISS" 'f { print ((/^[ \t]+[^ \t]/ && index($0, "--ci")) ? "yes" : "no: " $0); exit } $0 == l { f = 1 }')"
  assert_eq "AC-6 $1: the ok ci line is not printed" 0 "$(exact_lines "$ci_ok_line" "$out")"
  assert_eq "AC-6 $1: it is counted: one thing missing" 1 "$(exact_lines '1 thing(s) missing.' "$out")"
  assert_eq "AC-6 $1: and doctor exits 1" 1 "$rc"
}

# h126_ok <label>   the block is as it is today: the ok line, no MISSING ci.
h126_ok() {
  run_doctor
  assert_eq "AC-6 $1: the ok ci line, exactly once" 1 "$(exact_lines "$ci_ok_line" "$out")"
  assert_eq "AC-6 $1: no MISSING ci line" 0 \
    "$(printf '%s\n' "$out" | awk 'index($0, "  MISSING  ci ") == 1 { n++ } END { print n + 0 }')"
  assert_eq "AC-6 $1: and doctor exits 0" 0 "$rc"
}

# --- --ci, and no schedule: MISSING, in each spelling ----------------------
printf 'name: gates\non: pull_request\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_missing "scalar \`on: pull_request\`"
printf 'name: gates\non: [push, pull_request]\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_missing "flow \`on: [push, pull_request]\`"
printf 'name: gates\non:\n  pull_request:\n  push:\n    branches: [main]\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_missing "block mapping, pull_request and push"
printf 'name: gates\non:\n  - pull_request\n  - push\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_missing "block sequence, pull_request and push"

# --- the controls: `schedule` that is not a trigger of the self-test --------
printf 'name: gates\non: pull_request # schedule\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_missing "control, \`schedule\` in a comment on the on: line"
cat <<'YML' | h126_gates 'bash scripts/selftest.sh --ci'
name: gates
on:
  # schedule: weekly, one day
  pull_request:
  push:
    schedule:
env:
  WHEN: "${{ github.event_name == 'schedule' }}"
YML
h126_missing "control, \`schedule\` in a comment, one level too deep, and in an expression"
printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh --ci'
cat > "$FIX/.github/workflows/boundaries.yml" <<'YML'
name: boundaries
on:
  pull_request:
  schedule:
    - cron: '0 6 * * 1'
jobs:
  boundaries:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/check-boundaries.sh origin/main
YML
h126_missing "control, a schedule only on a workflow that does not run the self-test"
cat > "$FIX/.github/workflows/boundaries.yml" <<'YML'
name: boundaries
on: [pull_request]
jobs:
  boundaries:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/check-boundaries.sh origin/main
YML

# --- --ci, and a schedule on the self-test's workflow: as today -------------
printf 'name: gates\non: schedule\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_ok "scalar \`on: schedule\`"
printf 'name: gates\non: [pull_request, schedule]\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_ok "flow \`on: [pull_request, schedule]\`"
printf "name: gates\non:\n  pull_request:\n  schedule:\n    - cron: '0 6 * * 1'\n" | h126_gates 'bash scripts/selftest.sh --ci'
h126_ok "block mapping with schedule:"
printf 'name: gates\non:\n  - pull_request\n  - schedule\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_ok "block sequence with - schedule"
printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh --ci'
cat > "$FIX/.github/workflows/nightly.yml" <<'YML'
name: nightly
on:
  schedule:
    - cron: '0 6 * * 1'
jobs:
  selftest:
    runs-on: ubuntu-latest
    steps:
      - run: bash scripts/selftest.sh
YML
h126_ok "the schedule on another workflow that runs the self-test"
rm -f "$FIX/.github/workflows/nightly.yml"

# --- no --ci: as today ------------------------------------------------------
printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh'
h126_ok "no --ci, no schedule"
printf 'name: gates\n# later: bash scripts/selftest.sh --ci\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh'
h126_ok "--ci only in a comment line, no schedule"

# --- HARNESS-126 R-2 (diff review round 1, finding 2) -----------------------
# Spellings the reader answered `ok` for with no scheduled self-test behind
# the --ci step. Each MISSING case has an ok control with a schedule on the
# self-test's own workflow, so the corrected reader cannot pass them by
# answering MISSING to everything.
#
# (a) `schedule` as a branch name inside a flow mapping is not a trigger:
#     only a first-level key of `on:`'s flow mapping is.
printf 'name: gates\non: {pull_request: {branches: [schedule]}}\n' | h126_gates 'bash scripts/selftest.sh --ci'
h126_missing "R-2, flow mapping, \`schedule\` only as a branch name under pull_request"
printf "name: gates\non: {pull_request: {branches: [main]}, schedule: [{cron: '0 6 * * 1'}]}\n" | h126_gates 'bash scripts/selftest.sh --ci'
h126_ok "R-2 control, flow mapping with a first-level schedule key"

# (b) A scheduled workflow that names scripts/selftest.sh only in a comment
#     line does not run the self-test.
printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh --ci'
cat > "$FIX/.github/workflows/nightly.yml" <<'YML'
name: nightly
on:
  schedule:
    - cron: '0 6 * * 1'
jobs:
  nightly:
    runs-on: ubuntu-latest
    steps:
      # - run: bash scripts/selftest.sh
      - run: bash scripts/gates.sh
YML
h126_missing "R-2, the scheduled workflow names scripts/selftest.sh only in a comment line"
cat > "$FIX/.github/workflows/nightly.yml" <<'YML'
name: nightly
on:
  schedule:
    - cron: '0 6 * * 1'
jobs:
  nightly:
    runs-on: ubuntu-latest
    steps:
      # - run: bash scripts/selftest.sh
      - run: bash scripts/selftest.sh
YML
h126_ok "R-2 control, the scheduled workflow runs scripts/selftest.sh on a step, beside a comment naming it"
rm -f "$FIX/.github/workflows/nightly.yml"

# (c) A quoted path is a use of --ci: `selftest.sh`, an optional quote, then
#     spaces, then --ci.
printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash "scripts/selftest.sh" --ci'
h126_missing "R-2, \`bash \"scripts/selftest.sh\" --ci\`, no schedule"
printf 'name: gates\non: [pull_request, schedule]\n' | h126_gates 'bash "scripts/selftest.sh" --ci'
h126_ok "R-2 control, \`bash \"scripts/selftest.sh\" --ci\` with a schedule"
printf 'name: gates\non: [pull_request]\n' | h126_gates "bash 'scripts/selftest.sh' --ci"
h126_missing "R-2, \`bash 'scripts/selftest.sh' --ci\`, no schedule"
printf 'name: gates\non: [pull_request, schedule]\n' | h126_gates "bash 'scripts/selftest.sh' --ci"
h126_ok "R-2 control, \`bash 'scripts/selftest.sh' --ci\` with a schedule"

# (d) More than one space before --ci is still a use of it.
printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh  --ci'
h126_missing "R-2, two spaces before --ci, no schedule"
printf 'name: gates\non: [pull_request, schedule]\n' | h126_gates 'bash scripts/selftest.sh  --ci'
h126_ok "R-2 control, two spaces before --ci with a schedule"

# (e) The reader failing is not an answer of ok. An `awk` first on PATH, for
#     the doctor run and the assertions on it, exits 2 printing nothing for
#     any call that names a .yml file or whose program uses FILENAME (the
#     workflow reader; no assertion helper here does either), and runs the
#     real awk for every other call. The fixture is one that answers ok when
#     the reader works (the control just above), so only the failure can
#     make it MISSING. If GREEN reads the workflows some other way (a pipe
#     into awk with no FILENAME), the wrapper no longer reaches the reader
#     and this case stays red: change the case in RED, not the reader.
H126_AWK="$(command -v awk)"
mkdir -p "$FIX/.h126-awk"
{ printf '#!/usr/bin/env bash\n'
  printf 'for a in "$@"; do case "$a" in *.yml|*FILENAME*) exit 2 ;; esac; done\n'
  printf 'exec %q "$@"\n' "$H126_AWK"
} > "$FIX/.h126-awk/awk"
chmod +x "$FIX/.h126-awk/awk"
assert_eq "AC-6 R-2: precondition: the failing awk is the one doctor's PATH finds" \
  "$FIX/.h126-awk/awk 2" \
  "$(PATH="$FIX/.h126-awk:$PATH"; printf '%s ' "$(command -v awk)"; awk 1 "$FIX/.github/workflows/gates.yml" >/dev/null 2>&1; printf '%s' "$?")"
printf 'name: gates\non: [pull_request, schedule]\n' | h126_gates 'bash scripts/selftest.sh --ci'
PATH="$FIX/.h126-awk:$PATH" h126_missing "R-2, the workflow reader fails and prints nothing"
rm -rf "$FIX/.h126-awk"
rm -rf "$FIX/.github"

# ---------------------------------------------------------------------------
# HARNESS-138 AC-5 (Contract C-10). /advance-story gets its text from the
# harness's procedure file through scripts/procedure.sh, which exits 1 when
# the file is absent; doctor's "Harness integrity" loop names four harness
# files and not this one, so a tree without it read as healthy. On a project
# fixture of its own - make_fixture writes the fixture's procedure file, the
# one line `# fixture procedure` - and a project.conf under which doctor exits
# 0: the file present (the control), moved away (MISSING, one thing missing,
# exit 1), and moved back (the control again). Lines are compared whole,
# leading spaces included, with exact_lines.
#
# The path is assembled from two parts (H138_REL), on purpose: this suite
# reads only the FIXTURE's copy, never the real file, so a change to the real
# procedure file must not select it in `selftest-needed.sh --suites`. Written
# whole, the mention selects this suite (R3) and turns selftest-needed's
# HARNESS-136 AC-8 pin red; declared `# fixture-only`, it adds this suite to
# that case's pinned not-selected line, red too. HARNESS-138's handoff has
# the run.
describe "HARNESS-138 AC-5: doctor names a tree with no procedure file"

H138="$(make_project_fixture)"
write_conf "$H138" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF
H138_REL=".claude/harness/""procedure.md"
H138_PF="$H138/$H138_REL"
H138_OK="  ok       $H138_REL"
H138_MISS="  MISSING  $H138_REL"
h138_doctor() { out="$( cd "$H138" && bash scripts/doctor.sh 2>&1 )"; rc=$?; }

assert_eq "HARNESS-138 AC-5: precondition: the fixture's procedure file is the one line \`# fixture procedure\`" same \
  "$(if cmp -s "$H138_PF" <(printf '# fixture procedure\n'); then printf same; else printf 'differs: %s' "$(od -An -c "$H138_PF" 2>&1 | tr -s ' \n' ' ')"; fi)"

# h138_present <label>   The control: the file is there and doctor says so.
h138_present() {
  h138_doctor
  assert_eq "HARNESS-138 AC-5 control ($1): the ok line for the procedure file, exactly once" 1 \
    "$(exact_lines "$H138_OK" "$out")"
  assert_eq "HARNESS-138 AC-5 control ($1): no MISSING line naming the procedure file" 0 \
    "$(exact_lines "$H138_MISS" "$out")"
  assert_eq "HARNESS-138 AC-5 control ($1): doctor exits 0" 0 "$rc"
}

h138_present "before the file is moved"
mv "$H138_PF" "$H138_PF.moved" 2>/dev/null
h138_doctor
assert_eq "HARNESS-138 AC-5: with the procedure file moved away, the MISSING line for it, exactly once" 1 \
  "$(exact_lines "$H138_MISS" "$out")"
assert_eq "HARNESS-138 AC-5: with the procedure file moved away, no ok line for it" 0 \
  "$(exact_lines "$H138_OK" "$out")"
assert_eq "HARNESS-138 AC-5: with the procedure file moved away, \`1 thing(s) missing.\` exactly once" 1 \
  "$(exact_lines '1 thing(s) missing.' "$out")"
assert_eq "HARNESS-138 AC-5: with the procedure file moved away, doctor exits 1" 1 "$rc"
mv "$H138_PF.moved" "$H138_PF" 2>/dev/null
h138_present "after the file is moved back"
rm -rf "$H138"

summary "doctor"
