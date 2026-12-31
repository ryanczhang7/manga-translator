"""MT-199 AC-7: a line the balloon's body holds is not reported as overflowing, and
the bake inks it inside the balloon, clear of the outline.

**The world.** One page, `_bubble_world.lobed_balloon_page()` as the cleaned image:
a closed balloon, a body 200 x 300 with a side lobe 120 x 100 at its lower left,
and one `bubble` region whose polygon is a 60 x 200 column in the body. The source
page is `_bake_world.texture` at the same size, so source and cleaned differ.

**The line.** `BRIDGE` fits the body about the interior's centre of area and
overflows about the middle of the interior's bounding box, which lies close to the
body's left edge. The bake clips to the interior, so "no ink outside the balloon"
alone would hold for an overflowed block that the clip cut in two. The criterion's
"off its outline" is what tells them apart: an overflowed block's ink runs up to the
interior's border pixels, where the clip cuts it. `_touching` counts that, and the
control below bakes a line that overflows about either centre and must be reported.

Everything geometric is the test's own (`page.interior`, `page.outline`), never
`bubble_interior`'s, except the one precondition that compares the two.
"""

from __future__ import annotations

from pathlib import Path

import _bake_world as world
import _bubble_world as bw
import cv2
import numpy as np
from _bake_world import Spec
from numpy.typing import NDArray

from mangatl.domain.region import RawRegion
from mangatl.pipeline.bake import LineRef, bake_chapter, preview_bake
from mangatl.store.intake import read_chapter
from mangatl.store.project import create_project, open_project, project_dir_for
from mangatl.typeset.interior import bubble_interior

SHAPE = (bw.PAGE_H, bw.PAGE_W)

BRIDGE = "Nobody told me the bridge was closed."
_FERRY = "The ferry leaves at nine, so we still have time for one more cup of tea."
#: Overflows about either centre of this balloon (MT-199 C-6, `LOBE_DEEP`).
FERRY_X4 = " ".join([_FERRY] * 4)

#: A 14 px block of `BRIDGE`, the smallest there is, inks well over this many pixels
#: (1,140 of it survives the clip before MT-199); no ink at all is 0.
MIN_INK_PX = 500


def _chapter(tmp_path: Path, text: str) -> Path:
    region = RawRegion(
        polygon=bw.LOBED_POLYGON,
        mask=world.mask_png(bw.PAGE_W, bw.PAGE_H, bw.LOBED_STROKES),
        confidence=0.9,
        kind="bubble",
    )
    source_dir = tmp_path / "scans"
    source_dir.mkdir()
    (source_dir / "p1.png").write_bytes(
        world.encode(world.texture(bw.PAGE_W, bw.PAGE_H, salt=3), "PNG")
    )
    with create_project(read_chapter(source_dir), project_dir_for(source_dir)) as project:
        world.seed_page(
            project,
            0,
            [region],
            [Spec(proposed=text)],
            world.encode(bw.lobed_balloon_page().rgb, "PNG"),
        )
    return source_dir


def _overflowing(source_dir: Path) -> tuple[LineRef, ...]:
    with open_project(project_dir_for(source_dir)) as project:
        return preview_bake(project).overflowing


def _baked_ink(source_dir: Path) -> NDArray[np.bool_]:
    """Pixels of the baked page that differ from the cleaned page."""
    output_dir = world.output_dir_for(source_dir)
    with open_project(project_dir_for(source_dir)) as project:
        bake_chapter(project, output_dir)
    out = world.decode_rgb((output_dir / "p1.png").read_bytes())
    return np.asarray((out != bw.lobed_balloon_page().rgb).any(axis=-1))


def _touching(ink: NDArray[np.bool_]) -> int:
    """Inked pixels on, or next to (8-connected), a pixel outside the interior."""
    outside = (~bw.lobed_balloon_page().interior).astype(np.uint8)
    border = cv2.dilate(outside, np.ones((3, 3), dtype=np.uint8)).astype(bool)
    return int((ink & border).sum())


def test_the_page_holds_one_closed_lobed_balloon_and_the_bake_finds_all_of_it() -> None:
    # AC-7's given (fixture control): light only inside the balloon, a dark outline,
    # and the space the bake fits into is the balloon, lobe included.
    page = bw.lobed_balloon_page()
    assert np.array_equal(page.grey >= bw.PINNED_LIGHT_GREY, page.interior)
    assert int(page.grey[page.outline].max()) <= bw.PINNED_DARK_GREY
    found = bw.fill(bubble_interior(page.grey, bw.LOBED_POLYGON, "bubble"), SHAPE)
    assert np.array_equal(found, page.interior)


def test_a_line_the_lobed_balloons_body_holds_is_not_listed_as_overflowing(
    tmp_path: Path,
) -> None:
    assert _overflowing(_chapter(tmp_path, BRIDGE)) == ()


def test_the_bake_inks_the_line_inside_the_lobed_balloon_and_off_its_outline(
    tmp_path: Path,
) -> None:
    ink = _baked_ink(_chapter(tmp_path, BRIDGE))

    drawn = int(ink.sum())
    assert drawn >= MIN_INK_PX, f"only {drawn} inked pixels: the line was not drawn"
    stray = int((ink & ~bw.lobed_balloon_page().interior).sum())
    assert stray == 0, f"{stray} inked pixels lie outside the balloon's interior"
    touching = _touching(ink)
    assert touching == 0, f"{touching} inked pixels touch the balloon's outline"


def test_control_a_line_too_long_for_either_centre_is_listed_and_inked_up_to_the_outline(
    tmp_path: Path,
) -> None:
    source_dir = _chapter(tmp_path, FERRY_X4)
    assert _overflowing(source_dir) == (LineRef(page_ordinal=0, reading_index=0),)
    touching = _touching(_baked_ink(source_dir))
    assert touching > 0, "the outline check would not notice ink cut off at the outline"
