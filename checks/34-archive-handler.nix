# checks/34-archive-handler.nix
# Prism Launcher advertises application/zip for modpack import, which used to
# make every .zip open in the Minecraft launcher. Pin the explicit File Roller
# defaults and prove the association through gio, not just by reading text.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  archiveMimes = [
    "application/zip"
    "application/x-zip"
    "application/x-zip-compressed"
    "application/x-7z-compressed"
    "application/vnd.rar"
    "application/x-rar"
    "application/x-rar-compressed"
    "application/x-tar"
    "application/gzip"
    "application/x-compressed-tar"
    "application/x-bzip2"
    "application/x-bzip2-compressed-tar"
    "application/x-xz"
    "application/x-xz-compressed-tar"
    "application/zstd"
    "application/x-zstd-compressed-tar"
    "application/x-lz4"
    "application/x-lzip"
    "application/x-lzma"
    "application/x-cpio"
    "application/x-compress"
    "application/vnd.ms-cab-compressed"
    "application/x-ar"
  ];
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    mimeApps = hm.xdg.configFile."mimeapps.list";
    entries = lib.splitString "\n" mimeApps.text;
  in
    lib.assertMsg (lib.any (p: lib.getName p == "file-roller") hm.home.packages)
    "${name}: File Roller must be installed to handle archive MIME types"
    && lib.assertMsg (mimeApps.force && lib.elem "[Default Applications]" entries)
    "${name}: default application associations must be managed declaratively"
    && lib.all (mime:
      lib.assertMsg (lib.elem "${mime}=org.gnome.FileRoller.desktop" entries)
      "${name}: ${mime} must open in File Roller")
    archiveMimes
    && lib.assertMsg (!(lib.hasInfix "application/zip=org.prismlauncher" mimeApps.text))
    "${name}: Prism Launcher must not stay the default zip handler";
  probeHost = host: let
    hm = host.config.home-manager.users.hyjing;
    mimeApps = hm.xdg.configFile."mimeapps.list".source;
    name = host.config.networking.hostName;
    inherit (host.pkgs) coreutils desktop-file-utils glib shared-mime-info;
    file-roller = host.pkgs.file-roller;
    prismlauncher = host.pkgs.prismlauncher;
  in ''
    echo "Probing archive MIME defaults for ${name}"
    home="$TMPDIR/probe-${name}"
    export HOME="$home"
    export XDG_CONFIG_HOME="$home/.config"
    export XDG_DATA_HOME="$home/.local/share"
    export XDG_CACHE_HOME="$home/.cache"
    export XDG_CONFIG_DIRS="$home/etc/xdg"
    ${coreutils}/bin/mkdir -p \
      "$XDG_CONFIG_HOME" \
      "$XDG_DATA_HOME/applications" \
      "$XDG_CACHE_HOME" \
      "$XDG_CONFIG_DIRS"
    ${coreutils}/bin/install -m0644 ${mimeApps} "$XDG_CONFIG_HOME/mimeapps.list"
    ${coreutils}/bin/install -m0644 \
      ${file-roller}/share/applications/org.gnome.FileRoller.desktop \
      "$XDG_DATA_HOME/applications/"
    ${coreutils}/bin/install -m0644 \
      ${prismlauncher}/share/applications/org.prismlauncher.PrismLauncher.desktop \
      "$XDG_DATA_HOME/applications/"
    ${desktop-file-utils}/bin/update-desktop-database "$XDG_DATA_HOME/applications"
    export XDG_DATA_DIRS="$XDG_DATA_HOME:${shared-mime-info}/share"
    export PATH="${lib.getBin file-roller}/bin:${lib.getBin prismlauncher}/bin:$PATH"
    for mime in ${lib.concatStringsSep " " archiveMimes}; do
      line="$(${glib}/bin/gio mime "$mime" | ${coreutils}/bin/head -n 1)"
      case "$line" in
        *org.gnome.FileRoller.desktop*)
          ${coreutils}/bin/printf 'ok: %s\n' "$mime"
          ;;
        *)
          ${coreutils}/bin/printf 'FAIL: %s -> %s\n' "$mime" "$line" >&2
          exit 1
          ;;
      esac
    done
  '';
in
  (c.mkHostCheck "34-archive-handler" assertHost (lib.attrValues hosts)).overrideAttrs (_: {
    buildCommand = ''
      ${lib.concatMapStringsSep "\n" probeHost (lib.attrValues hosts)}
      touch "$out"
    '';
  })
