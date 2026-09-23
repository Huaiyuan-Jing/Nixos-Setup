# checks/05-desktop-ollama.nix
# Pins the local-model decision (ADR 0012, tailnet exposure per ADR 0013): only
# the desktop runs Ollama on the RX 9060 XT (ROCm) with flash attention, an f16
# KV cache and a 65,536-token context. It binds 0.0.0.0 so loopback and other
# tailnet hosts both reach it, but 11434 is exposed on tailscale0 only — never
# the global firewall allowlist, and never on the Framework laptop. The model itself is
# runtime state: nothing in the configuration downloads or declares it.
{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;
  enabled = builtins.filter (h: h.config.services.ollama.enable) hostList;
  contextLength = 65536;
  ollamaPort = mesh.ports.ollama;

  envOk = host: let
    env = host.config.services.ollama.environmentVariables;
  in
    env.OLLAMA_FLASH_ATTENTION == "1"
    && env.OLLAMA_KV_CACHE_TYPE == "f16"
    && env.OLLAMA_CONTEXT_LENGTH == toString contextLength
    && env.OLLAMA_NUM_PARALLEL == "1"
    && env.OLLAMA_MAX_LOADED_MODELS == "1"
    && env.OLLAMA_NO_CLOUD == "1"
    && env.OLLAMA_KEEP_ALIVE == "5m"
    && !(env ? OLLAMA_NUM_CPU);
  desktopOk = host: let
    name = host.config.networking.hostName;
  in
    lib.assertMsg (name == "desktop") "${name}: only the desktop may run ollama (ADR 0012)"
    && lib.assertMsg (host.config.services.ollama.package.drvPath == host.pkgs.ollama-rocm.drvPath)
    "${name}: ollama must stay on the ROCm package"
    && lib.assertMsg (host.config.services.ollama.host == "0.0.0.0" && host.config.services.ollama.port == ollamaPort)
    "${name}: ollama must bind 0.0.0.0 on the declared port"
    && lib.assertMsg (!host.config.services.ollama.openFirewall) "${name}: ollama must not open the firewall"
    && lib.assertMsg (envOk host) "${name}: ollama environment variables diverged from the pinned set"
    && lib.assertMsg (!(host.config.systemd.services ? ollama-model-import))
    "${name}: the model is runtime state; no provisioning unit may exist (ADR 0012)";
  cleanOk = host: let
    name = host.config.networking.hostName;
  in
    lib.assertMsg (!host.config.services.ollama.enable) "${name}: only the desktop may run ollama (ADR 0012)";
  exposureOk = host: let
    name = host.config.networking.hostName;
    fw = host.config.networking.firewall;
    exp = host.config.securityExposure;
    globalOk = !(builtins.elem ollamaPort fw.allowedTCPPorts);
    tailnet = builtins.elem ollamaPort exp.tailnetTCPPorts && builtins.elem ollamaPort fw.interfaces.tailscale0.allowedTCPPorts;
    off = !(builtins.elem ollamaPort exp.tailnetTCPPorts) && !(builtins.elem ollamaPort fw.interfaces.tailscale0.allowedTCPPorts);
  in
    lib.assertMsg globalOk "${name}: 11434 must stay out of the global firewall allowlist"
    && (
      if host.config.services.ollama.enable
      then lib.assertMsg tailnet "${name}: ollama must be exposed on the tailnet only (ADR 0013)"
      else lib.assertMsg off "${name}: only the desktop may open 11434 on the tailnet (ADR 0013)"
    );
  noRef = file: needle:
    lib.assertMsg (!(lib.hasInfix (lib.toLower needle) (lib.toLower (builtins.readFile file))))
    "${toString file} must not reference ${needle} (removed)";
  structureChecks =
    lib.assertMsg (mesh.ports ? ollama && mesh.ports.ollama == 11434)
    "mesh.ports.ollama must be declared as 11434"
    && lib.assertMsg (!(builtins.pathExists ../checks/05-ollama.nix)) "checks/05-ollama.nix must stay removed"
    && lib.assertMsg (!(builtins.pathExists ../checks/05-no-ollama.nix)) "checks/05-no-ollama.nix is replaced by checks/05-desktop-ollama.nix"
    && noRef ../flake.nix "llmit"
    && noRef ../flake.lock "llmit"
    && noRef ../modules/home/common.nix "llmit"
    && noRef ../modules/home/common.nix "ollama"
    && noRef ../modules/fish/fish/config.fish "ollama"
    && noRef ../modules/fish/fish/config.fish "llmit"
    && noRef ../scripts/security-wizard.sh "ollama";
  ok =
    structureChecks
    && lib.assertMsg (builtins.length enabled == 1) "exactly one host may run ollama (ADR 0012)"
    && builtins.all exposureOk hostList
    && builtins.all desktopOk enabled
    && builtins.all cleanOk (builtins.filter (h: !h.config.services.ollama.enable) hostList);
in
  c.runCheck "05-desktop-ollama" ok
