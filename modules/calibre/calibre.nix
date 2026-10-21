{
  lib,
  pkgs,
  ...
}: let
  # Temporary backports for nixpkgs 02c087f3fe67; keep the rest of the lock current.
  # See README.md for removal once upstream also includes the runtime wiring.
  upstreamOpenjtalk = pkgs.python3Packages.pyopenjtalk-plus;
  cythonFix = pkgs.fetchpatch {
    name = "fix-cython-3.3.0.patch";
    url = "https://github.com/tsukumijima/pyopenjtalk-plus/commit/90b644f9e9d397882e6eafe4dcd1843a4fde6a63.patch";
    includes = ["tests/test_frontend.py"];
    hash = "sha256-Jb7T/bRUHxqwBLwV6xYC/teaFHm5GmqJxA7sCX+oiNI=";
  };
  hasUpstreamCythonFix = lib.any (patch:
    toString patch == toString cythonFix
    || (builtins.isAttrs patch
      && lib.hasInfix "90b644f9e9d397882e6eafe4dcd1843a4fde6a63" (patch.url or "")))
  (upstreamOpenjtalk.patches or []);
  upstreamSpeechd = pkgs.speechd-minimal.override {
    python3Packages = pkgs.python314Packages;
  };
  pythonPackages = pkgs.python3Packages.overrideScope (_final: prev: {
    pyopenjtalk-plus = prev.pyopenjtalk-plus.overridePythonAttrs (old: {
      # https://github.com/NixOS/nixpkgs/pull/576063
      # Retain the test, accepting Cython's updated TypeError message.
      patches = (old.patches or []) ++ [cythonFix];
    });
  });
  speechd = upstreamSpeechd.overrideAttrs (old: {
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
  assertions = [
    {
      assertion = !hasUpstreamCythonFix;
      message = ''
        Calibre backport cleanup required: locked nixpkgs includes PR #576063.
        Remove the Cython patch/pythonPackages override and its retirement assertions
        from modules/calibre/calibre.nix; let Piper use its upstream Python packages.
        Keep the remaining speechd/runtime fixes until verified (modules/calibre/README.md).
      '';
    }
    {
      assertion = upstreamOpenjtalk.version == "0.4.1-post9";
      message = ''
        Calibre backport review required: pyopenjtalk-plus changed to ${upstreamOpenjtalk.version}.
        The Cython patch targets 0.4.1-post9. Verify upstream and remove or refresh
        the patch and its retirement assertions in modules/calibre/calibre.nix.
        See modules/calibre/README.md; a version change alone does not prove the fix.
      '';
    }
    {
      assertion = !lib.elem pkgs.python314 upstreamSpeechd.nativeBuildInputs;
      message = ''
        Calibre backport cleanup required: locked nixpkgs includes the PR #576062 fix.
        Remove the speechd nativeBuildInputs/buildInputs override and its retirement
        assertion from modules/calibre/calibre.nix. Verify the installed Calibre
        speechd import before removing the runtime wrapper (modules/calibre/README.md).
      '';
    }
  ];
  home.packages = [calibre];
}
