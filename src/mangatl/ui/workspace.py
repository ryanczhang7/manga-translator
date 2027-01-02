"""The review workspace: the page large, the lines docked beside it.

`layout.md` ("Review workspace", "Window") and `components.md` §3 settle every
number here; they are read out, not tuned. Three regions sit in one horizontal
splitter - `PageStrip` (a 28 px rail below 1440 px, 96 px at or above),
`PageCanvas` (all remaining width) and `TranslationColumn` (300 px below 1440,
380 at or above, user-resizable 280-560) - between a 48 px header and a 44 px
footer.

**The canvas carries the entire splitter stretch factor.** That is the brief's
"the art is the largest thing on screen at all times" made mechanical:
enlarging the window enlarges only the art (MT-015 AC-2).

**The bubble <-> line link** (MT-016, `components.md` §4) is wired here. One
`LinkController` owns selection and hover; the canvas and the column both render
from it and neither owns it. Selection restyles the markers, pans the canvas
by the minimum (never zooming), selects and scrolls to the row and is announced
through the live region. Hover restyles the markers and the row's ground ONLY:
it never pans the canvas and never scrolls the list (§4.4). Up/Down/Home/End on
the canvas (MT-050, §4.7) step the selection through the same controller,
without wrapping and without moving focus.

**Review** (MT-017, `components.md` §5-§7). Each row is a `LineEditor` beside a
status gutter - a glyph *and* a colour per status, never colour alone - with
its Revert / Accept / Retry line controls always visible when they apply, never
revealed by hover. A row built from a stored line saves through
`store.lines.commit_line`; replacing the rows (a page change) and closing the
window both write any pending save first, so neither drops the user's work.
MT-016 PO-1's read-only editor is superseded: every line is editable (PO-5).

**Render** (MT-066, `components.md` §3, §7, §9). The footer holds the render
status and, at its right end, the primary "Render pages". Render writes any
pending save, then counts on a worker (`BakeController.preview`) and opens
`BakeConfirmDialog` on the result; confirming writes pending saves again and
renders on a worker. While either step runs the button is *loading* (§1): it
keeps its width and its focus and ignores activation. Focus returns to it
explicitly whenever the dialog closes, because the offscreen platform does not
reactivate the window by itself. The end of a render, finished or failed, is
stated in the footer and announced.

**The 1440 px breakpoint** (MT-048, `layout.md` "The one breakpoint"). Judged
on the window's width on every resize: below it the strip is a rail of 1-based
page indices and the header hides the chapter name; at or above it the strip
shows filenames and the name is shown. Only a resize that CROSSES the line
reallocates the splitter, and then only if the user has not dragged the column
since the chapter was opened; a resize on one side gives the whole delta to the
canvas, as before.

**Page status** (MT-086, `components.md` §`PageStrip`). Each strip row carries
a glyph for its page's `domain.page_status` derivation, coloured by `theme.qss`
through the glyph's `status` property. A line committed in the column re-derives
the shown page's row in place (`linesChanged`); the chapter is never reloaded.
**Run again** (MT-125, `components.md` §3, §9). Given a `RunSetup`, the header
carries "Run again" just before the cost readout; without one it is absent.
It writes pending saves, resolves the models, builds the stages and states the
run in a `RerunDialog` (`pipeline.resume.rerun_preview`). Confirming hides the
splitter and puts a `RunProgressPanel` in its place while a `RunController`
runs the chapter on a worker over its own `Project`; this window's reads
nothing meanwhile, and both actions are disabled. A finished run - or the
banner's "Review pages" after an abort - takes the panel out and reloads the
chapter from the same open project. Closing mid-run cancels and waits first.

`mangatl.app` opens this window on a chapter folder (MT-054) and closes the
project on `closed`, which is emitted after a render in flight has finished and
the pending saves are written.
"""

from __future__ import annotations

from collections import deque
from collections.abc import Callable, Sequence
from functools import partial
from math import ceil
from pathlib import Path
from typing import Any, Literal

from PySide6.QtCore import (
    QEvent,
    QModelIndex,
    QPersistentModelIndex,
    QPoint,
    QPointF,
    QRect,
    QSignalBlocker,
    QSize,
    Qt,
    QTimer,
    Signal,
)
from PySide6.QtGui import (
    QCloseEvent,
    QColor,
    QEnterEvent,
    QFocusEvent,
    QGuiApplication,
    QKeySequence,
    QMouseEvent,
    QMoveEvent,
    QPainter,
    QPaintEvent,
    QPalette,
    QPixmap,
    QResizeEvent,
    QShortcut,
    QShowEvent,
    QTextLayout,
    QTextOption,
)
from PySide6.QtWidgets import (
    QAbstractItemView,
    QApplication,
    QBoxLayout,
    QDialog,
    QGridLayout,
    QHBoxLayout,
    QLabel,
    QListWidget,
    QListWidgetItem,
    QMainWindow,
    QPushButton,
    QSizePolicy,
    QSplitter,
    QStyle,
    QStyledItemDelegate,
    QStyleOptionViewItem,
    QVBoxLayout,
    QWidget,
)

from mangatl.domain.budget import DEFAULT_CEILING, page_estimate
from mangatl.domain.glossary import UnknownContextMode
from mangatl.domain.line import Line, LineStatus, effective_text, failure_reason
from mangatl.domain.numbers import line_mismatch, mismatch_sentence
from mangatl.domain.page import Chapter
from mangatl.domain.page_status import PageProgress, PageStatus, page_progress
from mangatl.domain.region import RawRegion
from mangatl.pipeline.bake import BakePreview, BakeReport
from mangatl.pipeline.prelude import ChapterStep, Pipeline
from mangatl.pipeline.resume import rerun_preview
from mangatl.pipeline.runner import RUN_FINISHED, RunOutcome
from mangatl.store import ledger
from mangatl.store.lines import commit_line, read_review_lines
from mangatl.store.project import PAGE_DONE, PAGE_STALE, Project, project_dir_for
from mangatl.translate.provider import ProviderError
from mangatl.ui import tokens_gen
from mangatl.ui.bake import BakeController
from mangatl.ui.bake_dialog import BakeConfirmDialog
from mangatl.ui.buttons import ActivatedByEnter
from mangatl.ui.canvas import PageCanvas
from mangatl.ui.cost_readout import CostReadout
from mangatl.ui.intake import display_name
from mangatl.ui.labels import plain_label
from mangatl.ui.line_editor import LineEditor, SaveFn
from mangatl.ui.link import LinkController, LiveRegion, OrderedRegion
from mangatl.ui.progress import RunProgressPanel
from mangatl.ui.rerun_dialog import RerunDialog
from mangatl.ui.run import NO_MODELS, RunController, RunSetup
from mangatl.ui.theme import ThemeController
from mangatl.ui.thumbnail import decode_thumbnail, thumbnail_size
from mangatl.ui.workspace_state import (
    Rect,
    WorkspaceState,
    clamp_state,
    first_run_size,
    read_state,
    write_state,
)

#: Where a remembered layout must fit: `(x, y, width, height)`, asked when applied.
WorkArea = Callable[[], Rect]

__all__ = [
    "BREAKPOINT_WIDTH",
    "CANVAS_MIN_WIDTH",
    "COLUMN_DEFAULT_NARROW",
    "COLUMN_DEFAULT_WIDE",
    "COLUMN_MAX_WIDTH",
    "COLUMN_MIN_WIDTH",
    "FOOTER_HEIGHT",
    "HEADER_HEIGHT",
    "PAGE_STATUS_COLOR_TOKENS",
    "PAGE_STATUS_GLYPHS",
    "ROW_ACTION_HEIGHT",
    "STATUS_COLOR_TOKENS",
    "STATUS_GLYPHS",
    "STRIP_RAIL_WIDTH",
    "STRIP_WIDTH",
    "THUMBNAIL_BATCH",
    "PageStrip",
    "TranslationColumn",
    "TranslationRow",
    "Workspace",
    "page_accessible_text",
    "page_tooltip_text",
]

#: Judged on `Workspace.width()`: `>=` is the wide layout (layout.md).
BREAKPOINT_WIDTH = 1440
#: The full strip, at or above the breakpoint.
STRIP_WIDTH = 96
#: The rail of page indices, below the breakpoint.
STRIP_RAIL_WIDTH = 28
#: The rail row's left contents margin (MT-134): the current row's leading bar
#: is `border-width.bar` wide, and the glyph and index start clear of it.
_RAIL_BAR_MARGIN = int(tokens_gen.TOKENS["border-width.bar"])
#: Strip thumbnails decoded per event-loop tick (MT-087 PO-2): opening a chapter
#: never waits on them, and no tick holds the loop for long.
THUMBNAIL_BATCH = 4
#: A row's thumbnail area before `PageStrip.set_thumbnails` sizes it (72 x 96).
_DEFAULT_THUMBNAIL_AREA = QSize(72, 96)

ThumbnailState = Literal["pending", "shown", "failed"]
COLUMN_DEFAULT_NARROW = 300
COLUMN_DEFAULT_WIDE = 380
COLUMN_MIN_WIDTH = 280
COLUMN_MAX_WIDTH = 560
#: What one scroll step of the column moves, in px (MT-196). A wheel notch is
#: three steps: about two short rows.
_LIST_STEP = 50
#: A translation row's buttons, in px: accessibility.md A-05's minimum target,
#: fixed by the layout and not by the sheet (MT-197 C-3).
ROW_ACTION_HEIGHT: int = 28
CANVAS_MIN_WIDTH = 520
HEADER_HEIGHT = 48
FOOTER_HEIGHT = 44

#: `components.md` §5's gutter glyphs; `reverted` is a return arrow alone (PO-2).
#: Pairwise distinct, so colour is never the only cue (accessibility.md A-15.7).
STATUS_GLYPHS: dict[LineStatus, str] = {
    "proposed": "\N{WHITE CIRCLE}",
    "accepted": "\N{HEAVY CHECK MARK}",
    "edited": "\N{LOWER RIGHT PENCIL}",
    "reverted": "\N{LEFTWARDS ARROW WITH HOOK}",
    "failed": "\N{WARNING SIGN}",
    "excluded": "\N{CIRCLED DIVISION SLASH}",
}

#: `components.md` §5's glyph colours, as tokens: resolved through
#: `tokens_gen.TOKENS`, never spelled here (MT-015 AC-7).
STATUS_COLOR_TOKENS: dict[LineStatus, str] = {
    "proposed": "color.text.muted",
    "accepted": "color.status.success",
    "edited": "color.accent.base",
    "reverted": "color.text.secondary",
    "failed": "color.status.danger",
    "excluded": "color.text.muted",
}

#: `components.md` §`PageStrip`'s glyphs (PO-1): circles for the run, diamonds
#: for the review. Pairwise distinct code points (A-15.7), keyed in
#: `PAGE_STATUSES` order.
PAGE_STATUS_GLYPHS: dict[PageStatus, str] = {
    "pending": "\N{WHITE CIRCLE}",
    "running": "\N{CIRCLE WITH LEFT HALF BLACK}",
    "translated": "\N{WHITE DIAMOND}",
    "partly_reviewed": "\N{WHITE DIAMOND CONTAINING BLACK SMALL DIAMOND}",
    "fully_reviewed": "\N{BLACK DIAMOND}",
    "failed": "\N{WARNING SIGN}",
    "skipped": "\N{BLACK RECTANGLE}",
}

#: `components.md` §`PageStrip`'s glyph colours, as tokens. The colour itself
#: lives only in `theme.qss` (`QLabel#pageGlyph[status=...]`, MT-086 AC-3).
PAGE_STATUS_COLOR_TOKENS: dict[PageStatus, str] = {
    "pending": "color.text.muted",
    "running": "color.accent.base",
    "translated": "color.text.secondary",
    "partly_reviewed": "color.status.success",
    "fully_reviewed": "color.status.success",
    "failed": "color.status.danger",
    "skipped": "color.text.disabled",
}

#: `components.md` §5's per-status phrase in the row's accessible name.
_STATUS_PHRASES: dict[LineStatus, str] = {
    "proposed": "machine proposal",
    "accepted": "accepted",
    "edited": "edited",
    "reverted": "edited, then returned to the proposal",
    "excluded": "removed from translation",
}

#: MT-146: the phrase that replaces "removed from translation" for a region the
#: pipeline left as art text, and the caption its row shows (Design notes D-1).
_ART_PHRASE = "removed from translation, read as art text"
_ART_CAPTION = "Left as drawn: read as art text"

#: `components.md` §3's primary footer action, and its §1 loading state.
_RENDER_TEXT = "Render pages"
_RENDER_LOADING_TEXT = "\N{MIDDLE DOT}" * 3
_RENDER_LOADING_NAME = "Render pages, working"
_RERUN_TEXT = "Run again"
_RERUN_TOOLTIP = "Run what is not done yet. Pages already done are kept."
#: Both actions' tooltip while a run is on (§1: a disabled control says why).
_RUN_ON_TOOLTIP = "A run is on."


def page_accessible_text(
    index: int, total_pages: int, filename: str, progress: PageProgress
) -> str:
    """`components.md` §`PageStrip`: a strip item's accessible name (PO-4).

    `index` is 0-based; the name numbers pages from one."""
    status = progress.status
    if status == "pending":
        phrase = "not translated yet"
    elif status == "running":
        phrase = "translating"
    elif status == "skipped":
        phrase = "skipped, source changed"
    else:
        phrase = f"{progress.reviewed} of {progress.total} lines reviewed"
        if status == "failed":
            phrase += f", {progress.failed} failed"
    return f"Page {index + 1} of {total_pages}, {filename}, {phrase}"


def page_tooltip_text(index: int, total_pages: int, filename: str) -> str:
    """MT-090: the tooltip of a rail row whose index does not fit the rail.

    `index` is 0-based; the text numbers pages from one, then the filename
    after a spaced em dash (voice.md's dash form)."""
    return f"Page {index + 1} of {total_pages} \N{EM DASH} {filename}"


class _NoTextDelegate(QStyledItemDelegate):
    """Paints an item's ground (hover, current, selection) but not its text.

    The strip's items keep their text (the 1-based index, MT-087 PO-1) for
    whoever reads it, and the item widget shows it; painting it too would
    draw it twice, under the widget."""

    def paint(
        self,
        painter: QPainter,
        option: QStyleOptionViewItem,
        index: QModelIndex | QPersistentModelIndex,
    ) -> None:
        opt = QStyleOptionViewItem(option)
        self.initStyleOption(opt, index)
        opt.text = ""  # type: ignore[attr-defined]
        widget = opt.widget  # type: ignore[attr-defined]
        style = widget.style() if widget is not None else QApplication.style()
        style.drawControl(QStyle.ControlElement.CE_ItemViewItem, opt, painter, widget)


class _PageRow(QWidget):
    """One strip row: the page's thumbnail above a footer of the status glyph
    and the page's 1-based index (MT-087, `components.md` §`PageStrip`).

    In the full strip the thumbnail sits centred between `space.3` margins
    (12 + 72 + 12 = 96) and the footer lays glyph beside index; in the rail the
    thumbnail is hidden and the footer stacks glyph over index, which is what
    fits two characters' width into 28 px (MT-086).

    In the rail the index is drawn only when it fits (MT-090): a row whose
    index is wider than the rail hides it, keeping its height, and the strip
    moves the number into the item's tooltip. `fitChanged` asks the strip to
    re-read this row after a font change, which can change the answer."""

    fitChanged = Signal()

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("pageRow")
        # MT-134: the row paints its own QSS box, so the current row's ground
        # and leading bar (theme.qss `#pageRow[current="true"]`) show.
        self.setAttribute(Qt.WidgetAttribute.WA_StyledBackground, True)
        self.setProperty("current", False)
        self._rail = False
        self.thumb = QLabel()
        self.thumb.setObjectName("pageThumbnail")
        self.thumb.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.glyph = QLabel()
        self.glyph.setObjectName("pageGlyph")
        self.glyph.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.label = QLabel()
        self.label.setObjectName("pageLabel")
        self.outer = QVBoxLayout(self)
        self.outer.setSpacing(tokens_gen.SPACE_S1)
        self.outer.addWidget(self.thumb, 0, Qt.AlignmentFlag.AlignHCenter)
        self.box = QBoxLayout(QBoxLayout.Direction.LeftToRight)
        self.box.setContentsMargins(0, 0, 0, 0)
        self.box.setSpacing(0)
        self.box.addWidget(self.glyph)
        self.box.addWidget(self.label, 1)
        self.outer.addLayout(self.box)
        self.set_thumbnail_area(_DEFAULT_THUMBNAIL_AREA)
        self.set_thumbnail("pending", None)

    def set_rail(self, rail: bool) -> None:
        self._rail = rail
        if rail:
            # MT-134: a constant left margin of the bar's width, so the glyph
            # and index never sit under the current row's leading bar.
            self.outer.setContentsMargins(_RAIL_BAR_MARGIN, 0, 0, 0)
        else:
            margin = tokens_gen.SPACE_S3
            vertical = tokens_gen.SPACE_S1
            self.outer.setContentsMargins(margin, vertical, margin, vertical)
        self.thumb.setVisible(not rail)
        self.box.setDirection(
            QBoxLayout.Direction.TopToBottom if rail else QBoxLayout.Direction.LeftToRight
        )
        self.label.setAlignment(
            Qt.AlignmentFlag.AlignCenter
            if rail
            else Qt.AlignmentFlag.AlignLeft | Qt.AlignmentFlag.AlignVCenter
        )
        self.fit_index()

    def index_fits(self) -> bool:
        """Whether the index fits the rail: the rail row's only horizontal
        contents margin is the bar's width on the left (MT-134), so the label's
        own hint plus that margin is the whole horizontal cost."""
        return self.label.sizeHint().width() <= STRIP_RAIL_WIDTH - _RAIL_BAR_MARGIN

    def index_drawn(self) -> bool:
        """Whether the index is drawn: always in the full strip, and in the
        rail only when it fits. Judged afresh on every call."""
        return not self._rail or self.index_fits()

    def fit_index(self) -> bool:
        """Show or hide the index by `index_drawn`, and return the answer.

        A drawn index in the rail counts its width, so the row's hint is
        honest against 28 px; in the full strip the 96 px strip sets the
        width. A hidden index keeps its height, so every rail row is as tall
        as every other, and gives up its width, so the row fits the rail."""
        drawn = self.index_drawn()
        policy = QSizePolicy(
            QSizePolicy.Policy.Preferred if self._rail and drawn else QSizePolicy.Policy.Ignored,
            QSizePolicy.Policy.Preferred,
        )
        policy.setRetainSizeWhenHidden(not drawn)
        self.label.setSizePolicy(policy)
        self.label.setVisible(drawn)
        return drawn

    def changeEvent(self, event: QEvent) -> None:
        super().changeEvent(event)
        if event.type() == QEvent.Type.FontChange:
            self.fitChanged.emit()

    def set_thumbnail_area(self, size: QSize) -> None:
        """Fix the thumbnail area now, so the row does not reflow when the
        image lands."""
        self.thumb.setFixedSize(size)

    def set_thumbnail(self, state: ThumbnailState, pixmap: QPixmap | None) -> None:
        if pixmap is None:
            self.thumb.clear()
        else:
            self.thumb.setPixmap(pixmap)
        self.thumb.setProperty("state", state)
        self.thumb.style().unpolish(self.thumb)
        self.thumb.style().polish(self.thumb)

    def set_status(self, status: PageStatus) -> None:
        self.glyph.setText(PAGE_STATUS_GLYPHS[status])
        self.glyph.setProperty("status", status)
        # theme.qss colours the glyph by `status`, as the gutter: without a
        # re-polish a status change keeps the old rule's colour.
        self.glyph.style().unpolish(self.glyph)
        self.glyph.style().polish(self.glyph)

    def set_current(self, current: bool) -> None:
        """Mark this row current or not (MT-134). theme.qss keys the row's
        ground and bar on the `current` property, and the HC override keys
        its glyph and index ink on it through descendant selectors, which
        re-match only when the labels themselves are re-polished."""
        if self.property("current") == current:
            return
        self.setProperty("current", current)
        for widget in (self, self.glyph, self.label):
            widget.style().unpolish(widget)
            widget.style().polish(widget)


class PageStrip(QListWidget):
    """The chapter's pages, one item per page in ordinal order.

    Full (96 px) each row shows the page's thumbnail above its status glyph and
    1-based index; as a rail (28 px) the glyph above the index (MT-048, MT-086,
    MT-087). The item's text is the index in both modes, its tooltip the
    filename, and every item reads "Page N of M, <filename>, <progress>".

    Thumbnails decode lazily (MT-087 PO-2): `set_thumbnails` only queues them,
    and a zero-interval timer decodes `THUMBNAIL_BATCH` per event-loop tick,
    only while the full strip is shown. Each page is decoded at most once until
    the next `set_pages`."""

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("pageStrip")
        self.setAccessibleName("Pages")
        self.setItemDelegate(_NoTextDelegate(self))
        self._filenames: list[str] = []
        self._progress: list[PageProgress] = []
        self._rows: list[_PageRow] = []
        self._rail = False
        self._source_dir: Path | None = None
        self._thumbnails: list[QPixmap | None] = []
        self._thumbnail_states: list[ThumbnailState] = []
        self._thumbnail_sizes: list[QSize] = []
        self._queue: deque[int] = deque()
        self._timer = QTimer(self)
        self._timer.setInterval(0)
        self._timer.setSingleShot(False)
        self._timer.timeout.connect(self._decode_batch)
        self.setFixedWidth(STRIP_WIDTH)
        self.currentRowChanged.connect(self._show_current)

    @property
    def is_rail(self) -> bool:
        return self._rail

    def set_pages(self, filenames: Sequence[str], progress: Sequence[PageProgress]) -> None:
        """Replace every item: one per filename, labelled with its index and
        showing its page's progress. Forgets every thumbnail and the queue."""
        self._timer.stop()
        self._queue.clear()
        self._source_dir = None
        self._filenames = list(filenames)
        self._progress = list(progress)
        self._thumbnails = [None] * len(self._filenames)
        self._thumbnail_states = ["pending"] * len(self._filenames)
        self._thumbnail_sizes = [_DEFAULT_THUMBNAIL_AREA] * len(self._filenames)
        self.clear()
        self._rows = []
        for index, filename in enumerate(self._filenames):
            item = QListWidgetItem()
            item.setToolTip(filename)
            self.addItem(item)
            row = _PageRow()
            row.set_rail(self._rail)
            row.fitChanged.connect(partial(self._refit_row, index))
            self.setItemWidget(item, row)
            self._rows.append(row)
        for index in range(len(self._filenames)):
            self._show_progress(index)
        self._relabel()
        # The rebuild ran with no row current, and a caller's signal blocker
        # may hide the change that follows, so the rows are told now.
        self._show_current(self.currentRow())

    def _show_current(self, row: int) -> None:
        """Mark row `row` current and every other row not (MT-134)."""
        for index, page_row in enumerate(self._rows):
            page_row.set_current(index == row)

    def set_thumbnails(self, source_dir: Path, sizes: Sequence[tuple[int, int]]) -> None:
        """Queue every page's thumbnail, `sizes` being each page's stored
        `(width, height)` in the order of `set_pages`' filenames. Each area is
        sized now; nothing is decoded inside this call."""
        self._timer.stop()
        self._source_dir = source_dir
        self._thumbnail_sizes = [thumbnail_size(width, height) for width, height in sizes]
        self._thumbnails = [None] * len(self._thumbnail_sizes)
        self._thumbnail_states = ["pending"] * len(self._thumbnail_sizes)
        self._queue = deque(range(len(self._thumbnail_sizes)))
        for index, row in enumerate(self._rows):
            row.set_thumbnail_area(self._thumbnail_sizes[index])
            row.set_thumbnail("pending", None)
        self._resize_items()
        if not self._rail:
            self._timer.start()

    def thumbnail(self, index: int) -> QPixmap | None:
        """Row `index`'s decoded thumbnail, or None while pending or failed."""
        return self._thumbnails[index]

    def thumbnail_state(self, index: int) -> ThumbnailState:
        return self._thumbnail_states[index]

    def pending_thumbnails(self) -> int:
        """How many thumbnails are still queued."""
        return len(self._queue)

    def _decode_batch(self) -> None:
        """One tick of the queue: up to `THUMBNAIL_BATCH` pages, in order."""
        source_dir = self._source_dir
        for _ in range(THUMBNAIL_BATCH):
            if not self._queue or source_dir is None:
                break
            index = self._queue.popleft()
            # Looked up on this module per call, so the decode can be counted.
            image = decode_thumbnail(
                source_dir / self._filenames[index], self._thumbnail_sizes[index]
            )
            if image is None:
                self._thumbnail_states[index] = "failed"
            else:
                self._thumbnails[index] = QPixmap.fromImage(image)
                self._thumbnail_states[index] = "shown"
            self._rows[index].set_thumbnail(self._thumbnail_states[index], self._thumbnails[index])
        if not self._queue:
            self._timer.stop()

    def set_progress(self, index: int, progress: PageProgress) -> None:
        """Show `progress` on row `index`, in place: the item is not rebuilt, so
        the current row and the selection survive."""
        self._progress[index] = progress
        self._show_progress(index)

    def progress(self, index: int) -> PageProgress:
        """What row `index` shows."""
        return self._progress[index]

    def _show_progress(self, index: int) -> None:
        progress = self._progress[index]
        self._rows[index].set_status(progress.status)
        self.item(index).setData(
            Qt.ItemDataRole.AccessibleTextRole,
            page_accessible_text(index, len(self._filenames), self._filenames[index], progress),
        )

    def set_rail(self, rail: bool) -> None:
        """Switch between the rail and the full strip in place, so the current
        row, the selection and the decoded thumbnails survive. The rail pauses
        the thumbnail queue; the full strip resumes it."""
        if rail == self._rail:
            return
        self._rail = rail
        if rail:
            self._timer.stop()
        elif self._queue:
            self._timer.start()
        self.setFixedWidth(STRIP_RAIL_WIDTH if rail else STRIP_WIDTH)
        for row in self._rows:
            row.set_rail(rail)
        self._refit()

    def _relabel(self) -> None:
        for index in range(len(self._filenames)):
            text = str(index + 1)
            self.item(index).setText(text)
            self._rows[index].label.setText(text)
        self._refit()

    def _refit(self) -> None:
        """Re-judge every row's index against the rail (MT-090), then size
        every item to its row."""
        for index in range(len(self._rows)):
            self._apply_fit(index)
        self._resize_items()

    def _refit_row(self, index: int) -> None:
        """Row `index`'s font changed: re-judge it and re-size its item."""
        if index >= len(self._rows):
            return
        self._apply_fit(index)
        self.item(index).setSizeHint(self._rows[index].sizeHint())

    def _apply_fit(self, index: int) -> None:
        """Show or hide row `index`'s index, and give its item the tooltip
        that goes with the answer: the filename when the index is drawn, the
        page number and filename when it is not."""
        filename = self._filenames[index]
        drawn = self._rows[index].fit_index()
        self.item(index).setToolTip(
            filename if drawn else page_tooltip_text(index, len(self._filenames), filename)
        )

    def _resize_items(self) -> None:
        for index, row in enumerate(self._rows):
            # An unactivated layout reports a stale hint; the first re-polish
            # (set_current) would then re-size the item and move every row
            # below it (MT-134 AC-3).
            row.outer.activate()
            self.item(index).setSizeHint(row.sizeHint())


def _left_as_art(line: Line) -> bool:
    """MT-146 C-2: the line is out of translation because it was read as art."""
    return line.status == "excluded" and line.excluded == "art"


def _row_accessible_text(ordinal: int, total: int, japanese: str | None, line: Line) -> str:
    """`components.md` §5: the row's accessible name, ordinal first, status last.

    `English:` is the row's shown text, and reads "not translated" exactly when
    there is neither a proposal nor committed text (MT-016's rule, C-8's RED
    amendment).
    """
    ja = japanese if japanese is not None else "not read"
    if line.proposed_en is None and line.final_en is None:
        en = "not translated"
    else:
        en = effective_text(line)
    reason = failure_reason(line)
    if reason is not None:
        phrase = f"translation failed: {reason}"
    elif _left_as_art(line):
        phrase = _ART_PHRASE
    else:
        phrase = _STATUS_PHRASES[line.status]
    name = f"Bubble {ordinal} of {total}. Japanese: {ja}. English: {en}. {phrase}."
    # MT-156 C-6: the numbers sentence goes last, whatever the caption shows.
    mismatch = line_mismatch(line)
    if mismatch is not None:
        name = f"{name} {mismatch_sentence(mismatch)}."
    return name


def _unsaved_line(reading_index: int, japanese: str | None, english: str | None) -> Line:
    """The line MT-016's three-argument rows stand for: a proposal, unreviewed."""
    return Line(
        reading_index=reading_index,
        source_ja=japanese or "",
        proposed_en=english,
        final_en=None,
        status="proposed",
        edited_at=None,
    )


#: How a caption breaks: between words, and inside a word wider than the line.
_BREAK_ANYWHERE = QTextOption()
_BREAK_ANYWHERE.setWrapMode(QTextOption.WrapMode.WrapAtWordBoundaryOrAnywhere)


class _RowAction(QPushButton):
    """A row's button, which says when it takes focus: the list shows it.

    A click is judged by where the button was when the press was aimed. The press
    takes focus, which commits the text being left; the caption above the button
    may then come or go and move it from under the pointer (MT-197 R-3).
    """

    #: The button took focus, and not because its window or a menu gave it back:
    #: the user may have scrolled away before that.
    focused = Signal(QPushButton)

    #: Where the button was on the screen when the left press was aimed. None
    #: while that press itself is judged: its position is the button's own.
    _aimed_at: QPointF | None = None

    def mousePressEvent(self, event: QMouseEvent) -> None:
        if event.button() != Qt.MouseButton.LeftButton:
            super().mousePressEvent(event)
            return
        self._aimed_at = None
        super().mousePressEvent(event)
        # Not `mapToGlobal`: the button may be on its way already.
        self._aimed_at = event.globalPosition() - event.position()

    def hitButton(self, pos: QPoint) -> bool:
        """Qt asks this at the press, at each move of a pressed pointer and at the
        release. The last two are measured from where the press was aimed."""
        if self._aimed_at is not None:
            pos = pos + (self.mapToGlobal(QPointF()) - self._aimed_at).toPoint()
        return super().hitButton(pos)

    def focusInEvent(self, event: QFocusEvent) -> None:
        super().focusInEvent(event)
        if event.reason() not in (
            Qt.FocusReason.ActiveWindowFocusReason,
            Qt.FocusReason.PopupFocusReason,
        ):
            self.focused.emit(self)


class _RowCaption(QLabel):
    """A row's caption, on as many lines as its text needs at this width, and
    exactly that tall (MT-198).

    It lays its text out and draws it itself: a label's own word wrap clips a
    word wider than the line, and makes the row's height depend on its width.
    """

    #: The height the text needs at this width is another one. May be emitted
    #: from the caption's own resize: do not lay it out from the slot.
    heightChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        # An exception's reason is shown as its characters, never as markup.
        self.setTextFormat(Qt.TextFormat.PlainText)
        # It claims no width: a hint as wide as the message would widen every item.
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        self._needed_height = 0
        self._lay_out()

    def setText(self, text: str) -> None:
        super().setText(text)
        self._lay_out()

    def sizeHint(self) -> QSize:
        return QSize(super().sizeHint().width(), self._needed_height)

    def minimumSizeHint(self) -> QSize:
        return QSize(super().minimumSizeHint().width(), self._needed_height)

    def event(self, event: QEvent) -> bool:
        handled = super().event(event)
        if event.type() in (
            QEvent.Type.Resize,
            QEvent.Type.ContentsRectChange,
            QEvent.Type.FontChange,
        ):
            self._lay_out()
        return handled

    def paintEvent(self, event: QPaintEvent) -> None:
        painter = QPainter(self)
        painter.setPen(self.palette().color(self.foregroundRole()))
        self._layout.draw(painter, QPointF(self.contentsRect().topLeft()))

    def _lay_out(self) -> None:
        # A text layout breaks at a line separator, and not at "\n" as a label does.
        text = self.text().replace("\n", "\N{LINE SEPARATOR}")
        self._layout = QTextLayout(text, self.font())
        self._layout.setTextOption(_BREAK_ANYWHERE)
        self._layout.beginLayout()
        height = 0.0
        while (line := self._layout.createLine()).isValid():
            line.setLineWidth(self.contentsRect().width())
            line.setPosition(QPointF(0, height))
            height += line.height()
        self._layout.endLayout()
        self.update()
        if ceil(height) != self._needed_height:
            self._needed_height = ceil(height)
            self.updateGeometry()
            self.heightChanged.emit()


class TranslationRow(QWidget):
    """One line, in three strips (§5 "The stacked row"): the status gutter and
    the ordinal badge beside the editor; the caption, when there is one, under
    the editor's text; the actions under the editor.

    The status action is at the editor's left edge and Remove or Restore at its
    right edge: on one line while both fit, else on two. The gutter and the
    badge have one width on every row of a page, so every text starts at one x.

    The gutter, the controls and the caption are the row's and follow the
    editor's state: re-rendered on every commit and on every save outcome.
    Which control shows depends on status only - Revert on `edited`, Accept on
    `proposed`, Retry line on `failed` - and never on hover or selection.

    The pointer entering or leaving the row is reported, not acted on; the row's
    hover ground is the dynamic property `hovered`, set from the link state.
    (`QListWidget.itemEntered` never fires for an item-widget row: the row takes
    the pointer. MT-016 Contract, RED amendment.)
    """

    entered = Signal(int)
    left = Signal(int)
    #: Retry line was pressed (PO-4: nothing is connected to it yet).
    retryRequested = Signal(int)
    #: Remove, Restore or `Ctrl+E`: (region_id, whether it is now to be excluded).
    exclusionToggled = Signal(int, bool)
    #: The row re-rendered after a commit or a save outcome.
    rendered = Signal()
    #: The actions went from one line to two or back, or the caption needs more
    #: lines or fewer, so the row needs another height. May be emitted from the
    #: row's own resize: do not lay it out from the slot.
    refitNeeded = Signal()
    #: An action to keep in the list's view, that button: it took focus, or it has
    #: focus and is at least partly in view as the row is about to re-render, which may
    #: move it (MT-197 R-4).
    actionFocused = Signal(QPushButton)

    def __init__(
        self, region_id: int, line: Line, save: SaveFn | None, parent: QWidget | None = None
    ) -> None:
        super().__init__(parent)
        self.setObjectName("translationRow")
        self.region_id = region_id
        # theme.qss paints the row's own ground and selection bar (MT-135).
        self.setAttribute(Qt.WidgetAttribute.WA_StyledBackground, True)
        self.setProperty("hovered", False)
        self.setProperty("selected", False)
        self._save_error: str | None = None
        self._ordinal_count = region_id + 1

        self.gutter = QLabel()
        self.gutter.setObjectName("rowGutter")
        self.gutter.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.badge = QLabel(str(region_id + 1))
        self.badge.setObjectName("rowBadge")
        self.badge.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.editor = LineEditor(line, save)
        self.editor.setObjectName("rowEditor")
        self.error_caption = _RowCaption()
        self.error_caption.setObjectName("rowErrorCaption")
        self.revert_button = self._action("Revert", self.editor.revert)
        self.accept_button = self._action("Accept", self.editor.accept_line)
        self.retry_button = self._action("Retry line", self._request_retry)
        # MT-120, §5 "Row actions": Remove last in the tab order, Restore alone
        # on a removed row. Styled as the row's other actions are (no `ghost`
        # rule exists in theme.qss yet); the tooltips are the Lead Designer's.
        self.exclude_button = self._action("Remove", self.toggle_exclusion)
        self.exclude_button.setToolTip(
            "Leave this bubble out of translation. Nothing on the page is erased."
        )
        self.restore_button = self._action("Restore", self.toggle_exclusion)
        self.restore_button.setToolTip("Put this bubble back into translation.")
        self._actions = (
            self.revert_button,
            self.accept_button,
            self.retry_button,
            self.exclude_button,
            self.restore_button,
        )

        # The row must hint no wider than the column (C-8's RED amendment): the
        # editor and the caption under it take whatever width is left and claim
        # none. The height of each is its hint, which follows its text (MT-196
        # C-5, MT-198 C-3); the cells beside the editor stay at the top (D-4).
        self.editor.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        top = Qt.AlignmentFlag.AlignTop
        left = top | Qt.AlignmentFlag.AlignLeft
        self._grid = QGridLayout(self)
        self._grid.setContentsMargins(
            tokens_gen.SPACE_S2, tokens_gen.SPACE_S2, tokens_gen.SPACE_S2, tokens_gen.SPACE_S1
        )
        self._grid.setSpacing(tokens_gen.SPACE_S1)
        self._grid.setColumnStretch(2, 1)
        self._grid.addWidget(self.gutter, 0, 0, top)
        self._grid.addWidget(self.badge, 0, 1, top)
        self._grid.addWidget(self.editor, 0, 2, top)
        self._grid.addWidget(self.error_caption, 1, 2)
        # Two actions on one line share one cell, each at its own side. So the
        # row hints the width of the wider one whether they are on one line or
        # two: a hint of both would widen the list's items to fit them, and the
        # second line would never be reached (MT-197 C-3).
        for button in (self.revert_button, self.accept_button, self.retry_button):
            self._grid.addWidget(button, 2, 2, left)
        self._two_lines = False
        self._place_end_actions()

        self.editor.statusChanged.connect(self._render)
        self.editor.saveFailed.connect(self._on_save_failed)
        self.editor.saveSucceeded.connect(self._on_save_succeeded)
        self.editor.heightChanged.connect(self._fit_cells)
        self.error_caption.heightChanged.connect(self.refitNeeded)
        self._render()

    def set_ordinal_count(self, total: int) -> None:
        """Take the number of rows on the page: the badge is as wide as the
        largest ordinal, on every row. A row by itself knows only its own."""
        self._ordinal_count = total
        self._fit_width()

    def _fit_cells(self) -> None:
        """Keep the glyph and the ordinal beside the first visual line: each is
        centred in a cell as tall as a one-line editor (MT-196 D-4)."""
        height = self.editor.first_line_height()
        self.gutter.setFixedHeight(height)
        self.badge.setFixedHeight(height)

    def _fit_width(self) -> None:
        """Size the glyph's and the ordinal's cells from their fonts, start the
        caption at the text's left edge, then put the actions on one line if they
        fit under the editor, else on two."""
        glyph = self.gutter.fontMetrics().horizontalAdvance
        self.gutter.setFixedWidth(max(glyph(text) for text in STATUS_GLYPHS.values()))
        ordinal = self.badge.fontMetrics().horizontalAdvance
        self.badge.setFixedWidth(ordinal(str(self._ordinal_count)))
        inset = self.editor.viewport().x() + int(self.editor.document().documentMargin())
        self.error_caption.setContentsMargins(inset, 0, 0, 0)
        lead = self.gutter.minimumWidth() + self.badge.minimumWidth() + 2 * tokens_gen.SPACE_S1
        strip = self.width() - 2 * tokens_gen.SPACE_S2 - lead
        hints = [button.sizeHint().width() for button in self._actions if not button.isHidden()]
        two_lines = len(hints) > 1 and sum(hints) + tokens_gen.SPACE_S2 > strip
        if two_lines != self._two_lines:
            self._two_lines = two_lines
            self._place_end_actions()
            self.refitNeeded.emit()

    def _place_end_actions(self) -> None:
        """Remove and Restore at the right, on the status action's line or under
        it. Neither leaves the row, so focus and the tab order stay."""
        line = 3 if self._two_lines else 2
        for button in (self.exclude_button, self.restore_button):
            self._grid.removeWidget(button)
            self._grid.addWidget(
                button, line, 2, Qt.AlignmentFlag.AlignTop | Qt.AlignmentFlag.AlignRight
            )

    def _action(self, label: str, act: Callable[[], None]) -> QPushButton:
        button = _RowAction(label)
        button.setAccessibleName(label)
        # As wide as its hint and no wider; the height is not the sheet's.
        button.setSizePolicy(QSizePolicy.Policy.Maximum, QSizePolicy.Policy.Fixed)
        button.setFixedHeight(ROW_ACTION_HEIGHT)
        button.clicked.connect(act)
        button.focused.connect(self.actionFocused)
        return button

    def _request_retry(self) -> None:
        self.retryRequested.emit(self.region_id)

    def toggle_exclusion(self) -> None:
        """Ask for this row's region to be removed, or restored if it is removed
        (Remove, Restore, `Ctrl+E`). The workspace stores it and calls `set_line`."""
        self.exclusionToggled.emit(self.region_id, self.editor.status != "excluded")

    def set_line(self, line: Line) -> None:
        """Take `line` as the store now reads it, and re-render in place."""
        self.editor.set_line(line)
        self._render()

    def _on_save_failed(self, reason: str) -> None:
        self._save_error = reason
        self._render()

    def _on_save_succeeded(self) -> None:
        self._save_error = None
        self._render()

    def _render(self) -> None:
        for button in self._actions:
            # Wholly out of view, the user scrolled away from it: it is left there.
            if button.hasFocus() and not button.visibleRegion().isEmpty():
                self.actionFocused.emit(button)
        status = self.editor.status
        self.gutter.setText(STATUS_GLYPHS[status])
        self.gutter.setProperty("status", status)
        # theme.qss colours the glyph by `status` (MT-061); without a re-polish
        # a status change keeps the old rule's colour.
        self.gutter.style().unpolish(self.gutter)
        self.gutter.style().polish(self.gutter)
        # Inert for painting under the application sheet, which wins; kept as
        # the palette record MT-017's tests and MT-028's High Contrast read.
        palette = self.gutter.palette()
        palette.setColor(
            QPalette.ColorRole.WindowText,
            QColor(tokens_gen.TOKENS[STATUS_COLOR_TOKENS[status]]),
        )
        self.gutter.setPalette(palette)
        excluded = status == "excluded"
        # theme.qss paints a removed row's text `color.text.secondary` by the
        # editor's `status` (MT-120 C-6); re-polished as the gutter is.
        self.editor.setProperty("status", status)
        self.editor.style().unpolish(self.editor)
        self.editor.style().polish(self.editor)
        # Row-level status borders in theme.qss key on this (MT-136); without
        # the re-polish a status change keeps the old border (AC-7).
        self.setProperty("status", status)
        self.style().unpolish(self)
        self.style().polish(self)
        self.editor.setReadOnly(excluded)
        self.revert_button.setVisible(status == "edited")
        self.accept_button.setVisible(status == "proposed")
        self.retry_button.setVisible(status == "failed")
        self.exclude_button.setVisible(not excluded)
        self.restore_button.setVisible(excluded)
        line = self.editor.line
        # MT-156 C-6: the numbers sentence is the last term; a save error outranks it.
        mismatch = line_mismatch(line)
        caption = (
            self._save_error
            or failure_reason(line)
            or (_ART_CAPTION if _left_as_art(line) else None)
            or (mismatch_sentence(mismatch) if mismatch is not None else None)
        )
        self.error_caption.setText(caption or "")
        self.error_caption.setVisible(caption is not None)
        self._fit_cells()
        self._fit_width()
        self.rendered.emit()

    def set_hovered(self, hovered: bool) -> None:
        """Take or drop the hover ground (re-polished so theme.qss sees it)."""
        if bool(self.property("hovered")) == hovered:
            return
        self.setProperty("hovered", hovered)
        self.style().unpolish(self)
        self.style().polish(self)

    def set_selected(self, selected: bool) -> None:
        """Mark this row selected or not (MT-135). theme.qss keys the row's
        ground and bar on the `selected` property, and the HC override keys
        its gutter and badge ink on it through descendant selectors, which
        re-match only when the labels themselves are re-polished."""
        if self.property("selected") == selected:
            return
        self.setProperty("selected", selected)
        for widget in (self, self.gutter, self.badge):
            widget.style().unpolish(widget)
            widget.style().polish(widget)

    def event(self, event: QEvent) -> bool:
        handled = super().event(event)
        # A font or a sheet that changed reaches the row's parts one by one; each
        # then asks the row for a new layout, which comes once, after them all.
        if event.type() == QEvent.Type.LayoutRequest:
            self._fit_width()
        return handled

    def resizeEvent(self, event: QResizeEvent) -> None:
        super().resizeEvent(event)
        self._fit_width()

    def enterEvent(self, event: QEnterEvent) -> None:
        self.entered.emit(self.region_id)
        super().enterEvent(event)

    def leaveEvent(self, event: QEvent) -> None:
        self.left.emit(self.region_id)
        super().leaveEvent(event)


class TranslationColumn(QWidget):
    """The docked column of lines: one row per region, in region_id order."""

    #: The pointer entered a row (its region_id) or left one (the region_id it left).
    rowEntered = Signal(int)
    rowLeft = Signal(int)
    #: A row re-rendered after a commit or a save outcome: a line's status may
    #: have changed (MT-086 block 6). Not emitted by `set_rows`.
    linesChanged = Signal()

    #: A row's Remove / Restore / `Ctrl+E`: (region_id, now to be excluded).
    exclusionToggled = Signal(int, bool)

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("translationColumn")
        self.setAccessibleName("Translations")
        self.setMinimumWidth(COLUMN_MIN_WIDTH)
        self.setMaximumWidth(COLUMN_MAX_WIDTH)
        # §5 "Column header": "Page 7 — 18 lines, 12 reviewed", set by the
        # workspace from the page's `PageProgress` (MT-120 C-4).
        self.header = QLabel()
        self.header.setObjectName("columnHeader")
        self.list = QListWidget()
        self.list.setObjectName("translationList")
        self.list.setAccessibleName("Lines")
        # A row may be taller than the list, and item by item its lower part is
        # never in view (MT-196 C-5).
        self.list.setVerticalScrollMode(QAbstractItemView.ScrollMode.ScrollPerPixel)
        # Qt's own step is the first row's height, however tall that row is.
        self.list.verticalScrollBar().setSingleStep(_LIST_STEP)
        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.addWidget(self.header)
        layout.addWidget(self.list)
        self._rows: list[TranslationRow] = []
        # A row whose text, caption, width or action strip changed needs another height.
        # Never fitted from the editor's own resize, which leaves its text area
        # at the old size (MT-196 C-5): once, when the event loop is next idle.
        self._refit = QTimer(self)
        self._refit.setInterval(0)
        self._refit.setSingleShot(True)
        self._refit.timeout.connect(self._fit_items)
        #: What the pending fit is to bring into view if it still has focus: the
        #: editor whose own change asked for the fit, or an action of a row.
        self._following: QWidget | None = None
        self.list.currentRowChanged.connect(self._show_selected)
        # §4.7 / A-07: Ctrl+E toggles the focused row's exclusion. The shortcut
        # reaches a focused editor too (measured in RED), so the slot checks.
        self._exclusion_shortcut = QShortcut(QKeySequence("Ctrl+E"), self)
        self._exclusion_shortcut.setContext(Qt.ShortcutContext.WidgetWithChildrenShortcut)
        self._exclusion_shortcut.activated.connect(self._toggle_focused_exclusion)

    def _toggle_focused_exclusion(self) -> None:
        """`Ctrl+E` in the column: the row holding focus, else the current row.
        Inert while a line is being edited (AC-3)."""
        focused = QApplication.focusWidget()
        if isinstance(focused, LineEditor) and not focused.isReadOnly():
            return
        for row in self._rows:
            if focused is not None and row.isAncestorOf(focused):
                row.toggle_exclusion()
                return
        current = self.list.currentRow()
        if 0 <= current < len(self._rows):
            self._rows[current].toggle_exclusion()

    def set_rows(
        self,
        regions: Sequence[OrderedRegion],
        japanese: Sequence[str | None],
        english: Sequence[str | None],
        lines: Sequence[Line | None] | None = None,
        saves: Sequence[SaveFn | None] | None = None,
    ) -> None:
        """Replace every row, writing the old rows' pending saves first.

        The sequences are parallel. Without `lines` every row is MT-016's: an
        unreviewed proposal with nothing behind it to save to. A `None` entry
        in `lines` is that same line; `saves` defaults to no save for every row.
        """
        self.flush()
        with QSignalBlocker(self.list):
            self.list.clear()
            self._rows = []
            self._following = None
            total = len(regions)
            given = lines if lines is not None else [None] * total
            savers = saves if saves is not None else [None] * total
            for region, ja, en, line, save in zip(
                regions, japanese, english, given, savers, strict=True
            ):
                shown = line if line is not None else _unsaved_line(region.region_id, ja, en)
                row = TranslationRow(region.region_id, shown, save)
                row.set_ordinal_count(total)
                row.entered.connect(self.rowEntered.emit)
                row.left.connect(self.rowLeft.emit)
                row.exclusionToggled.connect(self.exclusionToggled.emit)
                item = QListWidgetItem()
                self.list.addItem(item)
                self.list.setItemWidget(item, row)
                self._rows.append(row)
                self._describe(item, row, region.ordinal, total, ja)
                for changed in (row.editor.heightChanged, row.editor.cursorPositionChanged):
                    changed.connect(partial(self._on_editor_changed, row.editor))
                row.refitNeeded.connect(self._refit.start)
                row.actionFocused.connect(self._follow)
                row.rendered.connect(
                    lambda item=item, row=row, ordinal=region.ordinal, ja=ja: self._on_rendered(
                        item, row, ordinal, total, ja
                    )
                )
        # The rebuild ran under the blocker, so the rows are told now.
        self._show_selected(self.list.currentRow())
        # Each row was described before its editor's first height at the list's
        # width had reached the row's hint (MT-197 C-4).
        self._refit.start()

    def _show_selected(self, row: int) -> None:
        """Mark row `row` selected and every other row not (MT-135)."""
        for index, translation_row in enumerate(self._rows):
            translation_row.set_selected(index == row)

    def _on_rendered(
        self, item: QListWidgetItem, row: TranslationRow, ordinal: int, total: int, ja: str | None
    ) -> None:
        self._describe(item, row, ordinal, total, ja)
        self.linesChanged.emit()

    def statuses(self) -> tuple[LineStatus, ...]:
        """Each row's line status, in row order."""
        return tuple(row.editor.line.status for row in self._rows)

    def _describe(
        self, item: QListWidgetItem, row: TranslationRow, ordinal: int, total: int, ja: str | None
    ) -> None:
        """The item's accessible name and size, from the row's current state."""
        item.setData(
            Qt.ItemDataRole.AccessibleTextRole,
            _row_accessible_text(ordinal, total, ja, row.editor.line),
        )
        # Recomputed on every render: the caption coming or going changes the
        # row's height.
        item.setSizeHint(row.sizeHint())

    def _on_editor_changed(self, editor: LineEditor) -> None:
        """An editor's height changed or its caret moved: fit the rows, and
        remember who asked if the list is to follow its caret."""
        if editor.hasFocus():
            self._follow(editor)
        else:
            self._refit.start()

    def _follow(self, widget: QWidget) -> None:
        """Bring `widget` into view once, after the next fit: leaving a text for
        an action may add a caption, which moves the action (MT-197 R-1)."""
        self._following = widget
        self._refit.start()

    def _fit_items(self) -> None:
        """Each item as tall as its row needs now, then the focused editor's caret
        or the focused action in view if it was among those that asked. No other
        row's change scrolls the list: the user may have scrolled away (MT-196 C-5)."""
        for index, row in enumerate(self._rows):
            self.list.item(index).setSizeHint(row.sizeHint())
        widget = self._following
        if widget is None:
            return
        self.list.doItemsLayout()  # until then every position is the old one
        if self._refit.isActive():
            return  # the scroll bar came or went and re-wrapped rows: fit those first
        self._following = None
        # Compared, not asked: a row that was replaced takes its widgets with it.
        if QApplication.focusWidget() is not widget:
            return
        if isinstance(widget, LineEditor):
            self._scroll_to(widget.viewport(), widget.cursorRect())
        else:
            self._scroll_to(widget, widget.rect())

    def _scroll_to(self, widget: QWidget, part: QRect) -> None:
        """Bring `part` of `widget` into the list's view by the least scroll. Any
        more could move a pressed button from under the pointer, and Qt would
        then drop the click."""
        view = self.list.viewport()
        top = widget.mapTo(view, part.topLeft()).y()
        below = top + part.height() - view.height()
        bar = self.list.verticalScrollBar()
        if top < 0:
            bar.setValue(bar.value() + top)
        elif below > 0:
            bar.setValue(bar.value() + below)

    def flush(self) -> None:
        """Write every row's pending save now. A field being typed in is left
        first, which commits it as leaving it would (C-7 row 11)."""
        for row in self._rows:
            if row.editor.hasFocus():
                row.editor.clearFocus()
            row.editor.flush()

    def row(self, region_id: int) -> TranslationRow:
        return self._rows[region_id]

    def select(self, region_id: int | None) -> None:
        """Make `region_id`'s row current and scroll it into view (None clears)."""
        if region_id is None:
            self.list.setCurrentRow(-1)
        else:
            self.list.setCurrentRow(region_id)
            self.list.scrollToItem(self.list.item(region_id))
        # The workspace calls this under a signal blocker on the list, so
        # currentRowChanged may not reach _show_selected (MT-135 C-4).
        self._show_selected(self.list.currentRow())

    def set_hovered(self, region_id: int | None) -> None:
        """Give only `region_id`'s row its hover ground. Never scrolls."""
        for row in self._rows:
            row.set_hovered(row.region_id == region_id)


def _saver(project: Project, page_ordinal: int, reading_index: int) -> SaveFn:
    """A row's save: its own line, on the page it was loaded from - not
    whichever page is shown when the save finally runs."""

    def save(text: str | None, status: LineStatus) -> None:
        commit_line(project, page_ordinal, reading_index, text, status)

    return save


def _shown_lines(regions: Sequence[RawRegion], review: Sequence[Line | None]) -> list[Line | None]:
    """One page's review lines, one per stored region, with a region removed
    from translation that has no `line` row given an `excluded` line of its
    own - `read_review_lines` says `None` for it (MT-120 C-2), and the row, the
    marker and the counts all have to see it removed."""
    lines: list[Line | None] = []
    for index, region in enumerate(regions):
        line = review[index] if index < len(review) else None
        if line is None and region.excluded is not None:
            line = Line(
                reading_index=index,
                source_ja="",
                proposed_en=None,
                final_en=None,
                status="excluded",
                edited_at=None,
                excluded=region.excluded,
            )
        lines.append(line)
    return lines


def _stored_progress(project: Project, ordinal: int) -> PageProgress:
    """One page's progress as the store has it (MT-086 block 6). `running` is
    never set: the workspace reads nothing during a run. A removed region counts
    in nothing (MT-120 AC-5), with or without a `line` row."""
    status = project.page_status(ordinal)
    shown = _shown_lines(project.read_regions(ordinal), read_review_lines(project, ordinal))
    lines = [None if line is None else line.status for line in shown]
    return page_progress(lines, page_done=status == PAGE_DONE, stale=status == PAGE_STALE)


def _return_sentence(project: Project, finished: bool) -> str:
    """MT-125's return announcement; `{d}` counts pages stored `done` (PO-3)."""
    pages = project.pages()
    done = sum(project.page_status(page.ordinal) == PAGE_DONE for page in pages)
    noun = "page" if len(pages) == 1 else "pages"
    lead = "Run finished." if finished else "Run stopped."
    return f"{lead} {done} of {len(pages)} {noun} done."


class Workspace(QMainWindow):
    """The window a chapter is reviewed in."""

    #: `layout.md` "Window": the minimum is enforced, not advisory (AC-4).
    MIN_SIZE: tuple[int, int] = (1100, 720)

    #: Emitted once per close, after every pending save is written (MT-054
    #: C-4): whoever opened the project closes it on this, never before.
    closed = Signal()

    def __init__(self, run_setup: RunSetup | None = None) -> None:
        super().__init__()
        self.setMinimumSize(*self.MIN_SIZE)
        # `None`: a window nobody gave a run setup cannot run (MainWindow C-3).
        self._run_setup = run_setup
        #: The run in flight, until the body returns; its panel in the body.
        self.run: RunController | None = None
        self.run_panel: RunProgressPanel | None = None
        #: The Run again dialog last opened, kept after it closes; `None` before.
        self.rerun_dialog: RerunDialog | None = None
        self._rerun_pipeline: Pipeline | None = None
        self._rerun_postlude: ChapterStep | None = None
        self._run_outcome: RunOutcome | None = None
        self._run_row = -1
        self._chapter: Chapter | None = None
        self._project: Project | None = None
        self._page_ordinal: int | None = None
        #: The page the column's rows were loaded for. It changes only when the
        #: rows are replaced, so a save retried after `_page_ordinal` has moved
        #: on still updates the strip row of the page it belongs to (MT-099).
        self._rows_ordinal: int | None = None
        self._render_controller: BakeController | None = None
        self._render_output = ""
        #: The theme controller the canvas follows; `None` until `follow_theme`.
        self._theme: ThemeController | None = None
        #: The Render dialog last opened, kept after it closes; `None` before.
        self.bake_dialog: BakeConfirmDialog | None = None
        #: The side of the breakpoint last laid out; `None` before the first resize.
        self._wide: bool | None = None
        #: The user dragged the column since the chapter was opened (Block 4).
        self._column_dragged = False
        #: Set while the breakpoint itself moves the splitter.
        self._reallocating = False
        #: Where the layout is remembered; `None` until `remember_layout` arms it.
        self._state_path: Path | None = None
        #: The remembered column width, applied once the window is laid out.
        self._pending_column: int | None = None
        #: The last normal (not maximised) `(width, height, x, y)`, in `pos()`
        #: terms - `normalGeometry()` is the client top-left once shown (A-2).
        self._normal = (self.width(), self.height(), self.x(), self.y())

        self.header = QWidget()
        self.header.setObjectName("workspaceHeader")
        self.header.setFixedHeight(HEADER_HEIGHT)
        # The chapter's cost after the run (MT-018 AC-9), at the header's end.
        self.cost_readout = CostReadout()
        # The chapter's name, leading the header at or above the breakpoint;
        # hidden, never removed, below it (MT-048 AC-5). The window opens narrow.
        self.chapter_name = plain_label("chapterName", "")
        self.chapter_name.setWordWrap(False)
        self.chapter_name.setVisible(False)
        header_row = QHBoxLayout(self.header)
        header_row.setContentsMargins(tokens_gen.SPACE_S4, 0, tokens_gen.SPACE_S4, 0)
        header_row.addWidget(self.chapter_name)
        header_row.addStretch(1)
        # Run again (MT-125): absent, not disabled, without a run setup; just
        # before the figure it concerns, unaffected by the name's hiding.
        self.rerun_button: ActivatedByEnter | None = None
        if run_setup is not None:
            self.rerun_button = ActivatedByEnter(_RERUN_TEXT)
            self.rerun_button.setObjectName("rerunButton")
            self.rerun_button.setAccessibleName(_RERUN_TEXT)
            self.rerun_button.setToolTip(_RERUN_TOOLTIP)
            self.rerun_button.clicked.connect(self._rerun)
            header_row.addWidget(self.rerun_button)
        header_row.addWidget(self.cost_readout)
        self.footer = QWidget()
        self.footer.setObjectName("workspaceFooter")
        self.footer.setFixedHeight(FOOTER_HEIGHT)
        # How the last render ended, then Render pages at the footer's end (§3).
        self.render_status = plain_label("renderStatus", "")
        self.render_button = ActivatedByEnter(_RENDER_TEXT)
        self.render_button.setObjectName("renderButton")
        self.render_button.setProperty("variant", "primary")
        self._set_render_loading(False)
        footer_row = QHBoxLayout(self.footer)
        footer_row.setContentsMargins(tokens_gen.SPACE_S4, 0, tokens_gen.SPACE_S4, 0)
        footer_row.addWidget(self.render_status, 1)
        footer_row.addWidget(self.render_button)

        self.page_strip = PageStrip()
        self.page_canvas = PageCanvas()
        self.page_canvas.setMinimumWidth(CANVAS_MIN_WIDTH)
        self.translation_column = TranslationColumn()

        self.splitter = QSplitter(Qt.Orientation.Horizontal)
        self.splitter.setChildrenCollapsible(False)
        self.splitter.addWidget(self.page_strip)
        self.splitter.addWidget(self.page_canvas)
        self.splitter.addWidget(self.translation_column)
        # The ONLY non-zero stretch: a wider window widens the art and nothing else.
        self.splitter.setStretchFactor(0, 0)
        self.splitter.setStretchFactor(1, 1)
        self.splitter.setStretchFactor(2, 0)
        self.splitter.setSizes([STRIP_WIDTH, CANVAS_MIN_WIDTH, COLUMN_DEFAULT_NARROW])
        self.splitter.splitterMoved.connect(self._on_splitter_moved)

        body = QWidget()
        layout = QVBoxLayout(body)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        layout.addWidget(self.header)
        layout.addWidget(self.splitter, 1)
        layout.addWidget(self.footer)
        self.setCentralWidget(body)
        self._body = layout

        self.link = LinkController(self)
        # Outside every layout and off-screen: read, never seen (§4.9).
        self.live_region = LiveRegion(body)

        self.page_strip.currentRowChanged.connect(self.show_page)
        self.link.selectionChanged.connect(self._on_selection_changed)
        self.link.hoverChanged.connect(self._on_hover_changed)
        self.page_canvas.regionClicked.connect(self.link.select)
        self.page_canvas.regionHovered.connect(self.link.hover)
        self.page_canvas.editRequested.connect(self._edit_selected)
        self.page_canvas.selectionStepRequested.connect(self._on_selection_step)
        self.translation_column.list.currentRowChanged.connect(self._on_current_row_changed)
        self.translation_column.rowEntered.connect(self.link.hover)
        self.translation_column.rowLeft.connect(self._on_row_left)
        self.translation_column.linesChanged.connect(self._refresh_page_progress)
        self.translation_column.exclusionToggled.connect(self._on_exclusion_toggled)
        # §4.7 / A-07: Ctrl+E on the canvas toggles the selected region.
        self._canvas_exclusion_shortcut = QShortcut(QKeySequence("Ctrl+E"), self.page_canvas)
        self._canvas_exclusion_shortcut.setContext(Qt.ShortcutContext.WidgetWithChildrenShortcut)
        self._canvas_exclusion_shortcut.activated.connect(self._toggle_selected_exclusion)
        self.render_button.clicked.connect(self._render_pages)

    def follow_theme(self, controller: ThemeController) -> None:
        """Put the canvas in `controller`'s mode now, and again on every apply (MT-073).

        The canvas reads the palette from the controller, so `themeApplied(bool)`
        keeps its signature."""
        self._theme = controller
        self._on_theme_applied(controller.high_contrast)
        controller.themeApplied.connect(self._on_theme_applied)

    def remember_layout(self, path: Path, *, work_area: WorkArea | None = None) -> None:
        """Apply the layout remembered in `path` now, and write it back on close (MT-088).

        Called before `show()`. With no usable file the window takes
        `first_run_size`; otherwise the file, fitted to `work_area()` by
        `clamp_state`, sets the size, the position, the maximised state and a
        dragged column's width. `work_area` defaults to this window's screen's
        available geometry. A window never armed reads and writes nothing."""
        self._state_path = path
        area = (work_area or self._screen_work_area)()
        state = read_state(path)
        if state is None:
            self.resize(*first_run_size(area, self.MIN_SIZE))
            return
        state = clamp_state(state, area, self.MIN_SIZE, (COLUMN_MIN_WIDTH, COLUMN_MAX_WIDTH))
        self.resize(state.width, state.height)
        self.move(state.x, state.y)
        self._normal = (state.width, state.height, state.x, state.y)
        if state.maximized:
            self.setWindowState(self.windowState() | Qt.WindowState.WindowMaximized)
        if state.column_width is not None:
            # A remembered drag is a drag: the breakpoint leaves it alone (MT-048).
            self._column_dragged = True
            self._pending_column = state.column_width

    def _screen_work_area(self) -> Rect:
        screen = self.screen() or QGuiApplication.primaryScreen()
        area = screen.availableGeometry()
        return (area.x(), area.y(), area.width(), area.height())

    def layout_state(self) -> WorkspaceState:
        """What closing would remember now: the normal size and position (in
        `pos()` terms even while maximised, A-2), the maximised flag, and the
        column's width if the user dragged it."""
        maximized = self.isMaximized()
        if maximized:
            width, height, x, y = self._normal
        else:
            width, height, x, y = self.width(), self.height(), self.pos().x(), self.pos().y()
        return WorkspaceState(
            width=width,
            height=height,
            x=x,
            y=y,
            maximized=maximized,
            column_width=self.splitter.sizes()[2] if self._column_dragged else None,
        )

    def _on_theme_applied(self, high_contrast: bool) -> None:
        if self._theme is not None:
            self.page_canvas.set_high_contrast(high_contrast, self._theme.palette)

    def load_chapter(self, project: Project) -> None:
        """List the project's pages in the strip; nothing is selected yet.

        The header's cost readout shows the chapter's total as final, or `$—`
        when no call was priced - keyed on a call existing, not on the total
        being non-zero (MT-018 AC-9)."""
        spent = ledger.chapter_total(project) if ledger.chapter_call_costs(project) else None
        self.cost_readout.show_final(spent, project.budget_ceiling() or DEFAULT_CEILING)
        self._project = project
        self._chapter = project.chapter
        self._page_ordinal = None
        # The old chapter's rows are not this strip's: their last saves, on
        # the flush below, update no row of it.
        self._rows_ordinal = None
        self._column_dragged = False
        name = display_name(self._chapter.source_dir)
        self.chapter_name.setText(name)
        self.chapter_name.setAccessibleName(f"Chapter {name}")
        progress = [_stored_progress(project, page.ordinal) for page in self._chapter.pages]
        with QSignalBlocker(self.page_strip):
            self.page_strip.set_pages([page.filename for page in self._chapter.pages], progress)
            self.page_strip.set_thumbnails(
                self._chapter.source_dir, [(p.width, p.height) for p in self._chapter.pages]
            )
        self.page_canvas.set_page(None)
        self.set_regions([], [], [])

    def _column_progress(self) -> tuple[int, PageProgress] | None:
        """The page the column's rows belong to, and its progress re-derived
        from their lines and that page's stored state; `None` with no project."""
        ordinal = self._rows_ordinal
        if self._project is None or ordinal is None:
            return None
        status = self._project.page_status(ordinal)
        progress = page_progress(
            self.translation_column.statuses(),
            page_done=status == PAGE_DONE,
            stale=status == PAGE_STALE,
        )
        return ordinal, progress

    def _refresh_page_progress(self) -> None:
        """The strip row of the page the column's rows belong to, re-derived
        from their lines and that page's stored state - in place, never by
        reloading (MT-086 AC-4). Not the page shown: a save retried after a
        page change re-renders the page left's rows (MT-099). The column's
        header follows the same progress (MT-120 C-4)."""
        current = self._column_progress()
        if current is None:
            return
        ordinal, progress = current
        self.page_strip.set_progress(ordinal, progress)
        self._show_header(ordinal, progress)

    def _refresh_header(self) -> None:
        """The column's header for the rows just loaded; the strip is left as
        `load_chapter` read it from the store."""
        current = self._column_progress()
        if current is not None:
            self._show_header(*current)

    def _show_header(self, ordinal: int, progress: PageProgress) -> None:
        """§5 "Column header": the lines a page has to review, removed ones not
        counted (MT-120 AC-5)."""
        self.translation_column.header.setText(
            f"Page {ordinal + 1} \N{EM DASH} {progress.total} lines, {progress.reviewed} reviewed"
        )

    def show_page(self, ordinal: int) -> None:
        """Decode page `ordinal` synchronously and show it with its stored
        regions and lines (MT-016 PO-2), or show why it failed."""
        assert self._chapter is not None, "show_page before load_chapter"
        # The page left's pending saves, while its rows still update its own
        # strip row and not the page entered's (MT-097).
        self.translation_column.flush()
        self._page_ordinal = ordinal
        page = self._chapter.pages[ordinal]
        pixmap = QPixmap(str(self._chapter.source_dir / page.filename))
        if pixmap.isNull():
            self.page_canvas.set_page(None, error=page.filename)
            self.set_regions([], [], [])
            return
        self.page_canvas.set_page(pixmap)
        self._load_regions(ordinal)

    def set_regions(
        self,
        regions: Sequence[OrderedRegion],
        japanese: Sequence[str | None],
        english: Sequence[str | None],
        lines: Sequence[Line | None] | None = None,
    ) -> None:
        """Populate the canvas and the column; hover cleared, and the first
        region selected (§4.1), or nothing on a page with no regions.

        Rows set here have nothing behind them to save to; a page shown from
        the project (`show_page`) saves through the store."""
        self._set_regions(regions, japanese, english, lines, None)

    def _set_regions(
        self,
        regions: Sequence[OrderedRegion],
        japanese: Sequence[str | None],
        english: Sequence[str | None],
        lines: Sequence[Line | None] | None,
        saves: Sequence[SaveFn | None] | None,
    ) -> None:
        self.link.hover(None)
        self.link.select(None)
        self.page_canvas.set_regions(regions)
        self.translation_column.set_rows(regions, japanese, english, lines=lines, saves=saves)
        # After `set_rows`: its flush may still re-render the old rows.
        self._rows_ordinal = self._page_ordinal
        if regions:
            self.link.select(0)

    def _load_regions(self, ordinal: int) -> None:
        """PO-2: the page's regions and their review lines (`None` where OCR has
        not run), each row saving to its own line of *this* page. A region
        removed from translation is marked so on its marker and its row
        (MT-120), whichever writer removed it."""
        assert self._project is not None
        # Pending saves first, so what is read below includes them.
        self.translation_column.flush()
        project = self._project
        stored = project.read_regions(ordinal)
        review = read_review_lines(project, ordinal)
        regions = [
            OrderedRegion(
                region_id=index, polygon=region.polygon, excluded=region.excluded is not None
            )
            for index, region in enumerate(stored)
        ]
        read = [review[index] if index < len(review) else None for index in range(len(regions))]
        japanese = [None if line is None or line.ocr_empty else line.source_ja for line in read]
        english = [None if line is None else line.proposed_en for line in read]
        lines = _shown_lines(stored, review)
        saves = [_saver(project, ordinal, index) for index in range(len(regions))]
        self._set_regions(regions, japanese, english, lines, saves)
        self._refresh_header()

    def render(self, *args: Any, **kwargs: Any) -> None:
        """Render pages (MT-066 C-4) when called bare; `QWidget.render` otherwise.

        The contract names the command `render()`, which shadows Qt's
        paint-into-a-device `render(target, ...)` - a call the theme tests make
        on this window. Any argument at all means Qt's."""
        if args or kwargs:
            super().render(*args, **kwargs)
            return
        self._render_pages()

    def _render_pages(self) -> None:
        """Write pending saves, then count on a worker; the dialog opens when
        the counts arrive. Before `load_chapter`, and while a step is running,
        it does nothing - nor while a run is on (MT-125)."""
        if self._chapter is None or self.run is not None or self.render_button.property("loading"):
            return
        # First, so an edit typed and not yet saved is counted as reviewed.
        self.translation_column.flush()
        controller = BakeController(project_dir_for(self._chapter.source_dir), self)
        controller.previewed.connect(self._on_render_previewed)
        controller.baked.connect(self._on_render_baked)
        controller.failed.connect(self._on_render_failed)
        self._render_controller = controller
        self._set_render_loading(True)
        controller.preview()

    def _set_render_loading(self, loading: bool) -> None:
        """§1's loading state: `···` at the rest width, focus kept, ", working"."""
        button = self.render_button
        # The rest width, held while the shorter indicator shows (no reflow).
        button.setMinimumWidth(button.width() if loading else 0)
        button.setProperty("loading", loading)
        button.setText(_RENDER_LOADING_TEXT if loading else _RENDER_TEXT)
        button.setAccessibleName(_RENDER_LOADING_NAME if loading else _RENDER_TEXT)
        button.style().unpolish(button)
        button.style().polish(button)

    def _on_render_previewed(self, preview: BakePreview) -> None:
        self._set_render_loading(False)
        self._render_output = str(preview.output_dir)
        if self.bake_dialog is not None:
            self.bake_dialog.deleteLater()
        self.bake_dialog = BakeConfirmDialog(preview, self)
        self.bake_dialog.finished.connect(self._on_bake_dialog_finished)
        self.bake_dialog.open()

    def _on_bake_dialog_finished(self, result: int) -> None:
        # Explicitly, and the window first: offscreen, nothing is active once
        # the dialog hides, and setFocus alone lands nowhere (C-2's amendment).
        self.activateWindow()
        self.render_button.setFocus(Qt.FocusReason.OtherFocusReason)
        if result != QDialog.DialogCode.Accepted.value or self._render_controller is None:
            return
        self.translation_column.flush()
        self._set_render_loading(True)
        self._render_controller.bake()

    def _on_render_baked(self, report: BakeReport) -> None:
        pages = report.pages_written
        noun = "page" if pages == 1 else "pages"
        sentence = f"Rendered {pages} {noun} to {self._render_output}."
        if report.font_fallback != "none":
            # MT-027 PO-2: said beside the render, not in a banner.
            sentence += (
                f" Lettered in {report.font_family} because the font folder in settings"
                f" could not be used: {report.font_detail}."
            )
        self._end_render(sentence)

    def _on_render_failed(self, reason: str) -> None:
        self._end_render(f"Render failed: {reason}")

    def _end_render(self, sentence: str) -> None:
        self._say(sentence)
        self._set_render_loading(False)

    def _say(self, sentence: str) -> None:
        """The footer's status line, announced."""
        self.render_status.setText(sentence)
        self.live_region.announce(sentence)

    def _rerun(self) -> None:
        """Run again (MT-125 C-1): write pending saves, then models, build and
        select - each refusal said in the footer - then state the run in a
        `RerunDialog`. Nothing is created and nothing runs before the confirm.
        Before `load_chapter`, during a run, or while a render step is
        loading, it does nothing."""
        setup = self._run_setup
        if (
            setup is None
            or self._project is None
            or self.run is not None
            or self.render_button.property("loading")
        ):
            return
        self.translation_column.flush()
        models = setup.resolve_models()
        if models is None:
            self._say(NO_MODELS)
            return
        try:
            pipeline = setup.build_stages(models)
            # MT-141 AC-2: the consistency pass, run after the last page.
            postlude = setup.build_postlude() if setup.build_postlude is not None else None
            estimate = page_estimate(setup.select_model())
        except (ProviderError, UnknownContextMode) as error:
            self._say(str(error))
            return
        # Reads only, one pass over every page stage, on this thread: nothing
        # is running. `page_stages`, because the translate stage the preview
        # counts lives in `after_prelude` (MT-130 PO-12).
        preview = rerun_preview(self._project, pipeline.page_stages, estimate)
        self._rerun_pipeline = pipeline
        self._rerun_postlude = postlude
        if self.rerun_dialog is not None:
            self.rerun_dialog.deleteLater()
        self.rerun_dialog = RerunDialog(preview, self)
        self.rerun_dialog.finished.connect(self._on_rerun_dialog_finished)
        self.rerun_dialog.open()

    def _on_rerun_dialog_finished(self, result: int) -> None:
        # The window first, as `_on_bake_dialog_finished` (offscreen focus).
        self.activateWindow()
        if result != QDialog.DialogCode.Accepted.value:
            self._focus_rerun()
            return
        self._start_run()

    def _focus_rerun(self) -> None:
        if self.rerun_button is not None:
            self.rerun_button.setFocus(Qt.FocusReason.OtherFocusReason)

    def _start_run(self) -> None:
        """The body becomes the run's `RunProgressPanel`; the stages run on a
        worker over its own `Project`, while this window's reads nothing."""
        assert self._project is not None and self._chapter is not None
        assert self._rerun_pipeline is not None
        self._run_row = self.page_strip.currentRow()
        ceiling = self._project.budget_ceiling() or DEFAULT_CEILING
        panel = RunProgressPanel(ceiling, chapter=self._chapter)
        self.run_panel = panel
        self._run_outcome = None
        # The focused control is about to be hidden or disabled (D-2).
        self.setFocus(Qt.FocusReason.OtherFocusReason)
        self.splitter.hide()
        self._body.insertWidget(self._body.indexOf(self.splitter) + 1, panel, 1)
        self._set_run_on(True)
        run = RunController(
            project_dir_for(self._chapter.source_dir),
            self._rerun_pipeline,
            self,
            postlude=self._rerun_postlude,
        )
        self.run = run
        # Bound methods, so each arrives queued on this thread.
        run.event.connect(panel.on_event)
        run.ended.connect(self._run_ended)
        panel.review_requested.connect(self._return_from_run)
        run.start()

    def _set_run_on(self, on: bool) -> None:
        """Neither action is activatable while a run is on, and each says why."""
        self.render_button.setEnabled(not on)
        self.render_button.setToolTip(_RUN_ON_TOOLTIP if on else "")
        if self.rerun_button is not None:
            self.rerun_button.setEnabled(not on)
            self.rerun_button.setToolTip(_RUN_ON_TOOLTIP if on else _RERUN_TOOLTIP)

    def _run_ended(self, outcome: RunOutcome) -> None:
        """A finished run returns the body; any other outcome leaves the panel's
        banner saying why, and its action returns it."""
        self._run_outcome = outcome
        if outcome.outcome == RUN_FINISHED:
            self._return_from_run()

    def _return_from_run(self, _kept: int = 0) -> None:
        """The body back, reloaded from the same open project, on the page shown
        before the run, focus on Run again, and the run's end announced."""
        panel, self.run_panel = self.run_panel, None
        if panel is None or self._project is None:
            return
        self._body.removeWidget(panel)
        panel.hide()
        panel.deleteLater()
        self.splitter.show()
        self._set_run_on(False)
        self.load_chapter(self._project)
        if 0 <= self._run_row < self.page_strip.count():
            self.page_strip.setCurrentRow(self._run_row)
        finished = self._run_outcome is not None and self._run_outcome.outcome == RUN_FINISHED
        self.live_region.announce(_return_sentence(self._project, finished))
        self.run = None
        self.activateWindow()
        self._focus_rerun()

    def resizeEvent(self, event: QResizeEvent) -> None:
        super().resizeEvent(event)
        self._track_normal()
        self._apply_breakpoint()

    def moveEvent(self, event: QMoveEvent) -> None:
        super().moveEvent(event)
        self._track_normal()

    def _track_normal(self) -> None:
        """Record the normal geometry in `pos()` terms while the window is in it."""
        abnormal = (
            Qt.WindowState.WindowMaximized
            | Qt.WindowState.WindowMinimized
            | Qt.WindowState.WindowFullScreen
        )
        if not self.windowState() & abnormal:
            self._normal = (self.width(), self.height(), self.pos().x(), self.pos().y())

    def showEvent(self, event: QShowEvent) -> None:
        super().showEvent(event)
        if self._pending_column is not None:
            # Splitter sizes are unreliable until the window is laid out.
            column, self._pending_column = self._pending_column, None
            QTimer.singleShot(0, self, partial(self._apply_remembered_column, column))

    def _apply_remembered_column(self, column: int) -> None:
        strip, canvas, current = self.splitter.sizes()
        self._reallocating = True
        try:
            self.splitter.setSizes([strip, canvas + current - column, column])
        finally:
            self._reallocating = False

    def _apply_breakpoint(self) -> None:
        """Lay out the side of the breakpoint the window is on.

        The splitter is reallocated only when the side CHANGES, and only if the
        column was not dragged: a resize on one side leaves every size to the
        canvas's stretch, so the art takes the whole delta."""
        wide = self.width() >= BREAKPOINT_WIDTH
        self.page_strip.set_rail(not wide)
        self.chapter_name.setVisible(wide)
        if wide == self._wide:
            return
        self._wide = wide
        if not self._column_dragged:
            strip = STRIP_WIDTH if wide else STRIP_RAIL_WIDTH
            column = COLUMN_DEFAULT_WIDE if wide else COLUMN_DEFAULT_NARROW
            remaining = self.splitter.width() - strip - column - 2 * self.splitter.handleWidth()
            self._reallocating = True
            try:
                self.splitter.setSizes([strip, remaining, column])
            finally:
                self._reallocating = False

    def _on_splitter_moved(self, _pos: int, index: int) -> None:
        if not self._reallocating and index == 2:
            self._column_dragged = True

    def closeEvent(self, event: QCloseEvent) -> None:
        """Wait for a render in flight, write every pending save (C-7), then close.

        A render cannot be cancelled, and the project is closed on `closed`,
        so the wait comes first. `closed` is the last thing done: a slot that
        closes the project must find nothing left to write (MT-054 C-4). An
        armed window (`remember_layout`) writes its layout just before it. A
        run in progress is cancelled and waited for first, `MainWindow`'s
        order, so its worker has closed its project (MT-125 AC-6)."""
        if self.run is not None and self.run.is_running():
            self.run.cancel()
            self.run.wait()
        if self._render_controller is not None:
            self._render_controller.wait()
        self.translation_column.flush()
        if self._state_path is not None:
            # A failed write is not a reason to keep the window open (AC-4).
            write_state(self._state_path, self.layout_state())
        super().closeEvent(event)
        self.closed.emit()

    def _on_current_row_changed(self, row: int) -> None:
        self.link.select(row if row >= 0 else None)

    def _on_selection_step(self, step: str) -> None:
        """Up/Down/Home/End on the canvas (MT-050). Clamped, never wrapped; the
        restyle, reveal, row and announcement follow from `_on_selection_changed`."""
        count = len(self.page_canvas.markers)
        current = self.link.state.selected_region_id
        if count == 0 or current is None:
            return
        targets = {
            "previous": max(current - 1, 0),
            "next": min(current + 1, count - 1),
            "first": 0,
            "last": count - 1,
        }
        self.link.select(targets[step])

    def _on_row_left(self, region_id: int) -> None:
        # Only the row that is hovered may clear it: leaving one row for the
        # next must not wipe the next row's hover.
        if self.link.state.hovered_region_id == region_id:
            self.link.hover(None)

    def _on_selection_changed(self, region_id: int | None) -> None:
        self.page_canvas.set_link_state(self.link.state)
        with QSignalBlocker(self.translation_column.list):
            self.translation_column.select(region_id)
        if region_id is None:
            return
        self.page_canvas.reveal(region_id)
        announcement = f"Bubble {region_id + 1} of {len(self.page_canvas.markers)} selected."
        if self._chapter is not None and self._page_ordinal is not None:
            announcement += f" Page {self._page_ordinal + 1} of {len(self._chapter.pages)}."
        self.live_region.announce(announcement)

    def _on_hover_changed(self, region_id: int | None) -> None:
        self.page_canvas.set_link_state(self.link.state)
        self.translation_column.set_hovered(region_id)

    def _edit_selected(self) -> None:
        """Enter on the canvas: begin editing the selected line - except a line
        removed from translation, where focus lands on the column's list and
        nothing becomes editable (MT-120 AC-7)."""
        selected = self.link.state.selected_region_id
        if selected is None:
            return
        row = self.translation_column.row(selected)
        if row.editor.status == "excluded":
            self.translation_column.list.setFocus(Qt.FocusReason.OtherFocusReason)
            return
        row.editor.setFocus(Qt.FocusReason.OtherFocusReason)

    def _toggle_selected_exclusion(self) -> None:
        """`Ctrl+E` on the canvas: the selected region's row toggles (AC-3)."""
        selected = self.link.state.selected_region_id
        if selected is not None:
            self.translation_column.row(selected).toggle_exclusion()

    def _on_exclusion_toggled(self, region_id: int, excluded: bool) -> None:
        """Store the user's removal (or its undoing), then update that row and
        marker in place from what the store now reads - no rebuild, no change of
        selection - announce it, and refresh the counts (MT-120 C-4, C-5).

        Rows with nothing behind them to save to (`set_regions`) are left as
        they are: there is no store to remove the region from."""
        ordinal = self._rows_ordinal
        if self._project is None or ordinal is None:
            return
        project = self._project
        row = self.translation_column.row(region_id)
        # A pending save first: once removed, the line refuses a commit.
        row.editor.flush()
        project.set_excluded(ordinal, region_id, "user" if excluded else None)
        stored = project.read_regions(ordinal)
        review = read_review_lines(project, ordinal)
        line = _shown_lines(stored, review)[region_id]
        is_excluded = stored[region_id].excluded is not None
        self.page_canvas.set_region_excluded(region_id, is_excluded)
        # Re-renders the row, which refreshes the strip and the header.
        row.set_line(line if line is not None else _unsaved_line(region_id, None, None))
        number = region_id + 1
        self.live_region.announce(
            f"Bubble {number} removed from translation."
            if is_excluded
            else f"Bubble {number} restored."
        )
