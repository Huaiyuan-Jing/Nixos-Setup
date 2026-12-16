# Framework 13 Pro, side-firing Realtek ALC285. See scripts/easyeffects-measure.py.
{
  lib,
  pkgs,
  ...
}: let
  speakerPreset = "FW13 Pro Speakers";
  flatPreset = "Flat";

  # Autoload uses node name plus route description (`pw-dump` EnumRoute).
  node = "alsa_output.pci-0000_00_1f.3.analog-stereo";

  autoloadFile = route: preset: {
    name = "easyeffects/autoload/output/${node}:${route}.json";
    value.text = builtins.toJSON {
      device = node;
      device-description = "Built-in Audio Analog Stereo";
      device-profile = route;
      preset-name = preset;
    };
  };

  # u/bit0fun via u/lifeislikeavco's FW13SpeakersV2 and danielkiv's Full and Steady.
  # Omit the 119 Hz boost: bass is already +5 dB and more causes rattling.
  eqBands = [
    [29.95262336730957 (-15.44)]
    [59.76333999633789 (-4.02)]
    [119.24353790283203 0.0]
    [237.92214965820313 (-5.33)]
    [474.7170715332031 (-13.7)]
    [947.1851196289063 (-9.07)]
    [1889.8828125 (-17.6)]
    [3770.811767578125 (-18.44)]
    [7523.7587890625 (-1.54)]
    [15011.8720703125 (-3.81)]
  ];

  # Full-depth cuts above 200 Hz left vocals ~21 dB down.
  cutDepth = 0.5;

  bandGain = freq: gain:
    if freq >= 200 && gain < 0
    then gain * cutDepth
    else gain;

  channel = lib.listToAttrs (lib.imap0 (i: band: {
      name = "band${toString i}";
      value = {
        frequency = builtins.elemAt band 0;
        gain = bandGain (builtins.elemAt band 0) (builtins.elemAt band 1);
        mode = "APO (DR)";
        mute = false;
        q = 1.5047602653503418;
        slope = "x1";
        solo = false;
        type = "Bell";
        width = 4.0;
      };
    })
    eqBands);

  generalClarity = pkgs.fetchFromGitHub {
    owner = "kchimbodza";
    repo = "easyeffects-fw13pro-presets";
    rev = "d03790d8f79d7634179ce8bc846fd62b423f1cc4";
    hash = "sha256-6p3HdEf12iAgj5Ey91jW0aEh7SHd7Jp3rhjZTixTKqA=";
  };
in {
  services.easyeffects = {
    extraPresets = {
      ${speakerPreset}.output = {
        blocklist = [];
        plugins_order = [
          "filter#0"
          "equalizer#0"
          "loudness#0"
          "stereo_tools#0"
          "limiter#0"
        ];

        # Butterworth x4 is flat from 80 Hz; RLC x16 cut 100 Hz by 43 dB.
        "filter#0" = {
          balance = 0.0;
          bypass = false;
          equal-mode = "IIR";
          frequency = 60.0;
          gain = 0.0;
          input-gain = 0.0;
          mode = "BWC (BT)";
          output-gain = 0.0;
          quality = 0.0;
          slope = "x4";
          type = "High-pass";
          width = 1.0;
        };

        # IIR avoids latency on calls. -9 dB puts speech near unity.
        "equalizer#0" = {
          balance = 0.0;
          bypass = false;
          input-gain = -9.0;
          output-gain = 8.0;
          mode = "IIR";
          num-bands = builtins.length eqBands;
          pitch-left = 0.0;
          pitch-right = 0.0;
          split-channels = false;
          left = channel;
          right = channel;
        };

        "loudness#0" = {
          bypass = false;
          clipping = false;
          clipping-range = 6.0;
          compensate = false;
          fft = "256";
          iir-approximation = "Normal";
          input-gain = 0.0;
          mode = "FFT";
          output-gain = 0.0;
          std = "ISO226-2023";
          volume = 7.0;
        };

        # The two drivers sit close together; past ~0.7 vocals turn hollow.
        "stereo_tools#0" = {
          balance-in = 0.0;
          balance-out = 0.0;
          bypass = false;
          delay = 0.0;
          input-gain = 0.0;
          middle-level = 0.0;
          middle-panorama = 0.0;
          mode = "LR > LR (Stereo Default)";
          mutel = false;
          muter = false;
          output-gain = 0.0;
          phasel = false;
          phaser = false;
          sc-level = 1.0;
          side-balance = 0.0;
          side-level = 0.0;
          softclip = false;
          stereo-base = 0.3;
          stereo-phase = 0.0;
        };

        # Limit peaks only; compression caused pumping.
        "limiter#0" = {
          alr = false;
          alr-attack = 5.0;
          alr-knee = 0.0;
          alr-knee-smooth = -5.0;
          alr-release = 50.0;
          attack = 5.0;
          bypass = false;
          dithering = "None";
          gain-boost = false;
          input-gain = 4.0;
          lookahead = 5.0;
          mode = "Line Wide";
          output-gain = 0.0;
          oversampling = "None";
          release = 20.0;
          sidechain-preamp = 0.0;
          sidechain-type = "Internal";
          stereo-link = 100.0;
          threshold = -1.0;
        };
      };

      ${flatPreset}.output = {
        blocklist = [];
        plugins_order = [];
      };
    };

    # Don't apply speaker correction to HDMI, Bluetooth or USB.
    settings.Window = {
      outputAutoloadingUsesFallback = true;
      outputAutoloadingFallbackPreset = flatPreset;
    };
  };

  xdg.dataFile =
    lib.listToAttrs [
      (autoloadFile "Speakers" speakerPreset)
      (autoloadFile "Headphones" flatPreset)
    ]
    // {
      # Ear-tuned alternative for A/B listening (GPL-3.0, fetched, not vendored).
      "easyeffects/output/General Clarity.json".source = "${generalClarity}/output/General Clarity.json";
    };
}
