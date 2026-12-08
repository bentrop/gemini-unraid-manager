# shellcheck shell=bash
# Appended to /etc/bash.bashrc in the image by gemini-unraid-manager.
#
# Every interactive bash in this container (Unraid's Console button, or
# `docker exec -it gemini-unraid-manager bash`) attaches straight to the
# active agent session (`gemini` or `agy`). Ctrl-b then d detaches and lands
# back in this shell.
# Non-interactive shells (`bash -c`, the healthcheck) do not read this file.

if [ -z "${TMUX:-}" ] && [ -t 0 ] && tmux has-session -t "=${TMUX_SESSION:-main}" 2>/dev/null; then
  tmux attach -t "=${TMUX_SESSION:-main}"
  echo
  if tmux has-session -t "=${TMUX_SESSION:-main}" 2>/dev/null; then
    echo "Detached from the ${AGENT_CLI:-gemini} session (it keeps running)."
    echo "  back in:  tmux attach -t ${TMUX_SESSION:-main}"
    echo "  leave:    exit"
    echo "  re-login: gemini-login"
    gemini-login --warn 2>/dev/null
  else
    echo "The ${AGENT_CLI:-gemini} session has ended (container stopping, or the agent exited and is restarting)."
  fi
fi
