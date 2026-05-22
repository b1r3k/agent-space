# Terminal Workspace

This artifact builds a terminal-first Kubernetes workspace for long-running coding-agent sessions. It runs SSHD, tmux, Codex, OpenCode, GitHub CLI, git, and common command-line development tools. It does not run a web UI or an in-pod browser runtime.

## Build

```bash
make build-docker-image
```

Run the image smoke test:

```bash
terminal-workspace/tests/image-smoke.sh
```

The image version is read from `terminal-workspace/VERSION`. The initial prerelease is `v1.0.0-rc.1`, and the Makefile tags both `terminal-workspace:v1.0.0-rc.1` and `registry.cx-lab.com/muxsture/terminal-workspace:v1.0.0-rc.1` by default.

## Run Locally

Create an SSH key for the workspace if you do not already have one:

```bash
ssh-keygen -t ed25519 -f ./terminal-workspace-key -N ""
```

Start the container:

```bash
docker run -d --name terminal-workspace \
  -p 127.0.0.1:2222:2222 \
  -e AUTHORIZED_KEYS="$(cat ./terminal-workspace-key.pub)" \
  -v terminal-workspace-home:/home/agent \
  -v terminal-workspace-agent-tools:/usr/local/share/terminal-workspace \
  -v terminal-workspace-data:/workspace \
  terminal-workspace:latest
```

Connect and start persistent sessions:

```bash
ssh -i ./terminal-workspace-key -p 2222 agent@127.0.0.1
tmux new -s codex
tmux new -s opencode
```

The Dockerfile declares one updateable agent-tools volume at `/usr/local/share/terminal-workspace`, plus home settings/state and `/workspace`. Codex and OpenCode attempt a startup refresh into that tree before SSHD starts, then link selected commands from `/usr/local/share/terminal-workspace/bin`. The image-baked fallback commands remain available when refresh fails. Check the selected versions and sources with:

```bash
terminal-workspace-tool-status
```

Interactive login shells print a short MOTD with the Terminal Workspace image version, tmux version, and active Codex/OpenCode versions.

Detach with `Ctrl-b d`, reconnect later over SSH, and attach with:

```bash
tmux attach -t codex
```

## Kubernetes

The base manifests create one StatefulSet, one private ClusterIP Service, a ConfigMap, and two persistent volume claims:

- `/home/agent` stores SSH config, GitHub CLI auth, Codex config, OpenCode config, shell config, and other home state.
- `/workspace` stores cloned repositories and project files.

The Kubernetes base keeps the deployment manifest simple with only those home/workspace PVCs. The agent CLI refresh tree is agent-writable under `/usr/local/share/terminal-workspace` and refreshes when the pod starts.

Prepare a real Secret named `terminal-workspace-secrets` before applying the manifests. `k8s/base/secret.example.yaml` is a template only and is not part of the default kustomization.

```bash
kubectl apply -k terminal-workspace/k8s/base
kubectl port-forward service/terminal-workspace-ssh 2222:2222
ssh -i ./terminal-workspace-key -p 2222 agent@127.0.0.1
```

The default Service is internal. Public SSH exposure should be added only through an operator-managed access layer such as a bastion, VPN, or private network path.

## Secrets

Do not bake credentials into the image. Provide them through Kubernetes Secrets, mounted files, or CLI auth stores:

- `AUTHORIZED_KEYS` or `/run/secrets/terminal-workspace/authorized_keys`
- `OPENAI_API_KEY`
- `ANTHROPIC_API_KEY`
- `OPENROUTER_API_KEY`
- `GITHUB_PAT`
- `GH_TOKEN`
- `GITHUB_TOKEN`
- `BROWSERLESS_WS_ENDPOINT`

Use `GITHUB_PAT` as the explicit Kubernetes Secret key for a GitHub personal access token. At startup, the entrypoint maps `GITHUB_PAT` to `GH_TOKEN` when `GH_TOKEN` is not already set, because `gh` reads `GH_TOKEN` first. `GITHUB_TOKEN` remains a compatibility input but is not the preferred PAT name. To change which values are exported into every SSH session, set `TERMINAL_WORKSPACE_EXPORT_ENV` to the explicit allowlist.

`BROWSERLESS_WS_ENDPOINT` is optional and must use `ws://` or `wss://` when set. The workspace only exposes the endpoint to terminal tools; it does not manage browser infrastructure.

SSH agent forwarding and remote TCP forwarding work out of the box. Use `ssh -A` for forwarded local SSH-agent access, and use `RemoteForward` or `ssh -R` for loopback-bound remote forwards. Public SSH exposure should still go through an operator-managed access layer.

## Verification

```bash
terminal-workspace/tests/run-all.sh
```

For local cluster validation, set `TERMINAL_WORKSPACE_K8S_SERVER_DRY_RUN=true` with a kubeconfig that can reach the target cluster:

```bash
TERMINAL_WORKSPACE_K8S_SERVER_DRY_RUN=true terminal-workspace/tests/k8s-manifests.sh
```
