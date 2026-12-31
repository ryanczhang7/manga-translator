#!/usr/bin/env bash
# Does this story's diff touch a harness path?
#
#   bash scripts/selftest-needed.sh [base-ref]
#
#   exit 0  run   - a changed path is one `classify.sh` calls `harness`, or the
#                   diff could not be computed, or `lib.sh` could not be loaded
#                   (when in doubt, run)
#   exit 1  skip  - no changed path is `harness`; the full self-test still
#                   runs in CI, on the PR, or on its schedule where the workflow
#                   uses `selftest.sh --ci`
#   exit 2  usage
#
# Step 2 of GATES -> REVIEW asks this before spending minutes (hours on a busy
# Windows host) on `SELFTEST_JOBS=4 bash scripts/selftest.sh`. The harness
# suites read harness paths - scripts, `.claude/**`, `CLAUDE.md`, the workflows
# - so a story that changes none of them cannot break one (HARNESS-075). CI's
# `selftest.sh --ci` asks the same question on a pull request and, on skip,
# runs no upstream suite there either (HARNESS-126); the backstop is then the
# workflow's scheduled full run.
#
# "The story's diff" is the same enumeration as the `covers` check in
# `gates.sh`: base = first of origin/main, main that resolves; changes against
# `git merge-base <base> HEAD`, committed or not, plus untracked files. It is
# duplicated rather than shared because `sigpipe.test.sh` pins `gates.sh` line
# numbers. Deliberate differences: with no merge base, `gates.sh` falls back
# to the base itself, and this answers `run`; a failing `git diff` or
# `git ls-files` answers `run` rather than an empty set; a rename counts under
# both names (`--no-renames`). Both scripts read NUL-separated output (`-z`),
# so no name is C-quoted: not a non-ASCII one, and not `"`, `\` or a tab
# (HARNESS-078). `lib.sh` is probe-loaded in a subshell first, so a
# library that will not load answers `run` and its error reaches stderr, and a
# missing or damaged `paths.conf` or a failing classify step answers `run` too
# (HARNESS-077, HARNESS-183).
# Known limit: a name holding a newline still splits into two paths that name
# no file, and is misread.
#
# --- `--floors [base-ref]`: WHOSE FLOOR changed (HARNESS-149) ----------------
#
#   bash scripts/selftest-needed.sh --floors [base-ref]
#
#   stdout  the suites whose floor line in .claude/tests/floors.conf or
#           .claude/tests/project-floors.conf differs between the merge base
#           and the working tree, or was added, sorted, one per line; plus
#           `floors` when a name came from floors.conf. A name is printed
#           only when its .claude/tests/<name>.test.sh exists.
#   exit 0  at least one name; stderr has one line per name, in stdout's order
#   exit 1  no name, or the comparison cannot be made; one stderr line says
#           which. This mode fails closed: it only decides whether an extra,
#           earlier run happens, and the `--changed` run judges the same
#           suites either way.
#   exit 2  usage
#
# Lines are read as selftest.sh's load_floors reads them, so a change of
# padding alone, or a CR, changes nothing. A removed line names nothing. A
# floors file listed in the merge base's tree that cannot be read from it is
# `cannot compare`, never an empty file. It reads; it writes nothing.
#
# --- `--where [base-ref]`: here or in CI (HARNESS-167) ------------------------
#
#   bash scripts/selftest-needed.sh --where [base-ref]
#
#   stdout  one line, `selftest-where: local` or `selftest-where: ci`, and why
#   exit 0  local - run the self-test here: the checkout has no
#           selftest-windows.yml, the diff changes that file or git-bash.conf,
#           `doctor.sh --git-bash` is absent or does not exit 0, or the diff
#           could not be computed (when in doubt, local)
#   exit 1  ci    - the selftest-windows job runs the same selection on the
#           pull request, on the Git Bash this machine has
#   exit 2  usage
#   stderr  empty, except the usage text
#
# It does not ask whether a self-test is needed: ask that first, with no
# option. It cannot know whether the job will run (it runs on a public
# repository only); the procedure reads the check. It writes nothing.
#
# --- `--suites [base-ref]`: WHICH suites (HARNESS-094) ------------------------
#
#   bash scripts/selftest-needed.sh --suites [base-ref]
#
#   stdout  the names of the suites in .claude/tests/*.test.sh that the changed
#           harness paths can break, sorted, one per line; or the one line
#           `all`; or nothing
#   exit 0  a list, or `all` - including every fallback above, which in this
#           mode answers `all`
#   exit 1  no harness path changed (stdout empty, the skip line on stderr)
#   exit 2  usage
#   stderr  a header, then one line per selected suite: the first path, in sort
#           order, that selected it, and the rule
#
# The same enumeration as the run/skip mode. Then, for each harness path, every
# rule that matches contributes, and `all` wins over everything:
#   R1 itself    .claude/tests/<name>.test.sh selects <name>
#   R2 every     .claude/tests/_lib.sh, .claude/tests/_spawns.sh,
#                scripts/selftest.sh and .claude/hooks/lib.sh are read by
#                every suite: `all` (A-4)
#   R3 mentioned a suite whose source holds the path as a fixed substring
#                that ends where the path ends; comments and test data
#                count, so a path a suite names only as test data is
#                mapped by that mention and never reaches R5 (HARNESS-096)
#   R4 scans     a row of the SCANS table below; an `add` row adds its suite
#                but does not map the path (A-5)
#   R5 unmapped  a path R1-R3 and R4's `map` rows all miss: `all`, naming the
#                path. A path the mapping cannot place selects more, never
#                fewer.
# A rule names a suite only when its .claude/tests/<name>.test.sh exists in
# this tree (amendment A-1), so a deleted suite, or a row whose suite is
# absent, contributes nothing - and a path left with no existing suite is R5's.
#
# R3, narrowed by declaration (HARNESS-115). A suite that names a path only
# to write its own fixture copy says so on a line of its own, at column 0:
#   # fixture-only: <path> [<path> ...]
# R3 then does not select that suite for that path, and that mention does
# not map it: a path named only by declaring suites is R5's. A declaration
# is ignored, and the suite selected, when the suite's source also holds the
# path directly after `$REPO_ROOT/` or `${REPO_ROOT}/`. Nothing else checks
# that a declaration is true: a read through a helper or by a composed path
# is the declaring suite's to know.
#
# Known limit: a suite that exercises a changed script only through another
# script, and never names it, is not selected. Transitive selection was
# measured and rejected (one level from gates.sh selects nearly every suite);
# CI's full run is the backstop.
#
# R2, for the fixture confs (HARNESS-117). `make_fixture` in
# .claude/tests/_lib.sh copies the real .claude/harness/paths.conf,
# phases.conf and models.conf into every fixture it builds, so a suite
# reads them without naming them. A change to one of the three answers
# `all`, like an R2 path, with the reason
# `<path> is copied into every fixture make_fixture builds`. No mention
# and no `# fixture-only:` line narrows that.

set -uo pipefail

usage() {
  printf 'usage: bash scripts/selftest-needed.sh [base-ref]\n' >&2
  printf '       bash scripts/selftest-needed.sh --suites [base-ref]\n' >&2
  printf '       bash scripts/selftest-needed.sh --floors [base-ref]\n' >&2
  printf '       bash scripts/selftest-needed.sh --where [base-ref]\n' >&2
  exit 2
}
MODE=run
if [ "${1-}" = --suites ]; then MODE=suites; shift
elif [ "${1-}" = --floors ]; then MODE=floors; shift
elif [ "${1-}" = --where ]; then MODE=where; shift; fi
[ "$#" -le 1 ] || usage
case "${1-}" in -*) usage ;; esac
# --where answers on stdout alone, whatever lib.sh or git says; only from here
# on, so that the usage text above is still seen.
[ "$MODE" != where ] || exec 2>/dev/null

D='—'
fallback() {
  if [ "$MODE" = floors ]; then
    printf 'selftest-needed: --floors: cannot compare: %s\n' "$1" >&2
    exit 1
  fi
  if [ "$MODE" = suites ]; then
    printf 'selftest-needed: suites %s all: cannot compute the diff: %s; defaulting to every suite\n' "$D" "$1" >&2
    printf 'all\n'
    exit 0
  fi
  if [ "$MODE" = where ]; then
    printf 'selftest-where: local %s cannot compute the diff: %s; defaulting to local\n' "$D" "$1"
    exit 0
  fi
  printf 'selftest-needed: run %s cannot compute the diff: %s; defaulting to run\n' "$D" "$1"
  exit 0
}

# Resolved before the `cd` below: BASH_SOURCE may be relative to the caller's
# directory (`bash ../scripts/selftest-needed.sh`).
SELF_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)" \
  || fallback "cannot locate the harness this script belongs to"

TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || fallback "not a git checkout"
[ -n "$TOP" ] || fallback "not a git checkout"
cd "$TOP" || fallback "not a git checkout"

export CLAUDE_PROJECT_DIR="$SELF_ROOT"
LIB="$SELF_ROOT/.claude/hooks/lib.sh"
# Probe first: a `set -u` trip or a non-zero `exit` in a sourced file ends
# the whole script, so it is sourced in a subshell (stderr kept, so the
# error is seen) before the real source, which then cannot fail that way.
# Both discard stdout: the answer is one line, and a library that prints
# on load must not add one.
[ -f "$LIB" ] || fallback "cannot load $LIB"
( . "$LIB" ) >/dev/null || fallback "cannot load $LIB"
. "$LIB" >/dev/null
declare -F classify_stdin >/dev/null || fallback "$LIB defines no classify_stdin"
# Without its rules classify_stdin calls every path `source`, so a `skip` from
# here would be wrong by construction. On disk, not the index.
RULES="${HARNESS_DIR:-$SELF_ROOT/.claude/harness}/paths.conf"
[ -r "$RULES" ] || fallback "cannot classify the changed paths: no $RULES"
rules_whole "$RULES" \
  || fallback "cannot classify the changed paths: $RULES is empty, cut short or unreadable: it must hold a \`test\` rule and the rule \`docs | **/*.md\`"

base="${1-}"
if [ -z "$base" ]; then
  for b in origin/main main; do
    if git rev-parse --verify -q "$b" >/dev/null 2>&1; then base="$b"; break; fi
  done
  [ -n "$base" ] || fallback "no origin/main or main to compare against"
fi

mb="$(git merge-base "$base" HEAD 2>/dev/null)" && [ -n "$mb" ] \
  || fallback "no merge base with $base"
short="$(git rev-parse --short "$mb" 2>/dev/null)"

if [ "$MODE" = floors ]; then
  # bash 5.2's ${x//$NL/...} below is seconds-slow on a large string in a UTF-8 locale.
  export LC_ALL=C
  # Each floors file at the merge base against the working tree. Absent on a
  # side is empty; listed in the merge base's tree and unreadable is not, or
  # every line would look added (C-2).
  TAB=$(printf '\t'); NL='
'
  recs=""; seen=" "; from_floors=0
  for fl_f in .claude/tests/floors.conf .claude/tests/project-floors.conf; do
    fl_base=""; fl_work=""
    fl_ls="$(git ls-tree "$mb" -- "$fl_f" 2>/dev/null)" \
      || fallback "cannot read $fl_f at merge-base $short"
    if [ -n "$fl_ls" ]; then
      fl_base="$(git cat-file blob "$mb:$fl_f" 2>/dev/null)" \
        || fallback "cannot read $fl_f at merge-base $short"
    fi
    if [ -e "$fl_f" ]; then
      fl_work="$(cat -- "$fl_f" 2>/dev/null)" || fallback "cannot read $fl_f in the working tree"
    fi
    # "<suite><TAB><old><TAB><new>" per changed or added floor line, read as
    # selftest.sh's load_floors reads one: CR dropped, trimmed, `#` and blank
    # lines skipped, the value everything after the second `|`, last wins.
    # Both texts go to awk on stdin, never in its environment or arguments:
    # Linux refuses to start a program given one string over 131,072 bytes,
    # and the real floors.conf is close to that. No separator line is needed,
    # so none can be forged by the file: every line carries its side as a
    # one-character prefix, `b` for the merge base and `w` for the working
    # tree, put on by parameter expansion (no program, no size limit). Each
    # side sends at least one line, so an awk that read nothing, or failed,
    # is `cannot compare`, never "no floor changed".
    fl_changed="$({ printf 'b%s\nw%s\n' "${fl_base//$NL/${NL}b}" "${fl_work//$NL/${NL}w}"; } 2>/dev/null | awk '
      function trim(s) { sub(/^[ \t\r\n\f\v]+/, "", s); sub(/[ \t\r\n\f\v]+$/, "", s); return s }
      {
        side = substr($0, 1, 1); line = substr($0, 2)
        if (side == "b") nb++; else if (side == "w") nw++; else { bad = 1; exit }
        sub(/\r$/, "", line); line = trim(line)
        if (line == "" || substr(line, 1, 1) == "#") next
        if ((k = index(line, "|")) == 0) next
        kind = trim(substr(line, 1, k - 1)); rest = substr(line, k + 1)
        if ((k = index(rest, "|")) == 0) next
        if (kind != "floor") next
        if (side == "b") b[trim(substr(rest, 1, k - 1))] = trim(substr(rest, k + 1))
        else w[trim(substr(rest, 1, k - 1))] = trim(substr(rest, k + 1))
      }
      END {
        if (bad || !nb || !nw) exit 3
        for (s in w)
          if (!(s in b) || b[s] != w[s]) print s "\t" ((s in b) ? b[s] : "none") "\t" w[s]
      }')" || fallback "cannot read the floor lines of $fl_f"
    while IFS="$TAB" read -r fl_s fl_old fl_new; do
      [ -n "$fl_s" ] && [ -f ".claude/tests/$fl_s.test.sh" ] || continue   # A-1
      case "$seen" in *" $fl_s "*) continue ;; esac
      seen="$seen$fl_s "
      recs="$recs$fl_s$TAB$fl_f $fl_old -> $fl_new
"
      [ "$fl_f" = .claude/tests/floors.conf ] && from_floors=1
    done <<<"$fl_changed"
  done
  # The floors suite checks its hand-copied table against floors.conf.
  if [ "$from_floors" = 1 ] && [ -f .claude/tests/floors.test.sh ]; then
    case "$seen" in *" floors "*) ;; *)
      recs="${recs}floors$TAB.claude/tests/floors.test.sh holds a copy of .claude/tests/floors.conf
" ;;
    esac
  fi
  if [ -z "$recs" ]; then
    printf 'selftest-needed: --floors: no floor changed against %s (merge-base %s)\n' "$base" "$short" >&2
    exit 1
  fi
  sel="$(printf '%s' "$recs" | LC_ALL=C sort -t "$TAB" -k1,1)"
  printf '%s\n' "$sel" | awk -F'\t' 'length($1) { print "selftest-needed: --floors: " $1 ": " substr($0, length($1) + 2) }' >&2
  printf '%s\n' "$sel" | awk -F'\t' 'length($1) { print $1 }'
  exit 0
fi

# --no-renames lists both sides of a rename; -z names every path as the
# filesystem does, never C-quoted. The `tr` sits inside each substitution so
# that pipefail still carries git's failure to its fallback.
tracked="$(git diff -z --no-renames --name-only "$mb" 2>/dev/null | tr '\0' '\n')" \
  || fallback "git diff against $base failed"
untracked="$(git ls-files -z --others --exclude-standard 2>/dev/null | tr '\0' '\n')" \
  || fallback "git ls-files failed"
changed="$(printf '%s\n%s\n' "$tracked" "$untracked" | awk 'length' | sort -u)"
n=0; [ -n "$changed" ] && n="$(printf '%s\n' "$changed" | awk 'END { print NR }')"

harness="$(printf '%s\n' "$changed" | classify_stdin | awk -F'\t' '$1 == "harness" { print substr($0, length($1) + 2) }')" \
  || fallback "cannot classify the changed paths: classify_stdin failed"

if [ "$MODE" = where ]; then
  # After the classify step, whose failure is the one sign of a broken awk, and
  # over git's own two lists, whose failures are checked, not over `changed`.
  NL='
'
  wh_wf=.github/workflows/selftest-windows.yml; wh_dep=""
  for p in "$wh_wf" .claude/harness/git-bash.conf; do   # the last one found is named
    case "$NL$tracked$NL$untracked$NL" in *"$NL$p$NL"*) wh_dep="$p" ;; esac
  done
  wh_doc="$SELF_ROOT/scripts/doctor.sh"; why=""
  if [ ! -f "$wh_wf" ]; then why="this tree has no $wh_wf"
  elif [ -n "$wh_dep" ]; then why="the diff changes $wh_dep, which the Windows job itself depends on"
  elif [ ! -f "$wh_doc" ]; then why="this tree has no scripts/doctor.sh"
  else
    # Its stdout, then its stderr, in one string with no temporary file: the
    # first line of that which is not blank is the one to quote.
    wh_out="$({ wh_err="$(bash "$wh_doc" --git-bash 2>&1 >&3 3>&-)"; wh_rc=$?
      printf '\n%s\n' "$wh_err"; exit "$wh_rc"; } 3>&1)"; wh_rc=$?
    if [ "$wh_rc" != 0 ]; then
      while IFS= read -r wh_line; do
        wh_line="${wh_line#"${wh_line%%[![:space:]]*}"}"; wh_line="${wh_line%"${wh_line##*[![:space:]]}"}"
        [ -z "$wh_line" ] || break
      done <<<"$wh_out"
      why="bash scripts/doctor.sh --git-bash exited $wh_rc: ${wh_line:-no output}"
    fi
  fi
  [ -z "$why" ] || { printf 'selftest-where: local %s %s\n' "$D" "$why"; exit 0; }
  printf 'selftest-where: ci %s %s runs this selection on the recorded Git Bash\n' "$D" "$wh_wf"
  exit 1
fi

if [ -z "$harness" ]; then
  if [ "$MODE" = suites ]; then
    printf 'selftest-needed: skip %s no harness path among %s changed path(s) against %s (merge-base %s); the full self-test still runs in CI: on the PR, or on its schedule where the workflow uses --ci\n' \
      "$D" "$n" "$base" "$short" >&2
    exit 1
  fi
  printf 'selftest-needed: skip %s no harness path among %s changed path(s) against %s (merge-base %s); the full self-test still runs in CI: on the PR, or on its schedule where the workflow uses --ci\n' \
    "$D" "$n" "$base" "$short"
  exit 1
fi

if [ "$MODE" = suites ]; then
  # R4. One row per suite that reads the tree by GLOB rather than by name, so
  # that R3 cannot see what it reads. A row is a declaration, like a floor: a
  # new suite that globs the tree adds its row here; nothing checks that it did.
  # Patterns are bash `case` patterns over the whole repo-relative path, so `*`
  # crosses `/`: `.claude/skills/*.md` is any depth. Evidence, per row:
  #   lib           lib.test.sh, `shipped="$(ls .../scripts/*.sh .../.claude/hooks/*.sh)"`
  #                 - its portability block reads every one
  #   sigpipe       sigpipe.test.sh, shell_files: `classify.sh --list harness`
  #                 filtered to `.sh`
  #   grep-count    grep-count.test.sh, run_guard over the real tree, which
  #                 scans the same `.sh` list
  #   profiles      profiles.test.sh, PROFILE_DIR: the reference directory
  #   shipped-docs  shipped-docs.test.sh: .claude/commands/*.md,
  #                 .claude/agents/*.md, and every .md under .claude/skills
  #                 (map row); and the `add` row: suite_docs_reads in
  #                 shipped-docs.test.sh scans every top-level
  #                 .claude/tests/*.sh for a read of docs/ (HARNESS-106,
  #                 HARNESS-107). The pattern also matches a .sh in a
  #                 subdirectory, which the rule does not scan; harmless,
  #                 because an `add` row never maps a path: it only runs
  #                 one small suite more than needed
  # The second column is the row's kind (A-5). A `map` row maps the path: a
  # match counts as placing it. An `add` row only adds its suite: the `*.sh`
  # scanners match every shell file, so letting them map would mean no shell
  # file could ever reach R5, and a new helper would select only the scanners.
  SCANS='lib          add scripts/*.sh .claude/hooks/*.sh
sigpipe      add *.sh
grep-count   add *.sh
profiles     map .claude/skills/stack-profiles/reference/*
shipped-docs add .claude/tests/*.sh
shipped-docs map .claude/commands/*.md .claude/agents/*.md .claude/skills/*.md'
  SC_NAME=(); SC_PAT=(); SC_MAP=()
  while read -r sc_suite sc_kind sc_pats; do
    [ -f ".claude/tests/$sc_suite.test.sh" ] || continue   # A-1
    read -ra sc_arr <<<"$sc_pats"   # `read -a` splits without globbing
    for sc_pat in "${sc_arr[@]}"; do
      SC_NAME[${#SC_NAME[@]}]="$sc_suite"; SC_PAT[${#SC_PAT[@]}]="$sc_pat"
      SC_MAP[${#SC_MAP[@]}]="$sc_kind"
    done
  done <<<"$SCANS"

  m=0
  for f in .claude/tests/*.test.sh; do [ -e "$f" ] && m=$((m+1)); done

  # R3, one process for every (path, suite) pair: the paths first, then each
  # suite file. Prints "<path index><TAB><suite>" for every path a suite's
  # source holds as a fixed substring (`index`, never a regex) that ends
  # where the path ends: clean_hit refuses an occurrence continued by a
  # path character, or by a `.` and an alphanumeric (`x.sh.bak`, `new-story`).
  # Between them a kind (HARNESS-115): `m` an undeclared mention, `d` a
  # declared path the suite also holds after `$REPO_ROOT/` or `${REPO_ROOT}/`
  # (a clean hit, so `$REPO_ROOT/P.bak` is no read of P), `f` a declared path
  # with no such read. A declaration may sit on any line, so a suite's
  # records are printed once the whole file has been read.
  mentions=""
  if [ "$m" -gt 0 ]; then
    mentions="$(printf '%s\n' "$harness" | awk '
      function clean_hit(line, p,   k, off, c, nx) {
        off = 0
        while ((k = index(substr(line, off + 1), p)) > 0) {
          off += k
          c = substr(line, off + length(p), 1)
          nx = substr(line, off + length(p) + 1, 1)
          if (c == "") return 1
          if (!index("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_/-", c) &&
              !(c == "." && nx != "" && index("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", nx)))
            return 1
        }
        return 0
      }
      function flush(   j) {
        for (j = 1; j <= np; j++)
          if (j in hit)
            print j "\t" (!(p[j] in decl) ? "m" : (j in rr) ? "d" : "f") "\t" s
      }
      FNR == NR { if (length($0)) { np++; p[np] = $0 }; next }
      FILENAME != cur {
        if (cur != "") flush()
        cur = FILENAME; split("", hit); split("", rr); split("", decl)
        s = FILENAME; sub(/.*\//, "", s); sub(/\.test\.sh$/, "", s)
      }
      {
        line = $0; sub(/\r$/, "", line)
        if (line ~ /^# fixture-only:( +[^ ]+)+$/) {
          nd = split(substr(line, 16), dp, / +/)
          for (d = 1; d <= nd; d++) if (length(dp[d])) decl[dp[d]] = 1
        }
        for (j = 1; j <= np; j++) {
          if (!(j in hit) && clean_hit($0, p[j])) hit[j] = 1
          if (!(j in rr) && (clean_hit($0, "$REPO_ROOT/" p[j]) || clean_hit($0, "${REPO_ROOT}/" p[j])))
            rr[j] = 1
        }
      }
      END { if (cur != "") flush() }' - .claude/tests/*.test.sh)"
  fi

  # Every path, in sort order; every rule, in order. A record is
  # "<suite><TAB><path> (<rule>)", and the first per suite is its reason.
  TAB=$(printf '\t')
  NL='
'
  recs=""; why_all=""; i=0; np=0; fo_names=""
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    i=$((i+1)); np=$i; hit=0; fo=0
    case "$p" in
      .claude/tests/_lib.sh|.claude/tests/_spawns.sh|scripts/selftest.sh|.claude/hooks/lib.sh)
        [ -n "$why_all" ] || why_all="$p is read by every suite"
        continue ;;
      .claude/harness/paths.conf|.claude/harness/phases.conf|.claude/harness/models.conf)
        [ -n "$why_all" ] || why_all="$p is copied into every fixture make_fixture builds"
        continue ;;
    esac
    case "$p" in
      .claude/tests/*/*) ;;
      .claude/tests/*.test.sh)
        s="${p#.claude/tests/}"; s="${s%.test.sh}"
        if [ -f "$p" ]; then recs="$recs$s$TAB$p (itself)$NL"; hit=1; fi ;;
    esac
    while IFS="$TAB" read -r mi mk ms; do
      [ "$mi" = "$i" ] || continue
      case "$mk" in
        m) recs="$recs$ms$TAB$p (mentioned)$NL"; hit=1 ;;
        d) recs="$recs$ms$TAB$p (mentioned under \$REPO_ROOT, despite fixture-only)$NL"; hit=1 ;;
        f) fo_names="$fo_names$ms$NL"; fo=1 ;;   # C-2 (3): no record, no map
      esac
    done <<<"$mentions"
    k=0
    while [ "$k" -lt "${#SC_PAT[@]}" ]; do
      # Unquoted on purpose: the row is a pattern, not a string.
      # An `add` row records its suite and leaves `hit` alone (A-5).
      case "$p" in ${SC_PAT[$k]})
        recs="$recs${SC_NAME[$k]}$TAB$p (scans ${SC_PAT[$k]})$NL"
        [ "${SC_MAP[$k]}" = map ] && hit=1 ;;
      esac
      k=$((k+1))
    done
    if [ "$hit" != 1 ] && [ -z "$why_all" ]; then
      if [ "$fo" = 1 ]; then
        why_all="$p is named only as fixture data by the suites that mention it; defaulting to every suite"
      else
        why_all="$p is mapped by no rule; defaulting to every suite"
      fi
    fi
  done <<<"$harness"

  if [ -n "$why_all" ]; then
    printf 'selftest-needed: suites %s all: %s\n' "$D" "$why_all" >&2
    printf 'all\n'
    exit 0
  fi

  # The first record per suite is its reason; then by name, which is the order
  # of stdout.
  sel="$(printf '%s' "$recs" | awk -F'\t' 'length($1) && !($1 in seen) { seen[$1] = 1; print }' \
    | sort -t "$TAB" -k1,1)"
  k="$(printf '%s\n' "$sel" | awk 'length { c++ } END { print c + 0 }')"
  printf 'selftest-needed: suites %s %s of %s selected from %s harness path(s) changed against %s (merge-base %s)\n' \
    "$D" "$k" "$m" "$np" "$base" "$short" >&2
  printf '%s\n' "$sel" | awk -F'\t' '
    length($1) { c++; n[c] = $1; r[c] = $2; if (length($1) > w) w = length($1) }
    END { for (i = 1; i <= c; i++) printf "  %-" w "s  %s\n", n[i], r[i] }' >&2
  # C-3: the suites a declaration left out, not counted in `k of m`.
  unsel="$(printf '%s' "$fo_names" | sort -u | SEL="$sel" awk '
    BEGIN { n = split(ENVIRON["SEL"], l, "\n"); for (i = 1; i <= n; i++) { split(l[i], f, "\t"); in_sel[f[1]] = 1 } }
    length && !($0 in in_sel) { out = out (out == "" ? "" : " ") $0 }
    END { print out }')"
  [ -z "$unsel" ] || printf '  not selected (fixture-only): %s\n' "$unsel" >&2
  printf '%s\n' "$sel" | awk -F'\t' 'length($1) { print $1 }'
  exit 0
fi

list="$(printf '%s\n' "$harness" | awk '
  NR <= 3 { out = (NR == 1 ? $0 : out ", " $0) }
  END { if (NR > 3) out = out ", +" (NR - 3) " more"; printf "%s|%d", out, NR }')"
printf 'selftest-needed: run %s %s harness path(s) changed against %s (merge-base %s): %s\n' \
  "$D" "${list##*|}" "$base" "$short" "${list%|*}"
exit 0
