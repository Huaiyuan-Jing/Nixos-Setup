# modules/hermes/hermes.nix
# Hermes Agent (Nous Research) — user-level CLI, shared by both hosts.
#
# The upstream flake ships an official Home Manager module, so we import it
# instead of repackaging. The gateway/backend services and the Electron desktop
# app are pinned off: this is a CLI-only install.
#
# `services.hermes-agent.enable` is on so Nix owns ~/.hermes/config.yaml: the
# module merges `settings` into the file on each activation instead of
# symlinking it, so runtime saves keep working. That also sets HERMES_MANAGED,
# which makes `hermes model` / `hermes setup` / TUI config edits refuse until a
# rebuild — every provider is declared here rather than configured natively.
#
# The default model is served by the desktop's Ollama, bound to the desktop's
# tailnet IP (checks/05-ollama.nix allows at most one Ollama host). Both hosts
# reach it through the tailnet; the IP and port come from the mesh declaration
# so a renumbering is one edit. Ollama's OpenAI-compatible endpoint needs no
# credential, so nothing secret belongs in this file.
#
# The package stays at the upstream default (`full`, web dashboard + TUI and
# the portable provider groups). Those pre-bundled groups are what let hermes
# lazy-install integrations at runtime, which would otherwise fail against the
# read-only /nix/store — so `packages.minimal` is not a drop-in swap.
{inputs, ...}: let
  mesh = import ../mesh/mesh.nix;
  ollamaBaseUrl = "http://${mesh.hosts.desktop.tailnetIP}:${toString mesh.ports.ollama}/v1";
in {
  imports = [inputs.hermes-agent.homeManagerModules.default];

  programs.hermes-agent = {
    enable = true;
    desktop.enable = false;
  };

  services.hermes-agent = {
    enable = true;
    gateway.enable = false;
    backend.mode = "none";
    settings.model = {
      default = "qwen3.6-35B-LynnStyle-128k:latest";
      provider = "custom";
      base_url = ollamaBaseUrl;
    };
  };
}
