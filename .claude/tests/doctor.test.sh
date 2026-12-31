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
rm -rf "$FIX/.github"

# ---------------------------------------------------------------------------
# HARNESS-166 C-11 (R-1). A workflow whose first line is ci-local's marker is
# a second, partial run of a check, so it is not what the CI block may rest its
# answer on: neither the script names in it nor its `schedule:` nor its `--ci`
# count. Each assertion compares several doctor runs at once, because the runs
# where the marker has no effect pass with or without the rule and pin nothing
# on their own; beside the marked ones they stop "leave out every file that
# mentions the marker" from passing.
#
# Every run is given, on standard input, a line naming all three scripts and
# using --ci. A reader left with no file reads standard input: it then finds
# the names and prints other rows, instead of hanging the suite.
describe "HARNESS-166 C-11: a marked workflow does not count as CI's self-test"

H166_MARK='# ci-local: not replayed (a subset, on another OS)'
H166_NO_SELF='  MISSING  ci           no workflow runs scripts/selftest.sh'
mkdir -p "$FIX/.github/workflows"
printf 'name: boundaries\non: [pull_request]\njobs:\n  b:\n    steps:\n      - run: bash scripts/check-boundaries.sh origin/main\n' \
  > "$FIX/.github/workflows/boundaries.yml"

# h166_win <head> <self-test command>   selftest-windows.yml: <head> (printf
# escapes read) as its first lines, a schedule, and the command on a step.
h166_win() {
  { printf '%b\n' "$1"
    printf "on:\n  pull_request:\n  schedule:\n    - cron: '0 6 * * 1'\njobs:\n  w:\n    steps:\n"
    printf '      - run: %s\n' "$2"
  } > "$FIX/.github/workflows/selftest-windows.yml"
}
# h166_ci <case>   one line `<case>: exit <n>`, then doctor's ci rows, whole.
h166_ci() {
  out="$( cd "$FIX" && printf 'bash scripts/selftest.sh --ci; scripts/gates.sh; scripts/check-boundaries.sh\n' \
    | bash scripts/doctor.sh 2>&1 )"; rc=$?
  printf '%s: exit %s\n' "$1" "$rc"
  printf '%s\n' "$out" | awk 'index($0, "  MISSING  ci ") == 1 || index($0, "  ok       ci ") == 1'
}

printf 'name: gates\non: [pull_request]\njobs:\n  g:\n    steps:\n      - run: bash scripts/gates.sh\n' \
  > "$FIX/.github/workflows/gates.yml"
h166_got="$(
  h166_win "$H166_MARK\nname: w" 'bash scripts/selftest.sh';     h166_ci "marker on line 1"
  h166_win "$H166_MARK\r\nname: w" 'bash scripts/selftest.sh'; h166_ci "marker on line 1, CRLF"
  h166_win "name: w\n$H166_MARK" 'bash scripts/selftest.sh';     h166_ci "marker on line 2"
  h166_win '# ci-local: not replayed ()\nname: w' 'bash scripts/selftest.sh'; h166_ci "marker with no reason"
)"
assert_eq "HARNESS-166 C-11: gates.yml has no self-test step: a marked workflow naming scripts/selftest.sh leaves it MISSING, one whose line 1 is not the marker does not" \
  "marker on line 1: exit 1
$H166_NO_SELF
marker on line 1, CRLF: exit 1
$H166_NO_SELF
marker on line 2: exit 0
$ci_ok_line
marker with no reason: exit 0
$ci_ok_line" "$h166_got"

h166_got="$(
  printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh --ci'
  h166_win "$H166_MARK\nname: w" 'bash scripts/selftest.sh'; h166_ci "schedule in a marked workflow"
  h166_win "name: w\n$H166_MARK" 'bash scripts/selftest.sh'; h166_ci "schedule, marker on line 2"
  printf 'name: gates\non: [pull_request]\n' | h126_gates 'bash scripts/selftest.sh'
  printf '%s\non: [pull_request]\n      - run: bash scripts/selftest.sh --ci\n' "$H166_MARK" \
    > "$FIX/.github/workflows/selftest-windows.yml"
  h166_ci "--ci only in a marked workflow"
)"
assert_eq "HARNESS-166 C-11: the --ci schedule check reads neither the schedule nor the --ci of a marked workflow" \
  "schedule in a marked workflow: exit 1
$H126_MISS
schedule, marker on line 2: exit 0
$ci_ok_line
--ci only in a marked workflow: exit 0
$ci_ok_line" "$h166_got"

rm -f "$FIX/.github/workflows/selftest-windows.yml" "$FIX/.github/workflows/boundaries.yml"
printf '%s\non: [pull_request]\n      - run: bash scripts/selftest.sh\n      - run: bash scripts/gates.sh\n      - run: bash scripts/check-boundaries.sh origin/main\n' \
  "$H166_MARK" > "$FIX/.github/workflows/gates.yml"
assert_eq "HARNESS-166 C-11: every workflow marked: the three MISSING rows, and standard input is not read in their place" \
  "all marked: exit 1
$H166_NO_SELF
  MISSING  ci           no workflow runs scripts/gates.sh
  MISSING  ci           no workflow runs scripts/check-boundaries.sh" "$(h166_ci "all marked")"
rm -rf "$FIX/.github"

# ---------------------------------------------------------------------------
# HARNESS-168. `repeated-by | S | P` in project.conf (HARNESS-137) lets one
# green gate stand for another, on the understanding that a scheduled run of
# `gates.sh --separately` still runs both. Doctor says whether a project that
# declares the line has that run. A row is compared whole, its hint with it,
# and so is the block it closes (Contract C-1).
#
# doctor.sh is run once per case and each assertion compares several cases,
# so every MISSING stands beside an ok that differs from it by what the case
# is about: neither "always MISSING" nor "always ok" passes any table. Every
# run has a scheduled `--separately` step on standard input, which a reader
# left with no file would read and answer ok from.
describe "HARNESS-168: doctor says whether a project that declares repeated-by has a scheduled gates.sh --separately"

H168_OK='  ok       ci           project.conf declares repeated-by, and a scheduled workflow runs scripts/gates.sh --separately'
H168_MISS='  MISSING  ci           project.conf declares repeated-by, and no scheduled workflow runs scripts/gates.sh --separately'
H168_HINT='               a green run no longer runs the repeated gate by itself; a weekly run that does is what
               catches a test that passes only with instrumentation on. Add a .github/workflows/*.yml whose
               on: is schedule alone (ci-local.sh replays the steps of one a pull request triggers), with a step:
                 - run: bash scripts/gates.sh --separately'
H168_CI_HINT='               --ci skips the upstream suites on a pull request with no harness path;
               the scheduled full run is what catches a wrong skip - add a schedule:'
H168_LINE='repeated-by | unit | coverage'
H168_STEP='- run: bash scripts/gates.sh --separately'
H168_WF="$FIX/.github/workflows"

# h168_conf <text>   project.conf: one gate, then <text> (printf escapes read),
# with a newline after it only if <text> ends in one.
h168_conf() { { printf 'gate | unit | required | . | printf ok\n'; printf '%b' "$1"; } | write_conf "$FIX"; }
# h168_ci [self-test command]   A complete, unscheduled CI set and nothing else.
h168_ci() {
  rm -rf "$FIX/.github"; mkdir -p "$H168_WF"
  printf 'name: gates\non: [pull_request]\n' | h126_gates "${1:-bash scripts/selftest.sh}"
  printf 'name: boundaries\non: [pull_request]\njobs:\n  b:\n    steps:\n      - run: bash scripts/check-boundaries.sh origin/main\n' \
    > "$H168_WF/boundaries.yml"
}
# h168_wf <file> <on: and what follows it> <step>   One workflow with one job
# (printf escapes read; a step's first line is indented by six here, the
# lines after it by themselves).
h168_wf() { printf 'name: w\n%b\njobs:\n  w:\n    steps:\n      %b\n' "$2" "$3" > "$H168_WF/$1"; }
# h168_run [PATH]   One doctor run. Sets $out and $rc.
h168_run() {
  out="$( cd "$FIX" && printf 'on: schedule\njobs:\n  w:\n    steps:\n      %s\n' "$H168_STEP" \
    | PATH="${1:-$PATH}" bash scripts/doctor.sh 2>&1 )"; rc=$?
}
# h168_whole   The last run: its exit status, its count line, the `Continuous
# integration` block from the heading to its closing blank line, and any line
# outside the block that holds `repeated-by`.
h168_whole() {
  printf 'exit %s\n' "$rc"
  awk '/thing\(s\) missing/ { print } ' <<< "$out"
  awk '$0 == "Continuous integration" { on = 1 }
       on { print ($0 == "" ? "(blank)" : $0); if ($0 == "") on = 0; next }
       index($0, "repeated-by") { print "outside the block: " $0 }' <<< "$out"
}
# h168_row <case>   `<case>: ` and the last run's new row: ok, MISSING, none,
# or how many of each when that is not one row or none.
h168_row() {
  local _o _m
  _o="$(exact_lines "$H168_OK" "$out")"; _m="$(exact_lines "$H168_MISS" "$out")"
  case "$_o $_m $(awk 'index($0, "repeated-by") { n++ } END { print n + 0 }' <<< "$out")" in
    "1 0 1") printf '%s: ok\n' "$1" ;;
    "0 1 1") printf '%s: MISSING\n' "$1" ;;
    "0 0 0") printf '%s: none\n' "$1" ;;
    *) printf '%s: %s ok and %s MISSING, among:\n%s\n' "$1" "$_o" "$_m" "$(awk 'index($0, "repeated-by")' <<< "$out")" ;;
  esac
}
# h168_weekly <case> <on: ...> <step>   The row with weekly.yml beside the CI set.
h168_weekly() { h168_wf weekly.yml "$2" "$3"; h168_run; h168_row "$1"; }

# --- the four blocks of C-1, whole -----------------------------------------
h168_ci
h168_conf "$H168_LINE\n"; h168_run; h168_got="$(h168_whole)"
h168_conf "# $H168_LINE\n"; h168_run
assert_eq "HARNESS-168 AC-1: a complete CI set and no scheduled --separately: the MISSING row, its hint, counted; with the line commented out, today's block" \
  "exit 1
1 thing(s) missing.
Continuous integration
$ci_ok_line
$H168_MISS
$H168_HINT
(blank)
the line commented out:
exit 0
Continuous integration
$ci_ok_line
(blank)" "$h168_got
the line commented out:
$(h168_whole)"

h168_conf "$H168_LINE\n"
h168_wf weekly.yml 'on: schedule' "$H168_STEP"; h168_run
h168_whole_b="$(h168_whole)"; h168_row_b="$(h168_row "on: schedule")"
assert_eq "HARNESS-168 AC-2: the same with a scheduled --separately workflow: the ok row, exit 0" \
  "exit 0
Continuous integration
$ci_ok_line
$H168_OK
(blank)" "$h168_whole_b"

h168_run "$FIX/.h126-awk:$PATH"
assert_eq "HARNESS-168 AC-2: the same tree when the workflow reader fails and prints nothing: both rows it answers are MISSING" \
  "exit 1
2 thing(s) missing.
Continuous integration
$H126_MISS
$H168_CI_HINT
$H168_MISS
$H168_HINT
(blank)" "$(h168_whole)"
rm -rf "$FIX/.h126-awk"

h168_ci 'bash scripts/selftest.sh --ci'; h168_run
assert_eq "HARNESS-168 AC-1: selftest.sh --ci with no schedule either: both MISSING rows, the new one last, counted as two" \
  "exit 1
2 thing(s) missing.
Continuous integration
$H126_MISS
$H168_CI_HINT
$H168_MISS
$H168_HINT
(blank)" "$(h168_whole)"

rm -rf "$FIX/.github"; h168_run; h168_got="$(h168_whole)"
mkdir -p "$H168_WF"; h168_wf weekly.yaml 'on: schedule' "$H168_STEP"; h168_run
h168_none="exit 1
1 thing(s) missing.
Continuous integration
$H168_MISS
$H168_HINT
(blank)"
assert_eq "HARNESS-168 AC-1: no .github, and a .github holding only a *.yaml: the heading, the MISSING row and the blank line, nothing else" \
  "$h168_none
only weekly.yaml:
$h168_none" "$h168_got
only weekly.yaml:
$(h168_whole)"

# --- what declares (C-2) ----------------------------------------------------
# The lines that declare nothing are read in one run: any one of them taken
# for a declaration prints the row.
h168_ci
h168_got="$(
  h168_conf "$H168_LINE\n"
  awk '{ printf "%s\r\n", $0 }' "$FIX/.claude/harness/project.conf" > "$FIX/crlf.conf"
  mv "$FIX/crlf.conf" "$FIX/.claude/harness/project.conf";  h168_run; h168_row "CRLF"
  h168_conf '  repeated-by|unit|coverage\n';                  h168_run; h168_row "indented, no blanks"
  h168_conf 'repeated-by | unit\n';                          h168_run; h168_row "no third field"
  h168_conf 'repeated-by | nosuch | coverage\n';             h168_run; h168_row "no such gate"
  h168_conf "$H168_LINE\n$H168_LINE\n";                      h168_run; h168_row "twice"
  h168_conf "  # $H168_LINE\nrepeated-by\nrepeated-by |  | coverage\nrepeated-bye | unit | coverage\nrepeated-by: unit\n$H168_LINE"
  h168_run; h168_row "a comment, no |, no gate id, another key, a colon, a last line with no newline"
)"
assert_eq "HARNESS-168 AC-1: which project.conf lines declare, on a tree with nothing scheduled" \
  "CRLF: MISSING
indented, no blanks: MISSING
no third field: MISSING
no such gate: MISSING
twice: MISSING
a comment, no |, no gate id, another key, a colon, a last line with no newline: none" "$h168_got"

# --- which workflow counts (C-3) --------------------------------------------
h168_conf "$H168_LINE\n"
h168_got="$(
  printf '%s\n' "$h168_row_b"
  h168_weekly "flow sequence"  'on: [pull_request, schedule]' "$H168_STEP"
  h168_weekly "block mapping"  "on:\n  pull_request:\n  schedule:\n    - cron: '0 6 * * 1'" "$H168_STEP"
  h168_weekly "block sequence" 'on:\n  - pull_request\n  - schedule' "$H168_STEP"
  h168_weekly "flow mapping"   "on: {pull_request: {branches: [main]}, schedule: [{cron: '0 6 * * 1'}]}" "$H168_STEP"
  h168_weekly "schedule only as a branch name" 'on: {pull_request: {branches: [schedule]}}' "$H168_STEP"
  h168_weekly "no schedule"    'on: pull_request' "$H168_STEP"
  h168_wf other.yml 'on: pull_request' "$H168_STEP"
  h168_weekly "the schedule in one workflow, the step in another" 'on: schedule' '- run: echo hi'
)"
assert_eq "HARNESS-168 AC-2: the step counts in a workflow with a schedule trigger, in each of its five spellings, and in no other" \
  "on: schedule: ok
flow sequence: ok
block mapping: ok
block sequence: ok
flow mapping: ok
schedule only as a branch name: MISSING
no schedule: MISSING
the schedule in one workflow, the step in another: MISSING" "$h168_got"
rm -f "$H168_WF/other.yml"

h168_got="$(
  h168_step() { h168_weekly "$1" 'on: schedule' "$2"; }
  h168_step "run: under a name:"    '- name: x\n        run: bash scripts/gates.sh --separately'
  h168_step "line two of run: |"    '- run: |\n          echo hi\n\n          # then\n          bash scripts/gates.sh --separately; echo done'
  h168_step "a double-quoted path"  '- run: FOO=1 bash "scripts/gates.sh" --separately'
  h168_step "another argument"      '- run: bash scripts/gates.sh --skip integration --separately'
  h168_step "CRLF"                  '- run: ./scripts/gates.sh --separately\r'
  h168_step "on the line after run:, a single-quoted path" "- run:\n          bash 'scripts/gates.sh' --separately"
  h168_step "the step commented out"        '# - run: bash scripts/gates.sh --separately\n      - run: bash scripts/gates.sh'
  h168_step "the flag in a comment"         '- run: bash scripts/gates.sh # --separately'
  h168_step "the command in a comment"      '- run: echo hi # bash scripts/gates.sh --separately'
  h168_step "the command as a name:"        '- name: bash scripts/gates.sh --separately\n        run: bash scripts/gates.sh'
  h168_step "a comment line in run: |"      '- run: |\n          # bash scripts/gates.sh --separately\n          bash scripts/gates.sh'
  h168_step "--separately-not"              '- run: bash scripts/gates.sh --separately-not'
  h168_step "mygates.sh"                    '- run: bash scripts/mygates.sh --separately'
  h168_step "the flag on another script"    '- run: bash scripts/gates.sh\n      - run: bash scripts/selftest.sh --separately'
  h168_step "the command in env:"           '- run: |\n          echo hi\n        env:\n          X: bash scripts/gates.sh --separately'
  h168_step "the command over two lines"    '- run: >\n          bash scripts/gates.sh\n          --separately'
)"
assert_eq "HARNESS-168 AC-2: which steps of a scheduled workflow run gates.sh --separately" \
  "run: under a name:: ok
line two of run: |: ok
a double-quoted path: ok
another argument: ok
CRLF: ok
on the line after run:, a single-quoted path: ok
the step commented out: MISSING
the flag in a comment: MISSING
the command in a comment: MISSING
the command as a name:: MISSING
a comment line in run: |: MISSING
--separately-not: MISSING
mygates.sh: MISSING
the flag on another script: MISSING
the command in env:: MISSING
the command over two lines: MISSING" "$h168_got"

h168_got="$(
  h168_weekly "unmarked" 'on: schedule' "$H168_STEP"
  { printf '%s\n' "$H166_MARK"; cat "$H168_WF/weekly.yml"; } > "$H168_WF/marked.yml"; rm -f "$H168_WF/weekly.yml"
  h168_run; h168_row "marked on line 1"
  rm -f "$H168_WF/marked.yml"; h168_wf weekly.yaml 'on: schedule' "$H168_STEP"; h168_run; h168_row "weekly.yaml beside a *.yml"
  rm -rf "$FIX/.github"; mkdir -p "$H168_WF"; h168_wf weekly.yml "on: schedule" "$H168_STEP"
  { printf '%s\n' "$H166_MARK"; cat "$H168_WF/weekly.yml"; } > "$H168_WF/marked.yml"; rm -f "$H168_WF/weekly.yml"
  h168_run; h168_row "every *.yml marked"
)"
assert_eq "HARNESS-168 AC-2: a scheduled --separately workflow counts as an unmarked *.yml, and not marked as not replayed or named *.yaml" \
  "unmarked: ok
marked on line 1: MISSING
weekly.yaml beside a *.yml: MISSING
every *.yml marked: MISSING" "$h168_got"

# --- this repository (AC-3) -------------------------------------------------
# Its real project.conf and workflows, in the fixture: today's block and no
# new row; and with a declaring line added, the row, so the first half is not
# the silence of a reader that cannot see these files. project.conf and
# .github/workflows/** are a project's own after bootstrap, hence left_pin; and
# since doctor runs the `discovery` commands project.conf declares, they are
# copied and run only where the reading is template. Any other reading is still
# one assertion, with nothing in h168_got to judge.
# A story that changes what doctor says of them here sets the constant to its
# own id.
LEFT_SINCE_REPEATED_BY_ROW="HARNESS-168"
H168_R="$(left_reading "$REPO_ROOT" "$LEFT_SINCE_REPEATED_BY_ROW")"
h168_got=""
if [ "$H168_R" = template ]; then
  rm -rf "$FIX/.github"; mkdir -p "$H168_WF"
  cp "$REPO_ROOT"/.github/workflows/* "$H168_WF/" 2>/dev/null
  cp "$REPO_ROOT/.claude/harness/project.conf" "$FIX/.claude/harness/project.conf"
  h168_run; h168_got="$(h168_whole)"
  printf '\n%s\n' "$H168_LINE" >> "$FIX/.claude/harness/project.conf"; h168_run
  h168_got="$h168_got
with $H168_LINE added:
$(h168_whole)"
fi
left_pin "$H168_R" \
  "HARNESS-168 AC-3: this repository's project.conf and workflows: today's block; with a declaring line added, the MISSING row under it" \
  "exit 0
Continuous integration
$ci_ok_line
(blank)
with $H168_LINE added:
exit 0
Continuous integration
$ci_ok_line
$H168_MISS
$H168_HINT
(blank)" "$h168_got"
rm -rf "$FIX/.github"
write_conf "$FIX" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF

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

# ---------------------------------------------------------------------------
# HARNESS-162 AC-5 (Contract C-4). When the phase guard cannot run, Claude Code
# refuses every Write, Edit and Bash call, and doctor, run from the user's own
# terminal, is the one place that can still say what to do. So doctor reads
# settings.json for the setting and prints the way out under its `ok` row.
#
# Every settings.json here is the LIVE file, first with C-1 taken out by the
# expression the story's DV-1 uses, then with what a case wants put back, so the
# fixtures are the same text whether the live file has the setting yet or not.
# Lines are compared whole, leading spaces included.
describe "HARNESS-162 AC-5: doctor says whether a phase guard that cannot run blocks the call"

H162="$(make_project_fixture)"
write_conf "$H162" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF
H162_JSON="$H162/.claude/settings.json"
H162_OK='  ok       .claude/settings.json: a phase guard that cannot run blocks the call (onFailure: block)'
H162_WAY='               if Claude Code refuses every Write, Edit and Bash call with: blocking because onFailure is "block"
               restart the client; if it goes on, put "disableAllHooks": true in .claude/settings.local.json
               by hand, repair what this script reports MISSING or BROKEN, then take that line out'
H162_MISS='  MISSING  .claude/settings.json runs phase-guard.sh without "onFailure": "block": a guard that cannot start or times out lets the call run'

# h162_between   What the last run printed between the last hook-file row and
# the first harness-file row, both of which it must hold: the rows' place, and
# with nothing else there, the rows whole.
h162_between() {
  awk '$0 == "  ok       .claude/harness/paths.conf" { if (on) done = 1; on = 0 }
       on { print }
       $0 == "  ok       .claude/hooks/lib.sh" { on = 1 }
       END { if (!done) print "the hook-file and harness-file rows were not both found" }' <<< "$out"
}
# h162_doctor   One run, with $out and $rc set.
h162_doctor() { out="$( cd "$H162" && bash scripts/doctor.sh 2>&1 )"; rc=$?; }
# h162_ok <case>, h162_miss <case>, h162_neither <case>   Run doctor and pin
# its rows and its exit status. The project fixture is healthy but for
# settings.json, so `1 thing(s) missing.` is this row's one.
h162_ok() {
  h162_doctor
  assert_eq "HARNESS-162 AC-5: $1: the ok row and its three lines, and nothing else there" "$H162_OK
$H162_WAY" "$(h162_between)"
  assert_eq "HARNESS-162 AC-5: $1: doctor exits 0" 0 "$rc"
}
h162_miss() {
  h162_doctor
  assert_eq "HARNESS-162 AC-5: $1: the MISSING row, once, and no ok row" "$H162_MISS" "$(h162_between)"
  assert_eq "HARNESS-162 AC-5: $1: it is counted: \`1 thing(s) missing.\` and exit 1" "1 1" \
    "$(exact_lines '1 thing(s) missing.' "$out") $rc"
}
h162_neither() {
  h162_doctor
  assert_eq "HARNESS-162 AC-5 (D-2): $1: neither row" "" "$(h162_between)"
  assert_eq "HARNESS-162 AC-5 (D-2): $1: and nothing counted, exit 0" 0 "$rc"
}
# h162_json [awk program]   The fixture's settings.json: the live one without
# C-1, passed through the program.
h162_json() {
  tr -d '\r' < "$REPO_ROOT/.claude/settings.json" \
    | sed '/^ *"onFailure": "block"$/d;s/^\( *"timeout": 15\),$/\1/' | awk "${1:-1}" > "$H162_JSON"
}
H162_SET='/^ *"timeout": 15$/ { print $0 ","; print "            \"onFailure\": \"block\""; next } 1'

h162_neither "a tree with no settings.json"
h162_json "$H162_SET"
assert_eq "HARNESS-162 AC-5: precondition: the fixture holds C-1's line once" 1 \
  "$(exact_lines '            "onFailure": "block"' "$(cat "$H162_JSON")")"
h162_ok "the guard's hook object holds C-1's line"
sed 's/$/\r/' "$H162_JSON" > "$H162_JSON.crlf"; mv "$H162_JSON.crlf" "$H162_JSON"
h162_ok "the same file with CRLF endings"
h162_json '/"command":.*phase-guard/ { print "            \"onFailure\": \"block\"," } 1'
h162_ok "C-1's line above the command, with its comma"

h162_json
h162_miss "the guard's hook object has no onFailure"
h162_json '/^ *"timeout": 20$/ { print $0 ","; print "            \"onFailure\": \"block\""; next } 1'
h162_miss "the line is in the Stop hook's object instead"
# Two guards, the setting on the first: every one of them has to hold it.
h162_json '
  /^ *"timeout": 15$/ {
    print $0 ","; print "            \"onFailure\": \"block\""
    print "          },"; print "          {"
    print "            \"command\": \"bash .claude/hooks/phase-guard.sh --second\","
    print "            \"timeout\": 15"; next } 1'
h162_miss "one of two hook objects that run phase-guard.sh lacks it"

h162_json '{ gsub(/phase-guard/, "other-hook"); print }'
assert_eq "HARNESS-162 AC-5 (D-2): precondition: a settings.json with hooks, none naming phase-guard.sh" "yes no" \
  "$(grep -q 'other-hook\.sh' "$H162_JSON" && printf yes || printf no) $(grep -q 'phase-guard' "$H162_JSON" && printf yes || printf no)"
h162_neither "a settings.json none of whose commands names phase-guard.sh"
rm -rf "${H162:?}"

# ---------------------------------------------------------------------------
# HARNESS-163 AC-5 and AC-6 (Contract C-4, C-4b). Two rows about a lock that is
# off without anything being broken: the guard's stamp for this session, inside
# Claude Code only, and `"disableAllHooks": true` left in a settings file, from
# any terminal.
#
# The fixture is HARNESS-162's shape: healthy but for what a case puts in it,
# with a gate configured, so doctor reaches its count. Its settings.json is the
# live one, so HARNESS-162's `ok` row is there and the new rows come after it.
# Nothing here writes under the real $HOME, and the clock is the test's: a
# `date` first on PATH, in a directory with no drive letter in its name.

H163="$(make_project_fixture)"
write_conf "$H163" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF
tr -d '\r' < "$REPO_ROOT/.claude/settings.json" > "$H163/.claude/settings.json"
H163_W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
H163_W="$(cd "$H163_W" && pwd)"
trap 'rm -rf "$FIX" "$MFX" "$_h24" "${H163:?}" "${H163_W:?}"' EXIT
H163_LOCAL="$H163/.claude/settings.local.json"
H163_Q="$H163_W/q"; H163_T=1700000000; H163_ID=h163-doctor
H163_AT_ID="$H163_Q/guard-alive/$H163_ID"
mkdir -p "$H163_W/bin" "$H163_W/nostat" "$H163_W/bsd"
H163_REAL_DATE="$(command -v date)"; export H163_REAL_DATE
cat > "$H163_W/bin/date" <<'EOF'
#!/usr/bin/env bash
if [ $# -eq 1 ] && [ "$1" = +%s ]; then printf '%s\n' "$H163_NOW"; exit 0; fi
exec "$H163_REAL_DATE" "$@"
EOF
printf '#!/usr/bin/env bash\nexit 1\n' > "$H163_W/nostat/stat"
cat > "$H163_W/bsd/stat" <<'EOF'
#!/usr/bin/env bash
if [ "$1 $2" = '-f %m' ]; then printf '%s\n' "$H163_AT"; exit 0; fi
printf 'stat: illegal option -- c\n' >&2; exit 1
EOF
chmod +x "$H163_W/bin/date" "$H163_W/nostat/stat" "$H163_W/bsd/stat"

# h163_doctor [-u NAME]... [NAME=value]...   One run as from a Claude Code
# session, changed by the arguments. Sets $out and $rc.
h163_doctor() {
  out="$( cd "$H163" && env CLAUDECODE=1 CLAUDE_CODE_SESSION_ID="$H163_ID" HARNESS_RUN_QUEUE_DIR="$H163_Q" \
    H163_NOW="$H163_T" PATH="$H163_W/bin:$PATH" env "$@" bash scripts/doctor.sh 2>&1 )"; rc=$?
}
h163_term() { h163_doctor -u CLAUDECODE; } # the same, from a terminal
# h163_stamp <age> [id]   The only stamp there is, <age> seconds old.
h163_stamp() {
  rm -rf "${H163_Q:?}"; mkdir -p "$H163_Q/guard-alive"
  : > "$H163_Q/guard-alive/${2:-$H163_ID}"
  touch -d "@$((H163_T - $1))" "$H163_Q/guard-alive/${2:-$H163_ID}"
}
# h163_rows   What the last run printed between HARNESS-162's `ok` row, its
# three lines included, and the first harness-file row: the new rows, whole,
# and where C-4 puts them.
h163_rows() {
  awk '$0 == "  ok       .claude/harness/paths.conf" { if (on) done = 1; on = 0 }
       on { print }
       $0 == "               by hand, repair what this script reports MISSING or BROKEN, then take that line out" { on = 1 }
       END { if (!done) print "the settings row and the harness-file rows were not both found" }' <<< "$out"
}
# h163_ok <what> <n>, h163_miss <what> <reason>   The guard row of the last run
# is C-4's `ok` or C-4's MISSING with its four lines, the second is counted,
# and there is nothing else there.
h163_ok() {
  assert_eq "HARNESS-163 AC-5: $1: the ok row with the stamp's age, and exit 0" \
    "  ok       guard        phase-guard.sh last ran ${2}s ago in this session
exit 0" "$(h163_rows)
exit $rc"
}
H163_LOOK="               the phase lock may not be judging this session's writes. Look for:
               \"disableAllHooks\": true left in .claude/settings.local.json (take the setting out, restart Claude Code)
               a session started in a folder whose .claude/settings.json does not run phase-guard.sh
               a harness in that folder from before this check (its doctor prints no guard row)"
h163_miss() {
  assert_eq "HARNESS-163 AC-5: $1: the MISSING row and its four lines, counted, exit 1" \
    "  MISSING  guard        no sign that phase-guard.sh ran in this session: $2
$H163_LOOK
counted 1, exit 1" "$(h163_rows)
counted $(exact_lines '1 thing(s) missing.' "$out"), exit $rc"
}

describe "HARNESS-163 AC-5: inside Claude Code doctor says when the guard last ran in this session"

assert_eq "HARNESS-163 premise: the stand-in for date answers +%s" "$H163_T" \
  "$(H163_NOW="$H163_T" PATH="$H163_W/bin:$PATH" bash -c 'date +%s')"
# The boundary phase.test.sh pins for phase.sh, on doctor's own copy of the
# reading: 900 is fresh and 901 is not.
for _age in 0 899 900; do
  h163_stamp "$_age"; h163_doctor; h163_ok "a stamp $_age seconds old" "$_age"
done
h163_stamp -50; h163_doctor; h163_ok "a stamp dated ahead of the clock" 0
for _age in 901 86400; do
  h163_stamp "$_age"; h163_doctor
  h163_miss "a stamp $_age seconds old" "the last stamp for this session is $_age seconds old (limit 900)"
done
h163_stamp 0 h163-another; h163_doctor
h163_miss "no stamp but another session's" "no stamp for this session at $H163_AT_ID"
rm -rf "${H163_Q:?}"; mkdir -p "$H163_AT_ID"; h163_doctor
h163_miss "a directory where the stamp goes" "no stamp for this session at $H163_AT_ID"
h163_stamp 0; h163_doctor PATH="$H163_W/nostat:$H163_W/bin:$PATH"
h163_miss "a stat that cannot answer" "the stamp at $H163_AT_ID cannot be dated"
h163_doctor H163_NOW=garbage
h163_miss "a clock that prints garbage" "the stamp at $H163_AT_ID cannot be dated"
h163_doctor PATH="$H163_W/bsd:$H163_W/bin:$PATH" H163_AT="$((H163_T - 900))"
h163_ok "a stat that knows only the BSD spelling" 900
H163_NOID="CLAUDE_CODE_SESSION_ID is unset or is not usable as a file name"
h163_doctor -u CLAUDE_CODE_SESSION_ID; h163_miss "no CLAUDE_CODE_SESSION_ID" "$H163_NOID"
h163_doctor CLAUDE_CODE_SESSION_ID=; h163_miss "an empty CLAUDE_CODE_SESSION_ID" "$H163_NOID"
# Each of these has a fresh stamp under its own name.
_128="h163-$(printf '%0123d' 0)"
h163_stamp 0 "$_128"; h163_doctor CLAUDE_CODE_SESSION_ID="$_128"; h163_ok "an id of 128 characters" 0
h163_stamp 0 "${_128}0"; h163_doctor CLAUDE_CODE_SESSION_ID="${_128}0"; h163_miss "an id of 129 characters" "$H163_NOID"
h163_stamp 0 '../h163-x'; h163_doctor CLAUDE_CODE_SESSION_ID='../h163-x'; h163_miss "the id [../h163-x]" "$H163_NOID"
h163_stamp 0
h163_doctor -u HARNESS_RUN_QUEUE_DIR -u HOME
h163_miss "neither HARNESS_RUN_QUEUE_DIR nor HOME" "neither HARNESS_RUN_QUEUE_DIR nor HOME is set"
h163_doctor -u HARNESS_RUN_QUEUE_DIR HOME="$H163_W/home"
h163_miss "no HARNESS_RUN_QUEUE_DIR, and no stamp under HOME" \
  "no stamp for this session at $H163_W/home/.cache/agentic-harness/guard-alive/$H163_ID"

# From a terminal: neither row, whatever the stamp says. The control is the
# MISSING row above, same fixture.
rm -rf "${H163_Q:?}"
h163_term; H163_TERM="$out"
assert_eq "HARNESS-163 AC-5: CLAUDECODE unset and no stamp: neither row, nothing counted, exit 0" "
exit 0" "$(h163_rows)
exit $rc"
for _cc in '' 0 11 true; do
  h163_doctor CLAUDECODE="$_cc"
  assert_eq "HARNESS-163 AC-5: CLAUDECODE is [$_cc], not 1: the whole output is the terminal's" "$H163_TERM" "$out"
done

# A tree with no gate configured never reaches the count: the row is printed
# and the exit status stays 0. Every other line is the terminal's.
cp "$H163/.claude/harness/project.conf" "$H163_W/conf"
printf 'BOOTSTRAPPED=no\n' > "$H163/.claude/harness/project.conf"
h163_term; _want="$out"
h163_doctor
assert_eq "HARNESS-163 AC-5: with nothing configured, no stamp: the MISSING row is printed and doctor exits 0" \
  "  MISSING  guard        no sign that phase-guard.sh ran in this session: no stamp for this session at $H163_AT_ID
$H163_LOOK
exit 0" "$(h163_rows)
exit $rc"
assert_eq "HARNESS-163 AC-5: with nothing configured, no stamp: every other line is the terminal's" "$_want" \
  "$(L="$H163_LOOK" awk 'BEGIN { n = split(ENVIRON["L"], a, "\n"); for (i = 1; i <= n; i++) drop[a[i]] = 1 }
     index($0, "  MISSING  guard        ") == 1 { next } !($0 in drop)' <<< "$out")"
cp "$H163_W/conf" "$H163/.claude/harness/project.conf"

describe "HARNESS-163 AC-6: doctor names \"disableAllHooks\": true left in a settings file, from any terminal"

H163_SW='holds "disableAllHooks": true: no hook runs, so the phase lock is off in every session of this folder
               take the setting out and restart Claude Code'
H163_ONL="  MISSING  .claude/settings.local.json $H163_SW"
H163_ONS="  MISSING  .claude/settings.json $H163_SW"
cp "$H163/.claude/settings.json" "$H163_W/settings.json"
h163_plain() { cp "$H163_W/settings.json" "$H163/.claude/settings.json"; rm -f "$H163_LOCAL"; }
# h163_put <text>   settings.json, the live one, with the text as its second line.
h163_put() { awk -v t="$1" '{ print } NR == 1 { print t }' "$H163_W/settings.json" > "$H163/.claude/settings.json"; }
# h163_switch <what> <rows>   From a terminal: these rows and nothing else,
# one counted, exit 1.
h163_switch() {
  h163_term
  assert_eq "HARNESS-163 AC-6: $1: the MISSING row naming the file, counted, exit 1" \
    "$2
counted 1, exit 1" "$(h163_rows)
counted $(exact_lines '1 thing(s) missing.' "$out"), exit $rc"
}
# h163_same <what>   From a terminal: the whole output is what it is without
# the line, which is the control for every row above and below.
h163_same() {
  h163_term
  assert_eq "HARNESS-163 AC-6: $1: no row, and every line as it is without the file" "$H163_TERM" "$out"
}

h163_plain
printf '{\n  "disableAllHooks": true\n}\n' > "$H163_LOCAL"
h163_switch "settings.local.json holds it" "$H163_ONL"
printf '{\n  "disableAllHooks": true,\n  "env": {}\n}\n' > "$H163_LOCAL"
h163_switch "settings.local.json holds it with a comma after it" "$H163_ONL"
printf '{\r\n\t"disableAllHooks": true  \r\n}\r\n' > "$H163_LOCAL"
h163_switch "settings.local.json holds it, CRLF, a tab before and spaces after" "$H163_ONL"
printf '{\r\n  "disableAllHooks": true,\r\n  "env": {}\r\n}\r\n' > "$H163_LOCAL"
h163_switch "settings.local.json holds it with a comma, CRLF" "$H163_ONL"
printf '{\n  "disableAllHooks": true' > "$H163_LOCAL"
h163_switch "settings.local.json ends in it, with no newline" "$H163_ONL"
h163_plain; h163_put '  "disableAllHooks": true,'
h163_switch "settings.json holds it with a comma after it" "$H163_ONS"
printf '{\n  "disableAllHooks": true\n}\n' > "$H163_W/last"
sed '$d' "$H163_W/settings.json" | sed '$s/$/,/' > "$H163/.claude/settings.json"
sed 1d "$H163_W/last" >> "$H163/.claude/settings.json"
h163_switch "settings.json holds it as its last entry, no comma" "$H163_ONS"

h163_plain
h163_same "neither file holds it"
printf '{\n  "disableAllHooks": false,\n  "env": {}\n}\n' > "$H163_LOCAL"
h163_same "settings.local.json holds it as false"
h163_plain; h163_put '  "disableAllHooks": false,'
h163_same "settings.json holds it as false"
h163_plain; printf '{\n  "x": "\\"disableAllHooks\\": true",\n  "disableAllHooksToo": true\n}\n' > "$H163_LOCAL"
h163_same "settings.local.json only talks about it"

# The switch anywhere on a line (AM-1, C-4b's table; the numbers are its rows).
# h163_line <text>   settings.local.json is this text and a newline.
h163_line() { h163_plain; printf '%s\n' "$1" > "$H163_LOCAL"; }
# h163_twin <what> <text>   With the text the row; with each `true` in it made
# `false`, and nothing else changed, no row.
h163_twin() {
  h163_line "$2"; h163_switch "settings.local.json, $1" "$H163_ONL"
  h163_line "${2//true/false}"; h163_same "settings.local.json, $1, but false"
}
_cr=$'\r'; _tab=$'\t'
h163_twin "the whole file on one line" '{ "disableAllHooks": true }'                               # 5, 17
h163_twin "the whole file on one line, no spaces" '{"disableAllHooks":true}'                       # 6
h163_twin "the whole file on one line, CRLF" "{ \"disableAllHooks\": true }$_cr"                   # 7
h163_twin "a line of its own, no space after the colon" $'{\n  "disableAllHooks":true\n}'          # 9
h163_twin "a line of its own, three spaces after the colon" $'{\n  "disableAllHooks":   true,\n  "env": {}\n}' # 10
h163_twin "a line of its own, tabs round the colon" "{
  \"disableAllHooks\"$_tab:${_tab}true
}"                                                                                                 # 11
h163_twin "a line of its own, a space before the colon" $'{\n  "disableAllHooks" : true\n}'        # 12
h163_twin "one line, other settings before and after it" '{ "env": {}, "disableAllHooks": true, "model": "x" }' # 13
h163_twin "one line, the same word as a value before it" '{ "a": "disableAllHooks", "disableAllHooks": true }' # 14
h163_twin "one line, another key false before it" '{"x": false, "disableAllHooks":true}'           # 15
# The same in settings.json: on its first line, the guard's hook left as it is.
for _v in true false; do
  h163_plain
  sed "1s/^{/{\"disableAllHooks\":$_v,/" "$H163_W/settings.json" > "$H163/.claude/settings.json"
  if [ "$_v" = true ]; then h163_switch "settings.json, on the line of its opening brace" "$H163_ONS"
  else h163_same "settings.json, on the line of its opening brace, but false"; fi
done
# Lines that hold the letters and `true`, and not the setting as true.
while IFS='|' read -r _what _text; do
  h163_line "$_text"; h163_same "settings.local.json, one line, $_what"
done <<'EOF_LINES'
false, and another key true after it|{"disableAllHooks": false, "x": true}
the string "true"|{ "disableAllHooks": "true" }
true run on into letters|{ "disableAllHooks": trueish }
true run on into a digit|{ "disableAllHooks": true1 }
a key that ends in the same letters|{ "notdisableAllHooks": true }
a key that begins with the same letters|{ "disableAllHooksToo": true }
the text inside a string, its quotes escaped|{ "x": "\"disableAllHooks\": true" }
a key that ends in an escaped quote and the word|{ "a\"disableAllHooks": true }
the word as a value, and another key true|{ "a": "disableAllHooks", "b": true }
EOF_LINES

# Both files: a row each, in either order, each with its own second line.
h163_put '  "disableAllHooks": true,'
printf '{\n  "disableAllHooks": true\n}\n' > "$H163_LOCAL"
h163_term
assert_eq "HARNESS-163 AC-6: both files hold it: a row for each, two counted, exit 1" \
  "$(printf '%s\n%s\n' "$H163_ONL" "$H163_ONS" | sort)
counted 1, exit 1" "$(h163_rows | sort)
counted $(exact_lines '2 thing(s) missing.' "$out"), exit $rc"

# With CLAUDECODE=1 the same row, beside the guard's own.
h163_plain; printf '{\n  "disableAllHooks": true\n}\n' > "$H163_LOCAL"
h163_stamp 0; h163_doctor
assert_eq "HARNESS-163 AC-6: with CLAUDECODE=1 and a fresh stamp: the same row beside the guard's ok row, one counted, exit 1" \
  "$(printf '%s\n%s\n' "$H163_ONL" "  ok       guard        phase-guard.sh last ran 0s ago in this session" | sort)
counted 1, exit 1" "$(h163_rows | sort)
counted $(exact_lines '1 thing(s) missing.' "$out"), exit $rc"
rm -rf "${H163_Q:?}"; h163_doctor
assert_eq "HARNESS-163 AC-6: with CLAUDECODE=1 and no stamp: both MISSING rows, two counted, exit 1" \
  "$(printf '%s\n%s\n%s\n' "$H163_ONL" "  MISSING  guard        no sign that phase-guard.sh ran in this session: no stamp for this session at $H163_AT_ID" "$H163_LOOK" | sort)
counted 1, exit 1" "$(h163_rows | sort)
counted $(exact_lines '2 thing(s) missing.' "$out"), exit $rc"

# With nothing configured doctor exits 0 before its count, the row above it.
printf 'BOOTSTRAPPED=no\n' > "$H163/.claude/harness/project.conf"
h163_term; _got="$(h163_rows)
exit $rc"; _with="$out"
h163_plain; h163_term
assert_eq "HARNESS-163 AC-6: with nothing configured the row is printed and doctor exits 0" "$H163_ONL
exit 0" "$_got"
assert_eq "HARNESS-163 AC-6: with nothing configured every other line is as it is without the file" "$out" \
  "$(L="$H163_ONL" awk 'BEGIN { n = split(ENVIRON["L"], a, "\n"); for (i = 1; i <= n; i++) drop[a[i]] = 1 } !($0 in drop)' <<< "$_with")"

# ---------------------------------------------------------------------------
# HARNESS-166 AC-3 and AC-4 (Contract C-2, C-3). The Git Bash the Windows CI
# job installs is recorded in .claude/harness/git-bash.conf, and doctor.sh
# compares the shell it runs in with that record.
#
# "A shell reporting a version" is a directory of stand-ins first on PATH: git,
# uname and bash answer the version questions from V_* and hand every other call
# to the real program. `uname -s` is always the stand-in's, so a case means the
# same on Ubuntu and on Windows, and doctor.sh is started by the real shell's
# path, since the `bash` on PATH is one of them. The fixture is HARNESS-163's,
# healthy, from a terminal. Its record holds invented versions: the real file's
# values are nobody's assertion, because the user changes them with their Git.

describe "HARNESS-166 AC-3: doctor.sh --git-bash compares this shell with the record"

LEFT_SINCE_GIT_BASH_CONF="HARNESS-166"
H166_REC="$H163/.claude/harness/git-bash.conf"
H166_ABC=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad # sha256 of the three bytes abc
H166_NIL=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855 # and of no bytes
H166_BASH="$BASH"; H166_GIT="$(command -v git)"; H166_UNAME="$(command -v uname)"
export H166_BASH H166_GIT H166_UNAME
mkdir -p "$H163_W/v"
cat > "$H163_W/v/git" <<'EOF'
#!/bin/sh
[ "$1" = --version ] || exec "$H166_GIT" "$@"
[ -z "$V_GIT" ] || echo "git version $V_GIT"
EOF
cat > "$H163_W/v/bash" <<'EOF'
#!/bin/sh
[ "$1" = --version ] || exec "$H166_BASH" "$@"
[ -z "$V_BASH" ] || printf 'GNU bash, version %s(2)-release (x86_64-pc-msys)\nCopyright (C) 2025\n' "$V_BASH"
EOF
cat > "$H163_W/v/uname" <<'EOF'
#!/bin/sh
case "$1" in
  -s) echo "$V_SYS" ;;
  -r) [ -z "$V_MSYS" ] || echo "$V_MSYS-710e5275.x86_64" ;;
  *) exec "$H166_UNAME" "$@" ;;
esac
EOF
chmod +x "$H163_W/v/git" "$H163_W/v/bash" "$H163_W/v/uname"

# h166_rec [sed expression]   The fixture's record, in project.conf's grammar.
h166_rec() {
  sed -E "${1:-}" > "$H166_REC" <<EOF
# a comment | with a bar

git    | 9.9.9.windows.9
  bash | 5.3.15
msys   |   8.8.8
sha256 | $H166_ABC
EOF
}
# h166_doctor <arguments, unquoted> [NAME=value]...   One run in a shell that
# reports what h166_rec records, on MSYS, changed by the assignments. Sets
# $out, $err and $rc.
h166_doctor() {
  local a="$1"; shift
  out="$( cd "$H163" && env V_GIT=9.9.9.windows.9 V_BASH=5.3.15 V_MSYS=8.8.8 V_SYS=MINGW64_NT-10.0-26300 \
    PATH="$H163_W/v:$PATH" "$@" "$BASH" scripts/doctor.sh $a 2>"$H163_W/err" )"; rc=$?
  err="$(cat "$H163_W/err")"
}
# h166_whole <what> <exit> <stdout>   The whole of the last run, stderr empty.
h166_whole() { assert_eq "HARNESS-166 $1" "exit $2
$3
stderr:" "exit $rc
$out
stderr:$err"; }
# h166_cannot <what>   The last run could not compare: exit 2, nothing on
# stdout, one line on stderr.
h166_cannot() {
  assert_eq "HARNESS-166 $1: exit 2, nothing on stdout, one line on stderr" "exit 2, stdout [], 1 line(s) on stderr" \
    "exit $rc, stdout [${out:0:60}], $(awk 'NF { n++ } END { print n + 0 }' <<<"$err") line(s) on stderr"
}
h166_ok()    { printf '  ok       git-bash     git %s, bash %s, msys %s, as recorded' "$1" "$2" "$3"; }
h166_stale() { printf '  STALE    git-bash     recorded %s %s, found %s' "$1" "$2" "$3"; }
H166_HINT='               the Windows CI job installs the recorded one: update .claude/harness/git-bash.conf to this machine, or run the self-test locally before a PR'

# The control, both ways. The exit and the row are two assertions: DV-2 puts
# the defect back and needs both red, and the third green.
h166_rec
h166_doctor --git-bash V_BASH=5.2.37
assert_eq "HARNESS-166 AC-3: bash 5.2.37 against a record of 5.3.15 exits 1" 1 "$rc"
assert_eq "HARNESS-166 AC-3: bash 5.2.37 against a record of 5.3.15 prints the STALE row naming both, and the hint" \
  "$(h166_stale bash 5.3.15 5.2.37)
$H166_HINT" "$out"
h166_rec 's/5\.3\.15/5.2.37/'
h166_doctor --git-bash V_BASH=5.2.37
h166_whole "AC-3: the same shell with the record changed to 5.2.37: the ok row, exit 0" 0 "$(h166_ok 9.9.9.windows.9 5.2.37 8.8.8)"

# Not only on MSYS, and the record as a CRLF file without its sha256 line.
h166_rec $'/sha256/d; s/$/\r/'
h166_doctor --git-bash V_SYS=Linux
h166_whole "AC-3: a match off MSYS, the record CRLF and with no sha256 line: the ok row, exit 0" 0 "$(h166_ok 9.9.9.windows.9 5.3.15 8.8.8)"
h166_rec
h166_doctor --git-bash V_GIT=9.9.9.windows.8
h166_whole "AC-3: another git: its STALE row, exit 1" 1 "$(h166_stale git 9.9.9.windows.9 9.9.9.windows.8)
$H166_HINT"
h166_doctor --git-bash V_MSYS=8.8.80
h166_whole "AC-3: another msys: its STALE row, exit 1" 1 "$(h166_stale msys 8.8.8 8.8.80)
$H166_HINT"
h166_doctor --git-bash V_GIT= V_BASH= V_MSYS=
h166_whole "AC-3: three tools that print nothing: found none, three rows in order, one hint, exit 1" 1 \
  "$(h166_stale git 9.9.9.windows.9 none)
$(h166_stale bash 5.3.15 none)
$(h166_stale msys 8.8.8 none)
$H166_HINT"
for _n in git bash msys; do
  h166_rec "/^ *$_n /d"; h166_doctor --git-bash; h166_cannot "AC-3: a record with no $_n line"
done
rm -f "$H166_REC"; h166_doctor --git-bash; h166_cannot "AC-3: no record"

describe "HARNESS-166 AC-4: plain doctor.sh gives this machine's row on MSYS, until the project is bootstrapped"

# h166_rows   What the last run printed between its `bash ver` row and its
# `harness ver` row, whole, and what doctor made of it.
h166_rows() {
  awk 'index($0, "  ok       harness ver  ") == 1 { on = 0 } on { print }
       index($0, "  ok       bash ver     ") == 1 { on = 1 }' <<<"$out"
  printf 'counted %s, exit %s' "$(exact_lines '1 thing(s) missing.' "$out")" "$rc"
}
sed 's/^BOOTSTRAPPED=.*/BOOTSTRAPPED=no/' "$H163_W/conf" > "$H163/.claude/harness/project.conf"
h166_rec
h166_doctor --an-argument-nobody-reads
assert_eq "HARNESS-166 AC-4: a match: the ok row under bash ver, nothing counted, exit 0" \
  "$(h166_ok 9.9.9.windows.9 5.3.15 8.8.8)
counted 0, exit 0" "$(h166_rows)"
h166_rec '/^ *bash /d'
h166_doctor ""
assert_eq "HARNESS-166 AC-4: a record with no bash line: one STALE row saying so, counted, exit 1" \
  "  STALE    git-bash     .claude/harness/git-bash.conf has no bash line
counted 1, exit 1" "$(h166_rows)"
h166_rec
h166_doctor "" V_SYS=MSYS_NT-10.0-26300 V_BASH=5.2.37 V_MSYS=7.7.7
H166_ROWS="$(h166_stale bash 5.3.15 5.2.37)
$(h166_stale msys 8.8.8 7.7.7)
$H166_HINT
counted 1, exit 1"
H166_ON="$(h166_rows)"
assert_eq "HARNESS-166 AC-4: two names differ: two STALE rows and the hint, counted once, exit 1" "$H166_ROWS" "$H166_ON"
# The same shell with one condition gone: no row, nothing counted. Each is
# compared together with the run above, so it says nothing unless the rows are
# there when the condition holds.
# h166_none <what>
h166_none() {
  assert_eq "HARNESS-166 AC-4: the same shell and record, $1: no row, nothing counted, exit 0" "$H166_ROWS
then
counted 0, exit 0" "$H166_ON
then
$(h166_rows)"
}
h166_doctor "" V_SYS=Linux V_BASH=5.2.37 V_MSYS=7.7.7
h166_none "but not MSYS"
# As a CRLF file has it.
sed $'s/^BOOTSTRAPPED=.*/BOOTSTRAPPED=yes\r/' "$H163_W/conf" > "$H163/.claude/harness/project.conf"
h166_doctor "" V_BASH=5.2.37 V_MSYS=7.7.7
h166_none "but BOOTSTRAPPED=yes"
sed 's/^BOOTSTRAPPED=.*/BOOTSTRAPPED=no/' "$H163_W/conf" > "$H163/.claude/harness/project.conf"
rm -f "$H166_REC"
h166_doctor "" V_BASH=5.2.37 V_MSYS=7.7.7
h166_none "but no record"

describe "HARNESS-166 AC-4: doctor.sh --verify-sha256 checks a download against the record"

h166_rec
mkdir -p "$H163/dl"
printf abc > "$H163/dl/good.exe"; : > "$H163/dl/bad.exe"
H166_GOOD="  ok       sha256       dl/good.exe is the recorded download"
h166_doctor "--verify-sha256 dl/good.exe"
h166_whole "AC-4: the recorded download: the ok row, exit 0" 0 "$H166_GOOD"
h166_doctor "--verify-sha256 dl/bad.exe"
h166_whole "AC-4: another file: the MISMATCH row naming both digests, exit 1" 1 \
  "  MISMATCH sha256       recorded $H166_ABC, found $H166_NIL: dl/bad.exe is not the recorded download"
h166_rec "s/$H166_ABC/$(tr 'a-f' 'A-F' <<<"$H166_ABC")/"
h166_doctor "--verify-sha256 dl/good.exe"
h166_whole "AC-4: the digest recorded in capitals: the ok row, exit 0" 0 "$H166_GOOD"
h166_rec
# RUNNER_TEMP is D:\a\_temp on a Windows runner, and `sha256sum FILE` puts a
# backslash before the digest of a file whose name holds one. The same bytes
# under a name that holds one: a file in dl/ on Windows, beside it elsewhere.
printf abc > "$H163/dl\\win.exe"
h166_doctor '--verify-sha256 dl\win.exe'
h166_whole "AC-4: a path with a backslash in it: the ok row, exit 0" 0 '  ok       sha256       dl\win.exe is the recorded download'
h166_doctor --verify-sha256;                h166_cannot "AC-4: --verify-sha256 with no file"
h166_doctor "--verify-sha256 dl/none.exe";  h166_cannot "AC-4: --verify-sha256 of a file that is not there"
h166_rec '/^sha256/d'
h166_doctor "--verify-sha256 dl/good.exe";  h166_cannot "AC-4: a record with no sha256 line"
rm -f "$H166_REC"
h166_doctor "--verify-sha256 dl/good.exe";  h166_cannot "AC-4: --verify-sha256 and no record"
# A PATH with the ordinary tools and nothing that hashes; then the same with a
# shasum that answers `-a 256` and nothing else.
h166_rec
mkdir -p "$H163_W/few"
for _n in dirname cat awk sed grep tr head cut; do
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$_n")" > "$H163_W/few/$_n"
done
chmod +x "$H163_W/few"/*
h166_doctor "--verify-sha256 dl/good.exe" PATH="$H163_W/few"; h166_cannot "AC-4: nothing to hash with"
cat > "$H163_W/few/shasum" <<EOF
#!/bin/sh
[ "\$1 \$2" = '-a 256' ] || exit 1
echo '$H166_ABC  -'
EOF
chmod +x "$H163_W/few/shasum"
h166_doctor "--verify-sha256 dl/good.exe" PATH="$H163_W/few"
h166_whole "AC-4: no sha256sum but a shasum: the ok row, exit 0" 0 "$H166_GOOD"

# The real record: its shape and never its values (C-7).
H166_REAL="$REPO_ROOT/.claude/harness/git-bash.conf"
left_pin "$(left_reading "$REPO_ROOT" "$LEFT_SINCE_GIT_BASH_CONF")" \
  "HARNESS-166 AC-3: the real git-bash.conf has git, bash, msys and sha256 once each, a value for each, 64 hex digits for the last" \
  "git, bash, msys, sha256 of 64 hex digits" \
  "$([ ! -f "$H166_REAL" ] || awk -F'|' '
    /^[ \t\r]*(#|$)/ { next }
    { k = $1; v = $2; gsub(/[ \t\r]/, "", k); gsub(/^[ \t]+|[ \t\r]+$/, "", v)
      s = s (s == "" ? "" : ", ") k (v == "" || NF != 2 ? " with no one value" : "")
      if (k == "sha256") s = s " of " length(v) (v ~ /^[0-9A-Fa-f]*$/ ? " hex digits" : " characters") }
    END { print s }' "$H166_REAL")"
rm -rf "${H163:?}" "${H163_W:?}"

# ---------------------------------------------------------------------------
# HARNESS-182 AC-5 (Contract C-4). doctor printed `ok` for a paths.conf that was
# only there. A damaged one, which has no `test` rule or not the rule
# `docs | **/*.md`, gets a BROKEN row and is counted; a whole one whose last rule
# is another keeps its ok row, with a note, and is not.
#
# The fixture is HARNESS-162's shape: healthy, no settings.json, and one gate, so
# doctor reaches its count. Only the fixture's own paths.conf is written.
describe "HARNESS-182 AC-5: doctor says whether paths.conf is whole"

H182="$(make_project_fixture)"
trap 'rm -rf "$FIX" "$MFX" "$_h24" "${H163:?}" "${H163_W:?}" "${H182:?}"' EXIT
write_conf "$H182" <<'EOF'
gate     | unit | required | . | printf 'Tests  1 passed (1)\n'
evidence | unit | Tests +[1-9][0-9]* passed
EOF
H182_PC="$H182/.claude/harness/paths.conf"
H182_LAST='docs | **/*.md'
H182_F="$H182/.claude/state/h182"; mkdir -p "$H182_F"
H182_OK='  ok       .claude/harness/paths.conf'
H182_NOTE='               its last rule is not `docs | **/*.md`, so a cut among the rules below that one is not noticed: move that rule to the end'
H182_BAD='  BROKEN   .claude/harness/paths.conf is empty, cut short or unreadable: it must hold a `test` rule and the rule `docs | **/*.md`
               until it does, the phase guard refuses every write while a story is active; restore it with
               git checkout HEAD -- .claude/harness/paths.conf, or add the missing rule'

# The files. A project that takes this suite may hold the rule higher up in its
# own paths.conf; `shipped` is then that file with the rule moved last. UTF-16 is
# what `>` writes in Windows PowerShell 5.1: a mark, then a NUL after each byte.
h182_last() { awk '{ sub(/\r$/, "") } !/^[ \t]*(#|$)/ { l = $0 } END { print l }' "$1"; }
tr -d '\r' < "$H182_PC" > "$H182_F/shipped"
if [ "$(h182_last "$H182_F/shipped")" != "$H182_LAST" ]; then
  { grep -vxF "$H182_LAST" "$H182_F/shipped"; printf '%s\n' "$H182_LAST"; } > "$H182_F/moved"
  mv "$H182_F/moved" "$H182_F/shipped"
fi
: > "$H182_F/zero"
head -c 300 "$H182_F/shipped" > "$H182_F/first300"
printf "$(od -An -v -tu1 "$H182_F/shipped" | awk 'BEGIN { printf "\\377\\376" }
  { for (i = 1; i <= NF; i++) printf "\\%03o\\000", $i }')" > "$H182_F/utf16"
crlf_copy "$H182_F/shipped" "$H182_F/crlf"
{ cat "$H182_F/shipped"; printf 'config | foo.cfg\n'; } > "$H182_F/appended"
awk -v r="$H182_LAST" '$0 == r { next } /^[ \t]*test[ \t]*\|/ && !d { print r; d = 1 } { print }' \
  "$H182_F/shipped" > "$H182_F/above"

_n="$(wc -c < "$H182_F/shipped")"
assert_eq "HARNESS-182 AC-5 premise: the sizes of the damaged files, and the last rule of each whole one" \
  "0, 300, $((2 * _n + 2)) with $((_n)) NULs
shipped [$H182_LAST]
crlf [$H182_LAST]
appended [config | foo.cfg]
above, not [$H182_LAST], which it holds 1 time(s)" \
  "$(($(wc -c < "$H182_F/zero"))), $(($(wc -c < "$H182_F/first300"))), $(($(wc -c < "$H182_F/utf16"))) with $(($(tr -cd '\000' < "$H182_F/utf16" | wc -c))) NULs
shipped [$(h182_last "$H182_F/shipped")]
crlf [$(h182_last "$H182_F/crlf")]
appended [$(h182_last "$H182_F/appended")]
above, $([ "$(h182_last "$H182_F/above")" = "$H182_LAST" ] || printf 'not ')[$H182_LAST], which it holds $(exact_lines "$H182_LAST" "$(cat "$H182_F/above")") time(s)"

# h182_says <what> <file> <rows> <counted> <exit>   One run of doctor with that
# file: everything between the last hook-file row and the phases.conf row, which
# is paths.conf's place, then the count and the exit status.
h182_says() {
  cp "$H182_F/$2" "$H182_PC"
  out="$( cd "$H182" && bash scripts/doctor.sh 2>&1 )"; rc=$?
  assert_eq "HARNESS-182 AC-5: $1" "$3
counted $4, exit $5" "$(awk '$0 == "  ok       .claude/harness/phases.conf" { if (on) done = 1; on = 0 }
       on { print }
       $0 == "  ok       .claude/hooks/lib.sh" { on = 1 }
       END { if (!done) print "the hook-file and phases.conf rows were not both found" }' <<< "$out")
counted $(exact_lines '1 thing(s) missing.' "$out"), exit $rc"
}
h182_says "zero bytes: the BROKEN row and its two lines, no ok row, counted, exit 1" zero "$H182_BAD" 1 1
h182_says "the first 300 bytes: the BROKEN row and its two lines, no ok row, counted, exit 1" first300 "$H182_BAD" 1 1
h182_says "as UTF-16: the BROKEN row and its two lines, no ok row, counted, exit 1" utf16 "$H182_BAD" 1 1
h182_says "a rule appended below the last one: the ok row and the note, not counted, exit 0" appended "$H182_OK
$H182_NOTE" 0 0
h182_says "the last rule standing above the test rules: the ok row and the note, not counted, exit 0" above "$H182_OK
$H182_NOTE" 0 0
h182_says "control: the shipped file: the ok row, no note, exit 0" shipped "$H182_OK" 0 0
h182_says "control: the shipped file with CRLF endings: the ok row, no note, exit 0" crlf "$H182_OK" 0 0

# HARNESS-183 AC-5. The command doctor prints restored from the staging area, so
# a damaged copy that was also staged stayed damaged. The command is cut out of
# doctor's own BROKEN row and run as printed, in the fixture, which has a commit.
describe "HARNESS-183 AC-5: the restore command in doctor's BROKEN row restores a damaged file that is staged"

git -C "$H182" config core.autocrlf false
git -C "$H182" show HEAD:.claude/harness/paths.conf > "$H182_F/committed"
# h183_damage   A zero-byte paths.conf, on disk and staged.
h183_damage() { : > "$H182_PC"; git -C "$H182" add .claude/harness/paths.conf; }
# h183_after <command>   What the file is once that command has run on the
# damage. Only a `git checkout` is run, and only in the fixture.
h183_after() {
  local rc
  h183_damage
  case "$1" in 'git checkout '*) ;; *) printf 'no git checkout command: [%s]' "$1"; return 0 ;; esac
  ( cd "$H182" && bash -c "$1" ) >/dev/null 2>&1; rc=$?
  if cmp -s "$H182_F/committed" "$H182_PC"; then printf 'exit %s, the committed bytes' "$rc"
  else printf 'exit %s, %d bytes, not the committed ones' "$rc" "$(wc -c < "$H182_PC")"; fi
}
h183_damage
out="$( cd "$H182" && bash scripts/doctor.sh 2>&1 )"
H183_CMD="$(awk 'index($0, "  BROKEN   .claude/harness/paths.conf ") == 1 { on = 1; next }
  on && !/^               / { exit }
  on && (k = index($0, "git checkout ")) { s = substr($0, k); sub(/, or add .*/, "", s); print s; exit }' <<< "$out")"
assert_eq "HARNESS-183 AC-5 premise: the damaged file is 0 bytes on disk and staged, and the committed one holds rules" \
  "0 on disk, 0 staged, the committed one holds the docs rule 1 time(s)" \
  "$(($(wc -c < "$H182_PC"))) on disk, $(git -C "$H182" cat-file -s :.claude/harness/paths.conf) staged, the committed one holds the docs rule $(exact_lines "$H182_LAST" "$(tr -d '\r' < "$H182_F/committed")") time(s)"
assert_eq "HARNESS-183 AC-5: the command in the BROKEN row, run as printed, leaves the committed bytes" \
  "exit 0, the committed bytes" "$(h183_after "$H183_CMD")"
assert_eq "HARNESS-183 AC-5 control: the same command without HEAD leaves the file damaged" \
  "exit 0, 0 bytes, not the committed ones" "$(h183_after "${H183_CMD/checkout HEAD --/checkout --}")"

# lib.sh and doctor each carry rules_whole, and doctor cannot load lib.sh. The
# damaged files above all lack the docs rule, so they do not show doctor's copy
# losing its `test` half; the guard's suite judges every kind of damage, and this
# makes what it finds true of both copies. Absent from both is not "the same", and
# a third copy, in the guard, would be one nobody compares (HARNESS-183 AC-4).
_l="$(extract_fn "$REPO_ROOT/.claude/hooks/lib.sh" rules_whole)"
_d="$(extract_fn "$REPO_ROOT/scripts/doctor.sh" rules_whole)"
_g="$(extract_fn "$REPO_ROOT/.claude/hooks/phase-guard.sh" rules_whole)"
assert_eq "HARNESS-183 AC-4: rules_whole() is defined in lib.sh and in doctor.sh, byte-identically, and not in phase-guard.sh" \
  "lib defined, doctor defined, same, guard has none" \
  "lib $([ -n "$_l" ] && printf defined || printf missing), doctor $([ -n "$_d" ] && printf defined || printf missing), $([ "$_l" = "$_d" ] && printf same || printf differs), guard has $([ -n "$_g" ] && printf 'one too' || printf none)"
rm -rf "${H182:?}"

summary "doctor"
