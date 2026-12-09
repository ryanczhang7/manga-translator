"""The erase mask: the only pixels cleaning may touch (MT-019 C-3, AC-1, AC-5).

The union of every region's own mask (`RawRegion.mask`, MT-007's 1-bit,
page-sized PNG - the detector's `seg` intersected with its accepted boxes, MT-002
E6), dilated once by an elliptical kernel of radius `MASK_DILATION_PX`. The array
is page-sized from the start, so `cv2.dilate` has no pixel outside the page to
set: that *is* "clipped to the page".

**Grown over the glyphs it cuts** (MT-152 C-3). Given the source page as grey
(`source_grey`), every 8-connected component of ink (`<= GLYPH_INK_GREY`) that
the raw union touches is added whole before the dilation, when it is glyph-sized
(bounding box at most `GLYPH_MAX_SIDE_PX` on both sides) and stands on paper (at
least `GLYPH_PAPER_RING_FRACTION` of the ring `GLYPH_RING_PX` around it is
`>= GLYPH_PAPER_GREY`; off-page pixels are not counted, an empty ring is not
paper). The constants are for a 1414 px wide scan and are not scaled to other
widths.

**And over the dashes it covers at both ends** (MT-168 C-2). A touched component
longer than `GLYPH_MAX_SIDE_PX` on either side is added whole when its box's
shorter side is at most `DASH_MAX_WIDTH_PX`, it stands on paper by the same ring,
and the raw union holds one of its ink pixels in its first line and one in its
last (rows when the box is at least as tall as it is wide, columns otherwise; no
tolerance). `DASH_MAX_WIDTH_PX = 0` switches this off.

**And over the glyphs the shipped mask cuts, where only paper is left around
them** (MT-188 C-2). Candidates are read from the *shipped* mask - the dilation
of the union and the growth above - not from the raw union: a glyph-sized ink
component with a pixel in it, under the raw union or only under its dilation,
that the growth above did not take whole. The union, the growth and every
candidate are dilated into a tentative mask, and each component of it that
holds a pixel outside the shipped mask is added whole when its ring
(`OWN_GLYPH_RING_PX`, minus the tentative mask) is paper-flat - every pixel at
least `OWN_GLYPH_PAPER_GREY`, spread at most `OWN_GLYPH_MAX_SPREAD` - and at
least one shipped component inside it is not paper-flat against the shipped
mask. Otherwise its part of the mask is the shipped one, bit for bit. Growth
happens once. `OWN_GLYPH_MAX_SPREAD = -1` switches this off.

Whether a component is a glyph depends on the page alone, so the glyph growth
distributes over union, as the dilation does. Whether a dash is added depends on
the union (MT-168 C-3), and so does whether MT-188's clause takes a component:
another region's mask can put ink into a ring that was paper for one region
alone. So `erase_mask(A + B, size, page)` need **not** contain
`erase_mask(A, size, page)` in general; with MT-188's clause off it contains
`erase_mask(A, size, page) | erase_mask(B, size, page)`, with equality whenever
no long thin component has its two ends covered by different operands.
"""

from __future__ import annotations

from collections.abc import Sequence
from io import BytesIO

import cv2
import numpy as np
from numpy.typing import NDArray
from PIL import Image

from mangatl.domain.region import RawRegion

__all__ = [
    "DASH_MAX_WIDTH_PX",
    "GLYPH_INK_GREY",
    "GLYPH_MAX_SIDE_PX",
    "GLYPH_PAPER_GREY",
    "GLYPH_PAPER_RING_FRACTION",
    "GLYPH_RING_PX",
    "MASK_DILATION_PX",
    "OWN_GLYPH_MAX_SPREAD",
    "OWN_GLYPH_PAPER_GREY",
    "OWN_GLYPH_RING_PX",
    "erase_mask",
    "source_grey",
]

# MT-069: survive a lost thread-pool completion port. OpenCV's ConcRT backend
# attaches a thread on its first parallel call through the *default* scheduler,
# and that attach calls `SetThreadpoolWait`, which raises 0xC000070A for the life
# of the process once the default Windows thread pool has lost its I/O completion
# port (audit MT-068, Decided 1, E3-E5). Any explicit `setNumThreads` before the
# first parallel call makes OpenCV create and attach to a scheduler of its own,
# which never takes that path (E9; MT-069 C-4 amended, PO-3). `-1` is OpenCV's
# "reset to the system default": the explicit scheduler, at exactly the thread
# count OpenCV would have chosen on this machine, so nothing goes serial. It is
# process-wide and idempotent; every module that imports cv2 makes the same call
# so that no import order leaves a cv2 caller uncontained.
cv2.setNumThreads(-1)

#: Radius, in pixels, of the elliptical dilation applied to the union of region
#: masks: a mask that hugs the glyphs leaves an anti-aliased halo; too wide and
#: the bubble's outline is eaten. Measured in MT-019 GREEN (`## Notes`, C-7)
#: with the real detector and `lama_fp32.onnx`. **Too small:** at `r = 0` three
#: rendered-text pixels on the AC-6 composite lie outside the erase mask and
#: survive cleaning (up to 47 levels off the reference) and the AC-6 residual is
#: 1.17 against 0.96-1.03 at `r = 1..12`; at `r = 1` every changed pixel is
#: erased. **Too large:** on the real bubble of MT-002 E7 case 1 (`012.jpg`) the
#: dilation band first reaches outline ink (grey < 100) at `r = 31`; zero dark
#: pixels through `r = 30`. 2 is the smallest radius that erased everything,
#: plus one pixel of headroom for a detector or fence change.
MASK_DILATION_PX: int = 2

# MT-152 C-6: the glyph growth's limits, derived on the development set (46
# pages of a 1414 px wide scan, never the benchmark; the story's `## Notes`,
# "GREEN: the constants"). Where no setting grew every glyph and no outline,
# the outline and the art won: a broken balloon outline leaves fragments of
# glyph size on paper (a 72x60 arc, a 29x12 curve), so the size limit sits
# below the arc and the ring is wider and stricter than the planning probe's,
# at the cost of the two longest dashes (73 and 74 px) and a few glyphs.

#: A source pixel at or below this grey is ink.
GLYPH_INK_GREY: int = 128
#: A component wider or taller than this is not a glyph (an outline, a frame).
GLYPH_MAX_SIDE_PX: int = 71
#: Radius of the ring looked at around a component.
GLYPH_RING_PX: int = 3
#: A ring pixel at or above this grey is paper.
GLYPH_PAPER_GREY: int = 225
#: The share of the ring that must be paper for a component to be a glyph.
GLYPH_PAPER_RING_FRACTION: float = 0.84

#: MT-168 C-6: a touched component longer than `GLYPH_MAX_SIDE_PX` whose box's
#: shorter side is at most this is a dash. Measured at planning on the
#: development set: its four dashes are 2, 2, 2 and 3 px wide, and every value
#: from 3 to 53 grows exactly those four; 8 leaves room for a heavier pen. Not
#: higher, because the both-ends rule is then all that keeps art out. 0 switches
#: the clause off.
DASH_MAX_WIDTH_PX: int = 8

#: MT-188 C-3: radius of the ring read around a tentative mask component. It is
#: `inpaint.FLAT_RING_PX` on purpose: a growth is worth keeping only if the
#: inpainter's own ring at that radius is then flat (pinned by a test there;
#: this module does not import `inpaint`).
OWN_GLYPH_RING_PX: int = 4
#: MT-188 C-3: the largest max-minus-min of that ring, in grey levels, still
#: paper; `inpaint.FLAT_MAX_SPREAD` on purpose. -1 switches the clause off.
OWN_GLYPH_MAX_SPREAD: int = 8
#: MT-188 C-3: the darkest grey a pixel of that ring may have (`GLYPH_PAPER_GREY`'s
#: value, its own constant so the clause can be loosened without moving MT-152).
OWN_GLYPH_PAPER_GREY: int = 225


def source_grey(rgb: NDArray[np.uint8]) -> NDArray[np.uint8]:
    """The decoded `(H, W, 3)` RGB source as the `(H, W)` grey `erase_mask` reads.

    PIL's ITU-R 601-2 luma (`convert("L")`): the one place a source scan becomes
    grey for the mask (MT-152 C-2).
    """
    return np.asarray(Image.fromarray(rgb, "RGB").convert("L"), dtype=np.uint8)


def erase_mask(
    regions: Sequence[RawRegion],
    page_size: tuple[int, int],
    page: NDArray[np.uint8] | None = None,
) -> NDArray[np.bool_]:
    """The `(height, width)` boolean mask of pixels to erase on a `(width, height)` page.

    With `page` (`source_grey` of the source scan) the union of masks is first
    grown over every glyph it touches (MT-152 C-3) and every dash it covers at
    both ends (MT-168 C-2), and then over the glyphs the shipped mask cuts where
    only flat paper stands around them (MT-188 C-2); without it, it is not.

    Raises `ValueError` naming the region's index if a decoded mask is not
    page-sized, and, before any mask is decoded, if `page` is not a
    `(height, width)` `uint8` array: neither is ever resized, transposed, cropped
    or cast silently.
    """
    width, height = page_size
    if page is not None:
        if page.dtype != np.uint8:
            raise ValueError(f"page is {page.dtype}, not uint8")
        if page.shape != (height, width):
            raise ValueError(
                f"page has shape {page.shape}, the page is {width}x{height}"
                f" (expected shape {(height, width)})"
            )
    union = np.zeros((height, width), dtype=bool)
    for index, region in enumerate(regions):
        with Image.open(BytesIO(region.mask)) as image:
            decoded = np.asarray(image) != 0
        if decoded.shape != (height, width):
            raise ValueError(
                f"region {index}: mask is {decoded.shape[1]}x{decoded.shape[0]},"
                f" the page is {width}x{height}"
            )
        union |= decoded
    if page is None:
        # Read at call time, never bound at import: tests pin the disk per radius.
        return _dilated(union, MASK_DILATION_PX)
    glyphs = _glyphs_touched(union, page)
    shipped = _dilated(union | glyphs, MASK_DILATION_PX)
    return _own_glyphs_taken(union, glyphs, shipped, page)


def _dilated(mask: NDArray[np.bool_], radius: int) -> NDArray[np.bool_]:
    """`mask` dilated by the elliptical kernel of side `2 * radius + 1`."""
    if radius == 0:
        return mask
    side = 2 * radius + 1
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(cv2.dilate(mask.astype(np.uint8), kernel), dtype=bool)


def _glyphs_touched(union: NDArray[np.bool_], page: NDArray[np.uint8]) -> NDArray[np.bool_]:
    """Every whole 8-connected ink component of `page` that `union` touches and
    that is a glyph by size and ring (MT-152 C-3 steps 1 to 5), or a dash: long,
    thin, on paper by the same ring, and covered by `union` at both ends
    (MT-168 C-2)."""
    # Every limit read at call time, never bound at import (C-1).
    max_side = GLYPH_MAX_SIDE_PX
    dash_width = DASH_MAX_WIDTH_PX
    ring_px = GLYPH_RING_PX
    paper_grey = GLYPH_PAPER_GREY
    fraction = GLYPH_PAPER_RING_FRACTION
    ink = (page <= GLYPH_INK_GREY).astype(np.uint8)
    _, labels, stats, _ = cv2.connectedComponentsWithStats(ink, connectivity=8)
    height, width = page.shape
    grown = np.zeros((height, width), dtype=bool)
    for label in np.unique(labels[union & (ink != 0)]):
        left, top, box_w, box_h = (int(v) for v in stats[label, :4])
        box = slice(top, top + box_h), slice(left, left + box_w)
        if (box_w > max_side or box_h > max_side) and not (
            min(box_w, box_h) <= dash_width
            and _covered_at_both_ends((labels[box] == label) & union[box])
        ):
            continue
        # The ring lies within `ring_px` of the box; clipping the crop to the
        # page is what leaves off-page pixels out of both sides of the fraction.
        y0, y1 = max(top - ring_px, 0), min(top + box_h + ring_px, height)
        x0, x1 = max(left - ring_px, 0), min(left + box_w + ring_px, width)
        component = labels[y0:y1, x0:x1] == label
        ring = _dilated(component, ring_px) & ~component
        ring_count = int(ring.sum())
        if ring_count == 0:
            continue
        paper_count = int((page[y0:y1, x0:x1][ring] >= paper_grey).sum())
        if paper_count / ring_count >= fraction:
            grown[y0:y1, x0:x1] |= component
    return grown


def _own_glyphs_taken(
    union: NDArray[np.bool_],
    glyphs: NDArray[np.bool_],
    shipped: NDArray[np.bool_],
    page: NDArray[np.uint8],
) -> NDArray[np.bool_]:
    """`shipped` - `union | glyphs` (the raw union and MT-152's and MT-168's
    growth), dilated - united with every component of the tentative mask that
    MT-188 C-2 takes: grown over the glyph-sized ink the shipped mask cuts, kept
    only where nothing but flat paper then stands around it and a shipped
    component inside it was not already flat."""
    # Every limit read at call time, never bound at import (C-1).
    max_side = GLYPH_MAX_SIDE_PX
    ink = (page <= GLYPH_INK_GREY).astype(np.uint8)
    _, labels, stats, _ = cv2.connectedComponentsWithStats(ink, connectivity=8)
    # Step 1: glyph-sized ink with a pixel in the shipped mask, not in the
    # shipped growth (which takes a component whole or not at all).
    reached = np.unique(labels[shipped & (ink != 0)])
    grown_whole = np.unique(labels[glyphs])
    candidates = [
        int(label)
        for label in np.setdiff1d(reached, grown_whole)
        if stats[label, 2] <= max_side and stats[label, 3] <= max_side
    ]
    if not candidates:
        return shipped
    # Step 2: the tentative mask.
    tentative = _dilated(union | glyphs | np.isin(labels, candidates), MASK_DILATION_PX)
    # Step 4: each component of it that holds a pixel outside the shipped mask.
    labels_t, stats_t = _components(tentative)
    labels_s, stats_s = _components(shipped)
    result = shipped.copy()
    for label in np.unique(labels_t[tentative & ~shipped]):
        if not _paper_flat(labels_t, int(label), stats_t, tentative, page):
            continue
        # Every component of the shipped mask lies inside exactly one of these.
        left, top, box_w, box_h = (int(v) for v in stats_t[label, :4])
        box = slice(top, top + box_h), slice(left, left + box_w)
        component = labels_t[box] == label
        inside = np.unique(labels_s[box][component & shipped[box]])
        if any(not _paper_flat(labels_s, int(inner), stats_s, shipped, page) for inner in inside):
            result[box] |= component
    return result


def _components(mask: NDArray[np.bool_]) -> tuple[NDArray[np.int32], NDArray[np.int32]]:
    """The 8-connected components of `mask`: labels, and per label its stats."""
    _, labels, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), connectivity=8)
    return np.asarray(labels, dtype=np.int32), np.asarray(stats, dtype=np.int32)


def _paper_flat(
    labels: NDArray[np.int32],
    label: int,
    stats: NDArray[np.int32],
    mask: NDArray[np.bool_],
    page: NDArray[np.uint8],
) -> bool:
    """Whether component `label` of `labels` is paper-flat against `mask`
    (MT-188 C-2 step 3): its ring - the component dilated by `OWN_GLYPH_RING_PX`,
    minus every pixel of `mask`, clipped to the page - is not empty, every pixel
    of it is at least `OWN_GLYPH_PAPER_GREY`, and its spread is at most
    `OWN_GLYPH_MAX_SPREAD`. Equal to either limit passes."""
    ring_px = OWN_GLYPH_RING_PX
    left, top, box_w, box_h = (int(v) for v in stats[label, :4])
    height, width = page.shape
    y0, y1 = max(top - ring_px, 0), min(top + box_h + ring_px, height)
    x0, x1 = max(left - ring_px, 0), min(left + box_w + ring_px, width)
    component = labels[y0:y1, x0:x1] == label
    ring = _dilated(component, ring_px) & ~mask[y0:y1, x0:x1]
    values = page[y0:y1, x0:x1][ring]
    if values.size == 0:
        return False
    low, high = int(values.min()), int(values.max())
    return low >= OWN_GLYPH_PAPER_GREY and high - low <= OWN_GLYPH_MAX_SPREAD


def _covered_at_both_ends(covered: NDArray[np.bool_]) -> bool:
    """Whether `covered` - a component's pixels in the union, cropped to the
    component's box - holds a pixel in the box's first line and one in its last:
    rows when the box is at least as tall as it is wide, columns otherwise
    (MT-168 C-2). No tolerance."""
    if covered.shape[0] >= covered.shape[1]:
        return bool(covered[0].any() and covered[-1].any())
    return bool(covered[:, 0].any() and covered[:, -1].any())
