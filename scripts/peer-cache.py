"""Set up the local cache and verify the paired host's signed metadata."""

import json
import os
from pathlib import Path
import re
import subprocess
import sys
import urllib.error
import urllib.request


mesh = json.loads((Path(__file__).resolve().parents[1] / "modules/mesh/mesh.json").read_bytes())
host = os.uname().nodename
peer = mesh["cachePeers"][host]
address = mesh["hosts"][peer]["tailnetIP"]
store = f'http://{address}:{mesh["ports"]["nixCache"]}'
directory = Path("/var/lib/nix-peer-cache")


def init():
    subprocess.run(["sudo", "install", "-d", "-m", "0755", directory], check=True)
    subprocess.run(["sudo", "sh", "-eu", "-c", """
        cd "$1"
        umask 077
        if ! test -e signing-key; then
            nix-store --generate-binary-cache-key "$2-1" signing-key "$2.pub"
        fi
        test -s signing-key && test -s "$2.pub" || exit 1
        chmod 0600 signing-key
        chmod 0644 "$2.pub"
    """, "sh", directory, host], check=True)
    subprocess.run(["sudo", "systemctl", "start", "nix-serve"], check=True)
    subprocess.run(["systemctl", "is-active", "nix-serve"], check=True)
    print(f"{host} ready. After init on both hosts, run pair on each.")


def pair():
    # Use an already authenticated SSH host key, never trust what the cache
    # says its own verification key should be. No changes to the other host.
    system, key = subprocess.check_output([
        "ssh", "-o", "StrictHostKeyChecking=yes", "-o", "ConnectTimeout=8",
        "-p", str(mesh["ports"]["ssh"]), f"hyjing@{address}",
        f"readlink -f /run/current-system && cat {directory}/{peer}.pub"
    ], text=True).splitlines()
    if not re.fullmatch(rf"{peer}-1:[A-Za-z0-9+/]{{43}}=", key):
        raise SystemExit("Unexpected peer key.")
    if not re.fullmatch(rf"/nix/store/[0-9a-z]{{32}}-nixos-system-{peer}-[^/]+", system):
        raise SystemExit("Unexpected peer system.")
    target = directory / f"{peer}.pub"
    if target.exists() and target.read_text().strip() != key:
        raise SystemExit("Peer key changed. Verify rotation before removing the old key.")
    # A listening socket alone does not establish that the cache can serve requests.
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(f"{store}/nix-cache-info", timeout=4) as response:
            if b"StoreDir: /nix/store" not in response.read(4096).splitlines():
                raise SystemExit(f"Invalid cache response from {store}.")
    except (OSError, urllib.error.URLError) as error:
        raise SystemExit(f"{peer} cache unavailable at {store}: {error}. "
                         f"On {peer} check: journalctl -u nix-serve -n 20") from None
    try:
        subprocess.run(["nix", "store", "verify", "--store", store,
                        "--trusted-public-keys", key, "--no-contents", "--sigs-needed", "1",
                        system], check=True, timeout=30)
    except (subprocess.TimeoutExpired, subprocess.CalledProcessError):
        raise SystemExit(f"Could not verify {peer}'s signed system at {store}. "
                         "No key was installed.") from None
    if not target.exists():
        subprocess.run(["sudo", "install", "-m", "0644", "/dev/stdin", target],
                       input=key + "\n", text=True, check=True)
    print(f"Verified {peer} cache at {store}.")


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["init"]:
            init()
        case ["pair"]:
            pair()
        case _:
            print("Usage: python3 scripts/peer-cache.py init|pair")
            sys.exit(0 if sys.argv[1:] == ["--help"] else 2)
