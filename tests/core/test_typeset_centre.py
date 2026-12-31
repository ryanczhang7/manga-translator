"""MT-199 AC-1 to AC-6: a block is centred on the box centre or the centre of area.

The *box centre* is the middle of the fitting area's bounding box; the *centre of
area* is the area's centroid. C-1: the larger of the two blocks is used, one that
fits beats one that overflows, and a tie goes to the box centre.

**Read out, not derived.** Sizes, line breaks and centres are the story's C-6,
written here as literals. **The oracle** is this file's own: the fitting area from
`_typeset_oracle.PINNED_INSET_RATIO`, never `fitting_area`; and `_expected_block`,
which lays pinned line texts out about a pinned point from the font's own tables
(`_typeset_oracle.advance_px`, `ink_px`, `hhea`) and the pinned line height. So
"equal to today's block, glyph for glyph" compares against a block no function of
`typeset/fit.py` produced.

**What passes before the change.** `typeset` has only the box centre today, so the
criteria that say a block does NOT move (AC-4's first half, AC-5, AC-6's first
half) hold on arrival; the story's DV-2 mutation earns them. `centres` and the
`centre=` keyword are reached through the module, inside each test, so that their
absence fails the tests that need them and not the whole file at import.
"""

from __future__ import annotations

import inspect
from collections.abc import Sequence
from math import cos, pi, sin

import _typeset_oracle as oracle
import pytest
from shapely.geometry import MultiPolygon, box
from shapely.geometry import Polygon as ShapelyPolygon

from mangatl.typeset import fit
from mangatl.typeset.fit import Line, PlacedGlyph, TypesetBlock, typeset
from mangatl.typeset.font import Faces, load_faces

Point = tuple[float, float]

# --- C-5: the shapes and texts -----------------------------------------------------

LOBE_DEEP: list[Point] = [
    (200, 0), (400, 0), (400, 300), (80, 300), (80, 200), (200, 200), (200, 0),
]  # fmt: skip
LOBE_SHALLOW: list[Point] = [
    (200, 0), (400, 0), (400, 300), (150, 300), (150, 200), (200, 200), (200, 0),
]  # fmt: skip
HALF_DISC: list[Point] = [
    (100, 0),
    *(
        (round(100 + 150 * cos(t), 3), round(150 + 150 * sin(t), 3))
        for t in (-pi / 2 + pi * i / 48 for i in range(49))
    ),
    (100, 0),
]
RECT: list[Point] = [(0, 0), (500, 0), (500, 300), (0, 300), (0, 0)]

BRIDGE = "Nobody told me the bridge was closed."
FERRY = "The ferry leaves at nine, so we still have time for one more cup of tea."
FERRY_X4 = " ".join([FERRY] * 4)
HI = "Hi!"

# --- C-6: the baselines ------------------------------------------------------------

#: (shape, box centre, centre of area).
CENTRES: dict[str, tuple[list[Point], Point, Point]] = {
    "lobe-deep": (LOBE_DEEP, (240.0, 150.0), (286.692, 160.901)),
    "lobe-shallow": (LOBE_SHALLOW, (275.0, 150.0), (294.275, 155.985)),
    "half-disc": (HALF_DISC, (174.995, 150.0), (165.844, 150.0)),
}

BRIDGE_IN_THE_BODY = ["Nobody", "told", "me the", "bridge", "was", "closed."]
FERRY_ABOUT_THE_BOX = [
    "The", "ferry", "leaves at", "nine, so we", "still have", "time for", "one more", "cup of",
    "tea.",
]  # fmt: skip
FERRY_X4_OVERFLOWING = [
    "The ferry leaves at nine, so we still",
    "have time for one more cup of tea.",
] * 4

#: C-3: the comparison's tolerance for a centre, in px.
CENTRE_TOLERANCE_PX = 0.01
#: `typeset.line-height`, written out.
PINNED_LINE_HEIGHT = 1.08
#: Float noise between two ways of summing the same advances.
SAME = 1e-6


@pytest.fixture(scope="module")
def faces() -> Faces:
    return load_faces()


# --- the test's own geometry and layout -----------------------------------------------


def _expected_area(polygon: Sequence[Point]) -> ShapelyPolygon:
    """The fitting area from the pinned 0.12, independent of `fitting_area`."""
    shape = ShapelyPolygon(polygon)
    x0, y0, x1, y1 = shape.bounds
    inner = shape.buffer(-oracle.PINNED_INSET_RATIO * min(x1 - x0, y1 - y0))
    if isinstance(inner, MultiPolygon):
        inner = max(inner.geoms, key=lambda g: g.area)
    return inner


def _box_centre(polygon: Sequence[Point]) -> Point:
    x0, y0, x1, y1 = _expected_area(polygon).bounds
    return (x0 + x1) / 2, (y0 + y1) / 2


def _area_centre(polygon: Sequence[Point]) -> Point:
    centroid = _expected_area(polygon).centroid
    return centroid.x, centroid.y


def _expected_block(
    lines: Sequence[str], size_px: float, centre: Point, *, overflowed: bool = False
) -> TypesetBlock:
    """`lines` in the regular face at `size_px` about `centre`, from the font tables."""
    cx, cy = centre
    height = size_px * PINNED_LINE_HEIGHT
    ascent, descent = oracle.hhea("regular")
    lift = (ascent + descent) / 2 * size_px / oracle.units_per_em("regular")
    path = oracle.FONT_DIR / oracle.FILENAMES["regular"]
    placed: list[Line] = []
    for i, text in enumerate(lines):
        top = cy - len(lines) * height / 2 + i * height
        baseline = top + height / 2 + lift
        advance = oracle.advance_px(text, "regular", size_px)
        glyphs = []
        for k, char in enumerate(text):
            x = cx - advance / 2 + oracle.advance_px(text[:k], "regular", size_px)
            own = oracle.ink_px(char, "regular", size_px)
            ink = own and (own[0] + x, own[1] + baseline, own[2] + x, own[3] + baseline)
            glyphs.append(
                PlacedGlyph(
                    char, path, size_px, x, baseline, oracle.advance_px(char, "regular", size_px),
                    ink,
                )
            )  # fmt: skip
        placed.append(Line(tuple(glyphs), advance, cx - advance / 2, top, height))
    return TypesetBlock(tuple(placed), size_px, overflowed, " ".join(lines))


def _line_texts(block: TypesetBlock) -> list[str]:
    """Each line's characters, a hyphen the typesetter drew shown as `[-]`."""
    return ["".join("[-]" if g.inserted else g.char for g in line.glyphs) for line in block.lines]


def _set_as(block: TypesetBlock) -> tuple[bool, float, list[str]]:
    return block.overflowed, block.size_px, _line_texts(block)


def _middles(block: TypesetBlock) -> list[float]:
    return [line.left + line.advance / 2 for line in block.lines]


def _vertical_middle(block: TypesetBlock) -> float:
    last = block.lines[-1]
    return (block.lines[0].top + last.top + last.height) / 2


def _numbers(glyph: PlacedGlyph) -> list[float]:
    return [glyph.size_px, glyph.x, glyph.baseline_y, glyph.advance, *(glyph.ink or ())]


def _assert_same_block(block: TypesetBlock, expected: TypesetBlock) -> None:
    """The two blocks agree glyph for glyph (positions to `SAME`)."""
    assert _set_as(block) == _set_as(expected)
    assert block.text == expected.text
    assert _middles(block) == pytest.approx(_middles(expected), abs=SAME)
    for line, wanted in zip(block.lines, expected.lines, strict=True):
        assert [line.advance, line.left, line.top, line.height] == pytest.approx(
            [wanted.advance, wanted.left, wanted.top, wanted.height], abs=SAME
        )
        assert [(g.font_path.name, g.inserted) for g in line.glyphs] == [
            (g.font_path.name, g.inserted) for g in wanted.glyphs
        ]
        got = [n for g in line.glyphs for n in _numbers(g)]
        want = [n for g in wanted.glyphs for n in _numbers(g)]
        assert got == pytest.approx(want, abs=SAME)


def _outside(block: TypesetBlock, area: ShapelyPolygon) -> list[str]:
    """The characters whose ink box is not wholly inside `area` (no epsilon)."""
    return [
        glyph.char
        for line in block.lines
        for glyph in line.glyphs
        if glyph.ink is not None and not area.covers(box(*glyph.ink))
    ]


# --- C-2: `centres` and the `centre` keyword -----------------------------------------


@pytest.mark.parametrize("name", list(CENTRES))
def test_a_lopsided_area_has_two_centres_the_box_centre_first(name: str) -> None:
    polygon, box_centre, area_centre = CENTRES[name]
    found = fit.centres(_expected_area(polygon))
    assert isinstance(found, tuple)
    assert len(found) == 2
    assert found[0] == pytest.approx(box_centre, abs=0.001)
    assert found[1] == pytest.approx(area_centre, abs=0.001)


def test_an_area_whose_two_centres_are_the_same_point_has_one_centre() -> None:
    assert fit.centres(_expected_area(RECT)) == ((250.0, 150.0),)


def test_two_centres_a_fraction_of_a_pixel_apart_are_still_two_centres() -> None:
    # C-2: compared exactly. The right side leans by 0.001 px.
    nearly = ShapelyPolygon([(0, 0), (100, 0), (100.001, 50), (0, 50)])
    assert len(fit.centres(nearly)) == 2


@pytest.mark.parametrize("name", ["line_widths", "layout_at"])
def test_centre_is_a_keyword_only_parameter_that_defaults_to_none(name: str) -> None:
    parameters = inspect.signature(getattr(fit, name)).parameters
    assert "centre" in parameters
    assert parameters["centre"].kind is inspect.Parameter.KEYWORD_ONLY
    assert parameters["centre"].default is None


def test_line_widths_are_measured_about_the_centre_they_are_given() -> None:
    # RECT's area is [36, 464] x [36, 264]. About x = 136 the half-width is 100.
    # About y = 46 a 21.6 px line starts at y = 35.2, above the area: no width.
    area = _expected_area(RECT)
    assert fit.line_widths(area, 20.0, 1, centre=(136.0, 150.0)) == pytest.approx(
        [200.0], abs=0.021
    )
    assert fit.line_widths(area, 20.0, 1, centre=(250.0, 46.0)) == [0.0]
    assert fit.line_widths(area, 20.0, 1, centre=None) == pytest.approx([428.0], abs=0.021)


def test_layout_at_lays_the_block_out_about_the_centre_it_is_given(faces: Faces) -> None:
    block = fit.layout_at(HI, RECT, faces, 20.0, centre=(200.0, 120.0))
    assert block is not None
    _assert_same_block(block, _expected_block([HI], 20.0, (200.0, 120.0)))


def test_layout_at_about_a_point_outside_the_area_is_none(faces: Faces) -> None:
    # (100, 100) is in the notch above LOBE_DEEP's lobe, outside the balloon.
    assert fit.layout_at(HI, LOBE_DEEP, faces, 14.0, centre=(100.0, 100.0)) is None


# --- AC-1, AC-2: a lopsided balloon's line is set at the larger size --------------------


def test_a_line_the_deep_lobed_balloons_body_holds_is_set_at_26_px_not_overflowed(
    faces: Faces,
) -> None:
    block = typeset(BRIDGE, LOBE_DEEP, faces)
    assert _set_as(block) == (False, 26.0, BRIDGE_IN_THE_BODY)


def test_a_line_in_the_shallow_lobed_balloon_is_set_at_34_px_with_no_word_broken(
    faces: Faces,
) -> None:
    block = typeset(BRIDGE, LOBE_SHALLOW, faces)
    assert _set_as(block) == (False, 34.0, BRIDGE_IN_THE_BODY)


def test_with_word_breaking_off_the_larger_of_the_two_centres_is_used_too(faces: Faces) -> None:
    # C-1 runs the whole procedure per centre, so it holds for the unbroken block:
    # 23 px about the box centre, 34 about the centre of area.
    block = typeset(BRIDGE, LOBE_SHALLOW, faces, word_breaks=False)
    assert _set_as(block) == (False, 34.0, BRIDGE_IN_THE_BODY)


def test_words_are_broken_about_each_centre_before_the_two_blocks_are_compared(
    faces: Faces,
) -> None:
    # C-1, not a C-6 row (measured in RED). With whole words the box centre is the
    # larger, 26 px against 25; broken about their own centres the blocks are 31 and
    # 34. Choosing the centre on whole words and then breaking them gives 31.
    block = typeset("Forever and ever.", HALF_DISC, faces)
    assert _set_as(block) == (False, 34.0, ["For[-]", "ever", "and", "ever."])
    assert _middles(block) == pytest.approx([165.844] * 4, abs=CENTRE_TOLERANCE_PX)


# --- AC-3: about the centre of area, and inside the fitting area ----------------------


@pytest.mark.parametrize("name", ["lobe-deep", "lobe-shallow"])
def test_every_line_and_the_block_are_centred_on_the_centre_of_area(
    faces: Faces, name: str
) -> None:
    polygon, _, (x, y) = CENTRES[name]
    block = typeset(BRIDGE, polygon, faces)
    assert block.lines
    assert _middles(block) == pytest.approx([x] * len(block.lines), abs=CENTRE_TOLERANCE_PX)
    assert _vertical_middle(block) == pytest.approx(y, abs=CENTRE_TOLERANCE_PX)


@pytest.mark.parametrize(("name", "size_px"), [("lobe-deep", 26.0), ("lobe-shallow", 34.0)])
def test_every_glyph_of_the_larger_block_is_inside_the_twelve_percent_inset(
    faces: Faces, name: str, size_px: float
) -> None:
    block = typeset(BRIDGE, CENTRES[name][0], faces)
    assert (block.overflowed, block.size_px) == (False, size_px), "not the larger block"
    assert _outside(block, _expected_area(CENTRES[name][0])) == []


def test_control_the_same_block_about_the_box_centre_leaves_the_fitting_area() -> None:
    # The containment check rejects the right block put about the wrong centre.
    block = _expected_block(BRIDGE_IN_THE_BODY, 26.0, _box_centre(LOBE_DEEP))
    assert len(_outside(block, _expected_area(LOBE_DEEP))) >= 10


# --- AC-4: the box centre is kept where it gives the larger block -------------------


def test_a_line_set_larger_about_the_box_centre_is_the_block_it_was(faces: Faces) -> None:
    block = typeset(FERRY, HALF_DISC, faces)
    assert _set_as(block) == (False, 19.0, FERRY_ABOUT_THE_BOX)
    assert _middles(block) == pytest.approx([174.995] * 9, abs=CENTRE_TOLERANCE_PX)
    _assert_same_block(block, _expected_block(FERRY_ABOUT_THE_BOX, 19.0, _box_centre(HALF_DISC)))


def test_control_about_the_centre_of_area_that_line_fits_at_18_px_and_not_at_19(
    faces: Faces,
) -> None:
    centre = _area_centre(HALF_DISC)
    smaller = fit.layout_at(FERRY, HALF_DISC, faces, 18.0, centre=centre)
    assert smaller is not None
    assert _middles(smaller) == pytest.approx([165.844] * 9, abs=CENTRE_TOLERANCE_PX)
    assert fit.layout_at(FERRY, HALF_DISC, faces, 19.0, centre=centre) is None


def test_another_line_in_the_same_half_disc_is_set_larger_about_the_centre_of_area(
    faces: Faces,
) -> None:
    block = typeset(BRIDGE, HALF_DISC, faces)
    assert _set_as(block) == (False, 22.0, BRIDGE_IN_THE_BODY)
    assert _middles(block) == pytest.approx([165.844] * 6, abs=CENTRE_TOLERANCE_PX)


# --- AC-5: a tie goes to the box centre --------------------------------------------------


def test_a_line_the_same_size_about_both_centres_stays_on_the_box_centre(faces: Faces) -> None:
    block = typeset(HI, LOBE_SHALLOW, faces)
    assert _set_as(block) == (False, 42.0, [HI])
    assert _middles(block) == pytest.approx([275.0], abs=CENTRE_TOLERANCE_PX)
    assert _vertical_middle(block) == pytest.approx(150.0, abs=CENTRE_TOLERANCE_PX)
    _assert_same_block(block, _expected_block([HI], 42.0, (275.0, 150.0)))


def test_control_that_short_line_fits_at_42_px_about_the_centre_of_area_too(faces: Faces) -> None:
    # So the test above is about a tie, and not about a centre that did not fit.
    block = fit.layout_at(HI, LOBE_SHALLOW, faces, 42.0, centre=_area_centre(LOBE_SHALLOW))
    assert block is not None
    assert _middles(block) == pytest.approx([294.275], abs=CENTRE_TOLERANCE_PX)


def test_a_line_in_a_balloon_whose_centres_agree_is_the_block_it_was(faces: Faces) -> None:
    lines = ["Nobody told me the", "bridge was closed."]
    block = typeset(BRIDGE, RECT, faces)
    _assert_same_block(block, _expected_block(lines, 42.0, (250.0, 150.0)))


# --- AC-6: overflow ----------------------------------------------------------------------


def test_a_line_that_fits_about_neither_centre_is_the_overflow_block_it_was(
    faces: Faces,
) -> None:
    block = typeset(FERRY_X4, LOBE_DEEP, faces)
    assert _set_as(block) == (True, 14.0, FERRY_X4_OVERFLOWING)
    assert _middles(block) == pytest.approx([240.0] * 8, abs=CENTRE_TOLERANCE_PX)
    _assert_same_block(
        block, _expected_block(FERRY_X4_OVERFLOWING, 14.0, (240.0, 150.0), overflowed=True)
    )


def test_a_line_that_overflows_only_about_the_box_centre_is_not_overflowed(faces: Faces) -> None:
    about_the_box = fit.layout_at(BRIDGE, LOBE_DEEP, faces, 14.0, word_breaks=True)
    assert about_the_box is None  # fixture check: nothing fits there, even broken
    assert not typeset(BRIDGE, LOBE_DEEP, faces).overflowed


def test_a_line_that_fits_only_at_14_px_beats_the_overflow_block_of_the_same_size(
    faces: Faces,
) -> None:
    # Not a C-6 row (measured on the built code). Both blocks are 14 px, so only
    # "fits beats overflows" can choose between them; the size cannot.
    text = f"{FERRY} {FERRY} Forever and ever."
    about_the_box = fit.layout_at(text, LOBE_DEEP, faces, 14.0, word_breaks=True)
    assert about_the_box is None  # fixture check: nothing fits there, even broken
    block = typeset(text, LOBE_DEEP, faces)
    assert (block.overflowed, block.size_px, len(block.lines)) == (False, 14.0, 12)
    assert _middles(block) == pytest.approx([286.692] * 12, abs=CENTRE_TOLERANCE_PX)
