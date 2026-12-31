#!/usr/bin/env bash
# Check that this machine can actually run the harness and this project.
#
#   bash scripts/doctor.sh
#   bash scripts/doctor.sh --git-bash             is this shell the recorded Git Bash?
#   bash scripts/doctor.sh --verify-sha256 FILE   is FILE the recorded download?
#
# Two layers:
#   1. The harness itself - needs only git and bash.
#   2. The project - every executable named by a gate or task in
#      .claude/harness/project.conf must be on PATH.
#
# Run it after cloning, after picking a stack, and any time a gate fails with
# "command not found".
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF="$ROOT/.claude/harness/project.conf"
missing=0
# Parsing project.conf with builtins only: a process per field (sed, cut, and
# the fork of every `$(...)`) cost minutes per manifest walk on a slow-spawning
# host. The same four helpers as scripts/gates.sh, copied rather than shared:
# this script reports a missing lib.sh, so it cannot depend on one. See
# gates.sh for the full account.
#
# trim <string> [var]   <string> without leading or trailing [:space:] - the
# carriage return of a CRLF manifest included, which this script relies on.
# Printed, or assigned to <var>.
# from_field <n> <string> <var>   cut's `-f<n>-`, untrimmed: the later `|`s
# kept, a string with no `|` returned whole, too few fields giving ''.
# rest <n> <string> <var>    trimmed `-f<n>-`.
# field <n> <string> <var>   trimmed `-f<n>`.
# Never name `_t`, `_r`, `_i` or `_v` as <var> (bash's dynamic `local`).
trim() { local _t="$1"; _t="${_t#"${_t%%[![:space:]]*}"}"; _t="${_t%"${_t##*[![:space:]]}"}"; if [ $# -gt 1 ]; then printf -v "$2" '%s' "$_t"; else printf '%s' "$_t"; fi; }
from_field() {
  local _r="$2" _i=1
  case "$_r" in
    *'|'*)
      while [ "$_i" -lt "$1" ]; do
        case "$_r" in *'|'*) _r="${_r#*|}" ;; *) _r=""; break ;; esac
        _i=$((_i+1))
      done ;;
  esac
  printf -v "$3" '%s' "$_r"
}
rest()  { local _v; from_field "$1" "$2" _v; trim "$_v" "$3"; }
field() { local _v; from_field "$1" "$2" _v; trim "${_v%%|*}" "$3"; }

# The Git Bash the Windows CI job installs, recorded in git-bash.conf, against
# the shell this runs in (HARNESS-166 C-3). A recorded value meets a found one
# in gb_same and nowhere else.
GB_CONF="$ROOT/.claude/harness/git-bash.conf"
gb_same() { [ "$1" = "$2" ]; }
gb_recorded() { # <name> - sets gb_want to its value in the record, '' for none
  local line kind
  gb_want=""
  [ -f "$GB_CONF" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in *'|'*) ;; *) continue ;; esac
    field 1 "$line" kind
    [ "$kind" = "$1" ] || continue
    field 2 "$line" gb_want
    return 0
  done < "$GB_CONF"
}
gb_found() { # <name> - sets gb_got to what this shell reports, `none` for nothing
  gb_got=""
  case "$1" in
    git)  read -r _ _ gb_got _ <<< "$(git --version 2>/dev/null)" ;;
    bash) read -r _ _ _ gb_got _ <<< "$(bash --version 2>/dev/null)"; gb_got="${gb_got%%(*}" ;;
    msys) gb_got="$(uname -r 2>/dev/null)"; gb_got="${gb_got%%-*}" ;;
  esac
  gb_got="${gb_got:-none}"
}
# Prints the `ok` row and returns 0, or the STALE rows and returns 1. Returns 2
# and prints nothing when the record lacks a name, left in gb_lacks.
gb_rows() {
  local name row same="" stale=""
  gb_lacks=""
  for name in git bash msys; do
    gb_recorded "$name"
    [ -n "$gb_want" ] || { gb_lacks="$name"; return 2; }
    gb_found "$name"
    same="$same$name $gb_want, "
    gb_same "$gb_want" "$gb_got" && continue
    printf -v row '  STALE    %-12s recorded %s %s, found %s\n' git-bash "$name" "$gb_want" "$gb_got"
    stale="$stale$row"
  done
  if [ -z "$stale" ]; then
    printf '  ok       %-12s %sas recorded\n' git-bash "$same"
    return 0
  fi
  printf '%s' "$stale"
  printf '               the Windows CI job installs the recorded one: update .claude/harness/git-bash.conf to this machine, or run the self-test locally before a PR\n'
  return 1
}
cannot() { printf 'doctor.sh: %s\n' "$1" >&2; exit 2; }
case "${1:-}" in
  --git-bash)
    gb_rows; rc=$?
    [ "$rc" != 2 ] || cannot "cannot compare this shell: .claude/harness/git-bash.conf is missing or has no $gb_lacks line"
    exit "$rc" ;;
  --verify-sha256)
    { [ -f "${2:-}" ] && [ -r "$2" ]; } || cannot "--verify-sha256 needs a file it can read, got: ${2:-none}"
    gb_recorded sha256
    [ -n "$gb_want" ] || cannot "cannot verify $2: .claude/harness/git-bash.conf is missing or has no sha256 line"
    # From standard input: given a name with a backslash in it, as RUNNER_TEMP
    # has on Windows, GNU sha256sum puts a backslash before the digest.
    if command -v sha256sum >/dev/null 2>&1; then
      gb_got="$(sha256sum < "$2" 2>/dev/null)"
    else
      gb_got="$(shasum -a 256 < "$2" 2>/dev/null)"
    fi
    gb_got="${gb_got%% *}"
    [ -n "$gb_got" ] || cannot "cannot verify $2: neither sha256sum nor shasum gave a digest"
    if gb_same "$(tr 'A-F' 'a-f' <<< "$gb_want")" "$gb_got"; then
      printf '  ok       %-12s %s is the recorded download\n' sha256 "$2"
      exit 0
    fi
    printf '  MISMATCH %-12s recorded %s, found %s: %s is not the recorded download\n' sha256 "$gb_want" "$gb_got" "$2"
    exit 1 ;;
esac

check() { # <executable> <what it is for>
  if command -v "$1" >/dev/null 2>&1; then
    printf '  ok       %-12s %s\n' "$1" "$(command -v "$1")"
  else
    printf '  MISSING  %-12s needed for: %s\n' "$1" "$2"
    missing=$((missing+1))
  fi
}

printf 'Harness prerequisites\n'
check git  "everything"
check bash "the hooks and these scripts"
printf '  ok       %-12s %s\n' "bash ver" "${BASH_VERSION%%(*}"
# Whether this Git Bash is the one the Windows CI job runs under. Only until the
# project is bootstrapped: the record is about the harness's own CI, and a
# project built on it may still hold the file.
BOOTSTRAPPED="$(grep -E '^BOOTSTRAPPED=' "$CONF" 2>/dev/null | head -1)"
BOOTSTRAPPED="${BOOTSTRAPPED#*=}"; BOOTSTRAPPED="${BOOTSTRAPPED//[[:space:]]/}"
if [ -f "$GB_CONF" ] && [ "$BOOTSTRAPPED" != yes ]; then
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*)
      gb_rows || {
        [ -z "$gb_lacks" ] || printf '  STALE    %-12s .claude/harness/git-bash.conf has no %s line\n' git-bash "$gb_lacks"
        missing=$((missing+1))
      } ;;
  esac
fi

# Which harness this is. Printed here rather than anywhere else because this is
# the output a project quotes into environment.md and a field report quotes back
# upstream - and the question "which harness did you measure" has now gone
# unanswered twice, at the cost of re-verifying findings that were already fixed.
# An absent stamp is not a blank field: it is a copy from before stamping, which
# is older than every stamped version.
release_of() { # <tree> - its harness stamp: first non-comment, non-blank line
  local v
  v="$(grep -vE '^[[:space:]]*#|^[[:space:]]*$' "$1/.claude/harness/VERSION" 2>/dev/null | head -1)"
  trim "${v:-}"
}
hv="$(release_of "$ROOT")"
printf '  ok       %-12s %s\n' "harness ver" "${hv:-unstamped (predates versioning; older than any release)}"

# Which worktree this is, and whether its harness agrees with the main
# checkout's.
#
# A git worktree has its own working directory, and `.claude/state/*` is
# gitignored, so every worktree already carries its own phase lock, its own gate
# stamp and its own copy of the harness. That is what makes two stories in
# flight possible. It is also how two trees end up on DIFFERENT harness
# releases: refresh-harness.sh refreshes the tree it is run in and leaves its
# neighbours alone - correctly - and until this row existed nothing reported the
# result. A worktree quietly one release behind runs different hooks and
# different gates from the tree beside it.
#
# Detection: `--git-dir` and `--git-common-dir` are equal in the main checkout
# and differ in a linked worktree, where the common dir is the main checkout's
# `.git` and the git dir is a subdirectory of it. Measured on git
# 2.55.0.windows.5: both print the bare string `.git` in the main checkout and
# absolute paths in a linked worktree, so a plain string compare answers both
# real cases and `--path-format=absolute` (which needs git >= 2.31) is not
# needed. The `cd "$ROOT"` matters: a relative `.git` resolves against the
# caller's directory otherwise, and doctor is run from anywhere.
#
# Printed here, above the early `project.conf has no commands` exit, so that an
# unbootstrapped tree gets the row too. Not a git repository at all - a
# harness unpacked into a plain directory - prints nothing and counts nothing.
wt_gitdir="$(cd "$ROOT" && git rev-parse --git-dir 2>/dev/null)"
wt_common="$(cd "$ROOT" && git rev-parse --git-common-dir 2>/dev/null)"
if [ -n "$wt_gitdir" ] && [ -n "$wt_common" ]; then
  if [ "$wt_gitdir" = "$wt_common" ]; then
    printf '  ok       %-12s main checkout, harness %s\n' \
      "worktree" "${hv:-unstamped}"
  else
    main_tree="$(cd "$ROOT" && cd "$wt_common/.." 2>/dev/null && pwd)"
    main_hv="$(release_of "${main_tree:-$ROOT}")"
    if [ "$hv" = "$main_hv" ]; then
      printf '  ok       %-12s linked worktree of %s, harness %s\n' \
        "worktree" "${main_tree:-$wt_common}" "${hv:-unstamped}"
    else
      printf '  MISSING  %-12s linked worktree, harness %s - main checkout is %s\n' \
        "worktree" "${hv:-unstamped}" "${main_hv:-unstamped}"
      printf '  %-10s   the main checkout is %s\n' "" "${main_tree:-$wt_common}"
      printf '  %-10s   refresh-harness.sh updates the tree it is run in; the\n' ""
      printf '  %-10s   others keep their own release until refreshed too\n' ""
      missing=$((missing+1))
    fi
  fi
fi

printf '\nHarness integrity\n'
for f in phase-guard.sh inject-state.sh gate-reminder.sh statusline.sh lib.sh; do
  if [ -f "$ROOT/.claude/hooks/$f" ]; then
    if bash -n "$ROOT/.claude/hooks/$f" 2>/dev/null; then
      printf '  ok       %s\n' ".claude/hooks/$f"
    else
      printf '  BROKEN   %s (syntax error)\n' ".claude/hooks/$f"; missing=$((missing+1))
    fi
  else
    printf '  MISSING  %s\n' ".claude/hooks/$f"; missing=$((missing+1))
  fi
done
# HARNESS-162 C-4. Whether a phase guard that cannot run blocks the call or lets
# it through is one line of settings.json: `"onFailure": "block"`, inside every
# hook object whose command runs phase-guard.sh. An object is read as the lines
# from the nearest `{` above that command to the first `}` below it; one laid
# out any other way reads as MISSING, the safe direction. No settings.json, or
# no guard in it, prints nothing. The way out is under the `ok` row because this
# script, run from the user's own terminal, is what can still say it when Claude
# Code refuses every call.
guard_entry=""; in_guard=0; blocks=0
if [ -f "$ROOT/.claude/settings.json" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    trim "$line" tline
    case "$tline" in
      '{') [ "$in_guard" = 1 ] || blocks=0 ;;
      '"onFailure": "block"'|'"onFailure": "block",') blocks=1 ;;
      '"command"'*phase-guard.sh*) in_guard=1; guard_entry="${guard_entry:-ok}" ;;
      *'"command"'*phase-guard.sh*) guard_entry=missing ;;
      '}'|'},')
        [ "$in_guard" = 0 ] || [ "$blocks" = 1 ] || guard_entry=missing
        in_guard=0 ;;
    esac
  done < "$ROOT/.claude/settings.json"
  # A guard object the file never closes was never seen to hold the line.
  [ "$in_guard" = 0 ] || guard_entry=missing
fi
case "$guard_entry" in
  ok)
    printf '  ok       .claude/settings.json: a phase guard that cannot run blocks the call (onFailure: block)\n'
    printf '               if Claude Code refuses every Write, Edit and Bash call with: blocking because onFailure is "block"\n'
    printf '               restart the client; if it goes on, put "disableAllHooks": true in .claude/settings.local.json\n'
    printf '               by hand, repair what this script reports MISSING or BROKEN, then take that line out\n' ;;
  missing)
    printf '  MISSING  .claude/settings.json runs phase-guard.sh without "onFailure": "block": a guard that cannot start or times out lets the call run\n'
    missing=$((missing+1)) ;;
esac
# The switch itself (HARNESS-163 C-4b): "disableAllHooks": true in either
# settings file turns every hook off, and this script is what can still say so.
# Read as text, a line at a time, nothing parsed: the key, not straight after a
# backslash (then it is the end of some other string), blanks, a colon, blanks,
# `true`, and an end to it. Every occurrence on the line is tried, because the
# word may stand as a value before it stands as the key. Limits, both known: the
# key and `true` on different lines get no row; the key inside another object
# gets one.
switch_re=$'^[ \t]*:[ \t]*true([ \t\r,}]|$)'
holds_switch() { # <file>
  local line rest before key='"disableAllHooks"'
  while IFS= read -r line || [ -n "$line" ]; do
    rest="$line"
    while [[ "$rest" == *"$key"* ]]; do
      before=${rest%%"$key"*}
      rest=${rest#*"$key"}
      [[ "$before" != *\\ && "$rest" =~ $switch_re ]] && return 0
    done
  done < "$1"
  return 1
}
for f in .claude/settings.local.json .claude/settings.json; do
  if [ -f "$ROOT/$f" ] && holds_switch "$ROOT/$f"; then
    printf '  MISSING  %s holds "disableAllHooks": true: no hook runs, so the phase lock is off in every session of this folder\n' "$f"
    printf '               take the setting out and restart Claude Code\n'
    missing=$((missing+1))
  fi
done
# Did the guard run in this session (HARNESS-163 C-4)? Asked only inside Claude
# Code: a terminal and CI have no guard. The guard leaves one stamp per session
# outside the tree, and its age is the answer.
#
# guard_alive_reading   Sets guard_age to the stamp's age in seconds ('' when it
# has none) and guard_why to '' when that is fresh, else to the reason it is not.
# The same function as in scripts/phase.sh, copied for the reason `trim` is: this
# script cannot depend on lib.sh. Change both, or doctor and `phase.sh set` give
# two answers about one stamp.
guard_alive_reading() {
  local sid="${CLAUDE_CODE_SESSION_ID:-}" stamp now mtime
  local dir="${HARNESS_RUN_QUEUE_DIR:-${HOME:+$HOME/.cache/agentic-harness}}"
  guard_age=""; guard_why=""
  case "$sid" in *[!A-Za-z0-9_-]*) sid="" ;; esac
  if [ -z "$sid" ] || [ "${#sid}" -gt 128 ]; then
    guard_why='CLAUDE_CODE_SESSION_ID is unset or is not usable as a file name'; return 0
  fi
  if [ -z "$dir" ]; then guard_why='neither HARNESS_RUN_QUEUE_DIR nor HOME is set'; return 0; fi
  stamp="$dir/guard-alive/$sid"
  if [ ! -f "$stamp" ]; then guard_why="no stamp for this session at $stamp"; return 0; fi
  # GNU's spelling first: BSD's `stat -c` is an error, and GNU's `stat -f %m`
  # fails without printing a number.
  mtime="$(stat -c %Y -- "$stamp" 2>/dev/null)"
  case "$mtime" in ''|*[!0-9]*) mtime="$(stat -f %m -- "$stamp" 2>/dev/null)" ;; esac
  now="$(date +%s 2>/dev/null)"
  case "$mtime" in ''|*[!0-9]*) now="" ;; esac
  case "$now" in ''|*[!0-9]*) guard_why="the stamp at $stamp cannot be dated"; return 0 ;; esac
  guard_age=$((now - mtime))
  [ "$guard_age" -ge 0 ] || guard_age=0
  [ "$guard_age" -le 900 ] \
    || guard_why="the last stamp for this session is $guard_age seconds old (limit 900)"
}
if [ "${CLAUDECODE:-}" = 1 ]; then
  guard_alive_reading
  if [ -z "$guard_why" ]; then
    printf '  ok       %-12s phase-guard.sh last ran %ss ago in this session\n' guard "$guard_age"
  else
    printf '  MISSING  %-12s no sign that phase-guard.sh ran in this session: %s\n' guard "$guard_why"
    printf '               the phase lock may not be judging this session'"'"'s writes. Look for:\n'
    printf '               "disableAllHooks": true left in .claude/settings.local.json (take the setting out, restart Claude Code)\n'
    printf '               a session started in a folder whose .claude/settings.json does not run phase-guard.sh\n'
    printf '               a harness in that folder from before this check (its doctor prints no guard row)\n'
    missing=$((missing+1))
  fi
fi
# rules_whole <paths.conf>   0 when the file holds at least one `test` rule and
# the rule `docs | **/*.md`; without either the guard refuses every write while a
# story is active (HARNESS-182). The same function as in
# .claude/hooks/lib.sh, copied for the reason `trim` is. Change both, or
# doctor says `ok` to a file the guard refuses.
rules_whole() {
  local s="" b=$'(^|\n)[ \t]*' e=$'[ \t\r]*(\n|$)' t d
  { IFS= read -r -d '' s < "$1"; } 2>/dev/null
  t="${b}test"$'[ \t]*\\|[ \t]*[^ \t\r\n]'
  d="${b}docs"$'[ \t]*\\|[ \t]*\\*\\*/\\*\\.md'"$e"
  [[ $s =~ $t ]] && [[ $s =~ $d ]]
}
# docs_rule_last <paths.conf>   0 when the last rule is `docs | **/*.md`, however
# it is spaced. A rule is a line classify would read as one: not a comment, and
# with a `|` in it.
docs_rule_last() {
  local line cat="" glob=""
  while IFS= read -r line || [ -n "$line" ]; do
    trim "$line" line
    case "$line" in '#'*) ;; *'|'*) field 1 "$line" cat; rest 2 "$line" glob ;; esac
  done < "$1"
  [ "$cat|$glob" = 'docs|**/*.md' ]
}
for f in paths.conf phases.conf models.conf procedure.md project.conf; do
  if [ ! -f "$ROOT/.claude/harness/$f" ]; then
    printf '  MISSING  %s\n' ".claude/harness/$f"; missing=$((missing+1))
  elif [ "$f" = paths.conf ] && ! rules_whole "$ROOT/.claude/harness/$f"; then
    printf '  BROKEN   %s is empty, cut short or unreadable: it must hold a `test` rule and the rule `docs | **/*.md`\n' ".claude/harness/$f"
    printf '               until it does, the phase guard refuses every write while a story is active; restore it with\n'
    printf '               git checkout HEAD -- .claude/harness/paths.conf, or add the missing rule\n'
    missing=$((missing+1))
  else
    printf '  ok       %s\n' ".claude/harness/$f"
    [ "$f" != paths.conf ] || docs_rule_last "$ROOT/.claude/harness/$f" \
      || printf '               its last rule is not `docs | **/*.md`, so a cut among the rules below that one is not noticed: move that rule to the end\n'
  fi
done

printf '\nProject toolchain (from project.conf)\n'
seen=""
found_any=0
rb_declared=0 # is there a `repeated-by` line gates.sh would read? (HARNESS-168)
while IFS= read -r line; do
  trim "$line" tline
  case "$tline" in ''|'#'*) continue ;; esac
  case "$line" in *'|'*) ;; *) continue ;; esac
  field 1 "$line" kind
  [ "$kind" != repeated-by ] \
    || { field 2 "$line" id; [ -z "$id" ] || rb_declared=1; }
  case "$kind" in gate|task) ;; *) continue ;; esac
  field 2 "$line" id
  rest  5 "$line" cmd
  [ -z "$cmd" ] && continue
  found_any=1
  exe=$(printf '%s' "$cmd" | awk '{print $1}')
  case " $seen " in *" $exe "*) continue ;; esac
  seen="$seen $exe"
  check "$exe" "$kind '$id'"
done < "$CONF"

# --- does CI run the harness's own checks? ----------------------------------
#
# .github/workflows/** is PROJECT-owned: a refresh never touches it, correctly,
# because a project adds its toolchain setup there. The consequence is that the
# template's workflow and the project's diverge from bootstrap onward with
# nothing comparing them - and one real project's CI ran gates.sh but never
# selftest.sh, so the harness's own tests had not executed there once. That is
# how a re-vendor went green with two suites failing.
#
# This lives in doctor rather than in the selftest on purpose: a check that only
# runs inside the suite CI is not running cannot report that CI is not running
# it. doctor is run by hand, at setup, and after a refresh.
#
# It asks only for what the harness cannot do without, and is satisfied by any
# workflow file, because splitting jobs across files is a legitimate layout.
WFDIR="$ROOT/.github/workflows"
# HARNESS-168. A `repeated-by` line stops a green gate run from running that
# gate by itself, so a scheduled `gates.sh --separately` is the only thing that
# still does. Asked only of a project that declares one, one with no workflow at
# all included. ci_weekly is the workflow reader's answer below; anything but
# `ok`, no answer included, is missing.
ci_sched=""
ci_weekly=""
weekly_row() {
  if [ "$ci_weekly" = ok ]; then
    printf '  ok       %-12s project.conf declares repeated-by, and a scheduled workflow runs scripts/gates.sh --separately\n' "ci"
    return 0
  fi
  printf '  MISSING  %-12s project.conf declares repeated-by, and no scheduled workflow runs scripts/gates.sh --separately\n' "ci"
  printf '  %-10s   a green run no longer runs the repeated gate by itself; a weekly run that does is what\n' ""
  printf '  %-10s   catches a test that passes only with instrumentation on. Add a .github/workflows/*.yml whose\n' ""
  printf '  %-10s   on: is schedule alone (ci-local.sh replays the steps of one a pull request triggers), with a step:\n' ""
  printf '  %-10s     - run: bash scripts/gates.sh --separately\n' ""
  missing=$((missing+1))
}
if [ -d "$WFDIR" ] && ls "$WFDIR"/*.yml >/dev/null 2>&1; then
  printf 'Continuous integration\n'
  # HARNESS-166 C-11. A workflow marked on line 1 as not replayed (the rule of
  # workflow_files in scripts/ci-local.sh) runs only part of the self-test, so
  # it must not stand in for the workflow that runs all of it. /dev/null when
  # every file is marked: with no file, cat and awk would read standard input.
  wf_files=()
  for wf in "$WFDIR"/*.yml; do
    wf_first=""; IFS= read -r wf_first 2>/dev/null < "$wf"
    case "${wf_first%$'\r'}" in
      '# ci-local: not replayed ('?*')') ;;
      *) wf_files+=("$wf") ;;
    esac
  done
  [ "${#wf_files[@]}" -gt 0 ] || wf_files=(/dev/null)
  wf_all="$(cat "${wf_files[@]}" 2>/dev/null)"
  ci_missing=0
  for want in selftest.sh gates.sh check-boundaries.sh; do
    case "$wf_all" in
      *"scripts/$want"*) ;;
      *)
        printf '  MISSING  %-12s no workflow runs scripts/%s\n' "ci" "$want"
        ci_missing=$((ci_missing+1)) ;;
    esac
  done
  if [ "$ci_missing" -gt 0 ]; then
    printf '  %-10s   those checks are never run on a machine that is not yours\n' ""
    printf '  %-10s   .github/workflows/** is project-owned, so a harness refresh\n' ""
    printf '  %-10s   cannot add them for you - add the steps from the template\n' ""
  fi
  # HARNESS-126 C-4. `selftest.sh --ci` skips the upstream suites on a pull
  # request that changes no harness path, so a scheduled full run is the only
  # thing that catches a wrong skip. A use of `--ci` on a line that is not a
  # comment needs some workflow naming scripts/selftest.sh to have `schedule`
  # under its top-level `on:`, read in the three spellings scripts/ci-local.sh's
  # triggers_on_pull_request reads (duplicated, not shared: ci-local.sh is a
  # script, not a library). One awk over every file; FNR resets per file.
  # Comment lines count for neither rule. A use of --ci is scripts/selftest.sh,
  # an optional closing quote of either kind, blanks, then --ci. In a flow
  # mapping on the `on:` line only a first-level key is a trigger, so
  # `{pull_request: {branches: [schedule]}}` names none. Any answer other than
  # `ok`, a reader that failed and printed nothing included, is missing.
  #
  # The second answer (HARNESS-168 C-3) is whether one file has both `schedule`
  # and a `run:` that holds `gates.sh ... --separately` on one line. A `run:`
  # holds the rest of its line and every later line indented deeper than its
  # `r`, which is column `run`. Comments are not held.
  read -r ci_sched ci_weekly <<< "$(awk '
    FNR == 1 { inon = 0; done = 0; ind = -1; run = -1 }
    $0 !~ /^[[:space:]]*#/ && $0 ~ /scripts\/selftest\.sh["\047]?[ \t]+--ci/ { ci = 1 }
    $0 !~ /^[[:space:]]*#/ && index($0, "scripts/selftest.sh") { st[FILENAME] = 1 }
    $0 !~ /^[[:space:]]*(#|$)/ {
      cmd = ""
      match($0, /^ */)
      if (run >= 0 && RLENGTH > run) cmd = $0
      else {
        run = -1
        if ($0 ~ /^ *(- +)?run:([[:space:]]|$)/) { match($0, /^ *(- +)?/); run = RLENGTH; cmd = substr($0, run + 5) }
      }
      sub(/[ \t]#.*$/, "", cmd)
      if (cmd ~ /(^|[^A-Za-z0-9_.-])gates\.sh["\047]?[ \t](.*[ \t])?--separately([ \t\r"\047;&|)]|$)/) sep[FILENAME] = 1
    }
    done { next }
    inon {
      if ($0 ~ /^[[:space:]]*(#|$)/) next
      match($0, /^[[:space:]]*/); this = RLENGTH
      if (this == 0 && $0 !~ /^-[[:space:]]/) { done = 1; next }
      if (ind < 0) ind = this
      if (this != ind) next
      line = $0; sub(/^[[:space:]]*(-[[:space:]]+)?/, "", line)
      if (line ~ /^["\047]?schedule["\047]?[[:space:]]*(:|#|$)/) { sch[FILENAME] = 1; done = 1 }
      next
    }
    /^["\047]?on["\047]?[[:space:]]*:/ {
      v = $0
      sub(/^["\047]?on["\047]?[[:space:]]*:[[:space:]]*/, "", v)
      sub(/[[:space:]]*#.*$/, "", v)
      if (v != "") {
        if (substr(v, 1, 1) == "{") {
          top = ""; d = 0
          for (i = 1; i <= length(v); i++) {
            c = substr(v, i, 1)
            if (c == "{" || c == "[") { d++; continue }
            if (c == "}" || c == "]") { d--; continue }
            if (d == 1) top = top c
          }
          n = split(top, keys, ",")
          for (i = 1; i <= n; i++)
            if (keys[i] ~ /^[[:space:]]*["\047]?schedule["\047]?[[:space:]]*(:|$)/) sch[FILENAME] = 1
        } else if (v ~ /(^|[^A-Za-z0-9_])schedule([^A-Za-z0-9_]|$)/) sch[FILENAME] = 1
        done = 1; next
      }
      inon = 1; ind = -1
    }
    END {
      ok = 0; for (f in sch) if (f in st) ok = 1
      weekly = "missing"; for (f in sch) if (f in sep) weekly = "ok"
      print ((ci && !ok) ? "missing" : "ok") " " weekly
    }
  ' "${wf_files[@]}" 2>/dev/null)"
  if [ "$ci_sched" != ok ]; then
    printf '  MISSING  %-12s scripts/selftest.sh --ci is used, and no workflow that runs the self-test has a schedule: trigger\n' "ci"
    printf '  %-10s   --ci skips the upstream suites on a pull request with no harness path;\n' ""
    printf '  %-10s   the scheduled full run is what catches a wrong skip - add a schedule:\n' ""
    ci_missing=$((ci_missing+1))
  fi
  if [ "$ci_missing" -gt 0 ]; then
    missing=$((missing+ci_missing))
  else
    printf '  ok       %-12s runs the self-test, the gates and the boundaries check\n' "ci"
  fi
  [ "$rb_declared" = 0 ] || weekly_row
  printf '\n'
elif [ "$rb_declared" != 0 ]; then
  printf 'Continuous integration\n'
  weekly_row
  printf '\n'
fi

if [ "$found_any" = 0 ] && ! grep -qE '^[[:space:]]*discovery[[:space:]]*\|' "$CONF"; then
  printf '  (nothing configured yet)\n'
  printf '\nproject.conf has no commands, so there is no toolchain to check.\n'
  printf 'This is expected before /plan-product has chosen a stack.\n'
  printf 'Next: /create-product, then /plan-product, then /setup-environment.\n'
  exit 0
fi

printf '\n'
printf '\nProject dependencies\n'
# A global toolchain on PATH is not the same as this project's libraries being
# installed. Checked by manifest: if the manifest exists, its install directory
# must too. Only Node and Python are checked - cargo fetches on build, and Godot
# addons are committed with the project.
#
# Limitation: a monorepo with per-workspace node_modules is not detected here.
dep_found=0
dep_check() { # <manifest> <install dir> <label>
  [ -e "$ROOT/$1" ] || return 0
  dep_found=1
  if [ -e "$ROOT/$2" ]; then
    printf '  ok       %-10s %s present\n' "$3" "$2"
  else
    printf '  MISSING  %-10s %s exists but %s/ is not installed\n' "$3" "$1" "$2"
    printf '  %-10s install them: bash scripts/task.sh install, if project.conf defines that task\n' ""
    missing=$((missing+1))
  fi
}
dep_check package.json      node_modules node
dep_check pyproject.toml    .venv        python
dep_check requirements.txt  .venv        python
[ "$dep_found" = 0 ] && printf '  (no dependency manifests found yet)\n'

printf '\nTest discovery\n'
# A test runner discovers files by glob, and a glob that stops matching says
# nothing: a coverage threshold on a directory no project includes is satisfied
# vacuously, a workspace member dropped from the include list takes its whole
# suite with it, and both look exactly like a clean run. A real instance cost a
# project a directory whose every test was silently never executed.
#
# The rule that catches it: a claim about what a runner DISCOVERS is verified by
# running the runner, never by reading its configuration - reading the config is
# how it stayed invisible. Each `discovery` line in project.conf is such a
# command, and it must exit 0.
disc_found=0
while IFS= read -r line; do
  trim "$line" tline
  case "$tline" in ''|'#'*) continue ;; esac
  case "$line" in *'|'*) ;; *) continue ;; esac
  field 1 "$line" kind
  [ "$kind" = "discovery" ] || continue
  field 2 "$line" id
  field 3 "$line" cwd; [ -z "$cwd" ] && cwd="."
  rest  4 "$line" cmd
  [ -n "$cmd" ] || continue
  disc_found=1
  # `pipefail` is OFF for a discovery command, and only for a discovery command.
  #
  # These lines end in a matcher by nature - `... | grep -q "src/ui/"` - and
  # `grep -q` exits on its first match. The producer is still writing, takes
  # SIGPIPE, and dies 141; under pipefail that corpse becomes the pipeline's
  # status, and doctor reports "nothing discovered" about a tree where
  # everything is discovered. It is size-dependent, so it passes on a small
  # project and on every fixture in the suite, and starts failing later.
  #
  # A discovery line asks one question - does this find anything - and the
  # matcher's own status is the answer. That is not true of a GATE command,
  # whose status means "did the tool succeed", so gates.sh keeps pipefail: there,
  # a failing test runner whose output still matched would be a vacuous pass.
  if ( set +o pipefail; cd "$ROOT/$cwd" 2>/dev/null && eval "$cmd" ) </dev/null >/dev/null 2>&1; then
    printf '  ok       %-12s discovered\n' "$id"
  else
    printf '  MISSING  %-12s nothing discovered by: %s\n' "$id" "$cmd"
    printf '  %-10s   tests under it would be committed and never run\n' ""
    missing=$((missing+1))
  fi
done < "$CONF"
[ "$disc_found" = 0 ] && printf '  (none declared; see the discovery format in project.conf)\n'
printf '
'


if [ "$missing" -gt 0 ]; then
  printf '%d thing(s) missing.\n' "$missing"
  [ -f "$ROOT/docs/wiki/environment.md" ] \
    && printf 'Install instructions for this project: docs/wiki/environment.md\n' \
    || printf 'No docs/wiki/environment.md yet. Run /setup-environment to write one.\n'
  exit 1
fi

printf 'Everything this project needs is installed.'
[ "$BOOTSTRAPPED" = "yes" ] || printf ' (project.conf is not bootstrapped yet.)'
printf '\n'
