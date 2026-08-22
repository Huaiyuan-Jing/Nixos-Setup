# modules/system/common.nix
{
  config,
  pkgs,
  ...
}: {
  imports = [./apps.nix ../kernel/kernel.nix ../ssh/ssh.nix];

  time.timeZone = "America/Chicago";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5.addons = with pkgs; [
      qt6Packages.fcitx5-chinese-addons
      fcitx5-gtk
    ];
  };
  services.scx = {
    enable = true;
    # scheduler = "scx_rusty";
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

  # zram + zswap
  zramSwap.enable = true;
  zramSwap.memoryPercent = 20;
  boot.initrd.availableKernelModules = ["zstd" "lz4"];
  boot.kernelParams = [
    "zswap.enabled=1"
    # 如果需要，你还可以添加其他 zswap 参数，例如：
    # "zswap.compressor=zstd"
    # "zswap.max_pool_percent=20"
  ];

  networking.networkmanager.enable = true;
  services.tailscale.enable = true;
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [22000];
    allowedUDPPorts = [config.services.tailscale.port 22000 21027];
    checkReversePath = "loose";
    allowPing = true;
    interfaces.tailscale0.allowedTCPPorts = [22];
  };
  networking.networkmanager.unmanaged = ["tailscale0"];
  systemd.services.tailscaled.serviceConfig.Environment = ["TS_DEBUG_FIREWALL_MODE=nftables"];
  systemd.network.wait-online.enable = false;
  boot.initrd.systemd.network.wait-online.enable = false;

  services.xserver.enable = true;
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  services.printing.enable = true;
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  users.users."hyjing" = {
    isNormalUser = true;
    description = "HuaiYuan Jing";
    extraGroups = ["networkmanager" "wheel" "video" "audio"];
    shell = pkgs.fish;
    openssh.authorizedKeys.keyFiles = ["/home/hyjing/.ssh/id_ed25519.pub"];
  };

  # programs.firefox.enable = true;
  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    experimental-features = ["nix-command" "flakes"];
    auto-optimise-store = true;
    max-jobs = "auto";
    cores = 0;
    trusted-users = ["root" "hyjing"];
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };
  system.stateVersion = "26.05";
}
