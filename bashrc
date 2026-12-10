# shellcheck shell=bash
# Appended to /etc/bash.bashrc in the image by gemini-unraid-manager.
#
# Every interactive bash in this container (Unraid's Console button, or
# `docker exec -it gemini-unraid-manager bash`) attaches straight to the
# active agent session (`agy` or `gemini`). Ctrl-b then d detaches and lands
# back in this shell.
# Non-interactive shells (`bash -c`, the healthcheck) do not read this file.

# Keep newly created files private (0600/0700) in interactive Console shells.
umask 077

# Where Docker is (guardian or raw socket), as everywhere in the container.
# shellcheck source=docker-env
. /usr/local/bin/docker-env

if [ -z "${TMUX:-}" ] && [ -t 0 ] && tmux has-session -t "=${TMUX_SESSION:-main}" 2>/dev/null; then
  # If the CLI is currently waiting on an OAuth sign-in screen, display a
  # clean, guided 3-step onboarding card in this plain terminal BEFORE tmux
  # takes over mouse input so the URL can be clicked/copied cleanly and the
  # authorization code can be pasted directly without fighting tmux.
  _login_url=$(gemini-login --pending-url 2>/dev/null || true)
  if [ -n "$_login_url" ]; then
    _cols=$(tput cols 2>/dev/null || echo 80)
    _lines=$(tput lines 2>/dev/null || echo 24)
    echo "========================================================================"
    echo "  Welcome to Gemini Unraid Manager — One-Time Sign-In (${AGENT_CLI:-agy})"
    echo "========================================================================"
    echo
    echo "  Step 1: Open this single-line URL in any browser:"
    echo
    echo "  $_login_url"
    if command -v qrencode >/dev/null 2>&1 && [ "${_cols:-0}" -ge 80 ] && [ "${_lines:-0}" -ge 44 ]; then
      echo
      echo "  (Or scan with your phone camera:)"
      qrencode -t UTF8 -m 1 "$_login_url" 2>/dev/null || true
    fi
    echo
    echo "  Step 2: Sign in with your Google account and copy the authorization code."
    echo "  Step 3: Paste the code right here and press Enter"
    echo "          (or just press Enter to attach directly to ${AGENT_CLI:-agy})."
    echo
    echo "========================================================================"
    printf 'Authorization code (or Enter to attach): '
    IFS= read -r _auth_code || _auth_code=""
    _auth_code=$(printf '%s' "$_auth_code" | tr -d '\r\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    if [ -n "$_auth_code" ]; then
      tmux send-keys -t "=${TMUX_SESSION:-main}:" -l -- "$_auth_code"
      tmux send-keys -t "=${TMUX_SESSION:-main}:" Enter
      # Wake the Remote Control daemon immediately instead of waiting for its retry timer.
      pkill -USR1 -f agy-remote-daemon 2>/dev/null || true
      echo "Code sent to ${AGENT_CLI:-agy} — attaching to session..."
      sleep 0.5
    fi
    unset _cols _lines _auth_code
  fi
  unset _login_url

  tmux attach -t "=${TMUX_SESSION:-main}"
  echo
  if tmux has-session -t "=${TMUX_SESSION:-main}" 2>/dev/null; then
    echo "Detached from the ${AGENT_CLI:-agy} session (it keeps running)."
    echo "  re-attach : tmux attach -t ${TMUX_SESSION:-main}"
    echo "  health    : doctor"
    echo "  settings  : gemini-config"
    echo "  login URL : gemini-login --url"
    echo "  re-login  : gemini-login"
    echo "  remote UI : https://antigravity.google.com  (run 'gemini-config remote-qr' for phone QR)"
    echo "  leave     : exit"
    gemini-login --warn 2>/dev/null
  else
    echo "The ${AGENT_CLI:-agy} session has ended (container stopping, or the agent exited and is restarting)."
  fi
fi
