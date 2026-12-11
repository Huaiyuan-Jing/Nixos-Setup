# EasyEffects

`easyeffects.nix` (both hosts) only enables the Home Manager service. The
Framework host also imports `framework-13-pro.nix`, which declares speaker
presets for the Framework Laptop 13 Pro (Intel Core Ultra Series 3, Realtek
ALC285, side-firing speakers). The desktop has no declared presets.

## What the Framework gets

| Preset | Loaded when | Chain |
|---|---|---|
| `FW13 Pro Speakers` | `Speakers` route (autoload) | 60 Hz high-pass x16 → 10-band IIR EQ (measured curve, cuts above 200 Hz at half depth) → loudness ISO226-2023 → stereo base 0.3 → limiter (+4 dB in, −1 dB threshold) |
| `Flat` | `Headphones` route (autoload) and any other output (fallback: HDMI, Bluetooth, USB) | empty |
| `General Clarity` | manual, for A/B listening | kchimbodza's ear-tuned chain (EQ, bass enhancer, exciter, multiband compressor, width 0.4, limiter) |

Autoload files live in `~/.local/share/easyeffects/autoload/output/` and are
named `<node>:<route description>.json` (EasyEffects 8.3.3). The node is
`alsa_output.pci-0000_00_1f.3.analog-stereo`; the route descriptions come
from `pw-dump` (`EnumRoute`). If a kernel/UCM update renames the sink or the
routes, update `node`/the route names in `framework-13-pro.nix`. The fallback
is set through `services.easyeffects.settings.Window`
(`outputAutoloadingUsesFallback`, `outputAutoloadingFallbackPreset`), so the
speaker correction never follows audio off the speakers.

## Sources

- EQ curve: u/bit0fun's measurement of the 13 Pro speakers, via
  u/lifeislikeavco's `FW13SpeakersV2-Loudness`
  (github.com/stirlingsilver/fw13pro-customizations) and danielkiv's
  "Full and Steady" (github.com/danielkiv/fw13-full-and-steady), which cut the
  119 Hz boost to about +4 dB and dropped the compressor (it pumped). This
  module uses IIR instead of linear-phase FFT for lower latency and adds the
  60 Hz high-pass and 0.3 stereo width from the other community presets.
- `General Clarity`: github.com/kchimbodza/easyeffects-fw13pro-presets
  (GPL-3.0), fetched at a pinned commit, not vendored.
- Not used: Framework's official `fw13-easy-effects.json`
  (FrameworkComputer/linux-docs) and cab404/framework-dsp — their impulse
  response was measured on the older, downward-firing Framework 13 speakers.

## Tuning

Loudness: the full-depth measured curve cuts the drivers' efficient
0.5–4 kHz range by up to 18 dB, which left vocals ~21 dB down and the
speakers too quiet even at maximum volume. `cutDepth` (0.5) scales the cuts
above 200 Hz; bass bands keep their measured gain. Raise loudness with
`cutDepth`, not the limiter: a biquad model of the chain puts bass peaks only
~2 dB past the limiter threshold at +4 dB limiter input, versus ~5 dB at
upstream's +8 dB, while vocals come out ~12 dB louder than at full depth.

Presets are read-only Nix store symlinks, so the GUI cannot save over them.
Tune by saving under a new name in the GUI, listen, then copy the values into
`framework-13-pro.nix` and delete the scratch preset. Keep the EQ input gain at
least as low as the largest boost so the limiter is not doing all the work.

## Deployment and checks

```bash
nix eval --impure --file tests/easyeffects/framework-presets.nix   # true
sudo nixos-rebuild switch --flake .#framework
journalctl --user -u easyeffects -b | grep -i autoload
easyeffects -a output     # FW13 Pro Speakers on speakers, Flat with headphones
```

The `settings` keys are written by `ExecStartPre`, so they take effect when
the EasyEffects user service restarts (the switch restarts it when they change).
