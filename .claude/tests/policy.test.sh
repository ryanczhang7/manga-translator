#!/usr/bin/env bash
# Policy guard: the per-story mutation budget is stated ONCE, in rules.md, and
# every other site defers to it (HARNESS-015, AC-4 and AC-6).
#
# The sites are prose - command files, skills, the story template - so nothing
# executes them and nothing goes red when one of them quietly grows a second,
# contradicting budget. That is how "Do three mutations" came to live in five
# files at once while rules.md set no per-story count at all. This suite is the
# shape `tdd-cycle` calls "code no machine you have can execute: grep for the
# shape": a static check IS the correct instrument here, not a substitute for a
# test that could have been written instead.
#
# The needles are whole-line or fixed-string, never a bare word (`rules.md`, "an
# assertion's needle is part of the assertion"), and the count rule uses
# `grep -Eiw`, whose word boundaries are pinned by fixture below so that a later
# reader knows exactly what does and does not trip it.
#
# `policy_problems <root>` is run twice: over REPO_ROOT, where it must print
# nothing, and over a fixture built compliant by construction with one site
# regressed, where it must print exactly one line naming that file. The second
# is what makes the first mean anything - a guard that never fires is satisfied
# by the real tree whatever the real tree says. DV-1 in the story is the same
# probe against a REAL line of the tree, owned by GATES.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# --- the rules ---------------------------------------------------------------
# The six sites that must defer to rules.md, and must not carry a count.
SITES=".claude/commands/advance-story.md
.claude/commands/complete-story.md
.claude/skills/story-authoring/SKILL.md
.claude/skills/story-authoring/reference/sections.md
.claude/skills/tdd-cycle/SKILL.md
scripts/new-story.sh"
RULES=".claude/harness/rules.md"
AUDIT=".claude/commands/audit-mutations.md"
ADVANCE=".claude/commands/advance-story.md"
# HARNESS-136: the procedure text is in .claude/harness/procedure.md; the guards
# read it with the command file through procedure_view (_lib.sh).
COMPLETE=".claude/commands/complete-story.md"

SECTION_NAME='Mutation work per story'
HEADING='# Mutation work per story'
COUNT_RE='(three|two) mutations'

# review_done_section <file>   The lines of /advance-story's REVIEW -> DONE
# paragraph: from the line that begins `**REVIEW → DONE.**` up to, not
# including, the next line that begins `**` (the next phase paragraph). Empty
# when the file has no such paragraph.
review_done_section() {
  awk '
    index($0, "**REVIEW → DONE.**") == 1 { on = 1; print; next }
    on && /^\*\*/ { exit }
    on { print }
  ' "$1"
}

# site_text <root> <rel>   The text a guard reads for <rel>: for the command file
# advance-story.md, procedure_view (_lib.sh), which adds the procedure file
# when there is one (HARNESS-136); for every other site, the file itself.
site_text() {
  if [ "$2" = "$ADVANCE" ]; then procedure_view "$1"; else cat "$1/$2"; fi
}

# HARNESS-155 (PO-8, R-3): an allow-list of one mention. The guard refuses
# every `mutation-tester` in the text /advance-story and /complete-story read,
# as on `main` (HARNESS-015), except ONE sentence, matched by its exact text:
# `ru.models`' list of the agents and the models they declare, which moved word
# for word into procedure.md (C-1) and dispatches nothing. PO-7 tried to tell a
# dispatch from a mention with patterns and a negation rule instead; two rounds
# of diff review each found a real routing spelling the patterns missed (R-1,
# R-3), and a negator the rule misread (R-2). An allow-list cannot miss a
# spelling: anything that is not the allowed sentence is refused, a dispatch in
# any wording, a negation and a conditional alike. A mention that has to exist
# somewhere else later is added to ALLOWED_MENTIONS deliberately, by its exact
# text, in a story that says why.
#
# The text is flattened before it is compared - CR, LF and tab to a space,
# runs of spaces to one - so the sentence is allowed however a later edit wraps
# it, and nothing else about it may change: not a word, not a backtick, not
# its case. One allowed sentence per line of ALLOWED_MENTIONS, written already
# flattened.
ALLOWED_MENTIONS="The user's split of 2026-11-11: \`/advance-story\`, \`/complete-story\` and \`/security-audit\` declare \`opus\`, as do \`test-developer\`, \`feature-developer\` and \`mutation-tester\`; the planning commands, \`lead-po\` and \`lead-designer\` declare \`fable\`."

# names_mutation_tester   Reads text on stdin; exit 0 when, flattened and with
# every occurrence of every ALLOWED_MENTIONS sentence removed (fixed strings,
# compared case and all), `mutation-tester` is still in it, in any case.
names_mutation_tester() {
  tr '\r\n\t' '   ' | tr -s ' ' \
    | ALLOWED="$ALLOWED_MENTIONS" awk '
        {
          k = split(ENVIRON["ALLOWED"], allow, "\n")
          for (j = 1; j <= k; j++) {
            if (allow[j] == "") continue
            out = ""; s = $0
            while ((i = index(s, allow[j])) > 0) {
              out = out substr(s, 1, i - 1) " "
              s = substr(s, i + length(allow[j]))
            }
            $0 = out s
          }
          if (index(tolower($0), "mutation-tester") > 0) found = 1
        }
        END { exit found ? 0 : 1 }'
}

# policy_problems <root>   One line `<relative-path>: <reason>` per violation;
# silent when the tree under <root> is compliant. Always returns 0: the output
# is the verdict, so a caller compares it against the empty string.
policy_problems() {
  local root="$1" f sec
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if [ ! -f "$root/$f" ]; then printf '%s: file is missing\n' "$f"; continue; fi
    grep -qF -- "$SECTION_NAME" <(site_text "$root" "$f") \
      || printf '%s: does not name the `%s` section of rules.md\n' "$f" "$SECTION_NAME"
    if grep -qEiw -- "$COUNT_RE" <(site_text "$root" "$f"); then
      printf '%s: still prescribes a per-story mutation count (matches `%s`)\n' "$f" "$COUNT_RE"
    fi
  done <<SITE_LIST
$SITES
SITE_LIST

  if [ ! -f "$root/$RULES" ]; then
    printf '%s: file is missing\n' "$RULES"
  else
    grep -qxF -- "$HEADING" "$root/$RULES" \
      || printf '%s: has no line exactly `%s`\n' "$RULES" "$HEADING"
    if grep -qEiw -- "$COUNT_RE" "$root/$RULES"; then
      printf '%s: still prescribes a per-story mutation count (matches `%s`)\n' "$RULES" "$COUNT_RE"
    fi
  fi

  if [ ! -f "$root/$AUDIT" ]; then
    printf '%s: file is missing\n' "$AUDIT"
  else
    grep -qF -- 'on request' "$root/$AUDIT" \
      || printf '%s: does not say it runs `on request`\n' "$AUDIT"
    grep -qF -- 'bash scripts/gates.sh --gate mutation' "$root/$AUDIT" \
      || printf '%s: does not run `bash scripts/gates.sh --gate mutation`\n' "$AUDIT"
  fi

  for f in "$ADVANCE" "$COMPLETE"; do
    [ -f "$root/$f" ] || continue          # already reported above
    site_text "$root" "$f" | names_mutation_tester \
      && printf '%s: dispatches `mutation-tester`; only /audit-mutations may\n' "$f"
    grep -qF -- '--gate mutation' <(site_text "$root" "$f") \
      && printf '%s: runs `--gate mutation`; only /audit-mutations may\n' "$f"
  done

  if [ -f "$root/$ADVANCE" ]; then
    sec="$(review_done_section <(procedure_view "$root"))"
    if [ -z "$sec" ]; then
      printf '%s: has no `**REVIEW → DONE.**` paragraph\n' "$ADVANCE"
    else
      case "$sec" in
        *'/audit-mutations'*) ;;
        *) printf '%s: its REVIEW → DONE paragraph does not recommend `/audit-mutations`\n' "$ADVANCE" ;;
      esac
    fi
  fi
  return 0
}

# --- a compliant fixture, by construction ------------------------------------
# Minimal files that satisfy every rule above. Their wording is nobody's
# contract: GREEN writes the real sites. What matters is that policy_problems
# is silent on them, so that a single regression below is the ONLY thing it can
# be reporting.
compliant_fixture() { # <dir>
  local d="$1" f
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    mkdir -p "$d/$(dirname "$f")"
    printf 'The per-story budget is `%s` in rules.md; follow it.\n' "$SECTION_NAME" > "$d/$f"
  done <<SITE_LIST
$SITES
SITE_LIST
  mkdir -p "$d/.claude/harness" "$d/.claude/commands"
  printf '# Non-negotiables\n\n- a rule\n\n%s\n\nOne earning mutation per test written against existing code.\n' "$HEADING" > "$d/$RULES"
  printf 'Runs on request. Where a `mutation` gate is configured it runs\n`bash scripts/gates.sh --gate mutation`; otherwise it reasons by hand.\n' > "$d/$AUDIT"
  {
    printf '**GATES → REVIEW.** Only when every required gate passes.\n\n'
    printf '**REVIEW → DONE.** Only once the PR is merged. When the closed story was the\n'
    printf 'last open story of its epic, recommend `/audit-mutations <epic>`; never run it.\n\n'
    printf '**Returning to RED from GREEN or GATES.** The budget is `%s`.\n' "$SECTION_NAME"
  } > "$d/$ADVANCE"
}

# fresh_case <name>   A new compliant fixture; echoes its path.
fresh_case() { local d="$WORK/$1"; rm -rf "$d"; compliant_fixture "$d"; printf '%s' "$d"; }

# ---------------------------------------------------------------------------
describe "the real tree (AC-4, AC-6)"

# Premise first: the guard judges files that exist. A rule pointed at a path
# that has moved reports "file is missing" - which is a violation, and the right
# one, but it is worth seeing on its own line.
missing=""
while IFS= read -r f; do
  [ -n "$f" ] || continue
  [ -f "$REPO_ROOT/$f" ] || missing="$missing $f"
done <<SITE_LIST
$SITES
$RULES
$AUDIT
SITE_LIST
assert_eq "every file the policy names exists in this repository" "" "$missing"

assert_eq "policy_problems over the real tree prints nothing: one budget, in rules.md, and every site defers to it" \
  "" "$(policy_problems "$REPO_ROOT")"

# ---------------------------------------------------------------------------
describe "the fixture: compliant by construction, then one site regressed (AC-4 control)"

d="$(fresh_case compliant)"
assert_eq "the compliant fixture is silent" "" "$(policy_problems "$d")"

d="$(fresh_case regressed-one)"
printf 'Do three mutations rather than one where the entry is about a codec.\n' >> "$d/$ADVANCE"
assert_eq "restoring the old sentence in ONE site prints exactly one line, naming that file" \
  "$ADVANCE: still prescribes a per-story mutation count (matches \`$COUNT_RE\`)" \
  "$(policy_problems "$d")"

# ---------------------------------------------------------------------------
describe "each rule fires on its own file, and on nothing else"

d="$(fresh_case rules-heading)"
printf '# Non-negotiables\n\n- a rule\n\n## Mutation work per story\n' > "$d/$RULES"   # wrong level
assert_eq "rules.md without the exact top-level heading" \
  "$RULES: has no line exactly \`$HEADING\`" "$(policy_problems "$d")"

d="$(fresh_case rules-count)"
printf 'Two mutations, one run each, is enough.\n' >> "$d/$RULES"
assert_eq "rules.md carrying a count of its own" \
  "$RULES: still prescribes a per-story mutation count (matches \`$COUNT_RE\`)" "$(policy_problems "$d")"

d="$(fresh_case site-no-reference)"
printf 'Earn every assertion you can.\n' > "$d/.claude/skills/story-authoring/reference/sections.md"
assert_eq "a site that no longer names the rules.md section" \
  ".claude/skills/story-authoring/reference/sections.md: does not name the \`$SECTION_NAME\` section of rules.md" \
  "$(policy_problems "$d")"

d="$(fresh_case audit-not-on-request)"
printf 'Runs every story. It runs `bash scripts/gates.sh --gate mutation`.\n' > "$d/$AUDIT"
assert_eq "/audit-mutations that does not say on request" \
  "$AUDIT: does not say it runs \`on request\`" "$(policy_problems "$d")"

d="$(fresh_case audit-no-gate)"
printf 'Runs on request. Reason through the mutants by hand.\n' > "$d/$AUDIT"
assert_eq "/audit-mutations that does not run the mutation gate" \
  "$AUDIT: does not run \`bash scripts/gates.sh --gate mutation\`" "$(policy_problems "$d")"

d="$(fresh_case advance-dispatches)"
printf 'Then dispatch the **mutation-tester** subagent.\n' >> "$d/$ADVANCE"
assert_eq "/advance-story dispatching mutation-tester" \
  "$ADVANCE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

# HARNESS-155 (PO-7, then PO-8/R-3): every mention is refused but the one
# allowed sentence. Each case below is the compliant fixture plus one line or
# paragraph; the must-print cases are spelled the ways the commands, the
# procedure and the briefs route work, and since R-3 the negations and the
# list print too, because the allow-list does not read meaning.
RU_MODELS_SENTENCE='The roles split by kind of work, a decision rather than a default. The user'"'"'s
split of 2026-11-11: `/advance-story`, `/complete-story` and `/security-audit`
declare `opus`, as do `test-developer`, `feature-developer` and
`mutation-tester`; the planning commands, `lead-po` and `lead-designer` declare
`fable`. Inside a story `fable` is reached by dispatch, on the PLANNED,
DIFF-REVIEW, REVIEW and ADJUDICATE rows: a `lead-po` plans, reviews the diff,'
d="$(fresh_case ru-models-mention)"
printf '%s\n' "$RU_MODELS_SENTENCE" > "$d/.claude/harness/procedure.md"
assert_eq "HARNESS-155 PO-7: ru.models' list of agents and their models, in procedure.md, names mutation-tester and dispatches nothing: silent" \
  "" "$(policy_problems "$d")"

# R-3: the allowed sentence is matched flattened, so a rewrap (here one
# sentence per line, a tab, and CRLF line ends) is still the allowed sentence.
d="$(fresh_case r3-rewrapped)"
printf 'Intro.\r\nThe user'"'"'s split of 2026-11-11:\r\n\t`/advance-story`, `/complete-story` and `/security-audit` declare `opus`,\r\nas do `test-developer`, `feature-developer` and `mutation-tester`;\r\nthe planning commands, `lead-po` and `lead-designer`\r\n  declare `fable`.\r\nNext.\r\n' > "$d/.claude/harness/procedure.md"
assert_eq "HARNESS-155 R-3: the allowed ru.models sentence wrapped differently (a tab, CRLF, other line breaks) is still the allowed sentence: silent" \
  "" "$(policy_problems "$d")"

# R-3: the allow-list is an exact text, not a pattern. One word changed in the
# allowed sentence (`opus` -> `fable` for the agents) makes it a different
# sentence that names mutation-tester, and it is refused.
d="$(fresh_case r3-near-copy)"
printf '%s\n' "$RU_MODELS_SENTENCE" | sed 's/^declare `opus`, as do/declare `fable`, as do/' > "$d/.claude/harness/procedure.md"
assert_eq "HARNESS-155 R-3: a near-copy of the allowed sentence with one word changed (\`declare \`fable\`, as do ... \`mutation-tester\`\`) is refused: exactly one line, naming /advance-story" \
  "$ADVANCE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

d="$(fresh_case procedure-dispatches)"
{ printf '%s\n\n' "$RU_MODELS_SENTENCE"; printf 'At REVIEW, dispatch the **mutation-tester**\nsubagent on the story.\n'; } > "$d/.claude/harness/procedure.md"
assert_eq "HARNESS-155 PO-7: a dispatch wrapped across lines in procedure.md, beside the mention, is refused: exactly one line, naming /advance-story" \
  "$ADVANCE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

for spelling in 'Delegate to the **mutation-tester** subagent.' \
                'Dispatch a **fresh** `mutation-tester` on the epic.' \
                'Then a `mutation-tester` dispatch reads the suite.' \
                'Call the Agent tool with subagent_type: mutation-tester.'; do
  d="$(fresh_case complete-spelling)"
  printf '%s\n' "$spelling" >> "$d/$COMPLETE"
  assert_eq "HARNESS-155 PO-7: /complete-story saying \"$spelling\" is a dispatch: exactly one line" \
    "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"
done

# R-3: these three were silent under PO-7's patterns (a negation, a negation
# in bold across a line break, a list). Under the allow-list they are
# mentions outside the allowed sentence, and each prints the one line.
d="$(fresh_case negated)"
printf 'Never dispatch the **mutation-tester** from here; do not delegate to the `mutation-tester` either.\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-155 R-3: a negated dispatch (\`Never dispatch\`, \`do not delegate to\`) is a mention outside the allow-list: exactly one line" \
  "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

d="$(fresh_case negated-bold)"
printf 'Do **not**\ndispatch the **mutation-tester** subagent with nothing to do.\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-155 R-3: \`Do **not**\` wrapped before \`dispatch the **mutation-tester** subagent\` is a mention outside the allow-list: exactly one line" \
  "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

d="$(fresh_case list-only)"
printf 'Agents: `lead-po`, `mutation-tester` and `test-developer` each declare a model.\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-155 R-3: the name in a list that is not the allowed ru.models sentence is refused: exactly one line" \
  "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

# HARNESS-155 R-1 (diff review round 1, finding 1): routing sentences of the
# harness with the agent swapped: complete-story.md:75, procedure.md:256-257
# (wrapped), the reviewer's "dispatch it to", the tdd-cycle skill's apposition
# and procedure.md's "in two dispatches: the test-developer makes its edits".
for spelling in 'A failing gate or suite goes to a `mutation-tester` on the GATES row.' \
                'Then dispatch it to a `mutation-tester` on the GATES row.' \
                'The claim is judged by a fresh `opus` dispatch, a `mutation-tester` on the GATES row.' \
                'A fix goes the same way in two
dispatches: the mutation-tester makes its edits and returns.'; do
  d="$(fresh_case r1-spelling)"
  printf '%s\n' "$spelling" >> "$d/$COMPLETE"
  assert_eq "HARNESS-155 R-1: /complete-story saying \"$spelling\" is a dispatch: exactly one line" \
    "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"
done

d="$(fresh_case r1-goes-to-wrapped)"
{ printf '%s\n\n' "$RU_MODELS_SENTENCE"; printf 'A required gate that failed (`exit: 1`) goes to\na **mutation-tester** on the GATES row of `models.conf`.\n'; } > "$d/.claude/harness/procedure.md"
assert_eq "HARNESS-155 R-1: procedure.md's \`goes to\` wrapped before \`a **mutation-tester** on the GATES row\`, beside the ru.models mention, is a dispatch: exactly one line, naming /advance-story" \
  "$ADVANCE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

# HARNESS-155 R-2 (diff review round 1, finding 2): a negator that does not
# govern the dispatch verb does not make it a non-dispatch.
d="$(fresh_case r2-conditional)"
printf 'If the record is not fresh, dispatch the **mutation-tester** subagent.\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-155 R-2: \`not\` in a condition before the dispatch (\`If the record is not fresh, dispatch the **mutation-tester** subagent.\`) is still a dispatch: exactly one line" \
  "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

d="$(fresh_case r2-could-not-fix)"
{ printf '%s\n\n' "$RU_MODELS_SENTENCE"; printf 'runs it; never paste or edit one. A gate the failure dispatch could not fix\ngoes back to the **mutation-tester**, unless the failure\nmeans a test is wrong.\n'; } > "$d/.claude/harness/procedure.md"
assert_eq "HARNESS-155 R-2: procedure.md's \`could not fix\` then \`goes back to the **mutation-tester**\` is a dispatch: exactly one line, naming /advance-story" \
  "$ADVANCE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

# R-3: these two were silent under R-2's negation rule. Under the allow-list
# they are mentions, and each prints the one line.
d="$(fresh_case r2-negated-to)"
printf 'Do not hand it off to the `mutation-tester`; never send it to the **mutation-tester** either.\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-155 R-3: \`Do not hand it off to\` and \`never send it to\` the mutation-tester are mentions outside the allow-list: exactly one line" \
  "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

d="$(fresh_case r2-no-dispatch)"
printf 'There is no `mutation-tester` dispatch in this command.\n' >> "$d/$COMPLETE"
assert_eq "HARNESS-155 R-3: \`no \`mutation-tester\` dispatch\` is a mention outside the allow-list: exactly one line" \
  "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"

# HARNESS-155 R-3 (diff review round 2, finding 1): the routing spellings
# PO-7's patterns still missed, each a real line with the agent swapped:
# procedure.md:446 ("own routes: the feature-developer, or RED"), :406
# ("own routes now (the feature-developer, or RED") and
# story-authoring/reference/sections.md:169 ("a `lead-po` on the ADJUDICATE
# row").
for spelling in 'GATES takes GATES'"'"' own routes: the mutation-tester, or RED.' \
                'and takes its own routes now (the mutation-tester, or RED).' \
                'the fresh `fable` dispatch that judged the claim, a `mutation-tester` on the ADJUDICATE row.'; do
  d="$(fresh_case r3-spelling)"
  printf '%s\n' "$spelling" >> "$d/$COMPLETE"
  assert_eq "HARNESS-155 R-3: /complete-story saying \"$spelling\" is refused: exactly one line" \
    "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"
done

# HARNESS-155 R-3 (diff review round 2, finding 2): the four sentences where a
# negator two words back dropped a true dispatch. No negation rule remains.
for spelling in 'When the audit has not run, a mutation-tester subagent is started.' \
                'Do not wait: the **mutation-tester** subagent runs next.' \
                'If the gate is not green the mutation-tester subagent takes it.' \
                'What the failure dispatch could not fix, the `mutation-tester` subagent takes.'; do
  d="$(fresh_case r3-negation)"
  printf '%s\n' "$spelling" >> "$d/$COMPLETE"
  assert_eq "HARNESS-155 R-3: /complete-story saying \"$spelling\" is refused: exactly one line" \
    "$COMPLETE: dispatches \`mutation-tester\`; only /audit-mutations may" "$(policy_problems "$d")"
done

d="$(fresh_case complete-runs-gate)"
printf 'Then run `bash scripts/gates.sh --gate mutation` before the PR.\n' >> "$d/$COMPLETE"
assert_eq "/complete-story running the mutation gate" \
  "$COMPLETE: runs \`--gate mutation\`; only /audit-mutations may" "$(policy_problems "$d")"

# Section-scoped, not file-scoped: the recommendation has to be in the
# REVIEW -> DONE paragraph. Here `/audit-mutations` is present in the file, in
# the wrong paragraph, and the guard must still fire.
d="$(fresh_case advance-wrong-paragraph)"
{
  printf '**GATES → REVIEW.** Only when every required gate passes. Consider `/audit-mutations`.\n\n'
  printf '**REVIEW → DONE.** Only once the PR is merged. Set the phase to DONE.\n\n'
  printf '**Returning to RED from GREEN or GATES.** The budget is `%s`.\n' "$SECTION_NAME"
} > "$d/$ADVANCE"
assert_eq "/advance-story recommending /audit-mutations outside REVIEW → DONE" \
  "$ADVANCE: its REVIEW → DONE paragraph does not recommend \`/audit-mutations\`" "$(policy_problems "$d")"

d="$(fresh_case advance-no-paragraph)"
printf '**GATES → REVIEW.** Only when every required gate passes. `%s`.\n' "$SECTION_NAME" > "$d/$ADVANCE"
assert_eq "/advance-story with no REVIEW → DONE paragraph at all" \
  "$ADVANCE: has no \`**REVIEW → DONE.**\` paragraph" "$(policy_problems "$d")"

# ---------------------------------------------------------------------------
describe "the count rule's word boundaries are pinned"

# `grep -Eiw '(three|two) mutations'`: the match must be a whole word on both
# sides. These four say exactly where that line falls, so that a later reader
# does not have to guess whether a rewording trips it.
S=".claude/skills/story-authoring/reference/sections.md"
d="$(fresh_case w-embedded)"
printf 'Across twentythree mutations of one codec nothing survived.\n' >> "$d/$S"
assert_eq "\`twentythree mutations\` is not a count: -w refuses a match inside a word" "" "$(policy_problems "$d")"

d="$(fresh_case w-singular)"
printf 'Three mutation runs were logged.\n' >> "$d/$S"
assert_eq "\`three mutation\` (singular) is not a count" "" "$(policy_problems "$d")"

d="$(fresh_case w-capital)"
printf 'Three mutations beat one.\n' >> "$d/$S"
assert_eq "\`Three mutations beat one\` is a count, whatever its case" \
  "$S: still prescribes a per-story mutation count (matches \`$COUNT_RE\`)" "$(policy_problems "$d")"

d="$(fresh_case w-two)"
printf 'Two mutations, one run each, is enough.\n' >> "$d/$S"
assert_eq "\`Two mutations, one run each\` is a count" \
  "$S: still prescribes a per-story mutation count (matches \`$COUNT_RE\`)" "$(policy_problems "$d")"

summary "policy"
