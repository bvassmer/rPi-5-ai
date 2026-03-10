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
- Models are pulled and stored locally on the Pi.
- The primary model is `qwen3.5:4b`.

### 3. Network Exposure

- `hailo-ollama` runs locally on the Pi.
- Nginx terminates the public-facing LAN endpoint and proxies requests to `127.0.0.1:8000`.
- Access should stay LAN-only unless fronted by VPN or stronger authentication.

### 4. Document Query Path

Document querying should be layered:

1. ingest files into a local store
2. chunk and index content
3. retrieve relevant chunks
4. send retrieved context to the model through the local API

This avoids depending on the base model alone for factual recall across arbitrary files.

## Model Strategy

- Production default: `qwen3.5:4b`
- Secondary benchmark candidate: `gemma3:4b`
- Optional stretch candidate: `qwen3.5:9b`
- Fallback: `qwen3.5:2b` or `qwen2.5:1.5b`

## Reliability Controls

- systemd-managed service for startup and restart
- local-only backend listener
- reverse proxy with LAN allowlist
- health checks through `/api/tags` or `/api/generate`
- benchmark validation before adopting larger models
