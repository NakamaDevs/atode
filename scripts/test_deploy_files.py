"""Static checks of the exe.dev deploy files (M7). Run with `mise run scripts:test`.

The Compose checks use `docker compose config`, so they need Docker, which
`mise run verify` needs anyway for the server tests.
"""

from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEPLOY = ROOT / "deploy"
SERVER = ROOT / "packages" / "atode_server"
DIGEST = re.compile(r"@sha256:[0-9a-f]{64}$")
SHARED = "/home/exedev/atode/shared"


def dockerfile_instructions() -> list[tuple[str, str]]:
    """The (INSTRUCTION, arguments) pairs of deploy/Dockerfile, comments dropped."""
    text = (DEPLOY / "Dockerfile").read_text(encoding="utf-8")
    text = re.sub(r"\\\n", " ", text)
    pairs = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        instruction, _, rest = line.partition(" ")
        pairs.append((instruction.upper(), rest.strip()))
    return pairs


def yaml_scalars(path: Path) -> dict[str, str]:
    """Flattens a simple nested YAML mapping to dotted keys. No lists, no anchors."""
    values: dict[str, str] = {}
    stack: list[tuple[int, str]] = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip())
        key, _, value = raw.strip().partition(":")
        while stack and stack[-1][0] >= indent:
            stack.pop()
        dotted = ".".join([name for _, name in stack] + [key])
        value = value.split(" #")[0].strip()
        if value:
            values[dotted] = value.strip("'\"")
        else:
            stack.append((indent, key))
    return values


class DockerfileTest(unittest.TestCase):
    def test_M7_AC1_the_only_base_is_glibc_dynamic_pinned_by_digest(self) -> None:
        bases = [args for instruction, args in dockerfile_instructions() if instruction == "FROM"]
        self.assertEqual(len(bases), 1, bases)
        image = bases[0]
        self.assertTrue(image.startswith("cgr.dev/chainguard/glibc-dynamic@sha256:"), image)
        self.assertRegex(image, DIGEST)

    def test_M7_AC1_the_image_build_targets_linux_amd64(self) -> None:
        script = (ROOT / "scripts" / "server-image.sh").read_text(encoding="utf-8")
        # `dart build cli` builds for the platform it runs on (#63), so the
        # bundle is built in a linux/amd64 container of a pinned Dart image.
        self.assertIn("docker run --rm --platform linux/amd64", script)
        self.assertIn("dart build cli --target bin/main.dart", script)
        self.assertIn("dart pub get --enforce-lockfile", script)
        self.assertRegex(script, r"dart_image=dart@sha256:[0-9a-f]{64}\n")
        commands = [line for line in script.splitlines() if not line.lstrip().startswith("#")]
        self.assertNotIn("dart compile exe", "\n".join(commands))
        self.assertIn("docker build --platform linux/amd64 --file deploy/Dockerfile", script)

    def test_M7_AC1_copies_the_binary_config_migrations_and_protocol(self) -> None:
        copies = [args for instruction, args in dockerfile_instructions() if instruction == "COPY"]
        joined = "\n".join(copies)
        for needed in ("bin/main /app/bin/main", "lib /app/lib", "config/production.yaml", "migrations"):
            self.assertIn(needed, joined)
        # lib/ holds the native libraries of the bundle and the protocol file.
        script = (ROOT / "scripts" / "server-image.sh").read_text(encoding="utf-8")
        self.assertIn('"$context/lib/src/generated/protocol.yaml"', script)
        self.assertIn("*app/lib/libdartaotmain.so*", script)
        self.assertNotIn("passwords.yaml", joined)

    def test_M7_AC1_only_the_binary_copy_sets_a_mode(self) -> None:
        # COPY --chmod also sets the mode of the parent directories it makes.
        # With 0644 the non-root user cannot enter config/, so the server
        # starts without its config (seen on atode-hdd, 2026-12-07).
        copies = [args for instruction, args in dockerfile_instructions() if instruction == "COPY"]
        with_mode = [args for args in copies if "--chmod" in args]
        self.assertEqual(len(with_mode), 1, with_mode)
        self.assertIn("/app/bin/main", with_mode[0])

    def test_M7_AC1_the_build_checks_that_app_directories_can_be_entered(self) -> None:
        script = (ROOT / "scripts" / "server-image.sh").read_text(encoding="utf-8")
        self.assertIn("docker export", script)
        self.assertIn("cannot be entered", script)

    def test_M10_AC16_the_image_holds_the_web_app(self) -> None:
        copies = [args for instruction, args in dockerfile_instructions() if instruction == "COPY"]
        self.assertIn("--chown=0:0 web /app/web", copies)
        script = (ROOT / "scripts" / "server-image.sh").read_text(encoding="utf-8")
        self.assertIn('ATODE_WEB_OUT="$context/web" scripts/web-build.sh', script)
        self.assertIn("*app/web/index.html*", script)

    def test_GH13_AC18_the_image_holds_the_admin_app(self) -> None:
        copies = [args for instruction, args in dockerfile_instructions() if instruction == "COPY"]
        self.assertIn("--chown=0:0 admin /app/admin", copies)
        script = (ROOT / "scripts" / "server-image.sh").read_text(encoding="utf-8")
        self.assertIn('ATODE_ADMIN_OUT="$context/admin" scripts/admin-build.sh', script)
        self.assertIn("*app/admin/index.html*", script)

    def test_M7_AC1_has_no_run_step_and_runs_as_non_root(self) -> None:
        instructions = dockerfile_instructions()
        self.assertNotIn("RUN", [instruction for instruction, _ in instructions])
        users = [args for instruction, args in instructions if instruction == "USER"]
        self.assertEqual(users, ["65532:65532"])

    def test_M7_AC1_starts_production_mode_with_migrations(self) -> None:
        entrypoints = [args for instruction, args in dockerfile_instructions() if instruction == "ENTRYPOINT"]
        self.assertEqual(len(entrypoints), 1)
        self.assertEqual(
            json.loads(entrypoints[0]),
            ["/app/bin/main", "--mode", "production", "--apply-migrations"],
        )


class ProductionConfigTest(unittest.TestCase):
    def test_M7_AC2_api_server_and_public_address(self) -> None:
        config = yaml_scalars(SERVER / "config" / "production.yaml")
        self.assertEqual(config["apiServer.port"], "8080")
        self.assertEqual(config["apiServer.publicHost"], "atode.nakamadevs.com")
        self.assertEqual(config["apiServer.publicPort"], "443")
        self.assertEqual(config["apiServer.publicScheme"], "https")
        # 3 MiB since GH-41 step 3: 1 MiB of article Markdown in JSON.
        self.assertEqual(config["maxRequestSize"], "3145728")
        development = yaml_scalars(SERVER / "config" / "development.yaml")
        self.assertEqual(development["maxRequestSize"], config["maxRequestSize"])

    def test_M7_AC2_database_and_no_other_servers(self) -> None:
        config = yaml_scalars(SERVER / "config" / "production.yaml")
        self.assertEqual(config["database.host"], "postgres")
        self.assertEqual(config["database.port"], "5432")
        self.assertEqual(config["database.name"], "atode")
        self.assertEqual(config["database.user"], "atode")
        self.assertEqual(config["redis.enabled"], "false")
        for key in config:
            self.assertFalse(key.startswith("insightsServer"), key)
            self.assertNotIn("password", key.lower())
            self.assertNotIn("token", key.lower())

    def test_GH13_the_web_server_is_the_private_admin_port(self) -> None:
        config = yaml_scalars(SERVER / "config" / "production.yaml")
        web = {k: v for k, v in config.items() if k.startswith("webServer.")}
        self.assertEqual(web, {
            "webServer.port": "8090",
            "webServer.publicHost": "atode-hdd.exe.xyz",
            "webServer.publicPort": "8090",
            "webServer.publicScheme": "https",
        })

    def test_M7_AC2_the_development_mode_matches_the_request_limit(self) -> None:
        dev = yaml_scalars(SERVER / "config" / "development.yaml")
        prod = yaml_scalars(SERVER / "config" / "production.yaml")
        self.assertEqual(dev["maxRequestSize"], prod["maxRequestSize"])


class ComposeTest(unittest.TestCase):
    config: dict

    @classmethod
    def setUpClass(cls) -> None:
        result = subprocess.run(
            [
                "docker", "compose", "--file", str(DEPLOY / "compose.yaml"),
                "config", "--format", "json", "--no-env-resolution", "--no-path-resolution",
            ],
            capture_output=True, text=True, check=False,
            env={"PATH": os.environ["PATH"], "ATODE_IMAGE": "atode-server:test"},
        )
        if result.returncode != 0:
            raise AssertionError(f"docker compose config failed:\n{result.stderr}")
        cls.config = json.loads(result.stdout)

    def test_M7_AC3_two_services_named_atode(self) -> None:
        self.assertEqual(self.config["name"], "atode")
        self.assertEqual(set(self.config["services"]), {"postgres", "server"})

    def test_M7_AC3_postgres_is_chainguard_pinned_and_unpublished(self) -> None:
        postgres = self.config["services"]["postgres"]
        self.assertTrue(postgres["image"].startswith("cgr.dev/chainguard/postgres@sha256:"))
        self.assertRegex(postgres["image"], DIGEST)
        self.assertNotIn("ports", postgres)
        self.assertEqual(
            [(v["source"], v["target"]) for v in postgres["volumes"]],
            [("pgdata", "/var/lib/postgresql/data")],
        )
        self.assertIn("pgdata", self.config["volumes"])
        # The data must live in the volume, whatever a later image defaults to.
        self.assertEqual(postgres["environment"]["PGDATA"], "/var/lib/postgresql/data")
        self.assertEqual([e["path"] for e in postgres["env_file"]], [f"{SHARED}/postgres.env"])
        self.assertIn("healthcheck", postgres)

    def test_M7_AC3_only_the_server_publishes_8080_and_8090_on_loopback(self) -> None:
        server = self.config["services"]["server"]
        self.assertEqual(server["image"], "atode-server:test")
        # 8090 is the admin port (#13). exe.dev keeps it private.
        self.assertEqual(
            [(p.get("host_ip"), p["target"], p["published"]) for p in server["ports"]],
            [("127.0.0.1", 8080, "8080"), ("127.0.0.1", 8090, "8090")],
        )
        self.assertEqual(
            [(e["path"], e.get("required", True)) for e in server["env_file"]],
            [
                (f"{SHARED}/server.env", True),
                (f"{SHARED}/access.env", True),
                (f"{SHARED}/github-oauth.env", False),
                # The M9 limits; the owner writes it, an install keeps it.
                (f"{SHARED}/guard.env", False),
                # The "Atode Admin" OAuth App; the owner writes it (#13).
                (f"{SHARED}/github-admin-oauth.env", False),
                # The email sender of recovery; the owner writes it (#55).
                (f"{SHARED}/email.env", False),
            ],
        )
        self.assertEqual(server["depends_on"]["postgres"]["condition"], "service_healthy")

    def test_M7_AC3_both_services_restart_unless_stopped(self) -> None:
        for name, service in self.config["services"].items():
            self.assertEqual(service.get("restart"), "unless-stopped", name)

    def test_GH31_AC10_the_server_keeps_the_old_name_as_a_legacy_host(self) -> None:
        environment = self.config["services"]["server"].get("environment", {})
        self.assertEqual(environment.get("ATODE_LEGACY_HOSTS"), "atode-hdd.exe.xyz")

    def test_GH53_AC31_the_server_knows_the_id_of_the_extension_manifest(self) -> None:
        # Chrome makes the ID from the public key in the manifest: the first
        # 16 bytes of its SHA-256, with the letters a to p for the hex digits.
        manifest = json.loads((ROOT / "apps" / "chrome_extension" / "web" / "manifest.json").read_text(encoding="utf-8"))
        digest = hashlib.sha256(base64.b64decode(manifest["key"])).hexdigest()[:32]
        extension_id = "".join(chr(ord("a") + int(digit, 16)) for digit in digest)
        environment = self.config["services"]["server"].get("environment", {})
        ids = [part.strip() for part in environment.get("ATODE_EXTENSION_IDS", "").split(",")]
        # The manifest ID stays first: installs from the GitHub ZIP use it.
        self.assertEqual(ids[0], extension_id)

    def test_GH84_the_server_knows_the_id_of_the_chrome_web_store_item(self) -> None:
        # The Store ZIP has no manifest key, so Chrome gives the Store item
        # its own ID. The owner read it in the Store dashboard on 2026-12-22.
        environment = self.config["services"]["server"].get("environment", {})
        ids = [part.strip() for part in environment.get("ATODE_EXTENSION_IDS", "").split(",")]
        self.assertEqual(ids, ["hcmmleoimidfhekojfiemiehkocohfod", "demonegdocanclehldpdkjjfacaddibe"])
        for extension_id in ids:
            self.assertRegex(extension_id, r"^[a-p]{32}$")

    def test_M9_AC20_the_server_log_rotates_at_10_mb_with_3_files(self) -> None:
        logging = self.config["services"]["server"].get("logging", {})
        self.assertEqual(logging.get("driver"), "json-file")
        self.assertEqual(logging.get("options"), {"max-size": "10m", "max-file": "3"})

    def test_M7_AC3_the_server_image_is_required(self) -> None:
        result = subprocess.run(
            ["docker", "compose", "--file", str(DEPLOY / "compose.yaml"), "config", "--no-env-resolution"],
            capture_output=True, text=True, check=False,
            env={"PATH": os.environ["PATH"]},
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ATODE_IMAGE", result.stderr)


class OwnerEnvTest(unittest.TestCase):
    def test_M8_AC19_owner_env_names_the_owner_by_numeric_id(self) -> None:
        values = dict(
            line.split("=", 1)
            for line in (DEPLOY / "owner.env").read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")
        )
        self.assertEqual(
            set(values),
            {"ATODE_OWNER_GITHUB_ID", "ATODE_OWNER_GITHUB_LOGIN", "ATODE_ALLOWED_GITHUB_IDS"},
        )
        self.assertRegex(values["ATODE_OWNER_GITHUB_ID"], r"^[1-9][0-9]*$")
        self.assertRegex(values["ATODE_OWNER_GITHUB_LOGIN"], r"^[A-Za-z0-9-]+$")
        self.assertRegex(values["ATODE_ALLOWED_GITHUB_IDS"], r"^[1-9][0-9]*(,[1-9][0-9]*)*$")
        self.assertIn(values["ATODE_OWNER_GITHUB_ID"], values["ATODE_ALLOWED_GITHUB_IDS"].split(","))

    def test_M8_AC19_deploy_ships_owner_env(self) -> None:
        self.assertIn("deploy/owner.env", (ROOT / "scripts" / "deploy.sh").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
