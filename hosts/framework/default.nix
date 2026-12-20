{
  inputs,
  options,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./encrypted-storage.nix
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
  ];

  services.automatic-timezoned.enable = true;
  # The time zone service runs its own GeoClue agent, even with GNOME installed.
  services.geoclue2.whitelistedAgents =
    options.services.geoclue2.whitelistedAgents.default ++ ["geoclue-demo-agent"];
  # GeoClue 2.8 needs an explicit IP backend for city-level lookups.
  environment.etc."geoclue/conf.d/50-ip.conf".text = ''
    [ip]
    method=ichnaea
  '';

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  networking.networkmanager.wifi.powersave = false;
  # PowerTOP also enables Wi-Fi power save at boot; undo only that tuning.
  powerManagement.powertop.postStart = ''
    ${pkgs.iw}/bin/iw dev |
      ${pkgs.gawk}/bin/gawk '$1 == "Interface" { iface = $2 } $1 == "type" && $2 == "managed" { print iface }' |
      while IFS= read -r iface; do
        ${pkgs.iw}/bin/iw dev "$iface" set power_save off
      done
  '';

  services.fprintd.enable = true;

  hardware.xpadneo.enable = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
}
