# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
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
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ./encrypted-pool.nix
    inputs.aagl.nixosModules.default
    inputs.localllm.nixosModules.native
    ../../modules/syncthing/pairing.nix
  ];

  services.localllmNative.enable = true;

  # Keep this installation's compatibility baseline and signing policy.
  system.stateVersion = lib.mkForce "26.11";
  boot.lanzaboote = {
    allowUnsigned = false;
    autoGenerateKeys.enable = false;
    autoEnrollKeys.enable = false;
  };
  # GNOME remains available in GDM as a fallback.
  services.displayManager.defaultSession = "niri";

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

  # Ryzen 7 7800X3D: use Chaotic's published Zen 4 build without local overrides.
  boot.kernelPackages = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto-znver4;

  # The monitor is on Intel; the discrete and integrated AMD GPUs also enumerate.
  # Load both KMS drivers without depending on PCI/card enumeration order.
  boot.initrd.kernelModules = ["xe" "amdgpu"];
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    # Mesa supplies Intel ANV/iris and AMD RADV/radeonsi on both architectures.
    extraPackages = with pkgs; [
      intel-media-driver
      vpl-gpu-rt
      intelComputeRuntime # OpenCL + Level Zero; Vulkan compute comes from Mesa.
    ];
    extraPackages32 = [pkgs.pkgsi686Linux.intel-media-driver];
  };
  # Keep GPU compute accessible through SSH/headless sessions as well.
  # `libvirtd` grants qemu:///system access to the desktop user (socket group
  # plus the module's polkit rule); no `kvm` group is needed.
  users.users.hyjing.extraGroups = ["render" "libvirtd"];
  environment.systemPackages = with pkgs; [
    pciutils
    vulkan-tools
    libva-utils
    clinfo
    nvtop # Intel xe today, Intel + AMD after the OCuLink migration.
  ];

  programs.sleepy-launcher.enable = true;
  programs.honkers-railway-launcher.enable = true;
  # aagl `main` tracks nixos-unstable, but upstream left its release marker at
  # 26.11 after the 27.05 branch-off. Skip the check only for 27.05; it returns
  # at the next branch-off so a real branch mismatch still warns.
  aagl.enableNixpkgsReleaseBranchCheck = lib.trivial.release != "27.05";
  virtualisation.podman.enable = true;
  # Host virtualisation baseline: KVM-accelerated QEMU reachable as the normal
  # user via qemu:///system. Guests, networks and GPU passthrough stay out of
  # scope for now.
  virtualisation.libvirtd.enable = true;
  # XeStrata runs as a transient user service; allow its API only over Tailscale.
  securityExposure.tailnetTCPPorts = [8095];
}
