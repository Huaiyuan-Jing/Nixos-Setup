"""Exercise config, plugin skills and the shell API without model requests or user auth."""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import time
import unittest


CONFIG = json.loads(Path(sys.argv.pop(1)).read_text())
OPENCODE = sys.argv.pop(1)


class OpenCodeRuntime(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="opencode-check-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.config_dir = self.root / "config" / "opencode"
        self.config_path = self.config_dir / "opencode.json"
        self.config_dir.mkdir(parents=True)
        self.config_path.write_text(json.dumps(CONFIG))
        # 2.1.x writes its managed-service registration next to the config.
        # Keep the directory writable; model fetching and project config are
        # disabled, and no plugin with npm dependencies is installed, so the
        # offline sandbox never bootstraps packages.
        self.env = {
            "PATH": os.environ["PATH"],
            "HOME": str(self.root),
            "XDG_CONFIG_HOME": str(self.root / "config"),
            "XDG_DATA_HOME": str(self.root / "data"),
            "XDG_CACHE_HOME": str(self.root / "cache"),
            "XDG_STATE_HOME": str(self.root / "state"),
            "OPENCODE_DISABLE_MODELS_FETCH": "1",
            "OPENCODE_DISABLE_PROJECT_CONFIG": "1",
            "OPENCODE_DISABLE_AUTOUPDATE": "1",
        }
        self.addCleanup(lambda: self.cli("service", "stop"))

    def cli(self, *args):
        # 2.2.5 can exit before a large API response drains through a pipe.
        # A regular file captures the complete skill catalog (~180 KiB).
        with tempfile.TemporaryFile(mode="w+") as stdout:
            result = subprocess.run(
                [OPENCODE, *args],
                cwd=self.root,
                env=self.env,
                stdout=stdout,
                stderr=subprocess.PIPE,
                text=True,
                timeout=120,
            )
            stdout.seek(0)
            result.stdout = stdout.read()
            return result

    def json_cli(self, *args):
        result = self.cli(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def api(self, method, path, body=None):
        args = ["api", method, path]
        if body is not None:
            args += ["--data", json.dumps(body)]
        result = self.cli(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout) if result.stdout.strip() else None

    def test_generated_config_is_accepted(self):
        sources = self.json_cli("debug", "config")
        document = next(
            entry
            for entry in sources
            if entry.get("type") == "document" and entry.get("path") == str(self.config_path)
        )
        self.assertEqual(document["info"], CONFIG)

    def test_superpowers_registers_native_skills(self):
        # Plugin initialization continues after the service starts accepting API calls.
        deadline = time.monotonic() + 30
        while True:
            plugins = self.api("get", "/api/plugin")["data"]
            matches = [plugin for plugin in plugins if plugin.get("id") == "superpowers"]
            if matches or time.monotonic() > deadline:
                break
            time.sleep(0.1)
        self.assertEqual(len(matches), 1, plugins)
        self.assertEqual(matches[0]["state"]["status"], "active", matches[0])

        source = Path(CONFIG["plugins"][0]) / "skills"
        expected = {path.parent.name: path for path in source.glob("*/SKILL.md")}
        self.assertIn("using-superpowers", expected)
        skills = self.api("get", "/api/skill")["data"]
        for skill_id, path in expected.items():
            with self.subTest(skill=skill_id):
                registered = [skill for skill in skills if skill["id"] == skill_id]
                self.assertEqual(len(registered), 1)
                self.assertEqual(Path(registered[0]["path"]), path)
                self.assertTrue(registered[0]["content"].strip())

    def test_shell_execution_preserves_exit_and_complete_output(self):
        # 2.1.x removed the old `debug agent build --tool` probe. The session
        # shell endpoint is the supported offline execution seam; it reports
        # the command's exit status and complete output without a model.
        self.json_cli("debug", "config")
        session = self.api("post", "/api/session", {"location": {"directory": str(self.root)}})
        session_id = session["data"]["id"]

        text = "line\n" * 1100
        script = "import pathlib, sys; sys.stdout.write(pathlib.Path('payload').read_text()); sys.exit(7)"
        (self.root / "payload").write_text(text)
        command = f"{shlex.quote(sys.executable)} -c {shlex.quote(script)}"
        self.api("post", f"/api/session/{session_id}/shell", {"command": command})

        deadline = time.monotonic() + 30
        while True:
            messages = self.api("get", f"/api/session/{session_id}/message?type=shell")["data"]
            finished = [
                message
                for message in messages
                if message.get("status") in {"exited", "timeout", "killed"}
            ]
            if finished:
                break
            if time.monotonic() > deadline:
                self.fail("shell command did not finish")
            time.sleep(0.1)

        message = finished[0]
        self.assertEqual(message["exit"], 7)
        self.assertEqual(message["status"], "exited")
        self.assertEqual(message["output"]["output"], text)
        self.assertFalse(message["output"]["truncated"])


if __name__ == "__main__":
    unittest.main()
