"""`mangatl.pipeline.bake.bake_chapter`: the finished chapter, written to `<source>_en/`.

MT-021 AC-1..AC-8 at the chapter level, and every case of the retired
`tests/core/test_export.py` re-expressed against `bake_chapter` (C-8): folder
created; exactly one file per page; reading order; a second bake replaces rather
than merges; a single page; a failure on page *k* leaves no partial and no
`.part`; the pages before it whole; a failure on page 1 leaves the folder empty;
the source folder untouched, including on failure.

Conventions kept from `test_export.py`, for its reasons:

- **The output folder is asserted by its EXACT contents** over `rglob("*")`. One
  equality catches a missing page, a partial page and a leftover temp file.
- **Failure is injected by patching `os.replace`** (C-6 requires `bake` to call
  it as `os.replace`). A bake that writes straight to the final filename never
  calls it, so the injected failure never fires, `pytest.raises` fails, and the
  test is red - that is how AC-4 sees deferred condition 1. A second failure
  path is real rather than injected: a line whose text the font cannot set
  raises `MissingGlyph` out of `typeset` (C-4), on the page under test.
- **`<source>_en` is spelled out**, not derived from the implementation.

**AC-2 on the file, and what it compares against.** Two assertions, deliberately
different in what they trust:

1. *Complement*: outside the bake area `A` - computed in `_bake_world` from the
   pinned radius and `cv2.fillPoly`, never by `erase_mask` - the decoded PNG
   equals the decoded SOURCE page exactly. No module output is involved.
2. *Composition*: the decoded PNG equals `bake_page(cleaned, blocks, A)`, with
   `blocks = typeset(effective_text(line), polygon, load_faces())` per C-4. This
   leans on `bake_page`, whose positions `test_typeset_render.py` pins exactly;
   what it adds is that the chapter bakes the CLEANED page (not the source), with
   the RIGHT text (effective, not `source_ja`), into the RIGHT polygons, clipped
   to the right `A` (one that includes the polygon fill - the masks here cover a
   small part of each bubble, so a clip of the erase mask alone cuts most ink).
"""

from __future__ import annotations

import dataclasses
import math
import os
import shutil
import sys
from collections.abc import Callable, Sequence
from io import BytesIO
from pathlib import Path

import _bake_world as world
import _own_glyph_world as own
import cv2
import numpy as np
import pytest
from _bake_world import Spec
from numpy.typing import NDArray
from PIL import Image, JpegImagePlugin

import mangatl.clean.inpaint as inpaint_module
import mangatl.clean.mask as mask_module
import mangatl.pipeline.bake as bake_module
from mangatl.clean.page import clean_page_image
from mangatl.domain.line import effective_text
from mangatl.domain.page import order_filenames
from mangatl.domain.region import RawRegion
from mangatl.pipeline.bake import BakeReport, bake_chapter
from mangatl.store.intake import UnreadablePage, read_chapter
from mangatl.store.lines import read_review_lines
from mangatl.store.project import Project, create_project, open_project, project_dir_for
from mangatl.typeset.fit import TypesetBlock, typeset
from mangatl.typeset.font import MissingGlyph, load_faces
from mangatl.typeset.render import bake_page

SIZE = (world.PAGE_W, world.PAGE_H)

#: Text every inked region can hold at some size on the grid.
_SHORT = ("HELLO", "THERE", "OK!", "A LOT OF WORDS FOR A TINY BOX")


class _InjectedWriteFailure(OSError):
    """The injected rename failure: an `OSError`, as a real `os.replace` raises,
    and bespoke so an unrelated error cannot satisfy `pytest.raises`."""


# -- the world -----------------------------------------------------------------


def _new_project(source_dir: Path) -> Project:
    return create_project(read_chapter(source_dir), project_dir_for(source_dir))


def _write_source(source_dir: Path, pages: Sequence[tuple[str, bytes]]) -> None:
    source_dir.mkdir()
    for name, data in pages:
        (source_dir / name).write_bytes(data)


def _inked_specs() -> list[Spec]:
    """Four lines with text, all `proposed`; the last overflows its tiny box."""
    return [Spec(proposed=text) for text in _SHORT]


def _seed_inked(project: Project, ordinal: int, source: np.ndarray) -> None:
    page_regions = world.regions()
    cleaned = world.cleaned_from(source, page_regions)
    world.seed_page(project, ordinal, page_regions, _inked_specs(), world.encode(cleaned, "PNG"))


def _expected_blocks(project: Project, ordinal: int) -> list[TypesetBlock]:
    """C-4's blocks, from the store's own regions and lines, in reading order."""
    faces = load_faces()
    blocks = []
    for region, line in zip(
        project.read_regions(ordinal), read_review_lines(project, ordinal), strict=True
    ):
        if line is None or line.status == "failed" or not effective_text(line).strip():
            continue
        blocks.append(typeset(effective_text(line), region.polygon, faces))
    return blocks


def _fail_replace_onto(
    target: str, error: Callable[[str | Path, str | Path], OSError] | None = None
) -> Callable[..., None]:
    """`os.replace`, failing for a rename onto `target`. The error raised is
    `error(src, dst)` when given (MT-178), else an `_InjectedWriteFailure`."""
    real_replace = os.replace

    def replace(src: str | Path, dst: str | Path) -> None:
        if Path(dst).name == target:
            if error is not None:
                raise error(src, dst)
            raise _InjectedWriteFailure(f"injected failure renaming onto {dst}")
        real_replace(src, dst)

    return replace


def _assert_output_not_writable(error: BaseException, message: str, path: Path) -> None:
    """MT-178 C-1: `error` is the bake's `OutputNotWritable`, carrying `message`
    whole and `path`. The class is reached by name after the call, never as the
    argument of `pytest.raises` (C-4's amendment): until GREEN it does not
    exist, and a missing attribute would be red before the bake had run."""
    assert type(error).__name__ == "OutputNotWritable", (
        f"the bake raised {type(error).__name__}: {error}, not OutputNotWritable"
    )
    assert type(error) is getattr(bake_module, "OutputNotWritable", None), (
        "the refusal is not mangatl.pipeline.bake.OutputNotWritable"
    )
    assert "OutputNotWritable" in bake_module.__all__, "OutputNotWritable is not exported"
    assert str(error) == message
    assert getattr(error, "path", None) == path, (
        f"the refusal's path: {getattr(error, 'path', None)!r}"
    )


def _assert_refused_for_the_injected_write(error: BaseException) -> None:
    """MT-178 C-3: a failed write leaves the bake as `OutputNotWritable` whose
    cause is the injected failure. What the folder holds afterwards - the
    guarantee MT-006 and MT-021 pinned - is asserted before this, unchanged."""
    assert type(error).__name__ == "OutputNotWritable", (
        f"a failed write left the bake as {type(error).__name__}: {error}, not OutputNotWritable"
    )
    assert isinstance(error.__cause__, _InjectedWriteFailure), (
        f"the refusal's cause is {error.__cause__!r}, not the injected failure"
    )


@pytest.fixture
def four_inked(tmp_path: Path) -> tuple[Path, list[str]]:
    """p1..p4, PNG, 160x120, distinct textures; every page cleaned and inked."""
    names = [f"p{i}.png" for i in range(1, 5)]
    source_dir = tmp_path / "scans"
    _write_source(
        source_dir,
        [(name, world.encode(world.texture(*SIZE, salt=i), "PNG")) for i, name in enumerate(names)],
    )
    with _new_project(source_dir) as project:
        for page in project.pages():
            source = world.decode_rgb((source_dir / page.filename).read_bytes())
            _seed_inked(project, page.ordinal, source)
    return source_dir, names


def _open(source_dir: Path) -> Project:
    return open_project(project_dir_for(source_dir))


# -- AC-1: one file per page, same names, nothing else -------------------------


def test_the_output_folder_holds_exactly_one_file_per_page_with_the_input_names(
    four_inked: tuple[Path, list[str]],
) -> None:
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)

    assert world.contents(output_dir) == sorted(names)


def test_the_output_folder_is_created_when_it_does_not_exist_yet(
    four_inked: tuple[Path, list[str]],
) -> None:
    source_dir, _ = four_inked
    output_dir = world.output_dir_for(source_dir)
    assert not output_dir.exists()

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)

    assert output_dir.is_dir()


def test_the_output_files_carry_the_chapters_names_in_its_reading_order(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    # Natural order, not lexical: p10 after p9. Put the output names through
    # the chapter's own ordering rule and they must come out as the ordinals do.
    names = ["p10.png", "p9.png", "p1.png"]
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [(n, png_bytes(5 + i, 3 + i)) for i, n in enumerate(names)])
    output_dir = world.output_dir_for(source_dir)

    with _new_project(source_dir) as project:
        bake_chapter(project, output_dir)
        expected = [page.filename for page in project.pages()]

    assert (
        order_filenames(world.contents(output_dir)) == expected == ["p1.png", "p9.png", "p10.png"]
    )


def test_a_single_page_chapter_writes_a_single_file(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [("p1.png", png_bytes(7, 3))])
    output_dir = world.output_dir_for(source_dir)

    with _new_project(source_dir) as project:
        report = bake_chapter(project, output_dir)

    assert world.contents(output_dir) == ["p1.png"]
    assert report == BakeReport(
        pages_written=1, regions_empty=0, unreviewed_lines=0, pages_uncleaned=0
    )


# -- AC-2: the baked page, on the decoded PNG ----------------------------------


def test_outside_the_bake_area_every_pixel_of_every_png_equals_the_source_exactly(
    four_inked: tuple[Path, list[str]],
) -> None:
    # The complement half, on the FILE. Exact equality, no tolerance: a whole
    # page recompressed, quantised or shifted fails it; so does ink from the
    # overflowing fourth region if it is not clipped to A.
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
        areas = {
            p.filename: world.bake_area(project.read_regions(p.ordinal), SIZE)
            for p in project.pages()
        }

    differing = {}
    for name in names:
        source = world.decode_rgb((source_dir / name).read_bytes())
        out = world.decode_rgb((output_dir / name).read_bytes())
        outside = ~areas[name]
        bad = int((out[outside] != source[outside]).any(axis=-1).sum())
        if bad:
            differing[name] = bad
    assert differing == {}


def test_the_overflowing_region_really_reaches_past_its_bake_area(
    four_inked: tuple[Path, list[str]],
) -> None:
    # Precondition for the clip half of the test above: the fourth region's
    # block overflowed, and some of its ink lies outside A. Without this, the
    # complement test would pass for a bake that ignores the clip.
    source_dir, _ = four_inked
    with _open(source_dir) as project:
        page_regions = project.read_regions(0)
        area = world.bake_area(page_regions, SIZE)
        block = typeset(_SHORT[world.OVERFLOW], page_regions[world.OVERFLOW].polygon, load_faces())

    assert block.overflowed
    outside = 0
    for line in block.lines:
        for glyph in line.glyphs:
            if glyph.ink is None:
                continue
            x0, y0 = (max(0, math.floor(v)) for v in glyph.ink[:2])
            x1, y1 = (max(0, math.ceil(v)) for v in glyph.ink[2:])
            box = np.zeros_like(area)
            box[y0:y1, x0:x1] = True
            outside += int((box & ~area).sum())
    assert outside > 0


def test_each_png_is_the_cleaned_page_with_every_regions_block_composited_in_the_bake_area(
    four_inked: tuple[Path, list[str]],
) -> None:
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
        expected = {}
        for page in project.pages():
            cleaned_bytes = project.read_cleaned(page.ordinal)
            assert cleaned_bytes is not None
            area = world.bake_area(project.read_regions(page.ordinal), SIZE)
            expected[page.filename] = bake_page(
                world.decode_rgb(cleaned_bytes), _expected_blocks(project, page.ordinal), area
            )

    mismatched = [
        name
        for name in names
        if not np.array_equal(world.decode_rgb((output_dir / name).read_bytes()), expected[name])
    ]
    assert mismatched == []


def test_every_inked_region_carries_ink_and_the_page_is_not_a_copy_of_its_source(
    four_inked: tuple[Path, list[str]],
) -> None:
    # Independent of bake_page: inside each region's polygon some pixel is
    # darker than the cleaned page (ink), and the file is not the source scan.
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
        cleaned = world.decode_rgb(project.read_cleaned(0) or b"")
        page_regions = project.read_regions(0)

    out = world.decode_rgb((output_dir / names[0]).read_bytes())
    inked = []
    for region in page_regions:
        (x0, y0), (x1, y1) = region.polygon[0], region.polygon[2]
        darker = out[y0:y1, x0:x1].astype(int).sum(-1) < cleaned[y0:y1, x0:x1].astype(int).sum(-1)
        inked.append(bool(darker.any()))
    assert inked == [True] * len(page_regions)
    assert world.sha256_of(output_dir / names[0]) != world.sha256_of(source_dir / names[0])


# -- AC-3: filename, extension, format ------------------------------------------


def _jpeg_q95_tables() -> dict[int, list[int]]:
    """The quantisation tables Pillow writes at quality 95: content-independent."""
    buffer = BytesIO()
    Image.new("RGB", (16, 16), (90, 120, 200)).save(
        buffer, format="JPEG", quality=95, subsampling=0
    )
    with Image.open(BytesIO(buffer.getvalue())) as image:
        return {k: list(v) for k, v in image.quantization.items()}


@pytest.fixture
def mixed_formats(tmp_path: Path, jpeg_7x3_bytes: bytes) -> Path:
    """Six pages: three baked (.png, .jpg, .JPEG), three with no regions."""
    source_dir = tmp_path / "scans"
    tex = [world.texture(*SIZE, salt=i) for i in range(3)]
    _write_source(
        source_dir,
        [
            ("p1.png", world.encode(tex[0], "PNG")),
            ("p2.jpg", world.encode(tex[1], "JPEG")),
            ("p3.JPEG", world.encode(tex[2], "JPEG")),
            ("p4.png", world.encode(world.texture(40, 30, salt=9), "PNG")),
            ("p5.jpg", jpeg_7x3_bytes),
            ("p6.jpeg", world.encode(world.texture(24, 16, salt=5), "JPEG")),
        ],
    )
    with _new_project(source_dir) as project:
        for ordinal in range(3):
            page = project.pages()[ordinal]
            source = world.decode_rgb((source_dir / page.filename).read_bytes())
            _seed_inked(project, ordinal, source)
    return source_dir


def test_each_output_keeps_its_inputs_filename_and_image_format(mixed_formats: Path) -> None:
    output_dir = world.output_dir_for(mixed_formats)

    with _open(mixed_formats) as project:
        bake_chapter(project, output_dir)

    formats = {}
    for path in sorted(output_dir.iterdir()):
        with Image.open(path) as image:
            formats[path.name] = image.format
    assert formats == {
        "p1.png": "PNG",
        "p2.jpg": "JPEG",
        "p3.JPEG": "JPEG",
        "p4.png": "PNG",
        "p5.jpg": "JPEG",
        "p6.jpeg": "JPEG",
    }


@pytest.mark.parametrize("name", ["p2.jpg", "p3.JPEG"])
def test_a_baked_jpeg_is_written_at_quality_95_with_4_4_4_subsampling(
    mixed_formats: Path, name: str
) -> None:
    output_dir = world.output_dir_for(mixed_formats)

    with _open(mixed_formats) as project:
        bake_chapter(project, output_dir)

    with Image.open(output_dir / name) as image:
        assert image.format == "JPEG"
        assert image.mode == "RGB"
        assert image.size == SIZE
        assert JpegImagePlugin.get_sampling(image) == 0
        assert {k: list(v) for k, v in image.quantization.items()} == _jpeg_q95_tables()
    assert world.sha256_of(output_dir / name) != world.sha256_of(mixed_formats / name)


@pytest.mark.parametrize("name", ["p4.png", "p5.jpg", "p6.jpeg"])
def test_a_page_with_no_regions_is_written_as_the_source_files_bytes(
    mixed_formats: Path, name: str
) -> None:
    output_dir = world.output_dir_for(mixed_formats)

    with _open(mixed_formats) as project:
        bake_chapter(project, output_dir)

    assert world.sha256_of(output_dir / name) == world.sha256_of(mixed_formats / name)


def test_a_greyscale_png_page_is_baked_to_rgb(tmp_path: Path) -> None:
    # C-5: output mode is RGB for every baked page.
    source_dir = tmp_path / "scans"
    grey = world.texture(*SIZE)[..., 0]
    buffer = BytesIO()
    Image.fromarray(grey, "L").save(buffer, format="PNG")
    _write_source(source_dir, [("p1.png", buffer.getvalue())])
    output_dir = world.output_dir_for(source_dir)
    with _new_project(source_dir) as project:
        _seed_inked(project, 0, world.decode_rgb(buffer.getvalue()))
        bake_chapter(project, output_dir)

    with Image.open(output_dir / "p1.png") as image:
        assert (image.format, image.mode) == ("PNG", "RGB")


@pytest.mark.parametrize("suffix", [".PNG", ".Png"])
def test_a_baked_png_page_named_with_an_upper_or_mixed_case_suffix_is_written_as_png(
    tmp_path: Path, suffix: str
) -> None:
    # MT-173 AC-1: intake folds the suffix's case, so `p1.PNG` is a page, and the
    # bake must fold it too when choosing the format - else the page is written as
    # JPEG bytes under a `.PNG` name. One page per folder (C-3): a case-folding
    # filesystem cannot hold `p1.PNG` beside `p1.png`.
    name = f"p1{suffix}"
    source_dir = tmp_path / "scans"
    source_bytes = world.encode(world.texture(*SIZE), "PNG")
    _write_source(source_dir, [(name, source_bytes)])
    output_dir = world.output_dir_for(source_dir)
    with _new_project(source_dir) as project:
        _seed_inked(project, 0, world.decode_rgb(source_bytes))
        bake_chapter(project, output_dir)

    # The listing, not `output_dir / name`: on a case-folding filesystem only the
    # listing can show the name kept its case.
    assert [path.name for path in output_dir.iterdir()] == [name]
    with Image.open(output_dir / name) as image:
        assert (image.format, image.mode, image.size) == ("PNG", "RGB", SIZE)
    assert world.sha256_of(output_dir / name) != world.sha256_of(source_dir / name)


# -- C-5 row 2: regions but no cleaned image ----------------------------------


def test_a_page_with_regions_but_no_cleaned_image_is_its_source_bytes_and_is_counted(
    tmp_path: Path,
) -> None:
    source_dir = tmp_path / "scans"
    _write_source(
        source_dir,
        [(f"p{i}.png", world.encode(world.texture(*SIZE, salt=i), "PNG")) for i in (1, 2)],
    )
    output_dir = world.output_dir_for(source_dir)
    with _new_project(source_dir) as project:
        # Accepted lines with text: neither empty nor unreviewed, so the two
        # counts this case does not decide stay out of it.
        accepted = [Spec(proposed="HELLO", commit=("accepted", None))] * 2
        world.seed_page(project, 1, world.regions(2), accepted, cleaned=None)
        report = bake_chapter(project, output_dir)

    assert world.sha256_of(output_dir / "p2.png") == world.sha256_of(source_dir / "p2.png")
    assert report == BakeReport(
        pages_written=2, regions_empty=0, unreviewed_lines=0, pages_uncleaned=1
    )


def test_an_uncleaned_pages_proposed_lines_are_unreviewed_but_its_regions_are_not_empty(
    tmp_path: Path,
) -> None:
    # C-4 PO-6: `unreviewed_lines` counts every `proposed` line in the chapter;
    # `regions_empty` counts only regions on pages that were baked. p1 is baked
    # (1 proposed, 1 failed); p2 has regions and no cleaned image (2 proposed,
    # 1 failed). Counting p2's failed region as empty gives 2, not 1; leaving
    # p2's proposals out of `unreviewed_lines` gives 1, not 3.
    source_dir = tmp_path / "scans"
    _write_source(
        source_dir,
        [(f"p{i}.png", world.encode(world.texture(*SIZE, salt=i), "PNG")) for i in (1, 2)],
    )
    output_dir = world.output_dir_for(source_dir)
    with _new_project(source_dir) as project:
        source = world.decode_rgb((source_dir / "p1.png").read_bytes())
        baked_regions = world.regions(2)
        world.seed_page(
            project,
            0,
            baked_regions,
            [Spec(proposed="HELLO"), Spec(proposed="THERE", ocr_empty=True)],
            world.encode(world.cleaned_from(source, baked_regions), "PNG"),
        )
        world.seed_page(
            project,
            1,
            world.regions(3),
            [Spec(proposed="HELLO"), Spec(proposed="THERE"), Spec(ocr_empty=True)],
            cleaned=None,
        )
        report = bake_chapter(project, output_dir)

    assert world.sha256_of(output_dir / "p2.png") == world.sha256_of(source_dir / "p2.png")
    assert report == BakeReport(
        pages_written=2, regions_empty=1, unreviewed_lines=3, pages_uncleaned=1
    )


# -- AC-4: a bake that fails partway -------------------------------------------


_EIGHT = [f"p{i}.png" for i in range(1, 9)]


@pytest.fixture
def eight_pages(tmp_path: Path, png_bytes: Callable[..., bytes]) -> Path:
    """p1..p8; p2 is baked (regions, cleaned, ink), the rest have no regions.

    p2 and p7 are full-size textures (p7 so a test can give it regions); the
    others are tiny distinct sizes, so a page written under the wrong name is
    visible in its bytes.
    """
    source_dir = tmp_path / "scans"
    pages = [(n, png_bytes(7 + i, 3 + i)) for i, n in enumerate(_EIGHT)]
    pages[1] = ("p2.png", world.encode(world.texture(*SIZE, salt=2), "PNG"))
    pages[6] = ("p7.png", world.encode(world.texture(*SIZE, salt=7), "PNG"))
    _write_source(source_dir, pages)
    with _new_project(source_dir) as project:
        _seed_inked(project, 1, world.decode_rgb(pages[1][1]))
    return source_dir


def _reference_bytes(source_dir: Path, tmp_path: Path) -> dict[str, str]:
    """sha256 of every page of an unfailed bake of the same project."""
    reference = tmp_path / "reference_bake"
    with _open(source_dir) as project:
        bake_chapter(project, reference)
    return {n: world.sha256_of(reference / n) for n in _EIGHT}


def test_a_rename_that_fails_on_page_seven_leaves_no_partial_page_and_no_temp_file(
    eight_pages: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    # Deferred condition 1: a bake that writes p7.png straight to its final
    # name never calls os.replace, so nothing raises and this test is red.
    output_dir = world.output_dir_for(eight_pages)
    monkeypatch.setattr(os, "replace", _fail_replace_onto("p7.png"))

    with _open(eight_pages) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    assert world.contents(output_dir) == _EIGHT[:6]
    _assert_refused_for_the_injected_write(excinfo.value)


def test_the_pages_written_before_the_failure_are_whole(
    eight_pages: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    reference = _reference_bytes(eight_pages, tmp_path)
    output_dir = world.output_dir_for(eight_pages)
    monkeypatch.setattr(os, "replace", _fail_replace_onto("p7.png"))

    with _open(eight_pages) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    assert {n: world.sha256_of(output_dir / n) for n in _EIGHT[:6]} == {
        n: reference[n] for n in _EIGHT[:6]
    }
    _assert_refused_for_the_injected_write(excinfo.value)


def test_a_line_the_font_cannot_set_fails_the_bake_on_its_page_with_nothing_partial(
    eight_pages: Path,
) -> None:
    # C-4: MissingGlyph propagates, with AC-4's guarantees. Real, not injected.
    output_dir = world.output_dir_for(eight_pages)
    with _open(eight_pages) as project:
        source = world.decode_rgb((eight_pages / "p7.png").read_bytes())
        page_regions = world.regions(1)
        world.seed_page(
            project,
            6,
            page_regions,
            [Spec(proposed="こんにちは")],
            world.encode(world.cleaned_from(source, page_regions), "PNG"),
        )

    with _open(eight_pages) as project, pytest.raises(MissingGlyph):
        bake_chapter(project, output_dir)

    assert world.contents(output_dir) == _EIGHT[:6]


def test_a_failed_rename_onto_the_first_page_leaves_the_output_folder_empty(
    eight_pages: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    output_dir = world.output_dir_for(eight_pages)
    monkeypatch.setattr(os, "replace", _fail_replace_onto("p1.png"))

    with _open(eight_pages) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    assert world.contents(output_dir) == []
    _assert_refused_for_the_injected_write(excinfo.value)


# -- AC-5: the folder matches the chapter, not the last bake ------------------


def test_a_second_bake_removes_a_stale_page_and_replaces_rather_than_merges(
    four_inked: tuple[Path, list[str]], png_bytes: Callable[..., bytes]
) -> None:
    # Deferred condition 2: without C-6's emptying, the stale file survives.
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)
    reference = source_dir.parent / "reference_bake"
    with _open(source_dir) as project:
        bake_chapter(project, reference)
    expected = {n: world.sha256_of(reference / n) for n in names}
    output_dir.mkdir()
    (output_dir / "p9-from-a-previous-chapter.png").write_bytes(png_bytes(3, 3))
    (output_dir / "p1.png").write_bytes(b"stale bytes from a previous bake\n")

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)

    assert world.contents(output_dir) == sorted(names)
    assert {n: world.sha256_of(output_dir / n) for n in names} == expected


# -- MT-177: a scan that turns unreadable between intake and the bake ----------
#
# The seam is MT-175's (MT-177 C-5): `pathlib.Path.read_bytes` replaced so that
# it raises the given error for one named scan and calls the original for every
# other path, live only around the `bake_chapter` call - `world.sha256_of` and
# `world.contents` read the folder themselves. Opening a stored project reads
# no scan, so here nothing more is needed. The two errors are the shapes MT-175
# measured with real Windows locks, and nothing else.

#: The page every MT-177 bake case makes unreadable: not the first, so that a
#: bake that empties the folder and then reads has written pages to lose.
_LOCKED = "p3.png"

_BYTE_RANGE_LOCK = "byte-range-lock"
_SHARING_VIOLATION = "sharing-violation"


def _lock_error(shape: str, path: Path) -> PermissionError:
    """MT-175's two measured shapes: the byte-range lock carries no filename;
    the sharing violation carries the full path, so a message built from
    `str(error)` would show `[Errno 13]` and the path."""
    if shape == _BYTE_RANGE_LOCK:
        return PermissionError(13, "Permission denied")
    return PermissionError(13, "Permission denied", str(path))


def _fail_the_read_of(patch: pytest.MonkeyPatch, target: Path, error: OSError) -> None:
    """Make `target.read_bytes()` raise `error`; every other path reads as usual."""
    original = Path.read_bytes

    def read_bytes(self: Path) -> bytes:
        if self == target:
            raise error
        return original(self)

    patch.setattr(Path, "read_bytes", read_bytes)


@pytest.mark.parametrize("shape", [_BYTE_RANGE_LOCK, _SHARING_VIOLATION])
def test_a_scan_that_cannot_be_read_fails_the_bake_naming_it_with_the_systems_reason(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch, shape: str
) -> None:
    # MT-177 AC-1/AC-2, the bake's half of "the line": the message `main`
    # prints after `mangatl-run: `. Compared whole, so it is also "no errno, no
    # path, no class name".
    source_dir, _ = four_inked
    locked = source_dir / _LOCKED
    error = _lock_error(shape, locked)

    with _open(source_dir) as project, monkeypatch.context() as patch:
        _fail_the_read_of(patch, locked, error)
        with pytest.raises(UnreadablePage) as excinfo:
            bake_chapter(project, world.output_dir_for(source_dir))

    assert str(excinfo.value) == f"cannot read page {_LOCKED}: Permission denied"
    assert excinfo.value.filename == _LOCKED
    assert excinfo.value.__cause__ is error, "the system's error is not the refusal's cause"


def test_a_scan_whose_read_error_has_no_system_reason_fails_the_bake_with_the_errors_text(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-177 AC-1/C-1 (R-1), the reason rule's other half: an error with no
    # `strerror` gives its own text, never `None`. Compared whole.
    source_dir, _ = four_inked
    error = OSError("the disk said no")

    with _open(source_dir) as project, monkeypatch.context() as patch:
        _fail_the_read_of(patch, source_dir / _LOCKED, error)
        with pytest.raises(UnreadablePage) as excinfo:
            bake_chapter(project, world.output_dir_for(source_dir))

    assert str(excinfo.value) == f"cannot read page {_LOCKED}: the disk said no"
    assert excinfo.value.filename == _LOCKED
    assert excinfo.value.__cause__ is error, "the system's error is not the refusal's cause"


def test_a_bake_refused_for_an_unreadable_scan_leaves_the_previous_output_as_it_was(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-177 AC-1, the output folder's half. Any refusal of the second bake is
    # accepted here - the exception's type is the test above's business - so
    # that on code that empties the folder and then reads, this fails on the
    # folder and not on the type.
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    before = {n: world.sha256_of(output_dir / n) for n in world.contents(output_dir)}
    # Non-vacuous: there is a whole previous output to keep.
    assert sorted(before) == sorted(names), f"the first bake wrote {sorted(before)!r}"

    with _open(source_dir) as project, monkeypatch.context() as patch:
        _fail_the_read_of(
            patch, source_dir / _LOCKED, _lock_error(_SHARING_VIOLATION, source_dir / _LOCKED)
        )
        with pytest.raises((UnreadablePage, PermissionError)):
            bake_chapter(project, output_dir)

    after = {n: world.sha256_of(output_dir / n) for n in world.contents(output_dir)}
    assert after == before, "a bake refused for an unreadable scan changed the previous output"


def test_a_bake_refused_for_an_unreadable_scan_creates_no_output_folder(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-177 AC-2, the output folder's half: a chapter never baked has no
    # output folder, and a refused bake does not make one. Any refusal is
    # accepted, as above.
    source_dir, _ = four_inked
    output_dir = world.output_dir_for(source_dir)
    assert not output_dir.exists(), "the fixture already has an output folder"

    with _open(source_dir) as project, monkeypatch.context() as patch:
        _fail_the_read_of(
            patch, source_dir / _LOCKED, _lock_error(_BYTE_RANGE_LOCK, source_dir / _LOCKED)
        )
        with pytest.raises((UnreadablePage, PermissionError)):
            bake_chapter(project, output_dir)

    assert not output_dir.exists(), (
        f"a refused first bake left an output folder holding {world.contents(output_dir)!r}"
    )


def test_a_bake_reads_each_scan_exactly_once(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-177 C-1 (PO-2, option 1): every scan is read once, in reading order,
    # and the page is baked from those bytes. The only test here that tells
    # option 1 from option 2 (check every scan, then read each again). PASSES
    # ON ARRIVAL - today's bake reads each scan once, in its loop - and is
    # earned at GATES by DV-3 (the second read put back).
    source_dir, names = four_inked
    reads: list[Path] = []
    original = Path.read_bytes

    def counting_read_bytes(self: Path) -> bytes:
        if self.parent == source_dir:
            reads.append(self)
        return original(self)

    with _open(source_dir) as project, monkeypatch.context() as patch:
        patch.setattr(Path, "read_bytes", counting_read_bytes)
        bake_chapter(project, world.output_dir_for(source_dir))

    assert reads == [source_dir / n for n in names], f"the bake read the scans as {reads!r}"


# -- MT-178: an output folder the bake cannot empty or write ------------------
#
# The class is reached by name after the call (C-4's amendment): every case
# catches `Exception` and `_assert_output_not_writable` checks the type, so in
# RED each fails on the raw `OSError` the bake lets out, after the bake ran.
# The message is compared whole: it is the line `main` prints after
# `mangatl-run: `, so the comparison is also "no errno, no path, no class name".
#
# Seams (C-5): a held page through `shutil.rmtree`, replaced for the output
# folder only and live only around the call; a failed write through
# `os.replace`, as above; a file at the folder's path is real.

#: The sentence Windows gives for a file another process holds open (filing,
#: 2026-12-03; again with a second process and Paint, 2026-12-04). Settled.
_HELD_REASON = "The process cannot access the file because it is being used by another process"

#: AC-3's Windows sentence for `shutil.rmtree` on a file (measured, settled).
_NOT_A_FOLDER_ON_WINDOWS = "The directory name is invalid"


def _held_page_error(held: Path) -> PermissionError:
    """The measured shape of a held page meeting `shutil.rmtree`: `errno` 13,
    `winerror` 32, the sentence, and the held page's full path. `str()` of it
    carries `[WinError 32]` and the path, so a message built from `str` shows."""
    return PermissionError(13, _HELD_REASON, str(held), 32)


def _fail_the_emptying_of(patch: pytest.MonkeyPatch, output_dir: Path, error: OSError) -> None:
    """`shutil.rmtree(output_dir)` raises `error`, removing nothing; any other
    path is removed by the original."""
    original = shutil.rmtree

    def rmtree(path: str | Path, *args: object, **kwargs: object) -> None:
        if Path(path) == output_dir:
            raise error
        original(path, *args, **kwargs)

    patch.setattr(shutil, "rmtree", rmtree)


def _what_rmtree_says_for_a_file(scratch: Path) -> str:
    """The system's own reason for `shutil.rmtree` on a file, read here rather
    than written out, so the folder-line tests hold on any system (C-4)."""
    probe = scratch / "probe-not-a-folder"
    probe.write_bytes(b"a file, not a folder\n")
    try:
        shutil.rmtree(probe)
    except OSError as error:
        reason = error.strerror
    else:
        pytest.fail("shutil.rmtree removed a file without complaint")
    finally:
        probe.unlink(missing_ok=True)
    assert isinstance(reason, str) and reason, f"rmtree on a file gave no reason: {reason!r}"
    if sys.platform == "win32":
        # Without this, AC-3's Windows line is pinned only against itself.
        assert reason == _NOT_A_FOLDER_ON_WINDOWS
    return reason


def test_a_baked_page_that_cannot_be_removed_fails_the_bake_naming_it_with_the_systems_reason(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-178 AC-1, the bake's half: the page line, naming the held page from
    # the error's filename (inside the output folder), with `strerror`.
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    # Non-vacuous: there is a baked page to hold.
    assert world.contents(output_dir) == sorted(names)
    held = output_dir / "p3.png"
    error = _held_page_error(held)

    with _open(source_dir) as project, monkeypatch.context() as patch:
        _fail_the_emptying_of(patch, output_dir, error)
        with pytest.raises(Exception) as excinfo:
            bake_chapter(project, output_dir)

    _assert_output_not_writable(
        excinfo.value, f"cannot write output page p3.png: {_HELD_REASON}", held
    )
    assert excinfo.value.__cause__ is error, "the system's error is not the refusal's cause"


def test_an_emptying_failure_that_names_no_file_fails_the_bake_naming_the_folder(
    four_inked: tuple[Path, list[str]], monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-178 R-1: `shutil.rmtree` on a junction raises an error with no
    # `filename` and no `strerror`; the line names the folder, with the
    # error's own text, never a crash on the missing filename.
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    # Non-vacuous: a re-bake, so the output folder exists and must be emptied.
    assert world.contents(output_dir) == sorted(names)
    error = OSError("Cannot call rmtree on a symbolic link")
    assert error.filename is None and error.strerror is None

    with _open(source_dir) as project, monkeypatch.context() as patch:
        _fail_the_emptying_of(patch, output_dir, error)
        with pytest.raises(Exception) as excinfo:
            bake_chapter(project, output_dir)

    _assert_output_not_writable(
        excinfo.value,
        "cannot write output folder scans_en: Cannot call rmtree on a symbolic link",
        output_dir,
    )
    assert excinfo.value.__cause__ is error, "the system's error is not the refusal's cause"


def test_a_page_that_cannot_be_written_fails_the_bake_naming_the_page_not_the_temp_file(
    eight_pages: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-178 AC-2, the bake's half. The error names the `.part` file, as the
    # measured real failure does; the line names the page, from the loop.
    output_dir = world.output_dir_for(eight_pages)
    raised: list[OSError] = []

    def permission_denied(src: str | Path, dst: str | Path) -> OSError:
        raised.append(PermissionError(13, "Permission denied", str(src)))
        return raised[-1]

    monkeypatch.setattr(os, "replace", _fail_replace_onto("p7.png", permission_denied))

    with _open(eight_pages) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    assert len(raised) == 1 and Path(str(raised[0].filename)).name == "p7.png.part", raised
    assert world.contents(output_dir) == _EIGHT[:6]
    _assert_output_not_writable(
        excinfo.value, "cannot write output page p7.png: Permission denied", output_dir / "p7.png"
    )
    assert excinfo.value.__cause__ is raised[0], "the system's error is not the refusal's cause"


def test_a_file_at_the_output_folders_path_fails_the_bake_naming_the_folder(
    four_inked: tuple[Path, list[str]], tmp_path: Path
) -> None:
    # MT-178 AC-3, the bake's half. Real: no seam.
    source_dir, _ = four_inked
    output_dir = world.output_dir_for(source_dir)
    reason = _what_rmtree_says_for_a_file(tmp_path)
    output_dir.write_bytes(b"not the output folder\n")
    before = world.sha256_of(output_dir)

    with _open(source_dir) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    assert output_dir.is_file(), "the file at the output folder's path is gone"
    assert world.sha256_of(output_dir) == before, "the file at the output folder's path changed"
    _assert_output_not_writable(
        excinfo.value, f"cannot write output folder scans_en: {reason}", output_dir
    )
    assert isinstance(excinfo.value.__cause__, OSError), (
        f"the refusal's cause is {excinfo.value.__cause__!r}"
    )


def test_a_write_failure_with_no_system_reason_falls_back_to_the_errors_own_text(
    eight_pages: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    # MT-178 C-1, the reason rule's other half (MT-175's): an error with no
    # `strerror` gives its own text, never `None`. Compared whole.
    output_dir = world.output_dir_for(eight_pages)
    error = _InjectedWriteFailure("the disk said no")
    assert error.strerror is None
    monkeypatch.setattr(os, "replace", _fail_replace_onto("p7.png", lambda _s, _d: error))

    with _open(eight_pages) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    _assert_output_not_writable(
        excinfo.value, "cannot write output page p7.png: the disk said no", output_dir / "p7.png"
    )
    assert excinfo.value.__cause__ is error, "the system's error is not the refusal's cause"


# -- AC-6 and AC-8: empty regions, unreviewed lines, and the report ------------


@pytest.fixture
def reviewed_mix(tmp_path: Path) -> Path:
    """Three 160x120 pages, every region accounted for in the module table.

    p1: failed (ocr_empty, but WITH a proposal), whitespace-only proposal,
        edited to "", proposed "HELLO"            -> 3 empty, 2 unreviewed
    p2: four regions, OCR never ran (no line rows) -> 4 empty, 0 unreviewed
    p3: proposed, proposed, accepted, reverted     -> 0 empty, 2 unreviewed
    """
    source_dir = tmp_path / "scans"
    _write_source(
        source_dir,
        [(f"p{i}.png", world.encode(world.texture(*SIZE, salt=i), "PNG")) for i in (1, 2, 3)],
    )
    specs: list[list[Spec] | None] = [
        [
            Spec(proposed="HELLO", ocr_empty=True),
            Spec(proposed="   \t "),
            Spec(proposed="THERE", commit=("edited", "")),
            Spec(proposed="HELLO"),
        ],
        None,
        [
            Spec(proposed="HELLO"),
            Spec(proposed="THERE"),
            Spec(proposed="OK!", commit=("accepted", None)),
            Spec(proposed="NO", commit=("reverted", "NO")),
        ],
    ]
    with _new_project(source_dir) as project:
        for page, page_specs in zip(project.pages(), specs, strict=True):
            source = world.decode_rgb((source_dir / page.filename).read_bytes())
            page_regions = world.regions()
            world.seed_page(
                project,
                page.ordinal,
                page_regions,
                page_specs,
                world.encode(world.cleaned_from(source, page_regions), "PNG"),
            )
    return source_dir


def test_the_report_counts_empty_regions_and_unreviewed_lines_exactly(reviewed_mix: Path) -> None:
    # AC-6: failed, empty-after-strip and no-line regions are empty (3 + 4).
    # AC-8: only `proposed` lines are unreviewed (2 + 2) - the failed line on
    # p1 has a proposal and is NOT counted; the whitespace proposal IS (C-4
    # counts by status, and its status is `proposed`).
    output_dir = world.output_dir_for(reviewed_mix)

    with _open(reviewed_mix) as project:
        report = bake_chapter(project, output_dir)

    assert report == BakeReport(
        pages_written=3, regions_empty=7, unreviewed_lines=4, pages_uncleaned=0
    )


def test_an_empty_region_is_cleaned_and_left_without_ink(reviewed_mix: Path) -> None:
    # p1's first three regions are empty, the fourth is inked; p2 has no lines
    # at all. Inside every empty region's polygon the file is the CLEANED page
    # exactly; the failed line's proposal ("HELLO") is not drawn.
    output_dir = world.output_dir_for(reviewed_mix)

    with _open(reviewed_mix) as project:
        bake_chapter(project, output_dir)
        cleaned = {o: world.decode_rgb(project.read_cleaned(o) or b"") for o in (0, 1)}

    p1 = world.decode_rgb((output_dir / "p1.png").read_bytes())
    p2 = world.decode_rgb((output_dir / "p2.png").read_bytes())
    inked = []
    for (x0, y0, x1, y1), _ in world.REGION_GEOMETRY:
        inked.append(not np.array_equal(p1[y0:y1, x0:x1], cleaned[0][y0:y1, x0:x1]))
    assert inked == [False, False, False, True]
    assert np.array_equal(p2, cleaned[1])


def test_unreviewed_lines_do_not_stop_the_bake(reviewed_mix: Path) -> None:
    output_dir = world.output_dir_for(reviewed_mix)

    with _open(reviewed_mix) as project:
        bake_chapter(project, output_dir)

    assert world.contents(output_dir) == ["p1.png", "p2.png", "p3.png"]


# -- AC-7: the source folder is read, never written ----------------------------


def test_baking_touches_nothing_in_the_source_folder(four_inked: tuple[Path, list[str]]) -> None:
    source_dir, names = four_inked
    output_dir = world.output_dir_for(source_dir)
    before = world.snapshot(source_dir)
    assert sum(1 for v in before.values() if v is not None) == len(names)

    with _open(source_dir) as project:
        bake_chapter(project, output_dir)

    assert world.snapshot(source_dir) == before
    assert output_dir.parent == source_dir.parent, "the output folder is a sibling, not a child"


def test_a_bake_that_fails_partway_still_touches_nothing_in_the_source_folder(
    eight_pages: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    # The temp file lives in the OUTPUT folder, never beside the scans.
    output_dir = world.output_dir_for(eight_pages)
    before = world.snapshot(eight_pages)
    assert sum(1 for v in before.values() if v is not None) == len(_EIGHT)
    monkeypatch.setattr(os, "replace", _fail_replace_onto("p7.png"))

    with _open(eight_pages) as project, pytest.raises(Exception) as excinfo:
        bake_chapter(project, output_dir)

    assert world.snapshot(eight_pages) == before
    _assert_refused_for_the_injected_write(excinfo.value)


# -- MT-119 AC-2..AC-4: an excluded region is left as drawn ---------------------
#
# One 160x120 PNG page, two `box` regions side by side (`box`, so each set
# block's interior is its polygon - MT-123 - and the bake area is computable
# here without `bubble_interior`). A is included and carries "HELLO"; B is the
# region the user removes. Their inner strokes are 2 px apart, so A's and B's
# dilated erase masks SHARE a band two columns wide (x 59..60): the case C-3's
# "an included region's erased pixels are never restored" exists for.
#
# The oracle is `_bake_world`: the source is a texture, the stored cleaned page
# is `cleaned_from(source, <the regions the cleaner was handed>)` - flat white
# over their dilated masks, from `PINNED_DILATION_PX`, never from `erase_mask`.
# So "equals the source" and "equals the cleaned page" are different
# observations at every pixel of B's mask, and every one of them is checked.
#
# The bake area is read from the call itself: `bake_page` is wrapped (not
# replaced) in `mangatl.pipeline.bake`, which looks it up at call time, and the
# wrapper records the `cleaned` array and the `clip` it was handed.

_A_BOX = (6, 6, 60, 56)
_A_STROKES = ((20, 14, 26, 48), (55, 14, 59, 48))
_B_BOX = (60, 6, 120, 56)
_B_STROKES = ((61, 14, 65, 48), (90, 14, 96, 48))


def _ab_regions(b_excluded: bool) -> tuple[RawRegion, RawRegion]:
    a, b = (
        RawRegion(
            polygon=world.ring(*box),
            mask=world.mask_png(world.PAGE_W, world.PAGE_H, strokes),
            confidence=0.9,
            kind="box",
        )
        for box, strokes in ((_A_BOX, _A_STROKES), (_B_BOX, _B_STROKES))
    )
    return a, dataclasses.replace(b, excluded="user") if b_excluded else b


def _fill(ring: Sequence[tuple[int, int]]) -> NDArray[np.bool_]:
    filled = np.zeros((world.PAGE_H, world.PAGE_W), dtype=np.uint8)
    cv2.fillPoly(filled, [np.array(ring, dtype=np.int32)], 1)
    return filled.astype(bool)


def _geometry() -> dict[str, NDArray[np.bool_]]:
    """The pixel sets AC-2 names, computed from the pinned radius."""
    a, b = _ab_regions(b_excluded=False)
    dil_a = world.dilated_masks([a], SIZE)
    dil_b = world.dilated_masks([b], SIZE)
    poly_a, poly_b = _fill(a.polygon), _fill(b.polygon)
    return {
        # AC-2: "inside B's polygon and inside B's dilated erase mask, minus A's own".
        "restored": poly_b & dil_b & ~dil_a,
        # AC-2: "B's polygon minus A's bake contribution" (A's interior is its polygon).
        "b_only_area": poly_b & ~(dil_a | poly_a),
        "poly_b": poly_b,
        # The band both dilated masks cover (C-3, `## Out of scope`).
        "shared_band": dil_a & dil_b,
        "dil_a": dil_a,
    }


@dataclasses.dataclass(frozen=True)
class _Baked:
    source: NDArray[np.uint8]
    cleaned: NDArray[np.uint8]  # the stored cleaned page, decoded
    out: NDArray[np.uint8]  # the baked file, decoded
    clip: NDArray[np.bool_]  # the bake area `bake_page` was handed
    handed: NDArray[np.uint8]  # the page `bake_page` was handed
    report: BakeReport


def _bake_ab(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
    *,
    b_excluded: bool,
    cleaner_erased: str,
    b_text: str | None = None,
    a_text: str | None = "HELLO",
    only_a: bool = False,
    grey: bool = False,
) -> _Baked:
    """Seed one page with A and B (or A alone), bake it, and return what came out.

    `cleaner_erased` is `"AB"` (the page was cleaned with both - B removed
    after the clean) or `"A"` (cleaned with A alone - B removed before). It
    sets both the stored image and the stored `erased` set, which always
    agree, as `CleanStage` writes them.
    """
    tmp_path.mkdir(parents=True, exist_ok=True)
    a, b = _ab_regions(b_excluded)
    page_regions: list[RawRegion] = [a] if only_a else [a, b]
    texture = world.texture(*SIZE, salt=5)
    if grey:
        source_bytes = _encode_grey(texture[:, :, 0])
        source = np.stack([texture[:, :, 0]] * 3, axis=-1)
    else:
        source_bytes = world.encode(texture, "PNG")
        source = texture
    handed_to_cleaner = [a, b] if cleaner_erased == "AB" else [a]
    cleaned = world.cleaned_from(source, handed_to_cleaner)
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [("p1.png", source_bytes)])
    specs = [Spec(proposed=a_text)] + ([] if only_a else [Spec(proposed=b_text)])
    with _new_project(source_dir) as project:
        world.seed_page(
            project,
            0,
            page_regions,
            specs,
            world.encode(cleaned, "PNG"),
            erased=range(len(handed_to_cleaner)),
        )

    calls: list[tuple[NDArray[np.uint8], NDArray[np.bool_]]] = []

    def recording_bake_page(
        page: NDArray[np.uint8], blocks: Sequence[TypesetBlock], clip: NDArray[np.bool_]
    ) -> NDArray[np.uint8]:
        calls.append((page.copy(), clip.copy()))
        return bake_page(page, blocks, clip)  # the real one, imported above

    monkeypatch.setattr(bake_module, "bake_page", recording_bake_page)
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        report = bake_chapter(project, output_dir)

    assert len(calls) == 1, f"bake_page was called {len(calls)} times for one cleaned page"
    return _Baked(
        source=source,
        cleaned=cleaned,
        out=world.decode_rgb((output_dir / "p1.png").read_bytes()),
        clip=calls[0][1],
        handed=calls[0][0],
        report=report,
    )


def _encode_grey(grey: NDArray[np.uint8]) -> bytes:
    buffer = BytesIO()
    Image.fromarray(grey, "L").save(buffer, format="PNG")
    return buffer.getvalue()


def _mismatches(left: NDArray[np.uint8], right: NDArray[np.uint8], where: NDArray[np.bool_]) -> int:
    """How many pixels of `where` differ between the two pages - one count,
    asserted once, so a failure says how much of the area is wrong."""
    return int(np.any(left[where] != right[where], axis=-1).sum())


def test_the_fixture_makes_the_cleaned_page_differ_from_the_source_over_bs_mask() -> None:
    """The control every pixel assertion below rests on: over the set AC-2
    names, a page cleaned with A and B differs from the source at EVERY pixel,
    so "equals the source" cannot be satisfied by the cleaned page. And the
    set, and the shared band, are not empty."""
    geometry = _geometry()
    a, b = _ab_regions(b_excluded=False)
    source = world.texture(*SIZE, salt=5)
    cleaned = world.cleaned_from(source, [a, b])
    restored = geometry["restored"]

    assert int(restored.sum()) > 300, int(restored.sum())
    assert int(geometry["shared_band"].sum()) > 50, int(geometry["shared_band"].sum())
    assert not (geometry["shared_band"] & geometry["restored"]).any()
    assert _mismatches(cleaned, source, restored) == int(restored.sum())


def test_a_region_removed_after_the_clean_has_the_source_pasted_back_over_its_erased_area(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2**: B is excluded and the stored image erased it (`erased` is
    `{A, B}`). Every pixel inside B's polygon and B's dilated mask, minus A's
    own dilated mask, is the SOURCE's - not the flat white the cleaner left.
    B carries a proposal, so a bake that still typeset an excluded region
    puts ink here too."""
    restored = _geometry()["restored"]

    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=True, cleaner_erased="AB", b_text="THERE")

    wrong = _mismatches(baked.out, baked.source, restored)
    assert wrong == 0, (
        f"{wrong} of {int(restored.sum())} pixels of the removed region's erased area"
        " are not the source's; AC-2 says the source is pasted back over them"
    )


def test_a_region_removed_after_the_clean_is_outside_the_bake_area(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2**'s second half: the bake area handed to `bake_page` is `False`
    over B's polygon except where A's own mask or polygon reaches."""
    b_only = _geometry()["b_only_area"]

    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=True, cleaner_erased="AB", b_text="THERE")

    inside = int((baked.clip & b_only).sum())
    assert inside == 0, (
        f"the bake area covers {inside} of {int(b_only.sum())} pixels of the removed"
        " region's polygon; AC-2 says it covers none outside A's contribution"
    )


def test_an_included_region_in_bs_place_keeps_the_cleaned_page_and_the_bake_area(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2**'s control: the same page with B INCLUDED (no proposal) bakes
    the cleaned page's flat white over B's erased area, and the bake area is
    `True` over all of B's polygon - so the two assertions above are about
    exclusion, not about this page."""
    geometry = _geometry()

    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=False, cleaner_erased="AB")

    assert _mismatches(baked.out, baked.cleaned, geometry["restored"]) == 0
    assert _mismatches(baked.out, baked.source, geometry["restored"]) == int(
        geometry["restored"].sum()
    )
    assert bool(baked.clip[geometry["poly_b"]].all()), "the bake area misses an included polygon"


def test_a_region_removed_before_the_clean_shows_the_source_with_nothing_to_paste(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-3**: B was excluded BEFORE the clean (`erased` is `{A}`), so the
    stored image never touched it. The same pixels of B are the source's, and
    the page `bake_page` is handed is the stored cleaned page exactly - there
    was nothing erased to put back. Under DV-1 (paste-back made the identity)
    this test stays green: it is the path that never needed one."""
    restored = _geometry()["restored"]

    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=True, cleaner_erased="A", b_text="THERE")

    assert _mismatches(baked.out, baked.source, restored) == 0
    assert np.array_equal(baked.handed, baked.cleaned)


def _bake_a_alone(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> _Baked:
    """The control bake both paths must meet: the page with B not there at
    all - a cleaned image that already carries the source over B."""
    return _bake_ab(
        tmp_path / "alone", monkeypatch, b_excluded=False, cleaner_erased="A", only_a=True
    )


def test_a_region_removed_before_the_clean_bakes_to_the_page_without_it(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-3**'s "the baked page equals the control bake of a cleaned image
    that already carried the source there": the whole file, pixel for pixel.
    Green under DV-1 as well - nothing was erased, so nothing is put back."""
    before = _bake_ab(
        tmp_path / "before", monkeypatch, b_excluded=True, cleaner_erased="A", b_text="THERE"
    )
    alone = _bake_a_alone(tmp_path, monkeypatch)

    assert np.array_equal(before.out, alone.out), (
        f"{_mismatches(before.out, alone.out, np.ones(SIZE[::-1], dtype=bool))} pixels differ"
        " from the page with the removed region never there"
    )


def test_a_region_removed_after_the_clean_bakes_to_the_page_without_it(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-2** meeting AC-3: erased and pasted back, the page is the same file
    as one whose removed region was never erased - the paste-back puts back
    exactly what the cleaner took, no more (A's band) and no less."""
    after = _bake_ab(
        tmp_path / "after", monkeypatch, b_excluded=True, cleaner_erased="AB", b_text="THERE"
    )
    alone = _bake_a_alone(tmp_path, monkeypatch)

    assert np.array_equal(after.out, alone.out), (
        f"{_mismatches(after.out, alone.out, np.ones(SIZE[::-1], dtype=bool))} pixels differ"
        " from the page with the removed region never there"
    )


def test_an_included_regions_erased_pixels_are_never_restored_even_in_a_shared_band(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-3 and `## Out of scope`: "Pasting back over an included region's
    pixels, ever - even inside an excluded region's band". A's and B's dilated
    masks share two columns; there, and over all of A's mask, the baked page
    is the CLEANED page. A has no proposal, so no ink can land there either."""
    geometry = _geometry()

    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=True, cleaner_erased="AB", a_text=None)

    wrong = _mismatches(baked.out, baked.cleaned, geometry["dil_a"])
    assert wrong == 0, (
        f"{wrong} pixels of the included region's erased area are not the cleaned page;"
        f" {_mismatches(baked.out, baked.source, geometry['shared_band'])} of the"
        f" {int(geometry['shared_band'].sum())} shared-band pixels equal the source"
    )


def test_a_greyscale_page_has_its_grey_source_pasted_back_as_rgb(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """C-3: `_bake` decodes the source with `.convert("RGB")`, because a
    greyscale scan has to match the cleaned page's shape. The pasted pixels are
    the grey value in all three channels."""
    restored = _geometry()["restored"]

    baked = _bake_ab(
        tmp_path, monkeypatch, b_excluded=True, cleaner_erased="AB", b_text="THERE", grey=True
    )

    assert _mismatches(baked.out, baked.source, restored) == 0


def test_an_excluded_region_is_not_counted_as_a_region_left_without_text(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-4**: B excluded and without a proposal is not "left without text"
    - it is left as drawn. A is set, so nothing on the page is empty."""
    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=True, cleaner_erased="AB")

    assert baked.report.regions_empty == 0, (
        f"regions_empty is {baked.report.regions_empty}; AC-4 says an excluded region"
        " is not counted"
    )


def test_the_same_region_included_and_without_a_proposal_is_counted_empty(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**AC-4**'s control: B included, no proposal - one empty region."""
    baked = _bake_ab(tmp_path, monkeypatch, b_excluded=False, cleaner_erased="AB")

    assert baked.report.regions_empty == 1


# -- MT-152 AC-5, AC-6: the bake restores the same grown mask the clean erased ----
#
# One 160x120 white page with one black 20x30 glyph; the one `box` region's mask
# covers the glyph's top 60 % (rows 40..57 of 40..69) and 3 px of paper. The
# page is cleaned through the REAL `clean_page_image`, with an inverting fake
# session, so the stored cleaned page differs from the source at every pixel
# the clean erased and nowhere else. The grown mask is built here from the
# rectangles and the pinned radius - never from `erase_mask`.
#
# The glyph constants are set on `mangatl.clean.mask` (C-6's provisional
# values; `raising=False`, so the file runs before GREEN adds them). The bake
# reads them there at call time, as the clean does (MT-152 C-1).

_GLYPH_CONSTANTS = {
    "GLYPH_INK_GREY": 128,
    "GLYPH_MAX_SIDE_PX": 80,
    "GLYPH_RING_PX": 2,
    "GLYPH_PAPER_GREY": 200,
    "GLYPH_PAPER_RING_FRACTION": 0.8,
}
_CUT_GLYPH = (70, 40, 90, 70)
_CUT_MASK = (67, 37, 93, 58)
_CUT_BOX = (60, 30, 100, 80)


class _InvertingSession:
    """An `InpaintSession` returning `255 - 255 * image` in model scale: every
    pixel it is handed comes back different (`255 - v == v` has no integer
    solution), so the cleaned page differs from the source exactly where the
    cleaner erased."""

    def run(self, image: NDArray[np.float32], mask: NDArray[np.float32]) -> NDArray[np.float32]:
        return (255.0 - 255.0 * image).astype(np.float32)

    def get_providers(self) -> Sequence[str]:
        return ["CPUExecutionProvider"]


def _cut_glyph_source() -> NDArray[np.uint8]:
    source = np.full((world.PAGE_H, world.PAGE_W, 3), 255, dtype=np.uint8)
    x0, y0, x1, y1 = _CUT_GLYPH
    source[y0:y1, x0:x1] = 0
    return source


def _cut_glyph_grown() -> NDArray[np.bool_]:
    """`(mask | whole glyph)` dilated by `PINNED_DILATION_PX`: MT-152 AC-1's mask."""
    grown = np.zeros((world.PAGE_H, world.PAGE_W), dtype=np.uint8)
    for x0, y0, x1, y1 in (_CUT_GLYPH, _CUT_MASK):
        grown[y0:y1, x0:x1] = 1
    side = 2 * world.PINNED_DILATION_PX + 1
    disk = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(cv2.dilate(grown, disk), dtype=bool)


def _cut_glyph_region() -> RawRegion:
    return RawRegion(
        polygon=world.ring(*_CUT_BOX),
        mask=world.mask_png(world.PAGE_W, world.PAGE_H, [_CUT_MASK]),
        confidence=0.9,
        kind="box",
    )


@dataclasses.dataclass(frozen=True)
class _CutGlyphBake:
    source: NDArray[np.uint8]
    cleaned: NDArray[np.uint8]  # what `clean_page_image` stored, decoded
    out: NDArray[np.uint8]  # the baked file, decoded


def _bake_cut_glyph(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, excluded: bool
) -> _CutGlyphBake:
    """Clean the page with the region included, then store it - excluded after
    the clean, or still included - with no proposal, and bake the chapter."""
    for name, value in _GLYPH_CONSTANTS.items():
        monkeypatch.setattr(mask_module, name, value, raising=False)
    monkeypatch.setattr(inpaint_module, "FLAT_MAX_SPREAD", -1, raising=False)  # MT-153 C-5
    source = _cut_glyph_source()
    source_bytes = world.encode(source, "PNG")
    region = _cut_glyph_region()
    cleaned_bytes = clean_page_image(_InvertingSession(), source_bytes, [region])
    stored = dataclasses.replace(region, excluded="user") if excluded else region
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [("p1.png", source_bytes)])
    with _new_project(source_dir) as project:
        world.seed_page(project, 0, [stored], [Spec()], cleaned_bytes, erased=range(1))
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    return _CutGlyphBake(
        source=source,
        cleaned=world.decode_rgb(cleaned_bytes),
        out=world.decode_rgb((output_dir / "p1.png").read_bytes()),
    )


def test_the_cut_glyph_page_is_cleaned_over_the_whole_grown_mask_and_nowhere_else(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """The control AC-5 and AC-6 rest on (MT-152): the stored cleaned page
    differs from the source at EVERY pixel of the grown mask - the glyph's
    unmasked lower part included - and at none outside it. So "equals the
    source" and "equals the cleaned page" are different observations on every
    grown pixel."""
    grown = _cut_glyph_grown()

    baked = _bake_cut_glyph(tmp_path, monkeypatch, excluded=False)

    differs = np.any(baked.cleaned != baked.source, axis=-1)
    missing, extra = int((grown & ~differs).sum()), int((differs & ~grown).sum())
    assert (missing, extra) == (0, 0), (
        f"{missing} of {int(grown.sum())} grown pixels were not erased by clean_page_image"
        f" and {extra} outside the grown mask were"
    )


def test_a_region_excluded_after_the_clean_has_the_source_put_back_over_its_grown_mask(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-152 AC-5**: cleaned with the region, then excluded, the baked page
    equals the source on every pixel of the grown mask - the grown part of the
    glyph included, because `_restore_excluded` computes the same grown mask
    from the same scan. Nothing else on the page was touched, so the whole
    baked page is the source.

    The Given is checked first: the stored page erased the whole grown mask.
    Without it the assertion below holds trivially - a clean that never grew
    leaves nothing grown for the restore to miss."""
    grown = _cut_glyph_grown()

    baked = _bake_cut_glyph(tmp_path, monkeypatch, excluded=True)

    erased = int(np.any(baked.cleaned != baked.source, axis=-1)[grown].sum())
    assert erased == int(grown.sum()), (
        f"the Given: clean_page_image erased {erased} of {int(grown.sum())} grown pixels"
    )
    wrong = _mismatches(baked.out, baked.source, grown)
    assert wrong == 0, (
        f"{wrong} of {int(grown.sum())} pixels of the grown erase mask are not the source's"
        " after the region was excluded; the restore must use the grown mask"
    )
    everywhere = np.ones((world.PAGE_H, world.PAGE_W), dtype=bool)
    assert _mismatches(baked.out, baked.source, everywhere) == 0


def test_a_region_still_included_keeps_the_cleaned_page_over_its_grown_mask(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-152 AC-6**: cleaned and baked with the region included, the baked
    page equals the CLEANED page on the grown pixels, and differs from the
    source on every one of them: no part of the glyph is put back."""
    grown = _cut_glyph_grown()

    baked = _bake_cut_glyph(tmp_path, monkeypatch, excluded=False)

    assert _mismatches(baked.out, baked.cleaned, grown) == 0, (
        "the baked page is not the cleaned page over the grown mask"
    )
    still_source = int(grown.sum()) - _mismatches(baked.out, baked.source, grown)
    assert still_source == 0, (
        f"{still_source} of {int(grown.sum())} grown pixels are the source's on the baked"
        " page; the glyph was put back, or never erased"
    )


# -- MT-152 R-1: the restore subtracts the included regions' GROWN mask ---------
#
# The cut-glyph page with a second `box` region B below A, whose mask covers the
# glyph's unmasked lower part (rows 64..69) and paper under it. Both are handed
# to the clean, so the clean erases the whole glyph; B is then excluded. B's own
# grown mask covers the whole glyph too, so the restore must subtract A's GROWN
# mask - A's mask alone, ungrown, leaves the glyph's lower part in the paste and
# A's erased glyph is put back.

_CUT_MASK_B = (72, 64, 88, 78)
_CUT_BOX_B = (64, 60, 96, 100)


def _dilated(rects: Sequence[tuple[int, int, int, int]]) -> NDArray[np.bool_]:
    """The union of `rects` dilated by `PINNED_DILATION_PX`, never `erase_mask`."""
    filled = np.zeros((world.PAGE_H, world.PAGE_W), dtype=np.uint8)
    for x0, y0, x1, y1 in rects:
        filled[y0:y1, x0:x1] = 1
    side = 2 * world.PINNED_DILATION_PX + 1
    disk = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(cv2.dilate(filled, disk), dtype=bool)


def test_a_region_excluded_after_the_clean_never_restores_a_glyph_an_included_region_grew_over(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-152 R-1** (C-3, C-5): A cuts the glyph, B covers its lower part;
    both are cleaned, B is excluded after the clean. The baked page equals the
    CLEANED page on every pixel of A's grown mask: what is subtracted from B's
    paste is the included regions' grown mask, from the same scan, not their
    ungrown one.

    The Given is checked first: the clean erased the whole of A's grown mask,
    and B's grown mask reaches pixels of A's grown mask that A's ungrown mask
    does not cover - the pixels an ungrown subtraction would put back."""
    for name, value in _GLYPH_CONSTANTS.items():
        monkeypatch.setattr(mask_module, name, value, raising=False)
    monkeypatch.setattr(inpaint_module, "FLAT_MAX_SPREAD", -1, raising=False)  # MT-153 C-5
    a_grown = _cut_glyph_grown()
    a_ungrown = _dilated([_CUT_MASK])
    b_grown = _dilated([_CUT_MASK_B, _CUT_GLYPH])
    source = _cut_glyph_source()
    source_bytes = world.encode(source, "PNG")
    region_a = _cut_glyph_region()
    region_b = RawRegion(
        polygon=world.ring(*_CUT_BOX_B),
        mask=world.mask_png(world.PAGE_W, world.PAGE_H, [_CUT_MASK_B]),
        confidence=0.9,
        kind="box",
    )
    cleaned_bytes = clean_page_image(_InvertingSession(), source_bytes, [region_a, region_b])
    cleaned = world.decode_rgb(cleaned_bytes)

    erased = int(np.any(cleaned != source, axis=-1)[a_grown].sum())
    assert erased == int(a_grown.sum()), (
        f"the Given: clean_page_image erased {erased} of {int(a_grown.sum())} of A's grown pixels"
    )
    at_stake = int((b_grown & a_grown & ~a_ungrown).sum())
    assert at_stake > 0, "the Given: B's grown mask reaches none of A's grown part"

    stored_b = dataclasses.replace(region_b, excluded="user")
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [("p1.png", source_bytes)])
    with _new_project(source_dir) as project:
        world.seed_page(
            project, 0, [region_a, stored_b], [Spec(), Spec()], cleaned_bytes, erased=range(2)
        )
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    out = world.decode_rgb((output_dir / "p1.png").read_bytes())

    wrong = _mismatches(out, cleaned, a_grown)
    assert wrong == 0, (
        f"{wrong} of {int(a_grown.sum())} pixels of included region A's grown erase mask"
        f" are not the cleaned page's after B was excluded ({at_stake} lie in A's grown"
        " part only); the restore must subtract the included regions' grown mask"
    )


# -- MT-168 AC-7, AC-10: a dash two regions held is restored by what stays included --
#
# A 120x240 white page with MT-168 AC-1's stroke: 3 px wide, 173 long (x 60..62,
# rows 30..202). Region T's mask covers its top 20 px, region B's its bottom
# 20 px, each with 3 px of paper round it. Both are handed to the REAL
# `clean_page_image` with the inverting fake session, so the stored cleaned page
# differs from the source at every pixel the clean erased and nowhere else.
# Every expected set is built here from the rectangles and the pinned radius -
# never from `erase_mask` - as `_bake_cut_glyph` does for MT-152.
#
# The glyph constants and `DASH_MAX_WIDTH_PX` are set on `mangatl.clean.mask`
# (`raising=False` for the dash limit, which GREEN adds); the bake reads them
# there at call time, as the clean does (MT-168 C-1).

_DASH_W, _DASH_H = 120, 240
_DASH_SIZE = (_DASH_W, _DASH_H)
_DASH_CONSTANTS = {**_GLYPH_CONSTANTS, "GLYPH_MAX_SIDE_PX": 71, "DASH_MAX_WIDTH_PX": 8}
_DASH_STROKE = (60, 30, 63, 203)
_DASH_MASK_T = (57, 27, 66, 50)
_DASH_MASK_B = (57, 183, 66, 206)
_DASH_BOX_T = (50, 20, 76, 56)
_DASH_BOX_B = (50, 178, 76, 212)


def _dash_dilated(rects: Sequence[tuple[int, int, int, int]]) -> NDArray[np.bool_]:
    """The union of `rects` on the dash page dilated by `PINNED_DILATION_PX`."""
    filled = np.zeros((_DASH_H, _DASH_W), dtype=np.uint8)
    for x0, y0, x1, y1 in rects:
        filled[y0:y1, x0:x1] = 1
    side = 2 * world.PINNED_DILATION_PX + 1
    disk = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (side, side))
    return np.asarray(cv2.dilate(filled, disk), dtype=bool)


def _dash_rect(rect: tuple[int, int, int, int]) -> NDArray[np.bool_]:
    x0, y0, x1, y1 = rect
    mask = np.zeros((_DASH_H, _DASH_W), dtype=bool)
    mask[y0:y1, x0:x1] = True
    return mask


def _dash_region(box: tuple[int, int, int, int], rect: tuple[int, int, int, int]) -> RawRegion:
    return RawRegion(
        polygon=world.ring(*box),
        mask=world.mask_png(_DASH_W, _DASH_H, [rect]),
        confidence=0.9,
        kind="box",
    )


@dataclasses.dataclass(frozen=True)
class _DashBake:
    source: NDArray[np.uint8]
    cleaned: NDArray[np.uint8]  # what `clean_page_image` stored, decoded
    out: NDArray[np.uint8]  # the baked file, decoded
    grown: NDArray[np.bool_]  # (T | B | the whole stroke) dilated: AC-1's mask
    stroke: NDArray[np.bool_]


def _bake_dash(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, excluded: Sequence[str]
) -> _DashBake:
    """Clean the dash page with T and B both included, then store them - the
    ones named in `excluded` ("T", "B") excluded after the clean - with no
    proposal, and bake the chapter."""
    for name, value in _DASH_CONSTANTS.items():
        monkeypatch.setattr(mask_module, name, value, raising=False)
    monkeypatch.setattr(inpaint_module, "FLAT_MAX_SPREAD", -1, raising=False)  # MT-153 C-5
    source = np.full((_DASH_H, _DASH_W, 3), 255, dtype=np.uint8)
    x0, y0, x1, y1 = _DASH_STROKE
    source[y0:y1, x0:x1] = 0
    source_bytes = world.encode(source, "PNG")
    regions = {
        "T": _dash_region(_DASH_BOX_T, _DASH_MASK_T),
        "B": _dash_region(_DASH_BOX_B, _DASH_MASK_B),
    }
    cleaned_bytes = clean_page_image(_InvertingSession(), source_bytes, list(regions.values()))
    stored = [
        dataclasses.replace(region, excluded="user") if key in excluded else region
        for key, region in regions.items()
    ]
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [("p1.png", source_bytes)])
    with _new_project(source_dir) as project:
        world.seed_page(project, 0, stored, [Spec(), Spec()], cleaned_bytes, erased=range(2))
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    return _DashBake(
        source=source,
        cleaned=world.decode_rgb(cleaned_bytes),
        out=world.decode_rgb((output_dir / "p1.png").read_bytes()),
        grown=_dash_dilated([_DASH_MASK_T, _DASH_MASK_B, _DASH_STROKE]),
        stroke=_dash_rect(_DASH_STROKE),
    )


def _assert_cleaned_over_the_grown_mask(baked: _DashBake) -> None:
    """The Given AC-7 and AC-10 rest on: the stored page differs from the source
    at EVERY pixel of the grown mask - the stroke's unmasked middle included -
    and at none outside it. Without it "equals the source" holds trivially."""
    differs = np.any(baked.cleaned != baked.source, axis=-1)
    missing = int((baked.grown & ~differs).sum())
    extra = int((differs & ~baked.grown).sum())
    assert (missing, extra) == (0, 0), (
        f"the Given: {missing} of {int(baked.grown.sum())} pixels of (T | B | stroke) dilated"
        f" were not erased by clean_page_image, and {extra} outside it were; the clean must"
        " erase a stroke covered at both ends whole (MT-168 AC-1)"
    )


def test_the_dash_page_is_cleaned_over_the_whole_stroke_and_nowhere_else(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """The control AC-7 and AC-10 rest on, on its own: cleaned with T and B, the
    stored page differs from the source on every pixel of the masks and the
    whole stroke, dilated, and nowhere else."""
    baked = _bake_dash(tmp_path, monkeypatch, excluded=())

    _assert_cleaned_over_the_grown_mask(baked)


def test_a_dash_both_regions_keep_stays_erased_on_the_baked_page(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-168 AC-7, included**: cleaned and baked with T and B both included,
    the baked page equals the CLEANED page on every stroke pixel, and none of
    them is the source's: the stroke stays erased."""
    baked = _bake_dash(tmp_path, monkeypatch, excluded=())

    assert _mismatches(baked.out, baked.cleaned, baked.stroke) == 0, (
        "the baked page is not the cleaned page on the stroke"
    )
    still_source = int(baked.stroke.sum()) - _mismatches(baked.out, baked.source, baked.stroke)
    assert still_source == 0, (
        f"{still_source} of {int(baked.stroke.sum())} stroke pixels are the source's on the baked"
        " page; the stroke was put back, or never erased"
    )


def test_a_dash_whose_two_regions_are_both_excluded_after_the_clean_is_restored_whole(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-168 AC-7, excluded**: cleaned with T and B, both then excluded; the
    baked page equals the source on every pixel of the grown mask, the whole
    stroke included - not only the two ends each region's own mask would grow
    (C-4: on p082 that rule restored 179 of 515). Nothing else was touched, so
    the whole baked page is the source. The Given first."""
    baked = _bake_dash(tmp_path, monkeypatch, excluded=("T", "B"))

    _assert_cleaned_over_the_grown_mask(baked)
    stroke_wrong = _mismatches(baked.out, baked.source, baked.stroke)
    assert stroke_wrong == 0, (
        f"{stroke_wrong} of {int(baked.stroke.sum())} stroke pixels are not the source's after"
        " both regions were excluded; the paste must be the mask the cleaner used"
    )
    wrong = _mismatches(baked.out, baked.source, baked.grown)
    assert wrong == 0, f"{wrong} of {int(baked.grown.sum())} grown pixels are not the source's"
    everywhere = np.ones((_DASH_H, _DASH_W), dtype=bool)
    assert _mismatches(baked.out, baked.source, everywhere) == 0


@pytest.mark.parametrize(
    ("dropped", "kept_mask"), [("B", _DASH_MASK_T), ("T", _DASH_MASK_B)], ids=["bottom", "top"]
)
def test_with_one_of_the_two_regions_excluded_the_bake_erases_what_the_kept_region_alone_would(
    dropped: str,
    kept_mask: tuple[int, int, int, int],
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """**MT-168 AC-10** (PO-1): cleaned with T and B, one then excluded (the
    bottom, as the criterion says; the top as its mirror). The baked page equals
    the CLEANED page on every pixel of `erase_mask([kept], size, page)` - the
    kept mask dilated, since one region covers one end and grows nothing - and
    the SOURCE on every other pixel of the grown mask: the excluded region's mask
    and the stroke beyond the kept region's own mask. The Given first."""
    keep = _dash_dilated([kept_mask])

    baked = _bake_dash(tmp_path, monkeypatch, excluded=(dropped,))

    _assert_cleaned_over_the_grown_mask(baked)
    restore = baked.grown & ~keep
    stroke_back = baked.stroke & restore
    assert int(stroke_back.sum()) > 0 and bool((baked.stroke & keep).any()), (
        "the Given: the stroke lies both under the kept mask and beyond it"
    )
    kept_wrong = _mismatches(baked.out, baked.cleaned, keep)
    assert kept_wrong == 0, (
        f"{kept_wrong} of {int(keep.sum())} pixels of the kept region's mask are not the cleaned"
        " page's; what the included region alone would erase stays erased"
    )
    stroke_wrong = _mismatches(baked.out, baked.source, stroke_back)
    assert stroke_wrong == 0, (
        f"{stroke_wrong} of {int(stroke_back.sum())} stroke pixels beyond the kept region's mask"
        f" are not the source's after {dropped} was excluded"
    )
    wrong = _mismatches(baked.out, baked.source, restore)
    assert wrong == 0, (
        f"{wrong} of {int(restore.sum())} grown pixels outside the kept mask are not the source's"
    )


# -- MT-188 AC-7: the ruby the rule took is put back whole when its region is excluded --
#
# C-5's AC-1 page (`_own_glyph_world.ac1`: a 400 x 400 balloon on paper, a
# column, and three ruby blocks the region's mask cuts 4 columns into), cleaned
# through the REAL `clean_page_image` with `_InvertingSession`, at the SHIPPED
# `GLYPH_*` constants and the rule's shipped values (nothing in `mangatl.clean.mask`
# is set). `FLAT_MAX_SPREAD = -1` (MT-153 C-5) switches the flat fill off, so the
# taken component goes to the inverting session and the stored cleaned page
# differs from the source on every pixel the clean erased and nowhere else (C-4
# says which: this is the session whose output differs from paper). The mask the
# rule makes, `(mask | ruby)` dilated, is built by hand in `_own_glyph_world`,
# never from `erase_mask`.
#
# Each test asserts the Given first (C-4): the clean erased every pixel of that
# mask, the ruby's uncut part included. Without it "equals the source" holds on
# the ruby whether or not the cleaner ever erased it.


@dataclasses.dataclass(frozen=True)
class _RubyBake:
    source: NDArray[np.uint8]
    cleaned: NDArray[np.uint8]
    out: NDArray[np.uint8]


def _bake_ruby(tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, excluded: bool) -> _RubyBake:
    """Clean AC-1's page with its region included, store the region - excluded
    after the clean, or still included - with no proposal, and bake."""
    monkeypatch.setattr(inpaint_module, "FLAT_MAX_SPREAD", -1)  # MT-153 C-5
    page = own.ac1()
    source = page.rgb
    source_bytes = world.encode(source, "PNG")
    region = dataclasses.replace(own.region(page), kind="box")
    cleaned_bytes = clean_page_image(_InvertingSession(), source_bytes, [region])
    stored = dataclasses.replace(region, excluded="user") if excluded else region
    source_dir = tmp_path / "scans"
    _write_source(source_dir, [("p1.png", source_bytes)])
    with _new_project(source_dir) as project:
        world.seed_page(project, 0, [stored], [Spec()], cleaned_bytes, erased=range(1))
    output_dir = world.output_dir_for(source_dir)
    with _open(source_dir) as project:
        bake_chapter(project, output_dir)
    return _RubyBake(
        source=source,
        cleaned=world.decode_rgb(cleaned_bytes),
        out=world.decode_rgb((output_dir / "p1.png").read_bytes()),
    )


def _assert_the_rule_erased_the_whole_ruby(baked: _RubyBake) -> NDArray[np.bool_]:
    """C-4's Given: the stored cleaned page differs from the source on every
    pixel of the rule's mask, the ruby's uncut part included. Returns the mask."""
    ruled = own.ac1().ruled
    differs = np.any(baked.cleaned != baked.source, axis=-1)
    missing, extra = int((ruled & ~differs).sum()), int((differs & ~ruled).sum())
    assert (missing, extra) == (0, 0), (
        f"the Given: {missing} of {int(ruled.sum())} px of the rule's mask - the whole ruby"
        f" and the region's mask, dilated - were not erased by clean_page_image, and {extra}"
        " outside it were"
    )
    return ruled


def test_the_ruby_page_is_cleaned_over_the_whole_ruby_and_nowhere_else(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-188 AC-7**'s control (C-4): the stored cleaned page differs from
    the source on every pixel the rule erased - the ruby whole - and on none
    outside it."""
    baked = _bake_ruby(tmp_path, monkeypatch, excluded=False)

    _assert_the_rule_erased_the_whole_ruby(baked)


def test_a_ruby_region_excluded_after_the_clean_has_the_whole_ruby_put_back(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-188 AC-7**: cleaned with the region, then excluded, the baked page
    equals the source on every pixel the rule erased, the whole ruby included -
    and, since nothing else was touched, everywhere."""
    baked = _bake_ruby(tmp_path, monkeypatch, excluded=True)
    ruled = _assert_the_rule_erased_the_whole_ruby(baked)

    wrong = _mismatches(baked.out, baked.source, ruled)
    assert wrong == 0, (
        f"{wrong} of {int(ruled.sum())} px the rule erased are not the source's after the"
        " region was excluded; the restore must recompute the rule's mask from the scan"
    )
    everywhere = np.ones(ruled.shape, dtype=bool)
    assert _mismatches(baked.out, baked.source, everywhere) == 0


def test_a_ruby_region_still_included_keeps_the_cleaned_page_over_the_whole_ruby(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """**MT-188 AC-7**: baked with the region included, the baked page equals
    the cleaned page on every pixel the rule erased: no part of the ruby is put
    back."""
    baked = _bake_ruby(tmp_path, monkeypatch, excluded=False)
    ruled = _assert_the_rule_erased_the_whole_ruby(baked)

    wrong = _mismatches(baked.out, baked.cleaned, ruled)
    assert wrong == 0, (
        f"{wrong} of {int(ruled.sum())} px the rule erased are not the cleaned page's"
    )
