# checks/16-opencode-router.nix
# Pins the opencode model-routing decision (ADR 0007): a per-host LiteLLM
# proxy, loopback-only, both hosts identical, opencode agents pinned to the
# proxy's alias models with the kimchi plugin removed, and no secret-shaped
# literal in the module, the generated opencode config, or the secret script
# — the secrets path is pass -> pipe -> /run/llm-router.env, never the repo.
#
# Chain-shape pin (2026-09-07): `reasoning` stays UNCHANGED — DeepSeek V4 Pro
# -> Gemini 2.5 Pro. `coding` and `quick` are now headed by
# mistral/codestral-latest (Mistral student coding plan, monthly included
# usage that hard-stops), with DeepSeek V4 Flash second and Gemini flash as the
# auto-renew backstop. Mistral and DeepSeek are prepaid/quota-bounded so their
# deployments carry the quota cooldown fuse; Gemini deployments do not.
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
    notFound = {model = null; apiKeyEnv = null; cooldownTime = null; allowedFails = null;};
    depl = alias: order: lib.findFirst (d: d.order == order) notFound models.${alias};
    showModel = d: if d.model == null then "<missing>" else d.model;

    # coding & quick are Mistral (student plan) -> DeepSeek V4 Flash -> Gemini.
    codeShape = alias:
      lib.assertMsg (builtins.length models.${alias} == 3) "${name}: ${alias} must have exactly 3 deployments"
      && lib.assertMsg ((depl alias 1).model == "mistral/codestral-latest")
      "${name}: ${alias} order 1 must be mistral/codestral-latest (got ${showModel (depl alias 1)})"
      && lib.assertMsg ((depl alias 1).apiKeyEnv == "MISTRAL_API_KEY") "${name}: ${alias} order 1 must read MISTRAL_API_KEY"
      && lib.assertMsg ((depl alias 1).cooldownTime == 3600) "${name}: ${alias} order 1 (Mistral) quota fuse must cool down for 3600s"
      && lib.assertMsg ((depl alias 1).allowedFails == 1) "${name}: ${alias} order 1 (Mistral) quota fuse must trip after 1 allowed fail"
      && lib.assertMsg ((depl alias 2).model == "deepseek/deepseek-v4-flash")
      "${name}: ${alias} order 2 must be deepseek/deepseek-v4-flash (got ${showModel (depl alias 2)})"
      && lib.assertMsg ((depl alias 2).apiKeyEnv == "DEEPSEEK_API_KEY") "${name}: ${alias} order 2 must read DEEPSEEK_API_KEY"
      && lib.assertMsg ((depl alias 2).cooldownTime == 3600) "${name}: ${alias} order 2 (DeepSeek) quota fuse must cool down for 3600s"
      && lib.assertMsg ((depl alias 2).allowedFails == 1) "${name}: ${alias} order 2 (DeepSeek) quota fuse must trip after 1 allowed fail"
      && lib.assertMsg ((depl alias 3).model == "gemini/gemini-2.5-flash")
      "${name}: ${alias} order 3 must be gemini/gemini-2.5-flash (got ${showModel (depl alias 3)})"
      && lib.assertMsg ((depl alias 3).apiKeyEnv == "GEMINI_API_KEY") "${name}: ${alias} order 3 must read GEMINI_API_KEY"
      && lib.assertMsg ((depl alias 3).cooldownTime == null) "${name}: ${alias} order 3 (Gemini) must NOT carry the cooldown fuse";

    # reasoning is UNCHANGED: DeepSeek V4 Pro -> Gemini 2.5 Pro, no mistral.
    reasoningShape =
      lib.assertMsg (builtins.length models.reasoning == 2) "${name}: reasoning must have exactly 2 deployments"
      && lib.assertMsg ((depl "reasoning" 1).model == "deepseek/deepseek-v4-pro")
      "${name}: reasoning order 1 must stay deepseek/deepseek-v4-pro (got ${showModel (depl "reasoning" 1)})"
      && lib.assertMsg ((depl "reasoning" 1).apiKeyEnv == "DEEPSEEK_API_KEY") "${name}: reasoning order 1 must read DEEPSEEK_API_KEY"
      && lib.assertMsg ((depl "reasoning" 1).cooldownTime == 3600) "${name}: reasoning order 1 (DeepSeek) quota fuse must cool down for 3600s"
      && lib.assertMsg ((depl "reasoning" 1).allowedFails == 1) "${name}: reasoning order 1 (DeepSeek) quota fuse must trip after 1 allowed fail"
      && lib.assertMsg ((depl "reasoning" 2).model == "gemini/gemini-2.5-pro")
      "${name}: reasoning order 2 must stay gemini/gemini-2.5-pro (got ${showModel (depl "reasoning" 2)})"
      && lib.assertMsg ((depl "reasoning" 2).apiKeyEnv == "GEMINI_API_KEY") "${name}: reasoning order 2 must read GEMINI_API_KEY"
      && lib.assertMsg ((depl "reasoning" 2).cooldownTime == null) "${name}: reasoning order 2 (Gemini) must NOT carry the cooldown fuse"
      && lib.assertMsg (!lib.any (d: lib.hasInfix "mistral/" d.model) models.reasoning)
      "${name}: reasoning must not carry a mistral deployment";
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
    && codeShape "coding"
    && codeShape "quick"
    && reasoningShape;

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
    && lib.assertMsg (lib.hasInfix "MISTRAL_API_KEY" scriptText)
    "scripts/llm-router-up.sh must render MISTRAL_API_KEY into /run/llm-router.env"
    && lib.assertMsg (lib.hasInfix "MISTRAL_API_KEY" modText)
    "modules/llm-router must consume MISTRAL_API_KEY (env name must match a deployment apiKeyEnv)";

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
