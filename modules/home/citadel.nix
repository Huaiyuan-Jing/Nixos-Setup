{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # Upstream's release build: building from source needs Bun and a pinned
  # Rust toolchain. Bump version and hash together.
  citadel = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "citadel";
    version = "0.9.1";
    src = pkgs.fetchurl {
      url = "https://github.com/everydaythingssoftware/citadel/releases/download/v${finalAttrs.version}/Citadel_${finalAttrs.version}_amd64.deb";
      hash = "sha256-W+vODFdk44YtyLQrXpSjS365d6F3ak1hSDOVtwCOzJg=";
    };
    nativeBuildInputs = [pkgs.dpkg pkgs.autoPatchelfHook pkgs.wrapGAppsHook3];
    buildInputs = [
      pkgs.webkitgtk_4_1
      pkgs.gtk3
      pkgs.libsoup_3
      pkgs.glib-networking
      pkgs.openssl
      pkgs.sqlite
      pkgs.dbus
      pkgs.stdenv.cc.cc.lib
    ];
    dontConfigure = true;
    dontBuild = true;
    unpackPhase = ''
      runHook preUnpack
      dpkg-deb -x $src .
      runHook postUnpack
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r usr/. $out
      runHook postInstall
    '';
    # pdftoppm draws covers for added PDFs.
    preFixup = ''
      gappsWrapperArgs+=(--prefix PATH : ${lib.makeBinPath [pkgs.poppler-utils]})
    '';
    meta = {
      description = "Ebook library manager for Calibre libraries";
      homepage = "https://citadel.page";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux"];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "Citadel";
    };
  });

  # Syncthing carries metadata.db but no SQLite journals (ADR 0022).
  database = "${osConfig.services.syncthing.settings.folders.CalibreLib.path}/metadata.db";
  launcher = pkgs.writeShellScriptBin "Citadel" ''
    # Citadel leaves committed changes in metadata.db-wal, even after it
    # quits. Once the last instance exits, fold them back and restore the
    # rollback-journal format so the synced file is complete on its own.
    db=${lib.escapeShellArg database}
    exec 9>"''${XDG_RUNTIME_DIR:-/tmp}/citadel.lock"
    ${lib.getExe' pkgs.util-linux "flock"} --shared 9
    # Still seal when the session ends with Citadel open.
    trap : HUP INT TERM
    ${lib.getExe citadel} "$@" 9>&-
    status=$?
    if [ -f "$db" ] && ${lib.getExe' pkgs.util-linux "flock"} --exclusive --nonblock 9; then
      mode=$(${lib.getExe' pkgs.sqlite "sqlite3"} -init /dev/null "$db" ".timeout 5000" "PRAGMA journal_mode = DELETE;" 2>/dev/null)
      if [ "$mode" != delete ]; then
        echo "Citadel: could not seal $db; changes remain in its -wal file" >&2
        ${lib.getExe' pkgs.libnotify "notify-send"} --urgency=critical "Citadel library not sealed" \
          "Changes remain in metadata.db-wal, which is not synced. Start and quit Citadel again before using the library on another device."
      fi
    fi
    exit "$status"
  '';
in {
  home.packages = [
    (pkgs.symlinkJoin {
      name = "citadel-${citadel.version}";
      paths = [launcher citadel];
      meta.mainProgram = "Citadel";
    })
  ];
}
