#!/usr/bin/env bash
# Phase 3: verify the running sched_ext scheduler. Read-only.
set -euo pipefail

SCX_SCHED_RAW="${SCX_SCHED:-scx_lavd}"
SCX_MODE_RAW="${SCX_MODE:-Auto}"
lower_sched="${SCX_SCHED_RAW,,}"
short="${lower_sched#scx_}"
mode_lower="${SCX_MODE_RAW,,}"
SERVICE="scx_loader.service"
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
FAIL=0

ok()   { printf '  OK   %s\n' "$*"; }
fail() { printf '  FAIL %s\n' "$*"; FAIL=1; }
warn() { printf '  WARN %s\n' "$*"; }

echo "=== scx_loader service ==="
if systemctl is-active --quiet "$SERVICE"; then ok "service active"; else fail "service not active (see: journalctl -u $SERVICE -b)"; fi
if systemctl is-enabled --quiet "$SERVICE"; then ok "service enabled at boot"; else fail "service not enabled at boot"; fi

echo "=== scheduler state ==="
deadline=$((SECONDS + 15))
state=""
get=""
while [ "$SECONDS" -lt "$deadline" ]; do
  state="$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo missing)"
  get="$(scxctl get 2>/dev/null || true)"
  if [ "$state" = "enabled" ] && [[ "${get,,}" == *"running ${short} in ${mode_lower} mode"* ]]; then
    break
  fi
  sleep 0.5
done
state="$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo missing)"
get="$(scxctl get 2>/dev/null || true)"

if [ "$state" = "enabled" ]; then ok "sched_ext state=enabled"; else fail "sched_ext state=${state} (expected enabled)"; fi
if [[ "${get,,}" == *"running ${short} in ${mode_lower} mode"* ]]; then
  ok "scxctl get: ${get}"
else
  fail "scxctl get: '${get:-<empty>}' (expected running ${short} in ${mode_lower} mode)"
fi

rejected="$(cat /sys/kernel/sched_ext/nr_rejected 2>/dev/null || echo unknown)"
if [ "$rejected" = "0" ]; then ok "nr_rejected=0"; else fail "nr_rejected=${rejected} (expected 0)"; fi

proc="$(pgrep -ax "scx_${short}" 2>/dev/null | head -1 || true)"
if [ -n "$proc" ]; then
  ok "process: ${proc}"
else
  fail "no scx_${short} process running"
fi

echo "=== SELinux / kernel log ==="
if command -v ausearch >/dev/null 2>&1; then
  avcs="$($SUDO ausearch -m avc -ts recent 2>/dev/null | tail -5 || true)"
  if [ -n "$avcs" ]; then
    warn "recent SELinux AVC entries found:"
    printf '%s\n' "$avcs"
  else
    ok "no recent SELinux AVC denials"
  fi
fi
if $SUDO dmesg 2>/dev/null | grep -q 'sched_ext: BPF scheduler .* enabled'; then
  ok "kernel log: sched_ext BPF scheduler enabled"
else
  warn "kernel log does not show a sched_ext 'enabled' message"
fi

echo
if [ "$FAIL" -ne 0 ]; then
  echo "sched_ext verification FAILED. Hints:"
  echo "  journalctl -u ${SERVICE} -b --no-pager"
  echo "  scxctl get; scxctl list"
  echo "  sudo scxctl restore"
  exit 1
fi
echo "sched_ext verification PASSED (scx_${short} / ${mode_lower})."
