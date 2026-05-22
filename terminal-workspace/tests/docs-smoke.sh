#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

for file in \
  "${ROOT_DIR}/terminal-workspace/README.md" \
  "${ROOT_DIR}/docs/terminal-workspace.md" \
  "${ROOT_DIR}/README.md" \
  "${ROOT_DIR}/docs/architecture.md"; do
  test -f "${file}"
done

grep -q "kubectl port-forward" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "kubectl apply -k terminal-workspace/k8s/base" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "kubectl rollout status statefulset/terminal-workspace" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "ssh -i ./terminal-workspace-key -p 2222 agent@127.0.0.1" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "tmux" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "tmux attach -t codex" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "tmux new -s codex" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "tmux new -s opencode" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "Browserless" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "Do not expose SSH publicly" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "ForwardAgent yes" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "RemoteForward 127.0.0.1:42222 127.0.0.1:8080" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "Do not commit real tokens or bake them into image layers" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "GITHUB_PAT" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "maps \`GITHUB_PAT\` to \`GH_TOKEN\`" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "GitHub personal access token" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "terminal-workspace-tool-status" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=disabled" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "TERMINAL_WORKSPACE_CODEX_VERSION" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "TERMINAL_WORKSPACE_OPENCODE_VERSION" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "same image can run different Codex or OpenCode versions" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "image-baked fallback" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "v1.0.0-rc.1" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "semver" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -Fq "extract: '\$version'" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q ">=1.0.0-0 <2.0.0" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "Terminal Workspace" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "tmux" "${ROOT_DIR}/docs/terminal-workspace.md"
grep -q "Codex" "${ROOT_DIR}/terminal-workspace/README.md"
grep -q "OpenCode" "${ROOT_DIR}/terminal-workspace/README.md"
grep -q "terminal-workspace-tool-status" "${ROOT_DIR}/terminal-workspace/README.md"
grep -q "startup refresh" "${ROOT_DIR}/docs/architecture.md"
grep -q "terminal workspace" "${ROOT_DIR}/README.md"

if grep -R -E "open CloudCLI|localhost:3001|Xvfb|Chromium" \
  "${ROOT_DIR}/terminal-workspace/README.md" \
  "${ROOT_DIR}/docs/terminal-workspace.md" >/dev/null; then
  echo "terminal workspace docs route users through UI/browser workflow" >&2
  exit 1
fi
