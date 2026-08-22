{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    ssh = host.config.services.openssh;
    userSsh = host.config.users.users."hyjing".openssh.authorizedKeys.keyFiles;
  in
    lib.assertMsg ssh.enable "${name}: openssh not enabled"
    && lib.assertMsg (ssh.openFirewall == false) "${name}: openssh opens firewall globally"
    && lib.assertMsg (ssh.settings.PasswordAuthentication == false) "${name}: password auth enabled"
    && lib.assertMsg (ssh.settings.KbdInteractiveAuthentication == false) "${name}: keyboard-interactive auth enabled"
    && lib.assertMsg (ssh.settings.PermitRootLogin == "no") "${name}: root login not disabled"
    && lib.assertMsg (builtins.elem "/home/hyjing/.ssh/id_ed25519.pub" userSsh) "${name}: authorized key file not wired";
in
  c.mkHostCheck "04-sshd" assertHost [thinkpad desktop]
