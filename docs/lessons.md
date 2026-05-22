# Lessons

## Terminal Workspace Image Volumes Are Part of the Contract

- Use Dockerfile `VOLUME` directives to document durable terminal-workspace state, not only runtime docs.
- Keep updateable agent npm packages in `/home/agent/.local/share/terminal-workspace` and selected CLI links in `/home/agent/.local/bin`.
- Prefer separate image volumes for agent settings/config directories such as `.codex`, `.config/opencode`, `.config/gh`, `.ssh`, and `.terminal-workspace` instead of advertising only one broad `/home/agent` volume.

## Kubernetes Validation Requires the Talos/Tailscale Kubeconfig

- Use `KUBECONFIG=/home/lukasz/workspace/blogs-websites/devops/talos/talos-tailscale/.kube/config` for Kubernetes commands in this workspace.
- The default kubeconfig may point at the same cluster with certificate validation failures, which can make manifest validation look broken when the local kubeconfig is the issue.
- CI or offline smoke tests should not depend on this private kubeconfig; keep those checks render/schema-focused unless explicitly running cluster validation.

## Terminal Workspace SSH Forwarding Defaults

- The terminal workspace should support `ForwardAgent` and `RemoteForward` out of the box.
- Keep remote forwards loopback-bound with `GatewayPorts no` unless the operator explicitly chooses public listener behavior.
- Runtime smoke tests should exercise both forwarded agent access and a real `ssh -R` tunnel so future security hardening does not silently break the intended terminal workflow.
