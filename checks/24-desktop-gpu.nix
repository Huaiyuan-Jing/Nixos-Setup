{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  desktop = hosts.desktop.config;
  graphics = desktop.hardware.graphics;
  hasPackage = name: packages: lib.any (p: lib.getName p == name) packages;
  # GPU selection belongs to the application (or the host-local compositor
  # config), so Intel compute and AMD display can coexist after the migration.
  gpuOverrides = [
    "DRI_PRIME"
    "MESA_VK_DEVICE_SELECT"
    "MESA_VK_DEVICE_SELECT_FORCE_DEFAULT_DEVICE"
    "MESA_LOADER_DRIVER_OVERRIDE"
    "VK_DRIVER_FILES"
    "VK_ICD_FILENAMES"
    "LIBVA_DRIVER_NAME"
    "ONEAPI_DEVICE_SELECTOR"
    "ZE_AFFINITY_MASK"
  ];
  globalEnvironments = [
    desktop.environment.variables
    desktop.environment.sessionVariables
    desktop.home-manager.users.hyjing.home.sessionVariables
  ];
  ok =
    lib.assertMsg (graphics.enable && graphics.enable32Bit)
    "desktop: native and 32-bit graphics are required for desktop/Wine/Steam"
    && lib.assertMsg (lib.all (driver: builtins.elem driver desktop.boot.initrd.kernelModules) ["xe" "amdgpu"])
    "desktop: Intel xe and AMD amdgpu must be available for early display startup"
    && lib.assertMsg (desktop.hardware.enableRedistributableFirmware)
    "desktop: Intel and AMD GPUs require redistributable firmware"
    && lib.assertMsg (lib.all (driver: !(builtins.elem driver desktop.boot.blacklistedKernelModules)) ["xe" "amdgpu"])
    "desktop: Intel and AMD GPU drivers must coexist"
    && lib.assertMsg (lib.getName graphics.package == "mesa" && lib.getName graphics.package32 == "mesa")
    "desktop: both architectures must retain Mesa's Intel/AMD graphics drivers"
    && lib.assertMsg (hasPackage "intel-media-driver" graphics.extraPackages && hasPackage "vpl-gpu-rt" graphics.extraPackages)
    "desktop: Intel VA-API and oneVPL video acceleration must be installed"
    && lib.assertMsg (hasPackage "intel-media-driver" graphics.extraPackages32)
    "desktop: Intel VA-API must also be available to 32-bit applications"
    && lib.assertMsg (hasPackage "intel-compute-runtime" graphics.extraPackages)
    "desktop: Intel OpenCL/Level Zero must be available for local compute"
    && lib.assertMsg (builtins.elem "render" desktop.users.users.hyjing.extraGroups)
    "desktop: hyjing needs render-node access for headless Intel compute"
    && lib.assertMsg (lib.all (env: lib.all (name: !(builtins.hasAttr name env)) gpuOverrides) globalEnvironments)
    "desktop: select GPUs per application, never through global driver overrides";
in
  c.runCheck "24-desktop-gpu" ok
