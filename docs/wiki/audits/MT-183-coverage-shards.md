# Do two coverage shards give the verdicts one run gives? - MT-183

Spike MT-183 (EPIC-01). Written on 2026-12-10 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override) from
the files one measuring dispatch left behind (`feature-developer`, planned
`opus`, resolved Opus 5.5, `claude-opus-5-5`, no override, as it reported).
The writer read `runs.txt`, `run-status.txt`, `overlap.txt`, both DV-1
blocks, every comparison output and the tail of every run log; re-ran the
comparison script on the kept JSON exports (seconds, no test run) and found
each output byte-identical to the saved one; ran the line lookups of AC-4
and the file counts of AC-5, whose output the measurer had not saved; and
read the other repository's state directory once, to date the overlap. It
ran no test and no coverage run.

`$D` is `.claude/state/mt-183/` in this repository (gitignored, kept until
MT-183 is DONE). Times are local, UTC-6. A file name in a comparison is
written as the export writes it on this machine, with backslashes.

## Decided

**Go: MT-184 may be started as planned.** No difference caused by sharding
was found, and `coverage combine` plus `coverage report` on the combined
file took under 2 seconds against a budget of 30. Nothing in AC-6 asks for
MT-184 to be re-planned.

- **The tree.** Commit `23dcec265bdfb033ce0fd39cca74dde5ca8c3985`, the head
  of `story/MT-183-tests-ui-passes-alone-and-two-coverage-s`: `main`'s code
  at `a268fda` plus this story's file. `coverage` 7.16.0, `pytest-cov`
  7.1.0, Python 3.13.18, Windows, one machine. (Evidence: DV-1; the Python
  version from `$D/log/today.log`.)
- **`tests/ui` passes alone.** Five counted runs, two plain and three under
  `--cov=src/mangatl`, each in a fresh process: all exit 0, all 2257 passed.
  (Evidence: AC-1.)
- **The counts.** `N_core` = 4436, `N_ui` = 2257, `N_both` = 6693, and
  4436 + 2257 = 6693. (Evidence: AC-2.)
- **Today's `coverage` total.** 99.1152889134642 %, a margin of
  9.1152889134642 points over 90. The combined shards give the same number
  to the last digit, and the same verdict. (Evidence: AC-3.)
- **Wall times, in seconds.** A (`tests/core` under `--cov=src/mangatl`):
  532. B (`tests/ui` under `--cov=src/mangatl`, run `ui1b`): 502. Today's
  `coverage`: 1318. Today's `coverage-core`: 526. (Evidence: AC-6.)
- **`combine` plus `report`.** 0 s + 1 s in whole seconds as `runs.txt`
  records them; 0.451 s + 1.318 s = 1.769 s by `time`. The report on A
  alone with the three-package filter: 1 s, 0.693 s by `time`; stated
  beside the sum, not added to it. (Evidence: AC-6.)
- **Differences caused by sharding: none.** Today's `coverage` data against
  A and B combined: 126 files of 126 identical in executed lines, missing
  lines, executed branches and missing branches. Today's `coverage-core`
  data against A filtered to the three packages: 37 of 37 identical, both
  totals 100.0, both verdicts pass at 100. (Evidence: AC-3, AC-5.)
- **Differences classified as run-to-run noise: none.** The list MT-184's
  DV-2 may set aside is empty. No difference was found, so the second run
  of today's command, which exists to classify differences, was not made.
  An empty list here means "none observed in one comparison", not "none
  possible": see "What would have to be true".

**What MT-184 and MT-185 may read out without re-measuring:** `N_core`,
`N_ui`, `N_both`, the four wall times, and the `combine` plus `report`
seconds above.

**What they may not take from here:**

- That the shipped helper produces the same data. This spike ran the recipe
  by hand, once. MT-184's own DV-2 and GP-1 compare the gate that ships,
  on MT-184's tree, and an "identical" here does not stand in for that.
- That a file in the three packages which no `tests/core` test imports
  appears in both reports with the same numbers. The tree has no such file
  (34 files with statements, none with an empty executed set), so the case
  was not exercised and is carried by MT-184's AC-3, on a fixture package.
- Anything about the intermittent native crash. No run crashed, and one run
  of today's `coverage` says nothing about how often it does, or whether
  the shards avoid it.
- Anything about CI. Every number is from one Windows machine.

**These decisions rest on:** AC-1 (isolation), AC-3 and AC-5 (the two
comparisons), DV-2 (the comparison script reports a difference when one
exists) and DV-3 (it sees the ui shard on the real data). If one of those
fails on a later check, the go is not settled any more.

## Scope

- **What:** the six acceptance criteria of MT-183: whether `tests/ui` passes
  with `tests/core` not run before it, whether the passed counts partition,
  and whether one instrumented run per test directory gives the `coverage`
  and `coverage-core` gates the same data and the same verdicts as today's
  two commands.
- **Where:** the commit named in `## Decided`, with `git status --porcelain`
  empty before the first run and after the last.
- **Left out:** building the gates (MT-184), CI (MT-185), whether `unit`
  should be dropped or reordered (Contract C-10), the cause and rate of the
  known crash, and any tree but this one.

## Evidence

Not settled: a story that depends on a number here checks it first.

### How the measuring went, and where it left the contract

Twelve long runs, in the order `runs.txt` lists them, driven by two scripts
(`driver.sh`, `driver2.sh`, "Spike code" below), one run at a time. Machine
time as the driver summed it: 7191 s, under the 10800 s budget of Contract
C-4. Known-crash signatures in the 29 files under `$D/log/`: 0 in each
(`grep -cE "Windows fatal exception|Unknown C\+\+ exception|Fatal Python error|qt-message: FATAL"`).
Elapsed, first run to DV-1's "after" block: 11:13:06 to 13:46:06.

Four departures from the contract, none of which the measurer hid:

1. **Four of AC-1's first five runs overlapped another repository's work and
   were discarded.** A session in `D:/fantasy-world-builder` (a different
   repository, not a worktree of this one) ran tests and gate runs from
   11:22:53 to about 12:31. `run-status.sh --all` printed "machine queue:
   free" before each of the four, and was right: `gates.sh --fast`,
   `--gate unit` and plain test commands do not take the machine queue, so
   that check cannot see them. The record is that repository's own
   `attest.log`, copied into `$D/overlap.txt`:

   ```
   2026-12-10T17:22:53Z 323s pnpm exec vitest run --project core --project ui --project render
   2026-12-10T17:28:49Z 1s pnpm exec playwright test --project chromium e2e/keyboard.spec.ts e2e/brush.spec.ts e2e/rivers.spec.ts e2e/borders.spec.ts e2e/nation-colours.spec.ts
   2026-12-10T17:29:01Z 54s pnpm exec playwright test --project=chromium e2e/keyboard.spec.ts e2e/brush.spec.ts e2e/rivers.spec.ts e2e/borders.spec.ts e2e/nation-colours.spec.ts
   2026-12-10T17:30:31Z 524s bash scripts/gates.sh --fast
   2026-12-10T17:39:50Z 84s bash scripts/gates.sh --gate unit
   2026-12-10T17:45:08Z 329s pnpm exec vitest run --project core --project ui --project render
   2026-12-10T17:51:20Z 5s pnpm exec vitest run tests/guards/core-purity.test.ts
   2026-12-10T17:51:35Z 53s pnpm exec playwright test --project=chromium e2e/keyboard.spec.ts e2e/brush.spec.ts e2e/rivers.spec.ts e2e/borders.spec.ts e2e/nation-colours.spec.ts --reporter=list,json
   2026-12-10T17:54:15Z 52s pnpm exec playwright test --project=chromium e2e/keyboard.spec.ts e2e/brush.spec.ts e2e/rivers.spec.ts e2e/borders.spec.ts e2e/nation-colours.spec.ts
   2026-12-10T17:55:36Z 1075s bash scripts/gates.sh
   2026-12-10T18:13:51Z 1040s bash scripts/gates.sh
   plus mutate.sh at 2026-12-10T18:32:24Z: pnpm exec vitest run src/ui/session/store.test.ts
   no file under that tree's .claude/state changed after 12:36:47 local (checked 13:46)
   ```

   Each timestamp is a start: the two full `gates.sh` lines agree to within
   5 s with the "held by pid ..., started 17:55:40Z" and "18:13:56Z" lines
   of `$D/run-status.txt`. Set against `runs.txt`, the runs `ui-plain-2`
   (11:20:39 to 11:29:42), `ui1`, `ui2` and `ui3` (to 12:01:48) all fall
   inside that work; `ui-plain-1` (11:13:12 to 11:20:38) ended 2 minutes
   before its first entry and is kept. The four were re-run as
   `ui-plain-2b`, `ui1b`, `ui2b` and `ui3b` between 13:12:15 and 13:43:59,
   with nothing recorded in the other tree, and **B is `ui1b`**
   (`$D/B-final.txt`; `$D/B.txt` still says `ui1`, the first choice). The
   four discarded runs are in the AC-1 table, marked, and count toward
   nothing.

2. **The order differs from Contract C-4.** C-4 puts all five AC-1 runs
   before anything else. The first five did run first and all passed, so
   AC-1's stop rule was consulted before A was started; the four re-runs
   came after A, today's `coverage` and today's `coverage-core`. Before A
   the driver waited from 12:01:48 to 12:31:22, about 29.5 minutes, while
   the other repository's two full gate runs held the queue (29 "waiting"
   entries in `$D/run-status.txt`). The wait is not in the 7191 s.

3. **A (`core`) was kept although it was not alone on the machine.** It ran
   from 12:31:22 to 12:40:14. In that window the other repository shows
   three things: a `mutate.sh` run of one vitest file at 12:32:24 (its
   mutation log; a single-file vitest run there took 5 s at 11:51), a write
   of `current-story.env` at 12:36:14 (a phase change) and a write under
   `check-boundaries/` at 12:36:47 (a `check-boundaries.sh` run). The
   measurer's report names the first; the writer found the other two by
   reading that state directory's timestamps. **Judgement: kept, and
   acceptable.** None of the three is a gate or self-test run, which is
   what Contract C-1's discard rule and the criteria's preamble name. A's
   coverage data, which AC-3, AC-4 and AC-5 rest on, does not depend on
   machine load. A's wall time, 532 s, is the one number load could bend:
   it sits 6 s from today's `coverage-core`, 526 s, the same 4436 tests
   measured over fewer files in a window with no recorded overlap, and 3 s
   from planning's 529 s. Read it as "about 530 s", not to the second.

4. **Commands the contract does not name.** A second combine into
   `$D/combined-timing/.coverage` and second reports, all under `time`, to
   get sub-second figures (`combine-timing.log`,
   `report-combined-timing.log`, `report-core-included-timing.log`); and
   three extra reports on A (`report-core-whole.log`,
   `report-core-stylesheet.log`, `report-core-three.log`) that serve AC-4's
   control. The counted combine is the first one, `$D/combined/.coverage`.

**The user's answer to Q-2** was one sitting "when nothing else is in
flight". The sitting was one. The machine was not idle for the first part
of it, and the measurer could not have seen that from the check the
contract prescribed. What the counted runs can claim: no overlap is
*recorded* for eleven of them, and A's is described in item 3. See "What
was not checked" for what that record cannot show.

### DV-1 - one tree, the versions planning read

The two blocks are pasted whole in the story, under DV-1. In short: `HEAD`
is `23dcec265bdfb033ce0fd39cca74dde5ca8c3985` before and after;
`git status --porcelain` is empty before and after;
`git diff --quiet origin/main HEAD -- src tests packaging pyproject.toml uv.lock .claude/harness/project.conf`
exits 0 before and after, with `origin/main` at `a268fda`; all 23 lines of
`runs.txt` carry `head=23dcec2`; `coverage` is 7.16.0 and `pytest-cov` is
7.1.0, so the pass-rule check in the story's `## Context` carries over.
DV-1's fourth condition, nothing running before each run, held as the
command reports it and failed in fact for four runs: item 1 above.

### AC-1 - `tests/ui` alone, five times

Claim: `tests/ui` passes with nothing run before it in the process, plain
and instrumented, with one passed count.

Commands (Contract C-3):

    uv run pytest -q tests/ui
    env COVERAGE_FILE=$D/<name>/.coverage uv run pytest -q tests/ui --cov=src/mangatl --cov-report=

From `$D/runs.txt`:

| Run | Command | Exit | Last line | Wall | Counted |
|---|---|---|---|---|---|
| `ui-plain-1` | plain | 0 | `2257 passed in 444.43s (0:07:24)` | 446 s | yes |
| `ui-plain-2b` | plain | 0 | `2257 passed in 433.48s (0:07:13)` | 436 s | yes |
| `ui1b` | `--cov` | 0 | `2257 passed in 499.45s (0:08:19)` | 502 s | yes; this is B |
| `ui2b` | `--cov` | 0 | `2257 passed in 479.10s (0:07:59)` | 483 s | yes |
| `ui3b` | `--cov` | 0 | `2257 passed in 477.31s (0:07:57)` | 480 s | yes |
| `ui-plain-2` | plain | 0 | `2257 passed in 539.92s (0:08:59)` | 543 s | no: overlapped |
| `ui1` | `--cov` | 0 | `2257 passed in 684.39s (0:11:24)` | 689 s | no: overlapped |
| `ui2` | `--cov` | 0 | `2257 passed in 562.00s (0:09:21)` | 565 s | no: overlapped |
| `ui3` | `--cov` | 0 | `2257 passed in 667.09s (0:11:07)` | 671 s | no: overlapped |

`N_ui` = 2257. No run failed, so the stop rule did not fire; no run died
with a `keep-when` signature, so none was repeated for that reason.
`--cov-report=` was accepted by `pytest-cov` 7.1.0: the instrumented logs
hold no terminal report and the exit status is 0, so Contract C-3's
fallback to `term-missing` was not needed.

How it could be unrepresentative: five passes show the suite does not
depend on `tests/core` having run first *on these five occasions*. An
order- or timing-dependent test that fails one time in fifty is not ruled
out. The four discarded runs also passed with 2257, under load, which is
four more occasions and still not a proof.

### AC-2 - the counts partition

Claim: the shards run every test today's command runs, and none twice.

| Count | Value | Source |
|---|---|---|
| `N_core` | 4436 | `core` log, last line: `4436 passed in 526.65s (0:08:46)` |
| `N_ui` | 2257 | the five AC-1 runs |
| `N_both` | 6693 | `today` log, last line: `6693 passed in 1314.32s (0:21:54)` |

4436 + 2257 = 6693.

Control, `uv run pytest --collect-only -q <paths>`, last lines from
`runs.txt`:

    collect-core exit=0 wall=10s head=23dcec2 last=4436 tests collected in 8.59s
    collect-ui exit=0 wall=9s head=23dcec2 last=2257 tests collected in 6.09s
    collect-both exit=0 wall=15s head=23dcec2 last=6693 tests collected in 13.19s

Collected equals passed in each of the three, so no run skipped,
deselected or lost a test. The numbers equal planning's expectations
(Contract C-0); they are measured here, not copied from there.

### AC-3 - the same `coverage` data

Claim: A and B combined hold, for every source file, the same executed
lines, missing lines, executed branches and missing branches as one
process running both directories.

Commands:

    env COVERAGE_FILE=$D/today/.coverage uv run pytest -q tests/core tests/ui --cov=src/mangatl --cov-report=term-missing --cov-fail-under=90
    env COVERAGE_FILE=$D/core/.coverage uv run pytest -q tests/core --cov=src/mangatl --cov-report=
    uv run coverage combine --keep --data-file=$D/combined/.coverage $D/core/.coverage $D/ui1b/.coverage
    uv run coverage report --data-file=$D/combined/.coverage --fail-under=90
    uv run coverage json --data-file=$D/today/.coverage -o $D/json/today.json
    uv run coverage json --data-file=$D/combined/.coverage -o $D/json/combined.json
    uv run python compare.py $D/json/today.json $D/json/combined.json

Result (`$D/cmp/today-vs-combined.txt`, 126 lines each ending
`: identical`, then):

    SUMMARY files_compared=126 identical=126 differing=0 one_side_only=0 left_total=99.1152889134642 right_total=99.1152889134642

Per file: every one of the 126 files under `src\mangatl\` is `identical`;
there is no line and no arc to list. Both totals: 99.1152889134642. Both
exports' `totals` agree field by field as well: 8966 of 9023 statements
covered, 57 missing, 1828 branches, 1789 covered, 39 missing, 37 partial.

Verdicts at 90:

- today: `today exit=0`, and the log's line
  `Required test coverage of 90% reached. Total coverage: 99.12%`;
- the shards: `report-combined exit=0`, last line
  `TOTAL                                      9023     57   1828     37    99%`.

The control (a second run of today's command) was not run: Contract C-1
and the criterion run it only if something differs, and nothing did.

How it could be wrong: the comparison is one run of each side. The story's
`## Context` names the mechanism that could make the two differ (a branch
that takes one arc when `tests/core` warmed a cache first and the other
when `tests/ui` starts cold). On this tree, on this occasion, no arc did.
The instrument's own failure mode, saying "identical" over nothing or
missing a difference, is what DV-2 and DV-3 rule out.

### AC-4 - a line only a ui test covers still counts

Claim: the combined data contains lines A does not, the comparison sees
them, and today's data has them too.

Commands:

    uv run coverage json --data-file=$D/core/.coverage -o $D/json/core.json
    uv run python compare.py $D/json/core.json $D/json/combined.json
    uv run python dv3.py count $D/json/core.json $D/json/combined.json
    uv run python dv3.py lookup $D/json/<name>.json 'src\mangatl\ui\stylesheet.py' <line>

Result (`$D/cmp/core-vs-combined.txt`, last line; and the count, run by
the writer on the kept exports):

    SUMMARY files_compared=126 identical=97 differing=29 one_side_only=0 left_total=57.86563450373237 right_total=99.1152889134642
    ui-only executed lines (in .claude/state/mt-183/json/combined.json, not in .claude/state/mt-183/json/core.json): 3757 across 29 files

**3757 lines** are executed in the combined data and not in A, in 29
files: `src\mangatl\app.py` and 28 files under `src\mangatl\ui\`. The
count agrees with the totals: 8966 covered statements combined, 5209 in A,
and 8966 - 5209 = 3757. In no file does A have an executed line or arc the
combined data lacks.

Three of them, in a file `tests/core` does import (71 % in A), so these
are lines only a ui test reaches and not a whole file A never saw:

    .claude/state/mt-183/json/core.json src\mangatl\ui\stylesheet.py:42 executed=False missing=True
    .claude/state/mt-183/json/today.json src\mangatl\ui\stylesheet.py:42 executed=True missing=False
    .claude/state/mt-183/json/combined.json src\mangatl\ui\stylesheet.py:42 executed=True missing=False
    .claude/state/mt-183/json/core.json src\mangatl\ui\stylesheet.py:48 executed=False missing=True
    .claude/state/mt-183/json/today.json src\mangatl\ui\stylesheet.py:48 executed=True missing=False
    .claude/state/mt-183/json/combined.json src\mangatl\ui\stylesheet.py:48 executed=True missing=False
    .claude/state/mt-183/json/core.json src\mangatl\ui\stylesheet.py:53 executed=False missing=True
    .claude/state/mt-183/json/today.json src\mangatl\ui\stylesheet.py:53 executed=True missing=False
    .claude/state/mt-183/json/combined.json src\mangatl\ui\stylesheet.py:53 executed=True missing=False

Control, a report on A alone (`$D/log/report-core-stylesheet.log`, the
measurer's; the same row is line 121 of `report-core-whole.log`):

    Name                           Stmts   Miss Branch BrPart  Cover   Missing
    --------------------------------------------------------------------------
    src\mangatl\ui\stylesheet.py      17      5      0      0    71%   42, 48, 53, 58, 63

and the same file in the combined report and in today's
(`report-combined.log` line 121, `today.log` line 217):

    src\mangatl\ui\stylesheet.py                 17      0      0      0   100%

Totals: A alone 57.86563450373237 (`report-core-whole.log`:
`TOTAL  9023  3814  1828  4  58%`), combined 99.1152889134642. A alone is
below.

The three lines were chosen by the writer; which three the measurer
looked up was not saved. `report-core-three.log` shows the measurer also
reported on three whole files that A never executes (`app.py`,
`ui\api_key_dialog.py`, `ui\badges.py`, each 0 % in A).

### AC-5 - the same `coverage-core` data

Claim: measuring all of `src/mangatl` and filtering to three packages
gives the same per-file data as measuring only those three.

Commands:

    env COVERAGE_FILE=$D/today-core/.coverage uv run pytest -q tests/core --cov=src/mangatl/domain --cov=src/mangatl/typeset --cov=src/mangatl/bench --cov-report=term-missing --cov-fail-under=100
    uv run coverage report --data-file=$D/core/.coverage --include="src/mangatl/domain/*,src/mangatl/typeset/*,src/mangatl/bench/*" --fail-under=100
    uv run coverage json --data-file=$D/today-core/.coverage -o $D/json/today-core.json
    uv run coverage json --data-file=$D/core/.coverage --include="src/mangatl/domain/*,src/mangatl/typeset/*,src/mangatl/bench/*" -o $D/json/core-included.json
    uv run python compare.py $D/json/today-core.json $D/json/core-included.json

Result (`$D/cmp/todaycore-vs-coreincluded.txt`, 37 lines each ending
`: identical`, then):

    SUMMARY files_compared=37 identical=37 differing=0 one_side_only=0 left_total=100.0 right_total=100.0

The same 37 files on both sides (11 under `bench\`, 16 under `domain\`,
10 under `typeset\`; none on one side only), per file identical in all
four sets, both totals 100.0. The forward-slash `--include` globs
selected the backslash-keyed files on this machine.

Verdicts at 100:

- today: `today-core exit=0`, and
  `Required test coverage of 100% reached. Total coverage: 100.00%`;
- A filtered: `report-core-included exit=0`, last line
  `TOTAL                                  2150      0    498      0   100%`.

Control, a file no `tests/core` test imports (Contract C-6: empty
`executed_lines` with `num_statements` above 0). **None.** Run by the
writer, `uv run python dv3.py nofile <export>`, the same two lines for
`core-included.json` and for `today-core.json`:

    files=37 with_statements=34 with_statements_and_empty_executed=0 []
    files with empty executed_lines (any, incl. no statements)=3 ['src\\mangatl\\bench\\__init__.py', 'src\\mangatl\\domain\\__init__.py', 'src\\mangatl\\typeset\\__init__.py']

34 files have statements and each has at least one executed line. The
three with an empty executed set are `__init__.py` files with 0
statements, present in both reports as `0 0 0 0 100%`; C-6 says they are
not the case the control asks about. So the case is carried by MT-184's
AC-3, on a fixture package, as AC-5 provides.

### AC-6 - the numbers MT-184 reads out

Wall times, the `wall=` of `$D/runs.txt` (Contract C-6):

    core exit=0 wall=532s head=23dcec2 last=4436 passed in 526.65s (0:08:46)
    ui1b exit=0 wall=502s head=23dcec2 last=2257 passed in 499.45s (0:08:19)
    today exit=0 wall=1318s head=23dcec2 last=6693 passed in 1314.32s (0:21:54)
    today-core exit=0 wall=526s head=23dcec2 last=4436 passed in 515.63s (0:08:35)

`combine` plus `report` on the combined file, the sum held against 30 s:

    combine exit=0 wall=0s head=23dcec2 last=Combined 2 files
    report-combined exit=0 wall=1s head=23dcec2 last=TOTAL                                      9023     57   1828     37    99%

and the same two commands repeated under `time`
(`combine-timing.log`, `report-combined-timing.log`):

    real	0m0.451s
    real	0m1.318s

0.451 + 1.318 = 1.769 s. The report on A with the three-package filter,
not added: `report-core-included exit=0 wall=1s`, and `real 0m0.693s`.

Arithmetic on the above, offered as context and decided nowhere: A plus B
is 532 + 502 = 1034 s; today's two commands are 1318 + 526 = 1844 s. The
other AC-1 timings put the cost of instrumenting `tests/ui` at roughly
35 to 65 s: plain 446 and 436 s, instrumented 502, 483 and 480 s.

How it could be unrepresentative: one machine, one run of each long
command, A's caveat from item 3 above. The two exactly repeated
measurements available (plain 446 against 436 s; instrumented 502, 483,
480 s) spread by about 20 s, so no wall time here is good to better than
that.

### The comparison script

`D:\bench\review\mt183-coverage-shards\compare.py`, whole. Run as
`uv run python compare.py LEFT.json RIGHT.json`.

```python
"""MT-183 comparison of two `coverage json` exports (Contract C-5).

Usage: uv run python compare.py LEFT.json RIGHT.json

Over the UNION of the two exports' `files` keys:
  - a file on one side only is reported by name, never skipped;
  - a file on both sides has four sets compared: executed_lines, missing_lines,
    executed_branches, missing_branches (branches as (from, to) pairs), and is
    reported `identical` or, per set, the members only on the left and only
    on the right.
Ends with one summary line. Compares sets, not percentages; ignores `meta`;
takes no tolerance. Standard library only.
"""

import json
import sys

SETS = ("executed_lines", "missing_lines", "executed_branches", "missing_branches")


def load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def as_set(entry, key):
    return {tuple(x) if isinstance(x, list) else x for x in entry.get(key, [])}


def fmt(members):
    return ", ".join(
        f"[{m[0]}, {m[1]}]" if isinstance(m, tuple) else str(m) for m in sorted(members)
    )


def main(left_path, right_path):
    left, right = load(left_path), load(right_path)
    lf, rf = left["files"], right["files"]
    names = sorted(set(lf) | set(rf))
    compared = identical = differing = one_side = 0
    for name in names:
        if name not in rf:
            one_side += 1
            print(f"{name}: LEFT ONLY ({left_path})")
            continue
        if name not in lf:
            one_side += 1
            print(f"{name}: RIGHT ONLY ({right_path})")
            continue
        compared += 1
        diffs = []
        for key in SETS:
            a, b = as_set(lf[name], key), as_set(rf[name], key)
            if a != b:
                diffs.append((key, a - b, b - a))
        if not diffs:
            identical += 1
            print(f"{name}: identical")
            continue
        differing += 1
        print(f"{name}: DIFFERS")
        for key, only_l, only_r in diffs:
            print(f"  {key}: left only ({len(only_l)}): {fmt(only_l)}")
            print(f"  {key}: right only ({len(only_r)}): {fmt(only_r)}")
    print(
        f"SUMMARY files_compared={compared} identical={identical} "
        f"differing={differing} one_side_only={one_side} "
        f"left_total={left['totals']['percent_covered']!r} "
        f"right_total={right['totals']['percent_covered']!r}"
    )


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: compare.py LEFT.json RIGHT.json")
    main(sys.argv[1], sys.argv[2])
```

One property worth knowing before relying on it: `as_set` reads a missing
key as an empty set (`entry.get(key, [])`), so an export made without
branch measurement would compare "identical" on both branch sets against
another such export. Both sides here have branches (1828 in each total),
and DV-2 c shows an arc difference is reported.

## What would have to be true for this to be wrong

- An arc or line that differs between one process and two shards only on
  some runs: a cache warmed in one order, a timing-dependent path. One
  comparison found none; it cannot show there is none.
- A `tests/ui` test that needs `tests/core` to have run first only some of
  the time. Five counted passes, and four more under load, do not exclude
  it.
- `coverage combine` or the `--include` filter behaving differently in
  another `coverage` version. Measured on 7.16.0 with `pytest-cov` 7.1.0.
- The combined file not being A plus `ui1b`. It rests on `B-final.txt`,
  the file times and the measurer's report; see the first item below.
  Since settled by the diff review (round 1): read with `sqlite3`, the raw
  arc tables of `combined` equal `core` ∪ `ui1b`, and all six instrumented
  ui data files are equal to each other (`chk*.py` beside `compare.py`).
- The JSON export losing something the `.coverage` file holds. The
  comparison is of exports, not of the data files, and the terminal
  reports' `Missing` columns are the only cross-check made (they agree for
  the rows read: `stylesheet.py`, `workspace.py`, the totals). Since
  settled by the diff review (round 1): the raw arc tables of `today` and
  `combined` are equal in all 126 files.
- Path separators. Every key is a Windows path; the globs and the union
  were exercised on Windows only.

## What was not checked

- **The exact command lines of the short steps.** `driver.sh` and
  `driver2.sh` hold the twelve long runs. The combine, the reports, the
  exports, the collect-only counts, the comparisons, the doctored copies
  and the `time` repeats were run by the measurer outside any saved
  script; `runs.txt` records their names, exit statuses and last lines,
  not their arguments. The commands in this document are Contract C-3's,
  as the measurer reported using them. The writer re-ran every
  `compare.py` invocation on the kept exports and each matched the saved
  output byte for byte; the combine and the exports were not re-made.
- **Whether the machine was otherwise idle.** The overlap record is one
  other repository's `attest.log`, mutation log and state-file times. It
  cannot show a command that repository ran outside `attest.sh`, a third
  repository, or anything else the machine was doing. "No recorded
  overlap" is the most the counted runs can claim. `run-status.sh --all`
  sees only the machine queue, which is why the first sitting looked idle
  and was not.
- **AC-3's noise control.** Not run, by the criterion's own condition.
  Run-to-run variation of today's command on this tree is therefore
  unmeasured, in either direction.
- **AC-5's never-imported file on the real tree.** There is none; carried
  by MT-184 AC-3.
- **The known crash.** Zero in twelve long runs, one of them the command
  it has been seen in. Nothing follows about its rate or about whether
  the shards avoid it.
- **CI, and any second machine.** Wall times on CI are MT-185's to
  measure.
- **A's wall time free of the other repository's activity.** Kept with
  the caveat in item 3 of "How the measuring went".
- **Which three lines the measurer looked up for AC-4.** Not saved; the
  writer chose and looked up three, shown above.
- **The helper MT-184 will ship.** Not written yet; this spike ran the
  recipe by hand.

## Spike code

`D:\bench\review\mt183-coverage-shards\`, outside the repository:
`compare.py` (above), `doctor.py` (writes DV-2's doctored copies),
`dv3.py` (counts and lookups), `lib.sh`, `driver.sh`, `driver2.sh` (the
long runs, the `run-status` check before each, the crash and budget
rules). It is **unreviewed and not production code**, and MT-184 takes
**no code** from it. What MT-184 may take is the method: export both sides
with `coverage json`, compare the four sets per file over the union of
file names, take no tolerance, print the totals with `repr()`. What it
must re-derive is everything else, on its own tree, against the gate that
ships. Known wrong in it, and harmless here: `as_set`'s default described
under the script; `lib.sh`'s idle check, which trusts `run-status.sh
--all` and so missed the other repository's unqueued runs.

## Stories filed

None. MT-184 and MT-185 exist already and proceed as planned. One
observation is offered to the harness and filed nowhere by this spike:
`run-status.sh --all` reports "free" while another repository runs
`gates.sh --fast`, `--gate` or a plain test command, so "nothing else
running" cannot be established from it alone for a timing measurement.
