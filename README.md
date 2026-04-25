# Raspberry Pi 5 AI Appliance

For the authoritative overall two-Raspberry Pi deployment overview, see [../weather-llm-iac/README.md](../weather-llm-iac/README.md). This README covers the `ai-hub` appliance only.

This repository scaffolds a Raspberry Pi 5 + AI HAT+ 2 deployment that exposes a local, Ollama-compatible AI API for other services on your network.

## Goals

- Run a reliable LAN AI service on Raspberry Pi 5 with AI HAT+ 2.
- Default to the best officially supported chat model exposed by the installed Hailo package.
- Automate the vendor `hailort` 5.3.0 package-family switch that exposes the official `qwen3:1.7b` catalog entry on ai-hub.
- Use `qwen3:1.7b` as the current validated weather-llm default, while keeping `qwen2.5:1.5b` installed as a rollback option.
- Support text chat, summarization, image understanding, and document-backed querying.

## Repository Layout

- `docs/architecture.md`: service topology and design choices.
- `docs/deployment.md`: step-by-step deployment guide for Raspberry Pi OS.
- `docs/model-selection.md`: recommended models and tradeoffs.
- `scripts/setup_pi.sh`: bootstrap script for the Pi host.
- `scripts/install_hailo_ollama.sh`: install the Hailo GenAI package that provides `hailo-ollama`.
- `scripts/install_models.sh`: pull primary, fallback, and optional embedding models.
- `scripts/validate_ollama_compatibility.sh`: validate `/api/tags`, `/api/generate`, streaming, and `/api/embed` against the appliance.
- `scripts/enable_ai_tools_autostart.sh`: enable all AI services to start on boot.
- `scripts/benchmark_models.sh`: compare specific candidate models with a single prompt.
- `scripts/benchmark_hailo_models.sh`: benchmark installed Hailo models automatically across a small prompt suite.
- `config/systemd/hailo-ai-appliance.service`: startup unit for `hailo-ollama`.
- `config/nginx/ai-appliance.conf`: reverse proxy sample for LAN exposure on port `11434`.
- `env/ai-appliance.env.example`: environment file template for the service unit.

## Recommended Baseline

- Hardware: Raspberry Pi 5, AI HAT+ 2, active cooling, wired Ethernet.
- OS: 64-bit Raspberry Pi OS Trixie.
- Runtime: vendor `hailort` + `hailort-pcie-driver` 5.3.0, plus `hailo-ollama` from `hailo-gen-ai-model-zoo` 5.3.0.
- Primary model: `qwen3:1.7b`.
- Rollback model: `qwen2.5:1.5b`.

## Qwen3 Usage Notes (AI HAT+ 2)

- `qwen3:1.7b` is now confirmed in the live Hailo catalog on `ai-hub` and should remain the primary weather-stack generation model.
- Keep `qwen2.5:1.5b` installed as an explicit rollback option for operational recovery.
- For the current weather stack, prioritize non-thinking behavior for lower latency and predictable output shape.
- If you later enable Qwen3 thinking-mode in upstream applications, tune generation parameters accordingly instead of reusing cold defaults from non-thinking paths.
- Avoid greedy decoding for Qwen3 workloads because it can increase repetition risk.

## Quick Start

1. Clone this repository onto the Raspberry Pi.
2. Review `docs/deployment.md`.
3. Run `sudo ./scripts/setup_pi.sh` to remove any legacy Raspberry Pi `h10-*` packages and install the vendor `hailort` 5.3.0 runtime/driver pair.
4. Reboot and verify the Hailo device with `hailortcli scan` and `ls -l /dev/h1x-0`.
5. Run `sudo ./scripts/install_hailo_ollama.sh`.
6. Start the service with `sudo systemctl start hailo-ai-appliance.service`.
7. Run `./scripts/install_models.sh`.
8. Run `./scripts/validate_ollama_compatibility.sh`.
9. Run `./scripts/benchmark_hailo_models.sh`.

`install_models.sh` now prefers `qwen3:1.7b` from the live Hailo catalog, keeps a `qwen2.5` rollback model when available, and only pulls benchmark candidates that the current appliance actually advertises. `validate_ollama_compatibility.sh` validates generation by default; embed validation is opt-in because weather-llm-api embeddings run locally.

## Git-Based Updates

The standard steady-state deploy flow for `ai-hub` is now Git-based.

1. Push changes to GitHub.
2. SSH to `ai-hub` and keep `/home/bvassmer/dev/rPiAiHub` as a clean checkout on `main`.
3. Run `sh ./scripts/deploy_ai_hub_from_git.sh full` from the live checkout.

The deploy wrapper updates the checkout from GitHub, applies the repo-managed systemd and nginx configuration, preserves `/etc/default/hailo-ai-appliance` as host-managed runtime state unless it is missing, and then validates both the proxy and the local Ollama-compatible appliance.

`ai-hub` does not currently deploy application services from Docker images. The new local-registry workflow in `weather-llm-iac` applies to the containerized `nws` stack only. Keep `ai-hub` on the Git-plus-systemd wrapper path unless this repo is explicitly redesigned around containers.

Available targets:

- `sh ./scripts/deploy_ai_hub_from_git.sh full`
- `sh ./scripts/deploy_ai_hub_from_git.sh appliance`
- `sh ./scripts/deploy_ai_hub_from_git.sh nginx`
- `sh ./scripts/deploy_ai_hub_from_git.sh validate`

If you want `ai-hub` to trust the LAN-local registry on `nws` for future Docker-backed helper workloads, run:

```bash
sudo ./scripts/configure_nws_registry_access.sh
```

That helper only configures Docker registry trust. It does not change `hailo-ai-appliance.service`, nginx, or the main deploy wrapper.

## Enable Boot Autostart

Run this once on the Pi to make all AI components start on boot:

```bash
sudo ./scripts/enable_ai_tools_autostart.sh
```

This enables and restarts:

- `hailo-ai-appliance.service`
- `nginx.service`

## Notes

- The bootstrap script assumes an AI HAT+ 2, removes legacy Raspberry Pi `h10-*` packages if they are present, and installs the vendor Hailo 5.3.0 runtime/driver pair.
- On the vendor 5.3.0 path, expect the accelerator device node at `/dev/h1x-0`, not `/dev/hailo0`.
- `hailo-ollama` is not part of the base runtime packages; it is installed separately from the Hailo GenAI package.
- The Nginx config is optional but recommended if other services on the LAN should consume the backend API through a stable Ollama-compatible endpoint on port `11434`.
- The current weather-llm integration only depends on the Ollama-compatible `/api/*` routes on port `11434`, specifically `/api/tags` and `/api/generate`.
- Document querying is intentionally designed as a retrieval layer on top of the model, not as raw file uploads to the base model.
- If you plan to use this appliance for retrieval-augmented generation, validate `/api/embed` explicitly and install a separate embedding model when needed: `./scripts/install_models.sh --embed-model <model-name>`.
