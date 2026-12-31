#!/usr/bin/env bash
# Do the deny rules in .claude/settings.json still match what the state
# directory actually holds?
#
# `.claude/state/` used to be denied wholesale - `Write(./.claude/state/**)` -
# which was right about the two files that carry evidence and wrong about
# everything else in there. It also covered the two TRACKED documents, so the
# README describing the directory could not be edited by the tools it describes,
# and it covered tool exhaust, so a leftover `mutations/*.bak` - which the
# harness itself treats as a "the restore failed, go and look" signal - could not
# be cleaned up after being acted on.
#
# The rules are now per file, which is more accurate and less durable: a state
# file added later gets no protection until somebody remembers a line, and that
# is a worse failure than the one the narrowing fixed. So it is not left to
# discipline. `.claude/state/README.md` carries a `Hand-editable` column and this
# suite checks the two against each other in BOTH directions.
#
# The checks are a function over a (settings, README) PAIR rather than statements
# about the live files, for one reason: the live files are the only ones a suite
# like this is tempted to assert against, and then every assertion in it passes on
# its first run and forever, whether or not it checks anything. Mutating the real
# settings.json to earn them is not an option either - the runtime reads
# permissions and hooks live, so a suite that edits them mid-run is changing the
# rules it is running under. So `problems` takes a pair, the real pair must produce
# none, and each way of getting it wrong is a fixture that must produce a specific
# one.
#
# WHICH RULE PROTECTS A FILE. An `Edit(path)` rule is the only file deny rule
# the runtime matches, and it covers every file-editing tool - Write, Edit,
# MultiEdit and NotebookEdit alike. A `Write(path)` or `MultiEdit(path)` rule is
# not matched at all: the CLI prints a startup warning naming it ("is not matched
# by file permission checks - only Edit(path) rules are") and discards it. This
# suite used to DEMAND a Write, an Edit and a MultiEdit rule per protected file,
# so it was green while requiring two rules in three that did nothing - a rule
# probed only against fixtures its author wrote. Now each `no` row demands its
# one `Edit` rule, and a `Write`/`MultiEdit`/`NotebookEdit` rule under the state
# directory is reported as DEAD, whatever the README says about its path, so
# removing one is never mistaken for dropping protection. That the Edit rule
# really refuses the Write tool comes from the CLI's own warning text, not from
# anything this repository can run; HARNESS-050's DV-2 is the observation that
# backs it.
#
# Verified separately by probe, since the rules are enforced by the runtime and
# not by anything in this repository: a file-specific deny blocks a Bash append
# and a Bash `rm` of that exact path, not merely the file-editing tools. The
# narrowing gave up nothing on the two files that matter.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

TAB="$(printf '\t')"

# rows <readme>   "<path><TAB><yes|no>" per table row.
rows() {
  awk -F'|' '
    /^[[:space:]]*\|/ {
      p = $2; e = $(NF - 1)
      gsub(/^[ \t`]+|[ \t`]+$/, "", p)
      gsub(/^[ \t]+|[ \t]+$/, "", e)
      if (p == "" || p ~ /^-+$/ || tolower(p) == "file") next
      print p "\t" tolower(e)
    }' "$1"
}

# problems <settings> <readme>   One line per disagreement; silence means they
# agree. Every check in this suite is this function on some pair.
problems() {
  local settings="$1" readme="$2" r path editable rule has d row denied
  r="$(rows "$readme")"
  [ -n "$r" ] || { printf 'no parseable table in %s\n' "$readme"; return 0; }

  # 1. Every row answers the question. A blank cell is a state file added
  #    without anybody deciding whether hand edits to it are a problem.
  while IFS="$TAB" read -r path editable; do
    [ -n "$path" ] || continue
    case "$editable" in
      yes|no) ;;
      *) printf "%s: hand-editable says '%s'; it must say yes or no\n" "$path" "$editable" ;;
    esac
  done <<< "$r"

  # 2. Forwards: a `no` row has its `Edit` rule, a `yes` row has none.
  while IFS="$TAB" read -r path editable; do
    [ -n "$path" ] || continue
    rule="\"Edit(./.claude/state/$path)\""
    if grep -qF -- "$rule" "$settings"; then has=1; else has=0; fi
    if [ "$editable" = "no" ] && [ "$has" = 0 ]; then
      printf '%s: not hand-editable, but settings.json has no %s\n' "$path" "$rule"
    elif [ "$editable" = "yes" ] && [ "$has" = 1 ]; then
      printf '%s: hand-editable, but settings.json denies it with %s\n' "$path" "$rule"
    fi
  done <<< "$r"

  # 3. Dead rules: a file deny rule the runtime does not match. Exactly these
  #    three tool names - `Read(...)` and `Bash(...)` rules ARE matched, and are
  #    not this check's business. It does not consult the README, so a dead rule
  #    on a `yes` row, or on a path the table never mentions, is still only dead.
  grep -oE '"(Write|MultiEdit|NotebookEdit)\(\./\.claude/state/[^)]*\)"' "$settings" \
    | while IFS= read -r d; do
        printf '%s is dead: only Edit(path) rules are matched by file permission checks\n' "$d"
      done

  # 4. Backwards, and this is the one that catches a re-widened glob: an `Edit`
  #    rule naming `**`, or a path the README never mentions, is a rule whose
  #    reason has been lost. That is how the directory came to be denied
  #    wholesale. `Edit` only: any other file rule is dead, and said so above.
  denied="$(grep -oE '"Edit\(\./\.claude/state/[^)]*\)"' "$settings" \
    | sed -E 's/^"Edit\(\.\/\.claude\/state\///; s/\)"$//' | sort -u)"
  [ -n "$denied" ] || printf 'settings.json denies nothing under .claude/state/\n'
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    row="$(printf '%s\n' "$r" | awk -F'\t' -v p="$d" '$1 == p { print $2; exit }')"
    case "$row" in
      no) ;;
      yes) printf "denied path '%s' is listed as hand-editable\n" "$d" ;;
      *)   printf "denied path '%s' is not in the README table\n" "$d" ;;
    esac
  done <<< "$denied"
  return 0
}

# HARNESS-047. `git log` and `git diff` are allow-listed as read-only, and both
# take `--output=<file>`, which writes anywhere the user can. The user chose to
# keep the two allows and deny `--output` beside them (deny is evaluated before
# allow). The checker below pins that text, mechanically: which entries, in
# which array, spelled how. It is invisible to `problems` - neither direction
# there sees a `Bash(...)` rule - and `problems` is invisible to it.
#
# The `:*` spelling is wrong mid-pattern: the platform recognises `:*` only at
# the END of a rule, so `Bash(git log:*--output*)` is a rule that looks like a
# deny and matches nothing. That is why every match here is anchored and whole.
GIT_OUTPUT_DENY='Bash(git log *--output*)
Bash(git diff *--output*)'
GIT_OUTPUT_ALLOW='Bash(git diff:*)
Bash(git log:*)'

# array_lines <block> <settings>   Each element of the `"<block>": [` array, one
# per line, trimmed and with its trailing comma removed: the text between the
# line that opens the array and the next line that is only a `]`. No JSON
# parser (rules.md, "Portability"); the file is read as lines, as `problems`
# reads it.
array_lines() {
  awk -v k="\"$1\": [" '
    { sub(/\r$/, "") }
    f && /^[[:space:]]*\]/ { f = 0; next }
    f { s = $0; sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s)
        sub(/,$/, "", s); print s; next }
    index($0, k) { f = 1 }' "$2"
}

# git_output_rules <settings>   One line per disagreement with HARNESS-047's
# Contract C-1; silence means the deny array carries both `--output` rules and
# the allow array still carries both git prefixes.
git_output_rules() {
  local settings="$1" deny allow rule n
  deny="$(array_lines deny "$settings")"
  allow="$(array_lines allow "$settings")"
  while IFS= read -r rule; do
    n="$(grep -cxF -- "\"$rule\"" <<< "$deny" || true)"
    [ "${n:-0}" -gt 0 ] || printf 'deny has no "%s"\n' "$rule"
  done <<< "$GIT_OUTPUT_DENY"
  while IFS= read -r rule; do
    n="$(grep -cxF -- "\"$rule\"" <<< "$allow" || true)"
    [ "${n:-0}" -gt 0 ] || printf 'allow has no "%s"\n' "$rule"
  done <<< "$GIT_OUTPUT_ALLOW"
  return 0
}

# json_shape <file>   One line per structural defect; silence means the
# brackets balance, no string is left open, no element is followed by a comma
# and then a closing bracket, and no two values sit side by side without one.
# Not a JSON parser (rules.md, "Portability") - the defects it reads are the
# ones a hand edit to a deny array makes: a comma left on the new last element,
# or a comma not added to the old one.
json_shape() {
  tr -d '\r' < "$1" | awk '
    { n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (s) {
          if (esc) esc = 0
          else if (c == "\\") esc = 1
          else if (c == "\"") { s = 0; prev = "\"" }
          continue
        }
        if (c == " " || c == "\t") continue
        if (c == "\"" || c == "{" || c == "[")
          if (prev == "\"" || prev == "}" || prev == "]") print "missing comma before line " NR
        if (c == "\"") { s = 1; continue }
        if (c == "{" || c == "[") d++
        if (c == "}" || c == "]") {
          if (prev == ",") print "trailing comma before line " NR
          d--
          if (d < 0) print "unbalanced close on line " NR
        }
        prev = c
      }
    }
    END { if (s) print "unterminated string"; if (d != 0) print "unbalanced brackets: depth " d " at end" }'
}

SETTINGS="$REPO_ROOT/.claude/settings.json"
README="$REPO_ROOT/.claude/state/README.md"

FIX="$(make_fixture)"
trap 'rm -rf "$FIX"' EXIT

# ---------------------------------------------------------------------------
describe "the shipped pair agrees with itself"

assert_eq "no disagreements" "" "$(problems "$SETTINGS" "$README")"

# ---------------------------------------------------------------------------
describe "HARNESS-027 AC-7: the kept failing log has its own row"

# `gate-logs/*.log` already matches `*.failed.log` as a glob, so the check above
# is satisfied without a row. The row says what the file is and who writes it,
# so it is asserted by its own first two cells and its last, as a whole line.
# grep -E rather than downstream's awk reader: no gsub/field-splitting dialect
# to differ between gawk and mawk (HARNESS-025), and no interval expressions.
# failed_row <readme> <path cell>   How many table rows have that path, written
# by scripts/gates.sh, hand-editable yes.
failed_row() {
  local p; p="$(printf '%s' "$2" | sed 's/[.*]/\\&/g')"
  tr -d '\r' < "$1" | grep -cE -- "^\\| \`$p\` +\\| \`scripts/gates\\.sh\` +\\|.*\\| yes +\\|\$"
}
assert_eq "AC-7: README has one gate-logs/*.failed.log row, written by scripts/gates.sh, hand-editable yes" \
  1 "$(failed_row "$README" 'gate-logs/*.failed.log')"
# Control: the same reader finds the row it knows is there, so a miss above is
# the README's and not the reader's.
assert_eq "AC-7 control: the same reader finds the existing gate-logs/*.log row" \
  1 "$(failed_row "$README" 'gate-logs/*.log')"

# ---------------------------------------------------------------------------
describe "HARNESS-069 AC-11: the logs kept for a signature have their own row"

# `gate-logs/*.log` does not reach into a subdirectory, so kept/ needs a row of
# its own, read by the same whole-row reader as HARNESS-027's line above (whose
# control shows the reader finds a row that is there). Ported from
# manga-translator MT-053.
assert_eq "AC-11: README has one gate-logs/kept/*.log row, written by scripts/gates.sh, hand-editable yes" \
  1 "$(failed_row "$README" 'gate-logs/kept/*.log')"

# ---------------------------------------------------------------------------
describe "the two files that carry evidence stay denied"

# Stated independently of the README, so that widening the column and the rules
# together still fails. current-story.env is written by phase.sh alongside the
# story frontmatter, and the guarantee that those cannot drift holds only while
# nothing else writes it. last-gate-run is what the Stop hook reads to decide
# whether a phase's gate obligation was met, so hand-writing RESULT=pass into it
# forges exactly what law 3 exists to prevent.
#
# HARNESS-050 AC-1. Every match is against the deny array's elements, trimmed
# (`array_lines`), as whole lines.
DENY="$(array_lines deny "$SETTINGS")"
for f in current-story.env last-gate-run; do
  n="$(grep -cxF -- "\"Edit(./.claude/state/$f)\"" <<< "$DENY" || true)"
  if [ "${n:-0}" -eq 1 ]; then
    _ok "Edit(./.claude/state/$f) is denied"
  else
    _bad "Edit(./.claude/state/$f) is denied" "deny holds it $n time(s); settings.json must hold it once"
  fi
  n="$(grep -cF -- "(./.claude/state/$f)" <<< "$DENY" || true)"
  assert_eq "AC-1: exactly one deny rule names ./.claude/state/$f" 1 "${n:-0}"
done
for tool in Write MultiEdit NotebookEdit; do
  n="$(grep -cE -- "^\"$tool\\(\\./\\.claude/state/" <<< "$DENY" || true)"
  assert_eq "AC-1: no $tool(...) deny rule names a path under ./.claude/state/" 0 "${n:-0}"
done
assert_eq "AC-1: the first three deny elements are the three Read denies, unchanged" \
  '"Read(./.env)"
"Read(./.env.*)"
"Read(./**/secrets/**)"' "$(head -n 3 <<< "$DENY")"
assert_eq "AC-1: HARNESS-047's two Bash denies are still the last two deny elements" \
  '"Bash(git log *--output*)"
"Bash(git diff *--output*)"' "$(tail -n 2 <<< "$DENY")"
# Contract C-1, read out: the whole array, in order.
assert_eq "AC-1/C-1: the deny array is exactly the eight C-1 rules (HARNESS-084 AC-6 adds attest.log), in order" \
  '"Read(./.env)"
"Read(./.env.*)"
"Read(./**/secrets/**)"
"Edit(./.claude/state/current-story.env)"
"Edit(./.claude/state/last-gate-run)"
"Edit(./.claude/state/attest.log)"
"Bash(git log *--output*)"
"Bash(git diff *--output*)"' "$DENY"
assert_eq "AC-1: settings.json is well-formed JSON by bracket and comma shape" "" "$(json_shape "$SETTINGS")"
# Controls: the shape reader fires on the two defects a hand edit to the deny
# array makes, on copies of the live file - so silence above is the file's.
tr -d '\r' < "$SETTINGS" | sed 's/^\([[:space:]]*"Bash(git diff \*--output\*)"\)$/\1,/' > "$FIX/trailing.json"
assert_contains "AC-1 control: a comma left on the last deny element is reported" \
  "trailing comma before line" "$(json_shape "$FIX/trailing.json")"
tr -d '\r' < "$SETTINGS" | sed 's/^\([[:space:]]*"Read(\.\/\.env)"\),$/\1/' > "$FIX/nocomma.json"
assert_contains "AC-1 control: a comma missing after the first deny element is reported" \
  "missing comma before line" "$(json_shape "$FIX/nocomma.json")"

# ---------------------------------------------------------------------------
describe "each way of getting it wrong produces its own complaint"

# The baseline pair: small, correct, and the thing each case below breaks by one
# edit.
#
# good_settings   A deny block protecting both files with exactly their two
# `Edit` rules, and nothing else.
good_settings() {
  printf '{ "permissions": { "deny": [\n  "Edit(./.claude/state/current-story.env)",\n  "Edit(./.claude/state/last-gate-run)"\n] } }\n' \
    > "$FIX/settings.json"
}

# deny_also <rule>   One more deny entry on top of whatever is there, so a case
# says "the baseline, plus this one wrong thing".
deny_also() {
  awk -v r="$1" '
    /^\] \} \}$/ { print ",\n  \"" r "\""; print; next }
    { print }' "$FIX/settings.json" > "$FIX/s.tmp" && mv "$FIX/s.tmp" "$FIX/settings.json"
}
good_readme() {
  cat > "$FIX/README.md" <<'EOF'
| File | Written by | Read by | Hand-editable |
|---|---|---|---|
| `current-story.env` | `scripts/phase.sh` | the phase guard | no |
| `last-gate-run` | `scripts/gates.sh` | the stop hook | no |
| `gate-logs/*.log` | `scripts/gates.sh` | you, when a gate fails | yes |
EOF
}
p() { problems "$FIX/settings.json" "$FIX/README.md"; }

DEAD=' is dead: only Edit(path) rules are matched by file permission checks'

good_settings; good_readme
assert_eq "AC-2: the baseline pair - both Edit rules and no other state rule - agrees" "" "$(p)"

# A state file added, with nobody deciding what it is.
good_settings; good_readme
printf -- '| `new-thing` | `scripts/x.sh` | somebody | |\n' >> "$FIX/README.md"
assert_contains "an unanswered column" "new-thing: hand-editable says ''" "$(p)"

# A file declared protected, with no rule behind the declaration. This is the
# drift the per-file rules invite, and the reason this suite exists.
good_settings; good_readme
printf -- '| `secrets.env` | `scripts/x.sh` | the hooks | no |\n' >> "$FIX/README.md"
assert_eq "a no row with no rule demands its Edit rule, and only that" \
  'secrets.env: not hand-editable, but settings.json has no "Edit(./.claude/state/secrets.env)"' "$(p)"

# AC-2: a rule dropped from under a file that still says it is protected.
good_readme
good_settings
awk '!/Edit\(\.\/\.claude\/state\/last-gate-run\)/' "$FIX/settings.json" > "$FIX/s.tmp" && mv "$FIX/s.tmp" "$FIX/settings.json"
assert_eq "AC-2: a dropped Edit rule is named exactly, and nothing else" \
  'last-gate-run: not hand-editable, but settings.json has no "Edit(./.claude/state/last-gate-run)"' "$(p)"

# AC-4: a rule nobody can explain, on a file the README says is fine to touch.
# Both directions see it: the forwards line, then the backwards one.
good_settings; good_readme
deny_also 'Edit(./.claude/state/gate-logs/*.log)'
assert_eq "AC-4: a yes row denied by an Edit rule is named from both directions" \
  'gate-logs/*.log: hand-editable, but settings.json denies it with "Edit(./.claude/state/gate-logs/*.log)"
denied path '\''gate-logs/*.log'\'' is listed as hand-editable' "$(p)"

# AC-4: the glob, back. This is what the narrowing undid, and nothing else in
# the suite would notice it returning: `**` satisfies no row, so it is caught by
# the backwards check rather than the forwards one.
good_settings; good_readme
deny_also 'Edit(./.claude/state/**)'
assert_eq "AC-4: a re-widened Edit glob" "denied path '**' is not in the README table" "$(p)"

# AC-4: an Edit rule for a path the README never mentions.
good_settings; good_readme
deny_also 'Edit(./.claude/state/mystery)'
assert_eq "AC-4: an Edit rule for an undocumented path" "denied path 'mystery' is not in the README table" "$(p)"

# AC-4: nothing protected at all - one line per `no` row, then the summary.
good_readme
printf '{ "permissions": { "deny": [ "Read(./.env)" ] } }\n' > "$FIX/settings.json"
assert_eq "AC-4: no Edit rule at all names every no row and says nothing is denied" \
  'current-story.env: not hand-editable, but settings.json has no "Edit(./.claude/state/current-story.env)"
last-gate-run: not hand-editable, but settings.json has no "Edit(./.claude/state/last-gate-run)"
settings.json denies nothing under .claude/state/' "$(p)"

# A table that is not a table.
good_settings
printf 'There used to be a table here.\n' > "$FIX/README.md"
assert_contains "an unparseable README" "no parseable table" "$(p)"

# AC-3: a dead rule is a complaint, one per rule, with its own text in the
# line. Each case has a control: the same fixture with the rule spelled
# `Edit(...)`. On a `no` row that is the rule already there, so the control
# prints nothing; on the `yes` row it is AC-4's row complaint and NOT a dead
# line - so a checker that flagged every tool, Edit included, fails a control.
good_settings; good_readme
deny_also 'Write(./.claude/state/last-gate-run)'
assert_eq "AC-3: a Write rule on a no row is dead, and that is all" \
  "\"Write(./.claude/state/last-gate-run)\"$DEAD" "$(p)"
good_settings; good_readme
deny_also 'Edit(./.claude/state/last-gate-run)'
assert_eq "AC-3 control: the same rule spelled Edit prints nothing" "" "$(p)"

good_settings; good_readme
deny_also 'MultiEdit(./.claude/state/current-story.env)'
assert_eq "AC-3: a MultiEdit rule on a no row is dead, and that is all" \
  "\"MultiEdit(./.claude/state/current-story.env)\"$DEAD" "$(p)"
good_settings; good_readme
deny_also 'Edit(./.claude/state/current-story.env)'
assert_eq "AC-3 control: the MultiEdit fixture spelled Edit prints nothing" "" "$(p)"

good_settings; good_readme
deny_also 'NotebookEdit(./.claude/state/current-story.env)'
assert_eq "AC-3: a NotebookEdit rule on a no row is dead, and that is all" \
  "\"NotebookEdit(./.claude/state/current-story.env)\"$DEAD" "$(p)"
# (The control for this fixture is the MultiEdit one's, verbatim: the same
# baseline plus Edit(./.claude/state/current-story.env). Repeated so each dead
# case has its control beside it.)
good_settings; good_readme
deny_also 'Edit(./.claude/state/current-story.env)'
assert_eq "AC-3 control: the NotebookEdit fixture spelled Edit prints nothing" "" "$(p)"

# A dead rule on a `yes` row is dead and nothing else: removing it must never
# read as dropping protection, and the row is not consulted.
good_settings; good_readme
deny_also 'Write(./.claude/state/gate-logs/*.log)'
assert_eq "AC-3: a Write rule on a yes row is dead, and says nothing about the row" \
  "\"Write(./.claude/state/gate-logs/*.log)\"$DEAD" "$(p)"
good_settings; good_readme
deny_also 'Edit(./.claude/state/gate-logs/*.log)'
assert_not_contains "AC-3 control: the yes-row fixture spelled Edit is a row complaint, not a dead rule" \
  "is dead" "$(p)"

# Nor on a path the README never lists, a glob included.
good_settings; good_readme
deny_also 'Write(./.claude/state/**)'
assert_eq "AC-3: a dead Write glob is dead, and not an undocumented path" \
  "\"Write(./.claude/state/**)\"$DEAD" "$(p)"

# Exactly three tool names: a Read rule under the state directory is matched by
# the runtime, so it is not dead - and it is not an Edit rule, so the backwards
# check does not see it either.
good_settings; good_readme
deny_also 'Read(./.claude/state/last-gate-run)'
assert_eq "AC-3: a Read rule under the state directory is not dead" "" "$(p)"

# Many: the shape the live file had before HARNESS-050 - Write, Edit and
# MultiEdit per file - is four dead lines, in file order, and nothing else.
printf '{ "permissions": { "deny": [\n  "Write(./.claude/state/current-story.env)",\n  "Edit(./.claude/state/current-story.env)",\n  "MultiEdit(./.claude/state/current-story.env)",\n  "Write(./.claude/state/last-gate-run)",\n  "Edit(./.claude/state/last-gate-run)",\n  "MultiEdit(./.claude/state/last-gate-run)"\n] } }\n' \
  > "$FIX/settings.json"
good_readme
assert_eq "AC-3: the old three-tools-per-file shape is four dead rules, in order" \
  "\"Write(./.claude/state/current-story.env)\"$DEAD
\"MultiEdit(./.claude/state/current-story.env)\"$DEAD
\"Write(./.claude/state/last-gate-run)\"$DEAD
\"MultiEdit(./.claude/state/last-gate-run)\"$DEAD" "$(p)"

# ---------------------------------------------------------------------------
describe "HARNESS-050 AC-5: the documents say Edit, and name no tool list"

# readme_section <readme>   The section headed "## The `Hand-editable` column
# is enforced", up to the next `## ` heading, one line per line.
readme_section() {
  awk '{ sub(/\r$/, "") }
       f && /^## / { f = 0 }
       $0 == "## The `Hand-editable` column is enforced" { f = 1 }
       f { print }' "$1"
}
# state_bullet <rules.md>   The Non-negotiables bullet beginning "- Do not
# commit `.claude/state/**`", joined onto one line with runs of white space
# collapsed, so a phrase the text wraps is still one string.
state_bullet() {
  awk '{ sub(/\r$/, "") }
       f && (/^- / || /^#/ || /^$/) { f = 0 }
       index($0, "- Do not commit `.claude/state/**`") == 1 { f = 1 }
       f { printf "%s ", $0 }' "$1" | tr -s ' \t' '  '
}
SECTION="$(readme_section "$README")"
BULLET="$(state_bullet "$REPO_ROOT/.claude/harness/rules.md")"

# Controls: each reader found its text, so an absence below is the document's
# and not an empty extraction. The probe paragraph stands (C-3), and the
# bullet's list of state files is unchanged.
assert_contains "AC-5 control: the README section is found, probe paragraph and all" \
  "Verified by probe" "$SECTION"
assert_contains "AC-5 control: the rules.md state bullet is found, and runs past its first line" \
  "phase-guard-declined.log" "$BULLET"

n="$(grep -cF -- 'An `Edit(path)` rule is the only file deny rule the runtime matches, and it covers every file-editing tool.' <<< "$SECTION" || true)"
if [ "${n:-0}" -ge 1 ]; then
  _ok "AC-5: the README section says, on one line, that Edit(path) is the only file deny rule matched"
else
  _bad "AC-5: the README section says, on one line, that Edit(path) is the only file deny rule matched" \
    "no line of the section holds the sentence"
fi
# excerpt <needle> <text>   Each line of <text> holding <needle>, cut to the
# needle and 40 characters either side, so a failure names the offending
# phrase rather than printing a whole section.
excerpt() {
  awk -v n="$1" '{ i = index($0, n); if (i) { s = i > 40 ? i - 40 : 1
                   print "..." substr($0, s, length(n) + 80) "..." } }' <<< "$2"
}
# no_needle <what> <needle> <text>
no_needle() {
  local hits; hits="$(excerpt "$2" "$3")"
  if [ -z "$hits" ]; then _ok "$1"; else _bad "$1" "holds \"$2\" at: $hits"; fi
}
# The first four needles are AC-5's, verbatim. The fifth is the backticked
# spelling the two documents actually use today ("`Write`, `Edit` and
# `MultiEdit`"): AC-5's own `Write, Edit` cannot match that text, so without it
# nothing here would see the rules.md bullet's wrong claim.
for needle in 'TOOLS' 'Write(' 'MultiEdit(' 'Write, Edit' '`Write`, `Edit`'; do
  no_needle "AC-5: the README section does not say $needle" "$needle" "$SECTION"
  no_needle "AC-5: the rules.md state bullet does not say $needle" "$needle" "$BULLET"
done
# Contract C-3's replacement wording for the bullet, read out.
C3='denied to `Edit` in `settings.json` - the one file deny rule the runtime matches, and it covers `Write` and `MultiEdit` too'
case "$BULLET" in
  *"$C3"*) _ok "AC-5/C-3: the rules.md state bullet says the two are denied to Edit, which covers Write and MultiEdit" ;;
  *) _bad "AC-5/C-3: the rules.md state bullet says the two are denied to Edit, which covers Write and MultiEdit" \
       "expected: $C3
actual:   $(excerpt 'denied to' "$BULLET")" ;;
esac

# ---------------------------------------------------------------------------
describe "HARNESS-050 AC-6: the suite has no tool list"

# The needle is built from two halves so that this file's own text never holds
# it - a literal here would be the one definition the check always finds.
v='TOOL'; v="${v}S"
SELF="${BASH_SOURCE[0]}"
n="$(grep -cE -- "(^|[^A-Za-z0-9_])${v}=" "$SELF" || true)"
assert_eq "AC-6: settings.test.sh defines no variable named the tool list" 0 "${n:-0}"
n="$(grep -cE -- "\\\$\\{?${v}([^A-Za-z0-9_]|\$)" "$SELF" || true)"
assert_eq "AC-6: settings.test.sh reads no variable named the tool list" 0 "${n:-0}"
# Control: the same two readers find the definition and the read in the shape
# the suite used to have.
printf '%s="Write Edit MultiEdit"\nfor tool in $%s; do :; done\n' "$v" "$v" > "$FIX/old-suite.sh"
d1="$(grep -cE -- "(^|[^A-Za-z0-9_])${v}=" "$FIX/old-suite.sh" || true)"
d2="$(grep -cE -- "\\\$\\{?${v}([^A-Za-z0-9_]|\$)" "$FIX/old-suite.sh" || true)"
assert_eq "AC-6 control: both readers find the old suite's definition and read" "1 1" "${d1:-0} ${d2:-0}"

# ---------------------------------------------------------------------------
describe "HARNESS-029 AC-6: a surviving mutations/*.new has a row, and the paragraph says what it means"

# mutate.sh builds the mutated text in a `.new` beside the backup. After
# HARNESS-029 it removes it on every path it can run code on, so one that
# survives means the run was killed outright - and it arrives with its `.bak`.
# The row is matched whole, like AC-7's above: path, writer, a read-by cell
# that says nothing reads it, hand-editable yes. grep -E, no interval
# expressions (HARNESS-025: CI's awk and grep dialects differ from this host's).
# new_row <readme>   How many table rows say that.
new_row() {
  tr -d '\r' < "$1" | grep -cE -- '^\| `mutations/\*\.new` +\| `scripts/mutate\.sh` +\| nothing[^|]*\| yes +\|$'
}
assert_eq "AC-6: README has one mutations/*.new row, written by scripts/mutate.sh, read by nothing, hand-editable yes" \
  1 "$(new_row "$README")"
# Control: the reader finds the row it is looking for in a table that has it,
# so a miss above is the README's and not a mis-escaped pattern.
printf -- '| File | Written by | Read by | Hand-editable |\n|---|---|---|---|\n| `mutations/*.new` | `scripts/mutate.sh` | nothing | yes |\n' > "$FIX/new-row.md"
assert_eq "AC-6 control: the same reader finds a row written to the AC" 1 "$(new_row "$FIX/new-row.md")"

# mutations_para <readme>   The paragraph that opens "`mutations/` is", joined
# onto one line. No `exit` in the awk: it reads to the end rather than leave a
# writer behind it.
mutations_para() {
  awk '{ sub(/\r$/, "") }
       f == 1 && /^$/ { f = 2 }
       f == 0 && /^`mutations\/` is/ { f = 1 }
       f == 1 { printf "%s ", $0 }' "$1"
}
para="$(mutations_para "$README")"
assert_contains "AC-6: the mutations/ paragraph is found" '`mutations/` is' "$para"
assert_contains "AC-6: the mutations/ paragraph names a surviving .new" ".new" "$para"
assert_contains "AC-6: and says it means the run was killed outright" "killed outright" "$para"

# ---------------------------------------------------------------------------
describe "HARNESS-047: git log and git diff stay allowed, and their --output is denied"

# AC-1 and AC-2 on the live file. Red until GREEN appends the two C-1 lines to
# the deny array: today it prints the two `deny has no` lines.
assert_eq "AC-1/AC-2: the live settings.json denies git log/diff --output and still allows git log/diff" \
  "" "$(git_output_rules "$SETTINGS")"

# AC-3: fixture copies OF THE LIVE FILE, never hand-written, so that every
# other line in them is the shipped one. Before GREEN the live file lacks the
# C-1 lines, so a compliant copy is built by inserting them; after GREEN it
# already has them. `edit_array` therefore first DROPS both and then ADDS what
# a case wants, which yields the same text either side of GREEN.
#
# edit_array <file> <block> add|drop <rule>   In place. `add` appends "<rule>"
# as the last element of that array, giving the element before it a comma;
# `drop` removes the element that is exactly "<rule>", and the element left
# last loses its comma. Indented six spaces, as the live file's elements are.
edit_array() {
  awk -v k="\"$2\": [" -v op="$3" -v r="\"$4\"" '
    { sub(/\r$/, "") }
    f && /^[[:space:]]*\]/ {
      if (op == "add") {
        if (last != "") { if (last !~ /,$/) last = last ","; print last }
        print "      " r
      } else if (last != "") { sub(/,$/, "", last); print last }
      last = ""; f = 0; print; next
    }
    f {
      t = $0; sub(/^[[:space:]]+/, "", t); sub(/[[:space:]]+$/, "", t); sub(/,$/, "", t)
      if (op == "drop" && t == r) next
      if (last != "") { if (last !~ /,$/) last = last ","; print last }
      last = $0; next
    }
    index($0, k) { f = 1 }
    { print }' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}
# without_c1   $FIX/live.json: the live file with neither C-1 line.
without_c1() {
  tr -d '\r' < "$SETTINGS" > "$FIX/live.json"
  edit_array "$FIX/live.json" deny drop 'Bash(git log *--output*)'
  edit_array "$FIX/live.json" deny drop 'Bash(git diff *--output*)'
}
# compliant   $FIX/live.json: the live file as C-1 says it must end up.
compliant() {
  without_c1
  edit_array "$FIX/live.json" deny add 'Bash(git log *--output*)'
  edit_array "$FIX/live.json" deny add 'Bash(git diff *--output*)'
}
g() { git_output_rules "$FIX/live.json"; }

# Controls first: the checker is silent on the copy C-1 describes, and so on
# the shape GREEN must produce. Passes today, as a fixture.
compliant
assert_eq "AC-3 control: a copy with both C-1 lines appended to deny produces nothing" "" "$(g)"
# The same copy with CRLF line endings: a checkout that converts them must not
# turn every anchored match into a miss.
sed 's/$/\r/' "$FIX/live.json" > "$FIX/crlf.json"
assert_eq "AC-3 control: the same copy with CRLF endings produces nothing" \
  "" "$(git_output_rules "$FIX/crlf.json")"
# The copy with neither line is what the live file is today: both complaints,
# deny log first, and nothing about allow.
without_c1
assert_eq "AC-1 control: a copy with neither C-1 line names both, and nothing else" \
  'deny has no "Bash(git log *--output*)"
deny has no "Bash(git diff *--output*)"' "$(g)"

# (a) one deny line removed, each way round.
compliant
edit_array "$FIX/live.json" deny drop 'Bash(git diff *--output*)'
assert_eq "AC-3a: a copy missing the git diff deny names exactly that rule" \
  'deny has no "Bash(git diff *--output*)"' "$(g)"
compliant
edit_array "$FIX/live.json" deny drop 'Bash(git log *--output*)'
assert_eq "AC-3a: a copy missing the git log deny names exactly that rule" \
  'deny has no "Bash(git log *--output*)"' "$(g)"

# (b) the `:*` spelling, which the docs recognise only at the end of a rule.
without_c1
edit_array "$FIX/live.json" deny add 'Bash(git log:*--output*)'
edit_array "$FIX/live.json" deny add 'Bash(git diff *--output*)'
assert_eq "AC-3b: a deny spelled Bash(git log:*--output*) is a miss, named once" \
  'deny has no "Bash(git log *--output*)"' "$(g)"

# (c) the right strings in the wrong array: an allow is not a deny.
without_c1
edit_array "$FIX/live.json" allow add 'Bash(git log *--output*)'
edit_array "$FIX/live.json" allow add 'Bash(git diff *--output*)'
assert_eq "AC-3c: both deny strings moved into allow name both, and nothing else" \
  'deny has no "Bash(git log *--output*)"
deny has no "Bash(git diff *--output*)"' "$(g)"

# AC-2's half: option B keeps the allows. Removing either is option A, and the
# checker names it - so a checker that never read the allow array fails here.
compliant
edit_array "$FIX/live.json" allow drop 'Bash(git diff:*)'
assert_eq "AC-2: a copy without the git diff allow names exactly that rule" \
  'allow has no "Bash(git diff:*)"' "$(g)"
compliant
edit_array "$FIX/live.json" allow drop 'Bash(git log:*)'
assert_eq "AC-2: a copy without the git log allow names exactly that rule" \
  'allow has no "Bash(git log:*)"' "$(g)"
# ...and an allow moved into deny is still missing from allow.
compliant
edit_array "$FIX/live.json" allow drop 'Bash(git log:*)'
edit_array "$FIX/live.json" deny add 'Bash(git log:*)'
assert_eq "AC-2: the git log allow moved into deny is still named as missing from allow" \
  'allow has no "Bash(git log:*)"' "$(g)"

# C-1's placement, byte for byte: the two lines are the LAST two elements of
# deny, after the state-file Edit entries, six-space indent, comma on the line before
# and none after - which is also what keeps the JSON valid, and nothing else
# here could tell. Red until GREEN.
compliant
if tr -d '\r' < "$SETTINGS" | cmp -s - "$FIX/live.json"; then
  _ok "C-1: settings.json is the live file with exactly the two lines appended to deny"
else
  _bad "C-1: settings.json is the live file with exactly the two lines appended to deny" \
    "$(tr -d '\r' < "$SETTINGS" | diff - "$FIX/live.json")"
fi

# ---------------------------------------------------------------------------
describe "HARNESS-162 AC-1: a phase guard that cannot run blocks the call"

# The client runs a tool call whose PreToolUse hook could not start, timed out
# or crashed, unless the hook object says `"onFailure": "block"` (Contract
# C-1). Nothing in this repository parses JSON or honours that key, so what is
# pinned is the text, inside "that one object": the lines strictly between the
# nearest line above the phase-guard.sh command whose trimmed text is `{` and
# the first line below it whose trimmed text is `}` or `},`.

# guard_object <settings>   The lines of each such object, trimmed, in order.
guard_object() {
  awk '
    { sub(/\r$/, ""); s = $0; sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s) }
    s == "{" { n = 0; hit = 0; on = 1; next }
    on && (s == "}" || s == "},") { if (hit) for (i = 1; i <= n; i++) print l[i]; on = 0; next }
    on { l[++n] = s; if (index(s, "\"command\":") == 1 && index(s, "phase-guard.sh")) hit = 1 }' "$1"
}

# on_failure_problems <settings>   One line per disagreement with C-1; silence
# means the guard's object holds both lines, once each, and no other line of
# the file mentions the key. `"timeout": 15,` is matched with its comma: a
# missing one makes the file something the client cannot read, and json_shape
# above cannot see it, because it follows a number and not a string.
on_failure_problems() {
  awk '
    { sub(/\r$/, ""); s = $0; sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s) }
    # Which block a line is in, for the message: the last key that opened one.
    s ~ /^"[A-Za-z]+": [[{]$/ && s !~ /^"hooks": / { where = s; sub(/^"/, "", where); sub(/".*$/, "", where) }
    s == "{" { flush(); n = 0; hit = 0; on = 1; next }
    on && (s == "}" || s == "},") { flush(); next }
    on { l[++n] = s; at[n] = NR; if (index(s, "\"command\":") == 1 && index(s, "phase-guard.sh")) hit = 1; next }
    index(s, "\"onFailure\"") { other[++o] = where " holds an onFailure key" }
    function flush(   i, f, t) {
      if (on && hit) {
        guards++
        for (i = 1; i <= n; i++) {
          if (l[i] == "\"onFailure\": \"block\"") f++
          if (l[i] == "\"timeout\": 15,") t++
        }
        if (f + 0 != 1) print "the phase-guard.sh hook object holds the line \"onFailure\": \"block\" " f + 0 " time(s), not once"
        if (t + 0 != 1) print "the phase-guard.sh hook object holds the line \"timeout\": 15, " t + 0 " time(s), not once"
      } else if (on) {
        for (i = 1; i <= n; i++) if (index(l[i], "\"onFailure\"")) other[++o] = where " holds an onFailure key"
      }
      on = 0
    }
    END {
      flush()
      if (guards + 0 != 1) print guards + 0 " hook object(s) run phase-guard.sh, not one"
      for (i = 1; i <= o; i++) print other[i]
    }' "$1"
}

# THE LIVE FILE. Exactly these two assertions fail when C-1 is taken out of
# .claude/settings.json (the story's DV-1).
assert_eq "HARNESS-162 AC-1: the live settings.json says onFailure block, once, on the phase guard's hook and on no other" \
  "" "$(on_failure_problems "$SETTINGS")"
assert_eq "HARNESS-162 AC-1/C-1: the live phase guard's hook object is exactly C-1's four lines, comma and all" \
  '"type": "command",
"command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/phase-guard.sh\"",
"timeout": 15,
"onFailure": "block"' "$(guard_object "$SETTINGS")"

# The controls: copies OF THE LIVE FILE. h162_bare first takes C-1 out, with
# DV-1's own expression, so each copy is the same text whether the live file
# has the setting yet or not.
h162_bare() {
  tr -d '\r' < "$SETTINGS" | sed '/^ *"onFailure": "block"$/d;s/^\( *"timeout": 15\),$/\1/' > "$FIX/h162.json"
}
# h162_swap <trimmed line> <replacement line>...   In $FIX/h162.json, every
# line whose trimmed text is the first argument becomes the others.
h162_swap() {
  local from="$1"; shift
  H162_FROM="$from" H162_TO="$(printf '            %s\n' "$@")" awk '
    { s = $0; sub(/^[ \t]+/, "", s) }
    s == ENVIRON["H162_FROM"] { print ENVIRON["H162_TO"]; next }
    { print }' "$FIX/h162.json" > "$FIX/h162.tmp" && mv "$FIX/h162.tmp" "$FIX/h162.json"
}
h162_set() { h162_bare; h162_swap '"timeout": 15' '"timeout": 15,' '"onFailure": "block"'; }
h162_p() { on_failure_problems "$FIX/h162.json"; }
H162_NO_KEY='the phase-guard.sh hook object holds the line "onFailure": "block" 0 time(s), not once'
H162_NO_15='the phase-guard.sh hook object holds the line "timeout": 15, 0 time(s), not once'

h162_set
assert_eq "HARNESS-162 AC-1 control: a copy with C-1's two lines produces nothing" "" "$(h162_p)"
sed 's/$/\r/' "$FIX/h162.json" > "$FIX/h162-crlf.json"
assert_eq "HARNESS-162 AC-1 control: the same copy with CRLF endings produces nothing" \
  "" "$(on_failure_problems "$FIX/h162-crlf.json")"

h162_bare
assert_eq "HARNESS-162 AC-1 control: a copy without C-1 names the missing setting and the comma that goes with it" \
  "$H162_NO_KEY
$H162_NO_15" "$(h162_p)"
h162_set; awk '!/"onFailure": "block"/' "$FIX/h162.json" > "$FIX/h162.tmp" && mv "$FIX/h162.tmp" "$FIX/h162.json"
assert_eq "HARNESS-162 AC-1 control: a copy with only the onFailure line removed names that line, and nothing else" \
  "$H162_NO_KEY" "$(h162_p)"

h162_bare; h162_swap '"timeout": 15' '"timeout": 15,'; h162_swap '"timeout": 20' '"timeout": 20,' '"onFailure": "block"'
assert_eq "HARNESS-162 AC-1 control: a copy with the line moved into the Stop hook fails for the guard and names Stop" \
  "$H162_NO_KEY
Stop holds an onFailure key" "$(h162_p)"
h162_set; h162_swap '"timeout": 10' '"timeout": 10,' '"onFailure": "block"'
assert_eq "HARNESS-162 AC-1 control: a copy with the line on the prompt hook as well names UserPromptSubmit" \
  "UserPromptSubmit holds an onFailure key" "$(h162_p)"
h162_set; h162_swap '"statusLine": {' '"statusLine": {' '"onFailure": "block",'
assert_eq "HARNESS-162 AC-1 control: a copy with the key in statusLine names statusLine" \
  "statusLine holds an onFailure key" "$(h162_p)"

h162_bare; h162_swap '"timeout": 15' '"timeout": 15' '"onFailure": "block"'
assert_eq "HARNESS-162 AC-1 control: a copy with no comma after 15, which is not JSON, names the timeout line" \
  "$H162_NO_15" "$(h162_p)"
h162_set; h162_swap '"timeout": 15,' '"timeout": 30,'
assert_eq "HARNESS-162 AC-1 control: a copy with another timeout names the timeout line" "$H162_NO_15" "$(h162_p)"
h162_set; h162_swap '"onFailure": "block"' '"onFailure": "allow"'
assert_eq "HARNESS-162 AC-1 control: a copy whose onFailure is not block names the setting" "$H162_NO_KEY" "$(h162_p)"
h162_set; awk '{ gsub(/phase-guard/, "other-hook"); print }' "$FIX/h162.json" > "$FIX/h162.tmp" && mv "$FIX/h162.tmp" "$FIX/h162.json"
assert_eq "HARNESS-162 AC-1 control: a copy where no hook runs phase-guard.sh says so, and the key is then on another hook" \
  "0 hook object(s) run phase-guard.sh, not one
PreToolUse holds an onFailure key" "$(h162_p)"

# ---------------------------------------------------------------------------
describe "HARNESS-162 AC-6: the way out is written where the guard cannot print it"

# When the guard cannot start, the client's words reach the model and the
# guard's never do, so the repair steps are in README.md, with a pointer in
# CLAUDE.md, the file that is in context on every turn (Contract C-8).
#
# Both files are LEFT by refresh-harness.sh, so the live pins go through
# left_pin (_lib.sh) and stand down in a project whose files are its own. They
# read against this story's id and not LEFT_SINCE_CLAUDE_MD, which a story
# adding a pin would move: a copy taken before this story has neither text.
H162_SINCE="HARNESS-162"
H162_OPENER='**When the guard cannot run.**'
H162_README_NEEDS='blocking because onFailure is "block"
phase-guard: could not load
bash scripts/doctor.sh
restart Claude Code'
H162_CLAUDE_NEEDS='blocking because onFailure is "block"
phase-guard: could not load
`README.md`, "When the guard cannot run"'
H162_OFF='"disableAllHooks": true'
H162_OFF_FILE='.claude/settings.local.json'
H162_CM_CEIL=11300

# part_of <file> para|section <opening>   From the line that opens the part to
# the next `## ` heading, joined onto one line with white space collapsed.
# `para`: a line that begins with <opening> after a blank line. `section`: a
# line that is <opening>, which is not itself part of the answer.
part_of() {
  H162_O="$3" awk -v how="$2" '
    BEGIN { o = ENVIRON["H162_O"] }
    { sub(/\r$/, "") }
    on && /^## / { on = 0 }
    !seen && how == "section" && $0 == o { on = seen = 1; next }
    !seen && how == "para" && prev == "" && index($0, o) == 1 { on = seen = 1 }
    on { t = t " " $0 }
    { prev = $0 }
    END { gsub(/[ \t]+/, " ", t); print t }' "$1"
}
# lacks <document> <text> <phrases>   One line per phrase the text lacks.
lacks() {
  local phrase
  while IFS= read -r phrase; do
    case "$2" in *"$phrase"*) ;; *) printf '%s does not hold: %s\n' "$1" "$phrase" ;; esac
  done <<< "$3"
}
# readme_way_out <file>, claude_way_out <file>   One line per disagreement
# with C-8, each beginning with the document's name.
readme_way_out() {
  local t s; t="$(part_of "$1" para "$H162_OPENER")"
  case "$t" in *[!\ ]*) ;; *) printf 'README.md has no paragraph opened by %s\n' "$H162_OPENER"; return 0 ;; esac
  lacks README.md "$t" "$H162_README_NEEDS"
  # The key and its file in the same sentence: what is left of the text is cut
  # at each full stop followed by a space, so `settings.local.json` is whole.
  while [ -n "$t" ]; do
    s="${t%%. *}"
    case "$s" in *"$H162_OFF"*) case "$s" in *"$H162_OFF_FILE"*) return 0 ;; esac ;; esac
    [ "$s" = "$t" ] && break
    t="${t#*. }"
  done
  printf 'README.md does not hold, in one sentence: %s and %s\n' "$H162_OFF" "$H162_OFF_FILE"
}
claude_way_out() {
  local t; t="$(part_of "$1" section '## Phase lock')"
  case "$t" in *[!\ ]*) ;; *) printf 'CLAUDE.md has no ## Phase lock section\n'; return 0 ;; esac
  lacks CLAUDE.md "$t" "$H162_CLAUDE_NEEDS"
}
# claude_size <file>   Silence, or its size when it is over the ceiling.
claude_size() {
  local n; n="$(tr -d '\r' < "$1" | wc -c)"; n="${n//[!0-9]/}"
  if [ -z "$n" ] || [ "$n" -gt "$H162_CM_CEIL" ]; then printf 'CLAUDE.md is %s bytes, over %s\n' "${n:-unread}" "$H162_CM_CEIL"; fi
}

H162_READING="$(left_reading "$REPO_ROOT" "$H162_SINCE")"
left_pin "$H162_READING" "HARNESS-162 AC-6: README.md has the paragraph on a guard that cannot run, with the way out" \
  "" "$(readme_way_out "$REPO_ROOT/README.md" 2>/dev/null)"
left_pin "$H162_READING" "HARNESS-162 AC-6: CLAUDE.md's Phase lock section names both refusals and points at README.md" \
  "" "$(claude_way_out "$REPO_ROOT/CLAUDE.md" 2>/dev/null)"
left_pin "$H162_READING" "HARNESS-162 AC-6: CLAUDE.md is at most $H162_CM_CEIL bytes" \
  "" "$(claude_size "$REPO_ROOT/CLAUDE.md" 2>/dev/null)"

# The controls: copies of the two documents, with any text of this story's
# taken out and C-8's own put in directly under the section's heading, so the
# copies read the same either side of GREEN. A tree that lacks the heading
# gets it, so they do not depend on whose README.md this is.
H162_README_TEXT='**When the guard cannot run.** The lock is a hook, and a hook that cannot
start, times out or crashes used to let the call go ahead. `.claude/settings.json`
gives the guard `"onFailure": "block"`, so Claude Code refuses the call
instead, and the guard itself refuses when it cannot load its library or
its path rules. This holds with no story active too: a guard that cannot
run cannot tell whether one is.

- `timed out; blocking because onFailure is "block"` on one call: the guard
  took more than 15 seconds, usually on a busy machine. Run the call again.
- `failed; blocking because onFailure is "block"` on every Write, Edit and
  Bash call: the guard cannot start. Nothing inside the session can repair
  it, because the repair is itself a refused call. From your own terminal,
  `bash scripts/doctor.sh` names a missing or broken hook file; then
  restart Claude Code. If it goes on, put `"disableAllHooks": true` in
  `.claude/settings.local.json` by hand, repair, and take the line out
  again. While it is there the phase lock is off.
- `phase-guard: could not load ...`: the same, and the message names the
  file.'
H162_CLAUDE_TEXT='A call refused with `blocking because onFailure is "block"` or `phase-guard:
could not load` was never judged: the guard could not run. Stop and tell the
user; the way out is theirs, in `README.md`, "When the guard cannot run".'

# h162_doc <live file> <heading> <text>   $FIX/h162.md, that copy.
h162_doc() {
  { tr -d '\r' < "$1"; } 2>/dev/null | H162_H="$2" H162_T="$3" H162_O="$H162_OPENER" awk '
    BEGIN { RS = ""; ORS = "\n\n"; h = ENVIRON["H162_H"]; t = ENVIRON["H162_T"]; o = ENVIRON["H162_O"] }
    index($0, "## ") == 1 { skip = 0 }
    index($0, o) == 1 { skip = 1 }
    skip || index($0, "blocking because onFailure") || index($0, "phase-guard: could not load") { next }
    { print }
    !put && $0 == h { print t; put = 1 }
    END { if (!put) { print h; print t } }' > "$FIX/h162.md"
}
h162_readme() { h162_doc "$REPO_ROOT/README.md" '## The phase lock' "$1"; readme_way_out "$FIX/h162.md"; }
h162_claude() { h162_doc "$REPO_ROOT/CLAUDE.md" "${2:-## Phase lock}" "$1"; claude_way_out "$FIX/h162.md"; }
# h162_joined <text>   The text on one line, so a phrase it wraps can be cut.
h162_joined() { printf '%s' "$1" | awk '{ t = t " " $0 } END { gsub(/ +/, " ", t); sub(/^ /, "", t); print t }'; }

assert_eq "HARNESS-162 AC-6 control: a copy of README.md with C-8's text produces nothing" "" "$(h162_readme "$H162_README_TEXT")"
assert_eq "HARNESS-162 AC-6 control: a copy of CLAUDE.md with C-8's text produces nothing" "" "$(h162_claude "$H162_CLAUDE_TEXT")"

_t="$(h162_joined "$H162_README_TEXT")"
while IFS= read -r _phrase; do
  assert_eq "HARNESS-162 AC-6 control: a copy of README.md without \`$_phrase\` fails by its name and that phrase" \
    "README.md does not hold: $_phrase" "$(h162_readme "${_t//"$_phrase"/}")"
done <<< "$H162_README_NEEDS"
H162_NO_OFF="README.md does not hold, in one sentence: $H162_OFF and $H162_OFF_FILE"
assert_eq "HARNESS-162 AC-6 control: a copy of README.md without \`$H162_OFF\` fails by its name and that phrase" \
  "$H162_NO_OFF" "$(h162_readme "${_t//"$H162_OFF"/}")"
assert_eq "HARNESS-162 AC-6 control: a copy of README.md without \`$H162_OFF_FILE\` fails by its name and that phrase" \
  "$H162_NO_OFF" "$(h162_readme "${_t//"$H162_OFF_FILE"/}")"
assert_eq "HARNESS-162 AC-6 control: a copy of README.md naming the key in one sentence and its file in the next fails" \
  "$H162_NO_OFF" "$(h162_readme "${_t//"$H162_OFF\` in"/"$H162_OFF\`. That goes in"}")"
assert_eq "HARNESS-162 AC-6 control: a copy of README.md whose paragraph has lost its bold opening fails by its name" \
  "README.md has no paragraph opened by $H162_OPENER" "$(h162_readme "${_t//"$H162_OPENER"/When the guard cannot run.}")"
assert_eq "HARNESS-162 AC-6 control: phrases past the next heading are not in README.md's paragraph" \
  "README.md does not hold: ${H162_README_NEEDS//$'\n'/$'\nREADME.md does not hold: '}
$H162_NO_OFF" "$(h162_readme "$H162_OPENER

## Elsewhere

${_t#"$H162_OPENER "}")"

_t="$(h162_joined "$H162_CLAUDE_TEXT")"
while IFS= read -r _phrase; do
  assert_eq "HARNESS-162 AC-6 control: a copy of CLAUDE.md without \`$_phrase\` fails by its name and that phrase" \
    "CLAUDE.md does not hold: $_phrase" "$(h162_claude "${_t//"$_phrase"/}")"
done <<< "$H162_CLAUDE_NEEDS"
assert_eq "HARNESS-162 AC-6 control: C-8's text in another section of CLAUDE.md is not in its Phase lock section" \
  "CLAUDE.md does not hold: ${H162_CLAUDE_NEEDS//$'\n'/$'\nCLAUDE.md does not hold: '}" \
  "$(h162_doc "$REPO_ROOT/CLAUDE.md" '## Phase lock' 'The lock.'; printf '## Elsewhere\n\n%s\n' "$H162_CLAUDE_TEXT" >> "$FIX/h162.md"; claude_way_out "$FIX/h162.md")"

awk 'BEGIN { for (i = 0; i < 113; i++) printf "%099d\n", 0 }' > "$FIX/h162.md"
assert_eq "HARNESS-162 AC-6 control: a CLAUDE.md of exactly 11300 bytes is within the ceiling" "" "$(claude_size "$FIX/h162.md")"
printf 'x' >> "$FIX/h162.md"
assert_eq "HARNESS-162 AC-6 control: a CLAUDE.md of 11301 bytes is over it, and named" \
  "CLAUDE.md is 11301 bytes, over 11300" "$(claude_size "$FIX/h162.md")"

# ---------------------------------------------------------------------------
describe "HARNESS-183 AC-5: README.md's restore command restores a damaged paths.conf that is staged"

# The command without HEAD copies the staging area back, so a damaged file that
# was also staged stayed damaged. The paragraph must give the command doctor
# prints and no longer the other one. It is read as HARNESS-162's pin above reads
# it, joined onto one line, and against this story's id for the same reason.
H183_SINCE="HARNESS-183"
H183_NEEDS='`git checkout HEAD -- .claude/harness/paths.conf` puts the committed copy back. If the damaged copy was itself committed, name the last good commit in place of `HEAD`.'
H183_OLD='git checkout -- .claude/harness/paths.conf'
# readme_restore <file>   One line per disagreement with C-5, each beginning with
# the document's name.
readme_restore() {
  local t; t="$(part_of "$1" para "$H162_OPENER")"
  case "$t" in *[!\ ]*) ;; *) printf 'README.md has no paragraph opened by %s\n' "$H162_OPENER"; return 0 ;; esac
  lacks README.md "$t" "$H183_NEEDS"
  case "$t" in *"$H183_OLD"*) printf 'README.md still gives: %s\n' "$H183_OLD" ;; esac
}
left_pin "$(left_reading "$REPO_ROOT" "$H183_SINCE")" "HARNESS-183 AC-5: README.md's paragraph on a guard that cannot run restores paths.conf from HEAD, and no longer from the staging area" \
  "" "$(readme_restore "$REPO_ROOT/README.md" 2>/dev/null)"

# Controls, on a README of this suite's own.
H183_TEXT='- A `paths.conf` that is there but empty or cut short is refused with the
  same words, for writes only and only while a story is active;
  `git checkout HEAD -- .claude/harness/paths.conf` puts the committed copy
  back. If the damaged copy was itself committed, name the last good commit
  in place of `HEAD`.'
h183_readme() { printf '## The phase lock\n\n%s\n\n%s\n\n## Elsewhere\n\n%s\n' "$H162_OPENER The lock is a hook." "$1" "${2-}" > "$FIX/h183.md"; readme_restore "$FIX/h183.md"; }
assert_eq "HARNESS-183 AC-5 control: a README with C-5's text, wrapped inside the sentence, produces nothing" "" "$(h183_readme "$H183_TEXT")"
assert_eq "HARNESS-183 AC-5 control: the same text without HEAD in the command lacks the one and still gives the other" \
  "README.md does not hold: $H183_NEEDS
README.md still gives: $H183_OLD" "$(h183_readme "${H183_TEXT/checkout HEAD --/checkout --}")"
assert_eq "HARNESS-183 AC-5 control: both commands side by side: the old one is named" \
  "README.md still gives: $H183_OLD" "$(h183_readme "$H183_TEXT Or \`$H183_OLD\`.")"
assert_eq "HARNESS-183 AC-5 control: the sentence under the next heading is not in the paragraph" \
  "README.md does not hold: $H183_NEEDS" "$(h183_readme '- The guard.' "$H183_TEXT")"

# ---------------------------------------------------------------------------
describe "HARNESS-163 AC-5: the state README says what the guard's stamp is"

# The stamp is not in .claude/state/, so it has no table row (Contract C-9): the
# table is checked against Edit rules, which cannot name a path outside the
# project. It has a paragraph, as the queue lock does, and these four phrases
# are looked for in that ONE paragraph with its lines joined, so neither a wrap
# nor another paragraph's words can change the answer.
H163_STAMP='guard-alive/<session id>'
H163_NEEDS='.claude/hooks/phase-guard.sh
scripts/phase.sh set
hand-editable: yes'

# stamp_answer <readme>   One line per phrase the stamp's paragraph lacks, or
# one saying there is no such paragraph; silence means it says all of it.
stamp_answer() {
  local para need
  para="$(tr -d '\r' < "$1" | P="$H163_STAMP" awk '
    function flush() { if (index(p, ENVIRON["P"])) print p; p = "" }
    /^[[:space:]]*$/ { flush(); next }
    { sub(/^[[:space:]]+/, ""); p = (p == "" ? $0 : p " " $0) }
    END { flush() }')"
  if [ -z "$para" ]; then printf 'no paragraph names %s\n' "$H163_STAMP"; return 0; fi
  while IFS= read -r need; do
    case "$para" in *"$need"*) ;; *) printf 'the stamp paragraph does not hold: %s\n' "$need" ;; esac
  done <<< "$H163_NEEDS"
}

assert_eq "HARNESS-163 AC-5: README.md's paragraph on the guard's stamp names it, its writer, its reader and its hand-editable answer" \
  "" "$(stamp_answer "$README")"

# Controls, on a README of this suite's own: the text passes, each phrase taken
# out is named, and a phrase in the next paragraph is not in this one.
H163_TEXT='Beside the queue lock, in `guard-alive/<session id>` under the same directory,
the phase guard (`.claude/hooks/phase-guard.sh`) leaves one empty file per
session. `bash scripts/phase.sh set` reads its age. It is hand-editable:
yes. Deleting one is safe.'
h163_answer() { printf '# State\n\nThe queue lock.\n\n%s\n\nAnother.\n' "$1" > "$FIX/h163.md"; stamp_answer "$FIX/h163.md"; }
_apart=$'\n\n'"It is hand-editable:"
assert_eq "HARNESS-163 AC-5 control: a paragraph with all of it, wrapped inside a phrase, is accepted" "" "$(h163_answer "$H163_TEXT")"
assert_eq "HARNESS-163 AC-5 control: with the stamp's path taken out there is no such paragraph" \
  "no paragraph names $H163_STAMP" "$(h163_answer "${H163_TEXT//"$H163_STAMP"/a file}")"
assert_eq "HARNESS-163 AC-5 control: with the guard's path taken out, that is named" \
  "the stamp paragraph does not hold: .claude/hooks/phase-guard.sh" "$(h163_answer "${H163_TEXT//phase-guard.sh/x.sh}")"
assert_eq "HARNESS-163 AC-5 control: with phase.sh set taken out, that is named" \
  "the stamp paragraph does not hold: scripts/phase.sh set" "$(h163_answer "${H163_TEXT//phase.sh set/phase.sh show}")"
assert_eq "HARNESS-163 AC-5 control: answered no, the answer is named" \
  "the stamp paragraph does not hold: hand-editable: yes" "$(h163_answer "${H163_TEXT//yes./no.}")"
assert_eq "HARNESS-163 AC-5 control: the answer in the next paragraph is not the stamp's" \
  "the stamp paragraph does not hold: hand-editable: yes" "$(h163_answer "${H163_TEXT//It is hand-editable:/$_apart}")"

summary "settings"
