"""MT-202 AC-1 to AC-3: one `typeset` call buffers the balloon once, same blocks.

**What is counted.** AC-1 is about work, not time: `shapely.buffer` (which
`Polygon.buffer` goes through) is replaced by a function that counts and then calls
the real one (the story's C-3). The count is exactly 1. "At most 1" would pass a
build that reached the fitting area by a route this test does not see, which
scores 0. Before MT-202 the counts were 91, 51, 61, 60 and 2 (C-4).

**Read out, not derived.** The sizes, line counts, centre and widths are MT-199's
baselines as the story states them. The shapes and texts are those of
`test_typeset_centre.py` and, for `THIN`, `test_typeset_fit.py`, copied here as each
typeset test file does.

**What passes before the change.** AC-2 and AC-3: nothing is remembered between
calls today. They are the guard on how the area comes to be built once: a cache that
outlives the call would satisfy AC-1 and set the wrong block here.
"""

from __future__ import annotations

from collections.abc import Callable
from typing import Any

import pytest
import shapely

from mangatl.typeset.fit import TypesetBlock, fitting_area, layout_at, line_widths, typeset
from mangatl.typeset.font import Faces, load_faces

Point = tuple[float, float]

LOBE_DEEP: list[Point] = [
    (200, 0), (400, 0), (400, 300), (80, 300), (80, 200), (200, 200), (200, 0),
]  # fmt: skip
LOBE_SHALLOW: list[Point] = [
    (200, 0), (400, 0), (400, 300), (150, 300), (150, 200), (200, 200), (200, 0),
]  # fmt: skip
RECT: list[Point] = [(0, 0), (500, 0), (500, 300), (0, 300), (0, 0)]
#: 200 px and 500 px wide about one centre, (650, 150), which no other shape here has.
NARROW: list[Point] = [(550, 0), (750, 0), (750, 300), (550, 300), (550, 0)]
WIDE: list[Point] = [(400, 0), (900, 0), (900, 300), (400, 300), (400, 0)]
#: A diagonal band so thin that its fitting area is empty.
THIN: list[Point] = [(0, 0), (4, 0), (100, 96), (100, 100), (96, 100), (0, 4), (0, 0)]

BRIDGE = "Nobody told me the bridge was closed."
FERRY = "The ferry leaves at nine, so we still have time for one more cup of tea."
FERRY_X4 = " ".join([FERRY] * 4)


@pytest.fixture(scope="module")
def faces() -> Faces:
    return load_faces()


@pytest.fixture
def buffers(monkeypatch: pytest.MonkeyPatch) -> Callable[[], int]:
    """How many times `shapely.buffer` has been called since this was last asked."""
    real = shapely.buffer
    calls = 0

    def counting(*args: Any, **kwargs: Any) -> Any:
        nonlocal calls
        calls += 1
        return real(*args, **kwargs)

    def since_last() -> int:
        nonlocal calls
        seen, calls = calls, 0
        return seen

    monkeypatch.setattr(shapely, "buffer", counting)
    return since_last


def _set_as(block: TypesetBlock) -> tuple[bool, float, int]:
    return block.overflowed, block.size_px, len(block.lines)


# --- AC-1: the balloon is buffered once ------------------------------------------------


@pytest.mark.parametrize(
    ("polygon", "text"),
    [
        pytest.param(LOBE_DEEP, BRIDGE, id="fits-only-about-the-second-centre"),
        pytest.param(LOBE_SHALLOW, BRIDGE, id="two-centres-and-a-broken-word"),
        pytest.param(LOBE_DEEP, FERRY_X4, id="overflows-about-both-centres"),
        pytest.param(THIN, BRIDGE, id="empty-fitting-area"),
        pytest.param(RECT, BRIDGE, id="fits-at-the-first-size"),
    ],
)
def test_typesetting_a_balloon_buffers_its_polygon_exactly_once(
    faces: Faces, buffers: Callable[[], int], polygon: list[Point], text: str
) -> None:
    typeset(text, polygon, faces)
    count = buffers()
    assert count == 1, f"one typeset call buffered the balloon {count} times, not once"


def test_the_same_balloon_typeset_again_is_buffered_once_again(
    faces: Faces, buffers: Callable[[], int]
) -> None:
    # C-1: once per call, not once per process. A cache kept between calls gives [1, 0].
    counts = []
    for _ in range(2):
        typeset(BRIDGE, LOBE_SHALLOW, faces)
        counts.append(buffers())
    assert counts == [1, 1], f"two typeset calls buffered the balloon {counts} times"


# --- AC-2: nothing one call learned is used for another --------------------------------


def test_a_balloon_is_set_the_same_before_and_after_another_balloon(faces: Faces) -> None:
    first = typeset(BRIDGE, LOBE_DEEP, faces)
    between = typeset(BRIDGE, RECT, faces)
    again = typeset(BRIDGE, LOBE_DEEP, faces)
    assert _set_as(first) == (False, 26.0, 6)
    assert _set_as(between) == (False, 42.0, 2)
    assert again == first  # every glyph: character, face, size, position, ink


@pytest.mark.parametrize(
    ("before", "set_as", "after"),
    [
        pytest.param(LOBE_DEEP, (False, 26.0, 6), RECT, id="another-shape"),
        # One centre and one number of points, so that widths remembered by size, line
        # count and centre are wrong too, not only a remembered area.
        pytest.param(NARROW, (False, 38.0, 6), WIDE, id="same-centre-wider"),
    ],
)
def test_a_polygon_changed_in_place_is_typeset_as_what_it_now_is(
    faces: Faces, before: list[Point], set_as: tuple[bool, float, int], after: list[Point]
) -> None:
    polygon = list(before)
    assert _set_as(typeset(BRIDGE, polygon, faces)) == set_as
    polygon[:] = after  # the same list object, so the same id()
    changed = typeset(BRIDGE, polygon, faces)
    assert _set_as(changed) == (False, 42.0, 2)
    # Last, so that this call cannot fill a cache with the right answer beforehand.
    assert changed == typeset(BRIDGE, after, faces)


# --- AC-3: `layout_at` and `line_widths` called directly -------------------------------


def test_layout_at_called_directly_builds_its_own_fitting_area(faces: Faces) -> None:
    centre = (294.275453794417, 155.9851886564853)
    block = layout_at(BRIDGE, LOBE_SHALLOW, faces, 34.0, centre=centre)
    assert block is not None
    assert _set_as(block) == (False, 34.0, 6)
    assert layout_at(BRIDGE, LOBE_SHALLOW, faces, 35.0) is None


def test_line_widths_called_directly_are_the_rectangles_inner_width() -> None:
    assert line_widths(fitting_area(RECT), 42.0, 2) == pytest.approx([427.993] * 2, abs=0.01)
