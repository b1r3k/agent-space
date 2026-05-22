#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE="${TERMINAL_WORKSPACE_IMAGE:-terminal-workspace:smoke}"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required for CLI update smoke tests" >&2
  exit 127
fi

if ! docker image inspect "${IMAGE}" >/dev/null 2>&1; then
  docker build -t "${IMAGE}" "${ROOT_DIR}/terminal-workspace"
fi

tmpdir="$(mktemp -d)"
cleanup() {
  rm -rf "${tmpdir}"
}
trap cleanup EXIT

cat > "${tmpdir}/fake-npm" <<'FAKE_NPM'
#!/usr/bin/env bash
set -euo pipefail

prefix=""
package=""

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --prefix)
      prefix="$2"
      shift 2
      ;;
    install|i|--global|-g)
      shift
      ;;
    *)
      package="$1"
      shift
      ;;
  esac
done

if [[ -z "${prefix}" || -z "${package}" ]]; then
  echo "fake npm missing prefix or package" >&2
  exit 2
fi

case "${package}" in
  @openai/codex@*) tool=codex ;;
  opencode-ai@*) tool=opencode ;;
  *)
    echo "unexpected package target: ${package}" >&2
    exit 2
    ;;
esac

printf '%s\n' "${package}" >> "${FAKE_NPM_LOG}"

case "${FAKE_NPM_MODE:-success}" in
  fail)
    exit 42
    ;;
  mixed)
    if [[ "${tool}" == "opencode" ]]; then
      exit 43
    fi
    ;;
esac

mkdir -p "${prefix}/bin"

if [[ "${FAKE_NPM_MODE:-success}" == "broken-${tool}" ]]; then
  cat > "${prefix}/bin/${tool}" <<'BROKEN'
#!/usr/bin/env bash
exit 44
BROKEN
else
  cat > "${prefix}/bin/${tool}" <<WORKING
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  printf '%s\n' "${tool} fake ${package##*@}"
else
  printf '%s\n' "${tool} fake command"
fi
WORKING
fi

chmod 0755 "${prefix}/bin/${tool}"
FAKE_NPM
chmod 0755 "${tmpdir}/fake-npm"

run_helper() {
  local home_dir="$1"
  shift

  mkdir -p "${home_dir}" "${home_dir}-agent-bin" "${home_dir}-agent-tools"
  chmod 0777 "${home_dir}" "${home_dir}-agent-bin" "${home_dir}-agent-tools"

  docker run --rm \
    --user agent \
    --entrypoint /bin/bash \
    -e HOME=/home/agent \
    -e PATH="/usr/local/terminal-workspace/bin:/home/agent/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    -e TERMINAL_WORKSPACE_NPM_COMMAND=/tmp/fake-npm \
    -e FAKE_NPM_LOG=/home/agent/fake-npm.log \
    "$@" \
    -v "${home_dir}:/home/agent" \
    -v "${home_dir}-agent-bin:/usr/local/terminal-workspace/bin" \
    -v "${home_dir}-agent-tools:/usr/local/share/terminal-workspace" \
    -v "${tmpdir}/fake-npm:/tmp/fake-npm:ro" \
    "${IMAGE}" \
    -c 'terminal-workspace-update-agent-clis'
}

check_commands() {
  local home_dir="$1"
  local command="$2"
  shift
  shift

  mkdir -p "${home_dir}" "${home_dir}-agent-bin" "${home_dir}-agent-tools"
  chmod 0777 "${home_dir}" "${home_dir}-agent-bin" "${home_dir}-agent-tools"

  if ! docker run --rm \
    --user agent \
    --entrypoint /bin/bash \
    -e HOME=/home/agent \
    -e PATH="/usr/local/terminal-workspace/bin:/home/agent/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    -v "${home_dir}:/home/agent" \
    -v "${home_dir}-agent-bin:/usr/local/terminal-workspace/bin" \
    -v "${home_dir}-agent-tools:/usr/local/share/terminal-workspace" \
    "${IMAGE}" \
    -c "${command}"; then
    docker run --rm \
      --user agent \
      --entrypoint /bin/bash \
      -e HOME=/home/agent \
      -e PATH="/usr/local/terminal-workspace/bin:/home/agent/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
      -v "${home_dir}:/home/agent" \
      -v "${home_dir}-agent-bin:/usr/local/terminal-workspace/bin" \
      -v "${home_dir}-agent-tools:/usr/local/share/terminal-workspace" \
      "${IMAGE}" \
      -c 'printf "PATH=%s\n" "$PATH" >&2; ls -l /usr/local/terminal-workspace/bin >&2 || true; ls -l /usr/local/share/terminal-workspace/clis/codex/bin /usr/local/share/terminal-workspace/clis/opencode/bin >&2 || true; command -v codex >&2 || true; command -v opencode >&2 || true'
    exit 1
  fi
}

assert_status() {
  local home_dir="$1"
  local expected="$2"

  if ! grep -Fq "${expected}" "${home_dir}/.terminal-workspace/tool-status.tsv"; then
    echo "missing status line: ${expected}" >&2
    cat "${home_dir}/.terminal-workspace/tool-status.tsv" >&2 || true
    exit 1
  fi
}

success_home="${tmpdir}/success-home"
run_helper "${success_home}" -e FAKE_NPM_MODE=success
assert_status "${success_home}" $'codex\trefreshed\tok\tlatest\tcodex fake latest'
assert_status "${success_home}" $'opencode\trefreshed\tok\tlatest\topencode fake latest'
check_commands "${success_home}" 'test "$(command -v codex)" = "/usr/local/terminal-workspace/bin/codex"'
check_commands "${success_home}" 'test "$(command -v opencode)" = "/usr/local/terminal-workspace/bin/opencode"'
check_commands "${success_home}" 'codex --version | grep -q "codex fake latest"'
check_commands "${success_home}" 'opencode --version | grep -q "opencode fake latest"'
check_commands "${success_home}" 'terminal-workspace-tool-status | grep -q "codex.*source=refreshed.*status=ok.*target=latest"'
check_commands "${success_home}" 'terminal-workspace-tool-status | grep -q "opencode.*source=refreshed.*status=ok.*target=latest"'

failure_home="${tmpdir}/failure-home"
run_helper "${failure_home}" -e FAKE_NPM_MODE=fail
assert_status "${failure_home}" $'codex\tfallback\tinstall_failed\tlatest'
assert_status "${failure_home}" $'opencode\tfallback\tinstall_failed\tlatest'
check_commands "${failure_home}" 'test "$(command -v codex)" != "/usr/local/terminal-workspace/bin/codex" && codex --version >/dev/null'
check_commands "${failure_home}" 'test "$(command -v opencode)" != "/usr/local/terminal-workspace/bin/opencode" && opencode --version >/dev/null'
check_commands "${failure_home}" 'terminal-workspace-tool-status | grep -q "codex.*source=fallback.*status=install_failed.*target=latest"'
check_commands "${failure_home}" 'terminal-workspace-tool-status | grep -q "opencode.*source=fallback.*status=install_failed.*target=latest"'

broken_home="${tmpdir}/broken-home"
run_helper "${broken_home}" -e FAKE_NPM_MODE=broken-opencode
assert_status "${broken_home}" $'codex\trefreshed\tok\tlatest\tcodex fake latest'
assert_status "${broken_home}" $'opencode\tfallback\tvalidation_failed\tlatest'
check_commands "${broken_home}" 'test "$(command -v opencode)" != "/usr/local/terminal-workspace/bin/opencode" && opencode --version >/dev/null'

mixed_home="${tmpdir}/mixed-home"
run_helper "${mixed_home}" -e FAKE_NPM_MODE=mixed
assert_status "${mixed_home}" $'codex\trefreshed\tok\tlatest\tcodex fake latest'
assert_status "${mixed_home}" $'opencode\tfallback\tinstall_failed\tlatest'
check_commands "${mixed_home}" 'codex --version | grep -q "codex fake latest"'
check_commands "${mixed_home}" 'test "$(command -v opencode)" != "/usr/local/terminal-workspace/bin/opencode" && opencode --version >/dev/null'
check_commands "${mixed_home}" 'terminal-workspace-tool-status | grep -q "codex.*source=refreshed.*status=ok.*target=latest"'
check_commands "${mixed_home}" 'terminal-workspace-tool-status | grep -q "opencode.*source=fallback.*status=install_failed.*target=latest"'

pinned_home="${tmpdir}/pinned-home"
run_helper "${pinned_home}" \
  -e FAKE_NPM_MODE=success \
  -e TERMINAL_WORKSPACE_CODEX_VERSION=0.1.2 \
  -e TERMINAL_WORKSPACE_OPENCODE_VERSION=1.2.3
grep -Fxq '@openai/codex@0.1.2' "${pinned_home}/fake-npm.log"
grep -Fxq 'opencode-ai@1.2.3' "${pinned_home}/fake-npm.log"
assert_status "${pinned_home}" $'codex\trefreshed\tok\t0.1.2\tcodex fake 0.1.2'
assert_status "${pinned_home}" $'opencode\trefreshed\tok\t1.2.3\topencode fake 1.2.3'

disabled_home="${tmpdir}/disabled-home"
run_helper "${disabled_home}" \
  -e FAKE_NPM_MODE=success \
  -e TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=disabled
assert_status "${disabled_home}" $'codex\tfallback\tdisabled\tlatest'
assert_status "${disabled_home}" $'opencode\tfallback\tdisabled\tlatest'
test ! -e "${disabled_home}/fake-npm.log"
check_commands "${disabled_home}" 'test "$(command -v codex)" != "/usr/local/terminal-workspace/bin/codex" && codex --version >/dev/null'
check_commands "${disabled_home}" 'test "$(command -v opencode)" != "/usr/local/terminal-workspace/bin/opencode" && opencode --version >/dev/null'
check_commands "${disabled_home}" 'terminal-workspace-tool-status | grep -q "codex.*source=fallback.*status=disabled.*target=latest"'
check_commands "${disabled_home}" 'terminal-workspace-tool-status | grep -q "opencode.*source=fallback.*status=disabled.*target=latest"'

missing_status_home="${tmpdir}/missing-status-home"
mkdir -p "${missing_status_home}"
chmod 0777 "${missing_status_home}"
check_commands "${missing_status_home}" 'terminal-workspace-tool-status | grep -q "codex.*source=live.*status=status_missing.*target=unknown"'
check_commands "${missing_status_home}" 'terminal-workspace-tool-status | grep -q "opencode.*source=live.*status=status_missing.*target=unknown"'
