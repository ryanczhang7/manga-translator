"""MT-188's synthetic balloon pages (Contract C-5), and the test's own geometry.

Shared by `test_clean_mask.py` (the erase mask, AC-1..AC-6, AC-10),
`test_clean_inpaint.py` (the cleaned page, AC-1..AC-6, AC-10) and
`test_bake.py` (AC-7). Nothing here imports `mangatl.clean`, so every helper
runs in a plain interpreter while the rule does not exist - which is how RED
measured the numbers recorded in the story's handoff.

**The page** is C-5's, as the planner drew it: 400 x 400 grey, paper 255, an
ellipse outline centred (200, 200) with semi-axes 120 (x) and 170 (y), 3 px
thick, drawn by `cv2.ellipse`; hard-edged black (0) blocks, no anti-aliasing.
C-5's coordinates are inclusive; every `Rect` here is half-open
`(x0, y0, x1, y1)`, so C-5's "x 170 to 195" is `x0=170, x1=196`.

**The oracle is built here, never by the code under test.** Every expected mask
is a union of known pixel sets dilated by `dilate`, the elliptical element of
side `2r + 1` written out, at `DILATION_PX = 2` - MT-019's `MASK_DILATION_PX`,
pinned rather than imported, so an implementation that dilated by another
radius disagrees with this file. `shipped` is what the mask is as shipped
(`dilate(union | grown)`: on every page but AC-5's the shipped growth adds
nothing the raw union does not already hold; `test_clean_mask.py` pins both);
`ruled` is what the rule makes it (`dilate(union | cut)` where the rule takes
the cut ink whole, `shipped` where it must not move).

Everything is judged at the shipped `GLYPH_*` constants and the shipped flat
fill. The fixtures were measured against them (C-5: the ruby's ring fractions
0.810, 0.836, 0.836 under 0.84), and each test asserts the as-shipped control
on its own fixture before it asserts the rule, so a platform whose ellipse or
whose constants differ fails on the control, not on the rule.
"""

from __future__ import annotations

import dataclasses
from collections.abc import Callable
from io import BytesIO

import cv2
import numpy as np
from numpy.typing import NDArray
from PIL import Image

from mangatl.domain.region import RawRegion

#: `(width, height)`.
SIZE = (400, 400)
WIDTH, HEIGHT = SIZE
PAPER = 255
BLACK = 0
#: MT-019's `MASK_DILATION_PX`, written out. Not imported.
DILATION_PX = 2
#: MT-152's `GLYPH_INK_GREY`, written out: the AC's "ink".
INK_GREY = 128

Rect = tuple[int, int, int, int]  # x0, y0, x1, y1, half-open

#: The balloon (C-5): centre, semi-axes (x, y), thickness.
CENTRE = (200, 200)
AXES = (120, 170)
OUTLINE_PX = 3

#: AC-1's column: four 26 x 26 blocks at x 170..195, tops at y 80, 112, 144, 176.
COLUMN: tuple[Rect, ...] = tuple((170, top, 196, top + 26) for top in (80, 112, 144, 176))
#: AC-1's ruby: three 8 x 8 blocks at x 197..204 (x 196 is paper), tops 84, 98, 112.
RUBY: tuple[Rect, ...] = tuple((197, top, 205, top + 8) for top in (84, 98, 112))
#: AC-1's mask: x 170..200, y 80..201 - the column and the left 4 of each ruby block.
AC1_MASK: Rect = (170, 80, 201, 202)

#: AC-2: three column blocks, then a last glyph in two 12 x 26 halves, 1 px apart.
AC2_COLUMN: tuple[Rect, ...] = COLUMN[:3]
AC2_HALVES: tuple[Rect, ...] = ((170, 176, 182, 202), (183, 176, 195, 202))
#: AC-2's mask: x 170..195, y 80..185 - the column and the top 10 rows of the last glyph.
AC2_MASK: Rect = (170, 80, 196, 186)

#: AC-3: a 3 px line through the mask, `(x, y)` end points.
AC3_LINE = ((150, 120), (260, 150), 3)
#: AC-3's control: the same line moved down, clear of every ring the rule reads.
AC3_CLEAR_LINE = ((150, 270), (260, 300), 3)
#: AC-4 (a): a 10 x 12 blob of art at x 206..215, y 130..141, which no mask touches.
AC4A_BLOB: Rect = (206, 130, 216, 142)
#: AC-4 (b): a 4 px line over 71 px on both sides that the mask touches.
AC4B_LINE = ((196, 150), (290, 240), 4)
#: AC-5: a black dot at every fourth pixel of every fourth row over this patch.
AC5_TONE: Rect = (150, 60, 240, 230)
AC5_PITCH = 4

#: AC-10: AC-1's column and ruby, the mask x 170..196 - x 196 is paper, so the
#: raw mask holds no ruby pixel and its dilation (to x 198) cuts each ruby block.
AC10_MASK: Rect = (170, 80, 197, 202)
#: AC-10's second control: the ruby at x 200..207, beyond the dilation's reach.
AC10_FAR_RUBY: tuple[Rect, ...] = tuple((200, top, 208, top + 8) for top in (84, 98, 112))


def blank() -> NDArray[np.bool_]:
    return np.zeros((HEIGHT, WIDTH), dtype=bool)


def rects(*boxes: Rect) -> NDArray[np.bool_]:
    """The union of half-open rectangles, as a page-sized boolean mask."""
    mask = blank()
    for x0, y0, x1, y1 in boxes:
        mask[y0:y1, x0:x1] = True
    return mask


def dilate(mask: NDArray[np.bool_], radius: int = DILATION_PX) -> NDArray[np.bool_]:
    """MT-019 C-3's element written out: the ellipse of side `2r + 1`."""
    if radius == 0:
        return mask.copy()
    side = 2 * radius + 1
    element = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(cv2.dilate(mask.astype(np.uint8), element), dtype=bool)


def _ellipse(thickness: int) -> NDArray[np.bool_]:
    canvas = np.zeros((HEIGHT, WIDTH), dtype=np.uint8)
    cv2.ellipse(canvas, CENTRE, AXES, 0, 0, 360, 1, thickness)
    return canvas.astype(bool)


def _line(ends: tuple[tuple[int, int], tuple[int, int], int]) -> NDArray[np.bool_]:
    start, end, thickness = ends
    canvas = np.zeros((HEIGHT, WIDTH), dtype=np.uint8)
    cv2.line(canvas, start, end, 1, thickness)
    return canvas.astype(bool)


def _tone() -> NDArray[np.bool_]:
    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH]
    dots = (yy % AC5_PITCH == 0) & (xx % AC5_PITCH == 0)
    return dots & rects(AC5_TONE)


@dataclasses.dataclass(frozen=True)
class World:
    """One C-5 page: the grey source, the region's raw mask, and named pixel sets."""

    name: str
    grey: NDArray[np.uint8]
    union: NDArray[np.bool_]
    #: The ink the rule must take whole (the ruby, the two halves); empty where
    #: the rule must leave the mask as shipped.
    cut: NDArray[np.bool_]
    #: The balloon outline's own pixels.
    outline: NDArray[np.bool_]
    #: Inside the balloon: the filled ellipse, minus the outline.
    interior: NDArray[np.bool_]
    #: The control's own shape (the line, the blob, the tone, the far ruby);
    #: empty on AC-1, AC-2 and AC-10.
    control: NDArray[np.bool_]
    #: What MT-152's shipped growth adds whole before the dilation. Empty on every
    #: page but AC-5's (`_tone_joined`).
    grown: NDArray[np.bool_]

    @property
    def rgb(self) -> NDArray[np.uint8]:
        return np.repeat(self.grey[:, :, None], 3, axis=2)

    @property
    def shipped(self) -> NDArray[np.bool_]:
        """The erase mask as shipped, by hand: the raw mask and the shipped growth, dilated."""
        return dilate(self.union | self.grown)

    @property
    def ruled(self) -> NDArray[np.bool_]:
        """The erase mask with the rule, by hand: the cut ink taken whole."""
        return dilate(self.union | self.grown | self.cut)

    @property
    def taken(self) -> bool:
        """Whether the rule takes anything on this page."""
        return bool(self.cut.any())


def _world(
    name: str,
    *,
    mask: Rect,
    blocks: tuple[Rect, ...],
    cut: tuple[Rect, ...],
    draw: Callable[[NDArray[np.uint8]], NDArray[np.bool_]] | None = None,
    taken: bool = True,
    before: Callable[[NDArray[np.uint8]], NDArray[np.bool_]] | None = None,
) -> World:
    grey = np.full((HEIGHT, WIDTH), PAPER, dtype=np.uint8)
    outline = _ellipse(OUTLINE_PX)
    grey[outline] = BLACK
    control = blank()
    if before is not None:
        control |= before(grey)
    ink = rects(*blocks, *cut)
    grey[ink] = BLACK
    if draw is not None:
        control |= draw(grey)
    interior = _ellipse(-1) & ~outline
    return World(
        name=name,
        grey=grey,
        union=rects(mask),
        cut=rects(*cut) if taken else blank(),
        outline=outline,
        interior=interior,
        control=control,
        grown=_tone_joined(grey) if before is not None else blank(),
    )


def _drawn(shape: NDArray[np.bool_]) -> Callable[[NDArray[np.uint8]], NDArray[np.bool_]]:
    def draw(grey: NDArray[np.uint8]) -> NDArray[np.bool_]:
        grey[shape] = BLACK
        return shape

    return draw


def ac1() -> World:
    """AC-1: the column and ruby the mask cuts 4 columns into."""
    return _world("ac1-ruby", mask=AC1_MASK, blocks=COLUMN, cut=RUBY)


def ac2() -> World:
    """AC-2: three column blocks and a last glyph in two halves, its top 10 rows masked."""
    return _world("ac2-halves", mask=AC2_MASK, blocks=AC2_COLUMN, cut=AC2_HALVES)


def ac3() -> World:
    """AC-3: AC-1's page with a 3 px line through the mask."""
    return _world(
        "ac3-outline",
        mask=AC1_MASK,
        blocks=COLUMN,
        cut=RUBY,
        taken=False,
        draw=_drawn(_line(AC3_LINE)),
    )


def ac3_clear() -> World:
    """AC-3's control: the same line moved clear of the ring. The rule takes the ruby."""
    return _world(
        "ac3-outline-clear",
        mask=AC1_MASK,
        blocks=COLUMN,
        cut=RUBY,
        draw=_drawn(_line(AC3_CLEAR_LINE)),
    )


def ac4a() -> World:
    """AC-4 (a): AC-1's page with a blob of art in the ring that no mask touches."""
    return _world(
        "ac4a-art-blob",
        mask=AC1_MASK,
        blocks=COLUMN,
        cut=RUBY,
        taken=False,
        draw=_drawn(rects(AC4A_BLOB)),
    )


def ac4b() -> World:
    """AC-4 (b): AC-1's page with a 4 px line over 71 px on both sides, touched by the mask."""
    return _world(
        "ac4b-large-shape",
        mask=AC1_MASK,
        blocks=COLUMN,
        cut=RUBY,
        taken=False,
        draw=_drawn(_line(AC4B_LINE)),
    )


def ac5() -> World:
    """AC-5: AC-1's column and ruby on screentone, the dots drawn before the blocks."""
    return _world(
        "ac5-tone",
        mask=AC1_MASK,
        blocks=COLUMN,
        cut=RUBY,
        taken=False,
        before=_drawn(_tone()),
    )


def ac10() -> World:
    """AC-10: the ruby only the mask's dilation cuts; no raw mask pixel touches it."""
    return _world("ac10-dilation-cuts", mask=AC10_MASK, blocks=COLUMN, cut=RUBY)


def ac10_unreached() -> World:
    """AC-10's second control: the ruby beyond the dilation, inside the ring."""
    return _world(
        "ac10-unreached",
        mask=AC10_MASK,
        blocks=COLUMN,
        cut=(),
        taken=False,
        draw=_drawn(rects(*AC10_FAR_RUBY)),
    )


def png(mask: NDArray[np.bool_]) -> bytes:
    """A boolean `(height, width)` mask as a 1-bit PNG, MT-007's encoding."""
    buffer = BytesIO()
    Image.fromarray(mask).save(buffer, format="PNG")
    return buffer.getvalue()


def region(world: World) -> RawRegion:
    """The page's one region, carrying its raw mask. The polygon is irrelevant to the mask."""
    return RawRegion(
        polygon=((0, 0), (WIDTH, 0), (WIDTH, HEIGHT), (0, HEIGHT), (0, 0)),
        mask=png(world.union),
        confidence=0.9,
        kind="bubble",
    )


def ink_left(cleaned_rgb: NDArray[np.uint8], where: NDArray[np.bool_]) -> int:
    """Pixels of `where` whose grey (PIL's 601 luma) on the cleaned page is ink."""
    grey = np.asarray(Image.fromarray(cleaned_rgb, "RGB").convert("L"))
    return int((where & (grey <= INK_GREY)).sum())


def differs(result: NDArray[np.bool_], expected: NDArray[np.bool_]) -> str:
    """One line a failure can be read from: what is missing, what is extra."""
    missing = int((expected & ~result).sum())
    extra = int((result & ~expected).sum())
    return f"{missing} expected pixels missing, {extra} unexpected pixels set"


def _component_at(grey: NDArray[np.uint8], x: int, y: int) -> NDArray[np.bool_]:
    """The 8-connected ink component of `grey` holding the pixel `(x, y)`."""
    ink = (grey <= INK_GREY).astype(np.uint8)
    _, labels = cv2.connectedComponents(ink, connectivity=8)
    label = int(labels[y, x])
    assert label != 0, f"({x}, {y}) is not ink"
    return np.asarray(labels == label, dtype=bool)


def _tone_joined(grey: NDArray[np.uint8]) -> NDArray[np.bool_]:
    """AC-5's shipped growth, by hand. The dots of column x 196 stand in the one
    paper column between the column and the ruby, so they join the first two
    column blocks and the three ruby blocks into two 35 x 26 components; the tone
    is sparse, so each stands on paper by MT-152's ring and is grown whole. As
    shipped, AC-5's ruby is therefore already erased whole: what AC-5 holds the
    rule to is the 33 single dots the shipped mask holds and did not grow (31 at
    x 168, two between the ruby blocks), every one a candidate of C-2 step 1
    standing in tone (measured in RED; the story's handoff)."""
    return _component_at(grey, 170, 80) | _component_at(grey, 170, 112)


#: Every C-5 page, by name: AC-6's "every page of these criteria".
WORLDS: dict[str, Callable[[], World]] = {
    "ac1-ruby": ac1,
    "ac2-halves": ac2,
    "ac3-outline": ac3,
    "ac3-outline-clear": ac3_clear,
    "ac4a-art-blob": ac4a,
    "ac4b-large-shape": ac4b,
    "ac5-tone": ac5,
    "ac10-dilation-cuts": ac10,
    "ac10-unreached": ac10_unreached,
}
#: The pages on which the rule takes something: the mask grows to `ruled`.
TAKEN = ("ac1-ruby", "ac2-halves", "ac3-outline-clear", "ac10-dilation-cuts")
#: The pages on which the rule must take nothing: the mask stays as shipped.
HELD_BACK = ("ac3-outline", "ac4a-art-blob", "ac4b-large-shape", "ac5-tone", "ac10-unreached")


# -- Diff review round 1 (R-2..R-4): pages the C-5 set did not reach -------------

#: R-3's page: plain paper, no balloon; a mask at x 170..200, y 80..201 (AC-1's)
#: and a 2 x 2 dot at x 201..202, y 140..141 - outside the raw mask, wholly
#: inside its dilation (to x 202).
DOT_MASK: Rect = AC1_MASK
DOT: Rect = (201, 140, 203, 142)


def repapered(world: World, low: int, high: int) -> World:
    """`world` with every paper pixel (255) redrawn as a checkerboard of `low`
    (where `x + y` is even) and `high`: every ring of any size on it holds both
    values, so its minimum is `low` and its spread is `high - low`. Ink, the
    outline and every pixel set are unchanged."""
    grey = world.grey.copy()
    paper = grey == PAPER
    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH]
    even = (xx + yy) % 2 == 0
    grey[paper & even] = low
    grey[paper & ~even] = high
    return dataclasses.replace(world, name=f"{world.name}-paper-{low}-{high}", grey=grey)


def dot_in_band() -> World:
    """R-3: a dot only the mask's dilation holds, on plain paper. The shipped
    component already stands on flat paper, so the rule must take nothing."""
    grey = np.full((HEIGHT, WIDTH), PAPER, dtype=np.uint8)
    dot = rects(DOT)
    grey[dot] = BLACK
    return World(
        name="dot-in-dilation-band",
        grey=grey,
        union=rects(DOT_MASK),
        cut=blank(),
        outline=blank(),
        interior=blank(),
        control=dot,
        grown=blank(),
    )


#: R-4's second component: a 26 x 26 glyph block at x 210..235, y 90..115 under
#: its own mask, x 210..239, y 88..117. Its shipped component (x 208..241) is one
#: paper column (x 207) from AC-1's tentative one (the ruby, dilated, ends at
#: x 206), and the block's own ink at x 210, in rows beside the ruby, lies
#: inside that component's 4 px ring: only a ring that excludes every pixel of
#: the mask, not only the component's own, stands on paper. (The review's page,
#: the block at x 212, leaves only paper in the ring either way.)
SECOND_BLOCK: Rect = (210, 90, 236, 116)
SECOND_MASK: Rect = (210, 88, 240, 118)


def ac1_second_column() -> World:
    """R-4: AC-1's page plus a second glyph block under its own mask, whose ink
    lies in the ring of AC-1's tentative component."""
    world = ac1()
    grey = world.grey.copy()
    block = rects(SECOND_BLOCK)
    grey[block] = BLACK
    return dataclasses.replace(
        world,
        name="ac1-second-column",
        grey=grey,
        union=world.union | rects(SECOND_MASK),
        control=block,
    )


# -- Diff review round 2 (R-5, R-6) -------------------------------------------------

#: R-5's dot: 2 x 2 at x 168..169, y 140..141 - left of AC-1's mask (x 170), in
#: its dilation (to x 168). Taken, its dilation reaches x 166 and joins AC-1's
#: tentative component to the second mask's shipped component (to x 165).
JOIN_DOT: Rect = (168, 140, 170, 142)
#: R-5's second mask: x 150..163, y 136..145, on plain paper. Its shipped
#: component (x 148..165) is two paper columns from AC-1's (x 168..202).
JOIN_MASK: Rect = (150, 136, 164, 146)


def ac1_joined_flat_mask() -> World:
    """R-5: AC-1's page plus a dot in the mask's dilation band and a second mask
    on plain paper. The dot's growth joins the two shipped components - AC-1's,
    whose ring holds the ruby, and the second, on flat paper - into one enlarged
    component, which the rule takes because *some* shipped component inside it
    is not flat."""
    world = ac1()
    grey = world.grey.copy()
    dot = rects(JOIN_DOT)
    grey[dot] = BLACK
    return dataclasses.replace(
        world,
        name="ac1-joined-flat-mask",
        grey=grey,
        union=world.union | rects(JOIN_MASK),
        cut=world.cut | dot,
        control=dot,
    )


#: R-6's block: 4 x 4 ink at x 211..214, y 100..103, beside the middle ruby
#: block (y 98..105). AC-1's tentative component ends at x 206 on those rows, so
#: the block is five pixels out: outside a 4 px ring, inside a 5 px one.
RING_EDGE_BLOCK: Rect = (211, 100, 215, 104)


def ac1_block_past_the_ring() -> World:
    """R-6: AC-1's page plus a small ink block just beyond the 4 px ring of the
    enlarged component. A ring read one pixel wider holds it and is not flat."""
    world = ac1()
    grey = world.grey.copy()
    block = rects(RING_EDGE_BLOCK)
    grey[block] = BLACK
    return dataclasses.replace(world, name="ac1-block-past-the-ring", grey=grey, control=block)


# -- Diff review round 3 (R-7) -------------------------------------------------------

#: R-7's second mask: x 20..49, y 20..49, outside the balloon (whose outline
#: starts at x 80). Its shipped component reaches x 51 on the dot's rows.
APART_MASK: Rect = (20, 20, 50, 50)
#: R-7's dot: 6 x 6 ink at x 51..56, y 30..35. The second mask's dilation cuts
#: its first column (6 of 36 px); taken, its dilation reaches x 58.
APART_DOT: Rect = (51, 30, 57, 36)
#: R-7's art: an 8 x 12 blob at x 62..69, y 28..39 that no mask touches, four
#: pixels from the dot's dilation, so in the 4 px ring of the second component.
APART_BLOB: Rect = (62, 28, 70, 40)


def ac1_apart_component_on_art() -> World:
    """R-7: AC-1's page plus, outside the balloon, a second mask whose dilation
    cuts a dot, with a blob of art in that component's ring. AC-1's component is
    taken (the ruby); the second is not on flat paper and must stay as shipped,
    the dot left cut."""
    world = ac1()
    grey = world.grey.copy()
    art = rects(APART_DOT, APART_BLOB)
    grey[art] = BLACK
    return dataclasses.replace(
        world,
        name="ac1-apart-component-on-art",
        grey=grey,
        union=world.union | rects(APART_MASK),
        control=art,
    )
