{
  inputs,
  lib,
  pkgs,
  ...
}: {
  options.helium.mimeTypes = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [
      "x-scheme-handler/http"
      "x-scheme-handler/https"
      "text/html"
      "application/xhtml+xml"
      "application/pdf"
    ];
    description = ''
      MIME types that resolve to Helium (helium.desktop) in mimeapps.list.
      Consumed by modules/home/common.nix, which owns the single mimeapps.list
      writer. Helium's desktop entry does not advertise application/pdf, so
      common.nix also lists it under Added Associations.
    '';
  };

  config = {
    home.packages = [inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default];

    home.sessionVariables.BROWSER = "helium";
  };
}
