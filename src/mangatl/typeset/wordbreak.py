"""Where an English word may break: `typeset-font.md` §7.1, W-2 to W-4 (MT-187 C-3).

`break_points` lists the offsets inside one word at which the typesetter may end
a line and draw a hyphen. Which of them it uses, and whether it breaks a word at
all, is `fit.py`'s (W-1, W-5, W-7). The dictionary points come from the en-US
Liang patterns vendored in `_hyph_en_us` and read here the way pyphen 0.19.0
reads them; pyphen itself is not used.

Every number is a design token; `tests/core/test_typeset_fit.py` pins each
against `mangatl.ui.tokens_gen.TOKENS`, which this package may not import.
"""

from __future__ import annotations

import functools
from collections.abc import Mapping

from mangatl.typeset._hyph_en_us import HYPH_EN_US

HYPHENATE: bool = True  # == TOKENS["typeset.hyphenate"] ("true")
HYPHENATE_LANGUAGE: str = "en-US"  # == TOKENS["typeset.hyphenate-language"]
HYPHENATE_MIN_BEFORE: int = 2  # == TOKENS["typeset.hyphenate-min-before"]
HYPHENATE_MIN_AFTER: int = 3  # == TOKENS["typeset.hyphenate-min-after"]
HYPHENATE_STRETCH_RUN: int = 3  # == TOKENS["typeset.hyphenate-stretch-run"]

#: PO-2: lower-case letter run -> the same letters with U+002D at each allowed
#: point; an entry with no hyphen is never broken. Read before the stretched-word
#: rule and the patterns. Ships empty; a test pins it so.
EXCEPTIONS: Mapping[str, str] = {}

_SKIPPED_PREFIXES = (
    "%",
    "#",
    "LEFTHYPHENMIN",
    "RIGHTHYPHENMIN",
    "COMPOUNDLEFTHYPHENMIN",
    "COMPOUNDRIGHTHYPHENMIN",
)
_DIGITS = "0123456789"
_ASCII_LETTERS = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
_SPACES = (" ", chr(0x00A0))


def parse_patterns(text: str) -> dict[str, tuple[int, ...]]:
    """Liang patterns of a ``hyph_*.dic`` text: key -> one level per gap.

    The first line (the encoding name), blank lines, comments and the
    ``*HYPHENMIN`` header lines are skipped. ``.a2ch4`` is key ``.ach`` with
    levels ``(0, 0, 2, 0, 4)``; a later line with the same key replaces an
    earlier one.
    """
    patterns: dict[str, tuple[int, ...]] = {}
    for raw in text.splitlines()[1:]:
        line = raw.strip()
        if not line or line.startswith(_SKIPPED_PREFIXES):
            continue
        key: list[str] = []
        levels = [0]
        for c in line:
            if c in _DIGITS:
                levels[-1] = int(c)
            else:
                key.append(c)
                levels.append(0)
        patterns["".join(key)] = tuple(levels)
    return patterns


@functools.cache
def _shipped() -> tuple[dict[str, tuple[int, ...]], int]:
    patterns = parse_patterns(HYPH_EN_US)
    return patterns, max(map(len, patterns))


def pattern_points(
    letters: str, patterns: Mapping[str, tuple[int, ...]] | None = None
) -> tuple[int, ...]:
    """Every offset ``1 <= i < len(letters)`` whose gap has an odd highest level.

    ``letters`` is lower-case a-z; patterns are matched against
    ``"." + letters + "."``. Unfiltered: W-4's limits are `break_points`'s.
    ``None`` means the shipped en-US set.
    """
    if patterns is None:
        patterns, longest = _shipped()
    else:
        longest = max(map(len, patterns), default=0)
    dotted = f".{letters}."
    levels = [0] * (len(dotted) + 1)
    for i in range(len(dotted) - 1):
        for j in range(i + 1, min(i + longest, len(dotted)) + 1):
            found = patterns.get(dotted[i:j])
            if found is not None:
                for k, level in enumerate(found):
                    levels[i + k] = max(levels[i + k], level)
    # The gap before letters[m] is the gap before dotted[m + 1].
    return tuple(m for m in range(1, len(letters)) if levels[m + 1] % 2)


def _runs(low: str) -> list[tuple[int, int]]:
    """(start, end) of each run of one repeated letter."""
    runs: list[tuple[int, int]] = []
    start = 0
    for end in range(1, len(low) + 1):
        if end == len(low) or low[end] != low[start]:
            runs.append((start, end))
            start = end
    return runs


def _is_stretched(low: str) -> bool:
    """W-3: `HYPHENATE_STRETCH_RUN` or more of one letter in a row."""
    return any(end - start >= HYPHENATE_STRETCH_RUN for start, end in _runs(low))


def _stretch_points(low: str) -> list[int]:
    """Every gap strictly inside a run of `HYPHENATE_STRETCH_RUN`+ of one letter."""
    return [
        p
        for start, end in _runs(low)
        if end - start >= HYPHENATE_STRETCH_RUN
        for p in range(start + 1, end)
    ]


def break_points(word: str, *, exceptions: Mapping[str, str] | None = None) -> tuple[int, ...]:
    """W-2 to W-4: the offsets into ``word`` at which it may break, ascending.

    ``i`` means a break between ``word[i - 1]`` and ``word[i]``. A word with no
    such point, or that is not of the shape marks, A-Z/a-z letters, marks,
    gives ``()``; so does a string holding a space (it is not one word).
    """
    if any(space in word for space in _SPACES):
        return ()
    lead = 0
    while lead < len(word) and not word[lead].isalnum():
        lead += 1
    tail = len(word)
    while tail > lead and not word[tail - 1].isalnum():
        tail -= 1
    core = word[lead:tail]
    if not core or not _ASCII_LETTERS.issuperset(core):
        return ()
    low = core.lower()
    table = EXCEPTIONS if exceptions is None else exceptions
    entry = table.get(low)
    points: list[int] | tuple[int, ...]
    if entry is not None:
        points = []
        count = 0
        for c in entry:
            if c == "-":
                points.append(count)
            else:
                count += 1
    elif _is_stretched(low):
        points = _stretch_points(low)
    else:
        points = pattern_points(low)
    last = len(core) - HYPHENATE_MIN_AFTER
    return tuple(lead + p for p in points if HYPHENATE_MIN_BEFORE <= p <= last)
