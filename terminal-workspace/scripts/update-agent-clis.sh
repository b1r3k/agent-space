#!/usr/bin/env bash
set -euo pipefail

log() {
  printf '[terminal-workspace cli-update] %s\n' "$*" >&2
}

write_status_row() {
  local tool="$1"
  local source="$2"
  local status="$3"
  local target="$4"
  local version="$5"
  local command_path="$6"
  local message="$7"

  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "${tool}" \
    "${source}" \
    "${status}" \
    "${target}" \
    "${version}" \
    "${command_path}" \
    "${message}" >> "${STATUS_TMP}"
}

path_without_cli_bin() {
  local item
  local next_path=""
  local -a path_items

  IFS=: read -r -a path_items <<< "${PATH:-}"
  for item in "${path_items[@]}"; do
    if [[ -z "${item}" || "${item}" == "${CLI_BIN_DIR}" ]]; then
      continue
    fi

    if [[ -z "${next_path}" ]]; then
      next_path="${item}"
    else
      next_path="${next_path}:${item}"
    fi
  done

  printf '%s' "${next_path}"
}

version_output() {
  local command_path="$1"
  local output

  if [[ -z "${command_path}" || ! -x "${command_path}" ]]; then
    return 1
  fi

  if ! output="$("${command_path}" --version 2>/dev/null)"; then
    return 1
  fi

  output="${output//$'\r'/}"
  output="${output//$'\n'/ }"
  output="${output#"${output%%[![:space:]]*}"}"
  output="${output%"${output##*[![:space:]]}"}"

  if [[ -z "${output}" ]]; then
    return 1
  fi

  printf '%s' "${output}"
}

fallback_command() {
  local tool="$1"
  local fallback_path

  fallback_path="$(PATH="${FALLBACK_PATH}" command -v "${tool}" 2>/dev/null || true)"
  if [[ -n "${fallback_path}" ]]; then
    printf '%s' "${fallback_path}"
  fi
}

record_fallback() {
  local tool="$1"
  local target="$2"
  local status="$3"
  local message="$4"
  local command_path version

  rm -f "${CLI_BIN_DIR}/${tool}"

  command_path="$(fallback_command "${tool}")"
  if [[ -n "${command_path}" ]] && version="$(version_output "${command_path}")"; then
    write_status_row "${tool}" "fallback" "${status}" "${target}" "${version}" "${command_path}" "${message}"
    log "${tool}: using fallback ${command_path} (${version}); ${message}"
  elif [[ -n "${command_path}" ]]; then
    write_status_row "${tool}" "fallback" "fallback_validation_failed" "${target}" "" "${command_path}" "${message}"
    log "${tool}: fallback command failed validation at ${command_path}; ${message}"
  else
    write_status_row "${tool}" "missing" "fallback_missing" "${target}" "" "" "${message}"
    log "${tool}: no fallback command found; ${message}"
  fi
}

install_package() {
  local package_target="$1"
  local prefix="$2"

  timeout "${UPDATE_TIMEOUT_SECONDS}" \
    "${NPM_COMMAND}" install --global --prefix "${prefix}" "${package_target}"
}

refresh_tool() {
  local tool="$1"
  local package_name="$2"
  local target="$3"
  local prefix="${INSTALL_ROOT}/${tool}"
  local package_target="${package_name}@${target}"
  local candidate="${prefix}/bin/${tool}"
  local link_path="${CLI_BIN_DIR}/${tool}"
  local link_tmp="${link_path}.tmp"
  local version

  rm -f "${link_path}" "${link_tmp}"
  install -d -m 0755 "${prefix}" "${CLI_BIN_DIR}"

  if ! install_package "${package_target}" "${prefix}" >/tmp/terminal-workspace-cli-update-install.log 2>&1; then
    record_fallback "${tool}" "${target}" "install_failed" "install failed for ${package_target}"
    return 0
  fi

  if ! version="$(version_output "${candidate}")"; then
    record_fallback "${tool}" "${target}" "validation_failed" "installed command failed --version validation"
    return 0
  fi

  ln -s "${candidate}" "${link_tmp}"
  mv -f "${link_tmp}" "${link_path}"

  write_status_row "${tool}" "refreshed" "ok" "${target}" "${version}" "${link_path}" "installed ${package_target}"
  log "${tool}: using refreshed ${link_path} (${version})"
}

if [[ "$(id -u)" -eq 0 ]]; then
  log "refusing to run as root; run this helper as the workspace user"
  exit 64
fi

if [[ -z "${HOME:-}" ]]; then
  log "HOME must be set"
  exit 64
fi

POLICY="${TERMINAL_WORKSPACE_CLI_UPDATE_POLICY:-auto}"
CODEX_TARGET="${TERMINAL_WORKSPACE_CODEX_VERSION:-latest}"
OPENCODE_TARGET="${TERMINAL_WORKSPACE_OPENCODE_VERSION:-latest}"
NPM_COMMAND="${TERMINAL_WORKSPACE_NPM_COMMAND:-npm}"
UPDATE_TIMEOUT_SECONDS="${TERMINAL_WORKSPACE_CLI_UPDATE_TIMEOUT_SECONDS:-180}"
CLI_BIN_DIR="${TERMINAL_WORKSPACE_CLI_BIN_DIR:-/usr/local/share/terminal-workspace/bin}"
INSTALL_ROOT="${TERMINAL_WORKSPACE_CLI_INSTALL_ROOT:-/usr/local/share/terminal-workspace/clis}"
STATE_DIR="${TERMINAL_WORKSPACE_STATE_DIR:-${HOME}/.terminal-workspace}"
STATUS_FILE="${TERMINAL_WORKSPACE_TOOL_STATUS_FILE:-${STATE_DIR}/tool-status.tsv}"
STATUS_TMP="${STATUS_FILE}.tmp"
FALLBACK_PATH="$(path_without_cli_bin)"

install -d -m 0755 "${CLI_BIN_DIR}" "${INSTALL_ROOT}" "${STATE_DIR}"
: > "${STATUS_TMP}"
printf 'tool\tsource\tstatus\ttarget\tversion\tcommand\tmessage\n' >> "${STATUS_TMP}"

case "${POLICY}" in
  auto)
    refresh_tool "codex" "@openai/codex" "${CODEX_TARGET}"
    refresh_tool "opencode" "opencode-ai" "${OPENCODE_TARGET}"
    ;;
  disabled)
    record_fallback "codex" "${CODEX_TARGET}" "disabled" "CLI refresh disabled by policy"
    record_fallback "opencode" "${OPENCODE_TARGET}" "disabled" "CLI refresh disabled by policy"
    ;;
  *)
    log "unknown TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=${POLICY}; using fallback commands"
    record_fallback "codex" "${CODEX_TARGET}" "policy_invalid" "unknown update policy: ${POLICY}"
    record_fallback "opencode" "${OPENCODE_TARGET}" "policy_invalid" "unknown update policy: ${POLICY}"
    ;;
esac

mv -f "${STATUS_TMP}" "${STATUS_FILE}"
