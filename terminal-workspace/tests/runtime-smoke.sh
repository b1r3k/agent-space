#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE="${TERMINAL_WORKSPACE_IMAGE:-terminal-workspace:smoke}"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required for runtime smoke tests" >&2
  exit 127
fi

if ! docker image inspect "${IMAGE}" >/dev/null 2>&1; then
  docker build -t "${IMAGE}" "${ROOT_DIR}/terminal-workspace"
fi

tmpdir="$(mktemp -d)"
cid=""
ssh_agent_pid=""
http_pid=""
tunnel_pid=""
cleanup() {
  if [[ -n "${tunnel_pid}" ]]; then
    kill "${tunnel_pid}" >/dev/null 2>&1 || true
  fi
  if [[ -n "${http_pid}" ]]; then
    kill "${http_pid}" >/dev/null 2>&1 || true
  fi
  if [[ -n "${ssh_agent_pid}" ]]; then
    SSH_AGENT_PID="${ssh_agent_pid}" ssh-agent -k >/dev/null 2>&1 || true
  fi
  if [[ -n "${cid}" ]]; then
    docker rm -f "${cid}" >/dev/null 2>&1 || true
  fi
  rm -rf "${tmpdir}"
}
trap cleanup EXIT

ssh-keygen -q -t ed25519 -N "" -f "${tmpdir}/id_ed25519"
eval "$(ssh-agent -s)" >/dev/null
ssh_agent_pid="${SSH_AGENT_PID}"
ssh-add "${tmpdir}/id_ed25519" >/dev/null

cat > "${tmpdir}/fake-npm" <<'FAKE_NPM'
#!/usr/bin/env bash
set -euo pipefail

mode="${0##*-}"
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

case "${mode}" in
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
case "${tool}" in
  codex)
    version_output="codex-cli 9.9.9 runtime"
    ;;
  opencode)
    version_output="9.9.9 runtime"
    ;;
esac

cat > "${prefix}/bin/${tool}" <<WORKING
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  printf '%s\n' "${version_output}"
else
  printf '%s\n' "${tool} runtime fake command"
fi
WORKING
chmod 0755 "${prefix}/bin/${tool}"
FAKE_NPM
chmod 0755 "${tmpdir}/fake-npm"
for mode in success fail mixed; do
  cp "${tmpdir}/fake-npm" "${tmpdir}/fake-npm-${mode}"
  chmod 0755 "${tmpdir}/fake-npm-${mode}"
done

start_container() {
  local mode="$1"

  docker run -d \
    -p 127.0.0.1::2222 \
    -e AUTHORIZED_KEYS="$(cat "${tmpdir}/id_ed25519.pub")" \
    -e GITHUB_PAT=runtime-github-pat-secret \
    -e TERMINAL_WORKSPACE_NPM_COMMAND="/tmp/fake-npm-${mode}" \
    -v "${tmpdir}/fake-npm-${mode}:/tmp/fake-npm-${mode}:ro" \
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

assert_tool_source() {
  local port="$1"
  local tool="$2"
  local source="$3"

  ssh_command "${port}" "awk -F '\\t' '\$1 == \"${tool}\" && \$2 == \"${source}\" { found = 1 } END { exit !found }' \"\$HOME/.terminal-workspace/tool-status.tsv\""
}

assert_command_source() {
  local port="$1"
  local tool="$2"
  local source="$3"

  if [[ "${source}" == "refreshed" ]]; then
    ssh_command "${port}" "test \"\$(command -v ${tool})\" = \"/usr/local/share/terminal-workspace/bin/${tool}\" && ${tool} --version >/dev/null"
  else
    ssh_command "${port}" "test \"\$(command -v ${tool})\" != \"/usr/local/share/terminal-workspace/bin/${tool}\" && ${tool} --version >/dev/null"
  fi
}

run_refresh_scenario() {
  local mode="$1"
  local expected_codex_source="$2"
  local expected_opencode_source="$3"
  local scenario_cid scenario_port

  scenario_cid="$(start_container "${mode}")"
  cid="${scenario_cid}"
  scenario_port="$(docker port "${scenario_cid}" 2222/tcp | sed -E 's/.*:([0-9]+)$/\1/')"
  wait_for_ssh "${scenario_port}"
  assert_tool_source "${scenario_port}" codex "${expected_codex_source}"
  assert_tool_source "${scenario_port}" opencode "${expected_opencode_source}"
  ssh_command "${scenario_port}" "terminal-workspace-tool-status | grep -q 'codex.*source=${expected_codex_source}'"
  ssh_command "${scenario_port}" "terminal-workspace-tool-status | grep -q 'opencode.*source=${expected_opencode_source}'"
  assert_command_source "${scenario_port}" codex "${expected_codex_source}"
  assert_command_source "${scenario_port}" opencode "${expected_opencode_source}"
  docker rm -f "${scenario_cid}" >/dev/null
  cid=""
}

set +e
docker run --rm "${IMAGE}" >/tmp/terminal-workspace-empty-auth.log 2>&1
empty_auth_status=$?
set -e
if [[ "${empty_auth_status}" -eq 0 ]]; then
  echo "container started without authorized SSH keys" >&2
  exit 1
fi
if ! grep -qi "authorized" /tmp/terminal-workspace-empty-auth.log; then
  echo "missing authorized-key failure was not explicit" >&2
  cat /tmp/terminal-workspace-empty-auth.log >&2
  exit 1
fi

set +e
docker run --rm \
  -e AUTHORIZED_KEYS="ssh-ed25519 REPLACE_WITH_OPERATOR_PUBLIC_KEY terminal-workspace" \
  "${IMAGE}" >/tmp/terminal-workspace-bad-auth.log 2>&1
bad_auth_status=$?
set -e
if [[ "${bad_auth_status}" -eq 0 ]]; then
  echo "container started with malformed authorized SSH keys" >&2
  exit 1
fi
if ! grep -qi "malformed" /tmp/terminal-workspace-bad-auth.log; then
  echo "malformed authorized-key failure was not explicit" >&2
  cat /tmp/terminal-workspace-bad-auth.log >&2
  exit 1
fi

cid="$(start_container success)"

port="$(docker port "${cid}" 2222/tcp | sed -E 's/.*:([0-9]+)$/\1/')"
ssh_base=(
  ssh
  -i "${tmpdir}/id_ed25519"
  -p "${port}"
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o LogLevel=ERROR
  agent@127.0.0.1
)
ssh_forward_agent=(
  ssh
  -A
  -i "${tmpdir}/id_ed25519"
  -p "${port}"
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o LogLevel=ERROR
  agent@127.0.0.1
)

ssh_ready=false
for _ in {1..40}; do
  if "${ssh_base[@]}" 'test -w /workspace && test -w "$HOME"' >/dev/null 2>&1; then
    ssh_ready=true
    break
  fi
  sleep 1
done
if [[ "${ssh_ready}" != "true" ]]; then
  echo "SSH did not become ready" >&2
  docker logs "${cid}" >&2 || true
  exit 1
fi

assert_tool_source "${port}" codex refreshed
assert_tool_source "${port}" opencode refreshed
ssh_command "${port}" "terminal-workspace-tool-status | grep -q 'codex.*source=refreshed'"
ssh_command "${port}" "terminal-workspace-tool-status | grep -q 'opencode.*source=refreshed'"
assert_command_source "${port}" codex refreshed
assert_command_source "${port}" opencode refreshed

"${ssh_base[@]}" 'tmux new-session -d -s smoke "sleep 300"'
"${ssh_base[@]}" 'tmux has-session -t smoke'
"${ssh_base[@]}" '! command -v sudo >/dev/null'
expected_agent_key="$(cut -d ' ' -f 1,2 "${tmpdir}/id_ed25519.pub")"
"${ssh_forward_agent[@]}" "test -S \"\${SSH_AUTH_SOCK}\" && ssh-add -L | grep -Fq '${expected_agent_key}'"

printf 'remote-forward-ok\n' > "${tmpdir}/remote-forward.txt"
local_http_port="$(
  python3 - <<'PY'
import socket

with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
)"
python3 -m http.server "${local_http_port}" --bind 127.0.0.1 --directory "${tmpdir}" >"${tmpdir}/http.log" 2>&1 &
http_pid="$!"
remote_forward_port=42222
ssh \
  -i "${tmpdir}/id_ed25519" \
  -p "${port}" \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -o LogLevel=ERROR \
  -o ExitOnForwardFailure=yes \
  -N \
  -R "127.0.0.1:${remote_forward_port}:127.0.0.1:${local_http_port}" \
  agent@127.0.0.1 &
tunnel_pid="$!"
sleep 2
if ! kill -0 "${tunnel_pid}" >/dev/null 2>&1; then
  wait "${tunnel_pid}"
fi
"${ssh_base[@]}" "curl -fsS --max-time 5 http://127.0.0.1:${remote_forward_port}/remote-forward.txt | grep -q remote-forward-ok"

"${ssh_base[@]}" 'git init -q /workspace/smoke-repo'
"${ssh_base[@]}" 'tmux new-session -d -s codex-smoke "cd /workspace/smoke-repo && codex --version > /tmp/codex-smoke.out 2>&1"'
"${ssh_base[@]}" 'tmux new-session -d -s opencode-smoke "cd /workspace/smoke-repo && opencode --version > /tmp/opencode-smoke.out 2>&1"'
"${ssh_base[@]}" 'for i in $(seq 1 20); do test -s /tmp/codex-smoke.out && test -s /tmp/opencode-smoke.out && exit 0; sleep 1; done; exit 1'
"${ssh_base[@]}" 'grep -q "codex" /tmp/codex-smoke.out && grep -Eq "^[0-9]+\\.[0-9]+\\.[0-9]+" /tmp/opencode-smoke.out'
"${ssh_base[@]}" 'test -d "$HOME/.codex" && test -f "$HOME/.codex/config.toml"'
"${ssh_base[@]}" 'test -d "$HOME/.config/opencode"'
"${ssh_base[@]}" 'bash -lc '"'"'test "$GITHUB_PAT" = runtime-github-pat-secret && test "$GH_TOKEN" = runtime-github-pat-secret'"'"''

docker rm -f "${cid}" >/dev/null
cid=""

run_refresh_scenario fail fallback fallback
run_refresh_scenario mixed refreshed fallback
