# syntax=docker/dockerfile:1
FROM devbox

# renovate: datasource=github-releases depName=pingdotgg/t3code
ARG T3CODE_VERSION=v0.1.14

USER root

RUN set -eux; \
    case "$(dpkg --print-architecture)" in \
      amd64) t3_arch=x64 ;; \
      arm64) t3_arch=arm64 ;; \
      *) echo "unsupported arch" >&2; exit 1 ;; \
    esac; \
    version="${T3CODE_VERSION#v}"; \
    base="https://github.com/pingdotgg/t3code/releases/download/${T3CODE_VERSION}"; \
    tarball="t3-${version}-linux-${t3_arch}.tar.gz"; \
    tmp="$(mktemp -d)"; \
    curl -fsSL -o "${tmp}/${tarball}" "${base}/${tarball}"; \
    sha="$(curl -fsSL "${base}/SHA256SUMS" | awk -v f="${tarball}" '$2 == f { print $1 }')"; \
    test -n "${sha}"; \
    echo "${sha}  ${tmp}/${tarball}" | sha256sum -c -; \
    mkdir -p /opt/t3code; \
    tar -xzf "${tmp}/${tarball}" -C /opt/t3code --strip-components=1; \
    rm -rf "${tmp}"; \
    ln -s /opt/t3code/t3 /usr/local/bin/t3; \
    t3 --version

# Managed policy: versions come from Renovate, so in-app updates and update checks are off.
COPY policy.json /etc/t3code/policy.json

ENV T3CODE_HOME=/home/dev/.t3 \
    T3CODE_HOST=0.0.0.0 \
    T3CODE_NO_BROWSER=1 \
    T3CODE_PORT=3773

USER 1000:1000
EXPOSE 3773
CMD ["t3", "serve"]
