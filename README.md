# Raspberry Pi 5 AI Appliance

This repository scaffolds a Raspberry Pi 5 + AI HAT+ 2 deployment that exposes a local, Ollama-compatible AI API for other services on your network.

## Goals

- Run a reliable LAN AI service on Raspberry Pi 5 with AI HAT+ 2.
- Default to `qwen3.5:4b` for text and image prompts.
- Keep `qwen3.5:9b` as an optional benchmark target, not the baseline.
- Support text chat, summarization, image understanding, and document-backed querying.

## Repository Layout

- `docs/architecture.md`: service topology and design choices.
- `docs/deployment.md`: step-by-step deployment guide for Raspberry Pi OS.
- `docs/model-selection.md`: recommended models and tradeoffs.
- `scripts/setup_pi.sh`: bootstrap script for the Pi host.
- `scripts/install_hailo_ollama.sh`: install the Hailo GenAI package that provides `hailo-ollama`.
- `scripts/install_models.sh`: pull primary and fallback models.
- `scripts/install_openai_adapter.sh`: install OpenAI-compatible adapter service for LAN clients.
- `scripts/enable_ai_tools_autostart.sh`: enable all AI services to start on boot.
- `scripts/benchmark_models.sh`: compare specific candidate models with a single prompt.
- `scripts/benchmark_hailo_models.sh`: benchmark installed Hailo models automatically across a small prompt suite.
- `config/systemd/hailo-ai-appliance.service`: startup unit for `hailo-ollama`.
- `config/systemd/hailo-openai-adapter.service`: startup unit for OpenAI-compatible adapter.
- `config/nginx/ai-appliance.conf`: reverse proxy sample for LAN exposure.
- `env/ai-appliance.env.example`: environment file template for the service unit.

## Recommended Baseline

- Hardware: Raspberry Pi 5, AI HAT+ 2, active cooling, wired Ethernet.
- OS: 64-bit Raspberry Pi OS Trixie.
- Runtime: Hailo AI stack + `hailo-ollama`.
- Primary model: `qwen3.5:4b`.

## Quick Start

1. Clone this repository onto the Raspberry Pi.
2. Review `docs/deployment.md`.
3. Run `sudo ./scripts/setup_pi.sh`.
4. Reboot and verify the Hailo device with `hailortcli fw-control identify`.
5. Run `./scripts/install_hailo_ollama.sh`.
6. Start the service with `sudo systemctl start hailo-ai-appliance.service`.
7. Run `./scripts/install_models.sh`.
8. Run `sudo ./scripts/install_openai_adapter.sh`.
9. Run `./scripts/benchmark_hailo_models.sh`.

## Enable Boot Autostart

Run this once on the Pi to make all AI components start on boot:

```bash
sudo ./scripts/enable_ai_tools_autostart.sh
```

This enables and restarts:

- `hailo-ai-appliance.service`
- `hailo-openai-adapter.service`
- `nginx.service`

## OpenAI-Compatible API

After installing the adapter, these LAN endpoints are available through Nginx:

- `GET /v1/models`
- `POST /v1/chat/completions`

Example:

```bash
curl http://<pi-lan-ip>/v1/chat/completions \
	-H 'Content-Type: application/json' \
	-d '{
		"model": "qwen2.5-instruct:1.5b",
		"messages": [{"role": "user", "content": "Summarize today risk in 2 bullets."}],
		"stream": false
	}'
```

## Notes

- The bootstrap script assumes an AI HAT+ 2 and installs the Hailo-10H package path.
- `hailo-ollama` is not part of the base `hailo-h10-all` metapackage; it is installed separately from the Hailo GenAI package.
- The Nginx config is optional but recommended if other services on the LAN should consume the API through a stable endpoint.
- Document querying is intentionally designed as a retrieval layer on top of the model, not as raw file uploads to the base model.
