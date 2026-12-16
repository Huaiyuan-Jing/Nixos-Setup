{pkgs, ...}: let
  # Piper supplies the local path as $1.
  pipe = selector: command:
    selector // {run = "piper -- timeout 20s ${command}";};
in {
  programs.yazi = {
    enable = true;
    package = pkgs.yazi.override {_7zz = pkgs._7zz-rar;};
    # ../zsh/zshrc.zsh supplies the upstream wrapper.
    enableZshIntegration = false;
    enableBashIntegration = false;
    enableFishIntegration = false;
    enableNushellIntegration = false;
    shellWrapperName = "y";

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
      starship = {
        package = pkgs.yaziPlugins.starship;
        setup = true;
      };
      inherit (pkgs.yaziPlugins) smart-filter smart-paste;
      # Yazi reserves `clipboard` for its built-in plugin.
      system-clipboard = pkgs.yaziPlugins.clipboard;
    };

    settings.plugin = {
      prepend_previewers = [
        # Keep download/error placeholders ahead of extension-based readers.
        {mime = "vfs/*"; run = "vfs";}
        {mime = "null/*"; run = "null";}
        (pipe {url = "*.{md,markdown,mdown,mkd,MD}";} ''glow --style "$t" --width "$w" -- "$1"'')
        # Restrict Pandoc readers to the file being previewed.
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
      append_previewers = [
        (pipe {url = "*";} ''sh -c 'file --brief -- "$1"; hexyl --length=4096 --border=none --terminal-width="$w" -- "$1"' sh "$1"'')
      ];
    };

    keymap.mgr.prepend_keymap = [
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
