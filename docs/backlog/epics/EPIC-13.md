---
id: EPIC-13
title: The baked chapter - v1 fixes for what the benchmark review found
status: done
release: v1
stories: [MT-142, MT-143, MT-144, MT-145, MT-146, MT-147, MT-148, MT-149, MT-150, MT-151, MT-152, MT-153, MT-154, MT-155, MT-156, MT-158, MT-159, MT-166, MT-168, MT-181, MT-186, MT-187, MT-188, MT-189, MT-190, MT-191, MT-192, MT-193]
---

*Planned 2026-11-07 by `lead-po` (Claude Opus 5.5, `claude-opus-5-5`) from
the user's review of the MT-108 benchmark runs
(`docs/wiki/audits/MT-108-context-mode.md`, "The reviewer's reading"). The
user reviewed *Give My Regards to Black Jack* vol. 1 ep. 1 (pages 3-58), the
held-out benchmark chapter, in two copies: `D:\bench\blackjack-v1-ep01-A`
(`neighbours`) and `-B` (`rolling`). The defects below do not depend on the
mode, apart from one line-to-region slip that was seen in `neighbours`. Every
figure in "Evidence" was measured on 2026-11-07 from the two project files,
`truth.seed-draft.json` (the detector's 326 regions) and
`blackjack-v1-ep01-A.truth.json` (264). The scratch scripts that produced them
are not kept. Each story that relies on a figure re-measures it, on
development pages.*

## Goal

The baked page shows each balloon's English once, centred in its balloon, at
a size that fits. No Japanese is visible beside it. Drawn sound effects and
signs are left exactly as drawn, and a line never lands in a neighbour's
balloon. Where the pipeline cannot be sure of a line, the review screen says
so instead of shipping it silently.

*Clarified by the user on 2026-12-24 (MT-192's Q-3).* "Drawn sound effects
and signs are left exactly as drawn" means those outside balloons. A
hand-drawn sound effect inside a balloon is that balloon's text: it is
cleaned and translated. How often the cleaner leaves part of one today, and
why, is MT-192's to measure; this line adds nothing to "Done when".

*Added 2026-11-25 (MT-159 PO-4; the user chose to record it).* The last
sentence, "the review screen says so", has no line under "Done when". It is
covered only by the unit tests of MT-149 (a mismatched entry is recorded
untranslated and shown as `misaligned`) and MT-156 (the number flag). Nothing
measures it on real pages: MT-149's DV-2 is waived, and MT-159 does not
measure it.

## Why now

The product brief's S2 ("every text-bearing bubble is found, and no Japanese
pixels survive inside a cleaned region") fails on the benchmark for both
reasons. `recall` fails because 20 balloons are missed and 82 regions are
spurious. `residual ink` fails at a worst value of 0.4352 against a limit of
0.0100. The user found the visible consequences on almost every page they
checked. MT-108 D-1 makes `neighbours` the default (MT-109), which is the mode
in which the slip was seen. None of this is v2 work. Translating art text is
(EPIC-12), and this epic only stops the app proposing it.

## Evidence (diagnosis on the benchmark chapter; never tuned against it)

**Chapter 1 (pages 3-58) is diagnosis only.** No threshold, constant or rule
in this epic may be derived from it, and no story's before/after is measured
on it. The development set is MT-143's, drawn from `D:\bench\all-jp` pages
outside 3-58 (`product-brief.md` O1). The benchmark is re-run once, after the
epic, as the release measurement.

| Defect | Size on the benchmark | Mechanism, found in the code |
|---|---|---|
| **Fragments** (one balloon, several regions) | **15 balloons on 12 pages, split into 53 pieces.** 51 of the 82 "spurious" regions are pieces lying inside a truth balloon. 7 of the 20 "missed" truth regions are fragmented balloons that no single piece matches at IoU 0.5. | `detect/columns.py` `merge_columns` joins two regions only if they share one fence box, sit at most 12 px apart *across* the run direction, and overlap at least 50 % *along* it. Pieces **stacked in one column** overlap 0 % along the run, so they never merge. Of the in-balloon piece pairs that share a column, 28 have along-run gaps of 0-10 px. Adjacent columns of one balloon at this 1414 px scan sit 14-19 px apart (p004: 19), which is above `COLUMN_MAX_GAP_PX = 12`, a value measured on 1125 px scans (MT-008 recorded this limit). The worst page is p004: one balloon in 12 pieces, mostly single kana. |
| **Duplicates** (whole and pieces) | p008: two pieces inside a whole region's polygon. p004/p053: one piece carries the whole sentence's English and the others carry fragments or nothing. | The p008 pieces sit inside the outer contour of a ring-shaped component. The translator, given every piece, writes the whole sentence into one key. Both disappear once the pieces are one region. |
| **Art text proposed** | **30 regions on 13 pages** lie outside every truth region (sound effects, drawn signs). Examples: p017 has three siren regions whose OCR hallucinated `んーーー…` and `あああ…` (proposed "Brring"). p016's sign `救急舟人口` is `kind: bubble`, proposed "Emergency Entrance" and typeset over the art. | The detector's class cannot separate them (MT-117 D-1, 1,043 pages: no predicate). The OCR reads hallucinations confidently (`stack.md`). The translator is asked to translate every region it is sent. |
| **Residual ink** | 7 measured regions over the 0.0100 limit. The two worst are both **taller than the inpainter's native window**: p011 region 0 at **0.4352** (a grey smear over white narration on a photo) and p008 region 1 at 0.0329. **10 of 264 truth regions** have a long side above 448 px. Half-erased glyphs where the fence box cut a line (p023: `合計1433点` / `14330円`). Faint ghost rectangles of erased glyphs in the white of large balloons (p004). | `clean/inpaint.py`: a component whose bbox plus `MIN_CONTEXT_PX = 32` on each side exceeds 512 takes the **downscale path**, which the module itself calls "a correctness fallback: no component on the fixture pages takes it". `clean/mask.py`: the erase mask is the detector's `seg ∩ box` pixels dilated by 2 px, so a glyph that crosses the fence edge is erased only up to that edge. The ghosts are LaMa's near-white fill differing from the paper by a few levels. S2's contrast-based metric cannot see that difference. |
| **Typesetting** | Text too small or overlapping where one balloon held two regions (p011, p016, p017, p018, p023). Text set at the top of a large balloon (p004). | `typeset/interior.py`: each region looks for its balloon in a window of its own bbox grown by `CAP_RATIO = 1.0 x max(w, h)`. If the balloon is larger than that window, the flood is treated as a leak, and the star fallback centres the text on the *piece*. Two regions in one balloon each get the same interior and are set on top of each other (`pipeline/bake.py` `_set_blocks`). |
| **Line slip** (copy A, p017) | Regions 4-7 (`っ` / `いてーよー！！` / `いてーよー！！` / `急ぐぞ！！こっから先は戦場だ！！`) received "WEE" / "WEE" / "It hurts!!" / "It hurts!!". Region 8 `はい！！` received the battlefield line. | **Not our parser.** `page_prompt.response_schema` keys the answer by index, `parse.parse_lines_text` assigns by key (MT-011 C-4), and `translate_stage._to_reading_indices` maps keys back through `included`. The model itself wrote each answer under the wrong key: the page carried three hallucinated siren regions and a lone `っ`, and it attached the drawn "WEE-WOO" to the next index. Copy B, given the same listing, keyed it correctly. Nothing in the answer lets the app detect the slip. |
| **Translation slips** (copy B) | 永大 rendered "Eadai" (the official edition says "Eiroku"): B's glossary pre-pass proposed `永大 → Eadai`, and B's consistency pass then rewrote a correct "Eidai" line to match it. **Corrected after planning began:** the p018 dose is *not* a translation slip. The page prints a small horizontal `1000` inside vertical text, the OCR stored `１００`, and the official English says 1,000 mg. So B's "1000 mg" was right, and A's "100 mil" followed the bad OCR. | The reading comes from the glossary and is out of scope (U-2). The dose is an **OCR** defect. Its in-scope remedy is MT-156's flag, which shows the reviewer that the numbers disagree without claiming which side is wrong. |

## The user's decisions (2026-11-07)

- **U-1 - Priority order**, as asked and then clarified (the first wording of
  the option contradicted itself):
  1. merge split balloons;
  2. stop art-text proposals;
  3. the line-slip guard, with the bench's slip check;
  4. cleaning residue;
  5. typesetting leftovers;
  6. the number check.

  Enablers come first because every before/after needs them: the bench's
  development mode (MT-142) and the development set (MT-143).
- **U-2 - Item 7: the number check only.** A proposal whose numbers differ from
  the Japanese is flagged in review (MT-156). Name readings stay with the
  existing glossary editing. Changing what the consistency pass may overwrite
  is *not* in this epic.

  *Re-decided the same day.* The p018 dose turned out to be an OCR error (see
  "Evidence"). The user then chose to keep MT-156 as a **disagreement flag**:
  the caption says the numbers differ and asks the reviewer to check the page,
  without claiming which side is wrong. They declined both an OCR story for
  small horizontal numbers in vertical text and dropping the check.
- **U-3 - The bench gains a slip check** (MT-150). It counts neighbouring
  regions that got identical English from different Japanese, listed per page
  and reported beside S1b without changing it.
- **U-4 - Art text: the model marks it.** The page answer may name regions as
  drawn art text. The app excludes those regions with no proposal, and baking
  puts the original art back. They stay visible and restorable in review
  (MT-146, MT-147).

## Decisions (the Lead PO's, open to the user)

- **PO-1 - Merging is decided by the balloon, not by a wider pixel gap.**
  Raising `COLUMN_MAX_GAP_PX` from 12 to about 20 would join p004's columns,
  and it would also walk towards MT-008's measured negative: the separate
  bubble at gap 54. Separate balloons are separated by their outlines, not by
  distance. So MT-144 merges the regions whose text lies in one **closed
  balloon found on the source page**. The column rule stays for text with no
  closed balloon (narration on art, captions), and MT-145 extends it to
  pieces stacked in one column.
  *Amended 2026-11-11 (the user, in MT-144's GREEN):* on the MT-143
  development set, balloons that are drawn joined or overlapping share one
  patch of paper with no outline between them (p063, p089), and the user
  decided they **stay separate**. No setting of the closed-balloon rule kept
  them apart (MT-144 `## Notes`), so MT-144 was not built and its job folded
  into MT-145: merging is decided by the gaps between pieces in one fence box,
  both along a column and across columns, with the limits re-derived on the
  development set.
- **PO-2 - `art` is a new exclusion reason, not `user` and not `watermark`.**
  The store, the review row and the bench must be able to tell the model's
  judgement from the user's act. It needs a schema migration: SQLite cannot
  alter a CHECK in place, so the `region` table is rebuilt (MT-146).
- **PO-3 - The bench counts an `art`-excluded region as not proposed**
  (MT-148). Baking leaves its art as drawn, so it is not the phantom S2 fails a
  spurious region for. It still counts as missed if it was really a balloon,
  so the rule cannot hide a wrong exclusion. A `user` exclusion is still
  counted: it is a human's correction, not the pipeline's output. *Open to the
  user:* the alternative is to leave the bench's definition unchanged and
  report the art exclusions beside it.
- **PO-4 - The slip guard: each answer entry repeats its region's Japanese.**
  A line whose echo does not match its region's OCR text is recorded
  untranslated, which the system prompt already calls "recoverable", rather
  than shipped in the wrong balloon (MT-149). This is the cheapest guard that
  can *detect* a slip. Numbered markers drawn on the page image would change
  the image every provider is sent (`page_prompt` caps and shares it). *Cost,
  open to the user:* the echo adds output tokens of about the page's Japanese
  length. MT-149 measures it on the development set, and the live run is
  started only on the user's request.
- **PO-5 - The number check flags; it does not drop.** The check compares
  the English against the **OCR'd** Japanese, either of which can be wrong.
  On p018 the English was right and the OCR wrong. So it can only say they
  disagree, and clearing the line would destroy the correct side as often as
  the wrong one. The review row shows a caption naming the
  numbers (MT-156). The check covers Arabic digits, full-width and ASCII, plus
  English number words up to twenty and the tens. Kanji numerals (`三万八千`) are
  a documented limit.
- **PO-6 - MT-155 (regions sharing one balloon each set in their own part of it) is conditional.** After
  MT-145 has merged what it can, MT-155 re-counts the regions
  that share a balloon interior on the development set. If the count is zero,
  it closes as a no-op with the count cited, as MT-121 did.

## Overlaps with stories outside this epic

- **MT-109** (to be cut: `neighbours` becomes the default) will change
  `context_mode`'s default in `pipeline/translate_stage.py`, `pipeline/
  stages.py` and `compose.py`. MT-147 and MT-149 also write
  `pipeline/translate_stage.py`. Different lines, but the same file: land
  MT-109 first (it is one line and a test) or put it in a different wave.
- **MT-141** (open: the window's consistency pass) writes `app.py`, `ui/run.py`,
  `ui/main_window.py`, `ui/progress.py`, `ui/batch_panel.py` and
  `components.md`. No story here writes those. MT-156 writes
  `ui/workspace.py` and MT-146 writes `ui/workspace.py`'s exclusion label.
  Their code is clear of MT-141 by declaration. All three stories edit
  `docs/wiki/design/components.md` §5, so they are reported as conflicts:
  rebase the docs, then go.

`bash scripts/plan.sh conflicts`, run 2026-11-07 on this branch, reported 6
conflicts and no UNKNOWN or DRIFT. It judges only the stories that can start
now, so it does not show the waves inside this epic, which `depends_on` keeps
apart:

- MT-106 + MT-149: MT-106's main-branch story file still says REVIEW, though
  PR #152 merged it. Clear in fact, once MT-106's close is recorded.
- MT-141 + MT-146, and MT-141 + MT-156: `components.md`, docs only.
- MT-142 + MT-150: `bench/__main__.py`.
- MT-146 + MT-149: `store/schema.py` and `store/project.py`. These are two
  migrations, so they go in two waves, and the second takes the next schema
  version.
- MT-146 + MT-156: `ui/workspace.py`'s caption line.

The pairs inside the epic that share files run as separate waves, never in
parallel:

- MT-147 + MT-149: `page_prompt.py`, `parse.py` and the adapters.
- MT-151 + MT-153: `clean/inpaint.py`.
- MT-152 + MT-155: `pipeline/bake.py`.
- MT-142 + MT-148: `bench/recall.py` and `acceptance.py`.

## Done when

On the development set, before and after the epic:

- S2 `spurious` falls by at least the fragment pieces and art regions MT-143
  counts.
- `recall` rises by the fragmented balloons MT-143 counts.

  *Reading of the two lines above, decided by the user on 2026-11-30 ("Yes,
  absolute"): the truth MT-143 counted against is gone, and the development
  set was rebuilt that day (truth sha256 `de46544a7a09cf57…`, 253 regions;
  MT-166 `## Notes`). The two lines are now judged on the rebuilt truth as
  absolute figures: S2 `spurious` is 0, and `matched` is at least 250 of 253.
  The wording above stands unchanged.*
- The worst residual ink is at or under `RESIDUAL_INK_MAX`, or each region over
  it is named with its cause in an audit.
- The bench's slip count is zero.
- Text is centred in its balloon: the six closed balloons MT-154 names
  (p064:1, p073:2, p075:6, p082:1, p082:2, p092:2) are re-measured at close,
  each found whole with its text centred as MT-154's AC-1 and AC-2 define
  (the user, 2026-11-19; MT-154 PO-3).
- No two set blocks' glyph boxes intersect inside one balloon: re-measured
  at close as MT-155's DV-4 defines, with its fixed placeholder English.
  Measured at MT-155's planning: 4 block pairs before (p063 4/5, p066 6/7,
  p075 7/8, p089 7/8), 0 after by the PO's reference of the rule
  (the user, 2026-11-19; MT-155 PO-5 and PO-11).
- A live run of the benchmark chapter, made once, after the last story and on
  the user's request, is reviewed by the user. They find no balloon translated
  twice, no art text typeset over, and no line in a neighbour's balloon.
- *Added 2026-12-08 (the user, answering MT-186's Q-3: "Stay open" - the
  epic stays open, with a line about the Japanese left in the balloons the
  live review named).* On one re-bake of the live run of the benchmark
  chapter, made after MT-188 closes, without a paid call and on the user's
  request, the user finds no Japanese left in the four balloons they named
  on 2026-12-08: p012 (the right lobe of the joined double balloon), p016
  (its upper lobe), p018 (the left lobe of the joined double balloon at
  the bottom left) and p020 (the scream set as "BEEP BEEP BEEP").

  *How this line is read (the Lead PO's, 2026-12-08).* It is judged by the
  user's eye on the baked pages, as the line above is, and by nothing
  else: MT-186 found no measure over truth polygons that reports all four
  (`docs/wiki/audits/MT-186-japanese-left-in-balloons.md`, "The bench: no
  measure is proposed"). Pages 3 to 58 stay held out: the re-bake is a
  look, and nothing seen on it sets a number in any story. Each balloon is
  answered on its own, and the line is met only when all four are.
  **p012, p016 and p018** are MT-188's aim; whether its rule clears them is
  a prediction until the re-bake. **p020 is MT-189's, and MT-189 is a
  spike** (updated 2026-12-08; the user, answering MT-188's Q-2: "File a
  detection story"). Its cause is different (no region reaches the う,
  which is one ink component with the balloon's outline; MT-186 H-1 and
  H-3, "not fixable in the cleaner"). The user decided on 2026-12-08
  (MT-186 Q-5, "Translate it") that the scream is speech, so the truth
  document gains a region there, which is the user's edit and is not yet
  made; until it is, no bench figure on p020 means anything. Finding the う
  is detection. MT-189 measures why no region reaches such lettering and
  whether one can without taking drawn art or the balloon's outline; it
  builds nothing, and the development set has no case of p020's kind
  (MT-189 `## Notes`, Q-1). So this line still cannot be met for p020 by
  any filed story: it can be met only by a follow-up MT-189's audit
  proposes and the user accepts, seen on the same one re-bake or a later
  one. If the audit's verdict is that nothing in reach finds the う, the
  question comes back to the user: p020 taken out of this line and named
  as a known miss, as p075's three balloons were on 2026-12-07.

  *Amended 2026-12-25 (the user, answering MT-189's Q-1: "Known miss").*
  **p020 is taken out of the line above and is a known miss.** The line now
  rests on p012, p016 and p018, and is met when all three are. MT-189 found
  the detector puts no box over the う, and expects no setting of its two
  thresholds to change that (expected from a like balloon; none was
  computed on p020;
  `docs/wiki/audits/MT-189-display-lettering-no-region.md`, Decided (4)).
  The scream is still speech to translate (MT-186 Q-5); a way for the user
  to add a missed region by hand (MT-189's Q-2: "yes") was tested outside
  this epic and taken out of version 1 by the user on 2026-12-25
  (EPIC-14; MT-194, MT-195), so p020 is erased and lettered in the image
  editor.

  *Met 2026-12-28 (the user, on the re-bake of 2026-12-25: "yes all
  gone").* The re-bake cleaned and baked a copy of the live run's project
  with the shipped code, without a paid call
  (`D:\bench\review\rebake-2026-12-25\`). The user found no Japanese left
  on p012, p016 or p018. They added, on p012's bottom right panel, that
  the size and spacing of the left balloon ("Run the Lactec wide open...")
  "isnt perfect, but its good enough": accepted as it is. No story is
  filed for it, and no number is taken from it (the page is held out).

- *Added 2026-12-08 (the user, answering MT-187's Q-7: "Add it").* On the
  development set, re-measured on the built code (MT-187 DV-4), fewer than
  91 typeset blocks use half or less of their fitting height (91 is the
  unbroken figure measured at MT-187's filing and planning), and the user
  has looked at MT-187's ten-balloon sheet with the 1.00-versus-1.10 counts
  beside it (MT-187 DV-5).

**How the first two lines are read (the Lead PO's reading, 2026-11-25;
confirmed by the user on 2026-11-25, after seeing MT-159's figures:
"Confirm").** MT-159's audit applies this reading and states it beside its
verdicts.

- *`spurious`.* MT-143 counts 89 fragment pieces and 17 art-text regions,
  which together are all 106 of the seed run's spurious regions. The line is
  read as a fall of at least 106.
- *`recall`.* MT-143 counts 18 fragmented balloons: 16 were missed, and 2
  were already matched by a whole region. Only the 16 can raise the matched
  count, so the line is read as a rise of at least 16 in `matched`, from 234.

## Closed 2026-12-28, with three lines not met

The user, shown the three lines below with their figures and asked whether
to accept them for version 1 and close the epic: **"Accept and close"**.
They are known shortfalls. The wording under "Done when" stands unchanged,
and no line is called met that is not.

| Line | Asked for | Last measured | Where |
|---|---|---|---|
| `spurious` | 0 | 27, without the model (14 pieces, 13 art-text regions); no paid run on the rebuilt truth | MT-166's audit, Decided |
| `matched` | at least 250 of 253 | 243, without the model | MT-166's audit, Decided; the same in MT-186 and MT-189 |
| Text centred in six named balloons | 6 | 4: p082:1 and p082:2 share one balloon and each sits in its own part of it | MT-159's audit, line 5 (2026-11-25); not re-measured since |

MT-166 found one join rule, which would bring back one balloon (243 to
244); it was not built. The rest need the detector to reach more, or the
bench to compare differently. Every other line is met, with the known
misses already named above: p020's scream and p075's three balloons.

## Stories (in the user's priority order)

Enablers:

- **MT-142** - the bench measures a development-use truth document when asked
  (`--development`), labels every line of the report as a development
  measurement, and still refuses it by default.
- **MT-143** (spike) - the development set: a truth document for a full
  episode outside pages 3-58, seeded from the detector, reviewed, and confirmed
  by the user. It records the baseline report and the fragment, art-text,
  residual and tall-region counts every later story moves.

1. Split balloons:
   - **MT-144** - *not built: folded into MT-145, the user's decision of
     2026-11-11* (see PO-1's amendment).
   - **MT-145** - pieces of one utterance come back as one region, stacked or
     side by side, decided by the gaps between them in one fence box.
   - **MT-158** (chore) - a small piece between two regions in one fence box
     joins all three, pinned by tests and documented (added to this list
     2026-11-25; it was cut after MT-145 and is DONE).
2. Art text:
   - **MT-146** - `art` is an exclusion reason the project file, the domain and
     the review row know (schema v13).
   - **MT-147** - the page answer names drawn art text, and those regions arrive
     excluded with no proposal.
   - **MT-148** - the bench counts an `art`-excluded region as not proposed
     (PO-3).
3. Line slips:
   - **MT-149** - each answer entry repeats its region's Japanese. A mismatched
     entry is recorded untranslated.
   - **MT-150** - the bench reports a slip count (U-3).
4. Cleaning:
   - **MT-151** - a region taller than the inpainter's window is cleaned at
     native resolution.
   - **MT-152** - a glyph the erase mask cuts is erased whole, inside a
     balloon.
   - **MT-153** - an erased glyph leaves no ghost on flat paper.
5. Typesetting:
   - **MT-154** - a closed balloon larger than the search window is found
     whole, so its text is centred.
   - **MT-155** - regions sharing one balloon are each set in their own
     part of it (conditional, PO-6; re-cut by the user, 2026-11-19).
6. Numbers:
   - **MT-156** - a proposal whose numbers differ from the Japanese says so in
     review.

Closing:

- **MT-159** (spike) - every "Done when" line measured on the development
  set after the last story, and each region still over `RESIDUAL_INK_MAX`
  named with its cause in an audit (the user, 2026-11-18; MT-153 PO-5).

After the closing audit (filed 2026-11-25 from MT-159's audit,
`docs/wiki/audits/MT-159-epic-13-done-when.md`; the user accepted these
three of its six candidates and declined the other three):

- **MT-166** (spike) - why twelve fragmented balloons on the development set
  are still split, and whether a rule can join them. They are what keeps
  the first two "Done when" lines not met.
- **MT-167** - an art mark on text inside a closed balloon is not applied,
  and the balloon stays in review (p075's three hand-lettered balloons).
  **Closed, not built (2026-12-07, the user's decision):** neither a
  page-only balloon test nor a region-only second call separated the three
  balloons from drawn art text; moved to `docs/backlog/parked/MT-167.md`, and
  the three p075 balloons stay a known miss.
- **MT-168** - a long dash the erase mask covers at both ends is erased
  whole (the stroke left on p082's cleaned page).

After the EPIC-07 mutation audit (filed 2026-12-06,
`docs/wiki/audits/EPIC-07-2026-12-06.md`, survivors SL12 and SL10):

- **MT-181** - tests only: a slip onto an OCR-empty region is counted, and
  an empty proposal still separates its neighbours. Here, not in EPIC-07,
  because `bench/slip.py` and its rule are MT-150's.

After the live run (filed 2026-12-08 from the user's review of it,
`docs/wiki/audits/EPIC-13-live-run-2026-12-07.md`; the user's decision on
its two defect clusters: "File both"). Both are outside line 7's three
failures, and line 7 stays met. They are here because each is a sentence
of this epic's Goal ("at a size that fits", "No Japanese is visible beside
it") that the review of the benchmark found not yet true:

- **MT-186** (spike) - why Japanese is left in four balloons of the live
  run (p012, p016, p018, p020), why the bench's residual measure flagged
  only two of them, and what rule and what measure would catch it. A spike
  because nobody has looked at the cause and a light look at the
  development set did not reproduce it.
- **MT-187** - English fills a tall narrow balloon instead of shrinking to
  its longest word: a word may break, with a drawn hyphen, where that lets
  the block be set larger. It reverses the design's "never break a word",
  which the user allowed on 2026-12-08 (MT-187 Q-1 "Yes, when it helps",
  Q-2 "Proper hyphenation"); the rule is `typeset-font.md` §7.1. Planned
  2026-12-08. No "Done when" line above reads a size: the user looks at a
  sheet of the ten most changed development balloons before the PR (MT-187
  DV-5), and whether this epic gains a line for it is MT-187's Q-7.

After MT-186's audit (filed 2026-12-08,
`docs/wiki/audits/MT-186-japanese-left-in-balloons.md`, follow-up FU-1; the
user's answers to its questions: Q-3 "Stay open", Q-4 "Reopen", Q-5
"Translate it"). Q-4 reopens the decline of 2026-11-25 of MT-159's
candidate 5, the inpainter's strokes inside an erased balloon:

- **MT-188** - a balloon's erase stays on the flat fill when only its own
  glyphs break the ring: ruby the mask cuts, or a last glyph in two
  halves, no longer sends the whole balloon to the inpainter. Aimed at the
  cause of p012, p016 and p018. Its planning starts with a derivation on
  the development set, because the one rule MT-186 measured (CR-1) is
  predicted to change none of the three; if no rule passes the non-text
  control there, it is not built. p020 is not its to fix (see the "Done
  when" line of 2026-12-08). FU-2 (text a pixel or two outside a mask) and
  FU-3 (the bench reads residual ink per erased stored region) are not
  filed.
- **MT-189** (spike; filed 2026-12-08 on the user's answer to MT-188's
  Q-2, "File a detection story") - why no region reaches display
  lettering drawn into a balloon's outline (p020's scream, which the user
  decided is speech), what would make one reach it, what that costs in
  drawn art newly taken, and whether such lettering can be erased without
  the outline. Its output is an audit; it changes no code. *Planned
  2026-12-24:* it is derived on five pages of the same series that hold
  cries and yawns brushed into balloons (found by the orchestrator, and
  approved by the user on 2026-12-24: "Yes, use all five and start
  MT-189"), beside the development set, which has no lettering of this
  kind that no region reaches. It measures one fixed grid of detector
  settings and no other rule, and reads p020 once, with the detector
  alone (the user, 2026-12-08: "Yes, diagnosis only"). The truth region
  on p020 is the user's own edit.

After MT-188's planning (2026-12-09; the user's answers to its Q-4 to Q-7:
"Build, lower the bar", "Lettering, not art", "Yes, widen it", "File it,
after MT-188"):

- **MT-188, as planned.** The derivation found one rule that passes every
  non-text control on the development set. It moves the text regions with
  a remnant from 10 to 9, not by the two or more the story first asked
  for, and the user chose to build it on what it does inside the nine
  mask components it changes (86 px of ink left as shipped, 0 with the
  rule). The rule also takes a glyph the mask's dilation cuts and no raw
  mask touches, which reverses one sentence of MT-152 for this rule only.
  With that, the story's written prediction is that p012, p016 and p018
  are cleared, each less than surely; it is a prediction until the
  re-bake.
- **MT-190** (spike; filed 2026-12-09 on the user's "File it, after
  MT-188") - why scan dirt in the ring keeps a balloon's erase off the
  flat fill, and what rule would not. On the development set 159 of 342
  mask components go to the inpainter, and 89 of those have no ink in the
  ring at all: grey specks hold them there. It classifies what the rings
  hold, counts the marks each class leaves, and prices at most two
  candidate rules by the outline, frame and tone they would paint over.
  Its output is an audit; it changes no code. It runs after MT-188.
  *Planned 2026-12-23.* The 159, 342 and 89 above were measured before
  MT-188's rule. On the cleaner as merged, without the model, planning
  counted 150 of 342 on the model path and 85 of those with no ink in
  the ring; the spike measures them again on its own run. It meets no
  line of "Done when" (MT-190 `## Notes`, PO-1): it builds nothing.

After MT-190's audit (2026-12-23; the user's "Yes" to its Q-2, option (a)):

- **MT-191** (spike; filed 2026-12-23) - why lettering larger than 71 px
  is left partly outside the erase mask, and what would take it whole.
  MT-190's audit traced one remnant to it: on p084 one glyph of 81 x 74 px
  has 6 of its 1,374 ink pixels outside the mask and a mark of 75 px; the
  one other such glyph found on the 46 pages is not cut and has no mark.
  That the size limit of MT-152 is the cause is inferred, so the spike
  settles the cause first, counts how often oversized lettering occurs,
  and prices at most two rules by the marks removed against the art
  erased, with MT-152's five named negatives as the control. Its verdict
  may be "not worth building". Its output is an audit; it changes no
  code. It runs after MT-190. MT-190's scan-dirt rule is closed as its
  audit recommended, with nothing built.
  *Planned 2026-12-23.* The sizes above are MT-190's marks. Counted as
  ink components at planning, without the model, the mask touches 67
  components over 71 px on the 46 pages, 31 of them wholly inside it, and
  one is cut by a few pixels (p084 `1146,420 81x73`, 6 of 1,374); the
  spike measures them again on its own run. It meets no line of "Done
  when" (MT-191 `## Notes`, PO-1): it builds nothing.

After MT-191's audit (2026-12-24; the user, asked "Should hand-drawn sound
effects inside balloons be cleaned and translated?": "Yes, file the
study", its Q-2, option (a)):

- **MT-192** (spike; filed 2026-12-24) - why a letter stroke joined to an
  outline is left on the cleaned page, and how often. MT-191's audit saw
  five balloons on three of the 46 pages (p061 three times, p066, p097)
  where a stroke of a hand-drawn sound effect runs into the balloon's
  outline or a black background and stays on the cleaned page; it looked
  at seven holders only, its marks count outline that belongs, and in one
  balloon the cleaner also drew a streak that is not on the source. The
  spike has an eye that knows no result class every holder and mark each
  stroke on the source, counts what is left as letter and as outline,
  says for each balloon whether the join, another test of the mask or the
  detector's region leaves it, and cleans each once with the marked
  stroke in the mask, to learn whether the streak follows from the cut
  and what the best possible mask would get. It states no candidate
  rule: MT-191 found that taking a whole component cannot do this, and
  whether a spike of candidates follows is the audit's verdict (`not
  worth building` and `not derivable on this set` are allowed). Its
  output is an audit; it changes no code. It runs after MT-191. Sound
  effects drawn into the art outside balloons stay untouched, as the
  Goal and the brief's section 5 say; the user's yes is for those inside
  a balloon. MT-189 is its neighbour (lettering no region reaches); the
  line between them is in MT-192's `## Out of scope`. It meets no line
  of "Done when": it builds nothing.
  *Planned 2026-12-24.* Counted without the model on MT-191's copy, as an
  expectation the spike re-measures: the eye is shown 58 pieces of the
  erase mask, the 54 that hold an oversized component and four more that
  hold cut ink of smaller ones; no truth region lies on any of the five
  balloons MT-191 saw, so the bench does not see them today; and with the
  planner's own marking, the プ on p061 cut free of its outline is still
  109 x 91 px, over the 71 px limit, so the join is not expected to be
  the whole cause there. The Goal's sentence of 2026-12-24 still has no
  line under "Done when" (MT-192 `## Notes`, PO-1); whether it gets one
  is the user's, after the audit.

After MT-192's audit (2026-12-24; the user, asked "File the second study,
to look for a rule that finds these strokes?": "Yes a second study", its
Q-1, option (a)):

- **MT-193** (spike; filed 2026-12-24) - can a rule find the letter
  strokes left in a balloon, and what would each candidate cost. MT-192's
  audit found six balloons on four of the 46 pages where lettering is one
  piece of ink with an outline and letter is left on the cleaned page,
  five of them hand-drawn sound effects on three pages and three of those
  one phone ringing; a seventh, p075's カチャ, shows the same lines left
  with no join. The cause is the same in all six: the join, and behind it
  the size test or the paper ring of `_glyphs_touched`. With the stroke
  marked by hand and added to the mask the letter left goes from 2,587 px
  to 14 px, but no rule finds that stroke. This spike states at most
  three candidate rules in full before any is run, and reports for each
  what it finds on the six and on p075's balloon, what ink it takes in
  the 51 other places and elsewhere on the 46 pages, and what it costs
  the outline on the cleaned page, read against the hand-marked clean.
  The pass conditions are fixed in the story before anything is measured.
  Its verdict is one of `a candidate, with its numbers and what it
  costs`, `no rule is worth building` or `not derivable on this set`. Its
  output is an audit; it changes no code. It runs after MT-192. **The
  sample is small and the story says so wherever a number stands:** any
  rule is shaped on these balloons and judged on the same ones, through
  one reader's markings. It meets no line of "Done when": it builds
  nothing, and the truth document has no region on the five sound-effect
  balloons, so no bench figure would move. Three questions for the user
  are in MT-193's `## Notes` (Q-1 to Q-3). Standing as defaults the user
  was told of and did not object to, not as approvals: truth regions for
  the five are added only when a fix is planned, and MT-189's planning
  reads MT-192's audit first and still needs the user's scream pages.

## Deliberately not in this epic

- Translating, labelling or redrawing signs and sound effects: EPIC-12 (v2).
- Name readings and what the consistency pass may overwrite (U-2).
- Horizontal-text merging. p023's receipt is horizontal, and
  `merge_columns`' axis is a parameter the pipeline never sets. That is its
  own story if the development set shows it matters.
- Retraining or replacing the detector, or changing `MASK_THRESHOLD`,
  `BOX_CONFIDENCE` or NMS.

  *Amended 2026-12-08 (the user, asked what happens to p020 after deciding
  its scream is speech: "File a detection story").* One piece of detector
  work is now in this epic: MT-189, a spike on why no region reaches
  display lettering drawn into a balloon's outline. It measures and
  builds nothing. The line above still stands for what may be *built*
  here: retraining or replacing the detector, and shipping a different
  `MASK_THRESHOLD`, `BOX_CONFIDENCE` or NMS, stay out. MT-189 may measure
  at other values and must label them so; if its audit finds that only
  such a change reaches the lettering, that is put to the user and is not
  this epic's to build without their say.
- Re-detecting projects made before these stories. Their regions stay as
  stored until the user runs again on a fresh project.
