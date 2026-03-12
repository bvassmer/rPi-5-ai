#!/usr/bin/env bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ADAPTER_SRC_DIR="$REPO_ROOT/adapter"
TARGET_DIR="/opt/hailo-openai-adapter"
SYSTEMD_SOURCE="$REPO_ROOT/config/systemd/hailo-openai-adapter.service"
SYSTEMD_TARGET="/etc/systemd/system/hailo-openai-adapter.service"
NGINX_SOURCE="$REPO_ROOT/config/nginx/ai-appliance.conf"
NGINX_TARGET="/etc/nginx/sites-available/ai-appliance.conf"
NGINX_ENABLED_TARGET="/etc/nginx/sites-enabled/ai-appliance.conf"

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
  fi
}

check_inputs() {
  if [[ ! -f "$ADAPTER_SRC_DIR/openai_adapter.py" ]]; then
    echo "Adapter source file not found: $ADAPTER_SRC_DIR/openai_adapter.py" >&2
    exit 1
  fi
  if [[ ! -f "$ADAPTER_SRC_DIR/requirements.txt" ]]; then
    echo "Adapter requirements not found: $ADAPTER_SRC_DIR/requirements.txt" >&2
    exit 1
  fi
}

install_packages() {
  apt update
  apt install -y python3 python3-venv python3-pip
}

install_adapter_files() {
  install -d -m 0755 "$TARGET_DIR"
  install -m 0644 "$ADAPTER_SRC_DIR/openai_adapter.py" "$TARGET_DIR/openai_adapter.py"
  install -m 0644 "$ADAPTER_SRC_DIR/requirements.txt" "$TARGET_DIR/requirements.txt"
}

setup_venv() {
  python3 -m venv "$TARGET_DIR/.venv"
  "$TARGET_DIR/.venv/bin/pip" install --upgrade pip
  "$TARGET_DIR/.venv/bin/pip" install -r "$TARGET_DIR/requirements.txt"
}

install_service() {
  install -m 0644 "$SYSTEMD_SOURCE" "$SYSTEMD_TARGET"
  systemctl daemon-reload
  systemctl enable --now hailo-openai-adapter.service
}

install_nginx_config() {
  if [[ ! -f "$NGINX_SOURCE" ]]; then
    return
  fi

  install -d -m 0755 /etc/nginx/sites-available /etc/nginx/sites-enabled
  install -m 0644 "$NGINX_SOURCE" "$NGINX_TARGET"
  ln -sf "$NGINX_TARGET" "$NGINX_ENABLED_TARGET"
  rm -f /etc/nginx/sites-enabled/default
  nginx -t
  systemctl enable nginx
  systemctl restart nginx
}

print_next_steps() {
  cat <<'EOF'
OpenAI adapter installed.

Verify:
1. systemctl status hailo-openai-adapter.service
2. curl http://127.0.0.1:8100/health
3. curl http://127.0.0.1:8100/v1/models
4. curl http://<pi-lan-hostname-or-ip>/health
5. curl http://<pi-lan-hostname-or-ip>/v1/models
EOF
}

main() {
  require_root
  check_inputs
  install_packages
  install_adapter_files
  setup_venv
  install_service
  install_nginx_config
  print_next_steps
}

main "$@"
