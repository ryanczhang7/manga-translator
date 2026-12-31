#!/usr/bin/env bash
# Tests for scripts/check-grep-count.sh - WORLD-088, filed by
# a consuming project and built here so it arrives downstream vendored.
#
# THE DEFECT. `grep -c` prints `0` AND exits 1 when nothing matches, so a `||`
# fallback that PRINTS fires on exactly the case it was written for and appends
# a second value to output the command already produced:
#
#     doc_count() { grep -c "$@" "$DOC" 2>/dev/null || printf '0'; }
#     no-match -> "0\n0"   which equals neither `0` nor any count
#
# It reached GREEN inside WORLD-084's own suite and cost a return to RED: the
# control assertions built on it could not pass in either direction, and it was
# invisible during RED because the document did not exist yet so the counting
# path never ran.
#
# `|| true` IS CORRECT AND MUST NOT BE FLAGGED - it discards the status without
# printing. Both live instances in this tree are that form. Telling the two
# apart is the whole guard; a rule that flags every `grep -c ... ||` is a rule
# against a correct idiom, and the first person to hit it deletes the guard.
#
# WHERE THE PROBES LIVE. In a throwaway fixture, not in this tree, for the
# reason check-sigpipe.sh's suite gives: a probe here would be found by the
# guard's own real-tree scan and the tree could never come out clean.
#
# HOUSE RULE, inherited: no assertion in this file may read the status of a
# pipeline into an early-exit reader. Counting is awk over a here-string.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

GUARD_REL="scripts/check-grep-count.sh"
GUARD="$REPO_ROOT/$GUARD_REL"

# --- instruments -------------------------------------------------------------
# awk over a here-string: one process, no pipe, nothing to kill with SIGPIPE.
count_prefix() { # <haystack> <literal prefix>
  awk 'BEGIN { p = ARGV[1]; ARGV[1] = "" } index($0, p) == 1 { n++ } END { print n + 0 }' \
    "$2" <<<"$1"
}

# lines_for <haystack> <file>  -> the line numbers reported for <file>, in order.
lines_for() {
  awk 'BEGIN { p = ARGV[1] ":"; ARGV[1] = "" }
       index($0, p) == 1 { s = substr($0, length(p) + 1)
                           sub(/:.*$/, "", s)
                           out = out (out == "" ? "" : " ") s }
       END { print out }' "$2" <<<"$1"
}

run_guard() { # <root> [pathspec...]
  local root="$1"; shift
  GUARD_OUT="$( cd "$root" && bash "$root/$GUARD_REL" "$@" 2>&1 )"
  GUARD_RC=$?
}

assert_flagged() { # <label> <file> <expected line numbers>
  assert_eq "$1" "$3" "$(lines_for "$GUARD_OUT" "$2")"
}

# ---------------------------------------------------------------------------
describe "AC-2: the mechanism, reproduced end to end"

# A guard for a defect nobody has reproduced is a guard for a rumour. This runs
# the real construct against real input and shows the actual failure - a value
# that equals neither the count nor zero - rather than matching a shape.
AC2="$(make_project_fixture)"
printf 'alpha\nbeta\nalpha\n' > "$AC2/doc.txt"

bad_count()  { grep -c "$1" "$AC2/doc.txt" 2>/dev/null || printf '0'; }   # grep-count-ok: this IS the defect, on purpose, and the guard reports it when the marker is removed
good_count() { grep -c "$1" "$AC2/doc.txt" 2>/dev/null || true; }

assert_eq "AC-2: grep -c with a MATCH gives the count" "2" "$(bad_count alpha)"

# The load-bearing one. On a no-match the fallback fires and appends, so the
# value is two lines. Compared as a string it equals neither "0" nor any count.
n="$(bad_count zzz)"
assert_eq "AC-2: and on a no-match it returns TWO values, not zero" \
  "2 lines" "$(awk 'END { print NR " lines" }' <<<"$n")"
assert_eq "AC-2: so the comparison the caller writes cannot succeed" \
  "not equal" "$([ "$n" = "0" ] && printf 'equal' || printf 'not equal')"

# The correct idiom, same input, same path - so the difference is the fallback
# and nothing else.
assert_eq "AC-2 control: || true returns a bare 0 on the same no-match" \
  "0" "$(good_count zzz)"
assert_eq "AC-2 control: and still the count on a match" "2" "$(good_count alpha)"

# ---------------------------------------------------------------------------
describe "AC-1: a printing fallback is reported; a silent one is not"

FIX="$(make_project_fixture)"
mkdir -p "$FIX/scripts/probes"

# Line numbers below are load-bearing: every assertion names them.
cat > "$FIX/scripts/probes/p_forms.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
# REPORTED: 4-9. Every printing spelling.
a=$(grep -c "x" f 2>/dev/null || printf '0')
b=$(grep -cE "y" f || echo 0)
c=$(grep --count "z" f || printf '%s' 0)
d() { grep -c "$1" "$DOC" 2>/dev/null || printf '0'; }
e=$(grep -c "q" f || cat /dev/null)
g=$(grep -c "w" f || 0)
# NOT REPORTED: 11-16. Silent fallbacks, no fallback, and not a counting grep.
h=$(grep -c "x" f 2>/dev/null || true)
i=$(grep -cE "y" f || :)
j=$(grep -c "z" f)
k=$(wc -l f || printf '0')
m=$(grep -q "x" f || printf '0')
n=$(grep -m1 "x" f || printf '0')
# NOT REPORTED: 18. Quoted prose is data, not syntax.
echo "never write: grep -c p f || printf 0"
SH
run_guard "$FIX" scripts/probes

assert_flagged "AC-1: every printing fallback is reported, and nothing else" \
  "scripts/probes/p_forms.sh" "4 5 6 7 8 9"

assert_eq "AC-1: and it exits non-zero on a finding" "1" "$GUARD_RC"

# The census, so none of the above can be satisfied by the file going unscanned.
assert_eq "AC-1: the summary names the exact census" \
  "1" "$(count_prefix "$GUARD_OUT" \
        'check-grep-count: scanned 1 shell file(s), 6 finding(s)')"

# ---------------------------------------------------------------------------
describe "the two shapes that were MISSED first time round"

# Both were found by AC-4's mutation rather than by review, and both are the
# commonest spellings in this tree. Neither is hypothetical.
cat > "$FIX/scripts/probes/p_missed.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
# 6: the substitution is WRAPPED IN DOUBLE QUOTES. mask_shell_quotes masks the
# whole interior of a `"$( ... )"` on purpose - for the phase lock the text in
# there is data - so the `||` arrived as \001\001 and the rule never saw it.
acs="$(grep -cE '^AC-' "$file" 2>/dev/null || printf '0')"
# 11: AFTER A HERE-STRING. `<<<` was read as a heredoc opener, so every line
# below it was masked as heredoc body and the guard was blind to the rest of
# the file. scripts/plan.sh uses `<<<` at line 108.
x=$(awk '{ print }' <<< "$data")
y=$(grep -c "p" f || printf '0')
SH
run_guard "$FIX" scripts/probes/p_missed.sh

assert_flagged "both the double-quoted substitution and the line after a here-string are reported" \
  "scripts/probes/p_missed.sh" "6 11"

# The control for the unwrap: a `"$(` inside SINGLE quotes is prose, and the
# unwrap must not expose it. Blanking a `"` cannot open or close a single-quoted
# span, which is what makes the unwrap safe rather than lucky.
cat > "$FIX/scripts/probes/n_prose.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
echo 'never write: n="$(grep -c p f || printf 0)"'
z=$(grep -c "p" f || true)
SH
run_guard "$FIX" scripts/probes/n_prose.sh
assert_flagged "a quoted substitution inside single quotes is prose, not code" \
  "scripts/probes/n_prose.sh" ""


# ---------------------------------------------------------------------------
describe "a counting grep on the RIGHT of a pipe"

# THE BLIND SPOT, reported by a consuming project against release 37 with this
# corpus. The rule took the text back to the nearest `(`, `{`, `;` or `&` to
# find the command being judged - and NOT back to a `|`. So in
# `cat f | grep -c x || printf 0` the command it judged was `cat`, which is not
# a counting grep, and the line was silent.
#
# THE PROBE CORPUS IS THEIRS, and it is better than the one I wrote: each line
# differs from line 3 by exactly one thing, so a fix cannot be credited to the
# wrong variable. Line 5 uses `echo` rather than `printf`, so it is not the
# fallback word; line 9 carries a redirect, so it is not the redirect; line 7 is
# the function-body form.
#
# LINE 6 IS THE ONE WORTH READING TWICE. `|| true` is correctly silent - but
# before the fix it sat INSIDE the blind spot, so its silence was not evidence
# of the rule working. After the fix it is silent because the rule looked and
# approved, which is a different fact with the same appearance. That is why it
# is asserted alongside the others rather than trusted on its own.
#
# WHY IT MATTERS RATHER THAN BEING AN EDGE CASE: they wired this guard into CI,
# and all three `grep -c` uses in their tree are pipelines. A green run was
# evidence of nothing.
cat > "$FIX/scripts/probes/p_pipe.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
a=$(grep -c foo bar || printf 0)
b=$(cat bar | grep -c foo || printf 0)
c=$(cat bar | grep -cE foo || echo 0)
d=$(cat bar | grep -c foo || true)
e() { cat bar | grep -c foo || printf 0; }
f=$(grep -c foo bar 2>/dev/null || printf 0)
g=$(cat bar | grep -c foo 2>/dev/null || printf 0)
SH
run_guard "$FIX" scripts/probes/p_pipe.sh

assert_flagged "a counting grep is judged wherever it sits in the pipeline" \
  "scripts/probes/p_pipe.sh" "3 4 5 7 8 9"

assert_eq "the census counts them all" \
  "1" "$(count_prefix "$GUARD_OUT" \
        'check-grep-count: scanned 1 shell file(s), 6 finding(s)')"

# A quoted `|` is still data, so the producer on the left must be real syntax
# before the rule looks past it.
cat > "$FIX/scripts/probes/n_pipeprose.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
echo 'never write: cat f | grep -c x || printf 0'
h=$(cat f | grep -c x || true)
SH
run_guard "$FIX" scripts/probes/n_pipeprose.sh
assert_flagged "a pipeline inside quotes is prose, and || true beside it is silent" \
  "scripts/probes/n_pipeprose.sh" ""
# ---------------------------------------------------------------------------
describe "AC-6: the escape hatch, and the reason it must carry"

cat > "$FIX/scripts/probes/m_marker.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
a=$(grep -c "x" f || printf '0')   # grep-count-ok: measured, the caller splits on newline
b=$(grep -c "y" f || printf '0')   # grep-count-ok:
c=$(grep -c "z" f || printf '0')   # grep-count-ok
d=$(grep -c "w" f || printf '0')
SH
run_guard "$FIX" scripts/probes/m_marker.sh
assert_flagged "a marker with a reason suppresses; one without a reason does not; and the unmarked line is still reported" \
  "scripts/probes/m_marker.sh" "4 5 6"

# ---------------------------------------------------------------------------
describe "AC-3: the population comes from classify.sh"

# An uncommitted file is still scanned - classify enumerates through git, so a
# file written five minutes ago and never added is still returned.
cat > "$FIX/scripts/probes/u_untracked.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
q=$(grep -c "x" f || printf '0')
SH
run_guard "$FIX" scripts/probes
assert_eq "AC-3: an uncommitted file is still scanned" \
  "1" "$(count_prefix "$GUARD_OUT" "scripts/probes/u_untracked.sh:3:")"

# And the guard asks classify rather than walking the tree itself. The control
# replaces classify.sh with a stub that emits ONE path: a guard doing its own
# walk is unaffected by that and still reports every probe above.
STUB="$(make_project_fixture)"
mkdir -p "$STUB/scripts/probes"
cp "$FIX/scripts/probes/p_forms.sh" "$STUB/scripts/probes/"
cp "$FIX/scripts/probes/u_untracked.sh" "$STUB/scripts/probes/"
cat > "$STUB/scripts/classify.sh" <<'SH'
#!/usr/bin/env bash
printf 'scripts/probes/u_untracked.sh\n'
SH
run_guard "$STUB" scripts/probes
assert_eq "AC-3: the guard scans exactly what classify.sh returns, not its own walk" \
  "1" "$(count_prefix "$GUARD_OUT" 'check-grep-count: scanned 1 shell file(s), 1 finding(s)')"
rm -rf "$STUB"

# ---------------------------------------------------------------------------
describe "AC-4/AC-5: the real tree, and the guard blocking a PR"

# THE REAL TREE IS CLEAN, asserted here rather than only in CI, because AC-5
# requires a finding to fail `bash scripts/selftest.sh`. Without this assertion
# the suite would pass while the tree carried the defect and only the CI step
# would notice - and the CI step is the one a consuming project has to add by
# hand, since .github/workflows is project-owned.
run_guard "$REPO_ROOT"
assert_eq "AC-4: the real tree has no printing fallback" \
  "1" "$(count_prefix "$GUARD_OUT" 'check-grep-count: scanned ')"
# HARNESS-073 made this the ONLY place CI learns of a finding - the workflow's
# own guard step is gone - so its failure has to say WHERE, as the step did.
# The detail is the guard's output minus its census line: every finding line,
# `<path>:<line>: ...`, verbatim. Still exactly one _ok or one _bad.
REAL_FINDINGS="$(awk 'index($0, "check-grep-count: scanned ") == 1 {
                i = index($0, "file(s), "); if (i == 0) next
                print substr($0, i + 9) + 0; exit }' <<<"$GUARD_OUT")"
if [ "$REAL_FINDINGS" = "0" ]; then
  _ok "AC-4: and the finding count in that census is zero"
else
  _bad "AC-4: and the finding count in that census is zero" \
    "expected: 0 findings
actual:   ${REAL_FINDINGS:-<no census line>}
$(awk 'index($0, "check-grep-count: scanned ") != 1' <<<"$GUARD_OUT")"
fi
assert_eq "AC-4: so it exits 0 against this tree" "0" "$GUARD_RC"

# The correct idiom is LIVE here, so the clean result above is not the vacuous
# kind: there are lines of this shape for the rule to get wrong.
assert_eq "AC-4: and the tree does carry || true instances for the rule to judge" \
  "2" "$(awk 'index($0, "|| true") > 0 && index($0, "grep -c") > 0 { n++ } END { print n + 0 }' \
        "$REPO_ROOT/scripts/plan.sh" "$REPO_ROOT/scripts/check-boundaries.sh")"

# ---------------------------------------------------------------------------
describe "HARNESS-060: a quoted paren inside a quoted substitution does not blind the guard"

# F2 of audit harness-mutants-2026-10-15. Inside `"$( ... )"` the masker
# counted parens without regard to quoting, so `x="$(f '(a')"` left it inside
# the substitution for the rest of the file: every `||` below arrived masked
# and the guard saw prose. On the real tree, gates.test.sh:1812 is such a line,
# and a printing fallback mutated into line 1894 of that file was not reported.
# The three openers are the three ways a paren that does not count can sit
# inside the substitution: a single-quoted span, a double-quoted span, an
# escape. Each file is EXACTLY the criterion's two lines.
G60="$(make_project_fixture)"
mkdir -p "$G60/scripts/h60" "$G60/scripts/h60c" "$G60/scripts/h60p" "$G60/scripts/h60k"
H060_SQ="x=\"\$(f '(a')\""
H060_DQ='x="$(f "(a")"'
H060_BS='x="$(f \()"'
for _o in SQ DQ BS; do
  _v="H060_$_o"
  printf '%s\n' "${!_v}" 'y=$(grep -c x f || printf 0)' > "$G60/scripts/h60/a1_$_o.sh"
  # AC-1's control, exactly as the criterion states it: `|| true` on line 2.
  printf '%s\n' "${!_v}" 'y=$(grep -c x f || true)' > "$G60/scripts/h60c/c1_$_o.sh"
  # The same control with a printing fallback BELOW it, so "line 2 is not
  # reported" cannot be satisfied by the guard being blind past line 1, which
  # is exactly how it is silent today.
  printf '%s\n' "${!_v}" 'y=$(grep -c x f || true)' 'z=$(grep -c x f || printf 0)' \
    > "$G60/scripts/h60c/s1_$_o.sh"
  # AC-5: quoted prose after the opener is still data. Line 3 carries a
  # separator before a counting grep, so it is reported if the quotes stop
  # masking; line 2 is the criterion's own prose line; line 5 is the positive
  # that proves the guard is looking.
  printf '%s\n' "${!_v}" 'echo "a || printf 0"' 'echo "a; grep -c x f || printf 0"' \
    "echo 'b; grep -c x f || printf 0'" 'z=$(grep -c x f || printf 0)' \
    > "$G60/scripts/h60p/p5_$_o.sh"
done

for _o in SQ DQ BS; do
  run_guard "$G60" "scripts/h60/a1_$_o.sh"
  assert_flagged "HARNESS-060 AC-1: after the $_o opener, a printing fallback on line 2 is reported" \
    "scripts/h60/a1_$_o.sh" "2"
  run_guard "$G60" "scripts/h60c/c1_$_o.sh"
  assert_flagged "HARNESS-060 AC-1 control: after the $_o opener, || true on line 2 is not reported" \
    "scripts/h60c/c1_$_o.sh" ""
  run_guard "$G60" "scripts/h60c/s1_$_o.sh"
  assert_flagged "HARNESS-060 AC-1 control: after the $_o opener, || true is silent and the printing fallback below it is not" \
    "scripts/h60c/s1_$_o.sh" "3"
  run_guard "$G60" "scripts/h60p/p5_$_o.sh"
  assert_flagged "HARNESS-060 AC-5: after the $_o opener, quoted || prose is not reported and the real fallback after it is" \
    "scripts/h60p/p5_$_o.sh" "5"
done

# The census over all three AC-1 files, so a per-file assertion cannot be
# satisfied by the file going unscanned.
run_guard "$G60" scripts/h60
assert_eq "HARNESS-060 AC-1: the census names three files and three findings" \
  "1" "$(count_prefix "$GUARD_OUT" 'check-grep-count: scanned 3 shell file(s), 3 finding(s)')"
assert_eq "HARNESS-060 AC-1: and the guard exits non-zero on them" "1" "$GUARD_RC"

# Contract C-3, not an AC: the defect INSIDE a quoted substitution whose
# pattern holds a quoted paren. unwrap_quoted_subst counted that paren too, so
# it never found the closing `)` and left the wrapping quotes on - and the
# masker then blanks the interior wholesale (trap 2). Fixing the masker alone
# does not reach this line; the unwrap needs the same quote rule. Line 1 is the
# same defect with a balanced pattern, reported today, so a miss on line 2 is
# the paren and nothing else.
printf '%s\n' "m=\"\$(grep -c '(a)' f || printf 0)\"" "n=\"\$(grep -c '(a' f || printf 0)\"" \
  > "$G60/scripts/h60k/u3.sh"
run_guard "$G60" scripts/h60k/u3.sh
assert_flagged "HARNESS-060 C-3: a printing fallback inside a quoted substitution is reported even when its pattern holds a quoted paren" \
  "scripts/h60k/u3.sh" "1 2"

# F3. The END block folds a backslash-continued group into one logical line
# but then judged each physical line alone, so the `||` on line 2 had no
# `grep -c` to its left. Reported at the logical line, line 1.
printf '%s\n' 'y=$(grep -c x f \' '  || printf 0)' > "$G60/scripts/h60k/k4.sh"
run_guard "$G60" scripts/h60k/k4.sh
assert_flagged "HARNESS-060 AC-4: a printing fallback on a continuation line is reported at the logical line" \
  "scripts/h60k/k4.sh" "1"
printf '%s\n' 'y=$(grep -c x f \' '  || true)' > "$G60/scripts/h60k/n4.sh"
run_guard "$G60" scripts/h60k/n4.sh
assert_flagged "HARNESS-060 AC-4 control: || true on a continuation line is not reported" \
  "scripts/h60k/n4.sh" ""
# The control again, with a positive after it in the same file, so its silence
# is the rule approving rather than the file going unread.
printf '%s\n' 'y=$(grep -c x f \' '  || true)' 'z=$(grep -c x f || printf 0)' > "$G60/scripts/h60k/m4.sh"
run_guard "$G60" scripts/h60k/m4.sh
assert_flagged "HARNESS-060 AC-4 control: || true on a continuation is silent, the line after it is still judged" \
  "scripts/h60k/m4.sh" "3"
rm -rf "$G60"

# ---------------------------------------------------------------------------
# HARNESS-184. The guard asks classify.sh which files to read, and that answer
# comes from paths.conf. With the file's rules gone the list is short or empty,
# and the guard passed over it. A damaged file - no `test` rule, or not the rule
# `docs | **/*.md` - is now refused with exit 2, and so is a scan of 0 files with
# no argument given: the guard is itself a harness shell file.
#
# THE TREE holds the guard, classify.sh, lib.sh, paths.conf and one script with a
# finding. A make_project_fixture copies all of scripts/, and every whole-tree
# scan here would read all of it.
#
# EACH CONDITION DECIDES ALONE ONCE. `notest` still holds the docs rule and every
# `harness` rule; `insidelast` still holds every `harness` and `test` rule;
# `afterharness`, and `zero` with an argument, are not stopped by a count of 0;
# `noharness` is whole; and only the argument tells AC-3's folder from AC-2.
H184_G="check-grep-count"
H184_FOUND='scripts/probes/bad.sh:3: grep -c prints 0 AND exits 1 on no-match, so this printing fallback appends a second value; the caller gets "0\n0", which equals neither the count nor zero
check-grep-count: scanned 4 shell file(s), 1 finding(s)'
H184_NONE='check-grep-count: scanned 0 shell file(s), 0 finding(s)'
H184_PC=".claude/harness/paths.conf"
H184_LAST='docs | **/*.md'
H184_W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
H184_D="$H184_W/tree"; H184_F="$H184_W/files"
mkdir -p "$H184_D/.claude/harness" "$H184_D/.claude/hooks" "$H184_D/scripts/probes" "$H184_F"
cp "$REPO_ROOT/scripts/$H184_G.sh" "$REPO_ROOT/scripts/classify.sh" "$H184_D/scripts/"
cp "$REPO_ROOT/.claude/hooks/lib.sh" "$H184_D/.claude/hooks/"
cat > "$H184_D/scripts/probes/bad.sh" <<'SH'
#!/usr/bin/env bash
set -uo pipefail
y=$(grep -c x f || printf 0)
SH
git -C "$H184_D" init -q >/dev/null 2>&1
git -C "$H184_D" add -f . >/dev/null 2>&1

# The files, made from this repository's own by what its lines say, never by
# number. A project that takes this suite may hold the docs rule higher up;
# `shipped` is then its file with that rule moved last. UTF-16 is what `>` writes
# in Windows PowerShell 5.1: a mark, then a NUL after each byte.
(
  cd "$H184_F" || exit 1
  tr -d '\r' < "$REPO_ROOT/$H184_PC" \
    | awk '{ k = $0; gsub(/[ \t]/, "", k) } k != "docs|**/*.md"' > shipped
  printf '%s\n' "$H184_LAST" >> shipped
  : > zero
  awk '/^[ \t]*harness[ \t]*\|/ { exit } { print }' shipped > beforeharness
  awk '{ print } /^[ \t]*harness[ \t]*\|/ { exit }' shipped > afterharness
  printf "$(od -An -v -tu1 shipped | awk 'BEGIN { printf "\\377\\376" }
    { for (i = 1; i <= NF; i++) printf "\\%03o\\000", $i }')" > utf16
  awk '!/^[ \t]*test[ \t]*\|/' shipped > notest
  _t="$(cat shipped)"; printf '%s' "${_t%?}" > insidelast
  awk '!/^[ \t]*harness[ \t]*\|/' shipped > noharness
  crlf_copy shipped crlf
  awk -v r="$H184_LAST" '$0 == r { next } /^[ \t]*test[ \t]*\|/ && !d { print r; d = 1 } { print }' shipped > above
)
# h184_facts <name>...   What each file holds beside `shipped`, read by a parser
# of the test's own. Of the two files cut at a `harness` rule it does not say
# which `test` rules are left: that is the project's order, and decides nothing.
h184_facts() {
  local n f
  for n in "$@"; do
    f="$H184_F/$n"
    printf '%s: %s' "$n" "$(LC_ALL=C awk -F'|' -v n="$n" '
      function w(k) { return (!c[k] ? "no " : c[k] == a[k] ? "all " : "some ") k }
      FNR == 1 { part++ }
      { sub(/\r$/, "") } /^[ \t]*(#|$)/ || NF < 2 { next }
      { k = $1; g = $2; gsub(/[ \t]/, "", k); gsub(/[ \t]/, "", g); if (k !~ /^[a-z]+$/) next }
      part == 1 { a[k]++; next }
      { c[k]++; last = (k == "docs" && g == "**/*.md"); if (last) seen = 1 }
      END { printf "%s%s, docs rule %s", w("harness"), (n ~ /^(before|after)harness$/ ? "" : ", " w("test")),
              (!seen ? "gone" : last ? "last" : "not last") }' "$H184_F/shipped" "$f")"
    [ "$(LC_ALL=C tr -d '\000' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', NULs'
    [ "$(LC_ALL=C tr -d '\r' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', CRs'
    case "$n" in
      zero) printf ', %d bytes' "$(wc -c < "$f")" ;;
      insidelast) printf ', ends in [%s]' "$(awk '{ l = $0 } END { print l }' "$f")" ;;
    esac
    printf '\n'
  done
}
# h184_case <label> <file, or missing> <exit> <stdout> <stderr> [pathspec]
# One run of the guard with that file in place. Stdout and stderr apart and
# whole, line ends included; `<end>` stands after the last byte of each.
# H184_READ gains a name when the file was another one after the run.
# With H184_FROM set, the run starts in that folder, the guard by absolute path.
H184_READ=""
H184_FROM=""
h184_case() {
  local what="HARNESS-184 $1" n="$2" rc="$3" out="$4" err="$5" got
  shift 5
  rm -f "$H184_D/$H184_PC"
  [ "$n" = missing ] || cp "$H184_F/$n" "$H184_D/$H184_PC"
  ( cd "${H184_FROM:-$H184_D}" && bash "${H184_FROM:+$H184_D/}scripts/$H184_G.sh" "$@" ) > "$H184_W/out" 2> "$H184_W/err" < /dev/null
  got=$?
  assert_eq "$what: exits $rc" "$rc" "$got"
  assert_eq "$what: stdout, whole" "$out<end>" "$(cat "$H184_W/out"; printf '<end>')"
  assert_eq "$what: stderr, whole" "$err<end>" "$(cat "$H184_W/err"; printf '<end>')"
  if [ "$n" = missing ]; then [ ! -e "$H184_D/$H184_PC" ]
  else cmp -s "$H184_F/$n" "$H184_D/$H184_PC"; fi || H184_READ="$H184_READ$n "
}

describe "HARNESS-184 premise: what each made paths.conf holds"

assert_eq "HARNESS-184 premise: the damaged files, each short of the docs rule or of every test rule" \
  "zero: no harness, no test, docs rule gone, 0 bytes
beforeharness: no harness, docs rule gone
afterharness: some harness, docs rule gone
utf16: no harness, no test, docs rule gone, NULs
notest: all harness, no test, docs rule last
insidelast: all harness, all test, docs rule gone, ends in [docs | **/*.m]" \
  "$(h184_facts zero beforeharness afterharness utf16 notest insidelast)"
assert_eq "HARNESS-184 premise: the whole files" \
  "noharness: no harness, all test, docs rule last
shipped: all harness, all test, docs rule last
crlf: all harness, all test, docs rule last, CRs
above: all harness, all test, docs rule not last" \
  "$(h184_facts noharness shipped crlf above)"

describe "HARNESS-184 AC-1: with a damaged paths.conf the guard refuses to judge, and says why"

H184_WHY="$H184_G"': cannot judge: .claude/harness/paths.conf is missing, empty, cut short or unreadable: it must hold a `test` rule and the rule `docs | **/*.md`
'
while IFS='|' read -r _n _what; do
  h184_case "AC-1: $_what" "$_n" 2 "" "$H184_WHY"
done <<'EOF_KINDS'
missing|the file missing
zero|zero bytes
beforeharness|cut before the first harness rule
afterharness|cut after the first harness rule
utf16|as UTF-16
notest|without its test rules
insidelast|cut inside its last rule
EOF_KINDS
h184_case "AC-1: zero bytes, the script's folder as argument" zero 2 "" "$H184_WHY" scripts/probes
# The caller's folder holds a whole file under the same relative path, and the
# guard must judge by its own tree's. Read from there, it would answer "clean".
H184_FROM="$H184_W/elsewhere"
mkdir -p "$H184_FROM/${H184_PC%/*}"
cp "$H184_F/shipped" "$H184_FROM/$H184_PC"
h184_case "AC-1: cut after the first harness rule, started from a folder with a whole one" afterharness 2 "" "$H184_WHY"
H184_FROM=""

describe "HARNESS-184 AC-2: a whole paths.conf without any harness rule: a scan of nothing is refused"

h184_case "AC-2: no harness rule" noharness 2 "" \
  "$H184_G"': cannot judge: no harness shell file found, not even this script: look at the `harness` rules in .claude/harness/paths.conf, and at whether git can list this tree
'

describe "HARNESS-184 AC-3 control: with a whole paths.conf the guard answers as before"

while IFS='|' read -r _n _what; do
  h184_case "AC-3: $_what" "$_n" 1 "$H184_FOUND
" ""
done <<'EOF_KINDS'
shipped|the shipped file
crlf|the shipped file with CRLF endings
above|with the docs rule standing above the test rules
EOF_KINDS
h184_case "AC-3: a folder with no harness shell file as argument" shipped 0 "$H184_NONE
" "" .claude/harness

assert_eq "HARNESS-184 premise: in every run above the file on disk was the one the case names" "" "$H184_READ"
rm -rf "$H184_W"

# ---------------------------------------------------------------------------
# HARNESS-185 AC-6. Without lib.sh the guard ran on and died of an unbound
# variable with exit 1, which its header calls a finding. Now 2, with the reason.
# The folder holds only the guard and the lib.sh of the case. Bash prints a line
# of its own first, with a path in it, so only stderr's last line is compared.
describe "HARNESS-185 AC-6: without a lib.sh that loads the guard cannot judge, and says so"

H185_D="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
mkdir -p "$H185_D/scripts" "$H185_D/.claude/hooks"
cp "$REPO_ROOT/scripts/check-grep-count.sh" "$H185_D/scripts/"
h185_guard() { # <what>
  local got
  ( cd "$H185_D" && bash scripts/check-grep-count.sh ) > "$H185_D/out" 2> "$H185_D/err" < /dev/null
  got=$?
  assert_eq "HARNESS-185 AC-6: $1: exit 2, and nothing on stdout" "exit 2
<end>" "exit $got
$(cat "$H185_D/out"; printf '<end>')"
  assert_eq "HARNESS-185 AC-6: $1: the last line on stderr" \
    "check-grep-count: cannot judge: cannot load .claude/hooks/lib.sh" "$(awk '{ l = $0 } END { print l }' "$H185_D/err")"
}
h185_guard "lib.sh missing"
printf 'if then (\n' > "$H185_D/.claude/hooks/lib.sh"
assert_eq "HARNESS-185 premise: the second lib.sh is not valid bash" "refused" \
  "$(bash -n "$H185_D/.claude/hooks/lib.sh" 2>/dev/null && printf valid || printf refused)"
h185_guard "lib.sh not valid bash"
rm -rf "$H185_D"

rm -rf "$FIX" "$AC2"
summary "grep-count"
