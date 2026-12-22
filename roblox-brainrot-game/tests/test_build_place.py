"""Tests for tools/build_place.py. Run: python3 -m unittest discover -s tests"""
import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import build_place as bp  # noqa: E402

TRICKY = 'local t = {a[b[1]]>0}\nlocal s = "<&> \u00e9 \U0001f9a5 ]]> &amp;"\n\n--[==[ ]] ]==]\n\treturn t'


class BuildPlace(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.addCleanup(setattr, bp, "ROOT", bp.ROOT)
        bp.ROOT = Path(tmp.name)
        self.out = bp.ROOT / "out.rbxlx"
        self.write("shared/Config.luau", "local Config = {}\nConfig.MaxPlayers = 6\nreturn Config\n")
        self.write("shared/Tricky.luau", TRICKY)
        self.write("server/Main.server.luau", "print('server')\r\n")
        self.write("client/Main.client.luau", "\nprint('client')")
        self.write("client/ui/Empty.luau", "")

    def write(self, rel, text):
        path = bp.ROOT / "src" / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode("utf-8"))

    def build(self):
        self.out.write_bytes(bp.render(bp.build_tree()).encode("utf-8"))

    def check(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return bp.check(self.out)

    def test_roundtrip_and_determinism(self):
        self.build()
        first = self.out.read_bytes()
        self.assertEqual(self.check(), [])
        self.build()
        self.assertEqual(first, self.out.read_bytes())
        self.assertIn(b'"MaxPlayersInternal">6<', first)

    def test_check_detects_changes(self):
        self.build()
        self.write("server/Main.server.luau", "print('changed')")
        self.write("server/New.luau", "return 1")
        problems = "\n".join(self.check())
        self.assertIn("source differs from disk: ServerScriptService.Server.Main", problems)
        self.assertIn("missing from the place: ServerScriptService.Server.New", problems)

    def test_rejects_clashes_and_control_characters(self):
        self.write("server/Main.luau", "return 1")
        with self.assertRaises(SystemExit):
            bp.build_tree()
        (bp.ROOT / "src/server/Main.luau").unlink()
        self.write("server/Bad.luau", "return '\x01'")
        with self.assertRaises(SystemExit):
            bp.build_tree()


if __name__ == "__main__":
    unittest.main()
