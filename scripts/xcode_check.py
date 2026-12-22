#!/usr/bin/env python3
"""Checks the Xcode of a macOS job of the release workflow (#68).

A GitHub-hosted label cannot be pinned to an image version, so the job
pins the Xcode with DEVELOPER_DIR and this check stops the job when:

- `xcodebuild -version` is not ATODE_XCODE_VERSION with ATODE_XCODE_BUILD;
- the iOS SDK or the macOS SDK is older than 27;
- the date in ImageVersion is less than 7 days before the run.

On success it prints one line for the release evidence. Exit 0 or 1.
"""

from __future__ import annotations

import datetime as dt
import os
import re
import subprocess
import sys
from typing import Callable, Mapping

MIN_SDK = 27
MIN_IMAGE_AGE = dt.timedelta(days=7)

Run = Callable[[list[str]], str]


def _run(command: list[str]) -> str:
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout


def _major(version: str) -> int | None:
    match = re.fullmatch(r"(\d+)(\.\d+)*", version)
    return int(match.group(1)) if match else None


def image_date(image: str) -> dt.date | None:
    """The date in an image version, for example 20261216.0451.1."""
    date = re.match(r"(\d{8})\.", image)
    try:
        return dt.datetime.strptime(date.group(1), "%Y%m%d").date() if date else None
    except ValueError:
        return None


def first_day(built: dt.date) -> dt.date:
    """The first UTC date when a release can use an image of this date."""
    return built + MIN_IMAGE_AGE


def problems(env: Mapping[str, str], run: Run, today: dt.date) -> tuple[list[str], str]:
    """The problems found, and the line for the evidence."""
    found: list[str] = []
    pin_version = env.get("ATODE_XCODE_VERSION", "")
    pin_build = env.get("ATODE_XCODE_BUILD", "")
    if not pin_version or not pin_build:
        found.append("ATODE_XCODE_VERSION and ATODE_XCODE_BUILD must be set.")

    text = run(["xcodebuild", "-version"])
    version = re.search(r"(?m)^Xcode (\S+)$", text)
    build = re.search(r"(?m)^Build version (\S+)$", text)
    xcode = f"{version.group(1) if version else '?'} ({build.group(1) if build else '?'})"
    if pin_version and pin_build and xcode != f"{pin_version} ({pin_build})":
        found.append(f"The job has Xcode {xcode}. The pin is {pin_version} ({pin_build}).")

    sdks = {}
    for name, sdk in (("iOS", "iphoneos"), ("macOS", "macosx")):
        sdks[name] = run(["xcrun", "--sdk", sdk, "--show-sdk-version"]).strip()
        major = _major(sdks[name])
        if major is None or major < MIN_SDK:
            found.append(f"The job has the {name} SDK {sdks[name]}. It must be {MIN_SDK} or later.")

    image = env.get("ImageVersion", "")
    if not image:
        found.append("ImageVersion is not set, so the age of the image is not known.")
    else:
        built = image_date(image)
        if built is None:
            found.append(f"The image version {image} has no date.")
        elif today < first_day(built):
            found.append(f"The image version {image} is less than 7 days old.")

    line = (
        f"Xcode {xcode}, iOS SDK {sdks['iOS']}, macOS SDK {sdks['macOS']}, "
        f"image {env.get('ImageOS', '?')} {image or '?'}"
    )
    return found, line


def main(env: Mapping[str, str], run: Run = _run, today: dt.date | None = None) -> int:
    found, line = problems(env, run, today or dt.datetime.now(dt.timezone.utc).date())
    if found:
        for problem in found:
            print(f"xcode_check: {problem}", file=sys.stderr)
        print(f"xcode_check: {line}", file=sys.stderr)
        return 1
    print(line)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(os.environ))
