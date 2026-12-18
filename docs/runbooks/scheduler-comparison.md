# CachyOS 内核上的 CPU 调度器对比

## 原生调度与 sched_ext

[CachyOS 的默认内核配方](https://github.com/CachyOS/linux-cachyos/blob/876d316c708182d17e3264658df21aab3ff2d911/linux-cachyos/PKGBUILD#L15-L21)采用 EEVDF，另有 BORE 等变体。这里的「原生」指同一内核未加载 BPF 调度器时的公平调度类。[Linux EEVDF](https://docs.kernel.org/scheduler/sched-eevdf.html) 用 `lag` 衡量任务应得与已用 CPU 时间之差，在 `lag ≥ 0` 的任务中选择虚拟截止时间最早者。

[sched_ext](https://docs.kernel.org/scheduler/sched-ext.html) 是动态加载 BPF 调度器的框架。默认全量模式下，它接管普通、批处理、空闲和 `SCHED_EXT` 任务；部分模式只接管 `SCHED_EXT` 任务。卸载或出错时，内核将接管的任务交回公平调度类。内核侧的 `/sys/kernel/sched_ext/state` 和 `/sys/kernel/sched_ext/root/ops` 分别反映启用状态和当前调度器名称。

## scx 1.1.5 与 scx_loader 1.2.0

仓库在 [公共配置](../../modules/system/common.nix) 中声明 `scx_flash` + `Auto`。下表按 [loader 内置参数](https://github.com/sched-ext/scx-loader/blob/v1.2.0/crates/scx_loader/src/config.rs#L358-L393) 比较；自定义配置下，[`SchedulerModeArgs`](https://github.com/sched-ext/scx-loader/blob/v1.2.0/crates/scx_loader/README.md) 可查询各模式实际解析出的参数。

| 调度器 / loader 模式 | 启动参数 | 调度机制 |
| --- | --- | --- |
| BPFLand / Auto | `-m auto` | [每个 CPU 独立维护类似 EEVDF 的队列](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_bpfland/README.md#design)，按两次睡眠之间的运行时长估算请求，允许刚唤醒的任务预借虚拟时间。[`auto`](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_bpfland/src/main.rs#L88-L101) 根据系统电源配置选择 CPU 偏好。 |
| LAVD / Auto | `--autopilot --pinned-slice-us 500` | [LAVD](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_lavd/README.md#overview) 根据任务对延迟的敏感程度调整虚拟截止时间和时间片。[Autopilot](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_lavd/src/main.rs#L85-L101) 根据系统负载调整功耗模式和 CPU 偏好顺序；跟随系统电源配置的是 `--autopower`。 |
| LAVD / Gaming 或 LowLatency | `--performance --pinned-slice-us 500` | 使用相同的 LAVD 算法。[性能模式](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_lavd/src/main.rs#L407-L417) 关闭核心整合，所有 CPU 都在活跃集合中。 |
| Flash / Auto | 无附加参数 | [按权重累计虚拟运行时间](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_flash/src/bpf/main.bpf.c#L891-L895)，[共享队列按虚拟截止时间排序](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_flash/src/bpf/main.bpf.c#L666-L670)。[唤醒越频繁，睡眠期间可累积的优先额度上限越高](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_flash/src/bpf/main.bpf.c#L372-L405)。 |

两种 LAVD 模式的 `500` 都指某个 CPU 上有绑核任务运行时，该 CPU 上所有任务使用的时间片（微秒）。[直接启动 LAVD 的默认值是 5000 微秒](https://github.com/sched-ext/scx/blob/v1.1.5/scheds/rust/scx_lavd/src/main.rs#L191-L199)，因此单传 `--performance` 与 loader 的 Gaming 模式并不等价。

## 本机数据与建议

**共享默认值选 Flash Auto。** Desktop（7800X3D、RX 9060 XT、内核
7.3.9-cachyos）五轮轮换，共 25 次。Rust 1.99.1 全并发编译 112 个对象，
同时运行 100 Hz 无窗口 SuperTuxKart。耗时和延迟为五轮中位数，游戏指标
合并每组约 2500 帧。原生组关闭 sched_ext，未使用 `scx_eevdf`。

| 调度器 | 编译 s | 唤醒 P95 ms | Niri P95 ms | 1% Low FPS | 0.1% Low FPS | 帧时间 P99 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| LAVD Auto | 14.328 | 1.850 | 0.896 | 81.05 | 73.99 | 11.91 |
| BPFLand Auto | 14.379 | 0.064 | 0.131 | 63.68 | 43.28 | 13.48 |
| LAVD Gaming | 14.322 | 1.853 | 0.728 | 81.86 | 75.44 | 11.85 |
| Flash Auto | 14.418 | 0.890 | 0.216 | 87.44 | 81.28 | 11.04 |
| 原生 | 14.594 | 0.178 | 0.717 | 70.32 | 60.69 | 13.19 |

Flash 保留 LAVD Auto 的 99.4% 编译吞吐，Niri P95 降低 75.9%，1% Low
提升 7.9%。唤醒 P95 未达到 0.5 ms。BPFLand 的交互延迟更低，但游戏低帧
回退。外部负载有波动，0.1% Low 只覆盖最慢三帧。

### Desktop：Flash Auto 下的 Vulkan 提交间隔

Performance，2560×1440 @ 100.001 Hz，VRR 开启。五轮交替比较平铺
`vkcube` Wayland FIFO 单独运行和同时编译 112 个 Rust 1.99.1 对象
（`make -j16`）。每段同时采样唤醒与 Niri IPC；剔除外部 CPU 超过 12%
或提交频率低于 95 Hz 的样本。下表为分轮统计量的中位数，间隔数为合计。

| 场景 | 间隔数 | 提交 P95 ms | 提交 P99 ms | 唤醒 P95 ms | Niri P95 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| 仅渲染 | 2768 | 10.076 | 10.138 | 0.060 | 0.087 |
| 渲染 + 编译 | 7234 | 10.513 | 10.907 | 0.886 | 0.615 |

满载提交 P95 依次为 10.508、10.572、10.495、10.576、10.513 ms，
仅一轮达到 10.5 ms 目标。最长间隔 11.440 ms。另测一次浮窗为
10.504 ms，未纳入平铺统计。窗口失焦后曾观察到约 1 Hz 的提交频率，
不能由此推断屏幕熄灭。提交间隔不代表实际呈现或输入延迟。
满载时三项延迟均未达标；综合前述游戏低帧与编译吞吐，继续使用 Flash Auto。

### Framework 插电基线

Core Ultra 5 325、Mesa Intel Graphics (PTL)、7.3.9-cachyos，接电固定
Flash Auto。Rust 1.99.1 以 8 路编译 56 个对象，同时运行同一无窗口游戏。
两种电源模式分时各测五轮，未交替配对。下表是各轮指标的中位数，
未合并逐帧数据。工作量与 Desktop 不同，不能直接比较编译耗时。

| 电源模式 | 编译 s | 唤醒 P95 ms | Niri P95 ms | 帧数 | 1% Low FPS | 帧时间 P99 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Performance | 12.259 | 0.881 | 0.278 | 2496 | 90.00 | 10.87 |
| Balanced | 12.349 | 0.880 | 0.270 | 2497 | 90.20 | 10.86 |

插电优先使用 Balanced，保留默认并发。相对吞吐为 99.3%。Performance
五轮均达到 100°C，封装热节流计数 0 → 174；Balanced 从 56–62°C 开始，
三轮达到 100°C，计数 174 → 202。计数不是节流时长，不能据此推算节能
比例。PipeWire 采样未见错误。电池模式使用 Power Saver，按日常轻负载
评估续航，不外推插电结果。Framework 尚无其他调度器的实测对照。

另在 Balanced、内屏 2880×1920 @ 120 Hz、VRR 关闭时，以五轮交替顺序
比较 `vkcube` Wayland FIFO 空闲与编译期间的提交间隔。P95 中位数为
8.551 → 9.117 ms，P99 为 8.726 → 9.190 ms。满载 6380 个间隔中无
超过 12.5 ms 的样本；唤醒与 Niri P95 中位数分别为 0.880、0.892 ms，
均未达标。120 Hz 单帧预算为 8.33 ms，不能直接套用 100 Hz 验收线。

### 之前的 LAVD 编译并发对照

Desktop（7800X3D、RX 9060 XT）已完成六轮编译并发对照，覆盖三种策略的全部排列。
下表使用独立 Rust 1.100.1 编译 112 个对象，每个含 550 个生成函数，
同时运行[固定场景](performance.md#repeatable-game-checks)。时间和 P95
是各轮中位数，低帧合并各组逐帧数据计算。三组基准均以 LAVD Auto 为默认，
旧脚本未逐样本记录调度器，不能用于调度器间排名。

| 编译策略 | 耗时 s | 相对吞吐 | 唤醒 P95 ms | Niri P95 ms | 帧数 | 1% Low FPS | 0.1% Low FPS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 16 路 | 8.517 | 100% | 1.729 | 0.602 | 2997 | 79.56 | 76.09 |
| 14 路 | 8.594 | 99.1% | 0.695 | 0.456 | 2999 | 82.55 | 72.62 |
| 14 路，排除同核的 CPU 0、8 | 8.840 | 96.4% | 0.864 | 0.434 | 2999 | 81.80 | 75.06 |

14 路在六轮中都降低了唤醒 P95，Niri 三轮改善、一次持平，1% Low 五轮改善。
最低单轮相对吞吐为 94.8%。0.1% Low 略降，每组只取最慢三帧；
唤醒和 Niri 的中位数仍未达标。Desktop 优先按需使用 `-j14`，暂不把
固定线程数或亲和性写入共享配置。这组结论不能直接套用到 Flash。

在终端认证后，首次 16 路 Rust 1.99.1 对照中，LAVD / BPFLand 耗时
15.533 / 15.535 秒，唤醒 P95 为 1.738 / 0.067 ms，Niri P95 为
0.460 / 0.747 ms。恢复 LAVD 耗时约 3.7 秒，超过旧脚本的验证窗口。
这两个样本未保留逐帧数据，不纳入五轮排名。

## 如何完成调度器对照

在没有其他基准或开发负载的 Niri 终端中，从仓库根目录运行。`nix shell`
提供 Rust、GNU Make 和游戏工具。省略 `--compare` 可先跑一轮不切换的
基线。只在本机终端认证；脚本通过 sudo 验证权限并执行 scxctl 状态变更，
不以 root 运行构建或游戏。切换对整机有效。

```bash
nix shell '.#nixosConfigurations.desktop.pkgs.'{python3,rustc,gnumake,gamescope,mangohud,supertuxkart} \
  -c systemd-run --user --scope --quiet --unit=scheduler-bench-$$ \
  python3 -u scripts/scheduler-bench.py --compare
```

[脚本](../../scripts/scheduler-bench.py)以当前可用逻辑 CPU 数为并发，
固定每线程七个对象，五轮轮换起始顺序。每次检查调度器和外部负载；
每次最多等 90 秒寻找连续 5 秒的空闲窗口。`--compare` 在恢复前将有效
样本写入 `$XDG_RUNTIME_DIR/scheduler-bench.json`。中断后同一登录会话
重跑原命令即可续测；需重测时移走该文件。看到 `Saved 25/25` 和五行
汇总后才算完成，脚本会清除断点。保持功耗模式一致，勿跨版本比较耗时。
每个非默认样本结束后按 `/etc/scx_loader.toml` 恢复默认配置。若终端异常退出，运行
`sudo scxctl restore`，用 `scxctl get` 和
`cat /sys/kernel/sched_ext/root/ops` 确认。

先检查渲染器、功耗模式与编译器版本一致，再计算相对吞吐：
基线耗时中位数除以候选耗时中位数。要求吞吐 ≥90%、1% Low 不降、
唤醒和 Niri P95 分别 ≤0.5 和 ≤0.3 ms。候选还需单独复测
[100 Hz Vulkan 提交](desktop-gpu.md#check-rendering-before-pinning-a-gpu)
P95 ≤10.5 ms、音频错误、空闲功耗和 Framework 电池续航。
无窗口游戏不能测输入到显示延迟。

## Flash 激活与复测

手动 `switch` 后检查 `scxctl get` 和 `cat /sys/kernel/sched_ext/root/ops`，
应显示 Flash Auto 和 `flash_` 前缀。若 `/etc/scx_loader.toml` 已为
`scx_flash` 但仍运行 LAVD，执行 `sudo systemctl restart scx_loader.service`
后再次检查。临时回退：`sudo scxctl switch -s lavd -m auto`。

将上面命令的 `--compare` 换成 `--flash`，只对比 Auto、Gaming 和 PowerSave，
六轮覆盖三种模式的全部排列，共 18 个样本。Gaming 和 LowLatency 均为
`-m performance`，无需重复。用 `scxctl modes -s flash --show-args` 核对。
Framework 运行时将命令中的 `desktop` 换成 `framework`。

空闲功耗另测：固定电源配置、屏幕亮度与外设，分别用
`sudo scxctl switch -s flash -m auto` 和 `sudo scxctl switch -s lavd -m auto`
轮换五对。每次稳定两分钟后，运行 `python3 scripts/perf.py --sensors --runs 300`。
Framework 拔电后用电池放电功率，Desktop 用插座功率计，GPU 读数仅供参考。
最后执行 `sudo scxctl restore` 并确认 Flash Auto。
