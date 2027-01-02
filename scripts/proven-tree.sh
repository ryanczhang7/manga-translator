#!/usr/bin/env bash
# May a run be skipped? Only when a passing pull request run proved its tree, or
# when nothing but backlog documents changed.
#
#   bash scripts/proven-tree.sh record   # in a pull_request run
#   bash scripts/proven-tree.sh check    # in a push or a pull_request run
#
#   exit 0  always, except
#   exit 2  usage (no subcommand, an unknown one, or any argument after it)
#
# The answer is an output a later step or job reads, never an exit status: an
# error here must cost a full run, never a failed job and never a skip
# (HARNESS-127, Contract C-1).
#
# record   In a `pull_request` run, writes the marker
#          .claude/state/proven-tree/proven-tree-<T>, holding the tree <T> of
#          the checkout (`git rev-parse 'HEAD^{tree}'`, GitHub's merge of head
#          into base) and a newline, and appends `name=proven-tree-<T>` and
#          `path=<that file>` to GITHUB_OUTPUT. The workflow uploads the file
#          as an artifact of that name. Any other event: records nothing.
#          The marker says only "a pull request run saw this tree". Where only
#          backlog documents changed it records nothing: the gates were skipped,
#          and a marker would claim they passed.
#
# documents only (HARNESS-187): at least one path changed between HEAD^1 and
#          HEAD, and each begins `docs/backlog/` and ends `.md`. The harness's
#          gates read none of those, so `check` answers `proven=true` without the
#          API: on `pull_request`, when HEAD is GITHUB_SHA and has two parents;
#          on `push`, after conditions 1 and 2 below, when the event's `before`
#          is HEAD^1, so the push holds nothing else. PROVEN_TREE_FULL_ON wins,
#          for a project whose gates do read them.
#          Any other `pull_request` run is `proven=false`.
#
# check    In a `push` run, appends `proven=true` to GITHUB_OUTPUT only when
#          every condition below holds, in this order; the first that does not
#          prints its reason and writes `proven=false` (C-3):
#            1. the event is push; GITHUB_REPOSITORY, GITHUB_SHA and
#               GITHUB_WORKFLOW_REF are set; HEAD is GITHUB_SHA; GITHUB_OUTPUT
#               is writable (checked without creating anything);
#            2. HEAD^1 resolves, and `paths.conf` is whole (`rules_whole`, lib.sh),
#               and no path changed against it is always-full:
#               under .github/, a `manifest` by paths.conf, a toolchain file,
#               or a match for a pattern in PROVEN_TREE_FULL_ON (C-4). For a
#               rebase merge HEAD^1 is the previous landed commit, so this reads
#               only the last commit's diff: a project that rebase-merges should
#               not rely on it for cache seeding after a lockfile, toolchain or
#               workflow change (the tree itself is still proven);
#            3. gh is on PATH, and the API says: exactly one merged pull request
#               has GITHUB_SHA as its merge commit, with head H; an unexpired
#               artifact proven-tree-<T> exists; and one of the first ten runs
#               it names is a completed, successful pull_request run of head H
#               in this workflow's file. The run's conclusion is the verdict of
#               every job in it; the marker never says the run passed.
#
# PROVEN_TREE_FULL_ON   space-separated bash `case` patterns, matched against
#                       the whole repository-relative path of each changed file.
#
# bash, awk, git and gh only: `gh api --jq` is built into gh, so no jq binary.

set -uo pipefail

D='—'
usage() {
  printf 'usage: bash scripts/proven-tree.sh record|check\n' >&2
  exit 2
}
[ "$#" -eq 1 ] || usage
case "$1" in record|check) SUB="$1" ;; *) usage ;; esac

# Resolved before the `cd` below: BASH_SOURCE may be relative to the caller.
SELF_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)" || SELF_ROOT=""

# out_ok   GITHUB_OUTPUT names a file this job can append to. Creates nothing.
OUT_WHY=""
out_ok() {
  local f="${GITHUB_OUTPUT-}" d
  if [ -z "$f" ]; then OUT_WHY="GITHUB_OUTPUT is unset"; return 1; fi
  if [ -e "$f" ]; then
    [ ! -d "$f" ] && [ -w "$f" ] && return 0
  else
    d="$(dirname "$f")"
    [ -d "$d" ] && [ -w "$d" ] && return 0
  fi
  OUT_WHY="GITHUB_OUTPUT is not writable"
  return 1
}

# docs_only   True when only backlog documents changed; DOCS := their paths. Git is
# told to list a submodule even where its `ignore` setting hides it.
docs_only() {
  local list p
  DOCS=()
  list="$(git diff -z --no-renames --ignore-submodules=none --name-only 'HEAD^1' HEAD 2>/dev/null | tr '\0' '\n')" || return 1
  [ -n "$list" ] || return 1
  while IFS= read -r p; do
    case "$p" in docs/backlog/*.md) DOCS+=("$p") ;; *) return 1 ;; esac
  done <<< "$list"
}

# --- record --------------------------------------------------------------------

not_recorded() { printf 'proven-tree: not recorded %s %s\n' "$D" "$1"; exit 0; }

if [ "$SUB" = record ]; then
  ev="${GITHUB_EVENT_NAME-}"
  [ "$ev" = pull_request ] || not_recorded "record runs only on pull_request, not $ev"
  out_ok || not_recorded "$OUT_WHY"
  top="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -n "$top" ] \
    || not_recorded "not a git checkout"
  cd "$top" || not_recorded "not a git checkout"
  docs_only && not_recorded "only backlog documents changed, and no gate runs for those"
  t="$(git rev-parse 'HEAD^{tree}' 2>/dev/null)" || not_recorded "cannot read HEAD's tree"
  [[ "$t" =~ ^[0-9a-f]{40}$ ]] || not_recorded "cannot read HEAD's tree"
  rel=".claude/state/proven-tree/proven-tree-$t"
  mkdir -p ".claude/state/proven-tree" 2>/dev/null && printf '%s\n' "$t" > "$rel" 2>/dev/null \
    || not_recorded "cannot write $rel"
  printf 'name=proven-tree-%s\npath=%s\n' "$t" "$rel" >> "$GITHUB_OUTPUT" \
    || not_recorded "cannot append to GITHUB_OUTPUT"
  printf 'proven-tree: recorded %s tree %s, artifact proven-tree-%s\n' "$D" "$t" "$t"
  exit 0
fi

# --- check ---------------------------------------------------------------------

CAN_WRITE=0
out_ok && CAN_WRITE=1

full() {
  printf 'proven-tree: full %s %s\n' "$D" "$1"
  [ "$CAN_WRITE" = 1 ] && printf 'proven=false\n' >> "$GITHUB_OUTPUT"
  exit 0
}

# full_on <path>   Answers full, and ends, when PROVEN_TREE_FULL_ON matches it.
full_on() {
  local pat
  set -f
  for pat in ${PROVEN_TREE_FULL_ON-}; do
    # Unquoted on purpose: the pattern is meant to glob.
    case "$1" in $pat) full "always-full path $1: matches PROVEN_TREE_FULL_ON" ;; esac
  done
  set +f
}

docs_proven() {
  printf 'proven-tree: proven %s only backlog documents changed (%s path(s))\n' "$D" "${#DOCS[@]}"
  printf 'proven=true\n' >> "$GITHUB_OUTPUT"
  exit 0
}

# 1. The event and the checkout.
ev="${GITHUB_EVENT_NAME-}"
if [ "$ev" = pull_request ] && [ "$CAN_WRITE" = 1 ] \
   && git rev-parse --verify -q 'HEAD^2' >/dev/null 2>&1 \
   && ! git rev-parse --verify -q 'HEAD^3' >/dev/null 2>&1 \
   && [ "$(git rev-parse HEAD 2>/dev/null)" = "${GITHUB_SHA-}" ] && docs_only; then
  for p in "${DOCS[@]}"; do full_on "$p"; done
  docs_proven
fi
[ "$ev" = push ] || full "GITHUB_EVENT_NAME is $ev, not push"
for v in GITHUB_REPOSITORY GITHUB_SHA GITHUB_WORKFLOW_REF; do
  [ -n "${!v-}" ] || full "$v is unset"
done
REPO="$GITHUB_REPOSITORY"
SHA="$GITHUB_SHA"
top="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -n "$top" ] && cd "$top" \
  || full "not a git checkout"
head="$(git rev-parse --verify -q HEAD 2>/dev/null)" || head=""
[ -n "$head" ] && [ "$head" = "$SHA" ] || full "GITHUB_SHA is not HEAD"
[ "$CAN_WRITE" = 1 ] || full "$OUT_WHY"

# 2. The diff against the first parent names no always-full path (C-4).
git rev-parse --verify -q 'HEAD^1' >/dev/null 2>&1 || full "HEAD has no parent in this checkout"
T="$(git rev-parse 'HEAD^{tree}' 2>/dev/null)" || T=""
[[ "$T" =~ ^[0-9a-f]{40}$ ]] || full "cannot read HEAD's tree"

# The manifest rule is paths.conf's, asked through lib.sh's classify_stdin,
# loaded as selftest-needed.sh loads it: probed in a subshell first, so a
# library that will not load is a reason, not the end of this script.
[ -n "$SELF_ROOT" ] || full "cannot locate the harness this script belongs to"
export CLAUDE_PROJECT_DIR="$SELF_ROOT"
LIB="$SELF_ROOT/.claude/hooks/lib.sh"
[ -f "$LIB" ] || full "cannot load $LIB"
( . "$LIB" ) >/dev/null || full "cannot load $LIB"
. "$LIB" >/dev/null
declare -F classify_stdin >/dev/null || full "$LIB defines no classify_stdin"
RULES="${HARNESS_DIR:-$SELF_ROOT/.claude/harness}/paths.conf"
[ -r "$RULES" ] || full "cannot classify the changed paths: no $RULES"
rules_whole "$RULES" \
  || full "cannot classify the changed paths: $RULES is empty, cut short or unreadable: it must hold a \`test\` rule and the rule \`docs | **/*.md\`"

# -z: no name is C-quoted. The `tr` sits inside the substitution so that
# pipefail carries git's failure to the reason.
changed="$(git diff -z --no-renames --name-only 'HEAD^1' HEAD 2>/dev/null | tr '\0' '\n')" \
  || full "git diff against HEAD^1 failed"
if [ -n "$changed" ]; then
  # One category per changed path, in diff order.
  cats="$(printf '%s\n' "$changed" | classify_stdin)" \
    || full "cannot classify the changed paths: classify_stdin failed"
  n_changed="$(printf '%s\n' "$changed" | awk 'END { print NR }')"
  n_cats="$(printf '%s\n' "$cats" | awk 'END { print NR }')"
  [ "$n_changed" = "$n_cats" ] || full "cannot classify the changed paths: classify_stdin failed"
  while IFS= read -r line; do
    cat="${line%%$'\t'*}"
    p="${line#*$'\t'}"
    case "$p" in .github/*) full "always-full path $p: under .github/" ;; esac
    [ "$cat" = manifest ] && full "always-full path $p: a manifest"
    case "${p##*/}" in
      rust-toolchain|rust-toolchain.toml|.nvmrc|.node-version|.python-version|.tool-versions|go.mod|go.sum|requirements*.txt)
        full "always-full path $p: a toolchain file" ;;
    esac
    full_on "$p"
  done <<< "$cats"
fi

# Documents only, and the push holds nothing before HEAD. Two `before`s, or one
# that is not a whole sha, do not match. In a commit message the quotes are
# escaped, so text there is not read as the field.
before="$(grep -oE '"before"[[:space:]]*:[[:space:]]*"[^"]*"' "${GITHUB_EVENT_PATH:-/dev/null}" 2>/dev/null)"
if [[ "$before" =~ ^\"before\"[[:space:]]*:[[:space:]]*\"([0-9a-f]{40})\"$ ]] \
   && [ "${BASH_REMATCH[1]}" = "$(git rev-parse 'HEAD^1' 2>/dev/null)" ] && docs_only; then
  docs_proven
fi

# 3. The API: the pull request, the marker, the run.
command -v gh >/dev/null 2>&1 || full "gh is not on PATH"

# api <call> <endpoint> <filter>   Sets ANS to what gh printed; a non-zero exit
# is the reason.
api() {
  local rc
  ANS="$(gh api "$2" --jq "$3")"
  rc=$?
  [ "$rc" = 0 ] || full "the $1 lookup failed: gh exited $rc"
}
unexpected() { full "the $1 lookup printed an unexpected answer"; }

api "pull request" "repos/$REPO/commits/$SHA/pulls" \
  ".[] | select(.merged_at != null and .merge_commit_sha == \"$SHA\") | .head.sha"
[ -n "$ANS" ] || full "no merged pull request has HEAD as its merge commit"
[[ "$ANS" =~ ^[0-9a-f]{40}$ ]] || unexpected "pull request"
H="$ANS"

api marker "repos/$REPO/actions/artifacts?name=proven-tree-$T&per_page=100" \
  '.artifacts[] | select(.expired == false) | .workflow_run.id'
[ -n "$ANS" ] || full "no unexpired artifact named proven-tree-$T"
ids=()
while IFS= read -r id; do
  [[ "$id" =~ ^[0-9]+$ ]] || unexpected marker
  ids+=("$id")
done <<< "$ANS"

WF="${GITHUB_WORKFLOW_REF#"$REPO/"}"
WF="${WF%%@*}"
TAB=$'\t'
why=""
k=0
for id in "${ids[@]}"; do
  [ "$k" -lt 10 ] || break
  k=$((k + 1))
  api run "repos/$REPO/actions/runs/$id" '[.event, .status, .conclusion, .head_sha, .path] | @tsv'
  # Exactly one line of exactly five TAB-separated fields; a field may be
  # empty (@tsv prints a null conclusion as nothing), so no IFS splitting.
  case "$ANS" in *$'\n'*) unexpected run ;; esac
  tabs="${ANS//[!$TAB]/}"
  [ "${#tabs}" = 4 ] || unexpected run
  r="$ANS"
  f_event="${r%%$TAB*}";  r="${r#*$TAB}"
  f_status="${r%%$TAB*}"; r="${r#*$TAB}"
  f_concl="${r%%$TAB*}";  r="${r#*$TAB}"
  f_head="${r%%$TAB*}";   f_path="${r#*$TAB}"
  if [ "$f_event" != pull_request ]; then
    why="run $id was a $f_event run, not pull_request"
  elif [ "$f_status" != completed ]; then
    why="run $id is $f_status, not completed"
  elif [ "$f_concl" != success ]; then
    why="run $id concluded $f_concl, not success"
  elif [ "$f_head" != "$H" ]; then
    why="run $id ran on head $f_head, not the pull request's head $H"
  elif [ "$f_path" != "$WF" ]; then
    why="run $id belongs to $f_path, not $WF"
  else
    # 4. Proven.
    printf 'proven-tree: proven %s tree %s, pull_request run %s\n' "$D" "$T" "$id"
    printf 'proven=true\n' >> "$GITHUB_OUTPUT"
    exit 0
  fi
done
full "$why"
