#!/usr/bin/env bash
# Print the part of the /advance-story procedure a phase needs (HARNESS-136),
# so the orchestrator is not re-sent every phase's text on every turn.
#
#   bash scripts/procedure.sh <story-id>                  head, the story's phase block, returns, rules, finish
#   bash scripts/procedure.sh <story-id> --parts <list>   the named parts, comma-separated, in the order given
#
# Parts: head PLANNED RED GREEN GATES REVIEW returns rules finish, plus
# `phase` (the block of the story's current phase) and `all` (the whole file,
# not combinable). The text is .claude/harness/procedure.md. A part runs from
# its marker line (a column-0 prefix, exactly once in the file) to the line
# before the next marker in MARKS's order; `finish` runs to the end of the
# file. The phase and type are the story's frontmatter `phase:` and `type:`,
# never the lock: the id given is the story being advanced. Every literal `$1`
# printed becomes the id when the id is valid.
#
# It FAILS OPEN: when anything is doubtful - no id, an id that is not one path
# component, no story file, a bootstrap, chore or spike story, a phase with no
# block, a marker missing, repeated or out of order - it prints
# `procedure: printing every block: <reason>` and then the whole file. It
# never prints fewer blocks than the whole when it cannot be sure which.
# Before any of that, a trailing run of `,` `.` `;` `:` is removed from the id
# (HARNESS-170), unless the id as typed is valid and has a story file; when
# nothing would be left the id stays as typed. Every case after it judges, and
# fills `$1` with, the id that is left.
#
# Exit: 0 printed; 1 no procedure file; 2 usage (an unknown part or option, or
# `all` combined with another part). Reads only; writes nothing.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/.claude/hooks/lib.sh"

REL=".claude/harness/procedure.md"
FILE="$ROOT/$REL"
PARTS="head PLANNED RED GREEN GATES REVIEW returns rules finish"
# C-2's markers, in PARTS's order. `|` occurs in none of them.
MARKS='Act as the **lead-po** orchestrator|**PLANNED → RED.**|**RED → GREEN.**|**GREEN → GATES.**|**GATES → REVIEW.**|**REVIEW → DONE.**|**Returning to RED from GREEN or GATES.**|Rules for you as orchestrator:|Finish by reporting'

usage() {
  printf 'usage: procedure.sh <story-id> [--parts <list>]   parts: %s phase all\n' "$PARTS" >&2
  exit 2
}

# Arguments. A first argument of `--parts` means no id was given: that is what
# `bash scripts/procedure.sh $ARGUMENTS[0] --parts ...` becomes when
# `$ARGUMENTS[0]` expands to nothing, and it must print everything rather
# than a usage error.
id=""
if [ "$#" -gt 0 ] && [ "$1" != "--parts" ]; then id="$1"; shift; fi
list=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --parts) [ "$#" -ge 2 ] && [ -n "$2" ] || usage; list="$2"; shift 2 ;;
    *) usage ;;
  esac
done

# An id typed with sentence punctuation after it (HARNESS-170).
if [ -n "$id" ] && ! { valid_story_id "$id" && [ -f "$ROOT/docs/backlog/stories/$id.md" ]; }; then
  bare="$id"
  while :; do case "$bare" in *[,.\;:]) bare="${bare%?}" ;; *) break ;; esac; done
  [ -z "$bare" ] || id="$bare"
fi

# 1. Every name in the list is known; `all` stands alone.
if [ -n "$list" ]; then
  IFS=',' read -r -a want <<<"$list"
  [ "${#want[@]}" -gt 0 ] || usage
  case "$list" in ,*|*,|*,,*) usage ;; esac
  for w in "${want[@]}"; do
    case " $PARTS phase all " in *" $w "*) ;; *) usage ;; esac
    [ "$w" = all ] && [ "${#want[@]}" -ne 1 ] && usage
  done
fi

# 2. The file.
[ -f "$FILE" ] || { printf 'procedure.sh: no procedure file at %s\n' "$REL" >&2; exit 1; }

# emit <id-or-empty> <parts>   The named parts, `$1` made the id when given.
emit() {
  awk -v id="$1" -v want="$2" -v marks="$MARKS" -v names="$PARTS" '
    function rep(s,   out, k) {
      if (id == "") return s
      out = ""
      while ((k = index(s, "$1")) > 0) { out = out substr(s, 1, k - 1) id; s = substr(s, k + 2) }
      return out s
    }
    BEGIN { n = split(marks, M, "|"); split(names, P, " ") }
    { L[NR] = $0; for (i = 1; i <= n; i++) if (!(i in S) && index($0, M[i]) == 1) S[i] = NR }
    END {
      for (i = 1; i <= n; i++) E[i] = (i < n ? S[i + 1] - 1 : NR)
      k = split(want, W, ",")
      for (j = 1; j <= k; j++) {
        if (W[j] == "all") { for (x = 1; x <= NR; x++) print rep(L[x]); continue }
        for (i = 1; i <= n; i++) if (P[i] == W[j]) for (x = S[i]; x <= E[i]; x++) print rep(L[x])
      }
    }' "$FILE"
}

# 3. The whole file was asked for: no story and no marker matters.
if [ "$list" = all ]; then
  if valid_story_id "$id"; then emit "$id" all; else emit "" all; fi
  exit 0
fi

# open <id-or-empty> <reason>   The fail-open print.
open() {
  printf 'procedure: printing every block: %s\n' "$2"
  emit "$1" all
  exit 0
}

# 4. The fail-open cases, first match wins.
[ -n "$id" ] || open "" "no story id was given"
valid_story_id "$id" || open "" "the id is not one path component"
story="$ROOT/docs/backlog/stories/$id.md"
[ -f "$story" ] || open "$id" "$id has no story file"
type="$(frontmatter_value "$story" type)"; type="${type//[[:space:]]/}"
case "$type" in
  bootstrap|chore|spike) open "$id" "$id is a $type story" ;;
esac
phase="$(frontmatter_value "$story" phase)"; phase="${phase//[[:space:]]/}"
case "$phase" in
  PLANNED|RED|GREEN|GATES|REVIEW) ;;
  *) open "$id" "$id is in phase ${phase:-(none)}, which has no block of its own" ;;
esac
# Each marker exactly once, then each after the one before it in MARKS's
# order (not file order); the first problem is the reason.
bad="$(awk -v marks="$MARKS" '
  BEGIN { n = split(marks, M, "|") }
  { for (i = 1; i <= n; i++) if (index($0, M[i]) == 1) { C[i]++; if (!(i in S)) S[i] = NR } }
  END {
    for (i = 1; i <= n; i++) {
      if (!C[i]) { printf "the line beginning `%s` is missing", M[i]; exit }
      if (C[i] > 1) { printf "the line beginning `%s` appears %d times", M[i], C[i]; exit }
    }
    for (i = 2; i <= n; i++)
      if (S[i] <= S[i - 1]) { printf "the line beginning `%s` is out of order", M[i]; exit }
  }' "$FILE")"
[ -z "$bad" ] || open "$id" "$bad"

# 5. The requested parts.
[ -n "$list" ] || list="head,phase,returns,rules,finish"
list=",$list,"; list="${list//,phase,/,$phase,}"; list="${list//,phase,/,$phase,}"
list="${list#,}"; list="${list%,}"
emit "$id" "$list"
