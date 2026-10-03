{
  pkgs,
  ...
}: let
  # Flex is not one of the grammars nixpkgs compiles into the helix runtime
  # store, so build the parser .so ourselves (same cc invocation helix's
  # `--grammar build` would use) and drop it into the config runtime dir.
  flexGrammar = pkgs.callPackage ../../pkgs/helix-flex-grammar.nix {};
in {
  programs.helix = {
    enable = true;
    defaultEditor = false;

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
        {
          name = "flex";
          scope = "source.flex";
          injection-regex = "flex";
          file-types = ["l" "lex" "flex"];
          block-comment-tokens = {
            start = "/*";
            end = "*/";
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
        {
          # Flex is not bundled upstream; pin the grammar rev so the vendored
          # queries below stay in lockstep with the grammar's node names.
          name = "flex";
          source = {
            git = "https://github.com/m4rch3n1ng/tree-sitter-flex";
            rev = flexGrammar.version;
          };
        }
      ];
    };
  };

  # Helix reads queries and grammar binaries from its runtime dirs, not from
  # grammar sources, so ship both under the config runtime: the parser .so is
  # compiled here (flex is not in the nixpkgs helix runtime store) and the
  # grammar's own queries are vendored above. See
  # https://docs.helix-editor.org/master/guides/adding_languages.html
  xdg.configFile."helix/runtime/queries/flex/highlights.scm".source = ./queries/flex/highlights.scm;
  xdg.configFile."helix/runtime/queries/flex/injections.scm".source = ./queries/flex/injections.scm;
  xdg.configFile."helix/runtime/grammars/flex.so".source = flexGrammar + "/flex.so";
}
