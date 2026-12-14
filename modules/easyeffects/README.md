# EasyEffects

`easyeffects.nix` (both hosts) only enables the Home Manager service. The
Framework host also imports `framework-13-pro.nix`, which declares speaker
presets for the Framework Laptop 13 Pro (Intel Core Ultra Series 3, Realtek
ALC285, side-firing speakers). The desktop has no declared presets.

## What the Framework gets

| Preset | Loaded when | Chain |
|---|---|---|
| `FW13 Pro Speakers` | `Speakers` route (autoload) | 60 Hz Butterworth x4 high-pass → 10-band IIR EQ (measured curve, cuts above 200 Hz at half depth, 119 Hz boost dropped, input −9 dB) → loudness ISO226-2023 → stereo base 0.3 → limiter (+4 dB in, −1 dB threshold) |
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
  module uses IIR instead of linear-phase FFT for lower latency, adds a 60 Hz
  high-pass and 0.3 stereo width, and re-stages the gain (see Tuning).
- `General Clarity`: github.com/kchimbodza/easyeffects-fw13pro-presets
  (GPL-3.0), fetched at a pinned commit, not vendored.
- Not used: Framework's official `fw13-easy-effects.json`
  (FrameworkComputer/linux-docs) and cab404/framework-dsp — their impulse
  response was measured on the older, downward-firing Framework 13 speakers.

## Tuning

Measure, don't model. `scripts/easyeffects-measure.py [freq ...]` plays
quiet sine tones through the loaded preset with the speakers at 5% and prints
the gain per frequency relative to no processing (`Flat` reads 0.0 dB; set
`LEVEL=-3` to see the limiter ceiling). Calculated curves missed both
problems found this way:

- The community `RLC (BT)` x16 high-pass "at 60 Hz" measured −43 dB at
  100 Hz and −8 dB at 250 Hz, stripping voice fundamentals. Butterworth
  (`BWC (BT)`) x4 measures −3 dB at 60 Hz and flat from 80 Hz.
- With EQ input −19 dB the whole chain sat 8–11 dB below unity across
  0.5–3 kHz: speech was barely audible at full volume. EQ input −9 dB with the
  119 Hz boost dropped measures about +1 to +2.4 dB at 0.5–3 kHz (−1 dB at
  2 kHz), +5 to +6 dB at 100–150 Hz and +8 dB at 8 kHz; full-scale input
  stops at the −1 dBFS ceiling.

`cutDepth` (0.5) scales the measured cuts above 200 Hz. The deep cuts sit in
the drivers' most efficient range, so a larger value makes the speakers
flatter but quieter. Re-measure after any change: a speech band below about
0 dB is quieter than EasyEffects off.

Presets are read-only Nix store symlinks, so the GUI cannot save over them.
Tune by saving under a new name in the GUI, listen, then copy the values into
`framework-13-pro.nix` and delete the scratch preset.

## Deployment and checks

```bash
nix eval --impure --file tests/easyeffects/framework-presets.nix   # true
sudo nixos-rebuild switch --flake .#framework
journalctl --user -u easyeffects -b | grep -i autoload
easyeffects -a output     # FW13 Pro Speakers on speakers, Flat with headphones
```

The `settings` keys are written by `ExecStartPre`, so they take effect when
the EasyEffects user service restarts (the switch restarts it when they change).
