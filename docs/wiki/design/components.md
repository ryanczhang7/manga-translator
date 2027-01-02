# Component inventory

Every component v1 needs, the states each must support, and the token that drives
each state. Token names are dotted paths into `tokens.toml`.

**Out of scope — do not design or build:** typeset box dragging or resizing,
per-bubble font or size control, manual line-break control, a reader or viewer,
any publishing or upload surface, any source language but Japanese, any target
but English, overlay/layer output. (Brief §5.)

---

## Screens

| Screen | Component |
|---|---|
| Intake | `FolderDropTarget`, `ChapterSummary`, `CostEstimate`, `Button` |
| Run | `RunProgressPanel`, `PageStageStepper`, `CostReadout`, `ErrorBanner`, `Button` |
| Review workspace | `WorkspaceShell`, `PageCanvas`, `BubbleMarker`, `OffscreenIndicator`, `TranslationColumn`, `TranslationRow`, `LineEditor`, `SourceDisclosure`, `PageStrip`, `ZoomControl`, `CostReadout`, `ShortcutSheet` |
| Bake | `BakeConfirmDialog`, `RunProgressPanel`, `EmptyState`, `Toast` |

---

## 1. Buttons

Four variants, one state table. Minimum hit target 28×28 px, 32px preferred (see
accessibility.md A-05 for why 28 and not 24).

| Variant | Ground | Text | Border |
|---|---|---|---|
| `primary` | `color.accent.base` | `color.text.on-accent` | none |
| `secondary` | `color.surface.raised` | `color.text.primary` | 1px `color.border.interactive` |
| `ghost` | transparent | `color.text.secondary` | none |
| `destructive` | transparent | `color.status.danger` | 1px `color.status.danger` |

| State | Change |
|---|---|
| default | as above |
| hover | ground → `color.accent.hover` (primary) / `color.surface.hover` (others); no size change, no transition |
| focus-visible | 2px `color.focus.ring` border at `focus.offset`; **in addition to** any hover/selected styling, never instead of |
| active (pressed) | ground → `color.accent.pressed` / `color.surface.pressed` |
| disabled | ground `color.surface.disabled`, text `color.text.disabled`, border `color.border.default`; still focusable and still carries a tooltip saying *why* |
| loading | label replaced by an indeterminate 3-dot indicator at the same width (no reflow), control becomes non-activatable but keeps focus, accessible name gains ", working" |

Radius `radius.sm`. Padding `space.2` vertical, `space.3` horizontal. Label
`type.body`.

**Selectors** (MT-059). `secondary` is the bare `QPushButton` rule. `primary`
is `QPushButton[variant="primary"]` (dynamic property set in the constructor):
`border: focus.width px solid transparent` with `background-clip: padding`, so
"no border" at rest and the focus ring lands on the parent ground
(`surface.base`, 17.04:1) rather than on the accent (≈2.0:1); `:focus` sets
`border-color` only. `on-accent` label: ≈8.4 / 10.1 / 6.3:1 on base / hover /
pressed. Under HC the tokens map to §10.1's primary row with no override rule.

---

## 2. Chapter intake

### `FolderDropTarget`

A dashed region occupying the intake screen's centre column.

| State | Appearance | Copy |
|---|---|---|
| **empty** (default) | 2px dashed `color.border.interactive`, `radius.md`, ground `color.surface.base` | headline (`type.display`, `color.text.primary`) "Drop a chapter folder here"; body (`type.body`, `color.text.secondary`) "Or choose a folder. Pages are processed in filename order."; affordance line "Choose folder…" (`type.body`, `color.text.primary` - a label, not a button: see "The affordance line") |
| **hover-valid** (drag carrying exactly one local directory) | border 2px solid `color.accent.base`; ground `color.surface.hover` (DQ-1, MT-061) | headline "Release to load"; body the folder's name; no affordance text |
| **hover-invalid** (drag carrying files, or more than one item) | border 2px solid `color.status.danger` | headline "Drop a folder, not files", or "Drop one folder" when every item is a folder; body says what was dragged; no affordance text |
| **loading** | border 1px `color.border.default`; indeterminate bar; the resolved path in `type.caption` | "Reading folder…" + a `ghost` "Cancel" |
| **error** | border 2px solid `color.status.danger`, ground `color.surface.base`; a danger-coloured icon (not built - MT-061 out of scope) | headline = the specific reason; affordance line "Choose a different folder" (same treatment as empty's) |
| **populated** | replaced by `ChapterSummary` | — |
| **disabled** | ground `color.surface.disabled`, border `color.border.default` | only while a run is in progress; body says "A run is in progress." |

**Drag copy** (settled 2026-09-30, MT-056 Q1). A *folder* is a local path that
is an existing directory when the drag enters; any other local path is a
*file*. "Several" means two or more.

| Drag | Headline | Body |
|---|---|---|
| one folder | "Release to load" | `{name}` |
| one file | "Drop a folder, not files" | "You are dragging a file: `{name}`." |
| several files | "Drop a folder, not files" | "You are dragging `{n}` files." |
| several folders | "Drop one folder" | "You are dragging `{n}` folders. Drop them one at a time." |
| files and folders | "Drop a folder, not files" | "You are dragging `{f}` file(s) and `{d}` folder(s)." — "1 file", "2 files", "1 folder", "2 folders" |

- `{name}` is the base name, never the full path. A name longer than 40
  characters shows its first 20, then `…` (U+2026), then its last 19 — 40 in
  all. Exactly 40 is shown whole. The cut counts characters, not pixels.
- Several items are counted, never listed.
- A drag carrying any non-local URL, or no URLs at all (plain text), is
  **ignored**: not accepted, and the target does not change.
- The accessible description is the headline and body joined by a newline; the
  accessible name stays "Choose chapter folder" throughout.
- When the drag leaves, or an invalid drag is dropped, headline, body,
  affordance and description return exactly to the previous state.

**The region itself is a focusable button**, role `Button`, accessible name
"Choose chapter folder", activated by Enter or Space. Drag-and-drop is never the
only path to any behaviour.

**DQ-1 - the hover-valid ground** (settled 2026-09-30, Lead Designer, MT-061).
The ground is **`color.surface.hover`** (`#303030`), not `overlay.fill.hover`.
The overlay token cannot be used: it is an overlay token (painted over artwork
by Python, never by the sheet) and an 8-digit colour, which Qt's stylesheet
parser reads as `#AARRGGBB` - both forbidden by `theme.qss.in`'s header. Of the
three options:

- *`color.surface.hover` (chosen).* It is what "hover" means on every other
  chrome control (§1), it is achromatic (A-11), and it needs no new token and no
  new `[hc.map]` entry. Under High Contrast it maps to `Window`, so the
  headline and body stay `WindowText` on `Window` - a pair Windows guarantees.
  Measured (WCAG 2.x): `text.primary` on it 11.27, `text.secondary` 6.37 (A-01),
  `accent.base` border on it 6.58 (A-02).
- *`color.accent.subtle` (rejected).* The closest in hue to the tint, but it
  maps to `Highlight` under HC, which would put `WindowText` on `Highlight` -
  the cross product A-15.2 forbids - and needs an HC override rule to undo.
- *No ground change (rejected).* Defensible under A-10 - the headline wording
  and the border carry validity - but the ground change is the cheapest extra
  cue a drag gets, at the size of the whole region, and costs nothing.

A new solid token blending `#4CC2FF` at 10% over `surface.base` (≈`#212D33`)
was not added: it would be chromatic chrome (A-11 exception), need its own
`[hc.map]` entry, and buy a 1.21:1 step from `surface.base` against
`surface.hover`'s 1.29:1 - fainter, for more machinery.

**The affordance line** ("Choose folder…" in empty, "Choose a different
folder" in error) is a plain `QLabel` (`#affordance`) inside the one button, not
a `primary` or `secondary` button: PO-5 (MT-055) keeps the region the only focus
stop and the only Button. It therefore takes **no rule of its own** - the base
`QWidget` rule gives it `type.body` in `color.text.primary`, which separates it
from the `color.text.secondary` body line above it. Styling it as a button
(accent ground, border) was rejected: it would show a control that is not one -
not a focus stop, not a separate Button to a screen reader - a false affordance.
(Settled 2026-09-30, MT-061 Design notes item 3.)

**Focus** (A-04, MT-061). The region has one border, so in the two resting
states (**empty**, **error**) focus replaces it with a `focus.width`
`color.focus.ring` solid ring; the state stays carried by the headline (A-10).
In the two drag states (**hover-valid**, **hover-invalid**) the drag border
wins and no ring is drawn: the drag is transient and its feedback is the thing
the user is acting on. This is the one place in the intake where focus is not
additive, and it is because QSS gives a widget one border. The ring is a border
of the same width as `border-width.emphasis`, so taking focus moves nothing.

**How it is rendered** (MT-061). Rules in `theme.qss.in`, keyed on a dynamic
property `state` that `intake.py` mirrors from `FolderDropTarget.state` (values
exactly `empty`, `hover-valid`, `hover-invalid`, `error`) and re-polishes on
every change. The headline and body are `#folder-drop-target QLabel#headline`
and `#folder-drop-target QLabel#body`. Every colour and size comes from the
application sheet; the widget sets none.

**Enumerated error reasons** — each gets its own message, never a generic one.
The reason is the error state's headline, verbatim, plain text, word-wrapped:

| Reason | Headline (character-exact) |
|---|---|
| no `.png`/`.jpg`/`.jpeg` files directly in the folder | `No page images in {folder}. This tool reads .png and .jpg files.` |
| folder cannot be listed | `Windows would not let this app read {folder}.` + `\n` + `{os_error}` |
| a page file that will not decode | `{filename} could not be opened as a page image. Remove or replace it, then choose the folder again.` |

- `{folder}` is the **resolved full path** (`Path.resolve()`), exactly as the
  existing MT-054/MT-055 texts print it - never the base name, never cut.
- `{os_error}` is the OS error's `strerror` when it has one, else `str(error)`.
  It follows the sentence **on its own line**: the two are joined by a single
  `\n`, nothing else.
- `{filename}` is the file's name as it is in the folder - base name only, never
  cut. With several undecodable files it is the **first in processing order**
  (`order_filenames`), which is `read_chapter`'s `UnreadablePage` rule. No
  summary is shown and nothing is skipped.
- The backticks around `.png`/`.jpg` in earlier drafts were formatting, not
  copy: the label is plain text and shows no backticks.
- more than 200 images → not an error. A warning in `ChapterSummary`: "That is
  more pages than a chapter. Estimated cost is *$x*." Nothing is blocked.
  (MT-058; it is the third line of `CostEstimate`, below.)

> **Amended 2026-09-30 (MT-057, PO-4 and PO-5).** This section used to say an
> undecodable image "loads anyway" and is listed in `ChapterSummary` as skipped,
> and gave the order warning a "Use natural order" toggle. Both are withdrawn by
> the user's decisions. **PO-4:** the store reads a chapter all-or-nothing -
> `read_chapter` raises `UnreadablePage` on the first undecodable file, because a
> skipped page would shift every later page's ordinal, and the ordinal is the
> page's identity for the rest of the product. So the folder is refused, naming
> the file, and the user fixes the folder. **PO-5:** the store has one order,
> natural (`order_filenames`), and page ordinals never change after intake; a
> toggle would need a store change for a hazard whose real harm - a *silently*
> wrong order - the notice already removes by listing both orders. The PO's
> draft sentence "…as an image. Remove or replace it and choose the folder
> again." became "…as a page image. Remove or replace it, then choose…": the
> interface says *page* (voice.md, Terms) and AC-2 already says "page images".

### `ChapterSummary`

The **populated** state of the intake screen: it replaces `FolderDropTarget`
when a chosen folder with no project reads as a chapter. Every figure in it
comes from `read_chapter` and `order_filenames` - the order shown is the order
the run uses, by construction.

The designed summary is: folder name, page count, first and last filename, a
scrolling row of thumbnails in processing order, and the `CostEstimate`, then a
`primary` "Start run". **MT-057 ships it without the thumbnail row, without
`CostEstimate` (MT-058) and without "Start run" (MT-059)**, and without the
loading state; those parts stand as designed for the stories that add them.
**MT-058 adds `CostEstimate` as part 5**, between the page facts and the order
notice (amended 2026-10-01; the notice and the button move down one number).

**Parts, top to bottom** (MT-057, MT-058). Every part is a plain-text `QLabel`
(`Qt.PlainText` set before the text: a folder or file named with `<` is not
markup), word-wrapped, selectable by mouse only, never a focus stop.

| # | Part | Copy (character-exact) | Token |
|---|---|---|---|
| 1 | heading | `{name}` | `type.title`, `color.text.primary` |
| 2 | page count | `1 page` when there is one page, else `{n} pages` | `type.body`, `color.text.primary` |
| 3 | first page | `First page: {first}` | `type.body`, `color.text.secondary` |
| 4 | last page | `Last page: {last}` | `type.body`, `color.text.secondary` |
| 5 | cost estimate | `CostEstimate`, below; always present (MT-058) | see `CostEstimate` |
| 6 | order notice | see below; present only when the orders differ | see below |
| 7 | start (MT-059) | `primary` button `summary-start`: `Start run`, or `Start run anyway` when the estimate is over budget | §1 |
| 8 | leave | `secondary` button `summary-choose`: `Choose a different folder` | §1 |

*Why the estimate sits above the notice rather than at the foot, where the
original sketch had it:* the notice lists every filename twice, so for a long
chapter it is hundreds of names, and an estimate below it would be scrolled out
of sight on the one screen whose job is to show the cost before it happens. The
estimate is a fact about the page count (it is that count times a rate), so it
belongs beside it.

- `{name}` is the folder's **base name** (for a drive root, the path itself),
  with the **40-character middle cut** of "Drag copy" above (first 20, `…`,
  last 19). The heading's accessible name is the whole uncut base name.
- `{n}` is the page count in digits. `{first}` and `{last}` are the first and
  last entries of `order_filenames`, whole, never cut.
- **Exactly one page:** parts 3 and 4 are replaced by one line,
  `Only page: {first}`. No "Last page" line is shown.
- Spacing: `space.2` below the heading, `space.1` between parts 2-4, `space.4`
  above the cost estimate, `space.4` above the notice, `space.4` between the
  scroll area and the button.

**Filename-order warning** (part 6). Shown exactly when `sorted(names)` (plain
string order) differs from `order_filenames(names)`; not shown when they agree -
`p1 … p9` shows no notice, `p1 … p12` does. Three plain-text lines, in this
order:

| Line | Copy (character-exact) | Token |
|---|---|---|
| lead | `These filenames sort differently as numbers and as text. The run uses natural order.` | `type.body-strong`, `color.text.primary` |
| natural | `Natural order (used): {natural}` | `type.body`, `color.text.primary` |
| lexical | `Text order (not used): {lexical}` | `type.body`, `color.text.primary` |

- `{natural}` is every filename in `order_filenames` order; `{lexical}` every
  filename in `sorted()` order. Separator `", "` (comma, one space). **Every
  filename is listed, never elided** - 200 pages means 200 names in each line.
- The lines word-wrap at the column width; the notice grows; the summary scrolls
  (below). Nothing scrolls horizontally.
- Ground `color.surface.raised`, 1px border `color.status.warning`, `radius.sm`,
  padding `space.3`, lines `space.1` apart. No glyph: the lead sentence is the
  carrier (A-10), the border is emphasis only.
- There is **no control** in the notice (PO-5). Not dismissible, not role
  `Alert`, not a live announcement (A-12's list is closed; the summary appearing
  is the change, and it takes focus - below).

**Layout.** In the intake column (layout.md, "Intake and run screens"). Parts
1-6 sit in a `QScrollArea`: vertical scroll as needed, horizontal scroll **off**.
Parts 7 and 8 are **outside** the scroll area, one row pinned at its foot,
left-aligned, start first, `space.2` apart, always visible however long the
lists are (MT-059).

**Leaving the summary** (settled 2026-09-30, MT-057). MT-057 has no Start
button, so the only way on is `Choose a different folder`. *(MT-059 adds `Start
run`, which replaces the summary with the run screen, §8.)*

- Activating it opens the same folder dialog as the drop target
  (`choose_folder_dialog`, caption "Choose chapter folder").
- A folder chosen there goes down the **one** path every chosen folder takes
  (`MainWindow`'s hand-over, MT-056 C-2): a new summary, the drop target in its
  error state (which replaces the summary), or the workspace for a folder with a
  project.
- Dismissing the dialog changes nothing: the same summary, focus back on the
  button.
- **A folder dragged onto the summary is not accepted** in MT-057 - the summary
  does not accept drops, so the OS shows its no-drop cursor and nothing changes.
  Out of scope, recorded: the button is the keyboard path and the drop target
  is the drag path, and a drop onto the summary is a convenience for a later
  story. Drag-and-drop is still never the only path.

**Accessibility.**

- Focus order: the scroll area, then `Start run`, then `Choose a different
  folder` (MT-059); `Tab`/`Shift+Tab` move between them. When the summary
  appears, **focus goes to the scroll area**. The scroll
  area takes `Up`/`Down`/`PageUp`/`PageDown`/`Home`/`End` to scroll, and shows
  the `color.focus.ring` per A-04. Both buttons take Return, Enter and Space (§1
  states; neither has a disabled or loading state here).
- The scroll area's accessible name is `Chapter summary`; its accessible
  description is every visible line of parts 1-6 in order, joined by `\n`, with
  the heading's line as the whole uncut base name. A screen reader landing on it
  hears the summary, then the estimate's two or three lines, then the notice's
  three lines, each exactly as printed. *(MT-058 changes this description for
  every chapter, so the two MT-057 tests that pin it whole - in
  `tests/ui/test_chapter_summary.py`, the "described by its visible lines" and
  "one-page summary is described" cases - gain the estimate lines in MT-058's
  RED. They then fail against the MT-057 code, which is the right failure.)*
- The notice widget's accessible name is its three lines joined by `\n`.
- Contrast: `color.text.primary` and `.secondary` on `color.surface.base` and
  `color.surface.raised` clear A-01; `color.status.warning` border on
  `color.surface.base` clears A-02's 3:1 (10.54).

**How it is rendered** (MT-061). Every colour and type size comes from the
application sheet (`theme.qss.in`, "components.md section 2"); `summary.py`
sets spacing only. Selectors are `#chapter-summary QLabel#<part>` for the
labels, `#chapter-summary QFrame#summary-order-notice` for the notice (ground,
border, radius - its `space.3` padding stays as layout margins in Python, so
the sheet sets none and the two never add up), and
`#chapter-summary QScrollArea#summary-scroll` with `:focus` for the ring. The
scroll area's border is `focus.width` transparent at rest, so focus moves no
text. The scroll area's content widget needs its own ground rule
(`... > QWidget#qt_scrollarea_viewport > QWidget`, `color.surface.base`):
`QScrollArea.setWidget` makes it fill from the default palette, which no
ancestor's stylesheet background reaches, and without the rule it paints Qt's
light grey (`#EFEFEF`, measured) under `color.text.primary`.

- **empty** (folder had zero pages): handled by the drop target's error state, not here.
- **error**: none. A folder that cannot be read whole never reaches the summary
  (PO-4); its reason is the drop target's error state.

### `CostEstimate`

Shown **before** the run, as part 5 of `ChapterSummary`, because spend should be
observable before it happens as well as during (`CostReadout`, §8, is the
*during*).

> **Amended 2026-10-01 (MT-058, PO-1 and PO-2).** This section used to show a
> range in `type.numeric` with a `type.caption` qualifier - "Estimated for 20
> pages: **$1.10 – $1.90**. Budget $2.00." - and gave the component an `unknown`
> state, "No estimate yet — the first run of a chapter measures it". Both are
> **withdrawn for this screen** by the user's decision of 2026-09-30. **PO-1:**
> every chapter this screen shows is a folder with no project, so it is always on
> its first run: the `unknown` state would be the *only* state, and a range needs
> a rule nobody has stated. The domain has one number for a chapter nothing has
> been priced in - `BOOTSTRAP_PAGE_ESTIMATE` × pages, which is what the budget
> guard itself projects before the first call - and the screen and the guard must
> use **one number**, or they can disagree about whether a chapter fits. So the
> estimate is that single figure, labelled as an estimate. **PO-2:** the budget is
> `DEFAULT_CEILING`, $2.00, shown read-only; no budget setting exists yet (§8's
> "Change budget…" is the same gap). The `type.numeric`/`type.caption` split is
> withdrawn too: a plain-text label is one font, and this figure is read once in
> a sentence, not compared in a column or updated live, which is what
> `type.numeric`'s tabular digits are for. "Start run anyway" stays [[MT-059]]'s,
> read from the over-budget state below.

> **Amended 2026-10-28 (MT-100).** The estimate is priced on the model the run
> would call - the one `select_provider` picks for Start - and line 1 names it.
> Before, every provider was priced at Claude's $0.06 a page, so a Gemini-only
> user read `Estimated for 200 pages: $12.00.` for a chapter that projects $6.00.
> When no model can be chosen (no key, several keys, a provider with no
> translator, no models folder) the widget shows why in place of a figure: the
> **no-provider** state below.

**Source of every figure.** The estimate `{x}` is
`Budget(page_estimate=page_estimate(m)).project((), n).remaining_chapter`
(`mangatl.domain.budget`), where `n` is the page count and `m` the model id
(`{model}`, the `RATES` key - `claude-opus-5`, `gemini-3.1-pro-preview`); the
budget `{b}` is `DEFAULT_CEILING`. `page_estimate(m)` is the design-A page
(`cost-model.awk`) priced at `m`'s rates, rounded up to the cent: $0.06 on
`claude-opus-5`, $0.03 on `gemini-3.1-pro-preview`. Computed in `domain`,
formatted in `ui`. No money arithmetic in the widget, and no constant re-typed.

**Lines, top to bottom.** A `QFrame` holding two or three plain-text labels
(the `ChapterSummary` rules: `Qt.PlainText`, word-wrapped, selectable by mouse,
never a focus stop).

| # | Line | Shown | Copy (character-exact) | Token |
|---|---|---|---|---|
| 1 | estimate | a model | `Estimated for {n} pages with {model}: {x}.` — for one page, `Estimated for 1 page with {model}: {x}.` | `type.body-strong`, `color.text.primary` |
| 1 | estimate | **no-provider** state | `No estimate: {reason}.` — `{reason}` is the `ProviderError`'s sentence, or `NO_MODELS`; the final `.` is not doubled when `{reason}` already ends in one | `type.body-strong`, `color.text.primary` |
| 2 | budget | **normal** state | `Budget {b}.` | `type.body`, `color.text.secondary` |
| 2 | budget | **over-budget** state | `Budget {b}. The estimate is over budget.` | `type.body`, `color.text.secondary` |
| 3 | page-count warning | `n > 200` only | `That is more pages than a chapter. Estimated cost is {x}.` | `type.body`, `color.text.primary` |
| 3 | page-count warning | `n > 200`, **no-provider** state | `That is more pages than a chapter.` | `type.body`, `color.text.primary` |

- `{n}` is the page count in digits, the same number as part 2's `{n} pages`.
  One page is `1 page`, as part 2 says it.
- Line 1 says *Estimated*; nothing on this screen presents the figure as a
  measured cost. Line 3 says *Estimated* again because it repeats the figure.

**Money format** (`{x}` and `{b}`):

- `$`, then the dollars in digits with a `,` every three digits from the right,
  then `.`, then **exactly two** decimals: `$0.06`, `$1.20`, `$12.06`,
  `$1,200.00`. Never `str(Usd)`, which prints four places; never `$1.2`.
- A value that is not a whole number of cents is rounded **up** (toward
  +infinity) to the next cent: $0.001 → `$0.01`, $1.141 → `$1.15`, $2.0001 →
  `$2.01`. Three reasons, all load-bearing: it is `budget.py`'s direction (an
  estimate that errs low lets a run start that it cannot finish); it makes the
  shown figure exceed `$2.00` **exactly when** the estimate exceeds the budget,
  so the figure and the over-budget state can never disagree (round-half-even
  would show `$2.00` for $2.004 and call it over budget); and it makes AC-5 hold
  by construction - any positive estimate shows at least `$0.01`.
- Today every `{x}` is a whole number of cents ($0.06 or $0.03 × `n`), so the rounding
  rule is observable only on the formatter itself; it is pinned there.
- **Never `$0.00` for a chapter of one or more pages** (§8's rule for
  `CostReadout`: an unmeasured cost shown as zero is a lie). A chapter of zero
  pages never reaches the summary (§2, `FolderDropTarget` errors).

**States.**

| State | Trigger | Appearance | Line 2 |
|---|---|---|---|
| **normal** | `{x} <= {b}` | 1px `color.border.subtle` border | `Budget {b}.` |
| **over-budget** | `{x} > {b}` | 1px `color.status.warning` border | `Budget {b}. The estimate is over budget.` |
| **no-provider** | no model can be chosen | 1px `color.border.subtle` border, as normal | `Budget {b}.` |

- The comparison is on the **unrounded** `Usd` values and is **inclusive**, as
  `Budget.check`'s is: an estimate of exactly $2.00 is normal. The boundary
  moves with the model: at $0.06 (`claude-opus-5`) 33 pages → `$1.98`, normal;
  34 → `$2.04`, over-budget; at $0.03 (`gemini-3.1-pro-preview`) 66 → `$1.98`,
  normal; 67 → `$2.01`, over-budget. (Tests read it from the figures.) The
  no-provider state is never over budget: there is no figure to compare.
- **Colour is not the only carrier** (`accessibility.md` A-10): the over-budget
  state is the sentence `The estimate is over budget.` The border is emphasis
  only. **No glyph** - the same choice as the order notice (part 6): the sentence
  carries it, and a font glyph in a plain-text label is font-dependent.
- The border is 1px in both states and the padding is the same, so the state
  changes nothing's position.
- The over-budget state is **queryable on the widget** as a boolean, not only
  readable as a colour: [[MT-059]] reads it to label its Start button "Start run
  anyway". Nothing is blocked in either state.
- **Line 3 does not set the state.** The page-count warning is text only. With
  today's constants every chapter over 200 pages is also over budget (201 pages →
  `$12.06`), so it shows all three lines in the over-budget frame - each line says
  one different thing (what it costs, how that compares with the budget, why the
  page count is unusual) and nothing is said twice except the figure, which line
  3's copy carries by design. Exactly 200 pages (`$12.00`) is over budget with
  no line 3.

**Worked examples** (lines joined by `\n`):

| Pages | State | Lines |
|---|---|---|
| 1 | normal | `Estimated for 1 page with claude-opus-5: $0.06.` / `Budget $2.00.` |
| 20 | normal | `Estimated for 20 pages with claude-opus-5: $1.20.` / `Budget $2.00.` |
| 33 | normal | `Estimated for 33 pages with claude-opus-5: $1.98.` / `Budget $2.00.` |
| 34 | over-budget | `Estimated for 34 pages with claude-opus-5: $2.04.` / `Budget $2.00. The estimate is over budget.` |
| 200 | over-budget | `Estimated for 200 pages with claude-opus-5: $12.00.` / `Budget $2.00. The estimate is over budget.` |
| 201 | over-budget | `Estimated for 201 pages with claude-opus-5: $12.06.` / `Budget $2.00. The estimate is over budget.` / `That is more pages than a chapter. Estimated cost is $12.06.` |
| 66 | normal | `Estimated for 66 pages with gemini-3.1-pro-preview: $1.98.` / `Budget $2.00.` |
| 67 | over-budget | `Estimated for 67 pages with gemini-3.1-pro-preview: $2.01.` / `Budget $2.00. The estimate is over budget.` |
| 200 | over-budget | `Estimated for 200 pages with gemini-3.1-pro-preview: $6.00.` / `Budget $2.00. The estimate is over budget.` |
| 201 | no-provider | `No estimate: no API key is set: set ANTHROPIC_API_KEY, GEMINI_API_KEY or OPENAI_API_KEY, or run with --no-translate.` / `Budget $2.00.` / `That is more pages than a chapter.` |

**Box.** Ground as the order notice (`color.surface.raised`),
`radius.sm`, padding `space.3`, lines `space.1` apart, `space.4` above it (below
part 4) and `space.4` below it (above the notice, when there is one). It spans
the scroll area's width; every line word-wraps; nothing scrolls horizontally.
Identical at every window width.

**How it is rendered** *(2026-10-01, the user's decision to adopt MT-061's
rule for this component).* Every colour, ground, border and type size comes
from the application stylesheet `theme.qss` (generated from
`theme.qss.in`), selected by object name, and from nowhere else: the widget
calls no `setStyleSheet` and no `setFont`. The `space.3` inset and `space.1`
line gap stay as layout in Python (`setContentsMargins`, `setSpacing`); the
sheet sets no padding, so the two never add up - the same split as the order
notice.

| Selector | Sets |
|---|---|
| `#chapter-summary QFrame#summary-cost-estimate` | ground `color.surface.raised`; `border-width.hairline` solid `color.border.subtle`; `radius.sm` |
| `#chapter-summary QFrame#summary-cost-estimate[overBudget="true"]` | `border-width.hairline` solid `color.status.warning` |
| `#chapter-summary QLabel#cost-estimate` | `type.body-strong`, `color.text.primary` |
| `#chapter-summary QLabel#cost-budget` | `type.body`, `color.text.secondary` |
| `#chapter-summary QLabel#cost-page-warning` | `type.body`, `color.text.primary` |

- **The state reaches the sheet as a dynamic property.** The frame carries
  `overBudget`, a Python `bool` set with `setProperty("overBudget", ...)` in
  the constructor, immediately after `setObjectName` and **before the frame is
  first polished** (before it is shown, and before anything calls
  `ensurePolished`). It is set in **both** states - `False` as well as `True` -
  and equals the widget's `over_budget`. The widget is built once per summary
  and the value never changes, so no `unpolish`/`polish` is needed. Qt matches a
  `bool` property against the string `true`.
- **Scoped under `#chapter-summary`**, as the order notice is. A `CostEstimate`
  is only ever shown as part 5 of a `ChapterSummary`. Consequence: a standalone
  `CostEstimate` with the sheet applied gets none of these rules (it paints Qt's
  default ground, measured `#efefef`), so tests that measure its paint build it
  **inside a real summary** (`app.build_window` on a pages folder), exactly as
  MT-061's order-notice test does. Tests of its copy, state and accessible name
  may still construct it alone.
- Specificity: the over-budget rule is (2,1,1), the normal rule (2,0,1), so the
  warning border wins regardless of file order; both outrank the base `QWidget`
  rules.

**Accessibility.**

- Not a focus stop, no control, not role `Alert`, no live announcement: the
  summary appearing is the change, and focus goes to the scroll area
  (`ChapterSummary`, Accessibility).
- The frame's accessible name is its visible lines joined by `\n`, as the order
  notice's is.
- Its lines join the scroll area's accessible description **after part 4's lines
  and before the notice's**, exactly as printed. For a three-page chapter whose
  orders differ: `{name}` / `3 pages` / `First page: …` / `Last page: …` /
  `Estimated for 3 pages: $0.18.` / `Budget $2.00.` / the notice's three lines.
- Contrast: line text as parts 2-4 (A-01); the `color.status.warning` border on
  `color.surface.base` clears A-02's 3:1; `color.border.subtle` is decorative
  and carries nothing.

**Not states of this component on this screen:** `unknown` (withdrawn, above),
loading (the arithmetic is synchronous on a chapter already read), empty (zero
pages never reaches the summary), error (none: the figure cannot fail), hover /
focus-visible / active / disabled (not interactive). An estimate learnt from
earlier chapters, a range, and a budget field are out of scope (MT-058).

---

## 3. The page workspace

### `WorkspaceShell`

Three regions, all always present:

- **page strip** — left rail, `space.12` + thumb width
- **page canvas** — centre, takes all remaining width
- **translation column** — right dock, fixed width (see layout.md)

Plus a slim header carrying the chapter name, the page counter
(`type.numeric`, "Page 7 / 20"), the reviewed counter ("12 / 18 reviewed"), the
`secondary` **"Run again"** button, the `CostReadout` and the `ZoomControl`, and
a footer with the `primary` "Render pages" and the reviewed-total.

**"Run again"** (MT-125, EPIC-11 Q-1). A `secondary` button (§1, activated by
Space, Return and Enter) placed immediately before the `CostReadout`, in the
header's right-hand cluster, so the narrow breakpoint hiding the chapter name
does not move it. Text and accessible name "Run again"; tooltip at rest "Run
what is not done yet. Pages already done are kept."; while disabled "A run is
on." It is a Tab stop in header order and has no shortcut (a one-key start of a
paid run is not wanted). **Absent, not disabled**, when the window was given no
run setup. Disabled, with the tooltip, while a run is on. Activating it opens
the `RerunDialog` (§9); on confirm the body (strip, canvas, column) is replaced
by the `RunProgressPanel` (§8) for the run, header and footer staying, "Run
again" and "Render pages" disabled; the body returns on the page shown before,
focus back on "Run again", and the live region says "Run finished. {d} of {m}
pages done." or, after an abort's "Review pages" action, "Run stopped. {d} of
{m} pages done." (`{d}` = strip rows reading `done`; noun follows `{m}`).

### `PageCanvas` (`QGraphicsView` over a `QGraphicsScene`)

Ground `color.canvas.surround`. The page pixmap is drawn with a 1px
`color.canvas.page-edge` outline. A 1px `color.canvas.frame` line separates the
viewport from chrome.

| State | Appearance |
|---|---|
| empty (no chapter) | `EmptyState`: "No chapter loaded" + "Open a folder" |
| loading page | the mat, a centred indeterminate indicator, the page filename in `type.caption` |
| loaded | page + markers |
| panning | cursor `ClosedHand`; space-drag or middle-drag |
| zooming | Ctrl+wheel or the `ZoomControl`; zoom anchors on the cursor, or on the viewport centre for keyboard zoom |
| focus-visible | a 2px `color.focus.ring` inset border on the viewport, with a 1px `color.focus.halo` outside it |
| error (page will not decode) | the mat, a `color.status.danger` icon, the filename, and "This page could not be opened. It will be copied to the output folder unchanged." |

Zoom range 10%–800%. `Ctrl+0` fit page, `Ctrl+1` 100%, `Ctrl+9` fit the selected
bubble. Zoom is never changed by selection (§4).

### `PageStrip`

A vertical list of page thumbnails, one per page, in processing order. Each
carries its index and a status glyph:

| Page status | Glyph | Colour |
|---|---|---|
| pending | hollow circle `○` U+25CB | `color.text.muted` |
| running | half-filled circle `◐` U+25D0, and the row is `color.accent.base` bordered at `border-width.emphasis` (2px; a note, not a story — nothing sets `running` today. User decision 2026-11-03) | `color.accent.base` |
| translated, none reviewed | hollow diamond `◇` U+25C7 | `color.text.secondary` |
| partly reviewed | half-filled diamond `◈` U+25C8 | `color.status.success` |
| fully reviewed | filled diamond `◆` U+25C6 | `color.status.success` |
| has a failed line | warning sign `⚠` U+26A0 (the gutter's `failed` glyph, §5) | `color.status.danger` |
| skipped (source changed or gone) | filled dash `▬` U+25AC | `color.text.disabled` |

> **Amended by MT-086 (PO-1, the user's decision 2026-10-21).** As first
> written, `pending` and `translated, none reviewed` shared the hollow circle
> and differed by colour alone, which A-10 forbids, and "half-filled check" has
> no text glyph. Two shape families now carry two different progressions: the
> **circle** fills as the run proceeds (hollow → half), the **diamond** fills as
> the review proceeds (hollow → half → full). The seven are pairwise distinct
> code points in distinct shapes, so one colour cannot collapse any pair
> (A-15.7). The glyphs are text, coloured by `theme.qss` through the row's
> `status` property exactly as §5's gutter is, so High Contrast maps them
> through `[hc.map]` with no painting code.
>
> **How a page earns a row** (MT-086's derivation, `domain.page_status`): the
> store knows three page states — pending, stale (the source image changed or
> is gone; its results were discarded) and done — and each line's status.
> `running` is a flag the strip can show but nothing sets today (the workspace
> is not open during a run). `stale` shows as **skipped**. A `done` page with
> any `failed` line is **has a failed line**; otherwise it is translated /
> partly / fully reviewed by how many of its lines carry a committed user act
> (`accepted`, `edited` or `reverted` — a reverted line was looked at and
> decided). A `done` page with no lines at all is **translated, none
> reviewed**: nothing was reviewed, and the user should look at why nothing
> was found.

States per row: default / hover (`color.surface.hover`) / focus-visible (ring) /
current (3px `color.accent.base` leading bar + `color.surface.selected`) /
disabled (during a run, non-current rows are not activatable but stay focusable).

**How the current row is rendered (user decision 2026-11-03, Lead Designer's
check of 2026-11-03).** The row is a widget set with `setItemWidget`, so
anything `QListWidget::item` paints lies *under* it; the row therefore carries
its own state as a dynamic property, exactly as its glyph carries `status`:
`_PageRow` (`#pageRow`) takes `current` (`"true"` / `"false"`), set and
re-polished by `PageStrip` on every current-row change, and paints its own
ground and border box (`WA_StyledBackground`, as `RunThumbnail` does). The
rule is `#pageRow[current="true"] { background-color: @{color.surface.selected};
border-left: @{border-width.bar}px solid @{color.accent.base}; }`, after the
`#pageRow` rest rule (no ground, no border). Qt's own item highlight stays
beneath it, hidden; a non-current row paints nothing and stays transparent
over the list ground. The bar occupies the row's leftmost 3px and nothing
moves when it appears: in the 28 px rail every row, current or not, takes a
constant left contents margin of `border-width.bar` so the glyph and index
never sit on the bar. `::item:selected` styling was rejected because it cannot
reach the row's labels (the HC text below) and would be a second border box on
the same row; a delegate was rejected because the colours would leave the
sheet (`[hc.map]` must still carry them).

**One border box, in precedence order** (QSS gives a widget one border; later
rules win at equal specificity, so `theme.qss.in` authors them in this order,
each restating only the side it owns):

1. `#pageRow` — rest: no ground, no border.
2. `#pageRow[hovered="true"]` — ground `color.surface.hover` **only**, never a
   border. *Not built*: the strip has no hover plumbing (an item-widget row
   takes the pointer, so `itemEntered` never fires); a later story.
3. `#pageRow[status="running"]` — `border-width.emphasis` `color.accent.base`
   on all four sides (the table above). *Not built*: nothing sets `running`.
4. `#pageRow[current="true"]` — ground `color.surface.selected` and the 3px
   `color.accent.base` leading bar. Current + running is one accent box with
   a heavier leading edge: 3px left, 2px elsewhere.
5. focus-visible (*not built*; the list owns focus today) — `focus.width`
   `color.focus.ring` on top, right and bottom, **never the left side**: the
   left belongs to the bar, which is the current row's contrast carrier.

What a test asserts: with the application sheet set and row *k* current, the
row's columns 0, 1 and 2 are every pixel `color.accent.base` and column 3 is
`color.surface.selected`; every non-current row's columns 0–3 are
`color.surface.raised`; the row's geometry and the glyph's position are
identical before and after `setCurrentRow(k)`; making *k+1* current moves the
bar (the re-polish is what this pins); and, by fixture table, `accent.base`
clears 3:1 on both `surface.selected` (5.31) and `surface.raised` (7.54) while
`surface.selected` on `surface.raised` does not (1.42) — which is why the bar
exists. The High Contrast form of the rule is §10.2.

**Row anatomy (MT-087, PO-1, the user's decision 2026-10-21).** At 96 px each
row is a **72 px-wide thumbnail** of the page (height from the page's stored
`width × height`, aspect kept, `space.3` either side: 12 + 72 + 12 = 96) above a
one-line footer of the status glyph and the page's 1-based index — the row
"carries its index and a status glyph", as above. The filename is the row's
tooltip and part of its accessible name; it is not drawn. In the 28 px rail the
thumbnail is hidden and the footer stacks glyph over index (MT-086). **Amended
by MT-090 (2026-10-23):** in the rail the index is drawn only when its label
fits `STRIP_RAIL_WIDTH` (per row; three digits under a wide-digit font do not),
and a row whose index is hidden keeps its height and takes the tooltip
"Page N of M — *filename*" in place of the filename alone — the tooltip carries
whatever the row does not draw; the accessible name never changes. The rule is
in layout.md §"The one breakpoint". Until a
page's thumbnail is decoded, and permanently for a page whose bytes do not
decode, the thumbnail area is the **placeholder**: `color.surface.sunken` with
a hairline `color.border.subtle` frame, the same frame `RunThumbnail` (§8) shows
for an undecodable page — nothing is painted on it. Thumbnails decode lazily, a
few pages per event-loop tick and only while the full strip is shown, so
opening a chapter never waits on them.

Accessible name: "Page 7 of 20, *filename*, 12 of 18 lines reviewed" — the
reviewed-family form. Every status carries an audible phrase (A-10; MT-086
PO-4): pending *"not translated yet"*; running *"translating"*; translated,
partly and fully reviewed *"R of T lines reviewed"*; has a failed line *"R of T
lines reviewed, F failed"*; skipped *"skipped, source changed"*. The rail (28 px)
carries the same glyph and the same name as the full strip (layout.md, A-10).

**List ground** (MT-061): the strip's viewport is `color.surface.raised`, from
the base `QAbstractItemView` rule in `theme.qss.in` - the same rule grounds
`translationList` (§5). Without it an item view fills from the default
palette's `Base` (white) under the sheet's `color.text.primary`. The per-row
states above are not yet rules; under the sheet the current and selected rows
show Qt's own item highlight, with `selection-background-color`
`color.surface.selected` from the base `QWidget` rule.

### `ZoomControl`

`ghost` buttons − / fit / + with a `type.numeric` percentage between them.
States as §1. The percentage is also an editable field (Enter commits).

---

## 4. The bubble ↔ line link

**This is the product.** The review screen is the only place a human can catch a
bad translation, and an unclear link makes the review worthless. Everything below
is normative.

### 4.1 The model

- **Exactly one selection at a time.** App state is a single
  `selected_region_id: str | None`, scoped to the current page. There is no
  multi-select in v1.
- **Hover is separate state**, `hovered_region_id: str | None`. **Hover never
  changes selection**, and selection is never lost by moving the mouse.
- Both the canvas and the column render from that same state. Neither owns it.
- Changing page clears hover and sets selection to the new page's ordinal 1.

### 4.2 The ordinal is the primary carrier of the link

Every detected region on a page gets a **stable 1-based ordinal** from Japanese
reading order (right-to-left, top-to-bottom). The ordinal is rendered:

- on the art, as a filled `overlay.badge.size` circle at the region's **top-right**
  (reading order starts top-right), offset `overlay.badge.gap` from the outline
- in the column, as the leading element of the row

The link is therefore legible without any colour at all, which is what makes it
survive the accessibility floor's "colour is never the only carrier" rule and
makes it describable to a screen reader.

**Badge collision.** Badges never overlap each other. If a badge's circle would
intersect an already-placed badge, it slides along its own region's outline
(clockwise, in `overlay.badge.size / 2` steps) until it does not; if a full
circuit finds no free position, it is placed at the region's centroid. Placement
is deterministic in ordinal order, so the same page always produces the same
layout.

### 4.3 States on the art — `BubbleMarker`

Every marker is stroked twice: `overlay.halo` at `overlay.stroke.halo` px each
side, then the state core. See tokens.md §5 for why.

| State | Core colour | Core width | Fill | Badge |
|---|---|---|---|---|
| idle | `overlay.bubble.idle` | `overlay.stroke.core-idle` | none | outline badge, `overlay.bubble.idle` numeral |
| hover | `overlay.bubble.hover` | `overlay.stroke.core-hover` | `overlay.fill.hover` | outline badge |
| selected | `overlay.bubble.selected` | `overlay.stroke.core-selected` | `overlay.fill.selected` | **filled** badge, `color.text.on-accent` numeral |
| error (line failed) | `overlay.bubble.error` | `overlay.stroke.core-error` | `overlay.fill.error` | filled badge, warning glyph instead of a numeral |
| edited | core unchanged from its base state | — | — | a small pencil glyph appended beside the badge |
| dimmed | the state's own core at `overlay.dim.opacity` | unchanged | unchanged | dimmed with it |
| excluded (region removed from translation, MT-120) | `overlay.bubble.idle`, **dashed** (`Qt.PenStyle.DashLine`, Qt's default pattern: 4 × width on, 2 × width off) | `overlay.stroke.core-idle` | none | outline badge, `overlay.bubble.idle` numeral; the whole marker at `overlay.dim.opacity` **whether or not anything is selected** |

**Excluded is a dash, not a hue** *(added 2026-10-29, MT-120)*. The dash is the
one carrier that survives every state (A-10): hover over an excluded marker is
the `hover` row above with a dashed core; selecting it is the `selected` row -
selected core, selected fill, filled badge, **full opacity** like any selected
marker (§4.5, so the A-06 render check for `selected` is unchanged) - with a
dashed core. Only the **core** is dashed. The `overlay.halo` stroke under it
stays solid, so the two-stroke A-06 guarantee is intact along the whole path:
over dark art the dash reads as a light dashed line, over light art as a dark
line carrying light dashes, and in both the pattern is visible at every zoom
because the pens are cosmetic (8 px on / 4 px off at the 2 px idle core). The
badge is never dashed: the ordinal is the link's primary carrier (§4.2) and
stays as legible as every other badge. In the draw order (§4.8) an excluded
idle marker sits in the bottom `dimmed idle` tier. Under High Contrast
`overlay.dim.opacity` is 1.0 (§10.3), so the dash alone carries the state there
- which is why there is a dash at all.

**Why always dimmed.** Dimming already means "not the one you are working on";
an excluded region is permanently that. With nothing selected it is the only
dimmed marker on the page, and with something selected it dims with the rest
and the dash tells it apart. The alternative - full opacity, dash only - made
a removed bubble as loud as a live one, which is the wrong emphasis for a
region the user has set aside.

**Dimming is the disambiguator.** While anything is selected, every *other*
marker drops to `overlay.dim.opacity`. On a dense page of eight overlapping
bubbles that is what makes the selected one unmistakable, and it costs nothing at
small zoom.

**Edited is a glyph, not a hue.** A fourth colour on artwork would compete with
the three that carry the selection model.

### 4.4 Hover behaviour

Bidirectional and purely visual.

- Hovering a marker → that marker takes `hover`, **and** the corresponding row
  takes its hover ground. **The column does not scroll.**
- Hovering a row → the marker takes `hover`. **The canvas does not pan or zoom.**
- Hover never dims other markers, never changes the selected marker's appearance,
  and never persists after the pointer leaves.

Scrolling or panning under a hover would move content out from under the user's
pointer. This restriction is deliberate; do not "improve" it.

### 4.5 Selection behaviour

Selecting is a click on a marker, a click on a row, or a keyboard move (§4.7).

**On the art.** The selected marker takes the `selected` state; all others dim.

**In the column.** The row takes `color.surface.selected` ground, a 3px
`color.accent.base` leading bar, and a filled badge. If the row is outside the
viewport, the column scrolls it into view with `space.4` of margin
(`motion.duration.base`, `motion.easing.standard`).

**The canvas pans, conditionally, and never zooms.** If the selected region's
bounding rect is not entirely inside the viewport, the canvas pans by the
**minimum** translation that brings it fully in with `space.6` of margin,
animated at `motion.duration.base` / `motion.easing.emphasized`. If the region
cannot fit at the current zoom, it is centred instead. **Zoom is never changed by
selection** — zoom belongs to the user; `Ctrl+9` is how they ask for it.

### 4.6 The selected bubble outside the visible region — `OffscreenIndicator`

If, after any pan, the selected region is still not fully visible (it did not
fit), or the user subsequently pans or zooms it out of view, an indicator
appears: a chevron plus the region's ordinal, pinned to the viewport edge nearest
the region's centre, drawn in `overlay.bubble.selected` **with the halo**, at the
same badge size.

- It appears only for the **selected** region, never for all of them.
- Clicking it, or pressing `Ctrl+9`, recentres the region.
- It has an accessible name: "Bubble 4 is off screen. Activate to show it."
- It disappears the moment the region is fully visible again.
- There is at most one.

### 4.7 Keyboard

The workspace is three focus stops in visual order: page strip → canvas →
translation column. `Tab` / `Shift+Tab` move between them; `F6` / `Shift+F6` do
the same (Windows pane convention). The focus ring always says which.

| Key | Where | Action |
|---|---|---|
| `Up` / `Down` | column (row focused or editing) or canvas | move selection to the previous / next ordinal on this page |
| `Up` / `Down` | column (editing a line that wraps) | move the caret one visual line and leave the selection where it is. On the first visual line `Up`, and on the last `Down`, do what the row above says. A line that fits one visual line is its own first and last, so both keys move the selection, as they always have. Neither key changes the text or commits (MT-196 AC-8) |
| `Home` / `End` | column (row focused, not editing) or canvas | select ordinal 1 / the last ordinal |
| `Home` / `End` | column (editing) | caret to the start / end of the visual line; the selection does not move |
| `Enter` | canvas | move focus to the selected row's editor and begin editing |
| `Enter` | column (row focused, not editing) | begin editing |
| `Enter` | column (editing) | commit and leave edit mode |
| `Esc` | column (editing) | cancel this edit session, restore the value the field had when editing began |
| `Ctrl+R` | column | revert the focused line to the machine proposal |
| `Ctrl+Enter` | column | mark the focused line **accepted** without editing |
| `Ctrl+J` | column or canvas | disclose / hide the Japanese source text for the selected line |
| `Ctrl+E` | column (row focused, not editing) or canvas | remove the focused / selected bubble's line from translation, or restore it (toggle; §5 "Row actions"). Inert while a line is being edited |
| `PageDown` / `PageUp` | anywhere not editing | next / previous page; selection lands on ordinal 1 |
| `Ctrl+0` / `Ctrl+1` / `Ctrl+9` | canvas | fit page / 100% / fit selected bubble |
| `Ctrl+=` / `Ctrl+-` | canvas | zoom in / out one step |
| `Space` + drag, or middle-drag | canvas | pan |
| `?` | anywhere not editing | open `ShortcutSheet` |

**`Enter` on the canvas is the keyboard expression of the link** and is the single
most important binding in the app: a user holding the keyboard can select a
bubble on the art and land in the right editor without touching the mouse.

Every action above is reachable without a pointer. Nothing is hover-only —
notably the **Revert** affordance, which is a visible control on an edited row,
not a hover reveal.

**`Up` / `Down` inside a wrapped line** *(MT-196, 2026-12-30)*. The other
reading, where the keys never leave the field, was set aside: it would make
A-07's "move between lines" stop working on exactly the rows that are long.
The user was told on 2026-12-30 that the keys move through a wrapped line
first and then to the next or previous line, unless they would prefer
otherwise, and raised no objection. That is recorded as no objection, not as
an approval.

### 4.8 Overlapping regions

**Hit-testing.** A click picks, among all regions whose geometry contains the
point, the one with the **smallest area** — the innermost wins. Ties break to the
lowest ordinal. **Repeated clicks at the same point cycle** through every region
containing that point, in ascending ordinal order, wrapping. The point counts as
"the same" while the pointer stays within 3px of the first click.

**Draw order.** Bottom to top: dimmed idle (an excluded idle marker is always
in this tier), idle, hover, error, selected. Within
a tier, larger area first, so a small region is never buried by a large one. The
selected marker's core stroke is drawn last, so it is never clipped by a
neighbour's stroke. Badges are drawn above every outline.

### 4.9 Screen readers — what is promised and what is not

Qt bridges `QWidget` accessibility to Windows UI Automation. It does **not**
expose `QGraphicsItem`s: a `QGraphicsView` is a single accessible object and the
scene's contents are invisible to a screen reader. This is a real limit of the
toolkit and it is not worked around in v1.

**So the link is conveyed entirely through the list, and that is stated as the
promise:**

- the translation column is a real item view; each row has role `ListItem`, the
  `Selected` state, and a full accessible name (§5)
- the ordinal is inside the row's accessible name, so the correspondence to the
  art is describable
- a **live region** announces selection and page changes: "Bubble 4 of 12
  selected. Page 3 of 20."
- `PageCanvas` has role `Graphic` with accessible name "Page 3 of 20,
  *filename*" and a description "12 speech bubbles detected. Use the translation
  list to move between them."

**Not promised:** per-bubble screen-reader navigation of the canvas, spatial
description of the art, or reading order announced from the scene. If that
becomes a requirement, it needs a `QAccessibleInterface` implementation over the
scene and is a story of its own.

Qt has no ARIA-live equivalent. The live region is an off-screen `QLabel` whose
`accessibleName` is rewritten and then announced via
`QAccessible::updateAccessibility` with an `Alert` event.

---

## 5. `TranslationColumn` and `TranslationRow`

### Column states

| State | Appearance |
|---|---|
| loading | three skeleton rows, ground `color.surface.raised`, no spinner |
| populated | rows |
| empty (page has zero detected regions) | `EmptyState`: "No speech bubbles found on this page." + "The page will be copied to the output folder unchanged." + a `secondary` "Report this page" that copies the filename to the clipboard |
| error (the page's translation call failed entirely) | `ErrorBanner` above an empty list, with "Retry this page" |
| locked (a run or a bake is in progress) | rows read-only, text `color.text.secondary`, header states "Editing is locked while pages render." |

Column header: "Page 7 — 18 lines, 12 reviewed".

The populated list's ground is `color.surface.raised` (the base
`QAbstractItemView` rule, MT-061), which is the ground every row state above
says "per selection" over, and the ground the §5 glyph colours were measured
against (`tokens.md` §6).

### `TranslationRow` anatomy

```
[ status gutter ][ ordinal badge ][ line text / editor                  ]
                                  [ caption, when there is one          ]
                                  [ status action ]  [ Remove / Restore ]
```

> **This is the row as built** *(MT-197, 2027-01-01; the caption under the
> editor, MT-198, 2027-01-02)*: the text at the row's
> full width beside the lead, its actions under it. "The stacked row" below
> is its specification. The row before it, which MT-196 was judged against,
> had the actions beside the text: `[ status gutter ][ ordinal badge ][ line
> text / editor ][ actions ]`.

| State | Ground | Leading bar | Gutter glyph | Glyph colour |
|---|---|---|---|---|
| default (`proposed`) | `color.surface.raised` | none | hollow circle | `color.text.muted` |
| hover | `color.surface.hover` | none | unchanged | unchanged |
| focus-visible | unchanged + 2px `color.focus.ring` inset border | unchanged | unchanged | unchanged |
| selected | `color.surface.selected` | 3px `color.accent.base` | unchanged | unchanged |
| `accepted` | per selection | per selection | filled check | `color.status.success` |
| `edited` | per selection | 2px `color.accent.base` even when unselected | filled pencil | `color.accent.base` |
| `reverted` | per selection | none | outlined pencil with a return arrow | `color.text.secondary` |
| `failed` | per selection + 1px `color.status.danger` border | none | filled warning triangle | `color.status.danger` |
| `overflow` (text will not fit the bubble at `typeset.size-min`) | per selection | none | filled "shrink" glyph | `color.status.warning` |
| disabled / locked | `color.surface.disabled`, text `color.text.secondary` | per selection — the selected row keeps its 3px bar under lock (user decision 2026-11-03; A-03 is a property of the selected row in every state, and the locked column still has a current row) | unchanged, dimmed | `color.text.disabled` |
| `excluded` (the bubble is removed from translation, MT-120) | per selection; text `color.text.secondary` | none (an `edited` line's 2px bar is not shown while excluded; selection's 3px bar still is) | circle with a slash, `\N{CIRCLED DIVISION SLASH}` U+2298 ⊘ | `color.text.muted` |

**`excluded` is a status, not a disabled row** *(added 2026-10-29, MT-120)*.
The row stays selectable, focusable and hoverable, and carries a live
**Restore** control, so it takes the ordinary per-selection grounds rather than
`color.surface.disabled`, which §5 reserves for the locked column where nothing
is interactive. The editor is read-only (§6 "read-only": renders as a label,
not focusable for editing, the row stays focusable); `Enter` on the row or on
the canvas lands focus on the row and does **not** begin editing. A removed
line that was `edited` keeps its text in the field, in `color.text.secondary`,
so restoring loses nothing; `excluded` wins over every stored status for
display and the stored status returns on restore. The glyph is
`color.text.muted`, not `color.text.disabled`, because the glyph is a status
carrier (A-10) and `text.disabled` on `surface.selected` is 2.25:1 - below the
3:1 non-text floor the moment the user selects the row (AC-7), while
`text.muted` clears it on every row ground (4.99:1 raised, 3.51:1 selected;
`tokens.md` §6). The glyph itself: the same hollow circle as `proposed` with a
diagonal through it, distinct from all six existing silhouettes in one colour
at 16px (A-15.7) and from `proposed` by the slash alone, which is a deliberate
pairing - "a line, struck out" - rather than a seventh unrelated shape. The
bundled UI font does not carry U+2298, but it carries none of the other status
glyphs either (only the hollow circle is in Segoe UI itself); every one of
them already renders through Qt's fallback to Segoe UI Symbol, which has
U+2298 (measured with `QRawFont.supportsCharacter`, 2026-10-29). The gutter
colour rule is `QLabel#rowGutter[status="excluded"] { color:
@{color.text.muted}; }` in `theme.qss.in`, like every other status.

A row may be `edited` **and** `overflow` at once: the gutter shows both glyphs,
in that order, and the accessible name mentions both.

**Glyph colour is a stylesheet rule** (MT-061): `QLabel#rowGutter[status="..."]`,
one rule per status, in `theme.qss.in`. Once the application sheet is applied,
the base `QWidget { color }` rule overrides any `setPalette` colour on the
gutter (measured: all five statuses paint `color.text.primary` without the
rules), so the rules are what carry the colour, and `_render` must re-polish
the gutter after changing `status` or the selector does not re-match.

`failed` rows additionally show the error text in `type.caption`
`color.status.danger` and a `secondary` "Retry line".

**How the row's ground and bars are rendered (user decision 2026-11-03, Lead
Designer's check of 2026-11-03).** The row is a widget set with
`setItemWidget`, so Qt's `::item` highlight paints *under* it; today it shows
through only because the row is transparent. The row therefore carries every
state it paints as a dynamic property, each set and re-polished exactly as
`hovered` already is (and as the gutter's `status`), and paints its own ground
and border box (`WA_StyledBackground`, as `RunThumbnail` does):

- `hovered` — already set from the link state; the rule that paints it is
  new.
- `selected` — set by `TranslationColumn` from the list's current row.
- `status` — the row's own copy of the editor's status, set in `_render`
  beside the gutter's and the editor's.

The selected bar is the row's **only** selection carrier that clears 3:1
(A-03; `accent.base` is 5.31:1 on `surface.selected`, 7.54:1 on
`surface.raised`; the ground is 1.42:1), so it is a stylesheet rule and never
painted, so `[hc.map]` carries it (§10.4). `::item:selected` styling was
rejected: it cannot reach the gutter and badge (which must turn
`HighlightedText` on the HC selected row) and the `edited` and `failed`
borders are row borders anyway, so it would put two border boxes on one row.

**One border box, in precedence order.** QSS gives a widget one border, so
every rule below restates only the side it owns, and `theme.qss.in` authors
them in this order (later wins at equal specificity):

1. `#translationRow` — rest: no ground (the list's `color.surface.raised`
   shows), no border.
2. `#translationRow[hovered="true"]` — ground `color.surface.hover` **only**;
   hover never sets a border (the sheet's standing rule, so focus stays
   additive).
3. `#translationRow[status="failed"]` — 1px `color.status.danger` on all four
   sides.
4. `#translationRow[status="edited"]` — `border-left` 2px
   (`border-width.emphasis`, deliberately, never `bar`) `color.accent.base`.
5. `#translationRow[status="excluded"]` — `border-left: none`. (`excluded`
   replaces the stored status for display, so a row never matches both 4 and
   5; the rule is belt and braces.)
6. `#translationRow[selected="true"]` — ground `color.surface.selected` and
   `border-left` 3px (`border-width.bar`) `color.accent.base`. Wins the ground
   over hover and the left side over everything above it.
7. focus-visible (*not built*; the list owns focus today) — `focus.width`
   `color.focus.ring` on top, right and bottom, **never the left side**.

How they combine: selected + `edited` = one 3px accent bar (6 after 4, same
colour). selected + `excluded` = the 3px bar, no 2px bar. unselected `edited`
= the 2px bar alone. selected + `failed` = 3px accent on the left, 1px danger
on the other three sides — the frame loses only its left edge, and failure is
still carried by the ⚠ glyph and the caption (A-10). hovered + selected = the
selected ground (6 after 2). Focus (when built) + selected + `failed` = the
ring on three sides and the bar on the left, the danger frame fully covered:
the one place focus is not purely additive on a row, for the same reason as
§2's drop target (one border box), and the status stays carried by glyph and
caption. Locked: the bar persists (the table above).

Nothing moves: the bars are painted over the row's leftmost pixels and no
state change alters the row's geometry or the gutter's position. If a
measurement shows a reflow, the fix is the one the primary button and the
summary scroll area already use — author a constant transparent border at rest
and let states change `border-color` only — never a per-state margin.

What a test asserts, under the application sheet (never `styleSheet()` on the
widget): with row *k* selected, its columns 0, 1 and 2 are every pixel
`color.accent.base` and column 3 is `color.surface.selected`; every unselected
row's columns 0–3 are `color.surface.raised`; selecting *k+1* moves the bar;
the row's geometry and the gutter's position are unchanged across selection;
the hovered row's ground is `color.surface.hover` and the selected-and-hovered
row's is `color.surface.selected`; each combination above is one parametrised
case over the same sampler; and, by fixture table, the three contrast ratios
above. The High Contrast form is §10.4.

**Accessible name** (one string, in this order):

> "Bubble {n} of {total}. Japanese: {ocr, or 'not read'}. English: {text}.
> {status}." where status ∈ "machine proposal" | "accepted" | "edited" |
> "edited, then returned to the proposal" | "translation failed: {reason}" |
> "text will not fit the bubble" | "removed from translation".

**A region the pipeline left as art text** *(MT-146)* reads `removed from
translation, read as art text` in place of `removed from translation`, and its
row shows the caption `Left as drawn: read as art text` in the row's caption
slot (where a failed row's error text goes). Glyph, colour, marker and actions
are the excluded row's, unchanged: only the caption says who left it out.
Restore makes it an ordinary included region; Remove after that is the user's
own act and is recorded as `user`.

**A line whose numbers differ from the Japanese** *(MT-156)* shows, in the same
caption slot, the sentence

> Japanese {ja}; English {en} - numbers differ, check the page

where each of `{ja}` and `{en}` is that side's numbers, ascending, joined with
", ", or the word `none`; the sides are separated by "; " (ASCII hyphen, no
thousands separator, no terminal full stop): `Japanese 100; English 1000 -
numbers differ, check the page`. The numbers lead because they are what the
user compares against the page (user decision 2026-11-20). It is a **warning, not a status**: gutter glyph, glyph colour,
leading bar, ground, border and row actions are the line's own status's,
unchanged, and there is no marker on the canvas, in the gutter, in the page
strip or in the column header. The words are the only carrier, so no colour
carries anything (A-10). It is not announced (A-12's list is closed).

- **Which rows.** `proposed`, `accepted`, `edited` and `reverted`, on the text
  the row shows. Never `failed` or `excluded`, and never a line with no
  English yet (a run in progress).
- **When it changes.** On a commit (Enter, Accept, Revert, focus leaving the
  editor), a save outcome, or the row being given a new line. Not per
  keystroke. The row grows by the caption's height when it appears and
  shrinks when an edit makes the numbers agree.
- **Accessible name.** The name above, then one space, the sentence and a full
  stop: "… machine proposal. Japanese 100; English 1000 - numbers differ,
  check the page." The name carries it whenever the line
  differs, whatever the slot is showing.

**The caption slot holds one caption, unstyled, in this order** (first that
applies): "Not saved: {reason}" · the failed line's reason · `Left as drawn:
read as art text` · the numbers sentence. Only the save error can sit over a
numbers sentence, and the accessible name still carries the sentence while it
does. The slot (`rowErrorCaption`) has no stylesheet rule: every caption
inherits the row's text colour, which is what keeps it the guaranteed pair on
the selected row and under High Contrast. The `type.caption`
`color.status.danger` this section asks of the failed row's caption was never
built; colouring the slot is one design story for all its captions, not yet
cut.

**The caption wraps** *(MT-198, built 2027-01-02: `_RowCaption`,
`src/mangatl/ui/workspace.py`)*. Every caption in the slot is shown whole, on
as many lines as its text needs at the width it has, and the row is as tall
as those lines. It breaks between words, and inside a word too long for a
line (a path or an identifier in a save error), so no line is wider than the
caption. The text is shown as its characters and is never read as markup:
`<b>disk</b>` in a save error shows its tags. Nothing is elided: no ellipsis,
no tooltip, no limit on the number of lines; a caption is as long as its
message. A line break in a reason starts a new line (checked by script only;
no test pins it). The caption takes no focus and its text cannot be selected.
It is laid out again when its text, its width or its font changes, so
narrowing the column can add a line and the row's height follows. Where it
sits, the width it gets and the row's heights are in "The stacked row" below
(item 3, "Width the text gets", "Height").

With Segoe UI 13px (MT-198 "Baselines" and its `## Notes`, GREEN; a caption
line is 17px): each of the app's own captions that was measured is one line
at a 560px column, the numbers sentence with five numbers a side among them
(a sentence with more or longer numbers was not measured). The numbers
sentence for `Japanese 100; English 1000` (353px of text) is two lines at
280, 300 and 380; "the translation did not line up with this bubble" (268px)
is two lines at 280 and 300 and one at 380. A save error is as long as the
exception's text: "Not saved: " and 80 letters with no space between them is
four lines at 280 and 300, three at 380 and two at 560. MT-156's
`## Design notes` D-6 has the numbers sentence's text widths, and the first
wording this one replaced.

### The stacked row — decided 2026-12-30, built 2027-01-01 (MT-197)

> **Status: as built.** Decided by the Lead Designer on 2026-12-30, after the
> user's answer to MT-196 Q-2 ("Should the English get the row's full width,
> with the buttons underneath?": "Yes, full width"), and built by MT-197
> (`TranslationRow`, `src/mangatl/ui/workspace.py`); the wrapping caption
> under the editor by MT-198, 2027-01-02 (item 3 and the "Height" table's
> caption rows, measured again on that build). "Today" in this
> subsection, in the text and in both tables, is the row before MT-197, with
> the actions beside the text. The mock's real-font figures below were
> measured again on the built row and stand (MT-197 `## Notes`, GREEN,
> 2027-01-01: gutter cell 18, badge 7 a digit, one-line editor 30, short row
> 74, the five buttons, the 151-character line). Two things to read with
> it:
>
> - **Two rest states at a narrow band of widths** (MT-197 `## Notes`, "The
>   scroll-bar edge", by script on `offscreen`, six `failed` rows). Where the
>   pair fits without the list's scroll bar and not with it (there, a column
>   of 304 to 315px), and the list is at least as tall as the one-line rows
>   and shorter than the two-line rows, the row rests either on one line
>   with no scroll bar or on two lines with it, depending on the size it was
>   reached from. Each is a correct state, it never oscillates, and with the
>   UI font two lines are not reached at any supported width.
> - The two lists that end this subsection ("What a test asserts", "Existing
>   tests this legitimately changes") were written before the build; what the
>   tests assert and which assertions changed is in MT-197's Contract (C-6).

**Why.** With the actions beside the text, a `proposed` row gives the text
94 of a 280px column, 114 of 300, 194 of 380 and 374 of 560 (measured), so a
151-character line wraps to 15, 11, 6 and 3 visual lines. With the actions
under it the same line takes 5, 5, 3 and 2.

**Anatomy.** Three strips in one row, top to bottom; the middle one only when
there is a caption:

```
380px column, a proposed line whose numbers differ, a page of 10 to 99 lines

 8  18   4  14  4                      320                          8
|..|glyph|..|no.|..|<------------------- editor ------------------>|..|
     ○       12    +----------------------------------------------+
                   | The ferry leaves the harbour at nine, so      |   8 above
                   | everyone who wants a seat by the window       |
                   | should be on the pier well before then ...    |
                   +----------------------------------------------+
                     Japanese 9; English 19 - numbers differ,          4 above
                     check the page
                   [ Accept ]                            [ Remove ]    4 above, 4 below

280px column, a short accepted line          280px, the two actions do not fit

     ✓       12    +--------------------------+        [ Retry line ]
                   | Fine.                    |                  [ Remove ]
                   +--------------------------+
                                    [ Remove ]
```

1. **Lead** (left, beside the first visual line): the status gutter, then the
   ordinal badge, in that order, as today. The gutter is a cell of fixed
   width, the widest of the six status glyphs in the gutter's font (18px
   measured, the warning triangle), glyph centred. The badge is a cell as wide
   as the page's largest ordinal (7px a digit measured), number centred. Both
   cells are as tall as a one-line editor and sit at the row's top, so glyph
   and number are centred on the **first** visual line however tall the text
   grows. Fixed cells are new: today the gutter is as wide as its glyph, so
   the text's left edge wanders between 27 and 45px from row to row
   (measured). In the stacked row every text on a page starts at one x.
2. **Text**: the editor (§6), from the lead to the row's right padding. It is
   the only thing on its strip to the right of the lead.
3. **Caption** (when there is one; the order of precedence is unchanged):
   under the editor, its text starting at the editor's text inset so that
   text, caption and the first action's label share a left edge, ending at
   the editor's right edge. The inset is read from the editor whenever the
   row is rendered, resized or laid out anew, never a constant (9px
   measured). **It wraps**, and is exactly as tall as its text ("The caption
   wraps" above). In this anatomy the caption is narrower than today's by
   the width of the lead and the inset, and today's was one line, clipped at
   the row's width, so the stacked row was not finished until the caption
   wrapped (MT-198). A row with no caption has no caption strip and no gap
   for one.
4. **Actions**: one strip under the editor (under the caption when there is
   one), spanning the editor's width. The status action (`Accept`, `Revert`
   or `Retry line`; at most one) is at the **left**, its left edge on the
   editor's left edge. `Remove`, or `Restore` on a removed row, is at the
   **right**, its right edge on the editor's right edge. A row with no status
   action (`accepted`, `reverted`, removed) shows its one button at the right.

**Spacing.** Row padding `space.2` (8) on the top, left and right and
`space.1` (4) at the bottom, under the actions. `space.1` between gutter,
badge and editor, and between the strips. `space.2` at least between two
buttons. The row's own left border (the 2px and 3px bars, the failed frame)
is painted inside the padding and moves nothing, as today.

**Why these positions.** The number leads because it is the primary carrier
of the link (§4.2) and the eye finds a line by it. The status action starts
where the text starts, so accepting line after line is one x down the column
at any column width. Remove sits at the far end, away from the routine
action, and Remove and Restore occupy the same place, so a mistaken Remove is
undone without moving the pointer.

**Width the text gets** (measured 2026-12-30 on a mock of this anatomy under
the packaged sheet, real fonts, Segoe UI 13px; a page of 10 to 99 lines; the
list's frame takes 4px of the column and its scroll bar, when the rows
overflow, 12 more):

| Column | Editor | Text area | Text area with the scroll bar | Caption's text | Today, `proposed` row: editor |
|---|---|---|---|---|---|
| 280 | 220 | 202 | 190 | 211 | 94 |
| 300 | 240 | 222 | 210 | 231 | 114 |
| 380 | 320 | 302 | 290 | 311 | 194 |
| 560 | 500 | 482 | 470 | 491 | 374 |

A page of at most 9 lines gains 7px. A character averages 5.95px, so the text
area holds about 34, 37, 51 and 81 characters a visual line.

**Width the caption gets.** "Caption's text" is the width a caption's lines
are broken at: from the text's left edge to the editor's right edge, which
is the editor's width less the inset on the left only, so 9px more than the
editor's text area (measured on the built row, MT-198 `## Notes`, GREEN,
2027-01-02, real fonts). It is 12px less when the list's scroll bar shows
(219 measured at a 300px column). Before MT-198 the one-line caption had
260 / 280 / 360 / 540.

**Height** (same mock; "today" is measured on `main`):

| Row | Today | Stacked |
|---|---|---|
| a line that fits one visual line, any status, no caption | 53 | 74 |
| the same with a one-line caption | 72 | 95 |
| the same with a two-line caption (the numbers sentence, one number a side, at 280 to 380) | 72, clipped | 112 |
| the same with a three-line caption (the numbers sentence, five numbers a side, at 280, and at 300 with the scroll bar) | 72, clipped | 129 |
| the 151-character line at 280 / 300 / 380 / 560, no scroll bar | does not show (MT-196 fixes it; then about 286 / 218 / 133 / 82 beside the actions) | 142 / 142 / 108 / 91 |

A caption adds `space.1` and 17px a line: 95, 112, 129, then 146 for four
lines (measured on the built row with real fonts, MT-198 "Baselines" and
`## Notes`, GREEN, 2027-01-02, which confirm the 95 and 112 the mock gave).
"Today" had one caption line whatever the text.

74 = 8 + 30 (editor) + 4 + 28 (actions) + 4. The short row costs 21px more
than today: a page of twelve short lines is 888px tall against 636. That is
the price of the decision and it is paid on every row, including the
`accepted` rows whose strip holds only Remove. It is not avoidable while
every action stays visible (A-07) and the text keeps the full width: the two
ways of saving the strip are below, under "Considered and set aside".

**The actions: `secondary`, at the row size.** All five are `secondary`
buttons (§1): the bare button rule, `color.surface.raised` ground, 1px
`color.border.interactive`. They are **28px high** (A-05's minimum, fixed by
the layout, not by the sheet) with `space.2` horizontal padding and no
vertical padding: measured `Accept` 57, `Revert` 55, `Retry line` 72,
`Remove` 65, `Restore` 63 wide, against 35px high and 63 to 80 wide today.
That is the whole of the "quieter" treatment: smaller, and out of the text's
line. They are **not** `ghost`, which "Row actions" below said until
2027-01-02 and no story built, for two measured reasons. A `ghost` button has no
boundary, and A-02 asks 3:1 of every control's boundary. And giving it one
does not rescue it: 1px `color.border.interactive` on the selected row's
ground is 2.5:1 (computed), where the `secondary` button's border sits
against the button's own raised ground, 3.5:1 whatever the row ground. Under
High Contrast `secondary` already resolves to a guaranteed pair on the
selected row (§10.4) and `ghost` would not.

States: rest, hover (`color.surface.hover`), pressed, focus-visible (2px
`color.focus.ring`; 15:1 on raised, 10.7:1 beside the selected ground,
computed) and disabled (the locked column; still focusable, tooltip says why)
are §1's, unchanged. The row has no loading state of its own. The tooltips on
Remove and Restore are unchanged.

**When two buttons do not fit on one line.** Let *need* be the two visible
buttons' width hints plus `space.2`. While *need* is at most the strip's
width they share one line, as drawn. When it is more, the strip becomes two
lines, `space.1` apart: the status action on the first, at the left; Remove
on the second, at the right. Judged on every render and every change of
width. No button is ever clipped, elided, hidden or shrunk below its hint,
and the row never hints wider than the column. With the UI font this does
not happen at any supported width (the widest pair, `Retry line` and
`Remove`, needs 145 of the 208px the strip has at a 280px column with the
scroll bar showing, and display scaling scales both). It does happen on the
`offscreen` test platform, whose fonts are about twice as wide (measured:
252 needed of 210 at 280), so it is reachable from a test and must be
tested.

**Keyboard and focus.** Tab order inside a row is unchanged and now reads in
visual order: editor, then the status action, then Remove or Restore.
`Enter`, `Esc`, `Ctrl+R`, `Ctrl+Enter`, `Ctrl+E`, `Up` and `Down` are
unchanged (§4.7). Focus on a button changes nothing about that button's
size: the 2px ring replaces the 1px border and is drawn inside the button's
own width and height (measured, MT-197 `## Handoff: RED -> GREEN`, "Focus
and a button's width": every button the same size and hint before, during
and after focus, at 280, 300, 380 and 560px, on `offscreen` and with real
fonts under the `windows11` style; a window on a real screen was not
measured). It moves nothing else either: not the editor, not the other
button, not the row's height. Every target is at least 28 by 55.
A button that takes focus by Tab or by a press is scrolled into the list's
view by the least amount that shows all of it, and not at all when it
already is (MT-197 R-1). When its own row's caption comes or goes, a
focused button that was at least partly in view is kept in view, and one
the user had scrolled wholly out of view is left where it is (R-4, R-8).
A click is judged by where the button was when the press was aimed: a
release there acts even if the button has since moved, and a release only
on the button's new place does nothing (R-3).

**Every caption and state, placed.**

| Row | Lead glyph | Caption | Actions (left ... right) |
|---|---|---|---|
| `proposed` | ○ | none | Accept ... Remove |
| `accepted` | ✓ | none | ... Remove |
| `edited` | pencil | none | Revert ... Remove |
| `reverted` | pencil with return arrow | none | ... Remove |
| `failed`, nothing returned | ⚠ | "no translation was returned" | Retry line ... Remove |
| `failed`, empty OCR | ⚠ | "no text was read in this bubble" | Retry line ... Remove |
| `failed`, misaligned | ⚠ | "the translation did not line up with this bubble" | Retry line ... Remove |
| removed by the user | ⊘ | none | ... Restore |
| removed, left as art | ⊘ | "Left as drawn: read as art text" | ... Restore |
| any of the first four, numbers differ | its own | the numbers sentence | its own |
| any row whose save failed | its own | "Not saved: {reason}" (outranks the others) | its own |

Grounds, bars, borders, glyphs, glyph colours, the accessible name, the
announcements and what each action does are unchanged. A failed row's 1px
danger frame is the row's, so it goes round all three strips.

**Considered and set aside.**

- *Status, number and actions together on one line under the text*
  (`[text, the row's whole width]` over `[○ 12  Accept ... Remove]`). The text
  gains the lead's 40px and the strip is never nearly empty. Set aside: the
  number would follow its text instead of leading it, so in a column of rows
  with no rule between them a number can be read with the text below it, and
  on a tall wrapped row it is far from the line's first words. §4.2 makes the
  number the carrier of the link; it stays where the eye starts.
- *The same, but above the text.* The number leads and the text is the full
  width, but the buttons are then over the text, which is not what was asked
  ("buttons underneath"), and Tab would run editor, then back up to the
  buttons.
- *Actions beside a short text and under a long one.* It saves the strip on
  most rows. Set aside: Accept would sit in a different place from row to
  row, and typing past the edge of a short line would move the buttons while
  the user types.
- *Actions only on the selected row.* It saves the strip on all rows but one.
  Set aside: accepting down the column becomes two clicks a line, and A-07
  wants every action a visible control.
- *`ghost` buttons.* Above.

**What a test asserts** (for the story that builds this; none of it is
MT-196's). Per status: the gutter's left edge is left of the badge's, the
badge's is left of the editor's, and each visible button's top is at or below
the editor's bottom (and the caption's, when shown). The editor's left edge
is the same on every row of a page whose glyphs differ. The status action's
left edge equals the editor's; Remove's and Restore's right edge equals the
editor's. With the column at 280, 300, 380 and 560 the editor's width is the
list viewport's width less the lead and the padding, compared against
measured widths and never a constant from this file. Tab from the editor
reaches the status action and then Remove. The two-line strip, on a row
whose *need* exceeds the strip: both buttons wholly inside the row, neither
overlapping, Remove below the status action. Focusing a button changes no
other widget's geometry and not the row's height. Every button is at least
28px high. The row's hint is never wider than the list's viewport.

**Existing tests this legitimately changes** (named, not edited, 2026-12-30):

- `tests/ui/test_line_review_workspace.py::test_the_row_reads_gutter_then_badge_then_editor_then_actions`:
  its second half asserts each visible button's x is **greater than** the
  editor's. In the stacked row the status action's x **equals** the editor's.
  Its first half (`gutter_x < badge_x < editor_x`) still holds, and its
  docstring quotes the anatomy line this subsection replaces.
- Nothing else pins the order by position. The two Tab tests in
  `tests/ui/test_region_exclusion.py` (`test_tab_reaches_remove_last_after_accept_on_a_proposed_row`,
  `test_tab_reaches_restore_on_a_removed_row`) and
  `tests/ui/test_link_workspace.py`'s "badge is not leading" assert what stays
  true. `tests/ui/test_translation_row_selected_bar.py` and
  `tests/ui/test_translation_row_status_borders.py` assert that selection
  moves no row, gutter, badge or editor, which stays true; their fixtures
  carry a precondition that all six rows lie inside one viewport, and taller
  rows may need the fixture's window made taller, with no assertion changed.
  Not run against a build of this anatomy, because there is none.

### Row actions

Always visible on the row when applicable — **never hover-only**:

- `Revert` (`secondary`) — present whenever status is `edited`
- `Accept` (`secondary`, check glyph) — present whenever status is `proposed`
- `Retry line` (`secondary`) — present whenever status is `failed`
- `Remove` (`secondary`) — present on every row whose status is not `excluded`,
  **last** in the row's tab order, after whichever of the three above is
  shown. Removes the bubble's line from translation (`Ctrl+E`, §4.7). Tooltip:
  "Leave this bubble out of translation. Nothing on the page is erased."
- `Restore` (`secondary`) — present whenever status is `excluded`, and then the
  row's **only** action. Tooltip: "Put this bubble back into translation."

> **Variants, as built** *(Lead Designer 2026-12-30; built by MT-197,
> 2027-01-01)*. No `ghost` rule was ever built, and `ghost` is withdrawn for
> these: all five are the bare `secondary` button at the 28px row size, as
> "The stacked row" above decides and says why. Until 2027-01-02 the list
> above said `ghost` for four of them; which action shows when, the tab
> order and the tooltips never changed.

**Remove, not Ignore, not Delete** *(2026-10-29, MT-120; EPIC-10 Q-4)*. The
word is the user's own ("that text should be removed"), it is what the counts
do - the column header's "N lines" drops by one - and it pairs with Restore.
What it must not suggest is erasure: EPIC-10 Q-1 settled that a removed region
is **left as drawn**. So the label is never "Delete", the accessible status
phrase says what it is removed *from* ("removed from translation"), the marker
stays on the art (dashed, §4.3) and the tooltip says so in one sentence.
"Ignore" was considered and set aside: it reads as dismissing a warning the
app raised rather than as the user's own decision about a bubble, and
"Ignore" / "Restore" is not a pair.

Hover-revealed actions were rejected: every one of these is a routine part of the
review loop, they must be keyboard-reachable, and one of them (Revert) discards
the user's typing.

---

## 6. `LineEditor`

An inline editor inside the selected row. `type.editor`, ground
`color.surface.sunken`, 1px `color.border.interactive`, `radius.sm`.

| State | Appearance |
|---|---|
| read-only (row not being edited) | no border, no ground; the text renders as a label |
| focus / editing | ground `color.surface.sunken`, 2px `color.accent.base` border, caret `color.text.primary` |
| dirty (uncommitted change) | as editing, plus a filled dot in the status gutter and the `Esc` hint in `type.caption` |
| committed → `edited` | border animates out over `motion.duration.fast`; row takes the `edited` state |
| committed → `reverted` | the text now equals the proposal exactly; row takes `reverted` |
| disabled / locked | ground `color.surface.disabled`, text `color.text.secondary`, not focusable for editing but the row stays focusable |
| error (commit failed to persist) | 2px `color.status.danger` border and a caption "Not saved: {reason}". The text is **kept in the field**; a failed save never silently discards typing. |

**One logical line.** The editor accepts a single line. `Shift+Enter` does
nothing; pasted newlines collapse to single spaces on paste. There is no way to
force a line break, because the brief forbids manual line-break control — the
typesetter chooses breaks. This is not a limitation to work around later; it is
the non-goal.

**The text wraps; the line does not** *(MT-196, Lead Designer 2026-12-30)*.
The editor shows its text over as many **visual lines** as the text needs at
the editor's width, breaking at a word boundary where there is one and inside
a token where there is not, and it is exactly as tall as that takes. It
follows every change of text and of column width. It never scrolls in either
direction and has no scroll bar: the column's list is the only thing that
scrolls (`layout.md`, "Scrolling"). A visual wrap is never a character. The
editor still holds **one logical line**, as above, and what is saved,
reverted, accepted and read to assistive technology is that one string with
nothing added where the visual lines broke.

- **Inset.** The first glyph sits 9px in from the editor's left edge and the
  first visual line 6px down from its top, in both the rest and the focused
  state. That is where the single-line field put them. The wrapping widget
  brings a 4px document margin of its own that cannot be removed (MT-196,
  Contract "Baselines": at margin 0 the caret at a line's right edge falls
  outside the visible area), so the sheet's padding gives way instead:
  `QPlainTextEdit#rowEditor { padding: @{border-width.hairline}px
  @{space.s1}px; }`. The vertical pixel is the one the 2px focus ring takes
  beyond the 1px rest border.
- **Height.** One visual line is 30px (17px line, Segoe UI 13px, measured),
  each further visual line 17px more: 5 lines 98px, 3 lines 64px.
- **Focus moves nothing.** The focus ring is painted over the rest border and
  the pixel of padding beside it. The text area's position and size, the
  number of visual lines and the row's height are identical focused and
  unfocused (measured 2026-12-30 on PySide6 6.9.3: 48 of 48 cases, on the
  `windows` and `offscreen` platforms, including a re-polish while focused).
  A mechanism that breaks this is wrong; §5's "Nothing moves" covers the
  editor too.
- **The border must be painted under the Windows 11 style.** Measured
  2026-12-30: with Qt's `windows11` style under the application sheet, which
  is what the app runs on, a `QPlainTextEdit` paints **no** sheet border,
  neither the 1px rest border nor the 2px focus ring, while a `QLineEdit`
  beside it paints both. Under `fusion`, which the `offscreen` test platform
  uses, both are painted, so the suite cannot see the difference unless a
  test asks for `windows11` by name (`-style windows11` reproduces it on
  `offscreen`). A-02 and A-04 need both, and §10.5 needs them more. One
  arrangement measured to paint both under `windows11`: a plain bordered box
  (`WA_StyledBackground`, a `focused` property re-polished as the row's
  `selected` is) around a frameless editor. The mechanism is the developer's;
  the painted border and ring are not optional.
- **Keys inside a wrapped line** are §4.7's "column (editing)" rows.
- **Read-only** (a removed row): the same wrapping, the same height rule, text
  `color.text.secondary` on every visual line.

**Emphasis markers are literal text.** `*italic*` and `**bold**` appear as
written; the editor is plain, not rich. See typeset-font.md §7.

**Persistence.** A commit (Enter, or blur) writes to the chapter's working state
**on disk**, debounced 500ms. Edits must survive a crash: this user reviews for
hours and losing an hour of typing is the worst thing this app can do to them.
*(This has an architecture consequence — a per-chapter sidecar that is written
during review, not only at bake. Flagged to the Lead PO.)*

### `SourceDisclosure`

The Japanese OCR text for the selected line, collapsed by default, toggled by
`Ctrl+J` or a `ghost` disclosure control. `type.body`, `color.text.secondary`.
States: collapsed / expanded / unavailable ("OCR text not available for this
bubble"). Collapsed by default because the user reads English down the column and
the Japanese is a check, not the content.

---

## 7. Review status — what "looked at" means

**Decision: "looked at" is not inferred. It is an explicit act.**

Inferring review from scroll position or focus would mark lines reviewed that the
user skimmed past, and success measure S1 ("at least 80% of lines accepted
as-is") would then be measuring scrolling. So:

| Persisted status | How it is reached |
|---|---|
| `proposed` | the default; nothing has happened |
| `accepted` | the user pressed `Ctrl+Enter` or the Accept control — explicitly said "this is fine" |
| `edited` | the committed text differs from the machine proposal |
| `reverted` | the line was edited, and the committed text now equals the proposal exactly (via `Ctrl+R` or by retyping it) |
| `failed` | the pipeline could not produce a line |

**Reviewed** = `accepted | edited | reverted`. `reverted` counts as reviewed
because it was a deliberate act, and it is displayed distinctly from `proposed`
so the user can see they already looked.

Counters: per page in the column header and the page strip glyph; per chapter in
the workspace footer.

**Review does not gate the bake.** This is a first-pass tool; blocking render
until every line is ticked would fight the workflow the brief describes. Instead
`BakeConfirmDialog` states the number plainly: "6 of 340 lines were never
reviewed. Render anyway?" with the unreviewed lines listed by page.

---

## 8. Run progress

### `RunProgressPanel`

- **Overall**: determinate bar, `color.accent.base` fill on `color.surface.sunken`,
  `motion.easing.linear`, label "Page 7 of 20" in `type.numeric`.
- **Current page**: the page thumbnail with markers appearing as they are
  detected, beside a `PageStageStepper` - see `RunThumbnail` below.
- **Elapsed** and **estimated remaining**, `type.numeric`. The estimate appears
  only after **3** pages complete; before that, "estimating…". A confident wrong
  number is worse than none.
- **Completed pages**: a list, each with its own cost in `type.numeric`.
- **Stop run** (`destructive`). Its confirm dialog offers three choices, not two:
  "Finish the current page, then stop" (default) / "Stop now" / "Keep going".
  Pages already completed are always kept, and the dialog says so.

States: `idle` (hidden) / `running` / `paused` (not in v1) / `finished` /
`stopped-by-user` / `stopped-by-budget` / `failed`.

### `RunThumbnail` (MT-062)

- **Placement**: row `run-current-page` in the panel column where the stepper
  was: thumbnail left, `PageStageStepper` right, top-aligned, `space.4` apart.
- **Box**: `run-thumbnail`, fixed **120 × 160 px**; ground
  `color.surface.sunken`, `border.width.hairline` `color.border.subtle`, radius 0
  (stylesheet rule `#run-thumbnail`). 160 px ≈ 2.2× the `PageStrip`'s 72 px, in a
  ≤ 720 px column; 3:4 fits a single page.
- **Image**: the page's own `width × height` (from the `Chapter`, never the decoded
  image) scaled by `s = min(118/w, 158/h)` into the 1 px-inset content box
  `(1, 1, 118, 158)`, centred, smooth-scaled; painting clipped to that box.
  Polygon points map as `rect.topLeft() + p·s`.
- **Markers**: outline only - no fill, no ordinal badge, no states, no dimming
  (illegible at ≈1/10 scale, and the thumbnail is not interactive). A-06 holds
  unchanged: all halo strokes (`overlay.halo`, `overlay.stroke.core-idle +
  2·overlay.stroke.halo` = 6 px) then all core strokes (`overlay.bubble.idle`,
  `overlay.stroke.core-idle` = 2 px), cosmetic, round join. No animation.
- **States**: empty frame before the first page (keeps the layout still) →
  `PageStarted` shows the page, markers cleared → `RegionsDetected` for that
  page replaces the markers; for any other page, nothing. Run end, abort and
  skips change nothing: the last page stays in view. An undecodable image
  leaves the frame empty, markers still drawn on the page rect, and never
  raises an `ErrorBanner`.
- **Accessibility**: role `Graphic`, `Qt.NoFocus`. Name (set by the thumbnail
  itself, `show_page` being given the ordinal - MT-062 PO-4): `No page started` / `Page {n}: detecting text
  regions…` (U+2026) / `Page {n}: {k} text regions found` / `Page {n}: 1 text
  region found` / `Page {n}: no text regions found`; no live announcement.
  Description `The page image could not be opened.` while the image failed to
  decode, empty otherwise.
- **High Contrast**: frame follows §10.2 panels; markers unchanged (A-15).

### `PageStageStepper`

Four labelled steps for the current page: **Detecting → Reading → Translating →
Done**. A single spinner over a 20-second-per-page operation tells the user
nothing. Step states: pending (`color.text.muted`) / active (`color.accent.base`,
with the only indeterminate indicator on screen) / done
(`color.status.success` check) / failed (`color.status.danger` triangle, and the
stepper stops advancing so the failure point is visible).

### `CostReadout`

Present during the run **and** in the workspace header afterwards. The $2/chapter
budget is a hard constraint and this is the component that makes it observable.

Anatomy, left to right:
`$0.83` (`type.numeric-lead`) · `of $2.00` (`type.caption`, `color.text.muted`) ·
a 4px meter bar · `~$1.18 projected` (`type.caption`).

| State | Trigger | Appearance | Copy |
|---|---|---|---|
| **unknown** | before the first priced call | figure reads `$—`, meter empty and `color.border.default` | "Cost appears after the first page." **Never shows `$0.00`** — an unmeasured cost displayed as zero is a lie the user would act on. |
| **normal** | spend < 75% of budget | figure `color.text.primary`, meter fill `color.text.muted` | projection shown once ≥ 2 pages are priced |
| **approaching** | spend ≥ 75% **or** projection ≥ 100% | meter fill `color.status.warning`, a warning triangle glyph beside the figure | "projected $2.34 — over budget". Announced once through the live region. |
| **exceeded** | spend ≥ 100% | figure and meter fill `color.status.danger`, filled warning glyph | — |
| **aborted** | the run stopped because the budget was reached | figure frozen, meter full and `color.status.danger` | accompanied by the banner below |
| **idle / post-run** | run finished | figure `color.text.primary`, meter `color.text.muted`, caption "final" | — |

Projection is `spend_so_far / pages_priced × total_pages`, shown only once
`pages_priced ≥ 2`.

**Colour is not the only carrier**: the figure, the budget and the projection are
always present as text, and `approaching`/`exceeded` add a glyph.

**Budget-abort banner.** An `ErrorBanner`, not a modal — the user must be able to
go straight to reviewing what did complete:

> **Run stopped at page 14 of 20 — the $2.00 budget was reached.**
> Pages 1–13 are translated and can be reviewed and rendered.
> `[ Review pages 1–13 ]` `[ Change budget… ]`

The budget is a **setting** with a default of $2.00, not a constant. "Change
budget…" is only an honest action if it exists.

**Failed banner** (MT-059). A `RunAborted` whose reason is neither `budget` nor
`cancelled`. Same `ErrorBanner` shape and place. `{n}` = ordinal + 1, `{kept}`
= ordinal, `{reason}` = the runner's reason verbatim (never a traceback):

> **Run stopped at page {n} of {total} — page {n} failed.**
> {reason}
> Pages 1–{kept} are translated and can be reviewed and rendered.
> `[ Review pages 1–{kept} ]`

With `{kept}` = 0 the last line is `No pages were translated.` and there is no
action. The body is the reason and the survival line joined by `\n`. The
`CostReadout` is left exactly as it was - `aborted` is the budget's state
only. When the banner has an action, focus moves to it; it activates on Space,
Return and Enter. The stepper's failed step state stays designed but unbuilt
(deferred). A cancellation (`cancelled`) shows no banner.

**Consistency-pass banner** (MT-141, D-3). The pass runs after the last page
(per-page run) or after the last batch job is collected; a `RunAborted` with
no page at that point is the pass refused or failed, never a page. Same
`ErrorBanner` shape and place, on whichever panel is showing - the
`RunProgressPanel` or the `BatchWaitingPanel` - and the same words on both:

> **Consistency pass not run — the budget would be exceeded.**
> Every page is translated and can be reviewed and rendered.
> `[ Review the chapter ]`

A failed pass leads with `Consistency pass failed.` and the runner's reason
on its own line, then the same survival line and action. No `Run stopped at
page…`: nothing stopped at a page. "Would be exceeded" because the guard
refuses the call before it is made; no figure, because the waiting panel after
a reopen has no ceiling to name. The `CostReadout` goes `aborted` for the
refusal only. Focus moves to the action; the review opens from it and from
nothing else.

**The run screen** (MT-059). Started from the intake, the window's central
widget is the `RunProgressPanel` alone; the title stays `mangatl`; no focus stop
while running.

### `BatchWaitingPanel` (MT-113, MT-141)

What the window shows while a submitted batch is waited for. Plain labels, in
order, each also a line of the panel's accessible name:

- `batch-submitted` - `Submitted {n} pages as one batch at HH:MM; waiting for
  Gemini.` (`{k} batches` for several).
- `batch-projection` - `Projected $x of $y`; hidden on a reopen, which has no
  stored projection.
- `batch-last-checked` - `Last checked HH:MM.`, or `Last checked HH:MM:
  {Error}: {message}` after a poll that raised.
- `batch-pass` (MT-141, D-4) - `Checking the chapter for consistency…`
  (U+2026) once every job has been collected and the pass is running; empty
  and hidden before that, and cleared when the consistency-pass banner above
  takes over.

A job the provider reports failed shows `Batch job failed — Gemini reports it
{state}.` / `Its pages were not translated.` with no action.

---

## 9. Supporting components

### `EmptyState`

Icon (`color.text.muted`), headline `type.title`, body `type.body`
`color.text.secondary`, and **an action**. An empty state that only names the
emptiness is a missed instruction: every one in this app says what to do next.
Instances: no chapter loaded; no bubbles on this page; no pages reviewed yet.

### `ErrorBanner`

Full-width, ground `color.surface.raised`, 1px and a 3px leading bar in
`color.status.danger` (or `warning`), glyph, headline `type.body-strong`, body
`type.body`, up to two actions. Dismissible only when the condition is
recoverable. Role `Alert`, announced once.

### `Toast`

Bottom-right, `elevation.e2`, auto-dismiss after 6s, never carries the only copy
of anything, never carries the only action. Variants info / success / warning /
error. Enters with opacity + 8px rise (`motion.duration.slow`); under reduced
motion it appears without the rise. Focus is never stolen.

### `BakeConfirmDialog`

Modal, `elevation.e2`. States the output folder path, the page count, the
unreviewed-line count and the list of pages containing them, and any `overflow`
or `failed` lines. Primary "Render 20 pages", secondary "Cancel". Focus is
trapped while open and returned to the invoking control on close.

### `RerunDialog` (MT-125)

Modal, `elevation.e2`, title and accessible name "Run again" - the button's own
word, as "Render pages" names both its button and its dialog. Built from
`rerun_preview`'s value, reads nothing, starts nothing. Plain-text lines, top to
bottom, each absent rather than empty when it does not apply; the dialog's
accessible description is the visible lines joined by `\n`:

| Line | Copy |
|---|---|
| what runs | "{n} of {m} pages still to run." (noun follows `{m}`: "1 of 1 page still to run."). With nothing to run: "Every page is done. Nothing to run." |
| stages | "{k} to detect, {k} to clean, {k} to read, {k} to translate." - one clause per stage with pages pending, in stage order, non-zero only; no noun, no plural. `ocr` is said as *read*. Absent with nothing to run. |
| estimate | "Estimated cost to translate {t} pages: {estimate}." / "... 1 page: ..."; `format_usd`. Absent when no page is to be translated. |
| budget | "{spent} spent of the {ceiling} budget." / "Nothing spent yet of the {ceiling} budget." (never `$0.00`). Over budget: " The estimate is over budget." appended (`CostEstimate`'s sentence), or " The budget is already spent." when there is no estimate line. The frame takes `CostEstimate`'s warning hairline; the sentence carries the state (A-10). |
| actions | primary "Run {n} pages" / "Run 1 page", secondary "Cancel", Cancel left of the primary. With nothing to run: "Close" alone. |

Focus starts on the primary (else on "Close"); `Esc` and Cancel reject. The
sentence informs and never blocks: the primary stays enabled over budget, as
"Start run anyway" does. Focus is trapped while open and the workspace returns
it to "Run again" on close.

### `ShortcutSheet`

Opened with `?`. A read-only two-column list of every binding in §4.7. Closes
with `Esc`. It exists because the review loop is keyboard-first and there is no
other place the bindings are discoverable.

---

## 10. High Contrast deltas

*Added 2026-09-12. Every table above describes the default (dark) theme and is
unchanged. This section is the **delta** under a Windows contrast theme, so that
a story implementing §3–§9 can read its own component's HC behaviour in one
place. Floor: `accessibility.md` **A-15**. Reasoning and the full token mapping:
[`high-contrast.md`](./high-contrast.md).*

Two facts govern everything below:

- **Colour carries nothing under HC** beyond "selected" and "disabled" — every
  surface is `Window`, every foreground `WindowText`, selection is
  `Highlight`/`HighlightedText`. §1's four button variants become two
  appearances; the three status hues become one. **A-10** is what makes that
  survivable, and it is not re-openable here.
- **The HC boundary is the edge of the page pixmap.** Chrome follows the contrast
  theme. The artwork and everything painted on it does not.

### 10.1 `Button` (§1)

| Variant | HC |
|---|---|
| `primary` | `Highlight` ground, `HighlightedText` label, no border |
| `secondary` | `Window` ground, `WindowText` label, 1px `WindowText` border |
| `ghost` | **gains a 1px `WindowText` border.** Without a ground and without a border it is indistinguishable from a label, and A-02 requires every interactive control to have a visible boundary |
| `destructive` | `Window` ground, `WindowText` label, **2px** `WindowText` border |

`destructive` losing its red is a real loss and the 2px border is the whole
mitigation, alongside the label wording and the confirm dialogs that already
guard both destructive actions in the app (`Stop run`, `BakeConfirmDialog`).
Recorded as a cost rather than hidden.

- **hover** — a 1px `WindowText` outline, **never** a ground change (a ground
  change would make hover identical to selection).
- **pressed** — ground `Highlight`, label `HighlightedText`.
- **disabled** — label `DisabledText`, border `DisabledText`. Still focusable,
  still carries the tooltip saying why.
- **loading** — unchanged; the indicator is `WindowText`.

### 10.2 `WorkspaceShell`, `PageStrip`, panels (§3)

Every region's ground is `Window`, so the surface ramp no longer separates them.
**Borders do all of it:** 1px `WindowText` between page strip, canvas and
translation column, and around the header and footer; the splitter handle carries
a visible `WindowText` line. `elevation.e1` is `Window` + 1px `WindowText`; `e2`
is `Window` + 2px `WindowText` and **the drop shadow is not painted** — a blurred
translucent shadow on a flat maximum-contrast ground is invisible or noise.

Layout, the 1440px breakpoint, the minimum window size and every spacing value
are unchanged. High Contrast is not a layout change.

`PageStrip` rows: current → `Highlight` ground, `HighlightedText` text, leading
bar `HighlightedText`; hover → 1px `WindowText` outline; the seven page-status
glyphs all become `WindowText` and are distinguished by silhouette (A-15.7) —
**except on the current row, where the glyph and the index are
`HighlightedText`** (user decision 2026-11-03): `WindowText` on `Highlight` is
not a pair Windows guarantees (A-15.2), the pair rule outranks "every glyph is
`WindowText`", and silhouette still carries the status.

**Why an override rule is needed** (Lead Designer's check 2026-11-03). The base
rule of §`PageStrip` resolves through `[hc.map]` to `background-color:
Highlight; border-left: 3px solid Highlight` — `color.accent.base` maps to
`Highlight` — so under HC the bar vanishes into its own ground. The override
template restates, under the same selector verbatim, `border-left:
@{border-width.bar}px solid @{hc.HighlightedText}` and `color:
@{hc.HighlightedText}`, plus `#pageRow[current="true"] QLabel#pageGlyph {
color: @{hc.HighlightedText}; }` (the glyph's own per-status rules are more
specific than the row rule and would otherwise keep `WindowText`); both
selectors must also exist in the base. The test's control: the base alone
composed under HC paints the current row's columns 0–3 all `Highlight`; with
the override, columns 0–2 are `HighlightedText` and column 3 `Highlight`. The
hover outline above is not built (the strip has no hover plumbing) and, when it
is, must be reconciled with the override template's rule that hover rules set
no border — it is a later story's question, not this one's.

### 10.3 `PageCanvas` and `BubbleMarker` (§3, §4)

**The markers do not change.** Every `overlay.*` colour is exempt and keeps its
authored value, because a contrast theme cannot reach the user's scan and the
two-stroke halo-plus-core pair of **A-06** already clears 3:1 against both
extremes of the artwork — which no single HC colour can (`tokens.md` §5).
Substituting `WindowText` into a marker would replace the guarantee with exactly
the single flat colour §5 exists to rule out.

Three deltas, and only three:

1. **`overlay.dim.opacity` is 1.0** (A-15.6). Nothing is dimmed on purpose under
   a setting whose entire point is that nothing is low contrast on purpose. The
   selected marker is still unmistakable: 3px core against 2px, an
   `overlay.fill.selected` wash where idle has none, and a **filled** ordinal
   badge against an outline one — and per §4.2 the ordinal is the primary carrier
   of the link, with colour secondary. That is what actually carries the bubble ↔
   line link under a contrast theme.
2. **`color.canvas.frame` becomes `WindowText` at 2px.** It is the line that tells
   an HC user where the application stops and the artwork begins.
3. **The viewport focus ring** becomes `WindowText` at `focus.width`, keeping its
   halo (which becomes `Window`, so ring and halo are the guaranteed pair and one
   of the two always shows).

`color.canvas.surround` **stays `#5F5F5F`** — it is a viewing condition, not
chrome, and adopting a pure-black or pure-white `Window` would put an extreme of
the greyscale directly against a scan made of the same extremes, destroying the
page boundary an HC user needs most (high-contrast.md §6). Its L\*≈40, chosen for
unrelated reasons, is what licenses (2) and (3): white clears 6.39:1 against it
and black 3.29:1. A user-edited theme could still break that, so A-15.9 makes it
a runtime check with a fallback to the authored values, for the canvas boundary
only.

`color.canvas.page-edge` is likewise exempt. It is single-stroked and therefore
has no contrast against a scan with a black page border — a **pre-existing** A-06
gap, not one HC introduced, and raised separately.

`OffscreenIndicator`: unchanged, it is painted over artwork.

### 10.4 `TranslationRow` and status glyphs (§5, §7)

| State | HC |
|---|---|
| default (`proposed`) | ground `Window`, text `WindowText` |
| hover | **1px `WindowText` outline**, no ground change |
| focus-visible | 2px ring in the foreground of the ground it sits on — `WindowText` on `Window`, **`HighlightedText` on `Highlight`** (A-15.8) |
| selected | ground `Highlight`, text `HighlightedText`, 3px leading bar `HighlightedText`; **the gutter glyph and the ordinal badge are `HighlightedText` too** (user decision 2026-11-03: the guaranteed pair outranks "every glyph is `WindowText`"; silhouette still carries the status, A-15.7) |
| `edited` | the 2px leading bar becomes `WindowText` on `Window`; on the selected row the selected bar (3px, `HighlightedText`) replaces it, as in §5 |
| `failed` | the 1px danger border becomes 2px `WindowText`; the error caption is `WindowText` |
| disabled / locked | text and glyph `DisabledText`; the selected row keeps its bar (§5, user decision 2026-11-03) |

**Why override rules are needed** (Lead Designer's check 2026-11-03). The
base `#translationRow[selected="true"]` rule of §5 resolves through `[hc.map]`
to `background-color: Highlight; border-left: 3px solid Highlight`, because
`color.accent.base` maps to `Highlight` — the bar vanishes into its own
ground. The override template restates, under the selectors verbatim,
`border-left: @{border-width.bar}px solid @{hc.HighlightedText}` and `color:
@{hc.HighlightedText}` on the selected row, and `#translationRow[selected="true"]
QLabel#rowGutter { color: @{hc.HighlightedText}; }` (the gutter's per-status
rules are more specific than the row rule and would otherwise keep
`WindowText`); the `failed` row's `border-width` is restated as
`@{border-width.emphasis}`, as `RerunDialog[overBudget]`'s already is. Each
selector must also exist in the base. The test's control: the base alone
composed under HC paints the selected row's columns 0–3 all `Highlight`; with
the override, columns 0–2 are `HighlightedText` and column 3 `Highlight`. The
§5 hover ground, `color.surface.hover`, maps to `Window`, so under HC hover
paints no change until the 1px outline above is built; that outline must then
be reconciled with the override template's rule that hover rules set no
border — a later story's question.

Every gutter glyph becomes `WindowText` (on the selected row, `HighlightedText`,
as above), so **the silhouette is the only carrier of status**. Five of the six
are already distinct in one colour. The sixth is not:

> **`edited` (filled pencil) and `reverted` (outlined pencil with a return arrow)
> differ by fill and by a small appended arrow.** At 16px in one colour that is
> not a reliable distinction, and §7 makes it load-bearing — `reverted` means "I
> looked at this and put it back", and S1 depends on the two not being confused.
>
> **Under HC, `reverted` is a return arrow alone, no pencil.** Whether the dark
> theme should adopt the same single glyph set is an open decision for the
> product owner; it would amend §7 and MT-017.

A row that is both `edited` and `overflow` still shows both glyphs in that order,
and the accessible name still mentions both. Accessible names are unchanged in
every mode — they were never carrying colour.

**The stacked row (§5, decided 2026-12-30, built by MT-197) needs no new HC
rule.** Its actions are `secondary` buttons, so §10.1's row applies as it
does today: `Window` ground, `WindowText` label, 1px `WindowText` border, and
on the selected row a `Window` box on the `Highlight` ground whose label is the
guaranteed pair, `WindowText` on `Window`. That is one of the reasons they are
not `ghost` (§5).

### 10.5 `LineEditor` (§6)

Read-only is a label on `Window`. Editing: ground `Window`, **2px `WindowText`
border** (the `surface.sunken` well is gone with the ramp, so the border is the
whole affordance), caret `WindowText`. Dirty adds the gutter dot in `WindowText`.
The commit-failed state's danger border becomes 2px `WindowText` and **the text
is still kept in the field** — that rule is about data, not colour, and does not
change.

**The editor wraps (§6) and nothing here changes with it** *(MT-196)*: every
visual line of a long text is `WindowText` on `Window`, on an ordinary row and
on a removed one. Because the 2px `WindowText` border is the whole affordance,
§6 "The border must be painted under the Windows 11 style" applies here with
more force: an editor whose border is not painted is, under HC, bare text on
the window.

### 10.6 `CostReadout` (§8) — five states, none of them told apart by colour

The sharpest collapse in the app after the canvas: `approaching` leans on
`color.status.warning` and `exceeded` on `color.status.danger`, and under HC both
are `WindowText`. The budget is a hard product constraint, so the five states
must stay distinguishable. **Under HC the meter is decorative and the glyph and
the text carry the state:**

| State | Figure / caption | Glyph | Meter |
|---|---|---|---|
| `unknown` | `$—` + "Cost appears after the first page." | none | empty, 1px `WindowText` border |
| `normal` | `$0.83` + "of $2.00" | none | fill = spend / budget |
| `approaching` | figure + "projected $2.34 — over budget" | **outline** triangle | fill = spend / budget, 2px border |
| `exceeded` | figure + "over budget" | **filled** triangle | fill = full |
| `aborted` | figure frozen + "Run stopped — budget reached" | filled triangle | fill = full, 2px border |

The `(figure text, glyph, meter fill)` triple is unique across all five, which is
the assertable form (A-15.7). `unknown` still shows `$—` and **never `$0.00`** —
that rule was never about colour.

### 10.7 `ErrorBanner`, `Toast`, dialogs (§9)

`ErrorBanner`: ground `Window`, **2px `WindowText` border all round** plus the
3px `WindowText` leading bar, glyph and text `WindowText`. The danger and warning
variants are no longer distinguishable by colour, so the **glyph must differ** —
filled triangle for error, outline triangle for warning — and the headline
wording already does. Role `Alert`, announced once: unchanged.

`Toast`: `Window` + 2px `WindowText`, no shadow. The four variants are
distinguished by glyph and wording. It still never carries the only copy of
anything and never carries the only action, which is what makes the collapse
safe.

`BakeConfirmDialog`, `RerunDialog`, `ApiKeyDialog`, the settings warning
`QMessageBox`, `ShortcutSheet` - every dialog the sheet styles: `Window` + 2px
`WindowText` on all four edges, one `QDialog` rule in `theme_hc.qss.in`
(MT-131). `QFileDialog` is native and not styled. Focus trap and focus return
unchanged. `RerunDialog`'s over-budget border collapses to `WindowText` like
every other, and a second override widens its hairline to the same 2px so it is
not the one thinner dialog (the user's decision, 2026-11-02, MT-131); the
sentence already carries the state.

### 10.8 A live change loses nothing

Switching a contrast theme on or off while the app runs re-composes and re-applies
the stylesheet and repaints the canvas, preserving the selected region, the
column's scroll position, the canvas zoom and pan, and **uncommitted text in an
open `LineEditor`** (A-15.10). Announced once through the live region; no notice,
banner or toast.

### 10.9 `ChapterSummary` and `CostEstimate` (§2)

*Added 2026-10-01 (MT-058).* Both bordered boxes in the summary - the order
notice and the cost estimate - lose their colour: `color.status.warning` and
`color.border.subtle` both resolve to `WindowText`, so under HC the estimate's
**normal** and **over-budget** borders are identical, and the order notice's
border looks like any other. Nothing is lost, because neither box was ever told
apart by colour: the over-budget state is the sentence `The estimate is over
budget.` on line 2, and the notice is its lead sentence (A-10). Text is
`WindowText` on `Window`; the copy, the lines and the layout are unchanged. No
glyph is added under HC, since there is none to distinguish.

This needs **no rule in `theme_hc.qss.in`**: the change is one of value, not of
rule. The base rules for `#summary-cost-estimate` (both states) and the order
notice already resolve their tokens through `[hc.map]` (`color.border.subtle`,
`color.status.warning`, `color.text.*` → `WindowText`; `color.surface.raised` →
`Window`). The override template is for rule changes only (`tokens.md` §12.1).
