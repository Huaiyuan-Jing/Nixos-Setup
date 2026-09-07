# checks/16-opencode-router.nix
# Pins the opencode model-routing decision (ADR 0007): a per-host LiteLLM
# proxy, loopback-only, both hosts identical, opencode agents pinned to the
# proxy's alias models with the kimchi plugin removed, and no secret-shaped
# literal in the module, the generated opencode config, or the secret script
# — the secrets path is pass -> pipe -> /run/llm-router.env, never the repo.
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
  in
    lib.assertMsg lit.enable "${name}: litellm proxy not enabled"
    && lib.assertMsg (lit.host == "127.0.0.1") "${name}: litellm must be loopback-bound"
    && lib.assertMsg (lit.openFirewall == false) "${name}: litellm must not open the firewall"
    && lib.assertMsg hasAliases "${name}: expected exactly the reasoning/coding/quick aliases"
    && lib.assertMsg (builtins.isString ocGen && ocGen != "") "${name}: opencode.jsonc not generated"
    && lib.assertMsg (lib.hasInfix "litellm/coding" ocGen) "${name}: opencode agents not pinned to the litellm aliases"
    && lib.assertMsg (!lib.hasInfix "kimchi" ocGen) "${name}: kimchi plugin/provider/agent must be removed from opencode config"
    && lib.assertMsg (lib.hasInfix baseURL ocGen) "${name}: opencode baseURL must point at the litellm loopback port"
    && lib.assertMsg (!secretish ocGen) "${name}: no secret-shaped literal allowed in the generated opencode config";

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
    "modules/llm-router must keep the firewall closed";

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
