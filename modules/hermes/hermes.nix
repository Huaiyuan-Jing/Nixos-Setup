# modules/hermes/hermes.nix
# Hermes Agent (Nous Research) — user-level CLI, shared by both hosts.
#
# The upstream flake ships an official Home Manager module, so we import it
# instead of repackaging. This is a CLI-only install for now
# (`programs.hermes-agent.enable`): the interactive `hermes` command with its
# state in ~/.hermes. The gateway/backend services
# (`services.hermes-agent.enable`) and the Electron desktop app are opt-in and
# deliberately left off until model/provider auth is configured natively with
# `hermes model`.
#
# The package stays at the upstream default (`full`, web dashboard + TUI and
# the portable provider groups). Those pre-bundled groups are what let hermes
# lazy-install integrations at runtime, which would otherwise fail against the
# read-only /nix/store — so `packages.minimal` is not a drop-in swap.
#
# No provider keys or other secrets live in this repo. Credentials stay in the
# runtime state under HERMES_HOME, the same native-auth rule opencode follows
# (ADR 0008).
{inputs, ...}: {
  imports = [inputs.hermes-agent.homeManagerModules.default];

  programs.hermes-agent.enable = true;
}
