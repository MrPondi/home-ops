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
# renovate: datasource=github-releases depName=jdx/mise
ARG MISE_VERSION=v2026.11.15
# renovate: datasource=github-tags depName=Homebrew/brew
ARG HOMEBREW_VERSION=7.0.17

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
      build-essential \
      docker-buildx-plugin \
      docker-ce-cli \
      docker-compose-plugin \
      file \
      gh \
      git \
      git-lfs \
      jq \
      less \
      openssh-server \
      procps \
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

# mise; tools land in MISE_DATA_DIR on the devbox-tools PVC
RUN set -eux; \
    case "$(dpkg --print-architecture)" in \
      amd64) mise_arch=x64 ;; \
      arm64) mise_arch=arm64 ;; \
      *) echo "unsupported arch" >&2; exit 1 ;; \
    esac; \
    base="https://github.com/jdx/mise/releases/download/${MISE_VERSION}"; \
    tarball="mise-${MISE_VERSION}-linux-${mise_arch}.tar.gz"; \
    tmp="$(mktemp -d)"; \
    curl -fsSL -o "${tmp}/${tarball}" "${base}/${tarball}"; \
    sha="$(curl -fsSL "${base}/SHASUMS256.txt" | awk -v f="./${tarball}" '$2 == f { print $1 }')"; \
    echo "${sha}  ${tmp}/${tarball}" | sha256sum -c -; \
    tar -xzf "${tmp}/${tarball}" -C /usr/local --strip-components=1 mise/bin/mise; \
    rm -rf "${tmp}"; \
    mise --version

# Homebrew seed, copied onto the devbox-tools PVC by the tools-seed init container
RUN set -eux; \
    brew_dir=/home/linuxbrew/.linuxbrew; \
    mkdir -p "${brew_dir}/bin" /home/linuxbrew/mise; \
    git clone --depth 1 --branch "${HOMEBREW_VERSION}" https://github.com/Homebrew/brew "${brew_dir}/Homebrew"; \
    ln -s ../Homebrew/bin/brew "${brew_dir}/bin/brew"; \
    chown -R 1000:1000 /home/linuxbrew; \
    runuser -u paseo -- "${brew_dir}/bin/brew" --version

COPY rootfs/ /
RUN set -eux; \
    chmod 0755 /usr/local/bin/devbox-sshd /etc/profile.d/devbox-tools.sh; \
    printf '\n. /etc/profile.d/devbox-tools.sh\n' >> /etc/bash.bashrc

ENV DISABLE_AUTOUPDATER=1 \
    DOCKER_HOST=unix:///run/dind/docker.sock \
    HOMEBREW_NO_ANALYTICS=1 \
    HOMEBREW_NO_ENV_HINTS=1 \
    KREW_ROOT=/home/linuxbrew/krew \
    MISE_DATA_DIR=/home/linuxbrew/mise \
    PATH=/home/linuxbrew/mise/shims:/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:/home/linuxbrew/krew/bin:${PATH}

USER 1000:1000
