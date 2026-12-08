# Why Japanese is left in four balloons of the live run, and why the bench saw two of them - MT-186

Spike MT-186 (EPIC-13). Written on 2026-12-08 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override) from
the output of one measuring dispatch (`feature-developer`, planned `opus`,
resolved Opus 5.5, `claude-opus-5-5`, no override seen). The measurer's
whole hand-back is kept as `D:/bench/review/mt186/measuring-report.md`,
with the log and attest record of each run in `D:/bench/review/mt186/out/`.
The writer read the logs behind every figure below, opened the crops named
under "Crops opened", re-ran the cheap input checks, read four pages' region
and line rows from the read-only project copy, and measured nothing else.

**Indices.** `t` is a truth document's region index on the page. `r` is a
stored region's reading index in that run's project. `comp` is a label of
`cv2.connectedComponentsWithStats` on that page's source ink and means
nothing outside the script's run. Every index below carries one of those.

**The two cleaned pages.** *Stored* is what the cleaner wrote to the
project. *Composed* is the stored page with the source put back over every
region excluded after the clean. On p012 and p020 no region is excluded and
the two are the same image. On p016 and p018 they differ (13,457 px and
475 px), only over the regions excluded as art. Every leftover count below
is the same on both, so one figure is given, and the one exception is said.

## Scope

- **What:** the four balloons the user named in the review of 2026-12-08
  (p012 and p016, the joined double balloon; p018, the left half of the
  joined double balloon at the bottom left; p020, the "BEEP BEEP BEEP"
  balloon), on the live run of the benchmark chapter of 2026-12-07; and the
  same causes counted on the development set.
- **Code:** branch `story/MT-186-why-japanese-is-left-in-four-balloons-of`
  at `417c293`; `origin/main` is `e0e2ef6`. `git diff --quiet origin/main
  HEAD -- src packaging tests` exits 0 and `git diff --stat 9932b6e HEAD --
  src packaging` prints nothing, so the functions called are the ones the
  live run ran (`9932b6e`).
- **The live-run copy was read for diagnosis only** (the user, 2026-12-08:
  "Yes, diagnosis only"), through byte copies of `project.db`, the truth
  document, and the source and baked page of p012, p016, p018 and p020
  only, in `D:/bench/review/mt186/live/`. Nothing in it was run, cleaned,
  baked to disk or written. The inpainter was never called on a benchmark
  page. `all-jp`, `all-en`, `dl` and every other copy of the benchmark
  chapter were not opened.
- **The development set:** `D:/bench/blackjack-v1-ep02-03-mt186/` (46 pages,
  truth sha256 `de46544a...baa1ae`, 253 regions), run fresh without
  translation. It spent nothing.
- **Left out:** any fix, any change to the bench, MT-187's question (English
  set smaller than its balloon allows where no Japanese is left), the five
  other regions over the residual limit on the live run, and the wording of
  any translation.
- **No number proposed here was chosen on the live-run copy.** The one
  number a candidate carries, CR-1's `F = 0.03`, was read off the
  development set (E-7). The *shape* of CR-1 was suggested by what the three
  live balloons showed, and that is said where it is stated.

## Decided

### One cause per balloon (AC-1)

| Balloon | Cause | In one line |
|---|---|---|
| p012 `t3` (right lobe; `t4`, the left lobe, is clean) | **H-6** | The inpainter left and drew ink inside the erase mask: a dark smear the size of one glyph where 永 and its ruby えい stood. 231 px in `t3`'s polygon, 189 of them where the scan was paper |
| p016 `t0` (upper lobe; `t1`, the lower lobe, is clean) | **H-6** | The same: two marks at the ruby せい/どう, 51 px, 47 of them where the scan was paper |
| p018 `t7` (left lobe, the one the user named; `t6` is clean) | **H-6** | The same: one smear over the lower half of 験, the last glyph of the column, 101 px, 35 of them where the scan was paper |
| p020, stored `r0` (no truth region) | **H-1, compounded by H-3** | No region reaches the う at the top of the scream: the detector's one region starts at y888, below it, and none of the う's own pixels is in the union of the region masks. The う is also one ink component with the balloon's outline and the art (comp 423, box 1238x1354). That component *was* touched by the union elsewhere, and the size clause refused it. About 9,000 px of it are left, whole. A fragment of the first あ's dakuten is left too (527 px) |

On the three H-6 balloons the erase mask's component took the inpainter's
**model** path and not its flat fill, on 9, 2 and 2 ink pixels in a ring of
2,643, 1,928 and 4,537 px: on p012 and p016 the edge of the ruby, which the
mask cuts through; on p018 the foot of 験. The clean balloon used as the
control (p012 `t0`) took the flat fill and has nothing left. **Why the model
draws a glyph-like mark there is `cause not known`**: the inpainter was not
run on a benchmark page, by the Contract.

H-2 and H-5 are the cause of none of the four. H-4 (the ring clause) is not
the cause of any balloon, but it is upstream of the three H-6 balloons and
of p020's dakuten: see E-2.

**This is the cause class the user declined on 2026-11-25** (MT-159's
candidate 5, the inpainter's strokes on the development set's p075). Three
of the four balloons the user named on 2026-12-08 are that class. The audit
names the decision and does not reopen it; whether the review reopens it is
question Q-4 under "Questions for the user".

### The squeeze (AC-2)

| Balloon, region | Rule | Split by `shared_parts` | Size as baked | Verdict |
|---|---|---|---|---|
| p012 `r3` (`t3`) | star | yes, rival `r4` | 14, overflowed | **The ink (S-1)**, under the amended setting (b+) only: painting the leftover *and redrawn* ink paper-white gives 19, not overflowed. Under the Contract's setting (b) as written the verdict is `neither` (14, 14, 14), because (b) paints source ink only and most of this smear is redrawn. The split did not squeeze it: unsplit is 14, overflowed |
| p016 `r1` (`t0`) | flood | yes, rival `r2` | 18 | **Neither.** 18 with the ink and without it; 17 unsplit. What holds it at 18 is `cause not known` here and is MT-187's question |
| p018 `r8` (`t7`) | flood | yes, rival `r6` | 31 | **Neither.** 31 throughout; 14 unsplit. The user reported no squeeze here |
| p020 `r0` | flood | no | 17 | **Neither.** Painting the う out grows the interior by 22,008 px and the size goes to 16, not up. What sets 17 is `cause not known` here and is MT-187's question |

So the user's "the english text getting much less space because of it"
holds for p012. On p016 ("same exact thing") the ink is there and the small
English is not its doing. On p020 the English is small with or without the
う. No split region is set smaller than its unsplit interior would set
it (E-3), so S-4 squeezed none of them.

### Why the bench flagged two of the four (AC-3)

- **p012 `t3`, 0.0259, and p016 `t0`, 0.0140, were flagged**, and mostly by
  ink the cleaner *drew*: on p016 `t0` none of the 91 counted pixels is
  leftover source ink and 60 are redrawn.
- **p018 `t7`, 0.0050, was not flagged: B-3.** 200 ink-like pixels in a
  polygon of 39,882 px. The same 200 px are over the limit in any polygon
  under 20,000 px. B-4 drops 2 px.
- **p020 was not flagged for a reason outside B-1 to B-5: the truth has no
  region on the balloon**, so there is no polygon to measure. The stored
  region there is counted spurious and its residual is never read. On its
  polygon `ink_fraction` is 0.0507, and 9,417 of the balloon's leftover
  pixels (the う) lie outside even that polygon.
- **The pairing in the story's Context holds** (DV-4): "p012 r3" is file
  p012, truth `t3`; "p016 r0" is file p016, truth `t0`; "p016 r1" is truth
  `t1`, missed by the matching although stored `r2` erased it and set its
  English.

### The development set (AC-4)

By the rules restated under "Spike code", on 253 truth regions of 46 pages:

| Cause | Balloons with text left | Note |
|---|---|---|
| H-1, not touched | **8** (9 rows; p066 `t5` and `t6` share one balloon) | 5 truth regions the matching missed, with text left; 4 matched regions in 3 balloons (p063 `t10`, p066 `t5` and `t6`, p081 `t1`) with one piece 1 to 4 px from the mask |
| H-2, size, inside the balloon | **0** | |
| H-3, size, joined to the outline | **0** | Cannot be developed against this set. A set with hand-lettered screams or sound effects drawn through a balloon's outline would carry it |
| H-4, ring, text left *outside* the erase mask | **0** | Four ring-class text specks exist, all inside the mask, so not the ring clause's doing |
| H-5, excluded as art | **0 by construction** | A run without translation has no region excluded as art. Only a translated (paid) run carries it |
| H-6, text remnant inside the erase mask | **10 regions** | 6 are specks of 6 to 24 px; p075 `t2` and `t3` (159 and 68 px) are MT-159's declined case; p084 `t0` is 132 px; p105 `t0` is one whole ellipsis dot on art, 215 of its 227 px left, in a blob of 692 px. Every one is on the model path |

By the size of the mark, the development set has four regions at or over
the smallest of the live three (231, 101 and 51 px): p105 `t0` (692), p075
`t2` (159), p084 `t0` (132) and p075 `t3` (68). p105 `t0` is the only
development case of a *whole* glyph left inside the erase mask, and it is
unlike the live three in two ways: it sits on art, not on paper, and its
truth region is one the matching missed. None of the four is a mark in an
otherwise clean balloon on paper beside ruby, which is what the live three
are. The squeeze cannot be measured on this run at all: it has no English.

**PO-2, the residual line.** EPIC-13's third "Done when" line was read by
MT-159 on the development set with `ink_fraction`. 16 development truth
regions have text left by this audit's rules, each counted once:

- 9 matched regions with a text remnant inside the mask. `ink_fraction`
  flags 2 of them (p075 `t2` and `t3`) and passes 7. Two of the 7 (p063
  `t10`, p081 `t1`) also have an untouched piece.
- 2 more matched regions whose only text left is an untouched dot (p066
  `t5` and `t6`). Both pass.
- 5 regions the matching missed, which are not measured at all. One of
  them, p105 `t0`, is the tenth H-6 region.

So that verdict rested on a measure that could not see 14 of the 16.
Recorded; this audit reopens nothing.

### One verdict per cause (AC-5)

- **H-6: a candidate rule, CR-1, and it is not enough.** *Fill flat when at
  most `F = 0.03` of a component's ring is below 225 and the ring's paper
  pixels alone are flat (spread at most `FLAT_MAX_SPREAD`).* It would write
  `src/mangatl/clean/inpaint.py` and `tests/core/test_clean_inpaint.py`.
  On the development set it switches 7 components, fixes **1** of the 10
  regions (p090 `t4`, measured), and erases **0** non-text components on
  the 46 pages, so there are no three largest to name. **It is predicted to
  change none of the four live balloons**: their rings' paper parts have
  spreads of 13, 28 and 29 against the limit of 8, and p020's う is outside
  the mask. CR-1 as stated is therefore not recommended for building. It is
  reported because a candidate that fails is a finding. The decision that
  leaves H-6 as it is today is the user's of 2026-11-25 (above).
- **H-1: `not fixable in the cleaner`.** The cleaner erases what a region's
  mask touches. Where no region is on the text (p020's う; the development
  set's p062 `t2`, p087 `t2`, p096 `t1`) it would take the detector finding
  it, which EPIC-13 leaves out ("Deliberately not in this epic"). Where a
  piece sits 1 to 4 px outside a mask (a last ellipsis dot, a closing
  bracket, a dot beside a column, the tails of p105 `t0` and `t1`), it
  would take a rule that reaches past the mask. No such rule was stated or
  measured here, so none is offered as a candidate; it is follow-up FU-2.
- **H-3: `not fixable in the cleaner`.** A glyph that is one ink component
  with the balloon's outline cannot be separated from it by a rule over
  components. It would take a mask drawn for that lettering by the detector
  or by hand. The development set has no case to develop against.
- **The bench: no measure is proposed.** No measure over truth polygons can
  report p020, because the truth has no region there, so no such measure
  reports all four balloons. The one measured, CM-1 (the count of ink-like
  pixels per matched region), does not separate text from non-text on the
  development set: outline crossings and frames reach 275 to 426 px and
  tone reaches 17,874, while four of the nine matched regions with a text
  remnant read 12 to 19 (p101 `t3`, p090 `t4`, p063 `t10`, p081 `t1`).
  At the limit that keeps the non-text out (276) it reports one of the four
  balloons; at the limit that catches the smallest remnant (12) it reports
  three of the four and 24 development regions, most of them not text.

### MT-159's two tone regions

The Contract (C-6) asked for each to be identified on the rebuilt truth by
nearest polygon area to "23475" and "4181". **Those two figures are not
polygon areas.** In MT-159's audit they are the column "Counted ink px".
The rule therefore could not work, and did not:

- **p061:** nearest by area is `t2` (16,188 px). Its crop shows text on a
  white box, not on tone. By C-6's rule: **not identified.**
- **p088:** nearest by area is `t0` (42,170 px, ten times the figure). A
  match ten times off is not an identification by that rule either: **not
  identified by C-6's rule.**

What can be said without the rule, and is said as a different thing: MT-159
describes its p061 `t0` as "a white, outlined vertical title on dark
halftone, with building art at the foot" at 0.5235, and its p088 `t0` as
"the episode title ... on light screentone crossed by vertical lines" at
0.0991. On the rebuilt truth, p061 `t0` is that title (0.5306) and p088
`t0` is that title (0.1000). That is an identification **by MT-159's
description and the bench value, made by the writer from the crops**, not
by area. CM-1 reads 17,874 and 4,215 there: it still reads tone as ink.
Since no measure is proposed, DV-6's control does not run; these figures
are reported only.

### Follow-ups proposed (AC-6)

None is filed. Each is the user's to accept.

- **FU-1 - "A balloon's erase stays on the flat fill when only its own
  glyphs break the ring" (story, after a derivation on the development
  set).** Would write `src/mangatl/clean/mask.py`,
  `src/mangatl/clean/inpaint.py`, `tests/core/test_clean_mask.py`,
  `tests/core/test_clean_inpaint.py`. The evidence is E-2's chain: ruby, or
  a glyph the ring clause refused, pokes out of the mask and its pixels
  send the whole component to the model. CR-1 treats the ring; the other
  end is taking those glyphs into the mask. No number is proposed; every
  one would be derived on the development set. It needs Q-4 answered first.
  **It does not cover p105 `t0`.** That dot's ring is art (295 ink pixels
  in it), not paper broken by the balloon's own glyphs, so a flat fill is
  not available there. FU-1's aim and its derivation are unchanged by that
  row, but the derivation must count p105 `t0` as an H-6 region the rule
  leaves, and may not report "the H-6 regions" as its denominator without
  it.
- **FU-2 - "Text a pixel or two outside a region's mask: a last dot, a
  closing bracket, the tail of a column" (spike).** Would write one audit
  file under `docs/wiki/audits/`, its name given when the spike is filed.
  This is MT-166's open Q-9 with counts now: 4 matched development regions
  in 3 balloons, the tails of p105 `t0` and `t1`, and on the live run one
  8 px ruby fragment on p012.
- **FU-3 - "The bench reports residual ink per erased stored region,
  matched or not" (spike on the development set, then a story).** Would
  write `src/mangatl/bench/residual.py`, `src/mangatl/bench/s2.py`,
  `tests/core/test_bench_residual.py`, `tests/core/test_bench_s2.py`.
  p020's stored polygon reads 0.0507, five times the limit, and nothing
  reads it. Not proposed as a measure here: it was not run on the
  development set's 27 spurious regions, and it would still miss the う.
- **For MT-187, no new story:** p016 `r1` at 18 and p020 `r0` at 17 are
  sizes the leftover ink does not explain.

### Questions for the user

- **Q-4 - Does the review of 2026-12-08 reopen the decline of 2026-11-25
  (inpainter strokes inside an erased balloon)?** Three of the four named
  balloons are that cause. (a) Yes: FU-1 is cut, starting with a derivation
  on the development set. (b) No: p012, p016 and p018 stay as they are.
  **Recommended: (a).** The user named them as defects, and on p012 the
  mark also costs the English its size.
- **Q-5 - Is p020's scream lettering text to translate, or art to leave?**
  The benchmark truth marks no region there. The pipeline found a region
  over the four あ, OCR read `おおおお`, the line was set as "BEEP BEEP
  BEEP BEEP", the あ's were erased and the う was not. (a) Text: the truth
  gains a region and the missing う is a detector miss (H-1), outside
  EPIC-13. (b) Art: the defect is that the balloon was touched at all, and
  the question becomes why the region was not left as art. **No
  recommendation:** it is a product decision, and the translation itself is
  outside this story.
- **Q-3 (open from planning) - Does EPIC-13 stay open for these
  follow-ups?** Unchanged; the audit adds that no follow-up here has a
  measured rule behind it yet.

## Evidence

Not settled. A story that uses a number below verifies it first.

### E-1 The inputs and the controls (DV-1 to DV-5, DV-7)

- **Claim:** the copies are the live run's bytes, the code is the live
  run's, and each script reproduces the thing it stands in for.
- **Inputs and results:** sha256 of `project.db`
  `be1ba07a...9a50aa` and of the truth `2792f99e...377c81`, equal on the
  originals (measurer, before and after) and on the copies (measurer, and
  the writer again at the end); eight page files, each equal to its
  original (measurer). M-1 (every changed pixel lies in the erase mask) and
  M-2 (the script's `grown` components are `_glyphs_touched`'s, pixel for
  pixel) hold on the four pages and on all 46 development pages. DV-2: the
  clean balloon p012 `t0`, picked from its crop at 16:05:13Z before the
  first `left.py` run at 16:05:45Z, reports 0 leftover components and 0
  redrawn px. DV-3: `bake._bake` in the script's process gives the baked
  page byte for byte on all four pages. DV-4: 24 bench lines equal to four
  places, missed lists equal. DV-5: p062 `t0` with its erase put back
  reports 21 of 21 components as whole glyphs left, and 0 untouched.
- **Tool:** `ident.sh`, `left.py`, `interior.py`, `resid.py`; logs
  `out/hashes-*.log`, `out/copy-*.log`, `out/dv2-pick.txt`,
  `out/interior-p0NN.log`, `out/dv4.log`, `out/dv5.log`. The pasted blocks
  are in the story under each DV.
- **How it could be wrong:** the writer did not hash the originals again
  (it was told to read none of them); their hashes are the measurer's.
  DV-2's order rests on two timestamps the measurer wrote. DV-5 shows the
  rule sees *source* ink left; the H-6 rule, which counts ink the cleaner
  drew, has one line of control (4,103 px reported with the erase put
  back, 0 without) and no control on drawn ink.

### E-2 The four balloons (AC-1)

Limits as read at run time: `GLYPH_INK_GREY` 128, `GLYPH_MAX_SIDE_PX` 71,
`GLYPH_RING_PX` 3, `GLYPH_PAPER_GREY` 225, `GLYPH_PAPER_RING_FRACTION`
0.84, `MASK_DILATION_PX` 2, `LEFT_MIN_PX` 6, `FLAT_RING_PX` 4,
`FLAT_MAX_SPREAD` 8. `inM` is how many of a component's left pixels lie
inside the erase mask `M`.

**p012, `t3` + `t4`.** `t3` is matched by `r3`, `t4` by `r4`; nothing is
excluded or missed. One paper `B` of 114,543 px holds both lobes.

| comp | Box | Left px of n | inM | Class (`_glyphs_touched`) | Text? |
|---|---|---|---|---|---|
| 23140 | x480 y1039 9x8 | 8 of 23, part | 6 | ring, paper 0.797 | ruby |
| 23191 | x457 y1040 19x21 | 10 of 153, part | 10 | ring, paper 0.839 | 永, part |
| 23468 | x479 y1050 4x8 | 6 of 13, part | 6 | grown | ruby |
| 23469 | x486 y1051 4x5 | 8 of 8, whole | 3 | not touched, 1.0 px from the union | ruby fragment |
| 23865 | x449 y1065 27x26 | 12 of 313, part | 12 | ring, paper 0.806 | 禄, part |
| 23920 | x479 y1066 8x7 | 11 of 22, part | 11 | grown | ruby |
| 24007 | x484 y1071 5x6 | 8 of 11, part | 6 | ring, paper 0.787 | ruby |

63 leftover px in 7 components, 54 of them inside `M`; one component is
"whole" by the rule (8 px). **Redrawn: 205 px.** No whole glyph is left to
the eye: what the crop shows is one smear. The H-6 rule on `t3`: 5 blobs,
231 px, 42 kept and 189 redrawn; on `t4`: 0. The mask component over `t3`
(box 404,1025 85x227): ring 2,643 px, spread 255, **model**; 9 ring pixels
at or under 128 and 17 under 225. "Text?" for the small components is the
writer's reading of position on the zoom crop, not of legible shape.

**p016, `t0` + `t1`.** `t0` is matched by `r1`. `t1` is missed by the
matching, though stored `r2` (merged from two raw regions) lies over it,
was erased and was set ("120 beds..."); nothing of `t1`'s Japanese is left.
`r0` is excluded as art and is a sign elsewhere on the page. One `B` of
60,119 px. The leftover rule reports one component, comp 42329, 43 px,
`not touched`, 9.1 px from the union: it is panel art crossing `t1`'s
polygon and **not text**. **Redrawn: 63 px.** The H-6 rule on `t0`: 2
blobs, 51 px, 4 kept and 47 redrawn. The mask component over `t0`: ring
1,928 px, spread 193, **model**; 2 ring pixels at or under 128, 4 under
225. On this balloon the Contract's leftover rule alone reports no text
left; the marks are almost wholly drawn ink (amendment A-4).

**p018, `t6` + `t7`.** `t7` is matched by `r8`, `t6` by `r6`. `r7` is
excluded as `art` (confidence 0.206, OCR `ッ`), erased and put back: a
small region between the lobes over the drawn hand. One `B` of 117,570 px.

| comp | Box | Left px of n | inM | Class | Text? |
|---|---|---|---|---|---|
| 29726 | x176 y1298 390x702 | 62 of 62, whole | 0 | excluded (art, `r7`, erased, put back) | not text: the hand |
| 34882 | x254 y1649 20x32 | 54 of 279, part | 53 | ring, paper 0.719 | 験, right half |
| 34908 | x241 y1650 14x31 | 34 of 273, part | 33 | ring, paper 0.739 | 験, left half |

150 leftover px; 88 of them are 験's, 86 inside `M`. Comp 29726 is the one
figure that exists on the composed page by design. **Redrawn: 43 px.** The
H-6 rule on `t7`: 1 blob, 101 px, 66 kept and 35 redrawn; on `t6`: 0. The
mask component over `t7`: ring 4,537 px, spread 165, **model**; 2 ring
pixels at or under 128, 8 under 225. H-5 is not the cause: the excluded
region puts back art only.

**p020, stored `r0`.** No truth region lies on the balloon. `r0` (x1128 to
1289, y888 to 1411, confidence 0.578, OCR `おおおお`) is spurious by the
matching, is not excluded, and was erased. The page's other scream balloon
and the balloon at its top have no stored region. The balloon's area is
`B` united with a hand polygon over the う (amendment A-2), 81,566 px.

| comp | Left px | inM | Class | What it is |
|---|---|---|---|---|
| 423 (box 1238x1354, the outline and art) | 10,416 of 29,071 in the area | 1,431 | size, joined to the outline | Its part inside the hand polygon is the う: 9,013 px, 9,006 left, 0 in the union, 30 in `M` |
| 4394 (x1279 y965 21x49) | 527 of 576, whole | 330 | ring, paper 0.789 | the dakuten of the first あ |
| 5202 (x1170 y1045 97x122) | 22 of 4,288, part | 22 | size, inside the balloon | an あ, erased but for 22 px |
| 3064 (x1128 y837 18x14) | 106 of 106, whole | 0 | not touched, 60.2 px | a piece at the う's left end |
| 1441, 1494, 2363, 2404, 3563 | 7, 6, 9, 7, 7 | 0, 0, 0, 0, 3 | not touched | specks around the う |

11,107 leftover px in 9 components. **Redrawn: 931 px.** The other 1,410
left pixels of comp 423 inside the area were not broken down. The H-6 rule
inside `r0`'s polygon: 14 blobs, 2,569 px, 1,680 kept; the crop shows them
as the dakuten and as stroke ends at the polygon's left edge.

- **Tool:** `left.py`, `h6.py`, `flat.py`; logs `out/left-live-*.log`,
  `out/h6-live-*.log`, `out/flat-live-*.log`.
- **The chain the evidence shows for the three H-6 balloons.** (1) Glyphs
  at the column's edge were not grown into the mask: the ruby on p012
  (ring clause at 0.787 to 0.839 against 0.84, and one fragment not
  touched) and both halves of 験 on p018 (0.719 and 0.739). (2) The mask
  there is the raw union's dilation, which cuts those glyphs: on the
  `flat-*` crops the ring's ink pixels sit on the ruby's right edge (p012,
  p016) and at 験's foot (p018). (3) `_fill_if_flat`'s verdict, repeated on
  the source, is `model` for all three, and `flat` for the clean control.
  (4) The stored page has a mark inside the mask. Steps 1 to 3 are
  measured. That the model path is *why* the mark is there is an
  inference: the model was not run, and on the development set 144 of 325
  mask components take the model path and 25 region-component pairs
  have a blob.
- **How it could be wrong:** `flat.py` is a line-for-line copy of
  `_fill_if_flat`, not a call to it; if the copy drifts from the module the
  path is wrong. The measuring report gives the う as "10,525 left px of
  comp 423" and "x1105-1335"; the log has 10,416 and x1105 to 1321, and the
  log's figures are used here. The hand polygon on p020 was drawn by the
  measurer from a grid crop after a first one took in the outline; a
  different polygon moves the う's count by its edge pixels. p016's and
  p018's rows for the ruby's or 験's ring pixels were read by the writer
  from the red marks on the crops, not printed by a script.

### E-3 Interiors and sizes (AC-2)

- **Claim:** the table under "The squeeze".
- **Inputs:** the four pages' stored cleaned pages and stored regions, the
  review lines, faces `Shantell Sans` with no fallback. Settings: (a) as
  baked; (b) leftover source ink painted 255 inside `B`; (b+) as (b) plus
  the redrawn pixels (amendment A-3); (c), (c+) the same, unsplit.

| Region | (a) interior / part px, size | (b) | (b+) | unsplit (c) / (c+) |
|---|---|---|---|---|
| p012 `r3` | 64,943 / 37,671, 14 overflowed | 64,952 / 37,680, 14 overflowed | 66,660 / 39,388, **19** | 14 / 14, both overflowed |
| p012 `r4` | 77,625 / 53,475, 27 | same | same | 14 / 14, overflowed |
| p016 `r1` | 60,119 / 30,576, 18 | same | same | 17 / 17 |
| p016 `r2` | 60,119 / 29,543, 31 | same | same | 17 / 17 |
| p018 `r8` | 117,726 / 70,032, 31 | same | same | 14 / 14, overflowed |
| p018 `r6` | 50,606 / 50,606 (not split), 21 | same | same | 21 / 21 |
| p020 `r0` | 105,771 (not split), 17 | 127,779, 16 | 127,902, 16 | 16 / 16 |

  In every row the script's ring equals `bubble_interior`'s return, and
  DV-3 holds on every page. Painted pixels: p012 1,431 and 1,660; p016 0
  and 290; p018 1,060 and 1,081; p020 18,770 and 19,203.
- **Tool:** `interior.py`; `out/interior-p0NN.log`.
- **How it could be wrong:** p012's verdict rests on (b+), a setting added
  during the measuring because (b) could not paint drawn ink. It was added
  for a reason shown on p012 and p016 themselves, which the Contract allows
  only for reasons shown on the development set or the control balloon;
  the Contract's own setting says `neither`. Both are reported so the
  reader can take either. The area grows by 2.6 % while the size goes from
  14 to 19, so the result turns on where the star's rays stop, not on
  area. p020's figures depend on the hand polygon: the first one opened the
  outline and gave a star at 29, and that run was discarded.

### E-4 The bench's counts (AC-3)

| Region | Bench | Script | Polygon px | Ink-like px | Leftover px inside / outside | Of the inside: luma / contrast / both | Redrawn inside, both tests |
|---|---|---|---|---|---|---|---|
| p012 `t3` | 0.0259 | 0.0259 | 11,436 | 296 | 42 / 21 | 42 / 42 / 42 | 194 |
| p012 `t4` | 0.0000 | 0.0000 | 15,380 | 0 | 0 / 63 | 0 | 0 |
| p016 `t0` | 0.0140 | 0.0140 | 6,517 | 91 | 0 / 43 | 0 | 60 |
| p016 `t1` | missed, no line | (0.0033) | 14,396 | 47 | 43 / 0, art | 43 / 43 / 43 | 0 |
| p018 `t6` | 0.0000 | 0.0000 | 11,598 | 0 | 0 / 150 | 0 | 0 |
| p018 `t7` | 0.0050 | 0.0050 | 39,882 | 200 | 131 / 19 | 131 / 129 / 129 | 43 |
| p020, stored `r0` | no line | (0.0507) | 52,533 | 2,664 | 1,690 / 9,417 | 1,690 / 1,462 / 1,462 | 857 of 915 |

- **Inputs:** the stored cleaned pages; on p016 and p018 the figures on the
  composed page are the same. The bench's lines are read from
  `D:/bench/review/epic13-live/bench.txt`; the bench was not run again.
- **Tool:** `resid.py`; `out/resid-p0NN.log`, `out/dv4.log`.
- **How it could be wrong:** "inside / outside" is by the leftover rule,
  which sees source ink only; the redrawn column is separate and the two
  do not sum to the ink-like count (p012 `t3`: 42 + 194 = 236 of 296).
  The other 60 were not attributed.

### E-5 The development set, row by row (AC-4)

The run: `mangatl-run --no-translate`, exit 0; the bench, exit 0: `recall
96.0%  matched 243 / ground truth 253`, `spurious 27`, `residual ink worst
0.5306 / max 0.0100`, S5 `no priced calls`. 60 of 253 truth regions have a
leftover component, and 21 have an H-6 blob. "Text?" is the writer's
judgement from the contact sheets and zooms; the measurer's judgement was
the same on every row but one. **p105 `t0`'s H-6 blob was called art by
the measurer, and by the writer at first, from the contact sheet.** The
diff review of 2026-12-08 found it in `left-dev-all.log` (comp 3891,
`grown`, 215 of 227 left, all inside `M`). The writer then opened
`h6-dev-p105-t0.png` at full size: it is an ellipsis dot, left whole. The
same review found p066 `t6`'s H-6 row in no list; it is below, not text.

*Rows with text left:*

| Region | Matched | Class | What is left | Crop |
|---|---|---|---|---|
| p062 `t2` | missed | not touched | a chapter title on art, whole (17,132 px) | `sheet-00` |
| p087 `t2` | missed | not touched | three strokes in a small balloon, whole (63 px) | `zoomdev-p087-860-1140` |
| p096 `t1` | missed | not touched | the same, whole (33 px) | `zoomdev-p096-600-1260` |
| p105 `t0` | missed | not touched | あなたは and the two dots on paper are erased. Of the four dots on art, three are not touched: 228, 225 and 224 px, whole, 20, 24 and 70 px from the union | `sheet-09`, `h6-dev-p105-t0` |
| p105 `t1` | missed | not touched | the column is erased; its "......?" is left | `sheet-09`, `zoomdev-p105-190-1160` |
| p063 `t10` | `r10` | not touched, 1.0 px | the last dot of an ellipsis, 10 px | `sheet-00`, `sheet6-00` |
| p066 `t5`, `t6` | `r6`, `r7` | not touched, 4.0 px | one dot beside the column, 17 px (one balloon, two rows) | `zoomdev-p066-680-1395` |
| p081 `t1` | `r1` | not touched, 2.0 px | the closing bracket of "(利尿剤)", 77 px | `sheet-03`, `sheet6-01` |
| p062 `t1` | `r1` | H-6, 24 px | a mark at ご's dakuten | `sheet6-00` |
| p063 `t10` | `r10` | H-6, 14 px | a blob at the dot | `sheet6-00` |
| p075 `t2` | `r2` | H-6, 159 px | two vertical strokes (MT-159's case) | `sheet6-01` |
| p075 `t3` | `r3` | H-6, 68 px | a vertical stroke (MT-159's case) | `sheet6-01` |
| p081 `t1` | `r1` | H-6, 8 px | an arc of the bracket | `sheet6-01` |
| p084 `t0` | `r0` | H-6, 132 px | two dark specks, at 本 and か | `sheet6-01` |
| p090 `t4` | `r4` | H-6, 7 px | a mark at が's dakuten | `sheet6-02`, `cr1-p090-M6` |
| p101 `t3` | `r3` | H-6, 6 px (leftover rule: ring, 24 px, all in `M`) | a bar where を's lower stroke was | `sheet6-02` |
| p104 `t4` | `r5` | H-6, 6 px | the first ellipsis dot | `sheet6-03` |
| p105 `t0` | missed | H-6, blob 692 px (469 kept, 223 redrawn); leftover rule: comp 3891, `grown`, 215 of 227 left, whole, all in `M` | the second of the four dots on art (the fourth dot of the column): a mask component lies over it and the stored page still shows the dot in its white ring. Model path (ring spread 255, 295 ink px in the ring) | `h6-dev-p105-t0` (full size) |

Three more single specks of 6 to 8 px, not legible, lie inside the mask
and are reported by the leftover rule (class `ring`) and not by the H-6
rule: p078 `t2`, p079 `t1`, p082 `t2` (`zoomdev-p078-950-560`,
`-p079-240-795`, `-p082-1210-1325`).

*Rows judged not text* (43 of the 60 leftover rows, and 11 of the 21 H-6
rows: p061 `t0`, p063 `t5`, p066 `t6`, p075 `t0`, p075 `t7`, p088 `t0`,
p091 `t3`, p091 `t4`, p098 `t2`, p104 `t1`, p107 `t2`). **p066 `t6`'s H-6
row** is one blob of 7 px, all kept, at x551 y1344, part of comp 31228
(`size`, joined to the outline): on `h6-dev-p066-t6.png` at full size it is
the balloon's outline where the mask's top corner meets it, and the balloon
is otherwise clean. Not text. By kind: balloon outline or a panel frame
the polygon crosses (p063 `t5`, p066 `t6`'s blob,
p066 `t7`, p067 `t1`, p075 `t0`, p075 `t7`, p077 `t0`, p078 `t4`, p091
`t1`, p091 `t3`, p093 `t3`, p094 `t1`, p094 `t5`, p095 `t0`, p095 `t2`,
p095 `t5`, p098 `t2`, p100 `t1`, p104 `t1`, p104 `t4`'s three leftover
components, p107 `t2`); art inside the balloon's paper or under the
polygon (p063 `t2`, p064 `t0`, p065 `t1`, p072 `t0`, p075 `t8`, p089 `t5`,
p089 `t6`, p091 `t4`, p091 `t5`, p091 `t6`, p092 `t6`, p092 `t7`, p094
`t3`, p097 `t2`, p098 `t0`, p098 `t1`, p099 `t3`, p103 `t0`, p103 `t2`,
p104 `t3`); tone (p061 `t0`, p088 `t0`: no dark glyph left, the column
repainted as texture). Three rows hold Japanese lettering that is **not
the region's text and has no truth region**: a sound effect beside p089
`t3` and p098 `t3`, and handwriting on a drawn note beside p104 `t2`. They
are counted not text because the truth does not mark them; it is the same
shape as p020.

- **Tool:** `left.py dev`, `h6.py dev`, `flat.py dev`; `out/left-dev-all.log`
  (every row with its components, classes and crop path), `out/h6-dev.log`,
  `out/flat-dev.log`, `out/sheets.log`, `out/sheets6.log`.
- **How it could be wrong:** the judgement was made on contact sheets at
  0.3 to 2 times scale, six regions each, and on 8 zooms; only p105 `t0`
  and p066 `t6` were opened as full-size per-region crops. A speck of
  text inside a row called "outline" at that scale would be missed, and
  one whole dot was: p105 `t0`, caught by the diff review from the log and
  not by either reader of the sheet. The other rows called outline or art
  were not re-opened at full size after that, so the same error may stand
  in one of them. The
  rule takes each truth region as its own balloon with `B` the paper
  around it, so art inside a leaked or wide `B` is listed, and lettering
  no truth region covers is never a row of its own. 193 regions have no
  leftover component by the rule and were not looked at.

### E-6 `ink_fraction` on the development regions with text left (PO-2)

| Region | `ink_fraction` | Flagged at 0.0100 |
|---|---|---|
| p075 `t2` | 0.0826 | yes |
| p075 `t3` | 0.0418 | yes |
| p062 `t1` | 0.0059 | no |
| p104 `t4` | 0.0054 | no |
| p090 `t4` | 0.0016 | no |
| p063 `t10` | 0.0013 | no |
| p084 `t0` | 0.0011 | no |
| p081 `t1` | 0.0006 | no |
| p101 `t3` | 0.0002 | no |
| p105 `t0` | none: the matching missed the region | not measured |

Over the limit on this run: p061 `t0` 0.5306, p088 `t0` 0.1000, p075 `t2`
0.0826, p075 `t3` 0.0418, p075 `t0` 0.0202. Source: `bench-dev.txt`,
`out/cand-measure.log`. p066 `t5` reads 0 and `t6` 0.0002.

### E-7 The candidates (AC-5)

**CR-1.** Stated in `candidate.py`'s header before it was measured. Its
shape came from the live balloons ("the three H-6 balloons' components went
to the model on 2 to 9 ink pixels of ring", the header says). Its number
did not: of 159 development components on the model path, 7 have a ring
whose paper part is flat (spread at most 8), at shares of the ring under
225 of 0.0003, 0.0008, 0.0008, 0.0014, 0.0071, 0.0173 and 0.0236; `F =
0.03` is the first round figure over the largest. The flatness of the
paper part is the binding condition, not `F`.

- At `F = 0.03`: 7 components switch (p066 comp 7, p067 comps 3 and 4,
  p074 comp 1, p083 comp 2, p084 comp 7, p090 comp 6), all text by the
  rule (at least half their pixels in a truth polygon). Non-text: 0.
- H-6 blob px, shipped to CR-1, with the flat fills applied to the stored
  page in the script's process and the H-6 rule run again: p090 `t4` 7 to
  0; p066 `t6` 7 to 7; p084 `t0` 132 to 132 (its blobs are in other
  components). So "fixes 1" is a measurement, of that region only.
- The four balloons, a prediction from the ring: p012 `t3` paper spread
  13, p016 `t0` 28, p018 `t7` 29: all stay on the model path.
- **How it could be wrong:** "0 non-text" is 0 of 7; it says little about
  a looser rule. The stored page keeps the model's output for every other
  component, and in the real cleaner a switched component would change
  what the model sees later on the page. Two of the seven crops were
  opened (`cr1-p067-M4`, `cr1-p090-M6`).

**CM-1.** The count of ink-like pixels per matched truth region. On 243
matched development regions: 205 read 0 and 38 read more. The top of the
list: p061 `t0` 17,874 (tone), p088 `t0` 4,215 (tone), p062 `t1` 426,
p063 `t5` 275 (frame), p104 `t4` 199, p075 `t2` 189, p084 `t0` 149, p094
`t5` 145 (outline), p091 `t3` 133 (outline). The text remnants: p101 `t3`
12, p090 `t4` 15, p063 `t10` 18, p081 `t1` 19, p075 `t3` 84, p084 `t0`
149, p075 `t2` 189, p104 `t4` 199, p062 `t1` 426.

- `L = 276`: flags p061 `t0`, p088 `t0`, p062 `t1` on the development set;
  on the live run p012 `t3` (296) only.
- `L = 12`: flags 24 development regions; on the live run p012 `t3`, p016
  `t0` (91) and p018 `t7` (200).
- With DV-5's region put back it reads 4,360 (over either limit) and 0
  untouched.
- **How it could be wrong:** the measurer derived 276 as one over "the
  largest value judged not text", taking that to be p063 `t5`'s 275. But
  p062 `t1` reads 426 with a 24 px remnant, and p104 `t4` reads 199 with a
  6 px one: most of those counts are outline the polygon crosses, so the
  figure a text remnant "reads" is not the remnant's. That weakens both
  limits and is part of why no measure is proposed.

## What would have to be true for this to be wrong

- That the mark on p012, p016 and p018 is the model path's output. It is
  inside the mask, it is where the scan was paper, and the flat fill would
  have painted one grey; but the inpainter was not run, and a defect in the
  flat path or in the composite would look the same on the stored page.
- That `flat.py` repeats `_fill_if_flat` faithfully.
- That the confirmed benchmark truth is right to mark no region on p020's
  scream. If it should have one, p020 is a missed region and B-1 is the
  bench's reason.
- That the development set's lettering is like the benchmark chapter's.
  It has no hand-lettered scream through an outline, and no mark beside
  ruby in an otherwise clean balloon on paper. Its four largest remnants
  (p105 `t0`, p075 `t2` and `t3`, p084 `t0`) are a dot on art, two
  strokes in small balloons and two specks.
- That the measurer's and the writer's "text or not" agree with the
  user's. Both read the same sheets.
- That the faces resolved on this machine are the ones the live run baked
  with. DV-3's byte equality says so for the four pages.

## What was not checked

- **The inpainter on a benchmark page.** Not allowed by the Contract. So
  "why a glyph-like mark" is `cause not known`, and the step from "model
  path" to "mark" is inferred.
- **Whether ruby is the common factor on the development set.** How many
  development components on the model path have a cut glyph in the ring,
  and how many of those leave a blob, was not counted. FU-1 rests on three
  live balloons and one chain.
- **Any second candidate rule.** A looser paper spread, a ring clause
  that takes ruby with its base glyph, a reach past the mask: none was
  stated or measured. One measuring dispatch was the time box.
- **A candidate measure on erased stored regions** (FU-3), on the composed
  page, or on anything but truth polygons.
- **H-5 and the squeeze on the development set.** A run without
  translation has no region excluded as art and no English. A translated
  run would carry both, and it is a paid run.
- **What sets p016 `r1` at 18 and p020 `r0` at 17.** MT-187.
- **The five other live regions over the limit and the other missed truth
  regions.** Out of scope; no page outside the four was opened.
- **The translation of p020 `r0`.** The stored line is `おおおお` to "BEEP
  BEEP BEEP BEEP". Read, reported in Q-5, and not looked into.
- **The 193 development regions with no leftover component**, and whether
  DV-5's region is the first matched `bubble` region in page order: the
  script says so, and the writer did not re-derive it.
- **Crops not opened by the writer:** the four `overview-*`, the
  per-region `dev-p*-t*.png` and `h6-dev-*.png` files other than through
  their contact sheets, five of the seven `cr1-*` crops, `flat-p012-t0`,
  `left-live-p012-t0`, and the zooms `zoomdev-p063-*`, `-p075-`, `-p081-`,
  `-p084-`, `-p088-`, `-p101-`. Nothing above rests on one of them alone.
- **The originals' hashes, by the writer.** See E-1.

### Crops opened

All under `D:/bench/review/mt186/crops/`. Live: `left-live-p012-t3t4`,
`zoom-p012-t3-top`, `h6-live-p012-t3`, `flat-p012-t3`,
`interior-p012-t3t4`; `left-live-p016-t0t1`, `zoom-p016-t0-top`,
`flat-p016-t0`, `h6-live-p016-t0`, `interior-p016-t0t1`;
`left-live-p018-t6t7`, `zoom-p018-t7-bottom`, `flat-p018-t7`,
`h6-live-p018-t7`, `interior-p018-t6t7`; `left-live-p020-r0`,
`interior-p020-r0`, `h6-live-p020-r0`, `grid-p020-top`;
`dv2-pick-p012-t0-plain`. Development: `dv5-p062-t0-putback`,
`dv5-p062-t0-untouched`, `sheet-00` to `sheet-09`, `sheet6-00` to
`sheet6-03`, `zoomdev-p061-640-100`, `-p066-680-1395`, `-p078-950-560`,
`-p079-240-795`, `-p082-1210-1325`, `-p087-860-1140`, `-p096-600-1260`,
`-p105-190-1160`, `dev-p061-t2-plain`, `dev-p088-t0-plain`,
`cr1-p067-M4`, `cr1-p090-M6`; and, after the diff review,
`h6-dev-p105-t0` and `h6-dev-p066-t6` at full size.

## Amendments the measuring made to the Contract's measures

Each was made in place with a reason, as C-1 allows; the classes and
settings the Contract defines are still printed as written.

- **A-1.** Each leftover component also reports `inM`. On p012 four of
  seven leftover components are class `ring`, yet 54 of 63 left pixels are
  inside the mask through the union's dilation. C-6's "classes 2 to 4 are
  outside the erase mask" does not hold component by component.
- **A-2.** On p020 the hand polygon is united with `B`, not put in its
  place: `B` does not leak there, but the う is one component with the
  outline and `B` carves it out.
- **A-3.** Settings (b+) and (c+), which also paint redrawn pixels.
- **A-4.** The H-6 rule (`h6.py`): a blob of at least `LEFT_MIN_PX` in
  mask, polygon and stored ink, split into kept and redrawn.
- **A-5.** `flat.py`, the flat-or-model verdict repeated on the source.

A-2 and A-3 were made for reasons shown on the four balloons. C-0's limit
on amending is about *numbers* in C-6 and neither changes one; they are
flagged here all the same, because AC-2's one positive verdict rests on
A-3.

## Spike code

All of it is in `D:/bench/review/mt186/`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. A later story may take the methods restated here and must
re-derive every count and write its own tests first.

- **`left.py` (leftover rule).** Ink components are the 8-connected
  components of `source_grey <= 128`. A balloon's area is the union of its
  truth polygons with `B`, the filled 4-connected light (`>= 200`)
  component holding most of the polygons, unless it touches the page
  border or exceeds a quarter of the page. A component with a pixel in the
  area is a leftover when at least 6 of its pixels there are `<= 128` on
  the cleaned page, and whole when at least 0.9 of them are. Class, first
  that applies: excluded, not touched (no pixel in the union of the erased
  regions' masks), size, ring, grown, by `clean.mask`'s limits. Redrawn:
  mask and area pixels with source above 128 and cleaned at or under 128.
- **`h6.py`.** 8-connected blobs, at least 6 px, of erase mask and truth
  polygon and stored cleaned `<= 128`.
- **`flat.py`.** For each mask component meeting the polygon: the ring of
  `FLAT_RING_PX` around it outside the whole mask, its spread on the
  source, flat when at most `FLAT_MAX_SPREAD`.
- **`interior.py`.** `bake._set_blocks` on the stored cleaned page and on
  painted copies; the rule found by repeating `bubble_interior`'s
  branches; `bake._bake` in memory for DV-3.
- **`resid.py`.** `ink_fraction`, `local_contrast` and
  `bench.matching` on a truth polygon; DV-4 against the kept bench output.
- **`candidate.py`.** CR-1 and CM-1 as E-7 states them.
- `ident.sh` (hashes, copies), `common.py`, `crop.py`, `zoom.py`,
  `grid.py`, `overview.py`, `sheet.py`, `sheet6.py`, `lpx.py`,
  `pagerows.py`, `run.sh`.

## Stories filed

None. The three follow-ups under "Decided" are proposals; each is the
user's to accept, and none is filed without the user.
