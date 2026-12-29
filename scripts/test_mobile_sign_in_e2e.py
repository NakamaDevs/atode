"""Tests of scripts/mobile_sign_in_e2e.py (#22). They start no emulator."""

from __future__ import annotations

import socket
import sys
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import mobile_sign_in_e2e as e2e  # noqa: E402

TRAFFIC = (b"GET /oauth/authorize?client_id=atode-android&state=st%2Date HTTP/1.1\r\n"
           b"location: https://localhost/app/oauth/android?code=synthetic-code&state=st-ate\r\n"
           b"grant_type=authorization_code&code_verifier=synthetic-verifier\r\n"
           b'{"access_token":"synthetic-a","refresh_token":"synthetic-r"}')


class SignInE2eTest(unittest.TestCase):
    def test_the_relay_traffic_gives_each_kind_of_secret(self) -> None:
        found = e2e.found_secrets(TRAFFIC)
        self.assertEqual(found["state"], {"st-ate", "st%2Date"})
        self.assertEqual(found["code"], {"synthetic-code"})
        self.assertEqual(found["PKCE verifier"], {"synthetic-verifier"})
        self.assertEqual(found["token"], {"synthetic-a", "synthetic-r"})

    def test_a_secret_in_the_log_is_found_and_only_its_kind_is_named(self) -> None:
        found = e2e.found_secrets(TRAFFIC)
        self.assertEqual(e2e.leaks("START u0 {dat=https://localhost/...}", found), [])
        self.assertEqual(e2e.leaks("dat=...?code=synthetic-code", found), ["code"])
        self.assertEqual(e2e.leaks("Bearer synthetic-r", found), ["token"])

    def test_the_relay_passes_both_directions_and_keeps_them(self) -> None:
        with socket.create_server(("127.0.0.1", 0)) as server:
            relay = e2e.Relay(server.getsockname()[1])
            self.addCleanup(relay.close)
            with socket.create_connection(("127.0.0.1", relay.port), timeout=5) as client:
                other, _ = server.accept()
                with other:
                    client.sendall(b"question")
                    self.assertEqual(other.recv(64), b"question")
                    other.sendall(b"answer")
                    self.assertEqual(client.recv(64), b"answer")
            end = time.monotonic() + 5
            while time.monotonic() < end and not (b"question" in relay.traffic and b"answer" in relay.traffic):
                time.sleep(0.01)
        self.assertIn(b"question", relay.traffic)
        self.assertIn(b"answer", relay.traffic)


if __name__ == "__main__":
    unittest.main()
