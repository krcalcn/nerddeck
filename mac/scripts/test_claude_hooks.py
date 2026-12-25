"""Run with: python3 mac/scripts/test_claude_hooks.py"""
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
INSTALLER = SCRIPTS / "claude_hooks.py"
HOOK = SCRIPTS.parent / "hooks" / "nerddeck-claude-hook"
NEW, OLD = "2.1.358", "2.1.100"

OTHER = {
    "model": "opus",
    "note": "ışık",
    "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "say done"}]}]},
}


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)
        self.file = self.folder / "settings.json"

    def write(self, value):
        self.file.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        self.file.chmod(0o600)

    def read(self):
        return json.loads(self.file.read_text(encoding="utf-8"))

    def run_installer(self, *args, version=NEW, file=None):
        return subprocess.run(
            [sys.executable, str(INSTALLER), "--settings", str(file or self.file), "--claude-version", version, *args],
            capture_output=True, text=True,
        )

    def backups(self):
        return sorted(self.folder.glob("settings.json.before-nerddeck*"))

    def test_adds_hooks_and_changes_nothing_else(self):
        self.write(OTHER)
        self.assertEqual(self.run_installer().returncode, 0)
        new = self.read()
        self.assertEqual({k: v for k, v in new.items() if k != "hooks"}, {k: v for k, v in OTHER.items() if k != "hooks"})
        self.assertEqual(new["hooks"]["Stop"][0], OTHER["hooks"]["Stop"][0])
        self.assertEqual(len(new["hooks"]["Stop"]), 2)
        ours = [h for groups in new["hooks"].values() for g in groups for h in g["hooks"] if "nerddeck-claude-hook" in h["command"]]
        self.assertTrue(len(ours) >= 9 and all(h["async"] is True for h in ours))
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o600)

    def test_running_twice_adds_nothing(self):
        self.write(OTHER)
        self.run_installer()
        first = self.file.read_bytes()
        self.run_installer()
        self.assertEqual(self.file.read_bytes(), first)
        self.assertEqual(len(self.backups()), 1)

    def test_remove_gives_back_the_original(self):
        for original in (OTHER, {"model": "opus"}):
            self.write(original)
            before = self.file.read_bytes()
            self.run_installer()
            self.assertNotEqual(self.file.read_bytes(), before)
            self.assertEqual(self.run_installer("--remove").returncode, 0)
            self.assertEqual(self.file.read_bytes(), before)

    def test_makes_a_backup(self):
        self.write(OTHER)
        before = self.file.read_bytes()
        self.run_installer()
        self.assertEqual([b.read_bytes() for b in self.backups()], [before])

    def test_leaves_broken_files_alone(self):
        for text in ("{ // a comment\n}", "[]", '{"hooks": []}', '{"hooks": {"Stop": {}}}'):
            self.file.write_text(text)
            result = self.run_installer()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("left alone", result.stderr)
            self.assertEqual(self.file.read_text(), text)

    def test_creates_a_missing_file(self):
        self.assertEqual(self.run_installer().returncode, 0)
        self.assertIn("Stop", self.read()["hooks"])

    def test_follows_a_symbolic_link(self):
        real = self.folder / "real.json"
        real.write_text("{}\n")
        self.file.symlink_to(real)
        self.run_installer()
        self.assertTrue(self.file.is_symlink())
        self.assertIn("hooks", json.loads(real.read_text()))

    def test_old_versions_get_no_event_they_do_not_know(self):
        self.write({})
        result = self.run_installer(version=OLD)
        self.assertNotIn("Interrupt", self.read()["hooks"])
        self.assertIn("run this again", result.stdout)
        self.run_installer(version=NEW)
        self.assertIn("Interrupt", self.read()["hooks"])

    def test_an_unknown_version_gets_no_event_it_may_not_know(self):
        self.write({})
        result = subprocess.run(
            [sys.executable, str(INSTALLER), "--settings", str(self.file)],
            capture_output=True, text=True, env={"HOME": str(self.folder), "PATH": "/usr/bin:/bin"},
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("Interrupt", self.read()["hooks"])
        self.assertIn("--claude-version", result.stdout)


class HookTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.folder = self.home / "Library/Application Support/NerdDeck/claude"

    def fire(self, state, event, app="com.example.term"):
        text = event if isinstance(event, str) else json.dumps(event)
        env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin", "__CFBundleIdentifier": app}
        result = subprocess.run([str(HOOK), state], input=text, capture_output=True, text=True, env=env)
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))

    def files(self):
        return sorted(self.home.rglob("*")) and [p for p in self.home.rglob("*") if p.is_file()]

    def lines(self, session="abc-1"):
        return (self.folder / session).read_text().splitlines()

    def test_an_event_writes_one_line(self):
        self.fire("working", {"session_id": "abc-1", "hook_event_name": "UserPromptSubmit", "prompt": "SECRET", "x": None})
        (line,) = self.lines()
        at, state, app = line.split(" ")
        self.assertLess(abs(float(at) - time.time()), 5)
        self.assertEqual((state, app), ("working", "com.example.term"))
        self.assertEqual((self.folder / "abc-1").stat().st_mode & 0o777, 0o600)
        self.assertNotIn("SECRET", (self.folder / "abc-1").read_text())

    def test_odd_apps_are_not_recorded(self):
        self.fire("done", {"session_id": "abc-1"}, app="a b\nc")
        self.assertTrue(self.lines()[0].endswith(" done -"))

    def test_unsafe_session_ids_write_nothing(self):
        for session in ("../evil", "a/b", "..", ".", "", "a\nb", None, 5.5, "x" * 200):
            self.fire("needs", {"session_id": session})
        self.assertEqual(self.files() or [], [])

    def test_broken_input_and_unknown_states_do_nothing(self):
        self.fire("working", "{")
        self.fire("working", "")
        self.fire("dancing", {"session_id": "abc-1"})
        self.assertEqual(self.files() or [], [])

    def test_an_interrupt_is_idle_and_the_end_deletes_the_file(self):
        self.fire("idle", {"session_id": "abc-1", "hook_event_name": "Interrupt"})
        self.assertEqual(self.lines()[0].split(" ")[1], "idle")
        self.fire("idle", {"session_id": "abc-1", "hook_event_name": "SessionEnd"})
        self.assertEqual(self.files() or [], [])

    def test_helpers_only_report_work_after_a_permission(self):
        helper = {"session_id": "abc-1", "agent_id": "a1"}
        self.fire("done", {"session_id": "abc-1"})
        self.fire("working", helper)
        self.assertEqual(len(self.lines()), 1)
        self.fire("needs", helper)
        self.fire("working", helper)
        self.assertEqual([l.split(" ")[1] for l in self.lines()], ["done", "needs", "working"])


if __name__ == "__main__":
    unittest.main()
