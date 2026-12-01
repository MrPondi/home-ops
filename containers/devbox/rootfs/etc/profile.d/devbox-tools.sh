# shellcheck shell=sh
[ -n "${__devbox_tools_sourced:-}" ] && return
__devbox_tools_sourced=1
# sshd scrubs the container env, so set what the image ENV and devbox-entrypoint set for the
# container's own processes. agy (Antigravity CLI) only honours exactly "true".
export AGY_CLI_DISABLE_AUTO_UPDATE=true
if [ -d /scratch ] && [ -w /scratch ]; then
  export CLAUDE_CODE_TMPDIR=/scratch
fi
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
