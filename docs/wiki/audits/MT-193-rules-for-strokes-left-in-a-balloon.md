# Rules for the letter strokes left in a balloon: three stated before they were run, what each finds, takes and costs - MT-193

Spike MT-193 (EPIC-13). Written on 2026-12-24 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override
seen), **the writer**. The writer did not plan, measure, class or
adjudicate this story. It worked from the output of four other pieces of
work. What each was given is quoted from the prompt the orchestrator
saved for it in `D:\bench\review\mt193\prompts\`.

- **The planner**, a `lead-po` (planned `fable`, resolved Fable 5.2 by
  its own record in the story). It wrote the story's Contract and
  **stated all three candidate rules**, in
  `D:\bench\review\mt193\candidates.md`, frozen at 2026-12-24 19:18:48.
  `prompts\planner.txt` told it: "Do not compute any candidate's result
  on any page before the freeze".
- **The measurer, M**, a `feature-developer` (planned `opus`; its report
  says it resolved to Claude Opus 5.6, `claude-opus-5-6`).
  `prompts\M.txt` told it: "Report numbers, not a verdict: the verdict is
  the writer's", and "A failed control is a result: record it, follow the
  contract's stop rules, do not adjust anything to make it hold." Its
  hand-back is `D:\bench\review\mt193\measuring-report.md`.
- **The reader**, a separate `lead-po` (planned `fable`; its report says
  Fable 5.2, `claude-fable-5-2`, "I was not told of any override").
  `prompts\reader.txt` is one sentence and is all it was sent: "Read
  `D:\bench\review\mt193\reader\START-HERE.md` and do what it says; open
  nothing outside that folder, not the story, not an audit, not any other
  folder under `D:\bench`; when you have run `freeze.sh`, report the files
  you opened, the commands you ran and the model you resolved to." Its
  report, as the orchestrator copied it, is `reader-report.md`.
- **The adjudicator**, a fresh `lead-po` (planned `fable`, resolved Fable
  5.2 by its own record). One control failed, and `prompts\adjudicate.txt`
  asked it what that failure makes `not established`. Its ruling is in the
  story, `## Notes`, "Adjudication of DV-5 a on p061". **That ruling binds
  this audit.**
- **The writer** was told (`prompts\writer.txt`): "The verdict is yours,
  between `no rule is worth building` and `not derivable on this set`.
  The adjudicator ruled the first of the three excluded and neither of
  these forced. Choose on what the evidence supports, say why the other
  was not taken, and say plainly what is and is not known. Do not reach
  for the tidier answer."

Every log named below is in `D:\bench\review\mt193\out\`. Every figure
was read by the writer from the log named beside it, not from a report. A
sum the writer made itself says so. `clean.log` holds bytes that `grep`
takes for binary; `clean-readable.log` is the same text without them, and
is what the writer read.

**Five things a reader should have before any number.**

1. **One control failed, on the page that matters most.** Each page is
   cleaned twice with the shipped mask in one process, and the two cleans
   must be equal. On p061 they differ in 2 px (`clean.log`). p061 holds
   three of the five sound-effect balloons, and the floor a rule must
   reach (P-1) is those three. By the adjudicator's ruling **no figure
   that passes through a clean of p061 is established**, and nothing in
   `## Decided` rests on one. Such figures are printed in `## Evidence`
   with the words `not established`. The six other pages cleaned differ in
   0 px, and their figures stand.
2. **Masks need no clean.** Whether a rule's mask covers the letter is
   computed without the inpainter, in another process (`masks.log`). Those
   figures are established, and the adjudicator recomputed p061's with a
   script of its own.
3. **The first run is the run of record.** p061 was not measured again
   for the record. Three repeats were ordered afterwards as a diagnosis.
   They are reported apart, in E-6, and they restore no figure.
4. **All three rules were stated by one planner who had every result of
   MT-192 in view.** None was stated blind. Six of their numbers are
   labelled `fitted`.
5. **The sample.** Five sound-effect balloons on three pages, three of
   them one sound effect drawn three times on one page, judged through
   one eye's markings, on the pages the rules were shaped on. No bench
   figure reads these balloons.

**Names.** These are MT-192's
(`docs/wiki/audits/MT-192-lettering-joined-to-an-outline.md`, "Names"),
restated before anything is counted.

- *Ink* is a pixel of the source page whose grey is 128 or under.
  *Paper* is a grey of 225 or over. *A component* is an 8-connected piece
  of ink, named by page and box, `x,y wxh`.
- *The mask* is what production's `erase_mask` returns for the page; here
  also *the shipped mask*. *The raw union* is the union of the detector's
  stored regions it starts from. *A holder* is a piece of the mask, with
  an id, `b01` to `b58`; its box is its *frame*.
- *The letter* and *unsure* are the two sets of ink MT-192's eye marked
  in a balloon: ink it read as lettering, and the few pixels at a join it
  could give to neither side. *The marking* is both. *The join* is the
  ink outside the marking that touches it.
- *The ceiling* is one clean of the page with the eye's marking added to
  the shipped mask. **The ceiling: a marking made by an eye, not a rule.**
  For b16, which has no marking, "the ceiling" is the clean with b16's
  piece put in by hand.
- *The six* are b01, b05, b06 (p061), b07 (p063), b09 (p066) and b41
  (p097). *The five* are the six without b07, a printed caption. *b16*
  (p075) is a seventh place: lettering left with no join. *The 51* are
  the other places, which a rule should leave alone.
- *A candidate* is a rule that makes the mask from what `erase_mask`
  receives and nothing else. There are three: A, B and C.
- *Ink newly in the mask* is source ink inside a candidate's mask and
  outside the shipped mask.
- *Found*: no blob of 6 px or more of the letter lies outside the
  candidate's mask (**the mask half**), and on the page cleaned with that
  mask no blob of 6 px or more of the letter is still ink (**the clean
  half**). Both must hold.
- *The zone* of a balloon is its frame grown by 32 px on every side.
- *P-1*: the candidate has found b01, b05 and b06. *P-2*: it puts 0 px of
  ink newly in the mask in each of the 51, and outside all 58 frames no
  component classed `not lettering` gains 6 px or more. *P-3*: in each of
  the five it has found, the outline lost and dark drawn that the ceiling
  clean does not also have, in blobs of 6 px or more, come to at most
  `L` = 20 px. A candidate `passes` when all three are `met`.

## Scope

- **What:** three candidate rules, stated in full and frozen before any
  was run; for each, what it finds of the six and b16, what ink it takes
  elsewhere on the 46 development pages, and what it costs on the cleaned
  page. Nothing is built. No source, test, constant, packaged model or
  truth document changes.
- **On what:** `D:\bench\blackjack-v1-ep02-03-mt193\`, a byte-for-byte
  copy of the 46 pages made for this story (`dv1-before.log`: "equal 46,
  different 0"), cleaned without translation (`run-dev.log`: "46 pages
  written ... 0 pages not cleaned"; the command line, with
  `--no-translate`, is in `times.log`). The truth document is the one the
  user confirmed on 2026-11-30, sha256
  `de46544a7a09cf57e1f86b9270fe27d9ebfcc2ec63057316ba4eaebe64baa1ae`,
  the same for the original and the copy before the first run and after
  the last (`dv1-before.log`, `dv1-after.log`); the writer's own
  `sha256sum` at 19:52:15 prints it again for both. No candidate reads
  it. MT-192's `eye.tsv` has sha256
  `87f6d38d52ffbf0730eb09f245d6abf0e38014631f93433c3a89d01d148a4fab`
  before, after, and at the writer's own check.
- **At which commit:** `HEAD` `3e2f3ab`, `origin/main` `8bf4952`, which is
  after MT-192's merge, both before the first run and after the last
  (`dv1-before.log`, `dv1-after.log`). `git diff --quiet origin/main HEAD
  -- src packaging tests` exits 0 both times. The erase mask of every one
  of the 46 pages equals the one MT-192's copy gives (`xcheck.log`: "pages
  whose erase mask differs 0; mask components on -mt193 342"). The stored
  cleaned pages of the two runs differ in 1 px of 1 level, on p061
  (`xcheck.log`). **During the third diagnostic repeat `HEAD` moved to
  `c17240f`**, a commit of the story file alone, made by the orchestrator
  (`dv1-after-repeats.log`); `src`, `packaging` and `tests` are equal in
  the two. The run of record and repeats 1 and 2 ran wholly at `3e2f3ab`.
- **No file of the benchmark chapter was opened in any copy** by the
  writer: nothing under `D:\bench\all-jp\`, `all-en\` or `dl\`, no
  `blackjack-v1-ep01*` path, and no live-run log or crop was read, listed
  or passed to a command, and the writer did not list `D:\bench\` or
  `D:\bench\review\`. The check on the scripts' text prints nothing over
  19 scripts (`dv1-after.log`), and over 25 when the writer ran it again
  with its own three among them. The writer can vouch for its own commands
  and for what the other records say, and for no more.
- **A slip by the measurer, disclosed by it.** Before it had read its
  brief it ran `ls` on `D:\bench\review\` itself. That printed file and
  folder names, forbidden ones among them (`epic13-live`, `p0NN.png`).
  By its report nothing of them was opened, read or passed to a command,
  and nothing under the three forbidden folders was listed
  (`measuring-report.md`, "A slip of mine against the brief"). Names
  only; this audit cannot check more than the report says.
- **Who stated the candidates, and what they had seen.** The planner, all
  three. The frozen file's section 1 says: "The planner had every result
  of MT-192 in view. No candidate here was stated blind." It also says
  "Nothing was computed", and that four images were opened, all MT-192's.
  The story's note PO-6 gives the reason no blind dispatch stated one.
- **What the reader was given.** The one sentence quoted above and the
  folder `D:\bench\review\mt193\reader\`: `START-HERE.md`, `INDEX.tsv`
  (id, page, window, frame), `freeze.sh`, `kit.sha256`, the template
  `reader.tsv`, and 28 images in `sheets\`, each a source crop with a
  frame and the same crop four times enlarged. 31 files were unchanged at
  its freeze (`freeze-reader.txt`) and at the writer's own
  `sha256sum -c` (31 OK). No cleaned page, mask, candidate's name or
  count is in it. `START-HERE.md` told it: "A mechanical rule drew the
  frames. Some of them are there as controls; you are not told which, or
  how many."
- **What the reader did beyond that, by its own report.** It opened all
  28 sheets and nothing else under `D:\bench`. **It made viewing aids of
  its own**, with the repository's Python, in its session's scratch
  folder: 28 close-ups with the frame drawn again in red, and four
  pictures that stitch overlapping windows of one page together (r01,
  r19 and r06; r13, r14 and r24; r20 and r22; r04, r11, r17 and r25, the
  last not viewed). So some classes used neighbouring windows of the same
  page, which `START-HERE.md` did not offer. A script of its own counted
  dark pixels on r18. Those files are not kept. **Its blindness rests on
  its instruction and its own report.** It could not avoid knowing the
  page numbers, that a rule drew the frames, and whatever the harness
  puts in every agent's context. The kit's path carries this story's id.
- **What the adjudicator read and did not read**, by its own record: not
  the diagnostic repeats, not the reader's key or kit. The reader's
  freeze (19:44:47) and the repeats (19:41 to 19:47) overlap in time; the
  reader's kit holds neither.
- **No paid call was made.** The run carries `--no-translate`, and
  `SELECT COUNT(*) FROM llm_call` on the copy's project prints 0 before
  and after (`dv1-before.log`, `dv1-after.log`). No bench run, gate run
  or self-test was made. The writer loaded no model.
- **What changed in the repository:** this file and the story (the
  pasted result blocks of DV-1 to DV-5, lines under `**Resolved:**`, the
  measurer's amendment written into C-7, and `## Diff review`).
- **Cost:** 681.2 s of machine time for the run of record (`times.log`,
  the writer's addition of its first eleven lines), and 367.6 s for the
  three repeats (`p061-repeat-times.log`, the writer's addition): 1,048.8
  s, against a budget of 45 minutes. The machine queue was shown free
  with nothing waiting before every run that loaded the inpainter
  (`run-status.log`, `p061-repeat-run-status.log`).

## Decided

The three rules, in a sentence each. **A, "paper on both sides":** ink
with the balloon's own paper on both sides of it is taken to be a
letter's stroke. **B, "follow the stroke until it forks":** from the ink
the detector covers, the ink is followed outward, and a stroke that ends
or forks is taken up to there. **C:** A unchanged, and also any small
piece of ink the detector mostly covers. All three let a piece in only
if the detector covers 0.6 of it and it brings 64 px into the mask.
Their full text is in E-1.

Every figure of what a rule finds is **shaped on five balloons, three of
them one sound effect on one page**. Those words stand for every figure
in this section.

### (1) The three conditions, for each candidate (AC-5 (1))

| | P-1, it finds | P-2, it takes nothing elsewhere | P-3, it costs no more than the ceiling | Result |
|---|---|---|---|---|
| **A** | `not met`, on the mask half alone (E-2; `masks.log`) | `not met` (E-3). By the reader's classes it hangs on 3 px; see below | `not established` (E-4, E-5) | **`does not pass`** |
| **B** | `not met`, on the mask half alone (E-2; `masks.log`) | `met` (E-3). It rests on one guess by the reader; see below | `not established` (E-4, E-5) | **`does not pass`** |
| **C** | `not met`, on the mask half alone (E-2; `masks.log`) | `not met` (E-3): 53 px in two of the 51 | `not established` (E-4, E-5) | **`does not pass`** |

No candidate carries a label. `one occasion` and `at a fitted value`
attach only to a candidate that meets P-1, and `stated after the first
result` applies to none: no candidate, number or condition changed after
the freeze (E-1).

**P-1, in plain words.** Each rule leaves a piece of the letter outside
its mask in at least one of p061's three balloons. That is measured from
masks alone, so the failed control does not touch it.

- A and C leave one blob of 12 px of the letter outside the mask in b05.
  They cover b01 (0 px outside) and b06 (2 px, no blob of 6).
- B leaves 160 px in two blobs outside in b01, and 137 px in two blobs
  in b06. It covers b05 (5 px, no blob of 6).
- On the other two pages no rule finds anything. b09: A and C leave one
  blob of 20 px outside the mask, B one of 10. b41: no rule changes its
  mask, and 132 px stay outside.
- The same holds at all 24 neighbouring settings of the fitted numbers,
  read on the mask half alone: at every one, some balloon of the three
  keeps a blob of 6 px or more outside the mask (E-2).

**Whether the clean half holds for any p061 balloon is `not
established`.** So "found" reads: A and C, 0 of 5 established, 2 `not
established` (b01, b06), 3 not found. B, 0 of 5 established, 1 `not
established` (b05), 4 not found. b07 is not found by any. b16 is found
by C only, on a page where the control held.

**`p2.log` prints two of these differently**, as `p2-noreader.log` did
before the reader. It prints P-1 `not
established` for all three, and P-3 of B as `not asked`. The script
takes a failed pair of cleans on p061 to void P-1 whole. The adjudicator
ruled otherwise: a condition that needs two things is `not met` once one
of them is measured false, and the mask half was measured with no clean.
And whether P-3 is asked of B depends on whether B found b05, which is
itself `not established`. This audit follows the ruling. Either reading
gives `does not pass` for all three.

**P-2 for A: the class that decides it is 3 px, and the masks say more
than the class does.** A takes 0 px in the 51. Outside the frames it
adds ink to three components. The reader's sheet split one of them into
four items, and the reader classed three `lettering` (311 px) and one,
r06, `not lettering` (3 px, a frame one pixel wide). The measurer's
rule, written down before any run, makes a component `not lettering` if
any item of it is. The Contract as planned asked for one item per
component, which was not made, so how the reader would have classed the
whole is not known. `p2.log` says `not met` and that is what the table
gives. Two things the diff review computed from the masks and MT-192's
marking stand beside it (`D:\bench\review\mt193\review\rv2.log`; the
diff review's folder, not `out\`). r06's 3 px are no part of what A
takes: they are ink 2 px from the taken piece that production's own
dilation brings in, and the eye marked none of them as letter. And in
r22, which the reader classed `lettering` on all the ink in its frame,
101 of the 187 px A gains are ink the eye did not mark: the balloon's
own line at b05's upper left. So by the reader A fails P-2 on 3 px; by
the eye's marking A puts 104 px of ink that is not letter into the mask
outside the frames, 101 of them in b05. The marking is not P-2's oracle.
It changes no class and no result.

**P-2 for B rests on one guess.** The reader classed seven items on p061
`lettering` on one reading: that a shape drawn three times there is a
hollow figure "70". It put that at about three in four. If the seven
were wrong, P-2 would be `not met` for B as well, and for A on 498 px
and not on 3. The writer looked at the source: the shape is the first
character of the phone's sound effect, プ, drawn hollow, whose two parts
look like a 7 and a 0. So the ink is lettering, as the reader classed
it, though not for the reason it gave. **The writer's look decides
nothing and changes no class** (E-3). By the eye's marking, 289 of the
331 px B gains outside the frames are letter, 8 unsure and 34 neither
(the diff review's `review\rv2.log`); that decides nothing either.

### (2) The verdict over the story (AC-5 (2))

**`not derivable on this set`**

Every candidate's result was nonetheless derived: none passes, and that
is established.

**What is known.**

- None of the three stated rules covers the letter in all three balloons
  of p061. Masks alone show it.
- A and C put 102 px of ink the eye did not mark into the mask in b05,
  against 25 for the hand marking and 21 for B. Masks alone show it
  (E-4). The 102 px are in b05's zone and outside its frame: the 101 px
  of (1) and one speck beside them. 98 are in what A takes, and the
  dilation brings in 4.
- None finds the sound effect on either of the other two pages.
- C's second way in does what it was added for on p075: b16's letters
  go, and the clean is the same as with the piece put in by hand. It
  also takes 53 px in two balloons it should leave alone.
- A and B take no ink in any of the 51 places.

**What is not known.**

- What any rule costs on the cleaned page in p061's balloons. Every
  such count is `not established`.
- Whether the cost count can show an outline erased at all. Its one
  control was read on p061.
- Whether b01 and b06 are clean under A, or b05 under B. The masks say
  the letter is covered. The pictures look clean to the writer. Neither
  is a result.
- Whether a rule of this kind holds on a balloon nobody has shaped a
  rule on. The set has none.

**Why this verdict.** The question the story asked is what a rule finds
*and what it costs*. Half of that could not be measured on the page that
holds three of the five balloons and the whole of P-1's floor. P-3 is
`not established` for every candidate, and so is the control that shows
the cost count works.

**Why `no rule is worth building` was not taken.** It was open, and it
is the tidier answer. It says more than the evidence does. What is
established against the three rules is this, all of it by masks alone or
on a page where the control held. A and C leave one blob of 12 px of the
letter out in b05, and put 102 px of that balloon's other ink into the
mask with what they do cover. B leaves 160 px out in b01 and 137 px in
b06. All three leave a blob out in b09, none changes b41, and on the
built case none does anything. None meets the mask half of P-1 at any of
the 24 neighbouring settings. That is a good deal against these three
rules. It is not a measurement of rules of this kind: on masks the two
ways of finding a join fail on *different* balloons of p061: A covers
b01 and b06, B covers b05. That does not show a rule would work. It does
show that "no rule of this kind can cover these three" has not been
measured. And "not worth building" is a judgement of gain against cost,
with the cost unmeasured. A rule joined from A and B would be a fourth
candidate, stated after the results, on the same six balloons. This
story forbids that, rightly, and this set cannot judge it.

**What would make the other verdict right.** If you hold that five
balloons on three pages, with no bench figure reading them, are not
worth a rule whatever it costs, that is a product decision and not a
measurement. It is yours, and Q-1 puts it to you.

**The adjudicator left one reading for you.** Its ruling 7 says the
failed control does not *force* this verdict, and asked that you be
shown that reading. The other reading, that it does force it, gives the
same verdict as the writer chose. So nothing here turns on which you
hold.

### (3) The one sentence (AC-5 (3))

By the rule the Contract fixed, no best candidate can be picked, because
no candidate has an established find; by masks alone A (and C, the same
on the five) brings 1,047 of the 1,215 px of the five balloons' letter
that lie outside the shipped mask into the mask, against the ceiling's
1,215, and leaves a blob of 6 px or more outside in three of the five;
A takes 0 px of ink in the 51 places and C takes 53 px; the outline it
costs is `not established`; and all of this rests on five sound-effect
balloons on three pages, three of them one sound effect, judged through
one eye's markings, on the pages the candidates were shaped on, and no
bench figure would move. (`masks.log`; 1,215 and 1,047 are the writer's
additions, in E-2.)

### (4) What this bears on in MT-189 (AC-5 (4))

Nothing in MT-189 is changed by this story. Three things should be read
with this audit beside them when it is planned.

- **A check that two cleans of one page agree can fail on p061.** It
  failed here in the run of record, and again in each of three repeats
  ordered after the results were seen, where MT-192's held (E-5, E-6).
  MT-189 plans to try an erase on a page. If it uses a check of this
  kind, its plan should say, before anything is measured, what a pair
  that differs voids: the whole page, or the balloons near the pixels
  that differ. This story said "every condition read there", and lost
  three of its five balloons to 2 px.
- **These rules cannot act where no region reaches.** All three let a
  piece in by the share of it the detector covers. MT-189's class is
  lettering no region reaches at all. Nothing measured here speaks to
  it.
- **A blind reader did not recognise a hand-drawn sound effect.** Shown
  プ drawn hollow, it read "70" and gave three in four for its own class
  (E-3). MT-189's scream pages are hand-drawn. A class of `lettering` or
  `not lettering` on such crops rests on the reader knowing what it is
  looking at.

### (5) Follow-ups proposed, and questions (AC-5 (5))

None is filed by this story. Each is yours to accept.

- **FU-1 - The same list and blind marking on another chapter, to find
  balloons nobody has shaped a rule on.** This is MT-192's FU-2,
  proposed again. *Recommended only if you want this defect pursued
  (Q-1).*
  *Files it would write:* one audit under `docs/wiki/audits/`; no
  source.
  *Evidence:* three rules shaped on five balloons fail P-1 by masks
  alone (E-2); A and B fail on different balloons of one page, so a
  further rule on these pages would be fitted to them; the set has no
  balloon of this kind that nobody has seen. Which chapter is yours to
  name, and not the benchmark chapter's held-out pages.
- **FU-2 - Why two cleans of p061 made the same way differ by a pixel
  or two, and what a check on a pair of cleans should void.** *Not
  recommended as a story of its own (Q-2).*
  *Files it would write:* one audit under `docs/wiki/audits/`; no
  source unless it finds a defect.
  *Evidence:* 2 px in the run of record (`clean.log`); 1, 2 and 2 px in
  three repeats, each 1 level in one colour channel with the grey
  unchanged, at two places over 880 px from any of the three zones
  (`p061-repeat-diff.log`); 0 px on six other pages (`clean.log`); 0 px
  in MT-192's pairs (the story's Contract C-11). No cause is known.
- **FU-3 - The small piece the paper ring refuses, as b16's.** *Not
  recommended now; recorded so that it is not lost.*
  *Files it would write:* one audit under `docs/wiki/audits/`; no
  source.
  *Evidence:* on p075, where the control held, C's added clause takes
  b16's piece and the two long lines go (E-2, E-7). The same clause
  takes 53 px in b02 and b14 that the reader classed `not lettering`, 1
  px of b16's own outline, and on p089 ink where one blob of 82 px is
  then lost (E-3, E-4). As stated it is not fit to build.

**Questions for you.**

- **Q-1 - Three rules were tried on the strokes left in five
  sound-effect balloons. None covers the letter in all three balloons of
  the phone page, and what a rule would cost there could not be
  measured. What next?**
  (a) **Recommended:** stop here for now. Nothing is built, the five
  balloons stay as they are today, and work goes on to MT-189. No bench
  figure reads these balloons, and no further rule can be judged fairly
  on pages three rules were already shaped on.
  (b) Pursue it, and start by finding fresh cases on another chapter
  (FU-1). You name the chapter. A rule is studied only after that.
  (c) A third study on the same 46 pages, of a new rule such as A and B
  joined. Not advised: it would be stated after these results and judged
  on the balloons that shaped it.
- **Q-2 - The check that two cleans of a page agree failed on one page,
  by 2 px, and cost this study its cost figures. Study the difference
  now?**
  (a) **Recommended:** no story now. The next study that cleans a page
  writes into its plan what a differing pair voids, as (4) says, and
  measures the difference then if it still needs to.
  (b) File FU-2 now.

## Evidence

Nothing in this section is settled. A story that depends on a number
here measures it again. **Every figure marked `n.e.` passes through a
clean of p061 and is `not established`**; it is printed as read and
nothing rests on it.

### E-1 The candidates, the freeze and the controls on the instrument (AC-1, AC-6; DV-1, DV-2)

**The frozen file**, `D:\bench\review\mt193\candidates.md`, sha256
`3766d71587368f107ec874ff6daaf9cd67b5ec86d44a3605c177f56c4d5aae73`,
frozen at 2026-12-24 19:18:48 (`freeze-candidates.txt`). The first run
of any candidate's code on a page began at 19:26:50 (`times.log`, the
line for `off.log`). The hash was the same after the last run
(`candidates-after.sha256`) and at the writer's own `sha256sum`. The
first line of `off.log`, `masks.log`, `built.log` and `clean.log`
carries it. Word for word:

    # MT-193: the candidates, the loose settings, the limit L and the pages cleaned

    This file is frozen before any candidate is run on any page. Its sha256 and
    the time of the freeze are in `D:\bench\review\mt193\out\freeze-candidates.txt`.
    After the freeze nothing in it changes. A candidate, a number or a condition
    changed later is reported in the audit as `stated after the first result`,
    with what changed and why, and such a candidate cannot be `passes`.

    Whoever implements a candidate chooses nothing. Where a sentence here can be
    read two ways, the implementer writes the reading it took into
    `out\readings.md`, with the time, before the first run of any candidate, and
    does not touch this file. The audit prints those readings.

    ## 1. Who stated them, and what they had read and seen

    Stated on 2026-12-24 by the planner of MT-193, a `lead-po` dispatch (planned
    `fable`, resolved Fable 5.2, `claude-fable-5-2`). **The planner had every
    result of MT-192 in view. No candidate here was stated blind.**

    Read before stating: MT-192's audit, whole, with every figure in it for the
    six balloons, b16, the 51 places and the named negatives; MT-192's Contract,
    its checks and its saved prompts; `src/mangatl/clean/mask.py`, whole; the
    candidate rules K-1 and K-2 of MT-191's audit and its control paragraph;
    MT-192's scratch code (`common.py`, `m2.py`, `ac2.py`, `ac3.py`, `ac4.py`,
    `ac4_total.py`, `lost.py`, `xcheck.py`, `t.sh`, `dv1.sh`, `ac4.sh`,
    `review\b16.py`, `review\r3-neg.py`) and these logs of it: `list.log`,
    `join.log` (its first 40 lines), the `STEP 6` lines of `ac3.log`,
    `times.log`, `run-status.log`, `holders.tsv`, `xcheck.log`,
    `review\b16.log`, `review\r3-neg.log`, `review\near3.log`.

    Images opened, four, all MT-192's: `sheet-for-user-1.png`,
    `sheet-for-user-2.png`, `sheet-for-user-3.png` (each balloon of the six and
    b16: the original, the eye's marking, today's clean, the ceiling clean) and
    `writer\b05-4x-source-marking.png`. No other image, page or crop.

    **Nothing was computed.** No candidate, and no part of one (no closing, no
    distance, no share of a piece), was run on any page before this file was
    frozen. The planner ran no script on any page or log.

    What that means for the numbers below: every number marked `fitted` was
    chosen with the six balloons, b16 or their figures in view. A number marked
    `sourced` is taken from a constant of production or from a rule fixed in an
    earlier story, and its source is given.

    ## 2. What every candidate shares

    **What a candidate reads.** What production's `erase_mask` receives and
    nothing else: the page's stored raw regions whose index is in
    `Project.read_erased(ordinal)`, the page size, and `source_grey(page)`. No
    marking, no class, no truth document, no cleaned page.

    **Names.**

    - `grey` is `source_grey(page)`. *Ink* is `grey <= 128`
      (`GLYPH_INK_GREY`). *Paper* is `grey >= 225` (`GLYPH_PAPER_GREY`).
    - *An ink component* is an 8-connected component of ink, as
      `cv2.connectedComponentsWithStats(ink, connectivity=8)` gives it.
    - `U` is the raw union and `W` the growth: the first argument and the
      return value of production's `_glyphs_touched` in the plain call.
    - `E0` is the shipped mask: what the plain call of `erase_mask` returns.
    - *A component in scope* is an ink component that has at least one pixel in
      `U`, whose box is wider or taller than 71 px (`GLYPH_MAX_SIDE_PX`), and
      that has no pixel in `W`. (A dash the growth took is therefore out.)

    **How a candidate makes its mask.** A candidate computes a set of ink
    pixels, **the take** `T`. Its mask is production's `erase_mask`, called and
    not copied, with `mask._glyphs_touched` replaced in the script's process by
    a function that calls the shipped one and returns `W | T`. So the 2 px
    dilation and MT-188's clause run as production runs them, on the larger
    growth. **Switched off** means `T` is empty; the mask is then `E0`.

    **The gate.** Each candidate cuts the components in scope into *pieces*
    (sets of ink pixels of one component in scope) by its own steps. A piece
    `P` of component `X` goes into `T` whole when all three hold:

    - G-1. `P` is not the whole of `X`. A candidate never takes a whole joined
      component (settled before this story).
    - G-2. **Covered.** `|P & U| / |P| >= s`, with **s = 0.6**. `fitted`: the
      pieces MT-192 cut free by hand have 0.51 (b41), 0.74, 0.74, 0.79, 0.83
      and 0.90 of their ink in `U`, and b16's piece 0.90; the whole oversized
      components that are outlines or art have at most 0.15, and b05's whole
      joined component has 0.652 (`list.log`, `ac3.log`). Neighbouring values:
      **0.5 and 0.7**.
    - G-3. **Worth taking.** `|P & ~E0| >= G`, with **G = 64 px**: the piece
      brings at least that much ink into the mask that is outside it today.
      `fitted`: the six leave 361, 255, 410, 8, 127 and 139 px of marking
      outside the mask and b16 30 px (`ac4.log`, `review\b16.log`); 64 lies
      between the three p061 balloons and the two small ones. Neighbouring
      values: **32 and 128**.

    `T` is the union of the pieces that pass.

    ## 3. Candidate A: "paper on both sides"

    *In one sentence:* a letter's stroke has the balloon's own paper on both
    sides of it, and an outline has it on one side only; ink of the first kind
    that the detector mostly covers is taken, and it stops where the paper stops
    being on both sides.

    Steps, in order:

    1. Label the 4-connected regions of paper
       (`cv2.connectedComponentsWithStats(paper, connectivity=4)`).
    2. `B` is the union of every paper region that has at least **A_B = 100**
       pixels and at least one pixel in `U`. *("At least one pixel in `U`" is
       production's own sense of "touched"; it is not a tuned number.)*
       A_B is `fitted`: on the sheets the white dots of a screentone are a few
       pixels across and a balloon's inside is thousands of pixels. Neighbouring
       values: **25 and 400**.
    3. `CB` is the morphological closing of `B`:
       `cv2.morphologyEx(B.astype(np.uint8), cv2.MORPH_CLOSE, k)` with
       `k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2*c + 1, 2*c + 1))`,
       OpenCV's default border, and **c = 4**. A pixel that is not paper is in
       `CB` when no disc of that size holding it fits clear of `B`: with `c = 4`
       that is a stroke up to 8 px across, grey edge included, with `B` on both
       sides. c is `fitted`: on the sheets the hairlines of p061 are about 2 px
       and the brushed strokes of p066 and p097 about 5 px. Neighbouring
       values: **3 and 6**.
    4. *Stroke ink* is `S = ink & CB`.
    5. For every component in scope `X`: `Q = X & (S | U)`. The pieces of `X`
       are the 8-connected components of `Q`.
    6. The gate of section 2 on every piece.

    The three things:

    - *How it finds where a stroke meets an outline:* by the side the paper
      lies on. Nothing looks for the join itself.
    - *How it lets in a piece the two tests of `_glyphs_touched` refuse:* by
      G-2 and G-3, with no size test and no paper ring.
    - *Where it stops:* at the edge of `CB`, which is where a disc of 9 px
      first fits against the ink without touching `B`.

    **Loose setting, A-loose:** `s = 0.0`, `G = 0`, and G-1 not applied.
    Everything else as stated.

    ## 4. Candidate B: "follow the stroke until it forks"

    *In one sentence:* starting from the ink the detector covers, the ink is
    followed outward along itself; a stroke that ends, or runs into something
    that goes two ways, is taken up to there, and ink that simply goes on is
    left.

    Numbers: **h = 2** px, the thickness of a band. `sourced`:
    `MASK_DILATION_PX`; what a band leaves short of a fork, production's
    dilation covers. **R = 128** px, how far the ink is followed. `fitted`: the
    pieces cut free on p061 are 106 to 109 px on their long side (`ac3.log`).
    Neighbouring values: **64 and 256**. **m = 3** bands, that is 6 px: a twig
    shorter than that is not a branch. `sourced`: the 6 px floor of the plain
    mark rule (MT-190). **w = 16** pixels in one node: more than that is a mass
    of ink and not a stroke. `fitted`: a band of 2 px across a stroke 8 px
    thick, the same 8 px as candidate A's. Neighbouring values: **8 and 32**.

    Steps, in order, for every component in scope `X`:

    1. The seed is `Z = X & U`.
    2. The distance `D`, inside `X`, from `Z`: `D = 0` on `Z`. For
       `k = 1 .. R`: the pixels of `X` not yet reached that are 8-neighbours of
       a reached pixel (a 3 x 3 dilation of the reached set, and `X`) get
       `D = k`. Pixels not reached after `R` steps have no `D`.
    3. Band `j`, for `j = 1 .. R / h`, is the pixels with
       `(j - 1) * h < D <= j * h`. A *node* is an 8-connected component of one
       band.
    4. Node `b` of band `j + 1` is a *child* of node `a` of band `j` when some
       pixel of `b` is an 8-neighbour of some pixel of `a`. A node can have
       several parents. *Ancestors* and *descendants* follow from this.
    5. A node *reaches the end* when it is in the last band, or one of its
       children reaches the end. For a node that does not, its *length* is 1
       when it has no child, and otherwise 1 + the largest length among its
       children.
    6. A child *counts as a branch* when it reaches the end or its length is at
       least `m`.
    7. A node is a *stop* when at least two of its children count as branches
       (a fork), or when it has more than `w` pixels (a mass).
    8. A node is *open* when it is not a stop and it is in the last band or one
       of its children is open. (The ink goes on from it with nothing in the
       way.)
    9. A node is *kept* when it is not a stop, none of its ancestors is a stop,
       and it is not open.
    10. `K` is the union of the kept nodes. The pieces of `X` are the
        8-connected components of `Z | K`.
    11. The gate of section 2 on every piece.

    The three things:

    - *How it finds where a stroke meets an outline:* by the fork. Where the
      followed ink splits into two branches of 6 px or more, or widens into a
      mass, that is taken to be the outline or the art.
    - *How it lets in a piece the two tests refuse:* the stroke must end or
      fork within `R` (step 9), and then G-2 and G-3. No size test, no paper
      ring.
    - *Where it stops:* at the band before the stop node, so at most `h` = 2 px
      short of the fork.

    **Loose setting, B-loose:** `s = 0.0`, `G = 0`, G-1 not applied, and in
    step 9 the words "and it is not open" are dropped, so ink that goes on is
    kept as far as `R`. Everything else as stated.

    ## 5. Candidate C: "A, and the small piece the detector covers"

    *In one sentence:* candidate A unchanged, and beside it the second way in
    that b16 shows: a small piece of ink that is joined to nothing, that the
    paper ring refuses and the detector mostly covers, is taken whole.

    `T` of C is `T` of A, united with every ink component `Y` for which all
    hold: `Y` has at least one pixel in `U`; its box is at most 71 px on both
    sides; it has no pixel in `W`; `|Y & U| / |Y| >= s` (the same **s = 0.6**
    and the same neighbours); and `|Y & ~E0| >= 6`. The 6 is `sourced`: the
    floor of the plain mark rule (MT-190). It is not G, because a whole small
    component brings no outline with it and G would shut b16's 30 px out.

    C's numbers are A's (c, A_B, s, G) and its neighbouring values are A's.

    The three things:

    - *How it finds where a stroke meets an outline:* as A. The added clause
      finds no join; the pieces it takes have none.
    - *How it lets in a piece the two tests refuse:* as A, and for a component
      that is not oversized, by coverage alone in place of the paper ring.
    - *Where it stops:* as A. The added clause stops at the component's own
      edge.

    C is A with a second way in, not a third way of finding a join. It is here
    because the user was told this study covers b16, and because the ink it
    takes in the 51 places beyond what A takes is the price of that.

    **Loose setting, C-loose:** A-loose, and in the added clause `s = 0.0` and
    the floor 0 in place of 6.

    ## 6. The neighbouring values, and how they are run

    For A and for C: c at 3 and at 6; A_B at 25 and at 400; s at 0.5 and at
    0.7; G at 32 and at 128. For B: R at 64 and at 256; w at 8 and at 32; s at
    0.5 and at 0.7; G at 32 and at 128. One number is moved at a time and the
    others stay as stated: eight settings for each candidate.

    At each of them P-1 is read again: the mask and one clean of p061, in the
    process that makes p061's other cleans, and "found" for b01, b05 and b06.
    Nothing else is measured at a neighbouring value.

    ## 7. The limit L of P-3

    **L = 20 px**, one number for every balloon.

    The count it limits, in the zone of one balloon, on the candidate's clean
    against the ceiling clean of the same balloon made in the same process: the
    pixels, in 8-connected blobs of 6 px or more, of (a) source ink outside
    every marking of the page that is ink (grey 128 or under) on the ceiling
    clean and not ink on the candidate's clean, and (b) source paper (grey 225
    or over) that is ink on the candidate's clean and not ink on the ceiling
    clean. (a) and (b) are added. On p075, which has no marking, b16's piece `135,269 26x59` stands as the
    marking and the clean of section 8 with that piece whole in the growth
    stands as the ceiling clean; P-3 is not asked of b16.

    The reason for 20: against today's clean the ceiling itself cost one blob of
    8 px, one of 6 and one of 6, in three of the six balloons (MT-192's audit,
    E-5), and its writer could not see two of them at full size. 20 px is those
    three together. A candidate may cost, in one balloon, as much again as the
    hand marking cost over all six, and no more. The loose mask of b05 scored
    151 px by MT-192's count, so L lies well under it, as the criteria require,
    and the ceiling scores 0 against itself. L was chosen with those figures in
    view.

    ## 8. The pages cleaned

    For every candidate at its stated setting: p061, p063, p066, p075 and p097,
    always. Beyond those: every page on which that candidate puts 6 px or more
    of ink newly in the mask, up to **six** such pages for each candidate, the
    ones with the most such ink first, ties by page name. A page past the six
    is not cleaned and the audit names it with its count.

    On p061 also: the eight neighbouring settings of each candidate (section
    6), and the loose mask of b05. On p075 also: one clean with b16's piece,
    `135,269 26x59`, whole in the growth and nothing else changed.

    No loose setting is cleaned. A loose setting is masks only.

**In which of the three things each candidate differs** (the frozen
file's own "The three things"):

| | How it finds where a stroke meets an outline | How it lets in a piece the two tests refuse | Where it stops |
|---|---|---|---|
| A | by the side the paper lies on | G-2 and G-3, no size test, no paper ring | at the edge of `CB` |
| B | by the fork | the stroke must end or fork within `R`, then G-2 and G-3 | at the band before the stop node |
| C | as A | as A, and a small component by coverage alone | as A; the added clause at the component's own edge |

A and B differ in the first and the third and share the second. C
differs from A only in the second.

**The measurer's readings**, `out\readings.md`, written at 19:25:45,
before the first run of a candidate. Readings 1 to 8 and 10 to 12 are of
the frozen file; 9, 13 and 14 are of the Contract. Word for word:

    # Readings of candidates.md taken by M

    Written 2026-12-24 19:25:45, before the first run of any candidate on any page (`out\off.log` is the first).
    Model: Claude Opus 5.6 (`claude-opus-5-6`). No candidate, and no part of one, had been run when this was written.

    1. **Section 2, "has no pixel in W".** W is the whole-component growth of the plain call; a component in scope has none of its
       pixels in it.
    2. **Section 2, the pieces and G-1.** `|P|` is the pixels of the piece, all of them ink. "Whole" means `|P| = |X|`. A "large
       enough" or "at least" test passes at equality.
    3. **Section 3, step 2, "at least one pixel in U".** Read on the paper region's own pixels: some pixel that is paper lies in U.
    4. **Section 3, step 3, the closing** is taken over the whole page, with OpenCV's default border for `morphologyEx`.
    5. **Section 4, step 4.** A node's children are sought in the next band only, never in its own or in an earlier one, as the text says.
    6. **Section 4, step 5, "the last band"** is band `R / h` (64 at the stated setting, 32 at R = 64, 128 at R = 256), whether or not
       the ink of X reaches it. Ink that gives out before it has ended.
    7. **Section 4, step 7.** A node in the last band has no children, so it can be a stop only by its size.
    8. **Section 5, neighbouring s.** The file says "the same s = 0.6 and the same neighbours", so at a neighbouring s the number
       moves in A's gate and in the added clause together. The floor 6 does not move.
    9. **Contract C-7, not candidates.md: a departure in the reader's kit, taken before any result.** The Contract gives one item
       for a component that gains ink outside the frames, framed by the box of all the gained pixels. b01 and b06 stand on one ink
       component, p061 `172,1633 1069x367`, some 900 px apart; such a frame would hold mostly ink nobody took, and the reader is asked
       about the ink inside the frame. So where a component's gained pixels fall in groups more than 48 px apart (the kit's own
       window margin), each group is an item of its own. The component is `not lettering` when any of its items is, else `not sure`
       when any is, else `lettering`. The six px floor and the cap of 20 stay on the component. `reader-key.json` and the GAIN
       lines of `masks.log` keep the component and its whole box, so the Contract's literal item can be made from them.
    10. **Section 7, "in 8-connected blobs of 6 px or more".** Blobs are formed inside the zone, on (a) and on (b) apart, and the two
        sums are added.
    11. **Section 7, "source ink outside every marking of the page".** The marking is letter and unsure ink of every one of the six on the page.
    12. **Section 8, "6 px or more of ink newly in the mask"** is the page's whole count, scattered pixels included.
    13. **Contract C-3 and AC-4, dark drawn against today's clean**: the pixels that are paper on the source, dark on the candidate's
        clean and not dark on the first shipped clean.
    14. **Contract C-3, "mask pixels added" and "other ink newly in the mask" of one balloon** are counted in its zone, for the ceiling
        as for a candidate.

**Changed after the first result: nothing** in a candidate, a number, a
reading or a condition. The hashes of `common.py`, `cand.py`, `off.py`,
`masks.py`, `built.py`, `pages.py`, `clean.py` and `kit.py` are equal
before the first run and after the last (`scripts-before.sha256`,
`scripts-after.sha256`; the writer's own `diff`). Two files did change
after results were seen: `p2.py` prints one more line, and the reader's
`START-HERE.md` gained a sentence on where a tiny frame lies on the
enlargement, before the reader was dispatched.

**The controls.**

- *Switched off* (`off.log`): A, B and C each give a mask byte-identical
  to the plain `erase_mask` on 46 of 46 pages. *Switched on as stated*
  (`masks.log`): A adds 3,084 mask px on 2 pages, B 2,000 on 2 pages, C
  3,421 on 5 pages. Each was seen to act.
- *The masks are MT-192's* (`xcheck.log`): 46 pages compared, 46 sources
  equal, 0 masks differ, 342 mask components. The 58 frames, the six
  named negatives, b16's piece and p084's glyph are each found exactly
  once by their boxes (`xcheck.log`, `masks.log`).
- *One tree, nothing spent*: DV-1, pasted in the story.

*How it could be wrong.* The freeze shows the file did not change; it
cannot show the code does what the file says. `cand.py` was read by
nobody but the measurer; the diff review is asked to read it against the
file. The adjudicator wrote the three rules again from the file and got
the same masks on p061, which is one page of 46. "Switched off" shows
the wrapper is production plus one answer; it says nothing of the
answer.

### E-2 What each candidate finds (AC-2; DV-3)

Shaped on five balloons, three of them one sound effect on one page.

**The letter's ink outside the mask**, in px; in brackets, blobs of 6 px
or more and their px. From masks alone (`masks.log`, lines `THE SEVEN`;
the ceiling's from `clean.log`, which computes the same thing without a
clean). All of this is established.

| Balloon | Letter | Shipped | A | B | C | The ceiling: a marking made by an eye, not a rule |
|---|---|---|---|---|---|---|
| b01, p061 | 3,318 | 326 (2, 326) | 0 (0, 0) | 160 (2, 160) | 0 (0, 0) | 0 |
| b05, p061 | 3,648 | 255 (1, 255) | 14 (1, 12) | 5 (0, 0) | 14 (1, 12) | 0 |
| b06, p061 | 3,378 | 384 (6, 383) | 2 (0, 0) | 138 (2, 137) | 2 (0, 0) | 0 |
| b09, p066 | 2,324 | 118 (1, 115) | 20 (1, 20) | 10 (1, 10) | 20 (1, 20) | 0 |
| b41, p097 | 597 | 132 (2, 132) | 132 (2, 132) | 132 (2, 132) | 132 (2, 132) | 0 |
| *the five, added by the writer* | | *1,215* | *168* | *445* | *168* | *0* |
| b07, p063 | 4,606 | 5 (0, 0) | 5 (0, 0) | 5 (0, 0) | 5 (0, 0) | 0 |
| b16, p075 | 407 | 30 (2, 30) | 30 (2, 30) | 30 (2, 30) | 0 (0, 0) | 0, b16's piece put in by hand |

1,215 - 168 = 1,047 px brought into the mask by A and by C; 1,215 - 445
= 770 by B. Unsure ink is counted apart and decides nothing: outside the
shipped mask 35, 0, 26, 3, 9 and 7 px for the six (`clean.log`).

**Why no rule changes b41 or b07** (`masks.log`, lines `PIECE`): the
piece each rule cuts at b41 has 25 px (A, C) or 43 px (B) outside the
shipped mask, and at b07 3 px (A, C) or 6 px (B). The gate asks for 64.
The pieces are refused by G-3, a `fitted` number. Its neighbouring
values were run on p061 only, so what G = 32 does at b41 was not
measured.

**The letter still ink on the cleaned page**, in px; in brackets, blobs
of 6 px or more and their px (`clean.log`). **The three p061 rows are
`n.e.`**

| Balloon | Today | A | B | C | The ceiling: a marking made by an eye, not a rule |
|---|---|---|---|---|---|
| b01, p061, n.e. | 574 (3, 571) | 2 (0, 0) | 424 (2, 424) | 2 (0, 0) | 0 |
| b05, p061, n.e. | 346 (1, 344) | 39 (1, 39) | 7 (1, 7) | 39 (1, 39) | 1 (0, 0) |
| b06, p061, n.e. | 912 (13, 891) | 2 (0, 0) | 229 (2, 222) | 2 (0, 0) | 0 |
| b09, p066 | 387 (1, 379) | 26 (1, 26) | 23 (1, 14) | 26 (1, 26) | 0 |
| b41, p097 | 267 (2, 267) | 267, mask unchanged | 267, mask unchanged | 267, mask unchanged | 0 |
| b07, p063 | 10 (1, 10) | 10, mask unchanged | 10, mask unchanged | 10, mask unchanged | 0 |
| b16, p075 | 156 (2, 150) | 156, mask unchanged | 156, mask unchanged | 0 (0, 0) | 0, b16's piece put in by hand |

**Dark drawn on paper**, by MT-192's rule, on the zone, against the
original page, in px; in brackets, blobs of 6 px or more and their px
(`clean.log`). The p061 rows are `n.e.`

| Balloon | Today | A | B | C | The ceiling: a marking made by an eye, not a rule |
|---|---|---|---|---|---|
| b01, n.e. | 38 (3, 30) | 0 | 18 (1, 16) | 0 | 0 |
| b05, n.e. | 26 (2, 19) | 9 (0, 0) | 5 (0, 0) | 9 (0, 0) | 4 (0, 0) |
| b06, n.e. | 339 (12, 315) | 0 | 37 (1, 33) | 0 | 0 |
| b09 | 143 (4, 123) | 122 (3, 108) | 122 (3, 111) | 122 (3, 108) | 130 (3, 116) |
| b41 | 68 (2, 47) | as today | as today | as today | 19 (1, 10) |
| b07 | 6 (0, 0) | as today | as today | as today | 3 (0, 0) |
| b16 | 100 (3, 83) | as today | as today | 71 (1, 65) | 71 (1, 65), b16's piece put in by hand |

**"Found", per balloon**, as the adjudicator's ruling 4 reads it.

| | A | B | C |
|---|---|---|---|
| b01 | `not established` (mask half holds: 0 px) | `not found`, by the mask | `not established` (mask half holds: 0 px) |
| b05 | `not found`, by the mask | `not established` (mask half holds: 5 px, no blob of 6) | `not found`, by the mask |
| b06 | `not established` (mask half holds: 2 px, no blob of 6) | `not found`, by the mask | `not established` (mask half holds) |
| b09 | `not found` | `not found` | `not found` |
| b41 | `not found` | `not found` | `not found` |
| b07, apart | `not found` | `not found` | `not found` |
| b16, apart | `not found` | `not found` | `found` |
| of 5 | 0 established, 2 `not established`, 3 not found | 0 established, 1 `not established`, 4 not found | as A |
| occasions of 3 | 0 established, 1 `not established` (p061), 2 not found | 0 established; p061 not found (b01 and b06 by the mask), 2 not found | as A |

`p2.log` prints "2 of 5 sound-effect balloons, 1 of 3 occasions" for A
and C and "0 of 5" for B. Those lines read the p061 cleans and are not
results.

**b16's clean with its piece whole in the mask** (`clean.log`, p075,
where the two cleans differ in 0 px): letter outside the mask 0, still
ink 0. The writer's look: the two long lines go (E-7). b16 is **not**
`the inpainter is the limit`. C's clean of p075 is that clean: its mask
in the zone is the same (97 mask px added, 1 px of other ink) and the
two crops are equal byte for byte (the writer's `look.py`).

**P-1 at the neighbouring values**, p061 only (`clean.log`, "THE
NEIGHBOURING SETTINGS"). Each cell is the letter's ink outside the mask
in blobs of 6 px or more, for b01, b05 and b06 in that order. That
figure is a mask figure and is established; it was computed in p061's
process but passes through no clean. The log's "found" and "still ink"
at these settings are p061 clean figures, `n.e.`, and are not printed
here. The adjudicator did not recompute these cells.

| A and C (identical) | b01, b05, b06 | | B | b01, b05, b06 |
|---|---|---|---|---|
| c = 3 | 211, 34, 125 | | R = 64 | 160, 154, 137 |
| c = 6 | 0, 255, 0 | | R = 256 | 160, 0, 137 |
| A_B = 25 | 0, 12, 0 | | w = 8 | 326, 42, 137 |
| A_B = 400 | 0, 12, 106 | | w = 32 | 160, 0, 137 |
| s = 0.5 | 0, 12, 0 | | s = 0.5 | 160, 0, 137 |
| s = 0.7 | 0, 12, 0 | | s = 0.7 | 160, 0, 137 |
| G = 32 | 0, 12, 0 | | G = 32 | 160, 0, 137 |
| G = 128 | 0, 12, 0 | | G = 128 | 160, 0, 137 |

At every one of the 24 settings some balloon of the three has a blob of
6 px or more outside the mask, so P-1 is `not met` at 24 of 24 on the
mask half alone. `p2.log` prints `not met` at all 24 as well. No
setting of A covers b05, and no setting of B covers b01 or b06.

**The controls.**

- *(a) The shipped mask is not found*, six of six (`clean.log`): letter
  still ink in blobs of 6 px or more 571, 344, 891, 10, 379 and 267 px.
  MT-192's six counts were 571, 344, 891, 10, 379 and 267: the same, so
  there is no difference to explain. Their sum for the five is 2,452 px
  (the writer's addition). The mask half is established for all six; the
  clean half for b07, b09 and b41 only.
- *(b) The ceiling is found*, six of six as read (`clean.log`): 0 px
  outside the mask in all six; still ink 0, 1, 0, 0, 0 and 0 px.
  Established for b07, b09 and b41; `n.e.` for b01, b05 and b06 on the
  clean half. The mask half gives both answers on p061 itself: 326, 255
  and 384 px outside the shipped mask, 0, 0 and 0 outside the ceiling's.
- *(c) The built case* (`built.log`): the printed 本 of p084 with a
  straight line drawn against it. The character has 1,374 px, the line
  507, 3 on both. The shipped mask leaves 6 of the character's 1,371 px
  outside and takes 319 of the line's 504. **A, B and C give exactly the
  same as the shipped mask**: each cuts the joined component into one
  piece that is the whole of it, and G-1 refuses a whole component. The
  eye scored 0 and 0 on this case. It decides no condition. It does say
  that on the one case here with a known answer no candidate did
  anything.

*How it could be wrong.* "The letter" is one eye's marking of six
balloons; a different marking at a join moves a blob of 12 px more
easily than one of 160. A's failure on b05 is one blob of 12 px, 12 px
4-connected as well by the adjudicator's script. The planner wrote
before the run that neither A nor B is built to take ink that runs along
an outline, as b05's end does (the story's Notes). The floor of 6 px is
MT-190's and was not tuned here. The neighbouring cells were computed by
the measurer's code alone.

### E-3 What each candidate takes that it should not (AC-3; DV-4)

From masks alone (`masks.log`). All of it is established.

| | A | B | C |
|---|---|---|---|
| Mask px added, 46 pages | 3,084 | 2,000 | 3,421 |
| Ink newly in the mask, 46 pages | 1,176 | 814 | 1,302 |
| Per page: mask px added / ink newly in the mask | p061 2,887 / 1,078; p066 197 / 98 | p061 1,778 / 695; p066 222 / 119 | p061 2,961 / 1,103; p066 197 / 98; p071 85 / 28; p075 97 / 31; p089 81 / 42 |
| The other pages | 0 / 0 on 44 | 0 / 0 on 44 | 0 / 0 on 41 |
| **Ink newly in the mask in the 51, one count** | **0 px** | **0 px** | **53 px in 2 places** |
| b34 | 0 px | 0 px | 0 px |
| Named negatives | 0 px on all six | 0 px on all six | 1 px on p075 `2,258 168x161` (b16's own outline); 0 on the other five |
| Components gaining 6 px or more outside the frames | 3, 578 px | 3, 331 px | 5, 645 px |

The writer added each total again from its page lines: 2,887 + 197 =
3,084 and 1,078 + 98 = 1,176; 1,778 + 222 = 2,000 and 695 + 119 = 814;
2,961 + 197 + 85 + 97 + 81 = 3,421 and 1,103 + 98 + 28 + 31 + 42 =
1,302.

**C's 53 px in the 51**, by place and component (`masks.log`), with the
reader's class beside each (`p2.log`). The class does not change P-2.

| Place | Component | px | Reader's item and class |
|---|---|---|---|
| b02, p061 `661,109 61x206`, 25 px | `695,279 22x18` | 19 | r11, `not lettering` |
| | `718,279 6x8` | 3 | r04, `not lettering` |
| | `716,286 5x5` | 2 | r25, `not lettering` |
| | `709,288 1x1` | 1 | r17, `not lettering` |
| b14, p071 `202,814 53x153`, 28 px | `208,854 17x34` | 20 | r02, `not lettering` |
| | `171,787 1066x460` | 3 | r28, `not lettering` |
| | `208,856 6x12` | 3 | r08, `not lettering` |
| | `208,869 1x1` | 1 | r09, `not lettering` |
| | `215,869 1x1` | 1 | r15, `not lettering` |

19 + 3 + 2 + 1 = 25 and 20 + 3 + 3 + 1 + 1 = 28; 25 + 28 = 53. In its
reasons the reader calls all nine screentone or halftone dots.

**The components that gain 6 px or more outside the frames**, with the
reader's items (`masks.log`, lines `GAIN`; `p2.log`).

| Component | A | B | C | Items and classes |
|---|---|---|---|---|
| p061 `172,1633 1069x367`, which b01's and b06's lettering is part of | 314 | 117 | 314 | A and C: r19 `lettering` 184, r14 `lettering` 122, r13 `lettering` 5, **r06 `not lettering` 3**. B: r01 `lettering` 61, r24 `lettering` 51, r13 `lettering` 5 |
| p061 `1086,1231 117x120`, b05's | 187 | 116 | 187 | A and C: r22 `lettering` 187. B: r20 `lettering` 116 |
| p066 `183,0 481x763`, b09's | 77 | 98 | 77 | A and C: r10 `lettering` 74, r05 `lettering` 3. B: r03 `lettering` 95, r05 `lettering` 3 |
| p075 `135,269 26x59`, b16's piece | - | - | 27 | r12 `lettering` |
| p089 `638,1241 59x8` | - | - | 40 | r16 `lettering` |

314 + 187 + 77 = 578; 117 + 116 + 98 = 331; 578 + 27 + 40 = 645.
Nothing was left unclassed by the cap (`kit-count.log`).

**P-2 as `p2.log` prints it:** A `not met`, B `met`, C `not met`.

- **A's `not met` is r06 and nothing else.** The measurer's reading 9
  (E-1) departs from the Contract's C-7: where a component's gained ink
  lies in groups more than 48 px apart, each group is an item, and "the
  component is `not lettering` when any of its items is". The Contract's
  one item for this component would have been a frame `214,1643 1015x94`
  round both balloons, which the reader was never shown. r06 is 3 px in
  a frame `321,1725 1x3`. The reader's doubt on it: "it could belong to
  the numeral". The writer looked at r06's sheet and could not say
  whether a column of 3 px there belongs to the ring of the プ or to the
  balloon's own line. The masks can (the diff review's
  `review\rv2.log`): the 3 px are outside A's take, 2 px from it,
  brought in by production's dilation, and the eye marked none of them.
- **The seven that rest on one guess.** r01, r13, r14, r19, r20, r22 and
  r24, all on p061. The reader: "I read it as a large hollow hand-drawn
  "70" and classed the outline of the 7 as lettering. If it is an object
  and not a numeral, all seven are wrong together. I would put the
  reading at about three in four; not sure would have been defensible
  for these." **If those seven were `not lettering`:** A and C would be
  `not met` on both p061 components (r13, r14, r19, r22: 5 + 122 + 184 +
  187 = 498 px) and not on r06's 3 px alone; **B would go from `met` to
  `not met`** (r01, r13, r24, r20: 61 + 5 + 51 + 116 = 233 px). Had
  they been `not sure`, B would stay `met`, since `not sure` fails
  nothing. No result changes either way: all three fail P-1.
- **What the writer sees at those seven.** On the source crops of b01,
  b05 and b06 the shape is a フ with a small ring beside it, drawn
  hollow, with ル three times below: プルルル, the phone's ring that MT-192's
  audit names. The フ looks like a 7 and the ring like a 0. So the writer
  reads the ink as lettering, the first character of the sound effect.
  That is one more reader's look, by one who knows what MT-192 called
  these balloons. **It changes no class and decides nothing.** The diff
  review computed which of the gained pixels MT-192's eye marked
  (`review\rv2.log`), as letter / unsure / neither. A and C: r13 5 / 0 /
  0; r14 112 / 10 / 0; r19 170 / 14 / 0; r22 86 / 0 / 101; r06 0 / 0 /
  3; r10 74 / 0 / 0; r05 3 / 0 / 0. B: r01 61 / 0 / 0; r13 5 / 0 / 0;
  r24 41 / 6 / 4; r20 95 / 0 / 21; r03 84 / 2 / 9; r05 3 / 0 / 0. Six of
  the seven are mostly or wholly ink the eye marked as letter. r22 is
  not: more of what A gains there is the balloon's line than the letter.
- **The reader's other doubts**, its words: r18 `not lettering` "by the
  majority-ink rule ... a different binarisation could tip it" (a
  control); r22 and r27 "mixed frames classed lettering on an estimate
  by eye"; r05 a "1x3 column of grey fringe at a stroke tip"; r16 the
  "end of a heavy horizontal bar on pale tone, read as a long-vowel dash
  ... could be a drawn line". On r16's sheet the writer sees a heavy
  horizontal bar beside a hand-lettered ク, and would read a long-vowel
  mark too.

**The controls.**

- *(a) Each loose setting fires* (`masks.log`, lines `DV-4 a`): in the
  51, A 83 px, B 730 px, C 732 px; on the named negatives A 1,658 px, B
  1,028 px, C 1,658 px. The writer added the negatives again: 14 + 868 +
  118 + 245 + 317 + 96 = 1,658 for A and for C; 298 + 4 + 87 + 245 + 298
  + 96 = 1,028 for B. And the places: A 9 + 15 + 13 + 5 + 1 + 40 = 83 in
  six places; B 730 in 13 places and C 732 in 12, each of which the
  writer added from its place lines. So a 0 in the 51 means something
  for each of the three.
- *(b) The reader's six controls nobody touched* (`p2.log`):

  | Item | What it is | Class |
  |---|---|---|
  | r21, p066 `1217,159 25x89` | whole component of control holder b11 | `lettering` |
  | r26, p082 `256,548 76x73` | whole component of control holder b21 | `lettering` |
  | r07, p084 `258,247 48x75` | whole component of control holder b22 | `lettering` |
  | r23, p094 `304,250 102x191` | named negative | `lettering` |
  | r27, p066 `548,97 87x103` | named negative | `lettering` |
  | r18, p075 `418,1115 93x91` | named negative | `not lettering` |

  The three control letters were all classed `lettering`. **Two of the
  three named negatives were classed `lettering`, and this is said
  beside every class reported above.** It is not three of three, so the
  Contract's own warning is not triggered, but the control is weaker
  than planned for a reason the reader's words show: the frame of a
  named negative is the box of a balloon's outline, and the balloon's
  text lies inside that box. Asked what fills most of the frame, the
  reader answered "two columns of typeset dialogue ... fill it". So
  these three items do not test whether the reader can tell an outline
  from a letter. The reader's file has 28 rows for 28 items with the
  same ids, and the kit was unchanged at the freeze (`p2.log`,
  `freeze-reader.txt`).

*How it could be wrong.* The classes are one reader's, with viewing aids
of its own and with a wrong reading of the central shape that happened
to give the class the writer would give. Its blindness rests on its
report. The split into items (reading 9) lets 3 px decide a component of
314. The reader was asked about all the ink inside a frame and was not
shown which of it a rule gained; in r22 the two differ, and the class
`lettering` stands over 101 px of gained outline. P-2's first half, the
51, needs no reader and is the firmer half: 0, 0 and 53 px. The 51
themselves are MT-192's eye's classes. Four of them (b03, b12, b28, b56)
hold ink outside the mask today that may be lettering left (the story's
Notes); no candidate at its stated setting adds a pixel there.

### E-4 What each candidate costs on the cleaned page (AC-4)

One process per page; in it the shipped clean twice, the ceiling clean
and each candidate's clean (`clean.log`). **Every p061 row is `n.e.`**
Shaped on five balloons, three of them one sound effect on one page.

The condition P-3 is asked only of balloons a candidate has found.
Whether any of the five is found is `not established` or false for
every candidate (E-2), so P-3 has no established balloon to be asked of.
The rows below are what the log reads.

**P-3's count** (lost + drawn, in blobs of 6 px or more, that the
ceiling clean does not also have; limit 20 px).

| Balloon | A | B | C | Today's clean, for scale |
|---|---|---|---|---|
| b01, n.e. | 0 = 0 + 0 | 16 = 0 + 16 | 0 | 30 = 0 + 30 |
| b05, n.e. | 95 = 95 + 0 | 0 | 95 = 95 + 0 | 19 = 0 + 19 |
| b06, n.e. | 0 | 33 = 0 + 33 | 0 | 315 = 0 + 315 |
| b09 | 24 = 0 + 24 | 31 = 0 + 31 | 24 = 0 + 24 | 48 = 0 + 48 |
| b41 | 49, mask unchanged | 49, mask unchanged | 49, mask unchanged | 49 = 13 + 36 |
| b07 | 0, mask unchanged | 0, mask unchanged | 0, mask unchanged | 0 |
| b16 | 28, mask unchanged | 28, mask unchanged | 0 | 28 = 0 + 28 |

The one established figure where a rule changed a balloon of the five
is b09: 24 px for A and C and 31 px for B, all of it dark drawn on
paper, over the 20 px limit, in a balloon none of them found. The
condition is not asked there.

**Other ink of the zone lost**, in px; in brackets blobs of 6 px or
more and their px: against the original page, then against today's
clean.

| Balloon | Today | A | B | C | The ceiling: a marking made by an eye, not a rule |
|---|---|---|---|---|---|
| b01, n.e. | 5 (0, 0); 0 | 5 (0, 0); 2 (0, 0) | 4 (0, 0); 0 | as A | 17 (1, 8); 14 (1, 8) |
| b05, n.e. | 2 (0, 0); 0 | 102 (1, 97); 101 (1, 97) | 6 (0, 0); 4 (0, 0) | as A | 6 (0, 0); 4 (0, 0) |
| b06, n.e. | 2 (0, 0); 0 | 2 (0, 0); 0 | 4 (0, 0); 2 (0, 0) | as A | 8 (1, 6); 6 (1, 6) |
| b09 | 98 (3, 81); 0 | 89 (3, 69); 2 (0, 0) | 99 (3, 79); 4 (0, 0) | as A | 99 (3, 78); 7 (0, 0) |
| b41 | 142 (1, 128); 0 | as today | as today | as today | 126 (2, 106); 13 (0, 0) |
| b07 | 89 (2, 53); 0 | as today | as today | as today | 84 (2, 53); 22 (1, 6) |
| b16 | 392 (2, 390); 0 | as today | as today | 391 (2, 390); 1 (0, 0) | 391 (2, 390); 1 (0, 0), b16's piece put in by hand |

**Dark drawn on paper against today's clean**, same form (against the
original page it is in E-2).

| Balloon | A | B | C | The ceiling: a marking made by an eye, not a rule |
|---|---|---|---|---|
| b01, n.e. | 0 | 15 (1, 15) | 0 | 0 |
| b05, n.e. | 5 (0, 0) | 0 | 5 (0, 0) | 0 |
| b06, n.e. | 0 | 36 (1, 33) | 0 | 0 |
| b09 | 43 (1, 16) | 24 (1, 14) | 43 (1, 16) | 55 (2, 32) |
| b41, b07 | mask unchanged | mask unchanged | mask unchanged | 5 (0, 0); 2 (0, 0) |
| b16 | mask unchanged | mask unchanged | 18 (2, 14) | 18 (2, 14), b16's piece put in by hand |

**Mask px added and other ink newly in the mask, in the zone**, beside
the ceiling's. These are mask figures and are established for every
row.

| Balloon | A | B | C | The ceiling: a marking made by an eye, not a rule | MT-192's ceiling |
|---|---|---|---|---|---|
| b01 | 777 and 3 | 317 and 2 | 777 and 3 | 862 and 49 | 862 and 49 |
| b05 | 1,103 and 102 | 776 and 21 | 1,103 and 102 | 794 and 25 | 794 and 25 |
| b06 | 1,007 and 0 | 685 and 4 | 1,007 and 0 | 1,092 and 17 | 1,092 and 17 |
| b09 | 197 and 0 | 222 and 9 | 197 and 0 | 271 and 24 | 271 and 24 |
| b41 | 0 and 0 | 0 and 0 | 0 and 0 | 282 and 22 | 282 and 22 |
| b07 | 0 and 0 | 0 and 0 | 0 and 0 | 29 and 8 | 29 and 8 |
| b16 | 0 and 0 | 0 and 0 | 97 and 1 | 97 and 1, b16's piece put in by hand | - |

One mask figure stands out and is established: in b05 A and C put 102
px of ink that is not the marking's into the mask, against the
ceiling's 25 and B's 21. What that does to the cleaned outline is the
`n.e.` row above; the writer's look is in E-7.

**The zone here and MT-192's.** The Contract expected this story's
counts on today's clean and on the ceiling to differ from MT-192's,
because the zone is a rectangle here and was the holder there. On the
six they do not differ: other ink no longer ink and dark drawn on
paper, shipped and ceiling, are the same numbers in MT-192's `ac4.log`
as in this run's `clean.log` for every one of the six (for instance b09
shipped 98 (3, 81) and 143 (4, 123) in both; b41 ceiling 126 (2, 106)
and 19 (1, 10) in both). The writer compared those four figures for
each of the six and no other.

**Outside every zone**, cleaned px that differ from today's clean
(`clean.log`):

| Page | A | B | C |
|---|---|---|---|
| p061, n.e. | 1 | 1 | 20,961 |
| p066 | 0 | 0 | 0 |
| p071 | mask unchanged | mask unchanged | 6,089 |
| p075 | mask unchanged | mask unchanged | 129 |
| p089 | mask unchanged | mask unchanged | 1,487 |
| p063, p097 | mask unchanged | mask unchanged | mask unchanged |

There, against today's clean, ink lost in blobs of 6 px or more: none
but C on p089, one blob of 82 px; dark drawn in blobs of 6 px or more:
none. On p089 C adds 40 px of the component `638,1241 59x8` to the
mask, which the reader classed `lettering` with a doubt (E-3). Whether
the 82 px lost are lettering was not looked at.

**Pages a candidate changes the mask of that were not cleaned: none**
(`pages.log`: "MASK CHANGED AND PAGE NOT CLEANED []" for A, B and C).
Seven pages were cleaned: the five always cleaned, and p071 and p089
for C.

*How it could be wrong.* For p061 it is not established at all. For
the other pages: the counts read grey 128 and 225 as hard lines, so a
stroke that fades to grey 130 counts as gone; "other ink" is whatever
the eye did not mark; the ceiling's own damage is not charged, so a
balloon spoiled today and under the ceiling (b09's lower right, b41's
bottom edge) shows as costing nothing. The control that would show the
count sees an erased outline is itself `n.e.` (E-5).

### E-5 The controls on the cleans (AC-4 controls; DV-5)

- **(a) Two shipped cleans in one process** (`clean.log`): **p061, 2 px
  differ. The control failed there.** p063, p066, p071, p075, p089 and
  p097: 0 px. Seven pages compared.
- **(b) The ceiling against itself**: P-3's count is 0 for each of the
  six and for b16 (`clean.log`). Established for b07, b09 and b41 (and
  b16); `n.e.` for b01, b05 and b06.
- **(c) A loose mask is seen to cost an outline**: on p061, with b05's
  whole joined component `1086,1231 117x120` in the mask, P-3's count
  reads **147 px, as read; `not established`, read on p061**. Other ink
  newly in the mask 164 px (a mask figure, established; MT-192: 164).
  Other ink lost against today's clean, one blob of 151 px, `n.e.`
  (MT-192's count of the same clean: 151). By the criterion's own words
  (c) fails only at 20 px or under, which it did not read; by the
  ruling it is not held either. **P-3 is `not established` for every
  candidate.**

**What the failure voids, by the ruling.** Every figure that passes
through a clean of p061: the clean half of "found" for b01, b05 and b06
under every mask; every count of other ink lost, dark drawn and P-3 on
p061; DV-3 b for those three; DV-5 b for those three; DV-5 c; and the
px that differ outside every zone on p061. It voids nothing that passes
through no clean, and nothing on the six other pages.

**Where the 2 px of the run of record lie is not known.** The two
shipped cleans of that run were not kept, only their count
(`p061-repeat-diff.log`: "the position and size of its 2 px cannot be
read"). **No cause is known and none is stated.**

*How it could be wrong.* The control is strict by design: any pixel,
anywhere on the page, at any size. Whether it is too strict is not this
audit's to decide after the result; the ruling says so of every
argument from size, in either direction.

### E-6 Three repeats of p061, ordered after the run of record, as a diagnosis

**Made after the results were seen. They restore no p061 figure and
change no condition.** The orchestrator ordered them (`prompts\repeat.txt`:
"The first p061 run is the run of record and stays, with DV-5 a failed
on it ... run the p061 process exactly THREE more times, code and frozen
file unchanged ... Report all three whatever they show; run no fourth").
The adjudicator ruled without sight of them.

| Run | Started | Machine s | Two shipped cleans differ in | Log |
|---|---|---|---|---|
| of record | 19:33:48 | 119.2 | **2 px** | `clean.log` |
| repeat 1 | 19:41:27 | 123.3 | 1 px | `p061-repeat-1.log` |
| repeat 2 | 19:43:30 | 122.9 | 2 px | `p061-repeat-2.log` |
| repeat 3 | 19:45:34 | 121.4 | 2 px | `p061-repeat-3.log` |

**The control failed in all three repeats as well**, four runs of four.

What the repeats' pixels are (`p061-repeat-diff.log`). For the run of
record this is not known.

| Pixel | In | Difference | Grey | To the nearest of the three zones |
|---|---|---|---|---|
| `710,371` | repeats 1, 2 and 3 | 1 level in one colour channel | 117 in both cleans; does not cross 128 or 225 | 924.0 px (b05's) |
| `697,420` | repeats 2 and 3 | 1 level in one colour channel | 145 in both cleans; does not cross 128 or 225 | 884.8 px (b05's) |

Both are inside the shipped mask and are paper on the source. Between
runs, the first shipped cleans of repeats 1 and 3 are equal, and repeat
2's differs from each in 1 px of 1 level.

Every count made for the three balloons under every mask, and every
count at the 24 neighbouring settings, is the same in each repeat as in
the run of record: "EVERY COUNT of repeat N that is not the run of
record's: 0", three times, and "at the neighbouring settings: 0"
(`p061-repeat-diff.log`). That comparison covers the counts of the three
balloons and of the neighbouring settings. It does not cover the page's
count outside every zone (E-4), and that one moved: 1 and 1 px for A and
B in the run of record, then 2 and 2, 0 and 1, 2 and 2 in the three
repeats; C's 20,961 is the same in all four
(`out\p061-repeat-N\clean-p061.json`, read by the diff review, round 2,
`D:\bench\review\mt193\review\r2c.py`).

**What the writer makes of this, and does not.** The repeats show the
difference is not a one-off, and that in three later runs it was small
and far from the balloons. They do not show where the run of record's 2
px lay. **The ruling's must-not list now reads harder than the repeats
would suggest**: on their showing the counts for the three balloons look
steady. This audit keeps to the ruling all the same. The control was
fixed before the run, it failed, and a repeat made after the results
were seen is the kind of second look the story was built to keep out. So
`## Decided` rests on no p061 clean figure, and "A and C find b01 and
b06" is not written as a result anywhere here.

*How it could be wrong.* Three repeats of one page on one machine in
six minutes. A grey that is unchanged at two pixels says nothing about
a run whose pixels were not kept.

### E-7 The writer's look (C-8)

The writer opened, for each of the seven, the source, today's clean,
the ceiling clean and each candidate's clean, at full size and four
times enlarged, and the loose clean of b05: 86 crops in
`D:\bench\review\mt193\crops\`, seen as strips made by the writer's
`look.py` and `look1x.py`, which also compare the crops byte for byte.
One note per crop is in `out\writer-notes.tsv`, 30 notes. **The
writer's look decides nothing, and on p061 it is a look at pictures
whose counts are `not established`.** Where look and count disagree
both are given.

- **b01, p061.** Today: the two lines of the bar are left across the
  balloon. Ceiling: empty, outline whole, a small dark knot where the
  bar met the line. A and C (the same picture): empty, outline whole,
  the knot a little heavier; the writer would call it clean. B: both
  lines still there; not clean.
- **b05, p061.** Today: two long thin lines. Ceiling: empty, outline
  whole. **A and C: the lines are gone, and so is the balloon's own line
  at the upper left, from the join up and round to the top, with a dark
  blot where the bar met it.** B: empty, outline whole, one small nub on
  the line; to the writer's eye as good as the ceiling. The log reads
  one blob of 7 px of letter still ink on this clean, `n.e.`; by the
  ruling, whether B found b05 is `not established`. Look and log
  disagree; both stand, and neither is a result. The loose mask: the
  whole upper left of the outline gone, a longer stretch than under A.
- **b06, p061.** Today: the bar, and a long streak drawn down the
  balloon. Ceiling: empty. A and C: empty, a short thickening on the
  line at the left; the writer would call it clean. B: one long line of
  the bar left; not clean.
- **b09, p066** (control held). Today: the long cross stroke of ち left
  as a bar. Ceiling: bar gone, the line thin and broken at the corner.
  A and C: bar gone, a dark wedge in the corner where the stroke met
  the line. B: the same with a smaller wedge. The writer thinks a
  reader of the page would take the wedge for the outline's corner. The
  count says not found: one blob of 26 px (A, C) or 14 px (B) of letter
  still ink. **Look and count disagree; both stand.** The balloon's
  lower right is smeared today and in every clean.
- **b41, p097.** No rule changes it; the three crops equal today's byte
  for byte. The two bars of チ are left. Under the ceiling the letter
  goes and the patch loses its bottom edge.
- **b07, p063.** No rule changes it. A dark dot stays on the bottom
  rule; under the ceiling it goes.
- **b16, p075** (control held). Today: two long thin lines down the
  balloon. With the piece put in by hand: the two lines go, the balloon
  is empty and its outline whole. C's crop equals that one byte for
  byte. A's and B's equal today's.

Two sheets for you: `D:\bench\review\mt193\sheet-for-user-1.png` (p061's
three balloons) and `sheet-for-user-2.png` (p066 and p075), each with
the original, today's clean, the hand-marked clean and the rules'.

*How it could be wrong.* One look, by a writer who had read every count
first. "Would call it clean" is a judgement at four times enlargement,
not a measure.

## What would have to be true for this to be wrong

- **For "no candidate passes" to be wrong:** the letter, as MT-192's eye
  marked it, would have to be wrong by a blob of 12 px at b05's join
  (for A and C) or by 160 and 137 px in b01 and b06 (for B); or the
  measurer's `cand.py` and the adjudicator's separate script would both
  have to misread the frozen file the same way.
- **For the verdict to be wrong in favour of `no rule is worth
  building`:** it would be enough to hold that the gain is too small
  whatever the cost. That is a product judgement the evidence here
  neither supports nor refutes (Q-1).
- **For the verdict to be wrong in favour of a rule:** nothing here
  could show it. No candidate may pass after the fact.
- **For "A and B fail on different balloons" to mislead:** a rule joined
  from both might cover all three and still cost b05's outline, as A's
  picture of b05 suggests and no established figure shows.
- **For P-2 to be wrong:** the reader's class of r06 would have to be
  wrong, and the eye's marking agrees with it (A stays `not met`); or
  the seven p061 items would have to be an object (B `not met`), and the
  eye marked most of that ink as letter. Neither changes a result.
- **For the repeats to matter:** the story would have to allow a second
  look after the results. It does not.

## What was not checked

- Any clean of p061 that can be relied on. Not measured again for the
  record.
- Where the run of record's 2 px lie, and why two cleans differ.
- `cand.py` against the frozen file, line by line. The writer did not
  read it; the adjudicator's independent masks agree on p061 at the
  stated settings only.
- The neighbouring settings on any page but p061, so whether b09 or b41
  is found at a neighbouring value; the loose settings on any clean.
- Whether the ink a candidate gains inside the frames of the 51 is
  lettering by any marking: the eye marked only the six.
- Whether the 82 px lost on p089 under C are lettering.
- A second marking of the six (the story's PO-8), and a second reader.
- The Contract's one item per component for the reader (E-3).
- What a rule joined from A and B does. Deliberately: it would be a
  candidate stated after the first result.
- Any page outside the 46, the bench, the `live` gate, and anything of
  the benchmark chapter.
- The four of the 51 that hold ink outside the mask today (b03, b12,
  b28, b56).
- The reader's own viewing aids and the adjudicator's script: neither is
  kept.

### What the writer opened

The story, whole; `CLAUDE.md` and `rules.md`; `candidates.md`,
`measuring-report.md`, `reader-report.md`; every log named in this
audit; `reader\reader.tsv`, `INDEX.tsv`, `START-HERE.md`,
`out\reader-key.json`; the six prompts in `prompts\`; `p2.py`,
`clean.py`, `t.sh`, `queue.sh`; MT-192's audit for its form and MT-192's
`out\ac4.log` for the zone comparison of E-4. Images: the 86 crops,
on 15 strips of its own (a crop byte-equal to one already seen was not
viewed twice), and the reader's sheets r06 and r16. It
ran `p2.py` once, through `t.sh`, to `out\p2.log` (0.5 s, no model).

## Contract claims and report lines that did not hold

- **The control on two cleans** (DV-5 a) failed on p061. The Contract's
  C-6 ties only P-3 to it; DV-5 a says "every condition read there";
  the adjudicator's ruling settles which figures fall.
- **`p2.py` reads the failure differently from the ruling**: P-1 `not
  established` (ruling: `not met`, on the mask half alone) and P-3 of B
  `not asked` (ruling: `not established`).
- **The reader's kit is not the one C-7 described when it was planned**
  for a component whose gained ink lies in several places (reading 9).
  One condition, A's P-2, turns on it. The measurer's rule was written
  into C-7 afterwards, labelled, on the diff review's finding.
- **C-3 expected this story's zone counts to differ from MT-192's.** On
  the six, for the four figures compared, they are equal (E-4).
- **Three of the reader's six controls test less than planned**: a
  named negative's frame holds the balloon's text (E-3).
- **The reader worked outside its folder** to the extent of writing
  viewing aids to its own scratch folder and using neighbouring windows.
  It read nothing outside the kit, by its report.
- **The sheets for the user hold five of the seven balloons**, not a row
  for each: b41 and b07, which no rule changes, are named on sheet 2 and
  not shown, and the third rule has a picture of its own only where it
  differs from the first's (b16). The crops left out are byte-equal to
  ones shown or to today's clean.
- **The measurer listed `D:\bench\review\`**, names only (Scope).
- **The measuring report, "B misses b05 by one blob of 7 px"**, and its
  table marking b01 and b06 "found" under A and C, and DV-5 c "yes by
  the count": each rests on a p061 clean. The report predates the
  ruling. The log lines are as it quotes them.
- **`HEAD` moved during the third repeat** (Scope). The run of record is
  not touched by it.
- **Planning's note 3**, that the letter's end in b05 lies along the
  outline and A may leave it, held: that is the 12 px.
- No figure the writer checked in `measuring-report.md` differs from its
  log.

## Spike code

All of it is in `D:\bench\review\mt193\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. The directory is kept until a story built from this audit,
or your decline, closes the question.

- **`common.py`, `draw.py`.** The loader, the wrapper on
  `_glyphs_touched`, the marking, blobs, the session; taken from
  MT-192's scratch code with paths changed.
- **`cand.py`.** The three candidates and their settings, from the
  frozen file. **`synth.py`**: `cand.py` on drawn arrays, no page.
- **`xcheck.py`, `off.py`, `masks.py`, `built.py`, `pages.py`,
  `clean.py`, `clean.sh`, `kit.py`, `p2.py`, `llm.py`, `dv1.sh`,
  `t.sh`, `queue.sh`.** The measuring, in the Contract's order.
- **The diff review's, in `review\`:** `rv.py`, `rv2.py`, `rv3.py`,
  `strip.py` (round 1) and `r2a.py`, `r2b.py`, `r2c.py` (round 2), with
  their logs and pictures. They load no model. Unreviewed, like the
  rest.
- **`repeat.sh`, `repeat_p061.py`, `repeat_diff.py`.** The diagnostic
  repeats.
- **`reader\`, `reader-src\`.** The reader's kit and its sources.
- **`plan\`.** Planning's text and the script that spliced it into the
  story.
- **The writer's, in `writer\`:** `look.py`, `look1x.py`,
  `user_sheets.py`. None loads a model or reads a page; they paste
  crops the measurer made.
- **Not kept:** the reader's viewing aids and the adjudicator's script.

What a later story may take: the shape of the instrument (a candidate
as production's `erase_mask` with one function's answer widened, and
"switched off" as its control); the mask half of "found" as a count
that needs no inpainter; the loose setting as the control that a 0
means something; the gate lines of `masks.log` as a record of which
piece each rule cut and why it was refused.

What it must re-derive and must not take: every count; any clean of
p061; the cost count, which has never been seen to work on an
established clean; the six `fitted` numbers; the reader's classes and
the eye's markings as a test oracle; a check on a pair of cleans
without first saying what a failure voids; and its tests, written
first.

## Stories filed

None. FU-1, FU-2 and FU-3 under "Decided" are proposals; each is yours
to accept, and none is filed without you.
