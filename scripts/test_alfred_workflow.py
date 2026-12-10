"""Tests for the Alfred workflow (#28): the build, info.plist, and atode.sh.

atode.sh runs against a fake `atode` CLI and a fake `osascript`, so no test
starts Alfred, a browser, a dialog, or the Keychain.
"""

from __future__ import annotations

import hashlib
import json
import os
import platform
import plistlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import tomllib
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps" / "alfred_workflow"
SCRIPT = APP / "atode.sh"
BUILD = ROOT / "scripts" / "alfred_build.py"

# A synthetic token. No server knows it.
TOKEN = "atode_synthetic-alfred-token-0123456789abcdef"

# Records each call: one line of arguments in $FAKE_LOG.args, and what came
# on standard input in $FAKE_LOG.stdin. It answers with $FAKE_OUT on
# standard output, $FAKE_ERR on standard error, and the code $FAKE_EXIT.
FAKE_CLI = """#!/bin/sh
{
  printf 'atode'
  for word in "$@"; do printf ' [%s]' "$word"; done
  printf '\\n'
} >>"$FAKE_LOG.args"
case " $* " in
  *" login "*) cat >>"$FAKE_LOG.stdin" ;;
esac
case " $* " in
  *" alfred sync "*) exit 0 ;;
esac
[ -z "${FAKE_OUT:-}" ] || printf '%s\\n' "$FAKE_OUT"
[ -z "${FAKE_ERR:-}" ] || printf '%s\\n' "$FAKE_ERR" >&2
exit "${FAKE_EXIT:-0}"
"""

# The dialog gives $FAKE_PASTED, or fails as "Cancel" does. The tab script
# gives $FAKE_TAB.
FAKE_OSASCRIPT = """#!/bin/sh
{
  printf 'osascript'
  for word in "$@"; do printf ' [%s]' "$word"; done
  printf '\\n'
} >>"$FAKE_LOG.args"
if [ "$1" = "-l" ]; then
  [ "${FAKE_TAB_FAILS:-}" = 1 ] && exit 1
  printf '%s\\n' "${FAKE_TAB:-{\\}}"
  exit 0
fi
cat >>"$FAKE_LOG.applescript"
[ "${FAKE_CANCEL:-}" = 1 ] && exit 1
printf '%s\\n' "${FAKE_PASTED:-}"
"""


def load_plist() -> dict:
    with (APP / "info.plist").open("rb") as file:
        return plistlib.load(file)


def scripts_of(plist: dict) -> list[str]:
    return [obj["config"]["script"] for obj in plist["objects"] if "script" in obj["config"]]


class BuildTest(unittest.TestCase):
    def build(self, out: Path) -> Path:
        result = subprocess.run(
            [sys.executable, str(BUILD)],
            env={**os.environ, "ATODE_ALFRED_OUT": str(out)},
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        files = list(out.glob("*.alfredworkflow"))
        self.assertEqual(len(files), 1)
        return files[0]

    def test_gh28_ac1_the_file_holds_the_workflow_and_no_binary(self) -> None:
        version = json.loads((APP / "workflow.json").read_text(encoding="utf-8"))["version"]
        with tempfile.TemporaryDirectory() as temp:
            target = self.build(Path(temp))
            self.assertEqual(target.name, f"Atode-{version}.alfredworkflow")
            with zipfile.ZipFile(target) as archive:
                self.assertEqual(
                    sorted(archive.namelist()), ["atode.sh", "front_tab.js", "icon.png", "info.plist"]
                )
                self.assertEqual(plistlib.loads(archive.read("info.plist"))["version"], version)
                self.assertEqual(archive.read("atode.sh"), SCRIPT.read_bytes())
                self.assertEqual(archive.read("icon.png")[:8], b"\x89PNG\r\n\x1a\n")
                mode = archive.getinfo("atode.sh").external_attr >> 16
                self.assertTrue(mode & stat.S_IXUSR, "Alfred must be able to run atode.sh")
                self.assertFalse((archive.getinfo("info.plist").external_attr >> 16) & stat.S_IXUSR)
            sums = (Path(temp) / "SHA256SUMS").read_text(encoding="utf-8")
            self.assertEqual(sums, f"{hashlib.sha256(target.read_bytes()).hexdigest()}  {target.name}\n")

    def test_gh28_ac1_two_builds_give_the_same_file(self) -> None:
        with tempfile.TemporaryDirectory() as first, tempfile.TemporaryDirectory() as second:
            self.assertEqual(self.build(Path(first)).read_bytes(), self.build(Path(second)).read_bytes())

    def test_gh28_ac1_a_new_build_removes_the_file_of_another_version(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            old = Path(temp) / "Atode-0.0.1.alfredworkflow"
            old.write_bytes(b"old")
            keep = Path(temp) / "notes.txt"
            keep.write_text("keep", encoding="utf-8")
            self.build(Path(temp))
            self.assertFalse(old.exists())
            self.assertTrue(keep.exists())

    def test_gh28_ac1_the_versions_agree(self) -> None:
        version = json.loads((APP / "workflow.json").read_text(encoding="utf-8"))["version"]
        self.assertRegex(version, r"^\d+\.\d+\.\d+$")
        self.assertEqual(load_plist()["version"], version)

    def test_gh28_ac1_the_release_component_names_the_build(self) -> None:
        component = tomllib.loads((ROOT / "releases.toml").read_text(encoding="utf-8"))["components"]["alfred"]
        self.assertEqual(component["tag_prefix"], "alfred-v")
        self.assertEqual(component["version_files"], ["apps/alfred_workflow/workflow.json"])
        self.assertEqual(component["build"], "alfred:build")
        self.assertIn("build/alfred/Atode-*.alfredworkflow", component["assets"])
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        self.assertEqual(tasks["alfred:build"]["run"], "python scripts/alfred_build.py")

    @unittest.skipUnless(shutil.which("plutil"), "plutil is a macOS tool")
    def test_gh28_ac1_plutil_accepts_the_plist(self) -> None:
        result = subprocess.run(["plutil", "-lint", str(APP / "info.plist")], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stdout)

    @unittest.skipUnless(platform.system() == "Darwin", "osacompile is a macOS tool")
    def test_gh28_ac7_the_tab_script_compiles(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = subprocess.run(
                ["osacompile", "-l", "JavaScript", "-o", f"{temp}/tab.scpt", str(APP / "front_tab.js")],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)


class PlistTest(unittest.TestCase):
    def setUp(self) -> None:
        self.plist = load_plist()
        self.objects = {obj["uid"]: obj for obj in self.plist["objects"]}

    def test_gh28_ac2_every_script_is_one_call_of_atode_sh(self) -> None:
        scripts = scripts_of(self.plist)
        self.assertEqual(
            sorted(scripts),
            ['./atode.sh act "$1"', "./atode.sh login", "./atode.sh logout", './atode.sh save "$1"', './atode.sh search "$1"'],
        )
        for obj in self.plist["objects"]:
            if "script" in obj["config"]:
                # The words come as arguments, never inside the script text.
                self.assertEqual(obj["config"]["scriptargtype"], 1)
                self.assertNotIn("{query}", obj["config"]["script"])

    def test_gh28_ac2_the_script_uses_the_profile_alfred(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("profile=${atode_profile:-alfred}", text)
        # Each line that runs the CLI adds the profile.
        runs = re.findall(r'^\s*\(?"\$cli" .*$', text, re.MULTILINE)
        self.assertEqual(len(runs), 2)
        for line in runs:
            self.assertIn('"$cli" --profile "$profile" "$@"', line)

    def test_the_keywords_come_from_the_configuration(self) -> None:
        keywords = sorted(obj["config"]["keyword"] for obj in self.plist["objects"] if "keyword" in obj["config"])
        self.assertEqual(keywords, ["atode-login", "atode-logout", "{var:save_keyword}", "{var:search_keyword}"])
        defaults = {entry["variable"]: entry["config"]["default"] for entry in self.plist["userconfigurationconfig"]}
        self.assertEqual(
            defaults,
            {
                "save_keyword": "asave",
                "search_keyword": "atode",
                "server_url": "https://atode.nakamadevs.com/",
                "atode_path": "",
            },
        )

    def test_every_connection_ends_at_an_object(self) -> None:
        for source, targets in self.plist["connections"].items():
            self.assertIn(source, self.objects)
            for target in targets:
                self.assertIn(target["destinationuid"], self.objects)
        self.assertEqual(set(self.plist["uidata"]), set(self.objects))

    def test_gh28_ac3_enter_cmd_enter_and_alt_enter_reach_the_action(self) -> None:
        search = next(obj for obj in self.plist["objects"] if obj["type"] == "alfred.workflow.input.scriptfilter")
        act = next(obj for obj in self.plist["objects"] if obj["config"].get("script") == './atode.sh act "$1"')
        targets = self.plist["connections"][search["uid"]]
        self.assertEqual({target["destinationuid"] for target in targets}, {act["uid"]})
        # 1048576 is Cmd and 524288 is Alt in an Alfred connection.
        self.assertEqual(sorted(target["modifiers"] for target in targets), [0, 524288, 1048576])
        # Alfred does not filter or reorder: the CLI does.
        self.assertFalse(search["config"]["alfredfiltersresults"])

    def test_each_script_output_goes_to_the_one_notification(self) -> None:
        notes = [obj for obj in self.plist["objects"] if obj["type"] == "alfred.workflow.output.notification"]
        self.assertEqual(len(notes), 1)
        # No text gives no notification, as for an opened link.
        self.assertTrue(notes[0]["config"]["onlyshowifquerypopulated"])
        for obj in self.plist["objects"]:
            if obj["type"] == "alfred.workflow.action.script":
                targets = [target["destinationuid"] for target in self.plist["connections"][obj["uid"]]]
                self.assertEqual(targets, [notes[0]["uid"]])

    def test_gh28_ac12_no_file_of_the_workflow_holds_a_token_or_a_place_for_one(self) -> None:
        for path in sorted(APP.iterdir()):
            text = path.read_text(encoding="utf-8")
            self.assertIsNone(re.search(r"atode_[A-Za-z0-9_-]{20,}", text), path.name)
        variables = {entry["variable"] for entry in self.plist["userconfigurationconfig"]}
        self.assertFalse({name for name in variables if "token" in name.lower()})
        self.assertNotIn("variables", self.plist)


class ScriptTest(unittest.TestCase):
    """atode.sh against a fake CLI."""

    def setUp(self) -> None:
        self.temp = Path(tempfile.mkdtemp(prefix="atode-alfred-"))
        self.addCleanup(self.remove_temp)
        self.bin = self.temp / "bin"
        self.bin.mkdir()
        self.cli = self.temp / "cli" / "atode"
        self.cli.parent.mkdir()
        self.write(self.cli, FAKE_CLI)
        self.write(self.bin / "osascript", FAKE_OSASCRIPT)
        self.log = self.temp / "log"
        # A copy, as in an installed workflow: the script finds front_tab.js
        # next to itself.
        self.folder = self.temp / "workflow"
        self.folder.mkdir()
        shutil.copy(SCRIPT, self.folder / "atode.sh")
        shutil.copy(APP / "front_tab.js", self.folder / "front_tab.js")

    def remove_temp(self) -> None:
        # A background sync that the script started can still write its
        # line to the log. Try again until the folder is gone.
        end = time.monotonic() + 15
        while True:
            try:
                shutil.rmtree(self.temp)
                return
            except FileNotFoundError:
                return
            except OSError:
                if time.monotonic() > end:
                    raise
                time.sleep(0.1)

    @staticmethod
    def write(path: Path, text: str) -> None:
        path.write_text(text, encoding="utf-8")
        path.chmod(0o755)

    def run_script(self, *arguments: str, **env: str) -> subprocess.CompletedProcess[str]:
        base = {
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "HOME": str(self.temp / "home"),
            "FAKE_LOG": str(self.log),
            "atode_path": str(self.cli),
        }
        base.update(env)
        result = subprocess.run(
            ["./atode.sh", *arguments],
            cwd=self.folder,
            env={key: value for key, value in base.items() if value is not None},
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        self.assertNotIn(TOKEN, result.stdout + result.stderr)
        return result

    def calls(self, wait_for: str | None = None) -> list[str]:
        path = Path(f"{self.log}.args")
        end = time.monotonic() + 10
        while True:
            lines = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
            if wait_for is None or any(wait_for in line for line in lines) or time.monotonic() > end:
                return lines
            time.sleep(0.05)

    def test_gh28_ac2_every_call_has_the_profile_alfred(self) -> None:
        self.run_script("search", "dart", FAKE_OUT='{"items":[]}')
        self.run_script("save", "https://a.example/")
        self.run_script("act", "https://a.example/", action="read")
        self.run_script("act", "https://a.example/", action="archive")
        self.run_script("act", "https://a.example/", action="open")
        self.run_script("login", FAKE_PASTED=TOKEN)
        self.run_script("logout")
        calls = [line for line in self.calls("[sync]") if line.startswith("atode")]
        self.assertGreaterEqual(len(calls), 8)
        for line in calls:
            self.assertTrue(line.startswith("atode [--profile] [alfred] "), line)

    def test_gh28_ac3_search_prints_what_the_cli_prints(self) -> None:
        document = '{"skipknowledge":true,"items":[{"title":"A"}]}'
        result = self.run_script("search", "two words", FAKE_OUT=document)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout, document + "\n")
        self.assertIn("atode [--profile] [alfred] [alfred] [search] [--] [two words]", self.calls())

    def test_gh28_ac3_search_words_are_never_options_or_shell_text(self) -> None:
        marker = self.temp / "made-by-injection"
        for words in ["--help", "-x", f"$(touch {marker})", f"`touch {marker}`", f'"; touch {marker}; "', "a'b"]:
            self.run_script("search", words, FAKE_OUT='{"items":[]}')
            self.assertIn(f"atode [--profile] [alfred] [alfred] [search] [--] [{words}]", self.calls())
        self.assertFalse(marker.exists())

    def test_gh28_ac6_search_starts_the_background_sync_and_does_not_wait(self) -> None:
        self.write(
            self.cli,
            FAKE_CLI.replace('*" alfred sync "*) exit 0 ;;', '*" alfred sync "*) sleep 3; echo done >>"$FAKE_LOG.synced"; exit 0 ;;'),
        )
        # /bin/sh is bash on macOS and dash on Debian. The two differ in
        # how a background command gets its redirections.
        shells = [shell for shell in ("/bin/sh", "/bin/bash", "/bin/dash") if os.path.exists(shell)]
        for shell in shells:
            with self.subTest(shell=shell):
                Path(f"{self.log}.args").unlink(missing_ok=True)
                start = time.monotonic()
                result = subprocess.run(
                    [shell, "./atode.sh", "search", "dart"],
                    cwd=self.folder,
                    env={
                        "PATH": f"{self.bin}:/usr/bin:/bin",
                        "HOME": str(self.temp / "home"),
                        "FAKE_LOG": str(self.log),
                        "FAKE_OUT": '{"items":[]}',
                        "atode_path": str(self.cli),
                    },
                    capture_output=True,
                    text=True,
                    timeout=30,
                    check=False,
                )
                self.assertLess(time.monotonic() - start, 2.5, "the search waited for the sync")
                self.assertEqual(result.stdout, '{"items":[]}\n')
                self.assertIn("atode [--profile] [alfred] [alfred] [sync]", self.calls("[sync]"))

    def test_search_with_no_cli_says_to_install_it(self) -> None:
        result = self.run_script("search", "dart", atode_path=str(self.temp / "missing"))
        self.assertEqual(result.returncode, 0)
        items = json.loads(result.stdout)["items"]
        self.assertEqual(items[0]["title"], "Install the atode CLI")
        self.assertFalse(items[0]["valid"])

    def test_search_with_an_old_cli_says_to_update_it(self) -> None:
        # An old CLI knows no "alfred" command: each call of it fails.
        self.write(self.cli, '#!/bin/sh\necho "atode: that is not a command." >&2\nexit 1\n')
        result = self.run_script("search", "dart")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stderr, "")
        self.assertEqual(json.loads(result.stdout)["items"][0]["title"], "Update the atode CLI")

    def test_a_search_that_fails_in_a_current_cli_does_not_say_update(self) -> None:
        # The search fails, and "alfred sync" works: the CLI is not old.
        self.write(self.cli, FAKE_CLI.replace('exit "${FAKE_EXIT:-0}"', 'case " $* " in *" search "*) exit 70 ;; esac\nexit 0'))
        result = self.run_script("search", "dart")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(json.loads(result.stdout)["items"][0]["title"], "Atode failed")

    def test_gh28_ac8_a_save_with_an_old_cli_says_to_update_it(self) -> None:
        result = self.run_script("save", "https://a.example/", FAKE_EXIT="1", FAKE_ERR='atode: that is not a command.\nRun "atode --help" for the commands.')
        self.assertEqual(result.stdout, "Update the atode CLI: this workflow needs atode 0.4.0 or later.\n")

    def test_the_cli_is_found_in_the_usual_folders(self) -> None:
        home = self.temp / "home"
        (home / ".local" / "bin").mkdir(parents=True)
        self.write(home / ".local" / "bin" / "atode", FAKE_CLI)
        result = self.run_script("search", "dart", atode_path="", FAKE_OUT='{"items":[]}')
        self.assertEqual(result.stdout, '{"items":[]}\n')

    def test_a_path_that_starts_with_a_tilde_is_in_the_home_folder(self) -> None:
        home = self.temp / "home"
        (home / "tools").mkdir(parents=True)
        self.write(home / "tools" / "atode", FAKE_CLI)
        result = self.run_script("search", "dart", atode_path="~/tools/atode", FAKE_OUT='{"items":[]}')
        self.assertEqual(result.stdout, '{"items":[]}\n')

    def test_each_action_with_no_cli_says_so(self) -> None:
        for arguments in (["save"], ["act", "https://a.example/"], ["login"], ["logout"]):
            result = self.run_script(*arguments, atode_path=str(self.temp / "missing"))
            self.assertEqual(result.returncode, 0)
            self.assertIn("did not find the atode CLI", result.stdout)

    def test_gh28_ac8_save_with_a_url_does_not_read_the_browser(self) -> None:
        result = self.run_script("save", "https://a.example/x", FAKE_OUT="Saved")
        self.assertEqual(result.stdout, "Saved\n")
        self.assertEqual(
            self.calls(),
            ["atode [--profile] [alfred] [alfred] [save] [--front-tab] [{}] [--] [https://a.example/x]"],
        )

    def test_gh28_ac8_save_with_no_url_gives_the_frontmost_tab_to_the_cli(self) -> None:
        tab = '{"url":"https://b.example/","title":"B \\"page\\" $HOME"}'
        result = self.run_script("save", "", FAKE_OUT="Saved", FAKE_TAB=tab)
        self.assertEqual(result.stdout, "Saved\n")
        calls = self.calls()
        self.assertEqual(calls[0], f"osascript [-l] [JavaScript] [{self.folder.resolve()}/front_tab.js]")
        self.assertEqual(calls[1], f"atode [--profile] [alfred] [alfred] [save] [--front-tab] [{tab}] [--] []")

    def test_gh28_ac8_a_tab_script_that_fails_is_no_tab(self) -> None:
        self.run_script("save", FAKE_TAB_FAILS="1")
        self.assertIn("[--front-tab] [{}] [--] []", self.calls()[-1])

    def test_gh28_ac8_a_save_that_fails_shows_the_message_of_the_cli(self) -> None:
        result = self.run_script("save", "https://a.example/", FAKE_EXIT="70", FAKE_ERR="atode failed (FileSystemException).")
        self.assertEqual(result.stdout, "atode failed (FileSystemException).\n")

    def test_enter_opens_the_link_and_shows_no_notification(self) -> None:
        result = self.run_script("act", "https://a.example/x", action="open", FAKE_OUT="Opened https://a.example/x")
        self.assertEqual(result.stdout, "")
        self.assertEqual(self.calls(), ["atode [--profile] [alfred] [open] [--] [https://a.example/x]"])
        # With no variable, Enter opens.
        self.run_script("act", "https://a.example/y", FAKE_OUT="Opened")
        self.assertEqual(self.calls()[-1], "atode [--profile] [alfred] [open] [--] [https://a.example/y]")

    def test_an_open_that_fails_shows_the_message(self) -> None:
        result = self.run_script("act", "https://a.example/x", action="open", FAKE_EXIT="4", FAKE_ERR="No link matches that ref or URL.")
        self.assertEqual(result.stdout, "No link matches that ref or URL.\n")

    def test_gh28_ac3_cmd_enter_marks_read_and_alt_enter_archives(self) -> None:
        read = self.run_script("act", "https://a.example/x", action="read", FAKE_OUT="Marked read: 1a2b  T. Synced.")
        self.assertEqual(read.stdout, "Marked as read\n")
        archived = self.run_script("act", "https://a.example/x", action="archive")
        self.assertEqual(archived.stdout, "Archived\n")
        self.assertEqual(
            self.calls(),
            [
                "atode [--profile] [alfred] [read] [--] [https://a.example/x]",
                "atode [--profile] [alfred] [archive] [--] [https://a.example/x]",
            ],
        )
        failed = self.run_script("act", "https://a.example/x", action="read", FAKE_EXIT="4", FAKE_ERR="No link matches that ref or URL.")
        self.assertEqual(failed.stdout, "No link matches that ref or URL.\n")

    def test_an_unknown_action_runs_nothing(self) -> None:
        result = self.run_script("act", "https://a.example/x", action="delete-all")
        self.assertEqual(result.stdout, "Atode does not know that action.\n")
        self.assertEqual(self.calls(), [])

    def test_gh28_ac9_login_gives_the_token_to_the_cli_on_standard_input(self) -> None:
        result = self.run_script("login", FAKE_PASTED=TOKEN, server_url="https://atode.example/")
        self.assertEqual(result.stdout, "Signed in to Atode\n")
        self.assertEqual(Path(f"{self.log}.stdin").read_text(encoding="utf-8"), TOKEN + "\n")
        calls = self.calls("[sync]")
        self.assertEqual(calls[0], "osascript [-] [https://atode.example/]")
        self.assertEqual(calls[1], "atode [--profile] [alfred] [login] [--token] [--server] [https://atode.example/]")
        # The first sync fills the local copy.
        self.assertEqual(calls[2], "atode [--profile] [alfred] [sync]")

    def test_gh28_ac12_the_token_is_in_no_argument_and_no_output(self) -> None:
        result = self.run_script("login", FAKE_PASTED=TOKEN, FAKE_OUT="Signed in on https://x/. The token is in the Keychain.")
        self.assertNotIn(TOKEN, result.stdout + result.stderr)
        self.assertNotIn(TOKEN, "\n".join(self.calls("[sync]")))
        # The dialog hides the text, and its script holds no token.
        applescript = Path(f"{self.log}.applescript").read_text(encoding="utf-8")
        self.assertIn("with hidden answer", applescript)
        self.assertNotIn(TOKEN, applescript)

    def test_gh28_ac9_the_login_from_a_search_result_is_the_same_login(self) -> None:
        result = self.run_script("act", "", action="login", FAKE_PASTED=TOKEN)
        self.assertEqual(result.stdout, "Signed in to Atode\n")
        self.assertEqual(Path(f"{self.log}.stdin").read_text(encoding="utf-8"), TOKEN + "\n")

    def test_gh28_ac9_the_default_server_is_production(self) -> None:
        self.run_script("login", FAKE_PASTED=TOKEN)
        self.assertIn("[--server] [https://atode.nakamadevs.com/]", self.calls()[1])

    def test_gh28_ac9_a_server_url_cannot_change_the_dialog_script(self) -> None:
        self.run_script("login", FAKE_PASTED=TOKEN, server_url='https://x/" & (do shell script "id") & "')
        applescript = Path(f"{self.log}.applescript").read_text(encoding="utf-8")
        self.assertNotIn("do shell script", applescript)

    def test_gh28_ac9_cancel_and_an_empty_answer_call_no_cli(self) -> None:
        cancelled = self.run_script("login", FAKE_CANCEL="1")
        self.assertEqual(cancelled.stdout, "Sign-in cancelled\n")
        empty = self.run_script("login", FAKE_PASTED="")
        self.assertEqual(empty.stdout, "No token was pasted\n")
        self.assertFalse([line for line in self.calls() if line.startswith("atode")])

    def test_gh28_ac9_a_refused_token_shows_the_message_of_the_cli(self) -> None:
        result = self.run_script("login", FAKE_PASTED=TOKEN, FAKE_EXIT="2", FAKE_ERR="The server refused the token.")
        self.assertEqual(result.stdout, "The server refused the token.\n")
        self.assertFalse([line for line in self.calls() if "[sync]" in line])

    def test_gh28_ac12_a_cli_that_prints_the_token_is_not_repeated(self) -> None:
        # The real CLI never does this. The script still guards the text.
        result = subprocess.run(
            ["./atode.sh", "login"],
            cwd=self.folder,
            env={
                "PATH": f"{self.bin}:/usr/bin:/bin",
                "HOME": str(self.temp / "home"),
                "FAKE_LOG": str(self.log),
                "atode_path": str(self.cli),
                "FAKE_PASTED": TOKEN,
                "FAKE_EXIT": "2",
                "FAKE_ERR": f"bad token {TOKEN}",
            },
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        self.assertEqual(result.stdout, "The sign-in failed.\n")
        self.assertNotIn(TOKEN, result.stderr)

    def test_logout_deletes_the_token_through_the_cli(self) -> None:
        result = self.run_script("logout")
        self.assertIn("Signed out of Atode", result.stdout)
        self.assertEqual(self.calls(), ["atode [--profile] [alfred] [logout]"])
        failed = self.run_script("logout", FAKE_EXIT="2")
        self.assertEqual(failed.stdout, "Atode could not delete the token.\n")

    def test_another_profile_is_for_tests_only(self) -> None:
        self.run_script("logout", atode_profile="e2e-1234")
        self.assertEqual(self.calls(), ["atode [--profile] [e2e-1234] [logout]"])
        variables = {entry["variable"] for entry in load_plist()["userconfigurationconfig"]}
        self.assertNotIn("atode_profile", variables)

    def test_no_action_is_an_error(self) -> None:
        self.assertEqual(self.run_script().returncode, 1)
        self.assertEqual(self.run_script("dance").returncode, 1)


if __name__ == "__main__":
    unittest.main()
