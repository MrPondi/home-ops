# syntax=docker/dockerfile:1
# Devbox images, one Dockerfile with a target per container:
#   devbox  the shared workstation: agent CLIs, Docker CLI (talks to the dind sidecar), gh, mise, the Homebrew seed
#           and sshd for VS Code Remote-SSH. Its default command runs sshd.
#   paseo   devbox + the Paseo daemon (harness sidecar).
# Harnesses start the agents as child processes in their own container, so every harness target builds FROM devbox
# and its agents find the same tools. The user is paseo (uid 1000, home /home/paseo): the home path predates the
# split (the image used to be based on ghcr.io/getpaseo/paseo) and absolute paths on the home PVC depend on it
# (~/.claude/projects keys, git worktrees, compose bind mounts inside dind).
# Node 22 like upstream Paseo's image (the one Paseo is tested on); it still ships yarn and corepack
FROM docker.io/library/node:22.23.5-bookworm-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb AS devbox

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

# Agent config dirs on the home PVC; sshd_config SetEnv mirrors these for SSH/VS Code sessions
ENV HOME=/home/paseo \
    CLAUDE_CONFIG_DIR=/home/paseo/.claude \
    CODEX_HOME=/home/paseo/.codex \
    XDG_CACHE_HOME=/home/paseo/.cache \
    XDG_CONFIG_HOME=/home/paseo/.config \
    XDG_DATA_HOME=/home/paseo/.local/share \
    XDG_STATE_HOME=/home/paseo/.local/state

# The node image's uid/gid 1000 user becomes paseo
RUN set -eux; \
    groupmod --new-name paseo node; \
    usermod --login paseo --home /home/paseo --move-home --shell /bin/bash node; \
    mkdir -p "${CLAUDE_CONFIG_DIR}" "${CODEX_HOME}" "${XDG_CACHE_HOME}" "${XDG_CONFIG_HOME}" "${XDG_DATA_HOME}" "${XDG_STATE_HOME}"; \
    chown -R paseo:paseo /home/paseo

# Docker CE CLI (+ buildx/compose) and GitHub CLI apt repos
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl; \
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
      lbzip2 \
      less \
      openssh-client \
      openssh-server \
      procps \
      python3 \
      python3-venv \
      ripgrep \
      rsync \
      tini \
      tmux \
      unzip \
      vim-tiny; \
    rm -rf /var/lib/apt/lists/*; \
    rm -f /etc/ssh/ssh_host_*

RUN set -eux; \
    npm install -g --cache /tmp/npm-cache \
      "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
      "@devcontainers/cli@${DEVCONTAINERS_CLI_VERSION}" \
      "@openai/codex@${CODEX_VERSION}" \
      "opencode-ai@${OPENCODE_VERSION}"; \
    rm -rf /tmp/npm-cache; \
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
WORKDIR /home/paseo
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/usr/local/bin/devbox-sshd"]

FROM devbox AS paseo

# renovate: datasource=npm depName=@getpaseo/cli
ARG PASEO_VERSION=0.18.1

USER root

# Upstream's image env; ONNXRUNTIME_NODE_INSTALL skips the onnxruntime download
ENV ONNXRUNTIME_NODE_INSTALL=skip \
    PASEO_HOME=/home/paseo/.paseo \
    PASEO_LISTEN=0.0.0.0:6767 \
    PASEO_LOG_FORMAT=json \
    PASEO_LOG_LEVEL=info \
    PASEO_WEB_UI_ENABLED=true

# Same layout as upstream's image: cli and server installed side by side at one version (the server, which also
# serves the web UI, would otherwise land nested under the cli package)
RUN set -eux; \
    npm install -g --cache /tmp/npm-cache \
      "@getpaseo/cli@${PASEO_VERSION}" \
      "@getpaseo/server@${PASEO_VERSION}"; \
    rm -rf /tmp/npm-cache; \
    node --check /usr/local/lib/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js

USER 1000:1000
EXPOSE 6767
CMD ["node", "/usr/local/lib/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js"]
