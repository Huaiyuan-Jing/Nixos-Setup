import os
import sys
import unittest
import tempfile
import subprocess
import io
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "modules/zsh"))
import update_report as report


def paths(prefix, *names):
    return {f"/nix/store/{prefix * 32}-{name}": 1024 for name in names}


class Comparison(unittest.TestCase):
    def test_adding_base_output_does_not_downgrade_existing_libraries(self):
        old = paths("a", "ffmpeg-8.1.3-lib", "ffmpeg-9.0.2-lib")
        new = old | paths("b", "ffmpeg-9.0.2")
        self.assertEqual(report.compare(old, new)["changes"], {})
        self.assertEqual(report.compare(new, old)["changes"], {})

    def test_outputs_are_not_distinct_releases(self):
        old = paths("a", "app-1", "app-1-doc", "app-1-dev")
        new = paths("b", "app-1", "app-2", "app-2-doc")
        self.assertEqual(report.compare(old, new)["changes"]["app"], ["Added", [], ["2"]])

    def test_changed_sets_and_same_version_replacements(self):
        old = paths("a", "app-1.10", "lib-1", "lib-2", "same-1", "gone-3")
        new = paths("b", "app-1.9", "lib-2", "lib-3", "lib-4", "new-1")
        new.update(paths("a", "same-1"))
        diff = report.compare(old, new)
        self.assertEqual(diff["sizes"], [5120, 6144])
        self.assertEqual(diff["replaced"], 1)
        self.assertEqual(diff["largest"], [("lib-2", 1024)])
        self.assertEqual(diff["changes"], {
            "app": ["Downgraded", ["1.10"], ["1.9"]],
            "lib": ["Changed", ["1"], ["3", "4"]],
            "gone": ["Removed", ["3"], []],
            "new": ["Added", [], ["1"]],
        })
        with patch.dict(os.environ, NO_COLOR="1", COLUMNS="40"):
            text = report.render(diff, True)
        self.assertIn("1.10 → 1.9", text)
        self.assertIn("+1.00 KiB", text)
        self.assertNotIn("\033", text)


class Timeline(unittest.TestCase):
    def test_missing_build_summary_is_not_zero(self):
        text = report.estimate("this path will be fetched (2 MiB download, 4 MiB unpacked):")
        self.assertIn("build count unknown", text)

    def test_preview(self):
        summary = report.estimate("this derivation will be built:\n"
                                  "these 42 paths will be fetched (2.34 GiB download, 7 GiB unpacked):")
        for piece in ("1 build", "42 paths", "2.34 GiB download", "7 GiB unpacked"):
            self.assertIn(piece, summary)
        self.assertIn("unknown", report.estimate("not a Nix summary"))

    def test_timeout_and_missing_kernel_are_unknown(self):
        with patch("subprocess.run", side_effect=subprocess.TimeoutExpired("nix", 15)):
            self.assertIn("unknown", report.preview("desktop"))
        self.assertIn("unknown", report.kernel_status(Path("/does-not-exist")))

    def test_record_without_live_profile(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, XDG_STATE_HOME=tmp):
            with patch.object(report, "closure", side_effect=[paths("a", "app-1"), paths("b", "app-2")]):
                with redirect_stdout(io.StringIO()):
                    report.record("/old", "/new", "33", "43", "committed, push failed")
            with redirect_stdout(io.StringIO()) as out:
                report.main(["--last"])
                self.assertIn("1 → 2", out.getvalue())
                self.assertIn("committed, push failed", out.getvalue())


class History(unittest.TestCase):
    def test_retention_and_lookup_without_store(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, XDG_STATE_HOME=tmp):
            for n in range(31):
                report.save(dict(report.compare({}, {}), before=1, after=n // 2,
                                 date="2026-12-15 14:36", duration=n, publication="pushed",
                                 reboot="unknown", log="do not persist"))
            files = list(Path(tmp).rglob("*.json"))
            self.assertEqual(len(files), 30)
            self.assertFalse(any("do not persist" in p.read_text() for p in files))
            with redirect_stdout(io.StringIO()) as out:
                self.assertEqual(report.main(["--history", "14", "--full"]), 0)
                self.assertIn("29s", out.getvalue())
                self.assertEqual(report.main(["--last"]), 0)
                self.assertIn("30s", out.getvalue())
                self.assertEqual(report.main(["--history"]), 0)
                self.assertIn("Generation", out.getvalue())

    def test_missing_generation(self):
        with self.assertRaisesRegex(ValueError, "999999999"):
            report.main(["--diff", "999999999"])


if __name__ == "__main__":
    unittest.main()
