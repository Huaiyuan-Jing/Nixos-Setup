"""Leave one fast logical CPU available to the desktop during a local build."""
import os
from pathlib import Path
import sys


def max_frequency(cpu):
    try:
        path = Path(f"/sys/devices/system/cpu/cpu{cpu}/cpufreq/cpuinfo_max_freq")
        return int(path.read_text())
    except (OSError, ValueError):
        return 0


if len(sys.argv) < 2:
    sys.exit("Usage: bg-build COMMAND [ARG ...]")

allowed = os.sched_getaffinity(0)
if len(allowed) > 1:
    reserved = max(sorted(allowed), key=max_frequency)
    os.sched_setaffinity(0, allowed - {reserved})
os.execvp(sys.argv[1], sys.argv[1:])
