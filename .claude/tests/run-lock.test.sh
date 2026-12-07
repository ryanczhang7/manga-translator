#!/usr/bin/env bash
# Tests for the run lock (HARNESS-034): scripts/gates.sh and scripts/selftest.sh
# refuse to start while another harness run holds the same tree's lock,
# <tree>/.claude/state/run.lock, reclaim a lock whose holder has died, and let a
# run nested under the holder in the same tree through.
#
# The field case (issue #97, finding C): selftest.sh run beside gates.sh in one
# worktree hung for over 30 minutes, and passed alone. This suite makes "the
# first run is still in progress" a state the test CONTROLS rather than a race
# it hopes to win: the holder's gate command, or its suite, touches m/started
# and then waits for m/release, which the test creates. Every wait is bounded
# (120 s), so a defect cannot hang the suite.
#
# Every run is in a throwaway fixture (make_project_fixture: the real scripts
# and hooks copied in), never in this checkout - except the block at the end,
# which asserts AC-7's real-tree facts.
#
# THE MARKERS. Under the real selftest.sh this suite inherits
# HARNESS_RUN_LOCK / HARNESS_RUN_LOCK_PID naming THIS checkout's lock and the
# outer run's pid, and so does every fixture run below. That is AC-5's
# situation, and no case here depends on their being absent: the cases that are
# about the markers set them explicitly (C-4). The suite must give the same
# result run directly and under selftest.sh.
#
# NEEDLES. The messages are C-2's, compared as WHOLE lines (grep -cxF), because
# `run-lock: reclaimed ...` and `run-lock: refusing ...` share a prefix and a
# floating `run-lock:` would be satisfied by the wrong one. Exit statuses are
# compared exactly: 2, not "non-zero" - a crash is non-zero too.
#
# fixture-only: .claude/tests/floors.conf
#   writes its fixture's own floors file; never reads the real one.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

W="$(mktemp -d 2>/dev/null || mktemp -d -t runlock.XXXXXX)"
FIX="$(make_project_fixture)"
FIXB="$(make_project_fixture)"
BG=""          # every background pid this suite starts; reaped on EXIT

cleanup() {
  local p
  touch "$FIX/m/release" "$FIXB/m/release" 2>/dev/null
  for p in $BG; do kill "$p" 2>/dev/null; done
  for p in $BG; do wait "$p" 2>/dev/null; done
  rm -rf "$FIX" "$FIXB" "$W"
}
trap cleanup EXIT

# --- the fixture -------------------------------------------------------------

# fixture_setup <tree>   The gate `unit` runs m/unit.sh; the fixture's own
# .claude/tests holds three suites (tiny, slow, failing), the REAL _lib.sh and
# a floors.conf naming them, so the fixture's selftest.sh passes its own floors
# audit.
fixture_setup() {
  local t="$1"
  mkdir -p "$t/m" "$t/.claude/tests" "$t/.claude/state"
  cp "$REPO_ROOT/.claude/tests/_lib.sh" "$t/.claude/tests/_lib.sh"

  # The gate command. Marks that it ran, whether it saw the lock, and the two
  # markers as it inherited them; holds while m/hold exists; fails when m/fail
  # does. m/unit-finished is written last, after any hold, so "the gate command
  # finished before gates.sh exited" is observable.
  cat > "$t/m/unit.sh" <<'UNIT'
#!/usr/bin/env bash
touch m/unit-ran
[ -f .claude/state/run.lock ] && touch m/unit-saw-lock
cp .claude/state/run.lock m/unit-lock 2>/dev/null
printf '%s\n%s\n' "${HARNESS_RUN_LOCK-<unset>}" "${HARNESS_RUN_LOCK_PID-<unset>}" > m/unit-env
if [ -f m/hold ]; then
  touch m/started
  i=0
  while [ ! -f m/release ] && [ "$i" -lt 600 ]; do sleep 0.2; i=$((i+1)); done
fi
touch m/unit-finished
if [ -f m/fail ]; then printf 'Tests  0 passed, 1 failed\n'; exit 1; fi
printf 'Tests  1 passed (1)\n'
UNIT

  cat > "$t/.claude/tests/tiny.test.sh" <<'SUITE'
#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
touch "$REPO_ROOT/m/tiny-ran"
[ -f "$REPO_ROOT/.claude/state/run.lock" ] && touch "$REPO_ROOT/m/tiny-saw-lock"
cp "$REPO_ROOT/.claude/state/run.lock" "$REPO_ROOT/m/tiny-lock" 2>/dev/null
assert_eq "tiny" x x
summary "tiny"
SUITE

  cat > "$t/.claude/tests/slow.test.sh" <<'SUITE'
#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
[ -f "$REPO_ROOT/.claude/state/run.lock" ] && touch "$REPO_ROOT/m/slow-saw-lock"
touch "$REPO_ROOT/m/started"
i=0
while [ ! -f "$REPO_ROOT/m/release" ] && [ "$i" -lt 600 ]; do sleep 0.2; i=$((i+1)); done
assert_eq "slow" x x
summary "slow"
SUITE

  cat > "$t/.claude/tests/failing.test.sh" <<'SUITE'
#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
[ -f "$REPO_ROOT/.claude/state/run.lock" ] && touch "$REPO_ROOT/m/failing-saw-lock"
assert_eq "this one passes" x x
assert_eq "this one fails on purpose" x y
summary "failing"
SUITE

  printf 'floor | tiny | 1\nfloor | slow | 1\nfloor | failing | 1\n' \
    > "$t/.claude/tests/floors.conf"
  conf_unit "$t"
}

# conf_unit <tree>   The ordinary manifest: one required gate running m/unit.sh.
conf_unit() {
  write_conf "$1" <<'EOF'
gate     | unit | required | . | bash m/unit.sh
evidence | unit | Tests +[1-9][0-9]* passed
EOF
}

# reset <tree>   No lock, no markers. The gate logs and stamp are left alone.
reset() {
  rm -f "$1"/m/unit-* "$1"/m/tiny-* "$1"/m/slow-* "$1"/m/failing-* \
        "$1/m/started" "$1/m/release" "$1/m/hold" "$1/m/fail" \
        "$1"/.claude/state/run.lock*
}

fixture_setup "$FIX"
fixture_setup "$FIXB"
FIXABS="$(cd "$FIX" && pwd)"
LOCKA="$FIXABS/.claude/state/run.lock"

# --- instruments -------------------------------------------------------------

count_line() { printf '%s\n' "$2" | grep -cxF -- "$1"; }   # <exact line> <text>
count_re()   { awk 'BEGIN { re = ARGV[1]; ARGV[1] = "" } $0 ~ re { n++ } END { print n + 0 }' "$1" <<< "$2"; }

# run <tree> <command...>   Runs it in the tree; sets OUT (stdout), ERR
# (stderr) and RC. C-2 says the lock speaks on stderr.
OUT=""; ERR=""; RC=""
run() {
  local t="$1"; shift
  ( cd "$t" && "$@" ) > "$W/out" 2> "$W/err"; RC=$?
  OUT="$(cat "$W/out")"; ERR="$(cat "$W/err")"
}

# wait_for <file>   Polls up to 60 s. 0 once it exists.
wait_for() {
  local i=0
  while [ ! -e "$1" ] && [ "$i" -lt 300 ]; do sleep 0.2; i=$((i+1)); done
  [ -e "$1" ]
}

# start_holder <tree> <command...>   Backgrounds the SCRIPT ITSELF from inside
# the tree - `cd`, then `bash scripts/... &` - so that $! is the script's pid,
# which is what the lock records and what a TERM must reach. Sets HP, and
# HOLDING to yes once the holder reported itself in progress.
HP=""; HOLDING=no
start_holder() {
  local t="$1" here="$PWD"; shift
  rm -f "$t/m/started" "$t/m/release"
  touch "$t/m/hold"
  cd "$t" || return 1
  "$@" > "$W/holder.out" 2> "$W/holder.err" &
  HP=$!
  cd "$here" || return 1
  BG="$BG $HP"
  if wait_for "$t/m/started"; then HOLDING=yes; else HOLDING=no; fi
  rm -f "$t/m/hold"
}

# finish_holder <tree>   Releases the holder and waits for it. Sets HRC.
HRC=""
finish_holder() { touch "$1/m/release"; wait "$HP"; HRC=$?; }

# lock_field <tree> <key>   The value of one TAB-separated line of the lock.
lock_field() { awk -F'\t' -v k="$2" '$1 == k { print $2; exit }' "$1/.claude/state/run.lock" 2>/dev/null; }

# seen_field <copy> <key>   One field of the lock as the gate command or suite
# copied it WHILE it ran (m/unit-lock, m/tiny-lock): whose lock the work ran under.
seen_field() { awk -F'\t' -v k="$2" '$1 == k { print $2; exit }' "$1" 2>/dev/null; }

# lock_snapshot <tree>   The lock's exact bytes (a trailing `x` keeps the final
# newline through the command substitution), or `absent`.
lock_snapshot() {
  if [ -f "$1/.claude/state/run.lock" ]; then cat "$1/.claude/state/run.lock"; printf 'x'
  else printf 'absent'; fi
}

# leftovers <tree>   How many run.lock and run.lock.* files the tree holds.
leftovers() {
  local n=0 f
  for f in "$1"/.claude/state/run.lock "$1"/.claude/state/run.lock.*; do
    [ -e "$f" ] && n=$((n+1))
  done
  printf '%s' "$n"
}

# present <file>   `present` or `absent`, so a failure message says which.
present() { if [ -e "$1" ]; then printf present; else printf absent; fi; }
# is_alive <pid>   `alive` or `gone`, by kill -0. A local copy of the one-liner in
# mutate.test.sh (HARNESS-091), so a failure message says which.
is_alive() { if kill -0 "$1" 2>/dev/null; then printf alive; else printf gone; fi; }

# plant <tree> <pid-line-or-empty> <started> <command>   A lock written by hand,
# as a run that died would have left it. An empty pid writes no pid line.
plant() {
  mkdir -p "$1/.claude/state"
  { [ -n "$2" ] && printf 'pid\t%s\n' "$2"
    printf 'started\t%s\ncommand\t%s\n' "$3" "$4"; } > "$1/.claude/state/run.lock"
}

# The three refusal lines of C-2, for <self> refused by <pid> <started> <command>.
refusal1() { printf "run-lock: refusing to start %s: another harness run holds this worktree's lock." "$1"; }
refusal2() { printf 'run-lock:   pid %s, started %s: %s' "$1" "$2" "$3"; }
refusal3() { printf 'run-lock: wait for it to finish. If pid %s is not that run, delete .claude/state/run.lock and run again.' "$1"; }
stale_line() { printf 'run-lock: reclaimed a stale lock from pid %s (%s); that process is no longer running.' "$1" "$2"; }
UNREADABLE='run-lock: reclaimed an unreadable lock (no pid recorded in .claude/state/run.lock).'

# assert_refused <label> <stderr> <self> <pid> <started> <command>   The three
# whole lines, each exactly once.
assert_refused() {
  assert_eq "$1: refusal line 1 names this run ($3)" 1 "$(count_line "$(refusal1 "$3")" "$2")"
  assert_eq "$1: refusal line 2 names the holder (pid $4, $6)" 1 "$(count_line "$(refusal2 "$4" "$5" "$6")" "$2")"
  assert_eq "$1: refusal line 3 gives the remedy for pid $4" 1 "$(count_line "$(refusal3 "$4")" "$2")"
}

# Processes the suite owns: two live ones and one that has exited. The two live
# ones are hold_until_killed holders (HARNESS-091): no wall-clock bound, reaped
# by cleanup's kill and wait, and by their own loop once this shell has gone.
hold_until_killed LIVE1; BG="$BG $LIVE1"
hold_until_killed LIVE2; BG="$BG $LIVE2"
bash -c 'exit 0' & DEAD=$!; wait "$DEAD" 2>/dev/null
PLANT_STARTED="2026-01-02T03:04:05Z"

# ---------------------------------------------------------------------------
describe "AC-1  gates.sh in progress: selftest.sh refuses, runs no suite, and runs once it is gone"

reset "$FIX"
start_holder "$FIX" bash scripts/gates.sh --gate unit
assert_eq "precondition: the holder (gates.sh --gate unit) is in progress, blocked on its release file" yes "$HOLDING"
assert_eq "while it runs, the tree holds .claude/state/run.lock" present "$(present "$FIX/.claude/state/run.lock")"
assert_eq "the lock records the holder's pid" "$HP" "$(lock_field "$FIX" pid)"
assert_eq "the lock records the holder's command, as a literal script path and its arguments" \
  "scripts/gates.sh --gate unit" "$(lock_field "$FIX" command)"
assert_eq "the lock records when it started, as UTC to the second" 1 \
  "$(count_re '^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$' "$(lock_field "$FIX" started)")"
assert_eq "the lock is exactly three TAB-separated lines: pid, started, command" "pid started command" \
  "$(awk -F'\t' 'NF == 2 { printf "%s%s", s, $1; s = " " } NF != 2 { printf "%s<bad:%s>", s, $0; s = " " }' "$FIX/.claude/state/run.lock" 2>/dev/null)"
assert_eq "C-4: the gate command inherits HARNESS_RUN_LOCK, the absolute path of this tree's lock" \
  "$LOCKA" "$(awk 'NR == 1' "$FIX/m/unit-env" 2>/dev/null)"
assert_eq "C-4: and HARNESS_RUN_LOCK_PID, the pid the lock records" \
  "$HP" "$(awk 'NR == 2' "$FIX/m/unit-env" 2>/dev/null)"
H_STARTED="$(lock_field "$FIX" started)"
before="$(lock_snapshot "$FIX")"

run "$FIX" bash scripts/selftest.sh tiny
assert_eq "selftest.sh tiny, started beside it, exits 2" 2 "$RC"
assert_eq "and runs no suite: tiny's own marker is absent" absent "$(present "$FIX/m/tiny-ran")"
assert_refused "AC-1 selftest beside gates" "$ERR" "scripts/selftest.sh tiny" "$HP" "$H_STARTED" "scripts/gates.sh --gate unit"
assert_eq "the refusal is on stderr, not stdout" 0 "$(count_re '^run-lock:' "$OUT")"
assert_eq "the lock is byte-identical after the refused attempt" "$before" "$(lock_snapshot "$FIX")"

finish_holder "$FIX"
assert_eq "the holder then finishes with its own normal status" 0 "$HRC"
assert_eq "and leaves no lock behind" 0 "$(leftovers "$FIX")"
run "$FIX" bash scripts/selftest.sh tiny
assert_eq "the same selftest.sh tiny, run again after the holder exits, exits 0" 0 "$RC"
assert_eq "and this time runs the suite" present "$(present "$FIX/m/tiny-ran")"

# ---------------------------------------------------------------------------
describe "AC-1  selftest.sh in progress: gates.sh refuses, runs no gate, records nothing"

reset "$FIX"
start_holder "$FIX" bash scripts/selftest.sh slow
assert_eq "precondition: the holder (selftest.sh slow) is in progress, blocked on its release file" yes "$HOLDING"
assert_eq "while it runs, the tree holds .claude/state/run.lock" present "$(present "$FIX/.claude/state/run.lock")"
assert_eq "the lock records the holder's pid" "$HP" "$(lock_field "$FIX" pid)"
assert_eq "the lock records the holder's command" "scripts/selftest.sh slow" "$(lock_field "$FIX" command)"
assert_eq "the suite itself runs while the lock is held" present "$(present "$FIX/m/slow-saw-lock")"
H_STARTED="$(lock_field "$FIX" started)"
before="$(lock_snapshot "$FIX")"
STAMPF="$FIX/.claude/state/last-gate-run"
sentinel="sentinel $$ $RANDOM, written by run-lock.test.sh"
printf '%s\n' "$sentinel" > "$STAMPF"

run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "gates.sh --gate unit, started beside it, exits 2" 2 "$RC"
assert_eq "and the gate command never runs: its marker is absent" absent "$(present "$FIX/m/unit-ran")"
assert_eq "and .claude/state/last-gate-run is not changed" "$sentinel" "$(cat "$STAMPF" 2>/dev/null)"
assert_refused "AC-1 gates beside selftest" "$ERR" "scripts/gates.sh --gate unit" "$HP" "$H_STARTED" "scripts/selftest.sh slow"
assert_eq "the refusal is on stderr, not stdout" 0 "$(count_re '^run-lock:' "$OUT")"
assert_eq "the lock is byte-identical after the refused attempt" "$before" "$(lock_snapshot "$FIX")"

rm -f "$STAMPF"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "with no last-gate-run before it, a refused gates.sh does not create one" absent "$(present "$STAMPF")"

finish_holder "$FIX"
assert_eq "the holder then finishes with its own normal status" 0 "$HRC"
assert_eq "and leaves no lock behind" 0 "$(leftovers "$FIX")"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "the same gates.sh --gate unit, run again after the holder exits, exits 0" 0 "$RC"
assert_eq "and this time runs the gate" present "$(present "$FIX/m/unit-ran")"

# ---------------------------------------------------------------------------
describe "AC-2  every way out of gates.sh releases the lock, and an uncontended run says nothing"

reset "$FIX"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "a passing gate: gates.sh exits 0" 0 "$RC"
assert_eq "the lock was held while the gate command ran" present "$(present "$FIX/m/unit-saw-lock")"
assert_eq "and no run.lock or run.lock.* is left" 0 "$(leftovers "$FIX")"
assert_eq "an uncontended run prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"

reset "$FIX"; touch "$FIX/m/fail"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "a failing gate: gates.sh exits 1" 1 "$RC"
assert_eq "the lock was held while the gate command ran" present "$(present "$FIX/m/unit-saw-lock")"
assert_eq "and no run.lock or run.lock.* is left" 0 "$(leftovers "$FIX")"
assert_eq "an uncontended failing run prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"

# TERM while the gate command runs (C-3). Trapped, bash waits for its
# foreground child, so the lock is held exactly as long as the work is; then
# the EXIT trap releases it and the script exits 143.
reset "$FIX"
start_holder "$FIX" bash scripts/gates.sh --gate unit
assert_eq "precondition: gates.sh is in progress, blocked in its gate command" yes "$HOLDING"
kill -TERM "$HP" 2>/dev/null
sleep 1
if kill -0 "$HP" 2>/dev/null; then alive=yes; else alive=no; fi
assert_eq "sent TERM, gates.sh waits for its gate command rather than exiting under it" yes "$alive"
assert_eq "and the lock is still held while the gate command runs" present "$(present "$FIX/.claude/state/run.lock")"
finish_holder "$FIX"
assert_eq "once the gate command finishes, gates.sh exits 143" 143 "$HRC"
assert_eq "and the gate command had finished before gates.sh exited" present "$(present "$FIX/m/unit-finished")"
assert_eq "and no run.lock or run.lock.* is left" 0 "$(leftovers "$FIX")"

describe "AC-2  every way out of selftest.sh releases the lock"

reset "$FIX"
run "$FIX" bash scripts/selftest.sh tiny
assert_eq "a passing suite: selftest.sh exits 0" 0 "$RC"
assert_eq "the lock was held while the suite ran" present "$(present "$FIX/m/tiny-saw-lock")"
assert_eq "and no run.lock or run.lock.* is left" 0 "$(leftovers "$FIX")"
assert_eq "an uncontended run prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"

reset "$FIX"
run "$FIX" bash scripts/selftest.sh failing
assert_eq "a failing suite: selftest.sh exits 1" 1 "$RC"
assert_eq "the lock was held while the suite ran" present "$(present "$FIX/m/failing-saw-lock")"
assert_eq "and no run.lock or run.lock.* is left" 0 "$(leftovers "$FIX")"
assert_eq "an uncontended failing run prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"

# ---------------------------------------------------------------------------
describe "AC-3  a lock whose holder is gone is reclaimed, once, and the run proceeds"

assert_eq "precondition: the dead pid really is not running" no \
  "$(if kill -0 "$DEAD" 2>/dev/null; then printf yes; else printf no; fi)"
assert_eq "precondition: the live pid really is running" yes \
  "$(if kill -0 "$LIVE1" 2>/dev/null; then printf yes; else printf no; fi)"

reset "$FIX"
plant "$FIX" "$DEAD" "$PLANT_STARTED" "scripts/selftest.sh ghost"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "gates.sh over a dead holder's lock prints the reclaim line exactly once" 1 \
  "$(count_line "$(stale_line "$DEAD" "scripts/selftest.sh ghost")" "$ERR")"
assert_eq "and no refusal" 0 "$(count_re '^run-lock: refusing' "$ERR")"
assert_eq "runs the gate" present "$(present "$FIX/m/unit-ran")"
assert_eq "under its own lock, not the dead holder's: the lock it ran under names gates.sh --gate unit" \
  "scripts/gates.sh --gate unit" "$(seen_field "$FIX/m/unit-lock" command)"
assert_eq "exits 0" 0 "$RC"
assert_eq "and leaves no lock" 0 "$(leftovers "$FIX")"

reset "$FIX"
plant "$FIX" "" "$PLANT_STARTED" "scripts/selftest.sh ghost"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "gates.sh over a lock with no pid line prints the unreadable-lock line exactly once" 1 \
  "$(count_line "$UNREADABLE" "$ERR")"
assert_eq "runs the gate" present "$(present "$FIX/m/unit-ran")"
assert_eq "exits 0" 0 "$RC"
assert_eq "and leaves no lock" 0 "$(leftovers "$FIX")"

reset "$FIX"
plant "$FIX" "not-a-pid" "$PLANT_STARTED" "scripts/selftest.sh ghost"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "gates.sh over a lock whose pid is not all digits prints the unreadable-lock line exactly once" 1 \
  "$(count_line "$UNREADABLE" "$ERR")"
assert_eq "runs the gate" present "$(present "$FIX/m/unit-ran")"
assert_eq "exits 0" 0 "$RC"
assert_eq "and leaves no lock" 0 "$(leftovers "$FIX")"

reset "$FIX"
plant "$FIX" "$DEAD" "$PLANT_STARTED" "scripts/gates.sh --gate ghost"
run "$FIX" bash scripts/selftest.sh tiny
assert_eq "selftest.sh over a dead holder's lock prints the reclaim line exactly once" 1 \
  "$(count_line "$(stale_line "$DEAD" "scripts/gates.sh --gate ghost")" "$ERR")"
assert_eq "runs the suite" present "$(present "$FIX/m/tiny-ran")"
assert_eq "under its own lock, not the dead holder's: the lock it ran under names selftest.sh tiny" \
  "scripts/selftest.sh tiny" "$(seen_field "$FIX/m/tiny-lock" command)"
assert_eq "exits 0" 0 "$RC"
assert_eq "and leaves no lock" 0 "$(leftovers "$FIX")"

reset "$FIX"
plant "$FIX" "" "$PLANT_STARTED" "scripts/gates.sh --gate ghost"
run "$FIX" bash scripts/selftest.sh tiny
assert_eq "selftest.sh over a lock with no pid line prints the unreadable-lock line exactly once" 1 \
  "$(count_line "$UNREADABLE" "$ERR")"
assert_eq "runs the suite" present "$(present "$FIX/m/tiny-ran")"
assert_eq "exits 0" 0 "$RC"
assert_eq "and leaves no lock" 0 "$(leftovers "$FIX")"

describe "AC-3  control: the same lock with a LIVE pid is refused, not reclaimed"

reset "$FIX"
plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
before="$(lock_snapshot "$FIX")"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "gates.sh over a live holder's lock exits 2" 2 "$RC"
assert_refused "AC-3 control, gates" "$ERR" "scripts/gates.sh --gate unit" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
assert_eq "and does not print the reclaim line" 0 "$(count_re '^run-lock: reclaimed' "$ERR")"
assert_eq "the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "the lock is byte-identical afterwards" "$before" "$(lock_snapshot "$FIX")"

run "$FIX" bash scripts/selftest.sh tiny
assert_eq "selftest.sh over a live holder's lock exits 2" 2 "$RC"
assert_refused "AC-3 control, selftest" "$ERR" "scripts/selftest.sh tiny" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
assert_eq "no suite runs" absent "$(present "$FIX/m/tiny-ran")"
assert_eq "the lock is byte-identical afterwards" "$before" "$(lock_snapshot "$FIX")"

# ---------------------------------------------------------------------------
describe "AC-4  --list, --audit and --help read the manifest and are not gated"

# Green on arrival, and deliberately: today there is no lock to obey. These
# guard against the lock being taken too early - above the argument loop, or
# before the --list/--audit dispatch - which would gag the manifest-only modes
# CI and ci-local.sh run beside a gate run.
for mode in --list --audit --help; do
  reset "$FIX"
  run "$FIX" bash scripts/gates.sh "$mode"; o0="$OUT
$ERR"; r0="$RC"
  plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
  before="$(lock_snapshot "$FIX")"
  run "$FIX" bash scripts/gates.sh "$mode"
  if [ "$o0" = "$OUT
$ERR" ] && [ "$r0" = "$RC" ]; then
    _ok "gates.sh $mode under a live lock: output and exit status ($RC) identical to no lock"
  else
    _bad "gates.sh $mode under a live lock: output and exit status ($RC) identical to no lock" \
      "without a lock: rc=$r0
with a lock:    rc=$RC
$(diff <(printf '%s\n' "$o0") <(printf '%s\n%s\n' "$OUT" "$ERR") 2>&1 | awk 'NR <= 10')"
  fi
  assert_eq "gates.sh $mode leaves the lock byte-identical" "$before" "$(lock_snapshot "$FIX")"
done

# ---------------------------------------------------------------------------
describe "AC-5  the lock is keyed to the tree, and another tree's markers are not adopted"

reset "$FIX"; reset "$FIXB"
plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
beforeA="$(lock_snapshot "$FIX")"
run "$FIXB" bash scripts/gates.sh --gate unit
assert_eq "with tree A locked by a live holder, gates.sh in tree B exits 0" 0 "$RC"
assert_eq "runs B's gate" present "$(present "$FIXB/m/unit-ran")"
assert_eq "and prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"

reset "$FIXB"
run "$FIXB" env HARNESS_RUN_LOCK="$LOCKA" HARNESS_RUN_LOCK_PID="$LIVE1" bash scripts/gates.sh --gate unit
assert_eq "with A's lock and live holder exported as the markers, B still exits 0" 0 "$RC"
assert_eq "B takes its OWN lock: its gate command sees B/.claude/state/run.lock" present "$(present "$FIXB/m/unit-saw-lock")"
assert_eq "and the markers B's gate command inherits name B's lock, not A's" \
  "$(cd "$FIXB" && pwd)/.claude/state/run.lock" "$(awk 'NR == 1' "$FIXB/m/unit-env" 2>/dev/null)"
assert_eq "B leaves no lock behind" 0 "$(leftovers "$FIXB")"
assert_eq "B prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"
assert_eq "and A's lock is byte-identical" "$beforeA" "$(lock_snapshot "$FIX")"

# ---------------------------------------------------------------------------
describe "AC-6  a run nested in the same tree, under the holder, is let through"

reset "$FIX"
write_conf "$FIX" <<'EOF'
gate     | unit | required | . | bash scripts/selftest.sh tiny
evidence | unit | [1-9][0-9]* harness suite\(s\) passed
EOF
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "a gate whose command is selftest.sh tiny is reported PASS" 1 "$(count_re '^PASS +unit \(' "$OUT")"
assert_eq "gates.sh exits 0" 0 "$RC"
assert_eq "the nested suite ran while the parent's lock was held" present "$(present "$FIX/m/tiny-saw-lock")"
assert_eq "and it is the parent's lock: the nested run took none of its own" \
  "scripts/gates.sh --gate unit" "$(seen_field "$FIX/m/tiny-lock" command)"
assert_eq "and no lock is left" 0 "$(leftovers "$FIX")"

describe "AC-6  control: without the markers the nested run is refused by its own parent"

reset "$FIX"
write_conf "$FIX" <<'EOF'
gate     | unit | required | . | env -u HARNESS_RUN_LOCK -u HARNESS_RUN_LOCK_PID bash scripts/selftest.sh tiny
evidence | unit | [1-9][0-9]* harness suite\(s\) passed
EOF
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "the same gate with the markers removed is reported FAIL" 1 "$(count_re '^FAIL +unit ' "$OUT")"
assert_eq "gates.sh exits 1" 1 "$RC"
LOGTXT="$(cat "$FIX/.claude/state/gate-logs/unit.log" 2>/dev/null)"
assert_eq "its gate log carries refusal line 1, naming the nested selftest.sh tiny" 1 \
  "$(count_line "$(refusal1 'scripts/selftest.sh tiny')" "$LOGTXT")"
assert_eq "and refusal line 2, naming the holder: scripts/gates.sh --gate unit" 1 \
  "$(count_re '^run-lock:   pid [0-9]+, started [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z: scripts/gates\.sh --gate unit$' "$LOGTXT")"
assert_eq "the suite never ran" absent "$(present "$FIX/m/tiny-ran")"
assert_eq "and no lock is left" 0 "$(leftovers "$FIX")"
conf_unit "$FIX"

describe "AC-6  the markers are not a bypass: the pid must be the one the lock records"

reset "$FIX"
assert_eq "AC-6 precondition: the two live holders planted at the top are still alive" "alive alive" "$(is_alive "$LIVE1") $(is_alive "$LIVE2")"
plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/gates.sh --gate unit"
before="$(lock_snapshot "$FIX")"
run "$FIX" env HARNESS_RUN_LOCK="$LOCKA" HARNESS_RUN_LOCK_PID="$LIVE2" bash scripts/selftest.sh tiny
assert_eq "right lock path, another live pid: selftest.sh exits 2" 2 "$RC"
assert_refused "AC-6 wrong-pid marker" "$ERR" "scripts/selftest.sh tiny" "$LIVE1" "$PLANT_STARTED" "scripts/gates.sh --gate unit"
assert_eq "no suite runs" absent "$(present "$FIX/m/tiny-ran")"
assert_eq "the lock is byte-identical afterwards" "$before" "$(lock_snapshot "$FIX")"

# C-4's positive half, with the holder planted: the right path and the right
# live pid proceed without taking, releasing or printing anything. A nested run
# that released on exit would delete its parent's lock.
run "$FIX" env HARNESS_RUN_LOCK="$LOCKA" HARNESS_RUN_LOCK_PID="$LIVE1" bash scripts/selftest.sh tiny
assert_eq "right lock path and the recorded live pid: selftest.sh exits 0" 0 "$RC"
assert_eq "the suite runs" present "$(present "$FIX/m/tiny-ran")"
assert_eq "nothing is printed by the lock" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"
assert_eq "and the parent's lock is byte-identical afterwards, not released by the child" "$before" "$(lock_snapshot "$FIX")"

# ===========================================================================
# HARNESS-140  a run-lock path that is a directory is "cannot create", exit 2
# (Contract C-3, C-5, C-6). Labelled HARNESS-140 AC-3..AC-6 so they cannot be
# read as HARNESS-034's. Red against the shipped run_lock_link, which is a
# bare `ln`: ln onto a directory links the record INTO it and exits 0, so the
# run "takes" the directory and runs unprotected (AC-3, AC-4, AC-5); and when
# that ln fails, the caller reads the directory as an unreadable lock, prints
# the reclaimed line, `rm: cannot remove`, and three refusal lines with an
# empty pid (AC-6). The controls of AC-3 and AC-4 pass on arrival, and must:
# a fix that refuses every take fails them, and so does a shim that causes
# the refusal by itself.
#
# THE SHIM (C-5) is this suite's own, in $RLS, never the queue suite's. The
# real ln, mkdir and mv are resolved here, before $RLS is on any PATH; a run
# gets it as `run <tree> env PATH="$RLS:$PATH" ...`. For a call whose last
# argument ends /run.lock it logs `attempt there` or `attempt absent`; then,
# ONLY IF THE PATH IS ABSENT and $RLS_ARM/arm.ln can be claimed (a mv, so once
# per arming), it makes the path a directory, logs `ln-swap <mkdir status>
# <path>`, and plants the names the arm file lists - each holding
# `bystander <name>` and a newline, `@record` standing for the basename of
# the call's first operand (the run's own record name) - logging
# `plant <name>` for each. Then the real ln, arguments unchanged, its status
# logged `ln-rc <status>`, and the shim exits with it. Any other call goes
# straight to the real ln. Unless the second mode is armed, it never removes
# anything.
#
# THE SECOND MODE (R-1) is armed by its own file, $RLS_ARM/arm.release, so a
# case that does not arm it gets the shim above unchanged. For a call that
# logged `attempt there`, once the real ln has returned non-zero and its
# `ln-rc` is logged, the shim claims arm.release (a mv, so once per arming),
# removes the path - the holder "releasing" between the run's failed ln and
# its check - and logs `release <rm status>`. Then it exits with the ln's
# status, as before.
# ===========================================================================
RLS="$W/rls"; RLS_ARM="$W/rls-arm"; RLS_LOG="$W/rls.log"
RLS_LN="$(command -v ln)"; RLS_MKDIR="$(command -v mkdir)"; RLS_MV="$(command -v mv)"
RLS_RM="$(command -v rm)"
mkdir -p "$RLS" "$RLS_ARM"; : > "$RLS_LOG"
cat > "$RLS/ln" <<SHIM
#!/usr/bin/env bash
last=""; for a in "\$@"; do last="\$a"; done
case "\$last" in
  */run.lock) ;;
  *) exec '$RLS_LN' "\$@" ;;
esac
there=0
if [ -e "\$last" ]; then
  printf 'attempt there\n' >> '$RLS_LOG'
  there=1
else
  printf 'attempt absent\n' >> '$RLS_LOG'
  if '$RLS_MV' '$RLS_ARM/arm.ln' '$RLS_ARM/arm.ln.claimed' 2>/dev/null; then
    '$RLS_MKDIR' "\$last" 2>/dev/null; s=\$?
    printf 'ln-swap %s %s\n' "\$s" "\$last" >> '$RLS_LOG'
    while IFS= read -r nm || [ -n "\$nm" ]; do
      case "\$nm" in '') continue ;; @record) nm="\${1##*/}" ;; esac
      printf 'bystander %s\n' "\$nm" > "\$last/\$nm"
      printf 'plant %s\n' "\$nm" >> '$RLS_LOG'
    done < '$RLS_ARM/arm.ln.claimed'
  fi
fi
'$RLS_LN' "\$@"; rc=\$?
printf 'ln-rc %s\n' "\$rc" >> '$RLS_LOG'
if [ "\$there" = 1 ] && [ "\$rc" != 0 ] \\
    && '$RLS_MV' '$RLS_ARM/arm.release' '$RLS_ARM/arm.release.claimed' 2>/dev/null; then
  '$RLS_RM' -f "\$last"; printf 'release %s\n' "\$?" >> '$RLS_LOG'
fi
exit "\$rc"
SHIM
chmod +x "$RLS/ln"

# rls_reset   An empty log, no arm file armed or claimed.
rls_reset() {
  : > "$RLS_LOG"
  rm -f "$RLS_ARM/arm.ln" "$RLS_ARM/arm.ln.claimed" "$RLS_ARM/arm.release" "$RLS_ARM/arm.release.claimed"
}
# rls_arm_release   Arms the second mode: the path is removed after the first
# failed ln that found it there.
rls_arm_release() { : > "$RLS_ARM/arm.release"; }
# rls_arm <name...>   Arms the shim with those names, one per line.
rls_arm() { printf '%s\n' "$@" > "$RLS_ARM/arm.ln"; }
# rls_log   The shim's log on one line, entries joined by ` | `.
rls_log() { awk '{ printf "%s%s", s, $0; s = " | " }' "$RLS_LOG" 2>/dev/null; }
# rls_rc_after_swap   The ln-rc logged after the last ln-swap, or `none`.
rls_rc_after_swap() {
  awk '$1 == "ln-swap" { s = 1; rc = "none"; next } $1 == "ln-rc" && s { rc = $2; s = 0 } END { print (rc == "" ? "none" : rc) }' "$RLS_LOG" 2>/dev/null
}

CANNOT='run-lock: cannot create .claude/state/run.lock; nothing was run.'
# dir_kind <path>   directory, file or absent.
dir_kind() { if [ -d "$1" ]; then printf directory; elif [ -f "$1" ]; then printf file; else printf absent; fi; }
# dir_list <dir>   `ls -A`, joined on one line.
dir_list() { ls -A "$1" 2>/dev/null | tr '\n' ' '; }
# records <tree>   How many entries .claude/state holds named run.lock.*.
records() {
  local n=0 f
  for f in "$1"/.claude/state/run.lock.*; do [ -e "$f" ] && n=$((n+1)); done
  printf '%s' "$n"
}
# bytes <file> <name>   `identical` if <file> is exactly `bystander <name>`
# and its newline; otherwise what it is.
bytes() {
  printf 'bystander %s\n' "$2" > "$W/h140-expect"
  if [ ! -f "$1" ]; then printf absent
  elif cmp -s "$W/h140-expect" "$1"; then printf identical
  else printf 'different: [%s]' "$(cat "$1" 2>/dev/null)"; fi
}
# plant_dir <tree> <name...>   The lock path made a directory holding those
# planted files.
plant_dir() {
  local t="$1" n; shift
  mkdir -p "$t/.claude/state/run.lock"
  for n in "$@"; do printf 'bystander %s\n' "$n" > "$t/.claude/state/run.lock/$n"; done
}
LOCKDIR="$FIX/.claude/state/run.lock"

# ---------------------------------------------------------------------------
describe "HARNESS-140 AC-3  the run lock: a directory there before the run starts is cannot-create, exit 2"

for cmd in "gates.sh --gate unit" "selftest.sh tiny"; do
  reset "$FIX"
  case "$cmd" in gates.sh*) mark=unit-ran; what="the gate command never runs" ;; *) mark=tiny-ran; what="no suite runs" ;; esac
  plant_dir "$FIX" bystander run.lock.bystander
  # $cmd is split into the script and its arguments on purpose.
  run "$FIX" bash scripts/$cmd
  assert_eq "HARNESS-140 AC-3 $cmd: exits 2" 2 "$RC"
  assert_eq "HARNESS-140 AC-3 $cmd: stderr holds the cannot line exactly once" 1 "$(count_line "$CANNOT" "$ERR")"
  assert_eq "HARNESS-140 AC-3 $cmd: and exactly one line beginning run-lock: in all" 1 "$(count_re '^run-lock:' "$ERR")"
  assert_eq "HARNESS-140 AC-3 $cmd: and no line beginning rm:" 0 "$(count_re '^rm:' "$ERR")"
  assert_eq "HARNESS-140 AC-3 $cmd: $what" absent "$(present "$FIX/m/$mark")"
  assert_eq "HARNESS-140 AC-3 $cmd: afterwards the lock path is a directory holding exactly bystander and run.lock.bystander" \
    "directory bystander run.lock.bystander " "$(dir_kind "$LOCKDIR") $(dir_list "$LOCKDIR")"
  assert_eq "HARNESS-140 AC-3 $cmd: bystander is byte-identical" identical "$(bytes "$LOCKDIR/bystander" bystander)"
  assert_eq "HARNESS-140 AC-3 $cmd: run.lock.bystander is byte-identical" identical \
    "$(bytes "$LOCKDIR/run.lock.bystander" run.lock.bystander)"
  assert_eq "HARNESS-140 AC-3 $cmd: .claude/state holds no entry named run.lock.*" 0 "$(records "$FIX")"
  rm -rf "$LOCKDIR"
done

describe "HARNESS-140 AC-3  control: the same tree once the directory is removed runs, under a regular-file lock"

reset "$FIX"
assert_eq "HARNESS-140 AC-3 control: precondition: the directory is gone before the run" absent "$(dir_kind "$LOCKDIR")"
run "$FIX" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-140 AC-3 control: gates.sh --gate unit exits 0" 0 "$RC"
assert_eq "HARNESS-140 AC-3 control: and prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"
assert_eq "HARNESS-140 AC-3 control: its gate command sees a regular-file lock recording scripts/gates.sh --gate unit" \
  "present scripts/gates.sh --gate unit" "$(present "$FIX/m/unit-saw-lock") $(seen_field "$FIX/m/unit-lock" command)"
assert_eq "HARNESS-140 AC-3 control: and no lock is left" 0 "$(leftovers "$FIX")"

# ---------------------------------------------------------------------------
describe "HARNESS-140 AC-4  the run lock: a directory that appears at the ln is cannot-create, exit 2"

reset "$FIX"; rls_reset
rls_arm bystander
run "$FIX" env PATH="$RLS:$PATH" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-140 AC-4: precondition: the armed shim made the lock path a directory, once, for the path ending /run.lock" \
  "1 1" "$(count_re '^ln-swap ' "$(cat "$RLS_LOG")") $(count_line "ln-swap 0 $LOCKA" "$(cat "$RLS_LOG")")"
assert_eq "HARNESS-140 AC-4: precondition: and the real ln then exited 0 (it linked the record into the directory)" 0 \
  "$(rls_rc_after_swap)"
assert_eq "HARNESS-140 AC-4: exits 2" 2 "$RC"
assert_eq "HARNESS-140 AC-4: stderr holds the cannot line exactly once" 1 "$(count_line "$CANNOT" "$ERR")"
assert_eq "HARNESS-140 AC-4: and exactly one line beginning run-lock: in all" 1 "$(count_re '^run-lock:' "$ERR")"
assert_eq "HARNESS-140 AC-4: the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "HARNESS-140 AC-4: afterwards the directory holds exactly bystander" "directory bystander " \
  "$(dir_kind "$LOCKDIR") $(dir_list "$LOCKDIR")"
assert_eq "HARNESS-140 AC-4: bystander is byte-identical" identical "$(bytes "$LOCKDIR/bystander" bystander)"
assert_eq "HARNESS-140 AC-4: .claude/state holds no entry named run.lock.*" 0 "$(records "$FIX")"
rm -rf "$LOCKDIR"

describe "HARNESS-140 AC-4  control: the same shim on the run's PATH, not armed, changes nothing"

reset "$FIX"; rls_reset
run "$FIX" env PATH="$RLS:$PATH" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-140 AC-4 control: the shim's log shows one attempt and no swap" "attempt absent | ln-rc 0" "$(rls_log)"
assert_eq "HARNESS-140 AC-4 control: the run exits 0" 0 "$RC"
assert_eq "HARNESS-140 AC-4 control: and prints no run-lock: line" 0 "$(count_re '^run-lock:' "$OUT
$ERR")"
assert_eq "HARNESS-140 AC-4 control: its gate command sees a regular-file lock recording the run's own command" \
  "present scripts/gates.sh --gate unit" "$(present "$FIX/m/unit-saw-lock") $(seen_field "$FIX/m/unit-lock" command)"
assert_eq "HARNESS-140 AC-4 control: and no lock is left" 0 "$(leftovers "$FIX")"

# ---------------------------------------------------------------------------
describe "HARNESS-140 AC-5  the run lock: a directory at the ln that follows a reclaim is cannot-create, exit 2"

reset "$FIX"; rls_reset
assert_eq "HARNESS-140 AC-5: precondition: the dead pid really is not running" gone "$(is_alive "$DEAD")"
plant "$FIX" "$DEAD" "$PLANT_STARTED" "scripts/selftest.sh ghost"
rls_arm bystander
run "$FIX" env PATH="$RLS:$PATH" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-140 AC-5: precondition: the shim saw two attempts - the stale lock there, passed through; then absent, swapped, and the real ln exited 0" \
  "attempt there | ln-rc 1 | attempt absent | ln-swap 0 $LOCKA | plant bystander | ln-rc 0" "$(rls_log)"
assert_eq "HARNESS-140 AC-5: stderr's run-lock: lines are exactly the stale-lock line, then the cannot line" \
  "$(stale_line "$DEAD" "scripts/selftest.sh ghost")
$CANNOT" "$(printf '%s\n' "$ERR" | awk 'index($0, "run-lock:") == 1')"
assert_eq "HARNESS-140 AC-5: exits 2" 2 "$RC"
assert_eq "HARNESS-140 AC-5: the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "HARNESS-140 AC-5: afterwards the directory holds exactly bystander" "directory bystander " \
  "$(dir_kind "$LOCKDIR") $(dir_list "$LOCKDIR")"
assert_eq "HARNESS-140 AC-5: bystander is byte-identical" identical "$(bytes "$LOCKDIR/bystander" bystander)"
assert_eq "HARNESS-140 AC-5: .claude/state holds no entry named run.lock.*" 0 "$(records "$FIX")"
rm -rf "$LOCKDIR"

# ---------------------------------------------------------------------------
describe "HARNESS-140 AC-6  the run lock: ln fails onto a directory, and nothing is called reclaimed or held"

reset "$FIX"; rls_reset
rls_arm @record
run "$FIX" env PATH="$RLS:$PATH" bash scripts/gates.sh --gate unit
H140_REC="$(awk '$1 == "plant" { print $2; exit }' "$RLS_LOG" 2>/dev/null)"
assert_eq "HARNESS-140 AC-6: precondition: the armed shim made the lock path a directory, once, for the path ending /run.lock" \
  "1 1" "$(count_re '^ln-swap ' "$(cat "$RLS_LOG")") $(count_line "ln-swap 0 $LOCKA" "$(cat "$RLS_LOG")")"
assert_eq "HARNESS-140 AC-6: precondition: it planted one file, under the run's own record name run.lock.<pid>" \
  "1 1" "$(count_re '^plant ' "$(cat "$RLS_LOG")") $(count_re '^plant run\.lock\.[0-9]+$' "$(cat "$RLS_LOG")")"
assert_eq "HARNESS-140 AC-6: precondition: and the real ln then exited non-zero" non-zero \
  "$(case "$(rls_rc_after_swap)" in 0) printf zero ;; ''|none|*[!0-9]*) printf 'no status (%s)' "$(rls_rc_after_swap)" ;; *) printf non-zero ;; esac)"
assert_eq "HARNESS-140 AC-6: exits 2" 2 "$RC"
assert_eq "HARNESS-140 AC-6: stderr holds the cannot line exactly once" 1 "$(count_line "$CANNOT" "$ERR")"
assert_eq "HARNESS-140 AC-6: and exactly one line beginning run-lock: in all" 1 "$(count_re '^run-lock:' "$ERR")"
assert_eq "HARNESS-140 AC-6: and no line beginning rm:" 0 "$(count_re '^rm:' "$ERR")"
assert_eq "HARNESS-140 AC-6: the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "HARNESS-140 AC-6: afterwards the directory holds exactly the planted $H140_REC" "directory $H140_REC " \
  "$(dir_kind "$LOCKDIR") $(dir_list "$LOCKDIR")"
assert_eq "HARNESS-140 AC-6: and it is byte-identical" identical "$(bytes "$LOCKDIR/$H140_REC" "$H140_REC")"
assert_eq "HARNESS-140 AC-6: .claude/state holds no entry named run.lock.*" 0 "$(records "$FIX")"
rm -rf "$LOCKDIR"

# ---------------------------------------------------------------------------
# R-1 (diff review round 1, finding 1). Step (5) of run_lock_acquire: the
# first ln fails on a live holder's lock, the holder releases, and the retry
# finds a directory at the path. The retry's refuse-or-cannot choice must
# read a directory as cannot: refusing prints three lines quoting an empty pid
# and tells the user to wait for it. Labelled R-1 so it cannot be read as an
# AC's. Passed on arrival; earned by the line-192 mutation in ## Regressions.
describe "HARNESS-140 R-1  the run lock: a live holder releases and the retry finds a directory - cannot-create, exit 2"

reset "$FIX"; rls_reset
assert_eq "HARNESS-140 R-1: precondition: the holder's pid really is running" alive "$(is_alive "$LIVE1")"
plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
rls_arm bystander
rls_arm_release
run "$FIX" env PATH="$RLS:$PATH" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-140 R-1: precondition: the shim saw the live lock there, its ln failed and the lock was removed; then absent, swapped, and the real ln exited 0" \
  "attempt there | ln-rc 1 | release 0 | attempt absent | ln-swap 0 $LOCKA | plant bystander | ln-rc 0" "$(rls_log)"
assert_eq "HARNESS-140 R-1: exits 2" 2 "$RC"
assert_eq "HARNESS-140 R-1: exactly one line beginning run-lock: in all" 1 "$(count_re '^run-lock:' "$ERR")"
assert_eq "HARNESS-140 R-1: and it is the cannot line, whole" "$CANNOT" \
  "$(printf '%s\n' "$ERR" | awk 'index($0, "run-lock:") == 1')"
assert_eq "HARNESS-140 R-1: no refusal line (no line holding 'pid ')" 0 "$(count_re 'pid ' "$ERR")"
assert_eq "HARNESS-140 R-1: the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "HARNESS-140 R-1: afterwards the directory holds exactly bystander" "directory bystander " \
  "$(dir_kind "$LOCKDIR") $(dir_list "$LOCKDIR")"
assert_eq "HARNESS-140 R-1: bystander is byte-identical" identical "$(bytes "$LOCKDIR/bystander" bystander)"
assert_eq "HARNESS-140 R-1: .claude/state holds no entry named run.lock.*" 0 "$(records "$FIX")"
rm -rf "$LOCKDIR"

describe "HARNESS-140  the block leaves no lock of either kind behind"

assert_eq "HARNESS-140: the fixture's lock path is absent - neither a file nor a directory - and no run.lock.* is left" \
  "absent 0" "$(dir_kind "$LOCKDIR") $(leftovers "$FIX")"

# ===========================================================================
# HARNESS-141  a directory that replaces the run lock AFTER run_lock_acquire's
# directory check is not called reclaimed (Contract C-2, C-3, C-5). Labelled
# HARNESS-141 so it cannot be read as HARNESS-034's or HARNESS-140's. Red
# against the shipped run_lock_acquire, which checks for a directory once,
# right after the first failed ln: a directory that arrives between that check
# and the pid read is read as an unreadable lock, so the run prints the
# `reclaimed an unreadable lock` line, then rm's own `cannot remove ...: Is a
# directory`, then the cannot line. The control passes on arrival, and must:
# a shim that causes the cannot line by itself fails it, and so does a fix
# that answers "cannot" for a held lock. DV-3 earns it.
#
# THE READ SHIM (C-3) is an `awk` in a directory of its own, $RLA - never in
# $RLS, which every HARNESS-140 case puts on its PATH and whose log those
# cases compare whole. The real awk, rm, mkdir and mv are resolved here,
# before $RLA is on any PATH; a run gets it as `run <tree> env
# PATH="$RLA:$PATH" ...`, and the ln it uses is the real one. For a call whose
# last argument ends /run.lock it logs `read file`, `read directory`, `read
# other` or `read absent`, by what that path is before anything is done.
# Then, ONLY IF IT IS A REGULAR FILE and $RLA_ARM/arm.awk can be claimed (a
# mv, so once per arming), it removes the path, makes it a directory, logs
# `awk-swap <mkdir status> <path>`, and plants each name the arm file lists -
# each holding `bystander <name>` and a newline - logging `plant <name>` for
# each. Then it execs the real awk, arguments unchanged. Any other call goes
# straight to the real awk, unlogged. gates.sh --gate unit in a fixture tree
# does not reach run_lock_acquire's nested-run read (that needs
# HARNESS_RUN_LOCK to be the fixture's own lock path), so the first call it
# logs is the pid read after the directory check.
# ===========================================================================
RLA="$W/rla"; RLA_ARM="$W/rla-arm"; RLA_LOG="$W/rla.log"
RLA_AWK="$(command -v awk)"; RLA_RM="$(command -v rm)"
RLA_MKDIR="$(command -v mkdir)"; RLA_MV="$(command -v mv)"
mkdir -p "$RLA" "$RLA_ARM"; : > "$RLA_LOG"
cat > "$RLA/awk" <<SHIM
#!/usr/bin/env bash
last=""; for a in "\$@"; do last="\$a"; done
case "\$last" in
  */run.lock) ;;
  *) exec '$RLA_AWK' "\$@" ;;
esac
if [ -d "\$last" ]; then k=directory
elif [ -f "\$last" ]; then k=file
elif [ -e "\$last" ]; then k=other
else k=absent; fi
printf 'read %s\n' "\$k" >> '$RLA_LOG'
if [ "\$k" = file ] && '$RLA_MV' '$RLA_ARM/arm.awk' '$RLA_ARM/arm.awk.claimed' 2>/dev/null; then
  '$RLA_RM' -f "\$last"
  '$RLA_MKDIR' "\$last" 2>/dev/null; s=\$?
  printf 'awk-swap %s %s\n' "\$s" "\$last" >> '$RLA_LOG'
  while IFS= read -r nm || [ -n "\$nm" ]; do
    [ -n "\$nm" ] || continue
    printf 'bystander %s\n' "\$nm" > "\$last/\$nm"
    printf 'plant %s\n' "\$nm" >> '$RLA_LOG'
  done < '$RLA_ARM/arm.awk.claimed'
fi
exec '$RLA_AWK' "\$@"
SHIM
chmod +x "$RLA/awk"

# rla_reset   An empty log, the arm file neither armed nor claimed.
rla_reset() { : > "$RLA_LOG"; rm -f "$RLA_ARM/arm.awk" "$RLA_ARM/arm.awk.claimed"; }
# rla_arm <name...>   Arms the read shim with those names, one per line.
rla_arm() { printf '%s\n' "$@" > "$RLA_ARM/arm.awk"; }
# rla_log   The read shim's log on one line, entries joined by ` | `.
rla_log() { "$RLA_AWK" '{ printf "%s%s", s, $0; s = " | " }' "$RLA_LOG" 2>/dev/null; }

# ---------------------------------------------------------------------------
describe "HARNESS-141 AC-1  the run lock: a directory that appears after the check is not called reclaimed"

reset "$FIX"; rla_reset
assert_eq "HARNESS-141 AC-1: precondition: the holder's pid really is running" alive "$(is_alive "$LIVE1")"
plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
rla_arm bystander
run "$FIX" env PATH="$RLA:$PATH" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-141 AC-1: precondition: the read shim's whole log is one read of a regular file, one swap of the lock path (mkdir 0), one plant" \
  "read file | awk-swap 0 $LOCKA | plant bystander" "$(rla_log)"
assert_eq "HARNESS-141 AC-1: exits 2" 2 "$RC"
assert_eq "HARNESS-141 AC-1: exactly one line beginning run-lock: in all" 1 "$(count_re '^run-lock:' "$ERR")"
assert_eq "HARNESS-141 AC-1: and it is the cannot line, whole" "$CANNOT" \
  "$(printf '%s\n' "$ERR" | awk 'index($0, "run-lock:") == 1')"
assert_eq "HARNESS-141 AC-1: no line beginning \`run-lock: reclaimed\` (a directory is not an unreadable lock)" 0 \
  "$(count_re '^run-lock: reclaimed' "$ERR")"
assert_eq "HARNESS-141 AC-1: no line beginning rm: (nothing tries to remove the directory)" 0 "$(count_re '^rm:' "$ERR")"
assert_eq "HARNESS-141 AC-1: the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "HARNESS-141 AC-1: afterwards the lock path is a directory holding exactly bystander" "directory bystander " \
  "$(dir_kind "$LOCKDIR") $(dir_list "$LOCKDIR")"
assert_eq "HARNESS-141 AC-1: bystander is byte-identical" identical "$(bytes "$LOCKDIR/bystander" bystander)"
assert_eq "HARNESS-141 AC-1: .claude/state holds no entry named run.lock.*" 0 "$(records "$FIX")"
rm -rf "$LOCKDIR"

describe "HARNESS-141 AC-1 control  the same shim on the run's PATH, not armed: a live holder's lock is refused, unchanged"

reset "$FIX"; rla_reset
assert_eq "HARNESS-141 AC-1 control: precondition: the holder's pid really is running" alive "$(is_alive "$LIVE1")"
plant "$FIX" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
before="$(lock_snapshot "$FIX")"
run "$FIX" env PATH="$RLA:$PATH" bash scripts/gates.sh --gate unit
assert_eq "HARNESS-141 AC-1 control: the read shim's log shows four reads of a regular file and no swap (the pid read, then the refusal's three)" \
  "read file | read file | read file | read file" "$(rla_log)"
assert_eq "HARNESS-141 AC-1 control: exits 2" 2 "$RC"
assert_refused "HARNESS-141 AC-1 control" "$ERR" "scripts/gates.sh --gate unit" "$LIVE1" "$PLANT_STARTED" "scripts/selftest.sh ghost"
assert_eq "HARNESS-141 AC-1 control: no cannot line" 0 "$(count_line "$CANNOT" "$ERR")"
assert_eq "HARNESS-141 AC-1 control: no line beginning \`run-lock: reclaimed\`" 0 "$(count_re '^run-lock: reclaimed' "$ERR")"
assert_eq "HARNESS-141 AC-1 control: the gate command never runs" absent "$(present "$FIX/m/unit-ran")"
assert_eq "HARNESS-141 AC-1 control: the holder's lock is byte-identical afterwards" "$before" "$(lock_snapshot "$FIX")"
reset "$FIX"

describe "HARNESS-141  the block leaves no lock of either kind behind"

assert_eq "HARNESS-141: the fixture's lock path is absent - neither a file nor a directory - and no run.lock.* is left" \
  "absent 0" "$(dir_kind "$LOCKDIR") $(leftovers "$FIX")"

# ---------------------------------------------------------------------------
describe "AC-7  state and suite hygiene, in this repository"

README="$REPO_ROOT/.claude/state/README.md"
# state_row <path cell>   Table rows with that path cell whose last cell is yes.
state_row() {
  local p; p="$(printf '%s' "$1" | sed 's/[.*]/\\&/g')"
  tr -d '\r' < "$README" | grep -cE -- "^\\| \`$p\` +\\|.*\\| yes +\\|\$"
}
assert_eq "README has one run.lock row, hand-editable yes" 1 "$(state_row 'run.lock')"
assert_eq "README has one run.lock.<pid> row, hand-editable yes" 1 "$(state_row 'run.lock.<pid>')"
assert_eq "control: the same reader finds the existing mutations/*.active row" 1 "$(state_row 'mutations/*.active')"

git -C "$REPO_ROOT" check-ignore -q --no-index .claude/state/run.lock; rc=$?
assert_eq ".claude/state/run.lock is gitignored here" 0 "$rc"
git -C "$REPO_ROOT" check-ignore -q --no-index .claude/state/run.lock.12345; rc=$?
assert_eq ".claude/state/run.lock.<pid> is gitignored here" 0 "$rc"
git -C "$REPO_ROOT" check-ignore -q --no-index .claude/state/README.md; rc=$?
assert_eq "control: the same check reports .claude/state/README.md as not ignored" 1 "$rc"

# C-3 pins this line, exactly, because DV-1's single sed expression targets it.
assert_eq "scripts/run-lock.sh defines run_lock_alive on exactly the one line DV-1 mutates" 1 \
  "$(grep -cxF 'run_lock_alive() { kill -0 "$1" 2>/dev/null; }' "$REPO_ROOT/scripts/run-lock.sh" 2>/dev/null)"

summary "run-lock"
