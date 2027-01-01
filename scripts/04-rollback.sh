#!/usr/bin/env bash
# Phase 4: remove scx_loader config, scx packages and the COPR repo files. Idempotent.
set -euo pipefail

COPR_OWNER="bieszczaders"
COPR_NAME="kernel-cachyos-addons"
CONFIG_DIR="/etc/scx_loader"
SERVICE="scx_loader.service"

log() { printf '[rollback] %s\n' "$*"; }
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
$SUDO true 2>/dev/null || { echo "[rollback] ERROR: sudo is required" >&2; exit 1; }

log "stopping and disabling ${SERVICE}"
$SUDO systemctl disable --now "$SERVICE" >/dev/null 2>&1 || true
if command -v scxctl >/dev/null 2>&1; then
  $SUDO scxctl stop >/dev/null 2>&1 || true
fi

pkgs=()
for pkg in scx-scheds scx-tools; do
  if rpm -q "$pkg" >/dev/null 2>&1; then
    pkgs+=("$pkg")
  fi
done
if [ "${#pkgs[@]}" -gt 0 ]; then
  log "removing packages: ${pkgs[*]}"
  $SUDO dnf -y remove "${pkgs[@]}"
else
  log "scx packages not installed"
fi

if $SUDO test -d "$CONFIG_DIR"; then
  log "removing ${CONFIG_DIR}"
  $SUDO rm -rf "$CONFIG_DIR"
fi

shopt -s nullglob
for f in /etc/yum.repos.d/_copr*copr.fedorainfracloud.org:${COPR_OWNER}:${COPR_NAME}.repo \
         /etc/dnf/vendors.d/[io]_copr:copr.fedorainfracloud.org:${COPR_OWNER}:${COPR_NAME}.conf; do
  log "removing repo file: ${f}"
  $SUDO rm -f "$f"
done

state="$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo n/a)"
log "sched_ext state=${state} (expected disabled)"
log "rollback complete; the stock EEVDF scheduler is active"
