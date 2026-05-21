---
date: 2026-05-21
topic: terminal-workspace-cli-auto-update
---

# Terminal Workspace CLI Auto Update

## Summary

Add startup-time refresh for fast-moving agent CLIs in the terminal workspace, so Codex and OpenCode can stay current without rebuilding and redeploying the base image. If refresh fails, the workspace should still start and fall back to the image-baked CLI versions.

---

## Problem Frame

Codex, OpenCode, and similar agent CLIs change quickly. Baking them into the image makes every useful CLI release an image rebuild and Kubernetes rollout problem. That creates friction for a workspace that is meant to behave like a personal, always-available terminal machine.

The existing terminal workspace already separates durable user state from the immutable image through persisted home and workspace volumes. The same distinction matters for agent CLI freshness: slow-moving runtime infrastructure belongs in the image, while fast-moving user-facing CLIs need a path to update at workspace startup without making SSH availability depend on the package registry.

---

## Actors

- A1. Developer/operator: Uses the workspace daily, expects recent agent CLIs, and needs SSH access even when updates fail.
- A2. Workspace startup process: Prepares the persisted home, refreshes user-space tools, logs outcomes, and starts SSHD.
- A3. Agent CLI tools: Codex and OpenCode binaries invoked by the developer and coding agents.
- A4. Package registry/network: External source for latest CLI packages and a possible point of failure.

---

## Key Flows

- F1. Successful startup refresh
  - **Trigger:** A workspace pod starts or restarts with network access to the package registry.
  - **Actors:** A1, A2, A3, A4
  - **Steps:** Startup prepares the user-space tool location, refreshes Codex and OpenCode to current versions, verifies the commands are usable, logs the selected versions, and then starts SSHD.
  - **Outcome:** New SSH sessions use the refreshed CLIs from persisted user space.
  - **Covered by:** R1, R2, R3, R4, R7, R8

- F2. Failed startup refresh with fallback
  - **Trigger:** A workspace pod starts while the package registry is unavailable, the network fails, or the latest package cannot be installed cleanly.
  - **Actors:** A1, A2, A3, A4
  - **Steps:** Startup attempts the refresh, detects failure, records a clear warning, preserves SSH availability, and leaves image-baked fallback CLIs usable.
  - **Outcome:** The developer can still connect and work, even if the CLIs are not the newest available versions.
  - **Covered by:** R5, R6, R7, R9, R10

- F3. Version visibility during normal use
  - **Trigger:** The developer connects after startup or investigates tool freshness.
  - **Actors:** A1, A2, A3
  - **Steps:** The workspace exposes enough startup log or status information to show which Codex and OpenCode versions are active and whether the most recent refresh succeeded.
  - **Outcome:** The developer can tell whether they are using refreshed tools or image fallback tools.
  - **Covered by:** R8, R10, R11

---

## Requirements

**Update behavior**
- R1. The workspace must automatically attempt to refresh Codex and OpenCode during pod startup.
- R2. Refreshed CLIs must be installed into persisted user space rather than into immutable image layers.
- R3. Refreshed user-space CLIs must take precedence over image-baked fallback CLIs for interactive SSH sessions and tmux workloads.
- R4. Refresh behavior must preserve the existing terminal workflow; users should still connect over SSH and run the normal `codex` and `opencode` commands.

**Fallback and availability**
- R5. A failed refresh must not prevent SSHD from starting.
- R6. When refresh fails, the workspace must leave image-baked Codex and OpenCode versions available as fallback commands.
- R7. Startup must avoid producing a partially selected tool state where one command path is refreshed but unusable without a visible warning.

**Observability and control**
- R8. Startup logs must report the active Codex and OpenCode versions after refresh or fallback selection.
- R9. Refresh failures must be visible in logs with enough context for the developer/operator to distinguish network, registry, install, and command-validation failures where practical.
- R10. The workspace must make it clear whether the active tools came from refreshed user space or image fallback.
- R11. The behavior must acknowledge that two pods using the same base image may run different CLI versions depending on startup timing.

**Image and deployment boundary**
- R12. The base image must remain responsible for stable infrastructure such as SSHD, tmux, Node/npm, git, GitHub CLI, and fallback Codex/OpenCode installs.
- R13. The default operating model must not require rebuilding or redeploying the image solely because Codex or OpenCode released a new version.
- R14. Full image release automation for every upstream CLI release is not required for this capability.

---

## Acceptance Examples

- AE1. **Covers R1, R2, R3, R4, R8.** Given the pod starts with package registry access, when startup completes, SSH sessions use refreshed Codex and OpenCode binaries from persisted user space and logs show the active versions.
- AE2. **Covers R5, R6, R9, R10.** Given the pod starts while the package registry is unreachable, when startup completes, SSHD is running, fallback image-baked `codex` and `opencode` commands work, and logs clearly say refresh failed.
- AE3. **Covers R7.** Given Codex refresh succeeds but OpenCode refresh fails, when startup completes, the workspace avoids silently presenting an unusable command path and reports which tool is refreshed versus fallback.
- AE4. **Covers R11, R13.** Given two workspace pods start from the same image at different times, when upstream CLI releases change between those starts, each pod may expose different active CLI versions without requiring an image rollout.

---

## Success Criteria

- The developer normally gets fresh Codex and OpenCode versions after pod restart without rebuilding or redeploying the terminal workspace image.
- SSH availability is preserved when the package registry, network, or latest CLI release misbehaves.
- A downstream planner can design startup update behavior, fallback selection, persistence, and verification without inventing the intended product tradeoffs.
- Operational docs clearly explain why the base image version and active CLI versions can differ.

---

## Scope Boundaries

- In scope: startup-time refresh of Codex and OpenCode for the terminal workspace.
- In scope: persisted user-space CLI installation that takes precedence over image-baked fallback tools.
- In scope: startup logs or status output that expose active versions and refresh/fallback state.
- In scope: fallback behavior that keeps SSH available when refresh fails.
- Out of scope: failing the pod solely because the newest CLI package cannot install.
- Out of scope: rebuilding, publishing, and deploying a new terminal workspace image for every upstream CLI release.
- Out of scope: a multi-user package governance system, approval workflow, or organization-wide version policy.
- Out of scope: automatic updates for arbitrary developer tools beyond the fast-moving agent CLIs named here.

---

## Key Decisions

- Automatic on pod start: Freshness should happen without the developer remembering to run an update command.
- Fallback over CrashLoop: Workspace access is more important than guaranteeing the newest CLI at startup.
- User-space tools over image rebuilds: Fast-moving CLIs should live on persisted home storage, while the image carries stable infrastructure and fallback versions.
- Version drift is acceptable: Two workspaces using the same image may legitimately run different CLI versions when they started at different times.

---

## Dependencies / Assumptions

- The workspace has a persisted home volume or equivalent user-space storage available before CLI refresh runs.
- The base image continues to include Node/npm and fallback Codex/OpenCode installs.
- The package registry and network may be unavailable during startup and must be treated as unreliable dependencies.
- Codex and OpenCode continue to provide command-line installs suitable for non-interactive startup refresh.

---

## Outstanding Questions

### Deferred to Planning

- [Affects R2-R3][Technical] Which exact user-space install location and PATH ordering should be used for refreshed CLIs?
- [Affects R7][Technical] Should refresh selection be per-tool or all-or-nothing when one CLI updates successfully and another fails validation?
- [Affects R8-R10][Technical] Should version/fallback state be exposed only in startup logs, or also through a user-facing status command?
- [Affects R1][Technical] Should operators be able to disable startup refresh or pin a temporary CLI version when latest is broken?
