# Runbook: Security Rotation

Use when the PGP identity is rotated, credentials leaked, or the public repository must be recreated with clean history (ADR 0002). The steps are ordered by dependency: rotate credentials, then keys, then rebuild, then recreate the repository. The interactive wizard was deleted in favour of this runbook (ADR `docs/adr/0015-onboarding-runbook.md`).

## Rotate exposed credentials

- **Posteo**: change the account password (https://posteo.de/en/settings → My account → Password). The old password is in the public git history.
- **Gmail**: revoke the app password for `ls.hyjing@gmail.com` (https://myaccount.google.com/apppasswords); create a replacement only if something still uses it.

## Rotate the UIUC password

The campus password feeds three consumers across the two Hosts: the `IllinoisNet` and `eduroam` WiFi profiles (WPA2-Enterprise), and the school VPN via `pass vpn/uiuc` (ADR `docs/adr/0006-school-vpn-access.md`). NetworkManager keeps its own copy of the WiFi secret, so a reset must be pushed into **both** profiles on **both** Hosts. `scripts/uiuc-wifi.sh` does the NetworkManager side; it finds profiles by SSID, so the per-Host naming (`eduroam` on the Framework, `eduroam-manual` on the desktop) does not matter. Note the two failure modes seen in practice: resets take **up to 20 minutes** to sync (https://answers.uillinois.edu/illinois/63366), and every failed login extends the account lockout — while auth is failing, stop the WiFi from retrying with the stale secret (`pause` below).

1. Reset the password at https://identity.uillinois.edu (Duo). If self-service recovery fails, call UIUC Tech Services (217-244-7000) to unlock.
2. Stop retries while the account may be locked — on each Host:

   ```bash
   scripts/uiuc-wifi.sh pause
   ```

3. Wait for the sync window, then record the new password where the VPN reads it:

   ```bash
   pass insert -m -f vpn/uiuc     # line 1 = NetID, line 2 = new campus password
   ```

   The pass store is per Host; copy the entry over the tailnet instead of retyping it on the other Host:

   ```bash
   pass show vpn/uiuc | ssh hyjing@<other-host> pass insert -m -f vpn/uiuc
   ```

4. Push it into the WiFi profiles — NetworkManager keeps its own copy of the secret. `apply` also re-asserts server-certificate validation (`ca-cert` + `domain-suffix-match wireless.illinois.edu`, the CN the RADIUS presents), so a rogue AP with a different certificate is rejected. On each Host:

   ```bash
   scripts/uiuc-wifi.sh apply
   ```

5. Verify once (forces a fresh EAP exchange), then restore autoconnect — `wpa_supplicant` must show `EAP-MSCHAPV2: Authentication succeeded`. Run this on the Host you are sitting at: it drops and redials the WiFi, which on the desktop also takes tailscale down for a moment.

   ```bash
   scripts/uiuc-wifi.sh verify
   scripts/uiuc-wifi.sh resume     # only after a successful verify
   ```

   If it still fails, the password has not synced or the account is locked: wait, do not hammer it. `verify` restores the autoconnect value it found, so if you came through `pause` the WiFi stays parked until `resume`.

Nothing else consumes the password: `scripts/vpn-up.sh` reads `vpn/uiuc`, and other devices (phones) keep their own saved copy.

## Revoke old PGP keys (best effort)

```bash
gpg --list-secret-keys   # look for lucien@posteo.com identities
gpg --gen-revoke <KEYID> # once per old key; writes the .rev file
gpg --import <KEYID>.rev
gpg --keyserver keys.openpgp.org --send-keys <KEYID>
```

Rotation is the real defense: leaked copies of a private key cannot be un-leaked.

## Generate the shared identity keypair

On the Framework laptop — the primary key stays there:

```bash
gpg --batch --quick-generate-key "HuaiYuan Jing <lucien@posteo.com>" ed25519
gpg --batch --quick-add-key "$(gpg --list-keys --with-colons lucien@posteo.com | awk -F: '$1=="fpr"{print $10; exit}')" cv25519 encrypt 0
gpg --list-keys --with-colons lucien@posteo.com | awk -F: '$1=="fpr"{print $10; exit}'   # fingerprint
```

Modern gpg pre-generates a revocation certificate for every new key: copy `~/.gnupg/openpgp-revocs.d/<FPR>.rev` somewhere offline (USB stick, second drive, printed). It is the only way to kill the identity if the primary key is ever lost.

## Per-host secrets (pass + Syncthing GUI)

On each Host:

```bash
gpg --list-keys lucien@posteo.com   # uid must show [ultimate] — without it pass cannot encrypt
fpr=$(gpg --list-keys --with-colons lucien@posteo.com | awk -F: '$1=="fpr"{print $10; exit}')
printf '%s:6:\n' "$fpr" | gpg --import-ownertrust
pass init "$fpr"
pass insert syncthing/gui-password
```

Move the signing/encryption subkeys to the other Host over the tailnet:

```bash
gpg --armor --export-secret-subkeys <FPR> | ssh hyjing@<other-host> gpg --import
```

Then lock down the Syncthing GUI on each Host: open `http://127.0.0.1:8384` → Actions → Settings → GUI → set a strong password → save.

## GitHub API token (flake updates)

`nix flake update` resolves every branch-tracking `github:` input through `api.github.com`. Unauthenticated requests share the public IP's 60 requests/hour quota, which the campus NAT exhausts quickly; the update then stops with `HTTP error 403 ... API rate limit exceeded`. Each Host keeps a no-scope token in pass, and the `update` function passes it to Nix through `NIX_CONFIG` for that command only, so it is never written outside the pass store.

Create a classic token with **no scopes** on one Host (Settings → Developer settings → Personal access tokens → Tokens (classic); a fine-grained token with public-repository read-only access also works), then store it:

```bash
pass insert -m nix/github-token
```

Copy it to the other Host over the tailnet rather than creating a second token:

```bash
pass show nix/github-token | ssh hyjing@<other-host> pass insert -m -f nix/github-token
```

Verify the token authenticates and the quota is 5,000/hour:

```bash
curl -sS -H "Authorization: Bearer $(pass show nix/github-token)" \
  https://api.github.com/rate_limit |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["resources"]["core"]["limit"])'
```

Rotate by revoking the old token on GitHub, re-running `pass insert -m -f nix/github-token`, and repeating on the other Host. Without the pass entry, `update` warns and falls back to the shared unauthenticated quota, so it still works off campus.

## GitHub push credential (gh)

The repository lives at `https://github.com/Huaiyuan-Jing/Nixos-Setup.git` (ADR 0021). Fetching is anonymous; pushing — including the one at the end of `update` — authenticates through gh's credential helper, whose OAuth token sits in each Host's keyring. Nothing goes into pass or the repo. Log in once per Host:

```bash
gh auth login --hostname github.com --git-protocol https --web
gh auth setup-git
```

Verify:

```bash
gh auth status                              # logged in to github.com, git protocol https
git config --get-regexp '^credential\.'     # expects ... gh auth git-credential
```

Revoke at https://github.com/settings/applications (Authorized OAuth Apps → GitHub CLI), then log in again on each Host. Optionally drop the scope gh does not need here: `gh auth refresh -h github.com --remove-scopes admin:public_key`. When gh is logged out, `update` warns at the start, and its push then fails at once (`GIT_TERMINAL_PROMPT=0`, empty `GIT_ASKPASS`) instead of prompting or opening an askpass dialog; the commit stays local for a later `jj git push`.

## Desktop sudo security keys

Desktop's `sudo` accepts a touch on either registered YubiKey or the account
password. This is an alternative, not a second factor; other PAM services and
Framework are unchanged. NixOS creates `/var/lib/sudo-u2f` (`root:root`, mode
`0700`); its `keys` file (`root:root`, mode `0600`) is enrollment state outside
the repo and Nix store. The type of credential is independent of SSH.

To re-enroll, run `pamu2fcfg -u hyjing -o pam://desktop-sudo` as `hyjing` with
only one key inserted at a time. If `pamu2fcfg` is not installed, use the flake's
package: `nix shell '.#nixosConfigurations.desktop.pkgs.pam_u2f'`.
Build a single `hyjing:<USB-A registration>:<USB-C registration>` line from the
two outputs (keep the username only once). After activating the Desktop
configuration, install the mapping at the path above.
Listing USB-A first does not guarantee which key blinks if both are inserted.
Keep a root shell open while testing each key on its own and then the password
with both unplugged. In each test use `sudo -k id -u` to ignore any cached
authentication; the command must print `0`.

## Switch every Host and verify

Apply on each Host. Each selected kernel comes from Chaotic's binary cache:

```bash
sudo nixos-rebuild boot --flake '.#<host>' && sudo reboot
```

Before switching, make sure `~/.ssh/authorized_keys` holds every Host's public key (sshd is pubkey-only).

Runtime probes, per Host (ports come from `modules/mesh/mesh.json`):

```bash
ss -tlnp | grep -E ':(22|8384)'                        # 8384 loopback only; 22 gated to tailscale0
sudo nft list ruleset | grep -E '22|22000'
sysctl net.ipv4.tcp_syncookies kernel.kptr_restrict    # expect 1 and 2
ssh hyjing@$(tailscale ip -4 <other-host>)             # tailnet ssh between Hosts
```

## Recreate the public repository (only after a leak)

Make sure every change is committed and pushed to the old remote first, then:

1. https://github.com/Huaiyuan-Jing/Nixos-Setup/settings → Danger Zone → Delete this repository.
2. https://github.com/new → new public repository `Nixos-Setup` (no README, no .gitignore, no license).
3. Rebuild a single-commit history and push:

```bash
jj new root && jj commit -m 'initial: NixOS configuration (recreated history)'
jj bookmark move master --to @-
jj git fetch --remote origin
jj git push --remote origin --bookmark master
```

4. Verify the fresh history contains no sensitive files:

```bash
jj file list -r master | grep -iE 'password|private|secret|accounts'
```
