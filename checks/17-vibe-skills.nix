# checks/17-vibe-skills.nix
# Pins the vibe skill-sync decision: the mistral-vibe CLI agent gets the same
# declaratively-synced skills as opencode, from the same two pinned flake
# skill inputs (matt-skills, uiux-skills), installed flat into ~/.vibe/skills
# (vibe only discovers immediate subdirs that hold a SKILL.md).
#
# If a skill input is ever added or dropped on ONE agent only, or the vibe
# module stops managing ~/.vibe/skills / stops using the flat vibe-skills
# builder, this check trips so the two agents cannot silently drift apart.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};

  ocText = builtins.readFile ../modules/opencode/opencode.nix;
  vibeText = builtins.readFile ../modules/vibe/vibe.nix;
  commonText = builtins.readFile ../modules/home/common.nix;

  # Skill inputs both agents must share: opencode copies them whole, vibe
  # flattens them.
  skillInputs = ["matt-skills" "uiux-skills"];
  mentions = text: name: lib.hasInfix name text;
  refsOc = lib.filter (n: mentions ocText n) skillInputs;
  refsVibe = lib.filter (n: mentions vibeText n) skillInputs;
  parity =
    refsOc
    == refsVibe
    && builtins.length refsVibe == builtins.length skillInputs;

  # --- Flat-layout invariant (mirrors the vibe-skills builder in
  # modules/vibe/vibe.nix, evaluated purely on the input trees) -------------
  # Every directory that holds a SKILL.md must sit where the builder reaches:
  # matt under skills/<category>/<name> (rel. path length 3), uiux directly
  # under .claude/skills/<name> (length 1). A SKILL.md anywhere deeper would
  # be seen by opencode (recursive loader) but silently dropped by vibe; a
  # duplicate dir name across inputs could not be represented in the flat
  # layout. Either way the two agents drift, so trip the check.
  skillDirsUnder = base: let
    readDir = builtins.readDir;
    walk = rel: abs:
      lib.concatMap (name: let
        childAbs = abs + "/${name}";
        childRel =
          if rel == ""
          then name
          else rel + "/" + name;
        t = (readDir abs).${name};
      in
        if t != "directory"
        then []
        else
          (lib.optional (builtins.pathExists (childAbs + "/SKILL.md")) childRel)
          ++ walk childRel childAbs)
      (builtins.attrNames (readDir abs));
  in
    walk "" base;
  comps = rel: builtins.filter (s: s != "") (lib.splitString "/" rel);
  mattDirs = skillDirsUnder inputs.matt-skills;
  uiuxDirs = skillDirsUnder "${inputs.uiux-skills}/.claude/skills";
  mattOk = builtins.all (d: let
    cps = comps d;
  in
    builtins.length cps == 3 && builtins.head cps == "skills")
  mattDirs;
  uiuxOk = builtins.all (d: builtins.length (comps d) == 1) uiuxDirs;
  names = lib.map (d: lib.last (comps d)) (mattDirs ++ uiuxDirs);
  uniqueNames = lib.unique names;
  collisionFree = builtins.length names == builtins.length uniqueNames;

  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    entry = hm.home.file.".vibe/skills" or null;
    source =
      if entry == null
      then null
      else entry.source or null;
    sourceName =
      if source == null
      then "<unset>"
      else builtins.baseNameOf (toString source);
    isFlatBuilder =
      source != null && lib.hasSuffix "-vibe-skills" sourceName;
  in
    lib.assertMsg (mentions commonText "../vibe/vibe.nix")
    "${name}: modules/home/common.nix must import ../vibe/vibe.nix"
    && lib.assertMsg (entry != null)
    "${name}: vibe skills dir ~/.vibe/skills not declared on this host"
    && lib.assertMsg isFlatBuilder
    "${name}: ~/.vibe/skills must be the flat vibe-skills builder output (got '${sourceName}')";

  fileChecks =
    lib.assertMsg (mentions vibeText "matt-skills")
    "vibe module must consume the matt-skills flake input"
    && lib.assertMsg (mentions vibeText "uiux-skills")
    "vibe module must consume the uiux-skills flake input"
    && lib.assertMsg parity
    "opencode and vibe skill inputs diverged (opencode: ${lib.concatStringsSep "," refsOc}, vibe: ${lib.concatStringsSep "," refsVibe}); keep both agents on the same skill set"
    && lib.assertMsg mattOk
    "skill layout drift in the matt-skills input: a SKILL.md sits outside skills/<category>/<name>, where the flat vibe builder cannot reach it (opencode would still see it)"
    && lib.assertMsg uiuxOk
    "skill layout drift in the uiux-skills input: a SKILL.md sits deeper than .claude/skills/<name>, where the flat vibe builder cannot reach it"
    && lib.assertMsg collisionFree
    "skill name collision across the two skill inputs (${builtins.toString names}); the flat ~/.vibe/skills layout cannot represent duplicate names";

  ok =
    fileChecks
    && builtins.foldl'
    (acc: host: acc && lib.assertMsg (assertHost host host.config.networking.hostName) "${host.config.networking.hostName} 17-vibe-skills check failed")
    true
    (lib.attrValues hosts);
in
  c.runCheck "17-vibe-skills" ok
