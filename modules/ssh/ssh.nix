{...}: let
  mesh = import ../mesh/mesh.nix;
in {
  services.openssh = {
    enable = true;
    openFirewall = false;
    ports = [mesh.ports.ssh];
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AuthorizedKeysFile = "/home/hyjing/.ssh/authorized_keys";
    };
  };
}
