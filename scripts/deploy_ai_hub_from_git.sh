#!/bin/sh

set -eu

AI_HUB_DIR="${AI_HUB_DIR:-/home/bvassmer/dev/rPiAiHub}"
DEFAULT_BRANCH="${DEFAULT_BRANCH:-main}"
GITHUB_SSH_KEY_PATH="${GITHUB_SSH_KEY_PATH:-$HOME/.ssh/id_github}"
REPO_URL="${REPO_URL:-git@github.com:bvassmer/rPi-5-ai.git}"
SYSTEMD_SOURCE="$AI_HUB_DIR/config/systemd/hailo-ai-appliance.service"
SYSTEMD_TARGET="/etc/systemd/system/hailo-ai-appliance.service"
ENV_SOURCE="$AI_HUB_DIR/env/ai-appliance.env.example"
ENV_TARGET="/etc/default/hailo-ai-appliance"
NGINX_SOURCE="$AI_HUB_DIR/config/nginx/ai-appliance.conf"
NGINX_TARGET="/etc/nginx/sites-available/ai-appliance.conf"
NGINX_ENABLED_TARGET="/etc/nginx/sites-enabled/ai-appliance.conf"
WORK_DIR="/var/lib/hailo-ai-appliance"
PROXY_TAGS_URL="${PROXY_TAGS_URL:-http://127.0.0.1:11434/api/tags}"
VALIDATOR_SCRIPT="$AI_HUB_DIR/scripts/validate_ollama_compatibility.sh"

info() {
  echo ">>> $*"
}

section_start() {
  date +%s
}

section_end() {
  section_name="$1"
  started_at="$2"
  finished_at="$(date +%s)"
  elapsed="$((finished_at - started_at))"
  info "$section_name completed in ${elapsed}s"
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: ./scripts/deploy_ai_hub_from_git.sh <target>

Targets:
  full       Update the ai-hub checkout, apply systemd + nginx config, then validate the appliance.
  appliance  Update the ai-hub checkout, apply the hailo-ai-appliance systemd unit, then validate it.
  nginx      Update the ai-hub checkout, apply nginx config, then validate the proxy.
  validate   Run post-deploy validation only.

Environment overrides:
  AI_HUB_DIR            Defaults to /home/bvassmer/dev/rPiAiHub.
  DEFAULT_BRANCH        Defaults to main.
  GITHUB_SSH_KEY_PATH   Defaults to $HOME/.ssh/id_github.
  REPO_URL              Defaults to git@github.com:bvassmer/rPi-5-ai.git.
  PROXY_TAGS_URL        Defaults to http://127.0.0.1:11434/api/tags.

The runtime env file at /etc/default/hailo-ai-appliance remains host-managed.
This script only initializes it from env/ai-appliance.env.example if it is absent.
EOF
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

require_file() {
  [ -f "$1" ] || fail "Required file not found: $1"
}

git_ssh_command() {
  printf '%s' "ssh -i $GITHUB_SSH_KEY_PATH -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10"
}

git_with_key() {
  GIT_SSH_COMMAND="$(git_ssh_command)" git "$@"
}

check_github_auth() {
  info "Checking GitHub SSH access ..."
  require_file "$GITHUB_SSH_KEY_PATH"

  set +e
  ssh \
    -i "$GITHUB_SSH_KEY_PATH" \
    -o IdentitiesOnly=yes \
    -o BatchMode=yes \
    -o StrictHostKeyChecking=accept-new \
    -o ConnectTimeout=10 \
    -T git@github.com >/dev/null 2>&1
  status=$?
  set -e

  [ "$status" -eq 0 ] || [ "$status" -eq 1 ] || \
    fail "GitHub SSH authentication failed for git@github.com using $GITHUB_SSH_KEY_PATH. Copy a GitHub-authorized key to ai-hub or set GITHUB_SSH_KEY_PATH explicitly."
}

assert_checkout() {
  [ -d "$AI_HUB_DIR/.git" ] || \
    fail "ai-hub checkout not found at $AI_HUB_DIR. Clone the repo there before using this script."
}

assert_clean_repo() {
  status_output="$(git -C "$AI_HUB_DIR" status --porcelain)"
  [ -z "$status_output" ] || \
    fail "ai-hub checkout at $AI_HUB_DIR is dirty. Commit, stash, archive, or clean it before deploying."
}

checkout_main() {
  if git -C "$AI_HUB_DIR" rev-parse --verify "$DEFAULT_BRANCH" >/dev/null 2>&1; then
    git -C "$AI_HUB_DIR" checkout "$DEFAULT_BRANCH" >/dev/null 2>&1 || \
      git -C "$AI_HUB_DIR" checkout "$DEFAULT_BRANCH"
    return
  fi

  git -C "$AI_HUB_DIR" checkout -b "$DEFAULT_BRANCH" --track "origin/$DEFAULT_BRANCH"
}

update_repo() {
  started_at="$(section_start)"

  assert_checkout
  assert_clean_repo

  info "Updating ai-hub checkout from origin/$DEFAULT_BRANCH ..."
  git_with_key -C "$AI_HUB_DIR" fetch --prune origin
  checkout_main
  git_with_key -C "$AI_HUB_DIR" pull --ff-only origin "$DEFAULT_BRANCH"

  section_end "Git update" "$started_at"
}

ensure_runtime_env() {
  if [ -f "$ENV_TARGET" ]; then
    return
  fi

  info "Initializing $ENV_TARGET from env/ai-appliance.env.example ..."
  sudo install -m 0644 "$ENV_SOURCE" "$ENV_TARGET"
}

ensure_work_dir() {
  sudo install -d -m 0755 "$WORK_DIR"
}

apply_appliance() {
  require_file "$SYSTEMD_SOURCE"
  require_file "$ENV_SOURCE"

  ensure_work_dir
  ensure_runtime_env

  info "Installing hailo-ai-appliance systemd unit ..."
  sudo install -m 0644 "$SYSTEMD_SOURCE" "$SYSTEMD_TARGET"
  sudo systemctl daemon-reload
  sudo systemctl enable hailo-ai-appliance.service
  sudo systemctl restart hailo-ai-appliance.service
}

apply_nginx() {
  require_file "$NGINX_SOURCE"

  info "Installing ai-hub nginx config ..."
  sudo install -m 0644 "$NGINX_SOURCE" "$NGINX_TARGET"
  sudo ln -sf "$NGINX_TARGET" "$NGINX_ENABLED_TARGET"
  sudo rm -f /etc/nginx/sites-enabled/default
  sudo nginx -t
  sudo systemctl enable nginx
  sudo systemctl reload nginx
}

validate_active_service() {
  service_name="$1"
  status="$(systemctl is-active "$service_name" 2>/dev/null || true)"
  [ "$status" = "active" ] || fail "$service_name is not active (current: ${status:-unknown})."
}

validate_proxy_tags() {
  info "Checking $PROXY_TAGS_URL ..."
  curl --silent --show-error --fail "$PROXY_TAGS_URL" >/dev/null
}

run_validator() {
  require_command jq
  require_file "$VALIDATOR_SCRIPT"

  info "Running validate_ollama_compatibility.sh ..."
  (
    cd "$AI_HUB_DIR"
    "$VALIDATOR_SCRIPT"
  )
}

run_validation() {
  started_at="$(section_start)"

  validate_active_service hailo-ai-appliance.service
  validate_active_service nginx
  validate_proxy_tags
  run_validator

  section_end "Validation" "$started_at"
}

main() {
  [ "$#" -eq 1 ] || {
    usage
    exit 1
  }

  target="$1"

  case "$target" in
    full|appliance|nginx|validate)
      ;;
    -h|--help|help)
      usage
      exit 0
      ;;
    *)
      usage
      fail "Unknown deploy target: $target"
      ;;
  esac

  require_command git
  require_command ssh
  require_command sudo
  require_command systemctl
  require_command curl
  require_command nginx

  deploy_started_at="$(section_start)"

  if [ "$target" != "validate" ]; then
    check_github_auth
    update_repo
  else
    assert_checkout
  fi

  case "$target" in
    full)
      apply_appliance
      apply_nginx
      run_validation
      ;;
    appliance)
      apply_appliance
      validate_active_service hailo-ai-appliance.service
      run_validator
      ;;
    nginx)
      apply_nginx
      validate_active_service nginx
      validate_proxy_tags
      ;;
    validate)
      run_validation
      ;;
  esac

  section_end "Total deploy for $target" "$deploy_started_at"
  info "ai-hub deploy target '$target' completed successfully."
}

main "$@"