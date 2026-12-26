"""Exercise candidate publication and rejection without fetching or switching."""

import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from unittest.mock import patch

repo = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(repo / "modules/zsh"))
import candidate


with tempfile.TemporaryDirectory() as scratch, contextlib.chdir(scratch):
    subprocess.run(["git", "clone", "--quiet", "--shared", str(repo), "checkout"], check=True)
    os.chdir("checkout")
    candidate.ROOT = Path(scratch) / "root"
    candidate.MANIFEST = Path(scratch) / "manifest"
    candidate.RECENT = Path(scratch) / "receipt"
    candidate.ROOT.symlink_to("/run/current-system")
    original = candidate.LOCK.read_bytes()
    updated = original + b"\n"
    with patch.object(subprocess, "run", wraps=subprocess.run) as clean:
        candidate.check_publication()
        assert len(clean.call_args_list) == 1
    source = Path("flake.nix")
    committed = source.read_bytes()
    source.write_bytes(b"unpublished")
    candidate.LOCK.write_bytes(updated)

    def check_tree(args, **kwargs):
        if args[0] == "git":
            return run(args, **kwargs)
        tree = Path(kwargs["cwd"])
        assert args == ["nix", "flake", "check", "--no-build", "--no-update-lock-file"]
        assert (tree / source).read_bytes() == committed
        assert (tree / candidate.LOCK).read_bytes() == updated
        raise subprocess.CalledProcessError(1, args)

    run = subprocess.run
    with patch.object(subprocess, "run", check_tree):
        try:
            candidate.check_publication()
        except subprocess.CalledProcessError as error:
            assert error.cmd[0] == "nix"
        else:
            raise AssertionError("failed publication check was ignored")
    assert source.read_bytes() == b"unpublished"
    source.write_bytes(committed)
    candidate.LOCK.write_bytes(original)
    calls = []

    def command(args, **kwargs):
        if args[0] == "git":
            return run(args, **kwargs)
        calls.append(args[1])
        if args[1] == "flake" and args[2] == "update":
            candidate.LOCK.write_bytes(updated)

    with patch.object(subprocess, "run", command):
        candidate.prepare("builder")
        candidate.prepare("builder")
    assert calls == ["flake", "flake", "build", "flake"]
    item = json.loads(candidate.MANIFEST.read_bytes())
    with patch.object(candidate, "tip", return_value=item["rev"]), \
            patch.object(candidate, "unchanged", return_value=True):
        assert candidate.renew()
        with patch.object(candidate.time, "time", return_value=item["full_check"] + 86400):
            assert not candidate.renew()
    with patch.object(candidate, "tip", return_value=item["rev"]), \
            patch.object(candidate, "unchanged", return_value=False):
        assert not candidate.renew()
    with patch.object(candidate, "tip", side_effect=subprocess.TimeoutExpired("git", 20)):
        assert not candidate.renew()
    with patch.object(os, "getloadavg", return_value=(100000, 0, 0)), \
            patch.object(candidate, "renew") as renew:
        candidate.schedule("builder")
        renew.assert_not_called()
    candidate.LOCK.write_bytes(original)
    hashes = candidate.git("hash-object", "flake.nix", "flake.lock").decode()
    candidate.remember(item["resolved"] - 1, hashes)
    with contextlib.redirect_stdout(io.StringIO()) as probe:
        candidate.recent()
        assert not probe.getvalue()  # Newer prepared lock takes precedence.
        stamp = item["resolved"] + 10
        with patch.object(candidate.time, "time", return_value=stamp):
            candidate.remember(stamp, hashes)
            candidate.recent()
        assert probe.getvalue().split() == [item["rev"], str(stamp + candidate.MAX_AGE)]
        probe.truncate(0)
        with patch.object(candidate.time, "time", return_value=stamp + candidate.MAX_AGE):
            candidate.recent()
        assert not probe.getvalue()
    with contextlib.redirect_stdout(io.StringIO()) as out:
        assert candidate.reuse(False)
        assert out.getvalue().splitlines() == [str(candidate.ROOT.resolve()), str(item["resolved"])]
        assert candidate.LOCK.read_bytes() == updated
        assert candidate.reuse(True)
        candidate.LOCK.write_bytes(b"edited")
        assert not candidate.reuse(False) and not candidate.reuse(True)
        assert candidate.LOCK.read_bytes() == b"edited"
        candidate.LOCK.write_bytes(original)
        with patch.object(candidate.time, "time", return_value=10**10):
            assert not candidate.reuse(False)
        Path("flake.nix").write_text("edited")
        assert not candidate.reuse(False)
        assert candidate.LOCK.read_bytes() == original
        subprocess.run(["git", "restore", "flake.nix"], check=True)
        manifest = json.loads(candidate.MANIFEST.read_bytes())
        candidate.MANIFEST.write_text(json.dumps(dict(manifest, host="other")))
        assert not candidate.reuse(False)
        candidate.MANIFEST.write_text(json.dumps(dict(manifest, lock="corrupt")))
        assert not candidate.reuse(False)
        candidate.MANIFEST.write_text(json.dumps(manifest))
        candidate.ROOT.unlink()
        assert not candidate.reuse(False)
print("PASS: unchanged, matching, stale, locally modified, foreign, corrupt and missing candidates")
