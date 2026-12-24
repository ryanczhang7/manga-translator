# Why scan dirt in the ring keeps a balloon on the inpainting model, and what a rule for it would buy - MT-190

Spike MT-190 (EPIC-13). Written on 2026-12-23 by a `lead-po` dispatch
(planned `fable`, resolved Fable 5.2, `claude-fable-5-2`, no override seen)
from the output of one measuring dispatch (`feature-developer`, planned
`opus`, resolved Opus 5.6, `claude-opus-5-6`, no override). The measurer's
whole hand-back is kept as `D:/bench/review/mt190/measuring-report.md`, with
the log of each run in `D:/bench/review/mt190/out/`. Every log named below
is in that directory.

The writer recounted the totals, the class table, the marks table and both
candidates' results from the logs and the saved JSON
(`audit-checks.log`), looked at the crops named under "Crops opened", and
added four things of its own, each without the model and each labelled
where it is used: the count with MT-188's clause off
(`count-clause-off.log`), the pale-mark measure C-6a (`pale.log`), the map
from remnant regions to components (`regions.log`), and the eye's
judgements (`eye.tsv`).

**Names.** A component is named by page and box, `x,y wxh`, as every log
names it. `t` is a truth region's index on its page. "The six" are the
calibration pages p062, p063, p081, p084, p101 and p104; "the forty" are
the other development pages. "Planned rule" is C-5 as the story's Contract
first states it (`rule-as-planned.py.txt`); "frozen rule" is `rule.py` at
its freeze, sha256
`8ee7899a479833dc4ba408a36ce264aa1968924f91a96efee52da63501637dfe`
(`freeze.txt`, `rule-frozen.py.txt`).

**Read this first: the headline figure exists in two versions, and the
measurer had seen the answer key.** Under the frozen rule, 0 of 73 `dirt`
components has a mark. Under the planned rule, 1 of 61 has. The difference
is one component, p084 `1039,582 91x255`, which a change made at
calibration moved from `dirt` to `tone`. The measurer had read the
Contract's list of regions with a remnant, which names p084 `t0`, before
making that change, and reports not having connected the two at the time.
Both figures are given wherever the choice matters. E-3 has how the change
came about.

## Scope

- **What:** the erase-mask components `clean_page` sends to the inpainting
  model on the 46 development pages, what is in the 4 px ring that sends
  each there, which of them the model leaves a mark in, and what two
  candidate rules for "dirt in the ring" would change.
- **On what:** `D:\bench\blackjack-v1-ep02-03-mt190\`, a byte-for-byte copy
  of the 46 pages, cleaned without translation by `mangatl-run
  --no-translate` (`run-dev.log`: 46 pages written, 0 pages not cleaned),
  with the truth document the user confirmed on 2026-11-30, sha256
  `de46544a7a09cf57e1f86b9270fe27d9ebfcc2ec63057316ba4eaebe64baa1ae`, the
  same before and after (`dv1-before.log`, `dv1-after.log`).
- **At which commit:** `HEAD` `dc398e6`, which differs from `origin/main`
  `31605b5` in this story's file and one line of EPIC-13 only; `git diff
  --quiet origin/main HEAD -- src packaging tests` exits 0 before and
  after. `31605b5` is after MT-188's merge, so MT-188's clause is in the
  cleaner measured.
- **No file of the benchmark chapter was opened in any copy**, by the
  measurer (its report, "Departures", 6) or by the writer. Nothing under
  `D:\bench\all-jp\`, `all-en\` or `dl\`, no `blackjack-v1-ep01*` path, and
  no live-run log or crop was read, listed or passed to a command. The
  measurer read MT-186's `candidate.py` whole, as the Contract allows for
  scripts; its text names four benchmark pages, and nothing was run or
  taken from it.
- **No paid call was made.** The bench report's line reads `S5 chapter cost
  ... no priced calls` and `SELECT COUNT(*) FROM llm_call` on the copy's
  project gives 0 (`bench-dev.txt`, `dv1-after.log`; the writer's own
  query, `audit-checks.log`, also gives 0).
- **Nothing in the repository changed** but this document and the story
  file. No source, test, constant, packaged model or truth document.
- **Out of scope:** building anything; MT-188's class; remnants on art or
  tone; the inpainter itself; the detector; the benchmark chapter.

## Decided

### (1) What keeps model-path components off the flat fill (AC-5 (1); rests on E-2, E-3)

150 of 342 components are on the model path. By the frozen rule's reading
of the ring:

| What is in the ring | Components | Of them, no ink in the ring |
|---|---|---|
| specks of scan dirt and nothing else (`dirt`) | 73 | 73 |
| an outline, a frame, or dense tone or art that reads as a line (`outline or frame`) | 64 | 5 |
| the component's own cut glyphs | 7 | 4 |
| tone | 5 | 3 |
| text no mask reaches | 1 | 0 |
| `not classified`, `uneven paper` | 0 | 0 |

**Scan dirt is the largest single reason, and it is real.** 73 components,
just under half of the model path, are there because of 1 to 5 grey specks
in the ring: 114 specks, 170 ring pixels in all out of 213,807, a median of
2 ring pixels a component (`classify.log`, `audit-checks.log`). The eye
agrees on 20 of the 20 sampled and on 72 of all 73 (E-3). Under the planned
rule the class is 61, with 11 more in `not classified` (`diag.log`, 1).

Two components of `outline or frame` are misfiled by the eye's reading: the
"line" the rule found in p084 `1138,243 88x345` and p095 `1120,1101 83x256`
is the balloon's own lettering, one glyph larger than 71 px. Read that way
the table's second and third rows are 62 and 9.

### (2) Whether a rule exists that takes "dirt" to the flat fill and paints over no outline, frame or tone (AC-5 (2); rests on E-4, E-5)

`not derivable on this set`

The frozen rule's `dirt` class has no mark: 0 of 73 (`marks.log`). So the
development set cannot show a rule for dirt removing anything the mark rule
counts, and a trade of marks removed against lines painted over has nothing
on one side. That is the Contract's own condition for this string (C-8).

What the set does show, so that the string is not read as "nothing was
learned":

- **K-2**, "the ring without its specks", fills all 73 `dirt` components
  flat. It removes 0 marks and gains 0. Its listing shows 0 components of
  a hazard class, which is true by construction. The eye, over all 73,
  counts **1** whose ring holds tone (p084 `1069,982 27x26`: the one ring
  mark is an outlying grain of a faded sprayed tone), 0 with an outline,
  0 with a frame, 0 with lettering, and none doubtful. One pixel of that
  grain lies inside the mask, and the shipped page already has it at grey
  251 (`audit-checks.log`).
- **K-1** (MT-186's CR-1) fills 6 components: 3 `outline or frame`, 1
  `tone`, 1 `text no mask reaches` and 1 `dirt`. It removes 0 marks and
  gains 0, and paints over 0 pixels of any line.
- So the stricter of C-8's readings, that neither candidate has a count of
  0, is also met: 4 for K-1 by the frozen classes, 1 for K-2 by the eye.
  The writer chose the string above because its condition comes first: with
  no mark in the `dirt` class there is nothing to set against what a
  candidate paints over, whatever its count. **The string depends on the
  calibration change.** Under the planned rule the `dirt` class has a mark
  (1 of 61), this condition is not met, and the string would be `no
  candidate passes the non-text control`: K-1's count is 4 by the frozen
  classes, and K-2 on the planned rule's `dirt` class would fill p084
  `1041,243`, `1039,500` and `1039,582`, which the frozen rule classes
  `tone` (`diag.log`, 1; derived, no clean was run). K-2's count of 1 under
  the frozen rule is one judgement of one crop. Under either string no
  candidate passes.
- **Under the planned rule** the `dirt` class has 1 mark in 61, in p084
  `1039,582 91x255`. That balloon's ring holds the outer grains of a
  sprayed tone (the eye agrees with the frozen rule here), so a rule that
  fills it is a rule that fills a balloon with tone in its ring. *Not
  measured:* no clean was run with the planned rule as the candidate.
- DV-5's control fired for K-1 (42 components, 107,958 line pixels listed
  as painted over at the loose setting). For K-2 the loose setting names
  20 `outline or frame` components and can never show a painted-over
  pixel, because it only admits marks that do not touch the mask (E-5).

### (3) Whether building it is recommended (AC-5 (3); rests on E-4, E-5, E-6)

**Not recommended as a fix for marks. Not recommended now for its other
benefits either; one cheap measurement could change that, and it is Q-1.**

What K-2 would buy, every benefit measured:

- **Marks removed: 0** (frozen rule; `cand-K2.log`). H-6 regions with a
  remnant stay at 20, the same 20.
- **Model calls: 151 to 77** over the 46 pages, 74 fewer (`cand-K2.log`).
  **No time saving was measured.** The three runs with the real inpainter
  took 93.6 s (shipped), 93.4 s (K-1, 145 calls) and 103.1 s (K-2, 77
  calls) of wall time (`times.log`), but each script also counts,
  classifies and compares, K-2's reads a 76 px window per component where
  the others read 4, and no run timed the clean alone. Those three figures
  cannot say whether fewer calls is faster.
- **Pale leftovers removed** (C-6a, the writer's addition, E-4): on the
  shipped page 27 of the 73 have at least one pixel more than 8 grey levels
  below paper (153 px in all), 8 have a blob of 6 px or more of them, and 1
  has a blob more than 32 levels below (p063 `825,1452 104x153`, 8 px,
  darkest 165). The darkest single pixel is 124, in p083 `269,428 143x243`.
  A flat fill writes none of these. They are faint: the ten largest are on
  the user's sheet, and the writer could find most of them only in the 6x
  enlargement. C-6a reads grey and understates colour. By the largest
  difference over the three channels (`diag.log`, 4) 28 of the 73 have a
  pixel more than 8 levels from the fill, 199 px, and the largest single
  change K-2 would make is 195 levels, in p099 `1081,110 70x246`: the
  shipped page has a green pixel (111, 175, 60) and a few yellow ones
  there, on white paper, the
  green one where a stroke of the erased lettering stood (`cand-K2.json`, `max_change`;
  `D:/bench/review/mt190/review/p099.log`, the diff review's). That
  component is third by the channel measure and is not on the user's sheet,
  which ranks by grey.
- **The same output every run in those 73.** *Inferred:* a flat fill is a
  median and does not vary; the model's output varied by 3 px against the
  stored pages on this run (`count-real.log`).

What it risks and costs:

- **One of 73 with tone in the ring by the eye**, on a calibration page,
  with nothing visibly lost there (the user's sheet 1, first row). On the
  forty unseen pages the eye found none in 62.
- **A rule with seven numbers of its own, five of them never tested
  against a second case.** The tone numbers (12, 12, 16.0) had no evidence
  at calibration, and `GRAIN_RADIUS` 24 and `GRAIN_MIN_NEIGHBOURS` 6 were
  set on three components of one page.
- **`_fill_if_flat` would read 76 px beyond a component** where it reads 4
  today, and would classify marks, in the function every erase passes
  through.
- **The hazard the story was filed to price was not found, and could not be
  ruled out.** No dirt component's ring held an outline or a frame. But
  nothing shows the set holds a hairline of 4 px or under standing 3 px or
  more from ink, which is the shape that would defeat the rule, and K-2's
  own loose control cannot show a painted-over pixel.
- **It was calibrated by someone who had seen which regions have
  remnants**, and one calibration change decides the headline.

Set against each other: no mark removed, faint smudges removed in 8
balloons of 342, and half the model calls with no measured time behind
them, for a new classifier inside the erase path. The marks the user named
are somewhere else (E-6), and that is where the next story should go.

### Prediction

**Prediction.** K-2 would change **none** of the balloons the user named on
2026-12-08, and K-1 would change none either. This prediction was written
without opening a benchmark page, from two things only: MT-186's audit and
this spike's development figures. MT-186's audit says the mask components
over p012 `t3`, p016 `t0` and p018 `t7` are on the model path "on 9, 2 and
2 ink pixels" of ring, "the edge of the ruby, which the mask cuts through"
and "the foot of 験". A ring mark with ink is never a `speck` under either
version of C-5's rule, so none of the three would be classed `dirt`, and
K-2 fills only `dirt`. MT-186's audit predicted that CR-1, which is K-1,
changes none of the four, on paper spreads of 13, 28 and 29 against a
limit of 8. p020's lettering is outside every mask, and no rule in
`_fill_if_flat` reaches it. The development set agrees in kind: none of
the nine text regions with a remnant lies in a `dirt` component
(`regions.log`). Whether MT-188's clause, which was aimed at those three
balloons, clears them is not something this spike measured.

### Follow-ups proposed (AC-6)

None is filed by this story. Each is the user's to accept.

- **FU-1 - A balloon's own lettering larger than 71 px can be left partly
  outside the mask and leave a mark.**
  *Files it would write:* `src/mangatl/clean/mask.py`,
  `tests/core/test_clean_mask.py`.
  *Evidence:* p084 `1138,243 88x345` holds 75 of the 132 px of p084 `t0`'s remnant
  (`regions.log`, `marks.log`). The frozen rule's only `line` there is one
  glyph of the balloon's own text, 81 x 74 px, touching the mask
  (`diag.log`, 2); the eye sees no outline in the ring
  (`crops/K1loose-p084-1138-243.png`; the user's sheet 1, second row). p095
  `1120,1101 83x256` has a glyph of the same kind, 79 x 53 px, and no mark.
  *Measured by the diff review (`D:/bench/review/mt190/review/p099.log`):*
  in p084 6 of that glyph's 1,374 ink pixels lie outside the mask, at the
  tip of one stroke, and 67 of the component's 85 ink pixels on the cleaned
  page are on that glyph; in p095 none of the glyph's 2,107 ink pixels lies
  outside the mask. One of the two oversized glyphs is cut, by 6 px, and it
  is the one with the mark.
  *Inferred, not measured:* that the mask stops at the glyph because
  `GLYPH_MAX_SIDE_PX` (71) refuses it. The limit keeps art out (MT-152), so
  the story would have to measure what raising or conditioning it does to
  MT-152's negatives before it states a criterion. Two components on 46
  pages is the whole evidence.
- **FU-2 - Time the clean with and without the model calls K-2 saves.**
  *Files it would write:* one short audit under `docs/wiki/audits/`; no
  source.
  *Evidence:* K-2 takes the calls from 151 to 77 on the 46 pages
  (`cand-K2.log`) and nobody timed the clean alone (`times.log`). It is
  Q-1's option (b), and the only thing that could turn recommendation (3)
  around.
- **FU-3 - A balloon at the edge of a sprayed tone: p084 `1039,582
  91x255`.**
  *Files it would write:* `src/mangatl/clean/inpaint.py`,
  `tests/core/test_clean_inpaint.py`.
  *Evidence:* 57 px of p084 `t0`'s remnant, in a balloon that is paper
  except for tone grains at one edge of its ring (`marks.log`,
  `crops/extra-p084-1039-582.png`; the user's sheet 1, fourth row). It is
  one component, and it is the one the calibration change turned on. **The
  writer does not recommend filing it**: one case, found with the answer in
  view, is not a basis for a rule.

### Questions for the user

- **Q-1 - K-2 removes no mark, but it halves the model calls on these
  pages and removes faint smudges in 8 balloons. Is that worth anything to
  you?**
  (a) **Recommended:** no. Close the question; the story closes with no
  rule built.
  (b) Find out first: accept FU-2, a short timing of the clean with and
  without those calls, and decide on its figure.
  (c) Build K-2 for the calls and the smudges, knowing the risks listed
  under (3).
- **Q-2 - File FU-1 (large lettering left partly outside the mask)?**
  (a) **Recommended:** file it as a small spike, after whatever is already
  ahead of it in EPIC-13. It is the only remnant this audit traced to a
  cause that can be named and bounded.
  (b) Do not file it: two components on 46 pages.
  (c) File it as a feature now. Not advised: nobody has measured what the
  71 px limit protects when it moves.
- **Q-3 - The headline has two versions (0 of 73, or 1 of 61), because the
  rule was adjusted by someone who had seen which regions have remnants.
  Is reporting both enough?**
  (a) **Recommended:** yes. Neither version changes verdict (3) or the
  prediction. Verdict (2)'s string does change: `not derivable on this set`
  under the frozen rule, `no candidate passes the non-text control` under
  the planned one. Under both, no candidate passes.
  (b) Re-run the classification with a rule frozen by someone who has not
  seen the list. It costs one more sitting and cannot now be done blind on
  these six pages.

## Evidence

### E-1 The inputs, the order and the controls (AC-7; DV-1 to DV-5)

The measuring ran once, in the Contract's order, on 2026-12-23 between
21:48:30 and 22:07:44: 945 s of machine time in 26 timed commands, 19 min
14 s of wall time, against a budget of 45 minutes and 4 hours (`times.log`;
the sum is recounted in `audit-checks.log`). Before each run on the GPU,
`run-status.sh --all` showed nothing running or queued
(`run-status-*.log`). `selected_provider` printed `CUDAExecutionProvider`
in every run with the real inpainter.

| Control | What it had to show | What the log shows |
|---|---|---|
| DV-1 | one tree, 46 pages byte-equal, truth unchanged, nothing spent | `dv1-before.log`, `dv1-after.log`: the same `HEAD` and a clean tree both times; 46 of 46 pages equal by `cmp`; both truth hashes `de46544a...`; `no priced calls`; 0 `llm_call` rows; no script names a benchmark path |
| DV-2 | the verdict is production's and can say "model" | `count-real.log`: 342 compared, 0 disagreements, 0 partial, 151 calls sentinel and real. `count-off.log`: flat fill off gives flat 0, model 342. 3 px unlike the stored pages (p061, p080, p102, one each), 0 outside the mask |
| DV-3 | six built pages land in six classes, the outline goes to `dirt` with the size test off, and the freeze held | `synth.log`: each page in its class, `dirt` only `S-dirt`; defect: `S-outline` classed `dirt`. `freeze.txt` 21:59:59; `classify.log` opens with the same sha256 and was written at 22:00:17; `rule-sha-end.txt` the same; `synth-after.log` byte-equal to `synth.log` |
| DV-4 | the mark rule sees an erase put back | `marks.log`: p062 `t0` with the erase put back, 21 blobs, 4,103 px; untouched, 0 |
| DV-5 | the harness is production plus one clause; a loose setting lists an outline | `cand-no.log`: 46 of 46 pages byte-identical, 151 calls. `cand-K1loose.log`: 150 filled, 70 hazards, 42 with line pixels inside the mask, 107,958 px. `cand-K2loose.log`: 97 filled, 24 hazards, 0 px inside the mask |

**How it could be wrong.** DV-1's check that no script names a benchmark
path reads the scripts' text and cannot show what a person opened; the
statement in Scope rests on the two dispatches' own accounts. The writer
re-ran the tree checks, both truth hashes, the `rule.py` hash and the
`llm_call` query after its own work and got the same answers, with the
story file as the one modified path. The writer's scripts were added to
the scratch directory after `dv1-after.log`; the same `grep` over all 27
scripts prints nothing (`audit-checks.log`, last lines).

### E-2 The count (AC-1)

| | Components | Flat | Model path | No ink in ring | Ink in ring | Empty ring | Session calls | Log |
|---|---|---|---|---|---|---|---|---|
| MT-188's planning, before its clause | 342 | 183 | 159 | 89 | 70 | - | 160 | MT-188, as the story's Context quotes it |
| This run, the cleaner as MT-188 left it | 342 | 192 | 150 | 85 | 65 | 0 | 151 (and 151 with the real inpainter) | `count.log`, `count-real.log` |
| This run, MT-188's clause switched off in the process | 342 | 183 | 159 | 89 | 70 | 0 | 160 | `count-clause-off.log` (the writer's, no model) |
| Planning's expectation (story, C-11) | 342 | 192 | 150 | 85 | - | 0 | 151 | story Contract; planning kept no log |

- **342 against 342:** the same. The erase masks have as many components
  on this run's fresh detection as on MT-186's stored regions.
- **150 against 159:** nine components fewer, and **the reason is MT-188's
  clause and nothing else**: with `OWN_GLYPH_MAX_SPREAD = -1`, the switch
  `mask.py` documents, the same script on the same copy gives MT-188's
  183, 159, 89 and 160 exactly.
- **85 against 89:** four fewer. By the totals, four of the nine components
  the clause takes had no ink in the ring and five had (70 to 65).
- **Planning's 342, 150, 85 and 151** are met exactly.
- 45 of the 46 pages have a model-path component. The session-call count is
  151 for 150 components because one component takes two windows.

**Control.** The verdict is `clean_page` itself with a sentinel session,
and it agrees with `_fill_if_flat` on all 342 components of all 46 pages
(DV-2).

**How it could be wrong.** "Four without ink and five with" is the
difference of two totals, not a list of the nine components: the masks
differ between the two runs, so labels do not carry across. Planning's row
is quoted from the story and has no log of its own. The writer recounted
`count.log` and `count-real.log` page by page and got the printed totals.

### E-3 The classes (AC-2)

**The rule** is the story's C-5, with the three calibration changes below.
In one paragraph: the paper level `p` is the lower median of the ring; an
off pixel is more than 8 from `p`; a mark is a connected group of off
pixels in a window 76 px around the component that holds a ring pixel; each
mark gets a kind (`line`, `own`, `small ink`, `grain`, `speck`, `other`)
and each component the first class its marks allow, in the order `tone`,
`outline or frame`, `text no mask reaches`, `own cut glyphs`, `not
classified`, `dirt`, `uneven paper`. `dirt` means at least one mark and
every mark a `speck`: at most 4 px, no ink, 3 px or more from any ink, and
not one of a crowd.

**How the rule changed between the plan and the freeze**
(`calibration-changes.txt`; the planned rule's result is `calib-1.log`,
the frozen one's `calib-final.log`). The measurer ran the planned rule on
the six calibration pages, looked at its marks, and made three changes
before freezing at 21:59:59:

1. `SPECK_MIN_INK_DIST` 5.0 to 3.0, one of the planner's five numbers.
   Five marks of 1 or 2 px stood 3.0 to 5.0 px from ink and looked like the
   specks further out.
2. The kind `own` now needs a pixel at or under 128. Two grey marks that
   only touched the mask had been called the balloon's own glyphs.
3. A new kind, `grain`: a small mark with at least 6 other small off marks
   within 24 px. A component with a grain and no line is `tone`. Seen on
   three components of p084 that stand at the edge of a sprayed tone.

Not moved: `SPECK_MAX_PX` 4, and the three tone numbers, for which the six
pages gave no evidence.

**What the changes did to the count** (`diag.log`, 1, which ran the planned
rule on all 46 pages after the freeze): they moved 19 components. 15 went
into `dirt` (11 from `not classified`, 4 from `own cut glyphs`), 3 went out
of `dirt` to `tone`, and 1 went from `outline or frame` to `tone`.

| Class | Planned rule: count, with a mark | Frozen rule: count, with a mark |
|---|---|---|
| `dirt` | 61, **1** | 73, **0** |
| `outline or frame` | 65, 32 | 64, 32 |
| `own cut glyphs` | 11, 4 | 7, 4 |
| `not classified: other mark` | 11, 0 | 0, 0 |
| `tone` | 1, 0 | 5, 1 |
| `text no mask reaches` | 1, 0 | 1, 0 |

**The one that matters.** Change 3 moved p084 `1039,582 91x255` out of
`dirt`. It is the only component the planned rule called `dirt` that has a
mark: 57 ink pixels, 27 where the scan had ink and 30 drawn. The freeze
came before any mark was counted by this spike (`freeze.txt` 21:59:59;
`marks.py` started at 22:00:32, `times.log`). But the story's Contract,
which the measurer had read, lists p084 `t0` among the regions with a
remnant. The measurer says it did not connect the two when it made the
change. Nothing in the logs can confirm or refute that. **So the 0 of 73
is not a blind result.** What can be said for the change on its merits:
the eye, looking at that crop, agrees that its ring holds the outer grains
of a sprayed tone and not isolated dirt
(`crops/class-tone-p084-1039-582-marked.png`). What can be said against
it: the grains are in the ring only at one edge, the rest of the balloon is
paper, and the mark is in the middle of the balloon, not at the tone.

**The counts, three ways** (`classify.log`; recounted from
`classes-all.json` in `audit-checks.log`):

| Class | The six | The forty | All 46 | All, no ink in ring | Ring pixels that decide: least, median, most |
|---|---|---|---|---|---|
| `not classified: empty ring` | 0 | 0 | 0 | 0 | - |
| `tone` | 3 | 2 | 5 | 3 | 1, 6, 47 |
| `outline or frame` | 8 | 56 | 64 | 5 | 1, 88, 4,673 |
| `text no mask reaches` | 0 | 1 | 1 | 0 | 16 |
| `own cut glyphs` | 3 | 4 | 7 | 4 | 1, 6, 80 |
| `not classified: other mark` | 0 | 0 | 0 | 0 | - |
| `dirt` | 11 | 62 | 73 | 73 | 1, 2, 8 |
| `uneven paper` | 0 | 0 | 0 | 0 | - |
| total | 25 | 125 | 150 | 85 | |

**The forty are the figure that was not tuned on: 62 `dirt` of 125.** The
73 `dirt` components are 73 of the 85 with no ink in the ring; the other 12
are 5 `outline or frame`, 4 `own cut glyphs` and 3 `tone`. In a `dirt`
ring the specks are at most 0.75 % of the ring's pixels, median 0.08 %;
the ring spreads run from 9 to 59, median 16 (`diag.log`, 3).

**The three largest spreads per class** (`crops.log`; the crops are
`crops/class-<class>-<page>-<x>-<y>.png`, each with a `-marked` copy; the
eye's reading is in `eye.tsv`):

| Class | Component, spread | What the eye sees |
|---|---|---|
| `tone` | p089 `709,1195 79x102`, 160 | a glyph on a graded screentone |
| | p089 `791,1195 73x102`, 149 | the same |
| | p084 `1039,582 91x255`, 111 | a paper balloon with sprayed tone grains at the left edge of its ring |
| `outline or frame` | p061 `661,109 61x206`, 255 | white-edged lettering over screentone and black art: tone, not an outline |
| | p061 `661,321 61x29`, 255 | the same |
| | p061 `661,352 61x352`, 255 | the same |
| `text no mask reaches` | p066 `628,1341 85x194`, 255 | an emphasis dot beside the column that the mask does not cover |
| `own cut glyphs` | p062 `276,1428 196x381`, 255 | its own glyphs cut at the top and bottom of the mask |
| | p063 `265,1643 69x243`, 255 | the last dot of its own ellipsis, cut |
| | p070 `1132,250 20x25`, 253 | small drawn strokes in the artwork, not lettering |
| `dirt` | p081 `452,744 101x183`, 59 | one dark speck (grey 196 to 239, 3 px) under the last glyph |
| | p070 `229,1574 215x291`, 55 | one darker speck, alone, 15.8 px from ink |
| | p075 `403,1388 106x185`, 40 | four specks along the mask's right edge |

46 `outline or frame` components share the spread 255, so "the three
largest" there are the first three in page order, all on p061, and all
three are the overlap the Contract names: dense tone whose dots join reads
as a `line`.

**The 20 seeded `dirt` components** (`random.Random(190)`, seed printed in
`crops.log`; rows `dirt sample 01` to `20` of `eye.tsv`). The eye answered
C-5's question for each, "is everything in this ring that is not paper a
speck, with no outline, frame, tone or lettering?", on sheets made for the
purpose (`eye/eye-dirt-NN.png`: the whole component with contrast
multiplied by 6, and every ring mark enlarged 5 times with 30 px of
surroundings). **The eye agrees on 20 of 20.** None was doubtful.

**All 73**, looked at the same way for K-2 (E-5): 72 yes, 1 no, 0
doubtful. The no is p084 `1069,982 27x26`, a calibration page, moved into
`dirt` by change 2. Of the fifteen components the calibration moved into
`dirt`, ten are on the forty, where no one had looked at them; the eye
agrees on all ten.

**The seven `outline or frame` components none of whose lines leaves the
window** (`diag.log`, 2): the size test alone made each a `line`. The eye
(`crops/K1loose-*.png`, `eye.tsv`): five are small balloons whose whole
outline is over 71 px and inside the window, and are rightly classed (p061
`1109,1251`, p070 `1148,738`, p070 `243,857`, p075 `536,68`, p081
`504,113`). Two are not outlines at all:

- p084 `1138,243 88x345`: the line is one glyph of its own text, 81 x 74
  px. Known at calibration and left, because 71 is a production number. It
  has a mark.
- p095 `1120,1101 83x256`: **the writer's judgement, as asked: wrong
  class.** The line is its own glyph, 79 x 53 px, with nothing but paper
  around it. No mark.

**Control.** DV-3: six synthetic pages, each in its own class, `dirt` only
the first; with the `line` kind off and `SPECK_MAX_PX` at 10^9 the outline
page is classed `dirt`; the freeze honoured.

**How it could be wrong.**
- The eye is one reader, the writer of this audit, who knew which
  component the result turns on before looking. It looked at
  contrast-stretched enlargements, in which a 1 px mark at grey 246 is
  visible, and a red box drawn over each mark hides the mark's own pixels
  on the enlargement (their greys are printed beside it).
  `eye.tsv` holds a note of its own for 17 of the 73 K-2 rows; the other 56
  carry one default sentence that `eye_tsv.py` writes for every component
  it does not list, so the table cannot show that each of those was looked
  at. The diff review looked at eleven of the 73 on crops of its own and
  agreed on ten, rating p084 `1069,982` doubtful and not tone. After it,
  the orchestrating session looked at all 73 on the measurer's
  `sheet-K2-01..11.png`, whose third panel is contrast-stretched, and saw
  no outline, frame, tone or lettering in any other ring. It is a coarser look
  than the writer's enlargements. It kept no note per crop. The one line it stopped at, the
  retouching line in p077 `1017,152`, is grey 250 to 254, inside the 8
  levels the shipped fill allows (`D:/bench/review/mt190/review/p077.log`).
- "Dirt" is a reading of what an isolated grey speck is. Some are 3 px from
  the balloon's own glyph and are more likely the glyph's halo in the JPEG
  than dust. Nothing here depends on which.
- `not classified` is empty on the forty because every small mark there
  was at most 4 px. That shows the rule covered what it met, not that each
  is dirt; the eye's 62 of 62 on the forty is what says so.
- The tone numbers were never exercised by a ring full of dots on the six
  pages. The two `tone` components on the forty (both p089) are right by
  eye; nothing shows what the numbers do to a ring between the two cases.
- `cv2.distanceTransform` with mask size 5 reads 4.997 for a true 5.0, so
  a threshold at exactly 5.0 would have excluded a mark standing 5.0 away.

### E-4 Marks left inside the mask (AC-3)

**The rule, stated first** (story, C-6). On the page cleaned with the real
inpainter, with `C` its grey: MT-186's H-6 rule restated, the 8-connected
blobs of at least 6 px of mask and truth polygon and `C <= 128`; and
outside every truth polygon, the same blobs within the component. A
component has a mark when either gives it a blob.

**Per class, all 46 pages** (`marks.log`; recounted from
`marks-shipped.json` in `audit-checks.log`):

| Class | Components | With a mark | Without | Ink pixels and no blob | Ink px | Kept | Redrawn |
|---|---|---|---|---|---|---|---|
| `outline or frame` | 64 | 32 | 32 | 9 | 23,751 | 11,850 | 11,901 |
| `own cut glyphs` | 7 | 4 | 3 | 1 | 205 | 85 | 120 |
| `dirt` | 73 | **0** | 73 | 1 | 1 | 0 | 1 |
| `text no mask reaches` | 1 | 0 | 1 | 0 | 0 | 0 | 0 |
| `tone` | 5 | 1 | 4 | 2 | 90 | 38 | 52 |
| model path, total | 150 | 37 | 113 | 13 | 24,047 | 11,973 | 12,074 |
| (filled flat by production) | 192 | 0 | 192 | 0 | 0 | 0 | 0 |

On the six calibration pages: `dirt` 11, 0 with a mark; model path 25, 9
with a mark. On the forty: `dirt` 62, 0 with a mark; model path 125, 28
with a mark. H-6 regions with a remnant: 20.

**What a rule for dirt could remove at most: no mark, and 1 ink pixel**
(p083 `269,428 143x243`), under the frozen rule. Under the planned rule:
1 mark in 61, 57 ink pixels, in p084 `1039,582 91x255` (`diag.log`, 1).

In `outline or frame` a mark is often the outline the model rightly drew
back through the mask, so 32 is not a count of defects (C-6).

**C-6a, an addition by the writer: marks paler than ink.** C-6 counts only
at grey 128 or under, and the crop of p084 `1039,582` shows a paler
leftover beside the dark one that it does not count. Defined before
anything was counted, in the header of `pale.py`: with `f` the grey of the
flat value K-2 would write for the component, a *faint mark* is an
8-connected blob of at least 6 px of the component more than 8 levels
below `f` on the shipped cleaned page, and a *pale mark* the same at more
than 32 below. 8 is `FLAT_MAX_SPREAD`, 32 the brief's figure, 6 px H-6's
floor. It reads `shipped-clean.npz` and runs no model; `rule.py` is
unchanged and its sha256 is the log's first line. C-6's figures are not
changed by it.

*Control, stated first:* on p084 `1039,582 91x255` C-6a must report at
least two pale marks where C-6's threshold gives fewer blobs. It reports 2
(23 px and 75 px) against 1 (`pale.log`, first lines). So it sees the pale
leftover.

*Result, the 73 `dirt` components* (`pale.log`; `f` is 255 for all 73):

| | All 73 | The six (11) | The forty (62) |
|---|---|---|---|
| any pixel more than 8 below paper | 27 (153 px) | 5 (36 px) | 22 (117 px) |
| any pixel more than 32 below paper | 8 (22 px) | 2 (9 px) | 6 (13 px) |
| a faint mark (blob of 6 px or more, over 8 below) | 8 | 2 | 6 |
| a pale mark (blob of 6 px or more, over 32 below) | 1 | 1 | 0 |
| darkest grey anywhere | 124 | 165 | 124 |

**So "no dirt component has a mark" holds for ink and has to be qualified
for pale marks: 1 of 73 has a pale mark** (p063 `825,1452 104x153`, 8 px,
darkest 165) **and 8 of 73 have a faint one** (blobs of 6 to 14 px; the
largest total is p067 `1004,1262 178x215`, three blobs, 29 px over 8
below). By the same measure the other classes read: `outline or frame` 42
of 64 with a faint mark and 40 with a pale one, `own cut glyphs` 6 and 5
of 7, `tone` 3 and 3 of 5.

*Seen, on the ten largest (the user's sheet):* in most of them the smudge
is beside the ring's speck, just inside the mask. *Inferred:* the model
continues the speck inward. Nothing tested that.

**Control.** DV-4: with p062 `t0`'s erase put back the rule reports 21
blobs and 4,103 px, and 0 on the untouched page.

**How it could be wrong.**
- The 6 px floor decides what a mark is. The `dirt` class has 1 ink pixel
  in all, so no floor makes a `dirt` mark at 128; C-6a shows what a
  different grey would.
- A blob that straddles a truth polygon's edge is cut in two (C-6 says
  so). By C-6a's count 35 `outline or frame` components have an uncut blob
  of 6 px or more at 128 or under, against 32 with a mark; the three were
  not looked at. Nothing in `dirt` is affected.
- C-6a differs from the measurer's own figure for the same question
  (`diag.log`, 4: 28 of 73 with a pixel more than 8 levels from the fill,
  199 px, 3 with one over 64). That one takes the largest difference over
  the three colour channels; C-6a takes grey. Both are reported; neither
  is a correction of the other.
- Whether a blob of 8 px at grey 165 is something a reader of the page
  would see is not measured. The writer found it only in the enlargement.

### E-5 The two candidates (AC-4)

Both are applied by replacing `inpaint._fill_if_flat` in the script's
process with a wrapper that calls the shipped function first. With the
candidate's test made to say no always, the 46 pages are byte-identical to
the unwrapped cleaner's, on 151 calls (`cand-no.log`). No source file was
edited.

**K-1, MT-186's CR-1, stated in full.** In `_fill_if_flat`: a component the
shipped test sends to the model is filled flat when at most `F = 0.03` of
its ring pixels have grey under 225 and the ring's pixels at 225 or over
are not empty and have an RGB spread of at most 8. The fill is those
pixels' lower median per channel. 0.03 is MT-186 E-7's; 225 is
`GLYPH_PAPER_GREY`; 8 is `FLAT_MAX_SPREAD`. *Loose setting:* `F = 1.0` and
a paper spread limit of 255.

**K-2, "the ring without its specks", stated in full.** In `_fill_if_flat`:
a component the shipped test sends to the model is filled flat when the
frozen rule calls it `dirt`. The fill is the lower median, per channel, of
the ring pixels in no mark. Its numbers are `rule.py`'s at the freeze: ring
4, off distance 8, ink 128, largest glyph side 71 (those four are
production's) and window 76; then its own, `SPECK_MAX_PX` 4,
`SPECK_MIN_INK_DIST` 3.0, `TONE_DOT_MAX_SIDE` 12, `TONE_MIN_DOTS` 12,
`TONE_MAX_PITCH` 16.0, `GRAIN_RADIUS` 24 and `GRAIN_MIN_NEIGHBOURS` 6, each
read where E-3 and the story's C-5 say. In production it would read the
source 76 px beyond the component, where the function reads 4 today.
*Loose setting:* every mark with no pixel in the mask is a `speck`, and the pitch
test for tone is off (a mark that touches the mask can still be a `grain`).

**Results, 46 pages, the real inpainter, one clean each** (`cand-K1.log`,
`cand-K2.log`; recounted from `cand-K1.json` and `cand-K2.json` in
`audit-checks.log`):

| | K-1 | K-2 |
|---|---|---|
| Components that change path | 6 | 73 |
| by frozen class | 3 `outline or frame`, 1 `tone`, 1 `text no mask reaches`, 1 `dirt` | 73 `dirt` |
| Session calls, shipped to candidate | 151 to 145 | 151 to 77 |
| Marks on the switched components, before and after | 0 and 0 | 0 and 0 |
| Marks removed, gained | 0, 0 | 0, 0 |
| Ink pixels on the switched components, before and after | 1 and 0 | 1 and 0 |
| H-6 regions with a remnant | 20 to 20, the same | 20 to 20, the same |
| Filled flat with a hazard class in the ring, by the frozen classes | **5** (3 `outline or frame`, 1 `tone`, 1 `text no mask reaches`) | 0, by construction |
| the same, by the eye | 5 of 5 agree with the class | **1** tone, 0 outline, 0 frame, 0 lettering, 0 doubtful, of 73 |
| Pixels of that line inside the mask (painted over) | 0 | 1, already grey 251 on the shipped page |
| Everywhere else: pixels changed, components touched, marks removed and gained | 1,302 px on 8, 0 and 0 | 2,338 px on 7, 0 and 0 |

**K-1's six** (`cand-K1.log`; crops `crops/K1-*.png`, sheet
`crops/sheet-K1-01.png`). Each has 0 line, tone or text pixels inside the
mask, and on the sheet the candidate's page and the shipped page look the
same:

| Component | Class | Ring share under 225 | What the eye sees in the ring |
|---|---|---|---|
| p066 `628,1341 85x194` | `text no mask reaches` | 0.0071 | an emphasis dot the mask does not cover; it is left on both pages |
| p067 `140,552 77x247` | `outline or frame` | 0.0008 | 2 ring px of the edge of the balloon's outline |
| p067 `961,843 220x276` | `outline or frame` | 0.0173 | the caption's frame under the last glyph, whole on both pages |
| p074 `547,1418 22x70` | `outline or frame` | 0.0236 | the caption's frame within 4 px of a column of dots |
| p084 `1039,500 89x82` | `tone` | 0.0008 | one grain of the sprayed tone |
| p083 `269,428 143x243` | `dirt` | 0.0003 | one speck |

MT-186 had 7 for CR-1; the seventh, on p090, is now taken by MT-188's
clause (the measuring report, "Findings", not re-derived here). K-1
reaches 1 of the 73 `dirt` components. The measurer's reading of why, from
the rule's text and not from a count: K-1 needs the ring's paper part to be
flat within 8, and most specks are grey 226 to 246, inside that paper
part.

**K-2's 73, by the eye** (`eye.tsv`, rows `K-2 fill`; sheets
`eye/eye-dirt-01.png` to `31`). The count C-5's classes cannot make. 72
rings hold nothing but specks. One holds tone:

- p084 `1069,982 27x26` (`eye/wide-p084-1069-982.png`; the user's sheet 1,
  first row): the mask is over one dot of an ellipsis; a faded sprayed
  tone starts 10 to 15 px to its left and below, and the ring's one mark, 4
  px at grey 229 to 246, is one of its outlying grains. One of the mark's
  pixels is inside the mask; the shipped page has it at 251, so the fill
  and the model do the same thing to it.

Four of the 114 ring marks have a pixel inside the mask, 1 px each
(`audit-checks.log`).

**The change everywhere else is not run-to-run noise, and the Contract
said it would be.** C-7 expected 3 to 5 px. `clean_page` cuts each window
from the working result, so a component whose window holds an earlier
component that switched gets a different input. `elsewhere.log` ties 1,295
px (K-1) and 2,302 px (K-2) to such a neighbour. The measurer attributes 5
px more (K-1, p084 `1069,982`) and 34 px (K-2, p094 `215,1656`) to a
neighbour of a neighbour, from window arithmetic it did not run. That
leaves 2 px each. The largest change is 17 grey levels (K-1, on p084
`1039,582`, the marked component, whose mark it did not remove); 2 levels
for K-2. No mark is gained or lost anywhere.

**MT-152's five negatives** (`cand-K1.log`, `cand-K2.log`): each is found
as one ink component with exactly its box, and under both candidates 0 of
its pixels differ from the shipped page and no switched component touches
its box.

| Negative | Its pixels, of them in the mask | Changed, K-1 | Changed, K-2 |
|---|---|---|---|
| p066 `548,97 87x103` | 366, 40 | 0 | 0 |
| p075 `2,258 168x161` | 923, 55 | 0 | 0 |
| p075 `418,1115 93x91` | 401, 41 | 0 | 0 |
| p075 `529,66 45x104` | 319, 74 | 0 | 0 |
| p094 `304,250 102x191` | 328, 11 | 0 | 0 |

**Control (DV-5).**
- K-1 loose fills all 150 and lists 70 components of a hazard class, 42 of
  them with line pixels inside the mask, 107,958 px in all; the first is
  p088 `841,66 386x157`, 43,398 px (`cand-K1loose.log`). Those are pixels
  of marks of kind `line` inside the mask, and where a balloon's own glyphs
  are one mark with the line they are counted too: 2,489 of them are p095
  `1120,1101` and 1,673 are p084 `1138,243`, the two components E-3 reads
  as own glyphs. The figure shows that the listing can print a count; the
  three crops below show an outline painted over (1,413, 111 and 37 px
  listed). On three of its crops the eye sees the outline broken where the
  fill went (`crops/K1loose-p061-1109-1251.png`, `K1loose-p075-536-68.png`,
  `K1loose-p081-504-113.png`). The listing can show an outline painted
  over.
- K-2 loose fills 97: the 73 and 20 `outline or frame`, 3 `tone`, 1 `text
  no mask reaches`, each named with its crop (`cand-K2loose.log`). **Every
  one has 0 pixels inside the mask, and always will**: the loose setting
  only turns marks that do not touch the mask into specks. It meets DV-5 c
  as written (an `outline or frame` component is named) and does not show
  what the control was for.
- The same listing code printed the stated settings' counts.

**How it could be wrong.**
- K-2's 0 of outline and frame is the eye's, over 73 crops (E-3 says who
  looked at how many).
- K-2's hazard is not on this set in the shape that would matter: a
  hairline of 4 px or under, 3 px or more from ink, with fewer than six
  small neighbours. No control built one, and DV-3's outline is 280 px
  long.
- "Painted over" counts mark pixels inside the mask. A flat fill writes
  only the mask, so a line that stops at the mask's edge counts 0 whatever
  the fill does; what the fill could change there is how the paper meets
  the line, and that was looked at only on K-1's six and the user's sheet.
- The candidate pages are one run each.

### E-6 Where the marks are (AC-5 (1) and (3))

*Measured* (`regions.log`, `audit-checks.log`, `marks.log`):

- 37 model-path components have a mark: 32 `outline or frame`, 4 `own cut
  glyphs`, 1 `tone`, 0 `dirt`.
- 34 of the 65 components with ink in the ring have a mark. 3 of the 85
  without have one: p084 `1039,582 91x255` (`tone`), p101 `204,1263
  219x271` (`outline or frame`) and p079 `249,513 126x326` (`own cut
  glyphs`).
- The nine text regions with a remnant that MT-188 left (story, C-11) are
  all among this run's 20 H-6 regions. Their blobs lie in ten components:
  7 `outline or frame`, 2 `own cut glyphs`, 1 `tone`, and **none in
  `dirt`**. p084 `t0` is in two of them: 75 px in `1138,243 88x345` and 57
  px in `1039,582 91x255`.
- By the eye, one of those seven `outline or frame` components (p084
  `1138,243`) has no outline in its ring, only its own oversized glyph.

*Inferred, not measured:*

- That the model draws a mark when there is ink or drawn structure in or
  near its window, and returns paper (with at most a faint smudge) when the
  ring holds only paper and specks. The association is 34 of 65 against 3
  of 85; nobody varied the input to test it.
- That the story's premise, "a component kept off the model leaves no
  mark", is true and beside the point for dirt: the balloons dirt keeps on
  the model already leave none.
- That most of the 32 marks in `outline or frame` are the outline drawn
  back and not defects. Seven of the ten components holding the nine text
  regions' remnants are in that class, so some of the 32 are defects;
  nobody looked at all 32.

**How it could be wrong.** The association rests on the frozen classes and
on the 128 threshold. With C-6a's pale marks the `dirt` class is 1 of 73
and not 0, which does not change the comparison (40 of 64 in `outline or
frame`). "The nine" are MT-186's judgement of which remnants are text, and
this run's truth indices are taken to name the same regions as MT-188's;
the page and index of each matches.

## What would have to be true for this to be wrong

- **The development set's dirt is unlike the benchmark chapter's.** If the
  chapter's balloons are on the model path because of specks, and the
  model draws marks there, K-2 would help where this audit says it would
  not. MT-186's audit gives ink in the ring, not specks, as the reason for
  the three balloons it measured; no benchmark page was read here.
- **The mark rule misses what the user sees.** If what the user objects to
  is a pale smudge and not ink, C-6a's 8 of 73 is the relevant figure, and
  K-2 would remove those.
- **The calibration change was right for a reason the eye shares, and the
  planned rule's 1 of 61 is the stray.** Then (2) is as stated. If instead
  p084 `1039,582` is a paper balloon that happens to stand near tone, the
  planned rule's reading is the fair one, and a rule for dirt removes one
  remnant of nine at the price of filling balloons with tone grains in the
  ring.
- **The eye is wrong about p084 `1069,982`.** Then K-2's count is 0 of 73,
  and nothing in the verdicts changes.
- **Fewer model calls is materially faster.** Nothing here measured it.
- **One run is not representative.** Every count with the real inpainter
  is from one clean. The model's output differed from the stored pages by
  3 px.

## What was not checked

- No benchmark page, crop, project or truth file, in any copy.
- No clean was run with the planned rule as a candidate. Its "1 mark" is
  the mark count of the component it would fill.
- No time was measured for the clean alone, with or without a candidate.
- The 32 marked `outline or frame` components were not looked at one by
  one; the seven with no line leaving the window were.
- The measurer's eleven `sheet-K2-NN.png` (candidate beside shipped, for
  all 73) were not opened by
  the writer; the orchestrating session opened them after the diff review
  (E-3). The writer judged the 73 rings on its own sheets and compared candidate with shipped only for the rows of the
  user's sheet and K-1's six.
- The two components the measurer assigns to "a neighbour of a neighbour"
  in E-5.
- The three `outline or frame` components with an uncut ink blob and no
  C-6 mark (E-4).
- Planning's expectation (342, 150, 85) has no log; it is quoted from the
  story.
- The writer's own scripts were not timed through the measurer's `t.sh`
  and are not in `times.log`. None runs the model. The count with the
  clause off printed 16.5 s.
- Whether any speck is dust, JPEG ringing or a printing artefact.

### Crops opened

By the writer, all under `D:\bench\review\mt190\`:

- its own sheets `eye/eye-dirt-01.png` to `eye-dirt-31.png` (all 73 `dirt`
  components, every ring mark enlarged), and `eye/wide-p084-1069-982.png`,
  `wide-p073-1099-1357.png`, `wide-p077-1017-152.png`,
  `wide-p067-140-552.png`, `wide-p074-547-1418.png`;
- `crops/sheet-dirt-sample-01.png` (the measurer's sheet, to check the
  scale), `crops/sheet-class-01.png`, `sheet-class-02.png`,
  `crops/sheet-K1-01.png`;
- `crops/extra-p084-1039-582.png`, `extra-p070-1132-250.png`,
  `extra-p063-265-1643.png`,
  `class-own-cut-glyphs-p062-276-1428-marked.png`,
  `class-own-cut-glyphs-p070-1132-250-marked.png`;
- `crops/K1loose-p084-1138-243.png`, `K1loose-p095-1120-1101.png`,
  `K1loose-p061-1109-1251.png`, `K1loose-p070-1148-738.png`,
  `K1loose-p070-243-857.png`, `K1loose-p075-536-68.png`,
  `K1loose-p081-504-113.png`;
- the finished `sheet-for-user-1.png` to `sheet-for-user-4.png`.

**The user's sheet** (the story's Q-1, option (a)): `sheet-for-user-1.png`
to `sheet-for-user-4.png`, fourteen rows, each with the original, the page
with the candidate rule and the page as shipped, and the same three
enlarged six times around the red box. Rows 1 to 3 are the crops the eye
disagreed with (none was merely doubted), row 4 is p084 `1039,582` for
context, and rows 5 to 14 are the ten largest changes K-2 would make, by
pixels more than 8 grey levels from the fill (`pale.log`, last lines).

## Contract claims that did not hold

1. **"The change everywhere else is run-to-run noise" (C-7).** It is 1,302
   and 2,338 px, from switched neighbours (E-5).
2. **K-2's loose setting as a control (C-7, DV-5 c).** It can name an
   outline and can never show one painted over (E-5).
3. **"Specks 5 to 15 px from any ink" (C-11, MT-188's six-page look).** On
   the six pages specks stand from 3.0 px (E-3, change 1).
4. **The kinds as planned.** `own` took grey marks that only touched the
   mask, and nothing told a sprayed tone's outer grains from specks (E-3,
   changes 2 and 3).
5. **The time estimates (C-1).** The bench run took 240 s against "under 1
   min" (`times.log`).
6. **"K-2 fills the class, so its hazard count is the eye's" held, and the
   eye's count is not 0.** It is 1 (E-5).

## Spike code

All of it is in `D:\bench\review\mt190\`, outside the repository. It is
**unreviewed and not production code**, and nothing in it was written
test-first. A later story may take the methods restated here and must
re-derive every count and write its own tests first.

- **`common.py`.** Loads the 46 pages, the project (read-only, immutable)
  and the truth; the sentinel session; C-6's mark rule.
- **`rule.py`.** C-5, frozen. Take: the idea of reading marks in a window
  and classing a component by its worst mark. Re-derive: every number, and
  the kinds, on pages nobody has tuned on.
- **`count.py`, `classify.py`, `marks.py`, `cand.py`.** The four
  measurements. `cand.py`'s wrapper around `_fill_if_flat` is the pattern
  a test could use to show a candidate is production plus one clause.
- **`synth.py`, `synth_pages.py`.** DV-3's pages.
- **`diag.py`, `elsewhere.py`, `extra.py`, `crops.py`, `sheets.py`,
  `calib_look.py`, `calib_crowd.py`.** Diagnostics and crops.
- **The writer's:** `count_clause_off.py` (E-2), `pale.py` (C-6a),
  `regions.py` (E-6), `verify.py`, `v2.py`, `v3.py` (the recounts in
  `audit-checks.log`), `eye_sheets.py`, `eye_wide.py`, `eye_tsv.py` (the
  eye's sheets and `eye.tsv`; the judgements in `eye_tsv.py` are typed by
  hand), `eye_stats.py`, `user_sheet.py`.

What a later story must not take: any count, the class of any component,
or the eye's judgements as a test oracle.

## Stories filed

None. The three follow-ups under "Decided" are proposals; each is the
user's to accept, and none is filed without the user.
