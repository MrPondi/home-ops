# shellcheck shell=sh
if [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi
if [ -n "${BASH_VERSION:-}" ] && [ -z "${__devbox_mise_activated:-}" ] && command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash)"
  __devbox_mise_activated=1
fi
