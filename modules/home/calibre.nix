pkgs: let
  # Calibre uses python314Packages, so build speechd against the same
  # interpreter before exposing its module to Calibre at runtime.
  speechd = pkgs.speechd-minimal.override {
    python3Packages = pkgs.python314Packages;
  };
in
  (pkgs.calibre.override {speechd-minimal = speechd;}).overrideAttrs (old: {
    # Remove when the upstream Qt wrapper passes this check on its own.
    preFixup = ''
      qtWrapperArgs+=(--prefix PYTHONPATH : "${speechd}/${pkgs.python314.sitePackages}")
    '' + old.preFixup;
    postInstallCheck = (old.postInstallCheck or "") + ''
      env -u PYTHONPATH "$out/bin/calibre-debug" -c 'from speechd.client import SSIPClient'
    '';
  })
