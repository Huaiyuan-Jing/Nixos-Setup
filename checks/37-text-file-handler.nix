# Pin the shared desktop policy at its boundaries: evaluated associations,
# real GIO resolution with competing handlers, and literal desktop-launch argv.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  representativeMimes = [
    "text/plain"
    "text/markdown"
    "text/x-markdown"
    "text/x-nix"
    "text/x-python"
    "text/x-python3"
    "text/x-shellscript"
    "application/x-shellscript"
    "text/x-csrc"
    "text/x-chdr"
    "text/x-c++src"
    "text/x-c++hdr"
    "text/rust"
    "text/x-rust"
    "text/javascript"
    "application/javascript"
    "application/typescript"
    "text/typescript"
    "text/x-lua"
    "text/vnd.typst"
    "application/json"
    "application/json5"
    "application/yaml"
    "text/yaml"
    "application/x-yaml"
    "application/toml"
    "text/x-toml"
    "application/xml"
    "text/xml"
    "text/csv"
    "text/tab-separated-values"
    "text/x-log"
    "text/x-patch"
  ];
  browserMimes = [
    "text/html"
    "application/xhtml+xml"
    "application/pdf"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
  ];
  # Browser/archive policy baseline, independent of the final configuration.
  # Do not add the new text defaults or preservation entries to this baseline.
  legacyArchiveMimes = [
    "application/zip"
    "application/x-zip"
    "application/x-zip-compressed"
    "application/x-7z-compressed"
    "application/x-7z-compressed-tar"
    "application/vnd.rar"
    "application/x-rar"
    "application/x-rar-compressed"
    "application/x-tar"
    "application/x-gtar"
    "application/x-tarz"
    "application/x-compressed-tar"
    "application/gzip"
    "application/x-gzip"
    "application/bzip2"
    "application/x-bzip"
    "application/x-bzip2"
    "application/x-bzip-compressed-tar"
    "application/x-bzip2-compressed-tar"
    "application/x-bzip1"
    "application/x-bzip1-compressed-tar"
    "application/x-bzip3"
    "application/x-bzip3-compressed-tar"
    "application/x-bzip-brotli-tar"
    "application/x-brotli"
    "application/x-xz"
    "application/x-xz-compressed-tar"
    "application/zstd"
    "application/x-zstd-compressed-tar"
    "application/x-lz4"
    "application/x-lz4-compressed-tar"
    "application/x-lzip"
    "application/x-lzip-compressed-tar"
    "application/x-lzma"
    "application/x-lzma-compressed-tar"
    "application/x-lrzip"
    "application/x-lrzip-compressed-tar"
    "application/x-lzop"
    "application/x-compress"
    "application/x-cpio"
    "application/x-archive"
    "application/x-ar"
    "application/x-cabinet"
    "application/vnd.ms-cab-compressed"
    "application/x-lha"
    "application/x-lhz"
    "application/x-zoo"
    "application/x-ace"
    "application/x-alz"
    "application/x-arj"
    "application/x-rzip"
    "application/x-rzip-compressed-tar"
    "application/x-tzo"
    "application/x-stuffit"
    "application/x-xar"
  ];
  legacyMimeApps = pkgs.writeText "legacy-text-handler-mimeapps.list" ''
    [Default Applications]
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=org.gnome.FileRoller.desktop") legacyArchiveMimes}
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=librewolf.desktop") browserMimes}

    [Added Associations]
    application/pdf=librewolf.desktop;
  '';
  # Independently measured old effective fallbacks, not new handler choices.
  legacyFallbackHandlers = {
    "text/richtext" = "calibre-ebook-viewer.desktop";
    "text/enriched" = "calibre-ebook-viewer.desktop";
    "application/vnd.apple.mpegurl" = "calibre-ebook-viewer.desktop";
    "application/xspf+xml" = "librewolf.desktop";
  };
  # Include text/XML descendants, not just obvious binary formats: inheritance
  # must not redirect the installed document/image/media handlers to Neovim.
  protectedMimes = browserMimes ++ [
    "image/svg+xml"
    "image/svg+xml-compressed"
    "image/png"
    "image/jpeg"
    "application/x-fictionbook+xml"
    "text/fb2+xml"
    "application/epub+zip"
    "application/rtf"
    "text/rtf"
    "text/richtext"
    "text/enriched"
    "application/msword"
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    "application/vnd.oasis.opendocument.text"
    "application/vnd.oasis.opendocument.text-flat-xml"
    "application/vnd.oasis.opendocument.spreadsheet-flat-xml"
    "application/vnd.oasis.opendocument.presentation-flat-xml"
    "application/vnd.oasis.opendocument.graphics-flat-xml"
    "application/zip"
    "application/x-tar"
    "application/gzip"
    "audio/mpeg"
    "video/mp4"
    "audio/x-mpegurl"
    "application/vnd.apple.mpegurl"
    "application/xspf+xml"
    "application/octet-stream"
  ];
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    mimeApps = hm.xdg.configFile."mimeapps.list";
    entries = lib.splitString "\n" mimeApps.text;
    desktop = hm.xdg.desktopEntries.nvim or {};
    mimes = desktop.mimeType or [];
    assignedMimes = map (line: builtins.head (lib.splitString "=" line))
      (builtins.filter (line: lib.hasSuffix "=nvim.desktop" line) entries);
    forbidden = mime:
      lib.elem mime protectedMimes
      || lib.any (prefix: lib.hasPrefix prefix mime) [
        "image/"
        "audio/"
        "video/"
        "x-scheme-handler/"
        "application/vnd.oasis.opendocument."
        "application/vnd.openxmlformats-officedocument."
        "application/vnd.ms-"
      ]
      || lib.hasInfix "*" mime;
  in
    lib.all (mime:
      lib.assertMsg (lib.elem "${mime}=nvim.desktop" entries)
      "${name}: ${mime} must explicitly open in the shared Ghostty/Nixvim desktop handler")
    representativeMimes
    && lib.assertMsg (mimeApps.force && lib.elem "[Default Applications]" entries)
    "${name}: text defaults must retain the managed mimeapps.list text interface"
    && lib.assertMsg (lib.sort builtins.lessThan assignedMimes == lib.sort builtins.lessThan mimes)
    "${name}: Neovim desktop MIME support and explicit defaults must match without duplicates"
    && lib.assertMsg (lib.length mimes == lib.length (lib.unique mimes) && lib.all (mime: !(forbidden mime)) mimes)
    "${name}: Neovim must not claim wildcard, document, image, archive, media or binary types"
    && lib.all (mime:
      lib.assertMsg (lib.elem "${mime}=librewolf.desktop" entries)
      "${name}: ${mime} must retain its LibreWolf default")
    browserMimes
    && lib.all (mime: let
      handler = legacyFallbackHandlers.${mime};
    in
      lib.assertMsg (lib.elem "${mime}=${handler}" entries && lib.elem "${mime}=${handler};" entries)
      "${name}: ${mime} must preserve ${handler} in defaults and added associations")
    (builtins.attrNames legacyFallbackHandlers)
    && lib.assertMsg ((desktop.terminal or true) == false)
    "${name}: the Neovim entry must launch Ghostty explicitly, not discover a terminal"
    && lib.assertMsg ((desktop.exec or "") == "${lib.getExe hm.programs.ghostty.package} -e ${lib.getExe hm.programs.nixvim.build.package} -- %F")
    "${name}: the desktop entry must pass multiple literal filenames after -- to the configured editor"
    && lib.assertMsg ((desktop.settings.TryExec or "") == lib.getExe hm.programs.ghostty.package)
    "${name}: the desktop entry must check the configured Ghostty executable";
  probeHost = host: let
    hm = host.config.home-manager.users.hyjing;
    name = host.config.networking.hostName;
    desktopPackage = lib.findFirst (p: p.name == "nvim.desktop")
      (throw "${name}: generated Home Manager nvim.desktop package is missing")
      hm.home.packages;
    calibre = lib.findFirst (p: lib.getName p == "calibre") null hm.home.packages;
    librewolf = lib.findFirst (p: lib.getName p == "librewolf") null hm.home.packages;
    libreoffice = lib.findFirst (p: lib.getName p == "libreoffice") null hm.home.packages;
    fixture = pkgs.writeText "text-handler-${name}.json" (builtins.toJSON {
      inherit name browserMimes protectedMimes representativeMimes legacyMimeApps legacyFallbackHandlers;
      mimeApps = hm.xdg.configFile."mimeapps.list".source;
      desktopFile = "${desktopPackage}/share/applications/nvim.desktop";
      mimes = hm.xdg.desktopEntries.nvim.mimeType;
      ghostty = lib.getExe hm.programs.ghostty.package;
      nvim = lib.getExe hm.programs.nixvim.build.package;
      calibre = "${calibre}/share/applications/calibre-ebook-viewer.desktop";
      librewolf = "${librewolf}/share/applications/librewolf.desktop";
      fileRoller = "${host.pkgs.file-roller}/share/applications/org.gnome.FileRoller.desktop";
      officeEntries = map (app: "${libreoffice}/share/applications/${app}.desktop") ["writer" "calc" "impress" "draw"];
      path = lib.makeBinPath [calibre librewolf libreoffice host.pkgs.file-roller];
    });
  in
    assert assertHost host name; ''
    ${pkgs.python3}/bin/python3 - ${fixture} <<'PY'
    import configparser
    import json
    import os
    from pathlib import Path
    import shutil
    import socket
    import subprocess
    import sys

    fixture = json.loads(Path(sys.argv[1]).read_text())
    home = Path(os.environ["TMPDIR"]) / ("text-handler-" + fixture["name"])
    config = home / ".config"
    data = home / ".local/share"
    apps = data / "applications"
    for directory in (config, apps, home / ".cache", home / "etc/xdg"):
        directory.mkdir(parents=True)
    os.environ.update({
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(config),
        "XDG_DATA_HOME": str(data),
        "XDG_CACHE_HOME": str(home / ".cache"),
        "XDG_CONFIG_DIRS": str(home / "etc/xdg"),
        "XDG_DATA_DIRS": "${pkgs.shared-mime-info}/share",
        "XDG_CURRENT_DESKTOP": "",
        "LC_ALL": "C.UTF-8",
        "PATH": fixture["path"] + ":" + os.environ["PATH"],
    })
    legacy = configparser.ConfigParser(interpolation=None)
    legacy.read(fixture["legacyMimeApps"])
    assert set(legacy.sections()) == {"Default Applications", "Added Associations"}
    assert dict(legacy["Added Associations"]) == {"application/pdf": "librewolf.desktop;"}
    assert all(mime not in legacy["Default Applications"] for mime in fixture["legacyFallbackHandlers"])
    assert all(handler != "nvim.desktop" for handler in legacy["Default Applications"].values())
    shutil.copyfile(fixture["legacyMimeApps"], config / "mimeapps.list")
    for key in ("calibre", "librewolf", "fileRoller"):
        source = Path(fixture[key])
        shutil.copyfile(source, apps / source.name)
    for entry in fixture["officeEntries"]:
        source = Path(entry)
        shutil.copyfile(source, apps / source.name)

    # A headless stand-in for dedicated image/media viewers.
    # It advertises specific types but sets NO defaults, so XML/text inheritance
    # can still reveal a Neovim hijack. Calibre/browser/Office/archive entries
    # are real, including Writer's canonical FictionBook MIME (Calibre's older
    # text/fb2+xml spelling is not an alias in shared-mime-info). Do not invent
    # handlers for richtext/enriched or the unhandled playlist types: those
    # must expose any unwanted fallback through the new text/XML defaults.
    viewer_types = [mime for mime in fixture["protectedMimes"] if mime not in
                    fixture["browserMimes"] + ["application/octet-stream",
                    "application/epub+zip", "application/x-fictionbook+xml",
                    "text/fb2+xml", "application/zip", "application/x-tar", "application/gzip",
                    "text/richtext", "text/enriched", "application/vnd.apple.mpegurl",
                    "application/xspf+xml"]]
    (apps / "protected-viewer.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Protected format viewer\n"
        "Exec=${pkgs.coreutils}/bin/true %F\nMimeType=" + ";".join(viewer_types) + ";\n")

    def update_database():
        subprocess.run(["${pkgs.desktop-file-utils}/bin/update-desktop-database", str(apps)], check=True)

    def default_for(mime):
        result = subprocess.run(["${pkgs.glib}/bin/gio", "mime", mime],
                                check=True, text=True, capture_output=True)
        line = result.stdout.splitlines()[0]
        return line.rsplit(": ", 1)[1] if line.startswith("Default application for ") else None

    update_database()
    protected_before = {mime: default_for(mime) for mime in fixture["protectedMimes"]}
    for mime, expected in fixture["legacyFallbackHandlers"].items():
        assert protected_before[mime] == expected, ("old fallback", fixture["name"], mime, protected_before[mime], expected)
    # Switch BOTH artifacts only after measuring the genuinely old policy.
    shutil.copyfile(fixture["mimeApps"], config / "mimeapps.list")
    desktop = apps / "nvim.desktop"
    shutil.copyfile(fixture["desktopFile"], desktop)
    subprocess.run(["${pkgs.desktop-file-utils}/bin/desktop-file-validate", str(desktop)], check=True)
    update_database()
    for executable in (fixture["ghostty"], fixture["nvim"]):
        assert Path(executable).is_absolute() and os.access(executable, os.X_OK), executable
    for mime in set(fixture["mimes"] + fixture["representativeMimes"]):
        actual = default_for(mime)
        assert actual == "nvim.desktop", (fixture["name"], mime, actual)
    protected_changes = []
    for mime, before in protected_before.items():
        actual = default_for(mime)
        if actual != before or actual == "nvim.desktop":
            protected_changes.append((mime, before, actual))
            print("FAIL: protected MIME changed:", fixture["name"], mime, before, "->", actual, flush=True)
    assert not protected_changes, (fixture["name"], protected_changes)
    final = configparser.ConfigParser(interpolation=None)
    final.read(config / "mimeapps.list")
    for mime, expected in fixture["legacyFallbackHandlers"].items():
        assert final["Default Applications"][mime].rstrip(";") == expected, mime
        assert final["Added Associations"][mime] == expected + ";", mime
        assert default_for(mime) == expected, ("preserved fallback", mime)
    for mime in fixture["browserMimes"]:
        assert default_for(mime) == "librewolf.desktop", mime
    assert default_for("application/epub+zip") == "calibre-ebook-viewer.desktop"
    assert default_for("application/x-fictionbook+xml") == "writer.desktop"
    assert default_for("application/zip") == "org.gnome.FileRoller.desktop"

    # Replace only Ghostty in the real generated desktop file. GIO still parses
    # its Exec and expands %F; the terminal double only captures the resulting
    # argv via a bounded Unix socket instead of starting a graphical window.
    capture = home / "capture-terminal"
    capture.write_text("#!${pkgs.python3}/bin/python3\n"
        "import json, os, socket, sys\n"
        "with socket.socket(socket.AF_UNIX) as connection:\n"
        "    connection.connect(os.environ['TEXT_HANDLER_SOCKET'])\n"
        "    connection.sendall(json.dumps(sys.argv[1:]).encode())\n")
    capture.chmod(0o755)
    entry = desktop.read_text()
    exec_prefix = "Exec=" + fixture["ghostty"] + " "
    assert entry.count(exec_prefix) == 1, entry
    desktop.write_text(entry.replace(exec_prefix, "Exec=" + str(capture) + " ", 1))
    filenames = ["plain.txt", "two words.md", "你好 λ.nix",
                 "quotes'\";$()`&|<>*?[]{}!\\%.txt", "-uNONE", "--cmd=quit"]
    files = home / "files"
    files.mkdir()
    for filename in filenames:
        (files / filename).touch()
    paths = [str(files / filename) for filename in filenames]
    socket_path = str(home / "capture.sock")
    os.environ["TEXT_HANDLER_SOCKET"] = socket_path
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(socket_path)
        listener.listen(1)
        listener.settimeout(10)
        subprocess.run(["${pkgs.glib}/bin/gio", "launch", str(desktop), *paths], check=True, timeout=10)
        connection, _ = listener.accept()
        with connection:
            connection.settimeout(10)
            with connection.makefile("r") as captured:
                actual = json.load(captured)
    assert actual == ["-e", fixture["nvim"], "--", *paths], actual
    print(f"ok: {fixture['name']}: {len(fixture['mimes'])} text MIME defaults, "
          f"{len(protected_before)} protected types, literal {len(paths)}-file desktop launch", flush=True)
    PY
  '';
in
  (c.mkHostCheck "37-text-file-handler" assertHost (lib.attrValues hosts)).overrideAttrs (_: {
    buildCommand = ''
      ${lib.concatMapStringsSep "\n" probeHost (lib.attrValues hosts)}
      touch "$out"
    '';
  })
