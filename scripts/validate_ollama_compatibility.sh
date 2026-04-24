#!/usr/bin/env bash

set -euo pipefail

BASE_API_URL="${BASE_API_URL:-http://127.0.0.1:8000}"
TAGS_URL="${TAGS_URL:-${BASE_API_URL}/api/tags}"
GENERATE_URL="${GENERATE_URL:-${BASE_API_URL}/api/generate}"
EMBED_URL="${EMBED_URL:-${BASE_API_URL}/api/embed}"
CHAT_MODEL="${CHAT_MODEL:-}"
EMBED_MODEL="${EMBED_MODEL:-}"
CONNECT_TIMEOUT="${CONNECT_TIMEOUT:-5}"
TAGS_TIMEOUT="${TAGS_TIMEOUT:-15}"
GENERATE_TIMEOUT="${GENERATE_TIMEOUT:-120}"
STREAM_TIMEOUT="${STREAM_TIMEOUT:-180}"
EMBED_TIMEOUT="${EMBED_TIMEOUT:-60}"
GENERATE_TEMPERATURE="${GENERATE_TEMPERATURE:-0.2}"
MAX_TOKENS="${MAX_TOKENS:-256}"
SKIP_STREAM=0
SKIP_EMBED=1
PROMPT="${PROMPT:-Summarize this forecast in one sentence for operations staff: scattered showers overnight, isolated gusts near 35 mph before sunrise, temperatures in the upper 40s, and rainfall totals remain light.}"
EMBED_TEXT="${EMBED_TEXT:-National Weather Service update for northeast Oklahoma: rain chances increase late tonight, winds strengthen before sunrise, and overnight lows remain in the upper 40s.}"

PREFERRED_CHAT_MODEL_PATTERNS=(
  "qwen3*:1.7b*"
  "qwen3*1.7b*"
  "qwen2.5-instruct:1.5b"
  "qwen2.5:1.5b"
  "qwen2:1.5b"
)

TAG_MODELS=()

usage() {
  cat <<'EOF'
Usage: ./scripts/validate_ollama_compatibility.sh [options]

Validates that a local Hailo-backed Ollama-compatible appliance exposes the API
behaviors required by weather-llm-api.

Options:
  --chat-model MODEL    Model used for generate checks.
  --embed-model MODEL   Model used for embed checks and enables embed validation.
  --with-embed          Enable embed validation using CHAT_MODEL unless EMBED_MODEL is set.
  --skip-stream         Skip streaming generation validation.
  --skip-embed          Skip embedding validation.
  -h, --help            Show this help text.

Environment variables:
  BASE_API_URL          Base API URL (default: http://127.0.0.1:8000)
  TAGS_URL              Installed model tags endpoint (default: /api/tags)
  GENERATE_URL          Ollama-compatible generate endpoint (default: /api/generate)
  EMBED_URL             Ollama-compatible embed endpoint (default: /api/embed)
  CHAT_MODEL            Model used for generation (default: preferred installed model)
  EMBED_MODEL           Model used for embeddings (default: CHAT_MODEL when embed validation is enabled)
  CONNECT_TIMEOUT       Connection timeout in seconds (default: 5)
  TAGS_TIMEOUT          Timeout for /api/tags in seconds (default: 15)
  GENERATE_TIMEOUT      Timeout for non-stream generation in seconds (default: 120)
  STREAM_TIMEOUT        Timeout for streaming generation in seconds (default: 180)
  EMBED_TIMEOUT         Timeout for embeddings in seconds (default: 60)
  GENERATE_TEMPERATURE  Temperature used for generate checks (default: 0.2)
  MAX_TOKENS            num_predict value used for generate checks (default: 256)
  PROMPT                Prompt used for generation checks
  EMBED_TEXT            Text used for embedding checks
EOF
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

check_dependencies() {
  command -v curl >/dev/null 2>&1 || fail "curl is required"
  command -v jq >/dev/null 2>&1 || fail "jq is required"
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --chat-model)
        [[ $# -ge 2 ]] || fail "--chat-model requires a value"
        CHAT_MODEL="$2"
        shift 2
        ;;
      --embed-model)
        [[ $# -ge 2 ]] || fail "--embed-model requires a value"
        EMBED_MODEL="$2"
        SKIP_EMBED=0
        shift 2
        ;;
      --with-embed)
        SKIP_EMBED=0
        shift
        ;;
      --skip-stream)
        SKIP_STREAM=1
        shift
        ;;
      --skip-embed)
        SKIP_EMBED=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        fail "Unknown argument: $1"
        ;;
    esac
  done
}

load_tag_models() {
  local tags_json="$1"
  local model

  TAG_MODELS=()
  while IFS= read -r model; do
    [[ -n "$model" ]] || continue
    TAG_MODELS+=("$model")
  done < <(printf '%s' "$tags_json" | jq -r '.models[]?.name // empty')

  [[ "${#TAG_MODELS[@]}" -gt 0 ]] || fail "No installed models were listed by ${TAGS_URL}"
}

resolve_preferred_chat_model() {
  local pattern
  local model

  for pattern in "${PREFERRED_CHAT_MODEL_PATTERNS[@]}"; do
    for model in "${TAG_MODELS[@]}"; do
      if [[ "$model" == $pattern ]]; then
        printf '%s\n' "$model"
        return 0
      fi
    done
  done

  return 1
}

fetch_tags() {
  curl --silent --show-error --fail \
    --connect-timeout "$CONNECT_TIMEOUT" \
    --max-time "$TAGS_TIMEOUT" \
    "$TAGS_URL"
}

ensure_model_present() {
  local tags_json="$1"
  local model="$2"

  if ! printf '%s' "$tags_json" | jq -e --arg model "$model" '[(.models[]?.name // empty)] | index($model) != null' >/dev/null; then
    fail "Model ${model} was not listed by ${TAGS_URL}"
  fi
}

run_generate_request() {
  local stream="$1"

  jq -n \
    --arg model "$CHAT_MODEL" \
    --arg prompt "$PROMPT" \
    --argjson stream "$stream" \
    --argjson temperature "$GENERATE_TEMPERATURE" \
    --argjson max_tokens "$MAX_TOKENS" \
    '{model: $model, prompt: $prompt, stream: $stream, options: {temperature: $temperature, num_predict: $max_tokens}}'
}

validate_non_stream_generate() {
  local payload
  local response
  local text

  payload="$(run_generate_request false)"
  response="$(curl --silent --show-error --fail \
    --connect-timeout "$CONNECT_TIMEOUT" \
    --max-time "$GENERATE_TIMEOUT" \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    "$GENERATE_URL")"

  text="$(printf '%s' "$response" | jq -r '.response // empty')"
  [[ -n "$text" ]] || fail "Non-stream generate returned an empty response"

  if printf '%s' "$response" | jq -e '((.error // "") | tostring | length) > 0' >/dev/null; then
    fail "Non-stream generate returned an error payload"
  fi

  echo "PASS generate stream=false model=${CHAT_MODEL} chars=${#text}"
}

validate_stream_generate() {
  local payload
  local response
  local line_count=0
  local token_count=0
  local done_seen=0
  local line
  local chunk
  local is_done
  local error_message

  payload="$(run_generate_request true)"
  response="$(curl --silent --show-error --fail --no-buffer \
    --connect-timeout "$CONNECT_TIMEOUT" \
    --max-time "$STREAM_TIMEOUT" \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    "$GENERATE_URL")"

  while IFS= read -r line; do
    [[ -n "${line// /}" ]] || continue
    line_count=$((line_count + 1))

    if ! printf '%s' "$line" | jq -e . >/dev/null 2>&1; then
      fail "Streaming generate emitted a non-JSON line: $line"
    fi

    error_message="$(printf '%s' "$line" | jq -r 'if type == "object" then (.error // "") else "" end')"
    [[ -z "$error_message" ]] || fail "Streaming generate returned an error: $error_message"

    chunk="$(printf '%s' "$line" | jq -r 'if type == "object" then (.response // "") else "" end')"
    if [[ -n "$chunk" ]]; then
      token_count=$((token_count + ${#chunk}))
    fi

    is_done="$(printf '%s' "$line" | jq -r 'if type == "object" and (.done == true) then "true" else "false" end')"
    if [[ "$is_done" == "true" ]]; then
      done_seen=1
    fi
  done <<< "$response"

  [[ "$line_count" -gt 0 ]] || fail "Streaming generate returned no JSON lines"
  [[ "$done_seen" -eq 1 ]] || fail "Streaming generate never emitted done=true"
  [[ "$token_count" -gt 0 ]] || fail "Streaming generate emitted no response tokens"

  echo "PASS generate stream=true model=${CHAT_MODEL} lines=${line_count} chars=${token_count}"
}

validate_embed() {
  local payload
  local response
  local vector_length

  payload="$(jq -n --arg model "$EMBED_MODEL" --arg input "$EMBED_TEXT" '{model: $model, input: $input}')"
  response="$(curl --silent --show-error --fail \
    --connect-timeout "$CONNECT_TIMEOUT" \
    --max-time "$EMBED_TIMEOUT" \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    "$EMBED_URL")"

  vector_length="$(printf '%s' "$response" | jq -r '
    if (.embeddings | type?) == "array" and ((.embeddings[0] | type?) == "array") then
      (.embeddings[0] | length)
    elif (.embedding | type?) == "array" then
      (.embedding | length)
    else
      0
    end')"

  [[ "$vector_length" =~ ^[0-9]+$ ]] || fail "Embed response returned an invalid vector length"
  [[ "$vector_length" -gt 0 ]] || fail "Embed response did not include a usable vector"

  if printf '%s' "$response" | jq -e '((.error // "") | tostring | length) > 0' >/dev/null; then
    fail "Embed returned an error payload"
  fi

  echo "PASS embed model=${EMBED_MODEL} vector_dimension=${vector_length}"
}

main() {
  local tags_json

  parse_args "$@"
  check_dependencies

  echo "Checking ${TAGS_URL} ..."
  tags_json="$(fetch_tags)"
  load_tag_models "$tags_json"

  if [[ -z "$CHAT_MODEL" ]]; then
    CHAT_MODEL="$(resolve_preferred_chat_model)" ||
      fail "Could not auto-detect a preferred chat model from ${TAGS_URL}"
    echo "PASS tags auto_selected_chat_model=${CHAT_MODEL}"
  fi

  if [[ -z "$EMBED_MODEL" ]]; then
    EMBED_MODEL="$CHAT_MODEL"
  fi

  ensure_model_present "$tags_json" "$CHAT_MODEL"
  echo "PASS tags chat_model=${CHAT_MODEL}"

  if [[ "$SKIP_EMBED" -eq 0 ]]; then
    ensure_model_present "$tags_json" "$EMBED_MODEL"
    echo "PASS tags embed_model=${EMBED_MODEL}"
  else
    echo "PASS embed skipped"
  fi

  validate_non_stream_generate

  if [[ "$SKIP_STREAM" -eq 0 ]]; then
    validate_stream_generate
  fi

  if [[ "$SKIP_EMBED" -eq 0 ]]; then
    validate_embed
  fi

  echo "Compatibility validation completed successfully."
}

main "$@"