# Architecture

## Overview

The system is a local AI appliance for the LAN. It is designed so that other services call a single Ollama-compatible HTTP endpoint instead of embedding model logic directly.

## Components

### 1. Host Platform

- Raspberry Pi 5
- Raspberry Pi OS Trixie, 64-bit
- AI HAT+ 2 with Hailo-10H
- Active cooling and wired Ethernet

### 2. Inference Runtime

- `hailo-ollama` is the core inference backend.
- The supported runtime path is vendor `hailort` + `hailort-pcie-driver` 5.3.0 on Raspberry Pi OS.
- Models are pulled and stored locally on the Pi.
- The primary model is `qwen3:1.7b`.

### 3. Network Exposure

- `hailo-ollama` runs locally on the Pi.
- Nginx terminates the public-facing LAN endpoint on port `11434` and proxies requests to `127.0.0.1:8000`.
- The weather-llm stack currently uses the Ollama-compatible `/api/*` routes on `11434` and does not require a separate adapter layer.
- Access should stay LAN-only unless fronted by VPN or stronger authentication.

### 4. Document Query Path

Document querying should be layered:

1. ingest files into a local store
2. chunk and index content
3. retrieve relevant chunks
4. send retrieved context to the model through the local API

This avoids depending on the base model alone for factual recall across arbitrary files.

## Model Strategy

- Production default on the current appliance: `qwen3:1.7b`
- Secondary benchmark candidates: `deepseek_r1:1.5b` and `llama3.2:1b`
- Rollback: keep `qwen2.5:1.5b` installed until the default is benchmarked and validated through the live weather stack

## Reliability Controls

- systemd-managed service for startup and restart
- local-only backend listener
- reverse proxy with LAN allowlist
- health checks through `/api/tags` or `/api/generate`
- benchmark validation before adopting larger models
