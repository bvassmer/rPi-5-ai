# Deployment Guide

## 1. Prepare the Hardware

1. Mount the AI HAT+ 2 and its heatsink.
2. Install the Raspberry Pi Active Cooler.
3. Use wired Ethernet.
4. Use a power supply sized for Raspberry Pi 5 and attached hardware.

## 2. Install Raspberry Pi OS

1. Install 64-bit Raspberry Pi OS Trixie.
2. Update firmware and packages.
3. Clone this repository onto the Pi.

## 3. Bootstrap the Host

Run:

```bash
sudo ./scripts/setup_pi.sh
```

This script updates the system, installs the Hailo AI HAT+ 2 runtime bundle, installs support packages, and stages the service and proxy configuration.

## 4. Reboot And Verify The Device

Run:

```bash
sudo reboot
```

After the Pi comes back up, verify the Hailo-10H is detected:

```bash
hailortcli fw-control identify
```

## 5. Install Hailo Ollama

Run:

```bash
./scripts/install_hailo_ollama.sh
```

This installs the Hailo GenAI package that provides `hailo-ollama`, which is required before the local API on port 8000 exists.

## 6. Enable And Start The Service

Run:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now hailo-ai-appliance.service
```

Check status:

```bash
systemctl status hailo-ai-appliance.service
curl http://127.0.0.1:8000/api/tags
```

## 7. Install Models

Run:

```bash
./scripts/install_models.sh
```

By default, this installs:

- `qwen3.5:4b`
- `gemma3:4b`
- `qwen3.5:2b`

To also pull the stretch target:

```bash
./scripts/install_models.sh --include-9b
```

## 8. Optionally Expose Through Nginx

1. Copy `config/nginx/ai-appliance.conf` into the Nginx sites configuration.
2. Adjust the allowed LAN CIDR.
3. Reload Nginx.

## 9. Install OpenAI-Compatible Adapter

Run:

```bash
sudo ./scripts/install_openai_adapter.sh
```

Verify locally:

```bash
curl http://127.0.0.1:8100/health
curl http://127.0.0.1:8100/v1/models
```

Verify through Nginx/LAN endpoint:

```bash
curl http://<pi-lan-ip>/v1/models
curl http://<pi-lan-ip>/v1/chat/completions \
	-H 'Content-Type: application/json' \
	-d '{
		"model": "qwen2.5-instruct:1.5b",
		"messages": [{"role": "user", "content": "Summarize tornado risk today."}],
		"stream": false
	}'
```

## 10. Benchmark Before Finalizing the Model

Run:

```bash
./scripts/benchmark_hailo_models.sh
```

To benchmark only specific installed models:

```bash
./scripts/benchmark_hailo_models.sh qwen2.5-instruct:1.5b llama3.2:3b
```

The script queries `/hailo/v1/list`, runs a small summarization/comprehension prompt suite through `/api/generate`, and writes raw responses plus per-model summaries under `benchmarks/hailo/`.

## 11. Enable Boot Autostart For AI Components

Run:

```bash
sudo ./scripts/enable_ai_tools_autostart.sh
```

This enables and restarts all required services:

- `hailo-ai-appliance.service`
- `hailo-openai-adapter.service`
- `nginx.service`

If you only want to enable services at boot without restarting now:

```bash
sudo ./scripts/enable_ai_tools_autostart.sh --enable-only
```
