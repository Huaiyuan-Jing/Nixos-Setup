# Runbook: Onboarding a Machine as a Host

Registering a freshly installed machine (LUKS + UEFI, user `hyjing`) as a Host. The facts recorded here are consumed by the Mesh declaration (`modules/mesh/mesh.json`), the flake, and the Syncthing pairing module. The interactive wizards were deleted in favour of this runbook (ADR `docs/adr/0015-onboarding-runbook.md`).

## 1 · Preflight

From the repository checkout on the new machine:

```bash
bash scripts/onboard-preflight.sh
```

It exits non-zero unless this is installed NixOS on UEFI with a LUKS-encrypted root and user `hyjing` (`HOME=/home/hyjing`).

A fresh install has not applied the flake yet, so force the experimental features for every `nix` command in this runbook:

```bash
export NIX_CONFIG="experimental-features = nix-command flakes"
```

## 2 · Clone the repository

```bash
nix shell nixpkgs#git -c git clone https://github.com/Huaiyuan-Jing/Nixos-Setup.git ~/Nixos-Setup
cd ~/Nixos-Setup
```

If the checkout already exists, update it instead: `nix shell nixpkgs#git -c git -C ~/Nixos-Setup pull --ff-only`.

## 3 · Pick a hostname

Lowercase, matching `^[a-z][a-z0-9-]*$`, and not already a key under `hosts` in `modules/mesh/mesh.json`. The rest of this runbook calls it `<host>`.

## 4 · Generate the hardware configuration

```bash
mkdir -p hosts/<host>
sudo env "PATH=$PATH" nix shell nixpkgs#nixos-install-tools -c nixos-generate-config --root /
sudo cp /etc/nixos/hardware-configuration.nix hosts/<host>/hardware-configuration.nix
sudo chown hyjing:users hosts/<host>/hardware-configuration.nix
```

## 5 · Tailscale: log in and capture the tailnet IP

```bash
sudo env "PATH=$PATH" nix shell nixpkgs#tailscale -c tailscale up
sudo env "PATH=$PATH" nix shell nixpkgs#tailscale -c tailscale ip -4
```

Record the `100.x.y.z` address as `<ip>`. If the second command prints nothing, the browser login has not finished — complete it and retry.

## 6 · Syncthing: generate the certificate and capture the device id

The certificate must live where the syncthing service reads it (`~/.config/syncthing`).

```bash
nix shell nixpkgs#syncthing -c syncthing generate --config=$HOME/.config/syncthing --data=$HOME/.config/syncthing
nix shell nixpkgs#syncthing -c syncthing device-id --config=$HOME/.config/syncthing --data=$HOME/.config/syncthing
```

Record the device id as `<device-id>`.

## 7 · Register in the Mesh declaration

Add the Host to `modules/mesh/mesh.json` under `hosts`:

```json
"<host>": {
  "tailnetIP": "<ip>",
  "syncthingId": "<device-id>"
}
```

Every other Host gains this Syncthing peer on its next switch.

Neither host needs a manual `.stignore`: the rules live in `modules/syncthing/ignores.nix` and the `syncthing-ignores` activation script seeds them before the service starts. `Code` is shared only with the other Hosts and the TrueNAS; the external TrueNAS Code folder needs the same patterns pasted once (see `modules/syncthing/README.md`).

## 8 · Host files

`hosts/<host>/default.nix`:

```nix
# hosts/<host>/default.nix
{
  pkgs,
  lib,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/syncthing/pairing.nix
  ];
}
```

For a laptop, add:

```nix
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;
```

`hosts/<host>/home.nix`:

```nix
{...}: {
  imports = [
    ../../modules/home/common.nix
  ];
}
```

## 9 · Build and boot

Run on the target host. The selected kernel comes from Chaotic's binary cache;
verify cache access as described in `modules/kernel/README.md` before building:

```bash
sudo nixos-rebuild boot --flake '.#<host>'
sudo reboot
```

## 10 · First login

- Populate `~/.ssh/authorized_keys` on every Host: append this machine's public key there, and append every other Host's public key here (sshd is pubkey-only).
- Set up the per-host secrets (pass store, PGP subkeys, Syncthing GUI password) as described in `docs/runbooks/security-rotation.md`; skip the rotation-only stages.

## 11 · Commit and push

The mesh entry is local-only until committed and pushed; existing Hosts pick it up on their next switch. Pushing authenticates through gh (installed by Home Manager with the first build; ADR 0021), so log in once first:

```bash
gh auth login --hostname github.com --git-protocol https --web && gh auth setup-git
jj commit -m "feat(mesh): register <host>"
jj bookmark move master --to @-
jj git push
```
