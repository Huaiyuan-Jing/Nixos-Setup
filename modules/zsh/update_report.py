"""Read-only NixOS generation comparisons and update timeline reports."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
import time
from datetime import datetime
from collections import defaultdict


def closure(system):
    data = subprocess.check_output([
        "nix", "path-info", "--offline", "-r", "--json", "--json-format", "1",
        str(system),
    ])
    return {path: info["narSize"] for path, info in json.loads(data).items()}


def label(path):
    return os.path.basename(path).split("-", 1)[1]


def versions(names, all_names):
    result = defaultdict(set)
    for name in names:
        base, _, output = name.rpartition("-")
        if base in all_names and output in {"dev", "doc", "man", "bin", "lib", "info", "getent", "devdoc"}:
            name = base
        # Like builtins.parseDrvName: first hyphen followed by a non-letter.
        parts = re.split(r"-(?=[^a-zA-Z])", name, maxsplit=1)
        result[parts[0]].add(parts[1] if len(parts) > 1 else "")
    return result


def compare(before: dict, after: dict) -> dict:
    # A base output may exist on just one side. Give an unchanged companion
    # the same version on both sides even when the base appears or disappears.
    known = set(map(label, before))
    current = set(map(label, after))
    all_names = known | current
    old, new = versions(known, all_names), versions(current, all_names)
    changes = {}
    pairs = {}
    for name in sorted(old.keys() | new.keys()):
        removed = sorted(old[name] - new[name])
        added = sorted(new[name] - old[name])
        if not (removed or added):
            continue
        kind = "Changed"
        if not removed:
            kind = "Added"
        elif not added:
            kind = "Removed"
        elif len(removed) == len(added) == 1 and removed[0] and added[0]:
            pairs[name] = [removed[0], added[0]]
        changes[name] = [kind, removed, added]

    if pairs:
        # Batch Nix's own ordering (including numeric components and "pre").
        data = json.dumps(json.dumps(list(pairs.values()))).replace("${", r"\${")
        expr = ("map (p: builtins.compareVersions (builtins.head p) "
                f"(builtins.elemAt p 1)) (builtins.fromJSON {data})")
        order = json.loads(subprocess.check_output(
            ["nix", "eval", "--offline", "--json", "--file", "-"],
            input=expr.encode(),
        ))
        for name, direction in zip(pairs, order, strict=True):
            changes[name][0] = {-1: "Upgraded", 0: "Changed", 1: "Downgraded"}[direction]

    replaced = [(label(p), after[p]) for p in after.keys() - before.keys()
                if label(p) in known]
    return {
        "changes": changes, "sizes": [sum(before.values()), sum(after.values())],
        "replaced": len(replaced),
        "largest": sorted(replaced, key=lambda item: (-item[1], item[0]))[:3],
    }


def size(n):
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if abs(n) < 1024 or unit == "TiB":
            return f"{n:.2f} {unit}"
        n /= 1024


def color(text, code):
    if sys.stdout.isatty() and "NO_COLOR" not in os.environ and os.getenv("TERM") != "dumb":
        return f"\033[{code}m{text}\033[0m"
    return text


PRIORITY = ("linux", "linux-cachyos", "helium", "librewolf", "librewolf-unwrapped",
            "thunderbird-bin", "opencode", "pi-coding-agent", "claude-code", "gh", "starship",
            "tailscale", "niri", "ghostty", "pipewire", "wireplumber", "libinput")
KINDS = {"Upgraded": ("↑", 32), "Downgraded": ("↓", 33), "Changed": ("~", 36),
         "Added": ("+", 32), "Removed": ("−", 31)}


def highlights(changes):
    rows = {}
    for name in dict.fromkeys((*PRIORITY, "qtdeclarative", "kio", *changes)):
        if name not in changes:
            continue
        kind, old, new = changes[name]
        if name not in PRIORITY and kind in ("Added", "Removed"):
            continue
        group = name
        if name.startswith("qt") and changes[name] == changes.get("qtdeclarative"):
            group = "Qt (selected modules)"
        elif name.startswith("k") and changes[name] == changes.get("kio"):
            group = "KDE (selected modules)"
        if group in rows:
            continue
        rows[group] = changes[name]
        if len(rows) == 10:
            break
    return rows


def render(report: dict, full: bool, command="update --last") -> str:
    width = max(20, shutil.get_terminal_size().columns - 4)
    lines = []

    def row(text, code=0):
        for part in textwrap.wrap(text, width, subsequent_indent="  ", break_on_hyphens=False):
            lines.append("│  " + (color(part, code) if code else part))

    changes = report["changes"]
    counts = {k: sum(c[0] == k for c in changes.values()) for k in KINDS}
    total = len(changes) - counts["Added"] - counts["Removed"]
    lines.append("├─ " + color(f"{total} version changes", 36))
    row(f"+{counts['Added']} added · −{counts['Removed']} removed")
    rows = changes if full else highlights(changes)
    for kind, (symbol, code) in KINDS.items():
        if full and counts[kind]:
            row(f"{kind} ({counts[kind]})", code)
        for name, (action, old, new) in rows.items():
            if action != kind:
                continue
            left, right = [", ".join(v or "ε" for v in vs) or "∅" for vs in (old, new)]
            row(f"{symbol} {name:<22} {left} → {right}" if width >= 60 else
                f"{symbol} {name}  {left} → {right}", code)
    if not full and len(rows) < len(changes):
        row(f"Full report: {command} --full", 36)
    lines.append(f"├─ {report['replaced']:,} same-version path changes")
    row("Largest outputs · NAR, not downloads")
    for name, amount in report["largest"]:
        bar = "█" * max(1, round(14 * amount / max(1, report["largest"][0][1])))
        row(f"{name:<26} {bar:<14} {size(amount)}" if width >= 60 else
            f"{name} {size(amount)}")
    before, after = report["sizes"]
    delta = after - before
    row(f"Closure: {size(before)} → {size(after)}")
    row(f"Net change: {'+' if delta > 0 else ''}{size(delta)}")
    return "\n".join(lines)


PROFILES = Path("/nix/var/nix/profiles")
CURRENT = Path("/run/current-system")
HOST = os.uname().nodename
FIELDS = ("before", "after", "date", "duration", "publication", "reboot",
          "changes", "sizes", "replaced", "largest")
HELP = """Usage:
  update                         Sync, update inputs, switch and publish
  update --fresh                 Always refresh all inputs before switching
  update INPUT                   Refresh one named input, e.g. helium
  update --timings               Show recent stage durations and reuse
  update --activation            Break down the last completed switch this boot
  switch                         Apply local configuration only
  update --preview               Estimate local downloads/builds without switching
  update --prepare               Start a background build of upstream master
  update --last [--full]         Last successful switch or update
  update --history               Last 30 switches on this host
  update --history N [--full]    Latest saved report ending at generation N
  update --diff N [M] [--full]   Compare N to M or to the active system
  update --help                  Show this help"""


def directory():
    root = os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state"
    return Path(root) / "nixos-setup/updates" / HOST


def records():
    return sorted(directory().glob("update-*.json"), reverse=True)


def save(report: dict) -> None:
    folder = directory()
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=folder, mode="w", delete=False) as stream:
        tmp = Path(stream.name)
        try:
            json.dump({key: report[key] for key in FIELDS}, stream)
            stream.flush()
            tmp.replace(folder / f"update-{time.time_ns()}-{os.getpid()}.json")
        finally:
            tmp.unlink(missing_ok=True)
    for path in records()[30:]:
        path.unlink(missing_ok=True)


def generation(system):
    # Multiple generations can refer to the same store path. Prefer the profile.
    profile = PROFILES / "system"
    if profile.is_symlink() and profile.resolve() == system:
        match = re.fullmatch(r"system-(\d+)-link", profile.readlink().name)
        if match:
            return int(match[1])
    matches = [p for p in PROFILES.glob("system-*-link") if p.resolve() == system]
    return int(matches[0].name.split("-")[1]) if len(matches) == 1 else "?"


def system_path(number):
    path = PROFILES / f"system-{number}-link"
    if not path.is_dir():
        raise ValueError(f"Generation {number} unavailable (removed or garbage collected)")
    return path.resolve()


def estimate(output):
    builds = re.search(r"^(?:this|these (\d+)) derivations? will be built:", output, re.M)
    fetch = re.search(r"^(?:this|these (\d+)) paths? will be fetched "
                      r"\(([\d.]+ [KMGT]?i?B download, [\d.]+ [KMGT]?i?B unpacked)\):",
                      output, re.M)
    if not (builds or fetch):
        return "Estimate unknown"
    tasks = "build count unknown"
    if builds:
        tasks = f"{builds[1]} builds" if builds[1] else "1 build"
    details = "download unknown"
    if fetch:
        paths = f"{fetch[1]} paths" if fetch[1] else "1 path"
        details = f"{fetch[2]} · {paths}"
    return f"Estimate: {details} · {tasks}"


def preview(drv):
    try:
        result = subprocess.run(
            ["nix", "build", "--dry-run", "--no-link", f"{drv}^out"],
            capture_output=True, text=True, timeout=15, check=True,
            env={**os.environ, "LC_ALL": "C", "NO_COLOR": "1"},
        )
        return estimate(result.stderr)
    except (OSError, subprocess.SubprocessError):
        return "Estimate unknown · continuing"


def kernel_status(system):
    try:
        running = Path("/run/booted-system/kernel").resolve(strict=True)
        installed = (system / "kernel").resolve(strict=True)
    except OSError:
        return "Kernel status unknown"
    if running == installed:
        return "Kernel unchanged"
    return f"Reboot recommended: {label(running.parent)} → {label(installed.parent)}"


def record(old, new, before, duration, publication):
    if old == new:
        paths = closure(old)
        event = compare(paths, paths)
    else:
        from concurrent.futures import ThreadPoolExecutor
        with ThreadPoolExecutor(max_workers=2) as pool:
            event = compare(*pool.map(closure, (old, new)))
    event.update(before=int(before) if before.isdigit() else "?", after=generation(Path(new)),
                 date=datetime.now().strftime("%Y-%m-%d %H:%M"), duration=int(duration),
                 reboot=kernel_status(Path(new)), publication=publication)
    save(event)
    show(event, False, "update --last")


def transition(event):
    return f"{event['before']} → {event['after']}"


def show(event, full, command):
    print(color(f"{HOST} · {event['date']} · Generation {transition(event)}", 36))
    print(render(event, full, command))
    print(f"└─ Activated · {event['publication']} · {event['duration']}s")
    print(color(f"   {event['reboot']}", 33 if event["reboot"] != "Kernel unchanged" else 32))


def history(number, listing, full, command):
    found = False
    for path in records():
        try:
            event = json.loads(path.read_text())
            if not isinstance(event, dict) or not all(k in event for k in FIELDS):
                raise ValueError
        except (ValueError, OSError):
            print(f"Skipping unreadable report: {path.name}", file=sys.stderr)
            continue
        if number is not None and number != event["after"]:
            continue
        if not listing:
            show(event, full, command)
            return
        if not found:
            print(f"{HOST} · Update history")
            print("Generation    Date               Versions  Duration  Publication")
        found = True
        count = sum(kind not in ("Added", "Removed") for kind, *_ in event["changes"].values())
        print(f"{transition(event):14}{event['date']:19}{count:8}  "
              f"{event['duration']:7}s  {event['publication']}")
    if not found:
        if number is not None:
            raise ValueError(f"No saved report for generation {number}")
        print(f"No saved updates for {HOST} yet.")


def activation(rows):
    # systemd manager messages use INVOCATION_ID, process output uses
    # _SYSTEMD_INVOCATION_ID. Match one switch even when another failed later.
    completed = next((r for r in reversed(rows) if str(r.get("MESSAGE")).startswith(
        "finished switching to system configuration ")), None)
    if not completed or not completed.get("_SYSTEMD_INVOCATION_ID"):
        return "No completed activation in the current boot journal."
    invocation = completed["_SYSTEMD_INVOCATION_ID"]
    marks = {}
    for row in rows:
        stamp = int(row["__MONOTONIC_TIMESTAMP"])
        msg = str(row.get("MESSAGE"))
        if row.get("_SYSTEMD_INVOCATION_ID", row.get("INVOCATION_ID")) == invocation:
            for prefix, key in (
                ("Starting [systemd-run]", "start"),
                ("Installing Lanzaboote", "boot"),
                ("Successfully installed Lanzaboote", "signed"),
                ("activating the configuration", "activate"),
                ("restarting sysinit-reactivation.target", "restart"),
                ("finished switching to system configuration", "finish"),
            ):
                if msg.startswith(prefix):
                    marks[key] = stamp
        if "activate" in marks and "finish" not in marks:
            if msg.startswith("Starting Home Manager environment for hyjing"):
                marks["hm"] = stamp
            if msg.startswith("Finished Home Manager environment for hyjing"):
                marks["home"] = stamp
    lines = [completed["MESSAGE"].split("/")[-1]]
    for name, first, last in (
        ("Switch unit", "start", "finish"),
        ("Lanzaboote install", "boot", "signed"),
        ("Activation and reload", "activate", "restart"),
        ("Service changes", "restart", "finish"),
        ("Home Manager (overlaps)", "hm", "home"),
    ):
        if first in marks and last in marks and marks[last] >= marks[first]:
            lines.append(f"{name:25} {(marks[last] - marks[first]) / 1e6:.3f}s")
    return "\n".join(lines)


def timings():
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    log = state / "nixos-setup/timings.tsv"
    if not log.exists():
        print("No switch or update timings yet.")
        return
    rows = log.read_text().splitlines()
    samples = [row for row in rows if "\tok\t" in row and "eval=" in row]
    if samples:
        hits = sum("eval=hit" in row for row in samples)
        print(f"Local derivation reuse: {hits}/{len(samples)} ({hits / len(samples):.0%})")
    for row in reversed(rows[-15:]):
        fields = row.split("\t")
        if len(fields) != 6:
            continue
        stamp, mode, outcome, total, reuse, stages = fields
        date = datetime.fromtimestamp(int(stamp)).strftime("%m-%d %H:%M")
        print(f"{date}  {mode}  {total}s  {outcome}  reuse={reuse}")
        print(f"  {stages}")


def main(argv: list[str]) -> int:
    if argv == ["--activation"]:
        data = subprocess.check_output([
            "journalctl", "-b", "-n", "1000", "--no-pager", "-o", "json",
            "--output-fields=MESSAGE,INVOCATION_ID,_SYSTEMD_INVOCATION_ID",
            "-u", "nixos-rebuild-switch-to-configuration.service",
            "-u", "home-manager-hyjing.service",
        ], text=True)
        print(activation([json.loads(line) for line in data.splitlines()]))
        return 0
    if argv == ["--timings"]:
        timings()
        return 0
    if argv in (["--help"], ["-h"]):
        print(HELP)
        return 0
    full = argv[-1:] == ["--full"]
    args = argv[:-1] if full else argv
    command = "update " + " ".join(args)
    if not args or any(not re.fullmatch("[0-9]+", s) for s in args[1:]):
        raise ValueError(HELP)
    numbers = [int(n) for n in args[1:]]
    if args[0] == "--diff" and len(numbers) in (1, 2):
        start = system_path(numbers[0])
        end = system_path(numbers[1]) if len(numbers) == 2 else CURRENT.resolve(strict=True)
        target = numbers[1] if len(numbers) == 2 else f"{generation(end)} (active)"
        print(color(f"{HOST} · Generation {numbers[0]} → {target}", 36))
        print(render(compare(closure(start), closure(end)), full, command))
    elif args == ["--last"] or argv == ["--history"]:
        history(None, args[0] == "--history", full, command)
    elif args[0] == "--history" and len(numbers) == 1:
        history(numbers[0], False, full, command)
    else:
        raise ValueError(HELP)
    return 0


if __name__ == "__main__":
    try:
        match sys.argv[1:]:
            case ["query", *args]:
                sys.exit(main(args))
            case ["preview", drv]:
                print("│  " + color(preview(drv), 33))
            case ["generation", system]:
                print(generation(Path(system)))
            case ["record", *args]:
                record(*args)
            case _:
                raise ValueError(HELP)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"update: {error}")
