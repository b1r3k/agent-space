---
title: "feat: Add terminal workspace CLI auto update"
type: feat
status: completed
date: 2026-05-21
origin: docs/brainstorms/2026-05-21-terminal-workspace-cli-auto-update-requirements.md
---

# feat: Add terminal workspace CLI auto update

## Summary

Add a startup refresh path for Codex and OpenCode that installs current CLI packages into persisted user space, while preserving the image-baked commands as fallback. The implementation extends the existing terminal workspace entrypoint/bootstrap flow rather than adding a supervisor or separate update service.

---

## Problem Frame

The origin requirements identify fast-moving agent CLIs as a poor fit for image-only updates: every upstream Codex or OpenCode release should not require rebuilding and redeploying the terminal workspace image. The plan keeps the base image stable and moves day-to-day CLI freshness into startup-time user-space refresh.

---

## Requirements

- R1. Automatically attempt to refresh Codex and OpenCode during pod startup.
- R2. Install refreshed CLIs into persisted user space, not immutable image layers.
- R3. Prefer refreshed user-space commands over image-baked fallback commands for SSH and tmux sessions.
- R4. Preserve the existing terminal workflow: users still connect over SSH and run `codex` and `opencode`.
- R5. Do not prevent SSHD from starting when refresh fails.
- R6. Leave image-baked Codex and OpenCode versions available as fallback commands when refresh fails.
- R7. Avoid silently selecting an unusable or partially broken command path.
- R8. Report active Codex and OpenCode versions after refresh or fallback selection.
- R9. Make refresh failures visible enough to distinguish likely network, registry, install, and command-validation failures where practical.
- R10. Make clear whether active tools came from refreshed user space or image fallback.
- R11. Document that two pods using the same image may run different CLI versions depending on startup timing.
- R12. Keep the base image responsible for SSHD, tmux, Node/npm, git, GitHub CLI, and fallback Codex/OpenCode installs.
- R13. Do not require image rebuilds or redeploys solely because Codex or OpenCode released a new version.
- R14. Do not build full image release automation for every upstream CLI release.

**Origin actors:** A1 developer/operator, A2 workspace startup process, A3 agent CLI tools, A4 package registry/network
**Origin flows:** F1 successful startup refresh, F2 failed startup refresh with fallback, F3 version visibility during normal use
**Origin acceptance examples:** AE1 successful refresh uses user-space CLIs, AE2 failed refresh keeps SSH and fallback commands, AE3 mixed refresh is visible, AE4 same image may run different active CLI versions

---

## Scope Boundaries

- In scope: startup-time refresh of Codex and OpenCode only.
- In scope: user-space installs under the persisted `agent` home that take precedence through shell PATH ordering.
- In scope: image-baked Codex/OpenCode commands as fallback when a startup refresh fails.
- In scope: startup logs and a small status surface that show active versions and source.
- In scope: operator controls to disable refresh or pin Codex/OpenCode versions when latest is broken.
- Out of scope: failing the pod solely because latest Codex or OpenCode cannot install.
- Out of scope: rebuilding and deploying the terminal workspace image for every upstream CLI release.
- Out of scope: multi-user package governance, approval workflows, or organization-wide version policy.
- Out of scope: automatic updates for arbitrary developer tools beyond Codex and OpenCode.

### Deferred to Follow-Up Work

- Last-known-good refreshed versions: this plan falls back to the image-baked command for a tool whose current startup refresh fails; preserving and selecting older refreshed versions can be evaluated after the simpler fallback model proves useful.
- Broader package update framework: keep this limited to named agent CLIs until there is a real need for generic package management.

---

## Context & Research

### Relevant Code and Patterns

- `terminal-workspace/scripts/entrypoint.sh` already owns startup sequencing, root-only setup, runtime env/profile generation, bootstrap handoff as `agent`, host key generation, and SSHD launch.
- `terminal-workspace/scripts/bootstrap.sh` already creates persisted home config directories, shell startup files, Git defaults, and workspace-safe directory configuration.
- `terminal-workspace/Dockerfile` currently installs `@openai/codex@latest` and `opencode-ai@latest` globally as image-baked commands. These should remain fallback installs.
- `terminal-workspace/tests/runtime-smoke.sh` already proves SSH readiness, tmux, forwarded SSH agent access, remote forwarding, and basic `codex --version` / `opencode --version` behavior.
- `terminal-workspace/tests/persistence-smoke.sh` already mounts persisted `/home/agent` and `/workspace`, then verifies home/config persistence across container recreation.
- `terminal-workspace/k8s/base/configmap.yaml` is the right place for default operator-tunable non-secret environment values.
- `terminal-workspace/tests/k8s-manifests.sh` and `terminal-workspace/tests/docs-smoke.sh` already enforce manifest and documentation invariants.

### Institutional Learnings

- `docs/lessons.md` records that terminal workspace defaults should preserve developer SSH workflows and that runtime behavior should be covered by smoke tests. Apply the same standard to CLI refresh: the behavior should be exercised in container tests rather than documented only.
- No `docs/solutions/` entries exist yet for this repo.

### External References

- OpenAI documents Codex CLI install and upgrade through npm, including `npm i -g @openai/codex@latest`: https://developers.openai.com/codex/cli
- OpenCode documents npm global install for `opencode-ai`: https://opencode.ai/docs
- npm documents global package update and outdated workflows for globally installed packages: https://docs.npmjs.com/updating-packages-downloaded-from-the-registry/
- Kubernetes image documentation recommends meaningful image tags or digests for production rollback clarity instead of relying on `:latest`: https://kubernetes.io/docs/concepts/containers/images/

---

## Key Technical Decisions

- Per-tool user-space prefixes: install Codex and OpenCode into separate persisted prefixes so one failed refresh cannot leave both commands in an ambiguous shared global state.
- Stable user PATH entry: expose only validated refreshed commands through stable links under the persisted home; if a tool fails validation, remove or avoid its user-space link so the image-baked command remains reachable later in PATH.
- Mixed state is allowed but explicit: one CLI may be refreshed while another falls back, but startup logs and status output must report that mixed state.
- Automatic refresh by default: pod startup attempts refresh unless an operator disables it.
- Version pinning by environment: use `TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=auto|disabled`, `TERMINAL_WORKSPACE_CODEX_VERSION`, and `TERMINAL_WORKSPACE_OPENCODE_VERSION` as the operator-facing controls, with `auto`, `latest`, and `latest` as defaults.
- Fallback over CrashLoop: update failures return a warning/status, not a failing container, so SSHD can still start.
- No new process supervisor: refresh runs as part of the existing startup sequence before SSHD starts.

---

## Open Questions

### Resolved During Planning

- Default update policy: automatic on pod start.
- Failure policy: start SSHD with fallback commands when refresh fails.
- Mixed refresh policy: allow per-tool refreshed/fallback state when clearly reported.
- Operator escape hatch: include disable and version-pin controls.
- Image role: keep image-baked Codex/OpenCode installs as fallback, not as the primary freshness mechanism.

### Deferred to Implementation

- Exact timeout value: choose a conservative startup refresh timeout while implementing, then document it if it becomes operator-tunable.
- Exact status format: choose the simplest readable format that works for logs and a terminal status command.
- Exact validation regex: validate by successful command execution and non-empty version output; tune output matching during implementation only as needed.
- Test fake-registry mechanics: use the simplest shell-test seam that avoids relying on live npm failures for failure-path coverage.

---

## Output Structure

    terminal-workspace/
      bin/
        terminal-workspace-tool-status
      scripts/
        update-agent-clis.sh
      tests/
        cli-update-smoke.sh

---

## High-Level Technical Design

> *This illustrates the intended approach and is directional guidance for review, not implementation specification. The implementing agent should treat it as context, not code to reproduce.*

```mermaid
flowchart TD
    Start[container start] --> ExistingSetup[existing root setup and persisted home preparation]
    ExistingSetup --> Bootstrap[bootstrap as agent]
    Bootstrap --> Update{CLI refresh enabled?}
    Update -->|yes| Codex[refresh Codex into user-space prefix]
    Update -->|yes| OpenCode[refresh OpenCode into user-space prefix]
    Update -->|no| StatusDisabled[write disabled/fallback status]
    Codex --> ValidateCodex{codex validates?}
    OpenCode --> ValidateOpenCode{opencode validates?}
    ValidateCodex -->|yes| LinkCodex[user PATH link selects refreshed codex]
    ValidateCodex -->|no| FallbackCodex[user PATH link absent; image codex remains]
    ValidateOpenCode -->|yes| LinkOpenCode[user PATH link selects refreshed opencode]
    ValidateOpenCode -->|no| FallbackOpenCode[user PATH link absent; image opencode remains]
    LinkCodex --> Status[write status and log active versions]
    FallbackCodex --> Status
    LinkOpenCode --> Status
    FallbackOpenCode --> Status
    StatusDisabled --> Status
    Status --> SSHD[start SSHD]
```

---

## Implementation Units

### U1. User-Space CLI Refresh Helper

**Goal:** Add a root-safe, agent-owned refresh helper that installs and validates Codex/OpenCode in persisted user space without corrupting fallback command selection.

**Requirements:** R1, R2, R3, R6, R7, R8, R10, R12

**Dependencies:** None

**Files:**
- Create: `terminal-workspace/scripts/update-agent-clis.sh`
- Modify: `terminal-workspace/Dockerfile`
- Test: `terminal-workspace/tests/cli-update-smoke.sh`

**Approach:**
- Run the helper as `agent`, never as root, after the home volume is writable.
- Use separate persisted prefixes for Codex and OpenCode installs so each tool can succeed or fail independently.
- Publish refreshed commands through stable user-space links only after the installed command passes validation.
- Remove or skip a user-space link for any tool whose startup refresh fails, allowing the image-baked fallback command to resolve later in PATH.
- Write a status artifact under the runtime state directory that records target version, active source, active version, and refresh outcome per tool.
- Support default `latest` targets plus optional per-tool version pins.

**Execution note:** Build this test-first with fake package-manager behavior; do not rely on live npm outage behavior to prove fallback paths.

**Patterns to follow:**
- Follow `terminal-workspace/scripts/bootstrap.sh` for agent-owned persisted directory creation.
- Follow `terminal-workspace/scripts/entrypoint.sh` logging style and shell portability expectations.
- Keep the Dockerfile copy/chmod pattern used for existing scripts.

**Test scenarios:**
- Happy path: with a fake package-manager command that installs working `codex` and `opencode` shims, the helper publishes both user-space commands, records refreshed status, and `command -v` resolves them before image fallbacks.
- Error path: when the fake package-manager command fails for both tools, the helper handles the failure as fallback state, leaves no broken user-space command links, and image-baked `codex` / `opencode` remain executable.
- Error path: when the fake package-manager command installs a command whose `--version` fails, the helper treats that tool as fallback rather than selecting the broken user-space command.
- Covers AE3. Mixed state: when Codex refresh succeeds and OpenCode refresh fails, Codex resolves from user space, OpenCode resolves from image fallback, and status clearly reports both sources.
- Edge case: version pin values are passed to the package install target for the relevant tool without affecting the other tool.
- Edge case: refresh disabled mode skips package installation, reports disabled/fallback state, and leaves fallback commands usable.

**Verification:**
- The helper can be exercised directly in the built image without starting SSHD.
- The helper never requires `sudo` or writes into global npm directories during refresh.
- Per-tool success, failure, validation failure, mixed state, disabled mode, and pins are covered by shell smoke tests.

---

### U2. Startup Integration and PATH Selection

**Goal:** Integrate CLI refresh into the existing container startup path so SSH sessions and tmux workloads automatically see the selected commands.

**Requirements:** R1, R3, R4, R5, R6, R7, R8, R10

**Dependencies:** U1

**Files:**
- Modify: `terminal-workspace/scripts/entrypoint.sh`
- Modify: `terminal-workspace/scripts/bootstrap.sh`
- Modify: `terminal-workspace/Dockerfile`
- Test: `terminal-workspace/tests/runtime-smoke.sh`
- Test: `terminal-workspace/tests/persistence-smoke.sh`

**Approach:**
- Add a stable user-space bin directory to shell PATH through the existing runtime profile and persisted shell startup files.
- Run the refresh helper after persisted home initialization and before SSHD starts.
- Treat refresh failure as non-fatal to container startup while logging clear warnings.
- Ensure SSH login shells, non-login bash shells, and tmux-launched commands resolve the same selected CLI paths.
- Preserve current Browserless endpoint validation, authorized key validation, SSH forwarding behavior, and token export behavior.

**Patterns to follow:**
- Follow the existing `run_bootstrap` pattern for executing user-owned initialization via `runuser`.
- Keep `/run/terminal-workspace/env` secret handling unchanged; CLI status should not expose provider tokens.
- Follow existing runtime smoke SSH wait and command execution helpers.

**Test scenarios:**
- Covers AE1. Successful startup refresh: after container startup with fake successful refresh behavior, SSH can connect and `codex --version` / `opencode --version` use refreshed user-space commands.
- Covers AE2. Failed startup refresh: after container startup with forced refresh failure, SSH still becomes ready and image-baked fallback `codex` / `opencode` commands work.
- Covers AE3. Mixed startup refresh: after container startup with one forced success and one forced failure, SSH sessions report the expected mixed sources and both commands remain executable.
- Integration: tmux sessions launched over SSH inherit the same PATH and selected CLI behavior as direct SSH commands.
- Regression: authorized-key failures, malformed authorized-key failures, Browserless validation failures, SSH agent forwarding, and remote forwarding still behave as before.
- Persistence: refreshed user-space directories live on the mounted home volume and survive container recreation when the home volume is retained.

**Verification:**
- Runtime smoke tests prove SSH availability in successful, failed, and mixed refresh conditions.
- Persistence smoke tests prove refreshed user-space tool state and status behavior do not break existing home/workspace persistence.
- Existing security-sensitive startup validations continue to pass.

---

### U3. Operator Configuration and Kubernetes Defaults

**Goal:** Expose minimal operator controls for automatic refresh, version pinning, and fallback behavior through existing Kubernetes configuration patterns.

**Requirements:** R1, R5, R8, R9, R11, R13, R14

**Dependencies:** U1, U2

**Files:**
- Modify: `terminal-workspace/k8s/base/configmap.yaml`
- Modify: `terminal-workspace/tests/k8s-manifests.sh`

**Approach:**
- Add non-secret default configuration to the existing ConfigMap for update policy and per-tool package targets.
- Keep default policy automatic and default package targets at `latest`.
- Allow operators to set `TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=disabled` or pinned `TERMINAL_WORKSPACE_CODEX_VERSION` / `TERMINAL_WORKSPACE_OPENCODE_VERSION` values without changing the image.
- Keep the StatefulSet's private SSH service, PVCs, secret refs, and security context unchanged.
- Extend manifest smoke tests to assert the refresh defaults are present and that no public SSH exposure or browser-era privileges are introduced.

**Patterns to follow:**
- Follow current `terminal-workspace/k8s/base/configmap.yaml` naming style for operator-tunable environment variables.
- Keep secrets in `terminal-workspace/k8s/base/secret.example.yaml` only when values are genuinely secret; CLI package targets and policy are not secrets.
- Follow `terminal-workspace/tests/k8s-manifests.sh` YAML assertions for manifest invariants.

**Test scenarios:**
- Happy path: rendered manifests include automatic refresh defaults and package targets while retaining one StatefulSet replica and two PVC templates.
- Edge case: version pins are represented as non-secret ConfigMap values, not Secret placeholders.
- Regression: rendered manifests still exclude the example Secret from the base kustomization.
- Regression: rendered manifests still avoid `LoadBalancer`, `nodePort`, privileged mode, `SYS_ADMIN`, and browser-era privileges.

**Verification:**
- `kubectl kustomize` output passes the existing manifest checks plus new refresh configuration assertions.
- Optional kubeconform validation continues to pass when available.
- Server-side dry-run remains compatible with the existing cluster validation path.

---

### U4. Status Command and Operator Documentation

**Goal:** Make active CLI versions, refreshed/fallback source, version drift, and operator controls visible to daily users and cluster operators.

**Requirements:** R8, R9, R10, R11, R13, R14

**Dependencies:** U1, U2, U3

**Files:**
- Create: `terminal-workspace/bin/terminal-workspace-tool-status`
- Modify: `terminal-workspace/Dockerfile`
- Modify: `terminal-workspace/README.md`
- Modify: `docs/terminal-workspace.md`
- Modify: `docs/architecture.md`
- Modify: `README.md`
- Modify: `terminal-workspace/tests/docs-smoke.sh`
- Test: `terminal-workspace/tests/cli-update-smoke.sh`
- Test: `terminal-workspace/tests/runtime-smoke.sh`

**Approach:**
- Add a small status command available on PATH that reports the current Codex/OpenCode command source and version from startup status, with live command checks as a fallback when status is missing.
- Document the default automatic-on-start behavior, image fallback behavior, mixed state behavior, disable policy, version pins, and version drift between pods using the same image.
- Keep documentation explicit that image rebuilds remain necessary for base OS/runtime/security changes, but not for ordinary Codex/OpenCode freshness.
- Extend docs smoke checks to prevent the new guidance from drifting out of the operator guide.

**Patterns to follow:**
- Follow concise CLI/documentation style already used in `docs/terminal-workspace.md`.
- Follow `terminal-workspace/tests/docs-smoke.sh` grep-based coverage for key operator promises.
- Keep docs focused on terminal workspace operation, not broader package governance.

**Test scenarios:**
- Happy path: after successful refresh, the status command reports refreshed source and non-empty versions for both tools.
- Error path: after failed refresh, the status command reports fallback source and non-empty fallback versions for both tools.
- Covers AE3. Mixed state: the status command reports one refreshed tool and one fallback tool without collapsing the state into a generic success/failure line.
- Docs coverage: operator docs mention automatic startup refresh, fallback behavior, disabling refresh, version pins, and same-image version drift.

**Verification:**
- The status command works inside SSH sessions and direct container checks.
- Docs smoke tests fail if the operator guide omits the refresh/fallback/pin/version-drift guidance.

---

### U5. Aggregate Smoke Coverage and CI Wiring

**Goal:** Ensure the full verification path covers CLI auto-update behavior without depending on live upstream package release timing.

**Requirements:** R1, R5, R6, R7, R8, R9, R10, R13

**Dependencies:** U1, U2, U3, U4

**Files:**
- Modify: `terminal-workspace/tests/run-all.sh`
- Modify: `.github/workflows/terminal-workspace-smoke.yml`
- Test: `terminal-workspace/tests/cli-update-smoke.sh`
- Test: `terminal-workspace/tests/runtime-smoke.sh`
- Test: `terminal-workspace/tests/persistence-smoke.sh`
- Test: `terminal-workspace/tests/k8s-manifests.sh`
- Test: `terminal-workspace/tests/docs-smoke.sh`

**Approach:**
- Add the CLI update smoke test to the aggregate runner before runtime and persistence tests.
- Keep CI using the existing single terminal workspace smoke job; no separate publishing or deployment workflow is introduced.
- Use deterministic fake package-manager scenarios for refresh success/failure/mixed coverage so CI does not depend on npm outage timing or upstream release timing.
- Keep the existing image smoke test responsible for proving fallback Codex/OpenCode commands are baked into the image.

**Patterns to follow:**
- Follow the current `terminal-workspace/tests/run-all.sh` single-command verification convention.
- Follow the existing GitHub Actions job shape and timeout.

**Test scenarios:**
- Aggregate: `run-all.sh` executes docs, manifests, image, CLI update, runtime, and persistence smoke tests in an order that catches missing fallback tools before startup refresh tests.
- CI: the terminal workspace smoke workflow still runs the aggregate runner and requires no cluster credentials.
- Regression: adding refresh coverage does not make CI publish images or deploy to a cluster.

**Verification:**
- The aggregate smoke runner passes locally.
- The GitHub Actions workflow remains focused on smoke validation only.
- The verification path proves both freshness behavior and fallback availability.

---

## System-Wide Impact

- **Interaction graph:** Startup gains one refresh step between persisted home bootstrap and SSHD launch; daily user interaction remains SSH/tmux-first.
- **Error propagation:** Package install and validation failures should be converted into logged fallback status, not container startup failure.
- **State lifecycle risks:** User-space CLI links and status artifacts must not point at failed or half-installed commands; per-tool prefixes limit blast radius.
- **API surface parity:** SSH sessions, tmux sessions, direct container smoke checks, and Kubernetes manifests should all see the same update policy and selected command behavior.
- **Integration coverage:** Runtime tests must prove the full startup-to-SSH path because helper-only tests cannot prove PATH behavior in login shells and tmux.
- **Unchanged invariants:** Secrets are still runtime-only; public SSH exposure remains out of scope; the workspace still avoids browser/UI runtime packages and broad sudo.

---

## Risks & Dependencies

| Risk | Mitigation |
|------|------------|
| Upstream latest release is broken | Allow per-tool version pins and preserve image-baked fallback when validation fails |
| npm registry or network is unavailable at startup | Treat refresh failure as non-fatal and start SSHD with fallback commands |
| Partially refreshed tool state masks fallback commands | Use per-tool prefixes and publish only validated stable user-space links |
| Startup becomes slow | Keep refresh bounded and log timing/failure clearly; defer exact timeout tuning to implementation |
| Same-image pods run different CLI versions | Document this as intentional and expose active versions through logs/status |
| Refresh path accidentally writes into image/global npm directories | Run refresh as `agent` with explicit user-space prefix and test that global fallback paths remain intact |

---

## Documentation / Operational Notes

- Document normal operation: restart pod to attempt latest CLI refresh, then check active versions with the status command.
- Document fallback operation: SSH still starts when refresh fails; status/logs show fallback source.
- Document version pins for temporary rollback when latest Codex/OpenCode breaks.
- Document disable policy for clusters that need fully image-controlled CLI versions.
- Document that base image rebuilds remain necessary for OS packages, Node/npm, SSHD, GitHub CLI, and security fixes.

---

## Sources & References

- **Origin document:** `docs/brainstorms/2026-05-21-terminal-workspace-cli-auto-update-requirements.md`
- Related code: `terminal-workspace/scripts/entrypoint.sh`
- Related code: `terminal-workspace/scripts/bootstrap.sh`
- Related code: `terminal-workspace/Dockerfile`
- Related tests: `terminal-workspace/tests/runtime-smoke.sh`
- Related tests: `terminal-workspace/tests/persistence-smoke.sh`
- Related tests: `terminal-workspace/tests/k8s-manifests.sh`
- External docs: https://developers.openai.com/codex/cli
- External docs: https://opencode.ai/docs
- External docs: https://docs.npmjs.com/updating-packages-downloaded-from-the-registry/
- External docs: https://kubernetes.io/docs/concepts/containers/images/
