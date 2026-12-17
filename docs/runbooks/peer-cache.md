# Signed Nix cache between desktop and framework

After activating the configuration on each host, the server stays inactive
until its private signing key exists. It binds the host's Tailscale IPv4
address on TCP 5000. The firewall only accepts the paired address on
`tailscale0`. The peer can read store paths and supply executable system
packages, so verify the public key on the sending host before trusting it.

## Pair with an existing SSH trust relationship

From the checkout, first run `python3 scripts/peer-cache.py init` on **both**
machines, then `python3 scripts/peer-cache.py pair` on **each**. `init` keeps
existing keys. `pair` uses the pinned SSH host key for the peer's Tailscale
IP to read its public key and active system path. It verifies that path's
cache signature before installing the public key, and refuses changed keys.
If the SSH host key is not already known, verify it on the other console
first or use the manual steps below.

## Manual pairing

1. On **each** host, generate its own key once:

   ```sh
   sudo install -d -m 0755 /var/lib/nix-peer-cache
   sudo sh -eu -c '
     cd /var/lib/nix-peer-cache
     test ! -e signing-key
     umask 077
     nix-store --generate-binary-cache-key "$1-1" signing-key "$1.pub"
     chmod 0644 "$1.pub"
   ' sh "$(hostname)"
   sudo systemctl start nix-serve
   systemctl is-active nix-serve
   ss -ltn 'sport = :5000'
   sha256sum "/var/lib/nix-peer-cache/$(hostname).pub"
   ```

2. Transfer **only** `desktop.pub` to Framework and `framework.pub` to
   desktop using an authenticated channel. Compare `sha256sum` with the
   sending terminal. From the receiving directory:

   ```sh
   # On Framework; on desktop use framework.pub instead.
   sudo install -m 0644 desktop.pub /var/lib/nix-peer-cache/desktop.pub
   ```

3. From each receiving host, check `curl --fail http://PEER_IP:5000/nix-cache-info`
   using the other host's `tailnetIP` from `modules/mesh/mesh.json`. A build
   prints `Using signed … cache` when the peer is reachable and its key is
   installed. The key and substituter are scoped to foreground and scheduled
   builds. If the one-second probe fails they use the usual caches.

To revoke trust, remove the peer's `.pub` file on the receiving side and
stop any running builds using it. To disable serving, stop `nix-serve` and
move the signing key out of its configured path. Keep private keys outside
the checkout and Nix store.
