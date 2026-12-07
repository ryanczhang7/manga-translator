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

summary "gate-reminder"
