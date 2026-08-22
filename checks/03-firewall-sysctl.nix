{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: ts0: let
    fw = host.config.networking.firewall;
    sys = host.config.boot.kernel.sysctl;
    steam = host.config.programs.steam;
    sorted = l: builtins.sort (a: b: a < b) l;
  in
    lib.assertMsg (sorted fw.allowedTCPPorts == [22000] && sorted fw.allowedUDPPorts == [5353 21027 22000 41641] && fw.trustedInterfaces == ["lo"])
    "${name}: firewall allowlist mismatch"
    && lib.assertMsg (sorted fw.interfaces.tailscale0.allowedTCPPorts == sorted ts0)
    "${name}: tailscale0 ports mismatch"
    && lib.assertMsg (
      (sys."kernel.kptr_restrict" or (-1)) == 2
      && (sys."kernel.dmesg_restrict" or (-1)) == 1
      && (sys."kernel.unprivileged_bpf_disabled" or (-1)) == 1
      && (sys."net.ipv4.tcp_syncookies" or (-1)) == 1
      && (sys."net.ipv4.conf.default.rp_filter" or (-1)) == 1
      && (sys."net.ipv4.conf.all.accept_redirects" or (-1)) == 0
      && (sys."net.ipv4.conf.default.accept_redirects" or (-1)) == 0
      && (sys."net.ipv4.conf.all.send_redirects" or (-1)) == 0
      && (sys."net.ipv4.conf.default.send_redirects" or (-1)) == 0
      && (sys."net.ipv4.conf.all.accept_source_route" or (-1)) == 0
      && (sys."net.ipv4.conf.default.accept_source_route" or (-1)) == 0
      && (sys."net.ipv6.conf.all.accept_redirects" or (-1)) == 0
      && (sys."net.ipv6.conf.default.accept_redirects" or (-1)) == 0
      && (sys."net.ipv4.icmp_echo_ignore_broadcasts" or (-1)) == 1
    )
    "${name}: sysctl baseline mismatch"
    && lib.assertMsg (!steam.remotePlay.openFirewall && !steam.dedicatedServer.openFirewall && !steam.localNetworkGameTransfers.openFirewall)
    "${name}: steam ports still open";
  ok = lib.assertMsg (assertHost thinkpad "thinkpad" [22]) "thinkpad firewall check failed"
    && lib.assertMsg (assertHost desktop "desktop" [22 11434]) "desktop firewall check failed";
in
  c.runCheck "03-firewall-sysctl" ok
