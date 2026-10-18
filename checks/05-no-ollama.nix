# checks/05-no-ollama.nix
# Pins the removal decision (ADR 0014): local ollama is gone from both hosts.
# No host may enable services.ollama, the ollama CLI and llmit (its Ollama-only
# commit assistant) are out of home.packages, 11434 is out of the mesh and the
# firewall exposure table, and the module, the old checks and the old references
# stay deleted. No host serves models locally:
# checks/19-no-local-models.nix pins the llama-prism removal, this file pins
# ollama's.
{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;
  hasPkg = name: host:
    lib.any (p: (p.pname or "") == name || (p.name or "") == name) host.config.home-manager.users.hyjing.home.packages;
  assertHost = host: name:
    lib.assertMsg (!host.config.services.ollama.enable)
    "${name}: services.ollama must stay disabled (removed, ADR 0014)"
    && lib.assertMsg (!hasPkg "ollama" host)
    "${name}: the ollama CLI must not be installed"
    && lib.assertMsg (!hasPkg "llmit" host)
    "${name}: llmit must not be installed (it drives ollama)"
    && lib.assertMsg (!builtins.elem 11434 host.config.securityExposure.tailnetTCPPorts)
    "${name}: 11434 must not be in the tailnet exposure table (ADR 0014)"
    && lib.assertMsg (!(builtins.elem 11434 host.config.networking.firewall.interfaces.tailscale0.allowedTCPPorts))
    "${name}: 11434 must not be allowed on tailscale0 (ADR 0014)"
    && lib.assertMsg (!(builtins.elem 11434 host.config.networking.firewall.allowedTCPPorts))
    "${name}: 11434 must not be in the global firewall allowlist (ADR 0014)";
  missing = p: !(builtins.pathExists p);
  noRef = file: needle:
    lib.assertMsg (!(lib.hasInfix (lib.toLower needle) (lib.toLower (builtins.readFile file))))
    "${toString file} must not reference ${needle} (removed, ADR 0014)";
  structureChecks =
    lib.assertMsg (!(mesh.ports ? ollama))
    "mesh.ports.ollama must stay removed (ADR 0014)"
    && lib.assertMsg (missing ../modules/ollama)
    "modules/ollama must stay removed (ADR 0014)"
    && lib.assertMsg (missing ../checks/05-desktop-ollama.nix)
    "checks/05-desktop-ollama.nix must stay removed (ADR 0014)"
    && lib.assertMsg (missing ../checks/05-ollama.nix)
    "checks/05-ollama.nix must stay removed (ADR 0014)"
    && noRef ../flake.nix "ollama"
    && noRef ../flake.nix "llmit"
    && noRef ../flake.lock "ollama"
    && noRef ../flake.lock "llmit"
    && noRef ../modules/home/common.nix "ollama"
    && noRef ../modules/home/common.nix "llmit"
    && noRef ../modules/zsh/zsh.nix "ollama"
    && noRef ../modules/zsh/zsh.nix "llmit"
    && noRef ../modules/zsh/zshrc.zsh "ollama"
    && noRef ../modules/zsh/zshrc.zsh "llmit"
    && noRef ../hosts/desktop/default.nix "ollama";
  ok = structureChecks && builtins.all (host: assertHost host host.config.networking.hostName) hostList;
in
  c.runCheck "05-no-ollama" ok
