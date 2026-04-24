#!/usr/bin/env bash

set -euo pipefail

OLLAMA_API_URL="${OLLAMA_API_URL:-http://127.0.0.1:8000}"
CATALOG_URL="${CATALOG_URL:-${OLLAMA_API_URL}/hailo/v1/list}"
EMBED_MODEL="${EMBED_MODEL:-}"

PRIMARY_MODEL_PATTERNS=(
  "qwen3*:1.7b*"
  "qwen3*1.7b*"
  "qwen2.5-instruct:1.5b"
  "qwen2.5:1.5b"
)

FALLBACK_MODEL_PATTERNS=(
  "qwen2.5-instruct:1.5b"
  "qwen2.5:1.5b"
)

BENCHMARK_MODEL_PATTERNS=(
  "deepseek_r1:1.5b"
  "llama3.2:1b"
)

INSTALL_MODELS=()
CATALOG_MODELS=()

usage() {
  cat <<'EOF'
Usage: ./scripts/install_models.sh [--embed-model MODEL]

Options:
  --embed-model   Pull an additional embedding-capable model.

Environment overrides:
  CATALOG_URL     Hailo model catalog endpoint.
  EMBED_MODEL     Pull an additional embedding-capable model.
EOF
}

fail_with_server_help() {
  cat >&2 <<EOF
Unable to reach the local Hailo Ollama API at ${OLLAMA_API_URL}.

Before pulling models, make sure you have:
1. Installed the Hailo GenAI package with ./scripts/install_hailo_ollama.sh
2. Started the service with: sudo systemctl enable --now hailo-ai-appliance.service
3. Verified the API with: curl ${CATALOG_URL}
EOF
  exit 1
}

pull_model() {
  local model="$1"
  echo "Pulling ${model}..."
  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "{\"model\":\"${model}\",\"stream\":false}" \
    "${OLLAMA_API_URL}/api/pull" >/dev/null
}

append_unique_model() {
  local candidate="$1"
  local model

  [[ -n "$candidate" ]] || return 0

  for model in "${INSTALL_MODELS[@]}"; do
    if [[ "$model" == "$candidate" ]]; then
      return 0
    fi
  done

  INSTALL_MODELS+=("$candidate")
}

load_catalog_models() {
  local model

  CATALOG_MODELS=()
  while IFS= read -r model; do
    [[ -n "$model" ]] || continue
    CATALOG_MODELS+=("$model")
  done < <(curl --silent --show-error --fail "${CATALOG_URL}" | jq -r '.models[]? // empty')

  [[ "${#CATALOG_MODELS[@]}" -gt 0 ]] || fail_with_server_help
}

append_first_catalog_match() {
  local pattern
  local model

  for pattern in "$@"; do
    for model in "${CATALOG_MODELS[@]}"; do
      if [[ "$model" == $pattern ]]; then
        append_unique_model "$model"
        return 0
      fi
    done
  done

  return 1
}

append_catalog_match_if_present() {
  local pattern="$1"
  local model

  for model in "${CATALOG_MODELS[@]}"; do
    if [[ "$model" == $pattern ]]; then
      append_unique_model "$model"
      return 0
    fi
  done

  return 1
}

check_server() {
  if ! curl --silent --show-error --fail "${CATALOG_URL}" >/dev/null; then
    fail_with_server_help
  fi
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --embed-model)
        [[ $# -ge 2 ]] || {
          echo "--embed-model requires a value" >&2
          exit 1
        }
        EMBED_MODEL="$2"
        shift 2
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
  load_catalog_models

  append_first_catalog_match "${PRIMARY_MODEL_PATTERNS[@]}" || {
    echo "No preferred primary chat model found in ${CATALOG_URL}." >&2
    exit 1
  }

  append_first_catalog_match "${FALLBACK_MODEL_PATTERNS[@]}" || true

  for model in "${BENCHMARK_MODEL_PATTERNS[@]}"; do
    append_catalog_match_if_present "$model" || true
  done

  if [[ -n "$EMBED_MODEL" ]]; then
    append_unique_model "$EMBED_MODEL"
  fi

  for model in "${INSTALL_MODELS[@]}"; do
    pull_model "$model"
  done

  echo "Model installation complete."
}

main "$@"