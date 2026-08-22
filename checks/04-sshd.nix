{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    ssh = host.config.services.openssh;
  in
    lib.assertMsg ssh.enable "${name}: openssh not enabled"
    && lib.assertMsg (ssh.openFirewall == false) "${name}: openssh opens firewall globally"
    && lib.assertMsg (ssh.settings.PasswordAuthentication == false) "${name}: password auth enabled"
    && lib.assertMsg (ssh.settings.KbdInteractiveAuthentication == false) "${name}: keyboard-interactive auth enabled"
    && lib.assertMsg (ssh.settings.PermitRootLogin == "no") "${name}: root login not disabled"
    && lib.assertMsg (ssh.settings.AuthorizedKeysFile == "/home/hyjing/.ssh/authorized_keys") "${name}: authorized keys file not set";
in
  c.mkHostCheck "04-sshd" assertHost [thinkpad desktop]
