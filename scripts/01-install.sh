#!/usr/bin/env bash
# Phase 1: enable the COPR repo and install scx-scheds + scx-tools. Idempotent.
set -euo pipefail

COPR_PROJECT="${COPR_PROJECT:-bieszczaders/kernel-cachyos-addons}"
COPR_OWNER="${COPR_PROJECT%%/*}"
COPR_NAME="${COPR_PROJECT#*/}"
COPR_REPO_GLOB="/etc/yum.repos.d/_copr*copr.fedorainfracloud.org:${COPR_OWNER}:${COPR_NAME}.repo"

log() { printf '[install] %s\n' "$*"; }
die() { printf '[install] ERROR: %s\n' "$*" >&2; exit 1; }

SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
$SUDO true 2>/dev/null || die "sudo is required (passwordless sudo recommended)"

[ -r /etc/os-release ] || die "cannot read /etc/os-release"
# shellcheck disable=SC1091
. /etc/os-release
[ "${ID:-}" = "fedora" ] || die "this skill targets Fedora Linux; detected ID=${ID:-unknown}"

# sched_ext support check: sysfs directory only exists on kernels built with CONFIG_SCHED_CLASS_EXT.
[ -d /sys/kernel/sched_ext ] || die "running kernel $(uname -r) does not expose /sys/kernel/sched_ext (need Linux 6.12+ with CONFIG_SCHED_CLASS_EXT=y)"

if compgen -G "$COPR_REPO_GLOB" >/dev/null; then
  log "COPR repo ${COPR_PROJECT} already enabled"
else
  log "enabling COPR repo ${COPR_PROJECT}"
  $SUDO dnf -y copr enable "$COPR_PROJECT"
fi

missing=()
for pkg in scx-scheds scx-tools; do
  if rpm -q "$pkg" >/dev/null 2>&1; then
    log "${pkg} already installed ($(rpm -q --qf '%{VERSION}-%{RELEASE}' "$pkg"))"
  else
    missing+=("$pkg")
  fi
done

if [ "${#missing[@]}" -gt 0 ]; then
  log "installing: ${missing[*]}"
  $SUDO dnf -y install "${missing[@]}"
else
  log "scx-scheds and scx-tools already installed"
fi

command -v scx_loader >/dev/null || die "scx_loader missing after install"
command -v scxctl >/dev/null || die "scxctl missing after install"
log "done"
