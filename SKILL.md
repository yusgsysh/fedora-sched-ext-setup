---
name: fedora-sched-ext-setup
description: Install, configure and verify sched_ext (scx) BPF CPU schedulers on Fedora Linux with scx-scheds and scx_loader — no kernel swap, no NVIDIA driver rebuild, no GRUB changes. Use when asked to install or try scx schedulers (scx_lavd, scx_bpfland, scx_cosmos, scx_p2dq, etc.) on Fedora, get CachyOS-style scheduler responsiveness without switching to the CachyOS kernel, reduce desktop/game stutter under load, or roll back sched_ext to the stock EEVDF scheduler.
---

# Fedora sched_ext (scx) Scheduler Setup

Set up sched_ext on Fedora Workstation/Server using the stock Fedora kernel (`CONFIG_SCHED_CLASS_EXT=y`, Linux 6.12+), the CachyOS addons COPR for current `scx-scheds` / `scx-tools`, and `scx_loader` to start and switch schedulers. The kernel, initramfs, NVIDIA akmods, LUKS/btrfs and GRUB are untouched. If a BPF scheduler fails to load, sched_ext automatically falls back to the kernel's EEVDF scheduler.

## When to use

- "Install / try sched_ext schedulers on Fedora", "enable scx_lavd", "use CachyOS-style scheduler without swapping kernel".
- The machine is on Fedora 43+ and the user wants better desktop responsiveness / fewer micro-stutters under CPU load.
- The user wants to switch between scx schedulers/modes or cleanly remove them again.

Do **not** use this skill to replace the Fedora kernel with `kernel-cachyos` — that is a different, riskier change (NVIDIA akmod rebuild, initramfs/LUKS rebuild, third-party kernel package), and is not required for sched_ext.

## Prerequisites

- Fedora Linux (tested on Fedora 45 Workstation, kernel `7.3.11-300.fc45.x86_64`), systemd, `dnf`.
- Running kernel exposes `/sys/kernel/sched_ext` (Linux 6.12+ with `CONFIG_SCHED_CLASS_EXT=y`). Fedora's official kernel has it enabled.
- Passwordless `sudo` for the target user (`sudo -n true`), or root.
- Outbound HTTPS access to `copr.fedorainfracloud.org` and Fedora repositories.
- `dnf copr` subcommand available (part of dnf5 / `dnf-plugins-core`).
- SELinux may stay enforcing: `scx_loader` is a systemd service running as root and loading BPF programs from `/usr/bin/*` is permitted on Fedora 45 (verified: no AVC denials).

## Quick start

Run from the directory containing `SKILL.md`:

```bash
# Apply on the current Fedora host (idempotent)
./scripts/deploy-remote.sh

# Pick a different scheduler and/or mode
SCX_SCHED=scx_bpfland SCX_MODE=Auto ./scripts/deploy-remote.sh
SCX_SCHED=scx_lavd SCX_MODE=Gaming ./scripts/deploy-remote.sh

# Same thing on a remote host over SSH
TARGET=user@example.com ./scripts/deploy-remote.sh

# Remove everything and return to stock EEVDF
./scripts/deploy-remote.sh --rollback
```

Environment variables:

| Variable | Default | Meaning |
|---|---|---|
| `SCX_SCHED` | `scx_lavd` | Scheduler binary name; `lavd` and `scx_lavd` are both accepted. |
| `SCX_MODE` | `Auto` | `Auto`, `Gaming`, `PowerSave`, `LowLatency`, `Server` (case-insensitive). |
| `COPR_PROJECT` | `bieszczaders/kernel-cachyos-addons` | COPR project providing `scx-scheds` and `scx-tools`. |
| `TARGET` | unset (local) | `user@host` for SSH deployment. |

## Phases

| Script | Purpose |
|---|---|
| `scripts/00-detect.sh` | Read-only detection: Fedora/kernel/arch, `CONFIG_SCHED_CLASS_EXT`, `/sys/kernel/sched_ext` state, SELinux, Secure Boot, sudo, installed scx packages, COPR repo presence, service state, current config, running scheduler processes. |
| `scripts/01-install.sh` | Check kernel sched_ext support, enable the COPR repo if absent (`dnf -y copr enable bieszczaders/kernel-cachyos-addons`), install missing `scx-scheds` and `scx-tools` packages. Idempotent. |
| `scripts/02-configure.sh` | Normalize and validate `SCX_SCHED` / `SCX_MODE` against `scxctl list`, write `/etc/scx_loader/config.toml` (timestamped backup of any previous file), `systemctl enable` + `restart scx_loader.service`. Idempotent. |
| `scripts/03-verify.sh` | Poll up to 15s for service active/enabled, `/sys/kernel/sched_ext/state=enabled`, `scxctl get` showing the expected scheduler/mode, `nr_rejected=0`, running `scx_<name>` process, no recent SELinux AVC, kernel `sched_ext: ... enabled` log. Exits non-zero with hints on failure. |
| `scripts/04-rollback.sh` | Stop/disable `scx_loader.service`, `scxctl stop`, `dnf remove scx-scheds scx-tools`, delete `/etc/scx_loader`, remove COPR repo and vendor policy files. Idempotent. |
| `scripts/deploy-remote.sh` | Driver: runs `00 → 01 → 02 → 03`, or `04` with `--rollback`; local or over SSH via `TARGET`. Stops on first failure. |

## What gets installed / changed

- COPR repo file `/etc/yum.repos.d/_copr:copr.fedorainfracloud.org:bieszczaders:kernel-cachyos-addons.repo` (+ vendor policy files under `/etc/dnf/vendors.d/`).
- Packages from that COPR: `scx-scheds` (scheduler binaries such as `scx_lavd`, `scx_bpfland`, `scx_cosmos`, `scx_p2dq`, `scx_rusty`, `scxtop`, `scxcli`, …) and `scx-tools` (`scx_loader`, `scxctl`, systemd unit `scx_loader.service`, D-Bus service/polkit files, default `/usr/share/scx_loader/config.toml`).
- `/etc/scx_loader/config.toml` with `default_sched` and `default_mode`.
- `scx_loader.service` enabled and started; on boot it starts the configured scheduler. Stock Fedora kernel stays in use; no GRUB/initramfs/akmod changes.

Verified on Fedora 45 with `scx-scheds 1.1.5-1.fc45`, `scx-tools 1.2.0-2.fc45`, kernel `7.3.11-300.fc45.x86_64` (sched_ext enabled, `nr_rejected=0`, no SELinux AVC after reboot).

## Choosing a scheduler and mode

- `scx_lavd` — latency-aware, good default for laptops/desktops and gaming; `Auto` passes `--autopilot --pinned-slice-us 500`. Other modes: `Gaming`/`LowLatency` (`--performance --pinned-slice-us 500`), `PowerSave` (`--powersave --pinned-slice-us 500`), `Server`.
- `scx_bpfland` — interactive-desktop oriented; `Auto` maps to `-m auto`, `Gaming` to `-m all`, `LowLatency` to `-m performance`.
- `scx_cosmos`, `scx_p2dq`, `scx_rusty`, `scx_layered`, `scx_flash`, `scx_tickless`, etc. — run `scxctl list` for the full supported list and `scxctl modes -s <name> --show-args` for per-mode flags.

## Day-2 operations (after deployment)

```bash
scxctl get                          # current scheduler + mode
scxctl list                         # supported schedulers
scxctl modes -s lavd --show-args    # flags per mode

sudo scxctl switch -m gaming        # switch mode of the current scheduler
sudo scxctl switch -s bpfland -m auto
sudo scxctl stop                    # return to stock EEVDF immediately
sudo scxctl restore                 # back to config default

sudo systemctl restart scx_loader   # after editing /etc/scx_loader/config.toml
journalctl -u scx_loader -b         # startup diagnostics
cat /sys/kernel/sched_ext/state     # enabled / disabled
```

To change the persistent default, edit `/etc/scx_loader/config.toml` (or re-run the deploy script with `SCX_SCHED` / `SCX_MODE`) and restart `scx_loader.service`.

## Troubleshooting

- `scxctl get` says `no scx scheduler running` or state is `disabled`: run `journalctl -u scx_loader -b --no-pager`; typically an invalid scheduler/mode name in the config or a scheduler incompatible with the running kernel. Run `sudo scxctl restore` or re-run with a known-good pair (e.g. `SCX_SCHED=scx_lavd SCX_MODE=Auto`).
- `scxctl list` errors or D-Bus activation fails: `systemctl status scx_loader`, then `sudo systemctl restart scx_loader`.
- Verify script fails on mode match: `scxctl get` prints the mode in the exact spelling from config (`Auto`, `Gaming`, `PowerSave`, `LowLatency`, `Server`); the check is case-insensitive on purpose.
- Harmless startup warning in `journalctl -u scx_loader`: `libbpf: map 'lavd_ops': BPF map skeleton link is uninitialized` — ignore it.
- On kernels without `/sys/kernel/sched_ext` the install phase refuses to continue; update to a Fedora kernel with `CONFIG_SCHED_CLASS_EXT=y` (or a newer kernel) instead of forcing installation.
- If a non-Fedora repo (e.g. Tailscale) makes `dnf` complain about a signing key during install, that repo is unrelated; installation of the two COPR packages proceeds as long as dnf exits 0. Investigate repo key issues separately rather than editing user repos.
- A failed scheduler load never prevents boot: sched_ext falls back to EEVDF automatically.

## Safety rules

- Never replace the Fedora kernel, edit GRUB, or rebuild NVIDIA kmods as part of this skill.
- Keep SELinux enforcing and Secure Boot state untouched.
- Back up an existing `/etc/scx_loader/config.toml` to `config.toml.bak-<timestamp>` before overwriting; do not delete unrelated user repo files.
- Only remove the packages, config directory and COPR files this skill created when rolling back; `04-rollback.sh` removes exactly those.
- All scripts are idempotent: re-running apply on a configured host makes no package/config changes beyond ensuring the service is enabled and restarted.
