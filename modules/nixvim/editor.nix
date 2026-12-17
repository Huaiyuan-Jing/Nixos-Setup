{
  config,
  pkgs,
  lib,
  ...
}: let
  bind = key: action: desc: {
    mode = "n";
    inherit key action;
    options = {
      silent = true;
      inherit desc;
    };
  };
in {
  withPython3 = false;
  withRuby = false;
  withNodeJs = false;
  globals.mapleader = " ";
  opts = {
    number = true;
    relativenumber = true;
    expandtab = true;
    tabstop = 8;
    softtabstop = 8;
    shiftwidth = 8;
    clipboard = "unnamedplus";
    undofile = true;
    swapfile = false;
    autowrite = false;
    autowriteall = false;
    termguicolors = true;
    signcolumn = "yes";
    ignorecase = true;
    smartcase = true;
    splitright = true;
    splitbelow = true;
  };

  # Neovim reloads the named scheme when Ghostty changes 'background'.
  colorscheme = "claude-ember";
  extraFiles."colors/claude-ember.lua".source = ./claude-ember.lua;
  extraFiles."lua/ember_palette.lua".text =
    "return " + lib.nixvim.toLuaObject (lib.importJSON ../home/claude-ember.json);
  extraFiles."lua/lualine/themes/claude-ember.lua".text = ''
    local p = require('ember_palette')[vim.o.background]
    local function mode(bg, fg)
      return {
        a = { fg = fg, bg = bg, gui = 'bold' },
        b = { fg = p.on_surface, bg = p.surface_container },
        c = { fg = p.on_surface_variant, bg = p.surface },
      }
    end
    return {
      normal = mode(p.primary, p.on_primary),
      insert = mode(p.secondary, p.on_secondary),
      visual = mode(p.tertiary, p.on_tertiary),
      replace = mode(p.error, p.on_error),
      command = mode(p.hover, p.on_hover),
      inactive = mode(p.surface_container, p.on_surface_variant),
    }
  '';

  extraPackages = with pkgs; [ripgrep fd wl-clipboard];
  # Neo-tree opens its log during setup, including on the very first launch.
  extraConfigLuaPre = "vim.fn.mkdir(vim.fn.stdpath('data'), 'p')";
  plugins = {
    auto-save = {
      enable = true;
      settings = {
        # TextChanged would trigger Conform mid-insert.
        trigger_events = {
          immediate_save = ["BufLeave" "FocusLost"];
          defer_save = ["InsertLeave"];
          cancel_deferred_save = ["InsertEnter"];
        };
        condition = ''
          function(buf)
            if not vim.api.nvim_buf_is_valid(buf) then
              return false
            end
            return vim.bo[buf].modifiable
              and vim.bo[buf].buftype == ""
              and vim.api.nvim_buf_get_name(buf) ~= ""
          end
        '';
      };
    };
    nvim-autopairs.enable = true;
    web-devicons = {
      enable = true;
      settings = {
        color_icons = false;
        # Let the colorscheme own DevIconDefault in both modes.
        override.default_icon = {
          icon = "";
          name = "Default";
        };
      };
    };
    telescope.enable = true;
    neo-tree = {
      enable = true;
      settings = {
        sources = ["filesystem" "buffers"];
        git_status.window.mappings =
          lib.genAttrs ["A" "gu" "gU" "ga" "gt" "gr" "gc" "gp" "gl" "gg"] (_: "none");
      };
    };
    bufferline.enable = true;
    bufferline.settings.options.color_icons = false;
    which-key.enable = true;
    gitsigns.enable = true;
    trouble.enable = true;
    render-markdown = {
      enable = true;
      settings.latex.enabled = false;
    };
    lualine = {
      enable = true;
      settings.options = {
        theme = "claude-ember";
        globalstatus = true;
        component_separators = "";
        section_separators = "";
      };
    };
    treesitter = {
      enable = true;
      nixGrammars = true;
      highlight.enable = true;
      grammarPackages = with config.plugins.treesitter.package.builtGrammars; [
        nix rust c cpp javascript typescript tsx typst bash lua
        markdown markdown_inline json yaml toml html css vim vimdoc
      ];
    };
    cmp = {
      enable = true;
      settings = {
        snippet.expand = "function(args) vim.snippet.expand(args.body) end";
        sources = [
          {name = "nvim_lsp";}
          {name = "path";}
          {name = "buffer";}
        ];
        mapping = {
          "<C-Space>" = "cmp.mapping.complete()";
          "<C-e>" = "cmp.mapping.abort()";
          "<CR>" = "cmp.mapping.confirm({ select = false })";
          "<Tab>" = "cmp.mapping(function(fallback) if cmp.visible() then cmp.select_next_item() else fallback() end end, { 'i', 's' })";
          "<S-Tab>" = "cmp.mapping(function(fallback) if cmp.visible() then cmp.select_prev_item() else fallback() end end, { 'i', 's' })";
        };
      };
    };
    cmp-nvim-lsp.enable = true;
    cmp-path.enable = true;
    cmp-buffer.enable = true;
  };

  keymaps = [
    (bind "<Esc>" "<cmd>nohlsearch<CR>" "Clear search")
    (bind "<leader>e" "<cmd>Neotree toggle<CR>" "File tree")
    (bind "<leader>tf" "<cmd>Telescope find_files<CR>" "Find files")
    (bind "<leader>tg" "<cmd>Telescope live_grep<CR>" "Search text")
    (bind "<leader>tr" "<cmd>Telescope oldfiles<CR>" "Recent files")
    (bind "<leader>tb" "<cmd>Telescope buffers<CR>" "Find buffer")
    (bind "<Tab>" "<cmd>BufferLineCycleNext<CR>" "Next buffer")
    (bind "<S-Tab>" "<cmd>BufferLineCyclePrev<CR>" "Previous buffer")
    (bind "<leader>b" "<cmd>enew<CR>" "New buffer")
    (bind "<leader>X" "<cmd>bdelete<CR>" "Close buffer")
    (bind "<C-h>" "<C-w>h" "Window left")
    (bind "<C-j>" "<C-w>j" "Window down")
    (bind "<C-k>" "<C-w>k" "Window up")
    (bind "<C-l>" "<C-w>l" "Window right")
    (bind "<leader>xf" "<cmd>Format<CR>" "Format buffer")
    (bind "<leader>lt" "<cmd>ProjectTools<CR>" "Check project tools")
    (bind "<leader>ld" "<cmd>Trouble diagnostics toggle<CR>" "Diagnostics")
    (bind "[d" "<cmd>lua vim.diagnostic.jump({ count = -1, float = true })<CR>" "Previous diagnostic")
    (bind "]d" "<cmd>lua vim.diagnostic.jump({ count = 1, float = true })<CR>" "Next diagnostic")
  ];

  # Neovim's builtin EditorConfig runs after filetype plugins. Restore the
  # shared fallback first, so bundled ftplugins do not silently choose 2 or 4.
  extraConfigLua = ''
    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('shared_indent_defaults', { clear = true }),
      callback = function(args)
        vim.bo[args.buf].expandtab = true
        vim.bo[args.buf].tabstop = 8
        vim.bo[args.buf].softtabstop = 8
        vim.bo[args.buf].shiftwidth = 8
        vim.bo[args.buf].formatexpr = "v:lua.require'project_tools'.formatexpr()"
      end,
    })
    vim.filetype.add({ extension = { l = 'lex', lex = 'lex', flex = 'lex' } })
    vim.diagnostic.config({ virtual_text = true, severity_sort = true })
    vim.api.nvim_create_autocmd('LspAttach', {
      group = vim.api.nvim_create_augroup('shared_lsp_formatting', { clear = true }),
      callback = function(args)
        -- Keep gq on the same formatter path after Neovim's default LSP attach.
        vim.bo[args.buf].formatexpr = "v:lua.require'project_tools'.formatexpr()"
      end,
    })
  '';
}
