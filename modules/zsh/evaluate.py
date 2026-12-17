"""Share a checked derivation between the editor watcher and foreground switch."""

import fcntl
import hashlib
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys


def fingerprint():
    # This flake does not consume self.rev, self.lastModified or these paths.
    # Include all other Git-visible files, even non-Nix assets and new modules.
    names = subprocess.check_output(["git", "ls-files", "-z", "--cached", "--",
                                     ".", ":(exclude)docs/", ":(exclude)tests/",
                                     ":(exclude)README.md"]).split(b"\0")
    digest = hashlib.sha256(os.fsencode(os.path.realpath(shutil.which("nix"))))
    for name in names:
        if not name:
            continue
        mode = os.lstat(name).st_mode
        if not stat.S_ISREG(mode):
            # Leave symlinks, submodules and other unusual trees to Nix.
            return None
        digest.update(name + b"\0" + bytes([bool(mode & stat.S_IXUSR)]))
        with open(name, "rb") as stream:
            digest.update(hashlib.file_digest(stream, "sha256").digest())
    return digest.hexdigest()


def evaluate(host, offline):
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "nixos-setup"
    cache.mkdir(exist_ok=True, parents=True)
    # Serialize with the watcher. Never reuse a result across an edit that
    # occurred during evaluation, or after nix-collect-garbage removed the drv.
    with (cache / f"eval-{host}").open("a+") as memo:
        fcntl.flock(memo, fcntl.LOCK_EX)
        for _ in range(3):
            try:
                key = fingerprint()
            except (OSError, subprocess.CalledProcessError):
                key = None
            memo.seek(0)
            saved, _, drv = memo.read().partition("\n")
            if key and saved == key and drv.startswith("/nix/store/") and drv.endswith(".drv") and Path(drv).is_file():
                return drv, "hit"
            cmd = ["nix", "path-info", "--derivation", "--no-update-lock-file",
                   f".#nixosConfigurations.{host}.config.system.build.toplevel"]
            if offline:
                cmd.append("--offline")
            drv = subprocess.check_output(cmd, text=True).strip()
            if not key:
                return drv, "native"
            if key == fingerprint():
                memo.truncate(0)
                memo.write(f"{key}\n{drv}")
                return drv, "native"
    raise SystemExit("Checkout kept changing during evaluation; retry switch.")


if __name__ == "__main__":
    try:
        print(*evaluate(os.uname().nodename, sys.argv[1:] == ["--offline"]), sep="\n")
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
