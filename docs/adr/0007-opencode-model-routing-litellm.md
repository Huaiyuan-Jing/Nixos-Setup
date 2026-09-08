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
- *402 stickiness*: litellm has no native 402 class, so quota exhaustion is approximated with a per-deployment fuse — `model_info = { allowed_fails: 1, cooldown_time: 3600 }` on the DeepSeek deployments only, so an exhausted prepaid account is not re-probed every request. *(Superseded 2026-09-08: the fuse now sits on the OpenCode Go deployments too — Go usage hard-stops — alongside direct DeepSeek.)* Transient 429/5xx keep their default short cooldowns and recover automatically. Verified-approximate, not exact; revisit if rollout proves the fuse insufficient.
- *Model IDs*: aliases default to DeepSeek-first with the wire names opencode already exposes (`deepseek/deepseek-v4-pro`, `deepseek/deepseek-v4-flash`) and Gemini as backstop (`gemini/gemini-2.5-pro`, `gemini/gemini-2.5-flash`); *(superseded 2026-09-08: aliases now default to OpenCode Go-first — `openai/deepseek-v4-pro`, `openai/kimi-k2.7-code`, `openai/deepseek-v4-flash` at order 1 via `https://opencode.ai/zen/go/v1` — with direct DeepSeek at order 2 and Gemini third, see the update below)* the whole chain is configurable via the `llmRouter.models` option. Free-tier (GitHub Copilot, Ollama Cloud) is deferred: Copilot needs its own device-flow auth under the service user and its live model list 404s, Ollama Cloud's base URL is unverified — they slot into the `quick` alias as extra deployments once confirmed.

---

**Update (2026-09-07, superseded 2026-09-08)**: The `coding` and `quick` alias chains now use DeepSeek V4 Flash as order 1 with the quota cooldown fuse, while DeepSeek V4 Pro remains head of `reasoning`; Gemini remains the auto-renew backstop at order 2 for coding/quick and order 2 for reasoning. Provider keys are rendered by `scripts/llm-router-up.sh` from `pass` entries `litellm/deepseek` and `litellm/gemini`. `checks/16-opencode-router.nix` pins the chain shapes per host.

---

**Update (2026-09-08)**: The user subscribed to the OpenCode Go plan ($10/month), so every alias chain is now headed by a Go deployment served from the shared OpenAI-compatible endpoint `https://opencode.ai/zen/go/v1` (`openai/<model-id>` + `api_base`): `reasoning` = Go DeepSeek V4 Pro, `coding` = Go Kimi K2.7 Code, `quick` = Go DeepSeek V4 Flash. The direct prepaid DeepSeek deployments move to order 2 and Gemini remains the fuse-less auto-renew backstop at order 3 on all three aliases. Go usage hard-stops at $12/5h, $30/week, $60/month, so Go deployments carry the same quota cooldown fuse as the DeepSeek deployments. New pass entry `litellm/opencode-go` renders `OPENCODE_GO_API_KEY` into `/run/llm-router.env` alongside `DEEPSEEK_API_KEY` and `GEMINI_API_KEY`. `checks/16-opencode-router.nix` pins the three chain shapes per host.
