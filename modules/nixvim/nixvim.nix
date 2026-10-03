{inputs, ...}: {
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
    imports = [./editor.nix ./languages.nix];
  };
}
