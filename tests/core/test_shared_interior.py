"""MT-155: `shared_parts`, the rule that splits a balloon two regions share.

Contract C-1, observed on the function directly (C-5, "How the tests observe"):
it is public and pure, so every ring claim of AC-1, AC-3 and AC-6 is asserted
here, and what the bake does with the rings is `test_bake_interior.py`'s.

**The interiors are `bubble_interior`'s own answer** on each `_bubble_world`
page, as `_set_blocks` computes them, so the input is exactly what the bake
hands over. The **oracles are the test's**: the analytic interior
(`BubblePage.interior`), `_bubble_world.fill` for a ring's pixels, and
`_bubble_world.rect_distance` for "nearer" - each pixel's distance to a
rectangle computed from its coordinates, never `cv2.distanceTransform`, which is
what the implementation uses (C-6).

**In RED every test here fails before its first assertion**: `shared_parts`
does not exist, so each call raises `AttributeError`. It is read off the module
(`interior_module.shared_parts`) rather than imported by name so that the
missing name fails each test, not the collection of the whole `tests/core` run -
a collection error would interrupt pytest and hide every other suite's result.
Not one assertion below has run in RED. The numbers each test's preconditions and messages
cite were measured in RED with a scratch reference of C-1 outside the tree; the
story's handoff has them, and GREEN confirms them against the shipped module.

Every page is 640 x 560 and each test calls `shared_parts` once or twice; no
`pytest-timeout` exists in this project, so there is no per-test budget to size.
"""

from __future__ import annotations

from collections.abc import Sequence

import _bubble_world as bw
import cv2
import numpy as np
import pytest
from numpy.typing import NDArray

from mangatl.typeset import interior as interior_module
from mangatl.typeset.interior import Ring, bubble_interior

SHAPE = (bw.PAGE_H, bw.PAGE_W)


def _fill(ring: Sequence[tuple[int, int]]) -> NDArray[np.bool_]:
    return bw.fill(ring, SHAPE)


def _holds(mask: NDArray[np.bool_], point: tuple[int, int]) -> bool:
    x, y = point
    return bool(mask[y, x])


def _lobe_interiors() -> tuple[Ring, Ring]:
    page = bw.two_lobed_page()
    return (
        bubble_interior(page.grey, bw.LEFT_LOBE_POLYGON, "bubble"),
        bubble_interior(page.grey, bw.RIGHT_LOBE_POLYGON, "bubble"),
    )


def _lobe_parts() -> list[Ring]:
    return list(
        interior_module.shared_parts(
            list(_lobe_interiors()), [bw.LEFT_LOBE_POLYGON, bw.RIGHT_LOBE_POLYGON], SHAPE
        )
    )


# -- the fixture's givens (C-5) -------------------------------------------------------


def test_both_lobe_regions_find_the_whole_two_lobed_balloon_as_their_interior() -> None:
    # C-5: both windows hold the balloon strictly, so both interiors are the
    # flood, the whole 62,301 px balloon. A fixture that fell to the star
    # (solidity 0.9374 < 0.96) would be a different test.
    page = bw.two_lobed_page()
    left, right = _lobe_interiors()

    assert int(page.interior.sum()) == 62_301
    assert bw.strictly_inside(page.interior, bw.window(bw.LEFT_LOBE_POLYGON, SHAPE))
    assert bw.strictly_inside(page.interior, bw.window(bw.RIGHT_LOBE_POLYGON, SHAPE))
    assert np.array_equal(_fill(left), page.interior)
    assert np.array_equal(_fill(right), page.interior)


# -- AC-1: each region keeps the part of the balloon nearer its own polygon -----------


def test_the_two_lobe_parts_are_disjoint_and_together_are_the_whole_balloon() -> None:
    left, right = (_fill(part) for part in _lobe_parts())
    interior = bw.two_lobed_page().interior

    overlap = int((left & right).sum())
    assert overlap == 0, f"the two parts share {overlap} px: one balloon was handed out twice"
    missing = int((interior & ~(left | right)).sum())
    extra = int(((left | right) & ~interior).sum())
    assert (missing, extra) == (0, 0), (
        f"the parts leave {missing} px of the balloon to nobody and reach {extra} px past it"
    )


def test_every_pixel_of_a_lobe_part_is_nearer_its_own_polygon_than_the_other() -> None:
    # C-6: no farther from its own polygon than from the other's by more than
    # 1 px, the distances from the rectangles' coordinates.
    left, right = (_fill(part) for part in _lobe_parts())
    to_left = bw.rect_distance(bw.LEFT_LOBE_POLYGON, SHAPE)
    to_right = bw.rect_distance(bw.RIGHT_LOBE_POLYGON, SHAPE)

    wrong_left = int((left & (to_left > to_right + 1)).sum())
    wrong_right = int((right & (to_right > to_left + 1)).sum())
    assert (wrong_left, wrong_right) == (0, 0), (
        f"{wrong_left} px of the left part are nearer the right polygon, and"
        f" {wrong_right} px of the right part nearer the left one"
    )


def test_the_cut_between_the_lobes_is_the_midline_and_its_tie_column_goes_to_reading_index_0() -> (
    None
):
    # C-1 step 4: x = 320 is 50 px from both polygons; a tie goes to the earlier
    # region. Measured in RED: left part x <= 320, right part x >= 321.
    left, right = (_fill(part) for part in _lobe_parts())

    assert int(np.flatnonzero(left.any(axis=0))[-1]) == bw.MIDLINE_X
    assert int(np.flatnonzero(right.any(axis=0))[0]) == bw.MIDLINE_X + 1


def test_each_lobe_part_still_holds_its_own_polygon() -> None:
    # C-1, "the floor is the polygon": a part is a superset of its polygon fill.
    parts = _lobe_parts()
    for part, polygon in zip(parts, [bw.LEFT_LOBE_POLYGON, bw.RIGHT_LOBE_POLYGON], strict=True):
        outside = int((_fill(polygon) & ~_fill(part)).sum())
        assert outside == 0, f"{outside} px of {polygon[0]}'s polygon lie outside its part"


def test_a_shared_part_is_a_closed_ring_of_python_ints() -> None:
    for part in _lobe_parts():
        assert part[0] == part[-1], "a part's ring must be closed, as every interior is"
        assert all(type(v) is int for point in part for v in point)


# -- AC-3: nothing shared, nothing changed --------------------------------------------


def test_two_regions_in_two_separate_balloons_get_their_interiors_back_unchanged() -> None:
    page = bw.separate_balloons_page()
    polygons = [bw.SEPARATE_LEFT_POLYGON, bw.SEPARATE_RIGHT_POLYGON]
    interiors = [bubble_interior(page.grey, p, "bubble") for p in polygons]
    # Measured in RED: each interior is one 53,189 px balloon; they do not meet,
    # and neither holds the other polygon's centre.
    assert not (_fill(interiors[0]) & _fill(interiors[1])).any()
    assert not _holds(_fill(interiors[0]), bw.polygon_centre(polygons[1]))
    assert not _holds(_fill(interiors[1]), bw.polygon_centre(polygons[0]))

    assert list(interior_module.shared_parts(interiors, polygons, SHAPE)) == interiors


def test_a_page_with_one_region_gets_its_interior_back_and_an_empty_page_gets_nothing() -> None:
    page = bw.bubble_page()
    interior = bubble_interior(page.grey, bw.BALLOON_A_POLYGON, "bubble")

    assert list(interior_module.shared_parts([interior], [bw.BALLOON_A_POLYGON], SHAPE)) == [
        interior
    ]
    assert list(interior_module.shared_parts([], [], SHAPE)) == []


def test_interiors_and_polygons_of_different_lengths_are_refused() -> None:
    # C-1: the two sequences are zipped with `strict=True`.
    interior = bubble_interior(bw.bubble_page().grey, bw.BALLOON_A_POLYGON, "bubble")
    with pytest.raises(ValueError):
        interior_module.shared_parts(
            [interior], [bw.BALLOON_A_POLYGON, bw.INNER_BOX_POLYGON], SHAPE
        )


# -- AC-6: one-way sharing - a box inside the balloon ---------------------------------


def _box_inside_case() -> tuple[list[Ring], list[Ring]]:
    page = bw.bubble_page()
    interiors = [
        bubble_interior(page.grey, bw.BALLOON_A_POLYGON, "bubble"),
        bubble_interior(page.grey, bw.INNER_BOX_POLYGON, "box"),
    ]
    return interiors, list(
        interior_module.shared_parts(interiors, [bw.BALLOON_A_POLYGON, bw.INNER_BOX_POLYGON], SHAPE)
    )


def test_a_balloon_holding_a_box_gives_up_the_part_nearer_the_box_and_the_box_is_unchanged() -> (
    None
):
    interiors, parts = _box_inside_case()
    # C-5's givens: B's centre is in A's interior, A's centre is not in B.
    assert _holds(_fill(interiors[0]), bw.polygon_centre(bw.INNER_BOX_POLYGON))
    assert not _holds(_fill(interiors[1]), bw.polygon_centre(bw.BALLOON_A_POLYGON))

    a_part = _fill(parts[0])
    assert parts[0] != interiors[0], "A was set in its whole interior, over the box"
    held = int((a_part & _fill(bw.INNER_BOX_POLYGON)).sum())
    assert held == 0, f"A's part still holds {held} px of the box's polygon"
    assert parts[1] == bw.INNER_BOX_POLYGON, "the box's ring is its polygon, unchanged"


def test_the_part_a_balloon_keeps_beside_a_box_is_nearer_its_own_polygon() -> None:
    _, parts = _box_inside_case()
    a_part = _fill(parts[0])
    to_a = bw.rect_distance(bw.BALLOON_A_POLYGON, SHAPE)
    to_b = bw.rect_distance(bw.INNER_BOX_POLYGON, SHAPE)

    wrong = int((a_part & (to_a > to_b + 1)).sum())
    assert wrong == 0, f"{wrong} px of A's part are nearer the box than A's own polygon"
    inside = int((a_part & ~bw.bubble_page().interior).sum())
    assert inside == 0, f"A's part reaches {inside} px past the balloon's interior"
    assert not (_fill(bw.BALLOON_A_POLYGON) & ~a_part).any(), "A's part lost A's own polygon"


# -- R-1: a part whose kept pixels fall into two pieces --------------------------------


def _u_case() -> tuple[bw.BubblePage, list[Ring], list[Ring]]:
    page = bw.u_balloon_page()
    polygons = [bw.U_ARM_POLYGON, bw.U_BAR_POLYGON]
    return page, [bubble_interior(page.grey, p, "bubble") for p in polygons], polygons


def test_both_u_regions_find_the_whole_u_balloon_and_the_arm_region_keeps_two_pieces() -> None:
    # R-1's givens, measured in RED against the shipped module: both windows hold
    # the 110,400 px U strictly, so both interiors are the whole balloon; each
    # centre lies in the other's interior, so both are split; and the pixels
    # nearer the arm polygon than the bar polygon (the test's own distances, a
    # tie to region 0) are two 8-connected pieces - the left arm, 23,851 px,
    # holding all 19,951 px of the arm polygon, and the top of the right arm,
    # 33,330 px, holding none of it.
    page, interiors, polygons = _u_case()
    assert int(page.interior.sum()) == 110_400
    for interior, polygon in zip(interiors, polygons, strict=True):
        assert bw.strictly_inside(page.interior, bw.window(polygon, SHAPE))
        assert np.array_equal(_fill(interior), page.interior), (
            f"precondition: {polygon[0]}'s interior is not the whole U balloon"
        )
    assert _holds(_fill(interiors[0]), bw.polygon_centre(polygons[1]))
    assert _holds(_fill(interiors[1]), bw.polygon_centre(polygons[0]))

    kept = page.interior & (
        bw.rect_distance(polygons[0], SHAPE) <= bw.rect_distance(polygons[1], SHAPE)
    )
    count, labels = cv2.connectedComponents(kept.astype(np.uint8), connectivity=8)
    arm = _fill(polygons[0])
    pieces = sorted(
        (int((labels == k).sum()), int((arm & (labels == k)).sum())) for k in range(1, count)
    )
    assert pieces == [(23_851, 19_951), (33_330, 0)], (
        f"precondition: the arm region's kept pixels are {pieces} (area, polygon px),"
        " not a smaller piece with the polygon and a larger one without it"
    )


def test_every_part_of_the_u_balloon_holds_its_own_polygons_whole_fill() -> None:
    # C-1, "the floor is the polygon". The arm region's larger kept piece is the
    # top of the right arm, which holds none of its polygon; its ring must be the
    # piece that holds the polygon, or its English is set in the other arm.
    _, interiors, polygons = _u_case()
    parts = interior_module.shared_parts(interiors, polygons, SHAPE)
    missed = [
        (index, int((_fill(polygon) & ~_fill(part)).sum()), int(_fill(polygon).sum()))
        for index, (part, polygon) in enumerate(zip(parts, polygons, strict=True))
    ]
    assert [m for m in missed if m[1]] == [], (
        "region (index, px of its polygon outside its part, polygon px): "
        f"{[m for m in missed if m[1]]} - a part was traced from a piece without its polygon"
    )


# -- R-2: three regions in one balloon, each with two rivals ---------------------------


def _row_case() -> tuple[bw.BubblePage, list[Ring], list[Ring]]:
    page = bw.long_balloon_page()
    polygons = list(bw.ROW_POLYGONS)
    interiors = [bubble_interior(page.grey, p, "bubble") for p in polygons]
    return page, interiors, list(interior_module.shared_parts(interiors, polygons, SHAPE))


def test_three_regions_in_one_balloon_each_find_it_whole_and_have_two_rivals() -> None:
    # R-2's givens, measured in RED: the 77,249 px ellipse (page fraction 0.216,
    # solidity 1.001) is every region's interior, every centre lies in it, and
    # the three polygons do not meet.
    page, interiors, _ = _row_case()
    assert int(page.interior.sum()) == 77_249
    fills = [_fill(p) for p in bw.ROW_POLYGONS]
    for i, interior in enumerate(interiors):
        assert np.array_equal(_fill(interior), page.interior)
        rivals = [
            j
            for j, p in enumerate(bw.ROW_POLYGONS)
            if j != i and _holds(_fill(interior), bw.polygon_centre(p))
        ]
        assert len(rivals) == 2
        assert not any((fills[i] & fills[j]).any() for j in rivals)


def test_three_parts_of_one_balloon_are_pairwise_disjoint() -> None:
    # Every rival narrows the part, not only the first: handling one rival each
    # leaves the middle part overlapping the right one. Measured in RED against
    # the shipped module: parts of 25,147, 27,120 and 24,982 px, no overlap.
    _, _, parts = _row_case()
    fills = [_fill(part) for part in parts]
    overlaps = {(i, j): int((fills[i] & fills[j]).sum()) for i in range(3) for j in range(i + 1, 3)}
    assert all(v == 0 for v in overlaps.values()), (
        f"parts overlap (pair: px) {overlaps}: one region is printed over another"
    )


def test_each_of_three_parts_of_one_balloon_holds_its_own_polygon() -> None:
    _, _, parts = _row_case()
    outside = [
        int((_fill(polygon) & ~_fill(part)).sum())
        for part, polygon in zip(parts, bw.ROW_POLYGONS, strict=True)
    ]
    assert outside == [0, 0, 0], f"px of each polygon outside its part: {outside}"


# -- MT-203: two regions whose found interiors overlap ---------------------------------
#
# C-1 as MT-203 amends it: two regions are cut against each other whenever the fills of
# their interiors share a pixel, wherever the polygons' centres lie. AC numbers in this
# section are MT-203's. Its AC-4 and AC-5 replace MT-155's straddling-box test, which
# asserted that both rings came back unchanged.


def _nearer_the_other(
    parts: Sequence[NDArray[np.bool_]], polygons: Sequence[Ring]
) -> tuple[int, int]:
    """For two RECTANGLE polygons: the px of each part more than 1 px nearer the other
    polygon than its own (the tolerance is MT-155 C-6's)."""
    first, second = (bw.rect_distance(polygon, SHAPE) for polygon in polygons)
    return (
        int((parts[0] & (first > second + 1)).sum()),
        int((parts[1] & (second > first + 1)).sum()),
    )


def _polygon_px_outside(
    parts: Sequence[NDArray[np.bool_]], polygons: Sequence[Ring]
) -> tuple[int, ...]:
    return tuple(
        int((_fill(polygon) & ~part).sum()) for part, polygon in zip(parts, polygons, strict=True)
    )


# -- MT-203 AC-1: neither centre in the other's interior -------------------------------

STAR_POLYGONS: list[Ring] = [bw.STAR_LEFT_POLYGON, bw.STAR_RIGHT_POLYGON]


def _star_interiors() -> list[Ring]:
    grey = bw.two_lobed_page().grey
    return [bubble_interior(grey, polygon, "bubble") for polygon in STAR_POLYGONS]


def _star_fills() -> tuple[list[NDArray[np.bool_]], list[NDArray[np.bool_]]]:
    """The STAR pair's interiors and parts, as pixels."""
    interiors = _star_interiors()
    parts = interior_module.shared_parts(interiors, STAR_POLYGONS, SHAPE)
    return [_fill(ring) for ring in interiors], [_fill(ring) for ring in parts]


def test_the_star_interiors_overlap_while_neither_holds_any_of_the_other_polygon() -> None:
    # The fixture's givens (C-5). The last is what tells "the interiors meet" from the
    # rejected rule "the other's polygon meets my interior".
    interiors = [_fill(ring) for ring in _star_interiors()]
    polygons = [_fill(polygon) for polygon in STAR_POLYGONS]

    assert [int(interior.sum()) for interior in interiors] == [34_314, 34_314]
    assert int((interiors[0] & interiors[1]).sum()) == 9_383
    assert not _holds(interiors[0], bw.polygon_centre(STAR_POLYGONS[1]))
    assert not _holds(interiors[1], bw.polygon_centre(STAR_POLYGONS[0]))
    assert not (interiors[0] & polygons[1]).any()
    assert not (interiors[1] & polygons[0]).any()


def test_two_overlapping_interiors_are_split_though_neither_holds_the_others_centre() -> None:
    _, (left, right) = _star_fills()

    overlap = int((left & right).sum())
    assert overlap == 0, f"the two parts share {overlap} px: both texts may be lettered there"


def test_a_part_of_an_overlapping_interior_holds_its_polygon_and_stays_in_its_interior() -> None:
    # Holds today (an uncut interior does both); it guards the cut the rule adds.
    interiors, parts = _star_fills()

    assert _polygon_px_outside(parts, STAR_POLYGONS) == (0, 0)
    strayed = [int((part & ~whole).sum()) for part, whole in zip(parts, interiors, strict=True)]
    assert strayed == [0, 0], f"px of each part outside its own interior: {strayed}"


def test_a_part_of_an_overlapping_interior_has_no_pixel_nearer_the_other_polygon() -> None:
    _, parts = _star_fills()

    wrong = _nearer_the_other(parts, STAR_POLYGONS)
    assert wrong == (0, 0), f"px of each part more than 1 px nearer the other polygon: {wrong}"


def test_a_part_of_an_overlapping_interior_keeps_every_pixel_nearer_its_own_polygon() -> None:
    # Holds today (nothing is given up); it refuses a cut that takes too much.
    interiors, parts = _star_fills()

    to_left, to_right = (bw.rect_distance(polygon, SHAPE) for polygon in STAR_POLYGONS)
    lost_left = int((interiors[0] & ~parts[0] & (to_left + 1 < to_right)).sum())
    lost_right = int((interiors[1] & ~parts[1] & (to_right + 1 < to_left)).sum())
    assert (lost_left, lost_right) == (0, 0), (
        f"the left region gave up {lost_left} px, and the right {lost_right} px, that are"
        " more than 1 px nearer its own polygon"
    )


def test_two_overlapping_interiors_are_cut_at_the_midline() -> None:
    # x = 320 is 50 px from both polygons, and a tie goes to the earlier region.
    _, (left, right) = _star_fills()

    last = int(np.flatnonzero(left.any(axis=0))[-1])
    first = int(np.flatnonzero(right.any(axis=0))[0])
    assert (last, first) == (bw.MIDLINE_X, bw.MIDLINE_X + 1), (
        f"the left part ends at x = {last} and the right part starts at x = {first}"
    )


def test_one_shared_pixel_is_enough_to_split_and_it_goes_to_the_earlier_region() -> None:
    # C-1 step 2, "there is no threshold"; step 4, the tie; and step 5: the earlier
    # region gives up nothing, so it gets its own ring back.
    interiors, polygons = list(bw.CORNER_INTERIORS), list(bw.CORNER_POLYGONS)
    shared = _fill(interiors[0]) & _fill(interiors[1])
    assert np.argwhere(shared).tolist() == [[200, 200]], "precondition: one shared pixel"

    parts = interior_module.shared_parts(interiors, polygons, SHAPE)

    assert parts[0] == interiors[0]
    kept = _fill(parts[1])
    assert not kept[200, 200], "the one pixel the two interiors share was handed out twice"
    assert np.array_equal(kept, _fill(interiors[1]) & ~shared)


def test_two_overlapping_polygons_are_each_held_whole_and_their_parts_share_only_that() -> None:
    # C-3: the floor. Without it the later region loses what both polygons hold.
    polygons = list(bw.OVERLAPPING_POLYGONS)
    first, second = (_fill(polygon) for polygon in polygons)
    both = first & second
    assert int(both.sum()) == 2_541, "precondition: the px both polygons hold"
    grey = bw.bubble_page().grey
    interiors = [bubble_interior(grey, polygon, "bubble") for polygon in polygons]

    parts = [_fill(ring) for ring in interior_module.shared_parts(interiors, polygons, SHAPE)]

    lost = _polygon_px_outside(parts, polygons)
    assert lost == (0, 0), f"px of its own polygon each part lost: {lost}"
    shared = parts[0] & parts[1]
    assert np.array_equal(shared, both), (
        f"the parts share {int(shared.sum())} px, not exactly the {int(both.sum())} px"
        " both polygons hold"
    )


# -- MT-203 AC-3: only one interior holds the other polygon's centre -------------------

ONE_WAY_POLYGONS: list[Ring] = [bw.STAR_LEFT_POLYGON, bw.RIGHT_LOBE_POLYGON]


def _one_way_interiors() -> list[Ring]:
    grey = bw.two_lobed_page().grey
    return [bubble_interior(grey, polygon, "bubble") for polygon in ONE_WAY_POLYGONS]


def test_in_the_one_way_pair_only_the_right_interior_holds_the_others_centre() -> None:
    left, right = (_fill(ring) for ring in _one_way_interiors())

    assert int(left.sum()) == 34_314
    assert np.array_equal(right, bw.two_lobed_page().interior), "the right finds all of it"
    assert _holds(right, bw.polygon_centre(ONE_WAY_POLYGONS[0]))
    assert not _holds(left, bw.polygon_centre(ONE_WAY_POLYGONS[1]))


def test_two_regions_are_both_cut_when_only_one_interior_holds_the_others_centre() -> None:
    parts = [
        _fill(ring)
        for ring in interior_module.shared_parts(_one_way_interiors(), ONE_WAY_POLYGONS, SHAPE)
    ]

    assert _polygon_px_outside(parts, ONE_WAY_POLYGONS) == (0, 0)
    overlap = int((parts[0] & parts[1]).sum())
    wrong = _nearer_the_other(parts, ONE_WAY_POLYGONS)
    assert (overlap, wrong) == (0, (0, 0)), (
        f"the two parts share {overlap} px, and {wrong} px of each are more than 1 px"
        " nearer the other polygon"
    )


# -- MT-203 AC-4 and AC-5: a box across the outline, and a box inside ------------------


def _balloon_and_box(box: Ring) -> tuple[list[Ring], list[Ring]]:
    """`BALLOON_A` and a `box` region on `bubble_page()`: `(interiors, polygons)`."""
    grey = bw.bubble_page().grey
    return (
        [
            bubble_interior(grey, bw.BALLOON_A_POLYGON, "bubble"),
            bubble_interior(grey, box, "box"),
        ],
        [bw.BALLOON_A_POLYGON, box],
    )


def test_a_balloon_gives_up_its_side_nearer_a_box_lying_across_its_outline() -> None:
    interiors, polygons = _balloon_and_box(bw.STRADDLING_BOX_POLYGON)
    whole, box = _fill(interiors[0]), _fill(bw.STRADDLING_BOX_POLYGON)
    assert int((whole & box).sum()) == 1_509, "precondition: the box's px in the balloon"
    assert not _holds(whole, bw.polygon_centre(polygons[1]))
    assert not _holds(_fill(interiors[1]), bw.polygon_centre(polygons[0]))

    part = _fill(interior_module.shared_parts(interiors, polygons, SHAPE)[0])

    assert not (_fill(bw.BALLOON_A_POLYGON) & ~part).any(), "the balloon lost its own polygon"
    held = int((part & box).sum())
    wrong = _nearer_the_other([part, box], polygons)[0]
    assert (held, wrong) == (0, 0), (
        f"the balloon's part holds {held} px of the box's polygon, and {wrong} px of it are"
        " more than 1 px nearer the box than its own polygon"
    )


@pytest.mark.parametrize(
    "box",
    [
        pytest.param(bw.STRADDLING_BOX_POLYGON, id="across the outline"),
        pytest.param(bw.INNER_BOX_POLYGON, id="inside the balloon"),
    ],
)
def test_a_box_that_gives_up_nothing_gets_its_own_ring_back_vertex_for_vertex(box: Ring) -> None:
    interiors, polygons = _balloon_and_box(box)
    assert (_fill(interiors[0]) & _fill(box)).any(), "precondition: the interiors meet"

    beside_the_balloon = interior_module.shared_parts(interiors, polygons, SHAPE)[1]

    assert beside_the_balloon == box
    assert [beside_the_balloon] == interior_module.shared_parts([interiors[1]], [box], SHAPE)


# -- MT-203 AC-6: interiors that do not meet share nothing -----------------------------
#
# Its first half, the two separate balloons, is MT-155's AC-3 test above, unchanged.


def test_a_box_hooked_round_a_neighbour_it_does_not_touch_takes_nothing_from_it() -> None:
    interiors = [bw.HOOK_NEIGHBOUR_INTERIOR, bw.HOOK_BOX_POLYGON]
    polygons = [bw.HOOK_NEIGHBOUR_POLYGON, bw.HOOK_BOX_POLYGON]
    neighbour, hook = (_fill(ring) for ring in interiors)
    centre = bw.polygon_centre(bw.HOOK_BOX_POLYGON)
    assert not (neighbour & hook).any(), "precondition: the two interiors do not meet"
    assert _holds(neighbour, centre) and not _holds(hook, centre)

    parts = interior_module.shared_parts(interiors, polygons, SHAPE)

    assert parts == interiors, (
        f"the neighbour was cut from {int(neighbour.sum())} to {int(_fill(parts[0]).sum())} px"
        " for a region that cannot be lettered there"
    )
