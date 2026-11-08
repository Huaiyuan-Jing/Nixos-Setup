"""Probe that the pinned sidebar plugins load from their local directories.

Runs an isolated OpenCode service (own HOME/XDG dirs, model fetching and
project config disabled) and reads the plugin API. Checks the pinned package
version, the built server entry and the `./tui` export on disk, then that both
plugins are active and advertise their TUI part. No auth or model requests.
"""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


CONFIG = json.loads(Path(sys.argv[1]).read_text())
OPENCODE = sys.argv[2]
# One entry per sidebar plugin: the npm package name, pinned version and the
# built server entry that must exist in the unpacked tarball.
PINNED = {
    "opencode-user-timeline": {"version": "0.2.4", "server": "dist/index.js"},
    "opencode-sessions-sidebar": {"version": "0.2.0", "server": "dist/server.js"},
}
SUPERPOWERS = "superpowers"


def export_path(value):
    if isinstance(value, str):
        return value
    return value.get("import") or value.get("default")


class Probe:
    def __init__(self):
        self.temp = tempfile.TemporaryDirectory(prefix="opencode-plugins-")
        self.root = Path(self.temp.name)
        self.config_dir = self.root / "config" / "opencode"
        self.config_dir.mkdir(parents=True)
        (self.config_dir / "opencode.json").write_text(json.dumps(CONFIG))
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

    def plugins(self):
        # 2.2.x can truncate large API responses on a pipe; capture a file.
        with tempfile.TemporaryFile(mode="w+") as stdout:
            result = subprocess.run(
                [OPENCODE, "api", "get", "/api/plugin"],
                cwd=self.root,
                env=self.env,
                stdout=stdout,
                stderr=subprocess.PIPE,
                text=True,
                timeout=120,
            )
            stdout.seek(0)
            output = stdout.read()
        if result.returncode != 0:
            raise AssertionError(f"plugin API failed: {result.stderr}")
        return json.loads(output)["data"]

    def stop(self):
        subprocess.run(
            [OPENCODE, "service", "stop"],
            cwd=self.root,
            env=self.env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=60,
        )


def configured_dirs():
    dirs = [Path(entry) for entry in CONFIG.get("plugins", []) if isinstance(entry, str)]
    assert len(dirs) == 1 + len(PINNED), f"expected {1 + len(PINNED)} plugins: {dirs}"
    return dirs


def check_sources(dirs):
    found = {}
    for directory in dirs[1:]:
        pkg = json.loads((directory / "package.json").read_text())
        found[pkg["name"]] = (directory, pkg)
    for name, expected in PINNED.items():
        assert name in found, f"{name} is not pinned in the config: {sorted(found)}"
        directory, pkg = found[name]
        assert pkg["version"] == expected["version"], (name, pkg["version"])
        assert (directory / expected["server"]).is_file(), (name, expected["server"])
        tui = export_path(pkg["exports"]["./tui"])
        assert tui and (directory / tui).is_file(), (name, tui)
        print(f"{name}@{pkg['version']}: server {expected['server']}, tui {tui}")


def main():
    dirs = configured_dirs()
    check_sources(dirs)

    probe = Probe()
    try:
        # Plugin initialization continues after the service accepts requests.
        deadline = time.monotonic() + 60
        while True:
            plugins = {plugin["id"]: plugin for plugin in probe.plugins()}
            missing = {SUPERPOWERS, *PINNED} - set(plugins)
            if not missing or time.monotonic() > deadline:
                break
            time.sleep(0.1)

        for plugin_id in (SUPERPOWERS, *PINNED):
            plugin = plugins.get(plugin_id)
            assert plugin is not None, f"{plugin_id} did not load: {sorted(plugins)}"
            assert plugin["state"]["status"] == "active", plugin
            # Superpowers is server-only; the sidebar plugins mount TUI slots.
            if plugin_id != SUPERPOWERS:
                assert plugin["features"].get("tui") is True, plugin
            print(f"{plugin_id}: active ({', '.join(plugin['features'])})")
    finally:
        probe.stop()
        probe.temp.cleanup()


if __name__ == "__main__":
    main()
