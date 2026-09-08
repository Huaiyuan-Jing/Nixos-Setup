# checks/16-opencode-router.nix
# Pins the opencode model-routing decision (ADR 0007): a per-host LiteLLM
# proxy, loopback-only, both hosts identical, opencode agents pinned to the
# proxy's alias models with the kimchi plugin removed, and no secret-shaped
# literal in the module, the generated opencode config, or the secret script
# — the secrets path is pass -> pipe -> /run/llm-router.env, never the repo.
#
# Chain-shape pin: every alias is a 3-deployment chain — order 1 is the
# OpenCode Go plan model (reasoning deepseek-v4-pro / coding kimi-k2.7-code /
# quick deepseek-v4-flash) served from the shared OpenAI-compatible endpoint
# https://opencode.ai/zen/go/v1; order 2 is direct DeepSeek; order 3 is the
# Gemini auto-renew backstop. Go (usage hard-stops at $12/5h, $30/week,
# $60/month) and DeepSeek (prepaid) are quota-bounded so their deployments
# carry the quota cooldown fuse; Gemini deployments do not.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;

  modText = builtins.readFile ../modules/llm-router/llm-router.nix;
  ocText = builtins.readFile ../modules/opencode/opencode.nix;
  scriptText = builtins.readFile ../scripts/llm-router-up.sh;
  sourceText = modText + ocText + scriptText;

  lines = s: builtins.filter builtins.isString (builtins.split "\n" s);
  anyLineMatches = s: pattern: lib.any (l: builtins.match pattern l != null) (lines s);
  secretish = s: anyLineMatches s ".*[A-Za-z0-9+/=]{40,}.*";

  opencodeText = host: host.config.home-manager.users.hyjing.xdg.configFile."opencode/opencode.jsonc".text;

  assertHost = host: name: let
    lit = host.config.services.litellm;
    ocGen = opencodeText host;
    baseURL = "http://127.0.0.1:${builtins.toString lit.port}/v1";
    aliases = builtins.attrNames host.config.llmRouter.models;
    hasAliases = builtins.all (a: lib.elem a ["reasoning" "coding" "quick"]) aliases && builtins.length aliases == 3;

    models = host.config.llmRouter.models;
    # findFirst's "not found" default; model = null makes the shape assertions
    # below fail cleanly when an order slot is missing.
    notFound = {model = null; apiKeyEnv = null; apiBase = null; cooldownTime = null; allowedFails = null;};
    depl = alias: order: lib.findFirst (d: d.order == order) notFound models.${alias};
    showModel = d: if d.model == null then "<missing>" else d.model;

    # Generic 3-deployment chain pin shared by every alias: order 1 is the
    # OpenCode Go plan model (api_base = https://opencode.ai/zen/go/v1), order 2
    # is direct prepaid DeepSeek, order 3 is the Gemini auto-renew backstop.
    # Go and DeepSeek carry the quota cooldown fuse; Gemini carries none.
    checkChain = alias: m1: m2: m3:
      lib.assertMsg (builtins.length models.${alias} == 3) "${name}: ${alias} must have exactly 3 deployments"
      && lib.assertMsg ((depl alias 1).model == m1)
      "${name}: ${alias} order 1 must be ${m1} (got ${showModel (depl alias 1)})"
      && lib.assertMsg ((depl alias 1).apiKeyEnv == "OPENCODE_GO_API_KEY") "${name}: ${alias} order 1 must read OPENCODE_GO_API_KEY"
      && lib.assertMsg ((depl alias 1).apiBase == "https://opencode.ai/zen/go/v1")
      "${name}: ${alias} order 1 must point at the OpenCode Go endpoint https://opencode.ai/zen/go/v1"
      && lib.assertMsg ((depl alias 1).cooldownTime == 3600) "${name}: ${alias} order 1 (OpenCode Go) quota fuse must cool down for 3600s"
      && lib.assertMsg ((depl alias 1).allowedFails == 1) "${name}: ${alias} order 1 (OpenCode Go) quota fuse must trip after 1 allowed fail"
      && lib.assertMsg ((depl alias 2).model == m2)
      "${name}: ${alias} order 2 must be ${m2} (got ${showModel (depl alias 2)})"
      && lib.assertMsg ((depl alias 2).apiKeyEnv == "DEEPSEEK_API_KEY") "${name}: ${alias} order 2 must read DEEPSEEK_API_KEY"
      && lib.assertMsg ((depl alias 2).apiBase == null) "${name}: ${alias} order 2 (DeepSeek) must not override api_base"
      && lib.assertMsg ((depl alias 2).cooldownTime == 3600) "${name}: ${alias} order 2 (DeepSeek) quota fuse must cool down for 3600s"
      && lib.assertMsg ((depl alias 2).allowedFails == 1) "${name}: ${alias} order 2 (DeepSeek) quota fuse must trip after 1 allowed fail"
      && lib.assertMsg ((depl alias 3).model == m3)
      "${name}: ${alias} order 3 must be ${m3} (got ${showModel (depl alias 3)})"
      && lib.assertMsg ((depl alias 3).apiKeyEnv == "GEMINI_API_KEY") "${name}: ${alias} order 3 must read GEMINI_API_KEY"
      && lib.assertMsg ((depl alias 3).apiBase == null) "${name}: ${alias} order 3 (Gemini) must not override api_base"
      && lib.assertMsg ((depl alias 3).cooldownTime == null) "${name}: ${alias} order 3 (Gemini) must NOT carry the cooldown fuse";
  in
    lib.assertMsg lit.enable "${name}: litellm proxy not enabled"
    && lib.assertMsg (lit.host == "127.0.0.1") "${name}: litellm must be loopback-bound"
    && lib.assertMsg (lit.openFirewall == false) "${name}: litellm must not open the firewall"
    && lib.assertMsg hasAliases "${name}: expected exactly the reasoning/coding/quick aliases"
    && lib.assertMsg (builtins.isString ocGen && ocGen != "") "${name}: opencode.jsonc not generated"
    && lib.assertMsg (lib.hasInfix "litellm/coding" ocGen) "${name}: opencode agents not pinned to the litellm aliases"
    && lib.assertMsg (!lib.hasInfix "kimchi" ocGen) "${name}: kimchi plugin/provider/agent must be removed from opencode config"
    && lib.assertMsg (lib.hasInfix baseURL ocGen) "${name}: opencode baseURL must point at the litellm loopback port"
    && lib.assertMsg (!secretish ocGen) "${name}: no secret-shaped literal allowed in the generated opencode config"
    && checkChain "reasoning" "openai/deepseek-v4-pro" "deepseek/deepseek-v4-pro" "gemini/gemini-2.5-pro"
    && checkChain "coding" "openai/kimi-k2.7-code" "deepseek/deepseek-v4-flash" "gemini/gemini-2.5-flash"
    && checkChain "quick" "openai/deepseek-v4-flash" "deepseek/deepseek-v4-flash" "gemini/gemini-2.5-flash";

  firstLit = (lib.head hostList).config.services.litellm.settings.model_list;
  firstOc = opencodeText (lib.head hostList);
  sameModelList = builtins.all (h: h.config.services.litellm.settings.model_list == firstLit) hostList;
  sameOc = builtins.all (h: opencodeText h == firstOc) hostList;

  fileChecks =
    lib.assertMsg (!secretish sourceText)
    "no credential-shaped literals allowed in the llm-router/opencode modules or scripts/llm-router-up.sh"
    && lib.assertMsg (lib.hasInfix "127.0.0.1" modText)
    "modules/llm-router must bind the proxy to loopback"
    && lib.assertMsg (lib.hasInfix "openFirewall = false" modText)
    "modules/llm-router must keep the firewall closed"
    # The script's printf names must match the deployments' apiKeyEnv fields so
    # a rename on either side cannot silently break key injection.
    && lib.assertMsg (lib.hasInfix "DEEPSEEK_API_KEY" scriptText)
    "scripts/llm-router-up.sh must render DEEPSEEK_API_KEY into /run/llm-router.env"
    && lib.assertMsg (lib.hasInfix "GEMINI_API_KEY" scriptText)
    "scripts/llm-router-up.sh must render GEMINI_API_KEY into /run/llm-router.env"
    && lib.assertMsg (lib.hasInfix "OPENCODE_GO_API_KEY" scriptText)
    "scripts/llm-router-up.sh must render OPENCODE_GO_API_KEY into /run/llm-router.env"
    && lib.assertMsg (lib.hasInfix "OPENCODE_GO_API_KEY" modText)
    "modules/llm-router must read OPENCODE_GO_API_KEY for the OpenCode Go deployments"
    && lib.assertMsg (lib.hasInfix "https://opencode.ai/zen/go/v1" modText)
    "modules/llm-router must point the OpenCode Go deployments at https://opencode.ai/zen/go/v1";

  ok =
    fileChecks
    && lib.assertMsg sameModelList "model_list diverged between hosts"
    && lib.assertMsg sameOc "opencode config diverged between hosts"
    && builtins.foldl'
    (acc: host: acc && assertHost host host.config.networking.hostName)
    true
    hostList;
in
  c.runCheck "16-opencode-router" ok
