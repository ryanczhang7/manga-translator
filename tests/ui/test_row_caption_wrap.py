"""MT-198: a row's caption wraps and is wholly visible.

**Wholly shown** is measured here, through Qt, and not by anything the row
exports. The test lays the caption's own `text()` out itself - plain text, the
caption's font, the width of its contents rectangle, breaking inside a word that
is wider than the line - and asks the built caption for the same lines: as tall
as they are, and in its picture, on each of them, ink from where that line's
characters start to where they end. Ink anywhere on a line is not enough: a
caption that drops a word, or reads `<b>` as markup, has that too.

How the caption draws itself is not asked. The colour test reads the window's
pixels, and finds two colours because the offscreen platform does not smooth its
glyphs. Its fonts are about twice as wide as the real ones, so each test asserts
how its caption is laid out before it asserts what the row does about it.

The rig is MT-197's (`test_translation_row_stacked.py`): a shown column under the
packaged sheet, in which a height the list does not follow is a fault.
"""

from __future__ import annotations

from collections import Counter
from collections.abc import Callable, Iterator
from dataclasses import replace

import pytest
from PySide6.QtCore import QPointF, Qt
from PySide6.QtGui import QAccessible, QImage, QPainter, QTextOption
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication, QLabel
from test_translation_row_stacked import (
    CAPTIONS,
    COLUMN_WIDTHS,
    LONG,
    NUMBERS,
    PALETTE,
    S1,
    SHORT,
    STATUSES,
    _assert_focused_in_view,
    _assert_none,
    _assert_shown,
    _buttons,
    _caption_faults,
    _colour,
    _cut,
    _focus,
    _grab,
    _height_faults,
    _item_faults,
    _line,
    _lines_at,
    _packaged,
    _page,
    _pixels,
    _rect,
    _retype,
    _Rig,
    _role,
    _row_ground,
    _seen,
    _settle,
    _statuses,
    _tab_to_remove,
    _text_area,
    _text_left,
    _top,
    _visual_lines,
)

from mangatl.ui import theme
from mangatl.ui.stylesheet import base_template, hc_template
from mangatl.ui.workspace import TranslationRow

# --- Fixture captions, invented ----------------------------------------------------
FIVE = _line("6 7 8 9 10", "accepted", ja="1 2 3 4 5")
FIVE_TEXT = "Japanese 1, 2, 3, 4, 5; English 6, 7, 8, 9, 10 - numbers differ, check the page"
LONG_REASON = (
    "the project file could not be written because the folder it is in was moved or renamed"
)
LETTERS = "abcdefghij" * 8
MARKUP = "the <b>main</b> file &lt;old&gt; is in use"

WORD_ONLY = QTextOption.WrapMode.WordWrap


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


# =============================================================================
# Wholly shown
# =============================================================================


def _lines(caption: QLabel) -> int:
    """How many lines the caption's text takes at the width it has now."""
    return _lines_at(caption, caption.contentsRect().width()).lineCount()


def _rows_of_pixels(image: QImage) -> tuple[list[tuple[int, ...]], int]:
    """The picture's pixels, row by row, and the colour most of them have."""
    opaque = image.convertToFormat(QImage.Format.Format_RGB32)  # held: the view is into it
    flat = memoryview(opaque.constBits()).cast("I").tolist()
    width = image.width()
    rows = [tuple(flat[y * width : (y + 1) * width]) for y in range(image.height())]
    return rows, Counter(flat).most_common(1)[0][0]


def _ink(
    picture: tuple[list[tuple[int, ...]], int], top: float, bottom: float, left: int, right: int
) -> tuple[int, int] | None:
    """The first and last x, from `left`, of anything drawn in those rows of pixels."""
    rows, ground = picture
    xs = [
        x
        for row in rows[round(top) : round(bottom)]
        for x, pixel in enumerate(row[left:right])
        if pixel != ground
    ]
    return (min(xs), max(xs)) if xs else None


def _ink_faults(caption: QLabel) -> list[str]:
    """Every line whose characters are not all in the caption's picture."""
    area = caption.contentsRect()
    layout = _lines_at(caption, area.width())
    count = layout.lineCount()
    metrics = caption.fontMetrics()

    mine = QImage(area.width(), count * metrics.lineSpacing() + 2, QImage.Format.Format_RGB32)
    mine.fill(Qt.GlobalColor.white)
    painter = QPainter(mine)
    layout.draw(painter, QPointF(0, 0))
    painter.end()

    grabbed = caption.grab().toImage()
    assert grabbed.devicePixelRatio() == 1, "fixture: the picture is scaled"
    drawn, picture = _rows_of_pixels(mine), _rows_of_pixels(grabbed)
    pitch = metrics.height() if _height_faults(caption) else area.height() / count
    faults = []
    for i in range(count):
        line = layout.lineAt(i)
        wanted = _ink(drawn, line.y(), line.y() + line.height(), 0, area.width())
        assert wanted is not None, f"fixture: line {i + 1} of {caption.text()!r} is blank"
        top = area.top() + i * pitch
        got = _ink(picture, top, top + pitch, area.left(), area.right() + 1)
        if got is None or abs(got[0] - wanted[0]) > 2 or abs(got[1] - wanted[1]) > 2:
            faults.append(f"line {i + 1} of {count}: ink at x {got}, its characters run {wanted}")
    return faults


def _shown_faults(row: TranslationRow, text: str) -> list[str]:
    """Every way the row's caption is not wholly shown, the list item apart."""
    caption = row.error_caption
    if (caption.isVisible(), caption.text()) != (True, text):
        return [f"(shows, text()) is {(caption.isVisible(), caption.text())}"]
    faults = _height_faults(caption) + _ink_faults(caption)
    if not row.rect().contains(caption.geometry()):
        faults.append(f"{_rect(caption)} leaves the row, {row.width()} by {row.height()}")
    return [f"{text[:24]!r}: {fault}" for fault in faults]


def _sideways_faults(rig: _Rig) -> list[str]:
    bar = rig.column.list.horizontalScrollBar()
    return [f"the list scrolls sideways by {bar.maximum()}"] if bar.maximum() else []


def _refuse(qtbot, rig: _Rig, index: int, reason: str) -> str:  # type: ignore[no-untyped-def]
    """An edit of row `index` is committed and its save fails; the caption's text."""
    row = rig.row(index)
    rig.saves[index].fail = OSError(reason)
    _focus(qtbot, row.editor)
    QTest.keyClicks(row.editor, "!")
    QTest.keyClick(row.editor, Qt.Key.Key_Return)
    row.editor.flush()
    _settle()
    return f"Not saved: {reason}"


# =============================================================================
# AC-1 - every caption, on as many lines as it needs
# =============================================================================


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_every_caption_is_wholly_shown_however_narrow_the_column(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    lines = [*(line for line, _ in CAPTIONS.values()), FIVE, _line(SHORT, "accepted")]
    rig = _page(qtbot, lines, width)
    texts = [*(text for _, text in CAPTIONS.values()), FIVE_TEXT]
    texts.append(_refuse(qtbot, rig, len(texts), LONG_REASON))
    for index in (-2, -1):  # the two the criterion names
        caption = rig.row(index).error_caption
        need, room = caption.fontMetrics().horizontalAdvance(texts[index]), _text_area(caption)
        assert caption.text() == texts[index], "fixture"
        assert need > room.width() and _lines(caption) >= 2, (
            f"precondition: {need} px of text in {room.width()}"
        )

    _assert_none([f for i, text in enumerate(texts) for f in _shown_faults(rig.row(i), text)])
    _assert_none(_item_faults(rig) + _sideways_faults(rig))


def test_control_a_caption_that_fits_one_line_takes_one_line(qtbot, base_sheet: None) -> None:  # type: ignore[no-untyped-def]
    line, text = CAPTIONS["nothing-returned"]
    rig = _page(qtbot, [line, NUMBERS], 560)
    caption = rig.row().error_caption
    assert caption.text() == text and _lines(caption) == 1, "precondition: it does not fit"

    _assert_none(_shown_faults(rig.row(), text))
    assert caption.height() < 2 * caption.fontMetrics().height()


# =============================================================================
# A message that replaces another, and a message with a line break in it
# =============================================================================


def test_a_caption_already_showing_is_whole_when_another_message_replaces_it(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _page(qtbot, [NUMBERS, _line(SHORT, "accepted")], 560)
    row, caption = rig.row(), rig.row().error_caption
    _assert_none(_shown_faults(row, CAPTIONS["numbers"][1]))
    before = _lines(caption)

    text = _refuse(qtbot, rig, 0, LONG_REASON)
    assert _lines(caption) > before, "precondition: the new message takes no more lines"

    _assert_none(_shown_faults(row, text) + _item_faults(rig))


def _own_line_faults(caption: QLabel, lines: list[str]) -> list[str]:
    """Every one of `lines` whose ink is not on a line of its own. Each is drawn here
    by itself, so this does not ask `_lines_at`, which does not break at a "\\n"."""
    area, picture = caption.contentsRect(), _rows_of_pixels(caption.grab().toImage())
    pitch = caption.fontMetrics().height()
    faults = []
    for i, text in enumerate(lines):
        mine = QImage(area.width(), pitch, QImage.Format.Format_RGB32)
        mine.fill(Qt.GlobalColor.white)
        painter = QPainter(mine)
        painter.setFont(caption.font())
        painter.drawText(0, caption.fontMetrics().ascent(), text)
        painter.end()
        wanted = _ink(_rows_of_pixels(mine), 0, pitch, 0, area.width())
        assert wanted is not None and wanted[1] < area.width() - 1, f"fixture: {text!r}"
        top = area.top() + i * pitch
        got = _ink(picture, top, top + pitch, area.left(), area.right() + 1)
        if got is None or abs(got[0] - wanted[0]) > 2 or abs(got[1] - wanted[1]) > 2:
            faults.append(f"line {i + 1}, {text!r}: ink at x {got}, its characters run {wanted}")
    return faults


def test_a_line_break_in_a_reason_starts_a_new_line_and_adds_no_other_height(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _page(qtbot, [_line(SHORT, "accepted")] * 2, 560)
    caption = rig.row().error_caption
    text = _refuse(qtbot, rig, 0, "one\ntwo")

    assert (caption.isVisible(), caption.text()) == (True, text)
    _assert_none(_own_line_faults(caption, text.split("\n")) + _item_faults(rig))
    assert caption.height() == caption.sizeHint().height(), "taller than its lines need"


# =============================================================================
# AC-2 - a reason with no space in it, and a reason with markup in it
# =============================================================================


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_a_reason_that_is_one_unbroken_word_breaks_inside_it_and_widens_nothing(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _page(qtbot, [_line(SHORT, "accepted")] * 2, width)
    row, hint = rig.row(), rig.row().sizeHint().width()
    text = _refuse(qtbot, rig, 0, LETTERS)
    room = _text_area(row.error_caption).width()
    words = _lines_at(row.error_caption, room, WORD_ONLY)
    widest = max(words.lineAt(i).naturalTextWidth() for i in range(words.lineCount()))
    assert widest > room, f"precondition: breaking at words alone, {widest} px fit in {room}"

    _assert_none(_shown_faults(row, text) + _item_faults(rig) + _sideways_faults(rig))
    _assert_shown(rig, width)
    assert row.sizeHint().width() == hint, "the message's own width reached the row's hint"


@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_markup_in_a_reason_is_shown_as_its_characters(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    rig = _page(qtbot, [_line(SHORT, "accepted")] * 2, width)
    text = _refuse(qtbot, rig, 0, MARKUP)
    read, plain = QLabel(text), QLabel(text)
    plain.setTextFormat(Qt.TextFormat.PlainText)
    assert read.sizeHint().width() < plain.sizeHint().width(), (
        "precondition: a label left to itself does not read this as markup"
    )

    _assert_none(_shown_faults(rig.row(), text) + _item_faults(rig))


# =============================================================================
# AC-3 - its place
# =============================================================================


@pytest.mark.parametrize("lines", [1, 2], ids=["actions-on-one-line", "actions-on-two"])
@pytest.mark.parametrize("width", COLUMN_WIDTHS)
def test_a_caption_runs_from_the_texts_left_edge_to_the_editors_right_edge(
    qtbot,  # type: ignore[no-untyped-def]
    sheet: Callable[[str], None],
    width: int,
    lines: int,
) -> None:
    """Two actions are on two lines only in a narrow column, so for that case the
    buttons are made wide, at every width by the same rule."""
    wide = f"\n#translationRow QPushButton {{ min-width: {width * 55 // 100}px; }}\n"
    sheet(_packaged() + (wide if lines == 2 else ""))
    numbers = _line(LONG + " 1000", "edited" if lines == 2 else "accepted", ja="100")
    if lines == 2:
        numbers = replace(numbers, final_en=numbers.proposed_en, proposed_en=SHORT)
        page = [CAPTIONS["misaligned"][0], numbers]
    else:
        page = [NUMBERS, CAPTIONS["left-as-art"][0], numbers]
    rig = _page(qtbot, page, width)
    rows = [rig.row(i) for i in range(len(page))]
    for row in rows:
        tops = {_top(button) for button in _buttons(row)}
        assert row.error_caption.isVisible() and len(tops) == lines, f"precondition: {tops}"
    assert _visual_lines(rows[-1]) > 1, "precondition: the last text is on one line"

    _assert_none([f"row {i}: {f}" for i, row in enumerate(rows) for f in _caption_faults(row)])
    _assert_none(_item_faults(rig))


# =============================================================================
# AC-4 - the row follows the caption
# =============================================================================


def _numbers_commit(qtbot, rig: _Rig) -> Callable[[bool], str]:  # type: ignore[no-untyped-def]
    def show(on: bool) -> str:
        _retype(qtbot, rig.row(), "Pay 1000." if on else "Pay 100.")
        QTest.keyClick(rig.row().editor, Qt.Key.Key_Return)
        return CAPTIONS["numbers"][1]

    return show


def _save_outcome(qtbot, rig: _Rig) -> Callable[[bool], str]:  # type: ignore[no-untyped-def]
    def show(on: bool) -> str:
        if on:
            return _refuse(qtbot, rig, 0, LONG_REASON)
        rig.saves[0].fail = None
        rig.row().editor.flush()
        return ""

    return show


@pytest.mark.parametrize("arrange", [_numbers_commit, _save_outcome], ids=["numbers", "save"])
def test_a_row_is_taller_by_exactly_its_caption_as_it_comes_grows_shrinks_and_goes(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    arrange: Callable[..., Callable[[bool], str]],
) -> None:
    """Nothing else changes the row's height: the text stays on one visual line
    and the actions on one, so a list that fits its rows only when an editor's
    height changes is caught here."""
    agreed = _line(SHORT, "edited", ja="100", final_en="Pay 100.")
    rig = _page(qtbot, [agreed, NUMBERS, _line(SHORT, "accepted")], 560)
    row, caption, show = rig.row(), rig.row().error_caption, arrange(qtbot, rig)
    assert not caption.isVisible(), "precondition: a caption shows already"
    editor, actions = row.editor.geometry(), [_top(b) for b in _buttons(row)]
    assert len(set(actions)) == 1, "precondition: the actions are on two lines"
    bare = row.height()
    needed: dict[int, int] = {}

    def check(text: str, step: str) -> tuple[int, int]:
        """The caption wholly shown, and the row as tall as it was without it,
        its height and the gap."""
        now = row.editor.geometry()
        assert _visual_lines(row) == 1 and len({_top(b) for b in _buttons(row)}) == 1, (
            f"precondition, {step}: more than the caption changed the row's height"
        )
        faults = _item_faults(rig) + _sideways_faults(rig)
        if (now.topLeft(), now.height()) != (editor.topLeft(), editor.height()):
            faults.append(f"the editor moved from {editor} to {now}")
        added = 0
        if text:
            needed[rig.column.width()] = _lines(caption)
            faults += _shown_faults(row, text)
            added = caption.height() + S1
        elif caption.isVisible():
            faults.append("the caption stayed")
        if row.height() != bare + added:
            faults.append(f"the row went from {bare} px to {row.height()}, not by {added}")
        _assert_none([f"{step}: {fault}" for fault in faults])
        return row.height(), caption.height()

    text = show(True)
    _settle()
    first = check(text, "it comes")
    rig.resize(280)
    narrow = check(text, "the column narrows")
    assert needed[280] > needed[560] >= 1, f"precondition: its lines are {needed}"
    rig.resize(560)
    assert check(text, "the column widens again") == first
    rig.resize(280)
    assert check(text, "the column narrows again") == narrow
    show(False)
    _settle()
    check("", "it goes, in the narrow column")
    show(True)
    _settle()
    assert check(text, "it comes, in the narrow column") == narrow
    rig.resize(560)
    show(False)
    _settle()
    check("", "it goes")


def test_every_caption_is_whole_when_one_more_brings_the_lists_scroll_bar(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    """The bar narrows every row. The column is as wide as makes that cost some
    other row's caption a line, and the texts stay on one line, so nothing but
    the captions' own heights can ask for the second fit."""
    texts = ["", CAPTIONS["numbers"][1], CAPTIONS["left-as-art"][1], FIVE_TEXT]
    lines = [_line(SHORT, "accepted"), NUMBERS, CAPTIONS["left-as-art"][0], FIVE]
    rig = _page(qtbot, lines, 560)
    captions = [rig.row(i).error_caption for i in range(1, len(lines))]
    bar = rig.column.list.verticalScrollBar()
    lost = bar.sizeHint().width()

    def loses_a_line(width: int) -> bool:
        rooms = [(c, c.contentsRect().width() - (560 - width)) for c in captions]
        return any(
            _lines_at(c, room - lost).lineCount() > _lines_at(c, room).lineCount()
            for c, room in rooms
        )

    width = next((w for w in range(320, 560) if loses_a_line(w)), None)
    assert width is not None and lost > 0, "precondition: no width at which the bar costs a line"
    rig.resize(width)
    view = rig.column.list.viewport()
    _cut(rig, sum(rig.row(i).height() for i in range(len(lines))), 0)
    assert bar.maximum() == 0, "precondition: the rows do not fit"
    room, before = view.width(), [_lines(c) for c in captions]
    editors = [rig.row(i).editor.height() for i in range(len(lines))]

    texts[0] = _refuse(qtbot, rig, 0, "disk is full")
    assert bar.maximum() > 0 and view.width() == room - lost, "precondition: no scroll bar came"
    assert [_lines(c) for c in captions] != before, f"precondition: still {before} lines"
    assert [rig.row(i).editor.height() for i in range(len(lines))] == editors, "precondition"

    _assert_none([f for i, text in enumerate(texts) for f in _shown_faults(rig.row(i), text)])
    _assert_none(_item_faults(rig) + _sideways_faults(rig))


# =============================================================================
# Contract C-1, C-2 - a font or a sheet that changes while the row is shown
# =============================================================================


def test_a_caption_whose_font_changes_is_still_wholly_shown_and_comes_back(  # type: ignore[no-untyped-def]
    qtbot, sheet: Callable[[str], None]
) -> None:
    sheet(_packaged())
    rig = _page(qtbot, [NUMBERS, FIVE, _line(SHORT, "accepted")], 380)
    texts = [CAPTIONS["numbers"][1], FIVE_TEXT]

    def faults() -> list[str]:
        shown = [f for i, text in enumerate(texts) for f in _shown_faults(rig.row(i), text)]
        return shown + _item_faults(rig) + _sideways_faults(rig)

    def heights() -> list[tuple[int, int, int]]:
        rows = [rig.row(i) for i in range(len(texts))]
        return [(r.height(), r.error_caption.height(), _lines(r.error_caption)) for r in rows]

    _assert_none(faults())
    small, before = rig.row().error_caption.fontMetrics().height(), heights()
    editor = rig.row().editor.height()

    sheet(_packaged() + "\nQLabel#rowErrorCaption { font-size: 26px; }\n")
    _settle()
    assert rig.row().error_caption.fontMetrics().height() > small, "precondition: the same font"
    assert rig.row().editor.height() == editor, "precondition: the text's height changed too"
    _assert_none(faults())

    sheet(_packaged())
    _settle()
    assert rig.row().error_caption.fontMetrics().height() == small, "precondition: not put back"
    assert heights() == before, "(row, caption, lines)"


def test_a_caption_keeps_to_the_texts_left_edge_when_a_sheet_moves_it(  # type: ignore[no-untyped-def]
    qtbot, sheet: Callable[[str], None]
) -> None:
    sheet(_packaged())
    rig = _page(qtbot, [NUMBERS, _line(SHORT, "accepted")], 380)
    row = rig.row()
    _assert_none(_caption_faults(row))
    left = _text_left(row)

    sheet(_packaged() + "\nQPlainTextEdit#rowEditor { padding: 1px 24px; }\n")
    _settle()
    assert _text_left(row) > left and _visual_lines(row) == 1, "precondition: the text's edge"

    _assert_none(_caption_faults(row) + _item_faults(rig))


# =============================================================================
# AC-5 - the same words and the same ink
# =============================================================================


@pytest.mark.parametrize("width", [280, 560])
def test_a_captions_text_and_accessible_name_are_the_message_exactly(
    qtbot,  # type: ignore[no-untyped-def]
    base_sheet: None,
    width: int,
) -> None:
    """Which caption wins and the row's own accessible text are pinned in
    `test_line_review_workspace.py` and `test_region_exclusion.py`."""
    rig = _page(qtbot, [NUMBERS, FIVE, _line(SHORT, "accepted")], width)
    texts = [CAPTIONS["numbers"][1], FIVE_TEXT, _refuse(qtbot, rig, 2, LETTERS)]
    captions = [rig.row(i).error_caption for i in range(3)]
    assert all(_lines(caption) > 1 for caption in captions), "precondition: one takes one line"

    said = [QAccessible.queryAccessibleInterface(caption) for caption in captions]
    assert [caption.text() for caption in captions] == texts
    assert [(a.role(), a.text(QAccessible.Text.Name)) for a in said] == [
        (QAccessible.Role.StaticText, text) for text in texts
    ]
    assert [caption.focusPolicy() for caption in captions] == [Qt.FocusPolicy.NoFocus] * 3


@pytest.mark.parametrize("high_contrast", [False, True], ids=["base", "high-contrast"])
def test_a_captions_ink_is_the_rows_text_colour_selected_or_not(
    qtbot,  # type: ignore[no-untyped-def]
    sheet: Callable[[str], None],
    high_contrast: bool,
) -> None:
    sheet(
        theme.compose_stylesheet(
            base_template(),
            hc_template(),
            high_contrast=high_contrast,
            palette=PALETTE if high_contrast else {},
        )
    )
    ink = _role("WindowText") if high_contrast else _colour("color.text.primary")
    grounds = (
        (_role("Window"), _role("Highlight"))
        if high_contrast
        else (_colour("color.surface.raised"), _colour("color.surface.selected"))
    )
    lines = [CAPTIONS[name][0] for name in ("nothing-returned", "left-as-art", "numbers")]
    rig = _page(qtbot, [*lines, _line(SHORT, "accepted"), _line(SHORT, "accepted")], 380)
    _refuse(qtbot, rig, 3, LONG_REASON)

    found, wanted = {}, {}
    for i in range(4):
        row = rig.row(i)
        for selected, ground in zip((False, True), grounds, strict=True):
            rig.column.select(i if selected else 4)
            assert _row_ground(row) == {ground}, f"precondition: row {i}'s ground"
            area = row.error_caption.contentsRect().translated(row.error_caption.pos())
            colours = _pixels(_grab(row), area).most_common(2)
            found[i, selected] = [colour for colour, _ in colours]
            wanted[i, selected] = [ground, ink]

    assert found == wanted, "(row, selected): [ground, ink]"


# =============================================================================
# AC-6, accessibility.md A-04 - a focused action under a caption of many lines
# =============================================================================


def test_a_focused_action_stays_in_view_when_a_caption_of_many_lines_comes_above_it(  # type: ignore[no-untyped-def]
    qtbot, base_sheet: None
) -> None:
    rig = _statuses(qtbot, 380, ("accepted",) * 8)
    assert set(STATUSES["accepted"][1]) == {"Remove"}, "fixture"
    _cut(rig, _seen(rig, rig.row(1).exclude_button).bottom() + 1, 0)
    button, caption = _tab_to_remove(qtbot, rig), rig.row(1).error_caption
    gap = rig.column.list.viewport().height() - 1 - _seen(rig, button).bottom()
    assert gap == 0 and not caption.isVisible(), f"precondition: {gap} px from the bottom edge"

    rig.saves[1].fail = OSError(LONG_REASON)
    rig.row(1).editor.flush()
    _settle()
    line = caption.fontMetrics().height()
    assert caption.isVisible() and caption.height() >= 3 * line, (
        f"precondition: the caption is {caption.height()} px high, three lines are {3 * line}"
    )

    _assert_focused_in_view(rig, button)
    _assert_none(_item_faults(rig))
