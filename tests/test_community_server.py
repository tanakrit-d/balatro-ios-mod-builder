"""Exercise the in-game Community Server settings callbacks."""

import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class CommunityServerTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("lua"), "Requires Lua with its UTF-8 library")
    def test_editor_and_persistence(self):
        subprocess.run(
            ["lua", str(ROOT / "tests/community_server_test.lua")], cwd=ROOT, check=True
        )
