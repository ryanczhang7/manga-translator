---
id: EPIC-14
title: Mark a missed bubble by hand - the user draws it, the app reads, cleans and letters it
status: parked
release: none
stories: [MT-194, MT-195]
---

## Taken out of version 1 (2026-12-25)

**The user's decision, on MT-195's Q-1: "Take it out".** Marking a missed
bubble by hand is not in version 1 and is planned for no later release.
The user was told before MT-195 that a failure means stop.

- **MT-194:** boxes and loops drawn across the outline cost most of it, and
  the app read none of the seven brushed lines.
- **MT-195:** loops kept inside the outline came out `stop`. Erasing with
  a thin rim leaves lettering on all four balloons. With the wide rim one
  balloon passed and three failed, all four narrowly, on an agent's loops.
  What a person's own loop would do was never tested.
- **What stays manual:** a bubble the app misses whole is erased and
  lettered in the image editor.
- **MT-194's Q-2** (drop "Translate this line") falls away with it.
- **Sketches B to K are not to be cut**, and nothing of this epic was built.
  The brief's amendments of 2026-12-25 are withdrawn (`product-brief.md`
  §4, feature 4), and EPIC-13's p020 entry says so.

*Everything below is the plan as it stood before this decision, kept as a
record. Where it says "version 1", "accepted" or "open", this section
stands instead.*

*Drafted 2026-12-25 by `lead-po` (Claude Fable 5.2, `claude-fable-5-2`), as a
first scoping pass, after the user said yes on 2026-12-25 (MT-189's Q-2) to
planning this "as its own piece of work outside EPIC-13", having been told
that it adds to what was agreed for version 1, takes more than one story,
leaves some outlines to touch up, and that reading brushed lettering is
untested. Source: `docs/wiki/audits/MT-189-display-lettering-no-region.md`
(Decided (3), FU-1, Q-2).*

*Accepted by the user on 2026-12-25, the same day, by a second `lead-po`
dispatch's record (Fable 5.2, `claude-fable-5-2`) of what the orchestrator
relayed. The user's words: **"Free part in v1, typing with the optional
button."** The free path is version 1 work; the paid button comes later
and only if the test shows the app can read this lettering; loop or box is
left to the test. "The user's answers" below has each answer and what was
not asked. The first story, the test, is filed as MT-194. Nothing else is
cut and nothing is built.*

*Every claim about the code below says whether it was **seen** (read in the
file at the line named, on branch `backlog/mark-a-balloon-by-hand`) or
**inferred** (reasoned from what was seen, not run). Nothing was run: no
detector, OCR, cleaner or paid call, and no test.*

## What is on the board, and what is not

**MT-194 is on the board**: the spike, sketch A below, filed 2026-12-25
(`docs/backlog/stories/MT-194.md`). It and MT-195 are the only stories that name
`epic: EPIC-14`.

**MT-195 is on the board too** (`docs/backlog/stories/MT-195.md`, filed 2026-12-25): asked after MT-194 what happens to marking by hand, the user answered **"One more test"**, so MT-195 is the last free test, of a loop kept inside the outline, and if it fails marking by hand leaves version 1; MT-194's second question (drop "Translate this line") was not answered and is open.

**Sketches B to K stay sketches**, with letters and no ids, so none can be
started by accident. They are cut after the test, by its result, and after
the Lead Designer's notes: the test decides the shape, the mask rule and
whether J and K exist at all, and G and H cannot be planned before the
design notes.

`status: todo` and `release: v1` are what EPIC-13 carries for accepted
version 1 work. The release is v1 for the free path (A to I); J and K are
after v1. They are labels for the reader: no script under `scripts/` or
`.claude/hooks/` names `docs/backlog/epics` (searched at this record).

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

## The flow, as accepted (the shape still to be settled)

Each step names the question or default that could change it.

1. **The user is on the review screen** with a page showing and sees a bubble
   with no marker on it.
2. **They choose "Mark a bubble"** (a visible button by the page, with a
   shortcut; the Lead Designer places both). The page area goes into a
   marking mode: the pointer changes, and a drag now draws instead of moving
   the page. `Esc` leaves the mode with nothing changed. Marking is not
   offered while a run is on.
3. **They draw round the lettering**, keeping inside the bubble's outline
   (the shape, a loop or a box, is settled by MT-194; the draft recommended a
   freehand loop).
4. **On release the app makes a bubble from the shape.** It takes the dark
   strokes inside the shape, grown by a few pixels, as what to erase - not
   the whole shape, so paper and art inside a loose loop are left alone
   (default D-3; the spike decides the exact rule). The new bubble becomes
   the **last** bubble of the page, with the next number (D-1).
5. **Without any paid call, and within seconds, the app reads the Japanese in
   the marked area and cleans the page again** so the lettering is gone
   (D-4). The list is briefly busy for that page; nothing else is touched.
6. **The new line appears at the end of the list, selected, with its editor
   open.** The user types the English. That costs nothing (Q-3, answered
   2026-12-25).
7. **If they would rather have the machine's proposal,** the line carries
   "Translate this line". It says what the call costs before it makes it,
   makes one call for that one line, and writes only that line (Q-3; after v1,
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

## Proposed stories, in order (A is filed as MT-194; B to K are sketches)

Letters, not ids, for everything not yet cut. Each is one RED to GREEN
cycle unless marked spike. **B to K are cut after MT-194, by its result,
and after the Lead Designer's notes.**

**First, because the rest is wasted if it fails:**

- **A (spike) - filed as MT-194: what a rough hand mark costs the page,
  and whether the OCR reads brushed lettering from it.** On MT-189's five
  pages outside the benchmark chapter. A box and a loop per balloon are
  drawn once, by an agent, and frozen before any clean; each is grown in
  fixed steps, turned into a mask two ways (the whole shape; the dark
  strokes inside it, grown) and cleaned with the shipped cleaner, beside
  MT-189's careful marks. The outline is judged by a measure along a
  marked outline, by a picture of the lost ink and by two readers, since
  MT-189's review found that a count of other ink lost does not rank
  balloons and that one eye missed a lost outline. The shipped OCR then
  reads each shape's crop, against a reading written down first. No paid
  call, no page of the benchmark chapter. **An agent's rough shape is not
  a user's hand**, and the audit says so beside every figure; the user
  may draw some of the shapes themselves (MT-194, Q-1). Its verdict is
  one of `build: <shape>, <mask rule>`, `back to the user: every rough
  form is clearly worse` (nothing more is cut until the user answers) or
  `back to the user: mixed`; and `reads`, `reads some` or `does not
  read` for the OCR. *Depends on:* nothing. *Decides:* D-3, Q-2, and
  whether J and K are worth building. The story file is the record; this
  paragraph is a summary of it as filed.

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

**Then, after version 1, the paid step the user asked for as an option
(Q-3), and only if MT-194 says the OCR
reads such lettering:**

- **J - Translate one line.** One call for one region through the existing
  translator seam: the budget guard first, the bill recorded before the
  proposal, and only that line written. *Depends on:* B, C.
- **K - "Translate this line" on the row,** stating the cost before the
  call. *Depends on:* J, H.

## The user's answers (2026-12-25)

The three questions of the draft are kept below as they were written,
because the answers are answers to them. They were put to the user by the
orchestrator, not in these words; what it relayed is recorded here. The
user's words, whole: **"Free part in v1, typing with the optional
button."**

- **Q-1 - answered: (a).** The free part, sketches A to I, is in version
  1. The paid "Translate this line" button, J and K, comes later.
- **Q-2 - not asked as a choice.** The user was told the test settles
  loop or box. The orchestrator put to them, as its recommendation, that
  the first story be the free test, and that if rough marks clearly do
  worse the epic comes back to them before anything is built. Their
  reply is the words above: they were not asked to choose a shape, and no choice of
  shape is theirs on record. MT-194 decides it, and its stop rule is
  that promise.
- **Q-3 - answered: (a).** The user types the English, with an optional
  "Translate this line" button. They were told the button would be built
  only if the test shows the app can read this lettering, and that it
  costs at most about $0.04 on Gemini and $0.07 on Claude a call (the
  app's own estimate for a page call; a one-line call was not priced).

**Not put to the user:** defaults D-1 to D-8 above. They remain the Lead
PO's, each open to the user, and each is put to them with the story that
builds it if it then matters.

### The questions, as drafted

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
   anything not listed is not in v1. The brief was amended on 2026-12-25
   with the user's answer (below); `architecture.md` D9 still says "edits
   text only" and changes
   with the story that builds it.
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

## What the brief and the wiki need

**Changed on 2026-12-25, with the user's answers** (`product-brief.md`,
each a dated paragraph in the brief's own style):

- §4, feature 4: the user may mark a bubble the app missed, type its
  line, and have it lettered; no paid call; the optional button after v1.
  The user's amendment, in their words.
- §4, feature 2: finding bubbles is still the app's work, with the user's
  marks beside it.
- §5, the art-text bullet (D-7), §5, "No typeset editing" (a mark is not
  typeset control), and §7 S2 (D-2: a hand mark is not counted as found).
  **Each is labelled there as the Lead PO's default or reading, not put
  to the user.**

**Not changed yet; each changes with the story that builds it:**

- `architecture.md` D9 ("edits text only"), D14 and §4 (the origin column,
  the append), §2 (`detect` also turns a drawn shape into a region), §6 (a
  per-page command beside `start_run`).
- `docs/wiki/design/`: `components.md` §3, §4, §5; `accessibility.md` A-07;
  `layout.md`. The Lead Designer's, before G.
- `docs/backlog/epics/EPIC-13.md` already points here ("planned outside
  this epic").

## Done when

**Settled by the user's answers (version 1, the free path).** On a page
outside the benchmark chapter where the app missed a bubble, the user
marks it, types a line, renders, and finds on the rendered page no
Japanese in that bubble and their English set in it; every other line of
the page reads as it did before the mark; and the ledger shows no paid
call, since version 1 has none for a marked bubble.

**Not part of version 1's "Done when":** the "Translate this line" button
(J, K). It is built after, and only if MT-194 says the OCR reads such
lettering.

**Still open, and who closes it:**

- What the user draws, a loop or a box, and how the shape becomes what
  is erased: MT-194.
- Whether anything is built at all: MT-194's stop rule. If every rough
  form is clearly worse than MT-189's careful marks on all three outlined
  balloons, this epic goes back to the user before sketch B is cut.
- What "no Japanese in that bubble" allows of the balloon's outline. The
  user was told on 2026-12-25 that some outlines are left to touch up;
  how much is in MT-194's pictures, and the line above is read with them.

## What the draft did not check (unchanged by the record of the answers)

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
