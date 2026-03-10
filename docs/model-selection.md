# Model Selection

## Default Recommendation

Use `qwen3.5:4b` as the first production model.

Why:

- Multimodal input support for text and images
- Smaller footprint than `qwen3.5:9b`
- Better fit for reliability-first deployment on Raspberry Pi 5 + AI HAT+ 2

## Candidate Models

### `qwen3.5:4b`

- Best default choice
- Good balance of capability and operating margin

### `qwen3.5:9b`

- Higher-capability target on paper
- Should be treated as experimental on this platform
- Only keep it if benchmarks prove it stable and usable

### `gemma3:4b`

- Strong alternative benchmark candidate
- Useful as a comparison point if Qwen prompt behavior is not what you want

### `qwen3.5:2b`

- Useful low-latency fallback
- Lower quality, but safer if the system is thermally or memory constrained

### `qwen2.5:1.5b`

- Small fallback option
- Suitable when the primary multimodal model is too heavy for a given operating profile

## Selection Rule

Pick the smallest model that reliably meets your quality bar on real requests from your own services. On this hardware, uptime and response consistency matter more than model leaderboard numbers.
