"""MT-200 AC-1 to AC-9: in a very tall, thin balloon a text is not set as a column.

A balloon's *slenderness* is its fitting area's height over its inscribed width; a
block's *ratio* is its height over its widest line. A *column* is a block whose
ratio is over 2.0. In a balloon of slenderness 4.0 or more a column gives way to the
*compact block*, the largest block that is not one, if that is at least 0.8 of the
column's size (the story's C-1).

**Read out, not derived.** Sizes, line breaks and centres are the story's C-6,
written here as literals. **The oracle** is this file's own, as in
`test_typeset_centre.py`: `_expected_block` lays pinned line texts out about a pinned
point from the font's own tables, so "today's block, glyph for glyph" compares
against a block no function of `typeset/fit.py` produced; and the fitting area comes
from `_typeset_oracle.PINNED_INSET_RATIO`, never from `fitting_area`.

**What passes before the change.** The criteria that say a block does NOT change
(AC-2's first half, AC-3, AC-4, AC-5), because today nothing changes any block, and
the one-buffer count. The story's DV-2 to DV-4 mutations earn AC-2 to AC-4; the
handoff says what earns the rest. The three constants are reached by name inside
their tests, so that their absence does not fail the whole file at import.
"""

from __future__ import annotations

from collections.abc import Sequence
from typing import Any

import _typeset_oracle as oracle
import pytest
import shapely
from shapely.geometry import MultiPolygon, box
from shapely.geometry import Polygon as ShapelyPolygon

from mangatl.typeset import fit
from mangatl.typeset.fit import Line, PlacedGlyph, TypesetBlock, typeset
from mangatl.typeset.font import Faces, load_faces
from mangatl.ui.tokens_gen import TOKENS

Point = tuple[float, float]


def _rect(w: float, h: float) -> list[Point]:
    return [(0, 0), (w, 0), (w, h), (0, h), (0, 0)]


# --- C-5: the shapes and texts -----------------------------------------------------

TALL = _rect(240, 1000)
JUST_TALL = _rect(240, 864)
NOT_TALL = _rect(240, 768)
SLIT = _rect(70, 1000)
TALL_LOBE: list[Point] = [
    (120, 0), (360, 0), (360, 1000), (0, 1000), (0, 880), (120, 880), (120, 0),
]  # fmt: skip
#: Not C-5 shapes (measured in RED). The fitting area of the first is 190 x 760, so
#: its slenderness is exactly 4.0; the second is one pixel shorter, 3.995.
EXACTLY_TALL = _rect(250, 820)
A_PIXEL_SHORT = _rect(250, 819)

BRIDGE = "Nobody told me the bridge was closed."
FERRY = "The ferry leaves at nine, so we still have time for one more cup of tea."
FERRY_X8 = " ".join([FERRY] * 8)
NINE = "Nobody told me the old bridge was closed today."
UP = "So we go up to it as he is on it."
HI = "Hi!"
RAIN = "We should wait here until the rain stops."

# --- C-6: the baselines ------------------------------------------------------------

FERRY_COLUMN = [
    "The", "ferry", "leaves", "at nine,", "so we", "still", "have", "time", "for one", "more",
    "cup of", "tea.",
]  # fmt: skip
FERRY_COMPACT = [
    "The ferry", "leaves at", "nine, so", "we still", "have time", "for one", "more cup", "of tea.",
]  # fmt: skip
FERRY_IN_THE_SLIT = [
    "The", "ferry", "leaves", "at", "nine,", "so we", "still", "have", "time", "for", "one",
    "more", "cup of", "tea.",
]  # fmt: skip
#: Not a C-6 row (measured in RED): today's block in `A_PIXEL_SHORT`, ratio 2.397.
FERRY_COLUMN_250 = [
    "The", "ferry", "leaves at", "nine, so", "we still", "have", "time", "for one", "more cup",
    "of tea.",
]  # fmt: skip
BRIDGE_COMPACT = ["Nobody", "told", "me the", "bridge", "was", "closed."]
NINE_COLUMN = ["Nobody", "told me", "the old", "bridge", "was", "closed", "today."]
NINE_COMPACT = ["Nobody", "told me", "the old", "bridge", "was closed", "today."]
RAIN_COMPACT = ["We", "should", "wait", "here", "until", "the rain", "stops."]
UP_COLUMN = ["So", "we", "go", "up", "to", "it", "as", "he", "is", "on", "it."]

TALL_CENTRE = (120.0, 500.0)
SLIT_CENTRE = (35.0, 500.0)
#: `TALL_LOBE`'s centre of area; its box centre is (180, 500).
LOBE_CENTRE = (235.949, 513.406)
LOBE_BOX_CENTRE = (180.0, 500.0)

#: C-3: the comparison's tolerance for a centre, in px.
CENTRE_TOLERANCE_PX = 0.01
#: `typeset.line-height`, written out.
PINNED_LINE_HEIGHT = 1.08
#: AC-7's limit, written out and not read from `fit.COLUMN_MAX_RATIO`.
PINNED_MAX_RATIO = 2.0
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


def _ratio(block: TypesetBlock) -> float:
    """C-2: the block's height over its widest line, from its own lines."""
    return sum(line.height for line in block.lines) / max(line.advance for line in block.lines)


def _numbers(glyph: PlacedGlyph) -> list[float]:
    return [glyph.size_px, glyph.x, glyph.baseline_y, glyph.advance, *(glyph.ink or ())]


def _assert_same_block(block: TypesetBlock, expected: TypesetBlock) -> None:
    """The two blocks agree glyph for glyph (positions to `SAME`)."""
    assert _set_as(block) == _set_as(expected)
    assert block.text == expected.text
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


# --- AC-1, AC-9: a column in a very tall, thin balloon becomes a compact block ----------


def test_a_line_in_a_very_tall_thin_balloon_is_set_in_8_lines_not_a_column_of_12(
    faces: Faces,
) -> None:
    block = typeset(FERRY, TALL, faces)
    _assert_same_block(block, _expected_block(FERRY_COMPACT, 37.0, TALL_CENTRE))


def test_with_word_breaking_off_a_column_gives_way_to_the_same_8_lines(faces: Faces) -> None:
    block = typeset(FERRY, TALL, faces, word_breaks=False)
    _assert_same_block(block, _expected_block(FERRY_COMPACT, 37.0, TALL_CENTRE))


# --- AC-2: only a very tall, thin balloon ------------------------------------------------


def test_a_column_in_a_balloon_under_four_times_as_tall_as_wide_is_the_block_it_was(
    faces: Faces,
) -> None:
    block = typeset(FERRY, NOT_TALL, faces)
    _assert_same_block(block, _expected_block(FERRY_COLUMN, 42.0, (120.0, 384.0)))


def test_a_column_in_a_balloon_just_over_four_times_as_tall_as_wide_becomes_8_lines(
    faces: Faces,
) -> None:
    block = typeset(FERRY, JUST_TALL, faces)
    _assert_same_block(block, _expected_block(FERRY_COMPACT, 37.0, (120.0, 432.0)))


def test_a_balloon_exactly_four_times_as_tall_as_wide_is_very_tall_and_thin(faces: Faces) -> None:
    # The Lead Designer's edge (`## Design notes`, 1): 4.0 itself is in.
    block = typeset(FERRY, EXACTLY_TALL, faces)
    _assert_same_block(block, _expected_block(FERRY_COMPACT, 39.0, (125.0, 410.0)))


def test_a_balloon_one_pixel_short_of_four_times_as_tall_as_wide_keeps_its_column(
    faces: Faces,
) -> None:
    block = typeset(FERRY, A_PIXEL_SHORT, faces)
    _assert_same_block(block, _expected_block(FERRY_COLUMN_250, 42.0, (125.0, 409.5)))


# --- AC-3: only a column -----------------------------------------------------------------


@pytest.mark.parametrize(
    ("text", "lines"),
    [
        pytest.param(BRIDGE, BRIDGE_COMPACT, id="six-lines-ratio-1.72"),
        pytest.param(UP, ["So we", "go up to", "it as he", "is on it."], id="four-lines"),
        pytest.param(HI, [HI], id="one-line"),
    ],
)
def test_a_block_that_is_not_a_column_is_the_block_it_was_in_a_very_tall_balloon(
    faces: Faces, text: str, lines: list[str]
) -> None:
    block = typeset(text, TALL, faces)
    _assert_same_block(block, _expected_block(lines, 42.0, TALL_CENTRE))


# --- AC-4: never at the cost of more than a fifth of the size ----------------------------


@pytest.mark.parametrize(
    ("text", "polygon", "size_px", "lines", "centre"),
    [
        pytest.param(NINE, TALL, 42.0, NINE_COLUMN, TALL_CENTRE, id="compact-is-0.786-of-it"),
        pytest.param(UP, SLIT, 37.0, UP_COLUMN, SLIT_CENTRE, id="compact-is-0.378-of-it"),
    ],
)
def test_a_column_whose_compact_block_is_under_four_fifths_of_its_size_is_kept(
    faces: Faces,
    text: str,
    polygon: list[Point],
    size_px: float,
    lines: list[str],
    centre: Point,
) -> None:
    block = typeset(text, polygon, faces)
    _assert_same_block(block, _expected_block(lines, size_px, centre))


def test_a_compact_block_just_over_four_fifths_of_the_columns_size_is_used(faces: Faces) -> None:
    # Not a C-6 row (measured in RED): `NINE` 10 px wider than in AC-4. The column is
    # 42 px as there; the compact block is 34 px, 0.810 of it, against 33, 0.786.
    block = typeset(NINE, _rect(250, 1000), faces)
    _assert_same_block(block, _expected_block(NINE_COMPACT, 34.0, (125.0, 500.0)))


def test_a_compact_block_at_exactly_four_fifths_of_the_columns_size_is_used(faces: Faces) -> None:
    # The Lead Designer's edge (`## Design notes`): 0.8 itself is in. Not a C-6 row
    # (measured in RED): the column is 35 px in 8 lines, `RAIN_COMPACT` with "the" and
    # "rain" on lines of their own; the compact block is 28 px in 7 lines, 28 / 35 = 0.8.
    block = typeset(RAIN, _rect(150, 1000), faces)
    _assert_same_block(block, _expected_block(RAIN_COMPACT, 28.0, (75.0, 500.0)))


# --- AC-5: no compact block, and overflow ------------------------------------------------


def test_a_column_that_fits_no_other_way_is_kept_and_does_not_overflow(faces: Faces) -> None:
    block = typeset(FERRY, SLIT, faces)
    assert not block.overflowed
    _assert_same_block(block, _expected_block(FERRY_IN_THE_SLIT, 17.0, SLIT_CENTRE))


def test_a_text_that_overflows_a_very_tall_balloon_is_the_overflow_block_it_was(
    faces: Faces,
) -> None:
    block = typeset(FERRY_X8, SLIT, faces)
    _assert_same_block(block, _expected_block(FERRY_COLUMN * 8, 14.0, SLIT_CENTRE, overflowed=True))


# --- AC-6: the compact block is looked for about both centres -----------------------------


def test_a_lopsided_tall_balloons_compact_block_is_centred_on_the_centre_of_area(
    faces: Faces,
) -> None:
    block = typeset(BRIDGE, TALL_LOBE, faces)
    assert _set_as(block) == (False, 38.0, BRIDGE_COMPACT)  # no `[-]`: no drawn hyphen
    x, y = LOBE_CENTRE
    assert _middles(block) == pytest.approx([x] * 6, abs=CENTRE_TOLERANCE_PX)
    assert _vertical_middle(block) == pytest.approx(y, abs=CENTRE_TOLERANCE_PX)


# --- AC-7: inside the fitting area, and not a column --------------------------------------

COMPACT = [
    pytest.param(FERRY, TALL, 37.0, id="tall"),
    pytest.param(BRIDGE, TALL_LOBE, 38.0, id="tall-with-a-lobe"),
]


@pytest.mark.parametrize(("text", "polygon", "size_px"), COMPACT)
def test_every_glyph_of_the_compact_block_is_inside_the_twelve_percent_inset(
    faces: Faces, text: str, polygon: list[Point], size_px: float
) -> None:
    block = typeset(text, polygon, faces)
    assert (block.overflowed, block.size_px) == (False, size_px), "not the compact block"
    assert _outside(block, _expected_area(polygon)) == []


@pytest.mark.parametrize(("text", "polygon", "size_px"), COMPACT)
def test_the_compact_block_is_at_most_twice_as_tall_as_its_widest_line(
    faces: Faces, text: str, polygon: list[Point], size_px: float
) -> None:
    block = typeset(text, polygon, faces)
    assert _ratio(block) <= PINNED_MAX_RATIO, f"{len(block.lines)} lines at {block.size_px} px"


def test_control_the_twelve_line_column_is_over_three_times_as_tall_as_its_widest_line() -> None:
    # The ratio above rejects the block the story removes.
    column = _expected_block(FERRY_COLUMN, 42.0, TALL_CENTRE)
    assert _ratio(column) == pytest.approx(3.478, abs=0.001)


def test_control_the_compact_block_about_the_box_centre_leaves_the_fitting_area() -> None:
    # The containment check rejects the right block put about the wrong centre.
    block = _expected_block(BRIDGE_COMPACT, 38.0, LOBE_BOX_CENTRE)
    assert len(_outside(block, _expected_area(TALL_LOBE))) >= 5


# --- AC-8: the three numbers are design tokens --------------------------------------------

NUMBERS = [
    pytest.param("TALL_BALLOON_RATIO", "typeset.tall-balloon-ratio", 4.0, id="tall-balloon"),
    pytest.param("COLUMN_MAX_RATIO", "typeset.column-max-ratio", 2.0, id="column-max"),
    pytest.param("COLUMN_MIN_SIZE_RATIO", "typeset.column-min-size-ratio", 0.8, id="column-min"),
]


@pytest.mark.parametrize(("name", "token", "value"), NUMBERS)
def test_a_tall_balloon_number_in_the_typesetter_is_the_designers(
    name: str, token: str, value: float
) -> None:
    assert getattr(fit, name, "missing from fit.py") == value


@pytest.mark.parametrize(("name", "token", "value"), NUMBERS)
def test_a_tall_balloon_number_is_a_design_token(name: str, token: str, value: float) -> None:
    assert token in TOKENS, f"no design token {token}"
    assert float(TOKENS[token]) == value


# --- C-13: the second search does not buffer the balloon again ----------------------------


def test_a_balloon_whose_column_is_replaced_is_still_buffered_exactly_once(
    faces: Faces, monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-202 AC-1 for the one path its own shapes do not reach: none is this slender.
    real = shapely.buffer
    calls = 0

    def counting(*args: Any, **kwargs: Any) -> Any:
        nonlocal calls
        calls += 1
        return real(*args, **kwargs)

    monkeypatch.setattr(shapely, "buffer", counting)
    typeset(FERRY, TALL, faces)
    assert calls == 1, f"one typeset call buffered the balloon {calls} times, not once"
