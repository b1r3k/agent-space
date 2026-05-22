# Architecture

## Terminal Workspace Artifact

The terminal workspace is separate from any web workstation image or control plane. Its runtime contract is intentionally narrow:

```mermaid
flowchart LR
  Dev[Developer terminal] --> SSH[SSH Service]
  SSH --> Pod[StatefulSet pod]
  Pod --> SSHD[sshd]
  SSHD --> Tmux[tmux sessions]
  Tmux --> Codex[Codex CLI]
  Tmux --> OpenCode[OpenCode CLI]
  Pod --> Home[(home PVC)]
  Pod --> Work[(workspace PVC)]
  Tmux -. optional .-> Browserless[External Browserless endpoint]
```

The pod runs SSHD as the long-lived foreground service. Users connect over key-based SSH, start or attach tmux sessions, and run agent CLIs from the shell.

The startup refresh runs as an agent-owned CLI refresh step after persisted home initialization and before SSHD starts. Refreshed Codex and OpenCode packages are installed under `/usr/local/share/terminal-workspace`, and commands are linked from `/usr/local/share/terminal-workspace/bin` only after validation; otherwise the image-baked fallback commands stay active. The `terminal-workspace-tool-status` command reports the selected source and version for each tool.

## State

The Docker image advertises volumes for `/home/agent`, `/usr/local/share/terminal-workspace`, and `/workspace`. The Kubernetes base keeps deployment persistence simple with a `/home/agent` PVC for credentials/config and a `/workspace` PVC for working trees; refreshed CLI packages and selected command links under `/usr/local/share/terminal-workspace` are agent-writable and refreshed on pod start unless an operator adds a dedicated mount for that update tree.

## Networking

The base Service is `ClusterIP` and exposes SSH on port `2222`. Operators can use `kubectl port-forward` for private access, or add their own private network exposure. Public SSH access is outside the base manifest.

SSHD uses key-only authentication for the fixed `agent` user. SSH agent forwarding is enabled, and remote TCP forwarding is enabled with loopback-bound listeners by default.

## Browser Automation

Browser automation is an external integration point only. Tools may read `BROWSERLESS_WS_ENDPOINT` from runtime environment, but the terminal workspace does not bundle or manage browser infrastructure. GitHub PAT values supplied as `GITHUB_PAT` are mapped to `GH_TOKEN` for `gh` and exported into SSH sessions; operators can narrow or extend exported values with `TERMINAL_WORKSPACE_EXPORT_ENV`.
