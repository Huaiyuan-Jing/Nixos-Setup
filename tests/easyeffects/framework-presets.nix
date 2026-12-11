# nix eval --impure --file tests/easyeffects/framework-presets.nix
let
  repo = toString ../..;
  hosts = (builtins.getFlake "path:${repo}").nixosConfigurations;
  home = host: hosts.${host}.config.home-manager.users.hyjing;
  dataFile = (home "framework").xdg.dataFile;
  ee = (home "framework").services.easyeffects;

  node = "alsa_output.pci-0000_00_1f.3.analog-stereo";
  presets = map (name: "easyeffects/output/${name}.json") ["FW13 Pro Speakers" "Flat" "General Clarity"];
  autoload = route: "easyeffects/autoload/output/${node}:${route}.json";
  autoloadPreset = route: (builtins.fromJSON dataFile.${autoload route}.text)."preset-name";
  autoloadRoute = route: (builtins.fromJSON dataFile.${autoload route}.text)."device-profile";
  desktopData = (home "desktop").xdg.dataFile;
  eqLeft = ee.extraPresets."FW13 Pro Speakers".output."equalizer#0".left;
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
  # The limiter is a safety net: bass peaks (+4 dB EQ, loudness volume) must
  # not be driven far past its threshold, or every kick ducks the mix.
  assert ee.extraPresets."FW13 Pro Speakers".output."limiter#0"."input-gain" <= 4.0
    || throw "limiter input gain over-drives the limiter";
  # Loudness comes from shallower mid/treble cuts (half depth above 200 Hz),
  # not from driving the limiter; bass bands keep their measured gain.
  assert eqLeft.band6.gain == -8.8 || throw "1.9 kHz cut is not at half depth";
  assert eqLeft.band2.gain == 4.08 || throw "119 Hz boost changed";
  assert eqLeft.band0.gain == -15.44 || throw "sub-bass cut changed";
  assert !builtins.any (p: desktopData ? ${p}) (presets ++ [(autoload "Speakers")])
    || throw "desktop must not get the Framework presets";
  true
