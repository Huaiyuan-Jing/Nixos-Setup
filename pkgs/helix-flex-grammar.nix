{
  lib,
  stdenv,
  fetchzip,
}: let
  rev = "ba7ed75dd3ef98c9046e76526f0ed3a18f3dcb63";
in
  stdenv.mkDerivation {
    pname = "helix-flex-grammar";
    inherit rev;
    # The pinned git rev doubles as the package version; helix config consumes
    # this same attr so the grammar source and the compiled parser stay locked.
    version = rev;

    src = fetchzip {
      url = "https://github.com/m4rch3n1ng/tree-sitter-flex/archive/${rev}.tar.gz";
      sha256 = "sha256-IMfuXWblYzFdlS9YoRWOluaoTN8QHZjkDtyKS2NuOiA=";
    };

    # Same build helix's `--grammar build` performs: compile parser.c plus any
    # scanner into a shared object exporting the tree_sitter_flex language.
    dontConfigure = true;
    buildPhase = ''
      cc -shared -fPIC -O2 -Isrc -o flex.so src/parser.c src/scanner.c
    '';
    installPhase = ''
      mkdir -p $out
      cp flex.so $out/
    '';

    meta = {
      description = "Flex lexer grammar .so for the Helix editor runtime";
      homepage = "https://github.com/m4rch3n1ng/tree-sitter-flex";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
      maintainers = [];
    };
  }
