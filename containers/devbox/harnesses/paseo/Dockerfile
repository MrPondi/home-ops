# syntax=docker/dockerfile:1
# Paseo harness (ghcr.io/mrpondi/devbox-paseo): the devbox base plus the Paseo daemon. `devbox` is the base image,
# supplied as a named build context by ../../docker-bake.hcl.
FROM devbox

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
