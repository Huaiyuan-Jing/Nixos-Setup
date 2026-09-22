---
status: accepted (2026-09-22: supersedes ADR 0010 and the no-local-model-serving clause of ADR 0011)
---

# Reintroduce local model serving: loopback Ollama on the desktop (Qwen3.6-35B-A3B Q3)

The desktop serves `nerkyor/Qwen3.6-35B-A3B-DSV4Pro-SFT-GPT56Sol-RL-Agent-GGUF` (the 14.28 GB `Q3_16G-LynnStyle-imatrix` pack, SHA-256 `eb891f23…`) through Ollama 0.34.2 on the RX 9060 XT (gfx1200, 15.9 GiB). The endpoint is loopback-only (`127.0.0.1:11434`, `openFirewall = false`), flash attention on, f16 KV cache, 65,536-token context, one parallel request, one loaded model, `OLLAMA_NO_CLOUD=1`, a 5-minute keep-alive, and the service runs at `Nice=5`/`CPUWeight=50` so a load or a long generation does not starve the desktop session. Weights are runtime state (ADR 0009 precedent), never in the Nix store: a one-shot `ollama-model-import` unit downloads the GGUF into a private cache dir, verifies the pinned SHA-256, runs `ollama create` with a pinned Modelfile, and deletes the source file. `checks/05-desktop-ollama.nix` replaces `checks/05-no-ollama.nix` and pins every one of those choices; the ThinkPad never enables the service.

Context: ADR 0010 removed the old tailnet-bound ollama and ADR 0011 removed the Ternary/llama-prism server outright. The ThinkPad has no discrete GPU, so the desktop is the only host that can run this 35B-A3B MoE: it activates ~3B of 35B parameters per token and only 10 of its 40 layers are full attention (2 KV heads, head_dim 256, partial RoPE), which is what lets a 13.3 GiB mixed-quant file decode at 45-60 tok/s on a 16 GiB card while the KV cache stays small (`llama_kv_cache` allocates 1,280 MiB for 65,536 cells at f16).

Measured on 2026-09-22 (desktop, ollama 0.34.2 / ROCm 7.2, flash attention, f16 KV, 65,536 context, 100% GPU, ~15.3 GiB VRAM total including the desktop):

| filled context | decode tok/s | prompt tok/s |
| -------------- | ------------ | ------------ |
| ~0             | 61.2         | —            |
| 12k            | 56.7         | 1,434        |
| 32k            | 53.0         | 1,349        |
| 63k            | 46.0         | 1,207        |

Method: a fresh `ollama serve` per point with `OLLAMA_CONTEXT_LENGTH=65536`, one non-streaming `/api/generate` request per context with `num_predict` set; rates are `eval_count / eval_duration` and `prompt_eval_count / prompt_eval_duration` from the response, the split comes from `ollama ps`, and VRAM from the card's `mem_info_vram_used`.

KV precision mattered more than expected: on this ROCm build the f16 flash-attention path is the fastest, q8_0 is ~1.4x slower and q4_0 ~2x slower at 63k filled, so quantization would buy context at the cost of the 40 tok/s bar. Any layer spill to CPU is catastrophic: 80k f16 spilled 5% of layers and decoded at ~2 tok/s, so the pinned context is the largest that stays fully GPU-resident with ~0.6 GiB of VRAM headroom. Quantized caches at the GPU limit do not rescue the target either: q8_0 at 96k and q4_0 at 128k both stayed 100% GPU but decoded at ~33 and ~21 tok/s at 63k filled, under the 40 tok/s bar. The old `OLLAMA_NUM_CPU` knob from the ADR-0010 era is gone: it does not exist in 0.34.2, and the old commented-out `OLLAMA_KV_CACHE_TYPE` line is now pinned to f16.

Provisioning: ollama 0.34 has no usable `hf.co` pull for this file (the registry rejects `Q3_16G-LynnStyle-imatrix` as "not a valid quantization scheme") and its Modelfile `FROM` accepts local paths or model references, not URLs. The importer therefore owns the download, and the SHA-256 check turns a truncated or tampered file into a failed unit instead of a corrupt model.

Decision:
- Add `modules/ollama/ollama.nix`, imported only by `hosts/desktop/default.nix`: enable `services.ollama` with `package = pkgs.ollama-rocm`, loopback bind, `openFirewall = false`, the pinned environment above, and the one-shot importer.
- Replace `checks/05-no-ollama.nix` with `checks/05-desktop-ollama.nix`, which pins: only the desktop enables ollama, the ROCm package, the loopback bind, the exact environment, the importer's URL/digest/`num_ctx`, and the absence of 11434 from the mesh, the exposure table and both firewall lists.
- Keep the weights out of the store: no `fetchurl`; the importer verifies the digest and hands the blob to ollama's own store, then deletes the source.
- Keep llmit, the fish helpers and the security-wizard probes removed; `checks/19-no-local-models.nix` keeps pinning the llama-prism removal.

Considered options: `services.ollama.loadModels` / `ollama pull hf.co/…` (rejected — the mixed-quant tag cannot be resolved); a Modelfile `FROM https://…` (rejected — unsupported in 0.34.2); pinning the GGUF in the Nix store (rejected — a 14 GB store object that every GC keeps alive, and it reverses ADR 0009's runtime-state precedent); q8_0 at 96k or q4_0 at 128k context (rejected — both fit 100% on the GPU but decoded at 33/21 tok/s at 63k filled, under the 40 tok/s bar); f16 at 80k or 128k with partial CPU offload (rejected — measured 2-33 tok/s); tailnet binding like the old ollama (rejected — there is no remote client; loopback matches the Syncthing-GUI precedent, and `ssh -L 11434:127.0.0.1:11434 desktop` covers remote use); llama.cpp instead of ollama (rejected — ollama was the explicit request and the ROCm runners already ship with its 0.34 package).

Consequences: while a model is loaded (up to 5 minutes after the last request) ~15.3 GiB of the card is held, so heavy GPU work will not fit — `ollama stop qwen3.6-35b-a3b-q3` frees it immediately. Loading the model while other GPU-heavy apps are open can push ollama into a partial offload with unusable speed; `ollama stop` plus a reload with the desktop quiet fixes it. The first switch after this ADR downloads 14.28 GB; re-import after `ollama rm` re-downloads. A model update changes the pinned digest and needs a rebuild. The ThinkPad takes effect on its next switch (nothing to do there).
