"""Tests for the Aspire development stack (GH-35). Run with `mise run scripts:test`.

These tests read files and call pure functions of scripts/dev_stack.py. They
start no process and need no Aspire, Node, or Docker. `mise run dev:check`
proves the running stack.
"""

from __future__ import annotations

import json
import os
import re
import socket
import stat
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import dev_stack  # noqa: E402

APPHOST = ROOT / "apphost"
DEV_TASKS = {
    "dev": "python scripts/dev_stack.py start",
    "dev:status": "python scripts/dev_stack.py status",
    "dev:stop": "python scripts/dev_stack.py stop",
    "dev:check": "python scripts/dev_stack.py check",
    "dev:aspire": "python scripts/dev_stack.py aspire",
}


def mise() -> dict:
    return tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))


class PinsTest(unittest.TestCase):
    def test_gh35_ac1_aspire_and_node_are_pinned(self) -> None:
        tools = mise()["tools"]
        self.assertEqual(tools["aspire"], "17.0.0")
        self.assertRegex(tools["node"], r"^\d+\.\d+\.\d+$")

    def test_gh35_ac1_hosting_packages_match_the_cli(self) -> None:
        config = json.loads((APPHOST / "aspire.config.json").read_text(encoding="utf-8"))
        version = mise()["tools"]["aspire"]
        self.assertEqual(config["sdk"]["version"], version)
        self.assertEqual(
            config["packages"],
            {"Aspire.Hosting.JavaScript": version, "Aspire.Hosting.PostgreSQL": version},
        )
        self.assertEqual(config["appHost"], {"path": "apphost.mts", "language": "typescript/nodejs"})

    def test_gh35_ac1_npm_packages_have_exact_versions(self) -> None:
        package = json.loads((APPHOST / "package.json").read_text(encoding="utf-8"))
        for group in ("dependencies", "devDependencies"):
            for name, version in package[group].items():
                with self.subTest(package=name):
                    self.assertRegex(version, r"^\d+\.\d+\.\d+$")

    def test_gh35_ac1_lockfile_has_an_integrity_hash_for_every_package(self) -> None:
        packages = dev_stack.locked_packages(ROOT)
        self.assertGreater(len(packages), 3)
        for name, entry in packages.items():
            with self.subTest(package=name):
                self.assertRegex(entry.get("integrity", ""), r"^sha512-")
                self.assertTrue(entry.get("resolved", "").startswith("https://registry.npmjs.org/"))

    def test_gh35_ac1_every_npm_package_is_outside_the_quarantine(self) -> None:
        ages = json.loads((APPHOST / "package-ages.json").read_text(encoding="utf-8"))
        self.assertEqual(sorted(ages["packages"]), sorted(dev_stack.locked_packages(ROOT)))
        self.assertEqual(dev_stack.young_packages(ages), [])

    def test_gh35_ac1_young_packages_names_a_package_inside_the_quarantine(self) -> None:
        ages = {"checked_on": "2026-12-09", "packages": {"old@1.0.0": "2026-12-02", "young@1.0.0": "2026-12-03"}}
        self.assertEqual(dev_stack.young_packages(ages), ["young@1.0.0 (2026-12-03)"])

    def test_gh35_ac1_npm_runs_no_install_script(self) -> None:
        npmrc = (APPHOST / ".npmrc").read_text(encoding="utf-8").splitlines()
        for line in ("ignore-scripts=true", "audit=false", "fund=false", "update-notifier=false"):
            self.assertIn(line, npmrc)


class TelemetryTest(unittest.TestCase):
    def test_gh35_ac3_every_dev_task_runs_the_script(self) -> None:
        tasks = mise()["tasks"]
        for name, run in DEV_TASKS.items():
            with self.subTest(task=name):
                self.assertEqual(tasks[name]["run"], run)
        others = [n for n in tasks if n.startswith("dev") and n not in DEV_TASKS]
        self.assertEqual(others, [], "a new dev task must go through scripts/dev_stack.py")

    def test_gh35_ac3_the_environment_turns_telemetry_off(self) -> None:
        # A developer's own setting must not turn it on again.
        base = {"ASPIRE_CLI_TELEMETRY_OPTOUT": "false", "ASPIRE_DASHBOARD_TELEMETRY_OPTOUT": "0", "PATH": "/bin"}
        env = dev_stack.stack_environment(ROOT, base)
        self.assertEqual(env["ASPIRE_CLI_TELEMETRY_OPTOUT"], "true")
        self.assertEqual(env["ASPIRE_DASHBOARD_TELEMETRY_OPTOUT"], "true")
        self.assertEqual(env["DOTNET_CLI_TELEMETRY_OPTOUT"], "1")
        self.assertEqual(env["ASPIRE_VERSION_CHECK_DISABLED"], "true")
        self.assertEqual(env["PATH"], "/bin")

    def test_gh35_ac3_the_environment_holds_no_git_variable_and_no_token(self) -> None:
        env = dev_stack.stack_environment(ROOT, {"GIT_DIR": "/x/.git", "GIT_INDEX_FILE": "i", "HOME": "/h"})
        self.assertEqual([k for k in env if k.startswith("GIT_")], [])
        self.assertNotIn("ATODE_DEV_API_TOKEN", env)

    def test_gh35_ac3_the_script_starts_aspire_in_one_place_only(self) -> None:
        source = (ROOT / "scripts" / "dev_stack.py").read_text(encoding="utf-8")
        # aspire(), the version check, and the `aspire` command: each with stack_environment().
        self.assertEqual(len(re.findall(r'\["aspire",', source)), 3)
        for call in re.findall(r'\["aspire",[^\n]*\n(?:[^\n]*\n){0,3}', source):
            self.assertRegex(call, r"env=(env|stack_environment\(ROOT\))")
        self.assertNotIn("os.system", source)
        self.assertNotIn("shell=True", source)

    def test_gh35_ac3_the_cli_update_check_is_off(self) -> None:
        config = json.loads((APPHOST / "aspire.config.json").read_text(encoding="utf-8"))
        self.assertEqual(config["features"]["updateNotificationsEnabled"], "false")

    def test_gh35_ac3_opt_outs_missing_reads_ps_output(self) -> None:
        every = "aspire run PATH=/bin " + " ".join(f"{k}={v}" for k, v in dev_stack.TELEMETRY_OFF.items())
        self.assertEqual(dev_stack.opt_outs_missing(every), [])
        self.assertEqual(
            dev_stack.opt_outs_missing(every.replace("ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=true", "ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=false")),
            ["ASPIRE_DASHBOARD_TELEMETRY_OPTOUT"],
        )
        self.assertEqual(len(dev_stack.opt_outs_missing("dcp PATH=/bin")), 4)

    def test_gh35_ac3_an_environment_that_ps_cannot_read_is_not_a_finding(self) -> None:
        # npm changes its process title, and ps then shows no environment.
        self.assertIsNone(dev_stack.opt_outs_missing("npm exec tsx --tsconfig tsconfig.apphost.json apphost.mts"))

    def test_gh35_ac3_non_loopback_peers_finds_a_remote_address(self) -> None:
        output = "\n".join(
            [
                "COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME",
                "Aspire.D 1 u 10u IPv4 0x1 0t0 TCP 127.0.0.1:59143 (LISTEN)",
                "Aspire.D 1 u 11u IPv6 0x2 0t0 TCP [::1]:59143->[::1]:60000 (ESTABLISHED)",
                "Aspire.D 1 u 12u IPv4 0x3 0t0 TCP 127.0.0.1:60001->127.0.0.1:59200 (ESTABLISHED)",
                "Aspire.D 1 u 13u IPv4 0x4 0t0 TCP *:18888 (LISTEN)",
                "Aspire.D 1 u 14u IPv4 0x5 0t0 TCP 192.168.1.5:60002->20.50.80.1:443 (ESTABLISHED)",
                "Aspire.D 1 u 15u IPv6 0x6 0t0 TCP [2001:db8::1]:60003->[2603:1030::5]:443 (ESTABLISHED)",
            ]
        )
        self.assertEqual(dev_stack.non_loopback_peers(output), ["20.50.80.1:443", "[2603:1030::5]:443"])
        self.assertEqual(dev_stack.non_loopback_peers(""), [])


class CheckHelpersTest(unittest.TestCase):
    def test_gh35_loopback_only_refuses_a_wildcard_address(self) -> None:
        self.assertTrue(dev_stack.loopback_only("127.0.0.1:32769->5432/tcp"))
        self.assertTrue(dev_stack.loopback_only("127.0.0.1:1->5432/tcp, [::1]:1->5432/tcp"))
        for ports in ("0.0.0.0:32769->5432/tcp", ":::32769->5432/tcp", "[::]:1->5432/tcp", "127.0.0.1:1->5432/tcp, :::1->5432/tcp", "5432/tcp", ""):
            with self.subTest(ports=ports):
                self.assertFalse(dev_stack.loopback_only(ports))

    def test_gh35_ac6_span_leaks_finds_a_secret_and_a_query(self) -> None:
        clean = [{"name": "link.list", "attributes": {"url.path": "/link", "rpc.method": "list"}, "dashboardUrl": "https://localhost:1/traces/detail/a?spanId=b"}]
        self.assertEqual(dev_stack.span_leaks(clean, ["tok-en-value"]), [])
        bad = [{"name": "GET /", "attributes": {"url.full": "/x?auth=1", "h": "Bearer Tok-En-Value"}}]
        self.assertEqual(dev_stack.span_leaks(bad, ["tok-en-value"]), ["a secret", "bearer", "?"])

    def test_gh35_free_port_gives_a_port(self) -> None:
        self.assertTrue(1024 <= dev_stack.free_port() <= 65535)


class AppHostTest(unittest.TestCase):
    def setUp(self) -> None:
        self.apphost = (APPHOST / "apphost.mts").read_text(encoding="utf-8")

    def test_gh35_ac4_postgres_is_the_image_of_server_db_up(self) -> None:
        script = (ROOT / "scripts" / "server-db-up.sh").read_text(encoding="utf-8")
        match = re.search(r"^image=postgres:(\S+)@sha256:([0-9a-f]{64})$", script, re.MULTILINE)
        self.assertIsNotNone(match)
        tag, digest = match.groups()
        self.assertIn(f"const postgresTag = '{tag}';", self.apphost)
        self.assertIn(f"'{digest}'", self.apphost)
        self.assertIn(".withImageTag(postgresTag)", self.apphost)
        self.assertIn(".withImageSHA256(postgresSha256)", self.apphost)
        self.assertNotIn("latest", self.apphost)

    def test_gh35_ac5_the_volume_has_the_stack_name(self) -> None:
        # The data path of the Postgres 17 image. Aspire's withDataVolume()
        # mounts one level up, and the data then goes to a volume with no name.
        script = (ROOT / "scripts" / "server-db-up.sh").read_text(encoding="utf-8")
        self.assertIn("atode-postgres-data:/var/lib/postgresql/data", script)
        self.assertIn("const postgresDataPath = '/var/lib/postgresql/data';", self.apphost)
        self.assertIn(".withVolume(postgresDataPath, { name: `${stack}-postgres` })", self.apphost)
        self.assertNotIn(".withDataVolume(", self.apphost)
        self.assertEqual(dev_stack.volume_name(ROOT), f"{dev_stack.stack_name(ROOT)}-postgres")

    def test_gh35_ac6_the_server_gets_the_otlp_http_json_exporter(self) -> None:
        self.assertIn(".withOtlpExporter({ protocol: OtlpProtocol.HttpJson })", self.apphost)
        source = (ROOT / "scripts" / "dev_stack.py").read_text(encoding="utf-8")
        self.assertIn('OTLP_HTTP_VARIABLE = "ASPIRE_DASHBOARD_OTLP_HTTP_ENDPOINT_URL"', source)
        self.assertIn('OTLP_HTTP_VARIABLE: f"https://localhost:{free_port()}"', source)

    def test_gh48_ac5_the_server_ports_come_from_the_script(self) -> None:
        # Fixed ports (GH48-AC5); scripts/dev_stack.py chooses them, and
        # each stack of `dev:check` gets its own (GH35-AC5).
        self.assertIn("required('ATODE_DEV_PORT', /^[0-9]+$/)", self.apphost)
        self.assertIn("required('ATODE_DEV_ADMIN_PORT', /^[0-9]+$/)", self.apphost)
        self.assertIn("env: 'SERVERPOD_API_SERVER_PORT', isProxied: false", self.apphost)
        self.assertIn("name: 'admin', env: 'SERVERPOD_WEB_SERVER_PORT', isProxied: false", self.apphost)
        self.assertIn("server.getEndpoint('admin')", self.apphost)
        self.assertIn("'SERVERPOD_WEB_SERVER_PUBLIC_PORT'", self.apphost)

    def test_gh48_ac1_the_stack_builds_and_serves_the_admin_app(self) -> None:
        self.assertIn("addExecutable('admin-build', 'sh', root, [", self.apphost)
        self.assertIn("'scripts/admin-build.sh'", self.apphost)
        self.assertIn(".waitForCompletion(adminBuild)", self.apphost)
        self.assertIn("'ATODE_ADMIN_DIR', path.join(root, 'build', 'admin')", self.apphost)

    def test_gh48_ac2_the_server_signs_in_through_the_stub_github(self) -> None:
        self.assertIn("addExecutable('github', 'dart', path.join(root, 'e2e')", self.apphost)
        self.assertIn("'bin/dev_github_stub.dart'", self.apphost)
        self.assertIn(".waitFor(github)", self.apphost)
        for name in ("ATODE_GITHUB_WEB_URL", "ATODE_GITHUB_API_URL"):
            self.assertIn(f"'{name}', githubUrl", self.apphost)
        stub = (ROOT / "e2e" / "lib" / "stub_github.dart").read_text(encoding="utf-8")
        client_id = re.search(r"clientId = '([^']+)'", stub).group(1)
        client_secret = re.search(r"clientSecret = '([^']+)'", stub).group(1)
        for kind in ("", "Admin"):
            self.assertIn(f"'SERVERPOD_PASSWORD_github{kind}ClientId', '{client_id}'", self.apphost)
            self.assertIn(f"'SERVERPOD_PASSWORD_github{kind}ClientSecret', '{client_secret}'", self.apphost)

    def test_gh48_ac3_the_stack_owner_is_the_admin(self) -> None:
        self.assertIn(".withEnvironment('ATODE_OWNER_GITHUB_ID', '1')", self.apphost)
        self.assertIn(".withEnvironment('ATODE_ADMIN_GITHUB_IDS', '1')", self.apphost)

    def test_gh35_the_apphost_holds_no_token(self) -> None:
        self.assertIn("required('ATODE_DEV_API_TOKEN'", self.apphost)
        # Variable names such as SERVERPOD_PASSWORD_githubAdminClientSecret
        # are long too; they are not values.
        values = re.sub(r"'SERVERPOD_[A-Za-z_]+'", "''", self.apphost)
        self.assertNotRegex(values, r"['\"][A-Za-z0-9_-]{40,}['\"](?<!73')")


class PortsTest(unittest.TestCase):
    def test_gh48_ac5_the_default_ports_are_those_of_development_yaml(self) -> None:
        self.assertEqual(dev_stack.stack_ports({}), (8190, 8191))
        config = (ROOT / "packages" / "atode_server" / "config" / "development.yaml").read_text(encoding="utf-8")
        self.assertIn("port: 8190", config)
        self.assertIn("port: 8191", config)

    def test_gh48_ac5_the_variables_choose_other_ports(self) -> None:
        self.assertEqual(dev_stack.stack_ports({"ATODE_DEV_PORT": "9100", "ATODE_DEV_ADMIN_PORT": "9101"}), (9100, 9101))

    def test_gh48_ac5_a_bad_port_names_its_variable(self) -> None:
        for env, name in (
            ({"ATODE_DEV_PORT": "80"}, "ATODE_DEV_PORT"),
            ({"ATODE_DEV_PORT": "x"}, "ATODE_DEV_PORT"),
            ({"ATODE_DEV_ADMIN_PORT": "70000"}, "ATODE_DEV_ADMIN_PORT"),
            ({"ATODE_DEV_PORT": "9100", "ATODE_DEV_ADMIN_PORT": "9100"}, "ATODE_DEV_ADMIN_PORT"),
        ):
            with self.subTest(env=env), self.assertRaises(dev_stack.StackError) as raised:
                dev_stack.stack_ports(env)
            self.assertIn(name, str(raised.exception))

    def test_gh48_ac6_a_port_in_use_names_the_port_and_its_variable(self) -> None:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as busy:
            busy.bind(("127.0.0.1", 0))
            busy.listen()
            taken = busy.getsockname()[1]
            free = dev_stack.free_port()
            with self.assertRaises(dev_stack.StackError) as raised:
                dev_stack.check_ports_free((free, taken))
            message = str(raised.exception)
            self.assertIn(f"Port {taken}", message)
            self.assertIn("ATODE_DEV_ADMIN_PORT", message)
            self.assertIn("mise run dev:stop", message)
            self.assertNotIn(f"Port {free}", message)
            dev_stack.check_ports_free((free, dev_stack.free_port()))

    def test_gh48_ac6_the_port_check_comes_before_aspire_starts(self) -> None:
        source = (ROOT / "scripts" / "dev_stack.py").read_text(encoding="utf-8")
        start = source[source.index("def start(root: Path)"):source.index("def status(root: Path)")]
        self.assertLess(start.index("check_ports_free("), start.index('aspire(root, "start"'))


class StackNameTest(unittest.TestCase):
    def test_gh35_ac5_two_worktrees_get_two_names(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            one, two = Path(tmp) / "a" / "GH-35 Aspire!", Path(tmp) / "b" / "GH-35 Aspire!"
            one.mkdir(parents=True)
            two.mkdir(parents=True)
            names = [dev_stack.stack_name(one), dev_stack.stack_name(two)]
            self.assertNotEqual(names[0], names[1])
            for name in names:
                self.assertRegex(name, r"^atode-dev-gh-35-aspire-[0-9a-f]{8}$")
            self.assertEqual(dev_stack.stack_name(one), names[0])

    def test_gh35_ac5_a_name_is_a_valid_docker_volume_name(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            for directory in ("---", "x" * 80, "Ünïcode", "a.b_c"):
                path = Path(tmp) / directory
                path.mkdir()
                with self.subTest(directory=directory):
                    name = dev_stack.volume_name(path)
                    self.assertRegex(name, r"^atode-dev-[a-z0-9]+(-[a-z0-9]+)*-[0-9a-f]{8}-postgres$")
                    self.assertLessEqual(len(name), 64)


class SecretsTest(unittest.TestCase):
    def test_gh35_the_api_token_is_made_once_with_mode_600(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            token = dev_stack.api_token(root)
            path = root / "build" / "dev" / "api-token"
            self.assertRegex(token, r"^[A-Za-z0-9_-]{43}$")
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(path.parent.stat().st_mode), 0o700)
            self.assertEqual(dev_stack.api_token(root), token)
            self.assertNotEqual(dev_stack.api_token(Path(tempfile.mkdtemp(dir=tmp))), token)

    def test_gh35_the_token_file_is_not_tracked(self) -> None:
        ignored = (ROOT / ".gitignore").read_text(encoding="utf-8").splitlines()
        self.assertIn("build/", ignored)

    def test_gh35_redact_removes_the_login_token_and_the_secrets(self) -> None:
        text = 'see https://localhost:1/login?t=abc123DEF and "tok-en" and x?a=1&t=zzz'
        self.assertEqual(
            dev_stack.redact(text, ("tok-en", "")),
            'see https://localhost:1/login?t=<redacted> and "<redacted>" and x?a=1&t=<redacted>',
        )


class DescribeTest(unittest.TestCase):
    RESOURCES = [
        {"name": "postgres-abc", "displayName": "postgres", "state": "Running", "healthStatus": "Healthy",
         "urls": [{"name": "tcp", "url": "tcp://localhost:59314"}], "environment": {"POSTGRES_PASSWORD": "p"}},
        {"name": "atode", "displayName": "atode", "state": "Running", "healthStatus": "Healthy", "urls": []},
        {"name": "web-build-x", "displayName": "web-build", "state": "Finished", "healthStatus": None, "urls": []},
        {"name": "admin-build-x", "displayName": "admin-build", "state": "Finished", "healthStatus": None, "urls": []},
        {"name": "github-z", "displayName": "github", "state": "Running", "healthStatus": "Healthy",
         "urls": [{"name": "http", "url": "http://localhost:30661"}]},
        {"name": "server-y", "displayName": "server", "state": "Running", "healthStatus": "Healthy",
         "urls": [{"name": "http", "url": "http://localhost:30659"}],
         "properties": {"executable.pid": 17531}, "environment": {"SERVERPOD_PASSWORD_atodeApiToken": "secret-token"}},
    ]

    def test_gh35_ac2_summarize_keeps_state_and_port_and_drops_secrets(self) -> None:
        summary = dev_stack.summarize(self.RESOURCES)
        self.assertEqual(summary["server"], {"state": "Running", "health": "Healthy", "url": "http://localhost:30659", "port": 30659, "pid": 17531, "admin": None})
        self.assertEqual(summary["postgres"]["port"], 59314)
        self.assertNotIn("secret-token", json.dumps(summary))
        self.assertEqual(dev_stack.stack_problems(summary), [])

    def test_gh13_summarize_takes_the_api_url_not_the_admin_url(self) -> None:
        resources = json.loads(json.dumps(self.RESOURCES))
        resources[5]["urls"] = [
            {"name": "admin", "url": "http://localhost:30660"},
            {"name": "http", "url": "http://localhost:30659"},
        ]
        summary = dev_stack.summarize(resources)
        self.assertEqual(summary["server"]["url"], "http://localhost:30659")
        self.assertEqual(summary["server"]["port"], 30659)

    def test_gh48_ac11_summarize_keeps_the_admin_url_and_status_prints_it(self) -> None:
        resources = json.loads(json.dumps(self.RESOURCES))
        resources[5]["urls"].append({"name": "admin", "url": "http://localhost:8191"})
        summary = dev_stack.summarize(resources)
        self.assertEqual(summary["server"]["admin"], "http://localhost:8191")
        lines = dev_stack.status_lines("atode-dev-x-12345678", {"dashboardUrl": "https://localhost:1/login?t=abc"}, summary)
        self.assertIn("Admin site: http://localhost:8191", lines)
        self.assertIn("Server and web app: http://localhost:30659", lines)

    def test_gh48_ac1_an_admin_build_that_failed_is_a_problem(self) -> None:
        resources = json.loads(json.dumps(self.RESOURCES))
        resources[3]["state"] = "Finished (exit code: 1)"
        self.assertEqual(dev_stack.stack_problems(dev_stack.summarize(resources)), ["admin-build is Finished (exit code: 1), not Finished"])

    def test_gh35_ac2_stack_problems_names_each_bad_resource(self) -> None:
        resources = json.loads(json.dumps(self.RESOURCES))
        resources[2]["state"] = "Finished (exit code: 1)"
        resources[5]["state"] = "FailedToStart"
        del resources[1]
        problems = dev_stack.stack_problems(dev_stack.summarize(resources))
        self.assertEqual(len(problems), 3)
        self.assertIn("atode is missing", problems)

    def test_gh35_json_output_skips_a_status_line(self) -> None:
        self.assertEqual(dev_stack.json_output('Scanning...\n[{"a": 1}]'), [{"a": 1}])
        self.assertEqual(dev_stack.json_output('{"resources": []}'), {"resources": []})
        self.assertIsNone(dev_stack.json_output("No running AppHosts."))


class VerifyTest(unittest.TestCase):
    def test_gh35_ac8_verify_and_e2e_do_not_need_aspire_or_node(self) -> None:
        tasks = mise()["tasks"]

        def commands(name: str, seen: set[str]) -> list[str]:
            if name in seen:
                return []
            seen.add(name)
            task = tasks[name]
            runs = task["run"] if isinstance(task["run"], list) else [task["run"]]
            found = list(runs)
            for run in runs:
                match = re.fullmatch(r"mise run (\S+)", run)
                if match:
                    found += commands(match.group(1), seen)
            for dependency in task.get("depends", []):
                found += commands(dependency, seen)
            return found

        for name in ("verify", "verify:quick", "e2e", "dart"):
            for command in commands(name, set()):
                with self.subTest(task=name, command=command):
                    self.assertNotRegex(command, r"aspire|dev_stack|\bnode\b|\bnpm\b|mise run dev")
        for script in ("e2e.sh", "script_tests.py", "lint-shell.sh", "server-db-up.sh"):
            text = (ROOT / "scripts" / script).read_text(encoding="utf-8")
            with self.subTest(script=script):
                self.assertNotRegex(text, r"\baspire\b|dev_stack|\bnpm\b")

    def test_gh35_ac8_the_generated_files_are_not_tracked(self) -> None:
        ignored = (APPHOST / ".gitignore").read_text(encoding="utf-8").splitlines()
        for line in ("node_modules/", ".aspire/"):
            self.assertIn(line, ignored)


if __name__ == "__main__":
    unittest.main()
