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


if len(sys.argv) < 2 or sys.argv[1] == "--help":
    print("Usage: bg-build COMMAND [ARG ...]\n" + __doc__)
    sys.exit(0 if len(sys.argv) > 1 else 2)

allowed = os.sched_getaffinity(0)
if len(allowed) > 1:
    reserved = max(sorted(allowed), key=max_frequency)
    os.sched_setaffinity(0, allowed - {reserved})
try:
    os.execvp(sys.argv[1], sys.argv[1:])
except OSError as error:
    print(f"bg-build: {sys.argv[1]}: {error.strerror}", file=sys.stderr)
    sys.exit(127 if isinstance(error, FileNotFoundError) else 126)
