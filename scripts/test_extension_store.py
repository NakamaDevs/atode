"""Tests for scripts/extension_store.py (#84). Run with `mise run scripts:test`."""

from __future__ import annotations

import contextlib
import hashlib
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

import extension_build as eb
import extension_store as es
from test_extension_build import MANIFEST, make_build

ROOT = Path(__file__).resolve().parent.parent
REASONS = {
    "permissions": {name: f"Atode needs {name}." for name in MANIFEST["permissions"]},
    "network": {"https://atode.nakamadevs.com/": "The default Atode server."},
    "literals": {"http://www.w3.org/2000/svg": "An XML namespace, not a request."},
}
# A store build keeps the `key` of the local build out of the ZIP.
# The local build also has the dev name and title (GH131-AC3).
UNPACKED = {
    **MANIFEST,
    "key": "MIIBIjANBgkq",
    "name": "Atode Dev",
    "action": {**MANIFEST["action"], "default_title": "Atode Dev"},
}
ICON_NAMES = sorted(MANIFEST["icons"].values())
DEFAULT_ICONS = eb.APP / "web"
DEV_ICONS = eb.APP / "icon" / "dev"


def make_zip(root: Path, files: dict[str, bytes | str], name: str = "atode-chrome-extension-0.1.0-store.zip") -> Path:
    archive = root / name
    with zipfile.ZipFile(archive, "w") as out:
        for path, data in files.items():
            out.writestr(path, data)
    return archive


def good_files(manifest: dict | None = None) -> dict[str, bytes | str]:
    with tempfile.TemporaryDirectory() as tmp:
        build = make_build(Path(tmp), manifest=manifest or MANIFEST)
        return {p.relative_to(build).as_posix(): p.read_bytes() for p in sorted(build.rglob("*")) if p.is_file()}


class StoreManifestTest(unittest.TestCase):
    def test_GH84_AC1_the_store_manifest_drops_the_unpacked_key(self) -> None:
        manifest = es.store_manifest(UNPACKED)
        self.assertNotIn("key", manifest)
        self.assertIn("key", UNPACKED, "store_manifest must not change its input")
        self.assertEqual(UNPACKED["action"]["default_title"], "Atode Dev")

    def test_GH84_AC1_the_store_manifest_keeps_every_other_field(self) -> None:
        self.assertEqual(es.store_manifest(UNPACKED), MANIFEST)

    def test_GH131_AC4_the_store_manifest_has_the_default_name_and_title(self) -> None:
        manifest = es.store_manifest(UNPACKED)
        self.assertEqual(manifest["name"], "Atode")
        self.assertEqual(manifest["action"]["default_title"], "Atode")


class WriteStoreZipTest(unittest.TestCase):
    def test_GH84_AC1_manifest_at_the_root_without_key_and_repeatable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build = make_build(root, manifest=UNPACKED)
            first, second = root / "a.zip", root / "b.zip"
            es.write_store_zip(build, first)
            es.write_store_zip(build, second)
            self.assertEqual(first.read_bytes(), second.read_bytes())
            with zipfile.ZipFile(first) as archive:
                names = archive.namelist()
                manifest = json.loads(archive.read("manifest.json"))
            self.assertIn("manifest.json", names)
            self.assertNotIn("key", manifest)
            self.assertEqual(json.loads((build / "manifest.json").read_text())["key"], "MIIBIjANBgkq")

    def test_GH84_AC1_and_GH131_AC7_only_the_manifest_key_differs_from_the_github_zip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build = make_build(root, manifest=UNPACKED)
            github, store = root / "github.zip", root / "store.zip"
            eb.write_zip(build, github)
            es.write_store_zip(build, store)
            with zipfile.ZipFile(github) as g, zipfile.ZipFile(store) as s:
                self.assertEqual(g.namelist(), s.namelist())
                changed = [n for n in g.namelist() if g.read(n) != s.read(n)]
                manifest = json.loads(g.read("manifest.json"))
                store_manifest = json.loads(s.read("manifest.json"))
        self.assertEqual(changed, ["manifest.json"])
        self.assertEqual(manifest.pop("key"), UNPACKED["key"])
        self.assertEqual(manifest, store_manifest)

    def test_GH131_AC4_the_store_zip_has_the_default_icons(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build = make_build(root, manifest=UNPACKED)
            for name in ICON_NAMES:
                (build / name).write_bytes((DEV_ICONS / Path(name).name).read_bytes())
            es.write_store_zip(build, root / "store.zip")
            with zipfile.ZipFile(root / "store.zip") as archive:
                for name in ICON_NAMES:
                    self.assertEqual(archive.read(name), (DEFAULT_ICONS / name).read_bytes(), name)

    def test_GH84_AC2_sums_name_each_file_with_its_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            one = Path(tmp) / "one.zip"
            one.write_bytes(b"one")
            line = es.sha256sums([one])
        self.assertEqual(line, f"{hashlib.sha256(b'one').hexdigest()}  one.zip\n")

    def test_GH84_AC2_check_sums_finds_a_changed_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            one = Path(tmp) / "one.zip"
            one.write_bytes(b"one")
            sums = Path(tmp) / "SHA256SUMS"
            sums.write_text(es.sha256sums([one]))
            self.assertEqual(es.check_sums(sums), [])
            one.write_bytes(b"two")
            errors = es.check_sums(sums)
        self.assertTrue(any("one.zip" in e for e in errors), errors)


class FailClosedTest(unittest.TestCase):
    def test_GH84_AC2_a_missing_sums_file_is_a_problem_not_a_crash(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            errors = es.check_sums(Path(tmp) / "SHA256SUMS")
        self.assertTrue(any("SHA256SUMS" in e for e in errors), errors)

    def test_GH84_AC3_a_store_zip_that_fails_is_removed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build = make_build(root, manifest=UNPACKED)
            (build / "popup.dart.js").write_text("eval(x)")
            out = root / "store"
            errors = es.make_store_zip(build, out, "0.1.0", REASONS)
            self.assertTrue(errors)
            self.assertEqual(sorted(p.name for p in out.glob("*")), [])

    def test_GH84_AC2_a_good_store_zip_gets_its_sums(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            out = root / "store"
            self.assertEqual(es.make_store_zip(make_build(root, manifest=UNPACKED), out, "0.1.0", REASONS), [])
            self.assertEqual(es.check_sums(out / "SHA256SUMS"), [])
            self.assertEqual(sorted(p.name for p in out.glob("*")), ["SHA256SUMS", es.store_zip_name("0.1.0")])


class VerifyZipTest(unittest.TestCase):
    def verify(self, files: dict[str, bytes | str], version: str = "0.1.0", **kwargs) -> list[str]:
        with tempfile.TemporaryDirectory() as tmp:
            archive = make_zip(Path(tmp), files, **kwargs)
            return es.verify_zip(archive, version, REASONS)

    def assertFlags(self, errors: list[str], text: str) -> None:
        self.assertTrue(any(text in e for e in errors), errors)

    def test_GH84_AC1_a_good_store_zip_passes(self) -> None:
        self.assertEqual(self.verify(good_files()), [])

    def test_GH84_AC1_the_manifest_must_be_at_the_root(self) -> None:
        files = {f"atode/{k}": v for k, v in good_files().items()}
        self.assertFlags(self.verify(files), "manifest.json is not at the root")

    def test_GH84_AC3_the_manifest_must_be_v3(self) -> None:
        self.assertFlags(self.verify(good_files({**MANIFEST, "manifest_version": 2})), "manifest_version")

    def test_GH84_AC3_version_drift_fails(self) -> None:
        self.assertFlags(self.verify(good_files(), version="0.2.0"), "version")

    def test_GH84_AC3_the_zip_name_must_carry_the_version(self) -> None:
        self.assertFlags(self.verify(good_files(), name="atode-chrome-extension-0.9.0-store.zip"), "name")

    def test_GH84_AC3_the_unpacked_github_zip_is_not_a_store_zip(self) -> None:
        self.assertFlags(self.verify(good_files(UNPACKED)), "unpacked")

    def test_GH131_AC5_a_dev_name_is_refused(self) -> None:
        self.assertFlags(self.verify(good_files({**MANIFEST, "name": "Atode Dev"})), "name is 'Atode Dev'")

    def test_GH131_AC5_a_dev_title_is_refused(self) -> None:
        manifest = {**MANIFEST, "action": UNPACKED["action"]}
        self.assertFlags(self.verify(good_files(manifest)), "default_title is 'Atode Dev'")

    def test_GH131_AC5_a_dev_icon_is_refused_at_each_size(self) -> None:
        for name in ICON_NAMES:
            with self.subTest(name=name):
                files = {**good_files(), name: (DEV_ICONS / Path(name).name).read_bytes()}
                self.assertFlags(self.verify(files), f"{name} is the dev icon")

    def test_GH131_AC5_the_title_of_an_older_store_zip_passes(self) -> None:
        manifest = {**MANIFEST, "action": {**MANIFEST["action"], "default_title": "Save to Atode"}}
        self.assertEqual(self.verify(good_files(manifest)), [])

    def test_GH84_AC3_update_url_is_refused(self) -> None:
        manifest = {**MANIFEST, "update_url": "https://example.com/updates.xml"}
        self.assertFlags(self.verify(good_files(manifest)), "update_url")

    def test_GH84_AC4_an_unjustified_permission_fails(self) -> None:
        manifest = {**MANIFEST, "permissions": [*MANIFEST["permissions"], "history"]}
        self.assertFlags(self.verify(good_files(manifest)), "history")

    def test_GH84_AC4_a_reason_for_an_unused_permission_fails(self) -> None:
        manifest = {**MANIFEST, "permissions": MANIFEST["permissions"][1:]}
        self.assertFlags(self.verify(good_files(manifest)), "storage")

    def test_GH84_AC3_host_access_keys_are_refused(self) -> None:
        for key, value in (
            ("host_permissions", ["<all_urls>"]),
            ("optional_host_permissions", ["https://*/*"]),
            ("content_scripts", [{"matches": ["<all_urls>"], "js": ["x.js"]}]),
            ("externally_connectable", {"matches": ["https://*/*"]}),
            ("web_accessible_resources", [{"resources": ["*"], "matches": ["<all_urls>"]}]),
        ):
            with self.subTest(key=key):
                self.assertFlags(self.verify(good_files({**MANIFEST, key: value})), key)

    def test_GH84_AC3_a_csp_that_allows_remote_or_eval_code_fails(self) -> None:
        for policy in ("script-src 'self' https://cdn.example.com", "script-src 'self' 'unsafe-eval'"):
            with self.subTest(policy=policy):
                manifest = {**MANIFEST, "content_security_policy": {"extension_pages": policy}}
                self.assertFlags(self.verify(good_files(manifest)), "content_security_policy")

    def test_GH84_AC3_forbidden_files_fail(self) -> None:
        for name in (
            ".env",
            ".DS_Store",
            "background.dart",
            "background.dart.js.map",
            "key.pem",
            "old.crx",
            "nested.zip",
            "AuthKey_ABC123.p8",
            "popup_test.js",
            "../escape.js",
            "/abs.js",
        ):
            with self.subTest(name=name):
                self.assertFlags(self.verify({**good_files(), name: "x"}), name)

    def test_GH84_AC3_secrets_in_text_fail(self) -> None:
        for secret in (
            "-----BEGIN PRIVATE KEY-----",
            "ghp_" + "a" * 36,
            "github_pat_" + "a" * 40,
            "AKIA" + "A" * 16,
            "Authorization: Bearer abcdefghijklmnopqrstuvwxyz0123",
            "atode@127.0.0.1",
        ):
            with self.subTest(secret=secret[:12]):
                self.assertFlags(self.verify({**good_files(), "popup.dart.js": f"var x='{secret}';"}), "popup.dart.js")

    def test_GH84_AC3_remote_code_fails(self) -> None:
        cases = {
            "index.html": '<script src="https://cdn.example.com/x.js"></script>',
            "options.html": '<link rel="stylesheet" href="https://cdn.example.com/x.css">',
            "background.dart.js": "importScripts('https://cdn.example.com/x.js')",
            "popup.dart.js": "eval(code)",
        }
        for name, text in cases.items():
            with self.subTest(name=name):
                self.assertFlags(self.verify({**good_files(), name: text}), name)

    def test_GH84_AC3_new_function_fails(self) -> None:
        self.assertFlags(self.verify({**good_files(), "popup.dart.js": "new Function('a', b)"}), "popup.dart.js")

    def test_GH84_AC4_an_undocumented_url_fails(self) -> None:
        files = {**good_files(), "background.dart.js": "fetch('https://tracker.example.com/t')"}
        self.assertFlags(self.verify(files), "https://tracker.example.com/t")

    def test_GH84_AC4_documented_urls_pass(self) -> None:
        text = "var a='https://atode.nakamadevs.com/', b='http://www.w3.org/2000/svg';"
        self.assertEqual(self.verify({**good_files(), "background.dart.js": text}), [])

    def test_GH84_AC4_a_url_under_a_documented_url_passes(self) -> None:
        text = "var a='https://atode.nakamadevs.com/accounts/sign-in';"
        self.assertEqual(self.verify({**good_files(), "background.dart.js": text}), [])

    def test_GH84_AC4_a_lookalike_host_fails(self) -> None:
        text = "var a='https://atode.nakamadevs.com.example.net/';"
        self.assertFlags(self.verify({**good_files(), "background.dart.js": text}), "example.net")

    def test_GH84_AC3_a_file_that_is_not_a_zip_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / "atode-chrome-extension-0.1.0-store.zip"
            archive.write_bytes(b"not a zip")
            errors = es.verify_zip(archive, "0.1.0", REASONS)
        self.assertFlags(errors, "not a ZIP")


class ReasonsFileTest(unittest.TestCase):
    """The committed reasons file covers the real manifest (GH84-AC4)."""

    def test_GH84_AC4_each_real_permission_has_one_reason(self) -> None:
        reasons = es.load_reasons()
        manifest = json.loads((eb.APP / "web" / "manifest.json").read_text())
        self.assertEqual(sorted(reasons["permissions"]), sorted(manifest["permissions"]))
        for name, text in reasons["permissions"].items():
            self.assertGreater(len(text.split()), 5, f"{name} needs a real reason")

    def test_GH84_AC4_each_network_url_is_https_and_has_a_reason(self) -> None:
        for url, text in es.load_reasons()["network"].items():
            self.assertTrue(url.startswith("https://"), url)
            self.assertTrue(text.strip(), url)


class ListingTest(unittest.TestCase):
    """The listing drafts agree with the source (GH84-AC5, AC7, AC9)."""

    STORE = eb.APP / "store"

    def test_GH84_AC5_the_short_description_is_the_manifest_description(self) -> None:
        manifest = json.loads((eb.APP / "web" / "manifest.json").read_text())
        self.assertEqual(es.listing_field(self.STORE / "listing.md", "Short description"), manifest["description"])

    def test_GH84_AC5_the_listing_name_is_the_manifest_name(self) -> None:
        manifest = json.loads((eb.APP / "web" / "manifest.json").read_text())
        self.assertEqual(es.listing_field(self.STORE / "listing.md", "Name"), manifest["name"])

    def test_GH84_AC5_a_missing_field_is_an_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            listing = Path(tmp) / "listing.md"
            listing.write_text("| Field | Value |\n|---|---|\n| Name | Atode |\n")
            with self.assertRaises(KeyError):
                es.listing_field(listing, "Short description")

    def test_GH84_AC7_the_single_purpose_is_the_same_in_both_files(self) -> None:
        practices = (self.STORE / "privacy-practices.md").read_text()
        self.assertIn(es.load_reasons()["single_purpose"], " ".join(practices.split()))

    # Since 0.13.0 the server holds the list and the search (#81, #77). Only
    # the saves that wait for the network stay in the browser.
    STALE_PHRASES = (
        "works with no account",
        "works without an account",
        "no account needed",
        "links stay in this browser",
        "links stay in the browser",
        "your links stay",
        "the local links",
        "local copy of your links",
        "offline library",
        "link library in the browser",
    )

    def test_GH84_AC5_no_store_copy_says_that_links_stay_in_the_browser(self) -> None:
        manifest = json.loads((eb.APP / "web" / "manifest.json").read_text())
        texts = {path.name: path.read_text() for path in sorted(self.STORE.glob("*.md"))}
        texts["manifest description"] = manifest["description"]
        for name, text in texts.items():
            flat = " ".join(text.lower().split())
            for phrase in self.STALE_PHRASES:
                with self.subTest(file=name, phrase=phrase):
                    self.assertNotIn(phrase, flat)

    def test_GH132_AC4_the_data_use_answers_are_the_boxes_of_the_live_listing(self) -> None:
        # The listing of 0.15.0 on 2026-12-24, and of 0.16.0 on 2026-12-28.
        # The Store names "IP address" under Location and "hyperlinks" under
        # Website content.
        live = {
            "Personally identifiable information",
            "Authentication information",
            "Location",
            "Web history",
            "Website content",
        }
        practices = (self.STORE / "privacy-practices.md").read_text()
        table = practices.split("## Data-use boxes")[1].split("\n## ")[0]
        rows = [[cell.strip() for cell in line.strip("|").split("|")] for line in table.splitlines() if line.startswith("| ")]
        self.assertEqual({row[0] for row in rows if row[1] == "Yes"}, live)

    def test_GH132_AC4_the_policy_names_the_tab_read_of_the_popup(self) -> None:
        policy = " ".join((eb.ROOT / "docs" / "privacy-policy.md").read_text().split())
        self.assertIn("When you open the popup, it asks Chrome for the active tab", policy)

    def test_GH132_AC4_the_policy_and_the_practices_name_the_version_and_the_pending_sign_in(self) -> None:
        for path in (eb.ROOT / "docs" / "privacy-policy.md", self.STORE / "privacy-practices.md"):
            text = path.read_text()
            with self.subTest(path=path.name):
                self.assertIn("The version of the extension", text)
                self.assertIn("sign-in that is not finished", text)

    def test_GH84_AC9_the_store_files_name_only_real_ui_labels(self) -> None:
        for path in sorted(path for path in self.STORE.glob("*") if path.is_file()):
            with self.subTest(path=path.name):
                self.assertNotIn("Connect to Atode", path.read_text())


class ReleaseSumsTest(unittest.TestCase):
    """GH84-AC2: one SHA256SUMS lists the GitHub ZIP and the Store ZIP."""

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.build = make_build(self.root, manifest=UNPACKED)
        self.github = self.root / "atode-chrome-extension-0.1.0.zip"
        eb.write_zip(self.build, self.github)
        self.out = self.root / "store"

    def test_GH84_AC2_the_sums_list_both_zips(self) -> None:
        self.assertEqual(es.make_store_zip(self.build, self.out, "0.1.0", REASONS, github_zip=self.github), [])
        names = [line.split("  ")[1] for line in (self.out / "SHA256SUMS").read_text().splitlines()]
        self.assertEqual(names, ["atode-chrome-extension-0.1.0-store.zip", "atode-chrome-extension-0.1.0.zip"])
        self.assertEqual(es.check_sums(self.out / "SHA256SUMS", also=[self.root]), [])

    def test_GH84_AC2_the_sums_pass_shasum_on_a_flat_download(self) -> None:
        es.make_store_zip(self.build, self.out, "0.1.0", REASONS, github_zip=self.github)
        flat = self.root / "download"
        flat.mkdir()
        for path in (self.github, self.out / es.store_zip_name("0.1.0"), self.out / "SHA256SUMS"):
            (flat / path.name).write_bytes(path.read_bytes())
        self.assertEqual(es.check_sums(flat / "SHA256SUMS"), [])

    def test_GH84_AC2_a_github_zip_of_another_build_fails_and_writes_nothing(self) -> None:
        (self.build / "popup.dart.js").write_text("// a newer build")
        errors = es.make_store_zip(self.build, self.out, "0.1.0", REASONS, github_zip=self.github)
        self.assertTrue(any("popup.dart.js" in e for e in errors), errors)
        self.assertEqual(sorted(p.name for p in self.out.glob("*")), [])

    def test_GH131_AC7_a_store_zip_with_another_icon_is_not_the_same_build(self) -> None:
        store = self.root / "store.zip"
        es.write_store_zip(self.build, store)
        self.assertEqual(es.same_build(self.github, store), [])
        with zipfile.ZipFile(store) as archive:
            files = {name: archive.read(name) for name in archive.namelist()}
        make_zip(self.root, {**files, ICON_NAMES[0]: b"other"}, name="store.zip")
        errors = es.same_build(self.github, store)
        self.assertTrue(any(ICON_NAMES[0] in e for e in errors), errors)

    def test_GH131_AC5_a_github_zip_with_the_dev_identity_is_not_the_same_build(self) -> None:
        store = self.root / "store.zip"
        es.write_store_zip(self.build, store)
        with zipfile.ZipFile(self.github) as archive:
            files = {name: archive.read(name) for name in archive.namelist()}
        files["manifest.json"] = json.dumps(UNPACKED).encode()
        files[ICON_NAMES[0]] = (DEV_ICONS / Path(ICON_NAMES[0]).name).read_bytes()
        errors = es.same_build(make_zip(self.root, files, name="dev.zip"), store)
        self.assertEqual(len(errors), 2, errors)
        self.assertTrue(any(ICON_NAMES[0] in e for e in errors), errors)
        self.assertTrue(any("manifests differ" in e for e in errors), errors)

    def test_GH84_AC2_a_missing_github_zip_fails_and_writes_nothing(self) -> None:
        self.github.unlink()
        errors = es.make_store_zip(self.build, self.out, "0.1.0", REASONS, github_zip=self.github)
        self.assertTrue(any(self.github.name in e for e in errors), errors)
        self.assertEqual(sorted(p.name for p in self.out.glob("*")), [])

    def test_GH84_AC2_the_github_zip_keeps_its_key(self) -> None:
        es.make_store_zip(self.build, self.out, "0.1.0", REASONS, github_zip=self.github)
        with zipfile.ZipFile(self.github) as archive:
            self.assertEqual(json.loads(archive.read("manifest.json"))["key"], "MIIBIjANBgkq")


class MainTest(unittest.TestCase):
    def test_GH84_AC3_verify_needs_a_path(self) -> None:
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(es.main(["verify"]), 2)

    def test_GH84_AC3_verify_prints_each_problem_and_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            archive = make_zip(Path(tmp), good_files(UNPACKED), name="atode-chrome-extension-0.1.0-store.zip")
            err = io.StringIO()
            with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
                status = es.main(["verify", str(archive), "--version", "0.1.0"])
        self.assertEqual(status, 1)
        self.assertIn("unpacked", err.getvalue())

    def test_GH84_AC1_verify_passes_a_good_zip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            archive = make_zip(Path(tmp), good_files(), name="atode-chrome-extension-0.1.0-store.zip")
            reasons = Path(tmp) / "reasons.json"
            reasons.write_text(json.dumps(REASONS))
            err = io.StringIO()
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
                status = es.main(["verify", str(archive), "--version", "0.1.0", "--reasons", str(reasons)])
        self.assertEqual(status, 0, err.getvalue())


if __name__ == "__main__":
    unittest.main()
