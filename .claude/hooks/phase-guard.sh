#!/usr/bin/env bash
# PreToolUse hook: enforce the RED -> GREEN phase lock.
#
# While a story is active, this refuses writes that would violate the current
# phase — production code during RED, test edits during GREEN. When no story is
# active it does nothing at all.
#
# It inspects Write/Edit/MultiEdit/NotebookEdit targets directly, and Bash
# commands heuristically (redirects, tee, sed -i, cp/mv, rm, touch), because an
# agent that cannot use Edit will happily reach for `cat > file`.
#
# THE FAST PATH (HARNESS-128). Most Bash calls cannot write - `git status`,
# `grep -n x f` - and parsing them costs processes on every call. So the Bash
# branch first asks fast_cannot_write, pure bash and no process, and exits 0
# when it says the parser could find nothing. That is safe only because what it
# tests is a SUPERSET of what the parser can find, and the next change to the
# parser has to be made against this argument:
#
#   * The parser's rules live in write_candidates and _WC_AWK (lib.sh). A
#     candidate, or the `W` verdict that logs a no-candidate line, needs a
#     redirect operator `>`, or one of the names `sed tee cp mv rm touch` at a
#     token boundary, or `git` with one of those names after it or with
#     `--output`. In-place `sed` needs a word that is `-`, letters, with an `i`
#     among them, or `--` and a prefix of `in-place`. Both halves are tested,
#     as `-[A-Za-z]*i|--=`: a short cluster or a non-empty prefix matches
#     `-[A-Za-z]*i`, and `--=` is there because the parser strips `--=x` to an
#     empty long option name, and gawk's `index("in-place", "")` is 1.
#     A name added to isname must be added to the trigger list below
#     (guard-equiv.test.sh AC-4 fails until it is).
#   * json_get_string decodes each raw character to itself, the escapes for
#     newline, tab and CR to whitespace, a unicode escape (backslash, `u`, four
#     hex digits) to one space, and any other backslash pair to its second
#     character. The masker may drop a backslash between two characters of a
#     name (`t`, backslash, `ee` is denied) and drops nothing else. So every
#     trigger the parser can see is, in the raw text, its own characters with at
#     most backslashes between them, and removing every backslash leaves it
#     whole in the text scanned.
#   * `>&1` and `>&2` yield no candidate: the redirect rule needs a target whose
#     first character is not `&`. `>/dev/null` and `> /dev/null` yield a
#     candidate that begins `/dev/`, which the filter below drops. A redirect
#     alone never sets `W`. Replacing each by a space cannot join two halves of
#     a name.
#   * json_get_string takes the first `"command"` string ANYWHERE in the
#     document, so the fast path requires that none precede the first
#     `"tool_input"`: the string the parser will read then lies in the scanned
#     text.
#
# The tests are substrings, not words: `confirm` holds `rm` and falls through
# to the parser. That is the conservative direction, and deliberate.
#
# HARNESS_GUARD_NO_FASTPATH=1 in the hook's environment skips the fast path and
# nothing else, so every Bash call is parsed as before. Any other value, empty
# or unset leaves it on. It can only make the guard do more work: no value
# enables an exit the default lacks. guard-equiv.test.sh judges its corpus both
# ways against one golden.

set -uo pipefail
# Read by the builtin, not `$(cat)`, which is a process on every call, and held
# to exactly what `$(cat)` held. When `read` returns 0 a NUL ended it early, and
# the rest is appended by `cat`, which (as `$(cat)` did) drops the NUL and keeps
# reading; the `x` keeps that inner substitution from trimming anything, so the
# trim below sees the whole input, as `$(cat)`'s own trim did. The trim is
# command substitution's: every trailing newline, and on Cygwin and MSYS bash
# (Git Bash) a CR immediately before each of them as well - measured there:
# `x\r\r\n` becomes `x\r`, `x\n\r` is kept whole.
HOOK_INPUT=""
if IFS= read -r -d '' HOOK_INPUT; then HOOK_INPUT="$HOOK_INPUT$(cat; printf x)"; HOOK_INPUT=${HOOK_INPUT%x}; fi
case "${OSTYPE:-}" in
  cygwin*|msys*) __pg_cr=$'\r' ;;
  *) __pg_cr="" ;;
esac
while [ "${HOOK_INPUT: -1}" = $'\n' ]; do
  HOOK_INPUT=${HOOK_INPUT%$'\n'}
  [ -n "$__pg_cr" ] && HOOK_INPUT=${HOOK_INPUT%$'\r'}
done
# The stamp (HARNESS-163): one empty file per Claude Code session, touched on
# every call, by which `phase.sh set` and doctor.sh can tell that this hook runs
# at all. Written before lib.sh is loaded and before any exit, so a call that is
# refused stamps too: the file says the guard started, not that it allowed.
# The id becomes a file name, so it is checked first; and it is read only from
# before `"tool_input"`, where no command or file text can reach, in the first
# 4096 characters: the client writes it first, and a search of the whole input
# costs more the larger it is (HARNESS-174). An id that is cut there is not one.
# No usable id, no stamp. Builtins only, but for the `mkdir` of a directory not
# there yet, and no failure here changes the verdict, the output or the status.
# phase-guard.test.sh edits the write line in a copy: keep it one whole line.
__pg_sid=""
__pg_head=${HOOK_INPUT:0:4096}
case "${__pg_head%%\"tool_input\"*}" in
  *'"session_id":"'*)
    __pg_sid=${__pg_head#*\"session_id\":\"}
    case "$__pg_sid" in *\"*) __pg_sid=${__pg_sid%%\"*} ;; *) __pg_sid="" ;; esac ;;
esac
case "$__pg_sid" in
  ''|*[!A-Za-z0-9_-]*) ;;
  *)
    __pg_alive=${HARNESS_RUN_QUEUE_DIR:-${HOME:+$HOME/.cache/agentic-harness}}
    if [ -n "$__pg_alive" ] && [ "${#__pg_sid}" -le 128 ]; then
      __pg_alive=$__pg_alive/guard-alive
      [ -d "$__pg_alive" ] || mkdir -p "$__pg_alive" 2>/dev/null
      { : > "$__pg_alive/$__pg_sid"; } 2>/dev/null
    fi ;;
esac
# lib.sh's directory, by parameter expansion rather than `dirname`, and equal to
# dirname's answer: no `/` at all is `.` (started by bare name, AC-7), otherwise
# everything before the last `/`. A backslash after the last `/` is a separator
# to Git Bash's dirname and not to this expansion, so that spelling still asks
# dirname. A wrong directory fails the `.` below, and every call is refused.
__pg_src=${BASH_SOURCE[0]}
case "${__pg_src##*/}" in
  *\\*) __pg_dir="$(dirname "$__pg_src")" ;;
  *) case "$__pg_src" in
       */*) __pg_dir=${__pg_src%/*}; [ -n "$__pg_dir" ] || __pg_dir=/ ;;
       *) __pg_dir=. ;;
     esac ;;
esac
# could_not_load <file>   The guard cannot judge this call, so it refuses it:
# exit 2 and one line on stderr, which the client hands to the model (HARNESS-162
# C-2). Builtins only and nothing from lib.sh, which may be what is missing. Call
# it from the main shell, never in a pipeline or `$( )`: its `exit` ends the hook.
could_not_load() {
  printf 'phase-guard: could not load %s, so this call was not judged and is refused. Do not retry it and do not work around it: tell the user. The way out is theirs, from their own terminal: bash scripts/doctor.sh names what is missing or broken, and "disableAllHooks": true in .claude/settings.local.json turns the hooks off while it is repaired and is taken out again after.\n' "$1" >&2
  exit 2
}
# shellcheck source=lib.sh
# Refused whether or not a story is active, which only lib.sh can tell.
# story_section is the LAST function lib.sh defines: a file that is empty, or cut
# short where it still parses, loads with status 0 and does not have it.
. "$__pg_dir/lib.sh" 2>/dev/null && declare -F story_section >/dev/null \
  || could_not_load .claude/hooks/lib.sh


load_state
# An idle root is not the end of it when another worktree of this repository
# has a story active: an absolute path into that worktree is ITS lock's
# business, whichever tree the session happens to be rooted in (HARNESS-035).
# Pure bash, so the ordinary idle call still costs no process.
if [ "$PHASE" = "IDLE" ]; then any_active_worktree || exit 0; fi
[ -f "$HARNESS_DIR/paths.conf" ] || could_not_load .claude/harness/paths.conf

# The plain reader answers the ordinary shape with no process; anything it
# cannot vouch for goes to json_get_string as before (lib.sh, json_plain).
if json_plain tool_name; then TOOL=$__json_plain; else TOOL="$(json_get_string tool_name || true)"; fi

# fast_cannot_write   0 when the Bash command in $HOOK_INPUT cannot hold
# anything the write parser would act on; see THE FAST PATH in the header for
# why each test below is enough. Pure bash, no process, bash 3.2-safe: the
# regex is in a variable, and there is no case-conversion expansion.
fast_cannot_write() {
  local s re='-[A-Za-z]*i|--='
  case "$HOOK_INPUT" in *'"tool_input"'*) ;; *) return 1 ;; esac
  case "${HOOK_INPUT%%\"tool_input\"*}" in *'"command"'*) return 1 ;; esac
  s=${HOOK_INPUT#*\"tool_input\"}
  s=${s//'>&1'/ }; s=${s//'>&2'/ }; s=${s//'>/dev/null'/ }; s=${s//'> /dev/null'/ }
  s=${s//\\/}
  # The trigger list. One entry per thing the parser keys on (header, first
  # point); a name added to isname in lib.sh is added here too.
  case "$s" in *'>'*|*tee*|*cp*|*mv*|*rm*|*touch*|*--output*) return 1 ;; esac
  case "$s" in *sed*) [[ $s =~ $re ]] && return 1 ;; esac
  return 0
}

# JUDGED_IN   The worktree a judgement was borrowed from, for the denial's
# `worktree:` line; empty while judging the session's own tree.
JUDGED_IN=""

# check_path <path> [role]   Judges one target by the lock of the worktree that
# owns it. Relative paths are relative to the root.
#
# The owner is the nearest ancestor holding `.git` (lib.sh, worktree_top). When
# that is ANOTHER worktree of this repository - a linked one beside the root, or
# one nested under it as `.claude/worktrees/<name>` - the path is classified by
# that tree's paths.conf and judged by that tree's current-story.env, and the
# root's own state is put back afterwards. Anything else is judged here, as it
# always was: a nested repository that is not a worktree of this one is still
# this root's path, and a path outside the root is still outside.
check_path() {
  local raw="$1" role="${2:-}" abs owner sv_root sv_id sv_slug sv_phase sv_type sv_branch
  [ -z "$raw" ] && return 0
  if path_is_absolute "$raw"; then abs=$__lib_fs; else _to_slashes "$HARNESS_ROOT/$raw"; abs=$__lib_fs; fi
  if worktree_top "$abs" && ! is_root "$__lib_wt"; then
    owner=$__lib_wt
    if same_repo "$owner" "$HARNESS_ROOT"; then
      sv_root=$HARNESS_ROOT; sv_id=$STORY_ID; sv_slug=$STORY_SLUG
      sv_phase=$PHASE; sv_type=$STORY_TYPE; sv_branch=$BRANCH
      set_harness_root "$owner"; load_state; JUDGED_IN="$owner"
      if [ "$PHASE" != "IDLE" ]; then
        # That tree's lock is on and its rules are gone: refused, as this tree's
        # own are above, and named by its path so the message says which tree.
        [ -f "$HARNESS_DIR/paths.conf" ] || could_not_load "$HARNESS_DIR/paths.conf"
        judge_path "$abs" "$role"
      fi
      set_harness_root "$sv_root"; JUDGED_IN=""
      STORY_ID=$sv_id; STORY_SLUG=$sv_slug; PHASE=$sv_phase
      STORY_TYPE=$sv_type; BRANCH=$sv_branch
      return 0
    fi
  fi
  judge_path "$raw" "$role"
}

# judge_path <path> [role]   Classifies one path against the CURRENT root and
# denies it if the current phase forbids that category.
judge_path() {
  local raw="$1" role="${2:-}" rel cat operand tree
  [ -z "$raw" ] && return 0
  rel="$(to_rel "$raw")"
  [ -z "$rel" ] && return 0
  # Asked here and not beside the `-f` test near the top, which every call meets:
  # only a write these rules have to judge needs them whole.
  [ "$PHASE" = IDLE ] || rules_whole "$HARNESS_DIR/paths.conf" \
    || could_not_load "${JUDGED_IN:+$JUDGED_IN/}.claude/harness/paths.conf"
  cat="$(classify "$rel")"
  if ! phase_allows "$cat"; then
    # The role goes on its own line IMMEDIATELY AFTER path:, never before it
    # and never inside it. `path:` keeps its exact spelling, indent and
    # position because the suite - and anyone reading a denial - anchors on it.
    operand=""
    [ -n "$role" ] && operand="
  operand:  $role"
    # A judgement borrowed from another worktree says so: the story and phase
    # above are that tree's, and phase.sh has to be run there to change them.
    tree=""
    [ -n "$JUDGED_IN" ] && tree="
  worktree: $JUDGED_IN"
    deny "BLOCKED by the harness phase lock.

  story:    ${STORY_ID:-unknown}
  phase:    $PHASE
  path:     $rel$operand
  category: $cat$tree

$(phase_message)

If this write is genuinely correct, change the phase deliberately rather than
working around the lock:  bash scripts/phase.sh set ${STORY_ID:-<id>} <PHASE>"
  fi
  return 0
}

# decline <token>   A parse the guard does not believe. It notes the token in
# .claude/state/phase-guard-declined.log and allows the command: a denial
# nobody can act on costs more than the write it might have caught, and the
# note is what turns "the guard is noisy" into a bug report with a token in it.
# Machine-local, like the rest of .claude/state, and never fatal - a hook that
# cannot write its own note still has to let the session continue.
decline() {
  printf 'declined %s in %s: implausible target %s\n' "${STORY_ID:-none}" "$PHASE" "$1" \
    >> "$HARNESS_ROOT/.claude/state/phase-guard-declined.log" 2>/dev/null || true
  return 0
}

# unaccountable <target>   A relative target written after a `cd` nobody can
# follow. It is skipped, as decline()'s are, and leaves its own line.
unaccountable() {
  printf 'declined %s in %s: unaccountable directory for %s\n' "${STORY_ID:-none}" "$PHASE" "$1" \
    >> "$HARNESS_ROOT/.claude/state/phase-guard-declined.log" 2>/dev/null || true
  return 0
}

# no_candidate <command>   A command that WAS a write and from which no target
# could be parsed. The other half of decline(): that one is a parse the guard
# could not BELIEVE, this one is a target it could not FIND, and one event gets
# exactly one line so the log stays readable.
#
# It exists because an empty candidate list means two different things - "the
# command was never a write" and "it was a write and the parse yielded nothing"
# - and while they were indistinguishable a bypass was invisible: the log was
# empty after a permitted write and empty after a missed one. write_candidates'
# verdict line is what tells them apart. The command is folded onto one line and
# truncated: a transcript nobody reads is the same as no record.
no_candidate() {
  printf 'declined %s in %s: no-candidate write command: %s\n' \
    "${STORY_ID:-none}" "$PHASE" \
    "$(printf '%s' "$1" | tr '\n\r\t' '   ' | cut -c1-200)" \
    >> "$HARNESS_ROOT/.claude/state/phase-guard-declined.log" 2>/dev/null || true
  return 0
}

case "$TOOL" in
  Write|Edit|MultiEdit|NotebookEdit)
    # Each key is read only when its quoted name is in the input (HARNESS-129
    # C-3 step 1): json_get_string's pattern needs that literal, so without it
    # the awk prints nothing and check_path "" returns at once.
    case "$HOOK_INPUT" in *'"file_path"'*) check_path "$(json_get_string file_path || true)" ;; esac
    case "$HOOK_INPUT" in *'"notebook_path"'*) check_path "$(json_get_string notebook_path || true)" ;; esac
    ;;
  Bash)
    # The fast path (header). Only `1` turns it off; it decides no verdict, it
    # only skips a parse that would have found nothing.
    if [ "${HARNESS_GUARD_NO_FASTPATH:-}" != 1 ] && fast_cannot_write; then exit 0; fi
    CMD="$(json_get_string command || true)"
    [ -z "$CMD" ] && exit 0
    # Quoted spans, heredoc bodies and backslash escapes are DATA, not shell
    # syntax. Masking them first is what stops a sed script's `|` or an arrow
    # inside an awk program from being read as an operator; see lib.sh. The
    # parser below runs against the masked text, and each candidate is unmasked
    # again before it is classified.
    MASKED="$(printf '%s' "$CMD" | mask_shell_quotes)"
    # Which paths this command would write, ASKED rather than re-derived. The
    # rules live in lib.sh's write_candidates - one parser, one place, the rule
    # .claude/agents/test-developer.md states for classify.sh - so a test that needs this answer can ask
    # for the same one the lock uses. The answer is a verdict line followed by
    # `TARGET` or `TARGET<TAB>ROLE` lines, target first so the filter below can
    # keep anchoring on the path.
    #
    # A relative path means nothing without the directory the shell is in when it
    # is written: `cd /tmp/scratch && rm -rf gate-logs` names no repo path at all,
    # and `rm src/main.ts; cd docs` deletes production code. So the command is cut
    # where its directory changes, starting in the session's cwd, which is not
    # always the root (HARNESS-035), and each target is judged in its own piece's.
    command_segments "$MASKED" "$SESSION_CWD"
    SEGMENTS=${#__lib_seg_dir[@]}
    ANSWER="$(write_candidates "$__lib_seg_text")"
    VERDICT="${ANSWER%%$'\n'*}"
    CANDIDATES="${ANSWER#*$'\n'}"
    [ "$CANDIDATES" = "$ANSWER" ] && CANDIDATES=""
    # `$` is NOT filtered out here. It was, silently, which made the ONE recipe
    # the harness pushes an agent towards in RED - mutate the production file,
    # watch the corrected test fail, revert - pass unchecked. A candidate whose
    # variable the command text assigns is resolved; one it does not is declined
    # and logged, which is what the guard already does with every other parse it
    # cannot believe. See lib.sh.
    # With more than one piece, each line gets its piece's number in front, from
    # the marks command_segments left, and the pieces keep the command's order.
    CANDIDATES="$(printf '%s\n' "$CANDIDATES" | grep -vE '^\s*$|^-|\*|^/dev/' \
      | if [ "$SEGMENTS" = 1 ]; then sort -u
        else awk '/^\035/ { n = substr($0, 2); next } { print n + 0 "\t" $0 }' | sort -u -t $'\t' -k1,1n -k2
        fi)"
    # A write command from which NOTHING could be parsed is the case an empty
    # candidate list cannot express on its own, and it is the one worth a trace:
    # before it existed, "the parser found nothing to judge" and "it found
    # candidates and every one was permitted" looked identical from outside.
    # The verdict is what separates them, so this fires when, and only when, the
    # command was a write and the filtered list is empty.
    if [ -z "$CANDIDATES" ]; then
      # The marks are writes themselves, so the verdict is asked for without them.
      if [ "$SEGMENTS" != 1 ]; then
        VERDICT="$(write_candidates "$MASKED")"; VERDICT=${VERDICT%%$'\n'*}
      fi
      [ "$VERDICT" = "W" ] && no_candidate "$CMD"
      exit 0
    fi
    # Read only when the masked command holds a `$` (HARNESS-129 C-3 step 2):
    # only resolve_vars uses it, every target and mutate.sh argument is a piece
    # of the masked command, and resolve_vars leaves `$`-free text unchanged.
    ASSIGNMENTS=""
    case "$MASKED" in *'$'*) ASSIGNMENTS="$(shell_assignments "$MASKED")" ;; esac
    # The FILE argument of a scripts/mutate.sh invocation, resolved the same way
    # so that `mutate.sh "$F"` is exempt for the same reason `mutate.sh src/a.ts`
    # is. Only that argument: the payload after `--` is judged normally. Asked
    # for only when the command names `mutate.sh`, which mutate_targets' grep
    # needs literally (C-3 step 3).
    EXEMPT=""
    case "$MASKED" in
      *mutate.sh*)
        while IFS= read -r m; do
          [ -n "$m" ] || continue
          m_resolved=$m
          case "$m" in *'$'*|*$'\r'*) m_resolved="$(resolve_vars "$m" "$ASSIGNMENTS")" ;; esac
          EXEMPT="$EXEMPT
$m_resolved"
        done <<< "$(mutate_targets "$MASKED")" ;;
    esac
    SEG=0; JUDGED=$'\n'
    while IFS= read -r candidate; do
      [ -z "$candidate" ] && continue
      if [ "$SEGMENTS" != 1 ]; then SEG=${candidate%%$'\t'*}; candidate=${candidate#*$'\t'}; fi
      CWD_KNOWN=${__lib_seg_known[SEG]}; CWD_PREFIX=${__lib_seg_dir[SEG]}
      # The same target in the same directory has the same answer: a loop written
      # out by hand is judged once, not once per `cd`.
      if [ "$CWD_KNOWN" = 1 ]; then
        case "$JUDGED" in *$'\n'"$CWD_PREFIX"$'\t'"$candidate"$'\n'*) continue ;; esac
        JUDGED+="$CWD_PREFIX"$'\t'"$candidate"$'\n'
      fi
      # The ROLE comes off FIRST - before resolution, before the exemption test
      # and before the plausibility test. $EXEMPT is an exact string compare
      # against the resolved mutate.sh argument, and a role left on the string
      # would silently un-exempt the one diagnostic this harness requires in RED.
      target="${candidate%%$'\t'*}"
      role="${candidate#*$'\t'}"
      [ "$role" = "$candidate" ] && role=""
      # Resolved before it is judged, so that `"$F"` is either a real path or an
      # honest decline. Still masked at this point, so a value carrying a quoted
      # space survives as one token. Called only for a target holding a `$`,
      # the function's own first test moved here so that the substitution is
      # not forked for nothing (C-3 step 4) - or a CR, which an MSYS `$( )`
      # deletes, so that a target holding one keeps exactly its old value.
      case "$target" in *'$'*|*$'\r'*) target="$(resolve_vars "$target" "$ASSIGNMENTS")" ;; esac
      case "
$EXEMPT" in *"
$target"*) continue ;; esac
      # Judged while still masked: a metacharacter that survives to here was
      # leaked by the parse rather than quoted by the author. An implausible
      # token means the parse failed, and a failed parse is inconclusive, not
      # a violation - see path_is_implausible in lib.sh.
      if path_is_implausible "$target"; then decline "$target"; continue; fi
      # Unmasked only when it holds one of the ten characters the masker writes
      # (C-3 step 5): unmask_shell_quotes maps those and nothing else. A CR
      # takes the old form too, for the same MSYS reason as above.
      case "$target" in
        *$'\001'*|*$'\002'*|*$'\003'*|*$'\004'*|*$'\005'*|*$'\006'*|*$'\007'*|*$'\010'*|*$'\016'*|*$'\017'*|*$'\r'*)
          target="$(printf '%s' "$target" | unmask_shell_quotes)" ;;
      esac
      # A restored candidate spanning a newline is not a filename; a guard that
      # cannot say what it is looking at does not block. Fail open, as ever.
      case "$target" in *$'\n'*) continue ;; esac
      # A DIRECTORY operand keeps its trailing slash through normalisation. It
      # is not cosmetic: `mv -t docs/ x` and `mv -t docs x` are different
      # questions for classify - only `docs/` matches the docs rule - so folding
      # them together would answer one of them with the other's category.
      SLASH=""; case "$target" in */) SLASH="/" ;; esac
      if path_is_absolute "$target"; then
        check_path "$target" "$role"
      elif [ "$CWD_KNOWN" = 1 ] && path_is_absolute "$CWD_PREFIX"; then
        # The shell is somewhere outside the root that the guard can name - a
        # sibling worktree, a scratch directory. The target is judged as the
        # absolute path it is, by whichever lock owns it (HARNESS-035).
        abs_norm "$CWD_PREFIX/$target" || continue
        check_path "$__lib_abs$SLASH" "$role"
      elif [ "$CWD_KNOWN" = 1 ]; then
        target="$(normalize_rel "${CWD_PREFIX:+$CWD_PREFIX/}$target")" || continue
        [ -n "$target" ] && target="$target$SLASH"
        check_path "$target" "$role"
      else
        unaccountable "$target"
      fi
    done <<< "$CANDIDATES"
    ;;
esac

exit 0
