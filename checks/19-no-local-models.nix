# checks/19-no-local-models.nix
# Pins the removal decision (ADR 0011): the Ternary-Bonsai model server and all
# local model serving are gone from both hosts. No host may enable a
# llama-prism service; 11435 is out of the mesh and the firewall exposure
# table; the module, the package and the old check stay deleted; and the
# removed references stay removed.
{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;
  assertHost = host: name:
    lib.assertMsg (!(host.config.services ? llama-prism))
    "${name}: services.llama-prism must stay removed (ADR 0011)"
    && lib.assertMsg (!(builtins.elem 11435 host.config.securityExposure.tailnetTCPPorts))
    "${name}: 11435 must not be in the tailnet exposure table (ADR 0011)"
    && lib.assertMsg (!(builtins.elem 11435 host.config.networking.firewall.interfaces.tailscale0.allowedTCPPorts))
    "${name}: 11435 must not be allowed on tailscale0 (ADR 0011)";
  missing = p: !(builtins.pathExists p);
  noRef = file: needle:
    lib.assertMsg (!(lib.hasInfix (lib.toLower needle) (lib.toLower (builtins.readFile file))))
    "${toString file} must not reference ${needle} (removed, ADR 0011)";
  structureChecks =
    lib.assertMsg (!(mesh.ports ? llamaPrism))
    "mesh.ports.llamaPrism must stay removed (ADR 0011)"
    && lib.assertMsg (missing ../modules/llama-prism)
    "modules/llama-prism must stay removed (ADR 0011)"
    && lib.assertMsg (missing ../pkgs/llama-prism.nix)
    "pkgs/llama-prism.nix must stay removed (ADR 0011)"
    && lib.assertMsg (missing ../checks/19-llama-prism.nix)
    "checks/19-llama-prism.nix must stay removed (ADR 0011)"
    && noRef ../flake.nix "llama-prism"
    && noRef ../modules/system/common.nix "llama-prism"
    && noRef ../hosts/desktop/default.nix "llama-prism"
    && noRef ../scripts/security-wizard.sh "llamaPrism"
    && noRef ../CONTEXT.md "Ternary model server";
  ok = structureChecks && builtins.all (host: assertHost host host.config.networking.hostName) hostList;
in
  c.runCheck "19-no-local-models" ok
