"""Exercise generated Piper commands and real Yazi startup without user state."""

import fcntl
import json
import os
from pathlib import Path
import pty
import re
import select
import sqlite3
import struct
import subprocess
import sys
import termios
import time
import tomllib
import wave

import openpyxl
import pyarrow as pa
import pyarrow.parquet as pq


settings, binary, config_dir = sys.argv[1:]
with open(settings, "rb") as f:
    plugin = tomllib.load(f)["plugin"]
root = Path.cwd() / "fixtures"
root.mkdir(exist_ok=True)
os.chdir(root)
env = dict(os.environ, w="80", h="24", t="dark", TERM="xterm-256color")
starship_config = root / "starship-probe.toml"
starship_config.write_text('format = "STARSHIP_HEADER_PROBE "\nadd_newline = false\n')
env["STARSHIP_CONFIG"] = str(starship_config)
marker = "YAZI_PREVIEW_SENTINEL"


def command(*args):
    return subprocess.run(args, env=env, check=True, capture_output=True, timeout=30).stdout


def unstyle(output):
    return re.sub(rb"\x1b\[[0-?]*[ -/]*[@-~]", b"", output)


def preview(selector, value, path, expected):
    rule = next(r for r in plugin["prepend_previewers"] if value in r.get(selector, ""))
    assert rule["run"].startswith("piper -- "), rule
    output = command("sh", "-c", rule["run"][len("piper -- "):], "sh", str(path))
    assert expected.encode() in unstyle(output), (path, output[:1000])
    print(f"Preview passed: {path.suffix}")


markdown = root / "sample.md"
markdown.write_text(f"# {marker}\n\n**BOLD_RENDERING_PROBE**\n\nA preview fixture.\n")
preview("url", "markdown", markdown, marker)
for ext in ["docx", "odt", "rtf", "epub", "fb2", "html"]:
    # Quotes and shell syntax in filenames must remain inert arguments.
    path = root / f"sample ' ; touch INJECTED #.{ext}"
    command("pandoc", "--metadata=title:Fixture", str(markdown), "-o", str(path))
    preview("url", "docx", path, marker)
assert not (root / "INJECTED").exists()

notebook = root / "sample.ipynb"
notebook.write_text(json.dumps({
    "nbformat": 4, "nbformat_minor": 5, "metadata": {},
    "cells": [{
        "cell_type": "code", "id": "fixture", "execution_count": None,
        "metadata": {}, "outputs": [],
        "source": [f"# {marker}\n", "open('EXECUTED', 'w').close()\n"],
    }],
}))
preview("url", "ipynb", notebook, marker)
assert not (root / "EXECUTED").exists()

for ext, separator in [("csv", ","), ("tsv", "\t")]:
    path = root / f"sample.{ext}"
    path.write_text(f"name{separator}value\n{marker}{separator}42\n")
    preview("url", f"{ext},{ext.upper()}", path, marker)

xlsx = root / "spreadsheet.xlsx"
workbook = openpyxl.Workbook()
workbook.active.append([marker, 42])
workbook.save(xlsx)
preview("url", "xlsx", xlsx, marker)

database = root / "database ' quoted.sqlite3"
with sqlite3.connect(database) as connection:
    connection.execute(f"CREATE TABLE {marker}(value TEXT)")
preview("mime", "sqlite3", database, marker)
parquet = root / "sample.parquet"
pq.write_table(pa.table({marker: [42]}), parquet)
preview("url", "parquet", parquet, marker)

audio = root / "sample.wav"
with wave.open(str(audio), "wb") as f:
    f.setparams((1, 2, 8000, 0, "NONE", "not compressed"))
    f.writeframes(b"\0\0" * 800)
preview("mime", "audio/*", audio, "Wave")
presentation = root / "sample.pptx"
command("pandoc", str(markdown), "-o", str(presentation))
preview("url", "pptx", presentation, "PPTX")

image = root / "sample.ppm"
image.write_bytes(b"P6\n32 32\n255\n" + b"\xff\0\0" * 32 * 32)
djvu = root / "sample.djvu"
command("c44", str(image), str(djvu))
text = root / "djvu-text"
text.write_text(f'(page 0 0 32 32 (line 0 0 32 32 (word 0 0 32 32 "{marker}")))')
command("djvused", str(djvu), "-s", "-e", f"select 1; set-txt {text}")
preview("url", "djvu", djvu, marker)

# Native backend smoke tests: ensure extra previewers do not cost basic coverage.
svg = root / "sample.svg"
svg.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="red"/></svg>')
command("resvg", str(svg), str(root / "svg.png"))
assert (root / "svg.png").read_bytes().startswith(b"\x89PNG")
command("7zz", "a", str(root / "sample.zip"), str(markdown))
assert b"sample.md" in command("7zz", "l", str(root / "sample.zip"))
command("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "color=red:s=32x32:d=1", "-y", str(root / "sample.mp4"))
command("ffmpeg", "-v", "error", "-i", str(root / "sample.mp4"), "-frames:v", "1", "-y", str(root / "video.png"))
assert (root / "video.png").read_bytes().startswith(b"\x89PNG")

# A minimal blank PDF avoids introducing a TeX engine just for a fixture.
objects = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Contents 4 0 R >>",
    b"<< /Length 0 >>\nstream\n\nendstream",
]
pdf = bytearray(b"%PDF-1.4\n")
offsets = []
for number, obj in enumerate(objects, 1):
    offsets.append(len(pdf))
    pdf += f"{number} 0 obj\n".encode() + obj + b"\nendobj\n"
xref = len(pdf)
pdf += b"xref\n0 5\n0000000000 65535 f \n"
pdf += b"".join(f"{offset:010d} 00000 n \n".encode() for offset in offsets)
pdf += f"trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
(root / "sample.pdf").write_bytes(pdf)
command("pdftoppm", "-singlefile", "-scale-to", "64", "-png", str(root / "sample.pdf"), str(root / "pdf"))
assert (root / "pdf.png").read_bytes().startswith(b"\x89PNG")

binary_file = root / "sample.bin"
binary_file.write_bytes(bytes(range(256)))
fallback = plugin["append_previewers"][0]["run"][len("piper -- "):]
assert b"00000000" in command("sh", "-c", fallback, "sh", str(binary_file))

# A real pseudo-terminal loads the generated TOML and pinned Lua plugin together.
tui_dir = root / "tui"
tui_dir.mkdir()
tui_markdown = tui_dir / "sample.md"
tui_markdown.write_text(markdown.read_text())
master, slave = pty.openpty()
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))
env["YAZI_CONFIG_HOME"] = config_dir
process = subprocess.Popen([binary, str(tui_markdown)], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
output = b""
try:
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        if not select.select([master], [], [], 0.2)[0]:
            continue
        chunk = os.read(master, 65536)
        output += chunk
        if b"\x1b[6n" in chunk:
            os.write(master, b"\x1b[1;1R")
        if b"\x1b[c" in chunk:
            os.write(master, b"\x1b[?1;2c")
        if b"BOLD_RENDERING_PROBE" in unstyle(output) and b"STARSHIP_HEADER_PROBE" in unstyle(output):
            break
    else:
        raise AssertionError(f"Yazi did not render the Markdown preview and Starship header: {output[-4000:]!r}")
    assert marker.encode() in unstyle(output)
    assert b"**BOLD_RENDERING_PROBE**" not in unstyle(output), "Yazi used raw code preview instead of Piper/Glow"
    assert b"STARSHIP_HEADER_PROBE" in unstyle(output), "Yazi did not render the Starship header plugin"
    os.write(master, b"q")
    deadline = time.monotonic() + 5
    while process.poll() is None and time.monotonic() < deadline:
        if select.select([master], [], [], 0.2)[0]:
            try:
                output += os.read(master, 65536)
            except OSError:
                break
    assert process.wait(timeout=1) == 0, output[-4000:]
finally:
    if process.poll() is None:
        process.kill()
        process.wait()
    os.close(master)
print("Real Yazi startup and Piper Markdown rendering passed")
