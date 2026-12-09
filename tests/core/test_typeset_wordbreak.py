"""MT-187: a word may break, with a drawn hyphen, where that sets the block larger.

The rule is `docs/wiki/design/typeset-font.md` §7.1 (W-1 to W-8); the shapes
are the story's `## Contract` (C-2 to C-9). Three halves:

- **The word rule** (`mangatl.typeset.wordbreak`, AC-3): `break_points` over
  every row of the Design notes' worked-examples table and C-3's list, the
  Liang reader against data pyphen itself wrote (`hyph_en_us_points.tsv`), and
  the vendored pattern text pinned by its SHA-256 (C-2).
- **The threshold** (`fit.min_broken_size`, W-1): C-4's table, read out.
- **The block** (`fit.typeset`, AC-1, AC-2, AC-4 to AC-7): the C-9 fixtures,
  each sized and lined as C-9 measured. Every criterion asserts its control
  first - the unbroken block, `typeset(..., word_breaks=False)`, which is the
  code as it was before this story (C-4, PO-4).

**The modules are imported inside fixtures**, not at the top, so this file is
collected while `wordbreak` and `_hyph_en_us` do not exist: each test fails on
its own, and a missing module cannot stop the whole unit run at collection.

**Fitting areas are computed here**, from the literal 0.12
(`_typeset_oracle.PINNED_INSET_RATIO`), never by calling `fit.fitting_area`; the
expected advances and ink boxes are read from the font with fontTools
(`_typeset_oracle`). The 1.10 of W-1 is written out here too.

**The pyphen data file** was made once, in RED (2026-12-08), from an ephemeral
overlay - pyphen is not a dependency of this project, runtime or test (C-2,
C-11). From the repository root::

    uv run --no-sync --with pyphen==0.19.0 python gen_points.py

where `gen_points.py` is::

    import pathlib, re, subprocess
    import pyphen
    files = subprocess.run(["git", "ls-files", "docs/wiki/*.md"],
                           capture_output=True, text=True, check=True).stdout.split()
    words = set()
    for f in files:
        text = pathlib.Path(f).read_text(encoding="utf-8")
        words |= {w.lower() for w in re.findall(r"[A-Za-z]+", text)}
    dic = pyphen.Pyphen(lang="en_US", left=2, right=3)
    rows = [f"{w}\\t{','.join(map(str, dic.positions(w)))}"
            for w in sorted(words) if len(w) >= 4]
    pathlib.Path("tests/core/hyph_en_us_points.tsv").write_text(
        "\\n".join(rows) + "\\n", encoding="utf-8", newline="\\n")

The word source is every run of ASCII letters in the tracked `docs/wiki/*.md`
at HEAD `2a203cb`, lower-cased, four letters or more: 5,999 distinct words,
3,941 of them with at least one point. pyphen's dictionary file there was
106,414 bytes with C-2's SHA-256.
"""

from __future__ import annotations

import ast
import hashlib
import importlib
import math
import sys
from collections.abc import Sequence
from pathlib import Path
from types import ModuleType

import _typeset_oracle as oracle
import pytest
from shapely.geometry import MultiPolygon, box
from shapely.geometry import Polygon as ShapelyPolygon

from mangatl.typeset import fit
from mangatl.typeset.fit import PlacedGlyph, TypesetBlock, layout_at, typeset
from mangatl.typeset.font import FACE_FILES, Faces, load_faces

POINTS_TSV = Path(__file__).with_name("hyph_en_us_points.tsv")

#: C-2: the en-US pattern file of the wheel `pyphen==0.19.0`, whole and unchanged.
PATTERN_SHA256 = "486fb6840b1049d5d252ef784be11cd4dc2be0bf296568b74b41e4f4e17cba7d"
PATTERN_BYTES = 106_414

#: W-1, written out rather than read from `fit.HYPHENATE_MIN_GAIN`.
PINNED_MIN_GAIN = 1.10

#: W-4, written out: letters before the first break, letters after the last.
PINNED_MIN_BEFORE, PINNED_MIN_AFTER = 2, 3


@pytest.fixture(scope="module")
def wb() -> ModuleType:
    return importlib.import_module("mangatl.typeset.wordbreak")


@pytest.fixture(scope="module")
def hyph() -> ModuleType:
    return importlib.import_module("mangatl.typeset._hyph_en_us")


@pytest.fixture(scope="module")
def faces() -> Faces:
    return load_faces()


def ellipse(w: float, h: float) -> list[tuple[float, float]]:
    """The story's "ellipse W x H": 96 points about (400, 400)."""
    return [
        (400 + w / 2 * math.cos(2 * math.pi * k / 96), 400 + h / 2 * math.sin(2 * math.pi * k / 96))
        for k in range(96)
    ]


def expected_area(polygon: Sequence[tuple[float, float]]) -> ShapelyPolygon:
    """The fitting area from the pinned 0.12 - independent of `fit.fitting_area`."""
    shape = ShapelyPolygon(polygon)
    x0, y0, x1, y1 = shape.bounds
    inner = shape.buffer(-oracle.PINNED_INSET_RATIO * min(x1 - x0, y1 - y0))
    if isinstance(inner, MultiPolygon):
        inner = max(inner.geoms, key=lambda g: g.area)
    return inner


def line_texts(block: TypesetBlock) -> list[str]:
    """Each line's characters as placed, an inserted hyphen included."""
    return ["".join(g.char for g in line.glyphs) for line in block.lines]


def glyphs(block: TypesetBlock) -> list[PlacedGlyph]:
    return [g for line in block.lines for g in line.glyphs]


def inserted(block: TypesetBlock) -> list[PlacedGlyph]:
    return [g for g in glyphs(block) if g.inserted]


def joined(block: TypesetBlock) -> str:
    """AC-6's join: inserted hyphens dropped, then `_typeset_oracle.join_glyph_lines`."""
    return oracle.join_glyph_lines(
        [[(g.char, g.inserted) for g in line.glyphs] for line in block.lines]
    )


def height(block: TypesetBlock) -> float:
    """From the first line's top to the last line's bottom (AC-2)."""
    return block.lines[-1].top + block.lines[-1].height - block.lines[0].top


def break_offsets(block: TypesetBlock) -> list[int]:
    """Offsets into `block.text` at which a line ends in an inserted hyphen."""
    offsets: list[int] = []
    at = 0
    for i, line in enumerate(block.lines):
        kept = [g for g in line.glyphs if not g.inserted]
        at += len(kept)
        ends_inserted = bool(line.glyphs) and line.glyphs[-1].inserted
        if ends_inserted:
            offsets.append(at)
        elif i < len(block.lines) - 1 and not (kept and kept[-1].char == "-"):
            at += 1  # the consumed space
    return offsets


def unbroken(text: str, polygon: Sequence[tuple[float, float]], faces: Faces) -> TypesetBlock:
    """The block as shipped before MT-187: no word broken (C-4, PO-4)."""
    return typeset(text, polygon, faces, word_breaks=False)


# =====================================================================================
# C-2: the vendored pattern text
# =====================================================================================


def test_the_vendored_pattern_text_is_pyphens_en_us_file_byte_for_byte(hyph: ModuleType) -> None:
    data = hyph.HYPH_EN_US.encode("utf-8")
    assert len(data) == PATTERN_BYTES
    assert hashlib.sha256(data).hexdigest() == PATTERN_SHA256


def test_the_vendored_pattern_module_carries_the_pattern_files_licence(hyph: ModuleType) -> None:
    doc = " ".join((hyph.__doc__ or "").split())
    for needle in (
        "BSD-style. Unlimited copying, redistribution and modification of this file "
        "is permitted with this copyright and license information.",
        "% Unlimited copying and redistribution of this file are permitted as long "
        "% as this file is not modified.",
        "Copyright 2007 TeX Users Group.",
        "% You may freely use, modify and/or distribute this file.",
        "pyphen",
        "0.19.0",
        "hyph_en_US.dic",
    ):
        assert needle in doc, f"the module docstring does not carry {needle!r}"


def test_the_word_rule_imports_only_the_standard_library_and_the_vendored_patterns(
    wb: ModuleType,
) -> None:
    tree = ast.parse(Path(wb.__file__).read_text(encoding="utf-8"))
    imported: set[str] = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            imported |= {alias.name for alias in node.names}
        elif isinstance(node, ast.ImportFrom) and node.module == "mangatl.typeset":
            imported |= {f"mangatl.typeset.{alias.name}" for alias in node.names}
        elif isinstance(node, ast.ImportFrom) and node.module:
            imported.add(node.module)
    foreign = {
        name
        for name in imported
        if name.split(".")[0] not in sys.stdlib_module_names
        and name not in ("__future__", "mangatl.typeset._hyph_en_us")
    }
    assert foreign == set()
    assert "mangatl.typeset._hyph_en_us" in imported


# =====================================================================================
# C-3: the Liang reader
# =====================================================================================

#: A miniature `hyph_*.dic`: every kind of line the reader must skip, a pattern
#: with a level before its first and after its last letter, and a key given twice
#: (the later wins). The first line is the encoding name, and would parse as the
#: key "UTF-" if it were read as a pattern.
MINI_DIC = (
    "UTF-8\n"
    "LEFTHYPHENMIN 2\n"
    "RIGHTHYPHENMIN 3\n"
    "COMPOUNDLEFTHYPHENMIN 2\n"
    "COMPOUNDRIGHTHYPHENMIN 3\n"
    "% a comment\n"
    "# another\n"
    "\n"
    ".a2ch4\n"
    "1ba\n"
    "ab1c\n"
    "1ba3\n"
)


def test_the_reader_parses_liang_patterns_and_skips_the_header_and_comments(
    wb: ModuleType,
) -> None:
    assert wb.parse_patterns(MINI_DIC) == {
        ".ach": (0, 0, 2, 0, 4),
        "ba": (1, 0, 3),
        "abc": (0, 0, 1, 0),
    }


def test_a_gap_is_a_point_only_where_its_highest_level_is_odd_and_inside_the_word(
    wb: ModuleType,
) -> None:
    patterns = {
        "ab": (0, 1, 0),  # odd before every b
        "aba": (0, 2, 0, 0),  # but even before the first b of "aba"
        ".a": (0, 1, 0),  # before the first letter: offset 0, never a point
        "b.": (0, 1, 0),  # after the last letter: offset len, never a point
    }
    assert wb.pattern_points("abab", patterns) == (3,)
    assert wb.pattern_points("ab", {"ab": (0, 1, 0)}) == (1,)
    assert wb.pattern_points("abab", {}) == ()


@pytest.mark.parametrize(
    ("letters", "points"),
    [
        ("unexpected", (2, 4, 8)),
        ("emergency", (1, 4, 7)),
        ("impossible", (2, 5, 7)),
        ("different", (1, 3, 6, 8)),
        ("operation", (2, 4, 5)),
        ("july", (2,)),
        ("moonlight", (4,)),
        ("strength", ()),
    ],
)
def test_the_shipped_patterns_give_the_points_measured_at_planning_unfiltered(
    wb: ModuleType, letters: str, points: tuple[int, ...]
) -> None:
    assert wb.pattern_points(letters) == points


def test_the_reader_agrees_with_pyphen_on_every_word_of_the_data_file(wb: ModuleType) -> None:
    # The control on the reader (C-6): pyphen 0.19.0's own answers with left=2,
    # right=3, written once in RED. Accumulated, asserted once.
    rows = POINTS_TSV.read_text(encoding="utf-8").splitlines()
    assert len(rows) >= 1000
    with_points = 0
    differ: list[tuple[str, tuple[int, ...], tuple[int, ...]]] = []
    for row in rows:
        word, _, spec = row.partition("\t")
        expected = tuple(int(p) for p in spec.split(",")) if spec else ()
        with_points += bool(expected)
        got = tuple(p for p in wb.pattern_points(word) if 2 <= p <= len(word) - 3)
        if got != expected:
            differ.append((word, expected, got))
    assert with_points >= 1000, "the data file is too thin to test the reader"
    assert differ == [], f"{len(differ)} of {len(rows)} words differ from pyphen: {differ[:10]}"


# =====================================================================================
# AC-3: where a word may break (`break_points`)
# =====================================================================================

#: The Design notes' worked-examples table, every row, as character offsets into
#: the word (C-3), with the forms it must never produce as offsets too: a break
#: at `i` sets `word[:i] + "-"` on one line and `word[i:]` on the next.
TABLE: list[tuple[str, tuple[int, ...], tuple[int, ...]]] = [
    ("Unexpected...", (2, 4), (7, 10)),  # never Unexpec-, never Unexpected / ...
    ("Emergency!!", (4,), (9, 5)),  # never Emergency / !!, never Emerg-
    ("EMERGENCY!!", (4,), ()),
    ("Ouuuccchhhh!!", (2, 3, 5, 6, 8), (4, 7, 9, 10, 1)),  # run edges, < 3 after, 1
    ("Noooo!", (2,), (3, 4)),
    ("Aaah!", (), (2,)),
    ("Operation7", (), (2, 4)),  # never Op-, Oper-
    ("Couldn't", (), (5,)),  # never Could-
    ("Doctor's", (), (3,)),  # never Doc-
    ("'Impossible'", (3, 6, 8), (1, 11)),  # never beside either quote
    ("Twenty-three", (), (4,)),  # never Twen-; its own hyphen is fit.py's
    ("Strength!", (), tuple(range(1, 9))),
    ("July...", (), tuple(range(1, 7))),
    ("different...", (3, 6), ()),
    ("I'm", (), (1, 2)),  # no break in I'm (the table's last row)
]


@pytest.mark.parametrize(("word", "points", "never"), TABLE, ids=[row[0] for row in TABLE])
def test_a_word_breaks_exactly_at_the_worked_examples_points(
    wb: ModuleType, word: str, points: tuple[int, ...], never: tuple[int, ...]
) -> None:
    assert not set(points) & set(never)  # fixture check: the row is coherent
    assert wb.break_points(word) == points


@pytest.mark.parametrize(
    ("word", "points"),
    [
        ("Mumble", (3,)),
        ("moonlight", (4,)),
        ("Aaaargh", (2, 3)),
        ('"Impossible!"', (3, 6, 8)),
        ("...unexpected", (5, 7)),
        ("caf" + chr(0xE9), ()),
        ("U.S.A.", ()),
        ("and/or", ()),
        ("3rd", ()),
        ("FBI", ()),
        ("NASA", ()),
        ("Through", ()),
        ("Doctor" + chr(0x2019) + "s", ()),  # the curly apostrophe is an apostrophe too
        ("moon", ()),
        ("Aaaa", ()),  # a run, but no gap leaves 2 before and 3 after
        ("!!!", ()),  # no letter at all
        ("", ()),
    ],
)
def test_break_points_of_the_contracts_further_words(
    wb: ModuleType, word: str, points: tuple[int, ...]
) -> None:
    assert wb.break_points(word) == points


@pytest.mark.parametrize(
    "word", ["un expected", "un" + chr(0xA0) + "expected"], ids=["space", "nbsp"]
)
def test_a_string_holding_a_space_is_not_one_word_and_gets_no_point(
    wb: ModuleType, word: str
) -> None:
    assert wb.break_points(word) == ()


def test_the_word_rule_constants_are_the_design_values(wb: ModuleType) -> None:
    assert wb.HYPHENATE is True
    assert wb.HYPHENATE_LANGUAGE == "en-US"
    assert (wb.HYPHENATE_MIN_BEFORE, wb.HYPHENATE_MIN_AFTER) == (
        PINNED_MIN_BEFORE,
        PINNED_MIN_AFTER,
    )
    assert wb.HYPHENATE_STRETCH_RUN == 3


def test_the_exceptions_table_ships_empty(wb: ModuleType) -> None:
    # PO-2: the first entry is a deliberate change, made beside this test.
    assert dict(wb.EXCEPTIONS) == {}


def test_an_exception_is_read_before_the_patterns_and_the_stretched_word_rule(
    wb: ModuleType,
) -> None:
    exceptions = {
        "emergency": "emerg-ency",
        "strength": "stren-gth",
        "ouuuccchhhh": "ouuuccchhhh",  # given without a hyphen: never broken
    }
    assert wb.break_points("Emergency!!", exceptions=exceptions) == (5,)
    assert wb.break_points("Strength!", exceptions=exceptions) == (5,)
    assert wb.break_points("Ouuuccchhhh!!", exceptions=exceptions) == ()
    # Not in the table: the patterns, as without it.
    assert wb.break_points("Unexpected...", exceptions=exceptions) == (2, 4)


def test_an_exception_still_keeps_two_letters_before_and_three_after(wb: ModuleType) -> None:
    exceptions = {"emergency": "e-mer-gen-c-y"}  # 1, 4, 7, 8: only 4 survives W-4
    assert wb.break_points("'Emergency'", exceptions=exceptions) == (5,)


# =====================================================================================
# W-1: the threshold - a broken block must be at least a tenth larger
# =====================================================================================

#: C-4's table, read out (do not derive): the smallest grid size above `u` and at
#: least 1.10 x `u`, or None.
MIN_BROKEN: dict[float, float | None] = {
    14: 16, 15: 17, 16: 18, 17: 19, 18: 20, 19: 21, 20: 22, 21: 24, 22: 25, 23: 26,
    24: 27, 25: 28, 26: 29, 27: 30, 28: 31, 29: 32, 30: 33, 31: 35, 32: 36, 33: 37,
    34: 38, 35: 39, 36: 40, 37: 41, 38: 42, 39: None, 40: None, 41: None, 42: None,
}  # fmt: skip


def test_the_smallest_size_a_broken_block_may_take_is_c4s_table() -> None:
    got = {u: fit.min_broken_size(float(u)) for u in MIN_BROKEN}
    assert got == MIN_BROKEN


def test_the_table_is_the_smallest_grid_size_at_least_a_tenth_larger() -> None:
    # Fixture check on the read-out table: it is what W-1 says, in exact
    # arithmetic (11 * u >= 10 * s avoids the float product altogether).
    for u, s in MIN_BROKEN.items():
        larger = [g for g in range(int(u) + 1, 43) if 10 * g >= 11 * u]
        assert s == (larger[0] if larger else None), u


# =====================================================================================
# The block: C-9's fixtures, read out
# =====================================================================================

#: (text, ellipse, unbroken size, unbroken overflowed, block size, block lines),
#: C-9 verbatim. A block equal to the unbroken one has `None` for its lines.
C9: list[tuple[str, tuple[int, int], float, bool, float, list[str] | None]] = [
    ("Unexpected...", (150, 300), 17, False, 27, ["Unex-", "pected..."]),
    ("Unexpected...", (500, 250), 42, False, 42, None),
    ("Unexpected...", (160, 80), 20, False, 20, None),
    ("Unexpected...", (160, 88), 20, False, 22, ["Unex-", "pected..."]),
    ("Unexpected...", (300, 160), 38, False, 38, None),
    ("Unexpected...", (140, 80), 17, False, 19, ["Unex-", "pected..."]),
    ("It was unexpected...", (300, 140), 31, False, 31, None),
    ("It was unexpected...", (280, 130), 29, False, 32, ["It was un-", "expected..."]),
    ("Ouuuccchhhh!!", (150, 300), 16, False, 35, ["Ouu-", "uccch-", "hhh!!"]),
    ("Emergency!!", (100, 240), 14, True, 21, ["Emer-", "gency!!"]),
    ("EMERGENCY!!", (100, 240), 14, True, 19, ["EMER-", "GENCY!!"]),
    ("'Impossible'", (100, 240), 14, True, 27, ["'Im-", "pos-", "sible'"]),
    ("Noooo!", (60, 200), 14, True, 21, ["No-", "ooo!"]),
    ("Mumble", (46, 104), 14, True, 14, None),
    ("Strength!", (60, 200), 14, True, 14, None),
    ("Operation7", (80, 240), 14, True, 14, None),
    ("Couldn't", (80, 240), 14, False, 14, None),
    ("Twenty-three", (100, 240), 17, False, 17, None),
    ("*Unexpected...*", (150, 300), 17, False, 26, ["Unex-", "pected..."]),
    ("**Unexpected...**", (150, 300), 16, False, 25, ["Unex-", "pected..."]),
]


@pytest.mark.parametrize(
    ("text", "size", "u_size", "u_over", "b_size", "b_lines"),
    C9,
    ids=[f"{t}-{w}x{h}" for t, (w, h), *_ in C9],
)
def test_each_c9_fixture_is_set_at_its_measured_size_broken_only_where_c9_says(
    faces: Faces,
    text: str,
    size: tuple[int, int],
    u_size: float,
    u_over: bool,
    b_size: float,
    b_lines: list[str] | None,
) -> None:
    polygon = ellipse(*size)
    before = unbroken(text, polygon, faces)
    assert (before.size_px, before.overflowed) == (u_size, u_over)  # the control first
    assert inserted(before) == []

    block = typeset(text, polygon, faces)

    if b_lines is None:
        assert block == before, "a word was broken where the unbroken block should stand"
        return
    assert (block.size_px, line_texts(block)) == (b_size, b_lines)
    assert block.overflowed is False
    # C-4: a block that replaced the unbroken one always holds an inserted
    # hyphen, and either ends an overflow or is at least a tenth larger (W-1).
    assert len(inserted(block)) >= 1
    assert u_over or block.size_px >= PINNED_MIN_GAIN * u_size
    # W-1: the largest size at which any broken block fits.
    if block.size_px < fit.MAX_SIZE_PX:
        larger = layout_at(text, polygon, faces, block.size_px + 1.0, word_breaks=True)
        assert larger is None, f"a broken block also fits at {block.size_px + 1} px"


# --- AC-1 and AC-2: the defect, and the height it uses --------------------------------


def test_a_long_word_in_a_tall_narrow_balloon_breaks_and_is_set_half_again_as_large(
    faces: Faces,
) -> None:
    polygon = ellipse(150, 300)
    before = unbroken("Unexpected...", polygon, faces)
    # Control: one line at 17 px. A fixture already on two lines shows nothing.
    assert (line_texts(before), before.size_px) == (["Unexpected..."], 17.0)

    block = typeset("Unexpected...", polygon, faces)

    assert block.overflowed is False
    assert line_texts(block) in (
        ["Un-", "expected..."],
        ["Unex-", "pected..."],
        ["Un-", "ex-", "pected..."],
    )
    for line in block.lines[:-1]:
        assert line.glyphs[-1].inserted, "a line but the last does not end in an inserted hyphen"
    assert not any(g.inserted for g in block.lines[-1].glyphs)
    assert block.size_px >= 26.0, f"set at {block.size_px} px; AC-1 needs 1.5 x 17"


def test_the_broken_block_uses_at_least_three_times_the_unbroken_height(faces: Faces) -> None:
    polygon = ellipse(150, 300)
    before = unbroken("Unexpected...", polygon, faces)
    assert height(before) == pytest.approx(18.36, abs=1e-9)  # control: 17 x 1.08

    block = typeset("Unexpected...", polygon, faces)

    assert height(block) >= 3 * height(before), f"{height(block):.2f} px of 55.08 needed"


def test_a_word_that_already_fits_at_the_cap_is_set_exactly_as_before(faces: Faces) -> None:
    # AC-2's control and AC-5 (a): U = 42, the cap; nothing is to be gained.
    polygon = ellipse(500, 250)
    before = unbroken("Unexpected...", polygon, faces)
    assert (line_texts(before), before.size_px) == (["Unexpected..."], 42.0)

    block = typeset("Unexpected...", polygon, faces)

    assert block == before
    assert inserted(block) == []


# --- AC-4: a stretched word -----------------------------------------------------------


def test_a_stretched_shout_breaks_only_inside_its_runs_and_is_set_twice_as_large(
    faces: Faces,
) -> None:
    polygon = ellipse(150, 300)
    before = unbroken("Ouuuccchhhh!!", polygon, faces)
    assert (line_texts(before), before.size_px) == (["Ouuuccchhhh!!"], 16.0)  # control

    block = typeset("Ouuuccchhhh!!", polygon, faces)

    assert block.overflowed is False
    offsets = break_offsets(block)
    assert 1 <= len(offsets) <= 2, line_texts(block)
    assert set(offsets) <= {2, 3, 5, 6, 8}, f"broken after {offsets} letters"
    assert not set(offsets) & {4, 7}
    assert block.size_px >= 32.0, f"set at {block.size_px} px; AC-4 needs twice 16"


# --- AC-5: no word is broken that need not be -----------------------------------------


def test_a_sentence_already_on_two_lines_is_not_broken(faces: Faces) -> None:
    # AC-5 (b): U = 31 on "It was" / "unexpected..."; 1.10 x 31 needs 35.
    polygon = ellipse(300, 140)
    before = unbroken("It was unexpected...", polygon, faces)
    assert (line_texts(before), before.size_px) == (["It was", "unexpected..."], 31.0)

    assert typeset("It was unexpected...", polygon, faces) == before


def test_a_break_that_gains_one_size_step_is_not_taken(faces: Faces) -> None:
    # AC-5 (c): U = 20; a broken block fits at 21 px and at no larger size, so the
    # unbroken block stands. The pair with (e): same text, same U, 8 px apart.
    polygon = ellipse(160, 80)
    before = unbroken("Unexpected...", polygon, faces)
    assert before.size_px == 20.0
    at_21 = layout_at("Unexpected...", polygon, faces, 21.0, word_breaks=True)
    assert at_21 is not None and len(inserted(at_21)) == 1  # control: it COULD break
    above = [
        s
        for s in range(22, 43)
        if layout_at("Unexpected...", polygon, faces, float(s), word_breaks=True)
    ]
    assert above == []

    assert typeset("Unexpected...", polygon, faces) == before


def test_a_break_short_of_a_tenth_larger_is_not_taken(faces: Faces) -> None:
    # AC-5 (d): U = 38; a broken block fits at 40 and at no larger size; 1.10 x 38
    # needs 42.
    polygon = ellipse(300, 160)
    before = unbroken("Unexpected...", polygon, faces)
    assert before.size_px == 38.0
    at_40 = layout_at("Unexpected...", polygon, faces, 40.0, word_breaks=True)
    assert at_40 is not None and len(inserted(at_40)) >= 1  # control: it COULD break
    for s in (41.0, 42.0):
        assert layout_at("Unexpected...", polygon, faces, s, word_breaks=True) is None

    assert typeset("Unexpected...", polygon, faces) == before


def test_a_break_that_gains_exactly_a_tenth_is_taken(faces: Faces) -> None:
    # AC-5 (e): U = 20; a broken block fits at 22 = 1.10 x 20 exactly.
    polygon = ellipse(160, 88)
    before = unbroken("Unexpected...", polygon, faces)
    assert before.size_px == 20.0  # the same U as (c)

    block = typeset("Unexpected...", polygon, faces)

    assert (line_texts(block), block.size_px) == (["Unex-", "pected..."], 22.0)


# --- AC-6: the stored English is untouched; the hyphen is a real glyph ---------------


@pytest.mark.parametrize(
    ("text", "face"), [("*Unexpected...*", "italic"), ("**Unexpected...**", "bold")]
)
def test_an_inserted_hyphen_is_a_hyphen_glyph_in_the_face_of_the_letter_before_it(
    faces: Faces, text: str, face: str
) -> None:
    polygon = ellipse(150, 300)
    area = expected_area(polygon)
    block = typeset(text, polygon, faces)

    (hyphen,) = inserted(block)
    line = next(line for line in block.lines if hyphen in line.glyphs)
    assert line.glyphs[-1] is hyphen, "the inserted hyphen is not at the end of its line"
    before = line.glyphs[-2]
    assert hyphen.char == "-"  # U+002D
    assert hyphen.font_path == FACE_FILES[face] == before.font_path
    assert hyphen.font_path.resolve() == (oracle.FONT_DIR / oracle.FILENAMES[face]).resolve()
    assert hyphen.size_px == block.size_px
    assert hyphen.advance == pytest.approx(oracle.advance_px("-", face, block.size_px), rel=1e-12)
    assert hyphen.x == pytest.approx(before.x + before.advance, abs=1e-6)
    assert hyphen.baseline_y == before.baseline_y
    ink = oracle.ink_px("-", face, block.size_px)
    assert ink is not None
    moved = (
        ink[0] + hyphen.x,
        ink[1] + hyphen.baseline_y,
        ink[2] + hyphen.x,
        ink[3] + hyphen.baseline_y,
    )
    assert hyphen.ink == pytest.approx(moved, abs=1e-6)
    for each in block.lines:
        assert each.advance == pytest.approx(sum(g.advance for g in each.glyphs), abs=1e-9)
    outside = [g.char for g in glyphs(block) if g.ink is not None and not area.covers(box(*g.ink))]
    assert outside == []
    assert [g.inserted for g in glyphs(block)].count(True) == 1
    assert block.text == "Unexpected..." == joined(block)


def test_a_hyphen_the_text_holds_is_never_marked_as_inserted(faces: Faces) -> None:
    polygon = ellipse(100, 240)
    before = unbroken("Twenty-three", polygon, faces)
    assert line_texts(before) == ["Twenty-", "three"]  # control: its own hyphen breaks

    block = typeset("Twenty-three", polygon, faces)

    assert line_texts(block) == ["Twenty-", "three"]
    assert inserted(block) == []
    assert block.text == "Twenty-three" == joined(block)
    assert block == before


@pytest.mark.parametrize(
    ("text", "size", "stored"),
    [
        ("  *Unexpected...*  ", (150, 300), "Unexpected..."),
        ("Emergency!!", (100, 240), "Emergency!!"),
        ("Ouuuccchhhh!!", (150, 300), "Ouuuccchhhh!!"),
        ("It was\t\n unexpected...", (280, 130), "It was unexpected..."),
        ("'Impossible'", (100, 240), "'Impossible'"),
        ("Mumble", (46, 104), "Mumble"),
        ("Strength!", (60, 200), "Strength!"),
        ("Twenty-three", (100, 240), "Twenty-three"),
    ],
)
def test_the_stored_text_is_the_input_normalised_whether_or_not_a_word_breaks(
    faces: Faces, text: str, size: tuple[int, int], stored: str
) -> None:
    polygon = ellipse(*size)
    block = typeset(text, polygon, faces)
    assert block.text == stored == unbroken(text, polygon, faces).text
    assert joined(block) == stored


# --- AC-7: a word wider than the balloon -----------------------------------------------


def test_a_word_wider_than_the_balloon_breaks_instead_of_overflowing(faces: Faces) -> None:
    polygon = ellipse(100, 240)
    before = unbroken("Emergency!!", polygon, faces)
    assert (before.overflowed, before.size_px) == (True, 14.0)  # control

    block = typeset("Emergency!!", polygon, faces)

    assert block.overflowed is False
    assert line_texts(block) == ["Emer-", "gency!!"]
    assert block.size_px == 21.0


def test_an_overflowing_word_breaks_even_where_the_broken_block_fits_only_below_16_px(
    faces: Faces,
) -> None:
    # R-4 (W-1): an overflowing unbroken block (U = 14) may be replaced at any size
    # down to the minimum, not only from min_broken_size(14) = 16 up. This one fits
    # broken at 15 px and at no larger size.
    polygon = ellipse(70, 291)
    before = unbroken("Understand?", polygon, faces)
    assert (before.overflowed, before.size_px) == (True, 14.0)  # control
    assert fit.min_broken_size(before.size_px) == 16.0  # fixture check: 15 is below it

    block = typeset("Understand?", polygon, faces)

    assert block.overflowed is False, "overflowed: the escape stopped at min_broken_size"
    assert (line_texts(block), block.size_px) == (["Under-", "stand?"], 15.0)


def test_an_overflowing_word_breaks_at_exactly_the_14_px_minimum(faces: Faces) -> None:
    # R-6 (W-1): the escape reaches the minimum itself, not one size above it. This
    # one fits broken at 14 px and at no larger size.
    polygon = ellipse(70, 90)
    before = unbroken("Understand?", polygon, faces)
    assert (before.overflowed, before.size_px) == (True, 14.0)  # control
    assert fit.MIN_SIZE_PX == 14.0  # fixture check: the block below is at the floor

    block = typeset("Understand?", polygon, faces)

    assert block.overflowed is False, "overflowed: the escape stopped above MIN_SIZE_PX"
    assert (line_texts(block), block.size_px) == (["Under-", "stand?"], 14.0)


@pytest.mark.parametrize(
    ("text", "size"), [("Mumble", (46, 104)), ("Strength!", (60, 200))], ids=["Mumble", "Strength"]
)
def test_a_word_that_fits_nowhere_overflows_on_one_line_unbroken(
    faces: Faces, text: str, size: tuple[int, int]
) -> None:
    # `Mumble` has a point (Mum-/ble) and still fits at no size; `Strength!` has none.
    polygon = ellipse(*size)
    before = unbroken(text, polygon, faces)
    assert (before.overflowed, line_texts(before)) == (True, [text])  # control

    block = typeset(text, polygon, faces)

    assert block == before
    assert inserted(block) == []


# --- the edges of the search --------------------------------------------------------


@pytest.mark.parametrize("text", ["", "  \t "])
def test_empty_text_with_word_breaks_sets_no_lines_at_the_maximum_size(
    faces: Faces, text: str
) -> None:
    block = typeset(text, ellipse(150, 300), faces, word_breaks=True)
    assert block == TypesetBlock(lines=(), size_px=fit.MAX_SIZE_PX, overflowed=False, text="")


def test_a_no_break_space_ends_a_word_so_each_word_breaks_at_its_own_point(
    faces: Faces,
) -> None:
    # R-5 (C-5): U+00A0 is never a line break, but it does end a word, so the two
    # words either side of it each take their own break point.
    nbsp = chr(0x00A0)
    text = f"Unexpected{nbsp}unexpected"
    polygon = ellipse(150, 300)
    before = unbroken(text, polygon, faces)
    assert (before.overflowed, line_texts(before)) == (True, [text])  # control

    block = typeset(text, polygon, faces)

    assert block.overflowed is False, "overflowed: the no-break space did not end a word"
    assert (line_texts(block), block.size_px) == (
        ["Unex-", f"pected{nbsp}un-", "expected"],
        21.0,
    )
    assert break_offsets(block) == [4, 13]
    assert block.text == text


def test_a_balloon_with_an_empty_fitting_area_overflows_unbroken(faces: Faces) -> None:
    thin = [(0, 0), (4, 0), (100, 96), (100, 100), (96, 100), (0, 4), (0, 0)]
    assert expected_area(thin).is_empty  # fixture check
    assert layout_at("Unexpected...", thin, faces, fit.MIN_SIZE_PX, word_breaks=True) is None

    block = typeset("Unexpected...", thin, faces, word_breaks=True)

    assert block == unbroken("Unexpected...", thin, faces)
    assert block.overflowed and inserted(block) == []


def test_word_breaks_false_is_the_unbroken_block_even_where_a_break_would_fit(
    faces: Faces,
) -> None:
    polygon = ellipse(150, 300)
    block = typeset("Unexpected...", polygon, faces, word_breaks=False)
    assert line_texts(block) == ["Unexpected..."]
    assert inserted(block) == []
    assert layout_at("Unexpected...", polygon, faces, 27.0) is None  # no keyword: unbroken
    assert layout_at("Unexpected...", polygon, faces, 27.0, word_breaks=True) is not None
