# syntax=docker/dockerfile:1
# Devbox: Paseo daemon + agent CLIs + Docker CLI (talks to a dind sidecar) + sshd for VS Code Remote-SSH.
# The paseo user (uid 1000) comes from the base image and the final USER is 1000:1000. The upstream ENTRYPOINT
# (tini -> paseo-docker-entrypoint) is kept: with no args it starts the daemon, with args it execs them, so
# the ssh container passes /usr/local/bin/devbox-sshd as args. As non-root it skips its gosu/chown paths.
FROM ghcr.io/getpaseo/paseo:0.18.1@sha256:e9f76774d008f3eed51c08e4fc16905874031735e7cf527cc013b3ec4dc529f7

# renovate: datasource=npm depName=@anthropic-ai/claude-code
ARG CLAUDE_CODE_VERSION=2.1.332
# renovate: datasource=npm depName=@openai/codex
ARG CODEX_VERSION=0.172.0
# renovate: datasource=npm depName=@devcontainers/cli
ARG DEVCONTAINERS_CLI_VERSION=0.91.0
# renovate: datasource=npm depName=opencode-ai
ARG OPENCODE_VERSION=1.19.6

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Docker CE CLI (+ buildx/compose) and GitHub CLI apt repos
RUN set -eux; \
    install -m 0755 -d /etc/apt/keyrings; \
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc; \
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli-archive-keyring.gpg; \
    chmod a+r /etc/apt/keyrings/docker.asc /etc/apt/keyrings/githubcli-archive-keyring.gpg; \
    codename="$(. /etc/os-release && echo "${VERSION_CODENAME}")"; \
    arch="$(dpkg --print-architecture)"; \
    echo "deb [arch=${arch} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian ${codename} stable" > /etc/apt/sources.list.d/docker.list; \
    echo "deb [arch=${arch} signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" > /etc/apt/sources.list.d/github-cli.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
      docker-buildx-plugin \
      docker-ce-cli \
      docker-compose-plugin \
      gh \
      git-lfs \
      jq \
      less \
      openssh-server \
      python3 \
      python3-venv \
      ripgrep \
      rsync \
      tmux \
      unzip \
      vim-tiny; \
    rm -rf /var/lib/apt/lists/*; \
    rm -f /etc/ssh/ssh_host_*

RUN set -eux; \
    npm install -g \
      "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
      "@devcontainers/cli@${DEVCONTAINERS_CLI_VERSION}" \
      "@openai/codex@${CODEX_VERSION}" \
      "opencode-ai@${OPENCODE_VERSION}"; \
    npm cache clean --force; \
    claude --version; \
    codex --version; \
    devcontainer --version; \
    opencode --version; \
    docker --version; \
    docker compose version

COPY rootfs/ /
RUN chmod 0755 /usr/local/bin/devbox-sshd

ENV DISABLE_AUTOUPDATER=1 \
    DOCKER_HOST=unix:///run/dind/docker.sock

USER 1000:1000
