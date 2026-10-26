"""Exercise config resolution and the session shell API without model requests or user auth."""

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
        return subprocess.run(
            [OPENCODE, *args],
            cwd=self.root,
            env=self.env,
            capture_output=True,
            text=True,
            timeout=120,
        )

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
