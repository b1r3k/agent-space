---
date: 2026-05-21
topic: kubernetes-terminal-agent-workspace
---

# Kubernetes Terminal Agent Workspace

## Summary

Build a reusable Kubernetes-compatible terminal workspace image for long-running coding-agent sessions. Daily operation stays SSH/tmux-first, with Codex, OpenCode, GitHub tooling, and development tools available without introducing a web UI control layer.

---

## Problem Frame

The current workflow uses multiple local terminal sessions to run coding agents against cloned GitHub repositories. That works, but the work remains tied to the local machine: long-running sessions are vulnerable to local disconnects, sleep, resource contention, and manual environment drift.

HolyClaude solves a broader problem by packaging a full AI development workstation with a web UI, CloudCLI, process supervision, and browser infrastructure. For this use case, that is too much surface area. The desired environment should preserve the existing terminal workflow while moving the runtime into Kubernetes. Browser automation can be treated as a separate project; a Browserless-compatible endpoint is enough if browser access is needed later.

---

## Actors

- A1. Developer/operator: Connects to the workspace, starts and supervises agent sessions, manages credentials, and reviews work.
- A2. Coding agent: Runs inside the workspace through terminal CLIs such as Codex or OpenCode, edits cloned repositories, and executes commands.
- A3. Kubernetes platform: Hosts the workspace pod, persistent storage, and networking.

---

## Key Flows

- F1. Start and reconnect to a long-running workspace
  - **Trigger:** The developer wants to move a coding task off the local machine.
  - **Actors:** A1, A3
  - **Steps:** Launch a workspace pod, connect over SSH, create or attach to a tmux session, disconnect locally, reconnect later, and reattach to the same session.
  - **Outcome:** Agent processes and terminal session state continue independently of the local machine.
  - **Covered by:** R1, R2, R3, R14, R15

- F2. Run multiple agents in one workspace
  - **Trigger:** The developer wants parallel coding work against one or more cloned repositories.
  - **Actors:** A1, A2
  - **Steps:** Open separate tmux sessions, panes, or windows; start different agent CLIs; let them operate concurrently; inspect results through terminal output, git diffs, and logs.
  - **Outcome:** Multiple agents can run at once without needing a separate UI or one container per agent.
  - **Covered by:** R4, R5, R6, R8

---

## Requirements

**Terminal workspace**
- R1. The deliverable must be a reusable container image suitable for running as a long-lived Kubernetes workspace pod.
- R2. The primary interaction model must be terminal access over SSH, with tmux available for persistent session management.
- R3. The workspace must remain usable after the developer disconnects locally; reconnecting should allow attaching to still-running terminal sessions.
- R4. The workspace must support multiple concurrent agent sessions inside the same pod.
- R5. The workspace must not require a web UI, browser IDE, dashboard, or CloudCLI-style control plane for normal use.

**Agent and development tooling**
- R6. The image must include Codex, OpenCode, GitHub CLI, git, SSH client tooling, tmux, and common command-line development utilities.
- R7. The image must be extensible enough to add or update provider-specific agent CLIs without changing the interaction model.
- R8. The workspace must support cloning and working on GitHub repositories from inside the pod.

**Persistence and credentials**
- R9. Home directory configuration, agent credentials, GitHub authentication, and working repositories must be persistable outside the immutable image.
- R10. Secrets must be supplied at runtime through Kubernetes-compatible mechanisms rather than baked into the image.
- R11. The workspace should tolerate pod restart when persistent storage is attached, while treating deliberate pod deletion or storage deletion as lifecycle boundaries.

**Browser boundary**
- R12. The first version must not bundle, run, or manage a browser runtime inside the workspace pod.
- R13. If browser automation is needed later, the workspace only needs a documented way for agents or tools to use an external Browserless-compatible endpoint.

**Kubernetes compatibility**
- R14. The workspace must have a straightforward Kubernetes launch path for one named workspace pod with persistent storage.
- R15. SSH access must be compatible with Kubernetes networking patterns such as Service exposure, port-forwarding, or an equivalent controlled connection path.
- R16. Resource requirements must be documented clearly enough that a Kubernetes operator can decide where the workspace can run.

---

## Acceptance Examples

- AE1. **Covers R1, R2, R3, R14, R15.** Given a Kubernetes cluster with persistent storage, when the developer launches a workspace pod and connects over SSH, they can create a tmux session, disconnect, reconnect later, and attach to the same session.
- AE2. **Covers R4, R6, R8.** Given a running workspace, when the developer starts Codex in one tmux session and OpenCode in another, both can work against cloned repositories without requiring separate containers.
- AE3. **Covers R5, R12.** Given the workspace is running, when the developer performs normal coding-agent work, no browser UI, dashboard, or in-pod browser runtime is required.
- AE4. **Covers R13.** Given browser automation becomes necessary later, when an external Browserless-compatible endpoint is configured, agents or tools can use that endpoint without the workspace running its own browser runtime.
- AE5. **Covers R9, R10, R11.** Given credentials and workspace data are mounted through Kubernetes storage or secrets, when the image is rebuilt or replaced, the developer does not need to re-bake secrets or lose repository work.

---

## Success Criteria

- The developer can move the current local multi-terminal agent workflow into Kubernetes with minimal habit change.
- Long-running agent sessions continue when the local machine disconnects, sleeps, or changes networks.
- The first usable version has less operational surface area than HolyClaude because it avoids a web UI and broad workstation orchestration.
- A downstream planner can design the image, Kubernetes launch path, and persistence model without inventing the core product behavior.

---

## Scope Boundaries

- In scope: a Kubernetes-ready terminal workspace image for one developer-operated workspace pod.
- In scope: SSH/tmux session management and multiple concurrent agent sessions inside one workspace.
- In scope: Codex, OpenCode, GitHub, git, common CLI tooling, persistence, and optional configuration for an external Browserless-compatible endpoint.
- Out of scope for the first version: CloudCLI, web dashboards, browser IDEs, remote desktop, VNC as the primary interface, and landing-page-style UI work.
- Out of scope for the first version: bundled browser runtime, in-pod browser sidecar, custom browser automation layer, or shared browser infrastructure managed by this project.
- Out of scope for the first version: a full Coder/DevPod-style workspace control plane, Kubernetes operator, multi-user quota system, or team governance layer.
- Out of scope for the first version: one isolated pod per agent by default, unless planning finds that shared-pod concurrency is not viable.

---

## Key Decisions

- Custom terminal workspace image over HolyClaude: The user wants to preserve terminal operation and avoid maintaining a UI layer.
- Custom image over Coder or DevPod initially: Existing workspace platforms remain useful references, but the minimum proof does not need a control plane.
- One workspace pod can host multiple agents: This keeps the first version close to the current local tmux workflow.
- Browser work is separate: Browserless is the acceptable external path for now, so the base terminal workspace should not carry browser runtime constraints.

---

## Dependencies / Assumptions

- The Kubernetes cluster can provide persistent storage for home/config and repository work.
- The developer can supply AI-provider and GitHub credentials through Kubernetes-compatible secrets or mounted config.
- SSH access to pods is acceptable in the target cluster, either directly, through port-forwarding, or through a controlled access layer.
- Browser automation, if needed later, is assumed to be provided by an external Browserless-compatible service.

---

## Outstanding Questions

### Deferred to Planning

- [Affects R6][Technical] Which base image and language toolchain set should be included by default without recreating HolyClaude's broad workstation image?
- [Affects R13][Technical] What environment variable or config convention should expose an external Browserless-compatible endpoint to agents and tools?
- [Affects R15][Technical] What SSH exposure model is safest and simplest for the target Kubernetes environment?
- [Affects R9-R11][Technical] Which directories should be persisted separately for home config, agent credentials, and repository work?
