{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  expected = {
    git = "https://github.com/m4rch3n1ng/tree-sitter-flex";
    rev = "ba7ed75dd3ef98c9046e76526f0ed3a18f3dcb63";
  };
  helixLangs = host: host.config.home-manager.users.hyjing.programs.helix.languages;
  hasLanguage = host: let
    langs = (helixLangs host).language or [];
    flex = lib.findFirst (l: l.name or null == "flex") null langs;
    ok =
      flex
      != null
      && (flex.file-types or []) == ["l" "lex" "flex"]
      && (flex.scope or null) == "source.flex"
      && (flex.injection-regex or null) == "flex"
      && (flex.block-comment-tokens or {})
      == {
        start = "/*";
        end = "*/";
      };
  in
    lib.assertMsg ok
    "${host.config.networking.hostName}: helix flex language entry is missing or drifted (want name=flex scope=source.flex file-types=[l lex flex])";
  hasGrammar = host: let
    grammars = (helixLangs host).grammar or [];
    flex = lib.findFirst (g: g.name or null == "flex") null grammars;
    ok = flex != null && flex.source or {} == expected;
  in
    lib.assertMsg ok
    "${host.config.networking.hostName}: helix flex grammar is not pinned to ${expected.git} @ ${expected.rev}";
  queryFile = f:
    lib.assertMsg (builtins.pathExists (../modules/helix/queries/flex + "/${f}"))
    "vendored helix flex query file modules/helix/queries/flex/${f} is missing";
  ok =
    queryFile "highlights.scm"
    && queryFile "injections.scm"
    && builtins.all (host: hasLanguage host && hasGrammar host) (lib.attrValues hosts);
in
  c.runCheck "15-flex-language" ok
