{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [inputs.nixvim.homeModules.nixvim];

  programs.nixvim = {
    enable = true;
    defaultEditor = true;
    viAlias = false;
    vimAlias = false;
    # Build and test the exact configured editor without activating the home.
    wrapRc = true;
    # Nixvim retains its own compatible nixpkgs. Language executables are not
    # added to the wrapper: they must be inherited from the project's devShell.
    nixpkgs.useGlobalPackages = false;
    # Share the flake's evaluated package set across hosts and boot entries.
    nixpkgs.pkgs = inputs.nixvim.inputs.nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    imports = [./editor.nix ./languages.nix];
  };

  # Desktop/file-manager launches need a terminal, not a desktop-dependent
  # Terminal=true discovery helper. Keep filenames as separate %F arguments.
  xdg.desktopEntries.nvim = {
    name = "Neovim";
    genericName = "Text Editor";
    icon = "nvim";
    categories = ["Utility" "TextEditor"];
    terminal = false;
    exec = "${lib.getExe config.programs.ghostty.package} -e ${lib.getExe config.programs.nixvim.build.package} -- %F";
    settings.TryExec = lib.getExe config.programs.ghostty.package;
    mimeType = import ./mime-types.nix;
  };
}
