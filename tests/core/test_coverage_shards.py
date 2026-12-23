"""MT-184: the coverage gates' helper, `tools/coverage_shards.py`, and its wiring.

**The fixture project.** `_Project` writes a throwaway package (`shardpkg`) with
its own `tests/core` and `tests/ui` into a temporary git repository. No test
here runs this project's own suite. Its four modules each hold one case:

- `domain/full.py`: every line and branch covered by `tests/core`.
- `outside.py`: one body `tests/core` runs, one only `tests/ui` runs, one nothing runs.
- `branchy.py`: all lines run by `tests/core`, one branch only taken by `tests/ui`.
- `never.py`: imported by nothing.

The combined total is 18 of 21, 85.71 %, which rounds up to 86: AC-5's band.

**How the helper is run.** `verdict` runs as the gate runs it, as a script in a
child process. `shard` needs `COV_SOURCE` set to the fixture's package, so a
short driver sets it and calls `main`, also in a child process: the order of
lines in a real pipe is part of what AC-1 and AC-7 claim, and an in-process
capture would hide a missing flush. `tree_id` and `check_shard` are called here.

**This file runs inside a shard itself**, with `COVERAGE_FILE` naming the real
data file. `_env` removes it for every child, and the tests that set one point
it into their own temporary directory.

**The helper is loaded in a test body, never at import** (`_helper_path`), so a
missing helper fails each test that needs it, and the tests that read
`project.conf`, `gates.yml` and `.gitignore` still run.

Data files name absolute paths. So a *copy* of a stamped project is good for
refusals, counts and tree ids, but its reports read the original's sources; no
test asks a copy for a line.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from functools import cached_property
from pathlib import Path
from types import ModuleType
from typing import Any

import pytest
from coverage import CoverageData

_REPO = Path(__file__).resolve().parents[2]
_HELPER = _REPO / "tools" / "coverage_shards.py"
_MANIFEST = _REPO / ".claude" / "harness" / "project.conf"
_WORKFLOW = _REPO / ".github" / "workflows" / "gates.yml"
_TIMEOUT_S = 120  # per child process; a fixture pytest run takes about 2 s

_EVIDENCE = re.compile(r"[1-9][0-9]* passed")
_ANSI = re.compile(r"\x1b\[[0-9;]*m")
_REASONS = ("no-stamp", "no-data", "wrong-shard", "stale-tree", "data-mismatch")
_GATE_FOR = {"core": "coverage-core", "ui": "coverage-ui"}

# -- the fixture project ----------

_PKG = "src/shardpkg"

_FULL = """\
def sign(n):
    if n > 0:
        return "plus"
    return "minus"
"""
_OUTSIDE = """\
def shared():
    return "core runs this"


def only_ui():
    return "only ui runs this"


def nobody():
    return "nothing runs this"
"""
_BRANCHY = """\
def arm(flag):
    out = "no"
    if flag:
        out = "yes"
    return out
"""
_NEVER = """\
VALUE = 1
OTHER = 2
"""


def _line_of(source: str, text: str) -> int:
    return next(i for i, line in enumerate(source.splitlines(), 1) if text in line)


_UI_ONLY_LINE = _line_of(_OUTSIDE, "only ui runs this")
_NOBODY_LINE = _line_of(_OUTSIDE, "nothing runs this")

# The conftest records each pytest session, then writes to the real stdout and
# stderr. The relay lines hold bytes no text decoding survives, and a decoy count.
_RELAY = [
    b"relay 1: plain",
    b"relay 2: \xe6\xbc\xab\xe7\x94\xbb",
    b"relay 3: \x81\xff raw bytes",
    b"relay 4: 99 passed in an earlier life",
    b"relay 5: last",
]
_STDERR_LINE = b"relay on stderr"
_CONFTEST = f"""\
import json
import os
import sys
from pathlib import Path

RECORD = Path(__file__).parents[1] / ".record"


def pytest_configure(config):
    RECORD.mkdir(exist_ok=True)
    with (RECORD / "sessions").open("a", encoding="utf-8") as log:
        log.write(json.dumps(list(config.invocation_params.args)) + "\\n")


def pytest_terminal_summary(terminalreporter):
    terminalreporter.flush()
    sys.stdout.flush()
    for line in {_RELAY!r}:
        os.write(1, line + b"\\n")
    os.write(2, {_STDERR_LINE!r} + b"\\n")
"""
_CORE_PASSED = 3
_CORE_TESTS = """\
import pytest

from shardpkg.branchy import arm
from shardpkg.domain.full import sign
from shardpkg.outside import shared


def test_sign():
    assert (sign(1), sign(-1)) == ("plus", "minus")


def test_shared():
    assert shared()


def test_arm_taken():
    assert arm(True) == "yes"


@pytest.mark.skip(reason="so the summary line holds more than one count")
def test_skipped():
    pass
"""
_UI_PASSED = 2
_UI_TESTS = """\
from shardpkg.branchy import arm
from shardpkg.outside import only_ui


def test_only_ui():
    assert only_ui()


def test_arm_not_taken():
    assert arm(False) == "no"
"""
_FILES = {
    # The two plugins load by entry point and are only start-up time here.
    "pyproject.toml": """\
[tool.pytest.ini_options]
pythonpath = ["src"]
addopts = "-p no:pytest-qt -p no:hypothesispytest"

[tool.coverage.run]
branch = true

[tool.coverage.report]
show_missing = true
""",
    ".gitignore": """\
__pycache__/
.pytest_cache/
.coverage
.coverage-shards/
.record/
.oracle/
""",
    f"{_PKG}/__init__.py": "",
    f"{_PKG}/domain/__init__.py": "",
    f"{_PKG}/domain/full.py": _FULL,
    f"{_PKG}/outside.py": _OUTSIDE,
    f"{_PKG}/branchy.py": _BRANCHY,
    f"{_PKG}/never.py": _NEVER,
    "tests/conftest.py": _CONFTEST,
    "tests/core/test_core.py": _CORE_TESTS,
    "tests/ui/test_ui.py": _UI_TESTS,
    "docs/wiki/page.md": "a wiki page\n",
    "docs/backlog/story.md": "a story\n",
}

# Set COV_SOURCE to the fixture's package, then run the shipped `main`.
_DRIVER = """\
import importlib.util, sys
spec = importlib.util.spec_from_file_location("coverage_shards", sys.argv[1])
module = sys.modules["coverage_shards"] = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
module.COV_SOURCE = sys.argv[2]
sys.exit(module.main(sys.argv[3:]))
"""


def _helper_path() -> Path:
    assert _HELPER.is_file(), "tools/coverage_shards.py does not exist (MT-184 `## Contract`)"
    return _HELPER


def _helper() -> ModuleType:
    """The helper, loaded by path as `test_fetch_models.py` loads its script."""
    name = "_mt184_coverage_shards"
    if name not in sys.modules:
        spec = importlib.util.spec_from_file_location(name, _helper_path())
        assert spec is not None and spec.loader is not None
        module = importlib.util.module_from_spec(spec)
        sys.modules[name] = module  # a dataclass looks its own module up here
        try:
            spec.loader.exec_module(module)
        except BaseException:
            del sys.modules[name]
            raise
    return sys.modules[name]


def _env(extra: Mapping[str, str] | None = None) -> dict[str, str]:
    """This process's environment, minus what would steer a child's coverage or git."""
    dropped = ("COVERAGE_", "COV_CORE_", "PYTEST_", "GIT_")
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith(dropped)}
    return env | dict(extra or {})


@dataclass(frozen=True)
class _Run:
    code: int
    stdout: bytes
    stderr: bytes

    @property
    def out(self) -> str:
        """stdout, decoded leniently and without colour."""
        return _ANSI.sub("", self.stdout.decode("utf-8", "replace")).replace("\r\n", "\n")

    @property
    def log(self) -> str:
        """Both streams, as a gate log holds them."""
        err = _ANSI.sub("", self.stderr.decode("utf-8", "replace")).replace("\r\n", "\n")
        return f"{self.out}\n{err}"


def _run(argv: list[str], cwd: Path, extra: Mapping[str, str] | None = None) -> _Run:
    done = subprocess.run(
        argv, cwd=cwd, env=_env(extra), capture_output=True, timeout=_TIMEOUT_S, check=False
    )
    return _Run(done.returncode, done.stdout, done.stderr)


@dataclass(frozen=True)
class _Project:
    root: Path

    @classmethod
    def create(cls, root: Path, changes: Mapping[str, str] | None = None) -> _Project:
        """Write and commit the fixture; `changes` replaces files."""
        root.mkdir(parents=True)
        project = cls(root.resolve())
        for name, text in {**_FILES, **(changes or {})}.items():
            project.write(name, text)
        project.git("init", "-q", "--template=")
        for key, value in {
            "user.name": "fixture",
            "user.email": "fixture@example.invalid",
            "core.autocrlf": "false",
            "commit.gpgsign": "false",
        }.items():
            project.git("config", key, value)
        project.git("add", "-A")
        project.git("commit", "-q", "-m", "fixture")
        return project

    def copy(self, root: Path) -> _Project:
        shutil.copytree(self.root, root)
        return _Project(root.resolve())

    def git(self, *args: str) -> bytes:
        done = _run(["git", *args], self.root)
        assert done.code == 0, done.log
        return done.stdout

    def write(self, name: str, text: str) -> None:
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")

    def data(self, shard: str) -> Path:
        return self.root / ".coverage-shards" / f"{shard}.coverage"

    def stamp(self, shard: str) -> Path:
        return self.root / ".coverage-shards" / f"{shard}.json"

    def restamp(self, shard: str, /, **fields: Any) -> None:
        """Rewrite fields of a stamp; None removes one."""
        path = self.stamp(shard)
        stamp = json.loads(path.read_text(encoding="utf-8")) | fields
        kept = {k: v for k, v in stamp.items() if v is not None}
        path.write_text(json.dumps(kept), encoding="utf-8")

    def sessions(self) -> list[list[str]]:
        """The arguments of every pytest session that has started here."""
        log = self.root / ".record" / "sessions"
        if not log.exists():
            return []
        return [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]

    def shard(self, name: str, extra: Mapping[str, str] | None = None) -> _Run:
        argv = [sys.executable, "-c", _DRIVER, str(_helper_path()), _PKG, "shard", name]
        return _run(argv, self.root, extra)

    def verdict(self, *args: str, extra: Mapping[str, str] | None = None) -> _Run:
        argv = [sys.executable, str(_helper_path()), "verdict", *args]
        return _run(argv, self.root, extra)

    def one_process(self, fail_under: int, data: Path) -> _Run:
        """The oracle: both test directories in one pytest process."""
        argv = [sys.executable, "-m", "pytest", "-q", "tests/core", "tests/ui"]
        argv += [f"--cov={_PKG}", "--cov-report=", f"--cov-fail-under={fail_under}"]
        return _run(argv, self.root, {"COVERAGE_FILE": str(data)})

    def export(self, data: Path) -> dict[str, Any]:
        """`coverage json` of one data file."""
        target = self.root / ".oracle" / "export.json"
        target.parent.mkdir(exist_ok=True)
        argv = [sys.executable, "-m", "coverage", "json", f"--data-file={data}", "-o", str(target)]
        done = _run(argv, self.root)
        assert done.code == 0, done.log
        report: dict[str, Any] = json.loads(target.read_text(encoding="utf-8"))
        return report


def _file(report: Mapping[str, Any], name: str) -> dict[str, Any]:
    """The one entry of a `coverage json` export whose path ends in `name`."""
    found = [v for k, v in report["files"].items() if k.replace("\\", "/").endswith(f"/{name}")]
    assert len(found) == 1, f"{name}: {sorted(report['files'])}"
    entry: dict[str, Any] = found[0]
    return entry


def _write_data(path: Path, source: Path, line: int) -> None:
    """A real coverage data file saying `line` of `source` was executed."""
    path.parent.mkdir(parents=True, exist_ok=True)
    data = CoverageData(basename=str(path))
    data.add_arcs({str(source): {(-line, line), (line, -line)}})
    data.write()
    data.close()


def _under(threshold: int) -> str:
    return f"--cov-fail-under={threshold}"


class _Stamped:
    """One project, both shards run once and shared by the module.

    Lazy, so that in RED each test fails in its own body instead of erroring in
    a fixture. Tests may run verdicts here; a test that damages it copies it.
    """

    def __init__(self, root: Path) -> None:
        self._root = root

    @cached_property
    def _built(self) -> tuple[_Project, _Run, _Run]:
        _helper_path()
        project = _Project.create(self._root)
        core = project.shard("core")
        assert core.code == 0, core.log
        # Before `ui` has ever run: `verdict core` must need A alone.
        alone = project.verdict("core", "--include", "src/shardpkg/domain/*", _under(100))
        ui = project.shard("ui")
        assert ui.code == 0, ui.log
        return project, core, alone

    @property
    def project(self) -> _Project:
        return self._built[0]

    @property
    def core_run(self) -> _Run:
        return self._built[1]

    @property
    def verdict_before_ui(self) -> _Run:
        return self._built[2]


@pytest.fixture(scope="module")
def stamped(tmp_path_factory: pytest.TempPathFactory) -> _Stamped:
    return _Stamped(tmp_path_factory.mktemp("stamped") / "project")


def _report_row(run: _Run, name: str) -> tuple[str, str]:
    """`(cover, missing)` from the one row `coverage report` prints for a file."""
    rows = [
        re.split(r"\s+(\d+%)\s*", line, maxsplit=1)
        for line in run.out.splitlines()
        if re.match(rf"\S*{re.escape(name)}\s", line)
    ]
    assert len(rows) == 1, f"no single row for {name} in:\n{run.log}"
    return rows[0][1], rows[0][2].strip()


# -- the shipped names ----------


def test_the_helper_ships_with_this_projects_directories_and_source() -> None:
    """The constants the fixture overrides, or that pick what a shard runs."""
    helper = _helper()

    assert helper.SHARDS == {"core": "tests/core", "ui": "tests/ui"}
    assert helper.COV_SOURCE == "src/mangatl"
    assert helper.GATE_FOR == _GATE_FOR


# -- AC-1: a shard run, and its stamp ----------


def test_a_shard_runs_pytest_once_over_its_whole_directory_and_nothing_else(
    stamped: _Stamped,
) -> None:
    # The core verdict ran between the two shards, so a session of its own shows here.
    sessions = stamped.project.sessions()[:2]

    options = ["--cov-report=", f"--cov={_PKG}", "-q"]
    assert [sorted(args) for args in sessions] == [
        [*options, "tests/core"],
        [*options, "tests/ui"],
    ]


def test_every_line_pytest_writes_reaches_the_shards_output_in_order(stamped: _Stamped) -> None:
    run = stamped.core_run
    lines = [line.rstrip(b"\r") for line in run.stdout.split(b"\n")]

    assert [line for line in lines if line.startswith(b"relay")] == _RELAY
    text = run.out.splitlines()
    progress = [i for i, line in enumerate(text) if re.fullmatch(r"[.s]{4}\s+\[100%\]", line)]
    summary = [
        i for i, line in enumerate(text) if re.fullmatch(r"3 passed, 1 skipped in [\d.]+s", line)
    ]
    assert len(progress) == len(summary) == 1, run.log
    assert progress[0] < text.index("relay 1: plain")
    assert text.index("relay 5: last") < summary[0]
    assert _STDERR_LINE.decode() in run.log


def test_a_passing_shard_leaves_a_stamp_that_describes_its_data_file(stamped: _Stamped) -> None:
    project = stamped.project

    for shard, passed in (("core", _CORE_PASSED), ("ui", _UI_PASSED)):
        assert json.loads(project.stamp(shard).read_text(encoding="utf-8")) == {
            "shard": shard,
            "tree": _helper().tree_id(project.root),
            "passed": passed,
            "data_sha256": hashlib.sha256(project.data(shard).read_bytes()).hexdigest(),
        }
        stamp = _helper().check_shard(shard, project.root)
        assert (stamp.shard, stamp.passed) == (shard, passed)


@pytest.mark.parametrize(
    ("tests", "status"),
    [
        pytest.param("def test_broken():\n    assert False\n", 1, id="a failing test"),
        pytest.param("# no test here\n", 5, id="no test collected"),
    ],
)
def test_a_shard_that_does_not_pass_exits_with_pytests_status_and_removes_the_old_stamp(
    stamped: _Stamped, tmp_path: Path, tests: str, status: int
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    assert project.stamp("core").is_file()
    project.write("tests/core/test_core.py", tests)

    run = project.shard("core")

    assert run.code == status, run.log
    assert not project.stamp("core").exists()


def test_a_data_file_left_by_a_killed_run_adds_nothing_to_the_next_one(tmp_path: Path) -> None:
    _helper_path()
    project = _Project.create(tmp_path / "project")
    leftover = project.data("core").with_name("core.coverage.host.4242.abcdef")
    _write_data(leftover, project.root / _PKG / "outside.py", _NOBODY_LINE)
    # The leftover really claims the line, under the name the run will use.
    assert _NOBODY_LINE in _file(project.export(leftover), "outside.py")["executed_lines"]

    run = project.shard("core")

    assert run.code == 0, run.log
    outside = _file(project.export(project.data("core")), "outside.py")
    assert outside["missing_lines"] == [_UI_ONLY_LINE, _NOBODY_LINE]
    assert not leftover.exists()


@pytest.mark.parametrize(
    "name",
    [
        pytest.param("core.coverage.host.4242.abcdef", id="a fragment"),
        pytest.param("core.coverage", id="the data file itself"),
    ],
)
def test_a_leftover_adds_nothing_even_where_pytest_is_told_to_append(
    tmp_path: Path, name: str
) -> None:
    """Without `--cov-append`, pytest-cov erases a leftover itself, and the test
    above passes whether or not the helper does. With it, only the helper does."""
    _helper_path()
    appending = _FILES["pyproject.toml"].replace('addopts = "', 'addopts = "--cov-append ')
    project = _Project.create(tmp_path / "project", {"pyproject.toml": appending})
    by_hand = project.root / ".oracle"
    for directory in (by_hand, project.data("core").parent):
        _write_data(directory / name, project.root / _PKG / "outside.py", _NOBODY_LINE)
    # Control: here, pytest without the helper does carry the leftover's line over.
    argv = [sys.executable, "-m", "pytest", "-q", "tests/core", f"--cov={_PKG}", "--cov-report="]
    data = by_hand / "core.coverage"
    control = _run(argv, project.root, {"COVERAGE_FILE": str(data)})
    assert control.code == 0, control.log
    assert _NOBODY_LINE in _file(project.export(data), "outside.py")["executed_lines"]

    run = project.shard("core")

    assert run.code == 0, run.log
    assert project.stamp("core").is_file()
    outside = _file(project.export(project.data("core")), "outside.py")
    assert outside["missing_lines"] == [_UI_ONLY_LINE, _NOBODY_LINE]


def test_a_shard_ignores_a_coverage_file_set_by_its_caller(tmp_path: Path) -> None:
    _helper_path()
    project = _Project.create(tmp_path / "project")
    elsewhere = tmp_path / "elsewhere"
    elsewhere.mkdir()

    run = project.shard("core", {"COVERAGE_FILE": str(elsewhere / "outer.coverage")})

    assert run.code == 0, run.log
    assert project.data("core").is_file()
    assert list(elsewhere.iterdir()) == []


# -- AC-2: the tree id ----------


def _edit_source(project: _Project) -> None:
    project.write(f"{_PKG}/outside.py", _OUTSIDE + "# edited\n")


def _delete_source(project: _Project) -> None:
    (project.root / _PKG / "never.py").unlink()


@pytest.mark.parametrize(
    "change",
    [
        pytest.param(_edit_source, id="a tracked file edited"),
        pytest.param(
            lambda p: p.write("tests/ui/test_new.py", "x = 1\n"), id="an untracked file added"
        ),
        pytest.param(_delete_source, id="a tracked file deleted"),
        pytest.param(lambda p: p.write("docs/wiki/page.md", "changed\n"), id="a wiki page edited"),
    ],
)
def test_the_tree_id_moves_with_a_change_that_could_change_a_result(
    stamped: _Stamped, tmp_path: Path, change: Callable[[_Project], None]
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    stamp = _helper().check_shard("core", project.root)

    change(project)

    assert _helper().tree_id(project.root) != stamp.tree


@pytest.mark.parametrize(
    "change",
    [
        pytest.param(lambda p: p.write(".coverage", "ignored\n"), id="an ignored file"),
        pytest.param(lambda p: p.restamp("ui", passed=77), id="the other shard's stamp"),
        pytest.param(lambda p: p.write("docs/backlog/story.md", "changed\n"), id="a story edited"),
        pytest.param(lambda p: p.write("docs/backlog/new.md", "new\n"), id="a story added"),
    ],
)
def test_the_tree_id_holds_through_a_change_no_test_can_see(
    stamped: _Stamped, tmp_path: Path, change: Callable[[_Project], None]
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    stamp = _helper().check_shard("core", project.root)

    change(project)

    assert _helper().tree_id(project.root) == stamp.tree


def test_computing_the_tree_id_leaves_the_index_and_the_status_alone(tmp_path: Path) -> None:
    """On a tree with a staged, an unstaged, a deleted and an untracked change."""
    _helper_path()
    project = _Project.create(tmp_path / "project")
    index = project.root / ".git" / "index"
    # `git status` may itself rewrite the index, unless told not to.
    status = ("--no-optional-locks", "status", "--porcelain")
    project.write("docs/wiki/page.md", "staged\n")
    project.git("add", "docs/wiki/page.md")
    _edit_source(project)
    _delete_source(project)
    project.write("untracked.txt", "new\n")
    before = (index.read_bytes(), project.git(*status))
    assert len(before[1].splitlines()) == 4

    _helper().tree_id(project.root)

    assert (index.read_bytes(), project.git(*status)) == before
    # Control: staging the tree for real is visible to this comparison.
    project.git("add", "-A")
    assert index.read_bytes() != before[0]


def test_a_tree_that_changes_while_the_shard_runs_gets_no_stamp(tmp_path: Path) -> None:
    _helper_path()
    meddler = (
        "from pathlib import Path\n\n\n"
        "def test_writes_into_the_tree():\n"
        "    (Path(__file__).parents[2] / 'appeared.txt').write_text('mid-run')\n"
    )
    project = _Project.create(tmp_path / "project", {"tests/core/test_core.py": meddler})

    run = project.shard("core")

    assert re.search(r"^1 passed in ", run.out, re.MULTILINE), run.log
    assert run.code == 1, run.log
    assert not project.stamp("core").exists()


# -- AC-3: the verdict from A alone ----------


def test_the_core_verdict_passes_on_covered_files_whatever_is_missing_outside_them(
    stamped: _Stamped,
) -> None:
    """Judged before `ui` had run: A alone decides. Control (b): `outside.py` has
    lines missing in A and is not in the include set."""
    run = stamped.verdict_before_ui

    assert run.code == 0, run.log
    assert _report_row(run, "full.py") == ("100%", "")
    in_a = _file(stamped.project.export(stamped.project.data("core")), "outside.py")
    assert in_a["missing_lines"] == [_UI_ONLY_LINE, _NOBODY_LINE]


@pytest.mark.parametrize(
    ("name", "cover", "missing"),
    [
        pytest.param(
            "outside.py", "67%", f"{_UI_ONLY_LINE}, {_NOBODY_LINE}", id="an uncovered line"
        ),
        pytest.param("branchy.py", "86%", "3->5", id="an untaken branch"),
        pytest.param("never.py", "0%", "1-2", id="a module no test imports"),
    ],
)
def test_the_core_verdict_fails_and_names_what_an_included_file_is_missing(
    stamped: _Stamped, name: str, cover: str, missing: str
) -> None:
    globs = f"src/shardpkg/domain/*,src/shardpkg/{name}"

    run = stamped.project.verdict("core", "--include", globs, "--cov-fail-under", "100")

    assert run.code != 0, run.log
    assert _report_row(run, name) == (cover, missing)
    assert _report_row(run, "full.py") == ("100%", "")


def test_the_core_verdict_never_passes_on_an_include_that_matches_nothing(
    stamped: _Stamped,
) -> None:
    run = stamped.project.verdict("core", "--include", "src/shardpkg/domian/*", _under(100))

    assert run.code != 0, run.log
    assert "Traceback" not in run.log, run.log


# -- AC-4: the verdict from both shards ----------


def test_the_combined_verdict_counts_exactly_what_either_shard_covered(stamped: _Stamped) -> None:
    project = stamped.project
    # An earlier `.coverage` must not leak in: this one claims a line nothing runs.
    combined_file = project.root / ".coverage"
    combined_file.unlink(missing_ok=True)
    _write_data(combined_file, project.root / _PKG / "outside.py", _NOBODY_LINE)

    run = project.verdict("combined", _under(1))

    assert run.code == 0, run.log
    core, ui = (project.export(project.data(shard)) for shard in ("core", "ui"))
    combined = project.export(combined_file)
    assert set(combined["files"]) == set(core["files"]) | set(ui["files"])
    for name, got in combined["files"].items():
        a, b = core["files"][name], ui["files"][name]
        for kind in ("lines", "branches"):
            covered = {str(x) for side in (a, b) for x in side[f"executed_{kind}"]}
            every = covered | {str(x) for x in a[f"missing_{kind}"]}
            assert {str(x) for x in got[f"executed_{kind}"]} == covered, (name, kind)
            assert {str(x) for x in got[f"missing_{kind}"]} == every - covered, (name, kind)


def test_a_line_only_a_ui_test_runs_is_covered_in_the_union_and_missing_in_core(
    stamped: _Stamped,
) -> None:
    project = stamped.project

    run = project.verdict("combined", _under(1))

    assert run.code == 0, run.log
    combined = _file(project.export(project.root / ".coverage"), "outside.py")
    alone = _file(project.export(project.data("core")), "outside.py")
    assert _UI_ONLY_LINE in combined["executed_lines"]
    assert _UI_ONLY_LINE in alone["missing_lines"]
    assert _report_row(run, "outside.py")[1] == str(_NOBODY_LINE)


@pytest.mark.parametrize(("threshold", "passes"), [(80, True), (90, False)])
def test_the_combined_verdict_follows_the_threshold(
    stamped: _Stamped, threshold: int, passes: bool
) -> None:
    run = stamped.project.verdict("combined", "--cov-fail-under", str(threshold))

    assert (run.code == 0) is passes, run.log
    assert _report_row(run, "TOTAL")[0] == "86%"
    # Both inputs survive, so the verdict can be asked for again.
    assert stamped.project.data("core").is_file() and stamped.project.data("ui").is_file()


def test_the_combined_verdict_ignores_a_coverage_file_set_by_its_caller(
    stamped: _Stamped, tmp_path: Path
) -> None:
    combined = stamped.project.root / ".coverage"
    combined.unlink(missing_ok=True)

    run = stamped.project.verdict(
        "combined", _under(80), extra={"COVERAGE_FILE": str(tmp_path / "outer.coverage")}
    )

    assert run.code == 0, run.log
    assert combined.is_file()
    assert list(tmp_path.iterdir()) == []


# -- AC-5: the same answer as one process ----------

_Oracle = Callable[[], dict[int, tuple[int, dict[str, Any]]]]


def _differences(expected: Mapping[str, Any], got: Mapping[str, Any]) -> list[str]:
    """Every line and branch list on which two `coverage json` exports disagree."""
    found: list[str] = []
    for name in sorted(set(expected["files"]) | set(got["files"])):
        for kind in ("executed_lines", "missing_lines", "executed_branches", "missing_branches"):
            sides = [report["files"].get(name, {}).get(kind) for report in (expected, got)]
            if sides[0] != sides[1]:
                found.append(f"{name.replace(os.sep, '/')} {kind}: {sides[0]} != {sides[1]}")
    return found


@pytest.fixture(scope="module")
def one_process(stamped: _Stamped) -> _Oracle:
    """`{threshold: (exit, export)}` of the one-process run, made on first call."""
    results: dict[int, tuple[int, dict[str, Any]]] = {}

    def get() -> dict[int, tuple[int, dict[str, Any]]]:
        if not results:
            project = stamped.project
            for threshold in (70, 86, 95):
                data = project.root / ".oracle" / f"at-{threshold}.coverage"
                data.parent.mkdir(exist_ok=True)
                run = project.one_process(threshold, data)
                assert re.search(r"^5 passed, 1 skipped in ", run.out, re.MULTILINE), run.log
                results[threshold] = (run.code, project.export(data))
        return results

    return get


def test_two_shards_cover_exactly_what_one_process_covers(
    stamped: _Stamped, one_process: _Oracle
) -> None:
    project = stamped.project
    _, expected = one_process()[70]

    run = project.verdict("combined", _under(1))

    assert run.code == 0, run.log
    got = project.export(project.root / ".coverage")
    assert _differences(expected, got) == []
    assert got["totals"] == expected["totals"]


@pytest.mark.parametrize(
    ("threshold", "passes"),
    [
        pytest.param(70, True, id="clearly below the total"),
        pytest.param(86, True, id="inside the rounding band"),
        pytest.param(95, False, id="clearly above the total"),
    ],
)
def test_two_shards_give_the_verdict_one_process_gives(
    stamped: _Stamped, one_process: _Oracle, threshold: int, passes: bool
) -> None:
    code, export = one_process()[threshold]
    assert 85.5 <= export["totals"]["percent_covered"] < 86, "the fixture left the band"

    run = stamped.project.verdict("combined", _under(threshold))

    assert (code == 0, run.code == 0) == (passes, passes), run.log


def test_the_comparison_names_the_lines_lost_when_the_ui_half_is_gone(
    tmp_path: Path, one_process: _Oracle
) -> None:
    _, expected = one_process()[70]
    starved = _Project.create(
        tmp_path / "project", {"tests/ui/test_ui.py": "def test_nothing():\n    pass\n"}
    )
    for shard in ("core", "ui"):
        ran = starved.shard(shard)
        assert ran.code == 0, ran.log
    run = starved.verdict("combined", _under(1))
    assert run.code == 0, run.log

    lost = _differences(expected, starved.export(starved.root / ".coverage"))

    # In `outside.py`, 1, 5 and 9 are the `def` lines and 2, 6 and 10 their bodies.
    assert lost == [
        "src/shardpkg/branchy.py executed_branches: [[3, 4], [3, 5]] != [[3, 4]]",
        "src/shardpkg/branchy.py missing_branches: [] != [[3, 5]]",
        "src/shardpkg/outside.py executed_lines: [1, 2, 5, 6, 9] != [1, 2, 5, 9]",
        "src/shardpkg/outside.py missing_lines: [10] != [6, 10]",
    ]


# -- AC-6: fail closed ----------

_NEEDS = pytest.mark.parametrize(
    ("verdict", "shard"),
    [
        pytest.param("core", "core", id="verdict core"),
        pytest.param("combined", "core", id="verdict combined, core"),
        pytest.param("combined", "ui", id="verdict combined, ui"),
    ],
)


def _assert_refused(project: _Project, verdict: str, shard: str, reason: str) -> None:
    """Exactly this shard, for exactly this reason, and nothing touched."""
    helper = _helper()
    with pytest.raises(helper.ShardRefused) as refusal:
        helper.check_shard(shard, project.root)
    assert (refusal.value.shard, refusal.value.reason) == (shard, reason)

    combined = project.root / ".coverage"
    combined.write_bytes(b"the last verdict's data")
    sessions = project.sessions()
    assert sessions, "the session log is what shows that no test ran"
    include = ["--include", "src/shardpkg/domain/*"] if verdict == "core" else []

    run = project.verdict(verdict, *include, _under(1))

    assert run.code != 0, run.log
    assert "Traceback" not in run.log, run.log
    assert [word for word in _REASONS if word in run.log] == [reason], run.log
    command = f"bash scripts/gates.sh --gate {_GATE_FOR[shard]}"
    named = re.findall(r"bash scripts/gates\.sh --gate [\w-]+", run.log)
    assert set(named) == {command}, run.log
    # The gate's id contains "core", so look for the shard's name outside it.
    assert re.search(rf"\b{shard}\b", run.log.replace(command, "")), run.log
    # `coverage`'s evidence is the first such line in its log.
    assert " passed" not in run.log, run.log
    assert project.sessions() == sessions
    assert combined.read_bytes() == b"the last verdict's data"


@_NEEDS
def test_a_shard_with_no_stamp_is_refused(
    stamped: _Stamped, tmp_path: Path, verdict: str, shard: str
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    project.stamp(shard).unlink()

    _assert_refused(project, verdict, shard, "no-stamp")


@_NEEDS
def test_a_shard_with_no_data_file_is_refused(
    stamped: _Stamped, tmp_path: Path, verdict: str, shard: str
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    project.data(shard).unlink()

    _assert_refused(project, verdict, shard, "no-data")


@_NEEDS
def test_a_shard_made_on_another_tree_is_refused(
    stamped: _Stamped, tmp_path: Path, verdict: str, shard: str
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    _edit_source(project)
    # The edit makes both stale; freshen the other, so one shard is at fault.
    other = "ui" if shard == "core" else "core"
    project.restamp(other, tree=_helper().tree_id(project.root))

    _assert_refused(project, verdict, shard, "stale-tree")


@_NEEDS
def test_a_shard_whose_data_file_changed_after_its_stamp_is_refused(
    stamped: _Stamped, tmp_path: Path, verdict: str, shard: str
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    with project.data(shard).open("ab") as data:
        data.write(b"\0")

    _assert_refused(project, verdict, shard, "data-mismatch")


@_NEEDS
def test_a_stamp_that_names_the_other_shard_is_refused(
    stamped: _Stamped, tmp_path: Path, verdict: str, shard: str
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    project.restamp(shard, shard="ui" if shard == "core" else "core")

    _assert_refused(project, verdict, shard, "wrong-shard")


# -- AC-7: the count ----------


@pytest.mark.parametrize(
    ("core", "ui", "line"),
    [
        pytest.param(None, None, "5 passed (core 3, ui 2)", id="as the shards stamped it"),
        pytest.param(10, 5, "15 passed (core 10, ui 5)", id="10 and 5"),
    ],
)
def test_the_combined_verdict_opens_with_the_sum_of_both_counts(
    stamped: _Stamped, tmp_path: Path, core: int | None, ui: int | None, line: str
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    for shard, passed in (("core", core), ("ui", ui)):
        if passed is not None:
            project.restamp(shard, passed=passed)

    run = project.verdict("combined", _under(1))

    assert run.code == 0, run.log
    assert run.out.splitlines()[0] == line
    # What gates.sh reads: the first match of the evidence regex in the whole log.
    first = _EVIDENCE.search(run.log)
    assert first is not None and first.group() == line.split(" (")[0]


@pytest.mark.parametrize("shard", ["core", "ui"])
@pytest.mark.parametrize("passed", [pytest.param(None, id="missing"), pytest.param(0, id="zero")])
def test_a_stamp_without_a_passed_count_is_refused_not_summed(
    stamped: _Stamped, tmp_path: Path, shard: str, passed: int | None
) -> None:
    project = stamped.project.copy(tmp_path / "project")
    project.restamp(shard, passed=passed)

    _assert_refused(project, "combined", shard, "no-stamp")


# -- AC-10: the line its bound on stamp work is read from ----------


def _stamp_work(run: _Run) -> str:
    """The figure on the one `stamp work:` line of a run's log."""
    lines = [line for line in run.log.splitlines() if "stamp work" in line]
    assert len(lines) == 1, run.log
    figure = re.fullmatch(r"stamp work: (\d+\.\d\d)s", lines[0])
    assert figure is not None, lines[0]
    return figure.group(1)


@pytest.mark.parametrize(
    ("run_of", "refused"),
    [
        pytest.param(lambda stamped, _: stamped.core_run, False, id="shard"),
        pytest.param(lambda stamped, _: stamped.verdict_before_ui, False, id="verdict core"),
        pytest.param(
            lambda stamped, _: stamped.project.verdict("combined", _under(1)),
            False,
            id="verdict combined",
        ),
        # An empty directory has no stamp, so it is refused before any other work.
        pytest.param(
            lambda _, empty: _Project(empty).verdict("combined", _under(1)), True, id="a refusal"
        ),
    ],
)
def test_every_command_prints_its_stamp_work_once(
    stamped: _Stamped, tmp_path: Path, run_of: Callable[[_Stamped, Path], _Run], refused: bool
) -> None:
    run = run_of(stamped, tmp_path)

    assert (run.code != 0, "refused, no-stamp" in run.log) == (refused, refused), run.log
    _stamp_work(run)


def test_the_stamp_work_of_a_shard_is_measured(stamped: _Stamped) -> None:
    """Not a bound: a shard starts git eight times, which never rounds to 0.00 s."""
    assert float(_stamp_work(stamped.core_run)) > 0


# -- AC-8: the manifest ----------

_SCRIPT = "uv run python tools/coverage_shards.py"
_INCLUDE = "src/mangatl/domain/*,src/mangatl/typeset/*,src/mangatl/bench/*"
_COVERAGE_GATES = [
    (
        "coverage-core",
        f'{_SCRIPT} shard core && {_SCRIPT} verdict core --include "{_INCLUDE}"'
        " --cov-fail-under=100",
    ),
    ("coverage-ui", f"{_SCRIPT} shard ui"),
    ("coverage", f"{_SCRIPT} verdict combined --cov-fail-under=90"),
]
# Named, so that a failure here never prints a signature: gates.sh would keep the log
# as an unexplained crash and evict a real one (see `test_abort_last_words.py`).
_SIGNATURES = {
    "Fatal Python error": "any fatal signal",
    r"Unknown C\+\+ exception": "opencv",
    "Windows fatal exception": "windows",
    "qt-message: FATAL": "qt",
}
_ALL_SIGNATURES = sorted(_SIGNATURES.values())
_KEPT_COVERS = {
    "unit": ["src/mangatl/**"],
    "coverage": ["src/mangatl/**"],
    "coverage-core": ["src/mangatl/domain/**", "src/mangatl/typeset/**", "src/mangatl/bench/**"],
    "integration": [
        "src/mangatl/detect/**",
        "src/mangatl/ocr/**",
        "src/mangatl/clean/**",
        "src/mangatl/translate/**",
    ],
    "build": ["packaging/**"],
    "frozen": [
        "packaging/**",
        "src/mangatl/app_paths.py",
        "src/mangatl/models/**",
        "src/mangatl/app.py",
    ],
    "installer": ["packaging/installer.iss"],
}
_KEPT_DISCOVERY = ["core-tests", "ui-tests", "cov-domain", "ruff-sees-src", "providers"]


def _manifest(kind: str) -> list[tuple[str, str]]:
    """`(id, rest)` of every line of one kind, in file order."""
    lines = _MANIFEST.read_text(encoding="utf-8").splitlines()
    fields = [line.split("|", 2) for line in lines if not line.lstrip().startswith("#")]
    return [(f[1].strip(), f[2].strip()) for f in fields if len(f) == 3 and f[0].strip() == kind]


def _values(kind: str, gate: str) -> list[str]:
    return [value for name, value in _manifest(kind) if name == gate]


def _signatures(gate: str) -> list[str]:
    """The names of the crash signatures a gate keeps its log for."""
    return sorted(
        _SIGNATURES.get(value, "one not known here") for value in _values("keep-when", gate)
    )


def test_the_coverage_gates_run_the_helper_with_both_shards_before_the_union() -> None:
    """Commands, severity, thresholds and manifest order, all in one comparison."""
    gates = [(name, rest) for name, rest in _manifest("gate") if name.startswith("coverage")]

    assert gates == [(name, f"required | . | {command}") for name, command in _COVERAGE_GATES]


def test_the_ui_shard_gate_has_evidence_a_full_floor_and_the_crash_signatures() -> None:
    lines = {kind: sorted(_values(kind, "coverage-ui")) for kind in ("evidence", "floor", "covers")}

    assert lines | {"crash signatures": _signatures("coverage-ui")} == {
        "evidence": ["[1-9][0-9]* passed"],
        "floor": ["2257"],
        "covers": ["src/mangatl/**"],
        "crash signatures": _ALL_SIGNATURES,
    }


def test_the_unit_gate_claims_the_helper() -> None:
    assert "tools/**" in _values("covers", "unit")


def test_the_manifest_keeps_the_lines_this_story_does_not_change() -> None:
    """Passes on arrival; the story's DV-4 earns it."""
    assert _values("gate", "unit") == ["required | . | uv run pytest -q tests/core tests/ui"]
    floors = {gate: _values("floor", gate) for gate in ("unit", "coverage", "coverage-core")}
    assert floors == {"unit": ["960"], "coverage": ["960"], "coverage-core": ["776"]}
    for gate, threshold in (("coverage", "90"), ("coverage-core", "100")):
        (command,) = _values("gate", gate)
        assert command.startswith("required |"), command
        assert re.findall(r"--cov-fail-under=(\S+)", command) == [threshold], command
    for gate in floors:
        assert _values("evidence", gate) == ["[1-9][0-9]* passed"], gate
        assert _signatures(gate) == _ALL_SIGNATURES, gate
    gone = [
        f"covers | {gate} | {glob}"
        for gate, globs in _KEPT_COVERS.items()
        for glob in globs
        if glob not in _values("covers", gate)
    ]
    ids = [name for name, _ in _manifest("discovery")]
    gone += [f"discovery | {name}" for name in _KEPT_DISCOVERY if name not in ids]
    assert gone == []


# -- AC-11: the workflow ----------

_GATES_SH = "bash scripts/gates.sh"
_SHARD_STEPS = [
    f"{_GATES_SH} --gate coverage-core",
    f"{_GATES_SH} --gate coverage-ui",
    f"{_GATES_SH} --gate coverage",
]


def _jobs(text: str) -> dict[str, list[str]]:
    """Each job's uncommented lines. Jobs are the two-space keys under `jobs:`."""
    jobs: dict[str, list[str]] = {}
    current: list[str] | None = None
    for line in text.split("\njobs:\n", 1)[1].splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if key := re.fullmatch(r"  ([\w-]+):\s*", line):
            current = jobs.setdefault(key.group(1), [])
        elif current is not None:
            current.append(line.strip())
    return jobs


def _gate_runs(lines: list[str]) -> list[str]:
    """What a job asks of gates.sh, one entry a line. A line that is not a plain
    `run:` step keeps its own spelling, so it equals no expected command."""
    found = [line.removeprefix("- ") for line in lines if "gates.sh" in line]
    return [line.removeprefix("run: ") for line in found if not line.startswith("name:")]


def _coverage_problems(text: str) -> list[str]:
    """Why this workflow does not run each coverage gate once, shards first."""
    problems: list[str] = []
    jobs = {name: _gate_runs(lines) for name, lines in _jobs(text).items()}
    runners = [name for name, runs in jobs.items() if any("--gate coverage" in r for r in runs)]
    if len(runners) != 1:
        problems.append(f"coverage gates run in the jobs {runners}, not in one")
    problems += [f"job {name} runs {jobs[name]}" for name in runners if jobs[name] != _SHARD_STEPS]
    for name, runs in jobs.items():
        for run in runs:
            if re.search(r"--(gate|list|audit)\b", run):
                continue
            skipped = set(re.findall(r"--skip (\S+)", run))
            if left := {"coverage", "coverage-core", "coverage-ui"} - skipped:
                problems.append(f"job {name} also runs {sorted(left)}")
    return problems


def _workflow() -> str:
    return _WORKFLOW.read_text(encoding="utf-8")


def test_the_first_windows_job_leaves_out_all_four_test_gates() -> None:
    windows = [lines for lines in _jobs(_workflow()).values() if "runs-on: windows-latest" in lines]
    runs = [run for run in _gate_runs(windows[0]) if not re.search(r"--(list|audit)\b", run)]

    assert [sorted(re.findall(r"--skip (\S+)", run)) for run in runs] == [
        ["coverage", "coverage-core", "coverage-ui", "unit"]
    ]


def test_one_ci_job_runs_both_shards_and_then_the_union() -> None:
    assert _coverage_problems(_workflow()) == []


def test_the_unit_job_is_unchanged() -> None:
    """Passes on arrival; the story's DV-4 earns it."""
    unit = _jobs(_workflow())["unit"]

    assert _gate_runs(unit) == [f"{_GATES_SH} --gate unit"]
    assert unit[:3] == [
        "needs: proven",
        "if: ${{ !cancelled() && needs.proven.outputs.proven != 'true' }}",
        "runs-on: windows-latest",
    ]


def _workflow_of(jobs: Mapping[str, list[str]]) -> str:
    text = "name: gates\n\njobs:\n"
    for name, runs in jobs.items():
        text += f"  {name}:\n    runs-on: windows-latest\n    steps:\n"
        text += "".join(f"      - name: a step\n        run: {run}\n" for run in runs)
    return text


_CORE_STEP, _UI_STEP, _UNION_STEP = _SHARD_STEPS


@pytest.mark.parametrize(
    ("jobs", "problems"),
    [
        pytest.param({"cov": _SHARD_STEPS}, 0, id="shards then union"),
        pytest.param({"cov": [_UNION_STEP, _CORE_STEP, _UI_STEP]}, 1, id="union first"),
        pytest.param({"cov": [_CORE_STEP, _UNION_STEP, _UI_STEP]}, 1, id="union before ui"),
        pytest.param({"cov": [_CORE_STEP, _UNION_STEP]}, 1, id="no ui shard"),
        pytest.param({"cov": [_UI_STEP, _UNION_STEP]}, 1, id="no core shard"),
        pytest.param({"a": [_CORE_STEP, _UI_STEP], "b": [_UNION_STEP]}, 3, id="union elsewhere"),
        pytest.param({"cov": _SHARD_STEPS, "all": [_GATES_SH]}, 1, id="a full run beside it"),
    ],
)
def test_the_workflow_check_rejects_a_union_without_both_shards_before_it(
    jobs: dict[str, list[str]], problems: int
) -> None:
    """AC-11's control, on the check itself. Needs no helper, so it passes on arrival."""
    found = _coverage_problems(_workflow_of(jobs))

    assert len(found) == problems, found


# -- AC-12: the data files never enter the tree ----------


def test_git_ignores_the_shards_data_files_and_stamps() -> None:
    paths = [".coverage-shards/core.coverage", ".coverage-shards/ui.json"]

    done = _run(["git", "check-ignore", "-v", *paths], _REPO)

    # `<source>:<line>:<pattern>\t<path>`: by this repository's own .gitignore.
    matches = [line.split("\t") for line in done.out.splitlines()]
    assert [(rule.split(":")[0], path) for rule, path in matches] == [
        (".gitignore", path) for path in paths
    ]
