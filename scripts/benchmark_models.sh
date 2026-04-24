#!/usr/bin/env bash

set -euo pipefail

OLLAMA_API_URL="${OLLAMA_API_URL:-http://127.0.0.1:8000}"
OUTPUT_DIR="${OUTPUT_DIR:-benchmarks}"
PROMPT="${PROMPT:-Summarize the following conditions in a concise operations note: temperature 71F, wind southwest 12 mph, scattered clouds, visibility 10 miles, rain chances increasing after 7 PM.}"

usage() {
  cat <<'EOF'
Usage: ./scripts/benchmark_models.sh model [model ...]

Examples:
  ./scripts/benchmark_models.sh qwen3:1.7b qwen2.5:1.5b
  ./scripts/benchmark_models.sh qwen3:1.7b deepseek_r1:1.5b
EOF
}

check_dependencies() {
  command -v curl >/dev/null 2>&1
  command -v jq >/dev/null 2>&1
  mkdir -p "$OUTPUT_DIR"
}

check_server() {
  curl --silent --show-error --fail "${OLLAMA_API_URL}/api/tags" >/dev/null
}

benchmark_model() {
  local model="$1"
  local slug
  local output_file
  local response
  local total_ns
  local eval_ns
  local eval_count
  local load_ns

  slug="${model//[:\/]/_}"
  output_file="$OUTPUT_DIR/${slug}.json"

  echo "Benchmarking ${model}..."
  response="$(curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "{\"model\":\"${model}\",\"prompt\":\"${PROMPT}\",\"stream\":false}" \
    "${OLLAMA_API_URL}/api/generate")"

  printf '%s\n' "$response" > "$output_file"

  total_ns="$(printf '%s' "$response" | jq -r '.total_duration // 0')"
  eval_ns="$(printf '%s' "$response" | jq -r '.eval_duration // 0')"
  eval_count="$(printf '%s' "$response" | jq -r '.eval_count // 0')"
  load_ns="$(printf '%s' "$response" | jq -r '.load_duration // 0')"

  printf 'model=%s total_s=%.2f load_s=%.2f eval_s=%.2f eval_count=%s tok_s=%.2f\n' \
    "$model" \
    "$(awk -v ns="$total_ns" 'BEGIN { printf ns / 1000000000 }')" \
    "$(awk -v ns="$load_ns" 'BEGIN { printf ns / 1000000000 }')" \
    "$(awk -v ns="$eval_ns" 'BEGIN { printf ns / 1000000000 }')" \
    "$eval_count" \
    "$(awk -v count="$eval_count" -v ns="$eval_ns" 'BEGIN { if (ns == 0) { printf 0 } else { printf count / (ns / 1000000000) } }')"
}

main() {
  if [[ $# -lt 1 ]]; then
    usage >&2
    exit 1
  fi

  check_dependencies
  check_server

  for model in "$@"; do
    benchmark_model "$model"
  done
}

main "$@"