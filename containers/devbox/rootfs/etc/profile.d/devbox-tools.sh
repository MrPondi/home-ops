# shellcheck shell=sh
[ -n "${__devbox_tools_sourced:-}" ] && return
__devbox_tools_sourced=1
case ":${PATH}:" in
  *":${KREW_ROOT:-$HOME/.krew}/bin:"*) ;;
  *) PATH="${KREW_ROOT:-$HOME/.krew}/bin:${PATH}" ;;
esac
if [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi
if [ -n "${BASH_VERSION:-}" ] && command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash)"
fi
