{
  pkgs,
  ...
}: let
  # Calibre uses python314Packages, so build speechd against the same
  # interpreter before exposing its module to Calibre at runtime.
  speechd = pkgs.speechd-minimal.override {
    python3Packages = pkgs.python314Packages;
  };
  calibre =
    (pkgs.calibre.override {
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
