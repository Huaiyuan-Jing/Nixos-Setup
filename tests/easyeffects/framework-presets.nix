# nix eval --impure --file tests/easyeffects/framework-presets.nix
let
  repo = toString ../..;
  hosts = (builtins.getFlake "git+file://${repo}").nixosConfigurations;
  home = host: hosts.${host}.config.home-manager.users.hyjing;
  dataFile = (home "framework").xdg.dataFile;
  ee = (home "framework").services.easyeffects;

  node = "alsa_output.pci-0000_00_1f.3.analog-stereo";
  presets = map (name: "easyeffects/output/${name}.json") ["FW13 Pro Speakers" "Flat" "General Clarity"];
  autoload = route: "easyeffects/autoload/output/${node}:${route}.json";
  autoloadPreset = route: (builtins.fromJSON dataFile.${autoload route}.text)."preset-name";
  autoloadRoute = route: (builtins.fromJSON dataFile.${autoload route}.text)."device-profile";
  desktopData = (home "desktop").xdg.dataFile;
  speaker = ee.extraPresets."FW13 Pro Speakers".output;
  eqLeft = speaker."equalizer#0".left;
in
  assert builtins.all (p: dataFile ? ${p}) presets || throw "framework is missing an EasyEffects preset";
  assert autoloadPreset "Speakers" == "FW13 Pro Speakers" || throw "Speakers does not autoload the speaker preset";
  assert autoloadPreset "Headphones" == "Flat" || throw "Headphones does not autoload Flat";
  assert autoloadRoute "Headphones" == "Headphones" || throw "autoload device-profile must be the route description";
  assert ee.settings.Window.outputAutoloadingUsesFallback == true || throw "fallback autoload is not enabled";
  assert ee.settings.Window.outputAutoloadingFallbackPreset == "Flat" || throw "fallback preset is not Flat";
  assert ee.extraPresets."FW13 Pro Speakers".output.plugins_order
    == ["filter#0" "equalizer#0" "loudness#0" "stereo_tools#0" "limiter#0"]
    || throw "unexpected speaker chain";
  # The limiter is a safety net: it must not be driven far past its threshold,
  # or every kick ducks the mix.
  assert speaker."limiter#0"."input-gain" <= 4.0
    || throw "limiter input gain over-drives the limiter";
  # Measured on the live chain (scripts/easyeffects-measure.py): an RLC x16
  # high-pass "at 60 Hz" was -43 dB at 100 Hz and -8 dB at 250 Hz. Butterworth
  # x4 is -3 dB at 60 Hz and flat from 80 Hz.
  assert speaker."filter#0".mode == "BWC (BT)" || throw "high-pass must be Butterworth";
  assert speaker."filter#0".slope == "x4" || throw "high-pass slope must be x4";
  # EQ input -19 dB left the speech band 8-11 dB below unity (measured);
  # -9 dB puts it near 0 dB, the 119 Hz boost dropped so bass stays ~+5 dB.
  assert speaker."equalizer#0"."input-gain" == -9.0 || throw "EQ input gain not re-staged";
  assert eqLeft.band6.gain == -8.8 || throw "1.9 kHz cut is not at half depth";
  assert eqLeft.band2.gain == 0.0 || throw "119 Hz boost should be removed";
  assert eqLeft.band0.gain == -15.44 || throw "sub-bass cut changed";
  assert !builtins.any (p: desktopData ? ${p}) (presets ++ [(autoload "Speakers")])
    || throw "desktop must not get the Framework presets";
  true
