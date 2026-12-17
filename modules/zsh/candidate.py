"""Prepare and consume one host-local, GC-rooted NixOS candidate."""

import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


HOST = os.uname().nodename
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "nixos-setup"
ROOT = CACHE / f"prepared-{HOST}"
MANIFEST = CACHE / f"candidate-{HOST}.json"
LOCK = Path("flake.lock")
MAX_AGE = 3600


def git(*args):
    return subprocess.check_output(["git", *args]).strip()


def atomic_write(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    try:
        if path == LOCK:
            os.chmod(tmp.name, 0o644)
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def candidate():
    try:
        item = json.loads(MANIFEST.read_bytes())
        system = ROOT.resolve(strict=True)
        if (system.parent == Path("/nix/store") and str(system) == item["system"]
                and (system / "bin/switch-to-configuration").is_file()
                and item["host"] == HOST and git("rev-parse", "HEAD").decode() == item["rev"]
                and hashlib.sha256(item["lock"].encode()).hexdigest() == item["digest"]):
            return item
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.CalledProcessError):
        pass
    return None


def prepare(builder):
    # Run only in the disposable clone. Record freshness at resolution, not
    # after a possibly hours-long build.
    started = int(time.time())
    subprocess.run(["nix", "flake", "update"], check=True)
    lock = LOCK.read_text()
    previous = candidate()
    if not previous or previous["lock"] != lock:
        subprocess.run(["nix", "flake", "check", "--no-build", "--no-update-lock-file"], check=True)
        subprocess.run([builder, "build", "--no-update-lock-file", "--out-link", ROOT,
                        f".#nixosConfigurations.{HOST}.config.system.build.toplevel"], check=True)
    else:
        print("Unchanged candidate; retaining checked build.")
    item = dict(host=HOST, rev=git("rev-parse", "HEAD").decode(), resolved=started,
                lock=lock, digest=hashlib.sha256(lock.encode()).hexdigest(),
                system=str(ROOT.resolve(strict=True)))
    atomic_write(MANIFEST, json.dumps(item).encode())


def reuse(fresh):
    item = candidate()
    if not item:
        return False
    # JJ has snapshotted the checkout. Include staged changes, new tracked
    # files and deletions. Never overwrite a locally edited lock.
    if git("diff", "--name-only", "HEAD", "--", ".", ":(exclude)flake.lock"):
        return False
    old = LOCK.read_bytes()
    new = item["lock"].encode()
    if not fresh:
        stamp = item.get("resolved")
        if not isinstance(stamp, int) or not 0 <= time.time() - stamp < MAX_AGE:
            return False
        if old != subprocess.check_output(["git", "show", "HEAD:flake.lock"]):
            return False
        if old != new:
            atomic_write(LOCK, new)
    elif old != new:
        return False
    print(item["system"])
    return True


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["prepare", builder]:
            prepare(builder)
        case ["reuse" | "match" as mode]:
            sys.exit(0 if reuse(mode == "match") else 1)
        case ["input", name]:
            lock = json.loads(LOCK.read_bytes())
            sys.exit(0 if name in lock["nodes"][lock["root"]]["inputs"] else 1)
        case _:
            sys.exit(2)
