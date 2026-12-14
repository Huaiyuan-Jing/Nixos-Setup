#!/usr/bin/env python3
"""Measure the gain of the currently loaded EasyEffects output preset.

Plays one stream of consecutive sine tones into `easyeffects_sink` and records
the hardware sink's monitor; each tone's level is read with a single-bin DFT
at its frequency, so stream start-up latency does not matter. The hardware
volume is dropped to 5% while measuring (PipeWire applies it in the ALSA mixer,
after the monitor) and restored afterwards, so the tones are barely audible.

Usage: scripts/easyeffects-measure.py [freq ...]   (LEVEL=-20 dBFS by default)
Prints gain relative to no processing; `Flat` measures 0.0 dB everywhere.
"""
import cmath, json, math, os, re, signal, struct, subprocess, sys, tempfile, time

HW = os.environ.get("SINK", "alsa_output.pci-0000_00_1f.3.analog-stereo")
LEVEL = float(os.environ.get("LEVEL", "-20"))
RATE, SECS, LEAD = 48000, 1.0, 1.0
AMP = 10 ** (LEVEL / 20)
freqs = [float(f) for f in sys.argv[1:]] or [80, 100, 150, 250, 500, 1000, 2000, 3000, 5000, 8000]


def sink_id():
    for obj in json.loads(subprocess.run(["pw-dump"], capture_output=True, check=True).stdout):
        if obj.get("info", {}).get("props", {}).get("node.name") == HW:
            return str(obj["id"])
    sys.exit(f"sink {HW} not found")


def signal_bytes():
    n = int(RATE * SECS)
    out = bytearray(struct.pack("<hh", 0, 0) * int(RATE * LEAD))
    for f in freqs:
        for i in range(n):
            v = int(AMP * 32767 * math.sin(2 * math.pi * f * i / RATE))
            out += struct.pack("<hh", v, v)
    return bytes(out + struct.pack("<hh", 0, 0) * (RATE // 2))


def record(path):
    rec = subprocess.Popen(["pw-record", "--raw", "--format", "f32", "--rate", str(RATE), "--channels", "2",
                            "--target", HW, "-P", "{ stream.capture.sink = true }", path])
    time.sleep(0.5)
    subprocess.run(["pw-cat", "-p", "--raw", "--format", "s16", "--rate", str(RATE), "--channels", "2",
                    "--target", "easyeffects_sink", "-"], input=signal_bytes(), check=True)
    time.sleep(0.5)
    rec.send_signal(signal.SIGINT)  # SIGINT lets pw-record flush; SIGTERM loses data
    rec.wait()
    with open(path, "rb") as fh:
        raw = fh.read()
    return struct.unpack("<%df" % (len(raw) // 4), raw)[0::2]


def main():
    node = sink_id()
    vol = re.search(r"[\d.]+", subprocess.run(["wpctl", "get-volume", node], capture_output=True,
                                              text=True, check=True).stdout).group()
    preset = subprocess.run(["easyeffects", "-a", "output"], capture_output=True, text=True).stdout.strip()
    print(f"preset: {preset}  input: {LEVEL:+.0f} dBFS sine")
    subprocess.run(["wpctl", "set-volume", node, "0.05"], check=True)
    try:
        with tempfile.TemporaryDirectory() as tmp:
            left = record(os.path.join(tmp, "capture.raw"))
    finally:
        subprocess.run(["wpctl", "set-volume", node, vol], check=True)
    print(f"output peak {20 * math.log10(max(max(map(abs, left), default=0), 1e-12)):+.1f} dBFS")
    n = int(RATE * SECS)
    for f in freqs:
        step, acc, ph = cmath.exp(-2j * math.pi * f / RATE), 0j, 1 + 0j
        for x in left:
            acc += x * ph
            ph *= step
        gain = 20 * math.log10(max(2 * abs(acc) / n, 1e-12) / AMP)
        print(f"{f:7.0f} Hz  {gain:+6.1f} dB")


main()
