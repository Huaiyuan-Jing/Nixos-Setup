{lib, ...}: let
  node = "alsa_output.usb-EDIFIER_EDIFIER_R20BT_415035413538300F-00.analog-stereo";
  route = "Analog Output";
  preset = "R20BT Nearfield";
  fallback = "Desktop Flat";

  # Gentle near-field voicing, not a measured room correction. Keep the
  # bass lift above the small drivers' low end and trim desk warmth.
  bell = frequency: gain: q: {
    inherit frequency gain q;
    type = "Bell";
    mode = "APO (DR)";
    slope = "x1";
    width = 4.0;
    mute = false;
    solo = false;
  };
  bands = [
    (bell 110 2.0 1.1)
    (bell 290 (-1.5) 1.0)
    (bell 2400 1.2 0.85)
    (bell 9000 0.8 0.8)
  ];
  channel = lib.listToAttrs (lib.imap0 (i: lib.nameValuePair "band${toString i}") bands);
in {
  services.easyeffects = {
    extraPresets.${preset}.output = {
      blocklist = [];
      plugins_order = ["filter#0" "equalizer#0"];
      "filter#0" = {
        bypass = false;
        balance = 0.0;
        equal-mode = "IIR";
        frequency = 55.0;
        gain = 0.0;
        input-gain = 0.0;
        output-gain = 0.0;
        mode = "BWC (BT)";
        quality = 0.0;
        slope = "x2";
        type = "High-pass";
        width = 1.0;
      };
      "equalizer#0" = {
        bypass = false;
        balance = 0.0;
        input-gain = -2.5;
        output-gain = 0.0;
        mode = "IIR";
        num-bands = builtins.length bands;
        pitch-left = 0.0;
        pitch-right = 0.0;
        split-channels = false;
        left = channel;
        right = channel;
      };
    };
    extraPresets.${fallback}.output = {
      blocklist = [];
      plugins_order = [];
    };
    settings.Window = {
      outputAutoloadingUsesFallback = true;
      outputAutoloadingFallbackPreset = fallback;
    };
  };

  xdg.dataFile."easyeffects/autoload/output/${node}:${route}.json".text = builtins.toJSON {
    device = node;
    device-description = "EDIFIER R20BT Analog Stereo";
    device-profile = route;
    preset-name = preset;
  };
}
