{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  topology = import ../modules/mesh/topology.nix;
  desktopIP = topology.desktopTailnetIP;
  ollamaPort = topology.ports.ollama;
  owuiPort = topology.ports.openwebui;
  origins = "http://localhost:${toString owuiPort},http://127.0.0.1:${toString owuiPort}";
  owShared = host: name:
    lib.assertMsg (host.config.services.open-webui.host == "127.0.0.1") "${name}: open-webui not bound to loopback"
    && lib.assertMsg (host.config.services.open-webui.port == owuiPort) "${name}: open-webui port diverged from the declared topology";
  desktopOk =
    lib.assertMsg desktop.config.services.ollama.enable "desktop: ollama not enabled"
    && lib.assertMsg (desktop.config.services.ollama.host == desktopIP) "desktop: ollama not bound to the declared tailnet IP"
    && lib.assertMsg (desktop.config.services.ollama.environmentVariables.OLLAMA_ORIGINS == origins) "desktop: OLLAMA_ORIGINS too wide"
    && lib.assertMsg (desktop.config.services.open-webui.environment.OLLAMA_BASE_URL == "http://127.0.0.1:${toString ollamaPort}") "desktop: open-webui base URL not loopback";
  thinkpadOk =
    lib.assertMsg (!thinkpad.config.services.ollama.enable) "thinkpad: ollama should not be enabled"
    && lib.assertMsg (thinkpad.config.services.open-webui.environment.OLLAMA_BASE_URL == "http://${desktopIP}:${toString ollamaPort}") "thinkpad: open-webui base URL should point at the declared desktop tailnet IP";
  ok = lib.assertMsg (owShared thinkpad "thinkpad") "thinkpad open-webui check failed"
    && lib.assertMsg (owShared desktop "desktop") "desktop open-webui check failed"
    && lib.assertMsg desktopOk "desktop ollama check failed"
    && lib.assertMsg thinkpadOk "thinkpad ollama check failed";
in
  c.runCheck "05-ollama-openwebui" ok
