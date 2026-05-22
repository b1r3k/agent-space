# Terminal Workspace Operator Guide

The terminal workspace is a separate image and Kubernetes artifact for SSH and tmux based coding-agent work. It is intended for one named long-running workspace pod that a developer can leave running, disconnect from, and reconnect to later.

## What It Includes

- OpenSSH server and client tooling
- tmux for persistent terminal sessions
- Codex and OpenCode installed through npm
- GitHub CLI, git, git-lfs, build tools, Python basics, jq, ripgrep, rsync, editors, and shell utilities
- Persistent `/home/agent` settings and `/workspace` mounts, plus agent-writable update paths under `/usr/local`
- Kubernetes manifests for a single-replica StatefulSet and private SSH Service

It does not provide a dashboard, browser IDE, remote desktop, or in-pod browser runtime.

## Build the Image

```bash
make build-docker-image
terminal-workspace/tests/image-smoke.sh
```

The image smoke test confirms that `codex`, `opencode`, `gh`, `git`, `ssh`, `sshd`, and `tmux` are available, and that browser/UI commands are absent.

Image releases use semver tags. The current initial prerelease is `v1.0.0-rc.1`, stored in `terminal-workspace/VERSION`. The Makefile builds both local and registry tags from that file:

```bash
make build-docker-image
make publish-docker-image
```

The Dockerfile declares durable volume paths as image metadata:

- `/home/agent` stores agent settings, SSH files, CLI auth/config, shell config, and terminal-workspace runtime state.
- `/usr/local/share/terminal-workspace` stores updateable npm package installs for agent CLIs and selected command links in its `bin` subdirectory.
- `/workspace` stores cloned repositories and project files.

## Configure Secrets

SSH access is key-only. The container refuses to start without authorized keys unless `ALLOW_EMPTY_AUTHORIZED_KEYS=true` is explicitly set for a non-networked test case.

For Kubernetes, provide a Secret named `terminal-workspace-secrets`. The file at `terminal-workspace/k8s/base/secret.example.yaml` is a template and is not applied by the base kustomization.

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: terminal-workspace-secrets
type: Opaque
stringData:
  authorized_keys: "ssh-ed25519 REPLACE_WITH_OPERATOR_PUBLIC_KEY terminal-workspace"
  OPENAI_API_KEY: ""
  ANTHROPIC_API_KEY: ""
  OPENROUTER_API_KEY: ""
  GITHUB_PAT: ""
  GITHUB_TOKEN: ""
  GH_TOKEN: ""
  BROWSERLESS_WS_ENDPOINT: ""
```

Keep real credentials in cluster Secrets, sealed-secret tooling, or another operator-managed secret flow. Do not commit real tokens or bake them into image layers.

Use `GITHUB_PAT` as the explicit Kubernetes Secret key for a GitHub personal access token. At startup, the entrypoint maps `GITHUB_PAT` to `GH_TOKEN` when `GH_TOKEN` is not already set, because `gh` reads `GH_TOKEN` first and `GITHUB_TOKEN` second. `GITHUB_TOKEN` remains a compatibility input but is not the preferred PAT name. To change which values are exported into every SSH session, set `TERMINAL_WORKSPACE_EXPORT_ENV` to an explicit allowlist such as `BROWSERLESS_WS_ENDPOINT GITHUB_PAT GH_TOKEN`.

## Deploy to Kubernetes

Review `terminal-workspace/k8s/base/configmap.yaml` and adjust the image reference, resource sizing, storage class, and optional environment values for your cluster.

```bash
kubectl apply -k terminal-workspace/k8s/base
kubectl rollout status statefulset/terminal-workspace
```

The StatefulSet creates two PVCs:

- `home-terminal-workspace-0` for `/home/agent`
- `workspace-terminal-workspace-0` for `/workspace`

The base manifest intentionally keeps Kubernetes persistence to those two PVCs. Refreshed agent CLI packages live under agent-writable `/usr/local/share/terminal-workspace` and are refreshed on pod start. Operators who want to persist the update tree separately can add one mount for `/usr/local/share/terminal-workspace`.

The Service is `ClusterIP` by default:

```bash
kubectl port-forward service/terminal-workspace-ssh 2222:2222
```

Then connect:

```bash
ssh -i ./terminal-workspace-key -p 2222 agent@127.0.0.1
```

Do not expose SSH publicly without a deliberate access layer such as a VPN, bastion, private load balancer, or equivalent cluster policy.

## Codex and OpenCode Refresh

At startup, the workspace attempts to refresh Codex and OpenCode from npm into `/usr/local/share/terminal-workspace`. Selected commands are linked from `/usr/local/share/terminal-workspace/bin`, which appears before the image-baked fallback commands in `PATH`. SSHD still starts if the registry is unavailable, an install fails, or validation fails. In those cases the image-baked fallback command remains later in `PATH`.

Check the active source and version after connecting:

```bash
terminal-workspace-tool-status
```

The status output reports each tool independently, so a mixed state such as refreshed Codex with fallback OpenCode is expected and visible.
Interactive login shells also print a short MOTD showing `Terminal Workspace`, the image version, `tmux`, Codex, and OpenCode versions.

The default ConfigMap enables automatic refresh and targets latest packages:

```bash
TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=auto
TERMINAL_WORKSPACE_CODEX_VERSION=latest
TERMINAL_WORKSPACE_OPENCODE_VERSION=latest
```

Set `TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=disabled` to keep both tools on the image-baked fallback versions. Pin a temporary rollback or known-good release with `TERMINAL_WORKSPACE_CODEX_VERSION` or `TERMINAL_WORKSPACE_OPENCODE_VERSION`.

Because refresh happens when each pod starts, two pods using the same image can run different Codex or OpenCode versions. Rebuild the image for base OS, Node/npm, SSHD, GitHub CLI, fallback CLI versions, or security updates; ordinary Codex/OpenCode freshness only needs a pod restart.

For Flux image automation, use a semver policy that includes prereleases while this image is in the v1 release-candidate line:

```yaml
apiVersion: image.toolkit.fluxcd.io/v1
kind: ImagePolicy
metadata:
  name: terminal-workspace
  namespace: flux-system
spec:
  imageRepositoryRef:
    name: terminal-workspace
  filterTags:
    pattern: '^v(?P<version>[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?)$'
    extract: '$version'
  policy:
    semver:
      range: '>=1.0.0-0 <2.0.0'
```

SSH agent forwarding and remote TCP forwarding are enabled by default for terminal workflows that need local SSH credentials or callbacks into local tools:

```sshconfig
Host terminal-workspace
  HostName 127.0.0.1
  Port 2222
  User agent
  IdentityFile ./terminal-workspace-key
  ForwardAgent yes
  RemoteForward 127.0.0.1:42222 127.0.0.1:8080
```

Remote forwards are loopback-bound by default (`GatewayPorts no`), so they are available inside the workspace without opening a public listener.

## Reconnect to tmux

Start a session:

```bash
tmux new -s codex
codex
```

Detach with `Ctrl-b d`. Reconnect later:

```bash
ssh -i ./terminal-workspace-key -p 2222 agent@127.0.0.1
tmux attach -t codex
```

This preserves the terminal process while your local SSH connection comes and goes. Pod restarts still restart processes, but persisted home and workspace data remain when the PVCs remain attached.

## Run Multiple Agents

Use separate tmux sessions or windows in the same pod:

```bash
tmux new -s codex
codex
```

```bash
tmux new -s opencode
opencode
```

Both sessions share `/workspace` and the same persisted agent configuration. Use normal git branches, worktrees, or separate repository directories when running agents in parallel against the same codebase.

## Clone and Work on GitHub Repositories

Authenticate GitHub CLI inside the workspace with an interactive login or by setting `GITHUB_PAT` in the `terminal-workspace-secrets` Secret:

```bash
gh auth login
```

Then clone into `/workspace`:

```bash
cd /workspace
gh repo clone OWNER/REPO
```

GitHub CLI auth files live under `/home/agent/.config/gh`, so they persist with the home PVC.

## Browserless Endpoint Convention

Browser automation, when needed, should use an external Browserless-compatible endpoint supplied through the `terminal-workspace-secrets` Secret:

```bash
kubectl create secret generic terminal-workspace-secrets \
  --from-file=authorized_keys=./authorized_keys \
  --from-literal=BROWSERLESS_WS_ENDPOINT='wss://browserless.example.com?token=REDACTED'
```

The entrypoint validates that this value starts with `ws://` or `wss://` and includes a host. If the variable is absent, Codex and OpenCode still start normally. The workspace does not install or supervise browser infrastructure.

## Resource Guidance

The base manifest requests `1` CPU and `2Gi` memory, with limits of `4` CPU and `8Gi` memory. Increase those values for large monorepos, many concurrent agents, or heavy local builds. The image does not require browser-specific kernel capabilities or privileged mode.

## Verification

Run all smoke tests:

```bash
terminal-workspace/tests/run-all.sh
```

Run only manifest validation:

```bash
terminal-workspace/tests/k8s-manifests.sh
```

For cluster-backed validation, use a kubeconfig for the target cluster:

```bash
TERMINAL_WORKSPACE_K8S_SERVER_DRY_RUN=true terminal-workspace/tests/k8s-manifests.sh
```

The server dry run may report PodSecurity restricted warnings because SSHD starts as root before handing interactive work to the non-root `agent` user and the entrypoint initializes mounted directory ownership. The base manifest uses `RuntimeDefault` seccomp, disables privilege escalation, and avoids privileged mode, broad in-pod sudo, and public SSH exposure.
