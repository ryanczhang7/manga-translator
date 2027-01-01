"""MT-201 AC-1, AC-2, AC-3, AC-5: the margin is 0.12 of the balloon's inscribed width.

The *inscribed width* is the diameter of the widest circle inside the balloon's
outline. Before this story the margin was 0.12 of the short side of the outline's
bounding box, which a tail or a lobe widens without widening the balloon.

**Read out, not derived.** Bounds, sizes, line breaks and centres are the story's
criteria and C-6, written here as literals. The areas the ink is checked against are
built here from the literals 0.12 and 200, never from `fitting_area` or
`FIT_INSET_RATIO`.

**What passes before the change.** AC-2 (on a rectangle the two widths are one
number, on an oval they differ by hundredths of a pixel of margin), and AC-5 but for
`THIN`'s area. The story's DV-2, DV-3 and DV-4 mutations earn them. AC-4 is in
`test_typeset_tall.py`, with the rest of MT-200's exception.
"""

from __future__ import annotations

import warnings
from math import cos, pi, sin

import pytest
from shapely.geometry import Polygon as ShapelyPolygon
from shapely.geometry import box

from mangatl.typeset.fit import TypesetBlock, fitting_area, typeset
from mangatl.typeset.font import Faces, load_faces

Point = tuple[float, float]
Bounds = tuple[float, float, float, float]

# --- C-5: the shapes and the text --------------------------------------------------

#: A body 200 x 300 with a lobe at its lower left: boxes of 320 x 300 and 250 x 300.
LOBE_DEEP: list[Point] = [
    (200, 0), (400, 0), (400, 300), (80, 300), (80, 200), (200, 200), (200, 0),
]  # fmt: skip
LOBE_SHALLOW: list[Point] = [
    (200, 0), (400, 0), (400, 300), (150, 300), (150, 200), (200, 200), (200, 0),
]  # fmt: skip
RECT: list[Point] = [(0, 0), (500, 0), (500, 300), (0, 300), (0, 0)]
#: A 64-sided oval, 320 x 220 about (200, 150).
ELLIPSE: list[Point] = [
    (round(200 + 160 * cos(2 * pi * i / 64), 3), round(150 + 110 * sin(2 * pi * i / 64), 3))
    for i in (*range(64), 0)
]
#: A diagonal strip 5.66 px across in a 100 x 100 box.
THIN: list[Point] = [(0, 0), (4, 0), (100, 96), (100, 100), (96, 100), (0, 4), (0, 0)]
#: A 1000 x 1000 body joined to a 600 x 600 one by a neck 100 wide: 2000 x 1000.
BIG_DUMBBELL: list[Point] = [
    (0, 0), (1000, 0), (1000, 450), (1400, 450), (1400, 200), (2000, 200),
    (2000, 800), (1400, 800), (1400, 550), (1000, 550), (1000, 1000), (0, 1000), (0, 0),
]  # fmt: skip
#: A ring with no area, and one with no extent either.
COLLINEAR: list[Point] = [(0, 0), (100, 0), (200, 0), (0, 0)]
POINT: list[Point] = [(5, 7), (5, 7), (5, 7), (5, 7)]

BRIDGE = "Nobody told me the bridge was closed."

# --- the criteria's numbers ------------------------------------------------------------

LOBE_DEEP_AREA: Bounds = (104, 24, 376, 276)
LOBE_SHALLOW_AREA: Bounds = (174, 24, 376, 276)
RECT_AREA: Bounds = (36, 36, 464, 264)
ELLIPSE_AREA: Bounds = (66.47, 66.42, 333.53, 233.58)

#: 0.12 of the two lobed balloons' 200 px body.
BODY_MARGIN_PX = 0.12 * 200
#: C-3: a by-hand area against one whose circle is found to within 0.25 px.
AREA_TOLERANCE_PX = 0.1
#: C-2: the most a circle found to within 0.25 px can thin the margin.
MARGIN_TOLERANCE_PX = 0.06
#: C-3: the comparison's tolerance for a centre, in px.
CENTRE_TOLERANCE_PX = 0.01


@pytest.fixture(scope="module")
def faces() -> Faces:
    return load_faces()


def _line_texts(block: TypesetBlock) -> list[str]:
    """Each line's characters, a hyphen the typesetter drew shown as `[-]`."""
    return ["".join("[-]" if g.inserted else g.char for g in line.glyphs) for line in block.lines]


def _set_as(block: TypesetBlock) -> tuple[bool, float, list[str]]:
    return block.overflowed, block.size_px, _line_texts(block)


def _middles(block: TypesetBlock) -> list[float]:
    return [line.left + line.advance / 2 for line in block.lines]


def _ink_boxes(block: TypesetBlock) -> list[ShapelyPolygon]:
    return [box(*g.ink) for line in block.lines for g in line.glyphs if g.ink is not None]


def _outside(block: TypesetBlock, polygon: list[Point], margin_px: float) -> int:
    """How many ink boxes leave `polygon` buffered inward by `margin_px` (no epsilon)."""
    area = ShapelyPolygon(polygon).buffer(-margin_px)
    return sum(not area.covers(ink) for ink in _ink_boxes(block))


# --- AC-1: the margin follows the balloon, not its box ----------------------------------


@pytest.mark.parametrize(
    ("polygon", "bounds"),
    [
        pytest.param(LOBE_DEEP, LOBE_DEEP_AREA, id="deep-lobe"),
        pytest.param(LOBE_SHALLOW, LOBE_SHALLOW_AREA, id="shallow-lobe"),
    ],
)
def test_a_lobe_that_widens_the_box_does_not_thicken_the_balloons_margin(
    polygon: list[Point], bounds: Bounds
) -> None:
    assert fitting_area(polygon).bounds == pytest.approx(bounds, abs=AREA_TOLERANCE_PX)


@pytest.mark.parametrize(
    ("polygon", "margin_px", "wrong", "bounds"),
    [
        # The box's short side for the width: 320 x 300 and 250 x 300.
        pytest.param(
            LOBE_DEEP, 0.12 * 300, (116, 36, 364, 264), LOBE_DEEP_AREA, id="box-deep-lobe"
        ),
        pytest.param(
            LOBE_SHALLOW, 0.12 * 250, (180, 30, 370, 270), LOBE_SHALLOW_AREA, id="box-shallow-lobe"
        ),
        # The circle's radius for its width.
        pytest.param(RECT, 0.12 * 150, (18, 18, 482, 282), RECT_AREA, id="radius-rectangle"),
    ],
)
def test_control_a_margin_on_the_wrong_width_is_outside_the_comparisons_tolerance(
    polygon: list[Point], margin_px: float, wrong: Bounds, bounds: Bounds
) -> None:
    measured = ShapelyPolygon(polygon).buffer(-margin_px).bounds
    assert measured == pytest.approx(wrong, abs=0.001)
    assert measured != pytest.approx(bounds, abs=AREA_TOLERANCE_PX)


def test_a_large_balloons_margin_is_as_exact_as_a_small_ones() -> None:
    # C-2: 0.12 of the 1000 px body is 120. The circle found to 0.25 px puts these edges
    # 0.03 px out; shapely's default, a thousandth of the larger side, 0.23 px. The right
    # edge faces the neck, where the buffer's arcs alone move it by more than 0.06 px.
    left, top, _, bottom = fitting_area(BIG_DUMBBELL).bounds
    assert (left, top, bottom) == pytest.approx((120, 120, 880), abs=MARGIN_TOLERANCE_PX)


# --- AC-2: a plain rectangle or oval is set as it was -----------------------------------


def test_a_rectangles_margin_is_still_twelve_percent_of_its_short_side() -> None:
    assert fitting_area(RECT).bounds == pytest.approx(RECT_AREA, abs=0.001)


def test_an_ovals_margin_is_what_it_was_to_a_tenth_of_a_pixel() -> None:
    assert fitting_area(ELLIPSE).bounds == pytest.approx(ELLIPSE_AREA, abs=AREA_TOLERANCE_PX)


@pytest.mark.parametrize(
    ("polygon", "size_px", "lines"),
    [
        pytest.param(RECT, 42.0, ["Nobody told me the", "bridge was closed."], id="rectangle"),
        pytest.param(ELLIPSE, 33.0, ["Nobody told", "me the bridge", "was closed."], id="oval"),
    ],
)
def test_a_line_in_a_plain_balloon_is_set_as_it_was(
    faces: Faces, polygon: list[Point], size_px: float, lines: list[str]
) -> None:
    assert _set_as(typeset(BRIDGE, polygon, faces)) == (False, size_px, lines)


# --- AC-3: the lettering is larger where the box was wider than the balloon ------------

LARGER = [
    pytest.param(
        LOBE_DEEP,
        33.0,
        ["No[-]", "body", "told", "me the", "bridge", "was closed."],
        280.775,
        id="deep-lobe",
    ),
    pytest.param(
        LOBE_SHALLOW,
        36.0,
        ["Nobody", "told", "me the", "bridge", "was", "closed."],
        293.353,
        id="shallow-lobe",
    ),
]


@pytest.mark.parametrize(("polygon", "size_px", "lines", "middle"), LARGER)
def test_a_line_in_a_lobed_balloon_is_set_as_large_as_its_body_allows(
    faces: Faces, polygon: list[Point], size_px: float, lines: list[str], middle: float
) -> None:
    block = typeset(BRIDGE, polygon, faces)
    assert _set_as(block) == (False, size_px, lines)
    assert _middles(block) == pytest.approx([middle] * 6, abs=CENTRE_TOLERANCE_PX)


@pytest.mark.parametrize(("polygon", "size_px", "lines", "middle"), LARGER)
def test_every_glyph_of_the_larger_line_keeps_24_px_from_the_outline(
    faces: Faces, polygon: list[Point], size_px: float, lines: list[str], middle: float
) -> None:
    block = typeset(BRIDGE, polygon, faces)
    assert (block.overflowed, block.size_px) == (False, size_px), "not the larger block"
    assert _outside(block, polygon, BODY_MARGIN_PX) == 0


@pytest.mark.parametrize(
    ("polygon", "box_margin_px", "outside", "inked"),
    [
        pytest.param(LOBE_DEEP, 36.0, 12, 32, id="deep-lobe"),
        pytest.param(LOBE_SHALLOW, 30.0, 1, 31, id="shallow-lobe"),
    ],
)
def test_control_the_larger_line_does_not_keep_the_margin_measured_on_the_box(
    faces: Faces, polygon: list[Point], box_margin_px: float, outside: int, inked: int
) -> None:
    # So the ink check above rejects the margin this story removes.
    block = typeset(BRIDGE, polygon, faces)
    assert (_outside(block, polygon, box_margin_px), len(_ink_boxes(block))) == (outside, inked)


# --- AC-5: a degenerate shape is still safe ---------------------------------------------


def test_a_strip_thinner_than_the_old_margin_has_a_fitting_area() -> None:
    area = fitting_area(THIN)
    assert not area.is_empty
    assert area.bounds == pytest.approx((0.68, 0.68, 99.32, 99.32), abs=0.01)


def test_a_line_in_a_thin_strip_is_the_overflow_block_it_was(faces: Faces) -> None:
    block = typeset(BRIDGE, THIN, faces)
    assert _set_as(block) == (True, 14.0, ["Nobody told", "me the bridge", "was closed."])
    assert _middles(block) == pytest.approx([50.0] * 3, abs=CENTRE_TOLERANCE_PX)


def test_a_line_in_a_ring_with_no_area_overflows_centred_on_the_rings_box(faces: Faces) -> None:
    assert fitting_area(COLLINEAR).is_empty
    block = typeset(BRIDGE, COLLINEAR, faces)
    assert _set_as(block) == (True, 14.0, ["Nobody told me the", "bridge was closed."])
    assert _middles(block) == pytest.approx([100.0] * 2, abs=CENTRE_TOLERANCE_PX)
    last = block.lines[-1]
    assert (block.lines[0].top + last.top + last.height) / 2 == pytest.approx(0.0, abs=0.01)


def test_a_line_in_a_ring_of_one_repeated_point_is_the_overflow_block_it_was(
    faces: Faces,
) -> None:
    block = typeset(BRIDGE, POINT, faces)
    lines = ["Nobody", "told", "me", "the", "bridge", "was", "closed."]
    assert _set_as(block) == (True, 14.0, lines)
    assert _middles(block) == pytest.approx([5.0] * 7, abs=CENTRE_TOLERANCE_PX)


def test_a_ring_of_one_repeated_point_is_typeset_without_a_warning(faces: Faces) -> None:
    # C-2: asked for this ring's circle, shapely gives two numpy RuntimeWarnings.
    with warnings.catch_warnings():
        warnings.simplefilter("error")
        typeset(BRIDGE, POINT, faces)
