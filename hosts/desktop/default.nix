# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  lib,
  pkgs,
  inputs,
  ...
}: let
  mesh = import ../../modules/mesh/mesh.nix;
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
    inputs.aagl.nixosModules.default
    ../../modules/syncthing/pairing.nix
  ];

  # JoinNow enrolls this Desktop at runtime. The sandboxed supplicant needs
  # group read access to the CA and encrypted PKCS#12 files (root-owned, 0640).
  systemd.tmpfiles.rules = ["d /etc/uiuc-wifi 0750 root wpa_supplicant -"];

  # Ryzen 7 7800X3D: use Chaotic's published Zen 4 build without local overrides.
  boot.kernelPackages = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto-znver4;

  # 64 GiB, preallocated and swapon-verified on one device of the Btrfs pool.
  # Omit size: automatic recreation could place extents on multiple devices.
  # Provisioning and maintenance: docs/runbooks/desktop-swap.md.
  swapDevices = [
    {
      device = "/swap/swapfile";
      priority = 0;
    }
  ];

  # Intel B70 drives the desktop today; the future OCuLink RX 9060 XT will
  # take over display/games while Intel stays available for compute.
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
    nvtopPackages.full # Intel xe today, Intel + AMD after the OCuLink migration.
  ];

  boot.initrd.luks.devices."luks-788e945c-8e63-44d5-826b-934661d84f6d".device = "/dev/disk/by-uuid/788e945c-8e63-44d5-826b-934661d84f6d";

  programs.sleepy-launcher.enable = true;
  programs.honkers-railway-launcher.enable = true;
  virtualisation.podman.enable = true;
  # Host virtualisation baseline: KVM-accelerated QEMU reachable as the normal
  # user via qemu:///system. Guests, networks and GPU passthrough stay out of
  # scope for now.
  virtualisation.libvirtd.enable = true;
  # XeStrata runs as a transient user service; allow its API only over Tailscale.
  securityExposure.tailnetTCPPorts = [mesh.ports.ssh 4096 8095];
}
