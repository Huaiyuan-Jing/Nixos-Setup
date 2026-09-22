# modules/ollama/ollama.nix
# Desktop-only local model endpoint (ADR 0012; tailnet exposure per ADR 0013):
# Ollama serves models on the RX 9060 XT (gfx1200), GPU-resident, with flash
# attention and an f16 KV cache so a 65,536-token context fits in 16 GiB of VRAM.
# It binds 0.0.0.0 so the desktop reaches it on loopback and other tailnet hosts
# reach it on 11434; the exposure table opens 11434 on tailscale0 only, so no
# physical interface accepts it. The model itself is runtime state, not
# configuration: import it once (see AGENTS.md) and ollama keeps the blob in its
# own store. The context comes from OLLAMA_CONTEXT_LENGTH because an imported
# model carries no num_ctx parameter.
# See docs/adr/0012-local-ollama-desktop.md and
# docs/adr/0013-tailnet-ollama-desktop.md.
{
  pkgs,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
  contextLength = 65536;
in {
  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm;
    host = "0.0.0.0";
    port = mesh.ports.ollama;
    openFirewall = false;
    environmentVariables = {
      OLLAMA_FLASH_ATTENTION = "1";
      # f16 beat q8_0/q4_0 KV at long context on ROCm (43-61 tok/s vs 33/21
      # at 63K filled, measured 2026-09-22) and is the full-precision default.
      OLLAMA_KV_CACHE_TYPE = "f16";
      # Default context for every model on this host; imported models carry no
      # num_ctx parameter, so this is what a plain `ollama run` uses.
      OLLAMA_CONTEXT_LENGTH = toString contextLength;
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_MAX_LOADED_MODELS = "1";
      OLLAMA_NO_CLOUD = "1";
      OLLAMA_KEEP_ALIVE = "5m";
    };
  };

  # A full-speed model load and a long generation must not starve the desktop
  # session: below-default CPU weight, above-default nice, and the model
  # unloads five minutes after the last request (OLLAMA_KEEP_ALIVE).
  systemd.services.ollama.serviceConfig = {
    Restart = "on-failure";
    RestartSec = "5s";
    Nice = 5;
    CPUWeight = 50;
  };
}
