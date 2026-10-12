{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  baseline = {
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
  assertHost = host: name: let
    fw = host.config.networking.firewall;
    sys = host.config.boot.kernel.sysctl;
    exp = host.config.securityExposure;
    steam = host.config.programs.steam;
    sorted = l: builtins.sort (a: b: a < b) l;
    contains = declared: computed: builtins.all (p: builtins.elem p computed) declared;
    sysctlOk = builtins.all (k: (sys.${k} or (-1)) == baseline.${k}) (builtins.attrNames baseline);
  in
    lib.assertMsg (sorted fw.allowedTCPPorts == [22000] && sorted fw.allowedUDPPorts == [5353 21027 22000 41641] && fw.trustedInterfaces == ["lo"])
    "${name}: firewall allowlist mismatch"
    && lib.assertMsg (contains exp.tcpPorts fw.allowedTCPPorts && contains exp.udpPorts fw.allowedUDPPorts)
    "${name}: firewall config diverged from the declared exposure table"
    && lib.assertMsg (sorted fw.interfaces.tailscale0.allowedTCPPorts == sorted exp.tailnetTCPPorts)
    "${name}: tailscale0 ports diverged from the declared exposure table"
    && lib.assertMsg (sorted exp.tailnetTCPPorts == (if name == "desktop" then [22 4096 8095] else [22 4096]))
    "${name}: tailnet allowlist mismatch (OpenCode 2 on both hosts; XeStrata API is desktop-only)"
    && lib.assertMsg sysctlOk "${name}: sysctl baseline mismatch"
    && lib.assertMsg (exp.sysctl == baseline) "${name}: declared sysctl baseline diverged from the pinned baseline"
    && lib.assertMsg (!steam.remotePlay.openFirewall && !steam.dedicatedServer.openFirewall && !steam.localNetworkGameTransfers.openFirewall)
    "${name}: steam ports still open";
in
  c.mkHostCheck "03-firewall-sysctl" assertHost (lib.attrValues hosts)
