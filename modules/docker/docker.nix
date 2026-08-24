# modules/docker/docker.nix
# Rootless Docker daemon, both hosts.
#
# Deliberately no rootful daemon: no /run/docker.sock, no docker group —
# the rootless user daemon listens on $XDG_RUNTIME_DIR/docker.sock instead.
# checks/06-docker.nix pins this decision; flip it there first if you ever
# want rootful docker back.
#
# The nixpkgs docker package bundles rootlesskit + slirp4netns + fuse-overlayfs,
# so dockerd-rootless runs as a per-user systemd service (starts on login).
{
  pkgs,
  ...
}: {
  virtualisation.docker.rootless = {
    enable = true;
    # DOCKER_HOST=unix://$XDG_RUNTIME_DIR/docker.sock for login shells, so the
    # plain `docker` CLI talks to the user's daemon without extra config.
    setSocketVariable = true;
  };

  environment.systemPackages = with pkgs; [
    docker-compose
  ];
}
