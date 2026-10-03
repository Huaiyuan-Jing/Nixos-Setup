{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    editor = hm.programs.nixvim or {enable = false;};
  in
    lib.assertMsg editor.enable "${name}: shared Nixvim must be enabled"
    && lib.assertMsg (editor.defaultEditor && !hm.programs.helix.defaultEditor)
    "${name}: Nixvim must be the sole default editor alongside Helix"
    && lib.assertMsg (!editor.viAlias && !editor.vimAlias)
    "${name}: Nixvim must not take over vi/vim"
    && lib.assertMsg (hm.programs.direnv.enable && hm.programs.direnv.nix-direnv.enable)
    "${name}: project devShell integration must be enabled"
    && lib.assertMsg (!(lib.any (p: lib.elem (lib.getName p) ["nixd" "alejandra"]) hm.home.packages))
    "${name}: language tools belong in project devShells"
    && lib.assertMsg (lib.all (server: !server.enable || (server.package == null && !server.activate))
      (lib.attrValues (builtins.removeAttrs editor.lsp.servers ["*"])))
    "${name}: language servers must use the project PATH and executable guard"
    && lib.assertMsg (!editor.plugins.conform-nvim.autoInstall.enable
      && editor.plugins.conform-nvim.settings.default_format_opts.lsp_format == "never")
    "${name}: Conform must use project tools without LSP formatting fallback"
    && lib.assertMsg (!editor.withPython3 && !editor.withRuby && !editor.withNodeJs)
    "${name}: Lua editor plugins do not need bundled provider runtimes"
    && lib.assertMsg (lib.any (p: lib.getName p == "nerd-fonts-jetbrains-mono") host.config.fonts.packages)
    "${name}: the shared icon font must be installed";
in
  c.mkHostCheck "22-nixvim" assertHost (lib.attrValues hosts)
