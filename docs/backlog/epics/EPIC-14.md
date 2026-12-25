---
id: EPIC-14
title: Mark a missed bubble by hand - the user draws it, the app reads, cleans and letters it
status: draft
release: undecided
stories: []
---

*Drafted 2026-12-25 by `lead-po` (Claude Fable 5.2, `claude-fable-5-2`), as a
first scoping pass. **This is a draft: no story is cut, nothing is built, and
three questions below are the user's to answer first.** The user said yes on
2026-12-25 (MT-189's Q-2) to planning this "as its own piece of work outside
EPIC-13", having been told that it adds to what was agreed for version 1,
takes more than one story, leaves some outlines to touch up, and that reading
brushed lettering is untested. They have not said whether it belongs in v1 or
how it should work. Source: `docs/wiki/audits/MT-189-display-lettering-no-region.md`
(Decided (3), FU-1, Q-2).*

*Every claim about the code below says whether it was **seen** (read in the
file at the line named, on branch `backlog/mark-a-balloon-by-hand`) or
**inferred** (reasoned from what was seen, not run). Nothing was run: no
detector, OCR, cleaner or paid call, and no test.*

## How this draft is kept off the board

As EPIC-12: `stories: []`, no file under `docs/backlog/stories/` names
`epic: EPIC-14`, and the story sketches below carry letters, not ids, so
nothing here can be started by accident. `status: draft` and
`release: undecided` are labels for the reader; no script reads them.

## Goal

When the app misses a bubble, the user can point it out on the review screen
and get the same result as for a bubble the app found: the Japanese is erased
from the page, an English line sits in the list beside the page, and "Render
pages" letters it. The user does not go to their image editor to erase and
letter that bubble by hand, which is the work the product exists to remove
(`product-brief.md` §1).

What the user must be able to count on:

- marking a bubble changes nothing about any other bubble on the page - not
  its line, not an edit already made, not its number in the list;
- marking a bubble spends no money unless the user asks for a translation,
  and then they are told the cost first;
- a mark made by mistake can be undone, and the page comes out there as
  drawn.

## Why

MT-189 measured that the detector misses some lettering outright (three of
seven brushed cries on five pages of the same series) and that no setting of
its two thresholds finds them. It also measured that *given* a region over
such lettering, the shipped cleaner removes the lettering in 4 of 4. So for
this kind of miss, finding is what fails and erasing is not. A hand mark is
the one route measured there that reaches it, and it does not depend on the
detector, so it serves every miss, not only brushed cries: p020 of the
benchmark chapter (a known miss in EPIC-13 since 2026-12-25), p075's three
balloons (known miss since 2026-12-07), and whatever the next chapter misses.

The same audit is the reason for the spike below. Its regions were drawn
carefully from marks along the strokes, with a 6 px margin, and even so the
balloon's outline came back whole in one of three; the same regions grown a
further 12 px lost about five times as much other ink (429 to 2,320 px and
379 to 1,740 px). A user draws a rough shape, quickly. Nobody has measured
what a rough shape costs, and nobody has tried the shipped OCR on this
lettering (the audit's "What was not checked").

## The flow, as recommended

Each step names the question or default that could change it.

1. **The user is on the review screen** with a page showing and sees a bubble
   with no marker on it.
2. **They choose "Mark a bubble"** (a visible button by the page, with a
   shortcut; the Lead Designer places both). The page area goes into a
   marking mode: the pointer changes, and a drag now draws instead of moving
   the page. `Esc` leaves the mode with nothing changed. Marking is not
   offered while a run is on.
3. **They draw round the lettering**, keeping inside the bubble's outline
   (the shape is Q-2; the recommendation is a freehand loop).
4. **On release the app makes a bubble from the shape.** It takes the dark
   strokes inside the shape, grown by a few pixels, as what to erase - not
   the whole shape, so paper and art inside a loose loop are left alone
   (default D-3; the spike decides the exact rule). The new bubble becomes
   the **last** bubble of the page, with the next number (D-1).
5. **Without any paid call, and within seconds, the app reads the Japanese in
   the marked area and cleans the page again** so the lettering is gone
   (D-4). The list is briefly busy for that page; nothing else is touched.
6. **The new line appears at the end of the list, selected, with its editor
   open.** The user types the English. That costs nothing (Q-3).
7. **If they would rather have the machine's proposal,** the line carries
   "Translate this line". It says what the call costs before it makes it,
   makes one call for that one line, and writes only that line (Q-3; built
   after the free path, and only if the spike shows the OCR reads such
   lettering).
8. **"Render pages" letters it like any other line.**
9. **A mark made by mistake is undone with the existing "Remove"** (`Ctrl+E`):
   the bubble is left out and the page comes out there as drawn (D-5). To
   change a mark's shape the user removes it and marks again.

## What exists already, and what is missing

### Exists (seen)

- **A region is a polygon, a page-sized 1-bit PNG mask, a confidence and a
  kind**, validated where it is built: `src/mangatl/domain/region.py:55`
  (`RawRegion`; the ring is closed, at least four vertices, non-negative
  `int`s). Nothing in the type says a detector made it.
- **The cleaner erases what the masks say.** `clean/mask.py:150`
  (`erase_mask`): the union of the regions' masks, grown over glyph-sized ink
  it touches, dilated 2 px. `clean/page.py:33` binds it to the inpainter.
  `pipeline/clean_stage.py:63` hands it the included regions of the page
  from the store and writes the image with the reading indices it erased.
- **The OCR reads a crop of the polygon's bounding box**, padded 4 px and
  stretched to 224 x 224: `ocr/preprocess.py:79` (`crop_for_region`),
  `ocr/page.py:59`. It takes any list of regions, so one region can be read
  alone. It is local and free.
- **A line can be typed with no proposal behind it.** `store/lines.py:104`
  (`commit_line`) writes `final_en` and the status for any region that has a
  `line` row and is not removed; it refuses only a region with no row
  (`:134`, "OCR has not run"). `domain/line.py:120` (`effective_text`) shows
  the typed text, and `pipeline/bake.py:357` sets any line that is not
  `failed` and has text. So "type the English, pay nothing" needs no new
  mechanism once the region has a line row.
- **The typesetter fits a line into the bubble it finds on the cleaned page
  around the region's polygon**: `pipeline/bake.py:338` (`_set_blocks`),
  `typeset/interior.py:95` (`bubble_interior`). It takes any polygon.
- **Remove and Restore exist**, for any region:
  `store/project.py:1079` (`set_excluded`), `ui/workspace.py:1765`
  (`_on_exclusion_toggled`), and the bake puts the source back over a removed
  region the image erased (`pipeline/bake.py:386`, `_restore_excluded`).
- **The translator's seam takes any list of lines for a page**:
  `pipeline/translate_stage.py:299-310` builds `sent` from the included
  regions and `apply_answer` (`:169`) maps the answer back through
  `included`. `store/project.py:283` (`_UPDATE_PROPOSED`) writes only the
  rows the answer names. *Inferred:* a call that sends one line and maps it
  back to one reading index writes that one row and no other.
- **A "Retry line" button exists on a `failed` row and is connected to
  nothing**: `ui/workspace.py:716-717` ("PO-4: nothing is connected to it
  yet").
- **The app's own cost estimate for a page call**: $0.04 on
  `gemini-3.1-pro-preview`, $0.07 on `claude-opus-5`
  (`domain/budget.py:25-27`, `:93`). *Inferred:* a one-line call costs at most
  about that, since it sends the same page image and less text; it was not
  priced.

### Missing (seen, unless marked)

- **Nothing can add a region.** `Project.write_regions`
  (`store/project.py:987`) replaces a whole page's regions and has one
  caller, `pipeline/detect_stage.py:101`. It numbers regions by position,
  deletes the page's cleaned image (`:1024`) and deletes every row past the
  new count (`:1040`).
- **A region has no identity but its position.** `region` is unique on
  `(page_id, reading_index)` (`store/schema.py:324`); `line` hangs off
  `region.id` (`schema.py`, `line.region_id`); the cleaned image's `erased`
  list and the `correction` table (`schema.py:289-293`) hold reading indices;
  the review screen addresses a line as `(page, reading index)`
  (`domain/line.py:84-93`, `ui/workspace.py:1404`). *Inferred:* inserting a
  region in the middle means renumbering rows and remapping every one of
  those; appending at the end touches none of them. That is default D-1.
- **Nothing records who made a region.** The `region` table
  (`schema.py:314-324`) has `excluded` (why it is out) and no column for its
  origin. The bench (`bench/recall.py:58-66`, `bench/acceptance.py:94-101`)
  scores every stored region that the pipeline did not set aside, and
  `apply_answer` marks any included region `art` when the model says so
  (`translate_stage.py:196-198`). *Inferred:* without an origin, a hand mark
  would be counted as the detector's find in the bench, and the model could
  remove a bubble the user had just marked.
- **No stage can run for one page or one region on request.** The runner
  walks every page (`pipeline/runner.py:127`, `:206`, `:252`) and skips by
  each stage's own `is_done`, which is page-level: "has any line"
  (`ocr_stage.py:85`), "has any proposal" (`translate_stage.py:332`), "has a
  cleaned image" (`clean_stage.py:76`). *Inferred:* after a region is added
  to a finished page, "Run again" would clean the page again and would
  neither read nor translate the new region. `write_lines` also refuses a
  result list that is not the whole page (`store/project.py:1208`, strict
  zip), so one region's line cannot be written through it.
- **Nothing builds a mask from a shape.** The only maker of a mask is the
  detector's post-processing (`detect/postprocess.py:266`,
  `regions_from_detection`; the 1-bit PNG encoder is its private
  `_encode_one_bit_png`, `:404`).
- **The canvas draws nothing.** `ui/canvas.py:512-538`: a press and release
  at one point selects, a drag pans (`:196`, `ScrollHandDrag`; `:524`).
  Its signals are click, hover, edit and selection step (`:176-184`).
- **The window has no way to get the local models without a translation
  provider.** `RunSetup` (`ui/run.py:118`) offers `build_stages`, which in
  the app selects a provider first and refuses with no API key
  (`app.py:225-244`). A mark must work with no key.
- **The page prompt lists regions by number and text, with no position**
  (`translate/page_prompt.py:185`). *Inferred:* for a marked region whose
  Japanese the OCR could not read, the model is not told where on the page
  to look, so a paid call for it rests on the OCR reading something useful.
- **Design.** `components.md` §3, §4 and §5, `accessibility.md` A-07 and
  `layout.md` describe no drawing on the page. A-07 requires every action of
  the review loop to work from the keyboard alone; a freehand loop has no
  keyboard form. That needs the Lead Designer before any screen story.

## Recorded defaults (the Lead PO's; each is open to the user)

- **D-1 - A marked bubble is appended as the page's last bubble.** Its number
  is the next free one, and every existing bubble keeps its number, its line
  and its edits. Putting it where it falls in reading order was set aside for
  now: it renumbers the page under the user and means remapping every stored
  reading index (see "Missing"). Cost: the new line is at the end of the
  list, not where it is read.
- **D-2 - A stored region says who made it** (`detector` or `user`; one new
  column, one schema step). The model's "this is art" answer never removes a
  user's bubble, and the bench reports hand-added regions on a line of their
  own without counting them as found, matched or spurious: S1 and S2 measure
  the pipeline. p020 stays a known miss in EPIC-13 whatever the user marks.
- **D-3 - What is erased is the dark strokes inside the shape, grown a few
  pixels; never the whole shape.** This is the nearest thing a rough shape
  can give to the careful marks MT-189 used. The growth and the darkness
  level are the spike's to fix, on pages outside the benchmark chapter.
- **D-4 - The local steps run at once, for that page only**: read the new
  region, clean the page again. No paid step runs by itself, ever. The page's
  cleaned image is dropped in the same write that adds the region, so a crash
  in between leaves the page uncleaned (it renders as drawn and "Run again"
  cleans it), never English over Japanese.
- **D-5 - Undo is the existing Remove.** No region is ever deleted; a removed
  mark stays in the list as removed, like any removed bubble.
- **D-6 - A marked bubble is stored as kind `bubble`**, so the typesetter
  looks for the balloon around it, as it does for a detected bubble.
- **D-7 - The app does not judge where the user marks.** A mark on a sign or
  a sound effect outside a balloon would be erased and lettered like speech,
  and cleaning art is what `product-brief.md` §5 warns against. The copy
  says "bubble"; nothing enforces it. Labelling art text stays EPIC-12.
- **D-8 - A mark is not kept when its page's scan changes or the page is
  detected afresh**: `refresh_from_source` and `write_regions` replace the
  page's regions (`store/project.py:1400`, `:1040`), the rule for every
  region column (`architecture.md` D14, "Lost").

## Proposed stories, in order (sketches; none is cut)

Letters, not ids. Each is one RED to GREEN cycle unless marked spike.

**First, because the rest is wasted if it fails:**

- **A (spike) - A rough mark, the shipped cleaner and the shipped OCR.** On
  MT-189's five pages outside the benchmark chapter, for the balloons it
  cleaned with an added region (S1, S2, S5, S6), with its careful marks as
  the reference and its counts as the method. Rough shapes are drawn once
  and frozen before any clean: a box and a loop per balloon, then each grown
  in fixed steps to see how fast looseness costs. Each is turned into a mask
  two ways - the whole shape, and the dark strokes inside it grown - and
  cleaned with the shipped cleaner. Then the shipped OCR reads each shape's
  crop, beside a reading of the lettering made from the picture and labelled
  as such. No paid call. Output: an audit, with a verdict rule written
  before the first run: which shape and which mask rule go to build, how
  loose a shape may be, and `reads` / `does not read` for the OCR. If every
  rough form costs clearly more outline than the careful marks did on all
  three outlined balloons, the epic comes back to the user before anything
  is built. *Depends on:* nothing. *Decides:* D-3, the answer to Q-2 if the
  user leaves it to the measurement, and whether I and J are worth building.

**Then the free path: mark, clean, type, render.**

- **B - The store can append one region to a page, marked as the user's.**
  The origin column and its migration; one write that adds the region last,
  gives it a line row, and drops the page's cleaned image; every other row
  unchanged. *Depends on:* A's verdict to go ahead.
- **C - The pipeline leaves a user's bubble to the user.** The model's art
  answer does not remove it. *Depends on:* B.
- **D - The bench reports hand-added regions on their own line** and counts
  them nowhere else. *Depends on:* B.
- **E - A region from a drawn shape.** Page image and a ring in, a valid
  region out, by A's mask rule; a shape with no lettering in it is refused
  by name. Pure logic over arrays, no model. *Depends on:* A, B.
- **F - Mark one page: read, append, clean again.** One pipeline function
  for one page and one shape, with only local tools in its signature, so
  "no paid call" is a property of the function and not of its caller.
  *Depends on:* B, E.
- **(Lead Designer, before G: design notes)** - the marking mode, the
  pointer, the shape while it is drawn, how a hand-added marker looks, where
  "Mark a bubble" sits, its shortcut, the busy state, the keyboard form of
  drawing (A-07) or the recorded exception, and the copy. Not a story; G
  and H cannot be planned without it.
- **G - The page area has a marking mode.** In it a drag draws and reports
  the shape in page pixels; `Esc` leaves; outside it nothing changes.
  No store. *Depends on:* the design notes.
- **H - A drawn shape becomes a bubble with a line.** The window runs F off
  the main thread with local models and no key, shows the page busy, then
  the new line last, selected, with its editor open; every refusal is said
  in words; not offered during a run. *Depends on:* F, G.
- **I - The line of a hand-added bubble says what to do.** Until it has
  English it reads as waiting for the user's line, not as a failure of the
  machine. *Depends on:* H.

**Then the paid step, only if the user wants it (Q-3) and A says the OCR
reads such lettering:**

- **J - Translate one line.** One call for one region through the existing
  translator seam: the budget guard first, the bill recorded before the
  proposal, and only that line written. *Depends on:* B, C.
- **K - "Translate this line" on the row,** stating the cost before the
  call. *Depends on:* J, H.

## Questions for the user

Only these change what gets built.

- **Q-1 - Is this in version 1, or after it?**
  (a) **Recommended: the free path in version 1, the paid button after.**
  Stories A to I: you mark, the app cleans, you type the English, it is
  lettered. About nine stories and a design pass on top of what EPIC-13
  still has open; version 1 arrives later by that much.
  (b) After version 1. Version 1 ships with missed bubbles left as drawn,
  for your image editor, as the brief says today. The spike (A) can still
  run now, since it is cheap and tells you whether this is worth having.
  (c) All of it in version 1, the paid button included (A to K).
  *Why (a):* a missed bubble is the full manual job the tool exists to
  remove, there is no deadline, and the free path does not depend on the
  one thing nobody has tested (whether the OCR reads brushed lettering).

- **Q-2 - What do you draw?**
  (a) **Recommended: a loop,** freehand round the lettering. It can follow a
  spiked or round bubble and stay off its outline, which is what MT-189
  found matters. It asks a little care, and it has no keyboard form.
  (b) A box, dragged corner to corner. Fastest to draw and to build, and it
  can be done from the keyboard. In a round bubble a box that covers the
  lettering usually covers some outline too, and outline inside the box is
  erased with the lettering.
  (c) A click on the lettering, and the app takes the strokes it touches.
  Quickest of all, and wrong for the very case that started this: p020's
  lettering is joined to its outline, so one click would take the outline.
  *Either way* the spike measures the box and the loop side by side before
  anything is built; if the box turns out as clean, it is the simpler build
  and I would switch.

- **Q-3 - Where does the English for a marked bubble come from?**
  (a) **Recommended: you type it, and a "Translate this line" button is
  there when you want the machine's.** Typing is free. The button makes one
  call for that one line - at most about what one page costs, $0.04 on
  Gemini and $0.07 on Claude by the app's own estimate - says so first, and
  touches no other line. The button is built after the free path, and only
  if the spike shows the app can read such lettering at all.
  (b) You type it, always. No paid call exists for a marked bubble. Smallest
  build; for a bubble you cannot read you would look the line up yourself.
  (c) The whole page is translated again whenever you mark a bubble. Not
  recommended: it costs a page call per mark, and every proposal on the page
  is replaced, so a line you had accepted without editing would change under
  you. Lines you typed yourself would be kept.

## Out of scope

- Moving, resizing or redrawing a mark, and growing a bubble the detector
  found in part. A wrong mark is removed and drawn again.
- Putting a marked bubble into reading order (D-1), and deleting a region.
- Any control over where or how the English is set. `product-brief.md` §5,
  "No typeset editing", stands: a mark says where Japanese is, not where
  English goes.
- Protecting a bubble's outline better than the shipped cleaner does. Where
  a mark costs outline, the user redraws that outline in their editor.
- Signs and sound effects outside bubbles: EPIC-12 (v2). D-7.
- Any change to the detector, its thresholds, the OCR model or the cleaner's
  rules.
- Marking during a run, and marks in the batch path.
- Wiring "Retry line" for lines the machine failed on. J makes it possible;
  whether to offer it there is a separate decision.
- Telling the model where a marked bubble is (a crop or coordinates in the
  request). It would change the question every recorded answer was given
  under, and is only worth raising if A says the OCR does not read.

## Risks

1. **A rough shape may cost the outline, or leave lettering.** The only
   evidence is for careful marks: outline whole in one of three, and five
   times the loss at 12 px looser. *Tested first, by A,* before any product
   code.
2. **The OCR may not read brushed lettering.** Never tried. If it does not,
   the paid step is of little use for these bubbles and J and K are dropped;
   the free path is unaffected, which is why it is built first.
3. **Stored numbers.** Every stored reference to a bubble is its position on
   the page. Appending is safe by construction; anything later that reorders
   must remap the cleaned image's list and the corrections, and B's tests
   should pin "every other row unchanged" by reading them all back.
4. **Scope.** The brief says the review screen edits lines only and that
   anything not listed is not in v1. This epic needs the amendments below
   before a story leaves planning.
5. **Keyboard.** A-07 has no exception today; a loop needs one written down
   by the designer, or a keyboard form.
6. **The first mark may be slow.** *Inferred, not measured:* the local
   models have to be loaded before the first mark of a session.
7. **A mark over or beside a detected bubble** shares that balloon with it;
   the typesetter then splits the balloon between two lines. Not examined
   beyond reading `_set_blocks`.
8. **A second clean of a page** is expected to leave the other bubbles as
   they were: MT-189 cleaned three pages twice and found 0, 0 and 1 px of
   difference. Not re-measured here.

## What the brief and the wiki would need (not changed by this draft)

- `product-brief.md` §4, feature 4: the review screen is "the only editing
  surface" and edits lines; add that the user may mark a bubble the app
  missed. §4, feature 2: detection is the app's, with the user's marks
  beside it. §5, "No typeset editing": a clarifying line that a mark is not
  typeset control. §5, the art-text bullet: a line for D-7. §7 S2: a line
  that hand marks are not counted (D-2).
- `architecture.md` D9 ("edits text only"), D14 and §4 (the origin column,
  the append), §2 (`detect` also turns a drawn shape into a region), §6 (a
  per-page command beside `start_run`).
- `docs/wiki/design/`: `components.md` §3, §4, §5; `accessibility.md` A-07;
  `layout.md`. The Lead Designer's.
- `docs/backlog/epics/EPIC-13.md` already points here ("planned outside
  this epic").

## Done when (draft; fixed when the questions are answered)

On a page outside the benchmark chapter where the app missed a bubble, the
user marks it, types a line, renders, and finds on the rendered page no
Japanese in that bubble and their English set in it; every other line of the
page reads as it did before the mark; and the ledger shows no call they did
not ask for.

## What this draft did not check

- Nothing was run. Every "inferred" above is reasoning from the source.
- The UI modules were read for their entry points, not line by line:
  `ui/workspace.py` (regions, re-run, removal), `ui/canvas.py` (input),
  `ui/run.py`. `ui/line_editor.py`, `markers.py`, `badges.py` and
  `link.py` were not read beyond their signatures, so whether a `failed`
  row's editor opens for typing today was not confirmed in the widget.
- `typeset/` beyond the signatures of `interior.py` and `fit.py`;
  `clean/inpaint.py` beyond its constants; `translate/gemini_batch.py`,
  `pipeline/batch.py` and `pipeline/consistency.py`.
- What a one-line call really costs, and whether the model would answer for
  one line as it does for a page.
- How MT-189's marks were turned into regions, beyond the audit's words and
  the head of its `mark.py`.
- The design documents were read in the sections named, not whole.
