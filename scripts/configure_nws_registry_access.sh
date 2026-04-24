#!/bin/sh

set -eu

DAEMON_CONFIG_PATH="${DAEMON_CONFIG_PATH:-/etc/docker/daemon.json}"
LOCAL_REGISTRY_HOST="${LOCAL_REGISTRY_HOST:-192.168.6.87}"
LOCAL_REGISTRY_PORT="${LOCAL_REGISTRY_PORT:-5000}"

info() {
  echo ">>> $*"
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

registry_endpoint() {
  printf '%s' "$LOCAL_REGISTRY_HOST:$LOCAL_REGISTRY_PORT"
}

main() {
  endpoint="$(registry_endpoint)"

  require_command sudo
  require_command systemctl

  if [ ! -f "$DAEMON_CONFIG_PATH" ]; then
    info "Creating $DAEMON_CONFIG_PATH for insecure registry $endpoint"
    printf '{\n  "insecure-registries": ["%s"]\n}\n' "$endpoint" | sudo tee "$DAEMON_CONFIG_PATH" >/dev/null
    sudo systemctl restart docker
    exit 0
  fi

  if grep -Fq '"insecure-registries"' "$DAEMON_CONFIG_PATH"; then
    if grep -Fq "$endpoint" "$DAEMON_CONFIG_PATH"; then
      info "Docker daemon already trusts $endpoint"
      exit 0
    fi

    fail "$DAEMON_CONFIG_PATH already defines insecure-registries. Merge $endpoint manually to avoid overwriting host config."
  fi

  if [ "$(tr -d '[:space:]' < "$DAEMON_CONFIG_PATH")" = '{}' ]; then
    info "Replacing empty Docker daemon config with insecure registry entry for $endpoint"
    printf '{\n  "insecure-registries": ["%s"]\n}\n' "$endpoint" | sudo tee "$DAEMON_CONFIG_PATH" >/dev/null
    sudo systemctl restart docker
    exit 0
  fi

  fail "$DAEMON_CONFIG_PATH exists with unmanaged content. Merge $endpoint manually before rerunning this helper."
}

main "$@"