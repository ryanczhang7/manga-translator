#!/usr/bin/env bash
# HARNESS-128 - the phase guard's fast path changes no verdict.
#
# The guard exits early on a Bash call whose raw text cannot hold a write
# (Contract C-3), and HARNESS_GUARD_NO_FASTPATH=1 turns that exit off (C-4).
# The guard fails open, so a fast path that exits on a command that DOES write
# is a write the lock never judged. This suite is the equivalence check:
#
#   AC-3  every payload, fixtures/guard/*.payload, judged by the REAL hook as
#         shipped and again with the switch on, gives the stdout and the
#         decline-log bytes recorded in fixtures/guard/verdicts.golden
#   AC-4  each of C-3's eight triggers has a payload holding it and no other,
#         which the hook denies; and the write parser's `isname` names are
#         exactly the seven the trigger list was derived from
#   AC-7  the hook started by bare name from inside .claude/hooks still finds
#         lib.sh, and denies with the same text as by full path
#   HARNESS-162 AC-3  the hook's exit status on every payload is 0 or 2
#   AC-6  .claude/tests/phase-guard.test.sh, unchanged, passes with the switch
#         on (run LAST: it is the whole guard suite, nested)
#
# A COST STORY, so much of this passes on arrival: AC-3, AC-6 and AC-7 are
# written against a guard that already gives the right answer, and are earned
# at GATES by the story's DV-1..DV-3. The process counts (AC-1, AC-2, AC-5)
# live in spawns.test.sh.
#
# THE GOLDEN WAS CAPTURED FROM THE UNCHANGED GUARD (C-5) with
#
#   H128_CAPTURE_GOLDEN=.claude/tests/fixtures/guard/verdicts.golden \
#     bash .claude/tests/guard-equiv.test.sh
#
# which judges every payload once, with HARNESS_GUARD_NO_FASTPATH=1 (the
# parser's own answer, never the fast path's), writes the records and exits.
# On the unchanged guard the switch did not exist, so records 01..67 are the
# same bytes either way; 68 was added in a return to RED (R-1) and captured
# this way, after the fast path existed, because the fast path is what it
# catches out.
# HARNESS-129 appended records 69..99 the same way, from the guard before its
# GREEN, records 01..68 byte-identical (its Contract C-4, as amended by RED),
# and added the @ROOT_*@ spellings judge() expands below.
# The story's handoff records the command and the golden's sha256. A payload's
# file name says the verdict C-5 expects (`deny-` or `allow-`); the golden
# disagreeing with a name is a finding, not a name to change.
#
# One record per payload, lengths in bytes, so that a missing trailing newline
# is a difference:
#
#   == <payload file name>
#   stdout <N>
#   <N bytes of the hook's stdout>
#   log <M>
#   <M bytes of .claude/state/phase-guard-declined.log>
#
# each byte block followed by one newline. The fixture root is written back as
# @ROOT@ in both blocks, as it is written in the payloads.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

GUARD_FIXTURES="$TESTS_DIR/fixtures/guard"
PAYLOADS="$GUARD_FIXTURES"
GOLDEN="$GUARD_FIXTURES/verdicts.golden"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t h128.XXXXXX)"
FIXTURES_MADE=""
trap 'rm -rf "$WORK" $FIXTURES_MADE' EXIT

BS="$(printf '\134')"

# slurp <file>   The file's bytes into _slurp, trailing newlines included
# (`$( )` would drop them). No payload holds a NUL byte.
slurp() { _slurp=""; IFS= read -r -d '' _slurp < "$1" || true; }

# root_forms <fixture>   Every spelling of the fixture root a hook output can
# carry: as mktemp spelled it, as Windows spells it (`pwd -W`, MSYS only), and
# the Windows spelling with JSON-escaped backslashes. Sets _roots, one per line,
# longest first so a short spelling never replaces part of a longer one.
root_forms() {
  local w=""
  w="$(cd "$1" && pwd -W 2>/dev/null)" || w=""
  _roots="$1"
  if [ -n "$w" ] && [ "$w" != "$1" ]; then
    _roots="$(json_str "${w//\//$BS}")
${w//\//$BS}
$w
$1"
  fi
}

# normalise <in> <out>   <in>'s bytes with every root spelling put back to @ROOT@.
normalise() {
  local r x
  slurp "$1"; x="$_slurp"
  while IFS= read -r r; do
    [ -n "$r" ] && x="${x//"$r"/@ROOT@}"
  done <<< "$_roots"
  printf '%s' "$x" > "$2"
}

# judge <fixture> <payload file> <prefix> [NAME=value ...]   One run of the
# REAL hook on one payload, @ROOT@ expanded to the fixture root (JSON-escaped),
# with the decline log emptied first. Writes <prefix>.out and <prefix>.log, both
# normalised. HARNESS_GUARD_NO_FASTPATH is removed from the inherited
# environment, so the shipped mode is the shipped mode even when this suite
# itself runs under the switch; a NAME=value puts it back.
#
# HARNESS-162: the hook's exit status goes to <prefix>.rc, and JUDGE_GUARD, set by
# that story's control alone, names another guard to run.
#
# HARNESS-129 adds five more spellings of the root, for to_rel's payloads
# (C-4, step 7), each expanded JSON-escaped like @ROOT@:
#
#   @ROOT_UPPER@  @ROOT_LOWER@   the root with A-Z / a-z folded (tr, ASCII only)
#   @ROOT_BS@     the root with every / spelled as a backslash
#   @ROOT_POSIX@  @ROOT_WIN@     the root's two drive spellings, /x/... and X:/...
#
# A drive spelling exists only when the root itself is spelled with a drive
# (`/c/Users/...` under Git Bash, whose TMPDIR is on a drive). Elsewhere - a
# Linux runner's /tmp/tmp.X - both drive placeholders expand to the root as
# mktemp spelled it, so the payload is the root's own spelling and its golden
# record, a denial on the relative path, is the same bytes on every host.
root_spellings() {
  local r="$1" d
  _r_upper="$(printf '%s' "$r" | tr 'a-z' 'A-Z')"
  _r_lower="$(printf '%s' "$r" | tr 'A-Z' 'a-z')"
  _r_bs="${r//\//$BS}"
  _r_posix="$r"; _r_win="$r"
  case "$r" in
    /[A-Za-z]/*) d="${r:1:1}"; _r_win="$(printf '%s' "$d" | tr 'a-z' 'A-Z'):/${r:3}" ;;
    [A-Za-z]:/*) d="${r:0:1}"; _r_posix="/$(printf '%s' "$d" | tr 'A-Z' 'a-z')/${r:3}" ;;
  esac
}

judge() {
  local fx="$1" pf="$2" pre="$3" log="$1/.claude/state/phase-guard-declined.log" x v
  shift 3
  slurp "$pf"
  x="$_slurp"
  case "$x" in
    *@ROOT_*)
      root_spellings "$fx"
      # Each replacement is QUOTED: bash 5.2 removes backslashes from an
      # unquoted replacement string, and @ROOT_BS@'s JSON-escaped value is
      # nothing but backslashes - unquoted, `\U`, `\r`, `\t` reached the hook
      # as escapes and the payload named a different path (measured).
      v="$(json_str "$_r_upper")"; x="${x//@ROOT_UPPER@/"$v"}"
      v="$(json_str "$_r_lower")"; x="${x//@ROOT_LOWER@/"$v"}"
      v="$(json_str "$_r_bs")";    x="${x//@ROOT_BS@/"$v"}"
      v="$(json_str "$_r_posix")"; x="${x//@ROOT_POSIX@/"$v"}"
      v="$(json_str "$_r_win")";   x="${x//@ROOT_WIN@/"$v"}" ;;
  esac
  printf '%s' "${x//@ROOT@/$(json_str "$fx")}" > "$pre.in"
  : > "$log"
  env -u HARNESS_GUARD_NO_FASTPATH "$@" CLAUDE_PROJECT_DIR="$fx" \
    bash "${JUDGE_GUARD:-$REPO_ROOT/.claude/hooks/phase-guard.sh}" < "$pre.in" > "$pre.raw" 2>/dev/null
  printf '%s\n' "$?" > "$pre.rc"
  root_forms "$fx"
  normalise "$pre.raw" "$pre.out"
  normalise "$log" "$pre.log"
}

# record <name> <prefix>   The golden's record for one judged payload.
record() {
  printf '== %s\nstdout %s\n' "$1" "$(wc -c < "$2.out" | tr -d ' ')"
  cat "$2.out"
  printf '\nlog %s\n' "$(wc -c < "$2.log" | tr -d ' ')"
  cat "$2.log"
  printf '\n'
}

# judge_all <fixture> <dir> [NAME=value ...]   Every payload, in glob order:
# one record file per payload under <dir>, named after it, and <dir>.all, the
# concatenation, which is the golden's shape.
judge_all() {
  local fx="$1" dir="$2" pf name
  shift 2
  mkdir -p "$dir"; : > "$dir.all"
  for pf in "$PAYLOADS"/*.payload; do
    [ -e "$pf" ] || continue
    name="${pf##*/}"
    judge "$fx" "$pf" "$dir/$name" "$@"
    record "$name" "$dir/$name" > "$dir/$name.rec"
    cat "$dir/$name.rec" >> "$dir.all"
  done
}

# split_golden <golden> <dir>   One file per record, named <payload>.rec, so
# each payload is compared on its own and a failure names it.
split_golden() {
  local line cur=""
  mkdir -p "$2"
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in "== "*) cur="$2/${line#== }.rec"; : > "$cur" ;; esac
    [ -n "$cur" ] && printf '%s\n' "$line" >> "$cur"
  done < "$1"
}

# golden_verdicts <golden>   `<name>\t<deny|allow>\t<decline-log lines>` per
# record. Line-based, which the format allows: the hook's stdout is at most one
# JSON line, a log line starts with `declined`, and neither starts `== `.
golden_verdicts() {
  awk '
    function flush() { if (name != "") print name "\t" (deny ? "deny" : "allow") "\t" logs + 0 }
    /^== /                { flush(); name = substr($0, 4); deny = 0; logs = 0; mode = ""; next }
    /^stdout [0-9]+$/     { mode = "out"; next }
    /^log [0-9]+$/        { mode = "log"; next }
    mode == "out" && index($0, "\"permissionDecision\":\"deny\"") { deny = 1 }
    mode == "log" && length($0) { logs++ }
    END { flush() }' "$1"
}

# decision_of <hook stdout>   `deny`, or `allow` when there is no decision.
decision_of() {
  local v="${1#*\"permissionDecision\":\"}"
  if [ "$v" = "$1" ]; then printf 'allow'; else printf '%s' "${v%%\"*}"; fi
}

if [ -n "${H128_CAPTURE_GOLDEN:-}" ]; then
  _cap="$(make_fixture)"; FIXTURES_MADE="$_cap"
  set_phase "$_cap" RED
  judge_all "$_cap" "$WORK/capture" HARNESS_GUARD_NO_FASTPATH=1
  cp "$WORK/capture.all" "$H128_CAPTURE_GOLDEN"
  printf 'captured %s payloads into %s\n' \
    "$(awk '/^== / { n++ } END { print n + 0 }' "$H128_CAPTURE_GOLDEN")" "$H128_CAPTURE_GOLDEN"
  exit 0
fi

FIX="$(make_fixture)"; FIXTURES_MADE="$FIX"
set_phase "$FIX" RED

# ===========================================================================
describe "HARNESS-128 AC-3  same verdict and same decline log, fast path on and off"

N_PAYLOADS=0
for _pf in "$PAYLOADS"/*.payload; do [ -e "$_pf" ] && N_PAYLOADS=$((N_PAYLOADS+1)); done
golden_verdicts "$GOLDEN" > "$WORK/golden.verdicts"

# The controls first: a golden that allowed everything or logged nothing would
# make every comparison below an agreement about nothing. C-5's floors, read
# out: at least 20 denials, at least 11 allows, at least 2 with a log line.
assert_eq "AC-3 control: the golden holds one record per payload file" \
  "$N_PAYLOADS" "$(awk 'END { print NR }' "$WORK/golden.verdicts")"
_nd="$(awk -F'\t' '$2 == "deny" { n++ } END { print n + 0 }' "$WORK/golden.verdicts")"
_na="$(awk -F'\t' '$2 == "allow" { n++ } END { print n + 0 }' "$WORK/golden.verdicts")"
_nl="$(awk -F'\t' '$3 > 0 { n++ } END { print n + 0 }' "$WORK/golden.verdicts")"
if [ "$_nd" -ge 20 ]; then _ok "AC-3 control: the golden holds at least 20 denials"
else _bad "AC-3 control: the golden holds at least 20 denials" "it holds $_nd"; fi
if [ "$_na" -ge 11 ]; then _ok "AC-3 control: the golden holds at least 11 allows"
else _bad "AC-3 control: the golden holds at least 11 allows" "it holds $_na"; fi
if [ "$_nl" -ge 2 ]; then _ok "AC-3 control: the golden holds at least 2 payloads with a decline-log line"
else _bad "AC-3 control: the golden holds at least 2 payloads with a decline-log line" "it holds $_nl"; fi
if [ "$N_PAYLOADS" -ge 31 ]; then _ok "AC-3 control: the corpus holds at least the prototype's 31 shapes"
else _bad "AC-3 control: the corpus holds at least the prototype's 31 shapes" "it holds $N_PAYLOADS"; fi

# C-5's verdict list, read out: each payload's name says the verdict C-5
# expects of today's guard, and the golden - captured from today's guard -
# agrees. A disagreement here is a finding about the corpus or the guard.
while IFS=$'\t' read -r _n _v _l; do
  case "$_n" in deny-*|[0-9][0-9]-deny-*) _want=deny ;; *) _want=allow ;; esac
  assert_eq "C-5: $_n is a $_want in the golden, as its name says" "$_want" "$_v"
done < "$WORK/golden.verdicts"

split_golden "$GOLDEN" "$WORK/golden"

# The two modes. Each payload is compared on its own, whole record against
# whole record, so a failure names the payload that moved.
for _mode in shipped switched; do
  if [ "$_mode" = shipped ]; then
    judge_all "$FIX" "$WORK/$_mode"
  else
    judge_all "$FIX" "$WORK/$_mode" HARNESS_GUARD_NO_FASTPATH=1
  fi
  for _pf in "$PAYLOADS"/*.payload; do
    [ -e "$_pf" ] || continue
    _n="${_pf##*/}"
    golden_check "AC-3 ($_mode): $_n - stdout and decline log equal the golden" \
      "$WORK/golden/$_n.rec" "$WORK/$_mode/$_n.rec"
  done
  golden_check "AC-3 ($_mode): the whole run is byte-identical to verdicts.golden" \
    "$GOLDEN" "$WORK/$_mode.all"
done

# ===========================================================================
describe "HARNESS-162 AC-3  the hook's exit status is 0 or 2 on every payload, fast path on and off"

# With `"onFailure": "block"` in settings.json the client counts any status
# but 0 and 2 as a failed hook and refuses the call: an exit 1 would be a
# refusal the guard never decided. The statuses are the ones judge() kept from
# the two runs above, so this block starts no hook of its own but the
# control's.
#
# status_problems <name> <dir>...   One line per directory whose run of that
# payload did not exit 0 or 2, or left no status at all; silence otherwise.
status_problems() {
  local n="$1" dir s; shift
  for dir in "$@"; do
    s=""; [ -f "$dir/$n.rc" ] && IFS= read -r s < "$dir/$n.rc"
    case "$s" in
      ''|*[!0-9]*) printf '%s (%s): no exit status\n' "$n" "${dir##*/}" ;;
      *) [ "$s" -eq 0 ] || [ "$s" -eq 2 ] || printf '%s (%s): exit status %s, not 0 or 2\n' "$n" "${dir##*/}" "$s" ;;
    esac
  done
}
for _pf in "$PAYLOADS"/*.payload; do
  [ -e "$_pf" ] || continue
  _n="${_pf##*/}"
  assert_eq "HARNESS-162 AC-3: $_n - the hook exits 0 or 2, shipped and switched" \
    "" "$(status_problems "$_n" "$WORK/shipped" "$WORK/switched")"
done

# The control: a copy of the guard, lib.sh beside it, whose last line says
# `exit 1`. The payload that reaches that line fails by name; the one that is
# denied, which exits earlier, does not.
mkdir -p "$WORK/exit1"
cp "$REPO_ROOT/.claude/hooks/lib.sh" "$WORK/exit1/lib.sh"
awk '{ l[NR] = $0 } END { for (i = 1; i < NR; i++) print l[i]; print (l[NR] == "exit 0" ? "exit 1" : l[NR]) }' \
  "$REPO_ROOT/.claude/hooks/phase-guard.sh" > "$WORK/exit1/phase-guard.sh"
for _n in 01-deny-redirect.payload 30-allow-redirect-docs.payload; do
  JUDGE_GUARD="$WORK/exit1/phase-guard.sh" judge "$FIX" "$PAYLOADS/$_n" "$WORK/exit1/$_n"
done
assert_eq "HARNESS-162 AC-3 control: under a guard whose last line is exit 1, the payload that reaches it fails by name" \
  "30-allow-redirect-docs.payload (exit1): exit status 1, not 0 or 2" "$(status_problems 30-allow-redirect-docs.payload "$WORK/exit1")"
assert_eq "HARNESS-162 AC-3 control: and the payload it denies, which does not, is still 0 and still denied" \
  "|deny" "$(status_problems 01-deny-redirect.payload "$WORK/exit1")|$(decision_of "$(cat "$WORK/exit1/01-deny-redirect.payload.out")")"
assert_eq "HARNESS-162 AC-3 control: a payload that was never judged has no status, and fails by name" \
  "31-allow-git-status.payload (exit1): no exit status" "$(status_problems 31-allow-git-status.payload "$WORK/exit1")"

# ===========================================================================
describe "HARNESS-129 AC-5  the added payloads hold a denial for every skipped step"

# Payloads 69..99 are HARNESS-129's (Contract C-4), and the comparisons above
# already judge them both ways against the golden. These are AC-5's controls:
# an equivalence over a corpus with no denial that a skipped step can move is
# an agreement about nothing. One denial per C-3 step, each a payload whose
# verdict the step's skip would change if the skip were wrong. An absent
# payload reads as no verdict, and fails.
golden_verdict_of() { awk -F'\t' -v n="$1" '$1 == n { print $2 }' "$WORK/golden.verdicts"; }
while read -r _s _p _why; do
  assert_eq "AC-5 control: step $_s ($_why) - $_p is a denial in the golden" \
    "deny" "$(golden_verdict_of "$_p")"
done <<'STEPS'
1 69-deny-multiedit-file-path-only.payload file_path read only when the key is present
2 71-deny-var-braces.payload shell_assignments only when the command holds a dollar
3 79-deny-mutate-payload-writes-frozen.payload mutate_targets only when the command names mutate.sh
4 73-deny-var-prefix-names-short.payload resolve_vars only for a target holding a dollar
5 80-deny-quoted-space.payload unmask only a target holding a mask character
6 86-deny-devnull-then-src.payload the candidate filter only on a non-blank list
7 88-deny-redirect-abs-upper.payload to_rel without tr
8 82-deny-unquoted-plain.payload classify without its awk
9 99-deny-redirect-digit-only.payload path_is_implausible without grep for an ASCII token
STEPS

# log_of <payload>   The first decline-log line of its golden record.
log_of() { awk '/^log [0-9]+$/ { on = 1; next } on { print; exit }' "$WORK/golden/$1.rec"; }
assert_eq "AC-5 control: 74-allow-var-redirect-unassigned is declined in the golden as an implausible target" \
  'declined T-1 in RED: implausible target $OUT_H129' "$(log_of 74-allow-var-redirect-unassigned.payload)"
assert_eq "AC-5 control: 83-allow-rm-flags-only is logged in the golden as a no-candidate write command" \
  'declined T-1 in RED: no-candidate write command: rm -rf' "$(log_of 83-allow-rm-flags-only.payload)"

# C-4 step 9's non-ASCII name, judged OUTSIDE the corpus (C-4 amended by RED):
# a token holding a byte above 0x7F is handed to grep '[[:alnum:]]' as today,
# and grep's answer for it depends on the locale - measured on this host, an
# e-acute (UTF-8 bytes 0xC3 0xA9) is not alnum under the inherited locale or LC_ALL=C, and is under
# LC_ALL=C.UTF-8. A byte golden would encode the capturing host's locale and
# fail on another. So the oracle is grep itself, asked in the environment the
# hook inherits: alnum means the name is plausible, is classified `source` and
# is denied; not alnum means it is declined as an implausible target and
# allowed. Fast path on and off, as the corpus is.
_na="$(printf '\303\251')"
printf '{"tool_name":"Bash","tool_input":{"command":"echo x > %s"}}' "$_na" > "$WORK/nonascii.payload"
if grep -q '[[:alnum:]]' <<< "$_na"; then
  _want=deny; _wlog=""
else
  _want=allow; _wlog="declined T-1 in RED: implausible target $_na"
fi
judge "$FIX" "$WORK/nonascii.payload" "$WORK/na-on"
judge "$FIX" "$WORK/nonascii.payload" "$WORK/na-off" HARNESS_GUARD_NO_FASTPATH=1
assert_eq "C-4 step 9: a target named only by a non-ASCII letter gets grep's answer, fast path on and off (grep says $_want)" \
  "$_want $_want" "$(decision_of "$(cat "$WORK/na-on.out")") $(decision_of "$(cat "$WORK/na-off.out")")"
assert_eq "C-4 step 9: and its decline log is grep's answer too, fast path on and off" \
  "$_wlog|$_wlog" "$(awk 'NR == 1' "$WORK/na-on.log")|$(awk 'NR == 1' "$WORK/na-off.log")"
# The same name again, with LC_ALL=C.UTF-8 handed to the hook and to the
# oracle alike (R-3). On this host the inherited locale says not alnum, so the
# pair above cannot tell grep's answer from an ASCII test that never asks grep;
# under C.UTF-8 grep says alnum, and that one does. Where C.UTF-8 is not
# installed, setlocale fails in both the oracle's grep and the hook's, both
# fall back to C and agree on not alnum, so these two run, and count, on every
# host.
if LC_ALL=C.UTF-8 grep -q '[[:alnum:]]' <<< "$_na"; then
  _want=deny; _wlog=""
else
  _want=allow; _wlog="declined T-1 in RED: implausible target $_na"
fi
judge "$FIX" "$WORK/nonascii.payload" "$WORK/nau-on" LC_ALL=C.UTF-8
judge "$FIX" "$WORK/nonascii.payload" "$WORK/nau-off" LC_ALL=C.UTF-8 HARNESS_GUARD_NO_FASTPATH=1
assert_eq "C-4 step 9: under LC_ALL=C.UTF-8 a target named only by a non-ASCII letter gets grep's C.UTF-8 answer, fast path on and off (grep says $_want)" \
  "$_want $_want" "$(decision_of "$(cat "$WORK/nau-on.out")") $(decision_of "$(cat "$WORK/nau-off.out")")"
assert_eq "C-4 step 9: under LC_ALL=C.UTF-8 its decline log is grep's C.UTF-8 answer too, fast path on and off" \
  "$_wlog|$_wlog" "$(awk 'NR == 1' "$WORK/nau-on.log")|$(awk 'NR == 1' "$WORK/nau-off.log")"

# ===========================================================================
describe "HARNESS-128 AC-4  every trigger is needed, and the list matches the parser"

# triggers_of <payload file>   Which of C-3's eight triggers the payload's raw
# text holds, space-joined in C-3's order. C-3's S, computed here and not
# imported: the text after the first "tool_input", with >&1, >&2, >/dev/null
# and > /dev/null each replaced by one space, in that order, then every
# backslash removed. The in-place sed trigger is spelled `sed-i`. Its regex
# has two halves: `-[A-Za-z]*i` for a short-option cluster and a long option
# that is a prefix of `in-place`, and `--=` for a long option whose NAME is
# empty, which the parser strips to "" and gawk's index("in-place", "") calls
# a prefix (R-1: `sed --=x src/main.ts` is denied by the parser).
H128_SEDI_RE='-[A-Za-z]*i|--='
triggers_of() {
  local s t out=""
  slurp "$1"; s="$_slurp"
  case "$s" in *'"tool_input"'*) s="${s#*\"tool_input\"}" ;; *) printf '<no tool_input>'; return ;; esac
  s="${s//'>&1'/ }"; s="${s//'>&2'/ }"; s="${s//'>/dev/null'/ }"; s="${s//'> /dev/null'/ }"
  s="${s//"$BS"/}"
  for t in '>' tee cp mv rm touch --output; do
    case "$s" in *"$t"*) out="$out $t" ;; esac
  done
  case "$s" in *sed*) [[ $s =~ $H128_SEDI_RE ]] && out="$out sed-i" ;; esac
  printf '%s' "${out# }"
}

# The instrument's own controls, run before it judges the corpus: it must see
# all eight in a text that holds all eight, none in one that holds none, a name
# split by a backslash, and none of the four replaced redirects.
printf '%s' '{"tool_input":{"command":"a > b | tee c; cp d e; mv f g; rm h; touch i; git diff --output=j; sed -i k"}}' > "$WORK/all8"
assert_eq "AC-4 instrument: a text holding all eight triggers yields all eight" \
  "> tee cp mv rm touch --output sed-i" "$(triggers_of "$WORK/all8")"
printf '%s' '{"tool_name":"Bash","tool_input":{"command":"git status"}}' > "$WORK/none"
assert_eq "AC-4 instrument: git status holds no trigger" "" "$(triggers_of "$WORK/none")"
printf '%s' '{"tool_input":{"command":"t\\ee x"}}' > "$WORK/bs"
assert_eq "AC-4 instrument: a backslash inside tee does not hide it" "tee" "$(triggers_of "$WORK/bs")"
printf '%s' '{"tool_input":{"command":"a >&1 b >&2 c >/dev/null d > /dev/null"}}' > "$WORK/redir"
assert_eq "AC-4 instrument: >&1, >&2, >/dev/null and > /dev/null are not the > trigger" "" "$(triggers_of "$WORK/redir")"
assert_eq "AC-4 instrument: a sed whose long option name is empty (sed --=x) is the in-place sed trigger" \
  "sed-i" "$(triggers_of "$PAYLOADS/68-deny-sed-empty-long.payload")"

# One payload per trigger, holding it and no other, denied with the fast path
# on (the shipped run above). DV-1 earns this half: with `tee` removed from the
# fast-path list, the tee payload must go from denied to allowed.
while read -r _t _p; do
  assert_eq "AC-4: $_p holds the trigger $_t and no other" "$_t" "$(triggers_of "$PAYLOADS/$_p")"
  assert_eq "AC-4: $_p (trigger $_t) is denied with the fast path on" \
    "deny" "$(decision_of "$(cat "$WORK/shipped/$_p.out")")"
done <<'TRIGGERS'
> 01-deny-redirect.payload
tee 07-deny-tee.payload
cp 08-deny-cp.payload
mv 09-deny-mv.payload
rm 10-deny-rm.payload
touch 11-deny-touch.payload
--output 14-deny-git-output.payload
sed-i 12-deny-sed-i.payload
TRIGGERS

# isname_names <lib.sh>   The names the write parser's `isname` (in _WC_AWK)
# recognises, sorted, space-joined. Read from the file, not by running it.
isname_names() {
  awk '
    index($0, "function isname(") { on = 1 }
    on {
      s = $0
      while (match(s, /w == "[^"]*"/)) { print substr(s, RSTART + 6, RLENGTH - 7); s = substr(s, RSTART + RLENGTH) }
      if (index($0, "}")) exit
    }' "$1" | sort | awk 'NR > 1 { printf " " } { printf "%s", $0 } END { printf "" }'
}

# isname_problem <lib.sh>   Empty when `isname` recognises exactly C-3's
# seven names; otherwise what the fast-path list in phase-guard.sh is missing,
# or what it lists that the parser no longer has.
H128_NAMES="cp git mv rm sed tee touch"
isname_problem() {
  local got w extra="" gone=""
  got="$(isname_names "$1")"
  for w in $got; do case " $H128_NAMES " in *" $w "*) ;; *) extra="$extra $w" ;; esac; done
  for w in $H128_NAMES; do case " $got " in *" $w "*) ;; *) gone="$gone $w" ;; esac; done
  [ -n "$extra" ] && printf 'isname also recognises%s: the fast-path trigger list in phase-guard.sh (C-3) must be extended with it' "$extra"
  [ -n "$extra" ] && [ -n "$gone" ] && printf '; '
  [ -n "$gone" ] && printf 'isname no longer recognises%s: C-3 and AC-4 must be revised' "$gone"
  return 0
}

assert_eq "AC-4: the write parser's isname, read from the real lib.sh, recognises cp git mv rm sed tee touch" \
  "$H128_NAMES" "$(isname_names "$REPO_ROOT/.claude/hooks/lib.sh")"
assert_eq "AC-4: so the fast-path trigger list needs no name it lacks" \
  "" "$(isname_problem "$REPO_ROOT/.claude/hooks/lib.sh")"

# The control AC-4 names: a ninth name in isname fails the check, with a
# message saying the fast-path list must be extended with it. A copy of the
# real lib.sh with `dd` added to the isname line.
awk '{ if (!done && index($0, "w == \"git\")")) { sub(/w == "git"\)/, "w == \"git\" || w == \"dd\")"); done = 1 } print }' \
  "$REPO_ROOT/.claude/hooks/lib.sh" > "$WORK/lib-ninth.sh"
assert_eq "AC-4 control: the copy with a ninth name differs from lib.sh (precondition)" \
  "1" "$(cmp -s "$REPO_ROOT/.claude/hooks/lib.sh" "$WORK/lib-ninth.sh"; printf '%s' "$?")"
assert_eq "AC-4 control: a ninth name, dd, added to isname fails the check and says the list must be extended with it" \
  "isname also recognises dd: the fast-path trigger list in phase-guard.sh (C-3) must be extended with it" \
  "$(isname_problem "$WORK/lib-ninth.sh")"

# ===========================================================================
describe "HARNESS-128 AC-7  the hook still finds its library when started by bare name"

# A wrong directory for lib.sh makes the hook's `.` fail and the hook exit 0:
# the lock silently off. So the bare-name start is judged by a payload the lock
# denies. DV-2 earns it at GATES.
_p7="$PAYLOADS/01-deny-redirect.payload"
judge "$FIX" "$_p7" "$WORK/ac7full"
_full="$(cat "$WORK/ac7full.raw")"
assert_eq "AC-7 precondition: started by full path, the hook denies echo hi > src/main.ts" \
  "deny" "$(decision_of "$_full")"
_bare="$(cd "$REPO_ROOT/.claude/hooks" && env -u HARNESS_GUARD_NO_FASTPATH CLAUDE_PROJECT_DIR="$FIX" \
  bash phase-guard.sh < "$WORK/ac7full.in" 2>/dev/null)"
assert_eq "AC-7: started by bare name from inside .claude/hooks, the hook denies with the same text as by full path" \
  "$_full" "$_bare"

# The control: the same start, the story cleared - the denial above was the
# lock's, not an accident of the fixture.
set_phase "$FIX" ""
_bare="$(cd "$REPO_ROOT/.claude/hooks" && env -u HARNESS_GUARD_NO_FASTPATH CLAUDE_PROJECT_DIR="$FIX" \
  bash phase-guard.sh < "$WORK/ac7full.in" 2>/dev/null)"
assert_eq "AC-7 control: started by bare name with the story cleared, the same payload is allowed" "" "$_bare"
set_phase "$FIX" RED

# ===========================================================================
describe "HARNESS-128 R-2  a raw NUL byte in the input does not cut the command off"

# The hook reads its input with `read -d ''`, which stops at a NUL, and appends
# the rest with `cat` (Contract C-2). Without that append the input ends at the
# NUL, the command after it is never seen, and the write is allowed. A corpus
# file cannot hold this (slurp stops at a NUL), so the payload is built here.
# One assertion: the payload really holds one NUL, and the hook denies it as
# shipped and with the switch on.
printf '{"tool_name":"Bash","x":"a\000b","tool_input":{"command":"rm src/main.ts"}}' > "$WORK/nul.in"
_nuls="$(tr -cd '\000' < "$WORK/nul.in" | wc -c | tr -d ' ')"
_on="$(env -u HARNESS_GUARD_NO_FASTPATH CLAUDE_PROJECT_DIR="$FIX" \
  bash "$REPO_ROOT/.claude/hooks/phase-guard.sh" < "$WORK/nul.in" 2>/dev/null)"
_off="$(env -u HARNESS_GUARD_NO_FASTPATH HARNESS_GUARD_NO_FASTPATH=1 CLAUDE_PROJECT_DIR="$FIX" \
  bash "$REPO_ROOT/.claude/hooks/phase-guard.sh" < "$WORK/nul.in" 2>/dev/null)"
assert_eq "R-2: rm src/main.ts after a raw NUL in another field is denied, fast path on and off (NUL bytes, on, off)" \
  "1 deny deny" "$_nuls $(decision_of "$_on") $(decision_of "$_off")"

# ===========================================================================
describe "HARNESS-128 AC-6  the existing guard suite, unchanged, passes with the switch on"

# The shipped-mode run is the self-test's own, judged by phase-guard's floor;
# DV-3 compares the two counts at GATES and earns this nested run by mutation.
# The suite is run as it ships, from the repository root, its output kept.
( cd "$REPO_ROOT" && HARNESS_GUARD_NO_FASTPATH=1 bash .claude/tests/phase-guard.test.sh ) > "$WORK/ac6.out" 2>&1
_rc=$?
_line="$(awk '/^phase-guard: [0-9]+ passed, [0-9]+ failed$/ { l = $0 } END { print l }' "$WORK/ac6.out")"
_n="${_line#phase-guard: }"; _n="${_n%% *}"
assert_eq "AC-6: with HARNESS_GUARD_NO_FASTPATH=1, phase-guard.test.sh exits 0" "0" "$_rc"
assert_eq "AC-6: with HARNESS_GUARD_NO_FASTPATH=1, its summary line reports 0 failed" \
  "phase-guard: ${_n:-<no summary line>} passed, 0 failed" "${_line:-<no summary line>}"
case "$_n" in
  ''|*[!0-9]*) _bad "AC-6 control: the switched run passed at least 300 assertions" "no count in: ${_line:-<no summary line>}" ;;
  *) if [ "$_n" -ge 300 ]; then _ok "AC-6 control: the switched run passed at least 300 assertions"
     else _bad "AC-6 control: the switched run passed at least 300 assertions" "it passed $_n"; fi ;;
esac

summary "guard-equiv"
