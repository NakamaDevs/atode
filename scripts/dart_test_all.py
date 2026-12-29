"""Run the tests of every pub workspace member.

Members come from the `workspace:` list in the root pubspec.yaml. Each member
runs `dart test`, and its dart_test.yaml picks the platforms. Shared packages
under packages/ must stay pure Dart, so their dart_test.yaml must list `vm`
and `chrome`. packages/atode_server and packages/atode_cli are the two
exceptions: they use dart:io, so they must list `vm` and need not list
`chrome`.

Each run has a time limit (ATODE_DART_TEST_TIMEOUT_SECONDS, default 600). A
run that goes over it stops with every process it started, and counts as a
failure, so a hang fails `mise run verify` instead of blocking it.

A run that prints nothing for the stall limit (ATODE_DART_TEST_STALL_SECONDS,
default 120) stops the same way, so a hang holds the shared push lock for
2 minutes, not 10 (#91). Normal runs print at most 24 seconds apart. Before
a run stops, the runner writes the processes of the run, and on macOS a
sample of their call stacks, to build/evidence/dart-test-stop-<member>.txt.

The server tests get a new database for each run (`atode_test_<pid>_<hex>`
in the atode-postgres container, through SERVERPOD_DATABASE_NAME), so
parallel verify runs in different worktrees do not share data (#23).

The script uses only the standard library, so it runs before `dart pub get`
and on any platform that mise supports.
"""

from __future__ import annotations

import io
import os
import re
import secrets
import shutil
import signal
import subprocess
import sys
import threading
import time
from collections.abc import Callable, Iterator, Mapping
from contextlib import contextmanager
from pathlib import Path
from typing import BinaryIO

ROOT = Path(__file__).resolve().parent.parent
SERVER_PACKAGE = "packages/atode_server"
# The members of packages/ that may use dart:io: the server, and the CLI
# (#34), which the Alfred workflow and the desktop app reuse as a library.
IO_PACKAGES = (SERVER_PACKAGE, "packages/atode_cli")
SHARED_PLATFORMS = ("vm", "chrome")
SERVER_PLATFORMS = ("vm",)
TIMEOUT_VARIABLE = "ATODE_DART_TEST_TIMEOUT_SECONDS"
DEFAULT_TIMEOUT_SECONDS = 600
STALL_VARIABLE = "ATODE_DART_TEST_STALL_SECONDS"
DEFAULT_STALL_SECONDS = 120
RECORD_DIR = ROOT / "build" / "evidence"
POSTGRES_CONTAINER = "atode-postgres"
DATABASE_VARIABLE = "SERVERPOD_DATABASE_NAME"
# GH-92: the local verify runs only the members that a change can affect.
ALL_VARIABLE = "ATODE_DART_TEST_ALL"
BASE_REF = "origin/main"
# A change to one of these paths runs every member.
SHARED_PATHS = ("pubspec.yaml", "pubspec.lock", "mise.toml", "mise.lock", "scripts/dart_test_all.py")
SHARED_NAMES = ("dart_test.yaml", "analysis_options.yaml")
# Files that the tests of a member read outside the member's directory. A
# path that ends in "/" is a directory.
OUTSIDE_INPUTS: dict[str, tuple[str, ...]] = {
    "e2e": ("docs/screenshots/", "README.md"),
    # The contract test of the popup reads the saved iteration (GH-134).
    "apps/chrome_extension": ("design/iterations/navigation/",),
    # The navigation contract test reads the saved iteration (#143).
    "apps/web": ("design/iterations/navigation/",),
    # A test reads ATODE_ANDROID_APPS of the production deploy (GH-22).
    "packages/atode_server": ("deploy/compose.yaml",),
}
RUN_DATABASE = re.compile(r"atode_test_([0-9]+)_[0-9a-f]{8}(?:_migration)?")


def workspace_members(pubspec: str) -> list[str]:
    """Return the members of the `workspace:` key.

    Accepts the inline empty form `workspace: []` and the block list form,
    with or without indent. A block with no entries fails, so a list the
    parser cannot read never looks like "no members".
    """
    lines = pubspec.splitlines()
    for index, line in enumerate(lines):
        match = re.fullmatch(r"workspace:\s*(\[\s*\])?\s*(#.*)?", line)
        if not match:
            continue
        if match.group(1):
            return []
        members: list[str] = []
        for item in lines[index + 1 :]:
            if not item.strip() or item.lstrip().startswith("#"):
                continue
            entry = re.fullmatch(r"\s*-\s+(\S+)\s*(#.*)?", item)
            if not entry:
                break
            members.append(entry.group(1).strip("'\""))
        if not members:
            raise SystemExit("The root `workspace:` block has no entries the script can read.")
        return members
    raise SystemExit("The root pubspec.yaml has no `workspace:` key.")


def unlisted_members(root: Path, members: list[str]) -> list[str]:
    """Return packages and apps that join the workspace but are not listed."""
    listed = {Path(member).as_posix() for member in members}
    found = []
    for pubspec in sorted([*root.glob("packages/*/pubspec.yaml"), *root.glob("apps/*/pubspec.yaml")]):
        text = pubspec.read_text(encoding="utf-8")
        if re.search(r"^resolution:\s*workspace\s*$", text, re.MULTILINE):
            member = pubspec.parent.relative_to(root).as_posix()
            if member not in listed:
                found.append(member)
    return found


def yaml_platforms(text: str) -> list[str] | None:
    """Return the top-level `platforms:` list of a dart_test.yaml, or None.

    Reads the inline form `platforms: [vm, chrome]` and the block list form.
    """
    lines = text.splitlines()
    for index, line in enumerate(lines):
        match = re.fullmatch(r"platforms:\s*(?:\[([^\]]*)\])?\s*(#.*)?", line)
        if not match:
            continue
        if match.group(1) is not None:
            return [item.strip().strip("'\"") for item in match.group(1).split(",") if item.strip()]
        platforms: list[str] = []
        for item in lines[index + 1 :]:
            if not item.strip() or item.lstrip().startswith("#"):
                continue
            entry = re.fullmatch(r"\s*-\s+(\S+)\s*(#.*)?", item)
            if not entry:
                break
            platforms.append(entry.group(1).strip("'\""))
        return platforms
    return None


def platform_problems(root: Path, members: list[str]) -> list[str]:
    """Return one line for each member under packages/ with wrong platforms."""
    problems = []
    for member in members:
        if Path(member).parts[0] != "packages":
            continue
        required = SERVER_PLATFORMS if member in IO_PACKAGES else SHARED_PLATFORMS
        config = root / member / "dart_test.yaml"
        if not config.is_file():
            problems.append(f"{member}: needs a dart_test.yaml with platforms: [{', '.join(required)}].")
            continue
        platforms = yaml_platforms(config.read_text(encoding="utf-8")) or []
        missing = [platform for platform in required if platform not in platforms]
        if missing:
            problems.append(f"{member}: dart_test.yaml platforms must include {', '.join(missing)}.")
    return problems


def member_dependencies(root: Path, members: list[str]) -> dict[str, set[str]]:
    """Map each member to the members whose package its pubspec.yaml names."""
    names: dict[str, str] = {}
    texts: dict[str, str] = {}
    for member in members:
        pubspec = root / member / "pubspec.yaml"
        text = pubspec.read_text(encoding="utf-8") if pubspec.is_file() else ""
        texts[member] = text
        match = re.search(r"(?m)^name:\s*([A-Za-z0-9_]+)", text)
        if match:
            names[match.group(1)] = member
    dependencies: dict[str, set[str]] = {}
    for member in members:
        named = set(re.findall(r"(?m)^\s+([A-Za-z0-9_]+):", texts[member]))
        dependencies[member] = {names[n] for n in named if n in names and names[n] != member}
    return dependencies


def _inside(path: str, prefix: str) -> bool:
    if prefix.endswith("/"):
        return path.startswith(prefix)
    return path == prefix or path.startswith(prefix + "/")


def select_members(
    members: list[str], dependencies: Mapping[str, set[str]], changed: list[str]
) -> tuple[list[str], str]:
    """Return the members to test for these changed paths, and why (GH92-AC11, AC12, AC15)."""
    for path in changed:
        if path in SHARED_PATHS or Path(path).name in SHARED_NAMES:
            return list(members), f"{path} changed, so every member runs"
    affected = {
        member
        for member in members
        if any(_inside(path, member) for path in changed)
        or any(_inside(path, extra) for path in changed for extra in OUTSIDE_INPUTS.get(member, ()))
    }
    grew = True
    while grew:
        grew = False
        for member in members:
            if member not in affected and dependencies.get(member, set()) & affected:
                affected.add(member)
                grew = True
    selected = [member for member in members if member in affected]
    return selected, f"{len(changed)} changed path(s) since {BASE_REF}"


def git_output(root: Path, args: list[str]) -> str:
    """Run git in `root` with no GIT_* variable from a hook, and return its output."""
    environment = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    result = subprocess.run(
        ["git", "-C", str(root), *args], env=environment, capture_output=True, text=True, check=True
    )
    return result.stdout


def changed_paths(root: Path, git: Callable[[list[str]], str] | None = None) -> list[str] | None:
    """The paths of the branch, the work tree, and the untracked files; None when git fails."""
    run = git if git is not None else (lambda args: git_output(root, args))
    paths: set[str] = set()
    try:
        for args in (
            ["diff", "--no-renames", "--name-only", f"{BASE_REF}...HEAD"],
            ["diff", "--no-renames", "--name-only", "HEAD"],
            ["ls-files", "--others", "--exclude-standard"],
        ):
            paths.update(line.strip() for line in run(args).splitlines() if line.strip())
    except (OSError, subprocess.CalledProcessError):
        return None
    return sorted(paths)


def selection(
    root: Path,
    members: list[str],
    environment: Mapping[str, str],
    changed: Callable[[Path], list[str] | None] | None = None,
) -> tuple[list[str], str]:
    """Return the members to test and why (GH92-AC13, AC14)."""
    if environment.get(ALL_VARIABLE) == "1":
        return list(members), f"{ALL_VARIABLE}=1, so every member runs"
    if environment.get("CI") == "true":
        return list(members), "CI=true, so every member runs"
    paths = (changed or changed_paths)(root)
    if paths is None:
        return list(members), f"the change since {BASE_REF} is not known, so every member runs"
    return select_members(members, member_dependencies(root, members), paths)


def time_limit(environment: Mapping[str, str]) -> int:
    """Return the time limit in seconds for one `dart test` run."""
    value = environment.get(TIMEOUT_VARIABLE)
    if value is None:
        return DEFAULT_TIMEOUT_SECONDS
    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise SystemExit(f"{TIMEOUT_VARIABLE} must be a positive whole number of seconds, not {value!r}.")
    return int(value)


def stall_limit(environment: Mapping[str, str]) -> int:
    """Return the seconds that a run may print nothing before it stops (#91)."""
    value = environment.get(STALL_VARIABLE)
    if value is None:
        return DEFAULT_STALL_SECONDS
    if not re.fullmatch(r"[0-9]+", value) or int(value) <= 0:
        raise SystemExit(f"{STALL_VARIABLE} must be a positive whole number of seconds, not {value!r}.")
    return int(value)


def test_command(member: str) -> list[str]:
    """Return the test command. The member's dart_test.yaml picks the platforms."""
    return ["dart", "test"]


def docker_postgres(args: list[str]) -> str:
    """Run a Postgres client command in the local container; return stdout."""
    result = subprocess.run(
        ["docker", "exec", POSTGRES_CONTAINER, *args],
        capture_output=True,
        text=True,
        check=False,
        timeout=120,
    )
    if result.returncode != 0:
        raise SystemExit(f"`{' '.join(args)}` in {POSTGRES_CONTAINER} failed: {result.stderr.strip()}")
    return result.stdout


def run_database_name(pid: int) -> str:
    """Return a new run database name: atode_test_<pid>_<8 hex characters>."""
    return f"atode_test_{pid}_{secrets.token_hex(4)}"


def pid_alive(pid: int) -> bool:
    """Return True when a process with this ID exists."""
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def stale_databases(names: list[str], alive: Callable[[int], bool]) -> list[str]:
    """Return the run databases whose runner process no longer exists."""
    stale = []
    for name in names:
        match = RUN_DATABASE.fullmatch(name)
        if match and not alive(int(match.group(1))):
            stale.append(name)
    return stale


def drop_database(docker: Callable[[list[str]], str], name: str) -> None:
    docker(["dropdb", "--username", "postgres", "--if-exists", "--force", name])


@contextmanager
def run_database(
    docker: Callable[[list[str]], str],
    pid: int | None = None,
    alive: Callable[[int], bool] = pid_alive,
) -> Iterator[str]:
    """Create a new, empty test database and drop it after the run.

    First drops the run databases of runners that no longer exist. After the
    run, also drops the `<name>_migration` database of migration_test.dart.
    """
    listing = docker(["psql", "--username", "postgres", "--tuples-only", "--no-align",
                      "--command", "SELECT datname FROM pg_database"])
    for name in stale_databases(listing.split(), alive):
        drop_database(docker, name)
    name = run_database_name(os.getpid() if pid is None else pid)
    docker(["createdb", "--username", "postgres", name])
    try:
        yield name
    finally:
        drop_database(docker, name)
        drop_database(docker, f"{name}_migration")


def run_member(
    member: str,
    command: list[str],
    directory: Path,
    limit: int,
    environment: Mapping[str, str] | None = None,
    stall: int | None = None,
    output: BinaryIO | None = None,
    record_dir: Path | None = None,
) -> bool:
    """Run `command` in `directory` and return True when it passes in time.

    The command gets its own process group, so a run over the limit stops
    with every process it started, such as Chrome or the frontend server.
    Its output goes to `output` (standard output by default) as it comes.
    With `stall`, a run that prints nothing for that many seconds stops too.
    Before a stop, the processes of the run go to a record in `record_dir`.
    """
    sink = output if output is not None else sys.stdout.buffer
    # A signal that comes while Popen runs waits in _signals until the try
    # block below holds the process, so the cleanup can always stop it.
    _signals.starting = True
    try:
        process = subprocess.Popen(
            command, cwd=directory, env=environment, start_new_session=True,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        )
    except BaseException:
        _signals.starting = False
        raise
    with _live_lock:
        _live.add(process)
    last_output = [time.monotonic()]
    copier = threading.Thread(target=_copy_output, args=(process, sink, last_output), daemon=True)
    try:
        return _watch(member, command, process, limit, stall, copier, last_output, record_dir)
    finally:
        with _live_lock:
            _live.discard(process)


def _watch(
    member: str,
    command: list[str],
    process: subprocess.Popen[bytes],
    limit: int,
    stall: int | None,
    copier: threading.Thread,
    last_output: list[float],
    record_dir: Path | None,
) -> bool:
    """Wait for `process` within the time and stall limits (see run_member)."""
    try:
        _signals.starting = False
        if _signals.pending is not None:
            raise SystemExit(128 + _signals.pending)
        copier.start()
        started = time.monotonic()
        while True:
            try:
                code = process.wait(timeout=0.2)
            except subprocess.TimeoutExpired:
                now = time.monotonic()
                if now - started > limit:
                    reason = f"ran longer than {limit} seconds"
                elif stall is not None and now - last_output[0] > stall:
                    reason = f"printed nothing for {stall} seconds"
                else:
                    continue
                break
            copier.join(timeout=5)
            return code == 0
        print(f"{member}: `{' '.join(command)}` {reason}; stopped.", file=sys.stderr)
        record = record_processes(member, process.pid, reason, record_dir or RECORD_DIR)
        if record is not None:
            print(f"{member}: the processes of the run are in {record}.", file=sys.stderr)
        stop_group(process, signal.SIGTERM)
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            pass
        # Children that outlive the parent or ignore SIGTERM stop here.
        stop_group(process, signal.SIGKILL)
        process.wait()
        copier.join(timeout=5)
        return False
    except BaseException:
        stop_group(process, signal.SIGKILL)
        process.wait()
        raise


def _copy_output(process: subprocess.Popen[bytes], sink: BinaryIO, last_output: list[float]) -> None:
    """Copy the output of `process` to `sink` and note when it last printed."""
    assert process.stdout is not None
    fd = process.stdout.fileno()
    while True:
        chunk = os.read(fd, 65536)
        if not chunk:
            return
        last_output[0] = time.monotonic()
        sink.write(chunk)
        sink.flush()


def record_processes(member: str, group: int, reason: str, directory: Path) -> Path | None:
    """Write the processes of process group `group` to a record, for #91.

    The record has each process with its pid, parent, run time, state, and
    command, and on macOS a 2-second sample of the call stacks of at most six
    of them, the Dart processes first. A
    record that cannot be written gives None: the stop goes on without it.
    """
    try:
        listing = subprocess.run(
            ["ps", "-axo", "pid=,ppid=,pgid=,etime=,stat=,command="],
            capture_output=True, text=True, timeout=10, check=False,
        ).stdout
        rows = []
        for line in listing.splitlines():
            parts = line.split(None, 5)
            if len(parts) == 6 and parts[2] == str(group):
                rows.append(parts)
        lines = [
            f"{member}: {reason}.",
            f"Written at {time.strftime('%Y-%m-%dT%H:%M:%S%z')}. Process group {group}.",
            "",
            f"{'PID':>7} {'PPID':>7} {'ELAPSED':>11} {'STAT':<5} COMMAND",
        ]
        lines += [f"{pid:>7} {ppid:>7} {etime:>11} {stat:<5} {cmd}" for pid, ppid, _, etime, stat, cmd in rows]
        sample = shutil.which("sample") if sys.platform == "darwin" else None
        # Chrome has many processes: sample the Dart ones, or the first few.
        dart = [row for row in rows if "dart" in row[5]] or rows
        for pid, *_ in dart[:6] if sample else []:
            result = subprocess.run(
                [sample, pid, "2"], capture_output=True, text=True, timeout=30, check=False
            )
            lines += ["", f"--- sample of {pid} ---", result.stdout.strip() or result.stderr.strip()]
        directory.mkdir(parents=True, exist_ok=True)
        path = directory / f"dart-test-stop-{member.replace('/', '-')}.txt"
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        return path
    except (OSError, subprocess.SubprocessError):
        return None


_live: set[subprocess.Popen[bytes]] = set()
_live_lock = threading.Lock()


def stop_live_groups() -> None:
    """Stop the process group of every test run that has not ended."""
    with _live_lock:
        running = list(_live)
    for process in running:
        stop_group(process, signal.SIGKILL)


def stop_group(process: subprocess.Popen[bytes], sig: signal.Signals) -> None:
    """Send `sig` to the process group of `process`, if it still has members.

    macOS answers EPERM when every member of the group has exited but is not
    reaped yet. Such a group runs nothing, so EPERM counts as gone too. The
    group belongs to this user, so EPERM has no other cause here.
    """
    try:
        os.killpg(process.pid, sig)
    except (ProcessLookupError, PermissionError):
        pass


class _SignalState:
    """What the SIGTERM and SIGHUP handler needs to know about run_member."""

    starting = False
    pending: int | None = None


_signals = _SignalState()


def install_signal_handlers() -> None:
    """Turn SIGTERM and SIGHUP into SystemExit.

    The tests run in their own process group, so they do not get the signals
    that the runner gets. The default action of these signals ends the runner
    with no cleanup. As SystemExit, they reach the cleanup in run_member,
    which stops the test process group. While run_member starts a process,
    the handler only records the signal, and run_member raises it.
    """

    def leave(signum: int, frame: object) -> None:
        if _signals.starting:
            _signals.pending = signum
            return
        raise SystemExit(128 + signum)

    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, leave)


def main() -> int:
    install_signal_handlers()
    members = workspace_members((ROOT / "pubspec.yaml").read_text(encoding="utf-8"))
    unlisted = unlisted_members(ROOT, members)
    if unlisted:
        print(f"Not listed in the root workspace: {', '.join(unlisted)}", file=sys.stderr)
        return 1
    if not members:
        print("No workspace members yet; no Dart tests to run.")
        return 0
    problems = platform_problems(ROOT, members)
    if problems:
        for problem in problems:
            print(problem, file=sys.stderr)
        return 1
    limit = time_limit(os.environ)
    stall = stall_limit(os.environ)
    failed: list[str] = []
    printing = threading.Lock()

    selected, reason = selection(ROOT, members, os.environ)
    skipped = [m for m in members if m not in selected]
    print(
        f"Dart test selection (GH-92): {reason}; "
        f"running {', '.join(selected) or 'no member'}; skipped {', '.join(skipped) or 'no member'}.",
        flush=True,
    )

    def run_one(member: str) -> None:
        """Run one member, then print its output whole (GH91-AC8)."""
        directory = ROOT / member
        if not (directory / "test").is_dir():
            with printing:
                if Path(member).parts[0] == "packages":
                    print(f"{member}: a shared package needs a test/ directory.", file=sys.stderr)
                    failed.append(member)
                else:
                    print(f"{member}: no test/ directory, skipped.")
            return
        command = test_command(member)
        buffer = io.BytesIO()
        start = time.monotonic()
        if member == SERVER_PACKAGE:
            with run_database(docker_postgres) as database:
                header = f"{member}: {' '.join(command)} (limit {limit} seconds, database {database})"
                environment = {**os.environ, DATABASE_VARIABLE: database}
                passed = run_member(
                    member, command, directory, limit, environment=environment, stall=stall, output=buffer
                )
        else:
            header = f"{member}: {' '.join(command)} (limit {limit} seconds)"
            passed = run_member(member, command, directory, limit, environment=None, stall=stall, output=buffer)
        with printing:
            print(header, flush=True)
            sys.stdout.flush()
            raw = getattr(sys.stdout, "buffer", None)
            if raw is not None:
                raw.write(buffer.getvalue())
                raw.flush()
            else:
                sys.stdout.write(buffer.getvalue().decode("utf-8", "replace"))
            print(f"{member}: {'passed' if passed else 'failed'} in {time.monotonic() - start:.0f} s", flush=True)
            if not passed:
                failed.append(member)

    # GH91-AC8: the server tests (the longest member) run in their own lane,
    # beside the other members, which run one after another in order.
    lane = None
    if SERVER_PACKAGE in selected:
        lane = threading.Thread(target=run_one, args=(SERVER_PACKAGE,), daemon=True)
        lane.start()
    try:
        for member in members:
            if member not in selected:
                continue
            if member != SERVER_PACKAGE:
                run_one(member)
        if lane is not None:
            while lane.is_alive():
                lane.join(timeout=0.2)
    except BaseException:
        # A signal reaches this thread only: stop the tests of both lanes.
        stop_live_groups()
        raise
    if failed:
        print(f"Dart tests failed in: {', '.join(m for m in members if m in failed)}", file=sys.stderr)
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
