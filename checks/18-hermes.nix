# Public seam: the effective Home Manager config on every host.
{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;
  # checks/05-ollama.nix allows at most one Ollama host; read the endpoint from
  # that host's identity facts instead of re-typing the host name.
  ollamaHost = lib.findFirst (h: h.config.services.ollama.enable) (lib.head hostList) hostList;
  ollamaName = ollamaHost.config.networking.hostName;
  ollamaBaseUrl = "http://${mesh.hosts.${ollamaName}.tailnetIP}:${toString mesh.ports.ollama}/v1";
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
    model = home.services.hermes-agent.settings.model;
  in
    lib.assertMsg home.programs.hermes-agent.enable
    "${name}: the hermes CLI must be installed"
    && lib.assertMsg home.services.hermes-agent.enable
    "${name}: services.hermes-agent must be enabled to manage the declarative config"
    && lib.assertMsg (!home.services.hermes-agent.gateway.enable)
    "${name}: the Hermes gateway stays opt-in"
    && lib.assertMsg (home.services.hermes-agent.backend.mode == "none")
    "${name}: the Hermes backend stays off (CLI-only install)"
    && lib.assertMsg (!home.programs.hermes-agent.desktop.enable)
    "${name}: Hermes Desktop stays opt-in"
    && lib.assertMsg (home.home.sessionVariables.HERMES_HOME == "${home.home.homeDirectory}/.hermes")
    "${name}: Hermes state must live in ~/.hermes"
    && lib.assertMsg (model.default == "qwen3.6-35B-LynnStyle-128k:latest")
    "${name}: the default model must be the local Ollama model"
    && lib.assertMsg (model.provider == "custom")
    "${name}: the Ollama endpoint is an OpenAI-compatible custom provider"
    && lib.assertMsg (model.base_url == ollamaBaseUrl)
    "${name}: the Ollama base URL must be the declared tailnet endpoint of the Ollama host";
in
  c.mkHostCheck "18-hermes" assertHost hostList
