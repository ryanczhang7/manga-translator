#!/usr/bin/env bash
# Defence in depth for CI (and for humans working outside Claude Code).
#
# The phase-guard hook enforces the RED/GREEN lock at write time inside a
# session. This checks the same invariants after the fact, on a diff, where the
# hook was never in the loop - and the invariants the hook cannot see at all,
# because they are about a story file's content over time rather than about
# one write: frozen acceptance criteria, a tool-written gate record that matches
# the code being merged, a filled-in handoff, a scaffold inventory.
#
#   bash scripts/check-boundaries.sh [base-ref]      (default: origin/main)
#
# In GitHub Actions on a pull_request the checkout is a detached merge commit,
# so `git rev-parse --abbrev-ref HEAD` is "HEAD" and names no story. The story
# is identified from GITHUB_HEAD_REF there, and the gate tree hash is recomputed
# at PR_HEAD_SHA (set by the workflow) rather than at the merge commit, whose
# tree includes whatever moved on the base branch since.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
BASE="${1:-origin/main}"
export CLAUDE_PROJECT_DIR="$ROOT"
. "$ROOT/.claude/hooks/lib.sh"

fail=0
note() { printf '  %s\n' "$1"; }
problem() { printf 'FAIL  %s\n' "$1"; fail=1; }
ok() { printf 'ok    %s\n' "$1"; }
# Story copies and git show results go to a scratch file, never a here-string:
# on Cygwin bash a here-string of 65,536 to 65,566 bytes blocks forever (HARNESS-089).
mkdir -p "$ROOT/.claude/state/check-boundaries" || { problem "cannot create .claude/state/check-boundaries (something is in the way, a plain file at that path for instance): every story copy is read from a scratch file there, so without it the criteria would be judged against nothing"; exit 1; }
cp="$ROOT/.claude/state/check-boundaries/copy-$$.md"; dp="$ROOT/.claude/state/check-boundaries/diff-$$.txt"
trap 'rm -rf "$ROOT/.claude/state/check-boundaries/"*-$$.*' EXIT

# section <file|-> <heading-prefix>   Body of "## <heading-prefix>..." up to the
# next "## ". "-" reads stdin, so `git show ref:path | section - ...` works.
section() {
  awk -v h="## $2" 'index($0, h) == 1 { on=1; next } on && /^## / { exit } on { print }' "$1"
}

# strip_comments   stdin with every HTML comment removed. The story template is
# mostly comments, so "did anybody write anything here" and "is there evidence
# in here" are both questions about what is left after they go.
strip_comments() {
  awk '{ s = s $0 "\n" }
       END {
         while ((i = index(s, "<!--")) > 0) {
           r = substr(s, i); j = index(r, "-->")
           if (j == 0) { s = substr(s, 1, i - 1); break }
           s = substr(s, 1, i - 1) substr(r, j + 3)
         }
         printf "%s", s
       }'
}

# has_content   True if stdin holds anything besides whitespace and HTML
# comments - i.e. somebody wrote something beyond the template.
#
# ONE awk, not `strip_comments | grep -q`. That pipeline had an awk which buffers
# the whole input and writes it in a single printf at END, feeding a grep which
# exits at its FIRST match: the writer died of SIGPIPE, `set -uo pipefail`
# promoted 141 to the pipeline's status, and the predicate returned FALSE for a
# section that plainly had content. Measured here at 1,000 and 50,000 bytes
# passing, 200,000 and 1,500,000 failing - and the threshold is a race on the
# pipe buffer rather than a constant, so the reporting project saw the same shape
# pass on Windows and fail on ubuntu-latest.
#
# It failed CLOSED, which is the better direction, and it refused good PRs from
# exactly the stories that had written the most.
#
# THE PIPE GOES, NOT `pipefail`. Dropping pipefail would have gone green
# instantly and masked every other instance of the shape in this file - and
# there were two more.
has_content() {
  awk '{ s = s $0 "\n" }
       END {
         while ((i = index(s, "<!--")) > 0) {
           r = substr(s, i); j = index(r, "-->")
           if (j == 0) { s = substr(s, 1, i - 1); break }
           s = substr(s, 1, i - 1) substr(r, j + 3)
         }
         exit (s ~ /[^[:space:]]/) ? 0 : 1
       }'
}

# story_field <file|-> <key>   A frontmatter value.
story_field() { frontmatter_value "$1" "$2"; }   # lib.sh

# The story files, as globbed, and the same list as awk may read it: a path
# that is not a readable regular file (a directory named *.md, say) is handed
# over as /dev/null, which reads as empty - "missing YAML frontmatter", in its
# place in the order - rather than as itself, which one awk would skip (gawk)
# or stop at (mawk, CI's), silencing every story after it.
stories=(); story_args=()
for f in docs/backlog/stories/*.md; do
  [ -e "$f" ] || continue
  stories+=("$f")
  if [ -f "$f" ] && [ -r "$f" ]; then story_args+=("$f"); else story_args+=(/dev/null); fi
done

# story_base   An awk function: a story path's name without directory or
# `.md`, as `basename "$f" .md` gives it (which leaves a bare `.md` alone).
story_base='function story_base(p) {
  sub(/.*\//, "", p)
  if (length(p) > 3 && substr(p, length(p) - 2) == ".md") p = substr(p, 1, length(p) - 3)
  return p
}'

# --- 1. Story files are well formed ----------------------------------------
#
# ONE awk over phases.conf and every story file, not a program per question per
# file (it was 11 per story: a basename, an awk, five greps for the keys, two
# frontmatter_value awks, a grep against phases.conf and one for the criteria
# heading). Per file, in this order, with the text they always had:
#   1. the first line does not begin `---`, or there is none: missing YAML
#      frontmatter, and nothing else about that file;
#   2. each of id title type status phase that no line of the WHOLE file
#      begins with, followed by a colon;
#   3. the frontmatter id (frontmatter_value's reading, lib.sh: the first
#      `key:` line between the opening `---` and the next, the value with
#      everything from the first `#` removed) is not the file's name;
#   4. the frontmatter phase names no row of phases.conf;
#   5. no line begins `## Acceptance criteria`.
# It prints one record per finding, `<ARGV index> TAB <kind> TAB <text>`, all
# at the end and in argument order, because an empty file has no line to hang
# a rule on and is found only from ARGV. Kind P is a problem to report; kind G
# is a phase value outside [A-Za-z0-9_-] (empty included), which the awk does
# not judge - it would have to build a regular expression from it, and a
# malformed one would kill the awk and silence the block - so the shell asks
# the same grep it always did, for that one file, in that file's place.
# The records go to a scratch file and are replayed in this shell, so `problem`
# sets `fail` here rather than in a pipeline's subshell.
story_fail_start=$fail
if [ "${#stories[@]}" -gt 0 ]; then
  phases=.claude/harness/phases.conf
  { [ -f "$phases" ] && [ -r "$phases" ]; } || phases=/dev/null
  srec="$ROOT/.claude/state/check-boundaries/stories-$$.txt"
  awk "$story_base"'
    BEGIN { nk = split("id title type status phase", key, " ") }
    FNR == 1 { a++; while (a < ARGC && (ARGV[a] "") != (FILENAME "")) a++ }
    a == 1 {
      i = index($0, "|")
      if (i) { s = substr($0, 1, i - 1); sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); known[s] = 1 }
      next
    }
    FNR == 1 { seen[a] = 1; first[a] = inf = ($0 ~ /^---/); gid = gph = 0; next }
    {
      for (k = 1; k <= nk; k++) if (index($0, key[k] ":") == 1) has[a, k] = 1
      if (index($0, "## Acceptance criteria") == 1) crit[a] = 1
      if (!inf) next
      if ($0 ~ /^---/) { inf = 0; next }
      if (!gid && index($0, "id:") == 1) { gid = 1; v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/[[:space:]]*#.*/, "", v); fid[a] = v }
      if (!gph && index($0, "phase:") == 1) { gph = 1; v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/[[:space:]]*#.*/, "", v); fph[a] = v }
    }
    END {
      for (p = 2; p < ARGC; p++) {
        if (!seen[p] || !first[p]) { print p "\tP\tmissing YAML frontmatter"; continue }
        for (k = 1; k <= nk; k++) if (!((p, k) in has)) print p "\tP\tfrontmatter missing '"'"'" key[k] "'"'"'"
        b = story_base(ARGV[p])
        if ((fid[p] "") != (b "")) print p "\tP\tfrontmatter id '"'"'" fid[p] "'"'"' does not match filename '"'"'" b "'"'"'"
        v = fph[p] ""
        if (v !~ /^[A-Za-z0-9_-]+$/) print p "\tG\t" v
        else if (!(v in known)) print p "\tP\tunknown phase '"'"'" v "'"'"'"
        if (!crit[p]) print p "\tP\tno '"'"'## Acceptance criteria'"'"' section"
      }
    }' "$phases" "${story_args[@]}" > "$srec"
  srec_rc=$?
  while IFS= read -r rec; do
    p=${rec%%$'\t'*}; rest=${rec#*$'\t'}; kind=${rest%%$'\t'*}; text=${rest#*$'\t'}
    f=${stories[p - 2]}
    case "$kind" in
      P) problem "$f: $text" ;;
      G) grep -qE "^[[:space:]]*$text[[:space:]]*\|" .claude/harness/phases.conf \
           || problem "$f: unknown phase '$text'" ;;
    esac
  done < "$srec"
  # A dead awk would otherwise read as a clean tree: fail closed.
  [ "$srec_rc" -eq 0 ] || problem "could not validate the story files: awk exited $srec_rc"
fi
[ "$fail" -eq "$story_fail_start" ] && ok "story files validated"

# --- 2. Runtime state must never be committed -------------------------------
if git ls-files --error-unmatch .claude/state/current-story.env >/dev/null 2>&1; then
  problem ".claude/state/current-story.env is tracked; it is machine-local state"
else
  # The `ok` used to sit outside this `if`, so the one repository this rule
  # exists for - the one that HAS committed the file - was told both things in
  # the same run: the refusal, and a line saying its state was not tracked.
  ok "harness state not tracked"
fi

# --- 3. The diff, and the story it belongs to --------------------------------
if ! git rev-parse --verify "$BASE" >/dev/null 2>&1; then
  note "base ref '$BASE' not available; skipped diff checks"
  exit $fail
fi

# Everything below reads the diff by category: with the `manifest` rules cut
# off, 3i finds nothing to check and says nothing (HARNESS-185).
if ! rules_whole "$HARNESS_DIR/paths.conf"; then
  problem 'cannot judge the diff: .claude/harness/paths.conf is missing, empty, cut short or unreadable: it must hold a `test` rule and the rule `docs | **/*.md`'
  exit $fail
fi

changed=$(git diff --name-only "$BASE"...HEAD 2>/dev/null || true)
classified=$(printf '%s\n' "$changed" | classify_stdin)
src_files=$(printf '%s\n' "$classified" | awk -F'\t' '$1 == "source" { print $2 }')
src=$(printf '%s\n' "$src_files" | grep -c '[^[:space:]]')
tst=$(printf '%s\n' "$classified" | awk -F'\t' '$1 == "test"' | grep -c '[^[:space:]]')

br="${GITHUB_HEAD_REF:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null)}"

# Which story is this? Every check from 3b onward is gated behind the answer, so
# getting it wrong is not a missing check - it is eight of them passing in
# silence.
#
# The old answer parsed the branch name for `story/<ID>`. That works only while
# every branch is named the way new-story.sh defaults to naming it, and a real
# project's bug and chore stories were not: `bug/world-storage-megabyte-timeout`
# and `chore/tauri-capability-acl-guard` carry no story id anywhere, so `sid`
# came back empty and this script exited before checking the phase, the frozen
# criteria, the gate record or the handoff. The job went green in four seconds.
#
# Loosening the pattern cannot fix that - there is no id in the name to find. So
# the lookup is inverted: ask which story CLAIMS this branch. That datum already
# exists in every story's frontmatter and `phase.sh` already refuses to start a
# story whose `branch:` is not the checkout, so it is the authoritative side of
# the relationship rather than a convention.
sid=$(printf '%s' "$br" | sed -nE 's|^story/([A-Za-z0-9]+-[0-9]+).*|\1|p')
if [ -n "$sid" ] && [ ! -f "docs/backlog/stories/$sid.md" ]; then sid=""; fi
if [ -z "$sid" ] && [ -n "$br" ]; then
  # One awk over every readable story file (block 1's list), not a
  # frontmatter_value and a basename per file: the name of each whose
  # frontmatter `branch` value, read as frontmatter_value reads it, is the
  # branch. The branch goes in through the environment, because -v would
  # interpret backslash escapes in it.
  claimants=""
  readable=()
  for f in ${story_args[@]+"${story_args[@]}"}; do [ "$f" = /dev/null ] || readable+=("$f"); done
  if [ "${#readable[@]}" -gt 0 ]; then
    claimants=$(CB_BRANCH="$br" awk "$story_base"'
      FNR == 1 { inf = ($0 ~ /^---/); got = 0; next }
      !inf || got { next }
      /^---/ { inf = 0; next }
      index($0, "branch:") == 1 {
        got = 1; v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/[[:space:]]*#.*/, "", v)
        if ((v "") == ENVIRON["CB_BRANCH"]) print story_base(FILENAME)
      }' "${readable[@]}")
  fi
  set -- $claimants
  case $# in
    0) ;;
    1) sid="$1" ;;
    # Silently taking the first would be the same defect wearing a smaller
    # costume: a wrong answer that looks like an answer.
    *) problem "branch '$br' is claimed by more than one story ($*). One branch, one story: fix the frontmatter of whichever is wrong." ;;
  esac
fi
sfile="docs/backlog/stories/$sid.md"
story_type=""; ph=""
if [ -n "$sid" ] && [ -f "$sfile" ]; then
  story_type=$(story_field "$sfile" type)
  ph=$(story_field "$sfile" phase)
fi

# 3a. Production code arrives with tests - or, under SCAFFOLD, with an inventory
if [ "$src" -gt 0 ] && [ "$tst" -eq 0 ]; then
  case "$story_type" in
    bootstrap|chore|spike)
      note "$src source file(s) without tests - allowed for a '$story_type' story, so the inventory must account for them"
      inv="$(section "$sfile" "Scaffold inventory")"
      if ! printf '%s\n' "$inv" | has_content; then
        problem "story $sid: source changed without tests, and ## Scaffold inventory is empty. Name every production file written and the test that covers it."
      else
        missing=""
        while IFS= read -r p; do
          [ -z "$p" ] && continue
          awk 'BEGIN{n=ARGV[1];ARGV[1]=""} index($0,n){h=1} END{exit !h}' "$p" <<< "$inv" || missing="$missing $p"
        done <<< "$src_files"
        if [ -n "$missing" ]; then
          problem "story $sid: changed source file(s) not named in ## Scaffold inventory:$missing"
        else
          ok "every changed source file is named in ## Scaffold inventory"
        fi
      fi ;;
    *) problem "$src source file(s) changed with no test changes. Production code ships with the test that demanded it." ;;
  esac
else
  ok "source changes accompanied by test changes ($src source, $tst test)"
fi

# 3a-bis. An upstream harness change bumps the version stamp
#
# A vendored copy cannot be dated from the outside - it carries the consuming
# project's git history, not this one's - so `.claude/harness/VERSION` is the
# only thing that can answer "which harness is this". A stamp somebody has to
# remember to bump is wrong exactly when it matters, so CI asks.
#
# The scoping is the careful part, and it is two conditions rather than one.
# This must never fire in a project BUILT on the harness, where .claude/ is
# edited routinely - project.conf, paths.conf, .gitignore - by people who are
# not upstream and have no version to stamp. So: only on a branch that is not a
# story branch (downstream work always is; an upstream harness round never is),
# and only while the repo is unbootstrapped (every real project sets
# BOOTSTRAPPED=yes; the template never does).
if [ -z "$sid" ] && ! grep -qE '^BOOTSTRAPPED=yes' .claude/harness/project.conf 2>/dev/null; then
  touched_harness=$(printf '%s\n' "$changed" | grep -cE '^(\.claude/|scripts/|\.github/)' || true)
  if [ "${touched_harness:-0}" -gt 0 ]; then
    if git cat-file -e "$BASE:.claude/harness/VERSION" 2>/dev/null \
       && [ "$(git show "$BASE:.claude/harness/VERSION" 2>/dev/null)" = "$(cat .claude/harness/VERSION 2>/dev/null)" ]; then
      problem "this changes the harness ($touched_harness file(s) under .claude/, scripts/ or .github/) and does not bump .claude/harness/VERSION. A vendored copy has no other way to tell how old it is, and two field reports have already been spent re-verifying defects that were fixed upstream."
    else
      ok "harness version bumped alongside the change"
    fi
  fi
fi

# The two functions block 3j and the quick rules both read suppressions with.
# suppression_needles   One `<rule id>|<ERE>` row per directive. Every ERE is
# anchored on the comment opener, and the directive is the first thing after it,
# so a comment that MENTIONS a directive is not one. The opener must begin the
# line or follow whitespace or one of `;,)}` - `(^|[[:space:];,)}])`, spelled
# out in every row - so `foo();// eslint-disable-line` and `x = eval(s)# noqa`
# are caught. hadolint and shellcheck honour only a whole-line comment, so their
# rows anchor to the start of the line instead.
#
# The anchor is a trade, not a free lunch. It keeps a `#` or `//` that follows a
# quote or a `/` from counting, which is what keeps `"# noqa: S307"` and
# `http://x/#noqa:frag` clean - and the same rule misses a real directive glued
# to those characters or to a word. Known misses, each honoured by its tool:
# after a closing quote (`s = "a"# noqa`), after an identifier or a digit
# (`x=1# noqa`, `foo// eslint-disable-line`), after `]`
# (`a[0]// eslint-disable-line`), and after `(` or `{`
# (`fn f(#[allow(unused)] x: u32)`, `{// eslint-disable-line`). A miss is a
# directive this rule does not see, not one it waves through; widen the class
# only with a C-3-style control showing the string and URL cases stay clean.
# The rows are data: a new directive is a new row and nothing else.
#
# The stub-* rows are a different kind: a stub stands in for an implementation,
# and the claim it breaks is "full coverage of the behaviour the story claims",
# not "the tests are frozen". A stub is an expression, not a comment, so it sits
# after `(`, `=`, `>`, `,` or `|` as readily as after whitespace, and its anchor
# is anything but an identifier character or a quote (double, single or
# backtick), spelled out in every stub row - so `foo(todo!())` and
# `_ => todo!()` are caught, and `"todo!()"` and `my_todo!(` are not. The rows read a line, not a token stream, so a COMMENT
# quoting a stub is refused too; that false positive is accepted, and one
# ## Suppressions line clears it. One example line each, verbatim, so a probe
# that widens the category test below has a real line per rule:
#   throw new Error("not implemented")
#   todo!()
#   unimplemented!("later")
#   raise NotImplementedError
#   push_error("not implemented")
#   } catch (e) {}
# stub-throw lets the message carry a prefix inside the quotes, so TypeScript's
# own quick fix, `throw new Error("Method not implemented.")`, is caught, and so
# are `not yet implemented` and `NOT IMPLEMENTED`; `"could not open the file"`
# is not. stub-gd's `false` must end the identifier, so `assert(false_positives
# == 0)` is clean.
# `raise NotImplementedError` has one legitimate use, the abstract method, and
# suppression_hits drops a stub-raise hit whose two previous ADDED lines in the
# same hunk are a `def` and, above it, `@abstractmethod` or `@abc.abstractmethod`.
# A decorator that is context is not in the diff, so it does not excuse the raise.
#
# An empty handler is usually two lines: an opener, and its closer as the very
# next ADDED line in the same hunk. A row reads one line, so that shape is not a
# row; suppression_hits keeps that window itself - see below. The two empty-handler
# rows are the ONE-line shape the window cannot see, `} catch (e) {}` and
# `except: pass`, under the same rule id, so one ## Suppressions line declares
# either; a one-line handler with a body matches neither. The two opener shapes:
#   } catch (e) {
#   except Exception:
# A brace opener must end in `{` and its closer begin with `}`, so `} finally {`
# closes it too; a colon opener's closer is a lone `pass` or `...`. Allman braces
# and `.catch(() => {` are not openers, and `catch (e) { log(e) }` has a body.
# Under --unified=0 an opener that is context never reaches the awk, so a closer
# added under an existing handler is not refused.
#
# The table reaches awk in its input stream, never through `awk -v`: -v
# processes escapes, and gawk turns `\[` into `[` and dies on the bracket.
suppression_needles() {
  cat <<'NEEDLES'
eslint-disable|(^|[[:space:];,)}])(//|/\*)[[:space:]]*eslint-disable([[:space:]]|-next-line|-line|$|\*/)
ts-ignore|(^|[[:space:];,)}])//[[:space:]]*@ts-(ignore|nocheck|expect-error)([^A-Za-z-]|$)
biome-ignore|(^|[[:space:];,)}])(//|/\*)[[:space:]]*biome-ignore[[:space:]]
noqa|(^|[[:space:];,)}])#[[:space:]]*noqa([[:space:]:]|$)
type-ignore|(^|[[:space:];,)}])#[[:space:]]*type:[[:space:]]*ignore([[:space:][]|$)
rust-allow|(^|[[:space:];,)}])#!?\[(allow|expect)\(
gd-warning-ignore|(^|[[:space:];,)}])@warning_ignore\(
coverage-ignore|(^|[[:space:];,)}])(//|/\*)[[:space:]]*(istanbul|c8|v8)[[:space:]]+ignore([[:space:]]|$|\*/)
no-cover|(^|[[:space:];,)}])#[[:space:]]*pragma:[[:space:]]*no[[:space:]]+(cover|branch)([^A-Za-z]|$)
stryker-disable|(^|[[:space:];,)}])(//|/\*|#)[[:space:]]*Stryker[[:space:]]+disable([[:space:]]|$|\*/)
hadolint-ignore|^[[:space:]]*#[[:space:]]*hadolint[[:space:]]+ignore=
shellcheck-disable|^[[:space:]]*#[[:space:]]*shellcheck[[:space:]]+disable=
stub-throw|(^|[^A-Za-z0-9_"'`])throw[[:space:]]+(new[[:space:]]+)?(NotImplementedError[[:space:]]*\(|Error[[:space:]]*\([[:space:]]*["'`][^"'`]*([Nn]ot[[:space:]]*([Yy]et[[:space:]]*)?[Ii]mplemented|NOT[[:space:]]*IMPLEMENTED|TODO|[Uu]nimplemented))
stub-todo|(^|[^A-Za-z0-9_"'`])(todo|unimplemented|unreachable)!\(
stub-raise|(^|[^A-Za-z0-9_"'`])raise[[:space:]]+NotImplementedError([[:space:](]|$)
stub-gd|(^|[^A-Za-z0-9_"'`])(push_error|assert)\([[:space:]]*(false([^A-Za-z0-9_]|$)|"[Nn]ot[[:space:]]+implemented)
empty-handler|(^|[^A-Za-z0-9_"'`])catch([[:space:]]*\([^)]*\))?[[:space:]]*[{][[:space:]]*[}]
empty-handler|^[[:space:]]*except([[:space:]]+[^:]+)?:[[:space:]]*(pass|\.\.\.)[[:space:]]*(#.*)?$
NEEDLES
}

# suppression_hits   stdin: the needle table, a `--8<-- diff` line, then one
# file's `git show --unified=0` diff. The diff is asked for with `--no-color`,
# because every anchor below (`^diff --git `, `^@@ `, `^\+`) is a start-of-line
# match and a colour escape sits before the first character of each of those
# lines. Prints `<line no>|<rule id>|<line, trimmed>`
# per rule id an ADDED line matches, in table order; a second row of an id
# already printed for the line prints nothing more. Only lines after the
# first `@@` are hunk lines, so the `+++` header is skipped as a header and an
# added line that happens to begin `++` is still read. The leading `+` is removed
# before matching, or the `^` of every opener anchor would see it.
#
# It also keeps a window over the ADDED lines: the previous one's text (p1), the
# one before it (p2), and, when p1 was a handler opener, its kind (pk), line
# number and trimmed text. A hunk header or a `diff --git` line clears all of
# it, and so does a context line; a `-` line or a `\ No newline` marker does
# not, because neither sits between two added lines of one hunk. An added line
# that is not the armed opener's closer disarms it. So an opener whose very
# next added line is its closer prints `<opener line no>|empty-handler|<opener,
# trimmed>`, once. A row hit on any line of a handler does not stand in for the
# handler. The line is still tested as an opener and as a closer, so
# `except:  # noqa: E722` over `pass` prints both `noqa` and `empty-handler` at
# the opener's line, and `pass  # noqa: SIM105` under `except ValueError:` prints
# `noqa` at its own line and `empty-handler` at the opener's. Every row is
# tested, so a directive never hides what else the line is:
# `} catch {} // eslint-disable-line no-empty` prints `eslint-disable`, then
# `empty-handler`, and `raise NotImplementedError  # pragma: no cover` prints
# `no-cover`, then `stub-raise`, each pair at that line; declaring one does not
# declare the other. A line that reported empty-handler through a row gets no
# second one from the window when it is also an opener, so
# `} catch (A e) {} catch (B e) {` over `}` is refused once. A stub-raise
# hit is dropped when p1 is a `def` and p2 an
# `@abstractmethod` - three adjacent added lines, nothing looser - and only that
# id: the line's other rows are still tested, so `# pragma: no cover` on an
# abstract method's raise is refused as no-cover. The opener
# anchor is the stub rows' anchor; its single quote is built from `%c` because
# this program sits inside a single-quoted shell string.
suppression_hits() {
  awk '
    BEGIN {
      O = "(^|[^A-Za-z0-9_\"" sprintf("%c", 39) "`])"
      bo = O "catch([[:space:]]*\\([^)]*\\))?[[:space:]]*[{][[:space:]]*$"
    }
    function clear() { p1 = ""; p2 = ""; pk = "" }
    !d && $0 == "--8<-- diff" { d = 1; next }
    !d { i = index($0, "|"); if (i) { n++; id[n] = substr($0, 1, i - 1); re[n] = substr($0, i + 1) }; next }
    /^diff --git / { inh = 0; clear(); next }
    /^@@ / { h = $0; sub(/^@@ -[0-9,]+ \+/, "", h); sub(/[^0-9].*$/, "", h); ln = h + 0; inh = 1; clear(); next }
    !inh { next }
    /^\+/ {
      s = substr($0, 2); eh = 0; split("", seen)
      t = s; gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
      for (k = 1; k <= n; k++) {
        if ((id[k] in seen) || s !~ re[k]) continue
        if (id[k] == "stub-raise" && p1 ~ /^[[:space:]]*(async[[:space:]]+)?def[[:space:]]/ && p2 ~ /^[[:space:]]*@(abc\.)?abstractmethod/) continue
        printf "%d|%s|%s\n", ln, id[k], t
        seen[id[k]] = 1
        if (id[k] == "empty-handler") eh = 1
      }
      if (!peh && (pk == "brace" && s ~ /^[[:space:]]*[}]/ || pk == "colon" && s ~ /^[[:space:]]*(pass|\.\.\.)[[:space:]]*(#.*)?$/))
        printf "%d|empty-handler|%s\n", pln, pt
      pk = ""
      if (s ~ bo) pk = "brace"
      else if (s ~ /^[[:space:]]*except([[:space:]]+[^:]+)?:[[:space:]]*(#.*)?$/) pk = "colon"
      if (pk != "") { pln = ln; peh = eh; pt = s; gsub(/^[[:space:]]+|[[:space:]]+$/, "", pt) }
      p2 = p1; p1 = s
      ln++; next
    }
    /^-/ || /^\\/ { next }
    { clear(); ln++ }
  '
}

# quick_rules   What a branch named `quick/...` that no story claims is held to
# (HARNESS-187). It carries a small fix without a story, so nothing else here
# says what may be in it: 20 counted lines, an allow-list of paths, no
# suppression, and evidence in a commit message. Every finding is reported.
#
# Paths are refused unless listed, so a gate script added later is refused until
# somebody allows it. git quotes a name only when it holds a quote, a backslash
# or a control character; such a name is refused, since no rule here could read
# it. A submodule (mode 160000, on either side) is refused whatever its category:
# its one or two lines say nothing about the code it brings in, and `--numstat`
# does not give the mode, so `--raw` does. Git is told to list one even where its
# `ignore` setting hides it.
# Counted is added plus deleted, over all but tests, documents and VERSION.
#
# What no script can check: that the pasted output is real, and that `No
# behaviour change:` is true. Whoever reads the pull request judges that.
QUICK_LIMIT=20
quick_diff() { git -c core.quotePath=false --literal-pathspecs diff --no-renames --no-color --no-ext-diff --ignore-submodules=none "$@"; }
quick_rules() {
  local qn="$ROOT/.claude/state/check-boundaries/quick-num-$$.txt" qc="$ROOT/.claude/state/check-boundaries/quick-cat-$$.txt"
  local was=$fail gone subs table add del p cat name no counted=0 outside=0 tests=0 n rid text c proven=0 hint=""
  fail=0
  if ! quick_diff --numstat "$BASE"...HEAD > "$qn" 2>/dev/null \
     || ! gone="$(quick_diff --name-only --diff-filter=D "$BASE"...HEAD 2>/dev/null)" \
     || ! subs="$(quick_diff --raw "$BASE"...HEAD 2>/dev/null | awk -F '\t' '$1 ~ /^:(160000|[0-7]+ 160000) / { print $2 }')"; then
    problem "quick branch: the diff against $BASE could not be read, so nothing can say what this branch changes"
    return
  fi
  cut -f3- "$qn" | classify_stdin > "$qc"
  table="$(suppression_needles)"
  # A path classify_stdin gave no line for has an empty category: refused.
  while IFS=$'\t' read -r add del p <&3; do
    IFS=$'\t' read -r cat _ <&4 || cat=""
    name="${p##*/}"; no=""
    case "$cat" in
      harness)
        case "$p" in
          .claude/agents/*|.claude/commands/*|.claude/skills/*|.claude/tests/*.sh) ;;
          .claude/harness/procedure.md|.claude/harness/VERSION) ;;
          scripts/plan.sh|scripts/new-story.sh|scripts/story.sh|scripts/procedure.sh|scripts/tidy.sh) ;;
          scripts/task.sh|scripts/dev.sh|scripts/doctor.sh|scripts/host-load.sh|scripts/run-status.sh|scripts/refresh-harness.sh) ;;
          *) no="a harness path that is not on the list" ;;
        esac ;;
      docs) case "$p" in docs/backlog/stories/*) no="a story file" ;; esac ;;
      source|test)
        case "/$p" in */.*) no="a hidden file or directory" ;; esac
        case "$name" in
          *.config.*|*.toml|*.ini|*.cfg|*.lock|biome.json*|package.json|Makefile|justfile) no="a settings file" ;;
        esac ;;
      *) no="its category is ${cat:-unknown}" ;;
    esac
    case "$p" in \"*) no="a name git has to quote" ;; esac
    case $'\n'"$subs"$'\n' in *$'\n'"$p"$'\n'*) no="a submodule" ;; esac
    case "$cat:$p" in
      test:*|harness:.claude/tests/*)
        tests=1
        case $'\n'"$gone"$'\n' in *$'\n'"$p"$'\n'*) no="a test file, deleted" ;; esac ;;
      docs:*|harness:.claude/harness/VERSION) ;;
      *) if [ "$add" = - ]; then
           problem "quick branch: '$p' is binary, so its lines cannot be counted"
         else
           counted=$((counted + add + del))
         fi ;;
    esac
    [ "$cat" = docs ] || outside=1
    [ -z "$no" ] || problem "quick branch: '$p' may not change without a story ($no)"
    [ "$cat" = source ] && [ "$add" != 0 ] || continue
    { printf '%s\n--8<-- diff\n' "$table"; quick_diff --unified=0 "$BASE"...HEAD -- "$p"; } > "$cp" \
      || problem "quick branch: the diff of '$p' could not be read, so nothing can say it adds no suppression"
    while IFS='|' read -r n rid text; do
      [ -z "$n" ] || problem "quick branch: '$p' line $n adds a suppression [$rid]: $text. A suppression needs a story."
    done <<< "$(suppression_hits < "$cp")"
  done 3< "$qn" 4< "$qc"

  [ "$counted" -le "$QUICK_LIMIT" ] \
    || problem "quick branch: $counted counted lines, and the limit is $QUICK_LIMIT. Split it, or write a story."

  # Each message by itself: the output block belongs to the line it is under.
  if [ "$outside" = 1 ]; then
    for c in $(git rev-list "$BASE"..HEAD 2>/dev/null); do
      git log -1 --no-color --format=%B "$c" > "$cp" 2>/dev/null
      if grep -qE '^No behaviour change:[[:space:]]*[^[:space:]]' "$cp"; then proven=1; break; fi
      [ "$tests" = 1 ] || continue
      awk 'on { print } /^Seen to fail:/ { on = 1 }' "$cp" > "$dp"
      if has_pasted_output < "$dp"; then proven=1; break; fi
    done
    [ "$tests" = 1 ] || hint=" This branch changes no test file, so only the second will do."
    [ "$proven" = 1 ] || problem "quick branch: no commit message carries its evidence. Write a line \`Seen to fail: <test>\` with the failing output under it, fenced or indented by four spaces, or a line \`No behaviour change: <reason>\`.$hint"
  fi

  [ "$fail" -eq 0 ] && ok "quick branch: $counted counted line(s), limit $QUICK_LIMIT"
  [ "$was" -eq 0 ] || fail=$was
}
if [ -z "$sid" ] && [ -z "${claimants:-}" ]; then
  case "$br" in quick/*) quick_rules ;; esac
fi

if [ -z "$sid" ]; then
  # Not an error: a harness PR, or a branch whose story does not exist yet.
  # But it is said out loud, because eight skipped checks and eight passing
  # ones look identical in a job summary - which is how six stories' worth of
  # PRs went unverified without anyone noticing.
  note "no story claims branch '$br'; the story checks below did not run"
  exit $fail
fi
if [ ! -f "$sfile" ]; then
  problem "branch '$br' names story $sid but $sfile does not exist"
  exit $fail
fi

# 3b. A PR is opened from REVIEW or DONE
case "$ph" in
  REVIEW|DONE) ok "story $sid is in $ph" ;;
  *) problem "story $sid is in phase '$ph'; a PR should be opened from REVIEW or DONE" ;;
esac

# 3c. The branch is the story's branch
fb=$(story_field "$sfile" branch)
if [ -n "$fb" ] && [ "$fb" != "$br" ]; then
  problem "story $sid: frontmatter says branch '$fb' but this is '$br'"
else
  ok "branch matches the story's frontmatter"
fi

# 3d. Acceptance criteria are frozen once a story leaves PLANNED (law 6): any
#     difference from the state committed immediately before the FIRST commit
#     that left PLANNED - else the base branch - needs an ## Amendments entry.
#     criteria_baseline decides which state that is, from the branch's history.
#
# criteria_baseline <story-file>   Prints one line, `<kind> <rev>`:
#   planned <sha>   the last committed PLANNED state on the branch
#   first <sha>     new in the PR and first committed outside PLANNED
#   base <BASE>     the base copy: the branch never committed it at PLANNED,
#                   or it had already left PLANNED on the base
#   unwalked <BASE> no merge base (depth-1 clone, unrelated history); compare
#                   with the base itself, as before
#   open -          no state has left PLANNED; nothing is frozen yet
#   none -          nothing to compare with
# The states, oldest first, are the base copy, every commit of BASE..HEAD that holds the
# file (not --first-parent: in CI HEAD is a merge whose first parent is the base), and the
# working tree. Nothing after the first non-PLANNED state is read, so a later return to
# PLANNED cannot move the baseline. Each copy is written to the scratch file $cp and read
# from there: a here-string of a story copy blocked on Cygwin bash near 64 KiB (HARNESS-089),
# and `git show | section -` was a pipeline into an early-exiting awk (see has_content above).
criteria_baseline() {
  local f="$1" cph rev prev_kind="" prev_rev="" have_base=0
  git cat-file -e "$BASE:$f" 2>/dev/null && have_base=1
  if ! git merge-base "$BASE" HEAD >/dev/null 2>&1; then
    if [ "$have_base" = 1 ]; then printf 'unwalked %s\n' "$BASE"; else printf 'none -\n'; fi
    return 0
  fi
  if [ "$have_base" = 1 ]; then
    git show "$BASE:$f" > "$cp" 2>/dev/null
    cph="$(frontmatter_value "$cp" phase)"; cph="${cph//[[:space:]]/}"
    if [ "$cph" != PLANNED ]; then printf 'base %s\n' "$BASE"; return 0; fi
    prev_kind=base; prev_rev="$BASE"
  fi
  for rev in $(git rev-list --reverse --topo-order "$BASE"..HEAD 2>/dev/null); do
    git show "$rev:$f" > "$cp" 2>/dev/null || continue
    cph="$(frontmatter_value "$cp" phase)"; cph="${cph//[[:space:]]/}"
    if [ "$cph" != PLANNED ]; then
      case "$prev_kind" in
        "")   printf 'first %s\n' "$rev" ;;
        base) printf 'base %s\n' "$BASE" ;;
        *)    printf 'planned %s\n' "$prev_rev" ;;
      esac
      return 0
    fi
    prev_kind=planned; prev_rev="$rev"
  done
  cph="$(frontmatter_value "$f" phase)"; cph="${cph//[[:space:]]/}"
  if [ "$cph" = PLANNED ]; then printf 'open -\n'; return 0; fi
  case "$prev_kind" in
    "")   printf 'none -\n' ;;
    base) printf 'base %s\n' "$BASE" ;;
    *)    printf 'planned %s\n' "$prev_rev" ;;
  esac
}
crit_base="$(criteria_baseline "$sfile")"
crit_kind="${crit_base%% *}"; crit_rev="${crit_base#* }"
crit_label=""
case "$crit_kind" in
  unwalked)
    note "no merge base with $BASE, so the branch's history cannot be walked; criteria compared with $BASE itself"
    crit_kind=base ;;
esac
case "$crit_kind" in
  planned) crit_label="the last committed PLANNED state (${crit_rev:0:7})" ;;
  first)   crit_label="the first commit that left PLANNED (${crit_rev:0:7})" ;;
  base)    crit_label="$BASE"; crit_rev="$BASE" ;;
esac
if [ "$crit_kind" = open ]; then
  note "story $sid has not left PLANNED in any committed state; its criteria are not frozen yet"
elif [ -n "$crit_label" ] && git cat-file -e "$crit_rev:$sfile" 2>/dev/null; then
  git show "$crit_rev:$sfile" > "$cp" 2>/dev/null
  before="$(section "$cp" "Acceptance criteria" | sed 's/[[:space:]]*$//')"
  after=$(section "$sfile" "Acceptance criteria" | sed 's/[[:space:]]*$//')
  if [ "$before" = "$after" ]; then
    ok "acceptance criteria unchanged since $crit_label"
  elif section "$sfile" "Amendments" | has_content; then
    ok "acceptance criteria changed, with an ## Amendments entry"
  else
    problem "story $sid: ## Acceptance criteria differ from $crit_label with no ## Amendments entry. Criteria are frozen once a story leaves PLANNED, against the last state committed while it was PLANNED (else the base branch); record which AC changed, what it said, what it says now, who approved it and why."
  fi
else
  note "story file is new in this PR; nothing to freeze the criteria against"
fi

# 3e. The gate record was written by gates.sh and matches the code being merged
bgates=""
case "$ph:$story_type" in
  REVIEW:spike|DONE:spike) note "spike story; gate record not required" ;;
  REVIEW:*|DONE:*)
    gr="$(section "$sfile" "Gate results")"
    if ! awk 'BEGIN{n=ARGV[1];ARGV[1]=""} index($0,n){h=1} END{exit !h}' "$GATE_MARKER" <<< "$gr"; then
      problem "story $sid: ## Gate results was not written by scripts/gates.sh. Run 'bash scripts/gates.sh' - it records its own result; a pasted summary is not evidence."
    else
      res=$(printf '%s\n' "$gr" | sed -nE 's/^[[:space:]]*result:[[:space:]]*//p' | head -1)
      case "$res" in
        pass*) ok "recorded gate result: $res" ;;
        blocked*)
          # The third state. BLOCKED means the environment would not let a
          # required gate start, so it has no verdict at all - and a story
          # cannot get one from the machine that refused it. The loop's answer
          # is CI, a different machine under a different policy: REVIEW with
          # the gate pending CI, DONE only once CI has run it. Refusing this
          # outright, as "must start with pass" did, refused the one path
          # /advance-story prescribes.
          #
          # The evidence has to be on ONE LINE with the gate id on it, because
          # the alternative - looking for the words anywhere in the story - is
          # satisfied by a story that mentions CI about something else.
          # `## Gate results` is excluded implicitly: gates.sh writes the BLOCKED
          # line there and nothing else, and it carries neither phrase.
          ok "recorded gate result: $res"
          # The reading is blocked_gate_verdicts, in lib.sh.
          while IFS=$'\t' read -r kind g said ran; do
            if [ "$kind" = gate ]; then bgates="${bgates:+$bgates$'\n'}$g"; fi
            case "$kind:$ph:$said:$ran" in
              unnamed:*)
                problem "story $sid: the record says blocked but no BLOCKED line names a gate. Re-run 'bash scripts/gates.sh'." ;;
              gate:REVIEW:pending:*)
                ok "blocked gate '$g' is recorded as pending CI" ;;
              gate:REVIEW:*)
                problem "story $sid: gate '$g' was BLOCKED - the environment would not launch it - and nothing in the story says so. Record the PO decision in ## Notes, on one line naming the gate and 'pending CI': which gate, the log line quoted, and what makes this the environment rather than the code. See /advance-story, GATES." ;;
              gate:DONE:*:run)
                ok "blocked gate '$g' was verified on CI" ;;
              gate:DONE:*)
                problem "story $sid: gate '$g' was BLOCKED locally and has not been verified on CI, so this story is not DONE. Quote the PR's CI run for it in ## Notes - one line carrying the gate id and the run URL - or re-run the gates somewhere they are not blocked." ;;
            esac
          done <<< "$(blocked_gate_verdicts "$sfile")" ;;
        *) problem "story $sid: recorded gate result is '$res'" ;;
      esac
      rec=$(printf '%s\n' "$gr" | sed -nE 's/^[[:space:]]*tree:[[:space:]]*([0-9a-f]+).*/\1/p' | head -1)
      if [ -n "${PR_HEAD_SHA:-}" ]; then
        now=$(gate_tree_hash_of "$PR_HEAD_SHA"); where="commit ${PR_HEAD_SHA:0:7}"
      else
        now=$(gate_tree_hash); where="the working tree"
      fi
      if [ -n "$rec" ] && [ "$rec" = "$now" ]; then
        ok "gate record matches $where (tree $rec)"
      else
        problem "story $sid: gates were recorded against tree '${rec:-none}' but $where is '$now'. Source, test or config changed after the last full gate run; run 'bash scripts/gates.sh' again and commit the result."
      fi
    fi ;;
esac

# 3e-i. A gate the story escalated must appear in the record as having passed.
#
# gates.sh enforces this while it runs; this catches the record written before
# the escalation was added, where the gate is optional again by the time
# anyone looks - and the record that was never written at all.
#
# Outside the case above on both axes: every story type, spike included (the
# spike exemption is about the RECORD; a spike that names a gate in
# required_gates has claimed something needs checking), and outside the marker
# test's else, so a story with no ## Gate results is told WHICH gate it did not
# run.
#
# A gate is only BLOCKED because it is required, so one 3e judged BLOCKED is
# deferred to 3e's pending-CI and CI-run checks (HARNESS-071); bgates is set only
# by 3e's blocked arm, so a spike's BLOCKED gate is still owed a PASS here.
case "$ph" in
  REVIEW|DONE)
    gr="$(section "$sfile" "Gate results")"
    for g in $(frontmatter_list "$sfile" required_gates); do
      if grep -qx -- "$g" <<< "$bgates"; then
        ok "story-required gate '$g' was BLOCKED; judged as pending CI above"
      elif awk 'BEGIN{r=ARGV[1];ARGV[1]=""} $0~r{h=1} END{exit !h}' "^[[:space:]]*PASS[[:space:]]+$g( |\(|$)" <<< "$gr"; then
        ok "story-required gate '$g' passed in the recorded run"
      else
        problem "story $sid: frontmatter requires gate '$g', but the recorded run has no PASS for it. Run 'bash scripts/gates.sh' again."
      fi
    done ;;
esac

# 3f. The handoff was actually written
case "$story_type" in
  feature|fix)
    if section "$sfile" "Handoff" | has_content; then
      ok "## Handoff is filled in"
    else
      problem "story $sid: ## Handoff is empty. It is the only channel to the next agent; RED is not finished without it."
    fi ;;
esac


# 3g. A corrected test was observed to fail too
#
# The first non-negotiable is a property of an ASSERTION, not of a phase: a
# test that has never been seen to fail is not a test. An ordinary RED
# discharges it as a side effect, because the implementation does not exist
# yet. A test corrected on a RETURN cannot: the implementation is right there,
# so the corrected assertion passes on its first execution and passes forever,
# and it could assert nothing at all without anything noticing.
#
# That is why a return to RED has to leave evidence behind - the red from a
# deliberate, reverted mutation, or a before/after measurement where the defect
# was cost. Prose describing either is not either. The same rule already
# applies to ## Gate probes, and for the same reason.
for sec in Regressions "Gate probes"; do
  body="$(section "$sfile" "$sec")"
  printf '%s\n' "$body" | has_content || continue
  if printf '%s\n' "$body" | has_pasted_output; then
    ok "## $sec carries pasted output"
  else
    problem "story $sid: ## $sec describes something without showing it. What counts as showing it is the shape, not the words: a line beginning with three backticks or three tildes (a fence), or a line indented by exactly four spaces - a tab does not count, nor does inline code in backticks, nor anything inside an HTML comment. Paste the output as such a block - the failure a reverted mutation produced, or the before/after measurement taken under the gate command. A test corrected while the implementation exists has never been observed to fail, and a description of red is not red."
  fi
done


# 3h. A deferred verification is discharged, or waived in writing
#
# Some verifications provably cannot run in the phase that wants them. RED
# cannot mutate an encoder to prove a round-trip property discriminates when
# the encoder is what the story is about to build; the honest move is to name
# the control at PLANNED, say which phase owns it, and run it there. That
# pattern worked - and then somebody noticed the commitment was prose, and
# prose does not fail a build. The story that ran its deferred control ran it
# because it had written the promise into its own report twice.
#
# So each entry has two obligations: it names the phase that owns it, and by the
# time a PR exists it carries either the output of having run it or an explicit
# waiver. A waiver is a decision the next person can argue with; silence is not.
#
# Entry by entry, because judged whole one result discharged every promise in
# the section. An entry is headed by a line that begins `**DV-<n>`, and runs to
# the next such line; what is above the first is no entry's. One owned by REVIEW
# with no result is noted at REVIEW, where the result may need the open pull
# request, and refused at DONE. A section with no such heading is judged whole.
#
# A line inside a closed fence is content, so a pasted heading starts no entry:
# the rest of the fence, its closing line included, would be that entry's result.
# A fence never closed is refused where the section has a heading, because which
# lines are inside it, and so whose they are, cannot be told.
#
# dv_verdicts (lib.sh) reads the section, for this block and for phase.sh when a
# story is set to DONE. What is printed about each verdict is here; after unsplit, nothing.
dv="$(dv_verdicts "$sfile")"
dv_owner_ok=1; dv_ok=1; dv_n=0
while IFS=$'\t' read -r dv_kind id dv_owner dv_result dv_review; do
  case "$dv_kind" in
    unsplit) problem "story $sid: could not split ## Deferred verifications into its entries"; dv=""; break ;;
    fence)
      problem "story $sid: ## Deferred verifications: a fence in the section is never closed, or another is opened inside it, so whose a line is cannot be told and no entry was judged. A fence is opened by a line that begins, indented or not, with three or more backticks or tildes, and closed by a later line of nothing but the same character, at least as many of them. A line that begins '## ' ends the section, inside a fence too: put a space in front of a pasted one. Close the fence; where the pasted text has fence lines of its own, put it in a longer fence."
      ;;
    entry)
      dv_n=$((dv_n+1))
      [ "$dv_owner" = unowned ] || continue
      dv_owner_ok=0
      problem "story $sid: ## Deferred verifications: $id does not declare an owner. Write 'Owner: GATES' (or RED, GREEN, REVIEW) in that entry, on or below a line that begins **$id. An owner declared in another entry, or above the first entry, does not count: each entry is judged by itself."
      ;;
  esac
done <<< "$dv"
if [ "$dv_n" -gt 0 ]; then
  [ "$dv_owner_ok" -eq 0 ] || ok "## Deferred verifications names the phase that owns each entry"
  while IFS=$'\t' read -r dv_kind id dv_owner dv_result dv_review; do
    [ "$dv_kind" = entry ] && [ "$dv_result" = none ] || continue
    dv_ok=0
    if [ "$ph" = "REVIEW" ] && [ "$dv_review" = review ]; then
      note "## Deferred verifications: $id is owned by REVIEW and has no result yet. That is not refused while the story is at REVIEW, where the result may need the open pull request; it is refused once the story is DONE. Paste the result below a line that begins **$id, or write WAIVED with the reason in that entry, in the story's next commit."
    else
      problem "story $sid: ## Deferred verifications: $id has no result and no waiver. What counts as a result is the shape, not the words: a line beginning with three backticks or three tildes (a fence), or a line indented by exactly four spaces - a tab does not count, nor does inline code in backticks, nor anything inside an HTML comment. Paste the output as such a block below a line that begins **$id - what was mutated and what failed - or write WAIVED with the reason in that entry. A result or a waiver in another entry, or above the first entry, does not count: each entry is judged by itself."
    fi
  done <<< "$dv"
  if [ "$dv_ok" -eq 1 ]; then
    if [ "$dv_n" -eq 1 ]; then dv_n="its 1 entry"; else dv_n="each of its $dv_n entries"; fi
    ok "## Deferred verifications carries a result or a waiver for $dv_n"
  fi
fi
while IFS=$'\t' read -r dv_kind dv_owner dv_result; do
  [ "$dv_kind" = whole ] || continue
  # `Owner: <PHASE>`, declared - not a phase word loose in the prose. The first
  # version grepped the whole block for any phase name, and the story template
  # asks the author to write "why the phase that wants it cannot run it", so the
  # very sentence the template prompts ("RED cannot run this") satisfied the
  # check with no owner named. A check that its own boilerplate discharges is
  # not a check.
  if [ "$dv_owner" = owned ]; then
    ok "## Deferred verifications names the phase that owns each entry"
  else
    problem "story $sid: ## Deferred verifications does not declare an owner. Write 'Owner: GATES' (or RED, GREEN, REVIEW) beside what it verifies. A phase merely NAMED in the prose is not an owner - the template asks you to say why the phase that wants it cannot run it, so 'RED cannot run this' would otherwise discharge this check while naming nobody."
  fi
  if [ "$dv_result" = block ]; then
    ok "## Deferred verifications carries its result"
  elif [ "$dv_result" = waiver ]; then
    ok "## Deferred verifications carries an explicit waiver"
  else
    problem "story $sid: ## Deferred verifications has no result and no waiver. The phase that owned it has passed and nothing says what happened. What counts as a result is the shape, not the words: a line beginning with three backticks or three tildes (a fence), or a line indented by exactly four spaces - a tab does not count, nor does inline code in backticks, nor anything inside an HTML comment. Paste the output as such a block - what was mutated and what failed - or write WAIVED with the reason. This is the control that makes a threshold or a round trip mean anything; skipping it silently is the failure it was filed against."
  fi
done <<< "$dv"


# 3i. A RED commit may declare a test dependency, and nothing else
#
# RED owns the manifest now, because a failing test routinely needs a test-only
# dependency - a temp-directory crate, an async pytest plugin, a snapshot
# matcher - and every ecosystem declares that in the same file as the production
# dependencies. Frozen as `config`, RED could not say what its tests needed
# while GREEN could add anything at all: the phase forbidden from writing
# production code was the only one that could not declare a test dependency.
#
# That permission is only safe if something reads what RED actually wrote.
# Otherwise "RED may edit the manifest" means "RED may add a production
# dependency", and the phase that may not write production code gets to pull
# production code in from a registry instead. The lock cannot do this - it sees
# a path, never a diff - so the commit does.
#
# It has to be per-COMMIT, not on the branch diff. By the time a PR exists the
# story says REVIEW, and the merged diff cannot say which phase added which
# line; only the story file as committed alongside each change can.
#
# The comparison is whole-file rather than hunk-parsing: take each side of the
# commit, delete the dev-dependency block, and require what is left to be
# identical. A diff-hunk reader has to understand context lines and section
# boundaries; this only has to find one block.
manifest_strip_dev() { # <path> ; content on stdin
  case "$(basename "$1")" in
    *.toml)
      # A section runs until the next header. Dev sections are Cargo's
      # dev-dependencies (including target-specific ones), PEP 735 dependency
      # groups, and poetry's dev/test groups. project.optional-dependencies is
      # deliberately NOT here: extras can be production extras, and the safe
      # error is a refusal RED can escalate, never a permission nobody checks.
      awk '
        /^[[:space:]]*\[/ {
          h = $0
          sub(/^[[:space:]]*\[+/, "", h); sub(/\][[:space:]]*$/, "", h); sub(/\]$/, "", h)
          gsub(/["'"'"']/, "", h)
          indev = (h ~ /(^|\.)dev-dependencies$/) ||
                  (h == "dependency-groups") || (h ~ /^dependency-groups\./) ||
                  (h ~ /^tool\.poetry\.group\.(dev|test)[^.]*\.dependencies$/)
          if (indev) next
        }
        !indev { print }
      ' ;;
    *.json)
      # Brace depth from the key, so a nested object inside devDependencies
      # cannot end the block early.
      awk '
        !skip && /"devDependencies"[[:space:]]*:/ {
          rest = substr($0, index($0, ":"))
          o = gsub(/\{/, "{", rest); c = gsub(/\}/, "}", rest)
          depth = o - c
          if (depth > 0) skip = 1
          next
        }
        skip {
          o = gsub(/\{/, "{"); c = gsub(/\}/, "}")
          depth += o - c
          if (depth <= 0) skip = 0
          next
        }
        { print }
      ' ;;
    *)
      # A manifest whose format nobody taught this. Say so rather than compare
      # raw text and report a mystery - and never pass it silently.
      printf '__UNPARSEABLE__\n' ;;
  esac
}

# Punctuation is not a dependency. Adding a dev block where none existed leaves
# a trailing comma or a blank line behind on one side only, and a check that
# calls that a production change is a check people route around.
manifest_norm() { sed -e 's/[[:space:]]*$//' -e 's/,$//' | grep -v '^[[:space:]]*$' || true; }

red_manifest_problem=0
red_manifest_checked=0
for c in $(git rev-list "$BASE"..HEAD 2>/dev/null); do
  ph_at="$(git show "$c:$sfile" 2>/dev/null | sed -nE 's/^phase:[[:space:]]*//p' | head -1 | tr -d '[:space:]')"
  [ "$ph_at" = "RED" ] || continue
  for f in $(git diff-tree --no-commit-id --name-only -r "$c" 2>/dev/null); do
    [ "$(classify "$f")" = "manifest" ] || continue
    # A lockfile has no dev/production split to read, so nothing here can verify
    # one. It is permitted unchecked, and that is sound only because the
    # manifest it follows from IS checked: a dependency nobody declared cannot
    # be used by production code.
    case "$(basename "$f")" in
      *.lock|*-lock.json|*lock.yaml|*lock.yml) continue ;;
    esac
    before="$(git show "$c^:$f" 2>/dev/null | manifest_strip_dev "$f" | manifest_norm)"
    after="$(git show "$c:$f"  2>/dev/null | manifest_strip_dev "$f" | manifest_norm)"
    red_manifest_checked=$((red_manifest_checked+1))
    case "$after" in
      *__UNPARSEABLE__*)
        red_manifest_problem=1
        problem "story $sid: commit ${c%${c#???????}} changed '$f' in RED, and this check does not know how to find the test-dependency block in that format. Teach manifest_strip_dev in scripts/check-boundaries.sh, or make the change in GREEN." ;;
      *)
        if [ "$before" != "$after" ]; then
          red_manifest_problem=1
          problem "story $sid: commit ${c%${c#???????}} changed '$f' outside the test-dependency block while the story was in RED. RED may declare what its TESTS need - a dev-dependency, a dependency group - and nothing else; a production dependency is a GREEN change, and so is bumping one. Move it to GREEN, or if the test genuinely needs it, say which block it belongs in."
        fi ;;
    esac
  done
done
if [ "$red_manifest_checked" -gt 0 ] && [ "$red_manifest_problem" -eq 0 ]; then
  ok "RED touched only test dependencies ($red_manifest_checked manifest change(s))"
fi

# --- 3j. GREEN and GATES add no suppression -----------------------------------
#
# The lock freezes tests in GREEN and GATES, and 3i reads what RED puts in a
# manifest. Nothing read what GREEN and GATES ADD to source, and GATES is the
# phase whose job is making a lint, type or coverage failure go away - the
# cheapest way to do which is one line that silences the tool. rules.md forbids
# that in prose, and prose does not fail a build. So this walks every commit, as
# 3i does, reads the phase the story was committed at alongside it, and refuses
# an ADDED line of a `source` or `config` path that is a suppression directive,
# unless the working-tree story's ## Suppressions declares it.
#
# Which paths count is classify's answer, never a regex here: docs, harness and
# test paths are out by category, so a project that reclassifies a path moves it
# in or out of this rule with no change to this block.
#
# The one exception is by path, and it is a second branch rather than a widened
# category: `.claude/harness/project.conf`, where every gate's evidence, floor
# and severity live, is compared before and after the commit for a gate
# loosened (HARNESS-083; project_conf_loosenings, below), not scanned for
# directives.
#
# suppression_needles and suppression_hits are defined above, before the exit
# for a branch no story claims, because the quick rules call them too.
#
# suppression_declared <path> <rule id>   stdin: the comment-stripped
# ## Suppressions section. Prints `declared` when one line carries the path, the
# rule id and `approved by`, all case-insensitive; otherwise what the first line
# naming the path is missing; otherwise nothing. A line names the path only as a
# whole token - split on whitespace and backticks, then `,;:()'"` trimmed from
# each end of the token and never from inside it, so `app/(auth)/page.tsx`,
# `'src/a.ts'` and `(src/a.ts)` all count - that comes before any other token
# holding a `/`, so `src/a.ts.bak` and `src/b.ts ... same as src/a.ts` name
# neither `src/a.ts`; the partial-entry answer uses the same rule.
# The rule id counts as `[id]` anywhere, and as a bare word only on a line that
# brackets no id, so `[noqa] ... not eslint-disable` declares only noqa. ARGV,
# not -v, for the same reason as the table.
suppression_declared() {
  awk 'BEGIN { p = tolower(ARGV[1]); r = tolower(ARGV[2]); ARGV[1] = ""; ARGV[2] = "" }
    {
      l = tolower($0)
      nt = split(l, tok, /[[:space:]`]+/); named = 0
      for (j = 1; j <= nt; j++) {
        gsub(/^[,;:()'\''"]+|[,;:()'\''"]+$/, "", tok[j])
        if (tok[j] == p) { named = 1; break }
        if (index(tok[j], "/")) break
      }
      if (!named) next
      hr = index(l, "[" r "]") > 0
      if (!hr && l !~ /\[[a-z-]+\]/) { x = l; while ((i = index(x, r)) > 0) {
        b = (i == 1) ? "" : substr(x, i - 1, 1); a = substr(x, i + length(r), 1)
        if (b !~ /[a-z0-9_-]/ && a !~ /[a-z0-9_-]/) { hr = 1; break }
        x = substr(x, i + length(r)) } }
      ha = index(l, "approved by") > 0
      if (hr && ha) { print "declared"; found = 1; exit }
      if (miss == "") miss = (!hr && !ha) ? "the rule id [" r "] and '\''approved by'\''" : (!hr ? "the rule id [" r "]" : "'\''approved by'\''")
    }
    END { if (!found && miss != "") print miss }' "$1" "$2"
}

# --- 3j, second branch: a gate loosened in project.conf (HARNESS-083) ---------
#
# A lowered floor or a deleted evidence line is not an ADDED line, so no needle
# sees it, and project.conf classifies as `harness`, which the category test
# above never reads. So the walk takes that one file by PATH, beside the
# category test and not through it, and compares it before and after the
# commit, as 3i reads a manifest. A finding is refused as [gate-loosened] and
# declared through the same ## Suppressions hatch: one line names the path and
# the id, and so covers every loosening in the file, because splitting a suite
# in two lowers a floor and changes an evidence regex as one decision.
#
# project_conf_loosenings <before-file> <after-file>   Prints one
# `<gate id>\t<what>\t<before>\t<after>` line per finding: a BOOTSTRAPPED
# finding first, then the order of the BEFORE file's lines, then any
# `slow`/`ondemand`/`waiver` line added on a gate that was required. Lines are
# parsed as gates.sh parses them: BOOTSTRAPPED is read first, as gates.sh reads
# it; then blank and `#` lines are skipped - so a commented example
# `#   covers | ...` is a comment, never a covers line removed - then a line
# with no `|`; kind and id are fields 1 and 2, trimmed, and the value is the
# rest from field 3, its `|`s kept. A gate's severity is field 3 and its command
# the rest from field 5.
#
#   BOOTSTRAPPED yes -> A      id BOOTSTRAPPED; each side is the first line
#                              matching ^BOOTSTRAPPED= (none for `BOOTSTRAPPED =`),
#                              the text after `=` with all whitespace removed,
#                              empty or no line meaning `no`; before is `yes` and
#                              after is anything else. `no -> yes` is silent
#   evidence line removed      the gate's FIRST evidence line - the one gates.sh's
#                              table_get uses - is a regex before and is `-`,
#                              empty or absent after; `-` and an empty value are
#                              no evidence on either side (gates.sh matches an
#                              empty regex against every line), and a line added
#                              below the first is no finding
#   floor line removed         likewise, an empty value being no floor on either
#                              side; `floor lowered B -> A` when both sides have
#                              one and the first is lower AFTER, as numbers
#                              (`40 -> 40.0` is no finding)
#   covers line removed G      per glob; `discovery line removed` per discovery id
#   required -> S              the gate was exactly `required` before and is
#                              anything else after (`optional`, `advisory`,
#                              `Required`, empty), since gates.sh treats every
#                              such value as optional; S is printed as written
#   gate removed               and nothing else for that id: its evidence, floor
#                              and covers lines went with it. A deleted file is
#                              an empty after side, so every gate is removed
#   threshold lowered F B -> A / threshold removed F B   per threshold flag name
#                              in the command of a gate on both sides: lowered
#                              when the after side's FIRST, LAST, LOWEST or
#                              HIGHEST value is below the before side's same one
#                              - what a first-wins parser, a last-wins parser
#                              (argparse), "any lower repeat" and a lowered
#                              middle repeat each move - so an unchanged
#                              `=10 =90` is silent. B -> A is the pair of the
#                              first statistic that fell, in that order; removed
#                              is `threshold removed F <HIGHEST before>` when no
#                              occurrence is left after, and a flag only AFTER is
#                              no finding
#   K added on required gate   K is slow, ondemand or waiver, the line is new, and
#                              the gate is required on the BEFORE side
#
# Tightening is silent by construction: every test above is "worse after". The
# side is decided by file NAME, not `FNR == 1`: an empty before file has no first
# record, and the after file would be read as the before side. The flag ERE uses
# `[.]` rather than `\.`, which mawk and gawk do not read alike in a string.
project_conf_loosenings() {
  awk '
    function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
    function out(id, what, b, a) { printf "%s\t%s\t%s\t%s\n", id, what, b, a }
    # flags <side> <id> <command>   Per side and threshold flag name, the
    # HIGHEST (HI), LOWEST (LO), FIRST (FI) and LAST (LA) numbers; the first
    # occurrence before also fixes the names order. The `in` test comes before
    # any read of HI, which would create the element it asks about.
    function flags(s, id, cmd,   m, k, nm, val) {
      while (match(cmd, TF)) {
        m = substr(cmd, RSTART, RLENGTH); cmd = substr(cmd, RSTART + RLENGTH)
        k = match(m, /[ =]/); nm = substr(m, 1, k - 1); val = substr(m, k + 1)
        if (!((s, id, nm) in HI)) {
          HI[s, id, nm] = LO[s, id, nm] = FI[s, id, nm] = val
          if (s == 1) { FN[id]++; FL[id, FN[id]] = nm }
        } else {
          if (val + 0 > HI[s, id, nm] + 0) HI[s, id, nm] = val
          if (val + 0 < LO[s, id, nm] + 0) LO[s, id, nm] = val
        }
        LA[s, id, nm] = val
      }
    }
    BEGIN { TF = "--(fail-under[-a-z]*|cov-fail-under|coverage[.]thresholds[.][a-z]*|min-coverage|threshold)[ =][0-9]+([.][0-9]+)?" }
    {
      s = (FILENAME == ARGV[1]) ? 1 : 2
      sub(/\r$/, "")
      # gates.sh: the first line matching ^BOOTSTRAPPED=, the text after the
      # `=` with every whitespace character removed. Stripping the CR first
      # changes nothing, since that removal would take it anyway.
      if (!HB[s] && substr($0, 1, 13) == "BOOTSTRAPPED=") {
        HB[s] = 1; BS[s] = substr($0, 14); gsub(/[[:space:]]/, "", BS[s])
      }
      t = trim($0)
      if (t == "" || substr(t, 1, 1) == "#") next
      if (!(i = index(t, "|"))) next
      kind = trim(substr(t, 1, i - 1)); r = substr(t, i + 1)
      j = index(r, "|"); id = trim(j ? substr(r, 1, j - 1) : r); v = j ? trim(substr(r, j + 1)) : ""
      if (id == "") next
      if (s == 1) { n++; K[n] = kind; I[n] = id; V[n] = v } else { na++; AK[na] = kind; AI[na] = id }
      if (kind == "gate") {
        if ((s, id) in G) next
        G[s, id] = 1
        j = index(v, "|"); SEV[s, id] = trim(j ? substr(v, 1, j - 1) : v)
        cmd = ""; if (j) { r = substr(v, j + 1); j = index(r, "|"); if (j) cmd = substr(r, j + 1) }
        flags(s, id, cmd)
      }
      else if (kind == "evidence") { if (!((s, id) in EV)) EV[s, id] = v }
      else if (kind == "floor") { if (!((s, id) in FLR)) FLR[s, id] = v }
      else if (kind == "covers") CV[s, id, v] = 1
      else if (kind == "discovery") DS[s, id] = 1
      else if (kind == "slow" || kind == "ondemand" || kind == "waiver") XL[s, kind, id] = 1
    }
    END {
      b = (BS[1] == "") ? "no" : BS[1]; a = (BS[2] == "") ? "no" : BS[2]
      if (b == "yes" && a != "yes") out("BOOTSTRAPPED", "BOOTSTRAPPED yes -> " a, b, a)
      for (k = 1; k <= n; k++) {
        kind = K[k]; id = I[k]; v = V[k]
        gone = ((1, id) in G) && !((2, id) in G)
        if (kind == "gate") {
          if (SEEN["g", id]++) continue
          if (gone) { out(id, "gate removed", "", ""); continue }
          if (SEV[1, id] == "required" && SEV[2, id] != "required") out(id, "required -> " SEV[2, id], "required", SEV[2, id])
          for (q = 1; q <= FN[id]; q++) {
            nm = FL[id, q]; b = HI[1, id, nm]
            if (!((2, id, nm) in HI)) out(id, "threshold removed " nm " " b, b, "")
            else {
              # Four statistics, judged in a fixed order; the refusal names
              # the before and after of the first one that fell.
              fb = fa = ""
              if (FI[2, id, nm] + 0 < FI[1, id, nm] + 0) { fb = FI[1, id, nm]; fa = FI[2, id, nm] }
              else if (LA[2, id, nm] + 0 < LA[1, id, nm] + 0) { fb = LA[1, id, nm]; fa = LA[2, id, nm] }
              else if (LO[2, id, nm] + 0 < LO[1, id, nm] + 0) { fb = LO[1, id, nm]; fa = LO[2, id, nm] }
              else if (HI[2, id, nm] + 0 < HI[1, id, nm] + 0) { fb = HI[1, id, nm]; fa = HI[2, id, nm] }
              if (fb != "") out(id, "threshold lowered " nm " " fb " -> " fa, fb, fa)
            }
          }
        }
        else if (kind == "discovery") {
          if (!SEEN["d", id]++ && !((2, id) in DS)) out(id, "discovery line removed", "", "")
        }
        else if (gone) continue
        else if (kind == "evidence") {
          if (SEEN["e", id]++ || EV[1, id] == "-" || EV[1, id] == "") continue
          if (!((2, id) in EV) || EV[2, id] == "-" || EV[2, id] == "") out(id, "evidence line removed", "", "")
        }
        else if (kind == "floor") {
          if (SEEN["f", id]++ || FLR[1, id] == "") continue
          if (!((2, id) in FLR) || FLR[2, id] == "") out(id, "floor line removed", FLR[1, id], "")
          else if (FLR[2, id] + 0 < FLR[1, id] + 0) out(id, "floor lowered " FLR[1, id] " -> " FLR[2, id], FLR[1, id], FLR[2, id])
        }
        else if (kind == "covers") {
          if (!SEEN["c", id, v]++ && !((2, id, v) in CV)) out(id, "covers line removed " v, v, "")
        }
      }
      for (k = 1; k <= na; k++) {
        kind = AK[k]; id = AI[k]
        if (kind != "slow" && kind != "ondemand" && kind != "waiver") continue
        if (((1, kind, id) in XL) || SEEN["a", kind, id]++) continue
        if (SEV[1, id] == "required") out(id, kind " added on required gate", "", "")
      }
    }' "$1" "$2"
}

# sup_verdict <path> <rule id> <refusal>   One finding of either branch: the
# `ok` line once per path and id when ## Suppressions declares it, otherwise the
# refusal, with what a partial entry naming the path is missing.
sup_verdict() {
  local st
  st="$(suppression_declared "$1" "$2" <<< "$sup_decl")"
  if [ "$st" = declared ]; then
    case "$sup_declared_seen" in
      *"|$2 $1|"*) ;;
      *) sup_declared_seen="$sup_declared_seen|$2 $1|"
         ok "suppression [$2] in '$1' is declared in ## Suppressions" ;;
    esac
    return 0
  fi
  sup_refused=1
  sup_more=""
  [ -n "$st" ] && sup_more=" The ## Suppressions line naming '$1' is missing $st."
  problem "$3$sup_more"
}

sup_conf=.claude/harness/project.conf
sup_table="$(suppression_needles)"
sup_decl="$(section "$sfile" "Suppressions" | strip_comments)"
sup_judged=0
sup_refused=0
sup_declared_seen=""
for c in $(git rev-list "$BASE"..HEAD 2>/dev/null); do
  c7="${c%${c#???????}}"
  # The source and config paths this commit changed, and project.conf by path;
  # a commit with none has nothing this rule could judge, in any phase.
  sup_paths=""
  for f in $(git diff-tree --no-commit-id --name-only -r "$c" 2>/dev/null); do
    case "$(classify "$f")" in source|config) sup_paths="$sup_paths $f" ;; esac
    if [ "$f" = "$sup_conf" ]; then
      case "$sup_paths " in *" $f "*) ;; *) sup_paths="$sup_paths $f" ;; esac
    fi
  done
  [ -n "$sup_paths" ] || continue
  # 3i skips a commit whose story file it cannot read. This one says so: a
  # commit the rule could not judge is never silently counted as clean.
  if ! git show "$c:$sfile" > "$cp" 2>/dev/null; then
    note "commit $c7: story file not readable at this commit; GREEN/GATES additions not judged"
    continue
  fi
  ph_at="$(frontmatter_value "$cp" phase)"; ph_at="${ph_at//[[:space:]]/}"
  # The documented GATES -> REVIEW step sets the phase and only then commits, so
  # work done in GATES can land in a commit whose own story says REVIEW. Its
  # first parent's committed phase says which phase the work was done in. A root
  # commit, or a parent with no story file, has no parent phase.
  case "$ph_at" in
    GREEN|GATES) ;;
    *) sup_pph=""
       if git show "$c^:$sfile" > "$cp" 2>/dev/null; then
         sup_pph="$(frontmatter_value "$cp" phase)"; sup_pph="${sup_pph//[[:space:]]/}"
       fi
       case "$sup_pph" in GREEN|GATES) ph_at="$ph_at, after $sup_pph" ;; *) continue ;; esac ;;
  esac
  sup_judged=$((sup_judged+1))
  for f in $sup_paths; do
    if [ "$f" = "$sup_conf" ]; then
      # A commit that created the file has no before side, and no findings. One
      # that deleted it is compared with an empty after side: every gate in it
      # was removed. The texts reach awk as files, never through -v.
      git cat-file -e "$c^:$f" 2>/dev/null || continue
      if git cat-file -e "$c:$f" 2>/dev/null; then
        sup_hits="$(project_conf_loosenings <(git show "$c^:$f" 2>/dev/null) <(git show "$c:$f" 2>/dev/null))"
      else
        sup_hits="$(project_conf_loosenings <(git show "$c^:$f" 2>/dev/null) /dev/null)"
      fi
      while IFS=$'\t' read -r sup_gid sup_what _; do
        [ -n "$sup_gid" ] || continue
        sup_verdict "$f" gate-loosened "story $sid: commit $c7 ($ph_at) loosened a gate in '$f' [gate-loosened]: $sup_gid: $sup_what. A gate is never loosened to reach green; if this is deliberate, declare it in ## Suppressions - one line carrying the path, the rule id and 'approved by <who>', with the reason."
      done <<< "$sup_hits"
      continue
    fi
    if ! git show --no-color --format= --unified=0 "$c" -- "$f" > "$dp" 2>/dev/null; then
      sup_refused=1
      problem "story $sid: commit $c7 ($ph_at) changed '$f', and its diff could not be read, so nothing can say the lines it added are not suppressions."
      continue
    fi
    { printf '%s\n--8<-- diff\n' "$sup_table"; cat "$dp"; } > "$cp"
    sup_hits="$(suppression_hits < "$cp")"
    [ -n "$sup_hits" ] || continue
    while IFS='|' read -r sup_n sup_rid sup_text; do
      [ -n "$sup_n" ] || continue
      sup_verdict "$f" "$sup_rid" "story $sid: commit $c7 ($ph_at) added a suppression to '$f' line $sup_n [$sup_rid]: $sup_text. GREEN and GATES may not silence a tool to reach green; if this one is needed, declare it in ## Suppressions - one line carrying the path, the rule id and 'approved by <who>', with the reason - and say why in that line."
    done <<< "$sup_hits"
  done
done
# Only over commits it actually judged, and only when it refused nothing: an ok
# over zero commits is the vacuous pass, and an ok beside a FAIL is two answers.
if [ "$sup_judged" -gt 0 ] && [ "$sup_refused" -eq 0 ]; then
  ok "GREEN/GATES added no suppression ($sup_judged commit(s) judged)"
fi

# --- 3k. A new ## Regressions or ## Amendments entry is adjudicated -----------
#
# A claim that the contract is wrong - an acceptance criterion, a threshold, a
# frozen test - is judged by a fresh lead-po dispatch on the ADJUDICATE row of
# models.conf, never by the orchestrator that wants the answer (HARNESS-102).
# The entry the claim justifies carries that dispatch's record, and this block
# reads the record. It cannot read the dispatch: a record establishes that
# somebody wrote down which model judged the claim, the same standing every
# record in a story has.
#
# The grammar is the story's Contract (C-1, C-2), read after HTML comments are
# removed and with lines inside a fence skipped:
#
#   entry head  ^ {0,3}((#{3,6} |- )(\*\*)?|\*\*)(R|AM)-[0-9]+([^0-9]|$)
#               R- in ## Regressions only, AM- in ## Amendments only
#   record      ^ {0,3}(- )?\*\*Adjudicated <id>:\*\* <who>
#               <who> = `<opus|fable|sonnet|haiku>` (resolved <name>)
#                     | requested by the user          (AM- only)
#
# The regexes are spelled without interval expressions (`{0,3}`), which an
# older mawk does not have. New is the working tree's ids minus the base copy's;
# prose added under an id the base already has is not judged. The base copy goes
# through the scratch file $cp, never a here-string or a pipe (3d says why).
#
# adj_scan <section-file> <R|AM>   One line per entry head, `head <id>`, and one
# per well-formed record, `rec <id> <model|user>`; each id once. Last, the line
# `unreadable` when the section cannot be read to its end (C-4 step 2a): a
# comment opener with no closer after it, or, comments removed, an odd number
# of fence lines - a line that opens and closes a fence on one line is read as
# an opener, so it counts as one. Also `unreadable` when the section has a head
# outside comments and fences and some line of the raw section shaped like a
# head names an id that is none of those heads: a stray pair (two one-line
# fences, a quoted opener and a later closer) balances both counts and hides
# what lies between. With no head at all, step 3's headless problem refuses it.
adj_scan() {
  awk -v p="$2" '{ s = s $0 "\n" }
    END {
      open = 0; raw = s; nh = 0
      while ((i = index(s, "<!--")) > 0) {
        r = substr(s, i); j = index(r, "-->")
        if (j == 0) { s = substr(s, 1, i - 1); open = 1; break }
        s = substr(s, 1, i - 1) substr(r, j + 3)
      }
      hre = "^ ? ? ?((####?#?#? |- )([*][*])?|[*][*])" p "-[0-9]+([^0-9]|$)"
      rre = "^ ? ? ?(- )?[*][*]Adjudicated " p "-[0-9]+:[*][*] "
      mre = "^`(opus|fable|sonnet|haiku)` [(]resolved [A-Za-z0-9._-]+[)]"
      n = split(s, L, "\n"); fence = 0
      for (k = 1; k <= n; k++) {
        l = L[k]
        if (l ~ /^[[:space:]]*(```|~~~)/) { fence = !fence; continue }
        if (fence) continue
        if (l ~ hre) {
          match(l, p "-[0-9]+"); id = substr(l, RSTART, RLENGTH)
          if (!(id in H)) { H[id] = 1; nh++; print "head " id }
        }
        if (match(l, rre)) {
          head = substr(l, 1, RLENGTH); rest = substr(l, RLENGTH + 1)
          match(head, p "-[0-9]+"); id = substr(head, RSTART, RLENGTH)
          who = ""
          if (match(rest, mre)) { who = substr(rest, 2); sub(/`.*/, "", who) }
          else if (p == "AM" && index(rest, "requested by the user") == 1) who = "user"
          if (who != "" && !(id in R)) { R[id] = 1; print "rec " id " " who }
        }
      }
      hid = 0
      if (nh > 0) {
        n = split(raw, L, "\n")
        for (k = 1; k <= n; k++)
          if (L[k] ~ hre) {
            match(L[k], p "-[0-9]+")
            if (!(substr(L[k], RSTART, RLENGTH) in H)) hid = 1
          }
      }
      if (open || fence || hid) print "unreadable"
    }' "$1"
}
adj_dir="$ROOT/.claude/state/check-boundaries"
adj_cur="$adj_dir/adjcur-$$.md"; adj_old="$adj_dir/adjold-$$.md"
adj_cs="$adj_dir/adjcs-$$.txt"; adj_os="$adj_dir/adjos-$$.txt"
adj_have_base=0
if git cat-file -e "$BASE:$sfile" 2>/dev/null && git show "$BASE:$sfile" > "$cp" 2>/dev/null; then
  adj_have_base=1
fi
# The planned model, from the ADJUDICATE row, read with plan.sh's field grammar:
# `|`-separated, each field trimmed, comment and blank lines ignored.
adj_planned="$(awk -F'|' '/^[[:space:]]*#/ || !/[^[:space:]]/ { next }
  { for (i = 1; i <= NF; i++) gsub(/^[[:space:]]+|[[:space:]]+$/, "", $i) }
  $1 == "model" && $2 == "ADJUDICATE" && $4 != "" { print $4; exit }' .claude/harness/models.conf 2>/dev/null)"
for adj_sec in Regressions Amendments; do
  case "$adj_sec" in Regressions) adj_p=R ;; *) adj_p=AM ;; esac
  section "$sfile" "$adj_sec" > "$adj_cur"
  has_content < "$adj_cur" || continue                                   # step 1
  if [ "$adj_have_base" = 1 ]; then section "$cp" "$adj_sec" > "$adj_old"; else : > "$adj_old"; fi
  adj_a="$(strip_comments < "$adj_cur" | sed 's/[[:space:]]*$//')"
  adj_b="$(strip_comments < "$adj_old" | sed 's/[[:space:]]*$//')"
  [ "$adj_a" = "$adj_b" ] && continue                                    # step 2
  adj_scan "$adj_cur" "$adj_p" > "$adj_cs"
  if grep -qx unreadable "$adj_cs"; then                                 # step 2a
    problem "story $sid: ## $adj_sec is unreadable: it holds an HTML comment opener (\`<!--\`) with no closer after it, or it ends inside a fenced block (an odd number of lines beginning with three backticks or three tildes; a line that opens and closes a fence on the same line counts as an opener). Or a line shaped like an entry head sits inside a comment or a fence and names an id that is no head outside them: a pair of stray lines (two one-line fences, or a quoted opener and a later closer) hides what lies between. Nothing hidden can be judged, so an entry there could pass unadjudicated. Close the comment, close the fence, or quote the opener together with its closer, or name it in words. For a hidden head: move the entry's head outside the comment or fence, or, if it is only an example, indent it four spaces or quote it inline; and write a fence's markers on lines of their own."
    continue
  fi
  adj_scan "$adj_old" "$adj_p" > "$adj_os"
  adj_heads="$(awk '$1 == "head" { print $2 }' "$adj_cs")"
  if [ -z "$adj_heads" ]; then                                           # step 3
    problem "story $sid: ## $adj_sec has new content and no entry head, so nothing can say which entry it is or whether it was adjudicated. An entry is headed $adj_p-<n> (\`### $adj_p-<n> (...)\`, \`**$adj_p-<n> (...)**\` or \`- **$adj_p-<n> (...)**\`, outside any HTML comment or fence), and carries its adjudication record in the same section: \`- **Adjudicated $adj_p-<n>:** \`<model>\` (resolved <name>), <date>, <what the fresh lead-po dispatch on the ADJUDICATE row reproduced>\`."
    continue
  fi
  adj_old_heads=" $(awk '$1 == "head" { printf "%s ", $2 }' "$adj_os")"
  adj_new=0; adj_bad=0
  for adj_id in $adj_heads; do
    case "$adj_old_heads" in *" $adj_id "*) continue ;; esac
    adj_new=$((adj_new+1))
    adj_m="$(awk -v i="$adj_id" '$1 == "rec" && $2 == i { print $3; exit }' "$adj_cs")"
    if [ -z "$adj_m" ]; then                                             # step 4
      adj_bad=1
      adj_user=""
      [ "$adj_p" = AM ] && adj_user=" A change the user asked for unprompted is not a claim and has no dispatch: \`- **Adjudicated $adj_id:** requested by the user, <date>\`."
      problem "story $sid: ## $adj_sec entry $adj_id is new and has no adjudication record. A claim that the contract is wrong is judged by a fresh lead-po dispatch on the ADJUDICATE row (the model from \`bash scripts/plan.sh models $sid\`), not by the orchestrator; write its record in ## $adj_sec, on a line of its own outside any HTML comment or fence: \`- **Adjudicated $adj_id:** \`<model>\` (resolved <name>), <date>, <what it reproduced, or the review round and finding it came from>\`, where <model> is opus, fable, sonnet or haiku.$adj_user"
      continue
    fi
    if [ "$adj_m" != user ] && [ -n "$adj_planned" ] && [ "$adj_m" != "$adj_planned" ]; then   # step 5
      note "story $sid: ## $adj_sec: the adjudication record for $adj_id names \`$adj_m\`, and the ADJUDICATE row of models.conf plans \`$adj_planned\`; accepted - ## Model guidance should say why the dispatch departed from the plan"
    fi
  done
  if [ "$adj_new" -gt 0 ] && [ "$adj_bad" -eq 0 ]; then                  # step 6
    ok "## $adj_sec: every new entry carries an adjudication record"
  fi
done

exit $fail
