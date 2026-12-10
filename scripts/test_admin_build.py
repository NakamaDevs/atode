"""Tests for scripts/admin-build.sh (#13).

The admin build works as the web build (M10-AC15), for apps/admin. The
tests reuse the web build tests with the admin paths: a fake `dart`, a
temporary Git repository, no GIT_* variable, and a temporary HOME.
"""

from __future__ import annotations

import unittest

import test_web_build


class AdminBuildTest(test_web_build.WebBuildTest):
    script_name = "admin-build.sh"
    app = "admin"
    out_variable = "ATODE_ADMIN_OUT"

    def test_GH13_AC18_compiles_the_admin_app(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("apps/admin/web/main.dart", self.log.read_text())
        self.assertTrue((self.repo / "build" / "admin" / "index.html").is_file())


if __name__ == "__main__":
    unittest.main()
