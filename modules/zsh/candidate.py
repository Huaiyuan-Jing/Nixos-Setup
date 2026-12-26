"""Prepare and consume one host-local, GC-rooted NixOS candidate."""

import hashlib
from concurrent.futures import ThreadPoolExecutor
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
RECENT = CACHE / f"resolved-{HOST}.json"
LOCK = Path("flake.lock")
MAX_AGE = 3600
UPSTREAM = "https://github.com/Huaiyuan-Jing/Nixos-Setup.git"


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


def candidate(check_head=True):
    try:
        item = json.loads(MANIFEST.read_bytes())
        system = ROOT.resolve(strict=True)
        if (system.parent == Path("/nix/store") and str(system) == item["system"]
                and (system / "bin/switch-to-configuration").is_file()
                and item["host"] == HOST and isinstance(item["rev"], str)
                and (not check_head or git("rev-parse", "HEAD").decode() == item["rev"])
                and hashlib.sha256(item["lock"].encode()).hexdigest() == item["digest"]):
            return item
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.CalledProcessError):
        pass
    return None


def tip(url, ref):
    result = subprocess.check_output(
        ["git", "ls-remote", "--exit-code", url, ref], timeout=20)
    return result.decode().split("\t", 1)[0]


def unchanged(node):
    src = node["original"]
    if "rev" in src:
        return src["rev"] == node["locked"]["rev"]
    if src["type"] == "github":
        url = f'https://github.com/{src["owner"]}/{src["repo"]}.git'
    elif src["type"] == "git" and src["url"].startswith("https://"):
        url = src["url"]
    else:
        return False
    ref = "refs/heads/" + src["ref"] if "ref" in src else "HEAD"
    return tip(url, ref) == node["locked"]["rev"]


def renew():
    """Skip cloning and Nix resolution only after checking every moving ref."""
    item = candidate(check_head=False)
    now = int(time.time())
    if (not item or not isinstance(item.get("full_check"), int)
            or not 0 <= now - item["full_check"] < 86400):
        return False
    try:
        if tip(UPSTREAM, "refs/heads/master") != item["rev"]:
            return False
        lock = json.loads(item["lock"])
        nodes = lock["nodes"]
        roots = nodes[lock["root"]]["inputs"].values()
        with ThreadPoolExecutor(max_workers=4) as pool:
            if not all(pool.map(unchanged, [nodes[key] for key in roots])):
                return False
    except (OSError, KeyError, ValueError, TypeError, subprocess.SubprocessError):
        return False
    item["resolved"] = now
    atomic_write(MANIFEST, json.dumps(item).encode())
    print("Upstream references unchanged; renewed checked candidate.")
    return True


def schedule(builder):
    if os.getloadavg()[0] > 0.75 * len(os.sched_getaffinity(0)):
        print("High CPU load; deferring preparation until next timer.")
        return
    CACHE.mkdir(parents=True, exist_ok=True)
    if renew():
        return
    with tempfile.TemporaryDirectory(dir=CACHE, prefix="prepare.") as work:
        subprocess.run(["git", "clone", "--quiet", "--single-branch", "--branch",
                        "master", UPSTREAM, work], check=True, timeout=120)
        os.chdir(work)
        prepare(builder)


def check_publication():
    # jj commit flake.lock excludes local edits. Check that combination too.
    if not git("diff", "--name-only", "HEAD", "--", ".", ":(exclude)flake.lock"):
        return
    with tempfile.TemporaryDirectory() as work:
        git("clone", "--quiet", "--shared", ".", work)
        (Path(work) / LOCK).write_bytes(LOCK.read_bytes())
        subprocess.run(["nix", "flake", "check", "--no-build", "--no-update-lock-file"],
                       cwd=work, check=True)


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
    item = dict(host=HOST, rev=git("rev-parse", "HEAD").decode(), resolved=started, full_check=started,
                lock=lock, digest=hashlib.sha256(lock.encode()).hexdigest(),
                system=str(ROOT.resolve(strict=True)))
    atomic_write(MANIFEST, json.dumps(item).encode())


def remember(stamp, inputs):
    """Cache input freshness only. The foreground build is not an all-host check."""
    if not 0 <= time.time() - stamp < MAX_AGE:
        return
    rev = git("rev-parse", "HEAD").decode()
    if git("diff", "--name-only", rev) or git("hash-object", "flake.nix", "flake.lock").decode() != inputs:
        return
    RECENT.parent.mkdir(parents=True, exist_ok=True)
    atomic_write(RECENT, json.dumps(dict(host=HOST, rev=rev, resolved=stamp)).encode())


def recent():
    """Read-only during fetch. The caller must recheck the tree after rebase."""
    try:
        item = json.loads(RECENT.read_bytes())
        stamp = item["resolved"]
        if (item["host"] != HOST or not isinstance(stamp, int)
                or not 0 <= time.time() - stamp < MAX_AGE
                or git("rev-parse", "HEAD").decode() != item["rev"]):
            return
        newer = candidate()
        if newer and newer.get("resolved", 0) >= stamp and newer["lock"] != LOCK.read_text():
            return
        print(item["rev"], stamp + MAX_AGE)
    except (OSError, KeyError, TypeError, ValueError, subprocess.CalledProcessError):
        return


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
    if not fresh:
        print(stamp)
    return True


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["prepare", builder]:
            schedule(builder)
        case ["check-publication"]:
            check_publication()
        case ["recent"]:
            recent()
        case ["remember", stamp, inputs]:
            remember(int(stamp), inputs)
        case ["reuse" | "match" as mode]:
            sys.exit(0 if reuse(mode == "match") else 1)
        case ["input", name]:
            lock = json.loads(LOCK.read_bytes())
            sys.exit(0 if name in lock["nodes"][lock["root"]]["inputs"] else 1)
        case _:
            sys.exit(2)
