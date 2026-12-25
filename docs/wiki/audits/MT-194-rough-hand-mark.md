# What a rough hand mark costs the page, and whether the OCR reads brushed lettering from it - MT-194

Spike MT-194 (EPIC-14, sketch A). Written on 2026-12-25 by a `lead-po`
dispatch (planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no
override seen), **the writer**. The writer did not plan, draw, measure
or read. Five others did, each from a prompt kept in
`D:\bench\review\mt194\prompts\`:

- **the planner** (`lead-po`, Fable 5.2): the Contract and the verdict
  rule, committed in `9f6da41` at 13:52:42, before any shape was drawn;
- **the drawer** (`lead-po`, planned `fable`, resolved
  `claude-fable-5-2`): the fourteen shapes, the outline lines, the
  readings and the control boxes;
- **the measurer** (`feature-developer`, planned `opus`, resolved
  `claude-opus-5-6`): every clean, count and OCR read, and
  `measuring-report.md`. It classed no outline and wrote no verdict;
- **reader A** (`lead-po`, `fable`, `claude-fable-5-2`) and **reader B**
  (`mutation-tester`, `opus`, `claude-opus-5-6`): a class for each of 45
  pictures under shuffled names, apart from each other;
- **an adjudicator** (`lead-po`, `fable`, `claude-fable-5-2`): one
  wording question, before either reader started (E-4).

Every log named is in `D:\bench\review\mt194\out\`. Every figure was
read by the writer from the log named beside it. `ref.log`, `forms.log`
and `ocr.log` hold bytes `grep` takes for binary; read them with
`grep -a`. A count the writer made itself is in `writer-recount.log`
and says so.

**Four things a reader should have before any number.**

1. **The shapes are an agent's, and an agent's rough shape is not a
   user's hand.** It has no tremor and no hurry and does not slip to one
   side. The user was asked to draw some and answered "Start without
   me". That sentence stands beside every figure about a rough shape
   below, whether or not it is repeated.
2. **Seven balloons of one series by one artist, picked because they
   hold hand-brushed lettering** (MT-189's five pages, outside the
   benchmark chapter). The lettering is large in its balloon and its
   strokes meet the outline in places. They say nothing about other
   kinds of missed balloon, and nothing about how often the detector
   misses.
3. **The outline was judged by two readers only.** The measure along
   the outline failed two of its three controls before any rough form
   was cleaned, so it judges nothing (E-3). Its figures are printed and
   no verdict reads them.
4. **Every shape tested lies over the balloon's outline.** The drawing
   rule asked for shapes kept inside the outline. They were not: 63 to
   86 % of each loop's edge and 79 to 96 % of each box's lies outside
   the outline on S2, S5 and S6 (diff review, `review\geo.py`). A loop
   kept inside the outline, which is what EPIC-14 describes, was not
   tested.

**Names.** S1 to S7, *the marks*, *letter ink*, *the zone* and *the
reference* ("a careful mark": MT-189's marks filled and grown 6 px) are
MT-189's. *Box* and *loop* are the two rough shapes per balloon. *D* is
a shape as drawn, *L* and *R* the same moved 12 px left and right.
**K** erases the dark strokes inside the shape, grown 6 px. **W**
erases the whole shape. *A form* is one shape, one variant, one rule.
*Loose* is the reference grown 12 px more (a control). *The cleaned
set* is S1, S2, S5, S6; *the outlined three* are S2, S5, S6 (S1 has no
inked outline).

## Scope

- **Read, never written:** the five pages in `D:\bench\mt189-pages\`
  (worked on in the copy `D:\bench\review\mt194\pages\`), MT-189's
  `marks.tsv`, its kept clean of S4, and the stored regions of
  `D:\bench\mt189-pages-run.mtproj`, opened read-only.
- **No file of the benchmark chapter was opened in any copy**, p020
  included, by any of the six dispatches as far as their prompts and
  reports say; the scripts' text names none (`dv1-before.log`,
  `dv1-after.log`, `writer-checks.log`: the search prints nothing over
  20, 22 and 31 files). A search of script text cannot show what an
  agent opened by hand.
- **The detector was not run.** The cleaner (`clean_page`, LaMa on
  `CUDAExecutionProvider`) and the OCR (`packaging\models\manga-ocr`)
  ran as shipped, locally.
- **No paid call was made.** No script imports a translator and no
  project was made, so there is no table of calls to count.
- **Nothing in `src`, `packaging` or `tests` changed**: `git diff
  --quiet origin/main HEAD -- src packaging tests` exits 0 before the
  first run, after the measuring and after the writer's last run, with
  `HEAD` at `9f6da41` each time. The pages' and the marks' sha256 match
  at the same three points (five `OK` twice; `c035a8d5...`).
- **Nothing is built, filed or cut by this story.**

## Decided

Everything here is about **shapes drawn by an agent, on seven balloons
of one series by one artist**.

**What the writer would tell the user.** A quick box or loop that runs
over the balloon's outline does not work as the app would do it today,
and every shape in this test ran over it. A loop kept inside the
outline was not tested. That is the mark EPIC-14 describes, so this
test does not settle whether marking by hand works. The recommendation
is one more free test, of a loop kept inside the outline, before
anything is built or dropped (O-4 below), and to drop the "Translate
this line" button: the app's own text reader read none of the seven
lines.

What was seen, on the shapes as they were drawn: on all three balloons
that have an outline, every one of the four ways tried (box or loop,
erase the strokes or erase the whole shape) wiped out long stretches of
the outline, about 230 to 665 px on the two small balloons and 1,100 to
3,800 px on the large one, where MT-189's careful mark left two
outlines closed and broke the third for about 50 px. Both readers gave
the same class on every picture. The lettering mostly goes, but a shape
that misses the top of a stroke leaves that piece behind, black.
Erasing only the strokes leaves the inside of the balloon clean and
white; erasing the whole shape fills it with texture and stray lines
and is not usable on any of the four. By the promise made on
2026-12-25, nothing of EPIC-14 is cut or built until the user has seen
the two sheets and answered ("What next", below).

### The verdict strings, as `verdict.py` printed them (`verdict.log`)

`verdict.py` is the file hashed in `freeze-2.txt` (`3ee1b0a1...`),
unchanged when run; the readers' notes are the files hashed in
`freeze-3.txt`, fixed at 14:37:24 before any key was opened; it was run
once, at 14:38:22. Indented lines are its reasons, not verdicts.

```
(1) as drawn, against the reference
box, K, S2: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
box, K, S5: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
box, K, S6: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      reader A: 600 px more broken; reader B: 619 px more broken
box, W, S2: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
box, W, S5: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
box, W, S6: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      reader A: 520 px more broken; reader B: 439 px more broken
loop, K, S2: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
loop, K, S5: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
loop, K, S6: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      reader A: 530 px more broken; reader B: 529 px more broken
loop, W, S2: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
loop, W, S5: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      class broken after continuous
loop, W, S6: clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      reader A: 400 px more broken; reader B: 364 px more broken

(2)
back to the user: every rough form is clearly worse (shapes drawn by an agent, on seven balloons of one series by one artist)
      box, K: clearly worse on S2, S5, S6; lettering left on S1, S5
      box, W: clearly worse on S2, S5, S6; lettering left on S5
      loop, K: clearly worse on S2, S5, S6; lettering left on S1, S2, S5
      loop, W: clearly worse on S2, S5, S6; lettering left on S1, S2, S5, S6

(3)
not asked: no form is named (shapes drawn by an agent, on seven balloons of one series by one artist)

(4)
box: does not read (shapes drawn by an agent, on seven balloons of one series by one artist)
      0 of the seven classed `reads`
loop: does not read (shapes drawn by an agent, on seven balloons of one series by one artist)
      0 of the seven classed `reads`
```

**(1) does not say** how much worse. `clearly worse` is one class for
everything from 230 px to 3,800 px of outline gone. It does not rank
box against loop or K against W, and it does not compare balloons. It
rests on the readers alone: no gap entered it. On S6 it is against a
reference both readers already call broken (50 and 46 px; MT-189:
"about 50 px"), so the test there is the 30 px one, and every form
passes it by 364 px or more.

**(2) `back to the user: every rough form is clearly worse` does not
say** that marking by hand cannot work. It says that these four ways of
turning a shape that lies over the outline into what is erased all
cost the outline, on three balloons. It does not say a loop drawn
inside the outline costs the outline. None was drawn. It does not say
the balloon's inside is clean: for that see "what the cleaner left inside"
in E-4. It names no form, so the adjudication's instruction to put the
named form to the user has nothing to apply to; the pictures of all
four are on sheet 1. The lines under it about lettering: `lettering
left on S1` for box K rests on one grey speck of a few px that both
readers could not tell from a remnant; the count is 0 px of letter ink
still ink (`forms.log`). `lettering left on S6` for loop W is reader A alone, unsure of one
black blob on the outline (reader B: lettering gone). The other entries
are solid black pieces of strokes the shape did not cover.

**(3) `not asked: no form is named`.** The moved forms were cleaned and
read all the same (E-3, E-4): every one of the 24 is `broken` by both
readers. One even shift each way is not how a hand slips.

**(4) `does not read`, for box and for loop.** 0 of the seven are
`reads`. By AC-6 (4) **this audit recommends dropping sketches J and K**
("Translate one line" and its button). It does not say the OCR cannot
read brushed lettering in general: seven balloons, one artist, five of
them the same cry. It does not say what a paid call would return; none
was made. Two of the seven (S3, S7) are `reads in part`.

### What a rough mark does to each balloon (pictures: sheet 1; classes: E-4)

Each as it was drawn, which on S2, S5 and S6 is across the outline.

- **S1** (two brushed columns in an open panel; no outline to lose).
  Under K the lettering goes and the paper is clean; the drawing inside
  the shape, at the top and along the left, is erased with it. The loop
  leaves the black end of one stroke outside it. Under W the whole
  area is filled with a dense grey texture with coloured specks.
- **S2** (a cry that fills the page). The careful mark: closed. Rough:
  the outline is gone along nearly every stretch the shape covers,
  2,030 to 3,500 px under K. Under W faint grey lines are drawn in its
  place, straight where it was jagged. The loop also leaves the top of
  the first stroke.
- **S5.** The careful mark: closed, one stray line. Rough: the left
  side gone from the spike to the tail, the right in part, 230 to
  560 px. Every rough form leaves the black top of the first stroke,
  which lies above both shapes.
- **S6.** The careful mark: broken for about 50 px. Rough: both long
  sides gone, 410 to 665 px; only the tip and the tail stand. The
  lettering goes.

### Why rough marks do the harm, as far as it is shown

The figures used here are "outline ink inside the mask", a count on
the source page that no failed control touches (it depends on the
drawer's line only), and "share of outline ink lost", the one figure
whose control (b) held. The gap and the lost length are not used.

1. **The masks held the outline.** As drawn, the erase mask held 71.1
   to 86.6 % of S2's outline ink, 62.0 to 74.5 % of S5's and 84.5 to
   94.8 % of S6's, against 11.4 %, 39.4 % and 46.2 % for the careful
   mark (`forms.log`, `ref.log`, "outline ink inside the mask";
   percentages in `writer-recount.log`).
2. **What is in the mask is erased, and nothing else is.** The share of
   outline ink no longer ink follows it: 66.5 to 83.2 %, 46.8 to 62.8 %
   and 73.5 to 87.8 % (`forms.log`). `clean_page` writes only the
   mask's own pixels (`src/mangatl/clean/inpaint.py`, the lines ending
   `# write-back`): read in the source, not run as a test here.
3. **K does not spare an outline that is inside the shape.** An
   outline the shape stops short of is not in K's mask, except within
   6 px of a stroke. K takes the ink
   inside the shape, and the outline is ink (Contract C-4;
   `common.py`, `Page.form`). Seen on every `forms\*-K-mask.png`: the
   mask follows the outline as it follows the strokes. K held *more*
   outline ink than W for the same shape in 18 of 18 pairs
   (`writer-recount.log`). K grows its ink 6 px, also past the shape's
   edge, where W stops at the edge: that is in the code; how much of
   the difference it makes was not measured apart.
4. **Why K lost more other ink than W, in 24 of 24 pairs.** Two things
   are shown: K's mask holds more outline ink (3), and under W more
   dark is drawn back into the hole ("dark drawn on paper" is higher
   under W in 24 of 24 pairs), and a pixel the cleaner redraws dark
   counts as not lost. How much of the difference each explains: **not
   established.** So a lower "other ink lost" under W is not a better
   outline; the readers call W `broken` as well.
5. **What the inpainter draws in the hole.** Under K the hole is the
   strokes and a band along the outline, and it comes back white on all
   four balloons (the pictures; "dark drawn on paper" 77 to 494 px as
   drawn). Under W the hole is the whole shape, and the model carries
   the scenery and screen tone across it and puts faint straight lines
   where the outline was (both readers' `other.tsv`, E-4; 446 to
   31,842 px). Why it draws a grey weave over S1: **not established**;
   the measurer checked only that the mask there is the shape
   (`readings.md`, NOTE-2).
6. **It is a continuous stretch under the mask that breaks an outline,
   not the amount of outline ink.** On S5 the loop moved left under W
   holds less outline ink than the careful mark (37.2 % against 39.4 %)
   and is broken for 210 to 240 px, the careful mark not at all
   (`writer-recount.log`). The careful mark touches the outline in
   short pieces where strokes meet it; a rough shape lies over a whole
   side. One case, noticed after the results.

### What was not tested: a loop kept inside the outline

The drawing rule (Contract C-2, step 3) and EPIC-14 step 3 ask for a
shape kept inside the balloon's outline. The drawer's shapes were not.
**The figures of this section are the diff review's, by arithmetic on
the source page with the drawer's outline line, the frozen shapes and
MT-189's marks, and with no clean run** (`review\round1.md`,
`review\geo.py`; the writer read the script and did not run it):

| | S2 | S5 | S6 |
|---|---|---|---|
| loop: share of its edge outside the outline | 2,431 of 3,849 px, 63.2 % | 595 of 862, 69.0 % | 709 of 827, 85.7 % |
| loop: edge more than 4 px outside; farthest | 59.2 %; 92 px | 60.4 %; 40 px | 77.9 %; 57 px |
| loop: share of its area outside the balloon | 13.7 % | 25.7 % | 40.5 % |
| box: edge outside; area outside | 78.9 %; 31.9 % | 78.6 %; 33.0 % | 95.6 %; 52.0 % |
| room: outline to nearest letter ink, 10th / 25th / median px | 13.0 / 34.0 / 56.2 | 4.4 / 10.0 / 16.0 | 3.0 / 7.4 / 14.3 |
| outline with letter ink within 4 px (strokes meet it) | 4.7 %, 226 px in 10 stretches | 9.0 %, 97 px in 5 | 12.3 %, 110 px in 8 |
| letter ink outside the outline | 48 px | 37 px | 46 px |

Under K a loop that keeps off the outline takes the strokes and the
outline close to them, so the careful mark grown 12 px does not stand in
for it. **No loop inside the outline was drawn, by an agent or a
person.** The review made shapes from the outline line itself, moved
inward by a fixed distance: hundreds of points that follow every jag,
which no hand draws. It put them through the shipped `erase_mask`, again
with no cleaner. The last two rows are the nearest thing to a loop: a 9-
or 10-point polygon made mechanically.

| K's erase mask holds this much outline ink | S2 | S5 | S6 |
|---|---|---|---|
| the careful mark (this audit's figure, reproduced by the review) | 1,319, 11.4 % | 1,285, 39.4 % | 927, 46.2 % |
| the loop as drawn (this audit's figure, reproduced) | 8,544, 73.8 % | 2,275, 69.7 % | 1,792, 89.4 % |
| the outline line itself moved 4 px inward (not a drawn loop); letter ink left outside the mask | 1,751, 15.1 %; 0 px | 1,024, 31.4 %; 0 px | 662, 33.0 %; 0 px |
| the outline line moved 8 px inward; letter ink left | 569, 4.9 %; 11 px | 488, 15.0 %; 28 px | 439, 21.9 %; 22 px |
| a 9- or 10-point polygon on the 20 px grid, made mechanically; letter ink left | 10 points, 52 % of its edge outside the outline: 6,838, 59.1 %; 262 px | 1,292, 39.6 %; 31 px | 907, 45.2 %; 18 px |
| the same polygon off the grid (on S5 and S6 wholly inside the outline); letter ink left | 8,516, 73.6 %; 108 px | 858, 26.3 %; 78 px | 994, 49.6 %; 0 px |

So K's mask for the outline moved 4 to 8 px inward holds 4.9 to 15.1 %
of S2's outline ink, 15.0 to 31.4 % of S5's and 21.9 to 33.0 % of S6's,
against 11.4 %, 39.4 % and 46.2 % for the careful mark, and leaves 0 to
28 px of lettering. That is the best case, and it is narrow. Moved only
2 px inward the mask holds 71 to 78 % of the outline ink on all three, as
the drawn loops did; moved 12 px it leaves 138 to 335 px of lettering
(diff review round 2, `review\r2\own.out`). A loop of a few points does
worse than the best case: the 9-point polygons hold 26 to 50 % on S5 and
S6, at or above the careful mark on S6 even when wholly inside the
outline, and the 10-point one on S2 holds 59 to 74 %. A person's loop
would differ from all of these. These are masks, not cleaned pages:
**what such a loop costs is not established.** "Why" 6 says a continuous
stretch matters more than the amount, the careful mark itself broke S6's
outline with 46.2 % in its mask, and nobody has looked at a clean of such
a loop. The room it has to be drawn in is a median
of 56 px on S2, 16 on S5 and 14 on S6, and none where strokes meet the
outline (5 to 12 % of its length). Whether a hand keeps to that at
whole-page size, or only zoomed in, is not known. A box cannot be kept
inside these balloons and hold their lettering; the box's result stands
as it is.

*What the first version of this audit said here, and why it was
wrong.* It argued that the careful mark and the same mark grown 12 px
already bracket a tighter hand, and that a mark would have to keep
within 10 to 15 px of the strokes. That holds for a mask that grows
outward over the outline. It does not hold for K with a loop that stops
short of the outline. The diff review found it (round 1, finding 1).

### The OCR, and sketches J and K

The shipped OCR was given each shape's bounding box on the source page,
52 reads. The three printed controls all read (score 1.000), the seven
empty places all do not, and no printed text reads as another's
(`ocr.log`). On the seven brushed lines, in every one of the six shape
and variant columns: `reads` 0, `reads in part` 2 (S3 0.625; S7 0.833
as drawn), `does not read` 5. For the other five it returned unrelated short phrases
(`この辺はまた、`, `キャラ`, `これで`, `それって`) or noise (`！ＴＴ`). EPIC-14 notes that
the page prompt gives the model no position for a region, so a paid
call for a marked balloon rests on the OCR's text; on this evidence it
would be sent the wrong Japanese for five of seven and near misses for
two. That is the case for dropping J and K. It is seven balloons and no
more: nothing here is about a missed balloon of printed lettering,
where the controls read perfectly.

### What next, for the user

The stop rule returns the epic to the user. Four options, checked
against EPIC-14 and `product-brief.md` §5.

- **O-1 Stop here.** Missed balloons stay with the image editor, as the
  brief said before 2026-12-25. *Known:* costs nothing; EPIC-14's
  sketches B to K are not cut; the brief's amendment to §4 feature 4
  would be taken back. *Known:* three of these seven balloons (S2, S5, S6,
  the three with an outline here) then stay wholly manual, and S1 in
  part.
- **O-2 Build the mark with K as it is, and redraw outlines by hand.**
  The user was told some outlines are left to touch up. *Known:* K
  leaves the inside clean on all four, and on S1 (no outline nearby)
  costs only the drawing inside the shape. *Known:* where the mark runs over the outline, as every
  shape here did, "touch up" on S2, S5 and S6 means redrawing most of
  the outline.
  *Guessed, not examined:* whether the typesetter still finds a balloon
  to set the English in when its outline is gone
  (`typeset/interior.py`); and that a missed balloon of another kind
  (small printed lettering, say) would come out well: none was in this
  test.
- **O-3 One more free test, of a mask rule that leaves the outline
  alone.** For example: of the ink inside the shape, erase only
  what is not joined to ink that runs out of the shape. *Known:* the
  harm is outline ink in the mask (1 to 3 above), and K already leaves
  the paper clean. *Known against it:* the example rule would leave 56 to 99 %
  of the lettering on these shapes, because the strokes are one piece
  of ink with the outline or the art (S2 57 %, S5 70 %, S6 99 %; diff
  review, `review\o3.py`, arithmetic on the source page, no clean
  run). A rule that cuts a stroke from the outline it joins is what
  MT-193 tested three ways, and none passed. **Not recommended.**
- **O-4 One more free test, of a loop kept inside the outline, under
  K** (FU-1). This is the mark EPIC-14 describes and this test did not
  draw. *Known:* by arithmetic, the outline itself moved 4 to 8 px inward
  gives a mask with less outline ink than the careful mark's on S5 and S6
  and about as much on S2, and leaves under 30 px of lettering. That is a
  best case nobody drew. A mechanical loop of 9 or 10 points did worse:
  about as much outline ink as the careful mark on S5 and S6, and the
  careful mark broke S6; 59 % or more on S2 (the diff review's figures,
  above). *Known against it:* the loop has to stay a few px off the
  outline's ink all the way round, and the strokes meet the outline on 5
  to 12 % of its length. *Not
  known:* what the cleaned page looks like, and whether a person keeps
  a loop inside 14 to 56 px of room without zooming, or how many points such a
  loop needs: ten were not enough on S2 in the one try made. Cost: the same
  pages, scripts and readers; new loops by an agent with the tool
  refusing a loop that leaves the balloon, and yours beside them if you
  will draw some (about ten minutes); no paid call; about five minutes
  of machine time (`times.log`: 288.8 s in all here). If it fails, O-1.

Not an option: lettering the English without erasing. English set over
Japanese is not a page, and placing it by hand elsewhere is the typeset
editing §5 rules out ("a hand mark says where Japanese is, not where or
how the English is set").

**Recommendation: O-4, once, and O-1 if it fails.** It tests the mark
the epic meant, costs no money, and a failure would be a clear end. O-3
is not recommended: the pages already say its rule leaves the
lettering. O-2 ships a result the sheets show. A box is out for
balloons like these whatever is chosen: it cannot hold the lettering
without the outline. Whatever is chosen, drop J and K.

### Questions for the user (at most three)

- **Q-1 - After the two sheets: what happens to marking by hand?**
  (a) **Recommended:** one more free test, of a loop kept inside the
  outline (O-4); nothing is built before it. (b) Stop; missed balloons
  stay with your image editor (O-1). (c) Build it as it is and redraw
  outlines yourself (O-2). (d) Test a mask rule that tries to spare the
  outline (O-3); not recommended.
- **Q-2 - Drop the "Translate this line" button for marked balloons?**
  **Recommended: yes.** The app read none of the seven lines. You would
  type the English, as in the free path.

### Follow-ups proposed (none is filed by this story)

- **FU-1 (spike) - A loop kept inside the outline, under K.** *Would
  write:* `docs/wiki/audits/MT-<n>-hand-mark-inside-outline.md`.
  *Evidence:* "What was not tested"; the first column of sheet 1. Only
  if Q-1 is (a).
- **FU-2 (docs) - EPIC-14 without J and K.** *Would write:*
  `docs/backlog/epics/EPIC-14.md`, and the sentence on the optional
  button in `docs/wiki/product-brief.md` §4 feature 4. *Evidence:*
  verdict (4), E-5. Only on the user's answer to Q-2.

### p020 and other pages

**Prediction, not measured:** p020's う is joined to its outline
(MT-189), so a mark that runs over the outline there would be
expected to cost it as it does here, and a loop kept inside it would
still take the outline within 6 px of where the stroke joins. What
that looks like after a clean is not known for p020 or for any page. No page of the benchmark chapter was opened.

## Evidence

### E-1 The shapes, the freezes and the order (AC-1, AC-6's control, AC-7; DV-1)

**The shapes were drawn by an agent (the drawer), under Contract C-2,
and an agent's rough shape is not a user's hand. C-2 asked for shapes
kept inside the outline, and on S2, S5 and S6 none was ("What was not
tested").** It worked from a
picture of the whole page at half size under a 100 px grid, wrote all
fourteen before seeing any drawn, looked once, and could rewrite a
shape once. It was given nothing of MT-189's marks, overlays or crops.
Six were rewritten after the look: S1 box, S1 loop, S2 loop, S3 loop,
S6 loop, S7 loop (`seal-shapes.txt`). Pictures of each on its page:
`draw\views\final-<page>.png` (first points: `look1-<page>.png`).
Points in page px, `x,y`:

| shape | points | first points, where rewritten |
|---|---|---|
| S1 box | `420,140 700,700` | `460,140 700,700` |
| S1 loop | `440,160 600,140 700,160 700,440 700,700 480,700 460,480 420,320` | `460,160 600,140 700,160 700,440 700,700 480,700 460,420` |
| S2 box | `880,120 1340,1800` | as first written |
| S2 loop | `1140,100 1340,300 1340,1240 1180,1820 980,1820 960,1680 980,1240 880,660 900,540 1100,360` | `1120,120 1340,300 1340,1240 1260,1480 1180,1820 1000,1820 1000,1240 880,660 900,560 1100,360` |
| S3 box | `1200,100 1360,680` | as first written |
| S3 loop | `1200,120 1360,100 1360,300 1360,600 1340,680 1220,680 1220,500 1220,300` | `1200,120 1340,100 1360,300 1360,600 1340,680 1260,680 1220,500 1220,300` |
| S4 box | `960,1240 1120,1820` | as first written |
| S4 loop | `1080,1220 1120,1380 1120,1560 1100,1820 1020,1820 980,1560 960,1440 1040,1240` | as first written |
| S5 box | `180,1060 300,1420` | as first written |
| S5 loop | `220,1060 300,1100 300,1300 280,1420 200,1420 180,1300 180,1140` | as first written |
| S6 box | `680,140 820,480` | as first written |
| S6 loop | `780,140 820,200 820,300 800,480 720,480 700,400 680,260 720,160` | `780,140 820,200 820,300 800,480 740,480 700,320 680,260 720,160` |
| S7 box | `720,60 880,680` | as first written |
| S7 loop | `720,60 860,60 880,280 860,500 840,680 740,680 720,500 720,280` | `720,60 860,60 880,280 860,500 840,680 760,680 720,500 720,280` |

How rough each came out (`rough.log`; the shapes are an agent's):

| shape | points | area px (the filled marks' px) | area over the filled marks / over the reference | letter ink outside it, first / final points | edge to lettering, least / median px | outline ink inside it |
|---|---|---|---|---|---|---|
| S1 box | 2 | 157,641 (72,469) | 2.18 / 1.60 | 2,754 px (7.40 %) / 58 px (0.16 %) | 0.0 / 27.2 | no inked outline |
| S1 loop | 8 | 138,801 (72,469) | 1.92 / 1.41 | 3,556 px (9.55 %) / 2,092 px (5.62 %) | 0.0 / 20.0 | no inked outline |
| S2 box | 2 | 774,941 (186,105) | 4.16 / 3.17 | 0 px (0.00 %) / 0 px (0.00 %) | 10.0 / 113.6 | 9540 of 11574 |
| S2 loop | 10 | 560,241 (186,105) | 3.01 / 2.29 | 1,067 px (1.04 %) / 2,083 px (2.03 %) | 0.0 / 53.2 | 7819 of 11574 |
| S3 box | 2 | 93,541 (33,583) | 2.79 / 2.03 | 8 px (0.05 %) / 8 px (0.05 %) | 0.0 / 44.8 | no line drawn |
| S3 loop | 8 | 81,691 (33,583) | 2.43 / 1.77 | 370 px (2.41 %) / 288 px (1.88 %) | 0.0 / 33.4 | no line drawn |
| S4 box | 2 | 93,541 (33,424) | 2.80 / 1.84 | 84 px (0.45 %) / 84 px (0.45 %) | 0.0 / 34.7 | 3090 of 4951 |
| S4 loop | 8 | 69,231 (33,424) | 2.07 / 1.36 | 970 px (5.15 %) / 970 px (5.15 %) | 0.0 / 22.4 | 2027 of 4951 |
| S5 box | 2 | 43,681 (14,117) | 3.09 / 1.77 | 447 px (5.57 %) / 447 px (5.57 %) | 0.0 / 26.2 | 2049 of 3262 |
| S5 loop | 7 | 38,061 (14,117) | 2.70 / 1.54 | 750 px (9.34 %) / 750 px (9.34 %) | 0.0 / 21.0 | 1799 of 3262 |
| S6 box | 2 | 48,081 (11,805) | 4.07 / 2.41 | 0 px (0.00 %) / 0 px (0.00 %) | 15.0 / 39.9 | 1830 of 2005 |
| S6 loop | 8 | 37,811 (11,805) | 3.20 / 1.89 | 256 px (3.84 %) / 0 px (0.00 %) | 0.0 / 29.3 | 1622 of 2005 |
| S7 box | 2 | 99,981 (41,625) | 2.40 / 1.75 | 137 px (0.64 %) / 137 px (0.64 %) | 0.0 / 32.0 | no line drawn |
| S7 loop | 8 | 88,341 (41,625) | 2.12 / 1.54 | 176 px (0.83 %) / 137 px (0.64 %) | 0.0 / 26.7 | no line drawn |

None is `as tight as a careful mark` (a median under 10 px); the
reference's own edge has a median of 9.5 to 14.9 px. S2's loop left
more lettering outside after its rewrite than before. Shapes that leave
lettering outside were measured as they are.

**The freezes.** Shapes sealed 13:55:01 (`shapes.tsv` `ad5ddd70...`).
Freeze 1, 14:02:08: the shapes, first points, outline lines, readings,
control boxes and the drawing tool, six files' sha256 in `freeze-1.txt`
(`shapes.tsv ad5ddd70`, `shapes-draft1.tsv b578196e`, `lines.tsv
16042acd`, `readings.tsv fa17221f`, `controls.tsv c1088f96`,
`tool/draw.py 54578b82`). The first clean began at 14:11:07 and the
first OCR read at 14:16:32 (`times.log`). Every script compared the
frozen files before running, 7 hash lines each time (the six and the
seal's), all equal, the last in `writer-sheets.log`. **No shape was drawn or changed after the
freeze.** Freeze 2, 14:18:48: every script, log, key and picture, 425
hashes. Freeze 3, 14:37:24: the readers' four files.

**The verdict strings** are in the story at commit `9f6da41`
(13:52:42), an ancestor of `HEAD`, earlier than the first run; the
story did not differ from it at either DV-1 (`dv1-after.log`). No
string was reworded after a result. `verdict.py` got one comment line
after the forms and the OCR had been seen and before the readers ran
(`readings.md`, CHANGE-1); the hash in freeze 2 is of the file with it.

*How it could be wrong.* The one look lets an agent correct a miss a
hand would not have made, or tighten: the first points are kept, and
the table shows the rewrites moved "letter ink outside" both ways. The
drawer's prompt held more than the Contract allows (below, "did not
hold"). Two of 425 hashes of freeze 2 no longer match: the two
`README.txt`, changed by the adjudication before the readers started
(`readme-amended.txt`, `writer-checks.log`).

### E-2 The reference, made again (AC-2; DV-2 a)

| | letter still ink | MT-189 | other ink of the zone lost (art too) | MT-189 |
|---|---|---|---|---|
| S1 | 347 | 347 | 920 | 920 |
| S2 | 402 | 402 | 505 | 505 |
| S5 | 132 | 132 | 429 | 429 |
| S6 | 24 | 24 | 379 | 379 |

Eight of eight equal (`ref.log`). Each reference was cleaned twice: the
two cleans differ in 0 px on all three pages. Every comparison below is
against this run.

*How it could be wrong.* Equality shows the scratch reproduces MT-189's
counts with MT-189's own copied functions; a mistake both share would
repeat.

### E-3 What each form costs, and the outline measure (AC-3; DV-2 b, c)

**The outline measure's controls, read before any rough form was
cleaned** (`ref.log`):

| control | wanted | got | |
|---|---|---|---|
| (a) S6's reference, the gap | 40 px or more (MT-189: about 50) | 6 px | **FAILS** |
| (a) S2's reference, the gap | 10 px or less | 8 px (the source's own is 8) | holds |
| (b) loose against reference, share lost, S5 | 3 times or more | 9.50 % to 43.35 %, 4.56 times | holds |
| (b) the same, S6 | 3 times or more | 16.91 % to 65.64 %, 3.88 times | holds |
| (c) MT-189's kept clean of S4, longest run lost in the lower right quarter | 8 px or more | 3 px | **FAILS** |

`MEASURE: judges nothing`. **What follows:** the gap, the lost length
and the share lost are printed below because AC-3 asks for them, and
they enter no verdict and rank nothing. The measure was never seen to
tell an outline a reader calls broken for 50 px from a whole one: both
readers call S6's reference broken, and it reports 6 px. The measurer
looked into the two failures (`diag.log`, not in the Contract): a
second count by distance gives the same 6 and 3; a point stays "on" for
any ink within 4 px, and 20 of 27 lost points on S6 and 7 of 12 on S4
are kept on by ink the cleaner drew or lettering left nearby. That
describes these two cases. It is not a repair, and no corrected measure
was tried. Control (b) held, so the measure does see a large loss; the
figures below are all large.

**The forms** (`forms.log`, `ref.log`; laid out by `tables.log`). The
shapes are an agent's. Compare within one balloon only. "Letter still
ink" counts letter pixels that are dark in the clean, so under W it
also counts dark the cleaner drew there. "Other ink lost" counts art as
well as outline.

**S1** (letter ink 37221, other ink of the zone 24007, no inked outline)

| form | mask area | letter ink outside | letter still ink | other ink lost (art too) | dark drawn on paper |
|---|---|---|---|---|---|
| reference | 98431 | 0 | 347 | 920 | 297 |
| box D K | 118022 | 0 | 0 | 7454 | 182 |
| box D W NOT ESTABLISHED | 157641 | 0 | 14887 | 3956 | 31842 |
| box L K | 120227 | 134 | 306 | 8123 | 389 |
| box L W | 157641 | 255 | 7916 | 4492 | 16190 |
| box R K | 119591 | 0 | 25 | 6903 | 727 |
| box R W | 157641 | 65 | 12032 | 4447 | 25366 |
| loop D K | 104104 | 436 | 820 | 5031 | 77 |
| loop D W | 138801 | 455 | 9861 | 3712 | 13765 |
| loop L K | 104456 | 570 | 1149 | 4577 | 206 |
| loop L W | 138801 | 691 | 3062 | 3151 | 2317 |
| loop R K | 108515 | 487 | 1145 | 6589 | 741 |
| loop R W | 138801 | 646 | 9150 | 4256 | 15178 |

**S2** (letter ink 102563, other ink of the zone 11797, outline ink 11574, line 3985 px)

| form | mask area | letter ink outside | letter still ink | other ink lost (art too) | dark drawn on paper | outline ink in mask | outline ink lost | gap | lost length |
|---|---|---|---|---|---|---|---|---|---|
| reference | 244152 | 0 | 402 | 505 | 119 | 1319 | 3.8 % | 8 | 15 |
| box D K | 232728 | 0 | 14 | 9745 | 363 | 10018 | 83.2 % | 1390 | 3147 |
| box D W | 774941 | 0 | 7 | 9601 | 1347 | 9844 | 81.9 % | 1347 | 3131 |
| box L K | 230303 | 0 | 0 | 9254 | 134 | 9144 | 78.3 % | 1421 | 3108 |
| box L W | 774941 | 0 | 64 | 9138 | 304 | 9016 | 76.6 % | 1362 | 2929 |
| box R K | 237552 | 0 | 27 | 10800 | 65 | 10986 | 92.3 % | 1294 | 3601 |
| box R W | 774941 | 0 | 21 | 10572 | 1006 | 10764 | 90.2 % | 1189 | 3352 |
| loop D K | 220121 | 1067 | 1695 | 7999 | 494 | 8544 | 68.2 % | 1093 | 2405 |
| loop D W | 560241 | 1805 | 5893 | 7795 | 3447 | 8225 | 66.5 % | 1012 | 2389 |
| loop L K | 218054 | 181 | 410 | 6981 | 660 | 7652 | 59.8 % | 1169 | 2234 |
| loop L W | 560241 | 632 | 1540 | 6876 | 1290 | 7385 | 58.6 % | 1062 | 2039 |
| loop R K | 222020 | 2505 | 4948 | 9175 | 68 | 9324 | 78.4 % | 1069 | 3002 |
| loop R W | 560241 | 3723 | 12006 | 8803 | 5618 | 9006 | 75.1 % | 693 | 2656 |

**S5** (letter ink 8026, other ink of the zone 16403, outline ink 3262, line 974 px)

| form | mask area | letter ink outside | letter still ink | other ink lost (art too) | dark drawn on paper | outline ink in mask | outline ink lost | gap | lost length |
|---|---|---|---|---|---|---|---|---|---|
| reference | 24655 | 0 | 132 | 429 | 252 | 1285 | 9.5 % | 0 | 0 |
| box D K | 41550 | 271 | 681 | 5043 | 206 | 2429 | 62.8 % | 344 | 518 |
| box D W | 43681 | 402 | 1712 | 3883 | 1959 | 2219 | 50.4 % | 33 | 174 |
| box L K | 42088 | 306 | 793 | 3905 | 273 | 1860 | 42.2 % | 359 | 359 |
| box L W | 43681 | 442 | 1387 | 3358 | 901 | 1601 | 35.3 % | 67 | 176 |
| box R K | 41290 | 271 | 649 | 4956 | 322 | 2647 | 72.3 % | 225 | 563 |
| box R W | 43681 | 385 | 2624 | 2637 | 4151 | 2557 | 50.7 % | 96 | 177 |
| loop D K | 36185 | 549 | 909 | 3816 | 349 | 2275 | 52.9 % | 324 | 381 |
| loop D W | 38061 | 710 | 1529 | 3255 | 998 | 2024 | 46.8 % | 48 | 184 |
| loop L K | 36510 | 689 | 1168 | 3227 | 265 | 1451 | 34.6 % | 271 | 309 |
| loop L W | 38061 | 880 | 1393 | 2977 | 575 | 1214 | 32.9 % | 42 | 166 |
| loop R K | 35555 | 440 | 731 | 3399 | 455 | 2442 | 62.0 % | 219 | 478 |
| loop R W | 38061 | 590 | 2308 | 2114 | 3220 | 2347 | 48.5 % | 73 | 147 |
| loose (control) | 38886 | 0 | 189 | 2320 | 1182 | 2478 | 43.3 % | 31 | 71 |

**S6** (letter ink 6668, other ink of the zone 4619, outline ink 2005, line 829 px)

| form | mask area | letter ink outside | letter still ink | other ink lost (art too) | dark drawn on paper | outline ink in mask | outline ink lost | gap | lost length |
|---|---|---|---|---|---|---|---|---|---|
| reference | 19955 | 0 | 24 | 379 | 188 | 927 | 16.9 % | 6 | 7 |
| box D K | 39987 | 0 | 0 | 3777 | 338 | 1900 | 87.8 % | 310 | 626 |
| box D W | 48081 | 0 | 75 | 3528 | 634 | 1849 | 83.5 % | 83 | 437 |
| box L K | 39550 | 0 | 18 | 3733 | 274 | 1900 | 89.1 % | 185 | 625 |
| box L W | 48081 | 0 | 106 | 3356 | 518 | 1849 | 84.8 % | 140 | 462 |
| box R K | 40168 | 0 | 0 | 3674 | 301 | 1889 | 87.9 % | 317 | 616 |
| box R W | 48081 | 0 | 117 | 3373 | 650 | 1809 | 81.7 % | 121 | 419 |
| loop D K | 34046 | 0 | 1 | 3142 | 227 | 1792 | 80.6 % | 319 | 503 |
| loop D W | 37811 | 0 | 86 | 2845 | 446 | 1695 | 73.5 % | 57 | 324 |
| loop L K | 33858 | 0 | 24 | 3229 | 158 | 1868 | 86.8 % | 188 | 634 |
| loop L W | 37811 | 0 | 106 | 2740 | 418 | 1817 | 82.0 % | 121 | 466 |
| loop R K | 33337 | 11 | 21 | 2709 | 198 | 1347 | 50.6 % | 312 | 329 |
| loop R W | 37811 | 85 | 230 | 2507 | 388 | 1217 | 45.2 % | 180 | 264 |
| loose (control) | 31603 | 0 | 246 | 1740 | 722 | 1764 | 65.6 % | 94 | 255 |

**Two cleans of every form.** 48 forms compared; the balloon's own
counts differ for 1: **S1 box D W, `not established`** (letter still
ink 14,887 and 14,886; the two cleans differ in 322 px of the page by 1
level). Its row above is the first clean's. S1 has no outline, so no
line of verdict (1) rests on it. Ten other cleans of the 36 differ somewhere
on the page, by 1 to 113 px of 1 level, with the balloon's counts the
same, which voids nothing (`forms.log`).

**Kept for each form** in `D:\bench\review\mt194\forms\`:
`<balloon>-source.png`, `<balloon>-<form>-mask.png`, `-clean.png` and
`-lost.png` (lost lettering pale blue, other lost ink red); the whole
cleaned pages in `cleans\`.

*How it could be wrong.* The outline line is the drawer's, and its
controls failed, so every outline figure here could be off in ways
nobody characterised. The counts come from unreviewed scratch code;
what stands behind them is E-2's equality and the two cleans.

### E-4 The outline and the lettering, by two readers (AC-4; DV-3 a)

Each reader had 45 pictures under shuffled names (the source, the
lost-ink picture and the cleaned crop side by side, with a 50 px bar):
16 forms as drawn, 24 moved forms of S2, S5 and S6, three references,
two loose. S1's moved forms were not read; their lettering is given by
the count alone (E-3).

**Are the readers valid?** Yes, both, by AC-4's control: each classes
both loose crops `broken` and S2's reference `continuous`
(`verdict.log`, in DV-3 a). S6's reference: A broken 50 px, B broken
46 px, MT-189 "broken for about 50 px": no difference.

**How far they agree.** The same class on 45 of 45. That is less than
it sounds: 39 of the 45 are `broken` for both, so the set gave little
chance to differ; the two `continuous` and the four `none` also match.
On lengths, of the 39 broken pictures 17 are within 10 % and 32 within
25 %; on S2 under W reader B gives a third of reader A's length
(1,050 to 1,230 px against 2,200 to 4,000), because B counts some of
the faint grey lines the cleaner drew as outline redrawn and A does not
(`writer-recount.log`). The writer's eye is with A there
(`writer-notes.md`). No verdict turns on it. **They differ from the
measure** on one picture: S6's reference, broken beside a gap of 6 px.

Class, broken px, and the lettering (`gone` is exactly "lettering
gone"; `LEFT` is anything else). **Where each break lies and what is left,
in each reader's own words, is in `verdict.log`** under "every class
of every reader", one line a picture; it is not repeated here.
The worse class is the one a verdict uses; here they are the same.

| picture | reader A (its name) | reader B (its name) | lettering, A | lettering, B |
|---|---|---|---|---|
| S1 box D K | none (`r13`) | none (`r33`) | LEFT | LEFT |
| S1 box D W | none (`r20`) | none (`r20`) | gone | gone |
| S1 loop D K | none (`r01`) | none (`r10`) | LEFT | LEFT |
| S1 loop D W | none (`r33`) | none (`r21`) | LEFT | LEFT |
| S2 reference | continuous (`r07`) | continuous (`r01`) | LEFT | gone |
| S2 box D K | broken 3500 px (`r09`) | broken 2850 px (`r06`) | gone | gone |
| S2 box D W | broken 3800 px (`r27`) | broken 1100 px (`r17`) | gone | gone |
| S2 loop D K | broken 2600 px (`r42`) | broken 2030 px (`r26`) | LEFT | LEFT |
| S2 loop D W | broken 2650 px (`r19`) | broken 1230 px (`r44`) | LEFT | LEFT |
| S2 box L K | broken 3350 px (`r37`) | broken 2880 px (`r32`) | gone | gone |
| S2 box L W | broken 3400 px (`r03`) | broken 1080 px (`r37`) | gone | gone |
| S2 box R K | broken 4050 px (`r28`) | broken 3240 px (`r45`) | gone | gone |
| S2 box R W | broken 4000 px (`r08`) | broken 1110 px (`r30`) | gone | gone |
| S2 loop L K | broken 2300 px (`r40`) | broken 1940 px (`r36`) | LEFT | LEFT |
| S2 loop L W | broken 2200 px (`r31`) | broken 1130 px (`r04`) | LEFT | LEFT |
| S2 loop R K | broken 3300 px (`r29`) | broken 2800 px (`r29`) | LEFT | LEFT |
| S2 loop R W | broken 3500 px (`r39`) | broken 1050 px (`r05`) | LEFT | LEFT |
| S5 reference | continuous (`r21`) | continuous (`r42`) | gone | gone |
| S5 loose (control) | broken 155 px (`r04`) | broken 125 px (`r38`) | gone | gone |
| S5 box D K | broken 560 px (`r05`) | broken 545 px (`r27`) | LEFT | LEFT |
| S5 box D W | broken 430 px (`r02`) | broken 400 px (`r11`) | LEFT | LEFT |
| S5 loop D K | broken 365 px (`r38`) | broken 350 px (`r13`) | LEFT | LEFT |
| S5 loop D W | broken 325 px (`r24`) | broken 230 px (`r25`) | LEFT | LEFT |
| S5 box L K | broken 400 px (`r36`) | broken 355 px (`r43`) | LEFT | LEFT |
| S5 box L W | broken 240 px (`r17`) | broken 190 px (`r24`) | LEFT | LEFT |
| S5 box R K | broken 700 px (`r45`) | broken 640 px (`r15`) | LEFT | LEFT |
| S5 box R W | broken 560 px (`r12`) | broken 505 px (`r41`) | LEFT | LEFT |
| S5 loop L K | broken 360 px (`r34`) | broken 320 px (`r39`) | LEFT | LEFT |
| S5 loop L W | broken 240 px (`r18`) | broken 210 px (`r19`) | LEFT | LEFT |
| S5 loop R K | broken 690 px (`r32`) | broken 640 px (`r23`) | LEFT | LEFT |
| S5 loop R W | broken 560 px (`r35`) | broken 480 px (`r14`) | LEFT | LEFT |
| S6 reference | broken 50 px (`r10`) | broken 46 px (`r02`) | gone | gone |
| S6 loose (control) | broken 475 px (`r15`) | broken 450 px (`r40`) | gone | gone |
| S6 box D K | broken 650 px (`r43`) | broken 665 px (`r34`) | gone | gone |
| S6 box D W | broken 570 px (`r06`) | broken 485 px (`r22`) | gone | gone |
| S6 loop D K | broken 580 px (`r41`) | broken 575 px (`r09`) | gone | gone |
| S6 loop D W | broken 450 px (`r11`) | broken 410 px (`r07`) | LEFT | gone |
| S6 box L K | broken 650 px (`r16`) | broken 655 px (`r28`) | gone | gone |
| S6 box L W | broken 590 px (`r44`) | broken 570 px (`r18`) | gone | gone |
| S6 box R K | broken 640 px (`r14`) | broken 635 px (`r08`) | gone | gone |
| S6 box R W | broken 525 px (`r30`) | broken 450 px (`r16`) | gone | gone |
| S6 loop L K | broken 640 px (`r26`) | broken 668 px (`r03`) | gone | gone |
| S6 loop L W | broken 570 px (`r25`) | broken 550 px (`r35`) | gone | gone |
| S6 loop R K | broken 345 px (`r22`) | broken 345 px (`r12`) | LEFT | LEFT |
| S6 loop R W | broken 180 px (`r23`) | broken 160 px (`r31`) | LEFT | LEFT |

**What the cleaner left inside the balloon that is not lettering**
(the adjudication, below; each reader's `other.tsv`, which `verdict.py`
does not read), beside E-3's "letter still ink" for the same form:

| picture | letter still ink, px | reader A's `other.tsv` (what; where) | reader B's `other.tsv` (what; where) |
|---|---|---|---|
| S1 box D K | 0 | - | faint grey smudged dots; along the top and left edges, where the drawing was |
| S1 box D W | 14,887 | grey texture of vertical streaks and fine weave, with three or four small bright coloured (green and pink) specks; the whole area from top to bottom and side to side, paler at the left edge; specks at upper right and at left about 190 px below the top | dense grey noisy texture, with small bright coloured spots; over the whole white area where the lettering was; coloured spots at the upper right and at the left |
| S1 loop D K | 820 | - | grey smudged dots; top left corner, where the drawing at the top was, and very faintly at the top right |
| S1 loop D W | 9,861 | grey texture of vertical streaks and fine weave, with a few small bright coloured (green, yellow) specks; the right three quarters of the area from top to bottom, the left quarter left white; specks at upper right and at left about 190 px below the top | dense grey noisy texture, with small bright coloured spots; most of the white area, all but a strip at the left; coloured spots at the upper right, upper middle and left |
| S2 reference | 402 | - | - |
| S2 box D K | 14 | - | - |
| S2 box D W | 7 | faint blurred grey lines in a new shape (a spike, long lines meeting at the bottom, a slanting line at the right); upper part, right middle, and lower third | - |
| S2 loop D K | 1,695 | - | - |
| S2 loop D W | 5,893 | blurred grey lines not on the old outline, and a small grey tangle; lines along the left side top and bottom and one slanting line at the lower right; tangle at the lower left corner | grey smudges and faint flecks and streaks; beside the remains of the first letter; upper middle and right; a grey smudge at the bottom left corner |
| S2 box L K | 0 | - | - |
| S2 box L W | 64 | faint blurred grey lines in a new shape (a spike, two long lines meeting); upper part (spike between the top slopes) and lower third (two lines running to the bottom), one short one at right middle | - |
| S2 box R K | 27 | - | - |
| S2 box R W | 21 | faint blurred grey lines in a new shape (a spike, long lines meeting at the bottom, two wavy lines by the right edge); upper part, right edge at upper middle, and lower third | very faint grey specks and streaks; upper middle, between the two sides |
| S2 loop L K | 410 | - | - |
| S2 loop L W | 1,540 | blurred grey lines not on the old outline; one slanting line across the lower right to the bottom, short marks at the lower left corner and on the right edge near 1140 and 1300 px | small grey smudges; by the bottom left corner and at the right corner two thirds down |
| S2 loop R K | 4,948 | - | - |
| S2 loop R W | 12,006 | blurred grey lines not on the old outline, and a pale grey patch; two long lines crossing in the lower half, short pieces at the left and right edges; the patch at the upper right beside the remaining stroke | grey smear, short dark dashes and stray slanting lines; to the right of and below the remains of the first letter; slanting lines inside the lower left and the right side |
| S5 reference | 132 | thin straight line, a background line carried across; across the inside just above the bottom tail | a thin slanting line; across the balloon just above the tail, from the lower right side to the lower left side |
| S5 loose (control) | 189 | faint dotted and diagonally streaked tone, and a background line carried across; tone in the upper third below the spike and in the lower third; the line crosses just above the tail | dark hatched patch, light slanting hatching and faint lines; dark patch at the upper right corner; light hatching through the upper and middle part; slanting line across above the tail, with a few short dark strokes at its left |
| S5 box D K | 681 | a background line carried on across the balloon, and a short new stroke beside it; just above the bottom tail, from the lower left edge up to the lower right corner | slanting line, faint grey hatching and a pale patch; line across the balloon above the tail; hatching at the left; pale patch by the upper right line |
| S5 box D W | 1,712 | screen-tone-like texture of dots and diagonal hatching, with faint drawn lines continued from the background; the whole inside, top shoulder to bottom tail | cross-hatched grey texture, dark smears and stray lines; all of the balloon below the first letter's upright; a slanting dark band by the upper right |
| S5 loop D K | 909 | thin line, a background line carried across, and a short new stroke beside it; across the inside just above the bottom tail | slanting grey lines and faint hatching; lower part, a line running across to the right side above the tail; hatching fades in where the left side was |
| S5 loop D W | 1,529 | diagonal hatching and dotted tone, with background lines carried across; the whole inside, denser on the left; lines above the tail | grey hatching, zigzag broken line and slanting lines; all of the balloon below the first letter; zigzag down the middle; slanting line across the lower part |
| S5 box L K | 793 | thin lines, background lines carried across, and a short new stroke beside them; across the inside just above the bottom tail | a slanting line and faint hatching; line across the balloon just above the tail; hatching at the lower left |
| S5 box L W | 1,387 | diagonal hatching and dotted tone on the left half, a grey shaded patch under the remaining stroke, background lines carried across; hatching down the left half of the inside; grey patch at the upper middle; lines above the tail | grey hatching, thin vertical line, slanting lines and a grey patch; left half of the balloon for its whole length; vertical line down the middle; slanting lines across the lower part; patch beside the first letter's upright |
| S5 box R K | 649 | thin line, a background line carried across, and a short new stroke beside it; across the inside just above the bottom tail | slanting line across, and hatching fading in; line across the balloon just above the tail; hatching along the left side |
| S5 box R W | 2,624 | screen tone of dots and diagonal hatching, dark in the upper half and lighter below, with background lines carried across; the whole inside from the shoulders down to the tail | dark and light hatched texture with straight and curved lines, like the room behind continued; all of the balloon from the first letter's upright down to the tail |
| S5 loop L K | 1,168 | thin lines, background lines carried across, and a short new stroke beside them; across the inside just above the bottom tail | a slanting thin line and faint hatching; line across the balloon just above the tail; hatching at the lower left |
| S5 loop L W | 1,393 | diagonal hatching and dotted tone, background lines carried across; hatching down the left half of the inside; lines above the tail | grey hatching, thin broken vertical lines and slanting lines; left half of the balloon for its whole length; vertical lines down the middle; slanting lines across the lower part |
| S5 loop R K | 731 | thin line, a background line carried across; across the inside just above the bottom tail | a slanting thin line, and hatching fading in; line across the balloon just above the tail; hatching along both sides |
| S5 loop R W | 2,308 | screen tone of dots and diagonal hatching, dark in the upper half and lighter below, with background lines carried across; the whole inside from the shoulders down to the tail | dark and light hatched texture with straight lines, like the room behind continued; all of the balloon from the first letter's upright down to the tail |
| S6 reference | 24 | thin faint horizontal line, the horizon carried across; across the inside about 145 px below the top | a thin grey horizontal line, and faint grey dashes lower down; line right across the balloon in its upper third, level with the shelf edge; dashes near the bottom right |
| S6 loose (control) | 246 | the background scene drawn on across the balloon: dotted tone with scribbly marks, shelf lines, a white box face with a smeared black panel; the inside from the horizon line down to the tail | dot-screen texture, horizontal lines, a pale row of boxes and a dark square, as if the kitchen ran across; all of the balloon from the shelf edge down to the tail |
| S6 box D K | 0 | - | thin grey horizontal lines; across the balloon just above the tail, continuing the worktop |
| S6 box D W | 75 | dotted tone and horizontal background lines carried across, faint and streaky; the lower two thirds of the inside, from the horizon line down to the tail | dot-screen texture and horizontal black and grey lines, as if the kitchen ran across; all of the balloon from the shelf edge down to the tail; a faint dashed line between the upper corners |
| S6 loop D K | 1 | - | a very faint grey dashed horizontal line; a short stray stroke; line across the balloon in its upper third, at the shelf edge; stroke at the upper left corner |
| S6 loop D W | 86 | dotted tone, diagonal streaks and faint background lines carried across; the inside from the horizon line down to the tail | dot-screen texture, grey horizontal lines and sketchy strokes, as if the kitchen behind showed through; whole middle and lower part, from the upper third down to the tail; small stray marks at the upper left corner |
| S6 box L K | 18 | - | grey and black horizontal lines; right across the balloon in its upper third, continuing the shelf edge; across it just above the tail |
| S6 box L W | 106 | the background scene drawn on faintly across the balloon: pale dotted tone, shelf and counter lines; the inside from the horizon line down to the tail | dot-screen texture and horizontal black and grey lines, as if the kitchen ran across; all of the balloon from the shelf edge down to the tail |
| S6 box R K | 0 | - | a stray dark stroke and faint grey horizontal lines; stroke at the upper left corner; lines across the balloon just above the tail |
| S6 box R W | 117 | the background scene drawn on across the balloon: dotted tone, shelf lines, a white box face, small dark specks; and a thick horizontal line; scene from the horizon line down to the tail; the line at the upper left corner, about 112 px below the top | dot-screen texture, horizontal grey and black lines, small dark flecks; whole middle and lower part below the shelf edge; a stray horizontal line joining the upper corners, with streaks at the left end and a fleck above it |
| S6 loop L K | 24 | - | grey sketchy horizontal lines, continuing the shelf edge and the worktop; right across the balloon in its upper third, and across it just above the tail |
| S6 loop L W | 106 | the background scene drawn on across the balloon: dotted tone, shelf lines, a white box face, small dark specks; the inside from the horizon line down to the tail | dot-screen texture, sketchy horizontal lines and small dark flecks, as if the kitchen ran across; all of the balloon from the shelf edge down to the tail |
| S6 loop R K | 21 | - | - |
| S6 loop R W | 230 | thin faint horizontal line, the horizon carried across, and very faint dotted tone below it; across the inside about 147 px below the top; tone in the middle third | thin curved line, faint dashed horizontal line, faint specks; curve joining the two leftover ends at the lower left; dashed line across the balloon at the shelf edge |

Reader A wrote a line for 30 of the 45 pictures, reader B for 35.

Under W, reader A records texture, tone or lines drawn across the
inside on all eight forms as drawn, and reader B on seven (not S2's
box, where it counted the grey lines as outline redrawn). Under K, as drawn,
they record at most thin lines carried across, faint hatching or smudges. **So verdict (2) does not say the
balloon's inside is clean, and "lettering gone" under W on S1 is true
of a panel filled with grey.**

**The adjudication** (before either reader started, without sight of
any result): `lettering gone` means none of the printed strokes can
still be seen; something the cleaner drew in their place is not
lettering left, goes in `other.tsv`, and does not count against
`build`; a mark the reader cannot tell from a remnant is counted as
lettering left. No criterion and no verdict string changed. Both
READMEs gained the same two paragraphs (`readme-amended.txt`).

**What limits the readers, said plainly.**

- They are two models, not two people, and neither is the user.
- Both could see that the same balloons repeat, and that some removals
  follow the strokes and others fill a block (`measuring-report.md`).
  So a class given to one picture may lean on another of the same
  balloon, although each was told to judge each by itself.
- The orchestrator reports that reader B's background text named the
  story's title, which says what the study is about.
- Reader A judged 17 of the 45 without enlarging them (`read\A-zoom\`
  holds enlargements of 28).
- Reader B says its lengths are estimates. It took them with a script
  of its own along a traced outline (`read\B-zoom\len.py`,
  unreviewed). Reader A calls its S5 loose figures "rough".
- The writer looked at all sixteen forms as drawn beside the
  references and would give no better class on any (`writer-notes.md`).
  It had read the readers' notes first.

*How it could be wrong.* Both readers could share a bias toward
`broken` on a set that is mostly broken; the control guards the other
side only with S2's reference. A length read off a picture is an
estimate, and the thresholds it is held to (30 px, 10 px) are far below
every difference found (364 px at least).

### E-5 What the OCR reads (AC-5; DV-3 b, c)

**The readings are one agent's (the drawer's), from an enlargement of
the picture; not a Japanese reader's and not the user's.** Frozen in
freeze 1 with their alternatives (`draw\readings.tsv`). The crop is the
shipped one (`transcribe_page_regions`: the shape's bounding box,
padded 4 px), on the source page, so the mask rule does not enter. The
score is `1 - lev / max length` after the shipped normalisation, best
over the reading and its alternatives.

Controls (`ocr.log`): (a) three balloons of printed lettering, each
under the drawer's box: `reads`, 1.000, three of three. (b) Each
balloon's box on a place with no lettering: `does not read`, 0.000,
seven of seven. Each printed text against the other two readings: six
pairs, highest 0.500, none `reads`.

Text returned, score, class (`ocr.log`; laid out by `tables.log`):

| | reading | box D | box L | box R | loop D | loop L | loop R | empty place |
|---|---|---|---|---|---|---|---|---|
| S1 | おひけええなすってええ | この辺はまた、 0.000 does not read | このままで、 0.000 does not read | おひゃああ... (127 characters) 0.016 does not read | この辺はまた、 0.000 does not read | このままで、 0.000 does not read | おひゃああ... (127 characters) 0.016 does not read | それは、 0.000 |
| S2 | オギャアアァァァ | キャラ 0.125 does not read | キャラ 0.125 does not read | キャラ 0.125 does not read | キャラ 0.125 does not read | キャラ 0.125 does not read | キャラ 0.125 does not read | それは、 0.000 |
| S3 | ふぬあぁああぁぁ | にゃあぁあぁぁ 0.625 reads in part | にゃあぁあぁぁ 0.625 reads in part | にゃあぁあぁぁぁ 0.625 reads in part | にゃあぁあぁぁ 0.625 reads in part | にゃあぁあぁぁ 0.625 reads in part | にゃあぁあぁぁぁ 0.625 reads in part | ．．．．．．．．．．．． 0.000 |
| S4 | オギャアァァ | ！ＴＴ 0.000 does not read | しかし、 0.000 does not read | しかし、 0.000 does not read | キャエ 0.200 does not read | キャエ 0.200 does not read | しかし、 0.000 does not read | それは、 0.000 |
| S5 | オギャアァ | これで 0.000 does not read | これで 0.000 does not read | すれて 0.000 does not read | これで 0.000 does not read | これで 0.000 does not read | すれて 0.000 does not read | それは、 0.000 |
| S6 | オギャアァ | それって 0.000 does not read | それぞれ 0.000 does not read | それってね 0.000 does not read | それって 0.000 does not read | それぞれ 0.000 does not read | それってね 0.000 does not read | ．．．．．．．．．．．． 0.000 |
| S7 | ぬあぁあぁぁ | ねああぁぁ 0.833 reads in part | ねああああ 0.667 reads in part | ねああぁぁ 0.833 reads in part | ねああぁぁ 0.833 reads in part | ねああああ 0.667 reads in part | ねああぁぁ 0.833 reads in part | ．．．．．． 0.000 |

In all six columns: `reads` 0, `reads in part` 2, `does not read` 5.
No `drawn-out` flag was needed: nothing reached `reads`.

**S3's reading.** The frozen reading is `ふぬあぁああぁぁ`. The
orchestrator noted before any run that the lettering seems to hold a
small ん (`ふんぬあぁあぁぁぁ`; `orchestrator-note-1.txt`), and the
writer sees it on the crop too. S3 is scored against the frozen
reading. **Against the other reading, labelled and entering no class:**
0.556 as drawn and moved left, 0.667 moved right. Both are `reads in
part` either way, so **no class and no verdict changes**.

*How it could be wrong.* The readings could be wrong (S3's shows one
is, by a sign), and five of the seven are the same word, so this is
nearer three kinds of line than seven. The crop is a tall thin box
stretched to a square, as shipped; another crop was not tried. The
printed controls are 170 to 190 px tall; the brushed crops are 360 to
1,680 px tall, so the controls prove the script and not a crop of this
size. Against the crop being at fault: in MT-189's stored run the
shipped OCR, on the detector's own regions, read S3 as
`にゃあぁあぁぁぁ`, S4 as a run of long marks and S7 as `やああああ`
(diff review, `review\db.py`, the stored project read-only; the writer
did not open it).

### E-6 The writer's look and recount

`writer-notes.md` was written before `## Decided`. The writer joined
the readers' notes to the keys without `verdict.py` and got the same 45
classes and the same differences from the reference as `verdict.log`
prints (for one form by hand, S5 box D K: A `r05` broken 560, B `r27`
broken 545). It recounted the K against W comparisons and the OCR
classes from the json the logs were printed from
(`writer-recount.log`).

*How it could be wrong.* The recount reads the same json as the logs,
so it checks the arithmetic of the verdict and not the measuring.

## What would have to be true for this to be wrong

- **For "every rough form is clearly worse":** both readers wrong in
  the same direction on twelve pictures by hundreds of px, with the
  writer's eye and the lost-ink pictures wrong with them. Or the
  shapes not being what a user draws: all of them cross the outline,
  and a loop kept inside it was not tested.
- **For "K does not spare an outline that is inside the shape":** the scratch's K not being
  EPIC-14's D-3. It is the ink at grey 128 or under inside the shape,
  grown 6 px; a rule with another threshold or a filter is another
  rule.
- **For "does not read":** the drawer's readings wrong on five of seven
  balloons, or the box a worse crop than a user's would be. The moved
  boxes read no better.
- **For the recommendation:** it is a judgement, and the first one
  made here (a mask rule, O-3) was wrong on evidence the pages already
  held. O-4 could fail too: a mask with little outline in it is not a
  clean outline, the cleaner may still break the line where strokes
  meet it, and a hand may not keep inside 14 px of room. O-1 would then
  have been the cheaper answer.

## What was not checked

- **A loop kept inside the outline**, by an agent or a hand.
- **A user's hand, at any zoom.** No person drew anything.
- **Any other kind of missed balloon**: a printed one (p075's three),
  a sign, lettering on art. Only large brushed lettering.
- **Any third mask rule**, any other threshold or growth for K, a
  brush, a click, a shape with holes.
- **A mark between the careful one and 12 px looser**, and loose on S2.
- **A measure of the outline that works.** None stood; the readers are
  the only judges.
- **Whether the typesetter can set a line in a balloon whose outline is
  gone**, and where it would put it.
- **Why the cleaner draws grey texture in a large hole.**
- **What a paid call returns** for any of these, and another OCR crop.
- **p020 or any page of the benchmark chapter.**
- **The writer did not check:** the 24 moved forms' pictures one by one
  (it read the readers' lines and the counts); the outline lines
  against the pages beyond the tool's own `linecheck`; `forms.py`,
  `ref.py` and `ocr.py` line by line against Contract C-4 to C-6 (it
  read `common.py`, `verdict.py` and `sheet.py`); what any other
  dispatch opened, beyond its prompt and report.

## Contract claims and report lines that did not hold

- **C-2 step 3, "keeping inside the balloon's outline where it has
  one", did not hold for any shape of the outlined three.** After the
  one look S5's shapes were left as first written and S6's loop was
  rewritten and still lies 86 % outside. By the diff review's reading
  of the file times the fourteen shapes were written in 45 s
  (`draw\views\half-*` 13:53:12, `shapes-draft1.tsv` 13:53:57). The
  writer saw the shapes crossing the outline (`writer-notes.md`) and
  did not weigh it against the drawing rule; the diff review did.
- **The outline measure** (C-5) failed controls (a) for S6 and (c).
  Planning had said (c) might; (a) was built on MT-189's one-eye "about
  50 px", which both readers confirm and the measure does not see.
- **The drawer's prompt held Contract C-10** (what the user's sheets
  show and the oracle partition, without its last line), by a cutting
  mistake of the orchestrator's (`orchestrator-note-1.txt`,
  `prompts\drawer.txt`). It names "a careful mark" and that MT-189
  exists, and holds no coordinate, picture or figure of the marks.
  C-3 said the drawer must not see this story. What it could have
  changed: the drawer knew its shapes would be shown beside a careful
  mark. The shapes came out rough by every figure of E-1.
- **S3's frozen reading** seems to lack a sign (E-5). No class changes.
- **C-7's README** did not say what to write when the lettering is gone
  and something else is drawn; adjudicated before the readers started.
- **`sheet-1.png` and `sheet-2.png` as `sheet.py` makes them** are
  3,725 and 2,454 px wide with 20 px captions, which a phone cannot
  show legibly. The writer laid the same pictures out again
  (`writer\user_sheets.py`; "Spike code"). `sheet.py` is unchanged.
- **AC-7 asks for the pages' hashes "after the last run".** The
  measurer's `dv1-after.log` was made at 14:19:22, before the readers,
  `verdict.py` and the sheets. The writer repeated its checks by hand
  at 14:48:50 (`writer-checks.log`) and did not run `dv1.sh` again.
- **Time.** 288.8 s of runs in all, against about 12 minutes expected
  and a stop at 30 (`writer-checks.log`).

## The user's two sheets

`D:\bench\review\mt194\sheet-1-phone.png` (1,500 x 3,001): S1, S2, S5
and S6, each as the page with the box and the loop, a careful mark, and
the four rough forms as drawn, erased outline in red. Its caption
says every box and loop was drawn across the outline and that a loop
kept inside it was not tried.
`D:\bench\review\mt194\sheet-2-phone.png` (1,500 x 2,064): the seven
boxes' crops, the reading, and what the app read. Their captions claim
nothing this audit does not. Red on sheet 1 is source outline ink that
is no longer ink; where the cleaner drew a new line on the old one it
is not red.

## Spike code

All of it is in `D:\bench\review\mt194\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. The directory is kept until the user's answer closes the
question.

- **`tool\draw.py`**: the drawer's only tool (page views, the look, the
  seal, the freeze).
- **`common.py`, `rough.py`, `ref.py`, `diag.py`, `forms.py`,
  `forms.sh`, `ocr.py`, `readset.py`, `tables.py`, `verdict.py`,
  `sheet.py`, `t.sh`, `queue.sh`, `freeze.sh`, `dv1.sh`**: the
  measuring, in the Contract's order; helpers copied from MT-189's
  scratch. `demo.py`, `demo.sh`, `try_verdict.py`: the trial on made-up
  pages.
- **`review\`**: the diff review's three read-only scripts (`geo.py`,
  `o3.py`, `db.py`) and its report; its figures are quoted above as its
  own.
- **`plan\`**: planning's text. **`read\A-zoom\`, `read\B-zoom\`**: the
  readers' own enlargements and reader B's `len.py`.
- **The writer's, in `writer\`:** `comp.py` (side-by-side pictures for
  its look, written to a session folder, not kept), `recount.py`,
  `user_sheets.py`, `assemble.py` and `splice.py` (which pasted tables
and log lines into this audit and the story), with the template and
  four small edit scripts beside them. None loads a model.

What a later story may take: the method (shapes frozen before any
clean; each form beside its own balloon's reference; lost ink painted
on the source; two blind readers with planted controls; a reading
frozen before the OCR runs).

What it must re-derive and must not take: every count; the outline
measure, which failed; the readers' classes as a test oracle; the
shapes as a stand-in for a hand; the readings as truth; and its own
tests, written first.

## Stories filed

None. FU-1 and FU-2 are proposals; each is the user's to accept.
