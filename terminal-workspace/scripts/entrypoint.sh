#!/usr/bin/env bash
set -euo pipefail

log() {
  printf '[terminal-workspace] %s\n' "$*" >&2
}

quote_for_shell() {
  printf '%q' "$1"
}

ensure_root() {
  if [[ "$(id -u)" -ne 0 ]]; then
    log "entrypoint must run as root so it can initialize SSHD and mounted volumes"
    exit 1
  fi
}

validate_user() {
  if ! id "${WORKSPACE_USER}" >/dev/null 2>&1; then
    log "workspace user does not exist: ${WORKSPACE_USER}"
    exit 1
  fi
}

validate_browserless_endpoint() {
  local rest host

  if [[ -z "${BROWSERLESS_WS_ENDPOINT:-}" ]]; then
    return 0
  fi

  case "${BROWSERLESS_WS_ENDPOINT}" in
    ws://*) rest="${BROWSERLESS_WS_ENDPOINT#ws://}" ;;
    wss://*) rest="${BROWSERLESS_WS_ENDPOINT#wss://}" ;;
    *)
      log "Browserless endpoint must be a ws:// or wss:// URL with a host when BROWSERLESS_WS_ENDPOINT is set"
      exit 64
      ;;
  esac

  host="${rest%%[/?#]*}"
  if [[ -z "${host}" || "${host}" == :* ]]; then
    log "Browserless endpoint must be a ws:// or wss:// URL with a host when BROWSERLESS_WS_ENDPOINT is set"
    exit 64
  fi
}

initialize_directories() {
  install -d -m 0755 /run/sshd /var/run/sshd
  install -d -m 0755 "${WORKSPACE_HOME}" "${WORKSPACE_DIR}"
  chown "${WORKSPACE_USER}:${WORKSPACE_USER}" "${WORKSPACE_HOME}" "${WORKSPACE_DIR}"

  install -d -m 0700 -o "${WORKSPACE_USER}" -g "${WORKSPACE_USER}" "${WORKSPACE_HOME}/.ssh"
  install -d -m 0755 -o "${WORKSPACE_USER}" -g "${WORKSPACE_USER}" "${WORKSPACE_HOME}/.config"
  install -d -m 0755 -o "${WORKSPACE_USER}" -g "${WORKSPACE_USER}" "${CLI_BIN_DIR}" "${CLI_INSTALL_ROOT}"
}

install_authorized_keys() {
  local target="${WORKSPACE_HOME}/.ssh/authorized_keys"
  local tmp
  tmp="$(mktemp)"

  if [[ -n "${AUTHORIZED_KEYS:-}" ]]; then
    printf '%s\n' "${AUTHORIZED_KEYS}" > "${tmp}"
  elif [[ -s "${AUTHORIZED_KEYS_FILE}" ]]; then
    cp "${AUTHORIZED_KEYS_FILE}" "${tmp}"
  elif [[ "${ALLOW_EMPTY_AUTHORIZED_KEYS:-false}" == "true" ]]; then
    : > "${tmp}"
  else
    log "authorized SSH keys are required. Set AUTHORIZED_KEYS or mount ${AUTHORIZED_KEYS_FILE}"
    rm -f "${tmp}"
    exit 64
  fi

  sed -i 's/\r$//' "${tmp}"

  if [[ ! -s "${tmp}" && "${ALLOW_EMPTY_AUTHORIZED_KEYS:-false}" != "true" ]]; then
    log "authorized SSH keys input was empty"
    rm -f "${tmp}"
    exit 64
  fi

  if [[ -s "${tmp}" ]] && ! ssh-keygen -l -f "${tmp}" >/dev/null 2>&1; then
    log "authorized SSH keys input is malformed"
    rm -f "${tmp}"
    exit 64
  fi

  install -m 0600 -o "${WORKSPACE_USER}" -g "${WORKSPACE_USER}" "${tmp}" "${target}"
  rm -f "${tmp}"
}

write_runtime_profile() {
  local profile=/etc/profile.d/terminal-workspace.sh
  local tool_bin="${CLI_BIN_DIR}"
  local user_bin="${WORKSPACE_HOME}/.local/bin"

  {
    printf 'case ":${PATH}:" in *":%s:"*) ;; *) export PATH=%s:${PATH} ;; esac\n' \
      "$(quote_for_shell "${user_bin}")" \
      "$(quote_for_shell "${user_bin}")"
    printf 'case ":${PATH}:" in *":%s:"*) ;; *) export PATH=%s:${PATH} ;; esac\n' \
      "$(quote_for_shell "${tool_bin}")" \
      "$(quote_for_shell "${tool_bin}")"
    printf 'export WORKSPACE=%s\n' "$(quote_for_shell "${WORKSPACE_DIR}")"
    printf 'export WORKSPACE_DIR=%s\n' "$(quote_for_shell "${WORKSPACE_DIR}")"
    printf 'export WORKSPACE_HOME=%s\n' "$(quote_for_shell "${WORKSPACE_HOME}")"
    printf 'export EDITOR="${EDITOR:-nano}"\n'
    printf 'if [ -r /run/terminal-workspace/env ]; then . /run/terminal-workspace/env; fi\n'
  } > "${profile}"

  chmod 0644 "${profile}"
}

write_runtime_env_file() {
  local env_dir=/run/terminal-workspace
  local env_file="${env_dir}/env"
  local export_names name value

  export_names="${TERMINAL_WORKSPACE_EXPORT_ENV:-BROWSERLESS_WS_ENDPOINT GITHUB_PAT GH_TOKEN GITHUB_TOKEN}"

  install -d -m 0755 "${env_dir}"
  : > "${env_file}"

  for name in ${export_names}; do
    if [[ ! "${name}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
      log "skipping invalid environment export name: ${name}"
      continue
    fi

    value="${!name:-}"
    if [[ -n "${value}" ]]; then
      printf 'export %s=%s\n' "${name}" "$(quote_for_shell "${value}")" >> "${env_file}"
    fi
  done

  chown "${WORKSPACE_USER}:${WORKSPACE_USER}" "${env_file}"
  chmod 0600 "${env_file}"
}

normalize_github_pat_env() {
  if [[ -n "${GITHUB_PAT:-}" && -z "${GH_TOKEN:-}" ]]; then
    GH_TOKEN="${GITHUB_PAT}"
    export GH_TOKEN
  fi
}

run_bootstrap() {
  runuser -u "${WORKSPACE_USER}" -- \
    env \
    HOME="${WORKSPACE_HOME}" \
    WORKSPACE_DIR="${WORKSPACE_DIR}" \
    TERMINAL_WORKSPACE_CLI_BIN_DIR="${CLI_BIN_DIR}" \
    TERMINAL_WORKSPACE_GIT_NAME="${TERMINAL_WORKSPACE_GIT_NAME:-}" \
    TERMINAL_WORKSPACE_GIT_EMAIL="${TERMINAL_WORKSPACE_GIT_EMAIL:-}" \
    /usr/local/bin/terminal-workspace-bootstrap
}

run_cli_update() {
  if ! runuser -u "${WORKSPACE_USER}" -- \
    env \
    HOME="${WORKSPACE_HOME}" \
    PATH="${CLI_BIN_DIR}:${WORKSPACE_HOME}/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    TERMINAL_WORKSPACE_CLI_UPDATE_POLICY="${TERMINAL_WORKSPACE_CLI_UPDATE_POLICY:-auto}" \
    TERMINAL_WORKSPACE_CODEX_VERSION="${TERMINAL_WORKSPACE_CODEX_VERSION:-latest}" \
    TERMINAL_WORKSPACE_OPENCODE_VERSION="${TERMINAL_WORKSPACE_OPENCODE_VERSION:-latest}" \
    TERMINAL_WORKSPACE_CLI_UPDATE_TIMEOUT_SECONDS="${TERMINAL_WORKSPACE_CLI_UPDATE_TIMEOUT_SECONDS:-180}" \
    TERMINAL_WORKSPACE_NPM_COMMAND="${TERMINAL_WORKSPACE_NPM_COMMAND:-npm}" \
    TERMINAL_WORKSPACE_CLI_BIN_DIR="${CLI_BIN_DIR}" \
    TERMINAL_WORKSPACE_CLI_INSTALL_ROOT="${CLI_INSTALL_ROOT}" \
    /usr/local/bin/terminal-workspace-update-agent-clis; then
    log "CLI refresh helper failed unexpectedly; continuing so SSHD can start with image fallback commands"
  fi
}

WORKSPACE_USER="${WORKSPACE_USER:-agent}"
WORKSPACE_HOME="${WORKSPACE_HOME:-/home/${WORKSPACE_USER}}"
WORKSPACE_DIR="${WORKSPACE_DIR:-/workspace}"
CLI_BIN_DIR="${TERMINAL_WORKSPACE_CLI_BIN_DIR:-/usr/local/share/terminal-workspace/bin}"
CLI_INSTALL_ROOT="${TERMINAL_WORKSPACE_CLI_INSTALL_ROOT:-/usr/local/share/terminal-workspace/clis}"
AUTHORIZED_KEYS_FILE="${AUTHORIZED_KEYS_FILE:-/run/secrets/terminal-workspace/authorized_keys}"
BROWSERLESS_WS_ENDPOINT="${BROWSERLESS_WS_ENDPOINT:-}"

ensure_root
validate_user
validate_browserless_endpoint
initialize_directories
install_authorized_keys
write_runtime_profile
normalize_github_pat_env
write_runtime_env_file

ssh-keygen -A
run_bootstrap
run_cli_update

log "starting SSHD on port 2222"
exec "$@"
