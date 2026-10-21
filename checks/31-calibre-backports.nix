{
  lib,
  pkgs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  failures = packages: let
    module = import ../modules/calibre/calibre.nix {
      inherit lib;
      pkgs = packages;
    };
  in
    map (a: a.message) (lib.filter (a: !a.assertion) (module.assertions or []));
  withOpenjtalk = change:
    pkgs // {
      python3Packages = pkgs.python3Packages.overrideScope (_final: prev: {
        pyopenjtalk-plus = prev.pyopenjtalk-plus.overridePythonAttrs change;
      });
    };
  # Model upstream adding the known patch, including a renamed patch file.
  patched = withOpenjtalk (old: {
    patches = (old.patches or []) ++ [
      (pkgs.fetchpatch {
        name = "upstream-cython-compatibility.patch";
        url = "https://github.com/tsukumijima/pyopenjtalk-plus/commit/90b644f9e9d397882e6eafe4dcd1843a4fde6a63.patch";
        includes = ["tests/test_frontend.py"];
        hash = "sha256-Jb7T/bRUHxqwBLwV6xYC/teaFHm5GmqJxA7sCX+oiNI=";
      })
    ];
  });
  upgraded = withOpenjtalk (_old: {version = "0.4.2";});
  fixedSpeechd = pkgs.speechd-minimal.overrideAttrs (old: {
    nativeBuildInputs = old.nativeBuildInputs ++ [pkgs.python314];
    buildInputs = lib.remove pkgs.python314 old.buildInputs;
  });
  blocksWith = packages: text:
    lib.any (lib.hasInfix text) (failures packages);
  ok =
    lib.assertMsg (failures pkgs == [])
    "Calibre: current upstream must still need the local backports"
    && lib.assertMsg (blocksWith patched "576063")
    "Calibre: the upstream Cython fix must trigger cleanup even if renamed"
    && lib.assertMsg (blocksWith upgraded "0.4.2")
    "Calibre: a new pyopenjtalk-plus release must trigger review"
    && lib.assertMsg (blocksWith (pkgs // {speechd-minimal = fixedSpeechd;}) "576062")
    "Calibre: the upstream speechd fix must trigger cleanup independently"
    && lib.assertMsg (builtins.length (failures (patched // {speechd-minimal = fixedSpeechd;})) == 2)
    "Calibre: both upstream fixes must report both cleanup actions";
in
  c.runCheck "31-calibre-backports" ok
