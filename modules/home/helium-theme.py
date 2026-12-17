"""Combine Helium's cached browser theme with a native WebUI accent."""

import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import NamedTemporaryFile, TemporaryDirectory


root = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
profile = root / "net.imput.helium"
path = profile / "Default" / "Preferences"
data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
theme_dir = data / "helium/themes/claude-ember"


def check_closed():
    # Chromium's lock is a symlink whose target need not exist.
    if os.path.lexists(profile / "SingletonLock"):
        sys.exit("Quit Helium completely before applying Claude Ember.")


def build_theme():
    # Loading the extension on every launch resets the native accent. Let
    # Helium compile its own pack once, without opening the user's session.
    with TemporaryDirectory() as scratch:
        subprocess.run(
            [
                sys.argv[1],
                "--headless",
                "--disable-gpu",
                "--no-first-run",
                "--disable-background-networking",
                f"--user-data-dir={scratch}",
                f"--load-extension={theme_dir}",
                "--dump-dom",
                "about:blank",
            ],
            stdout=subprocess.DEVNULL,
            check=True,
            timeout=30,
        )
        generated = json.loads((Path(scratch) / "Default/Preferences").read_bytes())
        theme = generated.get("extensions", {}).get("theme", {})
        cache = theme_dir / "Cached Theme.pak"
        if not theme.get("id") or theme.get("pack") != str(theme_dir) or not cache.is_file():
            sys.exit("Helium could not build Claude Ember. Check the installed theme manifest.")
        return theme


check_closed()
if path.is_symlink() or not path.is_file():
    sys.exit("Expected an existing Helium Default profile with a regular Preferences file.")

original = path.read_bytes()
prefs = json.loads(original)
pack = build_theme()
# Chromium stores opaque SkColor as a signed 32-bit ARGB integer.
seed = int(sys.argv[2].removeprefix("#"), 16) - (1 << 24)
prefs.setdefault("browser", {}).setdefault("theme", {}).update(
    color_scheme2=2,  # Dark
    color_variant2=2,  # Neutral: keep large surfaces close to charcoal.
    user_color2=seed,
    follows_system_colors=False,
    is_grayscale2=False,
)
prefs.setdefault("extensions", {})["theme"] = pack

if prefs != json.loads(original):
    with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        try:
            tmp.write(json.dumps(prefs, separators=(",", ":"), allow_nan=False).encode())
            tmp.flush()
            check_closed()
            if path.read_bytes() != original:
                sys.exit("Helium preferences changed; close Helium and try again.")
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)
print("Claude Ember: charcoal frame, clay tabs and sand controls")
