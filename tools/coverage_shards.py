"""One instrumented pytest run per test directory, and the coverage verdicts read from them.

MT-184. Run from the repository root by the three coverage gates in
`.claude/harness/project.conf`:

    python tools/coverage_shards.py shard <core|ui>
    python tools/coverage_shards.py verdict core --include <globs> --cov-fail-under <n>
    python tools/coverage_shards.py verdict combined --cov-fail-under <n>

`shard` runs the tests. It leaves a data file and a stamp in `.coverage-shards/`;
the stamp says which tree the data was made on, how many tests passed and what
the data file's bytes were. `verdict` runs no test: it refuses a shard whose
stamp does not match the tree and the data file as they are now, and then
`coverage report` decides. Totals are never compared here, so a verdict follows
the rule `pytest --cov-fail-under` follows.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections.abc import Callable
from dataclasses import asdict, dataclass
from functools import wraps
from pathlib import Path

SHARDS = {"core": "tests/core", "ui": "tests/ui"}
COV_SOURCE = "src/mangatl"
GATE_FOR = {"core": "coverage-core", "ui": "coverage-ui"}

_DIRECTORY = ".coverage-shards"
# The orchestrator and gates.sh write story files while a gate run is in flight,
# and no test reads this directory. Everything else, docs/wiki/ included, counts.
_NOT_JUDGED = "docs/backlog"

_ANSI = re.compile(r"\x1b\[[0-9;]*m")
_SUMMARY = re.compile(r"^=*\s*(?:\d+ \w+, )*(\d+) passed\b.* in \d[\d.]*s\b")

_WHY = {
    "no-stamp": "it has no usable stamp",
    "no-data": "its data file is gone",
    "wrong-shard": "its stamp names another shard",
    "stale-tree": "it was made on a different tree",
    "data-mismatch": "its data file is not the one that was stamped",
}


@dataclass(frozen=True)
class Stamp:
    """What a shard run left behind; the stamp file is this as one JSON object."""

    shard: str
    tree: str
    passed: int
    data_sha256: str


class ShardRefused(Exception):
    """A shard whose result may not be used. `reason` is one of `_WHY`'s keys."""

    def __init__(self, shard: str, reason: str) -> None:
        self.shard = shard
        self.reason = reason
        # Never the word gates.sh counts tests by: this may be a gate's whole log.
        super().__init__(
            f"shard {shard} refused, {reason}: {_WHY[reason]}. "
            f"Make a fresh one with: bash scripts/gates.sh --gate {GATE_FOR[shard]}"
        )


# Seconds spent on tree ids and digests; `main` prints the sum.
_stamp_work: list[float] = []


def _timed[**P, R](work: Callable[P, R]) -> Callable[P, R]:
    @wraps(work)
    def timed(*args: P.args, **kwargs: P.kwargs) -> R:
        started = time.perf_counter()
        try:
            return work(*args, **kwargs)
        finally:
            _stamp_work.append(time.perf_counter() - started)

    return timed


def _data_file(name: str, root: Path) -> Path:
    return root / _DIRECTORY / f"{name}.coverage"


def _stamp_file(name: str, root: Path) -> Path:
    return root / _DIRECTORY / f"{name}.json"


@_timed
def _digest(path: Path) -> str:
    with path.open("rb") as data:
        return hashlib.file_digest(data, "sha256").hexdigest()


@_timed
def tree_id(root: Path) -> str:
    """The git tree of the working tree as it is now, without `docs/backlog/`.

    Tracked files as modified, untracked files git does not ignore, minus
    deletions. Built in a copy of the index, so the real one is never written.
    """

    def git(*args: str, index: Path | None = None) -> str:
        env = os.environ | ({"GIT_INDEX_FILE": str(index)} if index else {})
        done = subprocess.run(["git", *args], cwd=root, env=env, capture_output=True, check=False)
        # stderr is shown only on failure: `add` warns about line endings per file.
        if done.returncode != 0:
            raise RuntimeError(f"git {args[0]} failed: {done.stderr.decode('utf-8', 'replace')}")
        return os.fsdecode(done.stdout).strip()

    with tempfile.TemporaryDirectory() as scratch:
        index = Path(scratch) / "index"
        # copy2 keeps the timestamp, which git needs to spot a file edited in the
        # same tick as the index was written.
        shutil.copy2(root / git("rev-parse", "--git-path", "index"), index)
        git("add", "-A", index=index)
        git("rm", "-r", "-q", "-f", "--cached", "--ignore-unmatch", "--", _NOT_JUDGED, index=index)
        return git("write-tree", index=index)


def run_shard(name: str, root: Path) -> int:
    """Run one test directory under coverage; stamp the result only if it can be trusted."""
    data = _data_file(name, root)
    stamp = _stamp_file(name, root)
    # `<name>.coverage.*` are fragments a killed run left, which coverage could merge.
    for old in (stamp, data, *data.parent.glob(f"{data.name}.*")):
        old.unlink(missing_ok=True)

    before = tree_id(root)
    status, passed = _run_pytest(SHARDS[name], root, data)
    if status != 0:
        return status
    if tree_id(root) != before:
        return _withheld(name, "the tree changed while its tests ran")
    if passed < 1:
        return _withheld(name, "pytest's summary line gave no count of tests")
    made = Stamp(shard=name, tree=before, passed=passed, data_sha256=_digest(data))
    stamp.write_text(json.dumps(asdict(made)) + "\n", encoding="utf-8")
    return 0


def _withheld(name: str, why: str) -> int:
    print(f"shard {name} not stamped: {why}", file=sys.stderr, flush=True)
    return 1


def _run_pytest(directory: str, root: Path, data: Path) -> tuple[int, int]:
    """pytest's exit status, and the count on its last summary line (0 if none)."""
    argv = [sys.executable, "-m", "pytest", "-q", directory]
    argv += [f"--cov={COV_SOURCE}", "--cov-report="]
    passed = 0
    sys.stdout.flush()
    # Bytes, because a text pipe decodes as cp1252 on Windows. stderr is inherited:
    # the crash signatures project.conf keeps logs for arrive there.
    with subprocess.Popen(
        argv,
        cwd=root,
        env=os.environ | {"COVERAGE_FILE": str(data.absolute())},
        stdout=subprocess.PIPE,
    ) as child:
        assert child.stdout is not None
        for line in child.stdout:
            sys.stdout.buffer.write(line)
            sys.stdout.buffer.flush()
            if found := _SUMMARY.match(_ANSI.sub("", line.decode("utf-8", "replace"))):
                passed = int(found.group(1))
    return child.returncode, passed


def check_shard(name: str, root: Path) -> Stamp:
    """The shard's stamp, if it describes the data file and the tree as they are now."""
    try:
        stamp = Stamp(**json.loads(_stamp_file(name, root).read_text(encoding="utf-8")))
    except (OSError, ValueError, TypeError):
        raise ShardRefused(name, "no-stamp") from None
    if type(stamp.passed) is not int or stamp.passed < 1:
        raise ShardRefused(name, "no-stamp")
    data = _data_file(name, root)
    if not data.is_file():
        raise ShardRefused(name, "no-data")
    if stamp.shard != name:
        raise ShardRefused(name, "wrong-shard")
    if stamp.tree != tree_id(root):
        raise ShardRefused(name, "stale-tree")
    if stamp.data_sha256 != _digest(data):
        raise ShardRefused(name, "data-mismatch")
    return stamp


def _coverage(root: Path, *args: str) -> int:
    """Run `coverage`. Every caller passes --data-file, which beats COVERAGE_FILE."""
    sys.stdout.flush()  # or, in a pipe, our own lines would come after the child's
    return subprocess.run([sys.executable, "-m", "coverage", *args], cwd=root).returncode


def verdict_core(root: Path, include: str, fail_under: float) -> int:
    """Judge the included files on what `tests/core` alone covered."""
    check_shard("core", root)
    data = _data_file("core", root)
    return _coverage(
        root,
        "report",
        f"--data-file={data}",
        f"--include={include}",
        f"--fail-under={fail_under}",
    )


def verdict_combined(root: Path, fail_under: float) -> int:
    """Judge everything on what either shard covered; leaves the union in `.coverage`."""
    core, ui = (check_shard(name, root) for name in ("core", "ui"))
    # First line of output: gates.sh takes the gate's count from the first match.
    print(f"{core.passed + ui.passed} passed (core {core.passed}, ui {ui.passed})")
    inputs = [str(_data_file(name, root)) for name in ("core", "ui")]
    combined = f"--data-file={root / '.coverage'}"
    # --keep: a bare `combine` deletes its inputs.
    status = _coverage(root, "combine", "--keep", combined, *inputs)
    if status != 0:
        return status
    return _coverage(root, "report", combined, f"--fail-under={fail_under}")


def _arguments(argv: list[str] | None) -> argparse.Namespace:
    # No abbreviations: `check-boundaries.sh` tracks the threshold flag by its name.
    parser = argparse.ArgumentParser(description="Coverage shards.", allow_abbrev=False)
    commands = parser.add_subparsers(dest="command", required=True)
    shard = commands.add_parser("shard", allow_abbrev=False)
    shard.add_argument("name", choices=SHARDS)
    of = commands.add_parser("verdict").add_subparsers(dest="of", required=True)
    core = of.add_parser("core", allow_abbrev=False)
    core.add_argument("--include", required=True)
    combined = of.add_parser("combined", allow_abbrev=False)
    for verdict in (core, combined):
        verdict.add_argument("--cov-fail-under", type=float, required=True)
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    """Run one command on the repository in the current directory."""
    args = _arguments(argv)
    root = Path.cwd()
    _stamp_work.clear()
    try:
        if args.command == "shard":
            status = run_shard(args.name, root)
        elif args.of == "core":
            status = verdict_core(root, args.include, args.cov_fail_under)
        else:
            status = verdict_combined(root, args.cov_fail_under)
    except ShardRefused as refused:
        print(refused, file=sys.stderr, flush=True)
        status = 1
    print(f"stamp work: {sum(_stamp_work):.2f}s", flush=True)
    return status


if __name__ == "__main__":
    sys.exit(main())
