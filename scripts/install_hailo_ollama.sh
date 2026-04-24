#!/usr/bin/env bash

set -euo pipefail

HAILO_GENAI_VERSION="${HAILO_GENAI_VERSION:-5.3.0}"
HAILO_VENDOR_RELEASE_PATH="${HAILO_VENDOR_RELEASE_PATH:-2026_04/Hailo10}"
HAILO_GENAI_DEB_URL="${HAILO_GENAI_DEB_URL:-https://dev-public.hailo.ai/${HAILO_VENDOR_RELEASE_PATH}/hailo_gen_ai_model_zoo_${HAILO_GENAI_VERSION}_arm64.deb}"
TMP_DEB="/tmp/hailo_gen_ai_model_zoo_${HAILO_GENAI_VERSION}_arm64.deb"

LEGACY_RUNTIME_PACKAGES=(
  "hailo-h10-all"
  "python3-h10-hailort"
  "rpicam-apps-hailo-postprocess"
  "h10-hailort-pcie-driver"
  "h10-hailort"
)

usage() {
  cat <<EOF
Usage: ./scripts/install_hailo_ollama.sh

Environment overrides:
  HAILO_GENAI_VERSION   Package version to install (default: ${HAILO_GENAI_VERSION})
  HAILO_VENDOR_RELEASE_PATH  Vendor release path (default: ${HAILO_VENDOR_RELEASE_PATH})
  HAILO_GENAI_DEB_URL   Full URL to the Hailo GenAI .deb package
EOF
}

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
  fi
}

verify_runtime_prereqs() {
  local pkg

  for pkg in "${LEGACY_RUNTIME_PACKAGES[@]}"; do
    if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
      echo "Legacy Raspberry Pi H10 runtime packages are still installed. Run sudo ./scripts/setup_pi.sh first to switch to vendor hailort ${HAILO_GENAI_VERSION}." >&2
      exit 1
    fi
  done

  for pkg in hailort hailort-pcie-driver; do
    if ! dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
      echo "${pkg} is not installed. Run sudo ./scripts/setup_pi.sh before installing hailo-ollama." >&2
      exit 1
    fi
  done
}

download_package() {
  echo "Downloading Hailo GenAI package from ${HAILO_GENAI_DEB_URL}..."
  curl --fail --location --retry 3 --output "$TMP_DEB" "$HAILO_GENAI_DEB_URL"
}

install_package() {
  dpkg -i "$TMP_DEB"
  apt install -f -y
}

verify_install() {
  if ! command -v hailo-ollama >/dev/null 2>&1; then
    echo "hailo-ollama was not installed successfully." >&2
    exit 1
  fi

  if ! dpkg-query -W -f='${Version}' hailo-gen-ai-model-zoo 2>/dev/null | grep -qx "$HAILO_GENAI_VERSION"; then
    echo "Expected hailo-gen-ai-model-zoo ${HAILO_GENAI_VERSION} to be installed." >&2
    exit 1
  fi
}

print_next_steps() {
  cat <<'EOF'
Hailo Ollama installation complete.

Next steps:
1. Start the service with: sudo systemctl start hailo-ai-appliance.service
2. Verify the vendor catalog with: curl http://127.0.0.1:8000/hailo/v1/list
3. Pull models with: ./scripts/install_models.sh
EOF
}

main() {
  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
  fi

  require_root
  verify_runtime_prereqs
  download_package
  install_package
  verify_install
  print_next_steps
}

main "$@"