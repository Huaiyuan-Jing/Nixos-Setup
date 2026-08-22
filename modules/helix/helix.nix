{
  ...
}: {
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
}
