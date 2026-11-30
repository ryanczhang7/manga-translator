# The fragmented balloons on the rebuilt development set, and what a merge rule can do about them - MT-166

Spike MT-166 (EPIC-13). Written on 2026-11-30 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override) from
the output of one measuring dispatch (`feature-developer`, planned `opus`,
resolved Opus 5.5, `claude-opus-5-5`, no override). The measurer's whole
hand-back is kept as `D:\bench\review\mt166\measuring-report.md`. The
writer opened every crop named below, re-ran the cheap input checks, and
measured nothing else.

**Indices.** `t` is the **rebuilt** truth document's region index on the
page. `old t` is an index into MT-143's truth document, which no longer
exists; it is only ever quoted. `r` is a stored region's **reading index**
in this run's project. `raw` is the index in `regions_from_detection`'s
output for the page, before `merge_columns` runs; it is what `merged_from`
holds. Every index below carries one of those labels.

## Scope

**Audited.** Which truth balloons of the development set are fragmented
after EPIC-13's stories, why each one is, and whether a rule inside
`detect/columns.py`'s `merge_columns` can join it without joining two
balloons the user confirmed as separate.

**The run.** Detect, OCR and clean on the local GPU, then the bench. No
translation, no Gemini or Claude call, no `live` gate.

| | |
|---|---|
| Pages | `D:\bench\blackjack-v1-ep02-03-mt166\`, 46 `.jpg` (p061 to p084, p087 to p108), copied from `D:\bench\blackjack-v1-ep02-03\` |
| Project | `D:\bench\blackjack-v1-ep02-03-mt166.mtproj`, 270 regions |
| Truth | `D:\bench\blackjack-v1-ep02-03-mt166.truth.json`, a byte copy of `D:\bench\blackjack-v1-ep02-03.truth.json`; 46 pages, 253 regions |
| Bench output, kept whole | `D:\bench\review\mt166\bench.txt` |
| Scripts, their output, crops | `D:\bench\review\mt166\` (`*.py`, `*.out`, `*.attest.txt`, `crops\`) |

**Commit.** `HEAD` was `b6942f3d915be8d58e2b3e4c1d933686b865ea83` and
`origin/main` was `41068b0fde8c5967182fb99fd7f8cc0be6327ea8` after `git
fetch origin`. `git diff --quiet origin/main HEAD -- src packaging tests`
exited 0 and `git status --short -- src packaging tests` printed nothing.
`origin/main` moved from `47f6292` to `41068b0` between the planning and
the measuring; `git diff --stat 47f6292 origin/main -- src packaging tests`
is empty, so the code measured is `47f6292`'s. Every attest record carries
the tree hash `8929d6276ac8304e80fb6d7e6b17202913ce8e68`.

**Truth document.** sha256 of both copies:

    de46544a7a09cf57e1f86b9270fe27d9ebfcc2ec63057316ba4eaebe64baa1ae

Rebuilt on 2026-11-30 and confirmed by the user that day (MT-166 `## Notes`,
Q-1).

**Left out, deliberately.**

- The benchmark chapter (pages 3 to 58). Nothing under it was opened, listed
  or run, and no figure here was measured on it.
- Any paid call. There is no paid figure on the rebuilt truth, and this
  audit gives none.
- Any change to source, tests, constants or the truth document. A candidate
  rule was a function in a scratch script; a different constant was a module
  attribute set in the script's own process.
- MT-143's and MT-159's counts as baselines. They were measured against a
  truth document that is gone (see "Limits").

## Decided

Each verdict says which part of "Evidence" it rests on. If that evidence
later fails, the verdict is no longer settled.

### The fragmented set on the rebuilt truth

**8 truth balloons are fragmented, holding 14 pieces: 7 missed and 1
duplicate** (E-2). It is not MT-159's twelve: five of those are no longer
fragmented, and one balloon that MT-159 did not list is (p064 `t1`).

### One verdict per balloon (AC-4)

| Balloon (`t`) | Now | Pieces (`r`) | Verdict | The rule, or what it would take instead | Rests on |
|---|---|---|---|---|---|
| p064 `t0` | missed | `r0` | `not joinable by a merge rule` | Nothing is left to join. `r0` is one region holding all 13 of the balloon's raw regions, no dark pixel of the balloon is outside a raw mask, and the truth polygon is `r0`'s own polygon. It is counted missed because the bench compares `r0`'s **mask**, which hugs the glyphs, with the truth's rectangle: 0.4036. It would take a change to what the bench compares for a merged region. | E-4, E-8 |
| p064 `t1` | missed | `r1` | `not joinable by a merge rule` | The balloon is `7月` and a long trailing dash. No raw region covers the dash, so there is no second region. It would take the detector's region reaching over the dash. Whether that alone reaches IoU 0.5 was not measured. | E-4 |
| p065 `t1` | missed | `r1`, `r3` | `joinable` | **Rule C5:** two raw regions in one fence also join when both of their overlaps are at least 0.20 (which means they touch both ways). **Wrong joins: 0 strict, 0 loose**, on all 46 pages. The balloon comes back at IoU 0.7403. **What the crop shows is two lobes drawn joined,** not one plain balloon: the outline pinches in from both sides between the upper text block and the lower, with no line between them and one sentence running through both. `joinable` rests on the truth, not on the drawn shape: the user-confirmed truth holds it as one region (edit record `merge` [1, 3], "confirmed merge"; MT-143's "p065 and p104 merged"). C5 would be the first rule to join across the lobes of a joined balloon, the shape EPIC-13 PO-1 (amended) keeps separate where the truth holds two regions. See "p065" below. | E-5, E-6, E-7 |
| p082 `t1` | duplicate | `r2` (`r1` matches it whole) | `not joinable by a merge rule` | `r2` is the tip of the long dash under `君だ`; the middle of the dash has no raw region, and the two ends are 116 px apart along the run. The only rule tried that joins them is a run-gap limit of 116, which is outside the band MT-145 pinned (below) and is not proposed. It would take a region over the dash's whole stroke. MT-168 owns erasing that stroke; nothing owns detecting it. | E-5, E-6 |
| p084 `t1` | missed | `r1`, `r2` | `not joinable by a merge rule` | A rule does join its pieces: **C1**, re-testing whole components, joins the trailing `!!` (`r1`) to its column (`r2`) with 0 wrong joins. The joined region still does not match: IoU 0.4980. So joining does not bring the balloon back. It would take at least C1 and, on the figures, a change to what the bench compares (as for p064 `t0`); that the two together reach IoU 0.5 was not measured. | E-5, E-6, E-8 |
| p104 `t0` | missed | `r0`, `r1` | `the user's decision` | p104's two blocks stay split by choice (`detect/columns.py`, `COLUMN_MAX_GAP_PX`; MT-145). The measurement adds that no gap value in reach joins them: see "p104" below and MT-166 `## Notes`, Q-6. | E-5, E-6 |
| p105 `t0` | missed | `r0`, `r3` | `not joinable by a merge rule` | `あなたは……`: three of the six trailing dots have no raw region. A run-gap limit of 59 joins the two pieces and the region still does not match (0.3647). It would take the dots detected and, on the figures, the bench change as well. | E-5, E-6, E-8 |
| p105 `t1` | missed | `r1`, `r2`, `r4` | `not joinable by a merge rule` | `生きたいですか……？`: the dots after the first and the closing `？` have no raw region. A run-gap limit of 29 joins the three pieces and the region still does not match (0.3303). It would take at least the dots and the `？` detected. Whether that alone reaches IoU 0.5 was not measured; no figure like p105 `t0`'s exists for it. | E-5, E-6, E-8 |

**No balloon's cause is `cause not known`.** No balloon showed the
contradiction case (passing pairs that connect every raw region while the
pieces stay separate).

**Run-gap limits above the shipped 25 are not proposed.** 29, 59 and 116
each join pieces with zero wrong joins on these 46 pages (E-6), and none
brings a balloon back. What declining them costs: scored as if stored, they
would take `spurious` from 27 to 25, 24 and 23 (E-6), and `spurious` is
line 1's own figure. `matched` stays 243 under all three. `COLUMN_MAX_RUN_GAP_PX` is pinned below
`COLUMN_MAX_GAP_PX` by a test MT-145's amendment A-1 added, and
`columns.py` records that no measured negative bounds the run gap from
above on this set. A zero with no negative in reach is not evidence that
the value is safe. This rests on E-6 and on MT-145, and it is the PO's
call, open to the user.

### The prediction (AC-4)

**A prediction, not a measurement.** It is arithmetic on this run's own
no-spend counts on the rebuilt truth (E-1): `spurious` less the pieces of
every `joinable` balloon, `matched` plus every `joinable` balloon that is
missed now.

| | This run, measured | If p065 `t1` were joined by C5 (predicted) | The lines, as the user reads them on the rebuilt truth |
|---|---|---|---|
| `spurious` | 27 | 27 - 2 = **25** | 0 |
| `matched` | 243 of 253 | 243 + 1 = **244** of 253 | at least 250 of 253 |

- **What the prediction leaves short.** `spurious` would be 25 over, and
  `matched` 6 under. Both lines stay not met on the no-spend figure.
- **The 25 left** would be 12 pieces (p064 `r0`, `r1`; p082 `r2`; p084
  `r1`, `r2`; p104 `r0`, `r1`; p105 `r0`, `r1`, `r2`, `r3`, `r4`) and the
  13 art-text regions of E-2.
- **A ceiling the user should know.** The 10 balloons missed now are the 7
  of the table and three that hold no piece (p062 `t2`, p087 `t2`, p096
  `t1`). So `matched` 250 is reached only if **all seven** come back. With
  p104 `t0` kept split, the most the fragmented set can give is 249.
- **No fall or rise from MT-143's counts is given.** EPIC-13's lines 1 and
  2 were set against MT-143's counts (`spurious 106`, `matched 234`) on the
  old truth, as a fall of at least 106 and a rise of at least 16. Those
  counts cannot be recomputed on the rebuilt truth. The user decided on
  2026-11-30 ("Yes, absolute") to read both lines on the rebuilt truth as
  `spurious 0` and `matched` at least 250 of 253 (EPIC-13 `## Done when`).
  The right-hand column is that reading, quoted.
- **No paid figure.** There is no paid run on the rebuilt truth. In words
  only: on a paid run, regions the model marks as art leave `spurious`, and
  a truth balloon it marks as art counts as missed (EPIC-13 PO-3).
- **The candidate's own run agrees with the arithmetic.** With C5's groups
  scored as if they were the stored regions, `candidate.py` printed
  `matched 244, spurious 25` (E-6). That is an extra measurement on a
  scratch grouping, not a pipeline run.

### MT-159's twelve

Five of the twelve are no longer fragmented, and the detector did not
change: the fresh run stores the seed run's regions on 46 of 46 pages
(E-1). What changed is the truth. On four (p077 `t0`, p082 `t2`, p084 `t0`,
p099 `t6`) the rebuild kept the seed region's polygon, so the truth there
follows the detector. On the fifth (p063 `t4`) the reviewer redrew the
polygon. The other seven are still fragmented, p082 `t1` now as a duplicate
(E-3).

**No truth defect was found.** In all twelve crops, and in the crop of p064
`t1`, the writer saw no text outside the truth polygon.

### p065

The writer first read p065 `t1` as an L-shaped balloon. The diff review
read the crop as two lobes drawn joined, and on a second look at
`crops\frag-p065-t1.x2.src.png` the writer agrees: the outline pinches in
from the left above the lower block and from the right below the upper
one, the two lobes share one patch of paper with no outline between them,
and one sentence runs through both.

That is the shape EPIC-13 PO-1, as amended on 2026-11-11, keeps separate
on p063 and p089. What sets p065 apart is only what the truth holds: p063
and p089 are two truth regions each, and p065 is one, by a merge the user
confirmed in the old truth and again in the rebuilt one. The verdict
`joinable` follows the truth. It does not say joined lobes are one balloon
in general.

So C5 would be the first rule in `merge_columns` to join across the lobes
of a joined balloon. What keeps it from joining lobes the user wants apart
is one measured negative, p075 `t2`/`t3` at overlap 0.156 against C5's
0.20, and the fact that p063's and p089's pairs do not overlap across at
all (0.000, E-7). The user decides F-1 knowing this (MT-166 `## Notes`,
Q-8).

### p104

The rebuilt truth holds p104 `t0` as **one** balloon. Its edit record is a
`merge` of seed regions 0 and 1, "consistent with the confirmed p104
merge", and MT-143's audit records the same merge in the old truth. So the
truth and the standing split do not contradict each other: the split was
always a balloon the rule gives up on.

What the measurement adds is that the "38 px pair" is not two columns side
by side. The pair 38 px apart is the upper quotation's ellipsis column
(`raw2`) and the lower block (`raw4`), which sit diagonally: gap along 43,
overlap 0.000 both ways. The upper quotation itself (`raw1`) is 62 px from
the lower block with overlap along 0.489. Raising `COLUMN_MAX_GAP_PX` to 38
joins nothing (candidate C6). Joining them needs a gap limit of at least 62
and an overlap limit under 0.489, and at 54 the shipped rule already joins
two pairs of separate balloons (E-7). This is put to the user as MT-166
`## Notes`, Q-6; the verdict above follows the standing decision.

### Follow-ups proposed (AC-5)

None is filed. Each is the user's to accept.

| # | Title | Files it would write | What it is predicted to change, on this run's counts |
|---|---|---|---|
| F-1 | Two raw regions that touch both ways and overlap by a fifth are one utterance | `src/mangatl/detect/columns.py`, `tests/core/test_detect_columns.py`, `tests/core/test_detect_page.py` | p065 `t1` back: `matched` 244, `spurious` 25 |
| F-2 | A group of raw regions is tested again as a whole against its neighbours in the fence | `src/mangatl/detect/columns.py`, `tests/core/test_detect_columns.py` | p084's `!!` joins its column: `spurious` one less, `matched` unchanged (IoU 0.4980). It reverses a recorded design choice: `_components`' docstring says the relation is evaluated on the input extents and only then closed (MT-008 C-1), and a grown extent reaches further, which enlarges the bridge concern the user ruled on in MT-158 (D-1) |
| F-3 | Spike: what the bench should compare for a merged region, its glyph mask or its outline | `docs/wiki/audits/` (one audit); if accepted after it, `src/mangatl/bench/matching.py` and `tests/core/test_bench_matching.py` | not predicted. p064 `t0` would match (its polygon equals the truth's). The other 252 were not measured |
| F-4 | Spike: ink that continues a column past its region - a trailing dash, ellipsis dots, a closing `？` - and whether the detector's region can be made to reach it | `docs/wiki/audits/` (one audit) | not predicted. Concerns p064 `t1`, p082 `t1`, p105 `t0`, p105 `t1` |

F-3 changes the S2 measure itself, so it is a decision before it is a
story (MT-166 `## Notes`, Q-7). F-4 is a spike because where a fix would live is not
known: the raw regions come from the detector's own output, and no rule in
`merge_columns` can make one.

With every follow-up above landed, **line 1 stays not met** on the no-spend
figure: the 13 art-text regions are spurious whatever is joined. **Line 2
stays not met** unless F-3 or F-4 brings back every other fragmented
balloon and p104 `t0` is joined or the line's figure is read with p104 in
mind. Nothing re-measures the two lines after the follow-ups (MT-166 PO-3,
still open).

## Evidence

Not settled. A story that depends on a figure here verifies it first.

Every script ran as `bash scripts/attest.sh -- uv run --no-sync python -I
D:/bench/review/mt166/<script>`, with each store opened `mode=ro`. Each
attest record is `status: ok`, `exit: 0`, on tree `8929d627…`.

### E-1 The run, its bench, and the two checks on it (AC-1, DV-1, DV-2)

**Claim.** The no-spend run on the rebuilt set matches 243 of 253 truth
regions and leaves 27 spurious; it stores the same regions as the seed run
the truth was drawn from; and the classing script agrees with the bench.

**Commands.**

    uv run --no-sync mangatl-run --no-translate --models packaging/models D:/bench/blackjack-v1-ep02-03-mt166
    uv run --no-sync python -m mangatl.bench D:/bench/blackjack-v1-ep02-03-mt166 --development

The pipeline run took 123 s and ended `46 pages written …; 270 regions left
empty; 0 lines unreviewed; 0 pages not cleaned`. Its log shows the
CUDAExecutionProvider.

**From `bench.txt`.**

    DEVELOPMENT SET - not a benchmark result
    recall                      96.0%  matched 243 / ground truth 253
    spurious                    27
    S5 chapter cost  $—  no priced calls  [development]

In the file, the character after `$` is the single byte 0x97, which is the
cp1252 em dash; read as UTF-8 it is an invalid byte. The words `no priced
calls` are intact.

**From `classify.out`.**

    TOTALS classify.py: matched 243; spurious 27 = pieces 14 + art-text 13 + neither 0 (= 27)
    FRESH vs SEED: 46 of 46 pages hold the same count and the same masks in the same reading order; differ: none

**The 10 missed** (the bench's `missed` line, page ordinal and `t`,
translated to page names): p062 `t2`; p064 `t0`, `t1`; p065 `t1`; p084
`t1`; p087 `t2`; p096 `t1`; p104 `t0`; p105 `t0`, `t1`. Seven are the
fragmented-and-missed balloons of E-2. Three hold no piece: p062 `t2`, p087
`t2`, p096 `t1`.

*How it could be wrong.* One run on one machine. The classing script is
new and unreviewed; agreement with the bench on two totals does not check
it region by region. The old check on a new script, MT-143's seed project,
is gone.

### E-2 The fragmented set (AC-1)

**Method,** MT-143's, as MT-159's audit E-3 restates it. A region is
spurious if `match_regions` (IoU 0.5) pairs it with no truth region. A
**piece** is a stored region whose mask IoU with every truth region on its
page is below 0.5 and whose polygon raster lies at least 50 % inside one
truth region's raster. A **fragmented balloon** is a truth region holding
at least one piece: *duplicate* if a whole region also matches it, *missed*
otherwise. An **art-text region** is one whose polygon raster lies at least
50 % outside the union of the page's truth rasters.

**From `classify.out`** (`t` is the rebuilt truth's index, `r` the reading
index):

    p064.jpg t0 [bubble] fragmented and missed: r0 (IoU 0.404, 1.000 of its polygon raster inside t0)
    p064.jpg t1 [box] fragmented and missed: r1 (IoU 0.446, 1.000 of its polygon raster inside t1)
    p065.jpg t1 [bubble] fragmented and missed: r1 (IoU 0.343, 1.000 of its polygon raster inside t1), r3 (IoU 0.397, 1.000 of its polygon raster inside t1)
    p082.jpg t1 [bubble] fragmented and duplicate: r2 (IoU 0.037, 1.000 of its polygon raster inside t1); matched whole by r1
    p084.jpg t1 [box] fragmented and missed: r1 (IoU 0.054, 1.000 of its polygon raster inside t1), r2 (IoU 0.444, 1.000 of its polygon raster inside t1)
    p104.jpg t0 [bubble] fragmented and missed: r0 (IoU 0.173, 1.000 of its polygon raster inside t0), r1 (IoU 0.427, 1.000 of its polygon raster inside t0)
    p105.jpg t0 [box] fragmented and missed: r0 (IoU 0.357, 1.000 of its polygon raster inside t0), r3 (IoU 0.007, 1.000 of its polygon raster inside t0)
    p105.jpg t1 [box] fragmented and missed: r1 (IoU 0.031, 1.000 of its polygon raster inside t1), r2 (IoU 0.158, 1.000 of its polygon raster inside t1), r4 (IoU 0.142, 1.000 of its polygon raster inside t1)
    8 balloons, 14 pieces

**Art-text regions, 13,** each wholly outside the truth union: p061 `r3`,
`r4`, `r5`; p066 `r1`; p070 `r0`, `r1`, `r2`; p071 `r1`; p072 `r0`; p089
`r3`, `r5`; p097 `r2`; p106 `r0`. No region is classed "neither". The
writer did not open the art-text crops; no verdict rests on them.

One matched region also meets the art-text test and is not counted there,
because art-text is classed among spurious regions only: p097 `r5`, which
matches `t4` at IoU 0.5557 with 0.5619 of its polygon raster outside the
truth union.

*How it could be wrong.* The 50 % rules are MT-143's and were not
re-derived. "User-confirmed" is every one of the 253 regions: the truth
marks all of them `source: human`, which the measurer read from the notes
and the loader and did not count separately.

### E-3 MT-159's twelve, carried over (AC-1's control)

**How a row is carried.** The old `t` identifies nothing today. Each
balloon is carried by the reading indices of its pieces, which is sound
only if this run stores the regions MT-159's run did. MT-159's project is
gone, so the support is indirect: the detector code is the same, both runs
hold 270 regions, and the fresh run equals the seed run on 46 of 46 pages.
All 19 pieces were found; none is `not found`. Every piece lies wholly
(share 1.000) inside one rebuilt truth region, and no balloon's pieces lie
in two.

**The old polygon cannot be compared in any row.** It is gone. No row
guesses at it.

"Op" is what the rebuild's edit record holds at seed index = `r`
(`D:\bench\review\rebuild-edits-N.json`). "Raster equal" asks whether the
truth polygon's raster equals the stored region's polygon raster; where it
does, the truth follows the detector there. "Outside the polygon" is what
the writer saw in the crop outside the green truth outline.

| MT-159's balloon (old `t`) | Pieces (`r`) | Rebuilt `t` | Class in this run | IoU of each piece with that `t` | Op (edits file) | Raster equal | Outside the polygon | Crop (`crops\`) |
|---|---|---|---|---|---|---|---|---|
| p063 old t4 | `r4` | `t4` | matched whole, by `r4` | 0.5240 | `refit`, "polygon extended down to include the trailing dash" (1) | no | no text | `twelve-p063-t4.x2` |
| p064 old t0 | `r0` | `t0` | fragmented and missed | 0.4036 | `keep` (1) | yes | no text | `twelve-p064-t0.x1` |
| p065 old t1 | `r1`, `r3` | `t1` | fragmented and missed | 0.3432, 0.3970 | `merge` [1, 3], "one balloon detected in two pieces (confirmed merge)" (1) | no, no | no text | `twelve-p065-t1.x2` |
| p077 old t0 | `r0` | `t0` | matched whole, by `r0` | 0.5090 | `keep` (2) | yes | no text | `twelve-p077-t0.x2` |
| p082 old t1 | `r1`, `r2` | `t1` | fragmented and duplicate; `r1` matches it whole | 0.6424, 0.0368 | `merge` [1, 2], "君だ and its long dash, dash tail detected separately" (2) | no, no | no text | `twelve-p082-t1.x2` |
| p082 old t2 | `r3` | `t2` | matched whole, by `r3` | 0.7510 | `kind` to `box` (2) | yes | no text | `twelve-p082-t2.x2` |
| p084 old t0 | `r0` | `t0` | matched whole, by `r0` | 0.5385 | `kind` to `box` (2) | yes | no text | `twelve-p084-t0.x1` |
| p084 old t1 | `r1`, `r2` | `t1` | fragmented and missed | 0.0538, 0.4442 | `merge` [1, 2], "試されている…… and its trailing !! detected separately" (2) | no, no | no text | `twelve-p084-t1.x1` |
| p099 old t6 | `r6` | `t6` | matched whole, by `r6` | 0.5836 | `keep` (4) | yes | no text | `twelve-p099-t6.x2` |
| p104 old t0 | `r0`, `r1` | `t0` | fragmented and missed | 0.1728, 0.4271 | `merge` [0, 1], "one balloon holding both quoted lines …; consistent with the confirmed p104 merge" (4) | no, no | no text | `twelve-p104-t0.x2` |
| p105 old t0 | `r0`, `r3` | `t0` | fragmented and missed | 0.3572, 0.0075 | `merge` [0, 3], "word + split-off ellipsis dots; one block, ellipsis included" (4) | no, no | no text | `twelve-p105-t0.x1` |
| p105 old t1 | `r1`, `r2`, `r4` | `t1` | fragmented and missed | 0.0311, 0.1575, 0.1417 | `merge` [2, 1, 4], "polygon extends over the ellipsis and ? down to y~1525" (4) | no, no, no | no text | `twelve-p105-t1.x1` |

**The five no longer fragmented.**

- **p077 `t0`, p082 `t2`, p084 `t0`, p099 `t6`:** the rebuild kept the seed
  polygon (`keep`, or a change of `kind` only), and the truth raster equals
  the stored region's. Whether this run's region is the one MT-159 listed
  rests on the indirect support above. The crops show the whole text inside
  the polygon and none outside.
- **p063 `t4`:** the reviewer redrew the polygon down over the trailing
  dash (`refit`). The stored region `r4` covers `一週間前` and not the dash,
  and matches at 0.5240. The crop shows the dash ending inside the polygon.

**These explain MT-159's rows only as far as the table ties them.** The
audit does not say why MT-159 counted the five as fragmented: that needs
the old polygons.

**Not among MT-159's twelve:** p064 `t1`, a `box` the reviewer refit
"extended down to include the trailing dash" (edits 1). It is fragmented
now (E-4).

*How it could be wrong.* The writer's crop readings are one reader's, from
crops with a 40 px margin; text further from the polygon than that is not
in the crop. The annotated copy draws outlines over the image, so the five
no-longer-fragmented balloons and p064 `t1`, p105 `t0` were also read from
the unannotated `.src.png`.

### E-4 Causes: the balloons holding one stored region (AC-2, cover branch)

**Tool.** `cover.py`; output `cover.out`. Share covered = the piece's mask
pixels inside the truth raster, over the raster's pixels.

| Balloon (`t`) | Piece (`r`), raw behind it | Share covered | What the uncovered part holds | Cause | Crop |
|---|---|---|---|---|---|
| p064 `t0` [bubble] | `r0`, `raw0` to `raw12` | 58302 / 144448 = **0.4036** | **no text.** No other stored or raw region has a pixel in `t0`. Of 17694 dark pixels (grey < 128) in the raster, 0 are under no raw mask. In the crop every glyph of the shout, the `!!` included, is inside `r0`'s outline. | The region is whole. The truth polygon is `r0`'s own bounding-box ring (`keep`, raster equal), `r0`'s mask is exactly its 13 raw masks (their pixel counts sum to 58302), and those glyph masks fill 40.4 % of the box. The bench compares mask with polygon, so the IoU **is** that fill. | `cover-p064-t0.x1`, `frag-p064-t0.x1` |
| p064 `t1` [box] | `r1`, `raw13` | 1810 / 4061 = **0.4457** | **text no raw region covers.** 41 dark pixels under no raw mask, at x 463 to 465, y 1229 to 1267: the long dash under `7月`. The piece's mask ends at y 1229; the truth polygon runs to y 1272. | The detector gives no region for the trailing dash, and the truth polygon was drawn over it. | `cover-p064-t1.x2`, `frag-p064-t1.x2` |

*How it could be wrong.* "Dark" is a fixed grey threshold of 128, a pointer
to where to look and not a definition of ink. That p064 `t1` would match
with the dash covered was **not measured**: the dash is 41 dark pixels in a
raster of 4061, so most of the missing area is the box drawn round it, not
ink.

### E-5 Causes: the balloons holding two or more stored regions (AC-2, pair branch)

**Tool.** `pairs.py frag`; output `pairs-frag.out`, which holds every pair,
every extent and every fence. The limits were read from `detect.columns` at
run time: `COLUMN_MAX_GAP_PX=26 COLUMN_MAX_RUN_GAP_PX=25
COLUMN_MIN_OVERLAP=0.5`. The script asserts its verdict equal to
`columns._is_one_utterance` on every pair and aborts on a disagreement;
there was none. All figures are on half-open extents, as C-5 of the story
defines them.

The table gives each balloon's refusing pair or pairs nearest to joining.
Every other cross pair of the balloon refuses as well and is in the file.

| Balloon (`t`) | Stored `r` → `raw` | Pair (`raw`), fences | Gap across | Gap along | Overlap along | Overlap across | Which clause refuses |
|---|---|---|---|---|---|---|---|
| p065 `t1` | `r1`→[3], `r3`→[4] | 3 / 4, fence 4 / 4 | 0 | 0 | 0.211 | 0.248 | `side by side: overlap 0.211 < 0.50; stacked: overlap 0.248 < 0.50` |
| p082 `t1` (duplicate) | `r2`→[5], `r1`→[4] | 5 / 4, fence 3 / 3 | 0 | 116 | 0.000 | 1.000 | `side by side: overlap 0.000 < 0.50; stacked: gap 116 > 25` |
| p084 `t1` | `r1`→[27, 28]; `r2`→[0, 4, 7, 10, 12, 15, 16, 18, 19, 20, 23, 25] | 27 / 25, fence 1 / 1 | 0 | 1 | 0.000 | 0.348 | `side by side: overlap 0.000 < 0.50; stacked: overlap 0.348 < 0.50` |
| | | 28 / 25, fence 1 / 1 | 0 | 1 | 0.000 | 0.348 | the same |
| | | 27 / 23, fence 1 / 1 | 0 | 29 | 0.000 | 0.333 | `side by side: overlap 0.000 < 0.50; stacked: gap 29 > 25; stacked: overlap 0.333 < 0.50` |
| | | 28 / 23, fence 1 / 1 | 0 | 29 | 0.000 | 0.375 | the same, overlap 0.375 |
| p104 `t0` | `r0`→[1, 2]; `r1`→[4] | 1 / 4, fence 2 / 2 | 62 | 0 | 0.489 | 0.000 | `side by side: gap 62 > 26; side by side: overlap 0.489 < 0.50; stacked: overlap 0.000 < 0.50` |
| | | 2 / 4, fence 2 / 2 | 38 | 43 | 0.000 | 0.000 | `side by side: gap 38 > 26; side by side: overlap 0.000 < 0.50; stacked: gap 43 > 25; stacked: overlap 0.000 < 0.50` |
| p105 `t0` | `r0`→[0, 2, 3, 5, 6, 8, 9, 11, 14, 16]; `r3`→[17] | 16 / 17, fence 0 / 0 | 0 | 59 | 0.000 | 0.966 | `side by side: overlap 0.000 < 0.50; stacked: gap 59 > 25` |
| p105 `t1` | `r1`→[12, 13]; `r2`→[1, 4, 7, 10]; `r4`→[15, 18, 19, 20] | 12 / 7, fence 1 / 1 | 0 | 29 | 0.000 | 1.000 | `side by side: overlap 0.000 < 0.50; stacked: gap 29 > 25` |
| | | 12 / 15, fence 1 / 1 | 0 | 29 | 0.000 | 1.000 | the same |
| | | 12 / 10, fence 1 / 1 | 0 | 30 | 0.000 | 0.311 | `side by side: overlap 0.000 < 0.50; stacked: gap 30 > 25; stacked: overlap 0.311 < 0.50` |
| | | 13 / 7, fence 1 / 1 | 0 | 39 | 0.000 | 0.804 | `side by side: overlap 0.000 < 0.50; stacked: gap 39 > 25` |
| | | 13 / 15, fence 1 / 1 | 0 | 52 | 0.000 | 1.000 | `side by side: overlap 0.000 < 0.50; stacked: gap 52 > 25` |

Within each balloon the passing pairs form exactly the stored regions'
members, for example p084 `t1`: `[[0, 4, 7, 10, 12, 15, 16, 18, 19, 20, 23,
25], [27, 28]]`. For p105 `t0` the other nine pairs with `raw17` have gaps
along of 106 to 608.

**The cause of each, from the figures and the crop** (the reading of each
crop is the writer's):

| Balloon (`t`) | Cause | Crop (`crops\`) |
|---|---|---|
| p065 `t1` | Two lobes drawn joined: the outline pinches in from both sides between an upper text block and a lower one set diagonally below it, with no line between them, and one sentence runs through both. The truth holds them as one region. The two blocks' extents overlap both ways, but by a fifth and a quarter, and each clause asks for a half. | `frag-p065-t1.x2` |
| p082 `t1` | `君だ` and a long dash. `r1` covers the word and the top of the dash, `r2` the dash's tip. The stroke between them has no mask, so the two ends are 116 px apart. | `frag-p082-t1.x2` |
| p084 `t1` | `試されている……` with `!!` set below it as two narrow marks side by side. The pair test is run on raw regions one at a time, and the nearest raw region above the `!!` is one ellipsis dot, 23 px wide: each `!` shares only 0.348 of the narrower width with it. Every glyph in the crop is inside an outline. | `frag-p084-t1.x1` |
| p104 `t0` | One balloon holding two quotations. The upper one (`raw1`, with its ellipsis column `raw2`) sits up and to the right of the lower block (`raw4`). Too far apart across (62), and the 38 px pair is diagonal. | `frag-p104-t0.x2` |
| p105 `t0` | `あなたは` and six trailing dots over screentone. The first two dots are in `r0` (`raw14`, `raw16`), the fourth is `r3` (`raw17`), and the third, fifth and sixth have no mask. So `r3` is 59 px below `r0`. | `frag-p105-t0.x1` |
| p105 `t1` | `生きたいですか……？` in one column, detected as three runs with gaps of 29 px between them. Below `か`, only the first dot has a mask; the other dots and the `？` have none. | `frag-p105-t1.x1` |

**Control (DV-3): holds.** The same script on p061 `r0`, a region the rule
did join and that matches p061 `t0` at IoU 0.6691 (`pairs-control.out`):

    control region p061.jpg r0: merged_from [0, 1, 2, 3, 4]; matches t0 at IoU 0.6691 (match_regions: [0, 0.6691])
      passing pairs: [(0, 1), (1, 2), (2, 3), (3, 4)]
      components of the passing pairs: [[0, 1, 2, 3, 4]]
    DV-3 CONTROL HOLDS: one component equal to merged_from [0, 1, 2, 3, 4]

And `raw.py`'s self-check (`raw.out`): 414 raw regions on 46 pages, and

    SELF-CHECK: 46 of 46 pages: merge_columns(raw, fences) gives the stored mask set; differ: none
    SELF-CHECK (stricter): 46 of 46 pages: sort_regions(merge) equals the stored reading order and merged_from; differ: none

*How it could be wrong.* Which dots hold a mask on p105 was read from the
raw extents and the crop together, not counted by pixel. The control is one
region on one page.

### E-6 Candidate rules (AC-3)

**Tool.** `candidate.py run`; output `candidate-run.out`. A candidate is a
function from a page's raw extents and fences to groups of raw indices; it
uses only what `merge_columns` is given. Each ran on **all 46 pages, 414
raw regions**; no page fails `raw.py`'s self-check.

**The rules, each stated so it can be run again.**

- **SHIPPED:** `columns._components` as it stands. It reproduces the stored
  groups on 46 of 46 pages.
- **C1, component re-test** (a change to `_components`). After the shipped
  components are formed, each pair of components in one fence is tested
  with the unchanged `_is_one_utterance` on the components' extents, a
  component's extent being the bounding box of its members' extents. Pairs
  that pass are joined, and the round repeats until one joins nothing. It
  adds no number. It was aimed at p084 `t1`: the `!!` as a whole is 62 px
  wide, where each `!` alone is 27 or 28.
- **C2, `COLUMN_MAX_RUN_GAP_PX = 29`.** 29 is p105 `t1`'s measured gap
  along (E-5). It is outside the band `columns.py` gives (25 ≤ value <
  `COLUMN_MAX_GAP_PX`), so it is measured here and not quoted. MT-145's own
  sweep, against the old truth, ran the run limit over 6 to 35 and reported
  zero wrong joins throughout (MT-145 `## Notes`, quoted).
- **C3, `COLUMN_MAX_RUN_GAP_PX = 59` and `= 116`.** p105 `t0`'s and p082
  `t1`'s measured gaps along.
- **C2b, a relative run gap** (a change to the stacked clause of
  `_is_one_utterance`): the gap limit becomes `max(COLUMN_MAX_RUN_GAP_PX,
  0.5 × the narrower extent's width)`. The 0.5 was chosen from p105 `t1`,
  where `raw12` is 61 px wide, giving 30.5.
- **C5, a touching clause** (an added clause in `_is_one_utterance`): two
  raw regions in one fence also join when **both** overlaps are at least
  0.20. The scratch rule also tests gap across 0 and gap along 0; an
  overlap above 0 either way already implies that gap is 0, so the two gap
  tests add nothing. The 0.20 lies between two
  figures measured here: 0.156, the overlap across of p075 `t2`/`t3`, which
  must stay apart, and 0.211, the smaller overlap of p065 `t1`'s pair.
- **C6, `COLUMN_MAX_GAP_PX = 38`.** p104's measured gap. It goes against
  the standing split and was measured only to show what it does.
- **C1+C2** and **C1+C2+C5:** the combinations, the last being C5's pair
  test at run gap 29 followed by C1's re-test. In `candidate-run.out` the
  bracketed header of these two prints the shipped constants; the rule sets
  29 inside itself, as its name says.

**Results.** "Back" is AC-3's: one group whose union mask has IoU at least
0.5 with the balloon and which `match_regions`, on the whole page, pairs
with it. p082 `t1` is a duplicate, so it is back under every rule; the
table says separately when its piece `r2` joins. "As if stored" is
`matched` / `spurious` with the groups scored as stored regions, an extra
measurement.

| Rule | Back, of 8 | Pieces joined, balloon not back (best IoU) | Wrong joins, strict | Wrong joins, loose | As if stored |
|---|---|---|---|---|---|
| SHIPPED | 1 (p082 `t1`, the duplicate; `r2` not joined) | - | 0 | 0 | 243 / 27 |
| C1 | 1 | p084 `t1` (0.4980) | 0 | 0 | 243 / 26 |
| C2 (29) | 1 | p105 `t1` (0.3303) | 0 | 0 | 243 / 25 |
| C3 (59) | 1 | p105 `t0` (0.3647), p105 `t1` (0.3303) | 0 | 0 | 243 / 24 |
| C3 (116) | 1; p082 `r2` now joined, IoU 0.6424 → 0.6792 | p105 `t0`, p105 `t1` | 0 | 0 | 243 / 23 |
| C2b (0.5 × width) | 1 | p105 `t1` (0.3303) | 0 | 0 | 243 / 25 |
| **C5 (0.20)** | **2: p065 `t1` back at 0.7403** | - | **0** | **0** | **244 / 25** |
| C6 (gap 38) | 1; p104 `t0` not joined | - | 0 | 0 | 243 / 27 |
| C1+C2 | 1 | p084 `t1`, p105 `t1` | 0 | 0 | 243 / 24 |
| C1+C2+C5 | 2 (p065 `t1`) | p084 `t1`, p105 `t1` | 0 | 0 | 244 / 22 |

p064 `t0` (0.4036) and p064 `t1` (0.4457) do not move under any rule: each
is one region whose raw members are already in one group.

**Causes no rule inside `merge_columns` can address, and why.**

- **A region that is whole and still does not match** (p064 `t0`; p084 `t1`
  once C1 joins it). `merge_columns` groups raw regions. It cannot change
  what the bench compares a group with.
- **Ink that has no raw region** (the dash of p064 `t1`; the middle of p082
  `t1`'s dash; three dots of p105 `t0`; the dots and `？` of p105 `t1`).
  `merge_columns` is given raw regions and fences. It cannot join a region
  that was never made. Joining the pieces round the gap (C2, C3) leaves the
  balloon under 0.5.
- **p104 `t0`.** A larger gap across does not join it (C6), and joining it
  goes against the standing decision. No overlap-free rule was tried.

**The wrong-join counter** (the PO's restatement of MT-145's, MT-166
Contract C-5). A raw region *belongs* to the truth region holding the
largest share of its mask, when that share is at least 0.5. A group of two
or more is a **strict** wrong join when its members belong to two or more
truth regions. It is a **loose** wrong join when two or more truth regions
each hold at least 0.2 of some member's mask.

*How it could be wrong.*

- Zero wrong joins is zero **on these 46 pages against this truth**, which
  was seeded from the shipped rule's own regions.
- A join with a raw region that belongs to no truth region is not a wrong
  join by this counter. It would show as a fall in `matched` or a change in
  `spurious` "as if stored"; `matched` never fell below 243.
- How many groups each candidate changed elsewhere on the 46 pages was not
  printed. For C5, `matched` and `spurious` moved by exactly what p065 `t1`
  accounts for (one more matched, two fewer spurious).
- C5's 0.20 is fitted between one balloon that must join and one pair that
  must not, both on this set. See "What would have to be true".
- C1 and C5 were not run as a pair on their own. The single runs and the
  triple run are consistent with `244 / 24` for the pair; that figure is
  arithmetic, not a run.

### E-7 MT-145's six named pairs, and the counter's control (AC-3, DV-4)

MT-145 named six pairs that must stay apart, as indices into the old truth
or its seed run. Each was looked for on the rebuilt truth by what MT-145
recorded about it, never by its number. The result is the same under every
candidate of E-6.

| MT-145's spelling (quoted, old truth) | Rebuilt truth | Result | How it was identified |
|---|---|---|---|
| p075 2/3 | `t2` / `t3` | stays separate | `raw2` / `raw3`, one fence: gap across 0, gap along 0, overlap along 0.274, overlap across 0.156 (0.15625). One raw pair ties them |
| p063 4/5 | `t4` / `t5` | stays separate | `raw7` / `raw8`: passes `_is_one_utterance` at `COLUMN_MAX_GAP_PX` 54 and not at 26; gap across 53, overlap along 0.881 |
| p089 5/6 | `t5` / `t6` | stays separate | `raw15` / `raw16` (three raw pairs tie them): gap across 51, overlap along 1.000 |
| p098 0/1 | `t0` / `t1` | stays separate | `raw3` / `raw5`: the one nearest pair of two truth regions in a fence on the page; gap across 37, overlap along 0.214 |
| p104 1/2 | **not identified** | - | Looked for: a raw pair in one fence, 38 px apart across, belonging to two truth regions. The only 38 px pair is `raw2` / `raw4`, and both belong to `t0`. So MT-145's "p104 1/2" is, on this truth, the two blocks of one balloon: the standing split, not a pair of truth regions |
| p095 6/7 | **not identified** | - | Looked for: the nearest pair of truth regions in one fence. Each of p095's 8 truth regions is in a fence of its own, so no fence holds raw regions of two. The candidates the planner read from bounding boxes, `t6` and `t7`, are in fences 2 and 7 |

**Control (DV-4): holds.** From `candidate-dv4.out`:

    value tried: COLUMN_MAX_GAP_PX=54 COLUMN_MAX_RUN_GAP_PX=25 COLUMN_MIN_OVERLAP=0.5 -> 4 raw pairs of two truth regions pass _is_one_utterance
      p063.jpg raw7 (t4) / raw8 (t5): gap across 53, overlap along 0.881, gap along 0, overlap across 0.000
      p089.jpg raw15 (t5) / raw16 (t6): gap across 51, overlap along 1.000, gap along 0, overlap across 0.000
      p089.jpg raw16 (t6) / raw17 (t5): gap across 49, overlap along 0.724, gap along 0, overlap across 0.000
      p089.jpg raw17 (t5) / raw18 (t6): gap across 53, overlap along 1.000, gap along 0, overlap across 0.000
    counter on the shipped rule at COLUMN_MAX_GAP_PX=54 COLUMN_MAX_RUN_GAP_PX=25 COLUMN_MIN_OVERLAP=0.5: wrong joins strict 2, loose 2
      strict p063.jpg raw[6, 7, 8] -> truth t[4, 5]
      strict p089.jpg raw[15, 16, 17, 18, 19, 20] -> truth t[5, 6]
    DV-4 HOLDS: every listed pair's group is reported as a strict wrong join at COLUMN_MAX_GAP_PX=54
    counter on the shipped rule at COLUMN_MAX_GAP_PX=26 COLUMN_MAX_RUN_GAP_PX=25 COLUMN_MIN_OVERLAP=0.5: wrong joins strict 0, loose 0

54 gave pairs, so no higher value was run.

*How it could be wrong.* Two of the six pairs are not identified, so
nothing here says they stay separate. The control shows the counter sees a
side-by-side wrong join; it was not shown a stacked or a touching one. The
pair that bounds C5, p075 `t2`/`t3`, stays separate under C5 in the run,
which is the only check on that side.

### E-8 A whole region can fail to match: the fill of a merged region's mask

This was not asked for by a criterion. It is what the cover branch and the
candidates show together, and four verdicts rest on it.

**Claim.** For a merged region, the bench's IoU against a truth polygon
drawn as a box is close to the share of the box the glyph masks fill, and
that share falls on both sides of 0.5 for text that is fully detected.

**What was measured.**

- p064 `t0`: truth raster equal to `r0`'s polygon raster, mask wholly
  inside it, no dark pixel uncovered: IoU 0.4036, missed (E-4).
- The four of MT-159's twelve whose truth raster equals the stored
  polygon's match at 0.5090 (p077 `t0`), 0.5385 (p084 `t0`), 0.5836 (p099
  `t6`) and 0.7510 (p082 `t2`) (E-3). A truth polygon that **is** the
  region's polygon does not give IoU 1.
- The control region, p061 `r0`: 0.6691 (E-5).
- p084 `t1` with its pieces joined by C1: 0.4980. p105 `t0` joined at run
  gap 59: 0.3647. p105 `t1` joined at 29: 0.3303 (E-6).

**The writer's reading, not a measurement.** For p105 `t0`, joining `r3`,
which is one dot, moved the IoU from 0.3572 to 0.3647. Three more dots of
that size would add about as much each, to roughly 0.39. So covering the
uncovered ink would not by itself bring p105 `t0` back. For p105 `t1`,
p064 `t1` and p082 `t1` no such figure exists.

*How it could be wrong.* What the IoU would be with a different comparison
(the region's polygon, or a filled outline, against the truth) was not
computed for any region. The claim rests on nine regions. How the old truth
drew its polygons, and so whether MT-143's counts had the same property,
cannot be known.

## Limits

Two things follow from how the truth was rebuilt (MT-166 Contract C-0).

- **The truth was seeded from the run this story repeats.** Where the
  reviewers and the user left a seed polygon as it was, the truth polygon
  is the detector's merged region. A balloon of MT-159's twelve can
  therefore stop being fragmented with no change to the detector, and four
  did (E-3). The user confirmed the truth from overlay sheets ("I didnt see
  anything that was actually missed"). That is evidence that those regions
  hold the whole text; it is not a second measurement. The writer looked at
  each crop for that reason and found no text outside a polygon. The same
  seeding is why "zero wrong joins" at the shipped limits was expected, and
  why a zero for a candidate is weaker than it looks.
- **MT-143's baselines do not carry over.** `spurious 106` and `matched
  234` were the seed run at `723b8ec` against the old truth. Neither that
  project nor that truth exists, and this story ran no old code. A fall or
  a rise "from MT-143's count" cannot be computed on the rebuilt truth, and
  this audit computes none. MT-159's twelve, its 19 pieces and its paid
  figures are quoted as MT-159's, against the old truth.

## What would have to be true for this to be wrong

- This run does not store the regions MT-159's run stored. Then the twelve
  rows carry the wrong regions over. The support is indirect (E-3).
- The rebuilt truth is wrong about a region. Every class and every wrong
  join is counted against it.
- A pair of separate balloons somewhere touches both ways with both
  overlaps at 0.20 or more. C5 would join it. On this set the nearest
  negative is p075 `t2`/`t3` at 0.156, so the margin is 0.156 to 0.211,
  from one example on each side.
- MT-008's corpus holds such a pair. Read from MT-008's notes and not
  measured: its one pair that must stay apart (`011.jpg` box 4, overlap
  0.3185) has a gap of 3 px across, so its overlap across is 0 and C5 does
  not reach it. To be joined it would have to close the 3 px and then
  overlap across by a fifth of the narrower width, about 27 px on its
  134 px region. Its overlap along, 0.3185, is already over 0.20.
- Scan resolution differs. Every limit here is a pixel count at 1414 px
  wide; C5's two overlaps are fractions, and it has no pixel limit of its own.
- The fence boxes differ on another run or provider. Every pair test is
  inside one fence. This run was on the CUDA provider.
- `match_regions` pairs differently when groups change elsewhere on a page.
  "Back" was judged on the whole page's groups for that reason.

## What was not checked

- **The benchmark chapter,** in any form.
- **A paid run.** No art marks, so no paid `spurious` or `matched` on the
  rebuilt truth.
- **C5, or any candidate, through the real `merge_columns` and the
  pipeline.** Candidates grouped raw regions in a scratch script. No
  candidate's regions were stored, OCR'd, cleaned or benched.
- **C5 and C1 against the repository's tests,** MT-008's corpus and the
  chain test in `tests/core/test_detect_page.py` among them. No test was
  run.
- **Horizontal text.** Every figure is for `axis="vertical"`.
- **What IoU a different bench comparison would give,** for any region
  (E-8).
- **Whether p064 `t1`, p082 `t1` or p105 `t1` would match with their
  uncovered ink covered.**
- **Whether the cleaned pages still show the uncovered dash, dots and
  `？`.** The bench measures residual ink on matched regions only, and these
  balloons are missed. The cleaned pages were not opened.
- **The three balloons missed and not fragmented** (p062 `t2`, p087 `t2`,
  p096 `t1`). Named, not looked at.
- **The 13 art-text regions.** Counted and listed; their crops were not
  opened by the writer.
- **Two of MT-145's six pairs,** p104 1/2 and p095 6/7: not identified, so
  not checked.
- **`COLUMN_MAX_GAP_PX` at 72,** where MT-145 saw a third wrong join. The
  control stopped at 54.
- **The classing script, region by region.** It agrees with the bench on
  both totals.
- **Why the development set vanished,** and anything about the old truth's
  polygons.
- **A second machine.** Every run is this one's.

## Spike code

All of it is in `D:\bench\review\mt166\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. A later story may take the *methods* restated here and the
*statement* of rules C1 and C5 in E-6, and must re-derive every count and
write its own tests first. It takes one number from here, C5's 0.20, and
only together with the two figures that bound it (0.156 and 0.211), which
it measures again. Every script runs as `uv run --no-sync python -I`, opens
stores through `file:…?mode=ro` URIs, and imports `mangatl` from the
checkout without changing it.

| Script | Method, restated |
|---|---|
| `common.py` | Shared helpers, loaded by path because `-I` drops the script's directory. Reads regions with `Project.read_regions`' query and decoding, read-only. Loads the truth with `load_ground_truth(benchmark=False)`. `poly_raster` drops a polygon's closing vertex and calls `bench.matching.polygon_mask`. `crop` cuts a truth polygon's bounding box plus 40 px from the source page in the `-mt166` copy and writes a `.src.png` and an `.ann.png` (truth outline green, each mask's contour in its own labelled colour), both doubled when the longer side is under 500 px. |
| `raw.py` | Per page, `detect/page.py`'s chain stopped before `merge_columns`: `_decoded_page` (RGB), `letterbox`, `session.run`, `decode_boxes`, `probability_to_page`, `regions_from_detection`; fences from `integer_boxes(boxes, w, h)`. The session is `load_detector(packaging/models/comic-text-detector.onnx, select_providers(available_providers()))`. Self-check: the sorted mask bytes of `merge_columns(raw, fences)` against the stored masks, and `sort_regions(merge)` against the stored reading order and `merged_from`. Each stored `r` is tied to raw indices by `merged_from`, else by mask equality with exactly one raw region. Writes `raw.pkl`. |
| `classify.py` | MT-143's classes (E-2) on the regions the bench scores. Also: the fresh run against the seed run per page (count, and masks in reading order); the 19 pieces carried over; the edit-record op at seed index = `r`, looked up in all five edit files; polygon-raster equality; the crops. Writes `classify.json`. |
| `pairs.py` | For a set of raw indices: `columns._extent(columns._decode(mask))`, `columns._fence_of`, the four figures of E-5, and a verdict in `_components` / `_is_one_utterance` order with the limits read at run time, asserted equal to `_is_one_utterance`. Passing pairs are closed into components with union-find. Modes: `control` (DV-3) and `frag` (every balloon holding two or more stored regions). |
| `cover.py` | For a balloon holding one stored region: share covered; every stored and raw region with pixels inside the truth raster; the raster's dark pixels (grey < 128) under no raw mask, with their extent; the crop. |
| `candidate.py` | `dv4`: lists raw pairs of two truth regions passing `_is_one_utterance` at `COLUMN_MAX_GAP_PX` 54 (then 60 to 90 in steps of 6 until a value gives one), then runs the wrong-join counter on the shipped `_components` at that value and at 26. `run`: identifies the six named pairs, then applies each rule of E-6 to all 46 pages and reports, per rule, which balloons are back, whether their pieces joined, strict and loose wrong joins, the named pairs, and `matched` / `spurious` as if stored. Union masks are encoded with `_encode_one_bit_png` before `match_regions`. |

**Known to be rough.**

- `raw.py` uses `detect.page._decoded_page`, which the story's Contract C-4
  did not list; `detect_page_regions` uses it too.
- The "polygon raster" of an unmerged stored region is its contour polygon;
  of a merged one, its bounding-box ring. The piece test and "raster equal"
  both use it.
- The two combined candidates print the shipped constants in their header
  (E-6).
- Two runs were superseded and are not the ones quoted: `classify.py`
  first exited 1 on a `UnicodeEncodeError` printing a Japanese edit reason
  to a cp1252 console (fixed by reconfiguring stdout, no logic change), and
  `candidate.py run` was re-run with a "joined" column and the p095 / p104
  diagnostics added, with the same figures.
- The loose wrong-join count is the measurer's reading of the Contract's
  sentence.

## Stories filed

None. The four follow-ups under "Decided" are proposals; each is the
user's to accept, and none is filed without the user.
