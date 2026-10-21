{
  lib,
  pkgs,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  chaoticPkgs = inputs.chaotic.legacyPackages.x86_64-linux;
  # hosts/framework/default.nix overrides framework-laptop-kmod only while the
  # pinned nixpkgs installs the module by hand: nixpkgs #571181 made the modules
  # aggregator require a per-module signing certificate, which only Kbuild's
  # modules_install produces. Upstream NixOS/nixpkgs@e81ffa28fd6 fixes the
  # package; once that reaches the pin, this check (and the host's own throw)
  # fail until the override is deleted.
  kmod = chaoticPkgs.linuxPackages_cachyos-lto.framework-laptop-kmod;
  hasUpstreamFix = kmod ? installTargets;
in
  c.runCheck "32-framework-kmod-override" (
    lib.assertMsg (!hasUpstreamFix) ''
      hosts/framework/default.nix: framework-laptop-kmod now installs through
      Kbuild modules_install (upstream NixOS/nixpkgs@e81ffa28fd6 has reached
      the pinned nixpkgs). Delete the boot.kernelPackages override and its
      comment; the framework host will not evaluate while it is still there.
    ''
  )
