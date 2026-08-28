{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  ollamaPort = mesh.ports.ollama;
  owuiPort = mesh.ports.openwebui;
  origins = "http://localhost:${toString owuiPort},http://127.0.0.1:${toString owuiPort}";
  hostList = lib.attrValues hosts;
  ollamaHosts = builtins.filter (h: h.config.services.ollama.enable) hostList;
  ollamaHostName = if ollamaHosts == [] then null else (lib.head ollamaHosts).config.networking.hostName;
  owShared = host: let
    name = host.config.networking.hostName;
  in
    lib.assertMsg (host.config.services.open-webui.host == "127.0.0.1") "${name}: open-webui not bound to loopback"
    && lib.assertMsg (host.config.services.open-webui.port == owuiPort) "${name}: open-webui port diverged from the declared mesh ports";
  ollamaOk = host: let
    name = host.config.networking.hostName;
  in
    lib.assertMsg (host.config.services.ollama.host == mesh.hosts.${name}.tailnetIP) "${name}: ollama not bound to the declaring host's tailnet IP"
    && lib.assertMsg (host.config.services.ollama.environmentVariables.OLLAMA_ORIGINS == origins) "${name}: OLLAMA_ORIGINS too wide"
    && lib.assertMsg (host.config.services.open-webui.environment.OLLAMA_BASE_URL == "http://127.0.0.1:${toString ollamaPort}")
    "${name}: open-webui base URL not loopback on the ollama host";
  consumerOk = host: let
    name = host.config.networking.hostName;
  in
    if host.config.services.ollama.enable then true
    else
      lib.assertMsg (ollamaHostName != null && host.config.services.open-webui.environment.OLLAMA_BASE_URL == "http://${mesh.hosts.${ollamaHostName}.tailnetIP}:${toString ollamaPort}")
      "${name}: open-webui base URL should point at the ollama host's tailnet IP";
  ok = builtins.all owShared hostList
    && builtins.all ollamaOk ollamaHosts
    && builtins.all consumerOk hostList
    && lib.assertMsg (builtins.length ollamaHosts <= 1) "more than one host runs ollama";
in
  c.runCheck "05-ollama-openwebui" ok
