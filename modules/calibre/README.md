# Calibre build backports

`calibre.nix` installs Calibre through the shared Home Manager configuration.
It temporarily backports two upstream fixes to nixpkgs `02c087f3fe67` so both
hosts can use the current lockfile and application updates:

- [nixpkgs #576063](https://github.com/NixOS/nixpkgs/pull/576063): patch
  `pyopenjtalk-plus` 0.4.1-post9's TypeError-message test for newer Cython.
  The test still checks the exception and recovery on the next valid call.
- [nixpkgs #576062](https://github.com/NixOS/nixpkgs/pull/576062): move Python
  into `speechd-minimal`'s native build inputs. With `strictDeps`, configure
  otherwise cannot find Python and silently omits the `speechd` Python module
  needed by Calibre.

Overrides are local to Calibre's dependency chain. Package tests and speech
support remain enabled. The Python interpreter matches Calibre's upstream
`python314Packages` selection.

Calibre's launch wrappers also add the installed `speechd` module to
`PYTHONPATH`: upstream currently exposes it only inside the build environment.
An installation check imports `speechd.client.SSIPClient` through the installed
`calibre-debug` executable with the inherited `PYTHONPATH` removed.

## Retirement gate

Home Manager assertions deliberately fail `nixos-rebuild` and
`nix flake check --no-build` when the **locked** nixpkgs:

- includes the known Cython fix (recognized by patch output or upstream commit
  URL, including renamed patches);
- changes pyopenjtalk-plus from 0.4.1-post9, requiring review of the new release;
- already supplies Python in speechd's native build inputs.

Each signal blocks independently and names the local override to clean up.
Remove that override and its associated assertion/test cases together. A new
version requires verification rather than being treated as proof of a fix.
`checks/31-calibre-backports.nix` exercises the current lock and simulated
upstream fixes, including partial arrival and simultaneous fixes.

## Verification

```sh
nix flake check --no-build
nix build '.#nixosConfigurations.desktop.config.system.build.toplevel' --no-link
```

The build runs the upstream pyopenjtalk-plus, Piper and Calibre test suites,
including Calibre's speech-dispatcher test.

## Removal

Once the locked nixpkgs includes both fixes and the installed `calibre-debug`
can import `speechd.client.SSIPClient` without a supplied `PYTHONPATH`, restore
`calibre` to `modules/home/common.nix`'s package list, remove its import of this
module, and delete this directory and `checks/31-calibre-backports.nix`.
Run the verification commands above again.

The runtime wrapper still needs an installed-package check before removal.
These commands select **unmodified** upstream Calibre, bypassing the Home
Manager assertions and local backports so cleanup can be verified:

```sh
nix build '.#nixosConfigurations.desktop.pkgs.calibre' --no-link
nix shell '.#nixosConfigurations.desktop.pkgs.calibre' \
  -c env -u PYTHONPATH calibre-debug -c 'from speechd.client import SSIPClient'
```
