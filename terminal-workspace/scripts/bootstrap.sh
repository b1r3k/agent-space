#!/usr/bin/env bash
set -euo pipefail

log() {
  printf '[terminal-workspace bootstrap] %s\n' "$*" >&2
}

WORKSPACE_DIR="${WORKSPACE_DIR:-/workspace}"
SENTINEL="${HOME}/.terminal-workspace/bootstrapped"

install -d -m 0700 "${HOME}/.ssh"
install -d -m 0755 \
  "${HOME}/.cache" \
  "${HOME}/.codex" \
  "${HOME}/.config" \
  "${HOME}/.config/gh" \
  "${HOME}/.config/opencode" \
  "${HOME}/.local" \
  "${HOME}/.local/bin" \
  "${HOME}/.terminal-workspace" \
  "${WORKSPACE_DIR}"

if [[ ! -f "${HOME}/.codex/config.toml" ]]; then
  cp /opt/terminal-workspace/codex-config.toml "${HOME}/.codex/config.toml"
fi

if [[ ! -f "${HOME}/.config/opencode/opencode.json" ]]; then
  cat > "${HOME}/.config/opencode/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json"
}
JSON
fi

if [[ ! -f "${HOME}/.tmux.conf" ]]; then
  cat > "${HOME}/.tmux.conf" <<'TMUX'
set -g history-limit 50000
set -g mouse on
set -g status-interval 5
setw -g mode-keys vi
TMUX
fi

if [[ ! -f "${HOME}/.profile" ]]; then
  cat > "${HOME}/.profile" <<'PROFILE'
if [ -f /etc/profile ]; then
  . /etc/profile
fi

case ":${PATH}:" in
  *":${HOME}/.local/bin:"*) ;;
  *) export PATH="${HOME}/.local/bin:${PATH}" ;;
esac
case ":${PATH}:" in
  *":${TERMINAL_WORKSPACE_CLI_BIN_DIR:-/usr/local/share/terminal-workspace/bin}:"*) ;;
  *) export PATH="${TERMINAL_WORKSPACE_CLI_BIN_DIR:-/usr/local/share/terminal-workspace/bin}:${PATH}" ;;
esac

if [ -r /run/terminal-workspace/env ]; then
  . /run/terminal-workspace/env
fi

cd "${WORKSPACE:-/workspace}" 2>/dev/null || true
PROFILE
fi

if [[ ! -f "${HOME}/.bashrc" ]]; then
  cat > "${HOME}/.bashrc" <<'BASHRC'
if [ -f /etc/bash.bashrc ]; then
  . /etc/bash.bashrc
fi

export WORKSPACE="${WORKSPACE:-/workspace}"
case ":${PATH}:" in
  *":${HOME}/.local/bin:"*) ;;
  *) export PATH="${HOME}/.local/bin:${PATH}" ;;
esac
case ":${PATH}:" in
  *":${TERMINAL_WORKSPACE_CLI_BIN_DIR:-/usr/local/share/terminal-workspace/bin}:"*) ;;
  *) export PATH="${TERMINAL_WORKSPACE_CLI_BIN_DIR:-/usr/local/share/terminal-workspace/bin}:${PATH}" ;;
esac

if [ -r /run/terminal-workspace/env ]; then
  . /run/terminal-workspace/env
fi
cd "${WORKSPACE}" 2>/dev/null || true
BASHRC
fi

if [[ -n "${TERMINAL_WORKSPACE_GIT_NAME:-}" ]] && ! git config --global user.name >/dev/null 2>&1; then
  git config --global user.name "${TERMINAL_WORKSPACE_GIT_NAME}"
fi

if [[ -n "${TERMINAL_WORKSPACE_GIT_EMAIL:-}" ]] && ! git config --global user.email >/dev/null 2>&1; then
  git config --global user.email "${TERMINAL_WORKSPACE_GIT_EMAIL}"
fi

if ! git config --global --get-all safe.directory | grep -Fx "${WORKSPACE_DIR}" >/dev/null 2>&1; then
  git config --global --add safe.directory "${WORKSPACE_DIR}"
fi

if [[ ! -f "${SENTINEL}" ]]; then
  date -u +"%Y-%m-%dT%H:%M:%SZ" > "${SENTINEL}"
  log "initialized persisted home and workspace defaults"
else
  log "persisted home already initialized"
fi
