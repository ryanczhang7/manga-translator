# O5 — the typeset lettering font

*Resolves open question O5 from the product brief. Owner: Lead Designer.*

**Decision: Shantell Sans, version 1.011, SIL Open Font License 1.1.**

---

## 1. The filter

The brief and the packaging constraint give three hard requirements, in order of
how many candidates they kill:

1. **Redistributable inside a shipped Windows installer.** The app is a frozen
   Windows build; the font file ships inside it. This is a licence question with
   a legal answer, not a taste question.
2. **A real bold and a real italic.** Not a synthesised oblique applied at render
   time. Manga lettering uses italic for internal thought and off-panel dialogue
   and bold for shouting, on nearly every page; a slanted comic face reads as a
   mistake in a bubble.
3. **The punctuation English manga lettering actually uses** — ellipsis, em dash,
   en dash, curly quotes, and the ability to set `?!`.

---

## 2. The choice

| | |
|---|---|
| Family | **Shantell Sans** |
| Version | 1.011 (released 2024-06-01) |
| Licence | **SIL Open Font License 1.1** |
| Designers | Stephen Nixon / Arrow Type; concept and creative direction Shantell Martin; Cyrillic by Anya Danilova |
| Obtained from | `https://github.com/arrowtype/shantell-sans` — the release archive, not a font aggregator |
| Styles used | the static instances: Regular, Italic, Bold, Bold Italic |

**Why it clears the filter.**

- **Licence.** OFL 1.1 is the licence the upstream repository itself declares. OFL
  1.1 expressly permits bundling and redistribution of the font, including inside
  and with software, provided the font files are not sold on their own and the
  copyright and licence travel with them. Both obligations are mechanical and are
  written up in §5 below.
- **Real italic.** Shantell Sans carries an **Italic axis with drawn letterforms**
  — the upstream documentation describes glyphs *redrawn* for the italic rather
  than slanted. This is the requirement that eliminated the runner-up.
- **Real bold.** The Weight axis runs 300–800, so there is genuine weight to reach
  for, and an ExtraBold available later for shouting without faking it.
- **Coverage.** Upstream claims 380+ characters across 380+ Latin and Cyrillic
  languages, with extensive diacritics. That is comfortably more than English
  lettering needs.
- **Fit.** It is a monolinear marker hand, which is what hand lettering is. At
  Bounce = 0 and Informality = 0 it sets as a calm, even comic body face.

**Ship the static instances, not the variable font.** The variable font needs
FreeType variation support in whatever rasteriser the render pipeline uses, and
that is an avoidable dependency on a build flag. The static instances are in the
same release. The exact filenames in the release archive must be recorded in the
architecture document by the story that vendors the font — the names in
`tokens.toml` (`ShantellSans-Regular` etc.) are the *style requirement*, and the
intake test in §6 is what pins the real files.

---

## 3. What it costs us, stated plainly

Shantell Sans is **not** Wild Words, and the baked pages will not be
indistinguishable from a Comicraft-lettered release. It is a marker hand rather
than the slightly irregular pen hand of the scanlation default; it is a touch
more contemporary and a touch less "comic book". Someone who letters manga will
notice.

That is accepted, because the alternative is an installer that redistributes a
font it has no right to. The brief's bar is "looks like a normal English
release", and a clean, correctly-weighted marker hand set with real italics and
real bolds clears that bar; a pirated Wild Words would clear it more precisely
and would be indefensible.

**The escape hatch, proposed to the Lead PO as a scope question.** Because
`typeset.font.family` is a token, a single **app-level** setting — "lettering
font file" — would let a user who *owns* a Wild Words licence point the app at
their own file and get exactly the house look. This does not violate the brief's
non-goal, which forbids *per-bubble* font pickers, not one application setting.
It is not designed here; it is named as a v1-or-v1.1 decision for the Lead PO.

---

## 4. Alternatives, and why they lost

| Candidate | Licence position | Verdict |
|---|---|---|
| **Wild Words / CC Wild Words** (Comicraft) | Commercial, per-seat, sold through the foundry and MyFonts. Not redistributable. | **Out on licence.** This is the de facto scanlation standard and the reason "standard scanlation style" is ambiguous at all. Note for anyone who searches: several aggregator sites claim a "CC Wild Words Roman" exists under OFL. That claim is not credible — "CC" is Comicraft's own family prefix — and it must not be relied on. |
| **Anime Ace, Manga Master, Digital Strip** (Blambot) | Blambot's own terms: the Pro fonts may never be redistributed, and *embedding* a font in third-party software requires a paid perpetual licence. The free tier is for independent comic creation, not for bundling in a product. | **Out on licence**, despite Anime Ace being what most open-source manga tools ship. Those tools are not a licence opinion. |
| **Komika family** (Apostrophic Labs) | Freeware of uncertain provenance; the foundry is long defunct and the embedded licence text is ambiguous. | **Out.** Ambiguity is disqualifying when the file goes into an installer. |
| **SF Cartoonist Hand** (ShyFoundry) | Freeware; redistribution terms not clearly stated upstream. | **Out**, same reason. |
| **Comic Neue** 2.x (Craig Rozynski) — OFL 1.1 | Licence is fine: OFL 1.1, confirmed upstream. | **Out on requirement 2.** Its "italics" are **obliques** — the family and its Angular sibling ship light/regular/bold with slanted equivalents at ~12°, not drawn italics. It also inherits Comic Sans's letter shapes, which is a liability rather than a neutral in comic lettering. This was the runner-up and is the fallback if Shantell Sans is rejected on looks. |
| **Comic Relief** — OFL | Licence fine. | **Out on requirement 2**: Regular and Bold only, no italic at all. |
| Single-weight OFL hands (Patrick Hand, Caveat, Gloria Hallelujah, Permanent Marker, Architects Daughter) | Licence fine. | **Out on requirement 2**: no bold, no italic, or neither. |

---

## 5. Licence obligations this project must actually perform

OFL 1.1 is permissive but it is not "do nothing". Three mechanical duties, all of
which a story can implement and a test can check:

1. **`OFL.txt` ships alongside the font files** inside the installer, in the same
   directory as the `.ttf`s, unmodified.
2. **The copyright and licence notice is reproduced** in the app's About/Licences
   screen along with the designer credit.
3. **The font files are never sold separately and are never renamed** in a way
   that implies a different origin. If the project ever subsets or modifies the
   font, the Reserved Font Name rule applies and the modified file must not keep
   the name "Shantell Sans" — so **v1 does not subset the font.**

---

## 6. Confidence, and the check that replaces guessing

**Licence confidence: high.** OFL 1.1 is declared by the upstream project
repository itself, which is the primary source; it is not inferred from an
aggregator, and every aggregator claim encountered while researching this was
either restating that or — in the Wild Words case — visibly wrong.

**Coverage confidence: not verified, and deliberately not asserted here.** I have
not inspected the font's `cmap`. Rather than guess, the requirement becomes a
test the font-vendoring story must carry:

> Load each shipped face and assert its character map covers, at minimum:
> `U+0020`–`U+007E` (ASCII), `U+2018 U+2019 U+201C U+201D` (curly quotes),
> `U+2013 U+2014` (en and em dash), `U+2026` (ellipsis), `U+00A0`,
> `U+00E9 U+00FC U+00F1` (representative diacritics for transliterated names).
> Assert the four faces report distinct `OS/2` style bits — that Bold is bold and
> Italic is italic in the file, not at render time.

`U+203D` (interrobang) is **not** on that list. Scanlation convention sets `?!`
as two glyphs, which is what the typesetter will emit, and demanding a glyph the
convention does not use would fail a font for no reason. If the interrobang is
present, nothing uses it.

---

## 7. Lettering rules that come with the font

These are typesetting decisions, and they belong with the font choice.

- **Sentence case, not all caps.** American comics letter in caps; manga
  scanlation does not, and Wild Words-style releases are mixed case. Matching the
  convention the user already produces matters more than matching comics
  generally.
- **Centred horizontally and vertically** in the bubble's inscribed area, with
  `typeset.padding-ratio` of clearance: 0.08 of the bubble's *inscribed width*,
  the diameter of the widest circle that fits inside its outline. A tail, a
  spike or a second lobe widens a bubble's box without widening the bubble, so
  the clearance is not measured on the box; for a plain oval or rectangle the
  inscribed width is the short axis (MT-201).
  The centre is one point for the whole block: every line's middle is at its x
  and the block's vertical middle is at its y. It is the middle of the bounding
  box of the area left inside that clearance, unless the block fits only about
  that area's centroid or is set strictly larger about it, and then it is the
  centroid; in a symmetric bubble the two are the same point (MT-199).
- **Line breaking**: break on spaces, and after a hyphen the text already
  holds. A word is broken with a drawn hyphen only as a last resort, under the
  rule in §7.1;
  prefer a break after terminal punctuation; among candidate break sets, choose
  the one minimising the difference between the longest and shortest line, so the
  block sets as the rough diamond conventional lettering uses. There is **no
  manual line-break control** — brief §5 forbids it.
- **Fit**: shrink from `typeset.size-max` toward `typeset.size-min` in
  `typeset.size-step` page-pixel steps until the block fits. If it does not fit at
  `size-min`, set it at `size-min` anyway and **flag the bubble as `overflow` on
  the review screen** so the human sees the problem before baking rather than
  after. Silently shrinking past legibility is the failure mode this rule exists
  to prevent.
  The largest size is not always the one taken. In a very tall, thin
  balloon (its fitting area at least `typeset.tall-balloon-ratio` = 4.0
  times as tall as the widest circle that fits inside it) the height never
  runs out, so the largest size is the one that stacks the words one to a
  line; a stack more than `typeset.column-max-ratio` = 2.0 times as tall
  as its widest line is a *column*, and the largest block that is not a
  column is set instead, provided it is at least
  `typeset.column-min-size-ratio` = 0.8 of the column's size. Otherwise
  the column stands, and no other balloon is touched (MT-200).
- **Emphasis contract.** The stored English line is plain text that may carry
  `*italic*` and `**bold**` markers. The line editor shows those markers
  literally — the editor stays a plain single-line field, which keeps it
  keyboard-simple and diffable — and the typesetter resolves them to the real
  Italic and Bold faces. A literal asterisk is escaped `\*`. Nested or unbalanced
  markers are rendered literally rather than guessed at.
- **Line height** `typeset.line-height` = 1.08. Comic lettering sets tight.

### 7.1 Breaking a word

Decided 2026-12-08 for MT-187, on the user's answers of that day: a word may
break "when it helps", at "proper hyphenation" points and inside a run of one
repeated letter. This replaces "never hyphenate; never break a word" (MT-020).
The reason for the reversal is measured, not aesthetic: the balloons were drawn
for vertical Japanese, so they are tall and narrow, and a block that may not
break a word is set at whatever size makes its longest word fit on one line,
with the height above and below left empty.

A hyphen is still a cost to the reader. Every clause below exists to keep the
break a letterer's last resort rather than the typesetter's habit. Clauses
marked *(taste)* are this document's choice where practice allows more than
one answer; the rest are ordinary lettering and typesetting practice.

The numbers are design tokens. MT-187 adds them to `tokens.toml` under
`[typeset]` beside `hyphenate`; the names here are the names to use.

| Token | Value | Meaning |
|---|---|---|
| `hyphenate` | `true` | a word may be broken under this section |
| `hyphenate-language` | `"en-US"` | the pattern set the dictionary points come from |
| `hyphenate-min-before` | `2` | fewest letters of the word before a break |
| `hyphenate-min-after` | `3` | fewest letters of the word after its last break |
| `hyphenate-min-gain` | `1.10` | a broken block must be at least this many times the unbroken size |
| `hyphenate-max-consecutive` | `2` | most lines in a row that may end in a drawn hyphen |
| `hyphenate-stretch-run` | `3` | this many of one letter in a row makes a stretched word |

**W-1. When a word may break at all.** First set the block as before, breaking
on spaces and the text's own hyphens only: call that the *unbroken block* and
its size `U`. A block with a broken word is used instead only when

- the unbroken block overflows at `size-min`, and some broken block fits at any
  size; or
- a broken block fits at a size of at least `hyphenate-min-gain` x `U`
  (so 14 needs 16, 17 needs 19, 25 needs 28, 38 needs 42, and 39 or more is
  never broken, because 42 is the cap).

Otherwise the unbroken block stands, exactly as it is today. The broken block
used is the one at the largest size at which any fits. It follows that a word
is never broken at a size where the words fit whole, and that a text with
spaces enough to fill the balloon is never touched. *(taste: the 1.10. Practice
says only "do not hyphenate for a gain nobody can see"; one size step is not
seen, a tenth is.)*

**W-2. Which words can break.** A *word* is a run of characters between
spaces (U+0020 or U+00A0). It is *breakable* only if it has this shape: any
marks, then one unbroken run of the letters A-Z and a-z, then any marks, where
a mark is any character that is neither a letter nor a digit. So `Emergency!!`,
`...unexpected`, `"Impossible!"` and `'Impossible'` are breakable. A word is
never broken if it holds

- a digit anywhere (`Operation7`, `3rd`, `1970s`): a number split from its
  unit or its word is misread;
- an apostrophe with a letter on both sides (`couldn't`, `doctor's`): the
  contraction is the unit the eye reads;
- a hyphen or dash of its own between letters (`twenty-three`): it already has
  a break, after that hyphen, with nothing inserted, and a second hyphen in one
  compound is a ladder;
- any other character inside its letters (`U.S.A.`, `and/or`), or a letter
  outside A-Z and a-z (`café`): out of the pattern set's alphabet.

*(taste: `doctor's` could be set `doc-`/`tor's` in practice. The one-shape rule
is kept because it is small and errs toward not breaking.)*

**W-3. Where it can break.** Only between two letters of the word's letter
run, never beside a mark: leading marks stay with the first fragment and
trailing marks with the last, so `!!` or `...` is never alone on a line and
never separated from its word. Which gaps between letters are allowed depends
on the kind of word:

- A **stretched word** has `hyphenate-stretch-run` (3) or more of the same
  letter in a row somewhere in it, compared without case (`Ouuuccchhhh`,
  `Noooo`, `Aaaargh`). English has no such word, so this is always a drawn-out
  sound. It may break only *inside* such a run, between two of the same
  letter. The dictionary is not asked (the patterns answer nonsense for it).
  A gap at the edge of a run is not allowed: it can leave a cluster no one can
  sound (`Aaaa-`/`rgh`).
- An **ordinary word** may break only at the points the `en-US` hyphenation
  patterns give for its letter run, looked up in lower case, so a shouted
  `EMERGENCY` breaks where `emergency` does. A word the patterns give no point
  for is not broken (`strength`, `through`, `July`, `surgery`).

**W-4. Fragment sizes, for both kinds alike.** Counting letters only, never
marks: at least `hyphenate-min-before` (2) letters before the first break, at
least 2 letters in every fragment, and at least `hyphenate-min-after` (3)
letters after the last break. No fragment is ever a single letter, and no word
of four letters or fewer breaks, which also keeps short capitals such as `FBI`
and `NASA` whole. There is no separate rule for longer acronyms: in a balloon a
run of capitals is far more often a shout than an acronym, and the two cannot
be told apart. *(taste: 2 and 3 are the values the pattern sets were built
for; stretched words use the same pair so there is one rule, not two.)*

**W-5. How many.** At most `hyphenate-max-consecutive` (2) lines in a row end
in a drawn hyphen, so a word is in at most three pieces. The last line never
ends in a drawn hyphen (a break means the word continues). The last word of
the block may break: most of the balloons this is for hold one word.
*(taste: 2; some houses allow 3.)*

**W-6. The mark.** A drawn hyphen is U+002D HYPHEN-MINUS, set immediately
after the last letter of the fragment with no space, in the face (regular,
italic, bold, bold italic) of that letter. It is U+002D and not U+2010 because
U+002D is in the coverage the font must have (§6) and is the hyphen the text
itself uses, so the two look the same on the page. Its advance counts toward
the line's width and its ink must lie inside the fitting area like any glyph.
It is drawn on the page only: the stored English never gains it, and the line
editor never shows it.

**W-7. Choosing among broken blocks.** At the size W-1 picks, among the splits
that fit: the fewest drawn hyphens first; then the existing measure (the
split that fills its lines most evenly); then the existing tie-breaks. Fewer
hyphens beats better balance.

**W-8. What does not change.** Sizes, line height, the inset, centring, the
overflow rule and its flag. A block that still fits nowhere overflows at
`size-min` as the unbroken block, with no word broken. There is still no
manual control: a reviewer who dislikes a break rewrites the line.

**Worked examples.** Dictionary points are those of the `en-US` set as
shipped in pyphen 0.19.0 (`hyph_en_US`), read with 2 before and 3 after. A
different pattern source may move them; the story's tests pin whichever source
it ships. `/` is a line end. "May be set" lists every allowed form; which is
used, if any, is W-1 and W-7.

| Text | Kind | May be set | Never |
|---|---|---|---|
| `Unexpected...` | ordinary, `un-ex-pected` | `Un-`/`expected...`, `Unex-`/`pected...`, `Un-`/`ex-`/`pected...` | `Unexpec-`/`ted...`, `Unexpected`/`...` |
| `Emergency!!` | ordinary, `emer-gency` | `Emer-`/`gency!!` | `Emergency`/`!!`, `Emerg-`/`ency!!` |
| `EMERGENCY!!` | ordinary, looked up in lower case | `EMER-`/`GENCY!!` | |
| `Ouuuccchhhh!!` | stretched | a break after `Ou`, `Ouu`, `Ouuuc`, `Ouuucc` or `Ouuuccch`; up to two of them, each fragment 2 letters or more, e.g. `Ouu-`/`ucc-`/`chhhh!!` | `Ouuu-`/`ccchhhh!!` (edge of a run), `Ouuuccchh-`/`hh!!` (2 after), `O-`/`uuuccchhhh!!` |
| `Noooo!` | stretched | `No-`/`ooo!` | `Noo-`/`oo!`, `Nooo-`/`o!` |
| `Aaah!` | stretched | not broken (no gap leaves 2 before and 3 after) | `Aa-`/`ah!` |
| `Operation7` | holds a digit | not broken | `Op-`/`eration7` |
| `Couldn't`, `Doctor's` | apostrophe between letters | not broken | `Could-`/`n't`, `Doc-`/`tor's` |
| `Twenty-three` | its own hyphen | `Twenty-`/`three`, as today, nothing inserted | `Twen-`/`ty-three` |
| `Strength!`, `Through`, `July...` | ordinary, no point | not broken; set as today | any break |
| `I'm no different...` | three words | whole words first; if W-1 allows, `dif-`/`ferent...` or `differ-`/`ent...` | any break in `I'm` |
