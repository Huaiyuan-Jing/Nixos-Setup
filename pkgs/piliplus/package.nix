{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  copyDesktopItems,
  makeDesktopItem,
  patchelf,
  alsa-lib,
  atk,
  cairo,
  fontconfig,
  gcc-unwrapped,
  gdk-pixbuf,
  glib,
  gtk3,
  harfbuzz,
  libayatana-appindicator,
  ayatana-ido,
  libayatana-indicator,
  libdbusmenu,
  libepoxy,
  libsoup_3,
  mpv-unwrapped,
  openjdk,
  pango,
  webkitgtk_4_1,
  zlib,
}: let
  version = "2.1.3";
  build = "5314";
  logo = fetchurl {
    url = "https://raw.githubusercontent.com/bggRGjQaUbCoE/PiliPlus/${version}/assets/images/logo/logo.png";
    hash = "sha256-mliWGkPERzaA8Lyhbx8lg+02HfZgbRyDempBJEgK8QA=";
  };
  runtimeLibs = [
    alsa-lib
    atk
    cairo
    fontconfig
    gcc-unwrapped
    gdk-pixbuf
    glib
    gtk3
    harfbuzz
    libayatana-appindicator
    ayatana-ido
    libayatana-indicator
    libdbusmenu
    libepoxy
    libsoup_3
    mpv-unwrapped
    pango
    webkitgtk_4_1
    zlib
  ];
in
  stdenv.mkDerivation {
    pname = "piliplus";
    inherit version;

    src = fetchurl {
      url = "https://github.com/bggRGjQaUbCoE/PiliPlus/releases/download/${version}/PiliPlus_linux_${version}+${build}_amd64.tar.gz";
      hash = "sha256-glqEh/TJX/9uWMALBENoKNlq1x83Jz/sfyMER50V31Q=";
    };

    sourceRoot = ".";

    nativeBuildInputs = [makeWrapper copyDesktopItems patchelf];

    installPhase = ''
      runHook preInstall
      mkdir -p $out/share/piliplus $out/bin $out/share/icons/hicolor/512x512/apps
      cp -r piliplus lib data $out/share/piliplus/
      chmod +x $out/share/piliplus/piliplus
      patchelf --set-interpreter "$(cat "$NIX_CC/nix-support/dynamic-linker")" $out/share/piliplus/piliplus
      install -Dm644 ${logo} $out/share/icons/hicolor/512x512/apps/piliplus.png
      makeWrapper $out/share/piliplus/piliplus $out/bin/piliplus \
        --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}:${openjdk}/lib/openjdk/lib/server"
      runHook postInstall
    '';

    desktopItems = [
      (makeDesktopItem {
        name = "piliplus";
        exec = "piliplus";
        icon = "piliplus";
        desktopName = "PiliPlus";
        comment = "Third-party Bilibili client developed in Flutter";
        categories = ["Video" "AudioVideo"];
      })
    ];

    meta = {
      description = "Third-party Bilibili client developed in Flutter";
      homepage = "https://github.com/bggRGjQaUbCoE/PiliPlus";
      changelog = "https://github.com/bggRGjQaUbCoE/PiliPlus/releases/tag/2.1.3";
      license = lib.licenses.gpl3Plus;
      platforms = ["x86_64-linux"];
      mainProgram = "piliplus";
    };
  }
