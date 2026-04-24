# Model Selection

## Current Recommendation

Use `qwen3:1.7b` as the production default on the vendor Hailo 5.3.0 runtime.

Why:

- It is the best official chat model exposed by the current live ai-hub catalog.
- It validates successfully on the current live appliance.
- The current weather stack uses the Pi only for generation, so reliability matters more than theoretical model quality.
- The previously documented qwen3.5 tags are not exposed by the official Hailo catalog on ai-hub.

## Rollback Recommendation

Keep `qwen2.5:1.5b` installed as the rollback model.

Use it if the upgraded runtime regresses latency or correctness on live weather prompts.

## Candidate Models

### `qwen3:1.7b`

- Current production default
- Best supported general-purpose model confirmed on the deployed appliance

### `qwen2.5:1.5b`

- Rollback baseline
- Keep it installed until the weather stack has been smoke-tested end to end on `qwen3:1.7b`

### `deepseek_r1:1.5b`

- Useful reasoning-oriented comparison point
- Not the primary answer-generation default for weather queries

### `llama3.2:1b`

- Benchmark candidate only on the current appliance
- Smaller than the Qwen default, so use it only if you need lower memory pressure or a comparison point

## Selection Rule

Pick the smallest officially supported model that reliably meets your quality bar on real requests from your own services. On this hardware, uptime and response consistency matter more than aspirational model size.

## Embedding Model Requirement

Do not assume the primary chat model also satisfies `/api/embed` for retrieval workloads.

If you plan to use weather-llm-api search or indexing against this appliance:

- pick an embedding-capable model separately
- install it with `./scripts/install_models.sh --embed-model <embedding-model>`
- validate it with `./scripts/validate_ollama_compatibility.sh --with-embed --embed-model <embedding-model>`

Record the returned vector dimension before creating or reusing a Qdrant collection.
