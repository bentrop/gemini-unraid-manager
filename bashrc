# shellcheck shell=bash
# Appended to /etc/bash.bashrc in the image by gemini-unraid-manager.
#
# Every interactive bash in this container (Unraid's Console button, or
# `docker exec -it gemini-unraid-manager bash`) attaches straight to the
# active agent session (`agy` or `gemini`). Ctrl-b then d detaches and lands
# back in this shell.
# Non-interactive shells (`bash -c`, the healthcheck) do not read this file.

# Where Docker is (guardian or raw socket), as everywhere in the container.
# shellcheck source=docker-env
. /usr/local/bin/docker-env

if [ -z "${TMUX:-}" ] && [ -t 0 ] && tmux has-session -t "=${TMUX_SESSION:-main}" 2>/dev/null; then
  # If the CLI is currently waiting on an OAuth sign-in screen, display the
  # clean, unwrapped single-line URL in this plain terminal BEFORE tmux takes
  # over mouse input, so it can be clicked or copied without wrapping spaces.
  _login_url=$(gemini-login --pending-url 2>/dev/null || true)
  if [ -n "$_login_url" ]; then
    echo "========================================================================"
    echo "Google Sign-In required for ${AGENT_CLI:-agy}"
    echo "Open this single-line URL in your browser (click or copy cleanly):"
    echo
    echo "$_login_url"
    echo
    echo "Sign in, copy the authorization code, then press Enter to attach"
    echo "to ${AGENT_CLI:-agy} and paste the code."
    echo "========================================================================"
    read -r _
  fi
  unset _login_url

  tmux attach -t "=${TMUX_SESSION:-main}"
  echo
  if tmux has-session -t "=${TMUX_SESSION:-main}" 2>/dev/null; then
    echo "Detached from the ${AGENT_CLI:-agy} session (it keeps running)."
    echo "  back in:    tmux attach -t ${TMUX_SESSION:-main}"
    echo "  leave:      exit"
    echo "  login URL:  gemini-login --url"
    echo "  re-login:   gemini-login"
    gemini-login --warn 2>/dev/null
  else
    echo "The ${AGENT_CLI:-agy} session has ended (container stopping, or the agent exited and is restarting)."
  fi
fi
