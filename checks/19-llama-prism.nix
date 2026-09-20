{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hostList = lib.attrValues hosts;
  enabled = builtins.filter (h: h.config.services.llama-prism.enable) hostList;
  pinnedRev = "9a9394a895b96003ca842a6041cb28ac49a108f7";
  hostOk = host: let
    name = host.config.networking.hostName;
    cfg = host.config.services.llama-prism;
    execStart = host.config.systemd.services.llama-prism.serviceConfig.ExecStart;
  in
    lib.assertMsg (cfg.host == mesh.hosts.${name}.tailnetIP)
    "${name}: llama-prism must bind the declaring host's tailnet IP"
    && lib.assertMsg (cfg.port == mesh.ports.llamaPrism)
    "${name}: llama-prism port diverged from the mesh declaration"
    && lib.assertMsg (builtins.elem cfg.port host.config.securityExposure.tailnetTCPPorts)
    "${name}: llama-prism port is missing from the tailnet exposure table"
    && lib.assertMsg (cfg.package.owner == "PrismML-Eng" && cfg.package.repo == "llama.cpp" && cfg.package.rev == pinnedRev)
    "${name}: llama-prism must stay on the pinned PrismML fork (stock llama.cpp cannot load PQ2_0)"
    && lib.assertMsg (lib.hasPrefix "/home/hyjing/models/" cfg.model && lib.hasSuffix "Ternary-Bonsai-2-27B-PQ2_0.gguf" cfg.model)
    "${name}: llama-prism must serve the PQ2_0 pack from ~/models, never the store or the repo"
    && lib.assertMsg (cfg.gpuLayers == 99 && cfg.flashAttention)
    "${name}: llama-prism must keep every layer on the GPU with flash attention"
    && lib.assertMsg (builtins.isString execStart && lib.hasPrefix "${cfg.package}/bin/llama-server " execStart)
    "${name}: llama-prism ExecStart must be one escaped command line (a list becomes multiple ExecStart= lines, which systemd rejects)"
    && lib.assertMsg (cfg.kvCacheType == "q4_0" && cfg.contextLength == 262144)
    "${name}: llama-prism long-context decision (q4_0 KV at 262144) was changed";
  ok =
    lib.assertMsg (builtins.length enabled == 1 && (lib.head enabled).config.networking.hostName == "desktop")
    "llama-prism must be enabled on desktop only"
    && builtins.all hostOk enabled;
in
  c.runCheck "19-llama-prism" ok
