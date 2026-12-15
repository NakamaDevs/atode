"""Tests for scripts/load_links.py (GH77-AC6). Run with
`mise run scripts:test`. They start no server and no database.
"""

from __future__ import annotations

import copy
import tomllib
import unittest
from pathlib import Path

from scripts import load_links

ROOT = Path(__file__).resolve().parent.parent
ACCOUNT = "00000000-0000-4000-8000-000000007701"
CLIENT = "00000000-0000-4000-8000-000000007702"

GOOD = {
    "queries": {name: {"ms": 1.0, "plan": ["Index Scan using x"]} for name in load_links.QUERIES},
    "firstSync": {"pageP95Ms": 60, "memoryPeakMiB": 99},
    "calls": {"link.save, 100 new links": 200},
    "mcp": {"search_links": {"ms": 90, "bytes": 1, "error": False}},
    "mcpMemoryPeakMiB": 71,
}


class LoadLinksTest(unittest.TestCase):
    def test_GH77_AC6_the_task_runs_the_check(self) -> None:
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        self.assertEqual(tasks["load:links"]["run"], "python scripts/load_links.py --check")
        self.assertIn("server:db:up", tasks["load:links"]["depends"])

    def test_GH77_AC6_verify_does_not_run_the_load_test(self) -> None:
        tasks = tomllib.loads((ROOT / "mise.toml").read_text(encoding="utf-8"))["tasks"]
        self.assertNotIn("load:links", str(tasks["verify"]))

    def test_GH77_AC6_only_a_database_of_the_load_test_is_dropped(self) -> None:
        self.assertEqual(
            load_links.check_database_name("atode_load_123_0a1b2c3d"), "atode_load_123_0a1b2c3d"
        )
        for name in ("atode", "atode_test", "postgres", "atode_load_1_xyz", "atode_load_1_0a1b2c3d; DROP"):
            with self.subTest(name), self.assertRaises(ValueError):
                load_links.check_database_name(name)

    def test_GH77_AC6_the_server_is_local_and_gets_a_new_token(self) -> None:
        source = (ROOT / "scripts" / "load_links.py").read_text(encoding="utf-8")
        self.assertIn('Api(f"http://127.0.0.1:{port}", token)', source)
        self.assertIn("token = secrets.token_hex(32)", source)
        for word in ("atode.nakamadevs.com", "exe.xyz", "ssh"):
            self.assertNotIn(word, source.replace("deployed server", ""))

    def test_GH77_AC6_the_seed_takes_only_ids_and_a_count_in_range(self) -> None:
        sql = load_links.seed_sql(ACCOUNT, CLIENT, 150_000)
        self.assertIn("generate_series(1, 150000)", sql)
        self.assertIn(f"'{ACCOUNT}', '{CLIENT}'", sql)
        self.assertIn("https://load.example/a/", sql)
        for account, client, links in (
            ("x' OR 1=1 --", CLIENT, 10),
            (ACCOUNT, "not-a-uuid", 10),
            (ACCOUNT, CLIENT, 0),
            (ACCOUNT, CLIENT, 250_001),
        ):
            with self.subTest(links=links), self.assertRaises(ValueError):
                load_links.seed_sql(account, client, links)

    def test_GH77_AC6_the_mcp_session_sql_holds_only_the_hash(self) -> None:
        sql = load_links.mcp_session_sql(ACCOUNT, "a" * 64)
        self.assertIn("'mcp'", sql)
        self.assertNotIn("atode_mt_", sql)
        with self.assertRaises(ValueError):
            load_links.mcp_session_sql(ACCOUNT, "atode_mt_" + "A" * 43)

    def test_GH77_AC7_good_results_pass(self) -> None:
        self.assertEqual(load_links.problems(GOOD), [])

    def test_GH77_AC7_a_full_scan_of_an_indexed_query_fails(self) -> None:
        for name in load_links.INDEXED:
            with self.subTest(name):
                results = copy.deepcopy(GOOD)
                results["queries"][name]["plan"] = ["Seq Scan on link", "Sort Method: top"]
                self.assertEqual(
                    load_links.problems(results), [f'the query "{name}" reads the whole link table']
                )

    def test_GH77_AC7_a_scan_of_a_query_with_no_index_passes(self) -> None:
        results = copy.deepcopy(GOOD)
        results["queries"]["live link count (the link limit of a save)"]["plan"] = ["Seq Scan on link"]
        self.assertEqual(load_links.problems(results), [])

    def test_GH77_AC7_each_number_over_its_limit_fails(self) -> None:
        cases = (
            (("firstSync", "pageP95Ms"), 1001, "a page of the first sync takes 1001 ms"),
            (("firstSync", "memoryPeakMiB"), 301, "the server uses 301 MiB in the first sync"),
            (("calls", "link.save, 100 new links"), 2001, "link.save, 100 new links takes 2001 ms"),
            (("mcpMemoryPeakMiB",), 722, "the server uses 722 MiB in the MCP calls"),
        )
        for path, value, text in cases:
            with self.subTest(text):
                results = copy.deepcopy(GOOD)
                target = results
                for key in path[:-1]:
                    target = target[key]
                target[path[-1]] = value
                found = load_links.problems(results)
                self.assertEqual(len(found), 1)
                self.assertIn(text, found[0])

    def test_GH77_AC7_a_slow_mcp_call_or_a_tool_error_fails(self) -> None:
        results = copy.deepcopy(GOOD)
        results["mcp"]["search_links"] = {"ms": 4900, "bytes": 1, "error": True}
        found = load_links.problems(results)
        self.assertEqual(len(found), 2)
        self.assertIn("gave a tool error", found[0])
        self.assertIn("takes 4900 ms", found[1])


if __name__ == "__main__":
    unittest.main()
