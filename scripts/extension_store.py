"""Make and check the Chrome Web Store ZIP of the Atode extension (#84).

    python scripts/extension_store.py zip                  # build/store/ ZIP and SHA256SUMS
    python scripts/extension_store.py zip --github-zip     # the same, and the sums list the GitHub ZIP
    python scripts/extension_store.py verify <zip> [--version V] [--reasons FILE]
    python scripts/extension_store.py sums <SHA256SUMS>    # check each sum

`zip` reads the checked build in apps/chrome_extension/build/ (run
`mise run extension:build` first). The Store ZIP is the same build without
the manifest `key`: the Store gives the item its own key and ID. The GitHub
release ZIP keeps the key, for a stable ID when it is loaded unpacked.
The local build has the name "Atode Dev" and the dev icons. The two ZIPs have
the default name, title, and icons of apps/chrome_extension/web/ (#131).

`verify` is a dry run. It reads the ZIP and changes nothing. It fails closed:
each problem is printed, and the exit code is 1.

The script uses only the standard library.
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path, PurePosixPath

import extension_build as eb

ROOT = eb.ROOT
REASONS_FILE = eb.APP / "store" / "permissions.json"
STORE_DIR = ROOT / "build" / "store"

STORE_NAME = "Atode"

# Manifest keys that give the extension more reach than its single purpose.
REFUSED_KEYS = (
    "host_permissions",
    "optional_permissions",
    "optional_host_permissions",
    "content_scripts",
    "externally_connectable",
    "web_accessible_resources",
    "sandbox",
    "update_url",
)
ALLOWED_SUFFIXES = {".js", ".html", ".css", ".json", ".png", ".ttf", ".txt"}
TEXT_SUFFIXES = {".js", ".html", ".css", ".json", ".txt"}
FORBIDDEN_SUFFIXES = {".dart", ".map", ".deps", ".pem", ".key", ".crx", ".zip", ".env", ".p12", ".p8"}
SECRET_PATTERNS = {
    "a private key": re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    "a GitHub token": re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})"),
    "an AWS access key": re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    "a Slack token": re.compile(r"\bxox[abposr]-[A-Za-z0-9-]{10,}"),
    "a bearer token": re.compile(r"Bearer\s+[A-Za-z0-9._~+/=-]{20,}"),
    "a Google API key": re.compile(r"\bAIza[0-9A-Za-z_-]{35}\b"),
}
REMOTE_CODE = {
    "eval()": re.compile(r"(?<![\w$.])eval\s*\("),
    "new Function()": re.compile(r"\bnew\s+Function\s*\("),
    "importScripts()": re.compile(r"\bimportScripts\s*\("),
    "a dynamic import()": re.compile(r"(?<![\w$.])import\s*\(\s*['\"`]https?:"),
}
REMOTE_TAG = re.compile(r"<(script|link|iframe|img)\b[^>]*\b(src|href)\s*=\s*['\"]?\s*(https?:)?//", re.I)
URL = re.compile(r"https?://[A-Za-z0-9._~:/?#@!$&'()*+,;=%-]+")
CSP_SAFE = re.compile(r"^'(self|none|wasm-unsafe-eval)'$")


def store_manifest(manifest: dict) -> dict:
    """The manifest of the GitHub ZIP without `key` (GH131-AC4).

    The Store assigns its own key and ID.
    """
    return {k: v for k, v in eb.release_manifest(manifest).items() if k != "key"}


def store_entry(name: str, data: bytes) -> bytes:
    """The bytes that the Store ZIP holds for the file [name] of a local build."""
    if name == "manifest.json":
        return eb.manifest_bytes(store_manifest(json.loads(data)))
    return eb.release_entry(name, data)


def store_zip_name(version: str) -> str:
    return f"atode-chrome-extension-{version}-store.zip"


def write_store_zip(build: Path, archive: Path) -> None:
    """Zip [build] like the GitHub ZIP, without the manifest `key`. Same input, same bytes."""
    eb.write_zip(build, archive, store_entry)


def sha256sums(paths: list[Path]) -> str:
    """`sha256sum` lines for [paths], by file name."""
    return "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in paths)


def check_sums(sums: Path, also: list[Path] | None = None) -> list[str]:
    """Problems of the files that the SHA256SUMS file [sums] names; empty means good.

    A file is looked for next to [sums], then in each folder of [also]. In a
    release download every file is in one folder; in a local build the
    GitHub ZIP is in build/ (GH84-AC2).
    """
    if not sums.is_file():
        return [f"{sums} does not exist."]
    errors: list[str] = []
    for line in sums.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        digest, _, name = line.partition("  ")
        found = [folder / name for folder in [sums.parent, *(also or [])] if (folder / name).is_file()]
        path = found[0] if found else sums.parent / name
        if not path.is_file():
            errors.append(f"{name} is in {sums.name} but does not exist.")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            errors.append(f"{name} does not match its SHA-256 in {sums.name}.")
    return errors


def load_reasons(path: Path = REASONS_FILE) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def _url_documented(url: str, reasons: dict) -> bool:
    if url in reasons.get("literals", {}):
        return True
    for base in reasons.get("network", {}):
        # A base ends in "/", so a lookalike host such as base.example.net
        # does not start with it.
        if url == base.rstrip("/") or url.startswith(base if base.endswith("/") else base + "/"):
            return True
    return False


def _check_csp(manifest: dict) -> list[str]:
    policy = manifest.get("content_security_policy")
    if policy is None:
        return []
    if not isinstance(policy, dict):
        return ["content_security_policy must be an object in Manifest V3."]
    errors = []
    for page, text in policy.items():
        for directive in str(text).split(";"):
            parts = directive.split()
            if not parts or parts[0] not in ("script-src", "object-src", "default-src", "worker-src"):
                continue
            for source in parts[1:]:
                if not CSP_SAFE.match(source):
                    errors.append(
                        f"content_security_policy.{page} allows {source} in {parts[0]}: remote or eval code."
                    )
    return errors


def _check_manifest(manifest: dict, version: str, reasons: dict) -> list[str]:
    errors: list[str] = []
    if manifest.get("manifest_version") != 3:
        errors.append(f"manifest_version is {manifest.get('manifest_version')!r}, not 3.")
    if manifest.get("version") != version:
        errors.append(f"The manifest version is {manifest.get('version')!r}, not {version!r}.")
    if "key" in manifest:
        errors.append(
            "The manifest has a key: this is the unpacked GitHub ZIP, not a Store ZIP. "
            "Run `mise run extension:store-zip`."
        )
    if manifest.get("name") != STORE_NAME:
        errors.append(
            f"The manifest name is {manifest.get('name')!r}, not {STORE_NAME!r}: only a local build has "
            "another name. Run `mise run extension:store-zip`."
        )
    title = manifest.get("action", {}).get("default_title", "")
    if title.endswith(eb.DEV_SUFFIX):
        errors.append(
            f"action.default_title is {title!r}, the title of a local build. "
            "Run `mise run extension:store-zip`."
        )
    for key in REFUSED_KEYS:
        if key in manifest:
            errors.append(f"{key} must not be set: it is not part of the single purpose.")
    wanted = set(reasons.get("permissions", {}))
    actual = set(manifest.get("permissions", []))
    for name in sorted(actual - wanted):
        errors.append(f"The permission {name} has no reason in {REASONS_FILE.relative_to(ROOT)}.")
    for name in sorted(wanted - actual):
        errors.append(f"{REASONS_FILE.relative_to(ROOT)} gives a reason for {name}, which the manifest does not ask for.")
    errors.extend(_check_csp(manifest))
    return errors


def _check_entry(name: str) -> list[str]:
    path = PurePosixPath(name)
    if name.startswith("/") or ".." in path.parts:
        return [f"{name} leaves the ZIP root."]
    if any(part.startswith(".") for part in path.parts):
        return [f"{name} is a hidden file."]
    suffix = path.suffix.lower()
    if suffix in FORBIDDEN_SUFFIXES or name.endswith(".dart.js.map"):
        return [f"{name} is a forbidden file type ({suffix})."]
    if re.search(r"(^|[_.-])(test|spec)[_.-]", path.name):
        return [f"{name} is a test file."]
    if suffix not in ALLOWED_SUFFIXES:
        return [f"{name} has a file type that the Store ZIP does not ship ({suffix or 'none'})."]
    return []


def _check_text(name: str, text: str, reasons: dict) -> list[str]:
    errors: list[str] = []
    for what, pattern in SECRET_PATTERNS.items():
        if pattern.search(text):
            errors.append(f"{name} holds {what}.")
    for marker in eb.REPORTER_MARKERS:
        if marker in text:
            errors.append(f"{name} holds the sentry local reporter ({marker}).")
    if name.endswith(".js"):
        for what, pattern in REMOTE_CODE.items():
            if pattern.search(text):
                errors.append(f"{name} uses {what}: code that the Store ZIP does not hold.")
    if name.endswith(".html"):
        for match in REMOTE_TAG.finditer(text):
            errors.append(f"{name} loads a remote <{match.group(1)}>.")
        errors.extend(f"{name} has an inline script: {found}" for found in eb.inline_scripts(text))
    for url in sorted(set(URL.findall(text))):
        url = url.rstrip("'\"),;")
        if not _url_documented(url, reasons):
            errors.append(f"{name} names {url}, which {REASONS_FILE.relative_to(ROOT)} does not document.")
    return errors


def verify_zip(archive: Path, version: str, reasons: dict) -> list[str]:
    """The problems of the Store ZIP [archive]; empty means good. Reads only."""
    if not archive.name.endswith(store_zip_name(version)):
        name_error = [f"The ZIP name {archive.name} is not {store_zip_name(version)}."]
    else:
        name_error = []
    try:
        with zipfile.ZipFile(archive) as zipped:
            entries = {i.filename: zipped.read(i) for i in zipped.infolist() if not i.is_dir()}
    except (zipfile.BadZipFile, OSError) as error:
        return [f"{archive.name} is not a ZIP: {error}"]
    errors = list(name_error)
    if "manifest.json" not in entries:
        nested = [n for n in entries if n.endswith("/manifest.json")]
        where = f" (found {nested[0]})" if nested else ""
        return errors + [f"manifest.json is not at the root of the ZIP{where}."]
    try:
        manifest = json.loads(entries["manifest.json"])
    except json.JSONDecodeError as error:
        return errors + [f"manifest.json is not JSON: {error}"]
    errors.extend(_check_manifest(manifest, version, reasons))
    dev_icons = set(eb.icon_files(eb.DEV_ICONS).values())
    for name in sorted(entries):
        if entries[name] in dev_icons:
            errors.append(f"{name} is the dev icon of a local build. Run `mise run extension:store-zip`.")
        problems = _check_entry(name)
        errors.extend(problems)
        if problems:
            continue
        if PurePosixPath(name).suffix.lower() in TEXT_SUFFIXES and name != "manifest.json":
            errors.extend(_check_text(name, entries[name].decode("utf-8", errors="replace"), reasons))
    return errors


def same_build(github_zip: Path, store_zip: Path) -> list[str]:
    """Problems when the two ZIPs do not hold one build.

    Only the `key` of the manifest may differ.
    """
    if not github_zip.is_file():
        return [f"{github_zip.name} does not exist. Run `mise run extension:zip` first."]
    with zipfile.ZipFile(github_zip) as github, zipfile.ZipFile(store_zip) as store:
        github_names, store_names = set(github.namelist()), set(store.namelist())
        errors = [f"{name} is only in {github_zip.name}." for name in sorted(github_names - store_names)]
        errors += [f"{name} is only in {store_zip.name}." for name in sorted(store_names - github_names)]
        for name in sorted(github_names & store_names):
            if name == "manifest.json":
                manifest = json.loads(github.read(name))
                manifest.pop("key", None)
                if manifest != json.loads(store.read(name)):
                    errors.append("The two manifests differ in more than the key.")
            elif github.read(name) != store.read(name):
                errors.append(f"{name} differs between {github_zip.name} and {store_zip.name}: two builds.")
    return errors


def make_store_zip(
    build: Path, out: Path, version: str, reasons: dict, github_zip: Path | None = None
) -> list[str]:
    """Write the Store ZIP and SHA256SUMS to [out] and verify them.

    With [github_zip], the sums list it too, and the two ZIPs must hold one
    build (GH84-AC2). On any problem, [out] keeps neither file, so no
    unchecked ZIP is left.
    """
    archive = out / store_zip_name(version)
    sums = out / "SHA256SUMS"
    for stale in (archive, sums):
        stale.unlink(missing_ok=True)
    errors = eb.check_build(build, version)
    if not errors:
        write_store_zip(build, archive)
        errors = verify_zip(archive, version, reasons)
    if not errors and github_zip is not None:
        errors = same_build(github_zip, archive)
    if errors:
        archive.unlink(missing_ok=True)
        return errors
    sums.write_text(sha256sums([archive, *([github_zip] if github_zip else [])]), encoding="utf-8")
    return check_sums(sums, also=[github_zip.parent] if github_zip else None)


def listing_field(listing: Path, field: str) -> str:
    """The value of [field] in the Markdown table of listing.md (GH84-AC5)."""
    for line in listing.read_text(encoding="utf-8").splitlines():
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if len(cells) >= 2 and cells[0] == field:
            return cells[1]
    raise KeyError(f"{listing.name} has no {field} row.")


def _option(argv: list[str], name: str) -> str | None:
    if name in argv:
        index = argv.index(name)
        if index + 1 < len(argv):
            return argv[index + 1]
    return None


def main(argv: list[str]) -> int:
    usage = "Usage: extension_store.py zip | verify <zip> [--version V] [--reasons FILE] | sums <SHA256SUMS>"
    if not argv or argv[0] not in ("zip", "verify", "sums") or (argv[0] != "zip" and len(argv) < 2):
        print(usage, file=sys.stderr)
        return 2
    version = _option(argv, "--version") or eb.pubspec_version((eb.APP / "pubspec.yaml").read_text(encoding="utf-8"))
    reasons_path = Path(_option(argv, "--reasons") or REASONS_FILE)
    if argv[0] == "sums":
        errors = check_sums(Path(argv[1]), also=[ROOT / "build"])
    elif argv[0] == "zip":
        build = eb.APP / "build"
        github_zip = ROOT / "build" / f"atode-chrome-extension-{version}.zip" if "--github-zip" in argv else None
        errors = make_store_zip(build, STORE_DIR, version, load_reasons(reasons_path), github_zip)
        if not errors:
            archive = STORE_DIR / store_zip_name(version)
            print(f"{archive.relative_to(ROOT)}: version {version}, Store checks passed.")
            print((STORE_DIR / "SHA256SUMS").read_text(encoding="utf-8"), end="")
    else:
        archive = Path(argv[1])
        errors = verify_zip(archive, version, load_reasons(reasons_path))
        if not errors:
            print(f"{archive.name}: version {version}, Store checks passed. Nothing was changed.")
    for error in errors:
        print(error, file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
