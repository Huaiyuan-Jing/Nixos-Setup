# Credentials and recovery

After a leak, revoke exposed credentials and replace them on each host.
Rewriting history cannot revoke a secret ([ADR 0002](../adr/README.md)).
If the repository must be recreated, review a clean snapshot before
publishing and verify the new history. Old clones may still contain secrets.

## Rotate the UIUC password

Work locally: verification disconnects Wi-Fi and can drop Tailscale.
On each host with password-based `IllinoisNet` or `eduroam` profiles:

1. Run `scripts/uiuc-wifi.sh pause` before a reset. Repeated failures extend
   lockouts. JoinNow certificate profiles are excluded.
2. Reset once at [UIUC Identity](https://identity.uillinois.edu).
   Allow [up to 20 minutes](https://answers.uillinois.edu/illinois/63366)
   for propagation. For lockouts contact Tech Services at 217-244-7000.
3. On **each host**, update `pass insert -m -f vpn/uiuc` (NetID on line 1,
   password on line 2). The VPN uses this entry directly. NetworkManager
   keeps separate copies: run `scripts/uiuc-wifi.sh apply` on hosts with
   password-based profiles.
4. Run `scripts/uiuc-wifi.sh verify` once. Only after a successful fresh
   EAP exchange run `scripts/uiuc-wifi.sh resume`. If authentication fails,
   leave retries paused.

## PGP, pass and Syncthing

Keep the primary key on Framework. Back up the revocation certificate from
`~/.gnupg/openpgp-revocs.d/` offline. For rotation, retain access to the
old encrypted store until re-encryption succeeds. Revoke compromised keys
and publish their revocations.

On a new host, import only the required subkeys through a trusted channel.
Verify the full new fingerprint against Framework before assigning trust.
Run `pass init <fingerprint>` locally and check that existing entries decrypt.
Stores are per-host. Set `pass insert syncthing/gui-password` and configure
the same password under [Syncthing](http://127.0.0.1:8384) → Settings → GUI.

## GitHub

- **Push:** on each host run `gh auth login --hostname github.com --git-protocol https --web`,
  then `gh auth status`. Home Manager configures Git to find `gh` on `PATH`.
  Skip `gh auth setup-git`: it can pin a store path in `~/.gitconfig` that
  overrides Home Manager. On existing hosts, inspect `git config --show-origin
  --get-regexp '^credential\..*\.helper$'` and remove obsolete `gh` helper
  entries and their empty resets from `~/.gitconfig` for GitHub and Gist.
  Revoke compromised sessions
  in [Authorized OAuth Apps](https://github.com/settings/applications).
  A failed `update` push leaves the commit local. Retry with `jj git push`.
- **Flake updates:** campus NAT can exhaust the anonymous API quota. Store
  an optional no-scope token with `pass insert -m nix/github-token`.
  Revoke old tokens on GitHub and replace this entry on each host.

## Desktop sudo keys

Enroll one key at a time as `hyjing` with `pamu2fcfg -u hyjing -o pam://desktop-sudo`
(`nix shell '.#nixosConfigurations.desktop.pkgs.pam_u2f'`). Combine the
registrations on a single `hyjing:<registration>:<registration>` line.
After activation, install it as `/var/lib/sudo-u2f/keys` (root:root, 0600;
parent 0700). Keep a root shell open while testing each key separately,
then the password with both unplugged. `sudo -k id -u` must print `0` each time.

## Check access after switching

Keep a working session open. Verify a second SSH connection from another
host on the tailnet before disconnecting. Inspect both listeners and
`sudo nft list ruleset`: SSH should be reachable only over Tailscale,
and the Syncthing GUI should listen on loopback only.
