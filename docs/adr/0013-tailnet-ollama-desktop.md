---
status: superseded by ADR 0014 (2026-09-26: local ollama and its models were removed); it had superseded the loopback-only clause of ADR 0012 (2026-09-22)
---

# Expose the desktop's Ollama to the tailnet

The desktop's Ollama now binds `0.0.0.0:11434`, and `11434` moves into the mesh declaration (`mesh.ports.ollama`) and the desktop's `securityExposure.tailnetTCPPorts`, so other tailnet hosts reach the model server directly at `http://100.87.13.45:11434` while the desktop keeps `http://127.0.0.1:11434` on loopback. `openFirewall` stays `false` and the port is opened only on `tailscale0`: the global allowlist is untouched, no physical interface accepts it, and the ThinkPad never opens it (it does not run the service). Everything else in ADR 0012 — the ROCm package, flash attention, f16 KV, the 65,536-token context, one parallel request, one loaded model, `OLLAMA_NO_CLOUD=1`, the 5-minute keep-alive, `Nice=5`/`CPUWeight=50`, and the model-as-runtime-state rule — is unchanged.

Context: ADR 0012 rejected a tailnet bind because "there is no remote client" and pointed at `ssh -L 11434:127.0.0.1:11434 desktop` for remote use. The user now wants to run inference from the other node directly, without the forwarded socket, and asked for both loopback and tailnet reachability. Ollama takes a single bind address, so `0.0.0.0` is the only value that serves both; the firewall, not the bind, scopes reachability to the tailnet.

Decision:
- `modules/ollama/ollama.nix`: `host = "0.0.0.0"`, `port = mesh.ports.ollama` (the mesh declaration now owns the number), `openFirewall = false`.
- `modules/mesh/mesh.json`: add `"ollama": 11434` to `ports`.
- `hosts/desktop/default.nix`: `securityExposure.tailnetTCPPorts = [mesh.ports.ssh mesh.ports.ollama]`.
- `checks/05-desktop-ollama.nix`: pin the `0.0.0.0` bind and declared port, require 11434 on `tailscale0` for the desktop only, and keep 11434 out of the global allowlist and off the ThinkPad.

Considered options: keeping loopback plus the SSH forward (rejected — the user wants a direct tailnet client); binding the tailnet IP alone (rejected — it would drop loopback, and the user asked for both); binding `0.0.0.0` with a global firewall port (rejected — exposes the model server on any physical network the desktop joins, violating the exposure table's tailnet-only rule); setting `OLLAMA_ORIGINS` (not needed — CORS only constrains browsers, and non-browser API clients are unaffected).

Consequences: any device on the tailnet can reach the unauthenticated Ollama API and occupy the GPU for up to the 5-minute keep-alive; the tailnet is device-authenticated and the same trust boundary already admits SSH, so this matches the existing posture. `ss -tlnp` shows `0.0.0.0:11434`, but only `tailscale0` accepts connections. Remote use becomes `OLLAMA_HOST=http://desktop:11434` (or the tailnet IP) with no port-forward; `ssh -L` still works. The ThinkPad config is unchanged and takes effect on its next switch.
