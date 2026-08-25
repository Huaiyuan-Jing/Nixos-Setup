# checks/07-ffmpeg.nix
# Pins the native-optimization policy for ffmpeg: every host builds its ffmpeg
# with -march=native (self-built, machine-specific), mirroring the NATIVE kernel
# policy. The check inspects the ffmpeg installed in each host's system packages
# and asserts both that the flag is present and that it will actually take
# effect: cc-wrapper strips -march=native unless NIX_ENFORCE_NO_NATIVE is false.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hasNativeMarch = pkg:
    lib.hasInfix "-march=native" (pkg.env.NIX_CFLAGS_COMPILE or "")
    && !(pkg.NIX_ENFORCE_NO_NATIVE or true);
  assertHost = host: name: let
    ffmpegs = builtins.filter (p: p.pname or "" == "ffmpeg") host.config.environment.systemPackages;
    ok = ffmpegs != [] && builtins.all hasNativeMarch ffmpegs;
  in
    lib.assertMsg ok "${name}: ffmpeg must be built with -march=native and NIX_ENFORCE_NO_NATIVE disabled";
in
  c.mkHostCheck "07-ffmpeg" assertHost (lib.attrValues hosts)
