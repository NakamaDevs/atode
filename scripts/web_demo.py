"""Build the offline demo of the web app (GH-147).

    python scripts/web_demo.py

Compiles apps/web/demo/main.dart with dart2js and puts the page next to its
stylesheets and fonts in build/web-demo/site/. Every path in the bundle is
relative, so it works under any base path. Then it writes
build/web-demo/atode-web-demo-<version>.zip and SHA256SUMS. The version is the
one of apps/web/pubspec.yaml.

The build fails, and leaves no ZIP, when the page or a stylesheet names a file
outside the bundle, when the Content-Security-Policy is not the one below, or
when the script has a network call or names a host that is not in the sample
data.

The script uses only the standard library.
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from pathlib import Path

import extension_build as eb
from extension_store import sha256sums

ROOT = eb.ROOT
APP = ROOT / "apps" / "web"
OUT = ROOT / "build" / "web-demo"
SITE = OUT / "site"

POLICY = (
    "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self' data:; "
    "connect-src 'none'; form-action 'none'; base-uri 'none'"
)
FILE = re.compile(r"""\b(?:src|href)\s*=\s*["']?([^"'\s>]*)""", re.I)
CSS_FILE = re.compile(r"""url\(\s*["']?([^"')]*)|@import\s+["']([^"']*)""", re.I)
OUTSIDE = re.compile(r"^(?:[a-z][a-z0-9+.-]*:|/|.*\.\.)", re.I)
HOST = re.compile(r"\b(?:https?|wss?)://([A-Za-z0-9.-]+)")
# Names in the code that no request uses: the XML namespaces of the DOM.
NAMESPACE_HOSTS = {"www.w3.org"}
# dart2js puts this link in the text of a runtime error. Nothing opens it.
ERROR_TEXT = "https://github.com/dart-lang/language/issues/3488"
NETWORK = re.compile(r"\b(XMLHttpRequest|WebSocket|EventSource|sendBeacon|fetch(?=\())")


def problems(site: Path) -> list[str]:
    """What makes the bundle in [site] need another host; empty means good."""
    errors = []
    page = (site / "index.html").read_text(encoding="utf-8")
    if f'<meta http-equiv="Content-Security-Policy" content="{POLICY}">' not in page:
        errors.append("index.html does not have the Content-Security-Policy of the demo.")
    named = [("index.html", name) for name in FILE.findall(page) if name != "data:,"]
    for sheet in sorted(site.glob("*.css")):
        named += [(sheet.name, a or b) for a, b in CSS_FILE.findall(sheet.read_text(encoding="utf-8"))]
    for source, name in named:
        if OUTSIDE.match(name):
            errors.append(f"{source} names {name!r}, which is not a relative path in the bundle.")
        elif not (site / name).is_file():
            errors.append(f"{source} names {name!r}, which is not in the bundle.")
    script = (site / "main.dart.js").read_text(encoding="utf-8").replace(ERROR_TEXT, "")
    for host in sorted(set(HOST.findall(script)) - NAMESPACE_HOSTS):
        if not host.endswith(".example"):
            errors.append(f"main.dart.js names the host {host}.")
    for call in sorted(set(NETWORK.findall(script))):
        errors.append(f"main.dart.js has a network call: {call}.")
    return errors


def version() -> str:
    found = re.search(r"^version: (\S+)$", (APP / "pubspec.yaml").read_text(encoding="utf-8"), re.M)
    if found is None:
        raise SystemExit("apps/web/pubspec.yaml has no version.")
    return found.group(1)


def build() -> None:
    """Make [SITE] again."""
    SITE.mkdir(parents=True)
    script = SITE / "main.dart.js"
    subprocess.run(["sh", "scripts/dart-packages-check.sh"], cwd=ROOT, check=True)
    subprocess.run(
        ["dart", "compile", "js", "-O2", "--no-source-maps", "--output", str(script), "apps/web/demo/main.dart"],
        cwd=ROOT,
        check=True,
    )
    for extra in (".deps", ".map"):
        script.with_name(script.name + extra).unlink(missing_ok=True)
    for source in (APP / "demo" / "index.html", APP / "demo" / "demo.css", APP / "web" / "styles.css"):
        shutil.copy(source, SITE)
    subprocess.run(["sh", "scripts/web-theme-copy.sh", str(SITE)], cwd=ROOT, check=True)


def main() -> int:
    shutil.rmtree(OUT, ignore_errors=True)
    try:
        build()
    except subprocess.CalledProcessError as error:
        print(f"web_demo.py: {' '.join(error.cmd[:3])} failed.", file=sys.stderr)
        return 1
    errors = problems(SITE)
    if errors:
        print(*errors, sep="\n", file=sys.stderr)
        return 1
    archive = OUT / f"atode-web-demo-{version()}.zip"
    eb.write_zip(SITE, archive, lambda _, data: data)
    (OUT / "SHA256SUMS").write_text(sha256sums([archive]), encoding="utf-8")
    print(archive.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
