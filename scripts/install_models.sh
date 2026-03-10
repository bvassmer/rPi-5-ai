#!/usr/bin/env bash

set -euo pipefail

OLLAMA_API_URL="${OLLAMA_API_URL:-http://127.0.0.1:8000}"
INCLUDE_9B=0

PRIMARY_MODELS=(
  "qwen3.5:4b"
  "gemma3:4b"
  "qwen3.5:2b"
)

usage() {
  cat <<'EOF'
Usage: ./scripts/install_models.sh [--include-9b]

Options:
  --include-9b    Pull qwen3.5:9b in addition to the default models.
EOF
}

pull_model() {
  local model="$1"
  echo "Pulling ${model}..."
  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "{\"model\":\"${model}\",\"stream\":false}" \
    "${OLLAMA_API_URL}/api/pull" >/dev/null
}

check_server() {
  curl --silent --show-error --fail "${OLLAMA_API_URL}/api/tags" >/dev/null
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --include-9b)
        INCLUDE_9B=1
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
}

main() {
  parse_args "$@"
  check_server

  for model in "${PRIMARY_MODELS[@]}"; do
    pull_model "$model"
  done

  if [[ "$INCLUDE_9B" -eq 1 ]]; then
    pull_model "qwen3.5:9b"
  fi

  echo "Model installation complete."
}

main "$@"