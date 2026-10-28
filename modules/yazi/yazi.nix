{pkgs, ...}: let
  media = "sftp://truenas//mnt/Data/jellyfin_media_lib";
  # Piper supplies the downloaded local path as $1, not the remote VFS URL.
  # https://github.com/yazi-rs/plugins/tree/main/piper.yazi
  pipe = selector: command:
    selector // {run = "piper -- timeout 20s ${command}";};
in {
  programs.yazi = {
    enable = true;
    package = pkgs.yazi.override {_7zz = pkgs._7zz-rar;};
    # The exact current upstream wrapper lives in ../zsh/zshrc.zsh.
    enableZshIntegration = false;
    enableBashIntegration = false;
    enableFishIntegration = false;
    enableNushellIntegration = false;
    shellWrapperName = "y";

    # nixpkgs already wraps file, 7zz, ffmpeg, jq, poppler, fd, rg, fzf,
    # zoxide, ImageMagick, chafa and resvg. Keep that native preview coverage.
    extraPackages = with pkgs; [
      coreutils
      glow
      pandoc
      catdoc
      python3Packages.xlsx2csv
      exiftool
      mediainfo
      djvulibre
      miller
      sqlite
      parquet-tools
      hexyl
      wl-clipboard
      xdg-utils
      starship
    ];
    plugins = {
      piper = pkgs.yaziPlugins.piper;
      # Renders the Starship prompt in Yazi's header. setup = true makes Home
      # Manager emit require("starship"):setup() into init.lua.
      starship = {
        package = pkgs.yaziPlugins.starship;
        setup = true;
      };
      # Keep the native `f` filter; `F` opts into continuous filtering.
      "smart-filter" = pkgs.yaziPlugins.smart-filter;
      # Paste into the hovered directory, or into the CWD when a file is hovered.
      "smart-paste" = pkgs.yaziPlugins.smart-paste;
      # File-level system clipboard; wl-clipboard is already in extraPackages.
      # Yazi 26.9.1 reserves the plugin name `clipboard` for its built-in one,
      # so the custom plugin must use a different name.
      system-clipboard = pkgs.yaziPlugins.clipboard;
    };

    settings.plugin = {
      prepend_previewers = [
        # Keep download/error placeholders ahead of extension-based readers.
        {mime = "vfs/*"; run = "vfs";}
        {mime = "null/*"; run = "null";}
        (pipe {url = "*.{md,markdown,mdown,mkd,MD}";} ''glow --style "$t" --width "$w" -- "$1"'')
        # Text extraction only: no Office macros, notebook execution or browser.
        # --sandbox restricts Pandoc readers to the explicitly supplied file.
        # https://pandoc.org/MANUAL.html#option--sandbox
        (pipe {url = "*.{docx,odt,rtf,epub,fb2,ipynb,html,htm,xhtml,rst,org,tex,DOCX,ODT,RTF,EPUB,HTML}";}
          ''pandoc --sandbox --quiet --to=plain --wrap=auto --columns="$w" -- "$1"'')
        (pipe {url = "*.{doc,DOC}";} ''catdoc -w "$1"'')
        (pipe {url = "*.{xls,XLS}";} ''xls2csv "$1"'')
        (pipe {url = "*.{ppt,PPT}";} ''catppt "$1"'')
        (pipe {url = "*.{xlsx,XLSX}";} ''xlsx2csv "$1"'')
        (pipe {url = "*.{csv,CSV}";} ''mlr --icsv --opprint head -n 100 "$1"'')
        (pipe {url = "*.{tsv,TSV}";} ''mlr --itsv --opprint head -n 100 "$1"'')
        (pipe {url = "*.{parquet,PARQUET}";} ''parquet-tools inspect "$1"'')
        (pipe {mime = "application/{vnd.sqlite3,x-sqlite3,sqlite3}";}
          ''sqlite3 -readonly -init /dev/null "$1" '.schema --indent' '')
        (pipe {url = "*.{djvu,djv,DJVU}";} ''djvutxt "$1"'')
        (pipe {mime = "audio/*";} ''mediainfo -- "$1"'')
        # Metadata for formats without a reliable text reader in this pin.
        (pipe {url = "*.{pptx,ods,odp,mobi,azw,azw3,PPTX,ODS,ODP}";} ''exiftool -- "$1"'')
      ];
      # The documented append hook replaces only the native file fallback.
      append_previewers = [
        (pipe {url = "*";} ''sh -c 'file --brief -- "$1"; hexyl --length=4096 --border=none --terminal-width="$w" -- "$1"' sh "$1"'')
      ];
    };

    # https://yazi-rs.github.io/docs/configuration/vfs/
    # Auth uses the per-host SSH_AUTH_SOCK; never put secrets in the Nix store.
    # Native SFTP in 26.9.1 accepts all server keys (user-approved limitation).
    vfs.sftp.truenas = {
      host = "truenas-scale.tailf23c91.ts.net";
      user = "truenas_admin";
      port = 22;
    };

    keymap.mgr.prepend_keymap = [
      {
        on = ["g" "s"];
        run = "cd ${media}";
        desc = "TrueNAS media library";
      }
      {
        on = ["t" "s"];
        run = "tab_create ${media}";
        desc = "TrueNAS media library in a new tab";
      }
      # Native `f` remains the plain filter; `F` adds continuous filtering,
      # automatic entry into a unique directory and open-on-submit.
      {
        on = "F";
        run = "plugin smart-filter";
        desc = "Smart filter";
      }
      {
        on = "p";
        run = "plugin smart-paste";
        desc = "Paste into hovered directory or CWD";
      }
      # Yank/cut as before, then mirror the file list into the system clipboard.
      {
        on = "y";
        run = ["yank" "plugin system-clipboard -- --action=copy"];
        desc = "Yank files and copy to system clipboard";
      }
      {
        on = "x";
        run = ["yank --cut" "plugin system-clipboard -- --action=copy"];
        desc = "Cut files and copy to system clipboard";
      }
      {
        on = "<C-p>";
        run = "plugin system-clipboard -- --action=paste";
        desc = "Paste files from system clipboard";
      }
    ];
  };
}
