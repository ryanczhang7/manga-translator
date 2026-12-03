"""`mangatl.store.intake.read_chapter`: turning a folder into a `Chapter`.

Covers AC-1 (order, at the filesystem boundary), AC-2 (suffix filtering, exact
membership, no descent into subdirectories), AC-3 (`NoPagesFound`), AC-4 (the
`Page` fields, from real bytes), AC-5 (`UnreadablePage`, both PO-3 fixtures)
and AC-6 (the input folder is never written to). MT-057 C-1 adds
`UnreadablePage.filename`, asserted beside AC-5's message tests. AC-7 is a `domain` test and
lives in `test_page.py` (`## Contract` PO-4). MT-169 adds two tests at the
end that pin `sha256` over the whole file, on files where a prefix differs.

Every fixture byte string used here is a plain `bytes` value from `conftest.py`
or written inline. When this file was written nothing here imported `PIL` --
Pillow was not a dependency during that RED (`## Contract` PO-1). MT-176 adds
the one import, for `Image.DecompressionBombError` as the refusal's cause; the
fixtures it decodes are still built from bytes.
"""

from __future__ import annotations

import hashlib
import random
import struct
import zlib
from collections.abc import Callable
from pathlib import Path

import pytest
from PIL import Image

from mangatl.store.intake import PAGE_SUFFIXES, NoPagesFound, UnreadablePage, read_chapter


def _snapshot(root: Path) -> dict[str, str | None]:
    """relative path -> sha256 of file contents, or None for a directory.

    Directories are included (not just files) so that AC-6 also catches a
    directory being created or removed under the input folder, not only a file
    being edited.
    """
    return {
        str(entry.relative_to(root)): (
            hashlib.sha256(entry.read_bytes()).hexdigest() if entry.is_file() else None
        )
        for entry in sorted(root.rglob("*"))
    }


# -- AC-1: filename order, not lexicographic order -----------------------------


def test_pages_are_ordered_p1_p2_p10_not_lexicographically(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    (tmp_path / "p2.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p10.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))

    chapter = read_chapter(tmp_path)

    assert [page.filename for page in chapter.pages] == ["p1.png", "p2.png", "p10.png"]


# -- AC-2: exact membership, case-insensitive suffix, no subdirectory descent --


def test_only_recognised_suffixes_become_pages_and_nothing_else_does(
    tmp_path: Path, png_bytes: Callable[..., bytes], jpeg_7x3_bytes: bytes
) -> None:
    (tmp_path / "a.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "b.JPG").write_bytes(jpeg_7x3_bytes)
    (tmp_path / "c.jpeg").write_bytes(jpeg_7x3_bytes)
    (tmp_path / "notes.txt").write_bytes(b"not an image")
    (tmp_path / "thumbs.db").write_bytes(b"\x00\x01\x02")
    subdir = tmp_path / "sub"
    subdir.mkdir()
    # An image with a recognised suffix, but inside a subdirectory: "a
    # subdirectory is not descended into" (`## Contract`) means this must NOT
    # become a page, even though its bytes and suffix are otherwise fine.
    (subdir / "d.png").write_bytes(png_bytes(7, 3))

    chapter = read_chapter(tmp_path)

    # The full list, not just membership: "nothing else is" is half of AC-2.
    assert [page.filename for page in chapter.pages] == ["a.png", "b.JPG", "c.jpeg"]


def test_a_subdirectory_named_like_a_page_is_not_a_page(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    """MT-164 AC-1: only a FILE with a page suffix is a page.

    The test above has a subdirectory too, but `sub` has no suffix, so the
    suffix check excludes it and `is_file()` is never exercised. A directory
    called `extra.png` passes the suffix check, and only `is_file()` keeps it
    out (audit EPIC-02-2026-11-25, mutant S1).
    """
    (tmp_path / "a.png").write_bytes(png_bytes(7, 3))
    extra = tmp_path / "extra.png"
    extra.mkdir()
    # A valid image of a different size inside it, so a read that descended
    # into the directory, or took its image in place of a.png, is not 7x3.
    (extra / "inner.png").write_bytes(png_bytes(13, 29))

    # Non-vacuity: the directory really is one the suffix check alone admits.
    assert extra.is_dir()
    assert extra.suffix.lower() in PAGE_SUFFIXES

    chapter = read_chapter(tmp_path)

    assert [page.filename for page in chapter.pages] == ["a.png"]
    assert (chapter.pages[0].width, chapter.pages[0].height) == (7, 3)


# -- AC-3: an empty folder is a named error, not an empty chapter --------------


def test_a_folder_with_no_files_at_all_raises_nopagesfound_naming_the_folder(
    tmp_path: Path,
) -> None:
    with pytest.raises(NoPagesFound) as excinfo:
        read_chapter(tmp_path)

    message = str(excinfo.value)
    assert str(tmp_path) in message
    assert "no pages" in message.lower()


def test_a_folder_with_only_non_image_content_raises_nopagesfound(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    (tmp_path / "notes.txt").write_bytes(b"just notes")
    subdir = tmp_path / "sub"
    subdir.mkdir()
    # A real image, but inside a subdirectory -- still zero pages at this level.
    (subdir / "hidden.png").write_bytes(png_bytes(7, 3))

    with pytest.raises(NoPagesFound) as excinfo:
        read_chapter(tmp_path)

    assert str(tmp_path) in str(excinfo.value)


# -- AC-4: ordinal, basename, width/height (not transposed), sha256 -----------


def test_each_page_carries_its_ordinal_basename_dimensions_and_sha256(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    # Distinct, NON-SQUARE sizes: a transposed (height, width) must fail this,
    # not pass it. `## Contract` PO-2.
    first_bytes = png_bytes(7, 3)
    second_bytes = png_bytes(13, 29)
    (tmp_path / "p1.png").write_bytes(first_bytes)
    (tmp_path / "p2.png").write_bytes(second_bytes)

    chapter = read_chapter(tmp_path)
    first, second = chapter.pages

    assert first.ordinal == 0
    assert second.ordinal == 1

    # Basename only, never a path: tmp_path itself is a deep, multi-segment
    # absolute path (pytest always builds one), so this also pins that a page
    # filename never carries any part of it.
    assert first.filename == "p1.png"
    assert second.filename == "p2.png"

    assert (first.width, first.height) == (7, 3)
    assert (second.width, second.height) == (13, 29)

    # sha256 over the RAW BYTES of the file, not decoded pixels -- computed
    # here with hashlib over the exact bytes written above.
    assert first.sha256 == hashlib.sha256(first_bytes).hexdigest()
    assert second.sha256 == hashlib.sha256(second_bytes).hexdigest()
    for page in (first, second):
        assert len(page.sha256) == 64
        assert page.sha256 == page.sha256.lower()


def test_the_jpeg_fixture_bytes_match_their_pinned_sha256(
    jpeg_7x3_bytes: bytes, jpeg_7x3_sha256: str
) -> None:
    # A self-check of the fixture recipe itself (`## Contract` PO-2(b)), not of
    # read_chapter: if this ever fails, the base64 constant was mistyped, not
    # the implementation.
    assert len(jpeg_7x3_bytes) == 286
    assert hashlib.sha256(jpeg_7x3_bytes).hexdigest() == jpeg_7x3_sha256


# -- AC-5: two fixtures, per PO-3 ----------------------------------------------


def test_a_file_that_is_not_an_image_at_all_is_reported_as_unreadable(
    tmp_path: Path, png_bytes: Callable[..., bytes], garbage_bytes: bytes
) -> None:
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p2.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p3.png").write_bytes(garbage_bytes)

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert "p3.png" in str(excinfo.value)


def test_a_file_with_a_valid_header_and_a_corrupt_body_is_also_reported_as_unreadable(
    tmp_path: Path, png_bytes: Callable[..., bytes], corrupt_png_13x29_bytes: bytes
) -> None:
    # PO-3's second, load-bearing fixture: `Image.open()` accepts this header,
    # only `img.load()` rejects it. A reader built on `open()` alone (or
    # `open()` + `verify()`) would accept this file and pass a test that used
    # only the garbage fixture above -- this is the case that makes AC-5 mean
    # something (`## Contract` PO-1, PO-3; DV-1/DV-2, owned by GATES).
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p2.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p4.png").write_bytes(corrupt_png_13x29_bytes)

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert "p4.png" in str(excinfo.value)


@pytest.mark.parametrize(
    ("corrupt_name", "corrupt_fixture"),
    [
        pytest.param("p3.png", "garbage_bytes", id="rejected-at-open"),
        pytest.param("p4.png", "corrupt_png_13x29_bytes", id="rejected-only-at-load"),
    ],
)
def test_the_raise_names_the_specific_corrupt_file_not_the_first_file_in_the_folder(
    tmp_path: Path,
    png_bytes: Callable[..., bytes],
    corrupt_name: str,
    corrupt_fixture: str,
    request: pytest.FixtureRequest,
) -> None:
    # p1 sorts before the corrupt file under natural_key either way; if
    # read_chapter reported "the first file it tried" rather than the file
    # that actually failed, this would name p1.png instead.
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / corrupt_name).write_bytes(request.getfixturevalue(corrupt_fixture))

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert corrupt_name in str(excinfo.value)
    assert "p1.png" not in str(excinfo.value)
    # MT-057 C-1: the name is an attribute, so the UI never parses the message.
    assert excinfo.value.filename == corrupt_name


def test_with_two_corrupt_files_the_raise_carries_the_first_in_reading_order_as_its_filename(
    tmp_path: Path, png_bytes: Callable[..., bytes], garbage_bytes: bytes
) -> None:
    """MT-057 C-1: `UnreadablePage.filename` is the base name of the first
    undecodable file in `order_filenames` order - `p2.png`, where both lexical
    and NTFS listing order (`p1, p10, p2, p3`) would reach `p10.png` first."""
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p2.png").write_bytes(garbage_bytes)
    (tmp_path / "p3.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p10.png").write_bytes(garbage_bytes)

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert excinfo.value.filename == "p2.png"
    assert str(excinfo.value).startswith("cannot decode page p2.png: "), str(excinfo.value)


def test_the_raise_names_the_underlying_decode_failure_not_only_the_filename(
    tmp_path: Path, garbage_bytes: bytes
) -> None:
    # PO-3: the message must name "that filename and the underlying decode
    # failure". Pinned as exception chaining (`raise ... from decode_error`)
    # rather than a specific wording of Pillow's own message, since PO-1
    # explicitly leaves the exact call open ("if RED or GREEN finds a cheaper
    # call that also rejects the fixture, say so").
    (tmp_path / "p1.png").write_bytes(garbage_bytes)

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert excinfo.value.__cause__ is not None


# MT-174: the refusal's text is fixed words after the filename, never Pillow's
# own message (which, for a buffer decoded from memory, ends in an object repr
# with a memory address). Whole-string equality is the needle (C-4): an `in`,
# a `startswith` or a `"0x" not in` check passes on the corrupt-body case today.
@pytest.mark.parametrize(
    ("corrupt_name", "corrupt_fixture"),
    [
        pytest.param("p3.png", "garbage_bytes", id="rejected-at-open"),
        pytest.param("p4.png", "corrupt_png_13x29_bytes", id="rejected-only-at-load"),
    ],
)
def test_an_undecodable_scan_is_refused_with_exactly_the_filename_and_fixed_words(
    tmp_path: Path,
    png_bytes: Callable[..., bytes],
    corrupt_name: str,
    corrupt_fixture: str,
    request: pytest.FixtureRequest,
) -> None:
    """MT-174 AC-1 (`rejected-at-open`) and AC-2 (`rejected-only-at-load`)."""
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / corrupt_name).write_bytes(request.getfixturevalue(corrupt_fixture))

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert str(excinfo.value) == f"cannot decode page {corrupt_name}: not a readable image"


@pytest.mark.parametrize(
    ("corrupt_name", "corrupt_fixture"),
    [
        pytest.param("p3.png", "garbage_bytes", id="rejected-at-open"),
        pytest.param("p4.png", "corrupt_png_13x29_bytes", id="rejected-only-at-load"),
    ],
)
def test_an_undecodable_scan_refusal_keeps_the_filename_and_the_decode_failure_as_its_cause(
    tmp_path: Path,
    png_bytes: Callable[..., bytes],
    corrupt_name: str,
    corrupt_fixture: str,
    request: pytest.FixtureRequest,
) -> None:
    """MT-174 AC-3: the detail no longer shown is not lost. A separate function
    from the exact-message test (C-3) so these assertions execute in RED."""
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / corrupt_name).write_bytes(request.getfixturevalue(corrupt_fixture))

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert excinfo.value.filename == corrupt_name
    assert isinstance(excinfo.value.__cause__, OSError), repr(excinfo.value.__cause__)


# -- MT-175: a scan that lists but does not READ -------------------------------
#
# The seam is `pathlib.Path.read_bytes` (MT-175 C-4): it fails the read of one
# named file, leaves the listing working, and behaves the same on every OS. The
# patch is live around the `read_chapter` call only, because `_snapshot` reads
# files with `read_bytes` itself. The injected errors are the two shapes the
# PLANNED pass measured with real locks on Windows (`## Context`), and nothing
# else: a byte-range lock carries no filename; a sharing violation carries the
# full path, which is the shape that catches a line built from `str(error)`.


def _fail_the_read_of(patch: pytest.MonkeyPatch, target: Path, error: OSError) -> None:
    """Make `target.read_bytes()` raise `error`; every other path reads as usual."""
    original = Path.read_bytes

    def read_bytes(self: Path) -> bytes:
        if self == target:
            raise error
        return original(self)

    patch.setattr(Path, "read_bytes", read_bytes)


@pytest.mark.parametrize(
    "make_error",
    [
        pytest.param(lambda path: PermissionError(13, "Permission denied"), id="byte-range-lock"),
        pytest.param(
            lambda path: PermissionError(13, "Permission denied", str(path)),
            id="sharing-violation",
        ),
    ],
)
def test_a_scan_whose_read_fails_is_refused_naming_it_with_the_systems_reason(
    tmp_path: Path,
    png_bytes: Callable[..., bytes],
    monkeypatch: pytest.MonkeyPatch,
    make_error: Callable[[Path], OSError],
) -> None:
    """MT-175 AC-1 at intake: `cannot read page <filename>: <strerror>`, with no
    error number, no path and no class name in it."""
    for name in ("p1.png", "p2.png", "p3.png"):
        (tmp_path / name).write_bytes(png_bytes(7, 3))
    injected = make_error(tmp_path / "p2.png")

    with monkeypatch.context() as patch:
        _fail_the_read_of(patch, tmp_path / "p2.png", injected)
        with pytest.raises(UnreadablePage) as excinfo:
            read_chapter(tmp_path)

    assert str(excinfo.value) == "cannot read page p2.png: Permission denied"
    assert excinfo.value.filename == "p2.png"
    assert excinfo.value.__cause__ is injected, repr(excinfo.value.__cause__)


def test_a_read_failure_with_no_system_reason_falls_back_to_the_errors_own_text(
    tmp_path: Path, png_bytes: Callable[..., bytes], monkeypatch: pytest.MonkeyPatch
) -> None:
    """MT-175 C-1: `strerror` when the error has one, else `str(error)`."""
    for name in ("p1.png", "p2.png", "p3.png"):
        (tmp_path / name).write_bytes(png_bytes(7, 3))
    injected = OSError("the disk said no")
    # Premise: this error really has no system reason, so the fallback is reached.
    assert injected.strerror is None

    with monkeypatch.context() as patch:
        _fail_the_read_of(patch, tmp_path / "p2.png", injected)
        with pytest.raises(UnreadablePage) as excinfo:
            read_chapter(tmp_path)

    assert str(excinfo.value) == "cannot read page p2.png: the disk said no"
    assert excinfo.value.filename == "p2.png"
    assert excinfo.value.__cause__ is injected, repr(excinfo.value.__cause__)


def test_removing_the_corrupt_file_lets_the_remaining_pages_still_load(
    tmp_path: Path, png_bytes: Callable[..., bytes], garbage_bytes: bytes
) -> None:
    first_bytes = png_bytes(7, 3)
    second_bytes = png_bytes(13, 29)
    (tmp_path / "p1.png").write_bytes(first_bytes)
    (tmp_path / "p2.png").write_bytes(second_bytes)
    (tmp_path / "p3.png").write_bytes(garbage_bytes)

    with pytest.raises(UnreadablePage):
        read_chapter(tmp_path)

    (tmp_path / "p3.png").unlink()
    chapter = read_chapter(tmp_path)

    assert [page.filename for page in chapter.pages] == ["p1.png", "p2.png"]
    assert chapter.pages[0].sha256 == hashlib.sha256(first_bytes).hexdigest()
    assert chapter.pages[1].sha256 == hashlib.sha256(second_bytes).hexdigest()


# -- AC-6: the input folder is never written to --------------------------------


def test_reading_a_chapter_never_creates_modifies_or_deletes_anything_in_the_input_folder(
    tmp_path: Path, png_bytes: Callable[..., bytes]
) -> None:
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p2.png").write_bytes(png_bytes(13, 29))

    before = _snapshot(tmp_path)
    # The non-emptiness this AC depends on: a hash comparison over an empty or
    # mis-rooted file list would be satisfied vacuously.
    assert sum(1 for value in before.values() if value is not None) == 2

    read_chapter(tmp_path)

    after = _snapshot(tmp_path)
    assert after == before


def test_a_chapter_read_that_raises_still_leaves_the_input_folder_untouched(
    tmp_path: Path, png_bytes: Callable[..., bytes], garbage_bytes: bytes
) -> None:
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / "p2.png").write_bytes(garbage_bytes)

    before = _snapshot(tmp_path)
    assert sum(1 for value in before.values() if value is not None) == 2

    with pytest.raises(UnreadablePage):
        read_chapter(tmp_path)

    after = _snapshot(tmp_path)
    assert after == before


# -- MT-169: the hash covers the whole file, not a prefix of it ----------------
#
# Every other fixture in this file is a few hundred bytes, so a hash of the
# first 1024 bytes equals the full hash on all of them (audit
# EPIC-02-2026-11-30, mutant I06). These two use files large enough that a
# prefix and the whole file differ. Premises are asserted before `read_chapter`
# and the hash assertion comes last, so a prefix mutant fails on the hash and
# cannot be mistaken for a broken fixture (MT-169 `## Contract` C-2).


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    return (
        struct.pack(">I", len(data))
        + tag
        + data
        + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    )


def _png_from_pixels(width: int, height: int, pixels: bytes, extra_chunks: bytes = b"") -> bytes:
    """An 8-bit RGB PNG carrying exactly `pixels` (width * height * 3 bytes).

    Shaped like `conftest._png_bytes`, but takes the pixel bytes so it can
    carry noise, and places `extra_chunks` between `IHDR` and `IDAT`
    (MT-169 `## Contract` C-3). Standard library only.
    """
    assert len(pixels) == width * height * 3
    row_bytes = width * 3
    raw = b"".join(
        b"\x00" + pixels[row * row_bytes : (row + 1) * row_bytes] for row in range(height)
    )
    return (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + extra_chunks
        + _png_chunk(b"IDAT", zlib.compress(raw, 9))
        + _png_chunk(b"IEND", b"")
    )


def test_a_scan_over_one_mebibyte_is_hashed_over_all_of_its_bytes(tmp_path: Path) -> None:
    """MT-169 AC-1: `sha256` is the hash of the file's complete bytes."""
    width, height = 640, 906
    noise = random.Random(169).randbytes(width * height * 3)
    data = _png_from_pixels(width, height, noise)
    # Premise: noise does not compress, so the file is over 1 MiB and any
    # prefix hash short of the whole file differs from the full one.
    assert len(data) > 1_048_576, len(data)
    (tmp_path / "p1.png").write_bytes(data)

    chapter = read_chapter(tmp_path)
    (page,) = chapter.pages

    assert (page.width, page.height) == (width, height)
    assert page.sha256 == hashlib.sha256(data).hexdigest()


def test_two_scans_sharing_their_first_64_kib_get_different_hashes(tmp_path: Path) -> None:
    """MT-169 AC-2: a scan replaced by one sharing a long prefix gets a new hash."""
    shared_text = _png_chunk(b"tEXt", b"Comment\x00" + b"x" * 70_000)
    first = _png_from_pixels(7, 3, bytes((10, 20, 30)) * 21, shared_text)
    second = _png_from_pixels(7, 3, bytes((200, 100, 50)) * 21, shared_text)
    # Premise: identical for the first 64 KiB, different after it. Without
    # this, fixtures that differed early would pass under every prefix mutant.
    assert first[:65536] == second[:65536]
    assert first != second
    (tmp_path / "p1.png").write_bytes(first)
    (tmp_path / "p2.png").write_bytes(second)

    chapter = read_chapter(tmp_path)
    page_one, page_two = chapter.pages

    assert [page.filename for page in chapter.pages] == ["p1.png", "p2.png"]
    assert page_one.sha256 != page_two.sha256


# -- MT-176: a scan whose header declares more pixels than Pillow will decode ---
#
# Pillow raises `DecompressionBombError` from `Image.open` above 178,956,970
# pixels, after any format's header is parsed. It derives from `Exception`, not
# `OSError`, so the decode handler does not take it today. Both files declare
# 20000x20000 (400,000,000 pixels) and carry nothing to decode. The `jpg` case
# is what makes "any format" a tested claim rather than a reading of Pillow's
# source (MT-176 C-3).


def _png_declared_too_large() -> bytes:
    """45 bytes: signature, an `IHDR` declaring 20000x20000 8-bit RGB, an `IEND`.

    The `IEND` is load-bearing: without it (33 bytes) Pillow raises
    `UnidentifiedImageError`, an `OSError`, and the file is refused today by
    the not-a-readable-image line, so the test would pass before the fix."""
    data = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", struct.pack(">IIBBBBB", 20000, 20000, 8, 2, 0, 0, 0))
        + _png_chunk(b"IEND", b"")
    )
    assert len(data) == 45, len(data)
    return data


def _jpeg_declared_too_large(jpeg: bytes) -> bytes:
    """`jpeg` with its one baseline frame header (`FF C0`) declaring 20000x20000.

    The frame header is marker (2), length (2), precision (1), height (2),
    width (2): the four bytes from offset +5 are the height and the width."""
    assert jpeg.count(b"\xff\xc0") == 1
    sof = jpeg.index(b"\xff\xc0")
    return jpeg[: sof + 5] + (20000).to_bytes(2, "big") * 2 + jpeg[sof + 9 :]


@pytest.mark.parametrize(
    "name",
    [pytest.param("p2.png", id="png"), pytest.param("p2.jpg", id="jpg")],
)
def test_a_scan_declared_too_large_to_decode_is_refused_naming_it(
    tmp_path: Path, png_bytes: Callable[..., bytes], jpeg_7x3_bytes: bytes, name: str
) -> None:
    """MT-176 AC-1 at intake: `cannot decode page <filename>: image too large`,
    fixed words with none of Pillow's text, Pillow's error kept as the cause."""
    too_large = (
        _png_declared_too_large()
        if name.endswith(".png")
        else _jpeg_declared_too_large(jpeg_7x3_bytes)
    )
    # Two scans that decode, one sorting before the refused one and one after.
    (tmp_path / "p1.png").write_bytes(png_bytes(7, 3))
    (tmp_path / name).write_bytes(too_large)
    (tmp_path / "p3.png").write_bytes(png_bytes(7, 3))

    with pytest.raises(UnreadablePage) as excinfo:
        read_chapter(tmp_path)

    assert str(excinfo.value) == f"cannot decode page {name}: image too large"
    assert excinfo.value.filename == name
    assert isinstance(excinfo.value.__cause__, Image.DecompressionBombError), repr(
        excinfo.value.__cause__
    )
