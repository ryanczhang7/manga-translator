#!/usr/bin/env bash
# Stop hook: refuse to close a phase on assertion alone.
#
# It blocks on exactly one thing: the story is in GREEN or GATES and the gates
# have not been run since the story entered that phase. Everything else it has
# to say - a recorded failure, a gate the environment would not launch, code
# touched since the run - it says without blocking.
#
# That division is the second design. The first compared the gate stamp against
# file MTIMES, and under `/advance-story` - which ends every invocation
# mid-story by design - "a tracked file is newer than the stamp" is the normal
# state at the end of a phase. It fired at the end of GREEN on a screenshot a
# runner wrote during a deliberate mutation, and at the end of GATES on a gate
# Windows Smart App Control had refused to launch, and both times the only way
# to clear it was to re-run a two-minute suite to satisfy a hook whose own text
# offered "if you are intentionally stopping mid-story, say so explicitly" -
# which it could not read. A hook that can only be cleared by prose it cannot
# read is a hook that trains agents to re-run suites for nothing.
#
# The phase change is the right clock because it is what the obligation attaches
# to: a gate run after it judged this phase's code, and its result is already
# recorded in the story, where the next agent will read it. In GATES the
# obligation is a FULL run - `--fast` and `--gate` write this stamp too, and the
# phase whose whole job is the full suite must not be dischargeable by a subset.
#
# "The code the gates judge", for the warning about changed code, is what
# gated_stdin in lib.sh keeps: source, test, config and the harness's scripts and
# manifests - never docs, prompts, vendor, or anything .gitignore covers.
# Counting generated output would make the hook fire on its own exhaust.

set -uo pipefail
HOOK_INPUT="$(cat)"
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh" 2>/dev/null || exit 0

# Never loop on ourselves.
json_is_true stop_hook_active && exit 0

load_state
case "$PHASE" in GREEN|GATES) ;; *) exit 0 ;; esac

# --- whose story is this, anyway? --------------------------------------------
# PORTED from manga-translator (MT-032 C-5), which measured this downstream.
#
# `.claude/state/current-story.env` names ONE story for the whole tree, and this
# hook reads it with no notion of which session is asking. Measured there: a
# session on an unrelated branch was returned {"decision":"block"} and told to
# gate a story belonging to someone else's - a hard stop caused by another
# session's state, in a tree where two things running at once is the ordinary
# shape. An orchestrator that dispatches a subagent and then runs a script is
# two things in one tree.
#
# So the block NARROWS rather than disappears. On the story's own branch every
# block below is exactly as it was; on another branch the same text is said
# instead of enforced, naming both branches so the reader can tell whose
# obligation it is. Detection, not a lock: nothing here serialises anything.
#
# The branch comes from the state file, which `phase.sh set` writes from the
# story's frontmatter, so the two agree - and this hook has to run in trees
# where the story file is not there to read. Either side empty (a detached HEAD,
# a state file older than `phase.sh set`) means we cannot tell whose session
# this is, so it FAILS OPEN and behaves exactly as before.
CHECKOUT_BRANCH="$(git -C "$HARNESS_ROOT" branch --show-current 2>/dev/null || printf '')"
OTHER_SESSION=0
if [ -n "$CHECKOUT_BRANCH" ] && [ -n "${BRANCH:-}" ] && [ "$CHECKOUT_BRANCH" != "$BRANCH" ]; then
  OTHER_SESSION=1
fi

# --- a gate run already in flight (HARNESS-118) ------------------------------
# gates.sh writes the stamp at the END of a run, so while one is running the
# stamp is missing, older than the phase, or the previous partial run's - and
# every block below fired on it. Measured downstream (fantasy-world-builder,
# WORLD-055): six blocks in one 10-15 minute full run, each demanding the run
# that already held the lock, which a second run could not have taken.
#
# The record of a run in flight is the run lock (scripts/run-lock.sh,
# HARNESS-034): gates.sh takes <root>/.claude/state/run.lock before the first
# gate and releases it on EXIT; --list and --audit never take it. The helpers
# come from the hook's own tree, the lock from the tree being judged. Sourcing
# run-lock.sh only defines functions and two globals: nothing here takes,
# rewrites or releases the lock. Any doubt - no lock, no helpers, no numeric
# pid, a pid that is gone, a lock held by another command - is "not in
# flight", and the hook blocks exactly as before.
gate_run_in_flight() {
  local lock="$HARNESS_ROOT/.claude/state/run.lock" rl
  rl="$(dirname "${BASH_SOURCE[0]}")/../../scripts/run-lock.sh"
  [ -f "$lock" ] && [ -f "$rl" ] || return 1
  . "$rl" 2>/dev/null || return 1
  INFLIGHT_PID="$(run_lock_field "$lock" pid)"
  case "$INFLIGHT_PID" in ''|*[!0-9]*) return 1 ;; esac
  INFLIGHT_COMMAND="$(run_lock_field "$lock" command)"
  case "$INFLIGHT_COMMAND" in scripts/gates.sh|'scripts/gates.sh '*) ;; *) return 1 ;; esac
  run_lock_alive "$INFLIGHT_PID" || return 1
  INFLIGHT_STARTED="$(run_lock_field "$lock" started)"
  return 0
}

# --- a GREEN developer still running (HARNESS-160) ---------------------------
# HARNESS-159 read 190 blocks of this hook: 172 were never owed, and 47 were
# GREEN's orchestrator stopping while its own background feature-developer -
# which closes GREEN with the full gate run - was still working. The record of
# that is the runtime's, not anything an agent writes: in
# <transcript_path minus .jsonl>/subagents/, a pair agent-<id>.meta.json /
# agent-<id>.jsonl where the meta (one line of JSON) says
# "agentType":"feature-developer" and holds no "finished" key at all, the
# .jsonl was modified 0 to 60 seconds ago, and its first record's
# "timestamp" is strictly later, in whole UTC seconds, than the state file -
# the clock the stamp is already compared against. One such pair is enough; the
# first in glob order is named, in DEV_ID and DEV_DESCRIPTION.
#
# Any doubt is "not running" and the hook blocks exactly as before. Builtins
# first; with a candidate left, ONE stat for every file (and the awk of
# json_get_string for a transcript_path a plain read declines). No pipeline.
# It tests neither the phase nor the text: the call site in block() does.
#
# A limit accepted on 2026-12-09 (diff review round 1, finding 3): one session
# orchestrating two worktrees can have story Y's fresh feature-developer
# satisfy this for story X; X's block is then deferred to the first stop after
# Y's developer ends or goes quiet for 60 s, never lost, and the message names
# Y's developer - nothing the runtime records ties a developer to a story
# without trusting text an agent writes.
developer_still_running() {
  local tp dir m id meta extra all j first t rest out line now s sn i age
  local -a files=() stamps=() ids=() descs=() mt=()
  if json_plain transcript_path; then tp=$__json_plain; else tp="$(json_get_string transcript_path || true)"; fi
  case "$tp" in *?.jsonl) ;; *) return 1 ;; esac
  dir="${tp%.jsonl}/subagents"
  [ -d "$dir" ] || return 1
  for m in "$dir"/agent-*.meta.json; do
    [ -f "$m" ] || continue
    meta=""; extra=""; all=""
    # The file is read whole, to a NUL or to end of file. A zero status means
    # the read stopped at a NUL, wherever in the file it is, and that is a
    # doubt; end of file, non-zero, is the ordinary case. The first line, up to
    # the first LF, is the meta; the rest may hold only CR and LF, and anything
    # else in it is a doubt. One trailing CR is dropped from the meta.
    { IFS= read -r -d '' all && continue; } < "$m" 2>/dev/null
    meta="${all%%$'\n'*}"; extra="${all:${#meta}}"
    extra="${extra//[$'\r\n']/}"
    [ -z "$extra" ] || continue
    meta="${meta%$'\r'}"
    case "$meta" in '{'*'}') ;; *) continue ;; esac
    case "$meta" in *'"agentType":"feature-developer"'*) ;; *) continue ;; esac
    case "$meta" in *'"finished"'*) continue ;; esac
    id="${m##*/agent-}"; id="${id%.meta.json}"
    j="$dir/agent-$id.jsonl"
    [ -f "$j" ] || continue
    first=""
    { IFS= read -r first || [ -n "$first" ]; } < "$j" 2>/dev/null || continue
    case "$first" in *'"timestamp":"'*) ;; *) continue ;; esac
    t="${first#*\"timestamp\":\"}"
    rest="${t:19}"; rest="${rest%%\"*}"; t="${t:0:19}"
    case "$t" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]) ;; *) continue ;; esac
    case "$rest" in Z) ;; .*Z) case "${rest:1:${#rest}-2}" in ''|*[!0-9]*) continue ;; esac ;; *) continue ;; esac
    files+=("$j"); stamps+=("${t//[!0-9]/}"); ids+=("$id")
    t="${meta#*\"description\":\"}"
    if [ "$t" = "$meta" ]; then t=""; else t="${t%%\"*}"; fi
    case "$t" in ''|*\\*) t="no description" ;; esac
    descs+=("$t")
  done
  [ "${#files[@]}" -gt 0 ] || return 1
  out="$(stat -c %Y -- "$STATE_FILE" "${files[@]}" 2>/dev/null)" || return 1
  while IFS= read -r line; do
    case "$line" in ''|*[!0-9]*) return 1 ;; esac
    mt+=("$line")
  done <<<"$out"
  [ "${#mt[@]}" = $((${#files[@]} + 1)) ] || return 1
  printf -v now '%(%s)T' -1 2>/dev/null || return 1
  case "$now" in ''|*[!0-9]*) return 1 ;; esac
  TZ=UTC0 printf -v s '%(%Y-%m-%dT%H:%M:%S)T' "${mt[0]}" 2>/dev/null || return 1
  sn="${s//[!0-9]/}"
  case "$sn" in ''|*[!0-9]*) return 1 ;; esac
  for ((i = 0; i < ${#files[@]}; i++)); do
    age=$((now - mt[i + 1]))
    if [ "$age" -ge 0 ] && [ "$age" -le 60 ] && [ "${stamps[i]}" -gt "$sn" ]; then
      DEV_ID="${ids[i]}"; DEV_DESCRIPTION="${descs[i]}"
      return 0
    fi
  done
  return 1
}

block() {
  if gate_run_in_flight; then
    local partial=""
    if [ "$PHASE" = GATES ] && ! run_lock_full "$INFLIGHT_COMMAND"; then
      partial=" That run is partial, so it will not discharge GATES: a full bash scripts/gates.sh is still owed once it exits."
    fi
    warn "A gate run is in flight in this tree: pid ${INFLIGHT_PID}, started ${INFLIGHT_STARTED}: ${INFLIGHT_COMMAND}. Its record lands in the story when it exits, so there is nothing to run now - a second run would be refused by the run lock.${partial} If pid ${INFLIGHT_PID} is not that run, delete .claude/state/run.lock and run the gates.

Once it has exited, this is what stands:
$1"
  fi
  if [ "$OTHER_SESSION" = 1 ]; then
    warn "$1

Said rather than enforced: this checkout is on '${CHECKOUT_BRANCH}', and story ${STORY_ID} belongs on '${BRANCH}'. The harness keeps one active story per working tree, so that obligation is probably someone else's - another session, or the agent that dispatched you. If it is yours, check out '${BRANCH}' before running the gates, because gates.sh will refuse to record a run made from this branch."
  fi
  # HARNESS-160: GREEN's "before the phase" block only, and only on the
  # runtime's own record of an unfinished developer of this session.
  if [ "$PHASE" = GREEN ] && [ "${2:-}" = before-phase ] && developer_still_running; then
    warn "$1

Said rather than enforced: feature-developer ${DEV_ID} (${DEV_DESCRIPTION}) is still running in this session, launched after story ${STORY_ID} entered GREEN, and the record of its closing gate run lands in the story when it ends."
  fi
  printf '{"decision":"block","reason":"%s"}\n' "$(json_escape "$1")"
  exit 0
}

# A Stop hook has two registers: block, or say something and let go. This is the
# second. If a runner does not surface systemMessage the object still carries no
# `decision`, so the stop proceeds - the note is lost, never the loop.
warn() {
  printf '{"continue":true,"systemMessage":"%s"}\n' "$(json_escape "$1")"
  exit 0
}

# ONE awk that reads the file itself, not `grep | head -1 | cut | tr`. head -1
# leaves at the first line, the grep behind it dies of SIGPIPE, and pipefail
# makes the whole pipeline - and so this function - exit 141 for a key that was
# found. Every caller today takes the value and discards the status, so the
# defect is latent rather than live; the shape is the thing being removed.
stamp_value() { awk 'BEGIN { k = "^" ARGV[1] "="; ARGV[1] = "" } !h && $0 ~ k { h = 1; sub(/^[^=]*=/, ""); gsub(/[[:space:]]/, ""); print } END { exit !h }' "$1" "$GATE_STAMP" 2>/dev/null; }

# --- the one thing it blocks -------------------------------------------------

if [ ! -f "$GATE_STAMP" ]; then
  block "The gate suite has not been run for story ${STORY_ID} at all.

  bash scripts/gates.sh                             in GATES: the full run, recorded in the story
  bash scripts/attest.sh -- bash scripts/gates.sh   in GREEN: the one full run that closes it

A phase does not close on the claim that the code is fine."
fi

# In GATES the clock is a stand-in for "has this phase's code been judged"
# (HARNESS-134). GREEN now closes with the full run, made before the phase
# change; it stands in GATES when the stamp says FULL=yes and its TREE is the
# gate tree hash of the tree as it is now. Any doubt - another phase, a partial
# run, no TREE line, an unavailable hash on either side, a tree that moved -
# falls through to the block. The hash is computed only here, so no other stop
# pays for it. GREEN is excluded on purpose: on a return from GATES to GREEN the
# code is about to change.
full_run_stands() {
  local t now
  [ "$PHASE" = GATES ] && [ "$(stamp_value FULL)" = yes ] || return 1
  t="$(stamp_value TREE)"
  case "$t" in ''|unavailable) return 1 ;; esac
  # Bounded below the Stop hook's 20 s (settings.json): a hash that does not
  # come back in time, fails or prints nothing is unavailable, and blocks.
  # `timeout` cannot call a shell function, so a child shell re-sources lib.sh;
  # on TERM it removes the temporary index gate_tree_hash names after its $$.
  # Without `timeout` (stock macOS) the fallback call below is unbounded.
  if command -v timeout >/dev/null 2>&1; then
    now="$(timeout 12 bash -c 'trap '\''rm -f "${HARNESS_ROOT:?}/.claude/state/.tree-index.$$"; exit 143'\'' TERM
      . "$1" && set_harness_root "$2" && gate_tree_hash' _ \
      "$(dirname "${BASH_SOURCE[0]}")/lib.sh" "$HARNESS_ROOT" 2>/dev/null)" || return 1
  else
    now="$(gate_tree_hash 2>/dev/null)" || return 1
  fi
  [ -n "$now" ] && [ "$now" = "$t" ]
}

if [ ! "$GATE_STAMP" -nt "$STATE_FILE" ] && ! full_run_stands; then
  block "The last gate run for story ${STORY_ID} happened before the story entered ${PHASE}, so nothing has judged the code this phase produced. Run the gates:

  bash scripts/gates.sh                             in GATES: the full run, recorded in the story
  bash scripts/attest.sh -- bash scripts/gates.sh   in GREEN: the one full run that closes it" before-phase
fi

if [ "$PHASE" = "GATES" ] && [ "$(stamp_value FULL)" = "no" ]; then
  block "The last gate run for story ${STORY_ID} was a partial one - --fast, --gate or --required. GATES is the phase the full suite exists for, and a partial run is not recorded in the story because it is not evidence of anything:

  bash scripts/gates.sh"
fi

# --- everything else is said, not enforced ----------------------------------

note=""
case "$(stamp_value RESULT)" in
  blocked)
    # ## Notes, never ## Gate results: gates.sh rewrites that section on every
    # run, so evidence put there is evidence with an expiry date - and the
    # non-negotiables say nobody but gates.sh writes it. check-boundaries.sh
    # greps the whole story for these lines, so pointing here at the section
    # that loses them would never have complained until it mattered.
    note="The last gate run for story ${STORY_ID} reported BLOCKED: the environment refused to launch a required gate, so it neither passed nor failed. Neither \"fix it\" nor \"back to RED\" applies. Record it in the story's ## Notes as a PO decision with the log line quoted, on one line carrying the gate id and the words 'pending CI', take the story to REVIEW with that gate pending, and do not call it DONE until the PR's CI run for that gate is quoted in ## Notes on a line carrying the gate id and the run URL." ;;
  fail)
    note="The last gate run for story ${STORY_ID} FAILED, and that result is recorded in the story. Fix the cause, or - if the failure means a test is wrong - return the story to RED and say so in ## Regressions. Do not weaken the test." ;;
esac

# Deliberately not a block. An orchestrator mutating production code to check
# the suite discriminates, then reverting it, has touched a tracked file after
# the gate run on purpose, and the revert is the point.
newer="$(code_changed_since "$GATE_STAMP")"
if [ -n "$newer" ]; then
  note="${note:+$note

}Code the gates judge has changed since that run (e.g. ${newer}). If the change was a deliberate probe you reverted, nothing to do. If it was real, the recorded run no longer describes this tree - and check-boundaries.sh will say so on the PR, because the record carries a hash of the code it ran against."
fi

[ -z "$note" ] && exit 0
warn "$note"
