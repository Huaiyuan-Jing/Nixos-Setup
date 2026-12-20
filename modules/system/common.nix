{
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [./apps.nix ./fcitx5.nix ./rime.nix ./security.nix ./peer-cache.nix];

  # nyx-registry would also manage nix.nixPath.
  nix.registry.chaotic.flake = inputs.chaotic;
  # Keep Chaotic's derivation unchanged for binary cache hits.
  boot.kernelPackages = lib.mkDefault inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 2; # Keep the signed recovery entries selectable.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    configurationLimit = 4;
  };

  time.timeZone = lib.mkDefault "America/Chicago";
  fonts.packages = [pkgs.nerd-fonts.jetbrains-mono];
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = lib.genAttrs [
    "LC_ADDRESS" "LC_IDENTIFICATION" "LC_MEASUREMENT" "LC_MONETARY" "LC_NAME"
    "LC_NUMERIC" "LC_PAPER" "LC_TELEPHONE" "LC_TIME"
  ] (_: "en_US.UTF-8");

  services.scx-loader = {
    enable = true;
    config = {
      default_sched = "scx_flash";
      default_mode = "Auto";
    };
  };

  boot.tmp = {
    useTmpfs = true;
    tmpfsSize = "50%";
  };

  zramSwap.enable = true;
  zramSwap.memoryPercent = 20;
  boot.initrd.availableKernelModules = ["zstd" "lz4"];
  services.bootvine.enable = true;
  # CachyOS enables zswap by default. Use zram directly before disk swap.
  boot.kernelParams = ["zswap.enabled=0"];

  networking.networkmanager.enable = true;
  networking.modemmanager.enable = false;
  networking.networkmanager.plugins = [pkgs.networkmanager-openconnect];
  services.tailscale.enable = true;
  networking.nftables.enable = true;
  networking.networkmanager.unmanaged = ["tailscale0"];
  systemd.services.tailscaled.serviceConfig.Environment = ["TS_DEBUG_FIREWALL_MODE=nftables"];
  systemd.network.wait-online.enable = false;
  boot.initrd.systemd.network.wait-online.enable = false;

  services.xserver.enable = true;
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;
  # Keep GNOME as a fallback session and Nautilus for the Niri file chooser.
  environment.gnome.excludePackages = with pkgs; [
    epiphany gnome-console gnome-tour
    gnome-calendar gnome-contacts gnome-maps gnome-music gnome-weather
  ];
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

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  system.stateVersion = "26.05";
}
