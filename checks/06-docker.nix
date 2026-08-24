# checks/06-docker.nix
# Pins the docker security decision: the daemon must run rootless (user-scope
# dockerd on $XDG_RUNTIME_DIR/docker.sock). The rootful daemon must stay off —
# /run/docker.sock plus the docker group is root-equivalent, which this repo's
# threat model deliberately does not grant to containers.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name:
    lib.assertMsg host.config.virtualisation.docker.rootless.enable
    "${name}: docker daemon must run rootless (virtualisation.docker.rootless.enable)"
    && lib.assertMsg (!host.config.virtualisation.docker.enable)
    "${name}: rootful docker daemon must not be enabled (no /run/docker.sock, no docker group)";
in
  c.mkHostCheck "06-docker" assertHost (lib.attrValues hosts)
