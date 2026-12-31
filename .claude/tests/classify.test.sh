#!/usr/bin/env bash
# Tests for scripts/classify.sh - the path classifier, reachable from test code
# written in any language.
#
# Why this script exists. `classify` is a bash function in .claude/hooks/lib.sh,
# so the only consumer that could reach it was another bash script - which meant
# a project's own guards, written in the project's language, rolled their own
# idea of "a source module" in a private regex. One project ended up with FOUR
# private copies, two of which had drifted apart, and all four were returning
# deliberately-offending probe artifacts as production source. They had been
# doing that for six stories: the guards asserted their property over files
# written to violate a rule, and passed only because the rule violated was not
# the rule being asserted.
#
# So the contract here is narrow and the tests are about the contract: one
# answer, the same answer the phase lock would give, available to anything that
# can run a command and read a line.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_project_fixture)"
# HARNESS-031 builds its own fixtures (C-3: never append a rule to the shared FIX,
# or every later block inherits it); each is added here as it is made.
H031_FIXES=""
trap 'rm -rf "$FIX" $H031_FIXES' EXIT

cls() { ( cd "$FIX" && bash scripts/classify.sh "$@" 2>&1 ); }

# ---------------------------------------------------------------------------
describe "paths as arguments"

assert_eq "a source module" "source	src/main.ts"       "$(cls src/main.ts)"
assert_eq "a test file"     "test	tests/main.test.ts" "$(cls tests/main.test.ts)"
assert_eq "a doc"           "docs	docs/notes.md"      "$(cls docs/notes.md)"

# Several at once, in the order given - a guard classifying a whole tree wants
# one process, not one per file.
assert_eq "several, in order" "source	src/main.ts
test	tests/main.test.ts" "$(cls src/main.ts tests/main.test.ts)"

# ---------------------------------------------------------------------------
describe "paths on stdin"

# The form a scanner in another language reaches for: pipe it a file list.
got="$( cd "$FIX" && printf 'src/main.ts\ndocs/notes.md\n' | bash scripts/classify.sh 2>&1 )"
assert_eq "stdin, one path per line" "source	src/main.ts
docs	docs/notes.md" "$got"

# ---------------------------------------------------------------------------
describe "--only filters to one category"

# No category column here: the output is a file list, which is what the caller
# is going to iterate. Adding a column they have to strip is how a helper gets
# reimplemented.
assert_eq "--only source" "src/main.ts" "$(cls --only source src/main.ts tests/main.test.ts docs/notes.md)"
assert_eq "--only test"   "tests/main.test.ts" "$(cls --only test src/main.ts tests/main.test.ts)"
assert_eq "--only with no match is empty, not an error" "" "$(cls --only config src/main.ts)"

# ---------------------------------------------------------------------------
describe "--list enumerates the tree the way the lock sees it"

# The whole point: a guard asking "every source file under src/" gets the
# classifier's answer, not a fourth regex. It enumerates through git - tracked
# files AND untracked ones that are not ignored - so a module written five
# minutes ago is still seen. Probes are excluded by CLASSIFICATION, never by
# tracking status: a scanner that skipped untracked files would quietly stop
# checking every new module, which is the vacuous pass this repository keeps
# warning about.
printf 'export const y = 2\n' > "$FIX/src/other.ts"
got="$(cls --list source src)"
assert_contains "an untracked new module is still source" "src/other.ts" "$got"
assert_contains "and so is the tracked one"               "src/main.ts"  "$got"
case "$got" in
  *tests/*|*docs/*) _bad "--list source excludes other categories" "leaked: $got" ;;
  *) _ok "--list source excludes other categories" ;;
esac

# INSTALLED DEPENDENCIES ARE NOT THE TREE. The enumeration is
# `git ls-files --cached --others --exclude-standard`, and that last flag is the
# only thing keeping untracked-but-ignored files out of it. Dropping it left
# every assertion in this suite green while `--list` began handing callers
# `node_modules` - which is precisely the "a guard scanning the wrong file set"
# failure classify.sh exists to prevent, arriving through the tool built to
# prevent it.
#
# ASSERTED ON `--list vendor`, and the reason is the trap. A `node_modules`
# path classifies as `vendor`, never as `source`, so `--list source` cannot
# return one whether the flag is there or not - an assertion written against
# `source` passes for a reason that has nothing to do with what it claims, and
# survives the mutation it was written to kill. Measured before being believed:
#   classify node_modules/left-pad/index.js  -> vendor
#   --list vendor, with the flag             -> nothing
#   --list vendor, without it                -> node_modules/left-pad/index.js
mkdir -p "$FIX/node_modules/left-pad"
printf 'module.exports = 1\n' > "$FIX/node_modules/left-pad/index.js"
printf 'export const z = 3\n'  > "$FIX/src/fresh.ts"
case "$(cls --list vendor)" in
  *node_modules*) _bad "--list never returns an ignored dependency tree" "node_modules came back" ;;
  *) _ok "--list never returns an ignored dependency tree" ;;
esac
got="$(cls --list source)"
# THE CONTROL, and the reason the fix cannot be "skip untracked files": a module
# written five minutes ago and not yet committed is still source, and a scanner
# that quietly stopped seeing new modules would be the same defect pointing the
# other way.
assert_contains "while an untracked, non-ignored module still is" "src/fresh.ts" "$got"
rm -rf "$FIX/node_modules" "$FIX/src/fresh.ts"

# ---------------------------------------------------------------------------
describe "a probe artifact is not a source module"

# THE case this was built for. A guard that tests a lint RULE - rather than
# today's imports - has to write a deliberately offending module into the real
# tree, because path-scoped lint overrides mean a probe linted from a temp
# directory is linted under the wrong rules. So probes live under src/, and
# every tree-scanning guard must skip them. Name them per the convention and
# both the scanner and the phase lock agree, from one rule in paths.conf.
printf 'import "../core/nope"\n' > "$FIX/src/__import_guard_probe.ts"
assert_eq "a probe classifies as test" "test	src/__import_guard_probe.ts" \
  "$(cls src/__import_guard_probe.ts)"
got="$(cls --list source src)"
case "$got" in
  *__import_guard_probe*) _bad "--list source skips probes" "the probe came back as source: $got" ;;
  *) _ok "--list source skips probes" ;;
esac
# Both directions, because an exclusion that is too broad is the second-order
# trap: a real module is still source even when its name contains the word.
assert_contains "and a real module is still listed" "src/main.ts" "$got"
assert_eq "a module merely named 'probe' is source" "source	src/heat_probe.ts" \
  "$(cls src/heat_probe.ts)"

# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
describe "the category list cannot drift from paths.conf"

# The bug this closes, found by a mutation audit: classify.sh printed `manifest`
# for Cargo.toml and then refused `--only manifest` as an unknown category. The
# whitelist was a hand-copied list, and when paths.conf gained `manifest` the
# copy did not. A script that contradicts itself in two lines is worse than one
# with no validation, because the validation is what you trust.
#
# So it is derived from paths.conf now, plus the four the classifier produces
# without a rule. Deriving is the fix; a longer copy would just drift later.
assert_eq "--only manifest is accepted" "Cargo.toml" "$(cls --only manifest Cargo.toml src/main.ts)"
printf "[package]
" > "$FIX/Cargo.toml"
assert_contains "and --list manifest" "Cargo.toml" "$(cls --list manifest .)"
assert_contains "the usage lists it too" "manifest" "$(cls --only 2>&1)"

# A category invented in paths.conf is accepted without touching this script.
printf 'weird | src/weird/**\n' >> "$FIX/.claude/harness/paths.conf"
mkdir -p "$FIX/src/weird" && printf 'x\n' > "$FIX/src/weird/thing.ts"
assert_eq "a category added to paths.conf needs no code change" "weird	src/weird/thing.ts" \
  "$(cls src/weird/thing.ts)"
assert_eq "and filters by it"  "src/weird/thing.ts" "$(cls --only weird src/weird/thing.ts src/main.ts)"

# Still refuses a real typo, which is the whole point of having a list: a
# mistyped --only returns nothing, and nothing reads exactly like "this tree has
# no such files".
out="$(cls --only sources src/main.ts 2>&1)"; rc=$?
assert_eq "a typo is still refused" 2 "$rc"
assert_contains "and named" "sources" "$out"
describe "it refuses what it cannot answer"

out="$(cls --only 2>&1)"; rc=$?
assert_eq "--only with no category is a usage error" 2 "$rc"
out="$(cls --nonsense src/main.ts 2>&1)"; rc=$?
assert_eq "an unknown option is a usage error" 2 "$rc"
assert_contains "and says so" "usage" "$(printf '%s' "$out" | tr 'A-Z' 'a-z')"


# ---------------------------------------------------------------------------
describe "HARNESS-011: a bare directory name classifies as its own category"

# A rule written `docs | docs/**` matches paths UNDER docs and never `docs`
# itself, so every bare directory name fell through to the documented `source`
# fallback. Measured at release 49, before the fix:
#
#   docs  tests  test  spec  __tests__  .claude  scripts  .github  -> source
#
# Wrong in both directions, in different phases. `source` is writable in GREEN
# and GATES, so a bare `tests` was writable in exactly the phases that freeze
# tests - `rm -rf tests` was PERMITTED in GREEN. And `source` is frozen in RED
# and REVIEW, so `rm -rf docs` and `rm -rf .claude` were REFUSED in RED, where
# both categories are writable.
#
# Vendor already carries both forms, under a comment in paths.conf saying
# exactly why. This is that treatment for the three categories that lacked it.
# The end-to-end half - the same paths through the real hook - is in
# phase-guard.test.sh; asserted here too because this is where the answer is
# DECIDED, and a classifier assertion says which rule was wrong.

assert_eq "bare docs is docs"       "docs	docs"       "$(cls docs)"
assert_eq "bare scripts is harness" "harness	scripts"    "$(cls scripts)"
assert_eq "bare .claude is harness" "harness	.claude"    "$(cls .claude)"
assert_eq "bare .github is harness" "harness	.github"    "$(cls .github)"
assert_eq "bare tests is test"      "test	tests"      "$(cls tests)"
assert_eq "bare test is test"       "test	test"       "$(cls test)"
assert_eq "bare spec is test"       "test	spec"       "$(cls spec)"
assert_eq "bare __tests__ is test"  "test	__tests__"  "$(cls __tests__)"

# Each bare form keeps its OWN rule's anchoring, because it sits inside its own
# category's block rather than in one collected block at the end. The test
# rules are `**/`-prefixed and reach a nested directory; the docs rule is
# root-anchored and does not.
assert_eq "a nested bare tests directory is still test" "test	packages/app/tests" \
  "$(cls packages/app/tests)"
assert_eq "but a nested 'docs' is not docs, as its rule is root-anchored" \
  "source	src/docs" "$(cls src/docs)"

# The precedent, asserted so that removing it is a failure rather than a
# silent regression. Vendor has had both forms since somebody first hit this.
assert_eq "vendor already had bare forms, and keeps them" "vendor	node_modules" \
  "$(cls node_modules)"
assert_eq "and so does target" "vendor	target" "$(cls target)"

# THE CONTROLS, and they matter as much as the positives: a fix that made
# every bare name match something would satisfy all eight assertions above and
# destroy the fallback that makes the phase lock fail closed. `src` is a real
# source directory; `wibble` matches no rule at all, and paths.conf's own
# header says that is the right answer for a file about to be authored.
assert_eq "the control: bare src is still source"    "source	src"    "$(cls src)"
assert_eq "the control: an invented name is still source" "source	wibble" "$(cls wibble)"

# THE ACCEPTED TRADE, asserted so it is a recorded decision rather than a
# surprise found later. `test | **/test` matches a FILE named `test` as well as
# a directory, because the classifier sees a string and not an inode - it is
# asked about paths that do not exist yet. Vendor has carried exactly this
# property since its bare forms were added (`**/node_modules` matches a file of
# that name). C-3 of HARNESS-011 says do not try to fix it here.
printf 'not a directory\n' > "$FIX/test"
assert_eq "a FILE named test classifies as test: the accepted trade" "test	test" \
  "$(cls test)"
rm -f "$FIX/test"

# ---------------------------------------------------------------------------
describe "HARNESS-031: a bare path no rule matches takes its slashed form's category"

# HARNESS-011 closed the bare-directory hole by writing every built-in rule
# twice (`docs/**` AND `docs`). A PROJECT's own rule gets no twin unless its
# author remembers one, and manga-translator's `test | fixtures/**` is exactly
# that case: bare `fixtures` fell to `source`. Even the built-in twins are
# incomplete - `**/.pytest_cache/**`, `**/.tox/**` and `**/.next/**` have no
# bare form. The settled fix (port audit, Decided 5): a bare path that matches
# NO rule is judged again with one trailing `/`, so any rule `X/**` covers `X`.
#
# Each extra-rule fixture is its own tree (C-3). Measured at 16c42a1, before
# the retry: `fixtures`, `pkg/golden`, `.pytest_cache` and `.tox` -> source,
# `.next` (gitignored as `.next/`) -> ignored.
H031A="$(make_project_fixture)"; H031_FIXES="$H031_FIXES $H031A"
printf '%s\n' 'test | fixtures/**' >> "$H031A/.claude/harness/paths.conf"
clsa() { ( cd "$H031A" && bash scripts/classify.sh "$@" 2>&1 ); }

# AC-3 - rule-driven, never child-driven. Nothing named `fixtures` exists on
# disk in this fixture: the retry reads rules, not the filesystem.
assert_eq "AC-3: bare fixtures takes the category of its fixtures/** rule" \
  "test	fixtures" "$(clsa fixtures)"
# THE CONTROLS. A retry that made every bare name match something would pass
# the positive above and destroy the fail-closed `source` fallback.
assert_eq "AC-3 control: bare src is still source"            "source	src"    "$(clsa src)"
assert_eq "AC-3 control: an invented bare name is still source" "source	wibble" "$(clsa wibble)"
# `fixtures/**` is root-anchored, and the retry keeps each rule's anchoring: it
# appends a slash to the PATH, it does not loosen the RULE.
assert_eq "AC-3 control: a nested lib/fixtures is not reached by a root-anchored rule" \
  "source	lib/fixtures" "$(clsa lib/fixtures)"
# A `**/`-prefixed project rule reaches a nested bare directory.
printf '%s\n' 'test | **/golden/**' >> "$H031A/.claude/harness/paths.conf"
assert_eq "AC-3: a nested bare pkg/golden takes the category of **/golden/**" \
  "test	pkg/golden" "$(clsa pkg/golden)"

# A built-in rule with no twin, against the REAL paths.conf - a fresh fixture,
# so no extra rule is in play. Neither name is gitignored in it.
H031R="$(make_project_fixture)"; H031_FIXES="$H031_FIXES $H031R"
clsr() { ( cd "$H031R" && bash scripts/classify.sh "$@" 2>&1 ); }
assert_eq "AC-3: bare .pytest_cache is vendor under the real paths.conf, with no twin" \
  "vendor	.pytest_cache" "$(clsr .pytest_cache)"
assert_eq "AC-3: bare .tox is vendor under the real paths.conf, with no twin" \
  "vendor	.tox" "$(clsr .tox)"

# AC-4 - an explicit rule for the bare form always wins. The retry fires when NO
# RULE matched, not when the answer happens to be `source`: here a rule says
# `source` for bare `gen`, and `gen/**` must not override it. Passes on
# arrival (no retry exists to get it wrong); DV-2 earns it by putting back
# downstream's `c == "source"` heuristic.
H031G="$(make_project_fixture)"; H031_FIXES="$H031_FIXES $H031G"
printf '%s\n' 'source | gen' 'test | gen/**' >> "$H031G/.claude/harness/paths.conf"
clsg() { ( cd "$H031G" && bash scripts/classify.sh "$@" 2>&1 ); }
assert_eq "AC-4: an explicit source rule for bare gen beats the retry onto gen/**" \
  "source	gen" "$(clsg gen)"
# The control that makes the line above mean something: the gen/** rule is
# live in this fixture, so the retry WOULD reach it if it fired.
assert_eq "AC-4 control: the gen/** rule is live (gen/x.ts is test)" \
  "test	gen/x.ts" "$(clsg gen/x.ts)"

# The order is rules on the bare form, rules on the slashed form, .gitignore,
# then source. `.next/` is gitignored here and `**/.next/**` is a rule: the
# rule wins, as it already does for `dist`.
printf '%s\n' '.next/' >> "$H031A/.gitignore"
git -C "$H031A" add -A >/dev/null 2>&1
if git -C "$H031A" check-ignore -q -- .next/ 2>/dev/null; then
  _ok "AC-4 control: .next/ is gitignored in the fixture (precondition)"
else _bad "AC-4 control: .next/ is gitignored in the fixture (precondition)" \
  "git check-ignore .next/ said not ignored - the assertion below would separate nothing"; fi
assert_eq "AC-4: a slashed-form rule beats .gitignore - bare .next is vendor, not ignored" \
  "vendor	.next" "$(clsa .next)"

# AC-5 - one implementation. classify_stdin itself, sourced against the
# fixture as spawns.test.sh does: every caller of it (the gate hash, the diff
# classifiers) gets the same answer as classify(). One output line per input
# line, in order, each path AS GIVEN - no `/` appended.
got="$( export CLAUDE_PROJECT_DIR="$H031A"
        . "$H031A/.claude/hooks/lib.sh"
        printf '%s\n' fixtures src fixtures/a.json .pytest_cache | classify_stdin )"
assert_eq "AC-5: classify_stdin retries per line, in order, printing each path as given" \
  "test	fixtures
source	src
test	fixtures/a.json
vendor	.pytest_cache" "$got"
got="$( export CLAUDE_PROJECT_DIR="$H031A"
        . "$H031A/.claude/hooks/lib.sh"
        printf '%s\n' fixtures/ | classify_stdin )"
assert_eq "AC-5 control: an already-slashed fixtures/ is one line, unchanged" \
  "test	fixtures/" "$got"

# ---------------------------------------------------------------------------
describe "HARNESS-144: markdown under a test path is a test file"

# paths.conf is first-match-wins, and its markdown catch-all `docs | **/*.md`
# sat in the docs block, ABOVE every test rule. So markdown under a test
# directory classified `docs` - writable in every phase, and dropped from the
# gate stamp - while every other file beside it was `test`. The settled fix
# (the user's, ported from fantasy-world-builder WORLD-098) makes the catch-all
# the file's LAST rule. The suite above never noticed: none of the paths it
# asks about is markdown under a test path.
#
# Its own fixture, holding the real paths.conf with no rule added (C-3: never
# the shared FIX, which an earlier block appends a rule to). AC-2(b) inserts a
# rule into it, so that is this block's LAST step.
H144="$(make_project_fixture)"; H031_FIXES="$H031_FIXES $H144"

# One classifier call for every AC-1, AC-3 and AC-4 path (a process spawn costs
# most of a second on Windows), and one whole-line comparison per path, each
# line picked out by its path field being exactly that path.
h144_out="$( cd "$H144" && bash scripts/classify.sh \
  tests/fixtures/a.md tests/unit/b.md src/__tests__/c.md lib/spec/d.md packages/core/test/e.md \
  docs/notes.md docs/tests/e.md README.md NOTES.md src/d.md \
  node_modules/pkg/test/readme.md .claude/tests/fixtures/y.md scripts/README.md 2>&1 )"
# Reads its whole input (no early `exit`), so the printf upstream is never cut off.
h144_line() { printf '%s\n' "$h144_out" | awk -F'\t' -v p="$1" '$2 == p && !f { print; f = 1 }'; }
h144_class() { # <AC label> <expected category> <path>
  assert_eq "HARNESS-144 $1: $3 classifies as $2" "$2	$3" "$(h144_line "$3")"
}

# AC-1 - the defect. All five are `docs` while the catch-all is above the test rules.
h144_class AC-1 test tests/fixtures/a.md
h144_class AC-1 test tests/unit/b.md
h144_class AC-1 test src/__tests__/c.md
h144_class AC-1 test lib/spec/d.md
h144_class AC-1 test packages/core/test/e.md

# AC-3 - markdown not under a test path is still a document. `docs/tests/e.md`:
# `docs/**` is above every test rule and still wins. `src/d.md` is the control:
# markdown under a source path matches no rule but the catch-all, and must not
# fall through to `source` (which a fix that DELETED the catch-all would give).
h144_class AC-3 docs docs/notes.md
h144_class AC-3 docs docs/tests/e.md
h144_class AC-3 docs README.md
h144_class AC-3 docs NOTES.md
h144_class "AC-3 control" docs src/d.md

# AC-4 - vendor and harness markdown keep their category. The node_modules path
# is also under a test rule; vendor is first and must stay first.
h144_class AC-4 vendor  node_modules/pkg/test/readme.md
h144_class AC-4 harness .claude/tests/fixtures/y.md
h144_class AC-4 harness scripts/README.md

# AC-2(a) - the REAL shipped file. One value of two parts: how many whole lines
# are exactly the catch-all, and the text of the last RULE line (not blank, first
# non-space character not `#`). Both parts: the count alone is 1 today, and the
# last line alone would pass with a second copy left in the docs block.
h144_conf="$REPO_ROOT/.claude/harness/paths.conf"
h144_n="$(grep -cxF 'docs | **/*.md' "$h144_conf")"
h144_last="$(awk '!/^[[:space:]]*(#|$)/ { last = $0 } END { print last }' "$h144_conf")"
assert_eq "HARNESS-144 AC-2(a): the shipped paths.conf has the catch-all exactly once, as its last rule line" \
  "1/docs | **/*.md" "$h144_n/$h144_last"

# AC-5 - the phase lock, through the real hook, on this fixture. The reason is
# asserted with the hook's own spacing (five spaces after `path:`, its newline
# then the two-space indent of `category:` read as three spaces). An empty
# reason means the write was ALLOWED, which is the failure, not a skip.
set_phase "$H144" GREEN
h144_r="$(guard "$H144" Write file_path tests/fixtures/a.md)"
if [ -z "$h144_r" ]; then
  _bad "HARNESS-144 AC-5: in GREEN the Write tool is refused on tests/fixtures/a.md as category test" \
    "not blocked at all"
else
  assert_contains "HARNESS-144 AC-5: in GREEN the Write tool is refused on tests/fixtures/a.md as category test" \
    "path:     tests/fixtures/a.md   category: test " "$h144_r"
fi
assert_blocked "$H144" 'echo x > tests/fixtures/a.md' tests/fixtures/a.md \
  "HARNESS-144 AC-5: in GREEN a redirect into tests/fixtures/a.md is refused on that path"
# Controls: a real document stays writable in GREEN.
assert_eq "HARNESS-144 AC-5 control: in GREEN the Write tool may still write docs/notes.md" \
  "" "$(guard "$H144" Write file_path docs/notes.md)"
assert_allowed "$H144" 'echo x > docs/notes.md' \
  "HARNESS-144 AC-5 control: in GREEN a redirect into docs/notes.md"
# RED may write the fixture.
set_phase "$H144" RED
assert_eq "HARNESS-144 AC-5: in RED the Write tool may write tests/fixtures/a.md" \
  "" "$(guard "$H144" Write file_path tests/fixtures/a.md)"
assert_allowed "$H144" 'echo x > tests/fixtures/a.md' \
  "HARNESS-144 AC-5: in RED a redirect into tests/fixtures/a.md"
set_phase "$H144" ""

# AC-6 - the gate stamp. classify_stdin then gated_stdin, sourced against the
# fixture as the HARNESS-031 AC-5 assertion above does: the markdown test
# fixture is kept, as `test`, and the document is dropped. Today the whole
# output is empty.
got="$( export CLAUDE_PROJECT_DIR="$H144"
        . "$H144/.claude/hooks/lib.sh"
        printf '%s\n' tests/fixtures/a.md docs/notes.md | classify_stdin | gated_stdin )"
assert_eq "HARNESS-144 AC-6: the gate stamp keeps tests/fixtures/a.md as test and drops docs/notes.md" \
  "test	tests/fixtures/a.md" "$got"

# AC-2(b) - a project rule placed where a consumer is told to put it: directly
# above the LAST RULE LINE of the fixture's copy. Placed by position, never by
# searching for the catch-all: on today's file a search would put it above the
# docs block and pass over the defect. One value, e2e/c.md's category then
# e2e/c.json's; the second part is the control that the inserted rule is live.
h144_f="$H144/.claude/harness/paths.conf"
h144_lastno="$(awk '!/^[[:space:]]*(#|$)/ { n = NR } END { print n }' "$h144_f")"
awk -v n="$h144_lastno" 'NR == n { print "test | e2e/**" } { print }' "$h144_f" > "$h144_f.new" \
  && mv "$h144_f.new" "$h144_f"
h144_out="$( cd "$H144" && bash scripts/classify.sh e2e/c.md e2e/c.json 2>&1 )"
assert_eq "HARNESS-144 AC-2(b): a project rule directly above the last rule decides e2e/c.md (test/test, md/json)" \
  "test/test" "$(h144_line e2e/c.md | cut -f1)/$(h144_line e2e/c.json | cut -f1)"

# ---------------------------------------------------------------------------
# HARNESS-185. A path no rule matches is `source`, so with the rules of
# paths.conf gone every path was `source`, exit 0 and no word why. A damaged file
# - no `test` rule, or not the rule `docs | **/*.md` - is now refused with exit 1.
#
# EACH HALF DECIDES ALONE ONCE. `notest` still holds the docs rule; `nomanifest`
# and `insidelast` still hold every `test` rule. Stdout, stderr and the status are
# taken apart and compared whole; the status stands beside stdout in one value,
# because an empty stdout alone is also what a refused category gives.
#
# The files are made from this repository's own by what its lines say, never by
# number. `moved` is its file in the older layout: the `manifest` rules directly
# below the last `test` rule, the docs rule last. A project that takes this suite
# may hold them in either order, and in this order the cut before `manifest`
# leaves every `test` rule standing.
H185_WHY='.claude/harness/paths.conf is missing, empty, cut short or unreadable: it must hold a `test` rule and the rule `docs | **/*.md`'
H185_F="$FIX/.git/h185"   # goes with the fixture, and git does not look there
h185_make() {
  mkdir -p "$H185_F" && (
    cd "$H185_F" || exit 1
    tr -d '\r' < "$REPO_ROOT/.claude/harness/paths.conf" > whole
    awk '{ k = $0; gsub(/[ \t]/, "", k) }
      k == "docs|**/*.md" { next }
      /^[ \t]*manifest[ \t]*\|/ { m = m $0 "\n"; next }
      { l[++n] = $0 } /^[ \t]*test[ \t]*\|/ { t = n }
      END { for (i = 1; i <= n; i++) { print l[i]; if (i == t) printf "%s", m }
            print "docs | **/*.md" }' whole > moved
    : > zero
    awk '!/^[ \t]*test[ \t]*\|/' moved > notest
    awk '/^[ \t]*manifest[ \t]*\|/ { exit } { print }' moved > nomanifest
  )
}
# h185_facts <name>...   How many of `moved`'s rules each file still holds, by a
# parser of the test's own.
h185_facts() {
  local n
  for n in "$@"; do
    printf '%s: %s\n' "$n" "$(LC_ALL=C awk -F'|' '
      function w(k) { return (!c[k] ? "no " : c[k] == a[k] ? "every " : "some ") k }
      FNR == 1 { part++ }
      /^[ \t]*(#|$)/ || NF < 2 { next }
      { k = $1; g = $2; gsub(/[ \t]/, "", k); gsub(/[ \t]/, "", g) }
      part == 1 { a[k]++; next }
      { c[k]++; if (k == "docs" && g == "**/*.md") d = 1 }
      END { printf "%s, %s, docs rule %s", w("test"), w("manifest"), (d ? "there" : "gone") }' \
      "$H185_F/moved" "$H185_F/$n")"
  done
}
# h185_put <name, or missing> <root>   Puts that file in place as <root>'s
# paths.conf, and says so loudly if it could not.
h185_put() {
  local to="$2/.claude/harness/paths.conf"
  rm -f "$to"
  if [ "$1" = missing ]; then [ ! -e "$to" ]
  else cp "$H185_F/$1" "$to" && cmp -s "$H185_F/$1" "$to"; fi \
    || _bad "HARNESS-185 premise: the $1 paths.conf is in place" "it is not, at $to"
}
H185_FACTS='zero: no test, no manifest, docs rule gone
notest: no test, every manifest, docs rule there
nomanifest: every test, no manifest, docs rule gone'
h185_make
(
  cd "$H185_F" || exit 1
  awk '/^[ \t]*harness[ \t]*\|/ { exit } { print }' moved > beforeharness
  # UTF-16 is what `>` writes in Windows PowerShell 5.1: a mark, then a NUL after
  # each byte.
  printf "$(od -An -v -tu1 moved | awk 'BEGIN { printf "\\377\\376" }
    { for (i = 1; i <= NF; i++) printf "\\%03o\\000", $i }')" > utf16
  _t="$(cat moved)"; printf '%s' "${_t%?}" > insidelast
  crlf_copy whole crlf
  awk '$0 == "docs | **/*.md" { next }
       /^[ \t]*test[ \t]*\|/ && !d { print "docs | **/*.md"; d = 1 } { print }' moved > above
)
# h185_cls <label> <file, or missing> <status> <stdout> <stderr> [args...]
# Paths on stdin when H185_IN holds any; from the folder H185_FROM when it is set.
H185_IN=""; H185_FROM=""
h185_cls() {
  local what="HARNESS-185 $1" n="$2" rc="$3" out="$4" err="$5" got
  shift 5
  h185_put "$n" "$FIX"
  ( cd "${H185_FROM:-$FIX}" && printf '%s' "$H185_IN" | bash "$FIX/scripts/classify.sh" "$@" ) \
    > "$H185_F/out" 2> "$H185_F/err"
  got=$?
  assert_eq "$what: exit $rc, and stdout whole" "exit $rc
$out<end>" "exit $got
$(cat "$H185_F/out"; printf '<end>')"
  assert_eq "$what: stderr, whole" "$err<end>" "$(cat "$H185_F/err"; printf '<end>')"
}
H185_PATHS="scripts/x.sh tests/a.test.ts docs/x.md package.json src/a.ts"

describe "HARNESS-185 premise: what each made paths.conf holds"

assert_eq "HARNESS-185 premise: the damaged files, each short of the docs rule or of every test rule" \
  "$H185_FACTS
beforeharness: 0 harness rules, docs rule gone
utf16: a NUL after each byte, behind a two-byte mark
insidelast: every test, every manifest, docs rule gone, ends in [docs | **/*.m]" \
  "$(h185_facts zero notest nomanifest
     printf 'beforeharness: %s harness rules, docs rule %s\n' \
       "$(awk '/^[ \t]*harness[ \t]*\|/ { n++ } END { print n + 0 }' "$H185_F/beforeharness")" \
       "$(awk '$0 == "docs | **/*.md" { h = 1 } END { print (h ? "there" : "gone") }' "$H185_F/beforeharness")"
     [ "$(wc -c < "$H185_F/utf16")" -eq $((2 * $(wc -c < "$H185_F/moved") + 2)) ] \
       && [ "$(LC_ALL=C tr -d '\000' < "$H185_F/utf16" | wc -c)" -eq $(($(wc -c < "$H185_F/moved") + 2)) ] \
       && printf 'utf16: a NUL after each byte, behind a two-byte mark\n'
     printf '%s, ends in [%s]\n' "$(h185_facts insidelast)" "$(awk '{ l = $0 } END { print l }' "$H185_F/insidelast")")"
assert_eq "HARNESS-185 premise: the whole files" \
  "whole: every test, every manifest, docs rule there
crlf: a CR on every line, and otherwise the whole file
above: every test, every manifest, docs rule there, 0 test rules above it" \
  "$(h185_facts whole
     tr -d '\r' < "$H185_F/crlf" | cmp -s - "$H185_F/whole" \
       && [ "$(wc -c < "$H185_F/crlf")" -eq $(($(wc -c < "$H185_F/whole") + $(wc -l < "$H185_F/whole"))) ] \
       && printf 'crlf: a CR on every line, and otherwise the whole file\n'
     printf '%s, %s test rules above it\n' "$(h185_facts above)" \
       "$(awk '$0 == "docs | **/*.md" { d = 1 } !d && /^[ \t]*test[ \t]*\|/ { n++ } END { print n + 0 }' "$H185_F/above")")"

describe "HARNESS-185 AC-1: with a damaged paths.conf classify.sh refuses, and says why"

H185_NO="classify: cannot classify: $H185_WHY
"
while IFS='|' read -r _n _what; do
  h185_cls "AC-1: $_what" "$_n" 1 "" "$H185_NO" $H185_PATHS
done <<'EOF_KINDS'
missing|the file missing
zero|zero bytes
notest|without its test rules
nomanifest|cut before the first manifest rule
beforeharness|cut before the first harness rule
utf16|as UTF-16
insidelast|cut inside its last rule
EOF_KINDS
H185_IN="scripts/x.sh
tests/a.test.ts
"
h185_cls "AC-1: zero bytes, paths on stdin" zero 1 "" "$H185_NO"
H185_IN=""
h185_cls "AC-1: zero bytes, --only source PATH" zero 1 "" "$H185_NO" --only source src/a.ts
h185_cls "AC-1: zero bytes, --list harness" zero 1 "" "$H185_NO" --list harness
# The caller's folder holds a whole file under the same relative path, and the
# script must judge by its own tree's.
H185_FROM="$H185_F/elsewhere"
mkdir -p "$H185_FROM/.claude/harness" && cp "$H185_F/whole" "$H185_FROM/.claude/harness/paths.conf"
h185_cls "AC-1: zero bytes, started from a folder with a whole one" zero 1 "" "$H185_NO" $H185_PATHS
H185_FROM=""

describe "HARNESS-185 AC-5 control: with a whole paths.conf classify.sh answers as before"

while IFS='|' read -r _n _what; do
  h185_cls "AC-5: $_what" "$_n" 0 "harness	scripts/x.sh
test	tests/a.test.ts
docs	docs/x.md
manifest	package.json
source	src/a.ts
" "" $H185_PATHS
done <<'EOF_KINDS'
whole|the shipped file
crlf|the shipped file with CRLF endings
above|with the docs rule standing above the test rules
EOF_KINDS

summary "classify"
