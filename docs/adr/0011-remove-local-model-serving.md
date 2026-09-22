---
status: accepted (2026-09-21: supersedes ADR 0009 and the Ternary-server clause of ADR 0010; the no-local-model-serving clause is superseded by ADR 0012, 2026-09-22, while the llama-prism removal stands)
---

# Remove the Ternary-Bonsai model server: no local model serving on either host

The Ternary-Bonsai 2 27B server and all llama-prism components are removed. The desktop no longer serves any model: model access goes through opencode's native providers (ADR 0008). The service module `modules/llama-prism/`, the PrismML fork build `pkgs/llama-prism.nix` and its `packages.x86_64-linux."llama-prism"` flake output, the `llamaPrism` port (11435) in the mesh declaration and the desktop's tailnet exposure table, and the Bonsai probe in `scripts/security-wizard.sh` are all gone, and `CONTEXT.md` drops the `Ternary model server` glossary entry. `checks/19-llama-prism.nix` is replaced by `checks/19-no-local-models.nix`, which pins the removal: no host may declare a llama-prism service, 11435 stays out of the mesh/exposure/firewall, the removed files stay deleted, and the removed references stay removed.

Context: the desktop ran the pinned PrismML llama.cpp fork (`9a9394a`) against the `PQ2_0` pack, fully GPU-resident with a `q4_0` KV cache at the 262,144-token maximum, tailnet-only on port 11435 (ADR 0009; ollama had already been removed, ADR 0010). Image input via the Q8_0 mmproj pack was added and verified on 2026-09-21, hours before the removal decision. The user decided to stop running local inference entirely; nothing else consumed the endpoint.

Decision:
- Remove `services.llama-prism` from `hosts/desktop/default.nix` and drop the module import from `modules/system/common.nix`.
- Delete `modules/llama-prism/`, `pkgs/llama-prism.nix` and the `packages.x86_64-linux."llama-prism"` flake output.
- Remove the `llamaPrism` port (11435) from `modules/mesh/mesh.json` and from the desktop's `securityExposure.tailnetTCPPorts`.
- Replace `checks/19-llama-prism.nix` with `checks/19-no-local-models.nix`; update `checks/05-no-ollama.nix`'s note (no local model server remains).
- Remove the Bonsai runtime probe from `scripts/security-wizard.sh`; remove the `Ternary model server` term from `CONTEXT.md`.
- Delete the runtime weights on the desktop (`~/models/gguf/Ternary-Bonsai-2-27B-PQ2_0.gguf`, 7.2 GB, and `Ternary-Bonsai-2-27B-mmproj-Q8_0.gguf`, 0.63 GB) — the config never owned them. The service stops on the next switch, freeing its ~13.7 GiB of VRAM; the old store paths age out with the next GC.

Considered options: keeping the service declared but disabled (rejected — it would keep a pinned ROCm fork build, a mesh port and a firewall declaration alive for a server nobody runs); keeping `pkgs/llama-prism.nix` as an opt-in flake output (rejected — an uncached multi-hour ROCm build maintained for no consumer); removing only the service and keeping the weights (rejected — the point is to reclaim the disk and VRAM; there is no other runtime for `PQ2_0`/`PTQ1_0` packs, since stock llama.cpp rejects them).

Consequences: the desktop's full 16 GiB VRAM budget is free for games and other GPU work; no model endpoint depends on the desktop being up and on the tailnet; `llama-server`/`llama-cli`/`llama-bench` disappear from both hosts' systems; reintroducing local model serving requires a new ADR and check, and the ThinkPad takes effect on its next switch.
