{pkgs, lib, ...}: let
  palette = lib.importJSON ../home/claude-ember.json;
  css = mode: let
    colors = palette.${mode};
  in pkgs.writeText "thunar-ember-${mode}.css" (
    lib.concatMapStrings (name: "@define-color ember_${name} ${colors.${name}};\n")
    (lib.filter (name: builtins.isString colors.${name}) (builtins.attrNames colors))
    + builtins.readFile ./thunar.css
  );
  folder = color: pkgs.writeText "folder.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">
      <path fill="#896544" d="M1 6Q1 4 3 4H9L12 7H21Q23 7 23 9V18Q23 20 21 20H3Q1 20 1 18Z"/>
      <path fill="#f0d7ae" d="M3 8H21V11H3Z"/>
      <path fill="${color}" d="M1 10H10L13 8H21Q23 8 23 10V18Q23 20 21 20H3Q1 20 1 18Z"/>
    </svg>
  '';
  document = color: pkgs.writeText "document.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
      <path fill="${color}" d="M4 2H14L20 8V22H4Z"/>
      <path fill="#596656" d="M14 2V8H20Z"/>
      <path stroke="#404a3d" stroke-width="1.4" d="M7 12H17M7 15H17M7 18H13"/>
    </svg>
  '';
  iconTheme = mode: let
    colors = palette.${mode};
    light = mode == "light";
  in ''
    mkdir -p "$out/Ember-${mode}/scalable"
    cd "$out/Ember-${mode}"
    cat > index.theme <<'EOF'
    [Icon Theme]
    Name=Ember-${mode}
    Inherits=Adwaita,hicolor
    Directories=scalable
    [scalable]
    Size=24
    Type=Scalable
    MinSize=8
    MaxSize=512
    EOF
    for name in folder inode-directory folder-remote user-home user-desktop \
      folder-{desktop,documents,download,pictures,videos,music,publicshare,templates}; do
      ln -s ${folder (if light then "#b98b4f" else colors.secondary)} "scalable/$name.svg"
      ln -s ${folder (if light then "#c35d39" else colors.primary)} "scalable/$name-open.svg"
    done
    for name in application-x-zerosize text-x-generic text-plain application-octet-stream \
      application-x-generic application-x-shellscript text-x-script application-json \
      text-markdown image-x-generic video-x-generic audio-x-generic; do
      ln -s ${document (if light then "#738568" else colors.tertiary)} "scalable/$name.svg"
    done
  '';
  icons = pkgs.runCommand "thunar-ember-icons" {} (iconTheme "light" + iconTheme "dark");
  # Set GTK preferences inside Thunar only. A private GSettings backend or
  # XDG_CONFIG_HOME would also isolate bookmarks and applications it launches.
  themed = pkgs.thunar-unwrapped.overrideAttrs (old: {
    postPatch = old.postPatch + ''
      substitute ${./thunar-ember.h} thunar/thunar-ember.h \
        --replace-fail @icons@ ${icons} \
        --replace-fail @dark@ ${css "dark"} \
        --replace-fail @light@ ${css "light"}
      substituteInPlace thunar/thunar-application.c \
        --replace-fail 'thunar_application_load_css ();' 'thunar_application_load_css (); ember_init (gapp);' \
        --replace-fail '#include "thunar/thunar-application.h"' '#include "thunar/thunar-application.h"
      #include "thunar-ember.h"'
    '';
  });
in {
  services.tumbler.enable = true;
  programs.thunar = {
    enable = true;
    package = pkgs.thunar.override {thunar-unwrapped = themed;};
  };
}
