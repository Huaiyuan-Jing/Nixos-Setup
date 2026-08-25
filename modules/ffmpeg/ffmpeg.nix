# modules/ffmpeg/ffmpeg.nix
# Native-optimized ffmpeg on all devices, mirroring the kernel policy: every
# ffmpeg variant is rebuilt with `-march=native` so each host gets the maximum
# ISA tuning its own CPU supports. The binaries are self-built and uncached,
# machine-specific in the same way the NATIVE kernel is.
#
# The stdenv override goes through nixpkgs' blessed `impureUseNativeOptimizations`
# adapter rather than hand-appending the flag: it sets `NIX_ENFORCE_NO_NATIVE =
# false` (cc-wrapper otherwise strips `-march=native` as impure) and marks the
# derivation `allowSubstitutes = false` so the self-built binaries are never
# fetched from a cache tuned for another CPU.
{pkgs, ...}: {
  nixpkgs.overlays = [
    (final: prev: let
      nativeMarch = pkg:
        pkg.override {
          stdenv = prev.stdenvAdapters.impureUseNativeOptimizations prev.stdenv;
        };
      names = builtins.concatMap (v: [
        "ffmpeg_${v}"
        "ffmpeg_${v}-headless"
        "ffmpeg_${v}-full"
      ]) ["4" "6" "7" "8" "9"];
    in
      builtins.listToAttrs (map (n: {
          name = n;
          value = nativeMarch prev.${n};
        })
        names)
      // {
        ffmpeg = final.ffmpeg_9;
        ffmpeg-headless = final.ffmpeg_9-headless;
        ffmpeg-full = final.ffmpeg_9-full;
      })
  ];

  environment.systemPackages = [pkgs.ffmpeg];
}
