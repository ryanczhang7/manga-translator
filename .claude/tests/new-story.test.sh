#!/usr/bin/env bash
# Tests for scripts/new-story.sh - the canonical story template.
#
# The template is the only place most of the harness's rules are read: an agent
# writing a story reads the comments in the file it was given, not the skills.
# So a template that quietly loses text is worse than a broken one, because
# nothing looks wrong.
#
# That is not hypothetical. The body was written into an UNQUOTED heredoc, so
# every backtick span in it was command substitution: the one phrase that names
# the mechanism the model-guidance section exists for - an agent definition's
# `model:` field - was executed as a command, printed "model:: command not
# found" to stderr, and landed in every generated story as "An agent
# definition's  field". The rule survived; the name of the thing it is about did
# not.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

SCRIPT="$REPO_ROOT/scripts/new-story.sh"

# Run the real script against a throwaway root, never this checkout: it writes
# into docs/backlog/stories, which is a real directory here.
# The real lib.sh beside it (HARNESS-046, Contract C-3): the script sources
# .claude/hooks/lib.sh for valid_story_id, as phase.sh and gates.sh do, so a
# fixture holding the script alone would fail every case below with "No such
# file" and assert nothing about the template.
mkdir -p "$WORK/scripts" "$WORK/docs/backlog/stories" "$WORK/.claude/hooks"
cp "$SCRIPT" "$WORK/scripts/new-story.sh"
cp "$REPO_ROOT/.claude/hooks/lib.sh" "$WORK/.claude/hooks/lib.sh"
( cd "$WORK" && bash scripts/new-story.sh WORLD-014 "Hex grid renders at 60fps" EPIC-03 feature \
    >"$WORK/out" 2>"$WORK/err" )
STORY="$WORK/docs/backlog/stories/WORLD-014.md"

# ---------------------------------------------------------------------------
describe "the template lands as written"

# stderr is the tell. A heredoc that expands its body reports every failed
# expansion here and then writes the file anyway, so the exit status is 0 and
# the story looks fine.
assert_eq "writes nothing to stderr" "" "$(cat "$WORK/err")"

# The load-bearing assertion: every backtick span the template CONTAINS also
# appears in what it PRODUCES. Command substitution eats these first, and they
# are where the template names files, fields and commands - the parts a reader
# cannot reconstruct from context.
missing=""
while IFS= read -r span; do
  [ -z "$span" ] && continue
  grep -qF -- "$span" "$STORY" || missing="$missing $span"
done <<< "$(sed -n '/^cat >/,$p' "$SCRIPT" | grep -oE '`[^`]+`' | sort -u)"
assert_eq "every backtick span in the template survives into the story" "" "$missing"

# The span check above is a symptom test, so pin the mechanism as well: the
# body's heredoc delimiter is QUOTED. A story template is prose about a shell
# harness - it will always be full of `$VAR`, `$(cmd)` and backticks - so the
# body can never safely be expanded, and the next person to add a section
# should not have to discover that from a mangled comment.
assert_contains "the body heredoc delimiter is quoted" "cat >> \"\$file\" <<'TEMPLATE'" "$(cat "$SCRIPT")"

# ---------------------------------------------------------------------------
describe "the frontmatter still interpolates"

# The fix for the above is to stop expanding the body - which must not stop
# expanding the frontmatter, where every value is an argument.
assert_contains "id"     "id: WORLD-014"                        "$(cat "$STORY")"
assert_contains "title"  "title: Hex grid renders at 60fps"     "$(cat "$STORY")"
assert_contains "slug"   "slug: hex-grid-renders-at-60fps"      "$(cat "$STORY")"
assert_contains "epic"   "epic: EPIC-03"                        "$(cat "$STORY")"
assert_contains "type"   "type: feature"                        "$(cat "$STORY")"
assert_contains "phase"  "phase: PLANNED"                       "$(cat "$STORY")"
assert_contains "branch" "branch: story/WORLD-014-hex-grid-renders-at-60fps" "$(cat "$STORY")"

# ---------------------------------------------------------------------------
describe "every section the harness reads by name is present"

# check-boundaries.sh, gates.sh and the hooks address these sections by
# heading. A template missing one produces stories the tooling cannot find its
# evidence in.
for h in "## Acceptance criteria" "## Contract" "## Deferred verifications" \
         "## Amendments" "## Suppressions" "## Model guidance" "## Test plan" \
         "## Handoff: RED -> GREEN" "## Regressions" "## Gate results" \
         "## Gate probes" "## Scaffold inventory" "## Notes"; do
  if grep -qF -- "$h" "$STORY"; then _ok "has $h"; else _bad "has $h" "not in the generated story"; fi
done

# ---------------------------------------------------------------------------
describe "the prompts a story cannot be written well without"

# A section heading being present is not the same as the template ASKING for the
# thing that goes in it, and the asks below are the ones a story goes quietly
# wrong without. They are prose, so nothing executes them - but the template
# ships to every project made from this harness, and a paragraph deleted here is
# a prompt every future story loses with no alarm anywhere. That is the shape
# `tdd-cycle` calls "code no machine you have can execute: grep for the shape".
#
# THE NEGATIVE CONTROL is the one this exists for. H6 in the field report, and
# the most generalisable thing the consuming project learned: an acceptance
# criterion specified a measurement STRUCTURALLY INCAPABLE of detecting the
# defect it existed to catch. Variance is a one-point statistic and "smearing" is
# a two-point property, so the metric separated a correct field from the exact
# defect it named by 9% against a 25% threshold - no discriminating power at all.
# It was testable, reviewed and approved. A criterion that is precise, measurable
# and blind is more dangerous than a vague one, because it survives review and
# produces a green tick.
assert_contains "an AC naming a statistic is asked for a negative control" \
  "NEGATIVE" "$(cat "$STORY")"
assert_contains "and told what one is" "deliberately broken input" "$(cat "$STORY")"

# H7: a story whose artifact is covered only by an OPTIONAL gate passes every
# required gate while proving nothing. The template asks for the gate that would
# fail, before RED, so that promoting one is a decision rather than a discovery.
assert_contains "and the story names the gate that would fail if it broke" \
  "REQUIRED gate that would fail" "$(cat "$STORY")"

# ---------------------------------------------------------------------------
describe "the deferred-verifications comment carries the mutation budget, not a count (HARNESS-015, AC-5)"

# The template used to close its `## Deferred verifications` comment with "Do
# THREE mutations rather than one", which made every new story carry a per-story
# count that rules.md never set. The budget now lives in one place - the
# `# Mutation work per story` section of rules.md - and the template names it,
# says what the default entry is, and sends exhaustive earning to
# /audit-mutations. Scoped to the section's own text, so a mention elsewhere in
# the story cannot satisfy it.
dv="$(awk '/^## Deferred verifications/ { on = 1; next } on && /^## / { exit } on { print }' "$STORY")"
assert_contains "names the rules.md section" "Mutation work per story" "$dv"
assert_contains "says the default is one \"defect put back\" entry for the central claim" "defect put back" "$dv"
assert_contains "and sends exhaustive earning to /audit-mutations" "/audit-mutations" "$dv"
# The old rule's tell, as a whole word and case-sensitive: `THREE` was how the
# template shouted it, and the story must be born without it.
assert_eq "the word THREE is absent from the generated story" 0 "$(grep -cw THREE "$STORY")"

# ---------------------------------------------------------------------------
describe "each pasted-result section says what shape a result must take (HARNESS-037, AC-4)"

# check-boundaries.sh accepts a result in ## Regressions, ## Gate probes and
# ## Deferred verifications only as a block - a fence line, or a line indented
# by exactly four spaces - and refuses prose, inline code and tabs. The template
# comment is where an author reads before writing, so each of the three says
# so, in the sentence the story's C-3 gives. Scoped to each section's own text,
# as the deferred-verifications block above is, so a mention in one section
# cannot satisfy another. Runs of whitespace are collapsed first: the sentence
# is wrapped to the comment's width, and a needle split by a line break and its
# comment indent is still the same words. Nothing else is normalised.
for sec in "Regressions" "Gate probes" "Deferred verifications"; do
  body="$(awk -v h="## $sec" 'index($0, h) == 1 { on = 1; next } on && /^## / { exit } on { print }' "$STORY" \
    | tr -s ' \t\n' '   ')"
  assert_contains "## $sec carries the rule sentence: \"three backticks\"" "three backticks" "$body"
  assert_contains "## $sec carries the rule sentence: \"exactly four spaces\"" "exactly four spaces" "$body"
  assert_contains "## $sec carries the rule sentence: \"inline code\"" "inline code" "$body"
done

# ---------------------------------------------------------------------------
describe "a new story declares the files it touches (HARNESS-006, AC-5)"

# `plan.sh conflicts` reads `touches:` from frontmatter to say which stories
# can run together, and it can only read what the template asked for. The key
# is born EMPTY - `[]`, which cmd_conflicts treats exactly like an absent key -
# with a comment saying what it is for, because the template is the only
# documentation most story authors read. The whole line is pinned, anchored:
# a comment that drifted into saying something else would still satisfy a
# floating "touches:" needle.
assert_eq "the frontmatter carries touches: [] with a comment naming plan.sh conflicts" 1 \
  "$(grep -cx 'touches: \[\] *# files this story expects to write; `plan.sh conflicts` reads it' "$STORY")"

# Between depends_on and required_gates, inside the frontmatter: the three
# machine-read lists together, before the closing `---`. A `touches:` line that
# landed in the body would be prose, and frontmatter_list would never see it.
order="$(awk '
  NR == 1 && /^---/ { next }
  /^---/ { exit }
  /^depends_on:/     { printf "depends_on " }
  /^touches:/        { printf "touches " }
  /^required_gates:/ { printf "required_gates " }
' "$STORY")"
assert_eq "and it sits between depends_on and required_gates" \
  "depends_on touches required_gates " "$order"

# ---------------------------------------------------------------------------
describe "the Contract asks for a **Writes:** line, and a new story declares none (HARNESS-016)"

# `plan.sh conflicts` prints DRIFT when a Contract's column-0 `**Writes:**` line
# names a file `touches:` does not, and is silent without one. The template is
# where an author learns the line exists, so its `## Contract` comment asks for
# it - and asks INSIDE the comment, because a `**Writes:**` line emitted into
# every fresh story would be a declaration nobody made.
#
# Both halves are read from the `## Contract` section alone, split by the same
# comment stripping plan.sh applies: what is inside `<!-- -->` and what is not.
contract="$(awk '/^## Contract/ { on = 1; next } on && /^## / { exit } on { print }' "$STORY")"
# uncommented   The section with every <!-- ... --> removed, across lines.
uncommented="$(awk '{ s = s $0 "\n" }
  END {
    while ((i = index(s, "<!--")) > 0) {
      r = substr(s, i); j = index(r, "-->")
      if (j == 0) { s = substr(s, 1, i - 1); break }
      s = substr(s, 1, i - 1) substr(r, j + 3)
    }
    printf "%s", s
  }' <<<"$contract")"
in_comment=$(( $(grep -cF '**Writes:**' <<<"$contract") - $(grep -cF '**Writes:**' <<<"$uncommented") ))
assert_eq "the Contract comment names the **Writes:** line" "yes" \
  "$([ "$in_comment" -ge 1 ] && printf yes || printf no)"
assert_contains "and says plan.sh conflicts compares it with touches:" \
  "plan.sh conflicts" "$contract"
# ONE ASSERTION FOR BOTH, so that neither half can pass alone: the template
# mentions `**Writes:**` inside the comment (fails today: no mention at all),
# AND no uncommented line of the section starts with it (fails if the example
# escapes the comment). A comment mention cannot satisfy the second half,
# because comments are stripped before it is counted.
assert_eq "a fresh story's Contract mentions **Writes:** only inside the comment, and declares no write" \
  "commented 0" \
  "$([ "$in_comment" -ge 1 ] && printf commented || printf absent) $(grep -c '^\*\*Writes:\*\*' <<<"$uncommented")"


# ---------------------------------------------------------------------------
describe "a new story carries ## Suppressions, between ## Amendments and ## Model guidance (HARNESS-081, C-4)"

# check-boundaries.sh block 3j refuses a suppression directive that a GREEN or
# GATES commit adds to source, unless the story's ## Suppressions declares it on
# one line carrying the path, the rule id and `approved by`. The template is where
# an author learns the section exists. It is ONE heading and ONE HTML comment: an
# entry emitted into every fresh story would be a declaration nobody made, and
# 3j reads the section after stripping comments for exactly that reason.
assert_eq "the generated story has exactly one ## Suppressions heading line" 1 \
  "$(grep -cx -- '## Suppressions' "$STORY")"
# The headings in order, as one string, so a heading in the wrong place or a
# second one in between is named rather than counted.
headings="$(awk '/^## / { printf "%s|", $0 }' "$STORY")"
assert_contains "it sits between ## Amendments and ## Model guidance, with nothing between" \
  "## Amendments|## Suppressions|## Model guidance|" "$headings"
sup="$(awk '/^## Suppressions$/ { on = 1; next } on && /^## / { exit } on { print }' "$STORY")"
sup_bare="$(awk '{ s = s $0 "\n" }
  END {
    while ((i = index(s, "<!--")) > 0) {
      r = substr(s, i); j = index(r, "-->")
      if (j == 0) { s = substr(s, 1, i - 1); break }
      s = substr(s, 1, i - 1) substr(r, j + 3)
    }
    printf "%s", s
  }' <<<"$sup")"
# Both halves in one assertion: a comment exists, and nothing survives outside it.
assert_eq "its body is one HTML comment and nothing outside it" "comment|" \
  "$(grep -qF -- '<!--' <<<"$sup" && printf comment || printf none)|$(tr -d '[:space:]' <<<"$sup_bare")"
assert_contains "and the comment asks for 'approved by', which 3j requires on the line" \
  "approved by" "$sup"

# ---------------------------------------------------------------------------
describe "HARNESS-046 AC-1: an id that is not one path component is refused, and nothing is written"

# Contract C-1's message, byte for byte, with the offending id substituted as
# is (C-1: "Newlines inside <id> are printed as-is"). Matched as a whole
# sentence inside stderr, so a message that names a DIFFERENT id, or carries
# only the prefix, does not satisfy it.
h46_msg() { printf "error: story id '%s' is not one path component: an id is letters, digits, '.', '_' or '-', and starts with a letter or digit" "$1"; }

# Every '..'-shaped id resolves INSIDE $WORK: from docs/backlog/stories,
# ../OUTSIDE is docs/backlog/OUTSIDE.md (C-6). Measured on today's script,
# 2026-10-09: it creates that file and exits 0; '..', '.x', '-x', 'a b' and
# A<newline>B each create a file under stories/; 'a/b' and 'a\b' fail to write
# and still exit 0.
#
# One assertion per id, on the whole answer: exit status, the message, and
# the two directory listings unchanged (OUTSIDE.md is in the second).
h46_ls() { ( cd "$1" && ls -A ); }
for id in '../OUTSIDE' 'a/b' 'a\b' '..' '.x' '-x' 'a b' $'A\nB'; do
  h46_before_s="$(h46_ls "$WORK/docs/backlog/stories")"
  h46_before_b="$(h46_ls "$WORK/docs/backlog")"
  ( cd "$WORK" && bash scripts/new-story.sh "$id" "x" >"$WORK/h46.out" 2>"$WORK/h46.err" ); h46_rc=$?
  h46_err="$(cat "$WORK/h46.err")"
  case "$h46_err" in *"$(h46_msg "$id")"*) h46_m=message ;; *) h46_m="no grammar message" ;; esac
  [ "$(h46_ls "$WORK/docs/backlog/stories")" = "$h46_before_s" ] && h46_s="stories/ unchanged" || h46_s="stories/ CHANGED"
  [ "$(h46_ls "$WORK/docs/backlog")" = "$h46_before_b" ] && h46_b="backlog/ unchanged" || h46_b="backlog/ CHANGED"
  [ -e "$WORK/docs/backlog/OUTSIDE.md" ] && h46_o="OUTSIDE.md exists" || h46_o="no OUTSIDE.md"
  assert_eq "HARNESS-046 AC-1: new-story.sh $(printf '%q' "$id") exits 2, prints the grammar message naming it, and writes nothing" \
    "2|message|stories/ unchanged|backlog/ unchanged|no OUTSIDE.md" \
    "$h46_rc|$h46_m|$h46_s|$h46_b|$h46_o"
  # Row-local: a red ../OUTSIDE row must not make every later row report it.
  rm -f "$WORK/docs/backlog/OUTSIDE.md"
done

# ---------------------------------------------------------------------------
describe "HARNESS-046 AC-6: a title with a line break is refused"

# Measured on today's script, 2026-10-09: both exit 0 and write the file, the
# first with `# injected` as a line of its frontmatter. The id is valid, so
# this is the title check alone - DV-1's "AC-6 stays green under an id check
# that accepts everything" depends on that.
for h46_t in "T-50|probe"$'\n\n'"# injected" "T-51|a"$'\r'"b"; do
  h46_id="${h46_t%%|*}"; h46_title="${h46_t#*|}"
  ( cd "$WORK" && bash scripts/new-story.sh "$h46_id" "$h46_title" >"$WORK/h46.out" 2>"$WORK/h46.err" ); h46_rc=$?
  case "$(cat "$WORK/h46.err")" in *"the title must be one line"*) h46_m=one-line ;; *) h46_m="no one-line message" ;; esac
  [ -e "$WORK/docs/backlog/stories/$h46_id.md" ] && h46_f="$h46_id.md written" || h46_f="no file"
  assert_eq "HARNESS-046 AC-6: new-story.sh $h46_id $(printf '%q' "$h46_title") exits 2, says the title must be one line, and writes no $h46_id.md" \
    "2|one-line|no file" "$h46_rc|$h46_m|$h46_f"
done

# ---------------------------------------------------------------------------
describe "HARNESS-102 AC-8: the Amendments and Regressions comments give the entry head and the adjudication record"

# check-boundaries.sh block 3k refuses a new `## Regressions` or
# `## Amendments` entry without a record line, so the template comment - the
# one place an author reads first - says what the head is and what the record
# looks like, in the form 3k accepts, and who writes it: a fresh `fable`
# dispatch, not the orchestrator. Scoped to each section's own text and
# whitespace-collapsed, as the HARNESS-037 block above is, so a wrapped comment
# still counts and one section cannot satisfy the other. The pieces are pinned
# separately rather than as one long string, so the comment's own wording stays
# GREEN's; what is fixed is the grammar of Contract C-1 and C-2.
ns_body() { # <file> <heading-prefix>   the section, whitespace collapsed
  awk -v h="## $2" 'index($0, h) == 1 { on = 1; next } on && /^## / { exit } on { print }' "$1" \
    | tr -s ' \t\n' '   '
}
for pair in "Amendments|AM" "Regressions|R"; do
  sec="${pair%%|*}"; p="${pair#*|}"
  body="$(ns_body "$STORY" "$sec")"
  assert_contains "HARNESS-102 AC-8: the template's ## $sec comment names the entry head \`$p-<n>\`" "$p-<n>" "$body"
  assert_contains "HARNESS-102 AC-8: the template's ## $sec comment shows the record line \`**Adjudicated $p-<n>:**\`" "**Adjudicated $p-<n>:**" "$body"
  assert_contains "HARNESS-102 AC-8: the template's ## $sec record line carries \`(resolved <name>)\`" "(resolved <name>)" "$body"
  assert_contains "HARNESS-102 AC-8: the template's ## $sec comment says a \`fable\` dispatch writes the judgement" "fable" "$body"
  assert_contains "HARNESS-102 AC-8: the template's ## $sec comment says the dispatch is a fresh one" "fresh" "$body"
done
# The old instruction, case-insensitive so that lowercasing it cannot pass.
am_lc="$(ns_body "$STORY" Amendments | tr '[:upper:]' '[:lower:]')"
assert_not_contains "HARNESS-102 AC-8: the template's ## Amendments comment no longer asks for the orchestrator's own reproduction" \
  "orchestrator's own reproduction" "$am_lc"

# The same, in the skill that describes the sections. `story-authoring`'s
# reference/sections.md headings are `## Amendments - Lead PO, with the user`
# and `## Regressions - Test Developer, with the Lead PO`; the prefix reaches
# them.
SECTIONS_MD="$REPO_ROOT/.claude/skills/story-authoring/reference/sections.md"
AUTHORING_MD="$REPO_ROOT/.claude/skills/story-authoring/SKILL.md"
for pair in "Amendments|AM" "Regressions|R"; do
  sec="${pair%%|*}"; p="${pair#*|}"
  body="$(ns_body "$SECTIONS_MD" "$sec")"
  assert_contains "HARNESS-102 AC-8: story-authoring's sections.md ## $sec names the entry head \`$p-<n>\`" "$p-<n>" "$body"
  assert_contains "HARNESS-102 AC-8: story-authoring's sections.md ## $sec shows the record line \`**Adjudicated $p-<n>:**\`" "**Adjudicated $p-<n>:**" "$body"
  assert_contains "HARNESS-102 AC-8: story-authoring's sections.md ## $sec says a \`fable\` dispatch writes the judgement" "fable" "$body"
done
# story-authoring/SKILL.md: the paragraph that opens "If the Test Developer
# reports that a criterion's metric cannot detect" ends today "after the
# orchestrator has reproduced the finding independently, on its own inputs".
# Read as one paragraph, whitespace collapsed, so a reflow cannot hide the old
# words or lose the new ones.
sa_par="$(awk '/^If the Test Developer reports that a criterion/ { on = 1 } on && /^[[:space:]]*$/ { exit } on { print }' "$AUTHORING_MD" | tr -s ' \t\n' '   ')"
assert_contains "HARNESS-102 AC-8: story-authoring's SKILL.md still has the paragraph that opens \"If the Test Developer reports that a criterion\"" \
  "If the Test Developer reports that a criterion" "$sa_par"
assert_not_contains "HARNESS-102 AC-8: story-authoring's SKILL.md no longer says the orchestrator reproduces the finding itself" \
  "after the orchestrator has reproduced the finding independently, on its own inputs" "$sa_par"
assert_contains "HARNESS-102 AC-8: story-authoring's SKILL.md says the finding is adjudicated by a \`fable\` dispatch" "fable" "$sa_par"
assert_contains "HARNESS-102 AC-8: story-authoring's SKILL.md names the ADJUDICATE row" "ADJUDICATE" "$sa_par"

# ---------------------------------------------------------------------------
describe "HARNESS-142 AC-2: the Model guidance comment says the record under Resolved is kept"

# Since HARNESS-139, `plan.sh write` replaces the plan ABOVE `**Resolved:**`
# and keeps the lines UNDER it; the template still said the write "replaces
# the section". Story C-4: one value, four counts. The first three are whole
# lines, anchored and with their five-space indent, so a reflowed or
# half-written sentence does not count; the fourth is the old wording's
# absence, which rides with three counts only the new text satisfies. Not
# `rather than appending`: the template splits those words across two lines,
# so no line holds them and that count is 0 before and after.
h142_l1='     again after amending the contract: the plan above `**Resolved:**` is'
h142_l2='     replaced on every run, and the lines under `**Resolved:**` are kept.'
h142_l3='     What you add BY HAND is the other half, and it goes UNDER `**Resolved:**`,'
assert_eq "HARNESS-142 AC-2: a new story's Model guidance comment says the plan above Resolved is replaced, the lines under it kept, hand-written lines go under it - and no line says the write replaces the section" \
  "1/1/1/0" "$(grep -cxF -- "$h142_l1" "$STORY" || true)/$(grep -cxF -- "$h142_l2" "$STORY" || true)/$(grep -cxF -- "$h142_l3" "$STORY" || true)/$(grep -cF -- 'it replaces the section' "$STORY" || true)"

# ---------------------------------------------------------------------------
describe "HARNESS-175 AC-5: an author is told how to head a deferred verification, and that each is judged by itself"

# check-boundaries.sh judges each `**DV-<n>` entry by itself, so a result under
# the wrong heading is refused. The template comment and sections.md are the two
# places an author reads before writing an entry. Story C-5's two texts, each
# as one needle over the section with its whitespace collapsed. The two heading
# spellings are in backticks: without them Markdown drops the `<n>` as a tag.
h175_head='Head each entry with a line that begins `**DV-<n>` (or `- **DV-<n>`), and paste its result inside that entry, or below a later line that begins the same way. check-boundaries.sh judges each entry by itself: an owner, a result or a waiver under another entry'"'"'s heading, or above the first one, counts for nothing.'
h175_wait='An entry owned by REVIEW may wait for the open pull request: it is noted, not refused, while the story is at REVIEW, and refused once the story is DONE.'
for f in "$STORY" "$SECTIONS_MD"; do
  if [ "$f" = "$STORY" ]; then where="a new story's comment"; else where="story-authoring's sections.md"; fi
  body="$(ns_body "$f" "Deferred verifications")"
  assert_contains "HARNESS-175 AC-5: $where says how to head an entry and where its result goes" "$h175_head" "$body"
  assert_contains "HARNESS-175 AC-5: $where says an entry owned by REVIEW may wait for the pull request" "$h175_wait" "$body"
done

summary "new-story"
