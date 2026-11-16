# modules/docker/docker.nix
# Rootless Docker daemon, both hosts.
#
# Deliberately no rootful daemon: no /run/docker.sock, no docker group —
# the rootless user daemon listens on $XDG_RUNTIME_DIR/docker.sock instead.
# If you ever want rootful docker back, this module is the only place to
# change: nothing else enables `virtualisation.docker` or adds a docker group.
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
