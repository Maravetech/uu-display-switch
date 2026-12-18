"""No launchd calls or screen changes. All writable paths are temporary."""
import plistlib
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

cli = runpy.run_path(str(Path(__file__).resolve().parents[1] / "uu-display"))
env = cli["main"].__globals__


def sample(hz="60"):
    return dict(logical="3440x1440", pixels="3440x1440", hz=hz + ".00",
                remote60="1", home60="1", home100="1", uu="0",
                deviceKey="aaaa-bbbb-0", screenID="00000000-0000-0000-0000-000000000000")


class Tests(unittest.TestCase):
    def test_home(self):
        for hz in ("60", "100"):
            self.assertEqual(cli["profile"](sample(hz))[0], hz)

    def test_rejections(self):
        for field, value in (("uu", "1"), ("uu", "-1"), ("logical", "2560x1600"),
                             ("pixels", "6880x2880"), ("hz", "59.94"),
                             ("home60", "0"), ("remote60", "0"),
                             ("screenID", "missing"), ("deviceKey", "")):
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                cli["profile"]({**sample(), field: value})

    def test_lifecycle(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            base = root / "test space"
            agent = root / "local.plist"
            binary = root / "stub"
            binary.write_bytes(b"fixture")
            (root / "displayplacer").symlink_to(binary)
            profile = base / "profile.plist"
            args = cli["profile"](sample("100"))
            mocks = dict(BASE=base, BINARY=base / "switch", AGENT=agent, PROFILE=profile,
                         subprocess=Mock(), loaded=Mock(side_effect=[False, False, True, True, False]))
            with patch.dict(env, mocks), patch.object(Path, "is_file", return_value=True), \
                    patch("os.getuid", return_value=Path("/dev/console").stat().st_uid):
                cli["enable"](root, binary, args)
                job = plistlib.loads(agent.read_bytes())
                self.assertEqual(job["ProgramArguments"], [str(base / "switch"), "watch", *args])
                self.assertEqual(plistlib.loads(profile.read_bytes()), args)
                cli["main"]("restore")
                self.assertFalse(agent.exists())
                calls = mocks["subprocess"].run.call_args_list
                self.assertEqual([c.args[0][1] for c in calls], ["bootstrap", "bootout", "home"])
                self.assertEqual(calls[-1].args[0][2:], args)

    def test_foreign_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            agent = Path(tmp) / "foreign.plist"
            agent.write_bytes(plistlib.dumps({"Label": "unrelated"}))
            with patch.dict(env, AGENT=agent, subprocess=Mock()), self.assertRaises(ValueError):
                cli["disable"]()
            self.assertTrue(agent.exists())


if __name__ == "__main__":
    unittest.main()
