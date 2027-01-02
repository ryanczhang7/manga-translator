#!/usr/bin/env bash
# Dispatch guard: who runs the two long runs of a story, and who checks them
# (HARNESS-085, inverted by HARNESS-135 - see below).
#
# HARNESS-085: the orchestrator ran on `fable` (on `opus` since HARNESS-101)
# and ran the full `bash scripts/gates.sh` at GREEN -> GATES and
# `SELFTEST_JOBS=4 bash scripts/selftest.sh` at GATES -> REVIEW itself. The user
# decided then that these two run in a feature-developer dispatch on the GATES
# row, which returns the attest record's fields, and that the orchestrator
# checks the verdict with `bash scripts/attest.sh check` (HARNESS-084).
# `bash scripts/check-boundaries.sh` takes seconds and stays inline (AC-3).
#
# HARNESS-135 (audit runtime-cut-2026-11-25, CY-6 and CY-7, decided) inverts
# the first half: the orchestrator runs the full gates at GREEN -> GATES and
# the `--changed` self-test at GATES -> REVIEW ITSELF, through
# `bash scripts/attest.sh --` with the Bash tool's `run_in_background`, checks
# its own record with `attest.sh check`, and a feature-developer is only the
# route a failure takes. The self-test of step 2 is started before step 1's
# diff review is dispatched. Release 155 stopped it when the review routed a
# fix; DV-4 measured that the stop does not stop the run on this host, and
# AM-1 amended AC-6 (R-1): the running self-test is left to finish, the fix
# is dispatched at once, its record is not read. AM-2 corrected AM-1's "the
# new self-test waits in the machine queue": this worktree's run lock refuses
# a second run rather than queueing it, so every run that checks the fix
# starts when the session is told the old run exited, and the steps start
# over with a new self-test. The
# HARNESS-085 and HARNESS-095 needles that pinned the dispatch are superseded
# by the story's Contract C-6, sites S-1 to S-5 (S-6, the allowed-tools
# entries, is procedure.test.sh's); the describes keep their HARNESS-085 names
# with a note naming this story, as HARNESS-098 did for HARNESS-096. One line
# per site at most, `<path>: <reason>`, the first reason that applies, so
# "reported with exactly one line" is a fact about the guard. The release-154
# texts are copied VERBATIM below (R154_*): they are the "today" controls, and
# what the real tree says while the story is in RED.
#
# The sites are prose, so nothing executes them; this is the shape `tdd-cycle`
# calls "code no machine you have can execute: grep for the shape". It pins
# that the instruction is present where the orchestrator and the subagent read
# it - not that either follows it.
#
# `dispatch_problems <root>` is run over REPO_ROOT, where it must print
# nothing, and over fixtures built compliant by construction with one thing
# regressed, where it must print exactly the one line the Contract pins. The
# fixtures are what make the real-tree assertion mean anything: a guard that
# never fires is satisfied by the real tree whatever the tree says. HARNESS-135
# DV-1 is the same probe against a REAL line, owned by GATES.
#
# Matching is pure bash (mapfile, case, [ = ]): no grep or awk fork per needle.
# HARNESS-023 measured 109 s against 10.6 s for the same output on Windows.
#
# The GATES -> REVIEW step parser (load, blank, trim, gates_steps, first_step,
# gates_bullet) is COPIED from procedure.test.sh rather than sourced. The two
# suites run under separate floors, and sourcing one suite from another would
# run its assertions twice and tie this floor to that file's count. They must
# agree on what "a step" is; if procedure.test.sh's parser changes, change this
# copy in the same commit. `blocks_of` is copied from attest.test.sh
# (HARNESS-134) for the same reason, and must agree with it on what "a block"
# is: text that ends at a blank line or where a list item starts.
#
# HARNESS-095 moved the long run from the full self-test to HARNESS-094's
# `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`; a self-test step still
# naming only the full run gets its own line saying it does not name the
# `--changed` command (kept by HARNESS-135, C-5).

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# --- the sites and needles (HARNESS-135 Contract C-6: settled, read out) -----
ADVANCE=".claude/commands/advance-story.md"
# HARNESS-136: the procedure text is in .claude/harness/procedure.md; the guards
# read it with the command file through procedure_view (_lib.sh).
COMPLETE=".claude/commands/complete-story.md"
LEADPO=".claude/agents/lead-po.md"
FEATDEV=".claude/agents/feature-developer.md"

# procedure.test.sh's needles, read out. Both spans carry both backticks: the
# full-run spelling is a prefix of the `--changed` one.
STEP_SELFTEST='`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
STEP_FULL='`SELFTEST_JOBS=4 bash scripts/selftest.sh`'
STEP_BOUNDARIES='`bash scripts/check-boundaries.sh`'
PARA_START='**GATES → REVIEW.**'
BULLET_START='- **GATES → REVIEW'
GG_START='**GREEN → GATES.**'

# The command needles end at the closing backtick of their code span, so
# `... gates.sh --fast` and a targeted `... selftest.sh --changed dispatch` do
# not satisfy them: `attest.sh check` is keyed by the exact words, and those
# are different records (HARNESS-085 C-5 as amended in RED, kept).
GG_RUN='bash scripts/attest.sh -- bash scripts/gates.sh`'
GG_CHECK='bash scripts/attest.sh check -- bash scripts/gates.sh`'
RUN_CHANGED='bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
CHECK_CHANGED='bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
BG='run_in_background'
DISPATCHED='feature-developer'

# S-1, advance-story's GREEN -> GATES region, cut to the `**GATES → REVIEW.**`
# line. The run's block is the first block holding GG_RUN and BG and not
# DISPATCHED: release 154's dispatch paragraph holds `feature-developer` and
# `failed`, so "does not dispatch" is judged by the block the run is in, never
# by the word's absence from the region. GG_GONE is the run-only dispatch's
# report. FAIL is matched as written: `failed` and `failure` hold it.
GG_GONE=('exit status' 'last line')
FAIL='fail'
# S-2, the first GATES -> REVIEW step holding STEP_SELFTEST. Release 154's step
# already holds all four S2_RUN needles (the dispatch ran it that way); what
# tells it from the new step is S2_RUN_NOT.
S2_RUN=("$RUN_CHANGED" "$BG" 'detached' "$CHECK_CHANGED")
S2_RUN_NOT='GATES row'
# AC-6 as amended by AM-1 and AM-2 (R-1): a fix routed while the self-test
# runs leaves it running, and every run that checks the fix is refused by this
# worktree's run lock until the old run exits. Three spans are refused, in
# this order, each with its own line: S2_STOPS, the release-155 stop rule;
# S2_NOTFIX, release 155's "not a fix" (no fix beside the run); S2_QUEUE,
# AM-1's wrong claim that a second run in this worktree queues. Then S2_FIX,
# the words of the amended criterion, every one required. Spans are matched
# as written: "stop the running ..." holds `stop the run`, and "is not a fix"
# holds `not a fix` - the criterion says the step no longer holds the span.
# `do not poll` and "The session is told when the run exits" are NOT needles:
# step 2 already says both of the original run, so they could not fail (AM-2).
S2_STOPS='stop the run'
S2_NOTFIX='not a fix'
S2_QUEUE='waits in the machine queue'
S2_FIX=('is not stopped' 'dispatched at once' 'not read' '`void`' '`stale`'
  'refused, not queued' "this worktree's run lock"
  'when the session is told the old run exited' 'no retry loop')
S2_BOTH=('Verdict: Ship.' '`exit: 0`')
# S-3, the GATES -> REVIEW step numbered 1.
S3_START=('step 2' 'before the review is dispatched')
S3_STILL='It comes before the self-test because'
# AM-3 (R-2): the brief no longer allows `one named suite` - a named suite
# takes this worktree's run lock and is refused (exit 2) while the self-test
# holds it. S3_SUITE is refused BEFORE S3_BRIEF is required, its own line, so
# release 155's brief (which holds `one named suite` and lacks the copy
# clause) is reported as what it is - "still lets the reviewer run one named
# suite" - rather than as a missing clause.
S3_SUITE='one named suite'
S3_BRIEF=('writes nothing in the worktree' 'in a copy outside the worktree')
# AM-1 (R-1): release 155's step 1 closed on "... stops that run first".
S3_STOPS='stops that run first'
# S-4, complete-story's GATES -> REVIEW bullet. `bash scripts/attest.sh --` is
# not a substring of `bash scripts/attest.sh check --`, so the check span does
# not satisfy the run needle.
S4_RUN=("$BG" 'bash scripts/attest.sh --' "$CHECK_CHANGED")
S4_RUN_NOT='returns a verdict'
S4_START='before the review is dispatched'
S4_START_NOT='so it comes before the self-test'
# AM-1, AM-2 (R-1): release 155's bullet said "a fix the review routes stops
# it first"; the amended bullet says the fix is dispatched at once and the
# runs that check it start when the old self-test exits.
S4_FIX=('dispatched at once' 'start when the old self-test exits')
S4_FIX_NOT='stops it first'
# S-5. STEP_SELFTEST with its opening backtick: the check span contains it
# without one. HARNESS-156 (story C-5): S-5 was lead-po.md's
# `## Orchestrating` and `## More than one worktree`; it reads the homes the
# registry gives their rules now, the procedure's GATES part (po.orch.long-runs,
# po.orch.claim) and the parallel-stories skill (po.worktrees).
S5_PROC='.claude/harness/procedure.md'
S5_END='**REVIEW → DONE.**'
WT_SKILL='.claude/skills/parallel-stories/SKILL.md'
S5_RUN=("$STEP_SELFTEST" "$BG" "$CHECK_CHANGED")
S5_WAIT='are not yours to wait on'
S5_JOINT='Dispatch `bash scripts/gates.sh` there'
# Kept (HARNESS-085 AC-3, AC-4, AC-5).
COMMIT_RE='^[0-9]+\. Commit'
OLD_RUNG='every rung is something you run, not'
ATTEST_CHECK='bash scripts/attest.sh check'
RUN_HEAD='## Run and report'
RUN_NEEDLES=(
  'bash scripts/attest.sh --'
  'exit:'
  'last:'
  'duration:'
  'log:'
  'change nothing'
  'alone'
  'GATES rules'
)

# The lines, as C-6 pins them: `<relative-path>: <reason>`.
L_S1_RUN="$ADVANCE: GREEN → GATES does not run the full gate run itself"
L_S1_DISPATCH="$ADVANCE: GREEN → GATES still dispatches the full gate run"
L_S1_FD="$ADVANCE: GREEN → GATES dispatches a feature-developer for something other than a failure"
L_S1_CHECK="$ADVANCE: GREEN → GATES does not check its own run"
# C-6 S-1 fifth row, added in RED (Contract amended in place): AC-1's order
# "the record check, then the run" had no row of its own.
L_S1_ORDER="$ADVANCE: GREEN → GATES runs the full gate run before it checks GREEN's record"
L_S2_RUN="$ADVANCE: the self-test step does not run the self-test itself"
# AM-1 (R-1) replaces "does not say when a running self-test is stopped".
L_S2_STOPS="$ADVANCE: the self-test step still stops a running self-test for a fix"
L_S2_NOTFIX="$ADVANCE: the self-test step still says no fix runs beside a running self-test"
L_S2_QUEUE="$ADVANCE: the self-test step says a second run in this worktree waits in the machine queue"
L_S2_FIX="$ADVANCE: the self-test step does not say a running self-test is left to finish"
L_S2_BOTH="$ADVANCE: the self-test step does not require both the verdict and the record"
L_S3_START="$ADVANCE: GATES → REVIEW step 1 does not start the self-test before the review"
L_S3_STILL="$ADVANCE: GATES → REVIEW step 1 still says the review comes before the self-test"
L_S3_BRIEF="$ADVANCE: GATES → REVIEW step 1 does not tell the reviewer a self-test may be running"
L_S3_STOPS="$ADVANCE: GATES → REVIEW step 1 still says a fix stops the running self-test"
L_S3_SUITE="$ADVANCE: GATES → REVIEW step 1 still lets the reviewer run one named suite"
L_S4_RUN="$COMPLETE: its GATES → REVIEW bullet does not say you run the long runs yourself"
L_S4_START="$COMPLETE: its GATES → REVIEW bullet does not start the self-test before the review"
L_S4_FIX="$COMPLETE: its GATES → REVIEW bullet does not say a fix is dispatched at once and checked when the old self-test exits"
L_S5_NOPART="$S5_PROC: has no \`**GATES → REVIEW.**\` part"
L_S5_RUN="$S5_PROC, its GATES part: does not run the long runs itself"
L_S5_WAIT="$S5_PROC, its GATES part: still says the long runs are not yours to wait on"
L_S5_JOINT="$WT_SKILL: still dispatches the joint gate run"
# Kept.
L_BOUND="$ADVANCE: the check-boundaries step dispatches a run that takes seconds"
L_COMMIT="$ADVANCE: the check-boundaries step does not come after the commit step"
L_RUNG="$S5_PROC, its GATES part: still runs every rung itself"
L_CHECK="$S5_PROC, its GATES part: does not name \`bash scripts/attest.sh check\`"
L_NOHEAD="$FEATDEV: has no ## Run and report section"
l_runsay() { printf '%s: ## Run and report does not say `%s`' "$FEATDEV" "$1"; }
# HARNESS-095 (AC-4), kept: a self-test step naming the full run and no
# `--changed` command at all is the HARNESS-094 text.
L_NOCHANGED="$ADVANCE: the self-test step does not name \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`"

# --- pure-bash region helpers -------------------------------------------------
# load, blank, trim, gates_steps, first_step and gates_bullet are copied from
# procedure.test.sh (see the header for why they are not sourced).

# load <file>   LN := the file's lines, a trailing CR stripped from each so a
# CRLF checkout (core.autocrlf) reads the same as an LF one.
load() {
  local i
  LN=(); mapfile -t LN < "$1"
  for i in "${!LN[@]}"; do LN[$i]="${LN[$i]%$'\r'}"; done
}

# blank <line>   Empty or whitespace only.
blank() { [ -z "${1//[[:space:]]/}" ]; }

# trim <s>   T := <s> without leading and trailing whitespace.
trim() {
  T="$1"
  T="${T#"${T%%[![:space:]]*}"}"
  T="${T%"${T##*[![:space:]]}"}"
}

# gates_steps   (procedure.test.sh) advance-story's GATES -> REVIEW paragraph:
# from the first line beginning `**GATES → REVIEW.**` to just before the next
# line beginning `**`, or EOF. A line matching `^[0-9]+\. ` starts a step; the
# step continues over following non-blank lines that start with whitespace.
# SN[k] := the k-th step's number, ST[k] := its lines, newline-joined.
gates_steps() {
  local l on=0 k=-1 in_step=0 re='^([0-9]+)\. '
  HAS_PARA=0; SN=(); ST=()
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#PARA_START}}" = "$PARA_START" ] && { on=1; HAS_PARA=1; }
      continue
    fi
    [ "${l:0:2}" = "**" ] && break
    if [[ $l =~ $re ]]; then
      k=$((k + 1)); SN[$k]="${BASH_REMATCH[1]}"; ST[$k]="$l"; in_step=1
    elif [ "$in_step" = 1 ] && ! blank "$l" && [[ $l == [[:space:]]* ]]; then
      ST[$k]="${ST[$k]}"$'\n'"$l"
    else
      in_step=0
    fi
  done
  return 0
}

# first_step <needle>   (procedure.test.sh) K := the index of the first step
# containing <needle> as a fixed string, or -1.
first_step() {
  local k
  K=-1
  for k in "${!ST[@]}"; do
    case "${ST[$k]}" in *"$1"*) K=$k; return 0 ;; esac
  done
  return 0
}

# gates_bullet   (procedure.test.sh) R := complete-story's bullet: the first
# line beginning `- **GATES → REVIEW`, plus the lines after it up to, not
# including, the next line beginning `- ` or a blank line.
gates_bullet() {
  local l on=0
  R=""; HAS_BULLET=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#BULLET_START}}" = "$BULLET_START" ] && { on=1; HAS_BULLET=1; R="$l"; }
      continue
    fi
    if [ "${l:0:2}" = "- " ] || blank "$l"; then break; fi
    R="$R"$'\n'"$l"
  done
  return 0
}

# --- this suite's own helpers -------------------------------------------------

# flat <text>   F := <text>'s lines, each trimmed, joined by one space. A needle
# is matched against F, so prose reflowed across a line break still matches -
# and, for an ABSENCE needle, still counts as present: the old rung sentence
# wrapped after `run,` is the same sentence (fixture `rung-wrapped`).
flat() {
  local l; local -a xs
  F=""
  mapfile -t xs <<<"$1"
  for l in "${xs[@]}"; do
    trim "$l"
    [ -z "$T" ] && continue
    if [ -z "$F" ]; then F="$T"; else F="$F $T"; fi
  done
  return 0
}

# all_in <text> <needle>...   Succeeds when flat <text> contains every needle.
all_in() {
  local w
  flat "$1"; shift
  for w in "$@"; do
    case "$F" in *"$w"*) ;; *) return 1 ;; esac
  done
  return 0
}

# gg_region   GL := advance-story's GREEN -> GATES region, as lines: from the
# first line beginning `**GREEN → GATES.**` to just before the next line
# beginning `**GATES → REVIEW.**`, or EOF (HARNESS-135 AC-1: "to the
# `**GATES → REVIEW.**` line"). A bold paragraph in between - `**The stamp
# covers ...**`, `**A required gate reported `BLOCKED` ...**` - does not end it.
# HAS_GG := 1 when the region exists.
gg_region() {
  local l on=0
  GL=(); HAS_GG=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#GG_START}}" = "$GG_START" ] && { on=1; HAS_GG=1; GL=("$l"); }
      continue
    fi
    [ "${l:0:${#PARA_START}}" = "$PARA_START" ] && break
    GL+=("$l")
  done
  return 0
}

# blocks_of <line>...   (attest.test.sh, HARNESS-134) BL := the lines' blocks,
# each flattened: a block ends at a blank line and before a line that starts a
# list item (`- `, `N. `, indented or not). A numbered step with its
# continuation lines is one block; so is a paragraph.
blocks_of() {
  local l cur="" re='^[[:space:]]*([0-9]+\. |- )'
  BL=()
  for l in "$@" ""; do
    if blank "$l" || [[ $l =~ $re ]]; then
      [ -n "$cur" ] && BL+=("$cur")
      cur=""
      blank "$l" && continue
    fi
    trim "$l"
    cur="${cur:+$cur }$T"
  done
  return 0
}

# section <heading>   SEC := the lines after the line EQUAL to <heading>, up to
# the next line beginning `## ` or EOF, newline-joined. HAS_SEC := 1 when the
# heading exists. `## Run and report (dispatch)` is not `## Run and report`.
section() {
  local l on=0
  SEC=""; HAS_SEC=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "$l" = "$1" ] && { on=1; HAS_SEC=1; }
      continue
    fi
    [ "${l:0:3}" = "## " ] && break
    SEC="$SEC"$'\n'"$l"
  done
  return 0
}

# paragraphs <text>   PG := <text>'s paragraphs (maximal runs of non-blank
# lines), each flattened as `flat` does.
paragraphs() {
  local l cur=""; local -a xs
  PG=()
  mapfile -t xs <<<"$1"
  for l in "${xs[@]}" ""; do
    if blank "$l"; then
      [ -n "$cur" ] && PG+=("$cur")
      cur=""
    else
      trim "$l"
      if [ -z "$cur" ]; then cur="$T"; else cur="$cur $T"; fi
    fi
  done
  return 0
}

# --- the guard, one function per site (HARNESS-135 C-6) -------------------------
# Each prints at most one line, the first reason in C-6's order that applies.

# s1_problem   S-1, over the loaded advance-story.
s1_problem() {
  local i b w kr=-1 ok=0 pre=""
  gg_region
  if [ "$HAS_GG" = 0 ]; then printf '%s\n' "$L_S1_RUN"; return 0; fi
  blocks_of "${GL[@]}"
  for i in "${!BL[@]}"; do
    b="${BL[$i]}"
    case "$b" in *"$GG_RUN"*) ;; *) continue ;; esac
    case "$b" in *"$BG"*) ;; *) continue ;; esac
    case "$b" in *"$DISPATCHED"*) continue ;; esac
    kr=$i; break
  done
  if [ "$kr" = -1 ]; then printf '%s\n' "$L_S1_RUN"; return 0; fi
  for b in "${BL[@]}"; do
    for w in "${GG_GONE[@]}"; do
      case "$b" in *"$w"*) printf '%s\n' "$L_S1_DISPATCH"; return 0 ;; esac
    done
  done
  for b in "${BL[@]}"; do
    case "$b" in
      *"$DISPATCHED"*) case "$b" in *"$FAIL"*) ;; *) printf '%s\n' "$L_S1_FD"; return 0 ;; esac ;;
    esac
  done
  for ((i = kr; i < ${#BL[@]}; i++)); do
    case "${BL[$i]}" in *"$GG_CHECK"*) ok=1; break ;; esac
  done
  if [ "$ok" = 0 ]; then printf '%s\n' "$L_S1_CHECK"; return 0; fi
  # The amended fifth row: the record check comes before the run - in an
  # earlier block, or earlier in the run's own block.
  for ((i = 0; i < kr; i++)); do pre="$pre ${BL[$i]}"; done
  pre="$pre ${BL[$kr]%%"$GG_RUN"*}"
  case "$pre" in *"$GG_CHECK"*) ;; *) printf '%s\n' "$L_S1_ORDER" ;; esac
  return 0
}

# s2_problem   S-2, over the steps gates_steps read.
s2_problem() {
  local w
  first_step "$STEP_SELFTEST"
  if [ "$K" = "-1" ]; then
    # HARNESS-095, kept: a step naming the full run instead is the HARNESS-094
    # text, and says so; no self-test step at all is S-2's first line.
    first_step "$STEP_FULL"
    if [ "$K" != "-1" ]; then printf '%s\n' "$L_NOCHANGED"; else printf '%s\n' "$L_S2_RUN"; fi
    return 0
  fi
  flat "${ST[$K]}"
  for w in "${S2_RUN[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S2_RUN"; return 0 ;; esac
  done
  case "$F" in *"$S2_RUN_NOT"*) printf '%s\n' "$L_S2_RUN"; return 0 ;; esac
  case "$F" in *"$S2_STOPS"*) printf '%s\n' "$L_S2_STOPS"; return 0 ;; esac
  case "$F" in *"$S2_NOTFIX"*) printf '%s\n' "$L_S2_NOTFIX"; return 0 ;; esac
  case "$F" in *"$S2_QUEUE"*) printf '%s\n' "$L_S2_QUEUE"; return 0 ;; esac
  for w in "${S2_FIX[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S2_FIX"; return 0 ;; esac
  done
  for w in "${S2_BOTH[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S2_BOTH"; return 0 ;; esac
  done
  return 0
}

# s3_problem   S-3, over the step NUMBERED 1 (not the first step listed).
s3_problem() {
  local k k1=-1 w
  for k in "${!SN[@]}"; do [ "${SN[$k]}" = 1 ] && { k1=$k; break; }; done
  if [ "$k1" = -1 ]; then printf '%s\n' "$L_S3_START"; return 0; fi
  flat "${ST[$k1]}"
  for w in "${S3_START[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S3_START"; return 0 ;; esac
  done
  case "$F" in *"$S3_STILL"*) printf '%s\n' "$L_S3_STILL"; return 0 ;; esac
  case "$F" in *"$S3_SUITE"*) printf '%s\n' "$L_S3_SUITE"; return 0 ;; esac
  for w in "${S3_BRIEF[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S3_BRIEF"; return 0 ;; esac
  done
  case "$F" in *"$S3_STOPS"*) printf '%s\n' "$L_S3_STOPS" ;; esac
  return 0
}

# s4_problem   S-4, over the loaded complete-story.
s4_problem() {
  local w
  gates_bullet
  if [ "$HAS_BULLET" = 0 ]; then printf '%s\n' "$L_S4_RUN"; return 0; fi
  flat "$R"
  for w in "${S4_RUN[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S4_RUN"; return 0 ;; esac
  done
  case "$F" in *"$S4_RUN_NOT"*) printf '%s\n' "$L_S4_RUN"; return 0 ;; esac
  case "$F" in *"$S4_START"*) ;; *) printf '%s\n' "$L_S4_START"; return 0 ;; esac
  case "$F" in *"$S4_START_NOT"*) printf '%s\n' "$L_S4_START"; return 0 ;; esac
  case "$F" in *"$S4_FIX_NOT"*) printf '%s\n' "$L_S4_FIX"; return 0 ;; esac
  for w in "${S4_FIX[@]}"; do
    case "$F" in *"$w"*) ;; *) printf '%s\n' "$L_S4_FIX"; return 0 ;; esac
  done
  return 0
}

# s5_part   SEC := the procedure's GATES part, read from the loaded procedure.md
# alone, as `bash scripts/procedure.sh` cuts it: from the first line beginning
# `**GATES → REVIEW.**` to just before the next line beginning
# `**REVIEW → DONE.**`, or EOF. HAS_SEC := 1 when it exists (HARNESS-156).
s5_part() {
  local l on=0
  SEC=""; HAS_SEC=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#PARA_START}}" = "$PARA_START" ] && { on=1; HAS_SEC=1; SEC="$l"; }
      continue
    fi
    [ "${l:0:${#S5_END}}" = "$S5_END" ] && break
    SEC="$SEC"$'\n'"$l"
  done
  return 0
}

# s5_problem   S-5, then the kept rung and check lines, over the loaded
# procedure.md's GATES part (HARNESS-156: po.orch.long-runs' and
# po.orch.claim's home at GATES; they were the lead-po agent's orchestrating
# section).
# S-5's joint-run reason is the parallel-stories skill's, read by s5_joint
# first, and keeps its place in C-6's order: at most one S-5 line.
s5_problem() {
  local p long=0 wait=0 rung=0 check=0
  s5_part
  if [ "$HAS_SEC" = 0 ]; then printf '%s\n' "$L_S5_NOPART"; return 0; fi
  paragraphs "$SEC"
  for p in "${PG[@]}"; do
    all_in "$p" "${S5_RUN[@]}" && long=1
    case "$p" in *"$S5_WAIT"*) wait=1 ;; esac
    case "$p" in *"$OLD_RUNG"*) rung=1 ;; esac
    case "$p" in *"$ATTEST_CHECK"*) check=1 ;; esac
  done
  if [ "$long" = 0 ]; then printf '%s\n' "$L_S5_RUN"
  elif [ "$wait" = 1 ]; then printf '%s\n' "$L_S5_WAIT"
  elif [ "$S5_JOINT_HIT" = 1 ]; then printf '%s\n' "$L_S5_JOINT"
  fi
  [ "$rung" = 0 ] || printf '%s\n' "$L_RUNG"
  [ "$check" = 1 ] || printf '%s\n' "$L_CHECK"
  return 0
}

# s5_joint   S5_JOINT_HIT := 1 when the loaded parallel-stories skill, whole,
# still dispatches the joint gate run (HARNESS-156: po.worktrees' home; it was
# the lead-po agent's worktree section).
s5_joint() {
  S5_JOINT_HIT=0
  flat "$(printf '%s\n' "${LN[@]}")"
  case "$F" in *"$S5_JOINT"*) S5_JOINT_HIT=1 ;; esac
  return 0
}

# dispatch_problems <root>   One line `<relative-path>: <reason>` per
# violation; silent when compliant. Always returns 0: the output is the
# verdict. Order: advance-story S-1, S-2, S-3, the check-boundaries step;
# complete-story S-4; the procedure's GATES part S-5, rung, check, then the
# parallel-stories skill's joint run (HARNESS-156: both were lead-po.md's);
# feature-developer.
dispatch_problems() {
  local root="$1" kb kc k w
  if [ ! -f "$root/$ADVANCE" ]; then
    printf '%s: file is missing\n' "$ADVANCE"
  else
    load <(procedure_view "$root")
    s1_problem
    gates_steps
    s2_problem
    s3_problem
    # The boundaries step (HARNESS-085 AC-3, kept): judged only when it
    # exists. Its absence, and its order against the phase step, are
    # procedure.test.sh's to report.
    first_step "$STEP_BOUNDARIES"; kb=$K
    if [ "$kb" != "-1" ]; then
      flat "${ST[$kb]}"
      case "$F" in *"$DISPATCHED"*) printf '%s\n' "$L_BOUND" ;; esac
      kc=-1
      for k in "${!ST[@]}"; do
        [[ ${ST[$k]} =~ $COMMIT_RE ]] && { kc=$k; break; }
      done
      if [ "$kc" = "-1" ] || [ "${SN[$kc]}" -ge "${SN[$kb]}" ]; then
        printf '%s\n' "$L_COMMIT"
      fi
    fi
  fi
  if [ ! -f "$root/$COMPLETE" ]; then
    printf '%s: file is missing\n' "$COMPLETE"
  else
    load "$root/$COMPLETE"
    s4_problem
  fi
  S5_JOINT_HIT=0
  [ -f "$root/$WT_SKILL" ] && { load "$root/$WT_SKILL"; s5_joint; }
  if [ ! -f "$root/$S5_PROC" ]; then
    printf '%s: file is missing\n' "$S5_PROC"
  else
    load "$root/$S5_PROC"
    s5_problem
  fi
  [ -f "$root/$WT_SKILL" ] || printf '%s: file is missing\n' "$WT_SKILL"
  # feature-developer: ## Run and report (HARNESS-085 AC-5, kept).
  if [ ! -f "$root/$FEATDEV" ]; then
    printf '%s: file is missing\n' "$FEATDEV"
  else
    load "$root/$FEATDEV"
    section "$RUN_HEAD"
    if [ "$HAS_SEC" = 0 ]; then
      printf '%s\n' "$L_NOHEAD"
    else
      flat "$SEC"
      for w in "${RUN_NEEDLES[@]}"; do
        case "$F" in *"$w"*) ;; *) l_runsay "$w"; printf '\n' ;; esac
      done
    fi
  fi
  return 0
}

# --- the release-154 texts, VERBATIM (HARNESS-135 C-5: the "today" controls) ---
# Copied byte for byte from main at 196bacf (release 154), which is what the
# real tree says while this story is in RED. Each is the site an AC names:
# advance-story.md 188-259 (GREEN → GATES through the `gates.sh` summary
# paragraph; the stamp and BLOCKED paragraphs after it carry no needle),
# 304-330 (GATES → REVIEW step 1), 331-399 (step 2); complete-story.md 45-69
# (the GATES → REVIEW bullet); lead-po.md 166-181 (the long-run paragraph),
# 183-184 (the ladder sentence) and the **Two PRs at REVIEW.** paragraph of
# `## More than one worktree`. Never refreshed from the tree: a control that
# follows the tree stops being a control.
R154_GG="$(cat <<'R154'
**GREEN → GATES.** GREEN closed with the full gate run; GATES runs it again
only when that record no longer describes the tree. In this order:

1. Set the phase.
2. Run every entry in `## Deferred verifications` that names GATES as its
   owner, and paste what happened into the block: what was mutated, which
   assertion went red, and that the file was restored. Use `scripts/mutate.sh`,
   which is allowed in every phase and verifies its own restore, and run each
   entry against the one suite that holds its assertion, not the full suite.
   How many entries a story carries is the budget in `rules.md`, "Mutation
   work per story": by default one "defect put back" mutation for the story's
   central claim, plus what the law owes for tests written against existing
   code; a format or codec story may add one wrong **value** mutation.
   Anything beyond that — earning every assertion that passed on arrival — is
   `/audit-mutations`' work, not this phase's. If an entry can no longer run,
   write `WAIVED` and the reason; leaving it silent is what
   `check-boundaries.sh` refuses. An entry that fails (the mutation was not
   caught) means a test is wrong: return to RED, as below.
3. `bash scripts/mutate.sh --check`. Not clean: stop, as `gates.sh` would
   have; a mutation that could not be restored is not a tree to judge.
4. `bash scripts/attest.sh check -- bash scripts/gates.sh`. `fresh` with
   `exit: 0`, `All required gates passed` in the log it names, and the
   story's `## Gate results` showing `result: pass` with the `tree:` of the
   stamp's `TREE=`: the full run GREEN made judged the code GATES holds, and
   it stands. The record is keyed to the tree, not the story, so without that
   `## Gate results` it is another run's. Do not run it
   again and do not dispatch; write one line in `## Notes`,
   `- GATES (<date>): GREEN's full gate run stands, tree <hash>; not run again.`
5. Otherwise (`stale`, `void`, `none`, a non-zero `exit:`, or no passing
   `## Gate results` on that tree) dispatch the
   full run as below. The dispatch happens only when the answer is
   not `fresh` with `exit: 0`, or the story has no passing
   `## Gate results` on that tree.

The dispatch: a **feature-developer** on the GATES row of `models.conf` to run
the full gates, with the brief below. It runs
`bash scripts/attest.sh -- bash scripts/gates.sh` and returns its verdict: the
exit status, last line, duration and log path (the record's `exit:`, `last:`,
`duration:` and `log:`), and the model it resolved to. Check it with
`bash scripts/attest.sh check -- bash scripts/gates.sh`: require `fresh`, read
`exit:` (0 passed, 1 failed or not recorded, 3 BLOCKED, the paragraph below)
and the verdict line in the log it names, `All required gates passed ...` or
`N required gate(s) failed.`, and record the resolved model under
`## Model guidance`. For this command `last:` is the check-boundaries tip
printed after the verdict, not the verdict.
`stale`, `void` or `none` means it did not run that command on this tree: send
it back, and say so in `## Notes`.

The brief, here and for the self-test at GATES → REVIEW: the worktree's
absolute path and "run every command from there"; the one command, through
`bash scripts/attest.sh --`; "run nothing else in this worktree while it runs";
and "change nothing, unless the command is `bash scripts/gates.sh` and a
required gate fails: then fix it under your GATES rules and run it again".
While it is out, you run nothing in that worktree either.

The run you dispatched may be waiting in the machine-wide queue behind another
tree's full run (`run-queue: queued:` in its log). Before you tell the user a
long run is "running" or "still in progress", run `bash scripts/run-status.sh`
in that worktree and say what it says: when it is queued, say
`queued behind <tree> since <time>`. `run-status.sh` only reads, so it is the
one command allowed in that worktree while the run is out. Never stop a queued
run to requeue it, and never start a second one beside it; a wait in the queue
is not the stall the orphan advice at GATES → REVIEW is about. The brief adds the same clause: a
queued run is waiting, `bash scripts/run-status.sh` says behind what, and it is
never stopped to be requeued.

`gates.sh` writes its own summary into the story's `## Gate results`, whoever
runs it; never paste or edit one. A failure the dispatch could not fix goes
back to the **feature-developer**, unless the failure
means a test is wrong — in which case return the story to RED (see below). A
`WARN` on an optional gate is read, not skipped; a known permanent failure gets
a `waiver` line with its reason.
R154
)"
R154_S1="$(cat <<'R154'
1. Review the story's diff and its callers with the `diff-review` skill.
   Dispatch a **fresh** `lead-po` on the DIFF-REVIEW row of `models.conf`,
   with the model that `bash scripts/plan.sh models $1` prints for that row -
   read it there, so a story planned before the row existed still gets it,
   unless the story's `## Model guidance` records a departure for that row,
   which outranks the policy file. It changes no file and
   returns its report. Paste that report into a `## Diff review` section of
   the story, directly above `## Gate results`, and record the model the
   dispatch resolved to. Every finding carries a `Route` label, `GATES`,
   `RED` or `AMEND`, and the orchestrator follows the label; it does not
   choose the route. Before acting on one, run `bash scripts/classify.sh` on
   each path the finding's Fix names and read each category against the
   phase table in `rules.md`: a `GATES` label whose fix names a `test` path,
   a `RED` label whose fix names only `source` or `config` paths, or an
   `AMEND` label with no `AC-<n>`, cannot be followed, and goes back to a
   fresh dispatch on the DIFF-REVIEW row, with the classification pasted, to
   be relabelled - never relabelled by you. Where the paths classify as
   `harness` the lock permits both phases and the check passes; the label
   decides. A `GATES` finding (a Must fix in the code) is made in GATES by a
   feature-developer dispatch; the tree has changed, so
   `bash scripts/gates.sh` runs again and these steps start over, with a
   review of the fix. A `RED` finding, a test added or changed, is a return
   to RED, with a `## Regressions` entry. An `AMEND` finding, an acceptance
   criterion in question, is an `## Amendments` question for the user. Go on
   only once the report's last line is `Verdict: Ship.`.
   It comes before the self-test because a fix changes the tree, and a fix
   found after the self-test wastes that run.
R154
)"
R154_S2="$(cat <<'R154'
2. `bash scripts/selftest-needed.sh` — it answers `run` (exit 0) when the
   story's changes, committed or not, include a path `classify.sh` calls
   `harness` - the files the harness suites read - and `skip` (exit 1)
   otherwise. When it cannot compute the diff (for example no base to compare
   against, no merge base, git failing, or its own library or `paths.conf`
   not loading) it says why and answers `run`. On `skip`,
   paste its line into `## Notes` as
   `- Self-test skipped at GATES → REVIEW (<date>): selftest-needed: skip — ...`
   and go on to step 3. A skipped run is deferred to CI, not lost: the full
   self-test still runs there, on the PR, or on the workflow's schedule
   where the step is `selftest.sh --ci`, which skips the upstream suites
   on the same answer. On `run`,
   `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` — the suites this
   story's diff can break, once, while the story is still at GATES.
   `selftest-needed.sh --suites` chooses them: a suite that mentions a
   changed path and does not declare it `fixture-only`, a changed suite
   itself, the five tree-scanning suites for the paths they scan, and every
   suite when a path cannot be placed or the library or a fixture conf changed; the full run's
   floors audit runs first. CI runs every suite, and one the story never
   touched can still fail on its change: a
   line number another suite pins, a floor, a value an upstream suite
   asserts. Dispatch it to a `feature-developer` on the GATES row, with the
   GREEN → GATES brief: it runs
   `bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`
   detached (the Bash tool's `run_in_background` with its longest timeout,
   or `nohup` from a shell), so that a tool timeout cannot kill it, and
   alone: nothing else runs in this worktree until it exits, not
   `gates.sh`, not a second self-test, nothing of yours. It returns the
   verdict, and you check it with
   `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`,
   requiring `fresh`. Give it the expectation: CI's whole job takes about 2-4
   minutes. On the Windows host this harness is developed on, the full
   self-test took 336 s at `SELFTEST_JOBS=4` against 1,135 s serial
   (HARNESS-036), 2,894-17,015 s serial while other test runs shared the
   host (HARNESS-050..068), and 3,845-11,419 s in HARNESS-086..088.
   HARNESS-094 measured `--changed` once: it selected
   21 of 34 suites and took 6,444 s, where the full run had taken 12,502 s
   just before it on the same loaded host. That is one observation, not a
   ratio to plan by. A slow run is slower, not wrong, most often because
   other test runs share the host: keep the value, do not swap in named
   suites. If a run
   goes far past the last duration a story recorded, look for an orphaned
   self-test or gate run before blaming the host; one run stalled past an
   hour beside an orphan and passed alone. Judge it by the record's `exit:`
   and its `last:` line, `N harness suite(s) passed.`, and paste both, with
   the `duration:` and the header line the run prints first,
   `selftest: --changed — ...` (either `every suite: <reason>` or
   `<k> of <n> suite(s) selected: <names>`), into `## Notes`. A failure
   takes GATES' own routes: the feature-developer, or RED if a test is
   wrong. A fix changes the tree, so `bash scripts/gates.sh` runs again and
   these steps start over.
   The full run, `SELFTEST_JOBS=4 bash scripts/selftest.sh`, is still the
   option, dispatched, attested and checked the same way in place of the
   `--changed` run, in exactly three cases. (a) The `--changed` header says
   `every suite`: the run already is the full one, and there is nothing to
   decide. (b) The story changed a script that other scripts invoke, and
   you cannot name the suite that exercises the caller: `--suites` places a
   path by the suites that mention it, not by who calls it, which is
   HARNESS-094's declared limit. (c) CI's self-test failed on the PR in a
   suite the local `--changed` run had not selected. That failure is seen
   at REVIEW, so go back to this step with
   `bash scripts/phase.sh set $1 GATES`, fix, run `bash scripts/gates.sh`,
   and start these steps over from the review of the fix, with the full
   run in place of `--changed` at this step, before pushing again; leaving
   REVIEW follows the ordering rule below. Record in `## Notes` which
   suite the selection missed. The orphan and host-load advice above
   applies to it unchanged. CI runs every suite on the PR either way; in
   this repository its `gates` check is not required on `main`, so the
   merge is where the user reads CI's full run.
R154
)"
R154_BULLET="$(cat <<'R154'
- **GATES → REVIEW opens with a review of the diff and its callers**, by the
  `diff-review` skill on a fresh `lead-po` dispatch on the DIFF-REVIEW row,
  its model read from `bash scripts/plan.sh models $1`, and goes on only on
  `Verdict: Ship.`; each finding carries a `Route` label that you follow and
  check with `bash scripts/classify.sh`, never choose, as step 1 of
  advance-story's GATES → REVIEW says; a fix it asks for changes the tree, so
  it comes before the self-test. `bash scripts/selftest-needed.sh` decides whether
  `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`, the suites the
  diff can break, runs at all - only when the diff touches a `harness`
  path; on `skip` its line goes into `## Notes` and the full self-test
  still runs in CI, on the PR or, where the step is `selftest.sh --ci`, on
  its schedule - and when it runs, it runs detached and alone, while the story
  is still at GATES. The full run, `SELFTEST_JOBS=4 bash scripts/selftest.sh`,
  takes its place only in the three cases advance-story's step 2 names.
  The full gates and the self-test each run in a `feature-developer`
  dispatch on the GATES row that returns a verdict you check with
  `bash scripts/attest.sh check` - for the self-test,
  `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`;
  `bash scripts/check-boundaries.sh` stays your own run. Then it sets the phase before
  committing, runs `bash scripts/check-boundaries.sh`, and pushes and opens
  the PR. A suite the story never touched can fail on its change, and CI runs
  them all. `check-boundaries.sh` reads the phase out of the *committed*
  frontmatter, so a commit made while the story still says `phase: GATES` is
  one CI rejects — intermittently, depending on when that job runs, which is
  worse than always.
R154
)"
R154_LONG="$(cat <<'R154'
The two long runs, the full `bash scripts/gates.sh` and
`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` (or the full
`SELFTEST_JOBS=4 bash scripts/selftest.sh`, in the three cases
`/advance-story` names), are not yours to wait on: a wait of
hours outlasts the prompt cache, and the turn after it re-reads your whole
context uncached. Each goes to a `feature-developer` on the GATES row, with the
brief `/advance-story` gives, and comes back as a verdict you check with
`bash scripts/attest.sh check` - for the self-test,
`bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`.
`bash scripts/check-boundaries.sh` takes
seconds and stays your own run. The full gate run is GREEN's closing run,
`bash scripts/attest.sh -- bash scripts/gates.sh`, made by the GREEN dispatch;
at GATES it goes to the GATES row only when
`bash scripts/attest.sh check -- bash scripts/gates.sh` is not `fresh` with
`exit: 0` or the story's `## Gate results` shows no passing run on that tree -
a record that is fresh and passing already judged the code GATES holds.
R154
)"
R154_RUNG="$(cat <<'R154'
Verification is a ladder, and every rung is something you run, or have run
under `scripts/attest.sh` and check - never something you are told:
R154
)"
R154_TWOPRS="$(cat <<'R154'
**Two PRs at REVIEW.** Report a merge order and the reason for it. Use a
dependency or backlog order when one exists. If neither exists, say so, and
put first the PR that has the smaller effect on the other branch. Say plainly
that the second PR's gates ran against a tree without the first. Never say or
imply that the two were verified together, because no gate here has seen them
together. **The position this harness takes: the second PR waits for the
first to merge.** After the user merges the first, merge the updated `main`
into the second branch in its worktree - a merge, not a rebase, because the
branch is already published and a rebase would need a force-push. Dispatch
`bash scripts/gates.sh` there, as above, commit its record with the story still at
REVIEW, push, and only then report the second PR ready. That merged tree is the
tree `main` will have after the second merge, so this one gate run is the joint
verification, and it costs one run per extra PR. Nothing forces it until you
merge: the stamp is checked at the PR head, so a second PR left behind `main`
stays green. Once `main` brings the first PR's code in, the old stamp no
longer matches the tree and `check-boundaries.sh` refuses it, so the re-run is
not optional. If the merge
conflicts, or the gates fail, the pair was jointly wrong even though its
declarations were clear. Treat that as a gate failure in the second story, and
say that is what it was. The user merges both PRs. You never merge.
R154
)"

# --- a compliant fixture, by construction (HARNESS-135) -----------------------
# Never copied from the real tree, which in RED is not compliant. The wording
# is nobody's contract; GREEN writes the real files (C-1..C-4). Every needle
# appears exactly once in the piece that must carry it, so replacing it in that
# piece removes it - except GG_CHECK, which step 4 (the record check) and the
# paragraph after the run both carry, as the real region will.

# The GREEN -> GATES region in four pieces, so a case can swap one.
GG_HEAD="$(cat <<'EOF'
**GREEN → GATES.** GREEN closed with the full gate run; GATES runs it again
only when that record no longer describes the tree. In this order:

1. Set the phase.
2. Run every entry in `## Deferred verifications` that GATES owns, through
   `scripts/mutate.sh`; by default one
   **value** mutation at most.
3. `bash scripts/mutate.sh --check`.
4. `bash scripts/attest.sh check -- bash scripts/gates.sh`. `fresh` with
   `exit: 0` and a passing `## Gate results` on that tree: it stands.
EOF
)"
GG_S5="$(cat <<'EOF'
5. Otherwise, when the answer is not `fresh` with `exit: 0`, run
   `bash scripts/attest.sh -- bash scripts/gates.sh` yourself with the Bash
   tool's `run_in_background`. The session is told when it exits.
EOF
)"
GG_CHECKP="$(cat <<'EOF'
Then check your own run with `bash scripts/attest.sh check -- bash scripts/gates.sh`:
require `fresh`, and read `exit:` and the verdict line in the log.
EOF
)"
GG_FAILP="$(cat <<'EOF'
A required gate that failed goes to a `feature-developer` on the GATES row,
with the log path and the failing gate; it fixes it and runs the gates again.
EOF
)"
# gg <step-5> <check-paragraph> <failure-paragraph>   A region, pieces given.
gg() { printf '%s\n%s\n\n%s\n\n%s' "$GG_HEAD" "$1" "$2" "$3"; }
GG_GOOD="$(gg "$GG_S5" "$GG_CHECKP" "$GG_FAILP")"
# The paragraphs write_advance puts after the region and before the
# `**GATES → REVIEW.**` line. They begin `**`, and are inside the region.
GG_AFTER='**The stamp covers tracked and staged files only.** Stage new files.'

# HARNESS-085's compliant region (the dispatch) and the region before it (the
# orchestrator ran `bash scripts/gates.sh` bare). Old-tree fixtures only.
GG_085="$(cat <<'EOF'
**GREEN → GATES.** Set the phase, then run the deferred verifications
that GATES owns, through `scripts/mutate.sh`; by default one
**value** mutation at most.

Then dispatch a `feature-developer` on the GATES row of `models.conf` to run
`bash scripts/attest.sh -- bash scripts/gates.sh` from the worktree; it returns
the exit status, the last line, the duration and the log path. Check it with
`bash scripts/attest.sh check -- bash scripts/gates.sh` and require `fresh`.
EOF
)"
GG_TODAY="$(cat <<'EOF'
**GREEN → GATES.** Set the phase, then run the deferred verifications
that GATES owns, through `scripts/mutate.sh`; by default one
**value** mutation at most.

Then run `bash scripts/gates.sh`. It writes
its own summary into the story's `## Gate results`; never paste or edit one.
On failure, dispatch the **feature-developer** to fix it, unless the failure
means a test is wrong.
EOF
)"

# Step 1, in this story's words: it starts step 2's run first, then the
# HARNESS-101 dispatch, then the reviewer's clauses as AM-3 amended them (R-2):
# it writes nothing in the worktree, starts no run in it, and experiments in a
# copy outside it - both required spans wrapped across a line break, so every
# silent case using S1 also proves the wrap is read through. It names step 2
# by number, never by the self-test's span. S1_HEAD is everything before the
# brief, for the release-155 brief control. S1_OLD is HARNESS-101's step, for
# the old-tree fixtures.
S1_HEAD="$(cat <<'EOF'
1. Start step 2's run before the review is dispatched, when it answers `run`.
   Review the change with the `diff-review` skill: a fresh `lead-po` dispatch
   on the DIFF-REVIEW row.
EOF
)"
S1="$S1_HEAD
   A self-test may be running, so it writes nothing in
   the worktree, starts no \`gates.sh\` or \`selftest.sh\` run in it, and makes
   any experiment in a copy outside the
   worktree."
# Release 155's brief (GREEN commit 1d823f0, advance-story.md 315-319),
# VERBATIM up to the end of its sentence: it allows `one named suite` and has
# no copy clause. The AM-3 control, and what the real tree says while R-2 is
# in RED.
R155_S1_BRIEF='   returns its report. Its brief says a self-test may be running in this
   worktree, so the reviewer writes nothing in the worktree, not even a
   scratch file (an untracked file outside `docs/` and the ignored paths
   moves the work hash and voids that run'"'"'s record), and starts no
   `gates.sh` or `selftest.sh` run beyond one named suite.'
S1_OLD='1. Review the change with the `diff-review` skill: a fresh `lead-po` dispatch on the DIFF-REVIEW row.'

# Step 2, in this story's words. The fix rule (AC-6 as amended by AM-1 and
# AM-2) is one passage, so a case can take it out whole (S2_FIXRULE); each
# S2_FIX needle appears in it exactly once and on one line, so a case can
# replace it (`refused, not queued` has a comma, and is kept unwrapped).
S2_FIXRULE="If step 1's review routes a fix while it runs, the running self-test
   is not stopped: the fix is dispatched at once, and the running run's record
   is not read (\`bash scripts/attest.sh check\` answers \`void\` or \`stale\`
   for it). No gates or self-test run that checks the fix starts while the old
   one runs: each is refused, not queued, by this worktree's run lock. Start
   \`bash scripts/gates.sh\` when the session is told the old run exited, with
   no retry loop, and these steps start over with a new self-test."
# Release 155's stop rule (GREEN commit 1d823f0), VERBATIM: step 2's passage,
# step 1's closing sentence and the clause of complete-story's bullet. They
# are the AM-1 and AM-2 controls, and what the real tree says while R-1 is in
# RED.
R155_S2_STOP="$(cat <<'R155'
   If step 1's review routes a fix while this run is going, the run is
   testing a tree that is about to change: stop the run (the session's own
   tool for stopping a background command), ask `bash scripts/run-status.sh`
   until it answers `idle` for this tree, and only then follow the route;
   the gates run again and these steps start over. A run still `queued` is
   stopped the same way: it is being abandoned, not requeued, and GREEN →
   GATES forbids only stopping a queued run to requeue it.
R155
)"
R155_S1_STOP='   A fix the review
   routes while the self-test runs stops that run first; step 2 says how.'
R155_BULLET_STOP="  a fix the review routes stops it first, and the fix waits until
  \`bash scripts/run-status.sh\` shows no run of this tree."
S2_GOOD="$(cat <<EOF
2. \`bash scripts/selftest-needed.sh\`; on skip, paste its line into \`## Notes\`.
   On run, \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`: run
   \`bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`
   yourself with the Bash tool's \`run_in_background\`, detached, on Windows
   beside other test runs. When it exits, check it with
   \`bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`.
   $S2_FIXRULE Go on to step 3 only with \`Verdict: Ship.\` and a fresh
   record with \`exit: 0\`; a failure goes to a \`feature-developer\`.
EOF
)"
# HARNESS-085's compliant step (the dispatch), its HARNESS-094 spelling, and
# the step before HARNESS-085. Old-tree fixtures and HARNESS-095's cases.
S2_085="$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; on skip, paste its line into `## Notes`.
   On run, `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`: dispatch a
   `feature-developer` to run
   `bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`
   detached and alone on Windows beside other test runs; it returns its
   verdict, and you check it with
   `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`.
EOF
)"
S2_FULL="${S2_085//selftest.sh --changed/selftest.sh}"
S2_TODAY="$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; on skip, paste its line into `## Notes`.
   On run, `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`. Run it detached on
   Windows beside other test runs; one run passed alone. Paste its exit
   status and last line. A failure takes GATES' routes: the feature-developer.
EOF
)"
S3='3. `bash scripts/phase.sh set $1 REVIEW`'
S4='4. Commit, with a message that names the story.'
S5_GOOD='5. `bash scripts/check-boundaries.sh` — run it yourself; it takes seconds.'
S6='6. Push the branch and open a PR.'

# write_advance <dir> <gg-region> <steps>
write_advance() {
  {
    printf -- '---\ndescription: Move one story forward\n---\n\nStory: $1\n\n'
    printf '%s\n\n%s\n\n' "$2" "$GG_AFTER"
    printf '%s Only when every required gate passes.\n\nThen, **in this order**:\n\n' "$PARA_START"
    printf '%s\n\n' "$3"
    printf '**REVIEW → DONE.** Only once the PR is merged.\n'
  } > "$1/$ADVANCE"
}

# steps <s2> <s5> [<s4>] [<s1>]   The six steps, with steps 2 and 5 given, and
# step 4 and step 1 when they differ from the compliant ones.
steps() { printf '%s\n%s\n%s\n%s\n%s\n%s' "${4:-$S1}" "$1" "$S3" "${3:-$S4}" "$2" "$S6"; }

BULLET_GOOD="$(cat <<'EOF'
- **GATES → REVIEW opens with a `diff-review`** on a `lead-po` dispatch on the
  DIFF-REVIEW row; `bash scripts/selftest-needed.sh` decides whether
  `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` runs, and it is started
  before the review is dispatched, the review running beside it; a fix the
  review routes is dispatched at once, and the runs that check it
  start when the old self-test exits. You run the full gates and the self-test yourself, through
  `bash scripts/attest.sh --` with `run_in_background`, and check the self-test
  with `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`;
  a failing gate or suite goes to a `feature-developer` on the GATES row.
EOF
)"
# HARNESS-095: the bullet at HARNESS-094; and the bullet before HARNESS-085.
BULLET_094="$(cat <<'EOF'
- **GATES → REVIEW opens with a `diff-review`**, then the full gates and the
  self-test each run in a feature-developer dispatch that returns a verdict,
  checked with `bash scripts/attest.sh check`.
EOF
)"
BULLET_TODAY="$(cat <<'EOF'
- **GATES → REVIEW opens with a review**, on a fresh feature-developer
  dispatch, and goes on only on `Verdict: Ship.`; then the full
  `SELFTEST_JOBS=4 bash scripts/selftest.sh` runs, detached and alone.
EOF
)"

# write_complete <dir> <bullet>
write_complete() {
  {
    printf -- '---\ndescription: Drive one story\n---\n\n'
    printf -- '- **RED and GREEN each end with `bash scripts/gates.sh --fast`.**\n'
    printf '%s\n' "$2"
    printf -- '- **A return to RED ends with pasted red.**\n\nThe end.\n'
  } > "$1/$COMPLETE"
}

# The ## Orchestrating paragraphs that carry the needles.
RUNG_GOOD="$(cat <<'EOF'
Verification is a ladder, and every rung is something you run or have run
under `scripts/attest.sh` and check:
EOF
)"
RUNG_TODAY="$(cat <<'EOF'
Verification is a ladder, and every rung is something you run, not something
you are told:
EOF
)"
CHECK_GOOD='- `bash scripts/attest.sh check -- <the same words>` says whether it ran here.'
# HARNESS-135: the long-run paragraph, yours to start; "are yours to start and
# not to sit on" is a near-miss for `are not yours to wait on`.
LONG_GOOD="$(cat <<'EOF'
The two long runs, the full `bash scripts/gates.sh` and
`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`, are yours to start and
not to sit on: each runs through `bash scripts/attest.sh --` with the Bash
tool's `run_in_background`, and you check it with
`bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`.
EOF
)"
# HARNESS-095: the paragraph at HARNESS-094 (lead-po.md:41).
LONG_094="$(cat <<'EOF'
The two long runs, the full `bash scripts/gates.sh` and
`SELFTEST_JOBS=4 bash scripts/selftest.sh`, are not yours to wait on. Each goes
to a `feature-developer` on the GATES row and comes back as a verdict you check
with `bash scripts/attest.sh check`.
EOF
)"
# The skill's worktree text, compliant: "Run", a near-miss for "Dispatch".
WT_GOOD='One lock per tree. Merge `main` in, then run `bash scripts/gates.sh` there, as above.'

# write_homes <dir> <rung> <check> <long> [<after-part>] [<worktree-body>]
# HARNESS-156: S-5's two homes. procedure.md with a GATES part holding <rung>,
# <check> and <long>, after a RED part and before the REVIEW part, with
# <after-part> after the REVIEW part;
# and the parallel-stories skill with <worktree-body> under its
# `## More than one worktree`. The fixture's advance-story is read first by
# procedure_view, so its own GATES → REVIEW paragraph is still the one S-1 to
# S-3 read.
write_homes() {
  {
    printf '**RED → GREEN.** Dispatch each specialist.\n\n'
    printf '%s Run the long runs.\n\n%s\n\n%s\n\n%s\n\n' "$PARA_START" "$2" "$3" "$4"
    printf '%s Wait for the merge.\n' "$S5_END"
    [ -n "${5:-}" ] && printf '\n%s\n' "$5"
  } > "$1/$S5_PROC"
  {
    printf -- '---\nname: parallel-stories\n---\n\n## More than one worktree\n\n%s\n' "${6:-$WT_GOOD}"
  } > "$1/$WT_SKILL"
}

RUN_GOOD="$(cat <<'EOF'
When the brief names one command and nothing to build, run it through
`bash scripts/attest.sh -- <command>` from the worktree named, alone: nothing
else in that tree while it runs. You change nothing - except a required gate
that fails under `bash scripts/gates.sh`, fixed under this file's GATES rules
and run again. Return the record's `exit:`, `last:`, `duration:` and `log:`
fields and the model you resolved to; never the whole output.
EOF
)"

# write_featdev <dir> <heading> <section-body> [<after>]
write_featdev() {
  {
    printf -- '---\nname: feature-developer\n---\n\n## Method\n\n1. Read the story.\n\n'
    printf '%s\n\n%s\n\n' "$2" "$3"
    printf '## Reuse before you write\n\nLook first.\n'
    [ -n "${4:-}" ] && printf '\n%s\n' "$4"
  } > "$1/$FEATDEV"
}

compliant_fixture() { # <dir>
  write_advance "$1" "$GG_GOOD" "$(steps "$S2_GOOD" "$S5_GOOD")"
  write_complete "$1" "$BULLET_GOOD"
  write_homes "$1" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_GOOD"
  write_featdev "$1" "$RUN_HEAD" "$RUN_GOOD"
}

# fresh_case <name>   d := a new compliant fixture's path. Sets d rather than
# echoing it, and makes both directories with one mkdir (a fork costs about a
# quarter of a second on Windows, HARNESS-068).
fresh_case() {
  d="$WORK/$1"
  [ -e "$d" ] && rm -rf "$d"
  mkdir -p "$d/.claude/commands" "$d/.claude/agents" "$d/.claude/harness" "$d/.claude/skills/parallel-stories"
  compliant_fixture "$d"
}

# gg_case <name> <region>   A compliant fixture with <region> as GREEN -> GATES.
gg_case() { fresh_case "$1"; write_advance "$d" "$2" "$(steps "$S2_GOOD" "$S5_GOOD")"; }
# st_case <name> <step-2> [<step-1>]   A compliant fixture with those steps.
st_case() { fresh_case "$1"; write_advance "$d" "$GG_GOOD" "$(steps "$2" "$S5_GOOD" "$S4" "${3:-$S1}")"; }

# ---------------------------------------------------------------------------
describe "the real tree (HARNESS-085 AC-1 to AC-5, as HARNESS-135 inverts AC-1, AC-2, AC-4)"

missing=""
for f in "$ADVANCE" "$COMPLETE" "$S5_PROC" "$WT_SKILL" "$FEATDEV"; do
  [ -f "$REPO_ROOT/$f" ] || missing="$missing $f"
done
assert_eq "the five files this suite reads exist in this repository (HARNESS-156: procedure.md and the parallel-stories skill where lead-po.md was)" "" "$missing"

assert_eq "dispatch_problems over the real tree prints nothing: GREEN → GATES runs \`bash scripts/attest.sh -- bash scripts/gates.sh\` itself with \`run_in_background\`, after the record check, checks its own run, and names a feature-developer only for a failure; GATES → REVIEW step 1 starts step 2's self-test before the review is dispatched and tells the reviewer it writes nothing in the worktree and makes any experiment \`in a copy outside the worktree\`, and no longer holds \`one named suite\`; step 2 runs and checks the \`--changed\` self-test itself, detached, says a fix routed while it runs leaves it running (it \`is not stopped\`, the fix is \`dispatched at once\`, its record is \`not read\`, every run that checks the fix is \`refused, not queued\` by \`this worktree's run lock\`, and \`bash scripts/gates.sh\` starts \`when the session is told the old run exited\` with \`no retry loop\`) and no longer holds \`stop the run\`, \`not a fix\` or \`waits in the machine queue\`, and requires both \`Verdict: Ship.\` and \`exit: 0\`; step 1 no longer holds \`stops that run first\`; complete-story's bullet and (HARNESS-156) the procedure's GATES part say the same, the bullet saying the fix is \`dispatched at once\` and the runs that check it \`start when the old self-test exits\`, and no longer holding \`stops it first\`; the parallel-stories skill no longer dispatches the joint gate run; and (HARNESS-085, kept) check-boundaries stays the orchestrator's and comes after the commit, and feature-developer.md has ## Run and report" \
  "" "$(dispatch_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "the fixture: compliant by construction"

fresh_case compliant
assert_eq "the compliant fixture is silent" "" "$(dispatch_problems "$d")"

fresh_case wrapped
write_advance "$d" "${GG_GOOD//check -- bash/check --
  bash}" "$(steps "${S2_GOOD//check -- SELFTEST/check --
   SELFTEST}" "$S5_GOOD")"
write_featdev "$d" "$RUN_HEAD" "${RUN_GOOD//change nothing/change
nothing}"
assert_eq "a needle reflowed across a line break still counts: the fixture stays silent" \
  "" "$(dispatch_problems "$d")"

fresh_case crlf
for f in "$ADVANCE" "$COMPLETE" "$S5_PROC" "$WT_SKILL" "$FEATDEV"; do
  c="$(cat "$d/$f")"; printf '%s\r\n' "${c//$'\n'/$'\r\n'}" > "$d/$f"
done
assert_eq "a CRLF checkout reads the same as an LF one: silent" "" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-135 supersedes this describe's HARNESS-085 needles (C-5): the region
# now RUNS the full gate run, in the background, and checks it (C-6 S-1).
describe "AC-1: the GREEN → GATES region (HARNESS-135 AC-1: the orchestrator runs the full gate run itself)"

gg_case gg-r154 "$R154_GG"
assert_eq "control: the region as it is at release 154 (the run is dispatched) gives exactly one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

gg_case gg-no-background "${GG_GOOD//run_in_background/foreground}"
assert_eq "control: a region that runs it itself with no \`run_in_background\` gives exactly one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

gg_case gg-run-dispatched "$(gg '5. Otherwise dispatch a `feature-developer` to run
   `bash scripts/attest.sh -- bash scripts/gates.sh` with the Bash tool'"'"'s
   `run_in_background`; if a gate failed it fixes it.' "$GG_CHECKP" "$GG_FAILP")"
assert_eq "control: a region whose block holding the run and \`run_in_background\` is a feature-developer dispatch (one that even says \`failed\`) gives exactly one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

gg_case gg-no-run "${GG_GOOD//"$GG_RUN"/bash scripts\/gates.sh\`}"
assert_eq "the bare \`bash scripts/gates.sh\`, not through attest.sh, is not the run: one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

gg_case gg-run-fast "${GG_GOOD//"$GG_RUN"/bash scripts\/attest.sh -- bash scripts\/gates.sh --fast\`}"
assert_eq "running \`bash scripts/attest.sh -- bash scripts/gates.sh --fast\` is not running the full gate run: one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

gg_case gg-background-elsewhere "$(gg "${GG_S5//"$BG"/terminal}" "$GG_CHECKP Use \`run_in_background\` for it." "$GG_FAILP")"
assert_eq "\`run_in_background\` in a DIFFERENT block from the run does not make it a background run: one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

gg_case gg-no-region "${GG_GOOD//'**GREEN → GATES.**'/'**GREEN -> GATES.**'}"
assert_eq "no \`**GREEN → GATES.**\` line at all (an ascii arrow) gives the one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

fresh_case gg-run-after-region
write_advance "$d" "$(gg '5. Otherwise run the full gates.' "$GG_CHECKP" "$GG_FAILP")" "$(steps "$S2_GOOD" "$S5_GOOD")"
printf '\n%s\n' "$GG_S5" >> "$d/$ADVANCE"
assert_eq "the run named only after the \`**GATES → REVIEW.**\` line is outside the region: one line" \
  "$L_S1_RUN" "$(dispatch_problems "$d")"

fresh_case gg-spans-bold-paragraphs
write_advance "$d" "$(printf '%s\n%s\n\n**A required gate reported `BLOCKED` is a third thing.** Read the log.\n\n%s\n\n%s' "$GG_HEAD" "$GG_S5" "$GG_CHECKP" "$GG_FAILP")" "$(steps "$S2_GOOD" "$S5_GOOD")"
assert_eq "a paragraph beginning \`**\` inside the region does not end it: the check after it still counts, silent" \
  "" "$(dispatch_problems "$d")"

gg_case gg-exit-status "$(gg "$GG_S5" "$GG_CHECKP It returns the exit status." "$GG_FAILP")"
assert_eq "the region still holding \`exit status\` (the run-only dispatch's report) gives exactly one line" \
  "$L_S1_DISPATCH" "$(dispatch_problems "$d")"

gg_case gg-last-line "$(gg "$GG_S5" "$GG_CHECKP Paste the last line." "$GG_FAILP")"
assert_eq "the region still holding \`last line\` gives exactly one line" \
  "$L_S1_DISPATCH" "$(dispatch_problems "$d")"

fresh_case gg-last-line-in-stamp
write_advance "$d" "$GG_GOOD" "$(steps "$S2_GOOD" "$S5_GOOD")"
c="$(cat "$d/$ADVANCE")"; printf '%s\n' "${c//"$GG_AFTER"/**The stamp covers tracked files.** Read its last
line.}" > "$d/$ADVANCE"
assert_eq "\`last line\` wrapped across a line break in a LATER paragraph of the region still counts: one line" \
  "$L_S1_DISPATCH" "$(dispatch_problems "$d")"

gg_case gg-fd-not-failure "$(gg "$GG_S5" "$GG_CHECKP" "${GG_FAILP//fail/break}")"
assert_eq "a block that names a feature-developer and not \`fail\` gives exactly one line" \
  "$L_S1_FD" "$(dispatch_problems "$d")"

gg_case gg-fd-in-step "${GG_GOOD//Set the phase./Set the phase; a \`feature-developer\` may help.}"
assert_eq "a numbered step naming a feature-developer for something else is its own block: one line" \
  "$L_S1_FD" "$(dispatch_problems "$d")"

gg_case gg-fd-list-item "$(gg "$GG_S5" "$GG_CHECKP" 'When a required gate failed:
- a `feature-developer` on the GATES row takes the log.')"
assert_eq "a list item ends the block before it, so a list item naming a feature-developer without \`fail\` gives one line" \
  "$L_S1_FD" "$(dispatch_problems "$d")"

gg_case gg-no-check-after "$(gg "$GG_S5" 'Then read the log.' "$GG_FAILP")"
assert_eq "the record check only in step 4, not in or after the run's block, gives exactly one line" \
  "$L_S1_CHECK" "$(dispatch_problems "$d")"

gg_case gg-check-in-run-block "$(gg "$GG_S5 Then check it with \`bash scripts/attest.sh check -- bash scripts/gates.sh\`." 'Then read the log.' "$GG_FAILP")"
assert_eq "the check in the run's own block counts (\"in that block or after it\"): silent" \
  "" "$(dispatch_problems "$d")"

gg_case gg-check-fast "$(gg "$GG_S5" "${GG_CHECKP//gates.sh\`/gates.sh --fast\`}" "$GG_FAILP")"
assert_eq "a check of \`bash scripts/gates.sh --fast\` after the run is not a check of the full run: one line" \
  "$L_S1_CHECK" "$(dispatch_problems "$d")"

fresh_case gg-check-outside
write_advance "$d" "$(gg "$GG_S5" 'Then read the log.' "$GG_FAILP")" "$(steps "$S2_GOOD" "$S5_GOOD")"
printf '\n%s\n' 'Also check `bash scripts/attest.sh check -- bash scripts/gates.sh`.' >> "$d/$ADVANCE"
assert_eq "the check after the run named only outside the region (after REVIEW → DONE) gives one line" \
  "$L_S1_CHECK" "$(dispatch_problems "$d")"

gg_case gg-run-before-check "$(printf '%s\n%s\n%s\n\n%s\n\n%s' "${GG_HEAD%%$'\n'4. *}" \
  "4. Run \`bash scripts/attest.sh -- bash scripts/gates.sh\` with \`run_in_background\`." \
  '5. Then `bash scripts/attest.sh check -- bash scripts/gates.sh`; `fresh` with `exit: 0` stands.' \
  'Read the verdict line.' "$GG_FAILP")"
assert_eq "(C-6 S-1, amended in RED) the run before the record check - steps 4 and 5 swapped - gives exactly one line" \
  "$L_S1_ORDER" "$(dispatch_problems "$d")"

gg_case gg-check-then-run-one-block "$(printf '%s\n%s\n\n%s' "${GG_HEAD%%$'\n'4. *}" \
  "4. \`bash scripts/attest.sh check -- bash scripts/gates.sh\`; unless it is \`fresh\` with \`exit: 0\`, run \`bash scripts/attest.sh -- bash scripts/gates.sh\` with \`run_in_background\`." \
  "$GG_FAILP")"
assert_eq "the check earlier in the run's own block is before the run: silent" \
  "" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-135 supersedes this describe's HARNESS-085 needles (C-5): step 2
# RUNS the `--changed` self-test itself (C-6 S-2) and carries AC-6's fix rule
# as AM-1 amended it (R-1): a fix routed mid-run leaves the run to finish.
describe "AC-2: the self-test step (HARNESS-135 AC-2, AC-6 as amended by AM-1 and AM-2: the orchestrator runs it, and a fix leaves it running)"

st_case st-r154 "$R154_S2"
assert_eq "control: step 2 as it is at release 154 (dispatched on the GATES row) gives exactly one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

st_case st-no-background "${S2_GOOD//"$BG"/foreground}"
assert_eq "control: a step that runs it itself with no \`run_in_background\` gives exactly one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

i=0
for w in "$RUN_CHANGED" detached "$CHECK_CHANGED"; do
  i=$((i + 1)); st_case "st-without-$i" "${S2_GOOD//"$w"/elsewhere}"
  assert_eq "the self-test step without \`$w\` gives exactly one line" \
    "$L_S2_RUN" "$(dispatch_problems "$d")"
done

st_case st-gates-row "${S2_GOOD//a failure goes to a/a failure goes to the GATES row, a}"
assert_eq "the step still naming \`GATES row\`, everything else in place, gives exactly one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

st_case st-check-without-jobs "${S2_GOOD//check -- SELFTEST_JOBS=4 bash/check -- bash}"
assert_eq "a check of \`bash scripts/selftest.sh\` without \`SELFTEST_JOBS=4\` is a different record (check is keyed by the exact words): one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

st_case st-check-targeted "${S2_GOOD//--changed\`./--changed dispatch\`.}"
assert_eq "a check of a targeted \`... selftest.sh --changed dispatch\` is not a check of the \`--changed\` run: one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

fresh_case st-words-in-next-step
s2="2. \`bash scripts/selftest-needed.sh\`; on run, $STEP_SELFTEST on Windows beside other test runs; skip into \`## Notes\`."
s3="3. \`bash scripts/phase.sh set \$1 REVIEW\` once you ran \`bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` with \`run_in_background\`, detached, checked \`bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`, left a run a fix found running (it is not stopped, the fix dispatched at once, its record not read, \`void\` or \`stale\`, each check refused, not queued, by this worktree's run lock, gates started when the session is told the old run exited, no retry loop), and have \`Verdict: Ship.\` and \`exit: 0\`."
write_advance "$d" "$GG_GOOD" "$(printf '%s\n%s\n%s\n%s\n%s\n%s' "$S1" "$s2" "$s3" "$S4" "$S5_GOOD" "$S6")"
assert_eq "the run words in a DIFFERENT step do not satisfy the self-test step: one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

st_case st-no-step "${S2_GOOD//"$STEP_SELFTEST"/the self-test}"
assert_eq "no step holding the \`--changed\` span (and none the full run) gives the one self-test line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

# AM-1, AM-2 (R-1): the release-155 stop rule is inverted. A fix routed
# mid-run leaves the self-test running; the step must say so, say every run
# that checks the fix is refused by the worktree run lock until it exits, and
# must not hold `stop the run`, `not a fix` or `waits in the machine queue`.
st_case st-no-fix-rule "${S2_GOOD//"$S2_FIXRULE"/}"
assert_eq "control (AC-6 as amended by AM-1): a step that satisfies AC-2 and says nothing of a fix routed while the self-test runs gives exactly one line" \
  "$L_S2_FIX" "$(dispatch_problems "$d")"

st_case st-r155-stop "${S2_GOOD//"$S2_FIXRULE"/$R155_S2_STOP}"
assert_eq "control (AC-6 as amended by AM-1): a step that satisfies AC-2 and still holds release 155's stop rule (\`stop the run\`) gives exactly one line, the stop line" \
  "$L_S2_STOPS" "$(dispatch_problems "$d")"

st_case st-stop-beside-fix "$S2_GOOD
   Or stop the run first."
assert_eq "\`stop the run\` beside the whole fix rule is still refused: one line" \
  "$L_S2_STOPS" "$(dispatch_problems "$d")"

st_case st-stop-wrapped "$S2_GOOD
   Or stop the
   run first."
assert_eq "\`stop the run\` wrapped across a line break is the same span: one line" \
  "$L_S2_STOPS" "$(dispatch_problems "$d")"

st_case st-stop-running "$S2_GOOD
   Never stop the running self-test."
assert_eq "\`stop the run\` is matched as written, so \"stop the running self-test\" holds it too (AC-6: step 2 no longer holds the span): one line" \
  "$L_S2_STOPS" "$(dispatch_problems "$d")"

# AM-2 (R-1): release 155's "not a fix" and AM-1's "waits in the machine
# queue" are refused, each with its own line.
st_case st-r155-not-a-fix "$S2_GOOD
   Until it exits, nothing that runs tests or writes runs in this worktree:
   not \`gates.sh\`, not a second self-test, not a fix."
assert_eq "control (AC-6 as amended by AM-2): a step that satisfies AC-2 and still holds release 155's \`not a fix\` gives exactly one line" \
  "$L_S2_NOTFIX" "$(dispatch_problems "$d")"

st_case st-not-a-fix-wrapped "$S2_GOOD
   Nothing writes, not a
   fix."
assert_eq "\`not a fix\` wrapped across a line break is the same span: one line" \
  "$L_S2_NOTFIX" "$(dispatch_problems "$d")"

st_case st-am1-queue "$S2_GOOD
   The new self-test waits in the machine queue behind the old one."
assert_eq "control (AC-6 as amended by AM-2): a step that satisfies AC-2 and says the new self-test \`waits in the machine queue\` (AM-1's wording) gives exactly one line" \
  "$L_S2_QUEUE" "$(dispatch_problems "$d")"

st_case st-queue-wrapped "$S2_GOOD
   The new self-test waits in the
   machine queue."
assert_eq "\`waits in the machine queue\` wrapped across a line break is the same span: one line" \
  "$L_S2_QUEUE" "$(dispatch_problems "$d")"

st_case st-stop-and-queue "${S2_GOOD//"$S2_FIXRULE"/$R155_S2_STOP
   Not a fix; not a fix either. The next one waits in the machine queue.}"
assert_eq "a step holding all three refused spans gives only the first, the stop line" \
  "$L_S2_STOPS" "$(dispatch_problems "$d")"

st_case st-queue-only-in-step3 "$S2_GOOD" "$S1"
s3x="3. \`bash scripts/phase.sh set \$1 REVIEW\`; a run in another tree waits in the machine queue, not a fix."
write_advance "$d" "$GG_GOOD" "$(printf '%s\n%s\n%s\n%s\n%s\n%s' "$S1" "$S2_GOOD" "$s3x" "$S4" "$S5_GOOD" "$S6")"
assert_eq "\`waits in the machine queue\` and \`not a fix\` in step 3, not the self-test step, are not refused: silent" \
  "" "$(dispatch_problems "$d")"

i=0
for w in "${S2_FIX[@]}"; do
  i=$((i + 1)); st_case "st-fix-without-$i" "${S2_GOOD//"$w"/elsewhere}"
  assert_eq "the fix rule without \`$w\` gives exactly one line" \
    "$L_S2_FIX" "$(dispatch_problems "$d")"
done

st_case st-fix-is-stopped "${S2_GOOD//is not stopped/is stopped}"
assert_eq "\"the running self-test is stopped\", the negation of \`is not stopped\`, does not satisfy it: one line" \
  "$L_S2_FIX" "$(dispatch_problems "$d")"

st_case st-fix-queued "${S2_GOOD//refused, not queued/queued, not refused}"
assert_eq "\"queued, not refused\", the inverse of \`refused, not queued\`, does not satisfy it: one line" \
  "$L_S2_FIX" "$(dispatch_problems "$d")"

st_case st-fix-retry "${S2_GOOD//no retry loop/a retry loop}"
assert_eq "\"a retry loop\" in place of \`no retry loop\` gives exactly one line" \
  "$L_S2_FIX" "$(dispatch_problems "$d")"

st_case st-fix-bare-void "${S2_GOOD//\`void\`/void}"
assert_eq "\`void\` without its backticks is not attest.sh's answer: one line" \
  "$L_S2_FIX" "$(dispatch_problems "$d")"

fresh_case st-fix-in-step1
write_advance "$d" "$GG_GOOD" "$(steps "${S2_GOOD//"$S2_FIXRULE"/}" "$S5_GOOD" "$S4" "$S1
   $S2_FIXRULE")"
assert_eq "the fix rule in step 1 rather than in the self-test step does not count: one line" \
  "$L_S2_FIX" "$(dispatch_problems "$d")"

st_case st-no-verdict "${S2_GOOD//Verdict: Ship./the review passed}"
assert_eq "a step that goes on without \`Verdict: Ship.\` gives exactly one line" \
  "$L_S2_BOTH" "$(dispatch_problems "$d")"

st_case st-no-exit0 "${S2_GOOD//\`exit: 0\`/a good exit}"
assert_eq "a step that goes on without \`exit: 0\` gives exactly one line" \
  "$L_S2_BOTH" "$(dispatch_problems "$d")"

st_case st-bare-exit0 "${S2_GOOD//\`exit: 0\`/exit: 0}"
assert_eq "\`exit: 0\` without its backticks is not the record's field: one line" \
  "$L_S2_BOTH" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-135 AC-5: step 1 starts the self-test before the review is dispatched"

st_case s1-r154 "$S2_GOOD" "$R154_S1"
assert_eq "control: step 1 as it is at release 154 gives exactly one line" \
  "$L_S3_START" "$(dispatch_problems "$d")"

st_case s1-no-step2 "$S2_GOOD" "${S1//step 2/the self-test}"
assert_eq "step 1 not naming \`step 2\` gives exactly one line" \
  "$L_S3_START" "$(dispatch_problems "$d")"

st_case s1-no-before "$S2_GOOD" "${S1//before the review is dispatched/after the review}"
assert_eq "step 1 not saying \`before the review is dispatched\` gives exactly one line" \
  "$L_S3_START" "$(dispatch_problems "$d")"

st_case s1-still "$S2_GOOD" "$S1
   It comes before the self-test because a fix changes the tree."
assert_eq "step 1 still saying \`It comes before the self-test because\` gives exactly one line" \
  "$L_S3_STILL" "$(dispatch_problems "$d")"

st_case s1-still-wrapped "$S2_GOOD" "$S1
   It comes before the
   self-test because a fix changes the tree."
assert_eq "that sentence wrapped across a line break is the same sentence: one line" \
  "$L_S3_STILL" "$(dispatch_problems "$d")"

st_case s1-no-writes-nothing "$S2_GOOD" "${S1//writes nothing in/edits nothing in}"
assert_eq "a brief without \`writes nothing in the worktree\` (here wrapped, then removed) gives exactly one line" \
  "$L_S3_BRIEF" "$(dispatch_problems "$d")"

# AM-3 (R-2): the brief no longer allows `one named suite`, and it says any
# experiment is made `in a copy outside the worktree`. S1 holds both required
# spans wrapped across a line break; the first case says so out loud.
st_case s1-brief-wrapped "$S2_GOOD"
assert_eq "the amended brief, \`writes nothing in the worktree\` and \`in a copy outside the worktree\` each wrapped across a line break, is silent" \
  "" "$(dispatch_problems "$d")"

st_case s1-no-copy-outside "$S2_GOOD" "${S1//in a copy outside the/in a scratch directory beside the}"
assert_eq "a brief without \`in a copy outside the worktree\` gives exactly one line" \
  "$L_S3_BRIEF" "$(dispatch_problems "$d")"

st_case s1-r155-brief "$S2_GOOD" "$S1_HEAD
$R155_S1_BRIEF"
assert_eq "control (AM-3): release 155's brief, which lets the reviewer run \`one named suite\` and has no copy clause, gives exactly one line, the refusal" \
  "$L_S3_SUITE" "$(dispatch_problems "$d")"

st_case s1-suite-wrapped "$S2_GOOD" "$S1
   It runs not even one named
   suite."
assert_eq "\`one named suite\` wrapped across a line break, beside the amended brief and even negated, is still refused: one line" \
  "$L_S3_SUITE" "$(dispatch_problems "$d")"

st_case s1-words-in-step2 "$S2_GOOD
   Start step 2's run before the review is dispatched." "$S1_OLD"
assert_eq "the words in step 2 rather than in step 1 do not count: one line" \
  "$L_S3_START" "$(dispatch_problems "$d")"

st_case s1-none "$S2_GOOD" "${S1/1. /0. }"
assert_eq "no step NUMBERED 1 (the review renumbered 0) gives exactly one line" \
  "$L_S3_START" "$(dispatch_problems "$d")"

# AM-1 (R-1): release 155's step 1 closed on "A fix the review routes while
# the self-test runs stops that run first"; the amended step 1 does not.
st_case s1-r155-stop "$S2_GOOD" "$S1
$R155_S1_STOP"
assert_eq "control (AM-1): step 1 still holding release 155's \`stops that run first\` gives exactly one line" \
  "$L_S3_STOPS" "$(dispatch_problems "$d")"

st_case s1-stop-wrapped "$S2_GOOD" "$S1
   A fix stops that
   run first."
assert_eq "\`stops that run first\` wrapped across a line break is the same span: one line" \
  "$L_S3_STOPS" "$(dispatch_problems "$d")"

st_case s1-stop-in-step2 "$S2_GOOD
   A fix stops that run first." "$S1"
assert_eq "\`stops that run first\` in step 2, not step 1, is not step 1's to report (and step 2 has no \`stop the run\`): silent" \
  "" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-3: check-boundaries stays the orchestrator's own run, after the commit"

fresh_case bound-dispatched
write_advance "$d" "$GG_GOOD" "$(steps "$S2_GOOD" '5. `bash scripts/check-boundaries.sh` — dispatch a `feature-developer` to run it and check its verdict.')"
assert_eq "control: a step that dispatches check-boundaries to a feature-developer gives exactly one line" \
  "$L_BOUND" "$(dispatch_problems "$d")"

fresh_case bound-dispatched-continuation
write_advance "$d" "$GG_GOOD" "$(steps "$S2_GOOD" '5. `bash scripts/check-boundaries.sh`, run through a
   feature-developer dispatch.')"
assert_eq "the dispatch on the step's continuation line is in the step: one line" \
  "$L_BOUND" "$(dispatch_problems "$d")"

fresh_case bound-neighbour
write_advance "$d" "$GG_GOOD" "$(printf '%s\n%s\n%s\n%s\n%s\n%s' "$S1" "$S2_GOOD" "$S3" "$S4" "$S5_GOOD" '6. Push; a feature-developer may help with the PR body.')"
assert_eq "feature-developer in the NEXT step is not in the check-boundaries step: silent" \
  "" "$(dispatch_problems "$d")"

fresh_case bound-before-commit
write_advance "$d" "$GG_GOOD" "$(printf '%s\n%s\n%s\n%s\n%s\n%s' "$S1" "$S2_GOOD" "$S3" "4. ${S5_GOOD#5. }" "5. ${S4#4. }" "$S6")"
assert_eq "check-boundaries moved before the commit step gives exactly one line" \
  "$L_COMMIT" "$(dispatch_problems "$d")"

fresh_case bound-no-commit
write_advance "$d" "$GG_GOOD" "$(steps "$S2_GOOD" "$S5_GOOD" '4. Record the change.')"
assert_eq "no step beginning \`Commit\` gives the one commit-order line" \
  "$L_COMMIT" "$(dispatch_problems "$d")"

fresh_case bound-missing
write_advance "$d" "$GG_GOOD" "$(steps "$S2_GOOD" '5. Run the boundary check.')"
assert_eq "no check-boundaries step is procedure.test.sh's to report: this suite is silent" \
  "" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-135 supersedes this describe's HARNESS-085 and HARNESS-095 needles
# (C-5): the bullet and the paragraph say you run the long runs yourself
# (C-6 S-4, S-5). L_RUNG and L_CHECK are kept as they were.
describe "AC-4: complete-story's bullet and lead-po (HARNESS-135 AC-4, AC-5: you run the long runs yourself)"

fresh_case bullet-r154
write_complete "$d" "$R154_BULLET"
assert_eq "control: complete-story's bullet as it is at release 154 gives exactly one line" \
  "$L_S4_RUN" "$(dispatch_problems "$d")"

i=0
for w in "$BG" 'bash scripts/attest.sh --' "$CHECK_CHANGED"; do
  i=$((i + 1)); fresh_case "bullet-without-$i"
  write_complete "$d" "${BULLET_GOOD//"$w"/elsewhere}"
  assert_eq "the bullet without \`$w\` gives exactly one line" \
    "$L_S4_RUN" "$(dispatch_problems "$d")"
done

fresh_case bullet-verdict
write_complete "$d" "${BULLET_GOOD//a failing gate/the dispatch returns a verdict; a failing gate}"
assert_eq "the bullet still holding \`returns a verdict\` gives exactly one line" \
  "$L_S4_RUN" "$(dispatch_problems "$d")"

fresh_case bullet-next
write_complete "$d" "${BULLET_GOOD//"$BG"/the background}
- You run them with \`run_in_background\`."
assert_eq "\`run_in_background\` only in the NEXT bullet is not in this one: one line" \
  "$L_S4_RUN" "$(dispatch_problems "$d")"

fresh_case bullet-none
write_complete "$d" '- **REVIEW → DONE** merges; you ran them with `run_in_background`.'
assert_eq "no \`- **GATES → REVIEW\` bullet gives the one line" \
  "$L_S4_RUN" "$(dispatch_problems "$d")"

fresh_case bullet-no-before
write_complete "$d" "${BULLET_GOOD//before the review is dispatched/after the review}"
assert_eq "the bullet not saying the self-test is started \`before the review is dispatched\` gives exactly one line" \
  "$L_S4_START" "$(dispatch_problems "$d")"

fresh_case bullet-so-it-comes
write_complete "$d" "${BULLET_GOOD//running beside it;/running beside it; a fix changes the tree, so it comes before the self-test;}"
assert_eq "the bullet still holding \`so it comes before the self-test\` gives exactly one line" \
  "$L_S4_START" "$(dispatch_problems "$d")"

# AM-1, AM-2 (R-1): the bullet says the fix is `dispatched at once` and the
# runs that check it `start when the old self-test exits`, and no longer
# holds release 155's `stops it first`.
fresh_case bullet-r155-stop
fix_clause="a fix the
  review routes is dispatched at once, and the runs that check it
  start when the old self-test exits."
write_complete "$d" "${BULLET_GOOD//"$fix_clause"/
$R155_BULLET_STOP}"
assert_eq "control (AM-1): the bullet with release 155's clause (\`stops it first\`, the fix waits for run-status) in place of the amended one gives exactly one line" \
  "$L_S4_FIX" "$(dispatch_problems "$d")"

fresh_case bullet-stop-beside
write_complete "$d" "$BULLET_GOOD
  A fix stops it first."
assert_eq "\`stops it first\` beside the amended clause is still refused: one line" \
  "$L_S4_FIX" "$(dispatch_problems "$d")"

fresh_case bullet-stop-wrapped
write_complete "$d" "$BULLET_GOOD
  A fix stops it
  first."
assert_eq "\`stops it first\` wrapped across a line break is the same span: one line" \
  "$L_S4_FIX" "$(dispatch_problems "$d")"

i=0
for w in "${S4_FIX[@]}"; do
  i=$((i + 1)); fresh_case "bullet-fix-without-$i"
  write_complete "$d" "${BULLET_GOOD//"$w"/elsewhere}"
  assert_eq "the bullet without \`$w\` gives exactly one line" \
    "$L_S4_FIX" "$(dispatch_problems "$d")"
done

fresh_case bullet-am1-wording
write_complete "$d" "${BULLET_GOOD//"$fix_clause"/a fix the
  review routes does not wait for the running self-test.}"
assert_eq "the bullet in AM-1's wording (\"does not wait for the running self-test\") gives exactly one line" \
  "$L_S4_FIX" "$(dispatch_problems "$d")"

fresh_case lead-r154
write_homes "$d" "$R154_RUNG" "$CHECK_GOOD" "$R154_LONG" '' "$R154_TWOPRS"
assert_eq "control: lead-po as it is at release 154 (long-run paragraph, ladder, Two PRs) gives exactly one line" \
  "$L_S5_RUN" "$(dispatch_problems "$d")"

i=0
for w in "$STEP_SELFTEST" "$BG" "$CHECK_CHANGED"; do
  i=$((i + 1)); fresh_case "lead-without-$i"
  write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "${LONG_GOOD//"$w"/elsewhere}"
  assert_eq "the long-run paragraph without \`$w\` gives exactly one line" \
    "$L_S5_RUN" "$(dispatch_problems "$d")"
done

fresh_case lead-split-paragraphs
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" 'The long run is `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`.

You start it with `run_in_background` and check `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`.'
assert_eq "the needles in DIFFERENT paragraphs of the GATES part give exactly one line" \
  "$L_S5_RUN" "$(dispatch_problems "$d")"

fresh_case lead-other-section
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" 'Run the long runs as the steps say.' \
  "## Later

$LONG_GOOD"
assert_eq "the long-run paragraph only after the GATES part (HARNESS-156: was a LATER section) gives exactly one line" \
  "$L_S5_RUN" "$(dispatch_problems "$d")"

fresh_case lead-wait
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_GOOD

The two long runs are not yours to wait on."
assert_eq "another paragraph of the GATES part (HARNESS-156: was the orchestrating section) still saying \`are not yours to wait on\` gives exactly one line" \
  "$L_S5_WAIT" "$(dispatch_problems "$d")"

fresh_case lead-wait-wrapped
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "${LONG_GOOD//are yours to start and/are not yours to
wait on, and}"
assert_eq "\`are not yours to wait on\` wrapped across a line break in the long-run paragraph itself still counts: one line" \
  "$L_S5_WAIT" "$(dispatch_problems "$d")"

fresh_case lead-wait-other-section
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_GOOD" '## History

They were once not yours: they are not yours to wait on, said HARNESS-085.'
assert_eq "\`are not yours to wait on\` only after the GATES part is not in it (HARNESS-156: was another section): silent" \
  "" "$(dispatch_problems "$d")"

fresh_case lead-joint
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_GOOD" '' 'Merge `main` in. Dispatch
`bash scripts/gates.sh` there, as above, and commit its record.'
assert_eq "the parallel-stories skill (HARNESS-156: was the worktree section) still saying \`Dispatch \`bash scripts/gates.sh\` there\` (wrapped) gives exactly one line" \
  "$L_S5_JOINT" "$(dispatch_problems "$d")"

fresh_case lead-joint-elsewhere
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_GOOD" '## History

Dispatch `bash scripts/gates.sh` there, it once said.'
assert_eq "that sentence only in procedure.md, not in the parallel-stories skill (HARNESS-156: was a section after the worktree section), is not in the skill: silent" \
  "" "$(dispatch_problems "$d")"

fresh_case lead-today
write_homes "$d" "$RUNG_TODAY" "$CHECK_GOOD" 'Run the long runs yourself.'
assert_eq "lead-po before HARNESS-085 (the old rung sentence, no long-run paragraph) gives the long-run line, then the rung line" \
  "$L_S5_RUN
$L_RUNG" "$(dispatch_problems "$d")"

fresh_case lead-rung
write_homes "$d" "$RUNG_TODAY" "$CHECK_GOOD" "$LONG_GOOD"
assert_eq "the old rung sentence still present gives exactly one line" \
  "$L_RUNG" "$(dispatch_problems "$d")"

fresh_case lead-rung-wrapped
write_homes "$d" 'Verification is a ladder, and every rung is something you run,
not something you are told:' "$CHECK_GOOD" "$LONG_GOOD"
assert_eq "the old rung sentence reflowed after \`run,\` is the same sentence: one line" \
  "$L_RUNG" "$(dispatch_problems "$d")"

fresh_case lead-no-check
write_homes "$d" "$RUNG_GOOD" '- Read the record it left.' "${LONG_GOOD//"$CHECK_CHANGED"/the record\`}"
assert_eq "the GATES part (HARNESS-156: was the orchestrating section) without \`bash scripts/attest.sh check\` anywhere gives the check line; the long-run paragraph must carry the \`--changed\` check, so removing it there gives the long-run line first" \
  "$L_S5_RUN
$L_CHECK" "$(dispatch_problems "$d")"

fresh_case lead-no-check-elsewhere
write_homes "$d" "$RUNG_GOOD" '- Read the record it left.' "$LONG_GOOD"
assert_eq "the \`--changed\` check in the long-run paragraph is itself a \`bash scripts/attest.sh check\`: silent" \
  "" "$(dispatch_problems "$d")"

fresh_case lead-no-section
c="$(cat "$d/$S5_PROC")"; printf '%s\n' "${c//"$PARA_START"/**GATES.**}" > "$d/$S5_PROC"
assert_eq "no line beginning \`**GATES → REVIEW.**\` in procedure.md gives exactly the no-part line (HARNESS-156: the part is where the section was)" \
  "$L_S5_NOPART" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-156 (story C-5): S-5 re-pointed, probed against the REAL homes. Each
# case copies the five files dispatch_problems reads from REPO_ROOT and writes
# one paragraph into one of them, inside or just outside the text S-5 now
# reads. Fixtures above say the reader is right about what was imagined; these
# say it is right about the procedure and the skill as they are.
describe "HARNESS-156 C-5: S-5 over the real procedure's GATES part and the real parallel-stories skill"

# rt_case <name>   d := a new directory holding the real tree's five files.
rt_case() {
  local f
  d="$WORK/rt-$1"
  [ -e "$d" ] && rm -rf "$d"
  mkdir -p "$d/.claude/commands" "$d/.claude/agents" "$d/.claude/harness" "$d/.claude/skills/parallel-stories"
  for f in "$ADVANCE" "$COMPLETE" "$S5_PROC" "$WT_SKILL" "$FEATDEV"; do
    [ -f "$REPO_ROOT/$f" ] && cp "$REPO_ROOT/$f" "$d/$f"
  done
  return 0
}
# rt_before <marker> <paragraph>   Write <paragraph> into d's procedure.md as a
# paragraph of its own just before the first line beginning <marker>.
rt_before() {
  awk -v m="$1" -v p="$2" '!done && index($0, m) == 1 { print p; print ""; done = 1 } { print }' \
    "$REPO_ROOT/$S5_PROC" > "$d/$S5_PROC"
}
# rt_after <marker> <paragraph>   The same, just after the first line beginning
# <marker> (inside the part that line opens).
rt_after() {
  awk -v m="$1" -v p="$2" '{ print } !done && index($0, m) == 1 { print ""; print p; print ""; done = 1 }' \
    "$REPO_ROOT/$S5_PROC" > "$d/$S5_PROC"
}

rt_case wait-in
rt_before "$S5_END" 'The two long runs are not yours to wait on.'
assert_eq "the real GATES part with a last paragraph saying \`are not yours to wait on\` gives exactly the wait line" \
  "$L_S5_WAIT" "$(dispatch_problems "$d")"

rt_case wait-out
rt_after "$S5_END" 'The two long runs are not yours to wait on.'
assert_eq "that paragraph at the head of the real REVIEW part, past the GATES part's end, is not in it: silent" \
  "" "$(dispatch_problems "$d")"

rt_case rung-in
rt_before "$S5_END" 'Verification is a ladder, and every rung is something you run, not something you are told.'
assert_eq "the real GATES part with the old rung sentence as its last paragraph gives exactly the rung line" \
  "$L_RUNG" "$(dispatch_problems "$d")"

rt_case rung-out
rt_after "$S5_END" 'Verification is a ladder, and every rung is something you run, not something you are told.'
assert_eq "the old rung sentence at the head of the real REVIEW part is not in the GATES part: silent" \
  "" "$(dispatch_problems "$d")"

rt_case joint-skill
printf '\nMerge `main` in. Dispatch `bash scripts/gates.sh` there, as above.\n' >> "$d/$WT_SKILL"
assert_eq "the real parallel-stories skill with \`Dispatch \`bash scripts/gates.sh\` there\` appended gives exactly the joint line" \
  "$L_S5_JOINT" "$(dispatch_problems "$d")"

rt_case joint-proc
rt_after "$S5_END" 'Merge `main` in. Dispatch `bash scripts/gates.sh` there, as above.'
assert_eq "that sentence in the real procedure.md and not in the skill is not the skill's: silent" \
  "" "$(dispatch_problems "$d")"

rt_case no-skill
rm -f "$d/$WT_SKILL"
assert_eq "the real tree without the parallel-stories skill gives only \`file is missing\`" \
  "$WT_SKILL: file is missing" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-5: feature-developer.md has ## Run and report"

fresh_case fd-no-heading
write_featdev "$d" '## Running' "$RUN_GOOD"
assert_eq "control: no \`## Run and report\` heading gives exactly one line" \
  "$L_NOHEAD" "$(dispatch_problems "$d")"

fresh_case fd-no-change-nothing
write_featdev "$d" "$RUN_HEAD" "${RUN_GOOD//change nothing/may edit}"
assert_eq "control: the heading present and no \`change nothing\` gives exactly one line" \
  "$(l_runsay 'change nothing')" "$(dispatch_problems "$d")"

for w in "${RUN_NEEDLES[@]}"; do
  fresh_case "fd-without-$w"
  write_featdev "$d" "$RUN_HEAD" "${RUN_GOOD//"$w"/elsewhere}"
  assert_eq "## Run and report without \`$w\` gives exactly one line naming it" \
    "$(l_runsay "$w")" "$(dispatch_problems "$d")"
done

fresh_case fd-heading-suffixed
write_featdev "$d" '## Run and report (dispatch)' "$RUN_GOOD"
assert_eq "a heading that only BEGINS \`## Run and report\` is not it: one line" \
  "$L_NOHEAD" "$(dispatch_problems "$d")"

fresh_case fd-needle-after-section
write_featdev "$d" "$RUN_HEAD" "${RUN_GOOD//alone/by itself}" 'Run it alone.'
assert_eq "a needle only in the NEXT section is not in ## Run and report: one line" \
  "$(l_runsay alone)" "$(dispatch_problems "$d")"

fresh_case fd-all-gone
write_featdev "$d" "$RUN_HEAD" 'Run what you are told.'
assert_eq "an empty-of-needles section gives one line per needle, in C-5's order" \
  "$(for w in "${RUN_NEEDLES[@]}"; do l_runsay "$w"; printf '\n'; done)" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
describe "missing files, and the order of the lines"

for f in "$ADVANCE" "$COMPLETE" "$S5_PROC" "$WT_SKILL" "$FEATDEV"; do
  fresh_case "missing-${f##*/}"
  rm -f "$d/$f"
  assert_eq "a missing $f gives only \`file is missing\`" \
    "$f: file is missing" "$(dispatch_problems "$d")"
done

fresh_case today
write_advance "$d" "$GG_TODAY" "$(steps "$S2_TODAY" "$S5_GOOD" "$S4" "$S1_OLD")"
write_complete "$d" "$BULLET_TODAY"
write_homes "$d" "$RUNG_TODAY" "$CHECK_GOOD" 'Run the long runs yourself.'
write_featdev "$d" '## Running' 'Run what you are told.'
assert_eq "a tree WITHOUT HARNESS-085's edits prints seven lines (HARNESS-135's reasons): advance-story's S-1, S-2 and S-3, complete-story's, lead-po's two, feature-developer's" \
  "$L_S1_RUN
$L_S2_RUN
$L_S3_START
$L_S4_RUN
$L_S5_RUN
$L_RUNG
$L_NOHEAD" "$(dispatch_problems "$d")"

fresh_case r154
write_advance "$d" "$R154_GG" "$(steps "$R154_S2" "$S5_GOOD" "$S4" "$R154_S1")"
write_complete "$d" "$R154_BULLET"
write_homes "$d" "$R154_RUNG" "$CHECK_GOOD" "$R154_LONG" '' "$R154_TWOPRS"
assert_eq "HARNESS-135: the release-154 text of all five sites prints five lines, one per site, in order: S-1, S-2, S-3, S-4, S-5" \
  "$L_S1_RUN
$L_S2_RUN
$L_S3_START
$L_S4_RUN
$L_S5_RUN" "$(dispatch_problems "$d")"

# AM-1 (R-1): release 155's stop rule, verbatim, at its three sites in an
# otherwise compliant tree. This is what the real tree prints while R-1 is in
# RED, kept as a fixture so it still means something once GREEN rewrites it.
fresh_case r155
write_advance "$d" "$GG_GOOD" "$(steps "${S2_GOOD//"$S2_FIXRULE"/$R155_S2_STOP}" "$S5_GOOD" "$S4" "$S1
$R155_S1_STOP")"
write_complete "$d" "${BULLET_GOOD//"$fix_clause"/
$R155_BULLET_STOP}"
assert_eq "HARNESS-135 AM-1: the release-155 stop rule at step 2, step 1 and complete-story's bullet prints three lines, in order: S-2, S-3, S-4" \
  "$L_S2_STOPS
$L_S3_STOPS
$L_S4_FIX" "$(dispatch_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-095: the long run is `SELFTEST_JOBS=4 bash scripts/selftest.sh
# --changed`. HARNESS-135 keeps L_NOCHANGED and gives the other cases its own
# reasons (C-5); the HARNESS-094 fixtures stay.
describe "HARNESS-095 AC-4: the self-test step names the \`--changed\` run, and the full-run spelling does not"

st_case st-full-094 "$S2_FULL"
assert_eq "control: the HARNESS-085-compliant step with the full-run spelling throughout (\`--changed\` absent) gives exactly one line naming the file and the \`--changed\` command" \
  '.claude/commands/advance-story.md: the self-test step does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(dispatch_problems "$d")"

st_case st-bare-full "${S2_GOOD//"$STEP_SELFTEST"/$STEP_FULL}"
assert_eq "only the bare run regressed to the full-run spelling (the attest spans still \`--changed\`) is a step with no \`--changed\` run named: one \"does not name\" line" \
  "$L_NOCHANGED" "$(dispatch_problems "$d")"

st_case st-run-full "${S2_GOOD//"$RUN_CHANGED"/bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh\`}"
assert_eq "running \`bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh\` (the full run) is not running the \`--changed\` run: one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

st_case st-check-full "${S2_GOOD//"$CHECK_CHANGED"/bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh\`}"
assert_eq "checking \`bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh\` is checking a different record from the \`--changed\` run: one line" \
  "$L_S2_RUN" "$(dispatch_problems "$d")"

describe "HARNESS-095 AC-3: complete-story's bullet and lead-po's long-run paragraph name the \`--changed\` run and its check"

fresh_case bullet-094
write_complete "$d" "$BULLET_094"
assert_eq "control: the bullet as it reads at HARNESS-094 gives exactly one line" \
  "$L_S4_RUN" "$(dispatch_problems "$d")"

fresh_case bullet-check-full
write_complete "$d" "${BULLET_GOOD//"$CHECK_CHANGED"/bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh\`}"
assert_eq "a bullet checking the full run rather than the \`--changed\` run gives exactly one line" \
  "$L_S4_RUN" "$(dispatch_problems "$d")"

fresh_case lead-094
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_094"
assert_eq "control: the long-run paragraph as it reads at HARNESS-094 (the full run, dispatched, no \`--changed\`) gives exactly one line" \
  "$L_S5_RUN" "$(dispatch_problems "$d")"

fresh_case lead-regressed
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "${LONG_GOOD//selftest.sh --changed/selftest.sh}"
assert_eq "the compliant paragraph with every \`--changed\` deleted gives exactly one line" \
  "$L_S5_RUN" "$(dispatch_problems "$d")"

fresh_case lead-check-full
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "${LONG_GOOD//"$CHECK_CHANGED"/bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh\`}"
assert_eq "a long-run paragraph that names the \`--changed\` run but checks the full run gives exactly one line" \
  "$L_S5_RUN" "$(dispatch_problems "$d")"

describe "HARNESS-095 AC-4: the lines the tree at HARNESS-094 prints, in order"

fresh_case today-094
write_advance "$d" "$GG_085" "$(steps "$S2_FULL" "$S5_GOOD" "$S4" "$S1_OLD")"
write_complete "$d" "$BULLET_094"
write_homes "$d" "$RUNG_GOOD" "$CHECK_GOOD" "$LONG_094"
assert_eq "the HARNESS-094 text gives five lines (HARNESS-135's reasons): S-1, advance-story's \"does not name\", S-3, S-4, S-5" \
  "$L_S1_RUN
$L_NOCHANGED
$L_S3_START
$L_S4_RUN
$L_S5_RUN" "$(dispatch_problems "$d")"

# ===========================================================================
# HARNESS-101: who is dispatched on which row (AC-3, AC-4, AC-6) and the
# model split stated where the rules live (AC-7).
#
# The user's call of 2026-11-11: `/advance-story` and `/complete-story` run on
# `opus`, and `fable` is reached inside a story by DISPATCH - a `lead-po` on
# the PLANNED row for the PLANNED work, on the new DIFF-REVIEW row for the
# diff review that opens GATES -> REVIEW, and on the REVIEW row for feedback
# on the open PR. `lead-po` because it declares `fable`: a dispatch that loses
# its explicit model falls back to the agent's own, and a `feature-developer`
# would land a planned `fable` review on `opus` with nothing saying so (C-2).
#
# `row_problems <root>` is a SECOND guard beside dispatch_problems, not an
# extension of it: it reads three files dispatch_problems does not
# (diff-review's SKILL.md, rules.md, models.conf), and folding them in would
# put a `file is missing` line into every expected output above. Same
# pattern: silent over the real tree, silent over a fixture compliant by
# construction, exactly the pinned lines over a fixture with one thing
# regressed. The needles are C-3's table, read out, plus the RED amendments
# recorded in the story's Contract (the AC-6 region, two must-not needles in
# rules.md, the models.conf header).
#
# One collision is handled on purpose: `REVIEW row` is a substring of
# `DIFF-REVIEW row`, so in the REVIEW -> DONE region `REVIEW row` is matched
# only after every `DIFF-REVIEW row` has been taken out. Without that, a
# region naming only the diff review would satisfy AC-6 (case
# `rd-only-diff-review`).

SKILL=".claude/skills/diff-review/SKILL.md"
RULES=".claude/harness/rules.md"
MODELS=".claude/harness/models.conf"

PL_START='**PLANNED → RED.**'
RD_START='**REVIEW → DONE.**'
CB_PL_START='- **PLANNED → RED'
SK_WHO_HEAD='## Who runs it'
RU_HEAD='# The model each agent runs on'

PL_NEEDLES=('lead-po' 'PLANNED row')
# HARNESS-102 AC-9 (C-10): HARNESS-101 AC-3's read-before-commit sentence, a
# needle of each file's own - not a third member of PL_NEEDLES, which both
# files share. advance-story's region says `read what it returned`; the
# complete-story bullet that names the dispatch says `before you commit at
# PLANNED`. Without them that sentence could be deleted with every suite green.
PL_ADV_NEEDLES=('read what it returned')
CB_PL_READ='before you commit at PLANNED'
STEP1_NEEDLES=('lead-po' 'DIFF-REVIEW row' 'bash scripts/plan.sh models' 'Route' 'bash scripts/classify.sh')
STEP1_NOT=('GATES row')
# HARNESS-102 AC-10 (C-10): the PR-feedback dispatch reads its model as GATES
# -> REVIEW step 1 does, and says so in step 1's words. The same words in step
# 1 are outside this region and do not count.
RD_NEEDLES=('lead-po' 'REVIEW row' 'Route' 'records a departure for that row')
# AC-6: these stay the orchestrator's own, in the same region.
RD_KEEP=('bash scripts/phase.sh clear' 'bash scripts/plan.sh after' 'read the timings')
CB_GR_NEEDLES=('lead-po' 'DIFF-REVIEW row')
CB_GR_NOT=('fresh feature-developer')
SK_DESC_NEEDLES=('lead-po')
SK_DESC_NOT=('feature-developer')
SK_WHO_NEEDLES=('lead-po' 'DIFF-REVIEW row')
SK_WHO_NOT=('feature-developer' 'GATES row')
# HARNESS-102 AC-1 (C-7): the section's lists of `fable` rows gain ADJUDICATE.
RU_NEEDLES=('advance-story' 'complete-story' 'security-audit' 'DIFF-REVIEW' '2026-11-11' 'ADJUDICATE')
RU_NOT=('and the orchestrating commands' 'PLANNED and REVIEW on')
MC_NEEDLES=('DIFF-REVIEW')
MC_NOT=('The orchestrating commands and the planning agents')
LP_NEEDLES=('DIFF-REVIEW row')

# The lines, `<relative-path>: <reason>`.
L_PL_NONE="$ADVANCE: has no PLANNED → RED region"
L_STEP1_NONE="$ADVANCE: GATES → REVIEW has no step 1"
L_RD_NONE="$ADVANCE: has no REVIEW → DONE region"
L_CB_PL="$COMPLETE: no PLANNED → RED bullet says both \`lead-po\` and \`PLANNED row\`"
L_CB_GR_NONE="$COMPLETE: has no GATES → REVIEW bullet"
L_SK_DESC_NONE="$SKILL: has no description in its frontmatter"
L_SK_WHO_NONE="$SKILL: has no ## Who runs it section"
L_RU_NONE="$RULES: has no # The model each agent runs on section"
# HARNESS-155 (story C-4, AC-5, PO-5): the paragraphs that say how the roles
# split (ru.models) left rules.md for two homes, lead-po.md and the
# procedure's `rules` part. RU_NEEDLES and RU_NOT are judged over the MODEL
# SPLIT in each home: from the line beginning SPLIT_START to the end of the
# paragraph beginning SPLIT_END, flattened. A needle elsewhere in the home
# does not count. rules.md keeps the section heading and L_RU_NONE.
PROC=".claude/harness/procedure.md"
SPLIT_HOMES=("$LEADPO" "$PROC")
SPLIT_START='The roles split by kind of work,'
SPLIT_END='**The per-phase plan is'
SPLIT_LAB='the model split'
l_split_none() { printf '%s: has no model split' "$1"; }
r_say() { printf '%s: %s does not say `%s`' "$1" "$2" "$3"; }
r_still() { printf '%s: %s still says `%s`' "$1" "$2" "$3"; }

# must_say <path> <label> <text> <needle>...   One r_say line per needle the
# flattened <text> lacks. `REVIEW row` is judged with `DIFF-REVIEW row` taken
# out first (see the header of this block).
must_say() {
  local p="$1" lab="$2" w G2
  flat "$3"; shift 3
  G2="${F//DIFF-REVIEW row/}"
  for w in "$@"; do
    if [ "$w" = 'REVIEW row' ]; then
      case "$G2" in *"$w"*) continue ;; esac
    else
      case "$F" in *"$w"*) continue ;; esac
    fi
    r_say "$p" "$lab" "$w"; printf '\n'
  done
  return 0
}

# must_not <path> <label> <text> <needle>...   One r_still line per needle the
# flattened <text> carries. Flattened, so a phrase reflowed across a line break
# is still present.
must_not() {
  local p="$1" lab="$2" w
  flat "$3"; shift 3
  for w in "$@"; do
    case "$F" in *"$w"*) r_still "$p" "$lab" "$w"; printf '\n' ;; esac
  done
  return 0
}

# marker_line <line>   Succeeds when <line> is a phase marker: it begins `**`,
# has ` → ` in it and `.**` after that - `**RED → GREEN.**`, not
# `**Pin the \`## Contract\`.**`.
marker_line() { [[ $1 == '**'*' → '*'.**'* ]]; }

# pl_region   G := from the line beginning `**PLANNED → RED.**` to just before
# the next marker line, or EOF (C-3 row 1). HAS_G := 1 when it exists.
pl_region() {
  local l on=0
  G=""; HAS_G=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#PL_START}}" = "$PL_START" ] && { on=1; HAS_G=1; G="$l"; }
      continue
    fi
    marker_line "$l" && break
    G="$G"$'\n'"$l"
  done
  return 0
}

# para_region <start>   G := gg_region's rule with another start: from the
# line beginning <start> to just before the next paragraph that begins `**`.
para_region() {
  local l on=0 prev_blank=0
  G=""; HAS_G=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#1}}" = "$1" ] && { on=1; HAS_G=1; G="$l"; }
      continue
    fi
    [ "$prev_blank" = 1 ] && [ "${l:0:2}" = "**" ] && break
    G="$G"$'\n'"$l"
    if blank "$l"; then prev_blank=1; else prev_blank=0; fi
  done
  return 0
}

# split_region   G := the model split of the file in LN (HARNESS-155): from
# the line beginning SPLIT_START to the end of the paragraph beginning
# SPLIT_END (the blank line after it, or EOF). It also ends before the next
# line beginning `#`, so a home that lost its per-phase paragraph does not
# read on into the next section. HAS_G := 1 when the first line exists.
split_region() {
  local l on=0 last=0
  G=""; HAS_G=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#SPLIT_START}}" = "$SPLIT_START" ] && { on=1; HAS_G=1; G="$l"; }
      continue
    fi
    [ "${l:0:1}" = "#" ] && break
    [ "$last" = 1 ] && blank "$l" && break
    [ "${l:0:${#SPLIT_END}}" = "$SPLIT_END" ] && last=1
    G="$G"$'\n'"$l"
  done
  return 0
}

# pl_bullets   PB := complete-story's bullets beginning `- **PLANNED → RED`,
# each to just before the next line beginning `- ` or a blank line.
pl_bullets() {
  local l on=0 cur=""
  PB=()
  for l in "${LN[@]}"; do
    if [ "$on" = 1 ]; then
      if [ "${l:0:2}" = "- " ] || blank "$l"; then PB+=("$cur"); on=0; cur=""
      else cur="$cur"$'\n'"$l"; continue
      fi
    fi
    [ "${l:0:${#CB_PL_START}}" = "$CB_PL_START" ] && { on=1; cur="$l"; }
  done
  [ "$on" = 1 ] && PB+=("$cur")
  return 0
}

# fm_value <key>   V := the text after `<key>` on the frontmatter line that
# begins with it (frontmatter: line 1 `---` to the next `---`); HAS_V := 1.
fm_value() {
  local i n="${#LN[@]}"
  V=""; HAS_V=0
  [ "$n" -gt 0 ] && [ "${LN[0]}" = "---" ] || return 0
  for ((i = 1; i < n; i++)); do
    [ "${LN[$i]}" = "---" ] && return 0
    case "${LN[$i]}" in "$1"*) V="${LN[$i]#"$1"}"; HAS_V=1; return 0 ;; esac
  done
  return 0
}

# h1_section <heading>   SEC := the lines after the line EQUAL to <heading> up
# to the next line beginning `# `; HAS_SEC := 1 when it exists.
h1_section() {
  local l on=0
  SEC=""; HAS_SEC=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "$l" = "$1" ] && { on=1; HAS_SEC=1; }
      continue
    fi
    [ "${l:0:2}" = "# " ] && break
    SEC="$SEC"$'\n'"$l"
  done
  return 0
}

# comment_text   CT := every line beginning `#`, with the `#` removed,
# newline-joined: models.conf's header and nothing of its rows, so a row
# carrying `DIFF-REVIEW` cannot stand in for the header.
comment_text() {
  local l
  CT=""
  for l in "${LN[@]}"; do
    case "$l" in '#'*) l="${l#\#}"; CT="$CT"$'\n'"$l" ;; esac
  done
  return 0
}

# row_problems <root>   Silent when compliant. Always returns 0.
row_problems() {
  local root="$1" k k1 ok b
  if [ ! -f "$root/$ADVANCE" ]; then
    printf '%s: file is missing\n' "$ADVANCE"
  else
    load <(procedure_view "$root")
    pl_region
    if [ "$HAS_G" = 0 ]; then printf '%s\n' "$L_PL_NONE"
    else must_say "$ADVANCE" 'PLANNED → RED' "$G" "${PL_NEEDLES[@]}" "${PL_ADV_NEEDLES[@]}"
    fi
    gates_steps
    k1=-1
    for k in "${!SN[@]}"; do [ "${SN[$k]}" = 1 ] && { k1=$k; break; }; done
    if [ "$k1" = "-1" ]; then printf '%s\n' "$L_STEP1_NONE"
    else
      must_say "$ADVANCE" 'GATES → REVIEW step 1' "${ST[$k1]}" "${STEP1_NEEDLES[@]}"
      must_not "$ADVANCE" 'GATES → REVIEW step 1' "${ST[$k1]}" "${STEP1_NOT[@]}"
    fi
    para_region "$RD_START"
    if [ "$HAS_G" = 0 ]; then printf '%s\n' "$L_RD_NONE"
    else must_say "$ADVANCE" 'REVIEW → DONE' "$G" "${RD_NEEDLES[@]}" "${RD_KEEP[@]}"
    fi
  fi
  if [ ! -f "$root/$COMPLETE" ]; then
    printf '%s: file is missing\n' "$COMPLETE"
  else
    load "$root/$COMPLETE"
    pl_bullets
    ok=0
    for b in "${PB[@]}"; do all_in "$b" "${PL_NEEDLES[@]}" && ok=1; done
    [ "$ok" = 1 ] || printf '%s\n' "$L_CB_PL"
    # HARNESS-102 AC-9: a SECOND line, printed only when a dispatch bullet
    # exists, so a tree with no dispatch bullet still gives L_CB_PL alone.
    # The phrase has to be in a bullet that names the dispatch itself.
    if [ "$ok" = 1 ]; then
      ok=0
      for b in "${PB[@]}"; do all_in "$b" "${PL_NEEDLES[@]}" "$CB_PL_READ" && ok=1; done
      [ "$ok" = 1 ] || { r_say "$COMPLETE" 'its PLANNED → RED dispatch bullet' "$CB_PL_READ"; printf '\n'; }
    fi
    gates_bullet
    if [ "$HAS_BULLET" = 0 ]; then printf '%s\n' "$L_CB_GR_NONE"
    else
      must_say "$COMPLETE" 'its GATES → REVIEW bullet' "$R" "${CB_GR_NEEDLES[@]}"
      must_not "$COMPLETE" 'its GATES → REVIEW bullet' "$R" "${CB_GR_NOT[@]}"
    fi
  fi
  if [ ! -f "$root/$SKILL" ]; then
    printf '%s: file is missing\n' "$SKILL"
  else
    load "$root/$SKILL"
    fm_value 'description:'
    if [ "$HAS_V" = 0 ]; then printf '%s\n' "$L_SK_DESC_NONE"
    else
      must_say "$SKILL" 'its description' "$V" "${SK_DESC_NEEDLES[@]}"
      must_not "$SKILL" 'its description' "$V" "${SK_DESC_NOT[@]}"
    fi
    section "$SK_WHO_HEAD"
    if [ "$HAS_SEC" = 0 ]; then printf '%s\n' "$L_SK_WHO_NONE"
    else
      must_say "$SKILL" '## Who runs it' "$SEC" "${SK_WHO_NEEDLES[@]}"
      must_not "$SKILL" '## Who runs it' "$SEC" "${SK_WHO_NOT[@]}"
    fi
  fi
  if [ ! -f "$root/$RULES" ]; then
    printf '%s: file is missing\n' "$RULES"
  else
    load "$root/$RULES"
    h1_section "$RU_HEAD"
    [ "$HAS_SEC" = 1 ] || printf '%s\n' "$L_RU_NONE"
  fi
  # HARNESS-155: the split, in each of its homes. A missing lead-po.md is
  # reported once, below, as it always was.
  for k in "${SPLIT_HOMES[@]}"; do
    if [ ! -f "$root/$k" ]; then
      [ "$k" = "$LEADPO" ] || printf '%s: file is missing\n' "$k"
      continue
    fi
    load "$root/$k"
    split_region
    if [ "$HAS_G" = 0 ]; then l_split_none "$k"; printf '\n'
    else
      must_say "$k" "$SPLIT_LAB" "$G" "${RU_NEEDLES[@]}"
      must_not "$k" "$SPLIT_LAB" "$G" "${RU_NOT[@]}"
    fi
  done
  if [ ! -f "$root/$MODELS" ]; then
    printf '%s: file is missing\n' "$MODELS"
  else
    load "$root/$MODELS"
    comment_text
    must_say "$MODELS" 'its header comment' "$CT" "${MC_NEEDLES[@]}"
    must_not "$MODELS" 'its header comment' "$CT" "${MC_NOT[@]}"
  fi
  if [ ! -f "$root/$LEADPO" ]; then
    printf '%s: file is missing\n' "$LEADPO"
  else
    load "$root/$LEADPO"
    must_say "$LEADPO" 'the file' "$(printf '%s\n' "${LN[@]}")" "${LP_NEEDLES[@]}"
  fi
  return 0
}

# --- HARNESS-101: a compliant fixture, by construction -----------------------
# Never copied from the real tree, which in RED is not compliant. Every needle
# appears exactly once in the region that must carry it. Each region is
# followed by text that carries its needles (or its forbidden words), so a
# region that ran on past its end would be seen.

R_PL_GOOD="$(cat <<'EOF'
**PLANNED → RED.** Confirm the acceptance criteria are testable.

**Pin the `## Contract`.** Module paths and exported names.

The PLANNED work above is done by a `lead-po` dispatch on the PLANNED row of
`models.conf`, not inline. It returns its questions, which you put to the
user; once it is back, read what it returned before you commit the story at
PLANNED.
EOF
)"
# Today's region, in its own words: no dispatch at all.
R_PL_TODAY="$(cat <<'EOF'
**PLANNED → RED.** Confirm the acceptance criteria are testable.

**Pin the `## Contract`.** Module paths and exported names.

Set the phase. Then dispatch the
**test-developer** subagent with the story path.
EOF
)"
# Carries HARNESS-102's `read what it returned`, so a PLANNED → RED region that
# ran on past this marker would be seen.
R_RG='**RED → GREEN.** Check the handoff is filled in; read what it returned.'
R_STEP1_GOOD="$(cat <<'EOF'
1. Review the story's diff and its callers with the `diff-review` skill:
   dispatch a fresh `lead-po` on the DIFF-REVIEW row, its model read from
   `bash scripts/plan.sh models $1`. Each finding carries a Route; the
   orchestrator follows the label, checked first with `bash scripts/classify.sh`.
   A code fix is made by a feature-developer dispatch.
EOF
)"
# Today's step 1 (advance-story.md at 9a10054), word for word.
R_STEP1_TODAY="$(cat <<'EOF'
1. Review the story's diff and its callers with the `diff-review` skill.
   Dispatch a **fresh** `feature-developer`, not the one that wrote the code,
   on the GATES row of `models.conf`; it changes no file and returns its
   report. Paste that report into a `## Diff review` section of the story,
   directly above `## Gate results`, and record the model the dispatch
   resolved to. A Must fix in the code is made in GATES by a feature-developer
   dispatch; the tree has changed, so `bash scripts/gates.sh` runs again and
   these steps start over, with a review of the fix. A finding that needs a
   test added or changed is a return to RED, with a `## Regressions` entry. A
   finding that an acceptance criterion is wrong is an `## Amendments` question
   for the user. Go on only once the report's last line is `Verdict: Ship.`.
   It comes before the self-test because a fix changes the tree, and a fix
   found after the self-test wastes that run.
EOF
)"
# Step 2 carries the long-run words on the GATES row, so a step 1 that ran
# on into step 2 would see `GATES row`.
R_STEP2='2. The self-test, dispatched to a `feature-developer` on the GATES row.'
R_RD_GOOD="$(cat <<'EOF'
**REVIEW → DONE.** Only once the PR is merged. Set the phase to DONE, clear the
lock with `bash scripts/phase.sh clear`, and relay `bash scripts/plan.sh after <id>`.

Feedback on the open PR that asks for a change is read against the contract by
a `lead-po` dispatch on the REVIEW row, which labels each item with a Route; its
model is the one `bash scripts/plan.sh models $1` prints, unless the story's
`## Model guidance` records a departure for that row.

Before you call the PR green, read the timings out of its first CI log.
EOF
)"
R_RD_TODAY="$(cat <<'EOF'
**REVIEW → DONE.** Only once the PR is merged. Set the phase to DONE, clear the
lock with `bash scripts/phase.sh clear`, and relay `bash scripts/plan.sh after <id>`.

Before you call the PR green, read the timings out of its first CI log.
EOF
)"
R_AFTER='**Returning to RED from GREEN or GATES.** A lead-po on the REVIEW row labels a Route, unless Model guidance records a departure for that row.'

# write_r_advance <dir> <pl> <step1> <rd>
write_r_advance() {
  {
    printf -- '---\ndescription: Move one story forward\n---\n\nStory: $1\n\n'
    printf '%s\n\n%s\n\n' "$2" "$R_RG"
    printf '%s Only when every required gate passes.\n\nThen, **in this order**:\n\n' "$PARA_START"
    printf '%s\n%s\n3. `bash scripts/phase.sh set $1 REVIEW`\n\n' "$3" "$R_STEP2"
    printf '%s\n\n%s\n' "$4" "$R_AFTER"
  } > "$1/$ADVANCE"
}

R_CB_PL_GOOD="$(cat <<'EOF'
- **PLANNED → RED pins the `## Contract`** and lists the callers.
- **PLANNED → RED is a dispatch**: a `lead-po` on the PLANNED row does the
  PLANNED work and returns its questions to you; read what it wrote before you
  commit at PLANNED.
EOF
)"
R_CB_PL_TODAY="$(cat <<'EOF'
- **PLANNED → RED pins the `## Contract` and lists the callers of every changed
  signature.** RED cannot find those callers itself.
- **PLANNED → RED names the required gate that would fail if the artifact
  broke.**
EOF
)"
R_CB_GR_GOOD="$(cat <<'EOF'
- **GATES → REVIEW opens with a review of the diff and its callers**, by the
  `diff-review` skill on a fresh `lead-po` dispatch on the DIFF-REVIEW row; the
  full gates and the self-test each run in a feature-developer dispatch.
EOF
)"
R_CB_GR_TODAY="$(cat <<'EOF'
- **GATES → REVIEW opens with a review of the diff and its callers**, by the
  `diff-review` skill on a fresh feature-developer dispatch, and goes on only
  on `Verdict: Ship.`.
EOF
)"
# write_r_complete <dir> <gates-bullet> <planned-bullets>
write_r_complete() {
  {
    printf -- '---\ndescription: Drive one story\n---\n\n'
    printf -- '- **RED and GREEN each end with `bash scripts/gates.sh --fast`.**\n'
    printf '%s\n%s\n' "$2" "$3"
    printf -- '\nA `lead-po` on the PLANNED row, after the bullets, before you commit at PLANNED; a fresh feature-developer.\n'
  } > "$1/$COMPLETE"
}

R_SK_DESC_GOOD='description: Review a whole diff before the PR opens. Use at the first step of GATES → REVIEW, as a fresh lead-po dispatch.'
R_SK_DESC_TODAY='description: Review a whole diff before the PR opens. Use at the first step of GATES → REVIEW, as a fresh feature-developer dispatch.'
R_SK_WHO_GOOD='A **fresh** `lead-po` dispatch on the DIFF-REVIEW row of `.claude/harness/models.conf`.'
R_SK_WHO_TODAY="$(cat <<'EOF'
A **fresh** `feature-developer` dispatch, not the one that wrote the code, on
the GATES row of `.claude/harness/models.conf`.
EOF
)"
# write_r_skill <dir> <description-line> <who-body>
write_r_skill() {
  [ -d "$1/.claude/skills/diff-review" ] || mkdir -p "$1/.claude/skills/diff-review"
  {
    printf -- '---\nname: diff-review\n%s\n---\n\n# Diff review\n\n' "$2"
    printf '%s\n\n%s\n\n' "$SK_WHO_HEAD" "$3"
    printf '## 5. What happens to a finding\n\nA code fix goes to a feature-developer on the GATES row; a lead-po relabels it on the DIFF-REVIEW row.\n'
  } > "$1/$SKILL"
}

# HARNESS-155 (C-4): the two bodies are model splits now - a paragraph
# beginning SPLIT_START, then one beginning SPLIT_END - written into the
# fixture's lead-po.md and procedure.md, which rules.md no longer holds.
R_RU_GOOD="$(cat <<'EOF'
The roles split by kind of work, a decision rather than a default. Since
2026-11-11 `/advance-story`, `/complete-story` and `/security-audit` declare
`opus`.

**The per-phase plan is `.claude/harness/models.conf`.** `fable` is reached
inside a story by dispatch, on the PLANNED, DIFF-REVIEW, REVIEW and ADJUDICATE
rows.
EOF
)"
R_RU_TODAY="$(cat <<'EOF'
The roles split by kind of work, a decision. The planning roles and the
orchestrating commands declare `fable`.

**The per-phase plan is `.claude/harness/models.conf`.** Its rows: PLANNED and REVIEW on `fable`, every phase
that writes or tests code on `opus`.
EOF
)"
# Text before and after a split, carrying every needle and forbidden word, so
# a split read from too early or on too long is seen.
R_SPLIT_BEFORE='Not here: advance-story, complete-story, security-audit, DIFF-REVIEW, 2026-11-11, ADJUDICATE,
and the orchestrating commands, PLANNED and REVIEW on.'
R_SPLIT_AFTER='And again: advance-story, complete-story, security-audit, DIFF-REVIEW, ADJUDICATE,
2026-11-11, and the orchestrating commands, PLANNED and REVIEW on.'
# write_r_rules <dir> <split-body>   rules.md keeps the section heading between
# two others; the split goes into procedure.md and lead-po.md, each between
# text carrying its needles (lead-po.md's after a `##` heading, procedure.md's
# as the next paragraph). The fixture remembers the body in .r-split, so that
# write_r_leadpo, in either order, writes lead-po.md with it.
write_r_rules() {
  [ -d "$1/.claude/harness" ] || mkdir -p "$1/.claude/harness"
  printf '%s\n' "$2" > "$1/.r-split"
  {
    printf '# Path ownership\n\n%s\n\n' "$R_SPLIT_BEFORE"
    printf '%s\n\nThe split is in the procedure and in lead-po.md.\n\n' "$RU_HEAD"
    printf '# Phase permissions\n\n%s\n' "$R_SPLIT_AFTER"
  } > "$1/$RULES"
  printf 'Rules for you as orchestrator:\n\n%s\n\n%s\n\n%s\n\nFinish by reporting.\n' \
    "$R_SPLIT_BEFORE" "$2" "$R_SPLIT_AFTER" > "$1/$PROC"
  r_leadpo_file "$1"
}

R_MC_GOOD="$(cat <<'EOF'
# Which model each phase runs on.
# The second field is a phase of phases.conf or a named step inside one:
# DIFF-REVIEW is the step that opens GATES -> REVIEW.
EOF
)"
R_MC_TODAY="$(cat <<'EOF'
# Which model each phase runs on.
#   fable  the judgement phases. The orchestrating commands and the planning agents
#          declare `fable` for the same reason.
EOF
)"
# write_r_models <dir> <header>   The header, then rows - one of them the
# DIFF-REVIEW row, which must not stand in for the header.
write_r_models() {
  [ -d "$1/.claude/harness" ] || mkdir -p "$1/.claude/harness"
  {
    printf '%s\n\n' "$2"
    printf 'model  | GATES       | feature-developer | opus  | gates\n'
    printf 'model  | DIFF-REVIEW | lead-po           | fable | The orchestrating commands and the planning agents\n'
  } > "$1/$MODELS"
}

R_LP_GOOD='The diff review reaches you as a dispatch on the DIFF-REVIEW row; you report back.'
# write_r_leadpo <dir> <paragraph>   HARNESS-155: remembered in .r-lp, and
# lead-po.md written with the split write_r_rules left, if any.
write_r_leadpo() {
  printf '%s\n' "$2" > "$1/.r-lp"
  r_leadpo_file "$1"
}
# r_leadpo_file <dir>   lead-po.md from the remembered paragraph and split.
r_leadpo_file() {
  local p="" s=""
  [ -f "$1/.r-lp" ] && p="$(cat "$1/.r-lp")"
  [ -f "$1/.r-split" ] && s="$(cat "$1/.r-split")"
  {
    printf -- '---\nname: lead-po\nmodel: fable\n---\n\n## Orchestrating\n\n%s\n' "$p"
    [ -z "$s" ] || printf '\n## Models\n\n%s\n\n%s\n\n## After\n\n%s\n' "$R_SPLIT_BEFORE" "$s" "$R_SPLIT_AFTER"
  } > "$1/$LEADPO"
}

r_compliant() { # <dir>
  write_r_advance "$1" "$R_PL_GOOD" "$R_STEP1_GOOD" "$R_RD_GOOD"
  write_r_complete "$1" "$R_CB_GR_GOOD" "$R_CB_PL_GOOD"
  write_r_skill "$1" "$R_SK_DESC_GOOD" "$R_SK_WHO_GOOD"
  write_r_rules "$1" "$R_RU_GOOD"
  write_r_models "$1" "$R_MC_GOOD"
  write_r_leadpo "$1" "$R_LP_GOOD"
}
r_case() { # <name>   d := a new compliant HARNESS-101 fixture.
  d="$WORK/rows-$1"
  [ -e "$d" ] && rm -rf "${d:?}"
  mkdir -p "$d/.claude/commands" "$d/.claude/agents" "$d/.claude/harness" "$d/.claude/skills/diff-review"
  r_compliant "$d"
}

# ---------------------------------------------------------------------------
describe "HARNESS-101 the real tree: who is dispatched on which row (AC-3, AC-4, AC-6, AC-7)"

assert_eq "HARNESS-101: row_problems over the real tree prints nothing: advance-story's PLANNED → RED dispatches a lead-po on the PLANNED row; GATES → REVIEW step 1 dispatches a lead-po on the DIFF-REVIEW row, read from \`bash scripts/plan.sh models\`, with a Route checked by \`bash scripts/classify.sh\`, and not on the GATES row; REVIEW → DONE has PR feedback read by a lead-po on the REVIEW row with a Route; complete-story's bullets say the same; diff-review's description and ## Who runs it name the lead-po on the DIFF-REVIEW row and no feature-developer; the model split in lead-po.md and in procedure.md states the 2026-11-11 split (HARNESS-155: it left rules.md, which keeps the section heading); models.conf's header names DIFF-REVIEW; lead-po.md names the DIFF-REVIEW row; and (HARNESS-102) advance-story's PLANNED → RED says \`read what it returned\`, complete-story's dispatch bullet says \`before you commit at PLANNED\`, the PR-feedback paragraph \`records a departure for that row\`, and the model split in both homes names ADJUDICATE" \
  "" "$(row_problems "$REPO_ROOT")"

# HARNESS-102 AC-9, AC-10: one assertion per carried item over the real tree,
# each a whole-line count of its own line, so a failure names the item. The
# AC-9 two are green on arrival (the sentences exist) and are earned in RED by
# the two mutate.sh runs in the story's Contract C-10; AC-10's is red until
# GREEN adds the clause to the PR-feedback paragraph.
RT_ROWS="$(row_problems "$REPO_ROOT")"
assert_eq "HARNESS-102 AC-9: advance-story's PLANNED → RED region, over the real tree, says \`read what it returned\` (HARNESS-101 AC-3's read-before-commit sentence)" \
  0 "$(grep -cxF -- "$(r_say "$ADVANCE" 'PLANNED → RED' 'read what it returned')" <<< "$RT_ROWS")"
assert_eq "HARNESS-102 AC-9: complete-story's PLANNED → RED dispatch bullet, over the real tree, names \`lead-po\` and \`PLANNED row\` and says \`before you commit at PLANNED\`" \
  "0 0" "$(grep -cxF -- "$L_CB_PL" <<< "$RT_ROWS") $(grep -cxF -- "$(r_say "$COMPLETE" 'its PLANNED → RED dispatch bullet' "$CB_PL_READ")" <<< "$RT_ROWS")"
assert_eq "HARNESS-102 AC-10: advance-story's REVIEW → DONE region, over the real tree, says the PR-feedback dispatch's model comes from plan.sh unless \`## Model guidance\` \`records a departure for that row\`" \
  0 "$(grep -cxF -- "$(r_say "$ADVANCE" 'REVIEW → DONE' 'records a departure for that row')" <<< "$RT_ROWS")"
# HARNESS-155 (C-4): one per home of the split. A count of 0 of one exact
# line passes for ever if the line names the wrong path, so each also counts
# the home's `has no model split` line, and the needle is shown red on a
# fixture below (`h155 ADJUDICATE needle`).
for k in "${SPLIT_HOMES[@]}"; do
  assert_eq "HARNESS-102 AC-1: $k's model split, over the real tree, names ADJUDICATE among the fable rows (its does-not-say line | its has-no-split line)" \
    "0 0" "$(grep -cxF -- "$(r_say "$k" "$SPLIT_LAB" 'ADJUDICATE')" <<< "$RT_ROWS") $(grep -cxF -- "$(l_split_none "$k")" <<< "$RT_ROWS")"
done

# HARNESS-155 AC-5. The control is a copy of the real tree's seven files, so
# the needles are pinned where GREEN pastes the split, and not only where a
# fixture says it is: `2026-11-11` taken out of lead-po.md's split alone.
# lead-po.md says it under `## When you are dispatched inside a story` too,
# which must not count.
d="$WORK/h155-ac5"; rm -rf "$d"
for f in "$ADVANCE" "$COMPLETE" "$SKILL" "$RULES" "$MODELS" "$LEADPO" "$PROC"; do
  [ -f "$REPO_ROOT/$f" ] || continue
  mkdir -p "$d/$(dirname "$f")"; cp "$REPO_ROOT/$f" "$d/$f"
done
awk -v s="$SPLIT_START" -v e="$SPLIT_END" '
  !on && index($0, s) == 1 { on = 1 }
  on && index($0, e) == 1 { last = 1 }
  on { gsub(/2026-11-11/, "that date") }
  { print }
  on && last && $0 ~ /^[ \t\r]*$/ { on = 0; last = 0 }' "$REPO_ROOT/$LEADPO" > "$d/$LEADPO"
assert_eq "HARNESS-155 AC-5 control: the real tree with 2026-11-11 removed from the split's paragraphs in lead-po.md alone gives exactly one line" \
  "$(r_say "$LEADPO" "$SPLIT_LAB" '2026-11-11')" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 the fixture: compliant by construction"

r_case compliant
assert_eq "HARNESS-101: the compliant fixture is silent" "" "$(row_problems "$d")"

r_case crlf
for f in "$ADVANCE" "$COMPLETE" "$SKILL" "$RULES" "$MODELS" "$LEADPO" "$PROC"; do
  c="$(cat "$d/$f")"; printf '%s\r\n' "${c//$'\n'/$'\r\n'}" > "$d/$f"
done
assert_eq "HARNESS-101: a CRLF checkout reads the same as an LF one: silent" "" "$(row_problems "$d")"

r_case wrapped
write_r_advance "$d" "${R_PL_GOOD//PLANNED row/PLANNED
row}" "${R_STEP1_GOOD//DIFF-REVIEW row/DIFF-REVIEW
   row}" "${R_RD_GOOD//the REVIEW row/the REVIEW
row}"
assert_eq "HARNESS-101: needles reflowed across a line break still count: silent" "" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-3: advance-story's PLANNED → RED is a lead-po dispatch on the PLANNED row"

r_case pl-today
write_r_advance "$d" "$R_PL_TODAY" "$R_STEP1_GOOD" "$R_RD_GOOD"
assert_eq "HARNESS-101 AC-3 control: the region as it reads today (the orchestrator does the work, no dispatch) gives the two lines, and HARNESS-102 AC-9's third (no \`read what it returned\`)" \
  "$(r_say "$ADVANCE" 'PLANNED → RED' 'lead-po')
$(r_say "$ADVANCE" 'PLANNED → RED' 'PLANNED row')
$(r_say "$ADVANCE" 'PLANNED → RED' 'read what it returned')" "$(row_problems "$d")"

for w in "${PL_NEEDLES[@]}" "${PL_ADV_NEEDLES[@]}"; do
  r_case "pl-without-${w// /_}"
  write_r_advance "$d" "${R_PL_GOOD//"$w"/elsewhere}" "$R_STEP1_GOOD" "$R_RD_GOOD"
  assert_eq "HARNESS-101 AC-3, HARNESS-102 AC-9: the PLANNED → RED region without \`$w\` gives exactly the one line naming it" \
    "$(r_say "$ADVANCE" 'PLANNED → RED' "$w")" "$(row_problems "$d")"
done

# HARNESS-102 AC-9: the sentence split across a line break, as the real one
# is ("read what it" / "returned."), still counts.
r_case pl-read-wrapped
write_r_advance "$d" "${R_PL_GOOD//read what it returned/read what it
returned}" "$R_STEP1_GOOD" "$R_RD_GOOD"
assert_eq "HARNESS-102 AC-9: \`read what it returned\` reflowed across a line break, as the real sentence is, still counts: silent" \
  "" "$(row_problems "$d")"

r_case pl-after-marker
write_r_advance "$d" "$R_PL_TODAY" "$R_STEP1_GOOD" "$R_RD_GOOD"
c="$(cat "$d/$ADVANCE")"
printf '%s\n' "${c/"$R_RG"/"$R_RG"$'\n\n'A \`lead-po\` on the PLANNED row does it.}" > "$d/$ADVANCE"
assert_eq "HARNESS-101 AC-3, HARNESS-102 AC-9: the dispatch, and \`read what it returned\`, named only after the next marker (\`**RED → GREEN.**\`) are not in the region: the three lines" \
  "$(r_say "$ADVANCE" 'PLANNED → RED' 'lead-po')
$(r_say "$ADVANCE" 'PLANNED → RED' 'PLANNED row')
$(r_say "$ADVANCE" 'PLANNED → RED' 'read what it returned')" "$(row_problems "$d")"

r_case pl-none
write_r_advance "$d" "${R_PL_GOOD//'**PLANNED → RED.**'/'**PLANNED -> RED.**'}" "$R_STEP1_GOOD" "$R_RD_GOOD"
assert_eq "HARNESS-101 AC-3: no \`**PLANNED → RED.**\` line (an ascii arrow) gives the one line" \
  "$L_PL_NONE" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-4: GATES → REVIEW step 1 is a lead-po dispatch on the DIFF-REVIEW row"

r_case step1-today
write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_TODAY" "$R_RD_GOOD"
assert_eq "HARNESS-101 AC-4 control: step 1 as it reads today (a fresh feature-developer on the GATES row) gives five \"does not say\" lines and the GATES row line" \
  "$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'lead-po')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'DIFF-REVIEW row')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'bash scripts/plan.sh models')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'Route')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'bash scripts/classify.sh')
$(r_still "$ADVANCE" 'GATES → REVIEW step 1' 'GATES row')" "$(row_problems "$d")"

for w in "${STEP1_NEEDLES[@]}"; do
  r_case "step1-without-${w//[^a-zA-Z]/_}"
  write_r_advance "$d" "$R_PL_GOOD" "${R_STEP1_GOOD//"$w"/elsewhere}" "$R_RD_GOOD"
  assert_eq "HARNESS-101 AC-4: step 1 without \`$w\` gives exactly the one line naming it" \
    "$(r_say "$ADVANCE" 'GATES → REVIEW step 1' "$w")" "$(row_problems "$d")"
done

r_case step1-gates-row
write_r_advance "$d" "$R_PL_GOOD" "${R_STEP1_GOOD//dispatch\./dispatch on the GATES row.}" "$R_RD_GOOD"
assert_eq "HARNESS-101 AC-4: a compliant step 1 that also says \`GATES row\` gives exactly that line" \
  "$(r_still "$ADVANCE" 'GATES → REVIEW step 1' 'GATES row')" "$(row_problems "$d")"

r_case step1-in-step2
write_r_advance "$d" "$R_PL_GOOD" '1. Review the story'"'"'s diff with the `diff-review` skill.
2. Dispatch a `lead-po` on the DIFF-REVIEW row, read from `bash scripts/plan.sh models $1`; a Route, checked with `bash scripts/classify.sh`.' "$R_RD_GOOD"
assert_eq "HARNESS-101 AC-4: the words in step 2 do not satisfy step 1: five lines" \
  "$(for w in "${STEP1_NEEDLES[@]}"; do r_say "$ADVANCE" 'GATES → REVIEW step 1' "$w"; printf '\n'; done)" "$(row_problems "$d")"

r_case step1-none
write_r_advance "$d" "$R_PL_GOOD" "${R_STEP1_GOOD/#1. /- }" "$R_RD_GOOD"
assert_eq "HARNESS-101 AC-4: no step numbered 1 gives the one line" \
  "$L_STEP1_NONE" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-6: PR feedback at REVIEW is read by a lead-po on the REVIEW row"

r_case rd-today
write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_GOOD" "$R_RD_TODAY"
assert_eq "HARNESS-101 AC-6 control: REVIEW → DONE as it reads today (no feedback dispatch) gives the three lines, and HARNESS-102 AC-10's fourth" \
  "$(r_say "$ADVANCE" 'REVIEW → DONE' 'lead-po')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'REVIEW row')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'Route')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'records a departure for that row')" "$(row_problems "$d")"

for w in "${RD_NEEDLES[@]}" "${RD_KEEP[@]}"; do
  r_case "rd-without-${w//[^a-zA-Z]/_}"
  write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_GOOD" "${R_RD_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-101 AC-6: REVIEW → DONE without \`$w\` gives exactly the one line naming it" \
    "$(r_say "$ADVANCE" 'REVIEW → DONE' "$w")" "$(row_problems "$d")"
done

r_case rd-only-diff-review
write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_GOOD" "${R_RD_GOOD//the REVIEW row/the DIFF-REVIEW row}"
assert_eq "HARNESS-101 AC-6: \`DIFF-REVIEW row\` is not \`REVIEW row\`: the region naming only the diff review's row gives the REVIEW row line" \
  "$(r_say "$ADVANCE" 'REVIEW → DONE' 'REVIEW row')" "$(row_problems "$d")"

r_case rd-bold-paragraph
write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_GOOD" "${R_RD_GOOD//Feedback on the open PR/**At REVIEW.** Feedback on the open PR}"
assert_eq "HARNESS-101 AC-6: a statement in a paragraph that BEGINS \`**\` is past the region's end: the four lines (HARNESS-102 AC-10's among them), and the timings paragraph after it is lost too" \
  "$(r_say "$ADVANCE" 'REVIEW → DONE' 'lead-po')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'REVIEW row')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'Route')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'records a departure for that row')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'read the timings')" "$(row_problems "$d")"

r_case rd-none
write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_GOOD" "${R_RD_GOOD//'**REVIEW → DONE.**'/'**REVIEW -> DONE.**'}"
assert_eq "HARNESS-101 AC-6: no \`**REVIEW → DONE.**\` line gives the one line" \
  "$L_RD_NONE" "$(row_problems "$d")"

# HARNESS-102 AC-10: GATES → REVIEW step 1 carries the same words (it does in
# the real tree, at line 272). Step 1 is outside REVIEW → DONE, so a step 1
# saying them does not stand in for the PR-feedback paragraph: the one line.
r_case rd-departure-only-in-step1
dep_step1='Unless the story`s Model guidance records a departure for that row. A code fix'
write_r_advance "$d" "$R_PL_GOOD" "${R_STEP1_GOOD//A code fix/$dep_step1}" \
  "${R_RD_GOOD//records a departure for that row/elsewhere}"
assert_eq "HARNESS-102 AC-10: \`records a departure for that row\` in GATES → REVIEW step 1 only does not satisfy REVIEW → DONE: exactly the one line" \
  "$(r_say "$ADVANCE" 'REVIEW → DONE' 'records a departure for that row')" "$(row_problems "$d")"

r_case rd-departure-wrapped
write_r_advance "$d" "$R_PL_GOOD" "$R_STEP1_GOOD" "${R_RD_GOOD//records a departure for that row/records a departure
for that row}"
assert_eq "HARNESS-102 AC-10: \`records a departure for that row\` reflowed across a line break still counts: silent" \
  "" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-3, AC-4: complete-story's PLANNED → RED and GATES → REVIEW bullets"

r_case cb-pl-today
write_r_complete "$d" "$R_CB_GR_GOOD" "$R_CB_PL_TODAY"
assert_eq "HARNESS-101 AC-3 control: the PLANNED → RED bullets as they read today give the one line" \
  "$L_CB_PL" "$(row_problems "$d")"

r_case cb-pl-split
write_r_complete "$d" "$R_CB_GR_GOOD" '- **PLANNED → RED pins the contract**, on the PLANNED row.
- **PLANNED → RED is a dispatch** to a `lead-po`.'
assert_eq "HARNESS-101 AC-3: \`lead-po\` in one PLANNED → RED bullet and \`PLANNED row\` in the other is not a bullet saying both: one line" \
  "$L_CB_PL" "$(row_problems "$d")"

r_case cb-pl-next-bullet
write_r_complete "$d" "$R_CB_GR_GOOD" '- **PLANNED → RED is a dispatch.**
- A `lead-po` on the PLANNED row does it.'
assert_eq "HARNESS-101 AC-3: the words in the NEXT, non-PLANNED bullet do not count: one line" \
  "$L_CB_PL" "$(row_problems "$d")"

# HARNESS-102 AC-9: the dispatch bullet without the read-before-commit phrase.
# A SECOND line, distinct from L_CB_PL, which is kept for "no dispatch bullet".
L_CB_PL_READ="$(r_say "$COMPLETE" 'its PLANNED → RED dispatch bullet' "$CB_PL_READ")"
r_case cb-pl-no-read
write_r_complete "$d" "$R_CB_GR_GOOD" "${R_CB_PL_GOOD//before you
  commit at PLANNED/and move on}"
assert_eq "HARNESS-102 AC-9: complete-story's dispatch bullet (\`lead-po\`, \`PLANNED row\`) without \`before you commit at PLANNED\` gives exactly the one line" \
  "$L_CB_PL_READ" "$(row_problems "$d")"

r_case cb-pl-read-other-bullet
write_r_complete "$d" "$R_CB_GR_GOOD" '- **PLANNED → RED pins the `## Contract`** before you commit at PLANNED.
- **PLANNED → RED is a dispatch**: a `lead-po` on the PLANNED row does the
  PLANNED work and returns its questions to you, and you move on.'
assert_eq "HARNESS-102 AC-9: \`before you commit at PLANNED\` in a PLANNED → RED bullet that is not the dispatch bullet does not count: the one line" \
  "$L_CB_PL_READ" "$(row_problems "$d")"

r_case cb-gr-today
write_r_complete "$d" "$R_CB_GR_TODAY" "$R_CB_PL_GOOD"
assert_eq "HARNESS-101 AC-4 control: the GATES → REVIEW bullet as it reads today (a fresh feature-developer) gives three lines" \
  "$(r_say "$COMPLETE" 'its GATES → REVIEW bullet' 'lead-po')
$(r_say "$COMPLETE" 'its GATES → REVIEW bullet' 'DIFF-REVIEW row')
$(r_still "$COMPLETE" 'its GATES → REVIEW bullet' 'fresh feature-developer')" "$(row_problems "$d")"

for w in "${CB_GR_NEEDLES[@]}"; do
  r_case "cb-gr-without-${w//[^a-zA-Z]/_}"
  write_r_complete "$d" "${R_CB_GR_GOOD//"$w"/elsewhere}" "$R_CB_PL_GOOD"
  assert_eq "HARNESS-101 AC-4: the GATES → REVIEW bullet without \`$w\` gives exactly the one line" \
    "$(r_say "$COMPLETE" 'its GATES → REVIEW bullet' "$w")" "$(row_problems "$d")"
done

r_case cb-gr-fresh-wrapped
write_r_complete "$d" "${R_CB_GR_GOOD//full gates/full gates, never a fresh
  feature-developer review,}" "$R_CB_PL_GOOD"
assert_eq "HARNESS-101 AC-4: \`fresh feature-developer\` reflowed across a line break is still there: one line" \
  "$(r_still "$COMPLETE" 'its GATES → REVIEW bullet' 'fresh feature-developer')" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-4: diff-review's description and ## Who runs it"

r_case sk-today
write_r_skill "$d" "$R_SK_DESC_TODAY" "$R_SK_WHO_TODAY"
assert_eq "HARNESS-101 AC-4 control: the skill as it reads today gives the description's two lines and ## Who runs it's four" \
  "$(r_say "$SKILL" 'its description' 'lead-po')
$(r_still "$SKILL" 'its description' 'feature-developer')
$(r_say "$SKILL" '## Who runs it' 'lead-po')
$(r_say "$SKILL" '## Who runs it' 'DIFF-REVIEW row')
$(r_still "$SKILL" '## Who runs it' 'feature-developer')
$(r_still "$SKILL" '## Who runs it' 'GATES row')" "$(row_problems "$d")"

r_case sk-desc-body
write_r_skill "$d" 'description: Review a whole diff before the PR opens.' "$R_SK_WHO_GOOD"
assert_eq "HARNESS-101 AC-4: \`lead-po\` in the body but not in the description gives the one line" \
  "$(r_say "$SKILL" 'its description' 'lead-po')" "$(row_problems "$d")"

r_case sk-desc-fd
write_r_skill "$d" "${R_SK_DESC_GOOD//lead-po/lead-po or feature-developer}" "$R_SK_WHO_GOOD"
assert_eq "HARNESS-101 AC-4: a description naming \`feature-developer\` beside \`lead-po\` gives the one line" \
  "$(r_still "$SKILL" 'its description' 'feature-developer')" "$(row_problems "$d")"

r_case sk-desc-none
write_r_skill "$d" 'summary: Review a whole diff, as a fresh lead-po dispatch.' "$R_SK_WHO_GOOD"
assert_eq "HARNESS-101 AC-4: no \`description:\` line in the frontmatter gives the one line" \
  "$L_SK_DESC_NONE" "$(row_problems "$d")"

for w in "${SK_WHO_NEEDLES[@]}"; do
  r_case "sk-who-without-${w//[^a-zA-Z]/_}"
  write_r_skill "$d" "$R_SK_DESC_GOOD" "${R_SK_WHO_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-101 AC-4: ## Who runs it without \`$w\` gives exactly the one line (the next section carries it)" \
    "$(r_say "$SKILL" '## Who runs it' "$w")" "$(row_problems "$d")"
done

for w in "${SK_WHO_NOT[@]}"; do
  r_case "sk-who-with-${w//[^a-zA-Z]/_}"
  write_r_skill "$d" "$R_SK_DESC_GOOD" "$R_SK_WHO_GOOD Not a $w."
  assert_eq "HARNESS-101 AC-4: ## Who runs it that also says \`$w\` gives exactly the one line" \
    "$(r_still "$SKILL" '## Who runs it' "$w")" "$(row_problems "$d")"
done

r_case sk-who-none
c="$(cat "$d/$SKILL")"; printf '%s\n' "${c//"$SK_WHO_HEAD"/## Who runs it, and why}" > "$d/$SKILL"
assert_eq "HARNESS-101 AC-4: a heading that only BEGINS \`## Who runs it\` is not it: one line" \
  "$L_SK_WHO_NONE" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-7: the model split (lead-po.md and procedure.md since HARNESS-155), models.conf's header and lead-po.md state the split"

# split_lines <fn> <needle>...   One <fn> line per needle per home of the
# split, homes in SPLIT_HOMES' order (HARNESS-155).
split_lines() {
  local fn="$1" k w; shift
  for k in "${SPLIT_HOMES[@]}"; do
    for w in "$@"; do "$fn" "$k" "$SPLIT_LAB" "$w"; printf '\n'; done
  done
}
# split_today   Every line the split as it read before 2026-11-11 gives, both
# homes: each its six does-not-say lines, then its two still-says lines.
split_today() {
  local k w
  for k in "${SPLIT_HOMES[@]}"; do
    for w in "${RU_NEEDLES[@]}"; do r_say "$k" "$SPLIT_LAB" "$w"; printf '\n'; done
    for w in "${RU_NOT[@]}"; do r_still "$k" "$SPLIT_LAB" "$w"; printf '\n'; done
  done
}

r_case ru-today
write_r_rules "$d" "$R_RU_TODAY"
assert_eq "HARNESS-101 AC-7 control, HARNESS-155: the model split as it read before 2026-11-11, in both homes, gives each home its six \"does not say\" lines and both old-split lines" \
  "$(split_today)" "$(row_problems "$d")"

for w in "${RU_NEEDLES[@]}"; do
  r_case "ru-without-${w//[^a-zA-Z0-9]/_}"
  write_r_rules "$d" "${R_RU_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-101 AC-7, HARNESS-155: the model split without \`$w\` gives one line per home, lead-po.md then procedure.md (the text around it carries it)" \
    "$(split_lines r_say "$w")" "$(row_problems "$d")"
done

for w in "${RU_NOT[@]}"; do
  r_case "ru-with-${w//[^a-zA-Z]/_}"
  write_r_rules "$d" "$R_RU_GOOD Not: $w."
  assert_eq "HARNESS-101 AC-7, HARNESS-155: the model split still saying \`$w\` gives one line per home" \
    "$(split_lines r_still "$w")" "$(row_problems "$d")"
done

r_case ru-none
c="$(cat "$d/$RULES")"; printf '%s\n' "${c//"$RU_HEAD"/## The model each agent runs on}" > "$d/$RULES"
assert_eq "HARNESS-101 AC-7: no line exactly \`# The model each agent runs on\` gives the one line" \
  "$L_RU_NONE" "$(row_problems "$d")"

# HARNESS-155 AC-5: where the split is read.
r_case h155-one-home
c="$(cat "$d/$LEADPO")"; printf '%s\n' "${c//"2026-11-11 \`/advance-story\`"/that date \`/advance-story\`}" > "$d/$LEADPO"
assert_eq "HARNESS-155 AC-5: 2026-11-11 taken out of lead-po.md's split alone gives exactly that home's line: the same word before and after the split does not count" \
  "$(r_say "$LEADPO" "$SPLIT_LAB" '2026-11-11')" "$(row_problems "$d")"

for k in "${SPLIT_HOMES[@]}"; do
  r_case "h155-no-split-${k##*/}"
  c="$(cat "$d/$k")"; printf '%s\n' "${c//"$SPLIT_START"/The roles are split by kind of work,}" > "$d/$k"
  assert_eq "HARNESS-155 AC-5: $k without a line beginning \`$SPLIT_START\` has no model split: one line, and its needles elsewhere do not count" \
    "$(l_split_none "$k")" "$(row_problems "$d")"
done

r_case h155-indented
c="$(cat "$d/$PROC")"; printf '%s\n' "${c//"$SPLIT_START"/  $SPLIT_START}" > "$d/$PROC"
assert_eq "HARNESS-155 AC-5: the split's first line is pinned at column 0: an indented one is no split" \
  "$(l_split_none "$PROC")" "$(row_problems "$d")"

r_case h155-no-plan
c="$(cat "$d/$LEADPO")"; printf '%s\n' "${c//"**The per-phase plan is"/The per-phase plan is}" > "$d/$LEADPO"
assert_eq "HARNESS-155 AC-5: with no paragraph beginning \`$SPLIT_END\` after it, lead-po.md's split still ends at the next heading, and the needles under that heading do not count" \
  "" "$(row_problems "$d")"
c="$(cat "$d/$LEADPO")"; printf '%s\n' "${c//"The per-phase plan is \`.claude/harness/models.conf\`.** \`fable\` is reached"/Plan.}" > "$d/$LEADPO"
c="$(cat "$d/$LEADPO")"; printf '%s\n' "${c//"on the PLANNED, DIFF-REVIEW, REVIEW and ADJUDICATE"/on four}" > "$d/$LEADPO"
assert_eq "HARNESS-155 AC-5 control: the same lead-po.md with DIFF-REVIEW and ADJUDICATE taken out of the split gives those two lines: the heading's text was not read" \
  "$(r_say "$LEADPO" "$SPLIT_LAB" 'DIFF-REVIEW')
$(r_say "$LEADPO" "$SPLIT_LAB" 'ADJUDICATE')" "$(row_problems "$d")"

r_case h155-adjudicate-needle
write_r_rules "$d" "${R_RU_GOOD//ADJUDICATE/elsewhere}"
RT_FX="$(row_problems "$d")"
assert_eq "HARNESS-155 (C-4): the real-tree ADJUDICATE needles are red on a fixture whose split lacks it, in each home (does-not-say | has-no-split)" \
  "1 0 1 0" "$(for k in "${SPLIT_HOMES[@]}"; do printf '%s %s ' "$(grep -cxF -- "$(r_say "$k" "$SPLIT_LAB" 'ADJUDICATE')" <<< "$RT_FX")" "$(grep -cxF -- "$(l_split_none "$k")" <<< "$RT_FX")"; done | sed 's/ $//')"
r_case h155-adjudicate-none
c="$(cat "$d/$PROC")"; printf '%s\n' "${c//"$SPLIT_START"/No split.}" > "$d/$PROC"
RT_FX="$(row_problems "$d")"
assert_eq "HARNESS-155 (C-4): and a home with no split at all is red on the second count, not silently 0 0 (procedure.md: does-not-say | has-no-split)" \
  "0 1" "$(grep -cxF -- "$(r_say "$PROC" "$SPLIT_LAB" 'ADJUDICATE')" <<< "$RT_FX") $(grep -cxF -- "$(l_split_none "$PROC")" <<< "$RT_FX")"

r_case mc-today
write_r_models "$d" "$R_MC_TODAY"
assert_eq "HARNESS-101 AC-7 control: models.conf's header as it reads today gives two lines; the DIFF-REVIEW row does not stand in for the header" \
  "$(r_say "$MODELS" 'its header comment' 'DIFF-REVIEW')
$(r_still "$MODELS" 'its header comment' 'The orchestrating commands and the planning agents')" "$(row_problems "$d")"

r_case lp-without
write_r_leadpo "$d" 'The diff review reaches you as a dispatch on the GATES row.'
assert_eq "HARNESS-101 AC-7: lead-po.md without \`DIFF-REVIEW row\` gives the one line" \
  "$(r_say "$LEADPO" 'the file' 'DIFF-REVIEW row')" "$(row_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101: missing files, and every line a tree at 9a10054 prints, in order"

# HARNESS-155: procedure.md is read for the split, so it joins the list.
for f in "$ADVANCE" "$COMPLETE" "$SKILL" "$RULES" "$MODELS" "$LEADPO" "$PROC"; do
  r_case "missing-${f##*/}"
  rm -f "${d:?}/${f:?}"
  assert_eq "HARNESS-101: a missing $f gives only \`file is missing\`" \
    "$f: file is missing" "$(row_problems "$d")"
done

r_case today
write_r_advance "$d" "$R_PL_TODAY" "$R_STEP1_TODAY" "$R_RD_TODAY"
write_r_complete "$d" "$R_CB_GR_TODAY" "$R_CB_PL_TODAY"
write_r_skill "$d" "$R_SK_DESC_TODAY" "$R_SK_WHO_TODAY"
write_r_rules "$d" "$R_RU_TODAY"
write_r_models "$d" "$R_MC_TODAY"
write_r_leadpo "$d" 'Long runs go to a feature-developer on the GATES row.'
assert_eq "HARNESS-101: a tree with today's wording in all seven files prints all 42 lines (31 at HARNESS-101, three more for HARNESS-102 AC-9, AC-10 and the ADJUDICATE needle, and eight more since HARNESS-155 reads the split in two homes), file by file in C-3's order" \
  "$(r_say "$ADVANCE" 'PLANNED → RED' 'lead-po')
$(r_say "$ADVANCE" 'PLANNED → RED' 'PLANNED row')
$(r_say "$ADVANCE" 'PLANNED → RED' 'read what it returned')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'lead-po')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'DIFF-REVIEW row')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'bash scripts/plan.sh models')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'Route')
$(r_say "$ADVANCE" 'GATES → REVIEW step 1' 'bash scripts/classify.sh')
$(r_still "$ADVANCE" 'GATES → REVIEW step 1' 'GATES row')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'lead-po')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'REVIEW row')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'Route')
$(r_say "$ADVANCE" 'REVIEW → DONE' 'records a departure for that row')
$L_CB_PL
$(r_say "$COMPLETE" 'its GATES → REVIEW bullet' 'lead-po')
$(r_say "$COMPLETE" 'its GATES → REVIEW bullet' 'DIFF-REVIEW row')
$(r_still "$COMPLETE" 'its GATES → REVIEW bullet' 'fresh feature-developer')
$(r_say "$SKILL" 'its description' 'lead-po')
$(r_still "$SKILL" 'its description' 'feature-developer')
$(r_say "$SKILL" '## Who runs it' 'lead-po')
$(r_say "$SKILL" '## Who runs it' 'DIFF-REVIEW row')
$(r_still "$SKILL" '## Who runs it' 'feature-developer')
$(r_still "$SKILL" '## Who runs it' 'GATES row')
$(split_today)
$(r_say "$MODELS" 'its header comment' 'DIFF-REVIEW')
$(r_still "$MODELS" 'its header comment' 'The orchestrating commands and the planning agents')
$(r_say "$LEADPO" 'the file' 'DIFF-REVIEW row')" "$(row_problems "$d")"


# ===========================================================================
# HARNESS-102 AC-1: a claim that the contract is wrong is adjudicated by a
# fresh lead-po dispatch on the ADJUDICATE row, not by the orchestrator.
#
# `adj_problems <root>` is a THIRD guard beside dispatch_problems and
# row_problems, for the reason row_problems gives for being a second: it reads
# regions neither of them reads (the three contract-is-wrong bullets, lead-po's
# dispatch section and description, diff-review's section 5), and folding them
# in would put lines into every pinned output above. Same pattern: silent over
# a fixture compliant by construction, exactly the pinned lines over a fixture
# with one thing regressed, and - in RED - red over the real tree.
#
# The needles are the story's Contract C-7, read out, plus the RED amendment
# recorded there: each of the three statements carries one needle per clause
# of AC-1 (who: `lead-po`, `ADJUDICATE row`; the answer: `upheld`,
# `rejected`; where it goes: `**Adjudicated`, `## Notes`; a Route'd entry:
# `AMEND`), and none keeps its own file's words for the orchestrator doing it.
#
# The three statements are found by their common opening words, `- **A claim
# that the contract`, not by line number and not by the rest of their bold
# lead, which GREEN rewrites in place. A bullet runs to just before the next
# line beginning `- `, a blank line, or a `#` heading.

CLAIM_START='- **A claim that the contract'
CLAIM_NEEDLES=('lead-po' 'ADJUDICATE row' 'upheld' 'rejected' '**Adjudicated' '## Notes' 'AMEND')
ADV_CLAIM_NOT=('you reproduce independently')
CB_CLAIM_NOT=('verify it yourself')
LP_CLAIM_NOT=('reproduce it on different inputs')
LP_DISP_HEAD='## When you are dispatched inside a story'
LP_DISP_NEEDLES=('ADJUDICATE row')
LP_DISP_NOT=('Three pieces of work')
LP_DESC_NEEDLES=('PLANNED' 'DIFF-REVIEW' 'ADJUDICATE')
SK5_HEAD='## 5. What happens to a finding'
SK5_NEEDLES=('**Adjudicated')

L_ADV_CLAIM_NONE="$ADVANCE: has no bullet beginning \`$CLAIM_START\`"
L_CB_CLAIM_NONE="$COMPLETE: has no bullet beginning \`$CLAIM_START\`"
L_LP_DESC_NONE="$LEADPO: has no description in its frontmatter"
L_LP_DISP_NONE="$LEADPO: has no $LP_DISP_HEAD section"
L_SK5_NONE="$SKILL: has no $SK5_HEAD section"
A_CLAIM='its contract-is-wrong bullet'
# HARNESS-156 (story C-5 as amended in RED): lead-po.md's contract-is-wrong
# bullet (po.orch.adjudicate/1) leaves for its registry home, the procedure's
# rules part, where its changed row's needle is the bullet advance-story's
# half already reads (procedure_view's first CLAIM_START bullet). A second read
# of that bullet would be the same assertion under another name (C-5), so the
# lead-po half's forbidden phrase joins advance-story's, and lead-po.md is
# read for its description and dispatch section only.

# claim_bullet   G := the first bullet beginning CLAIM_START, to just before
# the next line beginning `- `, a blank line or a `#` heading; HAS_G := 1.
claim_bullet() {
  local l on=0
  G=""; HAS_G=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#CLAIM_START}}" = "$CLAIM_START" ] && { on=1; HAS_G=1; G="$l"; }
      continue
    fi
    if [ "${l:0:2}" = "- " ] || [ "${l:0:1}" = "#" ] || blank "$l"; then break; fi
    G="$G"$'\n'"$l"
  done
  return 0
}

# adj_claim <path> <none-line> <not-needle>...   The bullet's lines, for the
# file already loaded.
adj_claim() {
  local p="$1" none="$2"; shift 2
  claim_bullet
  if [ "$HAS_G" = 0 ]; then printf '%s\n' "$none"; return 0; fi
  must_say "$p" "$A_CLAIM" "$G" "${CLAIM_NEEDLES[@]}"
  must_not "$p" "$A_CLAIM" "$G" "$@"
  return 0
}

# adj_problems <root>   Silent when compliant. Always returns 0. Order: the
# two commands, then lead-po.md in file order (description, dispatch section),
# then (HARNESS-156: lead-po.md's bullet is advance-story's now, above)
# diff-review's section 5.
adj_problems() {
  local root="$1"
  if [ ! -f "$root/$ADVANCE" ]; then printf '%s: file is missing\n' "$ADVANCE"
  else load <(procedure_view "$root"); adj_claim "$ADVANCE" "$L_ADV_CLAIM_NONE" "${ADV_CLAIM_NOT[@]}" "${LP_CLAIM_NOT[@]}"
  fi
  if [ ! -f "$root/$COMPLETE" ]; then printf '%s: file is missing\n' "$COMPLETE"
  else load "$root/$COMPLETE"; adj_claim "$COMPLETE" "$L_CB_CLAIM_NONE" "${CB_CLAIM_NOT[@]}"
  fi
  if [ ! -f "$root/$LEADPO" ]; then printf '%s: file is missing\n' "$LEADPO"
  else
    load "$root/$LEADPO"
    fm_value 'description:'
    if [ "$HAS_V" = 0 ]; then printf '%s\n' "$L_LP_DESC_NONE"
    else must_say "$LEADPO" 'its description' "$V" "${LP_DESC_NEEDLES[@]}"
    fi
    section "$LP_DISP_HEAD"
    if [ "$HAS_SEC" = 0 ]; then printf '%s\n' "$L_LP_DISP_NONE"
    else
      must_say "$LEADPO" "$LP_DISP_HEAD" "$SEC" "${LP_DISP_NEEDLES[@]}"
      must_not "$LEADPO" "$LP_DISP_HEAD" "$SEC" "${LP_DISP_NOT[@]}"
    fi
  fi
  if [ ! -f "$root/$SKILL" ]; then printf '%s: file is missing\n' "$SKILL"
  else
    load "$root/$SKILL"
    section "$SK5_HEAD"
    if [ "$HAS_SEC" = 0 ]; then printf '%s\n' "$L_SK5_NONE"
    else must_say "$SKILL" "$SK5_HEAD" "$SEC" "${SK5_NEEDLES[@]}"
    fi
  fi
  return 0
}

# --- HARNESS-102: today's words, verbatim from the tree at b10546e ----------
# The three bullets, lead-po.md's dispatch section and its description line,
# copied byte for byte. Section 5 of diff-review is abridged to two of its
# sentences; what matters there is that it says nothing of a record.
A_ADV_TODAY="$(cat <<'TODAY'
- **A claim that the contract itself is wrong — an acceptance criterion, a
  threshold, a frozen test — you reproduce independently before accepting it:
  different inputs, and without reusing the subagent's own code.** Running its
  probe again is not verification. Record the reproduction in the story next to
  the `## Amendments` or `## Regressions` entry it justifies. This is the exact
  shape of claim an agent makes when it wants to stop failing — *the
  specification is wrong, not my work* — and it is also the shape of the two
  most valuable escalations this harness has seen. Independent reproduction is
  the only thing that separates them, and it is cheap: a fresh probe on
  different inputs, or reading the fixture and enumerating the cases the file
  asserts to show no rule satisfies all of them.
TODAY
)"
A_CB_TODAY="$(cat <<'TODAY'
- **A claim that the contract is wrong is reproduced before it is accepted.**
  When a subagent reports that an acceptance criterion, a threshold or a frozen
  test is wrong, verify it yourself on different inputs, without reusing the
  subagent's code, and record the reproduction in the story. Running unattended
  is exactly when this gets skipped, and it is the difference between a correct
  escalation and a plausible excuse for not failing.
TODAY
)"
A_LP_TODAY="$(cat <<'TODAY'
- **A claim that the contract is wrong is reproduced independently.** When a
  subagent reports that an acceptance criterion, a threshold or a frozen test
  is *wrong*, reproduce it on different inputs, without reusing its code, and
  record the reproduction beside the `## Amendments` or `## Regressions` entry
  it justifies. This is the shape of claim an agent makes when it wants to stop
  failing, and also the shape of the most valuable escalations there are; only
  the reproduction tells them apart. `story-authoring` carries the case where
  it was right.
TODAY
)"
A_LP_DISP_TODAY="$(cat <<'TODAY'

Since 2026-11-11 `/advance-story` and `/complete-story` declare `opus`: the
session that runs the story loop is on `opus`, and it reaches `fable` by
dispatching you. Three pieces of work arrive that way, each on its own row of
`.claude/harness/models.conf`:

- **Planning, on the PLANNED row.** The PLANNED → RED checklist in
  `/advance-story`, pasted as your brief: write the story's sections, then run
  `bash scripts/plan.sh write <id>` last.
- **The diff review, on the DIFF-REVIEW row.** The `diff-review` skill, as a
  fresh reviewer that changes no file; every finding carries a `**Route:**`.
- **PR feedback, on the REVIEW row.** A reviewer's comment or a CI failure on
  the open PR, read against the contract, each item that needs a change
  labelled with a `Route` as the `diff-review` skill defines it.

In those dispatches you report back and do not orchestrate: you dispatch no
agent, set no phase, commit nothing, and cannot ask the user anything - a
question for the user goes in your report, and the orchestrator puts it to
them. `## Orchestrating` below is the orchestrator's work: the session running
`/advance-story` or `/complete-story` acts as the lead-po orchestrator and
follows it, on `opus`.

TODAY
)"
A_LP_DESC_TODAY="$(cat <<'TODAY'
description: Product owner and planner. Interviews the user to produce a product brief, decomposes it into epics and stories with testable acceptance criteria, plans stories, reviews a story's whole diff and reads PR feedback against its contract. Use for /create-product, /plan-product and /plan-story, and when /advance-story or /complete-story dispatches it inside a story on the PLANNED, DIFF-REVIEW or REVIEW row of models.conf. Those two commands run in the user's session and orchestrate the story themselves; do not hand their whole orchestration to a lead-po subagent.
TODAY
)"
A_SK5_TODAY='The orchestrator follows the label; it does not choose the route. A finding that says an acceptance criterion is wrong (`AMEND`) is an `## Amendments` question for the user.'

# --- HARNESS-102: a compliant fixture, by construction ----------------------
# Never copied from the real tree, which in RED is not compliant. Every needle
# appears in the region that must carry it; the bullet after each region
# carries every needle AND every forbidden phrase, so a region that ran on past
# its end would be seen in both directions.
A_CLAIM_GOOD="$(cat <<'GOOD'
- **A claim that the contract is wrong is adjudicated, not reproduced by you.**
  A fresh `lead-po` on the ADJUDICATE row reproduces it on its own inputs and
  answers upheld or rejected. An upheld claim's entry carries its
  `**Adjudicated R-<n>:**` line; a rejected one gets a line in `## Notes` and
  no entry. An entry that follows a `RED` or `AMEND` Route is adjudicated by
  that dispatch, and its record names it.
GOOD
)"
A_NEXT='- **And it runs the other way.** lead-po, ADJUDICATE row, upheld, rejected, **Adjudicated, ## Notes, AMEND; you reproduce independently, verify it yourself, reproduce it on different inputs, Three pieces of work.'
A_LP_DESC_GOOD='description: Product owner. Dispatched inside a story on the PLANNED, DIFF-REVIEW, REVIEW or ADJUDICATE row of models.conf.'
A_LP_DISP_GOOD="$(cat <<'GOOD'
Four pieces of work arrive that way, each on its own row:

- **Planning, on the PLANNED row.**
- **Adjudication, on the ADJUDICATE row.** A claim that the contract is wrong.
GOOD
)"
A_SK5_GOOD='An entry that follows a `RED` or `AMEND` finding carries a `**Adjudicated <id>:**` record naming the review round and finding number, written by the orchestrator.'

# write_a_cmd <path> <bullet>   A command file: a bullet before, the claim
# bullet, then A_NEXT.
write_a_cmd() {
  {
    printf -- '---\ndescription: a command\n---\n\n## Rules for you as orchestrator\n\n'
    printf -- '- Change phase only with `bash scripts/phase.sh set`.\n%s\n%s\n' "$2" "$A_NEXT"
  } > "$1"
}
# write_a_leadpo <dir> <description-line> <dispatch-body> [<unused>]
# The section after the dispatch section carries the section's needle and its
# forbidden phrase, so a section that ran on would be seen. HARNESS-156: the
# claim bullet left lead-po.md for the procedure's rules part; a fourth
# argument, which callers from before the move still pass, is not written.
write_a_leadpo() {
  {
    printf -- '---\nname: lead-po\n%s\nmodel: fable\n---\n\n## Decomposing\n\nNot here: PLANNED, DIFF-REVIEW, ADJUDICATE.\n\n' "$2"
    printf '%s\n\n%s\n\n' "$LP_DISP_HEAD" "$3"
    printf '## Rules you share with the orchestrator\n\nThree pieces of work, on the ADJUDICATE row.\n'
  } > "$1/$LEADPO"
}
# write_a_skill <dir> <section-5-body>   Section 4 before and 6 after both
# carry the needle, so only section 5 can satisfy it.
write_a_skill() {
  [ -d "$1/.claude/skills/diff-review" ] || mkdir -p "$1/.claude/skills/diff-review"
  {
    printf -- '---\nname: diff-review\ndescription: Review a diff.\n---\n\n## 4. Output\n\n**Adjudicated here does not count.\n\n'
    printf '%s\n\n%s\n\n' "$SK5_HEAD" "$2"
    printf '## 6. After\n\n**Adjudicated here does not count either.\n'
  } > "$1/$SKILL"
}
a_compliant() { # <dir>
  write_a_cmd "$1/$ADVANCE" "$A_CLAIM_GOOD"
  write_a_cmd "$1/$COMPLETE" "$A_CLAIM_GOOD"
  write_a_leadpo "$1" "$A_LP_DESC_GOOD" "$A_LP_DISP_GOOD" "$A_CLAIM_GOOD"
  write_a_skill "$1" "$A_SK5_GOOD"
}
a_case() { # <name>   d := a new compliant HARNESS-102 fixture.
  d="$WORK/adj-$1"
  [ -e "$d" ] && rm -rf "${d:?}"
  mkdir -p "$d/.claude/commands" "$d/.claude/agents" "$d/.claude/skills/diff-review"
  a_compliant "$d"
}
# a_claim <path> <bullet>   Replace one file's claim bullet in the fixture d.
a_claim() {
  write_a_cmd "$d/$1" "$2"
}

# a_claim_lines <path> <not-needle>...   Every line today's wording of one
# claim bullet gives: all seven needles missing, and its own forbidden phrase.
a_claim_lines() {
  local p="$1" w; shift
  for w in "${CLAIM_NEEDLES[@]}"; do r_say "$p" "$A_CLAIM" "$w"; printf '\n'; done
  for w in "$@"; do r_still "$p" "$A_CLAIM" "$w"; printf '\n'; done
}

# ---------------------------------------------------------------------------
describe "HARNESS-102 AC-1 the real tree: a contract-is-wrong claim goes to a fresh lead-po on the ADJUDICATE row"

assert_eq "HARNESS-102 AC-1: adj_problems over the real tree prints nothing: advance-story (the procedure's rules part, which since HARNESS-156 also answers for lead-po.md's bullet) and complete-story each say a fresh lead-po on the ADJUDICATE row adjudicates the claim, upheld or rejected, with the record (\`**Adjudicated\`) in the entry, a rejected claim in ## Notes, and a Route'd RED or AMEND entry adjudicated by that dispatch, and none tells the orchestrator to reproduce it itself; lead-po.md's dispatch section and description name the ADJUDICATE row; diff-review's section 5 says a Route'd entry carries a \`**Adjudicated\` record" \
  "" "$(adj_problems "$REPO_ROOT")"

# HARNESS-156 (story C-5 as amended in RED): lead-po.md's forbidden phrase now
# judges advance-story's bullet, the one procedure.md's rules part holds. Over
# the REAL tree, that phrase written into that bullet alone gives exactly the
# one line: the merged needle is pointed at the real bullet, not only at a
# fixture's.
d="$WORK/adj-real-lp-not"
mkdir -p "$d/.claude/commands" "$d/.claude/agents" "$d/.claude/harness" "$d/.claude/skills/diff-review"
for f in "$ADVANCE" "$COMPLETE" "$LEADPO" "$SKILL" "$S5_PROC"; do
  [ -f "$REPO_ROOT/$f" ] && cp "$REPO_ROOT/$f" "$d/$f"
done
awk -v s="$CLAIM_START" -v w="${LP_CLAIM_NOT[0]}" '{ print } !done && index($0, s) == 1 { print "  You " w "."; done = 1 }' \
  "$REPO_ROOT/$S5_PROC" > "$d/$S5_PROC"
assert_eq "HARNESS-156 C-5: the real tree with \`${LP_CLAIM_NOT[0]}\` written into procedure.md's contract-is-wrong bullet alone gives exactly advance-story's one line (lead-po.md's forbidden phrase, in its rule's home)" \
  "$(r_still "$ADVANCE" "$A_CLAIM" "${LP_CLAIM_NOT[0]}")" "$(adj_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-102 AC-1 the fixture: compliant by construction, and today's words"

a_case compliant
assert_eq "HARNESS-102 AC-1: the compliant fixture is silent" "" "$(adj_problems "$d")"

a_case crlf
for f in "$ADVANCE" "$COMPLETE" "$LEADPO" "$SKILL"; do
  c="$(cat "$d/$f")"; printf '%s\r\n' "${c//$'\n'/$'\r\n'}" > "$d/$f"
done
assert_eq "HARNESS-102 AC-1: a CRLF checkout reads the same as an LF one: silent" "" "$(adj_problems "$d")"

a_case wrapped
wrapped="${A_CLAIM_GOOD//the ADJUDICATE row/the ADJUDICATE
  row}"
write_a_cmd "$d/$ADVANCE" "$wrapped"
write_a_cmd "$d/$COMPLETE" "$wrapped"
write_a_leadpo "$d" "$A_LP_DESC_GOOD" "${A_LP_DISP_GOOD//the ADJUDICATE row/the ADJUDICATE
row}" "$wrapped"
assert_eq "HARNESS-102 AC-1: needles reflowed across a line break still count: silent" "" "$(adj_problems "$d")"

a_case today
write_a_cmd "$d/$ADVANCE" "$A_ADV_TODAY"
write_a_cmd "$d/$COMPLETE" "$A_CB_TODAY"
write_a_leadpo "$d" "$A_LP_DESC_TODAY" "$A_LP_DISP_TODAY" "$A_LP_TODAY"
write_a_skill "$d" "$A_SK5_TODAY"
assert_eq "HARNESS-102 AC-1 control: today's words in all four files (verbatim at b10546e; section 5 abridged) print all 20 lines, file by file (HARNESS-156: 28 less the eight of lead-po.md's bullet, which it no longer holds)" \
  "$(a_claim_lines "$ADVANCE" "${ADV_CLAIM_NOT[@]}")
$(a_claim_lines "$COMPLETE" "${CB_CLAIM_NOT[@]}")
$(r_say "$LEADPO" 'its description' 'ADJUDICATE')
$(r_say "$LEADPO" "$LP_DISP_HEAD" 'ADJUDICATE row')
$(r_still "$LEADPO" "$LP_DISP_HEAD" 'Three pieces of work')
$(r_say "$SKILL" "$SK5_HEAD" '**Adjudicated')" "$(adj_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-102 AC-1: each of the three statements, one clause at a time"

for f in "$ADVANCE" "$COMPLETE"; do
  for w in "${CLAIM_NEEDLES[@]}"; do
    a_case "claim-${f##*/}-without-${w//[^a-zA-Z]/_}"
    a_claim "$f" "${A_CLAIM_GOOD//"$w"/elsewhere}"
    assert_eq "HARNESS-102 AC-1: $f's contract-is-wrong bullet without \`$w\` gives exactly the one line (the next bullet carries it)" \
      "$(r_say "$f" "$A_CLAIM" "$w")" "$(adj_problems "$d")"
  done
done

for pair in "$ADVANCE|${ADV_CLAIM_NOT[0]}" "$COMPLETE|${CB_CLAIM_NOT[0]}" "$ADVANCE|${LP_CLAIM_NOT[0]}"; do
  f="${pair%%|*}"; w="${pair#*|}"
  a_case "claim-${f##*/}-still"
  a_claim "$f" "$A_CLAIM_GOOD
  The orchestrator is not told: $w."
  assert_eq "HARNESS-102 AC-1: $f's bullet that still says \`$w\` gives exactly the one line" \
    "$(r_still "$f" "$A_CLAIM" "$w")" "$(adj_problems "$d")"
done

# The forbidden phrase is per file: complete-story's words in advance-story's
# bullet are not advance-story's rule, so they do not fire there.
a_case claim-cross-not
a_claim "$ADVANCE" "$A_CLAIM_GOOD
  Do not verify it yourself."
assert_eq "HARNESS-102 AC-1: complete-story's forbidden phrase in advance-story's bullet is not advance-story's rule: silent" \
  "" "$(adj_problems "$d")"

a_case claim-next-bullet
a_claim "$COMPLETE" '- **A claim that the contract is wrong is adjudicated.**
- A fresh `lead-po` on the ADJUDICATE row answers upheld or rejected; `**Adjudicated`, `## Notes`, AMEND.'
assert_eq "HARNESS-102 AC-1: the words in the NEXT bullet do not count: seven lines" \
  "$(for w in "${CLAIM_NEEDLES[@]}"; do r_say "$COMPLETE" "$A_CLAIM" "$w"; printf '\n'; done)" "$(adj_problems "$d")"

a_case claim-after-blank
a_claim "$ADVANCE" '- **A claim that the contract is wrong is adjudicated.**

  A fresh `lead-po` on the ADJUDICATE row answers upheld or rejected; `**Adjudicated`, `## Notes`, AMEND.'
assert_eq "HARNESS-102 AC-1: the words after a blank line are past the bullet's end: seven lines" \
  "$(for w in "${CLAIM_NEEDLES[@]}"; do r_say "$ADVANCE" "$A_CLAIM" "$w"; printf '\n'; done)" "$(adj_problems "$d")"

A_CLAIM_NONE="${A_CLAIM_GOOD/#- \*\*A claim that the contract/- **A claim the contract}"
for pair in "$ADVANCE|$L_ADV_CLAIM_NONE" "$COMPLETE|$L_CB_CLAIM_NONE"; do
  f="${pair%%|*}"; want="${pair#*|}"
  a_case "claim-none-${f##*/}"
  a_claim "$f" "$A_CLAIM_NONE"
  assert_eq "HARNESS-102 AC-1: $f with no bullet beginning \`$CLAIM_START\` gives the one line" \
    "$want" "$(adj_problems "$d")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-102 AC-1: lead-po.md's dispatch section and description, diff-review's section 5"

a_case lp-disp-without
write_a_leadpo "$d" "$A_LP_DESC_GOOD" "${A_LP_DISP_GOOD//ADJUDICATE row/elsewhere}" "$A_CLAIM_GOOD"
assert_eq "HARNESS-102 AC-1: lead-po.md's dispatch section without \`ADJUDICATE row\` gives exactly the one line (the section after it carries it)" \
  "$(r_say "$LEADPO" "$LP_DISP_HEAD" 'ADJUDICATE row')" "$(adj_problems "$d")"

a_case lp-disp-three
write_a_leadpo "$d" "$A_LP_DESC_GOOD" "${A_LP_DISP_GOOD//Four pieces of work/Three pieces of work}" "$A_CLAIM_GOOD"
assert_eq "HARNESS-102 AC-1: lead-po.md's dispatch section still counting \`Three pieces of work\` gives exactly the one line" \
  "$(r_still "$LEADPO" "$LP_DISP_HEAD" 'Three pieces of work')" "$(adj_problems "$d")"

a_case lp-disp-none
c="$(cat "$d/$LEADPO")"; printf '%s\n' "${c//"$LP_DISP_HEAD"/## When you are dispatched}" > "$d/$LEADPO"
assert_eq "HARNESS-102 AC-1: no line exactly \`$LP_DISP_HEAD\` gives the one line" \
  "$L_LP_DISP_NONE" "$(adj_problems "$d")"

for w in "${LP_DESC_NEEDLES[@]}"; do
  a_case "lp-desc-without-${w//[^a-zA-Z]/_}"
  write_a_leadpo "$d" "${A_LP_DESC_GOOD//"$w"/elsewhere}" "$A_LP_DISP_GOOD" "$A_CLAIM_GOOD"
  assert_eq "HARNESS-102 AC-1: lead-po.md's description without \`$w\` gives exactly the one line (the body carries it)" \
    "$(r_say "$LEADPO" 'its description' "$w")" "$(adj_problems "$d")"
done

a_case lp-desc-none
write_a_leadpo "$d" 'summary: Product owner, on the PLANNED, DIFF-REVIEW and ADJUDICATE rows.' "$A_LP_DISP_GOOD" "$A_CLAIM_GOOD"
assert_eq "HARNESS-102 AC-1: no \`description:\` line in lead-po.md's frontmatter gives the one line" \
  "$L_LP_DESC_NONE" "$(adj_problems "$d")"

a_case sk5-without
write_a_skill "$d" "${A_SK5_GOOD//\*\*Adjudicated/an adjudication}"
assert_eq "HARNESS-102 AC-1: diff-review's section 5 without \`**Adjudicated\` gives exactly the one line (sections 4 and 6 carry it)" \
  "$(r_say "$SKILL" "$SK5_HEAD" '**Adjudicated')" "$(adj_problems "$d")"

a_case sk5-none
c="$(cat "$d/$SKILL")"; printf '%s\n' "${c//"$SK5_HEAD"/## 5. What happens next}" > "$d/$SKILL"
assert_eq "HARNESS-102 AC-1: no line exactly \`$SK5_HEAD\` gives the one line" \
  "$L_SK5_NONE" "$(adj_problems "$d")"

for f in "$ADVANCE" "$COMPLETE" "$LEADPO" "$SKILL"; do
  a_case "missing-${f##*/}"
  rm -f "${d:?}/${f:?}"
  assert_eq "HARNESS-102 AC-1: a missing $f gives only \`file is missing\`" \
    "$f: file is missing" "$(adj_problems "$d")"
done

# ===========================================================================
# HARNESS-133: every agent definition declares its tools, and the two planning
# roles declare the planned seven (audit runtime-cut-2026-11-25, CY-5).
#
# `tools_problems <root>` reads every `.claude/agents/*.md` under <root>. It is
# run over REPO_ROOT, where after GREEN it prints nothing, and over a fixture
# compliant by construction with one site regressed at a time, where it prints
# exactly the line Contract C-4 pins. Every criterion is mechanical (C-5):
#
#   * the frontmatter is the lines between the first two lines EQUAL to `---`;
#   * a `tools:` line is one that BEGINS `tools:` there - column 0, so an
#     indented `  tools:` or one in the body is not a declaration;
#   * an entry is a comma-separated field of it, trimmed and compared WHOLE:
#     `AgentSkill` is not `Agent`, `TaskStop` is not `Task`, `xmcp__y` does not
#     begin `mcp__`, `Read*` is not `*`. A substring match would let the
#     negation of each needle satisfy it - the reason C-5 forbids one;
#   * the planned seven are compared as the WHOLE LINE, byte for byte (AC-2).
#
# Precedence, so each control is exactly one line: no `tools:` line, more than
# one, or one with no entry, is that file's only tools line - nothing after it
# is judged, so a lead file without the line says `declares no tools` and not
# also `not the planned seven` (AC-2's control, and DV-1's expected line). With
# exactly one non-empty line, the MCP, dispatch and planned-seven rows are
# independent, each at most once per file. Then the body rows (AC-3). Files in
# glob order; a missing lead file is reported last, `file is missing`, as this
# suite's other guards do.
#
# Pure bash, as above: one `load` per file, no fork per needle.
#
# HARNESS-151 extends it, in the same shape and precedence (its Contract C-3):
# the two developer agents drop `Glob` and `TodoWrite` (audit
# runtime-cut-2-2026-12-08, item 10, CX-5), so
#   * feature-developer.md and test-developer.md - the paths compared whole -
#     declare the planned six, compared as the WHOLE LINE, byte for byte. The
#     six row sits where the seven row does: only with exactly one non-empty
#     `tools:` line, after the MCP and dispatch rows, independent of both;
#   * their bodies - every line after the frontmatter's closing `---`, so the
#     `description:` line is not body - hold no code span `Glob` or
#     `TodoWrite`, backticks included (`Globs` and a bare Glob are not one).
#     That row comes after the tools rows, at most once per file, and does not
#     depend on the `tools:` line.

T_AGENTS=".claude/agents"
T_LEADDES=".claude/agents/lead-designer.md"
T_FEATDEV=".claude/agents/feature-developer.md"
T_TESTDEV=".claude/agents/test-developer.md"
T_SEVEN='tools: Read, Grep, Glob, Write, Edit, Bash, Skill'
T_SIX='tools: Read, Grep, Write, Edit, Bash, Skill'
# HARNESS-151 C-1: the two developer lines take the planned six; the
# mutation-tester line is the one HARNESS-133 read out, still unchanged.
T_FEAT_LINE="$T_SIX"
T_TEST_LINE="$T_SIX"
T_MUT_LINE='tools: Read, Grep, Glob, Bash, Write, Skill'
# HARNESS-151 AC-1's control: both developer lines as on e350d64, written out
# here rather than read with `git show`, which a shallow CI clone cannot answer.
T_EIGHT='tools: Read, Grep, Glob, Write, Edit, Bash, Skill, TodoWrite'
# C-3 / AC-3 needles, read out.
T_REV_HEAD='## Reviewing'
T_REV_SAY='no browser tool of your own'
T_REV_NOT='If a browser tool is available'
T_YOU_WRITE='## You write'
T_CANNOT='You cannot dispatch an agent'

# C-4's reasons, byte for byte.
T_R_NONE='declares no tools'
T_R_MANY='declares tools more than once'
T_R_EMPTY='declares an empty tools list'
T_R_MCP='its tools name an MCP tool or every tool'
T_R_DISP='its tools let it dispatch'
T_R_SEVEN='its tools are not the planned seven'
T_R_REV='## Reviewing still expects a browser tool'
T_R_CANNOT='does not say it cannot dispatch'
# HARNESS-151 C-3's reasons, byte for byte.
T_R_SIX='its tools are not the planned six'
T_R_BODY='its body names a tool it does not declare'

# t_frontmatter   TF := the frontmatter's line indexes in LN (between the
# first two lines equal to `---`); TB := the index of the first body line
# (n when there is no closing `---`, and 0 when there is no frontmatter).
t_frontmatter() {
  local i n="${#LN[@]}" open=-1
  TF=(); TB=0
  for ((i = 0; i < n; i++)); do
    if [ "${LN[$i]}" = "---" ]; then
      if [ "$open" = -1 ]; then open=$i; continue; fi
      TB=$((i + 1)); return 0
    fi
    [ "$open" != -1 ] && TF+=("$i")
  done
  # No closing `---`: nothing is frontmatter.
  TF=(); TB=0
  return 0
}

# t_tools_lines   TL := every frontmatter line beginning `tools:` (column 0).
t_tools_lines() {
  local i
  TL=()
  t_frontmatter
  for i in "${TF[@]}"; do
    [ "${LN[$i]:0:6}" = "tools:" ] && TL+=("${LN[$i]}")
  done
  return 0
}

# t_file <rel>   The lines for one definition, already loaded.
t_file() {
  local p="$1" e mcp=0 disp=0 any=0 i above=""; local -a es
  t_tools_lines
  if [ "${#TL[@]}" = 0 ]; then printf '%s: %s\n' "$p" "$T_R_NONE"
  elif [ "${#TL[@]}" -gt 1 ]; then printf '%s: %s\n' "$p" "$T_R_MANY"
  else
    IFS=',' read -r -a es <<<"${TL[0]#tools:}"
    for e in "${es[@]}"; do
      trim "$e"
      [ -z "$T" ] && continue
      any=1
      if [ "$T" = '*' ] || [ "${T:0:5}" = 'mcp__' ]; then mcp=1; fi
      if [ "$T" = 'Agent' ] || [ "$T" = 'Task' ]; then disp=1; fi
    done
    if [ "$any" = 0 ]; then printf '%s: %s\n' "$p" "$T_R_EMPTY"
    else
      [ "$mcp" = 1 ] && printf '%s: %s\n' "$p" "$T_R_MCP"
      [ "$disp" = 1 ] && printf '%s: %s\n' "$p" "$T_R_DISP"
      if [ "$p" = "$LEADPO" ] || [ "$p" = "$T_LEADDES" ]; then
        [ "${TL[0]}" = "$T_SEVEN" ] || printf '%s: %s\n' "$p" "$T_R_SEVEN"
      fi
      # HARNESS-151 AC-1, AC-2: the planned six, the whole line.
      if [ "$p" = "$T_FEATDEV" ] || [ "$p" = "$T_TESTDEV" ]; then
        [ "${TL[0]}" = "$T_SIX" ] || printf '%s: %s\n' "$p" "$T_R_SIX"
      fi
    fi
  fi
  # HARNESS-151 AC-4: no body line of a developer file names a dropped tool
  # as a code span. Once per file, whatever the tools line said.
  if [ "$p" = "$T_FEATDEV" ] || [ "$p" = "$T_TESTDEV" ]; then
    t_frontmatter
    for ((i = TB; i < ${#LN[@]}; i++)); do
      case "${LN[$i]}" in
        *'`Glob`'* | *'`TodoWrite`'*) printf '%s: %s\n' "$p" "$T_R_BODY"; break ;;
      esac
    done
  fi
  # AC-3, the bodies.
  if [ "$p" = "$T_LEADDES" ]; then
    section "$T_REV_HEAD"
    flat "$SEC"
    case "$F" in *"$T_REV_NOT"*) printf '%s: %s\n' "$p" "$T_R_REV" ;;
      *"$T_REV_SAY"*) ;;
      *) printf '%s: %s\n' "$p" "$T_R_REV" ;;
    esac
  fi
  if [ "$p" = "$LEADPO" ]; then
    # The body above the first line EQUAL to `## You write`; none when the
    # heading is absent, since then nothing is above it.
    t_frontmatter
    for ((i = TB; i < ${#LN[@]}; i++)); do
      if [ "${LN[$i]}" = "$T_YOU_WRITE" ]; then
        flat "$above"
        case "$F" in *"$T_CANNOT"*) return 0 ;; esac
        break
      fi
      above="$above"$'\n'"${LN[$i]}"
    done
    printf '%s: %s\n' "$p" "$T_R_CANNOT"
  fi
  return 0
}

# tools_problems <root>   Silent when compliant. Always returns 0.
tools_problems() {
  local root="$1" f p
  for f in "$root/$T_AGENTS"/*.md; do
    [ -f "$f" ] || continue
    p="$T_AGENTS/${f##*/}"
    load "$f"
    t_file "$p"
  done
  for p in "$T_LEADDES" "$LEADPO"; do
    [ -f "$root/$p" ] || printf '%s: file is missing\n' "$p"
  done
  return 0
}

# tools_line <file>   The file's one frontmatter `tools:` line, or
# `<none>` / `<N lines>`; for AC-2's byte-for-byte pins on the real tree.
tools_line() {
  load "$1"; t_tools_lines
  case "${#TL[@]}" in
    0) printf '<none>' ;;
    1) printf '%s' "${TL[0]}" ;;
    *) printf '<%s lines>' "${#TL[@]}" ;;
  esac
}

# --- HARNESS-133: today's words, verbatim from the tree at d495ae7 ----------
# The two frontmatters (byte for byte, as on main at d495ae7 and unchanged at
# f2ffdb4) and lead-designer's `## Reviewing` paragraph.
T_LP_FM_TODAY="$(cat <<'TODAY'
---
name: lead-po
description: Product owner and planner. Interviews the user to produce a product brief, decomposes it into epics and stories with testable acceptance criteria, plans stories, reviews a story's whole diff and reads PR feedback against its contract. Use for /create-product, /plan-product and /plan-story, and when /advance-story or /complete-story dispatches it inside a story on the PLANNED, DIFF-REVIEW, REVIEW or ADJUDICATE row of models.conf - the ADJUDICATE row judging a claim that the contract is wrong. Those two commands run in the user's session and orchestrate the story themselves; do not hand their whole orchestration to a lead-po subagent.
model: fable
---
TODAY
)"
T_LD_FM_TODAY="$(cat <<'TODAY'
---
name: lead-designer
description: UX and UI designer. Establishes the visual system, information architecture and interaction patterns, records them as decisions, and reviews built screens against them. Advisory on code — writes design docs and a story's design notes, never implementation.
model: fable
---
TODAY
)"
T_REV_TODAY="$(cat <<'TODAY'
When the app can run, look at it rather than imagining it. If a browser tool is
available, drive the real screen: check states, keyboard traversal, contrast,
and behaviour at the narrow breakpoint. Report findings as concrete diffs
against the recorded decisions, and raise anything worth a story with the Lead
PO rather than fixing it yourself.
TODAY
)"

# --- HARNESS-133: a compliant fixture, by construction ----------------------
# Never copied from the real tree, which in RED is not compliant. The body of
# every file carries a `tools: Read, Agent` line at column 0, so a reader that
# ran past the frontmatter would see a second, dispatching declaration. In
# lead-designer.md the sections either side of `## Reviewing` carry BOTH of its
# phrases, so a section that began early or ran on would be seen in both
# directions. In lead-po.md the sentence also appears below `## You write`.
T_REV_GOOD="$(cat <<'GOOD'
When the app can run, look at it rather than imagining it. You have no browser
tool of your own. Where the project can drive the real screen from the shell,
do that.
GOOD
)"
T_LP_ABOVE_GOOD='You cannot dispatch an agent. When planning needs the Lead Designer, say so in your report.'

# t_fm <name> <tools-line or empty to omit>   A frontmatter, tools above model.
t_fm() {
  printf -- '---\nname: %s\ndescription: A role.\n' "$1"
  [ -n "$2" ] && printf '%s\n' "$2"
  printf 'model: opus\n---\n'
}
# write_t_plain <dir> <file> <name> <frontmatter>
write_t_plain() {
  { printf '%s\n\nYou are the %s.\n\n## Method\n\ntools: Read, Agent\n' "$4" "$3"; } > "$1/$T_AGENTS/$2"
}
# write_t_ld <dir> <frontmatter> <reviewing-body>
write_t_ld() {
  {
    printf '%s\n\nYou are the Lead Designer.\n\ntools: Read, Agent\n\n## What a design decision looks like\n\n' "$2"
    printf 'You have no browser tool of your own. If a browser tool is available, use it.\n\n'
    printf '%s\n\n%s\n\n' "$T_REV_HEAD" "$3"
    printf '## Judgement\n\nYou have no browser tool of your own. If a browser tool is available, use it.\n'
  } > "$1/$T_LEADDES"
}
# write_t_lp <dir> <frontmatter> <above-you-write>
write_t_lp() {
  {
    printf '%s\n\nYou are the Lead Product Owner.\n\ntools: Read, Agent\n\n' "$2"
    [ -n "$3" ] && printf '%s\n\n' "$3"
    printf '%s\n\n- docs/wiki/**\n\nYou cannot dispatch an agent.\n\n## Orchestrating\n\nRun things.\n' "$T_YOU_WRITE"
  } > "$1/$LEADPO"
}
t_compliant() { # <dir>
  write_t_plain "$1" feature-developer.md feature-developer "$(t_fm feature-developer "$T_FEAT_LINE")"
  write_t_plain "$1" mutation-tester.md mutation-tester "$(t_fm mutation-tester "$T_MUT_LINE")"
  write_t_plain "$1" test-developer.md test-developer "$(t_fm test-developer "$T_TEST_LINE")"
  write_t_ld "$1" "$(t_fm lead-designer "$T_SEVEN")" "$T_REV_GOOD"
  write_t_lp "$1" "$(t_fm lead-po "$T_SEVEN")" "$T_LP_ABOVE_GOOD"
}
t_case() { # <name>   d := a new compliant HARNESS-133 fixture.
  d="$WORK/tools-$1"
  [ -e "$d" ] && rm -rf "${d:?}"
  mkdir -p "$d/$T_AGENTS"
  t_compliant "$d"
}
# t_mut <tools-line or empty>   Rewrite mutation-tester.md, the site of AC-1's
# controls: not a lead file, so no planned-seven line can join the one under test.
T_MUT=".claude/agents/mutation-tester.md"
t_mut() { write_t_plain "$d" mutation-tester.md mutation-tester "$(t_fm mutation-tester "$1")"; }

# ---------------------------------------------------------------------------
describe "HARNESS-133 the real tree: every agent declares its tools, the planning roles the planned seven"

assert_eq "HARNESS-133 AC-1, AC-2, AC-3: tools_problems over the real tree prints nothing: every .claude/agents/*.md declares exactly one non-empty frontmatter \`tools:\` line with no \`*\`, \`mcp__\`, \`Agent\` or \`Task\` entry; lead-po.md and lead-designer.md declare \`$T_SEVEN\`; lead-designer's ## Reviewing says \`$T_REV_SAY\` and not \`$T_REV_NOT\`; lead-po.md says \`$T_CANNOT\` above ## You write; and (HARNESS-151 AC-1, AC-4) feature-developer.md and test-developer.md declare \`$T_SIX\` and no body line of either holds \`Glob\` or \`TodoWrite\` as a code span" \
  "" "$(tools_problems "$REPO_ROOT")"

for pair in "feature-developer|$T_FEAT_LINE" "test-developer|$T_TEST_LINE" "mutation-tester|$T_MUT_LINE" \
            "lead-po|$T_SEVEN" "lead-designer|$T_SEVEN"; do
  a="${pair%%|*}"; want="${pair#*|}"
  assert_eq "HARNESS-133 AC-2 / C-1, HARNESS-151 AC-1 / AC-3: $a.md's frontmatter carries exactly one tools line, byte for byte \`$want\`" \
    "$want" "$(tools_line "$REPO_ROOT/$T_AGENTS/$a.md")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-133 the fixture: compliant by construction"

t_case compliant
assert_eq "HARNESS-133: the compliant fixture is silent (every body carries a column-0 \`tools: Read, Agent\`, which must not count)" \
  "" "$(tools_problems "$d")"

t_case crlf
for f in "$d/$T_AGENTS"/*.md; do
  c="$(cat "$f")"; printf '%s\r\n' "${c//$'\n'/$'\r\n'}" > "$f"
done
assert_eq "HARNESS-133: a CRLF checkout reads the same as an LF one: silent" "" "$(tools_problems "$d")"

t_case ordinary-entries
t_mut 'tools:Read,Grep ,  TaskStop,AgentSkill, TodoWrite , xmcp__y, Read*, Tasks'
assert_eq "HARNESS-133 C-5: entries are compared whole after trimming: \`TaskStop\`, \`AgentSkill\`, \`xmcp__y\`, \`Read*\`, \`Tasks\` and no-space commas are not \`Task\`, \`Agent\`, \`mcp__\` or \`*\`: silent" \
  "" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-133 AC-1 controls: one regression, one line"

for pair in "feature-developer|$T_FEAT_LINE" "test-developer|$T_TEST_LINE" "mutation-tester|$T_MUT_LINE" \
            "lead-designer|$T_SEVEN" "lead-po|$T_SEVEN"; do
  a="${pair%%|*}"; line="${pair#*|}"
  t_case "none-$a"
  # Remove the frontmatter's line whole; the body's `tools: Read, Agent` stays.
  c="$(cat "$d/$T_AGENTS/$a.md")"
  printf '%s\n' "${c/$'\n'"$line"$'\n'/$'\n'}" > "$d/$T_AGENTS/$a.md"
  assert_eq "HARNESS-133 AC-1 control: $a.md with no \`tools:\` line in its frontmatter gives exactly the one line" \
    "$T_AGENTS/$a.md: $T_R_NONE" "$(tools_problems "$d")"
done

t_case body-only
t_mut ''
assert_eq "HARNESS-133 AC-1 control: a definition whose only \`tools:\` line is in the body, below the frontmatter, gives exactly the one line" \
  "$T_MUT: $T_R_NONE" "$(tools_problems "$d")"

t_case indented
t_mut "  $T_MUT_LINE"
assert_eq "HARNESS-133 C-5: an indented \`  tools:\` line is not at column 0, so it declares nothing: the one line" \
  "$T_MUT: $T_R_NONE" "$(tools_problems "$d")"

t_case mcp
t_mut 'tools: Read, mcp__x__y'
assert_eq "HARNESS-133 AC-1 control: \`tools: Read, mcp__x__y\` gives exactly the one line" \
  "$T_MUT: $T_R_MCP" "$(tools_problems "$d")"

t_case star
t_mut 'tools: Read,  *  '
assert_eq "HARNESS-133 AC-1: an entry \`*\` gives exactly the one line" \
  "$T_MUT: $T_R_MCP" "$(tools_problems "$d")"

t_case agent
t_mut 'tools: Read, Agent'
assert_eq "HARNESS-133 AC-1 control: \`tools: Read, Agent\` gives exactly the one line" \
  "$T_MUT: $T_R_DISP" "$(tools_problems "$d")"

t_case task
t_mut 'tools: Task ,Read'
assert_eq "HARNESS-133 AC-1: an entry \`Task\`, trimmed, gives exactly the one line" \
  "$T_MUT: $T_R_DISP" "$(tools_problems "$d")"

t_case empty
t_mut 'tools:'
assert_eq "HARNESS-133 AC-1 control: an empty \`tools:\` line gives exactly the one line" \
  "$T_MUT: $T_R_EMPTY" "$(tools_problems "$d")"

t_case empty-commas
t_mut 'tools:  , ,  '
assert_eq "HARNESS-133 AC-1: a \`tools:\` line of commas and spaces has no entry: the one line" \
  "$T_MUT: $T_R_EMPTY" "$(tools_problems "$d")"

t_case twice
write_t_plain "$d" mutation-tester.md mutation-tester "$(t_fm mutation-tester "$T_MUT_LINE
tools: Read")"
assert_eq "HARNESS-133 AC-1: two \`tools:\` lines in the frontmatter give exactly the one line" \
  "$T_MUT: $T_R_MANY" "$(tools_problems "$d")"

t_case both-rows
t_mut 'tools: mcp__a, Agent'
assert_eq "HARNESS-133 C-4: an MCP entry and a dispatch entry together give one line each, MCP first" \
  "$T_MUT: $T_R_MCP
$T_MUT: $T_R_DISP" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-133 AC-2: the planned seven, byte for byte"

for a in lead-po lead-designer; do
  t_case "seven-plus-$a"
  c="$(cat "$d/$T_AGENTS/$a.md")"
  printf '%s\n' "${c/"$T_SEVEN"/"$T_SEVEN, TodoWrite"}" > "$d/$T_AGENTS/$a.md"
  assert_eq "HARNESS-133 AC-2: $a.md with an eighth entry gives exactly the one line" \
    "$T_AGENTS/$a.md: $T_R_SEVEN" "$(tools_problems "$d")"

  t_case "seven-order-$a"
  c="$(cat "$d/$T_AGENTS/$a.md")"
  printf '%s\n' "${c/"$T_SEVEN"/tools: Read, Glob, Grep, Write, Edit, Bash, Skill}" > "$d/$T_AGENTS/$a.md"
  assert_eq "HARNESS-133 AC-2: $a.md with the seven in another order is not byte for byte: the one line" \
    "$T_AGENTS/$a.md: $T_R_SEVEN" "$(tools_problems "$d")"

  t_case "seven-trailing-$a"
  c="$(cat "$d/$T_AGENTS/$a.md")"
  printf '%s\n' "${c/"$T_SEVEN"/"$T_SEVEN "}" > "$d/$T_AGENTS/$a.md"
  assert_eq "HARNESS-133 AC-2: $a.md's line with a trailing space is not byte for byte: the one line" \
    "$T_AGENTS/$a.md: $T_R_SEVEN" "$(tools_problems "$d")"
done

t_case lp-today-fm
write_t_lp "$d" "$T_LP_FM_TODAY" "$T_LP_ABOVE_GOOD"
assert_eq "HARNESS-133 AC-2 control: lead-po.md's frontmatter as on main at d495ae7 gives exactly the one line" \
  "$LEADPO: $T_R_NONE" "$(tools_problems "$d")"

t_case ld-today-fm
write_t_ld "$d" "$T_LD_FM_TODAY" "$T_REV_GOOD"
assert_eq "HARNESS-133 AC-2 control: lead-designer.md's frontmatter as on main at d495ae7 gives exactly the one line" \
  "$T_LEADDES: $T_R_NONE" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-133 AC-3: the two body sentences"

t_case rev-today
write_t_ld "$d" "$(t_fm lead-designer "$T_SEVEN")" "$T_REV_TODAY"
assert_eq "HARNESS-133 AC-3 control: lead-designer.md with today's ## Reviewing paragraph (verbatim at d495ae7, the phrase wrapped across a line) gives exactly the one line" \
  "$T_LEADDES: $T_R_REV" "$(tools_problems "$d")"

t_case rev-both
write_t_ld "$d" "$(t_fm lead-designer "$T_SEVEN")" "$T_REV_GOOD
If a browser tool is available, use it."
assert_eq "HARNESS-133 AC-3: ## Reviewing that says \`$T_REV_SAY\` but still says \`$T_REV_NOT\` gives exactly the one line" \
  "$T_LEADDES: $T_R_REV" "$(tools_problems "$d")"

t_case rev-neither
write_t_ld "$d" "$(t_fm lead-designer "$T_SEVEN")" 'Look at the app when it runs.'
assert_eq "HARNESS-133 AC-3: ## Reviewing that lacks \`$T_REV_SAY\` gives exactly the one line (the sections either side carry it)" \
  "$T_LEADDES: $T_R_REV" "$(tools_problems "$d")"

t_case rev-none
c="$(cat "$d/$T_LEADDES")"; printf '%s\n' "${c//"$T_REV_HEAD"$'\n'/## Reviewing screens$'\n'}" > "$d/$T_LEADDES"
assert_eq "HARNESS-133 AC-3: no line exactly \`$T_REV_HEAD\` gives the one line" \
  "$T_LEADDES: $T_R_REV" "$(tools_problems "$d")"

t_case lp-below
write_t_lp "$d" "$(t_fm lead-po "$T_SEVEN")" ''
assert_eq "HARNESS-133 AC-3 control: lead-po.md whose only \`$T_CANNOT\` is below ## You write gives exactly the one line" \
  "$LEADPO: $T_R_CANNOT" "$(tools_problems "$d")"

t_case lp-frontmatter
write_t_lp "$d" "$(t_fm lead-po "$T_SEVEN" | sed 's/^description: A role\./description: You cannot dispatch an agent./')" ''
assert_eq "HARNESS-133 AC-3: \`$T_CANNOT\` in the frontmatter is not the body: the one line" \
  "$LEADPO: $T_R_CANNOT" "$(tools_problems "$d")"

t_case lp-no-you-write
c="$(cat "$d/$LEADPO")"; printf '%s\n' "${c//"$T_YOU_WRITE"$'\n'/## You write these$'\n'}" > "$d/$LEADPO"
assert_eq "HARNESS-133 AC-3: with no line exactly \`$T_YOU_WRITE\`, nothing is above it: the one line" \
  "$LEADPO: $T_R_CANNOT" "$(tools_problems "$d")"

t_case lp-wrapped
write_t_lp "$d" "$(t_fm lead-po "$T_SEVEN")" 'You cannot dispatch
an agent. Say so in your report.'
assert_eq "HARNESS-133 AC-3: \`$T_CANNOT\` reflowed across a line break still counts: silent" \
  "" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-133: today's two files together, and missing files"

t_case today
write_t_ld "$d" "$T_LD_FM_TODAY" "$T_REV_TODAY"
write_t_lp "$d" "$T_LP_FM_TODAY" ''
assert_eq "HARNESS-133 control: both files as on main at d495ae7 (frontmatter verbatim, ## Reviewing verbatim, no sentence above ## You write) print four lines, in file order" \
  "$T_LEADDES: $T_R_NONE
$T_LEADDES: $T_R_REV
$LEADPO: $T_R_NONE
$LEADPO: $T_R_CANNOT" "$(tools_problems "$d")"

for p in "$T_LEADDES" "$LEADPO"; do
  t_case "missing-${p##*/}"
  rm -f "${d:?}/${p:?}"
  assert_eq "HARNESS-133: a missing $p gives only \`file is missing\`" \
    "$p: file is missing" "$(tools_problems "$d")"
done

# ===========================================================================
# HARNESS-151: the developer agents declare the planned six, and their bodies
# name neither dropped tool. Every case starts from HARNESS-133's compliant
# fixture (t_case), whose developer files now carry the six (C-3), and
# regresses one site.

# t_dev <name> <tools-line or empty to omit> [<body line>]   Rewrite one
# developer file of the fixture in $d. The body keeps write_t_plain's column-0
# `tools: Read, Agent` and gains <body line> under ## Method.
t_dev() {
  {
    t_fm "$1" "$2"
    printf '\nYou are the %s.\n\n## Method\n\ntools: Read, Agent\n' "$1"
    [ -n "${3:-}" ] && printf '%s\n' "$3"
  } > "$d/$T_AGENTS/$1.md"
}

# ---------------------------------------------------------------------------
describe "HARNESS-151 AC-1 controls: the developer lines as on e350d64"

for a in feature-developer test-developer; do
  t_case "eight-$a"
  t_dev "$a" "$T_EIGHT"
  assert_eq "HARNESS-151 AC-1 control: $a.md carrying \`$T_EIGHT\` (its line on e350d64) gives exactly the one line" \
    "$T_AGENTS/$a.md: $T_R_SIX" "$(tools_problems "$d")"
done

t_case eight-both
t_dev feature-developer "$T_EIGHT"
t_dev test-developer "$T_EIGHT"
assert_eq "HARNESS-151 AC-1 control: both developer files carrying the e350d64 line give one line each, in file order, and nothing else" \
  "$T_FEATDEV: $T_R_SIX
$T_TESTDEV: $T_R_SIX" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-151 AC-2: the planned six, byte for byte, and HARNESS-133's precedence"

for a in feature-developer test-developer; do
  p="$T_AGENTS/$a.md"
  t_case "six-plus-$a"
  t_dev "$a" "$T_SIX, TodoWrite"
  assert_eq "HARNESS-151 AC-2: $a.md with \`, TodoWrite\` appended to the six gives exactly the one line" \
    "$p: $T_R_SIX" "$(tools_problems "$d")"

  t_case "six-glob-$a"
  t_dev "$a" 'tools: Read, Grep, Glob, Write, Edit, Bash, Skill'
  assert_eq "HARNESS-151 AC-2: $a.md with \`Glob\` after \`Grep\` (the planned seven, which is not a developer's line) gives exactly the one line" \
    "$p: $T_R_SIX" "$(tools_problems "$d")"

  t_case "six-order-$a"
  t_dev "$a" 'tools: Read, Write, Grep, Edit, Bash, Skill'
  assert_eq "HARNESS-151 AC-2: $a.md with the six in another order is not byte for byte: the one line" \
    "$p: $T_R_SIX" "$(tools_problems "$d")"

  t_case "six-trailing-$a"
  t_dev "$a" "$T_SIX "
  assert_eq "HARNESS-151 AC-2: $a.md's six with a trailing space is not byte for byte: the one line" \
    "$p: $T_R_SIX" "$(tools_problems "$d")"

  t_case "six-mcp-$a"
  t_dev "$a" "$T_SIX, mcp__x__y"
  assert_eq "HARNESS-151 AC-2: $a.md's six plus an \`mcp__\` entry gives the MCP line, then the six line, and no third" \
    "$p: $T_R_MCP
$p: $T_R_SIX" "$(tools_problems "$d")"

  t_case "six-agent-$a"
  t_dev "$a" "$T_SIX, Agent"
  assert_eq "HARNESS-151 AC-2: $a.md's six plus \`Agent\` gives the dispatch line, then the six line, and no third" \
    "$p: $T_R_DISP
$p: $T_R_SIX" "$(tools_problems "$d")"

  t_case "six-twice-$a"
  t_dev "$a" "$T_SIX
$T_SIX"
  assert_eq "HARNESS-151 C-3: $a.md with two \`tools:\` lines gives HARNESS-133's line and not also the six line" \
    "$p: $T_R_MANY" "$(tools_problems "$d")"

  t_case "six-empty-$a"
  t_dev "$a" 'tools:'
  assert_eq "HARNESS-151 C-3: $a.md with an empty \`tools:\` line gives HARNESS-133's line and not also the six line" \
    "$p: $T_R_EMPTY" "$(tools_problems "$d")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-151 AC-3: the planned seven unchanged, and the six is the developers' alone"

for a in lead-po lead-designer; do
  t_case "seven-to-six-$a"
  c="$(cat "$d/$T_AGENTS/$a.md")"
  printf '%s\n' "${c/"$T_SEVEN"/"$T_SIX"}" > "$d/$T_AGENTS/$a.md"
  assert_eq "HARNESS-151 AC-3 control: $a.md with \`Glob\` removed from its line still gives exactly the planned-seven line" \
    "$T_AGENTS/$a.md: $T_R_SEVEN" "$(tools_problems "$d")"
done

t_case mut-eight
t_mut "$T_EIGHT"
assert_eq "HARNESS-151 AC-3: mutation-tester.md carrying the e350d64 developer line is not judged against the six: silent" \
  "" "$(tools_problems "$d")"

t_case mut-body
write_t_plain "$d" mutation-tester.md mutation-tester "$(t_fm mutation-tester "$T_MUT_LINE")
list the files with \`Glob\`"
assert_eq "HARNESS-151 AC-3: mutation-tester.md, which keeps \`Glob\`, may name it in its body: silent" \
  "" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-151 AC-4: the developer bodies name neither dropped tool"

for a in feature-developer test-developer; do
  t_case "body-glob-$a"
  t_dev "$a" "$T_SIX" 'list the files with `Glob`'
  assert_eq "HARNESS-151 AC-4 control: $a.md whose body says \"list the files with \`Glob\`\" gives exactly the one line" \
    "$T_AGENTS/$a.md: $T_R_BODY" "$(tools_problems "$d")"
done

t_case body-todowrite
t_dev test-developer "$T_SIX" 'Track the steps with `TodoWrite` as you go.'
assert_eq "HARNESS-151 AC-4: a body naming \`TodoWrite\` as a code span gives exactly the one line" \
  "$T_TESTDEV: $T_R_BODY" "$(tools_problems "$d")"

t_case body-many
t_dev feature-developer "$T_SIX" 'Use `Glob` to find them.
Track them with `TodoWrite`.
Then `Glob` again, and `TodoWrite` once more.'
assert_eq "HARNESS-151 C-3: a body naming both tools on three lines gives the one line once" \
  "$T_FEATDEV: $T_R_BODY" "$(tools_problems "$d")"

t_case body-not-a-span
t_dev feature-developer "$T_SIX" 'A bare Glob, a bare TodoWrite, `Globs`, `TodoWrites`, ` Glob`, `Glob `, Glob` and `TodoWrite.
tools: Read, Glob, TodoWrite'
assert_eq "HARNESS-151 C-3: a bare word, \`Globs\`, a span with a space inside, an unmatched backtick and a column-0 body \`tools:\` line are not a code span: silent" \
  "" "$(tools_problems "$d")"

t_case body-description
c="$(t_fm test-developer "$T_SIX" | sed 's/^description: A role\./description: Never list files with `Glob` or `TodoWrite`./')"
write_t_plain "$d" test-developer.md test-developer "$c"
assert_eq "HARNESS-151 C-3: the \`description:\` line is frontmatter, not body: a code span there is silent" \
  "" "$(tools_problems "$d")"

t_case body-and-eight
t_dev feature-developer "$T_EIGHT" 'list the files with `Glob`'
assert_eq "HARNESS-151 C-3: the e350d64 line and a body naming \`Glob\` give the six line, then the body line" \
  "$T_FEATDEV: $T_R_SIX
$T_FEATDEV: $T_R_BODY" "$(tools_problems "$d")"

t_case body-no-tools
t_dev test-developer '' 'Track the steps with `TodoWrite`.'
assert_eq "HARNESS-151 C-3: the body row does not depend on the tools line: no \`tools:\` line and a body naming \`TodoWrite\` give HARNESS-133's line, then the body line" \
  "$T_TESTDEV: $T_R_NONE
$T_TESTDEV: $T_R_BODY" "$(tools_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-167 AC-5. complete-story's GATES → REVIEW bullet says where the
# self-test runs, and README.md that the story procedure waits for the Windows
# job. Both texts are Contract C-4's, copied and never reworded, compared by
# whole lines; the guards print nothing over the real tree and exactly the
# lines they owe over files written here with one thing changed.
#
# README.md is a project's own after bootstrap and a refresh never replaces it,
# so its one reading of the real tree goes through left_pin (_lib.sh).
LEFT_SINCE_README="HARNESS-167"
H167_README="README.md"
H167_BULLET=(); mapfile -t H167_BULLET <<'TEXT'
  its schedule.
  On `run`, `bash scripts/selftest-needed.sh --where` says where: on `ci`
  nothing is started here, its line goes into `## Notes`, the
  `selftest-windows` job runs the suites on the pull request, and the pull
  request is not ready until that check has succeeded on its head commit
  and its log shows the suites ran, as REVIEW → DONE says; on `local` the
  run is made here.
  When it runs, it is started before the review is dispatched
TEXT
H167_WINDOWS='- **`selftest-windows.yml`** is this repository'"'"'s own, and the story procedure waits for it before a pull request is ready: the'
H167_WINDOWS_START='- **`selftest-windows.yml`**'
H167_NOT_REQUIRED='not a required job'
h167_lacks() { printf '%s: does not hold exactly once, as a whole line: %s\n' "$1" "$2"; }
H167_BULLET_UNORDERED="$COMPLETE: its GATES → REVIEW bullet does not hold the --where lines together, in order"

# h167_bullet_problems <root>   C-4's eight lines in the bullet, each once,
# nothing between them.
h167_bullet_problems() {
  local w j n i=0 bad=0 apart=0 prev=0
  local -a b=()
  load "$1/$COMPLETE"; gates_bullet; mapfile -t b <<<"$R"
  for w in "${H167_BULLET[@]}"; do
    n=0
    for j in "${!b[@]}"; do
      [ "${b[$j]}" = "$w" ] || continue
      n=$((n + 1)); [ "$n" = 1 ] || continue
      [ "$i" = 0 ] || [ "$j" = "$((prev + 1))" ] || apart=1
      prev=$j
    done
    [ "$n" = 1 ] || { bad=1; h167_lacks "$COMPLETE" "$w"; }
    i=$((i + 1))
  done
  [ "$bad" = 1 ] || [ "$apart" = 0 ] || printf '%s\n' "$H167_BULLET_UNORDERED"
  return 0
}

# h167_readme_problems <root>   Exactly one bullet opens with the workflow's
# name, its first line is C-4's, and the bullet, its lines joined, does not
# say `not a required job`.
h167_readme_problems() {
  local l t="" on=0 n=0 first=""
  load "$1/$H167_README"
  for l in "${LN[@]}"; do
    if [ "${l:0:${#H167_WINDOWS_START}}" = "$H167_WINDOWS_START" ]; then on=1; n=$((n + 1)); [ "$n" != 1 ] || first="$l"
    elif [ "${l:0:2}" = '- ' ] || blank "$l"; then on=0; fi
    [ "$on" = 0 ] || { trim "$l"; t="$t $T"; }
  done
  [ "$n" = 1 ] && [ "$first" = "$H167_WINDOWS" ] || h167_lacks "$H167_README" "$H167_WINDOWS"
  case "$t" in *"$H167_NOT_REQUIRED"*) printf '%s: its selftest-windows.yml bullet still says: %s\n' "$H167_README" "$H167_NOT_REQUIRED" ;; esac
  return 0
}

# h167_case <name>   d := a root with both files, compliant by construction
# from FX_BULLET, FX_WINDOWS and FX_WINDOWS_REST, which h167_reset puts back.
h167_reset() {
  FX_BULLET=("${H167_BULLET[@]}"); FX_WINDOWS="$H167_WINDOWS"
  FX_WINDOWS_REST='  suites a pull request can break, on Windows.'; FX_AFTER='- **Commit** as usual.'
}
h167_case() {
  d="$WORK/h167-$1"; mkdir -p "$d/.claude/commands"
  { printf -- '---\ndescription: x\n---\n\n- **GATES → REVIEW opens with a review**; on `skip` the self-test still runs in CI, on\n'
    printf '%s\n' "${FX_BULLET[@]}"
    printf '  and runs detached beside the review.\n%s\n' "$FX_AFTER"; } > "$d/$COMPLETE"
  { printf '# A project\n\n- **`gates.yml`** runs the gates.\n%s\n%s\n' "$FX_WINDOWS" "$FX_WINDOWS_REST"
    printf -- '- **`deploy.yml.template`** is not a required job either.\n'; } > "$d/$H167_README"
  h167_reset
}
h167_reset

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-5 the real tree: complete-story and README.md say the check is waited for"

assert_eq "HARNESS-167 AC-5: complete-story's GATES → REVIEW bullet holds C-4's eight lines, each once, together, in order" \
  "" "$(h167_bullet_problems "$REPO_ROOT")"
left_pin "$(left_reading "$REPO_ROOT" "$LEFT_SINCE_README")" \
  "HARNESS-167 AC-5: README.md's selftest-windows.yml bullet opens with C-4's line and no longer says \`$H167_NOT_REQUIRED\`" \
  "" "$(h167_readme_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-5 controls: each text with one thing changed"

h167_both() { h167_bullet_problems "$1"; h167_readme_problems "$1"; }
h167_case good
assert_eq "HARNESS-167 AC-5 fixture: both texts as written are silent, whatever the next README bullet says" "" "$(h167_both "$d")"

for i in "${!H167_BULLET[@]}"; do
  unset "FX_BULLET[$i]"
  h167_case "bullet-without-$i"
  assert_eq "HARNESS-167 AC-5 control: without the bullet's line \`${H167_BULLET[$i]}\`, exactly the one line naming it" \
    "$(h167_lacks "$COMPLETE" "${H167_BULLET[$i]}")" "$(h167_both "$d")"
done
FX_BULLET=("${H167_BULLET[0]}" "${H167_BULLET[7]}" "${H167_BULLET[@]:1:6}")
h167_case bullet-late
assert_eq "HARNESS-167 AC-5 control: the six new lines after \`When it runs\` are not between the two sentences" \
  "$H167_BULLET_UNORDERED" "$(h167_both "$d")"
FX_BULLET=("${H167_BULLET[0]}" "${H167_BULLET[7]}"); FX_AFTER="$(printf '%s\n' '- **Commit** as usual.' "${H167_BULLET[@]:1:6}")"
h167_case bullet-elsewhere
assert_eq "HARNESS-167 AC-5 control: the six new lines in the next bullet do not count" \
  "$(for i in 1 2 3 4 5 6; do h167_lacks "$COMPLETE" "${H167_BULLET[$i]}"; done)" "$(h167_both "$d")"

H167_WINDOWS_TODAY='- **`selftest-windows.yml`** is this repository'"'"'s own and not a required job: the'
FX_WINDOWS="$H167_WINDOWS_TODAY"
h167_case readme-today
assert_eq "HARNESS-167 AC-5 control: README.md's line as it stands before this story is reported twice: not C-4's line, and \`$H167_NOT_REQUIRED\`" \
  "$(h167_lacks "$H167_README" "$H167_WINDOWS"; printf '%s: its selftest-windows.yml bullet still says: %s' "$H167_README" "$H167_NOT_REQUIRED")" "$(h167_both "$d")"
FX_WINDOWS_REST='  suites a pull request can break. It is not a
  required job.'
h167_case readme-wrapped
assert_eq "HARNESS-167 AC-5 control: \`$H167_NOT_REQUIRED\` wrapped across two lines of the bullet is still seen" \
  "$H167_README: its selftest-windows.yml bullet still says: $H167_NOT_REQUIRED" "$(h167_both "$d")"

# ---------------------------------------------------------------------------
# HARNESS-187 AC-10. A small fix has a command of its own, and the three places
# that used to lead to a story instead say so. h187_problems <root> prints one
# line per thing an instruction file does not say, and nothing when they all do.
# A statement is looked for where its reader acts on it: one sentence of step 1,
# the one bullet of section 5, one paragraph of /plan-story above the line that
# creates the story.
H187_QF=".claude/commands/quick-fix.md"
H187_PS=".claude/commands/plan-story.md"
H187_PR=".claude/harness/procedure.md"
H187_LIST="docs/backlog/follow-ups.md"
NL_187=$'\n'
H187_QF_SAYS=('20 counted lines' 'quick/' '/plan-story' 'security' "$H187_LIST" 'Seen to fail:' 'No behaviour change:' 'bash scripts/check-boundaries.sh')
h187_no() { printf '%s: %s does not say `%s`\n' "$1" "$2" "$3"; }
h187_none() { printf '%s: %s does not hold both `%s` and `%s`\n' "$1" "$2" "$3" "$4"; }
h187_problems() {
  local w l b ok
  if [ -f "$1/$H187_QF" ]; then
    load "$1/$H187_QF"; fm_value 'model: '
    [ "$V" = opus ] || printf '%s: runs on `%s`, not `opus`\n' "$H187_QF" "$V"
    [ "${#LN[@]}" -lt 50 ] || printf '%s: is %s lines, not under 50\n' "$H187_QF" "${#LN[@]}"
    flat "$(printf '%s\n' "${LN[@]}")"
    for w in "${H187_QF_SAYS[@]}"; do
      case "$F" in *"$w"*) ;; *) h187_no "$H187_QF" "the command" "$w" ;; esac
    done
  else printf '%s: is missing\n' "$H187_QF"; fi

  load "$1/$SKILL"; section '## 5. What happens to a finding'
  mapfile -t LN <<<"$SEC"; blocks_of "${LN[@]}"; b=""
  for l in "${BL[@]}"; do case "$l" in '- **A Nice-to-have**'*) b="$l" ;; esac; done
  for w in "$H187_LIST" 'not offered as a story'; do
    case "$b" in *"$w"*) ;; *) h187_no "$SKILL" "section 5's Nice-to-have bullet" "$w" ;; esac
  done

  mapfile -t LN < <(procedure_view "$1" | tr -d '\r'); gates_steps; first_step 'the `diff-review` skill'
  b=""; [ "$K" = -1 ] || { flat "${ST[$K]}"; b="$F"; }
  ok=0; b="${b//. /.$NL_187}"
  while IFS= read -r l; do case "$l" in *Nice-to-have*"$H187_LIST"*) ok=1 ;; esac; done <<<"$b"
  [ "$ok" = 1 ] || h187_none "$H187_PR" "one sentence of the review step" Nice-to-have "$H187_LIST"

  load "$1/$H187_PS"; blocks_of "${LN[@]}"; ok=0
  for l in "${BL[@]}"; do
    case "$l" in *scripts/new-story.sh*) break ;; *'/quick-fix'*'instead of writing a story'*) ok=1 ;; esac
  done
  [ "$ok" = 1 ] || h187_none "$H187_PS" "one paragraph above new-story.sh" /quick-fix "instead of writing a story"
  return 0
}

describe "HARNESS-187 AC-10 the real tree: a small fix goes to /quick-fix, and a Nice-to-have to the list"

assert_eq "HARNESS-187 AC-10: /quick-fix is there, on opus, with its limits; the review skill, the review step and /plan-story send small work to it" \
  "" "$(h187_problems "$REPO_ROOT")"

describe "HARNESS-187 AC-10 controls: one thing gone from files that say it all"

# h187_fix [<old> <new>]   d := a root that says it all, with <old> replaced in
# the text of the four files before it is written. `@@` ends one file.
h187_n=0
h187_fix() {
  local t f
  t='---
description: x
model: opus
---

A change of at most 20 counted lines, nothing of security, on `quick/<slug>`.
Anything else is /plan-story. With no argument, take from docs/backlog/follow-ups.md.
Commit with `Seen to fail:` or `No behaviour change:`, then run `bash scripts/check-boundaries.sh`.
@@
## 5. What happens to a finding

- **A Nice-to-have** is a line in
  docs/backlog/follow-ups.md. It is not offered as a story.
- **Another** docs/backlog/follow-ups.md, not offered as a story.
@@
**GATES → REVIEW.** x

1. Review it with the `diff-review` skill. File each Nice-to-have
   in docs/backlog/follow-ups.md. Go on.
2. Then docs/backlog/follow-ups.md.
@@
Small enough? Use /quick-fix instead
of writing a story.

1. Run `bash scripts/new-story.sh`, never /quick-fix instead of writing a story.
'
  [ "$#" = 0 ] || t="${t/"$1"/"$2"}"
  h187_n=$((h187_n + 1)); d="$WORK/h187-$h187_n"
  mkdir -p "$d/.claude/commands" "$d/.claude/harness" "$d/.claude/skills/diff-review"
  : > "$d/$ADVANCE"
  for f in "$H187_QF" "$SKILL" .claude/harness/procedure.md "$H187_PS"; do
    printf '%s' "${t%%@@$'\n'*}" > "$d/$f"; t="${t#*@@$'\n'}"
  done
}
h187_fix
assert_eq "HARNESS-187 AC-10 control: four files that say it all give no line" "" "$(h187_problems "$d")"
h187_fix; rm -f "$d/$H187_QF"
assert_eq "HARNESS-187 AC-10 control: with no quick-fix.md, exactly that" "$H187_QF: is missing" "$(h187_problems "$d")"
# Each row: the words taken out of the text above, and the one line that follows.
while IFS='|' read -r _old _want; do
  h187_fix "$_old" gone
  assert_eq "HARNESS-187 AC-10 control: without \`$_old\`, exactly the one line that says so" "$_want" "$(h187_problems "$d")"
done <<EOF_ROWS
opus|$H187_QF: runs on \`gone\`, not \`opus\`
20 counted lines|$(h187_no "$H187_QF" "the command" '20 counted lines')
security|$(h187_no "$H187_QF" "the command" security)
not offered as a story|$(h187_no "$SKILL" "section 5's Nice-to-have bullet" 'not offered as a story')
File each Nice-to-have|$(h187_none "$H187_PR" "one sentence of the review step" Nice-to-have "$H187_LIST")
Use /quick-fix|$(h187_none "$H187_PS" "one paragraph above new-story.sh" /quick-fix "instead of writing a story")
EOF_ROWS

summary "dispatch"
