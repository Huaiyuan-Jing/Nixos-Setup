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

  # AAGL's sleepy-launcher predates nixpkgs' Rust "use system libraries" hook,
  # which exports AWS_LC_SYS_USE_SYSTEM=1 for every cargo build. aws-lc-sys
  # (pulled in by rustls/reqwest) then refuses to build its bundled copy and
  # requires a system AWS-LC, so rebuild the AAGL wrapper with aws-lc added.
  # checks/38-sleepy-launcher-aws-lc.nix fails once upstream handles this
  # itself; drop this override and use pkgs.sleepy-launcher again then.
  sleepyLauncher = let
    unwrapped = pkgs.sleepy-launcher.unwrapped.overrideAttrs (old: {
      buildInputs = (old.buildInputs or []) ++ [pkgs.aws-lc];
    });
  in
    pkgs.callPackage "${inputs.aagl}/pkgs/sleepy-launcher" {
      inherit unwrapped;
      wrapAAGL = pkgs.callPackage "${inputs.aagl}/pkgs/wrapAAGL" {};
    };
in {
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    inputs.aagl.nixosModules.default
    ../../modules/syncthing/pairing.nix
  ];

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
  users.users.hyjing.extraGroups = ["render"];
  environment.systemPackages = with pkgs; [
    pciutils
    vulkan-tools
    libva-utils
    clinfo
    nvtopPackages.full # Intel xe today, Intel + AMD after the OCuLink migration.
  ];

  boot.initrd.luks.devices."luks-788e945c-8e63-44d5-826b-934661d84f6d".device = "/dev/disk/by-uuid/788e945c-8e63-44d5-826b-934661d84f6d";

  programs.sleepy-launcher.enable = true;
  programs.sleepy-launcher.package = sleepyLauncher;
  programs.honkers-railway-launcher.enable = true;
  virtualisation.podman.enable = true;
  # XeStrata runs as a transient user service; allow its API only over Tailscale.
  securityExposure.tailnetTCPPorts = [mesh.ports.ssh 4096 8095];
}
