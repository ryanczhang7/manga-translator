"""MT-196: a long line wraps in its row and is wholly visible.

**"Wholly visible"** is measured through Qt (C-8), never through a helper the
editor exports: the caret rectangle at every caret position against the visible
text area, the editor's own scroll ranges, the editor inside the row, the row
against its list item, and the list's horizontal range. `_not_visible` returns
every way it does not hold, so an empty list is the claim and a failure reads as
the defect. The visible text area must also lie inside the editor: a viewport
left at an older, taller size reports every caret as inside itself while the
editor cuts the text off (measured on a throwaway wrapping widget in RED).

**Every geometry test states its precondition first**: the text is wider than a
text area at least one average character wide. The offscreen platform's fonts
are not the real ones, so nothing here compares with a pixel constant except the
36 px floor of `layout.md`, "Density" (AC-3).

**The single-line branches.** `_text_area`, `_visual_lines`, `_caret`,
`_put_caret` and `_hidden_carets` answer for a `QLineEdit` too: it has one
visual line and shows the characters between its two edges. That is what lets
the defect fail as "the first visible character is ..." and not as a missing
attribute.

**Negative controls.** A short text is wholly visible in the same column
(AC-1); the removed row's ink differs from the ordinary row's (AC-9); a bare
`QPlainTextEdit` under the `windows11` style paints no edge, and paints one
again once the style is put back (AC-12).

No test waits on a wall clock except the 100 ms of the timer test. Every rig is
a bare `TranslationColumn`, so there is no project and nothing to close.
"""

from __future__ import annotations

import re
import time
from collections import Counter
from collections.abc import Callable, Iterator
from dataclasses import dataclass, field

import pytest
from PySide6.QtCore import QEvent, QMimeData, QPoint, QPointF, QRect, Qt, QTimer
from PySide6.QtGui import (
    QColor,
    QDragEnterEvent,
    QDropEvent,
    QFocusEvent,
    QGuiApplication,
    QImage,
    QInputMethodEvent,
    QTextCursor,
    QTextOption,
)
from PySide6.QtTest import QTest
from PySide6.QtWidgets import (
    QApplication,
    QHBoxLayout,
    QLineEdit,
    QListWidgetItem,
    QPlainTextEdit,
    QWidget,
)

from mangatl.domain.line import Line
from mangatl.ui import theme, tokens_gen
from mangatl.ui.line_editor import LineEditor
from mangatl.ui.link import OrderedRegion
from mangatl.ui.stylesheet import base_template, hc_template
from mangatl.ui.workspace import TranslationColumn, TranslationRow, _row_accessible_text

# --- Fixture texts (C-8): invented, and the only long ones used -------------------
LONG = (
    "The ferry leaves the harbour at nine, so everyone who wants a seat by the window"
    " should be on the pier well before then, with a ticket already in hand."
)
TOKEN = "A" + "a" * 60 + "rgh!"
#: Double spaces, U+00A0, a combining mark, trailing spaces.
EXACT = "one two  three\u00a0four " * 6 + "Cafe\u0301  au lait "
SHORT = "Fine."

#: C-9's set, which is `str.splitlines`'s: every character it breaks on.
BREAKS = "\r\n\v\f\x1c\x1d\x1e\x85\u2028\u2029"

# --- Settled numbers --------------------------------------------------------------
COLUMN_MIN, COLUMN_NARROW, COLUMN_WIDE, COLUMN_MAX = 280, 300, 380, 560
ROW_FLOOR = 36  # layout.md, "Density"
DESIGN_SAVE_BOUND_MS = 500  # MT-017 AC-1
TIMER_GRAIN_MS = 20  # MT-060 C-1
FOCUS_WIDTH = 2  # AC-12: "the outermost two pixels"

NO = Qt.KeyboardModifier.NoModifier
CTRL = Qt.KeyboardModifier.ControlModifier
SHIFT = Qt.KeyboardModifier.ShiftModifier
Key = Qt.Key

PALETTE: dict[str, str] = {
    "Window": "#010203",
    "WindowText": "#FDFEFF",
    "Highlight": "#1A2B3C",
    "HighlightedText": "#C3B2A1",
    "DisabledText": "#4D5E6F",
}


# =============================================================================
# The rig
# =============================================================================


def _settle() -> None:
    for _ in range(4):
        QApplication.processEvents()


def _line(
    text: str, status: str = "accepted", *, index: int = 0, final_en: str | None = None
) -> Line:
    return Line(
        reading_index=index,
        source_ja=f"ja {chr(ord('a') + index)}",
        proposed_en=text,
        final_en=final_en,
        status=status,  # type: ignore[arg-type]
        edited_at=None,
        ocr_empty=False,
    )


@dataclass
class _Save:
    calls: list[tuple[str | None, str]] = field(default_factory=list)
    fail: Exception | None = None

    def __call__(self, final_en: str | None, status: str) -> None:
        if self.fail is not None:
            raise self.fail
        self.calls.append((final_en, status))


@dataclass
class _Rig:
    window: QWidget  # held: pytest-qt keeps only a weak reference
    column: TranslationColumn
    saves: list[_Save]
    statuses: list[str]

    def row(self, index: int = 1) -> TranslationRow:
        return self.column.row(index)

    def editor(self, index: int = 1) -> LineEditor:
        return self.column.row(index).editor

    def item(self, index: int = 1) -> QListWidgetItem:
        return self.column.list.item(index)

    def rect(self, index: int = 1) -> QRect:
        return self.column.list.visualItemRect(self.item(index))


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


@pytest.fixture(autouse=True)
def _clean_clipboard() -> Iterator[None]:
    yield
    QGuiApplication.clipboard().clear()


def _packaged() -> str:
    return theme.compose_stylesheet(base_template(), hc_template(), high_contrast=False, palette={})


def _high_contrast() -> str:
    return theme.compose_stylesheet(
        base_template(), hc_template(), high_contrast=True, palette=PALETTE
    )


def _fill(lines: list[Line]) -> tuple[TranslationColumn, list[_Save]]:
    column = TranslationColumn()
    saves = [_Save() for _ in lines]
    column.set_rows(
        [OrderedRegion(i, ((0, 0), (9, 0), (9, 9))) for i in range(len(lines))],
        [line.source_ja for line in lines],
        [line.proposed_en for line in lines],
        lines,
        list(saves),
    )
    return column, saves


def _show(qtbot, window: QWidget) -> None:  # type: ignore[no-untyped-def]
    qtbot.addWidget(window)
    with qtbot.waitExposed(window):
        window.show()
    window.activateWindow()
    qtbot.waitUntil(window.isActiveWindow)
    _settle()


def _rig(  # type: ignore[no-untyped-def]
    qtbot, middle: Line, *, width: int = COLUMN_NARROW, height: int = 700
) -> _Rig:
    """`middle` as the middle row of three, between two short ones."""
    column, saves = _fill([_line(SHORT), middle, _line(SHORT, index=2)])
    column.resize(width, height)
    _show(qtbot, column)
    assert column.width() == width, f"fixture: the column is {column.width()} px, not {width}"
    rig = _Rig(column, column, saves, [])
    rig.editor().statusChanged.connect(rig.statuses.append)
    return rig


def _focus(qtbot, widget: QWidget) -> None:  # type: ignore[no-untyped-def]
    widget.setFocus(Qt.FocusReason.OtherFocusReason)
    qtbot.waitUntil(widget.hasFocus)
    _settle()


def _key(widget: QWidget, key: Qt.Key, modifiers: Qt.KeyboardModifier = NO) -> None:
    QTest.keyClick(widget, key, modifiers)
    _settle()


def _save_timer(editor: LineEditor) -> QTimer:
    timers = editor.findChildren(QTimer)
    assert len(timers) == 1, f"expected the editor to own one QTimer, found {len(timers)}"
    return timers[0]


# =============================================================================
# The oracle
# =============================================================================


def _text_area(editor: QWidget) -> QRect:
    """The visible text area, in the editor's coordinates."""
    if isinstance(editor, QPlainTextEdit):
        return editor.viewport().geometry()
    assert isinstance(editor, QLineEdit)
    return editor.contentsRect()


def _visual_lines(editor: QWidget) -> int:
    if isinstance(editor, QPlainTextEdit):
        return editor.document().firstBlock().layout().lineCount()
    return 1


def _caret(editor: QWidget) -> int:
    if isinstance(editor, QPlainTextEdit):
        return editor.textCursor().position()
    assert isinstance(editor, QLineEdit)
    return editor.cursorPosition()


def _put_caret(editor: QWidget, position: int) -> None:
    if isinstance(editor, QPlainTextEdit):
        cursor = editor.textCursor()
        cursor.setPosition(position)
        editor.setTextCursor(cursor)
    else:
        assert isinstance(editor, QLineEdit)
        editor.setCursorPosition(position)
    _settle()


def _line_span(editor: QPlainTextEdit, line: int) -> tuple[int, int]:
    """(start, end) of a visual line; `end` is the next line's start."""
    laid_out = editor.document().firstBlock().layout().lineAt(line)
    return laid_out.textStart(), laid_out.textStart() + laid_out.textLength()


def _caret_line(editor: QPlainTextEdit) -> int:
    layout = editor.document().firstBlock().layout()
    return layout.lineForTextPosition(editor.textCursor().position()).lineNumber()


def _hidden_carets(editor: LineEditor) -> list[str]:
    """(a): the caret positions that are not in the visible text area."""
    length = len(editor.text())
    if isinstance(editor, QLineEdit):
        area = editor.contentsRect()
        first = editor.cursorPositionAt(area.topLeft())
        last = editor.cursorPositionAt(area.topRight())
        if (first, last) == (0, length):
            return []
        return [f"the first visible character is {first} and the last {last}, of 0 to {length}"]
    area = editor.viewport().rect()
    cursor = QTextCursor(editor.document())
    hidden = []
    for position in range(length + 1):
        cursor.setPosition(position)
        rect = editor.cursorRect(cursor)
        if not area.contains(rect):
            hidden.append((position, rect.getRect()))
    if not hidden:
        return []
    return [f"{len(hidden)} caret positions outside {area.getRect()}, first {hidden[0]}"]


def _not_visible(rig: _Rig, index: int = 1) -> list[str]:
    """Every way the row's text is not wholly visible; `[]` when it is."""
    view, row, editor = rig.column.list, rig.row(index), rig.editor(index)
    view.scrollToItem(rig.item(index))
    _settle()
    faults = _hidden_carets(editor)
    if isinstance(editor, QPlainTextEdit):
        for name, bar in (
            ("horizontal", editor.horizontalScrollBar()),
            ("vertical", editor.verticalScrollBar()),
        ):
            state = (bar.minimum(), bar.maximum(), bar.value())
            if state != (0, 0, 0):
                faults.append(f"the editor scrolls: {name} (min, max, value) {state}")
    if not editor.rect().contains(_text_area(editor)):
        faults.append(
            f"the text area {_text_area(editor).getRect()} runs outside the editor"
            f" {editor.rect().getRect()}"
        )
    if not row.rect().contains(editor.geometry()):
        faults.append(
            f"the editor {editor.geometry().getRect()} runs outside the row {row.rect().getRect()}"
        )
    if row.height() != rig.rect(index).height():
        faults.append(f"the row is {row.height()} px in an item of {rig.rect(index).height()}")
    if view.horizontalScrollBar().maximum() != 0:
        faults.append(f"the list scrolls sideways by {view.horizontalScrollBar().maximum()}")
    return faults


def _assert_visible(rig: _Rig, index: int = 1) -> None:
    faults = _not_visible(rig, index)
    assert faults == [], "the text is not wholly visible: " + "; ".join(faults)


def _assert_long(editor: LineEditor) -> None:
    """The long-text precondition, before anything else is asserted."""
    text, metrics = editor.text(), editor.fontMetrics()
    width = _text_area(editor).width()
    if isinstance(editor, QPlainTextEdit):
        width -= 2 * int(editor.document().documentMargin())
    assert not re.search(f"[{BREAKS}]", text), "precondition: the text is one logical line"
    assert width >= metrics.averageCharWidth(), (
        f"precondition: the text area is {width} px, under one character"
        f" ({metrics.averageCharWidth()} px)"
    )
    assert metrics.horizontalAdvance(text) > width, "precondition: the text fits; it is not long"


def _assert_lines(editor: LineEditor, at_least: int) -> None:
    lines = _visual_lines(editor)
    assert lines >= at_least, (
        f"the text does not wrap: it occupies {lines} visual line(s), expected at least {at_least}"
    )


def _middle(editor: LineEditor) -> int:
    """A caret position inside a middle visual line, away from its two ends."""
    _assert_long(editor)
    _assert_lines(editor, 3)
    start, end = _line_span(editor, 1)
    return (start + end) // 2


# =============================================================================
# AC-1, AC-2 - the text is wholly visible at every width
# =============================================================================


@pytest.mark.parametrize("width", [COLUMN_NARROW, COLUMN_WIDE])
def test_a_long_line_is_wholly_visible_when_the_column_is_shown(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    """AC-1, the defect: nothing has been pressed or clicked."""
    rig = _rig(qtbot, _line(LONG), width=width)
    _assert_long(rig.editor())

    _assert_visible(rig)
    _assert_lines(rig.editor(), 2)


@pytest.mark.parametrize("width", [COLUMN_NARROW, COLUMN_WIDE])
def test_a_short_line_is_wholly_visible_on_one_visual_line(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    """AC-1's control: the check does not reject everything."""
    rig = _rig(qtbot, _line(LONG), width=width)

    _assert_visible(rig, 0)
    assert _visual_lines(rig.editor(0)) == 1


@pytest.mark.parametrize(
    ("width", "text"),
    [
        pytest.param(COLUMN_MIN, LONG, id="280-long"),
        pytest.param(COLUMN_MAX, LONG, id="560-long"),
        pytest.param(COLUMN_MIN, TOKEN, id="280-one-unbroken-token"),
    ],
)
def test_a_long_line_is_wholly_visible_at_the_columns_limits(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
    text: str,
) -> None:
    """AC-2; a token that cannot fit breaks inside itself."""
    rig = _rig(qtbot, _line(text), width=width)
    _assert_long(rig.editor())

    _assert_visible(rig)


# =============================================================================
# AC-3 - the row follows the text
# =============================================================================


def _heights(rig: _Rig, index: int = 1) -> tuple[int, int]:
    """(row, list item)."""
    return rig.row(index).height(), rig.rect(index).height()


def _assert_grew(rig: _Rig, short: tuple[int, int]) -> None:
    _assert_long(rig.editor())
    row, item = _heights(rig)
    assert row > short[0] and item > short[1], (
        f"the row did not grow with its text: (row, item) {short} -> {(row, item)}"
    )
    _assert_visible(rig)
    assert rig.rect(2).top() >= rig.rect(1).top() + rig.row(1).height(), (
        "the next row overlaps this one"
    )


def _assert_short_again(rig: _Rig, short: tuple[int, int]) -> None:
    assert _heights(rig) == short, "the row did not return to its short height"
    assert _heights(rig) == _heights(rig, 2), "a row short from the start has another height"
    assert short[0] >= ROW_FLOOR


@pytest.mark.parametrize("shorten", ["delete", "Esc", "Ctrl+R"])
def test_the_row_grows_as_a_long_line_is_typed_and_shrinks_back(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    shorten: str,
) -> None:
    rig = _rig(qtbot, _line(SHORT))
    editor = rig.editor()
    short = _heights(rig)
    _focus(qtbot, editor)
    _key(editor, Key.Key_End)
    QTest.keyClicks(editor, " " + LONG)
    _settle()
    assert editor.text() == f"{SHORT} {LONG}", "fixture: the text was not typed"
    _assert_grew(rig, short)

    if shorten == "delete":
        editor.selectAll()
        _key(editor, Key.Key_Delete)
        assert editor.text() == ""
        _assert_short_again(rig, short)
        QTest.keyClicks(editor, SHORT)
        _settle()
    elif shorten == "Esc":
        _key(editor, Key.Key_Escape)
    else:
        _key(editor, Key.Key_R, CTRL)

    assert editor.text() == SHORT
    _assert_short_again(rig, short)


@pytest.mark.parametrize("taker", ["row", "editor"])
def test_the_row_follows_a_line_set_from_the_store(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    taker: str,
) -> None:
    """`set_line`, on the row and on the editor itself: long, then short."""
    rig = _rig(qtbot, _line(SHORT))
    target = rig.row() if taker == "row" else rig.editor()
    short = _heights(rig)
    target.set_line(_line(LONG, index=1))
    _settle()
    _assert_grew(rig, short)

    target.set_line(_line(SHORT, index=1))
    _settle()
    _assert_short_again(rig, short)


def test_reverting_a_long_edit_to_a_short_proposal_gives_the_row_its_short_height(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
) -> None:
    """The row starts tall: its long text is a committed edit."""
    rig = _rig(qtbot, _line(SHORT, "edited", final_en=LONG), width=COLUMN_MAX)
    _assert_grew(rig, _heights(rig, 2))
    _focus(qtbot, rig.editor())
    _key(rig.editor(), Key.Key_R, CTRL)

    assert (rig.editor().text(), rig.statuses) == (SHORT, ["reverted"])
    _assert_short_again(rig, _heights(rig, 2))


# =============================================================================
# AC-4 - the row follows the width
# =============================================================================


@pytest.mark.parametrize("height", [700, 260], ids=["no-scroll-bar", "list-scrolls"])
def test_the_row_follows_the_columns_width_and_nothing_is_committed(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    height: int,
) -> None:
    """560 -> 280 -> 560. In the short column the list's own scroll bar comes
    and goes with the row's height, which is a second change of width."""
    rig = _rig(qtbot, _line(LONG), width=COLUMN_MAX, height=height)
    editor = rig.editor()
    _assert_long(editor)
    wide, wide_lines = _heights(rig), _visual_lines(editor)
    _assert_visible(rig)

    rig.column.resize(COLUMN_MIN, height)
    _settle()
    _assert_long(editor)
    narrow = _heights(rig)
    assert _visual_lines(editor) > wide_lines
    assert narrow[0] > wide[0] and narrow[1] > wide[1], f"(row, item) {wide} -> {narrow}"
    _assert_visible(rig)

    rig.column.resize(COLUMN_MAX, height)
    _settle()
    assert (_heights(rig), _visual_lines(editor)) == (wide, wide_lines)
    _assert_visible(rig)

    assert editor.text() == LONG
    assert rig.statuses == []
    assert not _save_timer(editor).isActive(), "resizing started a save"
    editor.flush()
    assert rig.saves[1].calls == []


# =============================================================================
# AC-5 - a visual wrap is never a character
# =============================================================================


@pytest.mark.parametrize("text", [LONG, EXACT, TOKEN], ids=["long", "exact", "token"])
def test_the_text_read_back_from_a_wrapped_line_is_the_text_given(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    text: str,
) -> None:
    rig = _rig(qtbot, _line(text))
    _assert_lines(rig.editor(), 3)

    assert rig.editor().text() == text


def test_enter_saves_a_wrapped_line_exactly_as_typed(qtbot, base_sheet: None) -> None:  # type: ignore[no-untyped-def]
    rig = _rig(qtbot, _line(EXACT))
    editor = rig.editor()
    _assert_lines(editor, 3)
    _focus(qtbot, editor)
    _put_caret(editor, len(EXACT))
    QTest.keyClicks(editor, "then  tea ")
    _key(editor, Key.Key_Return)
    editor.flush()

    assert rig.saves[1].calls == [(EXACT + "then  tea ", "edited")]


def test_focusing_and_leaving_a_wrapped_proposal_commits_nothing(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """The proposal holds U+00A0: a text read back changed would look edited."""
    rig = _rig(qtbot, _line(EXACT, "proposed"), width=COLUMN_MAX)
    editor = rig.editor()
    _assert_lines(editor, 3)
    _focus(qtbot, editor)
    _focus(qtbot, rig.editor(2))
    assert not _save_timer(editor).isActive()
    editor.flush()

    assert (editor.status, rig.statuses, rig.saves[1].calls) == ("proposed", [], [])


def test_accepting_a_wrapped_proposal_saves_no_text_of_its_own(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _rig(qtbot, _line(EXACT, "proposed"), width=COLUMN_MAX)
    _assert_lines(rig.editor(), 3)
    _focus(qtbot, rig.editor())
    _key(rig.editor(), Key.Key_Return, CTRL)
    rig.editor().flush()

    assert rig.saves[1].calls == [(None, "accepted")]


# =============================================================================
# AC-6 - one logical line, by every way in
# =============================================================================


def _broken_and_whole() -> tuple[str, str]:
    """`LONG` with a run of line breaks where each of its first spaces was -
    every break character once, then two mixed runs - followed by what must be
    kept as it came; and the same as one logical line."""
    runs = [*BREAKS, "\r\n\r\n", "\n\u2029\x85"]
    words = LONG.split(" ")
    broken = words[0]
    for i, word in enumerate(words[1:]):
        broken += (runs[i] if i < len(runs) else " ") + word
    kept = "\t\u3000two  three\u00a0four "
    return f"{broken} \n {kept}\n", f"{LONG}   {kept} "


BROKEN, WHOLE = _broken_and_whole()


def _paste_with(key: Qt.Key, modifiers: Qt.KeyboardModifier) -> Callable[[LineEditor], None]:
    def paste(editor: LineEditor) -> None:
        QGuiApplication.clipboard().setText(BROKEN)
        QTest.keyClick(editor, key, modifiers)

    return paste


def _paste_from_the_menu(editor: LineEditor) -> None:
    QGuiApplication.clipboard().setText(BROKEN)
    menu = editor.createStandardContextMenu()
    try:
        paste = [a for a in menu.actions() if a.text().replace("&", "").startswith("Paste")]
        assert len(paste) == 1, f"fixture: the menu has {[a.text() for a in menu.actions()]}"
        assert paste[0].isEnabled(), "Paste is disabled"
        paste[0].trigger()
    finally:
        menu.deleteLater()


def _drop(editor: LineEditor) -> None:
    target = editor.viewport() if isinstance(editor, QPlainTextEdit) else editor
    mime = QMimeData()
    mime.setText(BROKEN)
    at, copy, left = target.rect().center(), Qt.DropAction.CopyAction, Qt.MouseButton.LeftButton
    QApplication.sendEvent(target, QDragEnterEvent(at, copy, mime, left, NO))
    QApplication.sendEvent(target, QDropEvent(QPointF(at), copy, mime, left, NO))


def _input_method(editor: LineEditor) -> None:
    event = QInputMethodEvent()
    event.setCommitString(BROKEN)
    QApplication.sendEvent(editor, event)


@pytest.mark.parametrize(
    "enter",
    [
        pytest.param(_paste_with(Key.Key_V, CTRL), id="Ctrl+V"),
        pytest.param(_paste_with(Key.Key_Insert, SHIFT), id="Shift+Insert"),
        pytest.param(_paste_from_the_menu, id="context-menu"),
        pytest.param(_drop, id="drop"),
        pytest.param(lambda editor: editor.insert(BROKEN), id="insert"),
        pytest.param(lambda editor: editor.setText(BROKEN), id="setText"),
        pytest.param(_input_method, id="input-method"),
    ],
)
def test_text_with_line_breaks_becomes_one_wholly_visible_logical_line(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    enter: Callable[[LineEditor], None],
) -> None:
    """Each run of breaks is one space and everything else is kept; undoing it
    does not bring a break back either (C-3: every way text enters)."""
    assert set(BREAKS) <= set(BROKEN) and WHOLE.splitlines() == [WHOLE], "fixture"
    rig = _rig(qtbot, _line(SHORT))
    editor = rig.editor()
    _focus(qtbot, editor)
    editor.clear()
    enter(editor)
    _settle()

    assert editor.text() == WHOLE
    if isinstance(editor, QPlainTextEdit):
        assert editor.document().blockCount() == 1, "the text is more than one block"
    _assert_long(editor)
    _assert_visible(rig)

    for _ in range(3):
        _key(editor, Key.Key_Z, CTRL)
        assert not re.search(f"[{BREAKS}]", editor.text()), "undo brought a line break back"


def test_the_caret_stands_after_text_pasted_into_the_middle(qtbot, base_sheet: None) -> None:  # type: ignore[no-untyped-def]
    """C-3: collapsing a run moves the caret with the text."""
    rig = _rig(qtbot, _line(SHORT))
    editor = rig.editor()
    _focus(qtbot, editor)
    _put_caret(editor, 2)
    QGuiApplication.clipboard().setText(BROKEN)
    _key(editor, Key.Key_V, CTRL)

    assert (editor.text(), _caret(editor)) == (f"Fi{WHOLE}ne.", 2 + len(WHOLE))


@pytest.mark.parametrize("key", [Key.Key_Return, Key.Key_Enter], ids=["Return", "Enter"])
@pytest.mark.parametrize("where", ["start", "middle", "end"])
def test_shift_enter_in_a_wrapped_line_inserts_and_commits_nothing(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    key: Qt.Key,
    where: str,
) -> None:
    rig = _rig(qtbot, _line(LONG))
    editor = rig.editor()
    _focus(qtbot, editor)
    _put_caret(editor, {"start": 0, "middle": _middle(editor), "end": len(LONG)}[where])
    _key(editor, key, SHIFT)
    editor.flush()

    assert editor.text() == LONG
    assert (rig.statuses, rig.saves[1].calls) == ([], [])


# =============================================================================
# AC-7 - keys, saving and focus, with the caret on a middle visual line
# =============================================================================


def _editing(qtbot, line: Line) -> tuple[_Rig, LineEditor, int]:  # type: ignore[no-untyped-def]
    """The middle row focused, its caret on a middle visual line."""
    rig = _rig(qtbot, line, width=COLUMN_MAX)
    editor = rig.editor()
    _focus(qtbot, editor)
    position = _middle(editor)
    _put_caret(editor, position)
    return rig, editor, position


def _typed(text: str, position: int, typed: str = "Z") -> str:
    return text[:position] + typed + text[position:]


@pytest.mark.parametrize(
    ("key", "modifiers"),
    [
        pytest.param(Key.Key_Return, NO, id="Return"),
        pytest.param(Key.Key_Enter, NO, id="Enter"),
        pytest.param(Key.Key_Return, CTRL, id="Ctrl+Return-on-a-dirty-line"),
    ],
)
def test_enter_mid_wrap_commits_the_whole_text_and_one_timer_saves_the_latest(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    key: Qt.Key,
    modifiers: Qt.KeyboardModifier,
) -> None:
    rig, editor, position = _editing(qtbot, _line(LONG, "proposed"))
    QTest.keyClicks(editor, "Z")
    QTest.keyClick(editor, key, modifiers)
    timer = _save_timer(editor)
    assert (editor.text(), rig.statuses) == (_typed(LONG, position), ["edited"])
    assert timer.isActive() and timer.isSingleShot()
    assert timer.interval() <= DESIGN_SAVE_BOUND_MS
    assert rig.saves[1].calls == [], "a commit does not save inline"

    time.sleep(0.1)  # blocks the event loop: the timer cannot fire
    QTest.keyClicks(editor, "Y")
    QTest.keyClick(editor, key, modifiers)
    left = timer.remainingTime()
    assert left <= DESIGN_SAVE_BOUND_MS - 100 + TIMER_GRAIN_MS, (
        f"{left} ms left: the second commit restarted the save timer"
    )
    editor.flush()

    assert rig.saves[1].calls == [(_typed(LONG, position, "ZY"), "edited")]
    assert not timer.isActive()


def test_escape_mid_wrap_restores_the_whole_value_editing_began_with(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig, editor, _ = _editing(qtbot, _line(SHORT, "edited", final_en=EXACT))
    QTest.keyClicks(editor, "scratch")
    _key(editor, Key.Key_Escape)
    editor.flush()

    assert (editor.text(), editor.status) == (EXACT, "edited")
    assert (rig.statuses, rig.saves[1].calls) == ([], [])


def test_ctrl_r_mid_wrap_restores_the_whole_proposal(qtbot, base_sheet: None) -> None:  # type: ignore[no-untyped-def]
    rig, editor, _ = _editing(qtbot, _line(EXACT, "edited", final_en=LONG))
    _key(editor, Key.Key_R, CTRL)
    editor.flush()

    assert (editor.text(), rig.statuses) == (EXACT, ["reverted"])
    assert rig.saves[1].calls == [(EXACT, "reverted")]


def test_ctrl_enter_mid_wrap_accepts_a_clean_proposal(qtbot, base_sheet: None) -> None:  # type: ignore[no-untyped-def]
    rig, editor, _ = _editing(qtbot, _line(LONG, "proposed"))
    _key(editor, Key.Key_Return, CTRL)
    editor.flush()

    assert (editor.text(), rig.statuses) == (LONG, ["accepted"])
    assert rig.saves[1].calls == [(None, "accepted")]


def test_a_failed_save_keeps_a_wrapped_line_and_the_next_flush_retries_it(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig, editor, position = _editing(qtbot, _line(LONG))
    rig.saves[1].fail = OSError("disk is full")
    QTest.keyClicks(editor, "Z")
    _key(editor, Key.Key_Return)
    editor.flush()
    _settle()
    assert (editor.text(), editor.property("saveError")) == (_typed(LONG, position), True)
    assert rig.row().error_caption.text() == "Not saved: disk is full"
    _assert_visible(rig)

    rig.saves[1].fail = None
    editor.flush()

    assert rig.saves[1].calls == [(_typed(LONG, position), "edited")]
    assert editor.property("saveError") is False


def test_a_context_menu_opening_mid_wrap_does_not_end_the_edit(qtbot, base_sheet: None) -> None:  # type: ignore[no-untyped-def]
    """Focus lost to a popup and handed back: no commit, and `Esc` still
    restores what the field held before it."""
    rig, editor, position = _editing(qtbot, _line(LONG))
    QTest.keyClicks(editor, "Z")
    popup = Qt.FocusReason.PopupFocusReason
    QApplication.sendEvent(editor, QFocusEvent(QEvent.Type.FocusOut, popup))
    QApplication.sendEvent(editor, QFocusEvent(QEvent.Type.FocusIn, popup))
    assert (editor.text(), rig.statuses) == (_typed(LONG, position), [])
    _key(editor, Key.Key_Escape)

    assert (editor.text(), rig.statuses) == (LONG, [])


@pytest.mark.parametrize(
    ("key", "modifiers"),
    [
        pytest.param(Key.Key_Tab, NO, id="Tab"),
        pytest.param(Key.Key_Backtab, SHIFT, id="Shift+Tab"),
    ],
)
@pytest.mark.parametrize("dirty", [False, True], ids=["clean", "dirty"])
def test_tab_leaves_a_wrapped_line_inserting_nothing_and_commits_only_an_edit(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    key: Qt.Key,
    modifiers: Qt.KeyboardModifier,
    dirty: bool,
) -> None:
    """`Tab` goes to one of the row's actions, `Shift+Tab` out of the row
    backwards, as they do from the single-line field (measured in RED)."""
    rig, editor, position = _editing(qtbot, _line(LONG))
    if dirty:
        QTest.keyClicks(editor, "Z")
    expected = _typed(LONG, position) if dirty else LONG
    _key(editor, key, modifiers)
    focused = QApplication.focusWidget()
    editor.flush()

    assert not editor.hasFocus(), "the key did not leave the field"
    assert focused is not None
    if key == Key.Key_Tab:
        assert focused in (rig.row().exclude_button, rig.row().revert_button)
    else:
        assert not rig.row().isAncestorOf(focused)
    assert editor.text() == expected
    assert rig.saves[1].calls == ([(expected, "edited")] if dirty else [])


# =============================================================================
# AC-8 - Up and Down
# =============================================================================


@pytest.mark.parametrize(
    ("start", "key", "caret_line", "current"),
    [
        pytest.param(0, Key.Key_Down, 1, 1, id="Down-on-the-first-line-moves-the-caret"),
        pytest.param(1, Key.Key_Up, 0, 1, id="Up-on-the-second-line-moves-the-caret"),
        pytest.param(-1, Key.Key_Down, None, 2, id="Down-on-the-last-line-moves-the-row"),
        pytest.param(0, Key.Key_Up, None, 0, id="Up-on-the-first-line-moves-the-row"),
    ],
)
def test_up_and_down_move_through_a_wrapped_line_and_then_to_the_next_row(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    start: int,
    key: Qt.Key,
    caret_line: int | None,
    current: int,
) -> None:
    """`caret_line` None: the key belongs to the list, and the editor's caret
    does not move (C-4)."""
    rig = _rig(qtbot, _line(LONG))
    editor = rig.editor()
    rig.column.select(1)
    _focus(qtbot, editor)
    _assert_long(editor)
    _assert_lines(editor, 3)
    first, _ = _line_span(editor, start % _visual_lines(editor))
    _put_caret(editor, first + 2)
    before = _caret(editor)
    assert _caret_line(editor) == start % _visual_lines(editor), "fixture: the caret's line"
    _key(editor, key)

    assert rig.column.list.currentRow() == current
    if caret_line is None:
        assert _caret(editor) == before
    else:
        assert _caret_line(editor) == caret_line
    editor.flush()
    assert editor.text() == LONG
    assert (rig.statuses, rig.saves[1].calls) == ([], [])


@pytest.mark.parametrize(
    ("key", "current"), [(Key.Key_Up, 0), (Key.Key_Down, 2)], ids=["Up", "Down"]
)
def test_up_and_down_in_a_line_that_fits_move_the_row(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    key: Qt.Key,
    current: int,
) -> None:
    rig = _rig(qtbot, _line(SHORT))
    rig.column.select(1)
    _focus(qtbot, rig.editor())
    _put_caret(rig.editor(), 2)
    _key(rig.editor(), key)

    assert rig.column.list.currentRow() == current
    assert (rig.editor().text(), rig.statuses) == (SHORT, [])


# =============================================================================
# AC-9 - ink and ground, on every visual line
# =============================================================================


def _colour(token: str) -> str:
    return QColor(tokens_gen.TOKENS[token]).name()


def _role(role: str) -> str:
    return QColor(PALETTE[role]).name()


def _grab(widget: QWidget) -> QImage:
    """The window's painted pixels over `widget`."""
    window = widget.window()
    return window.grab(QRect(widget.mapTo(window, QPoint(0, 0)), widget.size())).toImage()


def _line_paint(rig: _Rig, index: int) -> list[tuple[str, str]]:
    """(ground, ink) of each visual line: its most frequent colour and the most
    frequent after it, over the line's strip of the text area."""
    editor = rig.editor(index)
    _assert_long(editor)
    _assert_lines(editor, 3)
    _assert_visible(rig, index)
    view = rig.column.list
    assert view.viewport().rect().contains(rig.rect(index)), "precondition: the row is in view"
    image = _grab(editor.viewport())
    layout = editor.document().firstBlock().layout()
    cursor = QTextCursor(editor.document())
    painted = []
    for number in range(layout.lineCount()):
        cursor.setPosition(layout.lineAt(number).textStart())
        rect = editor.cursorRect(cursor)
        counts = Counter(
            image.pixelColor(x, y).name()
            for y in range(rect.top(), rect.bottom() + 1)
            for x in range(image.width())
        )
        common = [colour for colour, _ in counts.most_common(2)]
        painted.append((common[0], common[1] if len(common) > 1 else "no ink"))
    return painted


def _two_long_rows(qtbot) -> _Rig:  # type: ignore[no-untyped-def]
    """Row 1 ordinary, row 2 removed with its text kept; neither focused."""
    column, saves = _fill([_line(SHORT), _line(LONG, index=1), _line(LONG, "excluded", index=2)])
    column.resize(COLUMN_WIDE, 1000)
    _show(qtbot, column)
    assert QApplication.focusWidget() not in (column.row(1).editor, column.row(2).editor)
    return _Rig(column, column, saves, [])


def test_every_visual_line_has_its_ink_and_a_removed_lines_ink_is_quieter(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _two_long_rows(qtbot)
    ground = _colour("color.surface.sunken")
    ordinary, removed = set(_line_paint(rig, 1)), set(_line_paint(rig, 2))

    assert rig.editor(2).isReadOnly()
    assert ordinary != removed, "control: the two rows' inks cannot be told apart"
    assert ordinary == {(ground, _colour("color.text.primary"))}
    assert removed == {(ground, _colour("color.text.secondary"))}


def test_under_high_contrast_both_long_lines_are_window_text_on_window(  # type: ignore[no-untyped-def]
    qtbot, sheet: Callable[[str], None]
) -> None:
    sheet(_high_contrast())
    rig = _two_long_rows(qtbot)

    assert set(_line_paint(rig, 1)) == {(_role("Window"), _role("WindowText"))}
    assert set(_line_paint(rig, 2)) == {(_role("Window"), _role("WindowText"))}


# =============================================================================
# AC-10 - what assistive technology is told
# =============================================================================


def test_a_long_lines_accessible_text_holds_the_whole_line_once_and_follows_a_commit(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _rig(qtbot, _line(LONG, index=1))

    def told() -> str:
        return rig.item().data(Qt.ItemDataRole.AccessibleTextRole)

    ordinal = OrderedRegion(1, ()).ordinal
    before = told()
    assert before == _row_accessible_text(ordinal, 3, "ja b", rig.editor().line)
    assert before.count(LONG) == 1 and before.splitlines() == [before]

    _focus(qtbot, rig.editor())
    _put_caret(rig.editor(), len(LONG))
    QTest.keyClicks(rig.editor(), " Hurry")
    assert told() == before, "typing alone is not a commit"
    _key(rig.editor(), Key.Key_Return)

    assert told() == _row_accessible_text(ordinal, 3, "ja b", rig.editor().line)
    assert told().count(f"{LONG} Hurry") == 1 and told().splitlines() == [told()]


# =============================================================================
# AC-11 - focus moves nothing
# =============================================================================


def _shape(rig: _Rig) -> tuple[tuple[int, int, int, int], int, int]:
    """(text area, visual lines, row height)."""
    editor = rig.editor()
    return _text_area(editor).getRect(), _visual_lines(editor), rig.row().height()


def _assert_focus_moves_nothing(qtbot, rig: _Rig) -> None:  # type: ignore[no-untyped-def]
    """The row is `edited`, so the commit leaves the same actions beside it."""
    editor = rig.editor()
    _assert_long(editor)
    _assert_lines(editor, 2)
    rest = _shape(rig)
    _focus(qtbot, editor)
    assert _shape(rig) == rest, "taking focus moved the text"

    _put_caret(editor, len(editor.text()))
    _key(editor, Key.Key_Backspace)
    QTest.keyClicks(editor, "!")
    _key(editor, Key.Key_Return)
    assert (rig.statuses, editor.hasFocus()) == (["edited"], True), "fixture: no re-render"
    assert _shape(rig) == rest, "re-rendering while focused moved the text"

    _focus(qtbot, rig.editor(2))
    assert _shape(rig) == rest, "losing focus moved the text"


def test_focus_moves_neither_the_text_area_nor_the_wrap_nor_the_row(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _rig(qtbot, _line(SHORT, "edited", final_en=LONG), width=COLUMN_MAX)
    _assert_focus_moves_nothing(qtbot, rig)


# =============================================================================
# AC-12 - the edge under the style the app runs on
# =============================================================================


def _bare_control(parent: QWidget | None = None) -> QPlainTextEdit:
    """A `QPlainTextEdit` set up as C-2 says, and given no style of its own."""
    control = QPlainTextEdit(LONG, parent)
    control.setObjectName("rowEditor")
    control.setLineWrapMode(QPlainTextEdit.LineWrapMode.WidgetWidth)
    control.setWordWrapMode(QTextOption.WrapMode.WrapAtWordBoundaryOrAnywhere)
    control.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
    control.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
    control.setTabChangesFocus(True)
    return control


def _edge(widget: QWidget, depth: int) -> dict[str, list[str]]:
    """The outermost `depth` pixels at the midpoint of each side."""
    _settle()
    image = _grab(widget)
    w, h = image.width(), image.height()

    def at(x: int, y: int) -> str:
        return image.pixelColor(x, y).name()

    return {
        "top": [at(w // 2, d) for d in range(depth)],
        "bottom": [at(w // 2, h - 1 - d) for d in range(depth)],
        "left": [at(d, h // 2) for d in range(depth)],
        "right": [at(w - 1 - d, h // 2) for d in range(depth)],
    }


def _all_sides(colour: str, depth: int) -> dict[str, list[str]]:
    return {side: [colour] * depth for side in ("top", "bottom", "left", "right")}


@pytest.fixture
def windows11(qapp: QApplication, sheet: Callable[[str], None]) -> Iterator[None]:
    """The application on Qt's `windows11` style. A style that does not take is
    a failure, not a skip; and once the old one is back, a bare control must
    paint its border again, so nothing leaks into the next test."""
    sheet("")  # under a sheet the application's style reports no name
    before = qapp.style().name()
    assert before and before != "windows11", f"fixture: the suite's style is {before!r}"
    try:
        assert QApplication.setStyle("windows11") is not None, "this Qt has no windows11 style"
        assert qapp.style().name() == "windows11"
        yield
    finally:
        sheet("")
        QApplication.setStyle(before)
        restored = qapp.style().name()
        sheet(_packaged())
        control = _bare_control()
        control.setFocusPolicy(Qt.FocusPolicy.NoFocus)  # at rest: the border, not the ring
        control.resize(200, 80)
        control.show()
        painted = _edge(control, 1)
        control.close()
        sheet("")
    assert restored == before, f"the {before} style was not put back: {restored}"
    assert painted == _all_sides(_colour("color.border.interactive"), 1), (
        f"the windows11 style leaked: a bare editor paints {painted}"
    )


def _beside_a_control(qtbot) -> tuple[_Rig, QPlainTextEdit]:  # type: ignore[no-untyped-def]
    """The column and the bare control in one window."""
    column, saves = _fill([_line(SHORT), _line(LONG, index=1), _line(SHORT, index=2)])
    window = QWidget()
    layout = QHBoxLayout(window)
    layout.addWidget(column)
    control = _bare_control(window)
    control.setFixedSize(200, 80)
    layout.addWidget(control)
    window.resize(COLUMN_WIDE + 240, 700)
    _show(qtbot, window)
    return _Rig(window, column, saves, []), control


@pytest.mark.parametrize("contrast", [False, True], ids=["base", "high-contrast"])
def test_under_the_windows_11_style_the_editor_paints_its_border_and_its_focus_ring(
    qtbot,  # type: ignore[no-untyped-def]
    windows11: None,
    sheet: Callable[[str], None],
    contrast: bool,
) -> None:
    sheet(_high_contrast() if contrast else _packaged())
    border = _role("WindowText") if contrast else _colour("color.border.interactive")
    ring = _role("WindowText") if contrast else _colour("color.focus.ring")
    ground = _role("Window") if contrast else _colour("color.surface.sunken")
    rig, control = _beside_a_control(qtbot)
    editor = rig.editor()

    _focus(qtbot, rig.editor(0))
    assert _edge(control, FOCUS_WIDTH) == _all_sides(ground, FOCUS_WIDTH), (
        "control: a bare editor paints an edge at rest, so windows11 did not take effect"
    )
    assert _edge(editor, 1) == _all_sides(border, 1)

    _focus(qtbot, control)
    assert _edge(control, FOCUS_WIDTH) == _all_sides(ground, FOCUS_WIDTH), (
        "control: a bare editor paints a focus ring, so windows11 did not take effect"
    )

    _focus(qtbot, editor)
    assert _edge(editor, FOCUS_WIDTH) == _all_sides(ring, FOCUS_WIDTH)


def test_under_the_windows_11_style_focus_moves_nothing(  # type: ignore[no-untyped-def]
    qtbot, windows11: None, sheet: Callable[[str], None]
) -> None:
    sheet(_packaged())
    rig = _rig(qtbot, _line(SHORT, "edited", final_en=LONG), width=COLUMN_MAX)
    _assert_focus_moves_nothing(qtbot, rig)
