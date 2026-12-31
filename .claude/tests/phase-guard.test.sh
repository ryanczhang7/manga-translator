#!/usr/bin/env bash
# Regression suite for .claude/hooks/phase-guard.sh.
#
# Two halves, and the first is the one that matters:
#
#   * Commands that must NOT be blocked. A lock with false positives teaches
#     the agent that blocks are noise, which is precisely the instinct law 5
#     of CLAUDE.md exists to suppress. Every case here was a real block
#     observed in a real session, or is one quoting away from being one.
#   * Commands that MUST be blocked, asserted on the path the guard reports -
#     not merely on the fact that something was blocked. A guard that refuses
#     `sed -i 's|a|b|' src/main.ts` because it thinks the path is `s` is
#     right by accident and will be wrong the next time.
#
# fixture-only: CLAUDE.md
#   names it only in comments; never reads the file.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FIX="$(make_fixture)"
# HARNESS-031 builds its own fixture (C-3: never append a rule to the shared FIX,
# or every later block inherits it) and adds it here.
H031_FIXES=""
trap 'rm -rf "$FIX" $H031_FIXES' EXIT

# ---------------------------------------------------------------------------
describe "RED: quoted arguments are not shell syntax"
set_phase "$FIX" RED

# A sed script whose delimiter is `|`. The command writes .gitignore (harness,
# allowed in RED); the sed script must not be mistaken for the target.
assert_allowed "$FIX" 'sed -i "s|^a/$|a/\nb/|" .gitignore' 'sed -i with | delimiter, writing harness'

# An arrow inside a quoted awk program is not a redirect. This one is a READ:
# the old extractor blocked a pipeline that wrote nothing at all.
assert_allowed "$FIX" "awk '/^## Handoff: RED -> GREEN/,/^## Gate results/' docs/notes.md" 'arrow inside a quoted awk program'

# An operator inside a quoted grep pattern, reading a source file in RED.
assert_allowed "$FIX" "grep -oE 'x>y' src/main.ts" 'operator inside a quoted grep pattern'

# An operator inside a commit message.
assert_allowed "$FIX" 'git commit -m "fix: a > b"' 'operator inside a commit message'

# Four more shapes, all observed blocking correct commands in one story. They
# are here because they are the ones a story actually reaches for while proving
# a test discriminates, and each was reported on a nonsense path - `0)`, `0`,
# `s`, `turnPx` - which is how a false positive teaches an agent to stop
# reading denials.
#
# A numeric comparison inside an awk program is not a redirect.
assert_allowed "$FIX" "awk 'BEGIN { while ((getline line < f) > 0) n++ }' src/main.ts" 'awk getline compared against 0'

# A docs append whose TEXT mentions the operator. The note recording the
# previous trip was itself blocked, on the path `0`.
assert_allowed "$FIX" "printf '%s\n' 'the > operator, in prose' >> docs/notes.md" 'prose quoting an operator, appended to docs'

# A word boundary in a grep pattern. Reads source; writes nothing.
assert_allowed "$FIX" "grep -n 'foo\\b' src/main.ts" 'word boundary in a grep pattern'

# A heredoc body is data, not shell. The only real target here is docs/notes.md.
assert_allowed "$FIX" 'cat > docs/notes.md <<'"'"'EOF'"'"'
to write it by hand: cat > src/main.ts
EOF' 'heredoc body containing a redirect'

# An escaped operator outside quotes is not an operator either.
assert_allowed "$FIX" 'echo "a \> b" > docs/notes.md' 'escaped redirect inside a string'

# Plain reads.
assert_allowed "$FIX" 'cat src/main.ts' 'reading source'
assert_allowed "$FIX" 'grep -rn "export" src/' 'grepping source'
assert_allowed "$FIX" 'git diff -- src/main.ts' 'diffing source'

# ---------------------------------------------------------------------------
describe "RED: real writes to source are still blocked"

assert_blocked "$FIX" 'echo x > src/main.ts'            src/main.ts 'redirect into source'
assert_blocked "$FIX" 'echo x >> src/main.ts'           src/main.ts 'append into source'
assert_blocked "$FIX" 'echo x | tee src/main.ts'        src/main.ts 'tee into source'
assert_blocked "$FIX" 'cp docs/notes.md src/main.ts'    src/main.ts 'cp onto source'
assert_blocked "$FIX" 'mv docs/notes.md src/main.ts'    src/main.ts 'mv onto source'
assert_blocked "$FIX" 'rm src/main.ts'                  src/main.ts 'rm source'
assert_blocked "$FIX" 'touch src/new.ts'                src/new.ts  'touch new source'

# ---------------------------------------------------------------------------
describe "RED: a here-string does not open a heredoc"

# `<<<` is a HERE-STRING. It opens nothing, and the word after it is its data,
# not a delimiter. mask_shell_quotes read the SECOND `<` of `<<<` as the start
# of a heredoc - from there, `<< "$paths"` matches the opener pattern - and took
# `$paths` for a delimiter. Every following line was then masked as heredoc
# body, waiting for a line equal to `$paths` that never arrives.
#
# On a one-line command nothing was lost, because the false delimiter only takes
# effect from the NEXT line. On a multi-line command it opened the lock: the
# redirect below arrived as `\004` and the guard saw no write target at all.
#
# Found while building scripts/check-grep-count.sh, which reads source through
# the same masker and was silently scanning a fraction of every file that uses
# a here-string - `scripts/plan.sh` from line 108 on, and nineteen suites.
assert_blocked "$FIX" 'grep x <<< "$data"
echo hi > src/main.ts' src/main.ts 'a redirect on the line after a here-string'

# The same shape with the here-string on the same line, which always worked -
# so a fix that only handles the multi-line case cannot pass both.
assert_blocked "$FIX" 'grep x <<< "$data" > src/main.ts' src/main.ts \
  'a redirect after a here-string on one line'

# And the control that keeps the fix honest: a REAL heredoc still opens one, so
# its body is still data. `>` in the body is prose, not a redirect.
assert_allowed "$FIX" 'cat > docs/notes.md <<'"'"'EOF'"'"'
echo hi > src/main.ts
EOF' 'a real heredoc body is still data, not syntax'

# The one the misparse was hiding: the target is the file, not the sed script.
assert_blocked "$FIX" "sed -i 's|a|b|' src/main.ts"     src/main.ts 'sed -i with | delimiter, writing source'
assert_blocked "$FIX" "sed -i 's/a/b/' src/main.ts"     src/main.ts 'sed -i with / delimiter, writing source'

# A quoted target keeps its spaces instead of being split into fragments.
assert_blocked "$FIX" 'echo x > "src/my file.ts"'       'src/my file.ts' 'quoted target containing a space'

# THE SAME PROPERTY THROUGH EVERY OTHER EXTRACTOR, and it is load-bearing for a
# finding rather than decoration.
#
# The field report's last open item says `path_is_implausible` accepts a
# candidate containing spaces, so a mis-parse is denied as a phase violation
# naming a file that does not exist - and warns that the obvious fix, "a space
# means the parse leaked", would break the assertion above.
#
# Measured, and neither half survives. The predicate is called while the
# candidate is STILL MASKED, and masking replaces the spaces inside a quoted or
# escaped span - so a quoted path arrives as one token with no real space in it,
# and every extractor takes a single `awk` field, which cannot contain one
# either. Ten shapes were tried and none produced a candidate carrying a real
# space. The rule would not break these; it would have no input at all.
#
# That conclusion rests entirely on masking holding through EVERY extractor, and
# only the redirect one was pinned. These are the others. If masking ever stops
# holding, a quoted path splits into fields and these go red - which is the
# alarm the finding needs and did not have.
assert_blocked "$FIX" 'rm -rf "src/a b"'                'src/a b'        'rm, a quoted path with a space'
assert_blocked "$FIX" 'touch "src/c d.ts"'              'src/c d.ts'     'touch, the same'
assert_blocked "$FIX" 'tee "src/x y.ts"'                'src/x y.ts'     'tee, the same'
assert_blocked "$FIX" 'cp docs/notes.md "src/e f.ts"'   'src/e f.ts'     'cp, on its destination'
assert_blocked "$FIX" 'mv docs/notes.md "src/g h.ts"'   'src/g h.ts'     'mv, the same'
# A BACKSLASH-ESCAPED space is the other spelling, and the masker knows it too.
assert_blocked "$FIX" 'touch src/my\ file.ts'           'src/my file.ts' 'an escaped space, not a quoted one'
assert_blocked "$FIX" 'cp docs/notes.md src/i\ j.ts'    'src/i j.ts'     'and through cp'

assert_blocked "$FIX" 'echo x > src/main.ts' src/main.ts 'redirect into source (Bash)'
r="$(guard "$FIX" Write file_path src/main.ts)"
assert_contains "Write tool is blocked in RED" "category: source" "$r"
r="$(guard "$FIX" Edit file_path "$FIX/src/main.ts")"
assert_contains "Edit tool is blocked on an absolute path" "category: source" "$r"

# The other two tool names CLAUDE.md promises the lock covers. Neither string
# appeared anywhere in this suite, so narrowing the case to `Write|Edit)` -
# which switches the lock OFF for both - passed 145 of 145. MultiEdit is the
# ordinary tool for a multi-hunk edit, so that is not the lock failing on an
# exotic path; it is the lock failing on the routine one.
r="$(guard "$FIX" MultiEdit file_path src/main.ts)"
assert_contains "MultiEdit is blocked in RED" "category: source" "$r"
assert_contains "and names the path it refused" "path:     src/main.ts" "$r"

# NotebookEdit names its target in `notebook_path`, never in `file_path`, so it
# needs its own check_path call - and deleting that call passed 145 of 145 too.
r="$(guard "$FIX" NotebookEdit notebook_path src/analysis.ipynb)"
assert_contains "NotebookEdit is blocked on notebook_path" "category: source" "$r"
assert_contains "and names the notebook" "path:     src/analysis.ipynb" "$r"


# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
describe "RED may declare what its tests need, and nothing else"

# H22. RED writes the failing test; a failing test routinely needs a test-only
# dependency - a temp-directory crate, an async pytest plugin, a snapshot
# matcher - and in every ecosystem that is declared in the same manifest as the
# production dependencies. The lock classified the whole manifest as `config`,
# froze it in RED, and left the agent a refusal with no sanctioned next step,
# which is the condition under which agents invent one.
#
# Note the asymmetry that made it more than an inconvenience: GREEN could add
# ANY dependency it liked, because config is writable there. The phase forbidden
# from touching production code was the only one that could not say what its
# tests needed.
set_phase "$FIX" RED
assert_allowed "$FIX" 'echo x >> Cargo.toml'      'RED may write Cargo.toml'
assert_allowed "$FIX" 'echo x >> package.json'    'RED may write package.json'
assert_allowed "$FIX" 'echo x >> pyproject.toml'  'RED may write pyproject.toml'
# The lockfile too, or the install that follows the declaration cannot complete.
assert_allowed "$FIX" 'echo x >> Cargo.lock'      'RED may write the lockfile'
assert_allowed "$FIX" 'echo x >> pnpm-lock.yaml'  'RED may write pnpm-lock.yaml'

# What the manifest permission is NOT. Splitting manifests out of `config` must
# not hand RED the rest of the configuration: a build config, a container
# definition or a tsconfig is production surface and stays frozen.
assert_blocked "$FIX" 'echo x >> tsconfig.json'   tsconfig.json   'tsconfig is still config'
assert_blocked "$FIX" 'echo x >> vite.config.ts'  vite.config.ts  'a build config is still config'
assert_blocked "$FIX" 'echo x >> Dockerfile'      Dockerfile      'a Dockerfile is still config'
assert_blocked "$FIX" 'echo x >> go.mod'          go.mod          'go.mod has no dev section, so it stays config'

# And the phases that could always write these still can.
set_phase "$FIX" GREEN
assert_allowed "$FIX" 'echo x >> Cargo.toml'   'GREEN may still write a manifest'
assert_allowed "$FIX" 'echo x >> tsconfig.json' 'GREEN may still write config'
set_phase "$FIX" REVIEW
assert_blocked "$FIX" 'echo x >> Cargo.toml'   Cargo.toml 'REVIEW may not write a manifest'
set_phase "$FIX" RED

# ---------------------------------------------------------------------------
describe "a redirect belongs to the redirect rule and to no other"
set_phase "$FIX" RED

# H1 again, in the shipped harness, found by a consuming project re-verifying
# the field report against the version it had just vendored.
#
# Every rule except the redirect one takes a word off the end of its match, and
# none of them knew a redirect could be attached. So `cp a b 2>/dev/null` was
# refused on a path of `2>/dev/null`, and `rm a 2>/dev/null` on a path of `2` -
# a different token, because THAT rule's character class excludes `>` and so
# truncates at it, leaving the bare file descriptor behind as the candidate.
#
# The two shapes matter to keep separate. A fix that only declines candidates
# containing `>` cures cp and mv and leaves rm and touch refusing on `2`, which
# is this finding's standing warning arriving on schedule: do not enumerate
# shapes, because the next one is already out there.
assert_allowed "$FIX" 'cp docs/notes.md docs/copy.md 2>/dev/null'    'cp with stderr redirected'
assert_allowed "$FIX" 'cp docs/notes.md docs/copy.md >/dev/null'     'cp with stdout redirected'
assert_allowed "$FIX" 'cp docs/notes.md docs/copy.md 1>/dev/null'    'cp with an explicit fd'
assert_allowed "$FIX" 'mv docs/notes.md docs/copy.md 2>/dev/null'    'mv with stderr redirected'
assert_allowed "$FIX" 'rm docs/notes.md 2>/dev/null'                 'rm with stderr redirected'
assert_allowed "$FIX" 'touch docs/notes.md 2>/dev/null'              'touch with stderr redirected'
assert_allowed "$FIX" 'cat docs/notes.md | tee docs/copy.md > /dev/null' 'tee whose output is discarded'
assert_allowed "$FIX" "sed -i 's/a/b/' .gitignore 2>/dev/null"       'sed -i with stderr redirected'

# The controls, and they are the point: a real write does not become invisible
# by having a redirect attached to it. Each must still be refused, and refused
# on the FILE - a guard that blocks the right command on the wrong path is
# right by accident and will be wrong next time.
assert_blocked "$FIX" 'cp docs/notes.md src/main.ts 2>/dev/null'  src/main.ts 'a real cp, stderr redirected'
assert_blocked "$FIX" 'mv docs/notes.md src/main.ts 2>/dev/null'  src/main.ts 'a real mv, stderr redirected'
assert_blocked "$FIX" 'rm src/main.ts 2>/dev/null'                src/main.ts 'a real rm, stderr redirected'
assert_blocked "$FIX" 'touch src/new.ts 2>/dev/null'              src/new.ts  'a real touch, stderr redirected'
assert_blocked "$FIX" 'echo x | tee src/main.ts > /dev/null'      src/main.ts 'a real tee whose output is discarded'
assert_blocked "$FIX" 'echo x > src/main.ts 2>/dev/null'          src/main.ts 'a real redirect, with stderr also redirected'

# TWO clauses, not one. `>/dev/null 2>&1` is the commonest redirect idiom in
# shell, and every fixture above uses a single clause - so dropping the `g` from
# the NOREDIR sed leaves all of them green while turning each of these into a
# denial on a path of `2` or `2>`. One character, no assertion, and H1 reopened
# after three field reports and two audits closed it.
assert_allowed "$FIX" 'rm docs/notes.md >/dev/null 2>&1'              'rm, stdout and stderr both redirected'
assert_allowed "$FIX" 'cp docs/notes.md docs/copy.md >/dev/null 2>&1' 'cp, two clauses'
assert_allowed "$FIX" 'mv docs/notes.md docs/copy.md >/dev/null 2>&1' 'mv, two clauses'
assert_allowed "$FIX" 'touch docs/notes.md >/dev/null 2>&1'           'touch, two clauses'
assert_allowed "$FIX" 'rm -rf dist 1>/dev/null 2>/dev/null'           'two clauses, both with explicit fds'

# The controls: a strip greedy enough to swallow a second clause is also greedy
# enough to swallow the target, and that failure looks identical from outside.
assert_blocked "$FIX" 'cp docs/notes.md src/main.ts >/dev/null 2>&1' src/main.ts 'a real cp behind two clauses'
assert_blocked "$FIX" 'rm src/main.ts >/dev/null 2>&1'               src/main.ts 'a real rm behind two clauses'

# ---------------------------------------------------------------------------
describe "an option's argument is not the file being written"
set_phase "$FIX" RED

# H1's tenth shape, found by the second mutation audit. The rm/touch rule splits
# its match into words and drops anything starting with `-`, but never the WORD
# AFTER an option that takes one. So a timestamp became the write target:
#
#   touch -t 202601010000 docs/notes.md   refused, path: 202601010000
#   touch -d 2026-01-01   docs/notes.md   refused, path: 2026-01-01
#
# The third case is the one that matters most, because it is not a nonsense
# path - it is a real file, and a READ of it:
#
#   touch -r src/main.ts docs/a.md        refused, path: src/main.ts
#
# `-r` names the reference file whose timestamp is copied FROM. Refusing on it
# denies a legitimate command by pointing at a file it only reads, which is
# the most convincing kind of wrong denial: the path is real, so the message
# looks correct.
assert_allowed "$FIX" 'touch -t 202601010000 docs/notes.md' 'touch -t, timestamp is not a path'
assert_allowed "$FIX" 'touch -d 2026-01-01 docs/notes.md'   'touch -d, date is not a path'
assert_allowed "$FIX" 'touch -r src/main.ts docs/a.md'      'touch -r, the reference is only read'
assert_allowed "$FIX" 'touch --reference=src/main.ts docs/a.md' 'touch --reference=, attached form'
assert_allowed "$FIX" 'rm -f docs/notes.md'                 'rm -f still fine'

# And the controls, because an option-skipping rule that skips one word too many
# stops seeing the target. Each of these must still be refused, on the FILE.
assert_blocked "$FIX" 'touch -t 202601010000 src/main.ts' src/main.ts 'a real touch behind -t'
assert_blocked "$FIX" 'touch -d 2026-01-01 src/main.ts'   src/main.ts 'a real touch behind -d'
assert_blocked "$FIX" 'touch -r docs/notes.md src/main.ts' src/main.ts 'the TARGET of -r is still judged'
assert_blocked "$FIX" 'rm -rf src/main.ts'                src/main.ts 'rm -rf still refused'
assert_blocked "$FIX" 'touch src/new.ts'                  src/new.ts  'plain touch still refused'
describe "RED: a path in a variable is still a path"

# The loophole every agent found. The guard used to discard any candidate
# containing `$`, silently, so the ONE recipe the harness's own rules push an
# agent towards in RED - mutate the production file, watch the corrected test
# fail, revert - went through unchecked. Three source files were mutated this
# way in one corrective RED pass, on written instruction, because nothing else
# in the harness permitted touching them. The lock did not fail open here; it
# was open.
#
# An assignment in the same command is what the guard can see, so it is what it
# resolves. Anything else declines and says so in the log.
assert_blocked "$FIX" 'F=src/main.ts; sed -i '"'"'s/a/b/'"'"' "$F"'   src/main.ts 'sed -i on a path held in a variable'
assert_blocked "$FIX" 'F=src/main.ts; sed -i '"'"'s/a|b/c/'"'"' "$F"' src/main.ts 'the sed delimiter is not the target, even via a variable'
assert_blocked "$FIX" 'F=src/main.ts; sed -i '"'"'s/a;b/c/'"'"' "$F"' src/main.ts 'a semicolon inside the expression is not a separator'
assert_blocked "$FIX" 'OUT="src/main.ts"; echo x > "$OUT"'            src/main.ts 'redirect into a path held in a variable'
assert_blocked "$FIX" 'D=src; rm "$D/main.ts"'                        src/main.ts 'variable holding a directory'
assert_blocked "$FIX" 'F=src/main.ts; sed -i '"'"'s/a/b/'"'"' "${F}"' src/main.ts 'braced expansion'

# Not every `$` can be resolved: the guard reads one command string and has no
# access to the shell's environment. An unresolvable target is inconclusive,
# so it declines and logs the token - the same contract as any other parse the
# guard does not believe. It must not pretend to have checked it.
assert_allowed "$FIX" 'sed -i '"'"'s/a/b/'"'"' "$EXPORTED_ELSEWHERE"' 'a variable assigned in an earlier command'
rm -f "$FIX/.claude/state/phase-guard-declined.log"
guard_bash "$FIX" 'sed -i '"'"'s/a/b/'"'"' "$EXPORTED_ELSEWHERE"' >/dev/null
assert_contains "and the decline is logged with its token" 'EXPORTED_ELSEWHERE' \
  "$(cat "$FIX/.claude/state/phase-guard-declined.log" 2>/dev/null)"

# A longer name must not be eaten by a shorter one that prefixes it.
assert_blocked "$FIX" 'F=docs; FILE=src/main.ts; rm "$FILE"' src/main.ts 'the longest matching name wins'

# ---------------------------------------------------------------------------
describe "scripts/mutate.sh is the sanctioned way to mutate a frozen file"

# H14: the harness requires a diagnostic mutation of production source in RED
# (watch a corrected test fail against the behaviour it claims to pin) and in
# GREEN (verify a handoff's mutation table). mutate.sh backs the file up,
# applies the expression, runs a command, restores and verifies - so the file
# it names is not a write the lock has to care about, in any phase.
assert_allowed "$FIX" "bash scripts/mutate.sh src/main.ts 's/a/b/' -- true" 'mutate.sh naming a source file in RED'
assert_allowed "$FIX" "bash scripts/mutate.sh src/main.ts 's|a|b|' -- pnpm exec vitest run" 'mutate.sh with a | delimiter'

# The exemption is the FILE argument and nothing else. A payload that writes
# somewhere the phase forbids is judged like any other command: mutate.sh is not
# a phase escape hatch with a `--` in front of it.
#
# It is not a sandbox either, and the boundary is the same one the guard has
# everywhere else: what is inside `sh -c '...'` is a quoted string, so it is
# data, and the guard does not read it - with or without mutate.sh in front. That
# fails open by design; mutate.sh adds no hole that a bare `sh -c` did not
# already have.
set_phase "$FIX" GREEN
assert_blocked "$FIX" "bash scripts/mutate.sh src/main.ts 's/a/b/' -- cp docs/notes.md tests/main.test.ts" \
  tests/main.test.ts 'a payload writing a frozen test is still blocked'
assert_allowed "$FIX" "bash scripts/mutate.sh src/main.ts 's/a/b/' -- cp docs/notes.md src/other.ts" \
  'a payload writing source in GREEN is allowed, like any other'
set_phase "$FIX" RED

# ---------------------------------------------------------------------------
describe "RED: the seven false positives reported from the field"
set_phase "$FIX" RED

# Every one of these was blocked in a single real story, across three agents.
# Three of them contain the harness's OWN phase vocabulary, which is exactly
# what the loop asks agents to grep for; a lock that fires on its own idiom is
# the fastest way to teach agents that blocks are noise.
assert_allowed "$FIX" "sed -n '/## Handoff: RED -> GREEN/,/## Gate results/p' docs/notes.md" \
  'sed -n over a phase-named range'
assert_allowed "$FIX" 'grep -n "GATES -> REVIEW" -A 6 docs/notes.md' \
  'grep for a phase transition'
assert_allowed "$FIX" "awk 'NR>=55 && NR<=80' docs/notes.md" \
  'awk line range with >='
assert_allowed "$FIX" 'cat > docs/notes.md <<'"'"'EOF'"'"'
s = (Math.imul(s, 1664525) + 1013904223) >>> 0
EOF' 'heredoc containing a shift operator'
assert_allowed "$FIX" 'cat > docs/notes.md <<'"'"'EOF'"'"'
// a vertex of degree >= 3
EOF' 'heredoc containing a comparison in a comment'
assert_allowed "$FIX" 'cat > docs/notes.md <<'"'"'EOF'"'"'
const kept = adjacency.filter((path) => !isDeferred(path))
EOF' 'heredoc containing an arrow function'
assert_allowed "$FIX" 'cd /tmp/harness-scratch-xyz && rm -rf gate-logs' \
  'rm of a relative path after cd out of the repo'

# ---------------------------------------------------------------------------
describe "RED: four more false positives, all of them read-only commands"
set_phase "$FIX" RED

# A second field report, a second story, four more denials - and every one of
# these commands only READ. The running total is eleven, which is the reason
# the guard now declines a parse it cannot believe instead of denying on it.
assert_allowed "$FIX" 'node --input-type=module <<'"'"'JS'"'"'
const p = process.argv[2]
console.log(p.length > 3)
JS' 'a heredoc-fed interpreter with no redirect anywhere in it'
assert_allowed "$FIX" 'grep -oE "> [^>]+ [0-9]+ms$" docs/notes.md' \
  'a grep pattern containing a redirect and a bracket expression'
assert_allowed "$FIX" 'grep -o "class=\"strong\">[^<]*" docs/notes.md' \
  'a grep pattern with an embedded double quote'

# The self-referential one: a heredoc writing a DOCS file was blocked because
# the prose inside it quoted the character the guard reads as a redirect. The
# guard classified a docs write as `source` on the strength of the file's own
# contents - while that file was documenting this very bug.
assert_allowed "$FIX" 'cat >> docs/notes.md <<'"'"'MARKDOWN'"'"'
The guard reported `path: >` for a command with no redirect in it.
Prose that quotes `>` or `>>` is data, not syntax.
MARKDOWN' 'a docs heredoc whose prose quotes the redirect character'


# ---------------------------------------------------------------------------
describe "A read-only command with no write in it, in any phase"
set_phase "$FIX" RED

# Two more field reports, and a kind no earlier case covers: every shape above
# was at least a command that wrote SOMETHING somewhere, so a guard that
# guessed the wrong target was still refusing a write. These write nothing
# under any parse. `node -e` counting characters in a file was refused on a
# path of `1`; an arrow function on a path of `n`; an awk program printing a
# string containing the operator on a path of `b`. The guard was not choosing
# the wrong target - it was inventing one.
assert_allowed "$FIX" "node -e 'console.log([1,2].filter(function(n){ return n > 1 }))'" \
  'a numeric comparison inside node -e'
assert_allowed "$FIX" "node -e 'console.log([1,2].filter(n => n === 1))'" \
  'an arrow function inside node -e'
assert_allowed "$FIX" "awk 'BEGIN{ print \"a>b\" }'" \
  'the operator inside a printed string literal'
assert_allowed "$FIX" "node -e 'console.log([\"x\"].filter(c => !(c.codePointAt(0) > 127)))'" \
  'an arrow function whose body negates a comparison'
assert_allowed "$FIX" "awk 'FNR>=791' docs/notes.md" \
  'a comparison operator inside an awk pattern'

# And the reason this block does not live under a phase heading. The bogus
# token falls through paths.conf to the fallback category, which is `source`,
# which every phase but SCAFFOLD freezes - so the defect is phase-independent
# and these fired in REVIEW, where a story is only meant to be answering
# review comments. A suite that only ever asserted in RED would have called
# this fixed while it still refused the same commands three phases later.
set_phase "$FIX" REVIEW
assert_allowed "$FIX" "node -e 'console.log([1,2].filter(function(n){ return n > 1 }))'" \
  'a numeric comparison inside node -e, in REVIEW'
assert_allowed "$FIX" "node -e 'console.log([1,2].filter(n => n === 1))'" \
  'an arrow function inside node -e, in REVIEW'
assert_allowed "$FIX" "awk 'BEGIN{ print \"a>b\" }'" \
  'the operator inside a printed string literal, in REVIEW'

# The easy wrong fix for all of the above is a scanner that gives up on any
# command it finds hard, which deletes the protection the guard exists for.
# These two pin what must survive it: a plain redirect, and - because case 4
# of the field report is "a heredoc BODY is data" - a real redirect on a line
# that also opens a heredoc. Meeting the heredoc rule by skipping heredoc
# commands wholesale fails here.
set_phase "$FIX" RED
assert_blocked "$FIX" 'echo x > src/main.ts' src/main.ts \
  'a plain redirect is still a write'
assert_blocked "$FIX" 'cat > src/main.ts <<'"'"'EOF'"'"'
export const x = 2
EOF' src/main.ts 'a real redirect on the same line as a heredoc'
# ---------------------------------------------------------------------------
describe "RED: the harness's own vocabulary in a commit message"
set_phase "$FIX" RED

# Third field report. A consuming project fixed the GATES -> REVIEW ordering in
# /advance-story, then wrote a commit message saying so - and the vendored
# guard read the arrow as a redirect into a file named REVIEW, classified it
# as source, and refused the commit. The message documenting the arrow-ordering
# fix was blocked by the arrow-parsing bug. Every story here names its handoff
# `RED -> GREEN` and every phase change is an arrow, so a commit message is
# not an unlucky input: it is the input.
assert_allowed "$FIX" 'git commit -m "WORLD-006: set the phase before committing at GATES -> REVIEW"' \
  'a commit message naming a phase transition'
assert_allowed "$FIX" 'git commit -am "advance-story: RED -> GREEN handoff must carry control values"' \
  'a commit message naming the handoff section'
assert_allowed "$FIX" 'git commit -F - <<'"'"'MSG'"'"'
Reorder GATES -> REVIEW

check-boundaries.sh reads the phase out of the committed frontmatter, so
`phase.sh set <id> REVIEW` has to run before the commit, not after it.
MSG' 'a multi-line commit message fed by heredoc'
assert_allowed "$FIX" 'git commit -m "$(printf "%s\n\n%s" "Fix GATES -> REVIEW" "Set the phase first.")"' \
  'a commit message built by command substitution'

# And the same words are still an operator when they are one.
assert_blocked "$FIX" 'echo "GATES -> REVIEW" > src/main.ts' src/main.ts \
  'the vocabulary quoted, the redirect not'

# ---------------------------------------------------------------------------
describe "RED: a double-quoted Windows path keeps its backslashes"
set_phase "$FIX" RED

# The scratchpad this harness tells agents to use is
# C:\Users\<you>\AppData\Local\Temp\claude\..., and an agent quotes it. The
# masker ate the backslashes, to_rel could not place the result outside the
# repository, and the guard denied a write to the scratchpad as `source`.
# Observed on a Windows machine during an audit of this very repository.
assert_allowed "$FIX" 'echo x > "C:\Users\ryanc\AppData\Local\Temp\claude\n.txt"' \
  'a double-quoted Windows path outside the repository'
assert_allowed "$FIX" 'cd "C:\Users\ryanc\AppData\Local\Temp\claude" && rm -rf x' \
  'cd into a double-quoted Windows path, then rm'
# And the same spelling INSIDE the repository is judged on the real path,
# not on a string with the separators removed.
FIXBS="$(printf '%s' "$FIX" | tr '/' '\134')"
assert_blocked "$FIX" "echo x > \"$FIXBS\\src\\main.ts\"" src/main.ts \
  'a double-quoted backslash path inside the repository'

# ---------------------------------------------------------------------------
describe "RED: three holes found by probing, closed"
set_phase "$FIX" RED

# A subshell's closing paren was glued onto the target, `a.ts)`, which the
# guard then declined as implausible. Declining is for tokens it cannot read;
# this one it could, once the paren is treated as the terminator it is.
assert_blocked "$FIX" '(cd src && echo x > a.ts)'      src/a.ts 'redirect inside a subshell'
assert_blocked "$FIX" 'cd src && (echo x > a.ts)'      src/a.ts 'subshell after a cd'
assert_blocked "$FIX" '(echo x > src/main.ts)'         src/main.ts 'parenthesised redirect'
# An apostrophe in a comment opened a quote that never closed, and masked a
# real redirect on the following line.
assert_blocked "$FIX" "$(printf 'echo hi # it%ss fine\necho x > src/main.ts' "'")" \
  src/main.ts 'a redirect after a commented apostrophe'
# The clobber form.
assert_blocked "$FIX" 'echo x >| src/main.ts'          src/main.ts 'clobber redirect'
# And a false positive from the same probe: an input redirect is a READ.
assert_allowed "$FIX" 'xargs touch < list'             'touch fed by an input redirect'

# ---------------------------------------------------------------------------
describe "RED: a parse the guard cannot believe declines rather than denies"
set_phase "$FIX" RED

# Backticks are not masked - the masker knows quotes and heredocs, not command
# substitution - so this extracts the token `\`mktemp\``, which has no
# extension and therefore classified as source and blocked. It names no file in
# this repository and the guard now says so by allowing it.
assert_allowed "$FIX" 'printf x > `mktemp`' 'a target the parse could not resolve'

# Fail-open has a floor: it applies to what the guard cannot read, never to
# what it can.
assert_blocked "$FIX" 'printf x > src/main.ts' src/main.ts 'a target it can read is still judged'

# ---------------------------------------------------------------------------
describe "RED: relative paths resolve against the command's own cwd"

# Out of the repo: nothing relative afterwards is a repo path.
assert_allowed "$FIX" 'cd /tmp/harness-scratch-xyz && echo x > main.ts' 'redirect after cd outside'
assert_allowed "$FIX" 'cd /tmp/scratch; touch src/main.ts'              'touch after cd outside'
assert_allowed "$FIX" 'cd "$TMPDIR" && rm -rf src'                      'cd to a variable is unaccountable'
assert_allowed "$FIX" 'cd - && rm -rf src'                              'cd - is unaccountable'
assert_allowed "$FIX" 'cd && rm -rf src'                                'bare cd goes home'
assert_allowed "$FIX" 'cd ~/scratch && rm -rf src'                      'cd into home is unaccountable'
assert_allowed "$FIX" 'cd .. && rm -rf src'              'cd above the repo root'
assert_allowed "$FIX" 'cd src/../.. && touch main.ts'    'a relative cd that climbs out'

# Still in the repo: the cwd makes the guard SHARPER, not looser. Measured
# against the root, `main.ts` is a path the classifier has never heard of;
# measured against src/, it is the source file the shell will really write.
assert_blocked "$FIX" 'cd src && echo x > main.ts'        src/main.ts 'redirect after cd into src'
assert_blocked "$FIX" 'cd ./src && touch new.ts'          src/new.ts  'touch after cd into ./src'
assert_blocked "$FIX" 'cd docs && rm ../src/main.ts'      src/main.ts 'relative path climbing back to source'
assert_blocked "$FIX" 'cd src && cd ../docs && cd ../src && rm main.ts' src/main.ts 'cd walked back and forth'

# An absolute path is unaffected by any of it.
assert_blocked "$FIX" "cd /tmp/scratch && rm $FIX/src/main.ts" src/main.ts 'absolute target after cd outside'

# A quoted directory name is still a directory name; the quote marks must not
# survive into the resolved path.
assert_blocked "$FIX" 'cd "src" && rm main.ts'      src/main.ts 'cd into a double-quoted directory'
assert_blocked "$FIX" "cd 'src' && rm main.ts"      src/main.ts 'cd into a single-quoted directory'
assert_allowed "$FIX" 'cd "/tmp/scratch" && rm -rf gate-logs' 'cd into a quoted path outside the repo'

# ---------------------------------------------------------------------------
describe "GREEN: tests are frozen, source is not"
set_phase "$FIX" GREEN

assert_allowed "$FIX" 'echo x > src/main.ts' 'writing source in GREEN'
assert_blocked "$FIX" 'echo x > tests/main.test.ts' tests/main.test.ts 'writing a test in GREEN'
r="$(guard "$FIX" Write file_path tests/main.test.ts)"
assert_contains "Write to a test is blocked in GREEN" "category: test" "$r"

# The control for the two assertions added in RED above, and it has to run in
# BOTH directions to be worth anything. "Deny whenever the tool is MultiEdit"
# satisfies a denial-only test perfectly well; what distinguishes a real lock is
# that the same tool in the same phase gets opposite verdicts from the CATEGORY.
r="$(guard "$FIX" MultiEdit file_path tests/main.test.ts)"
assert_contains "MultiEdit to a test is blocked in GREEN" "category: test" "$r"
r="$(guard "$FIX" MultiEdit file_path src/main.ts)"
assert_eq "but MultiEdit to source is allowed in GREEN" "" "$r"
r="$(guard "$FIX" NotebookEdit notebook_path tests/explore.ipynb)"
assert_contains "NotebookEdit to a test notebook is blocked in GREEN" "category: test" "$r"

# ---------------------------------------------------------------------------
describe "Generated output is not source"
set_phase "$FIX" RED

# Ignored by the fixture's .gitignore, so not authored, so not the lock's
# business - in any phase.
assert_allowed "$FIX" 'rm -rf .vitest'           'rm an ignored tool directory'
assert_allowed "$FIX" 'rm -rf playwright-report' 'rm an ignored report directory'
assert_allowed "$FIX" 'rm -rf node_modules'      'rm a vendor directory'
assert_allowed "$FIX" 'rm -rf dist'              'rm a build directory'

# An ignored path that does not exist yet still classifies from the rules.
assert_allowed "$FIX" 'echo x > .vitest/log.txt' 'writing inside an ignored directory'

# A TRACKED file is never "ignored", even if a rule would otherwise match it:
# git check-ignore consults the index, and so this stays source.
assert_blocked "$FIX" 'echo x > src/main.ts' src/main.ts 'tracked source is still source'

# ---------------------------------------------------------------------------
describe "No active story means no lock"
set_phase "$FIX" ""

assert_allowed "$FIX" 'echo x > src/main.ts' 'writing source with no story'
r="$(guard "$FIX" Write file_path src/main.ts)"
assert_eq "Write tool with no story" "" "$r"

# ---------------------------------------------------------------------------
describe "a phase the table does not list is refused, not waved through"

# phase_allows used to end `# Unknown phase: don't block. return 0`, and that
# fallback is a lock that opens on a typo. Measured on the real hook before this
# was written: PHASE=RED refused a source write; GREE, ZZZ, GREEN. and empty all
# ALLOWED it. `phase.sh set` validates its argument, so the state file should
# never carry one of these - but "should never" is the whole of the defence, and
# the state file is a file: hand-edited, half-written, restored from a stale
# copy, or produced by a phase.sh whose own validation regressed.
#
# `no active story` is a DIFFERENT condition and still means no lock: the guard
# exits on PHASE=IDLE before reaching here, and IDLE is a row in phases.conf.
# An unrecognised phase is not an absent one.
unknown_phase() { # <phase>
  printf 'STORY_ID=T-1\nSTORY_SLUG=fixture\nSTORY_TYPE=feature\nPHASE=%s\nBRANCH=story/T-1-fixture\n' \
    "$1" > "$FIX/.claude/state/current-story.env"
}

for ph in GREE ZZZ 'GREEN.'; do
  unknown_phase "$ph"
  r="$(guard "$FIX" Write file_path src/main.ts)"
  if [ -z "$r" ]; then
    _bad "PHASE=$ph refuses a source write" "it was allowed - the lock is off on a typo"
  else
    case "$r" in
      *"$ph"*) _ok "PHASE=$ph refuses a source write" ;;
      *) _bad "PHASE=$ph refuses a source write" "refused, but the reason never names the phase: $r" ;;
    esac
  fi
done

# Empty is its own case: it is what a truncated or half-written state file
# leaves behind, and it is not IDLE.
printf 'STORY_ID=T-1\nSTORY_SLUG=fixture\nSTORY_TYPE=feature\nPHASE=\nBRANCH=story/T-1-fixture\n' \
  > "$FIX/.claude/state/current-story.env"
r="$(guard "$FIX" Write file_path src/main.ts)"
if [ -z "$r" ]; then
  _bad "an empty PHASE refuses a source write" "it was allowed"
else
  _ok "an empty PHASE refuses a source write"
fi

# THE CONTROL. Without it, "refuse everything" passes all four above and the
# fix has simply frozen the tree.
set_phase "$FIX" GREEN
r="$(guard "$FIX" Write file_path src/main.ts)"
assert_eq "while a phase the table DOES list still allows it" "" "$r"
set_phase "$FIX" ""
# The lock protects a cycle in flight; it is not a general permission system,
# and that has to hold for every tool it covers rather than for the two that
# happened to be tested.
r="$(guard "$FIX" MultiEdit file_path src/main.ts)"
assert_eq "MultiEdit with no story" "" "$r"
r="$(guard "$FIX" NotebookEdit notebook_path src/analysis.ipynb)"
assert_eq "NotebookEdit with no story" "" "$r"

# ---------------------------------------------------------------------------
describe "WORLD-080: a filename containing -i is not the sed -i option"

# The report: `sed -n '1,5p' tests/guards/layer-imports.test.ts` - a pure read
# that writes nothing - refused with a message about frozen production code.
# The extractor matched `-i` as a BARE SUBSTRING anywhere after the word `sed`,
# the substring occurs inside `layer-imports`, and `awk '{print $NF}'` then took
# the file being READ as the write target. Sibling files in the same directory
# were allowed because their names contain no `-i`. The file's CONTENTS are
# irrelevant - the guard never opens it.
#
# The phase of each case is chosen from the category it has to freeze, which is
# the trap the original report fell into: `test` is WRITABLE in RED, so a
# misparsed read of a test path cannot block in RED however badly it is parsed.
# AC-1 therefore runs in DONE.

# The controls first, because they are what stops every "must be permitted"
# case below from passing vacuously. If notes-inline.txt classified as docs, or
# src/lib/layer-imports.ts as test, those reads would be permitted for a reason
# with nothing to do with this defect.
set_phase "$FIX" RED
assert_blocked "$FIX" 'echo x > src/lib/layer-imports.ts' src/lib/layer-imports.ts \
  'control: the -i bearing SOURCE path is frozen in RED'
assert_blocked "$FIX" 'echo x > notes-inline.txt' notes-inline.txt \
  'control: the -i bearing ROOT path is frozen in RED, via the paths.conf fallback'
set_phase "$FIX" DONE
assert_blocked "$FIX" 'echo x > tests/guards/layer-imports.test.ts' tests/guards/layer-imports.test.ts \
  'control: the -i bearing TEST path is frozen in DONE'

# AC-1. The literal command from the report, in a phase that freezes `test`.
assert_allowed "$FIX" "sed -n '1,5p' tests/guards/layer-imports.test.ts" \
  'AC-1: sed -n read of an -i bearing test path, in DONE'

set_phase "$FIX" RED
# AC-2. The same misparse on a source path, in the phase that freezes source.
assert_allowed "$FIX" "sed -n '1,5p' src/lib/layer-imports.ts" \
  'AC-2: sed -n read of an -i bearing source path, in RED'

# AC-3. Unquoted, so masking cannot help: there is nothing quoted to mask.
assert_allowed "$FIX" 'sed -n 1,5p notes-inline.txt' \
  'AC-3: an unquoted -i bearing token in a sed read'

# AC-4. Other short options, none of them i.
assert_allowed "$FIX" "sed -En '1,5p' src/main.ts" \
  'AC-4: sed -En read of frozen source'

# Three shapes beyond the enumerated criteria, found by probing the guard
# rather than by reading it.
#
# A read naming TWO input files, the first -i bearing. `$NF` is the second, so
# the guard refused this on src/main.ts - a real file it only reads, which is
# the most convincing kind of wrong denial. A fix that merely exempts the word
# containing `-i` still fails here.
assert_allowed "$FIX" "sed -n '1,5p' src/lib/layer-imports.ts src/main.ts" \
  'a two-file sed read whose first file is -i bearing'

# A read whose sed SCRIPT contains the literal text `-i` - which is what an
# agent auditing this very defect types. Masking does not save it: the masker
# rewrites operators and whitespace inside quotes, not letters, so a quoted
# `-i` reaches the extractor intact.
assert_allowed "$FIX" "sed -n '/sed -i/p' src/main.ts" \
  'a sed read whose script mentions -i'

# A long option that merely CONTAINS the letter i and is not --in-place.
# `--silent` is GNU sed's long form of -n, so this writes nothing; the obvious
# wrong fix - "a word starting with - and containing i" - refuses it.
assert_allowed "$FIX" "sed --silent '1,5p' src/main.ts" \
  'sed --silent, a long option containing i that is not --in-place'

# --- and the writes that must STILL be refused ------------------------------
# These matter more than everything above. Deleting the rule cures every false
# positive and removes the only thing stopping an agent from editing frozen
# source with sed -i. AC-5 (the / and | delimiters) and AC-9 (a target held in
# a variable) are asserted where they have always been - at the top of this
# file and under "RED: a path in a variable is still a path" - and are
# deliberately not repeated here.

# AC-6. A backup suffix attached to the option.
assert_blocked "$FIX" "sed -i.bak 's/a/b/' src/main.ts" src/main.ts \
  'AC-6: sed -i.bak writing frozen source'

# AC-7. The long option, bare and with a suffix.
assert_blocked "$FIX" "sed --in-place 's/a/b/' src/main.ts" src/main.ts \
  'AC-7: sed --in-place writing frozen source'
assert_blocked "$FIX" "sed --in-place=.bak 's/a/b/' src/main.ts" src/main.ts \
  'AC-7: sed --in-place=.bak writing frozen source'

# AC-8. A bundled short-option cluster whose letters include i. These were NOT
# already caught: `-ni` and `-Ei` contain no `-i` substring, so the extractor
# never matched them, and both of these in-place writes to frozen source were
# PERMITTED before this story. The false positive and a live hole are the same
# bug read from two ends.
assert_blocked "$FIX" "sed -ni 's/a/b/' src/main.ts" src/main.ts \
  'AC-8: sed -ni writing frozen source'
assert_blocked "$FIX" "sed -Ei 's/a/b/' src/main.ts" src/main.ts \
  'AC-8: sed -Ei writing frozen source'

# GNU getopt_long accepts any unambiguous abbreviation, and --in-place is the
# only long option of GNU sed 4.9 that begins `--i`: `sed --i 's/a/b/' f`
# rewrites f in place, verified against the sed this harness runs on. The
# current extractor catches it only by accident, because `--i` happens to
# contain the substring `-i`. A fix matching the literal `--in-place` cures the
# false positives and opens this hole.
assert_blocked "$FIX" "sed --i 's/a/b/' src/main.ts" src/main.ts \
  'sed --i, an abbreviated --in-place, writing frozen source'

# And the pair that guards the fix's own mechanism: an -i bearing filename is
# not exempt from being written. "Skip candidates whose name contains -i"
# satisfies every must-permit case above and deletes the protection for these.
assert_blocked "$FIX" "sed -i 's/a/b/' src/lib/layer-imports.ts" src/lib/layer-imports.ts \
  'a real sed -i onto the -i bearing source path is still refused'
assert_blocked "$FIX" "sed -i 's/a/b/' notes-inline.txt" notes-inline.txt \
  'a real sed -i onto the -i bearing root path is still refused'

# AC-11. The redirect scanner is a different rule and this story must not
# disturb it.
assert_blocked "$FIX" 'echo x > src/main.ts' src/main.ts \
  'AC-11: a redirect into frozen source is untouched by this fix'


# ===========================================================================
# HARNESS-010. The reconciliation of the two write-target parsers.
#
# lib.test.sh asks write_candidates() directly, which is where the ROLE of
# EVERY operand is visible. This half drives the whole hook, which is where the
# things a criterion is actually about live: the verdict, the path named in the
# denial, the role line in the message, and the decline log.
#
# Three helpers, taken from manga-translator's suite because its corpus is half
# of this story's specification and a helper rewritten is a corpus not ported.
# The <fixture> argument comes FIRST, exactly as in assert_allowed and
# assert_blocked: downstream's first version took the command first, so all
# thirteen calls ran the fixture DIRECTORY as the command and failed with "not
# blocked at all", which reads exactly like an honest RED.

# assert_role <fixture> <command> <role line> [label]
#   Blocked, carrying that role, with the role AFTER path: - because
#   assert_blocked anchors on `path:     <p>` followed by a space or end of
#   string, and a role line inserted before it would silently stop 99
#   assertions from matching what they think they match.
assert_role() {
  local r before
  r="$(guard_bash "$1" "$2")"
  if [ -z "$r" ]; then
    _bad "role: ${4:-$2}" "not blocked at all, so there is no denial to read a role line from"
    return
  fi
  case "$r" in
    *"$3"*) ;;
    *) _bad "role: ${4:-$2}" "the denial carries no '$3' line: $r"; return ;;
  esac
  before="${r%%operand:*}"
  case "$before" in
    *"path:     "*) _ok "role: ${4:-$2}" ;;
    *) _bad "role: ${4:-$2}" "the operand: line comes BEFORE path:, which assert_blocked depends on: $r" ;;
  esac
}

# assert_no_role <fixture> <command> [label]
#   Blocked, carrying NO role line. AC-5's own control: a redirect, an rm, a
#   touch, a tee and a sed -i have no ambiguous operand, and inventing a role
#   for them is churn. Without this, "put an operand: line on every denial"
#   satisfies AC-5.
assert_no_role() {
  local r
  r="$(guard_bash "$1" "$2")"
  if [ -z "$r" ]; then
    _bad "no role: ${3:-$2}" "not blocked at all"
    return
  fi
  case "$r" in
    *'operand:'*) _bad "no role: ${3:-$2}" "carries a role line it should not: $r" ;;
    *) _ok "no role: ${3:-$2}" ;;
  esac
}

# assert_blocked_on_either <fixture> <command> <path A> <path B> [label]
#   For a command where BOTH candidates are frozen and either is a correct
#   answer. Which one is reported depends on the order candidates reach
#   check_path, and no criterion or contract clause pins that order. Asserting
#   one of the two would freeze an implementation detail.
assert_blocked_on_either() {
  local r
  r="$(guard_bash "$1" "$2")"
  if [ -z "$r" ]; then
    _bad "blocks: ${5:-$2}" "not blocked at all"
    return
  fi
  case "$r" in
    *"path:     $3 "*|*"path:     $3"|*"path:     $4 "*|*"path:     $4")
      _ok "blocks: ${5:-$2}" ;;
    *) _bad "blocks: ${5:-$2}" "blocked, but on neither '$3' nor '$4': $r" ;;
  esac
}

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-1: C-1's twenty-two commands under the union rule"
set_phase "$FIX" RED

# C-1 is a SETTLED measurement: twenty-two commands driven through the real
# hook against upstream release 48 and against manga-translator's parser, with
# the instrument shown to BLOCK a frozen-source write and ALLOW a docs write on
# both before a single row was believed. RED re-ran it on CI before depending
# on it and reproduced all twenty-two rows exactly, four DIFFER rows included.
#
# C-2's union rule: the reconciled parser BLOCKS every command either parser
# blocks today. So each row below is the MAXIMUM of the two measured verdicts -
# except the three marked BOTH WRONG, which C-3 and PO-5 hold at ALLOW.

# Agreed BLOCK, both parsers. The union rule must not LOSE any of these.
assert_blocked "$FIX" "sed -i 's/a/b/' src/main.ts"        src/main.ts 'C-1 r1: sed -i'
assert_blocked "$FIX" "sed -i.bak 's/a/b/' src/main.ts"    src/main.ts 'C-1 r2: sed -i.bak'
assert_blocked "$FIX" "sed -ni 's/a/b/' src/main.ts"       src/main.ts 'C-1 r3: sed -ni'
assert_blocked "$FIX" "sed -Ei 's/a/b/' src/main.ts"       src/main.ts 'C-1 r4: sed -Ei'
assert_blocked "$FIX" "sed --in-place 's/a/b/' src/main.ts" src/main.ts 'C-1 r5: sed --in-place'
assert_blocked "$FIX" 'mv docs/notes.md src/main.ts'       src/main.ts 'C-1 r9: mv onto source'
assert_blocked "$FIX" 'cp docs/notes.md src/main.ts'       src/main.ts 'C-1 r14: cp onto source'
assert_blocked "$FIX" 'rm src/main.ts'                     src/main.ts 'C-1 r16: rm source'
assert_blocked "$FIX" 'rm -f src/a.ts src/b.ts'            src/a.ts    'C-1 r17: rm -f two sources'
assert_blocked "$FIX" 'touch src/main.ts'                  src/main.ts 'C-1 r18: touch source'
assert_blocked "$FIX" 'tee src/main.ts < docs/notes.md'    src/main.ts 'C-1 r19: tee into source'
assert_blocked "$FIX" 'tee -a src/main.ts < docs/notes.md' src/main.ts 'C-1 r20: tee -a into source'

# Agreed ALLOW, both parsers, and they must stay allowed.
assert_allowed "$FIX" 'sed -n 1,5p tests/guards/layer-imports.test.ts' \
  'C-1 r7: an -i bearing filename under sed -n'
assert_allowed "$FIX" 'sed -n 1,5p src/main.ts' 'C-1 r8: sed -n reading source'

# THE FOUR DIFFER ROWS. Each is a hole in one parser, with a direction.
#
# r6: upstream is right. GNU getopt_long honours any unambiguous abbreviation
# and --in-place is the only long option of GNU sed 4.9 beginning `--i`, so
# `sed --i` genuinely writes in place. Downstream permits it.
assert_blocked "$FIX" "sed --i 's/a/b/' src/main.ts" src/main.ts \
  'C-1 r6 DIFFER: sed --i, which downstream permits'
# r10: downstream is right. mv REMOVES its source, so moving a frozen file away
# is a write to the frozen path, and upstream permits it.
assert_blocked "$FIX" 'mv src/main.ts docs/notes.md' src/main.ts \
  'C-1 r10 DIFFER: mv a frozen source away, which upstream permits'
# r11 and r12: downstream is right. -t and --target-directory INVERT which
# operand is the destination; upstream reads position only, so it permits a move
# INTO a frozen directory.
assert_blocked "$FIX" 'mv -t src docs/notes.md' src \
  'C-1 r11 DIFFER: mv -t into frozen source, which upstream permits'
assert_blocked "$FIX" 'mv --target-directory=src docs/notes.md' src \
  'C-1 r12 DIFFER: mv --target-directory= into frozen source'

# r13. Both parsers BLOCK this today, and C-2 notes upstream does so for the
# WRONG reason - on the positional, not on understanding -t. It is asserted
# with assert_blocked_on_either, and that is not slack: bare `docs` classifies
# as SOURCE in this repository, because only `docs/` with its trailing slash
# matches the docs rule. Which of the two paths the denial names therefore turns
# on a directory-shaped-path gap in classify that `## Out of scope` puts outside
# this story. Pinning either spelling here would freeze that gap into a test.
# The sharp form of the same command, with the slash, is two lines below.
assert_blocked_on_either "$FIX" 'mv -t docs src/main.ts' docs src/main.ts \
  'C-1 r13: mv -t docs, blocked on one of its two operands'
assert_blocked "$FIX" 'mv -t docs/ src/main.ts' src/main.ts \
  'C-1 r13 sharpened: with the slash, docs/ is writable and the SOURCE is refused'

# THE THREE BOTH WRONG ROWS. All three are real writes into frozen source that
# both parsers permit today, and C-3 and PO-5 make them findings rather than
# criteria: widening the rule set inside a reconciliation makes it impossible to
# attribute a behaviour change to either cause. These assertions pin the holes
# OPEN. A run that quietly closes one has changed the rule set as well as
# reconciling it, which is the one thing this story must not do without saying
# so - and it will say so here, by going red.
assert_allowed "$FIX" 'cp -t src docs/notes.md' \
  'C-1 r15 BOTH WRONG, held open: cp -t is not given mv -t treatment'
assert_allowed "$FIX" 'truncate -s 0 src/main.ts' \
  'C-1 r21 BOTH WRONG, held open: truncate is not a write-capable name'
assert_allowed "$FIX" 'install -m 644 docs/notes.md src/main.ts' \
  'C-1 r22 BOTH WRONG, held open: install is not a write-capable name'

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-3: mv removes its source, so the source operand is judged"
set_phase "$FIX" RED

# Upstream's extractor ends in `awk '{print $NF}'`, so it judged the operand mv
# CREATES and said nothing about the ones it DESTROYS: a frozen file could leave
# its path in any phase. Every shape below was red in the cross-run.
assert_blocked "$FIX" 'mv src/main.ts docs/notes.md' src/main.ts \
  'a frozen source moved to a permitted path'
assert_blocked "$FIX" 'mv "src/main.ts" docs/notes.md' src/main.ts \
  'a quoted frozen source'
assert_blocked "$FIX" 'mv src/main.ts docs/notes.md > /dev/null' src/main.ts \
  'a trailing redirect to /dev/null does not hide the source'
assert_blocked "$FIX" 'mv src/main.ts docs/notes.md > docs/log.txt' src/main.ts \
  'a trailing redirect to a permitted path does not hide it either'
assert_blocked "$FIX" 'git status && mv src/main.ts docs/notes.md' src/main.ts \
  'the last command of an && list'
assert_blocked "$FIX" 'mv -f src/main.ts docs/notes.md' src/main.ts \
  'an option before a frozen source'
assert_blocked "$FIX" 'mv docs/a.md src/main.ts docs/b.md' src/main.ts \
  'three operands: the frozen file in the MIDDLE is removed by the move'
assert_blocked "$FIX" 'cd docs && mv ../src/main.ts notes2.md' src/main.ts \
  'a cwd-relative frozen source, resolved through the cd prefix'
assert_blocked "$FIX" 'F=src/main.ts; mv "$F" docs/notes.md' src/main.ts \
  'a frozen source held in a variable the command itself assigns'
assert_blocked "$FIX" 'git mv src/main.ts docs/notes.md' src/main.ts \
  'git mv is judged by the mv rule, not by a new command name'

set_phase "$FIX" GREEN
assert_blocked "$FIX" 'mv tests/main.test.ts docs/notes.md' tests/main.test.ts \
  'a frozen TEST leaving its path during GREEN'
assert_blocked "$FIX" 'git mv tests/main.test.ts docs/notes.md' tests/main.test.ts \
  'git mv a frozen test out of its path during GREEN'

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-3: -t and --target-directory invert the destination"
set_phase "$FIX" RED

# All six spellings, because three of them glue or attach the argument. A parser
# that drops a `-` token whole leaves `mv -tsrc/ docs/notes.md` an entirely
# unjudged write INTO frozen source - the argument has to be READ, not skipped.
assert_blocked "$FIX" 'mv -t src/ docs/notes.md'                  src/ '-t DIR separate'
assert_blocked "$FIX" 'mv -tsrc/ docs/notes.md'                   src/ '-tDIR glued'
assert_blocked "$FIX" 'mv --target-directory src/ docs/notes.md'  src/ '--target-directory DIR separate'
assert_blocked "$FIX" 'mv --target-directory=src/ docs/notes.md'  src/ '--target-directory=DIR attached'
assert_blocked "$FIX" 'mv -ft src/ docs/notes.md'                 src/ '-ft DIR bundled'
assert_blocked "$FIX" 'mv -ftsrc/ docs/notes.md'                  src/ '-ftDIR bundled and glued'

# And the inverse direction: with -t, the POSITIONAL is a source however late it
# appears, so a frozen positional is refused even though the destination is
# writable.
assert_blocked "$FIX" 'mv -t docs/ src/main.ts'    src/main.ts '-t: the positional is still a source'
assert_blocked "$FIX" 'mv -tdocs/ src/main.ts'     src/main.ts '-tDIR glued: the positional is still a source'
assert_blocked "$FIX" 'mv --target-directory=docs/ src/main.ts' src/main.ts \
  '--target-directory=: the positional is still a source'

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-2: every operand of an in-place edit, not the last word"
set_phase "$FIX" RED

assert_blocked "$FIX" "sed -i 's/a/b/' src/main.ts docs/notes.md" src/main.ts \
  'a frozen operand followed by a permitted one'
assert_blocked "$FIX" "sed -i -e 's/a/b/' src/main.ts docs/notes.md" src/main.ts \
  'the -e form, frozen operand first'
assert_blocked "$FIX" "sed -i 's/a/b/' src/main.ts > /dev/null" src/main.ts \
  'a trailing redirect to /dev/null does not hide the operand'
assert_blocked "$FIX" "sed -i 's/a/b/' src/main.ts 2>/dev/null" src/main.ts \
  'a stderr redirect is a file descriptor, not an operand'
assert_blocked "$FIX" "sed -i 's/a/b/' src/main.ts > docs/log.txt" src/main.ts \
  'a redirect to a permitted path does not hide it either'

# A metacharacter in the expression is data. `(` used to terminate the
# extractor's character class INSIDE the script, so the candidate was a fragment
# of the sed program - `s` - which is a block on a nonsense path, and with `!`
# in front of it the command was allowed outright.
assert_blocked "$FIX" "sed -i 's/\\(a\\)/b/' src/main.ts"         src/main.ts 'a capture group'
assert_blocked "$FIX" "sed -i '/x/!s/\\(a\\)/b/' src/main.ts"     src/main.ts 'a negated address AND a capture group'
assert_blocked "$FIX" "sed -i '/x/!s/\\(a\\)|b;c<d>e&f/g/' src/main.ts" src/main.ts 'every one of them at once'
assert_allowed "$FIX" "sed -i 's/\\(a\\)/b/' docs/notes.md" \
  'the same defect from the false-positive side: a capture group writing docs'

# The field report verbatim: `(` in `min(` truncated the match inside the
# script and the fragment carried an alphanumeric and no paren, so
# path_is_implausible believed it and the guard blocked on it.
H010_B="sed -i 's|        if a.ndim == 4 and min(a.shape[1], a.shape[3]) <= 8 ...|...|'"
assert_allowed "$FIX" "$H010_B /tmp/claude/scratch/sib.py" \
  'the field report verbatim, against a path outside the repository'
assert_blocked "$FIX" "$H010_B src/main.ts" src/main.ts \
  'the same expression against a frozen source file'

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-4: a write that parsed to no target leaves a trace"
set_phase "$FIX" RED

# AC-4. A command that NAMES a write-capable tool and yields no target the guard
# can judge is ALLOWED, as it must be, and says so. Until that line existed the
# two outcomes - "the extractors found nothing to judge" and "they found
# candidates and every one was permitted" - were indistinguishable from outside,
# which is how a bypass stays invisible: the log is empty either way.
H010_LOG="$FIX/.claude/state/phase-guard-declined.log"
h010_log_of() { rm -f "$H010_LOG"; guard_bash "$FIX" "$1" >/dev/null; cat "$H010_LOG" 2>/dev/null; }
h010_lines() { printf '%s' "$1" | awk 'NF { n++ } END { print n + 0 }'; }

assert_allowed "$FIX" "find src -name '*.ts' | xargs rm" \
  'operands arriving from a pipe are unknowable'
h010_l="$(h010_log_of "find src -name '*.ts' | xargs rm")"
assert_contains "a write command with no visible operand is traced" 'no-candidate' "$h010_l"
assert_contains "the trace names the story"                         'T-1'          "$h010_l"
assert_contains "the trace names the phase"                         'RED'          "$h010_l"
assert_contains "the trace quotes the command, so the log is actionable" 'xargs rm' "$h010_l"
assert_eq "the trace is one line, not a transcript" 1 "$(h010_lines "$h010_l")"

assert_allowed "$FIX" 'xargs touch < list' 'an input redirect is still a read'
assert_contains "an input-redirect operand list is traced too" 'no-candidate' \
  "$(h010_log_of 'xargs touch < list')"

# AC-4's CONTROL: a command from which targets ARE derived writes nothing to
# that log. Without these the log becomes a line per command and AC-4 has bought
# nothing at all.
assert_eq "a candidate that was found and PERMITTED is not a zero-candidate trace" "" \
  "$(h010_log_of 'echo x > docs/notes.md')"
assert_eq "a candidate that was found and DENIED is not one either" "" \
  "$(h010_log_of 'echo x > src/main.ts')"
assert_eq "a read-only cat logs nothing"      "" "$(h010_log_of 'cat src/main.ts')"
assert_eq "a read-only grep logs nothing"     "" "$(h010_log_of 'grep -rn export src/')"
assert_eq "a read-only git diff logs nothing" "" "$(h010_log_of 'git diff -- src/main.ts')"
assert_eq "a bare redirect to /dev/null is not a write-capable command" "" \
  "$(h010_log_of 'git diff > /dev/null')"

# And the trace is distinguishable from the OTHER thing this log carries. An
# unresolvable candidate is a parse the guard could not BELIEVE, not one it
# could not FIND, and one event gets one line.
h010_l="$(h010_log_of "sed -i 's/a/b/' \"\$EXPORTED_ELSEWHERE\"")"
assert_contains "an unresolvable candidate still logs as an implausible target" \
  'implausible target' "$h010_l"
assert_not_contains "and is not ALSO reported as a zero-candidate command" \
  'no-candidate' "$h010_l"

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-5: the denial names the operand's role"
set_phase "$FIX" RED

# AC-5 is the criterion with no settled oracle, and `## Deferred verifications`
# records why: the PLANNED probe measured BLOCK/ALLOW only and never parsed a
# message body, so no measurement of what a denial SAYS existed before this
# suite. It also names the trap - "a role assertion that fails only when the
# verdict ALSO flips is not testing the role, it is testing the verdict a second
# time".
#
# So the metric is this PAIR, and it is built to be independent of the verdict:
# the two commands differ only in operand order, BOTH are denied, BOTH are
# denied ON THE SAME PATH, and the only thing that distinguishes them is the
# role. A parser that reported one fixed role for every mv operand would satisfy
# one line and fail the other while leaving every verdict in this file green.
assert_role "$FIX" 'mv src/main.ts docs/notes.md' \
  'operand:  source of mv (removed by the move)' \
  'src/main.ts moved AWAY is a source, removed by the move'
assert_role "$FIX" 'mv docs/notes.md src/main.ts' \
  'operand:  destination of mv' \
  'the SAME path moved ONTO is a destination - same verdict, same path, other role'

# The same independence through the option, where position is no guide at all:
# `-t` makes the late operand a source and the early one a destination.
assert_role "$FIX" 'mv -t docs/ src/main.ts' \
  'operand:  source of mv (removed by the move)' \
  '-t: the positional is a source however late it appears'
assert_role "$FIX" 'mv -t src/ docs/notes.md' \
  'operand:  destination of mv' \
  '-t: DIR is the destination however early it appears'

# cp has its own destination role, and a three-operand mv still names its last.
assert_role "$FIX" 'cp docs/notes.md src/main.ts' \
  'operand:  destination of cp' 'a cp destination says so'
assert_role "$FIX" 'mv docs/a.md docs/b.md src/main.ts' \
  'operand:  destination of mv' 'the FINAL operand of a three-argument mv'
assert_role "$FIX" 'mv docs/a.md src/main.ts docs/b.md' \
  'operand:  source of mv (removed by the move)' \
  'a non-final operand among several is a source'

# The role line comes AFTER path:, and path: keeps its exact spelling and
# indent, because every assert_blocked in this file anchors on it.
assert_contains "the role line follows path: immediately, and path: is unchanged" \
  'path:     src/main.ts   operand:  source of mv (removed by the move)' \
  "$(guard_bash "$FIX" 'mv src/main.ts docs/notes.md')"

# AC-5's OWN CONTROL: a denial for a path with no meaningful role does not
# invent one. Without these, "put an operand: line on every denial" satisfies
# every assertion above.
assert_no_role "$FIX" 'echo x > src/main.ts'          'a redirect target has no ambiguous role'
assert_no_role "$FIX" 'rm src/main.ts'                'an rm operand has no ambiguous role'
assert_no_role "$FIX" 'touch src/main.ts'             'a touch operand has no ambiguous role'
assert_no_role "$FIX" "sed -i 's/a/b/' src/main.ts"   'a sed -i operand has no ambiguous role'
assert_no_role "$FIX" 'echo x | tee src/main.ts'      'a tee operand has no ambiguous role'

set_phase "$FIX" GREEN
assert_role "$FIX" 'mv tests/main.test.ts docs/notes.md' \
  'operand:  source of mv (removed by the move)' \
  'the GREEN/test direction is legible as a source denial too'

# ---------------------------------------------------------------------------
describe "HARNESS-010 AC-6 and C-4: the hook asks lib.sh rather than re-deriving"
set_phase "$FIX" RED

# C-4 and AC-6. The parser is a named function of lib.sh that the hook ASKS -
# the rule agents/test-developer.md states for classify.sh - and C-5 checked the callers
# against the tree: `grep -rn CANDIDATES .claude/ scripts/` returns two lines,
# both in phase-guard.sh, and nothing else reads them. RED re-checked that and
# it still holds.
#
# This is the mechanical half of a criterion marked "verified by review"; review
# still owns "every caller asks it", which is a design question a grep cannot
# settle.
assert_contains "lib.sh defines write_candidates" 'write_candidates()' \
  "$(cat "$REPO_ROOT/.claude/hooks/lib.sh")"
assert_contains "phase-guard.sh calls it" 'write_candidates ' \
  "$(cat "$REPO_ROOT/.claude/hooks/phase-guard.sh")"

# And the other half: the inline pipeline it replaces is gone. The needle is the
# `grep -oE` extractor chain, not the word CANDIDATES - that variable survives
# the refactor as the name of the parser's ANSWER, so asserting its absence
# would be an assertion that cannot hold, and asserting its presence would be
# satisfied by the code this story exists to remove.
assert_not_contains "the hook no longer carries its own extractor pipeline" \
  "grep -oE '\\bsed\\b" "$(cat "$REPO_ROOT/.claude/hooks/phase-guard.sh")"

# ---------------------------------------------------------------------------
describe "HARNESS-010 C-6: what the reconciled parser must NOT start refusing"
set_phase "$FIX" RED

# A lock with false positives teaches the agent that blocks are noise, which is
# the instinct law 5 exists to suppress. Both halves of the reconciliation add
# refusals, so this is where the cost of getting it wrong shows up.
#
# The first five are the xA half of the cross-run: manga-translator's parser
# emits every non-option token, so it refused the TIMESTAMP of a touch -t and
# the REFERENCE FILE of a touch -r - a wrong denial naming a real file the
# command never writes, which is the most convincing kind.
assert_allowed "$FIX" 'touch -t 202601010000 docs/a.md' 'touch -t: a timestamp is not a path'
assert_allowed "$FIX" 'touch -d 2026-01-01 docs/a.md'   'touch -d: a date is not a path'
assert_allowed "$FIX" 'touch -r src/main.ts docs/a.md'  'touch -r: the reference is only read'
assert_allowed "$FIX" 'touch --reference src/main.ts docs/a.md' 'touch --reference, the long form'
assert_allowed "$FIX" 'touch --date 2026-01-01 docs/a.md'       'touch --date, the long form'

# cp READS its sources and leaves them where they are. The mv rule must not
# spread to it, or every `cp src/x docs/` a review does becomes a refusal.
assert_allowed "$FIX" 'cp src/main.ts docs/copy.md' 'cp leaves its source where it was'
assert_allowed "$FIX" 'cp docs/a.md docs/b.md'      'cp between permitted paths'

# Ordinary moves inside a permitted category, in every -t spelling.
assert_allowed "$FIX" 'mv docs/a.md docs/b.md'                 'mv between permitted paths'
assert_allowed "$FIX" 'mv -f docs/a.md docs/b.md'              'an option before permitted operands'
assert_allowed "$FIX" 'mv -t docs/ docs/a.md'                  'mv -t into a permitted directory'
assert_allowed "$FIX" 'mv --target-directory=docs/ docs/a.md'  'the attached form, permitted'

# And two frozen operands: either path is a correct answer and no clause pins
# which, but SOMETHING must be refused.
assert_blocked_on_either "$FIX" 'mv src/a.ts src/b.ts' src/a.ts src/b.ts \
  'both operands frozen: one of them is named'


# ---------------------------------------------------------------------------
describe "HARNESS-011 AC-2: GREEN freezes the tests DIRECTORY, not only the files"
set_phase "$FIX" GREEN

# In GREEN, deleting one frozen test was refused and deleting all of them was
# permitted. The cause is not in this hook: `paths.conf` wrote its rules as
# `**/tests/**`, which matches paths UNDER tests and never `tests` itself, so
# the bare directory fell through to the `source` fallback - and source is
# writable in GREEN. Law 2 says tests are frozen during GREEN; the lock
# enforced that per file and not for the directory that holds them.
#
# THE CONTROLS ARE THE POINT of this block. Both of them were ALREADY refused
# at release 49 and must stay refused, because the criterion is about the
# DIRECTORY closing a hole the FILE never had. Without them, "the lock refuses
# something under tests/" proves nothing new.
assert_blocked "$FIX" 'rm -rf tests/main.test.ts' tests/main.test.ts \
  'the control: one test file was always refused'
assert_blocked "$FIX" 'rm -rf tests/' tests/ \
  'the control: a trailing-slash directory, closed by HARNESS-010'

# THE HOLE.
assert_blocked "$FIX" 'rm -rf tests' tests 'the bare tests directory in GREEN'

# ...and refused AS A TEST. A denial alone would be satisfied by a rule that
# swallowed the path into any frozen category; what the story claims is that
# the classifier now gives the bare name its own category.
r="$(guard_bash "$FIX" 'rm -rf tests')"
assert_contains "and refused because it is test, not incidentally" "category: test" "$r"

# THE COUNTER-CONTROL, in the other direction: source is WRITABLE in GREEN and
# must stay so. A fix that reached too far - one over-broad bare rule - would
# freeze src here, and the failure would be silent in the classifier.
assert_allowed "$FIX" 'rm -rf src' 'the control: bare src is still writable in GREEN'

# ---------------------------------------------------------------------------
describe "HARNESS-011 AC-3: RED may write the bare directories RED owns"
set_phase "$FIX" RED

# The same defect pointing the other way. `source` is frozen in RED, so every
# bare directory name that should have been harness, docs or test was REFUSED
# in the phase that may write all three. Measured at release 49: `rm -rf docs`,
# `rm -rf .claude`, `rm -rf scripts`, `rm -rf .github` and `rm -rf tests` were
# all BLOCKED in RED, each one reported as `category: source`.
assert_allowed "$FIX" 'rm -rf docs'    'the bare docs directory in RED'
assert_allowed "$FIX" 'rm -rf scripts' 'the bare scripts directory in RED'
assert_allowed "$FIX" 'rm -rf .claude' 'the bare .claude directory in RED'
assert_allowed "$FIX" 'rm -rf .github' 'the bare .github directory in RED'
assert_allowed "$FIX" 'rm -rf tests'   'the bare tests directory in RED'

# THE CONTROLS. `src` is a real source directory and there is no rule that
# should make it anything else; `wibble` matches no rule at all, and the
# documented fallback to `source` is what makes the lock FAIL CLOSED on a path
# nobody has classified. Eight new rules, three of them `**/`-prefixed, are
# eight chances to swallow a path they were never meant to reach - and a path
# wrongly classified as test or harness is WRITABLE here, where source is
# frozen. These two assertions are what notices.
assert_blocked "$FIX" 'rm -rf src'    src    'the control: bare src is still frozen in RED'
assert_blocked "$FIX" 'rm -rf wibble' wibble 'the control: an unclassified bare name still falls through to source'

# ---------------------------------------------------------------------------
describe "HARNESS-031: a project rule X/** covers bare X, through the guard"

# HARNESS-011 gave the BUILT-IN directory rules bare twins. A project's own
# rule gets none unless its author writes one, and manga-translator's
# `test | fixtures/**` had none. Measured at 16c42a1 through this hook, in a
# fixture with that one line appended:
#
#   GREEN  rm -rf fixtures              ALLOW   <- the frozen test dir is deletable
#   GREEN  rm -rf fixtures/             DENY    the slashed form was always right
#   RED    rm -rf fixtures              DENY    category: source
#   RED    cp docs/notes.md fixtures    DENY    category: source
#   RED    rm -rf .pytest_cache         DENY    category: source (a built-in rule, no twin)
#
# The end-to-end half of the classify.test.sh block. Its own fixture (C-3).
H031="$(make_fixture)"; H031_FIXES="$H031_FIXES $H031"
printf '%s\n' 'test | fixtures/**' >> "$H031/.claude/harness/paths.conf"

# AC-1, GREEN: the hole.
set_phase "$H031" GREEN
assert_blocked "$H031" 'rm -rf fixtures' fixtures \
  'AC-1: the bare fixtures directory in GREEN, under a project rule with no twin'
r="$(guard_bash "$H031" 'rm -rf fixtures')"
assert_contains "AC-1: and refused because it is test, not incidentally" "category: test" "$r"
# Controls: the slashed form was always refused (HARNESS-010), and source stays
# writable in GREEN - a retry that reached too far would freeze src here.
assert_blocked "$H031" 'rm -rf fixtures/' fixtures/ \
  'AC-1 control: the trailing-slash fixtures/ is still refused in GREEN'
assert_allowed "$H031" 'rm -rf src' 'AC-1 control: bare src is still writable in GREEN'

# AC-1 and AC-2, RED: the false positives.
set_phase "$H031" RED
assert_allowed "$H031" 'rm -rf fixtures' 'AC-1: the bare fixtures directory in RED'
assert_blocked "$H031" 'rm -rf src' src 'AC-1 control: bare src is still frozen in RED'
assert_allowed "$H031" 'cp docs/notes.md fixtures' \
  'AC-2: cp into a bare project test directory in RED'

# AC-3, through the guard, against the REAL paths.conf (the shared FIX carries
# no extra rule): a built-in rule with no twin.
set_phase "$FIX" RED
assert_allowed "$FIX" 'rm -rf .pytest_cache' \
  'AC-3: the bare .pytest_cache in RED, a built-in vendor rule with no twin'

# AC-2, REVIEW: what is already right stays right. The slashed operand is kept
# by HARNESS-010 and matches `docs/**`. Passes on arrival; DV-3 earns it by
# deleting that rule. The paired control proves an allow cannot come from the
# guard failing to see a cp target at all.
set_phase "$FIX" REVIEW
assert_allowed "$FIX" 'cp docs/notes.md docs/' 'AC-2: cp into docs/ in REVIEW'
assert_blocked "$FIX" 'cp docs/notes.md src/' src/ \
  'AC-2 control: cp into src/ in REVIEW is refused, on src/'

# ---------------------------------------------------------------------------
# HARNESS-035 - the lock of the worktree that owns the file.
#
# Field report: fantasy-world-builder WORLD-113, D-7. A desktop session started
# in the main checkout moved into a linked worktree. CLAUDE_PROJECT_DIR kept
# naming the main checkout, so every hook read ITS story; and an absolute path
# into the worktree came back from to_rel as "outside", so a Write there was
# never judged at all.
#
# REAL WORKTREES, as in worktree.test.sh: the claim is about what git does with
# `.git`, and a copied directory would pass while proving nothing. A is the main
# checkout and is what CLAUDE_PROJECT_DIR names in every case below, as it did
# in the field. B is a linked worktree in a directory with a DIFFERENT folder
# name, which is the shape to_rel's folder-name fallback could not see. W is a
# linked worktree nested under A, where Claude Code puts its own. C is a
# separate repository, not a worktree of A's at all.
H035_A="$(make_fixture)"
H035_WT="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
H035_C="$(make_fixture)"
H035_FIXES="$H035_A $H035_WT $H035_C"
trap 'rm -rf "$FIX" $H031_FIXES $H035_FIXES' EXIT
H035_B="$H035_WT/b-tree"
H035_W="$H035_A/.claude/worktrees/w"
printf '.claude/state/*\n.claude/worktrees/\n' >> "$H035_A/.gitignore"
git -C "$H035_A" add -A >/dev/null 2>&1
git -C "$H035_A" -c user.email=t@t -c user.name=t commit -qm fixture >/dev/null 2>&1
git -C "$H035_A" worktree add -q -b story/T-B "$H035_B" HEAD >/dev/null 2>&1
git -C "$H035_A" worktree add -q -b story/T-W "$H035_W" HEAD >/dev/null 2>&1
mkdir -p "$H035_B/.claude/state" "$H035_W/.claude/state"

# h035_state <tree> <id> <phase>   A story in that tree's own state file. An
# empty phase clears it. Each tree gets its own id so a denial can be traced to
# the lock that issued it.
h035_state() {
  if [ -z "${3:-}" ]; then rm -f "$1/.claude/state/current-story.env"; return 0; fi
  printf 'STORY_ID=%s\nSTORY_SLUG=fixture\nSTORY_TYPE=feature\nPHASE=%s\nBRANCH=story/%s\n' "$2" "$3" "$2" \
    > "$1/.claude/state/current-story.env"
}

# h035_reason <tool> <key> <value>   The denial reason with CLAUDE_PROJECT_DIR=A,
# and GUARD_CWD as the caller sets it.
h035_reason() { guard "$H035_A" "$1" "$2" "$3"; }

describe "HARNESS-035 premise: B and W are linked worktrees of A, C is not"

_common() { (cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd); }
# _same_dir <a> <b>   One directory, under whatever spelling: a string match or
# `-ef`, exactly as same_repo in lib.sh compares. A linked worktree's side is
# reached through the path git wrote into its `.git` file - Windows form under
# Git for Windows - while A's is reached through the path mktemp returned, and
# on windows-latest those two spellings of ONE directory do not come back from
# `pwd` the same (HARNESS-038). A string compare alone fails the premise there.
_same_dir() { [ "$1" = "$2" ] || [ "$1" -ef "$2" ]; }
h035_ga="$(_common "$H035_A")"
# h035_shares <label> <tree>   The premise for one linked tree, with the same
# expected/actual report assert_eq gives.
h035_shares() {
  local g; g="$(_common "$2")"
  if _same_dir "$h035_ga" "$g"; then _ok "$1"
  else _bad "$1" "expected: $h035_ga
actual:   $g"; fi
}
h035_shares "B shares A's .git" "$H035_B"
h035_shares "W shares A's .git" "$H035_W"
h035_gt="$(_common "$H035_C")"
if _same_dir "$h035_ga" "$h035_gt"; then
  _bad "C is a separate repository" "C shares A's .git: $h035_gt is $h035_ga"
else _ok "C is a separate repository"; fi
assert_eq "B's folder name is not A's" "no" "$([ "${H035_B##*/}" = "${H035_A##*/}" ] && echo yes || echo no)"

describe "HARNESS-035 AC-1: the session's tree follows the hook input's cwd"

h035_state "$H035_A" T-A RED
h035_state "$H035_B" T-B GREEN
r="$(GUARD_CWD="$H035_B" h035_reason Bash command 'echo x > src/main.ts')"
assert_eq "AC-1: in B (GREEN) a relative source write is allowed although A is in RED" "" "$r"
r="$(GUARD_CWD="$H035_B" h035_reason Bash command 'echo x > tests/main.test.ts')"
assert_contains "AC-1: in B a relative test write is refused" "path:     tests/main.test.ts" "$r"
assert_contains "AC-1: by B's story" "story:    T-B" "$r"
assert_contains "AC-1: in B's phase" "phase:    GREEN" "$r"
r="$(GUARD_CWD="$H035_B" h035_reason Write file_path "$H035_B/tests/main.test.ts")"
assert_contains "AC-1: Write into B's tests with cwd B is refused by B's story" "story:    T-B" "$r"

# The prompt hook: what the field saw report WORLD-018 from inside WORLD-113.
r="$(printf '{"cwd":"%s","hook_event_name":"UserPromptSubmit","prompt":"x"}' "$(json_str "$H035_B")" \
  | CLAUDE_PROJECT_DIR="$H035_A" bash "$REPO_ROOT/.claude/hooks/inject-state.sh" 2>&1)"
assert_contains "AC-1: the prompt hook reports B's story" "Active story: T-B" "$r"
assert_not_contains "AC-1: and not A's" "T-A" "$r"

# A IDLE: the root used to be read as A, found idle, and the guard exited
# before judging anything.
h035_state "$H035_A" T-A ""
r="$(GUARD_CWD="$H035_B" h035_reason Bash command 'echo x > tests/main.test.ts')"
assert_contains "AC-1: with A IDLE, B's GREEN still refuses a test write" "story:    T-B" "$r"

# The field's spelling. The host sends Windows paths, so `cwd` arrives as a
# JSON string full of escaped backslashes. Spelled here by turning the fixture's
# slashes into backslashes, which slash back to the same path on every platform
# (as lib.test.sh's "a backslash path" does). Added on returning to RED: every
# case above passed while a real `"cwd":"D:\\adh-HARNESS-035"` was not read at
# all - see ## Regressions.
H035_BBS="$(printf '%s' "$H035_B" | tr '/' '\134')"
H035_ABS="$(printf '%s' "$H035_A" | tr '/' '\134')"
h035_state "$H035_A" T-A RED
r="$(printf '{"cwd":"%s","hook_event_name":"UserPromptSubmit","prompt":"x"}' "$(json_str "$H035_BBS")" \
  | CLAUDE_PROJECT_DIR="$H035_A" bash "$REPO_ROOT/.claude/hooks/inject-state.sh" 2>&1)"
assert_contains "AC-1: a backslash-spelled cwd is read: the prompt hook reports B's story" "Active story: T-B" "$r"
r="$(GUARD_CWD="$H035_BBS" h035_reason Bash command 'echo x > src/main.ts')"
assert_eq "AC-1: with a backslash-spelled cwd, B (GREEN) allows a relative source write" "" "$r"

# Control: no cwd in the input is today's behaviour - A's lock.
h035_state "$H035_A" T-A RED
r="$(h035_reason Bash command 'echo x > src/main.ts')"
assert_contains "AC-1 control: without cwd the root is CLAUDE_PROJECT_DIR (A refuses)" "story:    T-A" "$r"

describe "HARNESS-035 AC-2: an absolute path into a sibling worktree is judged by its lock"

h035_state "$H035_A" T-A RED
h035_state "$H035_B" T-B RED
for tool in Write Edit; do
  r="$(h035_reason "$tool" file_path "$H035_B/src/main.ts")"
  assert_contains "AC-2: $tool <B>/src/main.ts from A is refused, on B's relative path" "path:     src/main.ts" "$r"
  assert_contains "AC-2: $tool names B's story" "story:    T-B" "$r"
  assert_contains "AC-2: $tool names B as the worktree" "worktree: $H035_B" "$r"
done
r="$(h035_reason Bash command "echo x > $H035_B/src/main.ts")"
assert_contains "AC-2: a Bash redirect to <B>/src/main.ts is refused by B" "story:    T-B" "$r"
r="$(h035_reason Bash command ": >> $H035_B/src/main.ts")"
assert_contains "AC-2: the field's own probe, : >>, by absolute path" "story:    T-B" "$r"
r="$(h035_reason Bash command "cd $H035_B && echo x > src/main.ts")"
assert_contains "AC-2: cd <B> && echo x > src/main.ts is refused by B" "story:    T-B" "$r"
assert_contains "AC-2: on B's relative path" "path:     src/main.ts" "$r"

# A IDLE: the guard must still look, because B is not.
h035_state "$H035_A" T-A ""
r="$(h035_reason Write file_path "$H035_B/src/main.ts")"
assert_contains "AC-2: with A IDLE, Write <B>/src/main.ts is refused by B" "story:    T-B" "$r"
r="$(h035_reason Bash command "echo x > $H035_B/src/main.ts")"
assert_contains "AC-2: with A IDLE, a Bash redirect into B is refused by B" "story:    T-B" "$r"
# CLAUDE_PROJECT_DIR as the host spells it on Windows, with backslashes. Added
# on returning to RED: the IDLE root's worktree listing globbed through a
# backslash, which a glob reads as an escape, and found no worktree at all.
r="$(guard "$H035_ABS" Write file_path "$H035_B/src/main.ts")"
assert_contains "AC-2: with A IDLE and spelled with backslashes, Write <B>/src/main.ts is refused by B" "story:    T-B" "$r"

# Controls: B's lock, not a blanket refusal.
h035_state "$H035_A" T-A RED
h035_state "$H035_B" T-B ""
assert_eq "AC-2 control: B IDLE allows <B>/src/main.ts though A is in RED" "" \
  "$(h035_reason Write file_path "$H035_B/src/main.ts")"
h035_state "$H035_B" T-B GREEN
assert_eq "AC-2 control: B GREEN allows <B>/src/main.ts though A is in RED" "" \
  "$(h035_reason Write file_path "$H035_B/src/main.ts")"
r="$(h035_reason Write file_path "$H035_B/tests/main.test.ts")"
assert_contains "AC-2 control: and B GREEN refuses <B>/tests/main.test.ts, as GREEN" "phase:    GREEN" "$r"
# And A's own lock is untouched by all of this.
r="$(h035_reason Write file_path "$H035_A/src/main.ts")"
assert_contains "AC-2 control: <A>/src/main.ts is still refused by A" "story:    T-A" "$r"
assert_not_contains "AC-2 control: with no worktree line for the session's own tree" "worktree:" "$r"

describe "HARNESS-035 AC-3: a worktree nested under the root is its own tree"

h035_state "$H035_A" T-A GREEN
h035_state "$H035_W" T-W RED
r="$(h035_reason Write file_path "$H035_W/src/main.ts")"
assert_contains "AC-3: Write <A>/.claude/worktrees/w/src/main.ts is refused by W" "story:    T-W" "$r"
assert_contains "AC-3: on W's relative path" "path:     src/main.ts" "$r"
r="$(h035_reason Bash command 'cd .claude/worktrees/w && echo x > src/main.ts')"
assert_contains "AC-3: cd .claude/worktrees/w && echo x > src/main.ts is refused by W" "story:    T-W" "$r"
h035_state "$H035_W" T-W GREEN
h035_state "$H035_A" T-A RED
assert_eq "AC-3 control: W GREEN allows its src/main.ts though A is in RED" "" \
  "$(h035_reason Write file_path "$H035_W/src/main.ts")"

describe "HARNESS-035 AC-4: another repository, or a same-named folder, is still outside"

h035_state "$H035_A" T-A RED
h035_state "$H035_C" T-C RED
assert_eq "AC-4: Write into a separate repository's src from A is allowed" "" \
  "$(h035_reason Write file_path "$H035_C/src/main.ts")"
assert_eq "AC-4: so is a Bash redirect into it" "" \
  "$(h035_reason Bash command "echo x > $H035_C/src/main.ts")"
# The folder-name fallback: a directory elsewhere that merely shares A's name.
assert_eq "AC-4: C:\\elsewhere\\<A's name>\\src\\main.ts is not A's src" "" \
  "$(h035_reason Write file_path "C:\\elsewhere\\${H035_A##*/}\\src\\main.ts")"

# ---------------------------------------------------------------------------
# HARNESS-063 - after judging a write into another worktree, check_path puts
# the SESSION's phase back before the next target of the same command.
#
# Audit docs/wiki/audits/harness-mutants-2026-10-15.md, survivor G03: deleting
# `PHASE=$sv_phase` from check_path's restore line survived every case above,
# because none of them judged a SECOND target after a cross-tree one. Under G03
# the other tree's phase leaks into the session's tree, and which way it goes
# depends on the two phases: AC-1 lets a frozen test through (B's RED leaks into
# A's GREEN), AC-2 refuses a legal write (B's GREEN leaks into A's RED).
#
# ORDER IS LOAD-BEARING. `deny` exits at the first refused target and judges
# nothing after it, so the cross-tree target has to be judged FIRST and be
# legal there, or the session's target is never reached. The guard judges a
# Bash command's targets in `sort -u` order, NOT command order (phase-guard.sh,
# the CANDIDATES pipeline), so the command's own order is not what puts B
# first: the collation does. The premise below runs that same sort over these
# two targets and fails, rather than letting AC-1 and AC-2 pass toothless, on
# a machine whose collation would judge A's target first.
describe "HARNESS-063: the session's phase is restored after a cross-worktree target"

h063_first="$(printf '%s\n' tests/main.test.ts "$H035_B/tests/main.test.ts" | sort -u | head -n 1)"
assert_eq "premise: the guard's sort judges B's absolute target before A's relative one" \
  "$H035_B/tests/main.test.ts" "$h063_first"

# AC-1: A GREEN, B RED. B's test write is legal under B's RED; A's must then be
# judged under A's GREEN and refused, by A, with no worktree line.
h035_state "$H035_A" T-A GREEN
h035_state "$H035_B" T-B RED
r="$(h035_reason Bash command "printf x > $H035_B/tests/main.test.ts; printf y > tests/main.test.ts")"
assert_contains "AC-1: after a legal test write into B (RED), A's own test write is refused by A's story" "story:    T-A" "$r"
assert_contains "AC-1: under A's phase GREEN, not B's RED" "phase:    GREEN" "$r"
assert_contains "AC-1: on A's own path tests/main.test.ts" "path:     tests/main.test.ts" "$r"
assert_not_contains "AC-1: judged in the session's own tree, so with no worktree line" "worktree:" "$r"

# AC-2: A RED, B GREEN. B's source write is legal under B's GREEN; A's test
# write is legal under A's RED. Allowed outright.
h035_state "$H035_A" T-A RED
h035_state "$H035_B" T-B GREEN
assert_eq "AC-2: a source write into B (GREEN) then a test write in A (RED) is allowed" "" \
  "$(h035_reason Bash command "printf x > $H035_B/src/main.ts; printf y > tests/main.test.ts")"

# AC-2 control: B RED. The same command is refused on its first target, by B -
# which shows that target IS judged by B's lock. G03 cannot touch it: the
# refusal comes before anything is restored.
h035_state "$H035_A" T-A RED
h035_state "$H035_B" T-B RED
r="$(h035_reason Bash command "printf x > $H035_B/src/main.ts; printf y > tests/main.test.ts")"
assert_contains "AC-2 control: with B in RED the command is refused by B's story" "story:    T-B" "$r"
assert_contains "AC-2 control: under B's phase RED" "phase:    RED" "$r"
assert_contains "AC-2 control: on B's relative path src/main.ts" "path:     src/main.ts" "$r"
assert_contains "AC-2 control: naming B as the worktree it was judged in" "worktree: $H035_B" "$r"

# ---------------------------------------------------------------------------
# HARNESS-045. `git log` and `git diff` take `--output=<file>` (and the two-word
# `--output <file>`), which writes the command's output - with `--format`,
# chosen bytes - to that file. Until this story the parser had no rule for it:
# the verdict was `-`, no candidate was emitted, and frozen source could be
# overwritten in RED with no trace. Every criterion is mechanical (C-5).
describe "HARNESS-045 AC-1: a git --output target is judged as a write"
set_phase "$FIX" RED

assert_blocked "$FIX" 'git log -1 --format=x --output=src/main.ts' src/main.ts \
  'HARNESS-045 AC-1: git log --output=src/main.ts overwrites frozen source in RED'
assert_blocked "$FIX" 'git log -1 --format=x --output src/main.ts' src/main.ts \
  'HARNESS-045 AC-1: the two-word form --output src/main.ts is the same write'
assert_blocked "$FIX" 'git diff --output=src/main.ts HEAD' src/main.ts \
  'HARNESS-045 AC-1: git diff --output=src/main.ts HEAD writes source too'
assert_blocked "$FIX" 'git log --output="src/main.ts"' src/main.ts \
  'HARNESS-045 AC-1: a quoted --output value is still the target'
# C-4: the denial names what the operand is. assert_role also requires the
# operand line to follow the path line, which assert_blocked depends on.
assert_role "$FIX" 'git log -1 --format=x --output=src/main.ts' \
  'operand:  destination of git --output' \
  'HARNESS-045 C-4: the denial says the path is the destination of git --output'

# ---------------------------------------------------------------------------
describe "HARNESS-045 AC-2: the --output target is judged by its category, not refused outright"
set_phase "$FIX" RED
# Control: passes before the rule exists AND must keep passing after it. A rule
# that refused every git --output would fail here.
assert_allowed "$FIX" 'git log -1 --output=docs/notes.md' \
  'HARNESS-045 AC-2 control: git log --output into docs is allowed in RED'

set_phase "$FIX" GREEN
assert_blocked "$FIX" 'git log -1 --output=tests/main.test.ts' tests/main.test.ts \
  'HARNESS-045 AC-2: git log --output onto a frozen test is blocked in GREEN'
# Control: source is writable in GREEN, so the same command onto source passes.
assert_allowed "$FIX" 'git log -1 --output=src/main.ts' \
  'HARNESS-045 AC-2 control: git log --output onto source is allowed in GREEN'

# ---------------------------------------------------------------------------
describe "HARNESS-045 AC-3: read-only git stays read-only"
set_phase "$FIX" RED
# Every one of these passes today and must still pass once git is a name the
# parser knows. The first is the reason C-1 matches `--output` EXACTLY: the
# `index(...) == 1` prefix test do_sed and do_mv use would read
# --output-indicator-new=+ as a write, which writes no file.
assert_allowed "$FIX" 'git log --output-indicator-new=+ -- src/main.ts' \
  'HARNESS-045 AC-3: --output-indicator-new is not --output'
assert_allowed "$FIX" 'git log --oneline -- src/main.ts' \
  'HARNESS-045 AC-3: git log --oneline over source writes nothing'
assert_allowed "$FIX" 'git diff -- src/main.ts' \
  'HARNESS-045 AC-3: git diff -- src/main.ts writes nothing'
assert_allowed "$FIX" 'git diff --stat' \
  'HARNESS-045 AC-3: git diff --stat writes nothing'
assert_allowed "$FIX" 'git diff --name-only' \
  'HARNESS-045 AC-3: git diff --name-only (check-boundaries.sh) writes nothing'
assert_allowed "$FIX" 'git diff --no-index a b' \
  'HARNESS-045 AC-3: git diff --no-index a b (mutate.sh) writes nothing'

# ---------------------------------------------------------------------------
describe "HARNESS-045 AC-4: git mv and git rm keep the rules they already had"
# The HARNESS-010 AC-3 block already pins both git mv verdicts (:965-972); these
# restate them under this story's name and add the role, so a do_git that
# handed the subcommand to the wrong rule (or to none) is named here.
#
# The phases are those of :965-972, not of AC-4's literal text: AC-4 says "in
# GREEN" for both git mv cases, but source is WRITABLE in GREEN, so
# `git mv src/main.ts docs/notes.md` is allowed there and always was; :965
# asserts it in RED. See the story's Handoff - this is escalated, not settled.
set_phase "$FIX" RED
assert_blocked "$FIX" 'git mv src/main.ts docs/notes.md' src/main.ts \
  'HARNESS-045 AC-4: git mv of source in RED is still judged by the mv rule'
assert_role "$FIX" 'git mv src/main.ts docs/notes.md' \
  'operand:  source of mv (removed by the move)' \
  'HARNESS-045 AC-4: git mv reports the mv source role, not a git role'
assert_blocked "$FIX" 'git rm src/main.ts' src/main.ts \
  'HARNESS-045 AC-4: git rm of source in RED is judged by the rm rule'

set_phase "$FIX" GREEN
assert_blocked "$FIX" 'git mv tests/main.test.ts docs/notes.md' tests/main.test.ts \
  'HARNESS-045 AC-4: git mv of a frozen test in GREEN is blocked on the test'
assert_role "$FIX" 'git mv tests/main.test.ts docs/notes.md' \
  'operand:  source of mv (removed by the move)' \
  'HARNESS-045 AC-4: and the frozen test is named as the mv source'

# ---------------------------------------------------------------------------
describe "HARNESS-053: a paren inside a quoted argument is data (0937c76)"
# mask_shell_quotes masked every operator inside a quoted span except ( and ),
# and every extractor treats a paren as a terminator. So a quoted name holding
# a paren was either truncated at it (redirect, backslash escape) or arrived
# whole with a literal ( that path_is_implausible declines as a leaked parse
# (rm, touch, tee, mv destination): allowed, only logged. The six
# assert_blocked cases are that defect through every extractor; the three
# assert_allowed cases are false-positive controls for a mask that grew too
# wide. Commands and paths verbatim from the triage of manhwa-cropper 0937c76.
# The unquoted subshell control is :509 and is not repeated here.
set_phase "$FIX" RED
assert_blocked "$FIX" "echo x > 'src/my (1).ts'" 'src/my (1).ts' \
  'HARNESS-053 AC-1: quoted redirect target containing parens'
assert_blocked "$FIX" "rm 'src/x (1).ts'" 'src/x (1).ts' \
  'HARNESS-053 AC-2: rm of a quoted name containing parens'
assert_blocked "$FIX" "touch 'src/x (1).ts'" 'src/x (1).ts' \
  'HARNESS-053 AC-2: touch of a quoted name containing parens'
assert_blocked "$FIX" "echo x | tee 'src/t (1).ts'" 'src/t (1).ts' \
  'HARNESS-053 AC-2: tee into a quoted name containing parens'
assert_blocked "$FIX" "mv docs/notes.md 'src/m (1).ts'" 'src/m (1).ts' \
  'HARNESS-053 AC-2: mv onto a quoted name containing parens'
assert_blocked "$FIX" 'rm src/x\ \(1\).ts' 'src/x (1).ts' \
  'HARNESS-053 AC-3: rm of a backslash-escaped name containing parens'
assert_allowed "$FIX" "echo x > 'docs/my (1).md'" \
  'HARNESS-053 AC-4: quoted docs target containing parens'
assert_allowed "$FIX" "cp 'src/a (1).ts' docs/notes.md" \
  'HARNESS-053 AC-4: cp from a quoted name containing parens, writing docs'
assert_allowed "$FIX" "git commit -m \"\$(printf '%s' 'a (b) > c')\"" \
  'HARNESS-053 AC-4: parens and arrow inside a quoted command substitution'

# ---------------------------------------------------------------------------
# HARNESS-162. A guard that could not load lib.sh or paths.conf exited 0, so
# the write it could not judge went ahead. It now refuses: exit 2, nothing on
# stdout, one line on stderr (Contract C-2). guard() in _lib.sh reads exit 2 as
# "allowed", so everything here runs the hook itself and compares its three
# answers whole.
#
# NOTHING HERE TOUCHES THE LIVE HOOK FILES. The guard looks for lib.sh in its
# own directory, so the lib.sh cases run a copy of the guard with a variant
# beside it; the paths.conf cases run the live guard on fixtures of their own.
# These cases have to pass with HARNESS_GUARD_NO_FASTPATH=1 too: guard-equiv
# runs this suite again that way.
H162_A="$(make_fixture)"
H162_D="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
trap 'rm -rf "$FIX" $H031_FIXES $H035_FIXES "${H162_A:?}" "${H162_D:?}"' EXIT
H162_B="$H162_D/b-tree"
printf '.claude/state/*\n' >> "$H162_A/.gitignore"
git -C "$H162_A" add -A >/dev/null 2>&1
git -C "$H162_A" -c user.email=t@t -c user.name=t commit -qm fixture >/dev/null 2>&1
git -C "$H162_A" worktree add -q -b story/T-B "$H162_B" HEAD >/dev/null 2>&1
mkdir -p "$H162_B/.claude/state"
H162_LIVE="$REPO_ROOT/.claude/hooks/phase-guard.sh"
H162_PC=".claude/harness/paths.conf"
H162_LIB=".claude/hooks/lib.sh"

# h162_run <guard> <root> <stdin>   One run of that guard. Sets h_rc, h_out and
# h_err, the last two byte for byte, trailing newlines included.
h162_run() {
  printf '%s' "$3" > "$H162_D/in"
  CLAUDE_PROJECT_DIR="$2" bash "$1" < "$H162_D/in" > "$H162_D/out" 2> "$H162_D/err"
  h_rc=$?
  h_out=""; IFS= read -r -d '' h_out < "$H162_D/out"
  h_err=""; IFS= read -r -d '' h_err < "$H162_D/err"
}
# h162_said   The run's three answers as one text.
h162_said() { printf 'exit %s\nstdout [%s]\nstderr [%s]' "$h_rc" "$h_out" "$h_err"; }
# h162_line <file>   C-2's one line, which names the file it could not load.
h162_line() {
  printf '%s' "phase-guard: could not load $1, so this call was not judged and is refused. Do not retry it and do not work around it: tell the user. The way out is theirs, from their own terminal: bash scripts/doctor.sh names what is missing or broken, and \"disableAllHooks\": true in .claude/settings.local.json turns the hooks off while it is repaired and is taken out again after."
}
# h162_refused <what> <file>   The last run is C-2's refusal for that file.
h162_refused() {
  assert_eq "$1" "exit 2
stdout []
stderr [$(h162_line "$2")
]" "$(h162_said)"
}
# h162_silent <what>   The last run let the call go ahead and said nothing.
h162_silent() { assert_eq "$1" "exit 0
stdout []
stderr []" "$(h162_said)"; }
# h162_denied <what> <story> <path>   The last run is an ordinary denial, by
# that story, on that path: exit 0, the decision on stdout, stderr empty.
h162_denied() {
  local got="no denial"
  case "$h_out" in
    '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny",'*"story:    $2"*"path:     $3\\n"*'"}}'$'\n') got="denied by $2 on $3" ;;
  esac
  assert_eq "$1" "exit 0, denied by $2 on $3, stderr []" "exit $h_rc, $got, stderr [$h_err]"
}
# h162_write <path>, h162_bash <command>   The hook input for each.
h162_write() { printf '{"tool_name":"Write","tool_input":{"file_path":"%s","content":"x"}}' "$1"; }
h162_bash() { printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1"; }
H162_W="$(h162_write src/a.ts)"

describe "HARNESS-162 premise: B is a linked worktree of the fixture, with both files"
assert_eq "HARNESS-162 premise: B is linked, and both trees start with a paths.conf" "linked, A has it, B has it" \
  "$([ -f "$H162_B/.git" ] && printf 'linked'; [ -f "$H162_A/$H162_PC" ] && printf ', A has it'; [ -f "$H162_B/$H162_PC" ] && printf ', B has it')"

describe "HARNESS-162 AC-2: the guard refuses when lib.sh cannot be loaded"

# h162_copy <name>   $H162_D/<name>/, holding a copy of the guard and no
# lib.sh. Sets h_g to the copy and h_l to where its lib.sh goes.
h162_copy() {
  mkdir -p "$H162_D/$1"
  h_g="$H162_D/$1/phase-guard.sh"; h_l="$H162_D/$1/lib.sh"
  cp "$H162_LIVE" "$h_g"
}
h035_state "$H162_A" T-A RED

# The control first: with the library whole beside it, the copy judges as the
# live guard does, so a refusal below is the variant's and not the copy's.
h162_copy intact; cp "$REPO_ROOT/$H162_LIB" "$h_l"
h162_run "$h_g" "$H162_A" "$H162_W"
h162_denied "HARNESS-162 AC-2 control: a copy of the guard with lib.sh whole denies a source write in RED as before" T-A src/a.ts
h162_run "$h_g" "$H162_A" "$(h162_write docs/a.md)"
h162_silent "HARNESS-162 AC-2 control: and lets a docs write go ahead, saying nothing"

h162_copy missing
h162_run "$h_g" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: lib.sh missing: a Write is refused, exit 2 and C-2's line" "$H162_LIB"
h162_copy directory; mkdir "$h_l"
h162_run "$h_g" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: lib.sh is a directory: a Write is refused, exit 2 and C-2's line" "$H162_LIB"
h162_copy unparsed; { cat "$REPO_ROOT/$H162_LIB"; printf 'if then\n'; } > "$h_l"
h162_run "$h_g" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: lib.sh ends in a line that does not parse: a Write is refused, exit 2 and C-2's line" "$H162_LIB"
h162_copy returns; { cat "$REPO_ROOT/$H162_LIB"; printf 'return 3\n'; } > "$h_l"
h162_run "$h_g" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: lib.sh loads and returns 3: a Write is refused, exit 2 and C-2's line" "$H162_LIB"
h162_copy empty; : > "$h_l"
h162_run "$h_g" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: lib.sh is zero bytes: a Write is refused, exit 2 and C-2's line" "$H162_LIB"

# With no story active too: without lib.sh the guard cannot know that.
h035_state "$H162_A" T-A ""
h162_run "$H162_D/missing/phase-guard.sh" "$H162_A" "$(h162_bash 'git status')"
h162_refused "HARNESS-162 AC-2: lib.sh missing and no story active: a Bash git status is refused too" "$H162_LIB"
h162_run "$H162_D/intact/phase-guard.sh" "$H162_A" "$H162_W"
h162_silent "HARNESS-162 AC-2 control: lib.sh whole and no story active: the source write goes ahead"

describe "HARNESS-162 AC-2: the guard refuses when this tree has no paths.conf and a story is active"

rm -f "${H162_A:?}/${H162_PC:?}"
h162_run "$H162_LIVE" "$H162_A" "$H162_W"
h162_silent "HARNESS-162 AC-2: no paths.conf and no story active in any worktree: exit 0, the lock is off"
h035_state "$H162_A" T-A RED
h162_run "$H162_LIVE" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: a story active here and no paths.conf: a Write is refused, exit 2 and C-2's line" "$H162_PC"
h162_run "$H162_LIVE" "$H162_A" "$(h162_bash 'git status')"
h162_refused "HARNESS-162 AC-2: a story active here and no paths.conf: a Bash git status is refused too" "$H162_PC"
h035_state "$H162_A" T-A ""
h035_state "$H162_B" T-B RED
h162_run "$H162_LIVE" "$H162_A" "$H162_W"
h162_refused "HARNESS-162 AC-2: a story active only in another worktree and no paths.conf here: a Write is refused" "$H162_PC"
cp "$H162_B/$H162_PC" "$H162_A/$H162_PC"
h162_run "$H162_LIVE" "$H162_A" "$H162_W"
h162_silent "HARNESS-162 AC-2 control: the same input with paths.conf back goes ahead, this tree being idle"

describe "HARNESS-162 AC-2: a write into another worktree that has a story active and no paths.conf is refused"

# Judged by B's lock, which cannot judge it. The file is named by B's own path,
# so the message says which tree to repair.
H162_BW="$(h162_write "$H162_B/src/a.ts")"
h162_run "$H162_LIVE" "$H162_A" "$H162_BW"
h162_denied "HARNESS-162 AC-2 control: with B's paths.conf there, B's story denies the write into B" T-B src/a.ts
rm -f "${H162_B:?}/${H162_PC:?}"
h162_run "$H162_LIVE" "$H162_A" "$H162_BW"
h162_refused "HARNESS-162 AC-2: this tree idle, B active with no paths.conf: a Write into B is refused, naming B's file" "$H162_B/$H162_PC"
h035_state "$H162_A" T-A RED
h162_run "$H162_LIVE" "$H162_A" "$H162_BW"
h162_refused "HARNESS-162 AC-2: this tree active, B active with no paths.conf: a Write into B is refused, naming B's file" "$H162_B/$H162_PC"
# B in GREEN, where a source write is legal: the refusal is not a verdict.
h035_state "$H162_B" T-B GREEN
h162_run "$H162_LIVE" "$H162_A" "$(h162_bash "echo x > $H162_B/src/a.ts")"
h162_refused "HARNESS-162 AC-2: a Bash redirect into B, legal in B's phase, is refused too, naming B's file" "$H162_B/$H162_PC"
h162_run "$H162_LIVE" "$H162_A" "$(h162_write docs/a.md)"
h162_silent "HARNESS-162 AC-2 control: B without its paths.conf does not refuse a legal write in this tree"
h035_state "$H162_B" T-B ""
h162_run "$H162_LIVE" "$H162_A" "$H162_BW"
h162_silent "HARNESS-162 AC-2 control: B idle with no paths.conf is still not judged: the write into B goes ahead"

describe "HARNESS-162 AC-3: malformed input gives the status it gave at 4986995"

# C-3's table, read out, in a tree with a story active: exit 0, both streams
# empty. An exit 1 would now be a refusal the guard never decided.
# h162_malformed <guard> <root>   One line per input: its name, and what the
# guard answered when that is not C-3's answer.
h162_malformed() {
  local name input
  while IFS='|' read -r name input; do
    h162_run "$1" "$2" "$input"
    if [ "$h_rc" -eq 0 ] && [ -z "$h_out$h_err" ]; then printf '%s: as C-3 records\n' "$name"
    else printf '%s: exit %s, stdout [%s], stderr [%s]\n' "$name" "$h_rc" "$h_out" "$h_err"; fi
  done <<'INPUTS'
empty stdin|
not JSON|not json
an empty object|{}
no tool_name|{"tool_input":{"file_path":"src/a.ts"}}
INPUTS
}
_got="$(h162_malformed "$H162_LIVE" "$H162_A")"
for _name in 'empty stdin' 'not JSON' 'an empty object' 'no tool_name'; do
  assert_eq "HARNESS-162 AC-3: $_name: exit 0 and both streams empty" "$_name: as C-3 records" \
    "$(awk -v n="$_name: " 'index($0, n) == 1' <<< "$_got")"
done
# The control: a copy of the guard whose last line says `exit 1`. The check has
# to name an input that reaches it, and what it exited.
h162_copy exit1; cp "$REPO_ROOT/$H162_LIB" "$h_l"
awk '{ l[NR] = $0 } END { for (i = 1; i < NR; i++) print l[i]; print (l[NR] == "exit 0" ? "exit 1" : l[NR]) }' "$H162_LIVE" > "$h_g"
assert_eq "HARNESS-162 AC-3 control: a guard whose last line is exit 1 fails every malformed input, by name" \
  "empty stdin: exit 1, stdout [], stderr []
not JSON: exit 1, stdout [], stderr []
an empty object: exit 1, stdout [], stderr []
no tool_name: exit 1, stdout [], stderr []" "$(h162_malformed "$h_g" "$H162_A")"

# ---------------------------------------------------------------------------
# HARNESS-163 AC-1. Every run of the guard leaves an empty file named after the
# session, so that phase.sh and doctor.sh can tell a guard that ran from one
# that was never asked to. h162_run (above) runs a guard on a whole input and
# keeps its three answers; HARNESS_RUN_QUEUE_DIR in front of it says where the
# stamp goes.
#
# NOTHING HERE WRITES UNDER THE REAL $HOME: every call that carries a session
# id names a queue directory, or a HOME, that this block made. These cases hold
# with HARNESS_GUARD_NO_FASTPATH=1 too: guard-equiv runs this suite that way.
H163_A="$(make_fixture)"
trap 'rm -rf "$FIX" $H031_FIXES $H035_FIXES "${H162_A:?}" "${H162_D:?}" "${H163_A:?}"' EXIT
H163_D="$H162_D/h163"; mkdir -p "$H163_D"

# h163_in <session id> <rest of the input>   A hook input as the client writes
# it: `session_id` first, then what h162_write or h162_bash composed.
h163_in() { printf '{"session_id":"%s",%s' "$1" "${2#\{}"; }
# h163_look <queue dir> <id>   What is at the stamp's place, against a file
# written just before the call: a stamp that was already there and was not
# touched is older than that file.
h163_look() {
  local f="$1/guard-alive/$2"
  if [ ! -e "$f" ]; then printf 'no stamp'
  elif [ ! -f "$f" ]; then printf 'not a file'
  elif [ -s "$f" ]; then printf 'a stamp with something in it'
  elif [ "$f" -ot "$H163_D/mark" ]; then printf 'a stamp from before the call'
  else printf 'a stamp from this call'; fi
}
# h163_mark   That file, written the way the guard writes the stamp, so both
# times come from one clock.
h163_mark() { rm -f "$H163_D/mark"; : > "$H163_D/mark"; }
# h163_path <what> <guard> <input> <check> [args]   One path through the guard:
# its answer, which is <check>'s to pin and is what it was before the stamp;
# a stamp where there was none, directory included; and a stamp 2000 seconds
# old brought up to date.
h163_path() {
  local what="$1" g="$2" in q="$H163_D/q" id=h163-path before
  in="$(h163_in "$id" "$3")"; shift 3
  rm -rf "${q:?}"; mkdir -p "$q"
  h163_mark; before="$(h163_look "$q" "$id")"
  HARNESS_RUN_QUEUE_DIR="$q" h162_run "$g" "$H163_A" "$in"
  "$1" "HARNESS-163 AC-1: $what: the guard answers as it does without a session id" "${@:2}"
  assert_eq "HARNESS-163 AC-1: $what: the guard leaves a stamp where there was none" \
    "no stamp, then a stamp from this call" "$before, then $(h163_look "$q" "$id")"
  mkdir -p "$q/guard-alive"; : > "$q/guard-alive/$id"; touch -d '2000 seconds ago' "$q/guard-alive/$id"
  h163_mark; before="$(h163_look "$q" "$id")"
  HARNESS_RUN_QUEUE_DIR="$q" h162_run "$g" "$H163_A" "$in"
  assert_eq "HARNESS-163 AC-1: $what: the guard brings an old stamp up to date" \
    "a stamp from before the call, then a stamp from this call" "$before, then $(h163_look "$q" "$id")"
}

describe "HARNESS-163 AC-1: the guard leaves a stamp on every path through it"

H163_W="$(h162_write src/a.ts)"
set_phase "$H163_A" ""
h163_path "no story active, a Bash git status" "$H162_LIVE" "$(h162_bash 'git status')" h162_silent
h163_path "no story active, a source Write" "$H162_LIVE" "$H163_W" h162_silent
set_phase "$H163_A" RED
h163_path "RED, a Bash git status (the fast path)" "$H162_LIVE" "$(h162_bash 'git status')" h162_silent
h163_path "RED, a Bash redirect into docs (parsed, allowed)" "$H162_LIVE" "$(h162_bash 'echo hi > docs/x.md')" h162_silent
h163_path "RED, a Bash redirect into source (parsed, denied)" "$H162_LIVE" "$(h162_bash 'echo hi > src/a.ts')" h162_denied T-1 src/a.ts
h163_path "RED, a docs Write (allowed)" "$H162_LIVE" "$(h162_write docs/a.md)" h162_silent
h163_path "RED, a source Write (denied)" "$H162_LIVE" "$H163_W" h162_denied T-1 src/a.ts
h163_path "RED, lib.sh missing (refused)" "$H162_D/missing/phase-guard.sh" "$H163_W" h162_refused "$H162_LIB"
mv "$H163_A/$H162_PC" "$H163_D/paths.conf"
h163_path "RED, paths.conf missing (refused)" "$H162_LIVE" "$H163_W" h162_refused "$H162_PC"
mv "$H163_D/paths.conf" "$H163_A/$H162_PC"

describe "HARNESS-163 AC-1 control: a guard without the line that writes the stamp leaves none"

# On copies, never on the live guard. Until the guard has the line there is
# nothing to take out, and the first of these two says so.
h162_copy h163-whole; cp "$REPO_ROOT/$H162_LIB" "$h_l"; H163_WHOLE="$h_g"
h162_copy h163-cut; cp "$REPO_ROOT/$H162_LIB" "$h_l"; H163_CUT="$h_g"
sed 's/^\( *\){ : > "$__pg_alive\/$__pg_sid"; } 2>\/dev\/null$/\1{ :; } 2>\/dev\/null/' "$H162_LIVE" > "$H163_CUT"
assert_eq "HARNESS-163 AC-1 control: the copy differs from the guard in one line, the one that writes the stamp" 1 \
  "$(awk 'NR == FNR { a[FNR] = $0; next } a[FNR] != $0 { n++ } END { print n + 0 }' "$H163_WHOLE" "$H163_CUT")"
h163_copy() { # <guard>   what one call on that copy leaves
  rm -rf "${H163_D:?}/q"; h163_mark
  HARNESS_RUN_QUEUE_DIR="$H163_D/q" h162_run "$1" "$H163_A" "$(h163_in h163-copy "$H163_W")"
  h163_look "$H163_D/q" h163-copy
}
assert_eq "HARNESS-163 AC-1 control: the whole copy leaves a stamp and the copy without the line leaves none" \
  "whole: a stamp from this call; cut: no stamp" "whole: $(h163_copy "$H163_WHOLE"); cut: $(h163_copy "$H163_CUT")"

describe "HARNESS-163 AC-1: which session ids become a file name"

# h163_left <input>   One call; h_left is then every file it left anywhere in a
# scratch directory of its own, by name. guard-alive/a/ is there beforehand, so
# an id holding a slash has somewhere to land if it is let through.
h163_left() {
  rm -rf "${H163_D:?}/ids"; mkdir -p "$H163_D/ids/q/guard-alive/a"
  HARNESS_RUN_QUEUE_DIR="$H163_D/ids/q" h162_run "$H162_LIVE" "$H163_A" "$1"
  h_left="$( cd "$H163_D/ids" && find . -type f )"
}
_128="h163-$(printf '%0123d' 0)"
for _id in h163-0bec0f5e-1630-4163-8163-0123456789ab "$_128" h163_A-z; do
  h163_left "$(h163_in "$_id" "$H163_W")"
  assert_eq "HARNESS-163 AC-1: a session id of ${#_id} characters, ${_id:0:9}..., leaves that one stamp" "./q/guard-alive/$_id" \
    "$h_left"
done
# h163_none <what> <input>   No file, and the source write is denied as ever.
h163_none() {
  h163_left "$2"
  h162_denied "HARNESS-163 AC-1: $1: the write is judged as before" T-1 src/a.ts
  assert_eq "HARNESS-163 AC-1: $1: no stamp anywhere" "" "$h_left"
}
h163_none "no session_id in the input" "$H163_W"
h163_none "an empty session_id" "$(h163_in '' "$H163_W")"
h163_none "a session_id of 129 characters" "$(h163_in "${_128}0" "$H163_W")"
h163_none "a session_id that climbs out, ../h163-x" "$(h163_in '../h163-x' "$H163_W")"
h163_none "a session_id holding a slash, a/h163-x" "$(h163_in 'a/h163-x' "$H163_W")"
h163_none "a session_id holding a space" "$(h163_in 'h163 x' "$H163_W")"
h163_none "a session_id holding a dot" "$(h163_in 'h163.x' "$H163_W")"
h163_none "a session_id holding a backslash" "$(h163_in 'a\\h163-x' "$H163_W")"
h163_none "a session_id only inside tool_input" \
  '{"tool_name":"Write","tool_input":{"session_id":"h163-inside","file_path":"src/a.ts","content":"x"}}'
h163_none "a session_id only after tool_input" \
  '{"tool_name":"Write","tool_input":{"file_path":"src/a.ts","content":"x"},"session_id":"h163-after"}'
h163_none "a session_id only in the text of the file" \
  '{"tool_name":"Write","tool_input":{"file_path":"src/a.ts","content":"{\"session_id\":\"h163-text\"}"}}'
for _in in '' 'not json'; do
  h163_left "$_in"
  h162_silent "HARNESS-163 AC-1: the input [$_in]: exit 0 and both streams empty, as before"
  assert_eq "HARNESS-163 AC-1: the input [$_in]: no stamp anywhere" "" "$h_left"
done

describe "HARNESS-163 AC-1: where the stamp goes, and what happens when it cannot be written"

# Each case is a denied Write, so the answer has something in it to lose. The
# first two are the ones that can be written; HOME is this block's own.
H163_IN="$(h163_in h163-home "$H163_W")"
# h163_env <NAME=value | -u NAME>...   The denied Write with that environment.
h163_env() {
  printf '%s' "$H163_IN" > "$H162_D/in"
  env "$@" CLAUDE_PROJECT_DIR="$H163_A" bash "$H162_LIVE" < "$H162_D/in" > "$H162_D/out" 2> "$H162_D/err"
  h_rc=$?
  h_out=""; IFS= read -r -d '' h_out < "$H162_D/out"
  h_err=""; IFS= read -r -d '' h_err < "$H162_D/err"
}
for _q in unset empty; do
  rm -rf "${H163_D:?}/home"; mkdir -p "$H163_D/home"; h163_mark
  if [ "$_q" = unset ]; then h163_env -u HARNESS_RUN_QUEUE_DIR HOME="$H163_D/home"
  else h163_env HARNESS_RUN_QUEUE_DIR= HOME="$H163_D/home"; fi
  assert_eq "HARNESS-163 AC-1: with HARNESS_RUN_QUEUE_DIR $_q the stamp goes under \$HOME/.cache/agentic-harness" \
    "a stamp from this call" "$(h163_look "$H163_D/home/.cache/agentic-harness" h163-home)"
done
h163_still() { h162_denied "HARNESS-163 AC-1: $1: the denial stands and nothing is said on stderr" T-1 src/a.ts; }
rm -rf "${H163_D:?}/q"; mkdir -p "$H163_D/q/guard-alive/h163-home"
h163_env HARNESS_RUN_QUEUE_DIR="$H163_D/q"
h163_still "a directory where the stamp goes"
rm -rf "${H163_D:?}/q"; mkdir -p "$H163_D/q"; : > "$H163_D/q/guard-alive"
h163_env HARNESS_RUN_QUEUE_DIR="$H163_D/q"
h163_still "a file where guard-alive goes"
: > "$H163_D/file"
h163_env HARNESS_RUN_QUEUE_DIR="$H163_D/file"
h163_still "a file where the queue directory goes"
h163_env -u HARNESS_RUN_QUEUE_DIR HOME="$H163_D/file"
h163_still "a HOME that is a file"
h163_env -u HARNESS_RUN_QUEUE_DIR -u HOME
h163_still "neither HARNESS_RUN_QUEUE_DIR nor HOME set"
h163_env HARNESS_RUN_QUEUE_DIR= HOME=
h163_still "both of them empty"

# ---------------------------------------------------------------------------
# HARNESS-174. Each write is judged in the directory the shell is in when it
# runs, not in the one the command ends in. One row, one guard call, one
# assertion, on the whole answer: `denied on <the path: line>`, or `allowed`,
# which is status 0 with stdout, stderr and the decline log all empty. guard()
# merges the streams and cannot see the log, so h162_run (above) asks. These
# rows hold with HARNESS_GUARD_NO_FASTPATH=1 too: guard-equiv runs them so.
#
# In a command below, OUT is an absolute directory outside the fixture and
# ROOT is the fixture's root; h174_row puts the paths in.
H174_A="$(make_fixture)"
trap 'rm -rf "$FIX" $H031_FIXES $H035_FIXES "${H162_A:?}" "${H162_D:?}" "${H163_A:?}" "${H174_A:?}"' EXIT
H174_D="$H162_D/h174"; H174_OUT="$H174_D/out"; mkdir -p "$H174_OUT"
H174_LOG="$H174_A/.claude/state/phase-guard-declined.log"
set_phase "$H174_A" RED

# h174_ask <command> [cwd]   One Bash call on the fixture, the session standing
# in <cwd> (its root when not given). Sets h_got to the answer, and h_log to
# the decline log, byte for byte.
h174_ask() {
  local c="${1//OUT/$H174_OUT}" p
  c="${c//ROOT/$H174_A}"
  : > "$H174_LOG"
  GUARD_CWD="${2:-$H174_A}"
  h162_run "$H162_LIVE" "$H174_A" \
    "{$(hook_cwd_field)\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$(json_str "$c")\"}}"
  GUARD_CWD=""
  h_log=""; IFS= read -r -d '' h_log < "$H174_LOG"
  h_got="$(h162_said), log [$h_log]"
  case "$h_rc|$h_err|$h_out" in
    '0||') [ -z "$h_log" ] && h_got=allowed ;;
    '0||{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny",'*'\n  path:     '*)
      p="${h_out#*'\n  path:     '}"; h_got="denied on ${p%%'\n'*}" ;;
  esac
}
# h174_row <AC-n> <command> <answer> [cwd, as the row names it]
h174_row() {
  h174_ask "$2" "${4:+${4//ROOT/$H174_A}}"
  assert_eq "HARNESS-174 $1: ${2//$'\n'/ (newline) }${4:+ (cwd $4)}" "$3" "$h_got"
}

describe "HARNESS-174 AC-1: a write before a cd is judged where it is written"

h174_row AC-1 'echo a > src/main.ts; cd OUT' 'denied on src/main.ts'
h174_row AC-1 'rm src/main.ts && cd docs && ls' 'denied on src/main.ts'
h174_row AC-1 'cd src; rm main.ts; cd OUT' 'denied on src/main.ts'
h174_row AC-1 'cd src && touch new.ts && cd ../docs && touch new.md' 'denied on src/new.ts'
h174_row AC-1 $'rm src/main.ts\ncd OUT' 'denied on src/main.ts'
h174_row AC-1 'rm src/main.ts; cd "$HOME"' 'denied on src/main.ts'
h174_row AC-1 'rm src/main.ts; cd -' 'denied on src/main.ts'
h174_row AC-1 'rm src/main.ts; cd' 'denied on src/main.ts'
h174_row AC-1 'rm src/main.ts; cd ~/x' 'denied on src/main.ts'
# The controls: not a guard that refuses whatever precedes a cd, and the write
# after a cd still judged after it.
h174_row 'AC-1 control' 'touch tests/a.test.ts; cd src' allowed
h174_row 'AC-1 control' 'cd src && rm main.ts' 'denied on src/main.ts'

describe "HARNESS-174 AC-2: a write between a cd away and a cd back is judged where it is written"

h174_row AC-2 'cd OUT && touch fns.sh; cd ROOT && git status' allowed
h174_row AC-2 'cd OUT && rm -rf src; cd ROOT/src' allowed
h174_row AC-2 'cd ROOT/docs; touch x.conf; cd ROOT; git status' allowed
h174_row AC-2 'cd docs && touch x.conf && cd .. && git status' allowed
h174_row AC-2 'rm main.ts; cd ..' 'denied on src/main.ts' ROOT/src
# The second write of each is in the root, where the name is source: "allowed"
# above is not a guard that stopped judging after a cd.
h174_row 'AC-2 control' 'cd OUT && touch fns.sh; cd ROOT && touch fns.sh' 'denied on fns.sh'
h174_row 'AC-2 control' 'cd ROOT/docs; touch x.conf; cd ROOT; touch x.conf' 'denied on x.conf'

describe "HARNESS-174 AC-3: a cd inside ( ) or \$( ) ends with it"

h174_row AC-3 '( cd OUT; ls ); rm src/main.ts' 'denied on src/main.ts'
h174_row AC-3 'x=$(cd OUT && pwd); rm src/main.ts' 'denied on src/main.ts'
h174_row AC-3 '( cd "$HOME"; ls ); rm src/main.ts' 'denied on src/main.ts'
h174_row AC-3 '( cd OUT; ls ) > src/out.ts' 'denied on src/out.ts'
h174_row AC-3 'cd src && ( cd ../docs && touch new.md ) && rm main.ts' 'denied on src/main.ts'
h174_row AC-3 '( cd docs ); touch new.ts' 'denied on new.ts'
h174_row 'AC-3 control' '(cd src && echo x > a.ts)' 'denied on src/a.ts'
h174_row 'AC-3 control' 'cd src && (echo x > a.ts)' 'denied on src/a.ts'
h174_row 'AC-3 control' '( cd OUT && touch x )' allowed
h174_row 'AC-3 control' '( cd docs && touch x.conf ); cd src && ls' allowed
# Contract C-2, two rows the criterion's table does not reach: a redirect on
# the cd itself is opened before the cd runs, and the `)` of a case pattern
# closes nothing, so the directory stays src.
h174_row 'AC-3 (C-2)' 'cd OUT > src/out.ts' 'denied on src/out.ts'
h174_row 'AC-3 (C-2)' 'cd src; case x in x) rm main.ts;; esac' 'denied on src/main.ts'

describe "HARNESS-174 AC-4: a cd the guard cannot follow hides only what comes after it, and says so"

# h174_skipped <command> <target>...   Allowed, both streams empty, and the log
# holds exactly one line per target, in this order.
h174_skipped() {
  local c="$1" want="" t; shift
  for t in "$@"; do want="${want}declined T-1 in RED: unaccountable directory for $t"$'\n'; done
  h174_ask "$c"
  assert_eq "HARNESS-174 AC-4: $c: allowed, and the log names each target skipped: $*" \
    "exit 0
stdout []
stderr [], log [$want]" "$(h162_said), log [$h_log]"
}
h174_row AC-4 'rm src/main.ts; cd -; rm src/lib/layer-imports.ts' 'denied on src/main.ts'
h174_skipped 'cd "$TMPDIR" && rm -rf src' src
h174_skipped 'cd - && rm src/a.ts src/b.ts' src/a.ts src/b.ts
h174_row AC-4 'cd - && rm ROOT/src/main.ts' 'denied on src/main.ts'
h174_row 'AC-4 control' 'touch docs/new.md; cd -' allowed
# Contract C-2: an absolute cd makes the directory known again, a relative one
# does not.
h174_row 'AC-4 (C-2)' 'cd -; cd ROOT/src; rm main.ts' 'denied on src/main.ts'
h174_skipped 'cd -; cd src; rm main.ts' main.ts

describe "HARNESS-174 AC-5: the word cd changes the directory only where the shell would run it"

h174_row AC-5 'echo cd OUT; rm src/main.ts' 'denied on src/main.ts'
h174_row AC-5 'grep -n cd OUT/x; rm src/main.ts' 'denied on src/main.ts'
# Data, not a command: one line of a heredoc body that is the word cd alone.
h174_row AC-5 $'cat > docs/x.md <<EOF\ncd\nEOF\nrm src/main.ts' 'denied on src/main.ts'
# After a backslash-newline the word is still the first of its command. The
# guard used to miss this cd, so the root was judged as if it were OUT.
h174_row AC-5 $'cd OUT && \\\ncd ROOT && rm src/main.ts' 'denied on src/main.ts'
# The control: a guard that stopped recognising cd altogether fails each.
h174_row 'AC-5 control' 'builtin cd OUT; rm src/main.ts' allowed
h174_row 'AC-5 control' 'if cd OUT; then rm src/main.ts; fi' allowed
h174_row 'AC-5 control' 'X=1 cd src && rm main.ts' 'denied on src/main.ts'
h174_row 'AC-5 control' 'command cd src && rm main.ts' 'denied on src/main.ts'
h174_row 'AC-5 control' '{ cd src; rm main.ts; }' 'denied on src/main.ts'
# The rest of the criterion's word list in one call: a word left out drops its
# directory from the path.
h174_row 'AC-5 control' \
  'if cd a; then cd b; elif cd c; then ls; else cd d; fi; while cd e; do cd f; done; until cd g; do ls; done; ! cd h; time cd i; rm main.ts' \
  'denied on a/b/c/d/e/f/g/h/i/main.ts'

# AM-1: the words the criterion's list was missing. Each of the first five moves
# the directory from docs to src; the sixth is the same in the other direction.
h174_row 'AC-5 (AM-1)' 'cd docs; eval cd ../src; touch new.ts' 'denied on src/new.ts'
h174_row 'AC-5 (AM-1)' 'cd docs; command -p cd ../src; touch new.ts' 'denied on src/new.ts'
h174_row 'AC-5 (AM-1)' 'cd docs; time -p cd ../src; touch new.ts' 'denied on src/new.ts'
h174_row 'AC-5 (AM-1)' 'cd docs; builtin -- cd ../src; touch new.ts' 'denied on src/new.ts'
h174_row 'AC-5 (AM-1)' 'cd docs; a[0]=1 cd ../src; touch new.ts' 'denied on src/new.ts'
h174_row 'AC-5 (AM-1)' 'eval cd OUT; rm src/main.ts' allowed
# The control: -v only looks the name up, so not every option word is passed over.
h174_row 'AC-5 (AM-1) control' 'command -v cd docs; rm src/main.ts' 'denied on src/main.ts'

describe "HARNESS-174 R-1: text that is not ASCII in front of a cd moves no cut"

# awk gives the cuts in bytes; under a UTF-8 locale bash slices in characters
# unless told otherwise. So the guard runs under one here, through a wrapper,
# and this shell's own locale stays as it is. H174_LC is the first locale in
# which bash counts e-acute, two bytes, as one character and warns of nothing.
# With none, the rows below would pass whatever the guard does, so the premise
# fails instead of the rows being skipped.
H174_LC=""; _tried=""
for _l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
  _n="$(LC_ALL="$_l" bash -c 'v=$'\''\303\251'\''; printf %s "${#v}"' 2>&1)"
  [ "$_n" = 1 ] && { H174_LC="$_l"; break; }
  _tried="$_tried $_l"
done
assert_eq "HARNESS-174 R-1 premise: this host has a UTF-8 locale in which bash counts characters" \
  "found" "$([ -n "$H174_LC" ] && printf found || printf 'none of:%s' "$_tried")"
printf 'LC_ALL=%q exec bash %q\n' "$H174_LC" "$H162_LIVE" > "$H174_D/utf8.sh"
H174_E=$'\303\251\303\251\303\251\303\251\303\251\303\251\303\251\303\251\303\251\303\251\303\251\303\251\303\251'
H162_LIVE="$H174_D/utf8.sh" h174_row R-1 "echo \"$H174_E\"; cd docs; touch a.ts" allowed
H162_LIVE="$H174_D/utf8.sh" h174_row R-1 "echo \"$H174_E\"; cd docs; touch a.ts; cd ../src; touch b.ts" 'denied on src/b.ts'

describe "HARNESS-174 R-2: a command in several pieces is logged as a write with no target only when it is a write"

# The guard marks each piece with a write of its own. Here no target is left to
# judge, so the marks must not be what makes the command a write.
h174_row R-2 'cd docs; echo trm; cd ..' allowed
h174_ask 'cd docs; rm -rf; cd ..'
assert_eq "HARNESS-174 R-2: cd docs; rm -rf; cd ..: allowed, and the log is the one no-candidate line" \
  "exit 0
stdout []
stderr [], log [declined T-1 in RED: no-candidate write command: cd docs; rm -rf; cd ..
]" "$(h162_said), log [$h_log]"

describe "HARNESS-174 AC-6: the session id is read from the first 4096 characters of the input"

set_phase "$H174_A" ""
# h174_run <input file>   One run on that file, no story active, with a queue
# directory of its own. h_left is every file it left there, by name; h_cpu the
# CPU it used, user plus system, in milliseconds. The same shape every time:
# one bash, a file on stdin, nothing else inside `time`.
h174_run() {
  local TIMEFORMAT='%U %S' t
  rm -rf "${H174_D:?}/q"; mkdir -p "$H174_D/q"
  t="$( { time HARNESS_RUN_QUEUE_DIR="$H174_D/q" CLAUDE_PROJECT_DIR="$H174_A" \
      bash "$H162_LIVE" < "$1" > "$H174_D/run.out" 2> "$H174_D/run.err"; } 2>&1 )"
  h_cpu="$(awk '{ printf "%d", ($1 + $2) * 1000 + 0.5 }' <<< "$t")"
  h_left="$( find "$H174_D/q" -type f )"; h_left="${h_left//"$H174_D/q/"/}"
}
# h174_as <n>   n letters a.
h174_as() { printf "%0${1}d" 0 | tr 0 a; }
{ printf '%s' '{"session_id":"h174-big","cwd":"/x","tool_name":"Write","tool_input":{"file_path":"docs/a.md","content":"'
  h174_as 524288; printf '"}}'; } > "$H174_D/W"
sed 's/"tool_input"/"tool_inpux"/' "$H174_D/W" > "$H174_D/N"
h174_run "$H174_D/N"; _ncpu=$h_cpu; _nleft=$h_left
h174_run "$H174_D/W"; _wcpu=$h_cpu
_said="at most 3 times"
[ "$_ncpu" -le $((3 * _wcpu)) ] || _said="more than 3 times: $_ncpu ms without the key, $_wcpu ms with it"
assert_eq "HARNESS-174 AC-6: 512 KB with no tool_input key costs at most 3 times the CPU of the same bytes with it" \
  "at most 3 times" "$_said"
assert_eq "HARNESS-174 AC-6: and each of the two runs leaves its stamp" \
  "guard-alive/h174-big, guard-alive/h174-big" "$_nleft, $h_left"

# h174_head <n> <id>   An input whose id's CLOSING quote is character n, a
# field of letters a in front of it.
h174_head() {
  printf '{"pad":"%s","session_id":"%s","tool_name":"Write","tool_input":{"file_path":"docs/a.md","content":"x"}}' \
    "$(h174_as $(($1 - 8 - 16 - ${#2} - 1)))" "$2"
}
printf '{"pad":"%s","session_id":"h174-late","tool_name":"Write","tool_input":{"file_path":"docs/a.md","content":"x"}}' \
  "$(h174_as 4096)" > "$H174_D/late"
h174_run "$H174_D/late"
assert_eq "HARNESS-174 AC-6: an id after a field of 4096 characters leaves no stamp" "" "$h_left"
h174_head 4097 h174-cut > "$H174_D/cut"
h174_run "$H174_D/cut"
assert_eq "HARNESS-174 AC-6: an id whose closing quote is character 4097 leaves no file of any name" "" "$h_left"
h174_head 4096 h174-fits > "$H174_D/fits"
h174_run "$H174_D/fits"
assert_eq "HARNESS-174 AC-6 control: an id whose closing quote is character 4096 leaves its stamp" \
  "guard-alive/h174-fits" "$h_left"

# ---------------------------------------------------------------------------
# HARNESS-182. The guard asked only whether paths.conf is there. An empty or
# cut-short one lost its `test` rules, a test file was then `source`, and in
# GREEN it could be written with nothing said. A damaged file is refused in
# HARNESS-162's words, so its helpers judge every case here.
#
# Whole means at least one `test` rule and the rule `docs | **/*.md`, which the
# shipped file has last. Every file below is made from the shipped one by what
# its lines say, never by number, and only the fixtures' copies are written.
# These cases hold with HARNESS_GUARD_NO_FASTPATH=1 too: guard-equiv runs them so.
H182_A="$(make_fixture)"
trap 'rm -rf "$FIX" $H031_FIXES $H035_FIXES "${H162_A:?}" "${H162_D:?}" "${H163_A:?}" "${H174_A:?}" "${H182_A:?}"' EXIT
H182_D="$H162_D/h182"; H182_B="$H182_D/b-tree"; mkdir -p "$H182_D/f"
printf '.claude/state/*\n' >> "$H182_A/.gitignore"
git -C "$H182_A" add -A >/dev/null 2>&1
git -C "$H182_A" -c user.email=t@t -c user.name=t commit -qm fixture >/dev/null 2>&1
git -C "$H182_A" worktree add -q -b story/T-B "$H182_B" HEAD >/dev/null 2>&1
mkdir -p "$H182_B/.claude/state"
H182_LAST='docs | **/*.md'

# h182_utf16 <file>   The file as UTF-16 with its byte order mark, which is what
# `>` writes in Windows PowerShell 5.1: every character with a NUL after it.
h182_utf16() {
  printf "$(od -An -v -tu1 "$1" | awk 'BEGIN { printf "\\377\\376" }
    { for (i = 1; i <= NF; i++) printf "\\%03o\\000", $i }')"
}
# The files, in $H182_D/f. A project that takes this suite may hold the rule
# higher up in its own paths.conf; `shipped` is then that file with it moved last.
(
  cd "$H182_D/f" || exit 1
  tr -d '\r' < "$H182_A/$H162_PC" > shipped
  if [ "$(awk '!/^[ \t]*(#|$)/ { l = $0 } END { print l }' shipped)" != "$H182_LAST" ]; then
    { grep -vxF "$H182_LAST" shipped; printf '%s\n' "$H182_LAST"; } > moved; mv moved shipped
  fi
  : > zero
  head -c 300 shipped > first300
  printf 'not a rules file\n# test | **/tests/**\n# %s\n' "$H182_LAST" > norule
  awk '/^[ \t]*test[ \t]*\|/ { exit } { print }' shipped > beforetest
  awk '{ print } /^[ \t]*test[ \t]*\|/ && ++n == 2 { exit }' shipped > aftersecond
  awk '{ l[NR] = $0 } !/^[ \t]*(#|$)/ { n = NR }
    END { for (i = 1; i < n; i++) print l[i]; printf "%s", l[n] }' shipped > ends
  _t="$(cat ends)"; printf '%s' "${_t%?}" > insidelast
  awk '!/^[ \t]*test[ \t]*\|/' shipped > notest
  awk -v r="$H182_LAST" '$0 == r { print r "x"; next } { print }' shipped > longer
  h182_utf16 shipped > utf16
  crlf_copy shipped crlf
  { cat shipped; printf 'config | foo.cfg\n'; } > appended
  awk -v r="$H182_LAST" '$0 == r { print "docs|**/*.md"; next } { print }' shipped > spelled
  awk -v r="$H182_LAST" '$0 == r { next } /^[ \t]*test[ \t]*\|/ && !d { print r; d = 1 } { print }' shipped > above
)
# h182_facts <name>   What that file holds, read by a parser of the test's own:
# its `test` rules, where the catch-all stands, and what its bytes are like.
h182_facts() {
  local f="$H182_D/f/$1" all
  all="$(grep -cE '^[ \t]*test[ \t]*\|' "$H182_D/f/shipped")"
  printf '%s: %s' "$1" "$(LC_ALL=C awk -F'|' -v all="$all" '
    { sub(/\r$/, "") } /^[ \t]*(#|$)/ || NF < 2 { next }
    { k = $1; g = $2; gsub(/[ \t]/, "", k); gsub(/[ \t]/, "", g); if (k !~ /^[a-z]+$/) next; n++; last = 0 }
    k == "test" { t++ } k == "docs" && g == "**/*.md" { d = 1; last = 1 }
    END { if (!n) { print "no rule"; exit }
      printf "%s test rules, catch-all %s", (t == all ? "all" : t + 0), (!d ? "gone" : last ? "last" : "not last") }' "$f")"
  [ "$(tr -d '\000' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', NULs'
  [ "$(tr -d '\r' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', CRs'
  case "$1" in
    zero|first300) printf ', %d bytes' "$(wc -c < "$f")" ;;
    longer) printf ', last rule [%s]' "$(awk '!/^[ \t]*(#|$)/ { l = $0 } END { print l }' "$f")" ;;
    ends|insidelast) printf ', ends in [%s]' "$(awk '{ l = $0 } END { print l }' "$f")"
      [ -z "$(tail -c 1 "$f")" ] || printf ' and no newline' ;;
  esac
  printf '\n'
}
# h182_put <tree> <name>   That tree's paths.conf is that file.
h182_put() { cp "$H182_D/f/$2" "$1/$H162_PC"; }
H182_T="$(h162_write tests/a.test.ts)"
H182_R="$(h162_bash 'echo x > tests/a.test.ts')"
H182_S="$(h162_write src/a.ts)"

describe "HARNESS-182 premise: the damaged files lack a rule the guard needs, and the whole ones do not"
assert_eq "HARNESS-182 AC-1 premise: what each damaged file holds" "zero: no rule, 0 bytes
first300: no rule, 300 bytes
norule: no rule
beforetest: 0 test rules, catch-all gone
aftersecond: 2 test rules, catch-all gone
insidelast: all test rules, catch-all gone, ends in [docs | **/*.m] and no newline
notest: 0 test rules, catch-all last
longer: all test rules, catch-all gone, last rule [docs | **/*.mdx]
utf16: no rule, NULs" "$(for _n in zero first300 norule beforetest aftersecond insidelast notest longer utf16; do h182_facts "$_n"; done)"
assert_eq "HARNESS-182 AC-2 premise: what each whole file holds" "shipped: all test rules, catch-all last
crlf: all test rules, catch-all last, CRs
ends: all test rules, catch-all last, ends in [docs | **/*.md] and no newline
appended: all test rules, catch-all not last
spelled: all test rules, catch-all last
above: all test rules, catch-all not last" "$(for _n in shipped crlf ends appended spelled above; do h182_facts "$_n"; done)"

describe "HARNESS-182 AC-1: with a story in GREEN and a damaged paths.conf, a write to a test is refused"

h035_state "$H182_A" T-A GREEN
while IFS='|' read -r _n _what; do
  h182_put "$H182_A" "$_n"
  h162_run "$H162_LIVE" "$H182_A" "$H182_T"
  h162_refused "HARNESS-182 AC-1: $_what: a Write to tests/a.test.ts is refused, naming the file" "$H162_PC"
  h162_run "$H162_LIVE" "$H182_A" "$H182_R"
  h162_refused "HARNESS-182 AC-1: $_what: a Bash redirect to tests/a.test.ts is refused, naming the file" "$H162_PC"
done <<'EOF_KINDS'
zero|zero bytes
first300|the first 300 bytes
norule|text that holds no rule
beforetest|cut just before the first test rule
aftersecond|cut after the second test rule
insidelast|cut inside the last rule
notest|without its test rules
longer|with a longer glob in the last rule, docs | **/*.mdx
utf16|as UTF-16
EOF_KINDS
h182_put "$H182_A" zero
h162_run "$H162_LIVE" "$H182_A" "$H182_S"
h162_refused "HARNESS-182 AC-1: zero bytes: a Write to src/a.ts, legal in GREEN, is refused too" "$H162_PC"

describe "HARNESS-182 AC-2 control: with a whole paths.conf the same writes are judged as before"

while IFS='|' read -r _n _what; do
  h182_put "$H182_A" "$_n"
  h162_run "$H162_LIVE" "$H182_A" "$H182_T"
  h162_denied "HARNESS-182 AC-2: $_what: a Write to tests/a.test.ts is denied by the story" T-A tests/a.test.ts
  h162_run "$H162_LIVE" "$H182_A" "$H182_R"
  h162_denied "HARNESS-182 AC-2: $_what: a Bash redirect to tests/a.test.ts is denied by the story" T-A tests/a.test.ts
  h162_run "$H162_LIVE" "$H182_A" "$H182_S"
  h162_silent "HARNESS-182 AC-2: $_what: a Write to src/a.ts goes ahead, saying nothing"
done <<'EOF_KINDS'
shipped|the shipped file
crlf|the shipped file with CRLF endings
ends|cut right after the last character of the last rule
appended|with a rule appended below the last one
spelled|with the last rule spelled without spaces
above|with the last rule standing above the test rules
EOF_KINDS

describe "HARNESS-182 AC-3 control: a zero-byte paths.conf refuses nothing that was not a write it had to judge"

# Every case with the fast path on, then off. The switch may be set already.
_nofast="${HARNESS_GUARD_NO_FASTPATH-}"
h182_put "$H182_A" zero
for _v in "" 1; do
  if [ -z "$_v" ]; then unset HARNESS_GUARD_NO_FASTPATH; _how="NO_FASTPATH unset"
  else export HARNESS_GUARD_NO_FASTPATH=1; _how="NO_FASTPATH=1"; fi
  h035_state "$H182_A" T-A ""; h035_state "$H182_B" T-B ""
  h162_run "$H162_LIVE" "$H182_A" "$H182_T"
  h162_silent "HARNESS-182 AC-3: $_how: no story active in any worktree: a Write to tests/a.test.ts goes ahead"
  # Without a story in B the guard leaves before it looks at paths.conf at all.
  h035_state "$H182_B" T-B GREEN
  h162_run "$H162_LIVE" "$H182_A" "$H182_T"
  h162_silent "HARNESS-182 AC-3: $_how: this tree idle, a story active in another worktree: the same Write goes ahead"
  h035_state "$H182_B" T-B ""; h035_state "$H182_A" T-A GREEN
  h162_run "$H162_LIVE" "$H182_A" "$(h162_bash 'git status')"
  h162_silent "HARNESS-182 AC-3: $_how: a story in GREEN here: a Bash git status goes ahead"
  h162_run "$H162_LIVE" "$H182_A" "$(h162_bash "git checkout -- $H162_PC")"
  h162_silent "HARNESS-182 AC-3: $_how: a story in GREEN here: the git checkout that restores the file goes ahead"
  # The command doctor and the README give: from HEAD, so a staged damaged copy is restored too.
  h162_run "$H162_LIVE" "$H182_A" "$(h162_bash "git checkout HEAD -- $H162_PC")"
  h162_silent "HARNESS-183 AC-5: $_how: a story in GREEN here: the git checkout from HEAD that restores the file goes ahead"
  h162_run "$H162_LIVE" "$H182_A" "$(h162_write "$H182_D/outside.txt")"
  h162_silent "HARNESS-182 AC-3: $_how: a story in GREEN here: a Write outside the repository goes ahead"
done
if [ -n "$_nofast" ]; then export HARNESS_GUARD_NO_FASTPATH="$_nofast"; else unset HARNESS_GUARD_NO_FASTPATH; fi

describe "HARNESS-182 AC-4: a write into another worktree is judged by that worktree's paths.conf"

# This tree is whole and in GREEN for the first two, so the guard does not leave
# early on an idle tree, and B's story is all that differs between them.
H182_BT="$(h162_write "$H182_B/tests/a.test.ts")"
h182_put "$H182_A" shipped; h182_put "$H182_B" zero
h035_state "$H182_B" T-B GREEN
h162_run "$H162_LIVE" "$H182_A" "$H182_BT"
h162_refused "HARNESS-182 AC-4: B in GREEN with a zero-byte paths.conf: a Write to B's test is refused, naming B's file" "$H182_B/$H162_PC"
h035_state "$H182_B" T-B ""
h162_run "$H162_LIVE" "$H182_A" "$H182_BT"
h162_silent "HARNESS-182 AC-4 control: B idle with a zero-byte paths.conf: the same Write goes ahead"
h182_put "$H182_A" zero; h182_put "$H182_B" shipped
h035_state "$H182_A" T-A ""; h035_state "$H182_B" T-B GREEN
h162_run "$H162_LIVE" "$H182_A" "$H182_BT"
h162_denied "HARNESS-182 AC-4 control: B's file whole, this tree idle with a zero-byte one: B's story denies the Write" T-B tests/a.test.ts

summary "phase-guard"
