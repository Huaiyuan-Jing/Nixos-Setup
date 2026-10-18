# Remove the LiteLLM proxy; opencode returns to a single default agent

**Status**: accepted (2026-09-08); supersedes ADR 0007. Superseded in part (2026-10-14): the `matt-skills` flake input was replaced by `agent-skills` (`github:addyosmani/agent-skills`). Updated (2026-10-17): `matt-skills` was restored at its previous pin alongside `agent-skills`; the `uiux-skills`/`archify-skills` inputs are unchanged.

**Context**: The per-host LiteLLM proxy in front of opencode, plus the custom opencode agent zoo (build/planner/coder/reviewer/explore/... pinned to the `litellm/{reasoning,coding,quick}` aliases, the DeepSeek/Gemini fallback chains, and the ChatGPT/Codex OAuth work — patched package, transient login helper, per-host token dir) proved heavier than wanted. The user decided the machine should stop running a local routing proxy, and opencode should run as a single default agent that authenticates natively per host. Models and credentials become opencode's own runtime state again, exactly as upstream intends.

**Decision**: Remove all active LiteLLM config:
- `modules/llm-router/` and its `../llm-router/llm-router.nix` import in `modules/system/common.nix`; `scripts/llm-router-up.sh`. The never-landed ChatGPT-auth WIP (`pkgs/litellm-chatgpt-auth.nix` + `pkgs/litellm-chatgpt-auth/`, `tests/llm-router/`, `checks/17-chatgpt-auth.nix`) is abandoned with it rather than merged.
- `checks/16-opencode-router.nix` is deleted and the WIP `checks/17-chatgpt-auth.nix` is discarded; a single `checks/16-no-litellm.nix` replaces them and pins the removal: no host may enable `services.litellm`, the deleted paths must stay absent, and the generated opencode config must be the minimal default.
- `modules/opencode/opencode.nix` now generates only a schema-minimal `~/.config/opencode/opencode.jsonc` (no `provider`, no `agent`, no `model`, no `small_model`) plus the skills symlinks from the pinned `matt-skills`/`uiux-skills` flake inputs. opencode remains installed on both hosts as a single default agent.
- Models/auth are opencode-native runtime state per host: run `opencode auth login` on each host (ChatGPT/Codex subscription first). Nothing secret-shaped enters the repo (unchanged from ADR 0002 posture).

**Consequences**:
- No always-on proxy process per host, no `/run/llm-router.env`, no `litellm/*` pass entries, no patched litellm package to re-verify on bumps.
- opencode uses its own per-host auth state; model selection is opencode's default resolution, so users authenticate interactively on each host after the next switch.
- ADR 0007 and the `.scratch/` research (`opencode-model-routing`, `litellm-openai-auth`) are retained as history.
- `checks/16-no-litellm.nix` asserts hosts have the litellm proxy disabled and the generated opencode config is the schema-minimal single-agent default.
