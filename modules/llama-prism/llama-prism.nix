# modules/llama-prism/llama-prism.nix
# Serves Ternary-Bonsai 2 27B (PQ2_0) through PrismML's pinned llama.cpp fork.
# The model's low-bit kernels are not upstream, so this module owns its own
# package instead of using nixpkgs' llama-cpp. The server is API-only and
# coexists with ollama (which keeps 11434); tailnet exposure is declared in the
# host's securityExposure table, never opened here.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.llama-prism;
in {
  options.services.llama-prism = {
    enable = lib.mkEnableOption "the PrismML llama.cpp server for Ternary-Bonsai 2 27B (PQ2_0)";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../../pkgs/llama-prism.nix {};
      description = "PrismML llama.cpp build; stock llama.cpp cannot load PQ2_0.";
    };

    model = lib.mkOption {
      type = lib.types.str;
      description = ''
        Absolute path to the GGUF weights. Must be a plain string, not a
        `path`: interpolating a path would copy the multi-GB file into the
        store.
      '';
      example = "/home/hyjing/models/gguf/Ternary-Bonsai-2-27B-PQ2_0.gguf";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Bind address; the desktop sets its tailnet IP.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 11435;
      description = "Serve port, declared in the mesh and the exposure table.";
    };

    alias = lib.mkOption {
      type = lib.types.str;
      default = "ternary-bonsai-2-27b";
      description = "Model name advertised over the OpenAI-compatible API.";
    };

    contextLength = lib.mkOption {
      type = lib.types.int;
      default = 262144;
      description = "Context window in tokens; the model's maximum is 262144.";
    };

    kvCacheType = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum ["f16" "q8_0" "q4_0"]);
      default = "q4_0";
      description = ''
        KV cache quantization. q4_0 is ~18 KiB/token, which is what keeps the
        full 262k context inside the desktop's 16 GiB of VRAM.
      '';
    };

    gpuLayers = lib.mkOption {
      type = lib.types.int;
      default = 99;
      description = "Layers offloaded to the GPU; 99 means all.";
    };

    flashAttention = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Flash attention; required for a quantized KV cache.";
    };

    jinja = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use the GGUF's jinja chat template (native tool calling).";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "hyjing";
      description = "User the server runs as (must be able to read `model`).";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "users";
      description = "Primary group the server runs as.";
    };

    extraFlags = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Extra llama-server flags appended verbatim.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.model != "";
        message = "services.llama-prism.model must point at the GGUF weights.";
      }
      {
        assertion = cfg.flashAttention || cfg.kvCacheType == null || cfg.kvCacheType == "f16";
        message = "services.llama-prism: a quantized KV cache requires flash attention.";
      }
    ];

    environment.systemPackages = [cfg.package];

    systemd.services.llama-prism = {
      description = "PrismML llama.cpp server (Ternary-Bonsai 2 27B PQ2_0)";
      wantedBy = ["multi-user.target"];
      # The bind address is the tailnet IP, which tailscaled assigns after
      # login; retry until it is up, like the ollama unit does.
      after = ["network-online.target" "tailscaled.service"];
      wants = ["network-online.target" "tailscaled.service"];
      serviceConfig = {
        Type = "simple";
        User = cfg.user;
        Group = cfg.group;
        SupplementaryGroups = ["video" "render"];
        # One escaped command line: a list here renders as multiple
        # ExecStart= lines, which systemd rejects for Type=simple.
        ExecStart = lib.escapeShellArgs (
          [
            "${cfg.package}/bin/llama-server"
            "--model" cfg.model
            "--alias" cfg.alias
            "--host" cfg.host
            "--port" (toString cfg.port)
            "--n-gpu-layers" (toString cfg.gpuLayers)
          ]
          ++ lib.optionals cfg.flashAttention ["--flash-attn" "on"]
          ++ [
            "--ctx-size" (toString cfg.contextLength)
            "--temp" "1.0"
            "--top-p" "0.95"
            "--top-k" "20"
          ]
          ++ lib.optionals cfg.jinja ["--jinja"]
          ++ lib.optionals (cfg.kvCacheType != null) ["--cache-type-k" cfg.kvCacheType "--cache-type-v" cfg.kvCacheType]
          ++ cfg.extraFlags
        );
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  };
}
