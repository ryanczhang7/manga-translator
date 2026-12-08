"""MT-187 AC-6, its last sentence: the bake only reads, on a page where a word breaks.

**The world.** One page: `_bubble_world.bubble_page()` as the cleaned image
(640 x 560), one `box` region whose polygon is the story's ellipse 100 x 240,
rounded to whole pixels and centred on the page, holding `Emergency!!` - AC-7's
fixture. A `box` is set in its own polygon (`interior.py` rule 1), so the block
the bake sets is the one AC-7 measures: unbroken it overflows at 14 px; under the
rule it is `Emer-` / `gency!!` at 21 px (measured in RED on the planning's
scratch implementation, through `_set_blocks`; see the story's handoff).

**Why `_set_blocks`.** A broken word cannot be read from a baked PNG, and the
precondition of this file - the page really does set a broken word - is a
property of the block the bake sets. `_set_blocks` is the one rule
`bake_chapter` and `preview_bake` set lines by, and MT-155 (C-5) calls it the
same way in `test_bake_interior.py`. Nothing private of `typeset.fit` or
`typeset.wordbreak` is touched (MT-187 C-12).

**The control.** The store comparison passes when nothing changed, which is also
what a comparison that compares nothing does. So the same comparison is run over
a store the test itself changed, and must fail (as MT-155's AC-5 did). It does
not depend on the word rule and runs, and passes, in RED.
"""

from __future__ import annotations

import math
from pathlib import Path

import _bake_world as world
import _bubble_world as bw
import pytest
from _bake_world import Spec

from mangatl.domain.line import Line
from mangatl.domain.region import RawRegion
from mangatl.pipeline.bake import _set_blocks, bake_chapter, preview_bake
from mangatl.store.intake import read_chapter
from mangatl.store.lines import read_review_lines
from mangatl.store.project import create_project, open_project, project_dir_for
from mangatl.typeset.font import load_faces
from mangatl.typeset.interior import Ring

TEXT = "Emergency!!"


def _ellipse_ring(w: float, h: float) -> Ring:
    """The story's ellipse W x H, about the page centre, in whole pixels, closed."""
    points = [
        (
            round(bw.CENTRE_X + w / 2 * math.cos(2 * math.pi * k / 96)),
            round(bw.CENTRE_Y + h / 2 * math.sin(2 * math.pi * k / 96)),
        )
        for k in range(96)
    ]
    return (*points, points[0])


POLYGON = _ellipse_ring(100, 240)


def _region() -> RawRegion:
    return RawRegion(
        polygon=POLYGON,
        mask=world.mask_png(bw.PAGE_W, bw.PAGE_H, bw.STROKES),
        confidence=0.9,
        kind="box",
    )


def _chapter(tmp_path: Path) -> Path:
    source_dir = tmp_path / "scans"
    source_dir.mkdir()
    (source_dir / "p1.png").write_bytes(
        world.encode(world.texture(bw.PAGE_W, bw.PAGE_H, salt=3), "PNG")
    )
    with create_project(read_chapter(source_dir), project_dir_for(source_dir)) as project:
        world.seed_page(
            project,
            0,
            [_region()],
            [Spec(proposed=TEXT)],
            world.encode(bw.bubble_page().rgb, "PNG"),
        )
    return source_dir


StoreReads = tuple[tuple[RawRegion, ...], tuple[Line | None, ...]]


def _store_reads(source_dir: Path) -> StoreReads:
    with open_project(project_dir_for(source_dir)) as project:
        return project.read_regions(0), read_review_lines(project, 0)


def _assert_store_unchanged(before: StoreReads, after: StoreReads) -> None:
    assert after[0] == before[0], "the page's regions read back differently after the bake"
    assert after[1] == before[1], "the page's lines read back differently after the bake"


def _broken_lines() -> list[str]:
    """The page's one block as the bake sets it, line by line, inserted hyphens marked."""
    ((_, _, block),) = _set_blocks(
        [_region()],
        [Line(0, "テキスト", TEXT, None, "proposed", None)],
        load_faces(),
        bw.bubble_page().grey,
    )
    return ["".join("[-]" if g.inserted else g.char for g in line.glyphs) for line in block.lines]


def test_a_bake_and_a_preview_of_a_page_with_a_broken_word_leave_its_lines_as_they_were(
    tmp_path: Path,
) -> None:
    # The precondition: the bake really sets a broken word on this page.
    assert _broken_lines() == ["Emer[-]", "gency!!"]
    source_dir = _chapter(tmp_path)
    before = _store_reads(source_dir)
    assert len(before[0]) == 1 and len(before[1]) == 1 and before[1][0] is not None

    with open_project(project_dir_for(source_dir)) as project:
        bake_chapter(project, world.output_dir_for(source_dir))
    _assert_store_unchanged(before, _store_reads(source_dir))
    with open_project(project_dir_for(source_dir)) as project:
        overflowing = preview_bake(project).overflowing
    _assert_store_unchanged(before, _store_reads(source_dir))
    # AC-7 through the bake: the Render dialog no longer names the line.
    assert overflowing == ()


def test_control_the_store_comparison_reports_a_proposal_the_test_itself_changed(
    tmp_path: Path,
) -> None:
    source_dir = _chapter(tmp_path)
    before = _store_reads(source_dir)
    with open_project(project_dir_for(source_dir)) as project:
        project.write_proposed(0, {0: "A DIFFERENT PROPOSAL"})

    with pytest.raises(AssertionError, match="lines read back differently"):
        _assert_store_unchanged(before, _store_reads(source_dir))
