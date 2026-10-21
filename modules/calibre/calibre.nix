{
  lib,
  pkgs,
  ...
}: let
  # Temporary backports for nixpkgs 02c087f3fe67; keep the rest of the lock current.
  # See README.md for removal once upstream also includes the runtime wiring.
  pythonPackages = pkgs.python3Packages.overrideScope (_final: prev: {
    pyopenjtalk-plus = prev.pyopenjtalk-plus.overridePythonAttrs (old: {
      # https://github.com/NixOS/nixpkgs/pull/576063
      # Retain the test, accepting Cython's updated TypeError message.
      # Deduplicate the upstream patch when the channel catches up.
      patches = lib.unique (
        (old.patches or [])
        ++ lib.optional (old.version == "0.4.1-post9") (pkgs.fetchpatch {
          name = "fix-cython-3.3.0.patch";
          url = "https://github.com/tsukumijima/pyopenjtalk-plus/commit/90b644f9e9d397882e6eafe4dcd1843a4fde6a63.patch";
          includes = ["tests/test_frontend.py"];
          hash = "sha256-Jb7T/bRUHxqwBLwV6xYC/teaFHm5GmqJxA7sCX+oiNI=";
        })
      );
    });
  });
  speechd = (pkgs.speechd-minimal.override {
    python3Packages = pkgs.python314Packages;
  }).overrideAttrs (old: {
    # https://github.com/NixOS/nixpkgs/pull/576062
    # Calibre uses python314Packages. With strictDeps, Python must be a
    # native build input or configure silently omits the speechd module.
    nativeBuildInputs = lib.unique (old.nativeBuildInputs ++ [pkgs.python314]);
    buildInputs = lib.remove pkgs.python314 old.buildInputs;
  });
  calibre =
    (pkgs.calibre.override {
      piper-tts = pkgs.piper-tts.override {
        python3Packages = pythonPackages;
      };
      speechd-minimal = speechd;
    })
    .overrideAttrs (old: {
      # Upstream's manual Qt wrappers omit speechd from the Python environment.
      preFixup = ''
        qtWrapperArgs+=(--prefix PYTHONPATH : "${speechd}/${pkgs.python314.sitePackages}")
      '' + old.preFixup;
      # The build environment's PYTHONPATH otherwise hides the runtime failure.
      postInstallCheck = (old.postInstallCheck or "") + ''
        env -u PYTHONPATH "$out/bin/calibre-debug" -c 'from speechd.client import SSIPClient'
      '';
    });
in {
  home.packages = [calibre];
}
