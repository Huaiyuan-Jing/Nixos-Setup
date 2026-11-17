# Horizon launcher: the official Linux release, wrapped in an FHS environment.
# Microsoft sign-in needs Horizon's Azure client ID, which upstream only
# compiles into release builds (docs/microsoft-account.md in the `horizon`
# input), so this installs the official artifact instead of building the
# launcher from source. The in-app updater stays disabled: update by bumping
# `version` and `hash` here.
{
  pkgs,
  inputs,
  config,
  ...
}: let
  version = "0.2.65";
  src = pkgs.fetchurl {
    url = "https://github.com/horizon-rust/horizon/releases/download/launcher%40${version}/horizon-launcher-linux-x86_64.tar.gz";
    hash = "sha256-+RWpjnSTnkRwde+x8bLwY1YK6Xu61iaUQmFqJvPF3No=";
  };

  unwrapped = pkgs.stdenvNoCC.mkDerivation {
    pname = "horizon-launcher-unwrapped";
    inherit version src;
    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    installPhase = ''
      runHook preInstall
      tar xzf "$src"
      install -Dm755 horizon-launcher "$out/bin/horizon-launcher"
      runHook postInstall
    '';
    meta = {
      description = "Launcher for Horizon, Minecraft: Java Edition rewritten in Rust";
      homepage = "https://playhorizon.dev";
      license = pkgs.lib.licenses.mit;
      platforms = ["x86_64-linux"];
      mainProgram = "horizon-launcher";
    };
  };

  desktopItem = pkgs.makeDesktopItem {
    name = "horizon-launcher";
    desktopName = "Horizon";
    genericName = "Game launcher";
    comment = "Install, prepare and play Horizon, Minecraft: Java Edition rewritten in Rust";
    exec = "horizon-launcher";
    icon = "horizon";
    categories = ["Game"];
    startupWMClass = "horizon-launcher";
  };

  launcher = pkgs.buildFHSEnv {
    pname = "horizon-launcher";
    inherit version;

    # Windowing, graphics, audio, keyring and desktop integration the release
    # binary expects from a generic Linux distribution.
    targetPkgs = pkgs: with pkgs; [
      vulkan-loader
      libglvnd
      wayland
      libxkbcommon
      libx11
      libxcb
      libxcursor
      libxext
      libxi
      libxrandr
      libxrender
      libxxf86vm
      udev
      alsa-lib
      fontconfig
      freetype
      dbus
      xdg-utils
      procps
      zlib
      libxtst
      gamemode

      # Building native mods (the launcher's Build button) compiles the game with Cargo in
      # this same sandbox: ring and hidapi compile C, alsa-sys and libudev-sys find their
      # libraries with pkg-config. The runtime library alone is not enough, the dev outputs
      # carry the headers and .pc files, and NixOS's compiler wrappers must find them on
      # the FHS paths below. Upstream's own buildFHSEnv lists the same set
      # (flake.nix, packages.horizon-launcher).
      gcc
      glibc.dev
      pkg-config
      udev.dev
      alsa-lib.dev
    ];

    runScript = "${unwrapped}/bin/horizon-launcher";
    profile = ''
      export HORIZON_LAUNCHER_NO_SELF_UPDATE=1
      # Horizon writes its own menu entry
      # (~/.local/share/applications/horizon-launcher.desktop) on startup, pointing at whatever
      # binary it runs from. Inside this FHS sandbox that is the unwrapped generic-glibc binary,
      # which NixOS cannot execute, and the user entry shadows the Home Manager one in launchers
      # (XDG_DATA_HOME wins), so clicking it did nothing. Its documented distributor hook
      # (launcher/src/desktop.rs) lets us pin the entry to the wrapper installed here instead.
      export HORIZON_LAUNCHER_DESKTOP_EXEC="${config.home.profileDirectory}/bin/horizon-launcher"
      # Inside the sandbox the dev outputs' .pc files are linked into /usr, which is not on
      # pkg-config's default search path here (upstream's wrapper exports the same two).
      export PKG_CONFIG_PATH="/usr/lib/pkgconfig:/usr/share/pkgconfig:''${PKG_CONFIG_PATH:-}"
    '';

    extraInstallCommands = ''
      install -Dm444 ${desktopItem}/share/applications/horizon-launcher.desktop -t $out/share/applications
      mkdir -p $out/share/icons/hicolor
      cp -r ${inputs.horizon.outPath}/packaging/icons/hicolor/. $out/share/icons/hicolor/
    '';

    passthru = {inherit unwrapped;};

    meta = {
      description = "Launcher for Horizon, Minecraft: Java Edition rewritten in Rust";
      homepage = "https://playhorizon.dev";
      license = pkgs.lib.licenses.mit;
      platforms = ["x86_64-linux"];
      mainProgram = "horizon-launcher";
    };
  };
in {
  home.packages = [launcher];
}
