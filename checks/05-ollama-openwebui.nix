{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  owShared = host: name:
    lib.assertMsg (host.config.services.open-webui.host == "127.0.0.1") "${name}: open-webui not bound to loopback";
  desktopOk =
    lib.assertMsg desktop.config.services.ollama.enable "desktop: ollama not enabled"
    && lib.assertMsg (desktop.config.services.ollama.host == "100.87.13.45") "desktop: ollama not bound to tailnet IP"
    && lib.assertMsg (desktop.config.services.ollama.environmentVariables.OLLAMA_ORIGINS == "http://localhost:8080,http://127.0.0.1:8080") "desktop: OLLAMA_ORIGINS too wide"
    && lib.assertMsg (desktop.config.services.open-webui.environment.OLLAMA_BASE_URL == "http://127.0.0.1:11434") "desktop: open-webui base URL not loopback";
  thinkpadOk =
    lib.assertMsg (!thinkpad.config.services.ollama.enable) "thinkpad: ollama should not be enabled"
    && lib.assertMsg (thinkpad.config.services.open-webui.environment.OLLAMA_BASE_URL == "http://100.87.13.45:11434") "thinkpad: open-webui base URL should point at desktop tailnet IP";
  ok = lib.assertMsg (owShared thinkpad "thinkpad") "thinkpad open-webui check failed"
    && lib.assertMsg (owShared desktop "desktop") "desktop open-webui check failed"
    && lib.assertMsg desktopOk "desktop ollama check failed"
    && lib.assertMsg thinkpadOk "thinkpad ollama check failed";
in
  c.runCheck "05-ollama-openwebui" ok

