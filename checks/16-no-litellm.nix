# checks/16-no-litellm.nix
# Pins the removal decision (ADR 0008): the per-host LiteLLM routing proxy and
# the opencode multi-agent routing architecture are gone. No host may enable a
# litellm proxy; the llm-router module/script/package/test tree is absent from
# the active config; and the generated opencode config is the minimal default
# (schema only — no provider, no custom agent definitions, no pinned model), so
# opencode runs as a single default agent with per-host native auth.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;

  ocText = host: host.config.home-manager.users.hyjing.xdg.configFile."opencode/opencode.jsonc".text;

  assertHost = host: name: let
    oc = builtins.fromJSON (ocText host);
  in
    lib.assertMsg (!host.config.services.litellm.enable)
    "${name}: services.litellm must not be enabled (LiteLLM proxy removed, ADR 0008)"
    && lib.assertMsg (!lib.hasInfix "litellm" (ocText host))
    "${name}: generated opencode config must not reference litellm"
    && lib.assertMsg (!(oc ? provider) && !(oc ? agent) && !(oc ? model) && !(oc ? small_model))
    "${name}: generated opencode config must be the minimal default (no provider/agent/model — single default agent)"
    && lib.assertMsg ((oc."$schema" or null) == "https://opencode.ai/config.json")
    "${name}: generated opencode config must be schema-only";

  missing = p: !(builtins.pathExists p);

  structureChecks =
    lib.assertMsg (missing ../modules/llm-router)
    "modules/llm-router must stay removed (ADR 0008)"
    && lib.assertMsg (missing ../scripts/llm-router-up.sh)
    "scripts/llm-router-up.sh must stay removed (ADR 0008)"
    && lib.assertMsg (missing ../pkgs/litellm-chatgpt-auth.nix)
    "pkgs/litellm-chatgpt-auth.nix must stay removed (ADR 0008)"
    && lib.assertMsg (missing ../pkgs/litellm-chatgpt-auth)
    "pkgs/litellm-chatgpt-auth/ must stay removed (ADR 0008)"
    && lib.assertMsg (missing ../tests/llm-router)
    "tests/llm-router must stay removed (ADR 0008)"
    && lib.assertMsg (missing ../checks/16-opencode-router.nix)
    "checks/16-opencode-router.nix must stay removed (ADR 0008)"
    && lib.assertMsg (missing ../checks/17-chatgpt-auth.nix)
    "checks/17-chatgpt-auth.nix must stay removed (ADR 0008)"
    && lib.assertMsg (!lib.hasInfix "litellm" (lib.toLower (builtins.readFile ../modules/opencode/opencode.nix)))
    "modules/opencode/opencode.nix must not reference litellm"
    && lib.assertMsg (!lib.hasInfix "llm-router" (lib.toLower (builtins.readFile ../modules/system/common.nix)))
    "modules/system/common.nix must not import the llm-router module";

  firstOc = ocText (lib.head hostList);
  sameOc = lib.all (h: ocText h == firstOc) hostList;

  ok =
    structureChecks
    && lib.assertMsg sameOc "opencode config diverged between hosts"
    && builtins.foldl'
    (acc: host: acc && assertHost host host.config.networking.hostName)
    true
    hostList;
in
  c.runCheck "16-no-litellm" ok
