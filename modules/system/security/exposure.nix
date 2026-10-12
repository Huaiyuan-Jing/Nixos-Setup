# modules/system/security/exposure.nix
# The threat-model surface, declared once: firewall allowlist and sysctl
# baseline are consumed from this table by the configuration, and verified
# against it by the firewall/sysctl flake check. The avahi 5353 exception is
# deliberately absent from this table: an upstream module opens it, and the
# check's pinned allowlist keeps it as an explicit, watchable exception.
{
  config,
  lib,
  ...
}: let
  cfg = config.securityExposure;
  sysctlBaseline = {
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
in {
  options.securityExposure = {
    tcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [22000];
      description = "TCP ports allowed through the firewall on all interfaces.";
    };
    udpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [22000 21027];
      description = "UDP ports allowed through the firewall on all interfaces (the tailscale port is added automatically).";
    };
    tailnetTCPPorts = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [22 4096]; # SSH and the manually hosted OpenCode 2 server.
      description = "TCP ports allowed on the tailscale0 interface only.";
    };
    sysctl = lib.mkOption {
      type = lib.types.attrsOf lib.types.int;
      default = sysctlBaseline;
      description = "The sysctl hardening baseline applied to the kernel.";
    };
  };
  config = {
    boot.kernel.sysctl = {
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
    } // cfg.sysctl;
    networking.firewall.allowedTCPPorts = cfg.tcpPorts;
    networking.firewall.allowedUDPPorts = cfg.udpPorts ++ [config.services.tailscale.port];
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = cfg.tailnetTCPPorts;
  };
}
