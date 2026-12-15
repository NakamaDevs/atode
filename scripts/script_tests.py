"""Run the tests of the Python scripts under scripts/, in parallel (GH-91).

Each test module (scripts/test_*.py) runs in its own process, at most
ATODE_SCRIPTS_TEST_JOBS at a time (4 by default). The output of a module
prints whole when the module ends, so the lines of two modules do not mix.
The run fails when a module fails, and names each failed module.

One module after another took 249 seconds on 2026-12-15. Four at a time
took 125 to 145 seconds.

The script uses only the standard library.
"""

from __future__ import annotations

import os
import re
import subprocess
import sys
import threading
import time
from collections.abc import Mapping
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import TextIO

ROOT = Path(__file__).resolve().parent.parent
JOBS_VARIABLE = "ATODE_SCRIPTS_TEST_JOBS"
DEFAULT_JOBS = 4


def jobs(environment: Mapping[str, str]) -> int:
    """Return how many test modules may run at the same time."""
    value = environment.get(JOBS_VARIABLE)
    if value is None:
        return DEFAULT_JOBS
    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise SystemExit(f"{JOBS_VARIABLE} must be a positive whole number, not {value!r}.")
    return int(value)


def modules(root: Path) -> list[str]:
    """The test modules, largest file first, so the long ones start early."""
    files = sorted((root / "scripts").glob("test_*.py"), key=lambda f: (-f.stat().st_size, f.name))
    return [f.stem for f in files]


def run(root: Path, jobs: int, out: TextIO | None = None) -> int:
    """Run every test module of `root`/scripts and return 0 when all pass."""
    sink = out if out is not None else sys.stdout
    names = modules(root)
    if not names:
        print(f"No test modules (test_*.py) in {root / 'scripts'}.", file=sink)
        return 1
    lock = threading.Lock()
    failed: list[str] = []
    environment = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}

    def one(name: str) -> None:
        start = time.monotonic()
        result = subprocess.run(
            [sys.executable, "-m", "unittest", "discover", "-s", "scripts", "-p", f"{name}.py", "-v"],
            cwd=root, env=environment, stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False,
        )
        took = time.monotonic() - start
        state = "passed" if result.returncode == 0 else "failed"
        with lock:
            if result.returncode != 0:
                failed.append(name)
            sink.write(result.stdout)
            if result.stdout and not result.stdout.endswith("\n"):
                sink.write("\n")
            sink.write(f"== {name}: {state} in {took:.1f} s\n")
            sink.flush()

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        list(pool.map(one, names))
    if failed:
        print(f"Failed modules: {', '.join(sorted(failed))}", file=sink)
        return 1
    print(f"All {len(names)} test modules passed.", file=sink)
    return 0


def main() -> int:
    return run(ROOT, jobs(os.environ))


if __name__ == "__main__":
    raise SystemExit(main())
