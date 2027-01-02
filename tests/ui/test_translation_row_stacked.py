"""MT-197: the row is stacked - the text at full width, the actions under it.

Three strips (`components.md` §5, "The stacked row"): the lead (glyph, then
ordinal) beside the first visual line of the text; the caption, when there is
one; the actions, the status action at the left, Remove or Restore at the right.

**Nothing here compares against a pixel figure from the design except** 28, the
spacings `SPACE_S1` and `SPACE_S2`, and the colours. Every other position is an
edge compared with another edge, and every width is read from the widgets. The
offscreen platform's fonts are about twice as wide as the real ones, which is
what makes two buttons too wide for a 280 px column.

**The strip** is measured as the span from the editor's left edge to
`SPACE_S2` inside the row's right edge. That is the editor's own span once the
editor runs to the row's padding, which the AC-1 test pins; measured this way a
precondition ("the pair fits") also holds on a row whose editor is narrower, so
a wrong anatomy fails on the claim and not on the fixture.

**Every rig** is a bare `TranslationColumn` under the packaged sheet, shown at
the stated width and tall enough that no list scroll bar shows, so a row is
measured inside its list item: a height the column does not follow is a fault.
The exception is "a focused action is in view", whose rigs are then cut short.

**Controls.** AC-2: one glyph is made wider than the rest, because offscreen all
six have one width and "as wide as the widest" would hold of any of them; and a
nine-row page against a twelve-row one. AC-4: the same row where the pair fits.

AC-11: the existing suites are its oracle. Here are only the clicks no suite made:
one whose own press brings, removes or hides what is under the pointer.
"""

from __future__ import annotations

from collections import Counter
from collections.abc import Callable, Iterator
from dataclasses import dataclass, replace

import pytest
from PySide6.QtCore import QPoint, QPointF, QRect, Qt
from PySide6.QtGui import QColor, QImage, QTextCursor, QTextLayout, QTextOption
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication, QLabel, QPushButton, QWidget

from mangatl.domain.line import Line
from mangatl.ui import theme, tokens_gen
from mangatl.ui.link import OrderedRegion
from mangatl.ui.stylesheet import base_template, hc_template
from mangatl.ui.workspace import STATUS_GLYPHS, TranslationColumn, TranslationRow

# --- Settled numbers --------------------------------------------------------------
S1, S2 = tokens_gen.SPACE_S1, tokens_gen.SPACE_S2
ACTION_HEIGHT = 28  # A-05's minimum target; C-3
COLUMN_WIDTHS = (280, 300, 380, 560)
TALL = 1400  # a column in which no page here needs the list's scroll bar

# --- Fixture texts: MT-196's, invented ---------------------------------------------
LONG = (
    "The ferry leaves the harbour at nine, so everyone who wants a seat by the window"
    " should be on the pier well before then, with a ticket already in hand."
)
SHORT = "Fine."

PALETTE: dict[str, str] = {
    "Window": "#010203",
    "WindowText": "#FDFEFF",
    "Highlight": "#1A2B3C",
    "HighlightedText": "#C3B2A1",
    "DisabledText": "#4D5E6F",
}

Rect = tuple[int, int, int, int]


def _line(text: str | None, status: str, *, ja: str = "ja", final_en: str | None = None) -> Line:
    return Line(
        reading_index=0,
        source_ja=ja,
        proposed_en=text,
        final_en=final_en,
        status=status,  # type: ignore[arg-type]
        edited_at=None,
    )


#: The seven statuses: a row's line, and the actions it shows in visual order.
STATUSES: dict[str, tuple[Line, tuple[str, ...]]] = {
    "proposed": (_line(SHORT, "proposed"), ("Accept", "Remove")),
    "accepted": (_line(SHORT, "accepted"), ("Remove",)),
    "edited": (_line(SHORT, "edited", final_en="Mine."), ("Revert", "Remove")),
    "reverted": (_line(SHORT, "reverted", final_en=SHORT), ("Remove",)),
    "failed": (_line(None, "failed"), ("Retry line", "Remove")),
    "removed": (replace(_line(SHORT, "excluded"), excluded="user"), ("Restore",)),
    "left-as-art": (replace(_line(SHORT, "excluded"), excluded="art"), ("Restore",)),
}
SEVEN = tuple(STATUSES)
#: The statuses whose row shows no caption.
BARE = ("proposed", "accepted", "edited", "reverted", "removed")
PAIRS = ("proposed", "edited", "failed")
SINGLES = ("accepted", "reverted", "removed", "left-as-art")

NUMBERS = _line("It costs 1000.", "accepted", ja="100")
CAPTIONS: dict[str, tuple[Line, str]] = {
    "nothing-returned": (_line(None, "failed"), "no translation was returned"),
    "empty-ocr": (
        replace(_line(None, "failed", ja=""), ocr_empty=True),
        "no text was read in this bubble",
    ),
    "misaligned": (
        replace(_line(None, "failed"), misaligned=True),
        "the translation did not line up with this bubble",
    ),
    "left-as-art": (STATUSES["left-as-art"][0], "Left as drawn: read as art text"),
    "numbers": (NUMBERS, "Japanese 100; English 1000 - numbers differ, check the page"),
}


# =============================================================================
# The rig
# =============================================================================


def _settle() -> None:
    for _ in range(4):
        QApplication.processEvents()


class _Save:
    def __init__(self) -> None:
        self.fail: Exception | None = None

    def __call__(self, final_en: str | None, status: str) -> None:
        if self.fail is not None:
            raise self.fail


@dataclass
class _Rig:
    column: TranslationColumn  # held: pytest-qt keeps only a weak reference
    saves: list[_Save]

    def row(self, index: int = 0) -> TranslationRow:
        return self.column.row(index)

    def item(self, index: int = 0) -> QRect:
        return self.column.list.visualItemRect(self.column.list.item(index))

    def resize(self, width: int) -> None:
        self.column.resize(width, self.column.height())
        _settle()
        _assert_shown(self, width)


def _packaged() -> str:
    return theme.compose_stylesheet(base_template(), hc_template(), high_contrast=False, palette={})


@pytest.fixture
def sheet(qapp: QApplication) -> Iterator[Callable[[str], None]]:
    """Set the application's sheet; always put `""` back."""
    try:
        yield qapp.setStyleSheet
    finally:
        qapp.setStyleSheet("")


@pytest.fixture
def base_sheet(sheet: Callable[[str], None]) -> None:
    sheet(_packaged())


@pytest.fixture
def windows11(qapp: QApplication, sheet: Callable[[str], None]) -> Iterator[None]:
    """The packaged sheet over Qt's `windows11` style, which the app runs on
    (MT-196's fixture of this name). A style that does not take is a failure."""
    sheet("")  # under a sheet the application's style reports no name
    before = qapp.style().name()
    assert before and before != "windows11", f"fixture: the suite's style is {before!r}"
    try:
        assert QApplication.setStyle("windows11") is not None, "this Qt has no windows11 style"
        assert qapp.style().name() == "windows11"
        sheet(_packaged())
        yield
    finally:
        sheet("")
        QApplication.setStyle(before)
        restored = qapp.style().name()
    assert restored == before, f"the {before} style was not put back: {restored}"


def _assert_shown(rig: _Rig, width: int) -> None:
    column = rig.column
    assert column.isVisible() and column.width() == width, (
        f"precondition: the column is {column.width()} px, not {width}"
    )
    assert column.list.verticalScrollBar().maximum() == 0, "precondition: the rows do not all fit"


def _page(qtbot, lines: list[Line], width: int) -> _Rig:  # type: ignore[no-untyped-def]
    """A shown column of `width` with one row per line, set while it shows."""
    column = TranslationColumn()
    column.resize(width, TALL)
    qtbot.addWidget(column)
    with qtbot.waitExposed(column):
        column.show()
    column.activateWindow()
    qtbot.waitUntil(column.isActiveWindow)
    lines = [replace(line, reading_index=i) for i, line in enumerate(lines)]
    saves = [_Save() for _ in lines]
    column.set_rows(
        [OrderedRegion(i, ((0, 0), (9, 0), (9, 9))) for i in range(len(lines))],
        [line.source_ja for line in lines],
        [line.proposed_en for line in lines],
        lines,
        list(saves),
    )
    _settle()
    rig = _Rig(column, saves)
    _assert_shown(rig, width)
    return rig


def _statuses(qtbot, width: int, names: tuple[str, ...] = SEVEN) -> _Rig:  # type: ignore[no-untyped-def]
    """One row per status, each showing that status's actions."""
    rig = _page(qtbot, [STATUSES[name][0] for name in names], width)
    for i, name in enumerate(names):
        labels = {b.text() for b in _buttons(rig.row(i))}
        assert labels == set(STATUSES[name][1]), f"fixture: a {name} row shows {labels}"
    return rig


def _focus(qtbot, widget: QWidget) -> None:  # type: ignore[no-untyped-def]
    widget.setFocus(Qt.FocusReason.OtherFocusReason)
    qtbot.waitUntil(widget.hasFocus)
    _settle()


# --- Edges, in the row's coordinates; right and bottom are exclusive ----------------


def _left(widget: QWidget) -> int:
    return widget.x()


def _right(widget: QWidget) -> int:
    return widget.x() + widget.width()


def _top(widget: QWidget) -> int:
    return widget.y()


def _bottom(widget: QWidget) -> int:
    return widget.y() + widget.height()


def _rect(widget: QWidget) -> Rect:
    return widget.geometry().getRect()


def _buttons(row: TranslationRow) -> list[QPushButton]:
    """The visible buttons: the status action, if there is one, then the end one."""
    every = (
        row.revert_button,
        row.accept_button,
        row.retry_button,
        row.exclude_button,
        row.restore_button,
    )
    return [b for b in every if b.isVisible()]


def _pair(row: TranslationRow) -> tuple[QPushButton, QPushButton]:
    shown = _buttons(row)
    assert len(shown) == 2, f"fixture: the row shows {[b.text() for b in shown]}"
    return shown[0], shown[1]


def _need_and_strip(row: TranslationRow) -> tuple[int, int]:
    """The width two buttons need on one line, and the strip's width."""
    first, last = _pair(row)
    need = first.sizeHint().width() + S2 + last.sizeHint().width()
    return need, row.width() - S2 - _left(row.editor)


def _assert_fits(row: TranslationRow) -> None:
    need, strip = _need_and_strip(row)
    assert need <= strip, f"precondition: the pair needs {need} px of {strip}"


def _assert_does_not_fit(row: TranslationRow) -> None:
    need, strip = _need_and_strip(row)
    assert need > strip, f"precondition: the pair fits, {need} px of {strip}"


def _edge_faults(row: TranslationRow) -> list[str]:
    """Under the text, from its left edge to its right, on one line or two."""
    first, last = _pair(row)
    editor, faults = row.editor, []
    if _top(first) < _bottom(editor):
        faults.append(f"{first.text()} starts at y {_top(first)}, the text ends {_bottom(editor)}")
    if _left(first) != _left(editor):
        faults.append(f"{first.text()} starts at x {_left(first)}, the text at {_left(editor)}")
    if _right(last) != _right(editor):
        faults.append(f"{last.text()} ends at x {_right(last)}, the text at {_right(editor)}")
    return faults


def _one_line_faults(row: TranslationRow) -> list[str]:
    """Every way the two visible buttons are not AC-3's one line."""
    first, last = _pair(row)
    faults = _edge_faults(row)
    if _top(first) != _top(last):
        faults.append(f"{first.text()} is at y {_top(first)} and {last.text()} at {_top(last)}")
    return faults


def _row_size(row: TranslationRow) -> tuple[int, int]:
    return row.width(), row.height()


def _two_lines_faults(row: TranslationRow) -> list[str]:
    """Every way the two visible buttons are not AC-4's two lines."""
    first, last = _pair(row)
    faults = _edge_faults(row)
    if _top(last) != _bottom(first) + S1:
        faults.append(
            f"{last.text()} starts at y {_top(last)}; {first.text()} ends at {_bottom(first)}"
        )
    if first.geometry().intersects(last.geometry()):
        faults.append(f"the buttons overlap: {_rect(first)} and {_rect(last)}")
    for button in (first, last):
        if not row.rect().contains(button.geometry()):
            faults.append(f"{button.text()} {_rect(button)} leaves the row {_row_size(row)}")
    return faults


def _item_faults(rig: _Rig) -> list[str]:
    """Every row whose list item is not its height, or that runs into the next."""
    faults = []
    for i in range(rig.column.list.count()):
        row, item = rig.row(i), rig.item(i)
        if not row.height() == item.height() == row.sizeHint().height():
            faults.append(
                f"row {i} is {row.height()} px, needs {row.sizeHint().height()} and its"
                f" item is {item.height()}"
            )
        if i and item.top() < rig.item(i - 1).top() + rig.row(i - 1).height():
            faults.append(f"row {i} overlaps the row above it")
    return faults


def _assert_none(faults: list[str]) -> None:
    assert not faults, "\n".join(faults)


# =============================================================================
# AC-1 - stacked
# =============================================================================


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_every_action_is_under_the_text_and_the_text_runs_to_the_rows_edge(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _statuses(qtbot, width)
    faults = []
    for i, name in enumerate(SEVEN):
        row, editor = rig.row(i), rig.row(i).editor
        if not _left(row.gutter) < _left(row.badge) < _left(editor):
            faults.append(f"{name}: glyph, ordinal and text are not in that order")
        if row.width() - _right(editor) != S2:
            faults.append(f"{name}: the text ends {row.width() - _right(editor)} px from the edge")
        for button in _buttons(row):
            if _top(button) < _bottom(editor):
                faults.append(
                    f"{name}: {button.text()}'s top {_top(button)} is above the text's"
                    f" bottom {_bottom(editor)}"
                )
        for child in row.findChildren(QWidget, options=Qt.FindChildOption.FindDirectChildrenOnly):
            level = _top(child) < _bottom(editor) and _bottom(child) > _top(editor)
            right_of_the_lead = _right(child) > _right(row.badge)
            if child is not editor and child.isVisible() and level and right_of_the_lead:
                faults.append(f"{name}: {child.objectName() or 'a button'} is beside the text")

    _assert_none(faults)


# =============================================================================
# AC-2 - every text starts at one x
# =============================================================================


@pytest.fixture
def one_wide_glyph(monkeypatch: pytest.MonkeyPatch) -> None:
    """Offscreen every glyph has one width; with real fonts they have five."""
    monkeypatch.setitem(STATUS_GLYPHS, "failed", STATUS_GLYPHS["failed"] * 2)


@pytest.mark.parametrize("width", [280, 560])
def test_every_text_on_a_page_starts_at_one_x_whatever_its_glyph_and_number(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    one_wide_glyph: None,
    width: int,
) -> None:
    names = (*SEVEN, *BARE)
    rig = _statuses(qtbot, width, names)
    rows = [rig.row(i) for i in range(len(names))]
    metrics = rows[0].gutter.fontMetrics()
    glyphs = {name: metrics.horizontalAdvance(glyph) for name, glyph in STATUS_GLYPHS.items()}
    assert len(rows) == 12 and len(set(glyphs.values())) > 1, f"precondition: widths {glyphs}"

    assert len({_left(row.editor) for row in rows}) == 1, (
        f"the texts start at {[_left(row.editor) for row in rows]}"
    )
    gutters, badges = {row.gutter.width() for row in rows}, {row.badge.width() for row in rows}
    assert len(gutters) == 1 and min(gutters) >= max(glyphs.values()), (
        f"the glyph cells are {gutters} px wide, the glyphs {glyphs}"
    )
    widest = rows[-1].badge.fontMetrics().horizontalAdvance("12")
    assert len(badges) == 1 and min(badges) >= widest, (
        f"the ordinal cells are {badges} px wide, '12' is {widest}"
    )


def test_a_page_with_no_wide_glyph_keeps_room_for_one(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None, one_wide_glyph: None
) -> None:
    """The cell is the widest glyph's, not the widest on the page: a line that
    fails later does not push its own text aside."""
    rig = _statuses(qtbot, 300, ("proposed", "accepted"))
    metrics = rig.row().gutter.fontMetrics()

    assert rig.row().gutter.width() >= metrics.horizontalAdvance(STATUS_GLYPHS["failed"])


def test_the_ordinal_cell_is_wider_on_a_page_of_twelve_than_on_a_page_of_nine(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """AC-2's control. Row 0 of each, so the number itself is the same."""
    nine, twelve = (_page(qtbot, [STATUSES["accepted"][0]] * n, 300) for n in (9, 12))
    first = [rig.row().badge for rig in (nine, twelve)]
    assert [badge.text() for badge in first] == ["1", "1"], "fixture"

    assert first[1].width() > first[0].width(), f"{[badge.width() for badge in first]}"


def test_the_glyph_and_number_cells_follow_a_change_of_font_and_come_back(  # type: ignore[no-untyped-def]
    qtbot, sheet: Callable[[str], None]
) -> None:
    """Contract C-2: a font that changes while the page is shown re-measures both
    cells, on every row, and the old font gives the old cells back."""
    sheet(_packaged())
    rig = _page(qtbot, [STATUSES["accepted"][0]] * 12, 300)
    rows = [rig.row(i) for i in range(12)]

    def needs() -> tuple[int, int]:
        glyph = rows[0].gutter.fontMetrics().horizontalAdvance
        ordinal = rows[0].badge.fontMetrics().horizontalAdvance
        return max(glyph(text) for text in STATUS_GLYPHS.values()), ordinal("12")

    def cells() -> set[tuple[int, int]]:
        return {(row.gutter.width(), row.badge.width()) for row in rows}

    before, small = cells(), needs()
    assert len(before) == 1, f"precondition: the cells are {before}"

    sheet(_packaged() + "\nQLabel#rowGutter, QLabel#rowBadge { font-size: 26px; }\n")
    _settle()
    large, grown = needs(), cells()
    assert large[0] > max(before)[0] and large[1] > max(before)[1], (
        f"precondition: the font went from {small} to {large}, in cells of {before}"
    )
    assert len(grown) == 1 and all(g >= n for g, n in zip(max(grown), large, strict=True)), (
        f"the (glyph, number) cells are {grown} px wide, the new font needs {large}"
    )

    sheet(_packaged())
    _settle()
    assert needs() == small, "precondition: the font did not come back"
    assert cells() == before, f"the cells stayed at {cells()}, they were {before}"


# =============================================================================
# AC-3 - where the actions sit
# =============================================================================


@pytest.mark.parametrize(
    ("width", "names"),
    [
        pytest.param(280, ("proposed", "edited"), id="280"),
        pytest.param(300, ("proposed", "edited"), id="300"),
        pytest.param(380, PAIRS, id="380"),
        pytest.param(560, PAIRS, id="560"),
    ],
)
def test_two_actions_that_fit_share_one_line_from_edge_to_edge_of_the_text(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
    names: tuple[str, ...],
) -> None:
    rig = _statuses(qtbot, width, names)
    for i in range(len(names)):
        _assert_fits(rig.row(i))

    _assert_none(
        [f"{name}: {f}" for i, name in enumerate(names) for f in _one_line_faults(rig.row(i))]
    )


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_an_only_action_ends_where_the_text_ends(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _statuses(qtbot, width, SINGLES)
    ends = {}
    for i, name in enumerate(SINGLES):
        (button,) = _buttons(rig.row(i))
        ends[name] = (_right(button), _top(button) >= _bottom(rig.row(i).editor))

    assert ends == {name: (_right(rig.row(i).editor), True) for i, name in enumerate(SINGLES)}, (
        "(right edge, under the text)"
    )


# =============================================================================
# AC-4 - two lines when two buttons do not fit
# =============================================================================

NARROW, WIDE = 280, 380
#: The failed row between two others, so there is a next row to overlap.
AMONG = ("proposed", "failed", "accepted")


def _assert_two_lines(rig: _Rig) -> None:
    _assert_does_not_fit(rig.row(1))
    _assert_none(_two_lines_faults(rig.row(1)) + _item_faults(rig))


def _assert_one_line(rig: _Rig) -> None:
    _assert_fits(rig.row(1))
    _assert_none(_one_line_faults(rig.row(1)) + _item_faults(rig))


@pytest.mark.parametrize(
    "widths",
    [(NARROW, WIDE, NARROW), (WIDE, NARROW, WIDE)],
    ids=["narrow-wide-narrow", "wide-narrow-wide"],
)
def test_two_actions_take_two_lines_exactly_while_they_do_not_fit_one(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    widths: tuple[int, ...],
) -> None:
    """The text is one visual line at every width, so nothing but the strip
    changes the row's height, and the list still follows it."""
    rig = _statuses(qtbot, widths[0], AMONG)
    row = rig.row(1)
    heights: dict[int, int] = {}
    texts: set[int] = set()
    for width in widths:
        rig.resize(width)
        (_assert_two_lines if width == NARROW else _assert_one_line)(rig)
        assert heights.setdefault(width, row.height()) == row.height(), "another height this time"
        texts.add(row.editor.height())

    assert len(texts) == 1, f"fixture: the text's own height changed, {texts}"
    assert heights[NARROW] - heights[WIDE] == S1 + ACTION_HEIGHT


def test_the_strip_turns_at_the_very_width_the_two_actions_need(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, NARROW, AMONG)
    need, strip = _need_and_strip(rig.row(1))
    just = rig.column.width() + need - strip
    assert NARROW < just < 560, f"precondition: {need} px of {strip} at {NARROW}"

    rig.resize(just - 1)
    _assert_two_lines(rig)
    rig.resize(just)
    need, strip = _need_and_strip(rig.row(1))
    assert need == strip, f"fixture: the pair needs {need} px of {strip}"
    _assert_one_line(rig)


def test_a_row_judges_its_strip_again_when_its_actions_change(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """On a render, with no change of width: two lines, one action, two again."""
    rig = _statuses(qtbot, NARROW, AMONG)
    _assert_two_lines(rig)

    rig.row(1).set_line(STATUSES["accepted"][0])
    _settle()
    (remove,) = _buttons(rig.row(1))
    assert _right(remove) == _right(rig.row(1).editor)
    assert rig.row(1).height() == rig.row(2).height(), "not the height of a row accepted before"
    _assert_none(_item_faults(rig))

    rig.row(1).set_line(STATUSES["failed"][0])
    _settle()
    _assert_two_lines(rig)


# =============================================================================
# AC-5 - nothing is clipped and nothing is small
# =============================================================================


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_every_action_is_28_px_high_and_whole_and_the_list_never_scrolls_sideways(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _statuses(qtbot, width)
    view, faults = rig.column.list, []
    for i, name in enumerate(SEVEN):
        row = rig.row(i)
        for button in _buttons(row):
            if button.height() != ACTION_HEIGHT:
                faults.append(f"{name}: {button.text()} is {button.height()} px high")
            if button.width() < button.sizeHint().width():
                faults.append(
                    f"{name}: {button.text()} is {button.width()} px wide, needs"
                    f" {button.sizeHint().width()}"
                )
            if not row.rect().contains(button.geometry()):
                faults.append(f"{name}: {button.text()} {_rect(button)} leaves {_row_size(row)}")
        if row.sizeHint().width() > view.viewport().width():
            faults.append(
                f"{name}: the row hints {row.sizeHint().width()} px in {view.viewport().width()}"
            )
    bar = view.horizontalScrollBar()
    if (bar.minimum(), bar.maximum()) != (0, 0):
        faults.append(f"the list scrolls sideways by {bar.maximum()}")

    _assert_none(faults)


# =============================================================================
# AC-6 - tab order is visual order
# =============================================================================


@pytest.mark.parametrize("name", SEVEN)
def test_tab_goes_from_the_text_through_the_actions_in_order_and_shift_tab_back(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    name: str,
) -> None:
    """Real keys, on the middle row of three. On a removed row that is Restore
    alone, and the next Tab leaves the row: Remove is not reached."""
    rig = _statuses(qtbot, 380, ("accepted", name, "accepted"))
    row = rig.row(1)
    stops = {id(row.editor): "the text"} | {
        id(button): button.text() for button in row.findChildren(QPushButton)
    }
    forward = ["the text", *STATUSES[name][1]]

    def press(key: Qt.Key, modifiers: Qt.KeyboardModifier) -> str:
        QTest.keyClick(QApplication.focusWidget(), key, modifiers)
        _settle()
        return stops.get(id(QApplication.focusWidget()), "out of the row")

    _focus(qtbot, row.editor)
    tab = (Qt.Key.Key_Tab, Qt.KeyboardModifier.NoModifier)
    walked = ["the text", *(press(*tab) for _ in forward)]
    assert walked == [*forward, "out of the row"]

    _focus(qtbot, _buttons(row)[-1])
    shift_tab = (Qt.Key.Key_Backtab, Qt.KeyboardModifier.ShiftModifier)
    back = [forward[-1], *(press(*shift_tab) for _ in forward[1:])]
    assert back == forward[::-1]


# =============================================================================
# AC-7 - focus moves nothing
# =============================================================================


def _shape_around(row: TranslationRow, button: QPushButton) -> dict[str, object]:
    """Where everything but `button` is, and the row's height."""
    other = next(b for b in _pair(row) if b is not button)
    return {
        "the text": _rect(row.editor),
        "the glyph": _rect(row.gutter),
        "the ordinal": _rect(row.badge),
        other.text(): _rect(other),
        "the row's height": row.height(),
    }


def _assert_focus_moves_nothing(qtbot, rig: _Rig, names: tuple[str, ...]) -> None:  # type: ignore[no-untyped-def]
    for i, name in enumerate(names):
        row = rig.row(i)
        for button in _pair(row):
            assert not button.hasFocus(), "fixture"
            rest = _shape_around(row, button)
            _focus(qtbot, button)
            assert _shape_around(row, button) == rest, f"{name}: {button.text()} taking focus"
            button.clearFocus()
            _settle()
            assert not button.hasFocus(), "fixture"
            assert _shape_around(row, button) == rest, f"{name}: {button.text()} losing focus"


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_an_action_taking_and_losing_focus_moves_nothing_else(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    _assert_focus_moves_nothing(qtbot, _statuses(qtbot, width, PAIRS), PAIRS)


@pytest.mark.parametrize("width", [280, 560])
def test_under_the_windows_11_style_an_action_taking_and_losing_focus_moves_nothing_else(
    qtbot,  # type: ignore[no-untyped-def]
    windows11: None,
    width: int,
) -> None:
    _assert_focus_moves_nothing(qtbot, _statuses(qtbot, width, PAIRS), PAIRS)


# =============================================================================
# AC-6, accessibility.md A-04 - a focused action is in the list's view
# =============================================================================

#: The column and the status whose two actions take one line there, or two,
#: with the list's scroll bar showing.
STRIPS = [
    pytest.param(380, "proposed", 1, id="one-line"),
    pytest.param(280, "failed", 2, id="two-lines"),
]
TAB = (Qt.Key.Key_Tab, Qt.KeyboardModifier.NoModifier)
SHIFT_TAB = (Qt.Key.Key_Backtab, Qt.KeyboardModifier.ShiftModifier)


def _seen(rig: _Rig, widget: QWidget) -> QRect:
    """Where `widget` is in the list's view, which may be outside it."""
    return QRect(widget.mapTo(rig.column.list.viewport(), QPoint(0, 0)), widget.size())


def _in_view(rig: _Rig, widget: QWidget) -> bool:
    return rig.column.list.viewport().rect().contains(_seen(rig, widget))


def _cut(rig: _Rig, height: int, scroll: int) -> None:
    """Show `height` px of the rows, from `scroll` px down."""
    column, view = rig.column, rig.column.list.viewport()
    column.resize(column.width(), column.height() - view.height() + height)
    _settle()
    bar = column.list.verticalScrollBar()
    bar.setValue(scroll)
    _settle()
    assert (view.height(), bar.value()) == (height, scroll), (
        f"precondition: {view.height()} px of rows from {bar.value()}, not {height} from {scroll}"
    )


def _long_page(qtbot, width: int, name: str, lines: int) -> _Rig:  # type: ignore[no-untyped-def]
    """Eight rows in a list that scrolls, at the top; row 1 is the one to cut."""
    rig = _statuses(qtbot, width, (name,) * 8)
    _cut(rig, 200, 0)
    (_assert_fits if lines == 1 else _assert_does_not_fit)(rig.row(1))
    first, last = _pair(rig.row(1))
    assert (_top(first) != _top(last)) == (lines == 2), "precondition: the strip's lines"
    return rig


def _walk(qtbot, rig: _Rig, start: QWidget, key, stops: list[QPushButton]) -> list[str]:  # type: ignore[no-untyped-def]
    """From `start`, press `key` once for each of `stops`, which must take focus
    in that order: every one that is then not wholly in the list's view."""
    _focus(qtbot, start)
    view, bar = rig.column.list.viewport(), rig.column.list.verticalScrollBar()
    faults = []
    for stop in stops:
        QTest.keyClick(QApplication.focusWidget(), *key)
        _settle()
        assert stop.hasFocus(), f"precondition: {stop.text()} did not take focus"
        if not _in_view(rig, stop):
            seen = _seen(rig, stop)
            faults.append(
                f"{stop.text()} has focus at y {seen.top()} to {seen.bottom() + 1} of a view"
                f" {view.height()} px high, scrolled to {bar.value()}"
            )
    return faults


@pytest.mark.parametrize(("width", "name", "lines"), STRIPS)
def test_tab_from_a_row_cut_at_the_bottom_brings_each_action_into_view(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
    name: str,
    lines: int,
) -> None:
    rig = _long_page(qtbot, width, name, lines)
    row = rig.row(1)
    _cut(rig, _seen(rig, row.editor).bottom() + 1 + 2, 0)  # the text, and 2 px under it
    assert _in_view(rig, row.editor), "precondition: the text is not in view"
    assert not any(_in_view(rig, b) for b in _pair(row)), "precondition: an action is in view"

    _assert_none(_walk(qtbot, rig, row.editor, TAB, list(_pair(row))))


@pytest.mark.parametrize(("width", "name", "lines"), STRIPS)
def test_shift_tab_to_a_row_cut_at_the_top_brings_each_action_into_view(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
    name: str,
    lines: int,
) -> None:
    """From the next row's text, the view's top edge through the end action."""
    rig = _long_page(qtbot, width, name, lines)
    first, last = _pair(rig.row(1))
    below = rig.row(2).editor
    _cut(rig, 200, _seen(rig, last).center().y())
    assert _in_view(rig, below), "precondition: the next row's text is not in view"
    assert not any(_in_view(rig, b) for b in (first, last)), "precondition: an action is in view"

    _assert_none(_walk(qtbot, rig, below, SHIFT_TAB, [last, first]))


def test_an_action_is_still_in_view_when_the_same_tab_makes_its_row_taller(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """Leaving the text commits it, which may bring a caption: the row grows
    after the action has focus. Which action that is, is not pinned here."""
    rig = _long_page(qtbot, 380, "proposed", 1)
    row = rig.row(1)
    _focus(qtbot, row.editor)
    QTest.keyClicks(row.editor, " 1000")
    _settle()
    _cut(rig, _seen(rig, row.exclude_button).bottom() + 1, 0)
    before = row.height()
    assert all(_in_view(rig, w) for w in (row.editor, *_pair(row))), "precondition: cut too short"
    assert row.editor.hasFocus() and not row.error_caption.isVisible(), "precondition: committed"

    QTest.keyClick(row.editor, *TAB)
    _settle()
    assert row.error_caption.isVisible() and row.height() > before, "precondition: no growth"
    (focused,) = [b for b in _buttons(row) if b.hasFocus()]
    assert _in_view(rig, focused), (
        f"{focused.text()} has focus at {_seen(rig, focused)} of"
        f" {rig.column.list.viewport().rect()}"
    )


@pytest.mark.parametrize(("width", "name", "lines"), STRIPS)
@pytest.mark.parametrize("edge", ["bottom", "top"])
def test_an_action_already_wholly_in_view_does_not_move_the_list(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
    name: str,
    lines: int,
    edge: str,
) -> None:
    """The control: the actions touch the view's edge and are inside it, in a
    list with room to scroll both ways."""
    rig = _long_page(qtbot, width, name, lines)
    row = rig.row(1)
    first, last = _pair(row)
    height = 124  # room for a text, a two-line caption and two lines of actions
    if edge == "bottom":
        _cut(rig, height, _seen(rig, last).bottom() + 1 - height)
        start, key, stops = row.editor, TAB, [first, last]
        gap = height - 1 - _seen(rig, last).bottom()
    else:
        _cut(rig, height, _seen(rig, first).top())
        start, key, stops = rig.row(2).editor, SHIFT_TAB, [last, first]
        gap = _seen(rig, first).top()
    bar = rig.column.list.verticalScrollBar()
    scroll = bar.value()
    assert 0 < scroll < bar.maximum(), f"precondition: scrolled {scroll} of {bar.maximum()}"
    assert gap == 0 and all(_in_view(rig, w) for w in (start, first, last)), (
        f"precondition: {gap} px from the edge, {[_in_view(rig, w) for w in (start, first, last)]}"
    )

    _assert_none(_walk(qtbot, rig, start, key, stops))
    assert bar.value() == scroll, f"the list moved from {scroll} to {bar.value()}"


@pytest.mark.parametrize("edge", ["bottom", "top"])
def test_a_click_on_the_visible_part_of_a_cut_action_still_acts(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    edge: str,
) -> None:
    """The press gives the button focus. If the list then scrolls by more than
    the button's hidden part, the button leaves the pointer and Qt drops the
    click. So the pointer is on the last line of the button that shows, and the
    events go to the window, which finds the button as it does for a mouse."""
    rig = _long_page(qtbot, 380, "proposed", 1)
    button = rig.row(1).exclude_button
    middle = _seen(rig, button).center().y()
    if edge == "bottom":
        _cut(rig, middle, 0)
        y = middle - 1
    else:
        _cut(rig, 200, middle)
        y = 0
    column, view = rig.column, rig.column.list.viewport()
    seen = _seen(rig, button)
    spot = QPoint(seen.center().x(), y)
    assert seen.contains(spot) and not _in_view(rig, button), f"precondition: {spot} on {seen}"
    asked: list[tuple[int, bool]] = []
    column.exclusionToggled.connect(lambda region_id, excluded: asked.append((region_id, excluded)))

    window, at = column.windowHandle(), view.mapTo(column, spot)
    left, plain = Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier
    QTest.mousePress(window, left, plain, at)
    _settle()
    assert button.isDown() and button.hasFocus(), "precondition: the press missed the button"
    QTest.mouseRelease(window, left, plain, at)
    _settle()

    assert asked == [(1, True)], f"the click on Remove asked for {asked}"


# =============================================================================
# AC-6, A-04 - a focused action stays in view when its own row's caption comes
# or goes after it took focus: the save runs later than the commit
# =============================================================================


def _own_save_error(rig: _Rig, on: bool) -> None:
    """Row 1's pending save runs now, as its timer would run it, and fails or
    does not; its caption comes or goes."""
    caption = rig.row(1).error_caption
    assert caption.isVisible() is not on, "precondition: the caption, before the save"
    rig.saves[1].fail = OSError("disk full") if on else None
    rig.row(1).editor.flush()
    _settle()
    assert caption.isVisible() is on, "precondition: the caption, after the save"


def _tab_to_remove(qtbot, rig: _Rig) -> QPushButton:  # type: ignore[no-untyped-def]
    """Type in row 1, which brings no caption, and leave it for Remove."""
    row = rig.row(1)
    rig.saves[1].fail = OSError("disk full")  # should the timer run first
    _focus(qtbot, row.editor)
    QTest.keyClicks(row.editor, " more")
    QTest.keyClick(row.editor, *TAB)
    _settle()
    assert row.editor.status == "edited" and row.exclude_button.hasFocus(), "precondition"
    return row.exclude_button


def _assert_focused_in_view(rig: _Rig, button: QPushButton) -> None:
    seen, view = _seen(rig, button), rig.column.list.viewport()
    assert button.hasFocus(), f"{button.text()} lost focus"
    assert _in_view(rig, button), (
        f"{button.text()} has focus at y {seen.top()} to {seen.bottom() + 1} of a view"
        f" {view.height()} px high, scrolled to {rig.column.list.verticalScrollBar().value()}"
    )


def test_a_focused_action_at_the_bottom_edge_stays_in_view_when_its_rows_save_fails(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, _seen(rig, rig.row(1).exclude_button).bottom() + 1, 0)
    button = _tab_to_remove(qtbot, rig)
    gap = rig.column.list.viewport().height() - 1 - _seen(rig, button).bottom()
    assert gap == 0, f"precondition: {gap} px from the bottom edge"

    _own_save_error(rig, True)

    _assert_focused_in_view(rig, button)


def test_a_focused_action_at_the_top_edge_stays_in_view_when_its_rows_save_error_clears(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, 200, 0)
    button = _tab_to_remove(qtbot, rig)
    _own_save_error(rig, True)
    _cut(rig, 200, _seen(rig, button).top())
    assert _seen(rig, button).top() == 0, "precondition: not at the top edge"

    _own_save_error(rig, False)

    _assert_focused_in_view(rig, button)


def test_a_failed_save_does_not_scroll_back_to_an_action_the_user_scrolled_away_from(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, 200, 0)
    button = _tab_to_remove(qtbot, rig)
    bar = rig.column.list.verticalScrollBar()
    bar.setValue(bar.maximum())
    _settle()
    scroll = bar.value()
    assert _seen(rig, button).bottom() < 0 < scroll, "precondition: the action still shows"

    _own_save_error(rig, True)

    assert button.hasFocus(), "precondition: Remove lost focus"
    assert bar.value() == scroll, f"the list moved from {scroll} to {bar.value()}"


def test_a_focused_action_cut_by_the_bottom_edge_comes_into_view_when_its_rows_save_fails(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """Partly in view is not scrolled away from: that is wholly out of view."""
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, _seen(rig, rig.row(1).exclude_button).bottom() + 1 - 5, 5)
    button = _tab_to_remove(qtbot, rig)
    rig.column.list.verticalScrollBar().setValue(0)
    _settle()
    hidden = _seen(rig, button).bottom() + 1 - rig.column.list.viewport().height()
    assert hidden == 5, f"precondition: {hidden} px of Remove are under the edge"

    _own_save_error(rig, True)

    _assert_focused_in_view(rig, button)


def test_a_focused_action_cut_by_the_top_edge_comes_into_view_when_its_rows_save_error_clears(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, 200, 0)
    button = _tab_to_remove(qtbot, rig)
    _own_save_error(rig, True)
    _cut(rig, 200, _seen(rig, button).top() + 5)
    assert _seen(rig, button).top() == -5, "precondition: not cut by the top edge"

    _own_save_error(rig, False)

    _assert_focused_in_view(rig, button)


def test_coming_back_from_another_window_does_not_scroll_to_the_focused_action(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, 200, 0)
    column, button = rig.column, rig.row(1).exclude_button
    _focus(qtbot, rig.row(1).editor)
    QTest.keyClick(rig.row(1).editor, *TAB)
    _settle()
    assert button.hasFocus(), "precondition: Remove did not take focus"
    bar = column.list.verticalScrollBar()
    bar.setValue(bar.maximum())
    _settle()
    scroll = bar.value()
    assert _seen(rig, button).bottom() < 0 < scroll, "precondition: the action still shows"

    other = QWidget()
    qtbot.addWidget(other)
    with qtbot.waitExposed(other):
        other.show()
    other.activateWindow()
    qtbot.waitUntil(other.isActiveWindow)
    _settle()
    assert not button.hasFocus(), "precondition: the other window did not take the focus"
    column.activateWindow()
    qtbot.waitUntil(column.isActiveWindow)
    _settle()

    assert button.hasFocus(), "precondition: the window did not hand the focus back"
    assert bar.value() == scroll, f"the list moved from {scroll} to {bar.value()}"


# =============================================================================
# AC-11 - a click does what it was aimed at, whatever its own press changes
# =============================================================================


def _retype(qtbot, row: TranslationRow, text: str) -> None:  # type: ignore[no-untyped-def]
    """Make the row's text `text` by typing, and do not commit it."""
    _focus(qtbot, row.editor)
    line = row.editor.line
    row.editor.selectAll()
    QTest.keyClicks(row.editor, text)
    _settle()
    assert (row.editor.text(), row.editor.line) == (text, line), "precondition: not pending"


def _click_in_the_window(rig: _Rig, button: QPushButton, height: int) -> None:
    """Press and release at one point of the window, `height` px down `button` as
    the press begins. `QTest.mouseClick(button)` would follow the button: the
    window finds what is there, as for a mouse. The rows are laid out between the
    two, since the press takes focus, which commits the text being left."""
    column = rig.column
    at = button.mapTo(column, QPoint(button.width() // 2, height))
    assert column.childAt(at) is button, f"precondition: {button.text()} is not at {at}"
    window = column.windowHandle()
    left, plain = Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier
    QTest.mousePress(window, left, plain, at)
    _settle()
    QTest.mouseRelease(window, left, plain, at)
    _settle()


#: Column width, row 0's line, the text typed, the action clicked, and whether
#: leaving that text brings the caption (or takes it away).
CAPTION_CLICKS: dict[str, tuple[int, Line, str, str, bool]] = {
    "accepted-caption-comes-Remove": (380, _line(SHORT, "accepted"), "Fine. 1000", "Remove", True),
    "edited-caption-comes-Revert": (
        380,
        _line(SHORT, "edited", final_en="Fine more."),
        "Fine more. 1000",
        "Revert",
        True,
    ),
    "edited-caption-goes-Remove": (
        380,
        _line(SHORT, "edited", final_en="Fine 1000."),
        "Fine more.",
        "Remove",
        False,
    ),
    "edited-caption-goes-Revert": (
        380,
        _line(SHORT, "edited", final_en="Fine 1000."),
        "Fine more.",
        "Revert",
        False,
    ),
    "failed-two-lines-caption-goes-Remove": (280, _line(None, "failed"), "Hello", "Remove", False),
}


@pytest.mark.parametrize(
    ("name", "height"),
    [
        # A caption is lower than a button, so a button it pushed down is still
        # under a pointer on its last lines, and one that moved up under a
        # pointer on its first: neither click was ever lost.
        pytest.param(name, height, id=f"{name}-at-{height}")
        for name, case in CAPTION_CLICKS.items()
        for height in (
            (0, ACTION_HEIGHT // 2) if case[4] else (ACTION_HEIGHT // 2, ACTION_HEIGHT - 1)
        )
    ],
)
def test_a_click_acts_though_its_own_press_brings_or_removes_the_rows_caption(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    name: str,
    height: int,
) -> None:
    """It does what `Enter` and then the click would. Row 1 is row 0's twin and
    takes the `Enter`: it says what the typed text does to the caption, which a
    Revert that acts has undone again in row 0."""
    width, line, typed, action, comes = CAPTION_CLICKS[name]
    rig = _page(qtbot, [line, line, _line(SHORT, "accepted")], width)
    row, twin = rig.row(0), rig.row(1)
    assert twin.error_caption.isVisible() is not comes, "precondition: the twin's caption"
    _retype(qtbot, twin, typed)
    QTest.keyClick(twin.editor, Qt.Key.Key_Return)
    _settle()
    assert twin.error_caption.isVisible() is comes, "precondition: the twin's caption stayed"
    asked: list[tuple[int, bool]] = []
    rig.column.exclusionToggled.connect(
        lambda region_id, excluded: asked.append((region_id, excluded))
    )
    _retype(qtbot, row, typed)
    assert row.error_caption.isVisible() is not comes, "precondition: the caption, before"
    (button,) = [b for b in _buttons(row) if b.text() == action]

    _click_in_the_window(rig, button, height)

    done = (asked, row.editor.text(), row.editor.status)
    if action == "Remove":
        assert row.error_caption.isVisible() is comes, "precondition: the caption, after"
        assert done == ([(0, True)], typed, "edited"), "the click on Remove: (asked, text, status)"
    else:
        assert done == ([], SHORT, "reverted"), "the click on Revert: (asked, text, status)"


def test_a_press_that_hides_its_own_button_acts_on_nothing_else(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """Leaving the text edits the line: Accept goes, and Revert is where it was."""
    rig = _page(qtbot, [_line(SHORT, "proposed"), *[_line(SHORT, "accepted")] * 2], 380)
    row = rig.row()
    clicked: list[str] = []
    row.accept_button.clicked.connect(lambda: clicked.append("Accept"))
    row.revert_button.clicked.connect(lambda: clicked.append("Revert"))
    _retype(qtbot, row, "Fine. more")
    assert row.accept_button.isVisible() and not row.revert_button.isVisible(), "precondition"
    place = row.accept_button.geometry().center()

    _click_in_the_window(rig, row.accept_button, ACTION_HEIGHT // 2)

    done = (clicked, row.editor.text(), row.editor.status)
    assert done == ([], "Fine. more", "edited"), "the click on Accept: (clicked, text, status)"
    assert row.childAt(place) is row.revert_button, "precondition: Revert is not under the pointer"


@pytest.mark.parametrize(
    ("status", "typed", "onto_revert"),
    [
        pytest.param("accepted", "Fine. 1000", False, id="the-caption-comes"),
        pytest.param("accepted", None, False, id="nothing-typed"),
        pytest.param("edited", "Mine. 1000", True, id="onto-the-other-action"),
    ],
)
def test_a_press_on_an_action_released_somewhere_else_is_not_a_click(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    status: str,
    typed: str | None,
    onto_revert: bool,
) -> None:
    """Dragging off a button before letting go is how a press is taken back. The
    place is off the button both where it was at the press and where it is now."""
    rig = _page(qtbot, [STATUSES[status][0], *[_line(SHORT, "accepted")] * 2], 380)
    column, row = rig.column, rig.row()
    button = row.exclude_button
    if typed is None:
        _focus(qtbot, row.editor)
    else:
        _retype(qtbot, row, typed)
    text = row.editor.text()
    assert not row.error_caption.isVisible(), "precondition: the caption, before"
    asked: list[tuple[int, bool]] = []
    column.exclusionToggled.connect(lambda region_id, excluded: asked.append((region_id, excluded)))

    def place(widget: QWidget) -> QRect:
        return QRect(widget.mapTo(column, QPoint(0, 0)), widget.size())

    at_the_press = place(button)
    window, at = column.windowHandle(), at_the_press.center()
    assert column.childAt(at) is button, f"precondition: Remove is not at {at}"
    left, plain = Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier
    QTest.mousePress(window, left, plain, at)
    _settle()
    assert button.hasFocus(), "precondition: the press missed Remove"
    away = QPoint(at.x(), column.height() - 20)  # under the last row
    if onto_revert:
        away = place(row.revert_button).center()
        assert column.childAt(away) is row.revert_button, "precondition: Revert is not there"
    assert not any(r.contains(away) for r in (at_the_press, place(button))), "precondition"
    QTest.mouseMove(window, away)
    _settle()
    QTest.mouseRelease(window, left, plain, away)
    _settle()

    assert row.error_caption.isVisible() is (typed is not None), "precondition: the caption"
    done = (asked, row.editor.text(), row.editor.status)
    assert done == ([], text, "edited" if typed else status), "(asked, text, status)"


def test_a_release_only_where_a_pressed_action_has_moved_to_is_not_a_click(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """The caption comes and pushes Remove down. Its lower lines are now where it
    was not when it was pressed: decided as the safer reading for Remove."""
    rig = _page(qtbot, [_line(SHORT, "accepted")] * 3, 380)
    column, row = rig.column, rig.row()
    button = row.exclude_button
    _retype(qtbot, row, "Fine. 1000")
    asked: list[tuple[int, bool]] = []
    column.exclusionToggled.connect(lambda region_id, excluded: asked.append((region_id, excluded)))

    def place() -> QRect:
        return QRect(button.mapTo(column, QPoint(0, 0)), button.size())

    at_the_press = place()
    window, left, plain = (
        column.windowHandle(),
        Qt.MouseButton.LeftButton,
        Qt.KeyboardModifier.NoModifier,
    )
    QTest.mousePress(window, left, plain, at_the_press.center())
    _settle()
    assert button.hasFocus() and row.error_caption.isVisible(), "precondition: press and caption"
    below = QPoint(at_the_press.center().x(), place().bottom() - 1)
    assert place().contains(below) and not at_the_press.contains(below), (
        f"precondition: Remove went from {at_the_press} to {place()}"
    )
    QTest.mouseMove(window, below)
    _settle()
    QTest.mouseRelease(window, left, plain, below)
    _settle()

    done = (asked, row.editor.text(), row.editor.status)
    assert done == ([], "Fine. 1000", "edited"), "(asked, text, status)"


def test_an_action_clicked_again_after_the_list_scrolled_acts_again(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    _cut(rig, 200, 0)
    button = rig.row(1).exclude_button
    asked: list[tuple[int, bool]] = []
    rig.column.exclusionToggled.connect(
        lambda region_id, excluded: asked.append((region_id, excluded))
    )

    _click_in_the_window(rig, button, ACTION_HEIGHT // 2)
    assert asked == [(1, True)], "precondition: the first click"
    before = _seen(rig, button)
    rig.column.list.verticalScrollBar().setValue(rig.item(0).height())
    _settle()
    assert not before.intersects(_seen(rig, button)), "precondition: Remove did not move"
    _click_in_the_window(rig, button, ACTION_HEIGHT // 2)

    assert asked == [(1, True)] * 2, f"the two clicks on Remove asked for {asked}"


def test_revert_clicked_again_under_a_caption_that_has_come_acts_again(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _page(qtbot, [STATUSES["edited"][0], *[_line(SHORT, "accepted")] * 2], 380)
    row = rig.row()

    _click_in_the_window(rig, row.revert_button, ACTION_HEIGHT // 2)
    assert (row.editor.text(), row.editor.status) == (SHORT, "reverted"), "precondition: once"
    _retype(qtbot, row, "Fine. 1000")
    QTest.keyClick(row.editor, Qt.Key.Key_Return)
    _settle()
    assert row.editor.status == "edited" and row.error_caption.isVisible(), "precondition"
    _click_in_the_window(rig, row.revert_button, ACTION_HEIGHT // 2)

    assert (row.editor.text(), row.editor.status) == (SHORT, "reverted"), "the second Revert"


# =============================================================================
# AC-8 - spacing and height
# =============================================================================


def _visual_lines(row: TranslationRow) -> int:
    return row.editor.document().firstBlock().layout().lineCount()


@pytest.mark.parametrize("width", [380, 560])
def test_a_short_row_is_its_text_and_44_px_of_padding_and_actions(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    """Measured on rows in a column: each item is as tall as its row needs, from
    the first fit on (C-4)."""
    rig = _statuses(qtbot, width, BARE)
    assert S2 + S1 + ACTION_HEIGHT + S1 == 44, "fixture: the settled numbers"
    expected = {
        "above the text": S2,
        "left of the glyph": S2,
        "glyph to ordinal": S1,
        "ordinal to text": S1,
        "text to actions": [S1],
        "under the actions": [S1],
    }
    for i, name in enumerate(BARE):
        row = rig.row(i)
        assert _visual_lines(row) == 1, f"precondition: {name}"
        assert not row.error_caption.isVisible(), f"precondition: a {name} row shows a caption"
        shown = _buttons(row)
        if len(shown) == 2:
            _assert_fits(row)
        measured = {
            "above the text": _top(row.editor),
            "left of the glyph": _left(row.gutter),
            "glyph to ordinal": _left(row.badge) - _right(row.gutter),
            "ordinal to text": _left(row.editor) - _right(row.badge),
            "text to actions": sorted({_top(b) - _bottom(row.editor) for b in shown}),
            "under the actions": sorted({row.height() - _bottom(b) for b in shown}),
        }
        assert measured == expected, name
        assert row.height() == row.editor.height() + 44, name
    _assert_none(_item_faults(rig))


def _hidden_text(rig: _Rig, index: int) -> list[str]:
    """Every way the row's text is not wholly visible (MT-196's sense)."""
    row, editor = rig.row(index), rig.row(index).editor
    area, cursor = editor.viewport().rect(), QTextCursor(editor.document())
    hidden, faults = [], []
    for position in range(len(editor.text()) + 1):
        cursor.setPosition(position)
        if not area.contains(editor.cursorRect(cursor)):
            hidden.append(position)
    if hidden:
        faults.append(f"{len(hidden)} caret positions are hidden, first {hidden[0]}")
    ranges = (editor.horizontalScrollBar().maximum(), editor.verticalScrollBar().maximum())
    if ranges != (0, 0):
        faults.append(f"the editor scrolls by {ranges}")
    if not editor.rect().contains(editor.viewport().geometry()):
        faults.append("the text area runs outside the editor")
    if not row.rect().contains(editor.geometry()):
        faults.append("the editor runs outside the row")
    return faults + _item_faults(rig)


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_beside_a_long_text_the_glyph_and_the_number_stay_by_its_first_line(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _page(qtbot, [_line(SHORT, "accepted"), _line(LONG, "accepted")], width)
    short, row = rig.row(0), rig.row(1)
    assert _visual_lines(short) == 1, "precondition: the other row's text fits"
    assert _visual_lines(row) >= 3, f"precondition: {_visual_lines(row)} visual lines"

    assert _top(row.editor) == S2
    for cell in (row.gutter, row.badge):
        assert (_top(cell), cell.height()) == (S2, short.editor.height()), "(top, height)"
        assert cell.alignment() == Qt.AlignmentFlag.AlignCenter
    _assert_none(_hidden_text(rig, 1))


# =============================================================================
# AC-9 - the caption: its place, and as tall as its text (MT-198 wraps it)
# =============================================================================


def _text_left(row: TranslationRow) -> int:
    """Where the row's text starts: the editor's caret at position 0."""
    area, start = row.editor.viewport(), QTextCursor(row.editor.document())
    return area.mapTo(row, row.editor.cursorRect(start).topLeft()).x()


def _text_area(caption: QLabel) -> QRect:
    """The caption's contents rectangle, in the row's coordinates."""
    return caption.contentsRect().translated(caption.pos())


def _lines_at(
    caption: QLabel,
    width: int,
    wrap: QTextOption.WrapMode = QTextOption.WrapMode.WrapAtWordBoundaryOrAnywhere,
) -> QTextLayout:
    """The caption's text as this test lays it out: plain, in the caption's font,
    each line `width` px wide. `lineCount()` is how many lines it takes."""
    layout, option = QTextLayout(caption.text(), caption.font()), QTextOption()
    option.setWrapMode(wrap)
    layout.setTextOption(option)
    layout.beginLayout()
    y = 0.0
    while (line := layout.createLine()).isValid():
        line.setLineWidth(width)
        line.setPosition(QPointF(0, y))
        y += line.height()
    layout.endLayout()
    return layout


def _height_faults(caption: QLabel) -> list[str]:
    """As tall as the lines its text takes at its width, and no taller."""
    lines = _lines_at(caption, caption.contentsRect().width()).lineCount()
    metrics = caption.fontMetrics()
    least, most = lines * metrics.height(), lines * metrics.lineSpacing()
    if least <= caption.height() <= most:
        return []
    return [f"it is {caption.height()} px high, its text takes {lines} lines: {least} to {most} px"]


def _caption_faults(row: TranslationRow) -> list[str]:
    caption, editor, faults = row.error_caption, row.editor, []
    if _top(caption) != _bottom(editor) + S1:
        faults.append(f"it starts at y {_top(caption)}, the text ends at {_bottom(editor)}")
    first = min(_top(button) for button in _buttons(row))
    if first != _bottom(caption) + S1:
        faults.append(f"it ends at y {_bottom(caption)}, the actions start at {first}")
    area = _text_area(caption)
    if (area.left(), area.right() + 1) != (_text_left(row), _right(editor)):
        faults.append(
            f"its text area spans x {area.left()} to {area.right() + 1}, the row's text starts at"
            f" {_text_left(row)} and the editor ends at {_right(editor)}"
        )
    return faults + _height_faults(caption)


@pytest.mark.parametrize("width", [280, 560])
def test_a_caption_is_as_tall_as_its_text_and_sits_between_the_text_and_the_actions(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _page(qtbot, [line for line, _ in CAPTIONS.values()], width)
    for i, (_, text) in enumerate(CAPTIONS.values()):
        caption = rig.row(i).error_caption
        assert (caption.isVisible(), caption.text()) == (True, text), "fixture"

    _assert_none(
        [f"{name}: {f}" for i, name in enumerate(CAPTIONS) for f in _caption_faults(rig.row(i))]
    )
    _assert_none(_item_faults(rig))


def _numbers(rig: _Rig) -> Callable[[bool], None]:
    def show(on: bool) -> None:
        rig.row().set_line(
            _line(SHORT, "edited", ja="100" if on else "1000", final_en="It costs 1000.")
        )

    return show


def _save_error(rig: _Rig) -> Callable[[bool], None]:
    def show(on: bool) -> None:
        if on:  # a commit whose save is refused
            rig.saves[0].fail = OSError("disk is full")
            QTest.keyClicks(rig.row().editor, "!")
            QTest.keyClick(rig.row().editor, Qt.Key.Key_Return)
        else:
            rig.saves[0].fail = None
        rig.row().editor.flush()

    return show


@pytest.mark.parametrize(
    ("arrange", "text"),
    [
        pytest.param(_numbers, CAPTIONS["numbers"][1], id="numbers"),
        pytest.param(_save_error, "Not saved: disk is full", id="save-error"),
    ],
)
def test_a_caption_coming_and_going_moves_the_actions_and_not_the_text(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    arrange: Callable[[_Rig], Callable[[bool], None]],
    text: str,
) -> None:
    agreed = _line(SHORT, "edited", ja="1000", final_en="It costs 1000.")
    rig = _page(qtbot, [agreed, _line(SHORT, "accepted")], 560)
    row, show = rig.row(), arrange(rig)
    _focus(qtbot, row.editor)

    def lead() -> list[Rect]:
        return [_rect(widget) for widget in (row.gutter, row.badge, row.editor)]

    def actions() -> dict[str, Rect]:
        return {b.text(): _rect(b) for b in _buttons(row)}

    assert not row.error_caption.isVisible(), "precondition: a caption shows already"
    before = lead(), actions(), row.height()

    show(True)
    _settle()
    assert (row.error_caption.isVisible(), row.error_caption.text()) == (True, text), "fixture"
    _assert_none(_caption_faults(row))
    added = row.error_caption.height() + S1
    moved = {label: (x, y + added, w, h) for label, (x, y, w, h) in before[1].items()}
    assert (lead(), actions(), row.height()) == (before[0], moved, before[2] + added)
    _assert_none(_item_faults(rig))

    show(False)
    _settle()
    assert not row.error_caption.isVisible(), "fixture: the caption stayed"
    assert (lead(), actions(), row.height()) == before
    _assert_none(_item_faults(rig))


# =============================================================================
# AC-10 - the row's own marks go round all of it
# =============================================================================


def _colour(token: str) -> str:
    return QColor(tokens_gen.TOKENS[token]).name()


def _role(role: str) -> str:
    return QColor(PALETTE[role]).name()


def _grab(widget: QWidget) -> QImage:
    """The window's painted pixels over `widget`."""
    _settle()
    window = widget.window()
    return window.grab(QRect(widget.mapTo(window, QPoint(0, 0)), widget.size())).toImage()


def _pixels(image: QImage, rect: QRect) -> Counter[str]:
    assert image.rect().contains(rect), f"fixture: {rect.getRect()} is not in the image"
    return Counter(
        image.pixelColor(x, y).name()
        for y in range(rect.top(), rect.bottom() + 1)
        for x in range(rect.left(), rect.right() + 1)
    )


def _ring(image: QImage, depth: int, skip: int) -> dict[str, set[str]]:
    """Each side's colours along the line `depth` px in, `skip` px off its ends."""
    w, h = image.width(), image.height()
    sides = {
        "top": QRect(skip, depth, w - 2 * skip, 1),
        "bottom": QRect(skip, h - 1 - depth, w - 2 * skip, 1),
        "left": QRect(depth, skip, 1, h - 2 * skip),
        "right": QRect(w - 1 - depth, skip, 1, h - 2 * skip),
    }
    return {side: set(_pixels(image, rect)) for side, rect in sides.items()}


def _all_sides(colour: str) -> dict[str, set[str]]:
    return {side: {colour} for side in ("top", "bottom", "left", "right")}


@pytest.mark.parametrize("width", [280, 560])
def test_a_failed_rows_frame_goes_round_the_actions_too(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    """At 280 px the strip is two lines, at 560 one."""
    rig = _statuses(qtbot, width, AMONG)
    row = rig.row(1)
    assert row.width() == rig.column.list.viewport().width(), "the row is not the list's width"
    image = _grab(row)

    assert _ring(image, 0, 0) == _all_sides(_colour("color.status.danger"))
    assert _ring(image, 1, 1) == _all_sides(_colour("color.surface.raised"))
    assert min(_top(button) for button in _buttons(row)) >= _bottom(row.editor), (
        "the actions are beside the text, so the frame goes under none of them"
    )


@pytest.mark.parametrize(
    ("name", "selected", "bar"),
    [("proposed", True, 3), ("edited", False, 2)],
    ids=["selected", "edited"],
)
def test_a_rows_bar_runs_its_full_height(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    name: str,
    selected: bool,
    bar: int,
) -> None:
    rig = _statuses(qtbot, 300, ("accepted", name, "accepted"))
    rig.column.select(1 if selected else 0)
    row = rig.row(1)
    image = _grab(row)
    columns = [set(_pixels(image, QRect(x, 0, 1, row.height()))) for x in range(bar + 1)]

    ground = _colour("color.surface.selected" if selected else "color.surface.raised")
    assert columns == [{_colour("color.accent.base")}] * bar + [{ground}]
    assert row.height() == rig.item(1).height(), "the bar stops short of the row's item"


def _places(row: TranslationRow) -> dict[str, Rect]:
    parts = {"the glyph": row.gutter, "the ordinal": row.badge, "the text": row.editor}
    return {name: _rect(widget) for name, widget in parts.items()} | {
        button.text(): _rect(button) for button in _buttons(row)
    }


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_selecting_hovering_and_changing_a_rows_status_move_none_of_its_parts(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    """Accept, then an edit, then Revert. An action that goes is gone; the rest,
    Remove among them, stay where they were."""
    rig = _statuses(qtbot, width, ("accepted", "proposed", "accepted"))
    row = rig.row(1)
    _assert_fits(row)
    places = _places(row)
    kept = {name: at for name, at in places.items() if name != "Accept"}

    rig.column.select(1)
    _settle()
    assert row.property("selected") is True, "fixture"
    assert _places(row) == places, "selecting"
    rig.column.set_hovered(1)
    _settle()
    assert row.property("hovered") is True, "fixture"
    assert _places(row) == places, "hovering"

    row.accept_button.click()
    _settle()
    assert (row.editor.status, _places(row)) == ("accepted", kept)

    _focus(qtbot, row.editor)
    QTest.keyClicks(row.editor, "!")
    QTest.keyClick(row.editor, Qt.Key.Key_Return)
    _settle()
    assert row.editor.status == "edited", "fixture"
    _assert_fits(row)
    assert {name: at for name, at in _places(row).items() if name != "Revert"} == kept

    row.revert_button.click()
    _settle()
    assert (row.editor.status, _places(row)) == ("reverted", kept)


#: How far along a button's side its rounded corner is over.
CORNER = 6


def _row_ground(row: TranslationRow) -> set[str]:
    """Inside the widest bar and the frame, and outside every part."""
    return set(_pixels(_grab(row), QRect(4, 2, 2, row.height() - 4)))


@pytest.mark.parametrize("ground", ["raised", "hover", "selected"])
def test_an_action_is_raised_with_a_hairline_edge_on_every_row_ground(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    ground: str,
) -> None:
    rig = _statuses(qtbot, 380, AMONG)
    row = rig.row(1)
    rig.column.select(1 if ground == "selected" else 0)
    rig.column.set_hovered(1 if ground == "hover" else None)
    assert _row_ground(row) == {_colour(f"color.surface.{ground}")}, "fixture: the row's ground"

    for button in _pair(row):
        image = _grab(button)
        edge, inside = _ring(image, 0, CORNER), _ring(image, 1, CORNER)
        assert edge == _all_sides(_colour("color.border.interactive")), button.text()
        assert inside == _all_sides(_colour("color.surface.raised")), button.text()


def test_under_high_contrast_a_selected_rows_actions_are_window_text_on_window(  # type: ignore[no-untyped-def]
    qtbot, sheet: Callable[[str], None]
) -> None:
    sheet(
        theme.compose_stylesheet(
            base_template(), hc_template(), high_contrast=True, palette=PALETTE
        )
    )
    rig = _statuses(qtbot, 380, AMONG)
    rig.column.select(1)
    row = rig.row(1)
    assert _row_ground(row) == {_role("Highlight")}, "fixture: the row is not selected"

    for button in _pair(row):
        image = _grab(button)
        assert _ring(image, 0, CORNER) == _all_sides(_role("WindowText")), button.text()
        assert _ring(image, 1, CORNER) == _all_sides(_role("Window")), button.text()
        label = _pixels(image, image.rect().adjusted(CORNER, 2, -CORNER, -2)).most_common(2)
        assert [colour for colour, _ in label] == [_role("Window"), _role("WindowText")], (
            f"{button.text()}: (ground, label)"
        )
