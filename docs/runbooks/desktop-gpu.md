# Desktop GPU and LocalLLM

Identify GPUs by PCI ID, not `card0`, render-node number or enumeration order.
After a driver/kernel change and reboot, check:

```sh
lspci -Dnnk -d ::03xx
ls -l /dev/dri/by-path/
id -nG
vulkaninfo --summary
clinfo --list
env DRI_PRIME='8086:e223!' vulkaninfo --summary
```

Expect Intel B70 (`xe`), AMD GPUs (`amdgpu`) and `render` group membership.
Test `vainfo --display drm --device <B70-render-path>` for `iHD`. Use
`nvtop` for utilization: tools expecting `i915` counters can miss `xe`.
Choose the GPU per process. `DRI_PRIME` selects Mesa devices, not SYCL;
use `ONEAPI_DEVICE_SELECTOR=level_zero:gpu` for a compatible SYCL build.

## Check rendering before pinning a GPU

Match the connected connector, Niri's primary render node and the active
client's PCI address using `/dev/dri/by-path/`. Niri can open every card;
look for **increasing** engine counters during redraws, not just open FDs.

```sh
grep -H '^connected$' /sys/class/drm/card*-*/status
journalctl --user -b -u niri.service | grep 'using as the render node'
niri msg outputs
# Substitute the renderer PID (the GPU process for Chromium-based apps).
grep -HE '^drm-(pdev|engine-)' /proc/PID/fdinfo/*
```

For a short FIFO pacing check, run this in a visible workspace. It opens
one temporary window. At fixed 100 Hz expect about 10 ms between submissions;
compare with the actual mode and VRR state. This measures Wayland commits,
not scanout or game frame times. Only trace the test client.

```sh
python3 - <<'PY'
import datetime, os, statistics, subprocess
run = subprocess.run(
    ["vkcube", "--wsi", "wayland", "--present_mode", "2", "--c", "320"],
    env=dict(os.environ, WAYLAND_DEBUG="client"), text=True,
    capture_output=True, check=True, timeout=30,
)
lines = run.stderr.splitlines()
print(next(line for line in lines if "Selected GPU" in line))
times = [datetime.datetime.strptime(line[1:line.index("]")], "%H:%M:%S.%f")
         for line in lines if "wl_surface" in line and ".commit()" in line]
gaps = sorted((b-a).total_seconds()*1000 for a,b in zip(times[20:], times[21:]))
assert len(gaps) >= 290 and gaps[0] >= 0, "incomplete trace or clock rollover"
print("median/p95/max ms:", statistics.median(gaps), gaps[int(.95*len(gaps))], gaps[-1])
PY
```

## Level Zero

The B70 needs the Intel graphics compiler in the Level Zero driver's RPATH.
Before retiring the `intelComputeRuntime` workaround, check the upstream
driver and repeat this probe on the deployed host. OpenCL alone can succeed
while `zeInit` fails.

```sh
nix shell '.#nixosConfigurations.desktop.pkgs.python3' --command python3 -c \
  'import ctypes, sys; z = ctypes.CDLL(sys.argv[1]); r = z.zeInit(1); print("zeInit:", hex(r)); assert r == 0' \
  "$(nix build --no-link --print-out-paths '.#nixosConfigurations.desktop.pkgs.level-zero')/lib/libze_loader.so.1"
```

## LocalLLM

Desktop uses a vendored copy of `LocalLLM/nixos/swift.nix` in
`hosts/desktop/localllm-swift.nix`. Sync this file when updating LocalLLM.
Stage the two pinned Swift and DFlash2 snapshots under `/var/lib/localllm/models`
and load the verified GRIMOIRE 1.10.30 archive into **system** Podman using
the LocalLLM README. Startup is offline. PLE stays on SSD, and the container
has a 16 GiB memory limit with no swap. Test inference separately.

```sh
systemctl is-active localllm.service
ss -ltn '( sport = :8080 )'  # 127.0.0.1 only
curl --fail http://127.0.0.1:8080/v1/models  # swift128-stagewin, dflash2, 4 slots
sudo podman stats --no-stream localllm-swift
systemd-inhibit --list       # The service can block suspend even while idle.
```

## Moving display and games to the RX 9060 XT

1. Cold-plug OCuLink only: shut down desktop and the external supply before
   connecting. Attach displays to the RX and power it before starting desktop.
2. Distinguish the RX (`1002:7590`) from the Ryzen iGPU (`1002:164e`).
   If necessary, set `render-drm-device "/dev/dri/by-path/pci-…-render"`
   in a top-level `debug` block in the local `cfg/layout.kdl` using the
   actual RX address. Remove the pin before booting without that GPU.
3. Run `niri validate`, log out and back in for renderer selection, and check
   `journalctl --user -b -u niri.service`. Match the display by make/model/serial
   from `niri msg outputs`; verify current refresh rate, scale and VRR after
   connector changes. Desktop seeds the layout only when absent.
4. Verify each game's renderer and the inference application's GPU separately.
   For Vulkan/Proton use `DRI_PRIME='1002:7590!' %command%` if needed; omit `!`
   for OpenGL. Avoid global device or VA-API overrides.
