#!/usr/bin/env bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEMD_SOURCE="$REPO_ROOT/config/systemd/hailo-ai-appliance.service"
SYSTEMD_TARGET="/etc/systemd/system/hailo-ai-appliance.service"
ENV_SOURCE="$REPO_ROOT/env/ai-appliance.env.example"
ENV_TARGET="/etc/default/hailo-ai-appliance"
NGINX_SOURCE="$REPO_ROOT/config/nginx/ai-appliance.conf"
NGINX_TARGET="/etc/nginx/sites-available/ai-appliance.conf"
NGINX_ENABLED_TARGET="/etc/nginx/sites-enabled/ai-appliance.conf"
WORK_DIR="/var/lib/hailo-ai-appliance"

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
  fi
}

install_base_packages() {
  apt update
  apt full-upgrade -y
  rpi-eeprom-update -a || true
  apt install -y curl jq nginx dkms hailo-h10-all
}

verify_runtime() {
  if ! command -v hailortcli >/dev/null 2>&1; then
    echo "hailortcli was not installed successfully." >&2
    exit 1
  fi
}

stage_environment() {
  install -m 0644 "$ENV_SOURCE" "$ENV_TARGET"
}

stage_work_dir() {
  install -d -m 0755 "$WORK_DIR"
}

stage_systemd_unit() {
  install -m 0644 "$SYSTEMD_SOURCE" "$SYSTEMD_TARGET"
  systemctl daemon-reload
  systemctl enable hailo-ai-appliance.service
}

stage_nginx() {
  install -m 0644 "$NGINX_SOURCE" "$NGINX_TARGET"
  ln -sf "$NGINX_TARGET" "$NGINX_ENABLED_TARGET"
  rm -f /etc/nginx/sites-enabled/default
  nginx -t
  systemctl enable nginx
}

print_next_steps() {
  cat <<'EOF'
Bootstrap complete.

Next steps:
1. Reboot the Raspberry Pi.
2. Verify the accelerator with: hailortcli fw-control identify
3. Install Hailo Ollama with: ./scripts/install_hailo_ollama.sh
4. Start the service with: sudo systemctl start hailo-ai-appliance.service
5. Install models with: ./scripts/install_models.sh
EOF
}

main() {
  require_root
  install_base_packages
  verify_runtime
  stage_work_dir
  stage_environment
  stage_systemd_unit
  stage_nginx
  print_next_steps
}

main "$@"