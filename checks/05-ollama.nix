{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;
  ollamaHosts = builtins.filter (h: h.config.services.ollama.enable) hostList;
  ollamaOk = host: let
    name = host.config.networking.hostName;
  in
    lib.assertMsg (host.config.services.ollama.host == mesh.hosts.${name}.tailnetIP) "${name}: ollama not bound to the declaring host's tailnet IP"
    && lib.assertMsg (!(host.config.services.ollama.environmentVariables ? OLLAMA_ORIGINS))
    "${name}: OLLAMA_ORIGINS set; browser origins should stay at ollama's default (no local open-webui)";
  noOpenWebui = host: let
    name = host.config.networking.hostName;
  in
    lib.assertMsg (!host.config.services.open-webui.enable) "${name}: open-webui still enabled; it was removed";
  ok =
    builtins.all ollamaOk ollamaHosts
    && builtins.all noOpenWebui hostList
    && lib.assertMsg (builtins.length ollamaHosts <= 1) "more than one host runs ollama";
in
  c.runCheck "05-ollama" ok
