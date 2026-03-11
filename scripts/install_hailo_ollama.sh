#!/usr/bin/env bash

set -euo pipefail

HAILO_GENAI_VERSION="${HAILO_GENAI_VERSION:-5.1.1}"
HAILO_GENAI_DEB_URL="${HAILO_GENAI_DEB_URL:-https://dev-public.hailo.ai/2025_12/Hailo10/hailo_gen_ai_model_zoo_${HAILO_GENAI_VERSION}_arm64.deb}"
TMP_DEB="/tmp/hailo_gen_ai_model_zoo_${HAILO_GENAI_VERSION}_arm64.deb"

usage() {
  cat <<EOF
Usage: ./scripts/install_hailo_ollama.sh

Environment overrides:
  HAILO_GENAI_VERSION   Package version to install (default: ${HAILO_GENAI_VERSION})
  HAILO_GENAI_DEB_URL   Full URL to the Hailo GenAI .deb package
EOF
}

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Run this script with sudo." >&2
    exit 1
  fi
}

download_package() {
  echo "Downloading Hailo GenAI package from ${HAILO_GENAI_DEB_URL}..."
  curl --fail --location --output "$TMP_DEB" "$HAILO_GENAI_DEB_URL"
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
}

print_next_steps() {
  cat <<'EOF'
Hailo Ollama installation complete.

Next steps:
1. Start the service with: sudo systemctl start hailo-ai-appliance.service
2. Verify the API with: curl http://127.0.0.1:8000/api/tags
3. Pull models with: ./scripts/install_models.sh
EOF
}

main() {
  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
  fi

  require_root
  download_package
  install_package
  verify_install
  print_next_steps
}

main "$@"