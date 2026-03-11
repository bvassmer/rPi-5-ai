#!/usr/bin/env bash

set -euo pipefail

SERVICES=(
  hailo-ai-appliance.service
  hailo-openai-adapter.service
  nginx.service
)

usage() {
  cat <<'EOF'
Usage: sudo ./scripts/enable_ai_tools_autostart.sh [--enable-only]

Options:
  --enable-only   Enable services at boot, but do not start/restart them now.
EOF
}

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
  fi
}

ensure_unit_exists() {
  local unit="$1"
  if ! systemctl list-unit-files --type=service | awk '{print $1}' | grep -Fxq "$unit"; then
    echo "Required systemd unit not found: $unit" >&2
    echo "Install/configure the corresponding component first, then retry." >&2
    exit 1
  fi
}

main() {
  local enable_only=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --enable-only)
        enable_only=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        echo "Unknown argument: $1" >&2
        usage >&2
        exit 1
        ;;
    esac
  done

  require_root
  systemctl daemon-reload

  for service in "${SERVICES[@]}"; do
    ensure_unit_exists "$service"
    systemctl enable "$service"
  done

  if [[ "$enable_only" -eq 0 ]]; then
    # Start backend first so adapter can connect cleanly.
    systemctl restart hailo-ai-appliance.service
    systemctl restart hailo-openai-adapter.service
    systemctl restart nginx.service
  fi

  echo "AI tools autostart configuration complete."
  echo "Enabled services: ${SERVICES[*]}"
  if [[ "$enable_only" -eq 1 ]]; then
    echo "Services were enabled only (not started)."
  else
    echo "Services were enabled and restarted."
  fi
}

main "$@"
