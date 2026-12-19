# Using It

Sessions, Remote Control, sign-in, helper commands, configuration, and local builds. For installation, see [getting-started.md](getting-started.md); for security architecture and guard self-tests, see [security.md](security.md). Back to the [README](../README.md).

## Connecting to the Session

With `AGENT_CLI=agy` in the default `REMOTE_CONTROL_MODE=daemon`, **Remote Control browser conversations** are served by the persistent headless daemon (`agy remote-control serve`), while **Console / SSH** attaches to the persistent `tmux` session. Both share `/workspace`, `GEMINI.md`, `ENVIRONMENT.md`, skills, `settings.json`, `gemini-guard`, and `gemini-audit`. *(Only `REMOTE_CONTROL_MODE=interactive` mirrors the live `tmux` pane directly into the browser.)*

> **Concurrent browser conversations:** Daemon mode allows opening multiple browser conversations at once. Keep **at most one** conversation making changes to your server at a time (use extra tabs read-only) so two sessions do not edit the same stack, config, or notes repo concurrently.

1. **Browser or phone (Remote Control, default with `AGENT_CLI=agy`):**
   - Enabled automatically on boot (`REMOTE_CONTROL=true`) using Antigravity's named headless daemon (`agy remote-control start --name`), supervised by `agy-remote-daemon`.
   - Open **[https://antigravity.google.com](https://antigravity.google.com)** signed into the same Google account and pick `gemini-unraid-manager` (or whatever you set in `REMOTE_CONTROL_NAME`) from the instance switcher.
   - Because `agy-remote-daemon` passes `--name "$REMOTE_CONTROL_NAME"` explicitly on every start (and does not unregister on shutdown), the container keeps **one stable instance name** across restarts instead of spawning a new `<hostname>-<word>-<word>` entry each time (even if `cliRemoteControlHostname` in `~/.gemini/config/config.json` stays `null`). Its TURN relay watchdog monitors `agy`'s CLI logs and automatically recycles `serve` if repeated `turnc ... broken pipe` / permission-refresh errors indicate a dead relay (while keeping conversation history).
   - Because browser daemon sessions start without an active workspace folder, `generate-gemini-md.sh` symlinks `/root/.gemini/config/GEMINI.md` → `/workspace/GEMINI.md` so every Remote Control session loads the full Unraid safety rules, detected environment, and `## Custom` section automatically (deduplicated with `/workspace/GEMINI.md` in `tmux`, and ignored by `gemini-cli`).
   - On iOS/Android, add `antigravity.google.com` to your home screen as a **PWA** for push notifications whenever an action awaits approval.
   - Set `REMOTE_CONTROL=false` or `REMOTE_CONTROL_NAME=off` to disable. Set `REMOTE_CONTROL_MODE=interactive` (or `attach`) only if you prefer live mirroring into the `tmux` Console pane (`agy --remote-control`, which generates a fresh two-word suffix per restart).
   - **Debugging note:** Never run `agy remote-control serve --help` — `serve` ignores `--help` and launches a second blocking daemon process. Use `agy remote-control --help`, `start --help`, or `status` instead.
   - Note: `antigravity.google.com` is Google's remote client for `agy` sessions (the consumer Gemini app does not connect to CLI sessions).
2. **Unraid web UI:** Docker tab → click `gemini-unraid-manager` → **Console**. Attaches to `tmux` automatically.
3. **SSH from your computer:**
   ```bash
   ssh -t root@<unraid-ip> docker exec -it gemini-unraid-manager bash
   ```
4. **A one-word Unraid host command (`gemini-unraid`):** see below.

### Unraid host command (`gemini-unraid`)

Typing `gemini-unraid` in any Unraid terminal attaches straight to the session. The container does not write to your host; run this once as root on Unraid to persist the shortcut in `/boot/config/go`:

```bash
cat >> /boot/config/go <<'EOF'
# gemini-unraid: attach to the Gemini Unraid Manager session
printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
chmod +x /usr/local/bin/gemini-unraid
EOF
printf '#!/bin/bash\nexec docker exec -it gemini-unraid-manager bash\n' > /usr/local/bin/gemini-unraid
chmod +x /usr/local/bin/gemini-unraid
```

### `tmux` cheatsheet

- **Detach without stopping the agent:** press `Ctrl-b`, release, then `d` (or close the Console tab). From the detached shell, `tmux attach -t main` re-attaches; `exit` closes the shell.
- **Copy text in the Unraid Console:** hold **Shift** while dragging (plain dragging is captured by `tmux` mouse mode).
- **Scroll history:** mouse wheel, or `Ctrl-b` then `[` (`q` exits scrollback).

## Sign-In & Re-Authentication

- **First-time Google Sign-In (`AGENT_CLI=agy`):** Open **Console**. Before `tmux` attaches, the plain terminal shows a guided 3-step sign-in card with a clean, unwrapped, clickable single-line OAuth URL (plus a QR code on larger terminals; also printed in **Docker → Logs** and `gemini-login --url`). Open it in any browser, sign in, copy the authorization code, and **paste the code right at the Console prompt** and press **Enter** — it forwards the code to `agy`, wakes the Remote Control daemon immediately, and attaches you to `tmux`.
- **API key / Vertex AI:** Set `GEMINI_API_KEY` (or Vertex AI env vars) to skip interactive OAuth.
- **Re-authenticating later:**
  - Inside `agy`: run `/logout` or `/login`.
  - From a detached shell (`Ctrl-b` `d`): run `gemini-login --status` to check auth state, `gemini-login --url` to print any active login URL on one line, or `gemini-login` to restart the session (and clear cached `gemini-cli` OAuth tokens).

## Built-in Commands (Detached Shell)

Press `Ctrl-b` then `d` to land in a container shell while the agent keeps running:

| Command | What it does |
|---|---|
| `tmux attach -t main` | Re-attach to the running agent session |
| `doctor` / `doctor --prompt-budget` | Run a 2-second health, auth, Remote Control relay health & stuck-prompt check, Docker liveness, sandbox & effective `agentMode` check, disk space, sensitive file permissions (`0600`/`0700`), `GEMINI.md` size, broad-allowlist, audit log, and 9-point `gemini-guard` dry-run self-check (no syslog noise). `--prompt-budget [--smoke] [--strict] [--mode default\|auto] [--compare-auto]` runs the read-only eval (`--smoke` tests 3 representative tasks for 3× fewer tokens; reserve `--compare-auto` for allowlist/`base.md`/Auto-routing changes) |
| `gemini-config` | Interactive settings helper (`allow-list`, `add-allow [rule]`, `remove-allow <#|rule>`, `reset-allow`, `permission`, `agent-mode [auto\|default\|accept-edits\|plan]`, `pending [--cancel]`, `eval [--smoke]`, `reload-remote`, `refresh`, `remote-qr`) — persists mode preference in `/root/.gemini/.gum-agent-mode`, keeps 3 rolling `0600` `.bak` backups, and live-reloads Remote Control |
| `host-status` | Read-only overview of the Unraid host (SMART, disk/flash `df` usage, ZFS, btrfs, array, VMs, plugins, network). Works behind the guardian and in full mode. Wakes spun-down disks |
| `logs <container> [--tail 500 --since 1h --grep <regex> -i]` | Read sanitized container logs with optional built-in regex filtering (zero prompts, works behind the guardian without `docker inspect`) |
| `docker-mode` | Print active Docker access mode (`proxy`, `full`, or `none`) |
| `boot-mode` | Print `/host/boot` mount mode (`ro`, `rw`, or `none`) |
| `host <command>` | Run a command on the Unraid host (full mode only; exits `69` behind the guardian) |
| `gemini-login --status` / `--url` | Check auth status or print an active sign-in URL on one line |
| `/usr/local/bin/generate-gemini-md.sh` | Re-scan and refresh `/workspace/GEMINI.md` without restarting |

## Restart Loop & Session Recovery

If `agy` or `gemini` exits (crash, `/exit`, update), `gemini-session` waits 5 seconds and restarts it (press `Ctrl-C` during the pause to drop to a shell). If it exits quickly (`< 30 s`) repeatedly:
- After **2** fast exits: drops `--continue` / `--resume` in case the previous conversation is corrupt.
- After **3** fast exits: drops `--remote-control` in case Remote Control fails to initialize.
- After **5** fast exits: stops restarting so the error stays visible on screen.

## Choosing a CLI (`AGENT_CLI`) & Config Files

> **Use `AGENT_CLI=agy` (default).** Almost everyone is better off sticking with **`agy`** — it is actively soak-tested on Unraid, works with personal Google AI Pro/Ultra accounts and API keys, and includes browser/phone Remote Control. **`AGENT_CLI=gemini` (`@google/gemini-cli`) is fully experimental and untested**; treat it as unsupported unless you specifically want to experiment with it.

| | `AGENT_CLI=agy` (default — recommended) | `AGENT_CLI=gemini` (experimental / untested) |
|---|---|---|
| **CLI** | [Antigravity CLI](https://antigravity.google) (`agy`) | [Gemini CLI](https://github.com/google-gemini/gemini-cli) (`@google/gemini-cli`) |
| **Best for** | **Google AI Pro / Ultra** consumer sign-in & API keys | `GEMINI_API_KEY`, **Vertex AI**, or **Enterprise Code Assist** |
| **Remote Control** | Automatic (`REMOTE_CONTROL=true` → `antigravity.google.com`) | Not supported (use Console / SSH) |
| **Config files** | `~/.gemini/antigravity-cli/settings.json` + `~/.gemini/config/hooks.json` | `~/.gemini/settings.json` + `~/.gemini/policies/` |
| **Approval default** | `toolPermission: "request-review"` | `--approval-mode default`, `disableYoloMode: true` |
| **Guard hook** | `PreToolUse` (`deny` / `force_ask`) | `BeforeTool` (`exit 2` / `ask`) |
| **Session resume** | `--continue` | `--resume` |

## Built-in Unraid Skills

When using `AGENT_CLI=agy`, five focused Unraid skills are automatically linked into `~/.gemini/config/skills/` (using Antigravity's progressive disclosure, so they use virtually zero context tokens until relevant and never eat into `GEMINI.md`'s 24 KB limit):

- `unraid-diagnostics` — read-only triage playbook (container logs, `host-status`, concise root-cause report).
- `unraid-storage-health` — ZFS, btrfs, Unraid parity array, and SMART counter interpretation.
- `unraid-docker-management` — Compose Manager Plus & Unraid XML template compatibility rules.
- `unraid-safe-updates` — pre-update checks, backup verification, and post-update log validation.
- `unraid-host-reference` — Unraid `/boot/config/` persistence, GUI/XML rules, mounting unmounted shares, `host` wrapper notes, and Unraid `notify` syntax.

## Customizing `GEMINI.md` & Keeping Tokens Lean

Everything under `## Custom` at the bottom of `/workspace/GEMINI.md` is preserved across restarts and live refreshes, and is automatically visible to Remote Control daemon sessions through the `~/.gemini/config/GEMINI.md` symlink. Add server-specific conventions, maintenance windows, or preferred workflows there.

To keep plenty of room below Antigravity's **24,000-byte** per-file rule cap, the full detected inventory (containers, storage pools/datasets, VMs, plugins, user scripts, network interfaces) is written to `/workspace/ENVIRONMENT.md`, while `/workspace/GEMINI.md` keeps the safety rules, a compact environment summary, and `## Custom`. `generate-gemini-md.sh` prints the exact byte count and remaining `## Custom` headroom on every start — keep very long runbooks in separate files under `/workspace` and reference them from `## Custom`.

> **Runtime token tips:** Filter noisy container logs with `logs <container> --tail 100 --grep <pattern> -i`, and start fresh chats (or run `/compact` / `/new` in `agy`) between unrelated server tasks instead of letting `--continue` carry multi-day context indefinitely.

## Environment Variables

| Variable | Default | Description |
|---|---|---|
| `AGENT_CLI` | `agy` | Active CLI: `agy` (default, recommended for almost everyone) or `gemini` (experimental and untested) |
| `REMOTE_CONTROL` | `true` | Auto-start Antigravity Remote Control (`https://antigravity.google.com`). Applies to `AGENT_CLI=agy` |
| `REMOTE_CONTROL_NAME` | container hostname | Persistent instance name shown in `https://antigravity.google.com` (daemon mode). `off` disables Remote Control |
| `REMOTE_CONTROL_MODE` | `daemon` | `daemon` (persistent named instance via `agy remote-control start --name`) or `interactive` / `attach` (live `tmux` mirror via `agy --remote-control`, appends random words per restart) |
| `AUDIT_LOG` | `true` | Record one secret-redacted line per tool call in Docker logs (and, behind the guardian, the guardian log and Unraid syslog). Set to `false` to disable |
| `AGY_ADD_SHIPPED_ALLOW` | `false` | Optional one-shot opt-in: set to `true` to union any newly shipped read-only `permissions.allow` rules into your existing `~/.gemini/antigravity-cli/settings.json` (or run `gemini-config add-allow` anytime) |
| `GEMINI_GUARD_PROTECTED_FILES` | *(empty)* | Optional colon-separated list of extra file paths/globs (e.g. `/workspace/my-rules.md`) that trigger a `gemini-guard` confirmation prompt on edit |
| `TZ` | `UTC` | Timezone (e.g. `Europe/Berlin`, `America/New_York`) |
| `GEMINI_LANG` | *(empty)* | Language for answers and permission explanations (e.g. `de`, `fr`, `es`). Empty = English |
| `GEMINI_MODEL` | *(empty)* | Optional model override (e.g. `gemini-2.5-pro`). Empty = CLI default |
| `CONTINUE` | `true` | Resume last session on start (`--continue` for `agy`, `--resume` for `gemini`) |
| `TMUX_SESSION` | `main` | `tmux` session name |
| `GEMINI_API_KEY` | *(empty)* | Optional. Google AI Studio API key instead of OAuth sign-in |
| `GOOGLE_GENAI_USE_VERTEXAI` | *(empty)* | Optional. Set to `true` to use Google Cloud Vertex AI |
| `GOOGLE_CLOUD_PROJECT` | *(empty)* | Optional. GCP project ID for Vertex AI |
| `GOOGLE_CLOUD_LOCATION` | *(empty)* | Optional. GCP region for Vertex AI (e.g. `us-central1`, `europe-west4`, `global`) |
| `GOOGLE_API_KEY` | *(empty)* | Optional. Vertex AI Express Mode / Google API key |
| `HOST_HELPER_IMAGE` | `alpine:3.21` | Full mode only: helper container image behind `host`. Unused behind the guardian |

Guardian container variables (`gemini-unraid-manager-guardian`):
- `HOST_SCAN_MIN_INTERVAL` (default `60`): seconds to reuse a recent host scan.
- `GUARDIAN_LOGLEVEL` (default `INFO`): `INFO` logs refused Docker API calls; `DEBUG` logs allowed calls too.

## A Note on `appdata`

`/root` holds login tokens, settings, and conversation history (many small writes). `/mnt/user/appdata` works, but a cache-only (exclusive) appdata share avoids FUSE overhead and is recommended on Unraid.

## Building and Testing Locally

The runtime image is `node:22-bookworm-slim` plus the latest `@google/gemini-cli` (`GEMINI_CLI_VERSION=latest`), latest Antigravity CLI (`agy`, checksum-verified against Google's official manifest at build time), the Docker CLI, `wollomatic/socket-proxy` (pinned by digest), `socat`, `tmux`, `git`, `ssh`, `ripgrep`, `qrencode`, and `jq`. Both CLIs are intentionally unpinned (`AGY_CLI_DISABLE_AUTO_UPDATE` is omitted because `agy` does not honor it on daemon paths; any in-memory `agy` self-update inside `/opt/agy-install/` resets on container recreate and `guardian-watch` handles it calmly). Node.js is kept in the image for `@google/gemini-cli` and `npx`-based MCP servers. To build specific CLI versions instead, pass `--build-arg GEMINI_CLI_VERSION=<ver>` and/or `--build-arg AGY_URL=<tarball-url>`.

```bash
# On the Unraid terminal (respects Settings -> Docker appdata path):
APPDATA=$(sed -n 's/^DOCKER_APP_CONFIG_PATH="\(.*\)"$/\1/p' /boot/config/docker.cfg)
APPDATA=${APPDATA%/}; APPDATA=${APPDATA:-/mnt/user/appdata}
cd "$APPDATA" && git clone https://github.com/bentrop/gemini-unraid-manager.git gemini-unraid-manager-src
docker build -t gemini-unraid-manager:local gemini-unraid-manager-src

# Unit tests (no Docker or Unraid required; needs socat, jq, tmux, python3, perl):
bash tests/run.sh

# Full guardian acceptance test against a real Docker daemon:
bash tests/proxy-acceptance.sh gemini-unraid-manager:local

# Headless read-only prompt-budget regression eval (inside a signed-in container):
docker exec gemini-unraid-manager doctor --prompt-budget --smoke   # 3-task fast check
docker exec gemini-unraid-manager doctor --prompt-budget           # full 9-task eval

# Lint all shell scripts:
shellcheck -x -s bash entrypoint.sh generate-gemini-md.sh host boot-mode docker-mode logs gemini-guard gemini-audit gemini-session gemini-settings-merge gemini-login gemini-config doctor xdg-open agy-remote-daemon host-status guardian guardian-scan guardian-audit guardian-watch healthcheck docker-env docker-wrapper bashrc host-scan.sh tests/run.sh tests/proxy-acceptance.sh tests/prompt-budget.sh
```
