# modules/system/common.nix
{
  config,
  pkgs,
  ...
}: {
  imports = [./apps.nix ./security/exposure.nix ../kernel/kernel.nix ../ssh/ssh.nix ../docker/docker.nix ../vpn/school.nix];

  time.timeZone = "America/Chicago";
  fonts.packages = [pkgs.nerd-fonts.jetbrains-mono];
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
  services.scx-loader = {
    enable = true;
    config = {
      default_sched = "scx_lavd";
      default_mode = "Auto";
    };
  };

  boot.tmp = {
    useTmpfs = true;
    tmpfsSize = "50%";
  };

  # zram + zswap
  zramSwap.enable = true;
  zramSwap.memoryPercent = 20;
  boot.initrd.availableKernelModules = ["zstd" "lz4"];
  services.bootvine.enable = true;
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
    checkReversePath = "loose";
    allowPing = true;
  };
  networking.networkmanager.unmanaged = ["tailscale0"];
  systemd.services.tailscaled.serviceConfig.Environment = ["TS_DEBUG_FIREWALL_MODE=nftables"];
  systemd.network.wait-online.enable = false;
  boot.initrd.systemd.network.wait-online.enable = false;

  services.xserver.enable = true;
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;
  # Keep GNOME as a fallback session and Nautilus for the Niri file chooser.
  environment.gnome.excludePackages = with pkgs; [epiphany gnome-console gnome-tour];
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

  security.sudo.extraConfig = "Defaults pwfeedback";

  users.users."hyjing" = {
    isNormalUser = true;
    description = "HuaiYuan Jing";
    extraGroups = ["networkmanager" "wheel" "video" "audio"];
    shell = pkgs.zsh;
  };

  # programs.firefox.enable = true;
  nixpkgs.config.allowUnfree = true;
  # Lutris' FHS game runtime still needs GTK2 on both architectures. Keep the
  # package-specific warning, not allowBroken; remove when Lutris drops GTK2.
  # https://nixos.org/manual/nixpkgs/unstable/#sec-problems
  nixpkgs.config.problems.handlers."gtk+".broken = "warn";

  nix.settings = {
    experimental-features = ["nix-command" "flakes"];
    auto-optimise-store = true;
    max-jobs = "auto";
    cores = 0;
    trusted-users = ["root" "hyjing"];
  };

  # Weekly GC: keeps a two-week rollback window, then drops old generations
  # and any store paths no longer referenced by a root.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  system.stateVersion = "26.05";
}
