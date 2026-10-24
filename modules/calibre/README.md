# Calibre runtime speechd wiring

`calibre.nix` installs Calibre through the shared Home Manager configuration.
The two temporary nixpkgs backports that previously lived here have been
retired: the locked nixpkgs now carries the upstream pyopenjtalk-plus Cython
fix ([nixpkgs #576063](https://github.com/NixOS/nixpkgs/pull/576063)) and the
speechd native-build-input fix
([nixpkgs #576062](https://github.com/NixOS/nixpkgs/pull/576062)). Piper uses
its upstream Python packages again, and the retirement assertions and
`checks/31-calibre-backports.nix` were removed with the backports.

One local runtime fix remains. Calibre's launch wrappers do not expose
`speechd` from the Python environment, so `calibre.nix`:

- builds `speechd-minimal` against Calibre's `python314Packages`;
- appends the installed `speechd` module to Calibre's `PYTHONPATH`;
- verifies the installed `calibre-debug` can import
  `speechd.client.SSIPClient` with the inherited `PYTHONPATH` removed.

This is still required with the current lock: unmodified upstream Calibre
fails that import with `ModuleNotFoundError: No module named 'speechd'`.

## Verification

```sh
nix flake check --no-build
nix build '.#nixosConfigurations.desktop.config.system.build.toplevel' --no-link
```

The build runs Calibre's test suites, including its speech-dispatcher test,
and the installed-package import check above.

## Removal

Once the installed `calibre-debug` can import `speechd.client.SSIPClient`
without a supplied `PYTHONPATH`, restore `calibre` to
`modules/home/common.nix`'s package list, remove its import of this module,
and delete this directory.

The commands below select **unmodified** upstream Calibre, bypassing the local
wrapper so cleanup can be verified:

```sh
nix build '.#nixosConfigurations.desktop.pkgs.calibre' --no-link
nix shell '.#nixosConfigurations.desktop.pkgs.calibre' \
  -c env -u PYTHONPATH calibre-debug -c 'from speechd.client import SSIPClient'
```
