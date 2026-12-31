#!/usr/bin/env bash
# Story phase control. The one supported way to move a story through the
# RED -> GREEN -> GATES cycle. Writes both the machine state the hooks read and
# the human-readable frontmatter in the story file, so the two cannot drift.
#
#   bash scripts/phase.sh show
#   bash scripts/phase.sh set  WORLD-014 RED [--force]
#   bash scripts/phase.sh clear
#   bash scripts/phase.sh board
#
# `set` refuses to move a story past PLANNED while any story in its
# `depends_on` is not DONE, or while the checkout is not on the story's branch.
# Inside Claude Code it also refuses when nothing shows that the phase guard ran in
# this session within the last 15 minutes.
# `set <id> DONE` refuses a story whose ## Deferred verifications has an entry with
# neither a pasted result nor a waiver.
# `set <id> DONE` also refuses a story whose recorded gate run left a gate BLOCKED
# while no line of the story carries that gate's id and a URL.
# Each refusal can be overridden with --force, which prints what was overridden
# so that the override is visible in the transcript.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE="$ROOT/.claude/state/current-story.env"
STORIES="$ROOT/docs/backlog/stories"
PHASES="$ROOT/.claude/harness/phases.conf"

export CLAUDE_PROJECT_DIR="$ROOT"
. "$ROOT/.claude/hooks/lib.sh"

die() { printf 'error: %s\n' "$1" >&2; exit 1; }

# Exact comparison, never a regex: `GREEN.` matched the GREEN row, was written
# into the state file, and phase_allows - finding no row for it - fell back to
# "unknown phase, do not block". The lock off, by typo.
valid_phase() {
  awk -F'|' -v p="$1" '
    /^[[:space:]]*(#|$)/ { next }
    { t = $1; gsub(/^[ \t]+|[ \t]+$/, "", t); if (t == p) { found = 1; exit } }
    END { exit !found }' "$PHASES"
}

status_for_phase() {
  case "$1" in
    PLANNED)            printf 'todo' ;;
    RED|GREEN|GATES|SCAFFOLD) printf 'in-progress' ;;
    REVIEW)             printf 'in-review' ;;
    DONE)               printf 'done' ;;
    *)                  printf 'todo' ;;
  esac
}

frontmatter() { frontmatter_value "$1" "$2"; }   # lib.sh

# awk to a temp file, not `sed -i`: the in-place flag takes no suffix on GNU
# sed and a mandatory one on BSD sed, so on macOS the old form silently did
# nothing and the frontmatter and the state file - which "cannot drift" -
# drifted. Only the frontmatter is touched: the first block between the two
# `---` lines, never a `phase:` that happens to appear in the body.
set_frontmatter() { # <file> <key> <value>
  local f="$1" tmp="$1.tmp"
  K="$2" V="$3" awk '
    BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"]; fence = 0; done = 0 }
    /^---[[:space:]]*$/ {
      fence++
      if (fence == 2 && !done) { print k ": " v; done = 1 }
      print; next
    }
    fence == 1 && !done && index($0, k ":") == 1 { print k ": " v; done = 1; next }
    { print }' "$f" > "$tmp" && mv "$tmp" "$f"
}

# story_deps <file>   The ids in depends_on, space-separated.
story_deps() { frontmatter_list "$1" depends_on; }   # lib.sh

# Whether the phase guard ran in this session (HARNESS-163). It leaves one empty
# file per session id, outside the tree, on every call it is started for.
#
# guard_alive_reading   Sets guard_age to the stamp's age in seconds ('' when it
# has none) and guard_why to '' when that is fresh, else to the reason it is not.
# The same function as in scripts/doctor.sh, which cannot source lib.sh: change
# both, or doctor and `set` give two answers about one stamp.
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

# guard_alive_check <id> <phase> <force>
# Only inside Claude Code: a terminal and CI have no guard to look for. The
# message is read by an agent, so it says to stop, and leaves --force to the user.
guard_alive_check() {
  [ "${CLAUDECODE:-}" = 1 ] || return 0
  local guard_age guard_why
  guard_alive_reading
  [ -n "$guard_why" ] || return 0
  if [ "$3" = 1 ]; then
    printf 'warning: --force overrides the guard check (%s)\n' "$guard_why"
    return 0
  fi
  die "no sign that the phase guard ran before this command: $guard_why. Nothing was changed.
When the phase lock is on, every Write, Edit and Bash call passes through .claude/hooks/phase-guard.sh first, and each run leaves a stamp for the session. No fresh stamp means the lock may be off in this session. Stop and tell the user. bash scripts/doctor.sh names what to look for, in its guard row. If this command waited more than 15 minutes for approval, run it again.
The user may decide to go on:  bash scripts/phase.sh set $1 $2 --force"
}

# guard_transition <id> <file> <target-phase> <branch> <force>
# The checks that make `depends_on` and `branch` mean something. Refuse rather
# than warn: the next agent starts with an empty context and will trust
# whatever state this writes.
guard_transition() {
  local id="$1" file="$2" phase="$3" branch="$4" force="$5"
  case "$phase" in PLANNED|DONE) return 0 ;; esac

  local d dp blocked=""
  for d in $(story_deps "$file"); do
    if [ ! -f "$STORIES/$d.md" ]; then blocked="$blocked $d (no story file)"; continue; fi
    dp="$(frontmatter "$STORIES/$d.md" phase)"
    [ "$dp" = "DONE" ] || blocked="$blocked $d ($dp)"
  done
  if [ -n "$blocked" ]; then
    if [ "$force" = 1 ]; then
      printf 'warning: --force overrides unmet dependencies:%s\n' "$blocked"
    else
      die "$id depends on stories that are not DONE:$blocked
Finish them first. If starting anyway is a deliberate decision, record why in the
story's ## Notes and run:  bash scripts/phase.sh set $id $phase --force"
    fi
  fi

  local cur
  cur="$(git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  if [ -n "$cur" ] && [ "$cur" != "$branch" ]; then
    if [ "$force" = 1 ]; then
      printf 'warning: --force overrides branch check (on %s, story expects %s)\n' "$cur" "$branch"
    else
      die "checkout is on '$cur' but $id belongs on '$branch'.
  git checkout -b $branch        # first time
  git checkout $branch           # if it already exists
If working on '$cur' is deliberate:  bash scripts/phase.sh set $id $phase --force"
    fi
  fi
}

# deferred_check <id> <file> <phase> <force>
# DONE is the last time anything reads a promise in ## Deferred verifications
# (HARNESS-176): one owned by REVIEW was only noted on the pull request. Asked
# whatever phase the story is in, and of the file on disk, so a result pasted a
# moment ago counts. What an entry is, and what counts, is dv_verdicts' to say.
deferred_check() {
  [ "$3" = DONE ] || return 0
  local kind id owner result ids="" what="" how=""
  local block='A block is a line that begins with three backticks or three tildes, or a line indented by exactly four spaces.'
  while IFS=$'\t' read -r kind id owner result _; do
    case "$kind" in
      unsplit)
        what='## Deferred verifications could not be split into its entries, so none was judged'
        how='The entries are written to .claude/state/check-boundaries while they are judged: check that it is a directory and can be written to.'
        break ;;
      fence)
        what='a fence in ## Deferred verifications is never closed, or another is opened inside it, so no entry was judged'
        how='Close the fence; where the pasted text has fence lines of its own, put it in a longer fence.' ;;
      entry)
        [ "$result" = none ] || continue
        ids="${ids:+$ids, }$id"
        what="## Deferred verifications has no result and no waiver for $ids"
        how="Paste each result as a block inside its own entry, below a line that begins **DV-<n> with that entry's number, or write WAIVED with the reason in that entry. $block" ;;
      whole)   # it has no id, so the result is one field earlier
        [ "$owner" = none ] || continue
        what='## Deferred verifications has no result and no waiver'
        how="Paste the result as a block in that section, or write WAIVED with the reason. $block A story that deferred nothing leaves the section empty." ;;
    esac
  done <<< "$(dv_verdicts "$2" 2>/dev/null)"
  [ -n "$what" ] || return 0
  if [ "$4" = 1 ]; then
    printf 'warning: --force overrides the deferred verifications check (%s)\n' "$what"
    return 0
  fi
  die "$1 cannot be set to DONE: $what. Nothing was changed.
$how The story file is read as it is on disk, so nothing has to be committed first.
If closing the story anyway is a deliberate decision, record why in its ## Notes. The user may decide to go on:  bash scripts/phase.sh set $1 DONE --force"
}

# pending_ci_check <id> <file> <phase> <force> <type>
# A gate the environment would not start has run nowhere until CI ran it, and
# DONE is the last time anything asks (HARNESS-177): at REVIEW, "pending CI" is
# enough. Asked whatever phase the story is in, and of the file on disk. A spike
# owes no gate record. What counts as a quoted run is blocked_gate_verdicts' to say.
pending_ci_check() {
  [ "$3" = DONE ] || return 0
  [ "$5" != spike ] || return 0
  local kind gate ran gates="" what="" how=""
  while IFS=$'\t' read -r kind gate _ ran; do
    case "$kind:$ran" in
      unnamed:*)
        what='## Gate results says blocked and no BLOCKED line in it names a gate, so no gate was judged'
        how="That record is written by bash scripts/gates.sh and never by hand: run it again on the story's branch." ;;
      gate:norun)
        gates="${gates:+$gates, }$gate"
        what="the story quotes no CI run for $gates, which its recorded gate run left BLOCKED"
        how="Quote the pull request's CI run in ## Notes: for each gate, one line that carries the gate id and the run's URL." ;;
    esac
  done <<< "$(blocked_gate_verdicts "$2" 2>/dev/null)"
  [ -n "$what" ] || return 0
  if [ "$4" = 1 ]; then
    printf 'warning: --force overrides the pending CI check (%s)\n' "$what"
    return 0
  fi
  die "$1 cannot be set to DONE: $what. Nothing was changed.
$how The story file is read as it is on disk, so nothing has to be committed first.
If closing the story anyway is a deliberate decision, record why in its ## Notes. The user may decide to go on:  bash scripts/phase.sh set $1 DONE --force"
}

cmd_show() {
  if [ ! -f "$STATE" ]; then
    printf 'No active story. The phase lock is off.\n'
    return 0
  fi
  printf 'Active story\n------------\n'
  sed -e 's/^/  /' "$STATE"
  local id phase
  id=$(grep -E '^STORY_ID=' "$STATE" | cut -d= -f2-)
  phase=$(grep -E '^PHASE=' "$STATE" | cut -d= -f2-)
  printf '\nWrites allowed in %s:\n  %s\n' "$phase" \
    "$(grep -E "^[[:space:]]*$phase[[:space:]]*\|" "$PHASES" | awk -F'|' '{gsub(/^ +| +$/,"",$2); print $2}')"
  if [ -f "$STORIES/$id.md" ]; then
    printf '\nStory: docs/backlog/stories/%s.md\n' "$id"
    local rec; rec="$(bash "$ROOT/scripts/plan.sh" next "$id" 2>/dev/null)"
    if [ -n "$rec" ]; then
      printf '\nNext:  %s\n       %s\n' "$(printf '%s' "$rec" | cut -f1)" "$(printf '%s' "$rec" | cut -f2-)"
      printf '\nModel for %s: %s   (plan only — record what the dispatch RESOLVED to)\n' "$phase" \
        "$(bash "$ROOT/scripts/plan.sh" models "$id" 2>/dev/null | awk -F'\t' -v p="$phase" '$1 == p { print $3 }')"
    fi
  fi
}

# The recommended command for a story, from scripts/plan.sh. Board and show
# both carry it so that "which one do I run" is answered where the question is
# actually asked, rather than being asked of a person every time.
recommended() { # <id>
  bash "$ROOT/scripts/plan.sh" next "$1" 2>/dev/null | cut -f1
}

cmd_board() {
  printf '%-14s %-12s %-10s %-16s %s\n' ID PHASE STATUS NEXT TITLE
  printf '%-14s %-12s %-10s %-16s %s\n' -------------- ------------ ---------- ---------------- ------------------------
  for f in "$STORIES"/*.md; do
    [ -e "$f" ] || continue
    local id; id="$(frontmatter "$f" id)"
    printf '%-14s %-12s %-10s %-16s %s\n' \
      "$id" "$(frontmatter "$f" phase)" \
      "$(frontmatter "$f" status)" "$(recommended "$id")" "$(frontmatter "$f" title)"
  done
  printf '\nWhy, and the model plan for one story:  bash scripts/plan.sh <id>\n'
}

cmd_set() {
  local id="${1:-}" phase="${2:-}" force=0
  [ "${3:-}" = "--force" ] && force=1
  [ -n "$id" ] && [ -n "$phase" ] || die "usage: phase.sh set <story-id> <PHASE> [--force]"
  phase="$(printf '%s' "$phase" | tr 'a-z' 'A-Z')"
  valid_phase "$phase" || die "unknown phase '$phase'. Known: $(awk -F'|' '!/^#|^$/{gsub(/ /,"",$1); printf "%s ", $1}' "$PHASES")"
  valid_story_id "$id" || die "story id '$id' is not one path component: an id is letters, digits, '.', '_' or '-', and starts with a letter or digit"

  local file="$STORIES/$id.md"
  [ -f "$file" ] || die "no story file at docs/backlog/stories/$id.md — create it first (scripts/new-story.sh)"

  local slug type branch
  slug="$(frontmatter "$file" slug)"
  [ -z "$slug" ] && slug="$(frontmatter "$file" title | tr 'A-Z' 'a-z' | tr -cs 'a-z0-9' '-' | sed -e 's/^-//' -e 's/-$//' | cut -c1-40)"
  type="$(frontmatter "$file" type)"; [ -z "$type" ] && type="feature"
  branch="$(frontmatter "$file" branch)"; [ -z "$branch" ] && branch="story/$id-$slug"

  guard_alive_check "$id" "$phase" "$force"
  guard_transition "$id" "$file" "$phase" "$branch" "$force"
  deferred_check "$id" "$file" "$phase" "$force"
  pending_ci_check "$id" "$file" "$phase" "$force" "$type"

  mkdir -p "$(dirname "$STATE")"
  cat > "$STATE" <<EOF
# Written by scripts/phase.sh — do not edit by hand.
STORY_ID=$id
STORY_SLUG=$slug
STORY_TYPE=$type
PHASE=$phase
BRANCH=$branch
UPDATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF

  set_frontmatter "$file" phase "$phase"
  set_frontmatter "$file" status "$(status_for_phase "$phase")"
  set_frontmatter "$file" branch "$branch"

  printf '%s -> %s\n' "$id" "$phase"
  printf 'writes allowed: %s\n' \
    "$(grep -E "^[[:space:]]*$phase[[:space:]]*\|" "$PHASES" | awk -F'|' '{gsub(/^ +| +$/,"",$2); print $2}')"

  # Closing a story is when the next one is chosen, so the report that answers
  # "what next, and what alongside" is printed here (HARNESS-018). The phase is
  # already written, so a failure in plan.sh must not fail the phase change.
  #
  # Closing a story is also when its worktree and branch become finished, so
  # tidy.sh's census comes first (HARNESS-066). Report mode only: nothing is
  # applied from here. Only a census line from a tidy that exited 0 is
  # printed - tidy's own error line also begins `tidy:` - and a tidy that
  # fails adds nothing and does not fail the phase change.
  if [ "$phase" = DONE ]; then
    local tidy_out census=""
    if tidy_out="$( cd "$ROOT" && bash "$ROOT/scripts/tidy.sh" 2>/dev/null )"; then
      census="$(awk '/^tidy: [0-9]+ worktree\(s\), [0-9]+ removable, [0-9]+ kept; [0-9]+ merged branch\(es\) deletable$/ { l = $0 } END { print l }' <<<"$tidy_out")"
    fi
    if [ -n "$census" ]; then
      printf '%s\n' "$census"
      awk '{ r = $4; m = $8; sub(/,/, "", r); if (r + m > 0) print "tidy: run bash scripts/tidy.sh --apply to remove them" }' <<<"$census"
    fi
    printf '\n'
    bash "$ROOT/scripts/plan.sh" after "$id" || true
  fi
}

cmd_clear() {
  rm -f "$STATE"
  printf 'Cleared. No active story; the phase lock is off.\n'
}

case "${1:-show}" in
  show)  cmd_show ;;
  board) cmd_board ;;
  set)   shift; cmd_set "$@" ;;
  clear) cmd_clear ;;
  *)     die "usage: phase.sh {show|board|set <id> <PHASE>|clear}" ;;
esac
