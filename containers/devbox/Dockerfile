# syntax=docker/dockerfile:1
FROM docker.io/library/node:26.14.0-bookworm-slim@sha256:c54438ba7af5c051f986abcbd084d07111a0c442343f3c27941806a4dddcb57c AS devbox

# renovate: datasource=custom.antigravity-cli depName=antigravity-cli
ARG ANTIGRAVITY_CLI_VERSION=1.5.25-4542227695927296
# renovate: datasource=npm depName=@anthropic-ai/claude-code
ARG CLAUDE_CODE_VERSION=2.1.337
# renovate: datasource=npm depName=@openai/codex
ARG CODEX_VERSION=0.172.0
# renovate: datasource=npm depName=@devcontainers/cli
ARG DEVCONTAINERS_CLI_VERSION=0.91.0
# renovate: datasource=npm depName=opencode-ai
ARG OPENCODE_VERSION=1.19.6
# renovate: datasource=github-releases depName=jdx/mise
ARG MISE_VERSION=v2026.12.4
# renovate: datasource=github-tags depName=Homebrew/brew
ARG HOMEBREW_VERSION=7.0.19
# renovate: datasource=docker depName=ghcr.io/siderolabs/kubelet
ARG KUBECTL_VERSION=v1.37.3
# renovate: datasource=github-releases depName=kubernetes-sigs/krew
ARG KREW_VERSION=v0.5.0

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV HOME=/home/dev \
    CLAUDE_CONFIG_DIR=/home/dev/.claude \
    CODEX_HOME=/home/dev/.codex \
    XDG_CACHE_HOME=/home/dev/.cache \
    XDG_CONFIG_HOME=/home/dev/.config \
    XDG_DATA_HOME=/home/dev/.local/share \
    XDG_STATE_HOME=/home/dev/.local/state

RUN set -eux; \
    groupmod --new-name dev node; \
    usermod --login dev --home /home/dev --move-home --shell /bin/bash node; \
    mkdir -p "${CLAUDE_CONFIG_DIR}" "${CODEX_HOME}" "${XDG_CACHE_HOME}" "${XDG_CONFIG_HOME}" "${XDG_DATA_HOME}" "${XDG_STATE_HOME}"; \
    chown -R dev:dev /home/dev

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

# Antigravity CLI (agy): Google ships no checksum file, so the download is checked against
# the MD5 that GCS serves for the object (x-goog-hash). Its state lives in ~/.gemini.
RUN set -eux; \
    case "$(dpkg --print-architecture)" in \
      amd64) agy_dir=linux-x64; agy_arch=x64 ;; \
      arm64) agy_dir=linux-arm; agy_arch=arm64 ;; \
      *) echo "unsupported arch" >&2; exit 1 ;; \
    esac; \
    url="https://storage.googleapis.com/antigravity-public/antigravity-cli/${ANTIGRAVITY_CLI_VERSION}/${agy_dir}/cli_linux_${agy_arch}.tar.gz"; \
    tmp="$(mktemp -d)"; \
    curl -fsSL -D "${tmp}/headers" -o "${tmp}/agy.tar.gz" "${url}"; \
    md5="$(tr -d '\r' < "${tmp}/headers" | sed -n 's/^x-goog-hash: md5=//Ip')"; \
    test -n "${md5}"; \
    test "$(openssl dgst -md5 -binary "${tmp}/agy.tar.gz" | base64)" = "${md5}"; \
    tar -xzf "${tmp}/agy.tar.gz" -C "${tmp}" antigravity; \
    install -m 0755 "${tmp}/antigravity" /usr/local/bin/agy; \
    HOME="${tmp}" AGY_CLI_DISABLE_AUTO_UPDATE=true agy --version; \
    rm -rf "${tmp}"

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

RUN set -eux; \
    arch="$(dpkg --print-architecture)"; \
    case "${arch}" in \
      amd64|arm64) ;; \
      *) echo "unsupported arch" >&2; exit 1 ;; \
    esac; \
    tmp="$(mktemp -d)"; \
    base="https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${arch}"; \
    curl -fsSL -o "${tmp}/kubectl" "${base}/kubectl"; \
    echo "$(curl -fsSL "${base}/kubectl.sha256")  ${tmp}/kubectl" | sha256sum -c -; \
    install -m 0755 "${tmp}/kubectl" /usr/local/bin/kubectl; \
    base="https://github.com/kubernetes-sigs/krew/releases/download/${KREW_VERSION}"; \
    tarball="krew-linux_${arch}.tar.gz"; \
    curl -fsSL -o "${tmp}/${tarball}" "${base}/${tarball}"; \
    echo "$(curl -fsSL "${base}/${tarball}.sha256")  ${tmp}/${tarball}" | sha256sum -c -; \
    tar -xzf "${tmp}/${tarball}" -C "${tmp}" "./krew-linux_${arch}"; \
    install -m 0755 "${tmp}/krew-linux_${arch}" /usr/local/bin/kubectl-krew; \
    kubectl version --client; \
    KREW_ROOT="${tmp}/krew" kubectl krew version; \
    rm -rf "${tmp}"

# /home/linuxbrew is the devbox-tools PVC mount, which hides whatever the image puts there, so the
# Homebrew prefix and the krew plugin index are staged under /usr/local/share and copied onto the
# volume by devbox-tools-seed on first start
RUN set -eux; \
    seed=/usr/local/share/devbox/tools-seed; \
    mkdir -p "${seed}/.linuxbrew/bin" /home/linuxbrew/krew /home/linuxbrew/mise; \
    git clone --depth 1 --branch "${HOMEBREW_VERSION}" https://github.com/Homebrew/brew "${seed}/.linuxbrew/Homebrew"; \
    ln -s ../Homebrew/bin/brew "${seed}/.linuxbrew/bin/brew"; \
    git clone --depth 1 https://github.com/kubernetes-sigs/krew-index.git "${seed}/krew-index"; \
    chown -R 1000:1000 "${seed}" /home/linuxbrew

COPY rootfs/ /
RUN set -eux; \
    chmod 0755 \
      /etc/profile.d/devbox-tools.sh \
      /usr/local/bin/devbox-entrypoint \
      /usr/local/bin/devbox-sshd \
      /usr/local/bin/devbox-tools-seed; \
    printf '\n. /etc/profile.d/devbox-tools.sh\n' >> /etc/bash.bashrc

ENV AGY_CLI_DISABLE_AUTO_UPDATE=true \
    DISABLE_AUTOUPDATER=1 \
    DOCKER_HOST=unix:///run/dind/docker.sock \
    HOMEBREW_NO_ANALYTICS=1 \
    HOMEBREW_NO_ENV_HINTS=1 \
    KREW_ROOT=/home/linuxbrew/krew \
    MISE_DATA_DIR=/home/linuxbrew/mise \
    PATH=/home/linuxbrew/mise/shims:/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:/home/linuxbrew/krew/bin:${PATH}

USER 1000:1000
WORKDIR /home/dev
# smoke-test the seed, then drop its output: the volumes mounted over these paths get their own copy
RUN set -eux; \
    devbox-tools-seed; \
    brew --version; \
    kubectl krew search browse-pvc; \
    rm -rf /home/linuxbrew/.linuxbrew /home/linuxbrew/.seed.lock /home/linuxbrew/krew/index "${HOME}/.krew" "${XDG_CACHE_HOME}/Homebrew"
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/devbox-entrypoint"]
CMD ["/usr/local/bin/devbox-sshd"]
