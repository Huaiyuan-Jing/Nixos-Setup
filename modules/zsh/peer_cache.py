"""Choose a signed substituter for one build; sample only from the AC timer."""

import ipaddress
import json
import os
from pathlib import Path
import re
import statistics
import subprocess
import sys
import time


OFFICIAL = "https://cache.nixos.org"
INTERVAL = 6 * 3600
ERRORS = (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError)


def command(*args, timeout=1):
    return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=timeout)


def status(address):
    state = json.loads(command("tailscale", "status", "--json", timeout=0.5))
    if state["BackendState"] != "Running":
        return None
    return next((p for p in (state.get("Peer") or {}).values()
                 if address in p["TailscaleIPs"] and p.get("Online")), None)


def route(peer):
    # Relay is the preferred DERP region even on a direct connection.
    endpoint = peer.get("CurAddr")
    if not endpoint or peer.get("PeerRelay"):
        return "relay"
    addr = ipaddress.ip_address(endpoint.rsplit(":", 1)[0].strip("[]"))
    for device in json.loads(command("ip", "-j", "addr", "show", "up")):
        if device["ifname"] in ("lo", "tailscale0"):
            continue
        for entry in device["addr_info"]:
            subnet = ipaddress.ip_network((entry["local"], entry["prefixlen"]), strict=False)
            if entry["prefixlen"] and addr in subnet:
                return "lan"
    return "direct"


def samples(path, now):
    try:
        return [row for row in json.loads(path.read_text())
                if 0 <= now - row["at"] < 8 * INTERVAL
                and 0 < row["peer"] < 10 and 0 < row["official"] < 10]
    except ERRORS:
        return []


def priority(link, history):
    # Public caches advertise 30 (Nyx) and 40 (NixOS); lower wins.
    if link != "lan":
        return 60
    if history and statistics.median(s["peer"] / s["official"] for s in history) > 1.2:
        return 60
    return 20


def transfer(url, store_hash):
    # Compare time to deliver the same logical NAR, including compression
    # differences. Discard the sample; it must never enter the Nix store.
    curl = ["curl", "-q", "-fs", "--max-time", "5", "--noproxy", "*"]
    info = command(*curl, "--max-filesize", "16384", f"{url}/{store_hash}.narinfo", timeout=6)
    fields = dict(line.split(": ", 1) for line in info.splitlines() if ": " in line)
    if not re.fullmatch(r"nar/[a-zA-Z0-9_.-]+", fields["URL"]):
        raise ValueError("Unexpected NAR URL")
    size, elapsed = command(*curl, "--max-filesize", "2097152", "-o", "/dev/null",
                            "-w", "%{size_download} %{time_total}", f'{url}/{fields["URL"]}',
                            timeout=6).split()
    if int(size) != int(fields.get("FileSize", fields["NarSize"])) or not int(size):
        raise ValueError("Incomplete sample")
    return fields["NarHash"], float(elapsed)


def select(peer, address, port, sample_hash=None):
    key = Path(f"/var/lib/nix-peer-cache/{peer}.pub").read_text().strip()
    if not re.fullmatch(rf"{re.escape(peer)}-1:[A-Za-z0-9+/]{{43}}=", key):
        return []
    url = f"http://{address}:{port}"
    remote = status(address)
    if not remote:
        return []
    info = command("curl", "-q", "-fs", "--noproxy", "*", "--max-time", "0.7",
                   "--max-filesize", "4096", url + "/nix-cache-info")
    if "StoreDir: /nix/store" not in info.splitlines():
        return []
    # A probe can wake an idle direct connection.
    if not remote.get("CurAddr"):
        remote = status(address)
        if not remote:
            return []
    link = route(remote)
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "nixos-setup"
    path = cache / f"speed-{peer}.json"
    now = int(time.time())
    history = samples(path, now)
    if sample_hash:
        if link != "lan" or (history and now - history[-1]["at"] < INTERVAL):
            return []
        digest, local = transfer(url, sample_hash)
        other, official = transfer(OFFICIAL, sample_hash)
        if digest != other:
            return []
        history.append(dict(at=now, peer=local, official=official))
        cache.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(history[-5:]))
        print(f"LAN sample: {peer} {local:.3f}s, NixOS {official:.3f}s", file=sys.stderr)
        return []
    rank = priority(link, history)
    print(f"Using signed {peer} cache ({link}, priority {rank})", file=sys.stderr)
    return ["--extra-trusted-public-keys", key, "--extra-substituters", f"{url}?priority={rank}"]


if __name__ == "__main__":
    peer, address, port, *args = sys.argv[1:]
    sample = args[0] == "sample"
    try:
        options = select(peer, address, port, args[1] if sample else None)
    except ERRORS:
        options = []
    if not sample:
        os.execvp("nix", ["nix", *options, *args])
