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

## 4. Install Models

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

## 5. Enable the Service

If the bootstrap script did not enable the unit automatically, run:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now hailo-ai-appliance.service
```

Check status:

```bash
systemctl status hailo-ai-appliance.service
curl http://127.0.0.1:8000/api/tags
```

## 6. Optionally Expose Through Nginx

1. Copy `config/nginx/ai-appliance.conf` into the Nginx sites configuration.
2. Adjust the allowed LAN CIDR.
3. Reload Nginx.

## 7. Benchmark Before Finalizing the Model

Run:

```bash
./scripts/benchmark_models.sh qwen3.5:4b gemma3:4b
```

Then, if you want to test the larger option:

```bash
./scripts/benchmark_models.sh qwen3.5:4b qwen3.5:9b
```

Do not promote `qwen3.5:9b` to production unless latency, temperature, and stability are acceptable under sustained load.
