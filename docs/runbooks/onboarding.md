# Add a host

Start from installed NixOS with UEFI, encrypted root and user `hyjing`.
Choose an unused lowercase hostname. Run from the new machine:

```sh
export NIX_CONFIG="experimental-features = nix-command flakes"
nix shell nixpkgs#jujutsu -c jj git clone --colocate https://github.com/Huaiyuan-Jing/Nixos-Setup.git ~/Nixos-Setup
cd ~/Nixos-Setup
bash scripts/onboard-preflight.sh
```

Check `lsblk -f` if a Btrfs subvolume obscures the root device chain.

## Register the machine

1. With `tailscaled` running, sign in with `sudo tailscale up`. Record
   `tailscale ip -4`. Generate a Syncthing identity **as hyjing** if absent:

   ```sh
   dir="$HOME/.config/syncthing"
   nix shell nixpkgs#syncthing -c syncthing generate --config="$dir" --data="$dir"
   nix shell nixpkgs#syncthing -c syncthing device-id --config="$dir" --data="$dir"
   ```

2. Add `tailnetIP` and `syncthingId` under `hosts.<name>` in
   [mesh.json](../../modules/mesh/mesh.json). Other hosts will pair on
   their next switch. Check [sync rules](../../modules/syncthing/README.md)
   before connecting.
3. Run `sudo nixos-generate-config --show-hardware-config` and save the
   output as `hosts/<name>/hardware-configuration.nix`. Check the ESP and
   all encrypted devices. Start `default.nix` with
   `{ imports = [./hardware-configuration.nix]; }` and `home.nix` with `{}`.
   Add host-specific settings and verify `system.stateVersion` against the
   installation. Home Manager creates a missing Niri layout on first activation.
   Set `niriLayoutSeed` in the host's `home.nix` for a nonempty initial layout.

## Boot and publish

Set up signing keys and check [boot prerequisites](boot.md). Keep console
access and a working boot entry. From the checkout:

```sh
nix shell nixpkgs#jujutsu -c jj status
nix flake check --no-build
sudo nixos-rebuild boot --flake '.#<name>'
```

Verify the new boot entries before rebooting. Exchange public SSH keys via
`~/.ssh/authorized_keys` and set up [per-host credentials](security-rotation.md)
including GitHub. Review `jj status` and `jj diff` before publishing:

```sh
jj commit -m "feat(mesh): register <name>"
jj bookmark move master --to @-
jj git push
```
