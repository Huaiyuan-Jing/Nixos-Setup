"""Exercise normal CLI startup and local plugins without model requests or user auth."""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import unittest


CONFIG = json.loads(Path(sys.argv.pop(1)).read_text())
OPENCODE = sys.argv.pop(1)


class OpenCodeRuntime(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="opencode-check-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.config_dir = self.root / "config" / "opencode"
        plugins = self.config_dir / "plugins"
        plugins.mkdir(parents=True)
        self.marker = self.root / "plugin-loaded"
        (plugins / "sentinel.js").write_text(
            "export default async () => { await Bun.write("
            + json.dumps(str(self.marker))
            + ', "loaded"); return {}; };'
        )
        (self.config_dir / "opencode.json").write_text(json.dumps(CONFIG))
        # The sentinel has no npm dependencies. Keep its config read-only so
        # OpenCode does not bootstrap npm packages in the offline Nix sandbox.
        (self.config_dir / ".gitignore").write_text("")
        self.config_dir.chmod(0o555)
        self.addCleanup(lambda: self.config_dir.chmod(0o755))
        self.env = {
            "PATH": os.environ["PATH"],
            "HOME": str(self.root),
            "XDG_CONFIG_HOME": str(self.root / "config"),
            "XDG_DATA_HOME": str(self.root / "data"),
            "XDG_CACHE_HOME": str(self.root / "cache"),
            "XDG_STATE_HOME": str(self.root / "state"),
            "OPENCODE_DISABLE_MODELS_FETCH": "1",
            "OPENCODE_DISABLE_PROJECT_CONFIG": "1",
        }

    def cli(self, *args):
        # The CLI may exit before a large stdout pipe drains; a regular file
        # keeps debug JSON intact without changing the tool output under test.
        with tempfile.TemporaryFile(mode="w+") as output:
            result = subprocess.run(
                [OPENCODE, "debug", *args],
                cwd=self.root,
                env=self.env,
                stdout=output,
                stderr=subprocess.PIPE,
                text=True,
                timeout=60,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            output.seek(0)
            return json.load(output)

    def test_generated_config_is_accepted(self):
        resolved = self.cli("config")
        for key, value in CONFIG.items():
            self.assertEqual(resolved[key], value, key)
        # Local plugins are discovered without an explicit plugin config entry.
        self.assertTrue(any("sentinel.js" in p for p in resolved["plugin"]))

    def test_long_output_is_recoverable_and_exit_status_survives(self):
        for text in ("line\n" * 1100, ("x" * 100 + "\n") * 400):
            with self.subTest(bytes=len(text)):
                (self.root / "payload").write_text(text)
                script = "import pathlib, sys; sys.stdout.write(pathlib.Path('payload').read_text()); sys.exit(7)"
                command = f"{shlex.quote(sys.executable)} -c {shlex.quote(script)}"
                result = self.cli(
                    "agent", "build", "--tool", "bash", "--params",
                    json.dumps({"command": command, "description": "Output recovery probe"}),
                )["result"]
                self.assertEqual(result["metadata"]["exit"], 7)
                self.assertTrue(result["metadata"]["truncated"])
                saved = Path(result["metadata"]["outputPath"])
                self.assertIn(str(saved), result["output"])
                self.assertEqual(saved.read_text(), text)
                self.assertLess(len(result["output"]), len(text))
                self.assertTrue(self.marker.exists(), "ordinary startup must load local plugins")


if __name__ == "__main__":
    unittest.main()
