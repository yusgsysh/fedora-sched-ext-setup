#!/usr/bin/env bash
# Phase 2: write scx_loader config and enable/restart scx_loader.service. Idempotent.
set -euo pipefail

SCX_SCHED_RAW="${SCX_SCHED:-scx_lavd}"
SCX_MODE_RAW="${SCX_MODE:-Auto}"
CONFIG_DIR="/etc/scx_loader"
CONFIG_FILE="${CONFIG_DIR}/config.toml"
SERVICE="scx_loader.service"

log() { printf '[configure] %s\n' "$*"; }
die() { printf '[configure] ERROR: %s\n' "$*" >&2; exit 1; }

# Normalize scheduler name: accept "lavd" or "scx_lavd" (case-insensitive).
lower_sched="${SCX_SCHED_RAW,,}"
short="${lower_sched#scx_}"
[[ "$short" =~ ^[a-z0-9_]+$ ]] || die "invalid SCX_SCHED='${SCX_SCHED_RAW}'"
SCHED="scx_${short}"

# Normalize mode name.
case "${SCX_MODE_RAW,,}" in
  auto) MODE="Auto" ;;
  gaming) MODE="Gaming" ;;
  powersave|power-save|power_save) MODE="PowerSave" ;;
  lowlatency|low-latency|low_latency) MODE="LowLatency" ;;
  server) MODE="Server" ;;
  *) die "invalid SCX_MODE='${SCX_MODE_RAW}' (expected Auto|Gaming|PowerSave|LowLatency|Server)" ;;
esac

SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
$SUDO true 2>/dev/null || die "sudo is required"

command -v scx_loader >/dev/null || die "scx_loader not found; run 01-install.sh first"
command -v scxctl >/dev/null || die "scxctl not found; run 01-install.sh first"

# Validate scheduler against the installed scheduler list (best effort).
supported="$($SUDO scxctl list 2>/dev/null || true)"
supported_lc="${supported,,}"
if [ -n "$supported" ] && [[ "$supported_lc" != *"\"${short}\""* ]]; then
  die "scheduler '${SCHED}' is not supported by installed scx-scheds; available: ${supported}"
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
cat >"$tmp" <<EOF
# Managed by fedora-sched-ext-setup (scx_loader configuration).
# Scheduler started automatically when scx_loader starts.
default_sched = "${SCHED}"
# Modes: Auto, Gaming, PowerSave, LowLatency, Server
default_mode = "${MODE}"

# Optional per-mode argument overrides (uncomment to customize):
# [scheds.'${SCHED}']
# auto_mode = []
# gaming_mode = []
# lowlatency_mode = []
# powersave_mode = []
# server_mode = []
EOF

$SUDO mkdir -p "$CONFIG_DIR"
if $SUDO test -f "$CONFIG_FILE" && $SUDO cmp -s "$tmp" "$CONFIG_FILE"; then
  log "config unchanged: ${CONFIG_FILE}"
else
  if $SUDO test -f "$CONFIG_FILE"; then
    backup="${CONFIG_FILE}.bak-$(date +%Y%m%d-%H%M%S)"
    $SUDO cp -a "$CONFIG_FILE" "$backup"
    log "backed up existing config to ${backup}"
  fi
  $SUDO install -m 0644 "$tmp" "$CONFIG_FILE"
  log "wrote ${CONFIG_FILE} (default_sched=${SCHED}, default_mode=${MODE})"
fi

log "enabling and restarting ${SERVICE}"
$SUDO systemctl enable "$SERVICE" >/dev/null
$SUDO systemctl restart "$SERVICE"
log "done"
