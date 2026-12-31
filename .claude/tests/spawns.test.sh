#!/usr/bin/env bash
# HARNESS-025 - one phase-guard invocation spawns at most 27 processes.
# (HARNESS-129 lowered that bound to 12 in place, and added the bounds for a
# variable target, an allowed redirect and a Write, plus to_rel's AC-7.)
#
# A port of manga-translator MT-041 (73ae959) and its R-1 (5f5ff6d). Every
# assertion of this story lives here, not in lib.test.sh or phase-guard.test.sh
# (C-2): those two are untouched, which is what makes AC-6 a property of
# `git diff`, and this suite runs in about the time of a handful of traces
# rather than the forty minutes those two take on a slow-forking host.
#
# A COST STORY. lib.sh is rewritten to spawn fewer processes and NO verdict may
# move. So most of what follows passes on arrival: it pins what the rewrite must
# preserve, and HARNESS-025 `## Test plan` has the C-5 mutation that earned
# each class. What is RED on arrival is the cost claims themselves (AC-1, AC-2's
# counts) and any agreement check that calls a helper GREEN introduces
# (`_to_slashes`).
#
# Numbers that are READ OUT of the story (C-8: settled) - the bound 27, and the
# measured 46 / 2,2,6 quoted in the comments - are not calibrated here.
#
# H025_CAPTURE_GOLDEN=<file>   Capture AC-5's golden instead of running the
# suite: classify every path in fixtures/classify/paths.txt with whatever
# lib.sh is checked out, write `<category>\t<path>` to <file>, and exit. The
# golden in the tree was captured this way from the UNCHANGED lib.sh (C-4);
# the handoff records the command and its sha256.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
. "$TESTS_DIR/_spawns.sh"

CLASSIFY_FIXTURES="$TESTS_DIR/fixtures/classify"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t h025.XXXXXX)"
FIXTURES_MADE=""
trap 'rm -rf "$WORK" $FIXTURES_MADE' EXIT

# ignore_fixture   make_fixture, plus ignore rules that tell the two spellings
# is_ignored asks about apart. make_fixture's own .gitignore already holds
# `.vitest/` and `playwright-report/`, which a bare name that is not on disk
# matches only in its SLASHED spelling. These add the mirror image:
#
#   bareonly     `bareonly` is ignored only BARE - `!bareonly/` re-includes
#   !bareonly/   the slashed spelling - so dropping either spelling moves a
#                verdict somewhere.
#   *.tmp        `keep.tmp` matches a pattern, the negation, and is NOT
#   !keep.tmp    ignored; `x.tmp` is.
ignore_fixture() {
  local d
  d="$(make_fixture)"
  printf 'bareonly\n!bareonly/\n*.tmp\n!keep.tmp\n' >> "$d/.gitignore"
  git -C "$d" add -A >/dev/null 2>&1
  printf '%s' "$d"
}

# classify_paths <fixture> <out>   AC-5's measurement: every line of
# paths.txt, its placeholders expanded against <fixture>, judged the way
# check_path judges a path - `classify "$(to_rel "$p")"` - in a subshell with
# lib.sh sourced against <fixture>. Writes `<category>\t<path as written>`.
#
#   @ROOTBS@   the fixture root spelled with BACKSLASHES
#   @ROOT@     the fixture root as mktemp spelled it
#   @BASE@     the fixture root's folder name - to_rel's drive-letter branch
classify_paths() {
  ( export CLAUDE_PROJECT_DIR="$1"
    . "$REPO_ROOT/.claude/hooks/lib.sh"
    root="$1"; rootbs="$(printf '%s' "$root" | tr '/' '\134')"; base="${root##*/}"
    while IFS= read -r line || [ -n "$line" ]; do
      [ -n "$line" ] || continue
      p="${line//@ROOTBS@/$rootbs}"; p="${p//@ROOT@/$root}"; p="${p//@BASE@/$base}"
      printf '%s\t%s\n' "$(classify "$(to_rel "$p")")" "$line"
    done < "$CLASSIFY_FIXTURES/paths.txt"
  ) > "$2"
}

if [ -n "${H025_CAPTURE_GOLDEN:-}" ]; then
  _cap="$(ignore_fixture)"; FIXTURES_MADE="$_cap"
  classify_paths "$_cap" "$H025_CAPTURE_GOLDEN"
  printf 'captured %s paths into %s\n' "$(awk 'END { print NR }' "$H025_CAPTURE_GOLDEN")" "$H025_CAPTURE_GOLDEN"
  exit 0
fi

# tally_detail <tally>   The whole tally, for a failure message: a count that
# is over its bound should say which tools it was spent on.
tally_detail() { printf 'measured, one line per tool (count, key):\n%s' "$1"; }

# ===========================================================================
describe "HARNESS-025 AC-3  the instrument counts processes, and only processes"

# Run FIRST: every bound below is "at most", and a counter that counts nothing
# satisfies every "at most". So the instrument is pointed at snippets whose
# answers are known before it is pointed at the hook.
FIX="$(make_fixture)"; FIXTURES_MADE="$FIXTURES_MADE $FIX"

# AC-3's script, as the story writes it. One tr, one git, and three builtins
# (printf, true, [) that must NOT count.
spawn_trace_fn "$FIX" "$WORK/ctl" 'tr a b </dev/null; printf x; git rev-parse --git-dir; true; [ 1 = 1 ]'
_tally="$(spawn_tally "$WORK/ctl")"
assert_eq "instrument: one tr is counted as one tr"           "1" "$(spawn_count "$_tally" 'tr:*')"
assert_eq "instrument: one git is counted, keyed by its subcommand" "1" "$(spawn_count "$_tally" 'git rev-parse')"
assert_eq "instrument: printf, true and [ are builtins, not spawns (total 2)" "2" "$(spawn_count "$_tally" TOTAL)"

# AC-1's four zeros are only worth something if the instrument RECOGNISES the
# four forms: a key that never matched would read 0 for the old lib.sh too.
# One of each, plus lower()'s tr, which this story leaves alone (C-3). Read
# from a heredoc so that no quoting is lost on the way to the snippet.
_forms="$(cat <<'SNIP'
tr -d '[:space:]' </dev/null; tr '\134' '/' </dev/null; tr -d '"'"'" </dev/null; tr -d '\r' </dev/null; tr 'A-Z' 'a-z' </dev/null
SNIP
)"
spawn_trace_fn "$FIX" "$WORK/forms" "$_forms"
_tally="$(spawn_tally "$WORK/forms")"
assert_eq "instrument: tr -d '[:space:]' is keyed tr:space"           "1" "$(spawn_count "$_tally" tr:space)"
assert_eq "instrument: tr '\\134' '/' is keyed tr:backslash"          "1" "$(spawn_count "$_tally" tr:backslash)"
assert_eq "instrument: tr -d of the two quote characters is keyed tr:quotes" "1" "$(spawn_count "$_tally" tr:quotes)"
assert_eq "instrument: tr -d '\\r' is keyed under tr:other -d"         "1" "$(spawn_count "$_tally" 'tr:other -d*')"
assert_eq "instrument: tr 'A-Z' 'a-z' is keyed tr:lower"              "1" "$(spawn_count "$_tally" tr:lower)"
assert_eq "instrument: five tr forms are five spawns"                  "5" "$(spawn_count "$_tally" TOTAL)"

# R-1. xtrace spells an embedded single quote as '\'' - a backslash OUTSIDE
# quotes. A parser that reads that escaped quote as opening a span ends the
# word early, and the next word of the VALUE becomes a command name; on the
# downstream CI runner that counted `.gitignore` twice and AC-1 read 29 for a
# true 27. The decoy is an executable on PATH in the tallying shell, so the old
# parser counts it on every platform, not only where some file in the tree
# happens to resolve.
_bin="$WORK/bin"; mkdir -p "$_bin"
printf '#!/bin/sh\nexit 0\n' > "$_bin/h025decoy"; chmod +x "$_bin/h025decoy"
spawn_trace_fn "$FIX" "$WORK/esc" "v=\"it's h025decoy here\""
_tally="$(PATH="$_bin:$PATH" spawn_tally "$WORK/esc")"
if PATH="$_bin:$PATH" type -P h025decoy >/dev/null 2>&1; then
  _ok "instrument R-1: the decoy resolves on PATH (control precondition)"
else _bad "instrument R-1: the decoy resolves on PATH (control precondition)" "type -P h025decoy failed"; fi
assert_contains "instrument R-1: the trace spells the quote as '\\''" "'\''" "$(cat "$WORK/esc")"
assert_eq "instrument R-1: a word after '\\'' inside a value is not a command" "0" \
  "$(spawn_count "$_tally" h025decoy)"
assert_eq "instrument R-1: an assignment alone spawns nothing" "0" "$(spawn_count "$_tally" TOTAL)"

# ===========================================================================
describe "HARNESS-025 AC-1 / HARNESS-129 AC-1  one guard invocation spawns at most 12 processes"
set_phase "$FIX" RED

# The invocation AC-1 names, on the real hook. RED ON ARRIVAL - measured at
# b6b4f27 (C-7): 46 in total, of which tr:space 7, tr:backslash 5, tr:quotes 4
# and tr -d '\r' 1. The bound was 27, C-7's arithmetic. HARNESS-129 lowered it
# to 12 IN PLACE (its AC-1): the prototype's count, read out of that story
# (C-6: settled), not tuned here - awk 4, git check-ignore 1, grep 3, sed 2,
# sort 1, tr 1. Measured 24 on the tree HARNESS-129 started from (093edef), with
# and without cwd. RED ON ARRIVAL for HARNESS-129: the two count assertions.
spawn_trace "$FIX" Bash command 'echo hi > src/main.ts' "$WORK/ac1"
_ac1="$(spawn_tally "$WORK/ac1")"

# Vacuity controls: the bounds are all "at most", so a trace that never
# reached the judgement would satisfy them by counting nothing.
assert_contains "AC-1: the traced invocation still denies src/main.ts in RED (instrument control)" \
  '"permissionDecision":"deny"' "$(cat "$WORK/ac1.out")"
if [ "$(spawn_traced_calls "$WORK/ac1" classify)" -ge 1 ]; then
  _ok "AC-1: the trace reached classify (instrument control)"
else _bad "AC-1: the trace reached classify (instrument control)" "no classify call in the trace"; fi

_n="$(spawn_count "$_ac1" TOTAL)"
if [ "$_n" -le 12 ]; then _ok "AC-1: echo hi > src/main.ts spawns at most 12 external processes"
else _bad "AC-1: echo hi > src/main.ts spawns at most 12 external processes" "spawned $_n
$(tally_detail "$_ac1")"; fi
assert_eq "AC-1: no tr -d '[:space:]' is spawned"                 "0" "$(spawn_count "$_ac1" tr:space)"
assert_eq "AC-1: no tr '\\134' '/' is spawned"                     "0" "$(spawn_count "$_ac1" tr:backslash)"
assert_eq "AC-1: no tr -d of the two quote characters is spawned" "0" "$(spawn_count "$_ac1" tr:quotes)"
assert_eq "AC-1: no tr -d '\\r' is spawned"                        "0" "$(spawn_count "$_ac1" 'tr:other -d*')"

# HARNESS-035 AC-6. The host sends `cwd` in every hook input, so the bound has
# to hold with it present, not only in the suite's cwd-less input. Reading it
# and walking to its tree are pure bash; so is the ownership walk for a target.
GUARD_CWD="$FIX" spawn_trace "$FIX" Bash command 'echo hi > src/main.ts' "$WORK/h035"
_h035="$(spawn_tally "$WORK/h035")"
assert_contains "HARNESS-035 AC-6: with cwd, the traced invocation still denies src/main.ts (instrument control)" \
  '"permissionDecision":"deny"' "$(cat "$WORK/h035.out")"
_n="$(spawn_count "$_h035" TOTAL)"
_n0="$(spawn_count "$_ac1" TOTAL)"
if [ "$_n" -le 12 ]; then _ok "HARNESS-035 AC-6: with cwd in the input, echo hi > src/main.ts spawns at most 12"
else _bad "HARNESS-035 AC-6: with cwd in the input, echo hi > src/main.ts spawns at most 12" "spawned $_n
$(tally_detail "$_h035")"; fi
assert_eq "HARNESS-035 AC-6: and exactly as many as without it" "$_n0" "$_n"

# ===========================================================================
describe "HARNESS-025 AC-2  at most one git check-ignore per classified candidate"

# at_most <label> <trace> <tally> <want classify calls> <bound>
# The classify count is the instrument control: "at most N per candidate" over
# a trace that classified fewer candidates than claimed is satisfied by not
# asking.
at_most() {
  local c n
  c="$(spawn_traced_calls "$2" classify)"
  n="$(spawn_count "$3" 'git check-ignore')"
  if [ "$c" -ne "$4" ]; then
    _bad "$1" "classify was called $c times, not $4 (instrument control)"
  elif [ "$n" -le "$5" ]; then
    _ok "$1"
  else
    _bad "$1" "spawned $n git check-ignore for $c classified candidates
$(tally_detail "$3")"
  fi
}

# RED ON ARRIVAL, all three: measured 2, 2 and 6 at b6b4f27 - is_ignored asks
# `<p>`, then `<p>/`, in two processes.
at_most "AC-2: echo hi > src/main.ts spawns at most one git check-ignore" \
  "$WORK/ac1" "$_ac1" 1 1

spawn_trace "$FIX" Bash command 'rm -rf .vitest' "$WORK/vit"
assert_not_contains "AC-2: rm -rf .vitest is still allowed in RED - ignored only as .vitest/" \
  '"permissionDecision":"deny"' "$(cat "$WORK/vit.out")"
at_most "AC-2: rm -rf .vitest spawns at most one git check-ignore" \
  "$WORK/vit" "$(spawn_tally "$WORK/vit")" 1 1

# Three source candidates in GREEN, which permits source, so no denial ends the
# hook early and all three are classified.
set_phase "$FIX" GREEN
spawn_trace "$FIX" Bash command 'rm src/a.ts src/b.ts src/c.ts' "$WORK/three"
at_most "AC-2: three candidates spawn at most three git check-ignore" \
  "$WORK/three" "$(spawn_tally "$WORK/three")" 3 3

# THE CONTROL, BY VERDICT. Both spellings of every candidate must still reach
# git, and the instrument sees argv, not stdin - so this is proved by what the
# hook decides, whatever the mechanism. REVIEW refuses source; each of the
# three is ignored by a DIFFERENT spelling: `.vitest` and `playwright-report`
# only as `<p>/`, `bareonly` only as `<p>`. Allowed only if every candidate's
# deciding spelling reached git; drop either and one of them falls to `source`
# and the command is refused. Passes on arrival; earned by C-5 probe 1.
FIXB="$(ignore_fixture)"; FIXTURES_MADE="$FIXTURES_MADE $FIXB"
set_phase "$FIXB" REVIEW
spawn_trace "$FIXB" Bash command 'rm -rf .vitest bareonly playwright-report' "$WORK/both"
assert_not_contains "AC-2: rm -rf .vitest bareonly playwright-report is allowed in REVIEW - each ignored by a different spelling" \
  '"permissionDecision":"deny"' "$(cat "$WORK/both.out")"
at_most "AC-2: three ignored candidates spawn at most three git check-ignore" \
  "$WORK/both" "$(spawn_tally "$WORK/both")" 3 3

# ===========================================================================
describe "HARNESS-025 AC-4  the rewritten helpers agree with the forms they replace"

# In-process from here on: lib.sh sourced against the first fixture.
export CLAUDE_PROJECT_DIR="$FIX"
. "$REPO_ROOT/.claude/hooks/lib.sh"
BS="$(printf '\134')"

# --- _to_slashes <x> sets __lib_fs to what $(printf '%s' "$x" | tr '\134' '/')
# printed. That includes what $( ) STRIPPED: every trailing newline. The
# helper is GREEN's (C-3), so every case here is RED ON ARRIVAL.
to_slashes_case() { # <label> <value>
  local want got
  want="$(printf '%s' "$2" | tr '\134' '/')"
  unset __lib_fs
  if declare -F _to_slashes >/dev/null; then _to_slashes "$2"; fi
  got="${__lib_fs-<__lib_fs unset: lib.sh defines no _to_slashes>}"
  assert_eq "_to_slashes agrees with tr '\\134' '/' on $1" "$want" "$got"
}
to_slashes_case "a drive-letter path"              "C:${BS}Users${BS}x${BS}a.ts"
to_slashes_case "a run of backslashes"             "${BS}${BS}server${BS}${BS}${BS}share"
to_slashes_case "a value with no backslash"        "src/main.ts"
to_slashes_case "trailing newlines"                "C:${BS}x"$'\n\n\n'
to_slashes_case "a lone backslash"                 "$BS"
to_slashes_case "an inner newline and a trailing backslash" "a"$'\n'"b${BS}"
to_slashes_case "the empty string"                 ""

# The trailing-newline case is the one that separates the right expansion from
# the near miss (DV-2): `${x//\\//}` alone keeps the newlines `$( )` dropped.
_tn="C:${BS}x"$'\n\n\n'
_near="${_tn//\\//}"
if [ "$_near" != "$(printf '%s' "$_tn" | tr '\134' '/')" ]; then
  _ok "control: a conversion that keeps trailing newlines disagrees with tr on that input"
else _bad "control: a conversion that keeps trailing newlines disagrees with tr on that input" \
  "the input does not separate the two forms"; fi

# --- the whitespace deletion in phase_allows and phase_message is
# tr -d '[:space:]': SIX characters, not one. A phases.conf row whose phase and
# category fields are padded with a carriage return, a tab, a vertical tab and
# a form feed is still the RED row, and its categories are still read.
_ph="$WORK/phases"; mkdir -p "$_ph"
printf 'IDLE | vendor,ignored,test,source,config,docs,harness | idle\n' > "$_ph/phases.conf"
printf '\r\tRED\t\v| vendor, ignored ,\ttest,\fdocs ,harness\t\r | tabbed red message\n' >> "$_ph/phases.conf"
_hd="$HARNESS_DIR"; _pp="${PHASE:-}"
HARNESS_DIR="$_ph"; PHASE=RED
if phase_allows source; then _bad "phase_allows: a whitespace-padded RED row still forbids source" "allowed"
else _ok "phase_allows: a whitespace-padded RED row still forbids source"; fi
if phase_allows test; then _ok "phase_allows: a category after a tab is still permitted"
else _bad "phase_allows: a category after a tab is still permitted" "refused test - the padded phase name was not read as RED"; fi
if phase_allows docs; then _ok "phase_allows: a category after a form feed is still permitted"
else _bad "phase_allows: a category after a form feed is still permitted" "refused docs"; fi
if phase_allows harness; then _ok "phase_allows: a category before a tab and a carriage return is still permitted"
else _bad "phase_allows: a category before a tab and a carriage return is still permitted" "refused harness"; fi
assert_eq "phase_message: finds the whitespace-padded phase name" "tabbed red message" "$(phase_message)"

# The control AC-4 names: a deletion of spaces alone (`${x// /}`) must DISAGREE
# with tr -d '[:space:]' on the padded phase field, or the row above separates
# nothing.
_field=$'\r\tRED\t\v'
if [ "${_field// /}" != "$(printf '%s' "$_field" | tr -d '[:space:]')" ]; then
  _ok "control: a spaces-only deletion disagrees with tr -d '[:space:]' on the padded field"
else _bad "control: a spaces-only deletion disagrees with tr -d '[:space:]' on the padded field" \
  "both gave the same answer"; fi

# --- phase_message's trim matches the sed it replaces, on messages padded with
# every [:space:] character, carrying inner runs, a pipe, nothing at all, and a
# second carriage return (the read loop strips only one).
_msgs=(
  $' \t\v\f lead and trail \t\v\f '
  'inner   runs   survive'
  'a | pipe stays'
  $' \t  '
  ''
  'unpadded'
  $'two cr\r\r'
)
: > "$_ph/phases.conf"
_i=0
for _m in "${_msgs[@]}"; do
  _i=$((_i+1)); printf 'P%s | docs | %s\n' "$_i" "$_m" >> "$_ph/phases.conf"
done
# Compared as BYTES, through files, never as `$( )` captures: bash on
# MSYS/Cygwin deletes every carriage return from a command substitution's
# output, so a capture would hide exactly the character this block is about,
# on the platform the story was measured on. The oracle is the shipped line at
# b6b4f27, verbatim - its own inner `$( )` included.
_i=0
for _m in "${_msgs[@]}"; do
  _i=$((_i+1)); PHASE="P$_i"
  # The message field exactly as phase_message extracts it: the line's last \r
  # removed, then everything after the second `|`.
  printf -v _raw 'P%s | docs | %s' "$_i" "$_m"; _raw="${_raw%%$'\r'}"
  _raw="${_raw#*|}"; _raw="${_raw#*|}"
  printf '%s' "$(printf '%s' "$_raw" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')" > "$WORK/pm.want"
  phase_message > "$WORK/pm.got"
  golden_check "phase_message: trims message $_i exactly as the sed form did" "$WORK/pm.want" "$WORK/pm.got"
done
HARNESS_DIR="$_hd"; PHASE="$_pp"

# --- json_escape of a value carrying \r matches its old output, byte for byte
# and through files for the reason above. The oracle is the shipped pipeline at
# b6b4f27, verbatim.
old_json_escape() {
  printf '%s' "$1" | tr -d '\r' | awk 'BEGIN { ORS = "" }
    { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t")
      if (NR > 1) printf "\\n"
      printf "%s", $0 }'
}
_jin=(
  $'mid\rline'
  $'crlf\r\nline'
  "C:${BS}x"$'\r'
  $'\r'
  $'\r\r\n\r'
  $'tab\there "quoted"\r\n'
  $'no carriage return\nat all'
)
_i=0
for _j in "${_jin[@]}"; do
  _i=$((_i+1))
  old_json_escape "$_j" > "$WORK/je.want"
  json_escape "$_j" > "$WORK/je.got"
  golden_check "json_escape: input $_i, carrying \\r, matches the tr | awk form byte for byte" \
    "$WORK/je.want" "$WORK/je.got"
done
# Control: input 1's mid-line \r is one awk keeps on its own (MSYS awk drops a
# \r only before a newline), so the set separates "deletes \r" from "does not".
printf '%s' $'mid\rline' | awk 'BEGIN { ORS = "" } { printf "%s", $0 }' > "$WORK/je.awk"
old_json_escape $'mid\rline' > "$WORK/je.want"
if cmp -s "$WORK/je.awk" "$WORK/je.want"; then
  _bad "control: an escape that keeps \r disagrees with the old form on a mid-line \r" \
    "awk alone dropped the \r - the input separates nothing"
else _ok "control: an escape that keeps \r disagrees with the old form on a mid-line \r"; fi

# --- each of the four quote-strip sites strips BOTH quote characters, judged by
# the verdict of a command quoting its target each way. Every command below is
# ALLOWED in RED only because its quoted operand lost its quotes: a target
# still spelled `'docs/x.md'` matches no docs rule, falls to `source` and is
# refused. Measured against the shipped lib.sh with each site's set narrowed to
# `"` alone (C-5 probe 3 is the :632 one): every single-quoted command below
# flipped to DENY and every double-quoted one stayed allowed.
set_phase "$FIX" RED
assert_allowed "$FIX" "echo hi > 'docs/x.md'" \
  "write_candidates strips a single-quoted redirect target (docs/x.md, RED)"
assert_allowed "$FIX" 'echo hi > "docs/x.md"' \
  "write_candidates strips a double-quoted redirect target (docs/x.md, RED)"
assert_allowed "$FIX" "F='docs/x.md'; rm \"\$F\"" \
  "shell_assignments strips a single-quoted value (F='docs/x.md'; rm \"\$F\", RED)"
assert_allowed "$FIX" 'F="docs/x.md"; rm "$F"' \
  "shell_assignments strips a double-quoted value (F=\"docs/x.md\"; rm \"\$F\", RED)"
assert_allowed "$FIX" "bash scripts/mutate.sh 'src/main.ts' 's/a/b/' -- cp docs/notes.md src/main.ts" \
  "mutate_targets strips a single-quoted FILE, so the payload's write to it is exempt (RED)"
assert_allowed "$FIX" 'bash scripts/mutate.sh "src/main.ts" "s/a/b/" -- cp docs/notes.md src/main.ts' \
  "mutate_targets strips a double-quoted FILE, so the payload's write to it is exempt (RED)"
assert_allowed "$FIX" "cd 'docs' && echo x > main.ts" \
  "command_cwd strips a single-quoted cd target (cd 'docs' && echo x > main.ts, RED)"
assert_allowed "$FIX" 'cd "docs" && echo x > main.ts' \
  "command_cwd strips a double-quoted cd target (cd \"docs\" && echo x > main.ts, RED)"
# And the stripping does not open the lock: the same quoting on a source path.
assert_blocked "$FIX" "echo hi > 'src/main.ts'" "src/main.ts" \
  "a single-quoted redirect to src/main.ts in RED"

# ===========================================================================
describe "HARNESS-025 AC-5  classify's verdicts are unchanged"

# "Spawn less" must not be done by "decide less". Every path in paths.txt -
# tracked source and tests, vendor and build directories, gitignored paths in
# both spellings, backslash-spelled absolute paths into the fixture, and paths
# outside it - judged as check_path judges it, against a golden captured from
# the UNCHANGED lib.sh (C-4). `.vitest` and `playwright-report` are ignored
# only by their SLASHED spelling, `bareonly` only BARE, so C-5 probe 1 moves
# this golden too.
_cls="$WORK/classify.actual"
classify_paths "$FIXB" "$_cls"
golden_check "AC-5: classify(to_rel(p)) for every path in paths.txt is byte-identical to classify.golden" \
  "$CLASSIFY_FIXTURES/classify.golden" "$_cls"
assert_eq "AC-5: the golden judges every path in paths.txt (instrument control)" \
  "$(awk 'NF { n++ } END { print n + 0 }' "$CLASSIFY_FIXTURES/paths.txt")" \
  "$(awk 'END { print NR }' "$_cls")"

# ===========================================================================
describe "HARNESS-031 AC-6  the bare-path retry costs no process"

# The retry goes inside classify_stdin's awk (C-1), so a bare path that only its
# slashed form classifies is decided there and never reaches is_ignored's git.
# Numbers READ OUT of the story (C-6: settled), measured at 16c42a1 on this
# fixture in GREEN: `rm -rf fixtures` spawned 26 in total, 1 of them
# `git check-ignore`. HARNESS-025's AC-1 bound of 27 (above) has no headroom,
# which is why a retry that added a process would fail an existing test.
FIXF="$(make_fixture)"; FIXTURES_MADE="$FIXTURES_MADE $FIXF"
printf '%s\n' 'test | fixtures/**' >> "$FIXF/.claude/harness/paths.conf"
set_phase "$FIXF" GREEN
spawn_trace "$FIXF" Bash command 'rm -rf fixtures' "$WORK/h031"
_h031="$(spawn_tally "$WORK/h031")"

# Instrument control by verdict: the trace reached the judgement and the bare
# test directory was refused in GREEN. RED on arrival (allowed today).
assert_contains "AC-6: the traced rm -rf fixtures is refused in GREEN (instrument control)" \
  '"permissionDecision":"deny"' "$(cat "$WORK/h031.out")"
# at_most's shape: classify reached exactly once, THEN the bound. RED on
# arrival: measured 1 git check-ignore at 16c42a1.
at_most "AC-6: rm -rf fixtures spawns no git check-ignore" \
  "$WORK/h031" "$_h031" 1 0
_c="$(spawn_traced_calls "$WORK/h031" classify)"
_n="$(spawn_count "$_h031" TOTAL)"
if [ "$_c" -ne 1 ]; then
  _bad "AC-6: rm -rf fixtures spawns at most 26 external processes" \
    "classify was called $_c times, not 1 (instrument control)"
elif [ "$_n" -le 26 ]; then _ok "AC-6: rm -rf fixtures spawns at most 26 external processes"
else _bad "AC-6: rm -rf fixtures spawns at most 26 external processes" "spawned $_n
$(tally_detail "$_h031")"; fi

# ===========================================================================
# HARNESS-128. A call that cannot write costs no process. Numbers READ OUT of
# the story (C-7: settled), measured at PLANNED on main d495ae7 by this
# instrument (C-8): Bash `git status` with a story active 8 (awk 3, cat,
# dirname, grep, sed, sort), `Read` active 3 (awk, cat, dirname), Bash
# `git status` idle 2 (cat, dirname); the same with `cwd` in the input. The
# bound is 0 in every case. RED ON ARRIVAL: the counts, all of them. The
# switched runs pass on arrival, because before GREEN there is no fast path for
# HARNESS_GUARD_NO_FASTPATH=1 to skip: today every call parses.
describe "HARNESS-128 AC-1  a Bash call that cannot write costs no process"

FIXG="$(make_fixture)"; FIXTURES_MADE="$FIXTURES_MADE $FIXG"
set_phase "$FIXG" RED
H128_LOG="$FIXG/.claude/state/phase-guard-declined.log"

# h128_payload <tool> <key> <value> [cwd]   The host's shape: `cwd` first when
# given, then tool_name, then tool_input.
h128_payload() {
  local c=""
  [ -n "${4:-}" ] && c="\"cwd\":\"$(json_str "$4")\","
  printf '{%s"tool_name":"%s","tool_input":{"%s":"%s"}}' "$c" "$1" "$2" "$(json_str "$3")"
}

# h128_case <label> <trace> <payload> [NAME=value ...]   One traced run with
# the decline log emptied first. Leaves the tally in _t.
h128_case() {
  local tf="$WORK/$2" payload="$3"
  shift 3
  : > "$H128_LOG"
  spawn_trace_payload "$FIXG" "$payload" "$tf" "$@"
  _t="$(spawn_tally "$tf")"
}

# h128_zero <label> <trace>   The whole of AC-1's observation for one run:
# nothing printed, exit 0, an empty decline log, a trace that reached the hook,
# and 0 external processes. The reached-the-hook check is the vacuity control
# that holds after GREEN as well as before: load_state runs ahead of the Bash
# branch (C-3), so a trace without it never executed the hook at all.
h128_zero() {
  local tf="$WORK/$2" n
  assert_eq "$1: prints nothing" "" "$(cat "$tf.out")"
  assert_eq "$1: exits 0" "0" "$(cat "$tf.rc")"
  assert_eq "$1: leaves the decline log empty" "0" "$(wc -c < "$H128_LOG" | tr -d ' ')"
  if [ "$(spawn_traced_calls "$tf" load_state)" -ge 1 ]; then
    _ok "$1: the trace reached load_state (instrument control)"
  else _bad "$1: the trace reached load_state (instrument control)" "no load_state call in the trace"; fi
  n="$(spawn_count "$_t" TOTAL)"
  if [ "$n" = 0 ]; then _ok "$1: spawns 0 external processes"
  else _bad "$1: spawns 0 external processes" "spawned $n
$(tally_detail "$_t")"; fi
}

# h128_atleast <label> <trace> <min>   The control: the parser ran.
h128_atleast() {
  local n
  n="$(spawn_count "$_t" TOTAL)"
  if [ "$n" -ge "$3" ]; then _ok "$1"
  else _bad "$1" "spawned $n, wanted at least $3 - the trace did not reach the parser
$(tally_detail "$_t")"; fi
}

h128_case "git status" ac1 "$(h128_payload Bash command 'git status')"
h128_zero "AC-1: Bash git status, story active in RED" ac1
h128_case "git status, cwd" ac1cwd "$(h128_payload Bash command 'git status' "$FIXG")"
h128_zero "AC-1: Bash git status with cwd in the input, story active in RED" ac1cwd

# The control, AC-1's own: the same call with the switch on parses, and the
# parse costs processes (measured expectation 5 after GREEN; 8 today).
h128_case "git status, switched" ac1sw "$(h128_payload Bash command 'git status')" HARNESS_GUARD_NO_FASTPATH=1
assert_eq "AC-1 control: with HARNESS_GUARD_NO_FASTPATH=1, git status still prints nothing" "" "$(cat "$WORK/ac1sw.out")"
h128_atleast "AC-1 control: with HARNESS_GUARD_NO_FASTPATH=1, git status spawns at least 4" ac1sw 4
h128_case "git status, cwd, switched" ac1cwdsw "$(h128_payload Bash command 'git status' "$FIXG")" HARNESS_GUARD_NO_FASTPATH=1
h128_atleast "AC-1 control: with cwd and HARNESS_GUARD_NO_FASTPATH=1, git status spawns at least 4" ac1cwdsw 4

# ===========================================================================
describe "HARNESS-128 AC-2  the preamble costs no process"

# A tool the guard does not judge, story active. Its control is the
# instrument's own block at the top of this suite (HARNESS-025 AC-3), which
# runs first and counts one tr as one.
h128_case "Read" ac2read "$(h128_payload Read file_path "$FIXG/src/main.ts")"
h128_zero "AC-2: Read with a file_path, story active in RED" ac2read

# No story active at all.
set_phase "$FIXG" ""
h128_case "git status, idle" ac2idle "$(h128_payload Bash command 'git status')"
h128_zero "AC-2: Bash git status, no story active" ac2idle
set_phase "$FIXG" RED

# ===========================================================================
describe "HARNESS-128 AC-5  the switch can only slow the guard"

# Exactly `1` turns the early exit off; unset (AC-1 above), empty and `0` leave
# it on. A verdict never moves with the switch: guard-equiv.test.sh AC-3.
h128_case "git status, switch empty" ac5empty "$(h128_payload Bash command 'git status')" HARNESS_GUARD_NO_FASTPATH=
h128_zero "AC-5: HARNESS_GUARD_NO_FASTPATH empty, git status" ac5empty
h128_case "git status, switch 0" ac5zero "$(h128_payload Bash command 'git status')" HARNESS_GUARD_NO_FASTPATH=0
h128_zero "AC-5: HARNESS_GUARD_NO_FASTPATH=0, git status" ac5zero
h128_case "git status, switch 1" ac5one "$(h128_payload Bash command 'git status')" HARNESS_GUARD_NO_FASTPATH=1
assert_eq "AC-5: HARNESS_GUARD_NO_FASTPATH=1, git status still exits 0" "0" "$(cat "$WORK/ac5one.rc")"
h128_atleast "AC-5: HARNESS_GUARD_NO_FASTPATH=1 never takes the early exit - git status spawns at least 4" ac5one 4

# ===========================================================================
# HARNESS-129. A call that reaches the parser, and every Write, skips the
# helpers whose answer is already known (Contract C-3). The bounds 17, 10, 4
# and 2 are the prototype's counts, READ OUT of the story (C-6: settled), not
# tuned here; AC-1's 12 is the in-place bound above. Measured on the tree this
# story started from (093edef, Windows host, local), each the same with and
# without cwd: the variable sed 24, the docs redirect 22, Write src/main.ts 7,
# Write docs/x.md 6. RED ON ARRIVAL: the four count assertions per bound pair
# (with and without cwd). Every verdict, log and classify control below passes
# on arrival - they are what keeps a lower count from being bought by judging
# less.
describe "HARNESS-129 AC-2..AC-4  a parsed write and a Write cost what the prototype did"

# h129_bound <label> <trace> <tool> <key> <value> <bound> <deny path | "">
# One traced run per input shape - cwd absent, then cwd present - on FIXG in
# RED, the decline log emptied first. Four assertions per shape:
#   * the verdict: a denial that names <deny path> on the `path:` line, or, with
#     an empty <deny path>, nothing printed at all
#   * the decline log is left empty (AC-3's "logs nothing"; a decline is the
#     guard giving up on a parse, which a cheaper guard must not start doing)
#   * the trace reached classify (instrument control: an "at most" over a trace
#     that never judged anything is satisfied by nothing happening)
#   * the bound
h129_bound() {
  local label="$1" tf tally n shape c
  for shape in "" cwd; do
    tf="$WORK/h129-$2${shape:+-$shape}"
    c=""; [ -n "$shape" ] && c="$FIXG"
    : > "$H128_LOG"
    GUARD_CWD="$c" spawn_trace "$FIXG" "$3" "$4" "$5" "$tf"
    tally="$(spawn_tally "$tf")"
    shape="${shape:+, cwd in the input}"
    if [ -n "$7" ]; then
      assert_contains "$label$shape: denies $7" \
        "path:     $7\\n  category:" "$(cat "$tf.out")"
    else
      assert_eq "$label$shape: is allowed - prints nothing" "" "$(cat "$tf.out")"
    fi
    assert_eq "$label$shape: leaves the decline log empty" "0" "$(wc -c < "$H128_LOG" | tr -d ' ')"
    if [ "$(spawn_traced_calls "$tf" classify)" -ge 1 ]; then
      _ok "$label$shape: the trace reached classify (instrument control)"
    else _bad "$label$shape: the trace reached classify (instrument control)" "no classify call in the trace"; fi
    n="$(spawn_count "$tally" TOTAL)"
    if [ "$n" -le "$6" ]; then _ok "$label$shape: spawns at most $6 external processes"
    else _bad "$label$shape: spawns at most $6 external processes" "spawned $n
$(tally_detail "$tally")"; fi
  done
}

set_phase "$FIXG" RED
# AC-2's own control is its verdict: this is the call that NEEDS
# shell_assignments, and it is denied on the RESOLVED path, so a guard that
# skipped the resolution declines `"$F"` and fails the first assertion rather
# than passing a lower bound.
h129_bound 'AC-2: F=src/main.ts; sed -i s/a/b/ "$F"' varsed Bash command \
  'F=src/main.ts; sed -i s/a/b/ "$F"' 17 src/main.ts
h129_bound "AC-3: echo hi > docs/x.md" docsredir Bash command 'echo hi > docs/x.md' 10 ""
h129_bound "AC-4: Write src/main.ts" writesrc Write file_path 'src/main.ts' 4 src/main.ts
h129_bound "AC-4: Write docs/x.md" writedocs Write file_path 'docs/x.md' 2 ""

# ===========================================================================
# HARNESS-163 AC-1. The guard leaves a stamp for the session on every run, and
# it costs no process once the stamp's directory exists. Every input above has
# no session id, so none of them reaches the write: by themselves those counts
# would say nothing about it. Each path is therefore run again here with one,
# `session_id` first as the client writes it.
#
# The numbers are not new: each is the one this suite already holds that path
# to (0, 0, 10, 12, 4 and 2, above), and the run with the session id has to
# spawn exactly as many as the same input without it. The stamp is in the same
# answer as the count, so a guard that never reached the write cannot pass by
# spending nothing on it. RED ON ARRIVAL: every line that names a stamp.
describe "HARNESS-163 AC-1  the stamp costs no process"

H163_Q="$WORK/h163-q"
# h163_twin <label> <trace> <payload> <bound> <deny path | "">
h163_twin() {
  local tf="$WORK/h163-$2" base n said=within
  spawn_trace_payload "$FIXG" "$3" "$tf-base"
  base="$(spawn_count "$(spawn_tally "$tf-base")" TOTAL)"
  rm -rf "$H163_Q"; mkdir -p "$H163_Q/guard-alive"
  spawn_trace_payload "$FIXG" "{\"session_id\":\"h163-twin\",${3#\{}" "$tf" HARNESS_RUN_QUEUE_DIR="$H163_Q"
  _t="$(spawn_tally "$tf")"
  n="$(spawn_count "$_t" TOTAL)"
  if [ -n "$5" ]; then
    assert_contains "HARNESS-163 AC-1: $1, with a session id: denies $5" \
      "path:     $5\\n  category:" "$(cat "$tf.out")"
  else
    assert_eq "HARNESS-163 AC-1: $1, with a session id: is allowed - prints nothing" "" "$(cat "$tf.out")"
  fi
  [ "$n" -le "$4" ] || said="over: $(tally_detail "$_t")"
  assert_eq "HARNESS-163 AC-1: $1: with a session id it leaves a stamp, and spawns what it does without one, at most $4" \
    "$base processes, within $4, a stamp" \
    "$n processes, $said $4, $(if [ -f "$H163_Q/guard-alive/h163-twin" ]; then printf 'a stamp'; else printf 'no stamp'; fi)"
}

set_phase "$FIXG" ""
h163_twin "Bash git status, no story active" idle "$(h128_payload Bash command 'git status')" 0 ""
set_phase "$FIXG" RED
h163_twin "Bash git status, story active (the fast path)" fast "$(h128_payload Bash command 'git status')" 0 ""
h163_twin "Bash echo hi > docs/x.md (parsed, allowed)" docsredir "$(h128_payload Bash command 'echo hi > docs/x.md')" 10 ""
h163_twin "Bash echo hi > src/main.ts (parsed, denied)" srcredir "$(h128_payload Bash command 'echo hi > src/main.ts')" 12 src/main.ts
h163_twin "Write src/main.ts" writesrc "$(h128_payload Write file_path 'src/main.ts')" 4 src/main.ts
h163_twin "Write docs/x.md" writedocs "$(h128_payload Write file_path 'docs/x.md')" 2 ""

# The first call of a machine's first session: the directory is made, once.
rm -rf "$H163_Q"
_p="$(h128_payload Bash command 'git status')"
spawn_trace_payload "$FIXG" "{\"session_id\":\"h163-first\",${_p#\{}" "$WORK/h163-first" HARNESS_RUN_QUEUE_DIR="$H163_Q"
assert_eq "HARNESS-163 AC-1: with no guard-alive directory yet, git status costs one mkdir and nothing else" \
  "1 mkdir, 1 in all, a stamp" \
  "$(_t="$(spawn_tally "$WORK/h163-first")"; printf '%s mkdir, %s in all, ' "$(spawn_count "$_t" mkdir)" "$(spawn_count "$_t" TOTAL)")$(if [ -f "$H163_Q/guard-alive/h163-first" ]; then printf 'a stamp'; else printf 'no stamp'; fi)"

# ===========================================================================
# HARNESS-174 AC-8. A command that holds a `cd` is judged piece by piece. The
# bounds are the criterion's own (settled, not tuned here): what each command
# cost before the story plus 3 for one more scan of the command, and for the
# two rows whose writes are in two directories, and are parsed twice, the 26
# that is the most this suite allows any call. h129_bound's classify assertion
# is the control: a guard that judged nothing cannot pass by spending nothing.
describe "HARNESS-174 AC-8  a command that changes directory costs a bounded number of processes"

set_phase "$FIXG" RED
h129_bound "HARNESS-174 AC-8: cd src && echo x > main.ts" h174-redir Bash command \
  'cd src && echo x > main.ts' 16 src/main.ts
h129_bound "HARNESS-174 AC-8: cd src && cd ../docs && cd ../src && rm main.ts" h174-walk Bash command \
  'cd src && cd ../docs && cd ../src && rm main.ts' 18 src/main.ts
h129_bound "HARNESS-174 AC-8: rm src/main.ts; cd docs" h174-before Bash command \
  'rm src/main.ts; cd docs' 16 src/main.ts
h129_bound "HARNESS-174 AC-8: ( cd docs && echo a > notes.md ); rm src/main.ts" h174-sub Bash command \
  '( cd docs && echo a > notes.md ); rm src/main.ts' 26 src/main.ts
h129_bound "HARNESS-174 AC-8: cd docs && echo a > notes.md; cd ../src && touch new.ts" h174-two Bash command \
  'cd docs && echo a > notes.md; cd ../src && touch new.ts' 26 src/new.ts

# ===========================================================================
describe "HARNESS-129 AC-7  to_rel leaves the shell as it found it"

# In-process, in THIS shell, with lib.sh as sourced above (against $FIX). Every
# call is `to_rel ... > file`, never `$(to_rel ...)`: a command substitution is
# a subshell, and a nocasematch it left on would vanish with it - the
# assertion would pass over exactly the leak it exists to catch.
#
# Passes on arrival: today's to_rel folds case with `tr` in a subshell and
# touches no shell option. It is earned at GATES by DV-3 (the restore removed,
# the "still off" assertion must fail).
_h129_root="$HARNESS_ROOT"
_h129_up="$(printf '%s' "$_h129_root" | tr 'a-z' 'A-Z')"
_h129_had_nocase=off; shopt -q nocasematch && _h129_had_nocase=on
_h129_had_lcall="${LC_ALL-<unset>}"

# h129_nocase   `on` or `off`: the shell's nocasematch now.
h129_nocase() { if shopt -q nocasematch; then printf on; else printf off; fi; }
# h129_case_a   Whether `case A in a)` matches in THIS shell now.
h129_case_a() { case A in a) printf match ;; *) printf 'no match' ;; esac; }

assert_eq "AC-7 precondition: the root spelled in upper case differs from its own spelling" \
  "differs" "$([ "$_h129_up" != "$_h129_root" ] && printf differs || printf same)"

# nocasematch OFF before the call, through each of to_rel's three returns.
shopt -u nocasematch
to_rel "$_h129_up/src/main.ts" > "$WORK/h129-tr"
assert_eq "AC-7: to_rel on a path under the root spelled in upper case prints the repo-relative path" \
  "src/main.ts" "$(cat "$WORK/h129-tr")"
assert_eq "AC-7: after that call nocasematch is still off" "off" "$(h129_nocase)"
assert_eq "AC-7: after that call a case test of A against the pattern a does not match" \
  "no match" "$(h129_case_a)"
to_rel "/h129-outside/src/main.ts" > "$WORK/h129-tr"
assert_eq "AC-7 control: to_rel on a path outside the root prints nothing" "" "$(cat "$WORK/h129-tr")"
assert_eq "AC-7: after the outside-the-root return nocasematch is still off" "off" "$(h129_nocase)"
to_rel "$_h129_root-sib/src/main.ts" > "$WORK/h129-tr"
assert_eq "AC-7 control: to_rel on a sibling whose name only extends the root's prints nothing" \
  "" "$(cat "$WORK/h129-tr")"
to_rel "src/x.ts" > "$WORK/h129-tr"
assert_eq "AC-7: to_rel on a relative path prints it" "src/x.ts" "$(cat "$WORK/h129-tr")"
assert_eq "AC-7: after the relative-path return nocasematch is still off" "off" "$(h129_nocase)"

# nocasematch ON before the call: still on after, on each return.
shopt -s nocasematch
to_rel "$_h129_up/src/main.ts" > "$WORK/h129-tr"
assert_eq "AC-7: with nocasematch on before, it is still on after a path under the root" "on" "$(h129_nocase)"
to_rel "/h129-outside/src/main.ts" > "$WORK/h129-tr"
assert_eq "AC-7: with nocasematch on before, it is still on after a path outside the root" "on" "$(h129_nocase)"
to_rel "src/x.ts" > "$WORK/h129-tr"
assert_eq "AC-7: with nocasematch on before, it is still on after a relative path" "on" "$(h129_nocase)"
shopt -u nocasematch

# The locale (C-3 step 7: restored on every return, as nocasematch is).
unset LC_ALL
to_rel "$_h129_up/src/main.ts" > "$WORK/h129-tr"
assert_eq "C-3 step 7: LC_ALL unset before to_rel is still unset after" "<unset>" "${LC_ALL-<unset>}"
LC_ALL=POSIX
to_rel "$_h129_up/src/main.ts" > "$WORK/h129-tr"
assert_eq "C-3 step 7: LC_ALL=POSIX before to_rel is still POSIX after" "POSIX" "${LC_ALL-<unset>}"

# path_is_implausible switches LC_ALL to C for its two pattern tests and puts
# the caller's back (C-3 step 9). The hook calls it in its main shell, so a
# leak would stay for the rest of the run. In-process, not in `$( )`, for the
# reason AC-7's header gives. An ASCII token, so the call gets past the early
# returns to the restore. Story R-1, diff review round 1, finding 1.
unset LC_ALL
path_is_implausible "src/x.ts"
assert_eq "C-3 step 9: LC_ALL unset before path_is_implausible is still unset after" "<unset>" "${LC_ALL-<unset>}"
LC_ALL=POSIX
path_is_implausible "src/x.ts"
assert_eq "C-3 step 9: LC_ALL=POSIX before path_is_implausible is still POSIX after" "POSIX" "${LC_ALL-<unset>}"

# to_rel folds A-Z and nothing else (C-3 step 7), as `tr 'A-Z' 'a-z'` did: a
# root holding E-acute does not contain the e-acute spelling of the same path,
# even in a locale where bash's nocasematch folds the pair. Story R-1, diff
# review round 1, finding 2. The control is that the fold exists in the locale
# chosen - without it the case would pass against any to_rel at all. The first
# candidate whose control holds is used (C.UTF-8 exists on ubuntu-latest); on a
# host with none, the three assertions are recorded as skipped, visibly, so the
# count is the same on every host and the floor does not depend on one.
_h129_Eac="$(printf '\303\211')"; _h129_eac="$(printf '\303\251')"
_h129_utf=""
for _h129_l in C.UTF-8 C.utf8 en_US.UTF-8; do
  { LC_ALL=$_h129_l; } 2>/dev/null
  shopt -s nocasematch
  [[ "$_h129_eac" == "$_h129_Eac" ]] && _h129_utf=$_h129_l
  shopt -u nocasematch
  [ -n "$_h129_utf" ] && break
done
if [ -n "$_h129_utf" ]; then
  LC_ALL=$_h129_utf
  shopt -s nocasematch
  assert_eq "C-3 step 7 control: under $_h129_utf bash's nocasematch folds E-acute and e-acute" \
    "folds" "$([[ "$_h129_eac" == "$_h129_Eac" ]] && printf folds || printf 'does not fold')"
  shopt -u nocasematch
  HARNESS_ROOT="D:/H129-Tmp/$_h129_Eac"
  to_rel "D:/h129-tmp/$_h129_eac/q" > "$WORK/h129-tr"
  assert_eq "C-3 step 7: under $_h129_utf to_rel does not treat the e-acute spelling as under an E-acute root" \
    "" "$(cat "$WORK/h129-tr")"
  to_rel "D:/h129-tmp/$_h129_Eac/q" > "$WORK/h129-tr"
  assert_eq "C-3 step 7: under $_h129_utf to_rel still folds A-Z beside the E-acute and prints the path" \
    "q" "$(cat "$WORK/h129-tr")"
  HARNESS_ROOT="$_h129_root"
else
  printf '    SKIP C-3 step 7 non-ASCII fold: no UTF-8 locale on this host folds E-acute and e-acute\n'
  for _h129_l in control e-acute E-acute; do
    assert_eq "C-3 step 7 ($_h129_l) skipped: no UTF-8 locale on this host" skipped skipped
  done
fi

# Put the suite's own shell back as it was.
if [ "$_h129_had_lcall" = "<unset>" ]; then unset LC_ALL; else LC_ALL="$_h129_had_lcall"; fi
if [ "$_h129_had_nocase" = on ]; then shopt -s nocasematch; else shopt -u nocasematch; fi

summary "spawns"
