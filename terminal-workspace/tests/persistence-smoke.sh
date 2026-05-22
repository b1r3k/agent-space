#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE="${TERMINAL_WORKSPACE_IMAGE:-terminal-workspace:smoke}"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required for persistence smoke tests" >&2
  exit 127
fi

if ! docker image inspect "${IMAGE}" >/dev/null 2>&1; then
  docker build -t "${IMAGE}" "${ROOT_DIR}/terminal-workspace"
fi

tmpdir="$(mktemp -d)"
cid=""
cleanup() {
  if [[ -n "${cid}" ]]; then
    docker rm -f "${cid}" >/dev/null 2>&1 || true
  fi
  rm -rf "${tmpdir}"
}
trap cleanup EXIT

mkdir -p "${tmpdir}/home" "${tmpdir}/workspace"
ssh-keygen -q -t ed25519 -N "" -f "${tmpdir}/id_ed25519"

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

case "${package}" in
  @openai/codex@*) tool=codex ;;
  opencode-ai@*) tool=opencode ;;
  *)
    echo "unexpected package target: ${package}" >&2
    exit 2
    ;;
esac

mkdir -p "${prefix}/bin"
case "${tool}" in
  codex)
    version_output="codex-cli 9.9.9 persistence"
    ;;
  opencode)
    version_output="9.9.9 persistence"
    ;;
esac

cat > "${prefix}/bin/${tool}" <<WORKING
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  printf '%s\n' "${version_output}"
else
  printf '%s\n' "${tool} persistence fake command"
fi
WORKING
chmod 0755 "${prefix}/bin/${tool}"
FAKE_NPM
chmod 0755 "${tmpdir}/fake-npm"

set +e
docker run --rm \
  -e AUTHORIZED_KEYS="$(cat "${tmpdir}/id_ed25519.pub")" \
  -e BROWSERLESS_WS_ENDPOINT="wss://" \
  "${IMAGE}" >/tmp/terminal-workspace-browserless.log 2>&1
browserless_status=$?
set -e
if [[ "${browserless_status}" -eq 0 ]]; then
  echo "malformed Browserless endpoint did not fail validation" >&2
  exit 1
fi
if ! grep -qi "Browserless" /tmp/terminal-workspace-browserless.log; then
  echo "malformed Browserless failure was not explicit" >&2
  cat /tmp/terminal-workspace-browserless.log >&2
  exit 1
fi

start_container() {
  docker run -d \
    -p 127.0.0.1::2222 \
    -e AUTHORIZED_KEYS="$(cat "${tmpdir}/id_ed25519.pub")" \
    -e OPENAI_API_KEY="${OPENAI_API_KEY:-}" \
    -e TERMINAL_WORKSPACE_EXPORT_ENV="${TERMINAL_WORKSPACE_EXPORT_ENV:-BROWSERLESS_WS_ENDPOINT GITHUB_PAT GH_TOKEN GITHUB_TOKEN}" \
    -e TERMINAL_WORKSPACE_NPM_COMMAND=/tmp/fake-npm \
    -v "${tmpdir}/home:/home/agent" \
    -v "${tmpdir}/workspace:/workspace" \
    -v "${tmpdir}/fake-npm:/tmp/fake-npm:ro" \
    "${IMAGE}"
}

ssh_command() {
  local port="$1"
  shift
  ssh \
    -i "${tmpdir}/id_ed25519" \
    -p "${port}" \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o LogLevel=ERROR \
    agent@127.0.0.1 \
    "$@"
}

wait_for_ssh() {
  local port="$1"
  for _ in {1..40}; do
    if ssh_command "${port}" 'test -w /workspace && test -w "$HOME"' >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  docker logs "${cid}" >&2 || true
  return 1
}

cid="$(start_container)"
port="$(docker port "${cid}" 2222/tcp | sed -E 's/.*:([0-9]+)$/\1/')"
wait_for_ssh "${port}"
ssh_command "${port}" 'mkdir -p "$HOME/.config/gh" "$HOME/.config/opencode" /workspace/repo && printf smoke > "$HOME/.config/gh/hosts.yml" && printf smoke > "$HOME/.config/opencode/persisted" && git init -q /workspace/repo && printf smoke > /workspace/repo/README.md'
docker rm -f "${cid}" >/dev/null
cid=""

OPENAI_API_KEY=runtime-secret
TERMINAL_WORKSPACE_EXPORT_ENV=OPENAI_API_KEY
cid="$(start_container)"
unset OPENAI_API_KEY
unset TERMINAL_WORKSPACE_EXPORT_ENV
port="$(docker port "${cid}" 2222/tcp | sed -E 's/.*:([0-9]+)$/\1/')"
wait_for_ssh "${port}"
ssh_command "${port}" 'test -f "$HOME/.config/gh/hosts.yml" && test -f "$HOME/.config/opencode/persisted" && test -f /workspace/repo/README.md && test -d /workspace/repo/.git'
ssh_command "${port}" 'test -z "${BROWSERLESS_WS_ENDPOINT:-}" && test "$(command -v codex)" = "/usr/local/share/terminal-workspace/bin/codex" && test "$(command -v opencode)" = "/usr/local/share/terminal-workspace/bin/opencode"'
ssh_command "${port}" 'terminal-workspace-tool-status | grep -q "codex.*source=refreshed" && terminal-workspace-tool-status | grep -q "opencode.*source=refreshed"'
ssh_command "${port}" 'bash -lc '"'"'test "$OPENAI_API_KEY" = runtime-secret && test "$(stat -c %a /run/terminal-workspace/env)" = 600 && ! grep -q runtime-secret /etc/profile.d/terminal-workspace.sh'"'"''
