---
status: accepted (supersedes the ollama-coexistence clause of ADR 0009; the Ternary-server-survives clause is superseded by ADR 0011; the ollama removal is superseded by ADR 0012, 2026-09-22)
---

# Remove local ollama from both hosts; only the Ternary model server remains

Local ollama is removed from both hosts, together with the tools that only existed to reach it: the ollama CLI package, the `llmit` flake input (an Ollama-only commit-message assistant), and the fish helpers (`localcode`, `llmit`) that pointed at the desktop's server. The Ternary-Bonsai 2 27B server on PrismML's llama.cpp fork (ADR 0009) stays and becomes the desktop's only model server.

Context: the desktop ran ollama (ROCm, tailnet-bound on 11434) alongside the Ternary model server, holding nine local model blobs (11-17 GB each) in `/var/lib/ollama`. With the shared 16 GiB GPU, measured idle VRAM was 13.2 GiB for llama-prism plus 1.6 GiB for a warm ollama backend — a near-full card before any new request, and ollama's models had been superseded by the Ternary model server's endpoint. The ThinkPad never ran an ollama server; it only carried the CLI to reach the desktop. llmit depends on ollama's API by construction, so it goes with it.

Decision:
- Drop `services.ollama` and its tailnet bind/restart plumbing from `hosts/desktop/default.nix`.
- Remove the `ollama` CLI and `inputs.llmit` from `modules/home/common.nix`; drop the `llmit` flake input (the lock is pruned).
- Remove the `ollama` port (11434) from `modules/mesh/mesh.json` and the desktop's `securityExposure.tailnetTCPPorts`.
- Remove the fish `localcode`/`llmit` helpers and the ollama probes in `scripts/security-wizard.sh` (the tailnet probe now hits the Bonsai `/v1/models` endpoint).
- Replace `checks/05-ollama.nix` with `checks/05-no-ollama.nix`, which pins: no host enables `services.ollama`, neither `ollama` nor `llmit` is in `home.packages`, 11434 is absent from the mesh/exposure/firewall, and the removed references stay removed.
- Delete the downloaded model blobs (`/var/lib/ollama`, the CLI's `~/.ollama`) on each host as runtime state — the Nix config never owned them.

Considered options: keeping ollama with its models loaded on demand (rejected — even idle it held 1.6 GiB of a card the Ternary model server needs, and nothing consumed its models); keeping the CLI-only on the ThinkPad (rejected — with the desktop's server gone it has nothing to talk to, and it would re-pull the removed model stack); keeping llmit pointed at the Ternary model server (rejected — llmit speaks ollama's API only, and it is out of scope to port it).

Consequences: the desktop's full 16 GiB VRAM budget now belongs to llama-prism alone; there is no local general-purpose/generic GGUF server anymore (Bonsai plus opencode's native providers cover current use); `11434` disappears from the firewall and mesh; llmit must be re-added (with a new ADR) if it is ever ported; the ThinkPad takes effect on its next switch, and its runtime cleanup (`~/.ollama`, any local blobs) is manual.
