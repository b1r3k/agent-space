# Lessons

## Terminal Workspace Image Volumes Are Part of the Contract

- Use Dockerfile `VOLUME` directives to document durable terminal-workspace state, not only runtime docs.
- Keep updateable agent npm packages and selected CLI links under the single `/usr/local/share/terminal-workspace` update volume.
- Advertise `/home/agent` as one volume for agent settings/config/state instead of splitting `.codex`, `.config/opencode`, `.config/gh`, `.ssh`, and `.terminal-workspace` into separate image volumes.
- Use `GITHUB_PAT` as the explicit operator-facing GitHub PAT secret, then map it to `GH_TOKEN` for `gh` so users do not have to infer whether `GH_TOKEN` or `GITHUB_TOKEN` is the PAT.

## Kubernetes Validation Requires the Talos/Tailscale Kubeconfig

- Use `KUBECONFIG=/home/lukasz/workspace/blogs-websites/devops/talos/talos-tailscale/.kube/config` for Kubernetes commands in this workspace.
- The default kubeconfig may point at the same cluster with certificate validation failures, which can make manifest validation look broken when the local kubeconfig is the issue.
- CI or offline smoke tests should not depend on this private kubeconfig; keep those checks render/schema-focused unless explicitly running cluster validation.

## Terminal Workspace SSH Forwarding Defaults

- The terminal workspace should support `ForwardAgent` and `RemoteForward` out of the box.
- Keep remote forwards loopback-bound with `GatewayPorts no` unless the operator explicitly chooses public listener behavior.
- Runtime smoke tests should exercise both forwarded agent access and a real `ssh -R` tunnel so future security hardening does not silently break the intended terminal workflow.

## Terminal Workspace Login Profiles

- Keep `/etc/profile.d` scripts idempotent because SSH login shells and user profile files can source global profile state through more than one path.
- Do not generate `~/.profile` files that source `/etc/profile`; login shells already handle the global profile before user profile files.
