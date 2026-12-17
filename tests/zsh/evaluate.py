"""Check local derivation reuse across ignored edits, source edits and GC."""

import contextlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from unittest.mock import patch

repo = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(repo / "modules/zsh"))
import evaluate


with tempfile.TemporaryDirectory() as scratch, contextlib.chdir(scratch):
    subprocess.run(["git", "clone", "--quiet", "--shared", str(repo), "checkout"], check=True)
    os.chdir("checkout")
    os.environ["XDG_CACHE_HOME"] = scratch
    key = evaluate.fingerprint()
    assert key
    for name in ["README.md", "docs/runbooks/boot.md", "tests/zsh/update.zsh"]:
        Path(name).write_text("documentation only")
        assert evaluate.fingerprint() == key
    for name in ["flake.lock", "modules/zsh/update_report.py", "hosts/desktop/home.nix"]:
        Path(name).write_text("configuration edit")
        assert evaluate.fingerprint() != key
        key = evaluate.fingerprint()
    Path("flake.nix").chmod(0o755)
    assert evaluate.fingerprint() != key
    drv = "/nix/store/example.drv"
    with patch.object(evaluate, "fingerprint", side_effect=["a", "b", "b", "b", "b", "b", "b"]), \
            patch.object(subprocess, "check_output", return_value=drv) as nix, \
            patch.object(Path, "is_file", side_effect=[True, False]):
        assert evaluate.evaluate("desktop", True) == (drv, "native")
        assert nix.call_count == 2  # A save raced the first evaluation.
        assert evaluate.evaluate("desktop", False) == (drv, "hit")
        assert evaluate.evaluate("desktop", False) == (drv, "native")
        assert nix.call_count == 3
print("PASS: docs, assets, executable bits, concurrent edits and collected derivations")
