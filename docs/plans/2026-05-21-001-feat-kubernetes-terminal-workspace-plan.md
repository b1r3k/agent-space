---
title: "feat: Add Kubernetes terminal agent workspace"
type: feat
status: completed
date: 2026-05-21
origin: docs/brainstorms/2026-05-21-kubernetes-terminal-agent-workspace-requirements.md
---

# feat: Add Kubernetes terminal agent workspace

## Summary

Create a separate terminal-first agent workspace artifact alongside HolyClaude: a small container image with SSH, tmux, Codex, OpenCode, GitHub tooling, persistent workspace support, and Kubernetes manifests for a single long-running workspace pod. The plan intentionally avoids the existing CloudCLI, Xvfb, Chromium, and web UI runtime.

---

## Problem Frame

The origin requirements ask to move the user's current multi-terminal coding-agent workflow from a local machine into Kubernetes, while preserving SSH/tmux operation and avoiding HolyClaude's UI/browser surface. The implementation should reuse lessons from HolyClaude's existing image and bootstrap scripts without turning the current web-workstation image into a second product shape.

---

## Requirements

- R1. Provide a reusable container image suitable for a long-lived Kubernetes workspace pod.
- R2. Make SSH and tmux the primary interaction model.
- R3. Preserve long-running terminal sessions across local disconnects and later reconnects.
- R4. Support multiple concurrent Codex/OpenCode sessions in one workspace pod.
- R5. Avoid any web UI, browser IDE, dashboard, CloudCLI control plane, or in-pod browser runtime.
- R6. Include Codex, OpenCode, GitHub CLI, git, SSH client/server tooling, tmux, and common command-line development utilities.
- R7. Keep provider-specific agent CLIs updateable without changing the interaction model.
- R8. Support cloning and working on GitHub repositories inside the pod.
- R9. Persist home configuration, agent credentials, GitHub auth, and repository work outside the immutable image.
- R10. Supply secrets at runtime through Kubernetes-compatible mechanisms, not image layers.
- R11. Tolerate pod restart when persistent storage remains attached.
- R12. Do not bundle, run, or manage a browser runtime inside the workspace pod.
- R13. Provide only a documented external Browserless-compatible endpoint convention for future browser automation.
- R14. Provide a straightforward Kubernetes launch path for one named workspace pod with persistent storage.
- R15. Make SSH access compatible with service exposure, port-forwarding, or equivalent controlled connection paths.
- R16. Document resource requirements clearly enough for a Kubernetes operator to place the workspace.

**Origin actors:** A1 developer/operator, A2 coding agent, A3 Kubernetes platform
**Origin flows:** F1 start and reconnect to a long-running workspace, F2 run multiple agents in one workspace
**Origin acceptance examples:** AE1 reconnect to tmux session, AE2 parallel Codex/OpenCode sessions, AE3 no UI/browser runtime, AE4 Browserless endpoint only, AE5 persisted credentials and workspace data

---

## Scope Boundaries

- In scope: a new terminal workspace image/artifact in this repo.
- In scope: SSH/tmux runtime, Codex, OpenCode, GitHub CLI, git, common CLI tools, and persistent workspace/home state.
- In scope: manifest-first Kubernetes launch path for one named workspace pod.
- In scope: optional configuration convention for an external Browserless-compatible endpoint.
- Out of scope: modifying HolyClaude's existing CloudCLI/web image to serve this use case.
- Out of scope: bundled Chromium, Xvfb, Playwright browser runtime, browser sidecar, VNC, remote desktop, or shared browser infrastructure managed by this project.
- Out of scope: Helm chart, Kubernetes operator, Coder/DevPod-style control plane, team quota model, or multi-user governance.
- Out of scope: one isolated pod per agent by default.

### Deferred to Follow-Up Work

- Helm packaging: defer until the manifest-first workspace proves useful.
- Public SSH exposure patterns such as LoadBalancer, Tailscale sidecar, or bastion integration: defer until the private/service/port-forward path is validated.
- Translation updates for new documentation: defer until the English workflow stabilizes.

---

## Context & Research

### Relevant Code and Patterns

- `Dockerfile` already contains many package and bootstrap lessons, but also includes CloudCLI, browser packages, Xvfb, vendored UI patches, and a web health check that this artifact should not inherit.
- `scripts/entrypoint.sh` shows useful runtime patterns for UID/GID alignment, writable workspace checks, persisted CLI config symlinks, and first-boot bootstrap handoff.
- `scripts/bootstrap.sh` shows useful patterns for one-time setup, git identity defaults, Codex config creation, and hook/config persistence under the home config mount.
- `s6-overlay/s6-rc.d/cloudcli/run` and `s6-overlay/s6-rc.d/xvfb/run` are examples of supervised multi-service runtime, but the terminal workspace should not need s6 for a single SSH daemon.
- `docker-compose.yaml` and `docker-compose.full.yaml` show current volume and env naming conventions, but their privileged Chromium settings and `3001` UI port are explicitly out of scope.
- There are no existing `docs/plans/` or `docs/solutions/` entries to reuse.

### Institutional Learnings

- No local `docs/solutions/` learnings were found.
- Existing docs repeatedly warn that the web UI and browser runtime create operational surface area; this plan treats those as product boundaries rather than implementation conveniences.

### External References

- Kubernetes StatefulSets provide stable pod identity and `volumeClaimTemplates` for stable storage, which fits one long-lived workspace pod: https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/
- Kubernetes Services provide stable network access, with ClusterIP as the default internal service type: https://kubernetes.io/docs/concepts/services-networking/service/
- `kubectl port-forward` can forward local ports to a pod or service, but the session ends when the selected pod terminates: https://kubernetes.io/docs/reference/kubectl/generated/kubectl_port-forward/
- Kubernetes Secrets can be consumed as environment variables or mounted files, and should be referenced by the pod rather than baked into the image: https://kubernetes.io/docs/concepts/configuration/secret/
- Codex CLI setup uses `npm i -g @openai/codex`: https://developers.openai.com/codex/cli
- OpenCode terminal setup supports `npm install -g opencode-ai`: https://opencode.ai/docs
- Browserless BaaS uses WebSocket endpoints for remote browser sessions, with Playwright/Puppeteer connecting over standard remote-browser APIs: https://docs.browserless.io/baas/start

---

## Key Technical Decisions

- Separate image tree: Create a new terminal workspace artifact instead of extending the current HolyClaude `Dockerfile`, so the workspace does not inherit CloudCLI, Xvfb, Chromium, UI patches, or browser security requirements.
- Debian/Node base: Use a Node-based Debian image like the existing HolyClaude image so Codex and OpenCode can be installed through npm while keeping apt-based tooling familiar.
- SSHD as the primary service: Run OpenSSH server as the long-lived foreground process after bootstrap; avoid s6 unless implementation discovers a second always-on service is required.
- StatefulSet over Deployment: Use a single-replica StatefulSet so pod identity and persistent storage are explicit and aligned with the long-running workspace model.
- Workspace user and paths: Use a non-root `agent` user with home/config persisted at `/home/agent` and repositories under `/workspace`.
- Two persistent mounts: Keep `/home/agent` and `/workspace` as separate mounted areas so credentials/config can be managed separately from cloned code.
- Secret injection by mount or explicit env references: Provide examples for API keys and authorized SSH keys without placing secrets in image layers.
- Browserless as config only: Expose a documented external endpoint convention; do not add browser packages or probes tied to browser runtime.

---

## Open Questions

### Resolved During Planning

- Base image direction: Use a Node-based Debian image for npm-installed agent CLIs and familiar Linux tooling.
- Browser approach: Do not implement browser runtime; support only external Browserless-compatible configuration.
- SSH exposure default: Provide ClusterIP/port-forward-friendly manifests first; leave public exposure as operator-selected follow-up.
- Persistence split: Persist `/home/agent` for home/config and `/workspace` for repository work.

### Deferred to Implementation

- Exact package list: Finalize the smallest useful apt/npm set while implementing, using the existing HolyClaude package list as the upper bound rather than the starting point.
- Exact OpenCode config persistence path: Verify during implementation and persist only the directories/files the CLI actually uses.
- Exact health probe command: Choose the simplest SSHD/process probe once the entrypoint and SSHD config are in place.

---

## Output Structure

    terminal-workspace/
      Dockerfile
      README.md
      config/
        sshd_config
        codex-config.toml
      scripts/
        entrypoint.sh
        bootstrap.sh
      k8s/
        base/
          kustomization.yaml
          configmap.yaml
          secret.example.yaml
          service.yaml
          statefulset.yaml
      tests/
        image-smoke.sh
        runtime-smoke.sh
        persistence-smoke.sh
        k8s-manifests.sh
        docs-smoke.sh
        run-all.sh
    .github/
      workflows/
        terminal-workspace-smoke.yml
    docs/
      terminal-workspace.md

---

## High-Level Technical Design

> *This illustrates the intended approach and is directional guidance for review, not implementation specification. The implementing agent should treat it as context, not code to reproduce.*

```mermaid
flowchart LR
    Dev[Developer terminal] -->|SSH or port-forward to SSH| Svc[Kubernetes Service]
    Svc --> Pod[terminal workspace pod]
    Pod --> SSHD[sshd foreground service]
    SSHD --> Tmux[tmux sessions]
    Tmux --> Codex[Codex CLI]
    Tmux --> OpenCode[OpenCode CLI]
    Pod --> HomePVC[(home/config PVC)]
    Pod --> WorkPVC[(workspace PVC)]
    Pod -. optional endpoint config .-> Browserless[External Browserless-compatible service]
```

---

## Implementation Units

### U1. Terminal Workspace Image

**Goal:** Create the standalone image that contains the terminal agent runtime without HolyClaude's web UI or browser runtime.

**Requirements:** R1, R5, R6, R7, R8, R12

**Dependencies:** None

**Files:**
- Create: `terminal-workspace/Dockerfile`
- Create: `terminal-workspace/tests/image-smoke.sh`

**Approach:**
- Start from a Node/Debian base so npm-installed Codex and OpenCode are first-class.
- Install only terminal-workspace essentials: git, GitHub CLI, OpenSSH server/client, tmux, common build/debug utilities, Python basics, npm package managers, Codex, and OpenCode.
- Exclude CloudCLI, vendored UI artifacts, Xvfb, Chromium, Playwright browser packages, and privileged browser-specific runtime settings.
- Keep package groups obvious enough that later updates can add/remove agent CLIs without changing the runtime model.

**Patterns to follow:**
- Use `Dockerfile` package-install ordering as a reference for apt cleanup, npm global installs, GitHub CLI setup, and non-root user creation.
- Use `Dockerfile` as a cautionary upper bound: do not copy browser/UI sections.

**Test scenarios:**
- Happy path: building the image produces a container where `codex`, `opencode`, `gh`, `git`, `ssh`, `sshd`, and `tmux` are present on PATH.
- Edge case: the image does not contain `claude-code-ui`, `chromium`, or `Xvfb`.
- Error path: package installation failure fails the image build rather than producing a partially usable image.
- Covers AE3. Normal image inspection confirms no UI or in-pod browser runtime is included.

**Verification:**
- The image builds reproducibly.
- The image smoke test passes against the built image.
- The final image surface matches the terminal-only requirement.

---

### U2. SSHD Runtime and Bootstrap

**Goal:** Provide the startup path that initializes writable state and runs SSHD as the long-lived service.

**Requirements:** R2, R3, R4, R9, R10, R11

**Dependencies:** U1

**Files:**
- Create: `terminal-workspace/scripts/entrypoint.sh`
- Create: `terminal-workspace/scripts/bootstrap.sh`
- Create: `terminal-workspace/config/sshd_config`
- Create: `terminal-workspace/config/codex-config.toml`
- Create: `terminal-workspace/tests/runtime-smoke.sh`

**Approach:**
- Run first-boot initialization before starting SSHD, similar to HolyClaude's bootstrap pattern but scoped to terminal workspace needs.
- Ensure the workspace and home/config mount points exist, are writable by the workspace user, and have sane defaults when mounted empty.
- Configure authorized SSH keys from a mounted secret or explicit runtime input under the persisted `agent` home; do not bake keys into the image.
- Initialize tmux-friendly defaults and Codex config under the persisted home/config area.
- Start SSHD in the foreground so container lifecycle maps cleanly to the daemon.

**Patterns to follow:**
- `scripts/entrypoint.sh` for writable workspace checks and persisted config symlinks.
- `scripts/bootstrap.sh` for one-time initialization guarded by a sentinel file.

**Test scenarios:**
- Happy path: starting the container with a test authorized key allows SSH login as the workspace user.
- Happy path: after SSH login, creating a tmux session and disconnecting leaves the session attachable on reconnect.
- Edge case: empty mounted home/config and workspace directories are initialized without root-owned files blocking the workspace user.
- Error path: missing authorized keys keeps SSH access disabled or clearly fails startup, rather than allowing passwordless access.
- Covers AE1. SSH reconnect can attach to a still-running tmux session.

**Verification:**
- Runtime smoke test proves SSHD starts, key-based auth works in a local container, and tmux session state survives SSH reconnect.
- No image layer contains user credentials or authorized keys.

---

### U3. Persistence and Credential Layout

**Goal:** Make the runtime's persisted directories explicit and compatible with Kubernetes Secrets/PVCs.

**Requirements:** R8, R9, R10, R11, R13

**Dependencies:** U2

**Files:**
- Modify: `terminal-workspace/scripts/entrypoint.sh`
- Modify: `terminal-workspace/scripts/bootstrap.sh`
- Modify: `terminal-workspace/config/codex-config.toml`
- Create: `terminal-workspace/tests/persistence-smoke.sh`

**Approach:**
- Treat `/home/agent` and `/workspace` as separate mount points, with defaults that work in Docker and Kubernetes.
- Persist CLI config for Codex, OpenCode, GitHub CLI, SSH known hosts/config, and git identity where applicable.
- Support API keys and Browserless endpoint configuration through runtime env/secret references, not image contents.
- Keep Browserless optional: the image should work identically when no Browserless endpoint is configured.

**Patterns to follow:**
- `scripts/entrypoint.sh` config-symlink handling for Codex/Gemini/Cursor, adapted only where useful.
- `scripts/bootstrap.sh` Codex config defaults, but without Claude/CloudCLI assumptions.

**Test scenarios:**
- Happy path: credentials/config written during one container run are still present after recreating the container with the same home/config mount.
- Happy path: repositories cloned into the workspace mount remain after container recreation.
- Edge case: no Browserless endpoint is configured and agent CLIs still start normally.
- Error path: malformed optional Browserless endpoint config is surfaced in docs or validation without blocking non-browser workspace use.
- Covers AE4. Browserless configuration is external and does not cause the workspace to manage a browser runtime.
- Covers AE5. Credentials and workspace data survive image rebuild/replacement when mounts are retained.

**Verification:**
- Persistence smoke test demonstrates config and repository files survive container recreation.
- Secret/config values are passed at runtime and absent from the built image history.

---

### U4. Kubernetes Manifest Launch Path

**Goal:** Add manifest-first Kubernetes deployment files for one named workspace pod with persistent storage and controlled SSH access.

**Requirements:** R1, R3, R9, R10, R11, R14, R15, R16

**Dependencies:** U1, U2, U3

**Files:**
- Create: `terminal-workspace/k8s/base/kustomization.yaml`
- Create: `terminal-workspace/k8s/base/configmap.yaml`
- Create: `terminal-workspace/k8s/base/secret.example.yaml`
- Create: `terminal-workspace/k8s/base/service.yaml`
- Create: `terminal-workspace/k8s/base/statefulset.yaml`
- Create: `terminal-workspace/tests/k8s-manifests.sh`

**Approach:**
- Use a single-replica StatefulSet with PVC templates or explicit PVC references for home/config and workspace data.
- Expose SSH through a Service that works with internal access and `kubectl port-forward`; avoid default public exposure.
- Include example Secret wiring for authorized SSH keys and provider credentials without committing real secret values.
- Add resource requests/limits that reflect a terminal agent workspace and can be tuned by the operator.
- Use probes appropriate for SSHD/process health, not HTTP UI health.

**Patterns to follow:**
- Existing compose volumes show the rough split between configuration and workspace, but Kubernetes manifests should express that split as PVCs/Secrets.
- Kubernetes StatefulSet guidance for stable storage and identity.

**Test scenarios:**
- Happy path: manifest validation accepts the StatefulSet, Service, ConfigMap, and example Secret shape.
- Happy path: a cluster dry run can create the resources without requiring browser-related privileges.
- Edge case: the Service remains private/internal by default.
- Error path: missing required secret references are clear in example docs and do not imply baked-in credentials.
- Covers AE1. Kubernetes launch path supports SSH/tmux reconnect with persistent storage.

**Verification:**
- Manifest smoke test validates YAML syntax and Kubernetes schema/dry-run behavior.
- Manifests do not request Chromium-era capabilities such as `SYS_ADMIN` or `seccomp=unconfined`.

---

### U5. Documentation and Operator Guide

**Goal:** Document how to build, deploy, connect, persist data, and use multiple agents without introducing UI expectations.

**Requirements:** R2, R3, R4, R5, R8, R13, R15, R16

**Dependencies:** U1, U2, U3, U4

**Files:**
- Create: `terminal-workspace/README.md`
- Create: `docs/terminal-workspace.md`
- Modify: `README.md`
- Modify: `docs/architecture.md`
- Create: `terminal-workspace/tests/docs-smoke.sh`

**Approach:**
- Document the terminal-first workflow: build image, deploy manifests, connect over SSH, create/attach tmux sessions, run multiple agents, clone GitHub repos, and reconnect later.
- Explain the persistence model and which data belongs in home/config versus workspace storage.
- Document the private SSH default and acceptable exposure options without recommending public password-based SSH.
- Document Browserless as an optional external endpoint convention only.
- Add a concise pointer from main HolyClaude docs so readers understand this is a separate artifact, not a replacement for the web UI image.

**Patterns to follow:**
- Existing `docs/configuration.md` structure for environment variables and volumes.
- Existing `docs/architecture.md` style for architecture diagrams and operational explanation.

**Test scenarios:**
- Happy path: docs include a complete path from image build to SSH/tmux attach.
- Happy path: docs show how to start two agent sessions in tmux without separate pods.
- Edge case: docs make clear that browser automation is external Browserless configuration only.
- Error path: docs warn against baking credentials into the image or exposing SSH publicly without an operator-managed access layer.
- Covers AE2. Documentation describes parallel Codex/OpenCode sessions in one workspace.
- Covers AE3. Documentation does not route normal usage through a UI/dashboard.

**Verification:**
- Documentation smoke test checks that referenced local files exist and no docs instruct users to open CloudCLI for this workflow.
- Main docs clearly distinguish HolyClaude's web image from the terminal workspace artifact.

---

### U6. Build and Smoke Verification Workflow

**Goal:** Provide a repeatable verification path for the new artifact without coupling it to the existing HolyClaude image release pipeline.

**Requirements:** R1, R6, R14, R16

**Dependencies:** U1, U2, U3, U4, U5

**Files:**
- Create: `terminal-workspace/tests/run-all.sh`
- Create: `.github/workflows/terminal-workspace-smoke.yml`

**Approach:**
- Add a focused smoke workflow for the terminal workspace image and manifests.
- Keep this separate from the existing Docker publish workflow so the new artifact can mature independently.
- Validate image build, required CLI availability, absent browser/UI packages, SSHD startup, and manifest schema/dry-run behavior.
- Avoid requiring a real Kubernetes cluster in CI unless the repo already supports one later; use schema/dry-run checks for the first pass.

**Patterns to follow:**
- `.github/workflows/docker-publish.yml` for general CI conventions, while keeping publish/release behavior out of the first terminal-workspace smoke workflow.

**Test scenarios:**
- Happy path: CI builds the terminal workspace image and runs all smoke tests.
- Edge case: smoke checks fail if CloudCLI/browser packages appear in the terminal workspace image.
- Error path: manifest validation failure blocks the workflow.

**Verification:**
- The smoke workflow passes on a clean branch.
- The workflow does not publish images or alter the existing HolyClaude release process.

---

## System-Wide Impact

- **Interaction graph:** Adds a new terminal-workspace artifact alongside the existing HolyClaude image; normal HolyClaude CloudCLI startup remains unchanged.
- **Error propagation:** Startup errors should appear in container logs through the SSHD foreground process and bootstrap output.
- **State lifecycle risks:** Incorrect PVC mapping could lose config or repositories on pod recreation; the plan separates home/config and workspace data to make this explicit.
- **API surface parity:** This adds a new image/manifests/docs surface, not a change to the existing web UI image contract.
- **Integration coverage:** Container-level smoke tests and Kubernetes manifest validation are the important cross-layer checks.
- **Unchanged invariants:** Existing `docker-compose.yaml`, `docker-compose.full.yaml`, CloudCLI service, browser runtime, and current image behavior should remain untouched unless documentation needs a pointer to the new artifact.

---

## Risks & Dependencies

| Risk | Mitigation |
|------|------------|
| SSH exposure becomes unsafe if users publish it directly | Default manifests stay private/port-forward friendly; docs warn that public exposure needs an operator-managed access layer |
| Agent credentials leak into image layers | Use Kubernetes Secrets, mounted files, or runtime env references; smoke/review checks confirm secrets are not baked into image files |
| Terminal image drifts back into HolyClaude's broad workstation scope | Separate artifact tree and explicit package exclusions for CloudCLI/browser runtime |
| OpenCode or Codex install paths/config locations change | Keep CLI install/update behavior documented and defer exact config persistence paths to implementation verification |
| PVC layout surprises users | Document home/config and workspace mounts separately, with acceptance examples tied to pod recreation |
| CI becomes too heavy | Use build and smoke validation first; defer real-cluster tests until the artifact stabilizes |

---

## Documentation / Operational Notes

- The first version should be documented as a separate terminal workspace artifact, not a HolyClaude replacement.
- The Kubernetes guide should present `kubectl port-forward` or internal Service access as the safe default for SSH.
- The docs should state that Browserless is optional external infrastructure and this project does not manage it.
- The docs should include minimum resource guidance and clarify that no browser-specific privileged security context is required.

---

## Sources & References

- **Origin document:** `docs/brainstorms/2026-05-21-kubernetes-terminal-agent-workspace-requirements.md`
- Related code: `Dockerfile`
- Related code: `scripts/entrypoint.sh`
- Related code: `scripts/bootstrap.sh`
- Related code: `docker-compose.yaml`
- Related code: `.github/workflows/docker-publish.yml`
- External docs: Kubernetes StatefulSets, https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/
- External docs: Kubernetes Services, https://kubernetes.io/docs/concepts/services-networking/service/
- External docs: kubectl port-forward, https://kubernetes.io/docs/reference/kubectl/generated/kubectl_port-forward/
- External docs: Kubernetes Secrets, https://kubernetes.io/docs/concepts/configuration/secret/
- External docs: Codex CLI setup, https://developers.openai.com/codex/cli
- External docs: OpenCode docs, https://opencode.ai/docs
- External docs: Browserless BaaS, https://docs.browserless.io/baas/start
