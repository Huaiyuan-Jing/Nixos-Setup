---
status: accepted (2026-09-26: supersedes ADR 0012 and ADR 0013)
---

# Remove local Ollama and its models from the desktop

The desktop no longer runs Ollama. `modules/ollama/` and its import in `hosts/desktop/default.nix` are gone, `mesh.ports.ollama` and the desktop's `securityExposure.tailnetTCPPorts` entry are gone, and `checks/05-desktop-ollama.nix` is replaced by `checks/05-no-ollama.nix`, which pins the removal: no host enables `services.ollama`, the ollama CLI is not installed, 11434 is out of the mesh, the exposure table and both firewall lists, and the module, the old checks and the old references stay gone. Every model in the local Ollama store was deleted by hand.

Context: ADR 0012 reintroduced local serving for the Qwen3.6-35B-A3B LynnStyle pack and ADR 0013 exposed it to the tailnet. A tuning pass to raise the model's context to 131,072 tokens was measured on 2026-09-26 (f16 KV is the only viable cache — 34 tok/s at a full 128k fill with ~6 layers' MoE expert slices in host RAM; q8_0 dropped to 23 tok/s and q4_0 to 12), but the user then chose to remove the local model stack entirely instead. That returns both hosts to the ADR 0010/0011 end state — no local model serving — with the desktop's GPU free for other work.

Decision:
- Delete `modules/ollama/` and its import in `hosts/desktop/default.nix`.
- Remove `mesh.ports.ollama`; the desktop's tailnet exposure is `[mesh.ports.ssh]` again.
- Replace `checks/05-desktop-ollama.nix` with `checks/05-no-ollama.nix`, which pins the removal the same way `checks/19-no-local-models.nix` pins the llama-prism removal.
- Delete every model from the local Ollama store — `qwen3.6-35b-a3b-q3`, its backup tag, `qwen3.6-35B-LynnStyle-128k`, `nomic-embed-text-v2-moe`, `gemma4:e2b` — via `ollama rm`. Models were runtime state, so nothing in Nix changes for them; the store's `models/` tree is left empty.
- Keep ADR 0012/0013 and `checks/19-no-local-models.nix` as history; their bodies are untouched, only the superseded ADRs' status lines record this decision.

Considered options: keeping Ollama with the 128k-context tuning (rejected — the user asked for full removal); disabling the service but leaving the ~38 GB of blobs on disk (rejected — the request includes deleting the models); deleting only the Qwen pack and keeping the embedding/gemma models (rejected — the request says all locally stored models).

Consequences: `http://desktop:11434` stops answering once the desktop's next switch lands (the running service keeps serving until then); the ~15 GiB of VRAM the loaded model held is freed. Ollama's state directory `/var/lib/ollama` remains on disk with an empty `models/` tree and CLI history — removing the directory itself needs root. The Framework laptop is unchanged and takes effect on its next switch.
