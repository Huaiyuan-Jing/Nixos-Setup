#!/usr/bin/env bash
# Remind the operator when upstream fixes a problem this repo works around.
# Prints a reminder when one is due, otherwise nothing. Always exits 0 so it can
# be called from the `update` helper without changing its outcome.
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
apps="$repo/modules/system/apps.nix"

# Workaround: apps.nix builds the x86-64-v3 Proton from `proton-cachyos-bin_edge`
# because chaotic defines `proton-cachyos-bin_x86_64_v3` through the renamed
# `proton-cachyos` attribute, which prints a rename warning on every evaluation.
# Once the override is gone there is nothing left to remove.
if ! grep -q 'proton-cachyos-bin_edge\.override' "$apps"; then
  exit 0
fi

# Resolve chaotic's current source (after `nix flake update`). getFlake only reads
# the lock and the input's store path; it does not evaluate nixpkgs.
chaotic=$(nix eval --raw --impure --expr \
  "(builtins.getFlake \"path:$repo\").inputs.chaotic.outPath" 2>/dev/null) || exit 0

overlay="$chaotic/overlays/default.nix"
# Upstream moved the definition, so this check cannot judge; stay quiet instead
# of guessing.
[[ -f "$overlay" ]] || exit 0

# Compare without whitespace so reformatting (line breaks after `=`, spaces)
# does not turn a still-broken definition into a false reminder.
overlay_squashed=$(tr -d '[:space:]' < "$overlay") || exit 0
case $overlay_squashed in
  *'proton-cachyos-bin_x86_64_v3=final.proton-cachyos.override'*) exit 0 ;;
esac

cat <<'EOF'
Reminder: chaotic no longer defines `proton-cachyos-bin_x86_64_v3` through the
deprecated `proton-cachyos` name (it was fixed, renamed or removed). If it was
fixed, the rename-warning workaround in modules/system/apps.nix can go:

  extraCompatPackages = [pkgs.proton-cachyos-bin_x86_64_v3];

Confirm that the command below prints no "was renamed" warning, then replace the
`proton-cachyos-bin_edge.override { ... }` block with that line:

  nix eval --raw '.#nixosConfigurations.<host>.pkgs.proton-cachyos-bin_x86_64_v3.drvPath'
EOF
