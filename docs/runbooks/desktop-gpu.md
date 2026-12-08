# Desktop GPU: Intel display and compute, discrete AMD available

## Intended roles

| Stage | Desktop / games / display cables | Local LLM compute |
| --- | --- | --- |
| Current Desktop configuration | Intel Arc Pro B70, DP-3 | Intel Arc Pro B70 (pinned native DFlash2) |
| Optional future cable move | Already installed RX 9060 XT | Intel Arc Pro B70 |

Before the first migration reboot, `vulkaninfo --summary` with per-process
`DRI_PRIME='<vendor>:<device>!'` enumerated the B70 (`8086:e223`, Intel Mesa),
RX 9060 XT (`1002:7590`, RADV GFX1200) and Ryzen iGPU (`1002:164e`, RADV).
This was the installer kernel/userspace; repeat after applying the Desktop
runtime and after changing kernels. Enumeration does not test games or inference.

The Ryzen 7 7800X3D also has an AMD integrated GPU. Identify each GPU by PCI
address/device ID, rather than assuming `card0`, `renderD128`, or `DRI_PRIME=1`
always means the same card.

`hosts/desktop/default.nix` owns the host-specific GPU configuration:

- Early KMS with `xe` and `amdgpu`, plus redistributable firmware.
- Mesa OpenGL/Vulkan for Intel and AMD, including 32-bit Steam/Wine support.
- Intel VA-API (64/32-bit) and oneVPL video acceleration.
- Intel OpenCL and Level Zero drivers for compute. Vulkan compute uses Mesa.
- `hyjing` in `render` for compute access without an active graphical session.

Application packages still need the appropriate backend: Vulkan, or a compatible
SYCL/Level Zero/OpenCL build. Installing the driver does not turn a CPU-only LLM
package into a GPU-enabled one. This configuration prepares those runtimes;
model weights and the inference application are selected separately.

## Desktop LocalLLM

`hosts/desktop/default.nix` enables the native module from the LocalLLM
input pinned in `flake.nix`. It serves text with Qwen4 and DFlash2 on the
Arc Pro B70 and listens only on `127.0.0.1:8080`. It is not exposed to the LAN
or tailnet, is not enabled on Framework, and does not configure OpenCode.
This replaces the old no-local-inference state on Desktop, not the removal
of Ollama or llama-prism.

The module expects the pinned model snapshots under `/var/lib/localllm/models`
and a working B70 render node. It does not download models at startup. Use
the README from the pinned LocalLLM input for snapshot staging and inference
verification. While `localllm.service` is active, its sleep inhibitor can
block suspend even with no requests.

After deployment, verify on Desktop:

```sh
systemctl is-active localllm.service
ss -ltn '( sport = :8080 )'              # Expect 127.0.0.1:8080 only.
curl --fail http://127.0.0.1:8080/health
systemd-inhibit --list                  # Look for LocalLLM's sleep inhibitor.
```

## Deploy and verify Intel

Apply on **desktop**; its cached Zen 4 kernel includes both `xe` and `amdgpu`:

```sh
nix flake check --no-build
sudo nixos-rebuild boot --flake '.#desktop'
sudo reboot
```

After reboot, the new initrd and group membership are active. The diagnostic
commands below are installed on desktop:

```sh
lspci -Dnnk -d ::03xx
ls -l /dev/dri/by-path/
id -nG
vulkaninfo --summary
clinfo --list
```

Expected: B70 bound to `xe`, the Ryzen GPU (and later RX 9060 XT) bound to
`amdgpu`, `render` in the user's groups, and an Intel GPU in both Vulkan and
OpenCL output. On 2026-10-11, the B70 was `8086:e223` at `0000:03:00.0`.
Recheck its address after changing PCIe hardware.

```sh
# Select the B70 only for this Vulkan process; quote the trailing '!'.
env DRI_PRIME='8086:e223!' vulkaninfo --summary

# Substitute the B70's current by-path render node if its address changed.
vainfo --display drm --device /dev/dri/by-path/pci-0000:03:00.0-render
```

`vainfo` should load Intel's `iHD` driver and report decode/encode profiles.
The pinned stack was probed successfully with kernel 7.2.9, Mesa 26.2.4,
intel-media-driver 26.2.4 and intel-compute-runtime 26.31.39395.13. These
enumeration probes establish driver availability, not LLM throughput or game
compatibility.

### Level Zero packaging workaround

The pinned nixpkgs compute runtime adds the Intel graphics compiler's library
path to OpenCL, but omits it from `libze_intel_gpu.so.1`. On B70, `zeInit(1)`
then aborts at `command_stream_receiver.cpp:1205`: the compiler libraries
`libigc.so.2` / `libigdfcl.so.2` cannot be found, leaving the preemption buffer
size zero. Adding the compiler directory to the process's library path made
the same probe pass, confirming the missing search path.

The desktop-local `intelComputeRuntime` package fixes the Level Zero driver's
RPATH and redirects its SONAME symlink to the patched library. It reuses the
cached upstream package and preserves its OpenCL driver. No global
`LD_LIBRARY_PATH` is needed. Remove this wrapper once the upstream package
fixes the Level Zero RPATH, and rerun this probe **after deploying**:

```sh
nix shell '.#nixosConfigurations.desktop.pkgs.python3' --command python3 -c \
  'import ctypes, sys; z = ctypes.CDLL(sys.argv[1]); r = z.zeInit(1); print("zeInit:", hex(r)); assert r == 0' \
  "$(nix build --no-link --print-out-paths '.#nixosConfigurations.desktop.pkgs.level-zero')/lib/libze_loader.so.1"
```

The patched driver passed initialization and enumerated one GPU on desktop.
This hardware probe is outside the sandboxed, evaluated-configuration flake
check; repeat it when updating the compute runtime or removing the workaround.

### Choose an LLM backend

For a **Vulkan-enabled** LLM application, prefix its command with
`env DRI_PRIME='8086:e223!'` to expose only the Intel GPU. Use the application's
own GPU/offload options as well. For SYCL applications, an application-local
`ONEAPI_DEVICE_SELECTOR=level_zero:gpu` selects the Level Zero GPU backend;
verify the selected device in that application's output. `DRI_PRIME` does not
select OpenCL or Level Zero devices.

## Refresh rate after changing GPUs or connectors

On the B70 migration, the KTC H24T27 moved from `DP-1` to `DP-3`. The old
connector-bound rule stopped matching, so niri selected the monitor's preferred
59.951 Hz mode instead of the configured 100.001 Hz. On a fresh Desktop
checkout, Home Manager seeds `cfg/layout.kdl` under `niriRepoPath` from
`hosts/desktop/niri-layout.kdl` only when absent. The copy remains editable;
existing files and symlinks are preserved. Desktop's local, ignored
`modules/niri/niri/cfg/layout.kdl` now matches the monitor identity:

```kdl
output "Shenzhen KTC Technology Group H24T27 0x00000001" {
    mode "2560x1440@100.001"
    scale 1.25
    variable-refresh-rate
}
```

Use the make/model/serial identity printed by `niri msg outputs` when changing
monitor rules. Run `niri validate` and inspect `niri msg outputs` again after
live reload: verify the **current** mode, scale and VRR, not just the available
modes list. This fix restored 100.001 Hz, scale 1.25 and VRR on desktop without
a session restart. Keep the rule in the host-local layout when moving the
display cable to the RX 9060 XT.

## Monitor Intel and AMD GPUs

Desktop includes `nvtop` (upstream replaced `nvtopPackages.full` with it); run
`nvtop` for the interactive GPU view or `nvtop --snapshot` for JSON metrics. It
supports all GPU families, including Intel and AMD and the later OCuLink
arrangement. On B70, the ordinary user
can read utilization, VRAM usage, temperature, power and per-process GPU usage.

The pinned btop 1.4.7 has GPU support enabled, but its Intel collector hard-codes
the `i915` PMU and expects its `*-busy` counters. B70 exposes `xe` counters, so
btop logs `Failed to find Intel GPU engines, Intel GPUs will not be detected`.
Selecting Intel explicitly in btop reproduces the same failure. This is a
btop backend limitation, not a missing display/compute driver or a GPU-display
toggle. Use nvtop for this GPU; changing btop's permissions cannot make the
absent i915 counters appear.

## Move display/games to the RX 9060 XT

1. Power down desktop and the external GPU supply before attaching the PCIe →
   OCuLink adapter and RX 9060 XT. Treat this as a cold-plug PCIe connection;
   live removal is not part of this setup.
2. Connect the monitors to the **RX 9060 XT**, power the external GPU before
   booting desktop, and check `lspci -Dnnk -d ::03xx`. The RX must appear with
   `Kernel driver in use: amdgpu`; no Thunderbolt authorization is involved.
3. Identify the RX's `/dev/dri/by-path/pci-…-render` node. It is distinct from
   the Ryzen integrated GPU, even though both use `amdgpu`.
4. Make niri render on that RX node. In desktop's local, gitignored
   `modules/niri/niri/cfg/layout.kdl`, merge this into a top-level `debug` block,
   replacing the placeholder with the actual RX PCI address:

   ```kdl
   debug {
       render-drm-device "/dev/dri/by-path/pci-0000:BB:DD.F-render"
   }
   ```

   Run `niri validate`, then log out and back in: GPU selection is a startup
   decision. Check `journalctl --user -b -u niri.service` for the selected
   render device and `niri msg outputs` for the monitor outputs. This debug
   option is niri-version-sensitive; consult the upstream reference below
   after upgrades. Remove the pin before booting without the external GPU.
5. Check `vulkaninfo --summary` and each game's renderer. If a game selects
   Intel or the integrated AMD GPU, select the RX per application using its
   PCI address. For example, if `lspci` reports `0000:0b:00.0`, use Steam launch
   options `DRI_PRIME='pci-0000_0b_00_0!' %command%` for a Vulkan/Proton game.
   For OpenGL, omit `!`. The example address is not a configured RX address.
6. Keep Intel available to the LLM application using the per-process selection
   described above. Moving the display cable alone does not reserve Intel's
   VRAM: check the application's device selection and niri's renderer.

Keep driver/GPU selectors per application, rather than in global session
variables: `LIBVA_DRIVER_NAME=iHD` would interfere with AMD video acceleration,
and a global `DRI_PRIME`/Vulkan ICD override would redirect unrelated games or
compute jobs. Both kernel drivers remain available across both stages.

## Checks and references

The desktop configuration is the place to inspect: driver/runtime dependencies,
headless render access and the absence of global GPU overrides are all visible
there. Physical OCuLink enumeration, display routing and application
acceleration must be verified on the connected hardware.

- [Mesa GPU selection (`DRI_PRIME`)](https://docs.mesa3d.org/envvars.html#envvar-DRI_PRIME)
- [niri `render-drm-device`](https://niri-wm.github.io/niri/Configuration%3A-Debug-Options.html#render-drm-device)
- [Intel compute runtime (OpenCL / Level Zero)](https://github.com/intel/compute-runtime)
