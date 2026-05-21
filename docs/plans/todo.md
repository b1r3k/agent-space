---
title: "Work checklist: Kubernetes terminal workspace"
date: 2026-05-21
source_plan: docs/plans/2026-05-21-001-feat-kubernetes-terminal-workspace-plan.md
---

# Work Checklist

- [x] U1: Add terminal workspace Dockerfile and image smoke test.
- [x] U2: Add SSHD runtime, bootstrap, config, and runtime smoke test.
- [x] U3: Add persistence and credential layout behavior with persistence smoke test.
- [x] U4: Add Kubernetes manifests and manifest smoke test.
- [x] U5: Add operator documentation and docs smoke test.
- [x] U6: Add aggregate smoke runner and GitHub Actions workflow.
- [x] Run full verification and shipping review.

# Review

Completed on 2026-05-21.

Verification run:

- `terminal-workspace/tests/run-all.sh` passed.
- Runtime smoke verified `ssh -A` agent forwarding and loopback-bound `ssh -R` remote forwarding through the containerized SSHD.
- `terminal-workspace/tests/k8s-manifests.sh` passed.
- `KUBECONFIG=/home/lukasz/workspace/blogs-websites/devops/talos/talos-tailscale/.kube/config TERMINAL_WORKSPACE_K8S_SERVER_DRY_RUN=true terminal-workspace/tests/k8s-manifests.sh` passed.
- `kubeconform v0.7.0` schema validation passed through `terminal-workspace/tests/k8s-manifests.sh`.
- `bash -n terminal-workspace/scripts/*.sh terminal-workspace/tests/*.sh` passed.
- Container inspection confirmed no baked SSH host keys, no `sudo`, `AllowAgentForwarding yes`, `AllowTcpForwarding remote`, and `GatewayPorts no`.

Review results:

- Fixed review findings for baked SSH host keys, malformed `authorized_keys` acceptance, secret example deployment, broad sudo, session-wide provider token export, SSH forwarding defaults, partially configurable username, forbidden package checks, docs coverage, runtime Codex/OpenCode tmux smoke coverage, and CI manifest schema validation.
- Remaining known operational note: server-side dry run still reports Kubernetes PodSecurity restricted warnings for `runAsNonRoot` and `capabilities.drop=["ALL"]` because SSHD starts as root and the entrypoint initializes mounted directory ownership before handing interactive work to the `agent` user. The manifest sets `RuntimeDefault` seccomp and `allowPrivilegeEscalation: false`, avoids privileged mode, avoids broad sudo, and keeps SSH private by default.
- Follow-up adjustment: SSH agent forwarding and remote TCP forwarding are intentionally enabled by default for the terminal workflow; remote forwards remain loopback-bound with `GatewayPorts no`.

Post-deploy monitoring and validation:

- Watch pod logs for `terminal-workspace`, `sshd`, `authorized SSH keys`, `malformed`, and `Browserless endpoint`.
- Healthy signals: StatefulSet reaches one ready replica, SSH port-forward connects, `tmux attach -t codex` works after reconnect, `/home/agent` and `/workspace` data persist across pod recreation.
- Failure signals: CrashLoopBackOff, repeated auth failures from expected keys, missing mounted Secret, malformed Browserless endpoint errors, or PVC mount/ownership errors.
- Validation window: first workspace launch and first pod restart with retained PVCs.
