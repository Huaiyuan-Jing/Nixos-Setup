# LiteLLM head-of-chain via ChatGPT/Codex OAuth (Astra) — approved spec

Status: ready-for-agent

Superseded: 2026-09-08 — the LiteLLM proxy architecture was removed before this landed; see `docs/adr/0008-remove-litellm-proxy-single-agent.md`. Retained as history.

Approved: 2026-09-08. Baseline commit: `232b16bb`. Research history (feasibility of reusing the opencode grant, schema/semantics comparison, rejected sharing options) stays in [`map.md`](map.md) in this directory — this spec is the approved implementation contract and supersedes that file's proposals; the map keeps its value as the record of why "point LiteLLM at opencode's auth" was not taken.

Parent effort: `.scratch/opencode-model-routing/spec.md`; architecture record `docs/adr/0007-opencode-model-routing-litellm.md`.

This spec states the intended contract. **No runtime/lifecycle claim is made**: the CLI/helper contract below is implemented and its tests pass (see Implementation status), but real device login, first live responses, and reboot behaviour are manual acceptance and are not yet verified.

## Problem statement

Every alias chain of the per-host LiteLLM proxy currently heads at the OpenCode Go plan (`https://opencode.ai/zen/go/v1`). The user has a ChatGPT/Codex subscription that serves the Astra model, and wants that subscription to head all three aliases, with the OpenCode Go deployments removed from the active config. Two constraints shape the change:

1. The credential is a **ChatGPT/Codex subscription OAuth grant**, not an OpenAI platform API key, and it must be an **independent per-host grant** — never a share of, or a pointer at, opencode's own `auth.json`.
2. "Astra" and "Astra Fast" are the **same model**, deployed as the pinned string `chatgpt/gpt-6-astra`. "Astra Fast" is the user-facing name of the model's fast service tier; its canonical wire value is `service_tier: "priority"`. No `-fast` (or otherwise invented) model id exists, and `fast` is never sent on the wire.

## Domain terms (contract wording)

- **Model**: `gpt-6-astra`, deployed as the pinned LiteLLM model string `chatgpt/gpt-6-astra` on order 1 of all three aliases. One model id.
- **Service tier**: an orthogonal request parameter on that model. `reasoning`/`coding` order 1 emit **no** `service_tier` (standard is the default); `quick` order 1 emits `service_tier: "priority"`. "Astra Fast" / the client-config spelling `fast` are user-facing names of the `priority` tier — the wire value LiteLLM sends is `priority`, never `fast`.
- Wire/name mapping, verified against primary sources:
  - Official Codex config reference — user-level config accepts `service_tier = "fast"`: "…Use `fast` or another tier advertised by the active model; `fast` maps to the request value `priority`." So `fast` is the client-config spelling; the request value is `priority`. (https://developers.openai.com/codex/config-file/config-reference.md)
  - openai/codex @ `1530f828cbaea015bc0fc53c0486e2f889a677f3`, `codex-rs/protocol/src/config_types.rs`: `SERVICE_TIER_DEFAULT_REQUEST_VALUE = "default"`; `Self::Fast => "priority"`; input `"fast" | "priority"` parses to `Fast`. (https://github.com/openai/codex/blob/1530f828cbaea015bc0fc53c0486e2f889a677f3/codex-rs/protocol/src/config_types.rs)
  - openai/codex @ same rev, `codex-rs/models-manager/models.json`: `gpt-6-astra` advertises `service_tiers[].id = "priority"`, `name = "Fast"`, `description = "2x speed, increased usage"`. (https://github.com/openai/codex/blob/1530f828cbaea015bc0fc53c0486e2f889a677f3/codex-rs/models-manager/models.json)

## Approved active configuration

### Chain shapes

Same three aliases (`reasoning`/`coding`/`quick`), three deployments each; order 1 changed:

| Alias | order 1 = `chatgpt/gpt-6-astra` | order 2 (kept) | order 3 (kept) |
|---|---|---|---|
| `reasoning` | no explicit `service_tier` (standard default) | direct DeepSeek V4 Pro — the only deployment carrying the bespoke cooldown fuse | Gemini 2.5 Pro (auto-renew; no bespoke fuse) |
| `coding` | no explicit `service_tier` (standard default) | direct DeepSeek V4 Flash — bespoke cooldown fuse | Gemini 2.5 Flash (auto-renew; no bespoke fuse) |
| `quick` | `service_tier: "priority"` (Astra Fast) | direct DeepSeek V4 Flash — bespoke cooldown fuse | Gemini 2.5 Flash (auto-renew; no bespoke fuse) |

- Order 1 on every alias is the pinned model string `chatgpt/gpt-6-astra` via LiteLLM's `chatgpt` provider, no api key (token-file auth), `mode: "responses"`. Only `quick` additionally emits `service_tier = "priority"`.
- OpenCode Go deployments (`openai/*` + `apiBase https://opencode.ai/zen/go/v1`) are **removed from the active config**: module defaults, env rendering, checks. Historical ADR entries and the map/research remain untouched as history.
- **Cooldown fuse, settled**: the custom prepaid-exhaustion fuse (`cooldown_time = 3600`, `allowed_fails = 1`) sits **only** on the direct prepaid DeepSeek order-2 deployment. The ChatGPT subscription (order 1) and Gemini (order 3) auto-renew, so they carry **no bespoke prepaid-exhaustion fuse**. This is not a claim that they have no retry/cooldown at all: LiteLLM's built-in router retry policy is unchanged and applies to all deployments.

### Credentials and runtime state (no repo/store secrets)

- The ChatGPT/Codex credential is an **OAuth grant**, never an API key in `/run/llm-router.env`.
- Per-host **independent grant only**: no file sharing or directory pointing with opencode's `auth.json` (`map.md` §5 records the reasons: key-name mismatch, epoch units mismatch, same-name `auth.json` collision/overwrite risk, missing `id_token`/`account_id`).
- OAuth state is the token file `/var/lib/litellm/chatgpt/auth.json` (`CHATGPT_TOKEN_DIR=/var/lib/litellm/chatgpt`), per host. No token bytes ever enter the store, the repo, or `/run/llm-router.env`.

## Script contract — `scripts/llm-router-up.sh`

Default run (idempotent; the post-reboot step; **no explicit auth**):

1. Reads `pass` entries `litellm/deepseek` and `litellm/gemini` only.
2. Renders **only** `DEEPSEEK_API_KEY` and `GEMINI_API_KEY` into `/run/llm-router.env` (root-only 0600, atomic `sudo install` + `mv`, secrets over a pipe, never argv).
3. Restarts the litellm proxy. The ChatGPT OAuth token file is service state and is left untouched.

`scripts/llm-router-up.sh --login` (explicit, interactive, TTY-only device auth for the ChatGPT/Codex grant; requires stdin to be a terminal). Order matters:

1. Render the DeepSeek + Gemini fallback env file **first**, so a failed login still leaves the proxy able to start on the fallback chain.
2. Stop the litellm proxy so the login unit and the proxy do not fight over the state directory.
3. Run the auth helper `llm-router-chatgpt-login` in a transient `systemd-run` PTY unit attached to this terminal: `--unit=llm-router-chatgpt-login`, `User=litellm`, `DynamicUser=yes`, `StateDirectory=litellm/chatgpt` (the same auth subdirectory the proxy uses), `CHATGPT_TOKEN_DIR` + `CHATGPT_LOGIN_ALLOWED=1` in its environment. The helper runs the upstream native OAuth device flow into a **fresh private draft** token file, then **atomically replaces** `/var/lib/litellm/chatgpt/auth.json` (mode 0600) only on success. On failure it never deletes or clobbers the existing live token.
4. The device URL + code are printed for the user to complete at `auth.openai.com/codex/device`. No auto-browser access is required or performed.
5. Stop/collect the transient unit (`systemd-run --wait` may return while the unit lingers), **then** restore litellm (start/restart). The proxy is restored **after the helper has fully stopped, on both success and failure/interrupt** — never "restart only on success". On failure the script still restores the proxy and exits with the helper's nonzero exit code; the previous credential is preserved and the DeepSeek/Gemini fallback chain is available.

Interrupt semantics: a SIGINT/SIGTERM while the unit runs stops the transient service and waits for it, restores litellm, and preserves the original signal exit code (130/143). The traps are cleared inside the handler so they never run twice, and no path double-restores the proxy.

Reboot semantics:

- Every reboot wipes `/run`; the plain run must be re-executed to refill the fallback env file (DeepSeek/Gemini). The proxy's tmpfiles placeholder keeps the service startable with an empty env until then (existing behaviour).
- The persisted OAuth token does **not** need re-login after reboot unless it is invalid; a request-time invalid/expired-and-unrefreshable token falls back down the chain (patch behaviour below), and recovery is an explicit `--login`.

## LiteLLM 1.98 patch (pinned, small, packaged)

LiteLLM stays pinned at the nixpkgs version (1.98.0) with a small patch shipped from this repo (package override), not a fork and not an upstream wait. Three behaviours, each small and independent:

1. **Guard: block request-time device login** on the `chatgpt` provider. Refresh against an existing token is allowed. A missing token, or a refresh failure, makes the deployment unavailable so the alias chain falls to order 2 (DeepSeek) — the proxy must never block mid-request on an interactive device prompt. Interactive login happens only through the explicit `--login` path (`CHATGPT_LOGIN_ALLOWED`).
2. **Allow `service_tier` through on ChatGPT responses**, so `quick`'s order-1 deployment can send `service_tier: "priority"`; upstream 1.98 strips it.
3. **Atomic, serialized native token writes at runtime**, so a refresh or login write can never leave a half-written token file or two writers interleaving.

The patch is re-verified (and this spec's wording re-checked) whenever litellm is bumped; a bump that absorbs the behaviours lets the patch drop.

## Test seams (TDD)

Tests run against dummy credentials and a fake HTTP transport only. **No agent test ever performs a live login or hits a real provider endpoint.** Three seams are confirmed:

1. **Evaluated Nix config** (both hosts, at the `nix flake check --no-build` seam, mirroring `checks/16-opencode-router.nix`): identical across hosts; loopback-only; kimchi absent; no secret-shaped literal in modules/scripts/generated config; alias set exactly `reasoning`/`coding`/`quick`; each alias exactly 3 deployments — order 1 model `chatgpt/gpt-6-astra` with no api key and `mode: responses`, `quick` additionally `service_tier = "priority"` while `reasoning`/`coding` emit none; order 2 DeepSeek with the cooldown fuse; order 3 Gemini with no bespoke fuse; no `OPENCODE_GO_API_KEY` / `litellm/opencode-go` / `zen/go` anywhere in active config.
2. **CLI behaviour** of `scripts/llm-router-up.sh` (+ the `llm-router-chatgpt-login` helper) under a fake `pass`, fake `sudo`/`systemctl`/`systemd-run`, and a fake transport: the plain run renders exactly the two env keys and restarts; `--login` renders the fallback env first, stops the proxy, spawns the PTY unit (User=litellm, DynamicUser, StateDirectory=litellm/chatgpt), prints the URL/code, atomically installs the token only on success, stops/collects the unit, then restores the proxy **on success and failure alike**, exiting nonzero on failure with the previous token preserved.
3. **Proxy/auth/Responses/fallback** unit tests with dummy creds and a fake transport over the patched LiteLLM `chatgpt` path: refresh of an existing token is allowed; missing/failed token does **not** trigger device login and instead fails over; `service_tier: "priority"` survives to the outgoing request; auth-file writes are atomic and serialized.

## Manual acceptance (human, after the seams are green; not yet run)

1. `scripts/llm-router-up.sh --login` on each host completes a real device login once; token lands at `/var/lib/litellm/chatgpt/auth.json` mode 0600; a second `--login` and an interrupted/failed login both preserve the working token and restore the proxy.
2. Real first `gpt-6-astra` responses arrive through the `reasoning` and `coding` aliases (no explicit tier).
3. A `quick`-alias request is observable as priority-tier traffic (higher subscription usage is possible; the server gives no guarantee on priority honouring, latency, or account quota — so this is watched, not asserted).
4. After a reboot, the plain run restores DeepSeek/Gemini fallback while the OAuth state needs no re-login.
5. Quota exhaustion of order 1 (and order 2) still lands on Gemini without a mid-task interactive prompt.

## Open uncertainties (resolve during implementation / manual acceptance; not extra scope)

1. Server-side refresh-token rotation and account policy for the independent grant (server behaviour — observable only via manual acceptance; the client must simply persist whatever refresh returns).
2. Streaming / tool-call / fallback real-world compatibility of the `chatgpt` responses path under the patch — covered as far as a fake transport can, real behaviour via manual acceptance.

## Implementation status (as reported by the implementer; not a runtime/lifecycle claim)

- Script + helper contract implemented and aligned with this spec; the CLI-behaviour tests (18) pass at the confirmed seams with dummy creds / fake transport.
- Runtime/lifecycle is **not** verified: real device login, first live responses, and the reboot path remain the manual acceptance gate above.

## Implementation notes (filled in as the seams land)

- _Pending final verification notes; the settled values above (model string, service tier, fuse scope, script restore semantics) are the contract._
