{config, lib, pkgs, ...}: {
  imports = [
    ../../modules/home/common.nix
  ];

  # A fresh checkout lacks the ignored layout included by niri. Seed an
  # editable copy once; subsequent switches leave even a dangling link alone.
  home.activation.seedDesktopNiriLayout = lib.hm.dag.entryAfter ["writeBoundary"] ''
    layout=${lib.escapeShellArg "${toString config.niriRepoPath}/cfg/layout.kdl"}
    if [[ ! -e "$layout" && ! -L "$layout" ]]; then
      run ${pkgs.coreutils}/bin/cp --update=none --no-preserve=mode -T \
        ${./niri-layout.kdl} "$layout"
    fi
  '';

  # GNOME is the fallback session and handles its own idle/lock behavior.
  xdg.configFile."systemd/user/swayidle.service.d/session.conf".text = ''
    [Unit]
    ConditionEnvironment=XDG_CURRENT_DESKTOP=niri
  '';
}
