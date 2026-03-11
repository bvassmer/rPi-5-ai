#!/usr/bin/env bash

set -euo pipefail

BASE_API_URL="${BASE_API_URL:-http://127.0.0.1:8000}"
HAILO_LIST_URL="${HAILO_LIST_URL:-${BASE_API_URL}/hailo/v1/list}"
TAGS_URL="${TAGS_URL:-${BASE_API_URL}/api/tags}"
GENERATE_URL="${GENERATE_URL:-${BASE_API_URL}/api/generate}"
API_CHAT_URL="${API_CHAT_URL:-${BASE_API_URL}/api/chat}"
OPENAI_CHAT_URL="${OPENAI_CHAT_URL:-${BASE_API_URL}/v1/chat/completions}"
HAILO_GENERATE_URL="${HAILO_GENERATE_URL:-${BASE_API_URL}/hailo/v1/generate}"
HAILO_CHAT_URL="${HAILO_CHAT_URL:-${BASE_API_URL}/hailo/v1/chat/completions}"
OUTPUT_DIR="${OUTPUT_DIR:-benchmarks/hailo}"
TEMPERATURE="${TEMPERATURE:-0.2}"
TOP_P="${TOP_P:-0.9}"
SINGLE_COMPARE_PROMPT="${SINGLE_COMPARE_PROMPT:-Summarize this for operations staff in 2 sentences: Winds increasing late tonight with scattered showers, light rainfall totals, possible gusts near 35 mph before sunrise, temperatures in the upper 40s.}"
ENABLE_SINGLE_COMPARE=1
INFERENCE_MODE=""

PROMPT_IDS=(
  weather_alert
  meeting_notes
  routing_bottleneck
  city_council
  json_extraction
  cautious_answering
)

usage() {
  cat <<'EOF'
Usage: ./scripts/benchmark_hailo_models.sh [options] [model ...]

Benchmarks installed Hailo models automatically when no model names are provided.

Examples:
  ./scripts/benchmark_hailo_models.sh
  ./scripts/benchmark_hailo_models.sh qwen2.5-instruct:1.5b llama3.2:3b
  ./scripts/benchmark_hailo_models.sh --single-prompt "Summarize this incident update in 2 bullet points." qwen2.5-instruct:1.5b llama3.2:3b

Options:
  --single-prompt TEXT   Prompt used for side-by-side output comparison.
  --no-single-compare    Skip side-by-side single-prompt output section.
  -h, --help             Show this help text.

Environment variables:
  BASE_API_URL   Base Hailo API URL (default: http://127.0.0.1:8000)
  TAGS_URL       Installed model tags endpoint (default: /api/tags)
  GENERATE_URL   Ollama-compatible generate endpoint (default: /api/generate)
  API_CHAT_URL   Ollama-compatible chat endpoint (default: /api/chat)
  OPENAI_CHAT_URL OpenAI chat-completions endpoint (default: /v1/chat/completions)
  HAILO_GENERATE_URL Hailo generate endpoint (default: /hailo/v1/generate)
  HAILO_CHAT_URL Hailo chat-completions endpoint (default: /hailo/v1/chat/completions)
  OUTPUT_DIR     Directory for raw benchmark responses (default: benchmarks/hailo)
  TEMPERATURE    Sampling temperature (default: 0.2)
  TOP_P          Sampling top_p (default: 0.9)
  SINGLE_COMPARE_PROMPT  Default prompt for output comparison section
EOF
}

check_dependencies() {
  command -v curl >/dev/null 2>&1 || {
    echo "curl is required." >&2
    exit 1
  }
  command -v jq >/dev/null 2>&1 || {
    echo "jq is required." >&2
    exit 1
  }
  mkdir -p "$OUTPUT_DIR"
}

check_server() {
  curl --silent --show-error --fail "$HAILO_LIST_URL" >/dev/null
}

get_installed_models() {
  curl --silent --show-error --fail "$TAGS_URL" | jq -r '.models[]?.name // empty'
}

get_hailo_catalog_models() {
  curl --silent --show-error --fail "$HAILO_LIST_URL" | jq -r '.models[]? // empty'
}

prompt_text() {
  case "$1" in
    weather_alert)
      cat <<'EOF'
Summarize this in one sentence for a mobile weather alert:
"Winds will increase after 11 PM with scattered showers developing overnight. Rainfall totals should remain light, but isolated gusts near 35 mph are possible before sunrise. Temperatures will stay in the upper 40s."

Return only the summary sentence.
EOF
      ;;
    meeting_notes)
      cat <<'EOF'
Read these meeting notes and produce:
1. A 2-sentence summary
2. Three action items

Notes:
"The team agreed to delay the public beta by two weeks because the login reset flow is still failing intermittently in production. Maya will coordinate a fix with the authentication vendor by Thursday. Ben will update the rollout checklist and remove the stale dependency from the worker service. Customer success wants a draft of the revised launch email by Monday."
EOF
      ;;
    routing_bottleneck)
      cat <<'EOF'
Read the paragraph and answer the question in one sentence.

Paragraph:
"Although the pilot program reduced average handling time by 12%, customer satisfaction did not improve because many users were transferred twice before reaching the correct specialist. The operations team concluded that speed gains alone were not enough; routing accuracy had become the primary bottleneck."

Question:
Why did customer satisfaction fail to improve?
EOF
      ;;
    city_council)
      cat <<'EOF'
Summarize the following passage in exactly 3 bullet points. Each bullet must be under 12 words.

Passage:
"The city plans to convert two downtown parking lots into mixed-use housing with ground-floor retail. Supporters argue the project will increase foot traffic, reduce vacancy, and create more affordable units near transit. Opponents worry that construction will worsen congestion and eliminate convenient parking for existing businesses. The council will vote next month after a final traffic impact review."
EOF
      ;;
    json_extraction)
      cat <<'EOF'
Extract the following as JSON with keys:
topic, main_problem, proposed_solution, deadline

Text:
"Our warehouse scanning rollout is behind schedule because the handheld devices are losing Wi-Fi in the north loading area. Facilities will install two additional access points this week, and IT will re-test signal strength on Friday before expanding deployment to the night shift."
EOF
      ;;
    cautious_answering)
      cat <<'EOF'
Answer the question using only the text. If the answer is not stated, say "not stated".

Text:
"The finance team reviewed three vendors on Tuesday. They rejected Northstar due to implementation risk and said the final decision between Aster and Bluefield would happen after reference checks next week."

Question:
Which vendor was selected?
EOF
      ;;
    *)
      echo "Unknown prompt id: $1" >&2
      exit 1
      ;;
  esac
}

slugify() {
  printf '%s' "$1" | tr '/:' '__'
}

json_number_or_zero() {
  local input="$1"
  if [[ "$input" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    printf '%s' "$input"
  else
    printf '0'
  fi
}

ns_from_seconds() {
  awk -v s="$1" 'BEGIN { if (s == "") { printf 0 } else { printf "%.0f", s * 1000000000 } }'
}

word_count() {
  awk '{ print NF }'
}

extract_error_message() {
  local response="$1"

  if ! printf '%s' "$response" | jq -e . >/dev/null 2>&1; then
    if printf '%s' "$response" | grep -Eqi 'error|not found|invalid|failed'; then
      printf '%s' "$response"
    else
      printf ''
    fi
    return
  fi

  printf '%s' "$response" | jq -r '
    if type != "object" then
      ""
    else
      (.error? // "") as $e |
      if ($e | type) == "object" then ($e.message // "")
      elif ($e | type) == "string" then $e
      else ""
      end
    end
  '
}

is_valid_json() {
  local response="$1"
  printf '%s' "$response" | jq -e . >/dev/null 2>&1
}

invoke_ollama_generate() {
  local model="$1"
  local prompt="$2"
  local payload

  payload="$(jq -n \
    --arg model "$model" \
    --arg prompt "$prompt" \
    --argjson temperature "$TEMPERATURE" \
    --argjson top_p "$TOP_P" \
    '{model: $model, prompt: $prompt, stream: false, options: {temperature: $temperature, top_p: $top_p}}')"

  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    -w $'\n__CURL_TIME_TOTAL__:%{time_total}' \
    "$GENERATE_URL"
}

invoke_hailo_generate() {
  local model="$1"
  local prompt="$2"
  local payload

  payload="$(jq -n \
    --arg model "$model" \
    --arg prompt "$prompt" \
    --argjson temperature "$TEMPERATURE" \
    --argjson top_p "$TOP_P" \
    '{model: $model, prompt: $prompt, stream: false, options: {temperature: $temperature, top_p: $top_p}}')"

  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    -w $'\n__CURL_TIME_TOTAL__:%{time_total}' \
    "$HAILO_GENERATE_URL"
}

invoke_api_chat() {
  local model="$1"
  local prompt="$2"
  local payload

  payload="$(jq -n \
    --arg model "$model" \
    --arg prompt "$prompt" \
    --argjson temperature "$TEMPERATURE" \
    --argjson top_p "$TOP_P" \
    '{model: $model, messages: [{role: "user", content: $prompt}], stream: false, options: {temperature: $temperature, top_p: $top_p}}')"

  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    -w $'\n__CURL_TIME_TOTAL__:%{time_total}' \
    "$API_CHAT_URL"
}

invoke_openai_chat() {
  local model="$1"
  local prompt="$2"
  local payload

  payload="$(jq -n \
    --arg model "$model" \
    --arg prompt "$prompt" \
    --argjson temperature "$TEMPERATURE" \
    --argjson top_p "$TOP_P" \
    '{model: $model, messages: [{role: "user", content: $prompt}], temperature: $temperature, top_p: $top_p, stream: false}')"

  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    -w $'\n__CURL_TIME_TOTAL__:%{time_total}' \
    "$OPENAI_CHAT_URL"
}

invoke_hailo_chat() {
  local model="$1"
  local prompt="$2"
  local payload

  payload="$(jq -n \
    --arg model "$model" \
    --arg prompt "$prompt" \
    --argjson temperature "$TEMPERATURE" \
    --argjson top_p "$TOP_P" \
    '{model: $model, messages: [{role: "user", content: $prompt}], temperature: $temperature, top_p: $top_p, stream: false}')"

  curl --silent --show-error --fail \
    -H 'Content-Type: application/json' \
    -d "$payload" \
    -w $'\n__CURL_TIME_TOTAL__:%{time_total}' \
    "$HAILO_CHAT_URL"
}

probe_mode() {
  local mode="$1"
  local model="$2"
  local response
  local err

  case "$mode" in
    openai_chat)
      response="$(invoke_openai_chat "$model" "ping")" || return 1
      ;;
    api_chat)
      response="$(invoke_api_chat "$model" "ping")" || return 1
      ;;
    ollama_generate)
      response="$(invoke_ollama_generate "$model" "ping")" || return 1
      ;;
    hailo_generate)
      response="$(invoke_hailo_generate "$model" "ping")" || return 1
      ;;
    hailo_chat)
      response="$(invoke_hailo_chat "$model" "ping")" || return 1
      ;;
    *)
      return 1
      ;;
  esac

  response="$(printf '%s\n' "$response" | sed '/^__CURL_TIME_TOTAL__:/d')"

  if ! is_valid_json "$response"; then
    return 1
  fi

  # Endpoint probing should validate endpoint availability, not model availability.
  # A valid endpoint can still return JSON errors such as "model not found".
  err="$(extract_error_message "$response")"
  if [[ -n "$err" ]]; then
    return 0
  fi

  return 0
}

detect_inference_mode() {
  local model="$1"

  if probe_mode "openai_chat" "$model"; then
    INFERENCE_MODE="openai_chat"
    return
  fi

  if probe_mode "api_chat" "$model"; then
    INFERENCE_MODE="api_chat"
    return
  fi

  if probe_mode "hailo_generate" "$model"; then
    INFERENCE_MODE="hailo_generate"
    return
  fi

  if probe_mode "hailo_chat" "$model"; then
    INFERENCE_MODE="hailo_chat"
    return
  fi

  if probe_mode "ollama_generate" "$model"; then
    INFERENCE_MODE="ollama_generate"
    return
  fi

  echo "Unable to find a working inference endpoint for model '$model'." >&2
  echo "Tried: $OPENAI_CHAT_URL, $API_CHAT_URL, $HAILO_GENERATE_URL, $HAILO_CHAT_URL, $GENERATE_URL" >&2
  echo "Tip: verify manually with curl against /api/chat or /v1/chat/completions." >&2
  exit 1
}

invoke_model() {
  local model="$1"
  local prompt="$2"

  case "$INFERENCE_MODE" in
    openai_chat)
      invoke_openai_chat "$model" "$prompt"
      ;;
    api_chat)
      invoke_api_chat "$model" "$prompt"
      ;;
    ollama_generate)
      invoke_ollama_generate "$model" "$prompt"
      ;;
    hailo_generate)
      invoke_hailo_generate "$model" "$prompt"
      ;;
    hailo_chat)
      invoke_hailo_chat "$model" "$prompt"
      ;;
    *)
      echo "Unknown inference mode: $INFERENCE_MODE" >&2
      exit 1
      ;;
  esac
}

extract_response_text() {
  local response="$1"
  printf '%s' "$response" | jq -r '
    if type != "object" then
      ""
    else
      .response // .output // .choices[0]?.message?.content // .choices[0]?.text // ""
    end
  '
}

run_single_prompt_compare() {
  local compare_prompt="$1"
  shift
  local -a models=("$@")
  local compare_file="$OUTPUT_DIR/single_prompt_compare.jsonl"

  : > "$compare_file"

  echo
  echo "Single prompt comparison"
  echo "Prompt: $compare_prompt"

  for model in "${models[@]}"; do
    local raw
    local response
    local curl_time_total
    local total_ns
    local model_error
    local response_text

    if raw="$(invoke_model "$model" "$compare_prompt")"; then
      curl_time_total="$(printf '%s\n' "$raw" | sed -n 's/^__CURL_TIME_TOTAL__://p' | tail -n 1)"
      response="$(printf '%s\n' "$raw" | sed '/^__CURL_TIME_TOTAL__:/d')"

      if ! is_valid_json "$response"; then
        model_error="non-JSON response"
        response_text=""
      else
        model_error="$(extract_error_message "$response")"
        response_text="$(extract_response_text "$response")"
      fi

      total_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r 'if type=="object" then (.total_duration // 0) else 0 end' 2>/dev/null || echo 0)")"
      if [[ "$total_ns" == "0" ]]; then
        total_ns="$(ns_from_seconds "$curl_time_total")"
      fi

      if [[ -n "$model_error" ]]; then
        echo
        echo "[$model] ERROR: $model_error"
      else
        echo
        echo "[$model]"
        echo "$response_text"
      fi

      jq -n \
        --arg model "$model" \
        --arg prompt "$compare_prompt" \
        --arg output "$response_text" \
        --arg error "$model_error" \
        --argjson total_duration_ns "$total_ns" \
        '{model: $model, prompt: $prompt, output: $output, error: $error, total_duration_ns: $total_duration_ns}' >> "$compare_file"
      printf '\n' >> "$compare_file"
    else
      echo
      echo "[$model] ERROR: request failed"
      jq -n \
        --arg model "$model" \
        --arg prompt "$compare_prompt" \
        --arg output "" \
        --arg error "request failed" \
        --argjson total_duration_ns 0 \
        '{model: $model, prompt: $prompt, output: $output, error: $error, total_duration_ns: $total_duration_ns}' >> "$compare_file"
      printf '\n' >> "$compare_file"
    fi
  done

  echo
  echo "Single prompt comparison file: $compare_file"
}

get_installed_model_set() {
  get_installed_models | sort -u
}

check_requested_models_installed() {
  local -a requested=("$@")
  local -a installed
  local -a missing=()
  local model

  mapfile -t installed < <(get_installed_model_set)

  for model in "${requested[@]}"; do
    if ! printf '%s\n' "${installed[@]}" | grep -Fxq "$model"; then
      missing+=("$model")
    fi
  done

  if [[ ${#missing[@]} -eq 0 ]]; then
    return 0
  fi

  echo "The following requested models are not installed in ${TAGS_URL}:" >&2
  printf '  - %s\n' "${missing[@]}" >&2
  echo "Install them first, for example:" >&2
  for model in "${missing[@]}"; do
    echo "  curl -s ${BASE_API_URL}/api/pull -H 'Content-Type: application/json' -d '{\"model\":\"${model}\",\"stream\":false}'" >&2
  done
  echo "Then verify with: curl -s ${TAGS_URL} | jq ." >&2
  exit 1
}

run_benchmark() {
  local model="$1"
  local model_slug
  local model_dir
  local total_ns_sum=0
  local eval_ns_sum=0
  local eval_count_sum=0
  local load_ns_sum=0
  local success_count=0
  local failure_count=0

  model_slug="$(slugify "$model")"
  model_dir="$OUTPUT_DIR/$model_slug"
  mkdir -p "$model_dir"

  echo
  echo "Benchmarking $model"

  for prompt_id in "${PROMPT_IDS[@]}"; do
    local prompt
    local response_file
    local response
    local total_ns
    local eval_ns
    local eval_count
    local load_ns
    local tokens_per_second
    local raw
    local curl_time_total
    local request_ns
    local model_error
    local response_text
    local approx_eval_count

    prompt="$(prompt_text "$prompt_id")"
    response_file="$model_dir/${prompt_id}.json"

    if raw="$(invoke_model "$model" "$prompt")"; then
      curl_time_total="$(printf '%s\n' "$raw" | sed -n 's/^__CURL_TIME_TOTAL__://p' | tail -n 1)"
      response="$(printf '%s\n' "$raw" | sed '/^__CURL_TIME_TOTAL__:/d')"
      printf '%s\n' "$response" > "$response_file"

      model_error="$(extract_error_message "$response")"
      if [[ -n "$model_error" ]]; then
        failure_count=$((failure_count + 1))
        printf '  %-20s FAILED (%s)\n' "$prompt_id" "$model_error" >&2
        continue
      fi

      request_ns="$(ns_from_seconds "$curl_time_total")"

      if ! is_valid_json "$response"; then
        failure_count=$((failure_count + 1))
        printf '  %-20s FAILED (non-JSON response)\n' "$prompt_id" >&2
        continue
      fi

      total_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r 'if type=="object" then (.total_duration // 0) else 0 end')")"
      eval_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r 'if type=="object" then (.eval_duration // 0) else 0 end')")"
      eval_count="$(json_number_or_zero "$(printf '%s' "$response" | jq -r 'if type=="object" then (.eval_count // .usage.completion_tokens // .output_tokens // .token_count // 0) else 0 end')")"
      load_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r 'if type=="object" then (.load_duration // 0) else 0 end')")"

      if [[ "$total_ns" == "0" ]]; then
        total_ns="$request_ns"
      fi

      if [[ "$eval_ns" == "0" ]]; then
        eval_ns="$total_ns"
      fi

      if [[ "$eval_count" == "0" ]]; then
        response_text="$(printf '%s' "$response" | jq -r 'if type=="object" then (.response // .output // .choices[0]?.message?.content // .choices[0]?.text // empty) else "" end')"
        approx_eval_count="$(printf '%s' "$response_text" | word_count)"
        eval_count="$(json_number_or_zero "$approx_eval_count")"
      fi

      tokens_per_second="$(awk -v count="$eval_count" -v ns="$eval_ns" 'BEGIN { if (ns == 0) { printf 0 } else { printf "%.2f", count / (ns / 1000000000) } }')"

      total_ns_sum=$((total_ns_sum + total_ns))
      eval_ns_sum=$((eval_ns_sum + eval_ns))
      eval_count_sum=$((eval_count_sum + eval_count))
      load_ns_sum=$((load_ns_sum + load_ns))
      success_count=$((success_count + 1))

      printf '  %-20s total_s=%6.2f tok_s=%6.2f\n' \
        "$prompt_id" \
        "$(awk -v ns="$total_ns" 'BEGIN { printf ns / 1000000000 }')" \
        "$tokens_per_second"
    else
      failure_count=$((failure_count + 1))
      printf '{"error":"request failed"}\n' > "$response_file"
      printf '  %-20s FAILED\n' "$prompt_id" >&2
    fi
  done

  jq -n \
    --arg model "$model" \
    --arg output_dir "$model_dir" \
    --argjson prompt_count "${#PROMPT_IDS[@]}" \
    --argjson success_count "$success_count" \
    --argjson failure_count "$failure_count" \
    --argjson avg_total_duration_ns "$(awk -v sum="$total_ns_sum" -v count="$success_count" 'BEGIN { if (count == 0) { printf 0 } else { printf "%.0f", sum / count } }')" \
    --argjson avg_load_duration_ns "$(awk -v sum="$load_ns_sum" -v count="$success_count" 'BEGIN { if (count == 0) { printf 0 } else { printf "%.0f", sum / count } }')" \
    --argjson avg_eval_duration_ns "$(awk -v sum="$eval_ns_sum" -v count="$success_count" 'BEGIN { if (count == 0) { printf 0 } else { printf "%.0f", sum / count } }')" \
    --argjson avg_eval_count "$(awk -v sum="$eval_count_sum" -v count="$success_count" 'BEGIN { if (count == 0) { printf 0 } else { printf "%.2f", sum / count } }')" \
    --argjson avg_tokens_per_second "$(awk -v count_sum="$eval_count_sum" -v ns_sum="$eval_ns_sum" 'BEGIN { if (ns_sum == 0) { printf 0 } else { printf "%.2f", count_sum / (ns_sum / 1000000000) } }')" \
    '{
      model: $model,
      output_dir: $output_dir,
      prompt_count: $prompt_count,
      success_count: $success_count,
      failure_count: $failure_count,
      avg_total_duration_ns: $avg_total_duration_ns,
      avg_load_duration_ns: $avg_load_duration_ns,
      avg_eval_duration_ns: $avg_eval_duration_ns,
      avg_eval_count: $avg_eval_count,
      avg_tokens_per_second: $avg_tokens_per_second
    }' > "$model_dir/summary.json"
}

print_scoreboard() {
  local summary_file="$OUTPUT_DIR/summary.jsonl"

  echo
  echo "Model summary"
  printf '%-28s %-8s %-8s %-8s %-10s\n' 'model' 'ok' 'fail' 'avg_s' 'tok_s'
  jq -r '[.model, .success_count, .failure_count, (.avg_total_duration_ns / 1000000000), .avg_tokens_per_second] | @tsv' "$summary_file" |
    while IFS=$'\t' read -r model ok fail avg_s tok_s; do
      printf '%-28s %-8s %-8s %-8.2f %-10.2f\n' "$model" "$ok" "$fail" "$avg_s" "$tok_s"
    done

  echo
  echo "Raw responses written to $OUTPUT_DIR"
}

main() {
  local -a models
  local -a catalog_models
  local summary_file
  local compare_prompt="$SINGLE_COMPARE_PROMPT"
  local -a requested_models

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --single-prompt)
        if [[ $# -lt 2 ]]; then
          echo "--single-prompt requires a value" >&2
          exit 1
        fi
        compare_prompt="$2"
        shift 2
        ;;
      --no-single-compare)
        ENABLE_SINGLE_COMPARE=0
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        requested_models+=("$1")
        shift
        ;;
    esac
  done

  check_dependencies
  check_server

  if [[ ${#requested_models[@]} -gt 0 ]]; then
    models=("${requested_models[@]}")
    check_requested_models_installed "${models[@]}"
  else
    mapfile -t models < <(get_installed_models)
  fi

  if [[ ${#models[@]} -eq 0 ]]; then
    mapfile -t catalog_models < <(get_hailo_catalog_models)
    echo "No installed models found at $TAGS_URL." >&2
    if [[ ${#catalog_models[@]} -gt 0 ]]; then
      echo "Hailo catalog models are available at $HAILO_LIST_URL, but not installed in the serving runtime." >&2
      echo "Install at least one model before benchmarking, for example:" >&2
      echo "  curl -s ${BASE_API_URL}/api/pull -H 'Content-Type: application/json' -d '{\"model\":\"qwen2.5-instruct:1.5b\",\"stream\":false}'" >&2
      echo "Then verify with: curl -s ${TAGS_URL} | jq ." >&2
    fi
    exit 1
  fi

  detect_inference_mode "${models[0]}"
  echo "Using inference mode: $INFERENCE_MODE"

  summary_file="$OUTPUT_DIR/summary.jsonl"
  : > "$summary_file"

  for model in "${models[@]}"; do
    run_benchmark "$model"
    cat "$OUTPUT_DIR/$(slugify "$model")/summary.json" >> "$summary_file"
    printf '\n' >> "$summary_file"
  done

  print_scoreboard

  if [[ "$ENABLE_SINGLE_COMPARE" -eq 1 ]]; then
    run_single_prompt_compare "$compare_prompt" "${models[@]}"
  fi
}

main "$@"
