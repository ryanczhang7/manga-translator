#!/usr/bin/env bash
# Procedure guard: the full self-test runs before a story reaches REVIEW
# (HARNESS-032, audit manga-translator-port-2026-10-02, Decided item 6 A).
#
# In the field a story raised a floor in GATES, an upstream suite pinned the old
# value, every local gate passed, and CI's self-test failed - because the
# GATES -> REVIEW steps in /advance-story ran gates.sh and check-boundaries.sh
# and never the self-test, and neither command was even permitted to run it.
# The sites are prose, so nothing executes them; this suite is the shape
# `tdd-cycle` calls "code no machine you have can execute: grep for the shape".
# What it CAN pin: both commands permit the two scripts, advance-story's
# numbered steps put the FULL self-test before the phase change, and
# complete-story's summary names it. What it cannot pin is that an
# orchestrator follows the steps (story, Context).
#
# `procedure_problems <root>` is run over REPO_ROOT, where it must print
# nothing, and over fixtures built compliant by construction with one thing
# regressed, where it must print exactly the one line the Contract pins (C-4).
# The fixtures are what make the real-tree assertion mean anything: a guard
# that never fires is satisfied by the real tree whatever the tree says. DV-1
# and DV-2 in the story are the same probe against REAL lines, owned by GATES.
#
# HARNESS-068 extends it: a diff review, run through the `diff-review` skill, is
# the FIRST GATES -> REVIEW step (before the self-test), the step says how a
# finding routes, complete-story's bullet names the review before the
# self-test, and the skill file carries the review's rules. Same pattern: the
# real tree must be silent, fixtures regress one thing each (story C-1..C-4).
#
# HARNESS-072 moves the step's needle to `SELFTEST_JOBS=4 bash scripts/selftest.sh`
# and adds `other test runs` to its words. Every earlier case moved to the new
# token with its verdict unchanged; the old spelling is now a control.
#
# HARNESS-075 puts `bash scripts/selftest-needed.sh` in front of the self-test
# in step 2 (it decides run or skip), adds `skip` to the step's words, a
# `Bash(bash scripts/selftest-needed.sh:*)` entry to both allowed-tools lines,
# and the call to complete-story's bullet before the self-test. Every earlier
# fixture that has a self-test step or bullet now carries the call, so its
# verdict - the exact lines it expects - is unchanged.
#
# HARNESS-095 moves the step's needle to `SELFTEST_JOBS=4 bash scripts/selftest.sh
# --changed` (HARNESS-094's selected run) and keeps the full run as an explicit
# option, `SELFTEST_JOBS=4 bash scripts/selftest.sh`, required in the same step
# with the three conditions under which it is taken. The full-run span is a
# PREFIX of the new one, so both needles carry their closing backtick: the
# full-run spelling does not name the `--changed` command, and the `--changed`
# span does not name the full run. The step must also say the `--changed`
# header line goes into `## Notes`, and both commands' allowed-tools carry the
# `--changed` pattern beside the full-run one. Earlier fixtures that wrote the
# old full-run step now write `{{SELFTEST}}`, which write_advance expands to a
# compliant `--changed` clause (full option, conditions and header included)
# and write_complete to the bare `--changed` span, so each keeps its verdict.
#
# HARNESS-135 adds two entries both commands' allowed-tools must carry, each a
# whole command the orchestrator now runs itself through attest.sh:
# `Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*)` and
# `Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*)`
# (Contract C-4, C-6 S-6), one `allowed-tools lacks` line per missing entry, as
# HARNESS-095's are. GOOD_TOOLS and NEW_TOOLS carry both, so every earlier case
# keeps its verdict. Who runs the runs is dispatch.test.sh's to pin.
#
# Matching is pure bash (mapfile, case, [ = ]): no grep or awk fork per needle.
# HARNESS-023 measured 109 s against 10.6 s for the same output on Windows.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# --- the sites and needles (Contract C-2, C-3: settled, read out) ------------
ADVANCE=".claude/commands/advance-story.md"
# HARNESS-136: the procedure text is in .claude/harness/procedure.md; the guards
# read it with the command file through procedure_view (_lib.sh).
COMPLETE=".claude/commands/complete-story.md"

TOOL_SELFTEST='Bash(bash scripts/selftest.sh:*)'
TOOL_CILOCAL='Bash(bash scripts/ci-local.sh:*)'
# HARNESS-072 (Contract "The needle": settled, read out). The step runs the
# self-test at SELFTEST_JOBS=4; the old spelling `bash scripts/selftest.sh` is
# not this token (it lacks `SELFTEST_JOBS=4 `), and is AC-1's and AC-2's
# control. TOOL_SELFTEST is a tool pattern, not the step's text: unchanged.
# HARNESS-095 (Contract "procedure.test.sh": settled, read out) moves it to the
# `--changed` span, closing backtick included, and adds the explicit full run
# (STEP_FULL), its three conditions (FULL_WHEN) and the tool patterns.
STEP_SELFTEST='`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
STEP_FULL='`SELFTEST_JOBS=4 bash scripts/selftest.sh`'
#
# R-1 (return to RED from GATES): condition (a)'s needle is the backticked
# code span `` `every suite` ``, backticks included. The bare words were
# satisfied by the step's closing sentence "CI runs every suite on the PR
# either way", which comes after the full-run span, so (a) could be deleted
# and the guard stayed silent. The fault line still prints `every suite`
# once-backticked, as before. AM-1 adds STEP_BACK, (c)'s route back to this
# step from REVIEW, read from the same region. It is not one of AC-2's "three
# conditions", so it is its own needle with its own line, not a FULL_WHEN entry.
FULL_WHEN=('`every suite`' 'cannot name the suite' 'had not selected')
STEP_BACK='`bash scripts/phase.sh set $1 GATES`'
TOOL_FULL='Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*)'
TOOL_CHANGED='Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*)'
# HARNESS-135 (Contract C-4, C-6 S-6: settled, read out). The two attested runs
# the orchestrator now makes itself, each a whole entry naming one command; the
# second covers the `--changed` run and the full run.
TOOL_RUN_GATES='Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*)'
TOOL_RUN_SELFTEST='Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*)'
STEP_PHASE='`bash scripts/phase.sh set $1 REVIEW`'
STEP_BOUNDARIES='`bash scripts/check-boundaries.sh`'
# HARNESS-075 appends `skip`: the step says a `skip` is pasted into `## Notes`.
# HARNESS-095 (AC-1) appends the `--changed` header, which is pasted there too.
STEP_WORDS=('detached' 'Windows' '## Notes' 'other test runs' 'skip' 'selftest: --changed —')
# HARNESS-075 (Contract "procedure.test.sh": settled, read out). The step 2
# needle, which must come BEFORE STEP_SELFTEST in the same step, and the tool
# pattern both commands' allowed-tools must carry.
STEP_NEEDED='`bash scripts/selftest-needed.sh`'
TOOL_NEEDED='Bash(bash scripts/selftest-needed.sh:*)'

PARA_START='**GATES → REVIEW.**'
BULLET_START='- **GATES → REVIEW'

# HARNESS-068 (Contract C-2, C-3: settled, read out byte for byte).
SKILL=".claude/skills/diff-review/SKILL.md"
STEP_REVIEW='the `diff-review` skill'
BULLET_REVIEW='`diff-review`'
REVIEW_WORDS=('## Diff review' 'Must fix' 'bash scripts/gates.sh' 'Verdict: Ship.')
SKILL_NAME='name: diff-review'
SKILL_NEEDLES=(
  'callers of every changed function'
  'No case, no finding.'
  '**Must fix:**'
  '**Should fix:**'
  '**Nice to have:**'
  'Number findings across all groups'
  '**What this is:**'
  '**Problem:**'
  '**Fix:**'
  '**If we skip it:**'
  'Verdict: Ship.'
  'Verdict: fix '
  'bash scripts/gates.sh'
  '`bash scripts/phase.sh set <id> RED`'
  '## Regressions'
  '## Amendments'
  'changes no file'
)
PONYTAIL_NEEDLES=('One good test, not coverage' 'one small test')

# --- pure-bash region helpers -------------------------------------------------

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

# allowed_tools   AT := the text after `allowed-tools:` on the frontmatter line
# that begins with it; HAS_AT := 1 when there is one. The frontmatter is line 1
# exactly `---` up to the next line exactly `---`. No frontmatter, or one never
# closed, has no allowed-tools line.
allowed_tools() {
  local i n="${#LN[@]}" end=-1
  AT=""; HAS_AT=0
  [ "$n" -gt 0 ] && [ "${LN[0]}" = "---" ] || return 0
  for ((i = 1; i < n; i++)); do
    [ "${LN[$i]}" = "---" ] && { end=$i; break; }
  done
  [ "$end" -gt 0 ] || return 0
  for ((i = 1; i < end; i++)); do
    case "${LN[$i]}" in
      'allowed-tools:'*) AT="${LN[$i]#allowed-tools:}"; HAS_AT=1; return 0 ;;
    esac
  done
  return 0
}

# has_entry <needle>   Succeeds when one comma-separated, trimmed entry of AT
# is EQUAL to <needle>. Containing it is not enough.
has_entry() {
  local e
  local -a parts
  IFS=',' read -r -a parts <<<"$AT"
  for e in "${parts[@]}"; do
    trim "$e"
    [ "$T" = "$1" ] && return 0
  done
  return 1
}

# gates_steps   Reads advance-story's GATES -> REVIEW paragraph out of LN:
# from the first line beginning `**GATES → REVIEW.**` to just before the next
# line beginning `**`, or EOF. HAS_PARA := 1 when it exists. Inside it, a line
# matching `^[0-9]+\. ` starts a step numbered by that integer; the step
# continues over following non-blank lines that start with whitespace, and ends
# at a blank line, a line not starting with whitespace, or the next step.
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

# first_step <needle>   K := the index of the first step containing <needle>
# as a fixed string, or -1.
first_step() {
  local k
  K=-1
  for k in "${!ST[@]}"; do
    case "${ST[$k]}" in *"$1"*) K=$k; return 0 ;; esac
  done
  return 0
}

# gates_bullet   R := complete-story's bullet: the first line beginning
# `- **GATES → REVIEW`, plus the lines after it up to, not including, the next
# line beginning `- ` or a blank line. HAS_BULLET := 1 when it exists.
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

# frontmatter_line <exact>   Succeeds when the loaded file's frontmatter (line
# 1 exactly `---` up to the next line exactly `---`) has a line EQUAL to
# <exact>. No frontmatter, or one never closed, has no such line.
frontmatter_line() {
  local i n="${#LN[@]}" end=-1
  [ "$n" -gt 0 ] && [ "${LN[0]}" = "---" ] || return 1
  for ((i = 1; i < n; i++)); do
    [ "${LN[$i]}" = "---" ] && { end=$i; break; }
  done
  [ "$end" -gt 0 ] || return 1
  for ((i = 1; i < end; i++)); do
    [ "${LN[$i]}" = "$1" ] && return 0
  done
  return 1
}

# joined   TXT := the loaded file's lines, newline-joined (no fork).
joined() { local IFS=$'\n'; TXT="${LN[*]}"; }

# --- the guard ----------------------------------------------------------------

# check_tools <rel>   The two allowed-tools lines for the loaded file.
check_tools() {
  local f="$1" t
  allowed_tools
  if [ "$HAS_AT" = 0 ]; then
    printf '%s: has no `allowed-tools:` line in its frontmatter\n' "$f"
    return 0
  fi
  for t in "$TOOL_SELFTEST" "$TOOL_CILOCAL"; do
    has_entry "$t" || printf '%s: its allowed-tools do not permit `%s`\n' "$f" "$t"
  done
  # HARNESS-075: its own line, in the Contract's wording.
  has_entry "$TOOL_NEEDED" || printf '%s: allowed-tools lacks `%s`\n' "$f" "$TOOL_NEEDED"
  # HARNESS-095 (AC-3): the full-run pattern stays, the `--changed` one joins.
  for t in "$TOOL_FULL" "$TOOL_CHANGED"; do
    has_entry "$t" || printf '%s: allowed-tools lacks `%s`\n' "$f" "$t"
  done
  # HARNESS-135 (AC-3, C-6 S-6): the two attested runs, one line per entry.
  for t in "$TOOL_RUN_GATES" "$TOOL_RUN_SELFTEST"; do
    has_entry "$t" || printf '%s: allowed-tools lacks `%s`\n' "$f" "$t"
  done
  return 0
}

# squash <text>   Q := <text> with every run of whitespace, newlines included,
# made one space (no fork). HARNESS-095's condition needles are read through it,
# so a condition reflowed across a continuation line still counts.
squash() {
  Q="${1//$'\n'/ }"; Q="${Q//$'\t'/ }"
  while [ "${Q//  /}" != "$Q" ]; do Q="${Q//  / }"; done
}

# full_option <step-text> <file>   HARNESS-095 (AC-2): the self-test step names
# the full run STEP_FULL as an option, and the text from its FIRST occurrence
# on says each FULL_WHEN condition. Reading from the full-run span on, not the
# whole step, is what lets `every suite` fail: the `--changed` description
# before it says `every suite` too (when a path cannot be placed).
full_option() {
  local c n post
  case "$1" in
    *"$STEP_FULL"*) ;;
    *) printf '%s: its step 2 does not name the full run %s as an option\n' "$2" "$STEP_FULL"; return 0 ;;
  esac
  post="${1#*"$STEP_FULL"}"
  squash "$post"
  for c in "${FULL_WHEN[@]}"; do
    case "$Q" in
      *"$c"*) ;;
      *) n="${c#\`}"; n="${n%\`}"
         printf '%s: its full-run option does not say when: `%s`\n' "$2" "$n" ;;
    esac
  done
  # AM-1: case (c) is seen at REVIEW, so the option says how to get back.
  case "$Q" in
    *"$STEP_BACK"*) ;;
    *) printf '%s: its full-run option does not say how to get back: %s\n' "$2" "$STEP_BACK" ;;
  esac
  return 0
}

# needed_before <text> <file>   HARNESS-075: within one text, the FIRST
# STEP_NEEDED must come before the FIRST STEP_SELFTEST. Prints the "names ...
# after" line for <file> when it does not; the caller has already established
# that <text> contains both.
needed_before() {
  local pn ps
  pn="${1%%"$STEP_NEEDED"*}"; ps="${1%%"$STEP_SELFTEST"*}"
  [ "${#pn}" -lt "${#ps}" ] || printf '%s: names `bash scripts/selftest-needed.sh` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`\n' "$2"
  return 0
}

# procedure_problems <root>   One line `<relative-path>: <reason>` per
# violation (Contract C-4, byte for byte); silent when compliant. Always
# returns 0: the output is the verdict.
procedure_problems() {
  local root="$1" n ks kp kb kr w missing pr pt
  # advance-story: tools, step needles, order, words; then the review step.
  if [ ! -f "$root/$ADVANCE" ]; then
    printf '%s: file is missing\n' "$ADVANCE"
  else
    load <(procedure_view "$root")
    check_tools "$ADVANCE"
    gates_steps
    if [ "$HAS_PARA" = 0 ]; then
      printf '%s: has no `**GATES → REVIEW.**` paragraph\n' "$ADVANCE"
    else
      missing=0
      first_step "$STEP_SELFTEST"; ks=$K
      first_step "$STEP_PHASE"; kp=$K
      first_step "$STEP_BOUNDARIES"; kb=$K
      for n in "$ks:$STEP_SELFTEST" "$kp:$STEP_PHASE" "$kb:$STEP_BOUNDARIES"; do
        if [ "${n%%:*}" = "-1" ]; then
          # HARNESS-095: the self-test's line is the Contract's "step 2" line.
          if [ "${n#*:}" = "$STEP_SELFTEST" ]; then
            printf '%s: its step 2 does not name %s\n' "$ADVANCE" "$STEP_SELFTEST"
          else
            printf '%s: its GATES → REVIEW steps do not name %s\n' "$ADVANCE" "${n#*:}"
          fi
          missing=1
        fi
      done
      if [ "$missing" = 0 ]; then
        [ "${SN[$ks]}" -lt "${SN[$kp]}" ] || printf '%s: its GATES → REVIEW steps are out of order: %s is step %s, %s is step %s\n' \
          "$ADVANCE" "$STEP_SELFTEST" "${SN[$ks]}" "$STEP_PHASE" "${SN[$kp]}"
        [ "${SN[$kp]}" -lt "${SN[$kb]}" ] || printf '%s: its GATES → REVIEW steps are out of order: %s is step %s, %s is step %s\n' \
          "$ADVANCE" "$STEP_PHASE" "${SN[$kp]}" "$STEP_BOUNDARIES" "${SN[$kb]}"
      fi
      if [ "$ks" != "-1" ]; then
        for w in "${STEP_WORDS[@]}"; do
          case "${ST[$ks]}" in
            *"$w"*) ;;
            *) printf '%s: its `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` step does not say `%s`\n' "$ADVANCE" "$w" ;;
          esac
        done
        # HARNESS-075: the self-test step names selftest-needed.sh before the
        # self-test. Named only in a LATER step is "after"; in no step, or only
        # in an earlier one, is "does not name" (AC-4: "in the same step").
        case "${ST[$ks]}" in
          *"$STEP_NEEDED"*) needed_before "${ST[$ks]}" "$ADVANCE" ;;
          *)
            first_step "$STEP_NEEDED"
            if [ "$K" != "-1" ] && [ "${SN[$K]}" -gt "${SN[$ks]}" ]; then
              printf '%s: names `bash scripts/selftest-needed.sh` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`\n' "$ADVANCE"
            else
              printf '%s: its step 2 does not name `bash scripts/selftest-needed.sh`\n' "$ADVANCE"
            fi
            ;;
        esac
        # HARNESS-095 (AC-2): the full run, and when, in the same step.
        full_option "${ST[$ks]}" "$ADVANCE"
      fi
      # HARNESS-068: the review step, after every existing check (C-4 order).
      first_step "$STEP_REVIEW"; kr=$K
      if [ "$kr" = "-1" ]; then
        printf '%s: its GATES → REVIEW steps do not name %s\n' "$ADVANCE" "$STEP_REVIEW"
      else
        if [ "$ks" != "-1" ]; then
          [ "${SN[$kr]}" -lt "${SN[$ks]}" ] || printf '%s: its GATES → REVIEW steps are out of order: %s is step %s, %s is step %s\n' \
            "$ADVANCE" "$STEP_REVIEW" "${SN[$kr]}" "$STEP_SELFTEST" "${SN[$ks]}"
        fi
        for w in "${REVIEW_WORDS[@]}"; do
          case "${ST[$kr]}" in
            *"$w"*) ;;
            *) printf '%s: its `diff-review` step does not say `%s`\n' "$ADVANCE" "$w" ;;
          esac
        done
      fi
    fi
  fi
  # complete-story: tools, bullet.
  if [ ! -f "$root/$COMPLETE" ]; then
    printf '%s: file is missing\n' "$COMPLETE"
  else
    load "$root/$COMPLETE"
    check_tools "$COMPLETE"
    gates_bullet
    if [ "$HAS_BULLET" = 0 ]; then
      printf '%s: has no `- **GATES → REVIEW` bullet\n' "$COMPLETE"
    else
      case "$R" in
        *"$STEP_SELFTEST"*) ;;
        *) printf '%s: its GATES → REVIEW bullet does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`\n' "$COMPLETE" ;;
      esac
      # HARNESS-068: the review, named before the first self-test (C-2).
      case "$R" in
        *"$BULLET_REVIEW"*)
          case "$R" in
            *"$STEP_SELFTEST"*)
              pr="${R%%"$BULLET_REVIEW"*}"; pt="${R%%"$STEP_SELFTEST"*}"
              [ "${#pr}" -lt "${#pt}" ] || printf '%s: its GATES → REVIEW bullet names `diff-review` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`\n' "$COMPLETE"
              ;;
          esac
          ;;
        *) printf '%s: its GATES → REVIEW bullet does not name `diff-review`\n' "$COMPLETE" ;;
      esac
      # HARNESS-075: selftest-needed.sh, named before the first self-test.
      # Judged only when the bullet names the self-test at all: without it the
      # "does not name `SELFTEST_JOBS=4 ...`" line above already reports it.
      case "$R" in
        *"$STEP_SELFTEST"*)
          case "$R" in
            *"$STEP_NEEDED"*) needed_before "$R" "$COMPLETE" ;;
            *) printf '%s: its GATES → REVIEW bullet does not name `bash scripts/selftest-needed.sh`\n' "$COMPLETE" ;;
          esac
          ;;
      esac
    fi
  fi
  # the diff-review skill: missing, frontmatter, needles, ponytail needles.
  if [ ! -f "$root/$SKILL" ]; then
    printf '%s: file is missing\n' "$SKILL"
  else
    load "$root/$SKILL"
    frontmatter_line "$SKILL_NAME" || printf '%s: has no `%s` line in its frontmatter\n' "$SKILL" "$SKILL_NAME"
    joined
    for w in "${SKILL_NEEDLES[@]}"; do
      case "$TXT" in
        *"$w"*) ;;
        *) printf '%s: does not say `%s`\n' "$SKILL" "$w" ;;
      esac
    done
    for w in "${PONYTAIL_NEEDLES[@]}"; do
      case "$TXT" in
        *"$w"*) printf "%s: carries ponytail's \`%s\`\n" "$SKILL" "$w" ;;
      esac
    done
  fi
  return 0
}

# --- a compliant fixture, by construction -------------------------------------
# Never copied from the real tree, which in RED is not compliant. The wording
# is nobody's contract; GREEN writes the real files (Contract C-6).

# HARNESS-095 adds the full-run pattern (which the real files already carry)
# and the `--changed` pattern; HARNESS-135 then the two attested runs (C-4),
# as the last two entries.
GOOD_TOOLS='allowed-tools: Bash(bash scripts/phase.sh:*), Bash(bash scripts/gates.sh:*), Bash(bash scripts/check-boundaries.sh:*), Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Bash(bash scripts/ci-local.sh:*), Bash(git:*), Read, Task, Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*), Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*), Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*)'
# NEW_TOOLS   The two HARNESS-095 entries, appended to the hand-written
# allowed-tools lines of the earlier cases so each keeps its exact verdict.
# HARNESS-135 appends its two (C-4) to both, for the same reason.
NEW_TOOLS=", $TOOL_FULL, $TOOL_CHANGED, $TOOL_RUN_GATES, $TOOL_RUN_SELFTEST"

# The review step (HARNESS-068), step 1. Its routing words sit on its
# continuation lines, so the compliant fixture proves continuation lines count
# for the review step too. It names neither the backticked self-test needle
# nor any of the self-test step's words or conditions, so it cannot satisfy
# them. HARNESS-101 (C-3): the dispatch is a fresh `lead-po` on the
# DIFF-REVIEW row, in the new words; route_problems reads its own fixtures.
RV="$(cat <<'EOF'
1. Review the change with the `diff-review` skill: a fresh `lead-po` dispatch
   on the DIFF-REVIEW row reads the
   diff and its callers, and its report goes into `## Diff review`. A Must fix
   finding is fixed, `bash scripts/gates.sh` runs again and these steps start
   over. Go on only once the report's last line is `Verdict: Ship.`.
EOF
)"

# with_review <steps>   RV, then <steps> (which number from 2).
with_review() { printf '%s\n%s' "$RV" "$1"; }

# The GATES -> REVIEW step list after the review. Step 2's words sit on its
# continuation lines, so the compliant fixture already proves continuation
# lines count. HARNESS-068 renumbered these from 1..5 to 2..6. HARNESS-072
# moved the needle to `SELFTEST_JOBS=4 bash scripts/selftest.sh` and added the
# fourth word, `other test runs`, on the last continuation line. HARNESS-075
# put `bash scripts/selftest-needed.sh` in front of the self-test and `skip`
# on a continuation line; `skip` appears nowhere else in the fixture.
# HARNESS-095 moved the run to the `--changed` span, added the header line and
# the full run with its three conditions, all inside step 2 with no blank line
# (a blank line ends a step). `every suite` appears twice on purpose: once in
# the `--changed` description BEFORE the full-run span, once as condition (a)
# after it; only the second may satisfy the condition. `cannot name the suite`
# is reflowed across a line break, so a condition read without squashing would
# miss it. R-1 adds the real step's closing sentence, "CI runs every suite on
# the PR either way", AFTER the full-run span and without backticks: it is the
# text that satisfied the bare needle when (a) was gone. AM-1 adds (c)'s route
# back, `bash scripts/phase.sh set $1 GATES`, after the full-run span too.
REST="$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh` — on `run` (a harness path changed),
   `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` — the suites the diff
   can break, every suite when a path cannot be placed, while the story is
   still at GATES; on skip, paste its line and go on. Run it detached; on a
   Windows host it is slow. Paste its last line and its header line
   `selftest: --changed — ...` into `## Notes`. When other test runs
   share the host it is slower, not wrong. The full
   `SELFTEST_JOBS=4 bash scripts/selftest.sh` runs instead when the header
   says `every suite`, when you cannot name
   the suite that exercises a changed script's caller, or when CI failed a
   suite the local run had not selected.
   That last is seen at REVIEW; `bash scripts/phase.sh set $1 GATES`
   brings you back here.
   CI runs every suite on the PR either way.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh` — the second script CI runs.
   Fix anything it reports.
6. Push and open the PR.
EOF
)"
GOOD_STEPS="$(with_review "$REST")"

GOOD_BULLET="$(cat <<'EOF'
- **GATES → REVIEW runs a `diff-review` of the change, then
  `bash scripts/selftest-needed.sh` decides whether
  `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`** runs, detached and alone, then sets
  the phase before committing.
EOF
)"

# CLAUSE   What `{{SELFTEST}}` becomes in a step written by write_advance: the
# `--changed` span, the header word and the full run with its three conditions,
# and none of the other STEP_WORDS, so a case that removes one of those still
# removes it. A bullet written by write_complete gets the bare span.
PH='{{SELFTEST}}'
CLAUSE="$STEP_SELFTEST (paste the header \`selftest: --changed — ...\`; the full $STEP_FULL instead when the header says \`every suite\`, when you cannot name the suite, or when CI failed a suite it had not selected, then \`bash scripts/phase.sh set \$1 GATES\` to come back)"

# The skill (HARNESS-068). Every C-3 needle appears exactly once, and no needle
# is a substring of another's occurrence, so removing one removes only it.
GOOD_SKILL="$(cat <<'EOF'
---
name: diff-review
description: Review a story's diff, and the code connected to it, before the PR opens.
---

# Diff review

Read the diff, then the callers of every changed function and what it calls.

Every finding needs a concrete case. No case, no finding.

Group findings as **Must fix:**, **Should fix:** and **Nice to have:**.
Number findings across all groups. Each finding has four parts:
**What this is:**, **Problem:**, **Fix:** and **If we skip it:**.

End with `Verdict: Ship.` or `Verdict: fix 1 and 2 first.`

A code finding is fixed in GATES, then `bash scripts/gates.sh` runs again. A
finding that needs a test is `bash scripts/phase.sh set <id> RED` with a
`## Regressions` entry. A wrong criterion is an `## Amendments` question.

The reviewer changes no file.
EOF
)"

# write_skill <dir> <content>
write_skill() {
  [ -d "$1/.claude/skills/diff-review" ] || mkdir -p "$1/.claude/skills/diff-review"
  printf '%s\n' "$2" > "$1/$SKILL"
}

# write_advance <dir> <tools-line> <steps> [<prose-after-steps>]
# `{{SELFTEST}}` in <steps> or <prose> becomes CLAUSE (HARNESS-095).
write_advance() {
  local s="${3//"$PH"/"$CLAUSE"}" p="${4:-}"
  p="${p//"$PH"/"$CLAUSE"}"
  [ -d "$1/.claude/commands" ] || mkdir -p "$1/.claude/commands"
  {
    printf -- '---\ndescription: Move one story forward\n%s\n---\n\nStory: $1\n\n' "$2"
    printf '%s Only when every required gate passes.\n\nThen, **in this order**:\n\n' "$PARA_START"
    printf '%s\n\n' "$s"
    [ -n "$p" ] && printf '%s\n\n' "$p"
    printf '**REVIEW → DONE.** Only once the PR is merged.\n'
  } > "$1/$ADVANCE"
}

# write_complete <dir> <tools-line> <bullet> [<tail>]
# `{{SELFTEST}}` in <bullet> or <tail> becomes the bare STEP_SELFTEST.
write_complete() {
  local b="${3//"$PH"/"$STEP_SELFTEST"}" t="${4:-}"
  t="${t//"$PH"/"$STEP_SELFTEST"}"
  [ -d "$1/.claude/commands" ] || mkdir -p "$1/.claude/commands"
  {
    printf -- '---\ndescription: Drive one story\n%s\n---\n\nStory: $1\n\n' "$2"
    printf -- '- **RED and GREEN each end with `bash scripts/gates.sh --fast`.**\n'
    printf '%s\n' "$b"
    printf -- '- **A return to RED ends with pasted red.**\n\n'
    [ -n "$t" ] && printf '%s\n' "$t"
    printf 'The end.\n'
  } > "$1/$COMPLETE"
}

compliant_fixture() { # <dir>
  write_advance "$1" "$GOOD_TOOLS" "$GOOD_STEPS"
  write_complete "$1" "$GOOD_TOOLS" "$GOOD_BULLET"
  write_skill "$1" "$GOOD_SKILL"
}

# fresh_case <name>   d := a new compliant fixture's path. Sets d rather than
# echoing it, and makes both directories with one mkdir, because on Windows
# each fork costs about a quarter of a second (HARNESS-068 measured it).
fresh_case() {
  d="$WORK/$1"
  [ -e "$d" ] && rm -rf "$d"
  mkdir -p "$d/.claude/commands" "$d/.claude/skills/diff-review"
  compliant_fixture "$d"
}

# Fault lines, as C-4 pins them.
A="$ADVANCE"; C="$COMPLETE"
no_tool()   { printf '%s: its allowed-tools do not permit `%s`' "$1" "$2"; }
no_step()   { printf '%s: its GATES → REVIEW steps do not name %s' "$ADVANCE" "$1"; }
disorder()  { printf '%s: its GATES → REVIEW steps are out of order: %s is step %s, %s is step %s' "$ADVANCE" "$1" "$2" "$3" "$4"; }
no_word()   { printf '%s: its `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` step does not say `%s`' "$ADVANCE" "$1"; }
NO_BULLET_NEEDLE="$C: its GATES → REVIEW bullet does not name \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`"
# HARNESS-095: the self-test step's own "does not name" line (Contract).
NO_CHANGED_STEP="$A: its step 2 does not name \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`"
# HARNESS-068 (C-4).
S="$SKILL"
no_rword()  { printf '%s: its `diff-review` step does not say `%s`' "$ADVANCE" "$1"; }
NO_BULLET_REVIEW="$C: its GATES → REVIEW bullet does not name \`diff-review\`"
BULLET_REVIEW_AFTER="$C: its GATES → REVIEW bullet names \`diff-review\` after \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`"
no_say()    { printf '%s: does not say `%s`' "$SKILL" "$1"; }
ponytail()  { printf "%s: carries ponytail's \`%s\`" "$SKILL" "$1"; }
NO_NAME="$S: has no \`name: diff-review\` line in its frontmatter"

# ---------------------------------------------------------------------------
describe "the real tree (AC-1 to AC-4)"

missing=""
for f in "$ADVANCE" "$COMPLETE"; do [ -f "$REPO_ROOT/$f" ] || missing="$missing $f"; done
assert_eq "both commands that reach REVIEW exist in this repository" "" "$missing"

assert_eq "the diff-review skill exists in this repository (HARNESS-068 AC-4)" \
  "" "$([ -f "$REPO_ROOT/$SKILL" ] || printf '%s' "$SKILL")"

assert_eq "procedure_problems over the real tree prints nothing: both commands permit selftest.sh and ci-local.sh, the diff-review step comes before the full self-test, which comes before the phase change, complete-story names the review before the self-test, and the diff-review skill carries its rules; and (HARNESS-075 AC-4) both commands permit selftest-needed.sh, step 2 names it before the self-test and says \`skip\`, and complete-story's bullet names it before the self-test; and (HARNESS-095) step 2 and the bullet name the \`--changed\` run, step 2 names the full run with its three conditions, the backticked \`every suite\` (R-1) and its route back \`bash scripts/phase.sh set \$1 GATES\` (AM-1) and the header line, and both commands permit the \`--changed\` pattern beside the full-run one; and (HARNESS-135 AC-3) both commands permit \`Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*)\` and \`Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*)\`" \
  "" "$(procedure_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "the fixture: compliant by construction"

fresh_case compliant
assert_eq "the compliant fixture is silent" "" "$(procedure_problems "$d")"

fresh_case spaced-entries
write_advance "$d" 'allowed-tools:Bash(bash scripts/selftest.sh:*) ,   Bash(bash scripts/ci-local.sh:*)  ,Read,Bash(bash scripts/selftest-needed.sh:*)  '"$NEW_TOOLS" "$GOOD_STEPS"
assert_eq "entries are trimmed: extra spaces around a comma, and none after the colon, still permit" \
  "" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-1: both commands permit both scripts in allowed-tools"

fresh_case tool-missing
write_advance "$d" 'allowed-tools: Bash(bash scripts/phase.sh:*), Bash(bash scripts/ci-local.sh:*), Bash(bash scripts/selftest-needed.sh:*), Read'"$NEW_TOOLS" "$GOOD_STEPS"
assert_eq "advance-story without the selftest.sh entry gives one line naming the file and the entry" \
  "$(no_tool "$A" "$TOOL_SELFTEST")" "$(procedure_problems "$d")"

fresh_case tool-no-star
write_complete "$d" 'allowed-tools: Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Bash(bash scripts/ci-local.sh), Read'"$NEW_TOOLS" "$GOOD_BULLET"
assert_eq "complete-story spelling the ci-local.sh entry without \`:*\` gives the same line" \
  "$(no_tool "$C" "$TOOL_CILOCAL")" "$(procedure_problems "$d")"

fresh_case tool-in-body
write_advance "$d" 'allowed-tools: Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Read'"$NEW_TOOLS" "$GOOD_STEPS" \
  'It may also run Bash(bash scripts/ci-local.sh:*) once the commit exists.'
assert_eq "an entry that appears only in the body, not the allowed-tools line, gives the same line" \
  "$(no_tool "$A" "$TOOL_CILOCAL")" "$(procedure_problems "$d")"

fresh_case tool-in-other-frontmatter-key
write_complete "$d" 'allowed-tools: Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Read'"$NEW_TOOLS"'
notes: Bash(bash scripts/ci-local.sh:*)' "$GOOD_BULLET"
assert_eq "an entry on another frontmatter key does not count" \
  "$(no_tool "$C" "$TOOL_CILOCAL")" "$(procedure_problems "$d")"

fresh_case tool-merged
write_advance "$d" 'allowed-tools: Bash(bash scripts/selftest.sh:*) Bash(bash scripts/ci-local.sh:*), Bash(bash scripts/selftest-needed.sh:*), Read'"$NEW_TOOLS" "$GOOD_STEPS"
assert_eq "an entry that only CONTAINS a needle is not equal to it: a missing comma loses both" \
  "$(no_tool "$A" "$TOOL_SELFTEST")
$(no_tool "$A" "$TOOL_CILOCAL")" "$(procedure_problems "$d")"

fresh_case tool-both-missing-both-files
write_advance "$d" 'allowed-tools: Read, Bash(bash scripts/selftest-needed.sh:*)'"$NEW_TOOLS" "$GOOD_STEPS"
write_complete "$d" 'allowed-tools: Read, Bash(bash scripts/selftest-needed.sh:*)'"$NEW_TOOLS" "$GOOD_BULLET"
assert_eq "both entries missing from both files gives four lines, advance-story first" \
  "$(no_tool "$A" "$TOOL_SELFTEST")
$(no_tool "$A" "$TOOL_CILOCAL")
$(no_tool "$C" "$TOOL_SELFTEST")
$(no_tool "$C" "$TOOL_CILOCAL")" "$(procedure_problems "$d")"

fresh_case no-allowed-tools
write_complete "$d" 'description2: nothing here' "$GOOD_BULLET"
assert_eq "a frontmatter with no allowed-tools line gives that line only, never the two \"do not permit\" lines" \
  "$C: has no \`allowed-tools:\` line in its frontmatter" "$(procedure_problems "$d")"

fresh_case no-frontmatter
{ printf '%s\n\n' "$GOOD_TOOLS"; printf '%s\n' "$GOOD_BULLET"; } > "$d/$COMPLETE"
assert_eq "an allowed-tools line with no frontmatter around it is not in a frontmatter" \
  "$C: has no \`allowed-tools:\` line in its frontmatter" "$(procedure_problems "$d")"

fresh_case allowed-tools-after-frontmatter
{ printf -- '---\ndescription: x\n---\n\n%s\n\n' "$GOOD_TOOLS"; printf '%s\n' "$GOOD_BULLET"; } > "$d/$COMPLETE"
assert_eq "an allowed-tools line after the frontmatter closes does not count" \
  "$C: has no \`allowed-tools:\` line in its frontmatter" "$(procedure_problems "$d")"

fresh_case advance-missing
rm -f "$d/$ADVANCE"
assert_eq "a missing command file gives only \`file is missing\`" \
  "$A: file is missing" "$(procedure_problems "$d")"

fresh_case complete-missing
rm -f "$d/$COMPLETE"
assert_eq "a missing complete-story gives only \`file is missing\`" \
  "$C: file is missing" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-2: the full self-test is a numbered step before the phase change, and check-boundaries after it"

fresh_case selftest-after-phase
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/phase.sh set $1 REVIEW`
3. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}}, detached, slow on Windows or beside other test runs; paste into `## Notes`.
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "the self-test step after the phase step gives one out-of-order line" \
  "$(disorder "$STEP_SELFTEST" 3 "$STEP_PHASE" 2)" "$(procedure_problems "$d")"

fresh_case selftest-in-prose
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
Run {{SELFTEST}} first, detached, slow on Windows or beside other test runs; see `## Notes`.

2. `bash scripts/phase.sh set $1 REVIEW`
3. Commit.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "the self-test named only in the paragraph's prose, in no numbered step, gives one \"do not name\" line" \
  "$NO_CHANGED_STEP" "$(procedure_problems "$d")"

fresh_case selftest-targeted
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `SELFTEST_JOBS=4 bash scripts/selftest.sh reporting` — detached, slow on Windows or beside other test runs; `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "a targeted \`SELFTEST_JOBS=4 bash scripts/selftest.sh reporting\` is not the full run: one \"do not name\" line" \
  "$NO_CHANGED_STEP" "$(procedure_problems "$d")"

fresh_case selftest-other-paragraph
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/phase.sh set $1 REVIEW`
3. Commit.
4. `bash scripts/check-boundaries.sh`

**REVIEW → DONE.** Before closing:

1. {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
EOF
)")"
assert_eq "the self-test step present only in the REVIEW → DONE paragraph gives one \"do not name\" line" \
  "$NO_CHANGED_STEP" "$(procedure_problems "$d")"

fresh_case boundaries-before-phase
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
3. `bash scripts/check-boundaries.sh`
4. `bash scripts/phase.sh set $1 REVIEW`
5. Commit.
EOF
)")"
assert_eq "the check-boundaries step moved before the phase step gives one out-of-order line" \
  "$(disorder "$STEP_PHASE" 4 "$STEP_BOUNDARIES" 3)" "$(procedure_problems "$d")"

fresh_case same-step
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}}, then `bash scripts/phase.sh set $1 REVIEW` —
   detached, slow on Windows or beside other test runs; paste into `## Notes`.
3. Commit.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "two needles in the same step count as out of order" \
  "$(disorder "$STEP_SELFTEST" 2 "$STEP_PHASE" 2)" "$(procedure_problems "$d")"

fresh_case first-step-wins
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/phase.sh set $1 REVIEW`
3. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
4. `bash scripts/check-boundaries.sh`
5. If that failed, `bash scripts/phase.sh set $1 REVIEW` again.
EOF
)")"
assert_eq "a needle in more than one step is judged by its FIRST step" \
  "$(disorder "$STEP_SELFTEST" 3 "$STEP_PHASE" 2)" "$(procedure_problems "$d")"

fresh_case phase-missing
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
3. Commit.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "the phase step missing gives its own \"do not name\" line, and the order check is suppressed" \
  "$(no_step "$STEP_PHASE")" "$(procedure_problems "$d")"

fresh_case boundaries-missing
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
EOF
)")"
assert_eq "the check-boundaries step missing gives its own \"do not name\" line" \
  "$(no_step "$STEP_BOUNDARIES")" "$(procedure_problems "$d")"

fresh_case continuation-counts
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. The whole harness self-test, every suite:
   `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit, then run
   `bash scripts/check-boundaries.sh`.
EOF
)")"
assert_eq "a needle on an indented continuation line is in that step" \
  "" "$(procedure_problems "$d")"

fresh_case indented-after-blank
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. The whole harness self-test, every suite.

   `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "an indented line after a blank line has left the step: the needle is in no step" \
  "$NO_CHANGED_STEP" "$(procedure_problems "$d")"

fresh_case star-line-ends-region
write_advance "$d" "$GOOD_TOOLS" "**Note.** The steps follow.

$GOOD_STEPS"
assert_eq "a line beginning \`**\` inside the paragraph ends it early, so the steps after it are not read" \
  "$NO_CHANGED_STEP
$(no_step "$STEP_PHASE")
$(no_step "$STEP_BOUNDARIES")
$(no_step "$STEP_REVIEW")" "$(procedure_problems "$d")"

fresh_case no-paragraph
{ printf -- '---\n%s\n---\n\n' "$GOOD_TOOLS"; printf '**GATES -> REVIEW.** ascii arrow.\n\n%s\n' "$GOOD_STEPS"; } > "$d/$ADVANCE"
assert_eq "advance-story with no \`**GATES → REVIEW.**\` paragraph gives that line only" \
  "$A: has no \`**GATES → REVIEW.**\` paragraph" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-3: the self-test step says detached, Windows and ## Notes"

for w in 'detached' 'Windows' '## Notes'; do
  fresh_case "word-$w"
  steps="${GOOD_STEPS//"$w"/elsewhere}"
  write_advance "$d" "$GOOD_TOOLS" "$steps" "Prose outside the steps says $w."
  assert_eq "\`$w\` missing from the self-test step but present elsewhere in the file gives one line naming it" \
    "$(no_word "$w")" "$(procedure_problems "$d")"
done

fresh_case words-in-next-step
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}}, slower beside other test runs.
3. `bash scripts/phase.sh set $1 REVIEW` — detached, slow on Windows; `## Notes`.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "the three words in a DIFFERENT step do not satisfy the self-test step" \
  "$(no_word detached)
$(no_word Windows)
$(no_word '## Notes')" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-4: complete-story's GATES → REVIEW bullet names the full self-test"

fresh_case bullet-without
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, sets the phase before committing**, then pushes.' \
  'Elsewhere: run {{SELFTEST}} at some point.'
assert_eq "the needle present elsewhere in the file but not in that bullet gives one line" \
  "$NO_BULLET_NEEDLE" "$(procedure_problems "$d")"

fresh_case bullet-targeted
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, then `SELFTEST_JOBS=4 bash scripts/selftest.sh procedure`.**'
assert_eq "a targeted run in the bullet is not the full self-test" \
  "$NO_BULLET_NEEDLE" "$(procedure_problems "$d")"

fresh_case bullet-after-blank
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, sets the phase before committing.**

  Then {{SELFTEST}}.'
assert_eq "the bullet ends at a blank line: the needle after it is not in the bullet" \
  "$NO_BULLET_NEEDLE" "$(procedure_problems "$d")"

fresh_case bullet-next-bullet
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, sets the phase before committing.**
- Then {{SELFTEST}}.'
assert_eq "the bullet ends at the next \`- \` line: the needle in the next bullet is not in it" \
  "$NO_BULLET_NEEDLE" "$(procedure_problems "$d")"

fresh_case no-bullet
write_complete "$d" "$GOOD_TOOLS" '- **REVIEW → DONE** merges.'
assert_eq "complete-story with no \`- **GATES → REVIEW\` bullet gives that line only" \
  "$C: has no \`- **GATES → REVIEW\` bullet" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-068 AC-1: the diff review is a numbered GATES → REVIEW step, before the self-test"

fresh_case review-after-selftest
write_advance "$d" "$GOOD_TOOLS" "$(cat <<EOF
1. \`bash scripts/selftest-needed.sh\`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into \`## Notes\`.
2. ${RV#1. }
3. \`bash scripts/phase.sh set \$1 REVIEW\`
4. Commit.
5. \`bash scripts/check-boundaries.sh\`
EOF
)"
assert_eq "the review step after the self-test step gives one out-of-order line naming both step numbers" \
  "$(disorder "$STEP_REVIEW" 2 "$STEP_SELFTEST" 1)" "$(procedure_problems "$d")"

fresh_case review-in-prose
write_advance "$d" "$GOOD_TOOLS" "Run the \`diff-review\` skill first: its report goes into \`## Diff review\`; a Must fix finding means \`bash scripts/gates.sh\` again; go on at \`Verdict: Ship.\`.

$REST"
assert_eq "the review named only in the paragraph's prose, in no numbered step, gives one \"do not name\" line" \
  "$(no_step "$STEP_REVIEW")" "$(procedure_problems "$d")"

fresh_case review-missing
write_advance "$d" "$GOOD_TOOLS" "$REST"
assert_eq "no review step at all gives one \"do not name\" line, and the review's order and word checks are suppressed" \
  "$(no_step "$STEP_REVIEW")" "$(procedure_problems "$d")"

fresh_case review-other-paragraph
write_advance "$d" "$GOOD_TOOLS" "$REST

**REVIEW → DONE.** Before closing:

$RV"
assert_eq "the review step present only in the REVIEW → DONE paragraph gives one \"do not name\" line" \
  "$(no_step "$STEP_REVIEW")" "$(procedure_problems "$d")"

fresh_case review-unquoted
steps="${GOOD_STEPS//"$STEP_REVIEW"/the diff-review skill}"
write_advance "$d" "$GOOD_TOOLS" "$steps"
assert_eq "a step naming the diff-review skill without the backticked needle does not name it" \
  "$(no_step "$STEP_REVIEW")" "$(procedure_problems "$d")"

fresh_case review-same-step-as-selftest
write_advance "$d" "$GOOD_TOOLS" "$(cat <<'EOF'
1. Run the `diff-review` skill, then `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached,
   slow on Windows or beside other test runs; `## Notes`. Report into `## Diff review`; a Must fix
   means `bash scripts/gates.sh` again; go on at `Verdict: Ship.`.
2. `bash scripts/phase.sh set $1 REVIEW`
3. Commit.
4. `bash scripts/check-boundaries.sh`
EOF
)"
assert_eq "the review and the self-test in the same step count as out of order" \
  "$(disorder "$STEP_REVIEW" 1 "$STEP_SELFTEST" 1)" "$(procedure_problems "$d")"

fresh_case review-without-selftest
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/phase.sh set $1 REVIEW`
3. Commit.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "with no self-test step the review's order check is suppressed: only the self-test's \"do not name\" line" \
  "$NO_CHANGED_STEP" "$(procedure_problems "$d")"

fresh_case review-lines-after-existing
write_advance "$d" "$GOOD_TOOLS" "${REST//detached/elsewhere}"
assert_eq "the existing checks print before the review line: the self-test word line, then the review's \"do not name\" line" \
  "$(no_word detached)
$(no_step "$STEP_REVIEW")" "$(procedure_problems "$d")"

fresh_case review-order-before-words
write_advance "$d" "$GOOD_TOOLS" "$(cat <<EOF
1. \`bash scripts/selftest-needed.sh\`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; paste into \`## Notes\`.
2. ${RV#1. }
3. \`bash scripts/phase.sh set \$1 REVIEW\`
4. Commit.
5. \`bash scripts/check-boundaries.sh\`
EOF
)"
steps="$(cat "$d/$ADVANCE")"
printf '%s\n' "${steps//Must fix/elsewhere}" > "$d/$ADVANCE"
assert_eq "the review's out-of-order line prints before its routing-word lines" \
  "$(disorder "$STEP_REVIEW" 2 "$STEP_SELFTEST" 1)
$(no_rword 'Must fix')" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-068 AC-2: the review step says how a finding routes"

for w in "${REVIEW_WORDS[@]}"; do
  fresh_case "rword-${w//[^a-zA-Z]/_}"
  steps="${GOOD_STEPS//"$w"/elsewhere}"
  write_advance "$d" "$GOOD_TOOLS" "$steps" "Prose outside the steps says $w."
  assert_eq "\`$w\` missing from the review step but present elsewhere in the file gives one line naming it" \
    "$(no_rword "$w")" "$(procedure_problems "$d")"
done

fresh_case rword-verdict-negated
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//Verdict: Ship./Verdict: fix 1 first.}"
assert_eq "the negated verdict \`Verdict: fix 1 first.\` does not satisfy \`Verdict: Ship.\`" \
  "$(no_rword 'Verdict: Ship.')" "$(procedure_problems "$d")"

fresh_case rword-verdict-no-stop
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//Verdict: Ship./Verdict: Ship}"
assert_eq "\`Verdict: Ship\` without its full stop does not satisfy the needle" \
  "$(no_rword 'Verdict: Ship.')" "$(procedure_problems "$d")"

fresh_case rwords-in-next-step
write_advance "$d" "$GOOD_TOOLS" "$(cat <<'EOF'
1. Review the change with the `diff-review` skill.
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows or beside other test runs; `## Notes`. Paste
   the review into `## Diff review`; a Must fix means `bash scripts/gates.sh`
   again; go on at `Verdict: Ship.`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)"
assert_eq "the four routing words in a DIFFERENT step do not satisfy the review step" \
  "$(no_rword '## Diff review')
$(no_rword 'Must fix')
$(no_rword 'bash scripts/gates.sh')
$(no_rword 'Verdict: Ship.')" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-068 AC-3: complete-story's bullet names the review before the self-test"

fresh_case bullet-no-review
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, then sets the phase.'
assert_eq "a bullet naming the self-test but not \`diff-review\` gives one \"does not name\" line" \
  "$NO_BULLET_REVIEW" "$(procedure_problems "$d")"

fresh_case bullet-review-after
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, then a `diff-review`.'
assert_eq "a bullet naming \`diff-review\` only after the self-test gives one \"names … after\" line" \
  "$BULLET_REVIEW_AFTER" "$(procedure_problems "$d")"

fresh_case bullet-review-after-next-line
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, then
  a `diff-review` on a continuation line.'
assert_eq "\`diff-review\` on a later line of the bullet, after the self-test, is still after it" \
  "$BULLET_REVIEW_AFTER" "$(procedure_problems "$d")"

fresh_case bullet-review-elsewhere
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, then sets the phase.' \
  'Elsewhere: run a `diff-review` at some point.'
assert_eq "\`diff-review\` present elsewhere in the file but not in that bullet gives one \"does not name\" line" \
  "$NO_BULLET_REVIEW" "$(procedure_problems "$d")"

fresh_case bullet-review-next-bullet
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, then sets the phase.
- Then a `diff-review`.'
assert_eq "\`diff-review\` in the next bullet is not in the GATES → REVIEW bullet" \
  "$NO_BULLET_REVIEW" "$(procedure_problems "$d")"

fresh_case bullet-review-unquoted
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a diff-review, then `bash scripts/selftest-needed.sh` and the full {{SELFTEST}}**.'
assert_eq "diff-review without its backticks is not the needle" \
  "$NO_BULLET_REVIEW" "$(procedure_problems "$d")"

fresh_case bullet-first-review-wins
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, then `bash scripts/selftest-needed.sh` and the full {{SELFTEST}}**, and a second `diff-review` of any fix.'
assert_eq "the FIRST \`diff-review\` is judged: before the self-test, a later mention does not matter" \
  "" "$(procedure_problems "$d")"

fresh_case bullet-first-selftest-wins
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, a `diff-review`, then {{SELFTEST}} again.'
assert_eq "the FIRST self-test is judged: a \`diff-review\` before only its second mention is still after" \
  "$BULLET_REVIEW_AFTER" "$(procedure_problems "$d")"

fresh_case bullet-neither
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW sets the phase before committing.**'
assert_eq "a bullet naming neither gives the self-test line, then the review line" \
  "$NO_BULLET_NEEDLE
$NO_BULLET_REVIEW" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-068 AC-4: the diff-review skill carries the review's rules"

fresh_case skill-missing
rm -f "$d/$SKILL"
assert_eq "a missing skill file gives only \`file is missing\`" \
  "$S: file is missing" "$(procedure_problems "$d")"

for w in "${SKILL_NEEDLES[@]}"; do
  fresh_case "skill-needle-${w//[^a-zA-Z]/_}"
  write_skill "$d" "${GOOD_SKILL//"$w"/elsewhere}"
  assert_eq "the skill without \`$w\` gives one \"does not say\" line naming it" \
    "$(no_say "$w")" "$(procedure_problems "$d")"
done

for w in "${PONYTAIL_NEEDLES[@]}"; do
  fresh_case "skill-ponytail-${w//[^a-zA-Z]/_}"
  write_skill "$d" "$GOOD_SKILL

$w is enough."
  assert_eq "the skill carrying \`$w\` gives one \"carries ponytail's\" line" \
    "$(ponytail "$w")" "$(procedure_problems "$d")"
done

fresh_case skill-no-name
write_skill "$d" "${GOOD_SKILL//"$SKILL_NAME"/title: diff-review}"
assert_eq "a frontmatter with no \`name: diff-review\` line gives that line only" \
  "$NO_NAME" "$(procedure_problems "$d")"

fresh_case skill-name-in-body
write_skill "$d" "${GOOD_SKILL//"$SKILL_NAME"/title: diff-review}

$SKILL_NAME"
assert_eq "\`name: diff-review\` in the body, not the frontmatter, does not count" \
  "$NO_NAME" "$(procedure_problems "$d")"

fresh_case skill-name-longer
write_skill "$d" "${GOOD_SKILL//"$SKILL_NAME"/name: diff-review-v2}"
assert_eq "a frontmatter line that only CONTAINS \`name: diff-review\` is not equal to it" \
  "$NO_NAME" "$(procedure_problems "$d")"

fresh_case skill-no-frontmatter
write_skill "$d" "${GOOD_SKILL//---/}"
assert_eq "a \`name: diff-review\` line with no frontmatter around it is not in a frontmatter" \
  "$NO_NAME" "$(procedure_problems "$d")"

fresh_case skill-crlf
write_skill "$d" "${GOOD_SKILL//$'\n'/$'\r\n'}"
assert_eq "a CRLF skill file reads the same as an LF one" \
  "" "$(procedure_problems "$d")"

fresh_case skill-order
s="${GOOD_SKILL//"$SKILL_NAME"/title: diff-review}"
s="${s//No case, no finding./elsewhere}"
write_skill "$d" "$s

one small test will do."
assert_eq "the skill's lines print in C-4 order: frontmatter, then needles, then ponytail needles" \
  "$NO_NAME
$(no_say 'No case, no finding.')
$(ponytail 'one small test')" "$(procedure_problems "$d")"

fresh_case all-three-files
rm -f "$d/$SKILL"
write_advance "$d" "$GOOD_TOOLS" "$REST"
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, the full {{SELFTEST}}**, then sets the phase.'
assert_eq "the three files are judged in order: advance-story, complete-story, then the skill" \
  "$(no_step "$STEP_REVIEW")
$NO_BULLET_REVIEW
$S: file is missing" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-072: the step runs the self-test at SELFTEST_JOBS=4. The expected
# lines in this block are the ACs' own text, written out literally rather than
# built from the helpers above, so a helper that drifted from the AC is caught.
OLD_SELFTEST='`bash scripts/selftest.sh`'

describe "HARNESS-072 AC-1: advance-story's step names \`SELFTEST_JOBS=4 bash scripts/selftest.sh\`"

fresh_case old-spelling-step
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/$OLD_SELFTEST}"
assert_eq "a step reading the old spelling \`bash scripts/selftest.sh\`, everything else compliant, gives exactly the AC-1 line" \
  '.claude/commands/advance-story.md: its step 2 does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

fresh_case other-value-step
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//SELFTEST_JOBS=4/SELFTEST_JOBS=1}"
assert_eq "a step running \`SELFTEST_JOBS=1 bash scripts/selftest.sh\` does not name the token: the value is part of it" \
  '.claude/commands/advance-story.md: its step 2 does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

fresh_case tool-pattern-unchanged
write_advance "$d" "${GOOD_TOOLS//"$TOOL_SELFTEST"/Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*)}" "$GOOD_STEPS"
assert_eq "the allowed-tools entry is still \`Bash(bash scripts/selftest.sh:*)\`: an entry carrying the variable does not permit it" \
  "$(no_tool "$A" 'Bash(bash scripts/selftest.sh:*)')" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-072 AC-2: complete-story's bullet names the same token, after \`diff-review\`"

fresh_case old-spelling-bullet
write_complete "$d" "$GOOD_TOOLS" "${GOOD_BULLET//"$STEP_SELFTEST"/$OLD_SELFTEST}"
assert_eq "a bullet reading \`the full \`bash scripts/selftest.sh\`\` (old spelling) gives exactly the AC-2 line" \
  '.claude/commands/complete-story.md: its GATES → REVIEW bullet does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

fresh_case other-value-bullet
write_complete "$d" "$GOOD_TOOLS" "${GOOD_BULLET//SELFTEST_JOBS=4/SELFTEST_JOBS=1}"
assert_eq "a bullet running \`SELFTEST_JOBS=1 bash scripts/selftest.sh\` does not name the token" \
  '.claude/commands/complete-story.md: its GATES → REVIEW bullet does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-072 AC-3: the self-test step says \`other test runs\`"

fresh_case word-other-test-runs
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//other test runs/elsewhere}" \
  "Prose outside the steps says other test runs."
assert_eq "\`other test runs\` missing from the self-test step but present elsewhere in the file gives exactly the AC-3 line" \
  '.claude/commands/advance-story.md: its `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` step does not say `other test runs`' \
  "$(procedure_problems "$d")"

fresh_case other-test-runs-in-next-step
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow on Windows; `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW` — slower while other test runs share the host.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "\`other test runs\` in a DIFFERENT step does not satisfy the self-test step" \
  '.claude/commands/advance-story.md: its `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` step does not say `other test runs`' \
  "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-072 AC-4: a single suite under the new spelling is not the full run"

fresh_case targeted-new-spelling
targeted='`SELFTEST_JOBS=4 bash scripts/selftest.sh reporting`'
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/$targeted}"
assert_eq "a step naming \`SELFTEST_JOBS=4 bash scripts/selftest.sh reporting\`, everything else compliant, gives exactly one \"do not name\" line" \
  '.claude/commands/advance-story.md: its step 2 does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-075: `bash scripts/selftest-needed.sh` decides whether step 2 runs the
# self-test. As in the HARNESS-072 block, every expected line is the
# Contract's own text written out literally, not built from a helper.
NEEDED_NO_STEP='.claude/commands/advance-story.md: its step 2 does not name `bash scripts/selftest-needed.sh`'
NEEDED_AFTER_A='.claude/commands/advance-story.md: names `bash scripts/selftest-needed.sh` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
NEEDED_AFTER_C='.claude/commands/complete-story.md: names `bash scripts/selftest-needed.sh` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
NEEDED_NO_BULLET='.claude/commands/complete-story.md: its GATES → REVIEW bullet does not name `bash scripts/selftest-needed.sh`'
LACKS_A='.claude/commands/advance-story.md: allowed-tools lacks `Bash(bash scripts/selftest-needed.sh:*)`'
LACKS_C='.claude/commands/complete-story.md: allowed-tools lacks `Bash(bash scripts/selftest-needed.sh:*)`'
NO_SKIP='.claude/commands/advance-story.md: its `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` step does not say `skip`'

describe "HARNESS-075 AC-4: step 2 names \`bash scripts/selftest-needed.sh\` before the self-test"

fresh_case needed-missing
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_NEEDED"/the check}"
assert_eq "control: a step 2 that runs the self-test with no selftest-needed call, everything else compliant, gives exactly one \"does not name\" line" \
  "$NEEDED_NO_STEP" "$(procedure_problems "$d")"

fresh_case needed-later-step
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. {{SELFTEST}} — detached, slow on Windows or beside other test runs; on skip, paste into `## Notes`.
3. `bash scripts/selftest-needed.sh`, to see whether that was needed.
4. `bash scripts/phase.sh set $1 REVIEW`
5. Commit.
6. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "control: selftest-needed.sh named in a LATER step than the self-test gives exactly one \"names … after\" line" \
  "$NEEDED_AFTER_A" "$(procedure_problems "$d")"

fresh_case needed-after-same-step
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. {{SELFTEST}} — detached, slow on Windows or beside other test runs; then
   `bash scripts/selftest-needed.sh`; on skip, paste into `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "selftest-needed.sh after the self-test within the same step (on a continuation line) gives exactly one \"names … after\" line" \
  "$NEEDED_AFTER_A" "$(procedure_problems "$d")"

fresh_case needed-earlier-step
write_advance "$d" "$GOOD_TOOLS" "$(cat <<'EOF'
1. Review the change with the `diff-review` skill, then run `bash scripts/selftest-needed.sh`: a fresh dispatch reads the
   diff and its callers, and its report goes into `## Diff review`. A Must fix
   finding is fixed, `bash scripts/gates.sh` runs again and these steps start
   over. Go on only once the report's last line is `Verdict: Ship.`.
2. {{SELFTEST}} — detached, slow on Windows or beside other test runs; on skip, paste into `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)"
assert_eq "selftest-needed.sh named only in an EARLIER step is not in the self-test's step: one \"does not name\" line" \
  "$NEEDED_NO_STEP" "$(procedure_problems "$d")"

fresh_case needed-in-prose
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_NEEDED"/the check}" \
  "Prose outside the steps says to run $STEP_NEEDED first."
assert_eq "selftest-needed.sh named only in prose after the steps gives one \"does not name\" line" \
  "$NEEDED_NO_STEP" "$(procedure_problems "$d")"

fresh_case needed-unquoted
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_NEEDED"/bash scripts/selftest-needed.sh}"
assert_eq "selftest-needed.sh without its backticks is not the needle: one \"does not name\" line" \
  "$NEEDED_NO_STEP" "$(procedure_problems "$d")"

fresh_case needed-other-script
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_NEEDED"/\`bash scripts/selftest-needed.sh origin/main\`}"
assert_eq "\`bash scripts/selftest-needed.sh origin/main\` is not the bare call the needle names: one \"does not name\" line" \
  "$NEEDED_NO_STEP" "$(procedure_problems "$d")"

fresh_case needed-first-wins
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`; unless it says skip, {{SELFTEST}} — detached, slow
   on Windows or beside other test runs; paste into `## Notes`. Then `bash scripts/selftest-needed.sh` again.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "the FIRST selftest-needed.sh in the step is judged: before the self-test, a later mention does not matter" \
  "" "$(procedure_problems "$d")"

describe "HARNESS-075 AC-4: step 2 says \`skip\` is pasted into \`## Notes\`"

fresh_case word-skip
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//skip/elsewhere}" "Prose outside the steps says skip."
assert_eq "\`skip\` missing from the self-test step but present elsewhere in the file gives exactly one \"does not say\" line" \
  "$NO_SKIP" "$(procedure_problems "$d")"

fresh_case skip-in-next-step
write_advance "$d" "$GOOD_TOOLS" "$(with_review "$(cat <<'EOF'
2. `bash scripts/selftest-needed.sh`, then {{SELFTEST}} — detached, slow on Windows or beside other test runs; `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW` — after a skip too.
4. `bash scripts/check-boundaries.sh`
EOF
)")"
assert_eq "\`skip\` in a DIFFERENT step does not satisfy the self-test step" \
  "$NO_SKIP" "$(procedure_problems "$d")"

describe "HARNESS-075 AC-4: both commands' allowed-tools carry \`Bash(bash scripts/selftest-needed.sh:*)\`"

fresh_case needed-tool-advance
write_advance "$d" "${GOOD_TOOLS//", $TOOL_NEEDED"/}" "$GOOD_STEPS"
assert_eq "control: advance-story's allowed-tools without the entry gives exactly one line naming the file and the entry" \
  "$LACKS_A" "$(procedure_problems "$d")"

fresh_case needed-tool-complete
write_complete "$d" "${GOOD_TOOLS//", $TOOL_NEEDED"/}" "$GOOD_BULLET"
assert_eq "control: complete-story's allowed-tools without the entry gives exactly one line naming the file and the entry" \
  "$LACKS_C" "$(procedure_problems "$d")"

fresh_case needed-tool-no-star
write_advance "$d" "${GOOD_TOOLS//"$TOOL_NEEDED"/Bash(bash scripts/selftest-needed.sh)}" "$GOOD_STEPS"
assert_eq "the entry spelled without \`:*\` does not count" \
  "$LACKS_A" "$(procedure_problems "$d")"

fresh_case needed-tool-in-body
write_complete "$d" "${GOOD_TOOLS//", $TOOL_NEEDED"/}" "$GOOD_BULLET" \
  "It may also run $TOOL_NEEDED."
assert_eq "the entry only in the body, not the allowed-tools line, does not count" \
  "$LACKS_C" "$(procedure_problems "$d")"

fresh_case needed-tool-lines-after-existing
write_advance "$d" 'allowed-tools: Read'"$NEW_TOOLS" "$GOOD_STEPS"
assert_eq "the lacks line prints after the two existing \"do not permit\" lines" \
  "$(no_tool "$A" "$TOOL_SELFTEST")
$(no_tool "$A" "$TOOL_CILOCAL")
$LACKS_A" "$(procedure_problems "$d")"

describe "HARNESS-075 AC-4: complete-story's bullet names \`bash scripts/selftest-needed.sh\` before the full self-test"

fresh_case needed-bullet-missing
write_complete "$d" "$GOOD_TOOLS" "${GOOD_BULLET//"$STEP_NEEDED"/a check}"
assert_eq "a bullet naming the self-test but not selftest-needed.sh gives exactly one \"does not name\" line" \
  "$NEEDED_NO_BULLET" "$(procedure_problems "$d")"

fresh_case needed-bullet-after
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, the full {{SELFTEST}}**, then
  `bash scripts/selftest-needed.sh` to see whether it was needed.'
assert_eq "a bullet naming selftest-needed.sh only after the self-test gives exactly one \"names … after\" line" \
  "$NEEDED_AFTER_C" "$(procedure_problems "$d")"

fresh_case needed-bullet-elsewhere
write_complete "$d" "$GOOD_TOOLS" "${GOOD_BULLET//"$STEP_NEEDED"/a check}" \
  "Elsewhere: run $STEP_NEEDED at some point."
assert_eq "selftest-needed.sh present elsewhere in the file but not in that bullet gives one \"does not name\" line" \
  "$NEEDED_NO_BULLET" "$(procedure_problems "$d")"

fresh_case needed-bullet-no-selftest
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, sets the phase before committing.**'
assert_eq "a bullet with no self-test at all gives only the existing self-test line: the selftest-needed check is about the self-test clause" \
  "$NO_BULLET_NEEDLE" "$(procedure_problems "$d")"

describe "HARNESS-075 AC-4: the lines a tree WITHOUT this story's edits prints, in order"

fresh_case needed-all-absent
write_advance "$d" "${GOOD_TOOLS//", $TOOL_NEEDED"/}" "$(s="${GOOD_STEPS//"$STEP_NEEDED"/the check}"; printf '%s' "${s//skip/elsewhere}")"
write_complete "$d" "${GOOD_TOOLS//", $TOOL_NEEDED"/}" "${GOOD_BULLET//"$STEP_NEEDED"/a check}"
assert_eq "no entry, no call, no \`skip\` in either command gives five lines: advance-story's lacks, skip and step-2 lines, then complete-story's lacks and bullet lines" \
  "$LACKS_A
$NO_SKIP
$NEEDED_NO_STEP
$LACKS_C
$NEEDED_NO_BULLET" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-095: step 2 runs `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`
# and keeps the full run as an option with three conditions. As in the
# HARNESS-072 and -075 blocks, every expected line is the Contract's own text
# written out literally, not built from a helper.
CH_NO_STEP='.claude/commands/advance-story.md: its step 2 does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
CH_NO_BULLET='.claude/commands/complete-story.md: its GATES → REVIEW bullet does not name `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`'
CH_NO_FULL='.claude/commands/advance-story.md: its step 2 does not name the full run `SELFTEST_JOBS=4 bash scripts/selftest.sh` as an option'
CH_WHEN_A='.claude/commands/advance-story.md: its full-run option does not say when: `every suite`'
CH_WHEN_B='.claude/commands/advance-story.md: its full-run option does not say when: `cannot name the suite`'
CH_WHEN_C='.claude/commands/advance-story.md: its full-run option does not say when: `had not selected`'
CH_NO_HEADER='.claude/commands/advance-story.md: its `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` step does not say `selftest: --changed —`'
CH_LACKS_A='.claude/commands/advance-story.md: allowed-tools lacks `Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*)`'
CH_LACKS_C='.claude/commands/complete-story.md: allowed-tools lacks `Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*)`'
FULL_LACKS_A='.claude/commands/advance-story.md: allowed-tools lacks `Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*)`'
FULL_LACKS_C='.claude/commands/complete-story.md: allowed-tools lacks `Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*)`'

describe "HARNESS-095 AC-4: the full-run spelling does not name the \`--changed\` command"

fresh_case changed-regressed-step
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/$STEP_FULL}"
assert_eq "control: the compliant step with its run regressed to the full-run spelling (\`--changed\` absent), everything else compliant, gives exactly one line naming the file and the \`--changed\` command" \
  "$CH_NO_STEP" "$(procedure_problems "$d")"

fresh_case changed-regressed-bullet
write_complete "$d" "$GOOD_TOOLS" "${GOOD_BULLET//"$STEP_SELFTEST"/$STEP_FULL}"
assert_eq "control: the compliant bullet with its run regressed to the full-run spelling gives exactly one line naming the file and the \`--changed\` command" \
  "$CH_NO_BULLET" "$(procedure_problems "$d")"

fresh_case changed-unclosed
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/\`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed origin/main\`}"
assert_eq "\`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed origin/main\` is not the span: the needle ends at its closing backtick" \
  "$CH_NO_STEP" "$(procedure_problems "$d")"

fresh_case changed-only-in-attest
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/\`bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\`}"
assert_eq "the \`--changed\` command only inside an \`attest.sh --\` span is not the step naming it: the needle begins at its opening backtick" \
  "$CH_NO_STEP" "$(procedure_problems "$d")"

fresh_case changed-in-prose
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/$STEP_FULL}" "Prose outside the steps runs $STEP_SELFTEST."
assert_eq "the \`--changed\` command only in prose after the steps gives the one \"does not name\" line" \
  "$CH_NO_STEP" "$(procedure_problems "$d")"

fresh_case changed-in-later-step
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_SELFTEST"/$STEP_FULL}
7. Afterwards, $STEP_SELFTEST."
assert_eq "the \`--changed\` command only in a step after the phase change is out of order, not missing; selftest-needed.sh (named only in an earlier step), the words and the full run are judged against THAT step" \
  ".claude/commands/advance-story.md: its GATES → REVIEW steps are out of order: \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` is step 7, \`bash scripts/phase.sh set \$1 REVIEW\` is step 3
.claude/commands/advance-story.md: its \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` step does not say \`detached\`
.claude/commands/advance-story.md: its \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` step does not say \`Windows\`
.claude/commands/advance-story.md: its \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` step does not say \`## Notes\`
.claude/commands/advance-story.md: its \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` step does not say \`other test runs\`
.claude/commands/advance-story.md: its \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` step does not say \`skip\`
.claude/commands/advance-story.md: its \`SELFTEST_JOBS=4 bash scripts/selftest.sh --changed\` step does not say \`selftest: --changed —\`
.claude/commands/advance-story.md: its step 2 does not name \`bash scripts/selftest-needed.sh\`
$CH_NO_FULL" "$(procedure_problems "$d")"

describe "HARNESS-095 AC-1: step 2 says the \`--changed\` header goes into \`## Notes\`"

fresh_case changed-no-header
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//selftest: --changed —/the header}" "Prose outside the steps says selftest: --changed — ..."
assert_eq "control: the header line missing from the step but present elsewhere in the file gives exactly one \"does not say\" line" \
  "$CH_NO_HEADER" "$(procedure_problems "$d")"

fresh_case changed-header-no-dash
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//selftest: --changed —/selftest: --changed}"
assert_eq "\`selftest: --changed\` without the em dash the header really prints is not the header" \
  "$CH_NO_HEADER" "$(procedure_problems "$d")"

describe "HARNESS-095 AC-2: step 2 names the full run as an option, and says when"

fresh_case full-missing
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_FULL"/the full self-test}"
assert_eq "control: a step that names no full-run option gives exactly the one \"full run\" line, and its conditions are not judged" \
  "$CH_NO_FULL" "$(procedure_problems "$d")"

fresh_case full-other-step
write_advance "$d" "$GOOD_TOOLS" "$(s="${GOOD_STEPS//"$STEP_FULL"/the full self-test}"; printf '%s\n7. If in doubt, %s when the header says every suite, when you cannot name the suite, or for a suite it had not selected.' "$s" "$STEP_FULL")"
assert_eq "the full run and its conditions in a DIFFERENT step do not satisfy step 2" \
  "$CH_NO_FULL" "$(procedure_problems "$d")"

fresh_case full-in-prose
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_FULL"/the full self-test}" \
  "Prose outside the steps: run $STEP_FULL when the header says every suite, when you cannot name the suite, or for a suite it had not selected."
assert_eq "the full run and its conditions only in prose after the steps do not satisfy step 2" \
  "$CH_NO_FULL" "$(procedure_problems "$d")"

fresh_case full-targeted
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_FULL"/\`SELFTEST_JOBS=4 bash scripts/selftest.sh procedure\`}"
assert_eq "a targeted \`SELFTEST_JOBS=4 bash scripts/selftest.sh procedure\` is not the full run" \
  "$CH_NO_FULL" "$(procedure_problems "$d")"

fresh_case full-no-condition
s="${GOOD_STEPS//"$STEP_FULL runs instead when the header"/$STEP_FULL is always available.}"
s="${s//"says \`every suite\`, when you cannot name"/That is all.}"
s="${s//"the suite that exercises a changed script's caller, or when CI failed a"/Nothing else.}"
s="${s//"suite the local run had not selected."/End.}"
write_advance "$d" "$GOOD_TOOLS" "$s"
assert_eq "control: a step naming the full run with NO condition gives exactly three lines, one per condition, in order" \
  "$CH_WHEN_A
$CH_WHEN_B
$CH_WHEN_C" "$(procedure_problems "$d")"

fresh_case full-reworded
s="${GOOD_STEPS//"says \`every suite\`, when you cannot name"/selects all of them, when you do not know}"
s="${s//"the suite that exercises a changed script's caller, or when CI failed a"/which suite covers a caller, or when CI failed a}"
s="${s//"suite the local run had not selected."/suite the local run skipped.}"
write_advance "$d" "$GOOD_TOOLS" "$s"
assert_eq "control: the three conditions reworded away give exactly three lines" \
  "$CH_WHEN_A
$CH_WHEN_B
$CH_WHEN_C" "$(procedure_problems "$d")"

i=0
for c in "${FULL_WHEN[@]}"; do
  i=$((i + 1))
  fresh_case "full-without-$i"
  # Unwrap `cannot name the suite` first, so removing the needle removes it.
  s="${GOOD_STEPS//$'\n'"   the suite that"/ the suite that}"
  write_advance "$d" "$GOOD_TOOLS" "${s//"$c"/elsewhere}" "Prose outside the steps says $c."
  case $i in 1) want="$CH_WHEN_A" ;; 2) want="$CH_WHEN_B" ;; *) want="$CH_WHEN_C" ;; esac
  assert_eq "the full-run option without \`$c\`, present elsewhere in the file, gives exactly one line naming it" \
    "$want" "$(procedure_problems "$d")"
done

fresh_case full-every-suite-before-only
s="${GOOD_STEPS//"says \`every suite\`, when"/says so, when}"
write_advance "$d" "$GOOD_TOOLS" "$s"
assert_eq "\`every suite\` only BEFORE the full-run span (in the \`--changed\` description) does not say when to take the full run: one line" \
  "$CH_WHEN_A" "$(procedure_problems "$d")"

CH_BACK='.claude/commands/advance-story.md: its full-run option does not say how to get back: `bash scripts/phase.sh set $1 GATES`'

describe "HARNESS-095 R-1: condition (a) is the backticked \`every suite\`, not the closing sentence's bare words"

fresh_case full-every-suite-only-in-closing
s="${GOOD_STEPS//"says \`every suite\`, when"/selects all of them, when}"
assert_eq "precondition: the reworded step still carries the bare closing sentence after the full-run span" \
  "kept" "$(case "${s#*"$STEP_FULL"}" in *"CI runs every suite on the PR either way."*) printf kept ;; esac)"
write_advance "$d" "$GOOD_TOOLS" "$s"
assert_eq "control (R-1, the defect): condition (a) reworded away, \"CI runs every suite on the PR either way\" kept after the full-run span, gives exactly the (a) line" \
  "$CH_WHEN_A" "$(procedure_problems "$d")"

describe "HARNESS-095 AM-1: the full-run option says how to get back to this step"

fresh_case full-no-route-back
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_BACK"/the phase command}" "Prose outside the steps: $STEP_BACK."
assert_eq "control (AM-1): the full-run option without \`bash scripts/phase.sh set \$1 GATES\`, present elsewhere in the file, gives exactly the one \"how to get back\" line" \
  "$CH_BACK" "$(procedure_problems "$d")"

fresh_case full-route-back-before-only
s="${GOOD_STEPS//"$STEP_BACK"/the phase command}"
s="${s//"can break, every suite when"/can break (from REVIEW, $STEP_BACK), every suite when}"
write_advance "$d" "$GOOD_TOOLS" "$s"
assert_eq "\`bash scripts/phase.sh set \$1 GATES\` only BEFORE the full-run span is not the full-run option's route back: one line" \
  "$CH_BACK" "$(procedure_problems "$d")"

fresh_case full-route-back-expanded
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_BACK"/\`bash scripts/phase.sh set HARNESS-095 GATES\`}"
assert_eq "an expanded id (\`bash scripts/phase.sh set HARNESS-095 GATES\`) is not the literal \`\$1\` span: one line" \
  "$CH_BACK" "$(procedure_problems "$d")"

fresh_case full-condition-next-step
s="${GOOD_STEPS//"suite the local run had not selected."/suite the local run skipped.}"
s="${s//"3. \`bash scripts/phase.sh set \$1 REVIEW\`"/3. \`bash scripts/phase.sh set \$1 REVIEW\` once you have run any suite the run had not selected}"
write_advance "$d" "$GOOD_TOOLS" "$s"
assert_eq "a condition in the NEXT step is not in the full-run option: one line" \
  "$CH_WHEN_C" "$(procedure_problems "$d")"

fresh_case full-condition-wrapped
assert_eq "the compliant fixture reflows \`cannot name the suite\` across a line break, and it still counts: silent" \
  "" "$(procedure_problems "$d")"

describe "HARNESS-095 AC-3: both commands' allowed-tools carry the \`--changed\` pattern beside the full-run one"

fresh_case changed-tool-advance
write_advance "$d" "${GOOD_TOOLS//", $TOOL_CHANGED"/}" "$GOOD_STEPS"
assert_eq "control: advance-story's allowed-tools without the \`--changed\` entry gives exactly one line" \
  "$CH_LACKS_A" "$(procedure_problems "$d")"

fresh_case changed-tool-complete
write_complete "$d" "${GOOD_TOOLS//", $TOOL_CHANGED"/}" "$GOOD_BULLET"
assert_eq "control: complete-story's allowed-tools without the \`--changed\` entry gives exactly one line" \
  "$CH_LACKS_C" "$(procedure_problems "$d")"

fresh_case changed-tool-no-star
write_advance "$d" "${GOOD_TOOLS//"$TOOL_CHANGED"/Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed)}" "$GOOD_STEPS"
assert_eq "the \`--changed\` entry spelled without \`:*\` does not count" \
  "$CH_LACKS_A" "$(procedure_problems "$d")"

fresh_case changed-tool-in-body
write_complete "$d" "${GOOD_TOOLS//", $TOOL_CHANGED"/}" "$GOOD_BULLET" "It may also run $TOOL_CHANGED."
assert_eq "the \`--changed\` entry only in the body does not count" \
  "$CH_LACKS_C" "$(procedure_problems "$d")"

fresh_case full-tool-advance
write_advance "$d" "${GOOD_TOOLS//", $TOOL_FULL"/}" "$GOOD_STEPS"
assert_eq "the full-run entry stays: advance-story without it gives exactly one line" \
  "$FULL_LACKS_A" "$(procedure_problems "$d")"

fresh_case full-tool-complete
write_complete "$d" "${GOOD_TOOLS//", $TOOL_FULL"/}" "$GOOD_BULLET"
assert_eq "the full-run entry stays: complete-story without it gives exactly one line" \
  "$FULL_LACKS_C" "$(procedure_problems "$d")"

fresh_case changed-tool-replaces-full
write_advance "$d" "${GOOD_TOOLS//", $TOOL_FULL"/}" "$GOOD_STEPS"
write_complete "$d" "${GOOD_TOOLS//", $TOOL_FULL"/}" "$GOOD_BULLET"
assert_eq "the \`--changed\` entry REPLACING the full-run one, in both commands, gives the two full-run lines" \
  "$FULL_LACKS_A
$FULL_LACKS_C" "$(procedure_problems "$d")"

describe "HARNESS-095 AC-3: complete-story's bullet keeps \`diff-review\` and \`selftest-needed.sh\` before the \`--changed\` run"

fresh_case changed-bullet-review-after
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs `bash scripts/selftest-needed.sh`, then `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`**, then a `diff-review`.'
assert_eq "\`diff-review\` after the \`--changed\` run gives exactly one \"names … after\" line" \
  '.claude/commands/complete-story.md: its GATES → REVIEW bullet names `diff-review` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

fresh_case changed-bullet-needed-after
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs a `diff-review`, then `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`**, then
  `bash scripts/selftest-needed.sh` to see whether it was needed.'
assert_eq "\`selftest-needed.sh\` after the \`--changed\` run gives exactly one \"names … after\" line" \
  '.claude/commands/complete-story.md: names `bash scripts/selftest-needed.sh` after `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`' \
  "$(procedure_problems "$d")"

fresh_case changed-bullet-full-before
write_complete "$d" "$GOOD_TOOLS" '- **GATES → REVIEW runs the full `SELFTEST_JOBS=4 bash scripts/selftest.sh` if in doubt, a `diff-review`, then `bash scripts/selftest-needed.sh` decides whether `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`** runs.'
assert_eq "a full-run mention before \`diff-review\` is not the \`--changed\` run: the order is judged against the \`--changed\` span, silent" \
  "" "$(procedure_problems "$d")"

describe "HARNESS-095 AC-4: the lines the tree WITHOUT this story's edits prints, in order"

fresh_case changed-all-absent
write_advance "$d" "${GOOD_TOOLS//", $TOOL_CHANGED"/}" "$(cat <<'EOF'
1. Review the change with the `diff-review` skill: a fresh dispatch reads the
   diff and its callers, and its report goes into `## Diff review`. A Must fix
   finding is fixed, `bash scripts/gates.sh` runs again and these steps start
   over. Go on only once the report's last line is `Verdict: Ship.`.
2. `bash scripts/selftest-needed.sh` — on `run`,
   `SELFTEST_JOBS=4 bash scripts/selftest.sh` — the whole harness self-test,
   every suite; on skip, paste its line. Dispatch it detached and alone on a
   Windows host, slower when other test runs share it, and check it with
   `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh`;
   paste `exit:`, `last:` and `duration:` into `## Notes`.
3. `bash scripts/phase.sh set $1 REVIEW`
4. Commit.
5. `bash scripts/check-boundaries.sh`
EOF
)"
write_complete "$d" "${GOOD_TOOLS//", $TOOL_CHANGED"/}" '- **GATES → REVIEW runs a `diff-review`, then `bash scripts/selftest-needed.sh` decides whether the full
  `SELFTEST_JOBS=4 bash scripts/selftest.sh` runs**, detached and alone.'
assert_eq "the HARNESS-094 text (full run only, no \`--changed\` entry) gives four lines: advance-story's lacks and step-2 lines, then complete-story's lacks and bullet lines" \
  "$CH_LACKS_A
$CH_NO_STEP
$CH_LACKS_C
$CH_NO_BULLET" "$(procedure_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-135 AC-3 (Contract C-4, C-6 S-6): the orchestrator runs the full
# gates and the self-test itself, so both commands pre-approve exactly those
# two attested runs, each a whole entry naming one command. Neither is the
# prefix entry `Bash(bash scripts/attest.sh:*)` that HARNESS-084 A-1 removed;
# attest.test.sh still refuses that one beside them (check_attest_tool). The
# expected lines are the Contract's text written out literally.
RUN_LACKS_GA='.claude/commands/advance-story.md: allowed-tools lacks `Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*)`'
RUN_LACKS_SA='.claude/commands/advance-story.md: allowed-tools lacks `Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*)`'
RUN_LACKS_GC='.claude/commands/complete-story.md: allowed-tools lacks `Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*)`'
RUN_LACKS_SC='.claude/commands/complete-story.md: allowed-tools lacks `Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*)`'
# The allowed-tools line both commands carry at release 154 (main at 196bacf),
# VERBATIM: the "today" control. Never refreshed from the tree.
R154_TOOLS_A='allowed-tools: Bash(bash scripts/phase.sh:*), Bash(bash scripts/gates.sh:*), Bash(bash scripts/attest.sh check:*), Bash(bash scripts/check-boundaries.sh:*), Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*), Bash(bash scripts/ci-local.sh:*), Bash(bash scripts/task.sh:*), Bash(bash scripts/story.sh:*), Bash(bash scripts/run-status.sh:*), Bash(git:*), Read, Grep, Glob, Edit, Write, Task'
R154_TOOLS_C="$R154_TOOLS_A"

describe "HARNESS-135 AC-3: both commands' allowed-tools carry the two attested runs, each a whole entry"

fresh_case run-tools-gates-advance
write_advance "$d" "${GOOD_TOOLS//", $TOOL_RUN_GATES"/}" "$GOOD_STEPS"
assert_eq "control: advance-story without the attested full-gates entry gives exactly one line naming it" \
  "$RUN_LACKS_GA" "$(procedure_problems "$d")"

fresh_case run-tools-selftest-advance
write_advance "$d" "${GOOD_TOOLS//", $TOOL_RUN_SELFTEST"/}" "$GOOD_STEPS"
assert_eq "control: advance-story without the attested self-test entry gives exactly one line naming it" \
  "$RUN_LACKS_SA" "$(procedure_problems "$d")"

fresh_case run-tools-gates-complete
write_complete "$d" "${GOOD_TOOLS//", $TOOL_RUN_GATES"/}" "$GOOD_BULLET"
assert_eq "control: complete-story without the attested full-gates entry gives exactly one line naming it" \
  "$RUN_LACKS_GC" "$(procedure_problems "$d")"

fresh_case run-tools-selftest-complete
write_complete "$d" "${GOOD_TOOLS//", $TOOL_RUN_SELFTEST"/}" "$GOOD_BULLET"
assert_eq "control: complete-story without the attested self-test entry gives exactly one line naming it" \
  "$RUN_LACKS_SC" "$(procedure_problems "$d")"

fresh_case run-tools-prefix-instead
t="${GOOD_TOOLS//", $TOOL_RUN_GATES"/}"; t="${t//", $TOOL_RUN_SELFTEST"/}"
write_advance "$d" "$t, Bash(bash scripts/attest.sh:*)" "$GOOD_STEPS"
assert_eq "the prefix entry \`Bash(bash scripts/attest.sh:*)\` in their place is neither of them: the two lines, full gates first" \
  "$RUN_LACKS_GA
$RUN_LACKS_SA" "$(procedure_problems "$d")"

fresh_case run-tools-changed-only
write_complete "$d" "${GOOD_TOOLS//"$TOOL_RUN_SELFTEST"/Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*)}" "$GOOD_BULLET"
assert_eq "an entry narrowed to the \`--changed\` run is not the C-4 entry, which covers the full run too: one line" \
  "$RUN_LACKS_SC" "$(procedure_problems "$d")"

fresh_case run-tools-no-star
write_advance "$d" "${GOOD_TOOLS//"$TOOL_RUN_GATES"/Bash(bash scripts/attest.sh -- bash scripts/gates.sh)}" "$GOOD_STEPS"
assert_eq "the full-gates entry spelled without \`:*\` does not count" \
  "$RUN_LACKS_GA" "$(procedure_problems "$d")"

fresh_case run-tools-in-body
write_complete "$d" "${GOOD_TOOLS//", $TOOL_RUN_GATES"/}" "$GOOD_BULLET" "It may also run $TOOL_RUN_GATES."
assert_eq "the full-gates entry only in the body, not the allowed-tools line, does not count" \
  "$RUN_LACKS_GC" "$(procedure_problems "$d")"

fresh_case run-tools-spaced
write_advance "$d" "${GOOD_TOOLS//", $TOOL_RUN_GATES"/ ,   $TOOL_RUN_GATES  }" "$GOOD_STEPS"
assert_eq "entries are trimmed: extra spaces around the comma still permit, silent" \
  "" "$(procedure_problems "$d")"

fresh_case run-tools-r154
write_advance "$d" "${R154_TOOLS_A}" "$GOOD_STEPS"
write_complete "$d" "${R154_TOOLS_C}" "$GOOD_BULLET"
assert_eq "both allowed-tools lines as they are at release 154 give the four lines, the full-gates entry first in each file" \
  "$RUN_LACKS_GA
$RUN_LACKS_SA
$RUN_LACKS_GC
$RUN_LACKS_SC" "$(procedure_problems "$d")"


# ===========================================================================
# HARNESS-101 AC-5: every diff-review finding carries a route, and the
# orchestrator follows the label rather than choosing one.
#
# C-4: a fifth part after `**If we skip it:**`, `- **Route:** <value>`, the
# value exactly one of GATES (a code fix in GATES), RED (a test: a return to
# RED) or AMEND (a criterion: a question for the user). C-5: before acting the
# orchestrator asks `bash scripts/classify.sh` about each path the fix names,
# and a label it cannot follow goes back to a fresh dispatch on the
# DIFF-REVIEW row to be relabelled. That wording is required in the skill's
# section on what happens to a finding AND in advance-story's GATES -> REVIEW
# step 1, because the orchestrator reads the step, not the skill.
#
# `route_problems <root>` is its own guard beside procedure_problems, for the
# reason dispatch.test.sh gives for row_problems: folding new needles into
# procedure_problems would change the expected lines of every earlier case.
# Same pattern - silent over the real tree once GREEN lands, silent over a
# compliant fixture, the pinned lines over each regression.
#
# The route values are matched as backticked spans (`GATES`, `RED`, `AMEND`)
# in the output section: a bare `RED` or `GATES` is in half the prose of any
# file in this harness (`GATES → REVIEW`, `return to RED`) and would float.
# The example's route line is matched WHOLE, trimmed: `- **Route:** GATES`
# and nothing after it, so `- **Route:** GATES or RED` is not a route.

ROUTE_PART='**Route:**'
ROUTE_VALUES=('GATES' 'RED' 'AMEND')
# AC-5 "a fifth part": the output section no longer says every finding has
# four (RED amendment to C-3, recorded in the story).
ROUTE_NOT=('all four parts')
ROUTE_FOLLOW=('follows the label' 'bash scripts/classify.sh' 'DIFF-REVIEW row')
SKIP_PART='- **If we skip it:**'

RL_NO_OUTPUT="$SKILL: has no output section (a \`## \` heading ending \`Output\`)"
RL_NO_EXLINE="$SKILL: its example has no \`- **Route:** GATES\`, \`RED\` or \`AMEND\` line"
RL_EX_ORDER="$SKILL: its example's route line does not come after \`- **If we skip it:**\`"
RL_NO_WHAT="$SKILL: has no section on what happens to a finding"
RL_NO_STEP1="$ADVANCE: GATES → REVIEW has no step 1"
rl_say() { printf '%s: %s does not say `%s`' "$1" "$2" "$3"; }
rl_still() { printf '%s: %s still says `%s`' "$1" "$2" "$3"; }
rl_value() { printf '%s: its output section does not name the route value `%s`' "$SKILL" "$1"; }

# rflat <text>   F := <text>'s lines, each trimmed, joined by one space.
rflat() {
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

# h2_where <glob>   SEC := the lines after the first line beginning `## ` that
# matches <glob>, up to the next line beginning `## `; HAS_SEC := 1.
h2_where() {
  local l on=0
  SEC=""; HAS_SEC=0
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      # shellcheck disable=SC2053
      [ "${l:0:3}" = "## " ] && [[ $l == $1 ]] && { on=1; HAS_SEC=1; }
      continue
    fi
    [ "${l:0:3}" = "## " ] && break
    SEC="$SEC"$'\n'"$l"
  done
  return 0
}

# example_route <section>   EXR := 1 when an indented-by-four line of
# <section>, trimmed, is exactly `- **Route:** GATES|RED|AMEND`; EXO := 1 when
# such a line comes after an indented `- **If we skip it:**` line.
example_route() {
  local l skip=0; local -a xs
  EXR=0; EXO=0
  mapfile -t xs <<<"$1"
  for l in "${xs[@]}"; do
    [ "${l:0:4}" = "    " ] || continue
    trim "$l"
    case "$T" in "$SKIP_PART"*) skip=1 ;; esac
    case "$T" in
      '- **Route:** GATES'|'- **Route:** RED'|'- **Route:** AMEND')
        EXR=1; [ "$skip" = 1 ] && EXO=1 ;;
    esac
  done
  return 0
}

# route_problems <root>   Silent when compliant. Always returns 0.
route_problems() {
  local root="$1" w k k1
  if [ ! -f "$root/$SKILL" ]; then
    printf '%s: file is missing\n' "$SKILL"
  else
    load "$root/$SKILL"
    h2_where '## *Output'
    if [ "$HAS_SEC" = 0 ]; then
      printf '%s\n' "$RL_NO_OUTPUT"
    else
      rflat "$SEC"
      case "$F" in *"$ROUTE_PART"*) ;; *) rl_say "$SKILL" 'its output section' "$ROUTE_PART"; printf '\n' ;; esac
      for w in "${ROUTE_VALUES[@]}"; do
        case "$F" in *'`'"$w"'`'*) ;; *) rl_value "$w"; printf '\n' ;; esac
      done
      for w in "${ROUTE_NOT[@]}"; do
        case "$F" in *"$w"*) rl_still "$SKILL" 'its output section' "$w"; printf '\n' ;; esac
      done
      example_route "$SEC"
      if [ "$EXR" = 0 ]; then printf '%s\n' "$RL_NO_EXLINE"
      elif [ "$EXO" = 0 ]; then printf '%s\n' "$RL_EX_ORDER"
      fi
    fi
    h2_where '## *What happens to a finding*'
    if [ "$HAS_SEC" = 0 ]; then
      printf '%s\n' "$RL_NO_WHAT"
    else
      rflat "$SEC"
      for w in "${ROUTE_FOLLOW[@]}"; do
        case "$F" in *"$w"*) ;; *) rl_say "$SKILL" 'what happens to a finding' "$w"; printf '\n' ;; esac
      done
    fi
  fi
  if [ ! -f "$root/$ADVANCE" ]; then
    printf '%s: file is missing\n' "$ADVANCE"
  else
    load <(procedure_view "$root")
    gates_steps
    k1=-1
    for k in "${!SN[@]}"; do [ "${SN[$k]}" = 1 ] && { k1=$k; break; }; done
    if [ "$k1" = "-1" ]; then
      printf '%s\n' "$RL_NO_STEP1"
    else
      rflat "${ST[$k1]}"
      for w in "${ROUTE_FOLLOW[@]}"; do
        case "$F" in *"$w"*) ;; *) rl_say "$ADVANCE" 'GATES → REVIEW step 1' "$w"; printf '\n' ;; esac
      done
    fi
  fi
  return 0
}

# --- HARNESS-101: a compliant fixture, by construction -----------------------
# Every needle appears once in the piece that must carry it, and the sections
# after each carry the same needles, so a region that ran on would be seen.

RT_OUTPUT_GOOD="$(cat <<'EOF'
## 4. Output

Number findings across all groups. Every finding has all five parts, the
last a route, `**Route:**`, exactly one of `GATES` (a code fix), `RED` (a test)
or `AMEND` (a criterion, named as `AC-<n>`):

    2. **A refused write is reported as success** (`scripts/sync.sh:40-52`)
       - **What this is:** The step that copies the gate stamp.
       - **Problem:** It ignores the copy's exit status.
       - **Fix:** Exit non-zero when the copy fails.
       - **If we skip it:** CI reads an empty stamp.
       - **Route:** GATES

End with exactly one verdict line, last.
EOF
)"
RT_OUTPUT_TODAY="$(cat <<'EOF'
## 4. Output

Number findings across all groups, so the orchestrator can say "fix 2 and 5".
Every finding has all four parts, each one or two short sentences:

    2. **A refused write is reported as success** (`scripts/sync.sh:40-52`)
       - **What this is:** The step that copies the gate stamp.
       - **Problem:** It ignores the copy's exit status.
       - **Fix:** Exit non-zero when the copy fails.
       - **If we skip it:** CI reads an empty stamp.

End with exactly one verdict line, last.
EOF
)"
RT_WHAT_GOOD="$(cat <<'EOF'
## 5. What happens to a finding

The orchestrator follows the label and does not choose the route. It checks
the label first with `bash scripts/classify.sh` on each path the fix names; a
label it cannot follow goes back to a fresh dispatch on the DIFF-REVIEW row.
EOF
)"
RT_WHAT_TODAY="$(cat <<'EOF'
## 5. What happens to a finding

- **A Must-fix in the code** is fixed in GATES, by a feature-developer
  dispatch.
- **A finding that needs a test added or changed** is a return to RED.
EOF
)"
# Text after both sections that carries every needle, so neither region may
# run on into it.
RT_TAIL="$(cat <<'EOF'
## 6. Afterwards

**Route:**, `GATES`, `RED`, `AMEND`; it follows the label; `bash scripts/classify.sh`;
the DIFF-REVIEW row. A worked example:

    - **If we skip it:** nothing.
    - **Route:** RED
EOF
)"

# write_rt_skill <dir> <output-section> <what-section>
write_rt_skill() {
  [ -d "$1/.claude/skills/diff-review" ] || mkdir -p "$1/.claude/skills/diff-review"
  printf -- '---\nname: diff-review\ndescription: Review a diff.\n---\n\n# Diff review\n\n%s\n\n%s\n\n%s\n' \
    "$2" "$3" "$RT_TAIL" > "$1/$SKILL"
}

RT_STEP1_GOOD="$(cat <<'EOF'
1. Review the change with the `diff-review` skill: a fresh `lead-po` dispatch
   on the DIFF-REVIEW row. Each finding carries a Route; the orchestrator
   follows the label, checked first with `bash scripts/classify.sh`.
EOF
)"
RT_STEP1_TODAY="$(cat <<'EOF'
1. Review the story's diff and its callers with the `diff-review` skill.
   Dispatch a **fresh** `feature-developer`, not the one that wrote the code,
   on the GATES row of `models.conf`; it changes no file and returns its
   report. A finding that needs a test added or changed is a return to RED.
EOF
)"
# Step 2 carries the step 1 words, so step 1 may not run on into it.
RT_STEP2='2. Then the self-test; the orchestrator follows the label with `bash scripts/classify.sh` on the DIFF-REVIEW row.'

# write_rt_advance <dir> <step1>
write_rt_advance() {
  [ -d "$1/.claude/commands" ] || mkdir -p "$1/.claude/commands"
  {
    printf -- '---\ndescription: Move one story forward\n---\n\n'
    printf '%s Only when every required gate passes.\n\nThen, **in this order**:\n\n' "$PARA_START"
    printf '%s\n%s\n3. `bash scripts/phase.sh set $1 REVIEW`\n\n' "$2" "$RT_STEP2"
    printf '**REVIEW → DONE.** Only once the PR is merged.\n'
  } > "$1/$ADVANCE"
}

rt_case() { # <name>   d := a new compliant HARNESS-101 AC-5 fixture.
  d="$WORK/route-$1"
  [ -e "$d" ] && rm -rf "${d:?}"
  mkdir -p "$d/.claude/commands" "$d/.claude/skills/diff-review"
  write_rt_skill "$d" "$RT_OUTPUT_GOOD" "$RT_WHAT_GOOD"
  write_rt_advance "$d" "$RT_STEP1_GOOD"
}

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-5 the real tree: findings carry a Route, and the orchestrator follows the label"

assert_eq "HARNESS-101 AC-5: route_problems over the real tree prints nothing: diff-review's output section names \`**Route:**\` and \`GATES\`, \`RED\`, \`AMEND\`, no longer says \`all four parts\`, and its example ends with a \`- **Route:**\` line after \`**If we skip it:**\`; its section on what happens to a finding, and advance-story's GATES → REVIEW step 1, say the orchestrator \`follows the label\`, checks it with \`bash scripts/classify.sh\`, and sends one it cannot follow back to the \`DIFF-REVIEW row\`" \
  "" "$(route_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-5 the fixture: compliant by construction"

rt_case compliant
assert_eq "HARNESS-101 AC-5: the compliant fixture is silent" "" "$(route_problems "$d")"

rt_case crlf
for f in "$SKILL" "$ADVANCE"; do
  c="$(cat "$d/$f")"; printf '%s\r\n' "${c//$'\n'/$'\r\n'}" > "$d/$f"
done
assert_eq "HARNESS-101 AC-5: a CRLF checkout reads the same as an LF one: silent" "" "$(route_problems "$d")"

for v in AMEND RED; do
  rt_case "example-$v"
  write_rt_skill "$d" "${RT_OUTPUT_GOOD//'**Route:** GATES'/"**Route:** $v"}" "$RT_WHAT_GOOD"
  assert_eq "HARNESS-101 AC-5: an example whose route is \`$v\` is a route too: silent" "" "$(route_problems "$d")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-5: the output section and its example"

rt_case output-today
write_rt_skill "$d" "$RT_OUTPUT_TODAY" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5 control: the output section as it reads today (four parts, no route) gives the four \"does not say\" lines, the four-parts line and the example line" \
  "$(rl_say "$SKILL" 'its output section' '**Route:**')
$(rl_value GATES)
$(rl_value RED)
$(rl_value AMEND)
$(rl_still "$SKILL" 'its output section' 'all four parts')
$RL_NO_EXLINE" "$(route_problems "$d")"

for w in "${ROUTE_VALUES[@]}"; do
  rt_case "output-without-$w"
  bw='`'"$w"'`'; write_rt_skill "$d" "${RT_OUTPUT_GOOD//"$bw"/elsewhere}" "$RT_WHAT_GOOD"
  assert_eq "HARNESS-101 AC-5: the output section without the route value \`$w\` (backticked) gives exactly the one line" \
    "$(rl_value "$w")" "$(route_problems "$d")"
done

rt_case output-without-part
write_rt_skill "$d" "${RT_OUTPUT_GOOD//'`**Route:**`'/a label}" "$RT_WHAT_GOOD"
c="$(cat "$d/$SKILL")"; printf '%s\n' "${c//'       - **Route:** GATES'/'       - Route: GATES'}" > "$d/$SKILL"
assert_eq "HARNESS-101 AC-5: no \`**Route:**\` anywhere in the output section gives that line and the example line" \
  "$(rl_say "$SKILL" 'its output section' '**Route:**')
$RL_NO_EXLINE" "$(route_problems "$d")"

rt_case output-four-parts
write_rt_skill "$d" "${RT_OUTPUT_GOOD//all five parts/all four
parts}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: \`all four parts\` reflowed across a line break still contradicts the fifth: one line" \
  "$(rl_still "$SKILL" 'its output section' 'all four parts')" "$(route_problems "$d")"

rt_case example-no-route
write_rt_skill "$d" "${RT_OUTPUT_GOOD//$'\n''       - **Route:** GATES'/}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: an example with no route line gives exactly that line (the prose's \`**Route:**\` is not the example's)" \
  "$RL_NO_EXLINE" "$(route_problems "$d")"

rt_case example-two-values
write_rt_skill "$d" "${RT_OUTPUT_GOOD//'**Route:** GATES'/'**Route:** GATES or RED'}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: \`- **Route:** GATES or RED\` is not exactly one value: the example line" \
  "$RL_NO_EXLINE" "$(route_problems "$d")"

rt_case example-other-value
write_rt_skill "$d" "${RT_OUTPUT_GOOD//'**Route:** GATES'/'**Route:** GREEN'}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: \`- **Route:** GREEN\` is not one of the three values: the example line" \
  "$RL_NO_EXLINE" "$(route_problems "$d")"

rt_case example-unindented
write_rt_skill "$d" "${RT_OUTPUT_GOOD//'       - **Route:** GATES'/'- **Route:** GATES'}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: a route line outside the indented example is not in it: the example line" \
  "$RL_NO_EXLINE" "$(route_problems "$d")"

rt_case example-route-first
o="${RT_OUTPUT_GOOD//$'\n''       - **Route:** GATES'/}"
write_rt_skill "$d" "${o//'       - **What this is:**'/'       - **Route:** GATES'$'\n''       - **What this is:**'}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: a route line before \`**If we skip it:**\` is not the fifth part: the order line" \
  "$RL_EX_ORDER" "$(route_problems "$d")"

rt_case output-none
write_rt_skill "$d" "${RT_OUTPUT_GOOD//'## 4. Output'/'## 4. What to write'}" "$RT_WHAT_GOOD"
assert_eq "HARNESS-101 AC-5: no \`## \` heading ending \`Output\` gives the one line (the later sections do not stand in)" \
  "$RL_NO_OUTPUT" "$(route_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-101 AC-5: what happens to a finding, and step 1, follow the label"

rt_case what-today
write_rt_skill "$d" "$RT_OUTPUT_GOOD" "$RT_WHAT_TODAY"
assert_eq "HARNESS-101 AC-5 control: the section as it reads today gives three lines" \
  "$(for w in "${ROUTE_FOLLOW[@]}"; do rl_say "$SKILL" 'what happens to a finding' "$w"; printf '\n'; done)" "$(route_problems "$d")"

for w in "${ROUTE_FOLLOW[@]}"; do
  rt_case "what-without-${w//[^a-zA-Z]/_}"
  write_rt_skill "$d" "$RT_OUTPUT_GOOD" "${RT_WHAT_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-101 AC-5: what happens to a finding without \`$w\` gives exactly the one line (the next section carries it)" \
    "$(rl_say "$SKILL" 'what happens to a finding' "$w")" "$(route_problems "$d")"
done

rt_case what-none
write_rt_skill "$d" "$RT_OUTPUT_GOOD" "${RT_WHAT_GOOD//'## 5. What happens to a finding'/'## 5. Routing'}"
assert_eq "HARNESS-101 AC-5: no section on what happens to a finding gives the one line" \
  "$RL_NO_WHAT" "$(route_problems "$d")"

rt_case step1-today
write_rt_advance "$d" "$RT_STEP1_TODAY"
assert_eq "HARNESS-101 AC-5 control: step 1 as it reads today gives three lines (step 2 carries the words and does not count)" \
  "$(for w in "${ROUTE_FOLLOW[@]}"; do rl_say "$ADVANCE" 'GATES → REVIEW step 1' "$w"; printf '\n'; done)" "$(route_problems "$d")"

for w in "${ROUTE_FOLLOW[@]}"; do
  rt_case "step1-without-${w//[^a-zA-Z]/_}"
  write_rt_advance "$d" "${RT_STEP1_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-101 AC-5: step 1 without \`$w\` gives exactly the one line" \
    "$(rl_say "$ADVANCE" 'GATES → REVIEW step 1' "$w")" "$(route_problems "$d")"
done

rt_case step1-none
write_rt_advance "$d" "${RT_STEP1_GOOD/#1. /- }"
assert_eq "HARNESS-101 AC-5: no step numbered 1 gives the one line" \
  "$RL_NO_STEP1" "$(route_problems "$d")"

for f in "$SKILL" "$ADVANCE"; do
  rt_case "missing-${f##*/}"
  rm -f "${d:?}/${f:?}"
  assert_eq "HARNESS-101 AC-5: a missing $f gives only \`file is missing\`" \
    "$f: file is missing" "$(route_problems "$d")"
done


# ===========================================================================
# HARNESS-136. /advance-story injects only the current phase's procedure.
#
# The procedure's text moves out of .claude/commands/advance-story.md into
# .claude/harness/procedure.md, byte for byte plus one paragraph (Contract
# C-3), and scripts/procedure.sh prints the parts an invocation needs (C-1,
# C-2). The command file keeps its frontmatter and a five-line body (C-4).
#
# THE ORACLES (C-7) are all mechanical. AC-1 and AC-2 compare the script's
# stdout BYTE FOR BYTE (`cmp`) against parts this suite cuts itself, with
# its own awk over C-2's nine markers - never the script's cut. AC-3's
# reasons are C-1's table, read out. AC-4's 1,200 bytes and 60% are settled
# numbers (C-7, C-8), read out and not tuned. A byte comparison against an
# expected text that came out EMPTY is refused, not passed: in RED the real
# procedure file does not exist, and two empty files are equal.
#
# Every case below runs unconditionally, so the executed count is the same
# in RED and in GREEN.

PROC=".claude/harness/procedure.md"
PROC_SH="scripts/procedure.sh"
LEADPO=".claude/agents/lead-po.md"
TOOL_PROC='Bash(bash scripts/procedure.sh:*)'
# C-2, in part order. `|` occurs in none of them.
H136_PARTS=(head PLANNED RED GREEN GATES REVIEW returns rules finish)
H136_MARKS=('Act as the **lead-po** orchestrator' '**PLANNED → RED.**' '**RED → GREEN.**' \
  '**GREEN → GATES.**' '**GATES → REVIEW.**' '**REVIEW → DONE.**' \
  '**Returning to RED from GREEN or GATES.**' 'Rules for you as orchestrator:' 'Finish by reporting')
H136_MARKS_J="$(IFS='|'; printf '%s' "${H136_MARKS[*]}")"
H136_PHASES=(PLANNED RED GREEN GATES REVIEW)
H136_OPEN='procedure: printing every block: '
# C-4's two command lines and complete-story's (AC-4, AC-6), whole lines.
# HARNESS-150 (Contract C-3) moves the three that name the story to
# `$ARGUMENTS[0]`: the client counts `$N` from 0, so `$1` was the second word.
H136_SHOW_LINE='!`bash scripts/phase.sh show`'
H136_PROC_LINE='!`bash scripts/procedure.sh $ARGUMENTS[0]`'
H136_CS_LINE='!`bash scripts/procedure.sh $ARGUMENTS[0] --parts phase,returns,rules`'
H136_CS_SPAN='`bash scripts/procedure.sh $ARGUMENTS[0] --parts phase`'
H136_CS_SET='bash scripts/phase.sh set'

# The frontmatter of advance-story.md on a655175 (release 155), read out
# (AC-4). The new file's is this with one allowed-tools entry added.
H136_FM_155="$(cat <<'EOF'
---
description: Move one story forward by exactly one phase
model: opus
argument-hint: <story-id>
allowed-tools: Bash(bash scripts/phase.sh:*), Bash(bash scripts/gates.sh:*), Bash(bash scripts/attest.sh check:*), Bash(bash scripts/attest.sh -- bash scripts/gates.sh:*), Bash(bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(bash scripts/check-boundaries.sh:*), Bash(bash scripts/selftest.sh:*), Bash(bash scripts/selftest-needed.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh:*), Bash(SELFTEST_JOBS=4 bash scripts/selftest.sh --changed:*), Bash(bash scripts/ci-local.sh:*), Bash(bash scripts/task.sh:*), Bash(bash scripts/story.sh:*), Bash(bash scripts/run-status.sh:*), Bash(git:*), Read, Grep, Glob, Edit, Write, Task
---
EOF
)"
# C-4's body, which the AC-5 fixtures below use as the short command file;
# HARNESS-150 (C-3) names the story in it as `$ARGUMENTS[0]`.
H136_SHORT_BODY="$(cat <<'EOF'
Story: $ARGUMENTS[0]

Current harness state:
!`bash scripts/phase.sh show`

The procedure for the phase this story is in:
!`bash scripts/procedure.sh $ARGUMENTS[0]`
EOF
)"

# h136_cut <file> <id> <parts>   The named parts of <file>, comma-separated,
# in the order given, `all` the whole file; each part from its marker line
# (a column-0 prefix) to the line before the next marker in C-2's order,
# `finish` to the end. Every `$1` becomes <id> when <id> is not empty. Lines
# are printed as read, a CR included, each with its newline.
h136_cut() {
  awk -v id="$2" -v want="$3" -v marks="$H136_MARKS_J" '
    function rep(s,   out, k) {
      if (id == "") return s
      out = ""
      while ((k = index(s, "$1")) > 0) { out = out substr(s, 1, k - 1) id; s = substr(s, k + 2) }
      return out s
    }
    BEGIN { n = split(marks, M, "|"); split("head PLANNED RED GREEN GATES REVIEW returns rules finish", P, " ") }
    { L[NR] = $0; for (i = 1; i <= n; i++) if (!(i in S) && substr($0, 1, length(M[i])) == M[i]) S[i] = NR }
    END {
      # `(i + 1) in S`, never S[i + 1] bare: reading an absent element
      # creates it, and a part cut from a file without its markers would then
      # print a stray empty line instead of nothing.
      for (i = 1; i <= n; i++) E[i] = (i < n && (i + 1) in S ? S[i + 1] - 1 : NR)
      k = split(want, W, ",")
      for (j = 1; j <= k; j++) {
        if (W[j] == "all") { for (x = 1; x <= NR; x++) print rep(L[x]); continue }
        for (i = 1; i <= n; i++) if (P[i] == W[j] && (i in S)) for (x = S[i]; x <= E[i]; x++) print rep(L[x])
      }
    }' "$1" 2>/dev/null
}

# The tree the script runs in: a copy of the real scripts/ and .claude/hooks/
# (scripts/procedure.sh finds its tree as scripts/story.sh does, from its own
# path), the stories below, and a procedure file swapped in per case.
H136_T="$WORK/h136-tree"
mkdir -p "$H136_T/.claude/harness" "$H136_T/docs/backlog/stories"
cp -r "$REPO_ROOT/scripts" "$H136_T/scripts"
cp -r "$REPO_ROOT/.claude/hooks" "$H136_T/.claude/hooks"
H136_REAL="$WORK/h136-real-procedure.md"
cp "$REPO_ROOT/$PROC" "$H136_REAL" 2>/dev/null || : > "$H136_REAL"

# h136_story <id> <type> [phase]   A story file; no third argument, no
# `phase:` line at all.
h136_story() {
  {
    printf -- '---\nid: %s\ntitle: Fixture story\ntype: %s\nstatus: in-progress\n' "$1" "$2"
    [ "$#" -ge 3 ] && printf 'phase: %s\n' "$3"
    printf -- 'branch: story/%s-fixture\n---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n' "$1"
  } > "$H136_T/docs/backlog/stories/$1.md"
}
for p in "${H136_PHASES[@]}"; do h136_story "F-$p" feature "$p"; done
h136_story FIX-1 fix GREEN
h136_story F-DONE feature DONE
h136_story F-SCAF feature SCAFFOLD
h136_story F-NOPH feature
h136_story F-EMPTYPH feature ''
h136_story C-BOOT bootstrap SCAFFOLD
h136_story C-CHORE chore GREEN
h136_story C-SPIKE spike RED

# h136_use <file>   Make <file> the tree's procedure file; `-` removes it.
h136_use() {
  if [ "$1" = - ]; then rm -f "$H136_T/$PROC"; else cp "$1" "$H136_T/$PROC"; fi
}

# h136_run [args...]   Run the tree's script from the tree. RC := exit
# status; stdout in H136_OUT, stderr in H136_ERR (files, so bytes survive).
H136_OUT="$WORK/h136.out"; H136_ERR="$WORK/h136.err"; H136_EXP="$WORK/h136.exp"
h136_run() {
  ( cd "$H136_T" && bash "$PROC_SH" "$@" ) > "$H136_OUT" 2> "$H136_ERR"
  RC=$?
}

# h136_same   `same` when stdout equals H136_EXP byte for byte AND the
# expectation is not empty; otherwise a short account of the difference.
h136_same() {
  if [ ! -s "$H136_EXP" ]; then printf 'the expected text is empty (no procedure file to cut)'
  elif cmp -s "$H136_EXP" "$H136_OUT"; then printf same
  else printf 'differs: expected %s bytes, got %s; first lines: %s' "$(wc -c < "$H136_EXP" | tr -d ' ')" \
         "$(wc -c < "$H136_OUT" | tr -d ' ')" "$(head -n 2 "$H136_OUT" | tr '\n' '|')"
  fi
}
h136_first() { local l=""; IFS= read -r l < "$H136_OUT"; printf '%s' "${l%$'\r'}"; }
# h136_has_line <line>   How many stdout lines are exactly <line> (CR stripped).
h136_has_line() { awk -v l="$1" '{ sub(/\r$/, "") } $0 == l { c++ } END { print c + 0 }' "$H136_OUT"; }
h136_err_lines() { awk 'END { print NR }' "$H136_ERR"; }

# h136_expect_parts <label> <procedure-file> <id> <parts> [args...]
# Exit 0 and stdout byte-equal to h136_cut of <parts>.
h136_expect_parts() {
  local label="$1" pf="$2" id="$3" parts="$4"; shift 4
  h136_cut "$pf" "$id" "$parts" > "$H136_EXP"
  h136_run "$@"
  assert_eq "$label: exits 0" 0 "$RC"
  assert_eq "$label: stdout is, byte for byte, the parts $parts as this suite cuts them" same "$(h136_same)"
}

# h136_expect_open <label> <procedure-file> <reason> <id-for-$1> [args...]
# Exit 0, the first line `procedure: printing every block: <reason>`, then
# the whole file, byte for byte; every `$1` replaced by <id-for-$1> unless
# that is empty.
h136_expect_open() {
  local label="$1" pf="$2" why="$3" id="$4"; shift 4
  { printf '%s%s\n' "$H136_OPEN" "$why"; h136_cut "$pf" "$id" all; } > "$H136_EXP"
  h136_run "$@"
  assert_eq "$label: exits 0" 0 "$RC"
  assert_eq "$label: the first line is the reason, exactly" "$H136_OPEN$why" "$(h136_first)"
  assert_eq "$label: then the whole file, byte for byte" same "$(h136_same)"
}

# h136_expect_usage <label> [args...]   Exit 2, nothing on stdout, exactly
# one stderr line, and it begins `usage:`.
h136_expect_usage() {
  local label="$1" l=""; shift
  h136_run "$@"
  assert_eq "$label: exits 2" 2 "$RC"
  assert_eq "$label: prints nothing on stdout" 0 "$(wc -c < "$H136_OUT" | tr -d ' ')"
  IFS= read -r l < "$H136_ERR"
  assert_eq "$label: one stderr line, beginning \`usage:\`" "1 usage:" "$(h136_err_lines) ${l:0:6}"
}

# The synthetic procedure for AC-3 and the marker cases: every C-2 marker
# once, `$1` in every part, and two lines beginning `**` that are not
# markers - one inside GREEN, and `**Returning to RED from REVIEW`, which
# shares a prefix with the `returns` marker and belongs to that part.
H136_SYN="$WORK/h136-syn.md"
cat > "$H136_SYN" <<'EOF'
Act as the **lead-po** orchestrator for $1, one phase only.
Read `bash scripts/story.sh frontmatter $1` first.

**PLANNED → RED.** Dispatch the test-developer for $1.
**Pin the contract** before it starts.

**RED → GREEN.** Check the record for $1.

**GREEN → GATES.** Run `bash scripts/attest.sh -- bash scripts/gates.sh` for $1.
**The stamp covers tracked files.**

**GATES → REVIEW.** Then, in this order:

1. Review $1.
2. `bash scripts/phase.sh set $1 REVIEW`

**REVIEW → DONE.** Only once the PR for $1 is merged.

**Returning to RED from GREEN or GATES.** Set $1 back to RED.

**Returning to RED from REVIEW is the same return** for $1.

Rules for you as orchestrator:

- Never edit a test of $1.

Finish by reporting what is true of $1, then `bash scripts/plan.sh $1`.
EOF

# h136_variant <i> <missing|twice>   H136_VAR := the synthetic file with
# marker <i> (0-based, C-2 order) moved off column 0, or repeated once more
# as a line of its own at the end of the file.
H136_VAR="$WORK/h136-var.md"
h136_variant() {
  awk -v m="${H136_MARKS[$1]}" -v how="$2" '
    substr($0, 1, length(m)) == m && how == "missing" { print " " $0; next }
    { print }
    END { if (how == "twice") print m " (again)" }' "$H136_SYN" > "$H136_VAR"
}

# R-1 (return to RED, diff review round 1, finding 1). Every marker present
# once is not enough: a part runs to the line before the NEXT marker in C-2's
# order, so a block moved above an earlier one cuts as nothing, or as two
# parts under one name, with exit 0 and no reason line.
#
# h136_move <i> <j>   H136_VAR := the synthetic file with part <i> (0-based,
# C-2 order; never `finish`) taken out and put back just before marker <j>'s
# line. Every marker still begins exactly one line at column 0.
h136_move() {
  h136_cut "$H136_SYN" "" "${H136_PARTS[$1]}" > "$WORK/h136-block.md"
  awk -v blk="$WORK/h136-block.md" -v p="${H136_MARKS[$1]}" -v q="${H136_MARKS[$(($1 + 1))]}" \
      -v m="${H136_MARKS[$2]}" '
    substr($0, 1, length(p)) == p { skip = 1 }
    substr($0, 1, length(q)) == q { skip = 0 }
    substr($0, 1, length(m)) == m { while ((getline l < blk) > 0) print l; close(blk) }
    !skip { print }' "$H136_SYN" > "$H136_VAR"
}

# h136_order <file>   `in order` when each of C-2's nine markers first begins
# a line after the one before it does; otherwise `missing: <marker>` or
# `out of order: <marker>` for the first, in C-2's order, that is not.
h136_order() {
  awk -v marks="$H136_MARKS_J" '
    BEGIN { n = split(marks, M, "|") }
    { for (i = 1; i <= n; i++) if (!(i in F) && substr($0, 1, length(M[i])) == M[i]) F[i] = NR }
    END {
      for (i = 1; i <= n; i++) {
        if (!(i in F)) { print "missing: " M[i]; exit }
        if (i > 1 && F[i] <= F[i - 1]) { print "out of order: " M[i]; exit }
      }
      print "in order"
    }' "$1" 2>/dev/null
}

# ---------------------------------------------------------------------------
describe "HARNESS-136 the real tree: the procedure file and the script exist"

assert_eq "HARNESS-136: the real tree has $PROC" yes "$([ -f "$REPO_ROOT/$PROC" ] && printf yes || printf no)"
assert_eq "HARNESS-136: the real tree has $PROC_SH" yes "$([ -f "$REPO_ROOT/$PROC_SH" ] && printf yes || printf no)"
H136_MARK_COUNTS=""
for m in "${H136_MARKS[@]}"; do
  H136_MARK_COUNTS="$H136_MARK_COUNTS$(awk -v m="$m" 'substr($0, 1, length(m)) == m { c++ } END { print c + 0 }' "$H136_REAL" 2>/dev/null)"
done
assert_eq "HARNESS-136 C-2: each of the nine marker lines begins exactly one line of the real procedure file" \
  111111111 "$H136_MARK_COUNTS"
# R-1. Counting is not ordering: the real file must also carry the nine in
# C-2's order. h136_order is earned in this suite by its controls below
# ("R-1 control"), which run it over the synthetic file (in order) and over
# each reordered variant (out of order).
assert_eq "HARNESS-136 C-2 (R-1): the nine marker lines occur in the real procedure file in C-2's order" \
  "in order" "$(h136_order "$H136_REAL")"

# ---------------------------------------------------------------------------
describe "HARNESS-136 AC-1: for a story in each phase, the head, that phase's block, returns, rules and finish"

h136_use "$H136_REAL"
for p in "${H136_PHASES[@]}"; do
  h136_expect_parts "AC-1 a feature story at $p" "$H136_REAL" "F-$p" "head,$p,returns,rules,finish" "F-$p"
  cp "$H136_OUT" "$WORK/h136-phase-$p.out"
  others=""
  for i in 1 2 3 4 5; do
    [ "${H136_PARTS[$i]}" = "$p" ] && continue
    first="$(h136_cut "$H136_REAL" "F-$p" "${H136_PARTS[$i]}" | awk 'NR == 1 { sub(/\r$/, ""); print }')"
    [ -n "$first" ] && [ "$(h136_has_line "$first")" != 0 ] && others="$others ${H136_PARTS[$i]}"
  done
  assert_eq "AC-1 control, a story at $p: the first line of each of the other four phase blocks is absent" "" "$others"
  case "$(h136_first)" in
    procedure:*) _bad "AC-1 control, a story at $p: the first line does not begin \`procedure:\`" "it does: $(h136_first)" ;;
    *) _ok "AC-1 control, a story at $p: the first line does not begin \`procedure:\`" ;;
  esac
done
h136_expect_parts "AC-1 a \`fix\` story at GREEN is not a fail-open case: it gets its block" "$H136_REAL" FIX-1 \
  "head,GREEN,returns,rules,finish" FIX-1

# ---------------------------------------------------------------------------
describe "HARNESS-136 AC-2: --parts prints exactly the named parts, in the order given"

for p in "${H136_PHASES[@]}"; do
  h136_expect_parts "AC-2 --parts phase for a story at $p" "$H136_REAL" "F-$p" "$p" "F-$p" --parts phase
done
h136_expect_parts "AC-2 --parts phase,returns,rules for a story at GATES" "$H136_REAL" F-GATES \
  "GATES,returns,rules" F-GATES --parts phase,returns,rules
h136_expect_parts "AC-2 --parts GATES for a story at RED is the GATES block, whatever the story's phase" "$H136_REAL" F-RED \
  GATES F-RED --parts GATES
h136_expect_parts "AC-2 --parts finish,head prints them in the order given" "$H136_REAL" F-RED \
  "finish,head" F-RED --parts finish,head
h136_expect_parts "AC-2 --parts all is the whole file" "$H136_REAL" F-RED all F-RED --parts all
cp "$H136_OUT" "$WORK/h136-all.out"
h136_use "$H136_SYN"
h136_expect_parts "AC-2 --parts all for a DONE story is the whole file, with no reason line" "$H136_SYN" F-DONE \
  all F-DONE --parts all
h136_variant 4 missing; h136_use "$H136_VAR"
h136_expect_parts "AC-2 --parts all over a file whose GATES marker is missing is the whole file, with no reason line" \
  "$H136_VAR" F-GREEN all F-GREEN --parts all

h136_use "$H136_SYN"
h136_expect_usage "AC-2 an unknown part name" F-GREEN --parts bogus
h136_expect_usage "AC-2 an unknown part beside a known one" F-GREEN --parts phase,bogus
h136_expect_usage "AC-2 a part name in the wrong case" F-GREEN --parts gates
h136_expect_usage "AC-2 all combined with another part" F-GREEN --parts all,GATES
h136_expect_usage "AC-2 an unknown option" F-GREEN --bogus
h136_expect_usage "AC-2 an unknown part with no id is still a usage error (step 1 first)" "" --parts bogus
h136_use -
h136_expect_usage "AC-2 an unknown part with no procedure file is still a usage error (step 1 first)" F-GREEN --parts bogus

# ---------------------------------------------------------------------------
describe "HARNESS-136 AC-3: every doubtful case prints every block, with the reason first"

h136_use "$H136_SYN"
for a in "" "--parts phase,returns,rules"; do
  w="${a:-no --parts}"
  # shellcheck disable=SC2086 # $a is one option and its list, or nothing
  h136_expect_open "AC-3 [$w] an empty id" "$H136_SYN" 'no story id was given' '' "" $a
  h136_expect_open "AC-3 [$w] an id that is not one path component (../x), \$1 left as it is" "$H136_SYN" \
    'the id is not one path component' '' ../x $a
  h136_expect_open "AC-3 [$w] an id with a slash (a/b)" "$H136_SYN" 'the id is not one path component' '' a/b $a
  h136_expect_open "AC-3 [$w] an id with no story file" "$H136_SYN" 'NOPE-1 has no story file' NOPE-1 NOPE-1 $a
  h136_expect_open "AC-3 [$w] a story at DONE" "$H136_SYN" \
    'F-DONE is in phase DONE, which has no block of its own' F-DONE F-DONE $a
  h136_expect_open "AC-3 [$w] a story at SCAFFOLD" "$H136_SYN" \
    'F-SCAF is in phase SCAFFOLD, which has no block of its own' F-SCAF F-SCAF $a
  h136_expect_open "AC-3 [$w] a story with no phase: line" "$H136_SYN" \
    'F-NOPH is in phase (none), which has no block of its own' F-NOPH F-NOPH $a
  h136_expect_open "AC-3 [$w] a story with an empty phase:" "$H136_SYN" \
    'F-EMPTYPH is in phase (none), which has no block of its own' F-EMPTYPH F-EMPTYPH $a
  h136_expect_open "AC-3 [$w] a bootstrap story (at SCAFFOLD: the type is asked first)" "$H136_SYN" \
    'C-BOOT is a bootstrap story' C-BOOT C-BOOT $a
  h136_expect_open "AC-3 [$w] a chore story at GREEN" "$H136_SYN" 'C-CHORE is a chore story' C-CHORE C-CHORE $a
  h136_expect_open "AC-3 [$w] a spike story at RED" "$H136_SYN" 'C-SPIKE is a spike story' C-SPIKE C-SPIKE $a
done
h136_expect_open "AC-3 no argument at all" "$H136_SYN" 'no story id was given' ''
h136_expect_open "AC-3 --parts first, as \`bash scripts/procedure.sh \$1 --parts ...\` runs when \$1 expands to nothing" \
  "$H136_SYN" 'no story id was given' '' --parts phase,returns,rules
h136_expect_open "AC-3 an empty id with --parts GATES" "$H136_SYN" 'no story id was given' '' "" --parts GATES

for i in 0 1 2 3 4 5 6 7 8; do
  m="${H136_MARKS[$i]}"
  h136_variant "$i" missing; h136_use "$H136_VAR"
  h136_expect_open "AC-3 the ${H136_PARTS[$i]} marker missing (moved off column 0)" "$H136_VAR" \
    "the line beginning \`$m\` is missing" F-GREEN F-GREEN
  h136_variant "$i" twice; h136_use "$H136_VAR"
  h136_expect_open "AC-3 the ${H136_PARTS[$i]} marker twice" "$H136_VAR" \
    "the line beginning \`$m\` appears 2 times" F-GREEN F-GREEN
done
h136_variant 3 twice; h136_use "$H136_VAR"
h136_expect_open "AC-3 [--parts phase] the GREEN marker twice" "$H136_VAR" \
  "the line beginning \`**GREEN → GATES.**\` appears 2 times" F-GREEN F-GREEN --parts phase
h136_variant 7 missing; h136_use "$H136_VAR"
h136_expect_open "AC-3 [--parts phase,returns,rules] the rules marker missing" "$H136_VAR" \
  "the line beginning \`Rules for you as orchestrator:\` is missing" F-GREEN F-GREEN --parts phase,returns,rules

h136_use "$H136_SYN"
h136_expect_parts "AC-3 control: a feature story at GREEN in the same fixture gets its parts and no reason line" \
  "$H136_SYN" F-GREEN "head,GREEN,returns,rules,finish" F-GREEN
assert_eq "AC-3 control: and its first line is the file's first line, not a reason" \
  'Act as the **lead-po** orchestrator for F-GREEN, one phase only.' "$(h136_first)"

h136_use -
for a in F-GREEN "" "F-GREEN --parts all"; do
  # shellcheck disable=SC2086
  h136_run $a
  assert_eq "AC-3 no procedure file [${a:-no id}]: exits 1" 1 "$RC"
  assert_eq "AC-3 no procedure file [${a:-no id}]: prints nothing on stdout" 0 "$(wc -c < "$H136_OUT" | tr -d ' ')"
  assert_eq "AC-3 no procedure file [${a:-no id}]: one stderr line, naming $PROC" "1 yes" \
    "$(h136_err_lines) $(grep -qF "$PROC" "$H136_ERR" && printf yes || printf no)"
done
h136_use "$H136_SYN"

# ---------------------------------------------------------------------------
# R-1: every marker once, but one not after the marker before it in C-2's
# order. The reason names the FIRST marker, in C-2's order, whose line is not
# after its predecessor's (Contract C-1, amended in R-1) - the moved block's
# own marker when it moves up, the marker after its old place when it moves
# down. Each row: <part moved> <before marker> <named marker> <story id>.
describe "HARNESS-136 AC-3 (R-1): markers present once but out of order print every block, with the reason first"

h136_use "$H136_SYN"
h136_order "$H136_SYN" > "$WORK/h136-order.txt"
assert_eq "R-1 control: h136_order reads the synthetic file as in order" "in order" "$(cat "$WORK/h136-order.txt")"
# The rows come in on fd 3, so nothing the loop runs can read them as stdin.
while read -r mv before named sid label <&3; do
  h136_move "$mv" "$before"; h136_use "$H136_VAR"
  m="${H136_MARKS[$named]}"
  assert_eq "R-1 control: h136_order reads the file with $label as out of order at \`$m\`" \
    "out of order: $m" "$(h136_order "$H136_VAR")"
  for a in "" "--parts phase" "--parts phase,returns,rules"; do
    # shellcheck disable=SC2086 # $a is one option and its list, or nothing
    h136_expect_open "AC-3 (R-1) [${a:-no --parts}] $label" "$H136_VAR" \
      "the line beginning \`$m\` is out of order" "$sid" "$sid" $a
  done
done 3<<'MOVES'
7 6 7 F-GREEN the rules part moved above the returns part
4 3 4 F-GATES the GATES block moved above the GREEN block
3 6 4 F-GREEN the GREEN block moved below the REVIEW block
1 0 1 F-PLANNED the PLANNED block moved above the head
MOVES

# The reviewer's two observations, as cases: --parts returns printed nothing
# and --parts rules printed rules plus returns, each with exit 0 and no
# reason line. And the phase block that moved, asked for by name.
h136_move 7 6; h136_use "$H136_VAR"
h136_expect_open "AC-3 (R-1) [--parts returns] the rules part above the returns part" "$H136_VAR" \
  "the line beginning \`Rules for you as orchestrator:\` is out of order" F-GREEN F-GREEN --parts returns
h136_expect_open "AC-3 (R-1) [--parts rules] the rules part above the returns part" "$H136_VAR" \
  "the line beginning \`Rules for you as orchestrator:\` is out of order" F-GREEN F-GREEN --parts rules
h136_move 4 3; h136_use "$H136_VAR"
h136_expect_open "AC-3 (R-1) [--parts GATES] the GATES block above the GREEN block" "$H136_VAR" \
  "the line beginning \`**GATES → REVIEW.**\` is out of order" F-GATES F-GATES --parts GATES
h136_use "$H136_SYN"

# ---------------------------------------------------------------------------
# HARNESS-138 AC-6 (Contract C-11). The last marker out of order. Marker 9 of
# 9, `Finish by reporting`, is the one an order loop that stops at `i < n`
# never compares, and no row above moves it: h136_move cuts a part up to the
# NEXT marker, and `finish` has none. With `finish` directly above `rules`,
# the `rules` part runs from its marker to the line before the `finish`
# marker, which is above it - no lines - so a script that skipped the last
# comparison would print `--parts rules` as nothing, exit 0, no reason line.
# The shipped script is right; these pass on arrival and are earned by DV-3
# (the loop made one short through scripts/mutate.sh), pasted in the story.
describe "HARNESS-138 AC-6: the last marker out of order (finish above rules) prints every block, with the reason first"

# h138_finish_up   H136_VAR := the synthetic file with the `finish` part (the
# line beginning `Finish by reporting` to the end of the file) taken from the
# end and put back directly before the line beginning `Rules for you as
# orchestrator:`. Every marker still begins exactly one line at column 0.
h138_finish_up() {
  awk -v f="${H136_MARKS[8]}" -v r="${H136_MARKS[7]}" '
    substr($0, 1, length(f)) == f { fin = 1 }
    fin { B[++b] = $0; next }
    { L[++n] = $0 }
    END {
      for (i = 1; i <= n; i++) {
        if (substr(L[i], 1, length(r)) == r) for (j = 1; j <= b; j++) print B[j]
        print L[i]
      }
    }' "$H136_SYN" > "$H136_VAR"
}
h138_finish_up; h136_use "$H136_VAR"
assert_eq "HARNESS-138 AC-6: precondition: the variant has the synthetic file's lines, in another order" \
  "same reordered" \
  "$(if [ "$(LC_ALL=C sort "$H136_SYN")" = "$(LC_ALL=C sort "$H136_VAR")" ]; then printf same; else printf differs; fi) $(if cmp -s "$H136_SYN" "$H136_VAR"; then printf unmoved; else printf reordered; fi)"
assert_eq "HARNESS-138 AC-6: precondition: h136_order reads the variant as out of order at \`Finish by reporting\`" \
  "out of order: Finish by reporting" "$(h136_order "$H136_VAR")"
for a in "" "--parts phase" "--parts phase,returns,rules" "--parts rules" "--parts finish"; do
  # shellcheck disable=SC2086 # $a is one option and its list, or nothing
  h136_expect_open "HARNESS-138 AC-6 [${a:-no --parts}] the finish part above the rules part" "$H136_VAR" \
    "the line beginning \`Finish by reporting\` is out of order" F-GREEN F-GREEN $a
done
h136_use "$H136_SYN"

# ---------------------------------------------------------------------------
# HARNESS-170. The story commands hand the script the first word typed, and
# people type `/advance-story HARNESS-150, please`. A trailing run of `,` `.`
# `;` `:` is removed from the id before anything judges it, unless the id as
# typed is valid and has a story file (Contract C-1). The fixture is
# HARNESS-136's, over the synthetic procedure file: F-GREEN is a `feature`
# story at GREEN, and no story file named F-GREEN plus a character of the set
# exists. Byte equality between two runs of the script is blind on its own -
# two fail-open prints of one file are nearly equal - so every describe that
# compares against the bare id first asserts, on the bare run itself, that it
# is a phase print (Contract C-3, `## Context`'s measurement trap).
H170_ID=F-GREEN
H170_MODES=("" "--parts phase,returns,rules")
# h170_dollar1   How many stdout lines hold a literal `$1`.
h170_dollar1() { awk 'index($0, "$1") { c++ } END { print c + 0 }' "$H136_OUT"; }
# h170_blocks <id>   The phases, of the five, whose block's first line (with
# `$1` as <id>) is a whole stdout line, space-separated.
h170_blocks() {
  local p first out=""
  for p in "${H136_PHASES[@]}"; do
    first="$(h136_cut "$H136_SYN" "$1" "$p" | awk 'NR == 1 { sub(/\r$/, ""); print }')"
    [ -n "$first" ] && [ "$(h136_has_line "$first")" != 0 ] && out="$out $p"
  done
  printf '%s' "${out# }"
}
# h170_bare <label> <save-to> [args...]   AC-1's control, on the bare id's own
# run: its print is not a fail-open print, holds the GREEN block's first line
# and no other phase's, and holds no `$1`. Its stdout is kept in <save-to>.
h170_bare() {
  local label="$1" save="$2" first; shift 2
  h136_run "$@"
  first="$(h136_first)"
  assert_eq "$label: control, the bare id's print does not begin \`procedure:\`" "a phase print" \
    "$(case "$first" in procedure:*) printf 'a reason line: %s' "$first" ;; *) printf 'a phase print' ;; esac)"
  assert_eq "$label: control, the bare id's print holds the first line of the GREEN block and of no other phase's" \
    GREEN "$(h170_blocks "$H170_ID")"
  assert_eq "$label: control, the bare id's print holds no \`\$1\`" 0 "$(h170_dollar1)"
  cp "$H136_OUT" "$save"
}
# h170_same_as <label> <saved> [args...]   Exit 0, and stdout byte for byte
# the bare id's print kept in <saved>.
h170_same_as() {
  local label="$1" saved="$2"; shift 2
  h136_run "$@"
  assert_eq "$label: exits 0" 0 "$RC"
  assert_eq "$label: stdout is, byte for byte, the bare id's" same \
    "$(if [ -s "$saved" ] && cmp -s "$saved" "$H136_OUT"; then printf same
       else printf 'differs: expected %s bytes, got %s; first line: %s' "$(wc -c < "$saved" | tr -d ' ')" \
              "$(wc -c < "$H136_OUT" | tr -d ' ')" "$(h136_first)"; fi)"
}
# h170_parts <mode>   The parts F-GREEN's print is cut to in <mode>.
h170_parts() { if [ -n "$1" ]; then printf 'GREEN,returns,rules'; else printf 'head,GREEN,returns,rules,finish'; fi; }

describe "HARNESS-170 AC-1: an id typed with one trailing \`,\` \`.\` \`;\` or \`:\` gets the bare id's print"

h136_use "$H136_SYN"
assert_eq "HARNESS-170 AC-1: precondition: the fixture has no story file named $H170_ID plus a character of the set" \
  none "$(m=""; for c in , . ';' ':'; do [ -e "$H136_T/docs/backlog/stories/$H170_ID$c.md" ] && m="$m $H170_ID$c"; done
          printf '%s' "${m:-none}")"
k=0
for a in "${H170_MODES[@]}"; do
  w="${a:-no --parts}"; k=$((k + 1))
  # shellcheck disable=SC2086 # $a is one option and its list, or nothing
  h170_bare "HARNESS-170 AC-1 [$w] $H170_ID" "$WORK/h170-bare-$k.out" "$H170_ID" $a
  for c in , . ';' ':'; do
    # shellcheck disable=SC2086
    h170_same_as "HARNESS-170 AC-1 [$w] '$H170_ID$c'" "$WORK/h170-bare-$k.out" "$H170_ID$c" $a
  done
done
h136_expect_parts "HARNESS-170 AC-1 [--parts all] control, the bare id's whole file with every \$1 as $H170_ID and no reason line" \
  "$H136_SYN" "$H170_ID" all "$H170_ID" --parts all
cp "$H136_OUT" "$WORK/h170-bare-all.out"
for c in , . ';' ':'; do
  h170_same_as "HARNESS-170 AC-1 [--parts all] '$H170_ID$c' --parts all" "$WORK/h170-bare-all.out" "$H170_ID$c" --parts all
done

describe "HARNESS-170 AC-2: a trailing run of more than one character of the set is removed whole"

h136_use "$H136_SYN"
k=0
for a in "${H170_MODES[@]}"; do
  w="${a:-no --parts}"; k=$((k + 1))
  # shellcheck disable=SC2086
  h170_bare "HARNESS-170 AC-2 [$w] $H170_ID" "$WORK/h170-bare-$k.out" "$H170_ID" $a
  for r in ',,' '.,' '...' ',.;:'; do
    # shellcheck disable=SC2086
    h170_same_as "HARNESS-170 AC-2 [$w] '$H170_ID$r'" "$WORK/h170-bare-$k.out" "$H170_ID$r" $a
  done
done

# The twin, TWIN-1. at RED beside TWIN-1 at GATES, exists only inside this
# describe: written at the top of each pass, both removed at the end, so no
# HARNESS-136 assertion sees a changed fixture (AC-6).
describe "HARNESS-170 AC-3: an id valid as typed with a story file is used unchanged, its trailing \`.\` and all"

h136_use "$H136_SYN"
for a in "${H170_MODES[@]}"; do
  w="${a:-no --parts}"
  if [ -n "$a" ]; then pd=RED,returns,rules; pb=GATES,returns,rules
  else pd=head,RED,returns,rules,finish; pb=head,GATES,returns,rules,finish; fi
  h136_story TWIN-1. feature RED
  h136_story TWIN-1 feature GATES
  # shellcheck disable=SC2086
  h136_expect_parts "HARNESS-170 AC-3 [$w] 'TWIN-1.', with its own story file at RED, gets the RED parts with \$1 as TWIN-1., not its twin TWIN-1's at GATES" \
    "$H136_SYN" TWIN-1. "$pd" TWIN-1. $a
  # shellcheck disable=SC2086
  h136_expect_parts "HARNESS-171 AC-1 [$w] 'TWIN-1.,', while TWIN-1. at RED and TWIN-1 at GATES both have story files, gets TWIN-1's GATES parts with \$1 as TWIN-1: the whole run goes, and the strip does not stop at TWIN-1." \
    "$H136_SYN" TWIN-1 "$pb" TWIN-1., $a
  rm -f "$H136_T/docs/backlog/stories/TWIN-1..md"
  # shellcheck disable=SC2086
  h136_expect_parts "HARNESS-170 AC-3 [$w] control: with TWIN-1.'s story file taken away, 'TWIN-1.' gets TWIN-1's GATES parts with \$1 as TWIN-1" \
    "$H136_SYN" TWIN-1 "$pb" TWIN-1. $a
done
rm -f "$H136_T/docs/backlog/stories/TWIN-1..md" "$H136_T/docs/backlog/stories/TWIN-1.md"

describe "HARNESS-170 AC-4: an id still unservable once its trailing run is removed fails open, judged on what is left"

h136_use "$H136_SYN"
for a in "${H170_MODES[@]}"; do
  w="${a:-no --parts}"
  for x in '../x,' 'a/b.' ',' '...'; do
    # shellcheck disable=SC2086
    h136_expect_open "HARNESS-170 AC-4 [$w] '$x': what is left is not one path component, or nothing is, and \$1 is left as it is" \
      "$H136_SYN" 'the id is not one path component' '' "$x" $a
  done
  for x in 'NOPE-1,' 'NOPE-1.'; do
    # shellcheck disable=SC2086
    h136_expect_open "HARNESS-170 AC-4 [$w] '$x': what is left, NOPE-1, has no story file, and \$1 becomes NOPE-1" \
      "$H136_SYN" 'NOPE-1 has no story file' NOPE-1 "$x" $a
  done
  # shellcheck disable=SC2086
  h136_expect_open "HARNESS-170 AC-4 [$w] 'F-DONE,': the bare id's DONE reason, word for word, and \$1 becomes F-DONE" \
    "$H136_SYN" 'F-DONE is in phase DONE, which has no block of its own' F-DONE 'F-DONE,' $a
  # shellcheck disable=SC2086
  h136_expect_open "HARNESS-170 AC-4 [$w] 'C-CHORE;': the bare id's chore reason, word for word, and \$1 becomes C-CHORE" \
    "$H136_SYN" 'C-CHORE is a chore story' C-CHORE 'C-CHORE;' $a
  # shellcheck disable=SC2086
  h136_expect_parts "HARNESS-170 AC-4 [$w] control: '$H170_ID,', a feature story at GREEN, gets its parts and no reason line" \
    "$H136_SYN" "$H170_ID" "$(h170_parts "$a")" "$H170_ID," $a
done

describe "HARNESS-170 AC-5: anything but a trailing run of the set still fails open, \$1 unfilled, as before"

h136_use "$H136_SYN"
for a in "${H170_MODES[@]}"; do
  w="${a:-no --parts}"
  for x in ",$H170_ID" "$H170_ID,x" "$H170_ID!" "$H170_ID?" "$H170_ID)" "\"$H170_ID\""; do
    # shellcheck disable=SC2086
    h136_expect_open "HARNESS-170 AC-5 [$w] '$x' is not one path component, and \$1 is left as it is" \
      "$H136_SYN" 'the id is not one path component' '' "$x" $a
  done
  # shellcheck disable=SC2086
  h136_expect_parts "HARNESS-170 AC-5 [$w] control: '$H170_ID,' for the same story is served (AC-1)" \
    "$H136_SYN" "$H170_ID" "$(h170_parts "$a")" "$H170_ID," $a
done
h136_use "$H136_SYN"

# ---------------------------------------------------------------------------
describe "HARNESS-136 AC-4: the command file is short, and each phase's print is at most 60% of the whole"

A136="$ADVANCE"
# h136_cmd_problems <file>   One line per AC-4 clause the command file fails.
h136_cmd_problems() {
  local f="$1" fm body bytes
  fm="$(awk '{ sub(/\r$/, "") } NR == 1 && $0 != "---" { exit } { print } NR > 1 && $0 == "---" { exit }' "$f")"
  h136_fm_ok "$fm" || printf '%s: its frontmatter is not the one on a655175 with `%s` added\n' "$A136" "$TOOL_PROC"
  body="$WORK/h136-body"
  awk 'f { print; next } NR > 1 && ($0 == "---" || $0 == "---\r") { f = 1 }' "$f" > "$body"
  [ "$(awk -v l="$H136_SHOW_LINE" '{ sub(/\r$/, "") } $0 == l { c++ } END { print c + 0 }' "$body")" = 1 ] \
    || printf '%s: its body does not carry `%s` exactly once\n' "$A136" "$H136_SHOW_LINE"
  [ "$(awk -v l="$H136_PROC_LINE" '{ sub(/\r$/, "") } $0 == l { c++ } END { print c + 0 }' "$body")" = 1 ] \
    || printf '%s: its body does not carry `%s` exactly once\n' "$A136" "$H136_PROC_LINE"
  [ "$(awk -v marks="$H136_MARKS_J" 'BEGIN { n = split(marks, M, "|") }
         { for (i = 1; i <= n; i++) if (substr($0, 1, length(M[i])) == M[i]) c++ } END { print c + 0 }' "$f")" = 0 ] \
    || printf '%s: carries a marker line of the procedure\n' "$A136"
  bytes="$(wc -c < "$body" | tr -d ' ')"
  [ "$bytes" -le 1200 ] || printf '%s: its body is over 1,200 bytes\n' "$A136"
  return 0
}
# h136_fm_ok <frontmatter>   Every line equal to H136_FM_155's in order,
# except allowed-tools, whose entries are the old ones in order with
# TOOL_PROC added once, anywhere.
h136_fm_ok() {
  local -a new old ne oe keep
  local i e
  mapfile -t new <<<"$1"; mapfile -t old <<<"$H136_FM_155"
  [ "${#new[@]}" = "${#old[@]}" ] || return 1
  for i in "${!old[@]}"; do
    case "${old[$i]}" in
      allowed-tools:*)
        case "${new[$i]}" in allowed-tools:*) ;; *) return 1 ;; esac
        IFS=',' read -r -a oe <<<"${old[$i]#allowed-tools:}"
        IFS=',' read -r -a ne <<<"${new[$i]#allowed-tools:}"
        keep=(); local added=0
        for e in "${ne[@]}"; do
          trim "$e"
          if [ "$T" = "$TOOL_PROC" ] && [ "$added" = 0 ]; then added=1; continue; fi
          keep+=("$T")
        done
        [ "$added" = 1 ] && [ "${#keep[@]}" = "${#oe[@]}" ] || return 1
        for e in "${!oe[@]}"; do trim "${oe[$e]}"; [ "$T" = "${keep[$e]}" ] || return 1; done ;;
      *) [ "${new[$i]}" = "${old[$i]}" ] || return 1 ;;
    esac
  done
  return 0
}
# h136_share_ok <part-bytes> <whole-bytes>   At most 60% of the whole, and
# neither empty: an empty print is no evidence of a cut.
h136_share_ok() { [ "$1" -gt 0 ] && [ "$2" -gt 0 ] && [ $((100 * $1)) -le $((60 * $2)) ]; }

assert_eq "AC-4 h136_cmd_problems over the real advance-story.md prints nothing: a655175's frontmatter plus \`$TOOL_PROC\`, the two \`!\` lines once each, no marker line, a body of at most 1,200 bytes" \
  "" "$(h136_cmd_problems "$REPO_ROOT/$ADVANCE")"
H136_WHOLE="$(wc -c < "$WORK/h136-all.out" | tr -d ' ')"
for p in "${H136_PHASES[@]}"; do
  b="$(wc -c < "$WORK/h136-phase-$p.out" | tr -d ' ')"
  assert_eq "AC-4 the print for a story at $p ($b bytes) is at most 60% of --parts all ($H136_WHOLE bytes)" yes \
    "$(h136_share_ok "$b" "$H136_WHOLE" && printf yes || printf no)"
done
assert_eq "AC-4 control: --parts all is 100% of itself, over the 60% line" no \
  "$(h136_share_ok "$H136_WHOLE" "$H136_WHOLE" && printf yes || printf no)"
assert_eq "AC-4 control: an empty print is not a share under the line" no \
  "$(h136_share_ok 0 "$H136_WHOLE" && printf yes || printf no)"
# The command file as it was on a655175: that frontmatter, its six preamble
# lines, then the procedure from the `Act as` line on - read from the
# procedure file when there is one, else from the command file, which in RED
# is still a655175's.
H136_OLD="$WORK/h136-old-advance.md"
H136_SRC="$REPO_ROOT/$PROC"; [ -f "$H136_SRC" ] || H136_SRC="$REPO_ROOT/$ADVANCE"
{ printf '%s\n\nStory: $1\n\nCurrent harness state:\n%s\n\n' "$H136_FM_155" "$H136_SHOW_LINE"
  awk -v m="${H136_MARKS[0]}" 'f || substr($0, 1, length(m)) == m { f = 1; print }' "$H136_SRC"; } > "$H136_OLD"
assert_eq "AC-4 control: the command file as on a655175 fails the frontmatter, procedure-line, marker and size clauses, one line each" \
  "$A136: its frontmatter is not the one on a655175 with \`$TOOL_PROC\` added
$A136: its body does not carry \`$H136_PROC_LINE\` exactly once
$A136: carries a marker line of the procedure
$A136: its body is over 1,200 bytes" "$(h136_cmd_problems "$H136_OLD")"
H136_SHORT="$WORK/h136-short-advance.md"
{ awk '{ print } NR > 1 && $0 == "---" { exit }' <<<"$H136_FM_155" | sed '/^allowed-tools:/ s/$/, Bash(bash scripts\/procedure.sh:*)/'
  printf '\n%s\n' "$H136_SHORT_BODY"; } > "$H136_SHORT"
assert_eq "AC-4 control: C-4's command file, built here from a655175's frontmatter, is silent" "" "$(h136_cmd_problems "$H136_SHORT")"
{ sed '/^allowed-tools:/ s/, Read,/, Bash(bash scripts\/procedure.sh:*), Read, Bash(git:*),/' <<<"$H136_FM_155"
  printf '\n%s\n' "$H136_SHORT_BODY"; } > "$H136_SHORT.x"
assert_eq "AC-4 control: the new entry plus a second, unasked-for entry is not a655175's frontmatter plus one" \
  "$A136: its frontmatter is not the one on a655175 with \`$TOOL_PROC\` added" "$(h136_cmd_problems "$H136_SHORT.x")"
{ printf '%s\n\n%s\n%s\n' "$(cat "$H136_SHORT" | awk 'NR > 1 && $0 == "---" { print; exit } { print }')" \
    "$H136_SHORT_BODY" "$H136_PROC_LINE"; } > "$H136_SHORT.x"
assert_eq "AC-4 control: the procedure line twice is reported" \
  "$A136: its body does not carry \`$H136_PROC_LINE\` exactly once" "$(h136_cmd_problems "$H136_SHORT.x")"
{ cat "$H136_SHORT"; printf '\n**GATES → REVIEW.** kept here by mistake.\n'; } > "$H136_SHORT.x"
assert_eq "AC-4 control: one marker line left in the short file is reported" \
  "$A136: carries a marker line of the procedure" "$(h136_cmd_problems "$H136_SHORT.x")"
{ cat "$H136_SHORT"; awk 'BEGIN { for (i = 0; i < 11; i++) printf "%0100d\n", 0 }'; } > "$H136_SHORT.x"
assert_eq "AC-4 control: a body pushed past 1,200 bytes is reported" \
  "$A136: its body is over 1,200 bytes" "$(h136_cmd_problems "$H136_SHORT.x")"

# ---------------------------------------------------------------------------
describe "HARNESS-136 AC-5: the guards read the procedure through procedure_view"

# h136_split <dir>   Move the fixture's self-contained command file apart as
# the story moves the real one: the frontmatter and C-4's body stay in the
# command file, everything after the frontmatter goes into the procedure file.
h136_split() {
  mkdir -p "$1/.claude/harness"
  awk 'NR > 1 && ($0 == "---" || $0 == "---\r") && !f { f = 1; next } f { print }' "$1/$ADVANCE" > "$1/$PROC"
  { awk '{ print } NR > 1 && ($0 == "---" || $0 == "---\r") { exit }' "$1/$ADVANCE"
    printf '\n%s\n' "$H136_SHORT_BODY"; } > "$1/$ADVANCE.h136"
  mv "$1/$ADVANCE.h136" "$1/$ADVANCE"
}

fresh_case h136-split
h136_split "$d"
assert_eq "AC-5: the compliant fixture moved apart (short command file, procedure file) is still silent" \
  "" "$(procedure_problems "$d")"
fresh_case h136-short
h136_split "$d"; rm -f "$d/$PROC"
assert_eq "AC-5 control: the short command file and no procedure file reports the GATES → REVIEW paragraph missing, and nothing else" \
  "$A: has no \`**GATES → REVIEW.**\` paragraph" "$(procedure_problems "$d")"
fresh_case h136-split-regressed
write_advance "$d" "$GOOD_TOOLS" "${GOOD_STEPS//"$STEP_PHASE"/'`bash scripts/phase.sh show`'}"
h136_split "$d"
assert_eq "AC-5: a regression inside the moved text is still reported, under the command file's name" \
  "$(no_step "$STEP_PHASE")" "$(procedure_problems "$d")"
fresh_case h136-split-tools
write_advance "$d" "${GOOD_TOOLS//"$TOOL_NEEDED"/Read}" "$GOOD_STEPS"
h136_split "$d"
assert_eq "AC-5: the allowed-tools are still read from the command file's frontmatter" \
  "$A: allowed-tools lacks \`$TOOL_NEEDED\`" "$(procedure_problems "$d")"
rt_case h136-split
h136_split "$d"
assert_eq "AC-5: the HARNESS-101 fixture moved apart is still silent for route_problems" "" "$(route_problems "$d")"
rt_case h136-short
h136_split "$d"; rm -f "$d/$PROC"
assert_eq "AC-5 control: for route_problems, the short command file alone has no step 1" \
  "$RL_NO_STEP1" "$(route_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-136 AC-6: complete-story reads the phase's block, and lead-po says where the procedure is"

# HARNESS-156 (story C-4 a, C-5): the lead-po clause reads the section that
# carries C-4 (a)'s pointer to `bash scripts/procedure.sh` once the
# orchestrating section has left lead-po.md for the procedure itself.
H156_LP_HEAD='## When you are dispatched inside a story'

# h136_ac6_problems <root>   One line per AC-6 clause.
h136_ac6_problems() {
  local root="$1" para hit=0
  load "$root/$COMPLETE"
  allowed_tools
  has_entry "$TOOL_PROC" || printf '%s: allowed-tools lacks `%s`\n' "$COMPLETE" "$TOOL_PROC"
  local n=0 l
  for l in "${LN[@]}"; do [ "$l" = "$H136_CS_LINE" ] && n=$((n + 1)); done
  [ "$n" = 1 ] || printf '%s: its body does not carry `%s` exactly once\n' "$COMPLETE" "$H136_CS_LINE"
  para=""
  for l in "${LN[@]}" ""; do
    if blank "$l"; then
      squash "$para"
      case "$Q" in *"$H136_CS_SPAN"*) case "$Q" in *"$H136_CS_SET"*) hit=1 ;; esac ;; esac
      para=""
    else para="$para $l"; fi
  done
  [ "$hit" = 1 ] || printf '%s: does not say to read each phase'"'"'s block with %s on entering it, after `%s`\n' \
    "$COMPLETE" "$H136_CS_SPAN" "$H136_CS_SET"
  load "$root/$LEADPO"
  local on=0 sec=""
  for l in "${LN[@]}"; do
    case "$l" in
      "$H156_LP_HEAD") on=1; continue ;;
      '## '*) [ "$on" = 1 ] && break ;;
    esac
    [ "$on" = 1 ] && sec="$sec $l"
  done
  squash "$sec"
  case "$Q" in *'bash scripts/procedure.sh'*) ;; *) printf '%s: its `%s` does not name `bash scripts/procedure.sh`\n' "$LEADPO" "$H156_LP_HEAD" ;; esac
  return 0
}

assert_eq "AC-6 h136_ac6_problems over the real tree prints nothing: complete-story permits \`$TOOL_PROC\`, carries \`$H136_CS_LINE\` once and says to read each phase's block with $H136_CS_SPAN after \`$H136_CS_SET\`; lead-po's \`$H156_LP_HEAD\` (HARNESS-156: where its orchestrating section was) names \`bash scripts/procedure.sh\`" \
  "" "$(h136_ac6_problems "$REPO_ROOT")"
# The control: each file as on a655175. Every `procedure.sh` in the real
# files is made `nothing.sh`, which in RED changes nothing (a655175 names no
# procedure.sh) and after GREEN takes out exactly what the story added.
d="$WORK/h136-ac6-old"; mkdir -p "$d/.claude/commands" "$d/.claude/agents"
for f in "$COMPLETE" "$LEADPO"; do
  awk '{ while ((k = index($0, "procedure.sh")) > 0) $0 = substr($0, 1, k - 1) "nothing.sh" substr($0, k + 12); print }' \
    "$REPO_ROOT/$f" > "$d/$f"
done
assert_eq "AC-6 control: the files as on a655175 are reported, one line per missing clause (complete-story three, lead-po one)" \
  "$COMPLETE: allowed-tools lacks \`$TOOL_PROC\`
$COMPLETE: its body does not carry \`$H136_CS_LINE\` exactly once
$COMPLETE: does not say to read each phase's block with $H136_CS_SPAN on entering it, after \`$H136_CS_SET\`
$LEADPO: its \`$H156_LP_HEAD\` does not name \`bash scripts/procedure.sh\`" "$(h136_ac6_problems "$d")"
d="$WORK/h136-ac6-new"; mkdir -p "$d/.claude/commands" "$d/.claude/agents"
{ printf -- '---\ndescription: x\nallowed-tools: Read, %s\n---\n\nStory: $ARGUMENTS[0]\n\n%s\n%s\n\n' "$TOOL_PROC" "$H136_SHOW_LINE" "$H136_CS_LINE"
  printf 'Follow exactly the same per-phase procedure as `/advance-story`. On entering\n'
  printf 'each later phase, after `bash scripts/phase.sh set`, read its block with\n'
  printf '`bash scripts/procedure.sh $ARGUMENTS[0]\n--parts phase`.\n'; } > "$d/$COMPLETE"
printf '# lead-po\n\n%s\n\nThe procedure lives in %s; `bash scripts/procedure.sh <id>`\nprints it.\n\n## Next\n' "$H156_LP_HEAD" \
  "$PROC" > "$d/$LEADPO"
assert_eq "AC-6 fixture: complete-story and lead-po as C-4 and C-5 word them, the span wrapped, are silent" \
  "" "$(h136_ac6_problems "$d")"
printf '# lead-po\n\n%s\n\nSee advance-story.\n\n## Elsewhere\n\n`bash scripts/procedure.sh <id>`\n' "$H156_LP_HEAD" > "$d/$LEADPO"
assert_eq "AC-6 fixture: lead-po naming the script outside \`$H156_LP_HEAD\` is reported" \
  "$LEADPO: its \`$H156_LP_HEAD\` does not name \`bash scripts/procedure.sh\`" "$(h136_ac6_problems "$d")"


# ===========================================================================
# HARNESS-150. The two story commands name their first argument $ARGUMENTS[0].
#
# The client counts `$N` from 0 (measured, story Context and `## Notes`, the
# 2026-12-09 probe): `$1` in a command file is the SECOND word typed, and with
# one word it is left as literal text, so `Story: $1` reached every session
# unfilled and the `!` procedure line was handed to the model instead of run.
# `$ARGUMENTS` alone is every word typed, which procedure.sh refuses as a
# usage error. So both files name the story `$ARGUMENTS[0]` (Contract C-1).
#
# THE ORACLES (C-8) are all mechanical, read out of the criteria: the
# placeholder, AC-2's six spans and its count of 8, and AC-3's two reason
# lines. Nothing here is calibrated.
#
# Where each criterion is asserted (C-5):
# - AC-1's procedure line, `phase.sh show` line, frontmatter, marker and
#   size clauses: h136_cmd_problems over the real file, above, with
#   H136_PROC_LINE moved (C-3).
# - AC-2's `!` line and its first span: h136_ac6_problems, above, with
#   H136_CS_LINE and H136_CS_SPAN moved.
# - The `Story:` lines, AC-2's count and its six spans: h150_placeholder_problems.
# - The no-`$1` clause of AC-1 and AC-2, and AC-3: h150_arg_problems. `$1` is
#   a `$` followed by a digit.
# - AC-4: no new assertion; HARNESS-136's AC-1..3 and the procedure_view
#   needles (STEP_BACK, reporting.test.sh's advance-story row) carry it.
#
# Every case runs unconditionally, so the executed count is the same in RED
# and in GREEN. In RED the real-tree assertions are red because the real
# files still hold `$1`; the controls built from the real files pass in RED
# and must still pass after GREEN.

H150_ARG='$ARGUMENTS[0]'
H150_STORY='Story: $ARGUMENTS[0]'
H150_COUNT=8
# AC-2's six spans, each read with its two backticks, read out of the criterion.
H150_SPANS=(
  '`bash scripts/procedure.sh $ARGUMENTS[0] --parts phase`'
  '`bash scripts/procedure.sh $ARGUMENTS[0] --parts head`'
  '`bash scripts/story.sh section $ARGUMENTS[0] <name>`'
  '`bash scripts/procedure.sh $ARGUMENTS[0] --parts <PHASE>`'
  '`bash scripts/plan.sh models $ARGUMENTS[0]`'
  '`bash scripts/plan.sh after $ARGUMENTS[0]`'
)
# AC-3's two reasons, read out. The first takes the `$<n>` it found.
H150_POS_TAIL='which the client counts from 0'
H150_EVERY='passes every word the user typed where one story id is wanted'
h150_pos() { printf '%s: names an argument by position (%s), %s' "$1" "$2" "$H150_POS_TAIL"; }
h150_every() { printf '%s: %s' "$1" "$H150_EVERY"; }

# h150_arg_problems <root>   AC-3 (Contract C-4). Reads exactly advance-story.md
# then complete-story.md under <root>, the whole of each file, frontmatter
# included; never every file under .claude/commands/. Per file: one line for
# the first `$` directly followed by a digit, naming `$` and the whole run of
# digits; then one line if any `$ARGUMENTS` is followed by anything but `[`,
# the end of a line included. A missing file gives `file is missing` alone.
h150_arg_problems() {
  local root="$1" rel f
  for rel in "$ADVANCE" "$COMPLETE"; do
    f="$root/$rel"
    if [ ! -f "$f" ]; then printf '%s: file is missing\n' "$rel"; continue; fi
    awk -v path="$rel" -v tail="$H150_POS_TAIL" -v every="$H150_EVERY" '
      { sub(/\r$/, "") }
      pos == "" && match($0, /\$[0-9]+/) { pos = substr($0, RSTART, RLENGTH) }
      !ev {
        s = $0
        while ((k = index(s, "$ARGUMENTS")) > 0) {
          s = substr(s, k + 10)
          if (substr(s, 1, 1) != "[") { ev = 1; break }
        }
      }
      END {
        if (pos != "") printf "%s: names an argument by position (%s), %s\n", path, pos, tail
        if (ev) printf "%s: %s\n", path, every
      }' "$f"
  done
  return 0
}

# h150_placeholder_problems <root>   AC-1 and AC-2's placeholder clauses
# (Contract C-5), one line per clause broken: each file's body (what follows
# the frontmatter's closing `---`) carries the line `Story: $ARGUMENTS[0]`
# exactly once; complete-story.md holds `$ARGUMENTS[0]` exactly 8 times,
# counted by occurrence, the whole file; and it carries each of AC-2's six
# spans, each on one line, matched as a fixed string.
h150_placeholder_problems() {
  local root="$1" rel f n i l
  for rel in "$ADVANCE" "$COMPLETE"; do
    f="$root/$rel"
    if [ ! -f "$f" ]; then printf '%s: file is missing\n' "$rel"; continue; fi
    n="$(awk -v l="$H150_STORY" '{ sub(/\r$/, "") } f && $0 == l { c++ } NR > 1 && $0 == "---" { f = 1 } END { print c + 0 }' "$f")"
    [ "$n" = 1 ] || printf '%s: its body does not carry `%s` exactly once\n' "$rel" "$H150_STORY"
  done
  f="$root/$COMPLETE"
  [ -f "$f" ] || return 0
  n="$(awk -v a="$H150_ARG" '{ s = $0; while ((k = index(s, a)) > 0) { c++; s = substr(s, k + length(a)) } } END { print c + 0 }' "$f")"
  [ "$n" = "$H150_COUNT" ] \
    || printf '%s: holds `%s` %s times, wants exactly %s\n' "$COMPLETE" "$H150_ARG" "$n" "$H150_COUNT"
  load "$f"
  for i in "${!H150_SPANS[@]}"; do
    n=0
    for l in "${LN[@]}"; do case "$l" in *"${H150_SPANS[$i]}"*) n=1; break ;; esac; done
    [ "$n" = 1 ] || printf '%s: does not carry the span %s\n' "$COMPLETE" "${H150_SPANS[$i]}"
  done
  return 0
}

# h150_old <root>   The two real command files as they stand before this
# story, built under <root>: every `$ARGUMENTS[0]` turned into `$1`, which in
# RED changes nothing and after GREEN takes out exactly what the story put in
# (C-4). lead-po.md comes along so h136_ac6_problems can read the tree.
h150_old() {
  local rel
  mkdir -p "$1/.claude/commands" "$1/.claude/agents"
  for rel in "$ADVANCE" "$COMPLETE"; do
    awk -v a="$H150_ARG" '{ o = ""; s = $0
        while ((k = index(s, a)) > 0) { o = o substr(s, 1, k - 1) "$1"; s = substr(s, k + length(a)) }
        print o s }' "$REPO_ROOT/$rel" > "$1/$rel"
  done
  cp "$REPO_ROOT/$LEADPO" "$1/$LEADPO"
}

# h150_good <root>   Both files compliant by construction, never copied from
# the real tree (which in RED is not compliant). advance-story is C-4's short
# file of HARNESS-136, with a655175's frontmatter plus the procedure tool;
# complete-story is a frontmatter, the two `!` lines, and one line per span,
# so it holds `$ARGUMENTS[0]` exactly 8 times.
h150_good() {
  local s
  mkdir -p "$1/.claude/commands"
  cp "$H136_SHORT" "$1/$ADVANCE"
  { printf -- '---\ndescription: x\nargument-hint: <story-id>\nallowed-tools: Read, %s\n---\n\n%s\n\n%s\n%s\n' \
      "$TOOL_PROC" "$H150_STORY" "$H136_SHOW_LINE" "$H136_CS_LINE"
    for s in "${H150_SPANS[@]}"; do printf '\nRead it with %s, as written.\n' "$s"; done
    printf '\nExtra guidance from nobody.\n'; } > "$1/$COMPLETE"
}

# h150_sub <file> <from> <to>   Every fixed-string <from> in <file> becomes <to>.
h150_sub() {
  awk -v a="$2" -v b="$3" '{ o = ""; s = $0
      while ((k = index(s, a)) > 0) { o = o substr(s, 1, k - 1) b; s = substr(s, k + length(a)) }
      print o s }' "$1" > "$1.h150" && mv "$1.h150" "$1"
}

# ---------------------------------------------------------------------------
describe "HARNESS-150 the real tree: both story commands name the story \$ARGUMENTS[0], and no argument by position"

assert_eq "HARNESS-150 AC-3: h150_arg_problems over the real tree prints nothing: neither command file names an argument by position (\$1 is the client's second word) or passes every word typed" \
  "" "$(h150_arg_problems "$REPO_ROOT")"
assert_eq "HARNESS-150 AC-1, AC-2: h150_placeholder_problems over the real tree prints nothing: \`$H150_STORY\` once in each body, complete-story holds \`$H150_ARG\` exactly $H150_COUNT times and carries each of AC-2's six spans" \
  "" "$(h150_placeholder_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "HARNESS-150 controls: the two files as they stand before this story"

d="$WORK/h150-old"; h150_old "$d"
assert_eq "HARNESS-150 AC-3 control: the real files as before this story give the position line each, with (\$1), advance-story first" \
  "$(h150_pos "$ADVANCE" '$1')
$(h150_pos "$COMPLETE" '$1')" "$(h150_arg_problems "$d")"
assert_eq "HARNESS-150 AC-1 control: advance-story as before this story fails the procedure-line clause of h136_cmd_problems, and only it" \
  "$A136: its body does not carry \`$H136_PROC_LINE\` exactly once" "$(h136_cmd_problems "$d/$ADVANCE")"
assert_eq "HARNESS-150 AC-2 control: complete-story as before this story fails h136_ac6_problems' \`!\` line and first span, and nothing else" \
  "$COMPLETE: its body does not carry \`$H136_CS_LINE\` exactly once
$COMPLETE: does not say to read each phase's block with $H136_CS_SPAN on entering it, after \`$H136_CS_SET\`" \
  "$(h136_ac6_problems "$d")"
assert_eq "HARNESS-150 AC-1, AC-2 control: the files as before this story fail both Story: lines, the count (0 of 8) and each of the six spans, in that order" \
  "$ADVANCE: its body does not carry \`$H150_STORY\` exactly once
$COMPLETE: its body does not carry \`$H150_STORY\` exactly once
$COMPLETE: holds \`$H150_ARG\` 0 times, wants exactly $H150_COUNT
$(for s in "${H150_SPANS[@]}"; do printf '%s: does not carry the span %s\n' "$COMPLETE" "$s"; done)" \
  "$(h150_placeholder_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-150 AC-3: the guard, over fixtures compliant by construction with one thing changed"

d="$WORK/h150-good"; h150_good "$d"
assert_eq "HARNESS-150 fixture: both files compliant by construction give h150_arg_problems nothing" \
  "" "$(h150_arg_problems "$d")"
assert_eq "HARNESS-150 fixture: and h150_placeholder_problems nothing" \
  "" "$(h150_placeholder_problems "$d")"
assert_eq "HARNESS-150 fixture: and its advance-story is silent for h136_cmd_problems" \
  "" "$(h136_cmd_problems "$d/$ADVANCE")"

# h150_case <name>   d := a fresh compliant fixture.
h150_case() { d="$WORK/h150-$1"; rm -rf "$d"; h150_good "$d"; }

h150_case every-word
h150_sub "$d/$ADVANCE" "$H136_PROC_LINE" '!`bash scripts/procedure.sh $ARGUMENTS`'
assert_eq "HARNESS-150 AC-3 control: a \`!\` line passing \`\$ARGUMENTS\` gives the every-word line only" \
  "$(h150_every "$ADVANCE")" "$(h150_arg_problems "$d")"

h150_case dollar-zero
h150_sub "$d/$ADVANCE" "$H150_STORY" 'Story: $0'
assert_eq "HARNESS-150 AC-3 control: \`Story: \$0\` gives the position line only, with (\$0)" \
  "$(h150_pos "$ADVANCE" '$0')" "$(h150_arg_problems "$d")"

h150_case many
h150_sub "$d/$COMPLETE" "${H150_SPANS[1]}" '`bash scripts/procedure.sh $1 --parts head`'
h150_sub "$d/$COMPLETE" "${H150_SPANS[4]}" '`bash scripts/plan.sh models $1 $2`'
h150_sub "$d/$COMPLETE" "${H150_SPANS[5]}" '`bash scripts/plan.sh after $1`'
assert_eq "HARNESS-150 AC-3: \`\$1\` three times and \`\$2\` once in one file give one line for that file, with (\$1)" \
  "$(h150_pos "$COMPLETE" '$1')" "$(h150_arg_problems "$d")"

h150_case first-wins
h150_sub "$d/$COMPLETE" "${H150_SPANS[1]}" '`bash scripts/procedure.sh $2 --parts head`'
h150_sub "$d/$COMPLETE" "${H150_SPANS[5]}" '`bash scripts/plan.sh after $1`'
assert_eq "HARNESS-150 AC-3: the line names the FIRST occurrence in the file (\$2 before \$1 gives (\$2))" \
  "$(h150_pos "$COMPLETE" '$2')" "$(h150_arg_problems "$d")"

h150_case digits
h150_sub "$d/$ADVANCE" "$H150_STORY" 'Story: $10'
assert_eq "HARNESS-150 AC-3: the whole run of digits is named (\$10 gives (\$10))" \
  "$(h150_pos "$ADVANCE" '$10')" "$(h150_arg_problems "$d")"

h150_case both
h150_sub "$d/$COMPLETE" "${H150_SPANS[0]}" '`bash scripts/procedure.sh $ARGUMENTS --parts phase`'
h150_sub "$d/$COMPLETE" "${H150_SPANS[5]}" '`bash scripts/plan.sh after $1`'
assert_eq "HARNESS-150 AC-3: a file with both gives both lines, the position line first though \`\$ARGUMENTS\` comes first in the file" \
  "$(h150_pos "$COMPLETE" '$1')
$(h150_every "$COMPLETE")" "$(h150_arg_problems "$d")"

h150_case eol
printf 'Extra guidance from the user: $ARGUMENTS\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-150 AC-3: \`\$ARGUMENTS\` at the end of a line is the every-word reason" \
  "$(h150_every "$COMPLETE")" "$(h150_arg_problems "$d")"

h150_case index-one
printf 'The second word, if any: $ARGUMENTS[1]\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-150 AC-3: \`\$ARGUMENTS[1]\` names one word and is not reported" \
  "" "$(h150_arg_problems "$d")"

h150_case frontmatter
h150_sub "$d/$ADVANCE" 'argument-hint: <story-id>' 'argument-hint: $1'
assert_eq "HARNESS-150 AC-3: the whole file is read, frontmatter included" \
  "$(h150_pos "$ADVANCE" '$1')" "$(h150_arg_problems "$d")"

h150_case two-files
h150_sub "$d/$ADVANCE" "$H136_PROC_LINE" '!`bash scripts/procedure.sh $ARGUMENTS`'
h150_sub "$d/$COMPLETE" "$H150_STORY" 'Story: $1'
h150_sub "$d/$ADVANCE" "$H150_STORY" 'Story: $1'
assert_eq "HARNESS-150 AC-3: both files offending give advance-story's lines, in reason order, before complete-story's" \
  "$(h150_pos "$ADVANCE" '$1')
$(h150_every "$ADVANCE")
$(h150_pos "$COMPLETE" '$1')" "$(h150_arg_problems "$d")"

h150_case missing
rm -f "$d/$ADVANCE"
h150_sub "$d/$COMPLETE" "$H150_STORY" 'Story: $1'
assert_eq "HARNESS-150 C-4: a missing file gives \`file is missing\` once, and the other file is still read" \
  "$ADVANCE: file is missing
$(h150_pos "$COMPLETE" '$1')" "$(h150_arg_problems "$d")"

h150_case other-commands
printf -- '---\ndescription: x\n---\n\nStory: $1\n\nExtra guidance from the user: $ARGUMENTS\n' > "$d/.claude/commands/plan-story.md"
assert_eq "HARNESS-150 C-4: the guard reads only the two story commands, never another file under .claude/commands/" \
  "" "$(h150_arg_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-150 AC-1, AC-2: the placeholder clauses, over the same fixtures"

h150_case story-twice
printf '\n%s\n' "$H150_STORY" >> "$d/$ADVANCE"
assert_eq "HARNESS-150 AC-1: \`$H150_STORY\` twice in advance-story's body is reported" \
  "$ADVANCE: its body does not carry \`$H150_STORY\` exactly once" "$(h150_placeholder_problems "$d")"

h150_case story-not-whole
h150_sub "$d/$ADVANCE" "$H150_STORY" "$H150_STORY (the id)"
assert_eq "HARNESS-150 AC-1: a \`Story:\` line with more on it is not the whole line" \
  "$ADVANCE: its body does not carry \`$H150_STORY\` exactly once" "$(h150_placeholder_problems "$d")"

h150_case story-in-frontmatter
h150_sub "$d/$COMPLETE" "$H150_STORY" 'Story: the id'
h150_sub "$d/$COMPLETE" 'description: x' "$H150_STORY"
assert_eq "HARNESS-150 AC-2: \`$H150_STORY\` in the frontmatter only is not in the body (the count stays 8: one line moved)" \
  "$COMPLETE: its body does not carry \`$H150_STORY\` exactly once" "$(h150_placeholder_problems "$d")"

h150_case count-nine
printf '\nAgain: %s.\n' "$H150_ARG" >> "$d/$COMPLETE"
assert_eq "HARNESS-150 AC-2: a ninth \`$H150_ARG\` is reported as the count, and nothing else" \
  "$COMPLETE: holds \`$H150_ARG\` 9 times, wants exactly $H150_COUNT" "$(h150_placeholder_problems "$d")"

h150_case count-two-on-a-line
h150_sub "$d/$COMPLETE" 'Extra guidance from nobody.' "Two on a line: $H150_ARG and $H150_ARG."
assert_eq "HARNESS-150 AC-2: the count is by occurrence, not by line (two on one line make 10)" \
  "$COMPLETE: holds \`$H150_ARG\` 10 times, wants exactly $H150_COUNT" "$(h150_placeholder_problems "$d")"

for i in "${!H150_SPANS[@]}"; do
  s="${H150_SPANS[$i]}"
  h150_case "span-$i"
  # The span broken after its placeholder: the count stays 8, only the span goes.
  h150_sub "$d/$COMPLETE" "$s" "${s/"$H150_ARG"/"$H150_ARG"x}"
  assert_eq "HARNESS-150 AC-2: without the span $s (its \`$H150_ARG\` kept), that span alone is reported" \
    "$COMPLETE: does not carry the span $s" "$(h150_placeholder_problems "$d")"
done

h150_case span-placeholder-lost
h150_sub "$d/$COMPLETE" "${H150_SPANS[3]}" '`bash scripts/procedure.sh <id> --parts <PHASE>`'
assert_eq "HARNESS-150 AC-2: a span that loses its placeholder is the count and the span, in that order" \
  "$COMPLETE: holds \`$H150_ARG\` 7 times, wants exactly $H150_COUNT
$COMPLETE: does not carry the span ${H150_SPANS[3]}" "$(h150_placeholder_problems "$d")"

h150_case missing-both
rm -f "$d/$ADVANCE" "$d/$COMPLETE"
assert_eq "HARNESS-150: missing files give \`file is missing\` once each, and nothing else" \
  "$ADVANCE: file is missing
$COMPLETE: file is missing" "$(h150_placeholder_problems "$d")"


# ===========================================================================
# HARNESS-148: a diff-review round takes one RED return, one GREEN dispatch
# and one re-review.
#
# A report carrying both `GATES` and `RED` findings used to be two rounds: the
# GATES fixes made in GATES, the gates re-run and the review re-dispatched,
# then a return to RED, a GREEN, the gates and the review all over again. The
# story makes it one round (Contract C-1, C-2, C-10): the return to RED first,
# the `GATES` findings carried into the GREEN dispatch that follows it, named
# on a `Carried to GREEN:` line in the return's `## Regressions` entry, which
# the RED → GREEN block reads.
#
# `round_problems <root>` is a sibling of route_problems, for the reason given
# there: its needles inside route_problems would add a line to the expected
# value of every HARNESS-101 case, which AC-5 forbids. Same shape (C-4): one
# line `<path>: <reason>` per defect, silent on a compliant tree, always 0.
#
# THE ORACLE (C-5) is mechanical: six reason lines read out of C-4 byte for
# byte (RD_R1..RD_R6) and four kept clauses in route_problems' own line shape.
# Every needle is matched against its region's lines trimmed and joined by one
# space (rflat), so a needle may wrap in the file and its backticks are part
# of it. R1 prints once however many of its needles are missing, and while it
# prints R2, R3 and R5 are not evaluated; the kept clauses are, unless there
# is no step 1. Output order: R4, R1, R2, R3, R5, the kept clauses, R6.
#
# The "today" fixtures carry the three sites VERBATIM as they are at ad7e725
# (step 1 and the skill byte for byte what they were at 4986995, C-0): never
# refreshed from the tree, so they stay the controls after GREEN rewrites it.
#
# Every case runs unconditionally, so the executed count is the same in RED
# and in GREEN; in RED only the real-tree assertion is red (C-5).

RD_PROC=".claude/harness/procedure.md"
RD_R1="$RD_PROC: step 1 does not say a report with GATES and RED findings takes one RED return and one GREEN dispatch"
RD_R2="$RD_PROC: step 1 does not keep one Regressions entry per RED finding"
RD_R3="$RD_PROC: step 1 does not say the GREEN after a combined round is dispatched"
RD_R4="$SKILL: does not say a report with GATES and RED findings is one round"
RD_R5="$RD_PROC: step 1 does not say where a combined round's GATES findings are recorded"
RD_R6="$RD_PROC: RED → GREEN does not read the GATES findings a combined round carried"
RD_N1=('one feature-developer dispatch' 'one return to RED' 'the return to RED comes first' 'not dispatched in GATES' 'brief of the GREEN dispatch')
RD_N2=('its own `## Regressions` entry' 'the output that earns its test')
RD_N3=('never the no-op' 'fixes to make' 'closes with the full gate run')
RD_N4=('is one round' 'takes the return to RED first' 'GREEN dispatch that follows' 'routed by its own label')
RD_N5=('Carried to GREEN:' 'return'"'"'s `## Regressions` entry')
RD_N6=('Carried to GREEN:' '`## Diff review`' 'feature-developer'"'"'s brief')
# C-4, "the clauses step 1 keeps": AC-5's three with no assertion before this
# story, and the AMEND clause. Printed with rl_say, under the command file's
# name, as route_problems prints its step 1 lines.
RD_KEEP=('made in GATES by' 'these steps start over, with a review of the fix' 'is a return to RED, with a `## Regressions` entry' '`## Amendments` question for the user')
RD_RG_START='**RED → GREEN.**'
RD_RG_END='**GREEN → GATES.**'

# rd_all <text> <needle>...   Succeeds when <text> contains every needle.
rd_all() {
  local t="$1" w; shift
  for w in "$@"; do case "$t" in *"$w"*) ;; *) return 1 ;; esac; done
  return 0
}

# rd_after_table   RG := the lines of SEC after its last line beginning `|`,
# up to (not including) the first non-blank line indented by four spaces: the
# paragraph after the route table, stopping at the worked example. No line
# beginning `|` leaves RG empty.
rd_after_table() {
  local i last=-1 l; local -a xs
  RG=""
  mapfile -t xs <<<"$SEC"
  for i in "${!xs[@]}"; do [ "${xs[$i]:0:1}" = "|" ] && last=$i; done
  [ "$last" -ge 0 ] || return 0
  for ((i = last + 1; i < ${#xs[@]}; i++)); do
    l="${xs[$i]}"
    if [ "${l:0:4}" = "    " ] && ! blank "$l"; then break; fi
    RG="$RG"$'\n'"$l"
  done
  return 0
}

# rd_red_green   RG := the loaded lines from the first beginning
# `**RED → GREEN.**` up to (not including) the next beginning
# `**GREEN → GATES.**`, or EOF. No such line leaves RG empty.
rd_red_green() {
  local l on=0
  RG=""
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "${l:0:${#RD_RG_START}}" = "$RD_RG_START" ] && { on=1; RG="$l"; }
      continue
    fi
    [ "${l:0:${#RD_RG_END}}" = "$RD_RG_END" ] && break
    RG="$RG"$'\n'"$l"
  done
  return 0
}

# round_problems <root>   Silent when compliant. Always returns 0.
round_problems() {
  local root="$1" w k k1
  if [ ! -f "$root/$SKILL" ]; then
    printf '%s: file is missing\n' "$SKILL"
  else
    load "$root/$SKILL"
    h2_where '## *Output'
    RG=""
    [ "$HAS_SEC" = 1 ] && rd_after_table
    rflat "$RG"
    rd_all "$F" "${RD_N4[@]}" || printf '%s\n' "$RD_R4"
  fi
  if [ ! -f "$root/$ADVANCE" ]; then
    printf '%s: file is missing\n' "$ADVANCE"
    return 0
  fi
  load <(procedure_view "$root")
  gates_steps
  k1=-1
  for k in "${!SN[@]}"; do [ "${SN[$k]}" = 1 ] && { k1=$k; break; }; done
  if [ "$k1" = "-1" ]; then
    printf '%s\n' "$RD_R1"
  else
    rflat "${ST[$k1]}"
    if ! rd_all "$F" "${RD_N1[@]}"; then
      printf '%s\n' "$RD_R1"
    else
      rd_all "$F" "${RD_N2[@]}" || printf '%s\n' "$RD_R2"
      rd_all "$F" "${RD_N3[@]}" || printf '%s\n' "$RD_R3"
      rd_all "$F" "${RD_N5[@]}" || printf '%s\n' "$RD_R5"
    fi
    for w in "${RD_KEEP[@]}"; do
      case "$F" in *"$w"*) ;; *) rl_say "$ADVANCE" 'GATES → REVIEW step 1' "$w"; printf '\n' ;; esac
    done
  fi
  rd_red_green
  rflat "$RG"
  rd_all "$F" "${RD_N6[@]}" || printf '%s\n' "$RD_R6"
  return 0
}

# --- HARNESS-148: a compliant fixture, by construction -----------------------
# Each needle sits inside one line of the piece that must carry it, so a case
# can take one out with a substitution. The text after each region carries
# every needle again, so a region that ran on would be seen.

RD_OUT_GOOD="$(cat <<'EOF'
## 4. Output

Number findings across all groups. Every finding ends with a route:

| Route | When | What the orchestrator then does |
|---|---|---|
| `GATES` | the fix is in production code | dispatches a feature-developer in GATES |
| `RED` | a test has to be added or changed | sets the phase back to RED |

A report that carries both `GATES` and `RED` findings is one round: the
orchestrator takes the return to RED first and gives the `GATES` findings
to the GREEN dispatch that follows it. Each finding is still routed by its own label.

A Missing-test finding is `RED` by definition.

    2. **A refused write is reported as success** (`scripts/sync.sh:40-52`)
       - **If we skip it:** CI reads an empty stamp.
       - **Route:** GATES
EOF
)"
# After the example, still inside the output section: the four needles.
RD_OUT_AFTER='After the example: is one round; takes the return to RED first; the GREEN dispatch that follows; routed by its own label.'
RD_WHAT="$(cat <<'EOF'
## 5. What happens to a finding

A report with both labels is one round:
the orchestrator takes the return to RED first,
then the GREEN dispatch that follows; each is routed by its own label.
EOF
)"
# The paragraph RD_OUT_GOOD carries after the table, as three lines.
RD_PARA_1='A report that carries both `GATES` and `RED` findings is one round: the'
RD_PARA_2='orchestrator takes the return to RED first and gives the `GATES` findings'
RD_PARA_3='to the GREEN dispatch that follows it. Each finding is still routed by its own label.'

# write_rd_skill <dir> <output-section> [<after-example>] [<what-section>]
write_rd_skill() {
  [ -d "$1/.claude/skills/diff-review" ] || mkdir -p "$1/.claude/skills/diff-review"
  printf -- '---\nname: diff-review\ndescription: Review a diff.\n---\n\n# Diff review\n\n%s\n\n%s\n\n%s\n' \
    "$2" "${3-$RD_OUT_AFTER}" "${4-$RD_WHAT}" > "$1/$SKILL"
}

RD_STEP1_GOOD="$(cat <<'EOF'
1. Review the diff with the `diff-review` skill. Take a report as one round:
   its `GATES` findings go in one feature-developer dispatch, and its `RED`
   findings in one return to RED, each with its own `## Regressions` entry
   and the output that earns its test. With no `RED` finding, the `GATES`
   findings are made in GATES by that dispatch; the tree has changed, so
   these steps start over, with a review of the fix. A `RED` finding
   is a return to RED, with a `## Regressions` entry. With both,
   the return to RED comes first and the `GATES` findings are
   not dispatched in GATES: paste them into the brief of the GREEN dispatch
   that follows, and write `Carried to GREEN: findings 2, 5` in the
   return's `## Regressions` entry. That GREEN is never the no-op the
   return section allows, since it has fixes to make; it closes with the full gate run.
   An `AMEND` finding is an `## Amendments` question for the user.
EOF
)"
# Step 1 saying only the clauses it keeps: no combined round at all.
RD_STEP1_KEPT_ONLY="$(cat <<'EOF'
1. Review the diff with the `diff-review` skill. A `GATES` finding is
   made in GATES by a feature-developer dispatch; the tree has changed, so
   these steps start over, with a review of the fix. A `RED` finding
   is a return to RED, with a `## Regressions` entry.
   An `AMEND` finding is an `## Amendments` question for the user.
EOF
)"
# Step 2 carries every step 1 needle, so step 1 may not run on into it.
RD_STEP2="2. Then the self-test: $(IFS=';'; printf '%s' "${RD_N1[*]};${RD_N2[*]};${RD_N3[*]};${RD_N5[*]};${RD_KEEP[*]}")."

RD_RG_GOOD="$(cat <<'EOF'
**RED → GREEN.** Check the handoff, then dispatch the feature-developer.
If the newest entry in `## Regressions` has a `Carried to GREEN:` line,
read `## Diff review` with `bash scripts/story.sh section $1 "Diff review"`
and paste the findings it names, whole, into the
feature-developer's brief, beside the handoff.
EOF
)"
# The next block carries R6's needles, so the region may not run on into it.
RD_GG='**GREEN → GATES.** Set the phase. A `Carried to GREEN:` line, `## Diff review`, the feature-developer'"'"'s brief.'

# write_rd_advance <dir> <step1> [<red-green-block>]
write_rd_advance() {
  [ -d "$1/.claude/commands" ] || mkdir -p "$1/.claude/commands"
  {
    printf -- '---\ndescription: Move one story forward\n---\n\n'
    printf '%s\n\n%s\n\n' "${3-$RD_RG_GOOD}" "$RD_GG"
    printf '%s Only when every required gate passes.\n\nThen, **in this order**:\n\n' "$PARA_START"
    printf '%s\n%s\n3. `bash scripts/phase.sh set $1 REVIEW`\n\n' "$2" "$RD_STEP2"
    printf '**REVIEW → DONE.** Only once the PR is merged.\n'
  } > "$1/$ADVANCE"
}

rd_case() { # <name>   d := a new compliant HARNESS-148 fixture.
  d="$WORK/round-$1"
  [ -e "$d" ] && rm -rf "${d:?}"
  mkdir -p "$d/.claude/commands" "$d/.claude/skills/diff-review"
  write_rd_skill "$d" "$RD_OUT_GOOD"
  write_rd_advance "$d" "$RD_STEP1_GOOD"
}

# --- the three sites VERBATIM as on ad7e725: the controls --------------------
RD_STEP1_TODAY="$(cat <<'EOF'

1. Start step 2's self-test before the review is dispatched: ask
   `bash scripts/selftest-needed.sh`, and on `run` start the run as step 2
   says, so the review runs beside it. On `skip` there is nothing to start.
   Then review the story's diff and its callers with the `diff-review` skill.
   Dispatch a **fresh** `lead-po` on the DIFF-REVIEW row of `models.conf`,
   with the model that `bash scripts/plan.sh models $1` prints for that row -
   read it there, so a story planned before the row existed still gets it,
   unless the story's `## Model guidance` records a departure for that row,
   which outranks the policy file. It changes no file and
   returns its report. Its brief says a self-test may be running in this
   worktree, so the reviewer writes nothing in the worktree, not even a
   scratch file (an untracked file outside `docs/` and the ignored paths
   moves the work hash and voids that run's record), starts no
   `gates.sh` or `selftest.sh` run in it, and makes any experiment
   in a copy outside the worktree. Paste that report into a `## Diff review` section of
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
   only once the report's last line is `Verdict: Ship.`. A fix the review
   routes while the self-test runs leaves that run running; step 2 says how.
EOF
)"
RD_RG_TODAY="$(cat <<'EOF'
**RED → GREEN.** Check the `## Handoff: RED -> GREEN` section is filled in; if
it is not, the RED phase is not finished. Where the story has negative controls
— the deliberately broken inputs a threshold has to reject — the handoff must
carry their **expected values**, not just the fact that they exist: in RED the
suite failed at import, so no assertion in the file ran and every control is an
unverified claim. Set the phase, then dispatch the **feature-developer** subagent
with the story path, the handoff, and the test command, and tell it to confirm
each recorded control value against the shipped module, to `git add` every
file it created, and to end with the full gate run,
`bash scripts/attest.sh -- bash scripts/gates.sh`. It runs nothing in front of
that run on the tree it closes: no `--fast` run, and no whole-suite test
command that a configured gate runs word for word. It runs the test command
through `bash scripts/attest.sh --` as well unless that command is, word for
word, a configured gate's command in `bash scripts/gates.sh --list` - then the
full run already ran it, and it names the gate in its report. When it returns,
read the files it wrote, then `bash scripts/attest.sh check -- bash scripts/gates.sh`:
`fresh`, `exit: 0` and the log's `All required gates passed` line; and
`bash scripts/attest.sh check -- <test command>` when it ran that too. Run a
command yourself, directly, only when its answer is not `fresh`, and say in the
story which it was; a `fresh` record still has to show `exit: 0` and a passing
verdict.
EOF
)"
RD_OUT_TODAY="$(cat <<'EOF'
## 4. Output

Short sentences, everyday words. Explain a technical term the first time it
appears; the reader may never have seen this code.

Start with `What this change does:` in two or three sentences.

Then the findings, in three groups, skipping any group that is empty:

- **Must fix:** a bug, a security hole, data loss, or something that breaks at
  the stated load.
- **Should fix:** a behaviour with no test that fails when it breaks, a real
  slowdown, duplication, code that should not exist.
- **Nice to have:** a small speed-up, a shorter form.

Number findings across all groups, so the orchestrator can say "fix 2 and 5".
Every finding has five parts: four of explanation, each one or two short
sentences, and a fifth, `**Route:**`, that says where the fix is made. The
route is exactly one of three values, with nothing after it on the line, and a
Nice-to-have carries one too:

| Route | When | What the orchestrator then does |
|---|---|---|
| `GATES` | the fix is in production code or config | dispatches a feature-developer in GATES; the gates run again and the GATES → REVIEW steps start over |
| `RED` | a test has to be added or changed | sets the phase back to RED, with a `## Regressions` entry |
| `AMEND` | an acceptance criterion is in question; the finding names it as `AC-<n>` | stops and puts it to the user; the outcome goes under `## Amendments` |

A Missing-test finding is `RED` by definition. Name in **Fix:** every path the
fix touches: the orchestrator checks the label against those paths.

    2. **A refused write is reported as success** (`scripts/sync.sh:40-52`)
       - **What this is:** The step that copies the story's gate stamp into the branch.
       - **Problem:** It ignores the copy's exit status, so a full disk leaves an
         empty stamp and the script still prints `synced`.
       - **Fix:** Exit non-zero when the copy fails, in `scripts/sync.sh`. One
         line; nothing else changes.
       - **If we skip it:** CI reads an empty stamp and refuses the PR, with nothing
         pointing at the cause.
       - **Route:** GATES

End with exactly one verdict line, last:
EOF
)"

# ---------------------------------------------------------------------------
describe "HARNESS-148 the real tree: one round per diff-review report"

assert_eq "HARNESS-148 AC-1..AC-4, AC-6: round_problems over the real tree prints nothing: diff-review's paragraph after the route table says a report with \`GATES\` and \`RED\` findings \`is one round\`, the orchestrator \`takes the return to RED first\`, the \`GREEN dispatch that follows\` gets the \`GATES\` findings and each is \`routed by its own label\`; GATES → REVIEW step 1 says \`one feature-developer dispatch\`, \`one return to RED\`, \`the return to RED comes first\`, \`not dispatched in GATES\`, \`brief of the GREEN dispatch\`, each \`RED\` finding with \`its own \`## Regressions\` entry\` and \`the output that earns its test\`, the GREEN after it \`never the no-op\` with \`fixes to make\` and \`closes with the full gate run\`, and the findings recorded on a \`Carried to GREEN:\` line in the \`return's \`## Regressions\` entry\`; the RED → GREEN block reads that line and \`## Diff review\` into the \`feature-developer's brief\`; and (AC-5) step 1 still says a \`GATES\` finding is \`made in GATES by\` a dispatch and \`these steps start over, with a review of the fix\`, a \`RED\` finding \`is a return to RED, with a \`## Regressions\` entry\`, and an \`AMEND\` finding is an \`## Amendments\` question for the user" \
  "" "$(round_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "HARNESS-148 the fixture: compliant by construction"

rd_case compliant
assert_eq "HARNESS-148: the compliant fixture is silent" "" "$(round_problems "$d")"

rd_case crlf
for f in "$SKILL" "$ADVANCE"; do
  c="$(cat "$d/$f")"; printf '%s\r\n' "${c//$'\n'/$'\r\n'}" > "$d/$f"
done
assert_eq "HARNESS-148: a CRLF checkout reads the same as an LF one: silent" "" "$(round_problems "$d")"

rd_case wrapped
nl=$'\n'
write_rd_advance "$d" "${RD_STEP1_GOOD//'the return to RED comes first'/"the return to RED${nl}   comes first"}" \
  "${RD_RG_GOOD//"feature-developer's brief"/"feature-developer's${nl}brief"}"
write_rd_skill "$d" "${RD_OUT_GOOD//'is one round'/"is one${nl}round"}"
assert_eq "HARNESS-148: a needle wrapped over a line break in each region still counts: silent" "" "$(round_problems "$d")"

rd_case h136-split
h136_split "$d"
assert_eq "HARNESS-148: the fixture moved apart as HARNESS-136 moves the real files (short command file, procedure file) is still silent" \
  "" "$(round_problems "$d")"
rd_case h136-short
h136_split "$d"; rm -f "$d/$PROC"
assert_eq "HARNESS-148 control: the short command file alone has no step 1 and no RED → GREEN block: R1 and R6, and no kept-clause lines" \
  "$RD_R1
$RD_R6" "$(round_problems "$d")"

for f in "$SKILL" "$ADVANCE"; do
  rd_case "missing-${f##*/}"
  rm -f "${d:?}/${f:?}"
  assert_eq "HARNESS-148: a missing $f gives only \`file is missing\` for it" \
    "$f: file is missing" "$(round_problems "$d")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-148 AC-1, AC-4, AC-6: the three sites as they are today"

rd_case today-all
write_rd_skill "$d" "$RD_OUT_TODAY"
write_rd_advance "$d" "$RD_STEP1_TODAY" "$RD_RG_TODAY"
assert_eq "HARNESS-148 control: all three sites as on ad7e725 give exactly three lines, one per site, in order: the skill, step 1, RED → GREEN" \
  "$RD_R4
$RD_R1
$RD_R6" "$(round_problems "$d")"

rd_case today-step1
write_rd_advance "$d" "$RD_STEP1_TODAY"
assert_eq "HARNESS-148 AC-1 control: step 1 as on 4986995 gives exactly R1 (its kept clauses all hold)" \
  "$RD_R1" "$(round_problems "$d")"

rd_case today-skill
write_rd_skill "$d" "$RD_OUT_TODAY"
assert_eq "HARNESS-148 AC-4 control: the skill's output section as on 4986995 gives exactly R4" \
  "$RD_R4" "$(round_problems "$d")"

rd_case today-red-green
write_rd_advance "$d" "$RD_STEP1_GOOD" "$RD_RG_TODAY"
assert_eq "HARNESS-148 AC-6 control: the RED → GREEN block as on ad7e725 gives exactly R6" \
  "$RD_R6" "$(round_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-148 AC-1, AC-2: step 1 says one round (R1)"

for w in "${RD_N1[@]}"; do
  rd_case "r1-without-${w//[^a-zA-Z]/_}"
  write_rd_advance "$d" "${RD_STEP1_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-148: step 1 without \`$w\` gives exactly R1, once" \
    "$RD_R1" "$(round_problems "$d")"
done

rd_case r1-without-all
s="$RD_STEP1_GOOD"; for w in "${RD_N1[@]}"; do s="${s//"$w"/elsewhere}"; done
write_rd_advance "$d" "$s"
assert_eq "HARNESS-148: step 1 without every R1 needle still gives R1 once" \
  "$RD_R1" "$(round_problems "$d")"

rd_case r1-in-step2-only
write_rd_advance "$d" "$RD_STEP1_KEPT_ONLY"
assert_eq "HARNESS-148: the combined-round words in step 2 and not in step 1 give exactly R1 (R2, R3, R5 wait on it)" \
  "$RD_R1" "$(round_problems "$d")"

rd_case r1-no-step1
write_rd_advance "$d" "${RD_STEP1_GOOD/#1. /- }"
assert_eq "HARNESS-148: no step numbered 1 gives exactly R1, and no kept-clause line" \
  "$RD_R1" "$(round_problems "$d")"

rd_case r1-and-kept
s="${RD_STEP1_GOOD//'the return to RED comes first'/elsewhere}"
write_rd_advance "$d" "${s//'`## Amendments` question for the user'/matter for later}"
assert_eq "HARNESS-148: a kept clause is checked whether or not R1 printed: R1, then the kept-clause line" \
  "$RD_R1
$(rl_say "$ADVANCE" 'GATES → REVIEW step 1' '`## Amendments` question for the user')" "$(round_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-148 AC-2, AC-3, AC-6: one Regressions entry per RED finding (R2), the GREEN dispatched (R3), where the findings are recorded (R5)"

rd_case ac2-control
s="${RD_STEP1_GOOD//'each with its own `## Regressions` entry'/all together}"
write_rd_advance "$d" "${s//'and the output that earns its test'/and nothing else}"
assert_eq "HARNESS-148 AC-2 control: the combined round said, the per-finding \`## Regressions\` clause dropped, gives exactly R2" \
  "$RD_R2" "$(round_problems "$d")"

rd_case ac3-control
s="${RD_STEP1_GOOD//'That GREEN is never the no-op the'/Then}"
write_rd_advance "$d" "${s//'return section allows, since it has fixes to make; it closes with the full gate run.'/carry on.}"
assert_eq "HARNESS-148 AC-3 control: step 1 without the sentence about the GREEN that follows gives exactly R3" \
  "$RD_R3" "$(round_problems "$d")"

rd_case ac6-control-step1
s="${RD_STEP1_GOOD//'that follows, and write `Carried to GREEN: findings 2, 5` in the'/that follows.}"
write_rd_advance "$d" "${s//"return's \`## Regressions\` entry. "/}"
assert_eq "HARNESS-148 AC-6 control: step 1 saying the combined round but not where its findings are recorded gives exactly R5 (step 2 carries \`Carried to GREEN:\` and does not count)" \
  "$RD_R5" "$(round_problems "$d")"

# rd_one_each <expected-line> <needle>...   One case per needle: step 1
# without it gives exactly <expected-line>.
rd_one_each() {
  local e="$1" w; shift
  for w in "$@"; do
    rd_case "one-${w//[^a-zA-Z]/_}"
    write_rd_advance "$d" "${RD_STEP1_GOOD//"$w"/elsewhere}"
    assert_eq "HARNESS-148: step 1 without \`$w\` gives exactly its one line" \
      "$e" "$(round_problems "$d")"
  done
}
rd_one_each "$RD_R2" "${RD_N2[@]}"
rd_one_each "$RD_R3" "${RD_N3[@]}"
rd_one_each "$RD_R5" "${RD_N5[@]}"

rd_case r2-and-r3
s="${RD_STEP1_GOOD//'the output that earns its test'/elsewhere}"
write_rd_advance "$d" "${s//'fixes to make'/elsewhere}"
assert_eq "HARNESS-148: R2 and R3 are independent: a step missing both gives two lines, R2 then R3" \
  "$RD_R2
$RD_R3" "$(round_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-148 AC-5: the clauses step 1 keeps"

for w in "${RD_KEEP[@]}"; do
  rd_case "kept-without-${w//[^a-zA-Z]/_}"
  write_rd_advance "$d" "${RD_STEP1_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-148 AC-5: step 1 without \`$w\` gives exactly its one line" \
    "$(rl_say "$ADVANCE" 'GATES → REVIEW step 1' "$w")" "$(round_problems "$d")"
done

# ---------------------------------------------------------------------------
describe "HARNESS-148 AC-4: the skill's paragraph after the route table (R4)"

for w in "${RD_N4[@]}"; do
  rd_case "r4-without-${w//[^a-zA-Z]/_}"
  write_rd_skill "$d" "${RD_OUT_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-148 AC-4: the paragraph without \`$w\` gives exactly R4 (after the example and section 5 carry it)" \
    "$RD_R4" "$(round_problems "$d")"
done

rd_case r4-section5-only
o="${RD_OUT_GOOD//"$RD_PARA_1"$'\n'"$RD_PARA_2"$'\n'"$RD_PARA_3"/}"
write_rd_skill "$d" "$o" ""
assert_eq "HARNESS-148 AC-4: the words in \`## 5. What happens to a finding\` only give exactly R4" \
  "$RD_R4" "$(round_problems "$d")"

rd_case r4-after-example-only
write_rd_skill "$d" "$o"
assert_eq "HARNESS-148 AC-4: the words after the worked example only (still the output section) give exactly R4" \
  "$RD_R4" "$(round_problems "$d")"

rd_case r4-before-table
write_rd_skill "$d" "${o//'Every finding ends with a route:'/"$RD_PARA_1"$'\n'"$RD_PARA_2"$'\n'"$RD_PARA_3"}"
assert_eq "HARNESS-148 AC-4: the paragraph before the route table, not after it, gives exactly R4" \
  "$RD_R4" "$(round_problems "$d")"

rd_case r4-no-table
o="$(printf '%s\n' "$RD_OUT_GOOD" | awk '!/^\|/')"
write_rd_skill "$d" "$o"
assert_eq "HARNESS-148 AC-4: an output section with no table is an empty region: exactly R4" \
  "$RD_R4" "$(round_problems "$d")"

rd_case r4-no-output
write_rd_skill "$d" "${RD_OUT_GOOD//'## 4. Output'/'## 4. What to write'}"
assert_eq "HARNESS-148 AC-4: no \`## \` heading ending \`Output\` gives exactly R4 (the later sections do not stand in)" \
  "$RD_R4" "$(round_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-148 AC-6: the RED → GREEN block reads the carried findings (R6)"

for w in "${RD_N6[@]}"; do
  rd_case "r6-without-${w//[^a-zA-Z]/_}"
  write_rd_advance "$d" "$RD_STEP1_GOOD" "${RD_RG_GOOD//"$w"/elsewhere}"
  assert_eq "HARNESS-148 AC-6: RED → GREEN without \`$w\` gives exactly R6 (GREEN → GATES carries it)" \
    "$RD_R6" "$(round_problems "$d")"
done

rd_case r6-after-marker-only
write_rd_advance "$d" "$RD_STEP1_GOOD" '**RED → GREEN.** Check the handoff, then dispatch the feature-developer.'
assert_eq "HARNESS-148 AC-6: the RED → GREEN needles after the \`**GREEN → GATES.**\` marker only give exactly R6" \
  "$RD_R6" "$(round_problems "$d")"

rd_case r6-no-block
write_rd_advance "$d" "$RD_STEP1_GOOD" "${RD_RG_GOOD//"$RD_RG_START"/'**RED, then GREEN.**'}"
assert_eq "HARNESS-148 AC-6: no line beginning \`**RED → GREEN.**\` gives exactly R6" \
  "$RD_R6" "$(round_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-148: the output order"

rd_case order
s="$RD_STEP1_GOOD"
for w in 'the output that earns its test' 'fixes to make' 'Carried to GREEN:' "${RD_KEEP[@]}"; do s="${s//"$w"/elsewhere}"; done
write_rd_skill "$d" "$RD_OUT_TODAY"
write_rd_advance "$d" "$s" "$RD_RG_TODAY"
assert_eq "HARNESS-148: every line at once prints R4, R2, R3, R5, the four kept clauses in C-4's order, then R6" \
  "$RD_R4
$RD_R2
$RD_R3
$RD_R5
$(for w in "${RD_KEEP[@]}"; do rl_say "$ADVANCE" 'GATES → REVIEW step 1' "$w"; printf '\n'; done)
$RD_R6" "$(round_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-164: complete-story continues a story from the phase it is in, names
# the one-phase command, and holds every reason to stop and ask, pinned whole.
#
# All three oracles are mechanical (Contract C-6): the text below is copied
# from Contract C-1, C-2 and C-4 and never reworded here. Three guards, each
# run over REPO_ROOT, where it must print nothing, and over fixtures built
# from the same text with one thing changed, where it must print exactly the
# lines it owes:
# - h164_start_problems (AC-1): C-1's paragraph, by whole lines and as a whole.
# - h164_stop_problems (AC-2): the stop list, from its opening line to its
#   closing one, compared whole. One comparison covers a dropped item, an
#   added "unless", a reordering and a ninth item, so there is no assertion
#   per item.
# - h164_one_phase_problems (AC-4): C-4's line. AC-4's other clauses are
#   HARNESS-136's and HARNESS-150's assertions, above, unchanged.
#
# None of this pins that an orchestrator follows the text (story, C-6).

H164_START=(); mapfile -t H164_START <<'TEXT'
**Start where the story is.** The block printed above is the one that
leaves the story's current phase, so a story at RED, GREEN or GATES is
continued from there and not started again. First read what the story
already records for the phase it is in, and do only what is missing.
A dispatch whose result is in the story, and whose runs
`bash scripts/attest.sh check` calls `fresh` with the `exit:` its block
asks for, is not made again.
A phase with no such record has not finished, whatever the frontmatter
says: finish it before you leave it.
A story at REVIEW or DONE is not driven: report its phase and its PR,
relay `bash scripts/plan.sh <id>` as printed, and stop.
TEXT

H164_ONE='To move one phase and stop, the user runs `/advance-story <id>` instead.'

H164_STOP_FROM='Stop and ask the user only when:'
H164_STOP_TO='Never resolve one of those by guessing in order to keep the loop running.'
# The list as C-2 writes it: 16 lines, 854 bytes, cksum 3868551236.
H164_STOP=(); mapfile -t H164_STOP <<'TEXT'
Stop and ask the user only when:

- an acceptance criterion is ambiguous and the readings lead to different code;
- a required gate fails in a way that needs a product decision, or reports
  `BLOCKED` for anything other than a tool you can install;
- the epic's done-when needs something no story so far delivers, so this story
  has to close the gap;
- the tests turn out to be wrong, so the story must return to RED;
- the story is bigger than one cycle and needs splitting;
- something outside the story is broken and fixing it would exceed this scope;
- a diff-review finding is routed `AMEND`: the criterion is the user's to
  change, under `## Amendments`;
- an ADJUDICATE dispatch upholds a claim against an acceptance criterion:
  the amendment is the user's to approve.

Never resolve one of those by guessing in order to keep the loop running.
TEXT
# The list before this story, C-2's baseline: 12 lines, 631 bytes, cksum
# 2735853091. A literal, for the control: no commit is read.
H164_STOP_OLD=(); mapfile -t H164_STOP_OLD <<'TEXT'
Stop and ask the user only when:

- an acceptance criterion is ambiguous and the readings lead to different code;
- a required gate fails in a way that needs a product decision, or reports
  `BLOCKED` for anything other than a tool you can install;
- the epic's done-when needs something no story so far delivers, so this story
  has to close the gap;
- the tests turn out to be wrong, so the story must return to RED;
- the story is bigger than one cycle and needs splitting;
- something outside the story is broken and fixing it would exceed this scope.

Never resolve one of those by guessing in order to keep the loop running.
TEXT

h164_lacks() { printf '%s: does not carry exactly once, as a whole line: %s' "$COMPLETE" "$1"; }
H164_UNORDERED="$COMPLETE: \`Start where the story is.\` is not one paragraph of its ${#H164_START[@]} lines, in order"
# h164_differs <n> <has> <wants>   The stop list's one report line.
h164_differs() { printf '%s: its stop list differs at line %s: has [%s], wants [%s]' "$COMPLETE" "$1" "$2" "$3"; }
H164_END='(end of the list)'

# h164_start_problems <root>   AC-1. One line per line of C-1 that the file
# does not carry exactly once as a whole line. With all of them there once, one
# line unless they stand together in C-1's order as a paragraph of their own:
# nothing between them, a blank line (or an end of the file) on either side.
h164_start_problems() {
  local f="$1/$COMPLETE" i j n bad=0 first
  local -a pos=()
  if [ ! -f "$f" ]; then printf '%s: file is missing\n' "$COMPLETE"; return 0; fi
  load "$f"
  for i in "${!H164_START[@]}"; do
    n=0
    for j in "${!LN[@]}"; do [ "${LN[$j]}" = "${H164_START[$i]}" ] && { n=$((n + 1)); pos[$i]=$j; }; done
    [ "$n" = 1 ] || { bad=1; h164_lacks "${H164_START[$i]}"; printf '\n'; }
  done
  [ "$bad" = 0 ] || return 0
  first="${pos[0]}"
  for i in "${!pos[@]}"; do [ "${pos[$i]}" = "$((first + i))" ] || bad=1; done
  [ "$first" = 0 ] || blank "${LN[$((first - 1))]}" || bad=1
  n=$((first + ${#H164_START[@]}))
  [ "$n" -ge "${#LN[@]}" ] || blank "${LN[$n]}" || bad=1
  [ "$bad" = 0 ] || printf '%s\n' "$H164_UNORDERED"
  return 0
}

# h164_stop_problems <root>   AC-2. The lines from the one exactly
# H164_STOP_FROM to the one exactly H164_STOP_TO, both included, against
# H164_STOP, whole: silent when equal, else one line naming the first line
# that differs. With no closing line the extract runs to the end of the file;
# a second opening line opens it again. Both then differ.
h164_stop_problems() {
  local f="$1/$COMPLETE" l i n on=0 has wants
  local -a got=()
  if [ ! -f "$f" ]; then printf '%s: file is missing\n' "$COMPLETE"; return 0; fi
  load "$f"
  for l in "${LN[@]}"; do
    [ "$l" = "$H164_STOP_FROM" ] && on=1
    [ "$on" = 1 ] && got+=("$l")
    [ "$l" = "$H164_STOP_TO" ] && on=0
  done
  n=${#got[@]}; [ "$n" -ge "${#H164_STOP[@]}" ] || n=${#H164_STOP[@]}
  for ((i = 0; i < n; i++)); do
    has="${got[$i]-$H164_END}"; wants="${H164_STOP[$i]-$H164_END}"
    [ "$has" = "$wants" ] || { h164_differs "$((i + 1))" "$has" "$wants"; printf '\n'; return 0; }
  done
  return 0
}

# h164_one_phase_problems <root>   AC-4. C-4's line, exactly once.
h164_one_phase_problems() {
  local f="$1/$COMPLETE" l n=0
  if [ ! -f "$f" ]; then printf '%s: file is missing\n' "$COMPLETE"; return 0; fi
  load "$f"
  for l in "${LN[@]}"; do [ "$l" = "$H164_ONE" ] && n=$((n + 1)); done
  [ "$n" = 1 ] || { h164_lacks "$H164_ONE"; printf '\n'; }
  return 0
}

# h164_case <name>   d := a root holding complete-story.md, compliant by
# construction from FX_START, FX_ONE and FX_STOP, which a case changes first
# and h164_reset puts back. Every name is used once, so no case finds
# another's file. The prose around them mentions each site in other words, so
# a guard matching a part of a line would be satisfied by it.
h164_reset() { FX_START=("${H164_START[@]}"); FX_STOP=("${H164_STOP[@]}"); FX_ONE=("$H164_ONE"); }
h164_case() {
  d="$WORK/h164-$1"; mkdir -p "$d/.claude/commands"
  { printf -- '---\ndescription: x\n---\n\nRun it as `/advance-story` does.\n\n'
    [ "${#FX_START[@]}" = 0 ] || printf '%s\n' "${FX_START[@]}"
    printf '\n'
    [ "${#FX_ONE[@]}" = 0 ] || printf '%s\n' "${FX_ONE[@]}"
    printf '\n- `BLOCKED` is one of the reasons to stop and ask.\n\n'
    [ "${#FX_STOP[@]}" = 0 ] || printf '%s\n' "${FX_STOP[@]}"
    printf '\nBetween phases, say which one you enter.\n'; } > "$d/$COMPLETE"
  h164_reset
}
h164_reset

# ---------------------------------------------------------------------------
describe "HARNESS-164 the real tree: complete-story starts from the story's phase, names the one-phase command, and holds the whole stop list"

assert_eq "HARNESS-164 AC-1: h164_start_problems over the real tree prints nothing: complete-story holds C-1's paragraph, each line once, in order: a story at RED, GREEN or GATES is continued, one at REVIEW or DONE is not driven" \
  "" "$(h164_start_problems "$REPO_ROOT")"
assert_eq "HARNESS-164 AC-2: h164_stop_problems over the real tree prints nothing: the stop list is C-2's text exactly, eight items and nothing else" \
  "" "$(h164_stop_problems "$REPO_ROOT")"
assert_eq "HARNESS-164 AC-4: h164_one_phase_problems over the real tree prints nothing: complete-story names \`/advance-story <id>\` as the way to move one phase and stop, once" \
  "" "$(h164_one_phase_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "HARNESS-164 the fixture: compliant by construction"

h164_case good
assert_eq "HARNESS-164 fixture: C-1's paragraph as written is silent" "" "$(h164_start_problems "$d")"
assert_eq "HARNESS-164 fixture: C-2's list as written is silent" "" "$(h164_stop_problems "$d")"
assert_eq "HARNESS-164 fixture: C-4's line as written is silent" "" "$(h164_one_phase_problems "$d")"

d="$WORK/h164-no-file"; mkdir -p "$d"
assert_eq "HARNESS-164: with no complete-story.md each of the three guards says so, once" \
  "$COMPLETE: file is missing
$COMPLETE: file is missing
$COMPLETE: file is missing" "$(h164_start_problems "$d"; h164_stop_problems "$d"; h164_one_phase_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-164 AC-1 controls: the paragraph with one thing changed"

for i in "${!H164_START[@]}"; do
  unset "FX_START[$i]"
  h164_case "start-without-$i"
  assert_eq "HARNESS-164 AC-1 control: without line $((i + 1)) of the paragraph, exactly the one line naming it" \
    "$(h164_lacks "${H164_START[$i]}")" "$(h164_start_problems "$d")"
done

FX_START[7]="${H164_START[9]}"; FX_START[8]="${H164_START[10]}"; FX_START[9]="${H164_START[7]}"; FX_START[10]="${H164_START[8]}"
h164_case start-swapped
assert_eq "HARNESS-164 AC-1 control: its last two sentences swapped, every line still there once, is reported as out of order" \
  "$H164_UNORDERED" "$(h164_start_problems "$d")"

FX_START[4]="${H164_START[4]}"$'\n'"unless the user is waiting, and whose runs"
h164_case start-extra-line
assert_eq "HARNESS-164 AC-1 control: a line put inside the paragraph is reported" \
  "$H164_UNORDERED" "$(h164_start_problems "$d")"

FX_START[10]="${H164_START[10]}"$'\n'"Unless the user says otherwise."
h164_case start-tail
assert_eq "HARNESS-164 AC-1 control: a line added at the paragraph's end is reported" \
  "$H164_UNORDERED" "$(h164_start_problems "$d")"

FX_START[10]="${H164_START[10]} Or go on."
h164_case start-longer
assert_eq "HARNESS-164 AC-1 control: a line with more after it is not the whole line" \
  "$(h164_lacks "${H164_START[10]}")" "$(h164_start_problems "$d")"

FX_ONE=("$H164_ONE" "" "${H164_START[6]}")
h164_case start-twice
assert_eq "HARNESS-164 AC-1 control: a line of the paragraph a second time elsewhere is reported" \
  "$(h164_lacks "${H164_START[6]}")" "$(h164_start_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-164 AC-2 controls: the stop list with one thing changed"

FX_STOP=("${H164_STOP_OLD[@]}")
h164_case stop-old
assert_eq "HARNESS-164 AC-2 control: the six items as before this story fail, at the sixth, whose full stop is now a semicolon" \
  "$(h164_differs 10 "${H164_STOP_OLD[9]}" "${H164_STOP[9]}")" "$(h164_stop_problems "$d")"

# Each item removed whole: <index of its first line>:<its lines>.
for w in 2:1 3:2 5:2 7:1 8:1 9:1 10:2 12:2; do
  i="${w%:*}"; n="${w#*:}"
  for ((j = i; j < i + n; j++)); do unset "FX_STOP[$j]"; done
  h164_case "stop-without-$i"
  assert_eq "HARNESS-164 AC-2 control: without the item \`${H164_STOP[$i]}\`, the list differs where it stood" \
    "$(h164_differs "$((i + 1))" "${H164_STOP[$((i + n))]}" "${H164_STOP[$i]}")" "$(h164_stop_problems "$d")"
done

unset 'FX_STOP[4]'
h164_case stop-half-item
assert_eq "HARNESS-164 AC-2 control: the \`BLOCKED\` item without its second line (DV-1's mutation) differs at that line" \
  "$(h164_differs 5 "${H164_STOP[5]}" "${H164_STOP[4]}")" "$(h164_stop_problems "$d")"

w='- the tests turn out to be wrong, so the story must return to RED, unless the fix is small;'
FX_STOP[7]="$w"
h164_case stop-unless
assert_eq "HARNESS-164 AC-2 control: an added \"unless\" differs at its item" \
  "$(h164_differs 8 "$w" "${H164_STOP[7]}")" "$(h164_stop_problems "$d")"

FX_STOP[7]="${H164_STOP[8]}"; FX_STOP[8]="${H164_STOP[7]}"
h164_case stop-reordered
assert_eq "HARNESS-164 AC-2 control: two items in the other order differ at the first of them" \
  "$(h164_differs 8 "${H164_STOP[8]}" "${H164_STOP[7]}")" "$(h164_stop_problems "$d")"

FX_STOP[13]="${H164_STOP[13]}"$'\n''- the run has taken long.'
h164_case stop-ninth
assert_eq "HARNESS-164 AC-2 control: a ninth item differs where the list should end" \
  "$(h164_differs 15 '- the run has taken long.' '')" "$(h164_stop_problems "$d")"

unset 'FX_STOP[0]'
h164_case stop-no-opening
assert_eq "HARNESS-164 AC-2 control: without its opening line there is no list" \
  "$(h164_differs 1 "$H164_END" "$H164_STOP_FROM")" "$(h164_stop_problems "$d")"

unset 'FX_STOP[15]'
h164_case stop-no-closing
assert_eq "HARNESS-164 AC-2 control: without its closing line the extract runs on and differs there" \
  "$(h164_differs 16 '' "$H164_STOP_TO")" "$(h164_stop_problems "$d")"

FX_STOP=("${H164_STOP[@]}" "" "${H164_STOP[@]}")
h164_case stop-twice
assert_eq "HARNESS-164 AC-2 control: a second list after the first is part of the extract" \
  "$(h164_differs 17 "$H164_STOP_FROM" "$H164_END")" "$(h164_stop_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-164 AC-4 controls: the one-phase command's line"

FX_ONE=()
h164_case one-missing
assert_eq "HARNESS-164 AC-4 control: without the line, exactly one report line" \
  "$(h164_lacks "$H164_ONE")" "$(h164_one_phase_problems "$d")"

FX_ONE=("$H164_ONE" "" "$H164_ONE")
h164_case one-twice
assert_eq "HARNESS-164 AC-4 control: the line twice is reported, once" \
  "$(h164_lacks "$H164_ONE")" "$(h164_one_phase_problems "$d")"

FX_ONE=("$H164_ONE Never do.")
h164_case one-longer
assert_eq "HARNESS-164 AC-4 control: the line with more after it is not the whole line" \
  "$(h164_lacks "$H164_ONE")" "$(h164_one_phase_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-167. GATES → REVIEW step 2 asks where the self-test runs; on `ci`
# the REVIEW → DONE block makes the orchestrator read the Windows job's check
# before the pull request is called ready.
#
# THE ORACLES (Contract C-7) are mechanical: the texts below are C-2's, C-3's
# and C-4's, copied and never reworded, compared by whole lines in what
# scripts/procedure.sh prints (`$1` already the story's id), as the
# orchestrator is shown them. No suite can show that one obeys them; DV-2 is
# that observation.
#
# Each guard runs over the real procedure file, where it must print nothing,
# and over a file this suite writes, compliant by construction, with one thing
# changed, where it must print exactly the lines it owes.
#
# H167_STEP2 is step 2 as this story's base (release 188) has it, whole, its
# one split line already in its two halves, with C-2's nine new lines between
# them. h167_base_problems asks of the 114 base lines only that each is there
# after the one before it, so a later story may add to the step; one that
# rewrites a line changes it here too.
H167_WHERE=(); mapfile -t H167_WHERE <<'TEXT'
   on the same answer.
   On `run`, ask where it runs before anything else:
   `bash scripts/selftest-needed.sh --where`. On `ci` (exit 1, a line
   beginning `selftest-where: ci`) start no self-test here, the `--floors`
   suites included: the `selftest-windows` job runs the selection on the
   pull request. Paste its line into `## Notes` as
   `- Self-test left to CI at GATES → REVIEW (<date>): selftest-where: ci — ...`
   and go on to step 3 on step 1's `Verdict: Ship.` alone; step 7 reads
   the job. Anything else is `local`: the rest of this step, as written.
   Cases (b) and (c) below stay local whatever it answers.
   On `run`, first ask
TEXT
H167_STEP7=(); mapfile -t H167_STEP7 <<'TEXT'
7. Where the last self-test line in `## Notes` says it was left to CI, the
   pull request is not ready until REVIEW → DONE's `selftest-windows`
   paragraph is done: `bash scripts/procedure.sh $1 --parts REVIEW` prints it.
TEXT
H167_READ=(); mapfile -t H167_READ <<'TEXT'
Where the last self-test line in `## Notes` says it was left to CI, the pull
request is not ready until the `selftest-windows` check has concluded
`success` on its head commit and that run's log holds
`N harness suite(s) passed.`. Wait with one command that returns when the
check concludes, not a poll. `skipped`, `cancelled`, a check that never
reports, and a `success` whose log lacks that line (the job ran no suite)
are not success: each is a CI failure on the open pull request, as below.
Write
`- selftest-windows (<date>): success on <head commit>, <run URL>, <duration>, <that line>`
in `## Notes`, uncommitted until the story's next commit, a fix or the
REVIEW → DONE commit: a commit of its own would start the job again. After
a fix, read the check again on the new head. This procedure requires the
check; GitHub requires it only if the repository has a rule that does.
TEXT
H167_SENTENCE='This procedure requires the check; GitHub requires it only if the repository has a rule that does.'
H167_BASE=(); mapfile -t H167_BASE <<'TEXT'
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
   on the same answer.
   On `run`, first ask
   `bash scripts/selftest-needed.sh --floors`: it names the suites whose
   floor line this story's diff changed, and `floors`, the suite that
   checks the copied table, when the change is in `floors.conf`. Run each
   suite it names on its own, `bash scripts/selftest.sh <suite>`, one after
   another, each detached as the `--changed` run below is and each ended
   before the next starts, and all of them before the `--changed` run
   starts. A single suite does not wait in the machine queue, and it
   enforces its own floor. Paste each run's last line into `## Notes`. A
   suite that fails there would fail the `--changed` run too, much later:
   it takes GATES' own routes now (the feature-developer, or RED if a test
   is wrong), and you do not start the `--changed` run on that tree. When
   `--floors` names none (exit 1), go straight on. The `--changed` run
   still selects and runs these suites; nothing is taken out of it. Then
   `SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` — the suites this
   story's diff can break, once, while the story is still at GATES.
   `selftest-needed.sh --suites` chooses them: a suite that mentions a
   changed path and does not declare it `fixture-only`, a changed suite
   itself, the five tree-scanning suites for the paths they scan, and every
   suite when a path cannot be placed or the library or a fixture conf changed; the full run's
   floors audit runs first. CI runs every suite, and one the story never
   touched can still fail on its change: a
   line number another suite pins, a floor, a value an upstream suite
   asserts. Run
   `bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`
   yourself, detached: the Bash tool's `run_in_background` with its longest
   timeout, so that a tool timeout cannot kill it. Until it exits, no other
   `gates.sh` or `selftest.sh` run starts in this worktree: not `gates.sh`,
   not a second self-test. The diff review of step 1 may run beside it,
   and `bash scripts/run-status.sh` only reads. The session is told when the
   run exits; do not poll for it. Then check it with
   `bash scripts/attest.sh check -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed`,
   requiring `fresh` and `exit: 0`. What to expect: CI's whole job takes about 2-4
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
   If step 1's review routes a fix while this run is going, the running
   self-test is not stopped: on this host stopping a background run does
   not end it. The fix is dispatched at once, and the running run's record
   is not read for a verdict unless the fix moved no gated path: a fix that
   moves one moves the tree under the run, so
   `bash scripts/attest.sh check` answers `void` or `stale` for it. The
   record is `fresh` only if the fix moved no gated path (a fix to `docs/`
   alone), and then the record stands. The fix dispatch's brief says it
   starts no `gates.sh` or `selftest.sh` run while the old run holds the
   lock, and returns after its edits. No `gates.sh` or `selftest.sh` run that checks the fix starts
   while the old self-test runs - not the fix dispatch's own, not
   `bash scripts/gates.sh`, not the new self-test: each is
   refused, not queued, by this worktree's run lock until the old run
   exits. Start `bash scripts/gates.sh` when the session is told the old
   run exited, with no retry loop and no polling, and these steps start
   over with a new self-test. A fix routed `RED` goes the same way in two
   dispatches: the test-developer makes its edits and returns, with no
   runs. When the session is told the old run exited, dispatch the
   test-developer again for the runs the return owes - the attested red,
   the earning mutation, and `bash scripts/gates.sh --fast` - and
   `bash scripts/gates.sh` comes only after GREEN, as "these steps start
   over" already means.
   Being "told" covers only a run this session started. When a start is
   refused by the run lock, or the session resumes with a run in flight,
   ask `bash scripts/run-status.sh` once, tell the user
   `running since <time>` with the time it prints, and stop there. When a
   later ask answers `idle`, the run has exited, and its record is checked
   as usual. One ask is not a loop, so "no retry loop" stands.
   Go on to step 3 only
   with both `Verdict: Ship.` from step 1 and a `fresh` record with
   `exit: 0` from this run.
   The full run, `SELFTEST_JOBS=4 bash scripts/selftest.sh`, is still the
   option, run, attested and checked the same way in place of the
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
TEXT
H167_STEP6_LAST='   acceptance criteria with the test that covers each.'
H167_READ_AFTER='refuses to call the story DONE.'
H167_READ_BEFORE='While the story is at REVIEW'

h167_lacks() { printf '%s: does not hold exactly once, as a whole line: %s\n' "$1" "$2"; }
h167_gone() { printf 'step 2: a line it had is gone, changed or out of order: %s\n' "$1"; }
H167_WHERE_UNORDERED='step 2: the --where lines do not stand together, in order'
H167_STEP7_PLACE='GATES → REVIEW: step 7 is not its three lines directly after step 6, then a blank line'
H167_READ_PLACE='REVIEW → DONE: the selftest-windows paragraph is not its lines together, a paragraph of its own between the CI timings and the PR feedback'

# h167_print <procedure file> <part>   LN := what procedure.sh prints of that
# part for a story at GATES, CRs stripped.
h167_print() { h136_use "$1"; h136_run F-GATES --parts "$2"; load "$H136_OUT"; }

# h167_step2   LN := LN's step 2 alone: from the line beginning `2. ` that asks
# selftest-needed.sh to the line before the one beginning `3. `.
h167_step2() {
  local l on=0
  local -a got=()
  for l in "${LN[@]}"; do
    [ "${l:0:35}" = '2. `bash scripts/selftest-needed.sh' ] && on=1
    [ "${l:0:3}" = '3. ' ] && on=0
    [ "$on" = 1 ] && got+=("$l")
  done
  LN=("${got[@]}")
}

# h167_block <where> <line...>   LN holds each line exactly once, one after
# another. H167_AT := the first's index, or -1; one report line per line that is not
# there exactly once. TOGETHER := 1 when nothing stands between them.
h167_block() {
  local where="$1" w j n i=0 bad=0 prev=-1; shift
  H167_AT=-1; TOGETHER=1
  for w in "$@"; do
    w="${w//\$1/F-GATES}"; n=0
    for j in "${!LN[@]}"; do [ "${LN[$j]}" = "$w" ] && { n=$((n + 1)); [ "$n" = 1 ] && { [ "$i" = 0 ] && H167_AT=$j; [ "$i" = 0 ] || [ "$j" = "$((prev + 1))" ] || TOGETHER=0; prev=$j; }; }; done
    [ "$n" = 1 ] || { bad=1; h167_lacks "$where" "$w"; }
    i=$((i + 1))
  done
  [ "$bad" = 0 ] || H167_AT=-1
}

# h167_where_problems <file>   AC-3: C-2's eleven lines in step 2.
h167_where_problems() {
  h167_print "$1" phase; h167_step2
  h167_block 'step 2' "${H167_WHERE[@]}"
  [ "$H167_AT" = -1 ] || [ "$TOGETHER" = 1 ] || printf '%s\n' "$H167_WHERE_UNORDERED"
}

# h167_base_problems <file>   AC-3: every line step 2 had is there, unchanged,
# in the same order. A line not found is reported and the next is looked for
# from the same place.
h167_base_problems() {
  local w j at=0 hit
  h167_print "$1" phase; h167_step2
  for w in "${H167_BASE[@]}"; do
    w="${w//\$1/F-GATES}"; hit=-1
    for ((j = at; j < ${#LN[@]}; j++)); do [ "${LN[$j]}" = "$w" ] && { hit=$j; break; }; done
    if [ "$hit" = -1 ]; then h167_gone "$w"; else at=$((hit + 1)); fi
  done
}

# h167_step7_problems <file>   AC-4: C-3's step 7 in the GATES part.
h167_step7_problems() {
  h167_print "$1" phase
  h167_block 'GATES → REVIEW' "${H167_STEP7[@]}"
  [ "$H167_AT" != -1 ] || return 0
  [ "$TOGETHER" = 1 ] && [ "$H167_AT" -gt 0 ] && [ "${LN[$((H167_AT - 1))]}" = "$H167_STEP6_LAST" ] \
    && blank "${LN[$((H167_AT + ${#H167_STEP7[@]}))]-}" || printf '%s\n' "$H167_STEP7_PLACE"
}

# h167_read_problems <file>   AC-4: C-3's paragraph in the REVIEW part.
h167_read_problems() {
  local n="${#H167_READ[@]}" b a
  h167_print "$1" REVIEW
  h167_block 'REVIEW → DONE' "${H167_READ[@]}"
  [ "$H167_AT" != -1 ] || return 0
  if [ "$TOGETHER" = 1 ] && [ "$H167_AT" -ge 2 ]; then
    b="${LN[$((H167_AT - 2))]}"; a="${LN[$((H167_AT + n + 1))]-}"
    [ "${b: -${#H167_READ_AFTER}}" = "$H167_READ_AFTER" ] && blank "${LN[$((H167_AT - 1))]}" && blank "${LN[$((H167_AT + n))]-}" \
      && [ "${a:0:${#H167_READ_BEFORE}}" = "$H167_READ_BEFORE" ] && return 0
  fi
  printf '%s\n' "$H167_READ_PLACE"
}

# h167_sentences <file>   AC-5: how many times the file, its lines joined by
# single spaces, holds C-4's sentence.
h167_sentences() {
  awk -v n="$H167_SENTENCE" '{ sub(/\r$/, ""); s = s " " $0 }
    END { while ((k = index(s, n)) > 0) { c++; s = substr(s, k + length(n)) } print c + 0 }' "$1"
}

# h167_case <name>   F := a procedure file compliant by construction from
# FX_STEP2, FX_STEP7, FX_TAIL (after step 7's blank line), FX_READ and FX_LAST
# (the end of the REVIEW part), which a case changes first and h167_reset puts
# back.
h167_reset() {
  local l
  FX_STEP2=()
  for l in "${H167_BASE[@]}"; do
    if [ "$l" = "${H167_WHERE[0]}" ]; then FX_STEP2+=("${H167_WHERE[@]:0:10}"); else FX_STEP2+=("$l"); fi
  done
  FX_STEP7=("${H167_STEP7[@]}"); FX_TAIL=('The phase is set before the commit.'); FX_READ=("${H167_READ[@]}"); FX_LAST=('')
}
h167_lines() { [ "$#" = 0 ] || printf '%s\n' "$@"; }
h167_case() {
  F="$WORK/h167-$1.md"
  { awk '/^\*\*GATES → REVIEW/ { exit } { print }' "$H136_SYN"
    printf '**GATES → REVIEW.** Then, in this order:\n\n1. Review $1.\n'
    h167_lines "${FX_STEP2[@]}"
    printf '3. `bash scripts/phase.sh set $1 REVIEW`\n6. Push the branch and open a PR whose body links the story file and lists the\n%s\n' "$H167_STEP6_LAST"
    h167_lines "${FX_STEP7[@]}"; printf '\n'; h167_lines "${FX_TAIL[@]}"
    printf '\n**REVIEW → DONE.** Only once the PR is merged.\n\nRead the timings, or `check-boundaries.sh` %s\n\n' "$H167_READ_AFTER"
    h167_lines "${FX_READ[@]}"
    printf '\n%s, feedback is not yours to judge.\n' "$H167_READ_BEFORE"
    h167_lines "${FX_LAST[@]}"
    awk '/^\*\*Returning to RED from GREEN/ { f = 1 } f { print }' "$H136_SYN"; } > "$F"
  h167_reset
}
h167_reset

# ---------------------------------------------------------------------------
describe "HARNESS-167 the real tree: step 2 asks where the self-test runs, and the PR waits for the check"

assert_eq "HARNESS-167 AC-3: step 2, as procedure.sh prints it for a story at GATES, holds C-2's eleven lines, each once, together, in order" \
  "" "$(h167_where_problems "$H136_REAL")"
assert_eq "HARNESS-167 AC-3: every line step 2 had is still there, unchanged and in the same order, the one line C-2 names in its two halves" \
  "" "$(h167_base_problems "$H136_REAL")"
assert_eq "HARNESS-167 AC-4: the GATES block holds step 7 whole, directly after step 6" "" "$(h167_step7_problems "$H136_REAL")"
assert_eq "HARNESS-167 AC-4: the block a story at REVIEW is shown holds C-3's paragraph whole: ready only on \`success\` and the log line, anything else a CI failure" \
  "" "$(h167_read_problems "$H136_REAL")"
assert_eq "HARNESS-167 AC-5: the procedure says once that it requires the check, and GitHub only if the repository has a rule that does" \
  1 "$(h167_sentences "$H136_REAL")"

# ---------------------------------------------------------------------------
describe "HARNESS-167 the fixture: compliant by construction"

h167_all() { h167_where_problems "$1"; h167_base_problems "$1"; h167_step7_problems "$1"; h167_read_problems "$1"; }
h167_case good
assert_eq "HARNESS-167 fixture: the texts as written are silent, and the sentence is found across its two lines" \
  "1" "$(h167_all "$F"; h167_sentences "$F")"
awk '{ printf "%s\r\n", $0 }' "$F" > "$WORK/h167-crlf.md"
assert_eq "HARNESS-167 fixture: the same file with CRLF line ends is silent too" \
  "1" "$(h167_all "$WORK/h167-crlf.md"; h167_sentences "$WORK/h167-crlf.md")"

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-3 controls: step 2 with one thing changed"

for i in 1 2 3 4 5 6 7 8 9; do
  for j in "${!FX_STEP2[@]}"; do [ "${FX_STEP2[$j]}" = "${H167_WHERE[$i]}" ] && unset "FX_STEP2[$j]"; done
  h167_case "where-without-$i"
  assert_eq "HARNESS-167 AC-3 control: without the line \`${H167_WHERE[$i]}\`, exactly the one line naming it" \
    "$(h167_lacks 'step 2' "${H167_WHERE[$i]}")" "$(h167_all "$F")"
done

FX_STEP2=("${H167_BASE[@]:0:11}" '   on the same answer. On `run`, first ask' "${H167_BASE[@]:13}")
h167_case where-today
assert_eq "HARNESS-167 AC-3 control: step 2 as it stands before this story lacks all eleven lines, and its base lines are there but for the two halves" \
  "$(for l in "${H167_WHERE[@]}"; do h167_lacks 'step 2' "$l"; done; h167_gone "${H167_WHERE[0]}"; h167_gone "${H167_WHERE[10]}")" "$(h167_all "$F")"

FX_STEP2=("${H167_BASE[@]}" "${H167_WHERE[@]:1:9}")
h167_case where-late
assert_eq "HARNESS-167 AC-3 control: the nine new lines at the end of the step instead are not together with the halves" \
  "$H167_WHERE_UNORDERED" "$(h167_all "$F")"

FX_STEP2=("${H167_BASE[@]}"); FX_TAIL=("${H167_WHERE[@]:1:9}")
h167_case where-elsewhere
assert_eq "HARNESS-167 AC-3 control: the nine new lines in the block but outside step 2 do not count" \
  "$(for i in 1 2 3 4 5 6 7 8 9; do h167_lacks 'step 2' "${H167_WHERE[$i]}"; done)" "$(h167_all "$F")"

n="${#FX_STEP2[@]}"; w="${FX_STEP2[$((n - 1))]}"; unset "FX_STEP2[$((n - 1))]"
h167_case base-last
assert_eq "HARNESS-167 AC-3 control: the step without its last line is reported" "$(h167_gone "$w")" "$(h167_all "$F")"

w="${FX_STEP2[40]}"; FX_STEP2[40]="$w too"
h167_case base-longer
assert_eq "HARNESS-167 AC-3 control: a base line with more after it is reported" "$(h167_gone "$w")" "$(h167_all "$F")"

w="${FX_STEP2[41]}"; FX_STEP2[41]="${FX_STEP2[40]}"; FX_STEP2[40]="$w"
h167_case base-swapped
assert_eq "HARNESS-167 AC-3 control: two base lines in the other order: the second is not after the first" \
  "$(h167_gone "$w")" "$(h167_all "$F")"

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-4 controls: step 7 and the REVIEW paragraph with one thing changed"

for i in "${!H167_STEP7[@]}"; do
  unset "FX_STEP7[$i]"
  h167_case "step7-without-$i"
  assert_eq "HARNESS-167 AC-4 control: without step 7's line $((i + 1)), exactly the one line naming it" \
    "$(h167_lacks 'GATES → REVIEW' "${H167_STEP7[$i]//\$1/F-GATES}")" "$(h167_all "$F")"
done
FX_TAIL=("${FX_TAIL[@]}" '' "${H167_STEP7[@]}"); FX_STEP7=()
h167_case step7-late
assert_eq "HARNESS-167 AC-4 control: step 7 after the paragraph that follows the list is out of place" \
  "$H167_STEP7_PLACE" "$(h167_all "$F")"

for i in "${!H167_READ[@]}"; do
  unset "FX_READ[$i]"
  h167_case "read-without-$i"
  assert_eq "HARNESS-167 AC-4 control: without the REVIEW paragraph's line \`${H167_READ[$i]}\`, exactly the one line naming it" \
    "$(h167_lacks 'REVIEW → DONE' "${H167_READ[$i]}")" "$(h167_all "$F")"
done
FX_READ=(); FX_TAIL=("${FX_TAIL[@]}" '' "${H167_READ[@]}")
h167_case read-in-gates
assert_eq "HARNESS-167 AC-4 control: the paragraph in the GATES block, which a story at REVIEW is not shown, lacks every line" \
  "$(for l in "${H167_READ[@]}"; do h167_lacks 'REVIEW → DONE' "$l"; done)" "$(h167_all "$F")"
FX_READ=(); FX_LAST=('' "${H167_READ[@]}" '')
h167_case read-late
assert_eq "HARNESS-167 AC-4 control: the paragraph after the one on PR feedback is out of place" "$H167_READ_PLACE" "$(h167_all "$F")"
FX_READ=("${H167_READ[@]:0:5}" 'Unless the user is waiting,' "${H167_READ[@]:5}")
h167_case read-extra
assert_eq "HARNESS-167 AC-4 control: a line put inside the paragraph is reported" "$H167_READ_PLACE" "$(h167_all "$F")"
FX_READ=("${H167_READ[@]}" 'Or call it ready anyway.')
h167_case read-tail
assert_eq "HARNESS-167 AC-4 control: a line added at the paragraph's end is reported" "$H167_READ_PLACE" "$(h167_all "$F")"

# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-5 controls: the sentence on who requires the check"

unset 'FX_READ[12]'
h167_case sentence-half
FX_LAST=('' "$H167_SENTENCE" '')
a="$F"; h167_case sentence-twice
assert_eq "HARNESS-167 AC-5 control: the sentence without its second line is not there, and said a second time it is counted twice" \
  "0 2" "$(h167_sentences "$a") $(h167_sentences "$F")"

summary "procedure"
