"""Fit English into a bubble polygon: the fitting area, line breaks and layout.

MT-020 C-5 and C-6. Every number is a design token (PO-3); `tests/core/
test_typeset_fit.py` pins each against `mangatl.ui.tokens_gen.TOKENS`, which
this package may not import.

MT-187 C-4 (`typeset-font.md` §7.1): a word may break, with a drawn hyphen, at
the points `wordbreak.break_points` lists, and only where that sets the block at
least `HYPHENATE_MIN_GAIN` times larger or ends an overflow. `word_breaks=False`
is the block as it was before (the *unbroken* block).

MT-199 C-1 (`typeset-font.md` §7): a block is centred on the middle of the fitting
area's bounding box (the *box centre*), or on the area's centroid (the *centre of
area*) where that fits and the box centre does not, or sets the block larger.

MT-200 C-1 (`typeset-font.md` §7): in a very tall, thin balloon a block more than
`COLUMN_MAX_RATIO` times as tall as its widest line (a *column*) gives way to the
largest block that is not one (the *compact block*), where that costs no more than a
fifth of the size.
"""

from __future__ import annotations

import math
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path

import shapely
from shapely.geometry import LineString, MultiPolygon
from shapely.geometry import Polygon as ShapelyPolygon

from mangatl.typeset.font import Faces
from mangatl.typeset.markup import Run, parse_emphasis
from mangatl.typeset.measure import measure_run
from mangatl.typeset.wordbreak import HYPHENATE, break_points

MIN_SIZE_PX: float = 14.0  # == TOKENS["typeset.size-min"]
MAX_SIZE_PX: float = 42.0  # == TOKENS["typeset.size-max"]
SIZE_STEP_PX: float = 1.0  # == TOKENS["typeset.size-step"]
LINE_HEIGHT_RATIO: float = 1.08  # == TOKENS["typeset.line-height"]
FIT_INSET_RATIO: float = 0.12  # == TOKENS["typeset.padding-ratio"]
HYPHENATE_MIN_GAIN: float = 1.10  # == float(TOKENS["typeset.hyphenate-min-gain"]) ("1.1")
HYPHENATE_MAX_CONSECUTIVE: int = 2  # == TOKENS["typeset.hyphenate-max-consecutive"]
TALL_BALLOON_RATIO: float = 4.0  # == float(TOKENS["typeset.tall-balloon-ratio"])
COLUMN_MAX_RATIO: float = 2.0  # == float(TOKENS["typeset.column-max-ratio"])
COLUMN_MIN_SIZE_RATIO: float = 0.8  # == float(TOKENS["typeset.column-min-size-ratio"])

#: W-4: a line that starts and ends at an inserted break holds at least this many
#: characters (all letters, since both breaks are between letters).
_MIN_FRAGMENT = 2
_HYPHEN = "-"  # U+002D, the drawn hyphen (W-6)

#: `line_widths` bisects the half-width `h` until the bracket is this narrow and
#: keeps the low end, so a width is never generous and is at most 0.01 px short
#: (C-5 requires <= 0.01 px).
HALF_WIDTH_TOLERANCE_PX: float = 0.005
#: How closely the inscribed circle is found, in page px (MT-200 C-2, MT-201 C-2).
_INSCRIBED_TOLERANCE_PX = 0.25

Point = tuple[float, float]
Polygon = Sequence[Point]
Style = tuple[bool, bool]  # (italic, bold)
NO_BREAK_SPACE = chr(0x00A0)  # kept, placed, and never a break (C-5)


@dataclass(frozen=True)
class PlacedGlyph:
    char: str
    font_path: Path
    size_px: float
    x: float
    baseline_y: float
    advance: float
    ink: tuple[float, float, float, float] | None
    #: A hyphen the typesetter drew at a word break (MT-187 C-4); never in the text.
    inserted: bool = False


@dataclass(frozen=True)
class Line:
    glyphs: tuple[PlacedGlyph, ...]
    advance: float
    left: float
    top: float
    height: float


@dataclass(frozen=True)
class TypesetBlock:
    lines: tuple[Line, ...]
    size_px: float
    overflowed: bool
    text: str


# --- geometry ----------------------------------------------------------------------


def _inscribed_width(shape: ShapelyPolygon) -> float:
    """The diameter of the largest circle inside ``shape`` (MT-201 C-2); 0.0 for a shape
    whose box has no width or no height, which is not asked for its circle: numpy warns
    on a ring of one repeated point."""
    x0, y0, x1, y1 = shape.bounds
    if x0 == x1 or y0 == y1:
        return 0.0
    # The line runs from the circle's centre to the boundary: a radius.
    circle = shapely.maximum_inscribed_circle(shape, tolerance=_INSCRIBED_TOLERANCE_PX)
    radius: float = circle.length
    return 2 * radius


def fitting_area(polygon: Polygon) -> ShapelyPolygon:
    """The polygon buffered inward by 0.12 x its inscribed width, its largest part if
    that splits it (MT-201 C-1); empty for a ring with no area."""
    shape = ShapelyPolygon(polygon)
    inner = shape.buffer(-FIT_INSET_RATIO * _inscribed_width(shape))
    if isinstance(inner, MultiPolygon):
        inner = max(inner.geoms, key=lambda g: g.area)
    shapely.prepare(inner)
    return inner


def _centre(bounds: tuple[float, float, float, float]) -> Point:
    x0, y0, x1, y1 = bounds
    return (x0 + x1) / 2, (y0 + y1) / 2


def centres(area: ShapelyPolygon) -> tuple[Point, ...]:
    """The centres to try, in order: the box centre, then the centre of area unless
    it is the same point (compared exactly). ``area`` is not empty (MT-199 C-2)."""
    box_centre = _centre(area.bounds)
    area_centre = (area.centroid.x, area.centroid.y)
    return (box_centre,) if area_centre == box_centre else (box_centre, area_centre)


def _is_very_tall(area: ShapelyPolygon) -> bool:
    """The area is at least `TALL_BALLOON_RATIO` times as tall as its inscribed width
    (MT-200 C-2). ``area`` is not empty."""
    height: float = area.bounds[3] - area.bounds[1]
    return height >= TALL_BALLOON_RATIO * _inscribed_width(area)


def _top(cy: float, size_px: float, n: int) -> float:
    return cy - n * size_px * LINE_HEIGHT_RATIO / 2


def line_widths(
    area: ShapelyPolygon, size_px: float, n: int, *, centre: Point | None = None
) -> list[float]:
    """Per line box, the widest rectangle centred on ``centre``'s x that the area
    covers, the ``n`` boxes being centred on its y. ``None`` is the box centre."""
    cx, cy = centre or _centre(area.bounds)
    a = size_px * LINE_HEIGHT_RATIO
    top = _top(cy, size_px, n)
    reach = max(cx - area.bounds[0], area.bounds[2] - cx)
    widths: list[float] = []
    for i in range(n):
        y0, y1 = top + i * a, top + (i + 1) * a
        if not area.covers(LineString([(cx, y0), (cx, y1)])):
            widths.append(0.0)
            continue
        lo, hi = 0.0, reach
        while hi - lo > HALF_WIDTH_TOLERANCE_PX:
            mid = (lo + hi) / 2
            if area.covers(shapely.box(cx - mid, y0, cx + mid, y1)):
                lo = mid
            else:
                hi = mid
        widths.append(2 * lo)
    return widths


# --- text -----------------------------------------------------------------------------


def _is_break_space(c: str) -> bool:
    return c.isspace() and c != NO_BREAK_SPACE


def _normalise(runs: Sequence[Run]) -> list[tuple[str, Style]]:
    """Whitespace runs (not U+00A0) collapsed to one U+0020 and trimmed (C-5)."""
    out: list[tuple[str, Style]] = []
    for run in runs:
        for c in run.text:
            if not _is_break_space(c):
                out.append((c, (run.italic, run.bold)))
            elif out and out[-1][0] != " ":
                out.append((" ", (run.italic, run.bold)))
    if out and out[-1][0] == " ":
        out.pop()
    return out


def _opportunities(text: str) -> list[tuple[int, int]]:
    """(line end, next line start) for each break opportunity in normalised text."""
    out: list[tuple[int, int]] = []
    for i, c in enumerate(text):
        if c == " ":
            out.append((i, i + 1))
        elif (
            c == "-"
            and 0 < i < len(text) - 1
            and not text[i - 1].isspace()
            and not text[i + 1].isspace()
        ):
            out.append((i + 1, i + 1))
    return out


def _inserted(text: str) -> list[int]:
    """MT-187: offsets in normalised text where a word may break with a drawn hyphen.

    Words are split at U+0020 and U+00A0; each word's `break_points` are offsets
    into it. A break at ``p`` ends a line after ``text[p - 1]`` and starts the
    next at ``text[p]``, consuming nothing.
    """
    out: list[int] = []
    start = 0
    for i in range(len(text) + 1):
        if i == len(text) or text[i] in (" ", NO_BREAK_SPACE):
            out.extend(start + p for p in break_points(text[start:i]))
            start = i + 1
    return out


def _hyphen_advances(
    chars: Sequence[tuple[str, Style]], faces: Faces, size_px: float
) -> dict[int, float]:
    """Each inserted break -> the advance of U+002D in the face of the letter before it."""
    text = "".join(c for c, _ in chars)
    return {
        p: measure_run(_HYPHEN, faces[Run(_HYPHEN, *chars[p - 1][1]).face_key], size_px).advance
        for p in _inserted(text)
    }


def _to_runs(chars: Sequence[tuple[str, Style]]) -> list[Run]:
    runs: list[Run] = []
    for c, (italic, bold) in chars:
        if runs and (runs[-1].italic, runs[-1].bold) == (italic, bold):
            runs[-1] = Run(runs[-1].text + c, italic, bold)
        else:
            runs.append(Run(c, italic, bold))
    return runs


@dataclass(frozen=True)
class _Split:
    hyphens: int  # lines ending at an inserted break
    cost: float
    segments: tuple[tuple[int, int], ...]  # (start, end) per line
    marks: tuple[bool, ...]  # per line: ends at an inserted break (draw a hyphen)


#: hyphens, cost, break positions (the ordering, W-7), then segments and marks.
_Prefix = tuple[int, float, tuple[int, ...], tuple[tuple[int, int], ...], tuple[bool, ...]]


def _best_split(
    chars: Sequence[tuple[str, Style]],
    advances: Sequence[float],
    widths: Sequence[float],
    *,
    allow_wide_words: bool = False,
    inserted: Mapping[int, float] | None = None,
) -> _Split | None:
    """C-5's least-cost feasible split into exactly ``len(widths)`` lines.

    Breakpoints are indexed 0 (text start), 1..B (the opportunities) and B+1
    (text end). Ties go to the lexicographically smallest break positions,
    which a prefix DP preserves: two prefixes ending at the same breakpoint
    share every possible suffix. ``allow_wide_words`` admits a line holding a
    single unbreakable piece whatever its advance (C-6, the overflow layout).

    MT-187 C-4: ``inserted`` maps each inserted break (a character offset) to
    the advance of the hyphen drawn there, which counts in its line. Splits are
    ordered by (inserted hyphens, cost, break positions). A line between two
    inserted breaks holds at least `_MIN_FRAGMENT` characters, and at most
    `HYPHENATE_MAX_CONSECUTIVE` lines in a row end at one, so the DP's state is
    (breakpoint, hyphen-ended lines in a row): only prefixes in the same state
    share every possible suffix.
    """
    hyphen = inserted or {}
    text = "".join(c for c, _ in chars)
    ops = sorted(
        [(end, nxt, False) for end, nxt in _opportunities(text)] + [(p, p, True) for p in hyphen]
    )
    starts = [0, *(nxt for _, nxt, _ in ops)]
    ends = [0, *(end for end, _, _ in ops), len(text)]
    marked = [False, *(mark for _, _, mark in ops), False]
    last = len(ops) + 1
    # cum[j][m] = advance of the m characters from starts[j], summed left to right.
    cum: list[list[float]] = []
    for s in starts:
        acc = [0.0]
        for a in advances[s:]:
            acc.append(acc[-1] + a)
        cum.append(acc)

    best: dict[tuple[int, int], _Prefix] = {(0, 0): (0, 0.0, (), (), ())}
    for line, width in enumerate(widths):
        final = line == len(widths) - 1
        targets = [last] if final else range(1, last)
        nxt: dict[tuple[int, int], _Prefix] = {}
        for k in targets:
            for (j, run), (hyphens, cost, positions, segments, marks) in best.items():
                if j >= k:
                    continue
                start, end = starts[j], ends[k]
                advance = cum[j][end - start]
                run_k = 0
                if marked[k]:
                    advance += hyphen[end]
                    run_k = run + 1
                    if run_k > HYPHENATE_MAX_CONSECUTIVE or (
                        marked[j] and end - start < _MIN_FRAGMENT
                    ):
                        continue
                # end == start only for empty text, which has no split: a line is
                # never empty (C-5, amended in RED).
                if end <= start or (advance > width and not (allow_wide_words and k == j + 1)):
                    continue
                candidate = (
                    hyphens + marked[k],
                    cost + (width - advance) ** 2,
                    positions if final else (*positions, end),
                    (*segments, (start, end)),
                    (*marks, marked[k]),
                )
                state = (k, run_k)
                if state not in nxt or candidate[:3] < nxt[state][:3]:
                    nxt[state] = candidate
        best = nxt
    if (last, 0) not in best:
        return None
    hyphens, cost, _, segments, marks = best[(last, 0)]
    return _Split(hyphens, cost, segments, marks)


def _advances(chars: Sequence[tuple[str, Style]], faces: Faces, size_px: float) -> list[float]:
    return [measure_run(c, faces[Run(c, *style).face_key], size_px).advance for c, style in chars]


def break_lines(
    runs: Sequence[Run],
    widths: Sequence[float],
    faces: Faces,
    size_px: float,
    *,
    word_breaks: bool = False,
) -> list[list[Run]] | None:
    """The least-cost feasible split of normalised ``runs`` into ``len(widths)`` lines.

    With ``word_breaks`` a word may also break at its `break_points`, and the
    drawn hyphen is appended to its line's last run, in that run's style.
    """
    chars = [(c, (run.italic, run.bold)) for run in runs for c in run.text]
    hyphens = _hyphen_advances(chars, faces, size_px) if word_breaks else None
    split = _best_split(chars, _advances(chars, faces, size_px), widths, inserted=hyphens)
    if split is None:
        return None
    return [
        _to_runs([*chars[s:e], *([(_HYPHEN, chars[e - 1][1])] if mark else [])])
        for (s, e), mark in zip(split.segments, split.marks, strict=True)
    ]


# --- layout ------------------------------------------------------------------------------


def _place(
    chars: Sequence[tuple[str, Style]],
    split: _Split,
    centre: Point,
    faces: Faces,
    size_px: float,
) -> tuple[Line, ...]:
    cx, cy = centre
    a = size_px * LINE_HEIGHT_RATIO
    top = _top(cy, size_px, len(split.segments))
    regular = faces["regular"]
    lift = (regular.ascender + regular.descender) / 2 * (size_px / regular.units_per_em)
    lines: list[Line] = []
    for i, ((start, end), mark) in enumerate(zip(split.segments, split.marks, strict=True)):
        line_top = top + i * a
        baseline = line_top + a / 2 + lift
        # A line ending at an inserted break gains a drawn hyphen, in the face of
        # the letter before it (W-6).
        shown = [(c, style, False) for c, style in chars[start:end]]
        if mark:
            shown.append((_HYPHEN, chars[end - 1][1], True))
        measured = []
        for c, style, drawn in shown:
            face = faces[Run(c, *style).face_key]
            measured.append((c, face.path, measure_run(c, face, size_px), drawn))
        advance = sum(m.advance for _, _, m, _ in measured)
        left = cx - advance / 2
        pen = left
        glyphs: list[PlacedGlyph] = []
        for c, path, m, drawn in measured:
            ink = None
            if m.ink is not None:
                x0, y0, x1, y1 = m.ink
                ink = (x0 + pen, y0 + baseline, x1 + pen, y1 + baseline)
            glyphs.append(PlacedGlyph(c, path, size_px, pen, baseline, m.advance, ink, drawn))
            pen += m.advance
        lines.append(Line(tuple(glyphs), advance, left, line_top, a))
    return tuple(lines)


def _inside(area: ShapelyPolygon, lines: Sequence[Line]) -> bool:
    boxes = [g.ink for line in lines for g in line.glyphs if g.ink is not None]
    return all(area.covers(shapely.box(*ink)) for ink in boxes)


def _is_column(lines: Sequence[Line], max_ratio: float) -> bool:
    """The lines are more than ``max_ratio`` times as tall as the widest is wide
    (MT-200 C-2)."""
    return sum(line.height for line in lines) > max_ratio * max(line.advance for line in lines)


def _prepare(
    text: str, faces: Faces, size_px: float
) -> tuple[list[tuple[str, Style]], list[float]]:
    chars = _normalise(parse_emphasis(text))
    return chars, _advances(chars, faces, size_px)


def layout_at(
    text: str,
    polygon: Polygon,
    faces: Faces,
    size_px: float,
    *,
    word_breaks: bool = False,
    centre: Point | None = None,
    area: ShapelyPolygon | None = None,
    max_ratio: float = math.inf,
) -> TypesetBlock | None:
    """The block at ``size_px`` with every glyph's ink inside the fitting area, or None.

    The block is laid out about ``centre``; ``None`` is the box centre.
    ``area`` is ``polygon``'s `fitting_area` where the caller has built it already
    (MT-202 C-1); ``None`` builds it here.
    With ``word_breaks`` a word may break at its `break_points` (MT-187 C-4); the
    candidates, one per line count, are tried in order of (inserted hyphens,
    cost, line count). One that is a column over ``max_ratio`` does not count as
    fitting (MT-200 C-1); the default refuses none.
    """
    chars, advances = _prepare(text, faces, size_px)
    normalised = "".join(c for c, _ in chars)
    area = fitting_area(polygon) if area is None else area  # an empty area is falsy
    if area.is_empty:
        return None
    hyphens = _hyphen_advances(chars, faces, size_px) if word_breaks else {}
    centre = centre or _centre(area.bounds)
    height = area.bounds[3] - area.bounds[1]
    pieces = len(_opportunities(normalised)) + len(hyphens) + 1
    candidates: list[tuple[int, float, int, _Split]] = []
    n = 1
    while n <= pieces and n * size_px * LINE_HEIGHT_RATIO <= height:
        widths = line_widths(area, size_px, n, centre=centre)
        split = _best_split(chars, advances, widths, inserted=hyphens)
        if split is not None:
            candidates.append((split.hyphens, split.cost, n, split))
        n += 1
    for _, _, _, split in sorted(candidates, key=lambda c: (c[0], c[1], c[2])):
        lines = _place(chars, split, centre, faces, size_px)
        if not _is_column(lines, max_ratio) and _inside(area, lines):
            return TypesetBlock(lines, size_px, False, normalised)
    return None


def _sizes() -> list[float]:
    steps = round((MAX_SIZE_PX - MIN_SIZE_PX) / SIZE_STEP_PX)
    return [MAX_SIZE_PX - i * SIZE_STEP_PX for i in range(steps + 1)]


def min_broken_size(unbroken_px: float) -> float | None:
    """W-1: the smallest grid size above ``unbroken_px`` and at least
    `HYPHENATE_MIN_GAIN` times it, or None when the grid has none."""
    for size in reversed(_sizes()):
        if size > unbroken_px and size >= unbroken_px * HYPHENATE_MIN_GAIN:
            return size
    return None


def _typeset_unbroken(
    text: str,
    polygon: Polygon,
    faces: Faces,
    centre: Point | None,
    area: ShapelyPolygon,
    max_ratio: float,
) -> TypesetBlock:
    """The block with no word broken: the largest size that fits, else overflow.
    ``area`` is ``polygon``'s `fitting_area`; ``max_ratio`` is `layout_at`'s."""
    chars, advances = _prepare(text, faces, MIN_SIZE_PX)
    if not chars:
        return TypesetBlock((), MAX_SIZE_PX, False, "")
    for size in _sizes():
        block = layout_at(text, polygon, faces, size, centre=centre, area=area, max_ratio=max_ratio)
        if block is not None:
            return block
    bounds = ShapelyPolygon(polygon).bounds if area.is_empty else area.bounds
    width = bounds[2] - bounds[0]
    n = 1
    split = None
    while split is None:
        # Never given word breaks: the overflow block breaks no word (W-8).
        split = _best_split(chars, advances, [width] * n, allow_wide_words=True)
        n += 1
    lines = _place(chars, split, centre or _centre(bounds), faces, MIN_SIZE_PX)
    return TypesetBlock(lines, MIN_SIZE_PX, True, "".join(c for c, _ in chars))


def _typeset_about(
    text: str,
    polygon: Polygon,
    faces: Faces,
    centre: Point | None,
    area: ShapelyPolygon,
    *,
    word_breaks: bool,
    max_ratio: float,
) -> TypesetBlock:
    """The block about one centre: the largest size that fits, else overflow.

    With ``word_breaks``, W-1: a block with a broken word replaces the unbroken
    one only when the unbroken one overflows, or when it fits at
    `min_broken_size` of the unbroken size or larger; it is then the one at the
    largest size at which any fits. Both are laid out about ``centre``.
    ``area`` is ``polygon``'s `fitting_area`; ``max_ratio`` is `layout_at`'s, for both.
    """
    unbroken = _typeset_unbroken(text, polygon, faces, centre, area, max_ratio)
    if not word_breaks or not unbroken.lines:
        return unbroken
    floor = MIN_SIZE_PX if unbroken.overflowed else min_broken_size(unbroken.size_px)
    # No word with a break point: no broken block exists at any size.
    if floor is None or not _inserted(unbroken.text):
        return unbroken
    for size in _sizes():
        if size < floor:
            break
        block = layout_at(
            text,
            polygon,
            faces,
            size,
            word_breaks=True,
            centre=centre,
            area=area,
            max_ratio=max_ratio,
        )
        if block is not None:
            return block
    return unbroken


def typeset(
    text: str, polygon: Polygon, faces: Faces, *, word_breaks: bool = HYPHENATE
) -> TypesetBlock:
    """The largest size on the grid at which ``text`` fits; else overflow at the minimum.

    MT-199 C-1: the text is typeset about each of the fitting area's `centres`. A
    block that fits beats one that overflows, then the larger size wins, and a tie
    goes to the box centre. ``word_breaks=False`` is the unbroken block; the default
    is `wordbreak.HYPHENATE` (`_typeset_about` has the rule).

    MT-202 C-1: the fitting area is built once here and handed to every layout. It is
    not kept for the next call: ``polygon`` is the caller's and may change in place.

    MT-200 C-1: a column in a very tall, thin balloon gives way to the compact block,
    found by the same search with a column not counting as fitting, if there is one at
    `COLUMN_MIN_SIZE_RATIO` of the column's size or more.
    """
    area = fitting_area(polygon)
    about = (None,) if area.is_empty else centres(area)  # an empty area has no centroid

    def largest(max_ratio: float) -> TypesetBlock:
        blocks = [
            _typeset_about(
                text, polygon, faces, c, area, word_breaks=word_breaks, max_ratio=max_ratio
            )
            for c in about
        ]
        # `max` keeps the first of equals, which is the box centre's block.
        return max(blocks, key=lambda block: (not block.overflowed, block.size_px))

    block = largest(math.inf)
    # An empty area sets no text that fits, so it stops here too.
    if block.overflowed or not block.lines:
        return block
    if not _is_column(block.lines, COLUMN_MAX_RATIO) or not _is_very_tall(area):
        return block
    compact = largest(COLUMN_MAX_RATIO)  # overflowed: there is no compact block
    if not compact.overflowed and compact.size_px >= COLUMN_MIN_SIZE_RATIO * block.size_px:
        return compact
    return block
