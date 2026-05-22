---
title: "Work checklist: terminal workspace CLI auto update"
date: 2026-05-21
source_plan: docs/plans/2026-05-21-002-feat-terminal-workspace-cli-auto-update-plan.md
---

# Work Checklist

- [x] U1: Build test-first user-space CLI refresh helper with fake package-manager coverage.
- [x] U2: Integrate refresh into startup and PATH selection for SSH/tmux/runtime smoke.
- [x] U3: Add operator config defaults and manifest assertions.
- [x] U4: Add status command and operator/user documentation coverage.
- [x] U5: Wire aggregate smoke/CI coverage and run full verification.
- [x] Shipping: review diffs, read shipping workflow, update plan status, and summarize results.

# Review

Completed on 2026-05-21.

Verification run:

- `bash -n terminal-workspace/bin/terminal-workspace-tool-status terminal-workspace/scripts/entrypoint.sh terminal-workspace/scripts/bootstrap.sh terminal-workspace/scripts/update-agent-clis.sh terminal-workspace/tests/*.sh` passed.
- `git diff --check` passed.
- `terminal-workspace/tests/run-all.sh` passed.

Review results:

- Added review follow-ups for fail-fast helper behavior, local PATH parsing state, and status-command live fallback coverage.
- Confirmed refresh failure stays non-fatal to SSHD startup, refreshed links are only published after validation, and fallback commands remain later in PATH.
- Confirmed tests cover direct helper refresh success, install failure, validation failure, mixed state, pins, disabled mode, SSH/tmux PATH selection, Kubernetes defaults, docs coverage, and persisted home behavior.

Post-deploy monitoring and validation:

- Watch pod logs for `terminal-workspace cli-update`, `using refreshed`, `using fallback`, `install failed`, `validation failed`, and `starting SSHD`.
- Healthy signals: pod reaches ready state, SSH connects, `terminal-workspace-tool-status` reports source/version for both tools, and `codex --version` / `opencode --version` run in SSH and tmux sessions.
- Failure signals: repeated fallback from registry/network failures, validation failures for latest packages, missing status file, SSH readiness failure, or unexpected command paths outside `/usr/local/share/terminal-workspace/bin` and `/usr/local/bin`.
- Rollback/mitigation: set `TERMINAL_WORKSPACE_CLI_UPDATE_POLICY=disabled` or pin `TERMINAL_WORKSPACE_CODEX_VERSION` / `TERMINAL_WORKSPACE_OPENCODE_VERSION`, then restart the pod.
- Validation window: first pod start after deployment and first restart with retained home PVC.
