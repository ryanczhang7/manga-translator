#!/usr/bin/env bash
# Shared helpers for the harness's own tests.
#
# These test the harness, not a project built with it: the hooks, the path
# classifier and the phase lock. They need nothing but bash, git and coreutils,
# which is deliberate - they must run on a machine where no stack has been
# chosen yet.
#
# Every test runs against a FIXTURE repository in a temp directory, never
# against this checkout: a test that writes to the real tree, or that reads the
# real .claude/state, would be both dangerous and dependent on whatever story
# happens to be active.

set -uo pipefail

# scripts/selftest.sh warns on stderr about other harness test runs it finds in
# `ps -ef` (HARNESS-074), and HARNESS_PS_LISTING replaces that listing with a
# file. Pointing it at /dev/null here - unconditionally, exported - makes every
# fixture run any suite starts see an empty host and print nothing, whatever
# else the machine is running; that is what keeps selftest.test.sh's empty-
# stderr goldens and run-lock.test.sh's fixtures deterministic. Only
# host-load.test.sh points it at listings of its own, per call.
export HARNESS_PS_LISTING=/dev/null

# A full gates.sh or selftest.sh run waits in the machine-wide run queue
# (HARNESS-108, scripts/run-queue.sh) while another full run anywhere on the
# host holds it. A suite's fixture runs must never join the HOST's queue: the
# outer self-test holds it, so they would wait on their own ancestor, and a
# suite run by hand would wait on whatever else the machine is doing. `off` -
# unconditionally, exported - keeps every fixture run any suite starts out of
# the queue, as HARNESS_PS_LISTING above keeps it out of `ps`. Only
# run-queue.test.sh turns it on, per call, with a queue directory of its own.
export HARNESS_RUN_QUEUE=off

# phase.sh set refuses, and doctor.sh prints a guard row, when CLAUDECODE is 1
# and the phase guard left no fresh stamp for CLAUDE_CODE_SESSION_ID
# (HARNESS-163). A suite run from a Claude Code session inherits both, and its
# fixtures would then be judged by the real session's stamp: green or red by how
# long ago the guard last ran. Unset - unconditionally - every fixture run any
# suite starts is a terminal's. Only phase.test.sh and doctor.test.sh set them,
# per call, with an id and a queue directory of their own.
unset CLAUDECODE CLAUDE_CODE_SESSION_ID

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$TESTS_DIR/../.." && pwd)"

_pass=0; _fail=0; _current=""

# --- reporting ---------------------------------------------------------------

describe() { _current="$1"; printf '\n  %s\n' "$1"; }

_ok()  { _pass=$((_pass+1)); [ -n "${VERBOSE:-}" ] && printf '    ok   %s\n' "$1"; return 0; }
_bad() {
  _fail=$((_fail+1))
  printf '    FAIL %s\n' "$1"
  printf '%s\n' "$2" | sed -e 's/^/         /'
}

# summary <suite name>
#
# THE FORMAT STRING BELOW IS LOAD BEARING OUTSIDE THIS FILE. scripts/selftest.sh
# reads the `N` of `<name>: N passed, M failed` back out of each suite's stdout
# and compares it against that suite's floor in .claude/tests/floors.conf - so
# this is the count a suite declares it did, and not merely something printed
# for a human. It is matched anchored and by name,
# `^<name>: ([0-9]+) passed, ([0-9]+) failed$`, and the LAST match wins.
#
# Change the wording and every floor stops being read. `.claude/tests/
# selftest.test.sh` pins the string at the other end so that cannot happen
# quietly; if you are here to reword it, change that suite in the same commit.
summary() { # <suite name>
  printf '\n%s: %d passed, %d failed\n' "$1" "$_pass" "$_fail"
  [ "$_fail" -eq 0 ] || return 1
  return 0
}

assert_eq() { # <what> <expected> <actual>
  if [ "$2" = "$3" ]; then _ok "$1"; else _bad "$1" "expected: $2
actual:   $3"; fi
}

assert_contains() { # <what> <needle> <haystack>
  case "$3" in
    *"$2"*) _ok "$1" ;;
    *) _bad "$1" "expected to contain: $2
actual:               $3" ;;
  esac
}

# assert_not_contains <what> <needle> <haystack>   The negative control's
# assertion. "It reports X" is satisfied by a run that reports X AND the wrong
# thing beside it, so a criterion phrased as "something other than PASS" needs
# this rather than a second assert_contains.
assert_not_contains() { # <what> <needle> <haystack>
  case "$3" in
    *"$2"*) _bad "$1" "expected NOT to contain: $2
actual:                   $3" ;;
    *) _ok "$1" ;;
  esac
}

# --- processes ---------------------------------------------------------------

# hold_until_killed <varname>   Start a process that lives until it is
# signalled or the calling shell ($$) has gone, and put its pid in <varname>.
# No wall-clock bound. The stand-in for a RUNNING mutation (HARNESS-091).
# Its stdin, stdout and stderr are /dev/null: a holder that kept the caller's
# stdout would hold open any $( ) or pipe the caller sits in, until it exited.
hold_until_killed() {
  local parent=$$
  ( trap 'kill "$s" 2>/dev/null; exit 0' TERM INT
    while kill -0 "$parent" 2>/dev/null; do sleep 1 & s=$!; wait "$s"; done ) </dev/null >/dev/null 2>&1 &
  printf -v "$1" '%s' "$!"
}

# --- fixture -----------------------------------------------------------------

# make_fixture   Creates a throwaway repository that looks enough like a project
# for the hooks to work on, and echoes its path. paths.conf and phases.conf are
# COPIES OF THE REAL ONES: the classification rules under test are the ones
# this repository actually ships. The harness stamp (VERSION) is not: it is
# the fixture's own, `1 (2000-01-01)`. So is the procedure file
# (.claude/harness/procedure.md, HARNESS-138): the one line
# `# fixture procedure`, written rather than copied, so doctor finds it there
# and no fixture changes when the real procedure's text does.
make_fixture() {
  local d
  d="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
  mkdir -p "$d/.claude/harness" "$d/.claude/state" "$d/src" "$d/src/lib" \
           "$d/tests" "$d/tests/guards" "$d/docs/backlog/stories"
  cp "$REPO_ROOT/.claude/harness/paths.conf"  "$d/.claude/harness/paths.conf"
  cp "$REPO_ROOT/.claude/harness/phases.conf" "$d/.claude/harness/phases.conf"
  cp "$REPO_ROOT/.claude/harness/models.conf" "$d/.claude/harness/models.conf" 2>/dev/null
  # The harness stamp is the fixture's own, on purpose (HARNESS-116): a copy of
  # the real one made every suite's input change with each release. paths.conf,
  # phases.conf and models.conf above are still copies of the real ones.
  printf '1 (2000-01-01)\n' > "$d/.claude/harness/VERSION"
  printf '# fixture procedure\n' > "$d/.claude/harness/procedure.md"
  printf 'export const x = 1\n' > "$d/src/main.ts"
  printf 'test("x", () => {})\n' > "$d/tests/main.test.ts"
  printf '# notes\n' > "$d/docs/notes.md"
  # Paths whose NAME contains the two-character sequence `-i`. WORLD-080: the
  # guard's `sed -i` extractor matched that substring anywhere after the word
  # `sed`, so `sed -n '1,5p' tests/guards/layer-imports.test.ts` - a pure read -
  # was refused as an in-place write, on the file it was reading. No path in
  # this fixture contained `-i`, which is the whole reason the suite passed
  # over the defect. One per category the classifier can reach:
  #   src/lib/layer-imports.ts        -> source
  #   tests/guards/layer-imports.test.ts -> test  (frozen in DONE, NOT in RED)
  #   notes-inline.txt                -> source, via the paths.conf fallback
  printf 'export const y = 2\n'  > "$d/src/lib/layer-imports.ts"
  printf 'test("y", () => {})\n' > "$d/tests/guards/layer-imports.test.ts"
  printf 'inline notes\n'        > "$d/notes-inline.txt"
  cat > "$d/.gitignore" <<'EOF'
node_modules/
dist/
.vitest/
playwright-report/
EOF
  git -C "$d" init -q 2>/dev/null
  git -C "$d" add -A >/dev/null 2>&1
  printf '%s' "$d"
}

# make_project_fixture   A fixture that can RUN the harness, not merely be
# classified by it: the real scripts and hooks copied in, so that gates.sh,
# phase.sh and doctor.sh execute against a throwaway project.conf. Echoes its
# path. The gate commands a suite writes into that conf should be `printf`s -
# these tests are about the gate machinery, not about any real toolchain.
make_project_fixture() {
  local d
  d="$(make_fixture)"
  cp -r "$REPO_ROOT/scripts"        "$d/scripts"
  cp -r "$REPO_ROOT/.claude/hooks"  "$d/.claude/hooks"
  git -C "$d" add -A >/dev/null 2>&1
  git -C "$d" -c user.email=t@t -c user.name=t commit -qm fixture >/dev/null 2>&1
  printf '%s' "$d"
}

# write_conf <fixture>   project.conf body on stdin, with BOOTSTRAPPED=yes so
# the fixture behaves like a project whose stack is real.
write_conf() {
  { printf 'BOOTSTRAPPED=yes\n'; cat; } > "$1/.claude/harness/project.conf"
}

# story <fixture> <id> <phase>   A minimal story file, plus any extra
# frontmatter lines on stdin.
story() {
  local extra; extra="$(cat)"
  mkdir -p "$1/docs/backlog/stories"
  {
    printf -- '---\nid: %s\ntitle: Fixture story\nslug: fixture\ntype: feature\nstatus: todo\nphase: %s\nbranch: story/%s-fixture\n' "$2" "$3" "$2"
    [ -n "$extra" ] && printf '%s\n' "$extra"
    printf -- '---\n\n## Acceptance criteria\n\n- **AC-1** - it works.\n\n## Gate results\n\n## Notes\n'
  } > "$1/docs/backlog/stories/$2.md"
}

# procedure_view <root>   The text of /advance-story as eleven suites read it
# (HARNESS-136, AC-5): <root>'s .claude/commands/advance-story.md, and, when
# <root>'s .claude/harness/procedure.md exists, one empty line and then that
# file. The procedure moved out of the command file into the harness file;
# the command keeps its frontmatter and a short body. A fixture that writes
# one self-contained command file and no procedure file reads exactly as it
# did before the move, and a tree that has both reads as one document, the
# frontmatter first. Two `cat`s, no other fork; the caller has already
# checked that the command file exists.
procedure_view() { # <root>
  cat "$1/.claude/commands/advance-story.md"
  if [ -f "$1/.claude/harness/procedure.md" ]; then
    printf '\n'
    cat "$1/.claude/harness/procedure.md"
  fi
}

# set_phase <fixture> <PHASE>   Activates a story in the fixture. An empty
# phase clears it, which is how "no active story" is tested.
set_phase() {
  if [ -z "${2:-}" ]; then
    rm -f "$1/.claude/state/current-story.env"
  else
    printf 'STORY_ID=T-1\nSTORY_SLUG=fixture\nSTORY_TYPE=feature\nPHASE=%s\nBRANCH=story/T-1-fixture\n' "$2" \
      > "$1/.claude/state/current-story.env"
  fi
}

# --- driving the hook --------------------------------------------------------

# json_str <text>   The text as a JSON string body. awk, not parameter
# expansion: `${s//\\/\\\\}` is not a reliable way to double a backslash in
# bash, and a helper that silently drops every backslash before the hook runs
# makes a test about backslashes assert nothing. That is exactly what happened
# to the "escaped redirect inside a string" case for a while.
json_str() {
  printf '%s' "$1" | awk 'BEGIN { ORS = "" }
    { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t")
      if (NR > 1) printf "\\n"
      printf "%s", $0 }'
}

# hook_cwd_field   `"cwd":"<GUARD_CWD>",` when GUARD_CWD is set, else nothing.
# The host sends the session's working directory in every hook input. It is
# placed ahead of tool_name, as the host places it (HARNESS-035).
hook_cwd_field() {
  [ -n "${GUARD_CWD:-}" ] && printf '"cwd":"%s",' "$(json_str "$GUARD_CWD")"
  return 0
}

# guard <fixture> <tool> <key> <value>   Runs the real phase-guard hook and
# echoes the denial reason, or nothing when the write was allowed. With
# GUARD_CWD set, the input carries that `cwd` (HARNESS-035).
guard() {
  local out r BS
  out="$(printf '{%s"tool_name":"%s","tool_input":{"%s":"%s"}}' "$(hook_cwd_field)" "$2" "$3" "$(json_str "$4")" \
    | CLAUDE_PROJECT_DIR="$1" bash "$REPO_ROOT/.claude/hooks/phase-guard.sh" 2>&1)"
  case "$out" in
    *'"permissionDecision":"deny"'*) ;;
    *) printf ''; return 0 ;;
  esac
  # The reason, unescaped enough to assert on. Parameter expansion rather than
  # sed: a suite about backslashes should not route its own assertions through
  # a tool whose handling of them varies by platform.
  BS=$(printf '\134')
  r="${out#*permissionDecisionReason\":\"}"
  r="${r%\"\}\}*}"
  # Quoted, so that the backslash is matched literally rather than read as the
  # pattern's own escape character - unquoted, this deletes every letter n.
  r="${r//"${BS}n"/ }"
  r="${r//"${BS}t"/ }"
  printf '%s' "$r"
}

guard_bash() { guard "$1" Bash command "$2"; }

# assert_allowed <fixture> <command> [label]
assert_allowed() {
  local r; r="$(guard_bash "$1" "$2")"
  if [ -z "$r" ]; then _ok "allows: ${3:-$2}"
  else _bad "allows: ${3:-$2}" "blocked with: $r"; fi
}

# assert_blocked <fixture> <command> <expected path> [label]
assert_blocked() {
  local r; r="$(guard_bash "$1" "$2")"
  if [ -z "$r" ]; then
    _bad "blocks: ${4:-$2}" "not blocked at all"
  else
    case "$r" in
      *"path:     $3 "*|*"path:     $3") _ok "blocks: ${4:-$2}" ;;
      *) _bad "blocks: ${4:-$2}" "blocked, but on the wrong path (wanted '$3'): $r" ;;
    esac
  fi
}

# --- the manifest parser (HARNESS-024) -----------------------------------------
#
# gates.sh, doctor.sh and task.sh each parsed project.conf with a `sed` trim()
# and a `cut -d'|'` per field. These helpers are the instruments that judge the
# rewrite: a synthetic manifest and its goldens, a trace counter, and the trim
# oracle. Ported in shape from manga-translator MT-040 (d668336); the fixture
# is NOT downstream's - it is upstream-owned and synthetic, because an
# assertion about a real project's manifest values fails in every other tree.

# MANIFEST_FIXTURES   project.conf (well-formed, --audit rc 0), broken.conf (one
# of every --audit failure, rc 1), and the goldens captured from the scripts as
# they stood BEFORE the rewrite (ea0fba0). The story's handoff records how each
# golden was captured and its sha256. The directory's own .gitattributes keeps
# git from normalising the carriage returns some goldens contain.
MANIFEST_FIXTURES="$TESTS_DIR/fixtures/manifest"

# The shipped trim() body before HARNESS-024: the ORACLE for trim equivalence,
# and the needle AC-6 searches the three scripts for. A heredoc, so no quoting
# is lost on the way in.
TRIM_SED_BODY="$(cat <<'BODY'
sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
BODY
)"

# extract_fn <script> <name>   The source text of a function as the script
# defines it: from `<name>()` to the line where its braces balance. So a test
# exercises the definition the script SHIPS, not a copy pasted into the test.
# Empty when the script defines no such function.
extract_fn() {
  awk -v n="$2" '
    !on && $0 ~ ("^[[:space:]]*" n "[[:space:]]*[(][)]") { on = 1 }
    on {
      print
      o = gsub(/\{/, "{"); c = gsub(/\}/, "}"); d += o - c
      if (o + c > 0 && d <= 0) exit
    }' "$1"
}

# manifest_fixture   A project fixture (the real scripts and hooks copied in)
# whose project.conf is the synthetic well-formed manifest, committed, with no
# active story. Echoes its path. The goldens were captured through this same
# function, so the tree they describe is the tree the tests rebuild.
manifest_fixture() {
  local d
  d="$(make_project_fixture)"
  cp "$MANIFEST_FIXTURES/project.conf" "$d/.claude/harness/project.conf"
  git -C "$d" add -A >/dev/null 2>&1
  git -C "$d" -c user.email=t@t -c user.name=t commit -qm "manifest fixture" >/dev/null 2>&1
  printf '%s' "$d"
}

# use_manifest <fixture> <conf>   Make <conf> the fixture's project.conf.
use_manifest() { cp "$2" "$1/.claude/harness/project.conf"; }

# crlf_copy <in> <out>   The same manifest with every line ending CRLF.
crlf_copy() { awk '{ printf "%s\r\n", $0 }' "$1" > "$2"; }

# pad_manifest <in> <out>   The same manifest with exactly 100 comment and blank
# lines interleaved through it, deterministically: before input line i, padding
# is emitted until int(100 * i / N) lines have been written, so it is spread
# over the whole file and the LAST line has padding before it. Five shapes in
# rotation - a `#` comment, a blank line, a TAB-indented comment, a
# whitespace-only line, and a commented-out gate line full of pipes - none of
# which any parser may read as data.
pad_manifest() {
  awk 'NR == FNR { n = FNR; next }
       {
         want = int(100 * FNR / n)
         while (p < want) {
           k = p % 5
           if      (k == 0) printf "# padding comment %d\n", p
           else if (k == 1) printf "\n"
           else if (k == 2) printf "\t# tab-indented padding %d\n", p
           else if (k == 3) printf " \t  \n"
           else             printf "#\tgate | pad%d | required | . | exit 1\n", p
           p++
         }
         print
       }' "$1" "$1" > "$2"
}

# gates_golden <fixture> <list|audit|run>   gates.sh's output in that mode,
# stdout and stderr, then `rc=<status>`. In `run` mode the duration field
# `(<N>s` is normalised to `(Ns` - the ONE normalisation AC-3 allows - and
# nothing else is touched.
gates_golden() {
  local out rc
  case "$2" in
    list)  out="$( cd "$1" && bash scripts/gates.sh --list 2>&1 )"; rc=$? ;;
    audit) out="$( cd "$1" && bash scripts/gates.sh --audit 2>&1 )"; rc=$? ;;
    run)   out="$( cd "$1" && bash scripts/gates.sh 2>&1 )"; rc=$?
           out="$(printf '%s\n' "$out" | sed -E 's/\(([0-9]+)s([,)])/(Ns\2/g')" ;;
  esac
  printf '%s\nrc=%s\n' "$out" "$rc"
}

# doctor_golden <fixture>   The `Project toolchain` and `Test discovery`
# sections of doctor.sh's output, each from its heading to the next unindented
# line. The other sections carry this machine's paths and versions.
doctor_golden() {
  ( cd "$1" && bash scripts/doctor.sh 2>&1 ) \
    | awk '/^[^ ]/ { on = ($0 ~ /^Project toolchain/ || $0 ~ /^Test discovery$/) } on'
}

# MANIFEST_TASKS   Every task id in the synthetic manifest, plus one it lacks.
MANIFEST_TASKS="pipes where idle nope"

# task_golden <fixture> [nolist]   task.sh with no argument, then `task.sh <id>
# extra` for each of MANIFEST_TASKS, each block headed by the command and
# closed by its exit status. `nolist` leaves out the no-argument listing, which
# the CRLF golden must: that listing is one `awk` (out of scope, unchanged by
# the story), and what it prints for a CRLF manifest is the PLATFORM's, not the
# script's - MSYS awk reads in text mode and drops the carriage return, Linux
# awk keeps it in the last field. No single golden for it can hold on both.
task_golden() {
  local id out rc
  if [ "${2:-}" != nolist ]; then
    out="$( cd "$1" && bash scripts/task.sh 2>&1 )"; rc=$?
    printf '$ task.sh\n%s\nrc=%s\n' "$out" "$rc"
  fi
  for id in $MANIFEST_TASKS; do
    out="$( cd "$1" && bash scripts/task.sh "$id" extra 2>&1 )"; rc=$?
    printf '$ task.sh %s extra\n%s\nrc=%s\n' "$id" "$out" "$rc"
  done
}

# golden_check <what> <golden file> <actual file>   Byte-for-byte, with the
# first differing lines as the failure detail.
golden_check() {
  if cmp -s "$2" "$3"; then
    _ok "$1"
  else
    _bad "$1" "$(diff "$2" "$3" 2>&1 | awk 'NR <= 20')"
  fi
}

# trim_inputs <file>   AC-5's input set, one per line: every line of the
# synthetic manifest, then the six edge cases AC-5 names. Their line numbers
# are TRIM_EDGE+1 .. TRIM_EDGE+6, in this order; it sets TRIM_EDGE, the
# manifest's line count.
trim_inputs() {
  TRIM_EDGE="$(awk 'END { print NR }' "$MANIFEST_FIXTURES/project.conf")"
  { cat "$MANIFEST_FIXTURES/project.conf"
    printf '\n'                                   # +1 empty
    printf ' \t  \t \n'                           # +2 all whitespace
    printf '   inner  spaces   survive   \n'      # +3 multi-space around inner spaces
    printf '\ttab-padded value\t\t\n'             # +4 tab-padded
    printf 'no-surrounding-space\n'               # +5 no surrounding space
    printf ' crlf value \r\n'                     # +6 trailing carriage return
  } > "$1"
}

# trim_oracle <inputs> <out>   The shipped sed form, applied ONCE over the whole
# file: sed is line-oriented, so this is the per-line trim of every input
# without one process per line.
trim_oracle() { sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$1" > "$2"; }

# apply_trim <script> <inputs> <out> [print|assign]   Every input through the
# trim() the script defines. `print` (the default) calls it as `$(trim "$x")`,
# the form doctor.sh's release_of() keeps; `assign` as `trim "$x" var`, the
# form every parse-loop call site uses (C-1). The variable is preset to a
# sentinel, so a trim that ignores its second argument is seen to.
apply_trim() {
  local fn; fn="$(extract_fn "$1" trim)"
  ( eval "$fn"
    while IFS= read -r l || [ -n "$l" ]; do
      if [ "${4:-print}" = assign ]; then
        _trimmed="<unassigned>"; trim "$l" _trimmed >/dev/null; printf '%s\n' "$_trimmed"
      else
        printf '%s\n' "$(trim "$l")"
      fi
    done < "$2"
  ) > "$3" 2>/dev/null
}

# disagreements <expected> <actual>   "<count>" then up to three
# "line N: expected [..] got [..]" lines. A differing line count is itself a
# disagreement on every missing line.
disagreements() {
  awk 'NR == FNR { e[FNR] = $0; ne = FNR; next }
       { a[FNR] = $0; na = FNR }
       END {
         n = (ne > na ? ne : na); bad = 0; out = ""
         for (i = 1; i <= n; i++) if (!(i in e) || !(i in a) || e[i] != a[i]) {
           bad++
           if (bad <= 3) out = out sprintf("line %d: expected [%s] got [%s]\n", i, e[i], a[i])
         }
         printf "%d\n%s", bad, out
       }' "$1" "$2"
}

# line_of <n> <file>   Line n of a file, for the trim controls.
line_of() { awk -v n="$1" 'NR == n { print; exit }' "$2"; }

# TRACE_PS4   The PS4 traced_bash gives a traced script (HARNESS-146). bash
# repeats its FIRST character once per nesting level, so a record reads
# `+@xt@ cmd`, `++@xt@ cmd`. The marker, `${TRACE_PS4#+}`, is the six bytes
# `@xt@ `, chosen to occur in no traced command of this repository's scripts:
# with it, trace_externals finds a record that did not start its own line.
TRACE_PS4='+@xt@ '

# traced_bash <out-prefix> <bash arguments...>   `bash -x <bash arguments...>`
# with PS4 set to TRACE_PS4 and the trace (stderr) to <out-prefix>.trace.
# stdin, stdout and the working directory are the caller's; the status is
# bash's. PS4 goes in through BASH_ENV, from the one-line file
# <out-prefix>.ps4, never through the environment: a root shell ignores an
# inherited PS4. The file unsets BASH_ENV, so the traced script's own child
# shells start as they would untraced. The file's own line is traced under the
# old PS4, as `+ PS4='+@xt@ '`; trace_externals counts nothing in it.
traced_bash() {
  local pre="$1"; shift
  printf "PS4='%s'; unset BASH_ENV\n" "$TRACE_PS4" > "$pre.ps4"
  BASH_ENV="$pre.ps4" bash -x "$@" 2> "$pre.trace"
}

# trace_externals <trace> <script>...   AC-1's and AC-2's instrument. One
# "<count> <name>" line per external command found in a `bash -x` trace, then
# "<total> TOTAL".
#
# What it counts: every trace record whose FIRST WORD, after stripping the
# quotes bash -x adds (`'['`), is a program on PATH and is neither a bash
# builtin or keyword nor a function defined in the named scripts. Pure
# assignments (`+ kind=gate`) are skipped. One record is one exec'd process:
# bash -x traces each element of a pipeline, and each command substitution's
# commands, as a record of its own.
#
# What a record is (HARNESS-146). Several processes write one trace file, and
# a record can land in the middle of another's line: a long record goes out in
# more than one write(), at the 2048-byte stdio buffer, and another process's
# record can arrive between them. So:
#   1. In a trace taken with TRACE_PS4 (traced_bash), every occurrence of one
#      or more `+` then the marker starts a record, WHEREVER it is in the line
#      (the `+`s are the depth: subshells and command substitutions). It runs
#      to the next occurrence or the end of the line.
#   2. The text before a line's first marker, or a whole line with no marker,
#      is a record only in the unmarked form, `+`s then a space at the START of
#      the line: a `set -x` trace taken inside a suite's shell. Anything else
#      there - the tail of a record cut by an intruder, a continuation line of
#      a multi-line value - is a fragment and is not counted.
# Known limit: a continuation line that itself begins with `+`s and a space is
# counted, as it always was.
#
# What it does not count: forks that exec nothing (a `$(...)` whose body is all
# builtins). The criteria are about external processes, which is what the
# baseline counted. Process counts read from a trace, never wall clock, so the
# number is the same on CI and on a slow host.
trace_externals() {
  local trace="$1" funcs n w t total=0; shift
  funcs=" $(awk '/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\(\)/ {
      sub(/^[[:space:]]*/, ""); sub(/[[:space:]]*\(.*/, ""); printf "%s ", $0 }' "$@") "
  while read -r n w; do
    [ -n "$w" ] || continue
    case "$funcs" in *" $w "*) continue ;; esac
    t=" $(type -at -- "$w" 2>/dev/null | tr '\n' ' ') "
    case "$t" in *" builtin "*|*" keyword "*) continue ;; *" file "*) ;; *) continue ;; esac
    printf '%s %s\n' "$n" "$w"; total=$((total+n))
  done <<EOT
$(awk -v M="${TRACE_PS4#+}" '
    BEGIN { RE = "[+]+" M }
    function record(s,   a, w) {
      split(s, a)
      w = a[1]
      if (w ~ /^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=/) return
      gsub(/^\047|\047$/, "", w)
      if (w != "") n[w]++
    }
    {
      rest = $0
      if (match(rest, RE)) {
        head = substr(rest, 1, RSTART - 1)
        rest = substr(rest, RSTART + RLENGTH)
        marked = 1
      } else {
        head = rest
        marked = 0
      }
      if (head ~ /^\++ /) { sub(/^\++ /, "", head); record(head) }
      while (marked) {
        if (match(rest, RE)) {
          record(substr(rest, 1, RSTART - 1))
          rest = substr(rest, RSTART + RLENGTH)
        } else {
          record(rest)
          marked = 0
        }
      }
    }
    END { for (w in n) print n[w], w }' "$trace")
EOT
  printf '%s TOTAL\n' "$total"
}

# ext_count <counts> <name>   One name's count out of trace_externals' output;
# 0 when the name is absent.
ext_count() { printf '%s\n' "$1" | awk -v w="$2" '$2 == w { print $1; f = 1 } END { if (!f) print 0 }'; }

# trace_script <fixture> <out-prefix> <script> [args...]   Runs scripts/<script>
# in the fixture under traced_bash: the trace to <out-prefix>.trace (its PS4
# file beside it, <out-prefix>.ps4), stdout to <out-prefix>.out, the exit
# status to <out-prefix>.rc. Prints trace_externals' table for it, not counting
# functions defined in that script or in the hooks' lib.sh it may source. `-x`
# writes nothing to stdout, so <out-prefix>.out is the script's ordinary output
# - except inside a subshell whose stderr the script itself sends to stdout, as
# gates.sh does for a gate command.
trace_script() {
  local fix="$1" pre="$2" s="$3"; shift 3
  ( cd "$fix" && traced_bash "$pre" "scripts/$s" "$@" > "$pre.out" )
  printf '%s\n' "$?" > "$pre.rc"
  trace_externals "$pre.trace" "$fix/scripts/$s" "$fix/.claude/hooks/lib.sh"
}

# same_count <what> <counts over the plain manifest> <counts over the padded>
# AC-2's assertion: the two TOTALs are equal. On failure, both tables, so the
# report names the command whose count grew with the manifest.
same_count() {
  local a b
  a="$(ext_count "$2" TOTAL)"; b="$(ext_count "$3" TOTAL)"
  if [ -n "$a" ] && [ "$a" = "$b" ]; then
    _ok "$1"
  else
    _bad "$1" "plain manifest: $a processes; padded (+100 comment/blank lines): $b
by command, plain:
$2
by command, padded:
$3"
  fi
}

# --- files refresh-harness.sh LEAVES (HARNESS-145) ---------------------------

# The rule (HARNESS-070, HARNESS-099, gates.test.sh above ship69): a suite may
# read the real tree, but an assertion over a file refresh-harness.sh LEAVES
# (CLAUDE.md, project.conf, project-floors.conf, project-*.test.sh) must
# execute the same number of assertions whatever that file says, because the
# floor is measured on the template and a consumer cannot lower it; and it may
# not be about the template's text when the tree is not the template.
#
# HARNESS-145 moves "is this the template" here, one reader for every suite,
# and gives it three answers. left_reading <root> <story id>:
#   bootstrapped  BOOTSTRAPPED, read as gates.sh reads it, is yes: a real
#                 project, the file is its own;
#   template      it is not, and the tree holds docs/backlog/stories/<id>.md:
#                 this repository, or a copy fresh enough that the file must
#                 still say what the pins say;
#   adopted       it is not, and the tree does not hold that story file: a
#                 copy taken before the pins it now carries, whose file is the
#                 template's as it was then. docs/** is never overwritten by a
#                 refresh, so the story files a tree holds date its copy.
#
# Two things a later story must know:
#   - a story that adds a CLAUDE.md pin, or changes the text one expects, sets
#     LEFT_SINCE_CLAUDE_MD to its own id in the same commit;
#   - a pin over another LEFT file names its own story the same way, in a
#     LEFT_SINCE_<FILE> constant of its own (LEFT_SINCE_PROJECT_CONF below).
# Nothing enforces either. And the story file a constant names must never be
# pruned from this repository: without it this tree reads adopted and every pin
# stands down in silence.
# What can be pinned is the constant itself (HARNESS-186): left_witness, below,
# reads the same tree from other evidence, and left_since_pin holds the two
# against each other in one assertion that is true in a set-up project and in
# an adopted copy too - and that fails when the constant's story file is gone
# while a later one remains. A story that adds a LEFT_SINCE_<FILE> constant
# can pin it the same way, with its own id written out at the call.
# HARNESS-154 moved three paragraphs out of CLAUDE.md and changed the text
# the pins there expect (story C-7).
LEFT_SINCE_CLAUDE_MD="HARNESS-154"
# HARNESS-137 added the `# Format:  repeated-by` line of project.conf, the one
# line gates.test.sh's doc143 pins there, and nothing has changed it since.
LEFT_SINCE_PROJECT_CONF="HARNESS-137"

# left_reading <root> <story id>   prints bootstrapped, template or adopted
# and nothing else; nothing on stderr, exit 0, whatever the tree holds. The
# file is tested for first and handed to awk as an argument: a redirect from a
# missing file is the shell's, and prints. The first ^BOOTSTRAPPED= line, the
# text after the first =, all whitespace (a CRLF's CR included) removed, empty
# meaning no: gates.sh's reading.
left_reading() {
  local _b=""
  if [ -f "$1/.claude/harness/project.conf" ]; then
    _b="$(awk '/^BOOTSTRAPPED=/ { print; exit }' "$1/.claude/harness/project.conf")"
  fi
  _b="${_b#*=}"; _b="${_b//[[:space:]]/}"; [ -n "$_b" ] || _b=no
  if [ "$_b" = yes ]; then printf bootstrapped; elif [ -f "$1/docs/backlog/stories/$2.md" ]; then printf template; else printf adopted; fi
  return 0
}

# left_witness <root> <story id>   prints what left_reading SHOULD say of the
# tree, from other evidence, so that a pin can hold one against the other. It
# neither calls left_reading nor shares a BOOTSTRAPPED reader with it: a shared
# one would drift with it and the pin would go blind. gates.sh's rule, written
# again: the first BOOTSTRAPPED= line, the text after the first =, all
# whitespace (a CR included) removed, exactly yes. Otherwise template when the
# highest-numbered <prefix>-<digits>.md is at or above the id's number, which is
# to say when any one of them is, and adopted when none is. 10# because 089 is
# not an octal number. One word and exit 0, nothing on stderr; for an id that is
# not <prefix>-<digits>, no word at all, so a pin given one fails.
left_witness() {
  local _conf="$1/.claude/harness/project.conf" _pre="${2%-*}" _id="${2##*-}" _l _f _n
  case "$2" in ?*-*) ;; *) return 0 ;; esac
  case "$_id" in ''|*[!0-9]*) return 0 ;; esac
  if [ -f "$_conf" ] && [ -r "$_conf" ]; then
    while IFS= read -r _l || [ -n "$_l" ]; do
      case "$_l" in BOOTSTRAPPED=*) ;; *) continue ;; esac
      _l="${_l#*=}"
      if [ "${_l//[[:space:]]/}" = yes ]; then printf bootstrapped; return 0; fi
      break
    done < "$_conf"
  fi
  for _f in "$1/docs/backlog/stories/$_pre"-*.md; do
    _n="${_f##*/"$_pre"-}"; _n="${_n%.md}"
    case "$_n" in ''|*[!0-9]*) continue ;; esac
    if [ -f "$_f" ] && [ "$((10#$_n))" -ge "$((10#$_id))" ]; then printf template; return 0; fi
  done
  printf adopted
}

# left_since_pin <what> <root> <constant value> <pinned id>   EXACTLY ONE
# assertion on every tree: the constant is the id written at the call, and
# left_reading by the constant says what left_witness says by that id. It does
# not stand down on any word: adopted against template is the constant's story
# file gone from a tree that holds later ones, which left_pin would pass.
left_since_pin() {
  assert_eq "$1" "$4 $(left_witness "$2" "$4")" "$3 $(left_reading "$2" "$3")"
}

# left_pin <reading> <what> <expected> <actual>   EXACTLY ONE assertion on
# every reading. template: assert_eq, title unchanged. bootstrapped, adopted:
# one pass, and <expected> and <actual> are neither compared nor printed.
# Anything else: one failure - a reading that is none of the three words is
# never a stand-down.
left_pin() {
  case "$1" in
    template) assert_eq "$2" "$3" "$4" ;;
    bootstrapped|adopted) _ok "$2 [not judged: $1 tree, the file is the project's own]" ;;
    *) _bad "$2" "the reading is '$1', which is not bootstrapped, template or adopted" ;;
  esac
}

# left_drop <reading> <relative path>   filters a guard's verdict, whose lines
# are `<relative path>: <reason>`. bootstrapped, adopted: every line that
# BEGINS `<relative path>: ` (a fixed string at column 0, so docs/CLAUDE.md
# and a reason that mentions the path both survive) is dropped, every other
# line passes in order. template, or any other word: everything passes. It
# reads all of stdin, so it is safe after a pipe under pipefail.
left_drop() {
  case "$1" in
    bootstrapped|adopted) awk -v p="$2: " 'index($0, p) != 1' ;;
    *) cat ;;
  esac
}
