# syntax=docker/dockerfile:1
FROM devbox

# renovate: datasource=npm depName=@getpaseo/cli
ARG PASEO_VERSION=0.18.2

USER root

ENV ONNXRUNTIME_NODE_INSTALL=skip \
    PASEO_HOME=/home/paseo/.paseo \
    PASEO_LISTEN=0.0.0.0:6767 \
    PASEO_LOG_FORMAT=json \
    PASEO_LOG_LEVEL=info \
    PASEO_WEB_UI_ENABLED=true

RUN set -eux; \
    npm install -g --cache /tmp/npm-cache \
      "@getpaseo/cli@${PASEO_VERSION}" \
      "@getpaseo/server@${PASEO_VERSION}"; \
    rm -rf /tmp/npm-cache; \
    node --check /usr/local/lib/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js

USER 1000:1000
EXPOSE 6767
CMD ["/usr/local/bin/node", "/usr/local/lib/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js"]
