# modules/llm-router/llm-router.nix
# Per-host LiteLLM proxy in front of opencode (ADR 0007).
#
# opencode agents pin to three alias models (reasoning / coding / quick);
# each alias resolves here to an ORDERED cross-provider deployment chain.
# reasoning = Go DeepSeek V4 Pro -> DeepSeek V4 Pro -> Gemini 2.5 Pro.
# coding = Go Kimi K2.7 Code -> DeepSeek V4 Flash -> Gemini flash backstop.
# quick = Go DeepSeek V4 Flash -> DeepSeek V4 Flash -> Gemini flash backstop.
# Go (the OpenCode Go plan) serves its models from the single OpenAI-compatible
# endpoint https://opencode.ai/zen/go/v1 (model ids deepseek-v4-pro /
# kimi-k2.7-code / deepseek-v4-flash). Go usage hard-stops at $12/5h,
# $30/week, $60/month and the direct prepaid DeepSeek account is quota-bounded
# too, so their deployments carry the quota cooldown fuse; Gemini is the
# auto-renewing backstop and carries none. The proxy absorbs quota exhaustion
# with ordered fallback + cooldown, so a mid-task quota balance-out never
# interrupts the run.
#
# Secrets: provider keys are read from the env file at /run/llm-router.env,
# which scripts/llm-router-up.sh renders from pass. The proxy master key is a
# fixed loopback-only string (not a secret). Nothing secret enters the store.
#
# The proxy binds 127.0.0.1 only — no firewall entry needed. The opencode
# module (modules/opencode/opencode.nix) must point at the same port; the
# check (checks/16-opencode-router.nix) asserts the two stay in agreement.
#
# Free-tier (GitHub Copilot / Ollama Cloud) slots are intentionally NOT in the
# default chain: Copilot needs its own device-flow auth under the service user
# and Ollama Cloud's base URL is unverified. Add them as extra deployments on
# the `quick` alias via the `models` option once those details are confirmed.
{
  config,
  lib,
  ...
}: let
  cfg = config.llmRouter;

  mkDeploy = alias: d: let
    params =
      {
        model = d.model;
        order = d.order;
        api_key = "os.environ/${d.apiKeyEnv}";
      }
      // lib.optionalAttrs (d.apiBase != null) {api_base = d.apiBase;};
  in
    {
      model_name = alias;
      litellm_params = params;
    }
    // lib.optionalAttrs (d.cooldownTime != null) {
      # Best-effort 402 fuse: `allowed_fails` failures in the rolling window
      # trip a `cooldown_time` cool-down, so an exhausted prepaid quota-bounded
      # provider (OpenCode Go plan / direct DeepSeek) is not re-probed on every
      # request (see ADR 0007 — litellm has no native 402 class, so this is an
      # approximation).
      model_info = {
        allowed_fails = d.allowedFails;
        cooldown_time = d.cooldownTime;
      };
    };
in {
  options.llmRouter = {
    enable =
      lib.mkEnableOption "the per-host LiteLLM model-routing proxy"
      // {default = true;};

    port = lib.mkOption {
      type = lib.types.port;
      default = 8080;
      description = "Loopback port the proxy listens on. Must match the opencode provider baseURL.";
    };

    models = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf (lib.types.submodule {
        options = {
          model = lib.mkOption {
            type = lib.types.str;
            description = "litellm provider/model string (e.g. deepseek/deepseek-v4-pro).";
          };
          apiKeyEnv = lib.mkOption {
            type = lib.types.str;
            description = "Environment variable carrying this deployment's API key.";
          };
          order = lib.mkOption {
            type = lib.types.int;
            default = 1;
            description = "Failover priority within the alias (1 = highest).";
          };
          apiBase = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optional api_base override (e.g. for a non-standard endpoint).";
          };
          allowedFails = lib.mkOption {
            type = lib.types.int;
            default = 1;
            description = "Failures before the cooldown fuse trips.";
          };
          cooldownTime = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = "Seconds to cool down after the fuse trips; null disables the fuse.";
          };
        };
      }));
      default = {
        reasoning = [
          {
            model = "openai/deepseek-v4-pro";
            apiKeyEnv = "OPENCODE_GO_API_KEY";
            order = 1;
            apiBase = "https://opencode.ai/zen/go/v1";
            cooldownTime = 3600;
          }
          {
            model = "deepseek/deepseek-v4-pro";
            apiKeyEnv = "DEEPSEEK_API_KEY";
            order = 2;
            cooldownTime = 3600;
          }
          {
            model = "gemini/gemini-2.5-pro";
            apiKeyEnv = "GEMINI_API_KEY";
            order = 3;
          }
        ];
        coding = [
          {
            model = "openai/kimi-k2.7-code";
            apiKeyEnv = "OPENCODE_GO_API_KEY";
            order = 1;
            apiBase = "https://opencode.ai/zen/go/v1";
            cooldownTime = 3600;
          }
          {
            model = "deepseek/deepseek-v4-flash";
            apiKeyEnv = "DEEPSEEK_API_KEY";
            order = 2;
            cooldownTime = 3600;
          }
          {
            model = "gemini/gemini-2.5-flash";
            apiKeyEnv = "GEMINI_API_KEY";
            order = 3;
          }
        ];
        quick = [
          {
            model = "openai/deepseek-v4-flash";
            apiKeyEnv = "OPENCODE_GO_API_KEY";
            order = 1;
            apiBase = "https://opencode.ai/zen/go/v1";
            cooldownTime = 3600;
          }
          {
            model = "deepseek/deepseek-v4-flash";
            apiKeyEnv = "DEEPSEEK_API_KEY";
            order = 2;
            cooldownTime = 3600;
          }
          {
            model = "gemini/gemini-2.5-flash";
            apiKeyEnv = "GEMINI_API_KEY";
            order = 3;
          }
        ];
      };
      description = "Alias name -> ordered deployment chain (every alias: OpenCode Go -> DeepSeek -> Gemini).";
    };
  };

  config = lib.mkIf cfg.enable {
    services.litellm = {
      enable = true;
      host = "127.0.0.1";
      port = cfg.port;
      openFirewall = false;
      environmentFile = "/run/llm-router.env";
      settings = {
        model_list =
          lib.concatMap
          (alias: map (mkDeploy alias) cfg.models.${alias})
          (builtins.attrNames cfg.models);
        router_settings.retry_policy = {
          RateLimitErrorRetries = 2;
          InternalServerErrorRetries = 1;
          TimeoutErrorRetries = 1;
        };
        general_settings.master_key = "sk-local-llm-router";
      };
    };

    # Guarantee the env file exists at boot (empty until llm-router-up.sh
    # fills it) so the hardened DynamicUser service can always start.
    systemd.tmpfiles.rules = [
      "f /run/llm-router.env 0600 root root - -"
    ];
  };
}
