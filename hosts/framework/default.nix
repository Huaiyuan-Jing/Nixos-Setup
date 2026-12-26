{
  inputs,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./encrypted-storage.nix
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
  ];

  system.stateVersion = "26.05";

  # This laptop travels; set the zone at runtime with `timedatectl set-timezone`.
  time.timeZone = null;

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  networking.networkmanager.wifi.powersave = false;
  # Keep the Compx mouse receiver awake on hotplug and after PowerTOP tunes USB.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="25a7", ATTR{idProduct}=="fa61", ATTR{power/control}="on"
  '';

  powerManagement.powertop.postStart = ''
    for dev in /sys/bus/usb/devices/*; do
      if [ -r "$dev/idVendor" ] &&
        [ "$(cat "$dev/idVendor")" = 25a7 ] &&
        [ "$(cat "$dev/idProduct")" = fa61 ]; then
        echo on > "$dev/power/control"
      fi
    done

    # PowerTOP also enables Wi-Fi power save at boot.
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
