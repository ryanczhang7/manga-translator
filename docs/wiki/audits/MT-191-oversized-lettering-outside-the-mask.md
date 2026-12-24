# Why lettering larger than 71 px is left partly outside the erase mask, and what taking it whole would cost - MT-191

Spike MT-191 (EPIC-13). Written on 2026-12-24 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override seen)
from the output of two earlier dispatches:

- **the measuring**, a `feature-developer` (planned `opus`, resolved
  `claude-opus-5-6`, no override seen). Its whole hand-back is kept as
  `D:/bench/review/mt191/measuring-report.md`, with the log of each run in
  `D:/bench/review/mt191/out/`. Every log named below is in that directory;
- **the classes**, a separate `lead-po` (resolved Fable 5.2,
  `claude-fable-5-2`) that was given the class sheets and nothing else. It
  read the measurer's `EYE-START-HERE.md`, but, by its own report, no part
  of the story, no audit, no log and no result, and it wrote
  and froze `eye.tsv` (sha256
  `00b4bda3e2f8c283ef1c11854ab088d595b727b507c384a7652a0153b9dec240`,
  `freeze-eye.txt`, 2026-12-24 00:13:46) before any mark was joined to it.

**That split is a departure from the story's Contract, and it is the
orchestrator's.** C-1 and C-5 plan one dispatch that classes from the
sheets, freezes, and then writes this audit; and the user's answer to the
story's Q-1 was that the audit-writing agent looks at all 67 crops. The
classes here were made by an eye that never learned what the cleaning did
anywhere, which is stricter than the plan, and the writer of this audit
classed nothing and **changed no class**. What the writer did, all after
the freeze and none of it with the model: ran the measurer's `join.py`
(`join.log`), recounted its totals independently (`audit-verify.log`),
looked at the crops listed under "Crops opened" and wrote one note for each
in `eye-marks.tsv`, measured five things of its own from the measurer's
saved pages and masks (`audit-p061.log`, `audit-hazard-ink.log`,
`audit-k1-p094.log`, `audit-added.log`, `audit-diffs.log`), and remade the
user's sheets (`audit-user-sheets.log`). Where the writer's eye reads a
place differently from the frozen class, both readings are given.

Neither the classing dispatch nor the writer saw MT-190's list of regions
with a remnant before the freeze: the classing dispatch was not given it,
by the orchestrator's account, and the writer gave no class.

**Names.** A component is an 8-connected piece of ink (grey at or under
128) on the source page, named by page and box, `x,y wxh`. "Oversized" is
a component the erase mask touches, over 71 px on a side, that the dash
rule does not take. A "holder" is the piece of the erase mask a component
has a pixel in. "The glyph" is p084 `1146,420 81x73`, the character 本.
`t0` is a truth region's index on its page.

## Scope

- **What:** why the erase mask leaves 6 px of one printed character
  outside itself on p084, whether that is why a mark is left there, how
  many oversized pieces of lettering there are on the 46 development
  pages and how many are cut, and what the rules stated in the story's
  Contract C-7 would change. Those rules are first named under Decided
  (2), after the cause.
- **On what:** `D:\bench\blackjack-v1-ep02-03-mt191\`, a byte-for-byte copy
  of the 46 pages made for this story (`dv1-before.log`: 46 files, 46
  equal), cleaned without translation by `mangatl-run --no-translate`
  (`run-dev.log`: 46 pages written, 0 pages not cleaned; the command line
  is in `times.log`), with the truth document the user confirmed on
  2026-11-30, sha256
  `de46544a7a09cf57e1f86b9270fe27d9ebfcc2ec63057316ba4eaebe64baa1ae`, the
  same for the original and the copy, before the first run and after the
  last (`dv1-before.log`, `dv1-after.log`).
- **At which commit:** `HEAD` `e894d32`, `origin/main` `c302854`, which is
  after MT-190's merge; `git diff --quiet origin/main HEAD -- src packaging
  tests` exits 0 before and after, and `git status --porcelain` prints
  nothing both times (`dv1-before.log`, `dv1-after.log`). The erase mask
  of every one of the 46 pages equals the one MT-190's copy gives
  (`xcheck.log`: 0 pages differ, 342 mask components).
- **No file of the benchmark chapter was opened in any copy** by the
  writer: nothing under `D:\bench\all-jp\`, `all-en\` or `dl\`, no
  `blackjack-v1-ep01*` path, and no live-run log or crop was read, listed
  or passed to a command. The measurer's report records none, and the
  check on its scripts' text prints nothing (`dv1-before.log`,
  `dv1-after.log`); the classing dispatch was given ten class sheets, two
  index files and three blocks of the Contract. The writer can vouch for its own commands and for what
  those two records say, not for more.
- **No paid call was made.** The run carries `--no-translate`, and `SELECT
  COUNT(*) FROM llm_call` on the copy's project prints 0 after it
  (`dv1-before.log`, appended after the run because no project exists
  before it; `dv1-after.log`). No bench run, gate run or self-test was
  made.
- **What changed in the repository:** this file and the story. No source,
  test, constant, packaged model or truth document.
- **Cost:** 934 s of machine time over the measurer's 18 timed runs
  (`times.log`), against a budget of 30 minutes; about 19 minutes of its
  wall time. The writer's scripts load no model and are not in
  `times.log`, except the join (0.8 s).

## Decided

### (1) The cause (AC-1; rests on E-2)

**`the size limit is the cause`**

Measured, on p084 and p095, with production's `erase_mask` called and the
limit changed only by assignment in the script's own process
(`ac1-masks.log`, `ac1-cleans.log`):

- **Ink outside the mask as shipped.** The glyph, p084 `1146,420 81x73`: 6
  of 1,374 ink pixels, the same as MT-190's 6 of 1,374. They are the last
  six pixels of the tip of 本's right-falling stroke, at x 1224 to 1226, y
  475 to 477. p095 `1126,1140 77x43`: 0 of 791. MT-190's figure for it was
  0 of 2,107; the difference is that 2,107 was the size of MT-190's *mark*
  there (pixels more than 8 grey levels from paper, the character and the
  ink around it), and 791 is the one ink component. That reason is
  planning's (the story's Contract C-0); this run did not count 2,107
  again.
- **Which test refuses the glyph.** Two do, and either alone is enough.
  In `_glyphs_touched` of `clean/mask.py` it is the size test (`box_w >
  max_side or box_h > max_side`; the dash exception cannot apply, the
  shorter side being 73 px against `DASH_MAX_WIDTH_PX` 8). In
  `_own_glyphs_taken` it is the size test on MT-188's candidates. With
  the limit lifted for the glyph's box in the first function only, the
  glyph is taken into the growth; lifted in the second only, MT-188's
  clause takes it, so that clause's own paper-flat tests pass.
- **Whether the paper ring would also refuse it.** No, **and only just**:
  with the size test out of the way the glyph passes the ring at the
  shipped fraction. Its ring share, found by moving
  `GLYPH_PAPER_RING_FRACTION` in the script's process, is between 0.8486
  and 0.8496 against the limit 0.84.
- **With only the size limit lifted for that one glyph** (its box, in both
  functions; the lift's own log holds that box and no other): the glyph
  is wholly inside the mask, 0 of 1,374 outside. The mask gains 29 px and
  loses none. The holder goes from `1138,243 88x345` on the model path to
  `1138,243 91x345` **filled flat**, and the page's model calls go from 6
  to 5.
- **The mark, with the real inpainter.** As shipped, cleaned twice: a mark
  both times, 91 px in two blobs in the zone (75 px inside truth region
  `t0`, 16 px outside the truth's polygons, 6 of those 16 being the tip
  the mask left on the page); by MT-190's plain rule, read on the holder
  alone, 75 + 10. The two cleans differ in 0 px. With the limit lifted:
  no mark, 0 px. With the limit lifted and the flat fill switched off, so
  that the model fills the holder: no mark, 0 px. The colour reading
  agrees: 144 px more than 8 levels from paper and 109 px more than 64 as
  shipped, 0 and 0 with the limit lifted, with or without the flat fill.
- **By the writer's eye** (`eye-marks.tsv`): as shipped, a solid black
  wedge about 16 px wide where the tip of the stroke was, in both cleans;
  with the limit lifted, blank paper, and the panel border beside the
  column untouched.

Verdict, by the Contract's C-4: ink outside under the shipped mask (6) and
a mark in both shipped cleans; none outside and no mark with the limit
lifted. **`the size limit is the cause`** (`ac1-cleans.log`, its
`VERDICT STRING` line).

Two things about that verdict that a reader should hold beside it:

- *Measured:* the size limit is what stops the mask's growth from taking
  the glyph. *Not measured, and out of this story's scope:* why the
  detector's own regions stop 6 px short of the stroke's tip in the first
  place. The limit is the cause in the sense that lifting it removes the
  cut and the mark, not in the sense that nothing else is wrong.
- *Measured, one glyph, one run:* given the glyph whole, the model alone
  leaves no mark. *Inferred:* the mark is what the model draws when ink
  stands in the ring of what it is asked to fill. MT-190 inferred the
  same from an association; here the input was varied once.

### (2) Whether a rule exists that takes oversized lettering whole and adds no pixel of a `not lettering` component (AC-4 (2); rests on E-3, E-4)

**`a candidate, with its numbers and what it costs`**: K-2 at its stated
setting. K-1 does not pass.

**Read this before the numbers: K-2's one number was fitted with the
answer in view, on one case.** The story's planner chose 0.9 with the
table of all 67 components, MT-190's list of regions with a remnant and
p084's mark in front of it (the story's Contract C-7 and Notes PO-5). The
candidates and their four numbers were frozen before any candidate mask
was made on the 46 pages (`freeze-candidates.txt`, 2026-12-23 23:50:46),
which stops tuning during the measuring; it does not undo the fitting.

The two candidates, as stated before they were measured (`candidates.txt`):

- **K-1, the limit moved.** `GLYPH_MAX_SIDE_PX` becomes 81, a plain
  integer, in both functions that read it. 81 is the longer side of the
  glyph.
- **K-2, an exception for a component the detector already covers.** In
  `_glyphs_touched` only, a touched component over the size limit is not
  refused by size when at least F = 0.9 of its ink pixels are in the raw
  union of the detector's regions; it must still pass the paper ring, as
  shipped. Nothing else changes.

What each does over the 46 pages, with one clean by the real inpainter
(`cand-K1.log`, `cand-K2.log`; classes from `eye.tsv` through `join.log`):

| | K-1 (81) | K-2 (F = 0.9) |
|---|---|---|
| Cut `lettering` components taken whole | 1 of 1: the glyph | 1 of 1: the glyph |
| Marks removed | 1 (the glyph's holder) | 1 (the same) |
| `not lettering` components gaining a mask pixel | **2**: p094 `231,250 72x60`, 96 of its 105 ink px; p094 `304,250 102x191`, 1 of 328, one of MT-152's five named negatives | **0** |
| `not sure` or new components gaining a pixel | 0 | 0 |
| MT-152's five named negatives, pixels added | 0, 0, 0, 0, 1 | 0, 0, 0, 0, 0 |
| Mask pixels added / removed | 514 / 0, on p084 (41), p094 (461), p095 (12) | 41 / 0, on p084 only |
| Marks gained | by the plain rule, 1 of 8 px, on p094 (`audit-k1-p094.log`) | 0 |
| Truth regions with a remnant | 20, the same 20; p084 `t0` goes from 132 px to 57 px | the same |

- **K-1 fails the non-text control.** It erases a stretch of a balloon's
  own outline: of the 105 ink pixels of p094 `231,250 72x60`, 104 are
  still ink on today's cleaned page and 6 under K-1
  (`audit-hazard-ink.log`). The classing eye called it "upper-left arc of
  the 白鳥先生って balloon"; the writer's eye sees the same arc, there on
  the source and today, gone under K-1 (the user's sheet 1). It is also
  the arc the comment on the constants in `clean/mask.py` names as the
  reason the limit is 71: "a 72x60 arc ... so the size limit sits below
  the arc". The named negative loses nothing visible: 327 of its 328 ink
  pixels are still ink under K-1, as today.
- **K-2 passes**, by the reading the story pinned in Contract C-8: it
  takes whole the one cut `lettering` component; its hazard listing holds
  no `not lettering` component with a pixel added; and its loose setting
  was seen to take a named negative (F = 0.05 adds 245 of the 319 px of
  p075 `529,66 45x104`, `cand-K2loose.log`), so the listing can show an
  outline taken when one is.

What K-2 costs, and what it does not reach:

- **Art erased on these 46 pages: none measured.** Its 41 added mask
  pixels are 6 px of the glyph's ink and 35 px that are not ink; none is
  on any other component of any size (`audit-added.log`). Outside the
  glyph's holder, no cleaned pixel moves by more than 6 grey levels
  (`audit-diffs.log`).
- **It rests on one case, and passes it narrowly.** K-2 still asks for the
  paper ring, and the glyph passes that at 0.849 against 0.84. Of the 32
  listed components with a share of 0.9 or more (`audit-verify.log`), 21
  enter the growth under K-2 (`cand-K2.log`: "newly in the growth 21") and
  11 do not. *Inferred by the writer from the function's two tests, then
  counted by the diff review with production's ring arithmetic re-typed
  (`D:\bench\review\mt191\review\recount.log`, unreviewed like the rest):*
  the 11 have ring shares of 0.4750 to 0.8234, under the limit 0.84, and
  the 21 have 0.8439 to 0.8785; for p095's it was measured through
  production's own call, 0.8125 to 0.8135 (`ac1-masks.log`). Those 11 are
  whole today, so nothing is lost on this set; but a cut glyph with a
  slightly dirtier ring than 本 would not be helped by K-2 at all.
- **Its number sits in a gap with one component in it.** By share, the 67
  components fall into 34 at 0.150 or under, 32 at 0.987 or over, and one
  at 0.652 (`over.log`; `audit-verify.log`). Every F above 0.652 and up to
  0.9869 admits the same 32 by share; the glyph itself is the lowest of
  the high group, at 0.9869. Only 0.9 was run with the inpainter.
- **It does not take p061's プ**, the one component between the groups,
  which the classing eye called `not sure` and the writer reads as a
  letter joined to its balloon's outline (E-5). Neither does K-1.

### (3) Whether building it is recommended (AC-4 (3); rests on E-3, E-4, E-5)

**`not worth building`, on this evidence: K-2 would remove one mark, on
one page of 46, and a recommendation to build it would rest on one case,
the single cut `lettering` component with a mark that AC-2 found.** It is
recorded below as FU-1, stated in full, for the case that the user wants
it built anyway (Q-1) or that a second case turns up.

Set against each other:

- **Marks removed: one, in one case.** A black wedge of about 16 px beside
  the erased 本 on p084: 91 px by the zone rule, 85 by the plain rule
  (`ac1-cleans.log`). It is a real, visible defect, and a reader of the
  finished page would see it next to the translated text.
- **How often the problem occurs: once, by the frozen classes.** The 46
  pages hold 32 oversized pieces of lettering by the classing eye; 31 are
  already wholly inside the mask and 1 is cut (E-3). By the writer's own
  reading there is a second cut letter with a mark, p061's プ, classed `not
  sure` (E-5); neither rule takes it, so it is a second case of the symptom
  and not of the cure. Nothing shows the rule working twice.
- **No tracked number moves.** The truth regions with a remnant stay at
  20, because p084 `t0` keeps 57 px in another balloon (MT-190's FU-3,
  out of scope). This story meets no line of EPIC-13's "Done when" (the
  story's Notes, PO-1), and nothing measured here says any balloon of the
  benchmark chapter has an oversized glyph.
- **Art erased: none on these pages by K-2; an outline by K-1.** K-1 is
  not a candidate for building. For K-2 the measured cost is nil. There
  is also a structural reason it should stay small, *inferred from the
  rule's definition and not measured beyond these pages*: a component it
  admits has at most a tenth of its ink outside the detector's own
  regions, so that tenth is the most ink of it that K-2 can add.
- **The number was fitted with the answer in view**, and nothing here
  tests it on a page the planner had not seen. The gap it sits in is wide
  on these pages (0.150 to 0.987), which is a reason to expect 0.9 to be
  unremarkable, not evidence that it is right elsewhere.
- **The code change is small**: one clause beside MT-168's dash clause in
  `_glyphs_touched`, and one constant. *The writer's estimate, not a
  measurement:* the cost of building is not the clause but a full story's
  cycle for it, and one more exception to the size limit in a function
  that already carries MT-168's.

One visible wedge, certain and cheap to remove, against a rule justified
by a single case with a fitted number. The writer's judgement is that this
does not yet earn a story of its own. It is a close call, which is why it
is Q-1 and not only a verdict.

**What evidence would change it.** Any one of:

- a second cut `lettering` component with a mark, on pages the planner did
  not have in view, that K-2 as stated takes whole (share at or over 0.9
  and a ring at or over 0.84). The mechanical list of E-3 took 17.9 s on
  these 46 pages with no model (`times.log`); the classes need an eye;
- a balloon the user names on a held-out page whose leftover turns out to
  be the tip of an oversized character. Nothing here looked;
- another story opening `_glyphs_touched` for its own reasons, when the
  clause could ride along at the cost of its tests alone.

**The larger leftovers the writer saw on these pages are of a different
kind, and no rule measured here touches them.** Looking at the six `not
sure` components after the freeze, the writer found a stroke of hand
lettering left in five balloons on three pages (p061 three times, p066,
p097): in each, a long stroke of a hand-drawn letter runs into the
balloon's outline or a black background, the stroke is outside the mask,
and it stays on the cleaned page (E-5; the user's sheets 2 and 3). Those
are FU-2 and Q-2.

### Follow-ups proposed

None is filed by this story. Each is the user's to accept.

- **FU-1 - Take whole an oversized letter the detector already covers
  (K-2).** *Not recommended now; stated in full in case it is chosen.*
  *Files it would write:* `src/mangatl/clean/mask.py`,
  `tests/core/test_clean_mask.py`.
  *Evidence:* E-2 (the size test in `_glyphs_touched` is what refuses the
  glyph, and the mark goes when it is taken whole) and E-4 (K-2 takes it,
  adds 41 mask px on one page, and adds no pixel of any other component;
  `cand-K2.log`, `audit-added.log`). One case.
  *The hazard its criteria must test, at the level of a criterion and not
  only of a fixture:* (a) a touched outline fragment over 71 px of which
  the detector covers little gains no mask pixel, with MT-152's five
  named negatives and the 72x60 arc as the shapes; (b) **a letter joined
  to its balloon's outline, of which the detector covers about two
  thirds, gains no mask pixel** (p061 `1086,1231 117x120`, share 0.652:
  taken whole it loses a stretch of outline with the letter, E-5), which
  is what bounds F from below; (c) a component at or over F that fails
  the paper ring is still refused; (d) F is derived again on pages nobody
  tuned on before it becomes a constant, and the story says what it was
  derived on.
- **FU-2 - A spike: hand lettering joined to the balloon's outline or to a
  black background is left on the cleaned page.**
  *Files it would write:* one audit under `docs/wiki/audits/`; no source.
  *Evidence:* five balloons on three of the 46 pages where a stroke of a
  hand-drawn letter is left (E-5, `eye-marks.tsv`, the user's sheets 2 and
  3). Their holders' marks by the plain rule are 172, 1,015, 339, 530 and
  701 px (`marks.log`), against 85 px for the wedge on p084, though those
  figures also count outline that belongs there (of p061 `1109,1251`'s
  172 px, 119 are the letter's bar and 53 the outline, `audit-p061.log`).
  *What it would have to find out first:* how many such balloons there
  are (the writer looked at seven holders, not at every marked one), and
  whether the cut is the detector's or the mask's. No cure is proposed:
  a rule that takes a whole component cannot separate a stroke from an
  outline it is joined to.
- **FU-3 - A spike: is there a second cut oversized letter on pages nobody
  tuned on?** *Proposed only as Q-1's option (c).*
  *Files it would write:* one audit under `docs/wiki/audits/`; no source.
  *Evidence:* one cut `lettering` component with a mark on 46 pages (E-3),
  and K-2's number fitted on those same pages (Decided (2)). The mechanical
  list took 17.9 s without the model (`times.log`); the classes need an
  eye. Which chapter is the user's to name, and not the benchmark chapter's
  held-out pages.

### Questions for the user

- **Q-1 - K-2 would remove the one wedge on p084, and on these 46 pages
  it changes nothing else. Build it?**
  (a) **Recommended:** no. Close MT-191 with no rule built; FU-1 stays
  written down, and the three kinds of evidence listed under (3) are what
  would reopen it.
  (b) Build it as a small feature (FU-1), knowing it rests on one case and
  a fitted number. The measured cost on these pages is nil.
  (c) Look first: run the mechanical list on another chapter's pages, with
  an eye on what it finds, and decide on whether a second case exists. Not
  on the benchmark chapter's held-out pages. That is FU-3.
- **Q-2 - Hand-drawn sound effects inside balloons (p061's ringing phone,
  p066's ちゅううう, p097's チャ) are half erased today: most of each is
  removed and one long stroke is left. File FU-2 to look into it?**
  `no recommendation`. It turns on something this audit cannot measure:
  whether these are balloons you want cleaned and translated at all. If
  they are, the strokes left there are longer than the wedge, and they
  are what the writer would look at next. If hand-drawn sound effects are
  meant to stay as drawn, the finding is instead that the cleaner erases
  most of each, which is a different question.
  (a) File FU-2 as a spike, after what is ahead of it in EPIC-13.
  (b) Do not file it; it stays noted here.
- **Q-3 - The classes were made by a separate reader who saw only the
  class sheets, not by the writer of this audit as you were told
  ("agent checks"). Is that acceptable?**
  (a) **Recommended:** yes. It is stricter than what was planned: the
  reader could not have been steered by any result. The writer looked
  after the freeze at 24 of the 67 and would class none of those
  differently.
  (b) Check the classes yourself on the ten class sheets
  (`D:\bench\review\mt191\class-sheets\`).

## Evidence

### E-1 The inputs, the order and the controls (AC-5; DV-1 to DV-5)

The order was the Contract's C-9: the copy and the run; the candidates
frozen; the mechanical list; AC-1; the class sheets; the shipped clean
and the marks; the two candidates and their loose settings; then, in
other dispatches, the classes and their freeze, the join and this audit.
The five controls are pasted in the story under `## Deferred
verifications`, from these logs:

| Control | What it showed | Log |
|---|---|---|
| DV-1 | one commit and a clean tree before and after; the truth's sha256 unchanged, original and copy; 46 pages byte-equal; 0 rows in `llm_call`; no forbidden path in any script | `dv1-before.log`, `dv1-after.log` |
| DV-2 a | the lift object with no function named, and K-2's wrapper at F = 2.0, each give byte-identical masks on 46 of 46 pages | `dv2a.log` |
| DV-2 b | on p084 the glyph's ink outside the mask is 6 as shipped and 0 lifted; the lift's log holds the glyph's box alone; the plain integer 81 also gives 0 | `ac1-masks.log` |
| DV-2 c | the path verdict equals production's on 342 of 342 components, none partly painted; with the flat fill off it reports 0 flat | `count-sentinel.log`, `count-off.log` |
| DV-3 a | the mark rule reports 0 px in p062 `t0` on the cleaned page and 4,103 px in 21 blobs with the erase put back | `marks.log` |
| DV-3 b | one green pixel (111, 175, 60) planted in p084's holder raises the colour count from 100 to 101 and leaves the grey ink count at 85 | `marks.log` |
| DV-4 a | the list holds both glyphs and all five named negatives, each found once; the mask touches all five | `over.log` |
| DV-4 b | with the dash rule off the list is 71 and not 67, and the four added lines are the four the growth took | `over-nodash.log` |
| DV-4 c | `eye.tsv` frozen at 00:13:46, the join at 00:14:47; 67 rows for 67 lines; no duplicate note | `freeze-eye.txt`, `join.log`, `audit-verify.log` |
| DV-5 | the candidates frozen at 23:50:46, before the first candidate log (23:59:50); K-1 at 200 adds 868, 317 and 245 px of three named negatives, K-2 at 0.05 adds 245 px of one | `freeze-candidates.txt`, `times.log`, `cand-K1loose.log`, `cand-K2loose.log` |

The measurer's shipped clean differs from the pages `mangatl-run` stored in
2 px in all, one on p061 and one on p089, each by one grey level; the other
44 pages are identical (`stored.log`).

**How it could be wrong.** DV-1's check for forbidden paths reads the
scripts' text; it cannot show what a person or an agent opened. The
controls show each instrument can give the other answer once; they do
not review the code. DV-1 asks that `run-dev.log` carry the command
line; it holds the program's output only, and the command, with
`--no-translate`, is in `times.log`. The before block was taken after
the copy was made and before the run, since it checks the copy. The
writer's own scripts were read by nobody else.

### E-2 The cause (AC-1)

Everything measured is under Decided (1). The remaining figures, all
`ac1-masks.log` and `ac1-cleans.log`:

| Call on p084 | Glyph's ink outside the mask | In the growth | Mask px added | Holder, path | Page's model calls | The lift's log |
|---|---|---|---|---|---|---|
| S, as shipped | 6 of 1,374 | no | 0 | `1138,243 88x345`, model | 6 | empty |
| N, the object with no function named | 6 | no | 0 | the same | 6 | empty; byte-equal to S |
| G, lifted in `_glyphs_touched` only | 0 | yes | 29 | `1138,243 91x345`, flat | 5 | the glyph's box, in `_glyphs_touched` |
| O, lifted in `_own_glyphs_taken` only | 0 | no | 29 | the same, flat | 5 | the glyph's box, in `_own_glyphs_taken` |
| B, lifted in both | 0 | yes | 29 | the same, flat | 5 | the glyph's box, in `_glyphs_touched` |
| a plain 81 for the whole page | 0 | yes | 41 | the same, flat | 5 | - |

- **Another cause was looked for and not found.** Of the mark's 91 px, 68
  lie on the glyph's own source ink, 0 on any other source ink, 4 on grey
  edge pixels and 19 on paper. The two blobs are 3.0 and 0.0 px from the
  nearest of the glyph's six outside pixels. The only ink in the holder's
  4 px ring as shipped is those six pixels; with the limit lifted the
  ring's darkest pixel is 253. The holder's three other oversized
  components (`1169,249 54x75`, `1147,250 24x75`, `1149,506 30x72`) have
  0 px outside under both masks. The clean with the source altered was
  not made: the Contract owes it only if the mark survives the lift.
- **Cleans on p084:** S, 6 calls, mark 91 px (colour 144 / 109); S again,
  identical; B, 5 calls, no mark (0 / 0); B with the flat fill off, 17
  calls, no mark (0 / 0). By the writer's eye that last one shows a
  just-visible paler ghost where the character was, which the rules do
  not count and which production's flat fill would not draw.
- **p095, the glyph that is not cut.** No mark as shipped or lifted. The
  Contract expected the lift to change nothing there, and **that did not
  hold**: lifting adds 12 mask px and the holder goes from the model path
  to flat (`1120,1101 85x256`, 3 calls to 2). Here the ring in
  `_glyphs_touched` does refuse the glyph (0.8125 to 0.8135), and
  `_own_glyphs_taken` takes it. As shipped the colour reading sees 13 px
  over 8 and 3 px over 64 that the grey rule does not call a mark; by the
  writer's eye that is one pale speck of two or three pixels, gone when
  lifted.
- **The holder figures and the zone figures are different counts, both
  right.** `marks.log` gives the holder 85 ink px, 62 of them on source
  ink, and colour 133 / 100; `ac1-cleans.log` gives the zone 91, 68 and
  144 / 109. The zone adds the pixels the lifted mask gains, among them
  the six the shipped mask left on the page.
- MT-190's "67 of the component's 85 ink pixels on the cleaned page are
  on that glyph" was counted against MT-190's mark, not the ink
  component. This run's nearest figure is 62 of 85. It was not re-derived
  under MT-190's definition.

**How it could be wrong.** One glyph, and every clean is one run of the
model, though the shipped clean was made twice and came out identical.
The verdict is the grey rule's at a threshold of 128 with a 6 px floor;
the colour reading and the eye agree with it here. The lift is a
comparison object the script puts in place of the constant; DV-2 shows
it inert when empty and acting on one box, and nobody has reviewed it.
"Flat" and "model" are production's own verdicts read through a
sentinel. That the ring passes at 0.849 against 0.84 is a bisection of
production's arithmetic, given as a bracket a thousandth wide.

### E-3 How often (AC-2)

**A mark, restated** (MT-190's audit, E-4): on a cleaned page, an
8-connected blob of at least 6 px at grey 128 or under, inside the mask,
counted inside each truth region's polygon and, apart, outside all of
them; a mask component "has a mark" when it holds a pixel of the first
kind of blob or has one of the second. Where two masks are compared the
same rule is read over the zone, the shipped component together with
what the changed mask adds to it. Colour is read beside it: pixels whose
largest difference from the paper value over the three channels is more
than 8, and more than 64.

*Measured, mechanical* (`over.log`; recounted from `over.json` in
`audit-verify.log`): the mask touches **67 oversized components** on the
46 pages, in 54 holders; **36 are cut and 31 are whole**. Four more
components over 71 px are taken by the growth as dashes. These are
planning's figures exactly. 27 of the 54 holders have a mark
(`marks.log`).

*Classes, an eye's judgement, frozen blind* (`eye.tsv`; `join.log`;
`audit-verify.log`): **32 `lettering`, 29 `not lettering`, 6 `not sure`.**

| Class | All | Cut | Cut, with a mark in a holder | Whole, with a mark in a holder |
|---|---|---|---|---|
| `lettering` | 32 | 1 | 1 | 4 |
| `not lettering` | 29 (18 outline, 7 art, 2 frame, 2 tone) | 29 | 24 | 0 |
| `not sure` | 6 | 6 | 6 | 0 |

**AC-2's three numbers: 32 oversized pieces of lettering on 46 pages; 1
of them is cut; that 1 leaves a mark.** It is the glyph.

- The four whole `lettering` components in a marked holder are not four
  more cases. Three share the glyph's holder and its mark (`1147,250
  24x75`, `1149,506 30x72`, `1169,249 54x75`). The fourth is p061
  `1118,1359 18x73`, a stroke of ル, whose holder `1109,1251 94x284` is
  marked by p061's プ and by outline (E-5).
- Of the 32, by the classing eye's notes: 25 are printed speech, 5 are
  characters on a drawn door plate on p089 (第, 外, 科: "sign lettering,
  neither speech nor a sound effect"), and 2 are hand-drawn sound effects
  (p061 `1118,1359 18x73`, p097 `783,1731 10x81`). 13 are on p105, set in
  type up to 118 px, all whole. Half of the 32 are in flat-filled holders
  (16; `audit-verify.log`).
- **The control holds.** The list has both glyphs, classed `lettering`,
  and all five of MT-152's named negatives, each classed `not lettering`
  (outline). The mask touches all five (40, 55, 41, 74 and 11 px,
  `over.log`); there is none it does not touch.
- **The share separates the classes on these pages, with one component
  between.** All 32 `lettering` components have a share of 0.9869 or
  more; all 29 `not lettering` have 0.1505 or less; five of the six `not
  sure` are at 0.037 or less and one, p061's プ, is at 0.652
  (`audit-verify.log`; the table below). The Contract's "34 at 0.150 or
  under and 32 at 0.987 or over" is the same split in three decimals:
  unrounded, the two at the edges are 0.1505 (p075 `529,66 45x104`) and
  0.9869 (the glyph).
- **Colour beside the marks, for the `lettering` holders** (`join.log`):
  0 px over 8 levels in the flat holders and in the unmarked speech
  holders on the model path but for 11 px in p095's and 1 px in one of
  p105's; 133 in the glyph's; 331 in p061 `1109,1251`. The three
  door-plate holders on p089 read 6,838, 3,671 and 2,688 px; the plate is
  dot tone, the model fills the erased characters with tone, and the
  reading takes tone for colour there (the measurer's caution; the writer
  looked at these on `after-freeze/whole-04.png`). Those three figures
  are not leftovers.

The whole list. "Share" is the component's ink inside the detector's raw
union over its area. The mark figures are the holder's by the plain
rule, in pixels inside the truth's polygons + outside them.

| Page | Component | Ink px | Outside the mask | Share | Class (kind) | Holder: path, mark by the plain rule (px in truth + outside it) |
|---|---|---|---|---|---|---|
| p061 | `172,1633 1069x367` | 95032 | 91781 | 0.032 | *not sure* | `1135,1638 91x245` model, **mark** 0+1015; `239,1698 81x206` model, **mark** 0+339 |
| p061 | `176,0 1065x835` | 334463 | 331646 | 0.006 | not lettering (tone) | `661,109 61x206` model, **mark** 4705+36; `661,352 61x352` model, **mark** 4832+34 |
| p061 | `1086,1231 117x120` | 1331 | 418 | 0.652 | *not sure* | `1109,1251 94x284` model, **mark** 0+172 |
| p061 | `1118,1359 18x73` | 428 | 0 | 1.000 | **lettering** | `1109,1251 94x284` model, **mark** 0+172 |
| p063 | `176,1081 1064x333` | 90739 | 90123 | 0.004 | *not sure* | `896,1138 188x245` model, **mark** 264+223 |
| p066 | `183,0 481x763` | 36964 | 35523 | 0.037 | *not sure* | `548,114 72x219` model, **mark** 0+530 |
| p066 | `393,1324 354x676` | 28800 | 28785 | 0.000 | not lettering (outline) | `407,1341 154x247` model, **mark** 7+6 |
| p066 | `548,97 87x103` | 366 | 326 | 0.066 | not lettering (outline) | `548,114 72x219` model, **mark** 0+530 |
| p066 | `751,1321 494x679` | 18205 | 18201 | 0.000 | not lettering (outline) | `1054,1376 144x214` model, no mark |
| p066 | `1217,159 25x89` | 330 | 0 | 1.000 | **lettering** | `1213,126 71x182` model, no mark |
| p070 | `1142,721 49x108` | 279 | 273 | 0.000 | not lettering (outline) | `1148,738 38x72` model, **mark** 0+10 |
| p071 | `171,787 1066x460` | 50009 | 49635 | 0.005 | not lettering (tone) | `202,814 53x153` model, **mark** 0+2309 |
| p075 | `1,0 585x565` | 9837 | 9831 | 0.000 | not lettering (outline) | `98,336 36x77` model, **mark** 68+50 |
| p075 | `2,258 168x161` | 923 | 868 | 0.001 | not lettering (outline) | `125,275 39x85` model, **mark** 159+49; `98,336 36x77` model, **mark** 68+50 |
| p075 | `285,987 130x96` | 375 | 372 | 0.000 | not lettering (outline) | `355,1004 90x201` model, **mark** 29+0 |
| p075 | `418,1115 93x91` | 401 | 360 | 0.072 | not lettering (outline) | `355,1004 90x201` model, **mark** 29+0 |
| p075 | `529,66 45x104` | 319 | 245 | 0.150 | not lettering (outline) | `536,68 34x87` model, **mark** 40+21 |
| p078 | `801,1 613x700` | 50415 | 50411 | 0.000 | not lettering (frame) | `816,479 177x212` model, no mark |
| p081 | `458,86 246x322` | 1497 | 1469 | 0.003 | not lettering (outline) | `504,113 145x263` model, **mark** 8+19 |
| p082 | `256,548 76x73` | 2592 | 0 | 1.000 | **lettering** | `252,543 86x348` flat, no mark |
| p084 | `258,247 48x75` | 626 | 0 | 1.000 | **lettering** | `220,238 91x173` flat, no mark |
| p084 | `1146,420 81x73` | 1374 | 6 | 0.987 | **lettering** | `1138,243 88x345` model, **mark** 75+10 |
| p084 | `1147,250 24x75` | 443 | 0 | 1.000 | **lettering** | `1138,243 88x345` model, **mark** 75+10 |
| p084 | `1147,758 76x75` | 1819 | 0 | 0.997 | **lettering** | `1138,667 86x253` model, no mark |
| p084 | `1149,506 30x72` | 743 | 0 | 1.000 | **lettering** | `1138,243 88x345` model, **mark** 75+10 |
| p084 | `1153,676 67x72` | 1016 | 0 | 1.000 | **lettering** | `1138,667 86x253` model, no mark |
| p084 | `1169,249 54x75` | 1461 | 0 | 0.999 | **lettering** | `1138,243 88x345` model, **mark** 75+10 |
| p088 | `177,0 1067x2000` | 661674 | 659884 | 0.002 | not lettering (art) | `841,66 386x157` model, **mark** 3346+389 |
| p088 | `976,222 7x123` | 180 | 179 | 0.000 | not lettering (art) | `841,66 386x157` model, **mark** 3346+389 |
| p088 | `1064,1 8x155` | 250 | 241 | 0.024 | not lettering (art) | `841,66 386x157` model, **mark** 3346+389 |
| p088 | `1115,5 6x150` | 242 | 231 | 0.008 | not lettering (art) | `841,66 386x157` model, **mark** 3346+389 |
| p088 | `1164,2 10x149` | 240 | 233 | 0.017 | not lettering (art) | `841,66 386x157` model, **mark** 3346+389 |
| p089 | `486,204 25x89` | 315 | 0 | 1.000 | **lettering** | `482,171 70x181` flat, no mark |
| p089 | `552,1199 65x90` | 2362 | 0 | 0.997 | **lettering** | `551,1191 74x106` model, no mark |
| p089 | `687,1361 555x639` | 81934 | 81929 | 0.000 | not lettering (outline) | `838,1404 69x213` model, **mark** 0+6 |
| p089 | `718,1204 39x84` | 912 | 0 | 1.000 | **lettering** | `709,1195 79x102` model, no mark |
| p089 | `760,1210 19x77` | 632 | 0 | 1.000 | **lettering** | `709,1195 79x102` model, no mark |
| p089 | `801,1212 31x76` | 1005 | 0 | 1.000 | **lettering** | `791,1195 73x102` model, no mark |
| p089 | `833,1204 28x84` | 651 | 0 | 1.000 | **lettering** | `791,1195 73x102` model, no mark |
| p089 | `1067,166 25x89` | 340 | 0 | 1.000 | **lettering** | `1063,133 106x154` flat, no mark |
| p091 | `0,784 595x531` | 20071 | 20053 | 0.000 | not lettering (outline) | `451,789 118x242` model, **mark** 7+8 |
| p091 | `600,785 639x523` | 68028 | 67793 | 0.000 | not lettering (frame) | `603,1060 157x240` model, **mark** 10+196 |
| p094 | `174,1394 534x606` | 8326 | 8322 | 0.000 | not lettering (outline) | `215,1656 178x215` model, no mark |
| p094 | `187,1405 509x490` | 34183 | 34179 | 0.000 | not lettering (outline) | `544,1438 115x243` model, **mark** 0+7 |
| p094 | `231,250 72x60` | 105 | 96 | 0.038 | not lettering (outline) | `241,290 22x64` model, no mark |
| p094 | `304,250 102x191` | 328 | 317 | 0.009 | not lettering (outline) | `266,290 114x245` model, no mark |
| p095 | `1126,1140 77x43` | 791 | 0 | 0.990 | **lettering** | `1120,1101 83x256` model, no mark |
| p097 | `177,967 1064x254` | 152114 | 151031 | 0.006 | *not sure* | `893,1159 59x52` model, **mark** 0+701 |
| p097 | `783,1731 10x81` | 375 | 0 | 1.000 | **lettering** | `759,1662 55x193` flat, no mark |
| p098 | `597,693 642x673` | 85031 | 85009 | 0.000 | not lettering (outline) | `713,707 76x216` model, **mark** 8+7 |
| p104 | `178,0 479x764` | 28590 | 28540 | 0.001 | not lettering (outline) | `505,89 97x247` model, **mark** 22+24 |
| p105 | `165,177 118x113` | 3833 | 0 | 1.000 | **lettering** | `156,168 137x131` flat, no mark |
| p105 | `171,861 109x114` | 2621 | 0 | 1.000 | **lettering** | `162,851 127x134` flat, no mark |
| p105 | `171,1003 73x104` | 2285 | 0 | 1.000 | **lettering** | `162,994 133x123` flat, no mark |
| p105 | `175,732 99x100` | 2029 | 0 | 1.000 | **lettering** | `166,722 129x118` flat, no mark |
| p105 | `176,453 51x108` | 1416 | 0 | 1.000 | **lettering** | `167,445 114x125` flat, no mark |
| p105 | `179,604 47x84` | 1098 | 0 | 1.000 | **lettering** | `170,595 65x102` flat, no mark |
| p105 | `186,317 76x112` | 2925 | 0 | 1.000 | **lettering** | `177,308 94x130` flat, no mark |
| p105 | `260,353 981x1647` | 626974 | 626704 | 0.000 | not lettering (art) | `1066,848 33x34` model, **mark** 692+0 |
| p105 | `1036,584 24x105` | 1074 | 0 | 1.000 | **lettering** | `1027,574 119x124` model, no mark |
| p105 | `1038,307 55x81` | 1125 | 0 | 1.000 | **lettering** | `1029,299 122x131` flat, no mark |
| p105 | `1038,444 52x107` | 1363 | 0 | 1.000 | **lettering** | `1029,435 114x126` flat, no mark |
| p105 | `1041,171 101x115` | 3530 | 0 | 1.000 | **lettering** | `1033,163 119x132` flat, no mark |
| p105 | `1070,349 64x72` | 1378 | 0 | 1.000 | **lettering** | `1029,299 122x131` flat, no mark |
| p105 | `1072,585 65x104` | 2140 | 0 | 1.000 | **lettering** | `1027,574 119x124` model, no mark |
| p106 | `174,0 1066x760` | 382196 | 381783 | 0.001 | *not sure* | `1157,338 24x28` model, **mark** 0+344 |
| p107 | `632,490 192x83` | 1302 | 1290 | 0.000 | not lettering (art) | `665,565 69x182` model, **mark** 10+22 |

**How it could be wrong.** The list is mechanical and DV-4 controls it.
The classes are one reader's judgement of a crop, with no truth behind
them, and the three numbers move with them: if p061's プ is lettering,
they are 33, 2 and 2 (E-5). The classing eye saw the mask's outline on
its sheets, so a class could lean on how much of a thing the mask
covers; the clean split by share is therefore not independent evidence
that share measures "lettering". The writer looked after the freeze at
24 of the 67 (the fourteen of "Crops opened" that are components of the
list, and the ten on `whole-04.png`) and would class none differently;
the other 43 were looked at by the classing eye alone. "Oversized
lettering" counts ink components, so one character can be several rows
(僕 is two, 外 is two) and one row can be part of a character.

### E-4 The two candidates (AC-3)

Stated before measurement, in `candidates.txt`, as under Decided (2).
Each was run by the same script with one argument changed, over the 46
pages, with one clean by the real inpainter (`cand-K1.log`,
`cand-K2.log`).

**The `lettering` components taken whole.** One is cut, and both take it:
the glyph, 6 px outside to 0. The other 31 are whole under the shipped
mask and stay so. Under K-1, 9 listed components newly enter the growth;
under K-2, 21, of which 20 were already whole.

**The hazard listing, every entry** (components over 71 px gaining a mask
pixel, and the five named negatives whatever they gain; classes from
`eye.tsv`; "still ink" from `audit-hazard-ink.log`, the component's
source ink that is still at grey 128 or under on the cleaned page,
today's and the candidate's):

| Candidate | Component | Class | Mask px added, of its ink | Still ink: today, candidate | Crop |
|---|---|---|---|---|---|
| K-1 | p094 `231,250 72x60` | not lettering (outline) | **96 of 105** | 104, **6** | `crops/hazard-K1-p094-231-250.png` |
| K-1 | p084 `1146,420 81x73` | lettering | 6 of 1,374 | 68, 0 | `crops/hazard-K1-p084-1146-420.png` |
| K-1 | p094 `304,250 102x191`, named negative | not lettering (outline) | **1 of 328** | 327, 327 | `crops/hazard-K1-p094-304-250.png` |
| K-1 | p066 `548,97 87x103`, named negative | not lettering (outline) | 0 of 366 | 358, 358 | `crops/hazard-K1-p066-548-97.png` |
| K-1 | p075 `2,258 168x161`, named negative | not lettering (outline) | 0 of 923 | 922, 922 | `crops/hazard-K1-p075-2-258.png` |
| K-1 | p075 `418,1115 93x91`, named negative | not lettering (outline) | 0 of 401 | 382, 382 | `crops/hazard-K1-p075-418-1115.png` |
| K-1 | p075 `529,66 45x104`, named negative | not lettering (outline) | 0 of 319 | 312, 312 | `crops/hazard-K1-p075-529-66.png` |
| K-2 | p084 `1146,420 81x73` | lettering | 6 of 1,374 | 68, 0 | `crops/hazard-K2-p084-1146-420.png` |
| K-2 | p066 `548,97 87x103`, named negative | not lettering (outline) | 0 of 366 | 358, 358 | `crops/hazard-K2-p066-548-97.png` |
| K-2 | p075 `2,258 168x161`, named negative | not lettering (outline) | 0 of 923 | 922, 922 | `crops/hazard-K2-p075-2-258.png` |
| K-2 | p075 `418,1115 93x91`, named negative | not lettering (outline) | 0 of 401 | 382, 382 | `crops/hazard-K2-p075-418-1115.png` |
| K-2 | p075 `529,66 45x104`, named negative | not lettering (outline) | 0 of 319 | 312, 312 | `crops/hazard-K2-p075-529-66.png` |
| K-2 | p094 `304,250 102x191`, named negative | not lettering (outline) | 0 of 328 | 327, 327 | `crops/hazard-K2-p094-304-250.png` |

Counted: K-1 adds pixels to 2 `not lettering` components, 0 `not sure`, 0
new; K-2 to none of any of the three (`join.log`). Each crop shows the
source, the marked source, today's clean, K-1's and K-2's, with
six-times enlargements; the K-1 and K-2 files of one component are the
same picture. The writer looked at every one and wrote a note for each
entry in `eye-marks.tsv`. For K-1 on p094 the eye and the count agree:
the arc is gone. For every entry with 0 px added, the writer could find
no difference between today's panel and the candidate's, and the counts
say none of the component's pixels changed value. The one named negative
K-1 adds a pixel to keeps all its ink; what the writer sees change
beside it is the neighbouring arc fading out just before the join.

**The marks, by zone.**

| | K-1 | K-2 |
|---|---|---|
| Zones whose mask changes | 4 | 2 |
| Marks removed / gained / in both / in neither | 1 / 0 / 1 / 2 | 1 / 0 / 0 / 1 |
| The glyph's zone, mark px and colour | 91 to 0; 144 / 109 to 0 / 0 | the same |
| Truth regions with a remnant | 20 to 20; p084 `t0` 132 px to 57 px | the same |
| Model calls, shipped 151 | 149 | 150 |

**The zone total for K-1 on p094 is erased outline, not improvement**
(the measurer's caution, which the writer checked). In the zone of p094
`241,290 22x64` the log reads 103 px of mark as shipped and 8 px under
K-1, counted as a mark "in both", and its total line reads "mark px 194
-> 8". The 103 px are the balloon's own outline: drawn on the source,
outside the shipped mask, untouched by today's clean, and counted only
because the zone rule reads the shipped page over the pixels K-1 adds.
K-1 erases that stretch. By the plain rule, each page on its own mask,
that holder has **no** mark today and K-1's has one of 8 px, the trace
of the arc it rubbed out: K-1 **gains** a mark there
(`audit-k1-p094.log`, the writer's recount from the measurer's saved
mask and page; `marks.log` for today's). K-2 has no such zone.

**The mask pixels changed anywhere else.** None, for either: every added
pixel is in a zone of an oversized component, and none is removed
(`cand-K1.log`, `cand-K2.log`). By what they lie on (`audit-added.log`):
K-1's 514 are 103 px of ink of components over 71 px (96 + 6 + 1), 0 px
of ink of smaller components and 411 px that are not ink; K-2's 41 are 6
px of the glyph and 35 px that are not ink.

**Cleaned pixels that differ outside every changed zone:** 3,164 for K-1
(p061 2, p084 786, p094 2,376) and 786 for K-2 (p084). They lie in
neighbouring mask components whose own mask did not change, and the
largest change among them is 6 grey levels (`audit-diffs.log`); no mark
appears or goes there. *Inferred, as MT-190 inferred:* a neighbour whose
mask or path changed alters what the model is given. Not tested. The 2
px on p061 under K-1 have an unchanged mask and page and differ by one
level; the measurer puts that to the inpainter varying between
processes, and did not look into it.

**The control.** At 200, K-1 adds 868 of 923 px of p075 `2,258 168x161`,
317 of 328 of p094 `304,250 102x191` and 245 of 319 of p075 `529,66
45x104`; at F = 0.05, K-2 adds 245 of 319 of p075 `529,66 45x104`
(`cand-K1loose.log`, `cand-K2loose.log`). Both loose settings also take
p061's プ whole (418 px), which neither stated setting touches. K-1's
loose setting adds 1 px of a component the shipped mask does not touch,
p094 `211,321 191x241`; it was not classed, since neither stated setting
reaches it.

*A third shape, not measured as a candidate:* the same share test placed
in MT-188's clause instead. Planning found it took the glyph and added
no pixel of a named negative at any share, which is a protection and
also a setting that can never show an outline taken; the Contract left
it out for that reason, and this run did not measure it.

**How it could be wrong.** One clean per candidate. "No `not lettering`
pixel added" depends on the classes of E-3 for the components the
candidate reaches, which for K-2 is the glyph alone. The hazard listing
names components over 71 px; ink of smaller components is covered only
by the writer's count in `audit-added.log`, from the measurer's saved
masks. K-2's wrapper and the listing code are unreviewed; DV-2 a and
DV-5 show the wrapper inert at F = 2.0 and able to list a named negative
at 0.05. K-2 took 231 s against K-1's 139 s for the same work, cause not
known.

### E-5 p061's プ, and the other five `not sure` (AC-2, AC-4 (3))

None of this is in the three numbers, because the classes are frozen and
these six are `not sure`. It is here because the count of cases a rule
rests on turns on the first of them.

**p061 `1086,1231 117x120`.** The classing eye: `not sure`, "hollow
sound-effect プ of the ring (プルルルル) inside a balloon, but its long
top bar runs left into the balloon outline and a stretch of that outline
up to the top of the balloon is red with it". The writer's reading, after
the freeze, with the cleaned page in view (`audit-p061.log`,
`eye-marks.tsv`, the user's sheet 2):

- *Measured:* 418 of its 1,331 ink pixels are outside the mask, all
  within x 1086 to 1150. 309 of them are in the thirty rows the bar
  crosses (y 1260 to 1289); 109 are above and below those rows, where
  only the outline runs. On today's cleaned page 509 of the 1,331 are
  still ink: the 418 never erased, and 91 inside the mask.
- *Measured:* its holder's mark, 172 px, is four blobs. Two, of 59 and 60
  px, are thin horizontal runs at y 1261 to 1264 and 1274 to 1276, x
  1149 to 1184: the two lines of the bar, continued across the erased
  area. Two, of 11 and 42 px, are at the foot of the balloon, y 1515 to
  1532.
- *By the writer's eye:* what is left is **a leftover of the letter**: the
  long hollow top bar of プ, two thin lines running from the balloon's
  left outline about two thirds of the way across an otherwise empty
  balloon. Its left part was never in the mask, and the cleaner drew the
  two lines on across the part that was. The balloon's outline is whole
  and is correctly there, and the two small blobs at the foot are outline
  too. So of the 172 px, 119 are the letter and 53 are drawing that
  belongs.
- **So by the writer's reading this is a second case of the symptom, and
  the classing eye's `not sure` is fair as a class of the component:**
  the component is a letter and a stretch of outline in one piece of ink.

**What it adds to the case for building, and what it does not.** It adds
one to the count of oversized lettering that is cut and leaves a mark: 2
by the writer's reading where the frozen classes give 1. **It adds
nothing to the case for K-2 or K-1, because neither takes it**: its share
is 0.652 against 0.9, and its sides are 117 and 120 against 81. And it
counts against any looser rule of the same kind: the only settings that
take it are the two loose ones, and they take the whole component, the
109 px or more of outline with the letter. *Not measured:* which test
refuses it at the shipped settings, and what a clean with it taken whole
looks like; the loose settings were run for their masks only. So the
recommendation still rests on one case; what p061 shows is that the next
oversized letter to be cut may be of a kind this rule cannot take.

**The other five**, each with the classing eye's reason and what the
writer saw on the cleaned page (`eye-marks.tsv`; the user's sheets 2 and
3). In all five the component is page-sized, because lettering touches
something drawn, and no rule that takes a whole component could take the
lettering without the drawing.

| Component, holder | Why `not sure` | On today's cleaned page, by the writer's eye |
|---|---|---|
| p061 `172,1633 1069x367`, holder `1135,1638 91x245` (mark 1,015 px) | the プ and first ル of a second プルルルル run into the outline, which runs into tone and the panel border | the bar of プ is left as a wedge under the balloon's top edge, and the cleaner has drawn a long doubled streak down the balloon that is not on the source |
| the same component, holder `239,1698 81x206` (339 px) | the same, a third balloon | the bar of プ is left as a doubled line across the top of the balloon |
| p063 `176,1081 1064x333`, holder `896,1138 188x245` (264 + 223 px) | the で of 病院で touches the caption's bottom border | the caption is emptied and its border intact; one dark dot is left on the border where で touched it |
| p066 `183,0 481x763`, holder `548,114 72x219` (530 px) | the cross bar of ち pokes through the outline, so ちゅ, outline and hair are one shape | the cross bar is left as one long line across the balloon; pale smears on the tone outside the outline, lower right (the diff review reads this as the outline itself smudged) |
| p097 `177,967 1064x254`, holder `893,1159 59x52` (701 px) | a hand-written チャ in a small white balloon reaches the black background | both bars of チ are left; the lower left of the balloon is filled with a speckle that is not on the source |
| p106 `174,0 1066x760`, holder `1157,338 24x28` (344 px) | a small dark upright blot in line tone; character or drawn mark, it could not tell | its top third is left as a black block and the rest is a patch of tone that does not meet the tone around it. The writer cannot say what the bar is either |

The marks in pixels are the holders' by the plain rule (`marks.log`) and
count everything dark the rule finds, outline that belongs included; the
writer split letter from outline by measurement for p061 `1109,1251`
only.

**How it could be wrong.** Every reading in this block is one eye on a
crop, made after the freeze by someone who had read the whole story and
knew what the count said. The split of p061's 418 px into bar and
outline is by row band, not by tracing the stroke: the thirty rows of
the bar also hold the few pixels of outline that cross them. "The
cleaner drew the lines on" is read from where the blobs lie against the
mask's edge. Whether a hand-drawn sound effect in a balloon is "the
balloon's own lettering" is a product question, put as Q-2. The writer
looked at the seven holders of the six `not sure` components and at no
other marked holder of a `not lettering` component, so "five balloons on
three pages" is what was seen, not a count of the set.

## What would have to be true for this to be wrong

- **The classes are wrong where it matters.** If one of the 29 `not
  lettering` components, all cut, is in fact a piece of lettering, then
  more than one glyph is cut and the count of cases changes. Their shares
  are all 0.1505 or under, so K-2 would take none of them either way.
- **p061's プ is the common case and 本 the rare one.** Then the problem
  worth a story is letters joined to outlines (FU-2), and K-2 is a rule
  for the kind that happens least.
- **Oversized printed lettering is commoner elsewhere than on these 46
  pages**, for instance in a chapter set in larger type or scanned at a
  higher resolution, where 71 px is a smaller share of a character. Then
  one case in 46 pages understates the benefit. Nothing here measured
  another chapter.
- **The benchmark chapter has such a glyph in a balloon the user named.**
  No benchmark page was opened; the verdict would then be about the wrong
  population.
- **The mark rule misses what the user sees, or sees what the user does
  not mind.** A 16 px wedge is called a mark and so is a balloon's own
  outline where the mask reaches it; the rule cannot tell them apart, and
  only the glyph's mark and p061's were split by eye and measurement.
- **0.9 is wrong off these pages in a way these pages cannot show.** If
  detectors' regions routinely cover nine tenths of something over 71 px
  that is not lettering, K-2 would erase the last tenth of it. None of
  the 35 components here that are not `lettering` has a share above
  0.652.
- **One run is not representative.** Every count with the real inpainter
  is from one clean, except p084's shipped clean, made twice and
  identical.

## What was not checked

- No benchmark page, crop, project or truth file, in any copy.
- Why the detector's own regions stop 6 px short of 本's stroke, and
  whether that is usual for large type.
- MT-190's 2,107 for p095 and its 67 of 85 for p084 were not counted
  again under MT-190's definitions; the reasons given for the differences
  are planning's.
- Which test refuses p061's プ at the shipped settings, and any clean
  with it taken whole. The loose settings were measured on masks only,
  as the Contract plans.
- The class sheets were not opened by the writer, and 43 of the 67
  classes were seen by the classing eye alone. The writer checked that
  the frozen file has 67 rows matching the list, no duplicate note, and
  the hash the freeze names, and no more than that.
- The 20 marked holders of `not lettering` components (between them they
  hold the 24 cut rows of E-3's table whose holder has a mark; `join.log`,
  and the diff review's `D:\bench\review\mt191\review\table.log` for the
  20) were not looked at on the cleaned page for what their marks are,
  except p066 `548,114 72x219`, which also holds a `not sure` component.
  Four more, p075 `125,275 39x85`, `98,336 36x77`, `355,1004 90x201` and
  `536,68 34x87`, are in the hazard crops opened for three named negatives;
  those were read for whether a rule changes them, not for what their marks
  are. Which of their marks are outline drawn back and which are defects is
  MT-190's open question and is still open.
- `after-freeze/whole-01.png` to `whole-03.png` and `whole-05.png`, the
  measurer's `after-01.png` to `after-19.png` as sheets, `loose-01.png`
  and the loose settings' hazard crops were not opened by the writer. The
  crops of the cut and doubtful components were opened one by one from
  `crops/`.
- The cleaned pixels that differ outside the changed zones were measured
  (at most 6 levels) and not looked at.
- K-2 at any F other than 0.9 and 0.05. "Every F above 0.652 and up to
  0.9869" is read off the shares, not run.
- The third shape, a share test inside MT-188's clause, was not measured.
- No time was measured for the clean alone. K-2 saves one model call on
  these pages.
- The writer's scripts were not timed through `t.sh`, apart from the
  join, and none was read by anyone else.
- Whether hand-drawn sound effects in balloons are meant to be erased at
  all (Q-2).

### Crops opened

By the writer, after the freeze, all under `D:\bench\review\mt191\`:

- AC-1, in colour: `crops/ac1-p084-source`, `-S`, `-S-again`, `-B`,
  `-B-flat-fill-off`, and `crops/ac1-p095-source`, `-S`, `-B`, each as the
  page-size crop and the six-times `-glyph-6x.png`;
- the cut `lettering` component and the six `not sure`:
  `crops/after-p084-1146-420.png`, `after-p061-1086-1231.png`,
  `after-p061-172-1633-part1.png`, `-part2.png`,
  `after-p063-176-1081.png`, `after-p066-183-0.png`,
  `after-p097-177-967.png`, `after-p106-174-0.png`;
- every hazard entry of both stated candidates: `crops/hazard-K1-*.png`,
  seven files; the six `hazard-K2-*.png` are byte-identical to K-1's of
  the same component (`cmp`), each showing both candidates' panels;
- `after-freeze/whole-04.png`, for the door plates of p089;
- `after-freeze/user-01.png`, the measurer's sheet for the user, to judge
  whether it could be read;
- the writer's own enlargements, `audit/p061-pu-3x.png`,
  `audit/p061-bottom.png`, `audit/p097-zoom.png`, `audit/p106-zoom.png`,
  and the three finished sheets for the user.

One note per judged crop is in `out/eye-marks.tsv`, 27 rows; `cut -f5 |
sort | uniq -d` over it prints nothing.

**The user's sheets:** `D:\bench\review\mt191\sheet-for-user-1.png` to
`sheet-for-user-3.png`. The sheets `join.py` made
(`after-freeze/user-01.png` to `user-05.png`) label their panels with the
story's own names and enlarge where ink leaves the mask, not where the
leftover is, so the writer remade them with captions in plain words: the
original page, the page as cleaned today, and with each rule. Sheet 1 has 本
on p084 under both rules and the outline on p094 that K-1 erases; the named
negative beside it, p094 `304,250 102x191`, of which K-1 adds 1 px, is at
the right edge of that picture and is not captioned, since none of its ink
changes; sheet 2 has p061's プ and the two other balloons of that sound
effect; sheet 3 has the other four `not sure` places. Every `not sure` is
on sheets 2 and 3. For those, only the original and today's clean are
shown, because neither rule changes a pixel in those windows
(`audit-user-sheets.log`: 0 px differ in each).

## Contract claims that did not hold

1. **"The lift does nothing where nothing is cut" (C-4, p095).** It adds
   12 mask px and moves the holder to the flat fill (E-2).
2. **C-6's zone rule counts outline the shipped mask never touched as a
   mark, wherever a candidate reaches an outline.** Applied as written,
   with the plain rule beside it (E-4).
3. **"Two oversized glyphs on 46 pages" (`## Context`).** There are 67
   oversized components and 32 pieces of oversized lettering; planning
   had already found the 67.
4. **The audit-writing agent looks at all 67 crops (the story's Q-1 as
   answered; C-1, C-5).** A separate blind dispatch classed them; the
   writer looked at 24 after the freeze. It is Q-3.
5. **DV-1, "`run-dev.log`'s command line".** The command is in
   `times.log` (E-1).
6. **The user's sheet as C-5 plans it** (source, shipped clean and
   candidate clean with a six-times enlargement of every listed
   component) is the measurer's `user-*.png`; what the user is pointed
   to is the writer's three sheets, which show fewer panels.
7. **"About nine sheets" (C-5).** 69 panel sets on 10 sheets: two
   page-sized components of p061 have two holders too far apart for one
   window (`class-sheets.log`).

Planning's figures that were measured again all held: 67, 36, 31, 54 and
4; the five negatives' pixels in the mask; 6 to 0 and 29 px on p084; 41
px for a plain 81; 461 px and 1 px on p094; 868, 317, 245 and 245 px at
the loose settings.

## Spike code

All of it is in `D:\bench\review\mt191\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. The directory is kept until a story built from this audit,
or the user's decline, closes the question.

- **`common.py`.** Loads the 46 pages, the project (read-only, immutable)
  and the truth; the spy on `_glyphs_touched` that reads the raw union
  and the growth; `LiftBox`, the object that lifts the size limit for
  named boxes in named functions; the K-2 wrapper; the sentinel session;
  the mark rule, plain and by zone; the colour reading.
- **`over.py`, `count.py`, `inert.py`, `ac1_masks.py`, `ac1_cleans.py`,
  `clean.py`, `cand.py`, `stored.py`, `xcheck.py`, `llm.py`, `dv1.sh`,
  `t.sh`.** The measurements and their controls.
- **`panels.py`, `class_sheets.py`, `after_sheets.py`, `join.py`.** The
  sheets and the join.
- **`plan\`.** Planning's four scripts and logs.
- **The writer's, in `audit\`:** `verify.py` (the recount), `p061.py`,
  `haz.py`, `k1p094.py`, `added.py`, `diffs.py` (the five measurements
  named at the top), `cropclean.py`, `montage.py`, `user_sheets.py`.
  None loads the model; each reads the measurer's saved pages and masks.

What a later story may take: the method of E-2 (lift the limit for one
box through production's own `erase_mask` and read which test still
refuses it); the wrapper pattern, "the shipped function first, the
candidate's clause around it, and a setting at which it must change
nothing"; the list of E-3 as a way to find oversized components; and
K-2's statement in `candidates.txt`.

What it must re-derive and must not take: every count; the class of any
component, and the eye's notes, as a test oracle; F = 0.9, on pages
nobody has tuned on; and its tests, written first, with the hazards of
FU-1 as criteria.

## Stories filed

None. FU-1, FU-2 and FU-3 under "Decided" are proposals; each is the user's
to accept, and none is filed without the user.
