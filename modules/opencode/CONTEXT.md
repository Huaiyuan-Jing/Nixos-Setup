# OpenCode Model Routing

Vocabulary for how opencode (the AI coding agent) routes work across the user's model providers: which model handles which task, and what happens when a provider's quota runs out mid-task. Single-sourced in this repo (co-located with the config it describes); see ADR 0007.

## Tiers

**Tier**:
A semantic capability class used to route a unit of work to a model. Three tiers: `reasoning` (planning, architecture, debugging, review), `coding` (implementation, refactoring, tests), `quick` (lookups, summaries, exploration).
_Avoid_: level, mode, profile

**Tier top**:
The highest-ranked model currently assigned to a tier. When a message is routed to a tier, the tier top is what actually runs.

## Providers and roles

**Primary provider (主力)**:
The provider that carries the bulk of the work because it is smart enough and cheap. Currently the OpenCode Go plan, a $10/month subscription served from a single OpenAI-compatible endpoint, heads every tier with a different model: DeepSeek V4 Pro heads `reasoning`, Kimi K2.7 Code heads `coding`, DeepSeek V4 Flash heads `quick`. Go is quota-bounded (see Quota-bounded provider).
_Avoid_: main, default

**Quota-bounded provider**:
A provider whose included or prepaid usage does not auto-recharge, so exhaustion is sticky until a manual top-up or the plan's window/budget reset. Currently both the OpenCode Go plan (usage hard-stops at $12/5h, $30/week, $60/month) and the direct prepaid DeepSeek account. Their deployments carry the quota cooldown fuse so an exhausted account is not re-probed on every request; the auto-renewing backstop carries no fuse.
_Avoid_: prepaid, pay-as-you-go (too vague)

**Backstop provider (兜底)**:
The provider that takes over when the head provider of a tier is exhausted, chosen for being least likely to interrupt the task. Currently Gemini, because it auto-renews and therefore never stops on an empty balance.
_Avoid_: fallback provider (reserved for intra-provider model swap, see Failover)

**Free-tier providers**:
GitHub Copilot and Ollama Cloud. Meter-free, but each has its own usage caps. They are only used for `quick`-class subagent work (exploration), never for primary or backstop duties. Not wired into the default chain yet (see ADR 0007).

## Failover

**Quota exhaustion**:
The condition that marks a provider unavailable for the session. Triggered by HTTP 429 (rate limit), 402 (insufficient balance), or 5xx (server error). Auth failures (401/403) are NOT quota exhaustion. Exception: a quota-bounded provider's plan-budget hard stop can surface as 401/402/429 (key/plan dependent) — on OpenCode Go and DeepSeek, repeated 401/402/429 after earlier successes should be treated as exhaustion.
_Avoid_: rate limit, out of balance (these are causes, not the state)

**Sticky failover**:
Once a provider is marked exhausted it stays out of rotation for the rest of the session, so the task does not bounce back into a dead provider and burn money on retries. Cleared only by manual recovery or a new session.
_Avoid_: transient, per-request failover

**Manual recovery**:
The user action that clears sticky failover state and returns traffic to the tier's head provider (e.g. after topping up the balance).

**Cross-provider failover**:
Moving a still-running task to a *different provider's* model after quota exhaustion (every tier: OpenCode Go → direct DeepSeek → Gemini). Contrast with **intra-provider fallback**, which swaps to another model of the *same* provider.
_Avoid_: failover (alone, ambiguous — always state which axis)

**Sticky backstop**:
The failover outcome where the backstop provider (Gemini) carries the rest of the session after quota exhaustion; because it auto-renews it is the last link in the chain and the guarantee that the task is not interrupted.

## Routing fabric

**Alias (model alias)**:
A logical model name (e.g. `reasoning`, `coding`, `quick`) that an opencode agent is pinned to, which the routing fabric resolves to an ordered chain of real provider deployments. The routing fabric, not opencode, decides which physical model answers.
_Avoid_: model name, deployment (alias is the client-facing name; deployment is a concrete provider model)

**Deployment chain**:
The ordered list of real provider+model pairs behind one alias, e.g. `reasoning` = Go DeepSeek V4 Pro → direct DeepSeek V4 Pro → Gemini pro; `coding` = Go Kimi K2.7 Code → direct DeepSeek V4 Flash → Gemini flash; `quick` = Go DeepSeek V4 Flash → direct DeepSeek V4 Flash → Gemini flash. The fabric walks the chain when the head deployment exhausts or errors.
_Avoid_: fallback list (chain is the full ordered set, not just the fallback tail)

**Routing fabric**:
The layer that owns alias resolution and cross-provider failover. Currently a self-hosted LiteLLM proxy per machine (`modules/llm-router`).

## Delegation

**Subagent**:
A named opencode agent (e.g. `@explore`, `@general`, `@planner`, `@coder`, `@reviewer`) with its own fixed model binding and role. A subtask delegation references a subagent by name; it cannot carry a model. Therefore "pick the right model for this subtask" is implemented as "pick the right subagent".

**Delegation**:
Spawning a subagent from the orchestrating agent to handle a unit of work. Distinct from **model switching**, which keeps the same agent but changes its underlying model.
