"""Run fastlane, the release tool of the desktop and mobile apps (#157,
docs/specs/gh-157-release-tool.md).

  fastlane.py install                 install the locked gems into fastlane/vendor/bundle
  fastlane.py lanes                   list the lanes; it needs no network
  fastlane.py run <platform> <lane>   run one lane; the output goes to stdout and to
                                      build/evidence/fastlane-<platform>-<lane>-output.txt
  fastlane.py review                  check Gemfile.lock against rubygems.org and OSV

Ruby comes from the pin in fastlane/mise.toml. `run` replaces each credential
value of the environment with <redacted> before it writes a line.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Iterable, Mapping

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "fastlane"
QUARANTINE_DAYS = 7
SECRETS = ("ASC_KEY_ID", "ASC_ISSUER_ID", "ATODE_DEVELOPER_ID_P12_PASSWORD", "ATODE_ANDROID_KEYSTORE_PASSWORD")
# Old releases with known advisories. OSV must report both, or a clean
# result proves nothing.
CANARIES = (("rexml", "3.2.4"), ("rubyzip", "1.2.1"))


def lane_env(env: Mapping[str, str]) -> dict[str, str]:
    return {
        **env,
        "MISE_EXEC_AUTO_INSTALL": "false",
        "LC_ALL": "en_US.UTF-8",
        "FASTLANE_DISABLE_COLORS": "1",
        "FASTLANE_HIDE_CHANGELOG": "1",
        "FASTLANE_OPT_OUT_USAGE": "YES",
        "FASTLANE_SKIP_DOCS": "1",
        "FASTLANE_SKIP_UPDATE_CHECK": "1",
    }


def bundle(*args: str) -> list[str]:
    return ["mise", "exec", "--", "bundle", *args]


def redact(text: str, env: Mapping[str, str]) -> str:
    values = sorted((env[name] for name in SECRETS if env.get(name)), key=len, reverse=True)
    for value in values:
        text = text.replace(value, "<redacted>")
    return text


def ready() -> bool:
    if (PROJECT / "vendor" / "bundle").is_dir():
        return True
    print("fastlane.py: the gems are not installed. Run mise run fastlane:install.", file=sys.stderr)
    return False


def run(platform: str, lane: str) -> int:
    if not ready():
        return 2
    evidence = Path(os.environ.get("ATODE_EVIDENCE_DIR", ROOT / "build" / "evidence"))
    evidence.mkdir(parents=True, exist_ok=True)
    out = evidence / f"fastlane-{platform}-{lane}-output.txt"
    process = subprocess.Popen(
        bundle("exec", "fastlane", platform, lane), cwd=PROJECT, env=lane_env(os.environ),
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, encoding="utf-8", errors="replace",
    )
    assert process.stdout is not None
    with out.open("w", encoding="utf-8") as record:
        for line in process.stdout:
            line = redact(line, os.environ)
            record.write(line)
            print(line, end="", flush=True)
        code = process.wait()
        record.write(f"exit: {code}\n")
    return code


def locked_gems(lock: str) -> dict[tuple[str, str], str]:
    """The (name, version) and SHA-256 of each CHECKSUMS entry."""
    return {(m[1], m[2]): m[3] for m in re.finditer(r"^  (\S+) \(([^)]+)\) sha256=([0-9a-f]{64})$", lock, re.M)}


def gem_problem(locked_sha: str, release: Mapping | None, today: dt.date) -> str | None:
    if release is None:
        return "is not on rubygems.org (yanked?)"
    if release["sha"] != locked_sha:
        return "has another checksum on rubygems.org"
    age = (today - dt.date.fromisoformat(release["created_at"][:10])).days
    return f"is {age} days old, less than {QUARANTINE_DAYS}" if age < QUARANTINE_DAYS else None


def fetch(url: str, body: object = None):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(
        url, data, {"Content-Type": "application/json", "User-Agent": "gem-review"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def release_of(name: str, version: str) -> Mapping | None:
    for item in fetch(f"https://rubygems.org/api/v1/versions/{name}.json"):
        platform = "" if item["platform"] == "ruby" else f"-{item['platform']}"
        if item["number"] + platform == version:
            return item
    return None


def advisories(gems: Iterable[tuple[str, str]]) -> dict[tuple[str, str], list[str]]:
    asked = [*gems, *CANARIES]
    queries = [{"package": {"name": n, "ecosystem": "RubyGems"}, "version": v} for n, v in asked]
    results = fetch("https://api.osv.dev/v1/querybatch", {"queries": queries})["results"]
    found = {gem: [v["id"] for v in result["vulns"]] for gem, result in zip(asked, results) if result.get("vulns")}
    missed = [gem for gem in CANARIES if not found.pop(gem, None)]
    if missed:
        raise RuntimeError(f"OSV reported nothing for the canary {missed}, so its answer proves nothing")
    return found


def review() -> int:
    gems = locked_gems((PROJECT / "Gemfile.lock").read_text(encoding="utf-8"))
    today = dt.datetime.now(dt.timezone.utc).date()
    with ThreadPoolExecutor(6) as pool:
        releases = dict(zip(gems, pool.map(lambda gem: release_of(*gem), gems)))
    problems = []
    for gem, sha in sorted(gems.items()):
        release = releases[gem]
        print(f"{gem[0]} {gem[1]} {release['created_at'][:10] if release else '-'} {sha}")
        problem = gem_problem(sha, release, today)
        if problem:
            problems.append(f"{gem[0]} {gem[1]} {problem}")
    # A platform build has the version of its gem: 2.3.0-arm64-darwin is 2.3.0.
    plain = sorted({(name, version.split("-", 1)[0]) for name, version in gems})
    problems += [f"{n} {v} has the advisories {', '.join(ids)}" for (n, v), ids in advisories(plain).items()]
    print(f"Reviewed {len(gems)} lock entries of {len(plain)} gems: {len(problems)} problem(s).")
    for problem in problems:
        print(f"PROBLEM: {problem}")
    return 1 if problems or not gems else 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("install", "lanes", "review"):
        commands.add_parser(name)
    lane = commands.add_parser("run")
    lane.add_argument("platform", choices=("ios", "android", "mac"))
    lane.add_argument("lane")
    args = parser.parse_args(argv)
    if args.command == "review":
        return review()
    if args.command == "run":
        return run(args.platform, args.lane)
    if args.command == "install":
        subprocess.run(["mise", "install", "--quiet", "http:ruby"], cwd=PROJECT, check=True)
        return subprocess.run(bundle("install"), cwd=PROJECT, env=lane_env(os.environ)).returncode
    if not ready():
        return 2
    return subprocess.run(bundle("exec", "fastlane", "lanes"), cwd=PROJECT, env=lane_env(os.environ)).returncode


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
