{lib, ...}: let
  servers = {
    nixd = ["nixd"];
    rust_analyzer = ["rust-analyzer"];
    clangd = ["clangd"];
    ts_ls = ["typescript-language-server" "--stdio"];
    tinymist = ["tinymist"];
    bashls = ["bash-language-server" "start"];
    lua_ls = ["lua-language-server"];
    marksman = ["marksman" "server"];
  };
  firstAvailable = names:
    lib.listToAttrs (lib.imap1 (i: name: {
        name = "__unkeyed-${toString i}";
        value = name;
      })
      names)
    // {stop_after_first = true;};
in {
  plugins.lspconfig.enable = true;
  lsp.servers =
    lib.mapAttrs (_: cmd: {
      enable = true;
      activate = false; # Activated only if the command exists in the devShell.
      package = null;
      config = {inherit cmd;};
    })
    servers;

  plugins.conform-nvim = {
    enable = true;
    autoInstall.enable = false;
    settings = {
      notify_no_formatters = false;
      default_format_opts.lsp_format = "never";
      formatters_by_ft = {
        nix = firstAvailable ["alejandra" "nixfmt"];
        rust = ["rustfmt"];
        c = ["clang_format"];
        cpp = ["clang_format"];
        javascript = ["prettier"];
        javascriptreact = ["prettier"];
        typescript = ["prettier"];
        typescriptreact = ["prettier"];
        typst = ["typstyle"];
        sh = ["shfmt"];
        bash = ["shfmt"];
        lua = ["stylua"];
        markdown = ["prettier"];
        json = ["prettier"];
        yaml = ["prettier"];
        toml = ["taplo"];
      };
      format_on_save.__raw = ''
        function(bufnr)
          if #require('conform').list_formatters_to_run(bufnr) == 0 then
            return
          end
          return { timeout_ms = 1000, lsp_format = 'never' }
        end
      '';
    };
  };

  extraFiles."lua/project_tools.lua".source = ./project-tools.lua;
  extraConfigLua = ''
    require('project_tools').setup(${lib.nixvim.toLuaObject servers})
  '';
}
