"""`mangatl.clean.mask.erase_mask`: the pixels cleaning is allowed to touch (MT-019).

Covers AC-1 (the erase mask is the region masks dilated by `MASK_DILATION_PX`
and clipped to the page) and the mask half of AC-5 (a dilation that would run
past the page edge is clipped, without an index error).

**The oracle is C-3's, read out, not a re-derived kernel.** C-3 pins the exact
structuring element - `cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2r+1,
2r+1))` - so the neighbourhood a single set pixel grows into is compared with
that element exactly; beside it stand the three facts C-3 states in words (the
pixel at distance `r` along an axis is set, the one at `r + 1` is not, and for
`r >= 2` the diagonal corner `(y + r, x + r)` is not - a disk, not a square),
so a reader does not have to trust the element to know what is being asserted.

**How the disk is pinned independently of the shipped value** (C-3 asked RED to
say). `MASK_DILATION_PX` is measured in GREEN and may legitimately come out as
0, at which point every axis assertion against the shipped value degrades to the
identity. So the shape tests set the constant with `monkeypatch.setattr` on the
module, for `r in {0, 1, 2, 3}`, and C-3 is amended to say `erase_mask` reads
`MASK_DILATION_PX` from its module at call time (never captured as a default
argument or a precomputed kernel at import). One further test runs against the
shipped value untouched, so the constant GREEN chooses is exercised as shipped.

Masks are built with PIL (`Image.fromarray(bool array)` saves a mode-`1`, 1-bit
PNG - the encoding MT-007 C-7 writes) rather than `conftest.one_bit_png`, whose
per-pixel loop costs ~280 ms for a page-sized mask (measured in MT-009).

**MT-152** adds the growth into cut glyphs (AC-1..AC-4, AC-7, C-1..C-4) below
the `== MT-152` line; its own header says how the constants and the oracle are
handled. The tests above it call `erase_mask` with two arguments and are AC-4's
evidence that a caller passing no page is unchanged.

**MT-168** adds the dash clause (AC-1..AC-6, AC-11, C-1..C-3) below the
`== MT-168` line, its own header saying how. Everything above that line is
unchanged and is AC-6's evidence that MT-152's pages give the same mask.

Nothing here loads a model. No per-test timeout exists in this project
(`pytest-timeout` is not a dependency), so there is no budget to size; every
test here is a handful of page-sized boolean arrays.
"""

from __future__ import annotations

import dataclasses
import inspect
import math
from collections.abc import Callable, Sequence
from fractions import Fraction
from io import BytesIO
from typing import cast

import _own_glyph_world as own
import cv2
import numpy as np
import pytest
from numpy.typing import NDArray
from PIL import Image

import mangatl.clean.mask as mask_module
from mangatl.clean.mask import MASK_DILATION_PX, erase_mask
from mangatl.domain.region import RawRegion

#: A non-square page, `(width, height)`. W != H so that a `(width, height)` /
#: `(height, width)` confusion produces the wrong shape instead of passing.
_PAGE = (240, 160)

#: The dilation radii the disk is pinned at, independently of the shipped value.
_RADII = (0, 1, 2, 3)


def _png(mask: NDArray[np.bool_]) -> bytes:
    """A boolean `(height, width)` array as a 1-bit PNG, MT-007's encoding."""
    buffer = BytesIO()
    Image.fromarray(mask).save(buffer, format="PNG")
    return buffer.getvalue()


def _region(mask: NDArray[np.bool_]) -> RawRegion:
    """A `RawRegion` carrying `mask`. The polygon is irrelevant to `erase_mask`."""
    return RawRegion(
        polygon=((0, 0), (1, 0), (1, 1), (0, 0)),
        mask=_png(mask),
        confidence=0.9,
        kind="bubble",
    )


def _blank(size: tuple[int, int]) -> NDArray[np.bool_]:
    width, height = size
    return np.zeros((height, width), dtype=bool)


def _point_region(size: tuple[int, int], y: int, x: int) -> RawRegion:
    mask = _blank(size)
    mask[y, x] = True
    return _region(mask)


def _rect_region(size: tuple[int, int], rect: tuple[int, int, int, int]) -> RawRegion:
    """A region whose mask is the half-open page rectangle `(x0, y0, x1, y1)`."""
    x0, y0, x1, y1 = rect
    mask = _blank(size)
    mask[y0:y1, x0:x1] = True
    return _region(mask)


def _kernel(radius: int) -> NDArray[np.bool_]:
    """C-3's structuring element, read out of the contract."""
    side = 2 * radius + 1
    element = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(element, dtype=bool)


# -- shape, dtype and the empty case -------------------------------------------


def test_the_erase_mask_is_a_height_by_width_boolean_array_for_a_width_height_page_size() -> None:
    """C-3: `page_size` is `(width, height)`, the result is `(height, width)`."""
    width, height = _PAGE
    result = erase_mask([_point_region(_PAGE, 10, 20)], _PAGE)

    assert result.shape == (height, width)
    assert result.dtype == np.bool_


def test_no_regions_gives_an_all_false_mask_of_the_page_shape() -> None:
    """C-3: `regions == []` is not an error; it is a page with nothing to erase."""
    width, height = _PAGE
    result = erase_mask([], _PAGE)

    assert result.shape == (height, width)
    assert result.dtype == np.bool_
    assert not result.any()


# -- AC-1: dilation by MASK_DILATION_PX, the disk pinned per radius --------------


@pytest.mark.parametrize("radius", _RADII)
def test_a_single_mask_pixel_dilates_to_the_elliptical_kernel_centred_on_it(
    radius: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """AC-1: a lone pixel well inside the page grows into exactly C-3's element.

    The 9x9 neighbourhood is compared, not just the element's own footprint, so
    a dilation that reached further than `r` is caught as well as one that fell
    short.
    """
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", radius)
    y, x = 80, 120
    result = erase_mask([_point_region(_PAGE, y, x)], _PAGE)

    expected = np.zeros((9, 9), dtype=bool)
    expected[4 - radius : 5 + radius, 4 - radius : 5 + radius] = _kernel(radius)
    assert np.array_equal(result[y - 4 : y + 5, x - 4 : x + 5], expected), (
        f"r={radius}: the neighbourhood of the dilated pixel is not the"
        f" MORPH_ELLIPSE element of side {2 * radius + 1}"
    )
    assert int(result.sum()) == int(_kernel(radius).sum()), (
        "pixels were set away from the dilated point"
    )


@pytest.mark.parametrize("radius", [r for r in _RADII if r >= 1])
def test_the_dilation_reaches_exactly_r_pixels_along_each_axis(
    radius: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """AC-1, C-3's oracle in words: distance `r` along an axis is set, `r + 1`
    is not, in all four directions."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", radius)
    y, x = 80, 120
    result = erase_mask([_point_region(_PAGE, y, x)], _PAGE)

    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        assert result[y + dy * radius, x + dx * radius], (
            f"r={radius}: the pixel {radius} px away along ({dy}, {dx}) is not set"
        )
        assert not result[y + dy * (radius + 1), x + dx * (radius + 1)], (
            f"r={radius}: the pixel {radius + 1} px away along ({dy}, {dx}) is set"
        )


@pytest.mark.parametrize("radius", [r for r in _RADII if r >= 2])
def test_the_dilation_is_a_disk_and_not_a_square(
    radius: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """AC-1, C-3: for `r >= 2` the diagonal corner `(y + r, x + r)` is not set."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", radius)
    y, x = 80, 120
    result = erase_mask([_point_region(_PAGE, y, x)], _PAGE)

    for dy, dx in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        assert not result[y + dy * radius, x + dx * radius], (
            f"r={radius}: the corner ({dy * radius}, {dx * radius}) is set - a square"
            " kernel, not the ellipse"
        )


def test_radius_zero_is_the_identity(monkeypatch: pytest.MonkeyPatch) -> None:
    """C-3: `r = 0` returns the union of the masks unchanged."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", 0)
    mask = _blank(_PAGE)
    mask[30:50, 40:90] = True
    mask[100, 200] = True

    result = erase_mask([_region(mask)], _PAGE)

    assert np.array_equal(result, mask)


def test_the_shipped_dilation_constant_is_what_erase_mask_applies() -> None:
    """AC-1 against the value GREEN ships, untouched: a lone pixel grows into
    the element of radius `MASK_DILATION_PX`, read from the module."""
    assert isinstance(MASK_DILATION_PX, int)
    assert MASK_DILATION_PX >= 0
    y, x = 80, 120
    result = erase_mask([_point_region(_PAGE, y, x)], _PAGE)

    r = MASK_DILATION_PX
    assert np.array_equal(result[y - r : y + r + 1, x - r : x + r + 1], _kernel(r))
    assert int(result.sum()) == int(_kernel(r).sum())


# -- AC-1: the union ------------------------------------------------------------


def test_the_erase_mask_is_the_union_of_every_regions_dilated_mask(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """AC-1: two separate regions both appear, each dilated; nothing else does."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", 2)
    first = (20, 20, 40, 30)
    second = (150, 100, 170, 140)

    both = erase_mask([_rect_region(_PAGE, first), _rect_region(_PAGE, second)], _PAGE)
    only_first = erase_mask([_rect_region(_PAGE, first)], _PAGE)
    only_second = erase_mask([_rect_region(_PAGE, second)], _PAGE)

    assert np.array_equal(both, only_first | only_second)
    assert only_first.any()
    assert only_second.any()
    assert not (only_first & only_second).any(), "the fixture regions must not touch"


def test_overlapping_regions_are_unioned_rather_than_counted_twice(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """AC-1: the overlap is one set of pixels; a bool mask cannot hold a count."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", 0)
    a = (20, 20, 60, 60)
    b = (40, 40, 80, 80)

    result = erase_mask([_rect_region(_PAGE, a), _rect_region(_PAGE, b)], _PAGE)

    assert int(result.sum()) == 40 * 40 + 40 * 40 - 20 * 20


# -- the decode: nonzero is in the mask, a wrong size is refused ------------------


def test_any_nonzero_pixel_of_an_eight_bit_mask_counts_as_in_the_mask(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3: "nonzero = in the mask". A greyscale PNG with value 1 is a mask
    pixel, not a near-black background pixel."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", 0)
    width, height = _PAGE
    grey = np.zeros((height, width), dtype=np.uint8)
    grey[10:20, 30:40] = 1
    buffer = BytesIO()
    Image.fromarray(grey, mode="L").save(buffer, format="PNG")
    region = RawRegion(
        polygon=((0, 0), (1, 0), (1, 1), (0, 0)),
        mask=buffer.getvalue(),
        confidence=0.9,
        kind="box",
    )

    result = erase_mask([region], _PAGE)

    assert np.array_equal(result, grey != 0)


def test_a_region_mask_of_the_wrong_size_is_refused_naming_its_index() -> None:
    """C-3: never resize, transpose or crop a mask silently.

    The third region's mask is the page **transposed** - the most plausible way
    to get a wrong size, and the one a silent `.T` would "fix". The message must
    name index 2, the offending region's position in the sequence.
    """
    width, height = _PAGE
    good = _rect_region(_PAGE, (10, 10, 20, 20))
    transposed = _region(np.zeros((width, height), dtype=bool))

    with pytest.raises(ValueError, match=r"\b2\b"):
        erase_mask([good, good, transposed], _PAGE)


# -- AC-5 (mask half): a dilation running past the edge is clipped ------------------


@pytest.mark.parametrize(
    ("corner", "y", "x"),
    [
        ("top-left", 0, 0),
        ("top-right", 0, _PAGE[0] - 1),
        ("bottom-left", _PAGE[1] - 1, 0),
        ("bottom-right", _PAGE[1] - 1, _PAGE[0] - 1),
    ],
)
@pytest.mark.parametrize("radius", [1, 3])
def test_a_dilation_past_a_page_corner_is_clipped_to_the_page(
    corner: str, y: int, x: int, radius: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """AC-1 and AC-5: a mask pixel on a corner dilates without an index error,
    the result keeps the page's shape, and exactly the in-page quarter of the
    element is set - nothing wraps round to the opposite edge."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", radius)
    width, height = _PAGE

    result = erase_mask([_point_region(_PAGE, y, x)], _PAGE)

    assert result.shape == (height, width), corner
    element = _kernel(radius)
    # The quarter of the element centred at (y, x) that lies inside the page.
    ky0 = radius - min(radius, y)
    ky1 = radius + min(radius, height - 1 - y) + 1
    kx0 = radius - min(radius, x)
    kx1 = radius + min(radius, width - 1 - x) + 1
    inside = element[ky0:ky1, kx0:kx1]
    assert int(result.sum()) == int(inside.sum()), (
        f"{corner}, r={radius}: {int(result.sum())} pixels set, expected the"
        f" {int(inside.sum())} of the element that lie inside the page"
    )
    py0, px0 = y - (radius - ky0), x - (radius - kx0)
    window = result[py0 : py0 + inside.shape[0], px0 : px0 + inside.shape[1]]
    assert np.array_equal(window, inside), corner


def test_a_region_along_a_whole_edge_is_clipped_and_keeps_the_page_shape(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """AC-5: a region spanning the full top edge dilates downwards only."""
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", 3)
    width, height = _PAGE

    result = erase_mask([_rect_region(_PAGE, (0, 0, width, 2))], _PAGE)

    assert result.shape == (height, width)
    assert result[: 2 + 3, :].all()
    assert not result[2 + 3 :, :].any()


# == MT-152: a glyph the erase mask cuts is erased whole, on paper ===============
#
# Synthetic pages, `(height, width)` grey `uint8`: white paper (255), black glyph
# blobs (0), a balloon outline, a tone patch. "The mask" of a region is its own
# stored mask, before dilation.
#
# **The oracle is built here, never by the code under test** (C-7): every
# expected mask is a union of rectangles dilated by `_dilate`, C-3's elliptical
# element written out. Where a criterion says "equals `erase_mask(regions,
# size)`" the two-argument call is compared as the criterion says, and beside it
# the independent `_dilate(union)`.
#
# **The constants are set, never read** (C-1, C-6): `_glyph_constants` sets all
# five on the module with `monkeypatch` (`raising=False`, so the file runs before
# GREEN adds them) and the geometry is built from the values as set. The size and
# ring rules run across a band of each constant. Only three tests read the
# shipped values: the C-7 sanity bounds, a page-shaped page accepted, and one
# 10 px dot (a C-6 positive) that any acceptable derivation must grow.
#
# **Every call that passes a page goes through `_grown`**, which first asserts
# that `erase_mask` has C-1's `page` parameter. Before GREEN each such test fails
# on that assertion, naming what is missing, rather than on a `TypeError`.

_PAPER = 255
_BLACK = 0

#: C-6's provisional values. A starting point only: each test sets its own.
_PROVISIONAL: dict[str, float] = {
    "GLYPH_INK_GREY": 128,
    "GLYPH_MAX_SIDE_PX": 80,
    "GLYPH_RING_PX": 2,
    "GLYPH_PAPER_GREY": 200,
    "GLYPH_PAPER_RING_FRACTION": 0.8,
}

_GLYPH_NAMES = tuple(_PROVISIONAL)

#: Three settings of all five constants: C-6's, a tight one and a loose one.
#: AC-1's outcome must not depend on which a derivation lands on.
_CONSTANT_BANDS: dict[str, dict[str, float]] = {
    "provisional": dict(_PROVISIONAL),
    "tight": {
        "GLYPH_INK_GREY": 64,
        "GLYPH_MAX_SIDE_PX": 30,
        "GLYPH_RING_PX": 1,
        "GLYPH_PAPER_GREY": 240,
        "GLYPH_PAPER_RING_FRACTION": 0.95,
    },
    "loose": {
        "GLYPH_INK_GREY": 160,
        "GLYPH_MAX_SIDE_PX": 200,
        "GLYPH_RING_PX": 3,
        "GLYPH_PAPER_GREY": 170,
        "GLYPH_PAPER_RING_FRACTION": 0.5,
    },
}

Rect = tuple[int, int, int, int]  # x0, y0, x1, y1, half-open

#: AC-1's glyph: 20 wide, 30 tall. The region's mask covers its top 60 % (rows
#: 50..67 of 50..79) and 3 px of paper on three sides, as a real mask does.
_BLOB: Rect = (100, 50, 120, 80)
_TOP_60: Rect = (97, 47, 123, 68)
#: A second glyph on the same page, which no mask overlaps.
_UNTOUCHED: Rect = (170, 60, 185, 80)


def _glyph_constants(
    monkeypatch: pytest.MonkeyPatch, *, dilation: int = 2, **overrides: float
) -> dict[str, float]:
    """Set the five glyph constants and `MASK_DILATION_PX` on the module and
    return the values set. `raising=False`: before GREEN they do not exist."""
    values = {**_PROVISIONAL, **overrides}
    for name, value in values.items():
        monkeypatch.setattr(mask_module, name, value, raising=False)
    monkeypatch.setattr(mask_module, "MASK_DILATION_PX", dilation)
    return values


def _grown(regions: Sequence[RawRegion], size: tuple[int, int], page: object) -> NDArray[np.bool_]:
    """`erase_mask(regions, size, page)`, after checking C-1's signature."""
    parameters = inspect.signature(erase_mask).parameters
    assert "page" in parameters, (
        "erase_mask takes no `page` argument: C-1's third parameter"
        f" (`page: NDArray[np.uint8] | None = None`) is missing; it takes {list(parameters)}"
    )
    grow: Callable[..., NDArray[np.bool_]] = erase_mask
    return grow(regions, size, page)


def _paper(size: tuple[int, int] = _PAGE) -> NDArray[np.uint8]:
    width, height = size
    return np.full((height, width), _PAPER, dtype=np.uint8)


def _box(size: tuple[int, int], *rects: Rect) -> NDArray[np.bool_]:
    mask = _blank(size)
    for x0, y0, x1, y1 in rects:
        mask[y0:y1, x0:x1] = True
    return mask


def _ink(page: NDArray[np.uint8], rect: Rect, value: int = _BLACK) -> None:
    x0, y0, x1, y1 = rect
    page[y0:y1, x0:x1] = value


def _dilate(mask: NDArray[np.bool_], radius: int) -> NDArray[np.bool_]:
    """C-3 step 7, written out: the elliptical element of side `2r + 1`; `r = 0`
    is the identity. Off-page pixels contribute nothing (cv2's default border)."""
    if radius == 0:
        return mask.copy()
    side = 2 * radius + 1
    element = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(cv2.dilate(mask.astype(np.uint8), element), dtype=bool)


def _differs(result: NDArray[np.bool_], expected: NDArray[np.bool_]) -> str:
    """One line a failure can be read from: what is missing, what is extra."""
    missing = int((expected & ~result).sum())
    extra = int((result & ~expected).sum())
    return f"{missing} expected pixels missing, {extra} unexpected pixels set"


def _ac1_world() -> tuple[NDArray[np.uint8], list[RawRegion], NDArray[np.bool_], NDArray[np.bool_]]:
    """AC-1's page, its one region, the region's mask and the blob."""
    page = _paper()
    _ink(page, _BLOB)
    _ink(page, _UNTOUCHED)
    mask = _box(_PAGE, _TOP_60)
    return page, [_region(mask)], mask, _box(_PAGE, _BLOB)


# -- C-1: the names -------------------------------------------------------------


def test_the_five_glyph_constants_and_source_grey_are_exported_beside_the_old_names() -> None:
    """C-1: all five constants and `source_grey` are in `__all__`, and
    `MASK_DILATION_PX` and `erase_mask` still are."""
    exported = set(mask_module.__all__)
    missing = [
        name
        for name in (*_GLYPH_NAMES, "source_grey", "MASK_DILATION_PX", "erase_mask")
        if name not in exported or not hasattr(mask_module, name)
    ]
    assert missing == [], f"mangatl.clean.mask does not define and export {missing}"


def test_the_shipped_glyph_constants_satisfy_what_any_derivation_must() -> None:
    """C-7, oracle-free: never a value, only what every derivation must hold -
    `0 < INK < PAPER <= 255`, `0 < FRACTION <= 1`, `MAX_SIDE >= 1`, `RING >= 1`."""
    values = {name: getattr(mask_module, name, None) for name in _GLYPH_NAMES}
    assert None not in values.values(), f"not defined yet: {values}"
    for name in ("GLYPH_INK_GREY", "GLYPH_MAX_SIDE_PX", "GLYPH_RING_PX", "GLYPH_PAPER_GREY"):
        value = values[name]
        assert isinstance(value, int) and not isinstance(value, bool), f"{name} = {value!r}"
    fraction = values["GLYPH_PAPER_RING_FRACTION"]
    assert isinstance(fraction, float), f"GLYPH_PAPER_RING_FRACTION = {fraction!r}"
    ink, paper = int(values["GLYPH_INK_GREY"]), int(values["GLYPH_PAPER_GREY"])
    assert 0 < ink < paper <= 255, f"GLYPH_INK_GREY {ink}, GLYPH_PAPER_GREY {paper}"
    assert 0 < fraction <= 1, f"GLYPH_PAPER_RING_FRACTION {fraction}"
    assert int(values["GLYPH_MAX_SIDE_PX"]) >= 1, values["GLYPH_MAX_SIDE_PX"]
    assert int(values["GLYPH_RING_PX"]) >= 1, values["GLYPH_RING_PX"]


# -- C-2: the one grey conversion -------------------------------------------------


def _source_grey() -> Callable[[NDArray[np.uint8]], NDArray[np.uint8]]:
    """`mangatl.clean.mask.source_grey`, read late so this file imports before GREEN."""
    function = getattr(mask_module, "source_grey", None)
    assert callable(function), "mangatl.clean.mask.source_grey does not exist (C-1, C-2)"
    return cast("Callable[[NDArray[np.uint8]], NDArray[np.uint8]]", function)


def test_source_grey_is_pils_601_luma_of_the_rgb_page() -> None:
    """C-2: `np.asarray(Image.fromarray(rgb, "RGB").convert("L"))`, exactly, as
    an `(H, W)` `uint8` array. Every channel varies independently, so a mean, a
    single channel or a BGR reading differs from it somewhere."""
    source_grey = _source_grey()
    rng = np.random.default_rng(152)
    rgb = rng.integers(0, 256, size=(37, 53, 3), dtype=np.uint8)

    grey = source_grey(rgb)

    expected = np.asarray(Image.fromarray(rgb, "RGB").convert("L"))
    assert grey.shape == (37, 53), grey.shape
    assert grey.dtype == np.uint8, grey.dtype
    assert np.array_equal(grey, expected), (
        f"{int((grey != expected).sum())} of {expected.size} pixels are not PIL's L of the page"
    )


def test_source_grey_of_a_greyscale_scan_is_the_grey_itself() -> None:
    """C-2: for a greyscale scan the round trip is exact, at all 256 levels."""
    source_grey = _source_grey()
    levels = np.arange(256, dtype=np.uint8).reshape(16, 16)

    grey = source_grey(np.stack([levels] * 3, axis=-1))

    assert np.array_equal(grey, levels)


# -- AC-1: a cut glyph is erased whole -------------------------------------------


@pytest.mark.parametrize("band", sorted(_CONSTANT_BANDS))
@pytest.mark.parametrize("radius", [0, 2, 3])
def test_a_glyph_whose_top_60_percent_is_masked_is_erased_whole_and_nothing_else_is_added(
    band: str, radius: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-1**: the result is exactly `(mask | whole blob)` dilated by
    `MASK_DILATION_PX` - the lower 40 % of the blob is in it, and nothing else
    is: not the second glyph on the page, which no mask overlaps."""
    _glyph_constants(monkeypatch, dilation=radius, **_CONSTANT_BANDS[band])
    page, regions, mask, blob = _ac1_world()

    result = _grown(regions, _PAGE, page)

    expected = _dilate(mask | blob, radius)
    lower = blob & ~mask
    assert result.shape == mask.shape and result.dtype == np.bool_
    assert bool(result[lower].all()), (
        f"{int((lower & ~result).sum())} of {int(lower.sum())} pixels of the glyph's"
        " unmasked lower 40 % are not in the erase mask; AC-1 erases the glyph whole"
    )
    assert np.array_equal(result, expected), (
        f"band {band}, r={radius}: {_differs(result, expected)}"
    )


def test_with_the_rule_off_a_glyph_is_touched_only_by_the_raw_mask_never_by_its_dilation(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3 step 3: a glyph one paper row below the mask is inside the
    *dilated* mask's reach (r = 2) but overlaps no raw mask pixel, so it is not
    grown into: only the dilation's own reach of it is in the result.

    **MT-188 C-11** replaced MT-152's
    `test_a_glyph_is_touched_only_by_the_raw_mask_never_by_its_dilation` with
    this test and the next. This one keeps its assertions word for word under
    MT-188's off switch (`OWN_GLYPH_MAX_SPREAD = -1`): MT-152's own growth
    still reads the raw mask, never its dilation. Earned by MT-188's DV-5."""
    _glyph_constants(monkeypatch, dilation=2)
    _own_glyph_rule_off(monkeypatch)
    page = _paper()
    near: Rect = (100, 69, 120, 90)  # row 68 is paper; the mask ends at row 67
    _ink(page, near)
    mask = _box(_PAGE, (97, 47, 123, 68))

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask, 2)
    assert bool((expected & _box(_PAGE, near)).any()), "the fixture: the dilation reaches it"
    assert np.array_equal(result, expected), _differs(result, expected)
    assert np.array_equal(result, erase_mask([_region(mask)], _PAGE))


def test_with_the_rule_on_a_glyph_the_masks_dilation_cuts_on_paper_is_erased_whole(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**MT-188 C-11, AC-6** - the reversal the user decided (Q-6, 2026-12-09,
    "Yes, widen it"). The same page as the test above: the dilation cuts the
    block and no raw mask pixel touches it, so MT-152's growth leaves it; but
    with MT-188's rule on at its shipped values, nothing but paper stands
    around the block once it is taken, so it is taken whole. The erase mask is
    exactly `_dilate(mask | block, 2)`: the block whole, and nothing else."""
    _glyph_constants(monkeypatch, dilation=2)
    page = _paper()
    near: Rect = (100, 69, 120, 90)  # row 68 is paper; the mask ends at row 67
    _ink(page, near)
    mask = _box(_PAGE, (97, 47, 123, 68))

    result = _grown([_region(mask)], _PAGE, page)

    block = _box(_PAGE, near)
    assert bool((_dilate(mask, 2) & block).any()), "the fixture: the dilation reaches it"
    assert not bool((mask & block).any()), "the fixture: no raw mask pixel touches it"
    expected = _dilate(mask | block, 2)
    assert np.array_equal(result, expected), (
        f"the block one paper row under the mask is not taken whole: {_differs(result, expected)}"
    )


def test_a_glyph_is_not_grown_into_because_a_grown_glyph_reaches_it(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3: growth happens once. The cut glyph is grown whole; a second glyph
    two paper rows below it is within the dilation of the GROWN pixels, and
    outside the ring (`GLYPH_RING_PX = 1`), but no mask overlaps it: only the
    dilation's reach of it is in the result, never the whole of it."""
    _glyph_constants(monkeypatch, dilation=2, GLYPH_RING_PX=1)
    page = _paper()
    _ink(page, _BLOB)
    below: Rect = (100, 82, 120, 100)  # rows 80 and 81 are paper
    _ink(page, below)
    mask = _box(_PAGE, _TOP_60)

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask | _box(_PAGE, _BLOB), 2)
    assert np.array_equal(result, expected), _differs(result, expected)


def test_components_are_eight_connected_so_a_diagonal_join_is_one_glyph(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3 step 2: two strokes meeting only corner to corner are one
    8-connected component. The mask covers part of the upper stroke; the
    lower stroke is grown too. A 4-connected labelling leaves it out."""
    _glyph_constants(monkeypatch, dilation=2)
    page = _paper()
    upper: Rect = (100, 50, 110, 60)
    lower: Rect = (110, 60, 120, 75)  # (109, 59) and (110, 60) touch diagonally
    _ink(page, upper)
    _ink(page, lower)
    mask = _box(_PAGE, (98, 48, 112, 55))

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask | _box(_PAGE, upper, lower), 2)
    assert np.array_equal(result, expected), _differs(result, expected)


@pytest.mark.parametrize("ink_grey", [64, 128, 160])
def test_a_pixel_at_the_ink_limit_is_ink_and_one_level_lighter_is_not(
    ink_grey: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-3 step 1, `page <= GLYPH_INK_GREY`, across a band of the constant: the
    glyph's unmasked lower 40 % at exactly the limit is part of it and is
    grown; one level lighter it is not ink, so nothing is added."""
    _glyph_constants(monkeypatch, dilation=2, GLYPH_INK_GREY=ink_grey, GLYPH_PAPER_GREY=230)
    mask = _box(_PAGE, _TOP_60)
    blob = _box(_PAGE, _BLOB)
    lower = blob & ~mask

    at_limit = _paper()
    at_limit[mask & blob] = _BLACK
    at_limit[lower] = ink_grey
    lighter = at_limit.copy()
    lighter[lower] = ink_grey + 1

    grown = _grown([_region(mask)], _PAGE, at_limit)
    not_grown = _grown([_region(mask)], _PAGE, lighter)

    expected = _dilate(mask | blob, 2)
    assert np.array_equal(grown, expected), f"at the limit: {_differs(grown, expected)}"
    assert np.array_equal(not_grown, _dilate(mask, 2)), (
        f"one level lighter: {_differs(not_grown, _dilate(mask, 2))}"
    )


# -- AC-1 and AC-2's rule: the size limit, equal is a glyph ----------------------


def _bar(orientation: str, side: int) -> tuple[Rect, Rect]:
    """A solid 8 px bar `side` long from (20, 20), and a mask over its first 6 px
    along its length (2 px of paper round it)."""
    x0, y0 = 20, 20
    if orientation == "wide":
        return (x0, y0, x0 + side, y0 + 8), (x0 - 2, y0 - 2, x0 + 6, y0 + 10)
    return (x0, y0, x0 + 8, y0 + side), (x0 - 2, y0 - 2, x0 + 10, y0 + 6)


@pytest.mark.parametrize("orientation", ["wide", "tall"])
@pytest.mark.parametrize("max_side", [12, 40, 80, 120])
def test_a_solid_glyph_exactly_at_the_size_limit_is_grown_and_one_pixel_over_is_not(
    max_side: int, orientation: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-3 step 4, across a band of `GLYPH_MAX_SIDE_PX`: a bounding box exactly
    the limit wide (or tall) is a glyph; one pixel more is not, whichever
    side it is."""
    _glyph_constants(monkeypatch, dilation=2, GLYPH_MAX_SIDE_PX=max_side)
    for side, is_glyph in ((max_side, True), (max_side + 1, False)):
        bar, cover = _bar(orientation, side)
        page = _paper()
        _ink(page, bar)
        mask = _box(_PAGE, cover)

        result = _grown([_region(mask)], _PAGE, page)

        expected = _dilate(mask | _box(_PAGE, bar), 2) if is_glyph else _dilate(mask, 2)
        assert np.array_equal(result, expected), (
            f"{orientation} side {side} against GLYPH_MAX_SIDE_PX {max_side}"
            f" ({'a glyph' if is_glyph else 'not a glyph'}): {_differs(result, expected)}"
        )


# -- AC-2: a balloon's outline is never grown into ------------------------------


def _outline_world(
    longer_side: int, orientation: str
) -> tuple[NDArray[np.uint8], NDArray[np.bool_], NDArray[np.bool_]]:
    """A 2 px balloon outline on white paper, `longer_side` along one axis and
    40 px along the other, and a region mask overlapping its left edge and
    some of the balloon's inside. Returns the page, the mask and the outline."""
    x0, y0 = 8, 8
    width, height = (longer_side, 40) if orientation == "wide" else (40, longer_side)
    outline = _box(_PAGE, (x0, y0, x0 + width, y0 + height))
    outline &= ~_box(_PAGE, (x0 + 2, y0 + 2, x0 + width - 2, y0 + height - 2))
    page = _paper()
    page[outline] = _BLACK
    mask = _box(_PAGE, (x0 - 1, y0 + 12, x0 + 12, y0 + 26))
    return page, mask, outline


@pytest.mark.parametrize("orientation", ["wide", "tall"])
@pytest.mark.parametrize("max_side", [30, 80, 120])
def test_a_balloon_outline_the_mask_overlaps_is_not_added(
    max_side: int, orientation: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2**, across a band of `GLYPH_MAX_SIDE_PX`: the outline is one
    component one pixel longer than the limit, on paper (its ring is all
    white, so only the size rule can hold it back). The result equals
    `erase_mask(regions, size)`: no outline pixel is added."""
    _glyph_constants(monkeypatch, dilation=2, GLYPH_MAX_SIDE_PX=max_side)
    page, mask, _outline = _outline_world(max_side + 1, orientation)
    regions = [_region(mask)]

    result = _grown(regions, _PAGE, page)

    today = erase_mask(regions, _PAGE)
    added = int((result & ~today).sum())
    assert added == 0, (
        f"{added} pixels were added past erase_mask(regions, size); an outline"
        f" {max_side + 1} px long is not a glyph under GLYPH_MAX_SIDE_PX {max_side}"
    )
    assert np.array_equal(result, today), _differs(result, today)
    assert np.array_equal(today, _dilate(mask, 2))


@pytest.mark.parametrize("orientation", ["wide", "tall"])
@pytest.mark.parametrize("raised_by", [0, 1, 50])
def test_the_same_outline_is_added_once_the_size_limit_is_raised_above_it(
    raised_by: int, orientation: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2's control**: the same page and mask with `GLYPH_MAX_SIDE_PX`
    raised to the outline's longer side (equal is a glyph), or above it, DOES
    add the whole outline - so the size rule is what held it back above."""
    longer_side = 81
    _glyph_constants(monkeypatch, dilation=2, GLYPH_MAX_SIDE_PX=longer_side + raised_by)
    page, mask, outline = _outline_world(longer_side, orientation)

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask | outline, 2)
    assert bool(result[outline].all()), (
        f"{int((outline & ~result).sum())} of {int(outline.sum())} outline pixels are"
        f" not added with GLYPH_MAX_SIDE_PX {longer_side + raised_by}"
    )
    assert np.array_equal(result, expected), _differs(result, expected)


# -- AC-3: a glyph-sized blob in screentone is not grown into ---------------------


def _tone_world(
    tone: int | None,
) -> tuple[NDArray[np.uint8], NDArray[np.bool_], NDArray[np.bool_]]:
    """AC-1's blob and mask; with `tone`, inside a 120x100 tone patch of that
    grey (lighter than ink, darker than paper, so the blob is its own
    component and its whole ring is not paper). `None` is white paper."""
    page = _paper()
    if tone is not None:
        _ink(page, (60, 20, 180, 120), tone)
    _ink(page, _BLOB)
    return page, _box(_PAGE, _TOP_60), _box(_PAGE, _BLOB)


@pytest.mark.parametrize("fraction", [0.05, 0.5, 0.8, 1.0])
@pytest.mark.parametrize("ring_px", [1, 2, 3])
@pytest.mark.parametrize("shade", ["darkest", "middle", "lightest"])
def test_a_glyph_sized_blob_inside_screentone_is_not_added(
    shade: str, ring_px: int, fraction: float, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-3**, across a band of `GLYPH_PAPER_RING_FRACTION` and
    `GLYPH_RING_PX`: the blob sits in a tone patch whose grey runs from one
    level above the ink limit to one level under the paper limit. Its ring holds
    no paper, under any fraction, so the result equals `erase_mask(regions, size)`."""
    values = _glyph_constants(
        monkeypatch, dilation=2, GLYPH_RING_PX=ring_px, GLYPH_PAPER_RING_FRACTION=fraction
    )
    ink, paper = int(values["GLYPH_INK_GREY"]), int(values["GLYPH_PAPER_GREY"])
    tone = {"darkest": ink + 1, "middle": (ink + paper) // 2, "lightest": paper - 1}[shade]
    page, mask, _blob = _tone_world(tone)
    regions = [_region(mask)]

    result = _grown(regions, _PAGE, page)

    today = erase_mask(regions, _PAGE)
    assert np.array_equal(result, today), (
        f"tone {tone}, ring {ring_px} px, fraction {fraction}: {_differs(result, today)}"
        " against erase_mask(regions, size)"
    )


@pytest.mark.parametrize("fraction", [0.05, 0.5, 0.8, 1.0])
@pytest.mark.parametrize("ring_px", [1, 2, 3])
def test_the_same_blob_and_mask_on_white_paper_is_added_whole(
    ring_px: int, fraction: float, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-3's control**: the same blob and mask with the tone patch gone is
    added whole, under every setting the test above runs - so the ring is what
    held it back there."""
    _glyph_constants(
        monkeypatch, dilation=2, GLYPH_RING_PX=ring_px, GLYPH_PAPER_RING_FRACTION=fraction
    )
    page, mask, blob = _tone_world(None)

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask | blob, 2)
    assert np.array_equal(result, expected), _differs(result, expected)


# -- C-3 step 5: the ring, exactly ------------------------------------------------

#: Dyadic fractions, so `k / n == fraction` is exact in binary floating point and
#: "equal to the limit is a glyph" is a statement about the rule, not about
#: rounding.
_DYADIC_FRACTIONS = (0.5, 0.75, 0.875, 1.0)


def _ring_of(component: NDArray[np.bool_], ring_px: int) -> NDArray[np.bool_]:
    """C-3 step 5, on the page: the component dilated by the element of side
    `2 x ring + 1`, minus the component. Off-page pixels are not in it."""
    return _dilate(component, ring_px) & ~component


def _ring_page(
    component: NDArray[np.bool_], ring: NDArray[np.bool_], paper_count: int, paper: int
) -> NDArray[np.uint8]:
    """A page where the component is black and exactly `paper_count` of its ring
    pixels (the first in raster order) are paper at exactly `paper`; every other
    pixel is one level darker than paper - not paper, not ink."""
    page = np.full(component.shape, paper - 1, dtype=np.uint8)
    page[component] = _BLACK
    ys, xs = np.nonzero(ring)
    page[ys[:paper_count], xs[:paper_count]] = paper
    return page


def _limit_count(fraction: float, ring_size: int) -> int:
    """The fewest paper pixels whose share of the ring is at least `fraction`."""
    return math.ceil(Fraction(fraction) * ring_size)


@pytest.mark.parametrize("fraction", _DYADIC_FRACTIONS)
@pytest.mark.parametrize("ring_px", [1, 2, 3])
def test_a_ring_exactly_at_the_paper_fraction_is_a_glyph_and_one_paper_pixel_fewer_is_not(
    ring_px: int, fraction: float, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-3 steps 4 and 5, across a band of both constants: with `k` the fewest
    paper pixels reaching `GLYPH_PAPER_RING_FRACTION` of the ring, `k` paper
    pixels (each at exactly `GLYPH_PAPER_GREY`) make the cut blob a glyph and
    `k - 1` do not. Everything else in the ring is one level under paper."""
    values = _glyph_constants(
        monkeypatch, dilation=2, GLYPH_RING_PX=ring_px, GLYPH_PAPER_RING_FRACTION=fraction
    )
    paper = int(values["GLYPH_PAPER_GREY"])
    blob = _box(_PAGE, (100, 50, 112, 64))
    ring = _ring_of(blob, ring_px)
    k = _limit_count(fraction, int(ring.sum()))
    mask = _box(_PAGE, (98, 48, 114, 58))
    regions = [_region(mask)]

    at_limit = _grown(regions, _PAGE, _ring_page(blob, ring, k, paper))
    under = _grown(regions, _PAGE, _ring_page(blob, ring, k - 1, paper))

    grown, today = _dilate(mask | blob, 2), _dilate(mask, 2)
    assert np.array_equal(at_limit, grown), (
        f"{k} of {int(ring.sum())} ring pixels paper (fraction {fraction}, ring {ring_px} px)"
        f" is a glyph: {_differs(at_limit, grown)}"
    )
    assert np.array_equal(under, today), (
        f"{k - 1} of {int(ring.sum())} ring pixels paper (fraction {fraction}, ring"
        f" {ring_px} px) is not a glyph: {_differs(under, today)}"
    )


def test_a_component_with_no_ring_on_the_page_is_not_a_glyph(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3 step 5: "an empty ring is not paper". A page that is all ink is one
    component of glyph size whose ring lies wholly off the page; it is not
    grown into, even under a fraction of 0.05."""
    small = (12, 10)
    _glyph_constants(monkeypatch, dilation=1, GLYPH_PAPER_RING_FRACTION=0.05)
    page = np.zeros((small[1], small[0]), dtype=np.uint8)
    mask = _box(small, (0, 0, 5, 4))

    result = _grown([_region(mask)], small, page)

    expected = _dilate(mask, 1)
    assert np.array_equal(result, expected), _differs(result, expected)


def _corner_ring_counts(blob: NDArray[np.bool_], ring_px: int) -> tuple[int, int]:
    """`(on the page, off the page)` ring pixel counts of a component, the
    second from the component dilated inside a frame padded by `ring_px`."""
    on_page = int(_ring_of(blob, ring_px).sum())
    padded = np.pad(blob, ring_px)
    whole = int((_dilate(padded, ring_px) & ~padded).sum())
    return on_page, whole - on_page


def test_off_page_ring_pixels_do_not_count_as_not_paper(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3 step 5: pixels off the page are not counted. A glyph in the page's
    top-left corner on white paper has an all-paper ring on the page, so under
    a fraction of 1.0 it is grown. Counting the off-page part as not paper (a
    zero-padded page, say) holds it back."""
    _glyph_constants(monkeypatch, dilation=2, GLYPH_RING_PX=3, GLYPH_PAPER_RING_FRACTION=1.0)
    page = _paper()
    corner: Rect = (0, 0, 10, 12)
    _ink(page, corner)
    mask = _box(_PAGE, (0, 0, 12, 7))

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask | _box(_PAGE, corner), 2)
    assert np.array_equal(result, expected), _differs(result, expected)


def test_off_page_ring_pixels_do_not_count_as_paper(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """C-3 step 5, the other side: the corner glyph's on-page ring is one paper
    pixel short of a 0.5 fraction, so it is not a glyph. Counting the off-page
    part as paper (a white-padded page, say) would lift it over the limit -
    the fixture asserts that it would."""
    values = _glyph_constants(
        monkeypatch, dilation=2, GLYPH_RING_PX=3, GLYPH_PAPER_RING_FRACTION=0.5
    )
    paper = int(values["GLYPH_PAPER_GREY"])
    blob = _box(_PAGE, (0, 0, 10, 12))
    ring = _ring_of(blob, 3)
    on_page, off_page = _corner_ring_counts(blob, 3)
    k = _limit_count(0.5, on_page)
    assert Fraction(k - 1 + off_page, on_page + off_page) >= Fraction(1, 2), (
        "the fixture does not discriminate: off-page-as-paper would not reach 0.5"
    )
    page = _ring_page(blob, ring, k - 1, paper)
    mask = _box(_PAGE, (0, 0, 12, 7))

    result = _grown([_region(mask)], _PAGE, page)

    expected = _dilate(mask, 2)
    assert np.array_equal(result, expected), _differs(result, expected)


# -- C-3: growth distributes over union ------------------------------------------


def _distributive_cases() -> dict[str, tuple[NDArray[np.uint8], Rect, Rect]]:
    """Pages and two region rects, each a way a mask-dependent design breaks
    `erase_mask(A + B) == erase_mask(A) | erase_mask(B)`."""
    cases: dict[str, tuple[NDArray[np.uint8], Rect, Rect]] = {}
    page = _paper()
    _ink(page, _BLOB)
    _ink(page, _UNTOUCHED)
    cases["two regions, two glyphs"] = (page, _TOP_60, (168, 58, 187, 66))
    page = _paper()
    _ink(page, _BLOB)
    cases["two regions cut one glyph from both ends"] = (page, (98, 48, 122, 56), (98, 74, 122, 82))
    page = _paper()
    _ink(page, _BLOB)
    cases["one region splits a glyph, the other is paper"] = (
        page,
        (98, 60, 122, 66),
        (150, 20, 170, 40),
    )
    page = _paper()
    _ink(page, _BLOB)
    cases["the second region lies over the first glyph's ring"] = (
        page,
        (100, 50, 120, 68),
        (96, 80, 124, 83),
    )
    return cases


@pytest.mark.parametrize("case", sorted(_distributive_cases()))
def test_growth_distributes_over_the_union_of_regions(
    case: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-3: whether a component is a glyph depends on the page alone, so
    `erase_mask(A + B, size, page) == erase_mask(A, ...) | erase_mask(B, ...)`.
    `_restore_excluded` relies on it. A design that subtracts the mask before
    labelling, or reads the ring against the mask, breaks one of these."""
    _glyph_constants(monkeypatch, dilation=2)
    page, rect_a, rect_b = _distributive_cases()[case]
    a, b = _rect_region(_PAGE, rect_a), _rect_region(_PAGE, rect_b)

    together = _grown([a, b], _PAGE, page)
    apart = _grown([a], _PAGE, page) | _grown([b], _PAGE, page)

    assert np.array_equal(together, apart), f"{case}: {_differs(together, apart)}"
    blob = _box(_PAGE, _BLOB)
    assert bool(together[blob].all()), f"{case}: the cut glyph is not wholly in the mask"


# -- AC-4: no page, today's mask -------------------------------------------------


def test_with_page_none_or_no_page_the_mask_is_todays_union_dilated(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**AC-4**: on AC-1's page, `page=None` and no `page` both give exactly
    the union of the masks dilated - the blob's lower part is not in it. The
    control: the same call with the page does add it, so the page is what the
    growth reads."""
    _glyph_constants(monkeypatch, dilation=2)
    page, regions, mask, blob = _ac1_world()

    with_none = _grown(regions, _PAGE, None)
    keyword: Callable[..., NDArray[np.bool_]] = erase_mask
    by_keyword = keyword(regions, _PAGE, page=None)
    without = erase_mask(regions, _PAGE)

    today = _dilate(mask, 2)
    assert np.array_equal(with_none, today), f"page=None: {_differs(with_none, today)}"
    assert np.array_equal(by_keyword, today), f"page=None by keyword: {_differs(by_keyword, today)}"
    assert np.array_equal(without, today), f"no page: {_differs(without, today)}"
    assert bool((blob & ~today).any()), "the fixture: today's mask leaves part of the blob"
    assert not np.array_equal(_grown(regions, _PAGE, page), today), (
        "the control: with the page, AC-1's blob must be added"
    )


# -- AC-7: a page of the wrong shape or dtype is refused --------------------------

_W, _H = _PAGE


@pytest.mark.parametrize("with_region", [False, True])
@pytest.mark.parametrize(
    ("name", "page", "needles"),
    [
        ("three channels", np.full((_H, _W, 3), 255, np.uint8), ("240x160",)),
        ("transposed", np.full((_W, _H), 255, np.uint8), ("240x160",)),
        ("another size", np.full((_H + 3, _W + 1), 255, np.uint8), ("240x160", "163", "241")),
        ("float", np.full((_H, _W), 255.0, np.float32), ("float32",)),
        ("boolean", np.ones((_H, _W), dtype=bool), ("bool",)),
        ("sixteen bit", np.full((_H, _W), 255, np.uint16), ("uint16",)),
    ],
)
def test_a_page_of_the_wrong_shape_or_dtype_is_refused_naming_it(
    name: str,
    page: NDArray[np.generic],
    needles: tuple[str, ...],
    with_region: bool,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**AC-7**, C-4: never resized, transposed, cropped or cast. The message
    names the expected `width x height` and the page's own size, or the
    dtype. With no regions as well, so a check that only runs per region
    cannot pass it."""
    _glyph_constants(monkeypatch, dilation=2)
    regions = [_rect_region(_PAGE, _TOP_60)] if with_region else []

    with pytest.raises(ValueError) as caught:
        _grown(regions, _PAGE, page)

    message = str(caught.value)
    absent = [needle for needle in needles if needle not in message]
    assert absent == [], f"{name}: the message {message!r} does not name {absent}"


@pytest.mark.parametrize(
    ("page", "needle"),
    [
        (np.full((_H + 3, _W + 1), 255, np.uint8), "241"),
        (np.full((_H, _W), 255.0, np.float32), "float32"),
    ],
)
def test_the_page_is_refused_before_any_region_mask_is_decoded(
    page: NDArray[np.generic], needle: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-4: the page is checked before any mask is decoded. The only region's
    mask is 10x10, which would raise its own error naming region 0; the error
    raised is the page's."""
    _glyph_constants(monkeypatch, dilation=2)
    wrong_mask = _region(np.zeros((10, 10), dtype=bool))

    with pytest.raises(ValueError) as caught:
        _grown([wrong_mask], _PAGE, page)

    assert needle in str(caught.value), f"{caught.value!s} is not the page's error"


def test_a_page_sized_uint8_page_is_accepted() -> None:
    """AC-7's control: a `(height, width)` `uint8` page raises nothing, with
    the shipped constants untouched."""
    page, regions, _mask, _blob = _ac1_world()

    result = _grown(regions, _PAGE, page)

    assert result.shape == (_H, _W)


# -- the shipped constants, untouched ------------------------------------------------


def test_with_the_shipped_constants_a_cut_10px_dot_on_white_paper_is_erased_whole() -> None:
    """C-6: every positive the probe names must be grown by the derived
    values, and the `!!` dots on p084 are 10x10 with a ring of 0.887. A black
    10x10 dot on white paper, its top 6 rows masked, is the easiest of them:
    any derivation C-6 accepts grows it whole. The constants are not touched."""
    page = _paper()
    dot: Rect = (100, 50, 110, 60)
    _ink(page, dot)
    mask = _box(_PAGE, (98, 48, 112, 56))

    result = _grown([_region(mask)], _PAGE, page)

    dot_mask = _box(_PAGE, dot)
    assert bool(result[dot_mask].all()), (
        f"{int((dot_mask & ~result).sum())} of 100 dot pixels are not erased with the"
        " shipped constants"
    )


# == MT-168: a long dash the erase mask covers at both ends is erased whole ======
#
# Synthetic pages as MT-152's, on a page tall enough for p082's stroke: 3 px wide
# and 173 px long, the shape C-7 measured (`293 710 3x173`). "The mask" of a
# region is its own stored mask, before dilation. "Covers an end" is the
# criteria's preamble and C-2: the union holds one of the component's own ink
# pixels in its first or last row (a box at least as tall as it is wide) or
# column (otherwise), with no tolerance.
#
# **The oracle is built here, never by the code under test** (C-10): every
# expected mask is a union of rectangles dilated once by `_dilate`. Where a
# criterion says "equals `erase_mask(regions, size)`" the two-argument call is
# compared, and beside it the independent `_dilate(union)`.
#
# **Every constant is set, never read** (C-1, C-10): `_dash_constants` sets the
# five glyph constants (the shipped values, spelled out), `MASK_DILATION_PX` and
# `DASH_MAX_WIDTH_PX` on the module with `monkeypatch`. `DASH_MAX_WIDTH_PX` is
# set with `raising=False`, so before GREEN adds it every test here runs to its
# own assertion - the stroke missing from the mask - rather than stopping at an
# `AttributeError`. Only `test_dash_max_width_px_is_exported_as_an_int` reads the
# shipped module, and only for the name and type.

#: The shipped glyph constants (MT-152 C-6), spelled out so that no test here
#: moves if a later story re-derives them: 173 > 71, so the stroke is never a
#: glyph, and the stroke's ring on white paper is all paper.
_DASH_GLYPHS: dict[str, float] = {
    "GLYPH_INK_GREY": 128,
    "GLYPH_MAX_SIDE_PX": 71,
    "GLYPH_RING_PX": 3,
    "GLYPH_PAPER_GREY": 225,
    "GLYPH_PAPER_RING_FRACTION": 0.84,
}

#: The vertical page, `(width, height)`; a horizontal page is its transpose.
_TALL: tuple[int, int] = (140, 240)

#: p082's stroke: 3 px wide, 173 long (rows 30..202), and the masks over its top
#: 20 px (rows 30..49) and its bottom 20 px (rows 183..202), each with 3 px of
#: paper round the stroke, as a real mask has.
_STROKE_TOP, _STROKE_BOTTOM, _STROKE_LEFT = 30, 203, 60
_END_PX = 20
#: A second stroke of the same shape that no mask touches.
_LONE_STROKE: Rect = (110, 30, 113, 203)


def _dash_constants(
    monkeypatch: pytest.MonkeyPatch, *, dash: int = 8, dilation: int = 2, **overrides: float
) -> dict[str, float]:
    """Set the glyph constants, `MASK_DILATION_PX` and `DASH_MAX_WIDTH_PX` on the
    module; return the values set. `raising=False` for the dash limit: before
    GREEN it does not exist, and the test goes on to its own assertion."""
    values = _glyph_constants(monkeypatch, dilation=dilation, **{**_DASH_GLYPHS, **overrides})
    monkeypatch.setattr(mask_module, "DASH_MAX_WIDTH_PX", dash, raising=False)
    return {**values, "DASH_MAX_WIDTH_PX": dash}


def _turn(rect: Rect, orientation: str) -> Rect:
    """A rect of the vertical geometry, transposed for a horizontal page."""
    x0, y0, x1, y1 = rect
    return rect if orientation == "tall" else (y0, x0, y1, x1)


def _size(orientation: str) -> tuple[int, int]:
    width, height = _TALL
    return _TALL if orientation == "tall" else (height, width)


@dataclasses.dataclass(frozen=True)
class _StrokeWorld:
    """One stroke on a page, with the rects of the masks over its two ends."""

    size: tuple[int, int]
    stroke: Rect
    top: Rect  # the first end: the top (tall) or the left (wide)
    bottom: Rect  # the last end
    lone: Rect  # a stroke of the same shape no mask touches

    def page(self, tone: int | None = None) -> NDArray[np.uint8]:
        """White paper, or all a tone of grey `tone`, with both strokes black."""
        page = _paper(self.size)
        if tone is not None:
            page[:, :] = tone
        _ink(page, self.stroke)
        _ink(page, self.lone)
        return page

    def mask(self, *rects: Rect) -> NDArray[np.bool_]:
        return _box(self.size, *rects)


def _stroke_world(
    orientation: str = "tall", *, width: int = 3, top_short: int = 0, bottom_short: int = 0
) -> _StrokeWorld:
    """The stroke `width` px wide and 173 px long, turned to `orientation`, and
    the end masks; `top_short` / `bottom_short` start (or stop) that mask that
    many rows inside the stroke's tip, so the tip row is not in it."""
    x0, x1 = _STROKE_LEFT, _STROKE_LEFT + width
    stroke: Rect = (x0, _STROKE_TOP, x1, _STROKE_BOTTOM)
    top_y0 = _STROKE_TOP + top_short if top_short else _STROKE_TOP - 3
    bottom_y1 = _STROKE_BOTTOM - bottom_short if bottom_short else _STROKE_BOTTOM + 3
    top: Rect = (x0 - 3, top_y0, x1 + 3, _STROKE_TOP + _END_PX)
    bottom: Rect = (x0 - 3, _STROKE_BOTTOM - _END_PX, x1 + 3, bottom_y1)
    return _StrokeWorld(
        size=_size(orientation),
        stroke=_turn(stroke, orientation),
        top=_turn(top, orientation),
        bottom=_turn(bottom, orientation),
        lone=_turn(_LONE_STROKE, orientation),
    )


def _two_regions(world: _StrokeWorld) -> list[RawRegion]:
    """AC-1's two regions: one over each end."""
    return [_region(world.mask(world.top)), _region(world.mask(world.bottom))]


def _ends_covered(component: NDArray[np.bool_], union: NDArray[np.bool_]) -> tuple[bool, bool]:
    """The preamble's "covers an end", for a fixture's Given: does `union` hold
    an ink pixel of the component's first line, and of its last."""
    ys, xs = np.nonzero(component)
    tall = (ys.max() - ys.min() + 1) >= (xs.max() - xs.min() + 1)
    lines, first, last = (ys, ys.min(), ys.max()) if tall else (xs, xs.min(), xs.max())
    held = union[ys, xs]
    return bool(held[lines == first].any()), bool(held[lines == last].any())


def _ring_fraction(
    component: NDArray[np.bool_], page: NDArray[np.uint8], ring_px: int, paper: int
) -> float:
    """MT-152 C-3 step 5's paper share of the component's ring, for a Given."""
    ring = _ring_of(component, ring_px)
    return float((page[ring] >= paper).sum()) / float(ring.sum())


# -- C-1: the name ------------------------------------------------------------------


def test_dash_max_width_px_is_exported_as_an_int() -> None:
    """**C-1**: `DASH_MAX_WIDTH_PX` is defined, in `__all__`, a plain `int` (not
    a bool) and not negative. Its value is not pinned here: every test sets it."""
    exported = set(mask_module.__all__)
    assert "DASH_MAX_WIDTH_PX" in exported and hasattr(mask_module, "DASH_MAX_WIDTH_PX"), (
        "mangatl.clean.mask does not define and export DASH_MAX_WIDTH_PX (MT-168 C-1);"
        f" __all__ is {sorted(exported)}"
    )
    value = getattr(mask_module, "DASH_MAX_WIDTH_PX")  # noqa: B009 - absent before GREEN
    assert isinstance(value, int) and not isinstance(value, bool), f"DASH_MAX_WIDTH_PX = {value!r}"
    assert value >= 0, f"DASH_MAX_WIDTH_PX = {value}"


# -- AC-1: a stroke covered at both ends is added whole ------------------------------


@pytest.mark.parametrize("dash", [3, 8, 23])
@pytest.mark.parametrize("radius", [0, 2, 3])
def test_a_long_thin_stroke_masked_at_both_ends_is_erased_whole_and_nothing_else_is_added(
    radius: int, dash: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-1**: a vertical stroke 3 px wide and 173 px long on white paper, two
    regions over its top 20 px and its bottom 20 px. The result is exactly the
    two masks united with the whole stroke, dilated: every stroke pixel is in it,
    and nothing else - not the second stroke on the page, which no mask touches.
    `DASH_MAX_WIDTH_PX` 3 is the stroke's own width: equal to the limit is thin."""
    _dash_constants(monkeypatch, dash=dash, dilation=radius)
    world = _stroke_world()
    union, stroke = world.mask(world.top, world.bottom), world.mask(world.stroke)
    assert _ends_covered(stroke, union) == (True, True), "the Given: both ends covered"

    result = _grown(_two_regions(world), world.size, world.page())

    expected = _dilate(union | stroke, radius)
    assert bool(result[stroke].all()), (
        f"{int((stroke & ~result).sum())} of {int(stroke.sum())} pixels of the 3x173 stroke are"
        f" not in the erase mask (DASH_MAX_WIDTH_PX {dash}, r={radius}); AC-1 erases a stroke"
        " covered at both ends whole"
    )
    assert np.array_equal(result, expected), (
        f"dash {dash}, r={radius}: {_differs(result, expected)}"
    )


@pytest.mark.parametrize("limit", [1, 3, 8])
def test_a_stroke_exactly_as_wide_as_the_dash_limit_is_added_and_one_pixel_wider_is_not(
    limit: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**C-2, thin**, across a band of `DASH_MAX_WIDTH_PX`: a stroke whose short
    side equals the limit is a dash (equal is thin); one pixel wider is not, and
    the result is then the two masks dilated, as today."""
    _dash_constants(monkeypatch, dash=limit)
    for width, is_dash in ((limit, True), (limit + 1, False)):
        world = _stroke_world(width=width)
        union, stroke = world.mask(world.top, world.bottom), world.mask(world.stroke)

        result = _grown(_two_regions(world), world.size, world.page())

        expected = _dilate(union | stroke, 2) if is_dash else _dilate(union, 2)
        assert np.array_equal(result, expected), (
            f"a stroke {width} px wide against DASH_MAX_WIDTH_PX {limit}"
            f" ({'a dash' if is_dash else 'not a dash'}): {_differs(result, expected)}"
        )


def test_a_dash_max_width_of_zero_switches_the_clause_off(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**C-1**: `DASH_MAX_WIDTH_PX = 0` switches the clause off - AC-1's page and
    masks give today's mask. AC-9's control and AC-8's "without" run rely on it.
    The control: the same call at 3 adds the stroke, so the limit is what decides."""
    world = _stroke_world()
    union, stroke = world.mask(world.top, world.bottom), world.mask(world.stroke)

    _dash_constants(monkeypatch, dash=0)
    off = _grown(_two_regions(world), world.size, world.page())
    _dash_constants(monkeypatch, dash=3)
    on = _grown(_two_regions(world), world.size, world.page())

    today = _dilate(union, 2)
    assert np.array_equal(off, today), f"DASH_MAX_WIDTH_PX 0: {_differs(off, today)}"
    expected = _dilate(union | stroke, 2)
    assert np.array_equal(on, expected), f"the control, at 3: {_differs(on, expected)}"


# -- AC-2: covered at one end only, nothing is added ---------------------------------


@pytest.mark.parametrize("orientation", ["tall", "wide"])
@pytest.mark.parametrize("end", ["first", "last"])
def test_a_long_thin_stroke_masked_at_one_end_only_is_left_as_today(
    end: str, orientation: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2**: the same stroke and only the region over one end; the result
    equals `erase_mask(regions, size)`. Turned horizontal, the one mask holds the
    stroke's first AND last ROW (asserted): only reading a wide box's lines as
    columns (C-2) keeps it from counting as both ends."""
    _dash_constants(monkeypatch, dash=8)
    world = _stroke_world(orientation)
    mask = world.mask(world.top if end == "first" else world.bottom)
    stroke = world.mask(world.stroke)
    assert sorted(_ends_covered(stroke, mask)) == [False, True], "the Given: one end covered"
    rows = np.nonzero(stroke)[0]
    held_rows = np.nonzero(stroke & mask)[0]
    holds_both_rows = {int(held_rows.min()), int(held_rows.max())} == {
        int(rows.min()),
        int(rows.max()),
    }
    assert holds_both_rows == (orientation == "wide"), "the Given: rows held by the one mask"
    regions = [_region(mask)]

    result = _grown(regions, world.size, world.page())

    today = erase_mask(regions, world.size)
    assert np.array_equal(result, today), (
        f"{end} end, {orientation}: {_differs(result, today)} against erase_mask(regions, size)"
    )
    assert np.array_equal(today, _dilate(mask, 2))


@pytest.mark.parametrize(("top_short", "bottom_short"), [(1, 0), (0, 1)])
def test_a_mask_one_row_short_of_the_tip_does_not_cover_that_end(
    top_short: int, bottom_short: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**C-2, no tolerance, on the raw union**: one mask stops one row short of
    the stroke's tip. The dilated mask would reach the tip; the raw union does
    not, so the stroke is not a dash and the result is the two masks dilated."""
    _dash_constants(monkeypatch, dash=8)
    world = _stroke_world(top_short=top_short, bottom_short=bottom_short)
    union, stroke = world.mask(world.top, world.bottom), world.mask(world.stroke)
    covered = _ends_covered(stroke, union)
    assert sorted(covered) == [False, True], f"the Given: exactly one end covered, got {covered}"
    assert _ends_covered(stroke, _dilate(union, 2)) == (True, True), (
        "the Given: the dilated union does reach the tip"
    )

    result = _grown(_two_regions(world), world.size, world.page())

    expected = _dilate(union, 2)
    assert np.array_equal(result, expected), _differs(result, expected)


@pytest.mark.parametrize("orientation", ["tall", "wide"])
def test_an_end_is_covered_only_by_the_strokes_own_ink_never_by_paper_inside_its_box(
    orientation: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**C-2, covered at both ends, on its own ink** (R-1): a stroke 2 px wide and
    173 long whose last 7 rows step 2 px sideways, so its box (4 x 173) is wider
    than its ink and the box's last row holds paper at x 60..61 beside the ink at
    x 62..63. The top mask covers the top on ink. The bottom mask holds the
    stroke's ink higher up (so it is touched) and the PAPER pixels of the box's
    last row, but none of that row's ink: the last end is not covered, nothing is
    added. The control: the same bottom mask widened over the step's ink covers
    the end, and the stroke is added whole - so the ring (white paper), the length
    and the thinness all pass, and only the end check keeps it out."""
    _dash_constants(monkeypatch, dash=8)
    size = _size(orientation)
    shaft: Rect = _turn((60, 30, 62, 196), orientation)
    step: Rect = _turn((62, 196, 64, 203), orientation)
    top: Rect = _turn((57, 27, 65, 50), orientation)
    on_paper: Rect = _turn((57, 183, 62, 206), orientation)  # x 57..61: no step ink
    on_ink: Rect = _turn((57, 183, 67, 206), orientation)  # the control: over the step
    page = _paper(size)
    _ink(page, shaft)
    _ink(page, step)
    stroke = _box(size, shaft, step)
    ys, xs = np.nonzero(stroke)
    last = (ys == ys.max()) if orientation == "tall" else (xs == xs.max())
    box_last = _blank(size)
    if orientation == "tall":
        box_last[ys.max(), xs.min() : xs.max() + 1] = True
    else:
        box_last[ys.min() : ys.max() + 1, xs.max()] = True
    assert int(last.sum()) == 2 and int((box_last & ~stroke).sum()) == 2, (
        "the Given: the box's last line holds 2 ink and 2 paper pixels"
    )

    for bottom, covers in ((on_paper, False), (on_ink, True)):
        union = _box(size, top, bottom)
        assert _ends_covered(stroke, union) == (True, covers), "the Given: which ends are on ink"
        assert bool((union & box_last & ~stroke).any()), (
            "the Given: the union holds paper in the box's last line"
        )
        assert bool((union & stroke & ~box_last).any()), "the Given: the stroke is touched"
        regions = [_region(_box(size, top)), _region(_box(size, bottom))]

        result = _grown(regions, size, page)

        expected = _dilate(union | stroke, 2) if covers else erase_mask(regions, size)
        assert np.array_equal(result, expected), (
            f"{orientation}, bottom mask {'over the step ink' if covers else 'on paper only'}:"
            f" {_differs(result, expected)}; C-2 counts an end covered only through the"
            " component's own ink in the box's last line, never a paper pixel inside its box"
        )
        if not covers:
            assert np.array_equal(expected, _dilate(union, 2))


def test_together_the_two_regions_add_the_stroke_and_apart_neither_does(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**C-3**'s counter-case (AC-1 with AC-2): `erase_mask(A + B)` contains
    `erase_mask(A) | erase_mask(B)` and is larger by the stroke - growth no
    longer distributes over union for a dash."""
    _dash_constants(monkeypatch, dash=8)
    world = _stroke_world()
    a, b = _two_regions(world)
    page = world.page()

    together = _grown([a, b], world.size, page)
    apart = _grown([a], world.size, page) | _grown([b], world.size, page)

    assert np.array_equal(
        apart, _dilate(world.mask(world.top), 2) | _dilate(world.mask(world.bottom), 2)
    ), "apart, each region alone adds nothing"
    assert not bool((apart & ~together).any()), "erase_mask(A + B) does not contain the parts"
    expected = _dilate(world.mask(world.top, world.bottom, world.stroke), 2)
    assert np.array_equal(together, expected), f"together: {_differs(together, expected)}"


# -- AC-3: a balloon outline covered at two ends is not added -------------------------

#: AC-3's outline on the tall page: 2 px thick, 100 wide and 150 tall.
_OUTLINE_BOX: Rect = (20, 40, 120, 190)


def _outline_shape(shape: str) -> tuple[NDArray[np.bool_], tuple[Rect, Rect], int]:
    """`(component, (first-end mask, last-end mask), the box's shorter side)` for
    AC-3's two shapes, each one component longer than `GLYPH_MAX_SIDE_PX` on
    both sides: the balloon outline, and a 1 px diagonal line 100x100."""
    if shape == "outline":
        x0, y0, x1, y1 = _OUTLINE_BOX
        component = _box(_TALL, _OUTLINE_BOX) & ~_box(_TALL, (x0 + 2, y0 + 2, x1 - 2, y1 - 2))
        return component, ((50, y0 - 3, 80, y0 + 10), (50, y1 - 10, 80, y1 + 3)), x1 - x0
    component = _blank(_TALL)
    for i in range(100):
        component[60 + i, 20 + i] = True
    return component, ((17, 57, 32, 72), (107, 147, 122, 162)), 100


@pytest.mark.parametrize("shape", ["outline", "diagonal"])
def test_a_balloon_outline_masked_at_both_ends_is_not_added(
    shape: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-3**: a component longer than `GLYPH_MAX_SIDE_PX` on both sides, on
    white paper, two regions covering its two ends. Its box's short side is far
    over `DASH_MAX_WIDTH_PX`, so the result equals `erase_mask(regions, size)`.
    A diagonal line is the same case: the box, not the stroke's thickness.

    The Given is checked first - both sides over the glyph limit, both ends
    covered, the ring all paper - so only the width rule can hold it back."""
    values = _dash_constants(monkeypatch, dash=8)
    component, (first, last), shorter = _outline_shape(shape)
    page = _paper(_TALL)
    page[component] = _BLACK
    union = _box(_TALL, first, last)
    assert shorter > values["GLYPH_MAX_SIDE_PX"], "the Given: over the glyph limit on both sides"
    assert _ends_covered(component, union) == (True, True), "the Given: both ends covered"
    share = _ring_fraction(
        component, page, int(values["GLYPH_RING_PX"]), int(values["GLYPH_PAPER_GREY"])
    )
    assert share >= values["GLYPH_PAPER_RING_FRACTION"], f"the Given: on paper, ring {share:.3f}"
    regions = [_rect_region(_TALL, first), _rect_region(_TALL, last)]

    result = _grown(regions, _TALL, page)

    today = erase_mask(regions, _TALL)
    added = int((result & ~today).sum())
    assert added == 0, f"{shape}: {added} pixels were added past erase_mask(regions, size)"
    assert np.array_equal(result, today), _differs(result, today)
    assert np.array_equal(today, _dilate(union, 2))


@pytest.mark.parametrize("shape", ["outline", "diagonal"])
@pytest.mark.parametrize("raised_by", [0, 1, 900])
def test_the_same_outline_is_added_once_the_dash_limit_is_raised_to_its_shorter_side(
    shape: str, raised_by: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-3's control**: the same page and masks with `DASH_MAX_WIDTH_PX`
    raised to the shape's shorter side (equal is thin), or above, DOES add it
    whole - so the width rule is what held it back above. C-1: the limit may be
    set above `GLYPH_MAX_SIDE_PX`."""
    component, (first, last), shorter = _outline_shape(shape)
    _dash_constants(monkeypatch, dash=shorter + raised_by)
    page = _paper(_TALL)
    page[component] = _BLACK
    regions = [_rect_region(_TALL, first), _rect_region(_TALL, last)]

    result = _grown(regions, _TALL, page)

    expected = _dilate(_box(_TALL, first, last) | component, 2)
    assert bool(result[component].all()), (
        f"{shape}: {int((component & ~result).sum())} of {int(component.sum())} pixels are not"
        f" added with DASH_MAX_WIDTH_PX {shorter + raised_by} (shorter side {shorter})"
    )
    assert np.array_equal(result, expected), _differs(result, expected)


# -- AC-4: the stroke inside screentone is not added ----------------------------------


@pytest.mark.parametrize("fraction", [0.05, 0.5, 0.84, 1.0])
@pytest.mark.parametrize("ring_px", [1, 2, 3])
@pytest.mark.parametrize("shade", ["darkest", "middle", "lightest"])
def test_a_long_thin_stroke_inside_screentone_masked_at_both_ends_is_not_added(
    shade: str, ring_px: int, fraction: float, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-4**: AC-1's stroke and masks, the page a tone whose grey runs from
    one level above the ink limit to one under the paper limit. The ring holds
    no paper, under every fraction, so the result equals
    `erase_mask(regions, size)`. The Given (ring under the limit) first."""
    values = _dash_constants(
        monkeypatch, dash=8, GLYPH_RING_PX=ring_px, GLYPH_PAPER_RING_FRACTION=fraction
    )
    ink, paper = int(values["GLYPH_INK_GREY"]), int(values["GLYPH_PAPER_GREY"])
    tone = {"darkest": ink + 1, "middle": (ink + paper) // 2, "lightest": paper - 1}[shade]
    world = _stroke_world()
    page = world.page(tone)
    share = _ring_fraction(world.mask(world.stroke), page, ring_px, paper)
    assert share < fraction, f"the Given: ring paper share {share} is not under {fraction}"
    regions = _two_regions(world)

    result = _grown(regions, world.size, page)

    today = erase_mask(regions, world.size)
    assert np.array_equal(result, today), (
        f"tone {tone}, ring {ring_px} px, fraction {fraction}: {_differs(result, today)}"
        " against erase_mask(regions, size)"
    )


@pytest.mark.parametrize("fraction", [0.05, 0.5, 0.84, 1.0])
@pytest.mark.parametrize("ring_px", [1, 2, 3])
def test_the_same_stroke_and_masks_on_white_paper_is_added_whole(
    ring_px: int, fraction: float, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-4's control** (AC-1): the same stroke and masks with the tone gone
    is added whole, under every setting the test above runs - so the ring is
    what held it back there."""
    _dash_constants(monkeypatch, dash=8, GLYPH_RING_PX=ring_px, GLYPH_PAPER_RING_FRACTION=fraction)
    world = _stroke_world()

    result = _grown(_two_regions(world), world.size, world.page())

    expected = _dilate(world.mask(world.top, world.bottom, world.stroke), 2)
    assert np.array_equal(result, expected), _differs(result, expected)


@pytest.mark.parametrize("fraction", [0.5, 0.875])
@pytest.mark.parametrize("ring_px", [1, 3])
def test_a_dash_ring_exactly_at_the_paper_fraction_is_on_paper_and_one_pixel_fewer_is_not(
    ring_px: int, fraction: float, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**C-2, on paper**: exactly MT-152's ring. With `k` the fewest paper
    pixels reaching `GLYPH_PAPER_RING_FRACTION` (dyadic, so the share is exact),
    `k` paper ring pixels make the stroke a dash and `k - 1` do not. Everything
    else on the page is one level under paper."""
    values = _dash_constants(
        monkeypatch, dash=8, GLYPH_RING_PX=ring_px, GLYPH_PAPER_RING_FRACTION=fraction
    )
    paper = int(values["GLYPH_PAPER_GREY"])
    world = _stroke_world()
    stroke = world.mask(world.stroke)
    ring = _ring_of(stroke, ring_px)
    k = _limit_count(fraction, int(ring.sum()))
    union = world.mask(world.top, world.bottom)

    at_limit = _grown(_two_regions(world), world.size, _ring_page(stroke, ring, k, paper))
    under = _grown(_two_regions(world), world.size, _ring_page(stroke, ring, k - 1, paper))

    grown, today = _dilate(union | stroke, 2), _dilate(union, 2)
    assert np.array_equal(at_limit, grown), (
        f"{k} of {int(ring.sum())} ring pixels paper is on paper: {_differs(at_limit, grown)}"
    )
    assert np.array_equal(under, today), (
        f"{k - 1} of {int(ring.sum())} ring pixels paper is not: {_differs(under, today)}"
    )


# -- AC-5: the short side is whichever side is shorter -------------------------------


@pytest.mark.parametrize("radius", [0, 2, 3])
def test_a_horizontal_stroke_masked_at_its_left_and_right_ends_is_erased_whole(
    radius: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-5**: AC-1's stroke turned to run horizontally (173 wide, 3 tall),
    masks over its left and right 20 px: added whole, exactly as AC-1."""
    _dash_constants(monkeypatch, dash=8, dilation=radius)
    world = _stroke_world("wide")
    union, stroke = world.mask(world.top, world.bottom), world.mask(world.stroke)
    assert stroke.shape == (140, 240), "the Given: a wide page"
    assert _ends_covered(stroke, union) == (True, True), "the Given: both ends covered"

    result = _grown(_two_regions(world), world.size, world.page())

    expected = _dilate(union | stroke, radius)
    assert bool(result[stroke].all()), (
        f"{int((stroke & ~result).sum())} of {int(stroke.sum())} pixels of the 173x3 stroke are"
        " not in the erase mask; AC-5: the short side is whichever side is shorter"
    )
    assert np.array_equal(result, expected), _differs(result, expected)


# -- AC-11: one region holding both ends --------------------------------------------


@pytest.mark.parametrize("orientation", ["tall", "wide"])
def test_one_region_whose_mask_holds_both_ends_and_not_the_middle_adds_the_stroke_whole(
    orientation: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-11**: a single region whose mask covers the top 20 px and the bottom
    20 px and none of the middle: added whole, as in AC-1. Ends are judged on
    the union of the masks, not region by region (p061, p083, p106's shape)."""
    _dash_constants(monkeypatch, dash=8)
    world = _stroke_world(orientation)
    mask, stroke = world.mask(world.top, world.bottom), world.mask(world.stroke)
    assert bool((stroke & ~mask).any()), "the Given: the middle is not in the mask"

    result = _grown([_region(mask)], world.size, world.page())

    expected = _dilate(mask | stroke, 2)
    assert np.array_equal(result, expected), f"{orientation}: {_differs(result, expected)}"


# -- AC-6: no page, today's mask; at or under the glyph limit, MT-152's rule --------


def test_with_page_none_or_no_page_a_stroke_masked_at_both_ends_is_not_added(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**AC-6**: on AC-1's page and masks, `page=None`, `page=None` by keyword
    and no `page` all give exactly the union dilated. The control: the same
    call with the page adds the stroke, so the page is what the clause reads."""
    _dash_constants(monkeypatch, dash=8)
    world = _stroke_world()
    regions = _two_regions(world)
    union = world.mask(world.top, world.bottom)

    with_none = _grown(regions, world.size, None)
    keyword: Callable[..., NDArray[np.bool_]] = erase_mask
    by_keyword = keyword(regions, world.size, page=None)
    without = erase_mask(regions, world.size)

    today = _dilate(union, 2)
    assert np.array_equal(with_none, today), f"page=None: {_differs(with_none, today)}"
    assert np.array_equal(by_keyword, today), f"page=None by keyword: {_differs(by_keyword, today)}"
    assert np.array_equal(without, today), f"no page: {_differs(without, today)}"
    with_page = _grown(regions, world.size, world.page())
    expected = _dilate(union | world.mask(world.stroke), 2)
    assert np.array_equal(with_page, expected), (
        f"the control, with the page: {_differs(with_page, expected)}"
    )


@pytest.mark.parametrize("dash", [0, 8, 1000])
def test_a_component_at_or_under_the_glyph_limit_is_treated_as_mt152_says_whatever_the_dash_limit(
    dash: int, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-6**: a 3 px stroke exactly `GLYPH_MAX_SIDE_PX` (71) long is never a
    dash's business. On paper, touched at one end, it is a glyph and is added
    whole; inside a tone patch, covered at both ends, it is neither and is not
    added - under every `DASH_MAX_WIDTH_PX`, including one far above it."""
    values = _dash_constants(monkeypatch, dash=dash)
    limit = int(values["GLYPH_MAX_SIDE_PX"])
    tone = (int(values["GLYPH_INK_GREY"]) + int(values["GLYPH_PAPER_GREY"])) // 2
    page = _paper(_TALL)
    on_paper: Rect = (20, 20, 23, 20 + limit)
    in_tone: Rect = (90, 100, 93, 100 + limit)
    _ink(page, (70, 80, 130, 200), tone)
    _ink(page, on_paper)
    _ink(page, in_tone)
    one_end: Rect = (17, 17, 26, 30)
    both_ends: tuple[Rect, Rect] = ((87, 97, 96, 110), (87, 90 + limit, 96, 103 + limit))
    assert _ends_covered(_box(_TALL, in_tone), _box(_TALL, *both_ends)) == (True, True)
    regions = [_rect_region(_TALL, one_end), *(_rect_region(_TALL, r) for r in both_ends)]
    union = _box(_TALL, one_end, *both_ends)

    result = _grown(regions, _TALL, page)

    expected = _dilate(union | _box(_TALL, on_paper), 2)
    assert np.array_equal(result, expected), (
        f"DASH_MAX_WIDTH_PX {dash}: {_differs(result, expected)}"
    )


def test_a_thin_stroke_one_pixel_over_the_glyph_limit_is_added_only_when_both_ends_are_covered(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**C-2, long**, at the boundary MT-152 left: a 3 px stroke
    `GLYPH_MAX_SIDE_PX + 1` long on paper is not a glyph, so touched at one end
    it is not added (MT-152, unchanged), and covered at both ends it is a dash."""
    values = _dash_constants(monkeypatch, dash=8)
    length = int(values["GLYPH_MAX_SIDE_PX"]) + 1
    page = _paper(_TALL)
    stroke: Rect = (60, 30, 63, 30 + length)
    _ink(page, stroke)
    first: Rect = (57, 27, 66, 40)
    last: Rect = (57, 20 + length, 66, 33 + length)

    one = _grown([_rect_region(_TALL, first)], _TALL, page)
    both = _grown([_rect_region(_TALL, first), _rect_region(_TALL, last)], _TALL, page)

    one_expected = _dilate(_box(_TALL, first), 2)
    assert np.array_equal(one, one_expected), f"one end: {_differs(one, one_expected)}"
    expected = _dilate(_box(_TALL, first, last, stroke), 2)
    assert np.array_equal(both, expected), (
        f"both ends, {length} px long: {_differs(both, expected)}"
    )


# == MT-188: a glyph the shipped mask cuts, on a balloon's flat paper, is taken whole
#
# The pages are C-5's, built in `_own_glyph_world` (shared with
# `test_clean_inpaint.py` and `test_bake.py`): a 400 x 400 balloon on paper
# with a column of glyph blocks, and per criterion the ruby, the two halves, an
# outline through the mask, a blob of art, a large shape, tone, and a ruby the
# mask's dilation alone cuts. "As shipped" is the same call with
# `OWN_GLYPH_MAX_SPREAD = -1` (C-1, C-4), and that is an oracle only because
# `test_with_the_rule_off_the_mask_is_the_hand_built_shipped_mask_on_every_page`
# pins -1 against a mask built here by hand, never by production.
#
# **The constants.** Every test here runs at the SHIPPED `GLYPH_*` values and
# `MASK_DILATION_PX` - C-5's fixtures were measured against them (the ruby's ring
# fractions 0.810, 0.836, 0.836 under 0.84) - and never calls
# `_glyph_constants`. The rule's three constants are read at their shipped values
# (C-3: 4, 8, 225) unless a test sets the off switch.
#
# **Two switches, on purpose.** `_own_glyph_rule_off` is strict: it asserts the
# constant exists before setting it, so AC-6's "off is as shipped" tests and C-11's
# rule-off test cannot pass by setting a name production never reads. The shipped
# control inside each AC test uses `_as_shipped`, which sets it with
# `raising=False`: before GREEN that is the shipped code itself, so each AC test
# reaches its own assertion in RED instead of stopping at the missing name.


def _own_glyph_rule_off(monkeypatch: pytest.MonkeyPatch) -> None:
    """MT-188 C-1's off switch, `OWN_GLYPH_MAX_SPREAD = -1`, on a constant that
    must exist: a switch set on a name production never reads switches nothing."""
    assert hasattr(mask_module, "OWN_GLYPH_MAX_SPREAD"), (
        "mangatl.clean.mask.OWN_GLYPH_MAX_SPREAD does not exist: MT-188 C-1's off switch"
        " (-1 switches the rule off) is missing"
    )
    monkeypatch.setattr(mask_module, "OWN_GLYPH_MAX_SPREAD", -1)


def _as_shipped(world: own.World) -> NDArray[np.bool_]:
    """The erase mask with the rule switched off: `OWN_GLYPH_MAX_SPREAD = -1`,
    set for this one call (`raising=False`, so before GREEN it is the shipped
    code itself)."""
    with pytest.MonkeyPatch.context() as patch:
        patch.setattr(mask_module, "OWN_GLYPH_MAX_SPREAD", -1, raising=False)
        return _grown([own.region(world)], own.SIZE, world.grey)


def _with_rule(world: own.World) -> NDArray[np.bool_]:
    """The erase mask at the shipped constants: the rule on."""
    return _grown([own.region(world)], own.SIZE, world.grey)


def _assert_taken_whole(world: own.World, what: str) -> None:
    """The shipped control first, on the same page - the mask cuts `world.cut`
    and is the hand-built shipped mask - then the rule: exactly `ruled`."""
    shipped = _as_shipped(world)
    assert np.array_equal(shipped, world.shipped), (
        f"the control, as shipped: {own.differs(shipped, world.shipped)}"
    )
    inside = int((world.cut & shipped).sum())
    assert 0 < inside < int(world.cut.sum()), (
        f"the control: the shipped mask holds {inside} of the {int(world.cut.sum())} px of"
        f" {what}, so it does not cut it"
    )

    result = _with_rule(world)

    assert np.array_equal(result, world.ruled), (
        f"{what}, cut by the shipped mask on flat paper, is not taken whole and alone"
        f" ({int((world.cut & ~result).sum())} of its {int(world.cut.sum())} px are"
        f" outside the erase mask): {own.differs(result, world.ruled)}"
    )


def _assert_held_back(world: own.World, why: str) -> None:
    """The rule on leaves the mask exactly as shipped: the hand-built mask and
    the off switch's alike."""
    result = _with_rule(world)

    assert np.array_equal(result, world.shipped), f"{why}: {own.differs(result, world.shipped)}"
    shipped = _as_shipped(world)
    assert np.array_equal(result, shipped), f"{why}, against -1: {own.differs(result, shipped)}"


# -- C-1, C-3, AC-6: the names ----------------------------------------------------


def test_the_three_own_glyph_constants_are_exported_ints_at_their_planned_values() -> None:
    """**C-1, C-3**: `OWN_GLYPH_RING_PX = 4`, `OWN_GLYPH_MAX_SPREAD = 8` and
    `OWN_GLYPH_PAPER_GREY = 225` are defined, ints, and in `__all__`."""
    planned = {"OWN_GLYPH_RING_PX": 4, "OWN_GLYPH_MAX_SPREAD": 8, "OWN_GLYPH_PAPER_GREY": 225}
    exported = set(mask_module.__all__)
    found = {name: getattr(mask_module, name, None) for name in planned}

    missing = [name for name in planned if name not in exported or found[name] is None]
    assert missing == [], f"mangatl.clean.mask does not define and export {missing}"
    for name, value in found.items():
        assert isinstance(value, int) and not isinstance(value, bool), f"{name} = {value!r}"
    assert found == planned


# -- AC-1, AC-2, AC-10: a glyph the shipped mask cuts on paper is taken whole --------


def test_a_ruby_the_mask_cuts_beside_a_column_on_paper_is_taken_whole() -> None:
    """**AC-1**: each ruby block fails MT-152's ring as shipped and is cut 4
    columns in; with the rule the mask is `(mask | ruby)` dilated, exactly."""
    _assert_taken_whole(own.ac1(), "the ruby")


def test_a_last_glyph_in_two_halves_the_mask_cuts_is_taken_whole() -> None:
    """**AC-2**: each half keeps the other out of MT-152's growth; with the rule
    the mask is `(mask | both halves)` dilated, exactly."""
    _assert_taken_whole(own.ac2(), "the last glyph's two halves")


def test_a_ruby_only_the_masks_dilation_cuts_is_taken_whole() -> None:
    """**AC-10**: no raw mask pixel touches the ruby (column 196 is paper) and
    the dilation cuts each block; with the rule the mask is `(mask | ruby)`
    dilated. A rule that reads candidates from the raw union passes AC-1 and
    fails here (C-5)."""
    world = own.ac10()
    assert not bool((world.union & world.cut).any()), "the fixture: the raw mask touches the ruby"
    assert int((world.shipped & world.cut).sum()) == 48, "the fixture: the dilation cuts 48 px"

    _assert_taken_whole(world, "the ruby the dilation cuts")


def test_the_same_ruby_with_an_outline_moved_clear_of_the_ring_is_taken_whole() -> None:
    """**AC-3's control**: the line of AC-3 moved down, clear of every ring the
    rule reads. The ruby is taken, so on AC-3's page it is the line that holds
    the rule back."""
    _assert_taken_whole(own.ac3_clear(), "the ruby")


# -- AC-3, AC-4, AC-5, AC-10: what the rule must leave as shipped ------------------


def test_an_outline_through_the_mask_holds_the_rule_back() -> None:
    """**AC-3**: a 3 px line drawn through the region's mask lies in the mask
    component and in its ring. The mask is exactly as shipped."""
    _assert_held_back(own.ac3(), "an outline through the mask")


def test_a_blob_of_art_in_the_ring_that_no_mask_touches_is_never_erased() -> None:
    """**AC-4 (a)**: a 10 x 12 blob 3 px beyond the shipped mask, inside the
    rule's 4 px ring, touched by no mask, raw or dilated. Not one of its pixels
    is in the erase mask, and (C-9) the mask is exactly as shipped."""
    world = own.ac4a()
    result = _with_rule(world)

    erased = int((result & world.control).sum())
    assert erased == 0, f"{erased} of the art blob's {int(world.control.sum())} px are erased"
    _assert_held_back(world, "an untouched blob of art in the ring")


def test_a_shape_larger_than_a_glyph_that_the_mask_touches_holds_the_rule_back() -> None:
    """**AC-4 (b)**: a 4 px line over 71 px on both sides, touched by the mask,
    is never a candidate and stays in the ring. The mask is exactly as shipped."""
    world = own.ac4b()
    _ys, xs = np.nonzero(world.control)
    assert int(xs.max() - xs.min()) + 1 > 71, "the fixture: the shape is glyph-sized"

    _assert_held_back(world, "a large shape the mask touches")


def test_a_column_and_ruby_on_screentone_hold_the_rule_back() -> None:
    """**AC-5**: the same blocks on a screentone patch. The 33 single dots the
    shipped mask holds and MT-152 did not grow are candidates, and every ring
    is tone: the mask is exactly as shipped."""
    _assert_held_back(own.ac5(), "screentone")


def test_a_ruby_the_shipped_mask_does_not_reach_is_never_taken() -> None:
    """**AC-10's second control**: the ruby at x 200..207, one paper column
    beyond the dilation (x 198), inside the component's 4 px ring. No ruby
    pixel is in the erase mask, which is exactly as shipped: the rule takes a
    glyph the shipped mask cuts, never one it does not reach."""
    world = own.ac10_unreached()
    assert int((world.shipped & world.control).sum()) == 0, "the fixture: the dilation reaches it"

    result = _with_rule(world)

    erased = int((result & world.control).sum())
    assert erased == 0, f"{erased} of the unreached ruby's {int(world.control.sum())} px are erased"
    _assert_held_back(world, "a ruby the shipped mask does not reach")


# -- AC-6: off is as shipped, and no page is today's mask --------------------------


@pytest.mark.parametrize("name", sorted(own.WORLDS))
def test_with_the_rule_off_the_mask_is_the_hand_built_shipped_mask_on_every_page(
    name: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-6**: with `OWN_GLYPH_MAX_SPREAD = -1` the erase mask is the
    shipped mask, built here by hand (`dilate(union | MT-152's growth)`), on
    every page of these criteria."""
    world = own.WORLDS[name]()
    _own_glyph_rule_off(monkeypatch)

    result = _grown([own.region(world)], own.SIZE, world.grey)

    assert np.array_equal(result, world.shipped), own.differs(result, world.shipped)


@pytest.mark.parametrize("name", sorted(own.WORLDS))
def test_with_no_page_the_mask_is_the_raw_mask_dilated_whatever_the_rule(name: str) -> None:
    """**AC-6**: `erase_mask(regions, size)` with no page is today's - the
    raw mask dilated - with the rule at its shipped values."""
    world = own.WORLDS[name]()

    result = erase_mask([own.region(world)], own.SIZE)

    expected = own.dilate(world.union)
    assert np.array_equal(result, expected), own.differs(result, expected)


# -- Diff review round 1 (R-2..R-4): the paper-flat limits, a shipped component
# already on flat paper, and a ring beside a second mask component -----------


@pytest.mark.parametrize("over", [0, 1], ids=["spread-at-limit", "spread-one-over"])
def test_paper_whose_spread_is_at_the_limit_takes_the_ruby_and_one_level_more_does_not(
    over: int,
) -> None:
    """**R-2, C-2 step 3**: AC-1's page with the paper redrawn as a checkerboard
    of 255 and `255 - spread`. At `OWN_GLYPH_MAX_SPREAD` (8) exactly the ruby
    is taken whole; at one level more the mask is exactly as shipped."""
    spread = mask_module.OWN_GLYPH_MAX_SPREAD + over
    world = own.repapered(own.ac1(), own.PAPER - spread, own.PAPER)
    if over == 0:
        _assert_taken_whole(world, f"the ruby on paper of spread {spread}")
    else:
        _assert_held_back(world, f"paper of spread {spread}, over the limit")


@pytest.mark.parametrize("under", [0, 1], ids=["grey-at-limit", "grey-one-under"])
def test_flat_paper_at_the_paper_grey_takes_the_ruby_and_one_level_darker_does_not(
    under: int,
) -> None:
    """**R-2, C-2 step 3**: AC-1's page with the paper redrawn flat. At
    `OWN_GLYPH_PAPER_GREY` (225) exactly the ruby is taken whole; one level
    darker the mask is exactly as shipped."""
    grey = mask_module.OWN_GLYPH_PAPER_GREY - under
    world = own.repapered(own.ac1(), grey, grey)
    if under == 0:
        _assert_taken_whole(world, f"the ruby on flat paper at {grey}")
    else:
        _assert_held_back(world, f"flat paper at {grey}, under the paper grey")


def test_a_dot_inside_the_dilation_band_of_a_mask_already_on_flat_paper_adds_nothing() -> None:
    """**R-3, C-2 step 4**: on plain paper, a 2 x 2 dot at x 201..202 that only
    the mask's dilation holds. Its tentative component stands on flat paper,
    but so does the shipped component inside it, so the rule takes nothing: the
    mask is exactly as shipped."""
    world = own.dot_in_band()
    assert not bool((world.union & world.control).any()), "the fixture: the raw mask holds the dot"
    assert bool((world.control <= world.shipped).all()), "the fixture: the dilation misses the dot"
    grown = own.dilate(world.union | world.control) & ~world.shipped
    assert int(grown.sum()) > 0, "the fixture: taking the dot would not grow the mask"

    _assert_held_back(world, "a dot on a shipped component already on flat paper")


def test_a_ruby_is_taken_whole_beside_a_second_masked_column_whose_ink_is_in_its_ring() -> None:
    """**R-4, C-2 step 3**: AC-1's page plus a second 26 x 26 glyph block under
    its own mask, whose ink at x 210 lies in the 4 px ring of AC-1's tentative
    component. The ring excludes every pixel of the mask, not only the
    component's own, so that ink is not read as ring and the ruby is taken whole."""
    world = own.ac1_second_column()
    tentative = own.dilate(own.rects(own.AC1_MASK, *own.COLUMN, *own.RUBY))
    in_ring = own.dilate(tentative, 4) & ~tentative & world.control
    assert int(in_ring.sum()) > 0, "the fixture: no ink of the second block is in the ring"
    assert not bool((tentative & own.dilate(own.rects(own.SECOND_MASK))).any()), (
        "the fixture: the second mask joins AC-1's component"
    )

    _assert_taken_whole(world, "the ruby beside a second masked column")


# -- Diff review round 2 (R-5, R-6): a flat shipped component beside a non-flat
# one, and the ring's radius -------------------------------------------------------


def _shipped_ring_min(world: own.World, component: NDArray[np.bool_]) -> int:
    """The darkest pixel of a shipped component's 4 px ring, outside the shipped mask."""
    ring = own.dilate(component, 4) & ~world.shipped
    return int(world.grey[ring].min())


def test_a_ruby_is_taken_whole_when_its_component_joins_a_second_mask_already_on_flat_paper() -> (
    None
):
    """**R-5, C-2 step 4**: AC-1's page plus a dot at x 168..169 in the mask's
    dilation band and a second mask at x 150..163 on plain paper. Taking the dot
    joins the two shipped components into one enlarged component; the second is
    already flat but AC-1's is not, and *some* shipped component not flat is
    enough: the mask is exactly `dilate(union | dot | ruby)`."""
    world = own.ac1_joined_flat_mask()
    count, shipped_labels = cv2.connectedComponents(world.shipped.astype(np.uint8), connectivity=8)
    assert count - 1 == 2, f"the fixture: the shipped mask has {count - 1} components, not 2"
    ac1_part = shipped_labels == shipped_labels[80, 170]
    flat_part = shipped_labels == shipped_labels[136, 150]
    assert not bool((ac1_part & flat_part).any()), "the fixture: one shipped component, not two"
    _, tentative_labels = cv2.connectedComponents(world.ruled.astype(np.uint8), connectivity=8)
    joined = tentative_labels == tentative_labels[80, 170]
    assert bool((ac1_part <= joined).all() and (flat_part <= joined).all()), (
        "the fixture: the dot's growth does not join the two shipped components"
    )
    assert _shipped_ring_min(world, flat_part) == own.PAPER, (
        "the fixture: the second shipped component is not on flat paper"
    )
    assert _shipped_ring_min(world, ac1_part) <= own.INK_GREY, (
        "the fixture: AC-1's shipped component is already flat"
    )

    _assert_taken_whole(world, "the ruby and dot joined to a second mask on flat paper")


def test_ink_five_pixels_from_the_enlarged_component_is_outside_its_4px_ring() -> None:
    """**R-6, C-2 step 3, C-3**: AC-1's page plus a 4 x 4 ink block five pixels
    from the enlarged component - outside its `OWN_GLYPH_RING_PX` (4) ring,
    inside a 5 px one. The ring reads 4 px and no more, so the ruby is taken
    whole."""
    world = own.ac1_block_past_the_ring()
    assert mask_module.OWN_GLYPH_RING_PX == 4
    tentative = own.dilate(own.rects(own.AC1_MASK, *own.COLUMN, *own.RUBY))
    assert not bool((own.dilate(tentative, 4) & world.control).any()), (
        "the fixture: the block is inside the 4 px ring"
    )
    assert bool((own.dilate(tentative, 5) & world.control).any()), (
        "the fixture: the block is outside a 5 px ring"
    )

    _assert_taken_whole(world, "the ruby with ink five pixels from its component")


# -- Diff review round 3 (R-7): each component's verdict is its own -----------------


def test_a_component_off_flat_paper_keeps_the_shipped_mask_when_another_on_the_page_is_taken() -> (
    None
):
    """**R-7, C-2 steps 4 and 5**: AC-1's page plus, outside the balloon, a
    second mask whose dilation cuts a 6 x 6 dot, with an untouched blob of art
    in that component's 4 px ring. AC-1's component is taken (the ruby); the
    second is not on flat paper, so its part of the mask stays exactly as
    shipped and the dot stays cut: the mask is exactly `dilate(union | ruby)`."""
    world = own.ac1_apart_component_on_art()
    dot, blob = own.rects(own.APART_DOT), own.rects(own.APART_BLOB)
    assert int((dot & world.shipped).sum()) == 6, (
        f"the fixture: the shipped mask holds {int((dot & world.shipped).sum())} of the dot's"
        " 36 px, not its first column"
    )
    assert not bool((blob & own.dilate(world.shipped, 4)).any()), (
        "the fixture: the shipped mask's own ring reaches the blob, not only the dot's growth"
    )
    assert not bool((blob & world.shipped).any()), "the fixture: the shipped mask touches the blob"
    second = own.dilate(own.rects(own.APART_MASK) | dot)
    assert bool((blob & own.dilate(second, 4) & ~second).any()), (
        "the fixture: the blob is not in the second component's 4 px ring"
    )
    assert not bool((second & own.dilate(own.rects(own.AC1_MASK, *own.COLUMN, *own.RUBY))).any()), (
        "the fixture: the second component joins AC-1's"
    )
    assert bool((dot & ~world.ruled).any()), "the fixture: `ruled` takes the dot whole"

    _assert_taken_whole(world, "the ruby, beside a second component standing on art")
