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
module, and delete this directory. Run the verification commands above again.

The patch list deduplicates the identical nixpkgs backport during the channel
transition; the Cython patch is restricted to the affected package version.
