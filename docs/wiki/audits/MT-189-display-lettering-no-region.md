# Hand-brushed lettering in a balloon that no region reaches: where the detector loses it, whether a setting finds it, and what the cleaner does when a region is supplied - MT-189

Spike MT-189 (EPIC-13). Written on 2026-12-24 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override
seen), **the writer**. The writer did not plan and did not measure. It
worked from two other pieces of work. What each was given is in
`D:\bench\review\mt189\prompts\`.

- **The planner**, a `lead-po` (planned `fable`, resolved Fable 5.2 by
  its own record in the story). It wrote the Contract and **fixed the
  grid of twelve settings with no output of the detector in view**
  (Contract C-0: "Computed nothing").
- **The measurer, M**, a `feature-developer` (planned `opus`; its report
  says it resolved to `claude-opus-5-6`). It drew the marks, made every
  run and wrote `D:\bench\review\mt189\measuring-report.md`.
  `prompts\M.txt` told it: "Add no setting, change no value, judge no
  result", and "Numbers, not a verdict beyond the verdict rule's output
  string".
- **The writer** was told (`prompts\writer.txt`) to look at every
  picture before writing a verdict, to recount from the logs, and to
  print the verdict rule's string as it came out with what it does not
  say beside it.

Every log named below is in `D:\bench\review\mt189\out\`. Every figure
was read by the writer from the log named beside it, not from the
report. A sum the writer made itself says so. `clean.log` and the two
`run-*.log` hold bytes `grep` takes for binary; read them with
`grep -a`.

**Four things a reader should have before any number.**

1. **The pages.** Five pages of *Give My Regards to Black Jack* (SHUHO
   SATO), from the author's own free distribution,
   `https://densho810.com/free/` (`002bj`, `003bj`, `004bj.zip`). The
   orchestrator found them; the user approved them on 2026-12-24 ("Yes,
   use all five and start MT-189") and with them the reading that every
   cry and yawn on them is text to translate. **One series, one artist,
   seven balloons picked because they hold this kind of lettering.**
   They say nothing about how often it occurs. Those words stand beside
   every figure about S1 to S7.
2. **The marks are one eye's, and the marker is the measurer.** They
   were frozen at 22:50:11, before any detector ran on these pages at
   23:07:11 (`freeze-marks.txt`, `times.log`). M had read the Contract,
   which states the expectation that the box head is where the lettering
   is lost. The writer looked at all seven and agrees with all seven.
3. **Every setting but the shipped one is outside what EPIC-13 may
   build without the user's say.** The grid is arithmetic in a scratch
   script. Nothing was built and nothing was changed.
4. **Every figure about an added region is from a region drawn from the
   marks, not a detector's.** No detector made it. It shows what the
   shipped cleaner does when it is handed a region over such lettering.

**Names.**

- *S1 to S7* are the seven balloons (table in E-2). *The marks* are the
  polygons M drew over their lettering; a balloon's *letter ink* is the
  ink inside them. *Ink* is a source pixel of grey 128 or under.
- *Reached* is the share of a balloon's letter ink inside the stored
  regions' masks: `reached` at 0.90 or more, `not reached` under 0.10,
  `in part` between. `borderline` is added within 0.05 of either turn.
- *The stages* are the places a pixel of lettering is lost, tested in
  this order: **S-a** no accepted box over it; **S-b** a box, and the
  probability under it is below the threshold; **S-c** its piece is under
  the 21 px floor; **S-d** it passed all three and is still not covered.
  **A pixel is counted at the first test it fails.** S-a does not say
  the later tests would have passed.
- *The box head* gives each of 64,512 candidate boxes a confidence. A box
  at 0.40 or more is *accepted*. *The mask head* (`seg`) gives every pixel
  a probability; 0.50 or more is text. A region exists only where both
  agree (`src/mangatl/detect/postprocess.py`, `regions_from_detection`).
- *The grid* is twelve settings of those two numbers, G-0 to G-11
  (table in E-4). G-0 is the shipped one. G-5 and G-11 remove the boxes
  altogether.
- *Today's clean* is the page as the shipped pipeline cleaned it. *The
  added region* is a balloon's marks filled and grown 6 px, the way the
  detector grows a raw piece. *The zone* is the box of the marks grown
  32 px.
- *p020* is the benchmark page whose scream the user named on
  2026-12-08. *R020* is the rectangle the Contract fixed over its う:
  columns 1105 to 1321, rows 588 to 887.

## Scope

- **What:** on seven balloons of hand-brushed lettering, at which stage
  the shipped detector loses the lettering; whether any of twelve fixed
  settings reaches it and what each takes elsewhere; what the shipped
  cleaner does with a region supplied over it; and one detector pass on
  p020. Nothing is built. No source, test, constant, packaged model or
  truth document changes.
- **On what:** `D:\bench\mt189-pages-run\`, a copy of the five pages
  (sha256 as `D:\bench\review\mt189\pages.sha256`, five `OK` in the
  originals and the copy, before and after: `dv1-before.log`,
  `dv1-after.log`); and `D:\bench\blackjack-v1-ep02-03-mt189\`, a
  byte-for-byte copy of the 46 development pages ("equal 46, different
  0", both logs). Both were run fresh with `--no-translate`
  (`times.log`). The development truth document has sha256
  `de46544a7a09cf57e1f86b9270fe27d9ebfcc2ec63057316ba4eaebe64baa1ae`,
  the original and the copy, before the first run and after the last
  (both logs); the writer's own `sha256sum` at 23:29 prints it again for
  both, and five `OK` twice for the pages.
- **At which commit:** `HEAD` `e4d1009`, `origin/main` `ea52feb`, before
  and after (both logs). `git diff --quiet origin/main HEAD -- src
  packaging tests` exits 0 both times and at the writer's own check.
- **With what:** `packaging/models/comic-text-detector.onnx` and
  `lama_fp32.onnx`, both on `CUDAExecutionProvider` (`stages.log`,
  `clean.log`). `clean/mask.py` and `clean/inpaint.py` as they are at
  that commit, which is after MT-188.
- **The benchmark chapter.** One file of it was read:
  `D:/bench/review/mt186/live/src/p020.jpg`, MT-186's byte copy of
  p020's source scan. The detector alone was run on it once, at the
  shipped setting, as the last run (`times.log` names it in one line;
  `dv1-after.log`, "p020 once": 1). No setting of the grid was computed
  on it. Nobody opened the page as an image in the planning, measuring or
  writing of 2026-12-24. The dispatch that filed this story on 2026-12-08
  had opened MT-186's crop of the live run's p020 (`left-live-p020-r0.png`; the
  story's `## Notes`). No crop or mask of it was
  written; the cleaner, the OCR and the bench were not run on it. No
  number in this story was chosen from it. Nothing else of that chapter
  was opened in any copy, by the measurer's report and by the writer.
- **No paid call.** Both `mangatl-run` lines carry `--no-translate`, and
  `SELECT COUNT(*) FROM llm_call` prints 0 on both projects
  (`dv1-after.log`).
- **Machine time:** 809.2 s over nine timed runs (`times.log`; the
  writer's sum). The Contract expected about 11 minutes and budgeted 30.

## Decided

One series, one artist, seven balloons picked for being of this kind.
That limit stands beside verdicts (1) to (3) wherever they are quoted.

**What the writer would tell the user.** The detector finds three of
the seven balloons, finds one almost whole, and misses three entirely.
No setting of its two thresholds brings any of the three to `reached`
(0.90 of the ink). With the boxes kept, the most any gets is a region
over three quarters of S5 (0.7579, box confidence 0.20 with the mask
threshold at 0.30), and nothing on S2 or S6. Two of them it
half sees: the mask head marks about two thirds of the ink, and the box
head, which has the last word, scores them 0.29 and 0.02 against the
0.40 it needs. The third, a cry that fills the page, neither head sees.
p020's う reads like that third one. When a region is supplied by hand,
the shipped cleaner removes the lettering in all four balloons it was
tried on and leaves the outline whole in one, continuous with a stray
line in one, and broken for about 50 px in one. S4, the one such cry the detector finds by
itself, is cleaned today with part of its outline lost too. So removing
the lettering is not what stands in the way; finding it is. What a clean
costs the outline is a separate matter: one outline of three came back
whole.

### (1) At which stage the detector loses the lettering (AC-6 (1); rests on E-2, E-3)

| | Reached, as shipped | Stage of the ink not reached |
|---|---|---|
| S2, S5, S6 | `not reached`, 0.0000 each | **S-a, all of it: no accepted box.** No candidate box that holds half the ink scores 0.40; the best are 0.0077, 0.2856 and 0.0226 |
| S1 | `in part (borderline)`, 0.8958 | S-a for 3,217 of 3,878 px: the one accepted box stops short of the column tops and the bottom row |
| S3, S4, S7 | `reached`, 0.9686, 0.9898, 0.9923 | not lost |

(`stages-scream.log`.)

**The detector does miss this lettering on these pages, in three
balloons of seven, and it loses it at the box head.** Non-maximum
suppression dropped no box over any of the three, and the area floor
and the column merge never saw them.

**S-a is only the first test failed.** With the boxes removed (G-5),
85,067 of S2's 102,563 px fail the mask threshold as well, 2,688 of
S5's 8,026 and 1,934 of S6's 6,668 (`grid.log`). So for S2 neither head
sees the lettering (mean probability 0.1489). For S5 and S6 the mask
head sees about two thirds (0.6423 and 0.6635 of the ink at 0.50 or
more) and the box head is what refuses them.

**Why the box head scores these three low is not known.** What is
known is where the loss is, and that it is in the scores themselves. A
pattern over seven balloons is a pattern over seven balloons:

- The three found whole are hiragana in a round brush (two yawns; and
  S1, the sung line, in part). Of the four cries that all read オギャアア
  in an angular brush, one is found (S4, 0.7253) and three are not.
- By size the misses are the two smallest and the largest: 6,668,
  8,026 and 102,563 px of ink against 15,335 to 37,221 for the others.
- S4, S5 and S6 are the same word by the same hand on one page. That is
  the nearest thing here to a controlled pair, and it shows only that
  the same lettering can fall on either side of 0.40.

Script, size, the width of the balloon and what lies behind it all
differ between the found and the missed, and seven balloons cannot
separate them. The weights are a third party's
(`comic-text-detector`); what they were trained on was not looked at.

### (2) Whether a region can be made to reach it (AC-6 (2); rests on E-4)

**The verdict rule's string, as it came out** (`grid.log`, last line;
`n0` = 3, `nmax` = 4, `g*` = G-5):

`a setting of the grid reaches 4 of 7 (shipped: 3), with its numbers and what it costs, and adopting it is the user's decision`

**What the string does not say.**

- **The fourth balloon is S1, and it crosses the line by a hair.** S1
  is at 0.8958 as shipped, 156 px short of 0.90 (the writer's
  arithmetic: 33,343 of 37,221 px reached, 33,499 needed). Every
  setting that counts four counts S1.
- **No setting brings S2, S5 or S6 to `reached`.** The best any gets:
  S2 0.1899, S5 0.7585, S6 0.8137, all at G-11, with the boxes removed
  and the mask threshold at 0.30. Lowering the box confidence alone
  moves only S5, to 0.6645 from 0.20 down (G-2 to G-4), and never S2 or
  S6.
- **`g*` is G-5, the boxes removed, and it is the costliest way to
  count four.** It brings S1 to 0.9746. It newly stores 87 regions
  outside every truth region and every mark, 435,913 px (82 on the
  development pages, 5 on the scream pages); `spurious` goes from 27 to
  111 and `matched` from 243 to 242; it loses p077 `t0`, p097 `t1` and
  p104 `t1` and gains p062 `t2` and p064 `t1`. Of its twelve largest new
  regions the writer classes ten `lettering on art` (signs, nameplates,
  drawn sound effects) and two `not lettering` (windows of a building).
  None is lettering in a balloon. The boxes are what keeps sound effects
  on art out, and removing them lets them in.
- **G-6 also counts four, at almost no cost, and gains almost
  nothing.** It lowers the mask threshold to 0.30 and leaves the boxes
  alone. S1 goes to 0.9025, 94 px over the line and still `borderline`.
  It newly stores one region outside truth and marks (730 px, on p070)
  and one on a truth region (2,906 px); `matched` 244, `spurious` 25, no
  truth region lost, p084 `t1` gained. **Its one new region elsewhere
  has no crop and was not classed**: the Contract gives crops to `g*`
  only. It does nothing for S2, S5 or S6.

**The writer's reading, which differs from the string and says so.**
The story asked about lettering no region reaches. Three balloons are
of that kind, and for those three the answer is the rule's other
string: **`only by the box head or other weights`**. The string that
came out is true as counted and describes S1, a balloon the detector
already finds nine tenths of.

The grid's scoring is a scratch scoring and not a pipeline run.

### (3) Whether a region over such lettering is erased with the outline left whole (AC-6 (3); rests on E-5, E-7)

Every line of the right-hand column is from **a region drawn from the
marks, not a detector's**.

| | Found today | Today's clean, to the writer's eye | With the added region, to the writer's eye |
|---|---|---|---|
| S1 | in part | lettering **not gone**: the tops of both columns, the bottom row and a brush tail are left (6,571 px still ink) | lettering gone. No inked outline to judge; the panel border is whole. Art under the two column tops is smeared |
| S2 | no | untouched: the page has no region | lettering gone. **Outline whole**, drawn through at the four places a stroke met it |
| S3 | yes | gone but for one stroke on the outline (566 px). Outline whole | none added |
| S4 | yes | gone but for one thin streak (739 px). **Outline not whole** to the eye: at the lower right its own thin line is gone in three stretches and the thick stripe of the art beside it now closes the balloon. It lost 944 px of other ink (S5 and S6 with their added regions: 429 and 379) and is more than twice their size, so the counts do not rank the regions | none added |
| S5 | no | untouched | lettering gone. Outline continuous, redrawn simpler, with **one stray line** across the lower tip |
| S6 | no | untouched | lettering gone. **Outline broken**: about 50 px at the lower right are not drawn back; a faint line of the art crosses the balloon |
| S7 | yes | gone but for one blob beside the face (319 px). Border whole | none added |

So: lettering gone in 4 of 4 by eye; outline whole in 1 of the 3 that
have one (S2), continuous in 2 (S2, S5), broken in 1 (S6).
These are regions drawn from the marks. The one detector's region over
this word and hand, S4's, cleaned today, also loses part of its outline
to the eye. It loses 944 px of other ink against 429 and 379 for the
added regions on its page, but S4 holds 18,818 px of letter ink against
8,026 and 6,668: per pixel of letter ink that is 5.0 %, 5.3 % and 5.7 %
(the diff review's arithmetic from `clean.log`). The counts do not show a
detector's region costing more, or less, than one drawn from the marks.
An English line would sit on clean paper in all four.

The counts beside these (`clean.log`): with the added region the letter
ink still dark is 347, 402, 132 and 24 px (S1, S2, S5, S6), 905 of
154,478 (the writer's sums), and the other ink of the zone no longer
ink is 920, 505, 429 and 379 px. **A count cannot tell an outline the
model redrew across a cut from a stroke left behind.** The writer saw no
stroke left; where the counted pixels lie was not located. Every mask
piece took the model path and none the flat fill.

MT-192's six balloons are the exact-stroke case and were not measured
again: 14 px of 17,967 left, three outlines short by 6 to 8 px, the
model path in all six
(`docs/wiki/audits/MT-192-lettering-joined-to-an-outline.md`, Decided
(4)). The added region here is a shape with a 6 px margin and it costs
more outline than an exact stroke did, as that audit said it would.

### (4) p020 (AC-6 (4); rests on E-6)

- *Measured on p020.* Today's detector reproduces the live run's `r0`:
  x1128 to 1289, y888 to 1411, `bubble`, confidence 0.578.
- *Measured on p020.* No accepted box meets R020. Of the 1,061
  candidate boxes centred in it the highest scores 0.0009.
- *Measured on p020.* R020 holds 21,415 px of ink, none of it in a box
  or a region: all S-a. 143 of those px are at probability 0.50 or more,
  and 524 at 0.30 or more (the writer's sums over the bands).
- *Measured on p020.* **The stage is S-a, no accepted box.** *Carried over
  from these figures.* Removing the boxes is not expected to help: R020
  also holds the balloon's outline and art, so a share is not read, but
  143 px is 1.6 % of the 9,013 px MT-186 gave the う, even if every one of
  them were the う's. No setting was computed on p020, and a region is
  grown 6 px past the pixels over the threshold, which these figures do
  not show.
- *Carried over from S2.* p020's figures are S2's kind: a box head that scores
  every candidate box centred on it under 0.01 and a mask head that marks little of
  it. No setting of the grid reached S2. The writer expects none would
  reach the う. **No setting was computed on p020**, so this is an
  expectation from another balloon and not a result.
- *Carried over from S2, S5 and S6.* Handed a region over the う, the
  shipped cleaner would probably remove it. Whether p020's spiked
  outline would come back whole is not known: of three outlines here one
  came back whole.
- Nobody opened the page as an image in the planning, measuring or
  writing of 2026-12-24. The dispatch that filed this story on 2026-12-08
  had opened MT-186's crop of the live run's p020 (`left-live-p020-r0.png`; the
  story's `## Notes`). No number in this story was
  chosen from it. The cleaner, the OCR and the bench were not run on it.

**What this means for EPIC-13's "Done when".** *Carried
over.* On these figures no setting of the shipped detector's two
thresholds is expected to meet the line that names p020: none reached
S2, and none was computed on p020. The epic's own
reading says what follows: "If the audit's verdict is that nothing in
reach finds the う, the question comes back to the user". That is Q-1.

### What bears on other work

- **MT-166's Q-9** (ink that continues a column past its region) is
  **narrowed**. Three of the regions it names came out not `reached`,
  and not at one stage: p064 `t1` and p105 `t0` fail the mask threshold
  under an accepted box (S-b, 41 and 8,001 px), and p105 `t1` has a box
  that stops short (S-a, 4,029 px) (`stages-dev.log`). Its fourth, p082
  `t1`, came out `reached`. Whether the cleaned pages still show that
  ink stays unchecked, as Q-9 left it.
- **MT-193.** The four balloons the detector does find hold strokes
  today's clean leaves (S1 6,571 px, S3 566, S4 739, S7 319): fresh
  cases nobody shaped a rule on, one of them (S3) a stroke lying on the
  outline. They are there if that question is reopened. This story
  measured nothing about why each is left.

### Follow-ups proposed (AC-7)

None is filed by this story. Each is the user's to accept. A rule for
the detector that is not a setting of the grid was not measured here.

- **FU-1 - Let the user add a region by hand on the review screen.**
  *The app has no way to do this today:* `Project.write_regions`
  (`src/mangatl/store/project.py`) has one caller,
  `src/mangatl/pipeline/detect_stage.py`, and the canvas
  (`src/mangatl/ui/canvas.py`) selects and excludes regions and draws
  none.
  *Files it would write:* not known until it is designed. At least
  `src/mangatl/ui/canvas.py` and `ui/workspace.py`, the store, the
  stages that would run for one added region, their tests, and design
  notes. It is more than one story.
  *Evidence for:* with a region supplied, the shipped cleaner removed
  the lettering in 4 of 4 (E-5). This is the one route measured here
  that reaches S2 and p020's kind, and it does not depend on the
  detector, so
  it would also give a region to p062 `t2`, p087 `t2` and p096 `t1`, where
  the erase was not tried.
  *Evidence against, and what is not known:* at the stated 6 px margin the
  outline came back whole in one balloon of three (S5 has a stray line, S6
  a gap of about 50 px; Decided (3)), and a looser shape costs
  outline (the same regions grown 12 px more lost 2,320 and 1,740 px of
  other ink where the stated ones lost 429 and 379, E-5), so how
  carefully a user must draw matters and was not measured. Whether the
  OCR reads brushed lettering was not tried. And the brief's section 4
  lists the review screen's editing as the lines only, and says
  "Anything not on this list is not in v1": this is a scope decision
  before it is a story.
- **FU-2 - A spike: does any other detector, or other weights, find S2,
  S5 and S6.** *Files it would write:* one audit under
  `docs/wiki/audits/`; no source. *Evidence:* the box head scores them
  0.0077, 0.2856 and 0.0226, so no threshold brings them to
  `reached`: at a box confidence of 0.20 S5 gets a region over two thirds
  to three quarters of its ink, and S2 and S6 get none (E-2, E-4).
  Nothing here shows that another model would: none was tried. Adopting
  one means a licence decision, every constant of
  `detect/postprocess.py` derived again and the bench re-based, and
  EPIC-13 excludes it.
- **FU-3 - A study of the mask threshold at 0.30 (G-6), or the box
  confidence at 0.20 (G-2), as shipped values.** *Not recommended on
  this evidence.* *Files it would write:* one audit; then
  `src/mangatl/detect/postprocess.py` and its tests if adopted.
  *Evidence:* G-6 matches one more truth region and scores two fewer
  spurious on a scratch scoring; G-2 gains p062 `t2` and two thirds of
  S5 for three more spurious (E-4). Neither finds a missed balloon
  whole. No page was cleaned at any setting, the constant's own table
  gives 22.98 % bleed at 0.30 against 15.85 %, and a balloon reached in
  part is cleaned in part (S1 today).

### Questions for the user

- **Q-1 - No setting of the detector is expected to find p020's う
  (none reached S2, the balloon its figures resemble; none was computed
  on p020). What happens to p020 in EPIC-13's "Done when"?**
  (a) **Recommended:** take p020 out of that line and name it a known
  miss, as p075's three balloons were on 2026-12-07. The line then
  rests on p012, p016 and p018.
  (b) Keep p020 in the line. It then waits on FU-1 or FU-2, and EPIC-13
  stays open until one is built.
- **Q-2 - Should the app let the user add a region by hand (FU-1)?**
  (a) **Recommended:** yes as a direction, planned on its own and not
  inside EPIC-13: put it to `/plan-story` with the designer, and decide
  there whether it is v1. It is the only route measured here that
  reaches lettering the detector does not see.
  (b) Not now. Missed balloons stay as drawn and the user letters them
  in their own editor, which is what the brief says of anything the
  tool does not place.
- **Q-3 - A spike on other detectors or weights (FU-2)?**
  `no recommendation`. It is cheap to try on these five pages and may
  find nothing; adopting what it finds would be a new epic.

Not asked again: the truth region on p020 is still the user's own edit
(the story's Context), and until it is made no bench figure on p020
means anything.

## Evidence

### E-1 The order, the freezes and the controls (AC-1, AC-3, AC-5, AC-8 controls; DV-1, DV-2, DV-3)

The blocks are pasted in the story under `## Deferred verifications`.

| Control | Result | Log |
|---|---|---|
| The marks frozen before any detector ran on a scream page | 22:50:11 against 23:07:11 | `freeze-marks.txt`, `times.log`, `dv1-after.log` |
| The script's regions at G-0 equal the stored regions | 51 of 51 pages, 297 regions compared, 0 pages different | `stages.log` |
| The same comparison can fail | at a mask threshold of 0.999: equal on 1 page, different on 50 | `stages.log` |
| Both answers on the development truth | 246 `reached`, 4 `in part`, 3 `not reached`, of 253; the highest IoU (1.0000), p063 `t0`, is `reached` | `stages-dev.log` |
| The two loosest settings store something new | G-5 93 regions, G-11 116 | `grid.log` |
| G-0 scored by the script against the bench | 243 and 27, and `measure_recall` 243 and 27 | `grid.log` |
| Two cleans with the added regions agree | 0 px differ on v2-p153 and v4-p234; 1 px by 1 level, 194 px from the nearest zone, on v3-p158; every balloon's counts the same | `clean.log` |
| A looser mask loses more other ink | S5 429 to 2,320 px, S6 379 to 1,740 px | `clean.log` |
| Everything frozen before p020 was read | 23:18:30 against 23:18:32; 86 hashes compared, 0 not equal | `freeze-all.txt`, `freeze-after.txt`, `dv1-after.log` |
| p020 named once | 1 line of `times.log` | `dv1-after.log` |

No stop rule was met. The 297 regions are 270 and 27, as the two
pipeline runs print them (`run-dev.log`, `run-scream.log`).

**How it could be wrong.** The one page equal at 0.999 is v4-p234: it has
no accepted box (`stages-scream.log`), so it stores no region at any
mask threshold. The order is shown by times the
measurer's own scripts wrote. The forbidden-path check reads the
scripts' text and cannot show what anyone opened.

### E-2 S1 to S7 as shipped (AC-1)

The marks: `D:\bench\review\mt189\marks\marks.tsv`, sha256
`c035a8d5e1b90e589812e87e2979e1d476b455e2b1ebb4fa9a22278d8dec3dca`, 50
polygons, all `letter` (`freeze-marks.txt`). M drew them from the source
pages alone, having read the Contract and been told what each balloon
holds. Two drafts were corrected before the freeze and nothing after it
(M's report). Each mark is drawn on its balloon in
`marks\overlay-S1.png` to `overlay-S7.png`. No balloon is `not marked`.

| Id | Page | Box of the marks | What it is |
|---|---|---|---|
| S1 | `v2-p153` | `428,234 275x457` | a sung line, two brushed columns. No inked outline: a white burst cut out of the art, closed by the panel border |
| S2 | `v4-p234` | `898,134 429x1663` | a baby's cry, very large brush, strokes meeting the outline on both sides |
| S3 | `v3-p184` | `1212,96 134x553` | a yawn |
| S4 | `v3-p158` | `956,1258 159x567` | a newborn's cry |
| S5 | `v3-p158` | `198,1032 110x393` | a newborn's cry |
| S6 | `v3-p158` | `694,156 97x315` | a newborn's cry |
| S7 | `v3-p194` | `717,64 138x605` | a yawn, beside a panel border |

All of the following is `stages-scream.log`. "Anchor" is the highest
confidence of any candidate box that holds half the letter ink or more.

| Id | Letter ink, px | Share, word | Not reached: S-a / S-b / S-c / S-d | Stage | Accepted box over it | Anchor | NMS dropped an accepted one | Probability: highest, mean |
|---|---|---|---|---|---|---|---|---|
| S1 | 37,221 | 0.8958 `in part (borderline)` | 3,217 / 641 / 20 / 0 | S-a | 1: `443,276 262x407`, 0.7342, holds 0.914 | 0.7342 | 10, the highest 0.7326, within 2 px of the accepted box | 1.0000, 0.8969 |
| S2 | 102,563 | 0.0000 `not reached` | 102,563 / 0 / 0 / 0 | S-a | none | 0.0077 | none at 0.40 | 1.0000, 0.1489 |
| S3 | 15,335 | 0.9686 `reached` | 482 / 0 / 0 / 0 | S-a | 1: `1210,86 120x570`, 0.8086, holds 0.969 | 0.8086 | 11, the highest 0.7841 | 1.0000, 0.9607 |
| S4 | 18,818 | 0.9898 `reached` | 0 / 187 / 5 / 0 | S-b | 1: `952,1245 178x577`, 0.7253, holds 1.000 | 0.7253 | 6, the highest 0.7192 | 1.0000, 0.9717 |
| S5 | 8,026 | 0.0000 `not reached` | 8,026 / 0 / 0 / 0 | S-a | none | 0.2856 | none at 0.40 | 1.0000, 0.6695 |
| S6 | 6,668 | 0.0000 `not reached` | 6,668 / 0 / 0 / 0 | S-a | none | 0.0226 | none at 0.40 | 1.0000, 0.6899 |
| S7 | 21,247 | 0.9923 `reached` | 157 / 7 / 0 / 0 | S-a | 1: `715,65 130x605`, 0.6935, holds 0.993 | 0.6935 | 6, the highest 0.6834 | 1.0000, 0.9909 |

The seven hold 209,878 px of letter ink and 121,973 px of it are not
reached (the writer's sums). Where NMS dropped a box, an accepted box
is over the same ink, so nothing was lost to it. The share of the ink
at probability 0.50 or more is 0.9324, 0.1502, 0.9885, 0.9839, 0.6423,
0.6635 and 0.9983, S1 to S7.

**One ink component with ink outside the marks.** All seven are
`joined`. In each, the largest ink component that holds letter ink also
holds the outline or the art:

| Id | That component's box | Its ink, px | Of it outside the marks |
|---|---|---|---|
| S1 | `36,0 671x696` | 89,525 | 66,835 |
| S2 | `873,129 493x948` | 45,392 | 3,237 |
| S3 | `778,0 636x714` | 33,920 | 26,785 |
| S4 | `448,0 966x2000` | 414,363 | 408,435 |
| S5 | `0,0 781x2000` | 410,090 | 404,299 |
| S6 | `661,93 452x672` | 17,563 | 15,463 |
| S7 | `712,0 702x762` | 64,941 | 48,723 |

**How it could be wrong.** The marks are one eye's. A mark that took a
few pixels of outline at a cut moves a share by a percent or two; S1 is
within that of the line, and its word is `borderline` for that reason.
`joined` is the rule as written, so a piece a polygon clips by a few
pixels also counts (reading R-1); the table gives the piece that makes
the point. The script stands in for the detector and is unreviewed; its
one check is E-1's equality on 51 pages.

### E-3 The development set (AC-2)

Every truth region the script does not call `reached`
(`stages-dev.log`):

| Region | Ink, px | Share, word | Not reached by stage | Anchor; probability mean |
|---|---|---|---|---|
| p061 `t0` | 12,204 | 0.5963 `in part` | S-b 4,927 | 0.7484; 0.3111 |
| **p062 `t2`** | 19,341 | 0.0000 `not reached` | S-a 19,341 | 0.2786; 0.7790 |
| p064 `t1` | 293 | 0.8601 `in part (borderline)` | S-b 41 | 0.9172; 0.8331 |
| **p087 `t2`** | 64 | 0.0000 `not reached` | S-a 64 | 0.0102; 0.0531 |
| **p096 `t1`** | 33 | 0.0000 `not reached` | S-a 33 | 0.0668; 0.0109 |
| p105 `t0` | 21,346 | 0.6039 `in part` | S-a 441, S-b 8,001, S-c 14 | 0.8103; 0.6006 |
| p105 `t1` | 22,582 | 0.8216 `in part` | S-a 4,029 | 0.4138; 0.9561 |

p062 `t2` is white lettering with a dark outline, so its ink is the
outline.

**The one sentence.** The three development regions no region reaches
are lost at the same stage as S2, S5 and S6, no accepted box: p062 `t2`
as S5 is, seen by the mask head and scored 0.28 by the box head, and
p087 `t2` and p096 `t1` as S2 is, seen by neither.

**How it could be wrong.** A truth polygon is drawn round a text block
and not round its strokes, so ink of a balloon's outline inside one
would count as letter ink. The two small regions hold 64 and 33 px, and
a few such pixels would move them.

### E-4 The grid (AC-3)

Twelve settings, fixed at planning. **Every setting but G-0 is outside
what EPIC-13 may build without the user's say.** `matched` and
`spurious` are a scratch scoring, as if the setting's regions were
stored, and not a pipeline run. With the boxes removed every region is
`kind: bubble` and the column merge treats the page as one box. All of
it is `grid.log`. S3, S4 and S7 are `reached` at every setting: S3 at
0.9686, and 1.0000 at G-5 and G-11; S4 at 0.9898 from G-0 to G-5 and
0.9943 from G-6 to G-11; S7 at 0.9923 from G-0 to G-4, 0.9997 at G-5,
0.9926 from G-6 to G-10 and 1.0000 at G-11.

| Id | Box / mask | Reached of 7 | S1 | S2 | S5 | S6 | matched | spurious | New, on a truth region | New, on a mark | New elsewhere, development | New elsewhere, scream |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| G-0 | 0.40 / 0.50 | 3 | 0.8958 | 0 | 0 | 0 | 243 | 27 | 0 | 0 | 0 | 0 |
| G-1 | 0.30 / 0.50 | 3 | 0.8958 | 0 | 0 | 0 | 243 | 27 | 0 | 0 | 0 | 0 |
| G-2 | 0.20 / 0.50 | 3 | 0.8958 | 0 | 0.6645 | 0 | 244 | 30 | 2 (62,989) | 1 (14,803) | 1 (306) | 0 |
| G-3 | 0.10 / 0.50 | 3 | 0.8958 | 0 | 0.6645 | 0 | 244 | 35 | 2 (62,989) | 1 (14,803) | 6 (31,503) | 0 |
| G-4 | 0.05 / 0.50 | 3 | 0.8958 | 0 | 0.6645 | 0 | 244 | 47 | 2 (62,989) | 1 (14,803) | 18 (92,186) | 0 |
| G-5 | none / 0.50 | 4 | 0.9746 | 0.1705 | 0.6651 | 0.7086 | 242 | 111 | 3 (223,248) | 3 (63,016) | 82 (426,764) | 5 (9,149) |
| G-6 | 0.40 / 0.30 | 4 | 0.9025 | 0 | 0 | 0 | 244 | 25 | 1 (2,906) | 0 | 1 (730) | 0 |
| G-7 | 0.30 / 0.30 | 4 | 0.9025 | 0 | 0 | 0 | 244 | 26 | 1 (2,906) | 0 | 2 (1,442) | 0 |
| G-8 | 0.20 / 0.30 | 4 | 0.9025 | 0 | 0.7579 | 0 | 245 | 29 | 3 (77,127) | 1 (17,044) | 3 (2,406) | 0 |
| G-9 | 0.10 / 0.30 | 4 | 0.9025 | 0 | 0.7579 | 0 | 245 | 34 | 3 (77,127) | 1 (17,044) | 8 (34,807) | 0 |
| G-10 | 0.05 / 0.30 | 4 | 0.9025 | 0 | 0.7579 | 0 | 245 | 47 | 3 (77,127) | 1 (17,044) | 21 (105,225) | 0 |
| G-11 | none / 0.30 | 4 | 0.9838 | 0.1899 | 0.7585 | 0.8137 | 243 | 127 | 3 (195,034) | 4 (73,265) | 102 (545,912) | 7 (13,851) |

New regions are a count with their mask pixels in brackets. **No
setting stores a new region on any of the six balloons MT-192 found to
hold hand-drawn lettering**: that bin is 0 and 0 px at all twelve.

Truth regions whose matching changes. Lost: G-5 p077 `t0`, p097 `t1`,
p104 `t1`; G-11 p097 `t1`, p104 `t1`, p104 `t2`; no other setting loses
one. Gained: G-2 to G-4 p062 `t2`; G-5 p062 `t2`, p064 `t1`; G-6 and
G-7 p084 `t1`; G-8 to G-10 p062 `t2`, p084 `t1`; G-11 p062 `t2`, p064
`t1`, p084 `t1`.

**The twelve largest new regions of G-5 that lie outside truth and
marks**, each classed by the writer's eye (`crops.log` for the regions;
`writer-notes.tsv` for the classes; the crops are
`D:\bench\review\mt189\crops\gstar-01` to `-12`):

| Crop | Region | px | Class | What it is |
|---|---|---|---|---|
| gstar-01 | p067 `816,1535 412x334` | 52,241 | `lettering on art` | two hospital signboards |
| gstar-02 | p090 `592,1558 184x290` | 36,070 | `lettering on art` | a room's nameplate |
| gstar-03 | p064 `797,1107 321x221` | 23,159 | `lettering on art` | a hollow drawn sound effect across a train |
| gstar-04 | p107 `617,867 125x192` | 19,240 | `lettering on art` | a nameplate |
| gstar-05 | p087 `1058,191 169x114` | 16,387 | `not lettering` | windows of a building |
| gstar-06 | p065 `0,23 182x98` | 15,421 | `not lettering` | windows of a building |
| gstar-07 | p066 `738,1122 200x154` | 15,365 | `lettering on art` | a direction sign |
| gstar-08 | p066 `456,1172 236x122` | 14,533 | `lettering on art` | a direction sign |
| gstar-09 | p072 `930,35 165x189` | 13,856 | `lettering on art` | a brushed sound effect over screentone |
| gstar-10 | p073 `883,979 292x151` | 13,357 | `lettering on art` | a hollow drawn stroke and dots, no balloon in the crop |
| gstar-11 | p107 `416,633 156x147` | 12,922 | `lettering on art` | a hollow sound effect on screentone |
| gstar-12 | p107 `113,96 177x148` | 12,328 | `lettering on art` | a hollow sound effect on black |

The twelve are 244,879 of the 435,913 px (the writer's sums). The other
75 were not looked at.

**Near the three named regions.** No new region of G-5 lies within 150
px of p089 `t3` or p098 `t3`. One lies 39 px from p104 `t2`: `288,86
362x441`, 42,935 px, in the bin `on a truth region`
(`crops\near-p104-t2-1.png`). The writer classes its new part
`lettering on art`: handwriting on a postcard, taken into one region
with the printed lines of the balloon beside it.

**How it could be wrong.** The scream pages have no truth document, so
ordinary printed text there that G-0 missed falls under "elsewhere"
(reading R-6); the five such regions of G-5 were not looked at. The
classes are one eye's on enlarged crops, by a reader who knew what the
pages were. The scoring passes every region to `match_regions`; it
agrees with the bench at G-0 and was checked nowhere else. A region
counts as new only when under half of it lies in the shipped regions, so
ink a setting adds to a region already stored is in no bin; the bins are
a floor.

### E-5 The erase (AC-4)

Run on the three pages that hold a balloon not `reached` (v2-p153,
v4-p234, v3-p158), with one region added for each of S1, S2, S5 and S6.
S3, S4 and S7 are `reached`: no region was added, and S4's counts on
its page's second clean are today's. All of it is `clean.log`; the
`clean-*.json` files hold the same counts. Pixels, with blobs of 6 px
or more in brackets as count and pixels. **"Added" is a region drawn
from the marks, not a detector's.**

| Id | Clean | Letter ink in the mask | Letter still ink | Other ink of the zone no longer ink | Dark drawn on paper | Path |
|---|---|---|---|---|---|---|
| S1 | today | 33,852 of 37,221 | 6,571 (15; 6,512) | 69 (3; 50) | 555 (12; 510) | model, native |
| S1 | added | 37,221 | 347 (5; 311) | 920 (17; 753) | 297 (7; 230) | model, strips |
| S2 | today | 0 of 102,563 | 102,563 (33; 102,203) | 0 | 0 | no mask piece |
| S2 | added | 102,563 | 402 (6; 397) | 505 (13; 390) | 119 (4; 111) | model, strips |
| S3 | today | 14,903 of 15,335 | 566 (2; 566) | 234 (8; 140) | 176 (2; 142) | model, strips |
| S4 | today | 18,641 of 18,818 | 739 (6; 727) | 944 (14; 646) | 282 (6; 216) | model, strips |
| S5 | today | 0 of 8,026 | 8,026 (7; 8,014) | 0 | 0 | no mask piece |
| S5 | added | 8,026 | 132 (2; 121) | 429 (19; 285) | 252 (6; 172) | model, native |
| S6 | today | 0 of 6,668 | 6,668 (6; 6,652) | 0 | 0 | no mask piece |
| S6 | added | 6,668 | 24 (1; 9) | 379 (9; 270) | 188 (9; 103) | model, native |
| S7 | today | 21,145 of 21,247 | 319 (2; 313) | 154 (4; 107) | 50 (1; 44) | model, strips |

All three counts are against the original page. The other ink in each
zone is 24,007, 11,797, 8,415, 20,094, 16,403, 4,619 and 15,039 px, S1
to S7. The crops, before and after, are
`D:\bench\review\mt189\crops\S<n>-source.png`, `-today.png`,
`-added.png` and `-mask.png`.

**The controls.** The clean with the added regions was made twice on
each page. The two differ in 0 px on v2-p153 and v4-p234, and in 1 px
by 1 level, 194 px from the nearest zone, on v3-p158; no balloon's
count differs, so every balloon is established. With the added regions
grown a further 12 px on v3-p158, the other ink lost goes from 429 to
2,320 px in S5's zone and from 379 to 1,740 px in S6's, so the count
was seen to report an erased outline. On the pictures
(`S5-loose.png`, `S6-loose.png`) the outline is mostly gone.

**How it could be wrong.** The added region is a filled mark with a 6
px margin. A detector's region over the same
lettering is another shape. Three exist here, on S3, S4 and S7, cleaned
today: 234, 944 and 154 px of other ink lost. S4's
is the same word by the same hand on S5's and S6's page. It lost more
pixels than either added region (429, 379) and is more than twice their
size (18,818 px of letter ink against 8,026 and 6,668), so the three
counts do not rank a detector's region against a drawn one. "Letter still ink" counts any dark
pixel where letter ink was, so an outline redrawn across a cut counts
as a stroke left; "other ink lost" counts art as well as outline.
Whether an outline is whole is the writer's eye on crops at 2x and at
4x to 6x the page, and S6's gap is in the place where the stroke lay on the
outline and hid it.

### E-6 p020 (AC-5)

One detector pass at G-0, the last run, after the freeze. Figures only
(`p020.log`). The page is 1414x2000 and stores 5 regions from 5 accepted
boxes.

- **(1) It reproduces `r0`.** Region 0: x1128 to 1289, y888 to 1411,
  `bubble`, confidence 0.578, 50,461 px, each edge within 1 px.
- **(2) Accepted boxes that meet R020:** 0.
- **(3) Candidate boxes centred in R020:** 1,061. The five highest
  score 0.0009, 0.0008, 0.0008, 0.0007 and 0.0006.
- **(4) Bands of 25 rows.** In every band, 0 px of the ink is in a box
  and 0 px in a region.

| Rows | Ink, px | At 0.50 or more | At 0.30 or more | Highest probability | Mean |
|---|---|---|---|---|---|
| 588 to 612 | 3,016 | 27 | 97 | 0.7446 | 0.0489 |
| 613 to 637 | 3,151 | 2 | 45 | 0.5509 | 0.0287 |
| 638 to 662 | 614 | 0 | 0 | 0.0082 | 0.0013 |
| 663 to 687 | 1,570 | 0 | 0 | 0.0141 | 0.0014 |
| 688 to 712 | 1,478 | 0 | 0 | 0.0375 | 0.0022 |
| 713 to 737 | 1,701 | 43 | 145 | 0.7296 | 0.0873 |
| 738 to 762 | 1,791 | 0 | 0 | 0.1410 | 0.0405 |
| 763 to 787 | 1,823 | 0 | 0 | 0.1790 | 0.0491 |
| 788 to 812 | 2,160 | 0 | 111 | 0.4863 | 0.0937 |
| 813 to 837 | 2,223 | 0 | 4 | 0.3278 | 0.0658 |
| 838 to 862 | 1,302 | 0 | 0 | 0.1630 | 0.0368 |
| 863 to 887 | 586 | 71 | 122 | 0.9214 | 0.1847 |

- **(5) By stage:** 21,415 px of ink, all S-a. The stage those figures
  point to is **S-a**, and the bands add that the mask head is under
  the threshold on all but 143 px.

No setting of the grid was computed on p020. Nobody opened the page as an image in the planning, measuring or
writing of 2026-12-24. The dispatch that filed this story on 2026-12-08
had opened MT-186's crop of the live run's p020 (`left-live-p020-r0.png`; the
story's `## Notes`). No number in this story was chosen from the page, and
the cleaner,
the OCR and the bench were not run on it.

**How it could be wrong.** R020 is a rectangle, not a mark: it holds the
う, the balloon's outline and whatever art lies above it, so which of
its ink is the う is not known, and the ink does not stop inside the
bands, so the う may run above row 588. The 1.6 % in Decided (4) takes
MT-186's 9,013 px for the う and assumes it lies inside R020. The
1,061 candidate boxes are those centred in R020; one centred below row
887 that reaches up over the う is not among them. The expectation does
not rest on the boxes: whatever they are, the mask head is over 0.50 on
143 px.

### E-7 The writer's look (C-9)

The writer opened the seven overlays, every crop of S1 to S7, the
twelve crops of G-5 and the one near p104 `t2`, each at its own size
(2x the page) and the erase crops again at 4x to 6x the page. Its lines
are `writer-notes.tsv`, written before `## Decided`. All seven marks:
`agrees`. The per-balloon lines are the table of Decided (3) and the
classes are E-4's.

Two things seen that no count shows. S1 has no inked outline, so
"outline whole" has no meaning for it. And in S5 the model drew a line
that was never on the page, across the balloon's lower tip.

**How it could be wrong.** One reader, who knew which picture was
which. Nothing here was read blind.

## What would have to be true for this to be wrong

- **For "no setting brings S2, S5 or S6 to `reached`" to be wrong:** the
  marks would have to be wrong by about a tenth of S6's ink and a seventh
  of S5's (0.8137 and 0.7585 at G-11, against 0.90), or the
  script would have to differ from the detector at the eleven settings
  where nothing checks it. At G-0 it is equal on 51 pages.
- **For "lost at the box head" to be wrong:** the list of candidate
  boxes would have to miss one. It is made by `decode_boxes` with the
  confidence floor at 0 and suppression switched off, and for the four
  found balloons it returns the accepted box at the accepted score.
- **For the verdict in the writer's words to be wrong in favour of the
  string:** it would be enough to hold that S1 crossing 0.90 is what the
  story was for. It is a balloon the detector already finds.
- **For verdict (3) to be wrong:** a hand-drawn or detected region over
  such lettering would have to behave unlike a mark grown 6 px. A shape
  12 px looser does: it takes the outline (E-5).
- **For the p020 expectation to be wrong:** the う would have to respond
  to a setting where S2 did not. Nothing was computed that could show
  it either way.
- **For any of it to carry to other manga:** another artist's brush,
  another scan, another kind of balloon. Nothing here speaks to them.

## What was not checked

- Why the box head scores S2, S5 and S6 low. No experiment separates
  script, size or setting.
- Any setting of the grid on p020. Deliberately.
- A page cleaned at any setting but the shipped one. The grid moves
  regions and no clean was made from them.
- What the OCR reads in any of the seven balloons, and what would be
  set there.
- The other 75 new regions of G-5 outside truth and marks, G-6's one
  (p070, 730 px; its page and size are from `new-regions.pkl`), and
  every new region of the other ten settings: none has a crop.
- Whether the truth regions a setting gains or loses are matched to the
  right region.
- Where the "letter still ink" pixels of the added cleans lie.
- A region as a user would draw it, or as another detector would make
  it.
- `stages.py` and `clean.py` line by line. The writer read `sheet.py`,
  `common.py`, `p020.sh` and `t.sh`.
- A second marking, and a blind reader.
- The other small cries of volume 3 (pages 159 and 165), any other
  series, the bench, the `live` gate, and anything of the benchmark
  chapter but the one pass.
- The overlays and the marks' other pictures are not among the 86
  hashed files; `marks.tsv` is.

### What the writer opened

The story, whole; `CLAUDE.md` and `rules.md`; `measuring-report.md`;
`readings.md`; every log named in this audit, with `clean-*.json` and
the keys of `new-regions.pkl`; the three prompts; `marks.tsv`;
MT-192's and MT-193's audits for their form and for what this one must
agree with; `detect/page.py`, the constants and docstring of
`detect/postprocess.py`, `clean/mask.py` and `clean/inpaint.py` in
part, and `store/project.py`, `ui/canvas.py` and
`pipeline/detect_stage.py` for FU-1; the brief's sections 4 and 5;
EPIC-13's "Done when". Images: the seven overlays, 28 of the 29 crops of
S1 to S7 (`S4-loose.png` is byte-equal to `S4-today.png` by `cmp` and
was not viewed), the 13 crops of G-5, M's sheet 3, and the top of
`v2-p153.jpg`. It ran `sha256sum`, `git diff --quiet`,
`scripts/check-boundaries.sh`, a viewer of its own that cuts and
enlarges crops, two short scripts that print the clean json files and
the keys of `new-regions.pkl`, and the two scripts in `writer\`. It
loaded no model.

## Contract claims and report lines that did not hold

- **The Context's table calls S1 "strokes on the outline".** S1 has no
  inked outline. Its boxes are the balloons', so the marks' boxes are
  smaller; both are in `freeze-marks.txt`.
- **The Contract expected the mask head to see such lettering** as it
  sees sound effects on art (27 to 59 %). It sees two thirds of S5 and
  S6 and 0.15 of S2.
- **The writer's note on S4 said "outline whole"** and Decided (3) copied
  it. The diff review looked again and found part of the thin line gone;
  the row was corrected. The writer's note is left as it was written.
  Sheet 2's caption for S4 was written before the correction and names
  only the streak.
- **`stages.py` was expected to take 400 s** and took 559.7; the whole
  took 809 s against about 11 minutes expected, inside the budget.
- **The first `clean.sh` stopped on a script error** before printing a
  count (`clean-failed1.log`; `readings.md`, BUG-1). It was fixed and
  run again whole. The stages, the grid and the crops had been seen by
  then; no clean had.
- **`stages.py` was tried on two development pages before the scream
  run** (reading R-13; `trial-*.log`). No figure is taken from it. The
  marks were frozen before it.
- **The marks' tools and the hash scripts were not run through `t.sh`**,
  so `times.log` does not hold them. They load no model.
- **M opened two of its sheets and two crops** to see that they were
  drawn, and classed nothing.
- **The measuring report says the dropped boxes "overlap the accepted
  box".** The log prints only the highest dropped one for each balloon,
  each within a few pixels of the accepted box.
- **The sheets for the user are the writer's two, not M's four**
  (`sheet-writer-1.png`, `sheet-writer-2.png`): the same crops, with the
  page beside them and a caption that says which the detector finds.
- **Three lines of `writer-notes.tsv` were corrected after `##
  Decided` was drafted**, where the Contract wants the notes first:
  S2's line, after a second look at 4x the page found the outline whole
  at four places and not three; the header's range of enlargements; and
  S4-loose, compared with `cmp` and not viewed. No class and no verdict
  changed.
- No figure the writer checked in `measuring-report.md` differs from
  its log.

## Spike code

All of it is in `D:\bench\review\mt189\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. The directory is kept until a story built from this audit,
or the user's decline, closes the question.

- **`common.py`, `mark.py`, `joins.py`.** The loader, the marks and
  their overlays; helpers copied from MT-193's and MT-192's scratch
  code.
- **`stages.py`.** One detector pass a page, the stages by pixel, the
  twelve settings, and the p020 mode. It imports production's functions
  and sets `BOX_CONFIDENCE` and the threshold in its own process.
- **`crops.py`, `clean.py`, `clean.sh`, `sheet.py`, `llm.py`,
  `dv1.sh`, `freeze.sh`, `p020.sh`, `t.sh`, `queue.sh`.** The rest of
  the measuring, in the Contract's order.
- **`plan\`.** Planning's text and the script that spliced it into the
  story.
- **The writer's, in `writer\`:** `user_sheets.py`, which pastes the
  measurer's crops beside the source pages, and `splice.py`, which
  pasted the log lines into the story. Neither loads a model. The
  writer's viewer was in a session scratch folder and is not kept.

What a later story may take: the method (one pass, every setting
computed from it; a pixel's stage as the first test it fails; the list
of every candidate box with suppression off; the equality with the
stored regions as the control, and the 0.999 run as the control on that
control).

What it must re-derive and must not take: every count; the marks as a
test oracle; the writer's classes; the scratch scoring at any setting
but G-0; any figure about an added region as a figure about a
detector's; and its tests, written first.

## Stories filed

None. FU-1, FU-2 and FU-3 under "Decided" are proposals; each is the
user's to accept, and none is filed without them.
