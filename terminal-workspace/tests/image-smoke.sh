#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE="${TERMINAL_WORKSPACE_IMAGE:-terminal-workspace:smoke}"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required for image smoke tests" >&2
  exit 127
fi

docker build -t "${IMAGE}" "${ROOT_DIR}/terminal-workspace"

volumes_json="$(docker image inspect "${IMAGE}" --format '{{json .Config.Volumes}}')"
python3 - "${volumes_json}" <<'PY'
import json
import sys

volumes = set((json.loads(sys.argv[1]) or {}).keys())
expected = {
    "/home/agent",
    "/usr/local/share/terminal-workspace",
    "/workspace",
}
missing = sorted(expected.difference(volumes))
if missing:
    raise SystemExit(f"missing declared image volumes: {missing}")
PY

docker run --rm --entrypoint /bin/bash "${IMAGE}" -lc '
  set -euo pipefail

  for command in codex opencode terminal-workspace-tool-status gh git ssh sshd tmux node npm python3 jq rg; do
    command -v "${command}" >/dev/null
  done

  id agent >/dev/null
  test "$(getent passwd 1000 | cut -d: -f1)" = agent
  test -d /workspace
  test -d /home/agent
  runuser -u agent -- test -w /usr/local/share/terminal-workspace
  runuser -u agent -- test -w /usr/local/share/terminal-workspace/bin
  test "$(cat /opt/terminal-workspace/version)" = "v1.0.0-rc.1"
  test -r /etc/profile.d/terminal-workspace-motd.sh

  runuser -u agent -- bash -ilc "exit" >/tmp/terminal-workspace-motd.out 2>&1
  grep -q "Terminal Workspace v1.0.0-rc.1" /tmp/terminal-workspace-motd.out
  test "$(grep -c "Terminal Workspace v1.0.0-rc.1" /tmp/terminal-workspace-motd.out)" = "1"
  grep -q "tmux" /tmp/terminal-workspace-motd.out
  grep -q "codex" /tmp/terminal-workspace-motd.out
  grep -q "opencode" /tmp/terminal-workspace-motd.out

  bootstrapped_home="$(mktemp -d)"
  chown agent:agent "${bootstrapped_home}"
  runuser -u agent -- env \
    HOME="${bootstrapped_home}" \
    WORKSPACE_DIR=/workspace \
    TERMINAL_WORKSPACE_CLI_BIN_DIR=/usr/local/share/terminal-workspace/bin \
    terminal-workspace-bootstrap >/tmp/terminal-workspace-bootstrap.log 2>&1
  runuser -u agent -- env HOME="${bootstrapped_home}" bash -ilc "exit" >/tmp/terminal-workspace-bootstrapped-motd.out 2>&1
  test "$(grep -c "Terminal Workspace v1.0.0-rc.1" /tmp/terminal-workspace-bootstrapped-motd.out)" = "1"

  for forbidden in claude-code-ui cloudcli chromium chromium-browser google-chrome Xvfb xvfb-run playwright; do
    if command -v "${forbidden}" >/dev/null 2>&1; then
      echo "forbidden terminal-workspace command found: ${forbidden}" >&2
      exit 1
    fi
  done

  for package in chromium chromium-common chromium-sandbox chromium-driver xvfb; do
    if dpkg-query -W "${package}" >/dev/null 2>&1; then
      echo "forbidden browser package found in terminal workspace image: ${package}" >&2
      exit 1
    fi
  done

  for path in /app/claude-code-ui /opt/cloudcli /ms-playwright /root/.cache/ms-playwright; do
    if test -e "${path}"; then
      echo "forbidden UI/browser runtime artifact found: ${path}" >&2
      exit 1
    fi
  done

  if compgen -G "/etc/ssh/ssh_host_*" >/dev/null; then
    echo "ssh host keys must be generated at runtime, not baked into the image" >&2
    exit 1
  fi
'
