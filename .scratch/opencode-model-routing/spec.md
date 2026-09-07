# OpenCode Model Routing: Per-Host LiteLLM Proxy

Status: ready-for-agent

## Problem Statement

Long-running opencode sessions (matt-skills development commands that run for minutes to hours) have two unmet needs. First, cost: the session should send each subtask to the cheapest capable model instead of running every turn on one expensive model. Second, continuity: when the provider currently in use exhausts its quota — DeepSeek is prepaid with no auto-recharge, so a 402 stops work dead — the task should keep going on another provider without human intervention or aborting the in-flight work. Today neither is possible. opencode core has no cross-provider model fallback (upstream issue still open), and the installed `@kimchi-dev/opencode-kimchi` plugin only routes and falls back *within a single provider*, while its routing backend (`llm.cast.ai`) is a paid commercial service. The user has four providers authenticated (DeepSeek, Gemini, GitHub Copilot, Ollama Cloud) but only DeepSeek is wired in, and every piece of the routing is hand-written in an unmanaged `~/.config/opencode` that drifts between the two machines.

## Solution

Put a self-hosted LiteLLM proxy in front of opencode on **each** machine. opencode agents are pinned to logical **alias** models (`reasoning` / `coding` / `quick`); each alias resolves in LiteLLM to an ordered **deployment chain** across real providers (e.g. `reasoning` = DeepSeek V4 Pro → Gemini pro-class). The proxy absorbs quota exhaustion with cooldowns, ordered fallback, and retries, so opencode never sees the failure and the task is not interrupted. Routing and proxy configuration become **single-sourced in this NixOS repo** and deploy identically to both hosts; provider API keys remain per-machine secrets injected at runtime from `pass`, never committed. The kimchi plugin is removed and its orchestrator behavior (delegate each subtask to the right pinned subagent, keep itself light) is rebuilt as a custom primary agent in opencode config. A flake check asserts both hosts compute the same routing config and that no secret material leaked into the store.

## User Stories

1. As an opencode user running a long development command, I want each subtask routed to the cheapest model capable of it, so that I don't burn expensive reasoning tokens on trivial lookups.
2. As an opencode user, I want a planning/debugging/review subtask to run on a reasoning-capable model, so that hard work is not silently done by a weaker model.
3. As an opencode user, I want routine implementation and refactoring to run on a coding-tier model, so that most turns are cheap.
4. As an opencode user, I want exploration and lookup subagents to run on the quick tier, so that reading code costs as little as possible.
5. As an opencode user, I want DeepSeek to be the primary workhorse for reasoning and coding, so that I get strong output at low cost.
6. As an opencode user, I want Gemini to be the backstop that takes over automatically, so that a DeepSeek balance hitting zero does not kill my task.
7. As an opencode user, I want quota exhaustion (HTTP 429, 402, or 5xx) to trigger failover automatically, so that I don't have to watch for errors and switch manually.
8. As an opencode user, I want failover to be sticky for the session, so that the task stops bouncing back into a dead provider and wasting retries.
9. As an opencode user, I want a manual recovery command to clear the sticky state and return to the primary, so that after I top up I can go back to the cheaper provider.
10. As an opencode user, I want the failing turn itself retried once on the backstop, so that a mid-task error resumes rather than aborting the whole command.
11. As an opencode user, I want the run to stop and report clearly if the backstop also fails, so that work is never silently degraded or infinite-retried.
12. As an opencode user, I want the free-tier providers (GitHub Copilot, Ollama Cloud) used only for quick exploration subagents, so that their quality/limit volatility never touches real work.
13. As an opencode user, I want the orchestrator to delegate subtasks to the right pinned subagent rather than doing everything inline, so that long commands actually spread work across the tier-appropriate models.
14. As the repo maintainer, I want the routing and proxy config declared once and shared by both hosts, so that I never edit the same routing rules twice or let them drift.
15. As the repo maintainer, I want the opencode routing config declaratively managed, so that the hand-written `~/.config/opencode` stops being a second, unsynced source of truth.
16. As the repo maintainer, I want every provider API key to come from `pass` at runtime, so that no secret enters the public repo and ADR 0002 stays intact.
17. As the repo maintainer, I want the proxy bound to loopback only, so that the firewall allowlist and threat model (ADR 0003) are unchanged.
18. As the repo maintainer, I want the kimchi plugin, its auto agent, and its provider removed cleanly, so that there is one routing path, not two fighting over the same messages.
19. As the repo maintainer, I want the orchestrator's delegate-by-subtask behavior preserved as a custom primary agent, so that removing kimchi does not regress the long-command workflow.
20. As the repo maintainer, I want a flake check that both hosts compute identical routing config, so that any divergence trips `nix flake check --no-build`.
21. As the repo maintainer, I want a flake check that no secret material is present in the evaluated config, so that a leak is caught at evaluation, not after it ships.
22. As an operator of either host, I want a LiteLLM process per machine (not one shared instance), so that a single machine going down never strands the other.
23. As an operator, I want the proxy to come back automatically on reboot, so that opencode routing works without manual steps after a restart.
24. As the repo maintainer, I want AGENTS.md and the domain glossary updated to name the alias/tier/deployment-chain concepts, so that future agents work from accurate facts.
25. As the repo maintainer, I want `nix flake check --no-build` green on both hosts, so that the routing change is verified at evaluation before any switch.

## Implementation Decisions

- A shared system module introduces the per-host LiteLLM proxy service. Its option interface is the routing fabric: alias definitions and deployment chains, kept loopback-bound. A shared home-manager module introduces the opencode side: the provider pointing at the local proxy and the agent definitions (primary orchestrator plus `planner`/`coder`/`explore`/`general`/`quick`/`reviewer`) pinned to the aliases.
- Three aliases, fixed: `reasoning` = DeepSeek V4 Pro → Gemini pro-class; `coding` = DeepSeek V4 Flash → Gemini mid-tier; `quick` = free-tier first (Copilot/Ollama Cloud) → DeepSeek Flash → Gemini low-tier. The backstop is always Gemini because it auto-renews and therefore never interrupts on an empty balance.
- Provider roles are fixed: DeepSeek is primary; Gemini is backstop; GitHub Copilot and Ollama Cloud are free-tier and usable only by the quick tier. This is deliberate and not configurable per-host.
- The kimchi plugin, its `kimchi-auto` primary agent, and the kimchi provider are removed. Orchestrator behavior is rebuilt as a custom primary agent definition whose system prompt encodes: keep yourself light, delegate each subtask to the tier-appropriate pinned subagent, and report when the backstop fails.
- Quota-exhaustion semantics live in the proxy, not opencode: HTTP 429/402/5xx are treated as exhaustion; 401/403 are not. 402 (balance) is sticky for the session until a manual recovery action; transient 429/5xx cool down and recover automatically. The failing request retries once on the backstop.
- Secrets never enter the repository: provider keys are read at runtime from the per-machine `pass` store and handed to the proxy process (mirroring the `vpn-up.sh` / ssh.nix runtime-secret pattern). The opencode config contains only a loopback base URL and no secret.
- Both hosts import the same two modules and set nothing machine-specific; there is no per-host value to declare, so the mesh table is not touched. Each machine runs its own proxy on loopback (no single point of failure), so the firewall table is unchanged.
- Verification stays at the existing flake-check seam: a new auto-registered check asserts that both hosts' computed routing/proxy configs are identical, loopback-bound, and free of literal secret material. It absorbs nothing from existing checks but follows their per-host assert pattern.

## Testing Decisions

- A good test asserts the evaluated configuration of each host — the external behavior is "what routing and proxy config this host computes" — never the internals of the module or which file sets an option.
- The modules under test are the shared proxy module and the shared opencode-config module, observed through both hosts' computed config at the flake-check seam.
- The one seam is `nix flake check --no-build`; no new runtime or unit test harness is introduced.
- Prior art: the Syncthing pairing check (identical-across-hosts assertion), the flex-language check (home-manager config comparison across hosts), and the school-VPN check (pins that secrets come from `pass`, never the repo). The firewall check's pinned allowlist must stay green, proving the proxy adds no exposure.

## Out of Scope

- Native opencode model fallback (upstream issue, unmerged) — we adopt LiteLLM now and can simplify if core support lands.
- Any change to the firewall allowlist or the sysctl baseline; the proxy binds loopback only.
- Per-message semantic routing (kimchi's classifier) and kimchi's proactive compaction — deliberately dropped; opencode core compaction remains.
- Alternative routing fabrics already rejected: a kimchi fork, a custom opencode plugin, OpenRouter (paid), RouteLLM (dormant), Portkey (static rules).
- Changing the secret store itself — `pass` remains the only secret store (ADR 0002, 0006).
- Adding per-host machine-specific routing values; the design intentionally has none.

## Further Notes

- Architecture decision recorded in `docs/adr/0007-opencode-model-routing-litellm.md`; this spec is its implementation plan.
- The domain glossary lives at `~/.config/opencode/docs/CONTEXT.md` today; because the config is now single-sourced in this repo, the glossary should be relocated alongside the config during implementation so both machines share one copy.
- Open items to verify at implementation time (do not block this spec): how LiteLLM is packaged on NixOS (nixpkgs package vs the existing rootless docker module); the exact LiteLLM cooldown/402 configuration so balance-exhaustion is sticky while transient 429 recovers; and the concrete model IDs available on each provider (read from live auth, not assumed).
