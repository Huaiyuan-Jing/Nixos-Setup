"""Apply a precise Claude Ember pack only while the default profile is closed."""

import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import NamedTemporaryFile, TemporaryDirectory


browser, gsettings, light, dark, *args = sys.argv[1:]
auto = args[:1] == ["--auto"]
root = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
profile = root / "net.imput.helium"
path = profile / "Default" / "Preferences"
data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
themes = data / "helium/themes"


def skip(message):
    sys.exit(0 if auto else message)


def check_closed():
    # Chromium's lock is a symlink whose target need not exist.
    if os.path.lexists(profile / "SingletonLock"):
        skip("Quit Helium completely before applying Claude Ember.")


def seed(hex_color):
    # Chromium stores opaque SkColor as a signed 32-bit ARGB integer.
    return int(hex_color.removeprefix("#"), 16) - (1 << 24)


def theme_pack(directory):
    # Nix store timestamps are normalized. Use the actual store paths, not
    # mtimes, to invalidate the cache on browser and palette upgrades.
    source = [browser, str((directory / "manifest.json").resolve(strict=True))]
    metadata = directory / "pack.json"
    cache = directory / "Cached Theme.pak"
    if cache.is_file() and metadata.is_file():
        try:
            saved = json.loads(metadata.read_bytes())
            if saved["source"] == source and saved["id"]:
                return {"id": saved["id"], "pack": str(directory)}
        except (ValueError, KeyError, TypeError):
            pass

    # Loading an extension in the real session would reset the WebUI accent.
    # Let the installed Helium compile its own theme in a disposable profile.
    with TemporaryDirectory() as scratch:
        subprocess.run(
            [
                browser, "--headless", "--disable-gpu", "--no-first-run",
                "--disable-background-networking", f"--user-data-dir={scratch}",
                f"--load-extension={directory}", "--dump-dom", "about:blank",
            ],
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True, timeout=15,
        )
        generated = json.loads((Path(scratch) / "Default/Preferences").read_bytes())
        pack = generated.get("extensions", {}).get("theme", {})
        if not pack.get("id") or pack.get("pack") != str(directory) or not cache.is_file():
            sys.exit("Helium did not generate the expected theme pack.")
        metadata.write_text(json.dumps({"source": source, "id": pack["id"]}))
        return pack


skip_flags = {
    "--user-data-dir", "--profile-directory", "--headless", "--guest",
    "--version", "--help", "--type", "--load-extension",
}
if auto and (
    os.environ.get("CHROME_USER_DATA_DIR")
    or os.environ.get("CHROME_CONFIG_HOME")
    or any(arg.partition("=")[0] in skip_flags for arg in args[1:])
):
    sys.exit(0)
check_closed()
if path.is_symlink() or not path.is_file():
    skip("Expected an existing Helium Default profile with a regular Preferences file.")

# Serialize simultaneous cold launches (e.g. several links from another app).
lock = (themes / ".claude-ember.lock").open("a")
fcntl.flock(lock, fcntl.LOCK_EX)
check_closed()
original = path.read_bytes()
prefs = json.loads(original)
current = prefs.get("extensions", {}).get("theme", {})
colors = prefs.setdefault("browser", {}).setdefault("theme", {})
# Only migrate our prior static pack or native sand preset. Running the helper
# explicitly opts in; selecting another theme in Helium opts out.
known_packs = {
    str(themes / name) for name in ("claude-ember", "claude-ember-dark", "claude-ember-light")
}
native_ember = (
    current.get("id") == "user_color_theme_id"
    and colors.get("user_color2") == seed("#c5a477")
    and colors.get("color_variant2") == 2
    and colors.get("color_scheme2", 0) == 0
)
if auto and current.get("pack") not in known_packs and not native_ember:
    sys.exit(0)

scheme = subprocess.check_output(
    [gsettings, "get", "org.gnome.desktop.interface", "color-scheme"], text=True, timeout=3
).strip()
mode = "light" if scheme == "'prefer-light'" else "dark"
prefs.setdefault("extensions", {})["theme"] = theme_pack(themes / f"claude-ember-{mode}")

colors.update(
    color_scheme2=1 if mode == "light" else 2,
    color_variant2=2,
    user_color2=seed(light if mode == "light" else dark),
    follows_system_colors=False,
    is_grayscale2=False,
)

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
if not auto:
    print(f"Claude Ember: {mode} (follows desktop appearance at startup)")
