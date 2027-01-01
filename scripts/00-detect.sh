#!/usr/bin/env bash
# Phase 0: read-only system detection. Makes no changes.
set -u

COPR_OWNER="bieszczaders"
COPR_NAME="kernel-cachyos-addons"
COPR_REPO_GLOB="/etc/yum.repos.d/_copr*copr.fedorainfracloud.org:${COPR_OWNER}:${COPR_NAME}.repo"

echo "=== HOST ==="
hostname 2>/dev/null || true
uname -a
if [ -r /etc/os-release ]; then
  . /etc/os-release
  echo "PRETTY_NAME=${PRETTY_NAME:-unknown}"
  echo "VERSION_ID=${VERSION_ID:-unknown}"
fi
echo "ARCH=$(uname -m)"

echo "=== USER / SUDO ==="
whoami
id
if sudo -n true 2>/dev/null; then echo "sudo_nopass=yes"; else echo "sudo_nopass=no"; fi

echo "=== CPU ==="
if command -v lscpu >/dev/null 2>&1; then
  lscpu | grep -E '^(Model name|CPU\(s\)|Thread|Core|Socket)' || true
fi

echo "=== KERNEL / SCHED_EXT ==="
KREL="$(uname -r)"
echo "kernel=${KREL}"
KCONF="/boot/config-${KREL}"
if [ -r "$KCONF" ]; then
  grep -E '^(CONFIG_SCHED_CLASS_EXT|CONFIG_PREEMPT_DYNAMIC|CONFIG_PREEMPT_LAZY|CONFIG_HZ=)' "$KCONF" || true
else
  echo "kernel_config=${KCONF} not readable"
fi
if [ -d /sys/kernel/sched_ext ]; then
  echo "sched_ext_sysfs=yes"
  echo "state=$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo unknown)"
  echo "enable_seq=$(cat /sys/kernel/sched_ext/enable_seq 2>/dev/null || echo unknown)"
  echo "nr_rejected=$(cat /sys/kernel/sched_ext/nr_rejected 2>/dev/null || echo unknown)"
else
  echo "sched_ext_sysfs=no (kernel lacks CONFIG_SCHED_CLASS_EXT or is older than Linux 6.12)"
fi

echo "=== SELINUX / SECURE BOOT ==="
if command -v getenforce >/dev/null 2>&1; then getenforce; else echo "getenforce unavailable"; fi
if command -v mokutil >/dev/null 2>&1; then mokutil --sb-state 2>&1 | head -2 || true; fi

echo "=== PACKAGE / SERVICE STATE ==="
command -v dnf rpm || true
dnf --version 2>/dev/null | head -2 || true
if compgen -G "$COPR_REPO_GLOB" >/dev/null; then
  echo "copr_repo=enabled"
else
  echo "copr_repo=absent"
fi
for pkg in scx-scheds scx-tools; do
  if rpm -q "$pkg" >/dev/null 2>&1; then
    echo "${pkg}=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "$pkg")"
  else
    echo "${pkg}=MISSING"
  fi
done
for cmd in scx_loader scxctl scxtop; do
  p="$(command -v "$cmd" 2>/dev/null || true)"
  if [ -n "$p" ]; then echo "${cmd}=${p}"; else echo "${cmd}=MISSING"; fi
done
if command -v systemctl >/dev/null 2>&1; then
  echo "scx_loader_active=$(systemctl is-active scx_loader 2>/dev/null || true)"
  echo "scx_loader_enabled=$(systemctl is-enabled scx_loader 2>/dev/null || true)"
fi

echo "=== SCHEDULER STATE ==="
if command -v scxctl >/dev/null 2>&1; then
  scxctl get 2>&1 | head -3 || true
fi
pgrep -ax 'scx_.*' 2>/dev/null | head -5 || echo "no scx scheduler process"

echo "=== CONFIG ==="
if [ -r /etc/scx_loader/config.toml ]; then
  echo "--- /etc/scx_loader/config.toml"
  cat /etc/scx_loader/config.toml
else
  echo "/etc/scx_loader/config.toml absent"
fi
