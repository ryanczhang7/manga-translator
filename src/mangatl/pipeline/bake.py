"""Baking a chapter: every page, finished, written to the sibling output folder.

MT-021 C-3..C-6. For each page, in the chapter's reading order:

| Page | Bytes written |
|---|---|
| no regions | the source file's bytes, verbatim |
| regions, no cleaned image | the source file's bytes, verbatim; counted in `pages_uncleaned` |
| regions and a cleaned image | `bake_page(cleaned, blocks, bake area)`, in the source's format |
| regions, a cleaned image and an excluded region | as above, the source put back first (below) |

That last row in full: *the cleaned page with the source put back over the
excluded region's erased area, then `bake_page`*. (Split from the table only
for the line-length rule.)

**An excluded region is left as drawn** (MT-119): it is never typeset, it is
outside the bake area, it is not counted in `regions_empty`, and wherever the
stored cleaned image erased it (the image's `erased` set says so - it was
removed after the page was cleaned) the source's pixels are pasted back over
the erase mask the cleaner used (grown over the glyphs and dashes it covers and
dilated, MT-152, MT-168), minus the included regions' own: the baked page keeps
erased exactly what the included regions alone would erase. A region excluded
before the clean was never erased, so there is nothing to put back.

English is fitted into the **bubble's interior** found on the cleaned page
(`typeset.interior.bubble_interior`, MT-123), which is the region's polygon
itself for a `box` region and wherever no bubble is found. The **bake area** is
MT-019's erase mask united with every included region's polygon and every set block's
interior, filled (C-3, widened by MT-123): the cleaner touches the dilation
ring, the polygon's fill covers the holes in a mask, and the interior is where
the English was fitted. Ink is clipped to it, so an overflowed block never
reaches the art.

**Every scan is read first** (MT-177 PO-2): once each, before the output
folder is touched, so a scan that cannot be read is refused as
`UnreadablePage` with the previous output left as it was, or no output folder
made at all.

**Written atomically, kept from MT-006.** The output folder is created if absent
and emptied first - "overwritten on each bake" (`architecture.md` §5), which is
also how a page that no longer exists is removed. Each page goes to a `.part`
temp inside the output folder and is renamed onto its name with `os.replace`,
called as an attribute of `os` so a test patching it reaches this call. The temp
is removed in a `finally`. A failure to empty, make or write the output folder
is raised as `OutputNotWritable` naming the page or the folder with the
system's reason (MT-178 C-1); any other exception after the scans are read
propagates unwrapped. Either way no report is returned for a failed bake, and
what was written before it stays whole.

The source folder is only ever read (AC-7).

**Before the bake** (MT-066 C-1), `preview_bake` states what the Render dialog
says: the output folder, the page count, and which lines are unreviewed,
`failed` or overflowing. It only reads. Which lines get set - and so which can
overflow - is decided by `_set_blocks`, the one rule `bake_chapter` sets them
by, so the dialog and the output cannot disagree.
"""

from __future__ import annotations

import os
import shutil
from collections.abc import Sequence
from dataclasses import dataclass
from io import BytesIO
from pathlib import Path

import cv2
import numpy as np
from numpy.typing import NDArray
from PIL import Image

from mangatl.app_paths import settings_path
from mangatl.clean.mask import erase_mask, source_grey
from mangatl.domain.line import Line, effective_text
from mangatl.domain.page import Page
from mangatl.domain.region import RawRegion, included
from mangatl.store.intake import UnreadablePage
from mangatl.store.lines import read_review_lines
from mangatl.store.project import Project
from mangatl.store.settings import lettering_font_dir
from mangatl.typeset.fit import TypesetBlock, typeset
from mangatl.typeset.font import FONT_FAMILY, Faces, FallbackReason, load_faces
from mangatl.typeset.interior import Ring, bubble_interior, shared_parts
from mangatl.typeset.render import bake_page
from mangatl.typeset.resolve import FaceResolution, resolve_faces

__all__ = [
    "BakePreview",
    "BakeReport",
    "LineRef",
    "OutputNotWritable",
    "bake_chapter",
    "output_dir_for",
    "preview_bake",
]

# MT-069: survive a lost thread-pool completion port - see `mangatl.clean.mask`.
cv2.setNumThreads(-1)

#: `<source>_en` (`architecture.md` §5).
_OUTPUT_SUFFIX = "_en"

#: Suffix of the half-written file, inside the output folder so that
#: `os.replace` stays a same-filesystem rename.
_TEMP_SUFFIX = ".part"

#: C-5: a baked JPEG keeps its name at the cost of one lossy encode (PO-1).
_JPEG_QUALITY = 95
_JPEG_SUBSAMPLING_444 = 0


@dataclass(frozen=True)
class BakeReport:
    """What a finished bake did. `pages_written` is every page of the chapter."""

    pages_written: int
    regions_empty: int
    unreviewed_lines: int
    pages_uncleaned: int
    #: MT-027 AC-7: the family the chapter was lettered in, and - when a
    #: configured font folder could not be used - why. The defaults are "no
    #: override, nothing went wrong", so a report of the four counts alone
    #: still means what it meant before.
    font_family: str = FONT_FAMILY
    font_fallback: FallbackReason = "none"
    font_detail: str = ""


@dataclass(frozen=True)
class LineRef:
    """One line of the chapter: its page's 0-based ordinal and its 0-based
    place in reading order."""

    page_ordinal: int
    reading_index: int


@dataclass(frozen=True)
class BakePreview:
    """What a bake of the chapter would do, stated before it runs (MT-066 C-1).

    Every tuple is in `(page_ordinal, reading_index)` order. `unreviewed`
    agrees with `BakeReport.unreviewed_lines`, and `page_count` with
    `BakeReport.pages_written`.
    """

    output_dir: Path
    page_count: int
    total_lines: int
    unreviewed: tuple[LineRef, ...]
    failed: tuple[LineRef, ...]
    overflowing: tuple[LineRef, ...]


class OutputNotWritable(Exception):
    """The output folder, or a page in it, could not be emptied or written."""

    def __init__(self, message: str, *, path: Path) -> None:
        super().__init__(message)
        self.path = path


def output_dir_for(source_dir: Path) -> Path:
    """The folder a chapter bakes into: `<source>_en`, beside the source."""
    return source_dir.with_name(source_dir.name + _OUTPUT_SUFFIX)


def preview_bake(project: Project) -> BakePreview:
    """State what `bake_chapter` would do to `project`, writing nothing.

    A line overflows when `bake_chapter` would set it (`_set_blocks`) and its
    block does not fit; a line on an uncleaned page is never set, so never
    overflows.

    Lines are measured in the faces the settings name when the call starts
    (MT-027 PO-3), as `bake_chapter` would letter them.
    """
    faces = _resolve_faces().faces
    pages = project.pages()
    total = 0
    unreviewed: list[LineRef] = []
    failed: list[LineRef] = []
    overflowing: list[LineRef] = []
    for page in pages:
        page_regions = project.read_regions(page.ordinal)
        lines = read_review_lines(project, page.ordinal)
        present = [(index, line) for index, line in enumerate(lines) if line is not None]
        total += len(present)
        unreviewed += [LineRef(page.ordinal, i) for i, line in present if line.status == "proposed"]
        failed += [LineRef(page.ordinal, i) for i, line in present if line.status == "failed"]
        cleaned = project.read_cleaned(page.ordinal) if page_regions else None
        if cleaned is not None:
            overflowing += [
                LineRef(page.ordinal, index)
                for index, _, block in _set_blocks(page_regions, lines, faces, _grey(cleaned))
                if block.overflowed
            ]
    return BakePreview(
        output_dir=output_dir_for(project.chapter.source_dir),
        page_count=len(pages),
        total_lines=total,
        unreviewed=tuple(unreviewed),
        failed=tuple(failed),
        overflowing=tuple(overflowing),
    )


def bake_chapter(project: Project, output_dir: Path) -> BakeReport:
    """Bake every page of `project` into `output_dir`, emptied first.

    `unreviewed_lines` counts every `proposed` line in the chapter;
    `regions_empty` counts regions left without text on pages actually baked
    (C-4, PO-6).

    Every scan is read once, in reading order, before the output folder is
    touched (MT-177 PO-2): a scan that cannot be read raises `UnreadablePage`
    naming it, with the read's `OSError` as its cause, and nothing is created,
    removed or written. An `OSError` emptying, making or writing the output
    folder raises `OutputNotWritable` naming the page or the folder, with the
    `OSError` as its cause (MT-178 C-1). Any other later exception - a
    `MissingGlyph`, a scan that does not decode - propagates unwrapped.

    The faces are resolved once, before anything is written, and letter every
    page and region (MT-027 AC-8); a configured font folder that cannot be
    used falls back to the shipped faces and is recorded on the report, never
    raised (AC-7).
    """
    resolution = _resolve_faces()
    faces = resolution.faces
    source_dir = project.chapter.source_dir
    pages = project.pages()
    scans = _read_scans(source_dir, pages)
    try:
        if output_dir.exists():
            shutil.rmtree(output_dir)
        output_dir.mkdir(parents=True)
    except OSError as write_error:
        raise _not_writable(output_dir, None, write_error) from write_error

    written = regions_empty = unreviewed = uncleaned = 0
    for page in pages:
        page_regions = project.read_regions(page.ordinal)
        lines = read_review_lines(project, page.ordinal)
        unreviewed += sum(1 for line in lines if line is not None and line.status == "proposed")
        payload = scans[page.filename]
        cleaned = project.read_cleaned(page.ordinal) if page_regions else None
        if page_regions and cleaned is None:
            uncleaned += 1
        if cleaned is not None:
            set_blocks = _set_blocks(page_regions, lines, faces, _grey(cleaned))
            # An excluded region is not one "left without text" (MT-119 AC-4).
            regions_empty += len(included(page_regions)) - len(set_blocks)
            payload = _bake(
                cleaned,
                payload,
                page_regions,
                project.read_erased(page.ordinal) or frozenset(),
                [block for _, _, block in set_blocks],
                [interior for _, interior, _ in set_blocks],
                page.filename,
            )
        try:
            _write_atomically(output_dir / page.filename, payload)
        except OSError as write_error:
            raise _not_writable(output_dir, page.filename, write_error) from write_error
        written += 1

    return BakeReport(
        pages_written=written,
        regions_empty=regions_empty,
        unreviewed_lines=unreviewed,
        pages_uncleaned=uncleaned,
        font_family=resolution.family,
        font_fallback=resolution.fallback,
        font_detail=resolution.detail,
    )


def _read_scans(source_dir: Path, pages: Sequence[Page]) -> dict[str, bytes]:
    """Every page's scan, read once, before the output folder is touched."""
    scans: dict[str, bytes] = {}
    for page in pages:
        try:
            scans[page.filename] = (source_dir / page.filename).read_bytes()
        except OSError as read_error:
            # MT-175's rule, repeated from `store/intake.py`: the system's own
            # reason, never `str(error)` when there is one.
            reason = read_error.strerror if read_error.strerror is not None else str(read_error)
            raise UnreadablePage(
                f"cannot read page {page.filename}: {reason}", filename=page.filename
            ) from read_error
    return scans


def _not_writable(output_dir: Path, page_name: str | None, error: OSError) -> OutputNotWritable:
    """The one line for a failure to empty or write `output_dir` (MT-178 C-1).

    While a page is written its name comes from the loop, never from the error,
    which names the `.part` temp. While the folder is emptied or made, a
    filename inside `output_dir` gives the page line naming its base name;
    the folder itself, no filename, or one elsewhere gives the folder line.
    """
    if page_name is None and isinstance(error.filename, str):
        failed = Path(error.filename)
        if output_dir in failed.parents:
            page_name = failed.name
    # MT-175's rule: the system's own reason, never `str(error)` when there is one.
    reason = error.strerror if error.strerror is not None else str(error)
    if page_name is None:
        return OutputNotWritable(
            f"cannot write output folder {output_dir.name}: {reason}", path=output_dir
        )
    return OutputNotWritable(
        f"cannot write output page {page_name}: {reason}", path=output_dir / page_name
    )


def _resolve_faces() -> FaceResolution:
    """The faces `settings.json` names, read now (MT-027 PO-1).

    A settings file that cannot be read is a loud fallback, reusing
    `missing_path` (row 1b, PO-4): the shipped faces, and the reason why.
    """
    configured = lettering_font_dir(settings_path())
    if isinstance(configured, str):
        return FaceResolution(load_faces(), "default", FONT_FAMILY, "missing_path", configured)
    return resolve_faces(configured)


def _grey(cleaned: bytes) -> NDArray[np.uint8]:
    """The cleaned page as `(H, W)` grey, PIL `convert("L")` - what
    `bubble_interior` reads (MT-123 Contract block 2)."""
    with Image.open(BytesIO(cleaned)) as image:
        return np.asarray(image.convert("L"))


def _set_blocks(
    page_regions: Sequence[RawRegion],
    lines: Sequence[Line | None],
    faces: Faces,
    cleaned: NDArray[np.uint8],
) -> list[tuple[int, Ring, TypesetBlock]]:
    """`(reading_index, part, block)` for each region with text to set, in
    reading order (C-4). The one rule for which lines a bake sets, and where:
    each block is fitted into its region's part of the bubble's interior found
    on the `cleaned` grey page (MT-123), which is the whole interior unless
    the interior found for another region set on the page meets it
    (`shared_parts`, MT-155 C-2, MT-203 C-1). `preview_bake`'s overflow count
    reads it too (MT-066 C-1).
    An excluded region is never set (MT-119 C-3), and a region that is not set
    takes no share (MT-155 AC-4); `enumerate` runs over every region so the
    reading indices stay aligned with `lines`."""
    texts: dict[int, str] = {}
    for index, (region, line) in enumerate(zip(page_regions, lines, strict=True)):
        if region.excluded is not None or line is None:
            continue
        if line.status != "failed" and effective_text(line).strip():
            texts[index] = effective_text(line)
    sharing = list(texts)  # who takes a share of a balloon: exactly who is set (AC-4)
    regions = [page_regions[index] for index in sharing]
    interiors = [bubble_interior(cleaned, region.polygon, region.kind) for region in regions]
    polygons = [region.polygon for region in regions]
    parts = shared_parts(interiors, polygons, cleaned.shape)
    part_of = dict(zip(sharing, parts, strict=True))
    return [
        (index, part_of[index], typeset(text, part_of[index], faces))
        for index, text in texts.items()
    ]


def _bake_area(
    page_regions: Sequence[RawRegion], size: tuple[int, int], interiors: Sequence[Ring]
) -> NDArray[np.bool_]:
    """C-3, widened by MT-123: the erase mask united with every included
    region's polygon and every set block's interior, filled. An excluded region
    contributes nothing (MT-119 C-3), so the area is `False` over it except
    where an included region reaches into it."""
    width, height = size
    kept = included(page_regions)
    filled = np.zeros((height, width), dtype=np.uint8)
    for ring in [region.polygon for region in kept] + list(interiors):
        cv2.fillPoly(filled, [np.array(ring, dtype=np.int32)], 1)
    return np.asarray(erase_mask(kept, size) | filled.astype(bool))


def _restore_excluded(
    cleaned: NDArray[np.uint8],
    source: NDArray[np.uint8],
    page_regions: Sequence[RawRegion],
    erased: frozenset[int],
    size: tuple[int, int],
) -> NDArray[np.uint8]:
    """A copy of `cleaned` with the source put back wherever an excluded region
    was erased (MT-119 C-3, MT-168 C-4). When some region has `excluded is not
    None` and its index in `erased`, the paste is the mask the cleaner used,
    `erase_mask(<the regions in erased>, size, grey)`, minus
    `erase_mask(included(page_regions), size, grey)`, `grey` being
    `source_grey(source)`, the page the cleaner grew by: the baked page keeps
    erased exactly what the included regions alone would erase, and is the
    source everywhere else the cleaner touched. An included region's erased
    pixels are never restored (two bubbles 2 px apart share a band). Nothing to
    do returns `cleaned` unchanged.

    The paste is taken from the cleaner's whole mask, not from each excluded
    region's own, because a dash covered at both ends by two regions is grown
    only by their union (MT-168 C-3): two per-region masks would put back its
    two ends and leave its middle erased."""
    if not any(
        region.excluded is not None and index in erased for index, region in enumerate(page_regions)
    ):
        return cleaned
    grey = source_grey(source)
    cleaned_by = [region for index, region in enumerate(page_regions) if index in erased]
    paste = erase_mask(cleaned_by, size, grey) & ~erase_mask(included(page_regions), size, grey)
    restored = cleaned.copy()
    restored[paste] = source[paste]
    return restored


def _bake(
    cleaned: bytes,
    source: bytes,
    page_regions: Sequence[RawRegion],
    erased: frozenset[int],
    blocks: Sequence[TypesetBlock],
    interiors: Sequence[Ring],
    filename: str,
) -> bytes:
    """The cleaned page with the source put back over every erased excluded
    region and `blocks` composited, encoded as `filename`'s format (C-5)."""
    with Image.open(BytesIO(cleaned)) as image:
        rgb = np.asarray(image.convert("RGB"))
    with Image.open(BytesIO(source)) as image:
        scan = np.asarray(image.convert("RGB"))
    height, width, _ = rgb.shape
    size = (width, height)
    rgb = _restore_excluded(rgb, scan, page_regions, erased, size)
    baked = bake_page(rgb, blocks, _bake_area(page_regions, size, interiors))
    buffer = BytesIO()
    if Path(filename).suffix.lower() == ".png":
        Image.fromarray(baked, "RGB").save(buffer, format="PNG")
    else:
        # Intake accepts only PAGE_SUFFIXES, so anything else is .jpg/.jpeg.
        Image.fromarray(baked, "RGB").save(
            buffer, format="JPEG", quality=_JPEG_QUALITY, subsampling=_JPEG_SUBSAMPLING_444
        )
    return buffer.getvalue()


def _write_atomically(destination: Path, payload: bytes) -> None:
    """Write `payload` to a temp file beside `destination`, then rename onto it."""
    temporary = destination.with_name(destination.name + _TEMP_SUFFIX)
    try:
        temporary.write_bytes(payload)
        os.replace(temporary, destination)
    finally:
        # A no-op after a successful rename, the cleanup after a failed one.
        temporary.unlink(missing_ok=True)
