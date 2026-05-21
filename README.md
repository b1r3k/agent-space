# Muxsture

Muxsture currently contains a terminal workspace artifact for running coding agents inside Kubernetes.

## Terminal Workspace

The terminal workspace is a small SSH/tmux environment with Codex, OpenCode, GitHub CLI, git, and common command-line development tools. It is designed for one long-running Kubernetes workspace pod with persistent home and repository storage.

Codex and OpenCode refresh on startup into persisted user space when possible, with image-baked fallback commands still available. Use `terminal-workspace-tool-status` inside the workspace to see the active versions.

Start with:

```bash
docker build -t terminal-workspace:latest terminal-workspace
terminal-workspace/tests/run-all.sh
```

See [terminal-workspace/README.md](terminal-workspace/README.md) for the quickstart and [docs/terminal-workspace.md](docs/terminal-workspace.md) for the operator guide.
