{
  writeShellApplication,
  writeText,
  noctalia,
  niri,
  coreutils,
  diffutils,
  palette,
}: let
  border = colors: writeText "ember-border.kdl" ''
    layout {
        border {
            active-color "${colors.terminal.cursor}"
            inactive-color "${colors.outline_variant}"
        }
    }
  '';
in
  writeShellApplication {
    name = "ember-theme";
    runtimeInputs = [noctalia coreutils diffutils];
    text = ''
      case "''${1:-status}" in
        auto|light|dark)
          # GUI overrides take precedence over Home Manager defaults.
          noctalia msg config-set theme.shell_mode '"follow"'
          noctalia msg theme-mode-set "$1"
          ;;
        toggle)
          if [[ $(noctalia msg theme-mode-get) == dark ]]; then
            exec "$0" light
          else
            exec "$0" dark
          fi
          ;;
        status)
          noctalia msg config-get theme.mode
          exec noctalia msg theme-mode-get
          ;;
        sync) ;;
        *) echo 'usage: ember-theme [auto|light|dark|toggle|status]' >&2; exit 2 ;;
      esac

      # Niri has no native scheme switch. Only write the generated include,
      # never the live repository config or the per-host layout.
      mode=$(noctalia msg theme-mode-get)
      case "$mode" in
        light) src=${border palette.light} ;;
        dark) src=${border palette.dark} ;;
        *) exit 1 ;;
      esac
      dir="$HOME/.local/state/claude-ember"
      mkdir -p "$dir"
      if ! cmp -s "$src" "$dir/border.kdl"; then
        tmp=$(mktemp "$dir/.border.XXXXXX")
        cp "$src" "$tmp"
        mv -f "$tmp" "$dir/border.kdl"
        if [[ -n ''${NIRI_SOCKET:-} ]]; then
          ${niri}/bin/niri msg action load-config-file
        fi
      fi

      # Documents syncs separately; keep the current wallpaper until the
      # matching Paper Snow image is available on this host.
      wallpaper="$HOME/Documents/Wallpaper/Ink-Clay-04-Paper-Snow-''${mode^}.jpg"
      if [[ -r "$wallpaper" && $(noctalia msg wallpaper-get) != "$wallpaper" ]]; then
        noctalia msg wallpaper-set "$wallpaper"
      fi
    '';
  }
