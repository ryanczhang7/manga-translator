"""The line editor: one logical line of English, and the status machine a user
drives with keys (MT-017 C-7, C-9).

**Keys** (`components.md` §6): `Enter` commits, `Esc` restores the value the
field had when editing began, `Ctrl+R` reverts to the machine proposal,
`Ctrl+Enter` accepts the line without editing, and `Shift+Enter` does nothing.
The base class would insert a line separator for `Shift+Return`, so the editor
reads the modifiers itself and never lets it see a Return or an Enter. `Up` and
`Down` move between visual lines and, at the first and the last, belong to the
column's list, as `PageUp` and `PageDown` always do; with `Ctrl` they do nothing
(MT-196 C-4).

**"Exactly" is `==` on `str`.** Nothing here calls `normalise`: whether a
committed text equals the proposal decides `reverted` against `edited`, and AC-2
asks for the proposal back character for character. O2's normalisation is for
measuring (MT-022), never for editing.

**Saving is an upper bound on data loss, not a debounce.** A commit updates the
in-memory line at once and starts a single-shot `SAVE_DEBOUNCE_MS` timer if one
is not already running; a later commit rides the same firing and never restarts
it, so a fast typist cannot postpone the write forever. The firing - or
`flush()` - hands the *latest* committed `(final_en, status)` to `save`. A save
that raises keeps the text in the field, says why, and stays pending for the
next commit or flush to retry (AC-7).

**One logical line** (AC-5, C-9) is kept on the document, not on each way in:
whatever inserts the text - typing, `Ctrl+V`, `Shift+Insert`, the context menu,
a drop, an input method, `insert()` - ends in `textChanged`, where every run of
line-break characters becomes one space, inside the same undo step, and every
other character stays as it came. `setText()` leaves no undo step to join, so
it does the same before the text goes in.

**The line wraps; the text does not** (MT-196). A long line is laid out on as
many visual lines as the width needs, the editor hints exactly the height that
shows them all, and `heightChanged` says when that height is another one. It
never scrolls itself. `text()` reads the raw text: `toPlainText()` would turn
U+00A0 into a space.
"""

from __future__ import annotations

import re
from collections.abc import Callable
from dataclasses import replace
from datetime import UTC, datetime
from math import ceil

from PySide6.QtCore import QEvent, QMimeData, QSize, Qt, QTimer, Signal
from PySide6.QtGui import (
    QFocusEvent,
    QKeyEvent,
    QResizeEvent,
    QTextCursor,
    QTextLayout,
    QTextOption,
)
from PySide6.QtWidgets import QPlainTextEdit, QStyleFactory, QWidget

from mangatl.domain.line import Line, LineStatus, effective_text

__all__ = ["SAVE_DEBOUNCE_MS", "LineEditor", "SaveFn"]

#: AC-1: a commit is in the project file within this many milliseconds.
SAVE_DEBOUNCE_MS: int = 500

#: `(final_en, status)` -> None; raises on failure. `final_en` is `None` for an
#: accept, whose text is the proposal's.
SaveFn = Callable[[str | None, LineStatus], None]

#: C-9's line-break characters - `str.splitlines`'s set - as maximal runs.
_BREAKS = re.compile("[\r\n\v\f\x1c\x1d\x1e\x85\N{LINE SEPARATOR}\N{PARAGRAPH SEPARATOR}]+")

_RETURN_KEYS = (Qt.Key.Key_Return, Qt.Key.Key_Enter)
_LINE_KEYS = (Qt.Key.Key_Up, Qt.Key.Key_Down)
_PAGE_KEYS = (Qt.Key.Key_PageUp, Qt.Key.Key_PageDown)

#: The modifiers that decide what a key means. `KeypadModifier` is not one: the
#: keypad's Enter is Enter.
_MEANINGFUL = Qt.KeyboardModifier.ShiftModifier | Qt.KeyboardModifier.ControlModifier


def _document_position(text: str, index: int) -> int:
    """`text[index]`'s position in a document, which counts UTF-16 units."""
    return len(text[:index].encode("utf-16-le", "surrogatepass")) // 2


class LineEditor(QPlainTextEdit):
    """One line under review. Editable whatever its review status (PO-5) -
    except a line removed from translation, which its row makes read-only
    (MT-120)."""

    #: The line's status after a commit (emitted on every commit, so a listener
    #: can re-read `line` for its text as well).
    statusChanged = Signal(str)
    #: A save raised; the argument is the reason as shown, `"Not saved: ..."`.
    saveFailed = Signal(str)
    #: A save reached `save` and returned.
    saveSucceeded = Signal()
    #: The height the text needs at this width is another one (MT-196). May be
    #: emitted from the editor's own resize: do not lay it out from the slot.
    heightChanged = Signal()

    def __init__(self, line: Line, save: SaveFn | None, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._line = line
        self._save = save
        self._pending: tuple[str | None, LineStatus] | None = None
        self._needed_height = 0
        # Under Qt's `windows11` style this widget paints neither the sheet's
        # border nor its focus ring; on a Fusion base it paints both (MT-196
        # C-7). `setStyle` takes no ownership, so the style is the editor's
        # child and lives exactly as long as it does.
        base_style = QStyleFactory.create("Fusion")
        base_style.setParent(self)
        self.setStyle(base_style)
        self.setLineWrapMode(QPlainTextEdit.LineWrapMode.WidgetWidth)
        self.setWordWrapMode(QTextOption.WrapMode.WrapAtWordBoundaryOrAnywhere)
        self.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.setTabChangesFocus(True)
        self.textChanged.connect(self._on_text_changed)
        self.setText(effective_text(line))
        self._edit_start = self.text()
        self.setProperty("saveError", False)
        self._timer = QTimer(self)
        self._timer.setSingleShot(True)
        self._timer.setTimerType(Qt.TimerType.PreciseTimer)
        self._timer.setInterval(SAVE_DEBOUNCE_MS)
        self._timer.timeout.connect(self.flush)

    @property
    def status(self) -> LineStatus:
        return self._line.status

    @property
    def line(self) -> Line:
        """The in-memory state after the last commit."""
        return self._line

    def set_line(self, line: Line) -> None:
        """Take `line` as re-read from the store (MT-120: removed or restored).

        Not a commit: nothing is queued to save and `statusChanged` is not
        emitted - the caller re-renders. Write any pending save first.
        """
        self._line = line
        self.setText(effective_text(line))
        self._edit_start = self.text()

    # -- the text ----------------------------------------------------------------

    def text(self) -> str:
        """The logical line, character for character."""
        return self.document().toRawText()

    def setText(self, text: str) -> None:
        """Replace the whole text, as one logical line; the caret ends after it.
        Like `QLineEdit.setText`, it leaves nothing to undo."""
        self.setPlainText(_BREAKS.sub(" ", text))
        self.moveCursor(QTextCursor.MoveOperation.End)

    def insert(self, text: str) -> None:
        """Insert at the caret, replacing any selection."""
        self.insertPlainText(text)

    # -- the height --------------------------------------------------------------

    def sizeHint(self) -> QSize:
        """As tall as the text needs at the current width, and no taller."""
        return QSize(super().sizeHint().width(), self._needed_height)

    def minimumSizeHint(self) -> QSize:
        return QSize(super().minimumSizeHint().width(), self._needed_height)

    def first_line_height(self) -> int:
        """The height of this editor around its first visual line alone."""
        return self._height_around(self._text_layout().lineAt(0).height())

    # -- the acts ----------------------------------------------------------------

    def revert(self) -> None:
        """`Ctrl+R` and the Revert control (C-7 rows 5-6)."""
        proposal = self._line.proposed_en
        if proposal is None:
            return
        if self._line.status == "edited":
            self.setText(proposal)
            self._commit(proposal, "reverted")
        elif self._dirty():
            self.setText(proposal)

    def accept_line(self) -> None:
        """`Ctrl+Enter` and the Accept control (C-7 rows 7-9)."""
        if self._dirty():
            self._commit_typed()
        elif self._line.status == "proposed":
            self._commit(None, "accepted")

    def flush(self) -> None:
        """Write any pending save now, synchronously, and stop the timer."""
        self._timer.stop()
        if self._pending is None:
            return
        if self._save is not None:
            try:
                self._save(*self._pending)
            except Exception as exc:
                self._set_save_error(True)
                self.saveFailed.emit(f"Not saved: {exc}")
                return
        self._pending = None
        self._set_save_error(False)
        self.saveSucceeded.emit()

    # -- events ------------------------------------------------------------------

    def event(self, event: QEvent) -> bool:
        # Claim the editor's own chords before any window shortcut can.
        if (
            event.type() == QEvent.Type.ShortcutOverride
            and isinstance(event, QKeyEvent)
            and self._is_own_chord(event)
        ):
            event.accept()
            return True
        return super().event(event)

    def keyPressEvent(self, event: QKeyEvent) -> None:
        key = event.key()
        modifiers = event.modifiers() & _MEANINGFUL
        if key in _RETURN_KEYS:
            if modifiers & Qt.KeyboardModifier.ShiftModifier:
                pass  # AC-5: no line break, and no commit
            elif modifiers & Qt.KeyboardModifier.ControlModifier:
                self.accept_line()
            else:
                self._commit_typed()
            event.accept()
        elif key == Qt.Key.Key_Escape and not modifiers:
            self.setText(self._edit_start)
            event.accept()
        elif key == Qt.Key.Key_R and modifiers == Qt.KeyboardModifier.ControlModifier:
            self.revert()
            event.accept()
        elif key in _LINE_KEYS and modifiers & Qt.KeyboardModifier.ControlModifier:
            event.accept()  # nothing moves; the base class would let the row move
        elif key in _PAGE_KEYS or (
            key in _LINE_KEYS and not modifiers and not self._caret_can_move(key)
        ):
            event.ignore()  # the list's
        else:
            super().keyPressEvent(event)

    def resizeEvent(self, event: QResizeEvent) -> None:
        super().resizeEvent(event)
        self._measure_height()

    def focusInEvent(self, event: QFocusEvent) -> None:
        # Editing begins. A context menu closing hands focus back mid-edit: the
        # edit that began before it is still the one in progress.
        if event.reason() != Qt.FocusReason.PopupFocusReason:
            self._edit_start = self.text()
        super().focusInEvent(event)

    def focusOutEvent(self, event: QFocusEvent) -> None:
        # A context menu opening (to paste, say) is not leaving the field.
        if event.reason() != Qt.FocusReason.PopupFocusReason:
            if self._dirty():
                self._commit_typed()
            # Another window being used keeps the selection, to type over after.
            if event.reason() != Qt.FocusReason.ActiveWindowFocusReason:
                cursor = self.textCursor()
                cursor.clearSelection()
                self.setTextCursor(cursor)
        super().focusOutEvent(event)

    # -- the clipboard and drags --------------------------------------------------

    def createMimeDataFromSelection(self) -> QMimeData:
        """Copy, cut and a drag out: the raw text and nothing else. Qt's own
        conversion turns U+00A0 into a space."""
        data = QMimeData()
        data.setText(self.textCursor().selectedText())
        return data

    def canInsertFromMimeData(self, source: QMimeData) -> bool:
        """Text only: Qt would type a dropped folder into the line as its URL."""
        return source.hasFormat("text/plain")

    def insertFromMimeData(self, source: QMimeData) -> None:
        # A paste comes here without asking the question above.
        if self.canInsertFromMimeData(source):
            super().insertFromMimeData(source)

    # -- internals ---------------------------------------------------------------

    @staticmethod
    def _is_own_chord(event: QKeyEvent) -> bool:
        modifiers = event.modifiers() & _MEANINGFUL
        key = event.key()
        return (
            key in _RETURN_KEYS
            or (key == Qt.Key.Key_Escape and not modifiers)
            or (key == Qt.Key.Key_R and modifiers == Qt.KeyboardModifier.ControlModifier)
        )

    def _caret_can_move(self, key: int) -> bool:
        """Whether `Up` or `Down` has a visual line to go to. A read-only
        editor's caret does not take the keys."""
        if self.isReadOnly():
            return False
        layout = self._text_layout()
        line = layout.lineForTextPosition(self.textCursor().position()).lineNumber()
        return line > 0 if key == Qt.Key.Key_Up else line < layout.lineCount() - 1

    def _on_text_changed(self) -> None:
        text = self.text()
        runs = list(_BREAKS.finditer(text))
        if not runs:
            self._measure_height()
            return
        # Joined to the edit that brought the breaks in, so undo never stops at
        # a text that holds one. Ends in `textChanged` again, without a break.
        cursor = QTextCursor(self.document())
        cursor.joinPreviousEditBlock()
        for run in reversed(runs):  # the last first: earlier positions stay true
            cursor.setPosition(_document_position(text, run.start()))
            cursor.setPosition(_document_position(text, run.end()), QTextCursor.MoveMode.KeepAnchor)
            cursor.insertText(" ")
        cursor.endEditBlock()

    def _text_layout(self) -> QTextLayout:
        """The one block's layout, laid out for the current width: after an edit
        or a resize Qt lays a block out only when something asks for its size."""
        block = self.document().firstBlock()
        self.document().documentLayout().blockBoundingRect(block)
        return block.layout()

    def _height_around(self, text_height: float) -> int:
        """MT-196 C-5: the least height at which text that tall does not scroll.
        The 1 is measured: without it the editor has a scroll range."""
        frame = self.height() - self.viewport().height()
        return ceil(text_height) + 2 * int(self.document().documentMargin()) + 1 + frame

    def _measure_height(self) -> None:
        if self.viewport().width() <= 2 * self.document().documentMargin():
            # No room for any text: Qt lays it out as one line. Taking that
            # height would drop the list's scroll bar, which makes room again,
            # which brings the bar back, for ever. The last height stands.
            return
        needed = self._height_around(self._text_layout().boundingRect().height())
        if needed == self._needed_height:
            return
        self._needed_height = needed
        self.updateGeometry()
        self.heightChanged.emit()

    def _dirty(self) -> bool:
        return self.text() != self._edit_start

    def _commit_typed(self) -> None:
        """`Enter` (C-7 rows 1-4); also a dirty `Ctrl+Enter` and a dirty focus-out."""
        typed = self.text()
        if typed == self._edit_start:
            return
        proposal = self._line.proposed_en
        if typed != proposal:
            self._commit(typed, "edited")
        elif self._line.status in ("edited", "reverted"):
            self._commit(typed, "reverted")

    def _commit(self, final_en: str | None, status: LineStatus) -> None:
        self._line = replace(
            self._line, final_en=final_en, status=status, edited_at=datetime.now(UTC)
        )
        self._edit_start = self.text()
        self._pending = (final_en, status)
        if not self._timer.isActive():
            self._timer.start()
        self.statusChanged.emit(status)

    def _set_save_error(self, failed: bool) -> None:
        if bool(self.property("saveError")) == failed:
            return
        self.setProperty("saveError", failed)
        self.style().unpolish(self)
        self.style().polish(self)
