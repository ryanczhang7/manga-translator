# Lettering joined to an outline: how often it is left on the cleaned page, what leaves it, and what the best possible clean looks like - MT-192

Spike MT-192 (EPIC-13). Written on 2026-12-24 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override
seen), **the writer**, from the output of three earlier pieces of work.
What each was given is quoted from the prompt the orchestrator saved for
it in `D:\bench\review\mt192\prompts\`, before it was sent.

- **The measuring before the freeze, M1**, a `feature-developer`
  (planned `opus`; its report says it resolved to `claude-opus-5-6`).
  `prompts\M1.txt` gave it the story's Contract and "Contract C-10 steps
  1 to 3 ... the eye's kit exactly as C-4 describes it", and said of the
  kit: "It goes to a reader who must not know any result. No file in it
  may name an expected count, a page of interest, any of the five
  balloons, MT-191, what the cleaner does or left, or which frames are
  controls." Its hand-back is `D:\bench\review\mt192\m1-report.md`.
- **The eye**, a separate `lead-po` (planned `fable`; its report does not
  name the model it resolved to). `prompts\eye.txt` is one sentence, and
  it is all the eye was sent: "Read
  `D:\bench\review\mt192\eye\START-HERE.md` and do what it says; open
  nothing outside that folder, not the story, not an audit, not any
  other folder under `D:\bench`; when you have run `freeze.sh`, report
  the files you opened and the commands you ran." It classed 58 places,
  marked the lettering of the six it called `joined`, and froze
  `eye\eye.tsv` at 2026-12-24 11:10:52, sha256
  `87f6d38d52ffbf0730eb09f245d6abf0e38014631f93433c3a89d01d148a4fab`
  (`freeze-eye.txt`). Its hand-back, word for word, is `eye-report.md`.
- **The measuring after the freeze, M2**. `prompts\M2.txt` begins: "You
  are now M2, the measuring AFTER the freeze, of MT-192 (you are M1,
  resumed; your own scripts, never run, are what you start from)." **M1
  and M2 are one agent, resumed**, not two. It was told: "Give no
  reading of whether a balloon looks clean: that is the writer's." Its
  hand-back is `measuring-report.md`.
- **The writer** was told (`prompts\writer.txt`): "You are not the eye
  and not the measurer, and you change no class, no marking, no rule and
  no criterion", and "The verdict of AC-5 (5) is yours to judge on the
  figures; nobody has suggested one to you."

Every log named below is in `D:\bench\review\mt192\out\`. Every figure
was read by the writer from the log named beside it, not from a report.
A figure the writer added up itself says so.
The passages on b16, b15 and b34 were changed after diff review round 1;
their figures are the diff review's, from
`D:\bench\review\mt192\review\near3.log` and `b16.log`, and a second
review recounted them (`review\r2-figs.log`).

**Four things about how this was made that a reader should have before
any number.**

1. **The eye did not judge by looking alone.** By its own report it
   "wrote four scratch scripts that import the kit's own `draw.py`" and
   read only kit files with them, and "many `not joined` calls, and the
   exact join pixels, rest on what they reported and not on the images
   alone". The report then names five scripts (`pieces.py`, `where.py`,
   `clus.py`, `green.py`, `dump.py`). They were written to its session's
   scratch folder and are not kept with the kit. The Contract (C-4)
   calls `draw.py` "the eye's only instrument"; that did not hold.
2. **The eye put provisional rows through its file.** To use `draw.py`'s
   report of ink pieces it "temporarily put a frame-shaped `S` row for
   every id into the file, then removed them all before the final rows".
   The frozen file holds no such row (`join.log`: "rows that cannot be
   read or do not fit: 0"; it has `S` rows for the six `joined` ids, P
   and H, and for no other id). The overlays left in `eye\overlay\` for
   the 52 ids classed `not joined` were drawn from those provisional
   rows: the red on them is a frame, not a marking.
3. **The kit shows the two built check cases' characters without their
   lines.** The check case H is the printed 本 of p084 with a black line
   drawn against it; the real place it was built from is one of the 58
   (b23), and its crop shows 本 whole. The same holds for the practice
   case P and b39 (`m1-report.md`, amendment 2; the story's Notes, A-2;
   seen by the writer on `eye\sheets\class-07.png` for b23). An eye that
   recognised the character could have compared the two. The eye's
   report does not say it did.
4. **One run was started beside another repository's gate run.** The
   Contract asks that the machine queue be shown free before each run
   that uses the GPU. `run-status.log` shows the queue "held by pid
   1063 ... in /d/fantasy-world-builder: scripts/gates.sh" at 11:12:48,
   one second before the first run of AC-2's counts. M2 kept that run
   (`ac2.first.log`, `ac2.first.json`, `shipped-clean.first.npz`), and
   ran it again at 11:23:11 with the queue free. **`ac2.log` is the
   second run**, and it is later in `times.log` than `ac3.log` and
   `ac4.log`. The rows of the two runs are identical (`ac2-repeat.log`:
   "ac2.json byte-identical"; the writer's own `cmp` agrees); the two
   cleans differ in 1 px of 1 level on p061. The cleans of AC-4 ran with
   the queue free (`run-status.log`, 11:20:36).

**The eye's hand passed its check.** On the built case H the eye's
marking missed 0 px of the character and took 0 px of the line, against
a tolerance of 41 px each (`join.log`). So no figure below carries a
correction for it. What that check can and cannot show is in E-2.

**Names.** These are MT-191's, restated before anything is counted
(`docs/wiki/audits/MT-191-oversized-lettering-outside-the-mask.md`,
"Names" and E-3).

- *Ink* is a pixel of the source page whose grey is 128 or under. *A
  component* is an 8-connected piece of ink, named by page and box,
  `x,y wxh`. *Paper* is a grey of 225 or over.
- *The mask* is what production's `erase_mask` returns for the page.
  *The raw union* is the union of the detector's raw regions it starts
  from.
- *Oversized* is a component the mask touches, over 71 px on a side,
  that the dash rule does not take. *A holder* is the piece of the mask
  a component has a pixel in, named by page and box. Here a holder also
  has an id, `b01` to `b58`.
- *A mark, by the plain rule* (MT-190's): on a cleaned page, an
  8-connected blob of at least 6 px at grey 128 or under, inside the
  mask, counted as pixels inside the truth's polygons + pixels outside
  them.
- *The letter* and *unsure* are the two sets of ink the eye's marking
  gives for a balloon: ink it reads as lettering, and the few pixels at
  a join it could not give to the letter or to the outline. *The
  marking* is both together. *The join* is the ink outside the marking
  that touches it, one pixel deep.
- *The ceiling* is one clean of the page in which the mask is the
  shipped mask together with the eye's marking, dilated as the shipped
  mask dilates. **It is what a rule that found exactly the eye's stroke
  would get. It is not a rule, and no rule here finds that stroke.**

## Scope

- **What:** on the 46 development pages, how many balloons hold
  lettering that is one piece of ink with the balloon's outline, a
  caption's border or a black background; what the cleaner leaves of
  that lettering today; which test of `clean/mask.py` keeps it out of
  the mask; whether the streak the cleaner draws in some of these
  balloons goes when the stroke is in the mask; and how the balloon
  looks in the ceiling clean. No rule is stated, tuned or priced.
- **On what:** `D:\bench\blackjack-v1-ep02-03-mt192\`, a byte-for-byte
  copy of the 46 pages made for this story (`dv1-before.log`: 46 files,
  "equal 46, different 0"), cleaned without translation by `mangatl-run
  --no-translate` (`run-dev.log`: "46 pages written ... 0 pages not
  cleaned"; the command line is in `times.log`), with the truth
  document the user confirmed on 2026-11-30, sha256
  `de46544a7a09cf57e1f86b9270fe27d9ebfcc2ec63057316ba4eaebe64baa1ae`,
  the same for the original and the copy, before the first run and
  after the last (`dv1-before.log`, `dv1-after.log`; the writer's own
  `sha256sum` at 11:34 prints it again for both).
- **At which commit:** `HEAD` `993d985`, `origin/main` `0ce8d8c`, which
  is after MT-191's merge. `HEAD` is one commit past `origin/main`, the
  commit that planned this story; `git diff --quiet origin/main HEAD --
  src packaging tests` exits 0 before and after (`dv1-before.log`,
  `dv1-after.log`). `git status --porcelain` prints nothing before and
  the story file alone after. The erase mask of every one of the 46
  pages equals the one MT-191's copy gives (`xcheck.log`: "pages whose
  erase mask differs 0; mask components on -mt192 342"); the cleaned
  pages the two runs stored differ in 2 px of 1 level, on p061 and p089.
- **No file of the benchmark chapter was opened in any copy** by the
  writer: nothing under `D:\bench\all-jp\`, `all-en\` or `dl\`, no
  `blackjack-v1-ep01*` path, and no live-run log or crop was read,
  listed or passed to a command. The two measuring reports and the
  eye's report record none, and the check on the scripts' text prints
  nothing over 27 scripts (`dv1-after.log`). The writer can vouch for
  its own commands and for what those records say, and for no more.
- **What the eye was given.** One sentence (quoted above) and the folder
  `D:\bench\review\mt192\eye\`, 208 files under `kit.sha256`
  (`kit-seal.log`): `START-HERE.md`, `INDEX.tsv` (id, page, window,
  frame), `draw.py`, `score.py`, `freeze.sh`; `sheets\class-01.png` to
  `class-14.png`; `crops\b01.png` to `b58.png`; 124 gridded
  enlargements in `grid\`; `practice\` (4 files) and `check\` (3
  files); and beside them the empty `eye.tsv`, `kit.sha256` and an
  empty `overlay\`. All 208 were unchanged at the freeze
  (`freeze-eye.txt`), at the end of the measuring (`dv3-end.log`: 208
  OK, 0 not) and when this audit was written (the writer's own
  `sha256sum -c`: 208 OK).
- **What the eye could not avoid knowing**, by the Contract's C-4 and
  the kit's own page: that the question is lettering joined to an
  outline; that each frame "is the box of one piece of a program's
  mask" (`START-HERE.md`), so roughly where a region lies; that "a
  mechanical rule drew the list of places. Some of them are there as
  controls; you are not told which"; the page numbers; that P and H are
  built; and the repository's `CLAUDE.md` and `rules.md`, which every
  agent has and which hold no result. **Added from the eye's own
  report:** the phase lock refused one of its writes and its message
  named the story and its phase ("the lock (MT-192, PLANNED)"); it
  wrote a backup of `eye.tsv` and its scratch scripts to its session's
  scratch folder; it says it "opened nothing outside" the kit. Point 3
  above belongs here too.
- **What was on disk and it was told not to open:** planning's dry
  marking of one balloon (`plan\`), the list that says which holders
  are controls (`out\`), today's cleaned pages, and everything of
  MT-191's. **Its blindness rests on its instruction and on its own
  report of what it opened.** Nothing here can check that report.
- **Where a hand-back reports more than its prompt named.** M1 opened
  `src/mangatl/clean/inpaint.py`, some of MT-191's and planning's
  scratch files and seven images of its own kit, all listed in its
  report; it says it "gave no class and hold[s] no reading of any of
  the 58". M2 opened the five lines of MT-191's `eye-marks.tsv` for the
  five balloons and, by script, MT-191's `marks.json`. M2 was told to
  "look at each of the crops ac4 writes"; it reports looking at the
  four-times ones only.
- **No paid call was made.** The run carries `--no-translate`, and
  `SELECT COUNT(*) FROM llm_call` on the copy's project prints 0 after
  the run and after the last measurement (`dv1-before.log`,
  `dv1-after.log`). No bench run, gate run or self-test was made.
- **What changed in the repository:** this file and the story. No
  source, test, constant, packaged model or truth document.
- **Cost:** 1,131.0 s of machine time over 16 timed runs (`times.log`,
  the writer's addition: 568.6 s before the freeze and 562.4 s after),
  against a budget of 30 minutes. The Contract expected about 9
  minutes. The runs that took longest against their estimate: the
  shipped run, 157.4 s for 120; AC-3, 185.1 s for 60; the first AC-2
  run, 188.8 s for 100, beside the other repository's gates, and 95.9 s
  alone. The eye worked from 10:53:35 to 11:10:52 by its own report.
  The writer's scripts load no model and are not in `times.log`.

## Decided

Each verdict is a string the story's criteria fixed in advance. **A
string is a rule's output on six balloons, read through one eye's
marking.** Under each one stand the figures and, where the writer's own
look at the crops reads the place differently, that reading. Neither
changes the other.

### (1) How often (AC-5 (1); rests on E-2 and E-3)

**Six balloons on four of the 46 pages hold joined lettering, and all
six leave letter on the cleaned page. Five of the six are hand-drawn
sound effects, on three pages.** By the frozen classes (`eye.tsv`,
`join.log`) and the count of what is left (`ac2.log`):

| Balloon | What it is | Letter still ink today, in blobs of 6 px or more |
|---|---|---|
| b01, p061 `239,1698 81x206` | プルルル, a phone ringing | 3 blobs, 571 px |
| b05, p061 `1109,1251 94x284` | the same sound, a second balloon | 1 blob, 344 px |
| b06, p061 `1135,1638 91x245` | the same sound, a third balloon | 13 blobs, 891 px |
| b07, p063 `896,1138 188x245` | printed narration in a ruled box | 1 blob, 10 px |
| b09, p066 `548,114 72x219` | ちゅううう | 1 blob, 379 px |
| b41, p097 `893,1159 59x52` | チャ | 2 blobs, 267 px |

- The five hand-drawn ones are the five balloons MT-191's writer saw.
  The sixth, b07, is the caption MT-191 described as "one dark dot is
  left on the border where で touched it". It is the same kind of
  join and a different size of problem: 10 px against 267 to 891.
- "Balloon" here is a holder. For these six, one holder is one balloon
  or caption, as the writer saw on the crops.
- **AC-1's count is established** by the two controls the story set
  (`join.log`, "AC-1's count is established (PO-3)"): the eye classed
  all five of MT-191's balloons `joined`, and classed none of the 22
  control holders `joined`.
- **What the count leaves out, and it is not little** (E-2, "What the
  list cannot see"). The list holds only places where the mask touches
  a piece of ink over 71 px, and "joined" means joined at an ink
  threshold of 128. The eye named three near misses. One of them,
  b16 on p075, a hand-drawn カチャ, **comes out with two long thin lines
  left down the balloon, a defect that looks like b06's streak, in a
  balloon classed `not joined`.** That class stands and is right by
  pixels: b16's lettering is not one piece with its outline at any ink
  threshold under 225 (the diff review's `review\near3.log`). Its cause
  is a different one, a piece under 71 px that the paper ring refuses
  (E-2). By the frozen classes the answer is six; the same visible
  defect is in at least one balloon more, for a reason this story did
  not study.

### (2) The cause (AC-5 (2); rests on E-4)

**Over the set: `the join and another test`, for six of six.** No
balloon is `the join alone` and none is `the detector's region`
(`ac3.log`, "AC-3 strings").

In plain words: the lettering is one piece of ink with the outline, and
that piece is far too large for the mask to take. But cutting the
lettering free of the outline is not enough either. Cut free, the piece
of lettering that is left outside the mask is **still refused by a test
of its own**: it is over 71 px on a side, or the ring of paper round it
is not clean enough, or both.

| Balloon | Join, px | The piece left outside when cut free | What refuses it, in `_glyphs_touched` |
|---|---|---|---|
| b01 | 22 | `214,1700 106x130`, 361 px outside the mask | the size test and the paper ring (ring share 0.7973 against 0.84) |
| b05 | 12 | `1094,1260 109x91`, 255 px | the size test (ring share 0.8437) |
| b06 | 9 | `1120,1643 109x174`, 409 px; and `1135,1685 1x1`, 1 px | the size test and the paper ring (0.8029); the single pixel is never asked about |
| b07 | 4 | `1013,1364 21x21`, 8 px | the paper ring (0.7972); the piece is under 71 px |
| b09 | 15 | `524,121 97x105`, 127 px | the size test (0.8561) |
| b41 | 30 | `900,1154 47x28`, 139 px | the paper ring (0.7046); the piece is under 71 px |

**Three things these strings hide, which belong beside every one of
them** (`ac3.log`; M2's report raised them, and the writer read each in
the log):

- **"What refuses it" names the first setting that let the piece in,
  and the script tried `_glyphs_touched` first.** The other function,
  `_own_glyphs_taken` (MT-188's clause), refuses each piece as well,
  and also takes each one whole once its own tests are switched off:
  for b01, b05, b06 and b09 its size test together with both its paper
  tests, for b07 and b41 its paper test round the grown piece alone.
  So each piece is refused twice, and the table names one of the two.
- **b05's verdict rests on the cut itself.** Setting the join to paper
  whitens the ring of the piece it frees. b05's piece passes the ring at
  0.8437 against 0.84; with the 12 pixels of the join counted as not
  paper it is 0.8395 and would fail the ring too. b09's stays above
  (0.8482). So "the size test alone" is true of two balloons only if
  the join really were paper, and of one otherwise.
- **The cut by itself changed nothing.** In all six the marking's ink
  outside the mask is the same on the cut page as on the page as
  shipped: 361, 255, 410, 8, 127 and 139 px.

**It is not the detector's region.** A stored region lies over every
one of the six, and the raw union holds most of each marking: 2,899 of
3,353 px for b01, 3,341 of 3,648 for b05, 2,917 of 3,404 for b06, 4,593
of 4,609 for b07, 2,159 of 2,333 for b09, 437 of 620 for b41
(`join.log`). What is outside is the far end of a stroke. Why the
region stops where it does was not asked (it is MT-189's).

**Taking the whole joined piece is not a way out**, as MT-191 said and
as measured here: for b05 it brings 164 px of ink that is not lettering
into the mask, and the clean then loses a stretch of the balloon's
outline (151 px, and plain on the crop). For the other five the joined
piece is page-sized, and taking it brings in 35,797 to 152,549 px
(E-4).

### (3) The streak (AC-5 (3); rests on E-5)

**For p061's three balloons: `a consequence of the cut`. For b09 and
b41: `a separate fault`. For b07 nothing is drawn today.** (`ac4.log`,
"streaks".)

| Balloon | Drawn by the cleaner today | In the ceiling clean | String |
|---|---|---|---|
| b01 | 38 px, 3 blobs | 0 px | `a consequence of the cut` |
| b05 | 26 px, 2 blobs | 4 px, no blob | `a consequence of the cut` |
| b06 | 339 px, 12 blobs | 0 px | `a consequence of the cut` |
| b07 | 6 px, no blob | 3 px, no blob | nothing drawn on the shipped clean |
| b09 | 143 px, 4 blobs | 130 px, 3 blobs (116 px; 101 of them within 2 px of a blob of today's) | `a separate fault` |
| b41 | 68 px, 2 blobs | 19 px, 1 blob (10 px, all within 2 px of a blob of today's) | `a separate fault` |

- **The long streak MT-191 saw in b06 is a consequence of the cut.**
  With the eye's stroke in the mask the cleaner draws nothing there.
  The writer's eye agrees: the doubled streak down the middle of the
  balloon is on today's clean and not on the ceiling clean.
- **What the rule calls "drawn" in b09 and b41 is not a streak**, by
  the writer's look. In b09 it is at the lower right edge, where the
  balloon's own line is broken and smeared onto the tone outside it,
  today and in the ceiling clean alike. In b41 the 10 px lie along the
  edge of the black. Both balloons stand on tone or black, where the
  Contract warned that this count "is not a count of streaks" (C-6).
  The string is the rule's; what it marks there is damage to the
  outline that the stroke did not cause.

### (4) With the stroke in the mask, is the balloon clean and its outline whole? (AC-5 (4); rests on E-5)

**`yes, on 1 of 6`** (b05). This is the rule's string, as it came out
(`ac4.log`, "AC-5 (4)"). The control that a loose mask is seen to
damage an outline printed 1 blob of 151 px, above zero, so the measure
was seen to work (`ac4.log`, step 8).

**This is the ceiling, the shipped mask and the eye's stroke, not a
rule.** What failed in the other five, with its size, and the writer's
own reading of the same crops beside it:

| Balloon | Clean, by the rule | Outline whole, by the rule | What failed, and how big | The writer's look at the ceiling clean |
|---|---|---|---|---|
| b01 | yes | no | 1 blob of 8 px of outline lost, `213,1731 1x8`, all of it the join | empty balloon; the left line is a little thinner for about 20 px and is not broken. Clean and whole, to the eye |
| b05 | yes | yes | nothing | empty balloon, line complete. Clean and whole |
| b06 | yes | no | 1 blob of 6 px, `1119,1673 1x6`, all of it the join | empty balloon, streak gone; a soft spot in the left line that can be found enlarged and not at full size |
| b07 | yes | no | 1 blob of 6 px, `1055,1143 6x1`, on the top rule, away from the join | the dot is gone; the writer cannot tell this top rule from today's |
| b09 | no | yes | 116 px drawn in 3 blobs, and 1 blob of 8 px of marking still ink, all of it unsure ink | no lettering left; the lower right outline is broken and smeared exactly as it is today |
| b41 | no | yes | 10 px drawn in 1 blob | no lettering left; the bottom line of the balloon is missing, as it is today |

(The sizes and boxes are `ac4.log` and `lost.log`; the looks are
`eye-marks.tsv`.)

**Two readings that belong beside this string wherever it is quoted:**

- **The three "outline not whole" are 6 to 8 px, at the floor of the
  rule (6 px).** Two of the three are the one-pixel column of outline
  that touches the letter, beside pixels the eye itself marked
  `unsure`. The writer can see one of the three faintly, enlarged.
- **"Outline whole" compares with today's clean, not with the original
  page.** Where today's clean has already lost outline, the rule cannot
  see it. Against the original, the other ink in the zone that is no
  longer ink, in blobs of 6 px or more, is much the same before and
  after for the two balloons the rule calls whole: b09, 3 blobs of 81
  px today and 3 of 78 in the ceiling clean; b41, 1 blob of 128 px
  today and 2 of 106 (`ac4.log`). The writer sees both on the crops:
  b09's outline broken at the lower right, b41's bottom line gone.

So the same six balloons read three ways. By the rule: 1 of 6. By the
writer's eye, asking only whether the lettering is gone: 6 of 6, with
14 px of the markings' 17,967 still ink over all six (`ac4.log`; the
total of the markings is the writer's addition from `join.log`). By the
writer's eye, asking whether the balloon is fit to set English in: 4 of
6 (b01, b05, b06, b07), and the two that are not are spoiled by damage
that is there today and that the stroke did not cause.

### (5) Is a second spike, of candidate rules, recommended? (AC-5 (5); rests on E-2 to E-6)

**`worth a spike of candidates`.** This is the writer's judgement, and
it is a judgement on five balloons.

The sentence the Contract asks for (C-9): over the six balloons the
ceiling takes the marking still left as ink from 2,587 px to 14 px,
brings 145 px of other ink newly into the mask and loses 3 blobs of
outline, 20 px in all; taking the whole joined piece instead brings in
164 px and visibly erases 151 px of outline in the one balloon where it
is possible at all, and 35,797 to 152,549 px in the other five; and
this rests on six balloons on four pages, five of them hand-drawn sound
effects on three (`ac4.log`, `ac3.log`, `join.log`; the 20 px is the
writer's addition). **A ceiling is not a rule: it uses a marking made
by an eye, and no rule in this story or in MT-191 finds that marking.**

Why the writer comes down on this side:

- **You have decided these balloons are to be cleaned and translated**
  (2026-12-24), and today every one of the five hand-drawn ones comes
  out with a long black stroke across it. A stored region lies over all
  five (`join.log`), so the pipeline already treats them as text.
- **The inpainter is not what stops it.** Given the stroke, it removes
  the lettering in six of six and the streak in three of three, and
  four of the six balloons then look right to the writer.
- **The cost at the ceiling is small and local**: 145 px of other ink
  over six balloons, against tens of thousands for the only other
  shape of rule measured.
- **The cause is narrow and the same in all six**: a join of 4 to 30
  px, and behind it the two tests of `_glyphs_touched`. A second spike
  has something definite to state candidates about.
- **It is cheap to look.** Everything after the freeze took 562.4 s of
  machine time (`times.log`).

What argues against it, and the writer does not think these are small:

- **Nothing here shows that the stroke can be found without an eye.**
  That is the whole of what a rule would have to do, and the ceiling
  skips it. A rule would have to do three things no rule here was
  shown to do:
  1. **find the join**, a line of 4 to 30 px where a stroke runs into
     an outline, with nobody marking it;
  2. **then let in a piece that the two existing tests refuse** (four
     of the six pieces are over 71 px, and four fail the paper ring at
     0.70 to 0.80 against 0.84), **without letting in a balloon's own
     arc**. Those two tests exist to keep outlines and art out. MT-191
     moved the size limit by 10 px and lost an outline;
  3. **stop at the outline to the pixel.** Even the eye's marking cost
     the one-pixel column at the join in two balloons.
- **Five balloons, three occasions.** The three on p061 are one phone
  ringing. Any candidate would be shaped on these five and judged on
  the same five. That is how MT-191's rule came to rest on one case
  with a fitted number.
- **The join is not the only way in.** b16 shows the same lines left
  with no join at all: a piece under 71 px, refused by the paper ring
  at 0.8327 against 0.84 (E-2). The ring is also the test named for
  four of the six. A rule that finds joins and nothing else would leave
  b16 as it is, and 124 other cut components that are not oversized
  were not looked at.
- **By the rule the ceiling itself is clean and whole in 1 of 6.** If
  that string is taken at its word, the best any rule can do is poor.
  The writer reads it as 4 of 6 for the reasons under (4), and that
  reading is one eye's.
- **Two of the five would still not look right** (b09, b41), because of
  outline the cleaner erases today for a reason nobody has measured.
- **No tracked number would move.** The truth document has no region on
  any of the five (E-2), so no bench figure sees them, and this story
  meets no line of EPIC-13's "Done when".

**What would change it.** `not worth building` would be the better
string if a spike of candidates found no rule that takes at least the
three p061 balloons without adding ink to any of the 51
places classed `not joined` other than b16; or if you would rather leave these strokes than pay for
a second spike. Whether an error of the eye's hand puts a figure in
doubt does not arise: on H it was 0 and 0.

### What this bears on in MT-189

Nothing in MT-189 is changed by this story. Three things in it should
be read with this audit beside them when it is planned.

- **Its Context, "The development set has no case of this kind".**
  MT-186 counted lettering joined to an outline on the development set
  as 0, and it counted "on 253 truth regions" (its audit, "The
  development set"). This audit finds six holders on the same 46 pages
  where lettering is one piece of ink with an outline, a border or a
  black background and the mask's size test refuses that piece
  (`join.log`, "JOINED BY PIXELS: yes" six times; `ac3.log`). The truth
  document marks only one of the six, the caption (`join.log`).
  *Inferred, not checked:* that is why a count over truth regions found
  none. **What stays true of that sentence:** p020's う has no pixel in
  any region, and in all six here a region covers most of the
  lettering. The set still has no case of lettering joined to an
  outline that **no** region reaches.
- **Its AC-2**, the count of balloons whose display lettering is one
  ink component with the outline. On this evidence the count is not
  zero: five hand-drawn sound effects on three pages, by one eye. This
  is not MT-189's count. It was made over 58 places the mask touches,
  not over the whole set, and it cannot see lettering no region
  touches, which is MT-189's own class.
- **Its AC-4**, the erase tried on a page built for the purpose. This
  audit did on six real balloons most of what AC-4 plans on a built
  one: lettering left (14 px of the markings), outline lost (3 blobs of
  6 to 8 px), the path (the model, in all six), the crops, and a
  control in which an outline is seen to be erased (151 px). **One
  difference matters:** the mask here is the eye's stroke grown by 2
  px. AC-4's is "a mask that covers the lettering as a raw region
  would", and a raw region is a blob that would cover the outline at
  the join as well. So these six say what the inpainter does with an
  exact stroke, not with a region.

### Follow-ups proposed

None is filed by this story. Each is yours to accept.

- **FU-1 - A spike: can a rule find a stroke that runs into an outline,
  and what does each candidate cost?** *Recommended (Q-1).*
  *Files it would write:* one audit under `docs/wiki/audits/`; no
  source.
  *Evidence:* six balloons on four pages where joined lettering is left
  (E-2, E-3); the cause, the same two tests in all six behind a join
  of 4 to 30 px (E-4); the ceiling, 2,587 px to 14 px for 145 px of
  other ink (E-5).
  *What its criteria would have to hold a candidate to:* each candidate
  stated in full before it is measured, by someone who says what they
  had in view; the three things listed under (5); every one of the 51
  places classed `not joined` other than b16 gains no ink; the pixels a
  candidate adds to each of MT-191's five named negatives reported by
  name, as a count and not as a refusal, because one of the five, p075
  `2,258 168x161`, is b16's own outline (the one setting that takes
  b16's piece whole adds 1 px of it: `review\r3-neg.log`); b16 counted beside the six as a
  balloon where lettering is left, with no join and no hand marking, so
  that a candidate that takes its 30 px is not marked down for it; b34
  reported by name; each clean judged against the original page as well
  as against today's clean; and the words "shaped on five balloons"
  wherever a number appears.
- **FU-2 - The same list and the same blind marking on another
  chapter, to find balloons nobody has shaped a rule on.** *Proposed
  only as Q-1's option (c).*
  *Files it would write:* one audit under `docs/wiki/audits/`; no
  source.
  *Evidence:* five hand-drawn balloons on three pages, three of them
  one sound effect (E-2); the list took 26.2 s without the model
  (`times.log`) and the eye 17 minutes by its own report. Which chapter
  is yours to name, and not the benchmark chapter's held-out pages.
- **FU-3 - Why the cleaner erases the balloon's own line at the lower
  right of b09 and the bottom of b41.** *Not recommended as a story of
  its own; recorded so that it is not lost.*
  *Files it would write:* one audit under `docs/wiki/audits/`; no
  source.
  *Evidence:* other ink no longer ink today, in blobs of 6 px or more:
  3 blobs of 81 px in b09 and 1 of 128 px in b41, little changed by the
  ceiling (`ac4.log`); seen by the writer on both crops
  (`eye-marks.tsv`). It is part of MT-190's open question, which marks
  of a holder are outline drawn back and which are defects.

### Questions for the user

- **Q-1 - Hand-drawn sound effects that touch their balloon's outline
  come out with a stroke left: five balloons on three of the 46 pages
  (and a sixth place with a 10 px dot). File a second spike to look for
  a rule?**
  The numbers: today 2,587 px of lettering is left over the six. With
  the stroke marked by hand and added to the mask, 14 px is left, the
  streak in p061's balloons goes, and four of the six balloons look
  right to the writer (one of six by the story's strict rule). No rule
  here finds the stroke without the hand marking. One more balloon
  (sheet 3, p075) comes out with two lines left although its lettering
  does not touch the outline; its letters are a small piece that one of
  the same two tests refuses. FU-1 would measure it beside the six.
  (a) **Recommended:** yes, file FU-1. It measures; it builds nothing.
  (b) No. The strokes stay; the finding stays written down here.
  (c) First look for more cases on another chapter (FU-2), so that a
  rule is not shaped on five balloons, three of them one sound effect.
- **Q-2 - The truth document has no region on any of the five
  hand-drawn balloons. Add them?**
  The numbers: of the five markings, 0 px lie inside a truth polygon
  (3,353, 3,648, 3,404, 2,333 and 620 px inside none; `join.log`). So
  the bench reads these balloons as not there, and nothing it reports
  can show them cleaned or not. The truth documents are yours to edit;
  no agent edits one.
  (a) **Recommended:** add the five when a story that would change
  these balloons is planned, and not before. Until then nothing reads
  them, and every open story names the present document by its hash.
  (b) Add them now.
  (c) Leave them out: these balloons stay judged by eye.
- **Q-3 - MT-189 says the development set has no lettering joined to
  an outline, and plans to try the erase on a built page. This audit
  has six real cases. Should MT-189 be planned with them?**
  The numbers: six holders on four pages, five hand-drawn; the figures
  under Q-1. They are cases a region reaches in part; p020's
  letter is one no region reaches at all.
  (a) **Recommended:** yes. When MT-189 is planned it reads this audit
  first; its Context sentence is corrected, and its AC-4 may use these
  balloons beside or in place of a built page. It still needs the pages
  you said you would name, because these six cannot show why a
  detector stores nothing over a letter.
  (b) No. MT-189 stays as written and measures its own.
- **Q-4 - The classes and markings were made by an agent that also
  wrote and ran small scripts of its own on the crops, where the plan
  gave it one drawing tool. Is that acceptable?**
  The numbers: it classed all 5 of MT-191's balloons `joined` and 0 of
  the 22 controls; on the built check case it missed 0 px and took 0 px
  (tolerance 41); the writer's recount of its six markings from its
  file matches the logs to the pixel (`writer-recount.log`).
  (a) **Recommended:** yes. By its report the scripts read only the
  kit's own crops, and the frozen file is what was measured.
  (b) Look at the six yourself, on
  `D:\bench\review\mt192\sheet-for-user-1.png` and `-2.png`.

## Evidence

Nothing in this section is settled. A story that depends on a number
here measures it again.

### E-1 The inputs, the order and the controls (AC-6; DV-1 to DV-6)

**The order.** The list, the kit and the checks on the instruments came
first (10:38 to 10:51, `times.log`). The eye froze its file at
11:10:52 (`freeze-eye.txt`). The first count on a marking, `join.log`,
started at 11:12:36, and AC-2, AC-3 and AC-4 after it (`times.log`;
its times are start times, which `run-status.log` confirms for the GPU
runs). The first line of `join.log`, `ac2.log`, `ac3.log`, `ac4.log`
and `lost.log` carries the frozen file's sha256. M2 changed one script
after the freeze and before any count, `ac4.py`, to the reading the
orchestrator ruled (the story's Notes, A-3); the file's time is
11:12:35, one second before `join.log` starts. Its report says that
after a count was seen it changed none, and `scripts-m2.sha256` checks
clean against the scripts as they stand (the writer's `sha256sum -c`).

**The controls, each with the count that had to come out above zero.**
The lines themselves are pasted in the story under DV-1 to DV-6.

| Control | Result | Log |
|---|---|---|
| The tree, the copy, the truth, nothing spent | same commit before and after; 46 pages equal; truth hash unchanged; `llm_call` 0 | `dv1-before.log`, `dv1-after.log` |
| The instruments change nothing when asked to change nothing | wrappers installed, 46 of 46 masks identical; lift with no function, 46 of 46, 128 sizes asked, 0 admissions; empty cut, 46 of 46 | `dv2a.log` |
| The script's mask is the run's mask | 3,128,076 px differ between source and stored clean, none of them outside the mask | `dv2a.log` |
| The path verdict is production's | 342 components, 192 flat, 150 model, 0 disagree, 0 partly painted; with the flat fill off, 0 flat | `count-sentinel.log`, `count-off.log` |
| The lift acts on one box | p084 `1146,420 81x73`: 6 px outside as shipped, 0 with the limit lifted in either function alone | `ac3.log` |
| The list holds what it must | the five holders and three named components each found once; 67, 54, 22 and 4, planning's figures exactly | `list.log` |
| The list's filter acts | dash rule off: 67 becomes 71, the 4 added being the 4 the growth took as shipped | `list-nodash.log` |
| The eye's hand on a known case | H: missed 0, taken 0, tolerance 41; the whole built piece given as the letter scores taken 504, as it must | `join.log` |
| The hand and the page agree | 8 markings compared, 0 differing | `join.log` |
| The counts see a letter that is left | p105's control: 0 px still ink as cleaned, 3,833 with the erase put back | `ac2.log` |
| "Drawn" can fire and can be zero | 0 before a planted 3 x 3 block, 9 px and 1 blob after | `ac2.log` |
| Each cut acts | six of six: the join above 0 px, every cut-free piece free of other ink | `ac3.log` |
| Two cleans in one process agree | 0 px differ, on each of the four pages | `ac4.log` |
| The ceiling mask acts | marking outside the mask above 0 under the shipped mask in 6 of 6, under the ceiling mask in 0 of 6 | `ac4.log` |
| A loose mask is seen to damage an outline | 164 px of other ink entering; 1 blob of 151 px of outline lost | `ac4.log`; crop `ac4-b05-loose` |

**One change to the plan before the freeze** (the story's Notes, A-1):
the setting the Contract named for switching off MT-188's clause made
the clause take nothing, so a stand-in replaced it (`clause.log`: 165
mask px from the clause as shipped, 0 with the Contract's two
constants, 9,405 with the stand-in).

**How it could be wrong.** DV-1's check for forbidden paths reads the
scripts' text and cannot show what anyone opened. The first block's
check ran when six scripts existed; only the second covers all 27.
`dv2a.log` and `kit.log` are each the second of two runs, and the first
was overwritten, so M1's statement that both printed the same cannot be
checked. M2's report says AC-3 ran while the other repository's gates
still held the queue; no log records the queue at that moment, and AC-3
loads no model. Every control here was written and run by the agent
whose scripts it controls.

### E-2 How often (AC-1)

**The list, mechanical** (`list.log`). The mask touches 67 oversized
components on the 46 pages, 36 cut and 31 whole, in **54 holders on 21
pages**; four more components over 71 px are taken by the growth as
dashes. Those are MT-191's and planning's figures exactly. **Four more
holders** were added by a rule written at planning (the story's Notes,
PO-2): mask components, not among the 54, holding at least 6 px of ink
outside the mask that belongs to touched components which are not
oversized (448, 70, 40 and 103 px). So **58 holders**, b01 to b58.
22 of the 54 hold only whole oversized components and are the
unlabelled controls. Five of the 54 are MT-191's five balloons.

**The classes, one eye's judgement, frozen blind** (`eye.tsv`;
`join.log`; recounted by the writer from the file, `writer-recount.log`).

| | joined | not joined | not sure |
|---|---|---|---|
| The 54 | 6 (5 hand-drawn sound effect, 1 speech) | 48 (37 speech, 6 hand-drawn sound effect, 4 other, 1 with no lettering) | 0 |
| The four, apart | 0 | 4 (2 speech, 1 hand-drawn sound effect, 1 other) | 0 |

Pages with a `joined` holder: 4 (p061, p063, p066, p097).

| id | page, holder | group | class | kind | the eye's reason, word for word |
|---|---|---|---|---|---|
| b01 | p061 `239,1698 81x206` | the 54, one of the five | **`joined`** | hand-drawn sound effect | Outlined プルルルル ring-tone lettering inside a balloon. The two long lines of the プ bar run into the balloon outline at its left edge (x about 216, y 1721 to 1736) and seem to be closed off by it, so the two columns lying on the line itself are marked unsure. The ring of the プ comes within a pixel of the right outline but stays its own ink. |
| b02 | p061 `661,109 61x206` | the 54 | `not joined` | speech | Narration 医者って printed black inside a white halo over screentone, in no balloon and no caption box. The halo keeps every letter clear of the tone dots; the frame only overlaps the tone at its edges. |
| b03 | p061 `661,321 61x29` | the four | `not joined` | speech | The frame holds just the long bar 一 of that haloed narration column (て above it, 体 below), lying over screentone with no balloon or box; white halo all round the bar. |
| b04 | p061 `661,352 61x352` | the 54 | `not joined` | speech | Lower part of the narration column, 一体なんだ……？, black in a white halo and in no balloon. It runs down over screentone and then over black rooftops, where the halo round the dots and the question mark still separates them from the black. |
| b05 | p061 `1109,1251 94x284` | the 54, one of the five | **`joined`** | hand-drawn sound effect | Outlined プルルルル in a thin-lined balloon. The left end of the プ bar closes with a short upright that lies against the balloon outline from y 1270 to 1287, merged with it at the top and again at 1284-1285 where the lower line overshoots. Nothing else in the balloon touches. |
| b06 | p061 `1135,1638 91x245` | the 54, one of the five | **`joined`** | hand-drawn sound effect | Outlined プルルルル in a balloon that has screentone on its left and the panel border above and to the right. The left end of the プ bar is drawn on the balloon's left line (x 1120 to 1122, y 1671 to 1689), so bar, outline and the tone behind it are one ink. The bar's right tip stops short of the right border. |
| b07 | p063 `896,1138 188x245` | the 54 | **`joined`** | speech | Typeset narration in a ruled caption box. Only the tail of the last で (third column from the right) reaches the box's bottom rule, through three dark pixels at y 1384 that I left unsure. Every other character, 僕 under the top rule included, has white between it and the rule. |
| b08 | p066 `407,1341 154x247` | the 54 | `not joined` | speech | Typeset speech 当直のバイトでも…ビンボーなのに!! well inside its balloon; the frame's right edge grazes the outline beside the first column but no character reaches it. |
| b09 | p066 `548,114 72x219` | the 54, one of the five | **`joined`** | hand-drawn sound effect | Brush-written ちゅううう in a balloon. The long cross-stroke of ち tapers into the balloon outline at upper left (about x 525 to 531, y 151 to 157) and ends on it. The small ゅ and the three う stay inside; the first う passes a few pixels from the line of the hair without touching. |
| b10 | p066 `1054,1376 144x214` | the 54 | `not joined` | speech | Typeset question なぜみんな医者を金持ちだと思っているんだろう？ centred in a round balloon with wide margins; only the two bottom corners of the frame cut the outline. |
| b11 | p066 `1213,126 71x182` | the 54, control (b) | `not joined` | speech | お早うございまーす！ in two columns in a small oval balloon on p066; the long dash belongs to the text and nothing comes near the outline. |
| b12 | p070 `1132,250 20x25` | the four | `not joined` | hand-drawn sound effect | Three tiny hollow strokes that I read as an outlined small ッ ending a drawn-out hand-lettered cry (the long hollow bar above would be its ー), near the bottom of a balloon. Each stroke is its own closed scrap of ink with paper round it. I am not certain of the reading, only that nothing touches the outline. |
| b13 | p070 `1148,738 38x72` | the 54 | `not joined` | hand-drawn sound effect | Hand-written モゴ in a small hand-drawn balloon; the two ticks of ゴ sit two or three pixels inside the right outline and モ a little further from the left one, none touching. |
| b14 | p071 `202,814 53x153` | the 54 | `not joined` | hand-drawn sound effect | Hand-drawn キラッ laid straight over screentone inside a panel, with a thin white rim and no balloon or caption: lettering on art. |
| b15 | p075 `98,336 36x77` | the 54 | `not joined` | hand-drawn sound effect | Hand-written カチャ in a narrow balloon squeezed between another balloon and a hand; the bar of チ stops about two pixels short of the left outline, and it is the frame, not the lettering, that overlaps that outline. |
| b16 | p075 `125,275 39x85` | the 54 | `not joined` | hand-drawn sound effect | Hand-written カチャ in the upper of two stacked small balloons. The tops of the two uprights of カ come to within one pixel of the balloon's arch (about x 141 to 143, y 269) but a light pixel remains between, so I call them apart, narrowly. |
| b17 | p075 `355,1004 90x201` | the 54 | `not joined` | speech | Speech 合コンしよーぜ 合コ〜〜〜ン with a column of dots, loose in a large balloon; the frame's left edge lies outside the balloon and its corners clip the outline, the letters do not. |
| b18 | p075 `536,68 34x87` | the 54 | `not joined` | hand-drawn sound effect | Hand-written カチャ alone in an oval balloon beside a door frame; clear paper on every side of the three characters, more than in the other two カチャ balloons. |
| b19 | p078 `816,479 177x212` | the 54 | `not joined` | speech | Typeset speech もしも腕に自信ないなら執刀なんてしなきゃいいじゃないか in a balloon that runs along panel borders; も at top right and か at the bottom keep several pixels of white. |
| b20 | p081 `504,113 145x263` | the 54 | `not joined` | speech | Long typeset instruction ラシックス(利尿剤)で尿量を確保して手術記録を書いておいてくれ in a sketchy double-lined round balloon; the closing bracket is the nearest thing to the outline and still clear of it. |
| b21 | p082 `252,543 86x348` | the 54, control (b) | `not joined` | speech | Very large bold 君だ followed by a long thin dash, on open white; no outline anywhere near, the only other ink in view being hairline rules at the window's top and bottom. |
| b22 | p084 `220,238 91x173` | the 54, control (b) | `not joined` | speech | Large typeset 試さ (the next character is cut by the window) on white, with a vertical rule well to the left of 試. |
| b23 | p084 `1138,243 88x345` | the 54 | `not joined` | speech | Large typeset 僕が本物の in one column; a straight vertical rule runs a dozen or so pixels to the right of 僕 and 物 and they never meet it. |
| b24 | p084 `1138,667 86x253` | the 54, control (b) | `not joined` | speech | Large typeset 医者に under の, on the same page and beside the same vertical rule as the 僕が本物の column, the rule standing clear of 医. |
| b25 | p088 `841,66 386x157` | the 54 | `not joined` | other | Chapter title 第3話 75歳の値段 in heavy type with a white halo, over screentone and next to a black band at the left: a title on art, not in a balloon, and the halo keeps the letters off both the tone and the black. |
| b26 | p089 `482,171 70x181` | the 54, control (b) | `not joined` | speech | The greeting お早うございまーす！ in two columns in a big round balloon on p089; the text sits in the middle with a broad white margin. |
| b27 | p089 `551,1191 74x106` | the 54, control (b) | `not joined` | other | 第 of a door-plate reading 第一外科, drawn as part of the scene on a lightly toned plate: sign lettering on art, in no balloon or caption. The character is one piece of its own. |
| b28 | p089 `630,1233 60x24` | the four | `not joined` | other | The 一 of that door-plate; a plain horizontal stroke on the toned sign with only single-pixel tone specks near it. Lettering in the picture. |
| b29 | p089 `709,1195 79x102` | the 54, control (b) | `not joined` | other | 外 on the door-plate, written with a brush look; it belongs to the drawn sign, with the plate's lines above and below it and not touching. |
| b30 | p089 `791,1195 73x102` | the 54, control (b) | `not joined` | other | 科 at the right end of the door-plate, close to the plate's right border line but separate from it; again sign lettering inside the art. |
| b31 | p089 `838,1404 69x213` | the 54 | `not joined` | speech | Typeset プラズマネート・カッター 6本 in a tall balloon over a toned background; the middle dot at the bottom and プ at the top are each well inside the outline. |
| b32 | p089 `1063,133 106x154` | the 54, control (b) | `not joined` | speech | お早うございまーす！ once more, here set in three short columns in an egg-shaped balloon beside a clock tower; nothing near the outline. |
| b33 | p091 `451,789 118x242` | the 54 | `not joined` | speech | Typeset ちなみにこちらは手術の助手をつとめた白鳥先生 with dots and small しらとり furigana, in a balloon; は on the right and 生 at the bottom have clear white to the outline. |
| b34 | p091 `603,1060 157x240` | the 54 | `not joined` | speech | Typeset speech in a balloon closed by panel borders on the left and at the bottom. The tail of ず stops one pixel row above the bottom border and the left dot of 心 a few pixels from the left border: close, but apart. The furigana はいそくせん is free too. |
| b35 | p094 `215,1656 178x215` | the 54 | `not joined` | speech | Typeset そういうムダが積もり積もって国の医療財政を圧迫するんだよな…… filling a round balloon; が in the right column is nearest the outline, with white between. |
| b36 | p094 `241,290 22x64` | the 54 | `not joined` | speech | The frame holds only the column of six ellipsis dots left of 笑顔も; each dot is a separate speck, and the balloon outline merely crosses the frame's top-left corner. |
| b37 | p094 `266,290 114x245` | the 54 | `not joined` | speech | Typeset 白鳥先生って患者さんの前では笑顔もみせるんだ…… in a balloon with a tail; the outline swings through the frame's lower right corner below は without meeting it. |
| b38 | p094 `544,1438 115x243` | the 54 | `not joined` | speech | Typeset 確かに病院はちゃんと千円もうかってる…… in a balloon resting on a head of black hair; る at the bottom ends a few pixels above the outline. |
| b39 | p095 `1120,1101 83x256` | the 54, control (b) | `not joined` | speech | Large bold 違う!! in a narrow tall balloon. Its side lines and the hair below are in the window, but 違 keeps clear of the left line and the two exclamation dots end well above the bottom. |
| b40 | p097 `759,1662 55x193` | the 54, control (b) | `not joined` | hand-drawn sound effect | Hand-drawn ピーッ, a phone tone, in an angular balloon next to typeset もしもーし; ピ, the long bar and the three ッ ticks are separate strokes with paper round each. |
| b41 | p097 `893,1159 59x52` | the 54, one of the five | **`joined`** | hand-drawn sound effect | Hand-written チャ in a small drop-shaped balloon on solid black. The two bars of チ run out of the white into the black at the left edge, the second bar also into the black at the right, and the upright of ャ stands on the bottom outline. The black edge is ragged where they cross, hence the unsure pixels. |
| b42 | p098 `713,707 76x216` | the 54 | `not joined` | speech | Typeset BUNが110まで上昇しました in a balloon with a tail at lower right; the tail's line passes the frame edge beside で, which stays clear of it. |
| b43 | p104 `505,89 97x247` | the 54 | `not joined` | speech | Typeset 当直の時の事だって自分の失敗にばかりこだわって…… in a thick-lined many-sided balloon over dotted tone; the frame corners take in pieces of the outline, but て and り in the right-hand columns do not reach it. |
| b44 | p105 `156,168 137x131` | the 54, control (b) | `not joined` | speech | A single very large typeset 生 on blank white, with the top of the next character below it; no outline in the window at all. |
| b45 | p105 `162,851 127x134` | the 54, control (b) | `not joined` | speech | A single very large す on white, between a cut-off character above and か below. |
| b46 | p105 `162,994 133x123` | the 54, control (b) | `not joined` | speech | Very large か with a round dot beneath it, on white; the two pieces of か and the dot are apart from each other and from anything else. |
| b47 | p105 `166,722 129x118` | the 54, control (b) | `not joined` | speech | Very large で with its two voicing ticks, on white; the ticks are separate from the body of the letter. |
| b48 | p105 `167,445 114x125` | the 54, control (b) | `not joined` | speech | Very large た from the left-hand column of p105: three separate strokes on white. |
| b49 | p105 `170,595 65x102` | the 54, control (b) | `not joined` | speech | The left stroke of a very large い fills the frame while its right stroke lies outside it; white all round. |
| b50 | p105 `177,308 94x130` | the 54, control (b) | `not joined` | speech | Very large き in one piece on white, under the bar of the character above. |
| b51 | p105 `1027,574 119x124` | the 54, control (b) | `not joined` | speech | Very large は on white; a strip of screentone and black comes in at the window's lower right corner, well away from the letter. |
| b52 | p105 `1029,299 122x131` | the 54, control (b) | `not joined` | speech | Very large な with a small round dot to its right, on white, in the right-hand column. |
| b53 | p105 `1029,435 114x126` | the 54, control (b) | `not joined` | speech | Very large た from the right-hand column of p105, with a small dot beside it, on white. |
| b54 | p105 `1033,163 119x132` | the 54, control (b) | `not joined` | speech | Very large あ, one closed piece of ink, with a small dot to the right, on white. |
| b55 | p105 `1066,848 33x34` | the 54 | `not joined` | speech | One black dot from a column of ellipsis dots that runs down over the artwork. A white ring round the dot separates it from the black and the tone behind; the frame takes in that background on its right side. |
| b56 | p105 `1067,758 33x35` | the four | `not joined` | speech | A round black ellipsis dot still on white paper, just left of where the toned art begins; the tone stays a few pixels away from it. |
| b57 | p106 `1157,338 24x28` | the 54 | `not joined` | (none) | No lettering that I can make out: a small dark upright block, about 10 by 37 pixels, sitting in diagonal screentone, which I take for part of the picture. It merges with the tone around it. |
| b58 | p107 `665,565 69x182` | the 54 | `not joined` | speech | Typeset 起きて下さい先生!! in a spiky shout balloon over hatched art; the frame's top edge touches the outline above 起, but the characters have white on every side. |

**The markings.** The eye's shapes for the six, and for the built cases
P and H, as they stand in the frozen file. Corners are page coordinates
(P's and H's are their own):

```
S	P	letter	483,145 590,145 590,236 483,236
S	H	letter	299,612 380,612 380,694 299,694
S	b01	letter	216,1721 217,1717 232,1708 300,1696 307,1697 309,1705 311,1712 313,1716 315,1716 316,1718 317,1720 317,1722 318,1723 318,1725 319,1726 319,1740 318,1745 317,1750 316,1760 314,1775 314,1860 298,1880 296,1906 252,1906 245,1860 240,1770 216,1736
S	b01	unsure	214,1721 215,1721 215,1738 214,1738
S	b05	letter	1097,1270 1120,1262 1160,1257 1193,1255 1204,1285 1204,1345 1196,1360 1196,1430 1178,1445 1178,1517 1176,1519 1173,1521 1166,1526 1162,1531 1140,1532 1118,1500 1112,1440 1108,1345 1101,1289 1100,1288 1097,1287 1097,1286 1094,1285 1094,1284 1096,1283 1096,1272 1097,1271
S	b06	letter	1122,1668 1176,1650 1222,1640 1229,1640 1229,1646 1228,1700 1220,1790 1212,1830 1208,1850 1207,1870 1203,1882 1180,1888 1172,1884 1168,1860 1155,1856 1154,1819 1148,1790 1142,1780 1140,1700 1128,1692 1122,1690
S	b06	unsure	1120,1671 1121,1671 1121,1689 1120,1689
S	b07	letter	898,1148 1082,1148 1082,1383 898,1383
S	b07	unsure	1028,1384 1030,1384 1029,1384
S	b09	letter	531,151 540,147 559,140 560,122 562,121 566,121 567,141 594,135 625,134 625,142 616,150 616,227 556,227 556,158 527,158 525,157 525,156 526,155 527,154 528,153 530,152
S	b09	letter	565,214 590,214 590,236 565,236
S	b09	letter	549,238 608,238 608,270 580,270 580,258 549,257
S	b09	letter	571,271 610,271 610,298 571,298
S	b09	letter	573,300 604,300 604,321 598,327 573,327
S	b09	unsure	530,151 524,156 527,153
S	b41	letter	901,1159 904,1157 922,1153 929,1153 930,1158 930,1165 944,1166 944,1168 941,1169 925,1170 923,1171 923,1182 917,1182 917,1173 903,1172 903,1168 901,1164
S	b41	letter	911,1187 926,1187 926,1179 932,1179 932,1187 945,1187 945,1199 938,1199 938,1192 932,1192 932,1205 926,1205 926,1192 911,1192
S	b41	unsure	900,1159 900,1163 900,1161
S	b41	unsure	945,1167 946,1167 946,1168 945,1168
S	b41	unsure	901,1168 902,1168 902,1172 901,1172
S	b41	unsure	926,1206 930,1206 928,1206
```

Counted on the page (`join.log`; the writer's recount from the file
gives the same six triples, `writer-recount.log`):

| | b01 | b05 | b06 | b07 | b09 | b41 |
|---|---|---|---|---|---|---|
| letter, px | 3,318 | 3,648 | 3,378 | 4,606 | 2,324 | 597 |
| unsure, px | 35 | 0 | 26 | 3 | 9 | 23 |
| the join, px | 22 | 12 | 9 | 4 | 15 | 30 |
| ink components the marking has pixels of | 6 | 10 | 10 | 71 | 5 | 1 |
| the joined component | `172,1633 1069x367` | `1086,1231 117x120` | `172,1633 1069x367` | `176,1081 1064x333` | `183,0 481x763` | `177,967 1064x254` |
| joined by pixels | yes | yes | yes | yes | yes | yes |

**Control (a), the five, with MT-191's reading beside the eye's.**
MT-191's classing eye called the component in each of the five `not
sure`; MT-191's writer, after that freeze and with the cleaned page in
view, read each as lettering joined to the outline or the black with a
stroke left (its audit, E-5). This story's eye, with no cleaned page,
classed all five `joined`. The two differ in the word and agree in the
reading; neither is changed.

| | MT-191's eye | MT-191's writer, on the cleaned page | This eye |
|---|---|---|---|
| b05, p061 `1109,1251` | `not sure` | "a leftover of the letter: the long hollow top bar of プ" | `joined` |
| b06, p061 `1135,1638` | `not sure` | "the bar of プ is left as a wedge ... and the cleaner has drawn a long doubled streak" | `joined` |
| b01, p061 `239,1698` | `not sure` | "the bar of プ is left as a doubled line across the top" | `joined` |
| b09, p066 `548,114` | `not sure` | "the cross bar is left as one long line across the balloon" | `joined` |
| b41, p097 `893,1159` | `not sure` | "both bars of チ are left" | `joined` |

(The lines of `join.log` that begin `FIVE` carry M2's paraphrase of
MT-191's reading, not a quotation; the quotations here are from
MT-191's audit.)

**Control (b), the 22.** The eye classed 0 of the 22 `joined`
(`join.log`). Among them are the eleven single large printed characters
of p105, the door plate of p089 and three copies of one greeting.

**The built cases** (`kit.log`, `join.log`). H is the 本 of p084, 1,374
px, with a line of 507 px drawn against it, 3 px on both, one piece of
1,878 px. The eye's marking took 1,371 px as the letter: missed 0,
taken 0. P, the practice case, scored 0 and 0 as well, by the eye's
report after one correction.

**The truth and the stored regions** (`join.log`; read, never written).

| | b01 | b05 | b06 | b07 | b09 | b41 |
|---|---|---|---|---|---|---|
| marking px inside a truth polygon | 0 | 0 | 0 | 4,593 (region 5) | 0 | 0 |
| inside none | 3,353 | 3,648 | 3,404 | 16 | 2,333 | 620 |
| **the truth marks it** | no | no | no | **yes** | no | no |
| marking px in the raw union | 2,899 | 3,341 | 2,917 | 4,593 | 2,159 | 437 |
| **a stored region lies over it** | yes | yes | yes | yes | yes | yes |

So the truth document marks none of the five hand-drawn sound effects,
and the detector stores a region over all of them.

**What the list cannot see.**

- **Joined lettering whose component is not oversized.** The mask
  touches 9,751 ink components. Of those that are not oversized, 125
  are cut, with 2,001 px outside the mask, in 19
  holders; 8 of those holders are not among the 54, and the four with 6
  px or more were added to the list (`list.log`, "NOT SEEN BY THE
  LIST"). The other four were not looked at. 284 of the 342 mask
  components are outside the list altogether.
- **White lettering on black.** The kit told the eye that "white
  lettering is not ink, so it is not joined to anything" (the story's
  Notes, A-4). Ink is dark by definition here, so white lettering that
  runs into a white outline is not counted by anything in this story.
- **Lettering no region touches.** A balloon the mask has no pixel in
  has no holder. That is MT-189's class.
- **Lettering one grey pixel short of joined.** "Joined" is decided at
  the cleaner's ink threshold, 128. The eye named three near misses,
  "`not joined` only by one light pixel": b15 and b16 (two hand-drawn
  カチャ balloons on p075) and b34 (printed speech on p091). Measured
  on the lettering's own piece of ink, on the page (the diff review's
  `review\near3.log`; `writer-nearmiss.log` measured other pieces in the
  frame for b15 and b16, and its 163 and 166 are not these): b34's tail
  of ず becomes one piece with the border if ink is read at a grey of
  154; b16's カチ (`135,269 26x59`, 407 px) joins its outline only at 225,
  which is paper by the cleaner's own limit, through one pixel; b15's
  (`100,345 26x48`) only at 254. So b34 is a near miss by one mid-grey
  pixel, b16 by one pixel that is already paper, and b15 is not a near
  miss.
  **What today's clean leaves there**, by the writer's look at its own
  crops from M2's saved clean (`writer-near-crops.log`,
  `eye-marks.tsv`): in b16, two long thin lines down the balloon,
  longer than the strokes they start from; in b34, a sliver a few
  pixels long on the bottom border; in b15, one short grey tick.
  Nobody marked these and nothing was counted on them. The diff review
  measured b16's piece (`review\b16.log`): 365 of its 407 px are in the
  raw union, the growth does not take it because its paper ring is
  0.8327 against 0.84 (with the limit at 0.83 the piece is taken whole
  and 0 px are outside; MT-188's clause refuses it too:
  `review\r2-figs.log`), 30 px are outside the mask and 156 px are still
  ink today. It is one of the 125 cut components that are not oversized,
  above.
- **Lettering on art.** By the product brief, lettering drawn in no
  balloon or caption is left alone. The eye classed such places `not
  joined` with that reason (b14, b25, b27 to b30, and the narration of
  b02 to b04).

**How it could be wrong.** The classes and the markings are one
reader's judgement with no truth behind them. That reader was an agent
that used scripts of its own, so its `not joined` calls rest on an ink
threshold as much as on an eye; b34, one mid-grey pixel from joined,
shows how much that matters. The check on H is a straight line against printed type:
it bounds how well the eye read coordinates, not how well it tells a
brushed stroke from a brushed outline, and the kit showed H's character
without its line elsewhere. Control (b) is weak evidence: 14 of the 22
are large type on blank paper that nobody would call joined. The kind
"speech" was used by the eye for narration and large type too, as its
report says. The writer looked at 16 of the 58 on the class sheets
(b10 to b25) and at b34's close-up, read b16 differently (E-6), and
looked at none of the other 35 `not joined` places.

### E-3 What is left today (AC-2)

One clean of all 46 pages with the real inpainter on the GPU
(`ac2.log`: "selected_provider: CUDAExecutionProvider"; 342 components,
192 flat, 150 model). All six holders are on the model path.

**The rule for "drawn by the cleaner", written before any count** (the
story's Contract, C-6): "pixels of `X` with `C <= 128` where the source
is paper (grey at or over 225)", and "a holder 'has pixels drawn by the
cleaner' when the first set has an 8-connected blob of at least 6 px".
`X` is the holder and `C` the cleaned page. The Contract adds that on a
balloon standing on tone or on black this "is not a count of streaks".
By the writer's look at the crops, b06 and b09 stand on dot tone and
b41 on black and tone; b01 has tone along one side; b05 and b07 stand
on blank paper.

| | b01 | b05 | b06 | b07 | b09 | b41 |
|---|---|---|---|---|---|---|
| the letter's ink, px | 3,318 | 3,648 | 3,378 | 4,606 | 2,324 | 597 |
| of it outside the mask | 326 | 255 | 384 | 5 | 118 | 132 |
| still ink on the cleaned page, outside the mask | 326 | 255 | 384 | 5 | 118 | 132 |
| still ink, inside the mask | 248 | 91 | 528 | 5 | 269 | 135 |
| in blobs of 6 px or more | 3 (571 px) | 1 (344) | 13 (891) | 1 (10) | 1 (379) | 2 (267) |
| unsure ink, px | 35 | 0 | 26 | 3 | 9 | 23 |
| of it outside the mask | 35 | 0 | 26 | 3 | 9 | 7 |
| still ink, outside / inside | 35 / 0 | 0 / 0 | 26 / 0 | 3 / 0 | 9 / 0 | 7 / 11 |
| other ink in the holder, still ink / no longer ink | 25 / 5 | 25 / 2 | 23 / 2 | 443 / 89 | 80 / 98 | 469 / 142 |
| the "no longer ink", in blobs of 6 px or more | 0 | 0 | 0 | 2 (53 px) | 3 (81) | 1 (128) |
| drawn on paper, px; blobs of 6 px or more | 38; 3 (30 px) | 26; 2 (19) | 339; 12 (315) | 6; 0 | 143; 4 (123) | 68; 2 (47) |
| the same where the source is grey, 129 to 224 | 30 | 30 | 134 | 37 | 49 | 31 |
| dark, not source ink, over 2 px from any source ink; blobs | 6; 0 | 8; 0 | 147; 6 (131) | 0; 0 | 66; 3 (62) | 3; 0 |
| the holder's mark by the plain rule | 0 + 339 | 0 + 172 | 0 + 1,015 | 264 + 223 | 0 + 530 | 0 + 701 |
| MT-191's figure | 339 | 172 | 1,015 | 264 + 223 | 530 | 701 |
| the mark's px on the letter / unsure / other source ink / no source ink | 248 / 0 / 25 / 66 | 91 / 0 / 25 / 56 | 522 / 0 / 23 / 470 | 5 / 0 / 439 / 43 | 264 / 0 / 80 / 186 | 135 / 11 / 463 / 92 |
| colour, px over 8 / over 64 levels from paper | 662 / 408 | 331 / 211 | 2,060 / 1,304 | 707 / 573 | 1,485 / 779 | 1,484 / 841 |

(All `ac2.log`.)

What the rows say:

- **Everything of the letter that is outside the mask is still there**,
  as it must be: nothing outside the mask is erased. That is 1,220 px
  of letter over the six (the writer's addition).
- **And as much again is left inside the mask**, more than outside it
  in three of the six (b06, b09, b41). 1,276 px of letter are still ink inside the mask (the writer's
  addition): the model, asked to fill a hole with a stroke running into
  it, draws the stroke on across the hole. That is the two lines across
  b01 and b05 and the streak in b06, by the writer's look.
- **Every mark equals MT-191's figure exactly**, so no difference needs
  a reason. What the marks are made of differs a great deal: b07's 487
  px are 439 px of the caption's own border and 5 px of letter; b41's
  701 px are 463 px of black background and 146 of letter and unsure;
  b06's 1,015 px are 522 of letter and 470 on no source ink at all.
  The mark is not a measure of letter left.
- **"Other ink no longer ink" is where an outline is lost today**: 81
  px in three blobs in b09 and 128 px in one blob in b41. The count
  also takes in ink the cleaner rightly erased; the writer's look at
  the crops says that in these two it is the balloon's own line.

**The controls** (`ac2.log`).

- (a) p084 `1146,420 81x73` given as its own marking: 6 of 1,374 ink
  pixels outside the mask, MT-191's figure.
- (b) p105 `165,177 118x113`, a whole character filled flat: 0 of 3,833
  px still ink and 0 drawn. With the source written back over the
  holder the same script reports 3,833. Beside it, not a gate, p095
  `1126,1140 77x43`, on the model path: 0 and 0.
- (c) p061 `1109,1251 94x284` (b05): of the mark's 172 px, 91 are on
  the letter, 0 on unsure, 25 on other source ink and 56 on no source
  ink. MT-191 gave 119 px as the letter's bar and 53 as outline, split
  by row band. The two splits cut the same 172 px differently: MT-191
  by which rows a pixel lies in, this one by what the pixel was on the
  original and whether the eye marked it. *Not measured:* how many of
  the 56 px on no source ink lie in the bar's rows; if most do, the two
  agree.

**How it could be wrong.** One clean; the second run of the same script
differs from the first in 1 px of 1 level on p061 and in no row.
"Letter" is the eye's marking. "Drawn" counts pixels, not what a reader
sees: on tone it counts tone laid back. The split of "other ink" into
outline that belongs and lettering rightly erased is by the writer's
eye on a crop.

### E-4 What leaves it (AC-3)

Masks only, no model, every mask through production's `erase_mask`
called and not copied (`ac3.log`; the cut pixels are listed in
`cut-b01.txt` to `cut-b41.txt`).

**The marking against the shipped mask.**

| | b01 | b05 | b06 | b07 | b09 | b41 |
|---|---|---|---|---|---|---|
| letter: in the raw union / in the mask / outside the mask | 2,899 / 2,992 / 326 | 3,341 / 3,393 / 255 | 2,917 / 2,994 / 384 | 4,593 / 4,601 / 5 | 2,159 / 2,206 / 118 | 422 / 465 / 132 |
| unsure: the same | 0 / 0 / 35 | 0 / 0 / 0 | 0 / 0 / 26 | 0 / 0 / 3 | 0 / 0 / 9 | 15 / 16 / 7 |

**The joined component as it stands**, with the size limit lifted for
its one box in the script's own process (MT-191's method).

| | Joined component | Of it, the marking | Refused by | Taken whole: mask px added; ink outside the marking entering |
|---|---|---|---|---|
| b05 | `1086,1231 117x120`, 1,331 px | 1,168 | the size test of `_glyphs_touched`; the paper ring does not refuse it | 1,383; **164** |
| b01 | `172,1633 1069x367`, 95,032 px | 2,146 | the size test and the paper ring | 165,209; 94,346 (ring off) |
| b06 | the same component | 1,820 | the same | 165,209; 94,297 (ring off) |
| b07 | `176,1081 1064x333`, 90,739 px | 92 | the size test and the paper ring | 128,749; 90,374 (ring off) |
| b09 | `183,0 481x763`, 36,964 px | 1,438 | the size test and the paper ring | 74,515; 35,797 (ring off) |
| b41 | `177,967 1064x254`, 152,114 px | 620 | the size test and the paper ring | 212,133; 152,549 (ring off) |

For the five page-sized components the ring has to be switched off as
well, and it is switched off for the whole page, so those figures take
in other components that then pass. They say "tens of thousands of
pixels", and no more exactly than that.

**The cut.** In a copy of the page held in memory the pixels of the
join were set to white and the mask made again.

| | Join set to paper | Pieces the marking falls into | The piece with ink outside the mask | Marking outside the mask, before and after the cut |
|---|---|---|---|---|
| b01 | 22 px | 6 | `214,1700 106x130`, 2,146 px | 361 and 361 |
| b05 | 12 px | 10 | `1094,1260 109x91`, 1,168 px | 255 and 255 |
| b06 | 9 px | 10 | `1120,1643 109x174`, 1,820 px; `1135,1685 1x1` | 410 and 410 |
| b07 | 4 px | 71 | `1013,1364 21x21`, 92 px | 8 and 8 |
| b09 | 15 px | 5 | `524,121 97x105`, 1,438 px | 127 and 127 |
| b41 | 30 px | 2 | `900,1154 47x28`, 376 px | 139 and 139 |

Each cut is shown to act: the join is above 0 px, its pixels are
listed, and no cut-free piece holds ink outside the marking (`ac3.log`,
"the cut acts: True", six times). **In none of the six is the lettering
then wholly inside the mask.**

**What refuses the cut-free piece**, found by switching one test off at
a time on the cut page:

| | Off alone: size test of `_glyphs_touched` | Off alone: its paper ring | Both | Named |
|---|---|---|---|---|
| b01 | 361 px still outside | 361 | 0 | the size test and the paper ring |
| b05 | 0 (791 mask px added, 13 px of other ink entering) | 255 | 0 | the size test |
| b06 | 409 | 409 | 0 | the size test and the paper ring |
| b07 | 8 | 0 (45 added, 4 entering) | 0 | the paper ring |
| b09 | 0 (271 added, 9 entering) | 127 | 0 | the size test |
| b41 | 139 | 0 (298 added, 12 entering) | 0 | the paper ring |

(The "ring off" figures are again for the whole page.)

The three readings under Decided (2) apply to this table: the other
function refuses each piece too and the script names the first setting
that worked; b05's ring passes only because the cut whitened it (0.8437,
and 0.8395 with the join counted as not paper, against 0.84); and the
cut alone moved no pixel of any marking into the mask.

**The raw union and the piece.** Every piece left outside has pixels in
the raw union and in the dilated mask MT-188's clause reads (1,693 and
1,785 of b01's 2,146 px; 868 and 913 of b05's 1,168; 1,349 and 1,411 of
b06's 1,820; 76 and 84 of b07's 92; 1,292 and 1,311 of b09's 1,438; 193
and 237 of b41's 376), so both functions do ask about it. Only b06's
single stray pixel has none and is never asked about. That is why no
balloon is `the detector's region`.

**The controls.** (a) With nothing lifted and nothing cut the script's
mask equals the shipped mask on 46 of 46 pages (`dv2a.log`). (b) Above.
(c) p084 `1146,420 81x73`, joined to nothing, run through the same
routine with no pixel set to paper: refused by the size test in both
functions, 6 px outside going to 0 with the limit lifted in either
alone (`ac3.log`, "DV-2 c").

**How it could be wrong.** The join is one pixel deep by definition and
follows the eye's marking; a marking drawn one pixel differently gives
a different join and, for b05, a different verdict on the ring. The
ring shares after the cut are biased upward by the cut, which is
printed for the pieces that pass and not for those that fail. "Refused
by" is a reading of which settings admit a piece, not a trace of the
function. That no cut-free piece holds other ink follows from how the
join is defined and could not have come out otherwise; the only part of
this control that could fail is a join of 0 px. Six balloons.

### E-5 The ceiling, and the streak (AC-4)

One process per page; in each, the shipped clean twice, then one clean
with **the ceiling mask: the shipped mask together with the eye's
marking, dilated by production's own 2 px kernel** (`ac4.log`). On p061
a fourth clean with the whole joined component of b05 in the mask, the
loose mask. **Every figure in this block that says "ceiling" comes from
a mask no rule makes.**

- *Two cleans agree* (control (a)): 0 px differ on p061, p063, p066 and
  p097.
- *The ceiling mask acts* (control (b)): the marking's ink outside the
  mask goes from 361, 255, 410, 8, 127 and 139 px to 0 in all six.
- *The path:* the holder as shipped, and the one mask component of its
  zone under the ceiling mask, are on the model path in all six. No
  zone is filled flat, so the extra clean with the flat fill off was
  not needed.

The zone is the holder together with every piece of the ceiling mask
that overlaps it. The counts below are on the zone; for the letter,
unsure and drawn they equal E-3's rows, and "other ink" is larger
because the zone is.

| | b01 | b05 | b06 | b07 | b09 | b41 |
|---|---|---|---|---|---|---|
| mask px added by the marking | 862 | 794 | 1,092 | 29 | 271 | 282 |
| other ink newly in the mask | 49 | 25 | 17 | 8 | 24 | 22 |
| marking still ink, today | 609 | 346 | 938 | 13 | 396 | 285 |
| marking still ink, ceiling | 0 | 1 | 0 | 0 | 8 | 5 |
| drawn on paper, today: px; blobs | 38; 3 | 26; 2 | 339; 12 | 6; 0 | 143; 4 | 68; 2 |
| drawn on paper, ceiling: px; blobs | 0; 0 | 4; 0 | 0; 0 | 3; 0 | 130; 3 (116 px) | 19; 1 (10 px) |
| other ink no longer ink, today: px; blobs | 5; 0 | 2; 0 | 2; 0 | 89; 2 (53 px) | 98; 3 (81) | 142; 1 (128) |
| other ink no longer ink, ceiling: px; blobs | 17; 1 (8 px) | 6; 0 | 8; 1 (6) | 84; 2 (53) | 99; 3 (78) | 126; 2 (106) |
| outline lost against today's clean, blobs of 6 px or more | 1 (8 px) | 0 | 1 (6 px) | 1 (6 px) | 0 | 0 |
| **the streak** | a consequence of the cut | a consequence of the cut | a consequence of the cut | nothing drawn today | a separate fault | a separate fault |
| **clean** | yes | yes | yes | yes | no | no |
| **outline whole** | no | yes | no | no | yes | yes |

Over the six (`ac4.log`, "over all"): marking outside the shipped mask
1,300 px; marking still ink 2,587 px today and 14 px in the ceiling
clean; other ink newly in the ceiling mask 145 px.

**Where the lost and drawn blobs are** (`lost.log`, a script M2 added
that decides nothing): b01's 8 px are `213,1731 1x8` and b06's 6 px are
`1119,1673 1x6`, each wholly the join; b07's 6 px are `1055,1143 6x1`,
on the top rule and none of it the join. b09's three drawn blobs (38,
31 and 47 px) are at x 596 to 618, y 260 to 330, the lower right of the
balloon; its 8 px of marking still ink are at `524,151 7x6`, on the
outline at the join. b41's drawn blob is `902,1189 2x7`.

**The ruling A-3 changed no verdict.** "Other source ink" leaves out
every `joined` holder's marking on the page; the other reading, printed
beside it in `ac4.log`, gives the same blobs and pixels for all six.

**The loose mask** (control (c); `ac4.log`, step 8; crop
`ac4-b05-loose`). With p061 `1086,1231 117x120` taken whole: 164 px of
other ink enter the mask and 1 blob of 151 px of outline is lost
against today's clean, at `1087,1232 47x86` (`lost.log`). On the crop
the balloon's line is gone from its top left corner down the left side
(`eye-marks.tsv`). So the measure can show an outline erased, and the
"0" it prints for b05, b09 and b41 means something.

**Outside every zone**, the cleaned pixels that differ between today's
clean and the ceiling clean: 0 on p061, 385 on p063, 0 on p066, 360 on
p097 (`ac4.log`, step 9). They were counted and not looked at.

**How it could be wrong.** One clean per mask, one eye's marking. The
rule for "outline whole" compares two cleans and is blind to outline
both have lost. The rule for "clean" counts dark pixels on paper and
fires on tone and on a moved edge. A 6 px floor was fixed at planning
and three of the five failures sit on it. The ceiling adds the marking
grown by 2 px and nothing else: a rule that found the same stroke by
another route might also change the mask elsewhere, and nothing here
says what that would do.

### E-6 The writer's look (C-9)

After the freeze, and after every measurement, the writer opened the
crops listed under "Crops opened" and wrote one note for each in
`eye-marks.tsv` (41 rows; `cut -f5 | sort | uniq -d` prints nothing)
before writing any verdict. The notes are the source of every "by the
writer's look" above. Where they differ from a string:

| Where | The script | The writer's look |
|---|---|---|
| b01, ceiling | outline not whole (8 px) | cannot see a break; the line is a little thinner at the join |
| b06, ceiling | outline not whole (6 px) | a soft spot in the line, found enlarged, not at full size |
| b07, ceiling | outline not whole (6 px, on the top rule) | cannot tell the top rule from today's |
| b09, ceiling | not clean (116 px drawn; 8 px of marking left) | the lettering is gone; the "drawn" is the broken lower right outline, the same as today; the 8 px are the outline at the join |
| b09, ceiling | outline whole | the lower right outline is broken, in both cleans |
| b41, ceiling | not clean (10 px drawn) | the lettering is gone; cannot pick out the 10 px |
| b41, ceiling | outline whole | the bottom line of the balloon is missing, in both cleans |
| b16, class | `not joined` | at twice size the uprights of カ look to touch the arch (by pixels they do not: one pixel of grey 225 lies between, E-2); today's clean leaves two long lines there |
| b15, b34, class | `not joined` | cannot tell from the sheet (b15); at twelve times the tail of ず looks to reach the border (b34) |

**The writer's own recount** (`writer-recount.log`; its own code, none
of the measurer's): from the frozen file and the source pages, the
letter, unsure and join of each of the six; from M2's saved clean, the
marking still ink and its blobs; from `list.log` and `eye.tsv`, the 58,
54, 4, 22 and 5 and the classes. Every figure equals the log's. Not
recounted by the writer: anything that needs the mask (outside the
mask, drawn, the marks), all of AC-3, and the ceiling cleans, which
were not saved as pages.

**How it could be wrong.** One reader, who had read the whole story and
every result before opening a crop. The looks were made on M2's crops
and on the writer's own crops from M2's saved clean, at full size and
four times enlarged, on a screen rendering of each image.

## What would have to be true for this to be wrong

- That the eye's six markings are the lettering and nothing else. One
  reader, checked on a straight line and by the writer's look at the
  marking drawn on M2's crops, not by a second marking.
- That "joined" at an ink threshold of 128 is the right line. One
  place, b34, sits one mid-grey pixel on the other side of it. And the
  defect does not need a join: b16 shows it with none.
- That a list drawn from oversized components holds the cases. Four of
  the eight other holders with cut ink were not looked at, and 284 mask
  components are outside the list.
- That one clean stands for the cleaner. Two cleans in one process
  agree to the pixel; two processes differ by 1 px of 1 level.
- That the 6 px floor and the "against today's clean" comparison read
  the ceiling fairly. The writer's look says they read it harshly in
  three balloons and kindly in two.
- That a ceiling says something about a rule. It says what the
  inpainter does with an exact stroke. It says nothing about whether a
  rule can find one.
- That 46 pages of one series stand for the pages you care about.
  Three of the five hand-drawn cases are one sound effect on one page.

## What was not checked

- No benchmark page, crop, project or truth file, in any copy.
- Whether a rule can find the stroke. No candidate was stated.
- Why the detector's regions stop short of the stroke's far end.
- Why two long lines are drawn in b16's balloon below the 30 px left
  outside the mask, and whether they go when those 30 px are in the mask
  (no clean was made for b16), and how many of the other 124 cut components that
  are not oversized show the same; what is left in the other 51 `not joined` places.
- Why the balloon's own line is erased at the lower right of b09 and
  the bottom of b41 today.
- The four holders with under 6 px of cut ink from components that are
  not oversized, and the 284 mask components outside the list.
- White lettering, and lettering no region touches.
- A second marking of any balloon, or a second eye.
- What the eye's five scratch scripts did; they were not kept.
- The pixels that differ outside every zone on p063 and p097 (385 and
  360 px) were counted and not looked at.
- The split of b05's mark against MT-191's by row band.
- Anything about how the sound effects would be read, translated or
  set.
- The writer looked at 16 of the 58 on the class sheets, at the three
  near misses on its own crops, and at the six `joined` on M2's crops:
  23 of the 58 in all (b15 and b16 are counted once). It did not look
  at the other 35.
- No time was measured for the clean alone.
- The writer's scripts were not timed and were read by nobody else.

### Crops opened

By the writer, after the freeze, all under `D:\bench\review\mt192\`:

- the six `joined` holders, M2's crops of AC-4 (`crops\ac4-<id>-source`,
  `-marking`, `-shipped`, `-ceiling`, each at full size and four times
  enlarged), opened as the writer's own side-by-side copies of them,
  pixel for pixel: `writer\b01-1x.png`, `b01-4x-source-marking.png`,
  `b01-4x-shipped-ceiling.png`, and the same three for b05, b06, b09
  and b41; for b07 `writer\b07-1x.png` and, directly,
  `crops\ac4-b07-marking-4x.png`, `ac4-b07-shipped-4x.png` and
  `ac4-b07-ceiling-4x.png`. `b05-1x.png` holds the loose clean too;
- `crops\ac4-b05-loose-4x.png`;
- `eye\overlay\H-4x.png`;
- class sheets `eye\sheets\class-04.png`, `class-05.png`,
  `class-06.png` and `class-07.png`, which hold b10 to b25;
- two of the eye's close-ups, `eye\overlay\b34-12x-715-1270-45x40.png`
  and `b16-12x-128-255-40x35.png`;
- the writer's own crops of the three near misses, source beside
  today's clean: `writer\near-b15-source-shipped-4x.png`, `near-b16-`
  and `near-b34-`;
- the three finished sheets for the user.

There was no `not sure` holder and no `joined` call among the 22, so
the crops the Contract lists for those do not exist. The five balloons
are among the six. The writer did not open M2's `ac2-*` crops, the
`crops\` or `grid\` of the kit, the other ten class sheets, or any
overlay but the three named.

**The user's sheets:** `D:\bench\review\mt192\sheet-for-user-1.png`
(the three balloons of p061), `sheet-for-user-2.png` (p063, p066 and
p097) and `sheet-for-user-3.png` (p075, the balloon the reader classed
as not joined in which lines are left). One row per balloon, each
picture enlarged three times (b41 six, sheet 3 four), with captions in
plain words: the
original page, what the reader marked as the letter, as cleaned today,
and, on sheets 1 and 2, cleaned with the hand-marked letter erased too.
Made by `writer\user_sheets.py` from M2's crops and saved clean
(`writer-user-sheets.log`).

## Contract claims that did not hold

1. **"Five balloons on three pages" (`## Context`).** Six holders on
   four pages by the frozen classes. The sixth is the caption of p063,
   which the Context set aside as "not the same thing"; by pixels it is
   the same kind of join, with 10 px left where the others have 267 to
   891.
2. **"`draw.py` ... the eye's only instrument" (C-4).** The eye wrote
   and ran five scripts of its own.
3. **Planning expected the size test to be what is left after the cut**
   (C-7 step 7). It is the only obstacle named for two of six; the
   paper ring is named for the other four, and for two of those size
   plays no part.
4. **The setting for MT-188's clause (C-7 step 5).** It made the clause
   take nothing; replaced before the freeze (A-1).
5. **"Record `run-status.sh --all` showing nothing running or queued"
   before each GPU run (C-1).** The first AC-2 run started with
   another repository's gates holding the queue; it was run again.
6. **"About 9 minutes of machine time" (C-1).** 1,131 s, about 19
   minutes.
7. **The crops the writer was to open for `not sure` holders and for
   `joined` calls among the 22 (C-9).** There are none of either.
8. **`join.log`'s lines for the five were to carry MT-191's reading
   (C-5).** They carry M2's paraphrase; the audit quotes MT-191.

Planning's figures that were measured again all held: 67, 36, 31, 54,
21 pages, 22, 4, 58; 9,751, 125, 2,001, 19, 8 and 284; no pixel of the
five holders' markings in a truth polygon; H's 1,374, 507, 3 and 1,878.
Planning's own dry marking of b05 gave 277 px outside the mask, a join
of 10 px, 142 px entering when taken whole and 838 mask px added; the
eye's gives 255, 12, 164 and 794.

### Mismatches the writer found between a report and a log

- The eye's report says it wrote "four scratch scripts" and names five.
- M1's report says the first runs of `dv2a.log` and `kit.log` printed
  the same as the second; the first logs were overwritten.
- M2's report says AC-3 ran while the other repository's gates held
  the queue; `run-status.log` has no entry for that moment.
- The story's `**Resolved:**` line for the eye, and the eye's report,
  give no resolved model for the eye.
- No figure in M1's or M2's report differs from the log it cites, in
  those the writer checked: every figure quoted in this audit.

## Spike code

All of it is in `D:\bench\review\mt192\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. The directory is kept until a story built from this audit,
or your decline, closes the question.

- **`common.py`, `m2.py`.** The loader, the wrappers on
  `_glyphs_touched` and `_own_glyphs_taken`, the object that lifts the
  size limit for named boxes, the stand-in for MT-188's paper test, the
  sentinel session, the marking, the join, the cut, the counts.
- **`list.py`, `count.py`, `inert.py`, `xcheck.py`, `clause.py`,
  `llm.py`, `dv1.sh`, `t.sh`.** The list and the checks before the
  freeze.
- **`kit.py`, `kitcheck.py`, and in `eye\`: `draw.py`, `score.py`,
  `freeze.sh`.** The eye's kit.
- **`join.py`, `ac2.py`, `ac3.py`, `ac4.py`, `ac4.sh`, `ac4_total.py`,
  `lost.py`, `contact.py`.** The measurements after the freeze.
- **`plan\`.** Planning's three scripts, logs and dry marking.
- **`amend1.sh`.** The orchestrator's, which wrote A-1 to A-4 into the
  story. Not the measurer's.
- **The writer's, in `writer\`:** `recount.py`, `nearmiss.py`,
  `near_crops.py`, `pairs.py`, `marks.py`, `table.py`,
  `user_sheets.py`. None loads the model.
- **Not kept:** the eye's five scratch scripts.

What a later story may take: the method of E-4 (set the join to paper
on a copy of the page, call production's `erase_mask`, and switch one
test off at a time to see which still refuses the piece); the ceiling
as a yardstick, and the loose mask as the control that the yardstick
can show damage; the kit's way of marking with polygons that need be
exact only where they cross ink; and the list of 58 as a set of
negatives.

What it must re-derive and must not take: every count; the eye's
classes and markings as a test oracle; the 6 px floor and the rule for
"outline whole", which should also compare with the original page; any
number for a rule, since none was measured; and its tests, written
first.

## Stories filed

None. FU-1, FU-2 and FU-3 under "Decided" are proposals; each is yours
to accept, and none is filed without you.
