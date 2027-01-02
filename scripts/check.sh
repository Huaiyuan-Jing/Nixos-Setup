#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."

check_update() {
  zsh -f tests/zsh/update.zsh
  zsh -f tests/zsh/update-helpers.zsh
  python3 -B tests/zsh/update-report.py
  python3 -B tests/zsh/candidate.py
  python3 -B tests/zsh/evaluate.py
  python3 -B tests/zsh/peer-cache.py
}

check_opencode() {
  node --test modules/opencode/{usage,opendesign}/*.test.mjs
}

check_pi() {
  node --test modules/pi/*.test.mjs
}

case "$*" in
  ""|all)
    nix flake check --no-build --no-update-lock-file
    nix eval --impure --file tests/network/ssh-ports.nix
    nix eval --impure --file tests/easyeffects/framework-presets.nix
    bash tests/syncthing/pairing.sh
    check_update
    check_opencode
    check_pi
    ;;
  update) check_update ;;
  opencode) check_opencode ;;
  pi) check_pi ;;
  *) echo "Usage: $0 [all|update|opencode|pi]" >&2; exit 2 ;;
esac
