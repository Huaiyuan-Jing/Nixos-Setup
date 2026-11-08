# checks/38-sleepy-launcher-aws-lc.nix
# nixpkgs' Rust setup hook exports AWS_LC_SYS_USE_SYSTEM=1 for every cargo build,
# so aws-lc-sys >= 0.42 needs a system AWS-LC. AAGL's sleepy-launcher predates
# that hook, so hosts/desktop/default.nix rebuilds the wrapper with aws-lc added.
# This check fails as soon as upstream handles AWS-LC itself, as a reminder to
# drop the override, use the upstream package again and delete this check.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  host = hosts.desktop;
  cfg = host.config.programs.sleepy-launcher;
  upstream = host.pkgs.sleepy-launcher;
  upstreamUnwrapped = upstream.unwrapped;

  # Inputs the upstream unwrapped package declares for the cargo build.
  upstreamInputs = lib.concatLists (map (attr: upstreamUnwrapped.${attr} or []) [
    "buildInputs"
    "nativeBuildInputs"
    "propagatedBuildInputs"
  ]);
  hasAwsLc = inputs: lib.any (p: lib.getName p == "aws-lc") inputs;

  # Upstream has taken over when it supplies a system AWS-LC or opts out of the
  # nixpkgs hook (dontCargoUseSystemLibs / AWS_LC_SYS_USE_SYSTEM=0 /
  # AWS_LC_SYS_SYSTEM_DIR).
  env = upstreamUnwrapped.env or {};
  useSystem = env.AWS_LC_SYS_USE_SYSTEM or null;
  upstreamHandlesAwsLc =
    hasAwsLc upstreamInputs
    || (upstreamUnwrapped.dontCargoUseSystemLibs or false)
    || useSystem == "0"
    || useSystem == 0
    || env ? AWS_LC_SYS_SYSTEM_DIR;

  # The workaround must still be active and must actually add the input to the
  # wrapper that lands in environment.systemPackages.
  overrideInUse = cfg.package.drvPath != upstream.drvPath;
  overrideHasAwsLc = hasAwsLc ((cfg.package.unwrapped or {}).buildInputs or []);
  ok =
    lib.assertMsg cfg.enable
    "38-sleepy-launcher-aws-lc: desktop disables programs.sleepy-launcher; drop this check or re-enable the launcher"
    && lib.assertMsg (!upstreamHandlesAwsLc)
    "38-sleepy-launcher-aws-lc: AAGL upstream now handles AWS-LC (system aws-lc input or a nixpkgs-hook opt-out). Remove the sleepyLauncher override in hosts/desktop/default.nix, use pkgs.sleepy-launcher again, and delete this check."
    && lib.assertMsg overrideInUse
    "38-sleepy-launcher-aws-lc: programs.sleepy-launcher.package must be the aws-lc wrapper, not the upstream package"
    && lib.assertMsg overrideHasAwsLc
    "38-sleepy-launcher-aws-lc: the sleepy-launcher override no longer adds aws-lc to the unwrapped buildInputs";
in
  c.runCheck "38-sleepy-launcher-aws-lc" ok
