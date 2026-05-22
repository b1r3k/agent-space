# syntax=docker/dockerfile:1.7

FROM node:22-bookworm-slim

ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive \
    WORKSPACE_USER=agent \
    WORKSPACE_HOME=/home/agent \
    WORKSPACE_DIR=/workspace \
    TERMINAL_WORKSPACE_EXPORT_ENV="BROWSERLESS_WS_ENDPOINT GITHUB_PAT GH_TOKEN GITHUB_TOKEN" \
    TERMINAL_WORKSPACE_CLI_BIN_DIR=/usr/local/share/terminal-workspace/bin \
    TERMINAL_WORKSPACE_CLI_INSTALL_ROOT=/usr/local/share/terminal-workspace/clis \
    AUTHORIZED_KEYS_FILE=/run/secrets/terminal-workspace/authorized_keys \
    TERM=xterm-256color \
    SHELL=/bin/bash

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      gnupg \
      openssh-client \
    && install -d -m 0755 /etc/apt/keyrings \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      > /etc/apt/sources.list.d/github-cli.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
      build-essential \
      dnsutils \
      fd-find \
      fzf \
      gh \
      git \
      git-lfs \
      iproute2 \
      jq \
      less \
      locales \
      make \
      nano \
      netcat-openbsd \
      openssh-server \
      procps \
      psmisc \
      python3 \
      python3-pip \
      python3-venv \
      ripgrep \
      rsync \
      tar \
      tmux \
      tree \
      unzip \
      vim-tiny \
      wget \
      xz-utils \
      zip \
      zstd \
    && sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen \
    && locale-gen \
    && git lfs install --system \
    && rm -f /etc/ssh/ssh_host_* \
    && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8

RUN npm install -g @openai/codex@latest opencode-ai@latest pnpm \
    && npm cache clean --force

RUN USERNAME=agent \
    && if getent group "${USER_GID}" >/dev/null; then \
      existing_group="$(getent group "${USER_GID}" | cut -d: -f1)"; \
      if [ "${existing_group}" != "${USERNAME}" ]; then groupmod --new-name "${USERNAME}" "${existing_group}"; fi; \
    else \
      groupadd --gid "${USER_GID}" "${USERNAME}"; \
    fi \
    && if getent passwd "${USER_UID}" >/dev/null; then \
      existing_user="$(getent passwd "${USER_UID}" | cut -d: -f1)"; \
      if [ "${existing_user}" != "${USERNAME}" ]; then \
        usermod --login "${USERNAME}" --home "/home/${USERNAME}" --move-home --shell /bin/bash --gid "${USER_GID}" "${existing_user}"; \
      fi; \
    else \
      useradd --uid "${USER_UID}" --gid "${USER_GID}" --create-home --shell /bin/bash "${USERNAME}"; \
    fi \
    && install -d -m 0755 \
      /workspace \
      /run/sshd \
      /var/run/sshd \
      /opt/terminal-workspace \
      /usr/local/share/terminal-workspace/bin \
      /usr/local/share/terminal-workspace/clis \
    && install -d -m 0700 "/home/${USERNAME}/.ssh" \
    && install -d -m 0755 \
      "/home/${USERNAME}/.codex" \
      "/home/${USERNAME}/.config/gh" \
      "/home/${USERNAME}/.config/opencode" \
      "/home/${USERNAME}/.local/bin" \
      "/home/${USERNAME}/.terminal-workspace" \
    && chown -R "${USERNAME}:${USERNAME}" \
      "/home/${USERNAME}" \
      /usr/local/share/terminal-workspace \
      /workspace \
    && passwd -d "${USERNAME}" \
    && chage -I -1 -m 0 -M 99999 -E -1 "${USERNAME}"

COPY config/sshd_config /etc/ssh/sshd_config_terminal_workspace
COPY config/codex-config.toml /opt/terminal-workspace/codex-config.toml
COPY config/profile-motd.sh /etc/profile.d/terminal-workspace-motd.sh
COPY VERSION /opt/terminal-workspace/version
COPY bin/terminal-workspace-tool-status /usr/local/bin/terminal-workspace-tool-status
COPY scripts/entrypoint.sh /usr/local/bin/terminal-workspace-entrypoint
COPY scripts/bootstrap.sh /usr/local/bin/terminal-workspace-bootstrap
COPY scripts/update-agent-clis.sh /usr/local/bin/terminal-workspace-update-agent-clis

RUN chmod 0644 \
      /etc/ssh/sshd_config_terminal_workspace \
      /etc/profile.d/terminal-workspace-motd.sh \
      /opt/terminal-workspace/codex-config.toml \
      /opt/terminal-workspace/version \
    && chmod 0755 \
      /usr/local/bin/terminal-workspace-tool-status \
      /usr/local/bin/terminal-workspace-entrypoint \
      /usr/local/bin/terminal-workspace-bootstrap \
      /usr/local/bin/terminal-workspace-update-agent-clis

WORKDIR /workspace

EXPOSE 2222

VOLUME ["/home/agent", "/usr/local/share/terminal-workspace", "/workspace"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD pgrep -x sshd >/dev/null || exit 1

ENTRYPOINT ["terminal-workspace-entrypoint"]
CMD ["/usr/sbin/sshd", "-D", "-e", "-f", "/etc/ssh/sshd_config_terminal_workspace"]
