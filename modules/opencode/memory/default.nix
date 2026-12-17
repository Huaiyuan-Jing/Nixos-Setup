{pkgs, ...}: let
  python = pkgs.python3.withPackages (p: [p.cryptography p.numpy p.onnxruntime p.tokenizers]);
  model = "https://huggingface.co/Xenova/paraphrase-multilingual-MiniLM-L12-v2/resolve/2c4055b12046f11709e9df2c122e59ffbdc2f900";
  weights = pkgs.fetchurl {
    name = "opencode-minilm.onnx";
    url = "${model}/onnx/model_quantized.onnx";
    hash = "sha256-ZvwA9fKa/K/zQJLhvdIACMo5GCZagvuWlaVR5RDMTrw=";
  };
  tokenizer = pkgs.fetchurl {
    name = "opencode-minilm-tokenizer.json";
    url = "${model}/tokenizer.json";
    hash = "sha256-tgtrQ0BqSL82OFJjFPPSMtlwWLyTRy/y3pMNQ2hvpEE=";
  };
  engine = pkgs.writeShellApplication {
    name = "memoryctl";
    runtimeInputs = [python pkgs.age];
    text = ''
      export MEMORY_MODEL=${weights}
      export MEMORY_TOKENIZER=${tokenizer}
      export OPENBLAS_NUM_THREADS=1
      exec python3 -B ${./engine}/engine.py "$@"
    '';
  };
in {
  home.packages = [engine];
  systemd.user.sockets.opencode-memory = {
    Unit.Description = "OpenCode local memory socket";
    Socket = {
      ListenStream = "%t/opencode-memory/engine.sock";
      SocketMode = "0600";
      DirectoryMode = "0700";
      RemoveOnStop = true;
    };
    Install.WantedBy = ["sockets.target"];
  };
  systemd.user.services.opencode-memory = {
    Unit = {
      Description = "OpenCode local memory";
      Requires = ["opencode-memory.socket"];
      After = ["opencode-memory.socket"];
    };
    Service = {
      ExecStart = "${engine}/bin/memoryctl serve";
      UMask = "0077";
      Restart = "on-failure";
    };
  };
  systemd.user.services.opencode-memory-maintenance = {
    Unit.Description = "Reconcile encrypted memory and consolidate local notes";
    Service = {
      Type = "oneshot";
      ExecStart = "${engine}/bin/memoryctl maintain";
      UMask = "0077";
    };
  };
  systemd.user.timers.opencode-memory-maintenance = {
    Unit.Description = "OpenCode memory maintenance";
    Timer = {
      OnStartupSec = "1min";
      OnUnitActiveSec = "1min";
      AccuracySec = "10s";
    };
    Install.WantedBy = ["timers.target"];
  };
}
