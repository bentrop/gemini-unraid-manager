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
      -o -name '.gum-agent-mode' -o -path "$h/.gemini/policies/*" \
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

probe_sandbox_status() {
  local st="${AGY_SANDBOX_PROBE_OVERRIDE:-}" status_file="${AGY_SANDBOX_STATUS_FILE:-/run/agy-sandbox-status}" nousr_file="${AGY_NO_USERNS_FILE:-/run/agy-no-userns}"
  if [ -z "$st" ]; then
    if ! unshare -U true 2>/dev/null; then
      st="no-userns"
    elif unshare -U -r -m -p -f --mount-proc true 2>/dev/null; then
      st="ok"
    else
      st="no-procfs"
    fi
  fi
  printf '%s\n' "$st" > "${status_file}.tmp.$$" \
    && chmod 644 "${status_file}.tmp.$$" 2>/dev/null || true
  mv -f "${status_file}.tmp.$$" "$status_file" 2>/dev/null || true
  if [ "$st" = "ok" ]; then
    rm -f "$nousr_file"
  else
    touch "$nousr_file"
    chmod 644 "$nousr_file" 2>/dev/null || true
  fi
  SANDBOX_STATUS="$st"
}

sync_agy_settings_and_mode() {
  local h="$1" share="$2" sandbox_st="$3"
  local agy_def="$share/agy/settings.json"
  local agy_dir="$h/.gemini/antigravity-cli"
  local agy_cfg="$agy_dir/settings.json"
  local agy_stamp_file="$agy_dir/.gemini-unraid-manager-settings-version"
  local mode_pref_file="${AGY_AGENT_MODE_FILE:-$h/.gemini/.gum-agent-mode}"
  local agy_target_ver=9
  local agy_stamp=0 missing=""

  mkdir -p "$h/.gemini" "$agy_dir"
  agy_stamp=$(cat "$agy_stamp_file" 2>/dev/null || true)
  case "$agy_stamp" in ''|*[!0-9]*) agy_stamp=0 ;; esac

  local fresh_install=false
  if [ ! -f "$agy_cfg" ]; then
    fresh_install=true
    atomic_copy "$agy_def" "$agy_cfg" 600
    atomic_write_line "$agy_target_ver" "$agy_stamp_file"
  elif [ "$agy_stamp" -lt "$agy_target_ver" ]; then
    if gemini-settings-merge --agy-settings "$agy_def" "$agy_cfg" > "$agy_cfg.merged" 2>/dev/null \
       && [ -s "$agy_cfg.merged" ] && jq -e 'type == "object"' "$agy_cfg.merged" >/dev/null 2>&1; then
      rotate_backup "$agy_cfg"
      chmod 600 "$agy_cfg.merged" 2>/dev/null || true
      mv -f "$agy_cfg.merged" "$agy_cfg"
      atomic_write_line "$agy_target_ver" "$agy_stamp_file"
      echo "antigravity-cli/settings.json: merged in shipped defaults (deny list, schema) underneath your settings (backup: settings.json.bak)."
      if [ "${AGY_ADD_SHIPPED_ALLOW:-false}" != "true" ]; then
        missing=$(gemini-settings-merge --agy-missing-allow "$agy_def" "$agy_cfg" 2>/dev/null | tr '\n' ' ')
        if [ -n "$missing" ]; then
          echo "antigravity-cli/settings.json: your allow list was left as is (run 'gemini-config add-allow' or set AGY_ADD_SHIPPED_ALLOW=true to add shipped entries); missing: $missing"
        fi
      fi
    else
      rm -f "$agy_cfg.merged"
      echo "Warning: antigravity-cli/settings.json could not be updated (invalid JSON or disk full); your file was left untouched."
    fi
  fi

  # Optional one-shot opt-in: union any missing shipped read-only allow rules.
  if [ "${AGY_ADD_SHIPPED_ALLOW:-false}" = "true" ] && [ -f "$agy_cfg" ]; then
    missing=$(gemini-settings-merge --agy-missing-allow "$agy_def" "$agy_cfg" 2>/dev/null | tr '\n' ' ')
    if [ -n "$missing" ]; then
      if gemini-settings-merge --agy-add-allow "$agy_def" "$agy_cfg" > "$agy_cfg.merged" 2>/dev/null \
         && [ -s "$agy_cfg.merged" ] && jq -e 'type == "object"' "$agy_cfg.merged" >/dev/null 2>&1; then
        rotate_backup "$agy_cfg"
        chmod 600 "$agy_cfg.merged" 2>/dev/null || true
        mv -f "$agy_cfg.merged" "$agy_cfg"
        echo "antigravity-cli/settings.json: added shipped read-only allow entries (AGY_ADD_SHIPPED_ALLOW=true): $missing"
      else
        rm -f "$agy_cfg.merged"
      fi
    fi
  fi

  # Reconcile agentMode using the durable preference file (.gum-agent-mode) so
  # agy's sparse-persistence cleanup (dropping keys equal to built-in defaults)
  # never silently resets a user's choice across container recreates.
  if [ -f "$agy_cfg" ] && jq -e 'type == "object"' "$agy_cfg" >/dev/null 2>&1; then
    local pref="" has_am="false" cur_am="" desired_json="" note=""
    if [ -r "$mode_pref_file" ]; then
      pref=$(head -1 "$mode_pref_file" 2>/dev/null | tr -d '[:space:]' || true)
    fi
    if jq -e 'has("agentMode")' "$agy_cfg" >/dev/null 2>&1; then
      has_am="true"
    fi
    cur_am=$(jq -r '.agentMode // ""' "$agy_cfg" 2>/dev/null || true)

    case "$pref" in
      auto|default|accept-edits|plan) ;;
      *) pref="" ;;
    esac

    if [ -z "$pref" ]; then
      if [ "$has_am" = "true" ] && { [ "$cur_am" = "accept-edits" ] || [ "$cur_am" = "plan" ]; }; then
        desired_json="$cur_am"
        atomic_write_line "$cur_am" "$mode_pref_file" || true
      elif [ "$sandbox_st" = "ok" ]; then
        desired_json="auto"
        atomic_write_line "auto" "$mode_pref_file" || true
        if [ "$fresh_install" = true ]; then
          note="antigravity-cli/settings.json: terminal sandbox works — enabled agentMode 'auto' out of the box."
        else
          note="antigravity-cli/settings.json: terminal sandbox works — upgraded agentMode to 'auto' (change anytime with 'gemini-config agent-mode')."
        fi
      else
        desired_json=""
        if [ "$has_am" != "true" ] || [ "$cur_am" != "" ]; then
          note="antigravity-cli/settings.json: set agentMode to \"\" (default mode, unsandboxed) because terminal sandbox is unavailable ($sandbox_st)."
        fi
      fi
    else
      case "$pref" in
        default)      desired_json="" ;;
        accept-edits) desired_json="accept-edits" ;;
        plan)         desired_json="plan" ;;
        auto)
          if [ "$sandbox_st" = "ok" ]; then
            desired_json="auto"
          else
            desired_json=""
            echo "antigravity-cli/settings.json: saved agentMode is 'auto', but terminal sandbox is unavailable ($sandbox_st); using \"\" (default mode) so commands can run."
          fi ;;
      esac
    fi

    if [ "$has_am" != "true" ] || [ "$cur_am" != "$desired_json" ]; then
      if jq --arg m "$desired_json" '.agentMode = $m' "$agy_cfg" > "$agy_cfg.mode.$$" 2>/dev/null \
         && [ -s "$agy_cfg.mode.$$" ] && jq -e 'type == "object"' "$agy_cfg.mode.$$" >/dev/null 2>&1; then
        chmod 600 "$agy_cfg.mode.$$" 2>/dev/null || true
        mv -f "$agy_cfg.mode.$$" "$agy_cfg"
        if [ -n "$note" ]; then echo "$note"; fi
      else
        rm -f "$agy_cfg.mode.$$" 2>/dev/null || true
      fi
    elif [ -n "$note" ]; then
      echo "$note"
    fi
  fi
  return 0
}

if [ "${ENTRYPOINT_REPAIR_ONLY:-0}" = "1" ]; then
  repair_permissions "$HOME_DIR"
  exit 0
fi

if [ "${ENTRYPOINT_SETTINGS_ONLY:-0}" = "1" ]; then
  probe_sandbox_status
  sync_agy_settings_and_mode "$HOME_DIR" "${GEMINI_MD_SHARE:-/usr/local/share/gemini-unraid-manager}" "$SANDBOX_STATUS"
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

probe_sandbox_status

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
AGY_SETTINGS=/root/.gemini/antigravity-cli/settings.json
sync_agy_settings_and_mode /root "$SHARE" "$SANDBOX_STATUS"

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
if [ "$AGENT_CLI" = "agy" ]; then
  eff_mode=$(jq -r 'if has("agentMode") then (if .agentMode == "" then "default" else .agentMode end) else "auto" end' "$AGY_SETTINGS" 2>/dev/null || echo "default")
  case "$SANDBOX_STATUS" in
    ok)        sb_label="ok (userns + procfs)" ;;
    no-userns) sb_label="blocked (userns blocked)" ;;
    no-procfs) sb_label="blocked (/proc mount refused)" ;;
    *)         sb_label="$SANDBOX_STATUS" ;;
  esac
  echo "  Mode    : $eff_mode  |  Sandbox: $sb_label"
fi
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
