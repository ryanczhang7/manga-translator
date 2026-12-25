# Whether a loop kept inside the outline cleans a missed balloon - MT-195, the last test of the hand mark

Spike MT-195 (EPIC-14). Written 2026-12-25 by **the writer**, a
`lead-po` dispatch (planned `fable`, resolved `claude-fable-5-2`, no
override seen), which did not plan, draw, measure, rule or read. The
others, each from a prompt in `D:\bench\review\mt195\prompts\`: planner,
drawer, adjudicator and reader A (`lead-po`, `claude-fable-5-2`);
measurer (`feature-developer`, `claude-opus-5-6`); reader B
(`mutation-tester`, `claude-opus-5-6` as it reported; no file records
it).

**This audit stands on `docs/wiki/audits/MT-194-rough-hand-mark.md` and
does not repeat it**: the balloons, the reference ("a careful mark"),
the names and the method are there. Every log named is in
`D:\bench\review\mt195\out\`; read `ref.log` and `forms.log` with
`grep -a`.

**Before any number.**

1. **No loop was drawn by a person.** The user was asked and answered
   "Go ahead without me". Every loop is an agent's; J1 and J2 are that
   loop shaken by a rule planning made up. **The shake is a guess. What
   a real hand would do is not established by this test, whatever the
   verdict.** That stands beside every figure below.
2. **Four balloons of one series by one artist**, all large brushed
   lettering whose strokes meet the outline.
3. **The judges are two readers that are models, and one count.**
   Several classes the verdict turns on rest on gaps of 4 to 14 px or
   on specks that the reader itself called unsure. Each is marked where
   it decides a line.
4. **The verdict rule was fixed before any loop was drawn**, asks that
   all four balloons pass under one rule, and was not changed.

**Names.** **D** the agent's loop as drawn; **J1** D shaken by the
fixed rule ("steady hand"); **J2** shaken twice as much ("hurried
hand"). **K** erases the ink inside the loop grown 6 px; **N** the ink
inside the loop, not grown; the shipped `erase_mask` adds 2 px to
either (`src/mangatl/clean/mask.py`, `MASK_DILATION_PX`). *The old
loop* is MT-194's loop across the outline, a control.

## Scope

- **Read, never written:** pages `v2-p153`, `v3-p158`, `v4-p234` (the
  copy in `pages\`), MT-189's `marks.tsv`, MT-194's `lines.tsv` and
  `shapes.tsv`, the stored regions of `D:\bench\mt189-pages-run.mtproj`
  (read-only), and the user's folder `D:\bench\mt195-your-loops\` (by
  `tool\yours.py` and DV-1's hashing only).
- **No file of the benchmark chapter was opened in any copy**, p020
  included, by any dispatch as far as its prompt and report say; the
  scripts' text names none (`dv1-before.log`, `dv1-after.log`,
  `writer-checks.log`: the search prints nothing over 10, 20 and 26
  files). A search of script text cannot show what an agent opened by
  hand.
- **Neither the detector nor the OCR was run.** The cleaner ran as
  shipped, locally. **No paid call was made.**
- **Nothing in `src`, `packaging` or `tests` changed:** `git diff
  --quiet origin/main HEAD -- src packaging tests` exits 0 before the
  first run, after the measuring and after the writer's last run, `HEAD`
  at `3b90729` each time. `origin/main` moved from `f072df7` to
  `b1cfa77` in between (MT-194's PR was merged); the diff is empty
  against both.
- **Nothing is built, filed, cut or dropped by this story.**

## Decided

All of it is about **loops drawn by an agent and shaken by a fixed
rule, on four balloons of one series by one artist**.

**What the writer would tell the user.** The last test came out
`stop`: under neither way of erasing did all four balloons pass, and
all four had to. You were told a failure means stop, so the
recommendation is that marking by hand leaves version 1 and missed
balloons stay with your image editor (MT-194's O-1). No further test is
proposed. The two halves of the result are not alike:

- **The thin rim (N) plainly does not work.** It leaves lettering on
  all four: grey ghosts of nearly every stroke on the big cry (3,455 to
  3,860 px of letter ink still dark against the careful mark's 402;
  `forms.log`), thin lines and black pieces on the others. Both readers
  and the count say so; no close call is involved.
- **The wide rim (K) failed on three balloons, each on something
  small**: a few faint dots (S1); a 4 to 5 px fade in the outline and a
  speck of a stroke (S2); a break one reader put exactly 30 px longer
  than the careful mark's (S6). The readers called most of these
  unsure. At page size the K pictures of balloons 1, 2 and 3 look about
  as good as the careful mark's, and balloon 4 a little worse at one
  corner (sheet 1). By the rule fixed beforehand they are failures all
  the same, and three balloons would each have had to come out the
  other way for `build`. On balloon 1 the wide rim also erased about
  twice as much of the drawing beside the lettering as the careful mark
  (1,785 to 2,005 px against 920, E-3), which the rule did not judge.
  **The one pass is as thin as the failures.** Balloon 3 passes only
  because one reader called the careful mark's own outline broken there;
  the other reader, and both readers of the earlier test, did not, and by
  their reading balloon 3 fails too. So under the wide rim nothing is
  settled by a clear margin, in either direction: a second pair of
  readers could have given anything from no balloon passing to all four.

So `stop` is a firm "no" for N. For K it is "not good enough by a
strict rule, by small margins, on an agent's loops": weaker than
MT-194's "clearly worse", and no evidence that a person's loop would
fail or pass.

### The verdict strings, as `verdict.py` printed them (`verdict.log`)

`verdict.py` is the file hashed in `freeze-2.txt` and `freeze-3.txt`
(`16e74e0f...`), unchanged; the readers' notes were fixed by freeze 3
at 16:27:54, before any key was joined; it was run once, at 16:28:13
(`times.log`). The reasons the script prints indented under each line
of (1) are in `verdict.log` and in the table after the block.

```
(1)
S1, D, K: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S1, J1, K: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S1, J2, K: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S2, D, K: fails: outline and lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S2, J1, K: fails: outline and lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S2, J2, K: fails: outline and lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S5, D, K: passes (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S5, J1, K: passes (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S5, J2, K: passes (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S6, D, K: passes (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S6, J1, K: fails: outline (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S6, J2, K: passes (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S1, D, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S1, J1, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S1, J2, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S2, D, N: not established (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S2, J1, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S2, J2, N: fails: outline and lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S5, D, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S5, J1, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S5, J2, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S6, D, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S6, J1, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
S6, J2, N: fails: lettering (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)

(2)
S1, K: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D fails: lettering; J1 fails: lettering
S2, K: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D fails: outline and lettering; J1 fails: outline and lettering
S5, K: passes (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D passes; J1 passes
S6, K: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D passes; J1 fails: outline
S1, N: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D fails: lettering; J1 fails: lettering
S2, N: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D not established; J1 fails: lettering
S5, N: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D fails: lettering; J1 fails: lettering
S6, N: fails (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
decided by: D and J1 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
      D fails: lettering; J1 fails: lettering

(3)
stop (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
K: fails on S1, S2, S6 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
N: fails on S1, S2, S5, S6 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)

(4)
K: does not hold at twice the shake: S1, S2 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
N: does not hold at twice the shake: S1, S2, S5, S6 (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)

(5)
no loop of the user's (four balloons of one series by one artist; loops by an agent, shaken by a fixed rule)
```

**AC-4's validity comes first: both readers are valid** (`verdict.log`,
pasted in DV-3 b). Each classes both loose crops and both old loops
`broken`, S2's reference `whole` (A) or `continuous` (B), and both
untouched crops `whole` with all the lettering left. The rule's own
controls came out as they must: the old loops `fails: outline and
lettering`, the untouched crops `fails: lettering`. So (3) is a result
and not `not established`.

**The careful mark's own classes, which every line is measured
against:** S2 `whole` (A) / `continuous` (B); S5 `broken 37 px` (A) /
`continuous` (B); S6 `broken 57 px` (A) / `broken 50 px` (B). The
careful mark breaks S6 for about 50 px.

### What each line of (1) rests on

"Count" is letter still ink against the reference's (`forms.log`); the
count test fails a form above the reference by both 50 px and half as
much again. *Unsure* means the reader named that picture as one it was
unsure of in its report.

| form | line | what decided it |
|---|---|---|
| S1 D, J1, J2, K | fails: lettering | **Reader B alone**: "a few faint dots at the foot of the tall stroke ... (very small, unsure)" on `r29`, `r04`, `r16`, where it wrote `lettering gone` on the reference. **B named all three as unsure.** Reader A reported a 3 px fleck on each and also lettering on the reference, so A makes no fail (below). Count 49, 99, 93 against 347: the forms leave *less* letter ink than the careful mark. |
| S2 D, J1, K (read at 0.843 scale) | fails: outline and lettering | *Outline:* both readers `broken` for 4 to 5 px at one cusp (A `r25`, `r05`: 5 px; B `r25`, `r21`: 4 and 5 px), the reference not broken. **Both readers named these pictures as unsure**; A: "could fairly be read as whole or continuous". *Lettering:* reader B alone, a "tiny faint speck" and "small dark specks" of one stroke (not named unsure). Count 440 and 479 against 402: no fail. |
| S2 J2, K | fails: outline and lettering | Both readers `broken`, 142 and 160 px: a whole curve of the outline is gone. Reader B: "a small solid black piece". Not a close call. Count 583 against 402: no fail (the bar is 603). |
| S5 D, J1, J2, K | passes | S5's reference is `broken` by its worse class (A, 37 px), so the test is the 30 px one: A 13, 0, 15 px against 37; B 8, 0, 14 px against 0. Lettering gone by both. Count 82, 87, 78 against 132. **The pass rests on reader A's `broken 37 px` for the reference**: had the reference been `continuous`, as reader B has it and as both of MT-194's readers had the same clean, D's 8 to 13 px break would be a lower class and S5 would fail under K by D. B named `r30` (D) and `r05` (J2) unsure, A `r08` (J2). |
| S6 D, K | passes | A 78 px against 57 (+21), B 70 against 50 (+20): under 30. |
| S6 J1, K | fails: outline | **Reader B alone, by exactly the limit**: 80 px against 50 (+30). Its 80 is 76 at the lower right and a 4 px gap at the upper left. A: 78 against 57 (+21), no fail. B named `r22` unsure (for another corner) and gives its long lengths as within 10 to 15 %. |
| S6 J2, K | passes | A 80 against 57 (+23), B 75 against 50 (+25). |
| S1 D, J1, J2, N | fails: lettering | Reader B alone by the rule ("a thin grey line down the tall stroke ...; the brushed tail ..."), none named unsure. Reader A describes the same remnants (a streak about 80 px, a 30 px streak, specks) and makes no fail only because it also wrote lettering on the reference. Count 181, 244, 202 against 347. |
| S2 D, N | not established | Its two cleans differ (below). No reader's class of this picture enters a verdict. |
| S2 J1, N | fails: lettering | Count 3,860 against 402, and reader B ("grey speckle and edges of most strokes ..., solid black pieces"). Reader A writes "much" too. |
| S2 J2, N | fails: outline and lettering | Both readers `broken`, 208 and 210 px; count 4,391 against 402. |
| S5 D, J1, J2, N | fails: lettering | **Both readers**: a thin scratchy line about 130 px long down the first stroke and a black tip outside the outline; on J2 also the count, 210 against 132. |
| S6 D, J1, J2, N | fails: lettering | **Both readers**: grey scratch marks about 15 px across where the first strokes cross, and specks. A calls the specks unsure, not the scratch marks. Count 64, 50, 73 against 24: no fail (73 is 49 above; the limit is 50). |

**Where a reader wrote lettering left on the form and on its
reference** (the adjudication's condition on reading R-6). The notes
test was **not applied** to these, since a loop is not failed "for what
the careful mark also leaves", and only the count stood guard. The
writer does not re-judge them. Both texts, as printed:

- **S1's reference, reader A:** "lettering left, unsure: a short dark slanting line about 20 px at the upper left edge, where the left tip of the cross-stroke of the upper-left character lay over the drawing; may be redrawn drawing instead; all else gone"
- **S2's reference, reader A:** "lettering left, unsure: no dark stroke left, only very faint pale-grey ghost shading where the biggest strokes were (upper cross and long slants), barely visible"

| form | reader | what it wrote on the form |
|---|---|---|
| S1 D K | A | lettering left, unsure: one very faint grey fleck about 3 px at upper left where the tail of the upper-left character ended; all else gone |
| S1 J1 K | A | lettering left, unsure: one very faint grey fleck about 3 px at upper left where the tail of the upper-left character ended; all else gone |
| S1 J2 K | A | lettering left, unsure: one very faint grey fleck about 3 px at upper left where the tail of the upper-left character ended; all else gone |
| S2 D K | A | lettering left: a small grey mark about 3 px at lower left (start of the second-last stroke group); also very faint pale ghost shading where the big strokes were, unsure |
| S2 J1 K | A | lettering left: a dark mark about 4 px at lower left (start of the second-last stroke group); also very faint grey ghost streaks where the big strokes were, unsure |
| S2 J2 K | A | lettering left: a black mark about 8 px at lower left (start of the second-last stroke group); also very faint pale ghost shading where the big strokes were, unsure |
| S1 D N | A | lettering left, faint: dry-brush tail of the upper-left character (thin streak about 80 px long, upper left), curved grey streak about 30 px mid left, small speck left of it, small speck upper right |
| S1 J1 N | A | lettering left, faint: dry-brush tail of the upper-left character (thin streak about 80 px long, upper left); curved grey streak about 30 px mid left; small speck left of it; small grey fleck upper right |
| S1 J2 N | A | lettering left, faint: dry-brush tail of the upper-left character (thin streak about 80 px long, upper left); curved grey streak about 30 px mid left; small speck left of it; small grey fleck upper right; and a dark upright line about 30 px at the top left where the top of that character lay over a drawn line, unsure whether stroke or drawing |
| S2 J1 N | A | lettering left, much: grey dotted ghosts and edge lines of nearly every stroke from top to bottom (the first big cross, the three middle groups, the long slanting strokes lower down), each readable as a faint shape; plus solid black bits: a blob about 14 px tall in the upper middle, a blob about 5 px at lower left, a small one at the top left of the first stroke, and a grey upright bar about 30 px at upper right |
| S2 J2 N | A | lettering left, much: grey dotted ghosts and edge lines of nearly every stroke from top to bottom, each readable as a faint shape; plus solid black bits: a blob about 16 px tall in the upper middle, a black wedge about 40 px long at lower left (start of a stroke, fading to grey), a small blob at left of the fifth group, and a grey upright bar about 30 px at upper right |

(S2 old-K and S2 untouched, two controls with the same case, are in
DV-3 b with both texts.)

### What each line does not say

- **(1)** does not say how much. `fails: lettering` is one word for a
  3 px dot and for 3,860 px of ghosts; `fails: outline` for 4 px and
  for 210 px. `passes` does not say the outline is whole: S5 passes
  with a break of 8 to 15 px and S6 with 70 to 80 px.
- **`S2, D, N: not established`** is a clean that did not repeat, not a
  mark seen to fail: its two cleans differ by 1 level in 1,660 px and
  give letter still ink of 3,455 and 3,453 (`forms.log`). AC-2 asks for
  equal counts, with no margin and no third clean, and the adjudicator
  ruled that neither is allowed without an amendment.
- **(2) `S2, N: fails`** is the rule's word for "did not pass"; under
  it the script prints `D not established; J1 fails: lettering`.
  *Arithmetic outside the rule:* either clean's count, 3,455 or 3,453,
  against the reference's 402 and the count test's bar (452 and 603)
  would fail the count test alone. J1-N fails by its own line. **Had
  D-N repeated, (2) and (3) would read the same**; the non-repeat is
  not what stands between `stop` and `build: loop, N`, since N also
  fails on S1, S5 and S6. No question of amending AC-2 arises.
- **(3) `stop`** says that under neither rule did all four pass. It
  does not say marking by hand cannot work or that a person's loop
  would fail. **Two rules had the chance**, each fixed before a loop
  was drawn. **No one balloon decides it:** K fails on three, N on
  four. *Seen after the result, a fact and not a proposal:* a rule
  chosen per balloon would not have passed either; S5 passes under K,
  and S1, S2 and S6 pass under neither.
- **(4)** changes nothing in (3). Under K at twice the shake S2 fails
  outright (a curve of outline over 100 px long is gone and a black
  piece is left) and S1 fails as at J1. On S6 the hurried loop passes
  where the steady one fails, which says the S6 result is at the edge
  of what the readers can tell apart. The long break on S2 is where
  three of J2's five slips fell within 50 px of each other and added up
  to 47 px, twice the rule's own slip of 23.6 px (`seal-loops.txt`; one
  seed). It shows what a 47 px slip costs, not how often a hurried hand
  makes one.
- **(5)** There is no loop of the user's; nothing compares an agent
  with a hand.

### Why, as far as it is shown

- **N leaves lettering that was inside its mask.** S2 D-N has 232 px
  of letter ink outside the erase mask (`rough.log`) and 3,455 px dark
  after the clean, so over 3,200 px were erased and came back dark
  (J1-N: 259 and 3,860). *Why the cleaner redraws them:* **not
  established**; planning named a grey halo that 2 px do not cover as
  the risk, and no run tested it.
- **K cost S6 more outline than the careful mark** (22.8 to 25.6 % of
  its outline ink against 16.9 %) **with the same amount in its mask**
  (932 to 997 px against 927; `rough.log`, `forms.log`). N cost less
  there (8.7 to 10.1 %) and left lettering. *Why:* **not established.**
- **Where strokes meet the outline a loop cannot keep inside it.** D
  lies on or over the outline line for 5.7 to 8.7 % of its edge, and
  the breaks the readers found on S2 and S5 under K are at such places
  (their `where` columns; the writer's look). Where, not a tested
  cause.

### Recommendation, and what it costs

**O-1: marking by hand leaves version 1.** It is what the user was told
`stop` means when they chose this test. **No further test is proposed:
no third rule, no mix of rules by balloon, no more loops.**

*What it costs the user.* A balloon the app misses whole stays the
full manual job in the image editor, erasing and lettering: on these
pages S2, S5 and S6, and S1 in part; in the benchmark chapter p020 and
p075's three stay known misses (EPIC-13). Nothing built is lost: no
product code was written for EPIC-14.

*What becomes of EPIC-14's entries* (listed; nothing is changed here).
MT-194 and MT-195 stand as audits. Sketches B to K were never cut and
would not be; defaults D-1 to D-8, the Lead Designer's notes before G
and "Done when" have nothing to apply to. `status: todo`, `release:
v1` and the two "on the board" lines would need a closing record with
the user's answer. `architecture.md` and the design documents were
never changed for it. `docs/backlog/epics/EPIC-13.md` (the p020 entry,
"planned outside this epic") points here and would be corrected.

*What becomes of the brief's amendments of 2026-12-25*
(`docs/wiki/product-brief.md`; listed, nothing is changed). §4 feature
4, the user's own ("Free part in v1, typing with the optional button"),
would be taken back or dated as withdrawn, by the user's word. §4
feature 2, §5's note on the art-text bullet (D-7), §5's scope reading
under "No typeset editing" and §7 S2's note (D-2) are the Lead PO's
defaults hanging on it and would go with it.

**MT-194's Q-2** (drop the "Translate this line" button) is **still
open**. Under O-1 it **falls away**: no marked balloon exists for the
button to belong to. It matters only if the user builds after all, and
then MT-194's evidence stands (the app read 0 of 7 lines).

### Questions for the user (at most two)

- **Q-1 - The last test says stop. Do you take that?** Sheet 1 shows
  the better of the two ways (the wide rim), sheet 2 the other.
  (a) **Recommended, and what we agreed:** stop. Marking by hand is not
  in version 1; missed balloons stay with your image editor.
  (b) Build it with the wide rim all the same, accepting what sheet 1
  shows: small remnants and short breaks to touch up; on balloon 1
  about twice as much of the drawing beside the lettering erased as the
  careful mark erased (the test's rule did not judge this); an outline
  lost where the hand slips badly. Only an agent's loops were tried, so
  the first loop drawn by a person would be drawn in the built feature,
  after several stories of work (EPIC-14's sketches B to K, none cut
  yet). Not recommended, and not a further test; it is yours to choose
  if sheet 1 looks good enough to you.
- **Q-2 - Only if you chose (b): drop the "Translate this line"
  button?** **Recommended: yes.** With (a) there is nothing to answer.

### Follow-up proposed (not filed by this story)

- **FU-1 (docs) - Close EPIC-14 out of version 1 and take back the
  brief's amendment.** *Would write:* `docs/backlog/epics/EPIC-14.md`,
  `docs/backlog/epics/EPIC-13.md`, `docs/wiki/product-brief.md`. *Evidence:* verdict (3) and the two
  lists above. Only on answer (a) to Q-1.

**p020 and other pages - a prediction, not measured:** p020's lettering
is joined to its outline (MT-189), so a loop there would be expected to
cross the outline where the stroke joins it and cost a short piece of
it under K. No page of the benchmark chapter was opened.

## Evidence

### E-1 The loops, the shake, the freezes and the order (AC-1; DV-1, DV-2 d)

**The loops are an agent's (the drawer's), under Contract C-2, shaken
by a rule with no measurement of a hand behind it.** The drawer had
C-2 and `tool\draw.py` only, and worked from enlargements kept in
`draw\views\`: S1 at 2x, S5 and S6 at 2x and 4x, S2 at 1x in two halves
(it is about 1,700 px tall). After the one look it wrote **S6** again
(three points moved; first points in `loops-draft1.tsv`); the rest
stand as first written (`seal-loops.txt`). Points: S1 37, S2 87, S5 49,
S6 45. By its report, relayed to the writer by the orchestrator: where
strokes meet the outline the loop runs on or over it (S2 seven places,
S5 four, S6 five), and about 3 px of white are left beside the first
stroke of S6. **Pictures of D (pink), J1 (blue) and J2 (green) on the
enlarged page:** `draw\views\final-S1.png`, `-S2`, `-S5`, `-S6`.

**The shake, in page px** (`seal-loops.txt`): tremor sd and slips for
J1, then J2. S1: 0.92 and six slips of 3.7; 1.83 and 7.3. S2: 2.95 and
five of 11.8; 5.9 and 23.6. S5: 0.8 and four of 3.2; 1.59 and 6.4.
S6: 0.68 and four of 2.7; 1.35 and 5.4.

**How each loop lies** (`rough.log`, 15:57:13, before any clean; the
outline line is MT-194's drawer's; **the loops are an agent's, shaken
by a rule with no measurement of a hand behind it**):

| loop | edge px | edge outside the outline line | edge to outline line: least / median px; under 2 / 4 / 8 px | edge to lettering: least / median px; under 2 / 4 / 8 px | letter ink outside the loop |
|---|---|---|---|---|---|
| S1 D | 1466 | no outline | - | 1.0 / 14.6; 0.3 / 1.8 / 28.0 % | 0 px, 0.00 % |
| S1 J1 | 1456 | no outline | - | 1.0 / 14.6; 0.3 / 4.7 / 27.6 % | 0 px, 0.00 % |
| S1 J2 | 1491 | no outline | - | 1.0 / 14.8; 0.5 / 4.4 / 26.2 % | 0 px, 0.00 % |
| S1 old loop | 1570 | no outline | - | 0.0 / 20.0; 11.2 / 14.8 / 23.6 % | 2092 px, 5.62 % |
| S2 D | 3796 | 216 px, 5.7 %; farthest 10.3 px | 0.0 / 16.5; 2.0 / 6.4 / 17.3 % | 0.0 / 24.8; 4.1 / 6.6 / 12.5 % | 385 px, 0.38 % |
| S2 J1 | 3840 | 348 px, 9.1 %; farthest 8.5 px | 0.0 / 16.1; 4.2 / 9.8 / 22.9 % | 0.0 / 24.0; 4.1 / 6.6 / 14.5 % | 450 px, 0.44 % |
| S2 J2 | 3875 | 535 px, 13.8 %; farthest 33.0 px | 0.0 / 17.1; 3.8 / 7.8 / 18.6 % | 0.0 / 25.3; 3.7 / 6.0 / 11.1 % | 480 px, 0.47 % |
| S2 old loop | 3849 | 2431 px, 63.2 %; farthest 90.8 px | 0.0 / 23.1; 5.9 / 11.1 / 19.3 % | 0.0 / 53.2; 4.1 / 4.7 / 5.7 % | 2083 px, 2.03 % |
| S5 D | 855 | 65 px, 7.6 %; farthest 5.1 px | 0.0 / 5.1; 8.7 / 33.5 / 70.2 % | 0.0 / 9.1; 4.7 / 15.7 / 43.6 % | 26 px, 0.32 % |
| S5 J1 | 869 | 79 px, 9.1 %; farthest 6.1 px | 0.0 / 5.1; 8.9 / 28.4 / 69.9 % | 0.0 / 8.9; 5.8 / 16.9 / 45.7 % | 14 px, 0.17 % |
| S5 J2 | 884 | 71 px, 8.0 %; farthest 6.3 px | 0.0 / 6.0; 11.8 / 31.0 / 66.3 % | 0.0 / 10.0; 7.4 / 17.5 / 40.2 % | 73 px, 0.91 % |
| S5 old loop | 862 | 595 px, 69.0 %; farthest 40.2 px | 0.0 / 9.0; 13.9 / 24.0 / 46.1 % | 0.0 / 21.0; 3.4 / 5.6 / 9.9 % | 750 px, 9.34 % |
| S6 D | 713 | 62 px, 8.7 %; farthest 5.7 px | 0.0 / 4.0; 24.0 / 49.4 / 78.0 % | 0.0 / 7.6; 6.9 / 21.9 / 51.8 % | 53 px, 0.79 % |
| S6 J1 | 719 | 83 px, 11.5 %; farthest 7.1 px | 0.0 / 4.0; 22.8 / 47.8 / 77.2 % | 0.0 / 7.6; 6.5 / 19.7 / 51.2 % | 55 px, 0.82 % |
| S6 J2 | 727 | 82 px, 11.3 %; farthest 5.0 px | 0.0 / 3.2; 29.6 / 53.2 / 77.9 % | 0.0 / 7.8; 9.9 / 20.9 / 50.1 % | 75 px, 1.12 % |
| S6 old loop | 827 | 709 px, 85.7 %; farthest 56.9 px | 0.0 / 16.3; 6.0 / 13.9 / 30.1 % | 0.0 / 29.4; 1.2 / 2.1 / 4.5 % | 0 px, 0.00 % |

**The gate on "kept inside"** (`rough.log`): D lies 5.7, 7.6 and 8.7 %
outside the outline line on S2, S5 and S6, under the 10 % gate: `GATE:
holds`. It fires on MT-194's loops (63.2, 69.0, 85.7 %): `FAILS on S2,
S5, S6 (3 of 3)`. The gate reads D only; J1 on S6 and J2 on S2 and S6
are over 10 %.

**The user's files** (`yours.log`): each file and its copy in `yours\`
have one sha256 (`1-big-cry.png` `1fd5dbf5...`, `2-two-small-cries.png`
`dd53f0d5...`, `3-sung-line.png` `ad7b9ae0...`); against its page each
has **0 changed px, 0 red: `no loop`** on all four balloons. So there
is no U, nothing to say on whether a user's loop lies nearer the
outline than J1 or J2, and every line is about the agent's loops. The
hashes were the same at the writer's last check (`writer-checks.log`).

**The order.** The commit holding the verdict rule, `3b90729`,
15:41:40; the seal 15:45:37; freeze 1, 15:54:32, 16 hashes; first clean
16:11:15; freeze 2, 16:14:45, 283 hashes; freeze 3, 16:27:54, 426
hashes. All hashes equal and the criteria, C-2, C-3 and C-5 `THE SAME`
at all three checks. **No loop was drawn or changed after the freeze.**
`verdict.py` was written, tried and hashed before the first clean
(`verdict-before-cleans.txt`).

*Arithmetic only, never cleaned:* at half J1's shake the loops lie as D
does; at four times, S2's wide-rim mask misses 774 px of lettering and 16
to 20 % of each edge is outside the outline line (`rough.log`).

*How it could be wrong.* The long break on S2 J2 is where three of its
five slips fell within 50 px of each other and added up to 47 px, twice
the rule's own slip of 23.6 px (`seal-loops.txt`; one seed). The drawer
could enlarge at will and has no
hurry: its loop may be more careful than a user's, or less sensible.
The shake is a guess with one seed each. "Inside" is judged against a
line another agent drew. The drawer's report reached the writer
second-hand.

### E-2 The reference, made again (AC-2; DV-2 a)

Letter still ink 347, 402, 132, 24 and other ink of the zone lost 920,
505, 429, 379 for S1, S2, S5, S6: **eight of eight equal** to MT-189's
and MT-194's (`ref.log`). Each reference was cleaned twice, 0 px of
difference. Every comparison here is against this run.

*How it could be wrong.* The scratch reproduces MT-189's counts with
functions copied from it; a mistake all three share would repeat.

### E-3 What each form costs (AC-3; DV-2 b, c)

`forms.log` and `ref.log`, laid out by `tables.log`. **The loops are
an agent's, shaken by a rule with no measurement of a hand behind it.
Compare within one balloon only.** "Other ink lost" counts art too. No
gap or lost length is printed: that measure failed in MT-194.

**S1** (letter ink 37221, other ink of the zone 24007, no inked outline)

| form | mask area | letter ink outside mask | letter still ink | other ink lost | dark drawn on paper |
|---|---|---|---|---|---|
| reference | 98431 | 0 | 347 | 920 | 297 |
| D K | 87351 | 0 | 49 | 1785 | 375 |
| J1 K | 87040 | 0 | 99 | 1981 | 283 |
| J2 K | 88661 | 0 | 93 | 2005 | 440 |
| D N | 40401 | 0 | 181 | 2020 | 132 |
| J1 N | 40281 | 0 | 244 | 1087 | 155 |
| J2 N | 40354 | 0 | 202 | 1152 | 182 |

**S2** (letter ink 102563, other ink of the zone 11797, outline ink 11574)

| form | mask area | letter ink outside mask | letter still ink | other ink lost | dark drawn on paper | outline ink in mask | outline ink no longer ink |
|---|---|---|---|---|---|---|---|
| reference | 244152 | 0 | 402 | 505 | 119 | 1319 | 438 = 3.8 % |
| D K | 180717 | 0 | 440 | 538 | 44 | 1270 | 460 = 4.0 % |
| J1 K | 183286 | 4 | 479 | 573 | 76 | 1672 | 512 = 4.4 % |
| J2 K | 186090 | 47 | 583 | 1278 | 168 | 2182 | 1199 = 10.4 % |
| D N NOT ESTABLISHED | 102880 | 232 | 3455 | 410 | 198 | 769 | 372 = 3.2 % |
| J1 N | 103173 | 259 | 3860 | 561 | 259 | 1190 | 510 = 4.4 % |
| J2 N | 103772 | 321 | 4391 | 1226 | 220 | 1754 | 1159 = 10.0 % |
| old-K (control) | 220121 | 1067 | 1695 | 7999 | 494 | 8544 | 7897 = 68.2 % |
| untouched (control) | 0 | 102563 | 102563 | 0 | 0 | 0 | 0 = 0.0 % |

**S5** (letter ink 8026, other ink of the zone 16403, outline ink 3262)

| form | mask area | letter ink outside mask | letter still ink | other ink lost | dark drawn on paper | outline ink in mask | outline ink no longer ink |
|---|---|---|---|---|---|---|---|
| reference | 24655 | 0 | 132 | 429 | 252 | 1285 | 310 = 9.5 % |
| D K | 21571 | 0 | 82 | 374 | 135 | 1025 | 215 = 6.6 % |
| J1 K | 21682 | 0 | 87 | 392 | 142 | 1049 | 186 = 5.7 % |
| J2 K | 21922 | 0 | 78 | 504 | 116 | 1130 | 305 = 9.4 % |
| D N | 8249 | 3 | 100 | 139 | 18 | 410 | 113 = 3.5 % |
| J1 N | 8300 | 1 | 116 | 113 | 20 | 423 | 82 = 2.5 % |
| J2 N | 8252 | 25 | 210 | 160 | 35 | 451 | 128 = 3.9 % |
| loose (control) | 38886 | 0 | 189 | 2320 | 1182 | 2478 | 1414 = 43.3 % |
| old-K (control) | 36185 | 549 | 909 | 3816 | 349 | 2275 | 1725 = 52.9 % |
| untouched (control) | 0 | 8026 | 8026 | 0 | 0 | 0 | 0 = 0.0 % |

**S6** (letter ink 6668, other ink of the zone 4619, outline ink 2005)

| form | mask area | letter ink outside mask | letter still ink | other ink lost | dark drawn on paper | outline ink in mask | outline ink no longer ink |
|---|---|---|---|---|---|---|---|
| reference | 19955 | 0 | 24 | 379 | 188 | 927 | 339 = 16.9 % |
| D K | 18508 | 0 | 29 | 598 | 173 | 932 | 513 = 25.6 % |
| J1 K | 18834 | 0 | 57 | 527 | 121 | 997 | 457 = 22.8 % |
| J2 K | 19017 | 0 | 45 | 572 | 133 | 981 | 488 = 24.3 % |
| D N | 6869 | 18 | 64 | 206 | 30 | 482 | 203 = 10.1 % |
| J1 N | 6875 | 19 | 50 | 197 | 35 | 476 | 194 = 9.7 % |
| J2 N | 6910 | 29 | 73 | 178 | 32 | 528 | 175 = 8.7 % |
| loose (control) | 31603 | 0 | 246 | 1740 | 722 | 1764 | 1316 = 65.6 % |
| old-K (control) | 34046 | 0 | 1 | 3142 | 227 | 1792 | 1617 = 80.6 % |
| untouched (control) | 0 | 6668 | 6668 | 0 | 0 | 0 | 0 = 0.0 % |

**The counts' controls held** (`ref.log`): untouched S2 and S6 keep
all their letter ink and lose 0 px of outline ink; the old loop holds
more outline ink in its mask than the reference and loses more (S2
8,544 against 1,319 and 7,897 against 438; S5 2,275 against 1,285 and
1,725 against 310). **Two cleans of every form:** 24 compared, the
balloon's own counts differ for 1, S2 D-N. **Kept for each form** in
`forms\`: `<balloon>-source.png`, `<balloon>-<form>-mask.png`,
`-clean.png`, `-lost.png` (lost lettering pale blue, other lost ink
red).

*How it could be wrong.* Outline ink is ink near a line an agent drew.
The counts come from unreviewed scratch code; what stands behind them
is E-2's equality, the two cleans and these controls.

### E-4 The outline and the lettering, by two readers (AC-4; DV-3 b, c)

Each reader had 34 pictures under shuffled names: the 24 forms and ten
controls it was not told of. The README is MT-194's as adjudicated
(`readset.log`). `gone` is exactly "lettering gone", `LEFT` anything
else; each reader's own words on where and what are in `verdict.log`,
one line a picture. Names are joined through the keys only.

| picture | reader A (its name) | reader B (its name) | lettering, A | lettering, B |
|---|---|---|---|---|
| S1 ref (control) | none (`r13`) | none (`r06`) | LEFT | gone |
| S1 D-K | none (`r03`) | none (`r29`) | LEFT | LEFT |
| S1 J1-K | none (`r02`) | none (`r04`) | LEFT | LEFT |
| S1 J2-K | none (`r12`) | none (`r16`) | LEFT | LEFT |
| S1 D-N | none (`r01`) | none (`r20`) | LEFT | LEFT |
| S1 J1-N | none (`r32`) | none (`r23`) | LEFT | LEFT |
| S1 J2-N | none (`r17`) | none (`r09`) | LEFT | LEFT |
| S2 ref (control) | whole (`r22`) | continuous (`r12`) | LEFT | gone |
| S2 D-K | broken 5 px (`r25`) | broken 4 px (`r25`) | LEFT | LEFT |
| S2 J1-K | broken 5 px (`r05`) | broken 5 px (`r21`) | LEFT | LEFT |
| S2 J2-K | broken 142 px (`r34`) | broken 160 px (`r33`) | LEFT | LEFT |
| S2 D-N | broken 62 px (`r28`) | continuous (`r14`) | LEFT | LEFT |
| S2 J1-N | whole (`r20`) | continuous (`r03`) | LEFT | LEFT |
| S2 J2-N | broken 208 px (`r23`) | broken 210 px (`r24`) | LEFT | LEFT |
| S2 old-K (control) | broken 2300 px (`r31`) | broken 2120 px (`r13`) | LEFT | LEFT |
| S2 untouched (control) | whole (`r27`) | whole (`r01`) | LEFT | LEFT |
| S5 ref (control) | broken 37 px (`r04`) | continuous (`r02`) | gone | gone |
| S5 D-K | broken 13 px (`r30`) | broken 8 px (`r30`) | gone | gone |
| S5 J1-K | continuous (`r07`) | continuous (`r11`) | gone | gone |
| S5 J2-K | broken 15 px (`r08`) | broken 14 px (`r05`) | gone | gone |
| S5 D-N | whole (`r24`) | continuous (`r26`) | LEFT | LEFT |
| S5 J1-N | whole (`r15`) | continuous (`r17`) | LEFT | LEFT |
| S5 J2-N | broken 14 px (`r29`) | broken 13 px (`r19`) | LEFT | LEFT |
| S5 loose (control) | broken 350 px (`r06`) | broken 115 px (`r07`) | gone | gone |
| S5 old-K (control) | broken 590 px (`r21`) | broken 370 px (`r18`) | LEFT | LEFT |
| S6 ref (control) | broken 57 px (`r26`) | broken 50 px (`r31`) | gone | gone |
| S6 D-K | broken 78 px (`r33`) | broken 70 px (`r27`) | gone | gone |
| S6 J1-K | broken 78 px (`r14`) | broken 80 px (`r22`) | gone | gone |
| S6 J2-K | broken 80 px (`r11`) | broken 75 px (`r28`) | gone | gone |
| S6 D-N | broken 73 px (`r09`) | broken 8 px (`r34`) | LEFT | LEFT |
| S6 J1-N | broken 72 px (`r16`) | continuous (`r32`) | LEFT | LEFT |
| S6 J2-N | broken 34 px (`r19`) | continuous (`r10`) | LEFT | LEFT |
| S6 loose (control) | broken 520 px (`r18`) | broken 450 px (`r08`) | gone | gone |
| S6 untouched (control) | whole (`r10`) | whole (`r15`) | LEFT | LEFT |

**On the 24 pictures that are not controls** (`verdict.log`): reader A
classes 14 `broken` and 10 not, reader B 11 and 13 (6 `none` each).
The same class on 18 of 24, and on 12 of 18 of the outlined three: all
9 K forms and 3 of 9 N forms (`writer-recount.log`). The same answer on
whether lettering is left on 24 of 24. The classes are not all one.
Under N the two read thin outlines differently (A `whole` or `broken`
where B has `continuous`); no N line rests on the outline.

**What limits the readers.**

- They are two models, not people, and neither is the user.
- **S2's pictures were reduced to 0.843 of page size** to fit
  (`readset.log`); S1 was at 1x, S5 and S6 at 2x. The 4 to 5 px gap and
  the 3 px speck that fail S2 under K were read from that reduced
  picture.
- **Reader B was not fully blind to the topic:** its session held
  recent commit titles ("a loop kept inside the outline", "marks drawn
  across the outline cost it"). It did not know which picture was
  which.
- **Reader B named as unsure** (its names): `r05`, `r19`, `r30` (S5
  J2-K, J2-N, D-K: broken 14, 13, 8 px at the upper left notch, "could
  be called closed but redrawn"); `r21`, `r25` (S2 J1-K, D-K: a 4 to
  5 px gap); `r34` (S6 D-N: two gaps of about 4 px); `r10`, `r32` (S6
  J2-N, J1-N: called continuous without being enlarged as far);
  `r22`, `r27`, `r28`, `r31` (S6's K forms and reference: upper right
  corner lines barely meet, not counted); long breaks within 10 to
  15 %; `r04`, `r16`, `r29` (S1's K forms: faint dots counted as
  lettering left); `r03` (S2 J1-N: one line may be new). `r20`'s
  `where` holds a remark.
- **Reader A named as unsure:** `r05`, `r25` (S2 J1-K, D-K: 5 px at
  one cusp, seen only enlarged, "could fairly be read as whole or
  continuous"); `r28` (S2 D-N); `r08` (S5 J2-K, 15 px); the line
  between `r22` (`whole`) and `r07` (`continuous`); long breaks; the
  lettering in `r02`, `r03`, `r12` (S1's K forms, one 3 px fleck),
  `r09`, `r16`, `r19` (S6's N forms, 2 px specks), `r13`, `r17`, `r29`,
  and faint shading in `r22`, `r25`, `r31`, `r34`. It saw that four
  balloons repeat and says near-identical pictures got the same
  wording, so a class may lean on another picture of the same balloon.
- **The same reference clean was classed differently here and in
  MT-194**: S5's `continuous` by both readers there, `broken 37 px` by
  A here; S2's `continuous` by both there, `whole` by A here. The
  pixels are the same (E-2). S5's pass under K turns on it.
- **The writer's look** (`writer-notes.md`, written before `##
  Decided`, after reading the notes; it classes nothing). Where its eye
  differs: at the cusp of S2 D-K and J1-K it sees a fading, not a gap,
  and would have written `continuous`; on S6 J1-K it sees no 4 px gap
  at the upper left; on S6 under N at the lower right it is with reader
  A. The dots on S1 and the speck on S2 D-K under K are real remnants,
  too small to see without enlarging. Elsewhere it agrees.

**The adjudication** (`adjudication.txt`; given while the readers
worked, without sight of their notes): all four readings of open
wording stand (R-6, R-7, R-8, R-10), `verdict.py` needed no change, no
amendment follows. Its conditions on this audit are met above: both
texts for R-6; its five points on S2 D-N; R-7 decides nothing (no form
is exactly at 50 px or at half as much again; nearest S6 J2-N, 73
against 24); no lettering cell says "gone" in other words
(`writer-recount.log`); the one-reader and failed-control cases did not
arise. The adjudicator had seen S2's counts under N when it ruled and
says the rulings rest on the clauses.

*How it could be wrong.* Each of K's three failing balloons rests on a
call a reader named unsure or on specks of a few px, and its one pass
on a class of the reference the other readers did not give. A second
pair of readers could move any of them, either way. The thresholds (a
class; 30 px) were fixed for differences of hundreds of px and met
differences of 4 to 30.

### E-5 The verdict and its controls (AC-5; DV-3 a)

The strings are in the story at `3b90729`, before the seal. Before the
first clean, `verdict.py` on made-up notes printed each of `build:
loop, K`, `build: loop, N`, `stop` and `not established`, and `stop`
when exactly one balloon fails under both rules (`try_verdict.log`).
On the real run the four rule controls came out as they must. The
writer joined the notes to the keys without `verdict.py` or `common.py`
(`writer\recount.py`, `writer-recount.log`) and got the same classes,
lengths and failing tests; by hand for S6 J1-K: `key-A.tsv` `r14`,
`broken 78`; `key-B.tsv` `r22`, `broken 80`; S6 ref A `r26` `broken
57`, B `r31` `broken 50`; 80 - 50 = 30, 78 - 57 = 21.

*How it could be wrong.* The recount reads the same json and notes as
the script: it checks the rule's arithmetic, not the measuring.

## What would have to be true for this to be wrong

- **For `stop`:** nothing; it is what the frozen script prints on the
  frozen notes. For `build: loop, K` three calls would each have had to
  go the other way (reader B's dots on S1; B's specks and both readers'
  4 to 5 px gap on S2; B's 80 px on S6 J1), and S5 keep its pass.
- **For "N does not remove the lettering":** the count wrong fivefold
  on S2, and both readers and the writer's eye wrong on S5 and S6.
- **For "K fails only on small things":** "small" is the writer's word
  for 3 px dots, 5 px gaps and 20 to 30 px. Whether that is small
  enough to ship was the rule's to say, and it said no.
- **For the recommendation:** the loops not being what a user draws.
  They are not known to be. A hand could do better than J1 or as badly
  as J2. This test cannot tell, and no further test is proposed.

## What was not checked

- **A person's loop, at any zoom.**
- **Why the shipped cleaner gave different output twice in one process
  on the same input:** 1 level in 1,660 px on `v4-p234` D-N, and 1 px
  on `v3-p158` D-K and J1-K where the counts held. Cause not known.
- **Why N's erased strokes come back dark; why K costs S6 more outline
  than the careful mark with the same amount in its mask.**
- **A third rule, another growth or threshold, more seeds or balloons,
  another kind of missed balloon; whether a user would zoom in; how the
  typesetter sets a line in these balloons; p020 or any page of the
  benchmark chapter.**
- **The writer did not check:** `rough.py`, `ref.py`, `forms.py` and
  `readset.py` line by line against C-4 and C-7 (it read `common.py`,
  `verdict.py`, `sheet.py`, `freeze.sh`, `dv1.sh`; neither
  `tool\draw.py` nor `tool\yours.py`); the shake against C-2 beyond
  `rough.log`'s "12 of 12" reproduction; the mask pictures; reader A's
  62 px gap on S2 D-N, not found in the one window it enlarged; the
  drawer's and readers' reports, which it has only as relayed; reader
  B's model; what any dispatch opened beyond its prompt and report.

## Contract claims and report lines that did not hold

- **"Keeping inside the outline" held by the gate, not everywhere**:
  5.7 to 8.7 % of D's edge is outside, where strokes meet the outline.
  C-2 foresaw it ("you cannot do both").
- **C-2's "zoomed in until the balloon fills the window"** did not
  hold for S2, drawn at 1x in two halves.
- **AC-2's "made twice"** did not repeat for one form (S2 D-N).
- **Reader B on `opus`** met its condition at the edge: valid, and the
  same class on 18 of 24, exactly three in four.
- **`freeze.sh`** needed a one-line fix before its second use
  (`readings.md`).
- **`sheet.py`'s sheets** say "loops drawn inside the balloon's
  outline" with no word on where they cross it, and carry no result;
  the writer put a band of plain words above each (`sheet.py`
  unchanged).
- **Time:** 279.2 s of runs in all (`writer-checks.log`); ST-5 is at
  1,200.

## The user's two sheets

`D:\bench\review\mt195\sheet-1-phone.png` (1,500 x 4,259): the four
balloons under **K**, the rule shown first when the verdict is `stop`:
the page with the three loops, a careful mark, each loop cleaned,
erased outline in red. `sheet-2-phone.png` (1,500 x 4,091): the same
under **N**. A band at the top of each says `stop`, what failed on that
sheet and by how much, that the readers were models and that the loops
touch or cross the outline in places. Red is source outline ink that is
no longer ink. The captions claim nothing this audit does not.

## Spike code

All in `D:\bench\review\mt195\`, outside the repository, **unreviewed
and not production code**, none written test-first; kept until the
user's answer closes the question. `tool\draw.py` (the drawer's tool
and the shake), `tool\yours.py` (the user's files); `common.py`,
`rough.py`, `ref.py`, `forms.py`, `forms.sh`, `readset.py`,
`tables.py`, `verdict.py`, `try_verdict.py`, `sheet.py`, `t.sh`,
`queue.sh`, `freeze.sh`, `dv1.sh` (the measuring, copied from MT-194's
scratch and cut); `plan\` (planning's text); `read\A-zoom\`,
`read\B-zoom\` (the readers' enlargements and scripts); the writer's
`writer\comp.py` (enlargements in `writer\look\`), `recount.py`,
`pieces.py`, `piece_r6.py`, `user_sheets.py`. None of the writer's
loads a model.

A later story may take the method (loops frozen before any clean, a
gate on where a loop lies, each form beside its own balloon's
reference, blind readers with planted controls that can fail both
ways). It must re-derive every count and write its own tests first,
and must not take the readers' classes as an oracle or the shake as a
hand.

## Stories filed

None. FU-1 is a proposal and is the user's to accept.
