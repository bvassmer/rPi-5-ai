# rPi-5-ai Agent Guide

## Purpose

- `rPi-5-ai` owns the `ai-hub` appliance configuration.
- It installs and validates `hailo-ollama`, manages nginx on port `11434`, and provides the Ollama-compatible generation endpoint used by `weather-llm-api`.

## Connection Rules

- Connect with `ssh -o IdentitiesOnly=yes -i ~/.ssh/id_ai_hub bvassmer@192.168.7.176`.
- The live checkout is `/home/bvassmer/dev/rPiAiHub`.
- Current validated models include `qwen3:1.7b` as primary and `qwen2.5:1.5b` as rollback.

## Deploy Flow

- Push `rPi-5-ai` changes to GitHub before deploying.
- Keep `/home/bvassmer/dev/rPiAiHub` as a Git checkout on `main`.
- Do not sync files into `/home/bvassmer/dev/rPiAiHub` or directly overwrite `/etc` as the normal deploy path; update the live checkout from GitHub and let the wrapper apply repo-managed state.
- Deploy from `/home/bvassmer/dev/rPiAiHub` with `sh ./scripts/deploy_ai_hub_from_git.sh full`.
- If only nginx changed, use `sh ./scripts/deploy_ai_hub_from_git.sh nginx`.
- If only the appliance service changed, use `sh ./scripts/deploy_ai_hub_from_git.sh appliance`.
- Validate with `sh ./scripts/deploy_ai_hub_from_git.sh validate` or `./scripts/validate_ollama_compatibility.sh` on the Pi.
- `ai-hub` is not currently deployed via Docker Compose images; the local registry on `nws` is optional infrastructure only and does not replace the systemd deploy path.

## Validation

- `systemctl is-active hailo-ai-appliance.service`
- `systemctl is-active nginx`
- `curl http://127.0.0.1:11434/api/tags`

## References

- See `README.md` and `docs/deployment.md` for full appliance setup.
- See `../weather-llm-iac/AGENTS.md` for how `ai-hub` fits into the full weather stack.
