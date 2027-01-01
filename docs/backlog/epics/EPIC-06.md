---
id: EPIC-06
title: Cleaning and typesetting — the pages come out looking like a release
status: todo
stories: [MT-019, MT-065, MT-020, MT-021, MT-066, MT-027, MT-123, MT-173, MT-199, MT-200, MT-201, MT-202, MT-203]
---

## Goal

The Japanese disappears from inside the detected regions, the bubble interior is
reconstructed underneath, the edited English is fitted into the bubble in
standard scanlation lettering style, and the finished pages are written to the
sibling folder. The brief's bar: the baked page should look like a normal English
release, not like a machine's output.

## Why now

This is the half of the value that is pure grunt-work replacement — the hours of
erasing and fitting that the brief says dominate the manual workflow. It comes
after the review workspace because baking the wrong English beautifully is worse
than useless, and because the review screen is what decides the strings this epic
renders.

## Done when

A reviewed chapter bakes to a sibling folder of pages with no surviving Japanese
pixels inside any cleaned region, English centred in each bubble with sensible
line breaks at a size that fits, and nothing outside a detected region touched
anywhere on the page.

## Stories

- **MT-019** — inpainting: erase within the mask, reconstruct the interior
  including screentone and hatching. The logic and the model session only.
- **MT-065** — the clean stage: a run stores a cleaned image for every page,
  resumes and invalidates like the other stages. Split out of MT-019 by the
  user on 2026-10-02 (MT-019 PO-2). `--no-translate` runs clean too (user,
  2026-10-02, MT-065 PO-1).
- **MT-020** — typesetting: real glyph metrics, line breaking, fitting into the
  region polygon, italic and bold for emphasis.
- **MT-021** — bake and export: atomic per-page writes to `<input>_en/`, same
  filenames, same order. The `mangatl` command line bakes through it (MT-021
  PO-3).
- **MT-066** — the workspace's Render command and `BakeConfirmDialog`. Split out
  of MT-021 by the user on 2026-10-03 (MT-021 PO-2).
- **MT-027** — the app-wide lettering-font override, and what happens when the
  configured font is missing, unparseable, or short of the glyphs and styles
  comic lettering needs. Last in the epic because it records its fallback on
  MT-021's `BakeReport`.

- **MT-199** (fix; filed 2026-12-30) — a block is centred on the middle of
  its fitting area's box or on the area's centre of area, whichever sets
  it larger, so English in a lopsided balloon (a second lobe, a tail, an
  L-shaped space) is no longer set small or overflowed. Measured on the
  development pages only: 89 of 252 blocks larger, 25 by a tenth or more,
  none smaller. The inset is not in it (MT-199 `## Notes`, Q-2).
- **MT-202** (chore; filed 2026-12-31) — the same blocks in less time.
  MT-199 left lettering 1.95 times slower. Profiled: 55 % of the time is
  the fitting area being rebuilt for every size tried. Recommended first
  of the three below: it waits for nobody.
- **MT-200** (fix; filed 2026-12-31) — in a very tall, thin balloon a
  block may not be a column of one-word lines: at most twice as tall as
  its widest line, where that costs under a fifth of the size. From the
  user's verdict on MT-199's sheet ("i accept the 30px 6 lines just for
  those examples, where the bubble is very tall and thin"). One of 252
  development blocks changes (p084:0, 36 px in 11 lines to 32 px in 6);
  no ordinary balloon is touched. Waits for the user on two pictures and
  for the Lead Designer on three numbers.
- **MT-201** (feature; filed 2026-12-31; after MT-200) — the inset the
  user approved on 2026-12-08 (MT-187 Q-3): thinner, about 0.08 in place
  of 0.12, and measured on the balloon's inscribed width in place of its
  box. The value is the Lead Designer's, set before the criteria freeze.
  Measured at 0.08: 232 of 252 development blocks larger, 145 by a tenth
  or more, none smaller.
- **MT-203** (fix; filed 2026-12-31; before MT-201) — two texts in
  balloons drawn joined are each lettered in their own part whenever
  the interiors found for them overlap, not only when one holds the
  other's centre. From the user's question on the lettering sheet ("Are
  you not able to split 7 across the merged bubbles"). Measured on the
  development pages only: one pair of texts lettered over each other
  today (p065 1/3) and five pairs of areas sharing pixels, none of
  either after; six of 252 blocks change, two smaller, three larger.

## The user's chapter review, recorded 2026-12-30

The user read a whole lettered chapter, on held-out pages, and judged it
**by reading the English, not against the Japanese**. The translations
were judged fine: no line read wrong. Their main complaint is size: "The
text still seems a little small compared to bubbles", and of single
balloons "small and egregious". No number is taken from those pages.
MT-199 is filed from it, derived on the development pages; the inset
(MT-187 Q-3, "File it", 2026-12-08) is MT-201.

## Deliberately not in this epic

**Art-integrated sound effects.** Nothing outside a detected bubble region is
ever modified — not erased, not typeset, not listed. The brief calls this the
hardest thing in manga cleaning and says doing it badly is worse than not doing
it. Also out: any overlay or layered output format; the output is baked pixels.

**Per-bubble font or size control** stays a non-goal. The user's 2026-09-12
decision added *one app-wide* font override (MT-027) and nothing else; the brief
§5 now records that reading explicitly so the line does not move again by
accident.
