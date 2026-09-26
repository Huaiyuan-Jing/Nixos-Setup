#!/usr/bin/env bash
# Non-interactive preflight for Onboarding (docs/runbooks/onboarding.md).
# Verifies the machine meets the setup's requirements; exits non-zero otherwise.
set -euo pipefail

fail=0
ok() { printf 'ok    %s\n' "$1"; }
bad() {
  printf 'FAIL  %s\n' "$1" >&2
  fail=1
}

if [[ -f /etc/nixos/configuration.nix ]]; then
  ok "installed NixOS"
else
  bad "no /etc/nixos/configuration.nix — is this an installed NixOS system?"
fi

if [[ -d /sys/firmware/efi ]]; then
  ok "UEFI firmware"
else
  bad "UEFI firmware not detected (/sys/firmware/efi missing) — lanzaboote needs UEFI"
fi

root_dev=$(findmnt -no SOURCE / 2>/dev/null || true)
root_type=$(lsblk -no TYPE "${root_dev:-/}" 2>/dev/null | head -n1 || true)
if [[ "$root_type" == crypt ]] || { [[ -z "$root_dev" ]] && lsblk -o FSTYPE -n 2>/dev/null | grep -q '^crypto_LUKS$'; }; then
  ok "LUKS-encrypted root"
else
  bad "root filesystem is not LUKS-encrypted — every Host must be LUKS-encrypted"
fi

if [[ "$USER" == hyjing && "$HOME" == /home/hyjing ]]; then
  ok "user hyjing with HOME=/home/hyjing"
else
  bad "expected user hyjing with HOME=/home/hyjing, got $USER ($HOME)"
fi

if [[ $fail -ne 0 ]]; then
  echo "preflight failed; fix the above and re-run" >&2
  exit 1
fi
echo "preflight passed"
