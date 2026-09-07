# OpenCode model routing through per-host LiteLLM proxies

Long-running opencode sessions need (1) cost-effective routing across providers — DeepSeek as primary (smart + cheap), Gemini as backstop (auto-renews, so it never stops on an empty balance), GitHub Copilot / Ollama Cloud free tier for `quick`-class subagent lookups only — and (2) cross-provider quota-exhaustion failover (HTTP 429/402/5xx) so a task is never interrupted mid-run.

opencode core has no model/provider fallback (open issue #7602, unmerged), and the installed `@kimchi-dev/opencode-kimchi` plugin only falls back *within a single provider* while its routing backend (`llm.cast.ai`) is a paid commercial service. We decided to run a **per-host LiteLLM proxy in front of opencode**. opencode agents are pinned to alias models (`reasoning` / `coding` / `quick`); each alias is a LiteLLM deployment chain (e.g. `reasoning` = DeepSeek V4 Pro → Gemini pro-class). The proxy absorbs exhaustion with cooldowns + ordered fallback + retries, so opencode never sees the failure.

**Status**: accepted (pending final design confirmation, 2026-09-07)

**Considered options**:
- *Fork kimchi to make its router cross-provider* — rejected: heavy long-term code ownership; opencode plugin API gaps (issue #47040/#47039: no typed HTTP status in error surface) make robust failure detection fragile.
- *Custom opencode plugin* — rejected for the same reason; kept as a fallback if LiteLLM proves insufficient.
- *OpenRouter* — paid SaaS (BYOK still charged 5%), violates the free/self-host constraint; used only as reference UX for ordered fallback lists.
- *RouteLLM* — dormant (last push 2024-08); a fixed strong/weak two-model pair cannot express a multi-provider failover chain.
- *Portkey gateway* — capable (MIT, self-host free) but only static-rule routing; LiteLLM is more mature and adds a beta semantic complexity router.

**Consequences**:
- One always-on LiteLLM process **per host** (no single point of failure, d2); config is **single-sourced in this repo** and deployed identically to both hosts — no per-machine duplication. Provider API keys stay **per-machine secrets injected at runtime from `pass`**, never in the repo (ADR 0002).
- The `kimchi` plugin, its `kimchi-auto` agent, and the `kimchi` provider are removed from opencode config. The orchestrator behavior (delegate subtasks to the right pinned subagent; keep itself light) is rebuilt as a **custom primary agent definition** in opencode config (decision Q10-i).
- Per-message tier classification and kimchi's proactive compaction are lost; opencode core compaction remains.
- Proxy binds **loopback only** on each host → no new firewall-table entry required (`securityExposure` unchanged).

**Resolved during implementation**:
- *Packaging*: use the nixpkgs `services.litellm` module (litellm 1.98.0), not Docker — it is declarative, ships a hardened `DynamicUser` systemd unit, binds `host`/`port`, exposes freeform `settings` (model_list/router_settings/general_settings) and an `environmentFile` for secrets, and defaults `openFirewall = false`.
- *402 stickiness*: litellm has no native 402 class, so quota exhaustion is approximated with a per-deployment fuse — `model_info = { allowed_fails: 1, cooldown_time: 3600 }` on the DeepSeek deployments only, so an exhausted prepaid account is not re-probed every request. Transient 429/5xx keep their default short cooldowns and recover automatically. Verified-approximate, not exact; revisit if rollout proves the fuse insufficient.
- *Model IDs*: aliases default to DeepSeek-first with the wire names opencode already exposes (`deepseek/deepseek-v4-pro`, `deepseek/deepseek-v4-flash`) and Gemini as backstop (`gemini/gemini-2.5-pro`, `gemini/gemini-2.5-flash`); the whole chain is configurable via the `llmRouter.models` option. Free-tier (GitHub Copilot, Ollama Cloud) is deferred: Copilot needs its own device-flow auth under the service user and its live model list 404s, Ollama Cloud's base URL is unverified — they slot into the `quick` alias as extra deployments once confirmed.

---

**Update 2026-09-07**: The user subscribed to Mistral's student coding plan, so `mistral/codestral-latest` now heads the `coding` and `quick` alias chains (order 1) with the same quota cooldown fuse as the DeepSeek deployments — the plan's monthly included usage hard-stops, so an exhausted account must not be re-probed on every request. DeepSeek V4 Flash moves to order 2 on those chains while DeepSeek V4 Pro remains head of `reasoning` (unchanged); Gemini remains the auto-renew backstop at order 3 (no fuse). New pass entry `litellm/mistral` / env var `MISTRAL_API_KEY`, rendered by `scripts/llm-router-up.sh` alongside the DeepSeek and Gemini keys. `checks/16-opencode-router.nix` pins the new chain shapes per host.
