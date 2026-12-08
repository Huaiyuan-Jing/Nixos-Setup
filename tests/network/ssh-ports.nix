# nix eval --impure --file tests/network/ssh-ports.nix
let
  repo = toString ../..;
  hosts = (builtins.getFlake "git+file://${repo}").nixosConfigurations;
  followsListener = host: let
    moved =
      (host.extendModules {
        modules = [({lib, ...}: {services.openssh.ports = lib.mkForce [2222];})];
      }).config;
    tailnet = moved.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
  in
    builtins.elem 2222 tailnet
    && !builtins.elem 22 tailnet
    && !builtins.elem 2222 moved.networking.firewall.allowedTCPPorts
    && !moved.services.openssh.openFirewall;
in
  assert followsListener hosts.desktop || throw "desktop firewall did not follow the SSH listener";
  assert followsListener hosts.framework || throw "framework firewall did not follow the SSH listener";
  true
