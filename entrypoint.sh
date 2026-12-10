#!/bin/bash
set -euo pipefail
umask 077

HOME_DIR="${ENTRYPOINT_HOME:-/root}"

# Keep a bounded ring of up to 3 private backups (.bak, .bak.1, .bak.2) so
# settings and hooks backups survive multiple updates without piling up or
# inheriting loose permissions.
rotate_backup() {
  local f="$1"
  [ -f "$f" ] || return 0
  [ -f "$f.bak.1" ] && mv -f "$f.bak.1" "$f.bak.2" 2>/dev/null || true
  [ -f "$f.bak" ]   && mv -f "$f.bak"   "$f.bak.1" 2>/dev/null || true
  if cp -f "$f" "$f.bak.tmp.$$" 2>/dev/null && [ -s "$f.bak.tmp.$$" ]; then
    chmod 600 "$f.bak.tmp.$$" 2>/dev/null || true
    mv -f "$f.bak.tmp.$$" "$f.bak" 2>/dev/null || rm -f "$f.bak.tmp.$$"
  else
    rm -f "$f.bak.tmp.$$" 2>/dev/null || true
  fi
}

atomic_copy() {
  local src="$1" dst="$2" mode="${3:-600}" tmp="${2}.tmp.$$"
  if cp "$src" "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
    chmod "$mode" "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$dst"
    return 0
  fi
  rm -f "$tmp" 2>/dev/null || true
  return 1
}

atomic_write_line() {
  local text="$1" dst="$2" tmp="${2}.tmp.$$"
  if printf '%s\n' "$text" > "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
    chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$dst"
    return 0
  fi
  rm -f "$tmp" 2>/dev/null || true
  return 1
}

# Tighten sensitive config, policy, hook, and credential files/dirs on every
# start so existing installs (which may have 0666 files from earlier builds or
# `docker exec` under umask 0000) are repaired automatically.
repair_permissions() {
  local h="$1" repaired=0 d f
  for d in "$h/.gemini" "$h/.gemini/antigravity-cli" "$h/.gemini/config" "$h/.gemini/policies" "$h/.ssh" "$h/.config/gh" "$h/.docker"; do
    if [ -d "$d" ] && [ ! -L "$d" ]; then
      if [ -n "$(find "$d" -maxdepth 0 -perm /077 2>/dev/null)" ]; then
        chmod 700 "$d" 2>/dev/null && repaired=$((repaired + 1)) || true
      fi
    fi
  done

  if [ -d "$h/.gemini" ]; then
    while IFS= read -r -d '' f; do
      chmod 600 "$f" 2>/dev/null && repaired=$((repaired + 1)) || true
    done < <(find "$h/.gemini" -maxdepth 3 -type f -perm /077 \( \
      -name 'settings.json*' -o -name 'hooks.json*' -o -name 'oauth*' \
      -o -name '*auth*' -o -name '*cred*' -o -name '*token*' \
      -o -path "$h/.gemini/policies/*" \
    \) -print0 2>/dev/null)
  fi

  if [ -d "$h/.ssh" ]; then
    while IFS= read -r -d '' f; do
      case "$f" in
        *.pub)
          if [ -n "$(find "$f" -maxdepth 0 -perm /022 2>/dev/null)" ]; then
            chmod 644 "$f" 2>/dev/null && repaired=$((repaired + 1)) || true
          fi ;;
        *)
          if [ -n "$(find "$f" -maxdepth 0 -perm /077 2>/dev/null)" ]; then
            chmod 600 "$f" 2>/dev/null && repaired=$((repaired + 1)) || true
          fi ;;
      esac
    done < <(find "$h/.ssh" -maxdepth 2 -type f -print0 2>/dev/null)
  fi

  for f in "$h/.git-credentials" "$h/.gitconfig" "$h/.netrc" "$h/.docker/config.json"; do
    if [ -f "$f" ] && [ ! -L "$f" ] && [ -n "$(find "$f" -maxdepth 0 -perm /077 2>/dev/null)" ]; then
      chmod 600 "$f" 2>/dev/null && repaired=$((repaired + 1)) || true
    fi
  done
  if [ -d "$h/.config/gh" ]; then
    while IFS= read -r -d '' f; do
      chmod 600 "$f" 2>/dev/null && repaired=$((repaired + 1)) || true
    done < <(find "$h/.config/gh" -maxdepth 2 -type f -perm /077 -print0 2>/dev/null)
  fi

  if [ "$repaired" -gt 0 ]; then
    echo "Permissions: tightened $repaired sensitive file(s)/dir(s) under $h to 0600/0700."
  fi
}

if [ "${ENTRYPOINT_REPAIR_ONLY:-0}" = "1" ]; then
  repair_permissions "$HOME_DIR"
  exit 0
fi

SESSION="${TMUX_SESSION:-main}"
CONTINUE="${CONTINUE:-true}"
REMOTE_CONTROL="${REMOTE_CONTROL:-true}"
REMOTE_CONTROL_NAME="${REMOTE_CONTROL_NAME:-$(hostname)}"
REMOTE_CONTROL_MODE="${REMOTE_CONTROL_MODE:-daemon}"
export AGENT_CLI="${AGENT_CLI:-agy}"
export HOST_HELPER_IMAGE="${HOST_HELPER_IMAGE:-alpine:3.21}"
rm -f /tmp/login-url.txt /run/agy-remote-daemon.ready 2>/dev/null || true

# Detect whether unprivileged Linux user namespaces are blocked (default Docker
# seccomp profile). When blocked, gemini-guard sets BypassSandbox: true on agy
# run_command calls so commands do not fail with "operation not permitted".
if unshare -U true 2>/dev/null; then
  rm -f /run/agy-no-userns
else
  touch /run/agy-no-userns
fi

case "$AGENT_CLI" in
  gemini|agy) ;;
  *)
    echo "Error: AGENT_CLI must be 'gemini' or 'agy' (got '$AGENT_CLI')." >&2
    exit 1
    ;;
esac

# ── Seed dotfiles into the persisted home on first run ───────────────────────
SHARE=/usr/local/share/gemini-unraid-manager
if [ ! -f /root/.tmux.conf ]; then
  atomic_copy "$SHARE/tmux.conf" /root/.tmux.conf 600 || cp "$SHARE/tmux.conf" /root/.tmux.conf
elif grep -qx 'set -g status off' /root/.tmux.conf \
     && grep -qx '# Terminal passthrough and extended key support' /root/.tmux.conf \
     && [ "$(wc -l < /root/.tmux.conf)" -le 13 ]; then
  # Upgrade unmodified legacy stock tmux.conf to include the subtle hint bar.
  atomic_copy "$SHARE/tmux.conf" /root/.tmux.conf 600 || cp "$SHARE/tmux.conf" /root/.tmux.conf
fi

# Seed configs for BOTH CLIs so switching AGENT_CLI (or running the other CLI
# manually from a detached shell) always has the guard hook and defaults active.
mkdir -p /root/.gemini /root/.gemini/policies /root/.gemini/antigravity-cli /root/.gemini/config /root/.gemini/config/skills

# 0. Shipped Unraid Agent Skills (symlinked per skill so user skills are untouched)
if [ -d "$SHARE/skills" ]; then
  for skill_dir in "$SHARE/skills"/*; do
    [ -d "$skill_dir" ] || continue
    skill_name=$(basename "$skill_dir")
    dest_skill="/root/.gemini/config/skills/$skill_name"
    if [ -L "$dest_skill" ] || [ ! -e "$dest_skill" ]; then
      ln -sfn "$skill_dir" "$dest_skill"
    fi
  done
fi

# 1. Gemini CLI settings (~/.gemini/settings.json)
SETTINGS_DEFAULT="$SHARE/settings.json"
SETTINGS=/root/.gemini/settings.json
SETTINGS_STAMP=/root/.gemini/.gemini-unraid-manager-settings-version
SETTINGS_VERSION=3   # bump whenever settings.json gains keys existing installs should receive
stamp=$(cat "$SETTINGS_STAMP" 2>/dev/null || true)
case "$stamp" in ''|*[!0-9]*) stamp=0 ;; esac
if [ ! -f "$SETTINGS" ]; then
  atomic_copy "$SETTINGS_DEFAULT" "$SETTINGS" 600
  atomic_write_line "$SETTINGS_VERSION" "$SETTINGS_STAMP"
elif [ "$stamp" -lt "$SETTINGS_VERSION" ]; then
  if gemini-settings-merge "$SETTINGS_DEFAULT" "$SETTINGS" > "$SETTINGS.merged" 2>/dev/null \
     && [ -s "$SETTINGS.merged" ] && jq -e 'type == "object"' "$SETTINGS.merged" >/dev/null 2>&1; then
    rotate_backup "$SETTINGS"
    chmod 600 "$SETTINGS.merged" 2>/dev/null || true
    mv -f "$SETTINGS.merged" "$SETTINGS"
    atomic_write_line "$SETTINGS_VERSION" "$SETTINGS_STAMP"
    echo "settings.json: merged in the shipped defaults (guard & audit hooks, approval mode) underneath your settings (backup: settings.json.bak)."
  else
    rm -f "$SETTINGS.merged"
    echo "Warning: settings.json could not be updated (invalid JSON or disk full); your file was left untouched."
  fi
fi

# 2. Gemini CLI Policy Engine rules:
#    - unraid-manager-security.toml is refreshed on every start so new deny,
#      web_fetch, and compound-command rules always reach existing installs.
#    - unraid-manager-allow.toml is seeded once so user allowlist edits persist.
POLICY_SEC_DEFAULT="$SHARE/policies/unraid-manager-security.toml"
POLICY_SEC_DEST=/root/.gemini/policies/unraid-manager-security.toml
if [ -f "$POLICY_SEC_DEFAULT" ]; then
  atomic_copy "$POLICY_SEC_DEFAULT" "$POLICY_SEC_DEST" 600
fi
POLICY_ALLOW_DEFAULT="$SHARE/policies/unraid-manager-allow.toml"
POLICY_ALLOW_DEST=/root/.gemini/policies/unraid-manager-allow.toml
if [ ! -f "$POLICY_ALLOW_DEST" ] && [ -f "$POLICY_ALLOW_DEFAULT" ]; then
  atomic_copy "$POLICY_ALLOW_DEFAULT" "$POLICY_ALLOW_DEST" 600
fi
# Clean up legacy single-file policy from earlier builds to avoid duplicate rules.
rm -f /root/.gemini/policies/unraid-manager.toml

# 3. Antigravity CLI settings (~/.gemini/antigravity-cli/settings.json)
AGY_SETTINGS_DEFAULT="$SHARE/agy/settings.json"
AGY_SETTINGS=/root/.gemini/antigravity-cli/settings.json
AGY_STAMP=/root/.gemini/antigravity-cli/.gemini-unraid-manager-settings-version
AGY_SETTINGS_VERSION=7
agy_stamp=$(cat "$AGY_STAMP" 2>/dev/null || true)
case "$agy_stamp" in ''|*[!0-9]*) agy_stamp=0 ;; esac
if [ ! -f "$AGY_SETTINGS" ]; then
  atomic_copy "$AGY_SETTINGS_DEFAULT" "$AGY_SETTINGS" 600
  atomic_write_line "$AGY_SETTINGS_VERSION" "$AGY_STAMP"
elif [ "$agy_stamp" -lt "$AGY_SETTINGS_VERSION" ]; then
  if gemini-settings-merge --agy-settings "$AGY_SETTINGS_DEFAULT" "$AGY_SETTINGS" > "$AGY_SETTINGS.merged" 2>/dev/null \
     && [ -s "$AGY_SETTINGS.merged" ] && jq -e 'type == "object"' "$AGY_SETTINGS.merged" >/dev/null 2>&1; then
    agent_mode_migrated=false
    # One-time migration (v5): agy >= 1.5.7 defaults absent agentMode to "auto"
    # (which enables the Linux user-namespace terminal sandbox and fails inside
    # default Docker seccomp). Set explicit "" (default mode) when absent.
    if [ "$agy_stamp" -lt 5 ] && ! jq -e 'has("agentMode")' "$AGY_SETTINGS.merged" >/dev/null 2>&1; then
      if gemini-settings-merge --agy-ensure-agent-mode "$AGY_SETTINGS.merged" > "$AGY_SETTINGS.merged2" 2>/dev/null \
         && [ -s "$AGY_SETTINGS.merged2" ] && jq -e 'type == "object"' "$AGY_SETTINGS.merged2" >/dev/null 2>&1; then
        mv -f "$AGY_SETTINGS.merged2" "$AGY_SETTINGS.merged"
        agent_mode_migrated=true
      else
        rm -f "$AGY_SETTINGS.merged2"
      fi
    fi
    rotate_backup "$AGY_SETTINGS"
    chmod 600 "$AGY_SETTINGS.merged" 2>/dev/null || true
    mv -f "$AGY_SETTINGS.merged" "$AGY_SETTINGS"
    atomic_write_line "$AGY_SETTINGS_VERSION" "$AGY_STAMP"
    echo "antigravity-cli/settings.json: merged in shipped defaults (deny list, schema) underneath your settings (backup: settings.json.bak)."
    if [ "$agent_mode_migrated" = true ]; then
      echo "antigravity-cli/settings.json: migrated agentMode to \"\" (default mode) so commands run unsandboxed inside Docker."
    fi
    if [ "${AGY_ADD_SHIPPED_ALLOW:-false}" != "true" ]; then
      missing=$(gemini-settings-merge --agy-missing-allow "$AGY_SETTINGS_DEFAULT" "$AGY_SETTINGS" 2>/dev/null | tr '\n' ' ')
      [ -z "$missing" ] || echo "antigravity-cli/settings.json: your allow list was left as is (run 'gemini-config add-allow' or set AGY_ADD_SHIPPED_ALLOW=true to add shipped entries); missing: $missing"
    fi
  else
    rm -f "$AGY_SETTINGS.merged"
    echo "Warning: antigravity-cli/settings.json could not be updated (invalid JSON or disk full); your file was left untouched."
  fi
fi
# Optional one-shot opt-in: union any missing shipped read-only allow rules.
if [ "${AGY_ADD_SHIPPED_ALLOW:-false}" = "true" ] && [ -f "$AGY_SETTINGS" ]; then
  missing=$(gemini-settings-merge --agy-missing-allow "$AGY_SETTINGS_DEFAULT" "$AGY_SETTINGS" 2>/dev/null | tr '\n' ' ')
  if [ -n "$missing" ]; then
    if gemini-settings-merge --agy-add-allow "$AGY_SETTINGS_DEFAULT" "$AGY_SETTINGS" > "$AGY_SETTINGS.merged" 2>/dev/null \
       && [ -s "$AGY_SETTINGS.merged" ] && jq -e 'type == "object"' "$AGY_SETTINGS.merged" >/dev/null 2>&1; then
      rotate_backup "$AGY_SETTINGS"
      chmod 600 "$AGY_SETTINGS.merged" 2>/dev/null || true
      mv -f "$AGY_SETTINGS.merged" "$AGY_SETTINGS"
      echo "antigravity-cli/settings.json: added shipped read-only allow entries (AGY_ADD_SHIPPED_ALLOW=true): $missing"
    else
      rm -f "$AGY_SETTINGS.merged"
    fi
  fi
fi

# 4. Antigravity CLI hooks (~/.gemini/config/hooks.json)
AGY_HOOKS_DEFAULT="$SHARE/agy/hooks.json"
AGY_HOOKS=/root/.gemini/config/hooks.json
if [ ! -f "$AGY_HOOKS" ]; then
  atomic_copy "$AGY_HOOKS_DEFAULT" "$AGY_HOOKS" 600
else
  if gemini-settings-merge --agy-hooks "$AGY_HOOKS_DEFAULT" "$AGY_HOOKS" > "$AGY_HOOKS.merged" 2>/dev/null \
     && [ -s "$AGY_HOOKS.merged" ] && jq -e 'type == "object"' "$AGY_HOOKS.merged" >/dev/null 2>&1; then
    if ! cmp -s "$AGY_HOOKS" "$AGY_HOOKS.merged"; then
      rotate_backup "$AGY_HOOKS"
      chmod 600 "$AGY_HOOKS.merged" 2>/dev/null || true
      mv -f "$AGY_HOOKS.merged" "$AGY_HOOKS"
      echo "config/hooks.json: updated gemini-guard / gemini-audit hooks (backup: hooks.json.bak)."
    else
      rm -f "$AGY_HOOKS.merged"
    fi
  else
    rm -f "$AGY_HOOKS.merged"
    echo "Warning: config/hooks.json could not be updated (invalid JSON or disk full); your file was left untouched."
  fi
fi

# 5. Repair permissions on existing installs (0600 files, 0700 dirs, 0644 *.pub)
repair_permissions /root

# ── Docker access ────────────────────────────────────────────────────────────
# New installs mount the guardian's directory, not the raw socket. Mounting it
# is enough: DOCKER_HOST follows from it (an existing install switches by
# swapping the socket path for the guardian path). The guardian may start after
# this container, so wait for its socket a while.
GUARDIAN_DIR="${GUARDIAN_DIR:-/run/guardian}"
HOST_WAS="${DOCKER_HOST:-}"
# shellcheck source=docker-env
. /usr/local/bin/docker-env
DOCKER_MODE=$(docker-mode)
case "${DOCKER_HOST:-}" in
  unix://*)
    if [ "$DOCKER_MODE" = none ]; then
      echo "Waiting up to 60 s for the guardian's Docker socket ${DOCKER_HOST#unix://} ..."
      for _ in $(seq 60); do
        sleep 1
        DOCKER_MODE=$(docker-mode)
        [ "$DOCKER_MODE" = none ] || break
      done
    fi ;;
esac
case "$DOCKER_MODE" in
  proxy) echo "Docker: through the guardian's filter (${DOCKER_HOST#unix://}). host commands are unavailable." ;;
  full)
    echo "Docker: raw socket mounted. This container is root-equivalent on the host."
    if [ ! -d "$GUARDIAN_DIR" ]; then
      echo "Tip: a safer mode keeps the socket in a separate guardian container (list, logs, start/stop and a host overview, not root):"
      echo "     https://github.com/bentrop/gemini-unraid-manager#switching-to-the-guardian"
    fi
    # docker-env has switched a DOCKER_HOST on the guardian to the raw socket.
    if [ -n "$HOST_WAS" ] && [ "$HOST_WAS" != "$DOCKER_HOST" ]; then
      echo "Warning: DOCKER_HOST was set ($HOST_WAS), but with the raw socket mounted the guardian is no boundary; using the raw socket. Remove the variable from the template."
    fi
    ;;
  *) echo "Warning: no Docker access yet. Install and start 'gemini-unraid-manager-guardian' first (above this container in the Docker tab) — this container will connect automatically once it is up, or mount /var/run/docker.sock for raw-socket mode." ;;
esac

# ── Audit log switch (template: Audit Log, default true) ─────────────────────
audit_notice() {
  jq -cn --arg t "$1" '{hook_event_name: "ConfigChange", source: "container", file_path: $t}' \
    | gemini-audit --notice >/dev/null 2>&1 || true
}
AUDIT_LABEL="on (Docker logs)"
case "${AUDIT_LOG:-true}" in
  false|False|FALSE|no|off|0)
    audit_notice "audit log switched off (AUDIT_LOG=false in container settings); tool calls are not logged until set to true"
    AUDIT_LABEL="off (AUDIT_LOG=false)" ;;
  *)
    audit_notice "audit log on (container start)"
    if [ -S "$GUARDIAN_DIR/audit.sock" ]; then
      AUDIT_LABEL="on (Docker logs + guardian/Unraid syslog)"
    fi ;;
esac

# ── Fast-path GEMINI.md seed (non-blocking boot) ─────────────────────────────
# Ensure GEMINI.md and its global Antigravity symlink exist immediately (<50 ms)
# so tmux, agy, and Remote Control launch in ~1 second without waiting for disk
# spin-up, SMART probes, or helper-image pulls. The full environment scan then
# runs in the background and atomically refreshes GEMINI.md + ENVIRONMENT.md.
if [ ! -s /workspace/GEMINI.md ]; then
  /usr/local/bin/generate-gemini-md.sh --quick >/dev/null 2>&1 || true
else
  if [ -L /root/.gemini/config/GEMINI.md ] || [ ! -e /root/.gemini/config/GEMINI.md ]; then
    ln -sfn /workspace/GEMINI.md /root/.gemini/config/GEMINI.md
  fi
fi

# ── Build CLI-specific launch arguments ──────────────────────────────────────
case "$REMOTE_CONTROL_MODE" in
  daemon|interactive) ;;
  attach) REMOTE_CONTROL_MODE=interactive ;;
  *)
    echo "Warning: REMOTE_CONTROL_MODE='$REMOTE_CONTROL_MODE' is unknown (expected 'daemon', 'interactive', or 'attach'); falling back to 'daemon'." >&2
    REMOTE_CONTROL_MODE=daemon
    ;;
esac

ARGS=()
RC_ACTIVE=false
RC_DAEMON_PID=""
BG_SCAN_PID=""
if [ "$AGENT_CLI" = "agy" ]; then
  [ "$CONTINUE" = "true" ] && ARGS+=(--continue)
  case "$REMOTE_CONTROL" in
    true|1|yes|on)
      if [ -n "$REMOTE_CONTROL_NAME" ] && [ "$REMOTE_CONTROL_NAME" != "off" ]; then
        RC_ACTIVE=true
        if [ "$REMOTE_CONTROL_MODE" = "interactive" ]; then
          ARGS+=(--remote-control)
        fi
      fi
      ;;
  esac
  [ -n "${GEMINI_MODEL:-}" ] && ARGS+=(--model "$GEMINI_MODEL")
else
  ARGS=(--approval-mode default)
  [ "$CONTINUE" = "true" ] && ARGS+=(--resume)
  [ -n "${GEMINI_MODEL:-}" ] && ARGS+=(--model "$GEMINI_MODEL")
fi

# ── Start tmux with the selected CLI inside ──────────────────────────────────
# "=" makes tmux match the session name exactly instead of by prefix. For
# pane targets (send-keys) the session must end with ":" or tmux reads the
# whole string as a pane name.
if ! tmux has-session -t "=$SESSION" 2>/dev/null; then
  tmux new-session -d -s "$SESSION" -c /workspace
  # Small delay so tmux is fully ready before sending keys
  sleep 0.3
  # gemini-session restarts the CLI if it exits; %q keeps names with spaces intact.
  tmux send-keys -t "=$SESSION:" "clear; $(printf '%q ' gemini-session "${ARGS[@]}")" C-m
fi

# Start the persistent named Remote Control daemon when in daemon mode (default).
if [ "$RC_ACTIVE" = true ] && [ "$REMOTE_CONTROL_MODE" != "interactive" ]; then
  /usr/local/bin/agy-remote-daemon "$REMOTE_CONTROL_NAME" &
  RC_DAEMON_PID=$!
fi

# ── Background host scan, helper image pre-pull, and late-guardian watcher ──
(
  if [ "$DOCKER_MODE" = full ]; then
    if ! docker image inspect "$HOST_HELPER_IMAGE" >/dev/null 2>&1; then
      timeout 60 docker pull -q "$HOST_HELPER_IMAGE" >/dev/null 2>&1 \
        || echo "Warning: could not pull $HOST_HELPER_IMAGE within 60 s — the first host command will pull it instead."
    fi
  fi
  if [ "$DOCKER_MODE" = full ] || [ "$DOCKER_MODE" = proxy ]; then
    /usr/local/bin/generate-gemini-md.sh || echo "Warning: background GEMINI.md refresh failed."
  else
    /usr/local/bin/generate-gemini-md.sh --quick >/dev/null 2>&1 || true
    case "${DOCKER_HOST:-}" in
      unix://*)
        while [ "$(docker-mode)" = none ]; do sleep 5; done
        if /usr/local/bin/generate-gemini-md.sh >/dev/null; then
          echo "Docker: the guardian is reachable now; GEMINI.md refreshed."
        else
          echo "Docker: the guardian is reachable now, but GEMINI.md could not be refreshed."
        fi ;;
    esac
  fi
) &
BG_SCAN_PID=$!

# ── Crisp startup summary in Docker Logs ─────────────────────────────────────
BOOT_MODE_LABEL=$(boot-mode 2>/dev/null || echo unknown)
case "$DOCKER_MODE" in
  proxy) DOCKER_LABEL="Guardian proxy (${DOCKER_HOST#unix://})" ;;
  full)  DOCKER_LABEL="Raw Docker socket (full host root)" ;;
  *)     DOCKER_LABEL="No Docker access" ;;
esac
echo "------------------------------------------------------------------------"
echo "Gemini Unraid Manager is running (CLI: $AGENT_CLI)."
if [ "$RC_ACTIVE" = true ] && [ "$REMOTE_CONTROL_MODE" = "interactive" ]; then
  echo "  Remote  : https://antigravity.google.com  (interactive: '$(hostname)-...')"
elif [ "$RC_ACTIVE" = true ]; then
  echo "  Remote  : https://antigravity.google.com  (instance: '$REMOTE_CONTROL_NAME')"
elif [ "$AGENT_CLI" = "agy" ]; then
  echo "  Remote  : disabled (set REMOTE_CONTROL=true to enable)"
else
  echo "  Remote  : requires AGENT_CLI=agy"
fi
echo "  Console : Unraid Docker tab -> Console  (or: docker exec -it $(hostname) bash)"
echo "  Access  : $DOCKER_LABEL  |  Boot flash: $BOOT_MODE_LABEL"
echo "  Audit   : $AUDIT_LABEL"
LOGIN_SUMMARY=$(gemini-login --status 2>/dev/null || true)
[ -n "$LOGIN_SUMMARY" ] && printf '%s\n' "$LOGIN_SUMMARY" | sed 's/^/  /'
case "$LOGIN_SUMMARY" in
  *"complete Google sign-in"*|*"not logged in"*|*"EXPIRED"*|*"revoked"*)
    echo "  Next    : 1) Docker tab -> Console -> open the sign-in URL -> paste the code"
    echo "            2) Open WebUI (https://antigravity.google.com) or stay in Console" ;;
  *)
    echo "  Ready   : Open WebUI (https://antigravity.google.com) or Docker tab -> Console" ;;
esac
echo "  Tools   : detach with Ctrl-b d, then run 'doctor' or 'gemini-config'"
echo "------------------------------------------------------------------------"

# Keep the container alive without burning CPU. On stop, end the Remote Control
# daemon, background scan, and tmux server first so shutdown is fast and clean.
TAIL_PID=""
shutdown() {
  audit_notice "container stopping"
  if [ -n "$BG_SCAN_PID" ]; then kill -TERM "$BG_SCAN_PID" 2>/dev/null || true; fi
  if [ -n "$RC_DAEMON_PID" ]; then
    kill -TERM "$RC_DAEMON_PID" 2>/dev/null || true
    wait "$RC_DAEMON_PID" 2>/dev/null || true
  fi
  tmux kill-server 2>/dev/null || true
  if [ -n "$TAIL_PID" ]; then kill -TERM "$TAIL_PID" 2>/dev/null || true; fi
  exit 0
}
trap shutdown TERM INT
tail -f /dev/null &
TAIL_PID=$!
wait "$TAIL_PID"
