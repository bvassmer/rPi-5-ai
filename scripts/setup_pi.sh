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
HAILO_VENDOR_VERSION="${HAILO_VENDOR_VERSION:-5.3.0}"
HAILO_VENDOR_RELEASE_PATH="${HAILO_VENDOR_RELEASE_PATH:-2026_04/Hailo10}"
HAILORT_DEB_URL="${HAILORT_DEB_URL:-https://dev-public.hailo.ai/${HAILO_VENDOR_RELEASE_PATH}/hailort_${HAILO_VENDOR_VERSION}_arm64.deb}"
HAILORT_PCIE_DRIVER_DEB_URL="${HAILORT_PCIE_DRIVER_DEB_URL:-https://dev-public.hailo.ai/${HAILO_VENDOR_RELEASE_PATH}/hailort-pcie-driver_${HAILO_VENDOR_VERSION}_all.deb}"
TMP_DIR="$(mktemp -d /tmp/hailo-runtime-XXXXXX)"

LEGACY_HAILO_PACKAGES=(
  "hailo-gen-ai-model-zoo"
  "hailo-h10-all"
  "python3-h10-hailort"
  "rpicam-apps-hailo-postprocess"
  "h10-hailort-pcie-driver"
  "h10-hailort"
)

cleanup() {
  rm -rf "$TMP_DIR"
}

trap cleanup EXIT

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
  fi
}

download_deb() {
  local url="$1"
  local target="$2"

  echo "Downloading ${url}..."
  curl --fail --location --retry 3 --output "$target" "$url"
}

install_base_packages() {
  apt update
  apt full-upgrade -y
  rpi-eeprom-update -a || true
  apt install -y curl jq nginx dkms
}

remove_legacy_runtime() {
  local installed_packages=()
  local pkg

  for pkg in "${LEGACY_HAILO_PACKAGES[@]}"; do
    if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
      installed_packages+=("$pkg")
    fi
  done

  if [[ "${#installed_packages[@]}" -eq 0 ]]; then
    return 0
  fi

  echo "Removing legacy Raspberry Pi H10 packages: ${installed_packages[*]}"
  apt remove -y "${installed_packages[@]}"
  apt autoremove -y
}

install_vendor_runtime() {
  local hailort_deb="$TMP_DIR/hailort_${HAILO_VENDOR_VERSION}_arm64.deb"
  local driver_deb="$TMP_DIR/hailort-pcie-driver_${HAILO_VENDOR_VERSION}_all.deb"

  download_deb "$HAILORT_DEB_URL" "$hailort_deb"
  download_deb "$HAILORT_PCIE_DRIVER_DEB_URL" "$driver_deb"

  dpkg -i "$hailort_deb" "$driver_deb" || apt install -f -y
  apt install -f -y
}

verify_runtime() {
  if ! command -v hailortcli >/dev/null 2>&1; then
    echo "hailortcli was not installed successfully." >&2
    exit 1
  fi

  if ! dpkg-query -W -f='${Version}' hailort 2>/dev/null | grep -qx "$HAILO_VENDOR_VERSION"; then
    echo "Expected hailort ${HAILO_VENDOR_VERSION} to be installed." >&2
    exit 1
  fi

  if ! dpkg-query -W -f='${Version}' hailort-pcie-driver 2>/dev/null | grep -qx "$HAILO_VENDOR_VERSION"; then
    echo "Expected hailort-pcie-driver ${HAILO_VENDOR_VERSION} to be installed." >&2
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
1. Reboot the Raspberry Pi so the vendor Hailo PCIe driver is loaded.
2. Verify the accelerator with: hailortcli scan
3. Confirm the vendor device node exists with: ls -l /dev/h1x-0
4. Install Hailo Ollama with: sudo ./scripts/install_hailo_ollama.sh
5. Start the service with: sudo systemctl start hailo-ai-appliance.service
6. Install models with: ./scripts/install_models.sh
EOF
}

main() {
  require_root
  install_base_packages
  remove_legacy_runtime
  install_vendor_runtime
  verify_runtime
  stage_work_dir
  stage_environment
  stage_systemd_unit
  stage_nginx
  print_next_steps
}

main "$@"