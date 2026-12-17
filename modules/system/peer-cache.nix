{config, lib, pkgs, ...}: let
  mesh = import ../mesh/mesh.nix;
  host = config.networking.hostName;
  peer = mesh.cachePeers.${host} or null;
  port = mesh.ports.nixCache;
  key = "/var/lib/nix-peer-cache/signing-key";
in {
  config = lib.mkIf (peer != null) {
    services.nix-serve = {
      enable = true;
      # The Perl server can keep listening while its workers fail to load Nix::Config.
      package = pkgs.nix-serve-ng;
      inherit port;
      bindAddress = mesh.hosts.${host}.tailnetIP;
      secretKeyFile = key;
      openFirewall = false;
    };
    systemd.services.nix-serve = {
      after = ["tailscaled.service"];
      unitConfig.ConditionPathExists = key;
      serviceConfig = {
        IPAddressDeny = "any";
        IPAddressAllow = mesh.hosts.${peer}.tailnetIP;
      };
    };
    networking.firewall.extraInputRules = ''
      iifname "tailscale0" ip saddr ${mesh.hosts.${peer}.tailnetIP} ip daddr ${mesh.hosts.${host}.tailnetIP} tcp dport ${toString port} accept
    '';
  };
}
