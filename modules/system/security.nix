{
  config,
  lib,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
in {
  services.openssh = {
    enable = true;
    openFirewall = false;
    ports = [mesh.ports.ssh];
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AuthorizedKeysFile = "/home/hyjing/.ssh/authorized_keys";
    };
  };

  networking.firewall = {
    enable = true;
    checkReversePath = "loose";
    allowPing = true;
    # Syncthing sync/discovery. Avahi opens UDP 5353 separately.
    allowedTCPPorts = [22000];
    allowedUDPPorts = [22000 21027] ++ lib.optional config.services.tailscale.enable config.services.tailscale.port;
    interfaces.tailscale0.allowedTCPPorts =
      lib.optionals config.services.openssh.enable config.services.openssh.ports
      ++ [4096]; # Former OpenCode server; confirm Desktop no longer needs it.
  };

  boot.kernel.sysctl = {
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.unprivileged_bpf_disabled" = 1;
    "net.ipv4.tcp_syncookies" = 1;
    "net.ipv4.conf.default.rp_filter" = 1;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.conf.default.accept_source_route" = 0;
    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;
    "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
  };
}
