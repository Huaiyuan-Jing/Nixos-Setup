# LibreWolf

Both hosts get LibreWolf from `modules/librewolf/librewolf.nix`, imported by
`modules/home/common.nix`. The module owns four things:

- the `librewolf` package and `BROWSER=librewolf` session variable,
- the LibreWolf MIME list (`librewolfUi.mimeTypes`) that `common.nix` consumes
  when it writes the single `mimeapps.list`,
- the declared UI scale (`librewolfUi.devPixelsPerPx`, `textScaleFactor`,
  `osZoomBehavior`, `uidensity`),
- `~/.config/librewolf/librewolf/librewolf.overrides.cfg`, the LibreWolf
  autoconfig override file that carries that scale.

Profile, bookmarks, extensions and the actual settings remain runtime state in
the per-host profile (`~/.config/librewolf/librewolf/<random>.default/`). That
directory name is random, so a declaratively placed `user.js` cannot target it;
the overrides file sits in the profile root instead, which is stable.

## Why `Ctrl+` does not fix a small UI

In Firefox-derived browsers `Ctrl+`/`Ctrl-` is **page zoom**: it scales web
content only. The browser chrome — tab strip, the vertical-tabs sidebar,
bookmarks toolbar, nav bar and menus — never follows it. Chrome size comes from
preferences, so "make the UI bigger" is a `librewolfUi` change, not a keystroke.

## What sizes the browser

Linux Firefox has **one** device pixel ratio per window; chrome and page content
share it. There is no pref that enlarges only the chrome (only `userChrome.css`
could, and that is deliberately not used here). The ratio is built from two
inputs:

1. **Compositor scale.** Niri renders the desktop at the output `scale`
   (desktop: `1.25` for 2560x1440 on the KTC H24T27, so logical 2048x1152;
   recorded in the host-local `modules/niri/niri/cfg/layout.kdl`). GTK
   applications scale by that factor.
2. **Firefox's system text scale.** `ui.textScaleFactor` (percent, 100 =
   upstream). With `browser.display.os-zoom-behavior = 1` (the upstream Linux
   default, declared explicitly by the module) this is applied as *proportional
   zoom* on top of the compositor scale.

So with the declared defaults:

```
Window Device Pixel Ratio = compositor scale x textScaleFactor / 100
desktop: 1.25 x 110/100 = 1.375
```

`about:support` therefore shows `1.375` on the desktop, and that is correct — not
a symptom of double scaling by niri. `layout.css.devPixelsPerPx = "-1.0"` means
"take the compositor scale"; a positive value would replace it instead.

The trade-off is explicit: the 10% is proportional, so **web pages are 10%
larger than in a 1.25-scale application too** (Helium, GTK apps). That is what
makes the chrome readable in the first place, since Firefox draws its chrome from
a ~96-DPI baseline (UI text around 11px) while the desktop's GTK font is
`Adwaita Sans 11` (≈14.7px at 96 DPI). If pages must stay at the compositor
baseline, set `textScaleFactor = 100` and accept the smaller chrome;
`osZoomBehavior = 2` scales only text, not content images. `uidensity = 0`
(normal) is still better than the previous compact (`1`), which shrank tab rows
and toolbar padding before any scaling at all.

## The overrides file

`librewolf.overrides.cfg` is LibreWolf's documented per-user autoconfig file
(<https://librewolf.net/docs/settings/>). On this XDG-based build it lives in
`$XDG_CONFIG_HOME/librewolf/librewolf/librewolf.overrides.cfg`, i.e. the profile
root. Home Manager writes it with `force = true`, so an existing file is
replaced on activation.

The module uses `pref(...)`, not `defaultPref(...)`. `defaultPref()` only sets a
default and loses against a `user_pref` already stored in the profile's
`prefs.js` (the desktop profile still had a stale
`layout.css.devPixelsPerPx = "1.15"`); `pref()` is applied on every start and
wins. A value equal to the built-in default (such as `-1.0`) is dropped from
`prefs.js` rather than stored, which is expected. All four prefs are written
from the declared options, so the override file — and `about:config` at
runtime — shows exactly what `librewolfUi` says.

Caveat: this path follows the XDG layout. A LibreWolf build using the legacy
`~/.librewolf` layout reads `~/.librewolf/librewolf.overrides.cfg` instead, and
the scale would silently stop applying. Check
`ls ~/.config/librewolf/librewolf/librewolf.overrides.cfg` after a LibreWolf
update that changes the profile layout.

## Tuning and verification

1. Change `librewolfUi.textScaleFactor` in 5-point steps (105–125 is the useful
   range on the desktop; 100 means "compositor baseline only"), rebuild,
   restart LibreWolf.
2. `about:support` → **Window Device Pixel Ratio** should read
   `1.25 x textScaleFactor / 100` on the desktop: `1.375` at 110, `1.25` at 100.
   If it reads exactly `1.0`, this LibreWolf build did not pick up the
   compositor's fractional scale: set `librewolfUi.devPixelsPerPx = "1.25"`
   explicitly instead of `"-1.0"`.
3. `about:config` should show the declared `ui.textScaleFactor`,
   `browser.display.os-zoom-behavior` and `browser.uidensity`. If a stale
   `layout.css.devPixelsPerPx` from an older manual tweak is still shown, Reset
   that row once; the `pref()` line re-applies on the next start.
4. Compare a LibreWolf tab label / bookmark label against Ghostty or a GTK
   application on the same screen now that both are on the same window ratio.
   The 110 default is a starting point, not a law.

To inspect the generated file without switching a host:
`nix eval --raw '.#nixosConfigurations.desktop.config.home-manager.users.hyjing.xdg.configFile."librewolf/librewolf/librewolf.overrides.cfg".text'`.
It is also `cat`-able at `~/.config/librewolf/librewolf/librewolf.overrides.cfg`
on a switched host.
