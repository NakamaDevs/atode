"""Times one-shot atode commands with 150,000 synthetic links (GH95-AC1).

    python scripts/cli_scale.py <atode binary> [<older atode binary>]

It fills a new temporary folder with `packages/atode_cli/tool/profile_scale.dart`
and points ATODE_HOME at it, so it never reads the profile of a person. Each
command is a new process. The token is synthetic and the server address does
not answer, so nothing leaves the computer.

With an older binary it times both, each on its own copy, and checks that the
two print the same text. The older binary gets one run of each command, as
each one takes seconds. It exits with 1 when a median of the first binary is
1 second or more, or when an output differs.
"""

import json
import os
import platform
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LINKS = 150_000
RUNS = 5
BUDGET_MS = 1000

READS = {
    "list": ["list"],
    "list --all --unread": ["list", "--all", "--unread"],
    "search, 1 match": ["search", "77777"],
    "search, every link matches": ["search", "title", "usual"],
    "search, no match": ["search", "nothing-has-this"],
    "alfred search, 1 match": ["alfred", "search", "--", "77777"],
    "alfred search, empty": ["alfred", "search", "--"],
}


def run(binary: str, home: Path, arguments: list[str]) -> tuple[float, str]:
    environment = {
        "HOME": str(home),
        "PATH": os.environ["PATH"],
        "ATODE_HOME": str(home),
        "ATODE_TOKEN": "synthetic-token",
    }
    start = time.perf_counter()
    result = subprocess.run(
        [binary, *arguments],
        env=environment,
        capture_output=True,
        text=True,
        check=False,
    )
    took = (time.perf_counter() - start) * 1000
    if result.returncode != 0:
        sys.exit(f"{arguments} failed with {result.returncode}: {result.stderr}")
    return took, result.stdout


def measure(binary: str, home: Path, runs: int) -> tuple[dict[str, float], dict[str, str]]:
    print(f"\n## {run(binary, home, ['--version'])[1].strip()}, runs: {runs}")
    first, _ = run(binary, home, ["list"])
    print(f"{'first list, with no index file':32} {first:7.0f} ms")
    medians: dict[str, float] = {}
    outputs: dict[str, str] = {}

    def show(label: str, times: list[float]) -> None:
        medians[label] = statistics.median(times)
        print(f"{label:32} {medians[label]:7.0f} ms  max {max(times):7.0f} ms")

    for label, arguments in READS.items():
        results = [run(binary, home, arguments) for _ in range(runs)]
        show(label, [took for took, _ in results])
        outputs[label] = results[-1][1]
    found = json.loads(run(binary, home, ["search", "77777", "--json"])[1])
    ref = found["links"][0]["ref"]
    show(
        "a ref command (read, unread)",
        [
            run(binary, home, [command, ref])[0]
            for command in ["read", "unread"] * (runs // 2) or ["read"]
        ],
    )
    took, outputs["list --all --limit 0"] = run(
        binary, home, ["list", "--all", "--limit", "0"]
    )
    print(f"{'list --all --limit 0, one run':32} {took:7.0f} ms  (no budget)")
    return medians, outputs


def main() -> int:
    binaries = [str(Path(path).resolve()) for path in sys.argv[1:]]
    if not 1 <= len(binaries) <= 2:
        sys.exit(__doc__)
    print(f"{LINKS} synthetic links with about 1 KiB of attributes each")
    print(f"{platform.platform()}, median of the runs, each a new process")
    print(f"load average: {os.getloadavg()[0]:.1f}")
    with tempfile.TemporaryDirectory(prefix="atode-cli-scale-") as temporary:
        filled = Path(temporary) / "filled"
        subprocess.run(
            ["dart", "run", "tool/profile_scale.dart", "fill"]
            + [str(filled / "default"), str(LINKS)],
            cwd=ROOT / "packages" / "atode_cli",
            check=True,
            stdout=subprocess.DEVNULL,
        )
        server = "http://127.0.0.1:9/"
        (filled / "default" / "atode.config.v1.json").write_text(
            json.dumps({"serverUrl": server})
        )
        # A profile that synced before. Without this, the first command that
        # changes a link queues all links for the server, and the time is the
        # time of that queue.
        (filled / "default" / "atode.sync.v1.json").write_text(
            json.dumps({"serverUrl": server, "pending": [], "changes": {}})
        )
        homes = [filled]
        if len(binaries) == 2:
            homes.append(Path(temporary) / "older")
            subprocess.run(["cp", "-R", str(filled), str(homes[1])], check=True)
        results = [
            measure(binary, home, runs)
            for binary, home, runs in zip(binaries, homes, [RUNS, 1])
        ]
    slow = [label for label, ms in results[0][0].items() if ms >= BUDGET_MS]
    different = [
        label
        for label, text in results[0][1].items()
        if len(results) == 2 and text != results[1][1][label]
    ]
    print(f"\nbudget of {BUDGET_MS} ms: {'FAIL ' + str(slow) if slow else 'pass'}")
    if len(results) == 2:
        print(
            "same output as the older binary: "
            + (f"FAIL {different}" if different else "pass")
        )
    return 1 if slow or different else 0


if __name__ == "__main__":
    sys.exit(main())
