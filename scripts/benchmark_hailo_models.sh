#!/usr/bin/env bash

set -euo pipefail

BASE_API_URL="${BASE_API_URL:-http://127.0.0.1:8000}"
HAILO_LIST_URL="${HAILO_LIST_URL:-${BASE_API_URL}/hailo/v1/list}"
GENERATE_URL="${GENERATE_URL:-${BASE_API_URL}/api/generate}"
OUTPUT_DIR="${OUTPUT_DIR:-benchmarks/hailo}"
TEMPERATURE="${TEMPERATURE:-0.2}"
TOP_P="${TOP_P:-0.9}"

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
Usage: ./scripts/benchmark_hailo_models.sh [model ...]

Benchmarks installed Hailo models automatically when no model names are provided.

Examples:
  ./scripts/benchmark_hailo_models.sh
  ./scripts/benchmark_hailo_models.sh qwen2.5-instruct:1.5b llama3.2:3b

Environment variables:
  BASE_API_URL   Base Hailo API URL (default: http://127.0.0.1:8000)
  OUTPUT_DIR     Directory for raw benchmark responses (default: benchmarks/hailo)
  TEMPERATURE    Sampling temperature (default: 0.2)
  TOP_P          Sampling top_p (default: 0.9)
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
  curl --silent --show-error --fail "$GENERATE_URL" \
    -H 'Content-Type: application/json' \
    -d '{"model":"","prompt":"ping","stream":false}' >/dev/null 2>&1 || true
}

get_installed_models() {
  curl --silent --show-error --fail "$HAILO_LIST_URL" | jq -r '.models[]'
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
    local payload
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
    payload="$(jq -n \
      --arg model "$model" \
      --arg prompt "$prompt" \
      --argjson temperature "$TEMPERATURE" \
      --argjson top_p "$TOP_P" \
      '{model: $model, prompt: $prompt, stream: false, options: {temperature: $temperature, top_p: $top_p}}')"
    response_file="$model_dir/${prompt_id}.json"

    if raw="$(curl --silent --show-error --fail \
      -H 'Content-Type: application/json' \
      -d "$payload" \
      -w $'\n__CURL_TIME_TOTAL__:%{time_total}' \
      "$GENERATE_URL")"; then
      curl_time_total="$(printf '%s\n' "$raw" | sed -n 's/^__CURL_TIME_TOTAL__://p' | tail -n 1)"
      response="$(printf '%s\n' "$raw" | sed '/^__CURL_TIME_TOTAL__:/d')"
      printf '%s\n' "$response" > "$response_file"

      model_error="$(printf '%s' "$response" | jq -r '.error // empty')"
      if [[ -n "$model_error" ]]; then
        failure_count=$((failure_count + 1))
        printf '  %-20s FAILED (%s)\n' "$prompt_id" "$model_error" >&2
        continue
      fi

      request_ns="$(ns_from_seconds "$curl_time_total")"

      total_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r '.total_duration // 0')")"
      eval_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r '.eval_duration // 0')")"
      eval_count="$(json_number_or_zero "$(printf '%s' "$response" | jq -r '.eval_count // .usage.completion_tokens // .output_tokens // .token_count // 0')")"
      load_ns="$(json_number_or_zero "$(printf '%s' "$response" | jq -r '.load_duration // 0')")"

      if [[ "$total_ns" == "0" ]]; then
        total_ns="$request_ns"
      fi

      if [[ "$eval_ns" == "0" ]]; then
        eval_ns="$total_ns"
      fi

      if [[ "$eval_count" == "0" ]]; then
        response_text="$(printf '%s' "$response" | jq -r '.response // .output // empty')"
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
  local summary_file

  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
  fi

  check_dependencies
  check_server

  if [[ $# -gt 0 ]]; then
    models=("$@")
  else
    mapfile -t models < <(get_installed_models)
  fi

  if [[ ${#models[@]} -eq 0 ]]; then
    echo "No Hailo models found at $HAILO_LIST_URL" >&2
    exit 1
  fi

  summary_file="$OUTPUT_DIR/summary.jsonl"
  : > "$summary_file"

  for model in "${models[@]}"; do
    run_benchmark "$model"
    cat "$OUTPUT_DIR/$(slugify "$model")/summary.json" >> "$summary_file"
    printf '\n' >> "$summary_file"
  done

  print_scoreboard
}

main "$@"