# NixOS Setup

NixOS configuration for two machines (ThinkPad laptop and desktop PC), flake-based and modular, with a shared kernel policy and Syncthing-synced user data.

## Language

**Host**:
A machine registered in the setup, with its own declared configuration in the flake.
_Avoid_: machine, device, node

**Machine**:
A physical computer before it is registered; becomes a host once onboarded.
_Avoid_: device, unit

**Onboarding**:
The process of registering a new machine as a host, driven by a script running on the freshly installed machine.
_Avoid_: provisioning, setup

**Mesh declaration**:
The single declaration of per-host identity facts — tailnet IP and Syncthing device id — and shared service ports, consumed by every host.
_Avoid_: topology file, topology.json

**Kernel optimization policy**:
The rule that every machine runs a kernel compiled for the highest instruction-set level its own CPU supports, while keeping security mitigations enabled.
_Avoid_: optimized kernel, max kernel

**Userspace optimization**:
Rebuilding a curated set of CPU-bound user packages with `-O3 -march=native` — proposed in ADR-0005 and rejected after a probe showed no gain.
_Avoid_: optimized packages, userspace march

**March target**:
The CPU generation a kernel binary is compiled for — from generic, to a specific CPU family, to the exact build machine.
_Avoid_: optimization level, CPU target

**cachyOverride**:
The upstream package hook used to rebuild the cachyos kernel with different build settings.
_Avoid_: kernel override

**Self-built kernel**:
A kernel compiled on the machine that runs it; each machine gets binaries tuned for its own CPU.
_Avoid_: custom kernel, local kernel

**Cached kernel**:
A kernel fetched from a shared binary cache; tuning is generic and capped at the newest cached variant.
_Avoid_: prebuilt kernel

**Threat model**:
The attackers and leak scenarios the configuration defends against — scoped to network attackers and secret leakage.
_Avoid_: security posture, risk assessment

**Secret leakage**:
Credentials or private keys becoming readable by unintended parties, for example through public git history or unencrypted sync.
_Avoid_: data breach, credential exposure

**Tailnet-only service**:
A service reachable exclusively through Tailscale, with no listener or firewall exception on physical network interfaces.
_Avoid_: tailnet service, VPN-only service

**Ternary model server**:
The desktop's only model server: the PrismML llama.cpp fork serving the Ternary-Bonsai 2 27B `PQ2_0` pack, fully GPU-resident with a quantized KV cache at the model's maximum context, on its own tailnet-only port.
_Avoid_: llama-prism, local LLM, Bonsai service

**School VPN**:
The OpenConnect client connection to the university network (split tunnel), used on-demand to reach school VMs; credentials live in pass, never in the repo.
_Avoid_: campus VPN, UIUC VPN, university VPN

**Identity keypair**:
The single PGP keypair that represents the user's mail identity, shared across both hosts.
_Avoid_: personal GPG key, per-host key
