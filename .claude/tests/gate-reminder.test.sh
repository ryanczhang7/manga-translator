#!/usr/bin/env bash
# The Stop hook: does it stop a phase being closed without a gate run, and does
# it stay quiet about everything else?
#
# The second question is what this suite is mostly about, because the hook has
# been wrong about it twice.
#
# It first decided staleness from file mtimes, and a gate run writes coverage
# reports, build directories and bundler caches as it goes - so an ad-hoc
# verification run afterwards regenerated them and the hook blocked on
# `coverage/base.css` with a clean `git status`. Ignoring generated output fixed
# that. But mtimes were still the measure, and under `/advance-story` - which
# ends every invocation mid-story by design - "a tracked file is newer than the
# gate stamp" is the NORMAL state at the end of a phase. The hook fired at the
# end of GREEN on a mutation screenshot and at the end of GATES on a gate the
# machine had refused to launch, and both times the only way to clear it was to
# re-run a two-minute suite to satisfy a hook whose own text said "if you are
# intentionally stopping mid-story, say so explicitly" - which it cannot read.
#
# So the measure is now the PHASE, not the mtime: a gate run newer than the last
# phase change means this phase's obligation has been met, and the result of
# that run is already recorded in the story. Anything else the hook has to say -
# a failure, an environment-blocked gate, code touched since - it says without
# blocking. It blocks on one thing only: closing a phase in which the gates
# were never run.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_fixture)"
trap 'rm -rf "$FIX"' EXIT

STAMP="$FIX/.claude/state/last-gate-run"
STATE="$FIX/.claude/state/current-story.env"

# The fixture's state file has always said `BRANCH=story/T-1-fixture`
# (set_phase, in _lib.sh) while `git init` left the checkout on `master`.
# Nothing read that mismatch, so it meant nothing. The branch narrowing ported
# below makes the hook WARN instead of blocking when the checkout is not the
# story's branch - which would otherwise turn every block in this file into a
# warn, for a reason none of them is about. So align the fixture with the state
# it already claims.
#
# This is a fixture correction, not a weakening: these cases are about the gate
# obligation, and they now assert it under a precondition that is legal. The
# mismatch itself has its own describe block at the end of the file.
git -C "$FIX" checkout -q -B story/T-1-fixture 2>/dev/null

# hook [stop_hook_active]   Runs the real hook and echoes its raw output.
hook() {
  printf '{"stop_hook_active":%s}' "${1:-false}" \
    | CLAUDE_PROJECT_DIR="$FIX" bash "$REPO_ROOT/.claude/hooks/gate-reminder.sh" 2>&1
}

# unwrap <json> <key>   The string value of <key>, far enough unescaped to
# assert on. Trimming at the FIRST `"` is not good enough: both messages quote
# the hook's own vocabulary, and a helper that stops at `\"fix it\"` silently
# asserts against half a sentence.
unwrap() {
  local r BS
  BS=$(printf '\134')
  r="${1#*$2\":\"}"
  r="${r%\"\}*}"
  r="${r//"${BS}n"/ }"
  r="${r//"${BS}\""/\'}"
  printf '%s' "$r"
}

# stop   The block reason, or nothing when the stop was allowed.
stop() {
  local out
  out="$(hook "${1:-false}")"
  case "$out" in
    *'"decision":"block"'*) ;;
    *) printf ''; return 0 ;;
  esac
  unwrap "$out" reason
}

# warned   The non-blocking message, or nothing when the hook said nothing.
warned() {
  local out
  out="$(hook)"
  case "$out" in
    *'"systemMessage":"'*) ;;
    *) printf ''; return 0 ;;
  esac
  unwrap "$out" systemMessage
}

assert_blocks() { # <label> <needle>
  local r; r="$(stop)"
  if [ -z "$r" ]; then _bad "blocks: $1" "the stop was allowed"
  else assert_contains "blocks: $1" "$2" "$r"; fi
}

assert_allows() { # <label>
  local r; r="$(stop)"
  if [ -z "$r" ]; then _ok "allows: $1"
  else _bad "allows: $1" "blocked with: $r"; fi
}

# assert_warns <label> <needle>   Says something, and lets the stop through.
assert_warns() {
  local r w
  r="$(stop)"
  [ -z "$r" ] || { _bad "warns: $1" "it blocked instead: $r"; return 0; }
  w="$(warned)"
  if [ -z "$w" ]; then _bad "warns: $1" "the hook said nothing at all"
  else assert_contains "warns: $1" "$2" "$w"; fi
}

# assert_silent <label>   Nothing to say, and nothing said.
assert_silent() {
  local r w
  r="$(stop)"
  [ -z "$r" ] || { _bad "silent: $1" "it blocked: $r"; return 0; }
  w="$(warned)"
  if [ -z "$w" ]; then _ok "silent: $1"
  else _bad "silent: $1" "it warned: $w"; fi
}

# stamp_run <result> [full]   A finished gate run inside the current phase: the
# whole fixture settles into the past - the state file with it, so the run lands
# after the phase change - and the stamp lands after that. Fixed dates rather
# than sleeps: mtime granularity is a whole second on some filesystems and a
# suite that races it fails at random.
stamp_run() {
  find "$FIX" -type f -exec touch -t 202001010000 {} + 2>/dev/null
  printf 'RESULT=%s\nWHEN=2020-06-01T00:00:00Z\nFULL=%s\n' "$1" "${2:-yes}" > "$STAMP"
  touch -t 202006010000 "$STAMP"
}

# phase_moved   The phase changed AFTER that run, which is the one thing that
# makes a recorded run stop counting.
phase_moved() { touch -t 202101010000 "$STATE"; }

# --- the phases it watches ---------------------------------------------------
describe "the hook only watches GREEN and GATES"

for ph in PLANNED RED REVIEW DONE; do
  set_phase "$FIX" "$ph"
  rm -f "$STAMP"
  assert_allows "$ph is not this hook's business"
done

set_phase "$FIX" ""
assert_allows "no active story"

# --- the one thing it blocks -------------------------------------------------
describe "a phase is not closed without a gate run in it"

set_phase "$FIX" GREEN
rm -f "$STAMP"
assert_blocks "the gates have never been run" "has not been run"

# A run from an earlier phase is not a run in this one. This is the case the
# old mtime rule could not see and the new rule exists for: GREEN's gate run
# says nothing about the source GATES then changed.
stamp_run pass
phase_moved
assert_blocks "the last run predates the current phase" "before the story entered GREEN"

set_phase "$FIX" GATES
stamp_run pass
phase_moved
assert_blocks "GATES is watched too" "before the story entered GATES"

# --- what it says without blocking ------------------------------------------
describe "everything else is said, not enforced"

set_phase "$FIX" GREEN
stamp_run pass
assert_silent "a passing run in this phase"

# H3, three occurrences: an orchestrator mutating production code to check the
# suite discriminates, then reverting it, has touched a tracked file after the
# gate run - deliberately, and the revert is the point. Worth saying; not worth
# a two-minute suite.
stamp_run pass
touch "$FIX/src/main.ts"
assert_warns "code touched since the run" "src/main.ts"

stamp_run pass
touch "$FIX/tests/main.test.ts"
assert_warns "a test touched since the run" "tests/main.test.ts"

# H17: `/advance-story` ends every invocation mid-story. A failing run whose
# result is already recorded in the story is not a reason to refuse the stop -
# the orchestrator's next move is a phase change or a dispatch, and it needs to
# be able to report first.
stamp_run fail
assert_warns "the recorded run failed" "FAILED"

# H16: the third state. The gate did not run at all, so neither "fix it" nor
# "go back to RED" applies, and the hook must name the path that does instead
# of a choice between two wrong ones.
stamp_run blocked
assert_warns "a gate the environment refused to launch" "BLOCKED"
w="$(warned)"
assert_contains "and it names the CI path" "CI" "$w"

# And it must name a section that will still be there. The hook told the agent
# to quote the CI run into `## Gate results` - which gates.sh REWRITES on every
# run, and which the non-negotiables say nobody else may touch. Following the
# hook meant writing evidence into the one section guaranteed to lose it, and
# check-boundaries.sh looks for that line by grepping the whole story, so
# nothing would have complained until the record was gone.
assert_contains "and points the evidence at ## Notes" "## Notes" "$w"
case "$w" in
  *"Gate results"*) _bad "does not send evidence to a section gates.sh rewrites" "it names ## Gate results: $w" ;;
  *) _ok "does not send evidence to a section gates.sh rewrites" ;;
esac

# --- a partial run does not close GATES -------------------------------------
describe "in GATES the obligation is a full run"

# --fast and --gate write the stamp too, and must not be able to discharge the
# phase whose whole job is the full suite. In GREEN they are exactly what
# /advance-story asks for, so there they count.
set_phase "$FIX" GATES
stamp_run pass no
assert_blocks "a partial run in GATES" "partial"

set_phase "$FIX" GREEN
stamp_run pass no
assert_silent "a --fast run in GREEN is what GREEN was asked for"

# An older stamp, written before gates.sh recorded FULL at all, is not evidence
# of a partial run. Fail open rather than blocking on a missing line.
set_phase "$FIX" GATES
find "$FIX" -type f -exec touch -t 202001010000 {} + 2>/dev/null
printf 'RESULT=pass\nWHEN=2020-06-01T00:00:00Z\n' > "$STAMP"
touch -t 202006010000 "$STAMP"
assert_silent "a stamp from an older gates.sh"

# --- the gates' own exhaust --------------------------------------------------
describe "generated output is not a code change"

# Every path here is gitignored, and every one of them is written BY a gate
# run: the coverage report, the build directory, the test runner's cache. A
# hook that mentions these mentions them forever, because running the gates
# again recreates them. `src/generated/` is the case a prune list in the hook
# cannot catch, which is why .gitignore is the authority instead.
printf 'node_modules/\ndist/\n.vitest/\ncoverage/\nsrc/generated/\n' > "$FIX/.gitignore"
git -C "$FIX" add .gitignore >/dev/null 2>&1
set_phase "$FIX" GREEN
stamp_run pass
mkdir -p "$FIX/coverage" "$FIX/dist/assets" "$FIX/.vitest/deps"
printf 'body{}\n'   > "$FIX/coverage/base.css"
printf 'x\n'        > "$FIX/dist/assets/app.js"
printf 'x\n'        > "$FIX/.vitest/deps/chunk.js"
assert_silent "a coverage report, a build directory and a runner cache"

stamp_run pass
mkdir -p "$FIX/src/generated"
printf 'export const x = 1\n' > "$FIX/src/generated/api.ts"
assert_silent "generated output nested inside a source directory"

# Vitest writes a screenshot under .vitest/attachments/ when a browser test
# FAILS - which is what happens during a deliberate mutation, the strongest
# verification this harness has.
stamp_run pass
mkdir -p "$FIX/.vitest/attachments"
printf 'PNG\n' > "$FIX/.vitest/attachments/3f2a9c1e.png"
assert_silent "a failure screenshot written by a deliberate mutation run"

# The floor: ignoring generated output must not stop it noticing real ones.
touch "$FIX/src/main.ts"
assert_warns "a real source change alongside generated output" "src/main.ts"

# --- prose the gates never read ---------------------------------------------
describe "a harness prompt is not code the gates judge"

# .claude/commands/advance-story.md classifies as harness, and until now that
# meant editing a command file counted as a code change - while editing a wiki
# page, one directory over, did not. No gate reads either. The set is the one
# gate_tree_hash covers, so the two stay in agreement.
set_phase "$FIX" GREEN
stamp_run pass
mkdir -p "$FIX/.claude/commands" "$FIX/.claude/hooks"
printf '# advance\n' > "$FIX/.claude/commands/advance-story.md"
assert_silent "a command prompt edited after the run"

stamp_run pass
printf 'x() { :; }\n' > "$FIX/.claude/hooks/lib.sh"
assert_warns "a hook edited after the run is still code" ".claude/hooks/lib.sh"

stamp_run pass
printf 'gate | unit | required | . | true\n' > "$FIX/.claude/harness/project.conf"
assert_warns "the gate manifest is still code" ".claude/harness/project.conf"

# --- the loop guard ----------------------------------------------------------
describe "the hook never loops on itself"

set_phase "$FIX" GREEN
rm -f "$STAMP"
r="$(stop true)"
assert_eq "stop_hook_active suppresses even the block" "" "$r"

# --- whose story is this, anyway? --------------------------------------------
describe "a session on another branch is told, not stopped"

# PORTED from manga-translator (MT-032 AC-4 / F-3), which measured this and
# fixed it downstream while upstream had nothing.
#
# `.claude/state/current-story.env` is global to the tree: it names one story
# for everything running in it, and the hook reads it with no notion of which
# session is asking. Measured downstream, a session on another branch doing
# something entirely unrelated was returned {"decision":"block"} and told to
# gate T-1, a story belonging to story/T-1-fixture. A hard stop caused by
# ANOTHER session's state is not cosmetic - it is a session that cannot finish -
# so the hook now says whose story it is and lets go.
#
# This matters more upstream than it did downstream: HARNESS-008 established
# that the phase lock is per-worktree, and HARNESS-009 will dispatch into more
# than one. Two things running in one tree is already the ordinary shape here -
# an orchestrator that dispatches a subagent and then runs a script is two.
#
# Both sources of "the story's branch" agree here on purpose: the state file
# says BRANCH=story/T-1-fixture and the story file's frontmatter says
# `branch: story/T-1-fixture`. Which one the hook reads is the implementer's
# choice; these assertions hold either way.
story "$FIX" T-1 GREEN </dev/null

git -C "$FIX" checkout -q -B unrelated-session 2>/dev/null
set_phase "$FIX" GREEN
rm -f "$STAMP"
assert_warns "a session on another branch is not blocked" "story/T-1-fixture"
w="$(warned)"
assert_contains "and the message names the branch it is actually on" \
  "unrelated-session" "$w"

# THE NEGATIVE CONTROL, and the reason it is here: this must NARROW the hook,
# not switch it off. A session ON the story's branch, in GREEN, with no gate run
# at all, is still stopped - exactly as it was before.
git -C "$FIX" checkout -q -B story/T-1-fixture 2>/dev/null
set_phase "$FIX" GREEN
rm -f "$STAMP"
assert_blocks "the story's own branch is still stopped" "has not been run"

# The same pair for the partial-run path, so that what changed is the BRANCH
# TEST rather than one code path that happened to be looked at.
git -C "$FIX" checkout -q -B unrelated-session 2>/dev/null
set_phase "$FIX" GATES
stamp_run pass no
assert_warns "a partial run in GATES, on another branch" "story/T-1-fixture"

git -C "$FIX" checkout -q -B story/T-1-fixture 2>/dev/null
set_phase "$FIX" GATES
stamp_run pass no
assert_blocks "a partial run in GATES, on the story's branch" "partial"

# --- a gate run already in flight (HARNESS-118) ------------------------------
describe "HARNESS-118: a gate run in flight is waited for, not demanded"

# Field report, fantasy-world-builder WORLD-055: one full gates.sh run, ten to
# fifteen minutes, and the hook blocked six times demanding `bash
# scripts/gates.sh` while that run held .claude/state/run.lock. gates.sh writes
# the stamp at the END of a run, so a run in flight looks exactly like no run.
# A second one would be refused by the run lock with exit 2.
#
# The live pid is a background sleep the suite owns and kills; the dead one is
# a sleep that has already been reaped, so kill -0 on it fails.
LOCK="$FIX/.claude/state/run.lock"
sleep 600 </dev/null >/dev/null 2>&1 & H118_LIVE=$!
sleep 0 </dev/null >/dev/null 2>&1 & H118_DEAD=$!
wait "$H118_DEAD" 2>/dev/null
trap 'kill "$H118_LIVE" 2>/dev/null; rm -rf "$FIX"' EXIT

# h118_lock <pid> <command>   Writes the lock as run-lock.sh writes it.
h118_lock() {
  printf 'pid\t%s\nstarted\t2026-11-19T21:00:00Z\ncommand\t%s\n' "$1" "$2" > "$LOCK"
}

# assert_lock_untouched <label> <pid> <command>   AC-9.
assert_lock_untouched() {
  local want got
  want="$(printf 'pid\t%s\nstarted\t2026-11-19T21:00:00Z\ncommand\t%s\nx' "$2" "$3")"
  if [ -f "$LOCK" ]; then got="$(cat "$LOCK"; printf x)"; else got="(no lock file)"; fi
  assert_eq "the hook left the lock as written: $1" "$want" "$got"
}

# assert_continues <label>   The raw output carries continue:true and no decision.
assert_continues() {
  local out; out="$(hook)"
  case "$out" in
    *'"decision"'*) _bad "continues: $1" "it carries a decision: $out" ;;
    *'"continue":true'*) _ok "continues: $1" ;;
    *) _bad "continues: $1" "no continue:true in: $out" ;;
  esac
}

# AC-1: the case the report measured.
set_phase "$FIX" GREEN
rm -f "$STAMP"
h118_lock "$H118_LIVE" "scripts/gates.sh"
assert_warns "AC-1: no stamp, a live gates lock" "in flight"
assert_continues "AC-1: no stamp, a live gates lock"
w="$(warned)"
assert_contains "AC-1: the message names the pid" "pid $H118_LIVE" "$w"
assert_contains "AC-1: and when it started" "2026-11-19T21:00:00Z" "$w"
assert_contains "AC-1: and its command" "scripts/gates.sh" "$w"
assert_contains "AC-1: and that its record lands when it exits" "when it exits" "$w"
assert_contains "AC-1: and what it would otherwise have said" "has not been run" "$w"
assert_lock_untouched "AC-1" "$H118_LIVE" "scripts/gates.sh"

# AC-2: the other two blocks.
set_phase "$FIX" GATES
stamp_run pass
phase_moved
h118_lock "$H118_LIVE" "scripts/gates.sh"
assert_warns "AC-2: a stamp older than GATES, a live gates lock" "in flight"
assert_continues "AC-2: a stamp older than GATES, a live gates lock"
# R-1 (diff review round 1, finding 1): a FULL run in flight in GATES is the
# run GATES owes, so it must not be called partial.
w="$(warned)"
case "$w" in
  *"will not discharge"*) _bad "AC-2: a full run in flight in GATES is not called partial" "$w" ;;
  *"in flight"*) _ok "AC-2: a full run in flight in GATES is not called partial" ;;
  *) _bad "AC-2: a full run in flight in GATES is not called partial" "no in-flight message: $w" ;;
esac

set_phase "$FIX" GATES
stamp_run pass no
h118_lock "$H118_LIVE" "scripts/gates.sh"
assert_warns "AC-2: a partial stamp in GATES, a live full run" "in flight"
assert_lock_untouched "AC-2" "$H118_LIVE" "scripts/gates.sh"

# AC-3: a partial run in flight in GATES is waited for, and named as partial.
set_phase "$FIX" GATES
rm -f "$STAMP"
h118_lock "$H118_LIVE" "scripts/gates.sh --fast"
assert_warns "AC-3: a live --fast run in GATES" "in flight"
w="$(warned)"
assert_contains "AC-3: and it says that run will not discharge GATES" "will not discharge GATES" "$w"
assert_contains "AC-3: and names the command with its argument" "scripts/gates.sh --fast" "$w"

# The same --fast run in GREEN is what GREEN asks for: no partial sentence.
set_phase "$FIX" GREEN
rm -f "$STAMP"
h118_lock "$H118_LIVE" "scripts/gates.sh --fast"
w="$(warned)"
case "$w" in
  *"will not discharge"*) _bad "AC-3: in GREEN a --fast run is not called partial" "$w" ;;
  *"in flight"*) _ok "AC-3: in GREEN a --fast run is not called partial" ;;
  *) _bad "AC-3: in GREEN a --fast run is not called partial" "no in-flight message: $w" ;;
esac

# AC-4: a dead pid is a stale lock, not a run.
set_phase "$FIX" GREEN
rm -f "$STAMP"
h118_lock "$H118_DEAD" "scripts/gates.sh"
assert_blocks "AC-4: a gates lock whose pid is not running" "has not been run"
assert_lock_untouched "AC-4" "$H118_DEAD" "scripts/gates.sh"

# AC-5: a self-test holding the lock writes no gate stamp.
h118_lock "$H118_LIVE" "scripts/selftest.sh"
assert_blocks "AC-5: a live lock held by selftest.sh" "has not been run"
h118_lock "$H118_LIVE" "scripts/gates.shx"
assert_blocks "AC-5: a command that only starts with the gates name" "has not been run"
assert_lock_untouched "AC-5" "$H118_LIVE" "scripts/gates.shx"

# AC-6: a lock with no usable pid.
printf 'pid\t\nstarted\t2026-11-19T21:00:00Z\ncommand\tscripts/gates.sh\n' > "$LOCK"
assert_blocks "AC-6: a lock recording no pid" "has not been run"
printf 'pid\t%sx\nstarted\t2026-11-19T21:00:00Z\ncommand\tscripts/gates.sh\n' "$H118_LIVE" > "$LOCK"
assert_blocks "AC-6: a lock whose pid is not a number" "has not been run"
printf 'garbage\n' > "$LOCK"
assert_blocks "AC-6: a lock that is not a record at all" "has not been run"

# AC-7: no lock, as before.
rm -f "$LOCK"
assert_blocks "AC-7: no lock file" "has not been run"
[ -e "$LOCK" ] && _bad "AC-9: the hook created no lock" "$LOCK exists" || _ok "AC-9: the hook created no lock"

# AC-8: a lock never makes the hook say something it would not otherwise say.
set_phase "$FIX" GREEN
stamp_run pass
h118_lock "$H118_LIVE" "scripts/gates.sh"
assert_silent "AC-8: a passing run in this phase, with a live gates lock"
assert_lock_untouched "AC-8" "$H118_LIVE" "scripts/gates.sh"
rm -f "$LOCK"

kill "$H118_LIVE" 2>/dev/null

# --- a full run made before GATES, on the tree GATES holds (HARNESS-134) ------
describe "HARNESS-134 AC-3: in GATES a full run on the unchanged tree stands, whenever it was made"

# GREEN now closes with the full gate run, and the move to GATES rewrites
# current-story.env after it, so every stop in GATES would be blocked with
# "happened before the story entered GATES". The phase change stood in for
# "has this phase's code been judged"; the stamp's TREE line is the real
# answer. The main case is red until the hook reads it. The five controls are
# the cases where any doubt must still block, with the message it blocks with
# today; they pass on arrival, and DV-1 (GATES) earns the main case by putting
# the clock back.
#
# The hash is computed here by the REAL lib.sh over the fixture, exactly as the
# hook will compute it, and refused if it is not a hash: two empty strings, or
# two `unavailable`s, are equal and prove nothing.

# rhash   gate_tree_hash over FIX, or `unavailable`.
rhash() { ( cd "$FIX" && CLAUDE_PROJECT_DIR="$FIX" bash -c '. "$1/.claude/hooks/lib.sh" && gate_tree_hash' _ "$REPO_ROOT" 2>/dev/null ); }
H134_HASH='^[0-9a-f]{40}([0-9a-f]{24})?$'

# stamp134 <full> <tree-lines> [result]   A finished run (a pass unless
# <result> says otherwise), made BEFORE the phase
# changed: everything settles into 2020, the stamp lands in mid-2020 with
# FULL=<full> and <tree-lines> (printf-expanded, may be empty), and the state
# file moves to 2021. stamp_run and phase_moved, with the TREE line added.
stamp134() {
  find "$FIX" -type f -exec touch -t 202001010000 {} + 2>/dev/null
  printf 'RESULT=%s\nWHEN=2020-06-01T00:00:00Z\nFULL=%s\n%b' "${3:-pass}" "$1" "$2" > "$STAMP"
  touch -t 202006010000 "$STAMP"
  phase_moved
}

git -C "$FIX" checkout -q -B story/T-1-fixture 2>/dev/null
rm -f "$LOCK"
set_phase "$FIX" GATES
H134_T="$(rhash)"
if [[ $H134_T =~ $H134_HASH ]]; then _ok "AC-3 fixture precondition: gate_tree_hash over the fixture is a hash"
else _bad "AC-3 fixture precondition: gate_tree_hash over the fixture is a hash" "got: [$H134_T]"; fi

stamp134 yes "TREE=$H134_T\n"
assert_eq "AC-3 fixture precondition: the stamp is older than current-story.env" yes \
  "$([ "$STATE" -nt "$STAMP" ] && printf yes || printf no)"
assert_allows "AC-3: GATES, FULL=yes, TREE equal to gate_tree_hash now, the run made before the phase change"
stamp134 yes "TREE=$H134_T\n"
assert_silent "AC-3 (C-2): and with a passing run and nothing changed since, it says nothing either"

# (a) A tracked gated file edited since the run: TREE no longer matches.
stamp134 yes "TREE=$H134_T\n"
printf 'export const x = 134\n' > "$FIX/src/main.ts"
assert_blocks "AC-3 control (a): a tracked source file edited since the run" "before the story entered GATES"
printf 'export const x = 1\n' > "$FIX/src/main.ts"
assert_eq "AC-3 control (a): restoring the file restores the hash (fixture precondition)" "$H134_T" "$(rhash)"

# (b) The same matching TREE on a partial run.
stamp134 no "TREE=$H134_T\n"
assert_blocks "AC-3 control (b): the same TREE with FULL=no" "before the story entered GATES"

# (c) A stamp an older gates.sh wrote: no TREE line; and one with TREE empty.
stamp134 yes ""
assert_blocks "AC-3 control (c): a full stamp with no TREE line" "before the story entered GATES"
stamp134 yes "TREE=\n"
assert_blocks "AC-3 control (c): a full stamp whose TREE is empty" "before the story entered GATES"

# (d) GREEN is excluded: on a return from GATES the code is about to change.
set_phase "$FIX" GREEN
stamp134 yes "TREE=$H134_T\n"
assert_blocks "AC-3 control (d): the same matching stamp while the phase is GREEN" "before the story entered GREEN"
set_phase "$FIX" GATES

# (e) The hash unavailable: no repository. Twice - with the TREE the run
# recorded, and with TREE=unavailable, which is EQUAL to what gate_tree_hash
# prints with no repository and must still block.
mv "$FIX/.git" "$FIX/.git-h134"
export GIT_CEILING_DIRECTORIES="${FIX%/*}"
assert_eq "AC-3 control (e): with .git moved away gate_tree_hash prints unavailable (fixture precondition)" \
  unavailable "$(rhash)"
stamp134 yes "TREE=$H134_T\n"
assert_blocks "AC-3 control (e): no repository, the stamp's TREE a real hash" "before the story entered GATES"
stamp134 yes "TREE=unavailable\n"
assert_blocks "AC-3 control (e): no repository, TREE=unavailable equal to what the hash prints" "before the story entered GATES"
unset GIT_CEILING_DIRECTORIES
mv "$FIX/.git-h134" "$FIX/.git"

# TREE=unavailable with the repository back: unavailable is never a match.
stamp134 yes "TREE=unavailable\n"
assert_blocks "AC-3 control: TREE=unavailable with a repository present" "before the story entered GATES"

# A carried-over full run that did NOT pass is said, not hidden (C-2; diff
# review round 1, finding 2; R-1). The same matching FULL=yes stamp, older
# than the phase change, with RESULT=fail and then RESULT=blocked:
# full_run_stands is true, so the block is skipped, and the existing
# non-blocking note must still be printed. An early "exit 0 when
# full_run_stands" keeps every case above green and fails these. The needle is
# the note's own opening, anchored at the start of the message: a floating
# "FAILED" or "BLOCKED" would also match a later note that merely mentions it.

# assert_note_opens <label> <prefix>   What the hook said begins with <prefix>.
assert_note_opens() {
  local w; w="$(warned)"
  case "$w" in
    "$2"*) _ok "$1" ;;
    *) _bad "$1" "expected to begin with: $2
actual:                $w" ;;
  esac
}
stamp134 yes "TREE=$H134_T\n" fail
assert_warns "R-1: GATES, a matching full run made before the phase change that FAILED" "FAILED"
stamp134 yes "TREE=$H134_T\n" fail
assert_note_opens "R-1: and the FAILED note is said as it is today, not hidden by the stamp standing" \
  "The last gate run for story T-1 FAILED, and that result is recorded in the story."
stamp134 yes "TREE=$H134_T\n" blocked
assert_warns "R-1: GATES, a matching full run made before the phase change that was BLOCKED" "BLOCKED"
stamp134 yes "TREE=$H134_T\n" blocked
assert_note_opens "R-1: and the BLOCKED note is said as it is today, not hidden by the stamp standing" \
  "The last gate run for story T-1 reported BLOCKED: the environment refused to launch a required gate"

# ===========================================================================
# HARNESS-160: in GREEN, a fresh unfinished feature-developer is said, not
# blocked
# ===========================================================================
#
# HARNESS-159 read 190 Stop-hook blocks: 172 were never owed, and 47 of them
# were GREEN's orchestrator waiting on its own background developer, which
# closes with the full gate run. The signal (the story's Contract C-1): in
# <transcript_path minus .jsonl>/subagents/, an agent-<id>.meta.json that says
# "agentType":"feature-developer" and holds no "finished", whose agent-<id>.jsonl
# was modified no more than 60 s ago and whose first record is timestamped
# after the story entered GREEN (the state file's mtime). In GREEN, with the
# "before the phase" text and the signal, the block is said instead.
#
# Every output below is compared WHOLE with a literal written here (C-6), never
# with text taken from the hook. The transcripts live in $TX, outside the
# fixture, so stamp_run's `find $FIX ... touch` never moves their clocks and
# no gated path changes. Ages keep 20 s or more of margin around 60 (C-5): 30
# for fresh, 120 for stale, three days for "silent for days".
#
# THE RED SHAPE. Today the hook has no signal reader, so every case that must
# be SAID blocks with the before text; every case that must BLOCK already
# does - those pin today's behaviour, and are earned by DV-1 (GATES), which
# makes the new function return 0 always. Nothing here is conditional: RED and
# GREEN execute the same number of assertions.

git -C "$FIX" checkout -q -B story/T-1-fixture 2>/dev/null
rm -f "$LOCK"
TX="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'kill "$H118_LIVE" 2>/dev/null; rm -rf "$FIX" "$TX"' EXIT

H160_ID="a1b2c3d4e5f6a7b8c"
H160_DESC="T-1 GREEN: make the tests pass"
TAB=$'\t'

# --- the literals (C-6; the block texts as the hook prints them today) ------

# h160_before <PHASE>   The "before the phase" text, as the JSON carries it.
h160_before() {
  printf '%s%s%s' 'The last gate run for story T-1 happened before the story entered ' "$1" \
    ', so nothing has judged the code this phase produced. Run the gates:\n\n  bash scripts/gates.sh                             in GATES: the full run, recorded in the story\n  bash scripts/attest.sh -- bash scripts/gates.sh   in GREEN: the one full run that closes it'
}
# h160_block_before <PHASE>   The whole block line for that text.
h160_block_before() { printf '{"decision":"block","reason":"%s"}' "$(h160_before "$1")"; }
H160_BLOCK_ATALL='{"decision":"block","reason":"The gate suite has not been run for story T-1 at all.\n\n  bash scripts/gates.sh                             in GATES: the full run, recorded in the story\n  bash scripts/attest.sh -- bash scripts/gates.sh   in GREEN: the one full run that closes it\n\nA phase does not close on the claim that the code is fine."}'
H160_BLOCK_PARTIAL='{"decision":"block","reason":"The last gate run for story T-1 was a partial one - --fast, --gate or --required. GATES is the phase the full suite exists for, and a partial run is not recorded in the story because it is not evidence of anything:\n\n  bash scripts/gates.sh"}'
H160_BLOCK_GREEN="$(h160_block_before GREEN)"
H160_BLOCK_GATES="$(h160_block_before GATES)"
# h160_said <id> <description as the JSON carries it>   AC-2's whole line.
h160_said() {
  printf '{"continue":true,"systemMessage":"%s\\n\\nSaid rather than enforced: feature-developer %s (%s) is still running in this session, launched after story T-1 entered GREEN, and the record of its closing gate run lands in the story when it ends."}' \
    "$(h160_before GREEN)" "$1" "$2"
}
H160_SAID="$(h160_said "$H160_ID" "$H160_DESC")"

# --- the fixtures ------------------------------------------------------------

# h160_session <name>   A fresh session transcript $TX/<name>.jsonl and its
# empty subagents/ directory; prints the transcript_path.
h160_session() {
  rm -rf "$TX/$1" "$TX/$1.jsonl"
  mkdir -p "$TX/$1/subagents"
  printf '{"type":"user","timestamp":"2026-11-27T00:40:00.000Z"}\n' > "$TX/$1.jsonl"
  printf '%s' "$TX/$1.jsonl"
}

# h160_meta <agentType|-> <finished: yes|no> [description|-]   A meta line as
# the runtime writes it (C-1's example): one line, no trailing newline when
# written by h160_pair. `-` leaves the key out.
h160_meta() {
  local t="" d="" f="" desc="${3-$H160_DESC}"
  [ "$1" = - ] || t="\"agentType\":\"$1\","
  [ "$desc" = - ] || d="\"description\":\"$desc\","
  [ "$2" = yes ] && f=',"finished":true'
  printf '{%s"isBuiltIn":false,%s"toolUseId":"toolu_01H160","spawnDepth":1,"requestShape":"background","requestNonInteractive":true,"model":"opus","pickedEffortModel":"claude-opus-5-5"%s}' \
    "$t" "$d" "$f"
}

# h160_first [timestamp]   A first transcript record. Its prompt quotes an
# OLDER timestamp, JSON-escaped, before the record's own: only the literal
# "timestamp":" counts (C-5), so a reader that takes the escaped one blocks.
h160_first() {
  printf '{"parentUuid":null,"isSidechain":true,"type":"user","message":{"role":"user","content":"T-1 GREEN. Earlier: \\"timestamp\\":\\"2020-01-01T00:00:00.000Z\\""},"uuid":"u-160","timestamp":"%s"}' \
    "${1:-2026-11-27T00:47:12.117Z}"
}

# h160_pair <session> <id> <meta text> <first line> <age seconds>
# agent-<id>.meta.json holds <meta text> exactly; agent-<id>.jsonl holds the
# first line and one more record, last modified <age> seconds before now (a
# negative age is in the future).
h160_pair() {
  local d="$TX/$1/subagents" now
  printf '%s' "$3" > "$d/agent-$2.meta.json"
  printf '%s\n{"type":"assistant","timestamp":"2026-11-27T00:47:20.000Z"}\n' "$4" > "$d/agent-$2.jsonl"
  now="$(date +%s)"
  touch -d "@$((now - $5))" "$d/agent-$2.jsonl"
}

# h160_good <session>   The signal present: one unfinished feature-developer,
# its transcript modified 30 s ago and begun after the state file's 2021.
h160_good() { h160_pair "$1" "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" 30; }

# h160_input <transcript_path JSON body | ->   A Stop input; `-` sends none.
# No `cwd`: that would move HARNESS_ROOT (lib.sh, _session_root).
h160_input() {
  if [ "$1" = - ]; then
    printf '%s' '{"session_id":"s-160","hook_event_name":"Stop","stop_hook_active":false}'
  else
    printf '{"session_id":"s-160","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":false}' "$1"
  fi
}

# h160_hook <transcript_path JSON body | ->   The real hook's whole output.
h160_hook() {
  h160_input "$1" | CLAUDE_PROJECT_DIR="$FIX" bash "$REPO_ROOT/.claude/hooks/gate-reminder.sh" 2>&1
}

# h160_esc <path>   The path with every `/` sent JSON-escaped as `\/` (C-5):
# valid JSON on every platform, and a value json_plain declines, so the hook
# takes the json_get_string path. A variable holds the backslash: in a
# replacement, `\\/` is unescaped differently across bash versions.
h160_esc() { local bs='\'; printf '%s' "${1//\//$bs/}"; }

# The stamp states (C-7's `stamp`), each with no run.lock.
h160_green_older() { set_phase "$FIX" GREEN; rm -f "$LOCK"; stamp_run pass; phase_moved; }
h160_gates_older() { set_phase "$FIX" GATES; rm -f "$LOCK"; stamp_run pass; phase_moved; }
h160_gates_partial() { set_phase "$FIX" GATES; rm -f "$LOCK"; stamp_run pass no; }

# ---------------------------------------------------------------------------
describe "HARNESS-160 AC-1: every owed case still blocks, byte for byte"

# C-2, line 1: the hook's first block; no subagents/ directory at all.
set_phase "$FIX" GREEN; rm -f "$LOCK" "$STAMP"
printf '{}\n' > "$TX/nosub.jsonl"; rm -rf "$TX/nosub"
assert_eq "AC-1: GREEN, no gate stamp, no subagents/ directory blocks with the 'at all' text" \
  "$H160_BLOCK_ATALL" "$(h160_hook "$TX/nosub.jsonl")"

# C-2, rows 8, 29, 77, 91, 145, 158, 185: the developer had finished.
h160_green_older; TP="$(h160_session owed)"
h160_pair owed "$H160_ID" "$(h160_meta feature-developer yes)" "$(h160_first)" 30
assert_eq "AC-1: GREEN, stamp older than the phase, the only developer finished, blocks (rows 8, 29, 77, 91, 145, 158, 185)" \
  "$H160_BLOCK_GREEN" "$(h160_hook "$TP")"

# C-2, rows 15, 43: a9b887cc, never finished, silent for days.
h160_green_older; TP="$(h160_session owed)"
h160_pair owed a9b887cc "$(h160_meta feature-developer no)" "$(h160_first)" 259200
assert_eq "AC-1: GREEN, stamp older, the only unfinished subagent silent for days, blocks (rows 15, 43)" \
  "$H160_BLOCK_GREEN" "$(h160_hook "$TP")"

# C-2, rows 14, 32, 116, 127, 134, 135, 149: GATES, a full stamp whose TREE is
# not this tree, a9b887cc silent beside it.
set_phase "$FIX" GATES; rm -f "$LOCK"
stamp134 yes "TREE=0000000000000000000000000000000000000000\n"
TP="$(h160_session owed)"
h160_pair owed a9b887cc "$(h160_meta feature-developer no)" "$(h160_first)" 259200
assert_eq "AC-1: GATES, stamp older, the tree moved, nothing in flight, blocks (rows 14, 32, 116, 127, 134, 135, 149)" \
  "$H160_BLOCK_GATES" "$(h160_hook "$TP")"

# C-2, row 19: only a partial run was called, and with no run.lock it blocks.
set_phase "$FIX" GATES; rm -f "$LOCK"; stamp_run pass no; phase_moved
TP="$(h160_session owed)"
assert_eq "AC-1: GATES, stamp older, only a partial run called and no run.lock, blocks (row 19)" \
  "$H160_BLOCK_GATES" "$(h160_hook "$TP")"

# C-2, row 188: the last run partial, nothing in flight.
h160_gates_partial; TP="$(h160_session owed)"
h160_pair owed "$H160_ID" "$(h160_meta feature-developer yes)" "$(h160_first)" 30
assert_eq "AC-1: GATES, the last run partial, nothing in flight, blocks with the partial text (row 188)" \
  "$H160_BLOCK_PARTIAL" "$(h160_hook "$TP")"

# ---------------------------------------------------------------------------
describe "HARNESS-160 AC-2: a fresh unfinished developer in GREEN is said, not blocked"

h160_green_older; TP="$(h160_session s160)"; h160_good s160
assert_eq "AC-2: GREEN, stamp older, a fresh unfinished feature-developer: said, naming it, and no decision" \
  "$H160_SAID" "$(h160_hook "$TP")"

# The control: "finished":true put back.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer yes)" "$(h160_first)" 30
assert_eq "AC-2 control: the same state with \"finished\":true put back blocks" \
  "$H160_BLOCK_GREEN" "$(h160_hook "$TP")"

# C-6: the description, and the two words when there is none to name.
TP="$(h160_session s160)"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no -)" "$(h160_first)" 30
assert_eq "AC-2 (C-6): a meta with no description is said with '(no description)'" \
  "$(h160_said "$H160_ID" "no description")" "$(h160_hook "$TP")"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no "")" "$(h160_first)" 30
assert_eq "AC-2 (C-6): an empty description is said with '(no description)'" \
  "$(h160_said "$H160_ID" "no description")" "$(h160_hook "$TP")"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no 'a \"quoted\" task')" "$(h160_first)" 30
assert_eq "AC-2 (C-6): a description holding a backslash is said with '(no description)'" \
  "$(h160_said "$H160_ID" "no description")" "$(h160_hook "$TP")"

# C-3: several qualifying pairs - the first in glob order is named.
TP="$(h160_session s160)"
h160_pair s160 b0000000000000002 "$(h160_meta feature-developer no "second")" "$(h160_first)" 30
h160_pair s160 a0000000000000001 "$(h160_meta feature-developer no "first")" "$(h160_first)" 30
assert_eq "AC-2 (C-3): with two fresh developers, the first agent-<id> in glob order is named" \
  "$(h160_said a0000000000000001 first)" "$(h160_hook "$TP")"

# C-5: transcript_path with JSON-escaped slashes (the json_get_string path).
TP="$(h160_session s160)"; h160_good s160
assert_eq "AC-2 (C-5): a transcript_path sent with escaped slashes is read and said" \
  "$H160_SAID" "$(h160_hook "$(h160_esc "$TP")")"

# C-5: the meta's line end - a CR, or a newline, after the closing brace. The
# CR is held in a variable: Git Bash (5.3, cygwin) fails to parse a $'\r\n'
# that follows a "$(...)" on a line holding another one (measured: "unexpected
# EOF while looking for matching `)'").
H160_CR=$'\r'
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)$H160_CR"$'\n' "$(h160_first)" 30
assert_eq "AC-2 (C-5): a meta line ending CRLF is still one line of JSON, and said" \
  "$H160_SAID" "$(h160_hook "$TP")"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)"$'\n' "$(h160_first)" 30
assert_eq "AC-2 (C-5): a meta line with a trailing newline is said" \
  "$H160_SAID" "$(h160_hook "$TP")"

# C-5: a first-record timestamp with no fraction of a second.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2026-11-27T00:47:12Z)" 30
assert_eq "AC-2 (C-5): a first record stamped ...SSZ with no fraction is said" \
  "$H160_SAID" "$(h160_hook "$TP")"

# C-5: the UTC pair. The state file at 2021-01-01T00:00:00Z exactly; the hook
# runs in UTC-6, so a reader that renders local time takes the state file for
# 2020-12-31T18:00:00 and says both.
h160_green_older; touch -d @1609459200 "$STATE"
TP="$(h160_session s160)"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2021-01-01T00:00:30.000Z)" 30
assert_eq "AC-2 (C-5): TZ=XXX6, a first record 30 s after the phase change in UTC is said" \
  "$H160_SAID" "$(TZ=XXX6 h160_hook "$TP")"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2020-12-31T23:59:30.000Z)" 30
assert_eq "AC-2 (C-5): TZ=XXX6, a first record 30 s before the phase change in UTC blocks" \
  "$H160_BLOCK_GREEN" "$(TZ=XXX6 h160_hook "$TP")"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2021-01-01T00:00:00.900Z)" 30
assert_eq "AC-2 (C-5): a first record in the same second as the phase change is a doubt, and blocks" \
  "$H160_BLOCK_GREEN" "$(TZ=XXX6 h160_hook "$TP")"

# ---------------------------------------------------------------------------
describe "HARNESS-160 AC-3: any doubt blocks, and each doubt repaired is said"

# h160_doubt <label> <transcript_path|->   The state must block exactly as today.
h160_doubt() { assert_eq "AC-3: $1 blocks" "$H160_BLOCK_GREEN" "$(h160_hook "$2")"; }
# h160_repaired <label> <transcript_path>   The same fixture, the doubt repaired.
h160_repaired() { assert_eq "AC-3 control: $1, repaired, is said" "$H160_SAID" "$(h160_hook "$2")"; }

h160_green_older; TP="$(h160_session s160)"

# (1) finished.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer yes)" "$(h160_first)" 30
h160_doubt "the meta holds \"finished\":true" "$TP"
h160_good s160; h160_repaired "the meta holds \"finished\":true" "$TP"
# C-5: any "finished" key at all is a doubt.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no | sed 's/}$/,"finished": true}/')" "$(h160_first)" 30
h160_doubt "(C-5) the meta holds \"finished\": true, with a space" "$TP"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no | sed 's/}$/,"finished":false}/')" "$(h160_first)" 30
h160_doubt "(C-5) the meta holds \"finished\":false" "$TP"

# (2) the transcript last modified more than 60 s ago.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" 120
h160_doubt "the transcript last modified 120 s ago" "$TP"
h160_good s160; h160_repaired "the transcript last modified 120 s ago" "$TP"
# C-5: a modification time in the future is a doubt.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" -120
h160_doubt "(C-5) the transcript modified 120 s in the future" "$TP"

# (3) the first record older than the story's entry into GREEN (2021).
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2020-06-01T00:00:00.000Z)" 30
h160_doubt "the first record older than the phase change" "$TP"
h160_good s160; h160_repaired "the first record older than the phase change" "$TP"
# C-5: no usable timestamp in the first record.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" '{"type":"user","uuid":"u-160"}' 30
h160_doubt "(C-5) a first record with no timestamp" "$TP"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" \
  '{"type":"user","message":{"content":"see \"timestamp\":\"2026-11-27T00:47:12.117Z\""}}' 30
h160_doubt "(C-5) a first record whose only timestamp is escaped inside the prompt" "$TP"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" '{"type":"user","timestamp":"2026-11-27 00:47:12"}' 30
h160_doubt "(C-5) a first record whose timestamp has another shape" "$TP"
# HARNESS-160 R-2 (diff review round 1, finding 2): C-5 reads only a stamp
# ending Z or .digits Z, as UTC. One with an offset is a doubt; a reader that
# took its first 19 characters would read 00:47:12+02:00 as 00:47:12Z.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2026-11-27T00:47:12+02:00)" 30
h160_doubt "(C-5) a first record stamped ...T00:47:12+02:00, an offset and not Z" "$TP"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first 2026-11-27T00:47:12Z)" 30
h160_repaired "(C-5) a first record stamped ...T00:47:12+02:00, an offset and not Z" "$TP"

# (4) the agent type.
h160_pair s160 "$H160_ID" "$(h160_meta test-developer no)" "$(h160_first)" 30
h160_doubt "the meta's agentType is test-developer" "$TP"
h160_good s160; h160_repaired "the meta's agentType is test-developer" "$TP"
h160_pair s160 "$H160_ID" "$(h160_meta - no)" "$(h160_first)" 30
h160_doubt "the meta has no agentType" "$TP"
h160_good s160; h160_repaired "the meta has no agentType" "$TP"

# (5) the meta unreadable, or not JSON.
h160_pair s160 "$H160_ID" "" "$(h160_first)" 30
h160_doubt "an empty meta file" "$TP"
h160_good s160; h160_repaired "an empty meta file" "$TP"
rm -f "$TX/s160/subagents/agent-$H160_ID.meta.json"; mkdir "$TX/s160/subagents/agent-$H160_ID.meta.json"
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" 30 2>/dev/null
h160_doubt "a meta path that is a directory" "$TP"
rmdir "$TX/s160/subagents/agent-$H160_ID.meta.json"
h160_good s160; h160_repaired "a meta path that is a directory" "$TP"
h160_pair s160 "$H160_ID" "\"agentType\":\"feature-developer\",\"description\":\"$H160_DESC\"" "$(h160_first)" 30
h160_doubt "a meta line with no braces (not JSON)" "$TP"
h160_good s160; h160_repaired "a meta line with no braces (not JSON)" "$TP"
h160_pair s160 "$H160_ID" "{\"agentType\":\"feature-developer\","$'\n'"\"description\":\"$H160_DESC\"}" "$(h160_first)" 30
h160_doubt "a meta of more than one line (not one line of JSON)" "$TP"
h160_good s160; h160_repaired "a meta of more than one line (not one line of JSON)" "$TP"
# HARNESS-160 R-2 (diff review round 1, finding 2): the first line a complete
# {...} that would pass every other test on its own. The fixture above is
# stopped by the brace test before the second-line test is reached; these are
# stopped by the second-line test or by nothing.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)"$'\n''{"finished":true}' "$(h160_first)" 30
h160_doubt "(C-5) a meta whose first line is a complete {...} and whose second line is not empty" "$TP"
h160_good s160; h160_repaired "(C-5) a meta whose first line is a complete {...} and whose second line is not empty" "$TP"
# Finding 1: an empty second line is not the end of the file. Text on the
# third line is still more than one line of JSON.
h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)"$'\n\n''"finished":true}' "$(h160_first)" 30
h160_doubt "(C-5) a meta whose first line is a complete {...}, the second empty, the third not" "$TP"
h160_good s160; h160_repaired "(C-5) a meta whose first line is a complete {...}, the second empty, the third not" "$TP"

# HARNESS-169: a NUL anywhere in the meta is a doubt. A bash string cannot
# hold a NUL, so h160_pair writes the valid pair (30 s old) and h169_meta
# then overwrites the meta alone with printf, the NUL written as \0 in the
# FORMAT. Writing the meta does not move the transcript's clock.
# h169_meta <printf format> [args...]
h169_meta() {
  local fmt="$1"; shift
  h160_pair s160 "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" 30
  # shellcheck disable=SC2059  # the format IS the fixture: it carries the \0
  printf "$fmt" "$@" > "$TX/s160/subagents/agent-$H160_ID.meta.json"
}
H169_V="$(h160_meta feature-developer no)"
h169_meta '%s\n\0"finished":true}' "$H169_V"
h160_doubt "(HARNESS-169) a meta whose first line is a complete {...}, then LF, a NUL and text" "$TP"
h160_good s160; h160_repaired "(HARNESS-169) a meta whose first line is a complete {...}, then LF, a NUL and text" "$TP"
h169_meta '%s\0' "$H169_V"
h160_doubt "(HARNESS-169) a meta that is a complete {...} followed by one NUL and no newline" "$TP"
h160_good s160; h160_repaired "(HARNESS-169) a meta that is a complete {...} followed by one NUL and no newline" "$TP"
h169_meta '%s\0}' "${H169_V%\}}"
h160_doubt "(HARNESS-169) a meta with a NUL inside its first line, before the closing brace" "$TP"
h160_good s160; h160_repaired "(HARNESS-169) a meta with a NUL inside its first line, before the closing brace" "$TP"

# (6) the transcript file missing.
h160_good s160; rm -f "$TX/s160/subagents/agent-$H160_ID.jsonl"
h160_doubt "the developer's transcript missing" "$TP"
h160_good s160; h160_repaired "the developer's transcript missing" "$TP"

# (7) no transcript_path; one whose subagents/ does not exist.
h160_good s160
h160_doubt "an input with no transcript_path" -
# HARNESS-160 R-1: re-written so the control's pair is 30 s old at its run,
# not 30 s plus however long the doubt's hook run took.
h160_good s160
h160_repaired "an input with no transcript_path" "$TP"
printf '{}\n' > "$TX/nosub.jsonl"; rm -rf "$TX/nosub"
h160_doubt "a transcript_path whose subagents/ does not exist" "$TX/nosub.jsonl"
mkdir -p "$TX/nosub/subagents"; h160_good nosub
h160_repaired "a transcript_path whose subagents/ does not exist" "$TX/nosub.jsonl"
# C-5: a transcript_path that does not end in .jsonl is a doubt, even where
# the directory it would name exists.
h160_doubt "(C-5) a transcript_path not ending in .jsonl" "$TX/s160"

# (8) the developer is another session's.
TP="$(h160_session mine)"; h160_session theirs >/dev/null; h160_good theirs
h160_doubt "an unfinished developer in another session's subagents/" "$TP"
h160_good mine; rm -rf "$TX/theirs"
h160_repaired "an unfinished developer in another session's subagents/" "$TP"

# ---------------------------------------------------------------------------
describe "HARNESS-160 AC-4: GREEN's before-phase text and nothing else"

# HARNESS-160 R-1: the pair is 30 s old when written and the hook's limit is
# 60 s, so it is re-written immediately before every hook run below; written
# once at the top, three hook runs and four fixture steps could age it past
# 60 s on a loaded host and every assertion here would test a stale pair.
TP="$(h160_session s160)"
h160_gates_older; h160_good s160
assert_eq "AC-4: the signal present in GATES, the before text, blocks" \
  "$H160_BLOCK_GATES" "$(h160_hook "$TP")"
h160_gates_partial; h160_good s160
assert_eq "AC-4: the signal present in GATES, the partial text, blocks" \
  "$H160_BLOCK_PARTIAL" "$(h160_hook "$TP")"
set_phase "$FIX" GREEN; rm -f "$LOCK" "$STAMP"; touch -t 202101010000 "$STATE"
h160_good s160
assert_eq "AC-4: the signal present in GREEN with the 'at all' text (no stamp) blocks" \
  "$H160_BLOCK_ATALL" "$(h160_hook "$TP")"
h160_green_older; h160_good s160
assert_eq "AC-4 control: the same subagent fixture in GREEN, stamp older than the phase, is said" \
  "$H160_SAID" "$(h160_hook "$TP")"

# ---------------------------------------------------------------------------
describe "HARNESS-160 AC-5: the replay of HARNESS-159's 190 blocks"

H160_TSV="$TESTS_DIR/gate-reminder-blocks.tsv"

# rp_run <phase> <text> <stamp> <signal>   C-7's fixture for one state, no
# run.lock, and the hook's whole output on it. <text> follows from <stamp>.
rp_run() {
  local tp
  set_phase "$FIX" "$1"; rm -f "$LOCK"
  case "$3" in
    older) stamp_run pass; phase_moved ;;
    partial) stamp_run pass no ;;
  esac
  tp="$(h160_session replay)"
  case "$4" in
    present) h160_pair replay "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" 30 ;;
    stale) h160_pair replay "$H160_ID" "$(h160_meta feature-developer no)" "$(h160_first)" 259200 ;;
    other) h160_pair replay "$H160_ID" "$(h160_meta test-developer no)" "$(h160_first)" 30 ;;
    none) h160_pair replay "$H160_ID" "$(h160_meta feature-developer yes)" "$(h160_first)" 30 ;;
  esac
  h160_hook "$tp"
}

# rp_kind <output>   Which of the three outcomes an output is, by whole line.
rp_kind() {
  case "$1" in
    "$H160_SAID") printf said ;;
    "$H160_BLOCK_GREEN"|"$H160_BLOCK_GATES") printf 'blocked before' ;;
    "$H160_BLOCK_PARTIAL") printf 'blocked partial' ;;
    *) printf 'something else: %.120s' "$1" ;;
  esac
}

# replay_table <tsv>   C-7's whole check of <tsv>. Prints one line per
# failure and returns 1 if there was one. The hook runs once per distinct
# (phase, text, stamp, signal), and every row is judged against its state's
# output: said if and only if GREEN, before and present, blocked otherwise
# with the text its `text` column names.
replay_table() {
  local f="$1" line n=0 rows=0 owed=0 unowed=0 fails="" row ph tx st sg cl extra t ok var want got
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n+1))
    if [ "$n" = 1 ]; then
      [ "$line" = "row${TAB}phase${TAB}text${TAB}stamp${TAB}signal${TAB}class" ] \
        || fails="${fails}header: [$line]"$'\n'
      continue
    fi
    rows=$((rows+1))
    t="${line//[!$TAB]/}"
    if [ "${#t}" != 5 ]; then fails="${fails}row $rows: ${#t} tabs, want 5: [$line]"$'\n'; continue; fi
    IFS="$TAB" read -r row ph tx st sg cl extra <<<"$line"
    ok=1
    [ "$row" = "$rows" ] || { fails="${fails}line $n: row number [$row], want $rows"$'\n'; ok=0; }
    case "$ph" in GREEN|GATES) ;; *) fails="${fails}row $row: phase [$ph]"$'\n'; ok=0 ;; esac
    case "$tx" in before|partial) ;; *) fails="${fails}row $row: text [$tx]"$'\n'; ok=0 ;; esac
    case "$st" in older|partial) ;; *) fails="${fails}row $row: stamp [$st]"$'\n'; ok=0 ;; esac
    case "$sg" in present|stale|other|none) ;; *) fails="${fails}row $row: signal [$sg]"$'\n'; ok=0 ;; esac
    case "$cl" in
      owed) owed=$((owed+1)) ;;
      unowed) unowed=$((unowed+1)) ;;
      *) fails="${fails}row $row: class [$cl]"$'\n'; ok=0 ;;
    esac
    case "$tx:$st" in before:older|partial:partial) ;; *) fails="${fails}row $row: stamp [$st] does not follow from text [$tx]"$'\n'; ok=0 ;; esac
    [ "$cl:$sg" = owed:present ] && fails="${fails}row $row: an owed row with the signal present"$'\n'
    [ "$ok" = 1 ] || continue
    var="_rp_${ph}_${tx}_${st}_${sg}"
    if [ -z "${!var+x}" ]; then printf -v "$var" '%s' "$(rp_run "$ph" "$tx" "$st" "$sg")"; fi
    got="$(rp_kind "${!var}")"
    if [ "$ph:$tx:$sg" = GREEN:before:present ]; then want=said
    elif [ "$tx" = before ]; then want="blocked before"
    else want="blocked partial"; fi
    [ "$got" = "$want" ] || fails="${fails}row $row ($ph $tx $st $sg $cl): want $want, the hook gave $got"$'\n'
  done < "$f"
  [ "$rows" = 190 ] || fails="${fails}rows: $rows, want 190"$'\n'
  [ "$owed:$unowed" = 18:172 ] || fails="${fails}count: $owed owed and $unowed unowed, want 18 and 172"$'\n'
  printf '%s' "$fails"
  [ -z "$fails" ]
}

# The table read out of the document (C-7), before the hook is asked anything.
assert_eq "AC-5: the table's tallies are C-7's thirteen lines" \
  "$(sort <<'EOT'
51 GREEN before older present unowed
16 GREEN before older none unowed
2 GREEN before older other unowed
2 GREEN before older stale unowed
7 GREEN before older none owed
2 GREEN before older stale owed
97 GATES before older present unowed
1 GATES before older stale unowed
1 GATES before older none unowed
4 GATES before older none owed
4 GATES before older stale owed
2 GATES partial partial present unowed
1 GATES partial partial none owed
EOT
)" "$(awk -F'\t' 'NR > 1 { n[$2 " " $3 " " $4 " " $5 " " $6]++ } END { for (k in n) print n[k], k }' "$H160_TSV" | sort)"
assert_eq "AC-5: the owed rows are C-2's eighteen" \
  "8 14 15 19 29 32 43 77 91 116 127 134 135 145 149 158 185 188" \
  "$(awk -F'\t' 'NR > 1 && $6 == "owed" { printf "%s%s", s, $1; s = " " }' "$H160_TSV")"
assert_eq "AC-5: the 190 rows are 9 distinct states, so the hook runs 9 times" \
  9 "$(awk -F'\t' 'NR > 1 { k[$2 " " $3 " " $4 " " $5] = 1 } END { for (x in k) c++; print c }' "$H160_TSV")"

RP_OUT="$(replay_table "$H160_TSV")"; RP_RC=$?
assert_eq "AC-5: every owed row blocks, every GREEN before present row is said, every other row blocks" \
  "" "$RP_OUT"
assert_eq "AC-5: and replay_table exits 0 over the real table" 0 "$RP_RC"

# The control: one owed row (row 8, the first) flipped to unowed. Its outcome
# does not change - it blocks either way - so the count is what must catch it.
awk -F'\t' -v OFS='\t' 'NR > 1 && $6 == "owed" && !d { $6 = "unowed"; d = 1 } { print }' \
  "$H160_TSV" > "$TX/flipped.tsv"
RP_OUT="$(replay_table "$TX/flipped.tsv")"; RP_RC=$?
assert_eq "AC-5 control: a copy with row 8 flipped owed -> unowed fails replay_table" 1 "$RP_RC"
assert_eq "AC-5 control: and it fails on the 18 and 172, and on nothing else" \
  "count: 17 owed and 173 unowed, want 18 and 172" "$RP_OUT"

# ---------------------------------------------------------------------------
describe "HARNESS-160 AC-6: what it costs per stop"

# h160_count <prefix> <hook> <input>   trace_externals' table for the hook at
# <hook> run on <input> in FIX, counting nothing defined in it, its lib.sh or
# run-lock.sh (C-4's instrument). The traced run's own stdout is kept in
# $TX/<prefix>.out, so a cost labelled "said" can show it measured the said
# path (HARNESS-160 R-1): the redirection is the calling shell's, not traced.
h160_count() {
  h160_input "$3" | CLAUDE_PROJECT_DIR="$FIX" traced_bash "$TX/$1" "$2" >"$TX/$1.out" 2>/dev/null
  trace_externals "$TX/$1.trace" "$2" "$(dirname "$2")/lib.sh" "$REPO_ROOT/scripts/run-lock.sh"
}

# h160_cost <label> <exact|atmost> <n> <prefix>   The assertion: TOTAL is
# exactly <n>, or at most <n>; on failure the whole table.
h160_cost_verdict() { # <exact|atmost> <n> <table>
  local got; got="$(ext_count "$3" TOTAL)"
  case "$1" in
    exact) [ "$got" = "$2" ] && return 0 ;;
    atmost) [ -n "$got" ] && [ "$got" -le "$2" ] && return 0 ;;
  esac
  printf '%s %s, measured %s:\n%s' "$1" "$2" "$got" "$3"
}
h160_cost() { # <label> <exact|atmost> <n> <prefix>
  local tab v
  tab="$(h160_count "$4" "$REPO_ROOT/.claude/hooks/gate-reminder.sh" "$TP")"
  v="$(h160_cost_verdict "$2" "$3" "$tab")"
  if [ -z "$v" ]; then _ok "$1"; else _bad "$1" "$v"; fi
}

# Every trace below is fed the signal PRESENT: outside GREEN the function must
# not be reached at all, so the fixture that would make it work hardest
# proves the most.
TP="$(h160_session cost)"; h160_good cost

set_phase "$FIX" ""
h160_cost "AC-6: no story active (no state file) starts exactly the baseline's 3 processes" exact 3 c-none
: > "$STATE"; touch -t 202101010000 "$STATE"
h160_cost "AC-6: no story active (a state file declaring none) starts exactly 3" exact 3 c-empty
for ph in PLANNED RED REVIEW DONE; do
  set_phase "$FIX" "$ph"; stamp_run pass; phase_moved
  h160_cost "AC-6: $ph starts exactly the baseline's 3" exact 3 "c-$ph"
done

# C-4: GATES is held at exactly the baseline, state by state.
set_phase "$FIX" GATES; rm -f "$LOCK" "$STAMP"; touch -t 202101010000 "$STATE"
h160_cost "AC-6 (C-4): GATES, no stamp, exactly the baseline's 6" exact 6 c-gates-nostamp
h160_gates_older
h160_cost "AC-6 (C-4): GATES, stamp older, FULL=yes, no TREE, exactly the baseline's 8" exact 8 c-gates-older
set_phase "$FIX" GATES; stamp_run pass no; phase_moved
h160_cost "AC-6 (C-4): GATES, stamp older, FULL=no, exactly the baseline's 7" exact 7 c-gates-older-partial
h160_gates_partial
h160_cost "AC-6 (C-4): GATES, stamp newer, FULL=no (the partial block), exactly the baseline's 7" exact 7 c-gates-partial

# GREEN, the relaxed phase: at most three more than the baseline's 6.
set_phase "$FIX" GREEN; rm -f "$LOCK" "$STAMP"; touch -t 202101010000 "$STATE"
h160_cost "AC-6: GREEN, no stamp, the signal present: at most 6 + 3" atmost 9 c-green-nostamp
h160_green_older
# HARNESS-160 R-1: the pair written above is 30 s old and eleven traced runs
# have passed since; past 60 s these would measure the block path under a
# "said" label. Re-write it immediately before each traced run, and assert
# that the traced run itself said rather than blocked.
h160_good cost
h160_cost "AC-6: GREEN, stamp older, the signal present (said): at most 6 + 3" atmost 9 c-green-said
assert_eq "AC-6: the traced run counted as 'the signal present (said)' was said" \
  "$H160_SAID" "$(cat "$TX/c-green-said.out")"
TP_SAVE="$TP"; TP="$(h160_esc "$TP")"
h160_good cost
h160_cost "AC-6: GREEN, stamp older, the signal present, transcript_path escaped: at most 6 + 3" atmost 9 c-green-escaped
assert_eq "AC-6: the traced run counted as 'transcript_path escaped' was said" \
  "$H160_SAID" "$(cat "$TX/c-green-escaped.out")"
TP="$TP_SAVE"
h160_pair cost "$H160_ID" "$(h160_meta feature-developer yes)" "$(h160_first)" 30
h160_cost "AC-6: GREEN, stamp older, the signal in doubt (finished): at most 6 + 3" atmost 9 c-green-doubt

# C-4: one pair and three pairs cost the same.
h160_good cost
H160_ONE="$(ext_count "$(h160_count c-one "$REPO_ROOT/.claude/hooks/gate-reminder.sh" "$TP")" TOTAL)"
h160_pair cost b0000000000000002 "$(h160_meta feature-developer no)" "$(h160_first)" 30
h160_pair cost c0000000000000003 "$(h160_meta feature-developer no)" "$(h160_first)" 30
H160_THREE="$(ext_count "$(h160_count c-three "$REPO_ROOT/.claude/hooks/gate-reminder.sh" "$TP")" TOTAL)"
assert_eq "AC-6 (C-4): in GREEN, three qualifying pairs start as many processes as one" "$H160_ONE" "$H160_THREE"

# The control (C-4): a variant of the hook that reads the signal BEFORE the
# phase test - developer_still_running's text, from its `name() {` line to the
# closing `}` at column 0, and a call to it, inserted directly before the
# `case "$PHASE"` line - beside a copy of lib.sh. With no story active (a
# state file declaring none, so the phase-change clock exists for it to read)
# it must start more than the baseline's 3, and the exactly-the-baseline
# verdict over it must fail. In RED the function does not exist: the variant
# equals the baseline and this is red.
mkdir -p "$TX/variant/.claude/hooks"
cp "$REPO_ROOT/.claude/hooks/lib.sh" "$TX/variant/.claude/hooks/lib.sh"
H160_FN="$(awk '/^developer_still_running\(\)[[:space:]]*\{/ { on = 1 } on { print } on && /^}/ { exit }' \
  "$REPO_ROOT/.claude/hooks/gate-reminder.sh")"
H160_FN="$H160_FN" awk '/^case "\$PHASE" in/ && !d { print ENVIRON["H160_FN"]; print "developer_still_running"; d = 1 } { print }' \
  "$REPO_ROOT/.claude/hooks/gate-reminder.sh" > "$TX/variant/.claude/hooks/gate-reminder.sh"
h160_good cost
: > "$STATE"; touch -t 202101010000 "$STATE"
H160_V="$(h160_cost_verdict exact 3 "$(h160_count c-variant "$TX/variant/.claude/hooks/gate-reminder.sh" "$TP")")"
if [ -n "$H160_V" ]; then _ok "AC-6 control: a variant that reads the signal before the phase test starts more than 3 with no story active, and the baseline assertion fails on it"
else _bad "AC-6 control: a variant that reads the signal before the phase test starts more than 3 with no story active, and the baseline assertion fails on it" \
  "the variant started exactly the baseline's 3 (developer_still_running extracted: ${#H160_FN} bytes)"; fi

set_phase "$FIX" GREEN

summary "gate-reminder"
