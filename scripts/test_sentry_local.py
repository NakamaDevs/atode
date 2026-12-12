"""Tests for scripts/sentry_local.py (GH-36). Run with `mise run scripts:test`.

These tests read files and call pure functions. They start no process and
need no Docker, no network, and no Sentry CLI. `mise run sentry-local:egress`
runs the real egress check (GH36-AC1).
"""

from __future__ import annotations

import datetime as dt
import re
import struct
import sys
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import sentry_local as sl  # noqa: E402

TOOL = "github:getsentry/toolkit"


def load(name: str) -> dict:
    return tomllib.loads((ROOT / name).read_text(encoding="utf-8"))


def dns_query(name: str, qtype: int = 1, ident: int = 0x1234) -> bytes:
    labels = b"".join(bytes([len(part)]) + part.encode() for part in name.split("."))
    return struct.pack("!HHHHHH", ident, 0x0100, 1, 0, 0, 0) + labels + b"\0" + struct.pack("!HH", qtype, 1)


class PinTest(unittest.TestCase):
    def test_gh36_ac2_the_cli_is_v4_from_getsentry_toolkit(self) -> None:
        tools = load("mise.toml")["tools"]
        names = [name for name in tools if name.startswith(f"{TOOL}[")]
        self.assertEqual(len(names), 1, names)
        # A plain string: the governance check needs an exact version.
        self.assertEqual(tools[names[0]], sl.PINNED_VERSION)
        self.assertEqual(sl.PINNED_VERSION, "4.0.0")
        options = dict(o.split("=", 1) for o in names[0][len(TOOL) + 1 : -1].split(","))
        self.assertEqual(options["version_prefix"], "cli@")
        self.assertEqual(options["bin"], "sentry")
        self.assertEqual(options["asset_pattern"], "sentry-{{os(macos='darwin')}}-{{arch()}}")
        # The mise registry's `sentry` is the v3 Rust tool (aqua getsentry/sentry-cli).
        for name in tools:
            self.assertNotIn("sentry-cli", name)
            self.assertNotEqual(name, "sentry")

    def test_gh36_the_pin_passes_the_governance_version_check(self) -> None:
        import nakama_governance

        for name, value in load("mise.toml")["tools"].items():
            with self.subTest(tool=name):
                self.assertTrue(nakama_governance.exact_tool_version(name, value))

    def test_gh36_ac2_the_lock_names_the_two_binaries(self) -> None:
        entries = [e for e in load("mise.lock")["tools"][TOOL] if e["version"] == sl.PINNED_VERSION]
        platforms = {k: v for e in entries for k, v in e.items() if k.startswith("platforms.")}
        base = f"https://github.com/getsentry/toolkit/releases/download/cli%40{sl.PINNED_VERSION}"
        self.assertEqual(platforms["platforms.linux-x64"]["url"], f"{base}/sentry-linux-x64")
        self.assertEqual(platforms["platforms.macos-arm64"]["url"], f"{base}/sentry-darwin-arm64")
        self.assertEqual(platforms["platforms.linux-x64"]["checksum"], f"sha256:{sl.LINUX_X64_SHA256}")
        self.assertEqual(sl.linux_lock_entry()["url"], f"{base}/sentry-linux-x64")

    def test_gh36_ac2_the_release_was_7_days_old_when_pinned(self) -> None:
        self.assertEqual(sl.RELEASED_AT, dt.datetime(2026, 12, 4, 6, 38, 15, tzinfo=dt.UTC))
        self.assertGreaterEqual(sl.PINNED_AT - sl.RELEASED_AT, dt.timedelta(days=7))


class ServeTest(unittest.TestCase):
    def test_gh36_ac3_the_command_binds_loopback_and_never_opens_the_viewer(self) -> None:
        command = sl.serve_command(8969)
        self.assertEqual(command, ["sentry", "local", "serve", "--host", "127.0.0.1", "--port", "8969"])
        self.assertNotIn("--open", command)
        self.assertNotIn("-o", command)

    def test_gh36_ac3_the_environment_turns_off_telemetry_and_update_checks(self) -> None:
        env = sl.cli_environment({"PATH": "/bin", "DO_NOT_TRACK": "0", "SENTRY_CLI_NO_TELEMETRY": ""})
        self.assertEqual(env["PATH"], "/bin")
        for name in ("SENTRY_CLI_NO_TELEMETRY", "DO_NOT_TRACK", "SENTRY_CLI_NO_UPDATE_CHECK"):
            self.assertEqual(env[name], "1", name)

    def test_gh36_ac3_the_port_comes_from_the_environment(self) -> None:
        self.assertEqual(sl.port_from({}), 8969)
        self.assertEqual(sl.port_from({"ATODE_SENTRY_LOCAL_PORT": "9100"}), 9100)
        for bad in ("0", "65536", "x", ""):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                sl.port_from({"ATODE_SENTRY_LOCAL_PORT": bad})

    def test_gh36_ac3_lines_that_name_the_hosted_viewer_are_hidden(self) -> None:
        self.assertIsNone(sl.visible("Open https://local.sentry.dev/?url=http://localhost:8969/stream"))
        self.assertIsNone(sl.visible("UI: LOCAL.SENTRY.DEV"))
        line = "error StateError: Bad state: boom [atode_server]"
        self.assertEqual(sl.visible(line), line)

    def test_gh36_ac3_the_tasks_run_this_script_and_stay_out_of_verify(self) -> None:
        tasks = load("mise.toml")["tasks"]
        self.assertEqual(tasks["sentry-local"]["run"], "python scripts/sentry_local.py serve")
        self.assertEqual(tasks["sentry-local:egress"]["run"], "python scripts/sentry_local.py egress")
        self.assertNotIn("sentry", " ".join(tasks["verify"]["run"]))


class EgressLogicTest(unittest.TestCase):
    def test_gh36_ac1_an_a_query_gets_a_loopback_answer(self) -> None:
        name, reply = sl.dns_reply(dns_query("o1.ingest.us.sentry.io"))
        self.assertEqual(name, "o1.ingest.us.sentry.io")
        ident, flags, qd, an = struct.unpack("!HHHH", reply[:8])
        self.assertEqual(ident, 0x1234)
        self.assertTrue(flags & 0x8000)
        self.assertEqual((qd, an), (1, 1))
        self.assertEqual(reply[-4:], bytes([127, 0, 0, 2]))

    def test_gh36_ac1_an_aaaa_query_gets_no_answer(self) -> None:
        name, reply = sl.dns_reply(dns_query("registry.npmjs.org", qtype=28))
        self.assertEqual(name, "registry.npmjs.org")
        self.assertEqual(struct.unpack("!H", reply[6:8])[0], 0)

    def test_gh36_ac1_a_bad_packet_is_ignored(self) -> None:
        self.assertEqual(sl.dns_reply(b"\x00\x01"), (None, None))

    def test_gh36_ac1_the_verdict(self) -> None:
        quiet = {"names": [], "connects": [], "received": True}
        loud = {"names": ["o1.ingest.us.sentry.io"], "connects": ["127.0.0.2:443"], "received": True}
        self.assertEqual(sl.verdict(control=loud, checked=quiet), [])
        problems = sl.verdict(control=quiet, checked=quiet)
        self.assertTrue(any("cannot see egress" in p for p in problems), problems)
        problems = sl.verdict(control=loud, checked=loud)
        self.assertTrue(any("o1.ingest.us.sentry.io" in p for p in problems), problems)
        problems = sl.verdict(control=loud, checked={**quiet, "received": False})
        self.assertTrue(any("did not print the test event" in p for p in problems), problems)

    def test_gh36_ac1_the_container_has_no_network_and_a_pinned_image(self) -> None:
        self.assertRegex(sl.EGRESS_IMAGE, r"^python:3\.14\.6-trixie@sha256:[0-9a-f]{64}$")
        command = sl.container_command(Path("/cache/sentry"), Path("/repo/scripts"), seconds=360, opt_out=True)
        joined = " ".join(command)
        self.assertIn("--network none", joined)
        self.assertIn("--platform linux/amd64", joined)
        self.assertIn(sl.EGRESS_IMAGE, command)
        self.assertIn("/cache/sentry:/sentry:ro", joined)
        self.assertIn("/repo/scripts:/probe:ro", joined)
        self.assertEqual(command[-6:], ["python", "-I", "/probe/sentry_local.py", "probe", "360", "opt-out"])
        control = sl.container_command(Path("/c/sentry"), Path("/r/scripts"), seconds=90, opt_out=False)
        self.assertEqual(control[-1], "control")

    def test_gh36_ac1_the_probe_environment(self) -> None:
        on = sl.probe_environment(opt_out=True)
        off = sl.probe_environment(opt_out=False)
        self.assertEqual(on["SENTRY_CLI_NO_TELEMETRY"], "1")
        for name in ("SENTRY_CLI_NO_TELEMETRY", "DO_NOT_TRACK", "SENTRY_CLI_NO_UPDATE_CHECK"):
            self.assertNotIn(name, off)
        self.assertEqual(on["HOME"], off["HOME"])


class CodeSearchTest(unittest.TestCase):
    def test_gh36_ac9_no_sentry_sdk_in_any_pubspec(self) -> None:
        for pubspec in sorted(ROOT.glob("**/pubspec.yaml")):
            if ".dart_tool" in pubspec.parts or "build" in pubspec.parts:
                continue
            text = pubspec.read_text(encoding="utf-8")
            with self.subTest(pubspec=str(pubspec.relative_to(ROOT))):
                self.assertIsNone(re.search(r"^\s+sentry\w*:", text, re.MULTILINE))

    def test_gh36_ac9_no_code_outside_tests_names_sentry_io(self) -> None:
        for source in sorted([*ROOT.glob("apps/**/*.dart"), *ROOT.glob("packages/**/*.dart")]):
            if {"test", ".dart_tool", "build"} & set(source.parts):
                continue
            with self.subTest(source=str(source.relative_to(ROOT))):
                self.assertNotIn("sentry.io", source.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
