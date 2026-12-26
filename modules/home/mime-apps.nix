{lib, ...}: let
  # Override Prism Launcher's claim on application/zip for modpack imports.
  archiveManager = "org.gnome.FileRoller.desktop";
  archiveMimeTypes = map (type: "application/${type}") [
    "zip" "x-zip" "x-zip-compressed" "x-7z-compressed" "x-7z-compressed-tar"
    "vnd.rar" "x-rar" "x-rar-compressed" "x-tar" "x-gtar" "x-tarz" "x-compressed-tar"
    "gzip" "x-gzip" "bzip2" "x-bzip" "x-bzip2" "x-bzip-compressed-tar" "x-bzip2-compressed-tar"
    "x-bzip1" "x-bzip1-compressed-tar" "x-bzip3" "x-bzip3-compressed-tar" "x-bzip-brotli-tar"
    "x-brotli" "x-xz" "x-xz-compressed-tar" "zstd" "x-zstd-compressed-tar"
    "x-lz4" "x-lz4-compressed-tar" "x-lzip" "x-lzip-compressed-tar"
    "x-lzma" "x-lzma-compressed-tar" "x-lrzip" "x-lrzip-compressed-tar"
    "x-lzop" "x-compress" "x-cpio" "x-archive" "x-ar" "x-cabinet" "vnd.ms-cab-compressed"
    "x-lha" "x-lhz" "x-zoo" "x-ace" "x-alz" "x-arj" "x-rzip" "x-rzip-compressed-tar"
    "x-tzo" "x-stuffit" "x-xar"
  ];
  browser = "helium.desktop";
  browserMimeTypes = [
    "x-scheme-handler/http" "x-scheme-handler/https"
    "text/html" "application/xhtml+xml" "application/pdf"
  ];
  textMimeTypes = import ../nixvim/mime-types.nix;
  # Citadel hands books to the default reader.
  ebookReader = "com.github.johnfactotum.Foliate.desktop";
  ebookMimeTypes = [
    "application/epub+zip"
    "application/x-mobipocket-ebook"
    "application/vnd.amazon.mobi8-ebook"
  ];
  # Preserve handlers inherited from text/XML before their parents moved to Nvim.
  preservedFallbackHandlers = {
    "application/xspf+xml" = browser;
  };
in {
  xdg.configFile."mimeapps.list".text = ''
    [Default Applications]
    inode/directory=thunar.desktop
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=${archiveManager}") archiveMimeTypes}
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=${browser}") browserMimeTypes}
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=nvim.desktop") textMimeTypes}
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=${ebookReader}") ebookMimeTypes}
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (mime: handler: "${mime}=${handler}") preservedFallbackHandlers)}

    [Added Associations]
    application/pdf=${browser};
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (mime: handler: "${mime}=${handler};") preservedFallbackHandlers)}
  '';
  xdg.configFile."mimeapps.list".force = true;
}
