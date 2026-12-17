{
  lib,
  pkgs,
  inputs,
  ...
}: let
  # The pinned nixpkgs fixes IGC's dlopen path only for OpenCL. Level Zero
  # otherwise aborts in zeInit on B70 when it cannot load libigc.so.2.
  # Patch the cached driver without recompiling it; drop when upstream fixes it.
  intelComputeRuntime = pkgs.symlinkJoin {
    inherit (pkgs.intel-compute-runtime) name pname version;
    paths = [pkgs.intel-compute-runtime];
    nativeBuildInputs = [pkgs.patchelf];
    postBuild = ''
      driver="$(readlink -f ${pkgs.intel-compute-runtime}/lib/libze_intel_gpu.so.1)"
      target="$out/lib/$(basename "$driver")"
      cp --remove-destination "$driver" "$target"
      chmod u+w "$target"
      patchelf --add-rpath ${lib.makeLibraryPath [pkgs.intel-graphics-compiler]} "$target"
      ln -sfn "$(basename "$target")" "$out/lib/libze_intel_gpu.so.1"
    '';
  };
in {
  imports = [
    ./hardware-configuration.nix
    ./encrypted-pool.nix
    ../../modules/system/game-launchers.nix
    ./localllm-swift.nix
  ];

  services.localllmSwift.enable = true;

  system.stateVersion = lib.mkForce "26.11";
  boot.lanzaboote = {
    allowUnsigned = false;
    autoGenerateKeys.enable = false;
    autoEnrollKeys.enable = false;
  };
  services.displayManager.defaultSession = "niri";
  environment.gnome.excludePackages = with pkgs; [
    gnome-calendar gnome-contacts gnome-maps gnome-music gnome-weather
  ];
  networking.modemmanager.enable = false;

  # Speech Dispatcher and Calibre share eSpeak; keep its built-in voices.
  nixpkgs.overlays = [
    (_: prev: {espeak-ng = prev.espeak-ng.override {mbrolaSupport = false;};})
  ];

  # A registered security key is an alternative to a password for sudo only.
  security.pam = {
    services.sudo.u2f = {
      enable = true;
      control = "sufficient";
    };
    u2f.settings = {
      # Enrollment is local runtime state; keep the mapping root-owned.
      authfile = "/var/lib/sudo-u2f/keys";
      origin = "pam://desktop-sudo";
      cue = true;
      userpresence = 1;
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/sudo-u2f 0700 root root -"
    # JoinNow enrolls this Desktop at runtime. The sandboxed supplicant needs
    # group read access to the CA and encrypted PKCS#12 files (root-owned, 0640).
    "d /etc/uiuc-wifi 0750 root wpa_supplicant -"
  ];

  # RTL8852CE firmware times out when leaving Wi-Fi power save, dropping packets.
  networking.networkmanager.wifi.powersave = false;

  boot.kernelPackages = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto-znver4;

  # Load both KMS drivers without depending on PCI/card enumeration order.
  boot.initrd.kernelModules = ["xe" "amdgpu"];
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-media-driver
      vpl-gpu-rt
      intelComputeRuntime # OpenCL + Level Zero; Vulkan compute comes from Mesa.
    ];
    extraPackages32 = [pkgs.pkgsi686Linux.intel-media-driver];
  };
  # Headless GPU compute and qemu:///system access.
  users.users.hyjing.extraGroups = ["render" "libvirtd"];
  environment.systemPackages = with pkgs; [
    pciutils
    vulkan-tools
    libva-utils
    clinfo
    nvtop
  ];

  virtualisation.podman.enable = true;
  virtualisation.libvirtd.enable = true;
  # XeStrata runs as a transient user service; allow its API only over Tailscale.
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [8095];
}
