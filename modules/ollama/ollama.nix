# modules/ollama/ollama.nix
# Desktop-only local model endpoint (ADR 0012): Ollama serves the
# Qwen3.6-35B-A3B-DSV4Pro Q3 LynnStyle pack on the RX 9060 XT (gfx1200),
# loopback-only, GPU-resident, with flash attention and an f16 KV cache so the
# pinned context fits in 16 GiB of VRAM. The GGUF is runtime state (14.28 GB),
# never part of the Nix store: a one-shot loader downloads it into a private
# cache, verifies the pinned SHA-256, imports it with a pinned Modelfile and
# deletes the file; the blob then lives in ollama's models dir.
# See docs/adr/0012-local-ollama-desktop.md.
{
  config,
  lib,
  pkgs,
  ...
}: let
  modelName = "qwen3.6-35b-a3b-q3";
  modelFilename = "Qwen3.6-35B-A3B-DSV4Pro-SFT-GPT56Sol-RL-Agent-LynnStyle-Q3_16G-LynnStyle-imatrix.gguf";
  modelUrl = "https://huggingface.co/nerkyor/Qwen3.6-35B-A3B-DSV4Pro-SFT-GPT56Sol-RL-Agent-GGUF/resolve/main/${modelFilename}";
  modelSha256 = "eb891f23179f0ebe087ac62809d303a02d17e3d71d9aa105d73d90b128e68823";
  contextLength = 65536;
in {
  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm;
    host = "127.0.0.1";
    port = 11434;
    openFirewall = false;
    environmentVariables = {
      OLLAMA_FLASH_ATTENTION = "1";
      # f16 beat q8_0/q4_0 KV at long context on ROCm (43-61 tok/s vs 33/21
      # at 63K filled, measured 2026-09-22) and is the full-precision default.
      OLLAMA_KV_CACHE_TYPE = "f16";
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

  # Import the GGUF once: download to a private cache dir, verify the pinned
  # digest, then ollama create with the pinned Modelfile. Re-runs are no-ops
  # once the model exists; a failed run retries with bounded backoff.
  systemd.services.ollama-model-import = {
    description = "Import the Qwen3.6-35B-A3B Q3 model into ollama";
    wantedBy = ["multi-user.target" "ollama.service"];
    wants = ["network-online.target"];
    after = ["ollama.service" "network-online.target"];
    bindsTo = ["ollama.service"];
    path = [pkgs.coreutils pkgs.curl config.services.ollama.package];
    environment.OLLAMA_HOST = config.systemd.services.ollama.environment.OLLAMA_HOST;
    serviceConfig = {
      Type = "exec";
      DynamicUser = true;
      CacheDirectory = "ollama-model";
      Restart = "on-failure";
      RestartSec = "10s";
      RestartMaxDelaySec = "2h";
      RestartSteps = 10;
    };
    script = ''
      set -euo pipefail

      export HOME="$CACHE_DIRECTORY"
      model="${modelName}"
      src="$CACHE_DIRECTORY/model.gguf"

      # ollama.service is Type=exec, so it may not accept requests yet.
      ready=""
      for _ in $(seq 1 150); do
        if ollama list >/dev/null 2>&1; then
          ready=1
          break
        fi
        sleep 2
      done
      if [ -z "$ready" ]; then
        echo "ollama server did not become ready in time" >&2
        exit 1
      fi

      if ollama show "$model" >/dev/null 2>&1; then
        current_num_ctx=$(ollama show "$model" --parameters 2>/dev/null | sed -n 's/^num_ctx[[:space:]]*//p')
        if [ "$current_num_ctx" = "${toString contextLength}" ]; then
          echo "model $model already imported"
          exit 0
        fi
        echo "re-importing $model: num_ctx $current_num_ctx -> ${toString contextLength}"
        ollama rm "$model"
      fi

      # A run that dies mid-download starts over on its next attempt.
      rm -f "$src"
      curl -L --fail --retry 5 --retry-delay 5 --connect-timeout 30 -o "$src" "${modelUrl}"
      echo "${modelSha256}  $src" | sha256sum -c -

      cat > "$CACHE_DIRECTORY/Modelfile" <<EOF
      FROM $src
      PARAMETER num_ctx ${toString contextLength}
      EOF

      ollama create "$model" -f "$CACHE_DIRECTORY/Modelfile"

      rm -f "$src" "$CACHE_DIRECTORY/Modelfile"
    '';
  };
}
