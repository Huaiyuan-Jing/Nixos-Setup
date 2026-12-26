{
  appimageTools,
  fetchurl,
  lib,
}: let
  # GNOME's screen reader already owns the orca command.
  pname = "stably-orca";
  version = "1.4.323";
  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-linux.AppImage";
    hash = "sha256-KtA/sBN5IM0cGC16NwNYCee4sSwT/0K11nLy850/lWM=";
  };
  contents = appimageTools.extract {inherit pname version src;};
in
  appimageTools.wrapType2 {
    inherit pname version src;
    extraInstallCommands = ''
      install -Dm644 ${contents}/orca-ide.desktop "$out/share/applications/orca-ide.desktop"
      substituteInPlace "$out/share/applications/orca-ide.desktop" \
        --replace-fail 'Exec=AppRun' "Exec=$out/bin/${pname}"
      cp -r ${contents}/usr/share/icons "$out/share/"
    '';
    meta = {
      homepage = "https://github.com/stablyai/orca";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux"];
      mainProgram = pname;
    };
  }
