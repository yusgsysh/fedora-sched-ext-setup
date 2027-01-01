# fedora-sched-ext-setup

一个用于 **Fedora Linux** 的 Claude Code / OpenCode Skill：无需更换内核，通过 **sched_ext（scx）BPF 调度器** 在 Fedora 官方内核上启用 `scx_lavd` / `scx_bpfland` 等调度器，并获得接近 CachyOS 的桌面响应体验。

- 不更换内核、不改 GRUB、不重建 NVIDIA akmod、不动 LUKS/btrfs。
- 使用 `scx_loader` 管理调度器：开机自启、支持运行时切换模式和调度器。
- 调度器加载失败时内核自动回退到原生 EEVDF，不影响开机。
- 分阶段、幂等脚本：`检测 → 安装 → 配置 → 验证 →（可选）回滚`。

## 背景

在 Fedora 上换用 CachyOS 内核的收益主要是 BORE 调度器 / full preemption 带来的响应性和 1% low 帧提升，但代价是需要处理 NVIDIA 驱动重编、initramfs 与 LUKS 重建、SELinux 策略和第三方内核维护。

Fedora 官方内核从 6.12 起已经启用 `CONFIG_SCHED_CLASS_EXT=y`，直接通过 `scx-scheds` + `scx_loader` 就能用上同一类 BPF 调度器，收益接近且风险低得多。

## 包含内容

- **`SKILL.md`**：Skill 定义（触发条件、前置要求、阶段说明、调度器选择、日常操作、排障、安全约束）
- **`scripts/deploy-remote.sh`**：部署驱动脚本，支持本机或 `TARGET=user@host` 通过 SSH 远程执行，`--rollback` 一键回滚
- **`scripts/00-detect.sh`**：只读环境检测
- **`scripts/01-install.sh`**：启用 COPR 源并安装 `scx-scheds`、`scx-tools`
- **`scripts/02-configure.sh`**：写入 `/etc/scx_loader/config.toml` 并启用 `scx_loader.service`
- **`scripts/03-verify.sh`**：验证服务、调度器状态、运行进程与 SELinux 日志
- **`scripts/04-rollback.sh`**：停用服务、卸载软件包、清理配置和 COPR 源文件

## 安装的软件

| 软件 | 来源 | 说明 |
|---|---|---|
| `scx-scheds` | COPR `bieszczaders/kernel-cachyos-addons` | 提供 `scx_lavd`、`scx_bpfland`、`scx_cosmos`、`scx_p2dq`、`scx_rusty` 等调度器以及 `scxtop`、`scxcli` |
| `scx-tools` | 同上 | 提供 `scx_loader`（systemd 服务 + D-Bus）、`scxctl` 和默认配置 |

实测环境：Fedora 45 Workstation，内核 `7.3.11-300.fc45.x86_64`，`scx-scheds 1.1.5-1.fc45`，`scx-tools 1.2.0-2.fc45`。重启后 `scx_loader` 自动拉起 `scx_lavd --autopilot --pinned-slice-us 500`，`/sys/kernel/sched_ext/state = enabled`，`nr_rejected = 0`，SELinux 保持 Enforcing 且无 AVC 拒绝。

## 环境要求

- Fedora Linux（x86_64 / aarch64），运行中的内核支持 sched_ext（Linux 6.12+，Fedora 官方内核已开启 `CONFIG_SCHED_CLASS_EXT=y`）
- 可免密 `sudo`（`sudo -n true`）或 root
- 可访问 `copr.fedorainfracloud.org` 和 Fedora 仓库
- 远程部署需要 SSH 密钥免密登录（`ssh -o BatchMode=yes user@host true`）

## 使用方式

```bash
# 在当前 Fedora 主机应用（默认 scx_lavd + Auto）
./scripts/deploy-remote.sh

# 指定调度器 / 模式
SCX_SCHED=scx_bpfland SCX_MODE=Auto ./scripts/deploy-remote.sh
SCX_SCHED=scx_lavd SCX_MODE=Gaming ./scripts/deploy-remote.sh

# 通过 SSH 部署到远程主机
TARGET=user@example.com ./scripts/deploy-remote.sh

# 一键回滚（停止调度器、卸载 scx 包、清理配置与 COPR 源文件）
./scripts/deploy-remote.sh --rollback
```

### 环境变量

| 变量 | 默认值 | 说明 |
|---|---|---|
| `SCX_SCHED` | `scx_lavd` | 调度器名称，`lavd` / `scx_lavd` 均可 |
| `SCX_MODE` | `Auto` | `Auto` / `Gaming` / `PowerSave` / `LowLatency` / `Server`（大小写不敏感） |
| `COPR_PROJECT` | `bieszczaders/kernel-cachyos-addons` | 提供 `scx-scheds` / `scx-tools` 的 COPR 项目 |
| `TARGET` | 空（本机） | `user@host`，通过 SSH 远程执行 |

## 日常操作

```bash
scxctl get                          # 当前调度器与模式
scxctl list                         # 支持的调度器列表
scxctl modes -s lavd --show-args    # 各模式对应的参数

sudo scxctl switch -m gaming        # 切换当前调度器模式
sudo scxctl switch -s bpfland -m auto
sudo scxctl stop                    # 立即回到原生 EEVDF
sudo scxctl restore                 # 恢复配置中的默认调度器

sudo systemctl restart scx_loader   # 修改 /etc/scx_loader/config.toml 后重启
journalctl -u scx_loader -b         # 查看启动日志
cat /sys/kernel/sched_ext/state     # enabled / disabled
```

## 注意事项

- **不要**在回滚时顺带删除用户自己的其他仓库文件；`04-rollback.sh` 只删除本 Skill 创建的文件。
- `scx_lavd` 的 `Auto` 模式会传入 `--autopilot --pinned-slice-us 500`；如果自动策略切换不符合预期，可改成 `Gaming` 或 `LowLatency` 固定使用性能设置。
- 日志里的 `libbpf: map 'lavd_ops': BPF map skeleton link is uninitialized` 是无害的调试警告。
- 若 `dnf` 输出中夹带其他仓库（如 Tailscale）的 GPG 密钥报错，与本 Skill 安装的 COPR 包无关；只要 `dnf` 退出码为 0 即可。

## 许可

MIT
