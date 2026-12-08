# modules/system/security/exposure.nix
# The threat-model surface, declared once: the firewall allowlist and sysctl
# baseline are consumed from this table, so the table is the only place an
# exposure decision is edited. The avahi 5353 exception is deliberately absent
# from this table: an upstream module opens it, so it stays an explicit,
# watchable exception rather than a declared decision.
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
      description = "UDP ports allowed through the firewall on all interfaces (the Tailscale port is added when enabled).";
    };
    tailnetTCPPorts = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [];
      description = "Extra TCP ports allowed on tailscale0 only, in addition to enabled SSH listeners.";
    };
    sysctl = lib.mkOption {
      type = lib.types.attrsOf lib.types.int;
      default = sysctlBaseline;
      description = "The sysctl hardening baseline applied to the kernel.";
    };
  };
  config = {
    securityExposure.tailnetTCPPorts = [4096]; # Manually hosted OpenCode 2 server.
    boot.kernel.sysctl = {
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
    } // cfg.sysctl;
    networking.firewall.allowedTCPPorts = cfg.tcpPorts;
    networking.firewall.allowedUDPPorts = cfg.udpPorts ++ lib.optional config.services.tailscale.enable config.services.tailscale.port;
    networking.firewall.interfaces.tailscale0.allowedTCPPorts =
      lib.optionals config.services.openssh.enable config.services.openssh.ports
      ++ cfg.tailnetTCPPorts;
  };
}
