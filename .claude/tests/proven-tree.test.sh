#!/usr/bin/env bash
# Tests for scripts/proven-tree.sh (HARNESS-127): a push run is skipped only
# when a passing pull request run of the same workflow proved its tree.
#
#   bash .claude/tests/proven-tree.test.sh
#
# `git` is real: every case runs against commits of a fixture repository built
# below (a merge commit, a one-parent commit, a shallow copy). `gh` is a STUB,
# first on PATH, that appends its arguments to a log and prints a canned answer
# chosen by the endpoint (Contract C-6). No case reaches the network: the suite
# refuses to run a single case unless `gh` resolves to the stub, and the one
# case that needs `gh` absent builds a PATH that holds no `gh` at all.
#
# WHAT THE STUB CANNOT SHOW. It never executes a `--jq` filter; it prints what
# the filter WOULD print. So a filter that selected the wrong field passes
# every case here. The three filter strings are pinned exactly from the log,
# and DV-2 (GATES) runs them against the real API. One consequence is named in
# the AC-2 cases: states 1 (no artifact for T) and 2 (the artifact expired)
# present the script with the same answer - the expired one is removed by
# `select(.expired == false)` before the script sees it - so their cases differ
# only in the story they tell, and the filter that separates them is pinned in
# the log both cases compare.
#
# Every case runs the same number of assertions whether the script exists or
# not, so the floor is the executed count in RED and GREEN alike.

. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

W="$(mktemp -d 2>/dev/null || mktemp -d -t harness.XXXXXX)"
R="$(make_project_fixture)"
trap 'rm -rf "${W:?}" "${R:?}"' EXIT

D='—'
REPO_SLUG="acme/widgets"
WF_PATH=".github/workflows/gates.yml"
WF_REF="$REPO_SLUG/$WF_PATH@refs/heads/main"
RUN_ID=4242
F_PULLS_FMT='.[] | select(.merged_at != null and .merge_commit_sha == "%s") | .head.sha'
F_MARK='.artifacts[] | select(.expired == false) | .workflow_run.id'
F_RUN='[.event, .status, .conclusion, .head_sha, .path] | @tsv'
TAB="$(printf '\t')"

# --- the gh stub ---------------------------------------------------------------

mkdir -p "$W/stub/bin" "$W/stub/answers"
cat > "$W/stub/bin/gh" <<'STUB'
#!/usr/bin/env bash
# gh stub for proven-tree.test.sh: log the arguments, TAB-joined, one call per
# line; answer `gh api <endpoint> --jq <filter>` from answers/<key>.out with the
# exit status in answers/<key>.rc (0 when absent). No answer for the endpoint
# is a 404: exit 1, as the real `gh api` does.
d="${GH_STUB_DIR:?}"
sep=''
for a in "$@"; do printf '%s%s' "$sep" "$a"; sep='	'; done >> "$d/log"
printf '\n' >> "$d/log"
if [ "$#" -ne 4 ] || [ "$1" != api ] || [ "$3" != --jq ]; then
  printf 'gh-stub: unexpected arguments\n' >&2
  exit 97
fi
key="$(printf '%s' "$2" | tr '/?&=' '____')"
f="$d/answers/$key"
if [ ! -f "$f.out" ]; then
  printf 'gh: Not Found (HTTP 404)\n' >&2
  exit 1
fi
cat "$f.out"
rc=0
[ -f "$f.rc" ] && rc="$(cat "$f.rc")"
exit "$rc"
STUB
chmod +x "$W/stub/bin/gh"
STUB_PATH="$W/stub/bin:$PATH"

# Fail closed: a case run with the real gh would reach the network.
if [ "$(PATH="$STUB_PATH" command -v gh)" != "$W/stub/bin/gh" ]; then
  printf 'proven-tree.test.sh: gh does not resolve to the stub (%s); refusing to run any case\n' \
    "$(PATH="$STUB_PATH" command -v gh)" >&2
  exit 1
fi

# A PATH with no gh anywhere on it, for AC-2 state 13's first case. A
# directory holding gh is replaced by a shadow of links to everything else in
# it (on a Linux runner gh lives in /usr/bin beside git and awk).
NOGH_PATH=""
_i=0
_old_ifs="$IFS"; IFS=:
for _d in $PATH; do
  IFS="$_old_ifs"
  [ -n "$_d" ] || continue
  _i=$((_i + 1))
  if [ -e "$_d/gh" ] || [ -e "$_d/gh.exe" ]; then
    _s="$W/nogh/$_i"
    mkdir -p "$_s"
    for _f in "$_d"/*; do
      [ -e "$_f" ] || continue
      case "${_f##*/}" in gh|gh.exe) continue ;; esac
      ln -s "$_f" "$_s/${_f##*/}" 2>/dev/null || cp "$_f" "$_s/" 2>/dev/null
    done
    _d="$_s"
  fi
  NOGH_PATH="${NOGH_PATH:+$NOGH_PATH:}$_d"
done
IFS="$_old_ifs"

ans() { # <endpoint> <stdout> [exit status]   one canned answer
  local key
  key="$(printf '%s' "$1" | tr '/?&=' '____')"
  printf '%s' "$2" > "$W/stub/answers/$key.out"
  rm -f "$W/stub/answers/$key.rc"
  [ -z "${3-}" ] || printf '%s' "$3" > "$W/stub/answers/$key.rc"
}
ep_pulls() { printf 'repos/%s/commits/%s/pulls' "$REPO_SLUG" "$1"; }
ep_mark()  { printf 'repos/%s/actions/artifacts?name=proven-tree-%s&per_page=100' "$REPO_SLUG" "$1"; }
ep_run()   { printf 'repos/%s/actions/runs/%s' "$REPO_SLUG" "$1"; }

stub_reset() { rm -rf "$W/stub/answers"; mkdir -p "$W/stub/answers"; }

# stub_proven <sha> <tree> <head>   AC-1's three answers for this commit: a
# merged pull request with head <head>, an unexpired marker for <tree> from
# run RUN_ID, and RUN_ID a successful pull_request run of <head> in this
# workflow.
stub_proven() {
  stub_reset
  ans "$(ep_pulls "$1")" "$3
"
  ans "$(ep_mark "$2")" "$RUN_ID
"
  ans "$(ep_run "$RUN_ID")" "pull_request${TAB}completed${TAB}success${TAB}$3${TAB}$WF_PATH
"
}

# The log lines the script's three calls must produce, exactly (C-3, C-6).
L_PULLS() { printf 'api\t%s\t--jq\t' "$(ep_pulls "$1")"; printf "$F_PULLS_FMT" "$1"; printf '\n'; }
L_MARK()  { printf 'api\t%s\t--jq\t%s\n' "$(ep_mark "$1")" "$F_MARK"; }
L_RUN()   { printf 'api\t%s\t--jq\t%s\n' "$(ep_run "$1")" "$F_RUN"; }

# --- the fixture ---------------------------------------------------------------

git -C "$R" config user.email t@t
git -C "$R" config user.name t
git -C "$R" config commit.gpgsign false
mkdir -p "$R/.github/workflows"
printf 'name: gates\n' > "$R/$WF_PATH"
printf '.claude/state/\n' >> "$R/.gitignore"
git -C "$R" add -A >/dev/null 2>&1
git -C "$R" commit -qm base >/dev/null 2>&1
BASE="$(git -C "$R" rev-parse HEAD)"

# merge_of <file=content>...   A pull request whose head changes src/main.ts
# and writes each extra file, merged into BASE with a merge commit. Prints
# "<merge> <head>".
merge_of() {
  local kv head
  git -C "$R" checkout -q --detach "$BASE"
  printf 'export const x = 2\n' > "$R/src/main.ts"
  for kv in "$@"; do
    mkdir -p "$(dirname "$R/${kv%%=*}")"
    printf '%s\n' "${kv#*=}" > "$R/${kv%%=*}"
  done
  git -C "$R" add -A >/dev/null 2>&1
  git -C "$R" commit -qm "pr head" >/dev/null 2>&1
  head="$(git -C "$R" rev-parse HEAD)"
  git -C "$R" checkout -q --detach "$BASE"
  git -C "$R" merge -q --no-ff -m "Merge pull request" "$head" >/dev/null 2>&1
  printf '%s %s' "$(git -C "$R" rev-parse HEAD)" "$head"
}

read -r M_A H_A <<< "$(merge_of)"
read -r M_GH H_GH <<< "$(merge_of "$WF_PATH=name: gates changed")"
read -r M_PKG H_PKG <<< "$(merge_of 'package.json={}')"
read -r M_NVM H_NVM <<< "$(merge_of '.nvmrc=20')"
read -r M_REQ H_REQ <<< "$(merge_of 'requirements-dev.txt=pytest')"

# The squash merge: one commit on BASE with the pull request's change.
git -C "$R" checkout -q --detach "$BASE"
printf 'export const x = 2\n' > "$R/src/main.ts"
git -C "$R" add -A >/dev/null 2>&1
git -C "$R" commit -qm "squashed pull request" >/dev/null 2>&1
SQ="$(git -C "$R" rev-parse HEAD)"

tree_of() { git -C "$R" rev-parse "$1^{tree}"; }
T_A="$(tree_of "$M_A")"
T_SQ="$(tree_of "$SQ")"

# The shallow clone: a copy of the repository in which M_A is a shallow
# boundary, which is what `fetch-depth: 1` leaves behind.
SH="$W/shallow"
git clone -q "$R" "$SH" >/dev/null 2>&1
git -C "$SH" checkout -q --detach "$M_A" >/dev/null 2>&1
printf '%s\n' "$M_A" > "$SH/.git/shallow"

describe "fixture premises"

assert_eq "the AC-1 fixture's HEAD is a merge commit (two parents)" 2 \
  "$(git -C "$R" rev-list --parents -n 1 "$M_A" | awk '{ print NF - 1 }')"
assert_eq "the AC-1 fixture changes only src/main.ts against its first parent" "src/main.ts" \
  "$(git -C "$R" diff --no-renames --name-only "$M_A^1" "$M_A")"
assert_eq "the AC-3 fixture's HEAD has one parent" 1 \
  "$(git -C "$R" rev-list --parents -n 1 "$SQ" | awk '{ print NF - 1 }')"
assert_eq "the shallow copy's HEAD is the AC-1 merge, with no parent resolvable" "$M_A no-parent" \
  "$(git -C "$SH" rev-parse HEAD) $(git -C "$SH" rev-parse --verify -q 'HEAD^1' >/dev/null 2>&1 && printf has-parent || printf no-parent)"
assert_eq "package.json is classified manifest by the fixture's paths.conf" "manifest" \
  "$(cd "$R" && bash scripts/classify.sh package.json | awk -F'\t' '{ print $1 }')"
assert_eq "the no-gh PATH has no gh on it" "" \
  "$(PATH="$NOGH_PATH" command -v gh)"
assert_eq "the no-gh PATH still has git on it" "found" \
  "$(PATH="$NOGH_PATH" command -v git >/dev/null 2>&1 && printf found || printf missing)"

# --- running the script --------------------------------------------------------

# pt <dir> <commit> <override>... -- <argument>...
#
# Runs `bash scripts/proven-tree.sh <argument>...` in <dir> with <commit>
# checked out, every inherited GITHUB_* and PROVEN_TREE_* variable removed,
# the stub first on PATH, and AC-1's environment: a push event of <commit> in
# acme/widgets, its gates workflow, GITHUB_OUTPUT an empty file. An override
# `NAME=value` replaces or adds a variable; `-NAME` leaves it unset.
# Sets RC, OUT (stdout), ERR (stderr), GHLOG (the stub's log), GHO (the
# GITHUB_OUTPUT file's bytes, trailing newline kept) and OUTF (its path).
pt() {
  local dir="$1" commit="$2" o v keep
  shift 2
  local -a overrides=() envs=()
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do overrides+=("$1"); shift; done
  [ "$#" -gt 0 ] && shift
  git -C "$dir" checkout -q --detach "$commit" >/dev/null 2>&1
  rm -rf "$dir/.claude/state/proven-tree"
  OUTF="$W/github-output"
  rm -rf "$OUTF"; : > "$OUTF"
  : > "$W/stub/log"
  for v in "GITHUB_EVENT_NAME=push" "GITHUB_REPOSITORY=$REPO_SLUG" "GITHUB_SHA=$commit" \
           "GITHUB_WORKFLOW_REF=$WF_REF" "GITHUB_OUTPUT=$OUTF"; do
    keep=1
    for o in ${overrides[@]+"${overrides[@]}"}; do
      case "$o" in "-${v%%=*}"|"${v%%=*}="*) keep=0 ;; esac
    done
    [ "$keep" = 1 ] && envs+=("$v")
  done
  for o in ${overrides[@]+"${overrides[@]}"}; do
    case "$o" in -*) ;; *) envs+=("$o") ;; esac
  done
  ( cd "$dir" && env -u GITHUB_EVENT_NAME -u GITHUB_REPOSITORY -u GITHUB_SHA \
      -u GITHUB_WORKFLOW_REF -u GITHUB_OUTPUT -u GITHUB_EVENT_PATH -u PROVEN_TREE_FULL_ON \
      -u CLAUDE_PROJECT_DIR -u HARNESS_DIR -u GH_TOKEN -u GITHUB_TOKEN \
      GH_STUB_DIR="$W/stub" PATH="$STUB_PATH" ${envs[@]+"${envs[@]}"} \
      "$BASH" scripts/proven-tree.sh "$@" ) > "$W/stdout" 2> "$W/stderr"
  RC=$?
  OUT="$(cat "$W/stdout")"
  ERR="$(cat "$W/stderr")"
  GHLOG="$(cat "$W/stub/log")"
  if [ -f "$OUTF" ]; then GHO="$(cat "$OUTF"; printf x)"; GHO="${GHO%x}"; else GHO="<no file>"; fi
}

# expect <label> <stdout line> <GITHUB_OUTPUT bytes> <stub log>   Four
# assertions: exit 0, the whole of stdout, the whole of GITHUB_OUTPUT, the
# whole of the stub's log. stderr is not constrained.
expect() {
  assert_eq "$1: exits 0" 0 "$RC"
  assert_eq "$1: prints exactly the one line" "$2" "$OUT"
  assert_eq "$1: GITHUB_OUTPUT holds exactly what it should" "$3" "$GHO"
  assert_eq "$1: the gh calls are exactly these" "$4" "$GHLOG"
}

FULL="proven-tree: full $D"
NL='
'
FALSE="proven=false$NL"
TRUE="proven=true$NL"

# ---------------------------------------------------------------------------
describe "AC-1  a merge commit whose tree a passing pull request run judged is proven"

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" -- check
expect "AC-1 proof" \
  "proven-tree: proven $D tree $T_A, pull_request run $RUN_ID" "$TRUE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

# PROVEN_TREE_FULL_ON set, matching nothing that changed: still proven. The
# control for state 10's second case, which must be decided by the MATCH and
# not by the variable being set.
pt "$R" "$M_A" PROVEN_TREE_FULL_ON='docs/* *.lock' -- check
expect "AC-1 with PROVEN_TREE_FULL_ON matching no changed path" \
  "proven-tree: proven $D tree $T_A, pull_request run $RUN_ID" "$TRUE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

# ---------------------------------------------------------------------------
describe "AC-2  the AC-1 fixture changed in exactly one respect runs in full"

# States 1 and 2: the marker lookup prints nothing. For state 1 the API holds
# no artifact of that name; for state 2 it holds one, expired, and the filter
# pinned in the log drops it. The script sees the same empty answer.
stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_mark "$T_A")" ""
ans "$(ep_mark "0000000000000000000000000000000000000000")" "$RUN_ID
"
pt "$R" "$M_A" -- check
expect "AC-2 state 1 (no artifact for T: a moved base)" \
  "$FULL no unexpired artifact named proven-tree-$T_A" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_mark "$T_A")" ""
pt "$R" "$M_A" -- check
expect "AC-2 state 2 (the artifact for T is expired)" \
  "$FULL no unexpired artifact named proven-tree-$T_A" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "pull_request${TAB}completed${TAB}failure${TAB}$H_A${TAB}$WF_PATH
"
pt "$R" "$M_A" -- check
expect "AC-2 state 3 (run R concluded failure)" \
  "$FULL run $RUN_ID concluded failure, not success" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "pull_request${TAB}in_progress${TAB}${TAB}$H_A${TAB}$WF_PATH
"
pt "$R" "$M_A" -- check
expect "AC-2 state 3 (run R is still in progress)" \
  "$FULL run $RUN_ID is in_progress, not completed" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "push${TAB}completed${TAB}success${TAB}$H_A${TAB}$WF_PATH
"
pt "$R" "$M_A" -- check
expect "AC-2 state 4 (run R's event is push)" \
  "$FULL run $RUN_ID was a push run, not pull_request" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "pull_request${TAB}completed${TAB}success${TAB}$H_A${TAB}.github/workflows/nightly.yml
"
pt "$R" "$M_A" -- check
expect "AC-2 state 5 (run R belongs to another workflow file)" \
  "$FULL run $RUN_ID belongs to .github/workflows/nightly.yml, not $WF_PATH" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

OTHER_HEAD="1111111111111111111111111111111111111111"
stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "pull_request${TAB}completed${TAB}success${TAB}$OTHER_HEAD${TAB}$WF_PATH
"
pt "$R" "$M_A" -- check
expect "AC-2 state 6 (run R's head is not H: another pull request's marker)" \
  "$FULL run $RUN_ID ran on head $OTHER_HEAD, not the pull request's head $H_A" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_pulls "$M_A")" ""
pt "$R" "$M_A" -- check
expect "AC-2 state 7 (no merged pull request has HEAD as its merge commit)" \
  "$FULL no merged pull request has HEAD as its merge commit" "$FALSE" \
  "$(L_PULLS "$M_A")"

stub_proven "$M_GH" "$(tree_of "$M_GH")" "$H_GH"
pt "$R" "$M_GH" -- check
expect "AC-2 state 8 (the diff names a path under .github/)" \
  "$FULL always-full path $WF_PATH: under .github/" "$FALSE" ""

stub_proven "$M_PKG" "$(tree_of "$M_PKG")" "$H_PKG"
pt "$R" "$M_PKG" -- check
expect "AC-2 state 9 (the diff names a manifest)" \
  "$FULL always-full path package.json: a manifest" "$FALSE" ""

stub_proven "$M_NVM" "$(tree_of "$M_NVM")" "$H_NVM"
pt "$R" "$M_NVM" -- check
expect "AC-2 state 10 (the diff names a toolchain file, .nvmrc)" \
  "$FULL always-full path .nvmrc: a toolchain file" "$FALSE" ""

stub_proven "$M_REQ" "$(tree_of "$M_REQ")" "$H_REQ"
pt "$R" "$M_REQ" -- check
expect "AC-2 state 10 (the diff names a toolchain file, requirements*.txt)" \
  "$FULL always-full path requirements-dev.txt: a toolchain file" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" PROVEN_TREE_FULL_ON='docs/* src/*' -- check
expect "AC-2 state 10 (the diff names a path matching PROVEN_TREE_FULL_ON)" \
  "$FULL always-full path src/main.ts: matches PROVEN_TREE_FULL_ON" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$SH" "$M_A" -- check
expect "AC-2 state 11 (HEAD has no parent in the checkout: a shallow clone)" \
  "$FULL HEAD has no parent in this checkout" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" GITHUB_EVENT_NAME=pull_request -- check
expect "AC-2 state 12 (GITHUB_EVENT_NAME is not push)" \
  "$FULL GITHUB_EVENT_NAME is pull_request, not push" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" PATH="$NOGH_PATH" -- check
expect "AC-2 state 13 (gh is not on PATH)" \
  "$FULL gh is not on PATH" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_pulls "$M_A")" "" 1
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the pull request call exits non-zero)" \
  "$FULL the pull request lookup failed: gh exited 1" "$FALSE" \
  "$(L_PULLS "$M_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_pulls "$M_A")" "not-a-sha
"
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the pull request call prints something that is not 40 hex)" \
  "$FULL the pull request lookup printed an unexpected answer" "$FALSE" \
  "$(L_PULLS "$M_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_pulls "$M_A")" "$H_A
$OTHER_HEAD
"
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the pull request call prints two heads)" \
  "$FULL the pull request lookup printed an unexpected answer" "$FALSE" \
  "$(L_PULLS "$M_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_mark "$T_A")" "" 4
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the marker call exits non-zero)" \
  "$FULL the marker lookup failed: gh exited 4" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_mark "$T_A")" "run-$RUN_ID
"
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the marker call prints something that is not a run id)" \
  "$FULL the marker lookup printed an unexpected answer" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "" 1
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the run call exits non-zero)" \
  "$FULL the run lookup failed: gh exited 1" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_run "$RUN_ID")" "pull_request${TAB}completed${TAB}success${TAB}$H_A
"
pt "$R" "$M_A" -- check
expect "AC-2 state 13 (the run call prints four fields, not five)" \
  "$FULL the run lookup printed an unexpected answer" "$FALSE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" -GITHUB_REPOSITORY -- check
expect "AC-2 state 14 (GITHUB_REPOSITORY is unset)" \
  "$FULL GITHUB_REPOSITORY is unset" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" -GITHUB_SHA -- check
expect "AC-2 state 14 (GITHUB_SHA is unset)" \
  "$FULL GITHUB_SHA is unset" "$FALSE" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" -GITHUB_WORKFLOW_REF -- check
expect "AC-2 state 14 (GITHUB_WORKFLOW_REF is unset)" \
  "$FULL GITHUB_WORKFLOW_REF is unset" "$FALSE" ""

# The stub answers for HEAD, so a script that read HEAD instead of
# GITHUB_SHA would be proven here.
stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" GITHUB_SHA="$BASE" -- check
expect "AC-2 state 14 (GITHUB_SHA is not HEAD)" \
  "$FULL GITHUB_SHA is not HEAD" "$FALSE" ""

# ---------------------------------------------------------------------------
describe "C-4  the always-full rule fails closed, and reads a name git would quote"

# A paths.conf that cannot be read is itself a reason for full (C-4). The
# copy RN is R without paths.conf, run on the package.json merge: were the
# guard gone, the manifest rule could not fire and the tree would read as
# proven. The script finds paths.conf beside itself, not through HARNESS_DIR:
# sourcing lib.sh resets HARNESS_DIR to <root>/.claude/harness, so an
# exported HARNESS_DIR cannot point it elsewhere (HARNESS-127 R-1).
RN="$W/no-paths-conf"
cp -r "$R" "$RN"
rm -f "$RN/.claude/harness/paths.conf"
RN_ROOT="$(cd "$RN" && pwd)"
assert_eq "C-4 the no-paths.conf copy holds no paths.conf" "absent" \
  "$([ -e "$RN/.claude/harness/paths.conf" ] && printf present || printf absent)"
stub_proven "$M_PKG" "$(tree_of "$M_PKG")" "$H_PKG"
pt "$RN" "$M_PKG" -- check
expect "C-4 paths.conf cannot be read (the package.json merge)" \
  "$FULL cannot classify the changed paths: no $RN_ROOT/.claude/harness/paths.conf" "$FALSE" ""

# A changed path with a non-ASCII name. With core.quotepath on (git's
# default, pinned in the copy), `git diff --name-only` without -z prints
# "caf\303\251/package.json", quotes and octal included, and no rule would
# match it. The copy RC declares nested package.json files manifests, as a
# workspace consumer's paths.conf does; the stock rules name only the root's.
read -r M_CAFE H_CAFE <<< "$(merge_of 'café/package.json={}')"
RC="$W/cafe"
cp -r "$R" "$RC"
git -C "$RC" config core.quotepath true
{ printf 'manifest | **/package.json\n'; cat "$R/.claude/harness/paths.conf"; } \
  > "$RC/.claude/harness/paths.conf"
assert_eq "C-4 the copy's paths.conf classifies café/package.json manifest" "manifest" \
  "$(cd "$RC" && bash scripts/classify.sh 'café/package.json' | awk -F'\t' '{ print $1 }')"
assert_eq "C-4 without -z, git quotes café/package.json in the copy" \
  '"caf\303\251/package.json"' \
  "$(git -C "$RC" diff --no-renames --name-only "$M_CAFE^1" "$M_CAFE" | grep -v '^src/')"
stub_proven "$M_CAFE" "$(tree_of "$M_CAFE")" "$H_CAFE"
pt "$RC" "$M_CAFE" -- check
expect "C-4 a manifest under a non-ASCII directory name" \
  "$FULL always-full path café/package.json: a manifest" "$FALSE" ""

# ---------------------------------------------------------------------------
describe "C-3  the runs a marker names are examined in order, at most ten"

# Two runs for the tree: the first failed, the second qualifies.
stub_proven "$M_A" "$T_A" "$H_A"
ans "$(ep_mark "$T_A")" "101
$RUN_ID
"
ans "$(ep_run 101)" "pull_request${TAB}completed${TAB}failure${TAB}$H_A${TAB}$WF_PATH
"
pt "$R" "$M_A" -- check
expect "C-3 a later run qualifies where an earlier one did not" \
  "proven-tree: proven $D tree $T_A, pull_request run $RUN_ID" "$TRUE" \
  "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN 101; L_RUN "$RUN_ID")"

# Eleven runs; only the eleventh qualifies and it is never asked for. The
# reason is the last examined run's.
stub_proven "$M_A" "$T_A" "$H_A"
_ids=""; _calls="$(L_PULLS "$M_A"; L_MARK "$T_A")"
for _n in 1 2 3 4 5 6 7 8 9 10; do
  _ids="$_ids$_n$NL"
  ans "$(ep_run "$_n")" "pull_request${TAB}completed${TAB}failure${TAB}$H_A${TAB}$WF_PATH
"
  _calls="$_calls$NL$(L_RUN "$_n")"
done
ans "$(ep_mark "$T_A")" "$_ids$RUN_ID
"
pt "$R" "$M_A" -- check
expect "C-3 an eleventh run is never examined" \
  "$FULL run 10 concluded failure, not success" "$FALSE" "$_calls"

# ---------------------------------------------------------------------------
describe "AC-3  a squash merge (one parent) is proven the same way"

stub_proven "$SQ" "$T_SQ" "$H_A"
pt "$R" "$SQ" -- check
expect "AC-3 squash merge" \
  "proven-tree: proven $D tree $T_SQ, pull_request run $RUN_ID" "$TRUE" \
  "$(L_PULLS "$SQ"; L_MARK "$T_SQ"; L_RUN "$RUN_ID")"

# ---------------------------------------------------------------------------
describe "AC-4  record writes the marker in a pull_request run, and nothing otherwise"

MARK_REL=".claude/state/proven-tree/proven-tree-$T_A"
stub_reset
pt "$R" "$M_A" GITHUB_EVENT_NAME=pull_request -- record
expect "AC-4 record on pull_request" \
  "proven-tree: recorded $D tree $T_A, artifact proven-tree-$T_A" \
  "name=proven-tree-$T_A${NL}path=$MARK_REL$NL" ""
MARK_BYTES="<no file>"
if [ -f "$R/$MARK_REL" ]; then MARK_BYTES="$(cat "$R/$MARK_REL"; printf x)"; MARK_BYTES="${MARK_BYTES%x}"; fi
assert_eq "AC-4 record on pull_request: the marker file holds the tree and a newline" \
  "$T_A$NL" "$MARK_BYTES"
assert_eq "AC-4 record on pull_request: the marker file is the only file in its directory" \
  "proven-tree-$T_A" "$(ls -A "$R/.claude/state/proven-tree" 2>/dev/null)"

stub_reset
pt "$R" "$M_A" GITHUB_EVENT_NAME=push -- record
expect "AC-4 record on push" \
  "proven-tree: not recorded $D record runs only on pull_request, not push" "" ""
assert_eq "AC-4 record on push: no marker directory is created" \
  "absent" "$([ -e "$R/.claude/state/proven-tree" ] && printf present || printf absent)"

stub_reset
pt "$R" "$M_A" GITHUB_EVENT_NAME=workflow_dispatch -- record
expect "AC-4 record on workflow_dispatch" \
  "proven-tree: not recorded $D record runs only on pull_request, not workflow_dispatch" "" ""
assert_eq "AC-4 record on workflow_dispatch: no marker directory is created" \
  "absent" "$([ -e "$R/.claude/state/proven-tree" ] && printf present || printf absent)"

# ---------------------------------------------------------------------------
describe "AC-5  GITHUB_OUTPUT unset or unwritable never fails the job and never proves"

NOWHERE="$W/no-such-dir/github-output"

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" -GITHUB_OUTPUT -- check
expect "AC-5 check with GITHUB_OUTPUT unset" \
  "$FULL GITHUB_OUTPUT is unset" "" ""

stub_proven "$M_A" "$T_A" "$H_A"
pt "$R" "$M_A" GITHUB_OUTPUT="$NOWHERE" -- check
expect "AC-5 check with GITHUB_OUTPUT unwritable" \
  "$FULL GITHUB_OUTPUT is not writable" "" ""
assert_eq "AC-5 check with GITHUB_OUTPUT unwritable: nothing is created there" \
  "absent" "$([ -e "$W/no-such-dir" ] && printf present || printf absent)"

stub_reset
pt "$R" "$M_A" GITHUB_EVENT_NAME=pull_request -GITHUB_OUTPUT -- record
expect "AC-5 record with GITHUB_OUTPUT unset" \
  "proven-tree: not recorded $D GITHUB_OUTPUT is unset" "" ""
assert_eq "AC-5 record with GITHUB_OUTPUT unset: no marker directory is created" \
  "absent" "$([ -e "$R/.claude/state/proven-tree" ] && printf present || printf absent)"

stub_reset
pt "$R" "$M_A" GITHUB_EVENT_NAME=pull_request GITHUB_OUTPUT="$NOWHERE" -- record
expect "AC-5 record with GITHUB_OUTPUT unwritable" \
  "proven-tree: not recorded $D GITHUB_OUTPUT is not writable" "" ""
assert_eq "AC-5 record with GITHUB_OUTPUT unwritable: no marker directory is created" \
  "absent" "$([ -e "$R/.claude/state/proven-tree" ] && printf present || printf absent)"
assert_eq "AC-5 record with GITHUB_OUTPUT unwritable: nothing is created there" \
  "absent" "$([ -e "$W/no-such-dir" ] && printf present || printf absent)"

# usage_case <label> <event> <argument>...   exit 2, the usage line on stderr,
# nothing on stdout, nothing in GITHUB_OUTPUT, no marker, no gh call. The
# environment is one in which the subcommand, run without the stray argument,
# WOULD write: a proven push for check, a pull_request for record.
USAGE="usage: bash scripts/proven-tree.sh record|check"
usage_case() {
  local label="$1" ev="$2"
  shift 2
  stub_proven "$M_A" "$T_A" "$H_A"
  pt "$R" "$M_A" GITHUB_EVENT_NAME="$ev" -- "$@"
  assert_eq "$label: exits 2" 2 "$RC"
  assert_eq "$label: prints nothing on stdout" "" "$OUT"
  assert_eq "$label: prints the usage line on stderr" "$USAGE" "$ERR"
  assert_eq "$label: writes nothing to GITHUB_OUTPUT" "" "$GHO"
  assert_eq "$label: writes no marker and calls no gh" "absent|" \
    "$([ -e "$R/.claude/state/proven-tree" ] && printf present || printf absent)|$GHLOG"
}
usage_case "AC-5 an unknown subcommand" push frob
usage_case "AC-5 check with a stray argument" push check extra
usage_case "AC-5 record with a stray argument" pull_request record extra
usage_case "AC-5 no subcommand at all" pull_request

# ---------------------------------------------------------------------------
# HARNESS-183. The script asked only whether paths.conf can be read. With its
# `manifest` rules gone a manifest change was `source`, and the push run that
# refills the dependency cache was skipped. A damaged file - no `test` rule, or
# not the rule `docs | **/*.md` - is a reason for full, as a missing one is.
#
# The commits are the ones above, and the stub calls each proven. The damage goes
# into a copy of the repository, beside the commit: the script reads the file on
# disk. The answers are the story's C-3, whole.
#
# Each half of the check decides alone once. Without its `test` rules the file
# still holds the docs rule; cut inside the last rule it still holds every `test`
# rule. Both files still classify package.json, so only the reason tells there.
H183_PC=".claude/harness/paths.conf"
H183_LAST='docs | **/*.md'
H183_F="$W/h183"; mkdir -p "$H183_F"
H183_D="$W/h183-repo"; cp -r "$R" "$H183_D"
git -C "$H183_D" config core.autocrlf false
H183_ROOT="$(cd "$H183_D" && pwd)"

# The files, made from the fixture's own copy by what its lines say, never by
# number. A project that takes this suite may hold the rule higher up; `shipped`
# is then its file with the rule moved last. UTF-16 is what `>` writes in Windows
# PowerShell 5.1: a mark, then a NUL after each byte.
(
  cd "$H183_F" || exit 1
  tr -d '\r' < "$H183_D/$H183_PC" > shipped
  if [ "$(awk '!/^[ \t]*(#|$)/ { l = $0 } END { print l }' shipped)" != "$H183_LAST" ]; then
    { grep -vxF "$H183_LAST" shipped; printf '%s\n' "$H183_LAST"; } > moved; mv moved shipped
  fi
  : > zero
  awk '/^[ \t]*manifest[ \t]*\|/ { exit } { print }' shipped > beforemanifest
  printf "$(od -An -v -tu1 shipped | awk 'BEGIN { printf "\\377\\376" }
    { for (i = 1; i <= NF; i++) printf "\\%03o\\000", $i }')" > utf16
  awk '!/^[ \t]*test[ \t]*\|/' shipped > notest
  _t="$(awk '{ l[NR] = $0 } !/^[ \t]*(#|$)/ { n = NR } END { for (i = 1; i <= n; i++) print l[i] }' shipped)"
  printf '%s' "${_t%?}" > insidelast
  crlf_copy shipped crlf
  awk -v r="$H183_LAST" '$0 == r { next } /^[ \t]*test[ \t]*\|/ && !d { print r; d = 1 } { print }' shipped > above
)
# h183_facts <name>   What that file holds beside the shipped one, read by a
# parser of the test's own: which of its rules, where the docs rule stands, and
# what its bytes and its end are like. Of the file cut before its first `manifest`
# rule it says only that a `test` rule is left: a project may hold more below it.
h183_facts() {
  local f="$H183_F/$1"
  printf '%s: %s' "$1" "$(LC_ALL=C awk -F'|' -v n="$1" '
    function w(k) { return (!c[k] ? "no " : k == "test" && n == "beforemanifest" ? "at least one " : c[k] == a[k] ? "all " : "some ") k }
    FNR == 1 { part++ }
    { sub(/\r$/, "") } /^[ \t]*(#|$)/ || NF < 2 { next }
    { k = $1; g = $2; gsub(/[ \t]/, "", k); gsub(/[ \t]/, "", g); if (k !~ /^[a-z]+$/) next }
    part == 1 { a[k]++; next }
    { c[k]++; last = (k == "docs" && g == "**/*.md"); if (last) seen = 1 }
    END { printf "%s, %s, docs rule %s", w("manifest"), w("test"), (!seen ? "gone" : last ? "last" : "not last") }' "$H183_F/shipped" "$f")"
  [ "$(tr -d '\000' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', NULs'
  [ "$(tr -d '\r' < "$f" | wc -c)" -eq "$(wc -c < "$f")" ] || printf ', CRs'
  case "$1" in
    zero) printf ', %d bytes' "$(wc -c < "$f")" ;;
    beforemanifest) printf ', cut at [%s]' "$(awk -v n="$(awk 'END { print NR }' "$f")" 'NR == n + 1 { sub(/[ \t]*\|.*/, ""); print }' "$H183_F/shipped")" ;;
    insidelast) printf ', ends in [%s]' "$(awk '{ l = $0 } END { print l }' "$f")"
      [ -z "$(tail -c 1 "$f")" ] || printf ' and no newline' ;;
  esac
  printf '\n'
}
# h183_pt <name> <commit> <head>   One check of that commit with that file on
# disk. H183_READ gains a line when the file was another by the end of the run.
H183_READ=""
h183_pt() {
  stub_proven "$2" "$(tree_of "$2")" "$3"
  cp "$H183_F/$1" "$H183_D/$H183_PC"
  pt "$H183_D" "$2" -- check
  cmp -s "$H183_F/$1" "$H183_D/$H183_PC" || H183_READ="$H183_READ$1 "
}

describe "HARNESS-183 premise: what the damaged and the whole files hold"

assert_eq "HARNESS-183 AC-2 premise: what each damaged file holds" "zero: no manifest, no test, docs rule gone, 0 bytes
beforemanifest: no manifest, at least one test, docs rule gone, cut at [manifest]
utf16: no manifest, no test, docs rule gone, NULs
notest: all manifest, no test, docs rule last
insidelast: all manifest, all test, docs rule gone, ends in [docs | **/*.m] and no newline" \
  "$(for _n in zero beforemanifest utf16 notest insidelast; do h183_facts "$_n"; done)"
assert_eq "HARNESS-183 AC-3 premise: what each whole file holds" "shipped: all manifest, all test, docs rule last
crlf: all manifest, all test, docs rule last, CRs
above: all manifest, all test, docs rule not last" \
  "$(for _n in shipped crlf above; do h183_facts "$_n"; done)"

describe "HARNESS-183 AC-2: with a damaged paths.conf the package.json merge is full, and says why"

while IFS='|' read -r _n _what; do
  h183_pt "$_n" "$M_PKG" "$H_PKG"
  expect "HARNESS-183 AC-2: $_what" \
    "$FULL cannot classify the changed paths: $H183_ROOT/$H183_PC is empty, cut short or unreadable: it must hold a \`test\` rule and the rule \`docs | **/*.md\`" \
    "$FALSE" ""
done <<'EOF_KINDS'
zero|zero bytes
beforemanifest|cut just before the first manifest rule
utf16|as UTF-16
notest|without its test rules
insidelast|cut inside its last rule
EOF_KINDS

describe "HARNESS-183 AC-3 control: with a whole paths.conf the answers are the ordinary ones"

while IFS='|' read -r _n _what; do
  h183_pt "$_n" "$M_PKG" "$H_PKG"
  expect "HARNESS-183 AC-3: $_what: the package.json merge is full, a manifest" \
    "$FULL always-full path package.json: a manifest" "$FALSE" ""
  h183_pt "$_n" "$M_A" "$H_A"
  expect "HARNESS-183 AC-3: $_what: the source-only merge is proven" \
    "proven-tree: proven $D tree $T_A, pull_request run $RUN_ID" "$TRUE" \
    "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"
done <<'EOF_KINDS'
shipped|the shipped file
crlf|the shipped file with CRLF endings
above|with the docs rule standing above the test rules
EOF_KINDS
assert_eq "HARNESS-183 AC-2/AC-3 premise: in every run above the file on disk was the one the case names" "" "$H183_READ"

# ---------------------------------------------------------------------------
# HARNESS-187. Nothing the gates run reads the backlog's markdown, so a change
# of nothing else is proven without asking the API: on a pull request, and on a
# push whose `before` shows that HEAD's first parent is all there was before it.
#
# Each case is one assertion over the whole answer. Where the rule does not
# apply the answer is the one the script gave before the rule existed, word for
# word. The stub answers nothing on a pull request, and on a push it calls the
# merge proven: an answer that came from the API says so, in the log too.
git -C "$R" checkout -q --detach "$BASE"
mkdir -p "$R/docs/backlog/stories"
for _n in A B; do printf 'story %s\nof two lines\n' "$_n" > "$R/docs/backlog/stories/$_n.md"; done
printf 'export const old = 1\nexport const of = 2\n' > "$R/src/old.ts"
git -C "$R" add -A >/dev/null 2>&1
git -C "$R" commit -qm "two stories" >/dev/null 2>&1
H187_BASE="$(git -C "$R" rev-parse HEAD)"

# h187_pr <kind>   A pull request of that change. HD := its head, one commit on
# H187_BASE; MG := GitHub's merge of it. Every kind but `empty` also edits story A.
h187_pr() {
  git -C "$R" checkout -q --detach "$H187_BASE"
  [ "$1" = empty ] || printf 'edited\n' >> "$R/docs/backlog/stories/A.md"
  case "$1" in
    backlog) printf 'new\n' > "$R/docs/backlog/stories/café.md"; rm -f "$R/docs/backlog/stories/B.md" ;;
    wiki)    mkdir -p "$R/docs/wiki"; printf 'a page\n' > "$R/docs/wiki/a.md" ;;
    readme)  printf 'a project\n' > "$R/README.md" ;;
    png)     printf 'a picture\n' > "$R/docs/backlog/x.png" ;;
    out)     git -C "$R" mv docs/backlog/stories/B.md src/x.ts ;;
    in)      git -C "$R" mv src/old.ts docs/backlog/old.md ;;
    submodule) git -C "$R" update-index --cacheinfo 160000,2222222222222222222222222222222222222222,lib/engine ;;
  esac
  git -C "$R" add -A >/dev/null 2>&1
  git -C "$R" commit -q --allow-empty -m "pr head: $1" >/dev/null 2>&1
  HD="$(git -C "$R" rev-parse HEAD)"
  git -C "$R" checkout -q --detach "$H187_BASE"
  git -C "$R" merge -q --no-ff -m "Merge pull request" "$HD" >/dev/null 2>&1
  MG="$(git -C "$R" rev-parse HEAD)"
}
# h187_is <what> <stdout> <GITHUB_OUTPUT> <gh log>   The run just made, whole.
h187_is() {
  assert_eq "HARNESS-187 $1" "exit 0
$2
$3$4" "exit $RC
$OUT
$GHO$GHLOG"
}
H187_YES="proven-tree: proven $D only backlog documents changed (3 path(s))"
H187_PR_NO="$FULL GITHUB_EVENT_NAME is pull_request, not push"

describe "HARNESS-187 AC-7: a pull request of backlog markdown alone is proven, and no other"

stub_reset
while IFS='|' read -r _k _what; do
  h187_pr "$_k"
  pt "$R" "$MG" GITHUB_EVENT_NAME=pull_request -- check
  h187_is "AC-7: with $_what the answer is full" "$H187_PR_NO" "$FALSE" ""
done <<'EOF_KINDS'
wiki|a story and docs/wiki/a.md changed
readme|a story and README.md changed
png|a story and docs/backlog/x.png changed
out|a story renamed to src/x.ts
in|a source file renamed into docs/backlog/
empty|nothing changed
EOF_KINDS
h187_pr backlog
H187_M="$MG"; H187_H="$HD"; H187_T="$(tree_of "$MG")"
pt "$R" "$H187_M" GITHUB_EVENT_NAME=pull_request -- check
h187_is "AC-7: a story edited, one added under a non-ASCII name and one deleted: proven, three paths, no API call" \
  "$H187_YES" "$TRUE" ""
pt "$R" "$H187_M" GITHUB_EVENT_NAME=pull_request PROVEN_TREE_FULL_ON='docs/*' -- check
assert_eq "HARNESS-187 AC-7: PROVEN_TREE_FULL_ON naming those paths wins on a pull request" "exit 0, $FULL, $FALSE" \
  "exit $RC, ${OUT:0:${#FULL}}, $GHO$GHLOG"
pt "$R" "$H187_H" GITHUB_EVENT_NAME=pull_request -- check
h187_is "AC-7: with the head checked out and not its merge, the answer is full" "$H187_PR_NO" "$FALSE" ""
pt "$R" "$H187_M" GITHUB_EVENT_NAME=pull_request GITHUB_SHA="$H187_H" -- check
h187_is "AC-7: with GITHUB_SHA not HEAD, the answer is full" "$H187_PR_NO" "$FALSE" ""
printf '%s\n' "$H187_M" > "$R/.git/shallow"
pt "$R" "$H187_M" GITHUB_EVENT_NAME=pull_request -- check
rm -f "$R/.git/shallow"
h187_is "AC-7: in a checkout of depth 1, the answer is full" "$H187_PR_NO" "$FALSE" ""
# The variable means "run in full", and a marker would claim a full run passed.
pt "$R" "$H187_M" GITHUB_EVENT_NAME=pull_request PROVEN_TREE_FULL_ON='docs/*' -- record
assert_eq "HARNESS-187 AC-7: record records nothing for it, even where PROVEN_TREE_FULL_ON names those paths" \
  "exit 0, output [], marker absent, said recorded: no" \
  "exit $RC, output [$GHO$GHLOG], marker $([ -e "$R/.claude/state/proven-tree" ] && printf present || printf absent), said recorded: $(case "$OUT" in *"proven-tree: recorded"*) printf yes ;; *) printf no ;; esac)"

describe "HARNESS-187 AC-8: so is a push of one commit or one merge of it, when before is HEAD's first parent"

H187_EV="$W/event.json"
h187_event() { # <sha>...   the payload, with a `before` line for each
  { printf '{\n'; [ "$#" = 0 ] || printf '  "before": "%s",\n' "$@"; printf '  "ref": "refs/heads/main"\n}\n'; } > "$H187_EV"
}
# The API would prove the merge, and its answer would not be this rule's.
stub_proven "$H187_M" "$H187_T" "$H187_H"
h187_event "$H187_BASE"
pt "$R" "$H187_M" GITHUB_EVENT_PATH="$H187_EV" -- check
h187_is "AC-8: a push of one merge is proven with no API call" "$H187_YES" "$TRUE" ""
pt "$R" "$H187_H" GITHUB_EVENT_PATH="$H187_EV" -- check
h187_is "AC-8: a push of one commit is proven with no API call" "$H187_YES" "$TRUE" ""
pt "$R" "$H187_M" GITHUB_EVENT_PATH="$H187_EV" PROVEN_TREE_FULL_ON='docs/*' -- check
h187_is "AC-8: PROVEN_TREE_FULL_ON naming those paths wins on a push" \
  "$FULL always-full path docs/backlog/stories/A.md: matches PROVEN_TREE_FULL_ON" "$FALSE" ""

H187_API="proven-tree: proven $D tree $H187_T, pull_request run $RUN_ID"
H187_CALLS="$(L_PULLS "$H187_M"; L_MARK "$H187_T"; L_RUN "$RUN_ID")"
while IFS='|' read -r _k _what; do
  _ev="GITHUB_EVENT_PATH=$H187_EV"
  case "$_k" in
    older) h187_event "$BASE" ;;
    none)  h187_event ;;
    two)   h187_event "$H187_BASE" "$BASE" ;;
    nofile) _ev="GITHUB_EVENT_PATH=$W/no-such-event.json" ;;
    unset) _ev="-GITHUB_EVENT_PATH" ;;
  esac
  pt "$R" "$H187_M" "$_ev" -- check
  h187_is "AC-8: $_what: the API is asked, as before" "$H187_API" "$TRUE" "$H187_CALLS"
done <<'EOF_KINDS'
older|a push of more, before being older than HEAD's first parent
none|an event with no before
two|an event with two befores
nofile|an event file that is not there
unset|GITHUB_EVENT_PATH unset
EOF_KINDS
stub_proven "$M_A" "$T_A" "$H_A"
h187_event "$BASE"
pt "$R" "$M_A" GITHUB_EVENT_PATH="$H187_EV" -- check
h187_is "AC-8: a push of one merge that changes source: the API is asked, as before" \
  "proven-tree: proven $D tree $T_A, pull_request run $RUN_ID" "$TRUE" "$(L_PULLS "$M_A"; L_MARK "$T_A"; L_RUN "$RUN_ID")"

describe "HARNESS-187 AC-7, return 1: a submodule moved beside a story is seen, where its ignore setting hides it"

# `ignore = all` keeps it out of a plain `git diff`. On the base first; its directory
# stays empty, as in a checkout without submodules. Last, because H187_BASE changes.
git -C "$R" checkout -q --detach "$H187_BASE"
mkdir -p "$R/lib/engine"
printf '[submodule "engine"]\n\tpath = lib/engine\n\turl = https://example.invalid/engine\n\tignore = all\n' > "$R/.gitmodules"
git -C "$R" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,lib/engine
git -C "$R" add -A >/dev/null 2>&1
git -C "$R" commit -qm "a submodule" >/dev/null 2>&1
H187_BASE="$(git -C "$R" rev-parse HEAD)"
h187_pr submodule
pt "$R" "$MG" GITHUB_EVENT_NAME=pull_request -- check
h187_is "AC-7: with a story and a submodule marked ignore = all changed the answer is full" "$H187_PR_NO" "$FALSE" ""

summary "proven-tree"
