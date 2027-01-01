#!/usr/bin/env bash
# Idempotent deployment driver for sched_ext (scx) schedulers on Fedora.
# Usage:
#   ./scripts/deploy-remote.sh                              # apply on the current Fedora host
#   TARGET=user@example.com ./scripts/deploy-remote.sh      # apply over SSH
#   ./scripts/deploy-remote.sh --rollback                   # remove config, packages and COPR files
# Environment:
#   SCX_SCHED=scx_lavd    scheduler (default scx_lavd)
#   SCX_MODE=Auto         Auto|Gaming|PowerSave|LowLatency|Server (default Auto)
#   COPR_PROJECT=bieszczaders/kernel-cachyos-addons
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${TARGET:-}"
ACTION="apply"
for arg in "$@"; do
  case "$arg" in
    --rollback) ACTION="rollback" ;;
    -h|--help)
      echo "usage: [TARGET=user@host] $0 [--rollback]"
      echo "env:   SCX_SCHED=${SCX_SCHED:-scx_lavd} SCX_MODE=${SCX_MODE:-Auto} COPR_PROJECT=${COPR_PROJECT:-bieszczaders/kernel-cachyos-addons}"
      exit 0
      ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=10)
REMOTE_ENV_PREFIX=""
for var in SCX_SCHED SCX_MODE COPR_PROJECT; do
  val="${!var:-}"
  if [ -n "$val" ]; then
    printf -v REMOTE_ENV_PREFIX '%s%s=%q ' "$REMOTE_ENV_PREFIX" "$var" "$val"
  fi
done

run_phase() {
  local name="$1"
  printf '\n================ %s ================\n' "$name"
  if [ -n "$TARGET" ]; then
    ssh "${SSH_OPTS[@]}" "$TARGET" "${REMOTE_ENV_PREFIX}bash -s" < "$SCRIPT_DIR/$name"
  else
    bash "$SCRIPT_DIR/$name"
  fi
}

if [ -n "$TARGET" ]; then
  ssh "${SSH_OPTS[@]}" "$TARGET" 'echo "target: $(hostname) ($(id -un))"'
else
  echo "target: localhost ($(id -un))"
fi

if [ "$ACTION" = "rollback" ]; then
  run_phase 04-rollback.sh
  printf '\nRollback completed.\n'
  exit 0
fi

run_phase 00-detect.sh
run_phase 01-install.sh
run_phase 02-configure.sh
run_phase 03-verify.sh

printf '\nAll phases completed. sched_ext scheduler is active; check with: scxctl get\n'
