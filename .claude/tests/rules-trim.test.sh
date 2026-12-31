#!/usr/bin/env bash
# rules.md keeps every rule and moves its worked cases out (HARNESS-087).
#
# rules.md is imported into every turn by CLAUDE.md, so every line of it is
# paid for on every turn. The worked cases - the anecdotes that are the
# evidence for a rule, not the rule - move to
# .claude/skills/tdd-cycle/reference/cases.md, which is loaded by the phase it
# is about, and the rule that cited each one points at it by path.
#
# The sites are prose, so nothing executes them: the shape `tdd-cycle` calls
# "code no machine you have can execute: grep for the shape". It pins that the
# rules are PRESENT (by their opening lines, read out of the file - C-1), that
# the cases MOVED (by needle - C-2), and that the line count is under the cap
# (a number settled by decision - C-5). It cannot pin that a reflowed rule kept
# every sentence; the reviewer judges that half (C-1).
#
# `rules_trim_problems <root>` prints one line per violation, in the story's
# C-4 shapes, and is silent on a compliant tree. It runs over REPO_ROOT, which
# is what is red until GREEN moves the text, and over fixtures built compliant
# by construction with one site regressed at a time, where it must print
# exactly the one line naming that site. The fixtures are what make the
# real-tree assertions mean anything. DV-1 in the story is the same probe
# against a REAL line of rules.md, owned by GATES.
#
# Pure bash over the files (mapfile, whole-line and prefix compares, as
# reporting.test.sh does): no fork per check.
#
# Matching semantics, each pinned by a control below:
#   - a heading or table header is a WHOLE line; every other C-1 entry is a
#     PREFIX at column 0 (an indented copy does not count);
#   - "still carries" is judged over rules.md JOINED (each line trimmed, joined
#     with one space), so a needle reflowed across two lines is still seen;
#   - "present in cases.md" is judged PER LINE, and only after a line starting
#     `## ` outside a ``` fence (a `### ` heading does not count);
#   - a `# ` section runs to the next column-0 `# ` line outside a ``` fence;
#     its pointer is the fixed string `reference/cases.md` anywhere in it. A
#     section whose heading is missing is reported once, as the missing
#     heading, not again as a missing pointer;
#   - SKILL.md's entry is a line beginning "- `reference/cases.md`" inside its
#     `## Details` section (to the next `## ` line), the shape of the three
#     entries already there.
#
# HARNESS-092: every pointer NAMES a heading. The fixed string above says a
# section points at cases.md; it never read WHICH case, so a renamed heading
# or a mistyped pointer resolved to nothing and nothing said so.
#   - a pointer is read from rules.md JOINED (the same J as "still carries"):
#     each occurrence of "`reference/cases.md`, \"" opens one, and its text
#     runs to the first `")` after it, exclusive. Inner `"` and `$` are
#     ordinary characters of the text; the terminator is two characters
#     because no heading contains `")`. An opener with no `")` after it ends
#     the scan (nothing on the real tree is shaped so; AC-6 would see it);
#   - a pointer written in any other shape is not a pointer to this check
#     (story C-4: the syntax is not changed, and that is accepted);
#   - a text RESOLVES when some line of cases.md outside a ``` fence is exactly
#     `## ` and the text: a whole-line compare, so a prefix, a suffix and a
#     case difference all fail. A failing pointer is reported once per
#     occurrence, after the rules.md lines and before the cases.md ones;
#   - POINTERS below is the settled list of the real tree (story C-1), and the
#     real-tree extraction must equal it, so the "resolves" assertion cannot
#     pass by finding nothing. Pure bash string ops over J, no grep or sed.
#
# HARNESS-153: every always-loaded rule has an id, its consumers and a home.
# The corpus (.claude/tests/rules-corpus.txt) is every paragraph unit of
# CLAUDE.md and .claude/harness/rules.md at 7591d0f, one per line under a
# stable unit id; the registry (.claude/tests/rules-map.conf) gives each rule
# its consumers and homes. `rules_map_problems <root> [<reading>]` prints one
# line per violation and is silent on a compliant tree:
#   - nothing lost: every unit is in a home its rule declares (or a `changed`
#     row's needle is);
#   - nothing unreachable: for every consumer, one declared home that delivers
#     to it holds every unit of the rule; a pointer home is named by a line of
#     the always-loaded text;
#   - the registry is closed (known tokens, one row per rule) and its `rule`
#     rows equal RULE_ROWS below, so a consumer dropped is an edit in two files;
#     its other rows equal OTHER_ROWS, so a `changed` row added is one too.
# It reads CLAUDE.md, rules.md, the agent files, and a part of
# .claude/harness/procedure.md by asking scripts/procedure.sh in a scratch root
# with a stub story (story Contract C-5): it re-implements no marker. On a
# bootstrapped or adopted tree CLAUDE.md is the project's own and is not read
# (C-6, "The reading"). At most ten processes per call, whatever the corpus
# holds (AC-6, counted with _spawns.sh). The suite no longer declares CLAUDE.md
# fixture-only: it reads it.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/_spawns.sh"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# --- the settled values (story Contract: read out, not re-derived) -----------

# AC-1 / C-5. Settled by decision, not measured: rules.md was 399 lines on
# 2026-10-31 (release 101), and still 399 on 2026-11-03 (release 105). The
# planner's estimate of 280 was wrong: GREEN measured 369 on 2026-11-03 with
# every C-2 case moved, and the user set 370 (Amendments, A-1). Raising it
# later is this one line.
#
# HARNESS-155 (PO-4, decided by the user 2026-12-16): 285. Five rules moved
# out to the role and phase that act on them, and C-2 of that story gives 276
# lines. Lowered, never raised, by that story.
CAP=285

RULES=".claude/harness/rules.md"
CASES=".claude/skills/tdd-cycle/reference/cases.md"
SKILL=".claude/skills/tdd-cycle/SKILL.md"
POINTER='reference/cases.md'
SKILL_ENTRY='- `reference/cases.md`'
DETAILS='## Details'

# C-1, whole lines: the six headings and the two table header lines.
WHOLE='# Path ownership
# The model each agent runs on
# Phase permissions
# Non-negotiables
# Mutation work per story
# Reporting to the user
| Agent | Writes | Never writes |
| Phase | May write | Meaning |'

# C-1, line prefixes at column 0. Each was read out of rules.md at release 105
# and begins exactly one line of it there.
#
# HARNESS-155 (story C-4): 26 of the 32 stay here. The other six moved with
# their rules and are read at column 0 of every home the registry gives the
# rule, H155_HOME_PREFIXES below: 26 + 5 + 1 + 2 = 34 checks for 32 lines.
PREFIXES='**The bootstrap exception.**
**`.gitignore` has no single owner.**
**Portability.**
**A gate failure whose only legal fix is a write the current phase forbids is a
- **That is a property of the assertion, not of the phase or the run.**
- **An assertion'"'"'s needle is part of the assertion, and a needle that cannot
- **A rule is probed against the tree it judges, not only against fixtures you
- **Narrowing an input domain can be correct; loosening a comparison is always a
- **Required per story.**
- **How a mutation runs.**
- **Not per story.**
- **Lead with the outcome.**
- **One next action, last.**
- **Plain words.**
- **Working notes stay in the story.**
- **Evidence, not a diagnosis.**
- **Five items, then offer the rest.**
- **Agent-to-agent artefacts are exempt.**
- A test that has never been observed to fail is not a test.
- A gate that has never been observed to fail is not a gate.
- Do not weaken an assertion, add a `skip`, widen a tolerance, or delete a
- Acceptance criteria are frozen once a story leaves PLANNED, for the same
- `## Gate results` is written by `scripts/gates.sh`, never by hand.
- `depends_on` and `branch` in a story'"'"'s frontmatter are enforced by
- Do not commit `.claude/state/**`.
- Agentic scaffolding (`.claude/`, `docs/`, `scripts/`, `.github/`) never ships'

# C-2, the case needles. Each occurs exactly once in rules.md at release 105.
NEEDLES='four private copies in one project drifted apart
compared "the default model" against a stronger one
"a lockfile is permitted unchecked"
IMPLAUSIBLE: sed -i option
ci-local: 15 passed, 0 failed
`check-grep-count.sh` was probed with
read a here-string as a heredoc opener
written into `lib.sh` in release 38
keeping `-0` out of the coordinate generator
on HARNESS-014 the
The backup path is explicit rather than `$TMPDIR`'

# AC-3: the sections a case moved out of, and the budget section.
#
# HARNESS-155 (PO-5, story C-4): two. `Path ownership`'s only pointer was in
# ru.classify and the model section's only one in ru.models; both left
# rules.md with their rule, and are read in its homes (H155_HOME_POINTERS).
POINTED='Non-negotiables
Mutation work per story'

# HARNESS-092 C-1: the eight pointer texts of rules.md, in file order, read out
# of it at release 113 (lines 67-68, 101, 208, 226-227, 246-247, 269-270,
# 299-300, 308). 4 and 5 name one heading twice.
OPEN='`reference/cases.md`, "'
CLOSE='")'
POINTERS='Four private copies of "a source module"
"The default model" against itself
Four needles that could not fail
Three guards green over a tree they could not see
Three guards green over a tree they could not see
Negative zero: narrow the generator, not the comparison
A backup that went to an unset $TMPDIR
HARNESS-014: eighteen mutations, no defect'

# --- HARNESS-155 (story C-4, AC-3, AC-5): where the moved text is read --------
# Five rules left rules.md for the homes the registry gives them (C-1). Their
# opening lines and their case pointers are read there, a `procedure:` home as
# the whole of procedure.md (which part holds it is rules_map_problems'
# question). A line about a home begins with the home's path.
H155_TD=".claude/agents/test-developer.md"
H155_PO=".claude/agents/lead-po.md"
H155_PM=".claude/harness/procedure.md"
# The homes, in the order their lines are reported.
H155_HOMES="$H155_TD $H155_PO $H155_PM"
# `<home>|<opening line>`: the six moved openers, in every home of their rule.
H155_HOME_PREFIXES='.claude/agents/test-developer.md|**A test that needs this answer asks for it; it does not reimplement it.**
.claude/agents/test-developer.md|**RED may declare a test dependency, and only a test dependency.**
.claude/agents/test-developer.md|- **Lockfiles are permitted unchecked.**
.claude/agents/test-developer.md|- **Some ecosystems have no in-file split at all**
.claude/agents/test-developer.md|**When RED needs something the manifest cannot carry, it stops and says so.**
.claude/agents/lead-po.md|**The per-phase plan is `.claude/harness/models.conf`, not a judgement made
.claude/harness/procedure.md|**When RED needs something the manifest cannot carry, it stops and says so.**
.claude/harness/procedure.md|**The per-phase plan is `.claude/harness/models.conf`, not a judgement made'
# PO-5: the six pointer texts rules.md keeps, in file order - the last six of
# POINTERS - and `<home>|<text>` for the two that left with their rules.
H155_RU_POINTERS='Four needles that could not fail
Three guards green over a tree they could not see
Three guards green over a tree they could not see
Negative zero: narrow the generator, not the comparison
A backup that went to an unset $TMPDIR
HARNESS-014: eighteen mutations, no defect'
H155_HOME_POINTERS='.claude/agents/test-developer.md|Four private copies of "a source module"
.claude/agents/lead-po.md|"The default model" against itself
.claude/harness/procedure.md|"The default model" against itself'

# --- reading -----------------------------------------------------------------

# load <file>   LN := the file's lines, a trailing CR dropped from each; empty
# when the file does not exist.
load() {
  local i
  LN=()
  [ -f "$1" ] || return 0
  mapfile -t LN < "$1"
  for i in "${!LN[@]}"; do LN[i]="${LN[i]%$'\r'}"; done
}

# has <needle> <text>   Fixed-string containment; nothing in the needle is a
# glob.
has() {
  case "$2" in *"$1"*) return 0 ;; esac
  return 1
}

# is_fence <line>   Its first non-blank characters are three backticks.
is_fence() {
  local t="${1#"${1%%[![:space:]]*}"}" tick='```'
  [ "${t:0:3}" = "$tick" ]
}

# whole_count <line>   N := how many lines of LN are exactly <line>.
whole_count() {
  local l
  N=0
  for l in "${LN[@]}"; do [ "$l" = "$1" ] && N=$((N + 1)); done
  return 0
}

# prefix_count <prefix>   N := how many lines of LN begin with <prefix>, at
# column 0.
prefix_count() {
  local l
  N=0
  for l in "${LN[@]}"; do [ "${l:0:${#1}}" = "$1" ] && N=$((N + 1)); done
  return 0
}

# joined   J := LN, each line trimmed of leading and trailing white space,
# joined with one space.
joined() {
  local l t
  J=""
  for l in "${LN[@]}"; do
    t="${l#"${l%%[![:space:]]*}"}"
    t="${t%"${t##*[![:space:]]}"}"
    J="$J $t"
  done
}

# h1_section <heading>   R := from the line of LN exactly <heading> up to, not
# including, the next column-0 line starting `# ` outside a ``` fence, or EOF.
h1_section() {
  local l on=0 fence=0
  R=""
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "$l" = "$1" ] && { on=1; R="$l"; }
      continue
    fi
    if is_fence "$l"; then fence=$((1 - fence)); R="$R"$'\n'"$l"; continue; fi
    if [ "$fence" = 0 ] && [ "${l:0:2}" = "# " ]; then break; fi
    R="$R"$'\n'"$l"
  done
  return 0
}

# h2_section <heading>   R := from the line of LN exactly <heading> up to, not
# including, the next line starting `## `.
h2_section() {
  local l on=0
  R=""
  for l in "${LN[@]}"; do
    if [ "$on" = 0 ]; then
      [ "$l" = "$1" ] && { on=1; R="$l"; }
      continue
    fi
    [ "${l:0:3}" = "## " ] && break
    R="$R"$'\n'"$l"
  done
  return 0
}

# placed <needle>   S := where <needle> stands in LN: `under` when some line
# holding it follows a `## ` line outside a ``` fence, `above` when it occurs
# only before any such line, `missing` when no line holds it.
placed() {
  local l h2=0 fence=0
  S=missing
  for l in "${LN[@]}"; do
    if is_fence "$l"; then fence=$((1 - fence)); fi
    if [ "$fence" = 0 ] && [ "${l:0:3}" = "## " ]; then h2=1; fi
    if has "$1" "$l"; then
      if [ "$h2" = 1 ]; then S=under; return 0; fi
      S=above
    fi
  done
  return 0
}

# pointer_texts   P := the pointer texts of J, in order (HARNESS-092 C-1).
pointer_texts() {
  local rest="$J"
  P=()
  while has "$OPEN" "$rest"; do
    rest="${rest#*"$OPEN"}"
    has "$CLOSE" "$rest" || break
    P+=("${rest%%'")'*}")
    rest="${rest#*'")'}"
  done
  return 0
}

# h2_headings   H := the text after `## ` of every line of LN that starts `## `
# outside a ``` fence (the toggle `placed` uses).
h2_headings() {
  local l fence=0
  H=()
  for l in "${LN[@]}"; do
    if is_fence "$l"; then fence=$((1 - fence)); fi
    if [ "$fence" = 0 ] && [ "${l:0:3}" = "## " ]; then H+=("${l:3}"); fi
  done
  return 0
}

# resolves <text>   Some entry of H is exactly <text>.
resolves() {
  local h
  for h in "${H[@]}"; do [ "$h" = "$1" ] && return 0; done
  return 1
}

# pointer_list <root>   The pointer texts of <root>'s rules.md, one per line.
pointer_list() { pointer_list_file "$1/$RULES"; }

# pointer_list_file <file>   The pointer texts of any file, one per line
# (HARNESS-155: a home of a moved rule is read the way rules.md is).
pointer_list_file() {
  local p out=""
  load "$1"; joined; pointer_texts
  for p in "${P[@]}"; do out="$out${out:+$'\n'}$p"; done
  printf '%s' "$out"
}

# --- the guard ---------------------------------------------------------------

# rules_trim_problems <root>   One line per violation, in the C-4 shapes;
# silent when the tree under <root> is compliant. Always returns 0: the output
# is the verdict, so a caller compares it against the empty string.
rules_trim_problems() {
  local root="$1" line needle sec
  # AC-1, AC-2, AC-3 (rules.md half)
  load "$root/$RULES"
  [ "${#LN[@]}" -gt "$CAP" ] && printf 'rules.md: %d lines, the cap is %d\n' "${#LN[@]}" "$CAP"
  while IFS= read -r line; do
    whole_count "$line"
    [ "$N" -ge 1 ] || printf 'rules.md: missing line "%s"\n' "$line"
  done <<LIST
$WHOLE
LIST
  while IFS= read -r line; do
    prefix_count "$line"
    [ "$N" -ge 1 ] || printf 'rules.md: missing line "%s"\n' "$line"
  done <<LIST
$PREFIXES
LIST
  joined
  while IFS= read -r needle; do
    has "$needle" "$J" && printf 'rules.md: still carries "%s"\n' "$needle"
  done <<LIST
$NEEDLES
LIST
  while IFS= read -r sec; do
    whole_count "# $sec"
    [ "$N" -ge 1 ] || continue           # reported above as a missing line
    h1_section "# $sec"
    has "$POINTER" "$R" || printf 'rules.md: %s does not point at %s\n' "$sec" "$POINTER"
  done <<LIST
$POINTED
LIST
  # HARNESS-092: every pointer's text is a ## heading of cases.md
  pointer_texts
  load "$root/$CASES"
  h2_headings
  local p
  for p in "${P[@]}"; do
    resolves "$p" || printf 'rules.md: points at "%s", not a ## heading of cases.md\n' "$p"
  done

  # HARNESS-155 (C-4): the homes of the moved rules, in H155_HOMES' order.
  # Each opener of H155_HOME_PREFIXES at column 0 of its home; every pointer
  # in a home resolves, as rules.md's do. A missing home reads as empty, so
  # each of its openers is reported. H (cases.md's headings) is still set.
  local h hp
  for h in $H155_HOMES; do
    load "$root/$h"
    while IFS= read -r line; do
      hp="${line%%|*}"
      [ "$hp" = "$h" ] || continue
      prefix_count "${line#*|}"
      [ "$N" -ge 1 ] || printf '%s: missing line "%s"\n' "$h" "${line#*|}"
    done <<LIST
$H155_HOME_PREFIXES
LIST
    joined; pointer_texts
    for p in "${P[@]}"; do
      resolves "$p" || printf '%s: points at "%s", not a ## heading of cases.md\n' "$h" "$p"
    done
  done

  # AC-3 (cases.md half)
  load "$root/$CASES"
  while IFS= read -r needle; do
    placed "$needle"
    case "$S" in
      missing) printf 'cases.md: missing "%s"\n' "$needle" ;;
      above)   printf 'cases.md: "%s" is not under a ## heading\n' "$needle" ;;
    esac
  done <<LIST
$NEEDLES
LIST

  # AC-4
  load "$root/$SKILL"
  h2_section "$DETAILS"
  local found=0
  while IFS= read -r line; do
    [ "${line:0:${#SKILL_ENTRY}}" = "$SKILL_ENTRY" ] && found=1
  done <<REGION
$R
REGION
  [ "$found" = 1 ] || printf 'SKILL.md: does not list %s\n' "$POINTER"
  return 0
}

# only <prefix> <text>   The lines of <text> beginning <prefix>.
only() {
  local l out=""
  while IFS= read -r l; do
    [ "${l:0:${#1}}" = "$1" ] && out="$out${out:+$'\n'}$l"
  done <<TEXT
$2
TEXT
  printf '%s' "$out"
}

# count_lines <text>   How many non-empty lines.
count_lines() {
  local l n=0
  while IFS= read -r l; do [ -n "$l" ] && n=$((n + 1)); done <<TEXT
$1
TEXT
  printf '%d' "$n"
}

# --- a compliant fixture, by construction ------------------------------------
# Minimal files that satisfy every rule above, written out literally rather
# than generated from the lists, so a typo in a list makes the compliant
# fixture report it. Their wording is nobody's contract: GREEN writes the real
# files. Built, not copied: in RED the real tree is what is not compliant.
#
# Deliberate shapes, each pinning a region rule:
#   - `# Non-negotiables` holds a ``` fence with a `# ` shell comment BEFORE its
#     pointers: the section ends at the next heading, not at the comment
#     (HARNESS-155: it was `# Path ownership`, which is no longer a pointed
#     section; that one keeps its fence too);
#   - the needles in cases.md sit under `## ` headings, after a preamble that
#     names none of them, with a fence holding a `## ` comment in one section.
#
# HARNESS-155: the six moved openers stand in the three homes, not in
# rules.md. The fixture's rules.md keeps all six pointers in its prose, so the
# HARNESS-092 extraction cases below run on it unchanged; the homes carry no
# pointer, and the cases that need one add it.
compliant_fixture() { # <dir>
  local d="$1"
  mkdir -p "$d/.claude/harness" "$d/.claude/skills/tdd-cycle/reference" "$d/.claude/agents"
  cat > "$d/$H155_TD" <<'EOF'
# Test Developer

**A test that needs this answer asks for it; it does not reimplement it.**
Ask classify.sh.

**RED may declare a test dependency, and only a test dependency.** Dev block.

- **Lockfiles are permitted unchecked.** No split to read.
- **Some ecosystems have no in-file split at all** - go.mod.

**When RED needs something the manifest cannot carry, it stops and says so.**
EOF
  cat > "$d/$H155_PO" <<'EOF'
# Lead PO

**The per-phase plan is `.claude/harness/models.conf`, not a judgement made
fresh each story.** Record what each dispatch resolved to.
EOF
  cat > "$d/$H155_PM" <<'EOF'
**RED → GREEN.** Check the handoff.

**When RED needs something the manifest cannot carry, it stops and says so.**

Rules for you as orchestrator:

**The per-phase plan is `.claude/harness/models.conf`, not a judgement made
fresh each story.**

Finish by reporting.
EOF
  cat > "$d/$RULES" <<'EOF'
# Path ownership

| Agent | Writes | Never writes |
|---|---|---|
| **Lead PO** | docs | source |

**The bootstrap exception.** A bootstrap story writes everything.

**`.gitignore` has no single owner.** Whoever adds a tool.

**Portability.** Bash, awk and coreutils.

```bash
# a shell comment inside a fence, not a heading
bash scripts/classify.sh --list source src
```

Ask classify.sh (the case: `tdd-cycle`, `reference/cases.md`, "Four private
copies of "a source module"").

# The model each agent runs on

Record what each dispatch resolved to (the case:
`tdd-cycle`, `reference/cases.md`, ""The default model" against itself").

# Phase permissions

| Phase | May write | Meaning |
|---|---|---|
| `RED` | test | failing tests only |

Manifests take a dev block
(the case: `reference/cases.md`, ""The default model" against itself").

**A gate failure whose only legal fix is a write the current phase forbids is a
return to RED.**

# Non-negotiables

- A test that has never been observed to fail is not a test.

```bash
# a shell comment inside a fence, not a heading
```

- **That is a property of the assertion, not of the phase or the run.** Earn it.
- A gate that has never been observed to fail is not a gate.
- **An assertion's needle is part of the assertion, and a needle that cannot
  fail is a test that cannot fail.** Anchor it (the case: `tdd-cycle`,
  `reference/cases.md`, "Four needles that could not fail").
- **A rule is probed against the tree it judges, not only against fixtures you
  wrote.** Mutate a real line.
- Do not weaken an assertion, add a `skip`, widen a tolerance, or delete a
  case to reach green.
- **Narrowing an input domain can be correct; loosening a comparison is always a
  weakening.** Name the design clause.
- Acceptance criteria are frozen once a story leaves PLANNED, for the same
  reason tests are frozen.
- `## Gate results` is written by `scripts/gates.sh`, never by hand.
- `depends_on` and `branch` in a story's frontmatter are enforced by
  `phase.sh set`.
- Do not commit `.claude/state/**`. A `.bak` means a failed restore (the
  case: `tdd-cycle`, `reference/cases.md`,
  "A backup that went to an unset $TMPDIR").
- Agentic scaffolding (`.claude/`, `docs/`, `scripts/`, `.github/`) never ships
  in a production image.

# Mutation work per story

The budget (the case: `tdd-cycle`, `reference/cases.md`, "HARNESS-014: eighteen mutations, no defect").

- **Required per story.** One earning mutation.
- **How a mutation runs.** Through mutate.sh.
- **Not per story.** Exhaustive earning.

# Reporting to the user

- **Lead with the outcome.** What is now true.
- **One next action, last.** One thing.
- **Plain words.** Say it plainly.
- **Working notes stay in the story.** Not in chat.
- **Evidence, not a diagnosis.** Point at it.
- **Five items, then offer the rest.** About five.
- **Agent-to-agent artefacts are exempt.** Complete, not short.
EOF
  cat > "$d/$CASES" <<'EOF'
# Cases

The evidence behind rules in rules.md, moved here.

## Four private copies of "a source module"

Four private copies in one project... four private copies in one project drifted apart.

## "The default model" against itself

Two stories once
compared "the default model" against a stronger one, and neither could say.

## Four needles that could not fail

- `"a lockfile is permitted unchecked"` asserted an absence.
- `IMPLAUSIBLE: sed -i option` satisfied the needle.

```bash
## a fenced comment, not a heading
grep '^ci-local:'
```

- matched `ci-local: 15 passed, 0 failed` - the suite's line.

## Three guards green over a tree they could not see

- `check-grep-count.sh` was probed with one shape.
- `check-sigpipe.sh` read a here-string as a heredoc opener and went blind.
- The warning was written into `lib.sh` in release 38.

## Negative zero: narrow the generator, not the comparison

Fixed by keeping `-0` out of the coordinate generator.

## HARNESS-014: eighteen mutations, no defect

Nothing bounded it: on HARNESS-014 the mutation work was 18 mutations.

## A backup that went to an unset $TMPDIR

The backup path is explicit rather than `$TMPDIR` because that variable is unset.
EOF
  cat > "$d/$SKILL" <<'EOF'
# The RED to GREEN cycle

## Details

- `reference/red-phase.md` - choosing the test level
- `reference/cases.md` - the worked cases behind rules.md
- `reference/handoff.md` - what crosses the context boundary

## Why the lock exists

Because.
EOF
}

# HARNESS-092 C-3: the compliant fixture's six pointers, in file order. Each
# quotes a fixture heading whole: the first wraps at column 0, the fifth wraps
# twice and indented (its opener ends one line, the way rules.md 299-300
# does), the second and third name one heading twice, and three of them carry
# an inner `"` or a `$`.
FIX_POINTERS='Four private copies of "a source module"
"The default model" against itself
"The default model" against itself
Four needles that could not fail
A backup that went to an unset $TMPDIR
HARNESS-014: eighteen mutations, no defect'

# fresh_case <name>   A new compliant fixture; echoes its path.
fresh_case() { local d="$WORK/$1"; rm -rf "$d"; compliant_fixture "$d"; printf '%s' "$d"; }

# subst <file> <from> <to>   Replace every fixed-string occurrence, line by
# line. <to> may hold a newline, to split a line. No `sed -i` (GNU-only).
subst() {
  local l out=""
  load "$1"
  for l in "${LN[@]}"; do out="$out${l//"$2"/"$3"}"$'\n'; done
  printf '%s' "$out" > "$1"
}

# drop <file> <fixed>   Delete every line containing <fixed>.
drop() {
  local l out=""
  load "$1"
  for l in "${LN[@]}"; do has "$2" "$l" || out="$out$l"$'\n'; done
  printf '%s' "$out" > "$1"
}

# pad_to <file> <n>   Append filler lines until the file has exactly <n>.
pad_to() {
  local have
  load "$1"; have=${#LN[@]}
  while [ "$have" -lt "$2" ]; do printf 'filler\n' >> "$1"; have=$((have + 1)); done
}

# ---------------------------------------------------------------------------
describe "the pinned lists are the Contract's, whole"

n_whole="$(count_lines "$WHOLE")"; n_pref="$(count_lines "$PREFIXES")"
n_need="$(count_lines "$NEEDLES")"; n_ptr="$(count_lines "$POINTED")"; n_ptrs="$(count_lines "$H155_RU_POINTERS")"
n_hpref="$(count_lines "$H155_HOME_PREFIXES")"; n_hptrs="$(count_lines "$H155_HOME_POINTERS")"
# Distinct opening lines over rules.md's and the homes' lists, and distinct
# pointer texts the homes add to rules.md's: the moves split the lists, they
# drop no line of either (HARNESS-155 AC-3, AC-5).
n_open="$( { printf '%s\n' "$PREFIXES"; while IFS= read -r l; do printf '%s\n' "${l#*|}"; done <<<"$H155_HOME_PREFIXES"; } | awk 'NF && !s[$0]++ { n++ } END { print n + 0 }')"
n_allptr="$(( n_ptrs + $(while IFS= read -r l; do printf '%s\n' "${l#*|}"; done <<<"$H155_HOME_POINTERS" | awk 'NF && !s[$0]++ { n++ } END { print n + 0 }') ))"
assert_eq "C-1: 8 whole lines (6 headings, 2 table headers); HARNESS-155 C-4: 26 prefixes read in rules.md and 8 opener checks in the homes, 32 distinct opening lines in all; C-2: 11 needles; AC-3: 2 pointed sections; HARNESS-092 C-1, HARNESS-155 PO-5: 6 pointer texts in rules.md and 3 in the homes, 8 pointers in all" \
  "8 26 8 32 11 2 6 3 8" "$n_whole $n_pref $n_hpref $n_open $n_need $n_ptr $n_ptrs $n_hptrs $n_allptr"
assert_eq "HARNESS-155 PO-5: HARNESS-092's eight pointer texts are the two that left with their rules, in their old order, then the six rules.md keeps" \
  "$POINTERS" "$(while IFS= read -r l; do printf '%s\n' "${l#*|}"; done <<<"$H155_HOME_POINTERS" | awk '!s[$0]++')
$H155_RU_POINTERS"

# ---------------------------------------------------------------------------
describe "the real tree (red until GREEN moves the cases)"

OUT="$(rules_trim_problems "$REPO_ROOT")"
assert_eq "AC-1: rules.md is at most $CAP lines" \
  "" "$(while IFS= read -r l; do case "$l" in 'rules.md: '*' lines, the cap is '*) printf '%s\n' "$l" ;; esac; done <<< "$OUT")"
assert_eq "AC-2: rules.md keeps every C-1 heading, table header and rule opener" \
  "" "$(only 'rules.md: missing line ' "$OUT")"
assert_eq "AC-3: rules.md no longer carries any C-2 case needle" \
  "" "$(only 'rules.md: still carries ' "$OUT")"
assert_eq "AC-3: cases.md carries every C-2 case needle, each under a ## heading" \
  "" "$(only 'cases.md: ' "$OUT")"
assert_eq "AC-3: each of the two sections of rules.md a case left, and that kept its rule, points at reference/cases.md" \
  "" "$(while IFS= read -r l; do case "$l" in *' does not point at '*) printf '%s\n' "$l" ;; esac; done <<< "$OUT")"
assert_eq "AC-4: tdd-cycle's SKILL.md lists reference/cases.md under ## Details" \
  "" "$(only 'SKILL.md: ' "$OUT")"
assert_eq "HARNESS-092 AC-6, HARNESS-155 PO-5: the pointer texts of rules.md are the last six of C-1's eight, in file order" \
  "$H155_RU_POINTERS" "$(pointer_list "$REPO_ROOT")"
while IFS= read -r l; do
  assert_eq "HARNESS-155 AC-5: ${l%%|*} holds the pointer \"${l#*|}\" its moved rule carried, and no other" \
    "${l#*|}" "$(pointer_list_file "$REPO_ROOT/${l%%|*}")"
done <<<"$H155_HOME_POINTERS"
assert_eq "HARNESS-092 AC-1: every pointer in rules.md and in the homes of the moved rules names a ## heading of cases.md" \
  "" "$(while IFS= read -r l; do case "$l" in *': points at "'*'", not a ## heading of cases.md') printf '%s\n' "$l" ;; esac; done <<< "$OUT")"
assert_eq "HARNESS-155 AC-3: every moved rule's opening line is at column 0 of each home its rule moved to (8 checks; a procedure: home is read as procedure.md)" \
  "" "$(for h in $H155_HOMES; do only "$h: missing line " "$OUT"; printf '\n'; done | awk 'NF')"
assert_eq "rules_trim_problems over the real tree prints nothing: every rule kept, every case moved and pointed at" \
  "" "$OUT"

# ---------------------------------------------------------------------------
describe "the fixture: compliant by construction"

d="$(fresh_case compliant)"
assert_eq "the compliant fixture is silent (a fence holding a # comment inside a section, needles under ## headings after a preamble)" \
  "" "$(rules_trim_problems "$d")"
assert_eq "HARNESS-092 C-3: the compliant fixture's six pointers are extracted whole, in order, the wrapped ones joined by one space" \
  "$FIX_POINTERS" "$(pointer_list "$d")"

# ---------------------------------------------------------------------------
describe "AC-1  the cap"

d="$(fresh_case at-cap)"; pad_to "$d/$RULES" "$CAP"
assert_eq "a rules.md of exactly $CAP lines is within the cap" "" "$(rules_trim_problems "$d")"
d="$(fresh_case over-cap)"; pad_to "$d/$RULES" "$((CAP + 1))"
assert_eq "a rules.md one line over the cap is reported with its count" \
  "rules.md: $((CAP + 1)) lines, the cap is $CAP" "$(rules_trim_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-2  every rule opener stays, exactly"

d="$(fresh_case h-demoted)"; subst "$d/$RULES" '# Phase permissions' '## Phase permissions'
assert_eq "a heading demoted to ## is a missing heading" \
  'rules.md: missing line "# Phase permissions"' "$(rules_trim_problems "$d")"

d="$(fresh_case h-suffixed)"; subst "$d/$RULES" '# Non-negotiables' '# Non-negotiables, and more'
assert_eq "a heading is a whole line: a longer line beginning with it does not count, and its pointer is not reported twice" \
  'rules.md: missing line "# Non-negotiables"' "$(rules_trim_problems "$d")"

d="$(fresh_case bold)"; subst "$d/$RULES" '**Portability.**' '**Portable.**'
assert_eq "a reworded bold paragraph opener is reported, naming it" \
  'rules.md: missing line "**Portability.**"' "$(rules_trim_problems "$d")"

# HARNESS-155 (C-4): the per-phase-plan opener left rules.md with ru.models,
# so the control is made in the fixture's lead-po.md, one of its two homes.
d="$(fresh_case bold-rewrapped)"
subst "$d/$H155_PO" 'not a judgement made' 'not a'$'\n''judgement made'
assert_eq "a wrapped opener whose first line is broken differently is reported: GREEN keeps today's break" \
  '.claude/agents/lead-po.md: missing line "**The per-phase plan is `.claude/harness/models.conf`, not a judgement made"' \
  "$(rules_trim_problems "$d")"

d="$(fresh_case labelled-indented)"; subst "$d/$RULES" '- **Plain words.**' '  - **Plain words.**'
assert_eq "a labelled bullet opener is pinned at column 0: an indented copy does not count" \
  'rules.md: missing line "- **Plain words.**"' "$(rules_trim_problems "$d")"

d="$(fresh_case unlabelled)"; drop "$d/$RULES" '- Do not commit `.claude/state/**`.'
assert_eq "a deleted unlabelled bullet is reported, naming its first line" \
  'rules.md: missing line "- Do not commit `.claude/state/**`."' "$(rules_trim_problems "$d")"

d="$(fresh_case table)"; subst "$d/$RULES" '| Agent | Writes | Never writes |' '| Agent | Writes | Never writes | Notes |'
assert_eq "a table header is a whole line: a changed header is reported" \
  'rules.md: missing line "| Agent | Writes | Never writes |"' "$(rules_trim_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-3  every case moves to cases.md, under a heading, and is pointed at"

d="$(fresh_case still-carries)"
subst "$d/$RULES" '  weakening.** Name the design clause.' '  weakening.** IMPLAUSIBLE: sed -i option is the opposite.'
assert_eq "a rules.md still carrying one needle is reported with exactly one line" \
  'rules.md: still carries "IMPLAUSIBLE: sed -i option"' "$(rules_trim_problems "$d")"

d="$(fresh_case still-carries-wrapped)"
subst "$d/$RULES" '- **How a mutation runs.** Through mutate.sh.' '- **How a mutation runs.** As on HARNESS-014'$'\n''  the work was large.'
assert_eq "a needle reflowed across two lines of rules.md is still seen" \
  'rules.md: still carries "on HARNESS-014 the"' "$(rules_trim_problems "$d")"

d="$(fresh_case cases-missing-one)"; drop "$d/$CASES" 'keeping `-0` out of the coordinate generator'
assert_eq "a needle missing from cases.md is reported, naming it" \
  'cases.md: missing "keeping `-0` out of the coordinate generator"' "$(rules_trim_problems "$d")"

d="$(fresh_case cases-preamble)"
drop "$d/$CASES" 'The backup path is explicit rather than'
subst "$d/$CASES" 'The evidence behind rules in rules.md, moved here.' \
  'The evidence behind rules. The backup path is explicit rather than `$TMPDIR` here.'
assert_eq "a needle only in the preamble, before any ## heading, is reported as not under one" \
  'cases.md: "The backup path is explicit rather than `$TMPDIR`" is not under a ## heading' "$(rules_trim_problems "$d")"

d="$(fresh_case cases-h3)"
{ printf '# Cases\n\n### A sub-heading only\n\nfour private copies in one project drifted apart.\n\n'; cat "$d/$CASES"; } > "$WORK/cases-h3.md"
drop "$WORK/cases-h3.md" 'Four private copies in one project...'
cp "$WORK/cases-h3.md" "$d/$CASES"
assert_eq "a ### heading is not a ## heading" \
  'cases.md: "four private copies in one project drifted apart" is not under a ## heading' "$(rules_trim_problems "$d")"

d="$(fresh_case cases-fenced-h2)"
{ printf '# Cases\n\n```bash\n## a comment, not a heading\n```\n\nfour private copies in one project drifted apart.\n\n'; cat "$d/$CASES"; } > "$WORK/cases-f.md"
drop "$WORK/cases-f.md" 'Four private copies in one project...'
cp "$WORK/cases-f.md" "$d/$CASES"
assert_eq "a ## line inside a fence is not a heading" \
  'cases.md: "four private copies in one project drifted apart" is not under a ## heading' "$(rules_trim_problems "$d")"

d="$(fresh_case cases-absent)"; rm -f "$d/$CASES"
want=""
while IFS= read -r nd; do want="$want${want:+$'\n'}rules.md: points at \"$nd\", not a ## heading of cases.md"; done <<LIST
$FIX_POINTERS
LIST
while IFS= read -r nd; do want="$want${want:+$'\n'}cases.md: missing \"$nd\""; done <<LIST
$NEEDLES
LIST
assert_eq "with no cases.md, each of the fixture's 6 pointers is reported, then each of the 11 needles missing, in Contract order" \
  "$want" "$(rules_trim_problems "$d")"

# HARNESS-155 (C-4): the model section is no longer a pointed section (its
# pointer left with ru.models), so the pointer that moves is the budget's.
d="$(fresh_case pointer-moved)"
subst "$d/$RULES" 'The budget (the case: `tdd-cycle`, `reference/cases.md`, "HARNESS-014: eighteen mutations, no defect").' 'The budget (the case: `tdd-cycle`).'
subst "$d/$RULES" '- **Lead with the outcome.** What is now true.' \
  '- **Lead with the outcome.** What is now true (`reference/cases.md`).'
assert_eq "a section whose pointer moved to the next section is reported, naming the section" \
  'rules.md: Mutation work per story does not point at reference/cases.md' "$(rules_trim_problems "$d")"

d="$(fresh_case pointer-bare)"
subst "$d/$RULES" 'The budget (the case: `tdd-cycle`, `reference/cases.md`, "HARNESS-014: eighteen mutations, no defect").' 'The budget (the case: `cases.md`).'
assert_eq "a pointer that names cases.md without reference/ is not the path" \
  'rules.md: Mutation work per story does not point at reference/cases.md' "$(rules_trim_problems "$d")"

# ---------------------------------------------------------------------------
describe "AC-4  SKILL.md lists cases.md under ## Details"

d="$(fresh_case skill-elsewhere)"
drop "$d/$SKILL" '- `reference/cases.md`'
printf -- '- `reference/cases.md` - listed in the wrong section\n' >> "$d/$SKILL"
assert_eq "an entry outside ## Details does not count" \
  'SKILL.md: does not list reference/cases.md' "$(rules_trim_problems "$d")"

d="$(fresh_case skill-prose)"
subst "$d/$SKILL" '- `reference/cases.md` - the worked cases behind rules.md' 'See reference/cases.md for the cases.'
assert_eq "a mention in ## Details that is not a list entry does not count" \
  'SKILL.md: does not list reference/cases.md' "$(rules_trim_problems "$d")"

d="$(fresh_case skill-absent)"; rm -f "$d/$SKILL"
assert_eq "a missing SKILL.md is reported once" \
  'SKILL.md: does not list reference/cases.md' "$(rules_trim_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-092: every pointer names a heading. Each case is the compliant
# fixture with one site changed, one fault, and the whole report compared.

# pt <text>   The one line the guard prints for a pointer that does not resolve.
pt() { printf 'rules.md: points at "%s", not a ## heading of cases.md' "$1"; }

describe "HARNESS-092 AC-2  a pointer's text is exactly a ## heading"

d="$(fresh_case ptr-typo)"
subst "$d/$RULES" '"Four needles that could not fail")' '"Four needles that could not fial")'
assert_eq "AC-2: a mistyped pointer is reported as one line, quoting its text verbatim" \
  "$(pt 'Four needles that could not fial')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-prefix)"
subst "$d/$RULES" '"Four needles that could not fail")' '"Four needles")'
assert_eq "AC-2: a pointer quoting a strict prefix of a heading does not resolve" \
  "$(pt 'Four needles')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-suffix)"
subst "$d/$RULES" '"Four needles that could not fail")' '"needles that could not fail")'
assert_eq "AC-2: a pointer quoting a strict suffix of a heading does not resolve" \
  "$(pt 'needles that could not fail')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-case)"
subst "$d/$RULES" '"Four needles that could not fail")' '"four needles that could not fail")'
assert_eq "AC-2: a pointer differing from its heading in case only does not resolve" \
  "$(pt 'four needles that could not fail')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-twice)"
subst "$d/$RULES" '"The default model" against itself")' '"The default model" against itselves")'
assert_eq "AC-2: a failing text pointed at twice is reported once per occurrence" \
  "$(pt '"The default model" against itselves')"$'\n'"$(pt '"The default model" against itselves')" \
  "$(rules_trim_problems "$d")"

d="$(fresh_case heading-renamed)"
subst "$d/$CASES" '## Four needles that could not fail' '## Four needles that could not fall'
assert_eq "AC-2: a heading renamed in cases.md leaves its pointer reported, and the needles under it still placed" \
  "$(pt 'Four needles that could not fail')" "$(rules_trim_problems "$d")"

describe "HARNESS-092 AC-3  a wrapped pointer is read joined"

d="$(fresh_case ptr-unwrapped)"
drop "$d/$RULES" 'copies of "a source module"").'
subst "$d/$RULES" '`reference/cases.md`, "Four private' '`reference/cases.md`, "Four private copies of "a source module"").'
assert_eq "AC-3 control: the wrapped pointer's text on one line resolves too" \
  "" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-wrapped-indented)"
subst "$d/$RULES" 'copies of "a source module"").' '    copies of "a source module"").'
assert_eq "AC-3: a wrapped pointer whose second line is indented resolves: lines are trimmed before they are joined" \
  "" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-wrapped-bad)"
subst "$d/$RULES" 'copies of "a source module"").' 'copies of "a source modules"").'
assert_eq "AC-3: a wrapped pointer that does not resolve is one line, its text joined by a single space" \
  "$(pt 'Four private copies of "a source modules"')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-oneline-bad)"
drop "$d/$RULES" 'copies of "a source module"").'
subst "$d/$RULES" '`reference/cases.md`, "Four private' '`reference/cases.md`, "Four private copies of "a source modules"").'
assert_eq "AC-3 control: the same failing text on one line is reported identically" \
  "$(pt 'Four private copies of "a source modules"')" "$(rules_trim_problems "$d")"

describe "HARNESS-092 AC-4  inner quotes and \$ are part of the text"

d="$(fresh_case ptr-inner-open)"
subst "$d/$RULES" '`tdd-cycle`, `reference/cases.md`, ""The default model" against itself")' \
  '`tdd-cycle`, `reference/cases.md`, "The default model" against itself")'
assert_eq "AC-4 control: a pointer that drops the inner opening quote is reported with that exact text" \
  "$(pt 'The default model" against itself')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-inner-close)"
subst "$d/$RULES" 'copies of "a source module"").' 'copies of "a source module").'
assert_eq "AC-4 control: a pointer that drops the inner closing quote ends at the first \") and is reported" \
  "$(pt 'Four private copies of "a source module')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-dollar)"
subst "$d/$RULES" '"A backup that went to an unset $TMPDIR")' '"A backup that went to an unset TMPDIR")'
assert_eq "AC-4 control: the \$ is a character of the heading: a pointer without it does not resolve" \
  "$(pt 'A backup that went to an unset TMPDIR')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-other-var)"
subst "$d/$RULES" '"A backup that went to an unset $TMPDIR")' '"A backup that went to an unset $HOME")'
assert_eq "AC-4 control: a \$ in a pointer is never expanded: \$HOME is reported as written" \
  "$(pt 'A backup that went to an unset $HOME')" "$(rules_trim_problems "$d")"

describe "HARNESS-092 AC-5  a ## line inside a fence is not a heading"

d="$(fresh_case ptr-fenced)"
subst "$d/$RULES" '"Four needles that could not fail")' '"a fenced comment, not a heading")'
assert_eq "AC-5: a pointer naming a ## line inside a fence of cases.md is reported" \
  "$(pt 'a fenced comment, not a heading')" "$(rules_trim_problems "$d")"

d="$(fresh_case ptr-unfenced)"
subst "$d/$RULES" '"Four needles that could not fail")' '"a fenced comment, not a heading")'
subst "$d/$CASES" '```bash' ''
subst "$d/$CASES" '```' ''
assert_eq "AC-5 control: the same ## line with the fence removed resolves" \
  "" "$(rules_trim_problems "$d")"

describe "HARNESS-092 C-2  where the pointer lines stand in a report"

d="$(fresh_case ptr-order)"
subst "$d/$RULES" '  weakening.** Name the design clause.' '  weakening.** IMPLAUSIBLE: sed -i option is the opposite.'
subst "$d/$RULES" '"Four needles that could not fail")' '"Four needles")'
drop "$d/$CASES" 'keeping `-0` out of the coordinate generator'
assert_eq "C-2: a pointer line comes after the rules.md lines and before the cases.md ones" \
  'rules.md: still carries "IMPLAUSIBLE: sed -i option"'$'\n'"$(pt 'Four needles')"$'\n''cases.md: missing "keeping `-0` out of the coordinate generator"' \
  "$(rules_trim_problems "$d")"

# ---------------------------------------------------------------------------
# HARNESS-155 (story C-4, AC-3, AC-5): the openers and pointers of the moved
# rules are read in their homes. Each case is the compliant fixture with one
# site changed, and the whole report compared.
describe "HARNESS-155 AC-3, AC-5  a moved rule's opener and pointer are read in its homes"

# hm <home> <opener>   The one line the guard prints for an opener missing from
# a home.
hm() { printf '%s: missing line "%s"' "$1" "$2"; }
H155_RED_MAY='**RED may declare a test dependency, and only a test dependency.**'
H155_WHEN_RED='**When RED needs something the manifest cannot carry, it stops and says so.**'
H155_PLAN='**The per-phase plan is `.claude/harness/models.conf`, not a judgement made'

d="$(fresh_case h155-reworded)"; subst "$d/$H155_TD" "$H155_RED_MAY" '**RED may declare test dependencies only.**'
assert_eq "HARNESS-155 AC-3: an opener reworded in its home is reported once, with the home's path" \
  "$(hm "$H155_TD" "$H155_RED_MAY")" "$(rules_trim_problems "$d")"

d="$(fresh_case h155-one-of-two)"; drop "$d/$H155_PM" "$H155_WHEN_RED"
assert_eq "HARNESS-155 AC-3: an opener of a two-home rule missing from one home is reported for that home only" \
  "$(hm "$H155_PM" "$H155_WHEN_RED")" "$(rules_trim_problems "$d")"

d="$(fresh_case h155-indented)"; subst "$d/$H155_PO" "$H155_PLAN" "  $H155_PLAN"
assert_eq "HARNESS-155 AC-3: a home's opener is pinned at column 0: an indented copy does not count" \
  "$(hm "$H155_PO" "$H155_PLAN")" "$(rules_trim_problems "$d")"

d="$(fresh_case h155-left-behind)"; drop "$d/$H155_TD" '- **Lockfiles are permitted unchecked.**'
printf '%s\n' '- **Lockfiles are permitted unchecked.** Still here.' >> "$d/$RULES"
assert_eq "HARNESS-155 AC-3: an opener left in rules.md and not in its home is missing from the home: rules.md does not stand in for it" \
  "$(hm "$H155_TD" '- **Lockfiles are permitted unchecked.**')" "$(rules_trim_problems "$d")"

d="$(fresh_case h155-home-absent)"; rm -f "$d/$H155_TD"
assert_eq "HARNESS-155 AC-3: with no test-developer.md, each of its five openers is reported, in list order" \
  "$(while IFS= read -r l; do [ "${l%%|*}" = "$H155_TD" ] && { hm "$H155_TD" "${l#*|}"; printf '\n'; }; done <<<"$H155_HOME_PREFIXES" | awk 'NF')" \
  "$(rules_trim_problems "$d")"

d="$(fresh_case h155-ptr-ok)"
printf '\n%s\n%s\n' 'Ask it (the case: `tdd-cycle`, `reference/cases.md`, "Four private' 'copies of "a source module"").' >> "$d/$H155_TD"
assert_eq "HARNESS-155 AC-5: a wrapped pointer in a home that names a ## heading of cases.md is silent, and is extracted whole" \
  'silent | Four private copies of "a source module"' "$([ -z "$(rules_trim_problems "$d")" ] && printf silent) | $(pointer_list_file "$d/$H155_TD")"

d="$(fresh_case h155-ptr-bad)"
printf '\n%s\n' 'Record it (the case: `tdd-cycle`, `reference/cases.md`, ""The default modle" against itself").' >> "$d/$H155_PO"
assert_eq "HARNESS-155 AC-5: a pointer in a home that names no ## heading is reported once, with the home's path" \
  '.claude/agents/lead-po.md: points at ""The default modle" against itself", not a ## heading of cases.md' "$(rules_trim_problems "$d")"

d="$(fresh_case h155-order)"
subst "$d/$RULES" '**Portability.**' '**Portable.**'
drop "$d/$H155_PM" "$H155_PLAN"; subst "$d/$H155_PO" "$H155_PLAN" '**The plan.**'
subst "$d/$H155_TD" "$H155_RED_MAY" '**RED may.**'
printf '\n%s\n' 'See (`reference/cases.md`, "No such case").' >> "$d/$H155_TD"
drop "$d/$CASES" 'keeping `-0` out of the coordinate generator'
assert_eq "HARNESS-155 C-4: the home lines come after the rules.md lines and before cases.md's, homes in the order test-developer, lead-po, procedure, each its openers then its pointers" \
  'rules.md: missing line "**Portability.**"
'"$(hm "$H155_TD" "$H155_RED_MAY")"'
.claude/agents/test-developer.md: points at "No such case", not a ## heading of cases.md
'"$(hm "$H155_PO" "$H155_PLAN")"'
'"$(hm "$H155_PM" "$H155_PLAN")"'
cases.md: missing "keeping `-0` out of the coordinate generator"' "$(rules_trim_problems "$d")"

# ===========================================================================
# HARNESS-153. Every always-loaded rule has an id, its consumers and a home,
# and a check fails when one is lost or unreachable. The constants are the
# story's Contract (C-2, C-3, C-6), read out, not re-derived; every message is
# C-6's, compared as a whole line.
# ===========================================================================

RM_CORPUS=".claude/tests/rules-corpus.txt"
RM_MAP=".claude/tests/rules-map.conf"
RM_PROC_SH="scripts/procedure.sh"
RM_PROC_LIB=".claude/hooks/lib.sh"
RM_PROC_MD=".claude/harness/procedure.md"

# C-2: the corpus's unit count, cut by RED's own script from 7591d0f's
# CLAUDE.md (36) and rules.md (48, plus the seven sentence cuts: 55). A fixture
# assigns its own around the call.
#
# HARNESS-156 (story C-2, settled: read out): 23 more, the units of lead-po.md's
# `## Orchestrating` (18, one of which, cm.run.suites/1, was a unit already)
# and `## More than one worktree` (6) at 6751f37, cut by the same rule: 114.
RULES_MAP_UNITS=114

# C-3: the registry's `rule` rows, in rules_map_rows' shape and order. AC-5:
# the real registry must equal this, row for row.
RULE_ROWS='cm.intro | all | CLAUDE.md
cm.loop | all | CLAUDE.md
cm.law | all | CLAUDE.md
cm.phase-lock | all | CLAUDE.md
cm.two-stories | on-event:second-worktree | .claude/skills/parallel-stories/SKILL.md
cm.where | all | CLAUDE.md
cm.run | all | CLAUDE.md
cm.run.mutate | unclear | CLAUDE.md
cm.run.suites | orchestrator:GATES, role:test-developer, role:lead-po | procedure:GATES, .claude/agents/test-developer.md, .claude/agents/lead-po.md
cm.run.code-vs-commit | unclear | CLAUDE.md
cm.run.ci-local | unclear | CLAUDE.md
cm.run.fast | role:test-developer, role:feature-developer, orchestrator:RED, orchestrator:GREEN | .claude/agents/test-developer.md, .claude/agents/feature-developer.md, procedure:RED, procedure:GREEN
cm.run.queue | unclear | CLAUDE.md
cm.context | all | CLAUDE.md
cm.reporting | all | CLAUDE.md
ru.path-ownership | all | rules.md
ru.bootstrap | role:lead-po | .claude/agents/lead-po.md
ru.portability | unclear | rules.md
ru.classify | role:test-developer | .claude/agents/test-developer.md
ru.models.why | all | rules.md
ru.models | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW, role:lead-po | procedure:rules, .claude/agents/lead-po.md
ru.phase-permissions | all | rules.md
ru.red-manifest | role:test-developer | .claude/agents/test-developer.md
ru.red-manifest.stop | role:test-developer, orchestrator:RED | .claude/agents/test-developer.md, procedure:RED
ru.non-negotiables | all | rules.md
ru.history | reference | rules.md
ru.mutation-budget | unclear | rules.md
ru.reporting | all | rules.md
po.orch.dispatch | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW | procedure:rules
po.orch.lock | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW | procedure:rules
po.orch.close | orchestrator:REVIEW | procedure:REVIEW
po.orch.long-runs | orchestrator:GREEN, orchestrator:GATES | procedure:GREEN, procedure:GATES
po.orch.claim | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES | procedure:PLANNED, procedure:RED, procedure:GREEN, procedure:GATES
po.orch.adjudicate | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW | procedure:rules
po.orch.mutation | orchestrator:GATES | procedure:rules
po.orch.discovery | role:lead-po, orchestrator:GATES | .claude/agents/lead-po.md, procedure:GATES
po.orch.required-gates | role:lead-po, orchestrator:PLANNED | .claude/agents/lead-po.md, procedure:PLANNED
po.worktrees | on-event:second-worktree | .claude/skills/parallel-stories/SKILL.md'

# C-4: every row of the registry that is not a `rule` row, in
# rules_map_other_rows' shape and order. "The real registry has the 28 `rule`
# rows of C-3 and nothing else", so empty. A later story that adds a `changed`
# or `pointer` row adds it here too, in the same commit: a `changed` row with
# a one-word needle drops a paragraph, and without this it would be an edit in
# one file (diff review round 1, finding 1).
#
# HARNESS-154 (story C-1): three rows above moved their homes out of
# CLAUDE.md, and the one `pointer` row is cm.two-stories' trigger line.
# HARNESS-155 (story C-1): five more moved out of rules.md (ru.bootstrap,
# ru.classify, ru.models, ru.red-manifest, ru.red-manifest.stop), homes in
# C-1's order; no row was added here.
#
# HARNESS-156 (story C-2, C-3): po.worktrees' pointer row, then the fifteen
# `changed` rows, in the order written: where a procedure part already says
# a unit in its own words, or a sentence changed reader. Each needle is a
# claim the diff reviewer reads row by row (C-8); several hold a quote, so
# the rows are a quoted heredoc.
OTHER_ROWS="$(cat <<'ROWS'
pointer | cm.two-stories | .claude/skills/parallel-stories/SKILL.md | Before starting a second story in a second worktree, read `.claude/skills/parallel-stories/SKILL.md`.
pointer | po.worktrees | .claude/skills/parallel-stories/SKILL.md | Before starting a second story in a second worktree, read `.claude/skills/parallel-stories/SKILL.md`.
changed | po.orch.dispatch/4 | procedure:rules | - the story's `## Contract` (`Contract`) - module paths, exact signatures, the semantics behind each number, the accessible markup, the oracle partition, and the callers of any existing export whose signature changes. The PLANNED dispatch writes it before RED; RED may amend a block in place with a reason, and GREEN builds what the amended block says. See `story-authoring` | "You write it before RED" was said to a lead-po; the orchestrator reading the procedure does not write the contract, the PLANNED dispatch does. Every other word as it was
changed | po.orch.dispatch/7 | procedure:rules | Dispatch each one on the model `## Model guidance` plans for that phase, passed explicitly - it can differ from the agent's own `model:`: `lead-po` is declared `fable` and SCAFFOLD runs it on `opus`. | "you are declared `fable` and SCAFFOLD runs you on `opus`" was said to a lead-po (story C-3); the same fact, of the agent rather than the reader
changed | po.orch.dispatch/8 | procedure:rules | **Record the resolved model of every dispatch in the story**, by name, under `## Model guidance`, never the word "default": a subagent that was overridden is asked to say so, and you write down what actually ran. | the rest of the paragraph - an override can win and the orchestrator cannot see which did, and the case of "the default model" against itself - is ru.models' text in the same part; these are the two instructions it did not carry
changed | po.orch.lock/1 | procedure:rules | Change phase only with `bash scripts/phase.sh set | the part says it as its first rule, and "Keep the story file current as you go" beside it; the unit's other two sentences say that the procedure lives in procedure.md and that procedure.sh prints it, which inside the procedure is the text itself
changed | po.orch.long-runs/1 | procedure:GREEN | The full gate run is GREEN's closing run, `bash scripts/attest.sh -- bash scripts/gates.sh`, made by the GREEN dispatch; at GATES you run it again only when `bash scripts/attest.sh check -- bash scripts/gates.sh` is not `fresh` with `exit: 0` or the story's `## Gate results` shows no passing run on that tree - a record that is fresh and passing already judged the code GATES holds. | the unit's last sentence, which the part lacks; its steps 4 and 5 already run the full gates through attest.sh with run_in_background, check the record, ask run-status.sh about a run this session did not start, and send a failure to a feature-developer on the GATES row. The self-test half is the GATES part's
changed | po.orch.long-runs/1 | procedure:GATES | Run `bash scripts/attest.sh -- SELFTEST_JOBS=4 bash scripts/selftest.sh --changed` yourself, detached: the Bash tool's `run_in_background` with its longest timeout, so that a tool timeout cannot kill it. | step 2 runs the self-test this way, checks it with attest.sh check, asks run-status.sh once for a run it did not start, and routes a failure; check-boundaries.sh is step 5, run by you. The full gate run's half is the GREEN part's
changed | po.orch.claim/1 | procedure:PLANNED | When it returns, verify: read the test files it wrote, then run `bash scripts/attest.sh check -- <test command>` with the exact words it ran. | the RED dispatch's report is checked against the files and the record, not taken on its word
changed | po.orch.claim/2 | procedure:PLANNED | **Run the command yourself only when the answer is not `fresh`** (`stale`, `void` or `none`), directly rather than through `attest.sh` (you run only its `check`), and say in the story which it was. | fresh is read for exit:, last: and the log in the next sentence; stale, void or none is run directly
changed | po.orch.claim/1 | procedure:RED | When it returns, read the files it wrote, then `bash scripts/attest.sh check -- bash scripts/gates.sh`: `fresh`, `exit: 0` and the log's `All required gates passed` line; | the GREEN dispatch's report is checked against the files and the record, not taken on its word
changed | po.orch.claim/2 | procedure:RED | Run a command yourself, directly, only when its answer is not `fresh`, and say in the story which it was; a `fresh` record still has to show `exit: 0` and a passing verdict. | the same rule for the GREEN dispatch's runs
changed | po.orch.claim/1 | procedure:GREEN | When it exits, check your own run with `bash scripts/attest.sh check -- bash scripts/gates.sh`: require `fresh`, read `exit:` | at GREEN -> GATES the rungs are the record GREEN left and your own run, each checked with attest.sh check
changed | po.orch.claim/2 | procedure:GREEN | `bash scripts/attest.sh check -- bash scripts/gates.sh`. `fresh` with `exit: 0`, `All required gates passed` in the log it names, and the story's `## Gate results` showing `result: pass` with the `tree:` of the stamp's `TREE=`: the full run GREEN made judged the code GATES holds, and it stands. | step 4: GREEN's report of a full run is checked against its record, and run again (step 5) only when the record is not fresh
changed | po.orch.adjudicate/1 | procedure:rules | **A claim that the contract itself is wrong — an acceptance criterion, a threshold, a frozen test — is adjudicated by a fresh `lead-po` dispatch on the ADJUDICATE row of `models.conf`, not by you.** | the part's bullet says all of it and more: the brief, the reproduction on different inputs, upheld or rejected, the record, the rejected claim in ## Notes, the Route'd entry
changed | po.orch.mutation/1 | procedure:rules | **When the claim is "this suite discriminates", the check is a mutation you run.** | the part's bullet says all of it: one mutation from the table, the single-assertion catch, the count compared, ## Notes, and mutate.sh with its verified restore
changed | po.orch.required-gates/1 | procedure:PLANNED | if the only gate that exercises what the story builds is `optional` — a browser-driven `integration` suite, most often — put it in the story's `required_gates` now. | the PLANNED brief says it before the story leaves PLANNED, with the case of the gates going green over a story no required gate had touched
ROWS
)"

# HARNESS-154 C-5 (settled: read out): RULE_ROWS at fdaa67b with the home
# column cut, `<rule id> | <consumers>`. A move changes where a rule lives,
# never who acts on it (AC-2): this column is HARNESS-153's as merged (its
# C-3 as amended by return R-2), and the real registry must still say it.
RULE_CONSUMERS='cm.intro | all
cm.loop | all
cm.law | all
cm.phase-lock | all
cm.two-stories | on-event:second-worktree
cm.where | all
cm.run | all
cm.run.mutate | unclear
cm.run.suites | orchestrator:GATES, role:test-developer, role:lead-po
cm.run.code-vs-commit | unclear
cm.run.ci-local | unclear
cm.run.fast | role:test-developer, role:feature-developer, orchestrator:RED, orchestrator:GREEN
cm.run.queue | unclear
cm.context | all
cm.reporting | all
ru.path-ownership | all
ru.bootstrap | role:lead-po
ru.portability | unclear
ru.classify | role:test-developer
ru.models.why | all
ru.models | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW, role:lead-po
ru.phase-permissions | all
ru.red-manifest | role:test-developer
ru.red-manifest.stop | role:test-developer, orchestrator:RED
ru.non-negotiables | all
ru.history | reference
ru.mutation-budget | unclear
ru.reporting | all
po.orch.dispatch | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW
po.orch.lock | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW
po.orch.close | orchestrator:REVIEW
po.orch.long-runs | orchestrator:GREEN, orchestrator:GATES
po.orch.claim | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES
po.orch.adjudicate | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW
po.orch.mutation | orchestrator:GATES
po.orch.discovery | role:lead-po, orchestrator:GATES
po.orch.required-gates | role:lead-po, orchestrator:PLANNED
po.worktrees | on-event:second-worktree'

# HARNESS-154 AC-2: the four `unclear` rules of CLAUDE.md keep it as their
# only home, in rules_map_rows' shape and registry order.
UNCLEAR_CM_ROWS='cm.run.mutate | unclear | CLAUDE.md
cm.run.code-vs-commit | unclear | CLAUDE.md
cm.run.ci-local | unclear | CLAUDE.md
cm.run.queue | unclear | CLAUDE.md'

# C-3's Units column, per rule, in RULE_ROWS's order.
RULE_UNITS='cm.intro 2
cm.loop 2
cm.law 6
cm.phase-lock 2
cm.two-stories 12
cm.where 1
cm.run 3
cm.run.mutate 1
cm.run.suites 1
cm.run.code-vs-commit 1
cm.run.ci-local 1
cm.run.fast 1
cm.run.queue 1
cm.context 1
cm.reporting 1
ru.path-ownership 4
ru.bootstrap 1
ru.portability 1
ru.classify 6
ru.models.why 1
ru.models 3
ru.phase-permissions 3
ru.red-manifest 5
ru.red-manifest.stop 1
ru.non-negotiables 14
ru.history 3
ru.mutation-budget 5
ru.reporting 8
po.orch.dispatch 8
po.orch.lock 1
po.orch.close 1
po.orch.long-runs 1
po.orch.claim 2
po.orch.adjudicate 1
po.orch.mutation 1
po.orch.discovery 1
po.orch.required-gates 1
po.worktrees 6'

# C-2, C-3: the 114 unit ids (91, and HARNESS-156's 23 after them) of the real corpus, in file order (CLAUDE.md
# first). A rule's units need not be adjacent: cm.run/3, ru.bootstrap/1,
# ru.phase-permissions/3 and the three ru.history units sit between others.
RULES_MAP_IDS='cm.intro/1
cm.intro/2
cm.loop/1
cm.loop/2
cm.law/1
cm.law/2
cm.law/3
cm.law/4
cm.law/5
cm.law/6
cm.phase-lock/1
cm.phase-lock/2
cm.two-stories/1
cm.two-stories/2
cm.two-stories/3
cm.two-stories/4
cm.two-stories/5
cm.two-stories/6
cm.two-stories/7
cm.two-stories/8
cm.two-stories/9
cm.two-stories/10
cm.two-stories/11
cm.two-stories/12
cm.where/1
cm.run/1
cm.run/2
cm.run.mutate/1
cm.run.suites/1
cm.run.code-vs-commit/1
cm.run.ci-local/1
cm.run.fast/1
cm.run.queue/1
cm.run/3
cm.context/1
cm.reporting/1
ru.path-ownership/1
ru.path-ownership/2
ru.path-ownership/3
ru.bootstrap/1
ru.path-ownership/4
ru.portability/1
ru.classify/1
ru.classify/2
ru.classify/3
ru.classify/4
ru.classify/5
ru.classify/6
ru.models.why/1
ru.models/1
ru.models/2
ru.models/3
ru.phase-permissions/1
ru.phase-permissions/2
ru.red-manifest/1
ru.red-manifest/2
ru.red-manifest/3
ru.red-manifest/4
ru.red-manifest/5
ru.red-manifest.stop/1
ru.phase-permissions/3
ru.non-negotiables/1
ru.non-negotiables/2
ru.non-negotiables/3
ru.non-negotiables/4
ru.history/1
ru.non-negotiables/5
ru.non-negotiables/6
ru.history/2
ru.non-negotiables/7
ru.history/3
ru.non-negotiables/8
ru.non-negotiables/9
ru.non-negotiables/10
ru.non-negotiables/11
ru.non-negotiables/12
ru.non-negotiables/13
ru.non-negotiables/14
ru.mutation-budget/1
ru.mutation-budget/2
ru.mutation-budget/3
ru.mutation-budget/4
ru.mutation-budget/5
ru.reporting/1
ru.reporting/2
ru.reporting/3
ru.reporting/4
ru.reporting/5
ru.reporting/6
ru.reporting/7
ru.reporting/8
po.orch.dispatch/1
po.orch.dispatch/2
po.orch.dispatch/3
po.orch.dispatch/4
po.orch.dispatch/5
po.orch.dispatch/6
po.orch.dispatch/7
po.orch.dispatch/8
po.orch.lock/1
po.orch.close/1
po.orch.long-runs/1
po.orch.claim/1
po.orch.claim/2
po.orch.adjudicate/1
po.orch.mutation/1
po.orch.discovery/1
po.orch.required-gates/1
po.worktrees/1
po.worktrees/2
po.worktrees/3
po.worktrees/4
po.worktrees/5
po.worktrees/6'

# --- HARNESS-153: the check --------------------------------------------------
#
# rules_map_problems <root> [<reading>]   One line per violation, in C-6's
# shapes and order: the `corpus:` lines, then registry lines in registry
# order (then a `procedure:<part>:` line for a part procedure.sh would not
# print), then unit lines in corpus order, then `is not given` and pointer
# lines in registry order. Silent on a compliant tree; always returns 0.
# <reading> is template (the default), bootstrapped or adopted, and the caller
# asks left_reading for it: on the last two CLAUDE.md is not read and is taken
# to hold every unit, needle and trigger line.
#
# Pure bash over the files. The only processes it starts are one mkdir and one
# bash per procedure part the registry names, so at most ten (AC-6).
#
# rules_map_rows <root>   The registry's `rule` rows, `<rule id> | <consumers>
# | <homes>`, each list joined with `, ` in the order written. AC-5 compares it
# against RULE_ROWS.

RM_AGENTS=" lead-po lead-designer test-developer feature-developer mutation-tester "
RM_PHASES=" PLANNED RED GREEN GATES REVIEW "
RM_PARTS=" head PLANNED RED GREEN GATES REVIEW returns rules finish "
RM_STUB="RULESMAP-1"
RM_OPEN="procedure: printing every block:"

# rm_norm <text>   RM_T := <text> with every run of space, tab, CR and newline
# made one space, leading and trailing space removed.
rm_norm() {
  local IFS=$' \t\n'
  local -a w=()
  read -r -d '' -a w <<<"${1//$'\r'/ }"
  IFS=' '
  RM_T="${w[*]}"
  return 0
}

# rm_words <file>   RM_T := the file's normalised text; empty when it is
# missing (C-5: a known home whose file is missing reads as empty).
rm_words() {
  local -a a=()
  local s
  RM_T=""
  [ -f "$1" ] || return 0
  mapfile -t a < "$1"
  printf -v s '%s\n' "${a[@]}"
  rm_norm "$s"
}

# rm_trim <text>   RM_T := <text> without leading and trailing white space.
rm_trim() {
  RM_T="${1#"${1%%[![:space:]]*}"}"
  RM_T="${RM_T%"${RM_T##*[![:space:]]}"}"
}

# rm_split <list>   RM_L := the comma-separated <list>, each item trimmed.
rm_split() {
  local -a raw=()
  local x
  RM_L=()
  IFS=',' read -r -a raw <<<"$1"
  for x in "${raw[@]}"; do rm_trim "$x"; RM_L+=("$RM_T"); done
  return 0
}

# rm_join <item>...   RM_T := the items joined with `, `.
rm_join() { local s; printf -v s '%s, ' "$@"; RM_T="${s%, }"; }

# rm_parse <root>   The registry into the caller's RR_ID, RR_CONS, RR_HOMES
# (one entry per `rule` row, each list trimmed and joined with `, `), PTR
# (`<rule id>|<path>` -> trigger line) and CHG (`<unit id>|<home>` -> needle),
# with CHG_KEYS in the order written.
rm_parse() {
  local -a rows=() f=()
  local l i x
  mapfile -t rows < "$1/$RM_MAP"
  for l in "${rows[@]}"; do
    l="${l%$'\r'}"
    rm_trim "$l"
    [ -n "$RM_T" ] || continue
    [ "${RM_T:0:1}" = "#" ] && continue
    f=()
    IFS='|' read -r -a f <<<"$l"
    for i in "${!f[@]}"; do rm_trim "${f[i]}"; f[i]="$RM_T"; done
    case "${f[0]-}" in
      rule)
        RR_ID+=("${f[1]-}")
        rm_split "${f[2]-}"; rm_join "${RM_L[@]}"; RR_CONS+=("$RM_T")
        rm_split "${f[3]-}"; rm_join "${RM_L[@]}"; RR_HOMES+=("$RM_T") ;;
      pointer)
        x="${f[1]-}|${f[2]-}"; PTR[$x]="${f[3]-}" ;;
      changed)
        x="${f[1]-}|${f[2]-}"
        [ -n "${CHG[$x]+x}" ] || CHG_KEYS+=("$x")
        CHG[$x]="${f[3]-}" ;;
    esac
  done
  return 0
}

# rm_consumer_ok <token>   One of C-5's consumer tokens.
rm_consumer_ok() {
  local n
  case "$1" in
    all|unclear|reference) return 0 ;;
    role:?*) case "$RM_AGENTS" in *" ${1#role:} "*) return 0 ;; esac ;;
    orchestrator:?*) case "$RM_PHASES" in *" ${1#orchestrator:} "*) return 0 ;; esac ;;
    on-event:?*)
      n="${1#on-event:}"
      [ -z "${n//[abcdefghijklmnopqrstuvwxyz0123456789-]/}" ] && return 0 ;;
  esac
  return 1
}

# rm_kind <root> <token>   RM_T := claude, rules, agent, part, pointer, or
# unknown (C-5's home tokens).
rm_kind() {
  local a
  RM_T=unknown
  case "$2" in
    CLAUDE.md) RM_T=claude; return 0 ;;
    rules.md) RM_T=rules; return 0 ;;
    procedure:*)
      case "$RM_PARTS" in *" ${2#procedure:} "*) RM_T=part ;; esac
      return 0 ;;
    .claude/agents/*.md)
      a="${2#.claude/agents/}"; a="${a%.md}"
      case "$RM_AGENTS" in *" $a "*) RM_T=agent; return 0 ;; esac ;;
  esac
  case "$2" in ""|*:*|/*) return 0 ;; esac
  [ -f "$1/$2" ] && RM_T=pointer
  return 0
}

# rm_delivers <consumer> <home>   Whether C-5's table has <home> deliver to
# <consumer>. DV-3 (owner GATES) makes this answer yes for every home.
rm_delivers() {
  case "$2" in CLAUDE.md|rules.md) return 0 ;; esac
  case "$1" in
    role:*) [ "$2" = ".claude/agents/${1#role:}.md" ] && return 0 ;;
    orchestrator:*)
      case "$2" in "procedure:${1#orchestrator:}"|procedure:returns|procedure:rules) return 0 ;; esac ;;
    on-event:*) [ "${KIND[$2]-}" = pointer ] && return 0 ;;
    reference) case "$2" in .claude/*|procedure:*) return 0 ;; esac ;;
  esac
  return 1
}

# rm_holds <home> <unit index>   Whether <home> holds the unit: the needle of
# a changed row for that unit and home when there is one, else the unit's
# text, is in the home's normalised text. An empty needle is never found. On a
# bootstrapped or adopted reading CLAUDE.md holds everything.
rm_holds() {
  local n key="${U_ID[$2]}|$1"
  [ "$1" = CLAUDE.md ] && [ "$SKIP_CM" = 1 ] && return 0
  if [ -n "${CHG[$key]+x}" ]; then n="${CHG[$key]}"; else n="${U_TX[$2]}"; fi
  [ -n "$n" ] || return 1
  case "${HT[$1]-}" in *"$n"*) return 0 ;; esac
  return 1
}

# rm_copy <from> <to>   A copy made with builtins; an absent <from> gives an
# empty <to>.
rm_copy() {
  local -a a=()
  [ -f "$1" ] && mapfile -t a < "$1"
  if [ "${#a[@]}" -gt 0 ]; then printf '%s\n' "${a[@]}" > "$2"; else : > "$2"; fi
}

# rm_read_parts <root>   HT[procedure:<part>] for each of the caller's PARTS,
# asked of procedure.sh (C-5): the root's script, lib.sh and procedure file
# copied into a scratch root under WORK with one stub story, RULESMAP-1, a
# PLANNED feature, so the script cannot fail open for want of a story. One
# mkdir, then one bash per part. Output that is the fail-open print is never
# taken as a part.
rm_read_parts() {
  local s="$WORK/rules-map-procedure" p out
  mkdir -p "$s/scripts" "$s/.claude/hooks" "$s/.claude/harness" "$s/docs/backlog/stories"
  rm_copy "$1/$RM_PROC_SH" "$s/$RM_PROC_SH"
  rm_copy "$1/$RM_PROC_LIB" "$s/$RM_PROC_LIB"
  rm_copy "$1/$RM_PROC_MD" "$s/$RM_PROC_MD"
  printf -- '---\nid: %s\ntype: feature\nphase: PLANNED\n---\n' "$RM_STUB" > "$s/docs/backlog/stories/$RM_STUB.md"
  for p in "${PARTS[@]}"; do
    out="$(bash "$s/$RM_PROC_SH" "$RM_STUB" --parts "$p" 2>/dev/null)"
    if [ "${out:0:${#RM_OPEN}}" = "$RM_OPEN" ]; then
      printf 'procedure:%s: procedure.sh printed every block\n' "$p"
      HT[procedure:$p]=""
    else
      rm_norm "$out"; HT[procedure:$p]="$RM_T"
    fi
  done
  return 0
}

rules_map_rows() { # <root>
  local -a RR_ID=() RR_CONS=() RR_HOMES=() CHG_KEYS=()
  local -A PTR=() CHG=()
  local i
  [ -f "$1/$RM_MAP" ] || return 0
  rm_parse "$1"
  for i in "${!RR_ID[@]}"; do
    printf '%s | %s | %s\n' "${RR_ID[i]}" "${RR_CONS[i]}" "${RR_HOMES[i]}"
  done
  return 0
}

# rules_map_other_rows <root>   Every row of the registry whose first field is
# not `rule` - `pointer`, `changed`, or a kind misspelt, which rm_parse would
# skip - in the order written, each field trimmed and the fields joined with
# ` | `. Comments and blank lines are not rows. Compared against OTHER_ROWS
# (diff review round 1, finding 1).
rules_map_other_rows() { # <root>
  local -a rows=() f=()
  local l i out raw
  [ -f "$1/$RM_MAP" ] || return 0
  mapfile -t rows < "$1/$RM_MAP"
  for l in "${rows[@]}"; do
    l="${l%$'\r'}"
    rm_trim "$l"
    [ -n "$RM_T" ] || continue
    [ "${RM_T:0:1}" = "#" ] && continue
    raw="$RM_T"
    f=()
    IFS='|' read -r -a f <<<"$l"
    rm_trim "${f[0]-}"
    [ "$RM_T" = rule ] && continue
    out=""
    for i in "${!f[@]}"; do
      rm_trim "${f[i]}"
      if [ "$i" = 0 ]; then out="$RM_T"; else out="$out | $RM_T"; fi
    done
    # A row that joins to nothing (a bare `|`) is still a row: print it as
    # written, so it cannot vanish from the comparison.
    [ -n "$out" ] || out="$raw"
    printf '%s\n' "$out"
  done
  return 0
}

rules_map_problems() { # <root> [<reading>]
  local root="$1" reading="${2:-template}" SKIP_CM=0 miss=0
  case "$reading" in
    template) ;;
    bootstrapped|adopted) SKIP_CM=1 ;;
    *) printf 'reading: %s is not bootstrapped, template or adopted\n' "$reading"; return 0 ;;
  esac
  [ -f "$root/$RM_CORPUS" ] || { printf '%s: file is missing\n' "$RM_CORPUS"; miss=1; }
  [ -f "$root/$RM_MAP" ] || { printf '%s: file is missing\n' "$RM_MAP"; miss=1; }
  [ "$miss" = 0 ] || return 0

  local -a CL=() U_ID=() U_TX=() U_RULE=() U_DUP=() RR_ID=() RR_CONS=() RR_HOMES=() CHG_KEYS=() PARTS=() hs=() cs=()
  local -A PTR=() CHG=() HT=() KIND=() SEEN=() BAD=() ROWS=() TWICE=() UNITS=() REP=() NEED=()
  local i j k l id tx r h c p ok all key ALWAYS="" have_always=0

  # The corpus (AC-1).
  mapfile -t CL < "$root/$RM_CORPUS"
  [ "${#CL[@]}" = "$RULES_MAP_UNITS" ] \
    || printf 'corpus: %d units, expected %s\n' "${#CL[@]}" "$RULES_MAP_UNITS"
  for i in "${!CL[@]}"; do
    l="${CL[i]%$'\r'}"
    id="${l%%$'\t'*}"; tx="${l#*$'\t'}"
    if [ "$id" = "$l" ] || [ -z "$id" ] || [ -z "$tx" ]; then
      printf 'corpus: line %d is not <unit id><TAB><text>\n' "$((i + 1))"
      continue
    fi
    j="${#U_ID[@]}"
    U_ID+=("$id"); U_TX+=("$tx"); U_RULE+=("${id%/*}")
    case "${SEEN[$id]-}" in
      "") SEEN[$id]=1; U_DUP+=(0); r="${id%/*}"; UNITS[$r]="${UNITS[$r]-} $j" ;;
      1) SEEN[$id]=2; U_DUP+=(1) ;;
      *) U_DUP+=(2) ;;
    esac
  done

  # The registry (AC-5): one row per rule, known tokens, at least one unit.
  rm_parse "$root"
  for i in "${!RR_ID[@]}"; do
    r="${RR_ID[i]}"
    if [ -n "${ROWS[$r]+x}" ]; then
      [ -n "${TWICE[$r]+x}" ] || printf '%s: listed twice\n' "$r"
      TWICE[$r]=1; BAD[$r]=1
      continue
    fi
    ROWS[$r]="$i"
    rm_split "${RR_CONS[i]}"
    for c in "${RM_L[@]}"; do
      rm_consumer_ok "$c" || { printf '%s: unknown consumer %s\n' "$r" "$c"; BAD[$r]=1; }
    done
    rm_split "${RR_HOMES[i]}"
    for h in "${RM_L[@]}"; do
      rm_kind "$root" "$h"
      if [ "$RM_T" = unknown ]; then printf '%s: unknown home %s\n' "$r" "$h"; BAD[$r]=1; else KIND[$h]="$RM_T"; fi
    done
    [ -z "${BAD[$r]+x}" ] || continue
    [ -n "${UNITS[$r]+x}" ] || printf '%s: no unit in the corpus\n' "$r"
  done

  # Every home of a rule still judged, read once.
  for i in "${!RR_ID[@]}"; do
    r="${RR_ID[i]}"
    [ "${ROWS[$r]}" = "$i" ] && [ -z "${BAD[$r]+x}" ] || continue
    rm_split "${RR_HOMES[i]}"
    for h in "${RM_L[@]}"; do
      [ -z "${HT[$h]+x}" ] || continue
      case "${KIND[$h]}" in
        claude) HT[$h]=""; [ "$SKIP_CM" = 1 ] || { rm_words "$root/CLAUDE.md"; HT[$h]="$RM_T"; } ;;
        rules) rm_words "$root/$RULES"; HT[$h]="$RM_T" ;;
        agent|pointer) rm_words "$root/$h"; HT[$h]="$RM_T" ;;
        part) [ -n "${NEED[$h]+x}" ] || { NEED[$h]=1; PARTS+=("${h#procedure:}"); } ;;
      esac
    done
  done
  [ "${#PARTS[@]}" -eq 0 ] || rm_read_parts "$root"

  # Every unit in a declared home (AC-2).
  for j in "${!U_ID[@]}"; do
    id="${U_ID[j]}"; r="${U_RULE[j]}"
    case "${U_DUP[j]}" in
      1) printf '%s: listed twice\n' "$id"; continue ;;
      2) continue ;;
    esac
    [ -z "${BAD[$r]+x}" ] || continue
    if [ -z "${ROWS[$r]+x}" ]; then
      printf '%s: no rule row for %s\n' "$id" "$r"; REP[$j]=1
      continue
    fi
    rm_split "${RR_HOMES[${ROWS[$r]}]}"; hs=("${RM_L[@]}")
    for k in "${CHG_KEYS[@]}"; do
      [ "${k%%|*}" = "$id" ] || continue
      h="${k#*|}"; ok=0
      for c in "${hs[@]}"; do [ "$c" = "$h" ] && ok=1; done
      if [ "$ok" = 0 ]; then
        printf '%s: changed row names %s, which is not a home of %s\n' "$id" "$h" "$r"; REP[$j]=1
      elif ! rm_holds "$h" "$j"; then
        printf '%s: its changed text is not in %s\n' "$id" "$h"; REP[$j]=1
      fi
    done
    [ -z "${REP[$j]+x}" ] || continue
    ok=0
    for h in "${hs[@]}"; do rm_holds "$h" "$j" && { ok=1; break; }; done
    [ "$ok" = 1 ] || { rm_join "${hs[@]}"; printf '%s: not in %s\n' "$id" "$RM_T"; REP[$j]=1; }
  done

  # Every consumer given the rule, every pointer pointed at (AC-3, AC-4).
  for i in "${!RR_ID[@]}"; do
    r="${RR_ID[i]}"
    [ "${ROWS[$r]}" = "$i" ] && [ -z "${BAD[$r]+x}" ] && [ -n "${UNITS[$r]+x}" ] || continue
    rm_split "${RR_HOMES[i]}"; hs=("${RM_L[@]}")
    rm_split "${RR_CONS[i]}"; cs=("${RM_L[@]}")
    rm_join "${hs[@]}"; all="$RM_T"
    for c in "${cs[@]}"; do
      ok=0
      for h in "${hs[@]}"; do
        rm_delivers "$c" "$h" || continue
        ok=1
        for j in ${UNITS[$r]}; do
          [ -z "${REP[$j]+x}" ] || continue
          rm_holds "$h" "$j" || { ok=0; break; }
        done
        [ "$ok" = 0 ] || break
      done
      [ "$ok" = 1 ] || printf '%s: %s is not given %s\n' "$r" "$c" "$all"
    done
    for h in "${hs[@]}"; do
      [ "${KIND[$h]}" = pointer ] || continue
      key="$r|$h"; rm_norm "${PTR[$key]-}"; p="$RM_T"; ok=0
      if [ -n "$p" ]; then
        case "$p" in
          *"$h"*)
            if [ "$SKIP_CM" = 1 ]; then ok=1
            else
              if [ "$have_always" = 0 ]; then
                rm_words "$root/CLAUDE.md"; ALWAYS="$RM_T"
                rm_words "$root/$RULES"; ALWAYS="$ALWAYS $RM_T"; have_always=1
              fi
              case "$ALWAYS" in *"$p"*) ok=1 ;; esac
            fi ;;
        esac
      fi
      [ "$ok" = 1 ] || printf '%s: no line in the always-loaded text points at %s\n' "$r" "$h"
    done
  done
  return 0
}

# --- HARNESS-153: reading the pinned data (the suite's side) ----------------

# rm_ids <corpus file>   The unit ids of a corpus, one per line, in order: the
# text before each line's first TAB.
rm_ids() {
  local a=() l out=""
  mapfile -t a < "$1"
  for l in "${a[@]}"; do out="$out${out:+$'\n'}${l%%$'\t'*}"; done
  printf '%s' "$out"
}

# rm_unit_counts <ids>   "<rule id> <n>" per rule, in the order of each rule's
# first unit. A unit id is `<rule id>/<k>`.
rm_unit_counts() {
  local l r c out="" order=()
  local -A n=()
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    r="${l%/*}"
    if [ -z "${n[$r]+x}" ]; then order+=("$r"); n[$r]=0; fi
    c="${n[$r]}"; n[$r]=$((c + 1))
  done <<IDS
$1
IDS
  for r in "${order[@]}"; do out="$out${out:+$'\n'}$r ${n[$r]}"; done
  printf '%s' "$out"
}

# rm_first <text>   The first word of every line: a rule id out of RULE_ROWS
# or RULE_UNITS.
rm_first() {
  local l out=""
  while IFS= read -r l; do out="$out${out:+$'\n'}${l%% *}"; done <<TEXT
$1
TEXT
  printf '%s' "$out"
}

# rm_swap <from> <to> <text>   <text> with every fixed-string <from> made <to>.
rm_swap() {
  local l out=""
  while IFS= read -r l; do out="$out${out:+$'\n'}${l//"$1"/"$2"}"; done <<TEXT
$3
TEXT
  printf '%s' "$out"
}

# --- HARNESS-153: a compliant fixture, by construction -----------------------
# Three units in two rules. fx.a's one unit is in CLAUDE.md, wrapped and
# indented differently from the corpus line; fx.b's two are in rules.md, one
# of them holding a TAB and a run of spaces. The registry's second row is
# padded and spaced oddly, so trimming is exercised. Nothing here is anybody's
# contract but the suite's.
FX_A='Alpha rule: every story is one cycle, and a story that is not is split.'
FX_B1='Beta rule: tests are frozen in GREEN, and a wrong test goes back to RED.'
FX_B2='- Gamma: one story, one lock.'
FX_TD=".claude/agents/test-developer.md"
FX_FD=".claude/agents/feature-developer.md"
FX_PO=".claude/agents/lead-po.md"
FX_SKILL=".claude/skills/fx/SKILL.md"
FX_TRIGGER="Before you open a second worktree, read $FX_SKILL first."

rm_fixture() { # <dir>
  local d="$1"
  rm -rf "$d"
  mkdir -p "$d/.claude/harness" "$d/.claude/tests" "$d/.claude/agents" "$d/.claude/skills/fx"
  cat > "$d/CLAUDE.md" <<'EOF'
# House rules

Alpha rule: every story is
one cycle, and a story that is not
   is split.

@.claude/harness/rules.md
EOF
  cat > "$d/$RULES" <<'EOF'
# Rules

Beta rule: tests are frozen in GREEN,
  and a wrong test goes back to RED.

- Gamma: one	story,   one lock.
EOF
  printf '%s\t%s\n' fx.a/1 "$FX_A" fx.b/1 "$FX_B1" fx.b/2 "$FX_B2" > "$d/$RM_CORPUS"
  cat > "$d/$RM_MAP" <<'EOF'
# a fixture registry

rule | fx.a | all | CLAUDE.md
  rule    |  fx.b |role:test-developer ,  orchestrator:RED|rules.md
EOF
}

# rm_case <name>   A fresh compliant fixture; echoes its path.
rm_case() { local d="$WORK/rm-$1"; rm_fixture "$d"; printf '%s' "$d"; }

# rm_map <dir> <line>...   Replace the fixture's registry with these lines.
rm_map() { local d="$1"; shift; printf '%s\n' "$@" > "$d/$RM_MAP"; }

# rm_put <dir> <relative path> <line>...   Write a file of the fixture.
rm_put() { local d="$1" f="$2"; shift 2; printf '%s\n' "$@" > "$d/$f"; }

# rm_run <dir> [<reading>]   The check over a fixture, with its three units.
rm_run() { RULES_MAP_UNITS=3 rules_map_problems "$@"; }

# rm_procedure <dir>   The fixture gets the real procedure.sh and lib.sh and a
# small procedure.md with all nine markers, in order: the GATES block and the
# returns block hold fx.b's two units, no other block does.
rm_procedure() {
  local d="$1"
  mkdir -p "$d/scripts" "$d/.claude/hooks"
  cp "$REPO_ROOT/$RM_PROC_SH" "$d/$RM_PROC_SH"
  cp "$REPO_ROOT/$RM_PROC_LIB" "$d/$RM_PROC_LIB"
  cat > "$d/$RM_PROC_MD" <<'EOF'
Act as the **lead-po** orchestrator for $1.

**PLANNED → RED.** Plan the story.

**RED → GREEN.** Write the tests.

**GREEN → GATES.** Make them pass.

**GATES → REVIEW.** Beta rule: tests are frozen in GREEN, and a wrong
test goes back to RED.

- Gamma: one story, one lock.

**REVIEW → DONE.** Merge it.

**Returning to RED from GREEN or GATES.** Beta rule: tests are frozen in
GREEN, and a wrong test goes back to RED. - Gamma: one story, one lock.

Rules for you as orchestrator:

- Change phase only with phase.sh.

Finish by reporting what is now true.
EOF
}

# rm_pointer <dir>   fx.b moves to a pointer home: a skill file holding both
# its units, an on-event consumer, a `pointer` row, and the trigger line
# appended to CLAUDE.md.
rm_pointer() {
  local d="$1"
  rm_put "$d" "$FX_SKILL" "$FX_B1" "$FX_B2"
  printf '\n%s\n' "$FX_TRIGGER" >> "$d/CLAUDE.md"
  rm_map "$d" 'rule | fx.a | all | CLAUDE.md' \
    "rule | fx.b | on-event:second-worktree | $FX_SKILL" \
    "pointer | fx.b | $FX_SKILL | $FX_TRIGGER"
}

# rm_trace <trace file> <root> <units>   One call of the check under set -x,
# with _spawns.sh's PS4 set inside the traced shell; its stdout is dropped.
rm_trace() {
  ( PS4="$SPAWN_PS4"; set -x; RULES_MAP_UNITS="$3" rules_map_problems "$2" > /dev/null ) 2> "$1"
}

# rm_total <trace file>   spawn_tally's TOTAL for it.
rm_total() { spawn_count "$(spawn_tally "$1")" TOTAL; }

# ---------------------------------------------------------------------------
describe "HARNESS-153: the pinned values are the Contract's, whole"

assert_eq "C-3: 38 rule rows and 114 unit ids are pinned, and RULES_MAP_UNITS is 114" \
  "38 114 114" "$(count_lines "$RULE_ROWS") $(count_lines "$RULES_MAP_IDS") $RULES_MAP_UNITS"
assert_eq "C-3: the pinned unit ids give every rule C-3's unit count, rules in the order of their first unit" \
  "$RULE_UNITS" "$(rm_unit_counts "$RULES_MAP_IDS")"
assert_eq "C-3: RULE_ROWS and the unit counts name the same 38 rules, in the same order" \
  "$(rm_first "$RULE_UNITS")" "$(rm_first "$RULE_ROWS")"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-1: the corpus is today's text"

mapfile -t RM_REAL < "$REPO_ROOT/$RM_CORPUS"
assert_eq "AC-1: the real corpus has exactly $RULES_MAP_UNITS lines, the number the suite pins" \
  "$RULES_MAP_UNITS" "${#RM_REAL[@]}"
assert_eq "AC-1: the real corpus's unit ids are C-3's, in file order, CLAUDE.md first" \
  "$RULES_MAP_IDS" "$(rm_ids "$REPO_ROOT/$RM_CORPUS")"

d="$(rm_case compliant)"
assert_eq "AC-1..AC-5: the compliant fixture is silent (a paragraph re-wrapped, re-indented and with a TAB and a run of spaces is still found)" \
  "" "$(rm_run "$d")"
assert_eq "AC-5: rules_map_rows gives the fixture's rule rows trimmed, each list joined with ', ' in the order written" \
  "fx.a | all | CLAUDE.md
fx.b | role:test-developer, orchestrator:RED | rules.md" "$(rules_map_rows "$d")"

d="$(rm_case corpus-short)"; drop "$d/$RM_CORPUS" "$FX_B2"
assert_eq "AC-1 control: a corpus with one line removed gives exactly one line, its count against the pinned one" \
  "corpus: 2 units, expected 3" "$(rm_run "$d")"

d="$(rm_case corpus-twice)"; subst "$d/$RM_CORPUS" 'fx.b/2' 'fx.b/1'
assert_eq "AC-1 control: a repeated unit id gives exactly one line naming it" \
  "fx.b/1: listed twice" "$(rm_run "$d")"

d="$(rm_case corpus-no-tab)"; subst "$d/$RM_CORPUS" $'fx.b/1\t' 'fx.b/1 '
assert_eq "AC-1: a corpus line with no TAB is reported by its line number" \
  "corpus: line 2 is not <unit id><TAB><text>" "$(rm_run "$d")"

d="$(rm_case corpus-missing)"; rm -f "$d/$RM_CORPUS"
assert_eq "C-6: a missing corpus is one line and nothing else" \
  "$RM_CORPUS: file is missing" "$(rm_run "$d")"

d="$(rm_case map-missing)"; rm -f "$d/$RM_MAP"
assert_eq "C-6: a missing registry is one line and nothing else" \
  "$RM_MAP: file is missing" "$(rm_run "$d")"

d="$(rm_case crlf)"
for f in CLAUDE.md "$RULES" "$RM_CORPUS" "$RM_MAP"; do crlf_copy "$d/$f" "$d/$f.crlf"; mv "$d/$f.crlf" "$d/$f"; done
assert_eq "C-6 line endings: the compliant fixture with CLAUDE.md, rules.md, the corpus and the registry all CRLF is still silent" \
  "" "$(rm_run "$d")"

d="$(rm_case reading-bad)"
assert_eq "C-6: a reading that is none of the three words is one line and nothing else" \
  "reading: maybe is not bootstrapped, template or adopted" "$(rm_run "$d" maybe)"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-2: nothing is lost"

d="$(rm_case lost)"; drop "$d/$RULES" 'Gamma'
assert_eq "AC-2 control: a unit's paragraph deleted from its home is one line, naming the unit and its homes" \
  "fx.b/2: not in rules.md" "$(rm_run "$d")"

d="$(rm_case lost-elsewhere)"; drop "$d/$RULES" 'Gamma'; printf '\n%s\n' "$FX_B2" >> "$d/CLAUDE.md"
assert_eq "AC-2 control: the paragraph present only in a file that is not a declared home - even an always-loaded one - is the same line" \
  "fx.b/2: not in rules.md" "$(rm_run "$d")"

d="$(rm_case lost-claude)"; drop "$d/CLAUDE.md" 'one cycle'
assert_eq "AC-2, AC-7: with no reading given the tree is read as the template, and a unit lost from CLAUDE.md is reported" \
  "fx.a/1: not in CLAUDE.md" "$(rm_run "$d")"

d="$(rm_case changed-absent)"
printf '%s\n' 'changed | fx.b/2 | rules.md | one story, two locks | reworded' >> "$d/$RM_MAP"
assert_eq "AC-2 control: a changed row whose needle is absent from its home is one line, and not also a lost line" \
  "fx.b/2: its changed text is not in rules.md" "$(rm_run "$d")"

d="$(rm_case changed-present)"
subst "$d/$RULES" '- Gamma: one	story,   one lock.' '- Gamma: each story holds a single lock.'
printf '%s\n' 'changed | fx.b/2 | rules.md | each story holds a single lock | reworded at its home' >> "$d/$RM_MAP"
assert_eq "AC-2: a unit reworded at its home, with a changed row whose needle is there, is silent" \
  "" "$(rm_run "$d")"

d="$(rm_case changed-reworded-no-row)"
subst "$d/$RULES" '- Gamma: one	story,   one lock.' '- Gamma: each story holds a single lock.'
assert_eq "AC-2: the same rewording with no changed row is the unit lost" \
  "fx.b/2: not in rules.md" "$(rm_run "$d")"

d="$(rm_case changed-not-home)"
printf '%s\n' 'changed | fx.b/2 | CLAUDE.md | one cycle | moved' >> "$d/$RM_MAP"
assert_eq "C-6: a changed row naming a file that is not a home of the unit's rule is one line" \
  "fx.b/2: changed row names CLAUDE.md, which is not a home of fx.b" "$(rm_run "$d")"

d="$(rm_case second-home)"; drop "$d/$RULES" 'Gamma'
rm_put "$d" "$FX_TD" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | role:test-developer | rules.md, $FX_TD"
assert_eq "AC-2: a unit found in the second of its rule's homes is not lost, and the home holding every unit delivers" \
  "" "$(rm_run "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-3: nothing is unreachable"

d="$(rm_case role-other)"; rm_put "$d" "$FX_FD" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | role:test-developer | $FX_FD"
assert_eq "AC-3 control: consumer role:test-developer whose only home is the feature-developer's file is one line" \
  "fx.b: role:test-developer is not given $FX_FD" "$(rm_run "$d")"

d="$(rm_case role-own)"; rm_put "$d" "$FX_TD" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | role:test-developer | $FX_TD"
assert_eq "AC-3: consumer role:test-developer homed in its own agent file is given it" \
  "" "$(rm_run "$d")"

d="$(rm_case role-two)"; rm_put "$d" "$FX_TD" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | role:test-developer, role:lead-po | $FX_TD"
assert_eq "AC-3: one line per consumer not given the rule, the given one silent" \
  "fx.b: role:lead-po is not given $FX_TD" "$(rm_run "$d")"

d="$(rm_case reference)"; rm_put "$d" "$FX_PO" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | reference | $FX_PO"
assert_eq "AC-3: consumer reference is given any home under .claude/" \
  "" "$(rm_run "$d")"

d="$(rm_case all-gates)"; rm_procedure "$d"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' 'rule | fx.b | all | procedure:GATES'
assert_eq "AC-3 control: consumer all whose only home is procedure:GATES is one line (the part holds both units, so nothing is lost)" \
  "fx.b: all is not given procedure:GATES" "$(rm_run "$d")"

d="$(rm_case orch-gates)"; rm_procedure "$d"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' 'rule | fx.b | orchestrator:GATES | procedure:GATES'
assert_eq "AC-3, C-5: consumer orchestrator:GATES is given procedure:GATES, read through procedure.sh" \
  "" "$(rm_run "$d")"

d="$(rm_case orch-returns)"; rm_procedure "$d"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' 'rule | fx.b | orchestrator:RED | procedure:returns'
assert_eq "AC-3, C-5: consumer orchestrator:RED is given procedure:returns, which both story commands print" \
  "" "$(rm_run "$d")"

d="$(rm_case orch-open)"; rm_procedure "$d"; drop "$d/$RM_PROC_MD" 'Finish by reporting'
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' 'rule | fx.b | orchestrator:GATES | rules.md, procedure:GATES'
assert_eq "C-5: when procedure.sh fails open its output is never taken as a part: one line, and the part reads empty" \
  "procedure:GATES: procedure.sh printed every block" "$(rm_run "$d")"

d="$(rm_case unclear)"; rm_put "$d" "$FX_TD" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | unclear | $FX_TD"
assert_eq "AC-3 control: consumer unclear homed anywhere but CLAUDE.md or rules.md is one line" \
  "fx.b: unclear is not given $FX_TD" "$(rm_run "$d")"

d="$(rm_case split)"; rm_put "$d" "$FX_TD" "$FX_B1"; rm_put "$d" "$FX_FD" "$FX_B1" "$FX_B2"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | role:test-developer | $FX_TD, $FX_FD"
assert_eq "AC-3 control: a rule split so one unit is in a delivering home and the other only in a home that does not deliver is one line" \
  "fx.b: role:test-developer is not given $FX_TD, $FX_FD" "$(rm_run "$d")"

d="$(rm_case spread)"; drop "$d/$RULES" 'Beta rule'; drop "$d/$RULES" 'and a wrong test'
rm_put "$d" "$FX_TD" "$FX_B1"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' "rule | fx.b | role:test-developer | $FX_TD, rules.md"
assert_eq "AC-3: two delivering homes holding one unit each are not enough - one home must hold every unit of the rule" \
  "fx.b: role:test-developer is not given $FX_TD, rules.md" "$(rm_run "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-4: a pointer is a line that names the file"

d="$(rm_case pointer)"; rm_pointer "$d"
assert_eq "AC-4: an on-event rule in a pointer home, its trigger line in the always-loaded text naming the path, is silent" \
  "" "$(rm_run "$d")"

d="$(rm_case pointer-absent)"; rm_pointer "$d"; drop "$d/CLAUDE.md" 'Before you open a second worktree'
assert_eq "AC-4 control: the trigger line absent from the always-loaded text is one line" \
  "fx.b: no line in the always-loaded text points at $FX_SKILL" "$(rm_run "$d")"

d="$(rm_case pointer-other)"; rm_pointer "$d"
subst "$d/CLAUDE.md" "$FX_SKILL" '.claude/skills/other/SKILL.md'
subst "$d/$RM_MAP" "| $FX_TRIGGER" '| Before you open a second worktree, read .claude/skills/other/SKILL.md first.'
assert_eq "AC-4 control: the trigger line present but naming another path is the same line" \
  "fx.b: no line in the always-loaded text points at $FX_SKILL" "$(rm_run "$d")"

d="$(rm_case pointer-no-row)"; rm_pointer "$d"; drop "$d/$RM_MAP" 'pointer |'
assert_eq "C-6: a pointer home with no pointer row is the same line" \
  "fx.b: no line in the always-loaded text points at $FX_SKILL" "$(rm_run "$d")"

d="$(rm_case pointer-all)"; rm_pointer "$d"; subst "$d/$RM_MAP" 'on-event:second-worktree' 'all'
assert_eq "AC-4 control: a pointer home declared for a rule whose consumers include all is one line" \
  "fx.b: all is not given $FX_SKILL" "$(rm_run "$d")"

d="$(rm_case pointer-unclear)"; rm_pointer "$d"; subst "$d/$RM_MAP" 'on-event:second-worktree' 'on-event:second-worktree, unclear'
assert_eq "AC-4 control: a pointer home declared for a rule whose consumers include unclear is one line" \
  "fx.b: unclear is not given $FX_SKILL" "$(rm_run "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-5: the registry is closed and recorded twice"

assert_eq "AC-5: the real registry's rule rows equal RULE_ROWS, row for row" \
  "$RULE_ROWS" "$(rules_map_rows "$REPO_ROOT")"

# C-4, "the 28 rule rows of C-3 and nothing else". The rule-row count is in
# the actual value so that a registry that is missing or reads as nothing is
# "0 rule rows", not an empty list that equals an empty OTHER_ROWS.
assert_eq "AC-5 (C-4): the real registry is RULE_ROWS' rule rows and, besides them, exactly OTHER_ROWS (two pointer rows and fifteen changed rows today): a changed row is an edit in two files" \
  "$(count_lines "$RULE_ROWS") rule rows; other rows: [$OTHER_ROWS]" \
  "$(count_lines "$(rules_map_rows "$REPO_ROOT")") rule rows; other rows: [$(rules_map_other_rows "$REPO_ROOT")]"

d="$WORK/rm-real-registry"; rm -rf "$d"; mkdir -p "$d/.claude/tests"
cp "$REPO_ROOT/$RM_MAP" "$d/$RM_MAP"
subst "$d/$RM_MAP" 'orchestrator:GATES, role:test-developer, role:lead-po' 'orchestrator:GATES, role:lead-po'
want="$(rm_swap 'cm.run.suites | orchestrator:GATES, role:test-developer, role:lead-po |' 'cm.run.suites | orchestrator:GATES, role:lead-po |' "$RULE_ROWS")"
assert_eq "AC-5 control: the expectation itself differs from RULE_ROWS" "differs" "$([ "$want" != "$RULE_ROWS" ] && printf differs)"
assert_eq "AC-5 control: the real registry with one rule's role: consumer deleted no longer equals RULE_ROWS - it differs in exactly that row" \
  "$want" "$(rules_map_rows "$d")"

d="$(rm_case unknown-consumer)"; subst "$d/$RM_MAP" 'role:test-developer' 'role:reviewer'
assert_eq "AC-5 control: an unknown consumer token is one line, and its rule is judged no further" \
  "fx.b: unknown consumer role:reviewer" "$(rm_run "$d")"

d="$(rm_case unknown-event)"; subst "$d/$RM_MAP" 'role:test-developer' 'on-event:Second_Tree'
assert_eq "C-5: an on-event name outside lower-case letters, digits and - is an unknown consumer" \
  "fx.b: unknown consumer on-event:Second_Tree" "$(rm_run "$d")"

d="$(rm_case unknown-home)"; subst "$d/$RM_MAP" '|rules.md' '|.claude/agents/reviewer.md'
assert_eq "AC-5 control: an unknown home token is one line, and its rule is judged no further" \
  "fx.b: unknown home .claude/agents/reviewer.md" "$(rm_run "$d")"

d="$(rm_case unknown-part)"; subst "$d/$RM_MAP" '|rules.md' '|procedure:LATER'
assert_eq "C-5: a procedure part outside the nine is an unknown home" \
  "fx.b: unknown home procedure:LATER" "$(rm_run "$d")"

d="$(rm_case no-row)"; subst "$d/$RM_CORPUS" 'fx.b/2' 'fx.c/1'
assert_eq "AC-5 control: a unit whose rule has no rule row is one line" \
  "fx.c/1: no rule row for fx.c" "$(rm_run "$d")"

d="$(rm_case no-unit)"; printf '%s\n' 'rule | fx.d | all | rules.md' >> "$d/$RM_MAP"
assert_eq "AC-5: a rule row no unit belongs to is one line" \
  "fx.d: no unit in the corpus" "$(rm_run "$d")"

d="$(rm_case rule-twice)"; printf '%s\n' 'rule | fx.a | all | CLAUDE.md' >> "$d/$RM_MAP"
assert_eq "AC-5: two rule rows for one rule are one line" \
  "fx.a: listed twice" "$(rm_run "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-6: it costs processes, not time, and few"

tf="$WORK/rm-real.trace"; rm_trace "$tf" "$REPO_ROOT" "$RULES_MAP_UNITS"
n_real="$(rm_total "$tf")"
assert_eq "AC-6: the real-tree trace reached the check's body (it read a home through rm_words)" \
  "yes" "$([ "$(spawn_traced_calls "$tf" rm_words)" -ge 1 ] && printf yes || printf no)"
assert_eq "AC-6: the check over the real tree starts at most 10 external processes" \
  "yes" "$([ "$n_real" -le 10 ] && printf yes || printf 'no: %s' "$n_real")"

d="$(rm_case trace-small)"; tf="$WORK/rm-small.trace"; rm_trace "$tf" "$d" 3
n_small="$(rm_total "$tf")"
# HARNESS-154 (C-4): the real registry names three procedure parts
# (GATES, RED, GREEN), so the real tree costs one mkdir and three bash.
# HARNESS-155 (C-4): ru.models adds procedure:rules, a fourth part: 5.
# HARNESS-156: po.orch.close adds procedure:REVIEW and po.orch.claim and
# po.orch.required-gates procedure:PLANNED, a fifth and a sixth part: 7.
assert_eq "AC-6: the count does not grow with the corpus: 7 over the 114-unit real tree (one mkdir, six bash for its six procedure parts), 0 over the three-unit fixture" \
  "7 0" "$n_real $n_small"

d="$(rm_case trace-one-part)"; rm_procedure "$d"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' 'rule | fx.b | orchestrator:GATES | procedure:GATES'
tf="$WORK/rm-one.trace"; rm_trace "$tf" "$d" 3
tally="$(spawn_tally "$tf")"
assert_eq "AC-6, C-5: a registry naming one procedure part costs one mkdir and one bash, 2 in all" \
  "mkdir 1, bash 1, total 2" \
  "mkdir $(spawn_count "$tally" mkdir), bash $(spawn_count "$tally" bash), total $(spawn_count "$tally" TOTAL)"

d="$(rm_case trace-nine-parts)"; rm_procedure "$d"
rm_map "$d" 'rule | fx.a | all | CLAUDE.md' \
  'rule | fx.b | reference | procedure:head, procedure:PLANNED, procedure:RED, procedure:GREEN, procedure:GATES, procedure:REVIEW, procedure:returns, procedure:rules, procedure:finish'
assert_eq "AC-6: a rule homed in all nine procedure parts is silent (reference is given a part under .claude/)" \
  "" "$(rm_run "$d")"
tf="$WORK/rm-nine.trace"; rm_trace "$tf" "$d" 3
assert_eq "AC-6, C-8: all nine parts cost the bound exactly, one mkdir and nine bash: 10" \
  "10" "$(rm_total "$tf")"

tf="$WORK/rm-grep.trace"
( PS4="$SPAWN_PS4"; set -x
  while IFS= read -r l; do grep -F -- "${l%%$'\t'*}" "$REPO_ROOT/$RM_CORPUS" > /dev/null; done < "$REPO_ROOT/$RM_CORPUS" ) 2> "$tf"
n_grep="$(spawn_count "$(spawn_tally "$tf")" grep)"
assert_eq "AC-6 control: the same counter over a loop running grep once per unit reports at least the unit count ($RULES_MAP_UNITS)" \
  "yes" "$([ "$n_grep" -ge "$RULES_MAP_UNITS" ] && printf yes || printf 'no: %s' "$n_grep")"

# ---------------------------------------------------------------------------
describe "HARNESS-153 AC-7: a consumer's own CLAUDE.md is not judged"

# C-6, "The reading": exactly two assertions see the real tree's whole verdict,
# and both execute on every reading. DV-1 (owner GATES) deletes one real
# paragraph of rules.md and expects exactly these two red.
assert_eq "AC-2, AC-3, AC-4, AC-7: rules_map_problems over the real tree, read as adopted (the files a refresh replaces, judged everywhere), prints nothing" \
  "" "$(rules_map_problems "$REPO_ROOT" adopted)"
left_pin "$(left_reading "$REPO_ROOT" "$LEFT_SINCE_CLAUDE_MD")" \
  "AC-2, AC-3, AC-4, AC-7: rules_map_problems over the real tree, read as the template (CLAUDE.md included), prints nothing" \
  "" "$(rules_map_problems "$REPO_ROOT" template)"

d="$(rm_case bootstrapped)"; drop "$d/CLAUDE.md" 'one cycle'
printf 'BOOTSTRAPPED=yes\n' > "$d/.claude/harness/project.conf"
assert_eq "AC-7 control: on a bootstrapped tree (left_reading's word) a unit missing from CLAUDE.md is not judged" \
  "" "$(rm_run "$d" "$(left_reading "$d" "$LEFT_SINCE_CLAUDE_MD")")"
drop "$d/$RULES" 'Gamma'
assert_eq "AC-7 control: the same bootstrapped tree with a unit deleted from rules.md prints that unit's line" \
  "fx.b/2: not in rules.md" "$(rm_run "$d" "$(left_reading "$d" "$LEFT_SINCE_CLAUDE_MD")")"

d="$(rm_case adopted)"; rm -f "$d/CLAUDE.md"
assert_eq "AC-7: on an adopted tree (no BOOTSTRAPPED, no $LEFT_SINCE_CLAUDE_MD story file) CLAUDE.md is not read, even when it is absent" \
  "" "$(rm_run "$d" "$(left_reading "$d" "$LEFT_SINCE_CLAUDE_MD")")"

d="$(rm_case bootstrapped-pointer)"; rm_pointer "$d"; drop "$d/CLAUDE.md" 'Before you open a second worktree'
assert_eq "AC-7, C-6: on a bootstrapped reading CLAUDE.md is taken to hold every trigger line" \
  "" "$(rm_run "$d" bootstrapped)"
subst "$d/$RM_MAP" "| $FX_TRIGGER" '| Before you open a second worktree, read .claude/skills/other/SKILL.md first.'
assert_eq "AC-7, AC-4: a trigger line that names another path is still reported on a bootstrapped reading" \
  "fx.b: no line in the always-loaded text points at $FX_SKILL" "$(rm_run "$d" bootstrapped)"


# ===========================================================================
# HARNESS-154. CLAUDE.md keeps what every turn needs: cm.two-stories moves to
# a pointer home (the parallel-stories skill), cm.run.suites and cm.run.fast
# to the homes their consumers are given, each word for word (story C-1). The
# registry rows above (RULE_ROWS, OTHER_ROWS) are the move; the check above is
# what holds it (AC-1). Below: the consumer column did not shrink (AC-2), the
# old addresses are gone (AC-4), the pointer and the three rules that stay
# (AC-5), the bytes (AC-6), and the stand-down on a consumer's tree (AC-7).
# Every constant is the story's Contract, read out.
# ===========================================================================

H154_SKILL=".claude/skills/parallel-stories/SKILL.md"
H154_FD=".claude/agents/feature-developer.md"
H154_TRIGGER='Before starting a second story in a second worktree, read `.claude/skills/parallel-stories/SKILL.md`.'
# C-2: `## Two stories at once` as it stays in CLAUDE.md, 16 lines, 781 bytes,
# the last a blank line (H154_C2 holds the 15 lines before it).
H154_C2='## Two stories at once

**One worktree, one story, one lock.** The lock is already per-worktree:
`.claude/state/*` is gitignored and a git worktree has its own working
directory, so each gets its own `current-story.env`, its own gate stamp and its
own copy of the harness. Nothing is shared and nothing coordinates them.

**`UNKNOWN` is not `clear`.** `bash scripts/plan.sh conflicts` reports each
pair of stories as `CONFLICT`, `clear` or `UNKNOWN`, and `UNKNOWN` means a
story declared nothing to judge. Never read `UNKNOWN` as permission. The
command exits non-zero only on a real `CONFLICT`, precisely so that the
ordinary unjudgeable case does not train you to ignore it.

Before starting a second story in a second worktree, read
`.claude/skills/parallel-stories/SKILL.md`.'
# AC-5: the three rules an agent holds before it has read the skill.
H154_KEPT=('**One worktree, one story, one lock.**' '**`UNKNOWN` is not `clear`.**' 'Never read `UNKNOWN` as permission.')
# AC-1's and DV-1's message, and AC-5's: rules_map_problems' own, whole.
H154_FAST_LINE='cm.run.fast: role:feature-developer is not given .claude/agents/test-developer.md, .claude/agents/feature-developer.md, procedure:RED, procedure:GREEN'
H154_PTR_LINE="cm.two-stories: no line in the always-loaded text points at $H154_SKILL"
# HARNESS-156 (C-2): po.worktrees shares that trigger line, so deleting it
# leaves both rules with no line pointing at the skill.
H156_PTR_LINE="po.worktrees: no line in the always-loaded text points at $H154_SKILL"
# cm.run.fast's paragraph, first and last line, as CLAUDE.md holds it (DV-1's
# mutate.sh range).
H154_FAST_FIRST='`--fast` exists because RED otherwise only ever runs the test command, while'
H154_FAST_LAST='recorded: it is not a full run.'
# C-6 (settled: read out): `<file> <baseline> <where the baseline was read>
# <ceiling>`, bytes with CRs removed; ceiling = baseline + 1,200 for an agent
# file, + 1,500 for a procedure part. CLAUDE.md's is PO-3's.
#
# HARNESS-155 (C-6, PO-2, decided by the user 2026-12-16): four rows carry
# that story's ceilings instead, each the size at 3b20e2f plus its allowance:
# test-developer.md 13685 + 3700, lead-po.md 18749 + 3000, part rules
# 4819 + 2500, part RED 2431 + 600 (tightened from 3532). The other ten rows
# are HARNESS-154's, unchanged. A later story that adds past a ceiling raises
# its row and says why.
#
# HARNESS-156 (C-6, PO-5, decided by the user 2026-12-21): two part rows this
# story adds past are raised, each to the size RED's simulation of the move
# measured, rounded up to the next hundred: GATES 14479 (13275 at 6751f37
# + 1225) and rules 8377 (7144 + 1256). AC-5's 2,500 bytes per phase is the
# bound that binds (the HARNESS-156 block below).
#
# HARNESS-167 (C-6, PO-8, decided by the user 2026-12-26): GATES is raised
# again, 14500 to 15400. That story's step 2 gains the paragraph that leaves the
# self-test to CI, and the block a step 7, 848 bytes; its measured 15327 is
# rounded up to the next hundred (13275 + 2125). No other row moves.
H154_CM_CEIL=11300
H154_FILE_CEILS='.claude/agents/test-developer.md 13685 3b20e2f 17385
.claude/agents/feature-developer.md 11040 fdaa67b 12240
.claude/agents/lead-po.md 18749 3b20e2f 21749
.claude/agents/lead-designer.md 2675 fdaa67b 3875
.claude/agents/mutation-tester.md 2741 fdaa67b 3941'
H154_PART_CEILS='head 2301 fdaa67b 3801
PLANNED 8649 fdaa67b 10149
RED 2431 3b20e2f 3031
GREEN 7297 fdaa67b 8797
GATES 13275 6751f37 15400
REVIEW 3102 fdaa67b 4602
returns 3291 fdaa67b 4791
rules 7144 6751f37 8400
finish 339 fdaa67b 1839'

# --- AC-4: the old-address scan (story C-3) ---------------------------------
#
# old_address_problems <root>   One line per file,
# `<path relative to root>: points at text CLAUDE.md no longer holds`, in
# LC_ALL=C path order, for every regular file under <root>/.claude and
# <root>/scripts with a line that holds `CLAUDE.md` and, on the same line, one
# of H154_OLD_NEEDLES (fixed strings, case-sensitive). Not scanned:
# .claude/state/**, .claude/worktrees/**, and the three files that carry the
# phrases as data (this suite, the corpus, the registry). Silent on a compliant
# tree; always returns 0.
#
# KNOWN LIMIT: a reference whose `CLAUDE.md` and needle fall on different
# lines is not seen (a control below pins that it is not).
#
# HARNESS-155 (story C-3): old_address_problems <root> [<name> <needle>...].
# With <root> alone it is the scan above, word for word. Given a <name> and
# any number of needles, it is the same scan for that name: a line holding
# <name> and, on the same line, one of the needles, every one a fixed string,
# case-sensitive, reported as `<path>: points at text <name> no longer holds`.
# The name and the needles reach awk through its environment, so nothing in
# them is an escape sequence.
H154_OLD_NEEDLES=('Two stories at once' 'worktree recipe' 'declaration line' '--fast paragraph' '`--fast` exists because')
H154_OLD_SKIP=" .claude/tests/rules-trim.test.sh .claude/tests/rules-corpus.txt .claude/tests/rules-map.conf "
old_address_problems() { # <root> [<name> <needle>...]
  local root="$1" d f name nl
  local -a dirs=() all=() files=() needles=()
  if [ "$#" -ge 2 ]; then name="$2"; shift 2; needles=("$@")
  else name="CLAUDE.md"; needles=("${H154_OLD_NEEDLES[@]}")
  fi
  for d in .claude scripts; do [ -d "$root/$d" ] && dirs+=("$d"); done
  [ "${#dirs[@]}" -gt 0 ] || return 0
  [ "${#needles[@]}" -gt 0 ] || return 0
  mapfile -t all < <(cd "$root" && find "${dirs[@]}" \( -path .claude/state -o -path .claude/worktrees \) -prune -o -type f -print 2>/dev/null | LC_ALL=C sort)
  for f in "${all[@]}"; do
    case "$H154_OLD_SKIP" in *" $f "*) continue ;; esac
    files+=("$f")
  done
  [ "${#files[@]}" -gt 0 ] || return 0
  printf -v nl '%s\n' "${needles[@]}"
  ( cd "$root" && OA_NAME="$name" OA_NEEDLES="${nl%$'\n'}" awk '
    BEGIN { name = ENVIRON["OA_NAME"]; n = split(ENVIRON["OA_NEEDLES"], nd, "\n") }
    FNR == 1 { hit = 0 }
    !hit && index($0, name) {
      for (i = 1; i <= n; i++) if (nd[i] != "" && index($0, nd[i])) {
        print FILENAME ": points at text " name " no longer holds"; hit = 1; break
      }
    }' "${files[@]}" )
  return 0
}
h154_oa() { local d="$WORK/oa-$1"; rm -rf "$d"; mkdir -p "$d/.claude/tests" "$d/scripts"; printf '%s' "$d"; }
h154_oa_line() { printf '%s: points at text CLAUDE.md no longer holds' "$1"; }

# --- AC-5, AC-6, AC-7: the CLAUDE.md side, one left_pin each ----------------

# h154_occ <needle> <text>   How many times the fixed string occurs.
h154_occ() {
  local t="$2" n=0
  [ -n "$1" ] || { printf 0; return 0; }
  while [ "${t#*"$1"}" != "$t" ]; do t="${t#*"$1"}"; n=$((n + 1)); done
  printf '%d' "$n"
}
# h154_bytes <file>   Its size in bytes with every CR removed (C-6).
h154_bytes() { local n; n="$(tr -d '\r' < "$1" | wc -c)"; printf '%d' "$((n))"; }
# h154_within <bytes> <ceiling>   `within`, or `<bytes> bytes, over <ceiling>`.
h154_within() { if [ "$1" -le "$2" ]; then printf within; else printf '%s bytes, over %s' "$1" "$2"; fi; }
# h154_file_within <root> <path> <ceiling>   h154_within for a file of the
# tree, or `file is missing`.
h154_file_within() {
  if [ -f "$1/$2" ]; then h154_within "$(h154_bytes "$1/$2")" "$3"; else printf 'file is missing'; fi
}
# h154_section <file>   `## Two stories at once` up to the next `## ` line,
# each line bracketed (so the trailing blank line is visible), CRs removed.
h154_section() {
  tr -d '\r' < "$1" | awk '/^## / { if (on) exit; if ($0 == "## Two stories at once") on = 1 } on { print "[" $0 "]" }'
}
H154_C2_WANT="$(printf '%s\n' "$H154_C2" | awk '{ print "[" $0 "]" } END { print "[]" }')"

# h154_copy <from root> <to root>   The files rules_map_problems reads, copied;
# one that is absent is not created.
h154_copy() {
  local f a
  rm -rf "$2"
  for f in CLAUDE.md "$RULES" "$RM_CORPUS" "$RM_MAP" "$RM_PROC_SH" "$RM_PROC_LIB" "$RM_PROC_MD" "$H154_SKILL"; do
    [ -f "$1/$f" ] || continue
    mkdir -p "$2/$(dirname "$f")"; cp "$1/$f" "$2/$f"
  done
  for a in $RM_AGENTS; do
    f=".claude/agents/$a.md"
    [ -f "$1/$f" ] || continue
    mkdir -p "$2/.claude/agents"; cp "$1/$f" "$2/$f"
  done
}
# h154_without <file> <first line> <last line>   Delete the lines from the
# first one EQUAL to <first line> through the next one EQUAL to <last line>.
h154_without() {
  awk -v a="$2" -v b="$3" '!on && $0 == a { on = 1 } !on { print } on && $0 == b { on = 0 }' "$1" > "$1.new" && mv "$1.new" "$1"
}

# h154_cm <label> <root>   Every HARNESS-154 assertion on CLAUDE.md's wording
# or size, each through left_pin: EXACTLY ONE assertion on every reading, the
# reading computed inside from <root> (AC-7). An empty label gives the titles
# the real tree runs under.
h154_cm() {
  local _r _l="${1:+[$1] }" _f="$2/CLAUDE.md" _t="" _d k
  _r="$(left_reading "$2" "$LEFT_SINCE_CLAUDE_MD")"
  [ -f "$_f" ] && { rm_words "$_f"; _t="$RM_T"; }
  left_pin "$_r" "${_l}AC-5: CLAUDE.md holds C-2's trigger line, naming $H154_SKILL, exactly once" \
    1 "$(h154_occ "$H154_TRIGGER" "$_t")"
  for k in "${H154_KEPT[@]}"; do
    left_pin "$_r" "${_l}AC-5: CLAUDE.md still holds \"$k\" word for word, exactly once" 1 "$(h154_occ "$k" "$_t")"
  done
  left_pin "$_r" "${_l}C-2: CLAUDE.md's ## Two stories at once is C-2's 16 lines, byte for byte, the last blank" \
    "$H154_C2_WANT" "$([ -f "$_f" ] && h154_section "$_f")"
  left_pin "$_r" "${_l}AC-6: CLAUDE.md is at most $H154_CM_CEIL bytes (PO-3; C-2 gives 10993)" \
    within "$(h154_file_within "$2" CLAUDE.md "$H154_CM_CEIL")"
  left_pin "$_r" "${_l}AC-4: no file under .claude or scripts points at text CLAUDE.md no longer holds" \
    "" "$(old_address_problems "$2")"
  _d="$WORK/h154-ptr-${1:-real}"; h154_copy "$2" "$_d"
  [ -f "$_d/CLAUDE.md" ] && h154_without "$_d/CLAUDE.md" 'Before starting a second story in a second worktree, read' '`.claude/skills/parallel-stories/SKILL.md`.'
  left_pin "$_r" "${_l}AC-5 control: a copy of the tree with the trigger line deleted from CLAUDE.md gives exactly the pointer lines, cm.two-stories' and (HARNESS-156) po.worktrees'" \
    "$H154_PTR_LINE
$H156_PTR_LINE" "$(rules_map_problems "$_d" template)"
}

# ---------------------------------------------------------------------------
describe "HARNESS-154: the pinned values are the Contract's"

assert_eq "C-5: RULE_CONSUMERS is 38 rows and is RULE_ROWS with its home column cut, row for row" \
  "38
$RULE_CONSUMERS" "$(count_lines "$RULE_CONSUMERS")
$(while IFS= read -r l; do printf '%s\n' "${l% | *}"; done <<<"$RULE_ROWS")"
assert_eq "C-2: H154_C2 and its trailing blank line are 16 lines and 781 bytes" \
  "16 781" "$(printf '%s\n\n' "$H154_C2" | awk 'END { print NR }') $(printf '%s\n\n' "$H154_C2" | wc -c | tr -d ' ')"
assert_eq "C-6, HARNESS-155 C-6, HARNESS-156 C-6: three agent ceilings are their fdaa67b baseline + 1200 and six part ceilings their fdaa67b baseline + 1500; test-developer.md, lead-po.md and part RED are their 3b20e2f size + 3700, 3000 and 600; parts GATES and rules their 6751f37 size + 2125 (HARNESS-167) and 1256" \
  "3 6 | .claude/agents/test-developer.md 13685+3700 .claude/agents/lead-po.md 18749+3000 | RED 2431+600 | GATES 13275+2125 rules 7144+1256" \
  "$(awk '$3 == "fdaa67b" && $4 == $2 + 1200 { n++ } END { print n + 0 }' <<<"$H154_FILE_CEILS") $(awk '$3 == "fdaa67b" && $4 == $2 + 1500 { n++ } END { print n + 0 }' <<<"$H154_PART_CEILS") | $(awk '$3 == "3b20e2f" { printf "%s%s %d+%d", s, $1, $2, $4 - $2; s = " " }' <<<"$H154_FILE_CEILS") | $(awk '$3 == "3b20e2f" { printf "%s%s %d+%d", s, $1, $2, $4 - $2; s = " " }' <<<"$H154_PART_CEILS") | $(awk '$3 == "6751f37" { printf "%s%s %d+%d", s, $1, $2, $4 - $2; s = " " }' <<<"$H154_PART_CEILS")"
assert_eq "C-1: OTHER_ROWS' first trigger line is H154_TRIGGER, and names the skill" \
  "pointer | cm.two-stories | $H154_SKILL | $H154_TRIGGER" "${OTHER_ROWS%%$'\n'*}"

# ---------------------------------------------------------------------------
describe "HARNESS-154 AC-1: every moved paragraph is given to everyone who acts on it"

# The real-tree half is HARNESS-153 AC-7's two assertions below (both
# readings). The control is a copy of the real tree with cm.run.fast's
# paragraph removed from the feature-developer's file alone, read as adopted
# so that it holds on every tree: the file is one a refresh replaces.
d="$WORK/h154-ac1"; h154_copy "$REPO_ROOT" "$d"
h154_without "$d/$H154_FD" "$H154_FAST_FIRST" "$H154_FAST_LAST"
assert_eq "AC-1 control: the real tree with cm.run.fast's paragraph removed from $H154_FD alone gives exactly one line, its consumer not given the rule's homes" \
  "$H154_FAST_LINE" "$(rules_map_problems "$d" adopted)"

# ---------------------------------------------------------------------------
describe "HARNESS-154 AC-2: the consumers did not shrink"

h154_cut() { local l; while IFS= read -r l; do [ -n "$l" ] && printf '%s\n' "${l% | *}"; done <<<"$1"; }
assert_eq "AC-2: the real registry's consumer column is RULE_CONSUMERS (HARNESS-153's as merged), all 38 rows" \
  "$RULE_CONSUMERS" "$(h154_cut "$(rules_map_rows "$REPO_ROOT")")"
assert_eq "AC-2: the four unclear rules of CLAUDE.md still have CLAUDE.md as their only home" \
  "$UNCLEAR_CM_ROWS" "$(rules_map_rows "$REPO_ROOT" | awk -F ' [|] ' '$2 == "unclear" && substr($1, 1, 3) == "cm." { print }')"
d="$WORK/h154-ac2"; rm -rf "$d"; mkdir -p "$d/.claude/tests"; cp "$REPO_ROOT/$RM_MAP" "$d/$RM_MAP"
subst "$d/$RM_MAP" 'orchestrator:GATES, role:test-developer, role:lead-po' 'orchestrator:GATES, role:lead-po'
want="$(rm_swap 'cm.run.suites | orchestrator:GATES, role:test-developer, role:lead-po' 'cm.run.suites | orchestrator:GATES, role:lead-po' "$RULE_CONSUMERS")"
assert_eq "AC-2 control: the expectation differs from RULE_CONSUMERS in exactly one row" \
  "1" "$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$RULE_CONSUMERS") | awk '/^</ { n++ } END { print n + 0 }')"
assert_eq "AC-2 control: a copy of the registry with role:test-developer removed from cm.run.suites no longer equals RULE_CONSUMERS: it differs in exactly that row" \
  "$want" "$(h154_cut "$(rules_map_rows "$d")")"
cp "$REPO_ROOT/$RM_MAP" "$d/$RM_MAP"
awk -F '|' 'BEGIN { OFS = "|" } { if ($1 ~ /^rule *$/ && $2 ~ /^ *cm[.]run[.]queue *$/) $4 = $4 ", .claude/agents/lead-po.md"; print }' "$d/$RM_MAP" > "$d/$RM_MAP.new" && mv "$d/$RM_MAP.new" "$d/$RM_MAP"
assert_eq "AC-2 control: a copy of the registry giving cm.run.queue a second home is no longer the four rows" \
  "$(rm_swap 'cm.run.queue | unclear | CLAUDE.md' 'cm.run.queue | unclear | CLAUDE.md, .claude/agents/lead-po.md' "$UNCLEAR_CM_ROWS")" \
  "$(rules_map_rows "$d" | awk -F ' [|] ' '$2 == "unclear" && substr($1, 1, 3) == "cm." { print }')"

# ---------------------------------------------------------------------------
describe "HARNESS-154 AC-4: nothing points at the old place"

d="$(h154_oa control)"; printf '%s\n' 'see `CLAUDE.md`, "Two stories at once"' > "$d/.claude/x.md"
assert_eq "AC-4 control: a fixture file holding the line see \`CLAUDE.md\`, \"Two stories at once\" gives exactly one line" \
  "$(h154_oa_line .claude/x.md)" "$(old_address_problems "$d")"
d="$(h154_oa each)"
printf '%s\n' 'the worktree recipe in CLAUDE.md' > "$d/scripts/a.sh"
printf '%s\n' "CLAUDE.md's declaration line 2" > "$d/.claude/tests/b.test.sh"
printf '%s\n' "CLAUDE.md's --fast paragraph alone" > "$d/.claude/c.md"
printf '%s\n' 'CLAUDE.md: "`--fast` exists because RED"' > "$d/scripts/d.sh"
printf '%s\n' 'CLAUDE.md, Two stories at once' > "$d/.claude/tests/a.conf"
assert_eq "AC-4: each of C-3's five needles, on a line with CLAUDE.md, is one line per file, in LC_ALL=C path order (.claude before scripts)" \
  "$(h154_oa_line .claude/c.md)
$(h154_oa_line .claude/tests/a.conf)
$(h154_oa_line .claude/tests/b.test.sh)
$(h154_oa_line scripts/a.sh)
$(h154_oa_line scripts/d.sh)" "$(old_address_problems "$d")"
d="$(h154_oa twice)"; printf '%s\n' 'CLAUDE.md, Two stories at once' 'x' 'the worktree recipe in CLAUDE.md' > "$d/scripts/a.sh"
assert_eq "AC-4: two old addresses in one file are one line" "$(h154_oa_line scripts/a.sh)" "$(old_address_problems "$d")"
d="$(h154_oa crlf)"; printf 'x\r\nthe worktree recipe in CLAUDE.md\r\n' > "$d/scripts/a.sh"
assert_eq "AC-4: a CRLF file is scanned the same" "$(h154_oa_line scripts/a.sh)" "$(old_address_problems "$d")"
d="$(h154_oa no-cm)"; printf '%s\n' 'see "Two stories at once" in the skill' 'the worktree recipe' > "$d/scripts/a.sh"
assert_eq "AC-4: a needle on a line without CLAUDE.md is not an old address" "" "$(old_address_problems "$d")"
d="$(h154_oa split)"; printf '%s\n' 'see CLAUDE.md,' '"Two stories at once"' > "$d/scripts/a.sh"
assert_eq "AC-4, C-3 known limit: CLAUDE.md and the needle on different lines are not seen" "" "$(old_address_problems "$d")"
d="$(h154_oa case)"; printf '%s\n' 'CLAUDE.md, two stories at once' 'CLAUDE.md: the Worktree Recipe' > "$d/scripts/a.sh"
assert_eq "AC-4: the needles are case-sensitive" "" "$(old_address_problems "$d")"
d="$(h154_oa cm-only)"; printf '%s\n' 'One worktree, one story, one lock (CLAUDE.md)' > "$d/scripts/a.sh"
assert_eq "AC-4: CLAUDE.md with a rule that stays (.claude/hooks/lib.sh's shape) is not an old address" "" "$(old_address_problems "$d")"
d="$(h154_oa skipped)"; mkdir -p "$d/.claude/state" "$d/.claude/worktrees/w/scripts" "$d/docs"
for f in .claude/state/a.log .claude/worktrees/w/scripts/a.sh .claude/tests/rules-trim.test.sh .claude/tests/rules-corpus.txt .claude/tests/rules-map.conf docs/a.md; do
  printf '%s\n' 'CLAUDE.md, Two stories at once' > "$d/$f"
done
assert_eq "AC-4: state, worktrees, the three data files and anything outside .claude and scripts are not scanned" "" "$(old_address_problems "$d")"
printf '%s\n' 'CLAUDE.md, Two stories at once' > "$d/.claude/tests/rules-trim.test.sh.orig"
assert_eq "AC-4 control: the same tree plus a file beside an excluded one, under another name, is one line" \
  "$(h154_oa_line .claude/tests/rules-trim.test.sh.orig)" "$(old_address_problems "$d")"
d="$WORK/oa-empty"; rm -rf "$d"; mkdir -p "$d"
assert_eq "AC-4: a tree with neither .claude nor scripts is silent" "" "$(old_address_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-154 AC-5: the pointer says when, and the skill says it too"

assert_eq "AC-5 (C-2): $H154_SKILL's frontmatter names it parallel-stories" \
  1 "$([ -f "$REPO_ROOT/$H154_SKILL" ] && tr -d '\r' < "$REPO_ROOT/$H154_SKILL" | awk 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } $0 == "name: parallel-stories" { n++ } END { print n + 0 }' || printf 'file is missing')"
assert_eq "AC-5 (C-2): $H154_SKILL's description says when to read it, in the trigger line's words" \
  yes "$([ -f "$REPO_ROOT/$H154_SKILL" ] && tr -d '\r' < "$REPO_ROOT/$H154_SKILL" | awk 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } substr($0, 1, 12) == "description:" && index($0, "before starting a second story in a second worktree") { y = 1 } END { print (y ? "yes" : "no") }' || printf 'file is missing')"

d="$(h154_oa kept)"; printf '%s\n' "$H154_C2" '' > "$d/CLAUDE.md"
assert_eq "AC-5: C-2's text holds each of the three kept rules exactly once" \
  "1 1 1" "$(rm_words "$d/CLAUDE.md"; for k in "${H154_KEPT[@]}"; do printf '%s ' "$(h154_occ "$k" "$RM_T")"; done | sed 's/ $//')"
assert_eq "AC-5: C-2's text holds the trigger line exactly once, normalised as the registry's pointer row is" \
  "1" "$(rm_words "$d/CLAUDE.md"; h154_occ "$H154_TRIGGER" "$RM_T")"
assert_eq "C-2: the section reader gives C-2's text back from a file holding it" \
  "$H154_C2_WANT" "$(printf '# x\n\n%s\n\n## Where things live\n' "$H154_C2" > "$d/CLAUDE.md"; h154_section "$d/CLAUDE.md")"
assert_eq "C-2 control: the same file with one more line in the section does not" \
  "differs" "$(printf '# x\n\n%s\n\nmore\n\n## Where things live\n' "$H154_C2" > "$d/CLAUDE.md"; [ "$(h154_section "$d/CLAUDE.md")" != "$H154_C2_WANT" ] && printf differs)"
assert_eq "AC-5 control: a rule doubled is counted twice" \
  "2" "$(h154_occ "${H154_KEPT[0]}" "${H154_KEPT[0]} and again ${H154_KEPT[0]}")"

# ---------------------------------------------------------------------------
describe "HARNESS-154 AC-6: the saving, and the bytes went to their consumers"

d="$WORK/h154-bytes"; rm -rf "$d"; mkdir -p "$d"
printf '%*s' 11300 '' > "$d/at"; printf '%*s' 11301 '' > "$d/over"
awk 'BEGIN { for (i = 0; i < 113; i++) { s = sprintf("%099d", i); printf "%s\r\n", s } }' > "$d/crlf"
assert_eq "AC-6 control: a file of 11301 bytes is over 11300, one of 11300 is within" \
  "11301 bytes, over 11300 | within" "$(h154_file_within "$d" over 11300) | $(h154_file_within "$d" at 11300)"
assert_eq "AC-6, C-6: bytes are counted with CRs removed: 113 CRLF lines of 100 bytes are 11300" \
  "within 11300" "$(h154_file_within "$d" crlf 11300) $(h154_bytes "$d/crlf")"

# HARNESS-155 (C-4): the allowance and the commit are the row's own, so a
# HARNESS-154 row keeps its title word for word.
while read -r f base at ceil; do
  assert_eq "AC-6: $f grew by at most $((ceil - base)) bytes over its $base at $at (ceiling $ceil)" \
    within "$(h154_file_within "$REPO_ROOT" "$f" "$ceil")"
done <<<"$H154_FILE_CEILS"

# A part's size: procedure.sh's output for it in a stub root, as
# rm_read_parts builds one (HARNESS-153 C-5), counted with CRs removed.
h154_parts_root() { # <root> <stub dir>
  rm -rf "$2"; mkdir -p "$2/scripts" "$2/.claude/hooks" "$2/.claude/harness" "$2/docs/backlog/stories"
  rm_copy "$1/$RM_PROC_SH" "$2/$RM_PROC_SH"; rm_copy "$1/$RM_PROC_LIB" "$2/$RM_PROC_LIB"; rm_copy "$1/$RM_PROC_MD" "$2/$RM_PROC_MD"
  printf -- '---\nid: %s\ntype: feature\nphase: PLANNED\n---\n' "$RM_STUB" > "$2/docs/backlog/stories/$RM_STUB.md"
}
h154_part_within() { # <stub dir> <part> <ceiling>
  local o="$WORK/h154-part.out"
  bash "$1/$RM_PROC_SH" "$RM_STUB" --parts "$2" > "$o" 2>/dev/null
  if [ "$(head -c "${#RM_OPEN}" "$o")" = "$RM_OPEN" ]; then printf 'procedure.sh printed every block'; return 0; fi
  h154_within "$(h154_bytes "$o")" "$3"
}
h154_parts_root "$REPO_ROOT" "$WORK/h154-parts"
while read -r p base at ceil; do
  assert_eq "AC-6: procedure part $p grew by at most $((ceil - base)) bytes over its $base at $at (ceiling $ceil)" \
    within "$(h154_part_within "$WORK/h154-parts" "$p" "$ceil")"
done <<<"$H154_PART_CEILS"
d="$WORK/h154-parts-big"; h154_parts_root "$REPO_ROOT" "$d"
awk '{ print } /^\*\*RED → GREEN\.\*\*/ && !done { for (i = 0; i < 20; i++) print "padding padding padding padding padding padding padding padding padding padding"; done = 1 }' \
  "$REPO_ROOT/$RM_PROC_MD" > "$d/$RM_PROC_MD"
# HARNESS-155: the ceiling is read from the table (3031 since that story).
h154_red_ceil="$(awk '$1 == "RED" { print $4 }' <<<"$H154_PART_CEILS")"
assert_eq "AC-6 control: the RED part (the RED → GREEN block) with 1,600 bytes added is over its ceiling" \
  "over" "$(r="$(h154_part_within "$d" RED "$h154_red_ceil")"; case "$r" in *", over $h154_red_ceil") printf over ;; *) printf '%s' "$r" ;; esac)"

# ---------------------------------------------------------------------------
describe "HARNESS-154 AC-5, AC-6, AC-4 over the real CLAUDE.md, and AC-7: one assertion each on every reading"

n0=$((_pass + _fail))
h154_cm "" "$REPO_ROOT"
h154_real="$((_pass + _fail - n0))"

d="$WORK/h154-boot"; rm -rf "$d"; mkdir -p "$d/.claude/harness"
printf 'BOOTSTRAPPED=yes\n' > "$d/.claude/harness/project.conf"; printf '# house rules\n' > "$d/CLAUDE.md"
f0=$_fail; n0=$((_pass + _fail)); h154_cm bootstrapped-fixture "$d"; h154_boot="$((_pass + _fail - n0)) $((_fail - f0))"
d="$WORK/h154-adopted"; rm -rf "$d"; mkdir -p "$d"
f0=$_fail; n0=$((_pass + _fail)); h154_cm adopted-fixture "$d"; h154_adopted="$((_pass + _fail - n0)) $((_fail - f0))"
assert_eq "AC-7: h154_cm executes 8 assertions on the real tree, on a bootstrapped tree and on an adopted one (CLAUDE.md absent), failing none on the last two (real | bootstrapped n failed | adopted n failed)" \
  "8 | 8 0 | 8 0" "$h154_real | $h154_boot | $h154_adopted"
assert_eq "AC-7, C-7: LEFT_SINCE_CLAUDE_MD is HARNESS-154, and this tree reads template by it" \
  "HARNESS-154 template" "$LEFT_SINCE_CLAUDE_MD $(left_reading "$REPO_ROOT" "$LEFT_SINCE_CLAUDE_MD")"

d="$WORK/h154-boot-agent"; rm -rf "$d"; mkdir -p "$d/.claude/harness" "$d/.claude/agents"
printf 'BOOTSTRAPPED=yes\n' > "$d/.claude/harness/project.conf"
printf '%*s' 12241 '' > "$d/$H154_FD"
assert_eq "AC-7 control: on a bootstrapped tree an agent file over its ceiling is still judged (the agent files are not the project's own)" \
  "bootstrapped | 12241 bytes, over 12240" "$(left_reading "$d" "$LEFT_SINCE_CLAUDE_MD") | $(h154_file_within "$d" "$H154_FD" 12240)"


# ===========================================================================
# HARNESS-155. rules.md keeps what every agent needs, and five rules move to
# the role and phase that act on them (story C-1): ru.bootstrap and ru.models
# to lead-po.md, ru.classify, ru.red-manifest and ru.red-manifest.stop to
# test-developer.md, ru.models to the procedure's `rules` part and
# ru.red-manifest.stop to its RED part, each word for word. The registry
# rows (RULE_ROWS) are the move and HARNESS-153's check holds it (AC-1, AC-4);
# the openers and pointers follow the text (AC-3, AC-5, in the HARNESS-087
# block above); below are the controls on copies of the real tree, the
# consumers that may not move (AC-2), the old addresses (AC-6) and the bytes
# (AC-7). Every constant is the story's Contract, read out. No assertion here
# goes through left_pin (C-7): rules.md, procedure.md and the agent files are
# replaced by a refresh, so they are judged on every reading.
# ===========================================================================

# AC-7, C-6, PO-4 (settled: read out). C-2 gives 18171 bytes and 276 lines;
# the line bound is CAP, above.
H155_RU_CEIL=18500
# AC-1's control line: rules_map_problems' own message, whole, homes in C-1's
# order.
H155_STOP_LINE='ru.red-manifest.stop: orchestrator:RED is not given .claude/agents/test-developer.md, procedure:RED'
# ru.red-manifest.stop's paragraph, first and last line, as rules.md holds it
# today and every home holds it after the move (DV-1's mutate.sh range).
H155_STOP_FIRST='**When RED needs something the manifest cannot carry, it stops and says so.**'
H155_STOP_LAST='exactly the condition under which an agent invents one.'
# AC-2 (PO-3): the rows that may not move, in rules_map_rows' shape and
# registry order.
H155_STAY_ROWS='ru.portability | unclear | rules.md
ru.history | reference | rules.md
ru.mutation-budget | unclear | rules.md'
# AC-4: the eight rules that stay, 39 units.
H155_STAY_RULES='ru.path-ownership ru.portability ru.models.why ru.phase-permissions ru.non-negotiables ru.history ru.mutation-budget ru.reporting'
# AC-4's control: ru.non-negotiables/5, first and last line in rules.md.
H155_NN5_FIRST='  Three defences, cheapest first: anchor the match'
H155_NN5_LAST='  load-bearing whether or not it looks it.'
# C-3: the old addresses of the moved paragraphs, on a line naming rules.md.
H155_OLD_NEEDLES=('RED may declare' 'test dependency' 'manifest cannot carry' 'Lockfiles are permitted' '__probe_' 'for classify.sh' 'test that needs' 'roles split by kind' 'GREEN and GATES never move' '**The per-phase plan' 'only time the Lead PO')
# AC-6: the sentence the five agent files cite, and what keeps it true of
# rules.md: ru.models.why's sentence, and C-2's words.
H155_CITE='`.claude/harness/rules.md` says why, and says that the orchestrator records the model it actually resolved'
H155_RECORDS='records the model each dispatch resolved to'

# h155_copy <from root> <to root>   h154_copy's files, plus the two
# rules_trim_problems reads besides them (cases.md and tdd-cycle's SKILL.md).
h155_copy() {
  local f
  h154_copy "$1" "$2"
  for f in "$CASES" "$SKILL"; do
    [ -f "$1/$f" ] || continue
    mkdir -p "$2/$(dirname "$f")"; cp "$1/$f" "$2/$f"
  done
}
# h155_cut <file> <first> <last>   Delete the lines from the first one BEGINNING
# with <first> through the next one EQUAL to <last>.
h155_cut() {
  awk -v a="$2" -v b="$3" '!on && substr($0, 1, length(a)) == a { on = 1 } !on { print } on && $0 == b { on = 0 }' "$1" > "$1.new" && mv "$1.new" "$1"
}
h155_oa_line() { printf '%s: points at text rules.md no longer holds' "$1"; }
h155_oa() { old_address_problems "$1" rules.md "${H155_OLD_NEEDLES[@]}"; }

# ---------------------------------------------------------------------------
describe "HARNESS-155: the pinned values are the Contract's"

assert_eq "C-3: eleven old-address needles for rules.md; AC-4: the eight rules that stay are 39 units of RULE_UNITS" \
  "11 | 8 39" "${#H155_OLD_NEEDLES[@]} | $(awk -v keep=" $H155_STAY_RULES " 'index(keep, " " $1 " ") { r++; u += $2 } END { print r + 0, u + 0 }' <<<"$RULE_UNITS")"
assert_eq "AC-4: in RULE_ROWS each of the eight rules that stay has rules.md as its only home" \
  "8" "$(awk -F ' [|] ' -v keep=" $H155_STAY_RULES " 'index(keep, " " $1 " ") && $3 == "rules.md" { n++ } END { print n + 0 }' <<<"$RULE_ROWS")"
assert_eq "C-1: RULE_ROWS homes the five moved rules in C-1's homes, in C-1's order, and nothing of them in rules.md" \
  "ru.bootstrap | .claude/agents/lead-po.md
ru.classify | .claude/agents/test-developer.md
ru.models | procedure:rules, .claude/agents/lead-po.md
ru.red-manifest | .claude/agents/test-developer.md
ru.red-manifest.stop | .claude/agents/test-developer.md, procedure:RED" \
  "$(awk -F ' [|] ' '$1 == "ru.bootstrap" || $1 == "ru.classify" || $1 == "ru.models" || $1 == "ru.red-manifest" || $1 == "ru.red-manifest.stop" { print $1 " | " $3 }' <<<"$RULE_ROWS")"

# ---------------------------------------------------------------------------
describe "HARNESS-155 AC-1: every moved paragraph is given to everyone who acts on it"

# The real-tree half is HARNESS-153 AC-7's two assertions above (both
# readings). The control is a copy of the real tree with ru.red-manifest.stop's
# paragraph removed from procedure.md alone, read as adopted so that it holds
# on every tree: procedure.md is one a refresh replaces.
d="$WORK/h155-ac1"; h154_copy "$REPO_ROOT" "$d"
h154_without "$d/$RM_PROC_MD" "$H155_STOP_FIRST" "$H155_STOP_LAST"
assert_eq "AC-1 control: the real tree with ru.red-manifest.stop's paragraph removed from procedure.md alone gives exactly one line, orchestrator:RED not given the rule's homes" \
  "$H155_STOP_LINE" "$(rules_map_problems "$d" adopted)"

# ---------------------------------------------------------------------------
describe "HARNESS-155 AC-2: the consumers did not shrink, and three rules may not move"

# The consumer column is HARNESS-154's AC-2 assertion above, unchanged
# (RULE_CONSUMERS). The control here takes a consumer away from a rule this
# story moves.
assert_eq "AC-2 (PO-3): ru.portability, ru.history and ru.mutation-budget still have rules.md as their only home" \
  "$H155_STAY_ROWS" "$(rules_map_rows "$REPO_ROOT" | awk -F ' [|] ' '$1 == "ru.portability" || $1 == "ru.history" || $1 == "ru.mutation-budget" { print }')"
d="$WORK/h155-ac2"; rm -rf "$d"; mkdir -p "$d/.claude/tests"; cp "$REPO_ROOT/$RM_MAP" "$d/$RM_MAP"
awk -F '|' 'BEGIN { OFS = "|" } { if ($1 ~ /^rule *$/ && $2 ~ /^ *ru[.]models *$/) sub(/, role:lead-po/, "", $3); print }' "$d/$RM_MAP" > "$d/$RM_MAP.new" && mv "$d/$RM_MAP.new" "$d/$RM_MAP"
want="$(rm_swap 'ru.models | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW, role:lead-po' 'ru.models | orchestrator:PLANNED, orchestrator:RED, orchestrator:GREEN, orchestrator:GATES, orchestrator:REVIEW' "$RULE_CONSUMERS")"
assert_eq "AC-2 control: the expectation differs from RULE_CONSUMERS in exactly the ru.models row" \
  "ru.models" "$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$RULE_CONSUMERS") | awk '/^</ { n++; r = $2 } END { print (n == 1 ? r : n " rows") }')"
assert_eq "AC-2 control: a copy of the registry with role:lead-po removed from ru.models no longer equals RULE_CONSUMERS: it differs in exactly that row" \
  "$want" "$(h154_cut "$(rules_map_rows "$d")")"
cp "$REPO_ROOT/$RM_MAP" "$d/$RM_MAP"
awk -F '|' 'BEGIN { OFS = "|" } { if ($1 ~ /^rule *$/ && $2 ~ /^ *ru[.]history *$/) $4 = $4 ", .claude/agents/lead-po.md"; print }' "$d/$RM_MAP" > "$d/$RM_MAP.new" && mv "$d/$RM_MAP.new" "$d/$RM_MAP"
assert_eq "AC-2 control: a copy of the registry giving ru.history a second home is no longer the three rows" \
  "$(rm_swap 'ru.history | reference | rules.md' 'ru.history | reference | rules.md, .claude/agents/lead-po.md' "$H155_STAY_ROWS")" \
  "$(rules_map_rows "$d" | awk -F ' [|] ' '$1 == "ru.portability" || $1 == "ru.history" || $1 == "ru.mutation-budget" { print }')"

# ---------------------------------------------------------------------------
describe "HARNESS-155 AC-3: the opening lines follow the text"

# The real-tree and fixture halves are in the HARNESS-087 block above. The
# control is a copy of the real tree, so the opener is pinned where GREEN
# pastes it and not only where a fixture says it is.
d="$WORK/h155-ac3"; h155_copy "$REPO_ROOT" "$d"
subst "$d/$H155_TD" '**RED may declare a test dependency, and only a test dependency.**' '**RED may declare test dependencies, and only those.**'
assert_eq "AC-3 control: the real tree with the opener \"**RED may declare a test dependency, and only a test dependency.**\" reworded in test-developer.md gives exactly one line" \
  '.claude/agents/test-developer.md: missing line "**RED may declare a test dependency, and only a test dependency.**"' \
  "$(rules_trim_problems "$d")"

# ---------------------------------------------------------------------------
describe "HARNESS-155 AC-4: everything that stays is still in rules.md"

# The real-tree half is HARNESS-153 AC-7's two assertions above: a staying
# unit lost from rules.md is a line there. The control cuts one, on a copy.
d="$WORK/h155-ac4"; h154_copy "$REPO_ROOT" "$d"
h155_cut "$d/$RULES" "$H155_NN5_FIRST" "$H155_NN5_LAST"
assert_eq "AC-4 control: the real tree with \"Three defences, cheapest first\" to \"load-bearing whether or not it looks it.\" cut from rules.md gives exactly one line" \
  "ru.non-negotiables/5: not in rules.md" "$(rules_map_problems "$d" adopted)"

# ---------------------------------------------------------------------------
describe "HARNESS-155 AC-6: nothing points at the old place"

assert_eq "AC-6: no file under .claude or scripts points at text rules.md no longer holds" \
  "" "$(h155_oa "$REPO_ROOT")"

d="$(h154_oa h155-control)"; printf '%s\n' '`rules.md`, "RED may declare a test dependency"' > "$d/.claude/x.md"
assert_eq "AC-6 control: a fixture file holding the line \`rules.md\`, \"RED may declare a test dependency\" gives exactly one line" \
  "$(h155_oa_line .claude/x.md)" "$(h155_oa "$d")"

d="$(h154_oa h155-each)"
i=0; want=""
for n in "${H155_OLD_NEEDLES[@]}"; do
  i=$((i + 1)); printf -v nf 'scripts/n%02d.sh' "$i"; printf 'see rules.md: %s\n' "$n" > "$d/$nf"
  want="$want${want:+$'\n'}$(h155_oa_line "$nf")"
done
assert_eq "AC-6, C-3: each of the eleven needles, on a line with rules.md, is one line per file, in LC_ALL=C path order" \
  "$want" "$(h155_oa "$d")"

d="$(h154_oa h155-two-names)"
printf '%s\n' 'CLAUDE.md, Two stories at once' > "$d/scripts/a.sh"
printf '%s\n' 'rules.md: a test that needs this answer asks for it' > "$d/scripts/b.sh"
printf '%s\n' 'CLAUDE.md: a test that needs this answer' 'rules.md, Two stories at once' > "$d/scripts/c.sh"
assert_eq "C-3: one argument is HARNESS-154's scan, unchanged; a name and needles scan for that name alone (one-argument | rules.md)" \
  "$(h154_oa_line scripts/a.sh) | $(h155_oa_line scripts/b.sh)" "$(old_address_problems "$d") | $(h155_oa "$d")"

d="$(h154_oa h155-quiet)"
printf '%s\n' 'see test-developer.md: RED may declare a test dependency' 'rules.md: red may declare' 'rules.md, "Reporting to the user"' > "$d/scripts/a.sh"
printf '%s\n' 'rules.md, "A test' 'that needs this answer asks for it"' > "$d/scripts/b.sh"
printf '%s\n' 'rules.md' > "$d/scripts/c.sh"
assert_eq "AC-6, C-3: a needle without rules.md, a needle in another case, a section that stays, a citation split over two lines (the known limit) and rules.md alone are not old addresses" \
  "" "$(h155_oa "$d")"
assert_eq "C-3: a name given with no needles finds nothing" "" "$(old_address_problems "$d" rules.md)"

d="$(h154_oa h155-escape)"; printf '%s\n' 'rules.md: **The per-phase plan' > "$d/scripts/a.sh"; printf '%s\n' 'rules.md: *The per-phase plan' > "$d/scripts/b.sh"
assert_eq "C-3: a needle is a fixed string: \`**The per-phase plan\` matches itself and not a line with one star" \
  "$(h155_oa_line scripts/a.sh)" "$(h155_oa "$d")"

# The sentence the five agent files cite stays true of rules.md.
for a in $RM_AGENTS; do
  assert_eq "AC-6: .claude/agents/$a.md still cites $H155_CITE" \
    1 "$(rm_words "$REPO_ROOT/.claude/agents/$a.md"; h154_occ "$H155_CITE" "$RM_T")"
done
h155_why="$(awk -F '\t' '$1 == "ru.models.why/1" { print $2 }' "$REPO_ROOT/$RM_CORPUS" | tr -d '\r')"
assert_eq "AC-6: rules.md holds ru.models.why's sentence (\"Every definition in .claude/agents/ declares model: ...\") and C-2's \"$H155_RECORDS\", each exactly once" \
  "1 1" "$(rm_words "$REPO_ROOT/$RULES"; printf '%s %s' "$(h154_occ "$h155_why" "$RM_T")" "$(h154_occ "$H155_RECORDS" "$RM_T")")"
d="$WORK/h155-why"; rm -rf "$d"; mkdir -p "$d"; printf '%s\n' 'The per-phase plan is models.conf, and the orchestrator' 'records the model each dispatch' 'resolved to, by name.' > "$d/r.md"
assert_eq "AC-6 control: C-2's words are found wrapped across lines, and ru.models.why's sentence is not found in a file without it" \
  "1 0" "$(rm_words "$d/r.md"; printf '%s %s' "$(h154_occ "$H155_RECORDS" "$RM_T")" "$(h154_occ "$h155_why" "$RM_T")")"

# ---------------------------------------------------------------------------
describe "HARNESS-155 AC-7: the saving, and where the bytes went"

# The homes' ceilings are HARNESS-154's AC-6 rows above, four of them raised
# (PO-2); the line bound is CAP, in HARNESS-087's AC-1.
assert_eq "AC-7: rules.md is at most $H155_RU_CEIL bytes (PO-4; C-2 gives 18171)" \
  within "$(h154_file_within "$REPO_ROOT" "$RULES" "$H155_RU_CEIL")"
d="$WORK/h155-bytes"; rm -rf "$d"; mkdir -p "$d"
printf '%*s' "$H155_RU_CEIL" '' > "$d/at"; printf '%*s' "$((H155_RU_CEIL + 1))" '' > "$d/over"
assert_eq "AC-7 control: a file of 18501 bytes is over 18500, one of 18500 is within" \
  "18501 bytes, over 18500 | within" "$(h154_file_within "$d" over "$H155_RU_CEIL") | $(h154_file_within "$d" at "$H155_RU_CEIL")"
got=""
while read -r f base at ceil; do
  [ "$at" = 3b20e2f ] || continue
  printf '%*s' "$((ceil + 1))" '' > "$d/over"; printf '%*s' "$ceil" '' > "$d/at"
  got="$got${got:+ | }${f##*/} $(h154_file_within "$d" over "$ceil"), $(h154_file_within "$d" at "$ceil")"
done <<<"$H154_FILE_CEILS"
assert_eq "AC-7 control: one byte over each raised agent-file ceiling is over it, the ceiling itself within" \
  "test-developer.md 17386 bytes, over 17385, within | lead-po.md 21750 bytes, over 21749, within" "$got"


# ===========================================================================
# HARNESS-156. The orchestrating rules leave lead-po.md for the procedure
# parts of the phases that act on them, and po.worktrees for the
# parallel-stories skill (story C-2). The registry rows (RULE_ROWS,
# OTHER_ROWS) are the move and HARNESS-153's check holds it: its two real-tree
# assertions above are AC-2's, red until GREEN moves the text. Below: the
# corpus (AC-1), the controls on copies of the real tree (AC-2), what
# lead-po.md keeps (AC-4, C-4), the bytes (AC-5) and the old address (AC-6).
# Every constant is the story's Contract, read out (C-2, C-6), not measured.
# No assertion goes through left_pin: lead-po.md, procedure.md and the skill
# are replaced by a refresh, so they are judged on every reading.
# ===========================================================================

H156_PO=".claude/agents/lead-po.md"
# C-2's unit table, read out: `<unit id>|<normalised bytes>|<opening words>`.
# Bytes are counted as C-2 counts them, LC_ALL=C.
H156_UNITS='po.orch.dispatch/1|265|For each phase, dispatch the specialist
po.orch.dispatch/2|28|- the story id and file path
po.orch.dispatch/3|59|- the acceptance criteria, restated
po.orch.dispatch/4|356|- the story'"'"'s `## Contract`
po.orch.dispatch/5|31|- the relevant wiki constraints
po.orch.dispatch/6|45|- the exact command to run its tests or gates
po.orch.dispatch/7|195|Dispatch each one on the model
po.orch.dispatch/8|555|**Record the resolved model of every dispatch in the story**
po.orch.lock/1|447|Between phases, move the lock
po.orch.close/1|367|When a story closes, and at the end of every run
po.orch.long-runs/1|1274|The two long runs
po.orch.claim/1|142|Verification is a ladder
po.orch.claim/2|666|- **A report of success is a claim.**
po.orch.adjudicate/1|1099|- **A claim that the contract is wrong is adjudicated by a fresh dispatch
po.orch.mutation/1|736|- **A claim that the suite is rigorous is checked by a mutation you run.**
po.orch.discovery/1|365|- **A claim about what a runner discovers is checked by running the runner.**
po.orch.required-gates/1|225|When a story'"'"'s acceptance criteria can only be checked by a gate marked `optional`
po.worktrees/1|288|**Parallelism is a capability, not the default.**
po.worktrees/2|203|When the user has more than one worktree
po.worktrees/3|792|**Choosing what runs together.**
po.worktrees/4|671|**Dispatching into a worktree.**
po.worktrees/5|657|**When one fails a gate.**
po.worktrees/6|1474|**Two PRs at REVIEW.**'
# AC-2's control on today's defect (C-2, PO-7): with lead-po.md every new
# rule's only home, one line per consumer that is not role:lead-po, in
# registry order: 26.
H156_DEFECT="$(for r in dispatch lock; do for p in PLANNED RED GREEN GATES REVIEW; do printf 'po.orch.%s: orchestrator:%s is not given %s\n' "$r" "$p" "$H156_PO"; done; done
printf 'po.orch.close: orchestrator:REVIEW is not given %s\n' "$H156_PO"
for p in GREEN GATES; do printf 'po.orch.long-runs: orchestrator:%s is not given %s\n' "$p" "$H156_PO"; done
for p in PLANNED RED GREEN GATES; do printf 'po.orch.claim: orchestrator:%s is not given %s\n' "$p" "$H156_PO"; done
for p in PLANNED RED GREEN GATES REVIEW; do printf 'po.orch.adjudicate: orchestrator:%s is not given %s\n' "$p" "$H156_PO"; done
printf 'po.orch.mutation: orchestrator:GATES is not given %s\n' "$H156_PO"
printf 'po.orch.discovery: orchestrator:GATES is not given %s\n' "$H156_PO"
printf 'po.orch.required-gates: orchestrator:PLANNED is not given %s\n' "$H156_PO"
printf 'po.worktrees: on-event:second-worktree is not given %s\n' "$H156_PO")"
# AC-2's control on the GREEN part (PO-7's second shape: po.orch.claim/2 has
# a `changed` row for procedure:GREEN, whose needle is GREEN → GATES step 4).
# The control deletes step 4 by its first and last line, as procedure.md holds
# them at 6751f37; GREEN leaves step 4 as it is.
H156_GREEN_LINE='po.orch.claim/2: its changed text is not in procedure:GREEN'
H156_STEP4_FIRST='4. `bash scripts/attest.sh check -- bash scripts/gates.sh`. `fresh` with'
H156_STEP4_LAST="   \`- GATES (<date>): GREEN's full gate run stands, tree <hash>; not run again.\`"
# AC-4's control, and DV-1's line: rules_map_problems' own messages, whole.
H156_RG_LINE="po.orch.required-gates: role:lead-po is not given $H156_PO, procedure:PLANNED"
H156_DISC_LINE="po.orch.discovery: orchestrator:GATES is not given $H156_PO, procedure:GATES"
# AC-4, C-4 (PO-4): lead-po.md's ## headings after the move, in order.
H156_HEADINGS='You write
Skills you rely on
Interviewing
Decomposing
When you are dispatched inside a story
Rules you share with the orchestrator
When you are blocked'
H156_SHARED='## Rules you share with the orchestrator'
H156_DISPATCHED='## When you are dispatched inside a story'
H156_KEPT=(cm.run.suites/1 po.orch.discovery/1 po.orch.required-gates/1)
# AC-5, C-6 (settled: read out, measured on 6751f37).
H156_PO_BASE=21519
H156_PO_SAVE=9500
H156_PHASE_GROW=2500
# HARNESS-167 (C-6, PO-8, decided by the user 2026-12-26): a story at GATES is
# shown 848 bytes more, 28787 to 29635 measured, past HARNESS-156's 28850,
# so its bound, and no other phase's, is 850 higher: 29700.
H167_GATES_GROW=850
H156_PHASE_BASE='PLANNED 21724
RED 15874
GREEN 20771
GATES 26350
REVIEW 16177'
# AC-6, C-7 (PO-8): HARNESS-154's scan, for lead-po.md's two old headings.
H156_OLD_NEEDLES=('Orchestrating' 'More than one worktree')

# h156_corpus_text <corpus file> <unit id>   The unit's text, CR removed.
h156_corpus_text() {
  local l
  while IFS= read -r l || [ -n "$l" ]; do
    l="${l%$'\r'}"
    [ "${l%%$'\t'*}" = "$2" ] && { printf '%s' "${l#*$'\t'}"; return 0; }
  done < "$1"
  return 0
}
# h156_bytes_of <text>   Its length in bytes.
h156_bytes_of() { local LC_ALL=C; printf '%d' "${#1}"; }
# h156_oa <root>   The old-address scan for lead-po.md's two headings.
h156_oa() { old_address_problems "$1" lead-po.md "${H156_OLD_NEEDLES[@]}"; }
h156_oa_line() { printf '%s: points at text lead-po.md no longer holds' "$1"; }
# h156_print <stub dir> <PHASE>   The bytes procedure.sh prints for the stub
# story at <PHASE>, CRs removed, or `printed every block`.
h156_print() {
  local o="$WORK/h156-print.out"
  printf -- '---\nid: %s\ntype: feature\nphase: %s\n---\n' "$RM_STUB" "$2" > "$1/docs/backlog/stories/$RM_STUB.md"
  bash "$1/$RM_PROC_SH" "$RM_STUB" > "$o" 2>/dev/null
  if [ "$(head -c "${#RM_OPEN}" "$o")" = "$RM_OPEN" ]; then printf 'printed every block'; return 0; fi
  h154_bytes "$o"
}
# h156_grow <PHASE>   What the print for a story at <PHASE> may have grown by.
h156_grow() { if [ "$1" = GATES ]; then printf '%d' "$((H156_PHASE_GROW + H167_GATES_GROW))"; else printf '%d' "$H156_PHASE_GROW"; fi; }
# h156_paragraphs <text>   Its paragraphs (blank-line separated), each
# normalised as rm_norm does, one per line.
h156_paragraphs() {
  local l cur="" out=""
  while IFS= read -r l; do
    l="${l%$'\r'}"
    if [ -z "${l//[[:space:]]/}" ]; then
      [ -n "$cur" ] && { rm_norm "$cur"; out="$out$RM_T"$'\n'; }
      cur=""
    else cur="$cur $l"; fi
  done <<TEXT
$1
TEXT
  [ -n "$cur" ] && { rm_norm "$cur"; out="$out$RM_T"$'\n'; }
  printf '%s' "$out"
}

# ---------------------------------------------------------------------------
describe "HARNESS-156: the pinned values are the Contract's"

assert_eq "C-2: 23 unit ids in the table, ten rules, and 26 lines in the control on today's defect" \
  "23 10 26" "$(count_lines "$H156_UNITS") $(cut -d'|' -f1 <<<"$H156_UNITS" | sed 's,/[0-9]*$,,' | sort -u | wc -l | tr -d ' ') $(count_lines "$H156_DEFECT")"
assert_eq "C-2: the table's unit ids are RULES_MAP_IDS' last 23, in file order" \
  "$(cut -d'|' -f1 <<<"$H156_UNITS")" "$(tail -n 23 <<<"$RULES_MAP_IDS")"
assert_eq "C-2: RULE_ROWS' last ten rows are the ten po. rules, and RULE_UNITS gives them 23 units" \
  "10 23" "$(awk -F ' [|] ' 'substr($1, 1, 3) == "po." { n++ } END { print n + 0 }' <<<"$RULE_ROWS") $(awk 'substr($1, 1, 3) == "po." { u += $2 } END { print u + 0 }' <<<"$RULE_UNITS")"
assert_eq "C-2, PO-1: cm.run.suites is still one unit, not cut a second time" \
  "cm.run.suites 1" "$(grep '^cm\.run\.suites ' <<<"$RULE_UNITS")"
assert_eq "C-2: po.orch.claim's homes are the four phase parts, never procedure:rules or procedure:returns (AC-2's control removes it from the GREEN part alone)" \
  "procedure:PLANNED, procedure:RED, procedure:GREEN, procedure:GATES" "$(awk -F ' [|] ' '$1 == "po.orch.claim" { print $3 }' <<<"$RULE_ROWS")"
assert_eq "C-2: every po. rule with role:lead-po keeps lead-po.md as a home, and no other po. rule has it" \
  "po.orch.discovery po.orch.required-gates | po.orch.discovery po.orch.required-gates" \
  "$(awk -F ' [|] ' 'substr($1, 1, 3) == "po." && index($2, "role:lead-po") { printf "%s%s", s, $1; s = " " }' <<<"$RULE_ROWS") | $(awk -F ' [|] ' 'substr($1, 1, 3) == "po." && index($3, ".claude/agents/lead-po.md") { printf "%s%s", s, $1; s = " " }' <<<"$RULE_ROWS")"
assert_eq "C-2: no po. home is procedure:head or procedure:finish, which deliver to no orchestrator" \
  "" "$(awk -F ' [|] ' 'substr($1, 1, 3) == "po." && ($3 ~ /procedure:head/ || $3 ~ /procedure:finish/) { print $1 }' <<<"$RULE_ROWS")"
assert_eq "C-2: po.worktrees has a pointer row with cm.two-stories' trigger line, which CLAUDE.md already holds" \
  "pointer | po.worktrees | $H154_SKILL | $H154_TRIGGER" "$(grep '^pointer | po\.worktrees ' <<<"$OTHER_ROWS")"
assert_eq "C-3: no changed row's needle holds \`\$1\` (the check reads each part with \`\$1\` made the story id)" \
  "" "$(awk -F ' [|] ' '$1 == "changed" && index($4, "$1") { print $2 }' <<<"$OTHER_ROWS")"
assert_eq "C-6: the bounds are the baselines read out: lead-po.md $H156_PO_BASE - $H156_PO_SAVE = 12019, and each phase's print + $H156_PHASE_GROW, GATES $H167_GATES_GROW more (HARNESS-167)" \
  "12019 | PLANNED 24224 RED 18374 GREEN 23271 GATES 29700 REVIEW 18677" \
  "$((H156_PO_BASE - H156_PO_SAVE)) | $(while read -r p b; do printf '%s%s %d' "${s-}" "$p" "$((b + $(h156_grow "$p")))"; s=' '; done <<<"$H156_PHASE_BASE")"

# ---------------------------------------------------------------------------
describe "HARNESS-156 AC-1: the two sections are in the corpus"

got=""
while IFS='|' read -r id want open; do
  tx="$(h156_corpus_text "$REPO_ROOT/$RM_CORPUS" "$id")"
  b="$(h156_bytes_of "$tx")"
  if [ "$b" != "$want" ] || [ "${tx:0:${#open}}" != "$open" ]; then got="$got${got:+ | }$id: $b bytes, opens \"${tx:0:40}\""; fi
done <<<"$H156_UNITS"
assert_eq "AC-1: each of the 23 new corpus lines is C-2's unit: its normalised bytes and its opening words, read out" "" "$got"
assert_eq "AC-1: the real corpus holds cm.run.suites/1 once, and no unit of the two sections twice (the --suites paragraph is not cut a second time)" \
  "1 | " "$(awk -F '\t' '$1 == "cm.run.suites/1" { n++ } END { print n + 0 }' "$REPO_ROOT/$RM_CORPUS") | $(tr -d '\r' < "$REPO_ROOT/$RM_CORPUS" | cut -f2 | sort | uniq -d)"

d="$WORK/h156-ac1"; h154_copy "$REPO_ROOT" "$d"
drop "$d/$RM_CORPUS" 'po.orch.lock/1'
o="$(rules_map_problems "$d" adopted)"
assert_eq "AC-1 control: a copy of the real tree whose corpus lacks one new line gives \`corpus: 113 units, expected 114\` first" \
  "corpus: 113 units, expected 114" "${o%%$'\n'*}"

# ---------------------------------------------------------------------------
describe "HARNESS-156 AC-2: every paragraph is given to the orchestrator that acts on it"

# The real-tree half is HARNESS-153 AC-7's two assertions above (both
# readings): red until GREEN moves the text.
d="$WORK/h156-ac2-green"; h154_copy "$REPO_ROOT" "$d"
h154_without "$d/$RM_PROC_MD" "$H156_STEP4_FIRST" "$H156_STEP4_LAST"
assert_eq "AC-2 control (PO-7): the real tree with what holds po.orch.claim removed from the procedure's GREEN part alone (GREEN → GATES step 4, its changed row's needle) gives exactly one line" \
  "$H156_GREEN_LINE" "$(rules_map_problems "$d" adopted)"

# Today's defect: lead-po.md as RED started (the real file with every po. unit
# appended, which is what it held), and the registry with lead-po.md every
# po. rule's only home and none of their changed or pointer rows.
d="$WORK/h156-ac2-today"; h154_copy "$REPO_ROOT" "$d"
while IFS='|' read -r id want open; do
  printf '\n%s\n' "$(h156_corpus_text "$REPO_ROOT/$RM_CORPUS" "$id")" >> "$d/$H156_PO"
done <<<"$H156_UNITS"
tr -d '\r' < "$REPO_ROOT/$RM_MAP" | awk -F '|' -v po="$H156_PO" 'BEGIN { OFS = "|" }
  { k = $1; gsub(/[ \t]/, "", k); r = $2; gsub(/[ \t]/, "", r)
    if (substr(r, 1, 3) == "po." && (k == "changed" || k == "pointer")) next
    if (k == "rule" && substr(r, 1, 3) == "po.") $4 = " " po
    print }' > "$d/$RM_MAP"
assert_eq "AC-2 control on today's defect: over the tree as RED started, with lead-po.md every new rule's only home, the check gives the 26 \`is not given\` lines, one per consumer that is not role:lead-po, and no other line" \
  "$H156_DEFECT" "$(rules_map_problems "$d" adopted)"

# ---------------------------------------------------------------------------
describe "HARNESS-156 AC-4, C-4: the subagent keeps what it acts on"

load "$REPO_ROOT/$H156_PO"; h2_headings
got=""
for h in "You write" "Skills you rely on" "Interviewing" "Decomposing" "When you are dispatched inside a story" "When you are blocked"; do
  whole_count "## $h"; got="$got${got:+ }$N"
done
assert_eq "AC-4: lead-po.md has each of its six headings exactly once" "1 1 1 1 1 1" "$got"
whole_count "## Orchestrating"; n1=$N; whole_count "## More than one worktree"
assert_eq "AC-4: lead-po.md has no line exactly \`## Orchestrating\` or \`## More than one worktree\`" "0 0" "$n1 $N"
assert_eq "C-4 (PO-4): lead-po.md's ## headings are C-4's seven, in order: \`## Rules you share with the orchestrator\` where \`## Orchestrating\` was, \`## When you are blocked\` after it" \
  "$H156_HEADINGS" "$(printf '%s\n' "${H[@]}")"
h2_section "$H156_SHARED"
want=""; for u in "${H156_KEPT[@]}"; do rm_norm "$(h156_corpus_text "$REPO_ROOT/$RM_CORPUS" "$u")"; want="$want$RM_T"$'\n'; done
assert_eq "C-4 (b): \`$H156_SHARED\` holds exactly the three paragraphs that stay, cm.run.suites/1, po.orch.discovery/1 and po.orch.required-gates/1, in that order, each its own paragraph" \
  "${want%$'\n'}" "$(h156_paragraphs "${R#*$'\n'}")"
h2_section "$H156_DISPATCHED"
assert_eq "C-4 (a): \`$H156_DISPATCHED\` names \`bash scripts/procedure.sh\` and $H154_SKILL, and no longer \`## Orchestrating\`" \
  "yes yes no" "$(rm_norm "$R"; for k in 'bash scripts/procedure.sh' "$H154_SKILL" '## Orchestrating'; do has "$k" "$RM_T" && printf 'yes ' || printf 'no '; done | sed 's/ $//')"
got=""
while read -r r rest; do
  [ -n "$r" ] || continue
  case "$rest" in *role:lead-po*) ;; *) continue ;; esac
  rm_words "$REPO_ROOT/$H156_PO"; all="$RM_T"
  while IFS= read -r u; do
    [ "${u%/*}" = "$r" ] || continue
    rm_norm "$(h156_corpus_text "$REPO_ROOT/$RM_CORPUS" "$u")"
    has "$RM_T" "$all" || got="$got${got:+ }$u"
  done <<<"$RULES_MAP_IDS"
done <<<"$(awk -F ' [|] ' '{ print $1, $2 }' <<<"$RULE_ROWS")"
assert_eq "AC-4: lead-po.md holds every unit of every rule whose consumers include role:lead-po, word for word" "" "$got"

d="$WORK/h156-ac4"; h154_copy "$REPO_ROOT" "$d"
h154_without "$d/$H156_PO" 'When a story'"'"'s acceptance criteria can only be checked by a gate marked' 'PLANNED. Otherwise the gates go green with the story'"'"'s central claims unrun.'
assert_eq "AC-4 control: the real tree with the required_gates paragraph removed from lead-po.md gives exactly one line" \
  "$H156_RG_LINE" "$(rules_map_problems "$d" adopted)"

# ---------------------------------------------------------------------------
describe "HARNESS-156 AC-5: the saving, net"

assert_eq "AC-5: lead-po.md is at least $H156_PO_SAVE bytes smaller than its $H156_PO_BASE when RED started (at most $((H156_PO_BASE - H156_PO_SAVE)))" \
  within "$(h154_file_within "$REPO_ROOT" "$H156_PO" "$((H156_PO_BASE - H156_PO_SAVE))")"
h154_parts_root "$REPO_ROOT" "$WORK/h156-print"
while read -r p b; do
  n="$(h156_print "$WORK/h156-print" "$p")"
  g="$(h156_grow "$p")"
  assert_eq "AC-5: what procedure.sh prints for a story at $p grew by at most $g bytes over its $b when RED started (at most $((b + g)))" \
    within "$(case "$n" in *[!0-9]*|'') printf '%s' "$n" ;; *) h154_within "$n" "$((b + g))" ;; esac)"
done <<<"$H156_PHASE_BASE"

# The control: both sections pasted whole into the `rules` part, after its
# marker line. Their text is the 24 units (C-2's 23 and cm.run.suites/1),
# which the corpus holds after GREEN as before it.
d="$WORK/h156-ac5-big"; h154_parts_root "$REPO_ROOT" "$d"
{ while IFS='|' read -r id want open; do printf '%s\n\n' "$(h156_corpus_text "$REPO_ROOT/$RM_CORPUS" "$id")"; done <<<"$H156_UNITS"
  printf '%s\n\n' "$(h156_corpus_text "$REPO_ROOT/$RM_CORPUS" cm.run.suites/1)"; } > "$WORK/h156-sections"
awk -v f="$WORK/h156-sections" '{ print } /^Rules for you as orchestrator:/ && !done { print ""; while ((getline l < f) > 0) print l; done = 1 }' \
  "$REPO_ROOT/$RM_PROC_MD" > "$d/$RM_PROC_MD"
got=""
while read -r p b; do
  n="$(h156_print "$d" "$p")"
  case "$n" in *[!0-9]*|'') got="$got${got:+ }$p:$n" ;; *) [ "$n" -gt "$((b + $(h156_grow "$p")))" ] && got="$got${got:+ }$p:over" || got="$got${got:+ }$p:within" ;; esac
done <<<"$H156_PHASE_BASE"
assert_eq "AC-5 control: a procedure with both sections pasted whole into the rules part is over the bound for every phase" \
  "PLANNED:over RED:over GREEN:over GATES:over REVIEW:over" "$got"
assert_eq "AC-5 control: what was pasted is C-2's 24 units whole, 11,353 normalised bytes by C-2's table (the sections' 11,519, less their two headings and the line breaks between units), so the control adds the sections and not a guess" \
  "11353" "$(s=0; while IFS='|' read -r id want open; do s=$((s + want)); done <<<"$H156_UNITS"; printf '%d' "$((s + 413))")"

# ---------------------------------------------------------------------------
describe "HARNESS-156 AC-6: nothing points at the old place"

assert_eq "AC-6: no file under .claude or scripts holds a line naming lead-po.md and \`Orchestrating\` or \`More than one worktree\`" \
  "" "$(h156_oa "$REPO_ROOT")"
d="$(h154_oa h156-control)"; printf '%s\n' 'see lead-po.md, `## Orchestrating`' > "$d/.claude/x.md"
assert_eq "AC-6 control: a fixture file holding the line see lead-po.md, \`## Orchestrating\` gives exactly one line naming the file" \
  "$(h156_oa_line .claude/x.md)" "$(h156_oa "$d")"
d="$(h154_oa h156-each)"
printf '%s\n' 'lead-po.md: ## More than one worktree' > "$d/scripts/a.sh"
printf '%s\n' 'the ## Orchestrating section of lead-po.md' > "$d/.claude/b.md"
printf '%s\n' 'lead-po.md, Orchestrating' 'More than one worktree' > "$d/.claude/c.md"
printf '%s\n' 'see Orchestrating' 'in lead-po.md' > "$d/scripts/d.sh"
assert_eq "AC-6, C-7: each needle on a line with lead-po.md is one line per file; the name and the needle on different lines are not seen (HARNESS-154's known limit)" \
  "$(h156_oa_line .claude/b.md)
$(h156_oa_line .claude/c.md)
$(h156_oa_line scripts/a.sh)" "$(h156_oa "$d")"


# ---------------------------------------------------------------------------
describe "HARNESS-167 AC-6: the two raised GATES bounds are bounds"

# h167_padded <stub dir> <bytes>   The stub's procedure file is the real one
# with its GATES block replaced by the marker line, one line of that many bytes,
# its newline included, and a blank line, so neither control depends on how long
# the real block is.
h167_padded() {
  awk -v n="$(($2 - 1))" '
    /^\*\*GATES → REVIEW\.\*\*/ { print; printf "%*s\n\n", n, ""; skip = 1 }
    /^\*\*REVIEW → DONE\.\*\*/ { skip = 0 }
    !skip { print }' "$REPO_ROOT/$RM_PROC_MD" > "$1/$RM_PROC_MD"
}
h167_ceil="$(awk '$1 == "GATES" { print $4 }' <<<"$H154_PART_CEILS")"
h167_bound="$(awk '$1 == "GATES" { print $2 }' <<<"$H156_PHASE_BASE")"; h167_bound="$((h167_bound + $(h156_grow GATES)))"
d="$WORK/h167-ac6"; h154_parts_root "$REPO_ROOT" "$d"
h167_padded "$d" 1
bash "$d/$RM_PROC_SH" "$RM_STUB" --parts GATES > "$WORK/h167-part.out" 2>/dev/null
n="$(h154_bytes "$WORK/h167-part.out")"; got=""
for x in 1 0; do
  h167_padded "$d" "$((h167_ceil - n + 1 + x))"
  got="$got${got:+ | }$(h154_part_within "$d" GATES "$h167_ceil")"
done
assert_eq "AC-6 control: a GATES part of one byte over 15400 is over it, one of 15400 is within" \
  "15401 bytes, over 15400 | within" "$got"
h167_padded "$d" 1; n="$(h156_print "$d" GATES)"; got=""
for x in 1 0; do
  h167_padded "$d" "$((h167_bound - n + 1 + x))"
  got="$got${got:+ | }$(h154_within "$(h156_print "$d" GATES)" "$h167_bound")"
done
assert_eq "AC-6 control: a GATES print of one byte over 29700 is over it, one of 29700 is within" \
  "29701 bytes, over 29700 | within" "$got"

summary "rules-trim"
