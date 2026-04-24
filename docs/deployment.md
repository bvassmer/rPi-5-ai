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

On the current supported path it also removes any legacy Raspberry Pi `h10-*` packages and installs the vendor `hailort` and `hailort-pcie-driver` 5.3.0 packages from the public Hailo release.

## 4. Reboot And Verify The Device

Run:

```bash
sudo reboot
```

After the Pi comes back up, verify the Hailo-10H is detected:

```bash
hailortcli scan
hailortcli fw-control identify
ls -l /dev/h1x-0
```

On the vendor 5.3.0 path, expect `/dev/h1x-0`. Do not use `/dev/hailo0` as the verification target.

## 5. Install Hailo Ollama

Run:

```bash
sudo ./scripts/install_hailo_ollama.sh
```

This installs the vendor Hailo GenAI 5.3.0 package that provides `hailo-ollama`, which is required before the local API on port 8000 exists.

## 6. Enable And Start The Service

Run:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now hailo-ai-appliance.service
```

Check status:

```bash
systemctl status hailo-ai-appliance.service
curl http://127.0.0.1:8000/hailo/v1/list
curl http://$(hostname -I | awk '{print $1}'):11434/hailo/v1/list
```

For the weather-llm stack, the supported LAN entrypoint is the Ollama-compatible endpoint on port `11434`. The current integration uses `/api/tags` and `/api/generate` there.

On the validated vendor 5.3.0 path, `/hailo/v1/list` should include `qwen3:1.7b`.

## 7. Install Models

Run:

```bash
./scripts/install_models.sh
```

By default, this installs the preferred supported chat model exposed by the live Hailo catalog, keeps the current qwen2.5 fallback when present, and pulls benchmark candidates that are advertised by the appliance.

On the current ai-hub appliance that means:

- `qwen3:1.7b`
- `qwen2.5:1.5b`
- `deepseek_r1:1.5b`
- `llama3.2:1b`

After installation, verify the pulled models with:

```bash
curl http://127.0.0.1:8000/api/tags | jq -r '.models[].name'
```

To also pull an embedding-capable model explicitly:

```bash
./scripts/install_models.sh --embed-model <embedding-model>
```

## 8. Validate Ollama Compatibility

Run:

```bash
./scripts/validate_ollama_compatibility.sh
```

By default this validates generation only, using the preferred installed chat model from `/api/tags`.

If you installed a separate embedding model, validate against it explicitly:

```bash
./scripts/validate_ollama_compatibility.sh --with-embed --embed-model <embedding-model>
```

This verifies the appliance behaviors that the current weather stack depends on: `/api/tags`, `/api/generate`, and optional streaming generation. `/api/embed` is no longer required for the default weather-llm deployment because embeddings run locally in weather-llm-api.

## 9. Optionally Expose Through Nginx

1. Copy `config/nginx/ai-appliance.conf` into the Nginx sites configuration.
2. Adjust the allowed LAN CIDR.
3. Reload Nginx.

Keep this proxy as a direct pass-through to `hailo-ollama` unless you have a specific consumer that needs additional adapter routes.

## 10. Benchmark Before Finalizing the Model

Run:

```bash
./scripts/benchmark_hailo_models.sh
```

To benchmark only specific installed models:

```bash
./scripts/benchmark_hailo_models.sh qwen3:1.7b qwen2.5:1.5b
```

The script queries `/hailo/v1/list`, runs a small summarization/comprehension prompt suite through `/api/generate`, and writes raw responses plus per-model summaries under `benchmarks/hailo/`.

## 11. Enable Boot Autostart For AI Components

Run:

```bash
sudo ./scripts/enable_ai_tools_autostart.sh
```

This enables and restarts all required services:

- `hailo-ai-appliance.service`
- `nginx.service`

If you only want to enable services at boot without restarting now:

```bash
sudo ./scripts/enable_ai_tools_autostart.sh --enable-only
```

## 12. Git-Based Steady-State Deploys

After the appliance is bootstrapped, ongoing deploys should come from the live Git checkout on `ai-hub`, not from syncing files into place.

One-time GitHub SSH key setup on `ai-hub`:

```bash
scp ~/.ssh/id_ai_hub ~/.ssh/id_ai_hub.pub bvassmer@192.168.7.176:/home/bvassmer/.ssh/
ssh -o IdentitiesOnly=yes -i ~/.ssh/id_ai_hub bvassmer@192.168.7.176 '
set -eu
cp ~/.ssh/id_ai_hub ~/.ssh/id_github
cp ~/.ssh/id_ai_hub.pub ~/.ssh/id_github.pub
chmod 600 ~/.ssh/id_github
chmod 644 ~/.ssh/id_github.pub
ssh -i ~/.ssh/id_github -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new -T git@github.com </dev/null || test $? -eq 1
'
```

If you need to convert a plain directory into the live Git checkout, archive it first and then clone from GitHub:

```bash
ssh -o IdentitiesOnly=yes -i ~/.ssh/id_ai_hub bvassmer@192.168.7.176 '
set -eu
mkdir -p /home/bvassmer/dev
cd /home/bvassmer/dev
timestamp=$(date +%Y%m%d%H%M%S)
if [ -e rPiAiHub ] && [ ! -d rPiAiHub/.git ]; then
	mv rPiAiHub "rPiAiHub.pre-git-${timestamp}"
fi
if [ ! -d rPiAiHub/.git ]; then
	git clone git@github.com:bvassmer/rPi-5-ai.git rPiAiHub
fi
'
```

Steady-state deploys then run from the live checkout:

```bash
ssh -o IdentitiesOnly=yes -i ~/.ssh/id_ai_hub bvassmer@192.168.7.176 '
set -eu
cd /home/bvassmer/dev/rPiAiHub
sh ./scripts/deploy_ai_hub_from_git.sh full
'
```

Targeted deploys are also supported:

```bash
sh ./scripts/deploy_ai_hub_from_git.sh appliance
sh ./scripts/deploy_ai_hub_from_git.sh nginx
sh ./scripts/deploy_ai_hub_from_git.sh validate
```

## Optional access to the `nws` local registry

`ai-hub` itself is still deployed through Git plus systemd, not through Docker Compose images. If you need Docker on `ai-hub` to pull helper images from the LAN-local registry hosted on `nws`, configure trust explicitly:

```bash
cd /home/bvassmer/dev/rPiAiHub
sudo ./scripts/configure_nws_registry_access.sh
```

This helper only adds `192.168.6.87:5000` as an insecure Docker registry endpoint on the host. It does not alter the appliance service or replace the standard deploy flow.

The deploy wrapper leaves `/etc/default/hailo-ai-appliance` host-managed unless the file is missing, so local runtime overrides survive normal code deploys.
