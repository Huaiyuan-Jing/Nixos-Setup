{
  inputs,
  pkgs,
  ...
}: let
  officialNoctalia = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  imports = [
    ../gpg/gpg.nix
    ../niri/niri.nix
    ../fish/fish.nix
    ../fastfetch/fastfetch.nix
    ../kitty/kitty.nix
    inputs.noctalia.homeModules.default
  ];
  home.stateVersion = "24.11";

  home.packages = with pkgs; [
    nixd
    alejandra
    wl-clipboard
    btop-rocm
    p7zip
    inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default
    signal-desktop
    tree
    tor-browser
    calibre
    obsidian
    inputs.llmit.packages.${pkgs.stdenv.hostPlatform.system}.default
    prismlauncher
    libreoffice
    inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.default
    ollama
    inputs.bypy-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
    aria2
    jujutsu
    librewolf
    inputs.superfile.packages.${pkgs.stdenv.hostPlatform.system}.default
    thunderbird-bin
    btrfs-assistant
  ];

  xdg.configFile."mimeapps.list".text = ''
    [Default Applications]
    x-scheme-handler/http=helium.desktop
    x-scheme-handler/https=helium.desktop
    text/html=helium.desktop
  '';
  xdg.configFile."mimeapps.list".force = true;

  programs.noctalia = {
    enable = true;
    package = officialNoctalia;
  };

  programs.helix = {
    enable = true;
    defaultEditor = true;

    settings = {
      theme = "base16_transparent";

      editor = {
        auto-completion = true;
        soft-wrap.enable = true;

        lsp = {
          display-messages = true;
          display-inlay-hints = true;
        };
      };

      keys = {
        normal = {
          y = "yank_to_clipboard";
          p = "paste_clipboard_after";
          P = "paste_clipboard_before";
          R = "replace_selections_with_clipboard";
        };
        select = {
          y = "yank_to_clipboard";
          d = ["yank_to_clipboard" "delete_selection"];
        };
      };
    };

    languages = {
      language = [
        {
          name = "nix";
          language-servers = ["nixd"];
          formatter = {command = "alejandra";};
          auto-format = true;
        }
        {
          name = "verilog";
          scope = "source.verilog";
          injection-regex = "verilog";
          file-types = ["v" "sv" "vh" "svh"];
          roots = [".svls.toml" ".git"];
          language-servers = ["svls"];
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
          formatter = {
            command = "verible-verilog-format";
            args = ["-" "--indentation_spaces=8"];
          };
        }
        {
          name = "rust";
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
          formatter = {
            command = "rustfmt";
            args = ["--config" "tab_spaces=8"];
          };
        }
        {
          name = "javascript";
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
          formatter = {
            command = "prettier";
            args = ["--parser" "babel" "--tab-width" "8"];
          };
        }
        {
          name = "typescript";
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
          language-servers = ["tinymist"];
          formatter = {command = "typstyle";};
        }
        {
          name = "typst";
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
        }
        {
          name = "c";
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
          formatter = {
            command = "clang-format";
            args = ["--style={IndentWidth: 8, UseTab: Never}"];
          };
        }
        {
          name = "cpp";
          auto-format = true;
          indent = {
            tab-width = 8;
            unit = "        ";
          };
          formatter = {
            command = "clang-format";
            args = ["--style={IndentWidth: 8, UseTab: Never}"];
          };
        }
      ];

      language-server = {
        rust-analyzer = {
          config = {
            inlayHints = {
              bindingModeHints.enable = false;
              closingBraceHints.minLines = 10;
              closureReturnTypeHints.enable = "with_block";
              discriminantHints.enable = "always";
              lifetimeElisionHints.enable = "skip_trivial";
              typeHints = {
                enable = true;
                hideClosureInitialization = false;
                hideNamedConstructor = false;
              };
            };
          };
        };
      };

      grammar = [
        {
          name = "gotmpl";
          source = {
            git = "https://github.com/ngalaiko/tree-sitter-go-template";
            rev = "master";
          };
        }
      ];
    };
  };
  services.swayidle = let
    # Lock command
    lock = "${officialNoctalia}/bin/noctalia msg session lock";
    # Niri
    display = status: "${pkgs.niri}/bin/niri msg action power-${status}-monitors";
  in {
    enable = true;
    timeouts = [
      {
        timeout = 1800; # in seconds
        command = "${pkgs.libnotify}/bin/notify-send 'Locking in 5 seconds' -t 5000";
      }
      {
        timeout = 1805;
        command = lock;
      }
      {
        timeout = 2400;
        command = display "off";
        resumeCommand = display "on";
      }
      {
        timeout = 3600;
        command = "${pkgs.systemd}/bin/systemctl suspend";
      }
    ];
    events = {
      "before-sleep" = (display "off") + "; " + lock;
      "after-resume" = display "on";
      "lock" = (display "off") + "; " + lock;
      "unlock" = display "on";
    };
  };
  programs.home-manager.enable = true;
  programs.password-store = {
    enable = true;
    settings = {};
  };
}
